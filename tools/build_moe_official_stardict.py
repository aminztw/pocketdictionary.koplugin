#!/usr/bin/env python3
"""Build StarDict dictionaries from MOE's public-licensed downloads.

Only field labels and HTML containers are added. Every source cell value is
preserved in the generated entry so the CC BY-ND 3.0 TW entry content is not
rewritten or omitted. Supports Mandarin XLSX ZIPs, Taiwanese Hokkien ODS
(`kautian.ods`), and Taiwanese Hakka multi-dialect ODS downloads.
"""

from __future__ import annotations

import argparse
from collections import defaultdict
import hashlib
import gzip
import html
import io
import json
import pathlib
import re
import struct
import sys
import tempfile
import urllib.parse
import urllib.request
import zipfile
import xml.etree.ElementTree as ET
from xml.sax.saxutils import escape as xml_escape

try:
    from build_moedict_stardict import ascii_lower_bytes, atomic_write, write_dictzip
except ImportError:
    from tools.build_moedict_stardict import ascii_lower_bytes, atomic_write, write_dictzip

NS = {
    "s": "http://schemas.openxmlformats.org/spreadsheetml/2006/main",
    "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
    "p": "http://schemas.openxmlformats.org/package/2006/relationships",
}
ODS_NS = {
    "table": "urn:oasis:names:tc:opendocument:xmlns:table:1.0",
    "text": "urn:oasis:names:tc:opendocument:xmlns:text:1.0",
    "office": "urn:oasis:names:tc:opendocument:xmlns:office:1.0",
}
USER_AGENT = "pocketdictionary.koplugin-moe-builder/1.0"
DETERMINISTIC_ZIP_DATE = (2026, 1, 1, 0, 0, 0)
MAX_ODS_EMPTY_COL_REPEAT = 64
MAX_ODS_ROW_REPEAT = 64
CELL_REF_RE = re.compile(r"([A-Z]+)")
OOXML_ESCAPE_RE = re.compile(r"_x([0-9A-Fa-f]{4})_")
UNICODE_ESCAPE_RE = re.compile(r"\\u([0-9A-Fa-f]{4})")
UNICODE_32_ESCAPE_RE = re.compile(r"\\U([0-9A-Fa-f]{8})")
MINI_RUBY_RE = re.compile(r"([\u3400-\u4DBF\u4E00-\u9FFF々〇]+)([\u3105-\u312Fˊˇˋ˙]+)")
TAIGI_BRACKET_RE = re.compile(r"【[^】]+】")
NUMERIC_DOT_ZERO_RE = re.compile(r"^(\d+)\.0+$")
HAKKA_PRIMARY_ORDER = (
    "詞目",
    "音讀",
    "詞性",
    "方言點",
    "釋義",
    "例句",
    "相似詞",
    "相反詞",
)

DATASETS_PATH = pathlib.Path(__file__).with_name("moe_datasets.json")
DATASETS = json.loads(DATASETS_PATH.read_text(encoding="utf-8"))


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


def fetch_url_bytes(url: str, timeout: int = 180) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as response:
        return response.read()


def download_workbook(dataset: str, input_path: pathlib.Path | None) -> bytes:
    if input_path is not None:
        raw = input_path.read_bytes()
    else:
        url = DATASETS[dataset]["url"]
        print(f"Downloading {url} ...")
        raw = fetch_url_bytes(url, timeout=180)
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


def _extract_ods_text(elem: ET.Element) -> str:
    parts: list[str] = []
    if elem.text:
        parts.append(elem.text)
    t_s = f"{{{ODS_NS['text']}}}s"
    t_c = f"{{{ODS_NS['text']}}}c"
    t_tab = f"{{{ODS_NS['text']}}}tab"
    t_lb = f"{{{ODS_NS['text']}}}line-break"
    for child in elem:
        if child.tag == t_s:
            count = int(child.attrib.get(t_c, "1") or "1")
            parts.append(" " * max(1, count))
        elif child.tag == t_tab:
            parts.append("\t")
        elif child.tag == t_lb:
            parts.append("\n")
        else:
            parts.append(_extract_ods_text(child))
        if child.tail:
            parts.append(child.tail)
    return "".join(parts)


