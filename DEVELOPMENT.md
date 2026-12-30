# Pocket Dictionary Development Guide

This is the handoff document for maintainers and AI coding agents. Read it before
changing UI, dictionary data, packaging, or licenses.

## Product and compatibility identity

- Product name: **Pocket Dictionary — 隨身辭典**
- KOReader plugin ID/package: **`pocketdictionary.koplugin`**
- Dispatcher action: `zhdict_open`
- Internal files and setting keys remain `zhdict_*` for data compatibility
  unless a migration is implemented.
- The plugin supports original KOReader and `koreader-tw`.
- It intentionally has no `LanguageSupport` hook and must not add background
  reading/page hooks.

## Module map

| File | Responsibility |
|---|---|
| `main.lua` | plugin registration, settings, shared instances |
| `zhdict_ui.lua` | core window shell, lookup/result/vertical view, home, history/favorites, search bar and footer |
| `zhdict_ui_dictmgr.lua` | dictionary manager screens and download/export/copy/delete actions (mixed into `ZhDictWindow`) |
| `zhdict_ui_settings.lua` | settings, guide, license, language picker, overflow menu and OTA updater UI (mixed into `ZhDictWindow`) |
| `zhdict_sdcv.lua` | sdcv commands, directory routing, JSON parsing, result cache |
| `zhdict_converter.lua` | lazy Chinese conversion and English stemming |
| `zhdict_history.lua` | bounded/persisted history and favorites |
| `zhdict_fonts.lua` | font discovery cache and body CSS |
| `zhdict_downloader.lua` | curl/GNU wget/LuaSec download chain, PID cleanup, df free-space check, error classification |
| `zhdict_progress.lua` | 1s progress polling and dismissable E-Ink progress toast with dirty-rect repaint |
| `zhdict_dictmgr.lua` | dictionary scan/copy/remove/delete/catalog and MOE download handling |
| `zhdict_dictmgr_native.lua` | Android (BOOX/HyRead) StarDict export and Kobo Nickel native dicthtml install (mixed into `DictMgr`) |
| `zhdict_updater.lua` | atomic plugin self-updater with SHA-256 and syntax verification |
| `zhdict_cre_vertical.lua` | optional `koreader-tw` CREngine vertical-text renderer for MOE dictionaries |
| `zhdict_l10n.lua` | five locales and all in-app guide text |
| `tools/build_zhdict_tables.py` | rebuild OpenCC offline tables |
| `tools/moe_datasets.json` | MOE official dataset metadata, URLs, and versions |
| `tools/build_moe_official_stardict.py` | current MOE XLSX → StarDict builder |
| `tools/build_moe_official_kobo.py` | built MOE StarDict → Kobo DictHTML (`.kobo.zip` via `dictgen`) builder |
| `tools/build_moedict_stardict.py` | legacy g0v builder + shared dictzip helpers |
| `tools/package_moe_dicts.py` | package standalone StarDict & Kobo ZIPs and `dicts-manifest.json` |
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
    when sizing/truncating text. Do not use Unicode symbols or non-BMP emojis
    (e.g. `🔍`) as icon substitutes—Kindle fonts render non-BMP emojis as tofu.
11. Full-screen Guide view opened from Dictionary Management must return to
    the manager; home/settings entry returns to its previous view.
12. `Trapper:dismissableRunInSubprocess(fn, widget)` expects a widget table to
    be shown first via `UIManager:show(widget)` (and closed after clearing
    `widget.dismiss_callback = nil`), and returns a single serialized payload
    (wrap return tuples in a plain Lua table).
13. `Notification:notify(text, Notification.SOURCE_ALWAYS_SHOW, true)` must
    pass `SOURCE_ALWAYS_SHOW` (`0x8000`) or KOReader silently suppresses it.
14. Performance invariants: `SdcvBackend:listDictionaries()` scans local `.ifo`
    files via `lfs` directly (skipping `sdcv --list-dicts` when found),
    single-dictionary lookups route `--data-dir` to the dictionary's leaf
    folder (`dict_subdirs`), and `getScannedDicts()`, `loadCuratedCatalog()`,
    and `getValidatedFontPath()` remain cached.

## Dictionary, Settings, and Guide UI model

Management, Settings, and Guide share a cohesive full-screen card UI with
segmented top tabs (`radius = 12` outer cards, inset rounded segmented pills,
and high-contrast e-ink muted text `COLOR_TEXT_MUTED`):

- **Manage Dictionaries (`view_mode == "dict_mgr"`)**: 3 tabs — **Installed**
  (with one-tap In use / Paused status pill, pagination, and More menu for
  Rescan / Enable all / Data & license / Delete), **Chinese (MOE)** (3-stage
  download with live MB/% toast, SHA-256 verification, atomic install, and
  Check for updates), and **Multilingual** (curated KOReader catalog with
  language filters and 2-stage download with live MB/% toast and auto-rescan).
  Tab order and default filter adapt to the active UI locale.
- **Settings (`view_mode == "settings"`)**: 2 tabs — **Appearance & language**
  (font size presets, ±2 body stepper, UI/body fonts + inline reset, UI
  language) and **Chinese lookup** (direction, variants, erhua, display script).
- **Guide (`view_mode == "guide"`)**: 3 concise card tabs across all 5 locales.

Detailed metadata and built-in copy/remove/delete actions belong in the
per-dictionary details dialog. Data and license information belongs in the
read-only “Data and license” page opened from More and must remain separate
from the AGPL software-license block.

## MOE dictionary data

The current full-data package contains:

| Dictionary | Data version | Headwords |
|---|---:|---:|
| Revised | `2015_20260929` | 161,182 |
| Mini | `2019_20260929` | 4,311 |
| Concised | `2014_20260929` | 44,445 |
| Idioms | `2020_20260929` | 5,489 |

These are data aggregates, not AGPL source:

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
  zhdict_sdcv.lua zhdict_history.lua zhdict_fonts.lua zhdict_downloader.lua \
  zhdict_progress.lua zhdict_dictmgr.lua zhdict_dictmgr_native.lua zhdict_updater.lua zhdict_cre_vertical.lua \
  zhdict_ui.lua zhdict_ui_dictmgr.lua zhdict_ui_settings.lua; do
  luajit -bl "$f" /dev/null
done
luajit spec/zhdict_converter_spec.lua
luajit spec/zhdict_downloader_spec.lua
luajit spec/zhdict_plugin_spec.lua
luajit spec/zhdict_updater_spec.lua

# Current official dictionaries & standalone packages (StarDict + optional Kobo)
python3 tools/build_moe_official_stardict.py --dataset all --output-root dist/dicts
python3 tools/build_moe_official_kobo.py --dataset all --input-root dist/dicts --output-root dist/kobo-dicts
python3 tools/package_moe_dicts.py --input-root dist/dicts --kobo-root dist/kobo-dicts --output-dir dist/dict-packages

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
- Do not move dictionary data under the AGPL code license.
- Do not bypass `sdcv --` before query words.
- Do not delete outside a scanned dictionary root.
- Do not claim a download completed just because KOReader scheduled it.
