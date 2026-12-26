<div align="center">

# pocketdictionary.koplugin — Pocket Dictionary

A full-screen offline dictionary plugin for KOReader: download official Taiwanese MOE Chinese and multilingual StarDict dictionaries over Wi-Fi, with cross-script S2T/T2S lookup, English stemming, and native Kobo, BOOX, and HyRead integration.

[![Release](https://img.shields.io/github/v/release/aminztw/pocketdictionary.koplugin?label=Release&style=flat-square&color=2f363d)](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest)
[![Platforms](https://img.shields.io/badge/Platforms-Kindle%20%7C%20Kobo%20%7C%20Android-586069?style=flat-square)](#install)
[![License](https://img.shields.io/badge/License-GPL--3.0-586069?style=flat-square)](LICENSE)

[⬇️ Download Latest](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest/download/pocketdictionary.koplugin.zip) · [🚀 Quick Install](#install) · [⭐ Key Features](#features) · [📱 Native Dictionaries](#native) · [🛠️ Development](DEVELOPMENT.md) · [🌐 繁體中文](README.md)

</div>

---

| <img src="docs/images/kindle-pocket-dictionary-en.png" width="260" alt="Pocket Dictionary English home screen" /> | <img src="docs/images/kindle-pocket-dictionary-result-en.png" width="260" alt="Pocket Dictionary English lookup result" /> |
| :---: | :---: |
| **Search Home**<br />Dictionary switcher, history, and favorites | **Lookup Result**<br />Full-screen result view for “library” |

<a id="features"></a>
## ⭐ Key Features

- **In-app dictionary downloads**: Install the four official MOE Chinese dictionaries (Revised, Concised, Idioms, Mini) and curated multilingual dictionaries from KOReader's catalog directly over Wi-Fi. It checks free storage first, shows live MB/% progress on a single cancelable card, and works fully offline afterward.
- **Cross-script Chinese & English stemming**: Searching `头发` finds `頭髮`, searching `发` adds `發`/`髮`, and common variant characters and trailing erhua are handled automatically. English lookups stem inflections (`running` → `run`, `went` → `go`).
- **Optional native reader integration**: Install MOE dictionaries directly into Kobo's native reader, or export installed StarDict dictionaries to BOOX and HyRead native reader folders.
- **Clean full-screen reading without overhead**: Adjustable fonts and sizes, history, favorites, and cross-reference links. It registers no background reading or page-turn hooks during normal reading.

<a id="install"></a>
## 🚀 Quick Install

> [!TIP]
> **[KOReader TW](https://github.com/aminztw/koreader-tw)** already bundles this plugin at the top of the Search menu—no separate installation needed.

### 1. Download the plugin

Download the latest zip directly: **[pocketdictionary.koplugin.zip](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest/download/pocketdictionary.koplugin.zip)** (~200 KB), or browse the [Releases page](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest). Unzip it to get the `pocketdictionary.koplugin/` folder.

### 2. Copy to KOReader

Copy `pocketdictionary.koplugin/` into your KOReader `plugins/` directory:

- **Kindle**: `koreader/plugins/pocketdictionary.koplugin/`
- **Kobo**: `.adds/koreader/plugins/pocketdictionary.koplugin/` (enable hidden files on your computer if `.adds` is not visible)
- **Android**: `/sdcard/koreader/plugins/pocketdictionary.koplugin/`

> [!NOTE]
> **Upgrading from `zhdict.koplugin`**: Remove or rename `zhdict.koplugin/` first so both copies don't load. Your settings, history, and favorites are preserved.

### 3. Restart and open

Restart KOReader and open **Search → Pocket Dictionary**. You can also open it from the Reader highlight menu or bind it to a gesture.

### 4. Download dictionaries in-app

1. Connect to Wi-Fi and open **Manage dictionaries** (or tap the button on the empty home screen).
2. Use the **Multilingual** tab or **Chinese (MOE)** tab (tab order matches your UI language).
3. Tap a dictionary to download and install it. Use **Check for updates** in the MOE tab whenever you want newer dictionary data without reinstalling the plugin.

<details>
<summary>Prefer installing dictionaries manually over USB?</summary>

Download standalone MOE dictionary ZIPs from [`dicts-latest`](https://github.com/aminztw/pocketdictionary.koplugin/releases/tag/dicts-latest), or copy any StarDict folder containing `.ifo`, `.idx`, and `.dict.dz` into `koreader/data/dict/`, then go to **Manage dictionaries → More → Refresh dictionary list**.
</details>

<a id="native"></a>
## 📱 Native e-reader dictionaries

- **Kobo (Nickel)**: Under **Chinese (MOE)**, choose a dictionary and tap **Set as Kobo native dictionary**. It downloads and verifies the Kobo `dicthtml` package into `.kobo/custom-dict/dicthtml-TW.zip` (switchable to `dicthtml-zh.zip` / `dicthtml-zh-TW.zip` or removable under **More → Kobo native dictionary settings**). Exit KOReader or reboot, then long-press a word in a book. Kobo labels custom slots as "Custom / TW" rather than the dictionary title.
- **BOOX / HyRead (Android)**: In **Manage dictionaries → Installed**, open a dictionary's details and tap **Export to native reader dictionary** (defaults to `/storage/emulated/0/dicts` on BOOX and `/storage/emulated/0/Dict` on HyRead). Custom folders and `.dict.dz` unpacking for HyRead are under **More → Native reader dictionary settings**.

<a id="settings"></a>
## ⚙️ Settings

Open the top-right menu → **Settings** (two tabs: **Appearance & language** and **Chinese lookup**) to adjust:

- Body font size (4 presets plus `±2` fine-tuning) and UI font size
- UI and body fonts, with one-tap reset
- Interface language (5 locales)
- Chinese conversion direction, variant characters, erhua stripping, and display script

A built-in 5-language **Guide** is available from the home screen footer.

## 🧩 Related Plugins & KOReader TW

| Project | Description |
| --- | --- |
| **[KOReader TW](https://github.com/aminztw/koreader-tw)** | Traditional Chinese vertical-reading fork (bundles all four plugins below out of the box) |
| [kaijuan.koplugin](https://github.com/aminztw/kaijuan.koplugin) | Search, browse, and download legal Chinese ebooks over Wi-Fi (epub.tw, Wikisource, Project Gutenberg, Internet Archive, and custom OPDS) |
| [tcfontman.koplugin](https://github.com/aminztw/tcfontman.koplugin) | Download and manage 15 free Traditional Chinese, S2T, and Bopomofo fonts over Wi-Fi |
| [bopomofo.koplugin](https://github.com/aminztw/bopomofo.koplugin) | Offline Traditional Chinese Bopomofo input |

## 🙏 Development & License

Architecture, tests, dictionary builders, SHA-256 verification, and packaging details are in [`DEVELOPMENT.md`](DEVELOPMENT.md).

- Plugin code: **GNU GPLv3** ([`LICENSE`](LICENSE))
- OpenCC conversion data: Apache License 2.0
- Optional MOE dictionary data: **CC BY-ND 3.0 TW** (see [`DICTIONARY_CREDITS.md`](DICTIONARY_CREDITS.md))
