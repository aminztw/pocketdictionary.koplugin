# Pocket Dictionary for KOReader

[Traditional Chinese](README.md) | English

Pocket Dictionary is an offline-first, full-screen dictionary plugin that keeps definitions one tap away while you read.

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

## Why install it

- **Stay in the reading flow**: Open it from KOReader Search, a Reader highlight menu, or a gesture.
- **Use it offline**: Keep StarDict dictionaries on the device for travel and areas without Wi-Fi.
- **Search with flexibility**: Use exact-first lookup, fuzzy fallback, cross-references, history, and favorites.
- **Manage dictionaries independently**: Copy optional built-in dictionaries to KOReader's personal dictionary library, then enable or disable them independently.
- **Choose a focused setup**: Keep only the dictionaries you need or make several languages and subjects available at once.
- **Adjust the reading experience**: Change UI and body fonts, font sizes, interface language, and Chinese lookup options.
- **Avoid background overhead**: It does not add reading or page-turning hooks to everyday KOReader use.

## Download

Visit the [latest Releases page](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest):

| Package | Best for |
|---|---|
| `pocketdictionary.koplugin.zip` | Lightweight installation with dictionaries already available under KOReader's `data/dict/`. |
| `pocketdictionary.koplugin-with-moedict.zip` | Immediate access to the revised MOE Taiwanese Mandarin dictionary. |
| `pocketdictionary.koplugin-with-all-moe-dicts.zip` | All four bundled MOE dictionaries: Revised, Concised, Mini, and Idioms. |

## Install in three steps

1. Download and unzip one of the release packages.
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

Use **Manage dictionaries** to scan, enable, disable, copy, download, or remove dictionaries.

- Optional bundled dictionaries can be copied into KOReader's personal dictionary folder.
- Each dictionary can be enabled or disabled independently.
- External dictionary roots and plugin-bundled dictionaries are scanned automatically.
- StarDict folders must contain files such as `.ifo`, `.idx`, and `.dict.dz`.

## Settings

Open `…` → **Settings** to change:

- Interface and body font size
- Interface and body fonts
- Interface language
- Chinese conversion and variant options
- Dictionary management and help

## Compatibility

Pocket Dictionary supports original KOReader and the [koreader-tategumi](https://github.com/aminztw/koreader-tategumi) Traditional Chinese branch on Kindle, Kobo, Android, and compatible KOReader devices.

## License

- Plugin code: GNU GPLv3
- OpenCC conversion data: Apache License 2.0
- Optional MOE dictionary data: CC BY-ND 3.0 TW

See [`LICENSE`](LICENSE) and [`DICTIONARY_CREDITS.md`](DICTIONARY_CREDITS.md) for details.
