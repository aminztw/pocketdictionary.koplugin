<div align="center">

# pocketdictionary.koplugin — 隨身辭典

連 Wi-Fi 直接下載並離線查詢教育部辭典與多語字典，也能同步給 Kobo、BOOX、HyRead 原生閱讀器。

[![Release](https://img.shields.io/github/v/release/aminztw/pocketdictionary.koplugin?label=Release&style=flat-square&color=2f363d)](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest)
[![Platforms](https://img.shields.io/badge/Platforms-Kindle%20%7C%20Kobo%20%7C%20Android-586069?style=flat-square)](#快速安裝)
[![License](https://img.shields.io/badge/License-GPL--3.0-586069?style=flat-square)](LICENSE)

[⬇️ 下載最新版](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest/download/pocketdictionary.koplugin.zip) · [🚀 快速安裝](#快速安裝) · [⭐ 核心特色](#核心特色) · [📱 原生閱讀器字典](#原生閱讀器) · [❓ 常見問題](#常見問題) · [🛠️ 開發說明](DEVELOPMENT.md) · [🌐 English](README.en.md)

</div>

---

| <img src="docs/images/kindle-pocket-dictionary.png" width="240" alt="Pocket Dictionary 實際首頁截圖" /> | <img src="docs/images/kindle-pocket-dictionary-result.png" width="240" alt="Pocket Dictionary 實際查詢結果截圖" /> |
| :---: | :---: |
| **搜尋首頁**<br />字型與版面依設備自動調整 | **查詢結果頁**<br />查詢「圖書館」釋義與交叉引用 |
| <img src="docs/images/kindle-pocket-dictionary-vertical.png" width="240" alt="教育部辭典直排模式實機截圖" /> | <img src="docs/images/kindle-pocket-dictionary-manage.png" width="240" alt="管理字典與中文辭典下載頁實機截圖" /> |
| **教育部辭典直排模式**<br />注音聲調靠右、由右至左翻頁 | **一鍵下載官方辭典**<br />連 Wi-Fi 裝好離線查，可同步原生系統 |

<a id="核心特色"></a>
## ⭐ 核心特色

- **外掛內直接下載字典**：連 Wi-Fi 即可抓《重編（萌典）》、《簡編本》、《成語典》、《小字典》四部教育部辭典與多語字典，含空間檢查與點一下取消進度，裝完離線可用。
- **繁簡互通與英文詞形還原**：查 `头发` 找到 `頭髮`、查 `发` 補上 `發／髮`，也支援異體字、兒化音與 `running → run`、`went → go`。
- **教育部辭典直排顯示（KOReader TW）**：於支援直排的 KOReader TW 上，四部教育部辭典提供結果頁一鍵切換直排／橫排與設定切換，含韻母右側注音聲調、數字縱中橫、由右至左分頁與詞條連結跳查（原版 KOReader 自動隱藏、零額外負擔）。
- **同步給原生閱讀器**：一鍵裝進 **Kobo** 原生書櫃，或匯出給 **BOOX、HyRead** 原生系統使用。
- **全螢幕好讀、零常駐負擔**：大字級、可調字型、歷史／收藏與交叉引用跳查；平常翻頁閱讀不掛載額外功能。

<a id="快速安裝"></a>
## 🚀 快速安裝

> [!TIP]
> **[KOReader TW](https://github.com/aminztw/koreader-tw)** 已內建並置於搜尋選單頂部，免另外安裝。

1. 下載 **[pocketdictionary.koplugin.zip](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest/download/pocketdictionary.koplugin.zip)**（約 200 KB）並解壓縮。
2. 將 `pocketdictionary.koplugin/` 複製到對應位置：

   | 裝置 | 路徑 |
   | --- | --- |
   | **Kindle** | `koreader/plugins/pocketdictionary.koplugin/` |
   | **Kobo** | `.adds/koreader/plugins/pocketdictionary.koplugin/`（須顯示隱藏檔案） |
   | **Android** | `/sdcard/koreader/plugins/pocketdictionary.koplugin/` |

3. 重新啟動 KOReader，從 **搜尋 → 隨身辭典**、閱讀反白選單或綁定手勢開啟。
4. 連上 Wi-Fi 點 **下載官方中文辭典**（或 **管理字典 → 下載中文／下載多語**）安裝字典；日後可在同頁面點 **檢查更新**。

> [!NOTE]
> **從舊版 `zhdict.koplugin` 升級**：請先移除或改名舊資料夾；原有設定、歷史與收藏都會保留。

<details>
<summary>習慣用 USB 手動放字典檔？</summary>

可從 [`dicts-latest`](https://github.com/aminztw/pocketdictionary.koplugin/releases/tag/dicts-latest) 下載教育部字典 ZIP，或將任何 StarDict 資料夾（`.ifo`、`.idx`、`.dict.dz`）解壓到 `koreader/data/dict/`，再點 **管理字典 → 更多 → 重新掃描字典**。
</details>

<a id="原生閱讀器"></a>
## 📱 同步到原生閱讀器

- **Kobo（Nickel）**：在 **管理字典 → 下載中文** 點任一部教育部辭典 → **設為 Kobo 原生字典**，會自動安裝到 `.kobo/custom-dict/dicthtml-TW.zip`（原生介面顯示「客製化／TW」，可在 **更多 → Kobo 原生字典設定** 切換檔名或移除）。離開 KOReader 後長按字詞即可查。
- **BOOX／HyRead（Android）**：在 **管理字典 → 已安裝** 點詳情 → **匯出到閱讀器原生字典**（預設 BOOX `/storage/emulated/0/dicts`、HyRead `/storage/emulated/0/Dict`）。自訂路徑與 HyRead 用的 `.dict.dz` 解壓位於 **更多 → 閱讀器原生字典設定**。

<a id="設定"></a>
## ⚙️ 設定與自訂

點右上角 **設定** 可調整介面／釋義字級與字型、切換 5 種介面語言，以及繁簡查詢方向、異體字、兒化音、顯示字體與教育部辭典直排／橫排切換（KOReader TW）；首頁底部也附 5 語操作 **說明**。

<a id="常見問題"></a>
## ❓ 常見問題

<details>
<summary>裝好後找不到外掛？</summary>

請確認 `plugins/pocketdictionary.koplugin/_meta.lua` 與 `main.lua` 在第一層（沒多包資料夾），再重啟 KOReader。
</details>

<details>
<summary>放了字典但清單是空的？</summary>

確認資料夾內有 `.ifo`、`.idx` 等 StarDict 檔案，再到 **管理字典 → 更多 → 重新掃描字典**。
</details>

<details>
<summary>可以只查其中一本字典嗎？</summary>

可以。在首頁字典切換列或 **管理字典 → 已安裝** 就能個別啟停。
</details>

<details>
<summary>改名或更新後設定會不見嗎？</summary>

不會。內部設定鍵名維持 `zhdict_*`，升級都能直接沿用。
</details>

## 🙏 致謝與授權

- 架構、測試、字典建置與打包流程見 [`DEVELOPMENT.md`](DEVELOPMENT.md)。
- 外掛採 **GNU GPLv3**（[`LICENSE`](LICENSE)）；轉換資料採 OpenCC 1.1.9（Apache 2.0）；教育部辭典採 **CC BY-ND 3.0 TW**，詳見 [`DICTIONARY_CREDITS.md`](DICTIONARY_CREDITS.md)。
