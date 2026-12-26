-- Standalone unit tests for zhdict_downloader.lua and zhdict_progress.lua.
local Downloader = dofile("zhdict_downloader.lua")
local Progress = dofile("zhdict_progress.lua")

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

local function assert_false(cond, msg)
    if cond ~= false then
        error(msg or ("expected false, got " .. tostring(cond)), 2)
    end
end

print("SUITE: zhdict_downloader & zhdict_progress")

test("handles LuaJIT and Lua 5.2+ exit codes and shell quoting", function()
    assert_eq(Downloader.getExecExitCode(0, nil, nil), 0)
    assert_eq(Downloader.getExecExitCode(256, nil, nil), 1)
    assert_eq(Downloader.getExecExitCode(true, "exit", 0), 0)
    assert_eq(Downloader.getExecExitCode(nil, "exit", 63), 63)
    assert_true(Downloader.execSucceeded(true, "exit", 0))
    assert_false(Downloader.execSucceeded(nil, "exit", 1))
    assert_eq(Downloader.shellQuote("a'b c"), "'a'\\''b c'")
end)

test("classifies retryable HTTP codes and computes max byte caps", function()
    assert_false(Downloader.isRetryableHttpCode(404))
    assert_false(Downloader.isRetryableHttpCode(403))
    assert_false(Downloader.isRetryableHttpCode(400))
    assert_true(Downloader.isRetryableHttpCode(408))
    assert_true(Downloader.isRetryableHttpCode(429))
    assert_true(Downloader.isRetryableHttpCode(500))
    assert_true(Downloader.isRetryableHttpCode(503))
    assert_true(Downloader.isRetryableHttpCode(0))

    assert_eq(Downloader.computeMaxBytes({ max_bytes = 1234 }, true), 1234)
    assert_eq(Downloader.computeMaxBytes({}, false), Downloader.DEFAULT_MAX_TEXT_BYTES)
    assert_eq(Downloader.computeMaxBytes({}, true), Downloader.DEFAULT_MAX_DOWNLOAD_BYTES)
    assert_true(Downloader.computeMaxBytes({ expected_size = 40 * 1024 * 1024 }, true) >= 60 * 1024 * 1024)
end)

test("resolves redirect URLs including fragments, protocol-relative, and relative paths", function()
    assert_eq(
        Downloader.resolveRedirectUrl("https://example.com/a/b.zip?x=1#frag", "https://cdn.example.com/c.zip"),
        "https://cdn.example.com/c.zip"
    )
    assert_eq(
        Downloader.resolveRedirectUrl("https://example.com/a/b.zip", "//cdn.example.com/c.zip"),
        "https://cdn.example.com/c.zip"
    )
    assert_eq(
        Downloader.resolveRedirectUrl("https://example.com/a/b.zip", "/root/c.zip"),
        "https://example.com/root/c.zip"
    )
    assert_eq(
        Downloader.resolveRedirectUrl("https://example.com/a/b.zip?dir=foo/bar#baz", "c.zip"),
        "https://example.com/a/c.zip"
    )
    assert_eq(Downloader.resolveRedirectUrl("https://example.com/a/b.zip", ""), nil)
end)

test("parses POSIX df -Pk and wrapped BusyBox df -k output", function()
    local posix_df = table.concat({
        "Filesystem 1024-blocks Used Available Capacity Mounted on",
        "/dev/disk3s5 482746452 133194592 321706960 30% /System/Volumes/Data",
    }, "\n")
    assert_eq(Downloader.parseDfOutput(posix_df), 321706960 * 1024)

    local busybox_df = table.concat({
        "Filesystem 1K-blocks Used Available Use% Mounted on",
        "/dev/mmcblk0p1",
        "  28000000 1000000 27000000 4% /mnt/us",
    }, "\n")
    assert_eq(Downloader.parseDfOutput(busybox_df), 27000000 * 1024)

    assert_eq(Downloader.parseDfOutput("invalid"), nil)
    assert_eq(Downloader.parseDfOutput(""), nil)

    local stub_lfs = {
        attributes = function(p, field)
            if field == "mode" and (p == "." or p == "/tmp") then
                return "directory"
            end
            return nil
        end,
    }
    local free_existing = Downloader.getFreeSpaceBytes(".", stub_lfs)
    assert_true(type(free_existing) == "number" and free_existing > 0, "expected positive free bytes on cwd")
    local free_nested = Downloader.getFreeSpaceBytes("/tmp/does_not_exist_zhdict_sub/a/b", stub_lfs)
    assert_true(type(free_nested) == "number" and free_nested > 0, "expected ancestor fallback for non-existent path")
end)