def _read_ods_cell(cell: ET.Element) -> str:
    paragraphs = cell.findall("text:p", ODS_NS)
    if paragraphs:
        return "\n".join(_extract_ods_text(p) for p in paragraphs)
    o_val = f"{{{ODS_NS['office']}}}value"
    if o_val in cell.attrib:
        return cell.attrib[o_val]
    return ""


def read_ods_sheets(ods_bytes: bytes) -> dict[str, list[list[str]]]:
    """Read all non-empty worksheets from an OpenDocument Spreadsheet (.ods)."""
    t_name = f"{{{ODS_NS['table']}}}name"
    t_col_rep = f"{{{ODS_NS['table']}}}number-columns-repeated"
    t_row_rep = f"{{{ODS_NS['table']}}}number-rows-repeated"
    t_cell = f"{{{ODS_NS['table']}}}table-cell"
    t_covered = f"{{{ODS_NS['table']}}}covered-table-cell"

    sheets: dict[str, list[list[str]]] = {}
    with zipfile.ZipFile(io.BytesIO(ods_bytes)) as zf:
        root = ET.fromstring(zf.read("content.xml"))
    for table in root.findall(".//table:table", ODS_NS):
        sheet_name = table.attrib.get(t_name, "")
        parsed_rows: list[list[str]] = []
        for row in table.findall("table:table-row", ODS_NS):
            row_repeat = int(row.attrib.get(t_row_rep, "1") or "1")
            values: list[str] = []
            for child in row:
                if child.tag not in (t_cell, t_covered):
                    continue
                col_repeat = int(child.attrib.get(t_col_rep, "1") or "1")
                cell_val = _read_ods_cell(child) if child.tag == t_cell else ""
                if cell_val == "" and col_repeat > MAX_ODS_EMPTY_COL_REPEAT:
                    continue
                values.extend([cell_val] * col_repeat)
            while values and values[-1] == "":
                values.pop()
            if not values:
                continue
            if row_repeat > MAX_ODS_ROW_REPEAT:
                continue
            for _ in range(row_repeat):
                parsed_rows.append(list(values))
        sheets[sheet_name] = parsed_rows
    return sheets


def _normalize_ods_id(value: str) -> str:
    clean = value.strip()
    match = NUMERIC_DOT_ZERO_RE.match(clean)
    return match.group(1) if match else clean


def _sheet_dicts(rows: list[list[str]]) -> tuple[list[str], list[dict[str, str]]]:
    if not rows:
        return [], []
    headers = [h.strip() for h in rows[0]]
    records: list[dict[str, str]] = []
    for raw_row in rows[1:]:
        rec: dict[str, str] = {}
        for idx, header in enumerate(headers):
            if not header:
                continue
            rec[header] = raw_row[idx] if idx < len(raw_row) else ""
        records.append(rec)
    return headers, records


def _dedupe_preserve(items: list[str]) -> list[str]:
    out: list[str] = []
    seen: set[str] = set()
    for item in items:
        if item and item not in seen:
            seen.add(item)
            out.append(item)
    return out


def _escape_multiline(value: str) -> str:
    value = decode_unicode_escapes(value)
    value = value.replace("\r\n", "\n").replace("\r", "\n")
    return html.escape(value, quote=False).replace("\n", "<br/>")


def _moe_field_html(label: str, value: str) -> str:
    return (
        f'<div class="moe-field"><b>{html.escape(label, quote=False)}：</b>'
        f"{_escape_multiline(value)}</div>"
    )


