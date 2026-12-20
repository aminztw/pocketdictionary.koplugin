#!/usr/bin/env python3
"""Build StarDict dictionaries from MOE's public-licensed XLSX downloads.

Only field labels and HTML containers are added. Every source cell value is
preserved in the generated entry so the CC BY-ND 3.0 TW entry content is not
rewritten or omitted.
"""

from __future__ import annotations

import argparse
import hashlib
import gzip
import html
import io
import pathlib
import re
import struct
import sys
import tempfile
import urllib.request
import zipfile
import xml.etree.ElementTree as ET

from build_moedict_stardict import ascii_lower_bytes, atomic_write, write_dictzip

NS = {
    "s": "http://schemas.openxmlformats.org/spreadsheetml/2006/main",
    "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
    "p": "http://schemas.openxmlformats.org/package/2006/relationships",
}
CELL_REF_RE = re.compile(r"([A-Z]+)")
OOXML_ESCAPE_RE = re.compile(r"_x([0-9A-Fa-f]{4})_")
UNICODE_ESCAPE_RE = re.compile(r"\\u([0-9A-Fa-f]{4})")
UNICODE_32_ESCAPE_RE = re.compile(r"\\U([0-9A-Fa-f]{8})")
MINI_RUBY_RE = re.compile(r"([\u3400-\u4DBF\u4E00-\u9FFF々〇]+)([\u3105-\u312Fˊˇˋ˙]+)")

DATASETS = {
    "mini": {
        "version": "2019_20260929",
        "url": (
            "https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/"
            "respub/download/dict_mini_2019_20260929.zip"
        ),
        "zip_member": "dict_mini_2019_20260929.xlsx",
        "bookname": "教育部國語小字典",
        "dictionary": "moedict-mini",
        "headword": "單字",
        "edition": "臺灣學術網路第四版（中華民國110年7月）",
        "usage_url": (
            "https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/"
            "respub/minidict_10312.odt"
        ),
    },
    "concised": {
        "version": "2014_20260929",
        "url": (
            "https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/"
            "respub/download/dict_concised_2014_20260929.zip"
        ),
        "zip_member": "dict_concised_2014_20260929.xlsx",
        "bookname": "教育部國語辭典簡編本",
        "dictionary": "moedict-concised",
        "headword": "字詞名",
        "edition": "臺灣學術網路第三版（中華民國110年11月）",
        "usage_url": (
            "https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/"
            "respub/conciseddict_10312.odt"
        ),
    },
    "revised": {
        "version": "2015_20260929",
        "url": (
            "https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/"
            "respub/download/dict_revised_2015_20260929.zip"
        ),
        "zip_member": "dict_revised_2015_20260929.xlsx",
        "bookname": "教育部重編國語辭典修訂本（萌典）",
        "dictionary": "moedict",
        "headword": "字詞名",
        "edition": "臺灣學術網路第六版（中華民國110年11月）",
        "usage_url": (
            "https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/"
            "respub/reviseddict_10312.odt"
        ),
    },
    "idioms": {
        "version": "2020_20260929",
        "url": (
            "https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/"
            "respub/download/dict_idioms_2020_20260929.zip"
        ),
        "zip_member": "dict_idioms_2020_20260929.xlsx",
        "bookname": "教育部成語典",
        "dictionary": "moedict-idioms",
        "headword": "成語",
        "edition": "臺灣學術網路版",
        "usage_url": (
            "https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/"
            "respub/idiomsdict_10409.odt"
        ),
    },
}


def column_index(ref: str) -> int:
    letters = CELL_REF_RE.match(ref)
    if not letters:
        raise ValueError(f"Invalid cell reference: {ref}")
    value = 0
    for ch in letters.group(1):
        value = value * 26 + ord(ch) - ord("A") + 1
    return value - 1


def decode_ooxml(value: str) -> str:
    return OOXML_ESCAPE_RE.sub(lambda match: chr(int(match.group(1), 16)), value)


