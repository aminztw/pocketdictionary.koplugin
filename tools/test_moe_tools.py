#!/usr/bin/env python3
"""Unit tests for MOE dictionary dataset config, update checker, and packager."""

from __future__ import annotations

import gzip
import hashlib
import io
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
import zipfile

TOOLS_DIR = pathlib.Path(__file__).resolve().parent
REPO_ROOT = TOOLS_DIR.parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import build_moe_official_kobo
import build_moe_official_stardict
import check_moe_updates
import package_moe_dicts

LOCALES = ("zh_TW", "zh_CN", "en", "ja", "ko")
MANDARIN_KEYS = ("revised", "concised", "idioms", "mini")
DATASET_KEYS = ("revised", "concised", "idioms", "mini", "taigi", "hakka")


def _make_ods_bytes(sheets: dict[str, list[list[object]]]) -> bytes:
    """Create a minimal ODS spreadsheet in memory.

    Cells may be strings or ("float", "123") tuples to mimic kautian.ods numeric IDs.
    """
    from xml.sax.saxutils import escape as xml_escape

    tables_xml = []
    for sheet_name, rows in sheets.items():
        row_xml = []
        for row in rows:
            cell_xml = []
            for cell in row:
                if isinstance(cell, tuple) and cell[0] == "float":
                    cell_xml.append(
                        f'<table:table-cell office:value-type="float" office:value="{xml_escape(cell[1])}"/>'
                    )
                else:
                    text = str(cell)
                    if "\n" in text:
                        ps = "".join(f"<text:p>{xml_escape(part)}</text:p>" for part in text.split("\n"))
                    else:
                        ps = f"<text:p>{xml_escape(text)}</text:p>"
                    cell_xml.append(f'<table:table-cell office:value-type="string">{ps}</table:table-cell>')
            row_xml.append("<table:table-row>" + "".join(cell_xml) + "</table:table-row>")
        tables_xml.append(
            f'<table:table table:name="{xml_escape(sheet_name)}">'
            + "".join(row_xml)
            + "</table:table>"
        )
    content_xml = (
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<office:document-content '
        'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
        'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" '
        'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0">'
        "<office:body><office:spreadsheet>"
        + "".join(tables_xml)
        + "</office:spreadsheet></office:body></office:document-content>"
    )
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("content.xml", content_xml.encode("utf-8"))
    return buf.getvalue()


def make_mock_html(versions: dict[str, str], odt_versions: dict[str, str] | None = None) -> str:
    odt_versions = odt_versions or {
        "revised": "10312",
        "concised": "10312",
        "idioms": "10409",
        "mini": "10312",
    }
    links = [
        # Include an older link for revised to ensure newest version selection works.
        '<a href="download/dict_revised_2015_20250101.zip">Old Revised</a>',
    ]
    for key in MANDARIN_KEYS:
        ver = versions[key]
        odt_ver = odt_versions[key]
        links.append(f'<a href="download/dict_{key}_{ver}.zip">{key} zip</a>')
        links.append(f'<a href="{key}dict_{odt_ver}.odt">{key} odt</a>')
    return "<html><body>\n" + "\n".join(links) + "\n</body></html>\n"