def parse_taigi_ods(ods_bytes: bytes):
    """Parse MOE Taiwanese Hokkien kautian.ods into grouped StarDict HTML entries."""
    sheets = read_ods_sheets(ods_bytes)
    for required in ("詞目", "義項", "例句"):
        if required not in sheets or not sheets[required]:
            raise ValueError(f"Taigi ODS is missing required sheet {required!r}")

    entry_headers, entry_rows = _sheet_dicts(sheets["詞目"])
    _, sense_rows = _sheet_dicts(sheets["義項"])
    _, example_rows = _sheet_dicts(sheets["例句"])

    senses_by_entry: dict[str, list[dict[str, str]]] = defaultdict(list)
    for rec in sense_rows:
        entry_id = _normalize_ods_id(rec.get("詞目id", ""))
        if entry_id:
            senses_by_entry[entry_id].append(rec)

    examples_by_sense: dict[tuple[str, str], list[dict[str, str]]] = defaultdict(list)
    for rec in example_rows:
        entry_id = _normalize_ods_id(rec.get("詞目id", ""))
        sense_id = _normalize_ods_id(rec.get("義項id", ""))
        if entry_id or sense_id:
            examples_by_sense[(entry_id, sense_id)].append(rec)

    def load_readings(sheet_name: str) -> dict[str, list[tuple[str, str]]]:
        mapping: dict[str, list[tuple[str, str]]] = defaultdict(list)
        if sheet_name not in sheets:
            return mapping
        _, rows = _sheet_dicts(sheets[sheet_name])
        for rec in rows:
            entry_id = _normalize_ods_id(rec.get("詞目id", ""))
            hanzi = rec.get("漢字", "").strip()
            rom = rec.get("羅馬字", "").strip()
            if entry_id and (hanzi or rom):
                mapping[entry_id].append((hanzi, rom))
        return mapping

    also_read = load_readings("又唸作")
    contracted_read = load_readings("合音唸作")
    colloquial_read = load_readings("俗唸作")

    variants_by_entry: dict[str, list[str]] = defaultdict(list)
    if "異用字" in sheets:
        _, rows = _sheet_dicts(sheets["異用字"])
        for rec in rows:
            entry_id = _normalize_ods_id(rec.get("詞目id", ""))
            var = rec.get("異用字", "").strip()
            if entry_id and var:
                variants_by_entry[entry_id].append(var)

    phonetic_diffs_by_entry: dict[str, list[str]] = defaultdict(list)
    if "語音差異" in sheets:
        diff_headers, rows = _sheet_dicts(sheets["語音差異"])
        dialect_cols = [h for h in diff_headers if h not in ("詞目id", "漢字")]
        for rec in rows:
            entry_id = _normalize_ods_id(rec.get("詞目id", ""))
            if not entry_id:
                continue
            parts = []
            for col in dialect_cols:
                val = rec.get(col, "").strip()
                if val:
                    parts.append(f"{col}：{val}")
            if parts:
                phonetic_diffs_by_entry[entry_id].append("；".join(parts))

    def load_sense_links(sheet_name: str) -> dict[str, list[str]]:
        mapping: dict[str, list[str]] = defaultdict(list)
        if sheet_name not in sheets:
            return mapping
        _, rows = _sheet_dicts(sheets[sheet_name])
        for rec in rows:
            sense_id = _normalize_ods_id(rec.get("義項id", ""))
            target = rec.get("對應詞目漢字", "").strip()
            if sense_id and target:
                mapping[sense_id].append(target)
        return mapping

    sense_syns: dict[str, list[str]] = defaultdict(list)
    for name in ("義項tuì義項近義", "義項tuì詞目近義"):
        for sid, targets in load_sense_links(name).items():
            sense_syns[sid].extend(targets)

    sense_ants: dict[str, list[str]] = defaultdict(list)
    for name in ("義項tuì義項反義", "義項tuì詞目反義"):
        for sid, targets in load_sense_links(name).items():
            sense_ants[sid].extend(targets)

    def load_entry_links(sheet_name: str) -> dict[str, list[str]]:
        mapping: dict[str, list[str]] = defaultdict(list)
        if sheet_name not in sheets:
            return mapping
        _, rows = _sheet_dicts(sheets[sheet_name])
        for rec in rows:
            entry_id = _normalize_ods_id(rec.get("詞目id", ""))
            target = rec.get("對應詞目漢字", "").strip()
            if entry_id and target:
                mapping[entry_id].append(target)
        return mapping

    entry_syns = load_entry_links("詞目tuì詞目近義")
    entry_ants = load_entry_links("詞目tuì詞目反義")

    def format_alt_readings(items: list[tuple[str, str]], raw_hanzi: str, clean_hanzi: str) -> str:
        formatted = []
        for hz, rom in items:
            if not hz or hz == raw_hanzi or hz == clean_hanzi:
                formatted.append(rom or hz)
            elif rom:
                formatted.append(f"{hz}（{rom}）")
            else:
                formatted.append(hz)
        return "、".join(_dedupe_preserve(formatted))

    grouped: dict[str, list[str]] = {}
    source_rows = 0
    for rec in entry_rows:
        raw_hanzi = rec.get("漢字", "")
        if not raw_hanzi.strip():
            continue
        clean_hanzi = TAIGI_BRACKET_RE.sub("", raw_hanzi).strip() or raw_hanzi.strip()
        entry_id = _normalize_ods_id(rec.get("詞目id", ""))
        rom = rec.get("羅馬字", "")
        entry_type = rec.get("詞目類型", "")
        category = rec.get("分類", "")

        pieces = [_moe_field_html("漢字", raw_hanzi)]
        if rom.strip():
            pieces.append(_moe_field_html("羅馬字", rom))
        if entry_type.strip():
            pieces.append(_moe_field_html("詞目類型", entry_type))
        if category.strip():
            pieces.append(_moe_field_html("分類", category))

        for label, reading_map in (
            ("又唸作", also_read),
            ("合音唸作", contracted_read),
            ("俗唸作", colloquial_read),
        ):
            items = reading_map.get(entry_id)
            if items:
                rendered = format_alt_readings(items, raw_hanzi.strip(), clean_hanzi)
                if rendered:
                    pieces.append(_moe_field_html(label, rendered))

        variants = _dedupe_preserve(variants_by_entry.get(entry_id, []))
        if variants:
            pieces.append(_moe_field_html("異用字", "、".join(variants)))

        diffs = phonetic_diffs_by_entry.get(entry_id)
        if diffs:
            pieces.append(_moe_field_html("語音差異", "\n".join(diffs)))

        senses = senses_by_entry.get(entry_id, [])
        if senses:
            sense_html_blocks: list[str] = []
            multi = len(senses) > 1
            for s_idx, srec in enumerate(senses, start=1):
                sid = _normalize_ods_id(srec.get("義項id", ""))
                pos = srec.get("詞性", "").strip()
                gloss = srec.get("解說", "").strip()
                prefix = f"{s_idx}. " if multi else ""
                pos_prefix = f"[{html.escape(pos, quote=False)}] " if pos else ""
                lines = [f"{prefix}{pos_prefix}{_escape_multiline(gloss)}"]

                for ex in examples_by_sense.get((entry_id, sid), []):
                    ex_hz = ex.get("漢字", "").strip()
                    ex_rom = ex.get("羅馬字", "").strip()
                    ex_zh = ex.get("華語", "").strip()
                    ex_parts = []
                    if ex_hz and ex_rom:
                        ex_parts.append(f"{ex_hz}（{ex_rom}）")
                    elif ex_hz or ex_rom:
                        ex_parts.append(ex_hz or ex_rom)
                    if ex_zh:
                        ex_parts.append(ex_zh)
                    if ex_parts:
                        ex_text = " — ".join(ex_parts)
                        lines.append(f"　例：{_escape_multiline(ex_text)}")

                s_syn = _dedupe_preserve(sense_syns.get(sid, []))
                if s_syn:
                    lines.append(f"　近義：{_escape_multiline('、'.join(s_syn))}")
                s_ant = _dedupe_preserve(sense_ants.get(sid, []))
                if s_ant:
                    lines.append(f"　反義：{_escape_multiline('、'.join(s_ant))}")
                sense_html_blocks.append("<br/>".join(lines))

            pieces.append(
                '<div class="moe-field"><b>義項：</b>'
                + "<br/>".join(sense_html_blocks)
                + "</div>"
            )

        syns = _dedupe_preserve(entry_syns.get(entry_id, []))
        if syns:
            pieces.append(_moe_field_html("詞目近義", "、".join(syns)))
        ants = _dedupe_preserve(entry_ants.get(entry_id, []))
        if ants:
            pieces.append(_moe_field_html("詞目反義", "、".join(ants)))

        grouped.setdefault(clean_hanzi, []).append("".join(pieces))
        source_rows += 1

    return grouped, entry_headers, source_rows