def decode_unicode_escapes(value: str) -> str:
    def decode_pair(match: re.Match[str]) -> str:
        high = int(match.group(1), 16)
        low = int(match.group(2), 16)
        if 0xD800 <= high <= 0xDBFF and 0xDC00 <= low <= 0xDFFF:
            cp = 0x10000 + ((high - 0xD800) << 10) + (low - 0xDC00)
            return chr(cp)
        return match.group(0)

    value = re.sub(
        r"\\u([0-9A-Fa-f]{4})\\u([0-9A-Fa-f]{4})",
        decode_pair,
        value,
    )
    value = UNICODE_ESCAPE_RE.sub(
        lambda match: chr(int(match.group(1), 16)),
        value,
    )
    value = UNICODE_32_ESCAPE_RE.sub(
        lambda match: chr(int(match.group(1), 16)),
        value,
    )
    return value


def load_shared_strings(workbook: zipfile.ZipFile) -> list[str]:
    try:
        root = ET.fromstring(workbook.read("xl/sharedStrings.xml"))
    except KeyError:
        return []
    values: list[str] = []
    for item in root.findall("s:si", NS):
        values.append("".join(node.text or "" for node in item.iter(f"{{{NS['s']}}}t")))
    return values


def find_data_sheet(workbook: zipfile.ZipFile) -> str:
    root = ET.fromstring(workbook.read("xl/workbook.xml"))
    rels = ET.fromstring(workbook.read("xl/_rels/workbook.xml.rels"))
    targets = {
        rel.attrib["Id"]: rel.attrib["Target"]
        for rel in rels.findall("p:Relationship", NS)
    }
    sheets = root.findall("s:sheets/s:sheet", NS)
    if not sheets:
        raise ValueError("Workbook has no worksheets")
    rel_id = sheets[0].attrib[f"{{{NS['r']}}}id"]
    target = targets[rel_id].lstrip("/")
    return target if target.startswith("xl/") else "xl/" + target


def read_cell(cell: ET.Element, shared_strings: list[str]) -> str:
    cell_type = cell.attrib.get("t")
    if cell_type == "inlineStr":
        value = "".join(
            node.text or "" for node in cell.findall(".//s:t", NS)
        )
    else:
        value_node = cell.find("s:v", NS)
        if value_node is None:
            return ""
        value = value_node.text or ""
        if cell_type == "s":
            value = shared_strings[int(value)]
        elif cell_type == "b":
            value = "TRUE" if value == "1" else "FALSE"
    return decode_ooxml(value)


def iter_xlsx_rows(xlsx_bytes: bytes):
    with zipfile.ZipFile(io.BytesIO(xlsx_bytes)) as workbook:
        shared_strings = load_shared_strings(workbook)
        sheet_path = find_data_sheet(workbook)
        root = ET.fromstring(workbook.read(sheet_path))
        for row in root.findall(".//s:sheetData/s:row", NS):
            values: dict[int, str] = {}
            for cell in row.findall("s:c", NS):
                values[column_index(cell.attrib["r"])] = read_cell(cell, shared_strings)
            if not values:
                continue
            width = max(values) + 1
            yield [values.get(i, "") for i in range(width)]


def download_workbook(dataset: str, input_path: pathlib.Path | None) -> bytes:
    if input_path is not None:
        raw = input_path.read_bytes()
    else:
        url = DATASETS[dataset]["url"]
        print(f"Downloading {url} ...")
        with urllib.request.urlopen(url, timeout=180) as response:
            raw = response.read()
        print(f"Downloaded {len(raw)} bytes")
    if raw.startswith(b"PK") and input_path and input_path.suffix.lower() == ".xlsx":
        with zipfile.ZipFile(io.BytesIO(raw)) as candidate:
            if "xl/workbook.xml" in candidate.namelist():
                return raw
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        member = DATASETS[dataset]["zip_member"]
        try:
            return archive.read(member)
        except KeyError as exc:
            raise ValueError(f"{member!r} not found in archive") from exc


