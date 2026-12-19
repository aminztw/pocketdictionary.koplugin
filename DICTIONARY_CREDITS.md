# Dictionary Table Credits and Licenses

The offline conversion table (`zhdict_tables.tsv`) bundled with `zhdict.koplugin`
is generated from the following upstream open-source project:

## OpenCC (Open Chinese Convert)

- Source: <https://github.com/BYVoid/OpenCC> (`ver.1.1.9`, commit `556ed22496d650bd0b13b6c163be9814637970ae`)
- License: Apache License 2.0 ([`licenses/OPENCC-APACHE-2.0.txt`](licenses/OPENCC-APACHE-2.0.txt))
- Files used by `tools/build_zhdict_tables.py`:
  - `data/dictionary/STCharacters.txt`
  - `data/dictionary/STPhrases.txt`
  - `data/dictionary/TSCharacters.txt`
  - `data/dictionary/TSPhrases.txt`
  - `data/dictionary/TWVariants.txt`
  - `data/dictionary/TWVariantsRevPhrases.txt`
