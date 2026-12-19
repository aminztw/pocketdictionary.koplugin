-- Standalone plugin integration tests with lightweight KOReader stubs.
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

-- Simple fake JSON decoder using Lua patterns sufficient for sdcv test fixtures.
local function fakeJsonDecode(str)
    if type(str) ~= "string" then
        error("expected string")
    end
    local items = {}
    local pos = 1
    while true do
        local s, e = str:find("%b{}", pos)
        if not s then break end
        local obj = str:sub(s, e)
        local function extract(key)
            local _, val_start = obj:find('"' .. key .. '"%s*:%s*"')
            if not val_start then return nil end
            local buf = {}
            local i = val_start + 1
            while i <= #obj do
                local ch = obj:sub(i, i)
                if ch == "\\" and i < #obj then
                    local nxt = obj:sub(i + 1, i + 1)
                    if nxt == "n" then buf[#buf + 1] = "\n"
                    elseif nxt == "r" then buf[#buf + 1] = "\r"
                    elseif nxt == "t" then buf[#buf + 1] = "\t"
                    else buf[#buf + 1] = nxt end
                    i = i + 2
                elseif ch == '"' then
                    return table.concat(buf)
                else
                    buf[#buf + 1] = ch
                    i = i + 1
                end
            end
            return nil
        end
        items[#items + 1] = {
            dict = extract("dict"),
            word = extract("word"),
            definition = extract("definition"),
        }
        pos = e + 1
    end
    return items
end

-- Track KOReader stub interactions.
local registered_actions = {}
local registered_menus = {}
local shown_widgets = {}
local closed_widgets = {}
local next_tick_callbacks = {}
local dirty_count = 0
local scroll_free_count = 0
local language_support_called = false

local fake_store = { language = "zh_TW" }

_G.G_reader_settings = {
    readSetting = function(_, k) return fake_store[k] end,
    saveSetting = function(_, k, v) fake_store[k] = v end,
    nilOrTrue = function(_, k) return fake_store[k] == nil or fake_store[k] == true end,
}

package.preload["gettext"] = function()
    return function(s) return s end
end

package.preload["languagesupport"] = function()
    return {
        registerPlugin = function()
            language_support_called = true
            return true
        end,
    }
end

package.preload["dispatcher"] = function()
    return {
        registerAction = function(_, name, spec)
            registered_actions[name] = spec
        end,
    }
end

package.preload["ui/uimanager"] = function()
    return {
        show = function(_, w)
            shown_widgets[#shown_widgets + 1] = w
            if w and w.onShow then
                w:onShow()
            end
        end,
        close = function(_, w)
            closed_widgets[#closed_widgets + 1] = w
            if w and w.onCloseWidget then
                w:onCloseWidget()
            end
        end,
        setDirty = function()
            dirty_count = dirty_count + 1
        end,
        nextTick = function(_, fn)
            next_tick_callbacks[#next_tick_callbacks + 1] = fn
        end,
    }
end

package.preload["device"] = function()
    return {
        screen = {
            getWidth = function() return 1072 end,
            getHeight = function() return 1448 end,
            scaleBySize = function(_, n) return n end,
        },
        hasKeys = function() return true end,
        isAndroid = function() return false end,
        input = {
            group = {
                Back = "Back",
                PgFwd = "PgFwd",
                PgBack = "PgBack",
            },
        },
    }
end

package.preload["ffi/blitbuffer"] = function()
    return { COLOR_WHITE = 0xFFFFFFFF }
end

package.preload["ui/font"] = function()
    return {
        getFace = function(_, name, size) return { name = name, size = size } end,
    }
end

package.preload["ui/geometry/geom"] = function()
    local Geom = {}
    Geom.__index = Geom
    function Geom:new(o)
        return setmetatable(o or { x = 0, y = 0, w = 0, h = 0 }, self)
    end
    return Geom
end

local function makeWidgetClass()
    local Cls = {}
    Cls.__index = Cls
    function Cls:extend(props)
        local sub = props or {}
        sub.__index = sub
        setmetatable(sub, { __index = self })
        return sub
    end
    function Cls:new(o)
        local instance = setmetatable(o or {}, self)
        if instance.init then
            instance:init()
        end
        return instance
    end
    function Cls:getSize()
        return { w = self.width or 1072, h = self.height or 50 }
    end
    return Cls
end

package.preload["ui/widget/container/widgetcontainer"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/container/inputcontainer"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/container/framecontainer"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/container/centercontainer"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/verticalgroup"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/titlebar"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/buttontable"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/buttondialog"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/inputdialog"] = function()
    local InputDialog = makeWidgetClass()
    function InputDialog:getInputText() return self.input or "" end
    function InputDialog:onShowKeyboard() end
    return InputDialog
end
package.preload["ui/widget/textboxwidget"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/scrolltextwidget"] = function()
    local STW = makeWidgetClass()
    function STW:free()
        scroll_free_count = scroll_free_count + 1
    end
    return STW
end
package.preload["ui/widget/scrollhtmlwidget"] = function()
    local SHW = makeWidgetClass()
    function SHW:free()
        scroll_free_count = scroll_free_count + 1
    end
    return SHW
end

local src = debug.getinfo(1, "S").source
local spec_dir = src:sub(1, 1) == "@" and src:sub(2):match("^(.*)[/\\][^/\\]+$") or "spec"
local root_dir = spec_dir:match("^(.*)[/\\][^/\\]+$") or "."

local Converter = dofile(root_dir .. "/zhdict_converter.lua")
local SdcvBackend = dofile(root_dir .. "/zhdict_sdcv.lua")
local History = dofile(root_dir .. "/zhdict_history.lua")
local ZhDictWindow = dofile(root_dir .. "/zhdict_ui.lua")
local l10n_fn = dofile(root_dir .. "/zhdict_l10n.lua")

describe("zhdict sdcv backend", function()
    it("parses concatenated and newline-separated JSON arrays safely with brackets inside strings", function()
        local raw = '[{"dict":"MoeDict","word":"圖書館","definition":"收藏[書籍]的地方][備註"}]'
            .. "\n"
            .. '[{"dict":"CEDICT","word":"图书馆","definition":"library"}]'
        local entries = SdcvBackend.parseJsonOutput(raw, fakeJsonDecode)
        assert.are.equal(2, #entries)
        assert.are.equal("MoeDict", entries[1].dict)
        assert.are.equal("圖書館", entries[1].word)
        assert.are.equal("收藏[書籍]的地方][備註", entries[1].definition)
        assert.are.equal("CEDICT", entries[2].dict)
        assert.are.equal("图书馆", entries[2].word)
    end)

    it("lists dictionaries and caches results unless force_refresh is true", function()
        local calls = 0
        local backend = SdcvBackend:new{
            sdcv_bin = "sdcv",
            data_dirs = { "/fake/dict" },
            runner = function(cmd)
                calls = calls + 1
                assert(cmd:find("--list-dicts", 1, true))
                return "Dictionary's name    Word count\n萌典國語辭典    162000\nCC-CEDICT    120000\n萌典國語辭典    162000\n"
            end,
        }
        local list1 = backend:listDictionaries()
        assert.are.equal(2, #list1)
        assert.are.equal("萌典國語辭典", list1[1])
        assert.are.equal("CC-CEDICT", list1[2])
        assert.are.equal(1, calls)

        backend:listDictionaries()
        assert.are.equal(1, calls, "should return cached list")

        backend:listDictionaries(true)
        assert.are.equal(2, calls, "force_refresh should re-run sdcv")
    end)

    it("uses --exact-search by default, caps fuzzy words, filters dicts, deduplicates, and sorts by candidate priority", function()
        local seen_cmds = {}
        local backend = SdcvBackend:new{
            sdcv_bin = "sdcv",
            data_dirs = { "/fake/dict" },
            json_decode = fakeJsonDecode,
            runner = function(cmd)
                seen_cmds[#seen_cmds + 1] = cmd
                return '[{"dict":"D1","word":"圖書館","definition":"def_t"}]'
                    .. '[{"dict":"D1","word":"图书馆","definition":"def_s"}]'
                    .. '[{"dict":"D1","word":"图书馆","definition":"def_s"}]'
            end,
        }

        local res, err = backend:lookupWords({ "图书馆", "圖書館" }, {
            exact = true,
            enabled_dicts = { "D1" },
        })
        assert.is_nil(err)
        assert(seen_cmds[1]:find("--exact-search", 1, true), "exact search flag must be present")
        assert(seen_cmds[1]:find("-u 'D1'", 1, true), "dict filter must be passed")
        assert.are.equal(2, #res, "duplicate entry should be removed")
        assert.are.equal("图书馆", res[1].word, "original query should sort before converted candidate")
        assert.are.equal("圖書館", res[2].word)

        local fuzzy_res = backend:lookupWords({ "w1", "w2", "w3", "w4" }, {
            exact = false,
            max_fuzzy_words = 2,
        })
        assert.is_true(type(fuzzy_res) == "table")
        assert.is_false(seen_cmds[2]:find("--exact-search", 1, true) ~= nil, "fuzzy search must omit --exact-search")
        assert(seen_cmds[2]:find("'w1'", 1, true) and seen_cmds[2]:find("'w2'", 1, true))
        assert.is_nil(seen_cmds[2]:find("'w3'", 1, true), "fuzzy search must cap candidate words")
    end)

    it("formats HTML and plain-text entries cleanly", function()
        local html = SdcvBackend.formatEntryHtml({
            dict = "萌典",
            word = "圖書館",
            definition = "收藏圖書的地方\n供閱覽",
        }, "图书馆", 1, 2)
        assert(html:find("<h2>圖書館</h2>", 1, true))
        assert(html:find("图书馆 &#8594; 圖書館", 1, true))
        assert(html:find("萌典", 1, true))
        assert(html:find("(1 / 2)", 1, true))
        assert(html:find("<br/>", 1, true))

        local plain = SdcvBackend.formatEntryPlainText({
            dict = "萌典",
            word = "圖書館",
            definition = "<p>第一行<br/>第二行</p>",
        }, "图书馆", 1, 2)
        assert(plain:find("图书馆 -> 圖書館", 1, true))
        assert(plain:find("第一行\n第二行", 1, true))
    end)
end)

describe("zhdict history", function()
    it("deduplicates, moves to front, caps size, removes, clears, and persists", function()
        fake_store.zhdict_history = nil
        local hist = History:new(3)
        assert.are.equal(0, #hist:list())

        assert.is_false(hist:add("   "))
        assert.is_true(hist:add("圖書館"))
        assert.is_true(hist:add("電腦"))
        assert.is_true(hist:add("軟體"))
        assert.is_true(hist:add("硬體"))

        local list = hist:list()
        assert.are.equal(3, #list)
        assert.are.equal("硬體", list[1])
        assert.are.equal("軟體", list[2])
        assert.are.equal("電腦", list[3])

        hist:add("  電腦  ")
        list = hist:list()
        assert.are.equal("電腦", list[1])
        assert.are.equal("硬體", list[2])
        assert.are.equal("軟體", list[3])

        assert.is_true(hist:remove("硬體"))
        assert.are.equal(2, #hist:list())

        hist:clear()
        assert.are.equal(0, #hist:list())
        assert.are.equal(0, #fake_store.zhdict_history)
    end)
end)

describe("zhdict standalone plugin", function()
    it("loads _meta.lua and zhdict_l10n.lua with locale resolution", function()
        fake_store.language = "zh_TW"
        local meta = dofile(root_dir .. "/_meta.lua")
        assert.are.equal("中文辭典", meta.fullname)
        assert(type(meta.description) == "string" and #meta.description > 0)

        fake_store.language = "zh_CN"
        local l10n = dofile(root_dir .. "/zhdict_l10n.lua")
        assert.are.equal("中文词典", l10n("Chinese Dictionary"))

        fake_store.language = "en"
        assert.are.equal("Chinese Dictionary", l10n("Chinese Dictionary"))
        fake_store.language = "zh_TW"
    end)

    it("registers menu and Dispatcher action without LanguageSupport, shares singleton converter, and opens window", function()
        language_support_called = false
        registered_actions = {}
        registered_menus = {}
        shown_widgets = {}

        local ZhDict = dofile(root_dir .. "/main.lua")
        local p1 = ZhDict:new{
            ui = {
                menu = {
                    registerToMainMenu = function(_, mod)
                        registered_menus[#registered_menus + 1] = mod
                    end,
                },
            },
        }
        local p2 = ZhDict:new{}

        assert.is_false(language_support_called, "must not register with LanguageSupport")
        assert.is_false(p1.is_doc_only, "must load in FileManager and Reader")
        assert.is_true(registered_actions.zhdict_open ~= nil, "must register Dispatcher action")
        assert.are.equal("ZhDictOpen", registered_actions.zhdict_open.event)
        assert.are.equal(1, #registered_menus)

        local menu_items = {}
        p1:addToMainMenu(menu_items)
        assert.is_true(menu_items.zhdict_standalone ~= nil)
        assert.are.equal("tools", menu_items.zhdict_standalone.sorting_hint)

        local conv1 = p1:getConverter()
        local conv2 = p2:getConverter()
        assert.are.equal(conv1, conv2, "converter must be shared singleton across plugin instances")
        assert.is_false(conv1.loaded, "conversion table must remain lazy on init")

        assert.is_true(p1:onZhDictOpen())
        assert.are.equal(1, #shown_widgets)
        assert.are.equal("history", shown_widgets[1].view_mode)
    end)

    it("supports history -> exact lookup -> result navigation -> fuzzy fallback -> free on close", function()
        fake_store.zhdict_history = nil
        scroll_free_count = 0
        local calls = {}

        local conv = Converter:new(root_dir .. "/zhdict_tables.tsv")
        local hist = History:new(20)
        local backend = SdcvBackend:new{
            sdcv_bin = "sdcv",
            data_dirs = { "/fake/dict" },
            json_decode = fakeJsonDecode,
            runner = function(cmd)
                calls[#calls + 1] = cmd
                if cmd:find("--exact-search", 1, true) and cmd:find("圖書館", 1, true) then
                    return '[{"dict":"萌典","word":"圖書館","definition":"收藏書籍之地"}]'
                        .. '[{"dict":"康熙","word":"圖書館","definition":"另一釋義"}]'
                end
                if not cmd:find("--exact-search", 1, true) then
                    return '[{"dict":"萌典","word":"圖書","definition":"模糊命中"}]'
                end
                return "[]"
            end,
        }

        local opts = {
            direction = "both",
            variants = true,
            erhua = true,
            disabled_dicts = {},
            font_size = "medium",
            auto_input = false,
        }

        local win = ZhDictWindow:new{
            converter = conv,
            backend = backend,
            history = hist,
            get_options = function() return opts end,
            toggle_option = function(k) opts[k] = not opts[k] end,
            set_option = function(k, v) opts[k] = v end,
            l10n = l10n_fn,
        }

        assert.are.equal("history", win.view_mode)
        assert.is_true(win:performLookup("图书馆", true))
        assert.are.equal("result", win.view_mode)
        assert.are.equal(2, #win.results)
        assert.are.equal(1, win.result_index)
        assert.are.equal("图书馆", hist:list()[1])
        assert.is_true(win.scroll_widget ~= nil)

        win:onNextResult()
        assert.are.equal(2, win.result_index)
        assert.is_true(scroll_free_count >= 1, "rebuildUI must free previous scroll widget")

        win:onPrevResult()
        assert.are.equal(1, win.result_index)

        -- Exact miss followed by fuzzy fallback
        assert.is_true(win:performLookup("不存在詞", true))
        assert.are.equal(0, #win.results)
        assert.is_true(win.last_exact)

        assert.is_true(win:performLookup("不存在詞", false))
        assert.is_false(win.last_exact)
        assert.are.equal(1, #win.results)
        assert.are.equal("圖書", win.results[1].word)

        local frees_before_close = scroll_free_count
        win:onCloseWidget()
        assert.is_true(scroll_free_count > frees_before_close, "onCloseWidget must free scroll widget")
    end)
end)

if standalone then
    print(string.format("Summary: %d/%d passed", total_tests - failures, total_tests))
    if failures > 0 then
        os.exit(1)
    end
end