class MoeToolsTests(unittest.TestCase):
    def test_datasets_json_and_builder_compatibility(self) -> None:
        datasets_path = TOOLS_DIR / "moe_datasets.json"
        data = json.loads(datasets_path.read_text(encoding="utf-8"))

        self.assertEqual(set(data.keys()), set(DATASET_KEYS))
        self.assertEqual(build_moe_official_stardict.DATASETS, data)

        orders = []
        recommended_keys = []
        for key in DATASET_KEYS:
            cfg = data[key]
            common_fields = (
                "version",
                "url",
                "bookname",
                "dictionary",
                "edition",
                "archive_prefix",
                "order",
                "recommended",
                "license",
                "title_i18n",
                "summary_i18n",
            )
            for field in common_fields:
                self.assertIn(field, cfg, f"Missing {field} in {key}")

            self.assertEqual(cfg["license"], "CC BY-ND 3.0 TW")
            fmt = cfg.get("format", "xlsx_zip")
            if fmt == "xlsx_zip":
                for field in ("zip_member", "headword", "usage_url"):
                    self.assertIn(field, cfg, f"Missing {field} in {key}")
                self.assertTrue(cfg["zip_member"].endswith(".xlsx"))
                self.assertIn(cfg["version"], cfg["url"])
                self.assertIn(cfg["version"], cfg["zip_member"])
            elif fmt == "taigi_ods":
                self.assertTrue(cfg["url"].endswith(".ods"))
            elif fmt == "hakka_ods_multi":
                self.assertIsInstance(cfg.get("sources"), list)
                self.assertEqual(len(cfg["sources"]), 6)
                for src in cfg["sources"]:
                    self.assertIn("dialect", src)
                    self.assertTrue(src["url"].endswith(".ods"))
            else:
                self.fail(f"Unknown dataset format {fmt!r} in {key}")

            orders.append(cfg["order"])
            if cfg["recommended"]:
                recommended_keys.append(key)

            for i18n_field in ("title_i18n", "summary_i18n"):
                mapping = cfg[i18n_field]
                self.assertEqual(set(mapping.keys()), set(LOCALES))
                for loc in LOCALES:
                    self.assertIsInstance(mapping[loc], str)
                    self.assertTrue(mapping[loc].strip(), f"Empty {i18n_field}.{loc} in {key}")

        self.assertEqual(sorted(orders), [1, 2, 3, 4, 5, 6])
        self.assertEqual(recommended_keys, ["revised"])

    def test_check_moe_updates_no_change(self) -> None:
        datasets = json.loads((TOOLS_DIR / "moe_datasets.json").read_text(encoding="utf-8"))
        versions = {key: datasets[key]["version"] for key in DATASET_KEYS}
        html_text = make_mock_html(versions)

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = pathlib.Path(tmpdir)
            html_file = tmp / "index.html"
            gh_out = tmp / "github_output.txt"
            summary_out = tmp / "summary.md"
            html_file.write_text(html_text, encoding="utf-8")

            proc = subprocess.run(
                [
                    sys.executable,
                    str(TOOLS_DIR / "check_moe_updates.py"),
                    "--html-file",
                    str(html_file),
                    "--github-output",
                    str(gh_out),
                    "--summary-out",
                    str(summary_out),
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            gh_text = gh_out.read_text(encoding="utf-8")
            self.assertIn("changed=false\n", gh_text)
            self.assertIn("summary<<EOF\n", gh_text)
            self.assertIn("Updates available: **No**", summary_out.read_text(encoding="utf-8"))

    def test_check_moe_updates_with_apply_on_temp_copies(self) -> None:
        datasets = json.loads((TOOLS_DIR / "moe_datasets.json").read_text(encoding="utf-8"))
        versions = {key: datasets[key]["version"] for key in DATASET_KEYS}
        versions["revised"] = "2015_20261215"
        versions["mini"] = "2019_20261215"
        odt_versions = {
            "revised": "11501",
            "concised": "10312",
            "idioms": "10409",
            "mini": "10312",
        }
        html_text = make_mock_html(versions, odt_versions=odt_versions)

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = pathlib.Path(tmpdir)
            html_file = tmp / "index.html"
            temp_datasets = tmp / "moe_datasets.json"
            temp_credits = tmp / "DICTIONARY_CREDITS.md"
            gh_out = tmp / "github_output.txt"
            summary_out = tmp / "summary.md"

            html_file.write_text(html_text, encoding="utf-8")
            shutil.copy2(TOOLS_DIR / "moe_datasets.json", temp_datasets)
            shutil.copy2(REPO_ROOT / "DICTIONARY_CREDITS.md", temp_credits)

            proc = subprocess.run(
                [
                    sys.executable,
                    str(TOOLS_DIR / "check_moe_updates.py"),
                    "--html-file",
                    str(html_file),
                    "--datasets-file",
                    str(temp_datasets),
                    "--credits-file",
                    str(temp_credits),
                    "--apply",
                    "--github-output",
                    str(gh_out),
                    "--summary-out",
                    str(summary_out),
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)

            gh_text = gh_out.read_text(encoding="utf-8")
            self.assertIn("changed=true\n", gh_text)
            self.assertIn("Updates available: **Yes**", summary_out.read_text(encoding="utf-8"))

            updated_datasets = json.loads(temp_datasets.read_text(encoding="utf-8"))
            self.assertEqual(updated_datasets["revised"]["version"], "2015_20261215")
            self.assertEqual(
                updated_datasets["revised"]["zip_member"],
                "dict_revised_2015_20261215.xlsx",
            )
            self.assertEqual(
                updated_datasets["revised"]["url"],
                "https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/respub/download/dict_revised_2015_20261215.zip",
            )
            self.assertEqual(
                updated_datasets["revised"]["usage_url"],
                "https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/respub/reviseddict_11501.odt",
            )
            self.assertEqual(updated_datasets["mini"]["version"], "2019_20261215")
            self.assertEqual(
                updated_datasets["concised"]["version"],
                datasets["concised"]["version"],
            )

            credits_text = temp_credits.read_text(encoding="utf-8")
            self.assertIn("`2015_20261215`", credits_text)
            self.assertIn("dict_revised_2015_20261215.zip", credits_text)
            self.assertIn("`2019_20261215`", credits_text)
            self.assertIn("dict_mini_2019_20261215.zip", credits_text)

    def test_check_moe_updates_missing_dataset_errors(self) -> None:
        html_text = '<a href="download/dict_revised_2015_20260929.zip">revised</a>'
        with self.assertRaises(ValueError):
            check_moe_updates.parse_moe_index(html_text)

    def test_package_moe_dicts_creates_zips_sha256_and_manifest(self) -> None:
        datasets = json.loads((TOOLS_DIR / "moe_datasets.json").read_text(encoding="utf-8"))
        base_url = "https://github.com/aminztw/pocketdictionary.koplugin/releases/download/dicts-latest"

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = pathlib.Path(tmpdir)
            input_root = tmp / "dicts"
            output_dir = tmp / "packages"

            expected_source_hashes: dict[str, str] = {}
            expected_wordcounts: dict[str, int] = {}
            expected_installed_sizes: dict[str, int] = {}

            for idx, key in enumerate(DATASET_KEYS, start=1):
                cfg = datasets[key]
                dictionary = cfg["dictionary"]
                stem = dictionary.replace("-", "_")
                folder = input_root / dictionary
                folder.mkdir(parents=True, exist_ok=True)

                source_sha = hashlib.sha256(f"source-{key}".encode("utf-8")).hexdigest()
                wordcount = 1000 * idx
                expected_source_hashes[key] = source_sha
                expected_wordcounts[key] = wordcount

                ifo_text = "\n".join(
                    [
                        "StarDict's dict ifo file",
                        "version=2.4.2",
                        f"wordcount={wordcount}",
                        "idxfilesize=123",
                        f"bookname={cfg['bookname']}",
                        "author=中華民國教育部（國家教育研究院）",
                        (
                            f"description={cfg['bookname']}；{cfg['edition']}；"
                            f"資料版 {cfg['version']}；採創用CC 姓名標示－禁止改作 臺灣3.0版（CC BY-ND 3.0 TW）。"
                            f" 官方資料：{cfg['url']}；來源 SHA-256：{source_sha}"
                        ),
                        "sametypesequence=h",
                    ]
                ) + "\n"

                ifo_path = folder / f"{stem}.ifo"
                idx_path = folder / f"{stem}.idx"
                dz_path = folder / f"{stem}.dict.dz"
                odt_path = folder / "MOE_USAGE_INSTRUCTIONS.odt"

                ifo_path.write_text(ifo_text, encoding="utf-8")
                idx_path.write_bytes(b"mock-idx-" + key.encode("utf-8"))
                dz_path.write_bytes(b"mock-dz-" + key.encode("utf-8"))
                odt_path.write_bytes(b"mock-odt-" + key.encode("utf-8"))

                expected_installed_sizes[key] = sum(
                    p.stat().st_size for p in (ifo_path, idx_path, dz_path, odt_path)
                )

            proc = subprocess.run(
                [
                    sys.executable,
                    str(TOOLS_DIR / "package_moe_dicts.py"),
                    "--input-root",
                    str(input_root),
                    "--output-dir",
                    str(output_dir),
                    "--release-base-url",
                    base_url,
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)

            manifest_path = output_dir / "dicts-manifest.json"
            self.assertTrue(manifest_path.is_file())
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))

            self.assertEqual(manifest["schema_version"], 1)
            self.assertRegex(manifest["updated_at"], r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")

            entries = manifest["dictionaries"]
            self.assertEqual(len(entries), 6)
            self.assertEqual(
                [e["dataset"] for e in entries],
                ["revised", "concised", "idioms", "mini", "taigi", "hakka"],
            )
            self.assertEqual([e["order"] for e in entries], [1, 2, 3, 4, 5, 6])

            for entry in entries:
                key = entry["dataset"]
                cfg = datasets[key]
                dictionary = cfg["dictionary"]
                stem = dictionary.replace("-", "_")
                archive_name = f"{cfg['archive_prefix']}-{cfg['version']}.zip"
                zip_path = output_dir / archive_name
                sha_path = output_dir / f"{archive_name}.sha256"

                self.assertTrue(zip_path.is_file())
                self.assertTrue(sha_path.is_file())

                actual_zip_sha = hashlib.sha256(zip_path.read_bytes()).hexdigest()
                self.assertEqual(
                    sha_path.read_text(encoding="utf-8").strip(),
                    f"{actual_zip_sha}  {archive_name}",
                )

                self.assertEqual(entry["id"], dictionary)
                self.assertEqual(entry["folder"], dictionary)
                self.assertEqual(entry["stem"], stem)
                self.assertEqual(entry["bookname"], cfg["bookname"])
                self.assertEqual(entry["title_i18n"], cfg["title_i18n"])
                self.assertEqual(entry["summary_i18n"], cfg["summary_i18n"])
                self.assertEqual(entry["recommended"], cfg["recommended"])
                self.assertEqual(entry["version"], cfg["version"])
                self.assertEqual(entry["edition"], cfg["edition"])
                self.assertEqual(entry["wordcount"], expected_wordcounts[key])
                self.assertEqual(entry["zip_size_bytes"], zip_path.stat().st_size)
                self.assertEqual(entry["installed_size_bytes"], expected_installed_sizes[key])
                self.assertEqual(entry["zip_sha256"], actual_zip_sha)
                self.assertEqual(entry["source_sha256"], expected_source_hashes[key])
                self.assertEqual(entry["license"], "CC BY-ND 3.0 TW")
                self.assertEqual(entry["archive"], archive_name)
                self.assertEqual(entry["url"], f"{base_url}/{archive_name}")

                with zipfile.ZipFile(zip_path, "r") as zf:
                    self.assertEqual(
                        set(zf.namelist()),
                        {
                            f"{dictionary}/{stem}.ifo",
                            f"{dictionary}/{stem}.idx",
                            f"{dictionary}/{stem}.dict.dz",
                            f"{dictionary}/MOE_USAGE_INSTRUCTIONS.odt",
                        },
                    )
                self.assertNotIn("kobo", entry)

    def test_build_moe_official_kobo_dictfile_and_verify_zip(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = pathlib.Path(tmpdir)
            stardict_root = tmp / "dicts"
            kobo_root = tmp / "kobo"
            dict_dir = stardict_root / "moedict-mini"

            grouped = {
                "臺灣": [
                    '<div class="moe-field"><b>字詞：</b>臺灣</div>'
                    '<div class="moe-field"><b>解釋：</b>第一行<br/>第二行</div>'
                ],
                "字典": [
                    '<div class="moe-field"><b>字詞：</b>字典</div>',
                    '<div class="moe-field"><b>解釋：</b>工具書\n換行測試</div>',
                ],
            }
            source_sha = hashlib.sha256(b"mini-source").hexdigest()
            build_moe_official_stardict.build_stardict(
                grouped,
                dict_dir,
                "mini",
                "https://example.invalid/mini.zip",
                source_sha,
            )

            proc = subprocess.run(
                [
                    sys.executable,
                    str(TOOLS_DIR / "build_moe_official_kobo.py"),
                    "--dataset",
                    "mini",
                    "--input-root",
                    str(stardict_root),
                    "--output-root",
                    str(kobo_root),
                    "--emit-df-only",
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)

            df_path = kobo_root / "moedict-mini" / "moedict_mini.df"
            self.assertTrue(df_path.is_file())
            df_text = df_path.read_text(encoding="utf-8")
            self.assertEqual(df_text.count("@ "), 2)
            self.assertIn("@ 臺灣\n<html>\n", df_text)
            self.assertIn("@ 字典\n<html>\n", df_text)
            self.assertIn("工具書<br/>換行測試", df_text)
            self.assertIn('<hr class="moe-record"/>', df_text)

            deflated_kobo_zip = tmp / "deflated.zip"
            with zipfile.ZipFile(deflated_kobo_zip, "w", compression=zipfile.ZIP_DEFLATED) as zf:
                zf.writestr("words", b"marisa-trie-bytes")
                zf.writestr("aa.html", b"<html><body>entry</body></html>")
            with self.assertRaises(ValueError):
                build_moe_official_kobo.verify_kobo_zip(deflated_kobo_zip)

            build_moe_official_kobo.repack_zip_stored(deflated_kobo_zip)
            self.assertEqual(build_moe_official_kobo.verify_kobo_zip(deflated_kobo_zip), 1)
            with zipfile.ZipFile(deflated_kobo_zip, "r") as zf:
                for info in zf.infolist():
                    self.assertEqual(info.compress_type, zipfile.ZIP_STORED)

            invalid_kobo_zip = tmp / "invalid.zip"
            with zipfile.ZipFile(invalid_kobo_zip, "w", compression=zipfile.ZIP_STORED) as zf:
                zf.writestr("aa.html", b"<html><body>missing words</body></html>")
            with self.assertRaises(ValueError):
                build_moe_official_kobo.verify_kobo_zip(invalid_kobo_zip)

    def test_kobo_zhuyin_styles_only_pronunciation_and_detects_styled_archive(self) -> None:
        body = '<div class="moe-field"><b>注音一式：</b>ㄒㄩㄝˊ　ㄒㄧㄠˋ</div><p>原本的釋義</p>'
        styled = build_moe_official_kobo.style_zhuyin(body)
        self.assertIn("file:///mnt/onboard/fonts/NotoSansCJKtc-Regular.otf", styled)
        self.assertIn(
            """<span style="font-family:Zhuyin,sans-serif!important;">ㄒㄩㄝˊ　ㄒㄧㄠˋ</span>""",
            styled,
        )
        self.assertTrue(styled.endswith("<p>原本的釋義</p>"))
        self.assertEqual(build_moe_official_kobo.style_zhuyin("<p>沒有注音</p>"), "<p>沒有注音</p>")
        with tempfile.TemporaryDirectory() as directory:
            path = pathlib.Path(directory) / "kobo.zip"
            with zipfile.ZipFile(path, "w") as archive:
                archive.writestr("words", b"index")
                archive.writestr("學校.html", gzip.compress(styled.encode()))
            self.assertTrue(package_moe_dicts.validate_kobo_zip(path))

    def test_package_moe_dicts_with_kobo_root(self) -> None:
        datasets = json.loads((TOOLS_DIR / "moe_datasets.json").read_text(encoding="utf-8"))
        base_url = "https://github.com/aminztw/pocketdictionary.koplugin/releases/download/dicts-latest"

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = pathlib.Path(tmpdir)
            input_root = tmp / "dicts"
            kobo_root = tmp / "kobo"
            output_dir = tmp / "packages"

            for idx, key in enumerate(DATASET_KEYS, start=1):
                cfg = datasets[key]
                dictionary = cfg["dictionary"]
                stem = dictionary.replace("-", "_")
                folder = input_root / dictionary
                folder.mkdir(parents=True, exist_ok=True)
                source_sha = hashlib.sha256(f"kobo-src-{key}".encode("utf-8")).hexdigest()
                ifo_text = "\n".join(
                    [
                        "StarDict's dict ifo file",
                        "version=2.4.2",
                        f"wordcount={500 * idx}",
                        "idxfilesize=50",
                        f"bookname={cfg['bookname']}",
                        f"description=資料版 {cfg['version']}；來源 SHA-256：{source_sha}",
                        "sametypesequence=h",
                    ]
                ) + "\n"
                (folder / f"{stem}.ifo").write_text(ifo_text, encoding="utf-8")
                (folder / f"{stem}.idx").write_bytes(b"idx")
                (folder / f"{stem}.dict.dz").write_bytes(b"dz")
                (folder / "MOE_USAGE_INSTRUCTIONS.odt").write_bytes(b"odt")

                kobo_dir = kobo_root / dictionary
                kobo_dir.mkdir(parents=True, exist_ok=True)
                with zipfile.ZipFile(
                    kobo_dir / f"{stem}.kobo.zip", "w", compression=zipfile.ZIP_STORED
                ) as zf:
                    zf.writestr("words", f"trie-{key}".encode("utf-8"))
                    body = f"<html>{key}</html>"
                    if key == "revised":
                        body = build_moe_official_kobo.style_zhuyin(
                            '<div class="moe-field"><b>注音一式：</b>ㄓㄨˋ</div>'
                        )
                    zf.writestr("11.html", gzip.compress(body.encode("utf-8")))

            proc = subprocess.run(
                [
                    sys.executable,
                    str(TOOLS_DIR / "package_moe_dicts.py"),
                    "--input-root",
                    str(input_root),
                    "--kobo-root",
                    str(kobo_root),
                    "--output-dir",
                    str(output_dir),
                    "--release-base-url",
                    base_url,
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)

            manifest = json.loads((output_dir / "dicts-manifest.json").read_text(encoding="utf-8"))
            for entry in manifest["dictionaries"]:
                key = entry["dataset"]
                cfg = datasets[key]
                kobo = entry["kobo"]
                suffix = "zhuyin-kobo" if key == "revised" else "kobo"
                expected_archive = f"{cfg['archive_prefix']}-{cfg['version']}-{suffix}.zip"
                kobo_zip_path = output_dir / expected_archive
                kobo_sha_path = output_dir / f"{expected_archive}.sha256"

                self.assertTrue(kobo_zip_path.is_file())
                self.assertTrue(kobo_sha_path.is_file())
                actual_sha = hashlib.sha256(kobo_zip_path.read_bytes()).hexdigest()
                self.assertEqual(kobo["format"], "dicthtml")
                self.assertEqual(kobo["archive"], expected_archive)
                self.assertEqual(kobo["url"], f"{base_url}/{expected_archive}")
                self.assertEqual(kobo["zip_size_bytes"], kobo_zip_path.stat().st_size)
                self.assertEqual(kobo["zip_sha256"], actual_sha)
                self.assertEqual(kobo["default_filename"], "dicthtml-TW.zip")
                self.assertEqual(kobo.get("zhuyin_font"), True if key == "revised" else None)
                self.assertEqual(
                    kobo_sha_path.read_text(encoding="utf-8").strip(),
                    f"{actual_sha}  {expected_archive}",
                )

    def test_parse_taigi_ods_relational_join_and_headword_normalization(self) -> None:
        ods_bytes = _make_ods_bytes(
            {
                "詞目": [
                    ["詞目id", "詞目類型", "漢字", "羅馬字", "分類", "羅馬字音檔檔名"],
                    [("float", "1.0"), "主詞目", "一【替】", "tsi̍t", "數詞、量詞", "1(1)"],
                    [("float", "2"), "主詞目", "紅嬰仔", "âng-enn-á", "人物", "2(1)"],
                ],
                "義項": [
                    ["詞目id", "義項id", "詞性", "解說"],
                    [("float", "1"), ("float", "10"), "數詞", "數目。"],
                    [("float", "1"), ("float", "11"), "形容詞", "全部的。"],
                ],
                "例句": [
                    ["詞目id", "義項id", "例句順序", "漢字", "羅馬字", "華語", "音檔檔名"],
                    [("float", "1"), ("float", "10"), ("float", "1"), "一蕊花", "tsi̍t luí hue", "一朵花", "1-1-1"],
                ],
                "又唸作": [
                    ["詞目id", "漢字", "羅馬字"],
                    [("float", "1"), "一", "it"],
                ],
                "異用字": [
                    ["詞目id", "漢字", "異用字"],
                    [("float", "1"), "一", "蜀"],
                ],
                "語音差異": [
                    ["詞目id", "漢字", "鹿港偏泉腔", "臺南混合腔"],
                    [("float", "1"), "一", "tsi̍t", "tsi̍t"],
                ],
                "義項tuì義項近義": [
                    ["義項id", "詞目漢字", "解說", "對應義項id", "對應詞目漢字", "對應解說"],
                    [("float", "11"), "一", "全部的。", ("float", "99"), "全", "所有。"],
                ],
                "詞目tuì詞目反義": [
                    ["詞目id", "詞目漢字", "對應詞目id", "對應詞目漢字"],
                    [("float", "1"), "一", ("float", "88"), "多"],
                ],
            }
        )
        grouped, headers, source_rows = build_moe_official_stardict.parse_taigi_ods(ods_bytes)
        self.assertEqual(source_rows, 2)
        self.assertEqual(headers[0], "詞目id")
        self.assertIn("一", grouped)
        self.assertNotIn("一【替】", grouped)
        body = grouped["一"][0]
        self.assertIn("<b>漢字：</b>一【替】", body)
        self.assertIn("<b>羅馬字：</b>tsi̍t", body)
        self.assertIn("<b>又唸作：</b>it", body)
        self.assertIn("<b>異用字：</b>蜀", body)
        self.assertIn("鹿港偏泉腔：tsi̍t；臺南混合腔：tsi̍t", body)
        self.assertIn("1. [數詞] 數目。", body)
        self.assertIn("例：一蕊花（tsi̍t luí hue） — 一朵花", body)
        self.assertIn("2. [形容詞] 全部的。", body)
        self.assertIn("近義：全", body)
        self.assertIn("<b>詞目反義：</b>多", body)

    def test_parse_hakka_ods_sources_multi_dialect_union(self) -> None:
        hdr = ["序號", "詞目", "詞性", "詞目索引", "音讀", "方言點", "釋義", "例句", "相似詞", "相反詞", "對應音檔名稱"]
        sixian = _make_ods_bytes(
            {
                "Exported data": [
                    hdr,
                    ["1", "胞衣", " ", "聲母索引/01", "bau24 i24\u3000", "", "胎盤。\u3000", "例：胞衣。", "紫河車", " ", "\u3000"],
                ]
            }
        )
        hailu = _make_ods_bytes(
            {
                "Exported data": [
                    hdr,
                    ["1", "胞衣", " ", "", "bau53 rhi53\u3000", "", "胎盤。", "", "", "", ""],
                    ["2", "客話", "名詞", "", "hag2 fa11", "", "客家話。", "", "", "", ""],
                ]
            }
        )
        grouped, all_headers, source_rows, combined_sha = build_moe_official_stardict.parse_hakka_ods_sources(
            [("四縣腔", sixian), ("海陸腔", hailu)]
        )
        self.assertEqual(source_rows, 3)
        self.assertEqual(len(all_headers), len(hdr))
        self.assertEqual(len(combined_sha), 64)
        self.assertEqual(set(grouped.keys()), {"胞衣", "客話"})
        self.assertEqual(len(grouped["胞衣"]), 2)
        self.assertIn("<b>腔調：</b>四縣腔", grouped["胞衣"][0])
        self.assertIn("<b>音讀：</b>bau24 i24", grouped["胞衣"][0])
        self.assertNotIn("<b>詞性：</b>", grouped["胞衣"][0])
        self.assertNotIn("<b>相反詞：</b>", grouped["胞衣"][0])
        self.assertIn("<b>詞目索引：</b>聲母索引/01", grouped["胞衣"][0])
        self.assertIn("<b>腔調：</b>海陸腔", grouped["胞衣"][1])

    def test_build_usage_odt_structure(self) -> None:
        datasets = json.loads((TOOLS_DIR / "moe_datasets.json").read_text(encoding="utf-8"))
        sha = "a" * 64
        odt_bytes = build_moe_official_stardict.build_usage_odt(datasets["taigi"], sha)
        with zipfile.ZipFile(io.BytesIO(odt_bytes), "r") as zf:
            names = zf.namelist()
            self.assertEqual(names[0], "mimetype")
            self.assertEqual(zf.getinfo("mimetype").compress_type, zipfile.ZIP_STORED)
            self.assertEqual(zf.read("mimetype"), b"application/vnd.oasis.opendocument.text")
            content_root = ET.fromstring(zf.read("content.xml"))
            text = "".join(content_root.itertext())
            self.assertIn("教育部臺灣台語常用詞辭典", text)
            self.assertIn("CC BY-ND 3.0 TW", text)
            self.assertIn(sha, text)

    def test_check_moe_updates_taigi_and_hakka_offline(self) -> None:
        datasets = json.loads((TOOLS_DIR / "moe_datasets.json").read_text(encoding="utf-8"))
        versions = {key: datasets[key]["version"] for key in MANDARIN_KEYS}
        html_text = make_mock_html(versions)
        hakka_html = (
            "<table><tr><td>四縣腔</td><td>更新日期：2027-02-15 10:00:00</td></tr>"
            "<tr><td>海陸腔</td><td>更新日期：2027-02-10 10:00:00</td></tr></table>"
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = pathlib.Path(tmpdir)
            html_file = tmp / "index.html"
            hakka_file = tmp / "hakka.html"
            temp_datasets = tmp / "moe_datasets.json"
            temp_credits = tmp / "DICTIONARY_CREDITS.md"
            gh_out = tmp / "github_output.txt"
            html_file.write_text(html_text, encoding="utf-8")
            hakka_file.write_text(hakka_html, encoding="utf-8")
            shutil.copy2(TOOLS_DIR / "moe_datasets.json", temp_datasets)
            shutil.copy2(REPO_ROOT / "DICTIONARY_CREDITS.md", temp_credits)

            proc = subprocess.run(
                [
                    sys.executable,
                    str(TOOLS_DIR / "check_moe_updates.py"),
                    "--html-file",
                    str(html_file),
                    "--taigi-last-modified",
                    "Mon, 18 Jan 2027 04:00:00 GMT",
                    "--hakka-html-file",
                    str(hakka_file),
                    "--datasets-file",
                    str(temp_datasets),
                    "--credits-file",
                    str(temp_credits),
                    "--apply",
                    "--github-output",
                    str(gh_out),
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("changed=true\n", gh_out.read_text(encoding="utf-8"))
            updated = json.loads(temp_datasets.read_text(encoding="utf-8"))
            self.assertEqual(updated["taigi"]["version"], "20270118")
            self.assertEqual(updated["hakka"]["version"], "20270215")
            credits = temp_credits.read_text(encoding="utf-8")
            self.assertIn("**臺灣台語常用詞辭典 data version**: `20270118`", credits)
            self.assertIn("**臺灣客語辭典 data version**: `20270215`", credits)

    def test_parse_moe_index_follows_download_subpages(self) -> None:
        base = "https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/respub/"
        index_html = (
            '<a href="reviseddict_10312.odt">r</a>'
            '<a href="conciseddict_10312.odt">c</a>'
            '<a href="minidict_10312.odt">m</a>'
            '<a href="idiomsdict_10409.odt">i</a>'
            '<a href="dict_reviseddict_download.html">r dl</a>'
            '<a href="dict_concised_download.html">c dl</a>'
            '<a href="dict_mini_download.html">m dl</a>'
            '<a href="dict_idiomsdict_download.html">i dl</a>'
        )
        subpages = {
            base + "dict_reviseddict_download.html": (
                '<a href="download/dict_revised_2015_20250101.zip">old</a>'
                '<a href="download/dict_revised_2015_20260929.zip">new</a>'
                '<a href="download/dict_revised_pic_2015_20261231.zip">pic</a>'
            ),
            base + "dict_concised_download.html": (
                '<a href="download/dict_concised_2014_20260929.zip">c</a>'
                '<a href="download/dict_concised_music_word_2014_20261231.zip">music</a>'
            ),
            base + "dict_mini_download.html": '<a href="download/dict_mini_2019_20260929.zip">m</a>',
            base + "dict_idiomsdict_download.html": '<a href="download/dict_idioms_2020_20260929.zip">i</a>',
        }
        parsed = check_moe_updates.parse_moe_index(
            index_html,
            base_url=base + "index.html",
            subpage_fetcher=lambda url: subpages[url],
        )
        self.assertEqual(parsed["revised"]["version"], "2015_20260929")
        self.assertEqual(parsed["concised"]["version"], "2014_20260929")
        self.assertEqual(parsed["mini"]["version"], "2019_20260929")
        self.assertEqual(parsed["idioms"]["version"], "2020_20260929")


if __name__ == "__main__":
    unittest.main()
