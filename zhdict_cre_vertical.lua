--[[--
Optional CREngine vertical-text renderer for koreader-tw / koreader-tategumi.

Uses runtime capability detection so vanilla KOReader remains untouched and
strictly isolated from the active book's CREngine state (never calls
readDefaults/saveDefaults/setAsPreferredFontWithBias).
--]]--

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Geom = require("ui/geometry")
local InputContainer = require("ui/widget/container/inputcontainer")
local Screen = Device.screen
local UIManager = require("ui/uimanager")

local CreVertical = {}

local cached_supported = nil
local cached_font_face_map = {}

local PREFERRED_CJK_FACES = {
    "Noto Serif CJK TC",
    "Noto Sans CJK TC",
    "Noto Serif CJK JP",
    "Noto Sans CJK JP",
    "Noto Serif CJK SC",
    "Noto Sans CJK SC",
    "Droid Sans Fallback",
}

local FALLBACK_FACES = {
    "Noto Serif CJK TC",
    "Noto Sans CJK TC",
    "Noto Serif CJK JP",
    "Noto Sans CJK JP",
    "Noto Serif CJK SC",
    "Noto Sans CJK SC",
    "Droid Sans Fallback",
}

local FALLBACK_FACE_STRING = table.concat(FALLBACK_FACES, "|")

local SUPPLEMENTARY_EXTB_FACES_DEFAULT = {
    "TW-Sung-Ext-B",
    "TW-Kai-Ext-B",
    "Plangothic P2",
    "BabelStone Han",
    "HanaMinB",
    "SimSun-ExtB",
}

local SUPPLEMENTARY_EXTB_FACES_KAI = {
    "TW-Kai-Ext-B",
    "TW-Sung-Ext-B",
    "Plangothic P2",
    "BabelStone Han",
    "HanaMinB",
    "SimSun-ExtB",
}

local CRE_PAGE_VIEW_MODE = 1 -- CreDocument.PAGE_VIEW_MODE (0 = SCROLL_VIEW_MODE, 1 = PAGE_VIEW_MODE)
local CRE_MIN_CACHE_FILESIZE = 104857600 -- 100 MB: avoid writing cr3cache files for dictionary entries

local function normalizePath(path)
    if type(path) ~= "string" or path == "" then
        return ""
    end
    local norm = path:gsub("//+", "/"):gsub("/+$", "")
    if norm == "" then
        norm = "/"
    end
    return norm
end

local function safeRequire(mod_name)
    local ok, mod = pcall(require, mod_name)
    if ok then
        return mod
    end
    return nil
end

function CreVertical.resetCache()
    cached_supported = nil
    cached_font_face_map = {}
end

function CreVertical.loadCreEngine(opts)
    if type(opts) == "table" and opts.cre ~= nil then
        return opts.cre
    end
    local CreDocument = safeRequire("document/credocument")
    if CreDocument and type(CreDocument.engineInit) == "function" then
        local ok, cre = pcall(function() return CreDocument:engineInit() end)
        if ok and type(cre) == "table" then
            return cre
        end
    end
    local cre = safeRequire("libs/libkoreader-cre")
    if type(cre) == "table" then
        return cre
    end
    return nil
end

function CreVertical.isSupported(opts)
    local has_override = type(opts) == "table" and opts.cre ~= nil
    if not has_override and cached_supported ~= nil then
        return cached_supported
    end

    -- Fast pre-check on vanilla KOReader: skip CreDocument:engineInit() and
    -- cre.newDocView() entirely when CreDocument has no vertical APIs.
    if not has_override then
        local CreDocument = safeRequire("document/credocument")
        if type(CreDocument) == "table"
            and type(CreDocument.isVerticalPage) ~= "function"
            and type(CreDocument.isVerticalText) ~= "function" then
            cached_supported = false
            return false
        end
    end

    local cre = CreVertical.loadCreEngine(opts)
    local supported = false
    if type(cre) == "table" and type(cre.newDocView) == "function" then
        local ok, doc = pcall(cre.newDocView, 64, 64, CRE_PAGE_VIEW_MODE)
        if ok and doc ~= nil then
            supported = (type(doc.getPageWritingMode) == "function"
                and type(doc.isVerticalAtScreenPoint) == "function")
            if doc.close then
                pcall(function() doc:close() end)
            end
        end
    end

    if not has_override then
        cached_supported = supported
    end
    return supported
