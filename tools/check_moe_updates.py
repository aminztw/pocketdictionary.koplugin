#!/usr/bin/env python3
"""Check MOE's official dictionary release page for dataset updates."""

from __future__ import annotations

import argparse
from html.parser import HTMLParser
import json
import os
import pathlib
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

MOE_INDEX_URL = (
    "https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/respub/index.html"
)
USER_AGENT = "pocketdictionary.koplugin-moe-update-checker/1.0"
ZIP_LINK_RE = re.compile(r"dict_(mini|concised|revised|idioms)_(\d{4}_\d{8})\.zip")
ODT_LINK_RE = re.compile(r"(mini|concised|revised|idioms)dict_(\d+)\.odt")
REQUIRED_DATASETS = ("revised", "concised", "idioms", "mini")

DEFAULT_DATASETS_PATH = pathlib.Path(__file__).with_name("moe_datasets.json")
DEFAULT_CREDITS_PATH = pathlib.Path(__file__).resolve().parents[1] / "DICTIONARY_CREDITS.md"

CREDITS_LABELS = {
    "revised": ("修訂本", "Revised"),
    "mini": ("小字典", "Mini"),
    "concised": ("簡編本", "Concised"),
    "idioms": ("成語典", "Idioms"),
}


class _HrefParser(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.hrefs: list[str] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        if tag.lower() != "a":
            return
        for key, value in attrs:
            if key.lower() == "href" and value:
                self.hrefs.append(value.strip())


def fetch_html(url: str = MOE_INDEX_URL, timeout: int = 30, retries: int = 3) -> str:
    last_exc: BaseException | None = None
    for attempt in range(retries + 1):
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        try:
            with urllib.request.urlopen(req, timeout=timeout) as response:
                charset = response.headers.get_content_charset() or "utf-8"
                return response.read().decode(charset, errors="replace")
        except (urllib.error.URLError, TimeoutError, OSError) as exc:
            last_exc = exc
            if attempt < retries:
                time.sleep(2**attempt)
    raise RuntimeError(f"Failed to fetch {url} after {retries + 1} attempts: {last_exc}")


def _version_sort_key(version: str) -> tuple[int, int]:
    year_str, date_str = version.split("_", 1)
    return (int(date_str), int(year_str))


def parse_moe_index(html_text: str, base_url: str = MOE_INDEX_URL) -> dict[str, dict[str, str]]:
    parser = _HrefParser()
    parser.feed(html_text)
    parser.close()

    zips: dict[str, tuple[tuple[int, int], str, str]] = {}
    odts: dict[str, tuple[tuple[int, int], str]] = {}

    for href in parser.hrefs:
        resolved = urllib.parse.urljoin(base_url, href)

        zip_match = ZIP_LINK_RE.search(href)
        if zip_match:
            dataset, version = zip_match.group(1), zip_match.group(2)
            key = _version_sort_key(version)
            if dataset not in zips or key > zips[dataset][0]:
                zips[dataset] = (key, version, resolved)

        odt_match = ODT_LINK_RE.search(href)
        if odt_match:
            dataset, num_str = odt_match.group(1), odt_match.group(2)
            key = (len(num_str), int(num_str))
            if dataset not in odts or key > odts[dataset][0]:
                odts[dataset] = (key, resolved)

    missing_zips = [d for d in REQUIRED_DATASETS if d not in zips]
    if missing_zips:
        raise ValueError(
            f"Could not parse ZIP links for MOE dataset(s): {', '.join(missing_zips)}"
        )

    missing_odts = [d for d in REQUIRED_DATASETS if d not in odts]
    if missing_odts:
        raise ValueError(
            f"Could not parse ODT usage links for MOE dataset(s): {', '.join(missing_odts)}"
        )

    parsed: dict[str, dict[str, str]] = {}
    for dataset in REQUIRED_DATASETS:
        _, version, url = zips[dataset]
        _, usage_url = odts[dataset]
        parsed[dataset] = {
            "version": version,
            "url": url,
            "zip_member": f"dict_{dataset}_{version}.xlsx",
            "usage_url": usage_url,
        }
    return parsed


def compare_datasets(
    current: dict[str, dict],
    upstream: dict[str, dict[str, str]],
) -> tuple[bool, list[dict[str, str]]]:
    rows: list[dict[str, str]] = []
    any_changed = False
    ordered_keys = sorted(current, key=lambda key: (current[key].get("order", 99), key))
    for dataset in ordered_keys:
        cur = current[dataset]
        up = upstream[dataset]
        changed_fields = [
            field
            for field in ("version", "url", "zip_member", "usage_url")
            if cur.get(field) != up.get(field)
        ]
        changed = bool(changed_fields)
        if changed:
            any_changed = True
        rows.append(
            {
                "dataset": dataset,
                "current_version": str(cur.get("version", "")),
                "upstream_version": str(up["version"]),
                "current_url": str(cur.get("url", "")),
                "upstream_url": str(up["url"]),
                "current_usage_url": str(cur.get("usage_url", "")),
                "upstream_usage_url": str(up["usage_url"]),
                "changed": "true" if changed else "false",
                "changed_fields": ", ".join(changed_fields),
            }
        )
    return any_changed, rows


def format_summary_markdown(any_changed: bool, rows: list[dict[str, str]]) -> str:
    lines = [
        "### MOE Official Dictionary Update Check",
        "",
        f"- Updates available: **{'Yes' if any_changed else 'No'}**",
        "",
        "| Dataset | Current Version | Upstream Version | Status |",
        "| --- | --- | --- | --- |",
    ]
    for row in rows:
        status = (
            f"Updated ({row['changed_fields']})"
            if row["changed"] == "true"
            else "Up to date"
        )
        lines.append(
            f"| `{row['dataset']}` | `{row['current_version']}` | "
            f"`{row['upstream_version']}` | {status} |"
        )
    changed_rows = [r for r in rows if r["changed"] == "true"]
    if changed_rows:
        lines.extend(["", "#### Changed URLs", ""])
        for row in changed_rows:
            lines.append(f"- `{row['dataset']}` ZIP: {row['upstream_url']}")
            if row["current_usage_url"] != row["upstream_usage_url"]:
                lines.append(f"- `{row['dataset']}` ODT: {row['upstream_usage_url']}")
    return "\n".join(lines) + "\n"


def update_credits_markdown(credits_text: str, upstream: dict[str, dict[str, str]]) -> str:
    updated = credits_text
    for dataset, (zh_label, en_label) in CREDITS_LABELS.items():
        up = upstream[dataset]
        updated, count_ver = re.subn(
            rf"(-\s*\*\*{re.escape(zh_label)} data version\*\*:\s*`)([^`]+)(`)",
            rf"\g<1>{up['version']}\g<3>",
            updated,
        )
        if count_ver != 1:
            raise ValueError(
                f"Expected 1 version line for {dataset} ({zh_label}) in DICTIONARY_CREDITS.md, found {count_ver}"
            )
        updated, count_url = re.subn(
            rf"(-\s*{re.escape(en_label)}:\s*<)([^>]+)(>)",
            rf"\g<1>{up['url']}\g<3>",
            updated,
        )
        if count_url != 1:
            raise ValueError(
                f"Expected 1 URL line for {dataset} ({en_label}) in DICTIONARY_CREDITS.md, found {count_url}"
            )
    return updated


def apply_updates(
    datasets_path: pathlib.Path,
    credits_path: pathlib.Path,
    upstream: dict[str, dict[str, str]],
) -> None:
    current = json.loads(datasets_path.read_text(encoding="utf-8"))
    for dataset, up in upstream.items():
        if dataset not in current:
            raise KeyError(f"Dataset {dataset!r} not found in {datasets_path}")
        current[dataset]["version"] = up["version"]
        current[dataset]["url"] = up["url"]
        current[dataset]["zip_member"] = up["zip_member"]
        current[dataset]["usage_url"] = up["usage_url"]

    datasets_path.write_text(
        json.dumps(current, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    credits_text = credits_path.read_text(encoding="utf-8")
    updated_credits = update_credits_markdown(credits_text, upstream)
    credits_path.write_text(updated_credits, encoding="utf-8")


def write_github_output(path: pathlib.Path, changed: bool, summary: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    # Guard against accidental bare EOF line in summary
    safe_summary = "\n".join(
        line + " " if line.strip() == "EOF" else line
        for line in summary.rstrip("\n").splitlines()
    )
    payload = (
        f"changed={'true' if changed else 'false'}\n"
        f"summary<<EOF\n{safe_summary}\nEOF\n"
    )
    with path.open("a", encoding="utf-8") as fh:
        fh.write(payload)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--html-file",
        type=pathlib.Path,
        help="Read MOE index HTML from a local file instead of fetching over HTTP.",
    )
    parser.add_argument(
        "--datasets-file",
        type=pathlib.Path,
        default=DEFAULT_DATASETS_PATH,
        help="Path to moe_datasets.json.",
    )
    parser.add_argument(
        "--credits-file",
        type=pathlib.Path,
        default=DEFAULT_CREDITS_PATH,
        help="Path to DICTIONARY_CREDITS.md.",
    )
    parser.add_argument(
        "--apply",
        action="store_true",
        help="Apply detected updates to moe_datasets.json and DICTIONARY_CREDITS.md.",
    )
    parser.add_argument(
        "--github-output",
        type=pathlib.Path,
        help="Append changed=true|false and summary<<EOF outputs to this file.",
    )
    parser.add_argument(
        "--summary-out",
        type=pathlib.Path,
        help="Write Markdown change summary table to this path.",
    )
    args = parser.parse_args()

    try:
        if args.html_file is not None:
            html_text = args.html_file.read_text(encoding="utf-8")
        else:
            html_text = fetch_html()

        upstream = parse_moe_index(html_text)
        current = json.loads(args.datasets_file.read_text(encoding="utf-8"))
        changed, rows = compare_datasets(current, upstream)
        summary = format_summary_markdown(changed, rows)

        if args.apply and changed:
            apply_updates(args.datasets_file, args.credits_file, upstream)

        if args.summary_out is not None:
            args.summary_out.parent.mkdir(parents=True, exist_ok=True)
            args.summary_out.write_text(summary, encoding="utf-8")

        if args.github_output is not None:
            write_github_output(args.github_output, changed, summary)

        sys.stdout.write(summary)
        return 0
    except Exception as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