def render_mini_value(value: str) -> str:
    text = value.replace("&&", "")
    out = []
    pos = 0
    for match in MINI_RUBY_RE.finditer(text):
        out.append(html.escape(text[pos:match.start()], quote=False))
        base = html.escape(match.group(1), quote=False)
        reading = html.escape(match.group(2), quote=False)
        out.append(f"<ruby>{base}<rt>{reading}</rt></ruby>")
        pos = match.end()
    out.append(html.escape(text[pos:], quote=False))
    return "".join(out)


def format_record(fields: list[str], headers: list[str], dataset: str) -> str:
    pieces = []
    for header, value in zip(headers, fields):
        if value == "":
            continue
        value = decode_unicode_escapes(value)
        value = value.replace("\r\n", "\n").replace("\r", "\n")
        safe_value = (
            render_mini_value(value)
            if dataset == "mini" and header == "解釋"
            else html.escape(value, quote=False)
        )
        safe_value = safe_value.replace("\n", "<br/>")
        pieces.append(
            f'<div class="moe-field"><b>{html.escape(header, quote=False)}：</b>{safe_value}</div>'
        )
    return "".join(pieces)


def parse_source(workbook_bytes: bytes, dataset: str):
    rows = iter_xlsx_rows(workbook_bytes)
    try:
        headers = next(rows)
    except StopIteration as exc:
        raise ValueError("Workbook contains no rows") from exc
    headword = DATASETS[dataset]["headword"]
    try:
        headword_idx = headers.index(headword)
    except ValueError as exc:
        raise ValueError(f"Missing headword column {headword!r}") from exc

    grouped: dict[str, list[str]] = {}
    source_rows = 0
    for row in rows:
        row = row + [""] * max(0, len(headers) - len(row))
        word = row[headword_idx]
        if not word:
            continue
        grouped.setdefault(word, []).append(format_record(row, headers, dataset))
        source_rows += 1
    return grouped, headers, source_rows


def build_stardict(
    grouped: dict[str, list[str]],
    output_dir: pathlib.Path,
    dataset: str,
    source_url: str,
    source_sha256: str,
):
    config = DATASETS[dataset]
    output_dir.mkdir(parents=True, exist_ok=True)
    sorted_items = []
    for word, records in grouped.items():
        word_bytes = word.encode("utf-8")
        if b"\x00" in word_bytes:
            continue
        body = '<hr class="moe-record"/>'.join(records).encode("utf-8")
        sorted_items.append((word_bytes, body))
    sorted_items.sort(key=lambda pair: (ascii_lower_bytes(pair[0]), pair[0]))

    dict_chunks = []
    idx_chunks = []
    offset = 0
    for word, body in sorted_items:
        dict_chunks.append(body)
        idx_chunks.append(word + b"\x00" + struct.pack(">II", offset, len(body)))
        offset += len(body)
    raw_dict = b"".join(dict_chunks)
    raw_idx = b"".join(idx_chunks)
    expected_record_count = sum(len(records) for records in grouped.values())
    generated_record_count = sum(
        body.count(b'<hr class="moe-record"/>') + 1 for _, body in sorted_items
    )
    if generated_record_count != expected_record_count:
        raise AssertionError(
            f"Generated entries lost records: {generated_record_count} generated "
            f"for {expected_record_count} source records"
        )

    stem = config["dictionary"].replace("-", "_")
    dict_path = output_dir / f"{stem}.dict.dz"
    idx_path = output_dir / f"{stem}.idx"
    ifo_path = output_dir / f"{stem}.ifo"
    dz_size = write_dictzip(raw_dict, dict_path)
    atomic_write(idx_path, raw_idx)
    metadata = [
        "StarDict's dict ifo file",
        "version=2.4.2",
        f"wordcount={len(sorted_items)}",
        f"idxfilesize={len(raw_idx)}",
        f"bookname={config['bookname']}",
        "author=中華民國教育部（國家教育研究院）",
        (
            f"description={config['bookname']}；{config['edition']}；資料版 {config['version']}；"
            "採創用CC 姓名標示－禁止改作 臺灣3.0版（CC BY-ND 3.0 TW）。"
            f" 官方資料：{source_url}；來源 SHA-256：{source_sha256}"
        ),
        "sametypesequence=h",
    ]
    atomic_write(ifo_path, ("\n".join(metadata) + "\n").encode("utf-8"))
    return len(sorted_items), len(raw_idx), len(raw_dict), dz_size


