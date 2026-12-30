-- Settings, guide, license, language picker, and OTA updater UI attached to ZhDictWindow.
return function(ZhDictWindow, ctx)
    local Blitbuffer = ctx.Blitbuffer
    local BottomContainer = ctx.BottomContainer
    local ButtonDialog = ctx.ButtonDialog
    local CenterContainer = ctx.CenterContainer
    local Font = ctx.Font
    local FrameContainer = ctx.FrameContainer
    local Geom = ctx.Geom
    local HorizontalGroup = ctx.HorizontalGroup
    local HorizontalSpan = ctx.HorizontalSpan
    local IconWidget = ctx.IconWidget
    local OverlapGroup = ctx.OverlapGroup
    local TextBoxWidget = ctx.TextBoxWidget
    local TextWidget = ctx.TextWidget
    local UIManager = ctx.UIManager
    local VerticalGroup = ctx.VerticalGroup
    local VerticalSpan = ctx.VerticalSpan
    local Downloader = ctx.Downloader
    local Screen = ctx.Screen
    local isColorDevice = ctx.isColorDevice
    local widgetHeight = ctx.widgetHeight
    local COLOR_TEXT_MUTED = ctx.COLOR_TEXT_MUTED
    local DIRECTION_ORDER = ctx.DIRECTION_ORDER
    local DISPLAY_SCRIPT_ORDER = ctx.DISPLAY_SCRIPT_ORDER
    local FONT_SIZE_ORDER = ctx.FONT_SIZE_ORDER
    local BODY_FONT_PX_MIN = ctx.BODY_FONT_PX_MIN
    local BODY_FONT_PX_MAX = ctx.BODY_FONT_PX_MAX
    local BODY_FONT_PX_STEP = ctx.BODY_FONT_PX_STEP
    local applyButtonStyle = ctx.applyButtonStyle
    local makeSeparator = ctx.makeSeparator
    local makeCard = ctx.makeCard
    local TappableBox = ctx.TappableBox

    local function runTrappedSubprocess(Trapper, InfoMessage, task_fn, message_text)
        local trap_msg = InfoMessage:new{ text = message_text }
        UIManager:show(trap_msg)
        if type(UIManager.forceRePaint) == "function" then
            UIManager:forceRePaint()
        end
        local completed, payload = Trapper:dismissableRunInSubprocess(task_fn, trap_msg)
        trap_msg.dismiss_callback = nil
        UIManager:close(trap_msg)
        if type(UIManager.forceRePaint) == "function" then
            UIManager:forceRePaint()
        end
        return completed, payload
    end

function ZhDictWindow:openDataLicensePage()
    local ok, TextViewer = pcall(require, "ui/widget/textviewer")
    if not ok or not TextViewer then
        self:showInfo(self:t("Data and license"), 3)
        return
    end
    local body = table.concat({
        "教育部國語辭典資料與授權",
        "",
        "官方索引更新：2026-10-1（民國 115-10-1）",
        "資料版本與出版期次是不同概念。",
        "",
        "教育部重編國語辭典修訂本（萌典）",
        "資料版：2015_20260929",
        "版次：臺灣學術網路第六版（中華民國 110 年 11 月）",
        "規模：約 161,182 字頭",
        "",
        "國語辭典簡編本",
        "資料版：2014_20260929",
        "版次：臺灣學術網路第三版（中華民國 110 年 11 月）",
        "規模：約 44,445 字頭",
        "",
        "國語小字典",
        "資料版：2019_20260929",
        "版次：臺灣學術網路第四版（中華民國 110 年 7 月）",
        "規模：約 4,311 字頭",
        "",
        "成語典",
        "資料版：2020_20260929",
        "規模：5,489 條成語",
        "",
        "授權",
        "創用 CC 姓名標示－禁止改作 臺灣 3.0",
        "授權標示：CC BY-ND 3.0 TW",
        "條目資料不得改寫、刪節、轉簡體或重新標成 AGPL。",
        "程式碼採 AGPL，不代表教育部字典資料採同一授權。",
        "",
        "官方資料索引",
        "https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/respub/index.html",
    }, "\n")
    local viewer
    viewer = TextViewer:new{
        title = self:t("Data and license"),
        text = body,
        width = math.floor(Screen:getWidth() * 0.92),
        height = math.floor(Screen:getHeight() * 0.86),
        show_menu = false,
        buttons_table = {
            { {
                text = self:t("Back"),
                callback = function()
                    if viewer.onClose then
                        viewer:onClose()
                    else
                        UIManager:close(viewer)
                    end
                    self:openDictionaryPicker(true)
                end,
            } },
        },
    }
    UIManager:show(viewer)
end

function ZhDictWindow:uiLangLabel(code)
    if code == "zh_TW" then
        return "繁體中文"
    elseif code == "zh_CN" then
        return "简体中文"
    elseif code == "en" then
        return "English"
    elseif code == "ja" then
        return "日本語"
    elseif code == "ko" then
        return "한국어"
    end
    return self:t("Follow KOReader")
end

function ZhDictWindow:openLanguagePicker()
    self:closeInlineKeyboard()
    local opts = self.get_options()
    local current = opts.ui_lang or "auto"
    local sizes = self:getFontSizes()
    local btn_fs = math.min(sizes.ui_px, 21)
    local picker
    local choices = {
        { code = "auto", label = self:t("Follow KOReader") },
        { code = "zh_TW", label = "繁體中文" },
        { code = "zh_CN", label = "简体中文" },
        { code = "en", label = "English" },
        { code = "ja", label = "日本語" },
        { code = "ko", label = "한국어" },
    }
    local rows = {}
    for i = 1, #choices do
        local c = choices[i]
        local prefix = (current == c.code) and "✓ " or "   "
        rows[#rows + 1] = {
            {
                text = prefix .. c.label,
                align = "left",
                font_size = btn_fs,
                callback = function()
                    UIManager:close(picker)
                    self.set_option("ui_lang", c.code)
                    self:rebuildUI()
                    self:openSettingsMenu()
                end,
            },
        }
    end
    rows[#rows + 1] = {
        {
            text = self:t("Close"),
            font_size = btn_fs,
            callback = function()
                UIManager:close(picker)
                self:openSettingsMenu()
            end,
        },
    }
    applyButtonStyle(rows, btn_fs, self:getUiFaceName())
    picker = ButtonDialog:new{
        title = self:t("UI language"),
        buttons = rows,
    }
    UIManager:show(picker)
