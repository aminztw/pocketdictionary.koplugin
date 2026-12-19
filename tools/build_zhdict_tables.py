#!/usr/bin/env python3
"""Build offline Traditional/Simplified and Taiwan variant lookup tables from pinned OpenCC data.

Only Python standard library modules are required. Source data is pinned to BYVoid/OpenCC
tag ver.1.1.9 so regeneration is deterministic and reproducible.
"""

from __future__ import annotations

import argparse
import os
import pathlib
import subprocess
import tempfile

OPENCC_REPOSITORY = "https://github.com/BYVoid/OpenCC.git"
OPENCC_TAG = "ver.1.1.9"
OPENCC_REVISION = "556ed22496d650bd0b13b6c163be9814637970ae"

ROOT = pathlib.Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = ROOT / "zhdict_tables.tsv"

# Common Taiwan / Traditional print variant pairs that frequently appear in books.
CURATED_VARIANT_PAIRS = (
    ("台", "臺"),
    ("裡", "裏"),
    ("為", "爲"),
    ("著", "着"),
    ("線", "綫"),
    ("峰", "峯"),
    ("眾", "衆"),
    ("啟", "啓"),
    ("衛", "衞"),
    ("溫", "温"),
    ("真", "眞"),
    ("群", "羣"),
    ("強", "强"),
    ("教", "敎"),
    ("研", "硏"),
    ("匯", "滙"),
    ("恆", "恒"),
    ("淨", "凈"),
    ("說", "説"),
)

CURATED_VARIANT_PHRASES = (
    ("臺灣", "台灣"),
    ("台灣", "臺灣"),
    ("裏面", "裡面"),
    ("裡面", "裏面"),
    ("甚麼", "什麼"),
    ("什麼", "甚麼"),
    ("爲什麼", "為什麼"),
    ("為什麼", "爲什麼"),
)


def verify_opencc_repo(repo: pathlib.Path) -> pathlib.Path:
    actual = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip()
    if actual != OPENCC_REVISION:
        raise SystemExit(f"Expected OpenCC at {OPENCC_REVISION}, got {actual}")
    dict_dir = repo / "data" / "dictionary"
    if not dict_dir.is_dir():
        raise SystemExit(f"Missing OpenCC dictionary directory: {dict_dir}")
    return dict_dir


def load_opencc_entries(path: pathlib.Path) -> list[tuple[str, list[str]]]:
    entries: list[tuple[str, list[str]]] = []
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) < 2:
            continue
        source = parts[0].strip()
        targets: list[str] = []
        for candidate in parts[1].split():
            if candidate and candidate not in targets:
                targets.append(candidate)
        if source and targets:
            entries.append((source, targets))
    return entries


def build_char_map(
    entries: list[tuple[str, list[str]]],
    limit: int,
) -> dict[str, list[str]]:
    result: dict[str, list[str]] = {}
    for source, targets in entries:
        if len(source) != 1:
            continue
        cleaned = [t for t in targets if len(t) == 1][:limit]
        if cleaned and any(t != source for t in cleaned):
            existing = result.setdefault(source, [])
            for item in cleaned:
                if item not in existing and len(existing) < limit:
                    existing.append(item)
    return result


def greedy_convert(
    text: str,
    phrases: dict[str, str],
    char_map: dict[str, list[str]],
    max_phrase_len: int,
) -> str:
    out: list[str] = []
    i = 0
    n = len(text)
    while i < n:
        matched = False
        upper = min(max_phrase_len, n - i)
        for length in range(upper, 1, -1):
            sub = text[i : i + length]
            if sub in phrases:
                out.append(phrases[sub])
                i += length
                matched = True
                break
        if not matched:
            ch = text[i]
            out.append(char_map[ch][0] if ch in char_map else ch)
            i += 1
    return "".join(out)


def naive_char_convert(text: str, char_map: dict[str, list[str]]) -> str:
    return "".join(char_map[ch][0] if ch in char_map else ch for ch in text)


def build_phrase_overrides(
    entries: list[tuple[str, list[str]]],
    char_map: dict[str, list[str]],
    min_len: int = 2,
    max_len: int = 4,
) -> dict[str, str]:
    candidates_by_len: dict[int, list[tuple[str, str]]] = {}
    seen_sources: set[str] = set()
    for source, targets in entries:
        if not (min_len <= len(source) <= max_len) or source in seen_sources:
            continue
        primary = targets[0]
        if not primary:
            continue
        seen_sources.add(source)
        candidates_by_len.setdefault(len(source), []).append((source, primary))

    overrides: dict[str, str] = {}
    for length in range(min_len, max_len + 1):
        for source, primary in sorted(candidates_by_len.get(length, [])):
            # Only keep phrase overrides that differ from greedy conversion using
            # char_map + shorter kept phrases (< length). Preserves identity
            # exceptions (e.g. 皇后 -> 皇后) while dropping compositional compounds.
            if greedy_convert(source, overrides, char_map, length - 1) != primary:
                overrides[source] = primary
    return overrides


