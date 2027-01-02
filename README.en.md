<div align="center">

# Pocket Dictionary (`pocketdictionary.koplugin`)

**Look up any word without reaching for your phone.**

Download official Taiwanese MOE dictionaries and multilingual StarDict catalogs over Wi-Fi.<br />
Zero reading overhead when you turn pages—full-screen clarity, cross-script Chinese &amp; English stemming,<br />
**vertical MOE typesetting, and native Kobo / BOOX / HyRead integration when you need it.**

[![Release](https://img.shields.io/github/v/release/aminztw/pocketdictionary.koplugin?label=Release&style=flat-square&color=2f363d)](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest)
[![Platforms](https://img.shields.io/badge/Platforms-Kindle%20%7C%20Kobo%20%7C%20Android-586069?style=flat-square)](#install)
[![License](https://img.shields.io/badge/License-AGPL--3.0-586069?style=flat-square)](LICENSE)

[⬇️ Download Latest](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest/download/pocketdictionary.koplugin.zip) · [🚀 Quick Install](#install) · [📱 Native Dictionaries](#native) · [⚙️ Settings](#settings) · [🛠️ Development](DEVELOPMENT.md) · [🌐 繁體中文](README.md)

<br />

<img src="docs/images/hero-en.png" width="880" alt="Pocket Dictionary screenshots: search home, English lookup result, and MOE vertical mode" />

</div>

---

Nothing breaks reading flow faster than unlocking your phone just to check a word. **Pocket Dictionary** is built specifically for e-ink: it stays completely dormant while you read, opens into a calm full-screen workspace when you tap a word, and works fully offline once installed.

## 1. Install over Wi-Fi, Read Offline

Skip USB cables and manual file hunting. Open **Manage dictionaries** to grab official Taiwanese MOE dictionaries — Mandarin (**Revised / Moedict**, **Concised**, **Idioms**, **Mini**), **Taiwanese Hokkien**, and **Taiwanese Hakka** (6-dialect unified) — alongside multilingual StarDict catalogs. Every download checks free space first, supports one-tap cancel, and checks for updates right inside the app.

| <img src="docs/images/kindle-pocket-dictionary-en.png" width="240" alt="Pocket Dictionary English home screen" /> | <img src="docs/images/kindle-pocket-dictionary-manage.png" width="240" alt="Manage dictionaries Chinese MOE tab screenshot" /> |
| :---: | :---: |
| **Search Home**<br />Clean layout with dictionary switcher &amp; history | **In-App Dictionary Downloads**<br />Install official MOE &amp; multilingual packs offline |

## 2. Clear Horizontally, Authentic Vertically

On vertical-capable **[KOReader TW](https://github.com/aminztw/koreader-tw)** builds, official MOE dictionaries offer a one-tap **Vertical / Horizontal** toggle right on the result page—complete with right-side Bopomofo tone placement, upright 1–2 digit numerals, RTL paging, and clickable cross-references (automatically hidden with zero overhead on vanilla KOReader).

| <img src="docs/images/kindle-pocket-dictionary-result-en.png" width="240" alt="Pocket Dictionary English lookup result" /> | <img src="docs/images/kindle-pocket-dictionary-vertical.png" width="240" alt="MOE dictionary vertical mode screenshot" /> |
| :---: | :---: |
| **Full-Screen Definitions**<br />Generous typography with English WordNet + Wiktionary | **MOE Vertical Mode (KOReader TW)**<br />Right-side Bopomofo tones &amp; RTL pagination |

## 3. Cross-Script Chinese &amp; English Stemming

Read across scripts and inflections effortlessly. Looking up simplified `图书馆` automatically matches **`圖書館`**, single-character `发` expands to `發` / `髮`, print variants and trailing erhua are normalized, and English queries stem `running → run` and `went → go`.

| <img src="docs/images/kindle-pocket-dictionary-s2t.png" width="240" alt="Cross-script lookup matching simplified to traditional screenshot" /> |
| :---: |
| **Cross-Script Matching**<br />Query `图书馆` to match `圖書館` directly on-device |

## 4. One Download, Native Reader Support Too

Share the dictionaries you install with your e-reader's built-in shelf: install MOE dictionaries directly into **Kobo (Nickel)**, or export StarDict packs to **BOOX** and **HyRead** native dictionary folders with a single tap.

| <img src="docs/images/kindle-pocket-dictionary-native.png" width="240" alt="Export dictionary to native reader dialog screenshot" /> |
| :---: |
| **Native Reader Export**<br />One-tap export for BOOX / HyRead native dictionaries |

---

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

3. Restart KOReader and open **Search → Pocket Dictionary** (or from the highlight menu / gestures).
4. Over Wi-Fi, open **Manage dictionaries** to install from **Chinese (MOE)** or **Multilingual** tabs; tap **Check for updates** anytime to refresh MOE data.

> [!NOTE]
> **Upgrading from `zhdict.koplugin`**: Remove or rename the old folder first; settings, history, and favorites are preserved.

<details>
<summary>Prefer installing dictionaries manually over USB?</summary>

Download MOE dictionary ZIPs from [`dicts-latest`](https://github.com/aminztw/pocketdictionary.koplugin/releases/tag/dicts-latest), or copy any StarDict folder (`.ifo`, `.idx`, `.dict.dz`) into `koreader/data/dict/`, then tap **Manage dictionaries → More → Refresh dictionary list**.
</details>

<a id="native"></a>
## 📱 Native E-Reader Dictionaries

- **Kobo (Nickel)**: In **Chinese (MOE)**, select a dictionary → **Set as Kobo native dictionary** (installs to `.kobo/custom-dict/dicthtml-TW.zip`, shown as "Custom / TW"; switch slot or remove under **More → Kobo native dictionary settings**).
  - **Zhuyin in Nickel**: When installing a dictionary package with Zhuyin support, the plugin copies KOReader TW's bundled `NotoSansCJKtc-Regular.otf` to Kobo's `fonts/` folder if needed. Restart Kobo before looking up a word. Definitions still work if the font is unavailable, but Zhuyin may not display. No firmware patch or change to the book font is required.
- **BOOX / HyRead (Android)**: In **Manage dictionaries → Installed**, open details → **Export to native reader dictionary** (defaults: BOOX `/storage/emulated/0/dicts`, HyRead `/storage/emulated/0/Dict`; custom path and `.dict.dz` unpacking under **More → Native reader dictionary settings**).
- **Kindle**: Not currently included in native-shelf sync because Kindle's built-in reader requires Amazon's proprietary MOBI dictionary format (whose official `kindlegen` compiler is closed-source and discontinued); all MOE and StarDict dictionaries still work fully offline inside KOReader on Kindle.

<a id="settings"></a>
## ⚙️ Settings

Open top-right `☰` → **Settings** to customize UI/body fonts and sizes, switch across 5 UI languages, toggle auto-color / B&amp;W theme, and configure Chinese S2T/T2S, variants, erhua, display script, and MOE vertical/horizontal layout on KOReader TW. A built-in 5-language **Guide** is available from the home footer.

## ❓ FAQ

<details>
<summary>Why do some Taiwanese Hokkien or Hakka entries show □ boxes or shifted tone marks?</summary>

The dictionary files are intact. Official MOE Hokkien and Hakka dictionaries include rare CJK Extension A/B characters (such as `𥍉` and `㘝`) and Tâi-lô combining tone marks that default e-reader fonts often lack. Pocket Dictionary automatically falls back to installed Ext-B supplementary fonts (`TW-Sung-Ext-B`, `TW-Kai-Ext-B`, `Plangothic`, etc.—available in one tap via **[TC Font Manager `tcfontman.koplugin`](https://github.com/aminztw/tcfontman.koplugin)**) in both horizontal and vertical modes. Because Kobo's native Nickel reader uses its system font, rare Ext-B characters are best viewed inside KOReader.
</details>

## 🧭 KOReader TW Plugin Ecosystem

| Project | Highlights |
| --- | --- |
| **[KOReader TW](https://github.com/aminztw/koreader-tw)** | Traditional Chinese vertical reading &amp; color e-ink tuning, bundling all four plugins below |
| **[KaiJuan Library](https://github.com/aminztw/kaijuan.koplugin)** | Browse free legal Chinese catalogs &amp; private OPDS over Wi-Fi as clean offline books |
| **Pocket Dictionary** *(This plugin)* | Official MOE Mandarin, Hokkien &amp; Hakka dictionaries, vertical mode, cross-script lookup &amp; native sync |
| **[TC Font Manager](https://github.com/aminztw/tcfontman.koplugin)** | One-tap Wi-Fi installer for open-source TC, S2T, CNS Ext-B &amp; Bopomofo fonts |
| **[Offline Bopomofo](https://github.com/aminztw/bopomofo.koplugin)** | 170K+ phrase Daqian Zhuyin keyboard with low-flash updates &amp; live T/S toggle |

## 🙏 Development &amp; License

- Architecture, tests, dictionary builders, and packaging: [`DEVELOPMENT.md`](DEVELOPMENT.md).
- Plugin code: **GNU AGPLv3** ([`LICENSE`](LICENSE)) · OpenCC data: Apache 2.0 · Optional MOE dictionaries: **CC BY-ND 3.0 TW** ([`DICTIONARY_CREDITS.md`](DICTIONARY_CREDITS.md)).
