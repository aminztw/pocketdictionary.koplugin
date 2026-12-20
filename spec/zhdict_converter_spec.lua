-- Standalone test runner shim when invoked directly via `luajit spec/...`
local standalone = _G.describe == nil
local failures = 0
local total_tests = 0

local function hasValue(list, target)
    if type(list) ~= "table" then return false end
    for i = 1, #list do
        if list[i] == target then return true end
    end
    return false
end

if standalone then
    function _G.describe(name, fn)
        print("SUITE: " .. name)
        fn()
    end

    function _G.it(name, fn)
        total_tests = total_tests + 1
        local ok, err = pcall(fn)
        if ok then
            print("  ok - " .. name)
        else
            failures = failures + 1
            io.stderr:write("  FAIL - " .. name .. ": " .. tostring(err) .. "\n")
        end
    end

    _G.assert = setmetatable({
        is_true = function(v, msg) if v ~= true then error(msg or ("expected true, got " .. tostring(v)), 2) end end,
        is_false = function(v, msg) if v ~= false then error(msg or ("expected false, got " .. tostring(v)), 2) end end,
        is_nil = function(v, msg) if v ~= nil then error(msg or ("expected nil, got " .. tostring(v)), 2) end end,
        are = {
            equal = function(a, b, msg)
                if a ~= b then error(msg or ("expected " .. tostring(a) .. " == " .. tostring(b)), 2) end
            end,
        },
    }, {
        __call = function(_, cond, msg)
            if not cond then error(msg or "assertion failed", 2) end
            return cond
        end,
    })
end

local src = debug.getinfo(1, "S").source
local spec_dir = src:sub(1, 1) == "@" and src:sub(2):match("^(.*)[/\\][^/\\]+$") or "spec"
local root_dir = spec_dir:match("^(.*)[/\\][^/\\]+$") or "."
local Converter = dofile(root_dir .. "/zhdict_converter.lua")
local table_path = root_dir .. "/zhdict_tables.tsv"

