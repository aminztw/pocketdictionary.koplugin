local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local ButtonTable = require("ui/widget/buttontable")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry/geom")
local InputContainer = require("ui/widget/container/inputcontainer")
local InputDialog = require("ui/widget/inputdialog")
local ScrollHtmlWidget = require("ui/widget/scrollhtmlwidget")
local ScrollTextWidget = require("ui/widget/scrolltextwidget")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TitleBar = require("ui/widget/titlebar")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")

local Screen = Device.screen

local DIRECTION_ORDER = { "both", "s2t", "t2s" }
local FONT_SIZE_ORDER = { "small", "medium", "large", "xlarge" }
local FONT_SIZE_PX = {
    small = 16,
    medium = 20,
    large = 24,
    xlarge = 28,
}

local function nextInList(list, current)
    for i = 1, #list do
        if list[i] == current then
            return list[(i % #list) + 1]
        end
    end
    return list[1]
end

local function widgetHeight(w, fallback)
    if w and w.getSize then
        local sz = w:getSize()
        if sz and sz.h then
            return sz.h
        end
    end
    return fallback
end

local function countDisabledDicts(map)
    local count = 0
    if type(map) == "table" then
        for _, v in pairs(map) do
            if v then
                count = count + 1
            end
        end
    end
    return count
end

local ZhDictWindow = InputContainer:extend{
    name = "zhdict_window",
    covers_fullscreen = true,
}

function ZhDictWindow:init()
    self.dimen = Geom:new{
        x = 0,
        y = 0,
        w = Screen:getWidth(),
        h = Screen:getHeight(),
    }

    self.view_mode = "history"
    self.current_query = nil
    self.searched_words = {}
    self.results = {}
    self.result_index = 1
    self.last_exact = true
    self.last_error = nil
    self.history_page = 1
    self.scroll_widget = nil
    self.auto_input_shown = false

    if Device:hasKeys() then
        self.key_events = {
            Close = { { Device.input.group.Back } },
            NextResult = { { Device.input.group.PgFwd } },
            PrevResult = { { Device.input.group.PgBack } },
        }
    end

    self:rebuildUI()
end

function ZhDictWindow:t(msgid)
    if self.l10n then
        return self.l10n(msgid)
    end
    return msgid
end

function ZhDictWindow:directionLabel(dir)
    if dir == "s2t" then
        return self:t("Simplified → Traditional")
    elseif dir == "t2s" then
        return self:t("Traditional → Simplified")
    end
    return self:t("Bidirectional (S↔T)")
end

function ZhDictWindow:fontSizeLabel(size_key)
    if size_key == "small" then
        return self:t("Small")
    elseif size_key == "large" then
        return self:t("Large")
    elseif size_key == "xlarge" then
        return self:t("Extra large")
    end
    return self:t("Medium")
end

function ZhDictWindow:freeScrollWidget()
    if self.scroll_widget then
        local sw = self.scroll_widget
        self.scroll_widget = nil
        if sw.free then
            pcall(function() sw:free() end)
        end
    end
end

function ZhDictWindow:resolveEnabledDicts()
    local opts = self.get_options()
    local disabled = opts.disabled_dicts
    if countDisabledDicts(disabled) == 0 then
        return nil
    end
    local installed = self.backend:listDictionaries()
    local enabled = {}
    for i = 1, #installed do
        local name = installed[i]
        if not disabled[name] then
            enabled[#enabled + 1] = name
        end
    end
    return enabled
end

function ZhDictWindow:performLookup(text, exact)
    if type(text) ~= "string" then
        return false
    end
    local trimmed = text:match("^%s*(.-)%s*$")
    if not trimmed or trimmed == "" then
        return false
    end

    local opts = self.get_options()
    local is_exact = exact ~= false
    local words = self.converter:buildQueryWords(trimmed, {
        enabled = true,
        direction = opts.direction,
        variants = opts.variants,
        erhua = opts.erhua,
    })

    if #words == 0 then
        return false
    end

    local enabled_dicts = self:resolveEnabledDicts()
    local results, err
    if enabled_dicts and #enabled_dicts == 0 then
        results = {}
        err = "all_dicts_disabled"
    else
        results, err = self.backend:lookupWords(words, {
            exact = is_exact,
            enabled_dicts = enabled_dicts,
        })
    end

    self.current_query = trimmed
    self.searched_words = words
    self.results = results or {}
    self.result_index = 1
    self.last_exact = is_exact
    self.last_error = err
    self.view_mode = "result"

    if is_exact and self.history then
        self.history:add(trimmed)
        self.history_page = 1
    end

    self:rebuildUI()
    return true
end

function ZhDictWindow:openSearchInput(initial_text)
    local dialog
    dialog = InputDialog:new{
        title = self:t("Chinese Dictionary"),
        input = initial_text or self.current_query or "",
        input_hint = self:t("Input Chinese word..."),
        buttons = {
            {
                {
                    text = self:t("Cancel"),
                    id = "close",
                    callback = function()
                        UIManager:close(dialog)
                    end,
                },
                {
                    text = self:t("Lookup"),
                    is_enter_default = true,
                    callback = function()
                        local word = dialog:getInputText()
                        UIManager:close(dialog)
                        if word and word:match("%S") then
                            self:performLookup(word, true)
                        end
                    end,
                },
            },
        },
    }
    UIManager:show(dialog)
    if dialog.onShowKeyboard then
        dialog:onShowKeyboard()
    end
end

function ZhDictWindow:openDictionaryPicker()
    local dicts = self.backend:listDictionaries()
    local opts = self.get_options()
    local disabled = opts.disabled_dicts or {}
    local rows = {}
    local picker

    if #dicts == 0 then
        rows[#rows + 1] = {
            {
                text = self:t("No StarDict dictionaries found in data/dict."),
                enabled = false,
            },
        }
    else
        for i = 1, #dicts do
            local dict_name = dicts[i]
            local is_on = not disabled[dict_name]
            local prefix = is_on and "☑ " or "☐ "
            rows[#rows + 1] = {
                {
                    text = prefix .. dict_name,
                    align = "left",
                    callback = function()
                        UIManager:close(picker)
                        local updated = {}
                        for k, v in pairs(self.get_options().disabled_dicts or {}) do
                            if v then
                                updated[k] = true
                            end
                        end
                        if updated[dict_name] then
                            updated[dict_name] = nil
                        else
                            updated[dict_name] = true
                        end
                        self.set_option("disabled_dicts", updated)
                        if self.current_query then
                            self:performLookup(self.current_query, self.last_exact)
                        end
                        self:openDictionaryPicker()
                    end,
                },
            }
        end
    end

    rows[#rows + 1] = {
        {
            text = self:t("Enable all dictionaries"),
            enabled = countDisabledDicts(disabled) > 0,
            callback = function()
                UIManager:close(picker)
                self.set_option("disabled_dicts", {})
                if self.current_query then
                    self:performLookup(self.current_query, self.last_exact)
                end
                self:openDictionaryPicker()
            end,
        },
        {
            text = self:t("Refresh dictionary list"),
            callback = function()
                UIManager:close(picker)
                self.backend:listDictionaries(true)
                self:openDictionaryPicker()
            end,
        },
    }
    rows[#rows + 1] = {
        {
            text = self:t("Close"),
            callback = function()
                UIManager:close(picker)
            end,
        },
    }

    picker = ButtonDialog:new{
        title = self:t("Dictionaries"),
        buttons = rows,
    }
    UIManager:show(picker)
end

function ZhDictWindow:openSettingsMenu()
    local opts = self.get_options()
    local dialog

    local function reopen(action)
        UIManager:close(dialog)
        action()
        self:rebuildUI()
        self:openSettingsMenu()
    end

    local disabled_count = countDisabledDicts(opts.disabled_dicts)
    local dict_label = self:t("Dictionaries")
    if disabled_count == 0 then
        dict_label = dict_label .. " (" .. self:t("All dictionaries enabled") .. ")"
    end

    dialog = ButtonDialog:new{
        title = self:t("Settings"),
        buttons = {
            {
                {
                    text = self:t("Conversion direction") .. ": " .. self:directionLabel(opts.direction),
                    callback = function()
                        reopen(function()
                            local next_dir = nextInList(DIRECTION_ORDER, self.get_options().direction)
                            self.set_option("direction", next_dir)
                        end)
                    end,
                },
            },
            {
                {
                    text = self:t("Taiwan & variant characters") .. ": " .. self:t(opts.variants and "ON" or "OFF"),
                    callback = function()
                        reopen(function()
                            self.toggle_option("variants")
                        end)
                    end,
                },
            },
            {
                {
                    text = self:t("Strip trailing erhua (兒/儿)") .. ": " .. self:t(opts.erhua and "ON" or "OFF"),
                    callback = function()
                        reopen(function()
                            self.toggle_option("erhua")
                        end)
                    end,
                },
            },
            {
                {
                    text = dict_label,
                    callback = function()
                        UIManager:close(dialog)
                        self:openDictionaryPicker()
                    end,
                },
            },
            {
                {
                    text = self:t("Font size") .. ": " .. self:fontSizeLabel(opts.font_size),
                    callback = function()
                        reopen(function()
                            local next_size = nextInList(FONT_SIZE_ORDER, self.get_options().font_size)
                            self.set_option("font_size", next_size)
                        end)
                    end,
                },
            },
            {
                {
                    text = self:t("Auto-open input on launch") .. ": " .. self:t(opts.auto_input and "ON" or "OFF"),
                    callback = function()
                        reopen(function()
                            self.toggle_option("auto_input")
                        end)
                    end,
                },
            },
            {
                {
                    text = self:t("Close"),
                    callback = function()
                        UIManager:close(dialog)
                    end,
                },
            },
        },
    }
    UIManager:show(dialog)
end

function ZhDictWindow:openResultJumpMenu()
    if #self.results <= 1 then
        return
    end
    local rows = {}
    local dialog
    local limit = math.min(#self.results, 20)
    for i = 1, limit do
        local item = self.results[i]
        local marker = (i == self.result_index) and "▸ " or ""
        local label = marker .. string.format("%d. %s — %s", i, item.word or "", item.dict or "")
        rows[#rows + 1] = {
            {
                text = label,
                align = "left",
                callback = function()
                    UIManager:close(dialog)
                    self.result_index = i
                    self:rebuildUI()
                end,
            },
        }
    end
    rows[#rows + 1] = {
        {
            text = self:t("Close"),
            callback = function()
                UIManager:close(dialog)
            end,
        },
    }
    dialog = ButtonDialog:new{
        title = self:t("Select entry"),
        buttons = rows,
    }
    UIManager:show(dialog)
end

function ZhDictWindow:buildResultBody(content_w, body_h)
    if #self.results > 0 then
        local entry = self.results[self.result_index]
        local opts = self.get_options()
        local base_px = FONT_SIZE_PX[opts.font_size] or FONT_SIZE_PX.medium
        local font_size = Screen:scaleBySize(base_px)
        local html_body = self.backend.formatEntryHtml(entry, self.current_query, self.result_index, #self.results)

        local ok, html_widget = pcall(function()
            return ScrollHtmlWidget:new{
                html_body = html_body,
                css = self.backend.DEFAULT_CSS,
                default_font_size = font_size,
                width = content_w,
                height = body_h,
                dialog = self,
            }
        end)

        if ok and html_widget then
            self.scroll_widget = html_widget
            return html_widget
        end

        local plain = self.backend.formatEntryPlainText(entry, self.current_query, self.result_index, #self.results)
        local text_widget = ScrollTextWidget:new{
            text = plain,
            face = Font:getFace("cfont", base_px),
            width = content_w,
            height = body_h,
            dialog = self,
        }
        self.scroll_widget = text_widget
        return text_widget
    end

    local lines = {}
    if self.last_error == "no_dict_dirs" then
        lines[#lines + 1] = self:t("No StarDict dictionaries found in data/dict.")
    elseif self.last_error == "all_dicts_disabled" then
        lines[#lines + 1] = self:t("All dictionaries are disabled.")
    elseif self.last_error and self.last_error ~= "" then
        lines[#lines + 1] = self:t("Failed to run sdcv lookup.")
        lines[#lines + 1] = tostring(self.last_error)
    else
        lines[#lines + 1] = self:t(self.last_exact and "No exact match found" or "No fuzzy match found")
    end

    if #self.searched_words > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = self:t("Searched candidates") .. ": " .. table.concat(self.searched_words, " / ")
    end

    if self.last_exact and not self.last_error then
        lines[#lines + 1] = ""
        lines[#lines + 1] = self:t("Try fuzzy search below for partial matches.")
    end

    local box = TextBoxWidget:new{
        text = table.concat(lines, "\n"),
        face = Font:getFace("cfont", 20),
        width = math.max(100, content_w - Screen:scaleBySize(24)),
        alignment = "center",
    }
    return CenterContainer:new{
        dimen = Geom:new{ w = content_w, h = body_h },
        box,
    }
end

function ZhDictWindow:historyPerPage(body_h)
    local row_h = Screen:scaleBySize(48)
    local per_page = math.floor(body_h / row_h)
    if per_page < 4 then per_page = 4 end
    if per_page > 12 then per_page = 12 end
    return per_page
end

function ZhDictWindow:buildHistoryBody(content_w, body_h)
    local items = self.history and self.history:list() or {}
    if #items == 0 then
        local text = table.concat({
            self:t("No lookup history yet"),
            "",
            self:t("Tap the search bar above to look up a Chinese word."),
            "",
            self:t("StarDict dictionary path: koreader/data/dict/"),
        }, "\n")
        local box = TextBoxWidget:new{
            text = text,
            face = Font:getFace("cfont", 20),
            width = math.max(100, content_w - Screen:scaleBySize(24)),
            alignment = "center",
        }
        return CenterContainer:new{
            dimen = Geom:new{ w = content_w, h = body_h },
            box,
        }
    end

    local per_page = self:historyPerPage(body_h)
    local total_pages = math.max(1, math.ceil(#items / per_page))
    if self.history_page > total_pages then
        self.history_page = total_pages
    end
    if self.history_page < 1 then
        self.history_page = 1
    end

    local start_idx = (self.history_page - 1) * per_page + 1
    local end_idx = math.min(#items, start_idx + per_page - 1)
    local rows = {}
    for i = start_idx, end_idx do
        local word = items[i]
        rows[#rows + 1] = {
            {
                text = word,
                align = "left",
                callback = function()
                    self:performLookup(word, true)
                end,
            },
        }
    end

    local table_widget = ButtonTable:new{
        width = content_w,
        buttons = rows,
        show_parent = self,
    }
    return FrameContainer:new{
        width = content_w,
        height = body_h,
        bordersize = 0,
        padding = 0,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        table_widget,
    }
end

function ZhDictWindow:buildFooterButtons(body_h)
    if self.view_mode == "result" then
        if #self.results > 0 then
            local total = #self.results
            return {
                {
                    {
                        text = self:t("Prev"),
                        enabled = self.result_index > 1,
                        callback = function()
                            self:onPrevResult()
                        end,
                    },
                    {
                        text = string.format("%d / %d", self.result_index, total),
                        enabled = total > 1,
                        callback = function()
                            self:openResultJumpMenu()
                        end,
                    },
                    {
                        text = self:t("Next"),
                        enabled = self.result_index < total,
                        callback = function()
                            self:onNextResult()
                        end,
                    },
                    {
                        text = self:t("History"),
                        callback = function()
                            self.view_mode = "history"
                            self:rebuildUI()
                        end,
                    },
                    {
                        text = self:t("Search"),
                        callback = function()
                            self:openSearchInput()
                        end,
                    },
                },
            }
        end

        local row = {}
        if self.last_exact and self.current_query and not self.last_error then
            row[#row + 1] = {
                text = self:t("Fuzzy search"),
                callback = function()
                    self:performLookup(self.current_query, false)
                end,
            }
        end
        row[#row + 1] = {
            text = self:t("History"),
            callback = function()
                self.view_mode = "history"
                self:rebuildUI()
            end,
        }
        row[#row + 1] = {
            text = self:t("Search"),
            callback = function()
                self:openSearchInput()
            end,
        }
        return { row }
    end

    local items = self.history and self.history:list() or {}
    local per_page = self:historyPerPage(body_h)
    local total_pages = math.max(1, math.ceil(#items / per_page))
    local row = {}

    if total_pages > 1 then
        row[#row + 1] = {
            text = self:t("Prev"),
            enabled = self.history_page > 1,
            callback = function()
                self:onPrevResult()
            end,
        }
        row[#row + 1] = {
            text = self:t("Next"),
            enabled = self.history_page < total_pages,
            callback = function()
                self:onNextResult()
            end,
        }
    end
    if self.current_query then
        row[#row + 1] = {
            text = self:t("Back to result"),
            callback = function()
                self.view_mode = "result"
                self:rebuildUI()
            end,
        }
    end
    row[#row + 1] = {
        text = self:t("Clear history"),
        enabled = #items > 0,
        callback = function()
            if self.history then
                self.history:clear()
            end
            self.history_page = 1
            self:rebuildUI()
        end,
    }
    row[#row + 1] = {
        text = self:t("Search"),
        callback = function()
            self:openSearchInput()
        end,
    }
    return { row }
end

function ZhDictWindow:rebuildUI()
    self:freeScrollWidget()

    local screen_w = Screen:getWidth()
    local screen_h = Screen:getHeight()
    local opts = self.get_options()

    local title_bar = TitleBar:new{
        width = screen_w,
        align = "center",
        title = self:t("Chinese Dictionary"),
        subtitle = self:directionLabel(opts.direction),
        with_bottom_line = true,
        left_icon = "appbar.menu",
        left_icon_tap_callback = function()
            self:openSettingsMenu()
        end,
        close_callback = function()
            self:onClose()
        end,
        show_parent = self,
    }

    local search_text = self.current_query
        and ("🔍 " .. self.current_query)
        or ("🔍 " .. self:t("Tap to search a Chinese word..."))
    local search_bar = ButtonTable:new{
        width = screen_w,
        buttons = {
            {
                {
                    text = search_text,
                    align = "left",
                    callback = function()
                        self:openSearchInput()
                    end,
                },
            },
        },
        show_parent = self,
    }

    local title_h = widgetHeight(title_bar, Screen:scaleBySize(64))
    local search_h = widgetHeight(search_bar, Screen:scaleBySize(48))
    local approx_footer_h = Screen:scaleBySize(48)
    local approx_body_h = math.max(100, screen_h - title_h - search_h - approx_footer_h)

    local footer_bar = ButtonTable:new{
        width = screen_w,
        buttons = self:buildFooterButtons(approx_body_h),
        show_parent = self,
    }
    local footer_h = widgetHeight(footer_bar, approx_footer_h)
    local body_h = math.max(100, screen_h - title_h - search_h - footer_h)

    local body_widget
    if self.view_mode == "result" then
        body_widget = self:buildResultBody(screen_w, body_h)
    else
        body_widget = self:buildHistoryBody(screen_w, body_h)
    end

    self[1] = FrameContainer:new{
        width = screen_w,
        height = screen_h,
        bordersize = 0,
        padding = 0,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{
            align = "left",
            title_bar,
            search_bar,
            body_widget,
            footer_bar,
        },
    }

    UIManager:setDirty(self, "ui")
end

function ZhDictWindow:onNextResult()
    if self.view_mode == "result" then
        if self.result_index < #self.results then
            self.result_index = self.result_index + 1
            self:rebuildUI()
        end
    else
        local items = self.history and self.history:list() or {}
        local per_page = self:historyPerPage(math.max(100, Screen:getHeight() - Screen:scaleBySize(160)))
        local total_pages = math.max(1, math.ceil(#items / per_page))
        if self.history_page < total_pages then
            self.history_page = self.history_page + 1
            self:rebuildUI()
        end
    end
    return true
end

function ZhDictWindow:onPrevResult()
    if self.view_mode == "result" then
        if self.result_index > 1 then
            self.result_index = self.result_index - 1
            self:rebuildUI()
        end
    else
        if self.history_page > 1 then
            self.history_page = self.history_page - 1
            self:rebuildUI()
        end
    end
    return true
end

function ZhDictWindow:onShow()
    UIManager:setDirty(self, "ui")
    if not self.auto_input_shown and self.get_options().auto_input then
        self.auto_input_shown = true
        UIManager:nextTick(function()
            self:openSearchInput()
        end)
    end
    return true
end

function ZhDictWindow:onCloseWidget()
    self:freeScrollWidget()
end

function ZhDictWindow:onClose()
    UIManager:close(self)
    if self.on_close then
        self.on_close()
    end
    return true
end

return ZhDictWindow