test("writes/reads status file and kills orphaned child process via pid file", function()
    local tmp_base = os.tmpname()
    os.remove(tmp_base)
    local status_file = tmp_base .. ".status"
    local pid_file = tmp_base .. ".pid"

    Downloader.writeStatusFile(status_file, "verifying")
    assert_eq(Downloader.readStatusFile(status_file), "verifying")
    os.remove(status_file)
    assert_eq(Downloader.readStatusFile(status_file), nil)

    -- Spawn a real background sleep child, record its PID, and kill it cleanly.
    local rc = os.execute("sh -c 'echo $$ > " .. Downloader.shellQuote(pid_file) .. "; exec sleep 30' &")
    assert_true(Downloader.execSucceeded(rc))
    local pid = nil
    for _ = 1, 20 do
        local fh = io.open(pid_file, "rb")
        if fh then
            local raw = fh:read("*a")
            fh:close()
            pid = tonumber(raw and raw:match("(%d+)"))
            if pid then break end
        end
        os.execute("sleep 0.05")
    end
    assert_true(pid and pid > 1, "expected background child PID to be written")

    Downloader.killSubprocessChild(pid_file)
    local fh_after = io.open(pid_file, "rb")
    assert_eq(fh_after, nil, "pid file must be removed after killSubprocessChild")
    local alive = Downloader.execSucceeded(os.execute("kill -0 " .. tostring(pid) .. " 2>/dev/null"))
    assert_false(alive, "child process must be terminated")
end)

