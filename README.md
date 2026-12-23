# Pocket Dictionary — KOReader 隨身辭典

繁體中文 | [English](README.en.md)

在 KOReader 裡，多一本真正屬於自己的辭典。

**Pocket Dictionary** 是可離線使用的全螢幕辭典外掛。找中文、英文、日文或你喜歡的其他語言，都不必離開閱讀器；沒有網路也能查，支援繁簡候選、詞形還原、歷史紀錄與收藏。

## 為什麼值得安裝

- **閱讀不中斷**：在書架、閱讀畫面或反白字詞時直接開啟，不必切換手機或連網搜尋。
- **真正離線**：字典安裝在設備裡，旅途中、飛航模式或沒有 Wi-Fi 都能查。
- **看得見的清楚**：全螢幕、大字級與可調字體，適合 Kindle、Kobo 等電子紙閱讀器。
- **中文繁簡一次搞定**：查 `头发` 可找到 `頭髮`，查 `发` 也會補上 `發／髮` 等候選；常見異體字與兒化音也會自動協助。
- **英文也好查**：`running` 可找到 `run`，`went` 可找到 `go`。
- **越查越順手**：最近查過、我的收藏、字典切換與釋義交叉引用都集中在同一個畫面。
- **不拖慢日常閱讀**：平常不掛載閱讀背景功能，翻頁與看書維持 KOReader 原本的速度。

## 下載

前往 [Releases](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest) 下載單一輕量安裝檔：

- **`pocketdictionary.koplugin.zip`**（約 200 KB）：包含完整外掛功能與 OpenCC 離線繁簡／異體字轉換資料。

### 取得教育部官方中文辭典

安裝外掛後，不需另外下載大型壓縮檔：

1. 開啟外掛後，直接點擊首頁的 **「下載官方中文辭典」**（或進入 **管理字典 → 下載中文**）。
2. 在連接 Wi-Fi 的狀態下，依需求一鍵下載教育部《重編國語辭典修訂本（萌典）》、《國語辭典簡編本》、《教育部成語典》或《國語小字典》；下載過程會顯示 3 階段進度與即時下載百分比（點擊畫面可隨時取消），並自動進行 SHA-256 檔案驗證與安裝。
3. 下載完成後即可**完全離線使用**，日後隨時可點擊 **「檢查更新」** 取得新版字典，不必重新安裝外掛。