end

local function getFaceList(cre)
    if not cre or type(cre.getFontFaces) ~= "function" then
        return {}
    end
    local ok, list = pcall(cre.getFontFaces)
    if ok and type(list) == "table" then
        return list
    end
    return {}
end

local function findFaceByPath(cre, target_norm, faces)
    if not cre or type(cre.getFontFaceFilenameAndFaceIndex) ~= "function" then
        return nil
    end
    for i = 1, #faces do
        local face = faces[i]
        local ok, filename = pcall(cre.getFontFaceFilenameAndFaceIndex, face, false, false)
        if ok and type(filename) == "string" and normalizePath(filename) == target_norm then
            return face
        end
    end
    return nil
end

function CreVertical.resolveFontFace(cre, font_path)
    local faces = getFaceList(cre)
    local face_set = {}
    for i = 1, #faces do
        face_set[faces[i]] = true
    end

    if type(font_path) == "string" and font_path ~= "" then
        local norm = normalizePath(font_path)
        local cached = cached_font_face_map[norm]
        if cached and (next(face_set) == nil or face_set[cached]) then
            return cached
        end
        local matched = findFaceByPath(cre, norm, faces)
        if not matched and cre and type(cre.registerFont) == "function" then
            pcall(cre.registerFont, font_path)
            faces = getFaceList(cre)
            face_set = {}
            for i = 1, #faces do
                face_set[faces[i]] = true
            end
            matched = findFaceByPath(cre, norm, faces)
        end
        if matched then
            cached_font_face_map[norm] = matched
            return matched
        end
    end

    for i = 1, #PREFERRED_CJK_FACES do
        local candidate = PREFERRED_CJK_FACES[i]
        if face_set[candidate] then
            return candidate
        end
    end

    if G_reader_settings and type(G_reader_settings.readSetting) == "function" then
        local cre_font = G_reader_settings:readSetting("cre_font")
        if type(cre_font) == "string" and cre_font ~= "" and face_set[cre_font] then
            return cre_font
        end
    end

    if #faces > 0 then
        return faces[1]
    end
    return "Noto Serif CJK TC"
end

