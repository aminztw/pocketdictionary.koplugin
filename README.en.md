<div align="center">

# pocketdictionary.koplugin — Pocket Dictionary

Download official Taiwanese MOE and multilingual StarDict dictionaries over Wi-Fi, with native Kobo, BOOX, and HyRead integration.

[![Release](https://img.shields.io/github/v/release/aminztw/pocketdictionary.koplugin?label=Release&style=flat-square&color=2f363d)](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest)
[![Platforms](https://img.shields.io/badge/Platforms-Kindle%20%7C%20Kobo%20%7C%20Android-586069?style=flat-square)](#install)
[![License](https://img.shields.io/badge/License-GPL--3.0-586069?style=flat-square)](LICENSE)

[⬇️ Download Latest](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest/download/pocketdictionary.koplugin.zip) · [🚀 Quick Install](#install) · [⭐ Key Features](#features) · [📱 Native Dictionaries](#native) · [🛠️ Development](DEVELOPMENT.md) · [🌐 繁體中文](README.md)

</div>

---

| <img src="docs/images/kindle-pocket-dictionary-en.png" width="240" alt="Pocket Dictionary English home screen" /> | <img src="docs/images/kindle-pocket-dictionary-result-en.png" width="240" alt="Pocket Dictionary English lookup result" /> |
| :---: | :---: |
| **Search Home**<br />Dictionary switcher, history, and favorites | **Lookup Result**<br />Full-screen result view for “library” |
| <img src="docs/images/kindle-pocket-dictionary-vertical.png" width="240" alt="MOE dictionary vertical mode screenshot" /> | <img src="docs/images/kindle-pocket-dictionary-manage.png" width="240" alt="Manage dictionaries Chinese MOE tab screenshot" /> |
| **MOE Vertical Mode (KOReader TW)**<br />Right-side Bopomofo tones &amp; RTL paging | **In-App MOE Downloads**<br />One-tap install over Wi-Fi for offline use |

<a id="features"></a>
## ⭐ Key Features

- **In-app Wi-Fi downloads**: Install the four MOE Chinese dictionaries (Revised, Concised, Idioms, Mini) and multilingual StarDict catalogs with free-space checks and cancelable progress.
- **Cross-script Chinese & English stemming**: `头发` finds `頭髮`, `发` adds `發`/`髮`, plus variants, erhua stripping, and `running → run` / `went → go`.
- **Vertical layout for MOE dictionaries (KOReader TW)**: On vertical-capable KOReader TW builds, the four MOE Chinese dictionaries support one-tap horizontal/vertical switching on the result page and in Settings, with right-side Bopomofo tone placement, upright 1–2 digit numerals, RTL pagination, and cross-reference link tapping (automatically hidden with zero overhead on vanilla KOReader).
- **Native reader integration**: Install MOE dictionaries directly into **Kobo**, or export StarDict dictionaries to **BOOX** and **HyRead**.
- **Clean full-screen UI, zero reading overhead**: Adjustable fonts/sizes, history, favorites, and cross-reference links with no background reading hooks.

<a id="install"></a>
## 🚀 Quick Install

> [!TIP]
> **[KOReader TW](https://github.com/aminztw/koreader-tw)** already bundles this plugin at the top of the Search menu.

1. Download **[pocketdictionary.koplugin.zip](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest/download/pocketdictionary.koplugin.zip)** (~200 KB) and unzip it.
2. Copy `pocketdictionary.koplugin/` into your KOReader `plugins/` folder:

   | Device | Path |
   | --- | --- |
   | **Kindle** | `koreader/plugins/pocketdictionary.koplugin/` |
   | **Kobo** | `.adds/koreader/plugins/pocketdictionary.koplugin/` (show hidden files) |
   | **Android** | `/sdcard/koreader/plugins/pocketdictionary.koplugin/` |

3. Restart KOReader and open **Search → Pocket Dictionary** (or from highlight menu / gestures).
4. Over Wi-Fi, open **Manage dictionaries** to install from **Multilingual** or **Chinese (MOE)** tabs; tap **Check for updates** anytime to refresh MOE data.

> [!NOTE]
> **Upgrading from `zhdict.koplugin`**: Remove or rename the old folder first; settings, history, and favorites are preserved.

<details>
<summary>Prefer installing dictionaries manually over USB?</summary>

Download MOE dictionary ZIPs from [`dicts-latest`](https://github.com/aminztw/pocketdictionary.koplugin/releases/tag/dicts-latest), or copy any StarDict folder (`.ifo`, `.idx`, `.dict.dz`) into `koreader/data/dict/`, then tap **Manage dictionaries → More → Refresh dictionary list**.
</details>

<a id="native"></a>
## 📱 Native E-Reader Dictionaries

- **Kobo (Nickel)**: In **Chinese (MOE)**, select a dictionary → **Set as Kobo native dictionary** (installs to `.kobo/custom-dict/dicthtml-TW.zip`, shown as "Custom / TW"; switch slot or remove under **More → Kobo native dictionary settings**).
- **BOOX / HyRead (Android)**: In **Manage dictionaries → Installed**, open details → **Export to native reader dictionary** (defaults: BOOX `/storage/emulated/0/dicts`, HyRead `/storage/emulated/0/Dict`; custom path and `.dict.dz` unpacking under **More → Native reader dictionary settings**).

<a id="settings"></a>
## ⚙️ Settings

Open top-right **Settings** to customize UI/body fonts and sizes, switch across 5 UI languages, and configure Chinese S2T/T2S, variants, erhua, display script, and MOE vertical/horizontal layout on KOReader TW. A built-in 5-language **Guide** is available from the home footer.

## 🙏 Development & License

- Architecture, tests, dictionary builders, and packaging: [`DEVELOPMENT.md`](DEVELOPMENT.md).
- Plugin code: **GNU GPLv3** ([`LICENSE`](LICENSE)) · OpenCC data: Apache 2.0 · Optional MOE dictionaries: **CC BY-ND 3.0 TW** ([`DICTIONARY_CREDITS.md`](DICTIONARY_CREDITS.md)).
