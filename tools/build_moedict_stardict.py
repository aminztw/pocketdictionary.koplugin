#!/usr/bin/env python3
"""Legacy g0v Moedict builder and shared StarDict/dictzip helpers.

The release path now uses build_moe_official_stardict.py with current official
MOE XLSX data. This file remains as a reproducible legacy g0v builder and
provides ascii_lower_bytes(), atomic_write(), and write_dictzip() to the
current builder.
"""

from __future__ import annotations

import argparse
import gzip
import html
import json
import lzma
import os
import pathlib
import struct
import tempfile
import urllib.request
import zlib
from typing import Any

MOEDICT_COMMIT = "a6dc997417507eb510fc29822bc514de2c92728c"
MOEDICT_URL = (
    f"https://raw.githubusercontent.com/g0v/moedict-data/{MOEDICT_COMMIT}/dict-revised.json.xz"
)
DEFAULT_BOOKNAME = "萌典（教育部重編國語辭典修訂本）"
DEFAULT_OUTPUT_DIR = pathlib.Path(__file__).resolve().parents[1] / "dist" / "pocketdictionary.koplugin" / "dicts" / "moedict"
DICTZIP_CHLEN = 58315


def esc(value: Any) -> str:
    return html.escape(str(value), quote=False)


def ascii_lower_bytes(data: bytes) -> bytes:
    """Match StarDict's stardict_strcmp: lowercase only ASCII A-Z."""
    return bytes((b + 32) if 65 <= b <= 90 else b for b in data)


def format_entry_html(entry: dict[str, Any]) -> str:
    parts: list[str] = []

    radical_raw = str(entry.get("radical") or "").strip()
    non_rad = entry.get("non_radical_stroke_count")
    total_strokes = entry.get("stroke_count")
    info_bits: list[str] = []
    if radical_raw:
        info_bits.append(f"部首：{esc(radical_raw)}")
    if isinstance(non_rad, int) and (radical_raw or non_rad > 0):
        info_bits.append(f"部首外筆畫：{non_rad}")
    if isinstance(total_strokes, int) and (radical_raw or total_strokes > 0):
        info_bits.append(f"總筆畫：{total_strokes}")
    if info_bits:
        parts.append(f'<div class="moe-meta">{"　".join(info_bits)}</div>')

    heteronyms = entry.get("heteronyms") or []
    for h in heteronyms:
        if not isinstance(h, dict):
            continue
        reading_bits: list[str] = []
        bopomofo = str(h.get("bopomofo") or "").strip()
        pinyin = str(h.get("pinyin") or "").strip()
        if bopomofo:
            reading_bits.append(f"<b>{esc(bopomofo)}</b>")
        if pinyin:
            reading_bits.append(esc(pinyin))
        if reading_bits:
            parts.append(f'<div class="moe-reading">{"　".join(reading_bits)}</div>')

        defs = h.get("definitions") or []
        def_items: list[str] = []
        for d in defs:
            if not isinstance(d, dict):
                continue
            item_parts: list[str] = []
            pos = str(d.get("type") or "").strip()
            text = str(d.get("def") or "").strip()
            if pos:
                item_parts.append(f"<b>[{esc(pos)}]</b> ")
            if text:
                item_parts.append(esc(text))

            examples = d.get("example") or []
            if isinstance(examples, str):
                examples = [examples]
            for ex in examples:
                if ex:
                    item_parts.append(f"<br/>{esc(ex)}")

            quotes = d.get("quote") or []
            if isinstance(quotes, str):
                quotes = [quotes]
            for q in quotes:
                if q:
                    item_parts.append(f"<br/>{esc(q)}")

            links = d.get("link") or []
            if isinstance(links, str):
                links = [links]
            for lnk in links:
                if lnk:
                    item_parts.append(f"<br/>{esc(lnk)}")

            syns = d.get("synonyms")
            if isinstance(syns, list):
                syn_text = "、".join(str(x) for x in syns if x)
            else:
                syn_text = str(syns or "").strip()
            if syn_text:
                item_parts.append(f"<br/>似：{esc(syn_text)}")

            ants = d.get("antonyms")
            if isinstance(ants, list):
                ant_text = "、".join(str(x) for x in ants if x)
            else:
                ant_text = str(ants or "").strip()
            if ant_text:
                item_parts.append(f"<br/>反：{esc(ant_text)}")

            if item_parts:
                def_items.append(f"<li>{''.join(item_parts)}</li>")

        if def_items:
            parts.append(f"<ol>{''.join(def_items)}</ol>")

    return "".join(parts)


