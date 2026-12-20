local SdcvBackend = {}
SdcvBackend.__index = SdcvBackend

local DEFAULT_MAX_FUZZY_WORDS = 2
local DEFAULT_LOOKUP_CACHE_SIZE = 24

SdcvBackend.DEFAULT_CSS = table.concat({
    "@page { margin: 0; }",
    "body { color: #000000; background: #ffffff; line-height: 1.62; margin: 0; padding: 0.4em 0.55em 0.8em 0.55em; }",
    "h2 { font-size: 1.55em; line-height: 1.25; letter-spacing: 0.03em; margin: 0 0 0.25em 0; padding: 0; font-weight: bold; }",
    ".zhdict-note { display: inline-block; font-size: 0.82em; color: #222222; border: 1px solid #888888; border-radius: 4px; padding: 0.08em 0.45em; margin: 0 0 0.4em 0; }",
    ".zhdict-meta { font-size: 0.80em; color: #444444; border-bottom: 1.5px solid #222222; padding-bottom: 0.45em; margin-bottom: 0.85em; letter-spacing: 0.02em; }",
    ".zhdict-body { margin-top: 0.2em; }",
    "p { margin: 0.48em 0; }",
    "ol, ul { margin: 0.45em 0; padding-left: 1.35em; }",
    "li { margin: 0.32em 0; }",
    "b, strong { font-weight: bold; }",
    "blockquote { margin: 0.4em 0 0.4em 0.6em; padding-left: 0.6em; border-left: 2px solid #888888; color: #222222; }",
    "hr { border: none; border-top: 1px solid #999999; margin: 0.7em 0; }",
    "a { color: #000000; text-decoration: underline; }",
}, "\n")

