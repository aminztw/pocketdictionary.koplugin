local _ = require("gettext")

local translations = {
    zh_TW = {
        ["Chinese Dictionary"] = "中文辭典",
        ["Chinese dictionary support"] = "中文辭典",
        ["Standalone offline Chinese dictionary with Traditional/Simplified, variant-character, and erhua lookup."] =
            "獨立離線中文辭典介面，支援繁簡互通、台灣異體字與兒化音去尾查詢，平常閱讀零效能負擔。",
        ["Search"] = "查新詞",
        ["History"] = "歷史",
        ["Dictionaries"] = "選擇字典",
        ["Settings"] = "設定",
        ["Prev"] = "◀",
        ["Next"] = "▶",
        ["Fuzzy search"] = "模糊搜尋",
        ["Back to result"] = "回結果",
        ["Clear history"] = "清除歷史",
        ["Cancel"] = "取消",
        ["Close"] = "關閉",
        ["Lookup"] = "查詢",
        ["Input Chinese word..."] = "輸入要查詢的中文字詞…",
        ["Tap to search a Chinese word..."] = "點擊輸入要查詢的中文字詞…",
        ["Conversion direction"] = "轉換方向",
        ["Bidirectional (S↔T)"] = "繁簡雙向（S↔T）",
        ["Simplified → Traditional"] = "僅簡→繁（繁體字典）",
        ["Traditional → Simplified"] = "僅繁→簡（簡體字典）",
        ["Taiwan & variant characters"] = "台灣與異體字互通",
        ["Strip trailing erhua (兒/儿)"] = "兒化音去尾查詞",
        ["Font size"] = "釋義字級",
        ["Small"] = "小",
        ["Medium"] = "中",
        ["Large"] = "大",
        ["Extra large"] = "特大",
        ["Auto-open input on launch"] = "開啟時自動跳出輸入框",
        ["Enable all dictionaries"] = "全部啟用",
        ["Refresh dictionary list"] = "重新掃描字典",
        ["All dictionaries enabled"] = "全部字典（預設）",
        ["No exact match found"] = "精準查詢未找到結果",
        ["No fuzzy match found"] = "模糊搜尋亦未找到結果",
        ["Searched candidates"] = "已查詢候選詞",
        ["Try fuzzy search below for partial matches."] = "可點下方「模糊搜尋」嘗試相近詞彙。",
        ["No lookup history yet"] = "尚無查詢紀錄",
        ["Tap the search bar above to look up a Chinese word."] = "點擊上方搜尋列輸入中文字詞開始查詢。",
        ["StarDict dictionary path: koreader/data/dict/"] = "字典存放位置：koreader/data/dict/",
        ["No StarDict dictionaries found in data/dict."] = "找不到 StarDict 字典檔，請確認已放入 koreader/data/dict/。",
        ["All dictionaries are disabled."] = "目前已停用所有字典，請在設定中至少啟用一本。",
        ["Failed to run sdcv lookup."] = "執行 sdcv 查詞失敗。",
        ["ON"] = "開",
        ["OFF"] = "關",
        ["Dictionary list"] = "字典清單",
        ["Select entry"] = "選擇詞條",
    },
    zh_CN = {
        ["Chinese Dictionary"] = "中文词典",
        ["Chinese dictionary support"] = "中文词典",
        ["Standalone offline Chinese dictionary with Traditional/Simplified, variant-character, and erhua lookup."] =
            "独立离线中文词典界面，支持繁简互通、异体字与儿化音去尾查询，日常阅读零性能负担。",
        ["Search"] = "查新词",
        ["History"] = "历史",
        ["Dictionaries"] = "选择词典",
        ["Settings"] = "设置",
        ["Prev"] = "◀",
        ["Next"] = "▶",
        ["Fuzzy search"] = "模糊搜索",
        ["Back to result"] = "回结果",
        ["Clear history"] = "清除历史",
        ["Cancel"] = "取消",
        ["Close"] = "关闭",
        ["Lookup"] = "查询",
        ["Input Chinese word..."] = "输入要查询的中文字词…",
        ["Tap to search a Chinese word..."] = "点击输入要查询的中文字词…",
        ["Conversion direction"] = "转换方向",
        ["Bidirectional (S↔T)"] = "繁简双向（S↔T）",
        ["Simplified → Traditional"] = "仅简→繁（繁体词典）",
        ["Traditional → Simplified"] = "仅繁→简（简体词典）",
        ["Taiwan & variant characters"] = "台湾与异体字互通",
        ["Strip trailing erhua (兒/儿)"] = "儿化音去尾查词",
        ["Font size"] = "释义字号",
        ["Small"] = "小",
        ["Medium"] = "中",
        ["Large"] = "大",
        ["Extra large"] = "特大",
        ["Auto-open input on launch"] = "打开时自动弹出输入框",
        ["Enable all dictionaries"] = "全部启用",
        ["Refresh dictionary list"] = "重新扫描词典",
        ["All dictionaries enabled"] = "全部词典（默认）",
        ["No exact match found"] = "精确查询未找到结果",
        ["No fuzzy match found"] = "模糊搜索也未找到结果",
        ["Searched candidates"] = "已查询候选词",
        ["Try fuzzy search below for partial matches."] = "可点下方「模糊搜索」尝试相近词汇。",
        ["No lookup history yet"] = "暂无查询记录",
        ["Tap the search bar above to look up a Chinese word."] = "点击上方搜索栏输入中文字词开始查询。",
        ["StarDict dictionary path: koreader/data/dict/"] = "词典存放位置：koreader/data/dict/",
        ["No StarDict dictionaries found in data/dict."] = "未找到 StarDict 词典文件，请确认已放入 koreader/data/dict/。",
        ["All dictionaries are disabled."] = "当前已停用所有词典，请在设置中至少启用一本。",
        ["Failed to run sdcv lookup."] = "执行 sdcv 查词失败。",
        ["ON"] = "开",
        ["OFF"] = "关",
        ["Dictionary list"] = "词典列表",
        ["Select entry"] = "选择词条",
    },
}

local function getLocaleKey()
    local lang = G_reader_settings and G_reader_settings:readSetting("language")
    if not lang then return nil end
    if lang:find("^zh_TW") or lang:find("^zh_HK") or lang:find("^zh_Hant") then
        return "zh_TW"
    elseif lang:find("^zh_CN") or lang:find("^zh_SG") or lang:find("^zh_Hans") then
        return "zh_CN"
    end
end

return function(msgid)
    local locale = getLocaleKey()
    local translated = locale and translations[locale] and translations[locale][msgid]
    return translated or _(msgid)
end