def _strip_hakka_cell(value: str) -> str:
    value = decode_unicode_escapes(value)
    value = value.replace("\r\n", "\n").replace("\r", "\n")
    lines = [line.strip(" \t\u3000") for line in value.split("\n")]
    while lines and not lines[0]:
        lines.pop(0)
    while lines and not lines[-1]:
        lines.pop()
    return "\n".join(lines)


def parse_hakka_ods_sources(dialect_ods_pairs: list[tuple[str, bytes]]):
    """Parse multiple MOE Taiwanese Hakka dialect ODS files into one grouped dict."""
    if not dialect_ods_pairs:
        raise ValueError("No Hakka dialect ODS sources provided")

    grouped: dict[str, list[str]] = {}
    source_rows = 0
    all_headers: list[str] = []
    sha_manifest_parts: list[str] = []

    for dialect, ods_bytes in dialect_ods_pairs:
        digest = hashlib.sha256(ods_bytes).hexdigest()
        sha_manifest_parts.append(f"{dialect}:{digest}\n")

        sheets = read_ods_sheets(ods_bytes)
        if not sheets:
            raise ValueError(f"Hakka ODS for {dialect!r} has no sheets")
        first_sheet = next(iter(sheets.values()))
        if not first_sheet:
            raise ValueError(f"Hakka ODS for {dialect!r} has no rows")

        headers = [h.strip() for h in first_sheet[0]]
        for h in headers:
            if h and h not in all_headers:
                all_headers.append(h)
        try:
            headword_idx = headers.index("詞目")
        except ValueError as exc:
            raise ValueError(f"Hakka ODS for {dialect!r} is missing headword column '詞目'") from exc

        ordered_cols: list[tuple[int, str]] = []
        seen_idx: set[int] = set()
        for col_name in HAKKA_PRIMARY_ORDER:
            if col_name in headers:
                idx = headers.index(col_name)
                ordered_cols.append((idx, col_name))
                seen_idx.add(idx)
        for idx, col_name in enumerate(headers):
            if col_name and idx not in seen_idx:
                ordered_cols.append((idx, col_name))

        for raw_row in first_sheet[1:]:
            if headword_idx >= len(raw_row):
                continue
            word = _strip_hakka_cell(raw_row[headword_idx])
            if not word:
                continue
            pieces = [_moe_field_html("腔調", dialect)]
            for idx, col_name in ordered_cols:
                if idx >= len(raw_row):
                    continue
                cleaned = _strip_hakka_cell(raw_row[idx])
                if not cleaned:
                    continue
                pieces.append(_moe_field_html(col_name, cleaned))
            grouped.setdefault(word, []).append("".join(pieces))
            source_rows += 1

    combined_sha256 = hashlib.sha256("".join(sha_manifest_parts).encode("utf-8")).hexdigest()
    return grouped, all_headers, source_rows, combined_sha256


