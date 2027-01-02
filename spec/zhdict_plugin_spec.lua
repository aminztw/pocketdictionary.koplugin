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
local emblem_free_count = 0
local keyboard_shown_count = 0
local keyboard_closed_count = 0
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
            scaleBySize = function(_, n)
                if type(n) ~= "number" then
                    error("scaleBySize expects number, got " .. type(n))
                end
                return n
            end,
        },
        hasKeys = function() return true end,
        hasDPad = function() return true end,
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
    return {
        COLOR_WHITE = 0xFFFFFFFF,
        COLOR_GRAY = 0x888888FF,
        COLOR_DARK_GRAY = 0x444444FF,
        COLOR_BLACK = 0x000000FF,
    }
end

package.preload["ui/font"] = function()
    return {
        getFace = function(_, name, size) return { name = name, size = size } end,
    }
end

package.preload["ui/geometry"] = function()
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
package.preload["ui/widget/textwidget"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/container/bottomcontainer"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/overlapgroup"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/verticalgroup"] = function()
    local VerticalGroup = makeWidgetClass()
    VerticalGroup._size = nil
    VerticalGroup._offsets = {}
    function VerticalGroup:getSize()
        if not self._size then
            self._size = { w = 0, h = 0 }
            self._offsets = {}
            for i, widget in ipairs(self) do
                local w_size = widget:getSize()
                self._offsets[i] = { x = w_size.w, y = self._size.h }
                self._size.h = self._size.h + w_size.h
                if w_size.w > self._size.w then
                    self._size.w = w_size.w
                end
            end
        end
        return self._size
    end
    function VerticalGroup:paintTo(bb, x, y)
        self:getSize()
        for i, widget in ipairs(self) do
            local off_y = self._offsets[i].y
            if widget.paintTo then
                widget:paintTo(bb, x, y + off_y)
            end
        end
    end
    function VerticalGroup:resetLayout()
        self._size = nil
        self._offsets = {}
    end
    return VerticalGroup
end
package.preload["ui/widget/verticalspan"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/horizontalgroup"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/horizontalspan"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/button"] = function()
    local Button = makeWidgetClass()
    function Button:init()
        -- Mirror real KOReader Button:init(): opaque white internal FrameContainer
        -- unless explicitly cleared via makeButtonTransparent().
        self.frame = {
            background = self.background or 255,
            radius = self.radius,
        }
        self[1] = self.frame
    end
    return Button
end
package.preload["ui/widget/iconwidget"] = function()
    local IconWidget = makeWidgetClass()
    function IconWidget:free()
        emblem_free_count = emblem_free_count + 1
    end
    return IconWidget
end
package.preload["ui/widget/imagewidget"] = function()
    local ImageWidget = makeWidgetClass()
    function ImageWidget:free()
        emblem_free_count = emblem_free_count + 1
    end
    return ImageWidget
end
package.preload["ui/renderimage"] = function()
    return {
        renderSVGImageFile = function(_, path, w, h)
            return { path = path, w = w, h = h }
        end,
    }
end
package.preload["ui/widget/linewidget"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/titlebar"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/buttontable"] = function()
    local ButtonTable = makeWidgetClass()
    function ButtonTable:getButtonById() return nil end
    return ButtonTable
end
package.preload["ui/widget/buttondialog"] = function()
    return makeWidgetClass()
end
package.preload["ui/widget/confirmbox"] = function()
    local ConfirmBox = makeWidgetClass()
    ConfirmBox._kind = "confirmbox"
    return ConfirmBox
end
package.preload["ui/widget/infomessage"] = function()
    local InfoMessage = makeWidgetClass()
    InfoMessage._kind = "infomessage"
    return InfoMessage
end
package.preload["ui/widget/textviewer"] = function()
    local TextViewer = makeWidgetClass()
    TextViewer._kind = "textviewer"
    return TextViewer
end
package.preload["ui/widget/inputdialog"] = function()
    local InputDialog = makeWidgetClass()
    function InputDialog:getInputText() return self.input or "" end
    function InputDialog:onShowKeyboard() end
    return InputDialog
end
package.preload["ui/widget/inputtext"] = function()
    local InputText = makeWidgetClass()
    function InputText:getText() return self.text or "" end
    function InputText:setText(t) self.text = t or "" end
    function InputText:focus() self.focused = true end
    function InputText:unfocus() self.focused = false end
    function InputText:onShowKeyboard() keyboard_shown_count = keyboard_shown_count + 1 end
    function InputText:onCloseKeyboard() keyboard_closed_count = keyboard_closed_count + 1 end
    return InputText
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
local DictMgr = dofile(root_dir .. "/zhdict_dictmgr.lua")
local Fonts = dofile(root_dir .. "/zhdict_fonts.lua")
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
                return "Dictionary's name    Word count\n\\u840C\\u5178\\u570B\\u8A9E\\u8FAD\\u5178    162000\nCC-CEDICT    120000\n萌典國語辭典    162000\n"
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

        local tmp = ".zhdict_sdcv_ifo_test"
        os.execute("rm -rf '" .. tmp .. "'")
        os.execute("mkdir -p '" .. tmp .. "/moedict'")
        local ifo = assert(io.open(tmp .. "/moedict/moedict.ifo", "wb"))
        ifo:write("StarDict's dict ifo file\nbookname=教育部重編國語辭典修訂本（萌典）\n")
        ifo:close()
        local fake_lfs = {
            attributes = function(path, field)
                if field == "mode" and (path == tmp or path == tmp .. "/moedict") then
                    return "directory"
                elseif field == "mode" then
                    return "file"
                end
            end,
            dir = function(path)
                local items = path == tmp and { "moedict" } or { "moedict.ifo" }
                local idx = 0
                return function()
                    idx = idx + 1
                    return items[idx]
                end
            end,
        }
        local ifo_backend = SdcvBackend:new{
            sdcv_bin = "sdcv",
            data_dirs = { tmp },
            lfs = fake_lfs,
            runner = function()
                return "Dictionary's name Word count\n\\u6559\\u80B2\\u90E8\\u91CD\\u7DE8\\u570B\\u8A9E\\u8FAD\\u5178\\u4FEE\\u8A02\\u672C\\uFF08\\u840C\\u5178\\uFF09 1\n"
            end,
        }
        local ifo_list = ifo_backend:listDictionaries()
        assert.are.equal("教育部重編國語辭典修訂本（萌典）", ifo_list[1])
        assert.are.equal(tmp .. "/moedict", ifo_backend.dict_dirs[ifo_list[1]][1])
        os.execute("rm -rf '" .. tmp .. "'")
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
        local cached_res = backend:lookupWords({ "图书馆", "圖書館" }, {
            exact = true,
            enabled_dicts = { "D1" },
        })
        assert.are.equal(res, cached_res, "identical lookup should return cached result table")
        assert.are.equal(1, #seen_cmds, "identical lookup should not invoke sdcv again")

        local fuzzy_res = backend:lookupWords({ "w1", "w2", "w3", "w4" }, {
            exact = false,
            max_fuzzy_words = 2,
        })
        assert.is_true(type(fuzzy_res) == "table")
        assert.is_false(seen_cmds[2]:find("--exact-search", 1, true) ~= nil, "fuzzy search must omit --exact-search")
        assert(seen_cmds[2]:find("'w1'", 1, true) and seen_cmds[2]:find("'w2'", 1, true))
        assert.is_nil(seen_cmds[2]:find("'w3'", 1, true), "fuzzy search must cap candidate words")

        backend:lookupWords({ "-leading-option" }, { exact = true })
        local option_cmd = seen_cmds[#seen_cmds]
        assert(option_cmd:find("-- '-leading-option'", 1, true),
            "option-like words must follow sdcv's -- terminator: " .. option_cmd)

        backend:listDictionaries(true)
        backend:lookupWords({ "图书馆", "圖書館" }, {
            exact = true,
            enabled_dicts = { "D1" },
        })
        assert.is_true(#seen_cmds > 4, "dictionary refresh must invalidate lookup cache")
    end)

    it("honors configured dictionary roots and prepares Android native-library lookups", function()
        local prev_defaults = _G.G_defaults
        local prev_lfs_loaded = package.loaded["libs/libkoreader-lfs"]
        local prev_lfs_preload = package.preload["libs/libkoreader-lfs"]
        local prev_device_loaded = package.loaded["device"]
        local prev_device_preload = package.preload["device"]
        local prev_android_loaded = package.loaded["android"]
        local prev_android_preload = package.preload["android"]

        _G.G_defaults = {
            readSetting = function(_, key)
                if key == "STARDICT_DATA_DIR" then
                    return "/custom/dicts"
                end
            end,
        }
        local fake_lfs = {
            attributes = function(path, field)
                if field == "mode" and (path == "/custom/dicts" or path == "/custom/dicts_ext"
                    or path == "/reader/dicts" or path == "/reader/dicts_ext") then
                    return "directory"
                end
                return nil
            end,
            symlinkattributes = function(path, field)
                local qp = shQuote(path)
                if field == "mode" and os.execute("test -L " .. qp .. " 2>/dev/null") == 0 then
                    return "link"
                end
                return fake_lfs.attributes(path, field)
            end,
            currentdir = function() return "/" end,
        }
        package.loaded["libs/libkoreader-lfs"] = nil
        package.preload["libs/libkoreader-lfs"] = function() return fake_lfs end

        local configured = SdcvBackend:new{ sdcv_bin = "sdcv", plugin_dir = "/missing/plugin" }
        local configured_dirs = configured:getDataDirs()
        assert.is_true(hasValue(configured_dirs, "/custom/dicts"))
        assert.is_true(hasValue(configured_dirs, "/custom/dicts_ext"))
        assert.is_false(hasValue(configured_dirs, "./data/dict"),
            "configured roots must not fall back to the default relative directory")

        local reader_configured = SdcvBackend:new{
            sdcv_bin = "sdcv",
            plugin_dir = "/missing/plugin",
            dictionary_dir = "/reader/dicts",
        }
        local reader_dirs = reader_configured:getDataDirs()
        assert.is_true(hasValue(reader_dirs, "/reader/dicts"))
        assert.is_false(hasValue(reader_dirs, "/custom/dicts"),
            "Reader dictionary root must take priority over G_defaults")

        local android_device = { isAndroid = function() return true end }
        package.loaded["device"] = android_device
        package.preload["device"] = function() return android_device end
        package.loaded["android"] = { nativeLibraryDir = "/data/app/lib/arm64" }
        package.preload["android"] = nil
        assert.are.equal("LD_LIBRARY_PATH='/data/app/lib/arm64' sdcv --list-dicts",
            SdcvBackend.prepareCommand("sdcv --list-dicts"))

        _G.G_defaults = prev_defaults
        package.loaded["libs/libkoreader-lfs"] = prev_lfs_loaded
        package.preload["libs/libkoreader-lfs"] = prev_lfs_preload
        package.loaded["device"] = prev_device_loaded
        package.preload["device"] = prev_device_preload
        package.loaded["android"] = prev_android_loaded
        package.preload["android"] = prev_android_preload
    end)

    it("uses KOReader ReaderDictionary.startSdcv for Android lookups", function()
        local prev_device_loaded = package.loaded["device"]
        local prev_device_preload = package.preload["device"]
        local prev_lfs_loaded = package.loaded["libs/libkoreader-lfs"]
        local prev_lfs_preload = package.preload["libs/libkoreader-lfs"]
        local android_device = { isAndroid = function() return true end }
        package.loaded["device"] = android_device
        package.preload["device"] = function() return android_device end

        local fake_lfs = {
            attributes = function(path, field)
                if field == "mode" and path == "/fake/plugin/dicts" then
                    return "directory"
                end
                return nil
            end,
            dir = function(path)
                assert.are.equal("/fake/plugin/dicts", path)
                local iter = function(_state)
                    return nil
                end
                return iter, nil
            end,
        }
        package.loaded["libs/libkoreader-lfs"] = fake_lfs
        package.preload["libs/libkoreader-lfs"] = function() return fake_lfs end

        local listed_backend = SdcvBackend:new{
            plugin_dir = "/fake/plugin",
            data_dirs = {},
            reader_dictionary = {
                enabled_dict_names = { "萌典", "教育部成語典" },
            },
        }
        local listed = listed_backend:listDictionaries(true)
        assert.are.equal(2, #listed)
        assert.are.equal("萌典", listed[1])
        assert.are.equal("教育部成語典", listed[2])

        local calls = {}
        local reader_dictionary = {
            data_dir = "/original/dict",
            startSdcv = function(_, word, dict_names, fuzzy)
                calls[#calls + 1] = {
                    word = word,
                    dict_names = dict_names,
                    fuzzy = fuzzy,
                    data_dir = _.data_dir,
                }
                return {
                    { dict = "萌典", word = "圖書館", definition = "收藏圖書的地方" },
                    { dict = "萌典", word = "圖書館", definition = "收藏圖書的地方" },
                }
            end,
        }
        local backend = SdcvBackend:new{
            data_dirs = {},
            reader_dictionary = reader_dictionary,
        }
        backend.dict_dirs = {
            ["萌典"] = { "/plugin/dicts/moedict" },
        }
        backend.cached_dicts = { "萌典" }
        local results, err = backend:lookupWords({ "图书馆" }, {
            exact = true,
            enabled_dicts = { "萌典" },
        })
        assert.is_nil(err)
        assert.are.equal(1, #results)
        assert.are.equal("萌典", results[1].dict)
        assert.are.equal("图书馆", calls[1].word)
        assert.is_false(calls[1].fuzzy)
        assert.are.equal("萌典", calls[1].dict_names[1])
        assert.are.equal("/plugin/dicts/moedict", calls[1].data_dir)
        assert.are.equal("/original/dict", reader_dictionary.data_dir)

        local cached_results, cached_err = backend:lookupWords({ "图书馆" }, {
            exact = true,
            enabled_dicts = { "萌典" },
        })
        assert.is_nil(cached_err)
        assert.are.equal(1, #cached_results)
        assert.are.equal(1, #calls, "Android lookup results must remain cached")

        reader_dictionary.startSdcv = function()
            return {
                { dict = "", word = "字", definition = "No dictionaries installed." },
            }
        end
        backend:clearLookupCache()
        local _, no_dict_err = backend:lookupWords({ "字" }, { exact = true })
        assert.are.equal("no_dict_dirs", no_dict_err)

        reader_dictionary.startSdcv = function()
            return {
                { dict = "Not available", word = "字", definition = "No results.", no_result = true },
            }
        end
        backend:clearLookupCache()
        local no_results, no_result_err = backend:lookupWords({ "字" }, { exact = true })
        assert.are.equal(0, #no_results)
        assert.are.equal("no_results", no_result_err)

        -- Multi-candidate fallback on startSdcv-only bridge must query every candidate word.
        local fallback_calls = {}
        reader_dictionary.startSdcv = function(self_dict, word, dict_names, fuzzy)
            fallback_calls[#fallback_calls + 1] = word
            if word == "图书馆" then
                return {
                    { dict = "Not available", word = word, definition = "No results.", no_result = true },
                }
            end
            return {
                { dict = "萌典", word = "圖書館", definition = "收藏圖書的地方" },
            }
        end
        backend:clearLookupCache()
        local multi_fb_results, multi_fb_err = backend:lookupWords({ "图书馆", "圖書館" }, {
            exact = true,
            enabled_dicts = { "萌典" },
        })
        assert.is_nil(multi_fb_err)
        assert.are.equal(2, #fallback_calls)
        assert.are.equal("图书馆", fallback_calls[1])
        assert.are.equal("圖書館", fallback_calls[2])
        assert.are.equal(1, #multi_fb_results)
        assert.are.equal("圖書館", multi_fb_results[1].word)

        -- Preferred Android rawSdcv path receives all candidate words in a single call.
        local raw_calls = {}
        local raw_reader = {
            data_dir = "/original/dict",
            rawSdcv = function(self_dict, words, dict_names, fuzzy, msg)
                raw_calls[#raw_calls + 1] = {
                    words = words,
                    dict_names = dict_names,
                    fuzzy = fuzzy,
                    msg = msg,
                    data_dir = self_dict.data_dir,
                }
                return false, {
                    {},
                    {
                        { dict = "萌典", word = "圖書館", definition = "收藏圖書的地方" },
                        { dict = "萌典", word = "圖書館", definition = "收藏圖書的地方" },
                    },
                }
            end,
        }
        local raw_backend = SdcvBackend:new{
            data_dirs = {},
            reader_dictionary = raw_reader,
        }
        raw_backend.dict_dirs = {
            ["萌典"] = { "/plugin/dicts/moedict" },
        }
        raw_backend.cached_dicts = { "萌典" }
        local raw_results, raw_err = raw_backend:lookupWords({ "图书馆", "圖書館" }, {
            exact = true,
            enabled_dicts = { "萌典" },
        })
        assert.is_nil(raw_err)
        assert.are.equal(1, #raw_calls)
        assert.are.equal(2, #raw_calls[1].words)
        assert.are.equal("图书馆", raw_calls[1].words[1])
        assert.are.equal("圖書館", raw_calls[1].words[2])
        assert.is_false(raw_calls[1].fuzzy)
        assert.is_false(raw_calls[1].msg)
        assert.are.equal("/plugin/dicts/moedict", raw_calls[1].data_dir)
        assert.are.equal("/original/dict", raw_reader.data_dir)
        assert.are.equal(1, #raw_results)
        assert.are.equal("圖書館", raw_results[1].word)

        raw_reader.rawSdcv = function()
            return false, nil
        end
        raw_backend:clearLookupCache()
        local raw_no_dict, raw_no_dict_err = raw_backend:lookupWords({ "图书馆", "圖書館" }, { exact = true })
        assert.are.equal(0, #raw_no_dict)
        assert.are.equal("no_dict_dirs", raw_no_dict_err)

        raw_reader.rawSdcv = function()
            return false, { {}, {} }
        end
        raw_backend:clearLookupCache()
        local raw_empty, raw_empty_err = raw_backend:lookupWords({ "图书馆", "圖書館" }, { exact = true })
        assert.are.equal(0, #raw_empty)
        assert.are.equal("no_results", raw_empty_err)

        package.loaded["device"] = prev_device_loaded
        package.preload["device"] = prev_device_preload
        package.loaded["libs/libkoreader-lfs"] = prev_lfs_loaded
        package.preload["libs/libkoreader-lfs"] = prev_lfs_preload
    end)

    it("deduplicates directory aliases/inodes and routes lookups only to owning directories", function()
        local fake_lfs = {
            currentdir = function() return "/mnt/us/koreader/" end,
            attributes = function(path, field)
                if field == "mode" then
                    return "directory"
                elseif field == "dev" then
                    return 42
                elseif field == "ino" then
                    if path == "/mnt/us/koreader/data/dict" or path == "./data/dict" or path == "/symlink/dict" then
                        return 1001
                    elseif path == "/mnt/us/koreader/data/dict_ext" then
                        return 1002
                    end
                    return 1003
                end
                return nil
            end,
        }
        local deduped = SdcvBackend.dedupeDirs({
            "/mnt/us/koreader/data/dict/",
            "./data/dict",
            "/symlink/dict",
            "/mnt/us/koreader//data/dict_ext/",
            "/other/dicts",
        }, { lfs = fake_lfs })
        assert.are.equal(3, #deduped)
        assert.are.equal("/mnt/us/koreader/data/dict", deduped[1])
        assert.are.equal("/mnt/us/koreader/data/dict_ext", deduped[2])
        assert.are.equal("/other/dicts", deduped[3])

        local seen_cmds = {}
        local backend = SdcvBackend:new{
            sdcv_bin = "sdcv",
            data_dirs = { "/dir/main", "/dir/empty", "/dir/plugin" },
            json_decode = fakeJsonDecode,
            runner = function(cmd)
                seen_cmds[#seen_cmds + 1] = cmd
                if cmd:find("--list-dicts", 1, true) then
                    if cmd:find("'/dir/main'", 1, true) then
                        return "Dictionary's name    Word count\nCEDICT    120000\n"
                    elseif cmd:find("'/dir/plugin'", 1, true) then
                        return "Dictionary's name    Word count\nMoedict    161194\n"
                    end
                    return "Dictionary's name    Word count\n"
                end
                return '[{"dict":"Moedict","word":"字","definition":"def"}]'
            end,
        }

        local listed = backend:listDictionaries()
        assert.are.equal(2, #listed)

        seen_cmds = {}
        local res1, err1 = backend:lookupWords({ "字" }, { enabled_dicts = { "Moedict" } })
        assert.is_nil(err1)
        assert.are.equal(1, #res1)
        assert.are.equal(1, #seen_cmds, "single selected dict should invoke sdcv only once")
        assert(seen_cmds[1]:find("--data-dir '/dir/plugin'", 1, true))
        assert(seen_cmds[1]:find("-u 'Moedict'", 1, true))

        seen_cmds = {}
        local _, err2 = backend:lookupWords({ "字" }, {})
        assert.is_nil(err2)
        assert.are.equal(2, #seen_cmds, "all-dict lookup should skip empty directories")
        assert(seen_cmds[1]:find("--data-dir '/dir/main'", 1, true))
        assert(seen_cmds[2]:find("--data-dir '/dir/plugin'", 1, true))

        seen_cmds = {}
        local _, err3 = backend:lookupWords({ "字" }, { enabled_dicts = { "CEDICT", "Moedict" } })
        assert.is_nil(err3)
        assert.are.equal(2, #seen_cmds, "multi-dir selection should skip empty dir")
        assert(seen_cmds[1]:find("--data-dir '/dir/main'", 1, true))
        assert(seen_cmds[1]:find("-u 'CEDICT'", 1, true))
        assert.is_nil(seen_cmds[1]:find("-u 'Moedict'", 1, true))
        assert(seen_cmds[2]:find("--data-dir '/dir/plugin'", 1, true))
        assert(seen_cmds[2]:find("-u 'Moedict'", 1, true))
        assert.is_nil(seen_cmds[2]:find("-u 'CEDICT'", 1, true))

        seen_cmds = {}
        local _, err4 = backend:lookupWords({ "字" }, { enabled_dicts = { "UnknownDict" } })
        assert.is_nil(err4)
        assert.are.equal(3, #seen_cmds, "unknown dict name should fall back to all dirs")
    end)

    it("discovers bundled plugin dicts directory in getDataDirs", function()
        local backend = SdcvBackend:new{
            sdcv_bin = "sdcv",
            plugin_dir = "/fake/plugin",
        }
        local dirs = backend:getDataDirs()
        assert.is_true(hasValue(dirs, "/fake/plugin/dicts"), "getDataDirs must include plugin_dir/dicts")
    end)

    it("discovers rapidjson decoder when json module is absent", function()
        local prev_loaded = package.loaded["json"]
        local prev_preload = package.preload["json"]
        local prev_rj_loaded = package.loaded["rapidjson"]
        local prev_rj_preload = package.preload["rapidjson"]

        package.loaded["json"] = nil
        package.preload["json"] = nil
        package.loaded["rapidjson"] = nil
        package.preload["rapidjson"] = function()
            return { decode = fakeJsonDecode }
        end

        local backend = SdcvBackend:new{
            sdcv_bin = "sdcv",
            data_dirs = { "/fake/dict" },
        }
        assert.are.equal(fakeJsonDecode, backend:getJsonDecode())

        package.loaded["json"] = prev_loaded
        package.preload["json"] = prev_preload
        package.loaded["rapidjson"] = prev_rj_loaded
        package.preload["rapidjson"] = prev_rj_preload
    end)

    it("linkifies cross-references and extracts zhdict link words safely", function()
        local linked = SdcvBackend.linkifyHtml('參見「壯族」條。也作「擺劃」。似：快樂、高興<br/>反：悲傷<br/>「議」的異體字')
        assert(linked:find('<a href="zhdict:', 1, true), "cross-references should become zhdict anchors")
        assert(linked:find('>壯族</a>', 1, true))
        assert(linked:find('>擺劃</a>', 1, true))
        assert(linked:find('>快樂</a>、', 1, true))
        assert(linked:find('>高興</a>', 1, true))
        assert(linked:find('>悲傷</a>', 1, true))
        assert(linked:find('>議</a>」的異體字', 1, true))

        assert.are.equal("壯族", SdcvBackend.extractLinkWord({ uri = "zhdict:%E5%A3%AF%E6%97%8F" }))
        assert.are.equal("圖書館", SdcvBackend.extractLinkWord("bword://圖書館"))
        assert.is_nil(SdcvBackend.extractLinkWord("https://example.com"))
    end)

    it("formats HTML and plain-text entries cleanly", function()
        assert(SdcvBackend.DEFAULT_CSS:find("@page { margin: 0; }", 1, true), "CSS must reset MuPDF @page margins")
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

        local escaped = SdcvBackend.formatEntryHtml({
            dict = "\\u6559\\u80B2\\u90E8",
            word = "\\u5716\\u66F8\\u9928",
            definition = '<div class="moe-field">\\u6559\\u80B2\\u90E8</div>',
        }, "library", 1, 1)
        assert(escaped:find("<h2>圖書館</h2>", 1, true), "Unicode escapes in word must decode")
        assert(escaped:find("教育部", 1, true), "Unicode escapes in dictionary and definition must decode")
        assert.is_nil(escaped:find("\\u6559", 1, true), "literal Unicode escape text must not remain")
        assert.are.equal("教育部", SdcvBackend.decodeUnicodeEscapes("\\\\u6559\\\\u80B2\\\\u90E8"))

        local plain = SdcvBackend.formatEntryPlainText({
            dict = "萌典",
            word = "圖書館",
            definition = "<p>第一行<br/>第二行</p>",
        }, "图书馆", 1, 2)
        assert(plain:find("图书馆 -> 圖書館", 1, true))
        assert(plain:find("第一行\n第二行", 1, true))
    end)

    it("inserts zero-width break opportunities between consecutive <ruby> elements without orphan punctuation", function()
        assert(SdcvBackend.DEFAULT_CSS:find(".zhdict-rb", 1, true),
            "DEFAULT_CSS must define .zhdict-rb breakable zero-width space style")
        assert(SdcvBackend.DEFAULT_CSS:find("rt { font-size: 0.40em; }", 1, true),
            "DEFAULT_CSS must tighten <rt> Bopomofo size so ruby units stay compact")
        assert(SdcvBackend.DEFAULT_CSS:find("text-align: left;", 1, true),
            "DEFAULT_CSS .zhdict-body must left-align so FLOW_SPACE never stretches")

        local rb = '<span class="zhdict-rb"> </span>'
        local mini_def = '<div class="moe-field"><b>解釋：</b>'
            .. '<ruby>由<rt>ㄧㄡˊ</rt></ruby><ruby>各<rt>ㄍㄜˋ</rt></ruby><ruby>種<rt>ㄓㄨㄥˇ</rt></ruby>、'
            .. '<ruby>色<rt>ㄙㄜˋ</rt></ruby>「<ruby>地<rt>ㄉㄧˋ</rt></ruby><ruby>圖<rt>ㄊㄨˊ</rt></ruby>」。</div>'
        local rendered = SdcvBackend.formatEntryHtml({
            dict = "教育部國語小字典",
            word = "圖",
            definition = mini_def,
        }, "圖", 1, 1)

        assert(rendered:find("</ruby>" .. rb .. "<ruby>各", 1, true),
            "adjacent <ruby> units must have a break opportunity between them")
        assert(rendered:find("</ruby>" .. rb .. "<ruby>種", 1, true),
            "adjacent <ruby> units must have a break opportunity between them")
        assert(rendered:find("、" .. rb .. "<ruby>色", 1, true),
            "break opportunity must appear after enumeration comma before <ruby>")
        assert(rendered:find("</ruby>" .. rb .. "「", 1, true),
            "break opportunity must appear before opening corner bracket")
        assert.is_nil(rendered:find("</ruby>" .. rb .. "、", 1, true),
            "must NOT break before enumeration comma")
        assert.is_nil(rendered:find("</ruby>" .. rb .. "。", 1, true),
            "must NOT break before full stop")

        local plain_html = SdcvBackend.formatEntryHtml({
            dict = "萌典",
            word = "圖書館",
            definition = "<div>一般釋義，沒有注音。</div>",
        }, "圖書館", 1, 1)
        assert.is_nil(plain_html:find("zhdict-rb", 1, true),
            "non-ruby definitions must remain untouched")
    end)
end)

describe("zhdict fonts", function()
    it("parses paths, filters supported extensions, sorts user fonts first, and deduplicates", function()
        local dir, file = Fonts.splitPath("/mnt/us/fonts/LXGWWenKaiTC-Regular.ttf")
        assert.are.equal("/mnt/us/fonts", dir)
        assert.are.equal("LXGWWenKaiTC-Regular.ttf", file)
        assert.are.equal("LXGWWenKaiTC-Regular", Fonts.displayName("/mnt/us/fonts/LXGWWenKaiTC-Regular.ttf"))
        assert.is_true(Fonts.isSupportedFontFile("abc.TTF"))
        assert.is_true(Fonts.isSupportedFontFile("abc.otf"))
        assert.is_false(Fonts.isSupportedFontFile("._abc.ttf"))
        assert.is_false(Fonts.isSupportedFontFile("readme.txt"))

        local list = Fonts.listFonts{
            user_dirs = { "/mnt/us/fonts" },
            dir_scanner = function(d)
                if d == "/mnt/us/fonts" then
                    return {
                        "/mnt/us/fonts/ZFont.ttf",
                        "/mnt/us/fonts/._junk.ttf",
                        "/mnt/us/fonts/AFont.otf",
                    }
                end
                return {}
            end,
            font_list = {
                "/app/fonts/NotoSans.ttf",
                "/mnt/us/fonts/AFont.otf",
            },
        }
        assert.are.equal(3, #list)
        assert.are.equal("AFont", list[1].name)
        assert.is_true(list[1].is_user)
        assert.are.equal("ZFont", list[2].name)
        assert.is_true(list[2].is_user)
        assert.are.equal("NotoSans", list[3].name)
        assert.is_false(list[3].is_user)
    end)

    it("builds @font-face CSS with CJK fallback chain and falls back cleanly when font is missing", function()
        local base_css = "@page { margin: 0; }\nbody { line-height: 1.5; }"
        local css, res_dir = Fonts.buildBodyCss(base_css, "/mnt/us/fonts/MyFont.ttf", function() return true end)
        assert.are.equal("/mnt/us/fonts", res_dir)
        assert(css:find("@font-face", 1, true))
        assert(css:find('url("MyFont.ttf")', 1, true))
        assert(css:find("Noto Serif CJK TC", 1, true), "CSS must include CJK fallback stack")

        local fb_css, fb_dir = Fonts.buildBodyCss(base_css, "/missing/font.ttf", function() return false end)
        assert.are.equal(base_css, fb_css)
        assert.is_nil(fb_dir)
    end)

    it("detects CJK Ext-B supplementary fallback fonts and emits Ext-B CSS fallback", function()
        local font_list = {
            { name = "TW-Sung", path = "/mnt/us/fonts/TW-Sung.ttf", file = "TW-Sung.ttf" },
            { name = "TW-Sung-Ext-B", path = "/mnt/us/fonts/TW-Sung-Ext-B.ttf", file = "TW-Sung-Ext-B.ttf" },
            { name = "TW-Kai-Ext-B", path = "/mnt/us/fonts/TW-Kai-Ext-B.ttf", file = "TW-Kai-Ext-B.ttf" },
            { name = "CustomFallback", path = "/mnt/us/fonts/CustomFallback.ttf", file = "CustomFallback.ttf" },
        }
        assert.are.equal(
            "/mnt/us/fonts/TW-Sung-Ext-B.ttf",
            Fonts.findSupplementaryCjkFont{ body_font = "/mnt/us/fonts/TW-Sung.ttf", fonts = font_list, fallback_font = "" }
        )
        assert.are.equal(
            "/mnt/us/fonts/TW-Kai-Ext-B.ttf",
            Fonts.findSupplementaryCjkFont{ body_font = "/mnt/us/fonts/TW-Kai.ttf", fonts = font_list, fallback_font = "" }
        )
        assert.are.equal(
            "/mnt/us/fonts/CustomFallback.ttf",
            Fonts.findSupplementaryCjkFont{ body_font = "/mnt/us/fonts/TW-Sung.ttf", fonts = font_list, fallback_font = "CustomFallback" }
        )
        assert.is_nil(
            Fonts.findSupplementaryCjkFont{
                body_font = "/mnt/us/fonts/TW-Sung.ttf",
                fonts = { { name = "TW-Sung", path = "/mnt/us/fonts/TW-Sung.ttf", file = "TW-Sung.ttf" } },
                fallback_font = "",
            }
        )

        local base_css = "@page { margin: 0; }"
        local dual_css, dual_dir = Fonts.buildBodyCss(
            base_css,
            "/mnt/us/fonts/TW-Sung.ttf",
            function() return true end,
            "/mnt/us/fonts/TW-Sung-Ext-B.ttf"
        )
        assert.are.equal("/mnt/us/fonts", dual_dir)
        assert(dual_css:find("'ZhDictBodyFont'", 1, true))
        assert(dual_css:find("'ZhDictExtBFont'", 1, true))
        assert(dual_css:find('url("TW-Sung-Ext-B.ttf")', 1, true))

        local def_css, def_dir = Fonts.buildBodyCss(
            base_css,
            "",
            function() return true end,
            "/mnt/us/fonts/TW-Sung-Ext-B.ttf"
        )
        assert.are.equal("/mnt/us/fonts", def_dir)
        assert(def_css:find("'ZhDictExtBFont'", 1, true))
        assert(def_css:find("Noto Serif CJK TC", 1, true))
    end)

    it("caches font scan results until force_refresh or clearCache", function()
        Fonts.clearCache()
        local scans = 0
        local function scanner(d)
            if d == "/mnt/us/fonts" then
                scans = scans + 1
                return { "/mnt/us/fonts/CacheTest-" .. tostring(scans) .. ".ttf" }
            end
            return {}
        end

        local list1 = Fonts.listFonts{
            cache = true,
            user_dirs = { "/mnt/us/fonts" },
            dir_scanner = scanner,
            font_list = {},
        }
        assert.are.equal(1, scans)
        assert.are.equal("CacheTest-1", list1[1].name)

        local list2 = Fonts.listFonts{
            cache = true,
            user_dirs = { "/mnt/us/fonts" },
            dir_scanner = scanner,
            font_list = {},
        }
        assert.are.equal(1, scans, "cached call must not re-scan directory")
        assert.are.equal("CacheTest-1", list2[1].name)

        local list3 = Fonts.listFonts{
            cache = true,
            force_refresh = true,
            user_dirs = { "/mnt/us/fonts" },
            dir_scanner = scanner,
            font_list = {},
        }
        assert.are.equal(2, scans, "force_refresh must re-scan directory")
        assert.are.equal("CacheTest-2", list3[1].name)

        Fonts.clearCache()
        local list4 = Fonts.listFonts{
            cache = true,
            user_dirs = { "/mnt/us/fonts" },
            dir_scanner = scanner,
            font_list = {},
        }
        assert.are.equal(3, scans, "clearCache must invalidate cached font list")
        assert.are.equal("CacheTest-3", list4[1].name)

        Fonts.clearCache()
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

        -- Favorites store with custom setting key + contains/toggle
        fake_store.zhdict_favorites = nil
        local fav = History:new(10, "zhdict_favorites")
        assert.is_false(fav:contains("萌典"))
        assert.is_true(fav:toggle("萌典"))
        assert.is_true(fav:contains("萌典"))
        assert.are.equal("萌典", fake_store.zhdict_favorites[1])
        assert.is_false(fav:toggle("萌典"))
        assert.is_false(fav:contains("萌典"))

        hist:clear()
        assert.are.equal(0, #hist:list())
        assert.are.equal(0, #fake_store.zhdict_history)
    end)
end)

describe("zhdict standalone plugin", function()
    it("loads _meta.lua and zhdict_l10n.lua with locale resolution", function()
        fake_store.language = "zh_TW"
        fake_store.zhdict_ui_lang = nil
        local meta = dofile(root_dir .. "/_meta.lua")
        assert.is_nil(meta.name, "KOReader derives the plugin ID from the package folder")
        assert.are.equal("隨身辭典", meta.fullname)
        assert(type(meta.description) == "string" and #meta.description > 0)

        fake_store.language = "zh_CN"
        local l10n = dofile(root_dir .. "/zhdict_l10n.lua")
        assert.are.equal("随身词典", l10n("Pocket Dictionary"))

        fake_store.language = "ja"
        assert.are.equal("ポケット辞典", l10n("Pocket Dictionary"))
        assert.are.equal("「foo」に「bar」の検索結果はありません", string.format(l10n('No match in "%s" for "%s"'), "foo", "bar"))

        fake_store.language = "ko"
        assert.are.equal("포켓 사전", l10n("Pocket Dictionary"))
        assert.are.equal('"foo"에 "bar"의 검색 결과가 없습니다', string.format(l10n('No match in "%s" for "%s"'), "foo", "bar"))

        fake_store.language = "en"
        assert.are.equal("Pocket Dictionary", l10n("Pocket Dictionary"))
        assert.are.equal('No results found in "MoeDict" for "foo"', string.format(l10n('No match in "%s" for "%s"'), "MoeDict", "foo"))
        assert.are.equal('Re-lookup "foo"', string.format(l10n('Re-lookup "%s"'), "foo"))

        -- Explicit per-plugin UI language override takes priority over KOReader system language
        fake_store.language = "zh_TW"
        fake_store.zhdict_ui_lang = "en"
        assert.are.equal("Pocket Dictionary", l10n("Pocket Dictionary"))
        fake_store.zhdict_ui_lang = "ja"
        assert.are.equal("ポケット辞典", l10n("Pocket Dictionary"))
        fake_store.zhdict_ui_lang = "ko"
        assert.are.equal("포켓 사전", l10n("Pocket Dictionary"))
        fake_store.zhdict_ui_lang = nil
    end)

    it("registers menu and Dispatcher action without LanguageSupport, shares singleton converter, and opens window", function()
        language_support_called = false
        registered_actions = {}
        registered_menus = {}
        shown_widgets = {}

        local ZhDict = dofile(root_dir .. "/main.lua")
        local highlight_entries = {}
        local p1 = ZhDict:new{
            ui = {
                menu = {
                    registerToMainMenu = function(_, mod)
                        registered_menus[#registered_menus + 1] = mod
                    end,
                },
                highlight = {
                    addToHighlightDialog = function(_, id, factory)
                        highlight_entries[id] = factory
                    end,
                },
            },
        }
        local p2 = ZhDict:new{}

        assert.are.equal("pocketdictionary", p1.name)
        assert.is_false(language_support_called, "must not register with LanguageSupport")
        assert.is_false(p1.is_doc_only, "must load in FileManager and Reader")
        assert.is_true(registered_actions.zhdict_open ~= nil, "must register Dispatcher action")
        assert.are.equal("ZhDictOpen", registered_actions.zhdict_open.event)
        assert.are.equal(1, #registered_menus)

        local prev_fm_loaded = package.loaded["ui/elements/filemanager_menu_order"]
        local prev_fm_preload = package.preload["ui/elements/filemanager_menu_order"]
        local prev_rd_loaded = package.loaded["ui/elements/reader_menu_order"]
        local prev_rd_preload = package.preload["ui/elements/reader_menu_order"]
        local mock_fm_order = {
            search = {
                "search_settings",
                "----------------------------",
                "dictionary_lookup",
                "dictionary_lookup_history",
                "----------------------------",
                "wikipedia_lookup",
            },
        }
        local mock_rd_order = {
            search = {
                "search_settings",
                "----------------------------",
                "dictionary_lookup",
                "dictionary_lookup_history",
                "----------------------------",
                "wikipedia_lookup",
            },
        }
        package.loaded["ui/elements/filemanager_menu_order"] = mock_fm_order
        package.loaded["ui/elements/reader_menu_order"] = mock_rd_order

        local menu_items = {}
        p1:addToMainMenu(menu_items)
        p1:addToMainMenu(menu_items)

        package.loaded["ui/elements/filemanager_menu_order"] = prev_fm_loaded
        package.preload["ui/elements/filemanager_menu_order"] = prev_fm_preload
        package.loaded["ui/elements/reader_menu_order"] = prev_rd_loaded
        package.preload["ui/elements/reader_menu_order"] = prev_rd_preload

        assert.is_true(menu_items.zhdict_standalone ~= nil)
        assert.are.equal("search", menu_items.zhdict_standalone.sorting_hint)
        assert.are.equal("zhdict_standalone", mock_fm_order.search[1], "must be 1st item in Search menu in FileManager")
        assert.are.equal("zhdict_standalone", mock_rd_order.search[1], "must be 1st item in Search menu in Reader")
        assert.are.equal(7, #mock_fm_order.search, "insertion must be idempotent")
        assert.are.equal(7, #mock_rd_order.search, "insertion must be idempotent")

        local conv1 = p1:getConverter()
        local conv2 = p2:getConverter()
        assert.are.equal(conv1, conv2, "converter must be shared singleton across plugin instances")
        assert.is_false(conv1.loaded, "conversion table must remain lazy on init")

        local opened = p1:onZhDictOpen()
        local open_error = shown_widgets[#shown_widgets] and shown_widgets[#shown_widgets].text or "no error widget"
        assert.is_true(opened, "plugin should open: " .. tostring(open_error))
        assert.are.equal(1, #shown_widgets)
        assert.are.equal("home", shown_widgets[1].view_mode)
        assert.are.equal(0, #next_tick_callbacks, "home must not schedule a keyboard on first open")

        -- Reader highlight button closes highlight dialog and opens straight to lookup result
        assert.is_true(type(highlight_entries["06_zhdict"]) == "function", "must register highlight dialog button")
        local highlight_closed = false
        local fake_highlight = {
            selected_text = { text = "  图书馆  " },
            onClose = function() highlight_closed = true end,
        }
        local btn_spec = highlight_entries["06_zhdict"](fake_highlight)
        assert.are.equal("隨身辭典", btn_spec.text)
        btn_spec.callback()
        assert.is_true(highlight_closed, "highlight callback must close highlight dialog")
        local hl_win = shown_widgets[#shown_widgets]
        assert.are.equal("result", hl_win.view_mode)
        assert.are.equal("图书馆", hl_win.current_query)
        assert.is_true(hl_win.auto_input_shown, "direct highlight lookup must suppress auto keyboard")

        -- body_font_size persists independently and clears when switching preset
        p1:setOption("body_font_size", 30)
        assert.are.equal(30, p1:getOptions().body_font_size)
        p1:setOption("font_size", "large")
        assert.are.equal("large", p1:getOptions().font_size)
        assert.is_nil(p1:getOptions().body_font_size)
        assert.are.equal("raw", p1:getOptions().display_script, "display_script must default to raw")
        p1:setOption("display_script", "trad")
        assert.are.equal("trad", p1:getOptions().display_script)
        p1:setOption("display_script", "invalid")
        assert.are.equal("trad", p1:getOptions().display_script, "invalid display_script must be ignored")
        p1:setOption("display_script", "raw")
        fake_store.zhdict_font_size = nil
        fake_store.zhdict_body_font_size = nil
        fake_store.zhdict_display_script = nil
    end)

    it("supports dictionary picker -> auto input dialog -> exact lookup -> result navigation -> fuzzy fallback -> free on close", function()
        fake_store.zhdict_history = nil
        scroll_free_count = 0
        shown_widgets = {}
        local calls = {}

        local conv = Converter:new(root_dir .. "/zhdict_tables.tsv")
        local hist = History:new(20, "zhdict_history")
        local fav = History:new(20, "zhdict_favorites")
        fake_store.zhdict_favorites = nil
        local backend = SdcvBackend:new{
            sdcv_bin = "sdcv",
            data_dirs = { "/fake/dict" },
            json_decode = fakeJsonDecode,
            runner = function(cmd)
                calls[#calls + 1] = cmd
                if cmd:find("--list-dicts", 1, true) then
                    return "Dictionary's name    Word count\n萌典    162000\n康熙    47000\n"
                end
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
            active_dict = nil,
            disabled_dicts = {},
            font_size = "medium",
            auto_input = false,
        }

        local fake_fonts = {
            fileExists = function(p) return p == "/fake/fonts/UI.ttf" or p == "/fake/fonts/Body.ttf" end,
            splitPath = Fonts.splitPath,
            displayName = Fonts.displayName,
            buildBodyCss = function(base, path)
                return Fonts.buildBodyCss(base, path, function(p) return p == "/fake/fonts/Body.ttf" end)
            end,
            listFonts = function()
                return {
                    { name = "UI", path = "/fake/fonts/UI.ttf", dir = "/fake/fonts", file = "UI.ttf", is_user = true },
                    { name = "Body", path = "/fake/fonts/Body.ttf", dir = "/fake/fonts", file = "Body.ttf", is_user = true },
                }
            end,
        }

        local win = ZhDictWindow:new{
            converter = conv,
            backend = backend,
            history = hist,
            favorites = fav,
            fonts = fake_fonts,
            get_options = function() return opts end,
            toggle_option = function(k) opts[k] = not opts[k] end,
            set_option = function(k, v) opts[k] = v end,
            l10n = l10n_fn,
        }

        assert.are.equal("home", win.view_mode)
        assert.is_false(win.search_bar_shown, "minimalist home must hide duplicate top search bar")
        assert.is_true(win.inline_input ~= nil, "minimalist home must embed inline InputText")
        assert.is_true(win.inline_input and win.inline_input.focused == false,
            "inline search must start unfocused")
        assert.are.equal("英文詞典（英文→英文）", win:displayDictionaryName("eng-eng"))
        assert.are.equal("WordNet", win:displayDictionaryName("WordNet"))
        assert.is_true(win.emblem_widget ~= nil, "minimalist home must render SVG emblem widget")
        assert.are.equal(3, #win.last_home_footer_labels, "home footer should expose history, favorites, and guide")
        assert.are.equal("最近查過", win.last_home_footer_labels[1])
        assert.are.equal("我的收藏", win.last_home_footer_labels[2])
        assert.are.equal("說明", win.last_home_footer_labels[3])
        assert.is_true(win.last_footer_docked, "home footer must be docked to the screen bottom")
        assert.are.equal(1448, win.last_footer_dock_height)
        assert.is_true(win.last_footer_separator_docked, "footer separator must dock with the footer")
        win:openDataLicensePage()
        local license_viewer = shown_widgets[#shown_widgets]
        assert.are.equal("textviewer", license_viewer._kind)
        assert(license_viewer.text:find("教育部國語辭典資料與授權", 1, true))
        assert(license_viewer.text:find("CC BY-ND 3.0", 1, true))
        win:openOverflowMenu()
        local overflow_menu = shown_widgets[#shown_widgets]
        assert.are.equal(3, #overflow_menu.buttons)
        assert.are.equal("manage_dictionaries", overflow_menu.buttons[1][1].id)
        assert.are.equal("settings", overflow_menu.buttons[2][1].id)
        assert.are.equal("exit", overflow_menu.buttons[3][1].id)
        assert.is_false(win.modal == true, "ZhDictWindow must not be modal so InputDialog/VirtualKeyboard stack above it")
        local shown_keyboard_before_tap = keyboard_shown_count
        assert.is_true(win:onSwitchFocus(win.inline_input))
        assert.is_true(keyboard_shown_count > shown_keyboard_before_tap,
            "tapping the search field must show the keyboard")

        win.current_query = "旧查詢"
        win.results = { { word = "旧查詢" } }
        win.view_mode = "home"
        win:selectDictionary("萌典", false)
        assert.is_nil(win.current_query, "home dictionary switch must clear prior query")
        assert.are.equal(0, #win.results)
        assert.are.equal("home", win.view_mode)

        -- Inline search submits lookup directly without popping up InputDialog
        local shown_before_inline = #shown_widgets
        win.inline_input:setText("图书馆")
        assert.is_true(win:submitInlineSearch())
        assert.are.equal(shown_before_inline, #shown_widgets, "inline search must not open InputDialog")
        assert.are.equal("result", win.view_mode)
        assert.are.equal(2, #win.results)

        -- Quick dictionary switcher changes active_dict cleanly without forcing InputDialog popup
        win.dict_mgr = {
            scan = function()
                return {
                    { name = "教育部成語典", is_builtin = true, dir = "/fake/plugin/dicts/moedict-idioms" },
                    { name = "教育部重編國語辭典修訂本（萌典）", is_builtin = true, dir = "/fake/plugin/dicts/moedict" },
                    { name = "教育部國語小字典", is_builtin = true, dir = "/fake/plugin/dicts/moedict-mini" },
                    { name = "教育部國語辭典簡編本", is_builtin = true, dir = "/fake/plugin/dicts/moedict-concised" },
                }
            end,
        }
        assert.are.equal(1, win:bundledDictionaryPriority("教育部重編國語辭典修訂本（萌典）"))
        assert.are.equal(2, win:bundledDictionaryPriority("教育部國語辭典簡編本"))
        assert.are.equal(3, win:bundledDictionaryPriority("教育部國語小字典"))
        assert.are.equal(4, win:bundledDictionaryPriority("教育部成語典"))
        win:openDictQuickSwitch()
        local quick_dlg = shown_widgets[#shown_widgets]
        local moedict_row = nil
        for i = 1, #quick_dlg.buttons do
            local text = quick_dlg.buttons[i][1].text or ""
            if text:find("萌典", 1, true) then
                moedict_row = quick_dlg.buttons[i][1]
                break
            end
        end
        assert.is_true(moedict_row ~= nil, "quick switch must contain MoeDict")
        moedict_row.callback()
        assert.are.equal("萌典", opts.active_dict)
        assert.are.equal("result", win.view_mode, "result-page dictionary switch should re-lookup")
        local prev_last_error = win.last_error
        local prev_current_query = win.current_query
        local prev_results = win.results
        local prev_result_index = win.result_index
        local prev_last_exact = win.last_exact
        win.last_error = "no_results"
        win.current_query = "不存在的成語"
        win.results = {}
        win.last_exact = true
        local no_results_body = win:buildResultBody(800, 800)
        local no_results_text = no_results_body[1] and no_results_body[1].text
        assert(no_results_text)
        assert.is_nil(no_results_text:find("no_results", 1, true),
            "no-results must be rendered as a normal no-match message")
        win.last_error = prev_last_error
        win.current_query = prev_current_query
        win.results = prev_results
        win.result_index = prev_result_index
        win.last_exact = prev_last_exact
        assert.are.equal("英文詞典（英文→中文）",
            win:displayDictionaryName("eng-zho"))

        -- Select a specific dictionary: should persist active_dict and auto-open empty InputDialog titled with dict name.
        win:selectDictionary("萌典")
        assert.are.equal("萌典", opts.active_dict)
        assert.are.equal("result", win.view_mode, "with a current query, switch should re-lookup instead of opening input")

        assert.is_true(win:performLookup("图书馆", true))
        local last_lookup_cmd = calls[#calls]
        assert(last_lookup_cmd:find("-u '萌典'", 1, true), "lookup must filter to active dictionary")
        assert.are.equal("result", win.view_mode)
        assert.are.equal(2, #win.results)
        assert.are.equal(1, win.result_index)
        assert.are.equal("图书馆", hist:list()[1])
        assert.is_true(win.scroll_widget ~= nil)

        -- Reset back to All dictionaries
        win:selectDictionary(nil, false)
        assert.is_nil(opts.active_dict)

        -- Stale active_dict should clear itself and fall back cleanly
        opts.active_dict = "已移除的字典"
        assert.is_true(win:performLookup("图书馆", true))
        assert.is_nil(opts.active_dict, "stale active_dict should be cleared")

        win:onNextResult()
        assert.are.equal(2, win.result_index)
        assert.is_true(scroll_free_count >= 1, "rebuildUI must free previous scroll widget")
        assert.are.equal(5, #win.last_footer_buttons[1], "multi-hit footer should end with Home")
        assert.are.equal("上一筆", win.last_footer_buttons[1][1].text)
        assert.are.equal("2 / 2 ▾", win.last_footer_buttons[1][2].text)
        assert.are.equal("home", win.last_footer_buttons[1][5].icon)

        -- Full-screen Settings view starts on Appearance & language tab, with Chinese lookup tab alongside
        win:openSettingsMenu()
        assert.are.equal("settings", win.view_mode, "settings must open full-screen view")
        local set_state = win.last_settings_state
        assert.are.equal("appearance", set_state.tab)
        assert.are.equal(4, #set_state.font_presets, "font size row should have 4 direct-pick buttons")
        assert.are.equal("- 2", set_state.stepper.minus.text)
        assert.are.equal("釋義字級：28", set_state.stepper.value.text)
        assert.are.equal("+ 2", set_state.stepper.plus.text)
        assert(set_state.font_pickers.ui_font ~= nil and set_state.font_pickers.body_font ~= nil)
        assert(type(set_state.language_callback) == "function")

        -- Switch to Chinese lookup tab inside Settings
        set_state.tabs.chinese.callback()
        local zh_set_state = win.last_settings_state
        assert.are.equal("chinese", zh_set_state.tab)
        assert.are.equal(3, #zh_set_state.direction_buttons, "direction row should have 3 direct-pick buttons")
        assert(zh_set_state.variants_toggle ~= nil and zh_set_state.erhua_toggle ~= nil)
        assert.are.equal(3, #zh_set_state.script_buttons, "script row should have Raw, Trad, Simp")
        zh_set_state.tabs.appearance.callback()

        -- Verify preset body sizes (24/28/32/38) while UI sizes remain (18/20/23/26)
        local expected_presets = {
            { "small", 24, 18 },
            { "medium", 28, 20 },
            { "large", 32, 23 },
            { "xlarge", 38, 26 },
        }
        for i = 1, #expected_presets do
            local key, exp_def, exp_ui = expected_presets[i][1], expected_presets[i][2], expected_presets[i][3]
            opts.font_size = key
            opts.body_font_size = nil
            local sz = win:getFontSizes()
            assert.are.equal(exp_def, sz.def_px, key .. " def_px mismatch")
            assert.are.equal(exp_ui, sz.ui_px, key .. " ui_px mismatch")
        end
        opts.font_size = "medium"
        opts.body_font_size = nil
        win:rebuildUI()
        assert.are.equal("教育部重編國語辭典修訂本（萌典）",
            win:displayDictionaryName("\\u6559\\u80B2\\u90E8\\u91CD\\u7DE8\\u570B\\u8A9E\\u8FAD\\u5178\\u4FEE\\u8A02\\u672C\\uFF08\\u840C\\u5178\\uFF09"))

        -- Fine-tuning stepper adjusts def_px by ±2 without changing ui_px, middle resets, preset clears
        win.last_settings_state.stepper.plus.callback()
        assert.are.equal(30, opts.body_font_size)
        assert.are.equal(30, win:getFontSizes().def_px)
        assert.are.equal(20, win:getFontSizes().ui_px)

        win.last_settings_state.stepper.minus.callback()
        assert.are.equal(28, opts.body_font_size)
        win.last_settings_state.stepper.plus.callback()
        assert.are.equal(30, opts.body_font_size)
        win.last_settings_state.stepper.value.callback()
        assert.is_nil(opts.body_font_size, "middle stepper button should reset custom body_font_size")
        assert.are.equal(28, win:getFontSizes().def_px)

        win.last_settings_state.stepper.plus.callback()
        assert.are.equal(30, opts.body_font_size)
        win.last_settings_state.font_presets[3].callback()
        assert.are.equal("large", opts.font_size)
        assert.is_nil(opts.body_font_size, "selecting a preset should clear custom body_font_size")
        opts.font_size = "medium"
        opts.body_font_size = nil

        -- Separate UI and body font selection should wire independently
        opts.ui_font = "/fake/fonts/UI.ttf"
        opts.body_font = "/fake/fonts/Body.ttf"
        win.view_mode = "result"
        win:rebuildUI()
        assert.are.equal("/fake/fonts/UI.ttf", win.last_footer_buttons[1][1].font_face)
        assert.are.equal("/fake/fonts", win.scroll_widget.html_resource_directory)
        assert(win.scroll_widget.css:find('url("Body.ttf")', 1, true))

        -- Multi-hit jump menu includes direct "Try another dict" action
        win:openResultJumpMenu()
        local jump_dlg = shown_widgets[#shown_widgets]
        local jump_last_row = jump_dlg.buttons[#jump_dlg.buttons]
        assert.are.equal("換別本字典", jump_last_row[1].text)
        assert.are.equal("關閉", jump_last_row[2].text)

        -- Live font preview attaches font_face in font picker
        win:openFontPicker("ui_font", 1)
        local picker_dlg = shown_widgets[#shown_widgets]
        assert.are.equal("/fake/fonts/UI.ttf", picker_dlg.buttons[2][1].font_face)

        -- Full-screen Settings exposes 1-tap Reset default fonts when any custom font is active
        win:openSettingsMenu()
        assert(type(win.last_settings_state.reset_fonts_callback) == "function",
            "settings must show Reset default fonts when custom font is active")
        win.last_settings_state.reset_fonts_callback()
        assert.is_nil(opts.ui_font)
        assert.is_nil(opts.body_font)
        win.view_mode = "result"
        win:rebuildUI()

        -- Cross-reference link navigation pushes stack and goBackWord restores previous entry
        assert.is_true(win.search_bar_shown, "result view must show search bar")
        assert.is_true(win.last_search_bar_width > win.last_top_row_width * 0.70, "search bar must take >70% width on result view")
        assert.is_true(hasValue(win.last_top_action_icons, "star.white"), "unsaved result must show star.white icon")

        assert.is_true(win:onHtmlLinkTapped({ uri = "zhdict:%E4%B8%8D%E5%AD%98%E5%9C%A8%E8%A9%9E" }))
        assert.are.equal("不存在詞", win.current_query)
        assert.are.equal(1, #win.nav_stack)
        assert.is_true(hasValue(win.last_top_action_icons, "chevron.left"), "non-empty nav_stack must show chevron.left icon")
        assert.is_true(win:goBackWord())
        assert.are.equal("图书馆", win.current_query)
        assert.are.equal(0, #win.nav_stack)

        -- Favorites toggle & persistence
        assert.is_true(fav:toggle("图书馆"))
        assert.is_true(fav:contains("图书馆"))
        win:rebuildUI()
        assert.is_true(hasValue(win.last_top_action_icons, "star.full"), "saved result must show star.full icon")
        win.view_mode = "favorites"
        win:rebuildUI()
        assert.are.equal("清空收藏", win.last_footer_buttons[1][3].text)
        win.view_mode = "result"
        win:rebuildUI()

        -- Changing font_size scales UI button font size too
        opts.font_size = "small"
        win:rebuildUI()
        local small_btn_fs = win.last_footer_buttons[1][1].font_size
        opts.font_size = "xlarge"
        win:rebuildUI()
        local xlarge_btn_fs = win.last_footer_buttons[1][1].font_size
        assert.is_true(xlarge_btn_fs > small_btn_fs, "footer font_size must scale up with font_size")
        win.view_mode = "home"
        win:rebuildUI()
        assert.is_true(win.last_home_layout.inner_w <= win.last_home_layout.content_w - win.last_home_layout.horizontal_margin * 2,
            "home content must remain inside the screen horizontal margins at extra-large font")
        assert.are.equal(1072, win.last_home_layout.content_w)
        assert.is_true(win.last_home_layout.top_aligned, "home with dictionaries must top-align above virtual keyboard")
        assert.is_true(win.last_home_layout.top_spacer_h <= 60, "home top spacer must stay compact above keyboard")

        -- History tag chips must wrap by width and size row height dynamically to prevent overlap
        win:buildTagChips({ "圖書館管理員", "國際化測試詞", "中華民國教育部", "辭典檢索範例", "電子書閱讀器" }, 320, win:getFontSizes(), win:getUiFaceName())
        assert(win.last_chip_rows ~= nil and #win.last_chip_rows >= 2, "wide chips must wrap into multiple rows")
        for r = 1, #win.last_chip_rows do
            assert.is_true(win.last_chip_rows[r].height >= 38, "chip row height must fit chip content")
            if win.last_chip_rows[r].count > 1 then
                assert.is_true(win.last_chip_rows[r].width <= 320, "multi-chip row must never exceed max_w")
            end
        end
        opts.font_size = "medium"
        win.view_mode = "result"

        win:onPrevResult()
        assert.are.equal(1, win.result_index)

        -- Switching dictionary after a lookup should immediately re-run the current word.
        win:selectDictionary("萌典", true)
        assert.are.equal("图书馆", win.current_query)
        assert.are.equal("result", win.view_mode)
        assert.are.equal(2, #win.results, "dictionary switch should reuse the correct cached lookup result")

        -- Editing current query should offer a Clear button
        win:openSearchInput("图书馆")
        local edit_dlg = shown_widgets[#shown_widgets]
        assert.are.equal(3, #edit_dlg.buttons[1], "InputDialog should include Clear button when prefilled")
        assert.are.equal("清空", edit_dlg.buttons[1][2].text)

        -- Exact miss followed by fuzzy fallback (1 hit uses simplified 4-button footer with Settings)
        assert.is_true(win:performLookup("不存在詞", true))
        assert.are.equal(0, #win.results)
        assert.is_true(win.last_exact)

        win.inline_input:setText("不存在詞")
        assert.is_true(win:submitInlineSearch(), "re-submitting an exact miss should run fuzzy search")
        assert.is_false(win.last_exact)
        assert.are.equal(1, #win.results)
        assert.are.equal("圖書", win.results[1].word)
        assert.are.equal(4, #win.last_footer_buttons[1], "single-hit footer should end with Home")
        assert.are.equal("換別本字典", win.last_footer_buttons[1][1].text)
        assert.are.equal("最近查過", win.last_footer_buttons[1][2].text)
        assert.are.equal("我的收藏", win.last_footer_buttons[1][3].text)
        assert.are.equal("home", win.last_footer_buttons[1][4].icon)

        local frees_before_close = scroll_free_count
        win:onCloseWidget()
        assert.is_true(scroll_free_count > frees_before_close, "onCloseWidget must free scroll widget")
    end)

    it("smart-skips dictionary picker when only one dictionary is installed", function()
        fake_store.zhdict_history = nil
        emblem_free_count = 0
        local single_opts = {
            direction = "both",
            variants = true,
            erhua = true,
            active_dict = nil,
            disabled_dicts = {},
            font_size = "medium",
            auto_input = false,
        }
        local single_backend = SdcvBackend:new{
            sdcv_bin = "sdcv",
            data_dirs = { "/fake/dict" },
            json_decode = fakeJsonDecode,
            runner = function()
                return "Dictionary's name    Word count\n萌典    162000\n"
            end,
        }
        local win = ZhDictWindow:new{
            plugin_dir = root_dir,
            converter = Converter:new(root_dir .. "/zhdict_tables.tsv"),
            backend = single_backend,
            history = History:new(20, "zhdict_history"),
            favorites = History:new(20, "zhdict_favorites"),
            get_options = function() return single_opts end,
            toggle_option = function(k) single_opts[k] = not single_opts[k] end,
            set_option = function(k, v) single_opts[k] = v end,
            l10n = l10n_fn,
        }
        assert.are.equal("萌典", single_opts.active_dict)
        assert.are.equal("home", win.view_mode)
        assert.is_false(win.search_bar_shown, "minimalist home should hide duplicate top search bar")
        assert.is_true(win.emblem_widget ~= nil, "minimalist home should render SVG emblem widget")
        assert.are.equal(3, #win.welcome_quick_words, "empty single-dict home should render welcome quick-try words")

        single_opts.active_dict = nil
        single_opts.disabled_dicts = { ["萌典"] = true }
        local disabled_single_win = ZhDictWindow:new{
            plugin_dir = root_dir,
            converter = Converter:new(root_dir .. "/zhdict_tables.tsv"),
            backend = single_backend,
            history = History:new(20, "zhdict_history"),
            favorites = History:new(20, "zhdict_favorites"),
            get_options = function() return single_opts end,
            set_option = function(k, v) single_opts[k] = v end,
            l10n = l10n_fn,
        }
        assert.is_nil(single_opts.active_dict, "disabled sole dictionary must not auto-select")
        assert.are.equal(0, #disabled_single_win:resolveEnabledDicts())

        local closed_before = keyboard_closed_count
        win:onCloseWidget()
        assert.is_true(emblem_free_count >= 1, "onCloseWidget must free emblem widget")
        assert.is_true(keyboard_closed_count > closed_before, "onCloseWidget must close inline keyboard")
        assert.is_nil(win.emblem_widget)
    end)

    it("filters font picker to user fonts by default and toggles to all fonts", function()
        local filter_opts = {
            direction = "both",
            variants = true,
            erhua = true,
            active_dict = nil,
            disabled_dicts = {},
            font_size = "medium",
            auto_input = false,
        }
        local mixed_fonts = {
            fileExists = function() return true end,
            splitPath = Fonts.splitPath,
            displayName = Fonts.displayName,
            buildBodyCss = Fonts.buildBodyCss,
            listFonts = function()
                return {
                    { name = "UserKai", path = "/mnt/us/fonts/UserKai.ttf", dir = "/mnt/us/fonts", file = "UserKai.ttf", is_user = true },
                    { name = "SysSans", path = "/app/fonts/SysSans.ttf", dir = "/app/fonts", file = "SysSans.ttf", is_user = false },
                }
            end,
        }
        local win = ZhDictWindow:new{
            converter = Converter:new(root_dir .. "/zhdict_tables.tsv"),
            backend = SdcvBackend:new{ sdcv_bin = "sdcv", data_dirs = { "/fake/dict" }, runner = function() return "" end },
            history = History:new(20, "zhdict_history"),
            favorites = History:new(20, "zhdict_favorites"),
            fonts = mixed_fonts,
            get_options = function() return filter_opts end,
            toggle_option = function(k) filter_opts[k] = not filter_opts[k] end,
            set_option = function(k, v) filter_opts[k] = v end,
            l10n = l10n_fn,
        }

        win:openFontPicker("ui_font", 1)
        local dlg_user = shown_widgets[#shown_widgets]
        -- Rows: System default, UserKai, toggle("顯示全部字體"), nav("關閉")
        assert.are.equal(4, #dlg_user.buttons)
        assert.are.equal("顯示全部字體", dlg_user.buttons[3][1].text)

        win:openFontPicker("ui_font", 1, false)
        local dlg_all = shown_widgets[#shown_widgets]
        -- Rows: System default, UserKai, SysSans, toggle("只看自裝字體"), nav("關閉")
        assert.are.equal(5, #dlg_all.buttons)
        assert.are.equal("只看自裝字體", dlg_all.buttons[4][1].text)
    end)

    it("shows built-in protection, Moedict copy/remove, delete confirmation, and 5-language guide", function()
        shown_widgets = {}
        local copied = false
        local deleted_entry = nil
        local builtin_entry = {
            name = "萌典國語辭典",
            dir = "/fake/plugin/dicts/moedict",
            root_dir = "/fake/plugin/dicts",
            files = { "/fake/plugin/dicts/moedict/moedict.ifo" },
            size_bytes = 22 * 1024 * 1024,
            is_builtin = true,
            deletable = false,
            source = "builtin",
        }
        local ext_entry = {
            name = "CC-CEDICT",
            dir = "/fake/data/dict/cedict",
            root_dir = "/fake/data/dict",
            subdir = "/fake/data/dict/cedict",
            files = { "/fake/data/dict/cedict/cedict.ifo" },
            size_bytes = 5 * 1024 * 1024,
            is_builtin = false,
            deletable = true,
            source = "koreader",
        }
        local fake_catalog = {
            { name = "Afrikaans-English", lang_in = "afr", lang_out = "eng", entries = 5000, url = "http://example/afr.tar.gz" },
            { name = "German-French", lang_in = "deu", lang_out = "fra", entries = 9000, url = "http://example/df.tar.gz" },
            { name = "WordNet", lang_in = "eng", lang_out = "eng", entries = 147000, license = "WordNet", url = "http://example/wn.tar.gz" },
            { name = "CC-CEDICT", lang_in = "zho", lang_out = "eng", entries = 120000, license = "CC-BY-SA", url = "http://example/cedict.tar.gz" },
            { name = "JMdict", lang_in = "jpn", lang_out = "eng", entries = 200000, license = "CC-BY-SA", url = "http://example/jmdict.tar.gz" },
            { name = "Eng-Zho Wikt", lang_in = "eng", lang_out = "zho", entries = 45000, license = "CC-BY-SA", url = "http://example/ez.tar.gz" },
        }
        local downloaded_raw = nil
        local fake_reader_dict = {
            downloadDictionaryPrep = function(_, raw_entry)
                downloaded_raw = raw_entry
            end,
        }
        local fake_mgr = {
            formatSize = DictMgr.formatSize,
            formatEntryCount = DictMgr.formatEntryCount,
            loadCuratedCatalog = DictMgr.loadCuratedCatalog,
            downloadCatalogDict = DictMgr.downloadCatalogDict,
            scan = function()
                return { builtin_entry, ext_entry }
            end,
            hasBundledMoedict = function() return true end,
            hasCopiedMoedict = function() return copied end,
            getBundledMoedictSize = function() return 22 * 1024 * 1024 end,
            copyBundledMoedict = function()
                copied = true
                return true, 3, 22 * 1024 * 1024
            end,
            removeCopiedMoedict = function()
                copied = false
                return true, 3
            end,
            deleteDictionary = function(_, entry)
                if entry.is_builtin then
                    return false, "builtin_protected"
                end
                deleted_entry = entry
                return true, 1
            end,
        }
        local mgr_opts = {
            direction = "both",
            variants = true,
            erhua = true,
            active_dict = nil,
            disabled_dicts = {},
            font_size = "medium",
            auto_input = false,
        }
        local mgr_backend = SdcvBackend:new{
            sdcv_bin = "sdcv",
            data_dirs = { "/fake/dict" },
            runner = function()
                return "Dictionary's name    Word count\n萌典國語辭典    161194\nCC-CEDICT    120000\n"
            end,
        }
        local win = ZhDictWindow:new{
            converter = Converter:new(root_dir .. "/zhdict_tables.tsv"),
            backend = mgr_backend,
            history = History:new(20, "zhdict_history"),
            favorites = History:new(20, "zhdict_favorites"),
            dict_mgr = fake_mgr,
            reader_dictionary = fake_reader_dict,
            curated_catalog_override = fake_catalog,
            get_options = function() return mgr_opts end,
            toggle_option = function(k) mgr_opts[k] = not mgr_opts[k] end,
            set_option = function(k, v) mgr_opts[k] = v end,
            l10n = l10n_fn,
        }
        mgr_opts.catalog_aliases = mgr_opts.catalog_aliases or {}

        win:openDictionaryPicker()
        assert.are.equal("dict_mgr", win.view_mode, "dictionary manager must open full-screen view")
        local mgr_state = win.last_dict_mgr_state
        assert(mgr_state ~= nil and #mgr_state.installed_cards == 2)
        -- Simple cards first; details and advanced actions are one level deeper.
        assert(mgr_state.installed_cards[1].meta:find("內建", 1, true), "built-in dict must display built-in badge")
        assert(mgr_state.installed_cards[2].meta:find("KOReader", 1, true), "external dict must display KOReader badge")
        assert.are.equal(mgr_state.installed_cards[1].tap_callback, mgr_state.installed_cards[1].hold_callback,
            "dictionary long-press must open the same details as a tap")

        -- One-tap status toggle pill toggles paused/in-use without opening a dialog
        mgr_state.installed_cards[2].toggle_callback()
        assert.is_true(mgr_opts.disabled_dicts["CC-CEDICT"])
        mgr_state = win.last_dict_mgr_state
        assert.is_false(mgr_state.installed_cards[2].is_on)
        mgr_state.installed_cards[2].toggle_callback()
        assert.is_nil(mgr_opts.disabled_dicts["CC-CEDICT"])
        mgr_state = win.last_dict_mgr_state
        assert.is_true(mgr_state.installed_cards[2].is_on)

        mgr_state.installed_cards[2].hold_callback()
        local held_detail = shown_widgets[#shown_widgets]
        assert.is_nil(deleted_entry, "holding an external dictionary must not delete it")
        assert.are.equal("刪除外部字典", held_detail.buttons[3][1].text)
        assert.are.equal("下載字典", mgr_state.tabs.curated.text)

        win:rememberCatalogAlias({ name = "CC-CEDICT", url = "https://example/dict/cedict.zip" })
        assert.are.equal("CC-CEDICT", mgr_opts.catalog_aliases.cedict)

        -- Footer has Refresh, Guide, More, Home
        local footer_row = win.last_footer_buttons and win.last_footer_buttons[1]
        assert(footer_row ~= nil and #footer_row >= 4)
        local more_footer_btn = nil
        for i = 1, #footer_row do
            if footer_row[i].text == "更多" then
                more_footer_btn = footer_row[i]
                break
            end
        end
        assert(more_footer_btn ~= nil, "dict manager footer must include More")

        -- Advanced More menu contains rescan, enable-all, and delete.
        deleted_entry = nil
        more_footer_btn.callback()
        local more_menu = shown_widgets[#shown_widgets]
        assert.are.equal("重新掃描字典", more_menu.buttons[1][1].text)
        assert.are.equal("全部啟用", more_menu.buttons[2][1].text)
        assert.are.equal("資料與授權", more_menu.buttons[3][1].text)
        assert.are.equal("刪除外部字典", more_menu.buttons[4][1].text)
        more_menu.buttons[4][1].callback()
        local del_menu = shown_widgets[#shown_widgets]
        assert(del_menu.buttons[2][1].text:find("CC-CEDICT", 1, true))
        del_menu.buttons[2][1].callback()
        local menu_confirm = shown_widgets[#shown_widgets]
        assert.are.equal("confirmbox", menu_confirm._kind)
        menu_confirm.ok_callback()
        assert.are.equal(ext_entry, deleted_entry)

        -- Built-in detail page contains copy action.
        win.last_dict_mgr_state.installed_cards[1].tap_callback()
        local builtin_detail = shown_widgets[#shown_widgets]
        assert.are.equal("加入 KOReader", builtin_detail.buttons[3][1].text)
        builtin_detail.buttons[3][1].callback()
        local confirm_copy = shown_widgets[#shown_widgets]
        assert.are.equal("confirmbox", confirm_copy._kind)
        confirm_copy.ok_callback()
        assert.is_true(copied)
        assert.are.equal("dict_mgr", win.view_mode)

        -- Full-screen curated dictionary tab filters unrelated languages and invokes KOReader downloader
        win.last_dict_mgr_state.tabs.curated.callback()
        local curated_state = win.last_dict_mgr_state
        assert.are.equal("dict_mgr", win.view_mode)
        assert.are.equal("curated", curated_state.tab)
        assert.are.equal(4, #curated_state.curated_filters, "curated tab should have 4 filter pills")
        -- Should keep 4 entries (CC-CEDICT, Eng-Zho Wikt, WordNet, JMdict), dropping Afrikaans & German-French
        assert.are.equal(4, #curated_state.curated_cards, "should render 4 curated dict cards")
        assert(curated_state.curated_cards[1].title:find("★ CC-CEDICT", 1, true), "recommended dict should show star marker")
        assert(curated_state.curated_cards[1].meta:find("[中→英]", 1, true))
        assert.is_true(curated_state.curated_cards[1].installed, "already-installed CC-CEDICT should show Installed badge")

        -- Switch to JA/KO filter pill
        curated_state.curated_filters[4].callback()
        local ja_state = win.last_dict_mgr_state
        assert.are.equal("ja_ko", ja_state.curated_category)
        assert.are.equal(1, #ja_state.curated_cards)
        assert(ja_state.curated_cards[1].title:find("JMdict", 1, true))

        -- Tap JMdict card -> ConfirmBox -> triggers downloadDictionaryPrep
        ja_state.curated_cards[1].callback()
        local dl_confirm = shown_widgets[#shown_widgets]
        assert.are.equal("confirmbox", dl_confirm._kind)
        assert(dl_confirm.text:find("JMdict", 1, true))
        next_tick_callbacks = {}
        dl_confirm.ok_callback()
        for i = 1, #next_tick_callbacks do
            next_tick_callbacks[i]()
        end
        next_tick_callbacks = {}
        assert.is_true(downloaded_raw ~= nil and downloaded_raw.name == "JMdict")

        -- Full-screen card Guide across all 5 languages with 3 tabs and Back/Close navigation
        local langs = { "zh_TW", "zh_CN", "en", "ja", "ko" }
        for i = 1, #langs do
            fake_store.zhdict_ui_lang = langs[i]
            win:openDictGuide()
            assert.are.equal("guide", win.view_mode, "guide must open full-screen card view")
            local g_start = win.last_guide_state
            assert.are.equal("start", g_start.tab)
            assert.are.equal(3, #g_start.cards)
            assert(g_start.cards[3].body:find("KOReader", 1, true), "guide must explain KOReader path for " .. langs[i])
            assert.are.equal(l10n_fn("Close"), win.last_footer_buttons[1][1].text)

            g_start.tabs.tips.callback()
            assert.are.equal("tips", win.last_guide_state.tab)
            assert.are.equal(3, #win.last_guide_state.cards)

            win.last_guide_state.tabs.dicts.callback()
            assert.are.equal("dicts", win.last_guide_state.tab)
            assert.are.equal(3, #win.last_guide_state.cards)
            assert(win.last_guide_state.cards[2].body:find("KOReader", 1, true),
                "dicts guide tab must explain KOReader shared folder for " .. langs[i])
            assert(type(win.last_guide_state.cards[3].action_callback) == "function",
                "license card must expose Data and license action")
        end
        win:openDictGuide(true)
        assert.are.equal(l10n_fn("Back"), win.last_footer_buttons[1][1].text)
        win.last_footer_buttons[1][1].callback()
        assert.are.equal("dict_mgr", win.view_mode, "Back from guide must return to dictionary manager")
        fake_store.zhdict_ui_lang = nil
    end)
end)

describe("zhdict dictionary manager", function()
    it("scans built-in vs external dicts, protects built-in, copies/removes Moedict, and deletes external dicts safely", function()
        local tmp_name = os.tmpname()
        os.remove(tmp_name)
        local cwd_fh = assert(io.popen("pwd -P", "r"))
        local cwd = assert(cwd_fh:read("*l"))
        cwd_fh:close()
        local tmp = ".zhdict_dictmgr_test_" .. (tmp_name:match("([^/]+)$") or tostring(os.time()))
        os.execute("rm -rf '" .. tmp .. "'")

        local function writeFile(path, content)
            local fh = assert(io.open(path, "wb"))
            fh:write(content)
            fh:close()
        end

        local function fileExists(path)
            local fh = io.open(path, "rb")
            if fh then fh:close() return true end
            return false
        end

        local function shQuote(s)
            return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
        end

        local function commandOutput(command)
            local fh = assert(io.popen(command, "r"))
            local output = fh:read("*a")
            fh:close()
            return output
        end

        local function commandSucceeded(command)
            return commandOutput(command .. " >/dev/null 2>&1 && printf success") == "success"
        end

        local fake_lfs = {
            currentdir = function() return tmp end,
            attributes = function(path, field)
                local qp = shQuote(path)
                if field == "mode" then
                    return commandOutput(
                        "if test -d " .. qp .. " 2>/dev/null; then printf directory; "
                            .. "elif test -f " .. qp .. " 2>/dev/null; then printf file; fi"
                    ):match("^%S+$")
                elseif field == "size" then
                    local fh = io.popen("wc -c < " .. qp .. " 2>/dev/null", "r")
                    if not fh then return nil end
                    local line = fh:read("*l")
                    fh:close()
                    return line and tonumber(line:match("%d+")) or nil
                end
                return nil
            end,
            symlinkattributes = function(path, field)
                local qp = shQuote(path)
                if field == "mode" and commandSucceeded("test -L " .. qp) then
                    return "link"
                end
                if commandSucceeded("test -d " .. qp) then
                    return "directory"
                elseif commandSucceeded("test -f " .. qp) then
                    return "file"
                end
                return nil
            end,
            dir = function(path)
                local fh = io.popen("ls -A " .. shQuote(path) .. " 2>/dev/null", "r")
                local items = {}
                if fh then
                    for line in fh:lines() do
                        items[#items + 1] = line
                    end
                    fh:close()
                end
                local i = 0
                return function()
                    i = i + 1
                    return items[i]
                end
            end,
            mkdir = function(path)
                return commandSucceeded("mkdir " .. shQuote(path))
            end,
            rmdir = function(path)
                return commandSucceeded("rmdir " .. shQuote(path))
            end,
        }

        local ok, err = pcall(function()
            local plugin_dir = tmp .. "/plugin"
            local builtin_moe = plugin_dir .. "/dicts/moedict"
            local data_dict = tmp .. "/koreader/data/dict"
            local ext_sub = data_dict .. "/my_cedict"
            os.execute("mkdir -p " .. shQuote(builtin_moe) .. " " .. shQuote(ext_sub))

            writeFile(builtin_moe .. "/moedict.ifo", "StarDict's dict ifo file\nbookname=萌典國語辭典\n")
            writeFile(builtin_moe .. "/moedict.idx", "1234567890")
            writeFile(builtin_moe .. "/moedict.dict.dz", "abcdefghij")

            writeFile(ext_sub .. "/cedict.ifo", "StarDict's dict ifo file\nbookname=CC-CEDICT\n")
            writeFile(ext_sub .. "/cedict.idx", "12345")
            writeFile(ext_sub .. "/cedict.dict.dz", "abcde")

            writeFile(data_dict .. "/root_dict.ifo", "StarDict's dict ifo file\nbookname=RootDict\n")
            writeFile(data_dict .. "/root_dict.idx", "123")
            writeFile(data_dict .. "/keep_me.txt", "untouched")

            local mgr = DictMgr:new{
                plugin_dir = plugin_dir,
                koreader_dict_dir = data_dict,
                external_dirs = { data_dict },
                lfs = fake_lfs,
            }

            assert.is_true(mgr:hasBundledMoedict())
            assert.is_false(mgr:hasCopiedMoedict())

            local list = mgr:scan()
            assert.are.equal(3, #list)
            assert.are.equal("萌典國語辭典", list[1].name)
            assert.is_true(list[1].is_builtin)
            assert.is_false(list[1].deletable)

            local cedict_entry, root_entry
            for i = 1, #list do
                if list[i].name == "CC-CEDICT" then cedict_entry = list[i] end
                if list[i].name == "RootDict" then root_entry = list[i] end
            end
            assert.is_true(cedict_entry ~= nil and cedict_entry.deletable)
            assert.are.equal(3, #cedict_entry.files)
            assert.is_true(root_entry ~= nil and root_entry.deletable)

            -- Built-in protection refuses deletion even if caller tampers with flags
            local ok_del_b, err_del_b = mgr:deleteDictionary(list[1])
            assert.is_false(ok_del_b)
            assert.are.equal("builtin_protected", err_del_b)
            assert.is_true(fileExists(builtin_moe .. "/moedict.ifo"))

            local tampered = {
                name = "Tampered",
                dir = builtin_moe,
                root_dir = plugin_dir .. "/dicts",
                ifo_path = builtin_moe .. "/moedict.ifo",
                files = { builtin_moe .. "/moedict.ifo" },
                is_builtin = false,
                deletable = true,
            }
            local ok_tamper, err_tamper = mgr:deleteDictionary(tampered)
            assert.is_false(ok_tamper)
            assert.are.equal("builtin_protected", err_tamper)
            assert.is_true(fileExists(builtin_moe .. "/moedict.ifo"))

            -- Copy built-in Moedict -> KOReader copy, then remove only copy
            local ok_cp, cp_count = mgr:copyBundledMoedict()
            assert.is_true(ok_cp)
            assert.are.equal(3, cp_count)
            assert.is_true(mgr:hasCopiedMoedict())
            assert.is_true(fileExists(data_dict .. "/zhdict_moedict/moedict.dict.dz"))

            local ok_rm_cp = mgr:removeCopiedMoedict()
            assert.is_true(ok_rm_cp)
            assert.is_false(mgr:hasCopiedMoedict())
            assert.is_true(fileExists(builtin_moe .. "/moedict.ifo"), "built-in Moedict must remain intact")

            -- A symlinked dictionary directory must never be traversed or deleted.
            local outside_dir = tmp .. "/outside"
            os.execute("mkdir -p " .. shQuote(outside_dir))
            writeFile(outside_dir .. "/outside.ifo", "StarDict's dict ifo file\nbookname=Outside\n")
            os.execute("ln -s " .. shQuote(cwd .. "/" .. outside_dir) .. " " .. shQuote(data_dict .. "/linked"))
            assert.is_true(fileExists(data_dict .. "/linked/outside.ifo"))
            local symlink_mgr = DictMgr:new{
                plugin_dir = plugin_dir,
                koreader_dict_dir = data_dict,
                external_dirs = { data_dict },
                lfs = fake_lfs,
            }
            local safe_scan = symlink_mgr:scan()
            for i = 1, #safe_scan do
                assert.is_false(safe_scan[i].name == "Outside", "symlinked dictionaries must be ignored")
            end
            local ok_link_delete = symlink_mgr:deleteDictionary({
                name = "Outside",
                dir = data_dict .. "/linked",
                subdir = data_dict .. "/linked",
                root_dir = data_dict,
                ifo_path = data_dict .. "/linked/outside.ifo",
                files = { data_dict .. "/linked/outside.ifo" },
                stem = "outside",
                deletable = true,
            })
            assert.is_false(ok_link_delete)
            assert.is_true(fileExists(outside_dir .. "/outside.ifo"), "symlink target must remain intact")

            -- Deleting external subdir dict removes its files and now-empty subdir
            local ok_del_ext, rm_count = mgr:deleteDictionary(cedict_entry)
            assert.is_true(ok_del_ext)
            assert.are.equal(3, rm_count)
            assert.is_false(fileExists(ext_sub .. "/cedict.ifo"))
            assert.is_nil(fake_lfs.attributes(ext_sub, "mode"), "empty subdir should be removed")

            -- Deleting root-level dict preserves sibling files and root folder
            local ok_del_root = mgr:deleteDictionary(root_entry)
            assert.is_true(ok_del_root)
            assert.is_false(fileExists(data_dict .. "/root_dict.ifo"))
            assert.is_true(fileExists(data_dict .. "/keep_me.txt"), "sibling file must remain untouched")
            assert.are.equal("directory", fake_lfs.attributes(data_dict, "mode"), "root data/dict must not be removed")
        end)

        os.execute("rm -rf " .. shQuote(tmp))
        if not ok then
            error(err)
        end
    end)

    it("discovers KOReader bundled libs/libkoreader-lfs across DictMgr, Fonts, and SdcvBackend", function()
        local prev_kr_loaded = package.loaded["libs/libkoreader-lfs"]
        local prev_kr_preload = package.preload["libs/libkoreader-lfs"]
        local prev_lfs_loaded = package.loaded["lfs"]
        local prev_lfs_preload = package.preload["lfs"]

        local kr_calls = 0
        local fake_kr_lfs = {
            currentdir = function()
                kr_calls = kr_calls + 1
                return "/mnt/us/koreader"
            end,
            attributes = function(path, field)
                kr_calls = kr_calls + 1
                if field == "mode" then
                    if path == "/kr/fonts" or path == "/kr/plugin/dicts" then
                        return "directory"
                    end
                    return nil
                end
                return nil
            end,
            dir = function(path)
                kr_calls = kr_calls + 1
                local done = false
                return function()
                    if done then return nil end
                    done = true
                    return nil
                end
            end,
        }

        package.loaded["lfs"] = nil
        package.preload["lfs"] = nil
        package.loaded["libs/libkoreader-lfs"] = nil
        package.preload["libs/libkoreader-lfs"] = function()
            return fake_kr_lfs
        end

        local ok, err = pcall(function()
            local mgr = DictMgr:new{
                plugin_dir = "/kr/plugin",
                koreader_dict_dir = "/kr/data/dict",
                external_dirs = { "/kr/data/dict" },
            }
            assert.are.equal(fake_kr_lfs, mgr.lfs, "DictMgr must prefer libs/libkoreader-lfs")

            kr_calls = 0
            local dirs = SdcvBackend:new{ plugin_dir = "/kr/plugin" }:getDataDirs()
            assert.is_true(kr_calls > 0, "SdcvBackend must use libs/libkoreader-lfs when lfs is absent")
            assert.is_true(hasValue(dirs, "/kr/plugin/dicts"))

            kr_calls = 0
            Fonts.clearCache()
            Fonts.listFonts{ user_dirs = { "/kr/fonts" }, font_list = {} }
            assert.is_true(kr_calls > 0, "Fonts must use libs/libkoreader-lfs when lfs is absent")
            Fonts.clearCache()
        end)

        package.loaded["libs/libkoreader-lfs"] = prev_kr_loaded
        package.preload["libs/libkoreader-lfs"] = prev_kr_preload
        package.loaded["lfs"] = prev_lfs_loaded
        package.preload["lfs"] = prev_lfs_preload
        if not ok then
            error(err)
        end
    end)

    it("filters and sorts curated KOReader dictionary catalog and wraps downloader safely", function()
        local raw = {
            { name = "Swahili-English", lang_in = "swa", lang_out = "eng", entries = 1000, url = "http://x/s" },
            { name = "WordNet", lang_in = "eng", lang_out = "eng", entries = 147000, url = "http://x/w" },
            { name = "JMdict", lang_in = "jpn", lang_out = "eng", entries = 200000, url = "http://x/j" },
            { name = "JMnedict", lang_in = "jpn", lang_out = "eng", entries = 500000, url = "http://x/jn" },
            { name = "Small-Zho-Eng", lang_in = "cmn", lang_out = "eng", entries = 5000, url = "http://x/cz" },
            { name = "CC-CEDICT", lang_in = "zho", lang_out = "eng", entries = 120000, url = "http://x/c" },
            { name = "Eng-Zho Wiktionary", lang_in = "eng", lang_out = "zho", entries = 40000, url = "http://x/ez" },
            { name = "Zho-Zho", lang_in = "zho", lang_out = "zho", entries = 10000, url = "http://x/zz" },
            { name = "NoURL", lang_in = "zho", lang_out = "eng", entries = 99999 },
        }
        local all = DictMgr.filterCuratedCatalog(raw, "all")
        assert.are.equal(7, #all, "must drop Swahili and NoURL")
        assert.are.equal("CC-CEDICT", all[1].name)
        assert.is_true(all[1].recommended)
        assert.are.equal("Eng-Zho Wiktionary", all[2].name)
        assert.is_true(all[2].recommended)
        assert.are.equal("Small-Zho-Eng", all[3].name)
        assert.is_false(all[3].recommended)
        assert.are.equal("Zho-Zho", all[4].name)
        assert.is_false(all[4].recommended)
        assert.are.equal("WordNet", all[5].name)
        assert.is_true(all[5].recommended)
        assert.are.equal("JMdict", all[6].name, "recommended JMdict must sort ahead of higher-count JMnedict")
        assert.is_true(all[6].recommended)
        assert.are.equal("JMnedict", all[7].name)
        assert.is_false(all[7].recommended)

        assert.are.equal(4, #DictMgr.filterCuratedCatalog(raw, "zh"))
        assert.are.equal(1, #DictMgr.filterCuratedCatalog(raw, "en"))
        assert.are.equal(2, #DictMgr.filterCuratedCatalog(raw, "ja_ko"))
        assert.are.equal("120k", DictMgr.formatEntryCount(120000))
        assert.are.equal("12.5k", DictMgr.formatEntryCount(12500))

        local ok_missing, err_missing = DictMgr.downloadCatalogDict(nil, raw[2])
        assert.is_false(ok_missing)
        assert.are.equal("downloader_unavailable", err_missing)

        local called_with = nil
        local ok_dl = DictMgr.downloadCatalogDict({
            downloadDictionaryPrep = function(_, entry) called_with = entry end,
        }, raw[5])
        assert.is_true(ok_dl)
        assert.are.equal(raw[5], called_with)
    end)

    it("parses official manifest, reconciles local IFO versions, verifies SHA-256, and installs/upgrades atomically", function()
        local tmp_name = os.tmpname()
        os.remove(tmp_name)
        local tmp = ".zhdict_official_dl_test_" .. (tmp_name:match("([^/]+)$") or tostring(os.time()))
        os.execute("rm -rf '" .. tmp .. "'")

        local function shQuote(s)
            return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
        end

        local function writeFile(path, content)
            local fh = assert(io.open(path, "wb"))
            fh:write(content)
            fh:close()
        end

        local function readFile(path)
            local fh = io.open(path, "rb")
            if not fh then return nil end
            local data = fh:read("*a")
            fh:close()
            return data
        end

        local function commandOutput(command)
            local fh = assert(io.popen(command, "r"))
            local output = fh:read("*a")
            fh:close()
            return output
        end

        local function commandSucceeded(command)
            return commandOutput(command .. " >/dev/null 2>&1 && printf success") == "success"
        end

        local fake_lfs = {
            currentdir = function() return tmp end,
            attributes = function(path, field)
                local qp = shQuote(path)
                if field == "mode" then
                    return commandOutput(
                        "if test -d " .. qp .. " 2>/dev/null; then printf directory; "
                            .. "elif test -f " .. qp .. " 2>/dev/null; then printf file; fi"
                    ):match("^%S+$")
                elseif field == "size" then
                    local fh = io.popen("wc -c < " .. qp .. " 2>/dev/null", "r")
                    if not fh then return nil end
                    local line = fh:read("*l")
                    fh:close()
                    return line and tonumber(line:match("%d+")) or nil
                end
                return nil
            end,
            symlinkattributes = function(path, field)
                local qp = shQuote(path)
                if field == "mode" and commandSucceeded("test -L " .. qp) then
                    return "link"
                end
                if commandSucceeded("test -d " .. qp) then
                    return "directory"
                elseif commandSucceeded("test -f " .. qp) then
                    return "file"
                end
                return nil
            end,
            dir = function(path)
                local fh = io.popen("ls -A " .. shQuote(path) .. " 2>/dev/null", "r")
                local items = {}
                if fh then
                    for line in fh:lines() do
                        items[#items + 1] = line
                    end
                    fh:close()
                end
                local i = 0
                return function()
                    i = i + 1
                    return items[i]
                end
            end,
            mkdir = function(path) return commandSucceeded("mkdir " .. shQuote(path)) end,
            rmdir = function(path) return commandSucceeded("rmdir " .. shQuote(path)) end,
        }

        local ok, err = pcall(function()
            local data_dict = tmp .. "/koreader/data/dict"
            local fixture_src = tmp .. "/fixtures"
            os.execute("mkdir -p " .. shQuote(data_dict) .. " " .. shQuote(fixture_src))

            local function buildZipFixture(zip_name, folder, files)
                local build_root = fixture_src .. "/build_" .. zip_name
                local folder_dir = build_root .. "/" .. folder
                os.execute("rm -rf " .. shQuote(build_root) .. " && mkdir -p " .. shQuote(folder_dir))
                for fname, content in pairs(files) do
                    writeFile(folder_dir .. "/" .. fname, content)
                end
                local zip_out = fixture_src .. "/" .. zip_name .. ".zip"
                assert(commandSucceeded(
                    "cd " .. shQuote(build_root) .. " && zip -qr " .. shQuote("../" .. zip_name .. ".zip")
                        .. " " .. shQuote(folder)
                ), "zip command failed")
                return zip_out
            end

            local sha_v1 = string.rep("a", 64)
            local sha_v2 = string.rep("b", 64)

            local zip_v1 = buildZipFixture("mini_v1", "moedict-mini", {
                ["moedict_mini.ifo"] = "StarDict's dict ifo file\nversion=2.4.2\nwordcount=4311\nbookname=教育部國語小字典\ndescription=教育部國語小字典；臺灣學術網路第四版；資料版 2019_20260929；來源 SHA-256：" .. sha_v1 .. "\n",
                ["moedict_mini.idx"] = "idx_v1",
                ["moedict_mini.dict.dz"] = "dz_v1",
                ["MOE_USAGE_INSTRUCTIONS.odt"] = "official_usage_v1",
            })
            local zip_v2 = buildZipFixture("mini_v2", "moedict-mini", {
                ["moedict_mini.ifo"] = "StarDict's dict ifo file\nversion=2.4.2\nwordcount=4350\nbookname=教育部國語小字典\ndescription=教育部國語小字典；臺灣學術網路第四版；資料版 2019_20270301；來源 SHA-256：" .. sha_v2 .. "\n",
                ["moedict_mini.idx"] = "idx_v2",
                ["moedict_mini.dict.dz"] = "dz_v2",
                ["MOE_USAGE_INSTRUCTIONS.odt"] = "official_usage_v2",
            })
            local zip_incomplete = buildZipFixture("mini_incomplete", "moedict-mini", {
                ["moedict_mini.ifo"] = "StarDict's dict ifo file\nbookname=教育部國語小字典\n",
                ["moedict_mini.idx"] = "idx_inc",
                ["moedict_mini.dict.dz"] = "dz_inc",
            })

            local url_map = {}
            local manifest_fetch_count = 0
            local current_manifest_obj = nil

            local mgr = DictMgr:new{
                plugin_dir = tmp .. "/plugin",
                koreader_dict_dir = data_dict,
                external_dirs = { data_dict },
                lfs = fake_lfs,
                json_decode = function(_) return current_manifest_obj end,
                http_request = function(url, req_opts)
                    if url:find("dicts%-manifest%.json") then
                        manifest_fetch_count = manifest_fetch_count + 1
                        return true, "{}"
                    end
                    local src_file = url_map[url]
                    if not src_file then
                        return false, "http_404"
                    end
                    local bytes = assert(readFile(src_file))
                    writeFile(req_opts.dest_path, bytes)
                    return true, #bytes, 200, {}
                end,
            }

            local sha_zip_v1 = assert(mgr:sha256File(zip_v1))
            local sha_zip_v2 = assert(mgr:sha256File(zip_v2))
            local sha_zip_inc = assert(mgr:sha256File(zip_incomplete))
            local sz_v1 = #assert(readFile(zip_v1))
            local sz_v2 = #assert(readFile(zip_v2))
            local sz_inc = #assert(readFile(zip_incomplete))

            local url_v1 = "https://example.invalid/moedict-mini-v1.zip"
            local url_v2 = "https://example.invalid/moedict-mini-v2.zip"
            local url_inc = "https://example.invalid/moedict-mini-inc.zip"
            url_map[url_v1] = zip_v1
            url_map[url_v2] = zip_v2
            url_map[url_inc] = zip_incomplete

            current_manifest_obj = {
                schema_version = 1,
                updated_at = "2026-12-21T00:00:00Z",
                dictionaries = {
                    {
                        id = "moedict-mini",
                        folder = "moedict-mini",
                        stem = "moedict_mini",
                        bookname = "教育部國語小字典",
                        title_i18n = { zh_TW = "教育部國語小字典", en = "MOE Mini Dictionary" },
                        summary_i18n = { zh_TW = "收錄常用單字", en = "Compact dictionary" },
                        order = 4,
                        version = "2019_20260929",
                        wordcount = 4311,
                        zip_size_bytes = sz_v1,
                        zip_sha256 = sha_zip_v1,
                        source_sha256 = sha_v1,
                        url = url_v1,
                    },
                    -- Unsafe manifest entry should be dropped by parser
                    {
                        id = "../evil",
                        folder = "../evil",
                        stem = "evil",
                        bookname = "Evil",
                        version = "1",
                        url = "https://example.invalid/evil.zip",
                    },
                },
            }

            local m1, err1, from_cache1 = mgr:fetchOfficialManifest()
            assert.is_nil(err1)
            assert.is_false(from_cache1)
            assert.are.equal(1, #m1.dictionaries, "unsafe manifest entry must be rejected")
            assert.are.equal(1, manifest_fetch_count)

            -- Cached manifest avoids repeat network request
            local m1_cached, _, from_cache2 = mgr:fetchOfficialManifest()
            assert.is_true(from_cache2)
            assert.are.equal(1, manifest_fetch_count)
            assert.are.equal(m1, m1_cached)

            -- Before install: not_installed
            local rec0 = mgr:reconcileOfficialManifest(m1)
            assert.are.equal("not_installed", rec0[1].status)

            -- Install v1
            local ok_inst, res_inst = mgr:installOfficialDict(rec0[1])
            assert.is_true(ok_inst, tostring(res_inst))
            assert.are.equal("教育部國語小字典", res_inst.bookname)
            assert.are.equal("dz_v1", readFile(data_dict .. "/moedict-mini/moedict_mini.dict.dz"))
            assert.are.equal("official_usage_v1", readFile(data_dict .. "/moedict-mini/MOE_USAGE_INSTRUCTIONS.odt"))
            assert.is_nil(fake_lfs.attributes(data_dict .. "/.zhdict_dl_tmp", "mode"), "temp dir must be cleaned up")

            -- After install: scan extracts moe_version & source_sha256 and reconciles as installed
            local scanned1 = mgr:scan()
            assert.are.equal(1, #scanned1)
            assert.are.equal("2019_20260929", scanned1[1].moe_version)
            assert.are.equal(sha_v1, scanned1[1].source_sha256)
            local rec1 = mgr:reconcileOfficialManifest(m1, scanned1)
            assert.are.equal("installed", rec1[1].status)

            -- Bad checksum fails safely and preserves v1 untouched
            local bad_item = {}
            for k, v in pairs(rec1[1]) do bad_item[k] = v end
            bad_item.url = url_v2
            bad_item.zip_size_bytes = sz_v2
            bad_item.zip_sha256 = string.rep("0", 64)
            local ok_bad, err_bad = mgr:installOfficialDict(bad_item)
            assert.is_false(ok_bad)
            assert.are.equal("checksum_mismatch", err_bad)
            assert.are.equal("dz_v1", readFile(data_dict .. "/moedict-mini/moedict_mini.dict.dz"), "v1 must remain intact")

            -- Incomplete package (missing MOE_USAGE_INSTRUCTIONS.odt) fails safely and preserves v1
            local inc_item = {}
            for k, v in pairs(rec1[1]) do inc_item[k] = v end
            inc_item.url = url_inc
            inc_item.zip_size_bytes = sz_inc
            inc_item.zip_sha256 = sha_zip_inc
            local ok_inc, err_inc = mgr:installOfficialDict(inc_item)
            assert.is_false(ok_inc)
            assert.are.equal("incomplete_dictionary_package", err_inc)
            assert.are.equal("dz_v1", readFile(data_dict .. "/moedict-mini/moedict_mini.dict.dz"))

            -- Force refresh manifest with v2 -> status becomes update_available
            current_manifest_obj.dictionaries[1].version = "2019_20270301"
            current_manifest_obj.dictionaries[1].source_sha256 = sha_v2
            current_manifest_obj.dictionaries[1].zip_size_bytes = sz_v2
            current_manifest_obj.dictionaries[1].zip_sha256 = sha_zip_v2
            current_manifest_obj.dictionaries[1].url = url_v2

            local m2, err2 = mgr:fetchOfficialManifest({ force_refresh = true })
            assert.is_nil(err2)
            assert.are.equal(2, manifest_fetch_count)
            local rec2 = mgr:reconcileOfficialManifest(m2, scanned1)
            assert.are.equal("update_available", rec2[1].status)
            assert.are.equal("2019_20260929", rec2[1].installed_version)

            local cached_upd = mgr:findCachedUpdateForEntry(scanned1[1])
            assert(cached_upd ~= nil and cached_upd.version == "2019_20270301")

            -- Upgrade to v2 atomically
            local ok_up, res_up = mgr:installOfficialDict(rec2[1])
            assert.is_true(ok_up, tostring(res_up))
            assert.are.equal("dz_v2", readFile(data_dict .. "/moedict-mini/moedict_mini.dict.dz"))
            assert.are.equal("official_usage_v2", readFile(data_dict .. "/moedict-mini/MOE_USAGE_INSTRUCTIONS.odt"))
            local scanned2 = mgr:scan()
            local rec3 = mgr:reconcileOfficialManifest(m2, scanned2)
            assert.are.equal("installed", rec3[1].status)
            assert.is_nil(mgr:findCachedUpdateForEntry(scanned2[1]))
        end)

        os.execute("rm -rf '" .. tmp .. "'")
        if not ok then
            error(err)
        end
    end)

    it("supports beginner onboarding empty state and official dictionary download UI flow", function()
        local shown_widgets = {}
        local next_ticks = {}

        local prev_uimanager = package.loaded["ui/uimanager"]
        local prev_net = package.loaded["ui/network/manager"]
        local prev_trapper = package.loaded["ui/trapper"]

        package.loaded["ui/uimanager"] = {
            show = function(_, widget) shown_widgets[#shown_widgets + 1] = widget end,
            close = function() end,
            nextTick = function(_, fn) next_ticks[#next_ticks + 1] = fn end,
            setDirty = function() end,
        }
        package.loaded["ui/network/manager"] = nil
        package.loaded["ui/trapper"] = nil

        local ok, err = pcall(function()
            local ZhDictWindow = dofile("zhdict_ui.lua")
            local l10n_fn = dofile("zhdict_l10n.lua")

            local installed_dicts = {}
            local cleared_cache = false
            local scanned_entries = {}
            local should_fail_fetch = true
            local manifest_data = {
                schema_version = 1,
                updated_at = "2026-12-21T00:00:00Z",
                dictionaries = {
                    {
                        id = "moedict",
                        folder = "moedict",
                        stem = "moedict",
                        bookname = "教育部重編國語辭典修訂本（萌典）",
                        title_i18n = { zh_TW = "教育部重編國語辭典修訂本", en = "MOE Revised Dictionary" },
                        summary_i18n = { zh_TW = "最完整，含注音與例句", en = "Most comprehensive" },
                        recommended = true,
                        order = 1,
                        version = "2015_20260929",
                        wordcount = 161182,
                        zip_size_bytes = 44000000,
                        license = "CC BY-ND 3.0 TW",
                        url = "https://example.invalid/moedict.zip",
                    },
                },
            }

            local cached_manifest = nil
            local fake_dict_mgr = {
                formatSize = DictMgr.formatSize,
                formatEntryCount = DictMgr.formatEntryCount,
                localizedManifestField = DictMgr.localizedManifestField,
                loadCuratedCatalog = DictMgr.loadCuratedCatalog,
                scan = function() return scanned_entries end,
                getCachedOfficialManifest = function() return cached_manifest end,
                setCachedOfficialManifest = function(_, m) cached_manifest = m end,
                fetchOfficialManifest = function(_, opts)
                    if should_fail_fetch then
                        return nil, "network_error", false
                    end
                    cached_manifest = manifest_data
                    return manifest_data, nil, false
                end,
                reconcileOfficialManifest = function(_, manifest, entries)
                    local out = {}
                    for i = 1, #manifest.dictionaries do
                        local copy = {}
                        for k, v in pairs(manifest.dictionaries[i]) do copy[k] = v end
                        copy.status = (#entries > 0) and "installed" or "not_installed"
                        out[#out + 1] = copy
                    end
                    return out
                end,
                installOfficialDict = function(_, item)
                    installed_dicts = { item.bookname }
                    scanned_entries = {
                        {
                            name = item.bookname,
                            stem = item.stem,
                            is_builtin = false,
                            deletable = true,
                            moe_version = item.version,
                        },
                    }
                    return true, { bookname = item.bookname, version = item.version }
                end,
                cleanupDownloadTmp = function() end,
                findCachedUpdateForEntry = function() return nil end,
            }

            local win = ZhDictWindow:new{
                plugin_dir = ".",
                converter = { buildQueryWords = function(_, q) return { q } end },
                backend = {
                    listDictionaries = function(_, _) return installed_dicts end,
                    clearCache = function() cleared_cache = true end,
                    lookup = function() return {} end,
                },
                history = { list = function() return {} end },
                favorites = { list = function() return {} end },
                dict_mgr = fake_dict_mgr,
                get_options = function() return { ui_lang = "zh_TW", disabled_dicts = {} } end,
                toggle_option = function() end,
                set_option = function() end,
                l10n = l10n_fn,
            }

            -- Step 1: Open official downloads while offline -> full-screen official tab with Retry card
            win:openOfficialDownloads({ from_empty_home = true })
            assert.are.equal("dict_mgr", win.view_mode)
            assert.are.equal("official", win.dict_mgr_tab)
            assert.are.equal(1, #next_ticks)
            next_ticks[1]()
            next_ticks = {}

            local offline_state = win.last_dict_mgr_state
            assert(offline_state ~= nil and offline_state.tab == "official")
            assert(type(offline_state.retry_callback) == "function", "offline card must expose Retry action")

            -- Step 2: Retry once online -> shows official dictionary card with star & Download pill
            should_fail_fetch = false
            offline_state.retry_callback()
            assert.are.equal(1, #next_ticks)
            next_ticks[1]()
            next_ticks = {}

            local list_state = win.last_dict_mgr_state
            assert.are.equal("official", list_state.tab)
            assert.are.equal(1, #list_state.official_cards)
            assert(list_state.official_cards[1].title:find("★ 教育部重編國語辭典修訂本", 1, true))
            assert.are.equal(l10n_fn("Download"), list_state.official_cards[1].pill_text)

            -- Step 3: Tap dictionary card -> ConfirmBox -> Download -> auto-rescan -> completion ConfirmBox
            list_state.official_cards[1].callback()
            local confirm_dlg = shown_widgets[#shown_widgets]
            assert.are.equal("confirmbox", confirm_dlg._kind)
            assert(confirm_dlg.text:find("CC BY-ND 3.0 TW", 1, true))
            assert(confirm_dlg.text:find(l10n_fn("Large file: download and verification may take 1-2 minutes depending on Wi-Fi speed."), 1, true),
                "large dictionary confirm dialog must include download wait expectation")

            confirm_dlg.ok_callback()
            assert.are.equal(1, #next_ticks)
            next_ticks[1]()
            next_ticks = {}

            assert.is_true(cleared_cache, "backend cache must be cleared after install")
            assert.are.equal(1, #installed_dicts)
            local done_dlg = shown_widgets[#shown_widgets]
            assert.are.equal("confirmbox", done_dlg._kind)
            assert.are.equal(l10n_fn("Start searching"), done_dlg.ok_text)
            assert.are.equal(l10n_fn("Download more"), done_dlg.cancel_text)

            -- Step 4: Verify single-return-value Trapper:dismissableRunInSubprocess integration
            package.loaded["ui/trapper"] = {
                wrap = function(_, fn) fn() end,
                dismissableRunInSubprocess = function(_, fn)
                    local single_result = fn()
                    return true, single_result
                end,
            }
            cached_manifest = nil
            installed_dicts = {}
            scanned_entries = {}
            win:openOfficialDownloads({ force_refresh = true })
            assert.are.equal(1, #next_ticks)
            next_ticks[1]()
            next_ticks = {}
            local trap_state = win.last_dict_mgr_state
            assert.are.equal("official", trap_state.tab)
            assert(trap_state.official_cards[1].title:find("★ 教育部重編國語辭典修訂本", 1, true))
            trap_state.official_cards[1].callback()
            local trap_confirm = shown_widgets[#shown_widgets]
            trap_confirm.ok_callback()
            assert.are.equal(1, #next_ticks)
            next_ticks[1]()
            next_ticks = {}
            assert.are.equal(1, #installed_dicts)
            assert.are.equal(l10n_fn("Start searching"), shown_widgets[#shown_widgets].ok_text)

            -- Step 5: Verify 3-tab ordering adapts for Chinese vs non-Chinese users (en / ja)
            local cur_ui_lang = "zh_TW"
            win.get_options = function() return { ui_lang = cur_ui_lang, disabled_dicts = {} } end
            win.curated_catalog_override = {
                { name = "WordNet", lang_in = "eng", lang_out = "eng", entries = 147000, url = "https://x/w.zip" },
                { name = "JMdict", lang_in = "jpn", lang_out = "eng", entries = 200000, url = "https://x/j.zip" },
            }
            win:openDictionaryPicker()
            assert.are.equal("installed", win.last_dict_mgr_state.tab_order[1])
            assert.are.equal("official", win.last_dict_mgr_state.tab_order[2])
            assert.are.equal("curated", win.last_dict_mgr_state.tab_order[3])

            cur_ui_lang = "en"
            win:openDictionaryPicker()
            assert.are.equal("installed", win.last_dict_mgr_state.tab_order[1])
            assert.are.equal("curated", win.last_dict_mgr_state.tab_order[2], "English users must see Multilingual before Chinese (MOE)")
            assert.are.equal("official", win.last_dict_mgr_state.tab_order[3])
            win.dict_mgr_curated_cat = nil
            win.last_dict_mgr_state.tabs.curated.callback()
            assert.are.equal("en", win.last_dict_mgr_state.curated_category, "English users default to EN filter")
            assert.are.equal(1, #win.last_dict_mgr_state.curated_cards)
            assert(win.last_dict_mgr_state.curated_cards[1].title:find("WordNet", 1, true))

            -- Step 5b: Verify Taigi & Hakka script protection, MOE recognition, and 6-item official tab pagination
            assert.is_true(win:isProtectedScriptDict("教育部臺灣台語常用詞辭典"))
            assert.is_true(win:isProtectedScriptDict("教育部臺灣客語辭典"))
            assert.is_true(win:isMoeOfficialDict("教育部臺灣台語常用詞辭典"))
            assert.is_true(win:isMoeOfficialDict("教育部臺灣客語辭典"))

            local six_dicts = {}
            local six_names = {
                { id = "moedict", bookname = "教育部重編國語辭典修訂本（萌典）", order = 1 },
                { id = "moedict-concised", bookname = "教育部國語辭典簡編本", order = 2 },
                { id = "moedict-idioms", bookname = "教育部成語典", order = 3 },
                { id = "moedict-mini", bookname = "教育部國語小字典", order = 4 },
                { id = "moedict-taigi", bookname = "教育部臺灣台語常用詞辭典", order = 5 },
                { id = "moedict-hakka", bookname = "教育部臺灣客語辭典", order = 6 },
            }
            for i = 1, #six_names do
                six_dicts[i] = {
                    id = six_names[i].id,
                    folder = six_names[i].id,
                    stem = six_names[i].id:gsub("%-", "_"),
                    bookname = six_names[i].bookname,
                    title_i18n = { zh_TW = six_names[i].bookname, en = six_names[i].id },
                    summary_i18n = { zh_TW = "summary " .. i, en = "summary " .. i },
                    recommended = (i == 1),
                    order = six_names[i].order,
                    version = "20261231",
                    wordcount = 1000 * i,
                    zip_size_bytes = 1024 * 1024,
                    status = "not_installed",
                    url = "https://example.invalid/" .. six_names[i].id .. ".zip",
                }
            end
            cached_manifest = { schema_version = 1, dictionaries = six_dicts }
            cur_ui_lang = "zh_TW"
            win.dict_mgr_official_page = 1
            win:openOfficialDownloads({})
            local p1 = win.last_dict_mgr_state
            assert.are.equal("official", p1.tab)
            assert.are.equal(1, p1.official_page)
            local per_page = win:dictManagerOfficialPerPage()
            if #six_dicts > per_page then
                assert.is_true(p1.official_total_pages >= 2)
                assert.are.equal(per_page, #p1.official_cards)
                assert(type(p1.check_updates_callback) == "function",
                    "paginated official tab must keep Check for updates accessible")
                win:onNextResult()
                local p2 = win.last_dict_mgr_state
                assert.are.equal(2, p2.official_page)
                assert.are.equal(#six_dicts - per_page, #p2.official_cards)
                assert.are.equal("moedict-hakka", p2.official_cards[#p2.official_cards].id)
                win:onPrevResult()
                assert.are.equal(1, win.last_dict_mgr_state.official_page)
            else
                assert.are.equal(6, #p1.official_cards)
            end

            cur_ui_lang = "ja"
            win.dict_mgr_curated_cat = nil
            win:openCuratedDownloads()
            assert.are.equal("ja_ko", win.last_dict_mgr_state.curated_category, "Japanese users default to JA/KO filter")
            assert.are.equal(1, #win.last_dict_mgr_state.curated_cards)
            assert(win.last_dict_mgr_state.curated_cards[1].title:find("JMdict", 1, true))

            -- Step 6: Multi-page curated pagination stays strictly consistent across footer, body, and Next/Prev
            local many_catalog = {}
            for idx = 1, 18 do
                many_catalog[idx] = {
                    name = string.format("Dict-%02d", idx),
                    lang_in = "eng",
                    lang_out = "eng",
                    entries = 10000 - idx * 10,
                    url = string.format("https://x/d%02d.zip", idx),
                }
            end
            win.curated_catalog_override = many_catalog
            win:openCuratedDownloads("en", 1)
            local st_p1 = win.last_dict_mgr_state
            assert.is_true(#st_p1.curated_cards >= 5, "should fit at least 5 uniform curated cards per page")
            assert.is_true(st_p1.curated_total_pages >= 3, "18 dicts must span at least 3 pages")
            assert.are.equal(1, st_p1.curated_page)
            local p1_first = st_p1.curated_cards[1].name
            local f_p1 = win.last_footer_buttons[1]
            assert.is_false(f_p1[1].enabled, "Prev page disabled on page 1")
            assert.are.equal(string.format("1 / %d", st_p1.curated_total_pages), f_p1[2].text)
            assert.is_true(f_p1[3].enabled, "Next page enabled on page 1")

            f_p1[3].callback()
            local st_p2 = win.last_dict_mgr_state
            assert.are.equal(2, st_p2.curated_page)
            assert.is_true(st_p2.curated_cards[1].name ~= p1_first, "page 2 must show different dicts")
            local f_p2 = win.last_footer_buttons[1]
            assert.is_true(f_p2[1].enabled, "Prev page enabled on page 2")
            assert.are.equal(string.format("2 / %d", st_p2.curated_total_pages), f_p2[2].text)

            -- Advance to last page and verify Next disables cleanly
            while win.last_dict_mgr_state.curated_page < win.last_dict_mgr_state.curated_total_pages do
                win:onNextResult()
            end
            local st_last = win.last_dict_mgr_state
            assert.are.equal(st_last.curated_total_pages, st_last.curated_page)
            assert.is_false(win.last_footer_buttons[1][3].enabled, "Next page disabled on last page")

            -- Step back to page 1 cleanly
            win:onPrevResult()
            assert.are.equal(st_last.curated_total_pages - 1, win.last_dict_mgr_state.curated_page)
        end)

        package.loaded["ui/uimanager"] = prev_uimanager
        package.loaded["ui/network/manager"] = prev_net
        package.loaded["ui/trapper"] = prev_trapper
        if not ok then
            error(err)
        end
    end)

    it("scans external dictionaries on a fresh DictMgr without bundled dicts", function()
        local FreshDictMgr = dofile("zhdict_dictmgr.lua")
        assert.are.equal("function", type(FreshDictMgr.bundledSourceFolderFromCopiedDir))
        assert.are.equal("function", type(FreshDictMgr.copiedBundledDir))
        assert.are.equal("function", type(FreshDictMgr.hasCopiedBundled))
        assert.are.equal("function", type(FreshDictMgr.copyBundledDictionary))
        assert.are.equal("function", type(FreshDictMgr.removeCopiedBundledDictionary))

        local tmp_name = os.tmpname()
        os.remove(tmp_name)
        local tmp = ".zhdict_fresh_scan_" .. (tmp_name:match("([^/]+)$") or tostring(os.time()))
        os.execute("rm -rf '" .. tmp .. "' && mkdir -p '" .. tmp .. "/dict/ext1'")
        local ok, err = pcall(function()
            local fh = assert(io.open(tmp .. "/dict/ext1/sample.ifo", "wb"))
            fh:write("StarDict's dict ifo file\nbookname=Sample\n")
            fh:close()
            local shQuote = function(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
            local cmdOut = function(c)
                local p = assert(io.popen(c, "r"))
                local o = p:read("*a")
                p:close()
                return o
            end
            local lfs_stub = {
                attributes = function(p, f)
                    if f == "mode" then
                        return cmdOut("if test -d " .. shQuote(p) .. "; then printf directory; elif test -f " .. shQuote(p) .. "; then printf file; fi"):match("^%S+$")
                    end
                    return nil
                end,
                symlinkattributes = function(p, f)
                    if f == "mode" then
                        return cmdOut("if test -L " .. shQuote(p) .. "; then printf link; elif test -d " .. shQuote(p) .. "; then printf directory; elif test -f " .. shQuote(p) .. "; then printf file; fi"):match("^%S+$")
                    end
                    return nil
                end,
                dir = function(p)
                    local h = io.popen("ls -A " .. shQuote(p) .. " 2>/dev/null", "r")
                    local list = {}
                    if h then for line in h:lines() do list[#list + 1] = line end h:close() end
                    local idx = 0
                    return function() idx = idx + 1 return list[idx] end
                end,
            }
            local mgr = FreshDictMgr:new{
                plugin_dir = tmp .. "/plugin_without_dicts",
                koreader_dict_dir = tmp .. "/dict",
                external_dirs = { tmp .. "/dict" },
                lfs = lfs_stub,
            }
            local scanned = mgr:scan()
            assert.are.equal(1, #scanned)
            assert.are.equal("Sample", scanned[1].name)
            assert.are.equal("koreader", scanned[1].source)
        end)
        os.execute("rm -rf '" .. tmp .. "'")
        if not ok then error(err) end
    end)

    it("runs single-subprocess download with in-place Progress.Toast updates, disk check, and clean cancel", function()
        local shown_widgets = {}
        local shown_set = {}
        local closed_widgets = {}
        local next_ticks = {}
        local scheduled_polls = {}
        local unscheduled_count = 0
        local toast_texts = {}
        local stages_called = {}
        local cleanup_calls = 0
        local free_bytes_override = 1024 * 1024 * 1024

        local prev_uimanager = package.loaded["ui/uimanager"]
        local prev_net = package.loaded["ui/network/manager"]
        local prev_trapper = package.loaded["ui/trapper"]
        local prev_notif = package.loaded["ui/widget/notification"]

        package.loaded["ui/uimanager"] = {
            show = function(_, widget)
                shown_widgets[#shown_widgets + 1] = widget
                shown_set[widget] = true
            end,
            close = function(_, widget)
                closed_widgets[#closed_widgets + 1] = widget
            end,
            forceRePaint = function() end,
            nextTick = function(_, fn) next_ticks[#next_ticks + 1] = fn end,
            scheduleIn = function(_, _, fn) scheduled_polls[#scheduled_polls + 1] = fn end,
            unschedule = function(_, _) unscheduled_count = unscheduled_count + 1 end,
            setDirty = function() end,
        }
        package.loaded["ui/network/manager"] = nil
        package.loaded["ui/widget/notification"] = nil

        local cancel_stage1 = false
        local current_file_size = 0
        package.loaded["ui/trapper"] = {
            wrap = function(_, fn) fn() end,
            dismissableRunInSubprocess = function(_, fn, info_widget)
                -- Match real KOReader Trapper behavior: a widget table must already be shown via UIManager:show!
                if type(info_widget) == "table" then
                    assert.is_true(shown_set[info_widget] == true,
                        "Widget passed to Trapper:dismissableRunInSubprocess must be shown via UIManager:show first")
                end
                local orig_set_text = info_widget and info_widget.setText
                if info_widget and type(orig_set_text) == "function" then
                    info_widget.setText = function(this, txt)
                        toast_texts[#toast_texts + 1] = txt
                        return orig_set_text(this, txt)
                    end
                end
                -- Simulate periodic UIManager timer ticks while downloading
                if #scheduled_polls > 0 then
                    current_file_size = 8 * 1024 * 1024 -- ~18% of 44 MB, 40% of 20 MB
                    scheduled_polls[#scheduled_polls]()
                    current_file_size = 24 * 1024 * 1024 -- ~54% of 44 MB
                    scheduled_polls[#scheduled_polls]()
                end
                if cancel_stage1 then
                    return false, nil
                end
                local single_result = fn()
                return true, single_result
            end,
        }

        local ok, err = pcall(function()
            local ZhDictWindow = dofile("zhdict_ui.lua")
            local l10n_fn = dofile("zhdict_l10n.lua")

            local tmp_status = os.tmpname()
            os.remove(tmp_status)
            local tmp_pid = tmp_status .. ".pid"

            local installed_dicts = {}
            local item = {
                id = "moedict",
                folder = "moedict",
                stem = "moedict",
                bookname = "教育部重編國語辭典修訂本（萌典）",
                title_i18n = { zh_TW = "教育部重編國語辭典修訂本", en = "MOE Revised Dictionary" },
                version = "2015_20260929",
                zip_size_bytes = 44 * 1024 * 1024,
                url = "https://example.invalid/moedict.zip",
            }
            local staged_mgr = {
                koreader_dict_dir = "/tmp/fake_dict_dir",
                formatSize = DictMgr.formatSize,
                localizedManifestField = DictMgr.localizedManifestField,
                get_free_space_bytes = function() return free_bytes_override end,
                scan = function() return {} end,
                getFileSize = function() return current_file_size end,
                prepareOfficialDownload = function(_, it)
                    stages_called[#stages_called + 1] = "prepare"
                    return true, {
                        id = it.id,
                        zip_path = "/tmp/fake.part",
                        status_file = tmp_status,
                        pid_file = tmp_pid,
                    }
                end,
                downloadOfficialArchive = function()
                    stages_called[#stages_called + 1] = "download"
                    return true, 44 * 1024 * 1024
                end,
                verifyOfficialArchive = function()
                    stages_called[#stages_called + 1] = "verify"
                    return true, nil
                end,
                extractAndInstallOfficialArchive = function(_, sess)
                    stages_called[#stages_called + 1] = "extract"
                    installed_dicts = { item.bookname }
                    return true, { id = sess.id, bookname = item.bookname }
                end,
                cleanupOfficialSession = function()
                    cleanup_calls = cleanup_calls + 1
                end,
                cleanupDownloadTmp = function()
                    cleanup_calls = cleanup_calls + 1
                end,
            }
            local win = ZhDictWindow:new{
                plugin_dir = ".",
                converter = { buildQueryWords = function(_, q) return { q } end },
                backend = {
                    listDictionaries = function() return installed_dicts end,
                    clearCache = function() end,
                    lookup = function() return {} end,
                },
                history = { list = function() return {} end },
                favorites = { list = function() return {} end },
                dict_mgr = staged_mgr,
                get_options = function() return { ui_lang = "zh_TW", disabled_dicts = {} } end,
                toggle_option = function() end,
                set_option = function() end,
                l10n = l10n_fn,
            }

            -- Disk-space pre-check blocks download before entering Trapper
            free_bytes_override = 1024 * 1024
            win:startOfficialDictDownload(item)
            assert.are.equal(0, #next_ticks, "insufficient disk space must block download")
            assert.are.equal(0, #stages_called)
            assert(#shown_widgets >= 1 and shown_widgets[#shown_widgets].text:find("儲存空間不足", 1, true),
                "insufficient disk space must notify user")
            free_bytes_override = 1024 * 1024 * 1024
            shown_widgets = {}

            -- Full single-subprocess success path with in-place Progress.Toast updates
            win:startOfficialDictDownload(item)
            assert.are.equal(1, #next_ticks)
            next_ticks[1]()
            next_ticks = {}

            assert.are.equal(4, #stages_called)
            assert.are.equal("prepare", stages_called[1])
            assert.are.equal("download", stages_called[2])
            assert.are.equal("verify", stages_called[3])
            assert.are.equal("extract", stages_called[4])
            assert.are.equal(2, #toast_texts, "Progress.Toast polling must update toast in place")
            assert(toast_texts[1]:find("18%", 1, true), "first update should show 18%, got: " .. tostring(toast_texts[1]))
            assert(toast_texts[2]:find("54%", 1, true), "second update should show 54%, got: " .. tostring(toast_texts[2]))
            assert.is_true(unscheduled_count >= 1, "progress poll timer must be unscheduled after download")
            assert.are.equal(1, #installed_dicts)

            -- Cancel aborts download/verify/extract, cleans tmp, and notifies cancelled
            toast_texts = {}
            stages_called = {}
            scheduled_polls = {}
            shown_widgets = {}
            cleanup_calls = 0
            cancel_stage1 = true

            win:startOfficialDictDownload(item, { return_to_details = true })
            assert.are.equal(1, #next_ticks)
            next_ticks[1]()
            next_ticks = {}

            assert.are.equal(1, #stages_called, "cancelled subprocess must not run download, verify, or extract")
            assert.are.equal("prepare", stages_called[1])
            assert.is_true(cleanup_calls >= 1, "cancelled download must clean temporary files")
            assert.are.equal(l10n_fn("Download cancelled."), shown_widgets[#shown_widgets].text)

            -- Curated (multilingual) single-subprocess download with live MB/% progress + auto-rescan
            toast_texts = {}
            stages_called = {}
            scheduled_polls = {}
            shown_widgets = {}
            cancel_stage1 = false
            current_file_size = 0
            local curated_total_bytes = 20 * 1024 * 1024
            staged_mgr.readNumberFile = function() return curated_total_bytes end
            staged_mgr.prepareCuratedDownload = function(_, raw)
                stages_called[#stages_called + 1] = "curated_prepare"
                return true, {
                    name = raw.name,
                    archive_path = "/tmp/c.tar.gz",
                    total_size_path = "/tmp/c.total",
                    status_file = tmp_status,
                    pid_file = tmp_pid,
                }
            end
            staged_mgr.downloadCuratedArchive = function()
                stages_called[#stages_called + 1] = "curated_download"
                return true, curated_total_bytes
            end
            staged_mgr.extractAndInstallCuratedArchive = function(_, sess)
                stages_called[#stages_called + 1] = "curated_extract"
                installed_dicts = { "WordNet" }
                return true, { name = sess.name, dir = "/tmp/dict/wordnet" }
            end
            win:startCuratedDictDownload({
                name = "WordNet",
                raw = { name = "WordNet", url = "http://build.koreader.rocks/download/dict/wordnet.tar.gz" },
            })
            assert.are.equal(1, #next_ticks)
            next_ticks[1]()
            next_ticks = {}

            assert.are.equal(3, #stages_called)
            assert.are.equal("curated_prepare", stages_called[1])
            assert.are.equal("curated_download", stages_called[2])
            assert.are.equal("curated_extract", stages_called[3])
            assert.are.equal(2, #toast_texts, "Curated Progress.Toast must update in place")
            assert(toast_texts[1]:find("40%", 1, true), "8 MB / 20 MB should report 40%")
            assert.are.equal(l10n_fn("Start searching"), shown_widgets[#shown_widgets].ok_text)

            os.remove(tmp_status)
            os.remove(tmp_pid)

            -- Installed tab pagination with many dictionaries (e.g. 9 dicts) spans 2 pages with Prev/Next footer
            local many_installed = {}
            for i = 1, 9 do
                many_installed[i] = string.format("InstalledDict-%02d", i)
            end
            win.backend = {
                listDictionaries = function() return many_installed end,
                clearCache = function() end,
                lookup = function() return {} end,
            }
            win:openDictionaryPicker()
            local inst_p1 = win.last_dict_mgr_state
            assert.are.equal("installed", inst_p1.tab)
            assert.is_true(inst_p1.installed_total_pages >= 2, "9 installed dicts must paginate across >=2 pages")
            assert.are.equal(1, inst_p1.installed_page)
            assert.is_true(#inst_p1.installed_cards < 9, "page 1 must show a bounded slice of dicts")
            local inst_footer = win.last_footer_buttons[1]
            assert.are.equal(string.format("1 / %d", inst_p1.installed_total_pages), inst_footer[2].text)
            assert.is_true(inst_footer[3].enabled, "Next page button must be enabled on page 1")

            inst_footer[3].callback()
            local inst_p2 = win.last_dict_mgr_state
            assert.are.equal(2, inst_p2.installed_page)
            assert.are.equal(9 - #inst_p1.installed_cards, #inst_p2.installed_cards)
            assert.are.equal("InstalledDict-09", inst_p2.installed_cards[#inst_p2.installed_cards].dict_name)

            -- Quick dictionary switch must scan disk at most once (no O(N log N) scan storm)
            local scan_count = 0
            win._dictionary_scan_cache = nil
            win.dict_mgr.scan = function()
                scan_count = scan_count + 1
                local entries = {}
                for i = 1, 9 do
                    entries[i] = { name = many_installed[i], stem = "d" .. i, is_builtin = false }
                end
                return entries
            end
            win.get_options = function()
                return { ui_lang = "zh_TW", disabled_dicts = {}, catalog_aliases = { d1 = "Alias One" } }
            end
            win:openDictQuickSwitch()
            assert.are.equal(1, scan_count, "openDictQuickSwitch must cache scan results and scan at most once")
            win:openDictQuickSwitch()
            assert.are.equal(1, scan_count, "repeated quick switches must reuse cached scan results")

            -- Rounded pill button inner width must fit strictly inside border + horizontal padding
            local pill = win:buildChoicePill("下載", { width = 118, bordersize = 2 }, win:getFontSizes(), win:getUiFaceName(), function() end)
            local inner_btn = pill[1]
            assert.is_true(inner_btn.width + (pill.bordersize + pill.padding_left) * 2 <= pill.width,
                "pill inner Button must never overflow outer rounded FrameContainer border")

            -- Custom UI font validation must be cached across repeated getUiFace calls
            local font_exists_calls = 0
            win.fonts = {
                fileExists = function()
                    font_exists_calls = font_exists_calls + 1
                    return true
                end,
            }
            win.get_options = function() return { ui_font = "/fake/custom.ttf" } end
            win._validated_font_cache = nil
            win:getUiFace(18)
            win:getUiFace(20)
            win:getUiFace(24)
            assert.are.equal(1, font_exists_calls, "custom UI font existence check must be cached across getUiFace calls")

            -- Curated alias matching works even when archive name, .ifo stem, and .ifo bookname differ,
            -- and also matches dictionaries downloaded directly inside KOReader's own menu
            local alias_store = {}
            win.get_options = function() return alias_store end
            win.set_option = function(k, v) alias_store[k] = v end
            win.dict_mgr.lookupCatalogTitle = DictMgr.lookupCatalogTitle
            win.curated_catalog_override = {
                {
                    name = "FreeDict English-Chinese",
                    url = "https://example.invalid/freedict-eng-zho-0.3.tar.xz",
                },
                {
                    name = "GNU Collaborative International Dictionary of English",
                    url = "http://build.koreader.rocks/download/dict/gcide.tar.gz",
                },
            }
            win:rememberCatalogAlias(win.curated_catalog_override[1], {
                folder = "freedict-eng-zho-0_3",
                stems = { "eng-zho" },
                booknames = { "English-Chinese FreeDict Dictionary" },
            })
            local scanned_mixed = {
                {
                    name = "English-Chinese FreeDict Dictionary",
                    stem = "eng-zho",
                    dir = "/mnt/us/koreader/data/dict/freedict-eng-zho-0_3",
                    is_builtin = false,
                },
                {
                    name = "gcide_raw",
                    stem = "gcide",
                    dir = "/mnt/us/koreader/data/dict/GNU Collaborative International Dictionary of English",
                    is_builtin = false,
                },
            }
            assert.are.equal("FreeDict English-Chinese",
                win:catalogAliasFor("English-Chinese FreeDict Dictionary", scanned_mixed))
            assert.are.equal("GNU Collaborative International Dictionary of English",
                win:catalogAliasFor("gcide_raw", scanned_mixed))

            -- Rounded border integrity: inner buttons inside rounded FrameContainers must clear
            -- their opaque white background and keep non-zero padding so corners are never chopped.
            assert.is_nil(inner_btn.frame.background,
                "buildChoicePill inner Button must clear opaque frame.background")

            -- Transparent buttons must use symmetric widgetInvert instead of widgetRepaint
            -- so e-ink tap feedback never leaves black text on a black rectangle.
            inner_btn.frame.dimen = { x = 10, y = 20, w = 100, h = 40 }
            inner_btn.enabled = true
            local target_um = package.loaded["ui/uimanager"]
            local orig_invert = target_um.widgetInvert
            local orig_repaint = target_um.widgetRepaint
            local invert_calls, repaint_calls = 0, 0
            target_um.widgetInvert = function() invert_calls = invert_calls + 1 end
            target_um.widgetRepaint = function() repaint_calls = repaint_calls + 1 end
            inner_btn:_doFeedbackHighlight()
            assert.is_true(inner_btn.frame.invert)
            assert.are.equal(1, invert_calls)
            assert.are.equal(0, repaint_calls)
            inner_btn:_undoFeedbackHighlight(false)
            assert.is_false(inner_btn.frame.invert)
            assert.are.equal(2, invert_calls)
            assert.are.equal(0, repaint_calls)
            target_um.widgetInvert = orig_invert
            target_um.widgetRepaint = orig_repaint

            win.backend = {
                listDictionaries = function() return { "Sample" } end,
                clearCache = function() end,
                lookup = function() return {} end,
            }
            win.view_mode = "home"
            win:buildHomeBody(1072, 1200)
            assert(win.last_dict_switch_widget ~= nil)
            assert.is_nil(win.last_dict_switch_widget[1].frame.background,
                "Home dict_switch inner Button must clear opaque frame.background")

            win.view_mode = "result"
            win.current_query = "圖書館"
            win.nav_stack = { { current_query = "前詞" } }
            win.favorites = { contains = function() return false end, list = function() return {} end }
            win:buildTopSearchBar(1072, win:getFontSizes(), win:getUiFaceName())
            assert.are.equal(2, #win.last_top_action_cards, "result top bar should expose back and star cards")
            for i = 1, #win.last_top_action_cards do
                local card = win.last_top_action_cards[i]
                local btn = card[1]
                assert.is_nil(btn.frame.background, "top action card Button must clear opaque frame.background")
                assert.is_true((card.padding_left or 0) > 0 and (card.padding_top or 0) > 0,
                    "top action card must keep positive padding inside rounded border")
                assert.is_true(btn.width + (card.bordersize + card.padding_left) * 2 <= card.width,
                    "top action Button must fit strictly inside rounded card border + padding")
            end

            for _, ui_file in ipairs({ "zhdict_ui.lua", "zhdict_ui_dictmgr.lua", "zhdict_ui_settings.lua" }) do
                local ui_fh = assert(io.open(ui_file, "rb"))
                local ui_src = ui_fh:read("*a")
                ui_fh:close()
                assert.is_nil(ui_src:match("makeCard%([^)]*padding%s*=%s*0%s*[,}]"),
                    "no makeCard wrapping a Button or ButtonTable should use padding = 0 in " .. ui_file)
            end
        end)

        package.loaded["ui/uimanager"] = prev_uimanager
        package.loaded["ui/network/manager"] = prev_net
        package.loaded["ui/trapper"] = prev_trapper
        package.loaded["ui/widget/notification"] = prev_notif
        if not ok then
            error(err)
        end
    end)

    it("lists local .ifo dicts without spawning sdcv --list-dicts and routes single-dict lookups to leaf subdir", function()
        local tmp_name = os.tmpname()
        os.remove(tmp_name)
        local tmp = ".zhdict_perf_sdcv_" .. (tmp_name:match("([^/]+)$") or tostring(os.time()))
        os.execute("rm -rf '" .. tmp .. "' && mkdir -p '" .. tmp .. "/dict_a' '" .. tmp .. "/dict_b'")
        local ok, err = pcall(function()
            local fa = assert(io.open(tmp .. "/dict_a/a.ifo", "wb"))
            fa:write("StarDict's dict ifo file\nbookname=DictA\n")
            fa:close()
            local fb = assert(io.open(tmp .. "/dict_b/b.ifo", "wb"))
            fb:write("StarDict's dict ifo file\nbookname=DictB\n")
            fb:close()

            local shQuote = function(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
            local cmdOut = function(c)
                local p = assert(io.popen(c, "r"))
                local o = p:read("*a")
                p:close()
                return o
            end
            local lfs_stub = {
                attributes = function(p, f)
                    if f == "mode" then
                        return cmdOut("if test -d " .. shQuote(p) .. "; then printf directory; elif test -f " .. shQuote(p) .. "; then printf file; fi"):match("^%S+$")
                    end
                    return nil
                end,
                dir = function(p)
                    local h = io.popen("ls -A " .. shQuote(p) .. " 2>/dev/null", "r")
                    local list = {}
                    if h then for line in h:lines() do list[#list + 1] = line end h:close() end
                    local idx = 0
                    return function() idx = idx + 1 return list[idx] end
                end,
            }

            local cmds = {}
            local backend = SdcvBackend:new{
                sdcv_bin = "sdcv",
                data_dirs = { tmp },
                lfs = lfs_stub,
                json_decode = fakeJsonDecode,
                runner = function(cmd)
                    cmds[#cmds + 1] = cmd
                    return '[{"dict":"DictA","word":"test","definition":"ok"}]'
                end,
            }
            local list = backend:listDictionaries(true)
            assert.are.equal(2, #list)
            assert.are.equal(0, #cmds, "listDictionaries must not spawn sdcv --list-dicts when .ifo files are found via lfs")

            local res = backend:lookupWords({ "test" }, { exact = true, enabled_dicts = { "DictA" } })
            assert.are.equal(1, #res)
            assert.are.equal(1, #cmds)
            assert(cmds[1]:find("--data-dir '" .. tmp .. "/dict_a'", 1, true),
                "single-dictionary lookup must route --data-dir directly to the dictionary's own subfolder: " .. cmds[1])
        end)
        os.execute("rm -rf '" .. tmp .. "'")
        if not ok then error(err) end
    end)

    it("exports and removes Android BOOX/HyRead native StarDict copies with optional .dict.dz unpacking", function()
        local tmp_name = os.tmpname()
        os.remove(tmp_name)
        local cwd_pipe = assert(io.popen("pwd", "r"))
        local cwd = (cwd_pipe:read("*l") or "."):gsub("/+$", "")
        cwd_pipe:close()
        local tmp = cwd .. "/.zhdict_native_android_" .. (tmp_name:match("([^/]+)$") or tostring(os.time()))
        os.execute("rm -rf '" .. tmp .. "' && mkdir -p '" .. tmp .. "/koreader/data/dict/moedict-mini' '"
            .. tmp .. "/boox_dicts' '" .. tmp .. "/hyread_dict'")

        local ok, err = pcall(function()
            local src_dir = tmp .. "/koreader/data/dict/moedict-mini"
            local ifo = assert(io.open(src_dir .. "/moedict_mini.ifo", "wb"))
            ifo:write("StarDict's dict ifo file\nversion=2.4.2\nwordcount=1\nidxfilesize=10\nbookname=國語小字典\n")
            ifo:close()
            local idx = assert(io.open(src_dir .. "/moedict_mini.idx", "wb"))
            idx:write("idx-bytes")
            idx:close()
            local raw_body = "<div>臺灣字典內容測試</div>"
            local raw_tmp = src_dir .. "/plain.tmp"
            local rf = assert(io.open(raw_tmp, "wb"))
            rf:write(raw_body)
            rf:close()
            assert(os.execute("gzip -c '" .. raw_tmp .. "' > '" .. src_dir .. "/moedict_mini.dict.dz'"))
            os.remove(raw_tmp)
            local odt = assert(io.open(src_dir .. "/MOE_USAGE_INSTRUCTIONS.odt", "wb"))
            odt:write("MOE-ODT")
            odt:close()

            local shQuote = function(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
            local cmdOut = function(c)
                local p = assert(io.popen(c, "r"))
                local o = p:read("*a")
                p:close()
                return o
            end
            local lfs_stub = {
                attributes = function(p, f)
                    if f == "mode" then
                        return cmdOut("if test -d " .. shQuote(p) .. "; then printf directory; elif test -f " .. shQuote(p) .. "; then printf file; fi"):match("^%S+$")
                    elseif f == "size" then
                        return tonumber(cmdOut("wc -c < " .. shQuote(p) .. " 2>/dev/null"))
                    end
                    return nil
                end,
                symlinkattributes = function(p, f)
                    if f == "mode" then
                        return cmdOut("if test -L " .. shQuote(p) .. "; then printf link; elif test -d " .. shQuote(p) .. "; then printf directory; elif test -f " .. shQuote(p) .. "; then printf file; fi"):match("^%S+$")
                    end
                    return nil
                end,
                mkdir = function(p)
                    local rc = os.execute("mkdir -p " .. shQuote(p))
                    return rc == 0 or rc == true
                end,
                rmdir = function(p)
                    local rc = os.execute("rmdir " .. shQuote(p) .. " 2>/dev/null")
                    return rc == 0 or rc == true
                end,
                dir = function(p)
                    local h = io.popen("ls -A " .. shQuote(p) .. " 2>/dev/null", "r")
                    local list = {}
                    if h then for line in h:lines() do list[#list + 1] = line end h:close() end
                    local i = 0
                    return function() i = i + 1 return list[i] end
                end,
            }

            local android_dev = {
                isAndroid = function() return true end,
                isKobo = function() return false end,
            }
            local mgr = DictMgr:new{
                koreader_dict_dir = tmp .. "/koreader/data/dict",
                lfs = lfs_stub,
                device = android_dev,
                boox_dict_dir = tmp .. "/boox_dicts",
                hyread_dict_dir = tmp .. "/hyread_dict",
                android_brand_override = "boox",
            }

            assert.are.equal("android", mgr:getNativePlatform())
            local boox_target = mgr:resolveAndroidNativeTarget({ preset = "auto" })
            assert.are.equal("boox", boox_target.preset)
            assert.are.equal(tmp .. "/boox_dicts", boox_target.dir)

            local hyread_target = mgr:resolveAndroidNativeTarget({ preset = "hyread", unpack_dz = true })
            assert.are.equal("hyread", hyread_target.preset)
            assert.are.equal(tmp .. "/hyread_dict", hyread_target.dir)
            assert.is_true(hyread_target.unpack_dz)

            local scanned = mgr:scan()
            assert.are.equal(1, #scanned)
            local entry = scanned[1]

            -- Export to BOOX (keeps .dict.dz and MOE usage instructions)
            local ok_b, cnt_b, _, dst_b = mgr:exportToNativeAndroid(entry, boox_target.dir, { unpack_dz = false })
            assert.is_true(ok_b, tostring(cnt_b))
            assert.are.equal(tmp .. "/boox_dicts/moedict-mini", dst_b)
            assert.is_true(mgr:hasNativeAndroidExport(entry, boox_target.dir))
            local f_dz = io.open(dst_b .. "/moedict_mini.dict.dz", "rb")
            assert(f_dz ~= nil, "BOOX export should contain .dict.dz")
            f_dz:close()
            local f_odt = io.open(dst_b .. "/MOE_USAGE_INSTRUCTIONS.odt", "rb")
            assert(f_odt ~= nil, "BOOX export should preserve MOE_USAGE_INSTRUCTIONS.odt")
            f_odt:close()

            -- Export to HyRead with unpack_dz = true (decompresses .dict.dz -> .dict)
            local ok_h, cnt_h, _, dst_h = mgr:exportToNativeAndroid(entry, hyread_target.dir, { unpack_dz = true })
            assert.is_true(ok_h, tostring(cnt_h))
            assert.is_true(mgr:hasNativeAndroidExport(entry, hyread_target.dir))
            local f_plain = assert(io.open(dst_h .. "/moedict_mini.dict", "rb"))
            local unpacked_content = f_plain:read("*a")
            f_plain:close()
            assert.are.equal(raw_body, unpacked_content)
            assert.is_nil(io.open(dst_h .. "/moedict_mini.dict.dz", "rb"), "HyRead unpacked export should not leave .dict.dz")

            -- Reject symlink destination and reject exporting inside koreader_dict_dir
            assert(os.execute("ln -s '" .. tmp .. "/boox_dicts' '" .. tmp .. "/sym_dicts'"))
            local ok_sym, err_sym = mgr:exportToNativeAndroid(entry, tmp .. "/sym_dicts", {})
            assert.is_false(ok_sym)
            assert.are.equal("symlink_path", err_sym)
            local ok_in, err_in = mgr:exportToNativeAndroid(entry, tmp .. "/koreader/data/dict", {})
            assert.is_false(ok_in)
            assert.are.equal("unsafe_path", err_in)

            -- Remove BOOX export safely and verify original KOReader dictionary remains untouched
            local ok_rm, rm_cnt = mgr:removeNativeAndroidExport(entry, boox_target.dir)
            assert.is_true(ok_rm)
            assert.is_true(rm_cnt >= 3)
            assert.is_false(mgr:hasNativeAndroidExport(entry, boox_target.dir))
            local f_orig = io.open(src_dir .. "/moedict_mini.ifo", "rb")
            assert(f_orig ~= nil, "KOReader dictionary must remain untouched after removing native export")
            f_orig:close()
        end)

        os.execute("rm -rf '" .. tmp .. "'")
        if not ok then error(err) end
    end)

    it("parses Kobo manifest packages and installs, switches slot filename, and removes Kobo native dictionary", function()
        local tmp_name = os.tmpname()
        os.remove(tmp_name)
        local cwd_pipe = assert(io.popen("pwd", "r"))
        local cwd = (cwd_pipe:read("*l") or "."):gsub("/+$", "")
        cwd_pipe:close()
        local tmp = cwd .. "/.zhdict_native_kobo_" .. (tmp_name:match("([^/]+)$") or tostring(os.time()))
        os.execute("rm -rf '" .. tmp .. "' && mkdir -p '" .. tmp .. "/koreader/data/dict' '" .. tmp .. "/kobo_custom'")

        local ok, err = pcall(function()
            local fake_kobo_bytes = "PK\003\004mock-kobo-dicthtml-zip-content"
            local fake_kobo_sha = string.rep("a", 64)
            local manifest_json = [[{
              "schema_version": 1,
              "updated_at": "2026-10-01T00:00:00Z",
              "dictionaries": [
                {
                  "id": "moedict",
                  "dataset": "revised",
                  "folder": "moedict",
                  "stem": "moedict",
                  "bookname": "教育部重編國語辭典修訂本",
                  "version": "2015_20260929",
                  "order": 1,
                  "recommended": true,
                  "wordcount": 161182,
                  "zip_size_bytes": 100,
                  "zip_sha256": "]] .. string.rep("b", 64) .. [[",
                  "url": "https://example.invalid/moedict.zip",
                  "kobo": {
                    "format": "dicthtml",
                    "archive": "moedict-revised-2015_20260929-kobo.zip",
                    "url": "https://example.invalid/moedict-revised-2015_20260929-kobo.zip",
                    "zip_size_bytes": ]] .. tostring(#fake_kobo_bytes) .. [[,
                    "zip_sha256": "]] .. fake_kobo_sha .. [[",
                    "default_filename": "dicthtml-TW.zip"
                  }
                }
              ]
            }]]

            local decoded = {
                schema_version = 1,
                updated_at = "2026-10-01T00:00:00Z",
                dictionaries = {
                    {
                        id = "moedict",
                        dataset = "revised",
                        folder = "moedict",
                        stem = "moedict",
                        bookname = "教育部重編國語辭典修訂本",
                        version = "2015_20260929",
                        order = 1,
                        recommended = true,
                        wordcount = 161182,
                        zip_size_bytes = 100,
                        zip_sha256 = string.rep("b", 64),
                        url = "https://example.invalid/moedict.zip",
                        kobo = {
                            format = "dicthtml",
                            archive = "moedict-revised-2015_20260929-kobo.zip",
                            url = "https://example.invalid/moedict-revised-2015_20260929-kobo.zip",
                            zip_size_bytes = #fake_kobo_bytes,
                            zip_sha256 = fake_kobo_sha,
                            default_filename = "dicthtml-TW.zip",
                        },
                    },
                },
            }

            local parsed, parse_err = DictMgr.parseOfficialManifest(manifest_json, function() return decoded end)
            assert(parsed ~= nil, tostring(parse_err))
            assert.are.equal(1, #parsed.dictionaries)
            local item = parsed.dictionaries[1]
            assert(type(item.kobo) == "table")
            assert.are.equal("dicthtml-TW.zip", item.kobo.default_filename)
            assert.are.equal(fake_kobo_sha, item.kobo.zip_sha256)

            local shQuote = function(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
            local cmdOut = function(c)
                local p = assert(io.popen(c, "r"))
                local o = p:read("*a")
                p:close()
                return o
            end
            local lfs_stub = {
                attributes = function(p, f)
                    if f == "mode" then
                        return cmdOut("if test -d " .. shQuote(p) .. "; then printf directory; elif test -f " .. shQuote(p) .. "; then printf file; fi"):match("^%S+$")
                    elseif f == "size" then
                        return tonumber(cmdOut("wc -c < " .. shQuote(p) .. " 2>/dev/null"))
                    end
                    return nil
                end,
                symlinkattributes = function(p, f)
                    if f == "mode" then
                        return cmdOut("if test -L " .. shQuote(p) .. "; then printf link; elif test -d " .. shQuote(p) .. "; then printf directory; elif test -f " .. shQuote(p) .. "; then printf file; fi"):match("^%S+$")
                    end
                    return nil
                end,
                mkdir = function(p)
                    local rc = os.execute("mkdir -p " .. shQuote(p))
                    return rc == 0 or rc == true
                end,
                rmdir = function(p)
                    local rc = os.execute("rmdir " .. shQuote(p) .. " 2>/dev/null")
                    return rc == 0 or rc == true
                end,
                dir = function(p)
                    local h = io.popen("ls -A " .. shQuote(p) .. " 2>/dev/null", "r")
                    local list = {}
                    if h then for line in h:lines() do list[#list + 1] = line end h:close() end
                    local i = 0
                    return function() i = i + 1 return list[i] end
                end,
            }

            local kobo_dev = {
                isKobo = function() return true end,
                isAndroid = function() return false end,
            }
            local payload_to_serve = fake_kobo_bytes
            local sha_to_return = fake_kobo_sha
            local mgr = DictMgr:new{
                koreader_dict_dir = tmp .. "/koreader/data/dict",
                kobo_custom_dict_dir = tmp .. "/kobo_custom",
                kobo_font_dir = tmp .. "/fonts",
                builtin_font_dir = tmp .. "/bundled_fonts",
                lfs = lfs_stub,
                device = kobo_dev,
                http_request = function(_, opts)
                    local fh = assert(io.open(opts.dest_path, "wb"))
                    fh:write(payload_to_serve)
                    fh:close()
                    return true, #payload_to_serve
                end,
                sha256_file = function(path)
                    if path:match("NotoSansCJKtc%-Regular%.otf$") then
                        local fh = assert(io.open(path, "rb"))
                        local data = fh:read("*a")
                        fh:close()
                        if data == "test-font" then
                            return "dce08bd4fd91aa8aa76ed8fea4b694c2dfb8550f67871e326843212ddbeb88b4"
                        end
                        return string.rep("0", 64)
                    end
                    return sha_to_return
                end,
            }

            assert.are.equal("kobo", mgr:getNativePlatform())
            local st0 = mgr:getKoboNativeStatus(nil, "dicthtml-TW.zip")
            assert.is_false(st0.installed)

            -- Bad checksum must fail and leave custom-dict clean
            sha_to_return = string.rep("f", 64)
            local ok_bad, err_bad = mgr:installKoboNativeDict(item, "dicthtml-TW.zip")
            assert.is_false(ok_bad)
            assert.are.equal("checksum_mismatch", err_bad)

            -- Valid install to dicthtml-TW.zip
            sha_to_return = fake_kobo_sha
            local ok_i, res1 = mgr:installKoboNativeDict(item, "dicthtml-TW.zip")
            assert.is_true(ok_i, tostring(res1))
            assert.are.equal("dicthtml-TW.zip", res1.filename)
            assert.are.equal(tmp .. "/kobo_custom/dicthtml-TW.zip", res1.path)
            assert.is_nil(res1.zhuyin_font_status)

            local st1 = mgr:getKoboNativeStatus(res1, "dicthtml-TW.zip")
            assert.is_true(st1.installed)
            assert.is_false(st1.external_untracked)
            assert.are.equal("moedict", st1.meta.id)

            item.kobo.zhuyin_font = true
            local ok_missing, missing = mgr:installKoboNativeDict(item, "dicthtml-TW.zip")
            assert.is_true(ok_missing)
            assert.are.equal("missing", missing.zhuyin_font_status)
            assert(lfs_stub.mkdir(tmp .. "/bundled_fonts/noto"))
            local font_name = "NotoSansCJKtc-Regular.otf"
            local source_font = assert(io.open(tmp .. "/bundled_fonts/noto/" .. font_name, "wb"))
            source_font:write("test-font")
            source_font:close()

            -- Switch slot filename to dicthtml-zh.zip and ensure previous plugin-managed file is removed
            local ok_i2, res2 = mgr:installKoboNativeDict(item, "dicthtml-zh.zip", { previous_meta = res1 })
            assert.is_true(ok_i2, tostring(res2))
            assert.are.equal("dicthtml-zh.zip", res2.filename)
            assert.are.equal("copied", res2.zhuyin_font_status)
            assert.are.equal("present", mgr:ensureKoboZhuyinFont())
            local font_path = tmp .. "/fonts/" .. font_name
            local conflict = assert(io.open(font_path, "wb"))
            conflict:write("other-font")
            conflict:close()
            local prepared, session = mgr:prepareKoboNativeDownload(item, "dicthtml-zh.zip")
            assert.is_true(prepared)
            assert.is_true(mgr:downloadKoboNativeArchive(session))
            assert.is_true(mgr:verifyKoboNativeArchive(session))
            local ok_conflict, unchanged = mgr:installKoboNativeArchive(session)
            assert.is_true(ok_conflict)
            assert.are.equal("failed", unchanged.zhuyin_font_status)
            local existing = assert(io.open(font_path, "rb"))
            assert.are.equal("other-font", existing:read("*a"))
            existing:close()
            assert.is_nil(io.open(tmp .. "/kobo_custom/dicthtml-TW.zip", "rb"),
                "switching Kobo slot filename should remove previous plugin-managed file")
            local f_zh = io.open(tmp .. "/kobo_custom/dicthtml-zh.zip", "rb")
            assert(f_zh ~= nil)
            f_zh:close()

            -- Reject non-whitelisted filename removal
            local ok_inv, err_inv = mgr:removeKoboNativeDict("../evil.zip")
            assert.is_false(ok_inv)
            assert.are.equal("invalid_kobo_filename", err_inv)

            -- Remove cleanly
            local ok_rm, rm_n = mgr:removeKoboNativeDict("dicthtml-zh.zip")
            assert.is_true(ok_rm)
            assert.are.equal(1, rm_n)
            local st2 = mgr:getKoboNativeStatus(nil, "dicthtml-zh.zip")
            assert.is_false(st2.installed)

            -- Verify refreshKoreaderDictionaries calls reader_dictionary:refreshDictionaries()
            local refreshed = 0
            local win_probe = setmetatable({
                reader_dictionary = {
                    refreshDictionaries = function() refreshed = refreshed + 1 end,
                },
            }, { __index = ZhDictWindow })
            win_probe:refreshKoreaderDictionaries()
            assert.are.equal(1, refreshed, "refreshKoreaderDictionaries must invoke reader_dictionary:refreshDictionaries")
        end)

        os.execute("rm -rf '" .. tmp .. "'")
        if not ok then error(err) end
    end)

    it("guards Kobo against cold-starting Wi-Fi when offline while allowing online requests", function()
        local prev_net = package.loaded["ui/network/manager"]
        local prev_preload_net = package.preload["ui/network/manager"]

        local run_when_online_called = 0
        local shown_info = {}
        local wifi_on = false
        local is_online = false

        local stub_net = {
            isWifiOn = function() return wifi_on end,
            isOnline = function() return is_online end,
            runWhenOnline = function() run_when_online_called = run_when_online_called + 1 end,
        }
        package.loaded["ui/network/manager"] = stub_net
        package.preload["ui/network/manager"] = function() return stub_net end

        local ok, err = pcall(function()
            local kobo_dev = {
                isKobo = function() return true end,
                isAndroid = function() return false end,
            }
            local mgr = DictMgr:new{
                koreader_dict_dir = "/tmp",
                device = kobo_dev,
            }
            local opts_state = {
                direction = "both",
                display_script = "raw",
                variants = true,
                erhua = true,
                disabled_dicts = {},
                catalog_aliases = {},
                font_size = "medium",
                ui_lang = "en",
            }
            local win = ZhDictWindow:new{
                plugin_dir = ".",
                backend = { listDictionaries = function() return {} end, clearCache = function() end },
                dict_mgr = mgr,
                history = { list = function() return {} end },
                favorites = { list = function() return {} end, contains = function() return false end },
                get_options = function() return opts_state end,
                toggle_option = function() end,
                set_option = function() end,
                l10n = l10n,
            }
            win.showInfo = function(_, msg) shown_info[#shown_info + 1] = msg end

            -- Wi-Fi off on Kobo must NOT call runWhenOnline()
            wifi_on = false
            is_online = false
            win:openOfficialDownloads({ force_refresh = true })
            assert.are.equal(0, run_when_online_called, "Kobo must not call runWhenOnline when Wi-Fi is off")
            assert.are.equal("wifi_off", win.dict_mgr_fetch_err)
            assert(win.last_dict_mgr_state and type(win.last_dict_mgr_state.retry_callback) == "function",
                "Retry card must be rendered when Kobo Wi-Fi is off")
            assert(#shown_info >= 1 and shown_info[1]:find("Wi%-Fi is currently off", 1, false),
                "expected offline Wi-Fi guidance message, got: " .. tostring(shown_info[1]))

            -- Wi-Fi on and online proceeds via nextTick without calling runWhenOnline()
            wifi_on = true
            is_online = true
            local before_nt = #next_tick_callbacks
            local task_ran = false
            win:runWithNetwork(function() task_ran = true end)
            assert.are.equal(before_nt + 1, #next_tick_callbacks, "online Kobo should schedule task via nextTick")
            next_tick_callbacks[#next_tick_callbacks]()
            assert.is_true(task_ran, "online Kobo should run network task via nextTick")
            assert.are.equal(0, run_when_online_called)
        end)

        package.loaded["ui/network/manager"] = prev_net
        package.preload["ui/network/manager"] = prev_preload_net
        if not ok then error(err) end
    end)

    it("enforces archive entry count and uncompressed size limits in DictMgr extractors", function()
        local tmp_name = os.tmpname()
        os.remove(tmp_name)
        local tmp = ".zhdict_archive_bomb_" .. (tmp_name:match("([^/]+)$") or tostring(os.time()))
        os.execute("rm -rf '" .. tmp .. "' && mkdir -p '" .. tmp .. "/dict' '" .. tmp .. "/src'")

        local prev_arc = package.loaded["ffi/archiver"]
        local prev_pre_arc = package.preload["ffi/archiver"]
        local mock_entries = {}
        package.loaded["ffi/archiver"] = nil
        package.preload["ffi/archiver"] = function()
            return {
                Reader = {
                    new = function()
                        return {
                            open = function() return true end,
                            close = function() end,
                            iterate = function()
                                local i = 0
                                return function()
                                    i = i + 1
                                    return mock_entries[i]
                                end
                            end,
                            extractToPath = function() return true end,
                        }
                    end,
                },
            }
        end

        local ok, err = pcall(function()
            local shQuote = function(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end
            local lfs_stub = {
                attributes = function(p, f)
                    if f == "mode" then
                        local h = io.popen("if test -d " .. shQuote(p) .. "; then printf directory; elif test -f " .. shQuote(p) .. "; then printf file; fi", "r")
                        local o = h:read("*a"); h:close()
                        return o:match("^%S+$")
                    end
                    return nil
                end,
                symlinkattributes = function() return nil end,
                mkdir = function(p)
                    local rc = os.execute("mkdir -p " .. shQuote(p))
                    return rc == 0 or rc == true
                end,
                rmdir = function(p)
                    local rc = os.execute("rmdir " .. shQuote(p) .. " 2>/dev/null")
                    return rc == 0 or rc == true
                end,
                dir = function() return function() return nil end end,
            }

            local mgr = DictMgr:new{
                koreader_dict_dir = tmp .. "/dict",
                lfs = lfs_stub,
                max_archive_entries = 2,
                max_archive_bytes = 1000,
            }

            -- Too many entries in official extractor
            mock_entries = {
                { path = "d/a.ifo", mode = "file", size = 10 },
                { path = "d/a.idx", mode = "file", size = 10 },
                { path = "d/a.dict", mode = "file", size = 10 },
            }
            local ok1, err1 = mgr:extractZipSafely(tmp .. "/fake.zip", tmp .. "/dict/d", "d")
            assert.is_false(ok1)
            assert.are.equal("archive_too_many_entries", err1)

            -- Uncompressed size exceeds limit in official extractor
            mock_entries = {
                { path = "d/a.ifo", mode = "file", size = 600 },
                { path = "d/a.idx", mode = "file", size = 600 },
            }
            local ok2, err2 = mgr:extractZipSafely(tmp .. "/fake.zip", tmp .. "/dict/d", "d")
            assert.is_false(ok2)
            assert.are.equal("archive_too_large", err2)

            -- Curated extractor also rejects too many entries and oversize archives
            mock_entries = {
                { path = "a.ifo", mode = "file", size = 10 },
                { path = "a.idx", mode = "file", size = 10 },
                { path = "a.dict", mode = "file", size = 10 },
            }
            local ok3, err3 = mgr:extractAndInstallCuratedArchive({
                archive_path = tmp .. "/fake.tar.gz",
                stage_dir = tmp .. "/stage1",
                target_dir = tmp .. "/dict/curated1",
                session_dir = tmp .. "/dict/.tmp1",
            })
            assert.is_false(ok3)
            assert.are.equal("archive_too_many_entries", err3)

            mock_entries = {
                { path = "a.ifo", mode = "file", size = 1500 },
            }
            local ok4, err4 = mgr:extractAndInstallCuratedArchive({
                archive_path = tmp .. "/fake.tar.gz",
                stage_dir = tmp .. "/stage2",
                target_dir = tmp .. "/dict/curated2",
                session_dir = tmp .. "/dict/.tmp2",
            })
            assert.is_false(ok4)
            assert.are.equal("archive_too_large", err4)
        end)

        package.loaded["ffi/archiver"] = prev_arc
        package.preload["ffi/archiver"] = prev_pre_arc
        os.execute("rm -rf '" .. tmp .. "'")
        if not ok then error(err) end
    end)
end)

describe("zhdict CREngine vertical layout (koreader-tw)", function()
    local CreVertical = dofile(root_dir .. "/zhdict_cre_vertical.lua")

    local function makeFakeCre(opts)
        opts = opts or {}
        local calls = {
            closed = 0,
            read_defaults = 0,
            save_defaults = 0,
            preferred_bias = 0,
            registered = {},
            int_props = {},
            str_props = {},
            header_info = nil,
            view_mode = nil,
            visible_pages = nil,
            interline = nil,
            pages = opts.pages or 3,
            cur_page = 1,
            loaded_path = nil,
            loaded_html = nil,
            links = opts.links or {},
            page_links = opts.page_links or {},
            link_for_text_selection = nil,
            drawn_pages = {},
        }
        local faces = opts.faces or { "DejaVu Sans", "Noto Serif CJK TC", "CustomFont" }
        local face_files = opts.face_files or {
            ["DejaVu Sans"] = "/fonts/DejaVuSans.ttf",
            ["Noto Serif CJK TC"] = "/fonts/NotoSerifCJKtc.otf",
            ["CustomFont"] = "/mnt/us/fonts/CustomVertical.otf",
        }
        local cre = {
            newDocView = function(w, h, mode)
                calls.view_mode = mode
                local doc = {
                    _w = w,
                    _h = h,
                    _mode = mode,
                    setHeaderInfo = function(_, info) calls.header_info = info end,
                    setVisiblePageCount = function(_, count, sane) calls.visible_pages = { count, sane } end,
                    setDefaultInterlineSpace = function(_, pct) calls.interline = pct end,
                    setIntProperty = function(_, k, v) calls.int_props[k] = v end,
                    setStringProperty = function(_, k, v) calls.str_props[k] = v end,
                    setFontFace = function(_, f) calls.font_face = f end,
                    setFontSize = function(_, s) calls.font_size = s end,
                    setBackgroundColor = function(_, c) calls.bg_color = c end,
                    setPageMargins = function(_, l, t, r, b) calls.margins = { l, t, r, b } end,
                    setStyleSheet = function(_, _, css) calls.css = css end,
                    readDefaults = function() calls.read_defaults = calls.read_defaults + 1 end,
                    saveDefaults = function() calls.save_defaults = calls.save_defaults + 1 end,
                    loadDocument = function(_, path)
                        calls.loaded_path = path
                        local fh = io.open(path, "rb")
                        if fh then
                            calls.loaded_html = fh:read("*a")
                            fh:close()
                        end
                        return opts.load_ok ~= false
                    end,
                    renderDocument = function() calls.rendered = true end,
                    getPages = function() return calls.pages end,
                    gotoPage = function(_, p) calls.cur_page = p end,
                    drawCurrentPage = function()
                        calls.drawn_pages[#calls.drawn_pages + 1] = calls.cur_page
                    end,
                    getLinkFromPosition = function(_, x, y, for_text_selection)
                        calls.link_for_text_selection = for_text_selection
                        for i = 1, #calls.links do
                            local lk = calls.links[i]
                            if x >= lk.x0 and x <= lk.x1 and y >= lk.y0 and y <= lk.y1 then
                                return lk.href
                            end
                        end
                        return ""
                    end,
                    getPageLinks = function()
                        return calls.page_links
                    end,
                    close = function() calls.closed = calls.closed + 1 end,
                }
                if opts.vertical then
                    doc.getPageWritingMode = function() return "vertical-rl" end
                    doc.isVerticalAtScreenPoint = function() return true end
                end
                return doc
            end,
            getFontFaces = function() return faces end,
            getFontFaceFilenameAndFaceIndex = function(face)
                local f = face_files[face]
                if f then
                    return f, 0
                end
                return nil
            end,
            registerFont = function(path)
                calls.registered[#calls.registered + 1] = path
                if opts.on_register then
                    opts.on_register(path, faces, face_files)
                end
            end,
            setAsPreferredFontWithBias = function()
                calls.preferred_bias = calls.preferred_bias + 1
            end,
        }
        return cre, calls
    end

    it("detects vertical capability on koreader-tw vs vanilla KOReader and closes probe doc", function()
        CreVertical.resetCache()
        local vanilla_cre, vanilla_calls = makeFakeCre{ vertical = false }
        assert.is_false(CreVertical.isSupported{ cre = vanilla_cre })
        assert.are.equal(1, vanilla_calls.closed)

        local tw_cre, tw_calls = makeFakeCre{ vertical = true }
        assert.is_true(CreVertical.isSupported{ cre = tw_cre })
        assert.are.equal(1, tw_calls.closed)

        -- Vanilla KOReader fast pre-check: skips CreDocument:engineInit() completely.
        CreVertical.resetCache()
        local prev_cre_doc = package.loaded["document/credocument"]
        local engine_init_calls = 0
        package.loaded["document/credocument"] = {
            engineInit = function()
                engine_init_calls = engine_init_calls + 1
                return tw_cre
            end,
        }
        local ok_pre, err_pre = pcall(function()
            assert.is_false(CreVertical.isSupported())
            assert.are.equal(0, engine_init_calls, "vanilla KOReader must not trigger CreDocument:engineInit()")
        end)
        package.loaded["document/credocument"] = prev_cre_doc
        CreVertical.resetCache()
        if not ok_pre then error(err_pre) end
    end)

    it("resolves custom font path and CJK fallback without mutating global font biases", function()
        CreVertical.resetCache()
        local cre, calls = makeFakeCre{ vertical = true }
        assert.are.equal("CustomFont", CreVertical.resolveFontFace(cre, "/mnt/us/fonts/CustomVertical.otf"))
        assert.are.equal(0, calls.preferred_bias)

        local registered_ok = false
        local cre2, calls2 = makeFakeCre{
            vertical = true,
            faces = { "DejaVu Sans", "Noto Sans CJK TC" },
            face_files = {
                ["DejaVu Sans"] = "/fonts/DejaVuSans.ttf",
                ["Noto Sans CJK TC"] = "/fonts/NotoSansCJKtc.otf",
            },
            on_register = function(path, f_list, f_map)
                if path == "/mnt/us/fonts/Extra.otf" then
                    registered_ok = true
                    f_list[#f_list + 1] = "ExtraFace"
                    f_map["ExtraFace"] = path
                end
            end,
        }
        assert.are.equal("ExtraFace", CreVertical.resolveFontFace(cre2, "/mnt/us/fonts/Extra.otf"))
        assert.is_true(registered_ok)
        assert.are.equal(0, calls2.preferred_bias)

        assert.are.equal("Noto Sans CJK TC", CreVertical.resolveFontFace(cre2, "/nonexistent/font.ttf"))
    end)

    it("isolates CRE view settings, handles RTL tap/swipe/link navigation, and cleans up on free", function()
        CreVertical.resetCache()
        local tmp_html = os.tmpname() .. ".html"
        local cre, calls = makeFakeCre{
            vertical = true,
            pages = 3,
            links = { { x0 = 100, y0 = 100, x1 = 180, y1 = 140, href = "zhdict:%E6%B8%AC%E8%A9%A6" } },
        }
        local tapped_href = nil
        local bb_freed = 0
        local w = CreVertical.newWidget{
            cre = cre,
            tmp_path = tmp_html,
            html_body = '<h2>試</h2><div class="moe-field"><b>解釋：</b><a href="zhdict:%E6%B8%AC%E8%A9%A6">測試</a></div>',
            css = SdcvBackend.VERTICAL_CSS,
            font_size = 24,
            body_font_path = "/mnt/us/fonts/CustomVertical.otf",
            width = 600,
            height = 800,
            blitbuffer_factory = function(bw, bh)
                return {
                    w = bw,
                    h = bh,
                    free = function() bb_freed = bb_freed + 1 end,
                }
            end,
            html_link_tapped_callback = function(href) tapped_href = href end,
        }

        assert.are.equal(1, calls.view_mode, "CREngine must use PAGE_VIEW_MODE (1), not SCROLL_VIEW_MODE (0)")
        assert.are.equal(1, calls.visible_pages and calls.visible_pages[1])
        assert.is_false(calls.visible_pages and calls.visible_pages[2])
        assert.are.equal(100, calls.interline)
        assert.are.equal(0, calls.read_defaults)
        assert.are.equal(0, calls.save_defaults)
        assert.are.equal(0, calls.preferred_bias)
        assert.are.equal(0, calls.header_info)
        assert.are.equal(3, calls.int_props["font.kerning.mode"])
        assert.are.equal(104857600, calls.int_props["crengine.cache.filesize.min"])
        assert.are.equal("CustomFont", calls.font_face)
        assert.is_true(calls.loaded_html:find("writing%-mode: vertical%-rl") ~= nil)
        assert.is_true(calls.loaded_html:find("<body>", 1, true) ~= nil)
        assert.are.equal(3, w.total_pages)
        assert.are.equal(1, w.current_page)

        -- Link tap takes priority over page turn even inside left 35%,
        -- and uses forTextSelection = false to avoid horizontal-scan fallback.
        assert.is_true(w:onTapVertical(nil, { pos = { x = 120, y = 120 } }))
        assert.is_false(calls.link_for_text_selection, "getLinkFromPosition must pass forTextSelection = false")
        assert.are.equal("zhdict:%E6%B8%AC%E8%A9%A6", tapped_href)
        assert.are.equal(1, w.current_page)

        -- Tapping text area outside any link does NOT flip pages (prevents mis-taps near links).
        tapped_href = nil
        assert.is_false(w:onTapVertical(nil, { pos = { x = 50, y = 300 } }))
        assert.are.equal(1, w.current_page)
        assert.is_false(w:onTapVertical(nil, { pos = { x = 550, y = 300 } }))
        assert.are.equal(1, w.current_page)

        -- Bottom pagination bar taps: left third -> next page, right third -> prev page.
        assert.is_true(w:onTapVertical(nil, { pos = { x = 50, y = w._render_h + 10 } }))
        assert.are.equal(2, w.current_page)
        assert.is_true(w:onTapVertical(nil, { pos = { x = 550, y = w._render_h + 10 } }))
        assert.are.equal(1, w.current_page)

        -- RTL swipe: east -> next page, west -> prev page.
        assert.is_true(w:onSwipeVertical(nil, { direction = "east" }))
        assert.are.equal(2, w.current_page)
        assert.is_true(w:onSwipeVertical(nil, { direction = "west" }))
        assert.are.equal(1, w.current_page)

        -- Clean up buffer, doc, and temp file on free().
        w:free()
        assert.are.equal(1, bb_freed)
        assert.are.equal(1, calls.closed)
        local fh = io.open(tmp_html, "rb")
        assert.is_nil(fh, "temporary HTML file should be removed on free()")
    end)

    it("falls back to getPageLinks segment hit-testing with touch tolerance when getLinkFromPosition misses", function()
        CreVertical.resetCache()
        local tmp_html = os.tmpname() .. ".html"
        local cre, calls = makeFakeCre{
            vertical = true,
            pages = 2,
            links = {}, -- getLinkFromPosition always returns ""
            page_links = {
                {
                    -- Raw start_x/y..end_x/y without segments must be ignored in vertical-rl.
                    uri = "zhdict:%E9%8C%AF%E8%AA%A4",
                    start_x = 180,
                    start_y = 480,
                    end_x = 220,
                    end_y = 520,
                },
                {
                    uri = "zhdict:%E5%8F%83%E8%A6%8B",
                    segments = {
                        { x0 = 40, y0 = 100, x1 = 76, y1 = 220 },
                    },
                },
            },
        }
        local tapped = nil
        local w = CreVertical.newWidget{
            cre = cre,
            tmp_path = tmp_html,
            html_body = '<div class="moe-field"><b>解釋：</b><a href="zhdict:%E5%8F%83%E8%A6%8B">參見</a></div>',
            css = SdcvBackend.VERTICAL_CSS,
            font_size = 24,
            width = 600,
            height = 800,
            blitbuffer_factory = function(bw, bh)
                return { w = bw, h = bh, free = function() end }
            end,
            html_link_tapped_callback = function(href) tapped = href end,
        }

        -- Tap inside segment rectangle (also inside left 35% page-turn zone).
        assert.is_true(w:onTapVertical(nil, { pos = { x = 55, y = 150 } }))
        assert.is_false(calls.link_for_text_selection)
        assert.are.equal("zhdict:%E5%8F%83%E8%A6%8B", tapped)
        assert.are.equal(1, w.current_page)

        -- Tap near segment within 32px tolerance.
        tapped = nil
        assert.is_true(w:onTapVertical(nil, { pos = { x = 100, y = 150 } }))
        assert.are.equal("zhdict:%E5%8F%83%E8%A6%8B", tapped)
        assert.are.equal(1, w.current_page)

        -- Tap on raw-only link coords (without segments) and outside any segment does nothing.
        tapped = nil
        assert.is_false(w:onTapVertical(nil, { pos = { x = 200, y = 500 } }))
        assert.is_nil(tapped)
        assert.are.equal(1, w.current_page)

        w:free()
    end)

    it("skips ruby break opportunities only when skip_ruby_breaks is set", function()
        local entry = {
            word = "一",
            dict = "教育部國語小字典",
            definition = '<div class="moe-field"><b>解釋：</b><ruby>一<rt>ㄧ</rt></ruby><ruby>二<rt>ㄦˋ</rt></ruby></div>',
        }
        local horiz_html = SdcvBackend.formatEntryHtml(entry, "一", 1, 1)
        assert.is_true(horiz_html:find("zhdict%-rb", 1) ~= nil)
        local vert_html = SdcvBackend.formatEntryHtml(entry, "一", 1, 1, { skip_ruby_breaks = true })
        assert.is_nil(vert_html:find("zhdict%-rb", 1))
        assert.is_true(SdcvBackend.VERTICAL_CSS:find("writing%-mode: vertical%-rl") ~= nil)
        assert.is_true(SdcvBackend.VERTICAL_CSS:find("text%-combine%-upright: all") ~= nil)
        assert.is_true(SdcvBackend.VERTICAL_CSS:find("%.zhdict%-tone%-ruby rt") ~= nil)
        assert.is_true(SdcvBackend.VERTICAL_CSS:find("%.zhdict%-tcy { text%-combine%-upright: all; }") ~= nil)
        assert.is_true(SdcvBackend.VERTICAL_CSS:find("text%-combine%-upright: digits 2") ~= nil)
        assert.is_true(SdcvBackend.VERTICAL_CSS:find("orphans: 1") ~= nil)
        assert.is_true(SdcvBackend.VERTICAL_CSS:find("widows: 1") ~= nil)
        assert.is_true(SdcvBackend.VERTICAL_CSS:find("%.moe%-field%.zhdict%-ruby%-field") ~= nil)
        assert.is_true(SdcvBackend.VERTICAL_CSS:find("zhdict%-has%-ruby") ~= nil)
    end)

    it("wraps only the digits of 1-2 digit list markers in zhdict-tcy without touching decimals, 3-digit numbers, or attributes", function()
        local raw = '<div class="moe-field"><a href="zhdict:1.">1. 由各種線條</a><br/>12. 說明<br/>(1)第一<br/>3.14 100. v1.</div>'
        local doc_html = CreVertical.buildHtmlDocument(raw, SdcvBackend.VERTICAL_CSS)
        assert.is_true(doc_html:find('href="zhdict:1."', 1, true) ~= nil, "HTML attributes must not be rewritten")
        assert.is_true(doc_html:find('<span class="zhdict-tcy">1</span>. 由各種線條', 1, true) ~= nil)
        assert.is_true(doc_html:find('<span class="zhdict-tcy">12</span>. 說明', 1, true) ~= nil)
        assert.is_true(doc_html:find('(<span class="zhdict-tcy">1</span>)第一', 1, true) ~= nil)
        assert.is_true(doc_html:find('3.14 100. v1.', 1, true) ~= nil, "decimals, 3-digit numbers, and v1. must stay untouched")
    end)

    it("scopes ruby line-height to ruby fields, wraps upright Bopomofo tone marks safely, and avoids double-scaled bar font", function()
        -- When all <ruby> tags are inside .moe-field, only those fields get zhdict-ruby-field
        -- and <body> stays plain (keeping non-ruby header fields compact).
        local raw = '<div class="moe-field"><b>單字：</b>圖</div>'
            .. '<div class="moe-field" title="ˊˇˋ˙"><b>注音一式：</b>ㄊㄨˊ ㄕㄨ ㄍㄨㄢˇ ˙ㄉㄜ</div>'
            .. '<div class="moe-field"><b>解釋：</b><ruby>圖<rt>ㄊㄨˊ</rt></ruby> ˇˋ˙</div>'
        local doc_html = CreVertical.buildHtmlDocument(raw, SdcvBackend.VERTICAL_CSS)
        assert.is_true(doc_html:find("<body>", 1, true) ~= nil, "body should not get zhdict-has-ruby when all ruby is inside moe-field")
        assert.is_true(doc_html:find('<div class="moe-field"><b>單字：</b>圖</div>', 1, true) ~= nil)
        assert.is_true(doc_html:find('<div class="moe-field" title="ˊˇˋ˙"><b>注音一式：</b>', 1, true) ~= nil,
            "注音一式 field must not get zhdict-ruby-field")
        assert.is_true(doc_html:find('<div class="moe-field zhdict-ruby-field"><b>解釋：</b>', 1, true) ~= nil)
        assert.is_true(doc_html:find('title="ˊˇˋ˙"', 1, true) ~= nil, "HTML attributes must not be rewritten")
        assert.is_true(doc_html:find('ㄊ<ruby class="zhdict-tone-ruby">ㄨ<rt><span class="zhdict-bopomofo">ˊ</span></rt></ruby>', 1, true) ~= nil)
        assert.is_true(doc_html:find('ㄍㄨ<ruby class="zhdict-tone-ruby">ㄢ<rt><span class="zhdict-bopomofo">ˇ</span></rt></ruby>', 1, true) ~= nil)
        assert.is_true(doc_html:find('<span class="zhdict-bopomofo">˙</span>ㄉㄜ', 1, true) ~= nil,
            "neutral tone ˙ must stay upright above first symbol, not in tone ruby")
        assert.is_true(doc_html:find('<ruby>圖<rt>ㄊㄨ<span class="zhdict-bopomofo">ˊ</span></rt></ruby>', 1, true) ~= nil,
            "existing Hanzi ruby must not get nested ruby inside <rt>")
        assert.is_nil(doc_html:find('<span class="zhdict-bopomofo"><span class="zhdict-bopomofo">', 1, true),
            "tone marks must not be double-wrapped")
        assert.is_true(doc_html:find('<span class="zhdict-bopomofo">ˇ</span>', 1, true) ~= nil)
        assert.is_true(doc_html:find('<span class="zhdict-bopomofo">ˋ</span>', 1, true) ~= nil)
        assert.is_true(doc_html:find('<span class="zhdict-bopomofo">˙</span>', 1, true) ~= nil)

        -- When <ruby> appears outside .moe-field, <body> receives class="zhdict-has-ruby".
        local outside_html = CreVertical.buildHtmlDocument('<p><ruby>字<rt>ㄗˋ</rt></ruby></p>', SdcvBackend.VERTICAL_CSS)
        assert.is_true(outside_html:find('<body class="zhdict-has-ruby">', 1, true) ~= nil)

        -- Pagination bar buttons must receive unscaled text_font_size even when scaleBySize > 1.
        local Device = require("device")
        local orig_scale = Device.screen.scaleBySize
        Device.screen.scaleBySize = function(_, n) return math.floor(n * 2.5) end
        local tmp_html = os.tmpname() .. ".html"
        local cre = makeFakeCre{ vertical = true, pages = 2 }
        local w = CreVertical.newWidget{
            cre = cre,
            tmp_path = tmp_html,
            html_body = '<div class="moe-field"><b>解釋：</b>測試</div>',
            css = SdcvBackend.VERTICAL_CSS,
            font_size = 24,
            width = 1072,
            height = 1000,
            blitbuffer_factory = function(bw, bh) return { w = bw, h = bh, free = function() end } end,
        }
        Device.screen.scaleBySize = orig_scale
        local row_frame = w._bar_widget and w._bar_widget[2]
        local hgroup = row_frame and row_frame[1]
        local left_btn = hgroup and hgroup[1]
        local right_btn = hgroup and hgroup[3]
        assert(left_btn and left_btn.text_font_size <= 20, "left pagination button font must not be double-scaled")
        assert(right_btn and right_btn.text_font_size <= 20, "right pagination button font must not be double-scaled")
        w:free()
    end)

    it("persists moe_layout in main.lua and enforces valid values", function()
        local prev_layout = fake_store["zhdict_moe_layout"]
        fake_store["zhdict_moe_layout"] = nil
        local ZhDict = dofile(root_dir .. "/main.lua")
        assert.are.equal("horizontal", ZhDict:getOptions().moe_layout)
        ZhDict:setOption("moe_layout", "vertical")
        assert.are.equal("vertical", ZhDict:getOptions().moe_layout)
        ZhDict:setOption("moe_layout", "diagonal")
        assert.are.equal("vertical", ZhDict:getOptions().moe_layout)
        ZhDict:setOption("moe_layout", "horizontal")
        assert.are.equal("horizontal", ZhDict:getOptions().moe_layout)
        fake_store["zhdict_moe_layout"] = prev_layout
    end)

    it("wires MOE-only vertical toggle, settings card, fallback, and single-entry page keys", function()
        local opts = {
            direction = "both",
            display_script = "raw",
            variants = true,
            erhua = true,
            font_size = "medium",
            moe_layout = "horizontal",
            disabled_dicts = {},
        }
        local supported = false
        local created_vertical = 0
        local should_error = false
        local page_calls = { next = 0, prev = 0 }
        local fake_cv = {
            isSupported = function() return supported end,
            newWidget = function(args)
                if should_error then
                    error("simulated CRE failure")
                end
                created_vertical = created_vertical + 1
                return {
                    _kind = "cre_vertical",
                    args = args,
                    nextPage = function() page_calls.next = page_calls.next + 1; return true end,
                    prevPage = function() page_calls.prev = page_calls.prev + 1; return true end,
                    free = function() end,
                }
            end,
        }

        local win = ZhDictWindow:new{
            plugin_dir = root_dir,
            converter = Converter:new(root_dir .. "/zhdict_tables.tsv"),
            backend = {
                DEFAULT_CSS = SdcvBackend.DEFAULT_CSS,
                VERTICAL_CSS = SdcvBackend.VERTICAL_CSS,
                formatEntryHtml = SdcvBackend.formatEntryHtml,
                formatEntryPlainText = SdcvBackend.formatEntryPlainText,
                listDictionaries = function() return { "教育部國語辭典簡編本", "English Dict" } end,
            },
            history = History:new(10),
            favorites = History:new(10),
            fonts = Fonts,
            cre_vertical = fake_cv,
            get_options = function() return opts end,
            toggle_option = function() end,
            set_option = function(k, v) opts[k] = v end,
            l10n = l10n_fn,
        }

        -- Matches all 4 MOE official dictionaries and rejects non-MOE.
        assert.is_true(win:isMoeOfficialDict("教育部重編國語辭典修訂本（萌典）"))
        assert.is_true(win:isMoeOfficialDict("教育部國語辭典簡編本"))
        assert.is_true(win:isMoeOfficialDict("教育部成語典"))
        assert.is_true(win:isMoeOfficialDict("教育部國語小字典"))
        assert.is_true(win:isMoeOfficialDict("moedict-mini"))
        assert.is_false(win:isMoeOfficialDict("English Dict"))
        assert.is_false(win:isMoeOfficialDict("CC-CEDICT"))

        -- Vanilla KOReader: no toggle on result page, no layout buttons in settings, horizontal body.
        win.view_mode = "result"
        win.current_query = "試"
        win.results = { { word = "試", dict = "教育部國語辭典簡編本", definition = "<b>解釋：</b>嘗試" } }
        win.result_index = 1
        win:rebuildUI()
        assert.is_nil(win.last_top_layout_toggle)
        assert.are.equal(0, created_vertical)

        win.view_mode = "settings"
        win.settings_tab = "chinese"
        win:rebuildUI()
        assert.is_nil(win.last_settings_state.moe_layout_buttons)

        -- koreader-tw: toggle appears for MOE dict, switches layout, delegates page keys.
        supported = true
        win.view_mode = "result"
        win:rebuildUI()
        assert(type(win.last_top_layout_toggle) == "table")
        assert.is_false(win.last_top_layout_toggle.active)
        assert.are.equal(0, created_vertical)

        win.last_top_layout_toggle.callback()
        assert.are.equal("vertical", opts.moe_layout)
        assert.are.equal(1, created_vertical)
        assert.are.equal("cre_vertical", win.scroll_widget._kind)
        assert.is_true(win.last_top_layout_toggle.active)

        win:onNextResult()
        win:onPrevResult()
        assert.are.equal(1, page_calls.next)
        assert.are.equal(1, page_calls.prev)

        -- Settings chinese tab exposes MOE layout buttons.
        win.view_mode = "settings"
        win.settings_tab = "chinese"
        win:rebuildUI()
        assert(type(win.last_settings_state.moe_layout_buttons) == "table")
        assert.are.equal(2, #win.last_settings_state.moe_layout_buttons)
        assert.is_true(win.last_settings_state.moe_layout_buttons[2].active)

        -- Non-MOE dictionary hides toggle and stays horizontal even when moe_layout == "vertical".
        win.view_mode = "result"
        win.results = { { word = "test", dict = "English Dict", definition = "a trial" } }
        win.result_index = 1
        win:rebuildUI()
        assert.is_nil(win.last_top_layout_toggle)
        assert.are.equal(1, created_vertical)

        -- Fallback to horizontal ScrollHtmlWidget when CreVertical.newWidget errors.
        should_error = true
        win.results = { { word = "試", dict = "教育部國語小字典", definition = "<ruby>試<rt>ㄕˋ</rt></ruby>" } }
        win:rebuildUI()
        assert.is_nil(win.scroll_widget._kind)
        assert.are.equal(1, created_vertical)

        -- Toggling back to horizontal clears vertical mode.
        should_error = false
        win.last_top_layout_toggle.callback()
        assert.are.equal("horizontal", opts.moe_layout)
        assert.are.equal(1, created_vertical)
    end)

    it("provides all vertical layout l10n keys across all 5 locales", function()
        local keys = {
            "MOE dictionary layout",
            "Applies to the 4 MOE Chinese dictionaries",
            "Horizontal",
            "Vertical",
            "Layout: Vert",
            "Layout: Horiz",
            "Tip: Hokkien/Hakka dictionaries use rare CJK Ext-B characters and Tâi-lô marks. If □ appears, switch body font in Settings or install an Ext-B fallback font (e.g. via TC Font Manager).",
        }
        local locales = { "zh_TW", "zh_CN", "ja", "ko", "en" }
        local prev_lang = fake_store.language
        for li = 1, #locales do
            local loc = locales[li]
            fake_store.language = loc
            local fn = dofile(root_dir .. "/zhdict_l10n.lua")
            for ki = 1, #keys do
                local key = keys[ki]
                local val = fn(key)
                assert(type(val) == "string" and val ~= "", "missing translation for " .. loc .. ": " .. key)
                if loc ~= "en" then
                    assert(val ~= key, "untranslated key for " .. loc .. ": " .. key)
                end
            end
        end
        fake_store.language = prev_lang
    end)

    it("persists color_ui preference and keeps B&W theme unchanged on mono screens", function()
        local ok_ffi, ffi = pcall(require, "ffi")
        local cdata_colors = {}
        if ok_ffi then
            pcall(ffi.cdef, "typedef struct { uint32_t v; } pd_test_rgb32;")
            pcall(ffi.metatype, "pd_test_rgb32", {
                __eq = function(a, b)
                    -- Mirror KOReader Blitbuffer ColorRGB32_mt.__eq crash on nil
                    local bv = b.v
                    return a.v == bv
                end,
            })
        end
        local function makeColor(hex)
            if ok_ffi then
                if not cdata_colors[hex] then
                    local num = tonumber((hex:gsub("^#", "")), 16) or 0
                    cdata_colors[hex] = ffi.new("pd_test_rgb32", num)
                end
                return cdata_colors[hex]
            end
            return "COLOR:" .. tostring(hex)
        end

        local saved_store = fake_store
        saved_store.zhdict_color_ui = nil
        local prev_cfs = package.loaded["ffi/blitbuffer"].colorFromString
        local prev_ice = package.loaded["device"].screen.isColorEnabled

        package.loaded["ffi/blitbuffer"].colorFromString = function(hex)
            return makeColor(hex)
        end
        local color_flag = false
        package.loaded["device"].screen.isColorEnabled = function()
            return color_flag
        end

        local UI = dofile(root_dir .. "/zhdict_ui.lua")
        local bw_win = {
            get_options = function()
                return { color_ui = saved_store.zhdict_color_ui or "auto" }
            end,
        }
        assert.is_false(UI.getTheme(bw_win).is_color)

        color_flag = true
        local ct = UI.getTheme(bw_win)
        assert.is_true(ct.is_color)
        assert.are.equal(makeColor("#1B7A5E"), ct.brand)
        assert.are.equal(makeColor("#1B7A5E"), ct.active_border)
        assert.are.equal(makeColor("#C8EAD6"), ct.success_bg)

        local SdcvBackend = dofile(root_dir .. "/zhdict_sdcv.lua")
        assert.is_true(type(SdcvBackend.COLOR_CSS_HORIZ) == "string" and SdcvBackend.COLOR_CSS_HORIZ:find("#1B7A5E", 1, true) ~= nil)
        assert.is_true(type(SdcvBackend.COLOR_CSS_VERT) == "string" and SdcvBackend.COLOR_CSS_VERT:find("#A85224", 1, true) ~= nil)
        assert.is_true(SdcvBackend.DEFAULT_CSS:find("#1B7A5E", 1, true) == nil)
        assert.is_true(SdcvBackend.VERTICAL_CSS:find("#1B7A5E", 1, true) == nil)

        saved_store.zhdict_color_ui = "bw"
        assert.is_false(UI.getTheme(bw_win).is_color)

        saved_store.zhdict_color_ui = nil
        package.loaded["ffi/blitbuffer"].colorFromString = prev_cfs
        package.loaded["device"].screen.isColorEnabled = prev_ice
    end)

    it("paginates Settings cards cleanly when vertical height is constrained and omits pager when tall", function()
        local prev_ice = package.loaded["device"].screen.isColorEnabled
        package.loaded["device"].screen.isColorEnabled = function()
            return true
        end

        local UI = dofile(root_dir .. "/zhdict_ui.lua")
        local opts = { font_size = "medium", ui_lang = "auto", direction = "both", variants = true, erhua = false }
        local win = UI:new{
            get_options = function()
                return opts
            end,
            set_option = function(k, v)
                opts[k] = v
            end,
            toggle_option = function(k)
                opts[k] = not opts[k]
            end,
            isCreVerticalSupported = function()
                return true
            end,
            rebuildUI = function(self)
                self:buildSettingsBody(1000, self._test_body_h or 400)
            end,
        }

        -- Tall screen: all 4 appearance cards fit on 1 page without pager.
        win._test_body_h = 2000
        win:openSettingsMenu("appearance")
        assert.are.equal(1, win.last_settings_state.total_pages)
        assert.are.equal(4, win.last_settings_state.visible_card_count)
        assert.is_nil(win.last_settings_state.next_page_callback)

        -- Constrained screen: appearance tab paginates and next/prev switch pages cleanly.
        win._test_body_h = 260
        win:buildSettingsBody(1000, 260)
        assert.is_true(win.last_settings_state.total_pages > 1)
        assert.is_true(win.last_settings_state.visible_card_count < 4)
        assert.are.equal(1, win.last_settings_state.page)
        assert(type(win.last_settings_state.next_page_callback) == "function")
        win.last_settings_state.next_page_callback()
        assert.are.equal(2, win.last_settings_state.page)

        -- Switching to Chinese tab resets page back to 1 and paginates all 4 cards (incl. MOE layout).
        win.last_settings_state.tabs.chinese.callback()
        assert.are.equal("chinese", win.last_settings_state.tab)
        assert.are.equal(1, win.last_settings_state.page)
        assert.is_true(win.last_settings_state.total_pages > 1)

        package.loaded["device"].screen.isColorEnabled = prev_ice
    end)

    it("appends installed Ext-B fallback faces in CreVertical without duplicating or mutating defaults", function()
        local CreVertical = dofile(root_dir .. "/zhdict_cre_vertical.lua")
        local mock_cre = {
            getFontFaces = function()
                return { "Noto Serif CJK TC", "TW-Sung-Ext-B", "TW-Kai-Ext-B", "MyFallback" }
            end,
        }
        local sung_fb = CreVertical.resolveFallbackFaces(mock_cre, "/fonts/TW-Sung.ttf", "")
        assert(sung_fb:find("TW-Sung-Ext-B|TW-Kai-Ext-B", 1, true), "Sung body should prefer TW-Sung-Ext-B first")
        assert(sung_fb:find("Noto Serif CJK TC", 1, true))

        local kai_fb = CreVertical.resolveFallbackFaces(mock_cre, "/fonts/TW-Kai.ttf", "MyFallback")
        assert(kai_fb:find("MyFallback|TW-Kai-Ext-B|TW-Sung-Ext-B", 1, true), "Should honor fallback_font and prefer Kai Ext-B")
        -- Ensure Noto Serif CJK TC appears only once
        local _, count = kai_fb:gsub("Noto Serif CJK TC", "")
        assert.are.equal(1, count)
    end)

    it("shows rare-glyph tip only for Hokkien/Hakka confirm dialogs when no Ext-B font is installed", function()
        local UI = dofile(root_dir .. "/zhdict_ui.lua")
        local l10n = dofile(root_dir .. "/zhdict_l10n.lua")
        local shown = {}
        local fake_extb = nil
        local win = {
            dict_mgr = {
                localizedManifestField = function(m, loc, fb) return (m and m[loc]) or fb end,
                formatSize = function(n) return tostring(n) .. " B" end,
            },
            fonts = {
                findSupplementaryCjkFont = function() return fake_extb end,
            },
            getActiveLocaleKey = function() return "zh_TW" end,
            getNativePlatform = function() return nil end,
            t = function(_, s) return l10n(s) end,
            showConfirm = function(_, spec) shown[#shown + 1] = spec.text end,
            startOfficialDictDownload = function() end,
            openOfficialDownloads = function() end,
            openDictionaryPicker = function() end,
        }
        setmetatable(win, { __index = UI })

        local tip = l10n("Tip: Hokkien/Hakka dictionaries use rare CJK Ext-B characters and Tâi-lô marks. If □ appears, switch body font in Settings or install an Ext-B fallback font (e.g. via TC Font Manager).")
        win:openOfficialDictConfirm({ id = "moedict", dataset = "revised", bookname = "萌典", status = "not_installed" })
        assert.is_nil(shown[#shown]:find(tip, 1, true), "Mandarin confirm must not show rare-glyph tip")

        win:openOfficialDictConfirm({ id = "moedict-taigi", dataset = "taigi", bookname = "臺灣台語", status = "not_installed" })
        assert(shown[#shown]:find(tip, 1, true), "Taigi confirm must show rare-glyph tip when Ext-B is missing")

        win:openOfficialDictConfirm({ id = "moedict-hakka", dataset = "hakka", bookname = "臺灣客語", status = "not_installed" })
        assert(shown[#shown]:find(tip, 1, true), "Hakka confirm must show rare-glyph tip when Ext-B is missing")

        fake_extb = "/mnt/us/fonts/TW-Sung-Ext-B.ttf"
        win:openOfficialDictConfirm({ id = "moedict-taigi", dataset = "taigi", bookname = "臺灣台語", status = "not_installed" })
        assert.is_nil(shown[#shown]:find(tip, 1, true), "Taigi confirm must suppress tip when Ext-B is installed")
    end)

    it("compacts official MOE cards and stops before overflowing body_h", function()
        local UI = dofile(root_dir .. "/zhdict_ui.lua")
        local l10n = dofile(root_dir .. "/zhdict_l10n.lua")
        local six_dicts = {}
        local names = {
            "教育部重編國語辭典修訂本（萌典）",
            "教育部國語辭典簡編本",
            "教育部成語典",
            "教育部國語小字典",
            "教育部臺灣台語常用詞辭典",
            "教育部臺灣客語辭典",
        }
        for i = 1, #names do
            six_dicts[i] = {
                id = "d" .. i,
                folder = "d" .. i,
                stem = "d" .. i,
                bookname = names[i],
                title_i18n = { zh_TW = names[i] },
                summary_i18n = { zh_TW = "收錄完整釋義與例句，支援離線查詢" },
                recommended = (i == 1),
                order = i,
                version = "20261231",
                wordcount = 10000 * i,
                zip_size_bytes = 2 * 1024 * 1024,
                status = "not_installed",
                url = "https://example.invalid/d" .. i .. ".zip",
            }
        end
        local manifest = { schema_version = 1, dictionaries = six_dicts }
        local fake_dm = {
            fetchOfficialManifest = function() return manifest end,
            getCachedOfficialManifest = function() return manifest end,
            reconcileOfficialManifest = function() return six_dicts end,
            localizedManifestField = function(m, loc, fb) return (m and m[loc]) or fb end,
            formatEntryCount = function(n) return tostring(n) end,
            formatSize = function() return "2.0 MB" end,
            scan = function() return {} end,
        }
        local win = UI:new{
            dict_mgr = fake_dm,
            backend = { listDictionaries = function() return {} end },
            history = { list = function() return {} end },
            favorites = { list = function() return {} end },
            get_options = function() return { ui_lang = "zh_TW", font_size = "medium", disabled_dicts = {} } end,
            l10n = l10n,
        }
        win.dict_mgr_tab = "official"
        win.dict_mgr_official_page = 1

        -- Simulate a constrained body_h where mocked widgets can overflow if unguarded
        local prev_scale = package.loaded["device"].screen.scaleBySize
        local prev_get_h = package.loaded["device"].screen.getHeight
        package.loaded["device"].screen.getHeight = function() return 800 end
        package.loaded["device"].screen.scaleBySize = function(_, n) return n end

        win._official_measured_per_page = nil
        local body_normal = win:buildDictManagerBody(600, 620)
        assert.is_true(#win.last_dict_mgr_state.official_cards >= 3)
        assert.is_true(#win.last_dict_mgr_state.official_cards <= 6)
        local vg = body_normal[1]
        assert(vg ~= nil, "body VerticalGroup must exist")
        assert.is_nil(rawget(vg, "_size"), "items table must not have stale cached _size before first layout")
        vg:paintTo({}, 0, 0)
        assert.are.equal(#vg, #vg._offsets, "VerticalGroup offsets must cover every child widget")

        -- With a tight body_h, measured height guard trims cards and updates cached per-page count
        win._official_measured_per_page = nil
        local body_tight = win:buildDictManagerBody(600, 120)
        assert(body_tight ~= nil, "tight body widget must be returned")
        assert.is_true(#win.last_dict_mgr_state.official_cards < 6,
            "tight body_h must trim official cards to avoid bottom clipping")

        package.loaded["device"].screen.scaleBySize = prev_scale
        package.loaded["device"].screen.getHeight = prev_get_h
    end)
end)

if standalone then
    print(string.format("Summary: %d/%d passed", total_tests - failures, total_tests))
    if failures > 0 then
        os.exit(1)
    end
end