def write_dictzip(raw_dict: bytes, out_path: pathlib.Path, chlen: int = DICTZIP_CHLEN) -> int:
    total_len = len(raw_dict)
    crc = zlib.crc32(raw_dict) & 0xFFFFFFFF

    chunks: list[bytes] = []
    chunk_lengths: list[int] = []
    for offset in range(0, total_len, chlen):
        piece = raw_dict[offset : offset + chlen]
        comp = zlib.compressobj(level=9, method=zlib.DEFLATED, wbits=-zlib.MAX_WBITS)
        compressed = comp.compress(piece) + comp.flush(zlib.Z_FULL_FLUSH)
        if len(compressed) >= 65536:
            raise ValueError(f"Compressed dictzip chunk at {offset} exceeds uint16 limit: {len(compressed)}")
        chunks.append(compressed)
        chunk_lengths.append(len(compressed))

    chcnt = len(chunk_lengths)
    # RA subfield: ver(2) + chlen(2) + chcnt(2) + lengths(2 * chcnt)
    ra_body = struct.pack("<HHH", 1, chlen, chcnt) + struct.pack(f"<{chcnt}H", *chunk_lengths)
    subfield_header = b"RA" + struct.pack("<H", len(ra_body))
    extra = subfield_header + ra_body
    if len(extra) > 65535:
        raise ValueError(f"dictzip FEXTRA header exceeds 65535 bytes: {len(extra)}")

    # RFC 1952 gzip header with FEXTRA (0x04), MTIME=0, XFL=2 (max compression), OS=3 (Unix)
    gz_header = struct.pack("<4sLBB", b"\x1f\x8b\x08\x04", 0, 2, 3) + struct.pack("<H", len(extra)) + extra
    eof_block = b"\x03\x00"  # DEFLATE BFINAL=1, BTYPE=01, empty EOB
    gz_trailer = struct.pack("<II", crc, total_len & 0xFFFFFFFF)

    payload = gz_header + b"".join(chunks) + eof_block + gz_trailer
    atomic_write(out_path, payload)
    return len(payload)


def atomic_write(path: pathlib.Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=path.name + ".", suffix=".tmp", dir=path.parent)
    os.close(fd)
    tmp_path = pathlib.Path(tmp_name)
    try:
        tmp_path.write_bytes(data)
        os.chmod(tmp_path, 0o644)
        os.replace(tmp_path, path)
    except BaseException:
        tmp_path.unlink(missing_ok=True)
        raise


def load_entries(input_path: pathlib.Path | None) -> list[dict[str, Any]]:
    if input_path is not None:
        raw = input_path.read_bytes()
        if input_path.suffix == ".xz":
            raw = lzma.decompress(raw)
        return json.loads(raw.decode("utf-8"))

    print(f"Downloading {MOEDICT_URL} ...")
    with urllib.request.urlopen(MOEDICT_URL, timeout=120) as resp:
        compressed = resp.read()
    print(f"Downloaded {len(compressed)} bytes; decompressing ...")
    raw = lzma.decompress(compressed)
    return json.loads(raw.decode("utf-8"))