def add_variant_mapping(var_map: dict[str, list[str]], src: str, dst: str, limit: int = 3) -> None:
    if not src or not dst or src == dst or len(src) != 1 or len(dst) != 1:
        return
    targets = var_map.setdefault(src, [])
    if dst not in targets and len(targets) < limit:
        targets.append(dst)


def build_variant_maps(dict_dir: pathlib.Path) -> tuple[dict[str, list[str]], dict[str, str]]:
    tw_vars = load_opencc_entries(dict_dir / "TWVariants.txt")
    tw_rev_phrases = load_opencc_entries(dict_dir / "TWVariantsRevPhrases.txt")

    var_char: dict[str, list[str]] = {}
    # Load curated common print pairs first so preferred variants stay primary, then OpenCC tables.
    for a, b in CURATED_VARIANT_PAIRS:
        if a == b:
            continue
        add_variant_mapping(var_char, a, b)
        add_variant_mapping(var_char, b, a)

    for source, targets in tw_vars:
        if len(source) == 1:
            for target in targets:
                add_variant_mapping(var_char, source, target)
                add_variant_mapping(var_char, target, source)

    var_phrase: dict[str, str] = {}
    for source, targets in tw_rev_phrases:
        if 2 <= len(source) <= 6:
            primary = targets[0]
            if primary != naive_char_convert(source, var_char):
                var_phrase[source] = primary

    for src, dst in CURATED_VARIANT_PHRASES:
        if src != dst:
            var_phrase[src] = dst

    return var_char, var_phrase


def write_tsv(
    output: pathlib.Path,
    sections: list[tuple[str, dict[str, str]]],
) -> int:
    lines = [
        "# zhdict conversion tables generated from BYVoid/OpenCC",
        f"# OpenCC tag={OPENCC_TAG} revision={OPENCC_REVISION}",
    ]
    for section_name, mapping in sections:
        lines.append(f"[{section_name}]")
        for key in sorted(mapping):
            value = mapping[key]
            lines.append(f"{key}\t{value}")

    content = "\n".join(lines) + "\n"
    output.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=output.name + ".", suffix=".tmp", dir=output.parent)
    os.close(fd)
    tmp_path = pathlib.Path(tmp_name)
    try:
        tmp_path.write_text(content, encoding="utf-8", newline="\n")
        os.chmod(tmp_path, 0o644)
        os.replace(tmp_path, output)
    except BaseException:
        tmp_path.unlink(missing_ok=True)
        raise
    return len(content.encode("utf-8"))


def build_tables(dict_dir: pathlib.Path, output: pathlib.Path) -> None:
    s2t_char = build_char_map(load_opencc_entries(dict_dir / "STCharacters.txt"), limit=3)
    t2s_char = build_char_map(load_opencc_entries(dict_dir / "TSCharacters.txt"), limit=2)
    s2t_phrase = build_phrase_overrides(load_opencc_entries(dict_dir / "STPhrases.txt"), s2t_char)
    t2s_phrase = build_phrase_overrides(load_opencc_entries(dict_dir / "TSPhrases.txt"), t2s_char)
    var_char, var_phrase = build_variant_maps(dict_dir)

    sections: list[tuple[str, dict[str, str]]] = [
        ("s2t_char", {k: " ".join(v) for k, v in s2t_char.items()}),
        ("t2s_char", {k: " ".join(v) for k, v in t2s_char.items()}),
        ("s2t_phrase", s2t_phrase),
        ("t2s_phrase", t2s_phrase),
        ("var_char", {k: " ".join(v) for k, v in var_char.items()}),
        ("var_phrase", var_phrase),
    ]
    total_bytes = write_tsv(output, sections)
    for name, mapping in sections:
        print(f"{name}: {len(mapping)} entries")
    print(f"Wrote {output} ({total_bytes} bytes)")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--opencc-dir",
        type=pathlib.Path,
        help="Existing OpenCC git checkout pinned to ver.1.1.9 (otherwise cloned temporarily).",
    )
    parser.add_argument(
        "--output",
        type=pathlib.Path,
        default=DEFAULT_OUTPUT,
        help=f"Output TSV path (default: {DEFAULT_OUTPUT})",
    )
    args = parser.parse_args()

    if args.opencc_dir is not None:
        dict_dir = verify_opencc_repo(args.opencc_dir.resolve())
        build_tables(dict_dir, args.output.resolve())
        return

    with tempfile.TemporaryDirectory(prefix="opencc-zhdict-") as tmpdir:
        clone_dir = pathlib.Path(tmpdir) / "OpenCC"
        subprocess.run(
            [
                "git",
                "clone",
                "--quiet",
                "--depth",
                "1",
                "--branch",
                OPENCC_TAG,
                OPENCC_REPOSITORY,
                str(clone_dir),
            ],
            check=True,
        )
        dict_dir = verify_opencc_repo(clone_dir)
        build_tables(dict_dir, args.output.resolve())


if __name__ == "__main__":
    main()
