#!/usr/bin/env python3
"""Unit tests for MOE dictionary dataset config, update checker, and packager."""

from __future__ import annotations

import hashlib
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest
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
DATASET_KEYS = ("revised", "concised", "idioms", "mini")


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
    for key in DATASET_KEYS:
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
            for field in (
                "version",
                "url",
                "zip_member",
                "bookname",
                "dictionary",
                "headword",
                "edition",
                "usage_url",
                "archive_prefix",
                "order",
                "recommended",
                "license",
                "title_i18n",
                "summary_i18n",
            ):
                self.assertIn(field, cfg, f"Missing {field} in {key}")

            self.assertEqual(cfg["license"], "CC BY-ND 3.0 TW")
            self.assertTrue(cfg["zip_member"].endswith(".xlsx"))
            self.assertIn(cfg["version"], cfg["url"])
            self.assertIn(cfg["version"], cfg["zip_member"])
            orders.append(cfg["order"])
            if cfg["recommended"]:
                recommended_keys.append(key)

            for i18n_field in ("title_i18n", "summary_i18n"):
                mapping = cfg[i18n_field]
                self.assertEqual(set(mapping.keys()), set(LOCALES))
                for loc in LOCALES:
                    self.assertIsInstance(mapping[loc], str)
                    self.assertTrue(mapping[loc].strip(), f"Empty {i18n_field}.{loc} in {key}")

        self.assertEqual(sorted(orders), [1, 2, 3, 4])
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
            self.assertEqual(len(entries), 4)
            self.assertEqual([e["dataset"] for e in entries], ["revised", "concised", "idioms", "mini"])
            self.assertEqual([e["order"] for e in entries], [1, 2, 3, 4])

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
                    zf.writestr("11.html", f"<html>{key}</html>".encode("utf-8"))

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
                expected_archive = f"{cfg['archive_prefix']}-{cfg['version']}-kobo.zip"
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
                self.assertEqual(
                    kobo_sha_path.read_text(encoding="utf-8").strip(),
                    f"{actual_sha}  {expected_archive}",
                )


if __name__ == "__main__":
    unittest.main()
