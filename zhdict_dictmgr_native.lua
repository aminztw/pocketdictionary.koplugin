-- Native e-reader dictionary integration (Android BOOX/HyRead & Kobo Nickel) attached to DictMgr.
return function(DictMgr, ctx)
    local STARDICT_EXTS = ctx.STARDICT_EXTS
    local COPY_CHUNK_SIZE = ctx.COPY_CHUNK_SIZE
    local normalizePath = ctx.normalizePath
    local isInsideDir = ctx.isInsideDir
    local isSymlink = ctx.isSymlink
    local hasSymlinkComponent = ctx.hasSymlinkComponent
    local fileExists = ctx.fileExists
    local fileSize = ctx.fileSize
    local isDirectory = ctx.isDirectory
    local mkdirRecursive = ctx.mkdirRecursive
    local copyFileAtomic = ctx.copyFileAtomic
    local isDirEmpty = ctx.isDirEmpty
    local shellQuote = ctx.shellQuote
    local removeTreeInside = ctx.removeTreeInside

-- =========================================================================
-- Native e-reader dictionary integration:
--   - Android (BOOX NeoReader / HyRead Gaze): StarDict export & removal
--   - Kobo (Nickel): Plan A single primary Traditional Chinese dicthtml slot
-- =========================================================================

local function resolveDevice(explicit)
    if explicit ~= nil then
        return explicit
    end
    local ok, Device = pcall(require, "device")
    if ok and type(Device) == "table" then
        return Device
    end
    return nil
end

function DictMgr:getNativePlatform()
    local dev = resolveDevice(self.device)
    if not dev then
        return nil
    end
    if type(dev.isKobo) == "function" then
        local ok, yes = pcall(dev.isKobo, dev)
        if ok and yes then
            return "kobo"
        end
    end
    if type(dev.isAndroid) == "function" then
        local ok, yes = pcall(dev.isAndroid, dev)
        if ok and yes then
            return "android"
        end
    end
    return nil
end

local function readSystemProp(prop)
    if type(prop) ~= "string" or not prop:match("^[%w%.%-_]+$") then
        return ""
    end
    local pipe = io.popen("getprop " .. prop .. " 2>/dev/null", "r")
    if not pipe then
        return ""
    end
    local out = pipe:read("*l") or ""
    pipe:close()
    return (out:gsub("^%s+", ""):gsub("%s+$", ""))
end

