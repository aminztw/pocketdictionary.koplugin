local Fonts = {}

local FALLBACK_STACK = "'ZhDictBodyFont', 'Noto Serif CJK TC', 'Noto Sans CJK TC', 'Noto Serif CJK SC', 'Noto Sans CJK SC', 'Droid Sans Fallback', serif"
local FALLBACK_STACK_WITH_EXTB = "'ZhDictBodyFont', 'ZhDictExtBFont', 'Noto Serif CJK TC', 'Noto Sans CJK TC', 'Noto Serif CJK SC', 'Noto Sans CJK SC', 'Droid Sans Fallback', serif"
local DEFAULT_STACK_WITH_EXTB = "'Noto Serif CJK TC', 'Noto Sans CJK TC', 'Noto Serif CJK SC', 'Noto Sans CJK SC', 'Droid Sans Fallback', 'ZhDictExtBFont', serif"
local SUPPLEMENTARY_CJK_PATTERNS_DEFAULT = {
    "tw%-sung%-ext%-b",
    "tw%-kai%-ext%-b",
    "plangothicp2",
    "plangothic",
    "babelstonehan",
    "hanaminb",
    "simsun%-extb",
    "nomnatong",
    "ext%-?b",
}
local SUPPLEMENTARY_CJK_PATTERNS_KAI = {
    "tw%-kai%-ext%-b",
    "tw%-sung%-ext%-b",
    "plangothicp2",
    "plangothic",
    "babelstonehan",
    "hanaminb",
    "simsun%-extb",
    "nomnatong",
    "ext%-?b",
}
local cached_fonts = nil

function Fonts.clearCache()
    cached_fonts = nil
end

function Fonts.fileExists(path)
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

function Fonts.splitPath(path)
    if type(path) ~= "string" or path == "" then
        return nil, nil
    end
    local dir, file = path:match("^(.*)[/\\]([^/\\]+)$")
    if not dir then
        return ".", path
    end
    if dir == "" then
        dir = "/"
    end
    return dir, file
end

function Fonts.displayName(path)
    local _, file = Fonts.splitPath(path)
    if not file or file == "" then
        return ""
    end
    local stem = file:match("^(.+)%.[^.]+$")
    return stem or file
end

function Fonts.isSupportedFontFile(filename)
    if type(filename) ~= "string" or filename == "" then
        return false
    end
    if filename:sub(1, 1) == "." then
        return false
    end
    local ext = filename:match("%.([^.]+)$")
    if not ext then
        return false
    end
    local lower = ext:lower()
    return lower == "ttf" or lower == "otf" or lower == "ttc" or lower == "otc"
end

local function normalizePath(path)
    if type(path) ~= "string" then
        return ""
    end
    return path:gsub("/+$", ""):gsub("//+", "/")
end