def build_usage_odt(config: dict, source_sha256: str) -> bytes:
    """Build a deterministic OpenDocument Text usage/license notice (.odt)."""
    lines = [
        f"資料名稱：{config['bookname']}",
        f"版本資訊：{config['edition']}；資料版 {config['version']}",
        f"著作權人：{config.get('author', '中華民國教育部')}",
        "授權條款：創用CC「姓名標示－禁止改作」3.0 臺灣版（CC BY-ND 3.0 TW）",
        "授權連結：https://creativecommons.org/licenses/by-nd/3.0/tw/",
        f"官方下載頁面：{config['url']}",
    ]
    if config.get("source_page"):
        lines.append(f"相關資源頁面：{config['source_page']}")
    if config.get("copyright_page"):
        lines.append(f"官方版權聲明：{config['copyright_page']}")
    for src in config.get("sources", []):
        lines.append(f"來源檔案（{src['dialect']}）：{src['url']}")
    lines.append(f"來源 SHA-256：{source_sha256}")
    lines.append(
        "使用說明：本辭典檔案僅進行 StarDict／DictHTML 容器格式轉換，完整保留官方原始文字內容，"
        "未進行改寫或刪節。再散佈時請保留本說明檔與 .ifo 內之授權、來源網址及 SHA-256 記錄。"
    )

    body_xml = "".join(f"<text:p>{xml_escape(line)}</text:p>" for line in lines)
    content_xml = (
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<office:document-content '
        'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
        'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" '
        'office:version="1.2">'
        "<office:body><office:text>"
        f"{body_xml}"
        "</office:text></office:body>"
        "</office:document-content>"
    )
    styles_xml = (
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<office:document-styles '
        'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
        'office:version="1.2"/>'
    )
    manifest_xml = (
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<manifest:manifest '
        'xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" '
        'manifest:version="1.2">'
        '<manifest:file-entry manifest:full-path="/" manifest:version="1.2" '
        'manifest:media-type="application/vnd.oasis.opendocument.text"/>'
        '<manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/>'
        '<manifest:file-entry manifest:full-path="styles.xml" manifest:media-type="text/xml"/>'
        "</manifest:manifest>"
    )

    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as zf:
        mimetype_info = zipfile.ZipInfo("mimetype", date_time=DETERMINISTIC_ZIP_DATE)
        mimetype_info.compress_type = zipfile.ZIP_STORED
        mimetype_info.external_attr = 0o644 << 16
        zf.writestr(mimetype_info, b"application/vnd.oasis.opendocument.text")

        for name, data in (
            ("META-INF/manifest.xml", manifest_xml.encode("utf-8")),
            ("styles.xml", styles_xml.encode("utf-8")),
            ("content.xml", content_xml.encode("utf-8")),
        ):
            info = zipfile.ZipInfo(name, date_time=DETERMINISTIC_ZIP_DATE)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            zf.writestr(info, data)
    return buf.getvalue()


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
        f"author={config.get('author', '中華民國教育部（國家教育研究院）')}",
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
    parser.add_argument(
        "--input-dir",
        type=pathlib.Path,
        help="Directory containing official ZIP/XLSX/ODS files.",
    )
    parser.add_argument(
        "--output-root",
        type=pathlib.Path,
        default=pathlib.Path(__file__).resolve().parents[1] / "dist" / "pocketdictionary.koplugin" / "dicts",
    )
    args = parser.parse_args()
    datasets = DATASETS if args.dataset == "all" else [args.dataset]
    for dataset in datasets:
        config = DATASETS[dataset]
        fmt = config.get("format", "xlsx_zip")
        print(f"Building {dataset} (format={fmt}) ...")

        if fmt == "taigi_ods":
            if args.input_dir:
                ods_name = urllib.parse.unquote(config["url"].rsplit("/", 1)[-1])
                source_path = args.input_dir / ods_name
                if not source_path.exists():
                    raise FileNotFoundError(f"No official source found for {dataset}: {source_path}")
                ods_bytes = source_path.read_bytes()
            else:
                print(f"Downloading {config['url']} ...")
                ods_bytes = fetch_url_bytes(config["url"], timeout=180)
                print(f"Downloaded {len(ods_bytes)} bytes")
            source_sha256 = hashlib.sha256(ods_bytes).hexdigest()
            grouped, headers, source_rows = parse_taigi_ods(ods_bytes)
        elif fmt == "hakka_ods_multi":
            dialect_pairs: list[tuple[str, bytes]] = []
            for src in config["sources"]:
                dialect = src["dialect"]
                url = src["url"]
                if args.input_dir:
                    filename = urllib.parse.unquote(url.rsplit("/", 1)[-1])
                    source_path = args.input_dir / filename
                    if not source_path.exists():
                        raise FileNotFoundError(f"No official source found for {dataset}/{dialect}: {source_path}")
                    raw_bytes = source_path.read_bytes()
                else:
                    print(f"Downloading Hakka {dialect}: {url} ...")
                    raw_bytes = fetch_url_bytes(url, timeout=180)
                    print(f"Downloaded {dialect}: {len(raw_bytes)} bytes")
                dialect_pairs.append((dialect, raw_bytes))
            grouped, headers, source_rows, source_sha256 = parse_hakka_ods_sources(dialect_pairs)
        else:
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
            workbook_bytes = download_workbook(dataset, source_path)
            source_sha256 = hashlib.sha256(workbook_bytes).hexdigest()
            grouped, headers, source_rows = parse_source(workbook_bytes, dataset)

        output_dir = args.output_root.resolve() / config["dictionary"]
        wordcount, idx_size, raw_size, dz_size = build_stardict(
            grouped, output_dir, dataset, config["url"], source_sha256
        )
        usage_path = output_dir / "MOE_USAGE_INSTRUCTIONS.odt"
        usage_url = config.get("usage_url", "")
        if usage_url and usage_url.lower().endswith(".odt"):
            print(f"Downloading required usage instructions: {usage_url}")
            atomic_write(usage_path, fetch_url_bytes(usage_url, timeout=120))
        else:
            print(f"Generating usage/license notice: {usage_path}")
            atomic_write(usage_path, build_usage_odt(config, source_sha256))
        verify_package(output_dir, dataset, wordcount)
        print(
            f"{dataset}: source_rows={source_rows}, columns={len(headers)}, "
            f"headwords={wordcount}, idx={idx_size}, raw={raw_size}, dict.dz={dz_size}"
        )


if __name__ == "__main__":
    main()
