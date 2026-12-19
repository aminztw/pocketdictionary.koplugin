local SdcvBackend = {}
SdcvBackend.__index = SdcvBackend

local DEFAULT_MAX_FUZZY_WORDS = 2

SdcvBackend.DEFAULT_CSS = table.concat({
    "body { color: #000000; background: #ffffff; line-height: 1.55; margin: 0; padding: 0.5em 0.75em; }",
    "h2 { font-size: 1.35em; margin: 0 0 0.2em 0; padding: 0; font-weight: bold; }",
    ".zhdict-note { font-size: 0.85em; color: #333333; margin: 0 0 0.25em 0; }",
    ".zhdict-meta { font-size: 0.8em; color: #444444; border-bottom: 1px solid #888888; padding-bottom: 0.35em; margin-bottom: 0.6em; }",
    ".zhdict-body { margin-top: 0.25em; }",
    "p { margin: 0.35em 0; }",
    "ol, ul { margin: 0.35em 0; padding-left: 1.4em; }",
    "li { margin: 0.2em 0; }",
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

local function defaultRunner(cmd)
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

local function detectDataDirs()
    local candidates = {}
    local seen = {}
    local ok_lfs, lfs_mod = pcall(require, "lfs")
    if not ok_lfs then
        lfs_mod = nil
    end

    local function addDir(dir)
        if type(dir) ~= "string" or dir == "" then
            return
        end
        local normalized = dir:gsub("/+$", "")
        if normalized == "" then
            normalized = dir
        end
        if seen[normalized] then
            return
        end
        if isDirectory(normalized, lfs_mod) then
            seen[normalized] = true
            candidates[#candidates + 1] = normalized
        end
    end

    local ok_ds, DataStorage = pcall(require, "datastorage")
    if ok_ds and DataStorage and DataStorage.getDataDir then
        addDir(DataStorage:getDataDir() .. "/data/dict")
    end
    local env_dir = os.getenv("STARDICT_DATA_DIR")
    if env_dir then
        addDir(env_dir)
    end
    addDir("./data/dict")

    return candidates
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
        runner = opts.runner or defaultRunner,
        json_decode = opts.json_decode,
        cached_dicts = nil,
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
        self.data_dirs = detectDataDirs()
    end
    return self.data_dirs
end

function SdcvBackend:getJsonDecode()
    if not self.json_decode then
        local ok, json = pcall(require, "json")
        if ok and json and type(json.decode) == "function" then
            self.json_decode = json.decode
        end
    end
    return self.json_decode
end

function SdcvBackend:listDictionaries(force_refresh)
    if self.cached_dicts and not force_refresh then
        return self.cached_dicts
    end

    local dirs = self:getDataDirs()
    local bin = self:getSdcvBin()
    local dicts = {}
    local seen = {}

    for i = 1, #dirs do
        local cmd = shellEscape(bin)
            .. " --utf8-output --list-dicts --data-dir "
            .. shellEscape(dirs[i])
        local out = self.runner(cmd)
        if type(out) == "string" and out ~= "" then
            for raw_line in out:gmatch("[^\r\n]+") do
                local line = raw_line:match("^%s*(.-)%s*$")
                if line and line ~= "" and not line:find("^Dictionary's name") then
                    local name = line:match("^(.-)%s+%d+%s*$")
                    if name and name ~= "" and not seen[name] then
                        seen[name] = true
                        dicts[#dicts + 1] = name
                    end
                end
            end
        end
    end

    self.cached_dicts = dicts
    return dicts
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

    for d = 1, #dirs do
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
        parts[#parts + 1] = shellEscape(dirs[d])

        if opts.enabled_dicts then
            for i = 1, #opts.enabled_dicts do
                parts[#parts + 1] = "-u"
                parts[#parts + 1] = shellEscape(opts.enabled_dicts[i])
            end
        end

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

    return results, nil
end

return SdcvBackend