def build_stardict(
    entries: list[dict[str, Any]],
    output_dir: pathlib.Path,
    bookname: str,
) -> tuple[int, int, int, int]:
    merged: dict[str, list[str]] = {}
    for entry in entries:
        if not isinstance(entry, dict):
            continue
        title = entry.get("title")
        if not isinstance(title, str) or not title:
            continue
        body = format_entry_html(entry)
        if not body:
            continue
        merged.setdefault(title, []).append(body)

    # Sort strictly by StarDict's stardict_strcmp (ASCII-lowercased bytes, then raw bytes).
    sorted_items: list[tuple[bytes, bytes]] = []
    for title, bodies in merged.items():
        word_bytes = title.encode("utf-8")
        if b"\x00" in word_bytes:
            continue
        html_body = '<hr class="moe-sep"/>'.join(bodies).encode("utf-8")
        sorted_items.append((word_bytes, html_body))

    sorted_items.sort(key=lambda pair: (ascii_lower_bytes(pair[0]), pair[0]))

    dict_chunks: list[bytes] = []
    idx_chunks: list[bytes] = []
    offset = 0
    for word_bytes, body_bytes in sorted_items:
        size = len(body_bytes)
        dict_chunks.append(body_bytes)
        idx_chunks.append(word_bytes + b"\x00" + struct.pack(">II", offset, size))
        offset += size

    raw_dict = b"".join(dict_chunks)
    raw_idx = b"".join(idx_chunks)
    wordcount = len(sorted_items)
    idxfilesize = len(raw_idx)

    dz_path = output_dir / "moedict.dict.dz"
    idx_path = output_dir / "moedict.idx"
    ifo_path = output_dir / "moedict.ifo"

    dz_size = write_dictzip(raw_dict, dz_path)
    atomic_write(idx_path, raw_idx)

    ifo_lines = [
        "StarDict's dict ifo file",
        "version=2.4.2",
        f"wordcount={wordcount}",
        f"idxfilesize={idxfilesize}",
        f"bookname={bookname}",
        "author=中華民國教育部（國家教育研究院）／g0v moedict-data",
        (
            "description=教育部《重編國語辭典修訂本》（中華民國110年11月臺灣學術網路第六版），"
            "採創用CC 姓名標示－禁止改作 臺灣3.0版（CC BY-ND 3.0 TW）釋出；"
            f"資料來源 g0v/moedict-data {MOEDICT_COMMIT[:12]}（CC0）。"
        ),
        "sametypesequence=h",
    ]
    ifo_bytes = ("\n".join(ifo_lines) + "\n").encode("utf-8")
    atomic_write(ifo_path, ifo_bytes)
    return wordcount, idxfilesize, len(raw_dict), dz_size


def read_dictzip_ra(dz_bytes: bytes) -> tuple[int, int, list[int]]:
    if dz_bytes[:2] != b"\x1f\x8b" or (dz_bytes[3] & 0x04) == 0:
        raise AssertionError("dict.dz missing gzip/FEXTRA header")
    xlen = struct.unpack_from("<H", dz_bytes, 10)[0]
    pos = 12
    end = 12 + xlen
    while pos + 4 <= end:
        si = dz_bytes[pos : pos + 2]
        slen = struct.unpack_from("<H", dz_bytes, pos + 2)[0]
        body = dz_bytes[pos + 4 : pos + 4 + slen]
        if si == b"RA":
            ver, chlen, chcnt = struct.unpack_from("<HHH", body, 0)
            if ver != 1:
                raise AssertionError(f"unexpected RA version: {ver}")
            lengths = list(struct.unpack_from(f"<{chcnt}H", body, 6))
            return end, chlen, lengths
        pos += 4 + slen
    raise AssertionError("dict.dz missing RA subfield")


def random_access_read(
    dz_bytes: bytes,
    data_start: int,
    chlen: int,
    chunk_lengths: list[int],
    offset: int,
    size: int,
) -> bytes:
    chunk_offsets: list[int] = []
    cur = data_start
    for clen in chunk_lengths:
        chunk_offsets.append(cur)
        cur += clen

    first_chunk = offset // chlen
    last_chunk = (offset + size - 1) // chlen
    out = bytearray()
    for cidx in range(first_chunk, last_chunk + 1):
        start = chunk_offsets[cidx]
        comp_slice = dz_bytes[start : start + chunk_lengths[cidx]]
        dec = zlib.decompressobj(-zlib.MAX_WBITS)
        out.extend(dec.decompress(comp_slice) + dec.flush())
    rel = offset - (first_chunk * chlen)
    return bytes(out[rel : rel + size])


def parse_ifo(ifo_path: pathlib.Path) -> dict[str, str]:
    meta: dict[str, str] = {}
    for line in ifo_path.read_text(encoding="utf-8").splitlines()[1:]:
        if "=" in line:
            k, v = line.split("=", 1)
            meta[k.strip()] = v.strip()
    return meta


