--[[--
Standalone offline Chinese dictionary plugin with Traditional/Simplified,
variant-character, and erhua lookup support.

Zero background hooks during reading: opens as a dedicated full-screen
dictionary UI from the Tools menu or via a Dispatcher gesture/shortcut.

@module koplugin.zhdict
--]]--

local Dispatcher = require("dispatcher")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")

local src = debug.getinfo(1, "S").source
local PLUGIN_DIR = src:sub(1, 1) == "@" and src:sub(2):match("^(.*)[/\\][^/\\]+$") or "."

local l10n = dofile(PLUGIN_DIR .. "/zhdict_l10n.lua")

local SETTING_DIRECTION = "zhdict_direction"
local SETTING_VARIANTS = "zhdict_variants"
local SETTING_ERHUA = "zhdict_erhua"
local SETTING_DISABLED_DICTS = "zhdict_disabled_dicts"
local SETTING_FONT_SIZE = "zhdict_font_size"
local SETTING_AUTO_INPUT = "zhdict_auto_input"

local VALID_DIRECTIONS = { both = true, s2t = true, t2s = true }
local VALID_FONT_SIZES = { small = true, medium = true, large = true, xlarge = true }

-- Module-level singletons so opening/closing books never reloads conversion tables.
local shared_converter = nil
local shared_backend = nil
local shared_history = nil

local function getSharedConverter()
    if not shared_converter then
        local Converter = dofile(PLUGIN_DIR .. "/zhdict_converter.lua")
        shared_converter = Converter:new(PLUGIN_DIR .. "/zhdict_tables.tsv")
    end
    return shared_converter
end

local function getSharedBackend()
    if not shared_backend then
        local SdcvBackend = dofile(PLUGIN_DIR .. "/zhdict_sdcv.lua")
        shared_backend = SdcvBackend:new()
    end
    return shared_backend
end

local function getSharedHistory()
    if not shared_history then
        local History = dofile(PLUGIN_DIR .. "/zhdict_history.lua")
        shared_history = History:new(50)
    end
    return shared_history
end

local function readBoolSetting(key, default_true)
    if not G_reader_settings then
        return default_true and true or false
    end
    if default_true then
        return G_reader_settings:nilOrTrue(key)
    end
    return G_reader_settings:readSetting(key) == true
end

local function saveSetting(key, value)
    if G_reader_settings and G_reader_settings.saveSetting then
        G_reader_settings:saveSetting(key, value)
    end
end

local function getDirection()
    local val = G_reader_settings and G_reader_settings:readSetting(SETTING_DIRECTION)
    if val and VALID_DIRECTIONS[val] then
        return val
    end
    return "both"
end

local function getFontSize()
    local val = G_reader_settings and G_reader_settings:readSetting(SETTING_FONT_SIZE)
    if val and VALID_FONT_SIZES[val] then
        return val
    end
    return "medium"
end

local function getDisabledDicts()
    local val = G_reader_settings and G_reader_settings:readSetting(SETTING_DISABLED_DICTS)
    if type(val) == "table" then
        return val
    end
    return {}
end

local ZhDict = WidgetContainer:extend{
    name = "zhdict",
    is_doc_only = false,
    pretty_name = l10n("Chinese Dictionary"),
}

function ZhDict:onDispatcherRegisterActions()
    Dispatcher:registerAction("zhdict_open", {
        category = "none",
        event = "ZhDictOpen",
        title = l10n("Chinese Dictionary"),
        general = true,
    })
end

function ZhDict:init()
    self:onDispatcherRegisterActions()
    if self.ui and self.ui.menu and self.ui.menu.registerToMainMenu then
        self.ui.menu:registerToMainMenu(self)
    end
end

function ZhDict:getConverter()
    return getSharedConverter()
end

function ZhDict:getBackend()
    return getSharedBackend()
end

function ZhDict:getHistory()
    return getSharedHistory()
end

function ZhDict:getOptions()
    return {
        direction = getDirection(),
        variants = readBoolSetting(SETTING_VARIANTS, true),
        erhua = readBoolSetting(SETTING_ERHUA, true),
        disabled_dicts = getDisabledDicts(),
        font_size = getFontSize(),
        auto_input = readBoolSetting(SETTING_AUTO_INPUT, false),
    }
end

function ZhDict:toggleOption(name)
    if name == "variants" then
        saveSetting(SETTING_VARIANTS, not readBoolSetting(SETTING_VARIANTS, true))
    elseif name == "erhua" then
        saveSetting(SETTING_ERHUA, not readBoolSetting(SETTING_ERHUA, true))
    elseif name == "auto_input" then
        saveSetting(SETTING_AUTO_INPUT, not readBoolSetting(SETTING_AUTO_INPUT, false))
    end
end

function ZhDict:setOption(name, value)
    if name == "direction" and VALID_DIRECTIONS[value] then
        saveSetting(SETTING_DIRECTION, value)
    elseif name == "font_size" and VALID_FONT_SIZES[value] then
        saveSetting(SETTING_FONT_SIZE, value)
    elseif name == "disabled_dicts" and type(value) == "table" then
        saveSetting(SETTING_DISABLED_DICTS, value)
    end
end

function ZhDict:addToMainMenu(menu_items)
    menu_items.zhdict_standalone = {
        text = l10n("Chinese Dictionary"),
        sorting_hint = "tools",
        callback = function()
            self:onZhDictOpen()
        end,
    }
end

function ZhDict:onZhDictOpen()
    local ZhDictWindow = dofile(PLUGIN_DIR .. "/zhdict_ui.lua")
    local win = ZhDictWindow:new{
        converter = getSharedConverter(),
        backend = getSharedBackend(),
        history = getSharedHistory(),
        get_options = function() return self:getOptions() end,
        toggle_option = function(name) self:toggleOption(name) end,
        set_option = function(name, value) self:setOption(name, value) end,
        l10n = l10n,
    }
    UIManager:show(win)
    return true
end

return ZhDict
