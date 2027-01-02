#!/usr/bin/env python3
"""Package built MOE StarDict dictionaries into standalone release ZIPs and manifest."""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import gzip
import hashlib
import json
import os
import pathlib
import re
import tempfile
import zipfile

DEFAULT_RELEASE_BASE_URL = (
    "https://github.com/aminztw/pocketdictionary.koplugin/releases/download/dicts-latest"
)
DATASETS_PATH = pathlib.Path(__file__).with_name("moe_datasets.json")
SOURCE_SHA256_RE = re.compile(r"來源\s*SHA-256：([0-9a-fA-F]{64})")
DETERMINISTIC_ZIP_DATE = (2026, 1, 1, 0, 0, 0)
USAGE_FILENAME = "MOE_USAGE_INSTRUCTIONS.odt"


def load_datasets(datasets_path: pathlib.Path = DATASETS_PATH) -> dict[str, dict]:
    return json.loads(datasets_path.read_text(encoding="utf-8"))


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_file(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        while True:
            chunk = fh.read(1024 * 1024)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def atomic_write_bytes(path: pathlib.Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=path.name + ".", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as fh:
            fh.write(data)
        os.replace(tmp_name, path)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def parse_ifo(ifo_path: pathlib.Path, expected_version: str | None = None) -> dict[str, object]:
    lines = ifo_path.read_text(encoding="utf-8").splitlines()
    if not lines or lines[0].strip() != "StarDict's dict ifo file":
        raise ValueError(f"Invalid StarDict .ifo header in {ifo_path}")

    meta: dict[str, str] = {}
    for line in lines[1:]:
        if "=" in line:
            key, value = line.split("=", 1)
            meta[key.strip()] = value.strip()

    if "wordcount" not in meta:
        raise ValueError(f"Missing wordcount in {ifo_path}")
    wordcount = int(meta["wordcount"])

    bookname = meta.get("bookname", "").strip()
    if not bookname:
        raise ValueError(f"Missing bookname in {ifo_path}")

    description = meta.get("description", "")
    if expected_version and f"資料版 {expected_version}" not in description:
        raise ValueError(
            f"Missing expected version marker '資料版 {expected_version}' in {ifo_path}"
        )

    sha_match = SOURCE_SHA256_RE.search(description)
    if not sha_match:
        raise ValueError(f"Missing source SHA-256 in {ifo_path}")

    return {
        "wordcount": wordcount,
        "bookname": bookname,
        "source_sha256": sha_match.group(1).lower(),
    }


def resolve_dataset_selection(raw_datasets: list[str] | None, available: dict[str, dict]) -> list[str]:
    if not raw_datasets:
        return sorted(available, key=lambda key: (available[key]["order"], key))

    selected: list[str] = []
    for item in raw_datasets:
        for part in item.split(","):
            name = part.strip()
            if not name:
                continue
            if name == "all":
                return sorted(available, key=lambda key: (available[key]["order"], key))
            if name not in available:
                raise ValueError(f"Unknown dataset {name!r}; expected one of {sorted(available)}")
            if name not in selected:
                selected.append(name)
    return selected


def write_deterministic_zip(
    zip_path: pathlib.Path,
    entries: list[tuple[str, pathlib.Path]],
) -> None:
    zip_path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=zip_path.name + ".", dir=zip_path.parent)
    os.close(fd)
    try:
        with zipfile.ZipFile(tmp_name, "w", compression=zipfile.ZIP_DEFLATED) as zf:
            for arcname, src_path in entries:
                info = zipfile.ZipInfo(arcname, date_time=DETERMINISTIC_ZIP_DATE)
                info.compress_type = zipfile.ZIP_DEFLATED
                info.external_attr = 0o644 << 16
                zf.writestr(info, src_path.read_bytes())
        os.replace(tmp_name, zip_path)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


DEFAULT_KOBO_FILENAME = "dicthtml-TW.zip"
KOBO_ZHUYIN_FONT_URL_MARKER = b"file:///mnt/onboard/fonts/NotoSansCJKtc-Regular.otf"


def validate_kobo_zip(zip_path: pathlib.Path) -> bool:
    if not zip_path.is_file():
        raise FileNotFoundError(f"Missing Kobo dictionary ZIP: {zip_path}")
    with zipfile.ZipFile(zip_path, "r") as zf:
        names = zf.namelist()
        if "words" not in names or zf.getinfo("words").file_size <= 0:
            raise ValueError(f"Invalid Kobo dictionary ZIP (missing words index): {zip_path}")
        if zf.getinfo("words").compress_type != zipfile.ZIP_STORED:
            raise ValueError(
                f"Invalid Kobo dictionary ZIP (words index must use ZIP_STORED): {zip_path}"
            )
        for name in names:
            if name.endswith(".html"):
                shard = zf.read(name)
                if shard.startswith(b"\x1f\x8b") and KOBO_ZHUYIN_FONT_URL_MARKER in gzip.decompress(shard):
                    return True
        return False


def package_datasets(
    input_root: pathlib.Path,
    output_dir: pathlib.Path,
    release_base_url: str = DEFAULT_RELEASE_BASE_URL,
    dataset_names: list[str] | None = None,
    datasets_path: pathlib.Path = DATASETS_PATH,
    updated_at: str | None = None,
    kobo_root: pathlib.Path | None = None,
) -> dict:
    datasets = load_datasets(datasets_path)
    selected = resolve_dataset_selection(dataset_names, datasets)
    output_dir.mkdir(parents=True, exist_ok=True)
    base_url = release_base_url.rstrip("/")

    entries_manifest: list[dict] = []
    for dataset_key in selected:
        cfg = datasets[dataset_key]
        dictionary = cfg["dictionary"]
        stem = dictionary.replace("-", "_")
        dict_dir = input_root / dictionary

        required_files = [
            (f"{dictionary}/{stem}.ifo", dict_dir / f"{stem}.ifo"),
            (f"{dictionary}/{stem}.idx", dict_dir / f"{stem}.idx"),
            (f"{dictionary}/{stem}.dict.dz", dict_dir / f"{stem}.dict.dz"),
            (f"{dictionary}/{USAGE_FILENAME}", dict_dir / USAGE_FILENAME),
        ]
        for _, path in required_files:
            if not path.is_file():
                raise FileNotFoundError(f"Missing required dictionary file: {path}")

        ifo_meta = parse_ifo(dict_dir / f"{stem}.ifo", expected_version=cfg["version"])
        installed_size_bytes = sum(path.stat().st_size for _, path in required_files)

        archive_name = f"{cfg['archive_prefix']}-{cfg['version']}.zip"
        zip_path = output_dir / archive_name
        write_deterministic_zip(zip_path, required_files)

        zip_size_bytes = zip_path.stat().st_size
        zip_sha256 = sha256_file(zip_path)
        sha_path = output_dir / f"{archive_name}.sha256"
        atomic_write_bytes(sha_path, f"{zip_sha256}  {archive_name}\n".encode("utf-8"))

        manifest_entry = {
            "id": dictionary,
            "dataset": dataset_key,
            "folder": dictionary,
            "stem": stem,
            "bookname": ifo_meta["bookname"],
            "title_i18n": cfg["title_i18n"],
            "summary_i18n": cfg["summary_i18n"],
            "recommended": bool(cfg["recommended"]),
            "order": int(cfg["order"]),
            "version": cfg["version"],
            "edition": cfg["edition"],
            "wordcount": int(ifo_meta["wordcount"]),
            "zip_size_bytes": zip_size_bytes,
            "installed_size_bytes": installed_size_bytes,
            "zip_sha256": zip_sha256,
            "source_sha256": ifo_meta["source_sha256"],
            "license": cfg["license"],
            "archive": archive_name,
            "url": f"{base_url}/{archive_name}",
        }

        if kobo_root is not None:
            kobo_src = kobo_root / dictionary / f"{stem}.kobo.zip"
            has_zhuyin_font = validate_kobo_zip(kobo_src)
            suffix = "zhuyin-kobo" if has_zhuyin_font else "kobo"
            kobo_archive_name = f"{cfg['archive_prefix']}-{cfg['version']}-{suffix}.zip"
            kobo_out_path = output_dir / kobo_archive_name
            atomic_write_bytes(kobo_out_path, kobo_src.read_bytes())
            kobo_size = kobo_out_path.stat().st_size
            kobo_sha = sha256_file(kobo_out_path)
            kobo_sha_path = output_dir / f"{kobo_archive_name}.sha256"
            atomic_write_bytes(kobo_sha_path, f"{kobo_sha}  {kobo_archive_name}\n".encode("utf-8"))
            manifest_entry["kobo"] = {
                "format": "dicthtml",
                "archive": kobo_archive_name,
                "url": f"{base_url}/{kobo_archive_name}",
                "zip_size_bytes": kobo_size,
                "zip_sha256": kobo_sha,
                "default_filename": DEFAULT_KOBO_FILENAME,
            }
            if has_zhuyin_font:
                manifest_entry["kobo"]["zhuyin_font"] = True

        entries_manifest.append(manifest_entry)

    entries_manifest.sort(key=lambda item: (item["order"], item["id"]))
    manifest = {
        "schema_version": 1,
        "updated_at": updated_at
        or datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "dictionaries": entries_manifest,
    }
    manifest_path = output_dir / "dicts-manifest.json"
    atomic_write_bytes(
        manifest_path,
        (json.dumps(manifest, ensure_ascii=False, indent=2) + "\n").encode("utf-8"),
    )
    return manifest


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--input-root",
        type=pathlib.Path,
        required=True,
        help="Directory containing built moedict*/ StarDict folders.",
    )
    parser.add_argument(
        "--output-dir",
        type=pathlib.Path,
        required=True,
        help="Output directory for dictionary ZIPs, .sha256 files, and dicts-manifest.json.",
    )
    parser.add_argument(
        "--release-base-url",
        default=DEFAULT_RELEASE_BASE_URL,
        help="Base release download URL for standalone dictionary ZIPs.",
    )
    parser.add_argument(
        "--datasets",
        nargs="+",
        help="Optional subset of datasets to package (default: all configured datasets).",
    )
    parser.add_argument(
        "--kobo-root",
        type=pathlib.Path,
        default=None,
        help="Optional directory containing built Kobo <dictionary>/<stem>.kobo.zip files.",
    )
    args = parser.parse_args()

    manifest = package_datasets(
        input_root=args.input_root,
        output_dir=args.output_dir,
        release_base_url=args.release_base_url,
        dataset_names=args.datasets,
        kobo_root=args.kobo_root,
    )
    for item in manifest["dictionaries"]:
        print(
            f"Packaged {item['dataset']} ({item['id']}): "
            f"{item['archive']} ({item['zip_size_bytes']} bytes, "
            f"words={item['wordcount']}, sha256={item['zip_sha256'][:12]}...)"
        )


if __name__ == "__main__":
    main()