describe("zhdict converter", function()
    it("lazy-loads conversion tables only on first qualifying Chinese lookup", function()
        local conv = Converter:new(table_path)
        assert.is_false(conv.loaded)
        assert.is_nil(conv:lookupCandidates("hello"))
        assert.is_nil(conv:lookupCandidates("食べる"))
        assert.is_nil(conv:lookupCandidates("読み込む"))
        assert.is_false(conv.loaded, "should stay unloaded for non-Chinese/kana words")

        local res = conv:lookupCandidates("图书馆")
        assert.is_true(conv.loaded)
        assert.is_true(hasValue(res, "圖書館"))
    end)

    it("performs S2T phrase disambiguation and protects identity exceptions", function()
        local conv = Converter:new(table_path)
        local r1 = conv:lookupCandidates("头发")
        assert.is_true(hasValue(r1, "頭髮"), "头发 should include 頭髮")

        local r2 = conv:lookupCandidates("以后")
        assert.is_true(hasValue(r2, "以後"), "以后 should include 以後")

        local r3 = conv:lookupCandidates("皇后")
        assert.is_false(hasValue(r3, "皇後"), "皇后 must not become 皇後")

        assert.is_true(hasValue(conv:lookupCandidates("干杯"), "乾杯"))
        assert.is_true(hasValue(conv:lookupCandidates("干部"), "幹部"))
        assert.is_true(hasValue(conv:lookupCandidates("面条"), "麵條"))
        assert.is_true(hasValue(conv:lookupCandidates("里面"), "裡面"))
        assert.is_true(hasValue(conv:lookupCandidates("图书馆"), "圖書館"))
    end)

    it("performs T2S lookup for Traditional and Taiwan words", function()
        local conv = Converter:new(table_path)
        assert.is_true(hasValue(conv:lookupCandidates("圖書館"), "图书馆"))
        assert.is_true(hasValue(conv:lookupCandidates("臺灣"), "台湾"))
        assert.is_true(hasValue(conv:lookupCandidates("台灣"), "台湾"))
        assert.is_true(hasValue(conv:lookupCandidates("軟體"), "软体"))
        assert.is_true(hasValue(conv:lookupCandidates("電腦"), "电脑"))
    end)

    it("returns single-character one-to-many alternatives without repeating input", function()
        local conv = Converter:new(table_path)

        local r_hou = conv:lookupCandidates("后")
        assert.is_true(hasValue(r_hou, "後"))
        assert.is_false(hasValue(r_hou, "后"))

        local r_fa = conv:lookupCandidates("发")
        assert.is_true(hasValue(r_fa, "發"))
        assert.is_true(hasValue(r_fa, "髮"))

        local r_gan = conv:lookupCandidates("干")
        assert.is_true(hasValue(r_gan, "幹"))
        assert.is_true(hasValue(r_gan, "乾"))

        local r_mian = conv:lookupCandidates("面")
        assert.is_true(hasValue(r_mian, "麵"))
    end)

    it("handles Taiwan and Traditional print variants symmetrically", function()
        local conv = Converter:new(table_path)
        assert.is_true(hasValue(conv:lookupCandidates("臺灣"), "台灣"))
        assert.is_true(hasValue(conv:lookupCandidates("台灣"), "臺灣"))
        assert.is_true(hasValue(conv:lookupCandidates("裏面"), "裡面"))
        assert.is_true(hasValue(conv:lookupCandidates("爲什麼"), "為什麼"))
        assert.is_true(hasValue(conv:lookupCandidates("着名"), "著名"))
        assert.is_true(hasValue(conv:lookupCandidates("綫索"), "線索"))
        assert.is_true(hasValue(conv:lookupCandidates("台"), "臺"))
        assert.is_true(hasValue(conv:lookupCandidates("臺"), "台"))
    end)

    it("strips trailing erhua while preserving cross-script candidates", function()
        local conv = Converter:new(table_path)
        local r1 = conv:lookupCandidates("一點兒")
        assert.is_true(hasValue(r1, "一點"))
        assert.is_true(hasValue(r1, "一点"))

        local r2 = conv:lookupCandidates("小孩儿")
        assert.is_true(hasValue(r2, "小孩"))
    end)

    it("respects option flags and candidate cap", function()
        local conv = Converter:new(table_path)
        assert.is_nil(conv:lookupCandidates("图书馆", { enabled = false }))

        local only_var = conv:lookupCandidates("臺灣", { s2t_t2s = false, variants = true, erhua = false })
        assert.is_true(hasValue(only_var, "台灣"))
        assert.is_false(hasValue(only_var, "台湾"))

        local only_s2t = conv:lookupCandidates("臺灣", { s2t_t2s = true, variants = false, erhua = false })
        assert.is_true(hasValue(only_s2t, "台湾"))
        assert.is_false(hasValue(only_s2t, "台灣"))

        local no_erhua = conv:lookupCandidates("小孩儿", { s2t_t2s = true, variants = true, erhua = false })
        assert.is_true(hasValue(no_erhua, "小孩兒"))
        assert.is_false(hasValue(no_erhua, "小孩"))

        local capped = conv:lookupCandidates("发", { max_candidates = 2 })
        assert(#capped <= 2)
    end)

    it("skips Japanese kana, non-Han text, empty strings, and overly long selections", function()
        local conv = Converter:new(table_path)
        assert.is_nil(conv:lookupCandidates("食べる"))
        assert.is_nil(conv:lookupCandidates("カタカナ"))
        assert.is_nil(conv:lookupCandidates("日本語のテスト"))
        assert.is_nil(conv:lookupCandidates("hello"))
        assert.is_nil(conv:lookupCandidates("12345"))
        assert.is_nil(conv:lookupCandidates(""))
        assert.is_nil(conv:lookupCandidates(string.rep("中", 33)))
    end)

    it("respects direction modes and builds ordered query word lists", function()
        local conv = Converter:new(table_path)

        local s2t_only = conv:lookupCandidates("圖書館", { direction = "s2t", variants = false, erhua = false })
        assert.is_nil(s2t_only, "s2t mode must not generate Simplified candidate for Traditional word")
        assert.is_true(hasValue(conv:lookupCandidates("图书馆", { direction = "s2t" }), "圖書館"))

        local t2s_only = conv:lookupCandidates("图书馆", { direction = "t2s", variants = false, erhua = false })
        assert.is_nil(t2s_only, "t2s mode must not generate Traditional candidate for Simplified word")
        assert.is_true(hasValue(conv:lookupCandidates("圖書館", { direction = "t2s" }), "图书馆"))

        local both_words = conv:buildQueryWords("  图书馆  ", { direction = "both" })
        assert.are.equal("图书馆", both_words[1])
        assert.is_true(hasValue(both_words, "圖書館"))

        local empty_words = conv:buildQueryWords("   ", { direction = "both" })
        assert.are.equal(0, #empty_words)
    end)

    it("stems common English inflections without loading Chinese tables", function()
        local conv = Converter:new(table_path)
        assert.is_false(conv.loaded)

        assert.is_true(hasValue(conv:buildQueryWords("apples"), "apple"))
        assert.is_true(hasValue(conv:buildQueryWords("boxes"), "box"))
        assert.is_true(hasValue(conv:buildQueryWords("studied"), "study"))
        assert.is_true(hasValue(conv:buildQueryWords("running"), "run"))
        assert.is_true(hasValue(conv:buildQueryWords("stopped"), "stop"))
        assert.is_true(hasValue(conv:buildQueryWords("making"), "make"))
        assert.is_true(hasValue(conv:buildQueryWords("went"), "go"))
        assert.is_true(hasValue(conv:buildQueryWords("children"), "child"))

        local hello_words = conv:buildQueryWords("hello")
        assert.are.equal(1, #hello_words)
        assert.are.equal("hello", hello_words[1])
        assert.is_false(conv.loaded, "English stemming must never load zhdict_tables.tsv")
    end)

    it("converts full text and HTML text nodes while preserving tags and link URIs", function()
        local conv = Converter:new(table_path)
        assert.are.equal("頭髮與圖書館", conv:convertText("头发与图书馆", "trad"))
        assert.are.equal("头发与图书馆", conv:convertText("頭髮與圖書館", "simp"))
        assert.are.equal("原文", conv:convertText("原文", "raw"))

        local html = '<p>收藏<a href="zhdict:%E5%9B%BE%E4%B9%A6">图书</a>的地方 &amp; 头发</p>'
        local trad_html = conv:convertHtmlText(html, "trad")
        assert(trad_html:find('href="zhdict:%E5%9B%BE%E4%B9%A6"', 1, true), "HTML attributes/URIs must be preserved")
        assert(trad_html:find('>圖書</a>的地方 &amp; 頭髮</p>', 1, true), "HTML text nodes must be converted")
    end)

    it("executes 1000 cached lookups in under 100 ms", function()
        local conv = Converter:new(table_path)
        conv:ensureLoaded()
        local t0 = os.clock()
        for i = 1, 250 do
            conv:lookupCandidates("图书馆")
            conv:lookupCandidates("臺灣")
            conv:lookupCandidates("皇后")
            conv:lookupCandidates("一點兒")
        end
        local elapsed_ms = (os.clock() - t0) * 1000
        print(string.format("    (1000 lookups in %.2f ms)", elapsed_ms))
        assert.is_true(elapsed_ms < 100, "1000 lookups exceeded 100 ms: " .. elapsed_ms)
    end)
end)

if standalone then
    print(string.format("Summary: %d/%d passed", total_tests - failures, total_tests))
    if failures > 0 then
        os.exit(1)
    end
end
