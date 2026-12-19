# zhdict.koplugin — KOReader 獨立離線中文辭典外掛

適用原版 [KOReader](https://github.com/koreader/koreader) 與繁中縱書分支 [koreader-tategumi](https://github.com/aminztw/koreader-tategumi) 的**獨立全螢幕離線中文辭典外掛**。

從書架或閱讀器選單（或綁定手勢）打開專屬辭典介面後，輸入中文字詞即可透過你安裝的 StarDict 字典（例如萌典、教育部國語辭典或現代漢語詞典）查詢釋義，並自動補上對應的**繁體／簡體／台灣常見異體字／兒化音去尾**候選詞。

**平常看書、開書、翻頁完全不介入，零背景掛鉤、零效能負擔。**

> 需要繁體中文離線注音輸入？請參考搭配外掛 [bopomofo.koplugin](https://github.com/aminztw/bopomofo.koplugin)。

---

## 功能特色

- **獨立全螢幕辭典介面**：
  - 可從檔案管理（書架）與閱讀器的 **⚙ 工具 → 中文辭典** 開啟，也已註冊 Dispatcher 動作（`zhdict_open`），可自由綁定手勢或快捷選單。
  - 內建搜尋列（搭配 KOReader 鍵盤／拼音／注音輸入）、HTML/純文字釋義捲動閱讀、多筆結果切換（`◀` / `1 / N` / `▶` 與快速跳轉清單）及查詢歷史紀錄（自動去重並保存最近 50 筆）。
- **速度優先的精準查詢**：
  - 預設以 `sdcv --exact-search` 精準查詢，避開 Kindle 上最耗時的模糊搜尋；若精準查無結果，才會顯示「模糊搜尋」按鈕由你手動觸發，且會限制模糊搜尋候選數量以維持反應速度。
- **繁簡雙向／單向互通查詞**：
  - 詞組優先最長比對消歧（例如 `头发 → 頭髮`、`以后 → 以後`、`干杯 → 乾杯`、`面条 → 麵條`，同時保護 `皇后` 不誤轉成 `皇後`）。
  - 單字一對多補充候選（例如查 `发` 會同時查詢 `發`、`髮`；查 `干` 會查詢 `幹`、`乾`）。
  - 可在辭典內設定轉換方向：**繁簡雙向（S↔T）**、**僅簡→繁（繁體字典）**、**僅繁→簡（簡體字典）**。
- **台灣／正體常見異體字與兒化音支援**：
  - 支援 `臺灣 ↔ 台灣`、`臺 ↔ 台`、`裡 ↔ 裏`、`為 ↔ 爲`、`著 ↔ 着`、`線 ↔ 綫`、`甚麼 ↔ 什麼` 等常見印刷異體。
  - 查 `一點兒` 時自動補查 `一點`、`一点`；查 `小孩儿` 時自動補查 `小孩`。
- **零待機負擔、單例快取**：
  - 啟動 KOReader、開書、翻頁時完全不載入資料表也不掛載 `LanguageSupport`；模組級單例快取確保切換書籍也不會重複讀取 `zhdict_tables.tsv`（約 `191 KB`）。
- **彈性字典與閱讀設定**：
  - 可在辭典左上角選單勾選要啟用的 StarDict 字典、調整釋義字級（小／中／大／特大）、切換是否於開啟辭典時自動彈出輸入框。

---

## 安裝方式

> 注意：本外掛負責提供辭典介面與字詞轉換，本身不含釋義字典。使用前請確認你的 KOReader `data/dict/` 至少已經安裝一本中文 StarDict 字典。

1. 前往 [Releases](https://github.com/aminztw/zhdict.koplugin/releases/latest) 下載 **`zhdict.koplugin.zip`** 並解壓縮（測試階段也可先將執行期檔案放入 `zhdict.koplugin/` 資料夾測試）。
2. 將整個 `zhdict.koplugin/` 資料夾複製到設備的 KOReader `plugins/` 目錄：
   - **Kindle**：`koreader/plugins/zhdict.koplugin/`
   - **Kobo**：`.adds/koreader/plugins/zhdict.koplugin/`
   - **Android**：`/sdcard/koreader/plugins/zhdict.koplugin/`
3. 重新啟動 KOReader。

### 使用方式

- **開啟辭典**：從書架或閱讀器點擊頂部選單 → **⚙ 工具 → 中文辭典**（也可在手勢設定中綁定「中文辭典」）。
- **查詢字詞**：點擊搜尋列輸入中文字詞（或在設定中啟用「開啟時自動跳出輸入框」），送出後自動依目前轉換方向進行精準查詢。
- **切換設定**：點擊辭典左上角選單圖示可調整轉換方向、異體字互通、兒化音去尾、啟用字典、釋義字級與自動跳出輸入框。

---

## English Summary

`zhdict.koplugin` is a lightweight **standalone full-screen offline Chinese dictionary** plugin for KOReader. It removes all background reading/lookup hooks for zero idle overhead, and opens a dedicated dictionary UI from **Tools → Chinese Dictionary** (or via a Dispatcher gesture). It runs exact-first `sdcv` lookups with OpenCC-based Traditional/Simplified conversion (`both` / `s2t` / `t2s`), common Taiwan print variants, and optional trailing erhua (`兒`/`儿`) stripping, plus persistent lookup history, dictionary toggling, font-size control, and on-demand fuzzy fallback.

---

## 開發與測試

```sh
# 語法檢查與單元測試（僅需 LuaJIT）
for f in _meta.lua main.lua zhdict_l10n.lua zhdict_converter.lua zhdict_sdcv.lua zhdict_history.lua zhdict_ui.lua; do
  luajit -bl "$f" /dev/null
done
luajit spec/zhdict_converter_spec.lua
luajit spec/zhdict_plugin_spec.lua

# 從固定版本 OpenCC (ver.1.1.9) 重新建置離線轉換表（僅需 Python 3 與 git）
python3 tools/build_zhdict_tables.py
```

---

## 授權條款 / License

- 外掛程式碼採用 **GNU GPLv3** 授權，詳見 [`LICENSE`](LICENSE)。
- 內建離線轉換表 `zhdict_tables.tsv` 取自 [OpenCC](https://github.com/BYVoid/OpenCC)（`ver.1.1.9`，Apache License 2.0），詳見 [`DICTIONARY_CREDITS.md`](DICTIONARY_CREDITS.md) 與 [`licenses/OPENCC-APACHE-2.0.txt`](licenses/OPENCC-APACHE-2.0.txt)。
