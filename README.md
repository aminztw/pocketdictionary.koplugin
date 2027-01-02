<div align="center">

# 隨身辭典（pocketdictionary.koplugin）

**遇見生字，不必放下閱讀器去滑手機。**

連上 Wi-Fi，把教育部官方辭典系列與多語 StarDict 裝進閱讀器；<br />
平常翻頁零常駐負擔，查字時全螢幕大字、繁簡互通，<br />
**還能直排讀萌典、同步進 Kobo／BOOX／HyRead 原生書櫃。**

[![Release](https://img.shields.io/github/v/release/aminztw/pocketdictionary.koplugin?label=Release&style=flat-square&color=2f363d)](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest)
[![Platforms](https://img.shields.io/badge/Platforms-Kindle%20%7C%20Kobo%20%7C%20Android-586069?style=flat-square)](#快速安裝)
[![License](https://img.shields.io/badge/License-AGPL--3.0-586069?style=flat-square)](LICENSE)

[⬇️ 下載最新版](https://github.com/aminztw/pocketdictionary.koplugin/releases/latest/download/pocketdictionary.koplugin.zip) · [🚀 快速安裝](#快速安裝) · [📱 原生閱讀器字典](#原生閱讀器) · [⚙️ 設定與自訂](#設定) · [❓ 常見問題](#常見問題) · [🛠️ 開發說明](DEVELOPMENT.md) · [🌐 English](README.en.md)

<br />

<img src="docs/images/hero.png" width="880" alt="隨身辭典實機畫面：搜尋首頁、全螢幕釋義頁與教育部辭典直排模式" />

</div>

---

讀書最掃興的時刻，是遇到一個生字或典故，卻得拿起手機解鎖、開瀏覽器、再被訊息分心。**隨身辭典**為電子紙重新設計了查字體驗——平常靜靜待在選單裡不拖慢翻頁，想查才打開，查完就回到書裡。

## 一、連上 Wi-Fi 就裝好：教育部辭典 × 多語書架

不用接電腦找字典檔。打開 **管理字典**，直接下載教育部國語辭典系列（《重編國語辭典修訂本（萌典）》、《簡編本》、《成語典》、《小字典》）、**《臺灣台語常用詞辭典》**、**《臺灣客語辭典》（六腔整合）**與多語 StarDict 字典。下載前自動檢查剩餘空間、點一下即可取消進度，日後也能一鍵檢查更新；裝完之後，飛航模式隨時都能查。

| <img src="docs/images/kindle-pocket-dictionary.png" width="240" alt="隨身辭典搜尋首頁實機截圖" /> | <img src="docs/images/kindle-pocket-dictionary-manage.png" width="240" alt="管理字典與教育部辭典下載頁實機截圖" /> |
| :---: | :---: |
| **搜尋首頁**<br />大字清爽、依螢幕自動調整排版 | **一鍵下載官方辭典**<br />裝完離線可用，支援空間檢查與更新 |

## 二、橫排清晰、直排對味：像翻一本真正的中文字典

在支援直排的 **[KOReader TW](https://github.com/aminztw/koreader-tw)** 上，教育部官方辭典提供結果頁一鍵切換「**直排／橫排**」：注音聲調乖乖落在韻母右側、一到二位數字自動縱中橫、由右至左自然翻頁，還能直接點選釋義裡的詞條連結跳查（在原版 KOReader 會自動隱藏，零額外負擔）。

| <img src="docs/images/kindle-pocket-dictionary-result.png" width="240" alt="隨身辭典橫排查詢結果實機截圖" /> | <img src="docs/images/kindle-pocket-dictionary-vertical.png" width="240" alt="教育部辭典直排模式實機截圖" /> |
| :---: | :---: |
| **全螢幕橫排釋義**<br />大字高對比、交叉引用點一下跳查 | **教育部辭典直排模式**<br />右側注音聲調、數字縱中橫、由右至左翻頁 |

## 三、繁簡異體與英文詞形，怎麼打都查得到

書裡出現簡體字、異體字、兒化音或英文變化形，不必自己先轉換。查 `图书馆` 自動帶出 **`圖書館`**、查 `发` 補上 `發／髮`，查英文也會自動還原 `running → run`、`went → go`，讓你順順查完繼續看書。

| <img src="docs/images/kindle-pocket-dictionary-s2t.png" width="240" alt="簡體字自動轉繁查詢圖書館實機截圖" /> |
| :---: |
| **繁簡自動互通**<br />輸入 `图书馆` 自動比對並標示 `图书馆 → 圖書館` |

## 四、裝一次，連原生書櫃一起用

除了在 KOReader 內查詢，隨身辭典也能把字典直接同步給閱讀器的原生系統：**Kobo** 原生書櫃一鍵安裝、**BOOX / HyRead** 一鍵匯出至系統字典目錄。離開 KOReader 後長按書頁字詞，一樣有熟悉的教育部辭典陪伴。

| <img src="docs/images/kindle-pocket-dictionary-native.png" width="240" alt="匯出到閱讀器原生字典詳情對話框實機截圖" /> |
| :---: |
| **匯出到原生系統**<br />詳情頁一鍵同步給 BOOX／HyRead 原生字典 |

---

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
4. 連上 Wi-Fi 點 **下載官方中文辭典**（或 **管理字典 → 中文辭典／多語辭典**）安裝字典；日後可在同頁面點 **檢查更新**。

> [!NOTE]
> **從舊版 `zhdict.koplugin` 升級**：請先移除或改名舊資料夾；原有設定、歷史與收藏都會保留。

<details>
<summary>習慣用 USB 手動放字典檔？</summary>

可從 [`dicts-latest`](https://github.com/aminztw/pocketdictionary.koplugin/releases/tag/dicts-latest) 下載教育部字典 ZIP，或將任何 StarDict 資料夾（`.ifo`、`.idx`、`.dict.dz`）解壓到 `koreader/data/dict/`，再點 **管理字典 → 更多 → 重新掃描字典**。
</details>

<a id="原生閱讀器"></a>
## 📱 同步到原生閱讀器

- **Kobo（Nickel）**：在 **管理字典 → 中文辭典** 點任一部教育部辭典 → **設為 Kobo 原生字典**，會自動安裝到 `.kobo/custom-dict/dicthtml-TW.zip`（原生介面顯示「客製化／TW」，可在 **更多 → Kobo 原生字典設定** 切換檔名或移除）。離開 KOReader 後長按字詞即可查。
  - **原生注音**：安裝支援注音的新字典包時，外掛會在需要時將 KOReader TW 內建的 `NotoSansCJKtc-Regular.otf` 複製到 Kobo 根目錄的 `fonts/`。請完整重開 Kobo 後查詞；若缺少字型，仍可看釋義，但注音可能無法顯示。此方式不需要韌體補丁，也不會改變書籍字型。
- **BOOX／HyRead（Android）**：在 **管理字典 → 已安裝** 點字典詳情 → **匯出到閱讀器原生字典**（預設 BOOX `/storage/emulated/0/dicts`、HyRead `/storage/emulated/0/Dict`）。自訂路徑與 HyRead 用的 `.dict.dz` 解壓位於 **更多 → 閱讀器原生字典設定**。

<a id="設定"></a>
## ⚙️ 設定與自訂

點右上角 `☰` → **設定** 可調整介面／釋義字級與字型、切換 5 種介面語言、自動彩墨／黑白主題，以及繁簡查詢方向、異體字、兒化音、顯示字體與教育部辭典直排／橫排切換（KOReader TW）；首頁底部也附 5 語操作 **說明**。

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
<summary>為什麼「同步到原生閱讀器」不包含 Kindle？</summary>

BOOX／HyRead 原生系統直接支援 StarDict，Kobo 則使用開放的 DictHTML 格式（可由開源工具 `dictgen` 預先編譯）；而 Kindle 原生書櫃只接受 Amazon 專有的 MOBI 字典格式，官方編譯工具 `kindlegen` 已停止維護且為閉源授權，暫不適合直接納入公開自動化流程。在 Kindle 的 **KOReader 內**仍可完整離線使用全部教育部與多語字典。
</details>

<details>
<summary>查台語或客語辭典時出現方塊字（□）或音標偏移怎麼辦？</summary>

這不是字典檔損壞。台語與客語辭典收錄許多 CJK 擴展 A／B 區罕見字（例如 `𥍉`、`㘝`）與臺羅組合音標，一般預設字型可能缺字。隨身辭典在橫排與直排模式都會**自動掛載已安裝的 Ext-B 補字字型**（支援 `TW-Sung-Ext-B`、`TW-Kai-Ext-B`、`Plangothic` 等，可透過 **[繁中字型管理 `tcfontman.koplugin`](https://github.com/aminztw/tcfontman.koplugin)** 一鍵安裝全字庫 Ext-B 補字包）。另請注意 Kobo 原生書櫃使用系統內建字型，罕見字建議於 KOReader 內查閱。
</details>

<details>
<summary>改名或更新後設定會不見嗎？</summary>

不會。內部設定鍵名維持 `zhdict_*`，升級都能直接沿用。
</details>

## 🧭 KOReader TW 繁中閱讀外掛家族

| 專案 | 特色 |
| --- | --- |
| **[KOReader TW](https://github.com/aminztw/koreader-tw)** | 繁中直排、彩機優化、預載以下四支外掛 |
| **[開卷文獻庫](https://github.com/aminztw/kaijuan.koplugin)** | 連 Wi-Fi 逛台灣公開書庫與自家 OPDS，一鍵排成離線電子書 |
| **隨身辭典**（本外掛） | 教育部官方辭典、台客語辭典、直排萌典、繁簡互通與原生書櫃同步 |
| **[繁中字型管理](https://github.com/aminztw/tcfontman.koplugin)** | 免費開源正文、簡轉繁、全字庫 Ext-B 與注音字型一鍵安裝 |
| **[離線注音鍵盤](https://github.com/aminztw/bopomofo.koplugin)** | 17 萬筆詞庫大千注音、低閃爍局部更新與即時繁簡切換 |

## 🙏 致謝與授權

- 架構、測試、字典建置與打包流程見 [`DEVELOPMENT.md`](DEVELOPMENT.md)。
- 外掛採 **GNU AGPLv3**（[`LICENSE`](LICENSE)）；轉換資料採 OpenCC 1.1.9（Apache 2.0）；教育部辭典採 **CC BY-ND 3.0 TW**，詳見 [`DICTIONARY_CREDITS.md`](DICTIONARY_CREDITS.md)。
