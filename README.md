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

前往 [Releases](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest)，選擇適合你的版本：

| 下載版本 | 適合誰 |
|---|---|
| **`pocketdictionary.koplugin.zip`** | 已有自己的 StarDict 字典，或想自行下載字典的人。 |
| **`pocketdictionary.koplugin-with-moedict.zip`** | 想立即使用教育部《重編國語辭典修訂本》。 |
| **`pocketdictionary.koplugin-with-all-moe-dicts.zip`** | 一次裝齊教育部重編本、簡編本、小字典與成語典。 |

> 不確定怎麼選？第一次使用建議下載 **with-moedict**；想要完整中文資料則選 **with-all-moe-dicts**。

## 三步安裝

1. 下載上方任一 ZIP 並解壓縮。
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
  <img src="docs/images/kindle-pocket-dictionary-en.png" width="520" alt="Pocket Dictionary English home screenshot">
  <br>
  <sub>Actual English interface home screen.</sub>
</p>

<p align="center">
  <img src="docs/images/kindle-pocket-dictionary-result.png" width="520" alt="Pocket Dictionary 實際查詢結果截圖">
  <br>
  <sub>實際查詢「圖書館」的結果頁截圖；釋義與欄位會依字典內容調整。</sub>
</p>

<p align="center">
  <img src="docs/images/kindle-pocket-dictionary-result-en.png" width="520" alt="Pocket Dictionary English lookup result screenshot">
  <br>
  <sub>Actual English interface lookup result for “library”.</sub>
</p>

### 新增其他字典

外掛支援 KOReader 使用的 StarDict 字典。最簡單的方式是在 **「管理字典 → 下載字典」** 選取官方字典；也可以把含 `.ifo`、`.idx`、`.dict.dz` 的字典資料夾放到：

- `koreader/data/dict/`
- Kobo、Kindle 的相對位置會依你的 KOReader 安裝位置而定

放好後，回到 **「管理字典 → 更多 → 重新掃描字典」** 即可。

### 調整閱讀體驗

點右上角 `…` → **設定**，可以調整：

- 釋義字級與介面字級
- 介面字體與釋義字體
- 介面語言
- 繁簡查詢方式
- 字典、歷史紀錄與收藏

使用上遇到問題，首頁底部的 **「使用說明」** 提供 5 種語言的完整操作教學。

## 適用裝置

適用原版 [KOReader](https://github.com/koreader/koreader) 與繁中縱書分支 [koreader-tategumi](https://github.com/aminztw/koreader-tategumi)，並已涵蓋 Kindle、Kobo 與 Android 的常見安裝位置。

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

Built-in dictionaries can be copied into KOReader's personal dictionary library and managed independently—enable only the dictionaries you need, disable the rest, or keep all of them available for different languages and subjects. It works without a network and adds no background hooks to normal reading or page-turning. Open it from **Search → Pocket Dictionary**, the Reader highlight menu, or a gesture.
