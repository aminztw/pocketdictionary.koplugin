# Pocket Dictionary for KOReader

[Traditional Chinese](README.md) | English

Pocket Dictionary is an offline-first, full-screen dictionary plugin that keeps definitions one tap away while you read.

## Why install it

- **Stay in the reading flow**: Open it from KOReader Search, a Reader highlight menu, or a gesture.
- **Use it offline**: Keep StarDict dictionaries on the device for travel and areas without Wi-Fi.
- **Search with flexibility**: Use exact-first lookup, fuzzy fallback, cross-references, history, and favorites.
- **Manage dictionaries effortlessly**: Download official MOE Chinese and curated multilingual dictionaries in-app with live progress, then enable or disable each dictionary with one tap.
- **Choose a focused setup**: Keep only the dictionaries you need or make several languages and subjects available at once.
- **Adjust the reading experience**: Change UI and body fonts, font sizes, interface language, and Chinese lookup options.
- **Avoid background overhead**: It does not add reading or page-turning hooks to everyday KOReader use.

<p align="center">
  <img src="docs/images/kindle-pocket-dictionary-en.png" width="520" alt="Pocket Dictionary English home screen">
  <br>
  <sub>English home screen with search, selected dictionary, recent lookups, and quick navigation.</sub>
</p>

<p align="center">
  <img src="docs/images/kindle-pocket-dictionary-result-en.png" width="520" alt="Pocket Dictionary English lookup result">
  <br>
  <sub>English lookup result for “library”.</sub>
</p>

## Download

Visit the [latest Releases page](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest) to download the single lightweight plugin package:

- **`pocketdictionary.koplugin.zip`** (~200 KB): Includes the full plugin and offline OpenCC Traditional/Simplified conversion tables.

### Get dictionaries in-app

No large bundled ZIP is required:

1. Open Pocket Dictionary and tap **Manage dictionaries** (or tap the onboarding button on the empty home screen).
2. Switch between the **Multilingual** tab (curated from KOReader's official catalog, filtered by language) and **Chinese (MOE)** tab (MOE Revised / Concised / Idioms / Mini) while connected to Wi-Fi.
3. Downloads display live MB/% progress with tap-to-cancel, verify SHA-256 checksums for official MOE packages, extract automatically, and work **completely offline** afterward. Tap **Check for updates** anytime to update MOE dictionaries without reinstalling the plugin.

> Prefer manual USB installation? Download standalone offline MOE dictionary ZIPs from the [`dicts-latest` Release](https://github.com/aminztw/pocketdictionary.koplugin/releases/tag/dicts-latest) and copy the extracted folders into `koreader/data/dict/`.

## Install in three steps

1. Download and unzip `pocketdictionary.koplugin.zip`.
2. Copy the `pocketdictionary.koplugin/` folder into the KOReader `plugins/` directory:
   - **Kindle**: `koreader/plugins/pocketdictionary.koplugin/`
   - **Kobo**: `.adds/koreader/plugins/pocketdictionary.koplugin/`
   - **Android**: `/sdcard/koreader/plugins/pocketdictionary.koplugin/`
3. Restart KOReader.

Then open **Search → Pocket Dictionary**.

## Start searching

1. Open Pocket Dictionary from Search, the highlight menu, or a gesture.
2. Tap the search field and enter a word.
3. Continue through cross-references, or add the result to Favorites.

Pocket Dictionary supports multiple StarDict dictionaries, exact-first search, English stemming, and optional Chinese variants. Every lookup, history entry, and favorite stays available inside the plugin.

## Dictionary management

Use the full-screen **Manage dictionaries** view to scan, enable, disable, download, update, or remove dictionaries across three tabs (**Installed**, **Multilingual**, and **Chinese (MOE)**—automatically ordered to match your UI language):

- Download curated multilingual dictionaries or official MOE Chinese dictionaries directly inside the plugin with live download progress and automatic rescanning.
- Check for MOE dictionary updates anytime via **Check for updates** without reinstalling the plugin.
- Toggle any installed dictionary **In use** / **Paused** with one tap, or tap a dictionary card for details and removal.
- External dictionary roots (`koreader/data/dict/`) and any legacy plugin-bundled dictionaries are scanned automatically.
- StarDict folders placed manually via USB (including standalone ZIPs from [`dicts-latest`](https://github.com/aminztw/pocketdictionary.koplugin/releases/tag/dicts-latest)) must contain files such as `.ifo`, `.idx`, and `.dict.dz`.
- **Native e-reader integration**:
  - **BOOX / HyRead (Android)**: Tap any installed dictionary card to export or remove a native StarDict copy (defaults to `/storage/emulated/0/dicts` on BOOX and `/storage/emulated/0/Dict` on HyRead, with custom folder and `.dict.dz` unpacking options under **More → Native reader dictionary settings**).
  - **Kobo (Nickel)**: Under **Chinese (MOE)**, choose any MOE dictionary and tap **Set as Kobo native dictionary** to download the SHA-256-verified Kobo `dicthtml` package into `.kobo/custom-dict/dicthtml-TW.zip` (switchable to `dicthtml-zh.zip` / `dicthtml-zh-TW.zip` under **More → Kobo native dictionary settings**). Exit KOReader or reboot, then long-press a word in a book to use it (Kobo shows custom dictionaries as "Custom / TW" rather than the dictionary title).

## Settings

Open the top-right menu → **Settings** (full-screen **Appearance & language** and **Chinese lookup** tabs) to change:

- Interface and body font size (4 presets plus ±2 fine-tuning)
- Interface and body fonts (with one-tap reset)
- Interface language (5 locales)
- Chinese conversion direction, variant characters, erhua stripping, and display script
- Built-in tabbed **Guide** accessible from the home footer and dictionary manager

## Compatibility

Pocket Dictionary supports original KOReader and the [KOReader-TW](https://github.com/aminztw/koreader-tw) Traditional Chinese branch (which bundles this plugin by default) on Kindle, Kobo, Android, and compatible KOReader devices.

## License

- Plugin code: GNU GPLv3
- OpenCC conversion data: Apache License 2.0
- Optional MOE dictionary data: CC BY-ND 3.0 TW

See [`LICENSE`](LICENSE) and [`DICTIONARY_CREDITS.md`](DICTIONARY_CREDITS.md) for details.