> 如需透過 USB 手動離線複製字典，也可以前往 [`dicts-latest` Release](https://github.com/aminztw/pocketdictionary.koplugin/releases/tag/dicts-latest) 下載各字典 ZIP 檔，解壓縮後將字典資料夾複製到設備的 `koreader/data/dict/` 目錄。

## 三步安裝

1. 下載上方 `pocketdictionary.koplugin.zip` 並解壓縮。
2. 將整個 `pocketdictionary.koplugin/` 資料夾複製到 KOReader 的 `plugins/`：
   - **Kindle**：`koreader/plugins/pocketdictionary.koplugin/`
   - **Kobo**：`.adds/koreader/plugins/pocketdictionary.koplugin/`
   - **Android**：`/sdcard/koreader/plugins/pocketdictionary.koplugin/`
3. 重新啟動 KOReader。

完成後，從 **🔍 搜尋 → 隨身辭典** 開啟。

### 從舊版 `zhdict.koplugin` 升級

先移除或改名舊的 `zhdict.koplugin/`，再安裝 `pocketdictionary.koplugin/`，避免兩份外掛一起載入。原有的偏好、歷史與收藏會保留。

## 開始使用

### 直接查字

1. 開啟 **🔍 搜尋 → 隨身辭典**。
2. 點搜尋框並輸入字詞。
3. 透過結果中的「參見／也作／似／反」連結繼續查，或按星號加入收藏。

閱讀時也可以反白字詞，直接選擇 **「隨身辭典」**；常用者還可以在 KOReader 手勢管理或 QuickMenu 綁定開啟。

<p align="center">
  <img src="docs/images/kindle-pocket-dictionary.png" width="520" alt="Pocket Dictionary 實際首頁截圖">
  <br>
  <sub>實際搜尋首頁截圖；字體、間距與按鈕版面會依設備與設定調整。</sub>
</p>

<p align="center">
  <img src="docs/images/kindle-pocket-dictionary-result.png" width="520" alt="Pocket Dictionary 實際查詢結果截圖">
  <br>
  <sub>實際查詢「圖書館」的結果頁截圖；釋義與欄位會依字典內容調整。</sub>
</p>

### 新增其他字典

外掛支援 KOReader 使用的 StarDict 字典。最簡單的方式是在全螢幕卡片式的 **「管理字典」** 切換上方分頁：

- **已安裝**：一眼檢視並單鍵啟用／暫停各本字典，多本字典自動分頁顯示。
- **下載中文**：可直接線上下載教育部官方四部辭典，含即時下載進度、SHA-256 驗證與 **「檢查更新」**。
- **下載多語**：精選自 KOReader 官方目錄，支援語言分類篩選、即時下載進度與自動解壓安裝。

也可以透過 USB 手動將 [`dicts-latest` Release](https://github.com/aminztw/pocketdictionary.koplugin/releases/tag/dicts-latest) 的獨立字典包，或任何含 `.ifo`、`.idx`、`.dict.dz` 的 StarDict 字典資料夾放到：

- `koreader/data/dict/`
- Kobo、Kindle 的相對位置會依你的 KOReader 安裝位置而定

放好後，回到 **「管理字典 → 更多 → 重新掃描字典」** 即可。

### 同步到閱讀器原生系統（Kobo／BOOX／HyRead）

除了在 KOReader 內使用，外掛也支援將字典安裝到部分閱讀器的原生系統：

- **BOOX（文石）／HyRead Gaze（Android）**：在 **「管理字典 → 已安裝」** 點任一字典進入詳情，選擇 **「匯出到閱讀器原生字典」**，外掛會依裝置自動對應 BOOX（`/storage/emulated/0/dicts`）或 HyRead（`/storage/emulated/0/Dict`），亦可至 **「更多 → 閱讀器原生字典設定」** 自訂路徑或啟用 `.dict.dz` 解壓相容模式（HyRead 用）。
- **Kobo（Nickel 原生系統）**：在 **「管理字典 → 下載中文」** 點任一部教育部辭典，可選擇 **「設為 Kobo 原生字典」**，自動下載 Kobo 專用 `dicthtml` 格式、驗證 SHA-256 並寫入 `.kobo/custom-dict/dicthtml-TW.zip`（可在 **「更多 → Kobo 原生字典設定」** 切換為 `dicthtml-zh.zip`／`dicthtml-zh-TW.zip` 或移除）；離開 KOReader 回到 Kobo 或重新開機後，直接開書長按字詞即可使用（Kobo 原生選單會顯示為「客製化／TW」，不會顯示原辭典書名）。

### 調整閱讀體驗

點右上角選單 → **設定**，全螢幕分為 **「外觀與語言」** 與 **「中文查詞」** 兩個分頁，可以調整：

- 釋義字級（預設四檔＋±2 微調）與介面字級
- 介面字體與釋義字體（並提供一鍵恢復預設字體）
- 介面語言（繁體中文／簡體中文／English／日本語／한국어）
- 繁簡查詢方向、異體字、兒化音與釋義顯示繁簡
- 字典、歷史紀錄與收藏

使用上遇到問題，首頁底部的 **「說明」** 提供 5 種語言的分頁式操作教學。

## 適用裝置

適用原版 [KOReader](https://github.com/koreader/koreader) 與繁中直排版 [KOReader-TW](https://github.com/aminztw/koreader-tw)（已內建本外掛），並已涵蓋 Kindle、Kobo 與 Android 的常見安裝位置。

> 需要繁體中文離線注音輸入？可搭配 [bopomofo.koplugin](https://github.com/aminztw/bopomofo.koplugin)。

## 常見問題

### 裝好後找不到外掛？

請確認解壓縮後的路徑中有 `plugins/pocketdictionary.koplugin/_meta.lua` 與 `main.lua`，然後重新啟動 KOReader。

### 已有字典，但清單是空的？

確認字典資料夾含 `.ifo`、`.idx` 等 StarDict 檔案，並執行 **「管理字典 → 更多 → 重新掃描字典」**。

### 可以只查教育部字典嗎？

可以。在「選字典」標籤或管理頁選擇想使用的字典；也可保留多本字典，查詞時一次顯示結果。

### 舊設定會不見嗎？

不會。外掛對外名稱已改為 Pocket Dictionary，但內部設定仍保留 `zhdict_*`，讓升級後的偏好、歷史與收藏可繼續使用。

## 開發與授權

技術架構、測試、字典建置、打包與相容性限制請見 [`DEVELOPMENT.md`](DEVELOPMENT.md)。

- 外掛程式碼採 **GNU GPLv3**，詳見 [`LICENSE`](LICENSE)。
- OpenCC 離線轉換資料取自 OpenCC 1.1.9，採 Apache License 2.0。
- 選配的教育部字典內容採 **CC BY-ND 3.0 TW**。

資料來源與完整授權請見 [`DICTIONARY_CREDITS.md`](DICTIONARY_CREDITS.md)。

## English Summary

**Pocket Dictionary** is a focused, offline-first dictionary plugin for KOReader that keeps definitions one tap away while you read.

Built for distraction-free reading on Kindle, Kobo, Android, and other KOReader devices, it gives you a full-screen dictionary with fast exact-first search, multiple StarDict dictionaries, recent searches, favorites, cross-reference navigation, adjustable fonts, and a clean, multilingual interface.

On-demand official MOE Chinese dictionaries and curated KOReader multilingual dictionaries can be downloaded directly inside **Manage dictionaries** with live download progress, tap-to-cancel, SHA-256 verification (for MOE packages), and automatic rescanning—then used completely offline. It adds no background hooks to normal reading or page-turning. Open it from **Search → Pocket Dictionary**, the Reader highlight menu, or a gesture.
