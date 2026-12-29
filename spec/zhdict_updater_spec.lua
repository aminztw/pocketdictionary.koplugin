-- Standalone unit tests for zhdict_updater.lua (safe atomic plugin OTA).
local Updater = dofile("zhdict_updater.lua")

local failures = 0
local total = 0

local function test(name, fn)
    total = total + 1
    local ok, err = pcall(fn)
    if ok then
        print("  ok - " .. name)
    else
        failures = failures + 1
        io.stderr:write("  FAIL - " .. name .. ": " .. tostring(err) .. "\n")
    end
end

local function assert_eq(actual, expected, msg)
    if actual ~= expected then
        error((msg or "mismatch") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

local function assert_true(cond, msg)
    if not cond then
        error(msg or "expected truthy value", 2)
    end
end

-- Minimal POSIX lfs adapter for standalone LuaJIT testing (no external luafilesystem needed).
local function shellQuote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function makePosixLfs()
    return {
        attributes = function(path, field)
            local p = io.popen("if [ -d " .. shellQuote(path) .. " ]; then echo directory; elif [ -f " .. shellQuote(path) .. " ]; then echo file; fi", "r")
            local mode = p:read("*l")
            p:close()
            if not mode or mode == "" then return nil end
            if field == "mode" then return mode end
            if field == "size" and mode == "file" then
                local fh = io.open(path, "rb")
                if not fh then return 0 end
                local sz = fh:seek("end") or 0
                fh:close()
                return sz
            end
            return mode
        end,
        symlinkattributes = function(path, field)
            local p = io.popen("if [ -L " .. shellQuote(path) .. " ]; then echo link; elif [ -d " .. shellQuote(path) .. " ]; then echo directory; elif [ -f " .. shellQuote(path) .. " ]; then echo file; fi", "r")
            local mode = p:read("*l")
            p:close()
            if not mode or mode == "" then return nil end
            if field == "mode" then return mode end
            return mode
        end,
        mkdir = function(path)
            local rc = os.execute("mkdir -p " .. shellQuote(path))
            return rc == 0 or rc == true
        end,
        rmdir = function(path)
            local rc = os.execute("rmdir " .. shellQuote(path) .. " 2>/dev/null")
            return rc == 0 or rc == true
        end,
        dir = function(path)
            local p = io.popen("ls -1a " .. shellQuote(path) .. " 2>/dev/null", "r")
            local entries = {}
            for line in p:lines() do
                entries[#entries + 1] = line
            end
            p:close()
            local idx = 0
            return function()
                idx = idx + 1
                return entries[idx]
            end
        end,
    }
end

local function sha256Of(path)
    local p = io.popen("(sha256sum " .. shellQuote(path) .. " 2>/dev/null || shasum -a 256 " .. shellQuote(path) .. ") | awk '{print $1}'", "r")
    local h = (p:read("*l") or ""):match("^%s*(.-)%s*$")
    p:close()
    return h
end

local function writeFile(path, content)
    local parent = path:match("^(.*)/[^/]+$")
    if parent then
        os.execute("mkdir -p " .. shellQuote(parent))
    end
    local fh = assert(io.open(path, "wb"))
    fh:write(content)
    fh:close()
end

local function readFile(path)
    local fh = io.open(path, "rb")
    if not fh then return nil end
    local s = fh:read("*a")
    fh:close()
    return s
end

local function fileSizeOf(path)
    local fh = assert(io.open(path, "rb"))
    local sz = fh:seek("end")
    fh:close()
    return sz
end

local function makeFixtureZip(tmp_root, files_map)
    local build_dir = tmp_root .. "/zip_build"
    local plugin_src = build_dir .. "/pocketdictionary.koplugin"
    os.execute("rm -rf " .. shellQuote(build_dir) .. " && mkdir -p " .. shellQuote(plugin_src))
    for rel, content in pairs(files_map) do
        writeFile(plugin_src .. "/" .. rel, content)
    end
    local zip_path = tmp_root .. "/update.zip"
    local rc = os.execute("cd " .. shellQuote(build_dir) .. " && zip -q -r " .. shellQuote(zip_path) .. " pocketdictionary.koplugin")
    assert_true(rc == 0 or rc == true, "zip creation failed")
    return zip_path, sha256Of(zip_path), fileSizeOf(zip_path)
end

local function validPluginFiles(version)
    return {
        ["_meta.lua"] = 'return { fullname = "Pocket Dictionary", version = "' .. version .. '" }\n',
        ["main.lua"] = 'return { version = "' .. version .. '" }\n',
        ["zhdict_ui.lua"] = 'return {}\n',
        ["zhdict_ui_dictmgr.lua"] = 'return function() end\n',
        ["zhdict_ui_settings.lua"] = 'return function() end\n',
        ["zhdict_dictmgr.lua"] = 'return {}\n',
        ["zhdict_dictmgr_native.lua"] = 'return function() end\n',
        ["zhdict_downloader.lua"] = 'return {}\n',
        ["zhdict_progress.lua"] = 'return {}\n',
        ["zhdict_sdcv.lua"] = 'return {}\n',
        ["zhdict_l10n.lua"] = 'return function(s) return s end\n',
        ["zhdict_updater.lua"] = 'return {}\n',
    }
end

local function copyFile(src, dst)
    writeFile(dst, assert(readFile(src)))
end

print("SUITE: zhdict_updater")

test("parses and compares SemVer versions", function()
    assert_eq(Updater.compareVersions("1.2.0", "1.3.0"), -1)
    assert_eq(Updater.compareVersions("v1.2.0", "1.2.0"), 0)
    assert_eq(Updater.compareVersions("2.0.0", "1.9.9"), 1)
    assert_eq(Updater.compareVersions("1.2.10", "1.2.2"), 1)
    assert_eq(Updater.compareVersions("invalid", "1.2.0"), nil)
    assert_eq(Updater.parseVersion("1.2"), nil)
end)

test("validates manifest schema, URL security, and SHA-256", function()
    local sha = string.rep("a", 64)
    local decoder_ok = function()
        return {
            schema_version = 1,
            id = "pocketdictionary",
            folder = "pocketdictionary.koplugin",
            version = "1.3.0",
            zip_url = "https://github.com/aminztw/pocketdictionary.koplugin/releases/download/v1.3.0/pocketdictionary.koplugin.zip",
            zip_sha256 = sha,
            zip_size_bytes = 2048,
            release_notes_i18n = { zh_TW = "更新說明", en = "Release notes" },
        }
    end
    local m, err = Updater.parseManifest("{}", decoder_ok)
    assert_true(m ~= nil, tostring(err))
    assert_eq(m.version, "1.3.0")
    assert_eq(Updater.localizedNotes(m.release_notes_i18n, "zh_TW"), "更新說明")
    assert_eq(Updater.localizedNotes(m.release_notes_i18n, "ja"), "更新說明")

    local _, e1 = Updater.parseManifest("{}", function()
        local d = decoder_ok(); d.zip_url = "http://example.com/a.zip"; return d
    end)
    assert_eq(e1, "insecure_zip_url")

    local _, e1b = Updater.parseManifest("{}", function()
        local d = decoder_ok(); d.zip_url = "https://evil.example.com/a.zip"; return d
    end)
    assert_eq(e1b, "untrusted_zip_host")

    local _, e2 = Updater.parseManifest("{}", function()
        local d = decoder_ok(); d.zip_sha256 = "short"; return d
    end)
    assert_eq(e2, "invalid_zip_sha256")

    local _, e3 = Updater.parseManifest("{}", function()
        local d = decoder_ok(); d.id = "wrong"; return d
    end)
    assert_eq(e3, "invalid_plugin_id")
end)

test("installs update atomically and preserves dicts/", function()
    local tmp = os.tmpname(); os.remove(tmp)
    os.execute("mkdir -p " .. shellQuote(tmp .. "/plugins/pocketdictionary.koplugin/dicts/moedict"))
    local live = tmp .. "/plugins/pocketdictionary.koplugin"
    for rel, body in pairs(validPluginFiles("1.2.0")) do
        writeFile(live .. "/" .. rel, body)
    end
    writeFile(live .. "/dicts/moedict/moedict.ifo", "bookname=教育部重編國語辭典修訂本\n")

    local zip_path, sha, sz = makeFixtureZip(tmp, validPluginFiles("1.3.0"))
    local lfs = makePosixLfs()
    local upd = Updater:new{
        plugin_dir = live,
        lfs = lfs,
        sha256_file = sha256Of,
        http_request = function(_, opts)
            copyFile(zip_path, opts.dest_path)
            return true, opts.dest_path
        end,
    }
    local manifest = {
        schema_version = 1,
        id = "pocketdictionary",
        folder = "pocketdictionary.koplugin",
        version = "1.3.0",
        tag = "v1.3.0",
        zip_url = "https://example.invalid/pocketdictionary.koplugin.zip",
        zip_sha256 = sha,
        zip_size_bytes = sz,
    }
    local ok, res = upd:installUpdate(manifest)
    assert_true(ok, tostring(res))
    assert_eq(res.version, "1.3.0")
    assert_eq(upd:getCurrentVersion(), "1.3.0")
    assert_true(readFile(live .. "/_meta.lua"):find('version = "1.3.0"', 1, true) ~= nil)
    assert_true(readFile(live .. "/dicts/moedict/moedict.ifo"):find("教育部重編國語辭典", 1, true) ~= nil)
    os.execute("rm -rf " .. shellQuote(tmp))
end)

test("rejects SHA-256 mismatch without modifying live plugin", function()
    local tmp = os.tmpname(); os.remove(tmp)
    local live = tmp .. "/plugins/pocketdictionary.koplugin"
    for rel, body in pairs(validPluginFiles("1.2.0")) do
        writeFile(live .. "/" .. rel, body)
    end
    local zip_path, _, sz = makeFixtureZip(tmp, validPluginFiles("1.3.0"))
    local upd = Updater:new{
        plugin_dir = live,
        lfs = makePosixLfs(),
        sha256_file = sha256Of,
        http_request = function(_, opts)
            copyFile(zip_path, opts.dest_path)
            return true, opts.dest_path
        end,
    }
    local ok, err = upd:installUpdate({
        schema_version = 1, id = "pocketdictionary", folder = "pocketdictionary.koplugin",
        version = "1.3.0", tag = "v1.3.0",
        zip_url = "https://example.invalid/p.zip",
        zip_sha256 = string.rep("0", 64),
        zip_size_bytes = sz,
    })
    assert_eq(ok, false)
    assert_eq(err, "checksum_mismatch")
    assert_true(readFile(live .. "/_meta.lua"):find('version = "1.2.0"', 1, true) ~= nil)
    os.execute("rm -rf " .. shellQuote(tmp))
end)

test("rejects corrupted Lua syntax caught by loadfile", function()
    local tmp = os.tmpname(); os.remove(tmp)
    local live = tmp .. "/plugins/pocketdictionary.koplugin"
    for rel, body in pairs(validPluginFiles("1.2.0")) do
        writeFile(live .. "/" .. rel, body)
    end
    local bad = validPluginFiles("1.3.0")
    bad["zhdict_ui.lua"] = "function broken( end\n"
    local zip_path, sha, sz = makeFixtureZip(tmp, bad)
    local upd = Updater:new{
        plugin_dir = live,
        lfs = makePosixLfs(),
        sha256_file = sha256Of,
        http_request = function(_, opts)
            copyFile(zip_path, opts.dest_path)
            return true, opts.dest_path
        end,
    }
    local ok, err = upd:installUpdate({
        schema_version = 1, id = "pocketdictionary", folder = "pocketdictionary.koplugin",
        version = "1.3.0", tag = "v1.3.0",
        zip_url = "https://example.invalid/p.zip",
        zip_sha256 = sha,
        zip_size_bytes = sz,
    })
    assert_eq(ok, false)
    assert_true(tostring(err):find("^lua_syntax_error:") ~= nil, "got: " .. tostring(err))
    assert_true(readFile(live .. "/_meta.lua"):find('version = "1.2.0"', 1, true) ~= nil)
    os.execute("rm -rf " .. shellQuote(tmp))
end)

test("rejects archive missing required files", function()
    local tmp = os.tmpname(); os.remove(tmp)
    local live = tmp .. "/plugins/pocketdictionary.koplugin"
    for rel, body in pairs(validPluginFiles("1.2.0")) do
        writeFile(live .. "/" .. rel, body)
    end
    local incomplete = validPluginFiles("1.3.0")
    incomplete["zhdict_sdcv.lua"] = nil
    local zip_path, sha, sz = makeFixtureZip(tmp, incomplete)
    local upd = Updater:new{
        plugin_dir = live,
        lfs = makePosixLfs(),
        sha256_file = sha256Of,
        http_request = function(_, opts)
            copyFile(zip_path, opts.dest_path)
            return true, opts.dest_path
        end,
    }
    local ok, err = upd:installUpdate({
        schema_version = 1, id = "pocketdictionary", folder = "pocketdictionary.koplugin",
        version = "1.3.0", tag = "v1.3.0",
        zip_url = "https://example.invalid/p.zip",
        zip_sha256 = sha,
        zip_size_bytes = sz,
    })
    assert_eq(ok, false)
    assert_eq(err, "missing_required_file:zhdict_sdcv.lua")
    os.execute("rm -rf " .. shellQuote(tmp))
end)

test("rolls back live plugin and dicts/ if atomic swap fails", function()
    local tmp = os.tmpname(); os.remove(tmp)
    os.execute("mkdir -p " .. shellQuote(tmp .. "/plugins/pocketdictionary.koplugin/dicts/moedict"))
    local live = tmp .. "/plugins/pocketdictionary.koplugin"
    for rel, body in pairs(validPluginFiles("1.2.0")) do
        writeFile(live .. "/" .. rel, body)
    end
    writeFile(live .. "/dicts/moedict/moedict.ifo", "bookname=moedict\n")
    local zip_path, sha, sz = makeFixtureZip(tmp, validPluginFiles("1.3.0"))
    local call_count = 0
    local upd = Updater:new{
        plugin_dir = live,
        lfs = makePosixLfs(),
        sha256_file = sha256Of,
        http_request = function(_, opts)
            copyFile(zip_path, opts.dest_path)
            return true, opts.dest_path
        end,
        rename_fn = function(src, dst)
            call_count = call_count + 1
            -- 1: move dicts to stage, 2: move live to backup, 3: move stage to live (FAIL!)
            if call_count == 3 then
                return nil, "simulated_rename_failure"
            end
            return os.rename(src, dst)
        end,
    }
    local ok, err = upd:installUpdate({
        schema_version = 1, id = "pocketdictionary", folder = "pocketdictionary.koplugin",
        version = "1.3.0", tag = "v1.3.0",
        zip_url = "https://example.invalid/p.zip",
        zip_sha256 = sha,
        zip_size_bytes = sz,
    })
    assert_eq(ok, false)
    assert_true(tostring(err):find("^swap_failed:") ~= nil, "got: " .. tostring(err))
    assert_true(readFile(live .. "/_meta.lua"):find('version = "1.2.0"', 1, true) ~= nil)
    assert_true(readFile(live .. "/dicts/moedict/moedict.ifo"):find("moedict", 1, true) ~= nil)
    os.execute("rm -rf " .. shellQuote(tmp))
end)

test("blocks self-update when plugin directory is read-only", function()
    local tmp = os.tmpname(); os.remove(tmp)
    local live = tmp .. "/plugins/pocketdictionary.koplugin"
    writeFile(live .. "/_meta.lua", 'return { version = "1.2.0" }\n')
    os.execute("chmod 555 " .. shellQuote(live))
    local upd = Updater:new{ plugin_dir = live, lfs = makePosixLfs() }
    local ok, err = upd:canSelfUpdate()
    os.execute("chmod 755 " .. shellQuote(live))
    os.execute("rm -rf " .. shellQuote(tmp))
    assert_eq(ok, false)
    assert_eq(err, "not_writable")
end)

test("rejects archive exceeding max_archive_entries limit", function()
    local tmp = os.tmpname(); os.remove(tmp)
    local live = tmp .. "/plugins/pocketdictionary.koplugin"
    for rel, body in pairs(validPluginFiles("1.2.0")) do
        writeFile(live .. "/" .. rel, body)
    end
    local zip_path, sha, sz = makeFixtureZip(tmp, validPluginFiles("1.3.0"))
    local upd = Updater:new{
        plugin_dir = live,
        lfs = makePosixLfs(),
        sha256_file = sha256Of,
        max_archive_entries = 3,
        http_request = function(_, opts)
            copyFile(zip_path, opts.dest_path)
            return true, opts.dest_path
        end,
    }
    local ok, err = upd:installUpdate({
        schema_version = 1, id = "pocketdictionary", folder = "pocketdictionary.koplugin",
        version = "1.3.0", tag = "v1.3.0",
        zip_url = "https://example.invalid/p.zip",
        zip_sha256 = sha,
        zip_size_bytes = sz,
    })
    assert_eq(ok, false)
    assert_eq(err, "archive_too_many_entries")
    os.execute("rm -rf " .. shellQuote(tmp))
end)

if failures > 0 then
    error(string.format("%d/%d tests failed", failures, total))
end
print(string.format("ALL %d UPDATER TESTS PASSED", total))