function DictMgr:detectAndroidBrand()
    if type(self.android_brand_override) == "string" and self.android_brand_override ~= "" then
        return self.android_brand_override:lower()
    end
    if self._android_brand_cache then
        return self._android_brand_cache
    end

    local probe_parts = {}
    local dev = resolveDevice(self.device)
    if type(dev) == "table" then
        if type(dev.model) == "string" then
            probe_parts[#probe_parts + 1] = dev.model
        end
        if type(dev.manufacturer) == "string" then
            probe_parts[#probe_parts + 1] = dev.manufacturer
        end
    end
    if self:getNativePlatform() == "android" then
        probe_parts[#probe_parts + 1] = readSystemProp("ro.product.manufacturer")
        probe_parts[#probe_parts + 1] = readSystemProp("ro.product.brand")
        probe_parts[#probe_parts + 1] = readSystemProp("ro.product.model")
    end

    local combined = table.concat(probe_parts, " "):lower()
    local brand = nil
    if combined:find("onyx", 1, true) or combined:find("boox", 1, true) then
        brand = "boox"
    elseif combined:find("hyread", 1, true) or combined:find("gaze", 1, true)
        or combined:find("lingwang", 1, true) then
        brand = "hyread"
    end

    if not brand and self.lfs then
        local has_hyread = isDirectory(self.hyread_dict_dir, self.lfs)
        local has_boox = isDirectory(self.boox_dict_dir, self.lfs)
        if has_hyread and not has_boox then
            brand = "hyread"
        else
            brand = "boox"
        end
    end

    self._android_brand_cache = brand or "boox"
    return self._android_brand_cache
end

function DictMgr:resolveAndroidNativeTarget(opts)
    opts = opts or {}
    local preset = opts.preset or "auto"
    local detected = self:detectAndroidBrand()
    local resolved_preset = preset
    local target_dir

    if preset == "boox" then
        target_dir = self.boox_dict_dir
    elseif preset == "hyread" then
        target_dir = self.hyread_dict_dir
    elseif preset == "custom" then
        target_dir = normalizePath(opts.custom_dir)
        if not target_dir or target_dir == "/" then
            resolved_preset = detected
            target_dir = (detected == "hyread") and self.hyread_dict_dir or self.boox_dict_dir
        end
    else
        resolved_preset = detected
        target_dir = (detected == "hyread") and self.hyread_dict_dir or self.boox_dict_dir
    end

    return {
        preset = resolved_preset,
        configured_preset = preset,
        brand = detected,
        dir = target_dir,
        unpack_dz = opts.unpack_dz == true,
    }
end

local function isSafePathSegment(name)
    if type(name) ~= "string" or name == "" then
        return false
    end
    if name == "." or name == ".." or name:sub(1, 1) == "." then
        return false
    end
    if name:find("[/\\:%z]") or name:find("..", 1, true) then
        return false
    end
    return true
end

function DictMgr:nativeExportFolderName(entry)
    if type(entry) ~= "table" then
        return nil
    end
    local from_dir = type(entry.dir) == "string" and entry.dir:match("([^/]+)$") or nil
    if from_dir and isSafePathSegment(from_dir)
        and from_dir ~= "dict" and from_dir ~= "dicts" then
        return from_dir
    end
    local stem = type(entry.stem) == "string" and entry.stem or nil
    if stem and isSafePathSegment(stem) then
        return stem
    end
    return nil
end

function DictMgr:nativeExportDirForEntry(entry, target_root)
    local root = normalizePath(target_root)
    if not root or root == "/" or root:sub(1, 1) ~= "/" then
        return nil
    end
    local folder = self:nativeExportFolderName(entry)
    if not folder then
        return nil
    end
    local dst_dir = normalizePath(root .. "/" .. folder)
    if not dst_dir or not isInsideDir(dst_dir, root) or dst_dir == root then
        return nil
    end
    return dst_dir
end

function DictMgr:hasNativeAndroidExport(entry, target_root)
    if type(entry) ~= "table" or type(entry.stem) ~= "string" or not isSafePathSegment(entry.stem) then
        return false
    end
    local dst_dir = self:nativeExportDirForEntry(entry, target_root)
    if not dst_dir or not self.lfs then
        return false
    end
    if hasSymlinkComponent(dst_dir, self.lfs) then
        return false
    end
    local ifo = dst_dir .. "/" .. entry.stem .. ".ifo"
    return fileExists(ifo) and not isSymlink(ifo, self.lfs)
end

local function decompressGzipFileAtomic(src_path, dst_path, lfs_mod, custom_fn)
    local tmp_path = dst_path .. ".tmp"
    if hasSymlinkComponent(src_path, lfs_mod)
        or hasSymlinkComponent(dst_path, lfs_mod)
        or isSymlink(tmp_path, lfs_mod) then
        return false, "symlink_path", 0
    end
    if type(custom_fn) == "function" then
        return custom_fn(src_path, dst_path)
    end

    -- Try LuaJIT FFI libz first (works on Android KOReader without shell utilities)
    local ok_ffi, ffi = pcall(require, "ffi")
    if ok_ffi and ffi then
        pcall(ffi.cdef, [[
            void *zhdict_gzopen(const char *path, const char *mode) __asm__("gzopen");
            int zhdict_gzread(void *file, void *buf, unsigned len) __asm__("gzread");
            int zhdict_gzclose(void *file) __asm__("gzclose");
        ]])
        local ok_z, libz = pcall(ffi.load, "z")
        if ok_z and libz then
            local ok_open, gz = pcall(function() return libz.zhdict_gzopen(src_path, "rb") end)
            if ok_open and gz ~= nil then
                local out_fh, open_err = io.open(tmp_path, "wb")
                if not out_fh then
                    pcall(libz.zhdict_gzclose, gz)
                    return false, tostring(open_err or "open_failed"), 0
                end
                local buf = ffi.new("uint8_t[?]", COPY_CHUNK_SIZE)
                local total = 0
                local read_err = nil
                while true do
                    local n = tonumber(libz.zhdict_gzread(gz, buf, COPY_CHUNK_SIZE)) or -1
                    if n < 0 then
                        read_err = "gzip_read_failed"
                        break
                    elseif n == 0 then
                        break
                    end
                    local ok_w, w_err = out_fh:write(ffi.string(buf, n))
                    if not ok_w then
                        read_err = tostring(w_err or "write_failed")
                        break
                    end
                    total = total + n
                end
                local rc_close = tonumber(libz.zhdict_gzclose(gz)) or 0
                local ok_f, f_err = out_fh:flush()
                local ok_c, c_err = out_fh:close()
                if read_err or rc_close ~= 0 or ok_f == false or ok_c == false then
                    os.remove(tmp_path)
                    return false, read_err or tostring(f_err or c_err or "gzip_close_failed"), total
                end
                os.remove(dst_path)
                local ok_r, r_err = os.rename(tmp_path, dst_path)
                if not ok_r then
                    os.remove(tmp_path)
                    return false, tostring(r_err or "rename_failed"), total
                end
                return true, nil, total
            end
        end
    end

    -- Fallback to POSIX gzip -dc
    local pipe = io.popen("gzip -dc " .. shellQuote(src_path) .. " 2>/dev/null", "r")
    if not pipe then
        return false, "gzip_unavailable", 0
    end
    local out_fh, open_err = io.open(tmp_path, "wb")
    if not out_fh then
        pipe:close()
        return false, tostring(open_err or "open_failed"), 0
    end
    local total = 0
    while true do
        local chunk = pipe:read(COPY_CHUNK_SIZE)
        if not chunk then
            break
        end
        local ok_w, w_err = out_fh:write(chunk)
        if not ok_w then
            pipe:close()
            out_fh:close()
            os.remove(tmp_path)
            return false, tostring(w_err or "write_failed"), total
        end
        total = total + #chunk
    end
    local ok_pipe = pipe:close()
    local ok_f, f_err = out_fh:flush()
    local ok_c, c_err = out_fh:close()
    if (ok_pipe ~= true and ok_pipe ~= 0) or ok_f == false or ok_c == false or total == 0 then
        os.remove(tmp_path)
        return false, tostring(f_err or c_err or "gzip_decompress_failed"), total
    end
    os.remove(dst_path)
    local ok_r, r_err = os.rename(tmp_path, dst_path)
    if not ok_r then
        os.remove(tmp_path)
        return false, tostring(r_err or "rename_failed"), total
    end
    return true, nil, total
end

function DictMgr:exportToNativeAndroid(entry, target_root, opts)
    opts = opts or {}
    if type(entry) ~= "table" or type(entry.files) ~= "table" or #entry.files == 0
        or type(entry.stem) ~= "string" or not isSafePathSegment(entry.stem) then
        return false, "invalid_entry", 0
    end
    if not self.lfs then
        return false, "missing_lfs", 0
    end
    local root = normalizePath(target_root)
    local dst_dir = self:nativeExportDirForEntry(entry, root)
    if not root or not dst_dir then
        return false, "invalid_native_dir", 0
    end
    if (self.bundled_dir and isInsideDir(dst_dir, self.bundled_dir))
        or (self.koreader_dict_dir and isInsideDir(dst_dir, self.koreader_dict_dir)) then
        return false, "unsafe_path", 0
    end
    if hasSymlinkComponent(entry.dir, self.lfs)
        or hasSymlinkComponent(root, self.lfs)
        or hasSymlinkComponent(dst_dir, self.lfs) then
        return false, "symlink_path", 0
    end

    local ok_mk, mk_err = mkdirRecursive(dst_dir, self.lfs)
    if not ok_mk then
        return false, mk_err or "mkdir_failed", 0
    end

    local allowed_files = {}
    for i = 1, #STARDICT_EXTS do
        allowed_files[entry.stem .. STARDICT_EXTS[i]] = true
    end

    local unpack_dz = opts.unpack_dz == true
    local copied = 0
    local total_bytes = 0
    for i = 1, #entry.files do
        local src_path = entry.files[i]
        local filename = type(src_path) == "string" and src_path:match("([^/]+)$") or nil
        if filename and isSafePathSegment(filename) and allowed_files[filename] then
            if unpack_dz and filename == (entry.stem .. ".dict.dz") then
                local plain_dst = dst_dir .. "/" .. entry.stem .. ".dict"
                local ok_u, u_err, sz = decompressGzipFileAtomic(
                    src_path, plain_dst, self.lfs, self.unpack_dz_fn
                )
                if not ok_u then
                    return false, u_err or "unpack_failed", total_bytes
                end
                local stale_dz = dst_dir .. "/" .. filename
                if fileExists(stale_dz) and not isSymlink(stale_dz, self.lfs) then
                    pcall(os.remove, stale_dz)
                end
                copied = copied + 1
                total_bytes = total_bytes + (sz or 0)
            else
                local dst_path = dst_dir .. "/" .. filename
                local ok_c, c_err, sz = copyFileAtomic(src_path, dst_path, self.lfs)
                if not ok_c then
                    return false, c_err or "copy_failed", total_bytes
                end
                if not unpack_dz and filename == (entry.stem .. ".dict.dz") then
                    local stale_plain = dst_dir .. "/" .. entry.stem .. ".dict"
                    if fileExists(stale_plain) and not isSymlink(stale_plain, self.lfs) then
                        pcall(os.remove, stale_plain)
                    end
                end
                copied = copied + 1
                total_bytes = total_bytes + (sz or 0)
            end
        end
    end

    -- Preserve MOE CC BY-ND usage instructions alongside exported dictionary when present
    if type(entry.dir) == "string" then
        local usage_src = entry.dir .. "/" .. DictMgr.USAGE_INSTRUCTIONS_FILE
        if fileExists(usage_src) and not hasSymlinkComponent(usage_src, self.lfs) then
            local usage_dst = dst_dir .. "/" .. DictMgr.USAGE_INSTRUCTIONS_FILE
            local ok_u, _, sz = copyFileAtomic(usage_src, usage_dst, self.lfs)
            if ok_u then
                total_bytes = total_bytes + (sz or 0)
            end
        end
    end

    if copied == 0 then
        return false, "no_files_copied", 0
    end
    return true, copied, total_bytes, dst_dir
end

function DictMgr:removeNativeAndroidExport(entry, target_root)
    if type(entry) ~= "table" or type(entry.stem) ~= "string" or not isSafePathSegment(entry.stem) then
        return false, "invalid_entry"
    end
    local root = normalizePath(target_root)
    local dst_dir = self:nativeExportDirForEntry(entry, root)
    if not root or not dst_dir then
        return false, "invalid_native_dir"
    end
    if (self.bundled_dir and isInsideDir(dst_dir, self.bundled_dir))
        or (self.koreader_dict_dir and isInsideDir(dst_dir, self.koreader_dict_dir)) then
        return false, "unsafe_path"
    end
    if not self.lfs or not isDirectory(dst_dir, self.lfs) then
        return true, 0
    end
    if hasSymlinkComponent(root, self.lfs) or hasSymlinkComponent(dst_dir, self.lfs) then
        return false, "symlink_path"
    end

    local removed = 0
    local allowed = {}
    for i = 1, #STARDICT_EXTS do
        allowed[entry.stem .. STARDICT_EXTS[i]] = true
    end
    allowed[DictMgr.USAGE_INSTRUCTIONS_FILE] = true

    local ok_iter, iter, state = pcall(self.lfs.dir, dst_dir)
    if ok_iter and iter then
        local targets = {}
        for name in iter, state do
            if name ~= "." and name ~= ".." and allowed[name] then
                targets[#targets + 1] = dst_dir .. "/" .. name
            end
        end
        for i = 1, #targets do
            local p = targets[i]
            if not hasSymlinkComponent(p, self.lfs) then
                local ok_m, mode = pcall(self.lfs.attributes, p, "mode")
                if ok_m and mode == "file" then
                    local ok_rm, rm_err = os.remove(p)
                    if not ok_rm then
                        return false, tostring(rm_err or ("remove failed: " .. p))
                    end
                    removed = removed + 1
                end
            end
        end
    end

    if isDirEmpty(dst_dir, self.lfs) and self.lfs.rmdir then
        pcall(self.lfs.rmdir, dst_dir)
    end
    return true, removed
end

-- Kobo native single-slot management (Plan A: .kobo/custom-dict/dicthtml-zh-TW.zip or dicthtml-zh.zip)

function DictMgr:getKoboCustomDictDir()
    return self.kobo_custom_dict_dir
end

local KOBO_ZHUYIN_FONT = "NotoSansCJKtc-Regular.otf"
local KOBO_ZHUYIN_SHA256 = "dce08bd4fd91aa8aa76ed8fea4b694c2dfb8550f67871e326843212ddbeb88b4"

function DictMgr:ensureKoboZhuyinFont()
    local dir = self.kobo_font_dir
    local dest = dir .. "/" .. KOBO_ZHUYIN_FONT
    if not self.lfs or type(self.lfs.symlinkattributes) ~= "function"
        or hasSymlinkComponent(dest, self.lfs) then
        return "failed"
    end
    local mode = self.lfs.symlinkattributes(dest, "mode")
    if mode then
        return mode == "file" and self:sha256File(dest) == KOBO_ZHUYIN_SHA256 and "present" or "failed"
    end

    local font_dir = self.builtin_font_dir
    if not font_dir then
        local ok, fonts = pcall(require, "fontlist")
        font_dir = ok and fonts.fontdir
    end
    if type(font_dir) ~= "string" then
        return "missing"
    end
    local source = font_dir .. "/noto/" .. KOBO_ZHUYIN_FONT
    if not fileExists(source) then
        return "missing"
    end
    local size = fileSize(source, self.lfs)
    if not size or size <= 0 or self:sha256File(source) ~= KOBO_ZHUYIN_SHA256
        or not mkdirRecursive(dir, self.lfs) then
        return "failed"
    end
    return copyFileAtomic(source, dest, self.lfs, size) and "copied" or "failed"
end

function DictMgr:koboSlotPath(slot_filename)
    local fn = slot_filename or DictMgr.KOBO_DEFAULT_FILENAME
    if not DictMgr.isValidKoboSlotFilename(fn) then
        return nil
    end
    local dir = self:getKoboCustomDictDir()
    if not dir then
        return nil
    end
    return dir .. "/" .. fn
end

function DictMgr:getKoboNativeStatus(saved_meta, preferred_filename)
    local dir = self:getKoboCustomDictDir()
    local pref = DictMgr.isValidKoboSlotFilename(preferred_filename)
        and preferred_filename or DictMgr.KOBO_DEFAULT_FILENAME

    local order = { pref }
    for i = 1, #DictMgr.KOBO_SLOT_FILENAMES do
        if DictMgr.KOBO_SLOT_FILENAMES[i] ~= pref then
            order[#order + 1] = DictMgr.KOBO_SLOT_FILENAMES[i]
        end
    end

    if dir and self.lfs and not hasSymlinkComponent(dir, self.lfs) then
        for i = 1, #order do
            local fn = order[i]
            local p = dir .. "/" .. fn
            if fileExists(p) and not isSymlink(p, self.lfs) then
                local sz = fileSize(p, self.lfs)
                local matched_meta = nil
                if type(saved_meta) == "table" and saved_meta.filename == fn then
                    matched_meta = saved_meta
                end
                return {
                    installed = true,
                    filename = fn,
                    path = p,
                    size_bytes = sz,
                    meta = matched_meta,
                    external_untracked = (matched_meta == nil),
                }
            end
        end
    end

    return {
        installed = false,
        filename = pref,
        path = dir and (dir .. "/" .. pref) or nil,
        size_bytes = 0,
        meta = nil,
        external_untracked = false,
    }
end

function DictMgr:cleanupKoboNativeSession(session)
    if type(session) ~= "table" or not self.lfs then
        return
    end
    local custom_dir = self:getKoboCustomDictDir()
    if not custom_dir then
        return
    end
    if type(session.tmp_zip_path) == "string" and isInsideDir(session.tmp_zip_path, custom_dir)
        and not hasSymlinkComponent(session.tmp_zip_path, self.lfs) then
        pcall(os.remove, session.tmp_zip_path)
    end
    if type(session.backup_path) == "string" and isInsideDir(session.backup_path, custom_dir)
        and not hasSymlinkComponent(session.backup_path, self.lfs) then
        pcall(os.remove, session.backup_path)
    end
    if type(session.pid_file) == "string" and isInsideDir(session.pid_file, custom_dir)
        and not hasSymlinkComponent(session.pid_file, self.lfs) then
        pcall(os.remove, session.pid_file)
    end
    if type(session.status_file) == "string" and isInsideDir(session.status_file, custom_dir)
        and not hasSymlinkComponent(session.status_file, self.lfs) then
        pcall(os.remove, session.status_file)
    end
    if type(session.tmp_dir) == "string" and isInsideDir(session.tmp_dir, custom_dir) then
        removeTreeInside(session.tmp_dir, custom_dir, self.lfs)
    end
end

function DictMgr:prepareKoboNativeDownload(item, slot_filename)
    if type(item) ~= "table" or type(item.kobo) ~= "table"
        or type(item.kobo.url) ~= "string" or item.kobo.url:sub(1, 8) ~= "https://" then
        return false, "kobo_package_unavailable"
    end
    local fn = slot_filename or item.kobo.default_filename or DictMgr.KOBO_DEFAULT_FILENAME
    if not DictMgr.isValidKoboSlotFilename(fn) then
        return false, "invalid_kobo_filename"
    end
    local custom_dir = self:getKoboCustomDictDir()
    if not custom_dir or not self.lfs then
        return false, "missing_kobo_dict_dir"
    end
    if hasSymlinkComponent(custom_dir, self.lfs) then
        return false, "symlink_path"
    end
    local ok_mk, mk_err = mkdirRecursive(custom_dir, self.lfs)
    if not ok_mk then
        return false, mk_err or "mkdir_failed"
    end

    local target_path = custom_dir .. "/" .. fn
    if isSymlink(target_path, self.lfs) then
        return false, "symlink_path"
    end

    local stamp = tostring(os.time())
    local tmp_dir = custom_dir .. "/.zhdict_kobo_tmp"
    local ok_tmp, tmp_err = mkdirRecursive(tmp_dir, self.lfs)
    if not ok_tmp then
        return false, tmp_err or "mkdir_failed"
    end

    return true, {
        id = item.id,
        dataset = item.dataset,
        bookname = item.bookname,
        version = item.version,
        slot_filename = fn,
        url = item.kobo.url,
        zip_size_bytes = tonumber(item.kobo.zip_size_bytes) or 0,
        zip_sha256 = type(item.kobo.zip_sha256) == "string" and item.kobo.zip_sha256 or nil,
        zhuyin_font = item.kobo.zhuyin_font == true,
        tmp_dir = tmp_dir,
        tmp_zip_path = tmp_dir .. "/" .. (item.id or "kobo") .. "_" .. stamp .. ".zip.part",
        pid_file = tmp_dir .. "/" .. (item.id or "kobo") .. "_" .. stamp .. ".pid",
        status_file = tmp_dir .. "/" .. (item.id or "kobo") .. "_" .. stamp .. ".status",
        backup_path = tmp_dir .. "/bak_" .. fn .. "_" .. stamp,
        target_path = target_path,
    }
end

function DictMgr:downloadKoboNativeArchive(session, opts)
    opts = opts or {}
    if type(session) ~= "table" or type(session.tmp_zip_path) ~= "string"
        or type(session.url) ~= "string" then
        return false, "invalid_session"
    end
    local on_progress = type(opts.on_progress) == "function" and opts.on_progress or nil
    if on_progress then
        local cont = on_progress("downloading", 0, session.zip_size_bytes or 0)
        if cont == false then
            self:cleanupKoboNativeSession(session)
            return false, "cancelled"
        end
    end
    local req_fn = self.http_request or DictMgr.httpRequest
    local ok_dl, dl_res = req_fn(session.url, {
        dest_path = session.tmp_zip_path,
        expected_size = session.zip_size_bytes or 0,
        allow_http = opts.allow_http,
        pid_file = opts.pid_file or session.pid_file,
        on_progress = on_progress and function(downloaded, total)
            return on_progress("downloading", downloaded, total)
        end or nil,
    })
    if not ok_dl then
        self:cleanupKoboNativeSession(session)
        return false, tostring(dl_res or "download_failed")
    end
    return true, dl_res
end

local function isValidZipMagic(path)
    local fh = io.open(path, "rb")
    if not fh then
        return false
    end
    local magic = fh:read(4)
    fh:close()
    return magic == "PK\003\004" or magic == "PK\005\006"
end

function DictMgr:verifyKoboNativeArchive(session)
    if type(session) ~= "table" or type(session.tmp_zip_path) ~= "string" then
        return false, "invalid_session"
    end
    if not fileExists(session.tmp_zip_path) or not isValidZipMagic(session.tmp_zip_path) then
        self:cleanupKoboNativeSession(session)
        return false, "invalid_kobo_archive"
    end
    if type(session.zip_size_bytes) == "number" and session.zip_size_bytes > 0 then
        local actual_size = fileSize(session.tmp_zip_path, self.lfs)
        if actual_size ~= session.zip_size_bytes then
            self:cleanupKoboNativeSession(session)
            return false, "size_mismatch"
        end
    end
    if type(session.zip_sha256) == "string" and #session.zip_sha256 == 64 then
        local actual_sha, sha_err = self:sha256File(session.tmp_zip_path)
        if not actual_sha then
            self:cleanupKoboNativeSession(session)
            return false, sha_err or "sha256_failed"
        end
        if actual_sha:lower() ~= session.zip_sha256:lower() then
            self:cleanupKoboNativeSession(session)
            return false, "checksum_mismatch"
        end
    end
    return true, nil
end

function DictMgr:installKoboNativeArchive(session, previous_meta)
    if type(session) ~= "table" or type(session.tmp_zip_path) ~= "string"
        or type(session.target_path) ~= "string" then
        return false, "invalid_session"
    end
    local custom_dir = self:getKoboCustomDictDir()
    if not custom_dir or not isInsideDir(session.target_path, custom_dir)
        or hasSymlinkComponent(session.target_path, self.lfs) then
        self:cleanupKoboNativeSession(session)
        return false, "unsafe_path"
    end

    local backed_up = false
    if fileExists(session.target_path) then
        local ok_bak, bak_err = os.rename(session.target_path, session.backup_path)
        if not ok_bak then
            self:cleanupKoboNativeSession(session)
            return false, tostring(bak_err or "backup_failed")
        end
        backed_up = true
    end

    local ok_swap, swap_err = os.rename(session.tmp_zip_path, session.target_path)
    if not ok_swap then
        if backed_up then
            os.rename(session.backup_path, session.target_path)
        end
        self:cleanupKoboNativeSession(session)
        return false, tostring(swap_err or "install_swap_failed")
    end

    -- If switching slot filename (e.g. zh-TW <-> zh) for a previously plugin-installed slot,
    -- remove the previous plugin-managed file so Kobo doesn't see duplicate MOE dictionaries.
    if type(previous_meta) == "table"
        and DictMgr.isValidKoboSlotFilename(previous_meta.filename)
        and previous_meta.filename ~= session.slot_filename then
        local old_path = custom_dir .. "/" .. previous_meta.filename
        if fileExists(old_path) and not isSymlink(old_path, self.lfs) then
            pcall(os.remove, old_path)
        end
    end

    self:cleanupKoboNativeSession(session)
    local final_size = fileSize(session.target_path, self.lfs)
    local font_status
    if session.zhuyin_font then
        local ok, status = pcall(self.ensureKoboZhuyinFont, self)
        font_status = ok and status or "failed"
    end
    return true, {
        id = session.id,
        dataset = session.dataset,
        bookname = session.bookname,
        version = session.version,
        filename = session.slot_filename,
        path = session.target_path,
        size_bytes = final_size,
        sha256 = session.zip_sha256,
        zhuyin_font_status = font_status,
    }
end

function DictMgr:installKoboNativeDict(item, slot_filename, opts)
    opts = opts or {}
    local on_progress = type(opts.on_progress) == "function" and opts.on_progress or nil
    local ok_prep, session = self:prepareKoboNativeDownload(item, slot_filename)
    if not ok_prep then
        return false, session
    end

    local ok_dl, dl_err = self:downloadKoboNativeArchive(session, opts)
    if not ok_dl then
        return false, dl_err
    end

    if on_progress then
        on_progress("verifying", session.zip_size_bytes or 0, session.zip_size_bytes or 0)
    end
    local ok_ver, ver_err = self:verifyKoboNativeArchive(session)
    if not ok_ver then
        return false, ver_err
    end

    if on_progress then
        on_progress("installing", 0, 0)
    end
    return self:installKoboNativeArchive(session, opts.previous_meta)
end

function DictMgr:removeKoboNativeDict(slot_filename)
    local fn = slot_filename or DictMgr.KOBO_DEFAULT_FILENAME
    if not DictMgr.isValidKoboSlotFilename(fn) then
        return false, "invalid_kobo_filename"
    end
    local custom_dir = self:getKoboCustomDictDir()
    if not custom_dir or not self.lfs then
        return false, "missing_kobo_dict_dir"
    end
    if hasSymlinkComponent(custom_dir, self.lfs) then
        return false, "symlink_path"
    end
    local target = custom_dir .. "/" .. fn
    if not fileExists(target) then
        return true, 0
    end
    if isSymlink(target, self.lfs) then
        return false, "symlink_path"
    end
    local ok_rm, rm_err = os.remove(target)
    if not ok_rm then
        return false, tostring(rm_err or "remove_failed")
    end
    return true, 1
end

end