end

    local function paginateCards(cards, avail_h, gap, fallback_h)
        if #cards == 0 then
            return { {} }
        end
        local heights = {}
        local total_h = 0
        for i = 1, #cards do
            local h = widgetHeight(cards[i], fallback_h)
            heights[i] = h
            total_h = total_h + h + ((i > 1) and gap or 0)
        end
        if total_h <= avail_h then
            return { cards }
        end
        local pages = {}
        local cur_page = {}
        local used = 0
        for i = 1, #cards do
            local h = heights[i]
            local needed = (#cur_page > 0) and (gap + h) or h
            if #cur_page > 0 and (used + needed) > avail_h then
                pages[#pages + 1] = cur_page
                cur_page = { cards[i] }
                used = h
            else
                cur_page[#cur_page + 1] = cards[i]
                used = used + needed
            end
        end
        if #cur_page > 0 then
            pages[#pages + 1] = cur_page
        end
        return pages
    end

    local function buildInlinePager(self, width, page, total_pages, sizes, ui_face_name, theme, on_prev, on_next)
        local gap = Screen:scaleBySize(10)
        local side_w = math.min(Screen:scaleBySize(124), math.floor(width * 0.34))
        local mid_w = math.max(Screen:scaleBySize(56), width - side_w * 2 - gap * 2)
        local prev_enabled = page > 1
        local next_enabled = page < total_pages
        local pager_h = Screen:scaleBySize(38)
        local row = HorizontalGroup:new{
            align = "center",
            self:buildChoicePill(
                self:t("Prev page"),
                {
                    width = side_w,
                    bordersize = 1, -- unscaled_size_check: ignore
                    color = prev_enabled and theme.border_dark or Blitbuffer.COLOR_LIGHT_GRAY,
                    background = Blitbuffer.COLOR_WHITE,
                    bold = prev_enabled,
                    padding_v = 4,
                    enabled = prev_enabled,
                },
                sizes,
                ui_face_name,
                prev_enabled and on_prev or nil
            ),
            HorizontalSpan:new{ width = gap },
            CenterContainer:new{
                dimen = Geom:new{ w = mid_w, h = pager_h },
                TextWidget:new{
                    text = string.format("%d / %d", page, total_pages),
                    face = self:getUiFace(math.max(14, sizes.banner_px)),
                    bold = true,
                    fgcolor = Blitbuffer.COLOR_BLACK,
                },
            },
            HorizontalSpan:new{ width = gap },
            self:buildChoicePill(
                self:t("Next page"),
                {
                    width = side_w,
                    bordersize = 1, -- unscaled_size_check: ignore
                    color = next_enabled and theme.border_dark or Blitbuffer.COLOR_LIGHT_GRAY,
                    background = Blitbuffer.COLOR_WHITE,
                    bold = next_enabled,
                    padding_v = 4,
                    enabled = next_enabled,
                },
                sizes,
                ui_face_name,
                next_enabled and on_next or nil
            ),
        }
        return FrameContainer:new{
            width = width,
            bordersize = 0,
            padding_top = Screen:scaleBySize(4),
            padding_bottom = Screen:scaleBySize(4),
            padding_left = 0,
            padding_right = 0,
            margin = 0,
            background = Blitbuffer.COLOR_WHITE,
            row,
        }
    end

    local function wrapPaginatedBody(self, content_w, outer_pad, inner_w, body_h, top_items, cards, cur_page, opts)
        local card_gap = Screen:scaleBySize(opts.card_gap or 6)
        local top_h = widgetHeight(VerticalGroup:new(top_items), Screen:scaleBySize(64))
        local raw_avail = math.max(Screen:scaleBySize(80), body_h - top_h - Screen:scaleBySize(4))
        local total_h = 0
        for i = 1, #cards do
            total_h = total_h + widgetHeight(cards[i], Screen:scaleBySize(120)) + ((i > 1) and card_gap or 0)
        end

        local pages
        local needs_pager = (total_h > raw_avail)
        if needs_pager then
            local pager_reserve = Screen:scaleBySize(48)
            local card_avail = math.max(Screen:scaleBySize(80), body_h - top_h - pager_reserve)
            pages = paginateCards(cards, card_avail, card_gap, Screen:scaleBySize(120))
            if #pages <= 1 then
                needs_pager = false
            end
        else
            pages = { cards }
        end

        local total_pages = #pages
        local page = math.max(1, math.min(total_pages, tonumber(cur_page) or 1))
        local visible = pages[page] or {}

        local col_items = { align = "left" }
        for i = 1, #top_items do
            col_items[#col_items + 1] = top_items[i]
        end
        for i = 1, #visible do
            if i > 1 then
                col_items[#col_items + 1] = VerticalSpan:new{ width = card_gap }
            end
            col_items[#col_items + 1] = visible[i]
        end

        local main_col = FrameContainer:new{
            width = content_w,
            height = body_h,
            bordersize = 0,
            padding_top = 0,
            padding_bottom = 0,
            padding_left = outer_pad,
            padding_right = outer_pad,
            margin = 0,
            background = Blitbuffer.COLOR_WHITE,
            VerticalGroup:new(col_items),
        }

        local prev_cb, next_cb
        local container = main_col
        if needs_pager and total_pages > 1 then
            prev_cb = function()
                if page > 1 then
                    opts.on_page(page - 1)
                end
            end
            next_cb = function()
                if page < total_pages then
                    opts.on_page(page + 1)
                end
            end
            local pager = buildInlinePager(
                self,
                inner_w,
                page,
                total_pages,
                opts.sizes,
                opts.ui_face_name,
                opts.theme,
                prev_cb,
                next_cb
            )
            container = OverlapGroup:new{
                dimen = Geom:new{ w = content_w, h = body_h },
                main_col,
                BottomContainer:new{
                    dimen = Geom:new{ w = content_w, h = body_h },
                    FrameContainer:new{
                        width = content_w,
                        bordersize = 0,
                        padding_top = 0,
                        padding_bottom = 0,
                        padding_left = outer_pad,
                        padding_right = outer_pad,
                        margin = 0,
                        background = Blitbuffer.COLOR_WHITE,
                        pager,
                    },
                },
            }
        end

        return container, {
            page = page,
            total_pages = total_pages,
            visible_card_count = #visible,
            prev_page_callback = prev_cb,
            next_page_callback = next_cb,
        }
    end

function ZhDictWindow:openSettingsMenu(tab)
    self:closeInlineKeyboard()
    if self.view_mode ~= "settings" then
        if self.view_mode == "result" and self.current_query then
            self.settings_return_view = "result"
        elseif self.view_mode == "dict_mgr" then
            self.settings_return_view = "dict_mgr"
        else
            self.settings_return_view = "home"
        end
        self.settings_page = 1
    end
    if tab == "appearance" or tab == "chinese" then
        if self.settings_tab ~= tab then
            self.settings_page = 1
        end
        self.settings_tab = tab
    elseif self.view_mode ~= "settings" then
        self.settings_tab = "appearance"
    end
    self.view_mode = "settings"
    self:rebuildUI()
end

function ZhDictWindow:buildSettingsBody(content_w, body_h)
    local sizes = self:getFontSizes()
    local ui_face_name = self:getUiFaceName()
    local opts = self.get_options()
    local theme = self:getTheme()
    local outer_pad = Screen:scaleBySize(16)
    local inner_w = math.max(180, content_w - outer_pad * 2)
    local card_pad_h = Screen:scaleBySize(16)
    local card_inner_w = math.max(140, inner_w - card_pad_h * 2 - Screen:scaleBySize(2))
    local active_tab = (self.settings_tab == "chinese") and "chinese" or "appearance"
    self.settings_tab = active_tab

    local state = {
        tab = active_tab,
        tabs = {},
        font_presets = {},
        stepper = {},
        font_pickers = {},
        reset_fonts_callback = nil,
        language_callback = nil,
        direction_buttons = {},
        variants_toggle = nil,
        erhua_toggle = nil,
        script_buttons = {},
        moe_layout_buttons = nil,
    }

    local switch_appearance = function()
        self.settings_tab = "appearance"
        self.settings_page = 1
        self:rebuildUI()
    end
    local switch_chinese = function()
        self.settings_tab = "chinese"
        self.settings_page = 1
        self:rebuildUI()
    end

    local tab_specs = {
        {
            key = "appearance",
            label = self:t("Appearance & language"),
            active = (active_tab == "appearance"),
            callback = switch_appearance,
        },
        {
            key = "chinese",
            label = self:t("Chinese lookup"),
            active = (active_tab == "chinese"),
            callback = switch_chinese,
        },
    }
    state.tabs.appearance = tab_specs[1]
    state.tabs.chinese = tab_specs[2]

    local seg_bar = self:buildSegmentedBar(inner_w, tab_specs, sizes, ui_face_name)
    local top_items = {
        align = "left",
        VerticalSpan:new{ width = Screen:scaleBySize(6) },
        seg_bar,
        VerticalSpan:new{ width = Screen:scaleBySize(8) },
    }
    local cards = {}

    local function applyOption(fn)
        fn()
        self:rebuildUI()
    end

    local function buildPillRow(specs, gap_dp)
        local gap = Screen:scaleBySize(gap_dp or 8)
        local n = #specs
        local w = math.max(52, math.floor((card_inner_w - gap * (n - 1)) / n))
        local row_items = { align = "center" }
        for i = 1, n do
            local sp = specs[i]
            if i > 1 then
                row_items[#row_items + 1] = HorizontalSpan:new{ width = gap }
            end
            local is_on = sp.active == true
            row_items[#row_items + 1] = self:buildChoicePill(
                is_on and ("✓ " .. sp.label) or sp.label,
                is_on and {
                    width = w,
                    bordersize = 2, -- unscaled_size_check: ignore
                    color = theme.active_border,
                    background = theme.active_bg,
                    bold = true,
                    padding_v = 4,
                    enabled = sp.enabled,
                } or {
                    width = w,
                    bordersize = 1, -- unscaled_size_check: ignore
                    color = theme.border,
                    background = Blitbuffer.COLOR_WHITE,
                    bold = false,
                    padding_v = 4,
                    enabled = sp.enabled,
                },
                sizes,
                ui_face_name,
                sp.callback
            )
        end
        return HorizontalGroup:new(row_items)
    end

    local function buildActionRow(label_text, sub_text, pill_label, pill_opts, cb)
        local pill_w = math.min(Screen:scaleBySize(108), math.floor(card_inner_w * 0.30))
        local gap = Screen:scaleBySize(10)
        local left_w = math.max(80, card_inner_w - pill_w - gap)
        local text_nodes = {
            align = "left",
            TextWidget:new{
                text = label_text,
                face = self:getUiFace(sizes.ui_px),
                bold = false,
                fgcolor = Blitbuffer.COLOR_BLACK,
                max_width = left_w,
            },
        }
        if sub_text and sub_text ~= "" then
            text_nodes[#text_nodes + 1] = VerticalSpan:new{ width = Screen:scaleBySize(1) }
            text_nodes[#text_nodes + 1] = TextWidget:new{
                text = sub_text,
                face = self:getUiFace(math.max(13, sizes.banner_px - 2)),
                fgcolor = COLOR_TEXT_MUTED,
                max_width = left_w,
            }
        end
        local left_box = TappableBox:new{
            FrameContainer:new{
                width = left_w,
                bordersize = 0,
                padding = 0,
                margin = 0,
                background = Blitbuffer.COLOR_WHITE,
                VerticalGroup:new(text_nodes),
            },
            on_tap = cb,
            on_hold = cb,
        }
        local merged_pill = {}
        for k, v in pairs(pill_opts or {}) do merged_pill[k] = v end
        merged_pill.width = pill_w
        if merged_pill.padding_v == nil then
            merged_pill.padding_v = 4
        end
        local pill = self:buildChoicePill(pill_label, merged_pill, sizes, ui_face_name, cb)
        return HorizontalGroup:new{
            align = "center",
            left_box,
            HorizontalSpan:new{ width = gap },
            pill,
        }
    end

    if active_tab == "appearance" then
        local preset_specs = {}
        for i = 1, #FONT_SIZE_ORDER do
            local key = FONT_SIZE_ORDER[i]
            local cb = function()
                applyOption(function()
                    self.set_option("font_size", key)
                    self.set_option("body_font_size", nil)
                end)
            end
            preset_specs[i] = {
                key = key,
                label = self:fontSizeLabel(key),
                active = (opts.font_size == key),
                callback = cb,
            }
            state.font_presets[i] = preset_specs[i]
        end

        local minus_cb = function()
            applyOption(function()
                self.set_option("body_font_size", math.max(BODY_FONT_PX_MIN, sizes.def_px - BODY_FONT_PX_STEP))
            end)
        end
        local reset_size_cb = function()
            applyOption(function()
                self.set_option("body_font_size", nil)
            end)
        end
        local plus_cb = function()
            applyOption(function()
                self.set_option("body_font_size", math.min(BODY_FONT_PX_MAX, sizes.def_px + BODY_FONT_PX_STEP))
            end)
        end
        local body_size_label = string.format(self:t("%s: %s"), self:t("Body size"), tostring(sizes.def_px))
        state.stepper = {
            minus = { text = "- 2", enabled = (sizes.def_px > BODY_FONT_PX_MIN), callback = minus_cb },
            value = { text = body_size_label, callback = reset_size_cb },
            plus = { text = "+ 2", enabled = (sizes.def_px < BODY_FONT_PX_MAX), callback = plus_cb },
        }

        local step_gap = Screen:scaleBySize(8)
        local step_side_w = math.min(Screen:scaleBySize(84), math.floor(card_inner_w * 0.24))
        local step_mid_w = math.max(80, card_inner_w - step_side_w * 2 - step_gap * 2)
        local stepper_row = HorizontalGroup:new{
            align = "center",
            self:buildChoicePill("- 2", {
                width = step_side_w,
                bordersize = 1, -- unscaled_size_check: ignore
                color = (sizes.def_px > BODY_FONT_PX_MIN) and Blitbuffer.COLOR_DARK_GRAY or Blitbuffer.COLOR_LIGHT_GRAY,
                bold = true,
                padding_v = 5,
                enabled = (sizes.def_px > BODY_FONT_PX_MIN),
            }, sizes, ui_face_name, minus_cb),
            HorizontalSpan:new{ width = step_gap },
            self:buildChoicePill(body_size_label, {
                width = step_mid_w,
                bordersize = 1, -- unscaled_size_check: ignore
                color = Blitbuffer.COLOR_GRAY,
                background = Blitbuffer.COLOR_LIGHT_GRAY,
                padding_v = 5,
            }, sizes, ui_face_name, reset_size_cb),
            HorizontalSpan:new{ width = step_gap },
            self:buildChoicePill("+ 2", {
                width = step_side_w,
                bordersize = 1, -- unscaled_size_check: ignore
                color = (sizes.def_px < BODY_FONT_PX_MAX) and Blitbuffer.COLOR_DARK_GRAY or Blitbuffer.COLOR_LIGHT_GRAY,
                bold = true,
                padding_v = 5,
                enabled = (sizes.def_px < BODY_FONT_PX_MAX),
            }, sizes, ui_face_name, plus_cb),
        }

        local size_card_body = VerticalGroup:new{
            align = "left",
            TextWidget:new{
                text = self:t("Text size"),
                face = self:getUiFace(sizes.ui_px),
                bold = true,
                fgcolor = Blitbuffer.COLOR_BLACK,
                max_width = card_inner_w,
            },
            VerticalSpan:new{ width = Screen:scaleBySize(5) },
            buildPillRow(preset_specs, 8),
            VerticalSpan:new{ width = Screen:scaleBySize(5) },
            stepper_row,
            VerticalSpan:new{ width = Screen:scaleBySize(3) },
            TextWidget:new{
                text = self:t("Tap the size to reset to preset"),
                face = self:getUiFace(math.max(12, sizes.banner_px - 3)),
                fgcolor = COLOR_TEXT_MUTED,
                max_width = card_inner_w,
            },
        }
        cards[#cards + 1] = makeCard(size_card_body, inner_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 7,
            padding_bottom = 7,
            padding_left = 14,
            padding_right = 14,
        })

        local ui_font_cb = function()
            self:openFontPicker("ui_font", 1)
        end
        local body_font_cb = function()
            self:openFontPicker("body_font", 1)
        end
        state.font_pickers.ui_font = { label = self:fontShortLabel("ui_font"), callback = ui_font_cb }
        state.font_pickers.body_font = { label = self:fontShortLabel("body_font"), callback = body_font_cb }

        local has_custom_font = (type(opts.ui_font) == "string" and opts.ui_font ~= "")
            or (type(opts.body_font) == "string" and opts.body_font ~= "")
        local fonts_header
        if has_custom_font then
            local reset_cb = function()
                applyOption(function()
                    self.set_option("ui_font", nil)
                    self.set_option("body_font", nil)
                end)
            end
            state.reset_fonts_callback = reset_cb
            local reset_w = math.min(Screen:scaleBySize(148), math.floor(card_inner_w * 0.44))
            local hdr_gap = Screen:scaleBySize(8)
            local hdr_left_w = math.max(60, card_inner_w - reset_w - hdr_gap)
            fonts_header = HorizontalGroup:new{
                align = "center",
                FrameContainer:new{
                    width = hdr_left_w,
                    bordersize = 0,
                    padding = 0,
                    margin = 0,
                    background = Blitbuffer.COLOR_WHITE,
                    TextWidget:new{
                        text = self:t("Fonts"),
                        face = self:getUiFace(sizes.ui_px),
                        bold = true,
                        fgcolor = Blitbuffer.COLOR_BLACK,
                        max_width = hdr_left_w,
                    },
                },
                HorizontalSpan:new{ width = hdr_gap },
                self:buildChoicePill(
                    self:t("Reset default fonts"),
                    {
                        width = reset_w,
                        bordersize = 1, -- unscaled_size_check: ignore
                        color = Blitbuffer.COLOR_DARK_GRAY,
                        font_size = math.max(13, sizes.banner_px - 2),
                        padding_v = 4,
                    },
                    sizes,
                    ui_face_name,
                    reset_cb
                ),
            }
        else
            fonts_header = TextWidget:new{
                text = self:t("Fonts"),
                face = self:getUiFace(sizes.ui_px),
                bold = true,
                fgcolor = Blitbuffer.COLOR_BLACK,
                max_width = card_inner_w,
            }
        end

        local font_nodes = {
            align = "left",
            fonts_header,
            VerticalSpan:new{ width = Screen:scaleBySize(5) },
            buildActionRow(
                self:t("UI font"),
                self:fontShortLabel("ui_font"),
                self:t("Choose"),
                { bordersize = 1, color = Blitbuffer.COLOR_DARK_GRAY }, -- unscaled_size_check: ignore
                ui_font_cb
            ),
            VerticalSpan:new{ width = Screen:scaleBySize(5) },
            makeSeparator(card_inner_w, Blitbuffer.COLOR_LIGHT_GRAY, 1),
            VerticalSpan:new{ width = Screen:scaleBySize(5) },
            buildActionRow(
                self:t("Body font"),
                self:fontShortLabel("body_font"),
                self:t("Choose"),
                { bordersize = 1, color = Blitbuffer.COLOR_DARK_GRAY }, -- unscaled_size_check: ignore
                body_font_cb
            ),
        }
        cards[#cards + 1] = makeCard(VerticalGroup:new(font_nodes), inner_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 7,
            padding_bottom = 7,
            padding_left = 14,
            padding_right = 14,
        })

        local lang_cb = function()
            self:openLanguagePicker()
        end
        state.language_callback = lang_cb
        local lang_card_body = buildActionRow(
            self:t("UI language"),
            self:uiLangLabel(opts.ui_lang),
            self:t("Switch"),
            { bordersize = 1, color = theme.border_dark }, -- unscaled_size_check: ignore
            lang_cb
        )
        cards[#cards + 1] = makeCard(lang_card_body, inner_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = theme.border,
            padding_top = 7,
            padding_bottom = 7,
            padding_left = 14,
            padding_right = 14,
        })
        if isColorDevice and isColorDevice() then
            local cur_color = opts.color_ui or "auto"
            local color_specs = {
                {
                    key = "auto",
                    label = self:t("Auto (color ink)"),
                    active = (cur_color ~= "bw"),
                    callback = function()
                        applyOption(function()
                            self.set_option("color_ui", "auto")
                        end)
                    end,
                },
                {
                    key = "bw",
                    label = self:t("B&W only"),
                    active = (cur_color == "bw"),
                    callback = function()
                        applyOption(function()
                            self.set_option("color_ui", "bw")
                        end)
                    end,
                },
            }
            local color_card_body = VerticalGroup:new{
                align = "left",
                TextWidget:new{
                    text = self:t("Color UI theme"),
                    face = self:getUiFace(sizes.ui_px),
                    bold = true,
                    fgcolor = Blitbuffer.COLOR_BLACK,
                    max_width = card_inner_w,
                },
                VerticalSpan:new{ width = Screen:scaleBySize(2) },
                TextBoxWidget:new{
                    text = self:t("Soft accents on color e-ink; B&W devices always stay high-contrast"),
                    face = self:getUiFace(math.max(13, sizes.banner_px - 2)),
                    fgcolor = COLOR_TEXT_MUTED,
                    width = card_inner_w,
                    alignment = "left",
                },
                VerticalSpan:new{ width = Screen:scaleBySize(6) },
                buildPillRow(color_specs, 8),
            }
            cards[#cards + 1] = makeCard(color_card_body, inner_w, {
                radius = 12, -- unscaled_size_check: ignore
                bordersize = 1, -- unscaled_size_check: ignore
                color = theme.border,
                padding_top = 7,
                padding_bottom = 7,
                padding_left = 14,
                padding_right = 14,
            })
        end
    else
        top_items[#top_items + 1] = TextWidget:new{
            text = self:t("Chinese-only options; other languages are unchanged"),
            face = self:getUiFace(math.max(13, sizes.banner_px - 2)),
            fgcolor = COLOR_TEXT_MUTED,
            max_width = inner_w,
        }
        top_items[#top_items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(6) }

        local dir_labels = {
            both = self:t("Dir: Both"),
            s2t = self:t("Dir: S→T"),
            t2s = self:t("Dir: T→S"),
        }
        local dir_specs = {}
        for i = 1, #DIRECTION_ORDER do
            local dir = DIRECTION_ORDER[i]
            local cb = function()
                applyOption(function()
                    self.set_option("direction", dir)
                end)
            end
            dir_specs[i] = {
                key = dir,
                label = dir_labels[dir],
                active = (opts.direction == dir),
                callback = cb,
            }
            state.direction_buttons[i] = dir_specs[i]
        end
        local dir_card_body = VerticalGroup:new{
            align = "left",
            TextWidget:new{
                text = self:t("Conversion direction"),
                face = self:getUiFace(sizes.ui_px),
                bold = true,
                fgcolor = Blitbuffer.COLOR_BLACK,
                max_width = card_inner_w,
            },
            VerticalSpan:new{ width = Screen:scaleBySize(4) },
            TextBoxWidget:new{
                text = self:t("Examples: 图书馆 can also find 圖書館"),
                face = self:getUiFace(math.max(13, sizes.banner_px - 2)),
                fgcolor = COLOR_TEXT_MUTED,
                width = card_inner_w,
                alignment = "left",
            },
            VerticalSpan:new{ width = Screen:scaleBySize(6) },
            buildPillRow(dir_specs, 8),
        }
        cards[#cards + 1] = makeCard(dir_card_body, inner_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 8,
            padding_bottom = 8,
            padding_left = 14,
            padding_right = 14,
        })

        local variants_cb = function()
            applyOption(function()
                self.toggle_option("variants")
            end)
        end
        local erhua_cb = function()
            applyOption(function()
                self.toggle_option("erhua")
            end)
        end
        state.variants_toggle = { active = (opts.variants == true), callback = variants_cb }
        state.erhua_toggle = { active = (opts.erhua == true), callback = erhua_cb }

        local function togglePillOpts(on)
            if on then
                return { bordersize = 2, color = Blitbuffer.COLOR_BLACK, background = Blitbuffer.COLOR_WHITE, bold = true } -- unscaled_size_check: ignore
            end
            return { bordersize = 1, color = Blitbuffer.COLOR_GRAY, background = Blitbuffer.COLOR_LIGHT_GRAY, bold = false } -- unscaled_size_check: ignore
        end

        local tol_card_body = VerticalGroup:new{
            align = "left",
            TextWidget:new{
                text = self:t("Smart tolerance"),
                face = self:getUiFace(sizes.ui_px),
                bold = true,
                fgcolor = Blitbuffer.COLOR_BLACK,
                max_width = card_inner_w,
            },
            VerticalSpan:new{ width = Screen:scaleBySize(6) },
            buildActionRow(
                self:t("Taiwan & variant characters"),
                nil,
                opts.variants and ("✓ " .. self:t("On")) or self:t("Off"),
                togglePillOpts(opts.variants),
                variants_cb
            ),
            VerticalSpan:new{ width = Screen:scaleBySize(6) },
            makeSeparator(card_inner_w, Blitbuffer.COLOR_LIGHT_GRAY, 1),
            VerticalSpan:new{ width = Screen:scaleBySize(6) },
            buildActionRow(
                self:t("Strip trailing erhua (兒/儿)"),
                nil,
                opts.erhua and ("✓ " .. self:t("On")) or self:t("Off"),
                togglePillOpts(opts.erhua),
                erhua_cb
            ),
        }
        cards[#cards + 1] = makeCard(tol_card_body, inner_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 8,
            padding_bottom = 8,
            padding_left = 14,
            padding_right = 14,
        })

        local script_labels = {
            raw = self:t("Script: Raw"),
            trad = self:t("Script: Trad"),
            simp = self:t("Script: Simp"),
        }
        local cur_script = opts.display_script or "raw"
        local script_specs = {}
        for i = 1, #DISPLAY_SCRIPT_ORDER do
            local sk = DISPLAY_SCRIPT_ORDER[i]
            local cb = function()
                applyOption(function()
                    self.set_option("display_script", sk)
                end)
            end
            script_specs[i] = {
                key = sk,
                label = script_labels[sk],
                active = (cur_script == sk),
                callback = cb,
            }
            state.script_buttons[i] = script_specs[i]
        end
        local script_card_items = {
            align = "left",
            TextWidget:new{
                text = self:t("Definition display"),
                face = self:getUiFace(sizes.ui_px),
                bold = true,
                fgcolor = Blitbuffer.COLOR_BLACK,
                max_width = card_inner_w,
            },
            VerticalSpan:new{ width = Screen:scaleBySize(4) },
            TextBoxWidget:new{
                text = self:t("Display only: does not change dictionary matching"),
                face = self:getUiFace(math.max(13, sizes.banner_px - 2)),
                fgcolor = COLOR_TEXT_MUTED,
                width = card_inner_w,
                alignment = "left",
            },
            VerticalSpan:new{ width = Screen:scaleBySize(6) },
            buildPillRow(script_specs, 8),
        }
        cards[#cards + 1] = makeCard(VerticalGroup:new(script_card_items), inner_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 8,
            padding_bottom = 8,
            padding_left = 14,
            padding_right = 14,
        })
        if self:isCreVerticalSupported() then
            local cur_layout = (opts.moe_layout == "vertical") and "vertical" or "horizontal"
            local layout_order = { "horizontal", "vertical" }
            local layout_labels = {
                horizontal = self:t("Horizontal"),
                vertical = self:t("Vertical"),
            }
            local layout_specs = {}
            for i = 1, #layout_order do
                local lk = layout_order[i]
                local cb = function()
                    applyOption(function()
                        self.set_option("moe_layout", lk)
                    end)
                end
                layout_specs[i] = {
                    key = lk,
                    label = layout_labels[lk],
                    active = (cur_layout == lk),
                    callback = cb,
                }
            end
            state.moe_layout_buttons = layout_specs
            local layout_card_body = VerticalGroup:new{
                align = "left",
                TextWidget:new{
                    text = self:t("MOE dictionary layout"),
                    face = self:getUiFace(sizes.ui_px),
                    bold = true,
                    fgcolor = Blitbuffer.COLOR_BLACK,
                    max_width = card_inner_w,
                },
                VerticalSpan:new{ width = Screen:scaleBySize(3) },
                TextBoxWidget:new{
                    text = self:t("Applies to the 4 MOE Chinese dictionaries"),
                    face = self:getUiFace(math.max(13, sizes.banner_px - 2)),
                    fgcolor = COLOR_TEXT_MUTED,
                    width = card_inner_w,
                    alignment = "left",
                },
                VerticalSpan:new{ width = Screen:scaleBySize(6) },
                buildPillRow(layout_specs, 8),
            }
            cards[#cards + 1] = makeCard(layout_card_body, inner_w, {
                radius = 12, -- unscaled_size_check: ignore
                bordersize = 1, -- unscaled_size_check: ignore
                color = Blitbuffer.COLOR_GRAY,
                padding_top = 8,
                padding_bottom = 8,
                padding_left = 14,
                padding_right = 14,
            })
        end
    end

    local body_widget, page_meta = wrapPaginatedBody(
        self,
        content_w,
        outer_pad,
        inner_w,
        body_h,
        top_items,
        cards,
        self.settings_page,
        {
            card_gap = 6,
            sizes = sizes,
            ui_face_name = ui_face_name,
            theme = theme,
            on_page = function(target_page)
                self.settings_page = target_page
                self:rebuildUI()
            end,
        }
    )
    self.settings_page = page_meta.page
    state.page = page_meta.page
    state.total_pages = page_meta.total_pages
    state.visible_card_count = page_meta.visible_card_count
    state.prev_page_callback = page_meta.prev_page_callback
    state.next_page_callback = page_meta.next_page_callback
    self.last_settings_state = state

    return body_widget
end

function ZhDictWindow:buildGuideBody(content_w, body_h)
    local sizes = self:getFontSizes()
    local ui_face_name = self:getUiFaceName()
    local outer_pad = Screen:scaleBySize(16)
    local inner_w = math.max(180, content_w - outer_pad * 2)
    local card_pad_h = Screen:scaleBySize(16)
    local card_inner_w = math.max(140, inner_w - card_pad_h * 2 - Screen:scaleBySize(2))
    local active_tab = self.guide_tab or "start"
    if active_tab ~= "start" and active_tab ~= "tips" and active_tab ~= "dicts" then
        active_tab = "start"
    end
    self.guide_tab = active_tab

    local tab_specs = {
        {
            key = "start",
            label = self:t("Quick Start"),
            active = (active_tab == "start"),
            callback = function()
                self.guide_tab = "start"
                self.guide_page = 1
                self:rebuildUI()
            end,
        },
        {
            key = "tips",
            label = self:t("Search Tips"),
            active = (active_tab == "tips"),
            callback = function()
                self.guide_tab = "tips"
                self.guide_page = 1
                self:rebuildUI()
            end,
        },
        {
            key = "dicts",
            label = self:t("Dictionaries & License"),
            active = (active_tab == "dicts"),
            callback = function()
                self.guide_tab = "dicts"
                self.guide_page = 1
                self:rebuildUI()
            end,
        },
    }

    local seg_bar = self:buildSegmentedBar(inner_w, tab_specs, sizes, ui_face_name)
    local top_items = {
        align = "left",
        VerticalSpan:new{ width = Screen:scaleBySize(10) },
        seg_bar,
        VerticalSpan:new{ width = Screen:scaleBySize(10) },
    }
    local guide_cards = {}

    local card_defs
    if active_tab == "start" then
        card_defs = {
            { title = self:t("GUIDE_START_1_TITLE"), body = self:t("GUIDE_START_1_BODY") },
            { title = self:t("GUIDE_START_2_TITLE"), body = self:t("GUIDE_START_2_BODY") },
            { title = self:t("GUIDE_START_3_TITLE"), body = self:t("GUIDE_START_3_BODY") },
        }
    elseif active_tab == "tips" then
        card_defs = {
            { title = self:t("GUIDE_TIPS_1_TITLE"), body = self:t("GUIDE_TIPS_1_BODY") },
            { title = self:t("GUIDE_TIPS_2_TITLE"), body = self:t("GUIDE_TIPS_2_BODY") },
            { title = self:t("GUIDE_TIPS_3_TITLE"), body = self:t("GUIDE_TIPS_3_BODY") },
        }
    else
        card_defs = {
            { title = self:t("GUIDE_DICT_1_TITLE"), body = self:t("GUIDE_DICT_1_BODY") },
            { title = self:t("GUIDE_DICT_2_TITLE"), body = self:t("GUIDE_DICT_2_BODY") },
            {
                title = self:t("GUIDE_DICT_3_TITLE"),
                body = self:t("GUIDE_DICT_3_BODY"),
                action_label = self:t("Data and license"),
                action_callback = function()
                    self:openDataLicensePage()
                end,
            },
        }
    end

    local state = {
        tab = active_tab,
        tabs = {
            start = tab_specs[1],
            tips = tab_specs[2],
            dicts = tab_specs[3],
        },
        cards = {},
        return_to_picker = self.guide_return_to_picker == true,
        return_view = self.guide_return_view or "home",
    }

    local title_fs = math.min(sizes.ui_px, 21)
    local body_fs = math.max(14, math.min(sizes.banner_px, 18))

    for i = 1, #card_defs do
        local def = card_defs[i]
        local nodes = {
            align = "left",
            TextBoxWidget:new{
                text = def.title,
                face = self:getUiFace(title_fs),
                bold = true,
                fgcolor = Blitbuffer.COLOR_BLACK,
                width = card_inner_w,
                alignment = "left",
            },
            VerticalSpan:new{ width = Screen:scaleBySize(6) },
            TextBoxWidget:new{
                text = def.body,
                face = self:getUiFace(body_fs),
                fgcolor = COLOR_TEXT_MUTED,
                width = card_inner_w,
                alignment = "left",
            },
        }
        if def.action_label and def.action_callback then
            nodes[#nodes + 1] = VerticalSpan:new{ width = Screen:scaleBySize(10) }
            nodes[#nodes + 1] = self:buildChoicePill(
                def.action_label,
                {
                    width = math.min(Screen:scaleBySize(180), card_inner_w),
                    bordersize = 1, -- unscaled_size_check: ignore
                    color = Blitbuffer.COLOR_DARK_GRAY,
                },
                sizes,
                ui_face_name,
                def.action_callback
            )
        end
        guide_cards[#guide_cards + 1] = makeCard(VerticalGroup:new(nodes), inner_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 10,
            padding_bottom = 10,
            padding_left = 14,
            padding_right = 14,
        })
        state.cards[i] = {
            title = def.title,
            body = def.body,
            action_callback = def.action_callback,
        }
    end

    local body_widget, page_meta = wrapPaginatedBody(
        self,
        content_w,
        outer_pad,
        inner_w,
        body_h,
        top_items,
        guide_cards,
        self.guide_page,
        {
            card_gap = 8,
            sizes = sizes,
            ui_face_name = ui_face_name,
            theme = self:getTheme(),
            on_page = function(target_page)
                self.guide_page = target_page
                self:rebuildUI()
            end,
        }
    )
    self.guide_page = page_meta.page
    state.page = page_meta.page
    state.total_pages = page_meta.total_pages
    state.visible_card_count = page_meta.visible_card_count
    self.last_guide_state = state

    return body_widget
end

function ZhDictWindow:startPluginUpdateInstall(manifest)
    if not self.updater or type(manifest) ~= "table" then
        return
    end

    local function finishInstall(ok, res)
        if not ok then
            local code = tostring(res or "unknown")
            if code == "cancelled" then
                self:showInfo(self:t("Download cancelled."), 4)
            elseif code == "checksum_mismatch" or code == "size_mismatch" then
                self:showInfo(self:t("The downloaded file was incomplete or corrupted. Please try again."), 4)
            elseif code == "not_writable" or code == "missing_plugin_dir" or code == "symlink_path" then
                self:showInfo(self:t("Plugin directory is not writable. Please update manually."), 5)
            elseif code == "download_too_large" or code == "timeout" or code == "tls_error"
                or code == "write_failed" or code == "too_many_redirects" or code == "empty_response"
                or code == "archive_too_many_entries" or code == "archive_too_large" then
                self:showInfo(self:formatDownloadError(code), 5)
            else
                self:showInfo(string.format(self:t("Plugin update failed: %s"), code), 5)
            end
            return
        end
        local installed_ver = (type(res) == "table" and res.version) or manifest.version or ""
        self:showConfirm{
            text = string.format(
                self:t("Pocket Dictionary updated to v%s. Restart KOReader now to apply?"),
                installed_ver
            ),
            ok_text = self:t("Restart now"),
            cancel_text = self:t("Later"),
            ok_callback = function()
                if UIManager and type(UIManager.restartKOReader) == "function" then
                    UIManager:restartKOReader()
                end
            end,
        }
    end

    local zip_size = tonumber(manifest.zip_size_bytes) or 0
    if zip_size > 0 and self.updater and self.updater.parent_dir then
        local need = math.max(zip_size * 3, 2 * 1024 * 1024)
        if not self:checkDiskSpace(self.updater.parent_dir, need) then
            return
        end
    end

    local function runInstall()
        local ok_trap, Trapper = pcall(require, "ui/trapper")
        local can_trap = ok_trap and Trapper and type(Trapper.wrap) == "function"
            and type(Trapper.dismissableRunInSubprocess) == "function"
        local base_msg = string.format(
            self:t("Downloading Pocket Dictionary v%s...\nTap to cancel. Please keep Wi-Fi connected."),
            manifest.version or ""
        )

        if can_trap then
            Trapper:wrap(function()
                local ok_prep, session = self.updater:prepareUpdate(manifest)
                if not ok_prep then
                    finishInstall(false, session)
                    return
                end

                local watch_spec = {
                    dl_tmp = session.zip_path,
                    status_file = session.status_file,
                    pid_file = session.pid_file,
                    total_bytes = zip_size,
                    get_file_size = self.updater.getFileSize and function(p)
                        return self.updater:getFileSize(p) or 0
                    end or nil,
                    t = function(s) return self:t(s) end,
                }

                local completed, payload = self:runDownloadSubprocess(Trapper, base_msg, watch_spec, function()
                    Downloader.writeStatusFile(session.status_file, "downloading")
                    local ok_d, d_res = self.updater:downloadArchive(session, {
                        pid_file = session.pid_file,
                    })
                    if not ok_d then
                        return { ok = false, res = d_res }
                    end

                    Downloader.writeStatusFile(session.status_file, "verifying")
                    local ok_v, v_res = self.updater:verifyArchive(session)
                    if not ok_v then
                        return { ok = false, res = v_res }
                    end
                    local ok_e, e_res = self.updater:extractAndValidateArchive(session)
                    if not ok_e then
                        return { ok = false, res = e_res }
                    end

                    Downloader.writeStatusFile(session.status_file, "installing")
                    local ok_a, a_res = self.updater:applyUpdate(session)
                    return { ok = ok_a == true, res = a_res }
                end)

                if not completed then
                    self.updater:cleanupSession(session)
                    finishInstall(false, "cancelled")
                elseif type(payload) == "table" then
                    finishInstall(payload.ok, payload.res)
                else
                    self.updater:cleanupSession(session)
                    finishInstall(false, "install_failed")
                end
            end)
        else
            local ok, res = self.updater:installUpdate(manifest)
            finishInstall(ok, res)
        end
    end

    self:runWithNetwork(runInstall)
end

function ZhDictWindow:checkPluginUpdate()
    if not self.updater then
        self:showInfo(self:t("Plugin updater is unavailable."), 4)
        return
    end
    local writable, werr = self.updater:canSelfUpdate()
    if not writable then
        if werr == "symlink_path" then
            self:showInfo(self:t("Plugin directory uses symbolic links. Please update manually."), 5)
        else
            self:showInfo(self:t("Plugin directory is not writable. Please update manually."), 5)
        end
        return
    end

    local function handleResult(res, err)
        if not res then
            local code = tostring(err or "unknown")
            if code == "cancelled" then
                self:showInfo(self:t("Update check cancelled."), 3)
            elseif code == "http_404" then
                self:showInfo(self:t("No plugin update manifest published yet. Please check GitHub Releases."), 5)
            else
                self:showInfo(string.format(self:t("Could not check for plugin updates: %s"), code), 4)
            end
            return
        end
        if res.up_to_date then
            self:showInfo(string.format(
                self:t("Pocket Dictionary is up to date (v%s)."),
                res.current_version or ""
            ), 3)
            return
        end
        local manifest = res.manifest
        local locale = self:getActiveLocaleKey()
        local notes = self.updater.localizedNotes(manifest.release_notes_i18n, locale)
        local size_str = (self.dict_mgr and self.dict_mgr.formatSize and manifest.zip_size_bytes)
            and self.dict_mgr.formatSize(manifest.zip_size_bytes) or ""
        local lines = {
            string.format(
                self:t("Pocket Dictionary v%s is available (current: v%s)."),
                res.latest_version or "",
                res.current_version or ""
            ),
        }
        if size_str ~= "" then
            lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("Download size"), size_str)
        end
        if notes ~= "" then
            lines[#lines + 1] = ""
            lines[#lines + 1] = notes
        end
        if self.updater:isBundledInKoreaderTw() then
            lines[#lines + 1] = ""
            lines[#lines + 1] = self:t("Note: In KOReader TW, a future main-app OTA update may overwrite the bundled plugin version.")
        end
        self:showConfirm{
            text = table.concat(lines, "\n"),
            ok_text = self:t("Update now"),
            cancel_text = self:t("Later"),
            ok_callback = function()
                self:startPluginUpdateInstall(manifest)
            end,
        }
    end

    local function runCheck()
        local ok_trap, Trapper = pcall(require, "ui/trapper")
        local ok_info, InfoMessage = pcall(require, "ui/widget/infomessage")
        local can_trap = ok_trap and Trapper and type(Trapper.wrap) == "function"
            and type(Trapper.dismissableRunInSubprocess) == "function"
            and ok_info and InfoMessage
        if can_trap then
            Trapper:wrap(function()
                collectgarbage("collect")
                local parent_dir = self.updater and self.updater.parent_dir
                local tmp_path = (parent_dir and parent_dir ~= "") and (parent_dir .. "/.zhdict_update_manifest.tmp") or nil
                local pid_file = (parent_dir and parent_dir ~= "") and (parent_dir .. "/.zhdict_update_manifest.pid") or nil
                local completed, payload = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local res, err = self.updater:checkForUpdate({
                        tmp_path = tmp_path,
                        pid_file = pid_file,
                    })
                    return { res = res, err = err }
                end, self:t("Checking for Pocket Dictionary updates..."))
                if not completed then
                    if pid_file then
                        Downloader.killSubprocessChild(pid_file)
                    end
                    if tmp_path then
                        os.remove(tmp_path)
                    end
                    handleResult(nil, "cancelled")
                elseif type(payload) == "table" then
                    if tmp_path then
                        os.remove(tmp_path)
                    end
                    handleResult(payload.res, payload.err)
                else
                    if tmp_path then
                        os.remove(tmp_path)
                    end
                    handleResult(nil, "download_failed")
                end
            end)
        else
            local res, err = self.updater:checkForUpdate()
            handleResult(res, err)
        end
    end

    self:runWithNetwork(runCheck)
end

function ZhDictWindow:openOverflowMenu()
    self:closeInlineKeyboard()
    local sizes = self:getFontSizes()
    local ui_face_name = self:getUiFaceName()
    local menu_fs = math.min(sizes.ui_px, 21)
    local menu_rows = {}
    local icon_names = {}
    local menu

    if self.view_mode ~= "dict_mgr" then
        menu_rows[#menu_rows + 1] = {
            {
                id = "manage_dictionaries",
                align = "left",
                text = self:t("Manage all dicts"),
                callback = function()
                    UIManager:close(menu)
                    self:openDictionaryPicker()
                end,
            },
        }
        icon_names.manage_dictionaries = "appbar.filebrowser"
    end

    if self.view_mode ~= "settings" then
        menu_rows[#menu_rows + 1] = {
            {
                id = "settings",
                align = "left",
                text = self:t("Settings"),
                callback = function()
                    UIManager:close(menu)
                    self:openSettingsMenu()
                end,
            },
        }
        icon_names.settings = "appbar.settings"
    end

    if self.updater then
        menu_rows[#menu_rows + 1] = {
            {
                id = "check_plugin_update",
                align = "left",
                text = self:t("Check for plugin updates"),
                callback = function()
                    UIManager:close(menu)
                    self:checkPluginUpdate()
                end,
            },
        }
        icon_names.check_plugin_update = "appbar.tools"
    end

    if self.view_mode ~= "home" and self.view_mode ~= "guide"
        and self.view_mode ~= "dict_mgr" and self.view_mode ~= "settings" then
        menu_rows[#menu_rows + 1] = {
            {
                id = "guide",
                align = "left",
                text = self:t("Guide"),
                callback = function()
                    UIManager:close(menu)
                    self:openDictGuide()
                end,
            },
        }
        icon_names.guide = "info"
    end

    menu_rows[#menu_rows + 1] = {
        {
            id = "exit",
            align = "left",
            text = self:t("Exit Pocket Dictionary"),
            callback = function()
                UIManager:close(menu)
                self:closeWindow()
            end,
        },
    }
    icon_names.exit = "close"

    applyButtonStyle(menu_rows, menu_fs, ui_face_name)

    local menu_w = math.floor(math.min(Screen:getWidth(), Screen:getHeight()) * 0.54)
    menu = ButtonDialog:new{
        width = menu_w,
        anchor = function()
            return Geom:new{
                x = Screen:getWidth() - Screen:scaleBySize(58),
                y = Screen:scaleBySize(4),
                w = Screen:scaleBySize(48),
                h = Screen:scaleBySize(48),
            }, true
        end,
        buttons = menu_rows,
    }
    if menu.buttontable and menu.buttontable.getButtonById then
        local icon_w = Screen:scaleBySize(22)
        local gap_w = Screen:scaleBySize(12)
        for button_id, icon_name in pairs(icon_names) do
            local button = menu.buttontable:getButtonById(button_id)
            if button and button.label_container and button.label_widget then
                local icon = IconWidget:new{
                    icon = icon_name,
                    width = icon_w,
                    height = icon_w,
                    alpha = true,
                }
                local available = (button.label_container.dimen and button.label_container.dimen.w)
                    and math.max(1, button.label_container.dimen.w - icon_w - gap_w)
                    or math.max(1, menu_w - Screen:scaleBySize(40) - icon_w - gap_w)
                local face = Font:getFace(button.text_font_face or ui_face_name or "cfont",
                    button.text_font_size or menu_fs)
                local resized = TextWidget:new{
                    text = button.text or "",
                    face = face,
                    max_width = available,
                }
                if button.label_widget.free then
                    pcall(function() button.label_widget:free(true) end)
                end
                button.label_widget = resized
                button.label_container[1] = HorizontalGroup:new{
                    align = "center",
                    icon,
                    HorizontalSpan:new{ width = gap_w },
                    resized,
                }
            end
        end
    end
    UIManager:show(menu)
end

end