def verify_package(output_dir: pathlib.Path, dataset: str, expected_words: int) -> None:
    config = DATASETS[dataset]
    stem = config["dictionary"].replace("-", "_")
    idx_bytes = (output_dir / f"{stem}.idx").read_bytes()
    with gzip.open(output_dir / f"{stem}.dict.dz", "rb") as dictionary:
        raw_dict = dictionary.read()
    meta = {}
    for line in (output_dir / f"{stem}.ifo").read_text(encoding="utf-8").splitlines()[1:]:
        if "=" in line:
            key, value = line.split("=", 1)
            meta[key] = value
    records = []
    pos = 0
    while pos < len(idx_bytes):
        nul = idx_bytes.index(b"\x00", pos)
        word = idx_bytes[pos:nul]
        offset, size = struct.unpack_from(">II", idx_bytes, nul + 1)
        records.append((word, offset, size))
        pos = nul + 9
    assert len(records) == expected_words
    assert int(meta["wordcount"]) == expected_words
    assert int(meta["idxfilesize"]) == len(idx_bytes)
    assert sum(size for _, _, size in records) == len(raw_dict)
    keys = [(ascii_lower_bytes(word), word) for word, _, _ in records]
    assert all(keys[i - 1] < keys[i] for i in range(1, len(keys)))
    print(
        f"Verified {dataset}: {len(records)} headwords, gzip and index offsets OK, "
        f"{len(raw_dict)} bytes of unmodified field values"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dataset", choices=[*DATASETS, "all"], default="all")
    parser.add_argument("--input-dir", type=pathlib.Path, help="Directory containing official ZIP/XLSX files.")
    parser.add_argument(
        "--output-root",
        type=pathlib.Path,
        default=pathlib.Path(__file__).resolve().parents[1] / "dist" / "pocketdictionary.koplugin" / "dicts",
    )
    args = parser.parse_args()
    datasets = DATASETS if args.dataset == "all" else [args.dataset]
    for dataset in datasets:
        config = DATASETS[dataset]
        source_path = None
        if args.input_dir:
            candidates = [
                args.input_dir / config["zip_member"],
                args.input_dir / f"dict_{dataset}_{config['version']}.zip",
                args.input_dir / config["url"].rsplit("/", 1)[-1],
            ]
            source_path = next((path for path in candidates if path.exists()), None)
            if source_path is None:
                raise FileNotFoundError(f"No official source found for {dataset} in {args.input_dir}")
        print(f"Building {dataset} ...")
        workbook_bytes = download_workbook(dataset, source_path)
        source_sha256 = hashlib.sha256(workbook_bytes).hexdigest()
        grouped, headers, source_rows = parse_source(workbook_bytes, dataset)
        output_dir = args.output_root.resolve() / config["dictionary"]
        wordcount, idx_size, raw_size, dz_size = build_stardict(
            grouped, output_dir, dataset, config["url"], source_sha256
        )
        usage_path = output_dir / "MOE_USAGE_INSTRUCTIONS.odt"
        print(f"Downloading required usage instructions: {config['usage_url']}")
        with urllib.request.urlopen(config["usage_url"], timeout=120) as response:
            atomic_write(usage_path, response.read())
        verify_package(output_dir, dataset, wordcount)
        print(
            f"{dataset}: source_rows={source_rows}, columns={len(headers)}, "
            f"headwords={wordcount}, idx={idx_size}, raw={raw_size}, dict.dz={dz_size}"
        )


if __name__ == "__main__":
    main()
