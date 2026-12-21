# Pocket Dictionary Development Guide

This is the handoff document for maintainers and AI coding agents. Read it before
changing UI, dictionary data, packaging, or licenses.

## Product and compatibility identity

- Product name: **Pocket Dictionary — 隨身辭典**
- KOReader plugin ID/package: **`pocketdictionary.koplugin`**
- Dispatcher action: `zhdict_open`
- Internal files and setting keys remain `zhdict_*` for data compatibility
  unless a migration is implemented.
- The plugin supports original KOReader and `koreader-tategumi`.
- It intentionally has no `LanguageSupport` hook and must not add background
  reading/page hooks.

## Module map

| File | Responsibility |
|---|---|
| `main.lua` | plugin registration, settings, shared instances |
| `zhdict_ui.lua` | all screens, menus, lookup and navigation state |
| `zhdict_sdcv.lua` | sdcv commands, directory routing, JSON parsing, result cache |
| `zhdict_converter.lua` | lazy Chinese conversion and English stemming |
| `zhdict_history.lua` | bounded/persisted history and favorites |
| `zhdict_fonts.lua` | font discovery cache and body CSS |
| `zhdict_dictmgr.lua` | dictionary scan/copy/remove/delete/catalog handling |
| `zhdict_l10n.lua` | five locales and all in-app guide text |
| `tools/build_zhdict_tables.py` | rebuild OpenCC offline tables |
| `tools/moe_datasets.json` | MOE official dataset metadata, URLs, and versions |
| `tools/build_moe_official_stardict.py` | current MOE XLSX → StarDict builder |
| `tools/build_moedict_stardict.py` | legacy g0v builder + shared dictzip helpers |
| `tools/package_moe_dicts.py` | package standalone MOE ZIPs and `dicts-manifest.json` |
| `tools/check_moe_updates.py` | check MOE release page for dataset updates |
| `tools/test_moe_tools.py` | unit tests for MOE packaging and update tools |
| `spec/zhdict_*_spec.lua` | standalone LuaJIT regression tests |

## Important runtime invariants

1. `buildQueryWords()` and the OpenCC table stay lazy; do not preload them from
   plugin `init()`.
2. Exact search is first. Fuzzy search is user-triggered by pressing Search
   again or tapping “Find similar”.
3. `current_query` is meaningful only while `view_mode == "result"` for
   relookup behavior. Returning to home must not reopen a previous result.
4. Home dictionary changes must not open an input dialog or keyboard.
5. The first search-field tap must show the keyboard; do not add focus
   suppression again.
6. Dictionary paths use Reader `data_dir` / `STARDICT_DATA_DIR` consistently in
   backend and manager.
7. `sdcv` lookup cache and dictionary inventory cache must be invalidated on
   path changes, explicit rescan, copy/remove/delete.
8. All dictionary deletion and copy paths reject symlinks and must remain
   rooted inside the expected dictionary directories.
9. Footer navigation is a real `BottomContainer` inside an `OverlapGroup`;
   keep separator and footer in the same docked group.
10. For icon + text buttons, use KOReader SVG icons and account for icon width
    when sizing/truncating text. Do not use Unicode symbols as icon substitutes.
11. TextViewer guide opened from Dictionary Management must return to the
    picker; home/settings guide entry uses Close.

## Dictionary UI model

The primary picker intentionally stays simple:

- installed dictionary name
- In use / Paused
- Download dictionaries
- Guide
- More

Detailed metadata and built-in copy/remove/delete actions belong in the
per-dictionary details dialog. Rescan, enable-all, and external deletion belong
in More.

Data and license information belongs in the read-only “Data and license”
page opened from More. It must not be added to the primary picker or the
GPL software-license block.

Do not put technical fields or long file metadata back into the primary list.

## MOE dictionary data

The current full-data package contains:

| Dictionary | Data version | Headwords |
|---|---:|---:|
| Revised | `2015_20260929` | 161,182 |
| Mini | `2019_20260929` | 4,311 |
| Concised | `2014_20260929` | 44,445 |
| Idioms | `2020_20260929` | 5,489 |

These are data aggregates, not GPL source:

- license: CC BY-ND 3.0 TW
- preserve every XLSX field value and every source record
- retain each official `MOE_USAGE_INSTRUCTIONS.odt`
- never normalize to Simplified Chinese in the stored package
- only wrap data in HTML/StarDict for presentation

Mini dictionary `&&` markers are a pronunciation delimiter. Convert them to
HTML `<ruby>` only in presentation; do not delete the pronunciation data.

## Build and validation

```sh
# Runtime and tests
for f in _meta.lua main.lua zhdict_l10n.lua zhdict_converter.lua \
  zhdict_sdcv.lua zhdict_history.lua zhdict_fonts.lua zhdict_dictmgr.lua \
  zhdict_ui.lua; do luajit -bl "$f" /dev/null; done
luajit spec/zhdict_converter_spec.lua
luajit spec/zhdict_plugin_spec.lua

# Current official dictionaries & standalone packages
python3 tools/build_moe_official_stardict.py --dataset all --output-root dist/dicts
python3 tools/package_moe_dicts.py --input-root dist/dicts --output-dir dist/dict-packages

# Syntax-check all Python builders and run MOE tool tests
python3 -m py_compile tools/*.py
python3 -m unittest -v tools/test_moe_tools.py
```

Packaging outputs:

- Plugin Release (`.github/workflows/release.yml`): ships only the lightweight `pocketdictionary.koplugin.zip` (~200 KB, containing `pocketdictionary.koplugin/`).
- Standalone MOE dictionary packages (`.github/workflows/publish-dicts.yml`): builds and publishes the four standalone MOE dictionary ZIPs (`moedict-<dataset>-<version>.zip`), SHA-256 files, and `dicts-manifest.json` to the `dicts-latest` release.
- Monthly update check (`.github/workflows/check-moe-updates.yml`): runs `tools/check_moe_updates.py` on schedule to detect upstream MOE dataset updates and open a PR updating `tools/moe_datasets.json` and `DICTIONARY_CREDITS.md`.

CI workflows are authoritative for packaging. Never commit generated
dictionary binaries; `dist/` and Python caches are ignored.

When reproducing local Release packages, stage a clean lightweight folder for
`pocketdictionary.koplugin.zip` without copying generated `dist/dicts/` binaries
into it.

## Before considering a change complete

- Update `zhdict_l10n.lua` for all five locales when adding user-visible text.
- Add a focused regression test for behavior changes.
- Keep README installation and navigation text synchronized with UI.
- For dictionary-data changes, update `tools/moe_datasets.json`, `DICTIONARY_CREDITS.md`,
  Release notes, builder constants, expected word counts, and included usage instructions.
- Run all LuaJIT and Python tool tests plus Python compile checks.
- Rebuild the lightweight plugin ZIP and affected standalone dictionary ZIPs and verify SHA-256.
- Perform device smoke tests for home/no keyboard, D-pad focus, result paging,
  footer docking, overflow menu, dictionary switch, offline download, and
  close/repaint.

## Do not do

- Do not rename `zhdict` technical identifiers without a migration.
- Do not change CC BY-ND dictionary entries, drop rows, or merge aliases.
- Do not move dictionary data under the GPL code license.
- Do not bypass `sdcv --` before query words.
- Do not delete outside a scanned dictionary root.
- Do not claim a download completed just because KOReader scheduled it.
