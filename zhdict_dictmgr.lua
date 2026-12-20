local DictMgr = {}
DictMgr.__index = DictMgr

DictMgr.COPIED_MOEDICT_SUBDIR = "zhdict_moedict"

local STARDICT_EXTS = {
    ".ifo",
    ".idx",
    ".idx.gz",
    ".idx.oft",
    ".idx.clt",
    ".dict",
    ".dict.dz",
    ".syn",
    ".syn.oft",
    ".syn.clt",
    ".syn.dz",
    ".tdx",
    ".clt",
}

local COPY_CHUNK_SIZE = 65536

local function normalizePath(path)
    if type(path) ~= "string" or path == "" then
        return nil
    end
    local norm = path:gsub("//+", "/"):gsub("/+$", "")
    if norm == "" then
        norm = "/"
    end
    return norm
end

local function isInsideDir(path, dir)
    local p = normalizePath(path)
    local d = normalizePath(dir)
    if not p or not d then
        return false
    end

    if p == d then
        return true
    end
    if d == "/" then
        return p:sub(1, 1) == "/"
    end
    return p:sub(1, #d + 1) == (d .. "/")
end

local function isSymlink(path, lfs_mod)
    if not path or not lfs_mod then
        return false
    end
    local symlink_attr = lfs_mod.symlinkattributes
    if type(symlink_attr) ~= "function" then
        return false
    end
    local ok, mode = pcall(symlink_attr, path, "mode")
    return ok and mode == "link"
end

local function hasSymlinkComponent(path, lfs_mod)
    local norm = normalizePath(path)
    if not norm or norm == "." then
        return isSymlink(norm, lfs_mod)
    end
    local absolute = norm:sub(1, 1) == "/"
    local current = absolute and "/" or ""
    for part in norm:gmatch("[^/]+") do
        if part ~= "." then
            if part == ".." then
                return true
            end
            current = (current == "" or current == "/") and (current .. part) or (current .. "/" .. part)
            if isSymlink(current, lfs_mod) then
                return true
            end
        end
    end
    return false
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

local function fileSize(path, lfs_mod)
    if lfs_mod and lfs_mod.attributes then
        local ok, sz = pcall(lfs_mod.attributes, path, "size")
        if ok and type(sz) == "number" and sz >= 0 then
            return sz
        end
    end
    local fh = io.open(path, "rb")
    if not fh then
        return 0
    end
    local sz = fh:seek("end") or 0
    fh:close()
    return sz
end

local function isDirectory(path, lfs_mod)
    if type(path) ~= "string" or path == "" or not lfs_mod or not lfs_mod.attributes then
        return false
    end
    local ok, mode = pcall(lfs_mod.attributes, path, "mode")
    return ok and mode == "directory"
end

local function resolveLfs(explicit)
    if explicit ~= nil then
        return explicit
    end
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

local function resolveDefaultKoreaderDictDir()
    local ok_defaults, G_defaults = pcall(function() return _G.G_defaults end)
    if ok_defaults and G_defaults and G_defaults.readSetting then
        local ok_read, configured = pcall(G_defaults.readSetting, G_defaults, "STARDICT_DATA_DIR")
        if ok_read and type(configured) == "string" and configured ~= "" then
            return normalizePath(configured)
        end
    end
    local env_dir = os.getenv("STARDICT_DATA_DIR")
    if type(env_dir) == "string" and env_dir ~= "" then
        return normalizePath(env_dir)
    end
    local ok_ds, DataStorage = pcall(require, "datastorage")
    if ok_ds and DataStorage and DataStorage.getDataDir then
        return normalizePath(DataStorage:getDataDir() .. "/data/dict")
    end
    return "./data/dict"
end

local function dedupeDirs(raw_dirs, lfs_mod, exclude_dir)
    local cwd = nil
    if lfs_mod and lfs_mod.currentdir then
        local ok_cwd, cur = pcall(lfs_mod.currentdir)
        if ok_cwd and type(cur) == "string" and cur ~= "" then
            cwd = normalizePath(cur)
        end
    end

    local result = {}
    local seen = {}
    local excl_norm = exclude_dir and normalizePath(exclude_dir) or nil

    for i = 1, #raw_dirs do
        local norm = normalizePath(raw_dirs[i])
        if norm and (not excl_norm or not isInsideDir(norm, excl_norm)) then
            local resolved = norm
            if norm == "." and cwd then
                resolved = cwd
            elseif norm:sub(1, 2) == "./" and cwd then
                resolved = (cwd == "/") and norm:sub(2) or (cwd .. norm:sub(2))
            end
            local path_key = "path:" .. resolved
            local ino_key = nil
            if lfs_mod and lfs_mod.attributes then
                local ok_dev, dev = pcall(lfs_mod.attributes, norm, "dev")
                local ok_ino, ino = pcall(lfs_mod.attributes, norm, "ino")
                if ok_dev and ok_ino and type(dev) == "number" and type(ino) == "number" and ino > 0 then
                    ino_key = "ino:" .. tostring(dev) .. ":" .. tostring(ino)
                end
            end
            if not seen[path_key] and (not ino_key or not seen[ino_key]) then
                seen[path_key] = true
                if ino_key then
                    seen[ino_key] = true
                end
                result[#result + 1] = norm
            end
        end
    end
    return result
end

local function mkdirRecursive(dir, lfs_mod)
    local norm = normalizePath(dir)
    if not norm then
        return false, "invalid_dir"
    end
    if not lfs_mod or not lfs_mod.mkdir then
        return false, "missing_lfs"
    end
    if hasSymlinkComponent(norm, lfs_mod) then
        return false, "symlink_path"
    end
    if isDirectory(norm, lfs_mod) then
        return true, nil
    end

    local prefix = (norm:sub(1, 1) == "/") and "/" or ""
    local cur = prefix
    for part in norm:gmatch("[^/]+") do
        if cur == "" or cur == "/" then
            cur = cur .. part
        else
            cur = cur .. "/" .. part
        end
        if not isDirectory(cur, lfs_mod) then
            local ok, err = lfs_mod.mkdir(cur)
            if not ok and not isDirectory(cur, lfs_mod) then
                return false, tostring(err or ("mkdir failed: " .. cur))
            end
        end
    end
    return isDirectory(norm, lfs_mod), nil
end

local function copyFileAtomic(src_path, dst_path, lfs_mod)
    local tmp_path = dst_path .. ".tmp"
    if hasSymlinkComponent(src_path, lfs_mod)
        or hasSymlinkComponent(dst_path, lfs_mod)
        or isSymlink(tmp_path, lfs_mod) then
        return false, "symlink_path", 0
    end
    local src_fh, src_err = io.open(src_path, "rb")
    if not src_fh then
        return false, tostring(src_err or ("cannot open source: " .. src_path)), 0
    end

    local dst_fh, dst_err = io.open(tmp_path, "wb")
    if not dst_fh then
        src_fh:close()
        return false, tostring(dst_err or ("cannot open destination: " .. tmp_path)), 0
    end

    local total = 0
    while true do
        local chunk = src_fh:read(COPY_CHUNK_SIZE)
        if not chunk then
            break
        end
        local ok_w, w_err = dst_fh:write(chunk)
        if not ok_w then
            src_fh:close()
            dst_fh:close()
            os.remove(tmp_path)
            return false, tostring(w_err or "write failed"), total
        end
        total = total + #chunk
    end

    src_fh:close()
    local ok_c, c_err = dst_fh:close()
    if ok_c == false then
        os.remove(tmp_path)
        return false, tostring(c_err or "close failed"), total
    end

    os.remove(dst_path)
    local ok_r, r_err = os.rename(tmp_path, dst_path)
    if not ok_r then
        os.remove(tmp_path)
        return false, tostring(r_err or "rename failed"), total
    end
    return true, nil, total
end

local function isDirEmpty(dir, lfs_mod)
    if not lfs_mod or not lfs_mod.dir then
        return false
    end
    local ok_iter, iter, state = pcall(lfs_mod.dir, dir)
    if not ok_iter or not iter then
        return false
    end
    for entry in iter, state do
        if entry ~= "." and entry ~= ".." then
            return false
        end
    end
    return true
end

function DictMgr.formatSize(bytes)
    local n = tonumber(bytes) or 0
    if n < 0 then
        n = 0
    end
    if n < 1024 then
        return string.format("%d B", math.floor(n))
    elseif n < 1024 * 1024 then
        return string.format("%d KB", math.floor(n / 1024 + 0.5))
    else
        return string.format("%.1f MB", n / (1024 * 1024))
    end
end

function DictMgr:new(opts)
    opts = opts or {}
    local lfs_mod = resolveLfs(opts.lfs)
    local plugin_dir = normalizePath(opts.plugin_dir)
    local bundled_dir = plugin_dir and (plugin_dir .. "/dicts") or nil
    local koreader_dict_dir = normalizePath(opts.koreader_dict_dir) or resolveDefaultKoreaderDictDir()

    local raw_external = opts.external_dirs
    if not raw_external then
        raw_external = {}
        raw_external[#raw_external + 1] = koreader_dict_dir
        raw_external[#raw_external + 1] = koreader_dict_dir .. "_ext"
    end

    local external_dirs = dedupeDirs(raw_external, lfs_mod, bundled_dir)

    return setmetatable({
        plugin_dir = plugin_dir,
        bundled_dir = bundled_dir,
        koreader_dict_dir = koreader_dict_dir,
        external_dirs = external_dirs,
        lfs = lfs_mod,
    }, self)
end

function DictMgr:bundledMoedictDir()
    if not self.bundled_dir then
        return nil
    end
    return self.bundled_dir .. "/moedict"
end

function DictMgr:copiedMoedictDir()
    if not self.koreader_dict_dir then
        return nil
    end

    function DictMgr:copiedBundledDir(entry)
        if not self.koreader_dict_dir or type(entry) ~= "table"
            or type(entry.dir) ~= "string" then
            return nil
        end
        local folder = entry.dir:match("([^/]+)$")
        if not folder then
            return nil
        end
        return self.koreader_dict_dir .. "/zhdict_" .. folder
    end

    function DictMgr:hasCopiedBundled(entry)
        local dir = self:copiedBundledDir(entry)
        if not dir or type(entry.stem) ~= "string" then
            return false
        end
        return fileExists(dir .. "/" .. entry.stem .. ".ifo")
    end
    return self.koreader_dict_dir .. "/" .. DictMgr.COPIED_MOEDICT_SUBDIR
end

function DictMgr:parseIfoBookname(ifo_path, fallback_stem)
    local fh = io.open(ifo_path, "rb")
    if not fh then
        return fallback_stem or ""
    end
    local line_no = 0
    for line in fh:lines() do
        line_no = line_no + 1
        local clean = line:gsub("\r$", "")
        if line_no == 1 then
            clean = clean:gsub("^\239\187\191", "")
        end
        local name = clean:match("^bookname%s*=%s*(.+)$")
        if name then
            local trimmed = name:match("^%s*(.-)%s*$")
            fh:close()
            if trimmed and trimmed ~= "" then
                return trimmed
            end
            return fallback_stem or ""
        end

    end
    fh:close()
    return fallback_stem or ""
end

function DictMgr:parseIfoMetadata(ifo_path)
    local metadata = {}
    local fh = io.open(ifo_path, "rb")
    if not fh then
        return metadata
    end
    for line in fh:lines() do
        local clean = line:gsub("\r$", ""):gsub("^\239\187\191", "")
        local key, value = clean:match("^([^=]+)=(.*)$")
        if key and value then
            metadata[key] = value
        end
    end
    fh:close()
    return metadata
end

function DictMgr:hasBundledMoedict()
    local dir = self:bundledMoedictDir()
    return dir ~= nil and fileExists(dir .. "/moedict.ifo")
end

function DictMgr:hasCopiedMoedict()
    local dir = self:copiedMoedictDir()
    return dir ~= nil and fileExists(dir .. "/moedict.ifo")
end

function DictMgr:getBundledMoedictSize()
    local dir = self:bundledMoedictDir()
    if not dir then
        return 0
    end
    local total = 0
    for i = 1, #STARDICT_EXTS do
        local p = dir .. "/moedict" .. STARDICT_EXTS[i]
        if fileExists(p) then
            total = total + fileSize(p, self.lfs)
        end
    end
    return total
end

function DictMgr:scanRoot(root_dir, is_builtin, out, seen_ifo)
    local norm_root = normalizePath(root_dir)
    if not norm_root or not isDirectory(norm_root, self.lfs) or not self.lfs.dir
        or hasSymlinkComponent(norm_root, self.lfs) then
        return
    end
    local copied_dir = self:copiedMoedictDir()

    local function walk(dir, depth)
        if depth > 3 then
            return
        end
        local ok_iter, iter, state = pcall(self.lfs.dir, dir)
        if not ok_iter or not iter then
            return
        end
        for entry in iter, state do
            if entry ~= "." and entry ~= ".." and entry:sub(1, 1) ~= "." then
                local full = dir .. "/" .. entry
                local ok_m, mode = pcall(self.lfs.attributes, full, "mode")
                if ok_m and not isSymlink(full, self.lfs) and mode == "directory" then
                    if depth < 3 then
                        walk(full, depth + 1)
                    end
                elseif ok_m and not isSymlink(full, self.lfs) and mode == "file"
                    and entry:lower():sub(-4) == ".ifo" then
                    local canon = normalizePath(full)
                    if canon and not seen_ifo[canon] then
                        seen_ifo[canon] = true
                        local stem = entry:sub(1, -5)
                        local files = {}
                        local total_bytes = 0
                        for i = 1, #STARDICT_EXTS do
                            local companion = dir .. "/" .. stem .. STARDICT_EXTS[i]
                            if fileExists(companion) then
                                files[#files + 1] = companion
                                total_bytes = total_bytes + fileSize(companion, self.lfs)
                            end
                        end
                        local source
                        local metadata = self:parseIfoMetadata(canon)
                        if is_builtin then
                            source = "builtin"
                        elseif copied_dir and isInsideDir(dir, copied_dir) then
                            source = "copied_moedict"
                        elseif self:bundledSourceFolderFromCopiedDir(dir) then
                            source = "copied_builtin"
                        else
                            source = "koreader"
                        end

                        function DictMgr:bundledSourceFolderFromCopiedDir(dir)
                            local norm = normalizePath(dir)
                            local root = normalizePath(self.koreader_dict_dir)
                            if not norm or not root or not isInsideDir(norm, root) then
                                return nil
                            end
                            local folder = norm:match("/zhdict_([^/]+)$")
                            if not folder or not self.bundled_dir then
                                return nil
                            end
                            local source = self.bundled_dir .. "/" .. folder
                            return isDirectory(source, self.lfs) and folder or nil
                        end
                        out[#out + 1] = {
                            name = self:parseIfoBookname(canon, stem),
                            stem = stem,
                            ifo_path = canon,
                            dir = dir,
                            root_dir = norm_root,
                            subdir = (dir ~= norm_root) and dir or nil,
                            files = files,
                            size_bytes = total_bytes,
                            wordcount = tonumber(metadata.wordcount),
                            is_builtin = is_builtin and true or false,
                            deletable = not is_builtin,
                            source = source,
                        }
                    end
                end
            end
        end
    end

    walk(norm_root, 0)
end

function DictMgr:scan()
    local results = {}
    local seen_ifo = {}

    if not self.lfs then
        return results
    end

    if self.bundled_dir then
        self:scanRoot(self.bundled_dir, true, results, seen_ifo)
    end
    for i = 1, #self.external_dirs do
        self:scanRoot(self.external_dirs[i], false, results, seen_ifo)
    end

    table.sort(results, function(a, b)
        if a.is_builtin ~= b.is_builtin then
            return a.is_builtin
        end
        if a.is_builtin and b.is_builtin then
            local pa = 99
            local pb = 99
            local folder_a = (a.dir or ""):match("([^/]+)$")
            local folder_b = (b.dir or ""):match("([^/]+)$")
            if folder_a == "moedict" then pa = 1
            elseif folder_a == "moedict-concised" then pa = 2
            elseif folder_a == "moedict-mini" then pa = 3
            elseif folder_a == "moedict-idioms" then pa = 4
            end
            if folder_b == "moedict" then pb = 1
            elseif folder_b == "moedict-concised" then pb = 2
            elseif folder_b == "moedict-mini" then pb = 3
            elseif folder_b == "moedict-idioms" then pb = 4
            end
            if pa ~= pb then
                return pa < pb
            end
        end
        local la = (a.name or ""):lower()
        local lb = (b.name or ""):lower()
        if la ~= lb then
            return la < lb
        end
        return (a.ifo_path or "") < (b.ifo_path or "")
    end)

    return results
end

function DictMgr:copyBundledMoedict()
    if not self:hasBundledMoedict() then
        return false, "bundled_moedict_missing", 0
    end

    function DictMgr:copyBundledDictionary(entry)
        if type(entry) ~= "table" or not entry.is_builtin or type(entry.files) ~= "table" then
            return false, "invalid_bundled_dictionary", 0
        end
        local dst_dir = self:copiedBundledDir(entry)
        if not dst_dir then
            return false, "missing_koreader_dict_dir", 0
        end
        if hasSymlinkComponent(entry.dir, self.lfs) or hasSymlinkComponent(dst_dir, self.lfs) then
            return false, "symlink_path", 0
        end
        local ok_mk, mk_err = mkdirRecursive(dst_dir, self.lfs)
        if not ok_mk then
            return false, mk_err or "mkdir_failed", 0
        end
        local copied = 0
        local total_bytes = 0
        for i = 1, #entry.files do
            local src_path = entry.files[i]
            local filename = src_path:match("([^/]+)$")
            if filename then
                local dst_path = dst_dir .. "/" .. filename
                local ok_c, c_err, size = copyFileAtomic(src_path, dst_path, self.lfs)
                if not ok_c then
                    return false, c_err or "copy_failed", total_bytes
                end
                copied = copied + 1
                total_bytes = total_bytes + (size or 0)
            end
        end
        if copied == 0 then
            return false, "no_files_copied", 0
        end
        return true, copied, total_bytes
    end
    local src_dir = self:bundledMoedictDir()
    local dst_dir = self:copiedMoedictDir()
    if not dst_dir then
        return false, "missing_koreader_dict_dir", 0
    end
    if hasSymlinkComponent(src_dir, self.lfs) or hasSymlinkComponent(dst_dir, self.lfs) then
        return false, "symlink_path", 0
    end

    local ok_mk, mk_err = mkdirRecursive(dst_dir, self.lfs)
    if not ok_mk then
        return false, mk_err or "mkdir_failed", 0
    end

    local copied = 0
    local total_bytes = 0
    for i = 1, #STARDICT_EXTS do
        local filename = "moedict" .. STARDICT_EXTS[i]
        local src_path = src_dir .. "/" .. filename
        if fileExists(src_path) then
            local dst_path = dst_dir .. "/" .. filename
            local ok_c, c_err, sz = copyFileAtomic(src_path, dst_path, self.lfs)
            if not ok_c then
                return false, c_err or "copy_failed", total_bytes
            end
            copied = copied + 1
            total_bytes = total_bytes + (sz or 0)
        end
    end

    if copied == 0 then
        return false, "no_files_copied", 0
    end
    return true, copied, total_bytes
end

function DictMgr:removeCopiedMoedict()
    local dst_dir = self:copiedMoedictDir()
    if not dst_dir then
        return false, "missing_koreader_dict_dir"
    end

    function DictMgr:removeCopiedBundledDictionary(entry)
        local dst_dir = self:copiedBundledDir(entry)
        if not dst_dir then
            return false, "missing_koreader_dict_dir"
        end
        if not self.lfs or not isDirectory(dst_dir, self.lfs) then
            return true, 0
        end
        if hasSymlinkComponent(dst_dir, self.lfs) then
            return false, "symlink_path"
        end
        local removed = 0
        for i = 1, #entry.files do
            local filename = entry.files[i]:match("([^/]+)$")
            local target = filename and dst_dir .. "/" .. filename or nil
            if target and fileExists(target) then
                local ok_rm, rm_err = os.remove(target)
                if not ok_rm then
                    return false, tostring(rm_err or ("remove failed: " .. target))
                end
                removed = removed + 1
            end
        end
        if isDirEmpty(dst_dir, self.lfs) and self.lfs.rmdir then
            pcall(self.lfs.rmdir, dst_dir)
        end
        return true, removed
    end
    if self.bundled_dir and isInsideDir(dst_dir, self.bundled_dir) then
        return false, "builtin_protected"
    end
    if not self.lfs or not isDirectory(dst_dir, self.lfs) then
        return true, 0
    end
    if hasSymlinkComponent(dst_dir, self.lfs) then
        return false, "symlink_path"
    end

    local removed = 0
    local ok_iter, iter, state = pcall(self.lfs.dir, dst_dir)
    if ok_iter and iter then
        local targets = {}
        local allowed = {}
        for i = 1, #STARDICT_EXTS do
            allowed["moedict" .. STARDICT_EXTS[i]] = true
        end
        for entry in iter, state do
            if entry ~= "." and entry ~= ".." and allowed[entry] then
                targets[#targets + 1] = dst_dir .. "/" .. entry
            end
        end
        for i = 1, #targets do
            local p = targets[i]
            local ok_m, mode = pcall(self.lfs.attributes, p, "mode")
            if ok_m and mode == "file" and not hasSymlinkComponent(p, self.lfs) then
                local ok_rm, rm_err = os.remove(p)
                if not ok_rm then
                    return false, tostring(rm_err or ("remove failed: " .. p))
                end
                removed = removed + 1
            end
        end
    end

    if isDirEmpty(dst_dir, self.lfs) and self.lfs.rmdir then
        pcall(self.lfs.rmdir, dst_dir)
    end
    return true, removed
end

function DictMgr:deleteDictionary(entry)
    if type(entry) ~= "table" then
        return false, "invalid_entry"
    end
    if entry.is_builtin or not entry.deletable then
        return false, "builtin_protected"
    end
    if self.bundled_dir then
        if isInsideDir(entry.dir, self.bundled_dir) or isInsideDir(entry.ifo_path, self.bundled_dir) then
            return false, "builtin_protected"
        end
    end

    local files = entry.files
    if type(files) ~= "table" or #files == 0 then
        return false, "no_files"
    end
    local root_dir = normalizePath(entry.root_dir)
    local entry_dir = normalizePath(entry.dir)
    if not root_dir or not entry_dir or not isInsideDir(entry_dir, root_dir)
        or hasSymlinkComponent(root_dir, self.lfs)
        or hasSymlinkComponent(entry_dir, self.lfs) then
        return false, "unsafe_path"
    end

    local ifo_path = normalizePath(entry.ifo_path)
    if not ifo_path or not isInsideDir(ifo_path, entry_dir) then
        return false, "unsafe_path"
    end
    local stem = (entry.stem or ""):gsub("[/\\]", "")
    local allowed = {}
    for i = 1, #STARDICT_EXTS do
        allowed[entry_dir .. "/" .. stem .. STARDICT_EXTS[i]] = true
    end

    local removed = 0
    for i = 1, #files do
        local p = normalizePath(files[i])
        if not p or not allowed[p] or hasSymlinkComponent(p, self.lfs) then
            return false, "unsafe_path"
        end
        if self.bundled_dir and isInsideDir(p, self.bundled_dir) then
            return false, "builtin_protected"
        end
        if fileExists(p) then
            local ok_rm, rm_err = os.remove(p)
            if not ok_rm then
                return false, tostring(rm_err or ("remove failed: " .. p))
            end
            removed = removed + 1
        end
    end

    local subdir = normalizePath(entry.subdir)
    if subdir and root_dir and subdir ~= root_dir and isInsideDir(subdir, root_dir) then
        if isDirEmpty(subdir, self.lfs) and self.lfs and self.lfs.rmdir then
            pcall(self.lfs.rmdir, subdir)
        end
    end

    return true, removed
end

local LANG_ZH = { zho = true, cmn = true, zh = true, chi = true, yue = true }
local LANG_EN = { eng = true, en = true }
local LANG_JA = { jpn = true, ja = true }
local LANG_KO = { kor = true, ko = true }

local function normalizeLangCode(val)
    if type(val) == "table" then
        val = val[1]
    end
    if type(val) ~= "string" then
        return ""
    end
    return val:lower():match("^%s*(.-)%s*$") or ""
end

local function classifyCatalogEntry(lang_in, lang_out)
    local in_zh, out_zh = LANG_ZH[lang_in], LANG_ZH[lang_out]
    local in_en, out_en = LANG_EN[lang_in], LANG_EN[lang_out]
    local in_ja, out_ja = LANG_JA[lang_in], LANG_JA[lang_out]
    local in_ko, out_ko = LANG_KO[lang_in], LANG_KO[lang_out]

    if in_zh and out_en then
        return "zh_en", 1, "dir_zh_to_en"
    elseif in_en and out_zh then
        return "zh_en", 1, "dir_en_to_zh"
    elseif in_zh and out_zh then
        return "zh_zh", 2, "dir_zh_to_zh"
    elseif in_en and out_en then
        return "en_en", 3, "dir_en_to_en"
    elseif in_ja and out_en then
        return "ja_ko", 4, "dir_ja_to_en"
    elseif in_ja and out_zh then
        return "ja_ko", 4, "dir_ja_to_zh"
    elseif in_en and out_ja then
        return "ja_ko", 4, "dir_en_to_ja"
    elseif in_zh and out_ja then
        return "ja_ko", 4, "dir_zh_to_ja"
    elseif in_ko and out_en then
        return "ja_ko", 4, "dir_ko_to_en"
    elseif in_ko and out_zh then
        return "ja_ko", 4, "dir_ko_to_zh"
    elseif in_ja and out_ja then
        return "ja_ko", 4, "dir_ja_to_ja"
    elseif in_ko and out_ko then
        return "ja_ko", 4, "dir_ko_to_ko"
    elseif (in_ja or in_ko) and (out_ja or out_ko) then
        return "ja_ko", 4, lang_in .. "→" .. lang_out
    end
    return nil, nil, nil
end

local function isRecommendedDict(name)
    if type(name) ~= "string" or name == "" then
        return false
    end
    local lower = name:lower()
    if lower:find("jmnedict", 1, true) then
        return false
    end
    return lower:find("cedict", 1, true) ~= nil
        or lower:find("wiktionary", 1, true) ~= nil
        or lower:find("wordnet", 1, true) ~= nil
        or lower:find("gcide", 1, true) ~= nil
        or lower:find("jmdict", 1, true) ~= nil
end

function DictMgr.formatEntryCount(n)
    local num = tonumber(n)
    if not num or num <= 0 then
        return ""
    end
    if num >= 100000 then
        return string.format("%dk", math.floor(num / 1000 + 0.5))
    elseif num >= 1000 then
        local val = math.floor(num / 100 + 0.5) / 10
        if val == math.floor(val) then
            return string.format("%dk", math.floor(val))
        end
        return string.format("%.1fk", val)
    end
    return tostring(math.floor(num))
end

function DictMgr.filterCuratedCatalog(raw_catalog, category_filter)
    local source = raw_catalog
    if type(source) == "table" and source[1] == nil and type(source.dictionaries) == "table" then
        source = source.dictionaries
    end
    if type(source) ~= "table" then
        return {}
    end

    local filter = (type(category_filter) == "string" and category_filter ~= "") and category_filter or "all"
    local items = {}

    for i = 1, #source do
        local entry = source[i]
        if type(entry) == "table" and type(entry.name) == "string" and entry.name ~= ""
            and type(entry.url) == "string" and entry.url ~= "" then
            local lang_in = normalizeLangCode(entry.lang_in)
            local lang_out = normalizeLangCode(entry.lang_out)
            local category, priority, dir_tag = classifyCatalogEntry(lang_in, lang_out)
            if category then
                local matches = (filter == "all")
                    or (filter == "zh" and (category == "zh_en" or category == "zh_zh"))
                    or (filter == "en" and category == "en_en")
                    or (filter == "ja_ko" and category == "ja_ko")
                    or (filter == category)
                if matches then
                    items[#items + 1] = {
                        name = entry.name,
                        lang_in = lang_in,
                        lang_out = lang_out,
                        category = category,
                        priority = priority,
                        dir_tag = dir_tag,
                        entries = tonumber(entry.entries) or 0,
                        license = type(entry.license) == "string" and entry.license or "",
                        url = entry.url,
                        recommended = isRecommendedDict(entry.name),
                        raw = entry,
                    }
                end
            end
        end
    end

    table.sort(items, function(a, b)
        if a.priority ~= b.priority then
            return a.priority < b.priority
        end
        if a.recommended ~= b.recommended then
            return a.recommended
        end
        if a.entries ~= b.entries then
            return a.entries > b.entries
        end
        return a.name:lower() < b.name:lower()
    end)

    return items
end

function DictMgr.loadCuratedCatalog(category_filter, catalog_override)
    if catalog_override ~= nil then
        return DictMgr.filterCuratedCatalog(catalog_override, category_filter), true
    end
    local ok, raw = pcall(require, "ui/data/dictionaries")
    if not ok or type(raw) ~= "table" then
        return {}, false
    end
    return DictMgr.filterCuratedCatalog(raw, category_filter), true
end

function DictMgr.downloadCatalogDict(reader_dict, raw_entry)
    if type(reader_dict) ~= "table" or type(raw_entry) ~= "table" then
        return false, "downloader_unavailable"
    end
    if type(reader_dict.downloadDictionaryPrep) == "function" then
        local ok, err = pcall(function()
            reader_dict:downloadDictionaryPrep(raw_entry)
        end)
        if not ok then
            return false, tostring(err)
        end
        return true, nil
    end
    if type(reader_dict.downloadDictionary) == "function" then
        local ok, err = pcall(function()
            reader_dict:downloadDictionary(raw_entry)
        end)
        if not ok then
            return false, tostring(err)
        end
        return true, nil
    end
    return false, "downloader_unavailable"
end

return DictMgr