local function scanDirRecursive(lfs, dir, depth, max_depth, out)
    if depth > max_depth then
        return
    end
    local mode = lfs.attributes(dir, "mode")
    if mode ~= "directory" then
        return
    end
    local ok_iter, iter, state = pcall(lfs.dir, dir)
    if not ok_iter or not iter then
        return
    end
    for entry in iter, state do
        if entry ~= "." and entry ~= ".." and entry:sub(1, 1) ~= "." then
            local full = dir .. "/" .. entry
            local fmode = lfs.attributes(full, "mode")
            if fmode == "file" and Fonts.isSupportedFontFile(entry) then
                out[#out + 1] = full
            elseif fmode == "directory" and depth < max_depth then
                scanDirRecursive(lfs, full, depth + 1, max_depth, out)
            end
        end
    end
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

local function defaultDirScanner(dir)
    local files = {}
    local lfs = loadLfs()
    if not lfs or not lfs.dir or not lfs.attributes then
        return files
    end
    scanDirRecursive(lfs, dir, 0, 3, files)
    return files
end

local function defaultUserDirs()
    local raw_dirs = {}
    local ok_ds, DataStorage = pcall(require, "datastorage")
    if ok_ds and DataStorage and DataStorage.getDataDir then
        raw_dirs[#raw_dirs + 1] = DataStorage:getDataDir() .. "/fonts"
    end
    raw_dirs[#raw_dirs + 1] = "./fonts"
    raw_dirs[#raw_dirs + 1] = "/mnt/us/fonts"

    local lfs = loadLfs()
    local cwd = nil
    if lfs and lfs.currentdir then
        local ok_cwd, cur = pcall(lfs.currentdir)
        if ok_cwd and type(cur) == "string" and cur ~= "" then
            cwd = cur:gsub("//+", "/"):gsub("/+$", "")
            if cwd == "" then
                cwd = "/"
            end
        end
    end

    local dirs = {}
    local seen = {}
    for i = 1, #raw_dirs do
        local dir = raw_dirs[i]
        if type(dir) == "string" and dir ~= "" then
            local normalized = dir:gsub("//+", "/"):gsub("/+$", "")
            if normalized == "" then
                normalized = "/"
            end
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
            if lfs and lfs.attributes then
                local ok_dev, dev = pcall(lfs.attributes, normalized, "dev")
                local ok_ino, ino = pcall(lfs.attributes, normalized, "ino")
                if ok_dev and ok_ino and type(dev) == "number" and type(ino) == "number" and ino > 0 then
                    ino_key = "ino:" .. tostring(dev) .. ":" .. tostring(ino)
                end
            end
            if not seen[path_key] and (not ino_key or not seen[ino_key]) then
                seen[path_key] = true
                if ino_key then
                    seen[ino_key] = true
                end
                dirs[#dirs + 1] = normalized
            end
        end
    end
    return dirs
end

function Fonts.listFonts(opts)
    local has_overrides = type(opts) == "table" and (opts.dir_scanner ~= nil or opts.user_dirs ~= nil or opts.font_list ~= nil)
    local use_cache = (not has_overrides) or (type(opts) == "table" and opts.cache == true)
    local force_refresh = (type(opts) == "table" and opts.force_refresh == true)
    if use_cache and not force_refresh and cached_fonts ~= nil then
        return cached_fonts
    end

    opts = opts or {}
    local scanner = opts.dir_scanner or defaultDirScanner
    local user_dirs = opts.user_dirs or defaultUserDirs()

    local seen = {}
    local user_entries = {}
    local system_entries = {}

    local function addEntry(full_path, is_user)
        if type(full_path) ~= "string" or full_path == "" then
            return
        end
        local norm = normalizePath(full_path)
        local dir, file = Fonts.splitPath(norm)
        if not Fonts.isSupportedFontFile(file) then
            return
        end
        if seen[norm] then
            if is_user then
                seen[norm].is_user = true
            end
            return
        end
        local entry = {
            name = Fonts.displayName(norm),
            path = norm,
            dir = dir,
            file = file,
            is_user = is_user and true or false,
        }
        seen[norm] = entry
        if is_user then
            user_entries[#user_entries + 1] = entry
        else
            system_entries[#system_entries + 1] = entry
        end
    end

    for i = 1, #user_dirs do
        local dir = user_dirs[i]
        if type(dir) == "string" and dir ~= "" then
            local found = scanner(dir)
            if type(found) == "table" then
                for j = 1, #found do
                    addEntry(found[j], true)
                end
            end
        end
    end

    local sys_list = opts.font_list
    if sys_list == nil then
        local ok_fl, FontList = pcall(require, "fontlist")
        if ok_fl and FontList and FontList.getFontList then
            local ok_get, list = pcall(function() return FontList:getFontList() end)
            if ok_get and type(list) == "table" then
                sys_list = list
            end
        end
    end
    if type(sys_list) == "table" then
        for i = 1, #sys_list do
            addEntry(sys_list[i], false)
        end
    end

    local function sortByName(a, b)
        local la = a.name:lower()
        local lb = b.name:lower()
        if la ~= lb then
            return la < lb
        end
        return a.path < b.path
    end

    table.sort(user_entries, sortByName)
    table.sort(system_entries, sortByName)

    local combined = {}
    for i = 1, #user_entries do
        combined[#combined + 1] = user_entries[i]
    end
    for i = 1, #system_entries do
        local entry = system_entries[i]
        if not entry.is_user then
            combined[#combined + 1] = entry
        end
    end
    if use_cache then
        cached_fonts = combined
    end
    return combined
end

function Fonts.findSupplementaryCjkFont(opts)
    opts = opts or {}
    local body_font = type(opts.body_font) == "string" and opts.body_font or ""
    local body_norm = normalizePath(body_font):lower()
    local fonts = opts.fonts or Fonts.listFonts()
    if type(fonts) ~= "table" or #fonts == 0 then
        return nil
    end

    local fallback_setting = opts.fallback_font
    if fallback_setting == nil then
        local ok_s, G_rs = pcall(function() return _G.G_reader_settings end)
        if ok_s and G_rs and type(G_rs.readSetting) == "function" then
            local ok_r, val = pcall(G_rs.readSetting, G_rs, "fallback_font")
            if ok_r and type(val) == "string" and val ~= "" then
                fallback_setting = val
            end
        end
    end

    if type(fallback_setting) == "string" and fallback_setting ~= "" then
        local target = fallback_setting:lower()
        for i = 1, #fonts do
            local entry = fonts[i]
            if type(entry) == "table" and type(entry.path) == "string" and entry.path ~= "" then
                local p_norm = normalizePath(entry.path):lower()
                local name_l = type(entry.name) == "string" and entry.name:lower() or ""
                if p_norm ~= body_norm and name_l == target then
                    return entry.path
                end
            end
        end
    end

    local body_file = body_norm:match("([^/\\]+)$") or body_norm
    local patterns = body_file:find("kai", 1, true)
        and SUPPLEMENTARY_CJK_PATTERNS_KAI
        or SUPPLEMENTARY_CJK_PATTERNS_DEFAULT

    for p = 1, #patterns do
        local pat = patterns[p]
        for i = 1, #fonts do
            local entry = fonts[i]
            if type(entry) == "table" and type(entry.path) == "string" and entry.path ~= "" then
                local p_norm = normalizePath(entry.path):lower()
                if p_norm ~= body_norm then
                    local name_l = type(entry.name) == "string" and entry.name:lower() or ""
                    local file_l = type(entry.file) == "string" and entry.file:lower() or ""
                    if name_l:find(pat) or file_l:find(pat) then
                        return entry.path
                    end
                end
            end
        end
    end

    return nil
end

function Fonts.buildBodyCss(base_css, font_path, exists_fn, extb_path)
    local check = exists_fn or Fonts.fileExists
    local has_body = type(font_path) == "string" and font_path ~= "" and check(font_path)
    local has_extb = type(extb_path) == "string" and extb_path ~= "" and check(extb_path)

    if not has_body then
        if has_extb then
            local extb_dir, extb_file = Fonts.splitPath(extb_path)
            if extb_dir and extb_file and extb_file ~= "" then
                local escaped_extb = extb_file:gsub("\\", "\\\\"):gsub('"', '\\"')
                local css = table.concat({
                    "@font-face { font-family: 'ZhDictExtBFont'; src: url(\"" .. escaped_extb .. "\"); }",
                    base_css or "",
                    "body { font-family: " .. DEFAULT_STACK_WITH_EXTB .. "; }",
                }, "\n")
                return css, extb_dir
            end
        end
        return base_css or "", nil
    end

    local dir, filename = Fonts.splitPath(font_path)
    if not dir or not filename or filename == "" then
        return base_css or "", nil
    end

    local escaped_file = filename:gsub("\\", "\\\\"):gsub('"', '\\"')
    if has_extb then
        local extb_dir, extb_file = Fonts.splitPath(extb_path)
        if extb_dir == dir and extb_file and extb_file ~= "" and extb_file ~= filename then
            local escaped_extb = extb_file:gsub("\\", "\\\\"):gsub('"', '\\"')
            local css = table.concat({
                "@font-face { font-family: 'ZhDictBodyFont'; src: url(\"" .. escaped_file .. "\"); }",
                "@font-face { font-family: 'ZhDictExtBFont'; src: url(\"" .. escaped_extb .. "\"); }",
                base_css or "",
                "body { font-family: " .. FALLBACK_STACK_WITH_EXTB .. "; }",
            }, "\n")
            return css, dir
        end
    end

    local css = table.concat({
        "@font-face { font-family: 'ZhDictBodyFont'; src: url(\"" .. escaped_file .. "\"); }",
        base_css or "",
        "body { font-family: " .. FALLBACK_STACK .. "; }",
    }, "\n")
    return css, dir
end

return Fonts