def parse_idx(idx_bytes: bytes) -> tuple[list[tuple[bytes, int, int]], dict[str, tuple[int, int]]]:
    records: list[tuple[bytes, int, int]] = []
    lookup: dict[str, tuple[int, int]] = {}
    pos = 0
    total = len(idx_bytes)
    while pos < total:
        nul = idx_bytes.index(b"\x00", pos)
        word = idx_bytes[pos:nul]
        offset, size = struct.unpack_from(">II", idx_bytes, nul + 1)
        records.append((word, offset, size))
        lookup[word.decode("utf-8")] = (offset, size)
        pos = nul + 9
    return records, lookup


def verify_stardict(output_dir: pathlib.Path) -> None:
    ifo_path = output_dir / "moedict.ifo"
    idx_path = output_dir / "moedict.idx"
    dz_path = output_dir / "moedict.dict.dz"

    meta = parse_ifo(ifo_path)
    idx_bytes = idx_path.read_bytes()
    dz_bytes = dz_path.read_bytes()

    assert int(meta["idxfilesize"]) == len(idx_bytes), "idxfilesize mismatch"
    records, lookup = parse_idx(idx_bytes)
    assert int(meta["wordcount"]) == len(records), "wordcount mismatch"

    # Verify strict stardict_strcmp ordering.
    prev_key: tuple[bytes, bytes] | None = None
    for word, _, _ in records:
        key = (ascii_lower_bytes(word), word)
        if prev_key is not None and key <= prev_key:
            raise AssertionError(f"idx not strictly sorted at {word!r}")
        prev_key = key

    # Full sequential gzip integrity check.
    with gzip.open(dz_path, "rb") as gz:
        full_raw = gz.read()
    expected_len = sum(size for _, _, size in records)
    assert len(full_raw) == expected_len, f"decompressed size mismatch: {len(full_raw)} != {expected_len}"

    # Random-access RA chunk lookup checks.
    data_start, chlen, chunk_lengths = read_dictzip_ra(dz_bytes)
    test_cases = [
        ("圖書館", "圖書"),
        ("臺灣", "臺"),
        ("頭髮", "頭"),
    ]
    for word, must_contain in test_cases:
        assert word in lookup, f"missing expected word: {word}"
        offset, size = lookup[word]
        payload = random_access_read(dz_bytes, data_start, chlen, chunk_lengths, offset, size).decode("utf-8")
        assert payload and must_contain in payload, f"bad definition for {word}: {payload[:120]!r}"

    # Verify last entry random-access read crosses final chunk cleanly.
    last_word, last_off, last_size = records[-1]
    last_payload = random_access_read(dz_bytes, data_start, chlen, chunk_lengths, last_off, last_size)
    assert last_payload == full_raw[last_off : last_off + last_size], f"last entry mismatch: {last_word!r}"

    print(
        f"Verified StarDict: {len(records)} entries, {len(chunk_lengths)} dictzip chunks, "
        "random-access & gzip CRC OK"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=pathlib.Path, help="Local dict-revised.json or dict-revised.json.xz path.")
    parser.add_argument(
        "--output-dir",
        type=pathlib.Path,
        default=DEFAULT_OUTPUT_DIR,
        help=f"Output directory for moedict.ifo/.idx/.dict.dz (default: {DEFAULT_OUTPUT_DIR})",
    )
    parser.add_argument("--bookname", default=DEFAULT_BOOKNAME, help="StarDict bookname.")
    parser.add_argument("--no-verify", action="store_true", help="Skip built-in verification.")
    args = parser.parse_args()

    entries = load_entries(args.input.resolve() if args.input else None)
    print(f"Loaded {len(entries)} JSON entries; building StarDict in {args.output_dir} ...")
    wordcount, idx_size, raw_size, dz_size = build_stardict(entries, args.output_dir.resolve(), args.bookname)
    print(
        f"Wrote moedict: wordcount={wordcount}, idx={idx_size} bytes, "
        f"raw_dict={raw_size} bytes, dict.dz={dz_size} bytes"
    )
    if not args.no_verify:
        verify_stardict(args.output_dir.resolve())


if __name__ == "__main__":
    main()