test("routes httpRequest through curl -> LuaSec fallback and short-circuits non-retryable errors", function()
    -- Reject insecure http:// unless allow_http == true
    local ok_sec, err_sec = Downloader.httpRequest("http://example.com/file.zip", { dest_path = "/tmp/x" })
    assert_false(ok_sec)
    assert_eq(err_sec, "insecure_url")

    -- Retryable curl failure falls back to LuaSec
    local calls = {}
    local ok_fb, res_fb = Downloader.httpRequest("https://example.com/file.zip", {
        dest_path = "/tmp/x",
        has_curl = true,
        curl_fn = function()
            calls[#calls + 1] = "curl"
            return false, "timeout", 0, {}, true
        end,
        luasec_fn = function()
            calls[#calls + 1] = "luasec"
            return true, 42, 200, {}
        end,
    })
    assert_true(ok_fb)
    assert_eq(res_fb, 42)
    assert_eq(table.concat(calls, ","), "curl,luasec")

    -- Non-retryable HTTP 404 short-circuits without calling LuaSec
    calls = {}
    local ok_404, err_404 = Downloader.httpRequest("https://example.com/missing.zip", {
        dest_path = "/tmp/x",
        has_curl = true,
        curl_fn = function()
            calls[#calls + 1] = "curl"
            return false, "http_404", 404, {}, false
        end,
        luasec_fn = function()
            calls[#calls + 1] = "luasec"
            return true, 1, 200, {}
        end,
    })
    assert_false(ok_404)
    assert_eq(err_404, "http_404")
    assert_eq(table.concat(calls, ","), "curl")

    -- Non-retryable download_too_large short-circuits without calling LuaSec
    calls = {}
    local ok_big, err_big = Downloader.httpRequest("https://example.com/bomb.zip", {
        dest_path = "/tmp/x",
        has_curl = true,
        curl_fn = function()
            calls[#calls + 1] = "curl"
            return false, "download_too_large", 200, {}, false
        end,
        luasec_fn = function()
            calls[#calls + 1] = "luasec"
            return true, 1, 200, {}
        end,
    })
    assert_false(ok_big)
    assert_eq(err_big, "download_too_large")
    assert_eq(table.concat(calls, ","), "curl")
end)

test("LuaSec enforces capped_sink size limit, redirect HTTPS, and timeout/TLS classification", function()
    local prev_ltn12 = package.preload["ltn12"]
    local prev_https = package.preload["ssl.https"]
    local prev_su = package.preload["socketutil"]
    local prev_loaded_ltn12 = package.loaded["ltn12"]
    local prev_loaded_https = package.loaded["ssl.https"]
    local prev_loaded_su = package.loaded["socketutil"]

    local reset_calls = 0
    local mock_response
    package.loaded["ltn12"] = nil
    package.loaded["ssl.https"] = nil
    package.loaded["socketutil"] = nil
    package.preload["ltn12"] = function() return {} end
    package.preload["socketutil"] = function()
        return {
            TIMEOUT_CODE = "timeout_code",
            SINK_TIMEOUT_CODE = "sink_timeout_code",
            SSL_HANDSHAKE_CODE = "ssl_handshake_code",
            set_timeout = function() end,
            reset_timeout = function() reset_calls = reset_calls + 1 end,
        }
    end
    package.preload["ssl.https"] = function()
        return {
            request = function(req)
                return mock_response(req)
            end,
        }
    end

    local ok, err = pcall(function()
        local tmp_dst = os.tmpname()
        os.remove(tmp_dst)

        -- 1. In-memory capped sink rejects oversize payload
        mock_response = function(req)
            req.sink("1234567890")
            req.sink("1234567890")
            return 1, 200, {}
        end
        local ok1, e1 = Downloader.httpRequest("https://example.com/big.json", {
            has_curl = false,
            has_wget = false,
            max_bytes = 12,
        })
        assert_false(ok1)
        assert_eq(e1, "download_too_large")

        -- 2. File capped sink rejects oversize file and cleans temp file
        mock_response = function(req)
            req.sink("abcdefghij")
            req.sink("klmnopqrst")
            return 1, 200, {}
        end
        local ok2, e2 = Downloader.httpRequest("https://example.com/big.zip", {
            dest_path = tmp_dst,
            has_curl = false,
            has_wget = false,
            max_bytes = 15,
        })
        assert_false(ok2)
        assert_eq(e2, "download_too_large")
        assert_eq(io.open(tmp_dst, "rb"), nil, "oversize temp file must be removed")

        -- 3. HTTPS downgrade redirect is rejected
        mock_response = function()
            return 1, 302, { Location = "http://insecure.example.com/file.zip" }
        end
        local ok3, e3 = Downloader.httpRequest("https://example.com/start", {
            has_curl = false,
            has_wget = false,
        })
        assert_false(ok3)
        assert_eq(e3, "insecure_url")

        -- 4. TIMEOUT_CODE maps to "timeout"
        mock_response = function()
            return nil, "timeout_code", nil
        end
        local ok4, e4 = Downloader.httpRequest("https://example.com/slow", {
            has_curl = false,
            has_wget = false,
        })
        assert_false(ok4)
        assert_eq(e4, "timeout")

        -- 5. SSL_HANDSHAKE_CODE maps to "tls_error"
        mock_response = function()
            return nil, "ssl_handshake_code", nil
        end
        local ok5, e5 = Downloader.httpRequest("https://example.com/tls", {
            has_curl = false,
            has_wget = false,
        })
        assert_false(ok5)
        assert_eq(e5, "tls_error")

        assert_true(reset_calls >= 5, "socketutil:reset_timeout must always run")
    end)

    package.preload["ltn12"] = prev_ltn12
    package.preload["ssl.https"] = prev_https
    package.preload["socketutil"] = prev_su
    package.loaded["ltn12"] = prev_loaded_ltn12
    package.loaded["ssl.https"] = prev_loaded_https
    package.loaded["socketutil"] = prev_loaded_su
    if not ok then error(err) end
end)

test("Progress formats bytes, phases, and polls dynamic total_size_path until stopped", function()
    assert_eq(Progress.formatBytes(0), "0 KB")
    assert_eq(Progress.formatBytes(2048), "2 KB")
    assert_eq(Progress.formatBytes(5 * 1024 * 1024), "5.0 MB")

    local base = 'Downloading "Dict"...\nTap to cancel.'
    local p_dl = Progress.formatProgressText(base, 5 * 1024 * 1024, 20 * 1024 * 1024, "downloading")
    assert_true(p_dl:find("5.0 MB / 20.0 MB (25%)", 1, true) ~= nil, p_dl)
    assert_true(p_dl:find("Tap to cancel.", 1, true) ~= nil, p_dl)

    local p_ver = Progress.formatProgressText(base, 20 * 1024 * 1024, 20 * 1024 * 1024, "verifying")
    assert_true(p_ver:find("Verifying SHA-256", 1, true) ~= nil, p_ver)

    local p_ext = Progress.formatProgressText(base, 0, 0, "extracting")
    assert_true(p_ext:find("Extracting files", 1, true) ~= nil, p_ext)

    local p_inst = Progress.formatProgressText(base, 0, 0, "installing")
    assert_true(p_inst:find("Installing files", 1, true) ~= nil, p_inst)

    -- Test Progress.start with dynamic total_size_path & phase transitions
    local tmp_base = os.tmpname()
    os.remove(tmp_base)
    local total_file = tmp_base .. ".total"
    local status_file = tmp_base .. ".status"
    local tf = assert(io.open(total_file, "wb"))
    tf:write(tostring(10 * 1024 * 1024))
    tf:close()

    local updates = {}
    local scheduled = {}
    local unscheduled = 0
    local mock_ui = {
        isShown = function() return true end,
        scheduleIn = function(_, _, fn) scheduled[#scheduled + 1] = fn end,
        unschedule = function() unscheduled = unscheduled + 1 end,
    }
    local fake_widget = {
        setText = function(_, txt) updates[#updates + 1] = txt end,
    }
    local cur_size = 2 * 1024 * 1024
    local stop = Progress.start(fake_widget, base, {
        dl_tmp = tmp_base .. ".part",
        status_file = status_file,
        total_size_path = total_file,
        get_file_size = function() return cur_size end,
    }, mock_ui)

    assert_eq(#scheduled, 1)
    scheduled[1]()
    assert_eq(#updates, 1)
    assert_true(updates[1]:find("2.0 MB / 10.0 MB (20%)", 1, true) ~= nil)

    -- Same text should not trigger redundant widget repaint
    scheduled[#scheduled]()
    assert_eq(#updates, 1)

    -- Phase transition updates text immediately
    Downloader.writeStatusFile(status_file, "verifying")
    scheduled[#scheduled]()
    assert_eq(#updates, 2)
    assert_true(updates[2]:find("Verifying SHA-256", 1, true) ~= nil)

    stop()
    assert_true(unscheduled >= 1)
    os.remove(total_file)
    os.remove(status_file)
end)

test("Progress.Toast guards against accidental dismiss within 0.15s and closes idempotently", function()
    local function makeCls()
        local Cls = {}
        Cls.__index = Cls
        function Cls:extend(props)
            local sub = props or {}
            sub.__index = sub
            setmetatable(sub, { __index = self })
            return sub
        end
        function Cls:new(o)
            local inst = setmetatable(o or {}, self)
            if inst.init then inst:init() end
            return inst
        end
        function Cls:getSize() return { w = self.width or 400, h = self.height or 80 } end
        return Cls
    end

    local saved_pre = {}
    local saved_mod = {}
    local keys = {
        "ffi/blitbuffer", "ui/widget/container/centercontainer", "device", "ui/font",
        "ui/widget/container/framecontainer", "ui/geometry", "ui/widget/container/inputcontainer",
        "ui/widget/textboxwidget", "ui/uimanager", "ui/gesturerange", "ui/rendertext",
    }
    for _, k in ipairs(keys) do
        saved_pre[k] = package.preload[k]
        saved_mod[k] = package.loaded[k]
        package.loaded[k] = nil
    end

    local close_calls = 0
    local dirty_calls = 0
    local repaint_calls = 0
    local free_calls = 0
    local now_val = 100.0

    package.preload["ffi/blitbuffer"] = function() return { COLOR_BLACK = 0, COLOR_WHITE = 1 } end
    package.preload["ui/widget/container/centercontainer"] = makeCls
    package.preload["ui/widget/container/framecontainer"] = makeCls
    package.preload["ui/widget/container/inputcontainer"] = makeCls
    package.preload["ui/geometry"] = makeCls
    package.preload["ui/font"] = function() return { getFace = function() return {} end } end
    package.preload["ui/widget/textboxwidget"] = function()
        local TB = makeCls()
        function TB:free() free_calls = free_calls + 1 end
        return TB
    end
    package.preload["device"] = function()
        return {
            screen = {
                getWidth = function() return 1072 end,
                getHeight = function() return 1448 end,
                scaleBySize = function(_, v) return v end,
            },
            hasKeys = function() return false end,
            isTouchDevice = function() return true end,
        }
    end
    package.preload["ui/gesturerange"] = makeCls
    package.preload["ui/rendertext"] = function() return {} end
    package.preload["ui/uimanager"] = function()
        return {
            close = function() close_calls = close_calls + 1 end,
            setDirty = function() dirty_calls = dirty_calls + 1 end,
            forceRePaint = function() repaint_calls = repaint_calls + 1 end,
        }
    end

    Progress.resetToastClass()
    local ok, err = pcall(function()
        local dismissed = 0
        local toast = Progress.Toast:new{
            text = "Downloading...",
            dismiss_callback = function() dismissed = dismissed + 1 end,
            now_fn = function() return now_val end,
        }
        -- Tap within 0.15s must be ignored
        now_val = 100.05
        toast:onTapDismiss()
        assert_eq(dismissed, 0)
        assert_eq(close_calls, 0)

        -- setText frees previous label widget and triggers dirty repaint
        toast:setText("Downloading: 5.0 MB / 10.0 MB (50%)")
        assert_true(free_calls >= 1)
        assert_true(dirty_calls >= 1)
        assert_true(repaint_calls >= 1)

        -- Tap after 0.15s dismisses and invokes callback once
        now_val = 101.0
        toast:onTapDismiss()
        toast:onTapDismiss()
        assert_eq(dismissed, 1)
        assert_eq(close_calls, 1)
    end)

    Progress.resetToastClass()
    for _, k in ipairs(keys) do
        package.preload[k] = saved_pre[k]
        package.loaded[k] = saved_mod[k]
    end
    if not ok then error(err) end
end)

if failures > 0 then
    error(string.format("%d/%d tests failed", failures, total))
end
print(string.format("ALL %d DOWNLOADER/PROGRESS TESTS PASSED", total))
