# Pocket Dictionary — KOReader 隨身辭典（`pocketdictionary.koplugin`）

**Pocket Dictionary** 是適用原版 [KOReader](https://github.com/koreader/koreader) 與繁中縱書分支 [koreader-tategumi](https://github.com/aminztw/koreader-tategumi) 的**獨立全螢幕離線隨身辭典外掛**。KOReader 插件 ID 與安裝資料夾為 `pocketdictionary.koplugin`；內部 `zhdict_*` 設定鍵維持不變，以保留查詢設定與收藏資料。

從書架或閱讀器選單（或綁定手勢）打開專屬辭典介面後，輸入字詞即可透過你安裝的各種 StarDict 字典（如中文萌典、教育部國語辭典、英漢／漢英、日漢字典等）查詢釋義，並針對中文字詞自動補上對應的**繁體／簡體／台灣常見異體字／兒化音去尾**候選詞，針對英文單字則自動提供**常見詞形還原**候選。

**平常看書、開書、翻頁完全不介入，零背景掛鉤、零效能負擔。**

> 需要繁體中文離線注音輸入？請參考搭配外掛 [bopomofo.koplugin](https://github.com/aminztw/bopomofo.koplugin)。

---

## 功能特色

- **獨立全螢幕辭典介面**：
  - 可從檔案管理（書架）與閱讀器的 **🔍 搜尋 → 隨身辭典** 開啟；閱讀中反白任意字詞也可點選 **「隨身辭典」** 直達該詞釋義（不掛 `LanguageSupport`，平常翻頁零負擔）。
  - 已註冊 Dispatcher 動作（`zhdict_open`），可自由綁定 KOReader 手勢管理或快捷選單（QuickMenu）一秒開啟。
  - 預設直接進入**極簡搜尋首頁**（大留白、極簡黑白 SVG 辭典徽章 `resources/zhdict_emblem.svg`、內嵌圓角 `InputText` 搜尋框直接輸入，**不需額外彈出輸入對話框**；下方以輕量標籤顯示最近查過或試查詞，底部保留「最近查過／我的收藏／使用說明」三個圖示文字入口）。
  - 搜尋框下方可直接點選字典標籤快速切換（若只安裝 1 本字典則自動選取）。
  - 結果頁頂部內嵌搜尋列可繼續直接打字，右側為緊湊的**返回箭頭**（連環查詞時顯示）與**空心／實心星號收藏**鈕；列表頁右側為最近查過／我的收藏捷徑。
  - 內建釋義內「參見／也作／似／反」交叉引用連結連環查詞與 **返回堆疊**、**「我的收藏」** 單鍵收藏生詞，以及長按刪除單筆歷史／收藏紀錄。
- **速度優先的精準查詢**：
  - 預設以 `sdcv --exact-search` 精準查詢，避開 Kindle 上最耗時的模糊搜尋；若精準查無結果，才會顯示「找相似詞」按鈕由你手動觸發，且會限制模糊搜尋候選數量以維持反應速度。
  - 啟動查詢前會自動將字典目錄去重（避免 `./data/dict` 與 `DataStorage/data/dict` 重複掃描），並**只對包含目標字典的目錄呼叫 `sdcv`**，有效降低子行程啟動開銷。
  - 查詢詞前會加入 `--` 終止參數解析，因此 `-word`、`--word` 之類以連字號開頭的詞條仍會被當成搜尋詞，不會誤成為 `sdcv` 選項。
- **繁簡雙向／單向互通查詞與英文詞形還原**：
  - 詞組優先最長比對消歧（例如 `头发 → 頭髮`、`以后 → 以後`、`干杯 → 乾杯`、`面条 → 麵條`，同時保護 `皇后` 不誤轉成 `皇後`）。
  - 單字一對多補充候選（例如查 `发` 會同時查詢 `發`、`髮`；查 `干` 會查詢 `幹`、`乾`）。
  - 可在辭典內設定轉換方向：**繁簡互通（S↔T）**、**簡→繁（繁體字典）**、**繁→簡（簡體字典）**。
  - **英文詞形還原**：支援常見字尾變化與不規則動詞／名詞（如 `running → run`、`went → go`、`studies → study`）；純英文查詢完全不會載入中文轉換表。
- **台灣／正體常見異體字與兒化音支援**：
  - 支援 `臺灣 ↔ 台灣`、`臺 ↔ 台`、`裡 ↔ 裏`、`為 ↔ 爲`、`著 ↔ 着`、`線 ↔ 綫`、`甚麼 ↔ 什麼` 等常見印刷異體。
  - 查 `一點兒` 時自動補查 `一點`、`一点`；查 `小孩儿` 時自動補查 `小孩`。
- **安全字典管理與內建教學**：
- 管理字典首頁只顯示字典名稱與「使用中／暫停使用」，點字典才展開來源、大小、詞條數，以及加入／移除 KOReader 或刪除等進階操作。
- `pocketdictionary.koplugin/dicts/` 內的教育部字典皆唯讀保護，不可刪除；三／四字典包可分別把各本字典加入 `koreader/data/dict/zhdict_<資料夾名>/`。
- 新增字典集中為「下載字典」；重新掃描、全部啟用與刪除外部字典收在「更多」。
- 外部字典刪除前會顯示位置與大小並二次確認，只刪除對應 StarDict 檔案，且會拒絕 symlink 路徑。
  - 掃描、複製與刪除會拒絕 symlink 路徑；外部字典刪除只接受掃描時記錄的同名 StarDict companion 檔案，避免透過連結或竄改的路徑刪到字典目錄外。
  - 啟用／停用字典會和「目前字典」保持一致；停用目前字典會自動回到多字典模式，重新選取也會解除該字典的停用狀態。
  - **內建 5 語系使用教學**：在「管理字典」與「設定」中皆可開啟使用說明。
- **彈性外觀、自訂字體與 5 語系介面**：
  - 右上角 `…` → **設定** 支援橫排直選 4 檔字級：**小／標準／大／特大**（釋義內文預設 **`24 / 28 / 32 / 38`**，介面按鈕維持 **`18 / 20 / 23 / 26`**），並附 **`- 2` / `+ 2` 釋義字級微調（`20–48`）**，點中間數值可重設回該檔位預設值。
  - 可**分別自選介面字體與釋義字體**：自動遞迴掃描 `koreader/fonts/`、`./fonts/`、`/mnt/us/fonts/`（最多 3 層子目錄並快取結果；字體選擇頁可重新整理），支援「只看自裝／顯示全部字體」切換、清單即時預覽、缺字自動 fallback、以及一鍵「恢復預設字體」。
  - **5 語系介面**：支援 **繁體中文（`zh_TW`）**、**簡體中文（`zh_CN`）**、**English（`en`）**、**日本語（`ja`）**、**한국어（`ko`）**，預設跟隨 KOReader，也可在設定中獨立覆寫。
- **零待機負擔、單例快取**：
  - 啟動 KOReader、開書、翻頁時完全不載入資料表也不掛載 `LanguageSupport`；模組級單例快取確保切換書籍也不會重複讀取 `zhdict_tables.tsv`（約 `191 KB`）。

---

## 安裝方式

提供三種打包版本（教育部字典資料不納入 Git 歷史，由 Release 流程或本機腳本自動產生）：

- **`pocketdictionary.koplugin.zip`**：輕量外掛本體，會自動讀取 `koreader/data/dict/` 內的 StarDict 字典。
- **`pocketdictionary.koplugin-with-moedict.zip`**：含教育部最新版《重編國語辭典修訂本》。
- **`pocketdictionary.koplugin-with-all-moe-dicts.zip`**：依序內建《教育部重編國語辭典修訂本》、《國語辭典簡編本》、《國語小字典》與《教育部成語典》，每本均附官方使用說明。

1. 前往 [Releases](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest) 下載任一壓縮檔並解壓縮。
2. 將整個 `pocketdictionary.koplugin/` 資料夾複製到設備的 KOReader `plugins/` 目錄：
   - **Kindle**：`koreader/plugins/pocketdictionary.koplugin/`
   - **Kobo**：`.adds/koreader/plugins/pocketdictionary.koplugin/`
   - **Android**：`/sdcard/koreader/plugins/pocketdictionary.koplugin/`
3. 重新啟動 KOReader。

> **從舊版升級**：若原先已安裝 `zhdict.koplugin/`，請先移除或改名舊資料夾，再複製新的 `pocketdictionary.koplugin/`，避免兩個外掛同時載入。原有 `zhdict_*` 設定、歷史與收藏會保留。

### 新增其他字典

- **精選官方字典下載（免翻數百本清單）**：在 **「管理字典 → 下載字典」** 中直接讀取 KOReader 官方目錄，自動過濾出中／英／日／韓字典（支援分類切換與詞條數顯示），並透過 KOReader 網路管理器下載。
- **透過 KOReader Wi-Fi 線上下載**：也可回到書架或閱讀畫面，點上方工具列 **放大鏡（搜尋）→ 字典設定 → 下載字典**；下載完成後回隨身辭典 **「管理字典 → 更多 → 重新掃描字典」**。
- **透過 USB 手動放入**：將 StarDict 字典解壓縮（含 `.ifo` / `.idx` / `.dict.dz`），複製到設備的 `koreader/data/dict/`，再重新整理字典清單即可。

### 字典目錄與平台相容

- 字典根目錄沿用 KOReader 的設定優先順序：Reader 已載入的 `dictionary.data_dir` → `G_defaults` 的 `STARDICT_DATA_DIR` → 環境變數 `STARDICT_DATA_DIR` → `DataStorage` 預設的 `data/dict/`。
- 外掛也會自動掃描同根目錄的 `_ext` 路徑，以及外掛自己的 `pocketdictionary.koplugin/dicts/`。若 KOReader 設定了自訂根目錄，字典掃描、查詢、複製與移除萌典都會使用同一路徑。
- Android 會呼叫 KOReader 內附的 `libsdcv.so`，並以該裝置的 `nativeLibraryDir` 設定 `LD_LIBRARY_PATH`，確保 `libc++` 等原生相依程式庫可載入。
- 首頁、紀錄與搜尋列會依可用寬度重新計算輸入區；搜尋框太窄時會隱藏清除鈕，列表與搜尋框的內容寬度也會扣除實際邊框厚度，避免窄螢幕貼邊或裁切。

### 使用方式

- **開啟辭典**：從書架或閱讀器點擊頂部選單 → **🔍 搜尋 → 隨身辭典**；閱讀時反白任意字詞可點 **「隨身辭典」** 直接查詞；也可在手勢管理或 QuickMenu 綁定「隨身辭典」一秒開啟。
- **查詢字詞**：開啟即停在極簡搜尋首頁，不會預設叫出鍵盤；點一下搜尋框才顯示鍵盤（中／英文皆可），並可直接精準查詢，不需再跳出輸入對話框。搜尋框下方可快速切換字典；已有查詢詞時，切換後會立即重查。
- **搜尋列與捷徑**：頂部左側為搜尋框，右側在列表頁可切換「最近查過／我的收藏」，在結果頁則為「返回上一詞」與「收藏／已收藏」星號鈕。
- **首頁導覽**：底部固定為 **最近查過／我的收藏／使用說明** 三個「圖示＋文字」入口；管理字典、設定與離開動作集中在右上角 `…` 選單。
- **調整設定與說明**：點右上角 `…` → **設定**，可調整字級與 `±2` 微調、介面／釋義字體、介面語言、中文查詢輔助、顯示方式與使用說明。從管理字典進入使用說明時會顯示「返回」；從首頁／選單進入時顯示「關閉」。

---

## English Summary

**Pocket Dictionary** (`pocketdictionary.koplugin`) is a lightweight **standalone full-screen offline dictionary** plugin for KOReader. It removes all background reading/lookup hooks for zero idle overhead, and opens from **Search → Pocket Dictionary**, directly from the Reader highlight menu, or via a Dispatcher gesture / QuickMenu shortcut. It supports installed StarDict dictionaries, exact-first `sdcv` lookups with deduplicated targeted directory routing, OpenCC conversion, common Taiwan variants, optional erhua stripping, and English inflection stemming. It honors KOReader’s custom `STARDICT_DATA_DIR`, prepares Android native-library paths, and rejects symlink paths during dictionary scan/copy/delete. The responsive 5-language UI provides home shortcuts for history, favorites, and guide; dictionary management, settings, and exit are grouped in the top-right overflow menu. Internal `zhdict_*` files and settings remain unchanged so an upgrade preserves preferences, history, and favorites.

---

## 開發與測試

```sh
# 語法檢查與單元測試（僅需 LuaJIT）
for f in _meta.lua main.lua zhdict_l10n.lua zhdict_converter.lua zhdict_sdcv.lua zhdict_history.lua zhdict_fonts.lua zhdict_dictmgr.lua zhdict_ui.lua; do
  luajit -bl "$f" /dev/null
done
luajit spec/zhdict_converter_spec.lua
luajit spec/zhdict_plugin_spec.lua

# 從固定版本 OpenCC (ver.1.1.9) 重新建置離線轉換表（僅需 Python 3 與 git）
python3 tools/build_zhdict_tables.py

# 從教育部目前公開 XLSX 產生最新萌典修訂本
python3 tools/build_moe_official_stardict.py --dataset revised

# 產生教育部四本字典，並驗證 StarDict 索引與 dictzip
python3 tools/build_moe_official_stardict.py --dataset all
```

CI 對兩套 Lua 測試、九個 runtime 檔案的語法、ZIP 白名單內容與 SHA-256 都會驗證；`zhdict_plugin_spec.lua` 同時涵蓋 Android 原生路徑、以連字號開頭的詞條、自訂字典根目錄、停用狀態與 symlink 刪除防護的回歸案例。

完整架構、快取失效規則、打包方式與 AI 接手流程請見 [`DEVELOPMENT.md`](DEVELOPMENT.md)。

---

## 授權條款 / License

- 外掛程式碼採用 **GNU GPLv3** 授權，詳見 [`LICENSE`](LICENSE)。
- 內建離線轉換表 `zhdict_tables.tsv` 取自 [OpenCC](https://github.com/BYVoid/OpenCC)（`ver.1.1.9`，Apache License 2.0），詳見 [`DICTIONARY_CREDITS.md`](DICTIONARY_CREDITS.md) 與 [`licenses/OPENCC-APACHE-2.0.txt`](licenses/OPENCC-APACHE-2.0.txt)。
- 選配內附之教育部字典 StarDict 資料源自教育部公開 XLSX（CC BY-ND 3.0 TW），轉換時保留完整欄位、條目與官方使用說明，為獨立資料聚集物，詳見 [`DICTIONARY_CREDITS.md`](DICTIONARY_CREDITS.md)。