local function shellEscape(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function fileExists(path)
    if type(path) ~= "string" or path == "" then
        return false
    end
    local fh = io.open(path, "rb")
    if fh then
        fh:close()
        return true
    end
    return false
end

local function isDirectory(path, lfs_mod)
    if type(path) ~= "string" or path == "" then
        return false
    end
    if lfs_mod and lfs_mod.attributes then
        return lfs_mod.attributes(path, "mode") == "directory"
    end
    return true
end

local function androidLibraryDir()
    local ok_dev, Device = pcall(require, "device")
    if not ok_dev or not Device or not Device.isAndroid or not Device:isAndroid() then
        return nil
    end
    local ok_android, android = pcall(require, "android")
    if ok_android and android and type(android.nativeLibraryDir) == "string"
        and android.nativeLibraryDir ~= "" then
        return android.nativeLibraryDir
    end
    return nil
end

function SdcvBackend.prepareCommand(cmd)
    local native_dir = androidLibraryDir()
    if native_dir then
        return "LD_LIBRARY_PATH=" .. shellEscape(native_dir) .. " " .. cmd
    end
    return cmd
end

local function defaultRunner(cmd)
    cmd = SdcvBackend.prepareCommand(cmd)
    local fh = io.popen(cmd .. " 2>/dev/null", "r")
    if not fh then
        return nil, "failed to invoke sdcv"
    end
    local out = fh:read("*a")
    fh:close()
    return out or "", nil
end

local function detectSdcvBin()
    local ok_dev, Device = pcall(require, "device")
    if ok_dev and Device and Device.isAndroid and Device:isAndroid() then
        local ok_android, android = pcall(require, "android")
        if ok_android and android and android.nativeLibraryDir then
            local candidate = android.nativeLibraryDir .. "/libsdcv.so"
            if fileExists(candidate) then
                return candidate
            end
        end
    end
    if fileExists("./sdcv") then
        return "./sdcv"
    end
    return "sdcv"
end

function SdcvBackend.dedupeDirs(raw_dirs, opts)
    opts = opts or {}
    local lfs_mod = opts.lfs
    local check_exists = opts.check_exists ~= false
    local cwd = opts.cwd
    if cwd == nil and lfs_mod and lfs_mod.currentdir then
        local ok_cwd, cur = pcall(lfs_mod.currentdir)
        if ok_cwd and type(cur) == "string" and cur ~= "" then
            cwd = cur
        end
    end
    if type(cwd) == "string" and cwd ~= "" then
        cwd = cwd:gsub("//+", "/"):gsub("/+$", "")
        if cwd == "" then
            cwd = "/"
        end
    else
        cwd = nil
    end

    local result = {}
    local seen = {}
    if type(raw_dirs) ~= "table" then
        return result
    end

    for i = 1, #raw_dirs do
        local dir = raw_dirs[i]
        if type(dir) == "string" and dir ~= "" then
            local normalized = dir:gsub("//+", "/"):gsub("/+$", "")
            if normalized == "" then
                normalized = "/"
            end
            if not check_exists or not lfs_mod or isDirectory(normalized, lfs_mod) then
                local resolved = normalized
                if normalized == "." and cwd then
                    resolved = cwd
                elseif normalized:sub(1, 2) == "./" and cwd then
                    if cwd == "/" then
                        resolved = normalized:sub(2)
                    else
                        resolved = cwd .. normalized:sub(2)
                    end
                end
                local path_key = "path:" .. resolved
                local ino_key = nil
                if lfs_mod and lfs_mod.attributes then
                    local ok_dev, dev = pcall(lfs_mod.attributes, normalized, "dev")
                    local ok_ino, ino = pcall(lfs_mod.attributes, normalized, "ino")
                    if ok_dev and ok_ino and type(dev) == "number" and type(ino) == "number" and ino > 0 then
                        ino_key = "ino:" .. tostring(dev) .. ":" .. tostring(ino)
                    end
                end
                if not seen[path_key] and (not ino_key or not seen[ino_key]) then
                    seen[path_key] = true
                    if ino_key then
                        seen[ino_key] = true
                    end
                    result[#result + 1] = normalized
                end
            end
        end
    end

    return result
end

local function loadLfs()
    local ok_kr, kr_lfs = pcall(require, "libs/libkoreader-lfs")
    if ok_kr and kr_lfs then
        return kr_lfs
    end
    local ok, lfs_mod = pcall(require, "lfs")
    if ok and lfs_mod then
        return lfs_mod
    end
    return nil
end

local function detectDataDirs(plugin_dir, configured_dir)
    local raw_dirs = {}
    local lfs_mod = loadLfs()

    local dictionary_root = type(configured_dir) == "string" and configured_dir ~= "" and configured_dir or nil
    if not dictionary_root then
        local ok_defaults, G_defaults = pcall(function() return _G.G_defaults end)
        if ok_defaults and G_defaults and G_defaults.readSetting then
            local ok_read, configured = pcall(G_defaults.readSetting, G_defaults, "STARDICT_DATA_DIR")
            if ok_read and type(configured) == "string" and configured ~= "" then
                dictionary_root = configured
            end
        end
    end
    if not dictionary_root then
        local env_dir = os.getenv("STARDICT_DATA_DIR")
        if type(env_dir) == "string" and env_dir ~= "" then
            dictionary_root = env_dir
        end
    end
    local ok_ds, DataStorage = pcall(require, "datastorage")
    if dictionary_root then
        raw_dirs[#raw_dirs + 1] = dictionary_root
        raw_dirs[#raw_dirs + 1] = dictionary_root .. "_ext"
    elseif ok_ds and DataStorage and DataStorage.getDataDir then
        local base = DataStorage:getDataDir()
        raw_dirs[#raw_dirs + 1] = base .. "/data/dict"
        raw_dirs[#raw_dirs + 1] = base .. "/data/dict_ext"
    end
    if type(plugin_dir) == "string" and plugin_dir ~= "" then
        raw_dirs[#raw_dirs + 1] = plugin_dir .. "/dicts"
    end
    if not dictionary_root then
        raw_dirs[#raw_dirs + 1] = "./data/dict"
        raw_dirs[#raw_dirs + 1] = "./data/dict_ext"
    end

    return SdcvBackend.dedupeDirs(raw_dirs, {
        lfs = lfs_mod,
        check_exists = true,
    })
end

function SdcvBackend.escapeHtml(s)
    local text = tostring(s or "")
    text = text:gsub("&", "&amp;")
    text = text:gsub("<", "&lt;")
    text = text:gsub(">", "&gt;")
    text = text:gsub('"', "&quot;")
    return text
end

function SdcvBackend.isHtml(s)
    if type(s) ~= "string" or s == "" then
        return false
    end
    local lower = s:lower()
    if lower:find("<p[%s>/]")
        or lower:find("<div[%s>/]")
        or lower:find("<br%s*/?>")
        or lower:find("<span[%s>/]")
        or lower:find("<ol[%s>/]")
        or lower:find("<ul[%s>/]")
        or lower:find("<li[%s>/]")
        or lower:find("<b[%s>/]")
        or lower:find("<i[%s>/]")
        or lower:find("<font[%s>/]")
        or lower:find("<h[1-6][%s>/]")
        or lower:find("<table[%s>/]")
        or lower:find("<a%s+") then
        return true
    end
    return false
end

local function stripHtmlToPlain(s)
    local text = tostring(s or "")
    text = text:gsub("<br%s*/?>", "\n")
    text = text:gsub("</p>", "\n\n")
    text = text:gsub("</div>", "\n")
    text = text:gsub("</li>", "\n")
    text = text:gsub("<[^>]+>", "")
    text = text:gsub("&nbsp;", " ")
    text = text:gsub("&lt;", "<")
    text = text:gsub("&gt;", ">")
    text = text:gsub("&quot;", '"')
    text = text:gsub("&#39;", "'")
    text = text:gsub("&amp;", "&")
    text = text:gsub("\r\n", "\n")
    text = text:gsub("\n\n\n+", "\n\n")
    return text:match("^%s*(.-)%s*$") or ""
end

function SdcvBackend.parseJsonOutput(raw, json_decode)
    if type(raw) ~= "string" or raw == "" or type(json_decode) ~= "function" then
        return {}
    end

    local entries = {}
    local len = #raw
    local in_string = false
    local escaped = false
    local depth = 0
    local start_idx = nil

    for i = 1, len do
        local b = raw:byte(i)
        if in_string then
            if escaped then
                escaped = false
            elseif b == 92 then -- '\'
                escaped = true
            elseif b == 34 then -- '"'
                in_string = false
            end
        else
            if b == 34 then -- '"'
                in_string = true
            elseif b == 91 then -- '['
                if depth == 0 then
                    start_idx = i
                end
                depth = depth + 1
            elseif b == 93 then -- ']'
                if depth > 0 then
                    depth = depth - 1
                    if depth == 0 and start_idx then
                        local slice = raw:sub(start_idx, i)
                        start_idx = nil
                        local ok, decoded = pcall(json_decode, slice)
                        if ok and type(decoded) == "table" then
                            for j = 1, #decoded do
                                local item = decoded[j]
                                if type(item) == "table" and (item.definition ~= nil or item.word ~= nil) then
                                    entries[#entries + 1] = {
                                        dict = tostring(item.dict or ""),
                                        word = tostring(item.word or ""),
                                        definition = tostring(item.definition or ""),
                                    }
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return entries
end

local function urlEncode(str)
    return (tostring(str):gsub("([^%w%-%._~])", function(ch)
        return string.format("%%%02X", ch:byte())
    end))
end

local function urlDecode(str)
    return (tostring(str):gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16))
    end))
end

local function utf8Count(str)
    local count = 0
    for i = 1, #str do
        local b = str:byte(i)
        if b < 0x80 or b >= 0xC0 then
            count = count + 1
        end
    end
    return count
end

local function makeZhdictAnchor(term)
    local trimmed = term:match("^%s*(.-)%s*$")
    if not trimmed or trimmed == "" then
        return term
    end
    if trimmed:find('[<>"]') then
        return term
    end
    local n = utf8Count(trimmed)
    if n < 1 or n > 16 then
        return term
    end
    return '<a href="zhdict:' .. urlEncode(trimmed) .. '">' .. trimmed .. "</a>"
end

local function linkifyBetween(str, open_delim, close_delim, suffix_check)
    local out = {}
    local pos = 1
    local open_len = #open_delim
    local close_len = #close_delim
    while pos <= #str do
        local os_idx, oe_idx = str:find(open_delim, pos, true)
        if not os_idx then
            out[#out + 1] = str:sub(pos)
            break
        end
        local cs_idx, ce_idx = str:find(close_delim, oe_idx + 1, true)
        if not cs_idx then
            out[#out + 1] = str:sub(pos)
            break
        end
        local inner = str:sub(oe_idx + 1, cs_idx - 1)
        local valid = (not inner:find("<", 1, true))
        if valid and suffix_check then
            valid = str:sub(ce_idx + 1, ce_idx + #suffix_check) == suffix_check
        end
        if valid then
            out[#out + 1] = str:sub(pos, oe_idx)
            out[#out + 1] = makeZhdictAnchor(inner)
            out[#out + 1] = close_delim
            pos = ce_idx + 1
        else
            out[#out + 1] = str:sub(pos, oe_idx)
            pos = oe_idx + 1
        end
    end
    return table.concat(out)
end

function SdcvBackend.linkifyHtml(html_str)
    if type(html_str) ~= "string" or html_str == "" then
        return html_str or ""
    end

    -- Protect existing <a>...</a> segments from double-wrapping.
    local placeholders = {}
    local function protect(match)
        placeholders[#placeholders + 1] = match
        return "\1ZHDICTLINK" .. #placeholders .. "\1"
    end
    local s = html_str:gsub("<a%s[^>]*>.-</a>", protect)

    -- UTF-8 safe exact delimiter matching (Lua pattern [^」] is byte-based and corrupts CJK!).
    local ref_prefixes = { "參見「", "也作「", "亦作「", "或作「", "同「" }
    for i = 1, #ref_prefixes do
        s = linkifyBetween(s, ref_prefixes[i], "」", nil)
    end

    -- 「...」的異體字
    s = linkifyBetween(s, "「", "」", "的異體字")

    -- 似：... / 反：...
    local function linkifyList(prefix, body)
        local out = {}
        local pos = 1
        while pos <= #body do
            local ds, de = body:find("、", pos, true)
            local cs, ce = body:find("，", pos, true)
            local sep_s, sep_e, sep_tok
            if ds and (not cs or ds < cs) then
                sep_s, sep_e, sep_tok = ds, de, "、"
            elseif cs then
                sep_s, sep_e, sep_tok = cs, ce, "，"
            end
            if sep_s then
                out[#out + 1] = makeZhdictAnchor(body:sub(pos, sep_s - 1))
                out[#out + 1] = sep_tok
                pos = sep_e + 1
            else
                out[#out + 1] = makeZhdictAnchor(body:sub(pos))
                break
            end
        end
        return prefix .. table.concat(out)
    end

    s = s:gsub("(似：)([^<\r\n]+)", linkifyList)
    s = s:gsub("(反：)([^<\r\n]+)", linkifyList)

    -- Restore protected <a>...</a> segments.
    s = s:gsub("\1ZHDICTLINK(%d+)\1", function(idx)
        return placeholders[tonumber(idx)] or ""
    end)
    return s
end

function SdcvBackend.extractLinkWord(link)
    local raw
    if type(link) == "table" then
        raw = link.uri or link.href
    elseif type(link) == "string" then
        raw = link
    end
    if type(raw) ~= "string" or raw == "" then
        return nil
    end
    local lower = raw:lower()
    if lower:find("^https?://") or lower:find("^mailto:") then
        return nil
    end
    local target = raw:gsub("^zhdict:", "")
        :gsub("^bword://", "")
        :gsub("^entry://", "")
        :gsub("^dict://", "")
    local decoded = urlDecode(target)
    local trimmed = decoded:match("^%s*(.-)%s*$")
    if not trimmed or trimmed == "" then
        return nil
    end
    return trimmed
end

function SdcvBackend.formatEntryHtml(entry, original_query, index, total)
    entry = entry or {}
    local word = tostring(entry.word or original_query or "")
    local dict = tostring(entry.dict or "")
    local def = tostring(entry.definition or "")

    local parts = {}
    parts[#parts + 1] = "<h2>" .. SdcvBackend.escapeHtml(word) .. "</h2>"

    if original_query and original_query ~= "" and word ~= "" and word ~= original_query then
        parts[#parts + 1] = '<div class="zhdict-note">'
            .. SdcvBackend.escapeHtml(original_query)
            .. " &#8594; "
            .. SdcvBackend.escapeHtml(word)
            .. "</div>"
    end

    local meta = SdcvBackend.escapeHtml(dict)
    if index and total and total > 0 then
        local counter = string.format("(%d / %d)", index, total)
        if meta ~= "" then
            meta = meta .. " &nbsp; " .. counter
        else
            meta = counter
        end
    end
    if meta ~= "" then
        parts[#parts + 1] = '<div class="zhdict-meta">' .. meta .. "</div>"
    end

    local body_html
    if SdcvBackend.isHtml(def) then
        body_html = def
    else
        body_html = SdcvBackend.escapeHtml(def):gsub("\r\n", "\n"):gsub("\n", "<br/>")
    end
    body_html = SdcvBackend.linkifyHtml(body_html)
    parts[#parts + 1] = '<div class="zhdict-body">' .. body_html .. "</div>"

    return table.concat(parts, "\n")
end

function SdcvBackend.formatEntryPlainText(entry, original_query, index, total)
    entry = entry or {}
    local word = tostring(entry.word or original_query or "")
    local dict = tostring(entry.dict or "")
    local def = tostring(entry.definition or "")

    local lines = { word }
    if original_query and original_query ~= "" and word ~= "" and word ~= original_query then
        lines[#lines + 1] = original_query .. " -> " .. word
    end
    local meta = dict
    if index and total and total > 0 then
        local counter = string.format("(%d / %d)", index, total)
        meta = meta ~= "" and (meta .. " " .. counter) or counter
    end
    if meta ~= "" then
        lines[#lines + 1] = meta
    end
    lines[#lines + 1] = "────────────────"
    if SdcvBackend.isHtml(def) then
        lines[#lines + 1] = stripHtmlToPlain(def)
    else
        lines[#lines + 1] = def
    end
    return table.concat(lines, "\n")
end

function SdcvBackend:new(opts)
    opts = opts or {}
    return setmetatable({
        sdcv_bin = opts.sdcv_bin,
        data_dirs = opts.data_dirs,
        explicit_data_dirs = (opts.data_dirs ~= nil),
        plugin_dir = opts.plugin_dir,
        dictionary_dir = opts.dictionary_dir,
        runner = opts.runner or defaultRunner,
        json_decode = opts.json_decode,
        cached_dicts = nil,
        dict_dirs = nil,
        populated_dirs = nil,
        lookup_cache = {},
        lookup_cache_order = {},
        lookup_cache_size = opts.lookup_cache_size or DEFAULT_LOOKUP_CACHE_SIZE,
    }, self)
end

function SdcvBackend:getSdcvBin()
    if not self.sdcv_bin then
        self.sdcv_bin = detectSdcvBin()
    end
    return self.sdcv_bin
end

function SdcvBackend:getDataDirs()
    if not self.data_dirs then
        self.data_dirs = detectDataDirs(self.plugin_dir, self.dictionary_dir)
    end
    return self.data_dirs
end

function SdcvBackend:getJsonDecode()
    if not self.json_decode then
        local ok_rj, rapidjson = pcall(require, "rapidjson")
        if ok_rj and rapidjson and type(rapidjson.decode) == "function" then
            self.json_decode = rapidjson.decode
        else
            local ok, json = pcall(require, "json")
            if ok and json and type(json.decode) == "function" then
                self.json_decode = json.decode
            end

        end
    end
    return self.json_decode
end

function SdcvBackend:clearLookupCache()
    self.lookup_cache = {}
    self.lookup_cache_order = {}
end

function SdcvBackend:clearCache()
    self.cached_dicts = nil
    self.dict_dirs = nil
    self.populated_dirs = nil
    self.data_dirs = nil
    self:clearLookupCache()
end

function SdcvBackend:listDictionaries(force_refresh)
    if self.cached_dicts and not force_refresh then
        return self.cached_dicts
    end

    if force_refresh and not self.explicit_data_dirs then
        self.data_dirs = nil
    end

    local dirs = self:getDataDirs()
    local bin = self:getSdcvBin()
    local dicts = {}
    local seen = {}
    local dict_dirs = {}
    local dict_dir_seen = {}
    local populated_dirs = {}

    for i = 1, #dirs do
        local dir = dirs[i]
        local cmd = shellEscape(bin)
            .. " --utf8-output --list-dicts --data-dir "
            .. shellEscape(dir)
        local out = self.runner(cmd)
        local dir_has_dict = false
        if type(out) == "string" and out ~= "" then
            for raw_line in out:gmatch("[^\r\n]+") do
                local line = raw_line:match("^%s*(.-)%s*$")
                if line and line ~= "" and not line:find("^Dictionary's name") then
                    local name = line:match("^(.-)%s+%d+%s*$")
                    if name then
                        name = name:match("^(.-)%s*$")
                    end
                    if name and name ~= "" then
                        dir_has_dict = true
                        if not seen[name] then
                            seen[name] = true
                            dicts[#dicts + 1] = name
                            dict_dirs[name] = {}
                            dict_dir_seen[name] = {}
                        end
                        if not dict_dir_seen[name][dir] then
                            dict_dir_seen[name][dir] = true
                            dict_dirs[name][#dict_dirs[name] + 1] = dir
                        end
                    end
                end
            end
        end
        if dir_has_dict then
            populated_dirs[#populated_dirs + 1] = dir
        end
    end

    self.cached_dicts = dicts
    self.dict_dirs = dict_dirs
    self.populated_dirs = populated_dirs
    self:clearLookupCache()
    return dicts
end

local function lookupCacheKey(words, exact, enabled_dicts)
    local parts = { exact and "exact" or "fuzzy" }
    for i = 1, #words do
        parts[#parts + 1] = tostring(words[i])
    end
    parts[#parts + 1] = enabled_dicts and table.concat(enabled_dicts, "\1") or "*"
    return table.concat(parts, "\2")
end

function SdcvBackend:lookupWords(words, opts)
    opts = opts or {}
    if type(words) ~= "table" or #words == 0 then
        return {}, nil
    end

    if opts.enabled_dicts and #opts.enabled_dicts == 0 then
        return {}, nil
    end

    local exact = opts.exact ~= false
    local query_words = words
    if not exact then
        local cap = opts.max_fuzzy_words or DEFAULT_MAX_FUZZY_WORDS
        if #words > cap then
            query_words = {}
            for i = 1, cap do
                query_words[i] = words[i]
            end
        end

    end
    self.lookup_cache = self.lookup_cache or {}
    self.lookup_cache_order = self.lookup_cache_order or {}
    local cache_key = lookupCacheKey(query_words, exact, opts.enabled_dicts)
    local cached = self.lookup_cache[cache_key]
    if cached then
        return cached.results, cached.err
    end

    local dirs = self:getDataDirs()
    if #dirs == 0 then
        return {}, "no_dict_dirs"
    end

    local json_decode = self:getJsonDecode()
    if not json_decode then
        return {}, "missing_json_decoder"
    end

    local bin = self:getSdcvBin()
    local priority = {}
    for i = 1, #query_words do
        if not priority[query_words[i]] then
            priority[query_words[i]] = i
        end
    end
    local fallback_priority = #query_words + 1

    local results = {}
    local seen = {}
    local seq = 0
    local any_success = false
    local last_err = nil

    local target_dirs = dirs
    local per_dir_dicts = nil
    if self.dict_dirs and type(opts.enabled_dicts) == "table" and #opts.enabled_dicts > 0 then
        local all_known = true
        local dir_to_dicts = {}
        local dir_dict_seen = {}
        for i = 1, #opts.enabled_dicts do
            local name = opts.enabled_dicts[i]
            local owners = self.dict_dirs[name]
            if not owners or #owners == 0 then
                all_known = false
                break
            end
            for j = 1, #owners do
                local owner_dir = owners[j]
                if not dir_to_dicts[owner_dir] then
                    dir_to_dicts[owner_dir] = {}
                    dir_dict_seen[owner_dir] = {}
                end
                if not dir_dict_seen[owner_dir][name] then
                    dir_dict_seen[owner_dir][name] = true
                    dir_to_dicts[owner_dir][#dir_to_dicts[owner_dir] + 1] = name
                end
            end
        end
        if all_known then
            local filtered_dirs = {}
            for d = 1, #dirs do
                if dir_to_dicts[dirs[d]] then
                    filtered_dirs[#filtered_dirs + 1] = dirs[d]
                end
            end
            if #filtered_dirs > 0 then
                target_dirs = filtered_dirs
                per_dir_dicts = dir_to_dicts
            end
        end
    elseif opts.enabled_dicts == nil and self.populated_dirs and #self.populated_dirs > 0 then
        target_dirs = self.populated_dirs
    end

    for d = 1, #target_dirs do
        local dir = target_dirs[d]
        local dir_dicts = per_dir_dicts and per_dir_dicts[dir] or opts.enabled_dicts
        local parts = {
            shellEscape(bin),
            "--utf8-input",
            "--utf8-output",
            "--json-output",
            "--non-interactive",
        }
        if exact then
            parts[#parts + 1] = "--exact-search"
        end
        parts[#parts + 1] = "--data-dir"
        parts[#parts + 1] = shellEscape(dir)

        if dir_dicts then
            for i = 1, #dir_dicts do
                parts[#parts + 1] = "-u"
                parts[#parts + 1] = shellEscape(dir_dicts[i])
            end
        end

        parts[#parts + 1] = "--"
        for i = 1, #query_words do
            parts[#parts + 1] = shellEscape(query_words[i])
        end

        local out, err = self.runner(table.concat(parts, " "))
        if out ~= nil then
            any_success = true
            local parsed = SdcvBackend.parseJsonOutput(out, json_decode)
            for i = 1, #parsed do
                local item = parsed[i]
                local dedup_key = item.dict .. "\0" .. item.word .. "\0" .. item.definition
                if not seen[dedup_key] then
                    seen[dedup_key] = true
                    seq = seq + 1
                    item._prio = priority[item.word] or fallback_priority
                    item._seq = seq
                    results[#results + 1] = item
                end
            end
        else
            last_err = err
        end
    end

    if not any_success then
        return {}, last_err or "sdcv_failed"
    end

    table.sort(results, function(a, b)
        if a._prio ~= b._prio then
            return a._prio < b._prio
        end
        return a._seq < b._seq
    end)

    for i = 1, #results do
        results[i]._prio = nil
        results[i]._seq = nil
    end

    if self.lookup_cache_size > 0 then
        self.lookup_cache = self.lookup_cache or {}
        self.lookup_cache_order = self.lookup_cache_order or {}
        self.lookup_cache[cache_key] = { results = results, err = nil }
        self.lookup_cache_order[#self.lookup_cache_order + 1] = cache_key
        while #self.lookup_cache_order > self.lookup_cache_size do
            local oldest = table.remove(self.lookup_cache_order, 1)
            self.lookup_cache[oldest] = nil
        end
    end
    return results, nil
end

return SdcvBackend
