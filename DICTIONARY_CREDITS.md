# Dictionary Table Credits and Licenses

The plugin source code in `pocketdictionary.koplugin` is licensed under **GNU AGPLv3** ([`LICENSE`](LICENSE)).
Bundled conversion tables and optional bundled dictionary data are separate data aggregates
governed by their own upstream licenses below.

## OpenCC (Open Chinese Convert) — `zhdict_tables.tsv`

- Source: <https://github.com/BYVoid/OpenCC> (`ver.1.1.9`, commit `556ed22496d650bd0b13b6c163be9814637970ae`)
- License: Apache License 2.0 ([`licenses/OPENCC-APACHE-2.0.txt`](licenses/OPENCC-APACHE-2.0.txt))
- Files used by `tools/build_zhdict_tables.py`:
  - `data/dictionary/STCharacters.txt`
  - `data/dictionary/STPhrases.txt`
  - `data/dictionary/TSCharacters.txt`
  - `data/dictionary/TSPhrases.txt`
  - `data/dictionary/TWVariants.txt`
  - `data/dictionary/TWVariantsRevPhrases.txt`

## 教育部官方辭典系列 — Standalone Packages (`dicts-latest` → `koreader/data/dict/`)

The standalone MOE dictionary packages (built via `tools/build_moe_official_stardict.py`,
packaged via `tools/package_moe_dicts.py`, and published by `.github/workflows/publish-dicts.yml`
to the [`dicts-latest`](https://github.com/aminztw/pocketdictionary.koplugin/releases/tag/dicts-latest)
release for in-plugin download or manual placement into `koreader/data/dict/`, not stored in Git history)
include StarDict and Kobo DictHTML conversions of official MOE dictionaries:

### 國語辭典系列（Mandarin）

- **修訂本 data version**: `2015_20260929`, 中華民國110年11月臺灣學術網路第六版
- **小字典 data version**: `2019_20260929`, 中華民國110年7月臺灣學術網路第四版
- **簡編本 data version**: `2014_20260929`, 中華民國110年11月臺灣學術網路第三版
- **成語典 data version**: `2020_20260929`
- **Original dictionary content**: 中華民國教育部／國家教育研究院語文教育及編譯研究中心
- **Official public license page**: <https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/respub/index.html>
- **Content license**: **創用CC 姓名標示－禁止改作 臺灣3.0版（CC BY-ND 3.0 TW）**. Every official XLSX field value and entry row is preserved; only StarDict/HTML container conversion is performed.
- **Official XLSX source**: <https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/respub/index.html>
  - Revised: <https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/respub/download/dict_revised_2015_20260929.zip>
  - Mini: <https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/respub/download/dict_mini_2019_20260929.zip>
  - Concised: <https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/respub/download/dict_concised_2014_20260929.zip>
  - Idioms: <https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/respub/download/dict_idioms_2020_20260929.zip>
- Each Mandarin dictionary package includes the complete official `MOE_USAGE_INSTRUCTIONS.odt`, which must remain with redistributed data.

### 臺灣台語常用詞辭典（Taiwanese Hokkien）

- **臺灣台語常用詞辭典 data version**: `20261231`, 臺灣學術網路第二版（中華民國112年6月）
- **Original dictionary content**: 中華民國教育部
- **Official download page**: <https://sutian.moe.edu.tw/zh-hant/siongkuantsuguan/>
- **Official copyright/license page**: <https://sutian.moe.edu.tw/zh-hant/piantsip/pankhuan-singbing/>
- **Official ODS source**: <https://sutian.moe.edu.tw/media/senn/ods/kautian.ods>
- **Content license**: **創用CC 姓名標示－禁止改作 臺灣3.0版（CC BY-ND 3.0 TW）**. Every official ODS field value (including `詞目`, `義項`, `例句`, alternate readings, `異用字`, `語音差異`, and synonym/antonym links) is preserved verbatim; only StarDict/DictHTML container conversion is performed.
- Includes a generated OpenDocument `MOE_USAGE_INSTRUCTIONS.odt` containing the official CC BY-ND 3.0 TW attribution, source URLs, and SHA-256 checksum.

### 臺灣客語辭典（Taiwanese Hakka — 6-dialect unified）

- **臺灣客語辭典 data version**: `20261020`, 線上版（六腔文字資料）
- **Original dictionary content**: 中華民國教育部
- **Official download page**: <https://hakkadict.moe.edu.tw/resource_download>
- **Official copyright/license page**: <https://hakkadict.moe.edu.tw/directions/%E7%AD%94%E5%AE%A2%E5%95%8F/%E7%89%88%E6%9C%AC%E6%8E%88%E6%AC%8A>
- **Official ODS sources**: 四縣腔、海陸腔、大埔腔、饒平腔、詔安腔、南四縣腔（`*_詞條詞目文字.ods` from `resource_download`）
- **Content license**: **創用CC 姓名標示－禁止改作 臺灣3.0版（CC BY-ND 3.0 TW）**. Every non-empty official ODS field value across all 6 dialects is preserved verbatim; only StarDict/DictHTML container conversion is performed.
- Includes a generated OpenDocument `MOE_USAGE_INSTRUCTIONS.odt` containing the official CC BY-ND 3.0 TW attribution, all 6 source URLs, and combined SHA-256 checksum.

The generated `.ifo` records also contain the source URL and SHA-256 of the
official source bytes. Keep those values unchanged when redistributing the generated
dictionary files.