function CreVertical.resolveFallbackFaces(cre, body_font_path, fallback_setting_override)
    local faces = getFaceList(cre)
    if #faces == 0 then
        return FALLBACK_FACE_STRING
    end

    local by_lower = {}
    for i = 1, #faces do
        local f = faces[i]
        if type(f) == "string" and f ~= "" then
            by_lower[f:lower()] = f
        end
    end

    local out = {}
    local seen = {}
    local function appendFace(name)
        if type(name) == "string" and name ~= "" and not seen[name] then
            seen[name] = true
            out[#out + 1] = name
        end
    end

    for i = 1, #FALLBACK_FACES do
        appendFace(FALLBACK_FACES[i])
    end

    local fb_setting = fallback_setting_override
    if fb_setting == nil then
        local ok_s, G_rs = pcall(function() return _G.G_reader_settings end)
        if ok_s and G_rs and type(G_rs.readSetting) == "function" then
            local ok_r, val = pcall(G_rs.readSetting, G_rs, "fallback_font")
            if ok_r and type(val) == "string" and val ~= "" then
                fb_setting = val
            end
        end
    end
    if type(fb_setting) == "string" and fb_setting ~= "" then
        local matched = by_lower[fb_setting:lower()]
        if matched then
            appendFace(matched)
        end
    end

    local body_lower = type(body_font_path) == "string" and body_font_path:lower() or ""
    local body_file = body_lower:match("([^/\\]+)$") or body_lower
    local extb_list = body_file:find("kai", 1, true)
        and SUPPLEMENTARY_EXTB_FACES_KAI
        or SUPPLEMENTARY_EXTB_FACES_DEFAULT
    for i = 1, #extb_list do
        local matched = by_lower[extb_list[i]:lower()]
        if matched then
            appendFace(matched)
        end
    end

    return table.concat(out, "|")
end

local function resolveBaseCssPath()
    local candidates = { "./data/html5.css" }
    for i = 1, #candidates do
        local p = candidates[i]
        local fh = io.open(p, "rb")
        if fh then
            fh:close()
            return p
        end
    end
    return nil
end

local function wrapToneMarksInText(text)
    if type(text) ~= "string" or text == "" then
        return text
    end
    return (text:gsub("ˊ", '<span class="zhdict-bopomofo">ˊ</span>')
        :gsub("ˇ", '<span class="zhdict-bopomofo">ˇ</span>')
        :gsub("ˋ", '<span class="zhdict-bopomofo">ˋ</span>')
        :gsub("˙", '<span class="zhdict-bopomofo">˙</span>'))
end

local function wrapListNumbersInText(text)
    if type(text) ~= "string" or not text:find("%d") then
        return text
    end
    local s = text
    if s:find("%.") then
        local out = {}
        local pos = 1
        local len = #s
        while pos <= len do
            local ms, me, digits = s:find("(%d%d?)%.", pos)
            if not ms then
                out[#out + 1] = s:sub(pos)
                break
            end
            local prev_ch = (ms > 1) and s:sub(ms - 1, ms - 1) or ""
            local next_ch = (me < len) and s:sub(me + 1, me + 1) or ""
            local valid = (prev_ch == "" or not prev_ch:match("[%w%.]"))
                and (next_ch == "" or not next_ch:match("%d"))
            if valid then
                out[#out + 1] = s:sub(pos, ms - 1)
                out[#out + 1] = '<span class="zhdict-tcy">' .. digits .. "</span>."
                pos = me + 1
            else
                out[#out + 1] = s:sub(pos, ms)
                pos = ms + 1
            end
        end
        s = table.concat(out)
    end
    s = s:gsub("%((%d%d?)%)", '(<span class="zhdict-tcy">%1</span>)')
    return s
end

local function mapHtmlTextNodes(html_str, transform_fn)
    if type(html_str) ~= "string" or html_str == "" then
        return html_str or ""
    end
    local out = {}
    local pos = 1
    local len = #html_str
    while pos <= len do
        local lt = html_str:find("<", pos, true)
        if not lt then
            out[#out + 1] = transform_fn(html_str:sub(pos))
            break
        end
        if lt > pos then
            out[#out + 1] = transform_fn(html_str:sub(pos, lt - 1))
        end
        local gt = html_str:find(">", lt + 1, true)
        if not gt then
            out[#out + 1] = html_str:sub(lt)
            break
        end
        out[#out + 1] = html_str:sub(lt, gt)
        pos = gt + 1
    end
    return table.concat(out)
end

function CreVertical.wrapUprightListNumbers(html_str)
    if type(html_str) ~= "string" or not html_str:find("%d") then
        return html_str or ""
    end
    return mapHtmlTextNodes(html_str, wrapListNumbersInText)
end

local function wrapRightTonesInText(text)
    if type(text) ~= "string" or text == "" then
        return text
    end
    -- UTF-8: Bopomofo U+3105..U+312F = \227\132[\133-\175]
    -- Tone marks: ˇ U+02C7 (\203\135), ˊ U+02CA (\203\138), ˋ U+02CB (\203\139)
    return (text:gsub("(\227\132[\133-\175])(\203[\135\138\139])",
        '<ruby class="zhdict-tone-ruby">%1<rt><span class="zhdict-bopomofo">%2</span></rt></ruby>'))
end

function CreVertical.wrapBopomofoRightTones(html_str)
    if type(html_str) ~= "string" or html_str == "" then
        return html_str or ""
    end
    if not (html_str:find("ˊ", 1, true)
        or html_str:find("ˇ", 1, true)
        or html_str:find("ˋ", 1, true)) then
        return html_str
    end
    local out = {}
    local pos = 1
    local len = #html_str
    local ruby_depth = 0
    while pos <= len do
        local lt = html_str:find("<", pos, true)
        if not lt then
            local tail = html_str:sub(pos)
            out[#out + 1] = (ruby_depth == 0) and wrapRightTonesInText(tail) or tail
            break
        end
        if lt > pos then
            local chunk = html_str:sub(pos, lt - 1)
            out[#out + 1] = (ruby_depth == 0) and wrapRightTonesInText(chunk) or chunk
        end
        local gt = html_str:find(">", lt + 1, true)
        if not gt then
            out[#out + 1] = html_str:sub(lt)
            break
        end
        local tag = html_str:sub(lt, gt)
        local lower = tag:lower()
        if lower:match("^<ruby[%s>]") then
            ruby_depth = ruby_depth + 1
        elseif lower:match("^</ruby[%s>]") and ruby_depth > 0 then
            ruby_depth = ruby_depth - 1
        end
        out[#out + 1] = tag
        pos = gt + 1
    end
    return table.concat(out)
end

function CreVertical.wrapUprightBopomofo(html_str)
    if type(html_str) ~= "string" or html_str == "" then
        return html_str or ""
    end
    if not (html_str:find("ˊ", 1, true)
        or html_str:find("ˇ", 1, true)
        or html_str:find("ˋ", 1, true)
        or html_str:find("˙", 1, true)) then
        return html_str
    end
    local out = {}
    local pos = 1
    local len = #html_str
    local bopomofo_span_depth = 0
    while pos <= len do
        local lt = html_str:find("<", pos, true)
        if not lt then
            local tail = html_str:sub(pos)
            out[#out + 1] = (bopomofo_span_depth == 0) and wrapToneMarksInText(tail) or tail
            break
        end
        if lt > pos then
            local chunk = html_str:sub(pos, lt - 1)
            out[#out + 1] = (bopomofo_span_depth == 0) and wrapToneMarksInText(chunk) or chunk
        end
        local gt = html_str:find(">", lt + 1, true)
        if not gt then
            out[#out + 1] = html_str:sub(lt)
            break
        end
        local tag = html_str:sub(lt, gt)
        if bopomofo_span_depth > 0 then
            if tag:match("^<span[%s>]") then
                bopomofo_span_depth = bopomofo_span_depth + 1
            elseif tag:match("^</span[%s>]") then
                bopomofo_span_depth = bopomofo_span_depth - 1
            end
        elseif tag == '<span class="zhdict-bopomofo">' then
            bopomofo_span_depth = 1
        end
        out[#out + 1] = tag
        pos = gt + 1
    end
    return table.concat(out)
end

function CreVertical.annotateRubyFields(html_str)
    if type(html_str) ~= "string" or not html_str:find("<ruby", 1, true) then
        return html_str or "", false
    end
    local has_outside_ruby = false
    local stripped = html_str:gsub('(<div class="moe%-field">)(.-)(</div>)', function(open_tag, inner, close_tag)
        if inner:find("<ruby", 1, true) then
            return '<div class="moe-field zhdict-ruby-field">' .. inner .. close_tag
        end
        return open_tag .. inner .. close_tag
    end)
    -- Check whether any <ruby exists outside annotated .moe-field blocks.
    local remainder = stripped:gsub('<div class="moe%-field zhdict%-ruby%-field">.-</div>', "")
    if remainder:find("<ruby", 1, true) then
        has_outside_ruby = true
    end
    return stripped, has_outside_ruby
end

function CreVertical.buildHtmlDocument(html_body, css)
    local raw_body = tostring(html_body or "")
    local annotated_body, has_outside_ruby = CreVertical.annotateRubyFields(raw_body)
    local wrapped_body = CreVertical.wrapUprightListNumbers(annotated_body)
    wrapped_body = CreVertical.wrapBopomofoRightTones(wrapped_body)
    wrapped_body = CreVertical.wrapUprightBopomofo(wrapped_body)
    local body_tag = has_outside_ruby and '<body class="zhdict-has-ruby">' or "<body>"
    return table.concat({
        "<!DOCTYPE html>",
        '<html lang="zh-Hant">',
        "<head>",
        '<meta charset="utf-8"/>',
        "<style>",
        tostring(css or ""),
        "</style>",
        "</head>",
        body_tag,
        wrapped_body,
        "</body>",
        "</html>",
    }, "\n")
end

local function writeFile(path, content)
    local fh = io.open(path, "wb")
    if not fh then
        return false
    end
    local ok = fh:write(content)
    fh:close()
    return ok ~= nil
end

local function resolveTempHtmlPath(opts)
    if type(opts) == "table" and type(opts.tmp_path) == "string" and opts.tmp_path ~= "" then
        return opts.tmp_path
    end
    local DataStorage = safeRequire("datastorage")
    if DataStorage and type(DataStorage.getDataDir) == "function" then
        local ok_dir, data_dir = pcall(function() return DataStorage:getDataDir() end)
        if ok_dir and type(data_dir) == "string" and data_dir ~= "" then
            local candidate = normalizePath(data_dir) .. "/cache/zhdict_vertical_entry.html"
            if writeFile(candidate, "") then
                return candidate
            end
        end
    end
    local tmp = os.tmpname()
    if type(tmp) == "string" and tmp ~= "" then
        if not tmp:match("%.html$") then
            local html_tmp = tmp .. ".html"
            pcall(os.remove, tmp)
            return html_tmp
        end
        return tmp
    end
    return "/tmp/zhdict_vertical_entry.html"
end

local function makeBlitbuffer(w, h, factory)
    if type(factory) == "function" then
        return factory(w, h)
    end
    local bb_type = Blitbuffer.TYPE_BB8
    return Blitbuffer.new(w, h, bb_type)
end

local function buildPaginationBar(width, bar_h, cur_page, total_pages, ui_face, prev_label, next_label, on_prev, on_next)
    local ok_fg, FrameContainer = pcall(require, "ui/widget/container/framecontainer")
    local ok_cc, CenterContainer = pcall(require, "ui/widget/container/centercontainer")
    local ok_hg, HorizontalGroup = pcall(require, "ui/widget/horizontalgroup")
    local ok_vg, VerticalGroup = pcall(require, "ui/widget/verticalgroup")
    local ok_lw, LineWidget = pcall(require, "ui/widget/linewidget")
    local ok_btn, Button = pcall(require, "ui/widget/button")
    local ok_tw, TextWidget = pcall(require, "ui/widget/textwidget")
    if not (ok_fg and ok_hg and ok_vg and ok_lw and ok_btn and ok_tw) then
        return nil
    end

    local side_w = math.max(Screen:scaleBySize(64), math.floor(width * 0.34))
    local mid_w = math.max(Screen:scaleBySize(48), width - side_w * 2)
    local sep_h = Screen:scaleBySize(1)
    local row_h = math.max(20, bar_h - sep_h)
    local face_name = (type(ui_face) == "table" and ui_face.name) or "cfont"
    -- Pass unscaled point size: KOReader's Button -> Font:getFace calls scaleBySize internally.
    local btn_font_size = 18
    local sep_color = Blitbuffer.COLOR_LIGHT_GRAY or Blitbuffer.COLOR_GRAY
    local text_color = Blitbuffer.COLOR_BLACK

    local left_btn = Button:new{
        text = "← " .. tostring(next_label or "Next"),
        text_font_face = face_name,
        text_font_size = btn_font_size,
        width = side_w,
        bordersize = 0,
        margin = 0,
        padding_v = Screen:scaleBySize(4),
        padding_h = Screen:scaleBySize(6),
        enabled = (cur_page < total_pages),
        callback = on_next,
    }
    local mid_text = TextWidget:new{
        text = string.format("%d / %d", cur_page, total_pages),
        face = ui_face,
        fgcolor = text_color,
        max_width = mid_w,
    }
    local mid_label
    if ok_cc and CenterContainer then
        mid_label = CenterContainer:new{
            dimen = Geom:new{ w = mid_w, h = row_h },
            mid_text,
        }
    else
        mid_label = FrameContainer:new{
            width = mid_w,
            height = row_h,
            bordersize = 0,
            padding = 0,
            margin = 0,
            background = Blitbuffer.COLOR_WHITE,
            mid_text,
        }
    end
    local right_btn = Button:new{
        text = tostring(prev_label or "Prev") .. " →",
        text_font_face = face_name,
        text_font_size = btn_font_size,
        width = side_w,
        bordersize = 0,
        margin = 0,
        padding_v = Screen:scaleBySize(4),
        padding_h = Screen:scaleBySize(6),
        enabled = (cur_page > 1),
        callback = on_prev,
    }

    local sep = LineWidget:new{
        background = sep_color,
        dimen = Geom:new{ w = width, h = sep_h },
    }
    local row = FrameContainer:new{
        width = width,
        height = row_h,
        bordersize = 0,
        padding = 0,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        HorizontalGroup:new{
            align = "center",
            left_btn,
            mid_label,
            right_btn,
        },
    }
    return VerticalGroup:new{
        align = "left",
        sep,
        row,
    }
end

local CreVerticalWidget = InputContainer:extend{
    width = 0,
    height = 0,
}

function CreVerticalWidget:init()
    local width = math.max(64, tonumber(self.width) or Screen:getWidth())
    local height = math.max(64, tonumber(self.height) or 200)
    self.width = width
    self.height = height
    self.dimen = Geom:new{ x = 0, y = 0, w = width, h = height }
    self.current_page = 1
    self.total_pages = 1
    self._paint_x = 0
    self._paint_y = 0
    self._bar_h = 0
    self._render_h = height
    self._bar_widget = nil
    self.page_bb = nil
    self._doc = nil
    self._tmp_path = nil

    local cre = CreVertical.loadCreEngine({ cre = self.cre })
    if not cre or type(cre.newDocView) ~= "function" then
        error("CREngine is unavailable")
    end

    local doc = cre.newDocView(width, height, CRE_PAGE_VIEW_MODE)
    if not doc then
        error("cre.newDocView returned nil")
    end
    self._doc = doc

    local tmp_path = resolveTempHtmlPath({ tmp_path = self.tmp_path })
    self._tmp_path = tmp_path

    local ok_setup, setup_err = pcall(function()
        local face = CreVertical.resolveFontFace(cre, self.body_font_path)
        local pad_h = Screen:scaleBySize(22)
        local pad_v = Screen:scaleBySize(16)

        if doc.setHeaderInfo then
            pcall(function() doc:setHeaderInfo(0) end)
        end
        if doc.setVisiblePageCount then
            pcall(function() doc:setVisiblePageCount(1, false) end)
        end
        if doc.setDefaultInterlineSpace then
            pcall(function() doc:setDefaultInterlineSpace(100) end)
        end
        if doc.setIntProperty then
            pcall(function() doc:setIntProperty("crengine.cache.filesize.min", CRE_MIN_CACHE_FILESIZE) end)
            pcall(function() doc:setIntProperty("font.kerning.mode", 3) end)
            pcall(function() doc:setIntProperty("font.hinting.mode", 2) end)
            pcall(function() doc:setIntProperty("crengine.doc.embedded.styles.enabled", 1) end)
            pcall(function() doc:setIntProperty("crengine.render.dpi", 96) end)
            pcall(function() doc:setIntProperty("crengine.render.scale.font.with.dpi", 0) end)
            pcall(function() doc:setIntProperty("crengine.font.fallback.sizes.adjusted", 1) end)
        end
        if doc.setStringProperty then
            local fallback_faces = CreVertical.resolveFallbackFaces(cre, self.body_font_path)
            pcall(function() doc:setStringProperty("font.face.default", face) end)
            pcall(function() doc:setStringProperty("crengine.font.fallback.faces", fallback_faces) end)
        end
        if doc.setFontFace then
            pcall(function() doc:setFontFace(face) end)
        end
        if doc.setFontSize and self.font_size then
            pcall(function() doc:setFontSize(self.font_size) end)
        end
        if doc.setBackgroundColor then
            pcall(function() doc:setBackgroundColor(0xFFFFFF) end)
        end
        if doc.setPageMargins then
            pcall(function() doc:setPageMargins(pad_h, pad_v, pad_h, pad_v) end)
        end
        if doc.setStyleSheet then
            local base_css = resolveBaseCssPath()
            pcall(function() doc:setStyleSheet(base_css, self.css or "") end)
        end

        local html_doc = CreVertical.buildHtmlDocument(self.html_body, self.css)
        if not writeFile(tmp_path, html_doc) then
            error("failed to write temporary vertical HTML file")
        end

        local loaded = doc:loadDocument(tmp_path, false)
        if not loaded then
            error("CREngine failed to load dictionary HTML")
        end
        if doc.renderDocument then
            doc:renderDocument()
        end
        local pages = doc.getPages and tonumber(doc:getPages()) or 1
        self.total_pages = math.max(1, math.floor(pages or 1))

        if self.total_pages > 1 then
            self._bar_h = Screen:scaleBySize(44)
            self._render_h = math.max(60, height - self._bar_h)
        else
            self._bar_h = 0
            self._render_h = height
        end

        self.page_bb = makeBlitbuffer(width, self._render_h, self.blitbuffer_factory)
        self:renderCurrentPage()
        self:rebuildBar()
    end)

    if not ok_setup then
        self:free()
        error(setup_err)
    end

    local is_touch = (type(Device.isTouchDevice) == "function" and Device:isTouchDevice() == true)
    if is_touch then
        local ok_gr, GestureRange = pcall(require, "ui/gesturerange")
        if ok_gr and GestureRange then
            self.ges_events = self.ges_events or {}
            self.ges_events.TapVertical = {
                GestureRange:new{
                    ges = "tap",
                    range = function() return self.dimen end,
                },
            }
            self.ges_events.SwipeVertical = {
                GestureRange:new{
                    ges = "swipe",
                    range = function() return self.dimen end,
                },
            }
        end
    end
end

function CreVerticalWidget:renderCurrentPage()
    if not self._doc or not self.page_bb then
        return
    end
    if self._doc.gotoPage then
        self._doc:gotoPage(self.current_page)
    end
    if self._doc.drawCurrentPage then
        self._doc:drawCurrentPage(self.page_bb, false, false, false, false)
    end
    if self._doc.getPages then
        local refreshed = tonumber(self._doc:getPages())
        if refreshed and refreshed >= 1 then
            self.total_pages = math.max(1, math.floor(refreshed))
        end
    end
    if self.current_page > self.total_pages then
        self.current_page = self.total_pages
    end
end

function CreVerticalWidget:rebuildBar()
    if self._bar_h <= 0 then
        self._bar_widget = nil
        return
    end
    self._bar_widget = buildPaginationBar(
        self.width,
        self._bar_h,
        self.current_page,
        self.total_pages,
        self.ui_face,
        self.prev_label,
        self.next_label,
        function() self:prevPage() end,
        function() self:nextPage() end
    )
end

function CreVerticalWidget:goToPage(page)
    local target = tonumber(page)
    if not target then
        return false
    end
    target = math.floor(target)
    if target < 1 then
        target = 1
    elseif target > self.total_pages then
        target = self.total_pages
    end
    if target == self.current_page then
        return false
    end
    self.current_page = target
    self:renderCurrentPage()
    self:rebuildBar()
    UIManager:setDirty(self.dialog or self, "ui")
    return true
end

function CreVerticalWidget:nextPage()
    return self:goToPage(self.current_page + 1)
end

function CreVerticalWidget:prevPage()
    return self:goToPage(self.current_page - 1)
end

function CreVerticalWidget:getSize()
    return { w = self.width, h = self.height }
end

function CreVerticalWidget:paintTo(bb, x, y)
    self._paint_x = x or 0
    self._paint_y = y or 0
    self.dimen.x = self._paint_x
    self.dimen.y = self._paint_y
    if bb and bb.paintRect then
        bb:paintRect(self._paint_x, self._paint_y, self.dimen.w, self.dimen.h, Blitbuffer.COLOR_WHITE)
    end
    if bb and bb.blitFrom and self.page_bb then
        bb:blitFrom(self.page_bb, self._paint_x, self._paint_y, 0, 0, self.dimen.w, self._render_h)
    end
    if self._bar_widget and self._bar_widget.paintTo then
        self._bar_widget:paintTo(bb, self._paint_x, self._paint_y + self._render_h)
    end
end

local function distToRectSq(px, py, ax, ay, bx, by)
    local x0, x1 = math.min(ax, bx), math.max(ax, bx)
    local y0, y1 = math.min(ay, by), math.max(ay, by)
    local dx = 0
    if px < x0 then
        dx = x0 - px
    elseif px > x1 then
        dx = px - x1
    end
    local dy = 0
    if py < y0 then
        dy = y0 - py
    elseif py > y1 then
        dy = py - y1
    end
    return dx * dx + dy * dy
end

function CreVerticalWidget:findLinkAt(rel_x, rel_y)
    if not self._doc then
        return nil
    end
    local px = math.floor(rel_x)
    local py = math.floor(rel_y)

    -- Pass forTextSelection = false: true triggers lvdocview's horizontal-axis
    -- scan fallback, which misses or mis-resolves links in vertical-rl mode.
    if type(self._doc.getLinkFromPosition) == "function" then
        local ok_link, href = pcall(function()
            return self._doc:getLinkFromPosition(px, py, false)
        end)
        if ok_link and type(href) == "string" and href ~= "" then
            return href
        end
    end

    -- Fallback to rendered segment rectangles (matching koreader-tw ReaderLink)
    -- with a touch tolerance so narrow vertical links are easy to tap on e-ink.
    if type(self._doc.getPageLinks) ~= "function" then
        return nil
    end
    local ok_pages, links = pcall(function()
        return self._doc:getPageLinks(false)
    end)
    if not ok_pages or type(links) ~= "table" then
        return nil
    end

    local max_dist = Screen:scaleBySize(32)
    local max_dist_sq = max_dist * max_dist
    local best_target = nil
    local best_dist_sq = nil

    for i = 1, #links do
        local link = links[i]
        if type(link) == "table" then
            local target = (type(link.uri) == "string" and link.uri ~= "" and link.uri)
                or (type(link.section) == "string" and link.section ~= "" and link.section)
                or nil
            -- Use only link.segments: cre.cpp transforms segments through docToWindowRect,
            -- whereas start_x/y..end_x/y are raw horizontal coordinates invalid in vertical-rl.
            local segs = target and link.segments or nil
            if type(segs) == "table" and #segs > 0 then
                for j = 1, #segs do
                    local seg = segs[j]
                    if type(seg) == "table"
                        and type(seg.x0) == "number" and type(seg.y0) == "number"
                        and type(seg.x1) == "number" and type(seg.y1) == "number" then
                        local d2 = distToRectSq(px, py, seg.x0, seg.y0, seg.x1, seg.y1)
                        if d2 <= max_dist_sq and (best_dist_sq == nil or d2 < best_dist_sq) then
                            best_dist_sq = d2
                            best_target = target
                        end
                    end
                end
            end
        end
    end

    return best_target
end

function CreVerticalWidget:onTapVertical(_, ges)
    if not ges or not ges.pos then
        return false
    end
    local rel_x = ges.pos.x - (self._paint_x or 0)
    local rel_y = ges.pos.y - (self._paint_y or 0)
    if rel_x < 0 or rel_y < 0 or rel_x >= self.width or rel_y >= self.height then
        return false
    end

    if self._bar_h > 0 and rel_y >= self._render_h then
        if rel_x < self.width / 3 then
            self:nextPage()
        elseif rel_x > self.width * 2 / 3 then
            self:prevPage()
        end
        return true
    end

    local href = self:findLinkAt(rel_x, rel_y)
    if type(href) == "string" and href ~= "" and type(self.html_link_tapped_callback) == "function" then
        self.html_link_tapped_callback(href)
        return true
    end

    return false
end

function CreVerticalWidget:onSwipeVertical(_, ges)
    if self.total_pages <= 1 or not ges then
        return false
    end
    if ges.direction == "east" then
        self:nextPage()
        return true
    elseif ges.direction == "west" then
        self:prevPage()
        return true
    end
    return false
end

function CreVerticalWidget:free()
    if self.page_bb then
        local bb = self.page_bb
        self.page_bb = nil
        if bb.free then
            pcall(function() bb:free() end)
        end
    end
    if self._doc then
        local doc = self._doc
        self._doc = nil
        if doc.close then
            pcall(function() doc:close() end)
        end
    end
    if self._tmp_path then
        local p = self._tmp_path
        self._tmp_path = nil
        pcall(os.remove, p)
    end
    self._bar_widget = nil
end

function CreVertical.newWidget(opts)
    return CreVerticalWidget:new(opts or {})
end

return CreVertical
