<div align="center">

# pocketdictionary.koplugin — 隨身辭典

在 KOReader 裡連 Wi-Fi 直接下載、離線查教育部辭典與多語字典，支援繁簡互通與英文詞形還原，還能順手安裝給 Kobo、BOOX、HyRead 原生閱讀器使用。

[![Release](https://img.shields.io/github/v/release/aminztw/pocketdictionary.koplugin?label=Release&style=flat-square&color=2f363d)](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest)
[![Platforms](https://img.shields.io/badge/Platforms-Kindle%20%7C%20Kobo%20%7C%20Android-586069?style=flat-square)](#快速安裝)
[![License](https://img.shields.io/badge/License-GPL--3.0-586069?style=flat-square)](LICENSE)

[⬇️ 下載最新版](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest/download/pocketdictionary.koplugin.zip) · [🚀 快速安裝](#快速安裝) · [⭐ 核心特色](#核心特色) · [📱 原生閱讀器字典](#原生閱讀器) · [❓ 常見問題](#常見問題) · [🛠️ 開發說明](DEVELOPMENT.md) · [🌐 English](README.en.md)

</div>

---

| <img src="docs/images/kindle-pocket-dictionary.png" width="260" alt="Pocket Dictionary 實際首頁截圖" /> | <img src="docs/images/kindle-pocket-dictionary-result.png" width="260" alt="Pocket Dictionary 實際查詢結果截圖" /> |
| :---: | :---: |
| **搜尋首頁**<br />字型與版面依設備自動調整 | **查詢結果頁**<br />查詢「圖書館」釋義與交叉引用 |

<a id="核心特色"></a>
## ⭐ 核心特色

- **不用自己找字典檔**：外掛內建下載頁面，連 Wi-Fi 就能抓《重編國語辭典（萌典）》、《簡編本》、《成語典》、《小字典》四部教育部官方辭典和精選多語字典；下載前先檢查剩餘空間，即時顯示進度、點一下就能取消，裝完完全離線可用。
- **簡體書也能查繁體辭典**：查 `头发` 會帶出 `頭髮`，查 `发` 會補上 `發／髮`，常見台灣異體字與兒化音也會自動處理；英文則支援詞形還原（`running` → `run`、`went` → `go`）。
- **也能同步給原廠閱讀器**：除了 KOReader，還可以直接把教育部辭典裝進 **Kobo** 原生書櫃，或把字典匯出給 **BOOX、HyRead** 原生系統使用。
- **全螢幕好讀，不影響平常看書**：大字級、可調介面與釋義字型、支援歷史紀錄、收藏與交叉引用跳查。平常翻頁閱讀不會掛載額外常駐功能，速度跟原本一樣。

<a id="快速安裝"></a>
## 🚀 快速安裝

> [!TIP]
> 若使用繁中直排版 **[KOReader TW](https://github.com/aminztw/koreader-tw)**，本外掛**已內建並設於搜尋選單頂部**，不需要另外下載安裝。

### 1. 下載外掛

直接下載最新版：**[pocketdictionary.koplugin.zip](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest/download/pocketdictionary.koplugin.zip)**（約 200 KB，也可至 [Releases 頁面](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest) 查看版本紀錄）。解壓縮後會直接得到 `pocketdictionary.koplugin/` 資料夾。

### 2. 放進 KOReader

把整個 `pocketdictionary.koplugin/` 資料夾複製到對應位置：

- **Kindle**：`koreader/plugins/pocketdictionary.koplugin/`
- **Kobo**：`.adds/koreader/plugins/pocketdictionary.koplugin/`（看不到 `.adds` 的話，請先在電腦開啟「顯示隱藏檔案」）
- **Android**：`/sdcard/koreader/plugins/pocketdictionary.koplugin/`

> [!NOTE]
> **從舊版 `zhdict.koplugin` 升級**：請先移除或改名舊的 `zhdict.koplugin/`，避免兩份外掛一起載入；原本的設定、歷史與收藏都會保留。

### 3. 重啟並開啟

重新啟動 KOReader，從 **搜尋 → 隨身辭典** 開啟。閱讀時也可以反白字詞直接選 **隨身辭典**，或在手勢管理／QuickMenu 綁定快速開啟。

### 4. 在外掛裡下載字典

1. 連上 Wi-Fi，點首頁的 **下載官方中文辭典**（或進入 **管理字典 → 下載中文／下載多語**）。
2. 選想裝的字典，下載完成並驗證後就會自動加入清單，之後離線都能查。
3. 日後在 **下載中文** 頁面點 **檢查更新** 即可更新教育部辭典，不用重裝外掛。

<details>
<summary>習慣用 USB 手動放字典檔？</summary>

可至 [`dicts-latest` Release](https://github.com/aminztw/pocketdictionary.koplugin/releases/tag/dicts-latest) 下載教育部字典 ZIP，或準備任何包含 `.ifo`、`.idx`、`.dict.dz` 的 StarDict 字典資料夾，解壓後放進設備的 `koreader/data/dict/`，再回到外掛點 **管理字典 → 更多 → 重新掃描字典** 即可。
</details>

<a id="原生閱讀器"></a>
## 📱 把字典同步到原生閱讀器

- **Kobo（Nickel 原生書櫃）**：在 **管理字典 → 下載中文** 點任一部教育部辭典，選 **設為 Kobo 原生字典**，外掛會自動下載並安裝到 `.kobo/custom-dict/dicthtml-TW.zip`（如需改用 `dicthtml-zh.zip`／`dicthtml-zh-TW.zip` 或移除，可到 **更多 → Kobo 原生字典設定**）。離開 KOReader 回到 Kobo（或重開機）後，在書裡長按字詞即可查詢；原生介面會顯示為「客製化／TW」。
- **BOOX（文石）／HyRead Gaze（Android）**：在 **管理字典 → 已安裝** 點開字典詳情，選 **匯出到閱讀器原生字典**，預設對應 BOOX（`/storage/emulated/0/dicts`）或 HyRead（`/storage/emulated/0/Dict`）。也可在 **更多 → 閱讀器原生字典設定** 自訂路徑，或啟用 `.dict.dz` 解壓模式（HyRead 用）。

<a id="設定"></a>
## ⚙️ 設定與自訂

點右上角選單 → **設定**（分為「外觀與語言」與「中文查詞」兩頁），可以調整：

- 釋義字級（四檔預設＋`±2` 微調）與介面字級
- 介面字型與釋義字型（可一鍵恢復預設）
- 介面語言（繁體中文／簡體中文／English／日本語／한국어）
- 繁簡查詢方向、異體字、兒化音與釋義繁簡顯示

首頁底部的 **說明** 也有 5 種語言的操作教學。

<a id="常見問題"></a>
## ❓ 常見問題

<details>
<summary>裝好後找不到外掛？</summary>

請確認資料夾結構為 `plugins/pocketdictionary.koplugin/_meta.lua` 與 `main.lua`（沒有多包一層資料夾），然後重新啟動 KOReader。
</details>

<details>
<summary>已經放了字典，但清單是空的？</summary>

請確認字典資料夾裡有 `.ifo`、`.idx` 等 StarDict 檔案，再到 **管理字典 → 更多 → 重新掃描字典**。
</details>

<details>
<summary>可以只查其中一本字典嗎？</summary>

可以。在首頁的字典切換列或「管理字典 → 已安裝」就能單獨啟用／暫停每本字典。
</details>

<details>
<summary>改名或更新外掛後，以前的設定跟收藏會不見嗎？</summary>

不會。內部設定鍵名仍維持 `zhdict_*`，升級或從舊版搬過來都能直接沿用。
</details>

## 🧩 相關外掛與 KOReader TW

| 專案 | 做什麼用 |
| --- | --- |
| **[KOReader TW](https://github.com/aminztw/koreader-tw)** | 繁中直排版 KOReader（已內建下列全部四款外掛與台灣直排標點、安裝腳本） |
| [kaijuan.koplugin](https://github.com/aminztw/kaijuan.koplugin) | 連 Wi-Fi 搜尋、逛書架與下載合法中文電子書（寶島書庫、維基文庫、古騰堡中文書庫、公開數位圖書館與私人 OPDS） |
| [tcfontman.koplugin](https://github.com/aminztw/tcfontman.koplugin) | 連 Wi-Fi 下載並管理 15 款免費繁中、簡轉繁與注音字型 |
| [bopomofo.koplugin](https://github.com/aminztw/bopomofo.koplugin) | 離線繁體中文注音輸入法 |

## 🙏 致謝與授權

- 技術架構、測試、字典建置、SHA-256 驗證與打包流程請見 [`DEVELOPMENT.md`](DEVELOPMENT.md)。
- 外掛程式碼：**GNU GPLv3**（[`LICENSE`](LICENSE)）
- OpenCC 離線轉換資料：OpenCC 1.1.9（Apache License 2.0）
- 選配的教育部辭典資料：**CC BY-ND 3.0 TW**，完整來源與授權請見 [`DICTIONARY_CREDITS.md`](DICTIONARY_CREDITS.md)
