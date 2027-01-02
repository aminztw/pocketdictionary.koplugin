-- Dictionary manager UI & download/export actions attached to ZhDictWindow.
return function(ZhDictWindow, ctx)
    local Blitbuffer = ctx.Blitbuffer
    local Button = ctx.Button
    local ButtonDialog = ctx.ButtonDialog
    local ButtonTable = ctx.ButtonTable
    local CenterContainer = ctx.CenterContainer
    local FrameContainer = ctx.FrameContainer
    local Geom = ctx.Geom
    local HorizontalGroup = ctx.HorizontalGroup
    local HorizontalSpan = ctx.HorizontalSpan
    local IconWidget = ctx.IconWidget
    local InputDialog = ctx.InputDialog
    local TextBoxWidget = ctx.TextBoxWidget
    local TextWidget = ctx.TextWidget
    local UIManager = ctx.UIManager
    local VerticalGroup = ctx.VerticalGroup
    local VerticalSpan = ctx.VerticalSpan
    local Downloader = ctx.Downloader
    local Progress = ctx.Progress
    local Screen = ctx.Screen
    local COLOR_TEXT_MUTED = ctx.COLOR_TEXT_MUTED
    local applyButtonStyle = ctx.applyButtonStyle
    local countDisabledDicts = ctx.countDisabledDicts
    local truncateUtf8 = ctx.truncateUtf8
    local makeCard = ctx.makeCard
    local makeButtonTransparent = ctx.makeButtonTransparent
    local TappableBox = ctx.TappableBox

function ZhDictWindow:confirmDeleteDictionary(entry)
    if not self.dict_mgr or not entry then
        return
    end
    if entry.is_builtin or not entry.deletable then
        self:showInfo(self:t("Built-in dictionaries are protected and cannot be deleted."), 3)
        return
    end
    local size_str = self.dict_mgr.formatSize(entry.size_bytes)
    local msg = table.concat({
        string.format(self:t('Delete "%s"?'), entry.name or ""),
        "",
        string.format(self:t("%s: %s"), self:t("Location"), entry.dir or ""),
        string.format(self:t("%s: %s"), self:t("Size"), size_str),
        "",
        self:t("This removes the StarDict files from KOReader. You can re-download it anytime from KOReader's Dictionary settings."),
    }, "\n")
    self:showConfirm{
        text = msg,
        ok_text = self:t("Delete"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, res = self.dict_mgr:deleteDictionary(entry)
            if not ok then
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(res)), 4)
                self:openDictionaryPicker()
                return
            end
            local installed = self.backend:listDictionaries(true)
            self:refreshKoreaderDictionaries()
            local opts = self.get_options()
            if opts.active_dict then
                local still_exists = false
                for i = 1, #installed do
                    if installed[i] == opts.active_dict then
                        still_exists = true
                        break
                    end
                end
                if not still_exists then
                    self.set_option("active_dict", nil)
                end
            end
            if opts.disabled_dicts and opts.disabled_dicts[entry.name] then
                local updated = {}
                for k, v in pairs(opts.disabled_dicts) do
                    if v and k ~= entry.name then
                        updated[k] = true
                    end
                end
                self.set_option("disabled_dicts", updated)
            end
            self.dict_page = 1
            self:rebuildUI()
            self:showInfo(string.format(self:t('Deleted "%s"'), entry.name or ""), 4)
            self:openDictionaryPicker()
        end,
        cancel_callback = function()
            self:openDictionaryPicker()
        end,
    }
end

function ZhDictWindow:confirmCopyMoedict()
    if not self.dict_mgr then
        return
    end
    local size_str = self.dict_mgr.formatSize(self.dict_mgr:getBundledMoedictSize())
    self:showConfirm{
        text = string.format(self:t("Copy Moedict to KOReader?"), size_str),
        ok_text = self:t("Copy"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, err = self.dict_mgr:copyBundledMoedict()
            if not ok then
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(err)), 4)
            else
                self.backend:listDictionaries(true)
                self:refreshKoreaderDictionaries()
                self:rebuildUI()
                self:showInfo(self:t("Copied Moedict to KOReader dictionary folder. You can now use it when reading books too."), 4)
            end
            self:openDictionaryPicker()
        end,
        cancel_callback = function()
            self:openDictionaryPicker()
        end,
    }
end

function ZhDictWindow:confirmRemoveCopiedMoedict()
    if not self.dict_mgr then
        return
    end
    self:showConfirm{
        text = self:t("Remove copied Moedict from KOReader?"),
        ok_text = self:t("Remove"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, err = self.dict_mgr:removeCopiedMoedict()
            if not ok then
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(err)), 4)
            else
                self.backend:listDictionaries(true)
                self:refreshKoreaderDictionaries()
                self:rebuildUI()
                self:showInfo(self:t("Removed KOReader Moedict copy. The built-in Moedict in Pocket Dictionary is untouched."), 4)
            end
            self:openDictionaryPicker()
        end,
        cancel_callback = function()
            self:openDictionaryPicker()
        end,
    }
end

function ZhDictWindow:confirmCopyBundledDictionary(entry)
    if not self.dict_mgr or type(entry) ~= "table" then
        return
    end
    self:showConfirm{
        text = string.format(
            self:t('Add "%s" to KOReader?'),
            entry.name or entry.stem or self:t("Built-in dictionary")
        ) .. "\n\n" .. self.dict_mgr.formatSize(entry.size_bytes),
        ok_text = self:t("Copy"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, err
            if self.dict_mgr.copyBundledDictionary then
                ok, err = self.dict_mgr:copyBundledDictionary(entry)
            else
                ok, err = self.dict_mgr:copyBundledMoedict()
            end
            if not ok then
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(err)), 4)
            else
                self.backend:listDictionaries(true)
                self:refreshKoreaderDictionaries()
                self:showInfo(self:t("Added the built-in dictionary copy to KOReader. Rescan after the copy finishes."), 4)
            end
            self:openDictionaryPicker()
        end,
        cancel_callback = function()
            self:openDictionaryPicker()
        end,
    }
end

function ZhDictWindow:confirmRemoveCopiedBundledDictionary(entry)
    self:showConfirm{
        text = string.format(self:t('Remove the KOReader copy of "%s"?'), entry.name or entry.stem or ""),
        ok_text = self:t("Remove"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, err
            if self.dict_mgr.removeCopiedBundledDictionary then
                ok, err = self.dict_mgr:removeCopiedBundledDictionary(entry)
            else
                ok, err = self.dict_mgr:removeCopiedMoedict()
            end
            if not ok then
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(err)), 4)
            else
                self.backend:listDictionaries(true)
                self:refreshKoreaderDictionaries()
                self:showInfo(self:t("Removed the KOReader copy; the bundled dictionary is untouched."), 4)
            end
            self:openDictionaryPicker()
        end,
        cancel_callback = function()
            self:openDictionaryPicker()
        end,
    }
end

function ZhDictWindow:getActiveLocaleKey()
    local opts = self.get_options and self.get_options() or {}
    local override = opts.ui_lang
    if override == "en" or override == "zh_TW" or override == "zh_CN"
        or override == "ja" or override == "ko" then
        return override
    end
    if G_reader_settings and G_reader_settings.readSetting then
        local lang = G_reader_settings:readSetting("language")
        if type(lang) == "string" then
            if lang:find("^zh_TW") or lang:find("^zh_HK") or lang:find("^zh_Hant") then
                return "zh_TW"
            elseif lang:find("^zh_CN") or lang:find("^zh_SG") or lang:find("^zh_Hans") then
                return "zh_CN"
            elseif lang:find("^ja") then
                return "ja"
            elseif lang:find("^ko") then
                return "ko"
            elseif lang:find("^en") then
                return "en"
            end
        end
    end
    return "zh_TW"
end

function ZhDictWindow:isChineseLocale()
    local locale = self:getActiveLocaleKey()
    return locale == "zh_TW" or locale == "zh_CN"
end

function ZhDictWindow:defaultCuratedCategory()
    local locale = self:getActiveLocaleKey()
    if locale == "en" then
        return "en"
    elseif locale == "ja" or locale == "ko" then
        return "ja_ko"
    end
    return "all"
end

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

function ZhDictWindow:checkDiskSpace(target_dir, needed_bytes)
    if not needed_bytes or needed_bytes <= 0 or type(target_dir) ~= "string" or target_dir == "" then
        return true
    end
    local get_free = (self.dict_mgr and (self.dict_mgr.get_free_space_bytes or self.dict_mgr.getFreeSpaceBytes))
        or Downloader.getFreeSpaceBytes
    if type(get_free) ~= "function" then
        return true
    end
    local avail = get_free(target_dir, self.dict_mgr and self.dict_mgr.lfs)
    if type(avail) == "number" and avail < needed_bytes then
        self:showInfo(string.format(
            self:t("Not enough free storage space to download.\nRequired: ~%s\nAvailable: %s"),
            Progress.formatBytes(needed_bytes),
            Progress.formatBytes(avail)
        ), 5)
        return false
    end
    return true
end

function ZhDictWindow:runDownloadSubprocess(Trapper, base_msg, watch_spec, task_fn)
    collectgarbage("collect")
    if watch_spec and watch_spec.status_file then
        Downloader.writeStatusFile(watch_spec.status_file, "downloading")
    end
    local toast = Progress.Toast:new{
        text = base_msg,
        face = self:getUiFace(20),
    }
    UIManager:show(toast)
    if type(UIManager.forceRePaint) == "function" then
        UIManager:forceRePaint()
    end
    local stop_progress = Progress.start(toast, base_msg, watch_spec, UIManager)
    local completed, payload = Trapper:dismissableRunInSubprocess(task_fn, toast)
    stop_progress()
    toast.dismiss_callback = nil
    toast:close()
    if type(UIManager.forceRePaint) == "function" then
        UIManager:forceRePaint()
    end
    if not completed and watch_spec and watch_spec.pid_file then
        Downloader.killSubprocessChild(watch_spec.pid_file)
    end
    return completed, payload
end

function ZhDictWindow:formatDownloadError(err)
    local code = tostring(err or "unknown")
    if code == "cancelled" then
        return self:t("Download cancelled.")
    elseif code == "checksum_mismatch" or code == "size_mismatch" or code == "invalid_kobo_archive" then
        return self:t("The downloaded file was incomplete or corrupted. Please try again.")
    elseif code == "incomplete_dictionary_package" then
        return self:t("The dictionary package is missing required files. Please try again later.")
    elseif code == "kobo_package_unavailable" then
        return self:t("Kobo native dictionary package is not available in the current manifest yet.")
    elseif code == "network_unavailable" or code == "https_unavailable" or code == "http_unavailable" then
        return self:t("Network download is unavailable on this device.")
    elseif code == "archiver_unavailable" then
        return self:t("Archive extraction is unavailable on this KOReader build.")
    elseif code == "download_too_large" then
        return self:t("The download exceeded the safety size limit.")
    elseif code == "timeout" then
        return self:t("Connection timed out. Please check Wi-Fi and try again.")
    elseif code == "tls_error" then
        return self:t("Secure connection (TLS/HTTPS) failed. Check device date/time and Wi-Fi.")
    elseif code == "write_failed" then
        return self:t("Failed to write file. Please check available storage space.")
    elseif code == "too_many_redirects" then
        return self:t("Too many server redirects. Please try again later.")
    elseif code == "empty_response" then
        return self:t("Server returned an empty file. Please try again.")
    elseif code == "archive_too_many_entries" then
        return self:t("Archive contains too many files and was rejected for safety.")
    elseif code == "archive_too_large" then
        return self:t("Archive uncompressed size exceeds the safety limit.")
    elseif code == "http_404" then
        return self:t("Dictionary file not found on server. Tap Check for updates and try again.")
    elseif code:find("^http_") then
        return string.format(self:t("Server returned error (%s). Please try again later."), code)
    end
    return string.format(self:t("Operation failed: %s"), code)
end

function ZhDictWindow:getNativePlatform()
    if self.dict_mgr and type(self.dict_mgr.getNativePlatform) == "function" then
        return self.dict_mgr:getNativePlatform()
    end
    return nil
end

function ZhDictWindow:getAndroidNativeTarget()
    if not self.dict_mgr or type(self.dict_mgr.resolveAndroidNativeTarget) ~= "function" then
        return nil
    end
    local opts = self.get_options and self.get_options() or {}
    return self.dict_mgr:resolveAndroidNativeTarget({
        preset = opts.native_android_preset or "auto",
        custom_dir = opts.native_android_dir or "",
        unpack_dz = opts.native_android_unpack_dz == true,
    })
end

function ZhDictWindow:androidPresetLabel(preset)
    if preset == "boox" then
        return "BOOX"
    elseif preset == "hyread" then
        return "HyRead"
    elseif preset == "custom" then
        return self:t("Custom folder")
    end
    return self:t("Auto-detect")
end

function ZhDictWindow:getKoboNativeStatus()
    if not self.dict_mgr or type(self.dict_mgr.getKoboNativeStatus) ~= "function" then
        return nil
    end
    local opts = self.get_options and self.get_options() or {}
    return self.dict_mgr:getKoboNativeStatus(opts.kobo_native_installed, opts.kobo_slot_filename)
end

function ZhDictWindow:confirmExportToNativeAndroid(entry)
    if not self.dict_mgr or type(entry) ~= "table" then
        return
    end
    local target = self:getAndroidNativeTarget()
    if not target or not target.dir then
        self:showInfo(self:t("Native dictionary folder is not configured."), 3)
        return
    end
    local display_name = self:catalogAliasFor(entry.name) or self:displayDictionaryName(entry.name)
    local dst_dir = self.dict_mgr:nativeExportDirForEntry(entry, target.dir) or target.dir
    local lines = {
        string.format(self:t('Export "%s" to reader native dictionary?'), display_name),
        "",
        string.format(self:t("Target: %s (%s)"), self:androidPresetLabel(target.preset), dst_dir),
    }
    if entry.size_bytes and entry.size_bytes > 0 then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("Size"), self.dict_mgr.formatSize(entry.size_bytes))
    end
    if target.unpack_dz then
        lines[#lines + 1] = self:t("Format: Unpack .dict.dz to .dict (HyRead compatibility)")
    else
        lines[#lines + 1] = self:t("Format: Standard StarDict (.dict.dz)")
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = self:t("Your KOReader dictionary stays untouched.")

    self:showConfirm{
        text = table.concat(lines, "\n"),
        ok_text = self:t("Export"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, res_or_err, _, exported_dir = self.dict_mgr:exportToNativeAndroid(entry, target.dir, {
                unpack_dz = target.unpack_dz,
            })
            if ok then
                local hint
                if target.preset == "hyread" then
                    hint = self:t("Restart HyRead or refresh its dictionary list to use it.")
                else
                    hint = self:t("Enable it in your reader's Dictionary app (Preferred Dictionaries) to use it.")
                end
                self:showInfo(
                    string.format(self:t('Exported "%s" to %s.'), display_name, exported_dir or dst_dir)
                    .. "\n" .. hint,
                    5
                )
                self:openDictionaryPicker(true)
            else
                local err_s = tostring(res_or_err or "export_failed")
                local msg = string.format(self:t("Operation failed: %s"), err_s)
                if err_s:lower():find("permission", 1, true)
                    or err_s == "mkdir_failed"
                    or err_s:find("cannot open destination", 1, true) then
                    msg = msg .. "\n" .. self:t("Please check that KOReader has All Files Access permission in Android Settings.")
                end
                self:showInfo(msg, 5)
            end
        end,
    }
end

function ZhDictWindow:confirmRemoveNativeAndroid(entry)
    if not self.dict_mgr or type(entry) ~= "table" then
        return
    end
    local target = self:getAndroidNativeTarget()
    if not target or not target.dir then
        return
    end
    local display_name = self:catalogAliasFor(entry.name) or self:displayDictionaryName(entry.name)
    local dst_dir = self.dict_mgr:nativeExportDirForEntry(entry, target.dir) or target.dir
    self:showConfirm{
        text = string.format(self:t('Remove reader native copy of "%s"?'), display_name)
            .. "\n\n" .. dst_dir
            .. "\n\n" .. self:t("Your KOReader dictionary stays untouched."),
        ok_text = self:t("Remove"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, err = self.dict_mgr:removeNativeAndroidExport(entry, target.dir)
            if ok then
                self:showInfo(self:t("Removed reader native copy; KOReader dictionary is untouched."), 3)
                self:openDictionaryPicker(true)
            else
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(err)), 4)
            end
        end,
    }
end

function ZhDictWindow:openAndroidNativeSettingsDialog()
    local dialog
    local opts = self.get_options and self.get_options() or {}
    local target = self:getAndroidNativeTarget()
    local cur_preset = opts.native_android_preset or "auto"
    local cur_unpack = opts.native_android_unpack_dz == true
    local summary = string.format(
        self:t("Current target: %s\n%s"),
        self:androidPresetLabel(target and target.preset or cur_preset),
        (target and target.dir) or ""
    )

    local function selectPreset(p)
        UIManager:close(dialog)
        self.set_option("native_android_preset", p)
        self:openAndroidNativeSettingsDialog()
    end

    local buttons = {
        { {
            text = summary,
            enabled = false,
            align = "left",
        } },
        { {
            text = (cur_preset == "auto" and "✓ " or "")
                .. string.format(self:t("Auto-detect (%s)"), self:androidPresetLabel(target and target.brand or "boox")),
            callback = function() selectPreset("auto") end,
        } },
        { {
            text = (cur_preset == "boox" and "✓ " or "") .. "BOOX (" .. self.dict_mgr.boox_dict_dir .. ")",
            callback = function() selectPreset("boox") end,
        } },
        { {
            text = (cur_preset == "hyread" and "✓ " or "") .. "HyRead (" .. self.dict_mgr.hyread_dict_dir .. ")",
            callback = function() selectPreset("hyread") end,
        } },
        { {
            text = (cur_preset == "custom" and "✓ " or "") .. self:t("Set custom folder..."),
            callback = function()
                UIManager:close(dialog)
                local input_dlg
                input_dlg = InputDialog:new{
                    title = self:t("Custom native dictionary folder"),
                    input = (opts.native_android_dir ~= "" and opts.native_android_dir)
                        or (target and target.dir) or "/storage/emulated/0/dicts",
                    input_hint = "/storage/emulated/0/dicts",
                    buttons = {
                        {
                            {
                                text = self:t("Cancel"),
                                callback = function()
                                    UIManager:close(input_dlg)
                                    self:openAndroidNativeSettingsDialog()
                                end,
                            },
                            {
                                text = self:t("Save"),
                                is_enter_default = true,
                                callback = function()
                                    local val = (input_dlg:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                                    UIManager:close(input_dlg)
                                    if val:sub(1, 1) ~= "/" or val == "/" then
                                        self:showInfo(self:t("Please enter an absolute folder path starting with /."), 3)
                                    else
                                        self.set_option("native_android_dir", val)
                                        self.set_option("native_android_preset", "custom")
                                    end
                                    self:openAndroidNativeSettingsDialog()
                                end,
                            },
                        },
                    },
                }
                UIManager:show(input_dlg)
                if input_dlg.onShowKeyboard then
                    input_dlg:onShowKeyboard()
                end
            end,
        } },
        { {
            text = (cur_unpack and "✓ " or "") .. self:t("Unpack .dict.dz to .dict (HyRead compatibility)"),
            callback = function()
                UIManager:close(dialog)
                self.set_option("native_android_unpack_dz", not cur_unpack)
                self:openAndroidNativeSettingsDialog()
            end,
        } },
        { {
            text = self:t("Back"),
            callback = function()
                UIManager:close(dialog)
                self:openDictionaryPicker(true)
            end,
        } },
    }
    dialog = ButtonDialog:new{
        title = self:t("Native reader dictionary settings"),
        buttons = buttons,
    }
    UIManager:show(dialog)
end

function ZhDictWindow:confirmInstallKoboNative(item, opts)
    opts = opts or {}
    if not self.dict_mgr or type(item) ~= "table" or type(item.kobo) ~= "table" then
        self:showInfo(self:t("Kobo native dictionary package is not available in the current manifest yet."), 4)
        return
    end
    local locale = self:getActiveLocaleKey()
    local title = self.dict_mgr.localizedManifestField(item.title_i18n, locale, item.bookname)
    local cur_opts = self.get_options and self.get_options() or {}
    local slot_fn = cur_opts.kobo_slot_filename or self.dict_mgr.KOBO_DEFAULT_FILENAME
    local status = self:getKoboNativeStatus()
    local target_path = self.dict_mgr:koboSlotPath(slot_fn) or slot_fn
    local size_str = (item.kobo.zip_size_bytes and item.kobo.zip_size_bytes > 0)
        and self.dict_mgr.formatSize(item.kobo.zip_size_bytes) or ""

    local lines = {
        string.format(self:t('Set "%s" as Kobo native dictionary?'), title),
        "",
        string.format(self:t("Target file: %s"), target_path),
    }
    if size_str ~= "" then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("Download size"), size_str)
    end
    if item.version and item.version ~= "" then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("Data version"), item.version)
    end
    if item.license and item.license ~= "" then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("License"), item.license)
    end
    lines[#lines + 1] = ""
    if status and status.installed then
        if status.meta and status.meta.bookname then
            lines[#lines + 1] = string.format(
                self:t('Replaces current Kobo native dictionary "%s" (%s).'),
                status.meta.bookname,
                status.filename or slot_fn
            )
        else
            lines[#lines + 1] = string.format(
                self:t("Replaces existing custom dictionary file (%s)."),
                status.filename or slot_fn
            )
        end
    end
    lines[#lines + 1] = self:t("Your KOReader dictionaries stay untouched. Exit KOReader or reboot to load it in Kobo.")
    if item.kobo.zhuyin_font then
        lines[#lines + 1] = self:t("Kobo needs Noto Sans CJK TC to show Zhuyin. The bundled font will be copied if needed.")
    end

    self:showConfirm{
        text = table.concat(lines, "\n"),
        ok_text = self:t("Install to Kobo"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            self:startKoboNativeDownload(item, slot_fn, opts)
        end,
    }
end

function ZhDictWindow:startKoboNativeDownload(item, slot_filename, opts)
    local locale = self:getActiveLocaleKey()
    local title = self.dict_mgr.localizedManifestField(item.title_i18n, locale, item.bookname)
    local kobo_pkg = item.kobo or {}
    local cur_opts = self.get_options and self.get_options() or {}
    local previous_meta = cur_opts.kobo_native_installed

    local function finishInstall(ok, res)
        if not ok then
            self:showInfo(self:formatDownloadError(res), 4)
            return
        end
        if type(res) == "table" and self.set_option then
            self.set_option("kobo_native_installed", res)
        end
        self:rebuildUI()
        local installed_fn = (type(res) == "table" and res.filename) or slot_filename
        local message = string.format(self:t('Installed "%s" for Kobo native reader (%s).'), title, installed_fn)
            .. "\n" .. self:t("Exit KOReader to return to Kobo (or reboot) to load the new dictionary.")
        local font_status = type(res) == "table" and res.zhuyin_font_status
        if font_status == "present" or font_status == "copied" then
            message = message .. "\n" .. self:t("Noto Sans CJK TC is ready. Restart Kobo to load the font for Zhuyin.")
        elseif font_status then
            message = message .. "\n" .. self:t("Noto Sans CJK TC could not be prepared. Definitions still work, but Zhuyin may not display.")
        end
        self:showInfo(message, font_status and 10 or 6)
    end

    local kobo_zip_size = tonumber(kobo_pkg.zip_size_bytes) or 0
    if kobo_zip_size > 0 and self.dict_mgr and self.dict_mgr.getKoboCustomDictDir then
        local need = kobo_zip_size + (5 * 1024 * 1024)
        if not self:checkDiskSpace(self.dict_mgr:getKoboCustomDictDir(), need) then
            return
        end
    end

    local function runDownload()
        local base_msg = string.format(
            self:t('Downloading Kobo dictionary "%s"...\nTap to cancel. Please keep Wi-Fi connected.'),
            title
        )

        local ok_trap, Trapper = pcall(require, "ui/trapper")
        local can_trap = ok_trap and Trapper and type(Trapper.wrap) == "function"
            and type(Trapper.dismissableRunInSubprocess) == "function"
        local has_stages = self.dict_mgr
            and type(self.dict_mgr.prepareKoboNativeDownload) == "function"
            and type(self.dict_mgr.downloadKoboNativeArchive) == "function"
            and type(self.dict_mgr.verifyKoboNativeArchive) == "function"
            and type(self.dict_mgr.installKoboNativeArchive) == "function"

        if can_trap and has_stages then
            Trapper:wrap(function()
                local ok_prep, session = self.dict_mgr:prepareKoboNativeDownload(item, slot_filename)
                if not ok_prep then
                    finishInstall(false, session)
                    return
                end

                local watch_spec = {
                    dl_tmp = session.tmp_zip_path,
                    status_file = session.status_file,
                    pid_file = session.pid_file,
                    total_bytes = kobo_zip_size,
                    get_file_size = self.dict_mgr.getFileSize and function(p)
                        return self.dict_mgr:getFileSize(p) or 0
                    end or nil,
                    t = function(s) return self:t(s) end,
                }

                local completed, payload = self:runDownloadSubprocess(Trapper, base_msg, watch_spec, function()
                    Downloader.writeStatusFile(session.status_file, "downloading")
                    local ok_dl, dl_res = self.dict_mgr:downloadKoboNativeArchive(session, {
                        pid_file = session.pid_file,
                    })
                    if not ok_dl then
                        return { ok = false, res = dl_res }
                    end

                    Downloader.writeStatusFile(session.status_file, "verifying")
                    local ok_v, v_err = self.dict_mgr:verifyKoboNativeArchive(session)
                    if not ok_v then
                        return { ok = false, res = v_err }
                    end

                    Downloader.writeStatusFile(session.status_file, "installing")
                    local ok_i, i_res = self.dict_mgr:installKoboNativeArchive(session, previous_meta)
                    return { ok = ok_i == true, res = i_res }
                end)

                if not completed then
                    self.dict_mgr:cleanupKoboNativeSession(session)
                    finishInstall(false, "cancelled")
                elseif type(payload) == "table" then
                    finishInstall(payload.ok, payload.res)
                else
                    self.dict_mgr:cleanupKoboNativeSession(session)
                    finishInstall(false, "download_failed")
                end
            end)
        else
            local ok, res = self.dict_mgr:installKoboNativeDict(item, slot_filename, {
                previous_meta = previous_meta,
            })
            finishInstall(ok, res)
        end
    end

    self:runWithNetwork(runDownload)
end

function ZhDictWindow:confirmRemoveKoboNative(opts)
    local status = self:getKoboNativeStatus()
    if not status or not status.installed then
        self:showInfo(self:t("No Kobo native custom dictionary is installed."), 3)
        return
    end
    self:showConfirm{
        text = string.format(self:t('Remove Kobo native dictionary "%s"?'), status.filename or "")
            .. "\n\n" .. (status.path or "")
            .. "\n\n" .. self:t("Your KOReader dictionaries stay untouched."),
        ok_text = self:t("Remove"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, err = self.dict_mgr:removeKoboNativeDict(status.filename)
            if ok then
                self.set_option("kobo_native_installed", nil)
                self:showInfo(self:t("Removed Kobo native dictionary. Reboot or return to Kobo to refresh."), 4)
                self:rebuildUI()
            else
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(err)), 4)
            end
        end,
    }
end

function ZhDictWindow:openKoboNativeSettingsDialog()
    local dialog
    local opts = self.get_options and self.get_options() or {}
    local cur_fn = opts.kobo_slot_filename or self.dict_mgr.KOBO_DEFAULT_FILENAME
    local status = self:getKoboNativeStatus()
    local status_line
    if status and status.installed then
        if status.meta and status.meta.bookname then
            status_line = string.format(
                self:t("Current Kobo native dictionary: %s (%s)"),
                status.meta.bookname,
                status.filename or cur_fn
            )
        else
            status_line = string.format(
                self:t("Current Kobo native dictionary: Custom file (%s)"),
                status.filename or cur_fn
            )
        end
    else
        status_line = self:t("Current Kobo native dictionary: Not set")
    end

    local function setSlotFilename(fn)
        UIManager:close(dialog)
        self.set_option("kobo_slot_filename", fn)
        self:openKoboNativeSettingsDialog()
    end

    local buttons = {
        { {
            text = status_line .. "\n" .. (self.dict_mgr:getKoboCustomDictDir() or "")
                .. "\n\n" .. self:t("Kobo dictionaries with Zhuyin need Noto Sans CJK TC in the Kobo fonts folder."),
            enabled = false,
            align = "left",
        } },
        { {
            text = (cur_fn == "dicthtml-TW.zip" and "✓ " or "")
                .. self:t("Slot filename: dicthtml-TW.zip (Recommended)"),
            callback = function() setSlotFilename("dicthtml-TW.zip") end,
        } },
        { {
            text = (cur_fn == "dicthtml-zh.zip" and "✓ " or "")
                .. self:t("Slot filename: dicthtml-zh.zip (Generic Chinese)"),
            callback = function() setSlotFilename("dicthtml-zh.zip") end,
        } },
        { {
            text = (cur_fn == "dicthtml-zh-TW.zip" and "✓ " or "")
                .. self:t("Slot filename: dicthtml-zh-TW.zip (Legacy)"),
            callback = function() setSlotFilename("dicthtml-zh-TW.zip") end,
        } },
    }
    if status and status.installed then
        buttons[#buttons + 1] = { {
            text = self:t("Remove Kobo native dictionary"),
            callback = function()
                UIManager:close(dialog)
                self:confirmRemoveKoboNative()
            end,
        } }
    end
    buttons[#buttons + 1] = { {
        text = self:t("Back"),
        callback = function()
            UIManager:close(dialog)
            self:openDictionaryPicker(true)
        end,
    } }
    dialog = ButtonDialog:new{
        title = self:t("Kobo native dictionary settings"),
        buttons = buttons,
    }
    UIManager:show(dialog)
end

function ZhDictWindow:runWithNetwork(task_fn, opts)
    opts = opts or {}
    local ok_net, NetworkMgr = pcall(require, "ui/network/manager")
    if self:getNativePlatform() == "kobo" and ok_net and NetworkMgr then
        local wifi_on = true
        if type(NetworkMgr.isWifiOn) == "function" then
            local ok_w, res_w = pcall(NetworkMgr.isWifiOn, NetworkMgr)
            if ok_w then
                wifi_on = res_w == true
            end
        elseif type(NetworkMgr.isOnline) == "function" then
            local ok_o, res_o = pcall(NetworkMgr.isOnline, NetworkMgr)
            if ok_o then
                wifi_on = res_o == true
            end
        end
        if not wifi_on then
            if type(opts.on_offline) == "function" then
                opts.on_offline("wifi_off")
            end
            self:showInfo(
                self:t("Wi-Fi is currently off. Please turn on Wi-Fi in Kobo's home screen before opening KOReader (enabling Wi-Fi inside KOReader may reboot some Kobo models), then tap Retry."),
                6
            )
            return
        end
        if type(NetworkMgr.isOnline) == "function" then
            local ok_o, is_online = pcall(NetworkMgr.isOnline, NetworkMgr)
            if ok_o and not is_online then
                if type(opts.on_offline) == "function" then
                    opts.on_offline("offline")
                end
                self:showInfo(
                    self:t("Wi-Fi is not connected to the internet yet. Please check your Wi-Fi connection and tap Retry."),
                    5
                )
                return
            end
        end
        UIManager:nextTick(task_fn)
        return
    end
    if ok_net and NetworkMgr and type(NetworkMgr.runWhenOnline) == "function" then
        NetworkMgr:runWhenOnline(task_fn)
    else
        UIManager:nextTick(task_fn)
    end
end

function ZhDictWindow:openOfficialDownloads(opts)
    opts = opts or {}
    self:closeInlineKeyboard()
    if not self.dict_mgr or not self.dict_mgr.fetchOfficialManifest then
        self:openCuratedDownloads("all", 1)
        return
    end

    if self.view_mode ~= "dict_mgr" then
        self.dict_mgr_return_view = (self.view_mode == "result" and self.current_query) and "result" or "home"
    end
    self.view_mode = "dict_mgr"
    self.dict_mgr_tab = "official"
    self.dict_mgr_fetch_err = nil
    if opts.force_refresh or not self.dict_mgr_official_page then
        self.dict_mgr_official_page = 1
    end

    local cached = self.dict_mgr.getCachedOfficialManifest and self.dict_mgr:getCachedOfficialManifest() or nil
    if cached and not opts.force_refresh then
        self:rebuildUI()
        return
    end

    local function doFetch()
        local ok_trap, Trapper = pcall(require, "ui/trapper")
        local ok_info, InfoMessage = pcall(require, "ui/widget/infomessage")
        local can_trap = ok_trap and Trapper and type(Trapper.wrap) == "function"
            and type(Trapper.dismissableRunInSubprocess) == "function"
            and ok_info and InfoMessage
        if can_trap then
            Trapper:wrap(function()
                collectgarbage("collect")
                local dict_dir = self.dict_mgr and self.dict_mgr.koreader_dict_dir
                local tmp_path = (dict_dir and dict_dir ~= "") and (dict_dir .. "/.zhdict_manifest.tmp") or nil
                local pid_file = (dict_dir and dict_dir ~= "") and (dict_dir .. "/.zhdict_manifest.pid") or nil
                local completed, payload = runTrappedSubprocess(
                    Trapper,
                    InfoMessage,
                    function()
                        local m, e = self.dict_mgr:fetchOfficialManifest({
                            force_refresh = opts.force_refresh == true,
                            tmp_path = tmp_path,
                            pid_file = pid_file,
                        })
                        return { manifest = m, err = e }
                    end,
                    self:t("Checking available dictionaries...")
                )
                if not completed then
                    if pid_file then
                        Downloader.killSubprocessChild(pid_file)
                    end
                    if tmp_path then
                        os.remove(tmp_path)
                    end
                    self.dict_mgr_fetch_err = "cancelled"
                    self:rebuildUI()
                    return
                end
                if tmp_path then
                    os.remove(tmp_path)
                end
                local manifest = type(payload) == "table" and payload.manifest or nil
                local err = type(payload) == "table" and payload.err or nil
                if manifest then
                    if self.dict_mgr.setCachedOfficialManifest then
                        self.dict_mgr:setCachedOfficialManifest(manifest)
                    end
                    self.dict_mgr_fetch_err = nil
                else
                    self.dict_mgr_fetch_err = err or "network_error"
                end
                self:rebuildUI()
            end)
        else
            local manifest, err = self.dict_mgr:fetchOfficialManifest({ force_refresh = opts.force_refresh == true })
            if manifest then
                self.dict_mgr_fetch_err = nil
            else
                self.dict_mgr_fetch_err = err or "network_error"
            end
            self:rebuildUI()
        end
    end

    self:runWithNetwork(doFetch, {
        on_offline = function(reason)
            self.dict_mgr_fetch_err = reason or "wifi_off"
            self:rebuildUI()
        end,
    })
end

function ZhDictWindow:showOfficialDownloadsDialog(manifest, fetch_err, opts)
    if manifest and self.dict_mgr and self.dict_mgr.setCachedOfficialManifest then
        self.dict_mgr:setCachedOfficialManifest(manifest)
    end
    self.dict_mgr_fetch_err = fetch_err
    self.view_mode = "dict_mgr"
    self.dict_mgr_tab = "official"
    self:rebuildUI()
end

local function isRareGlyphDictionary(item)
    if type(item) ~= "table" then
        return false
    end
    return item.id == "moedict-taigi"
        or item.id == "moedict-hakka"
        or item.dataset == "taigi"
        or item.dataset == "hakka"
end

function ZhDictWindow:openOfficialDictConfirm(item, opts)
    opts = opts or {}
    local locale = self:getActiveLocaleKey()
    local title = self.dict_mgr.localizedManifestField(item.title_i18n, locale, item.bookname)
    local summary = self.dict_mgr.localizedManifestField(item.summary_i18n, locale, "")
    local size_str = (item.zip_size_bytes and item.zip_size_bytes > 0)
        and self.dict_mgr.formatSize(item.zip_size_bytes) or ""

    local header
    local ok_label
    if item.status == "update_available" then
        header = string.format(self:t('Update "%s"?'), title)
        ok_label = self:t("Update now")
    elseif item.status == "installed" then
        header = string.format(self:t('Re-download "%s"?'), title)
        ok_label = self:t("Re-download")
    else
        header = string.format(self:t('Download "%s"?'), title)
        ok_label = self:t("Download now")
    end

    local lines = { header, "" }
    if summary ~= "" then
        lines[#lines + 1] = summary
    end
    if item.wordcount and item.wordcount > 0 then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("Entries"), tostring(item.wordcount))
    end
    if size_str ~= "" then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("Download size"), size_str)
    end
    if item.status == "update_available" and item.installed_version and item.installed_version ~= "" then
        lines[#lines + 1] = string.format(
            self:t("%s: %s → %s"),
            self:t("Data version"),
            item.installed_version,
            item.version or ""
        )
    elseif item.version and item.version ~= "" then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("Data version"), item.version)
    end
    if item.license and item.license ~= "" then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("License"), item.license)
    end
    local is_large_download = (tonumber(item.zip_size_bytes) or 0) >= (15 * 1024 * 1024)
    lines[#lines + 1] = ""
    if item.status == "update_available" then
        lines[#lines + 1] = self:t("Your existing dictionary is kept safely until the new version is verified.")
    else
        lines[#lines + 1] = self:t("Requires Wi-Fi to download. Works completely offline afterward.")
    end
    if is_large_download then
        lines[#lines + 1] = self:t("Large file: download and verification may take 1-2 minutes depending on Wi-Fi speed.")
    end
    local has_extb = (self.fonts and type(self.fonts.findSupplementaryCjkFont) == "function"
        and self.fonts.findSupplementaryCjkFont() ~= nil) or false
    if isRareGlyphDictionary(item) and not has_extb then
        lines[#lines + 1] = self:t("Tip: Hokkien/Hakka dictionaries use rare CJK Ext-B characters and Tâi-lô marks. If □ appears, switch body font in Settings or install an Ext-B fallback font (e.g. via TC Font Manager).")
    end

    if self:getNativePlatform() == "kobo" and type(item.kobo) == "table" then
        local kobo_status = self:getKoboNativeStatus()
        local is_active_kobo = kobo_status and kobo_status.installed
            and kobo_status.meta and kobo_status.meta.id == item.id
        local kobo_size = (item.kobo.zip_size_bytes and item.kobo.zip_size_bytes > 0)
            and self.dict_mgr.formatSize(item.kobo.zip_size_bytes) or ""
        local kobo_btn_text
        if is_active_kobo then
            kobo_btn_text = kobo_size ~= ""
                and string.format(self:t("Reinstall to Kobo native (%s)"), kobo_size)
                or self:t("Reinstall to Kobo native")
        else
            kobo_btn_text = kobo_size ~= ""
                and string.format(self:t("Set as Kobo native dictionary (%s)"), kobo_size)
                or self:t("Set as Kobo native dictionary")
        end

        local dlg
        local buttons = {
            { {
                text = table.concat(lines, "\n"),
                enabled = false,
                align = "left",
            } },
            { {
                text = ok_label .. " (KOReader)",
                callback = function()
                    UIManager:close(dlg)
                    self:startOfficialDictDownload(item, opts)
                end,
            } },
            { {
                text = kobo_btn_text,
                callback = function()
                    UIManager:close(dlg)
                    self:confirmInstallKoboNative(item, opts)
                end,
            } },
        }
        if is_active_kobo then
            buttons[#buttons + 1] = { {
                text = self:t("Remove Kobo native dictionary"),
                callback = function()
                    UIManager:close(dlg)
                    self:confirmRemoveKoboNative(opts)
                end,
            } }
        end
        buttons[#buttons + 1] = { {
            text = self:t("Cancel"),
            callback = function()
                UIManager:close(dlg)
                if opts.return_to_details then
                    self:openDictionaryPicker(true)
                else
                    self:openOfficialDownloads({ from_empty_home = opts.from_empty_home })
                end
            end,
        } }
        dlg = ButtonDialog:new{
            title = title,
            buttons = buttons,
        }
        UIManager:show(dlg)
        return
    end

    self:showConfirm{
        text = table.concat(lines, "\n"),
        ok_text = ok_label,
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            self:startOfficialDictDownload(item, opts)
        end,
        cancel_callback = function()
            if opts.return_to_details then
                self:openDictionaryPicker(true)
            else
                self:openOfficialDownloads({ from_empty_home = opts.from_empty_home })
            end
        end,
    }
end

function ZhDictWindow:startOfficialDictDownload(item, opts)
    opts = opts or {}
    local locale = self:getActiveLocaleKey()
    local title = self.dict_mgr.localizedManifestField(item.title_i18n, locale, item.bookname)

    local function finishDownload(ok, res)
        if self.dict_mgr and self.dict_mgr.cleanupDownloadTmp then
            self.dict_mgr:cleanupDownloadTmp()
        end
        if not ok then
            self:showInfo(self:formatDownloadError(res), 4)
            if not opts.return_to_details then
                self:openOfficialDownloads({ from_empty_home = opts.from_empty_home })
            end
            return
        end

        if self.backend then
            if self.backend.clearCache then
                self.backend:clearCache()
            end
            self.backend:listDictionaries(true)
        end
        self:refreshKoreaderDictionaries()
        self._dictionary_scan_cache = nil
        self._builtin_dict_names = nil
        self._moe_dict_names = nil
        self:rebuildUI()

        local done_msg = string.format(self:t('"%s" is ready to use offline!'), title)
        self:showConfirm{
            text = done_msg,
            ok_text = self:t("Start searching"),
            cancel_text = self:t("Download more"),
            ok_callback = function()
                self.view_mode = "home"
                self:rebuildUI()
            end,
            cancel_callback = function()
                self:openOfficialDownloads({ from_empty_home = opts.from_empty_home })
            end,
        }
    end

    local zip_size = tonumber(item.zip_size_bytes) or 0
    if zip_size > 0 and self.dict_mgr and self.dict_mgr.koreader_dict_dir then
        local installed_size = tonumber(item.installed_size_bytes)
        if not installed_size or installed_size <= 0 then
            installed_size = zip_size * 2
        end
        local need = zip_size + installed_size + (5 * 1024 * 1024)
        if not self:checkDiskSpace(self.dict_mgr.koreader_dict_dir, need) then
            return
        end
    end

    local function runDownload()
        local is_large = zip_size >= (15 * 1024 * 1024)
        local base_msg = string.format(
            self:t('Downloading "%s"...\nTap to cancel. Please keep Wi-Fi connected.'),
            title
        )
        if is_large then
            base_msg = base_msg .. "\n"
                .. self:t("Large file: download and verification may take 1-2 minutes depending on Wi-Fi speed.")
        end

        local ok_trap, Trapper = pcall(require, "ui/trapper")
        local ok_info, InfoMessage = pcall(require, "ui/widget/infomessage")
        local can_trap = ok_trap and Trapper and type(Trapper.wrap) == "function"
            and type(Trapper.dismissableRunInSubprocess) == "function"
        local has_stages = self.dict_mgr
            and type(self.dict_mgr.prepareOfficialDownload) == "function"
            and type(self.dict_mgr.downloadOfficialArchive) == "function"
            and type(self.dict_mgr.verifyOfficialArchive) == "function"
            and type(self.dict_mgr.extractAndInstallOfficialArchive) == "function"

        if can_trap and has_stages then
            Trapper:wrap(function()
                local ok_prep, session = self.dict_mgr:prepareOfficialDownload(item)
                if not ok_prep then
                    finishDownload(false, session)
                    return
                end

                local watch_spec = {
                    dl_tmp = session.zip_path,
                    status_file = session.status_file,
                    pid_file = session.pid_file,
                    total_bytes = zip_size,
                    get_file_size = self.dict_mgr.getFileSize and function(p)
                        return self.dict_mgr:getFileSize(p) or 0
                    end or nil,
                    t = function(s) return self:t(s) end,
                }

                local completed, payload = self:runDownloadSubprocess(Trapper, base_msg, watch_spec, function()
                    Downloader.writeStatusFile(session.status_file, "downloading")
                    local ok_dl, dl_res = self.dict_mgr:downloadOfficialArchive(session, {
                        pid_file = session.pid_file,
                    })
                    if not ok_dl then
                        return { ok = false, res = dl_res }
                    end

                    Downloader.writeStatusFile(session.status_file, "verifying")
                    local ok_v, v_err = self.dict_mgr:verifyOfficialArchive(session)
                    if not ok_v then
                        return { ok = false, res = v_err }
                    end

                    Downloader.writeStatusFile(session.status_file, "extracting")
                    local ok_i, i_res = self.dict_mgr:extractAndInstallOfficialArchive(session)
                    return { ok = ok_i == true, res = i_res }
                end)

                if not completed then
                    if type(self.dict_mgr.cleanupOfficialSession) == "function" then
                        self.dict_mgr:cleanupOfficialSession(session)
                    end
                    finishDownload(false, "cancelled")
                elseif type(payload) == "table" then
                    finishDownload(payload.ok, payload.res)
                else
                    if type(self.dict_mgr.cleanupOfficialSession) == "function" then
                        self.dict_mgr:cleanupOfficialSession(session)
                    end
                    finishDownload(false, "download_failed")
                end
            end)
        elseif can_trap and ok_info and InfoMessage then
            Trapper:wrap(function()
                collectgarbage("collect")
                local completed, payload = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local ok, res = self.dict_mgr:installOfficialDict(item)
                    return { ok = ok == true, res = res }
                end, base_msg)
                if not completed then
                    finishDownload(false, "cancelled")
                elseif type(payload) == "table" then
                    finishDownload(payload.ok, payload.res)
                else
                    finishDownload(false, "download_failed")
                end
            end)
        else
            local ok, res = self.dict_mgr:installOfficialDict(item)
            finishDownload(ok, res)
        end
    end

    self:runWithNetwork(runDownload)
end

function ZhDictWindow:openCuratedDictConfirm(item)
    if type(item) ~= "table" then
        return
    end
    local dir_label = item.dir_tag and self:t(item.dir_tag) or ""
    local info_lines = {
        string.format(self:t('Download "%s"?'), item.name or ""),
        "",
    }
    if dir_label ~= "" then
        info_lines[#info_lines + 1] = dir_label
    end
    if item.entries and item.entries > 0 then
        info_lines[#info_lines + 1] = string.format(self:t("%s: %s"), self:t("Entries"), tostring(item.entries))
    end
    if item.license and item.license ~= "" then
        info_lines[#info_lines + 1] = string.format(self:t("%s: %s"), self:t("License"), item.license)
    end
    info_lines[#info_lines + 1] = ""
    local has_native_curated = self.dict_mgr
        and type(self.dict_mgr.prepareCuratedDownload) == "function"
        and type(self.dict_mgr.downloadCuratedArchive) == "function"
        and type(self.dict_mgr.extractAndInstallCuratedArchive) == "function"
    if has_native_curated then
        info_lines[#info_lines + 1] = self:t("Requires Wi-Fi to download. Works completely offline afterward.")
    else
        info_lines[#info_lines + 1] = self:t("Downloads via KOReader into koreader/data/dict/ (Wi-Fi required). After downloading, tap Refresh in Manage Dictionaries.")
    end

    self:showConfirm{
        text = table.concat(info_lines, "\n"),
        ok_text = self:t("Download"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            self:startCuratedDictDownload(item)
        end,
    }
end

function ZhDictWindow:startCuratedDictDownload(item)
    if type(item) ~= "table" or type(item.raw) ~= "table" then
        return
    end
    local title = item.name or item.raw.name or ""

    local function finishDownload(ok, res)
        if self.dict_mgr and self.dict_mgr.cleanupDownloadTmp then
            self.dict_mgr:cleanupDownloadTmp()
        end
        if not ok then
            self:showInfo(self:formatDownloadError(res), 4)
            return
        end
        self:rememberCatalogAlias(item.raw, res)
        if self.backend then
            if self.backend.clearCache then
                self.backend:clearCache()
            end
            self.backend:listDictionaries(true)
        end
        self:refreshKoreaderDictionaries()
        self._dictionary_scan_cache = nil
        self._builtin_dict_names = nil
        self._moe_dict_names = nil
        self:rebuildUI()

        self:showConfirm{
            text = string.format(self:t('"%s" is ready to use offline!'), title),
            ok_text = self:t("Start searching"),
            cancel_text = self:t("Download more"),
            ok_callback = function()
                self.view_mode = "home"
                self:rebuildUI()
            end,
            cancel_callback = function()
                self:openCuratedDownloads(self.dict_mgr_curated_cat, self.dict_mgr_curated_page)
            end,
        }
    end

    local function startDownload()
        self:rememberCatalogAlias(item.raw)

        local ok_trap, Trapper = pcall(require, "ui/trapper")
        local can_trap = ok_trap and Trapper and type(Trapper.wrap) == "function"
            and type(Trapper.dismissableRunInSubprocess) == "function"
        local has_native = self.dict_mgr
            and type(self.dict_mgr.prepareCuratedDownload) == "function"
            and type(self.dict_mgr.downloadCuratedArchive) == "function"
            and type(self.dict_mgr.extractAndInstallCuratedArchive) == "function"

        if can_trap and has_native then
            Trapper:wrap(function()
                local ok_prep, session = self.dict_mgr:prepareCuratedDownload(item.raw)
                if not ok_prep then
                    finishDownload(false, session)
                    return
                end

                local base_msg = string.format(
                    self:t('Downloading "%s"...\nTap to cancel. Please keep Wi-Fi connected.'),
                    title
                )
                local watch_spec = {
                    dl_tmp = session.archive_path,
                    status_file = session.status_file,
                    pid_file = session.pid_file,
                    total_size_path = session.total_size_path,
                    get_file_size = self.dict_mgr.getFileSize and function(p)
                        return self.dict_mgr:getFileSize(p) or 0
                    end or nil,
                    get_total_bytes = (type(self.dict_mgr.readNumberFile) == "function") and function()
                        return self.dict_mgr:readNumberFile(session.total_size_path) or 0
                    end or nil,
                    t = function(s) return self:t(s) end,
                }

                local completed, payload = self:runDownloadSubprocess(Trapper, base_msg, watch_spec, function()
                    Downloader.writeStatusFile(session.status_file, "downloading")
                    local ok_dl, dl_res = self.dict_mgr:downloadCuratedArchive(session, {
                        pid_file = session.pid_file,
                    })
                    if not ok_dl then
                        return { ok = false, res = dl_res }
                    end

                    Downloader.writeStatusFile(session.status_file, "extracting")
                    local ok_i, i_res = self.dict_mgr:extractAndInstallCuratedArchive(session)
                    return { ok = ok_i == true, res = i_res }
                end)

                if not completed then
                    if type(self.dict_mgr.cleanupOfficialSession) == "function" then
                        self.dict_mgr:cleanupOfficialSession(session)
                    end
                    finishDownload(false, "cancelled")
                elseif type(payload) == "table" then
                    finishDownload(payload.ok, payload.res)
                else
                    if type(self.dict_mgr.cleanupOfficialSession) == "function" then
                        self.dict_mgr:cleanupOfficialSession(session)
                    end
                    finishDownload(false, "download_failed")
                end
            end)
            return
        end

        local ok, err = self.dict_mgr.downloadCatalogDict(self.reader_dictionary, item.raw)
        if not ok then
            if err == "downloader_unavailable" then
                self:showInfo(self:t("KOReader downloader is unavailable in this view."), 4)
            else
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(err)), 4)
            end
        end
    end

    self:runWithNetwork(startDownload)
end

function ZhDictWindow:openCuratedDownloads(category, page)
    self:closeInlineKeyboard()
    if not self.dict_mgr or not self.dict_mgr.loadCuratedCatalog then
        self:showInfo(self:t("Catalog unavailable on this KOReader build."), 4)
        self:openDictionaryPicker()
        return
    end
    local cur_cat = (type(category) == "string" and category ~= "")
        and category or self:defaultCuratedCategory()
    local _, available = self.dict_mgr.loadCuratedCatalog(cur_cat, self.curated_catalog_override)
    if not available then
        self:showInfo(self:t("Catalog unavailable on this KOReader build."), 4)
        self:openDictionaryPicker()
        return
    end

    if self.view_mode ~= "dict_mgr" then
        self.dict_mgr_return_view = (self.view_mode == "result" and self.current_query) and "result" or "home"
    end
    self.view_mode = "dict_mgr"
    self.dict_mgr_tab = "curated"
    self.dict_mgr_curated_cat = cur_cat
    self.dict_mgr_curated_page = math.max(1, tonumber(page) or 1)
    self:rebuildUI()
end

function ZhDictWindow:openDeleteDictionaryMenu()
    if not self.dict_mgr then
        return
    end
    local scanned = self.dict_mgr:scan()
    local deletable = {}
    for i = 1, #scanned do
        local entry = scanned[i]
        if entry.deletable and not entry.is_builtin then
            deletable[#deletable + 1] = entry
        end
    end
    if #deletable == 0 then
        self:showInfo(self:t("No deletable external dictionaries found."), 3)
        self:openDictionaryPicker()
        return
    end

    local rows = {
        {
            {
                text = self:t("Tap a dictionary to delete it:"),
                enabled = false,
                font_size = math.min(self:getFontSizes().banner_px, 18),
            },
        },
    }
    local dlg
    for i = 1, #deletable do
        local entry = deletable[i]
        local tag = (entry.source == "copied_moedict") and self:t("KOReader copy") or "KOReader"
        local size_label = self.dict_mgr.formatSize(entry.size_bytes)
        if size_label ~= "" then
            tag = tag .. " · " .. size_label
        end
        rows[#rows + 1] = {
            {
                text = string.format(self:t("%s (%s)"), entry.name or "", tag),
                align = "left",
                callback = function()
                    UIManager:close(dlg)
                    self:confirmDeleteDictionary(entry)
                end,
            },
        }
    end
    dlg = ButtonDialog:new{
        title = self:t("Delete dictionary"),
        buttons = rows,
    }
    UIManager:show(dlg)
end

function ZhDictWindow:toggleDictionary(dict_name)
    local updated = {}
    for key, value in pairs(self.get_options().disabled_dicts or {}) do
        if value then
            updated[key] = true
        end
    end
    if updated[dict_name] then
        updated[dict_name] = nil
    else
        updated[dict_name] = true
        if self.get_options().active_dict == dict_name then
            self.set_option("active_dict", nil)
        end
    end
    self.set_option("disabled_dicts", updated)
    if self.current_query then
        self:performLookup(self.current_query, self.last_exact, { push_stack = false })
    end
end

function ZhDictWindow:openDictionaryDetails(dict_name, builtin_entry, external_entry, disabled)
    local details
    local display_name = self:catalogAliasFor(dict_name) or self:displayDictionaryName(dict_name)
    disabled = disabled or self.get_options().disabled_dicts or {}
    local is_on = not disabled[dict_name]
    local detail = {
        display_name,
        "",
        (is_on and self:t("In use")) or self:t("Paused"),
    }
    local entry = builtin_entry or external_entry
    local native_platform = self:getNativePlatform()
    local android_target = (native_platform == "android") and self:getAndroidNativeTarget() or nil
    local has_android_native = (android_target and android_target.dir and entry
        and self.dict_mgr.hasNativeAndroidExport
        and self.dict_mgr:hasNativeAndroidExport(entry, android_target.dir)) or false
    if entry then
        if entry.wordcount then
            detail[#detail + 1] = self.dict_mgr.formatEntryCount(entry.wordcount) .. self:t(" entries")
        end
        if entry.size_bytes then
            detail[#detail + 1] = self:t("Size") .. "："
                .. self.dict_mgr.formatSize(entry.size_bytes)
        end
        detail[#detail + 1] = (builtin_entry and self:t("Built-in"))
            or self:t("KOReader")
        if has_android_native then
            detail[#detail + 1] = string.format(
                self:t("Native reader: Exported (%s)"),
                self:androidPresetLabel(android_target.preset)
            )
        end
    end
    local buttons = {
        { {
            text = table.concat(detail, "\n"),
            enabled = false,
            align = "left",
        } },
        { {
            text = is_on and self:t("Pause dictionary") or self:t("Use dictionary"),
            callback = function()
                UIManager:close(details)
                self:toggleDictionary(dict_name)
                self:openDictionaryPicker(true)
            end,
        } },
    }
    if native_platform == "android" and entry and android_target then
        buttons[#buttons + 1] = { {
            text = has_android_native
                and self:t("Update reader native copy")
                or self:t("Export to reader native dictionary"),
            callback = function()
                UIManager:close(details)
                self:confirmExportToNativeAndroid(entry)
            end,
        } }
        if has_android_native then
            buttons[#buttons + 1] = { {
                text = self:t("Remove reader native copy"),
                callback = function()
                    UIManager:close(details)
                    self:confirmRemoveNativeAndroid(entry)
                end,
            } }
        end
    end
    if builtin_entry then
        local copied = self.dict_mgr.hasCopiedBundled
            and self.dict_mgr:hasCopiedBundled(builtin_entry)
        buttons[#buttons + 1] = { {
            text = copied
                and string.format(self:t('Remove KOReader copy of "%s"'), builtin_entry.name)
                or self:t("Add to KOReader"),
            callback = function()
                UIManager:close(details)
                if copied then
                    self:confirmRemoveCopiedBundledDictionary(builtin_entry)
                else
                    self:confirmCopyBundledDictionary(builtin_entry)
                end
            end,
        } }
    elseif external_entry then
        local cached_update = self.dict_mgr and self.dict_mgr.findCachedUpdateForEntry
            and self.dict_mgr:findCachedUpdateForEntry(external_entry) or nil
        if cached_update then
            buttons[#buttons + 1] = { {
                text = string.format(self:t("Update dictionary (%s)"), cached_update.version or ""),
                callback = function()
                    UIManager:close(details)
                    self:openOfficialDictConfirm(cached_update, { return_to_details = true })
                end,
            } }
        end
        buttons[#buttons + 1] = { {
            text = self:t("Delete external dictionary"),
            callback = function()
                UIManager:close(details)
                self:confirmDeleteDictionary(external_entry)
            end,
        } }
    end
    buttons[#buttons + 1] = { {
        text = self:t("Back"),
        callback = function()
            UIManager:close(details)
            self:openDictionaryPicker(true)
        end,
    } }
    details = ButtonDialog:new{
        title = display_name,
        buttons = buttons,
    }
    UIManager:show(details)
end

function ZhDictWindow:openDictionaryPicker(skip_refresh)
    self:closeInlineKeyboard()
    if not skip_refresh then
        self._builtin_dict_names = nil
        self._moe_dict_names = nil
        self._dictionary_scan_cache = nil
    end
    if self.view_mode ~= "dict_mgr" then
        self.dict_mgr_return_view = (self.view_mode == "result" and self.current_query) and "result" or "home"
        self.dict_mgr_page = 1
    end
    self.view_mode = "dict_mgr"
    self.dict_mgr_tab = "installed"
    self:rebuildUI()
end

function ZhDictWindow:openDictionaryMoreMenu(deletable_entries, disabled)
    local dialog
    local rows = {
        { {
            text = self:t("Refresh dictionary list"),
            callback = function()
                UIManager:close(dialog)
                self.backend:listDictionaries(true)
                self:refreshKoreaderDictionaries()
                self:openDictionaryPicker()
            end,
        } },
        { {
            text = self:t("Enable all dictionaries"),
            enabled = countDisabledDicts(disabled) > 0,
            callback = function()
                UIManager:close(dialog)
                self.set_option("disabled_dicts", {})
                self:openDictionaryPicker(true)
            end,
        } },
    }
    local native_platform = self:getNativePlatform()
    if native_platform == "android" then
        rows[#rows + 1] = { {
            text = self:t("Native reader dictionary settings"),
            callback = function()
                UIManager:close(dialog)
                self:openAndroidNativeSettingsDialog()
            end,
        } }
    elseif native_platform == "kobo" then
        rows[#rows + 1] = { {
            text = self:t("Kobo native dictionary settings"),
            callback = function()
                UIManager:close(dialog)
                self:openKoboNativeSettingsDialog()
            end,
        } }
    end
    rows[#rows + 1] = { {
        text = self:t("Data and license"),
        callback = function()
            UIManager:close(dialog)
            self:openDataLicensePage()
        end,
    } }
    if #deletable_entries > 0 then
        rows[#rows + 1] = { {
            text = self:t("Delete external dictionary"),
            callback = function()
                UIManager:close(dialog)
                self:openDeleteDictionaryMenu()
            end,
        } }
    end
    dialog = ButtonDialog:new{
        title = self:t("More"),
        buttons = rows,
    }
    UIManager:show(dialog)
end

function ZhDictWindow:collectDictManagerData()
    if self._render_dict_mgr_data then
        return self._render_dict_mgr_data
    end
    local dicts = self.backend and self.backend:listDictionaries(false) or {}
    local opts = self.get_options and self.get_options() or {}
    local disabled = opts.disabled_dicts or {}
    local builtin_by_name = {}
    local builtin_entries = {}
    local external_by_name = {}
    local deletable_entries = {}
    if self.dict_mgr and self.dict_mgr.scan then
        local scanned = self:getScannedDicts()
        for i = 1, #scanned do
            local entry = scanned[i]
            if entry.is_builtin then
                builtin_by_name[entry.name] = entry
                builtin_entries[#builtin_entries + 1] = entry
            elseif not external_by_name[entry.name] then
                external_by_name[entry.name] = entry
            end
            if entry.deletable and not entry.is_builtin then
                deletable_entries[#deletable_entries + 1] = entry
            end
        end
    end
    local result = {
        dicts = dicts,
        disabled = disabled,
        builtin_by_name = builtin_by_name,
        builtin_entries = builtin_entries,
        external_by_name = external_by_name,
        deletable_entries = deletable_entries,
    }
    if self._in_rebuild_ui then
        self._render_dict_mgr_data = result
    end
    return result
end

function ZhDictWindow:dictManagerInstalledPerPage()
    local sizes = self:getFontSizes()
    local screen_h = Screen:getHeight()
    local chrome_h = Screen:scaleBySize(250)
    local meta_px = math.max(14, sizes.banner_px - 2)
    local slot_h = Screen:scaleBySize(sizes.ui_px + meta_px + 62)
    return math.max(3, math.min(6, math.floor(math.max(slot_h * 3, screen_h - chrome_h) / slot_h)))
end

local function officialLayoutKey(self, sizes, has_kobo_line)
    local opts = self.get_options and self.get_options() or {}
    return table.concat({
        tostring(Screen:getWidth()),
        "x",
        tostring(Screen:getHeight()),
        ":",
        tostring(sizes.ui_px),
        ":",
        tostring(has_kobo_line == true),
        ":",
        tostring(opts.ui_font or ""),
    })
end

function ZhDictWindow:dictManagerOfficialPerPage()
    local sizes = self:getFontSizes()
    local screen_h = Screen:getHeight()
    local has_kobo_line = (self:getNativePlatform() == "kobo")
    local cache_key = officialLayoutKey(self, sizes, has_kobo_line)
    local measured = self._official_measured_per_page
    if type(measured) == "table" and measured.key == cache_key
        and type(measured.count) == "number" and measured.count >= 1 then
        return measured.count
    end
    local title_px = math.max(14, sizes.ui_px - 2)
    local summary_px = math.max(12, sizes.banner_px - 3)
    local meta_px = math.max(12, sizes.banner_px - 3)
    local chrome_h = Screen:scaleBySize(has_kobo_line and 254 or 230)
    local slot_h = Screen:scaleBySize(math.ceil((title_px + summary_px + meta_px) * 1.35) + 16)
    return math.max(3, math.min(6, math.floor(math.max(slot_h * 3, screen_h - chrome_h) / slot_h)))
end

function ZhDictWindow:dictManagerCuratedPerPage()
    local sizes = self:getFontSizes()
    local screen_h = Screen:getHeight()
    local chrome_h = Screen:scaleBySize(274)
    local meta_px = math.max(13, sizes.banner_px - 2)
    local slot_h = Screen:scaleBySize(sizes.ui_px + meta_px + 54)
    return math.max(3, math.min(6, math.floor(math.max(slot_h * 3, screen_h - chrome_h) / slot_h)))
end

function ZhDictWindow:buildDictManagerBody(content_w, body_h)
    local sizes = self:getFontSizes()
    local ui_face_name = self:getUiFaceName()
    local theme = self:getTheme()
    local outer_pad = Screen:scaleBySize(16)
    local inner_w = math.max(180, content_w - outer_pad * 2)
    local data = self:collectDictManagerData()
    local dicts = data.dicts
    local disabled = data.disabled
    local can_official = self.dict_mgr and self.dict_mgr.fetchOfficialManifest ~= nil
    local can_curated = self.dict_mgr and self.dict_mgr.loadCuratedCatalog ~= nil
    local is_zh = self:isChineseLocale()

    local active_tab = self.dict_mgr_tab or "installed"
    if active_tab == "official" and not can_official then
        active_tab = can_curated and "curated" or "installed"
    elseif active_tab == "curated" and not can_curated then
        active_tab = can_official and "official" or "installed"
    end
    self.dict_mgr_tab = active_tab

    local state_snapshot = {
        tab = active_tab,
        tabs = {},
        tab_order = {},
        installed_cards = {},
        installed_page = self.dict_mgr_page,
        installed_total_pages = 1,
        official_cards = {},
        official_page = self.dict_mgr_official_page or 1,
        official_total_pages = 1,
        curated_cards = {},
        curated_filters = {},
        curated_category = self.dict_mgr_curated_cat,
        curated_page = self.dict_mgr_curated_page,
        curated_total_pages = 1,
        retry_callback = nil,
        add_more_callback = nil,
        more_langs_callback = nil,
    }

    local switch_to_installed = function()
        self.dict_mgr_tab = "installed"
        self:rebuildUI()
    end
    local switch_to_official = function()
        if can_official then
            self:openOfficialDownloads()
        else
            self:openCuratedDownloads("all", 1)
        end
    end
    local switch_to_curated = function()
        self:openCuratedDownloads(self.dict_mgr_curated_cat or self:defaultCuratedCategory(), 1)
    end
    local primary_dl_cb = (is_zh and can_official) and switch_to_official or switch_to_curated
    local secondary_dl_cb = (is_zh and can_official) and switch_to_curated or switch_to_official

    local tab_specs = {
        {
            key = "installed",
            label = string.format(self:t("Installed (%d)"), #dicts),
            active = (active_tab == "installed"),
            callback = switch_to_installed,
        },
    }
    if can_official and can_curated then
        local official_spec = {
            key = "official",
            label = self:t("Chinese (MOE)"),
            active = (active_tab == "official"),
            callback = switch_to_official,
        }
        local curated_spec = {
            key = "curated",
            label = self:t("Multilingual"),
            active = (active_tab == "curated"),
            callback = switch_to_curated,
        }
        if is_zh then
            tab_specs[#tab_specs + 1] = official_spec
            tab_specs[#tab_specs + 1] = curated_spec
        else
            tab_specs[#tab_specs + 1] = curated_spec
            tab_specs[#tab_specs + 1] = official_spec
        end
    elseif can_official then
        tab_specs[#tab_specs + 1] = {
            key = "official",
            label = self:t("Official Chinese"),
            active = (active_tab == "official"),
            callback = switch_to_official,
        }
    elseif can_curated then
        tab_specs[#tab_specs + 1] = {
            key = "curated",
            label = self:t("Download curated dictionaries"),
            active = (active_tab == "curated"),
            callback = switch_to_curated,
        }
    end

    for i = 1, #tab_specs do
        local spec = tab_specs[i]
        state_snapshot.tabs[spec.key] = { text = spec.label, active = spec.active, callback = spec.callback }
        state_snapshot.tab_order[i] = spec.key
    end
    local seg_bar = self:buildSegmentedBar(inner_w, tab_specs, sizes, ui_face_name)

    local is_official_tab = (active_tab == "official")
    local items = {
        align = "left",
        VerticalSpan:new{ width = Screen:scaleBySize(is_official_tab and 6 or 12) },
        seg_bar,
        VerticalSpan:new{ width = Screen:scaleBySize(is_official_tab and 6 or 12) },
    }

    local function buildPillButton(text, opts_pill, cb)
        return self:buildChoicePill(text, opts_pill, sizes, ui_face_name, cb)
    end

    if active_tab == "installed" then
        if #dicts == 0 then
            local card_inner_w = math.max(140, inner_w - Screen:scaleBySize(40))
            local cta_w = math.max(Screen:scaleBySize(200), math.floor(card_inner_w * 0.88))
            local cta_border = Screen:scaleBySize(2)
            local cta_pad_h = Screen:scaleBySize(8)
            local cta_inner_w = math.max(80, cta_w - (cta_border + cta_pad_h) * 2)
            local primary_is_official = is_zh and can_official
            local cta_btn = makeButtonTransparent(Button:new{
                text = primary_is_official
                    and self:t("Download official Chinese dictionaries")
                    or self:t("Browse dictionaries"),
                text_font_face = ui_face_name,
                text_font_size = sizes.ui_px,
                text_font_bold = true,
                width = cta_inner_w,
                max_width = math.max(60, cta_inner_w - Screen:scaleBySize(32)),
                bordersize = 0,
                padding_v = Screen:scaleBySize(12),
                padding_h = Screen:scaleBySize(8),
                margin = 0,
                show_parent = self,
                callback = primary_dl_cb,
            })
            if cta_btn.label_container and cta_btn.label_widget then
                local ok_ic, dl_icon = pcall(function()
                    return IconWidget:new{
                        icon = "plus",
                        width = Screen:scaleBySize(20),
                        height = Screen:scaleBySize(20),
                        alpha = true,
                    }
                end)
                if ok_ic and dl_icon then
                    cta_btn.label_container[1] = HorizontalGroup:new{
                        align = "center",
                        dl_icon,
                        HorizontalSpan:new{ width = Screen:scaleBySize(8) },
                        cta_btn.label_widget,
                    }
                end
            end
            local cta_card = FrameContainer:new{
                width = cta_w,
                radius = Screen:scaleBySize(14),
                bordersize = cta_border,
                color = theme.cta_border,
                background = theme.cta_bg,
                padding_top = Screen:scaleBySize(3),
                padding_bottom = Screen:scaleBySize(3),
                padding_left = cta_pad_h,
                padding_right = cta_pad_h,
                margin = 0,
                cta_btn,
            }
            state_snapshot.add_more_callback = primary_dl_cb
            state_snapshot.more_langs_callback = secondary_dl_cb

            local secondary_label = primary_is_official and self:t("More Languages") or self:t("Chinese (MOE)")
            local more_pill = buildPillButton(secondary_label, {
                width = math.min(Screen:scaleBySize(180), math.floor(card_inner_w * 0.55)),
                bordersize = 1, -- unscaled_size_check: ignore
                color = Blitbuffer.COLOR_GRAY,
            }, secondary_dl_cb)

            local empty_title = (#data.builtin_entries > 0)
                and self:t("Bundled dictionaries are available; rescan to load them.")
                or self:t("No dictionaries installed yet")
            local empty_body = VerticalGroup:new{
                align = "center",
                TextBoxWidget:new{
                    text = empty_title,
                    face = self:getUiFace(math.min(sizes.ui_px + 2, 24)),
                    bold = true,
                    width = card_inner_w,
                    alignment = "center",
                },
                VerticalSpan:new{ width = Screen:scaleBySize(10) },
                TextBoxWidget:new{
                    text = self:t("Download free MOE Chinese dictionaries or other languages to search completely offline."),
                    face = self:getUiFace(math.max(15, sizes.banner_px - 1)),
                    fgcolor = COLOR_TEXT_MUTED,
                    width = card_inner_w,
                    alignment = "center",
                },
                VerticalSpan:new{ width = Screen:scaleBySize(20) },
                cta_card,
                VerticalSpan:new{ width = Screen:scaleBySize(12) },
                more_pill,
            }
            items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(16) }
            items[#items + 1] = makeCard(empty_body, inner_w, {
                radius = 14, -- unscaled_size_check: ignore
                bordersize = 1, -- unscaled_size_check: ignore
                color = Blitbuffer.COLOR_GRAY,
                padding = 20, -- unscaled_size_check: ignore
            })
        else
            local per_page = self:dictManagerInstalledPerPage()
            local total_pages = math.max(1, math.ceil(#dicts / per_page))
            if self.dict_mgr_page > total_pages then self.dict_mgr_page = total_pages end
            if self.dict_mgr_page < 1 then self.dict_mgr_page = 1 end
            state_snapshot.installed_page = self.dict_mgr_page
            state_snapshot.installed_total_pages = total_pages

            local helper_text = self:t("Tap a status pill to toggle, or tap a dictionary for details.")
            if total_pages > 1 then
                helper_text = helper_text .. string.format(" (%d / %d)", self.dict_mgr_page, total_pages)
            end
            items[#items + 1] = TextWidget:new{
                text = helper_text,
                face = self:getUiFace(math.max(13, sizes.banner_px - 3)),
                fgcolor = COLOR_TEXT_MUTED,
                max_width = inner_w,
            }
            items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(8) }

            local start_idx = (self.dict_mgr_page - 1) * per_page + 1
            local end_idx = math.min(#dicts, start_idx + per_page - 1)
            local card_pad_h = Screen:scaleBySize(14)
            local card_inner_w = math.max(140, inner_w - card_pad_h * 2 - Screen:scaleBySize(2))
            local pill_w = math.min(Screen:scaleBySize(118), math.floor(card_inner_w * 0.30))
            local gap_w = Screen:scaleBySize(10)
            local left_w = math.max(80, card_inner_w - pill_w - gap_w)

            local native_platform = self:getNativePlatform()
            local android_target = (native_platform == "android") and self:getAndroidNativeTarget() or nil
            for i = start_idx, end_idx do
                local dict_name = dicts[i]
                local is_on = not disabled[dict_name]
                local builtin_entry = data.builtin_by_name[dict_name]
                local ext_entry = data.external_by_name[dict_name]
                local primary_entry = builtin_entry or ext_entry
                local display_name = self:catalogAliasFor(dict_name, self._dictionary_scan_cache)
                    or self:displayDictionaryName(dict_name)

                local meta_parts = {}
                if primary_entry and primary_entry.wordcount and primary_entry.wordcount > 0
                    and self.dict_mgr and self.dict_mgr.formatEntryCount then
                    meta_parts[#meta_parts + 1] = self.dict_mgr.formatEntryCount(primary_entry.wordcount) .. self:t(" entries")
                end
                if primary_entry and primary_entry.size_bytes and primary_entry.size_bytes > 0
                    and self.dict_mgr and self.dict_mgr.formatSize then
                    meta_parts[#meta_parts + 1] = self.dict_mgr.formatSize(primary_entry.size_bytes)
                end
                if builtin_entry and not ext_entry then
                    meta_parts[#meta_parts + 1] = self:t("Built-in")
                elseif ext_entry then
                    meta_parts[#meta_parts + 1] = self:t("KOReader")
                end
                if android_target and android_target.dir and primary_entry
                    and self.dict_mgr and self.dict_mgr.hasNativeAndroidExport
                    and self.dict_mgr:hasNativeAndroidExport(primary_entry, android_target.dir) then
                    meta_parts[#meta_parts + 1] = self:t("Native")
                end
                local cached_upd = ext_entry and self.dict_mgr and self.dict_mgr.findCachedUpdateForEntry
                    and self.dict_mgr:findCachedUpdateForEntry(ext_entry) or nil
                if cached_upd then
                    meta_parts[#meta_parts + 1] = "★ " .. self:t("Update available")
                end

                local open_details = function()
                    self:openDictionaryDetails(dict_name, builtin_entry, ext_entry, disabled)
                end
                local toggle_cb = function()
                    self:toggleDictionary(dict_name)
                    self:rebuildUI()
                end

                local left_group = FrameContainer:new{
                    width = left_w,
                    bordersize = 0,
                    padding = 0,
                    margin = 0,
                    background = nil,
                    VerticalGroup:new{
                        align = "left",
                        TextWidget:new{
                            text = display_name,
                            face = self:getUiFace(sizes.ui_px),
                            bold = is_on,
                            fgcolor = is_on and Blitbuffer.COLOR_BLACK or COLOR_TEXT_MUTED,
                            max_width = left_w,
                        },
                        VerticalSpan:new{ width = Screen:scaleBySize(4) },
                        TextWidget:new{
                            text = table.concat(meta_parts, " · "),
                            face = self:getUiFace(math.max(14, sizes.banner_px - 2)),
                            fgcolor = COLOR_TEXT_MUTED,
                            max_width = left_w,
                        },
                    },
                }
                local left_tap = TappableBox:new{
                    left_group,
                    on_tap = open_details,
                    on_hold = open_details,
                }

                local status_pill = buildPillButton(
                    is_on and ("✓ " .. self:t("In use")) or self:t("Paused"),
                    is_on and {
                        width = pill_w,
                        bordersize = 2, -- unscaled_size_check: ignore
                        color = theme.success_border,
                        background = theme.success_bg,
                        bold = true,
                    } or {
                        width = pill_w,
                        bordersize = 1, -- unscaled_size_check: ignore
                        color = Blitbuffer.COLOR_GRAY,
                        background = Blitbuffer.COLOR_LIGHT_GRAY,
                        bold = false,
                    },
                    toggle_cb
                )

                local card_row = HorizontalGroup:new{
                    align = "center",
                    left_tap,
                    HorizontalSpan:new{ width = gap_w },
                    status_pill,
                }
                local card = makeCard(card_row, inner_w, {
                    radius = 12, -- unscaled_size_check: ignore
                    bordersize = 1, -- unscaled_size_check: ignore
                    color = is_on and Blitbuffer.COLOR_DARK_GRAY or Blitbuffer.COLOR_LIGHT_GRAY,
                    padding_top = 9,
                    padding_bottom = 9,
                    padding_left = 14,
                    padding_right = 14,
                })
                items[#items + 1] = card
                items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(7) }

                state_snapshot.installed_cards[#state_snapshot.installed_cards + 1] = {
                    dict_name = dict_name,
                    display_name = display_name,
                    meta = table.concat(meta_parts, " · "),
                    is_on = is_on,
                    is_builtin = (builtin_entry ~= nil and ext_entry == nil),
                    tap_callback = open_details,
                    hold_callback = open_details,
                    toggle_callback = toggle_cb,
                }
            end

            if self.dict_mgr_page == total_pages and (end_idx - start_idx + 1) < per_page then
                local add_border = Screen:scaleBySize(1)
                local add_pad_h = Screen:scaleBySize(10)
                local add_inner_w = math.max(80, inner_w - (add_border + add_pad_h) * 2)
                local add_btn = makeButtonTransparent(Button:new{
                    text = self:t("Download more dictionaries"),
                    text_font_face = ui_face_name,
                    text_font_size = math.min(sizes.ui_px, 20),
                    width = add_inner_w,
                    max_width = math.max(80, add_inner_w - Screen:scaleBySize(32)),
                    bordersize = 0,
                    padding_v = Screen:scaleBySize(10),
                    padding_h = Screen:scaleBySize(8),
                    margin = 0,
                    show_parent = self,
                    callback = primary_dl_cb,
                })
                if add_btn.label_container and add_btn.label_widget then
                    local ok_ic, add_icon = pcall(function()
                        return IconWidget:new{
                            icon = "plus",
                            width = Screen:scaleBySize(18),
                            height = Screen:scaleBySize(18),
                            alpha = true,
                        }
                    end)
                    if ok_ic and add_icon then
                        add_btn.label_container[1] = HorizontalGroup:new{
                            align = "center",
                            add_icon,
                            HorizontalSpan:new{ width = Screen:scaleBySize(8) },
                            add_btn.label_widget,
                        }
                    end
                end
                state_snapshot.add_more_callback = primary_dl_cb
                items[#items + 1] = makeCard(add_btn, inner_w, {
                    radius = 12, -- unscaled_size_check: ignore
                    bordersize = 1, -- unscaled_size_check: ignore
                    color = Blitbuffer.COLOR_GRAY,
                    padding_top = 2,
                    padding_bottom = 2,
                    padding_left = 10,
                    padding_right = 10,
                })
            end
        end
    elseif active_tab == "official" then
        local manifest = self.dict_mgr and self.dict_mgr.getCachedOfficialManifest
            and self.dict_mgr:getCachedOfficialManifest() or nil
        local official_total_items = (manifest and type(manifest.dictionaries) == "table")
            and #manifest.dictionaries or 0
        local official_per_page = self:dictManagerOfficialPerPage()
        local official_total_pages = math.max(1, math.ceil(official_total_items / official_per_page))
        local official_cur_page = self.dict_mgr_official_page or 1
        if official_cur_page > official_total_pages then official_cur_page = official_total_pages end
        if official_cur_page < 1 then official_cur_page = 1 end
        self.dict_mgr_official_page = official_cur_page
        state_snapshot.official_page = official_cur_page
        state_snapshot.official_total_pages = official_total_pages

        local subtitle_text = self:t("Free MOE dictionaries · works offline after download")
        if official_total_pages > 1 then
            local check_w = math.min(Screen:scaleBySize(124), math.floor(inner_w * 0.34))
            local sub_gap = Screen:scaleBySize(8)
            local sub_w = math.max(80, inner_w - check_w - sub_gap)
            local check_cb = function()
                self:openOfficialDownloads({ force_refresh = true })
            end
            state_snapshot.check_updates_callback = check_cb
            items[#items + 1] = HorizontalGroup:new{
                align = "center",
                TextBoxWidget:new{
                    text = subtitle_text,
                    face = self:getUiFace(math.max(14, sizes.banner_px - 2)),
                    fgcolor = COLOR_TEXT_MUTED,
                    width = sub_w,
                    alignment = "left",
                },
                HorizontalSpan:new{ width = sub_gap },
                buildPillButton("↻ " .. self:t("Check for updates"), {
                    width = check_w,
                    bordersize = 1, -- unscaled_size_check: ignore
                    color = theme.border,
                    background = Blitbuffer.COLOR_WHITE,
                    bold = false,
                }, check_cb),
            }
        else
            items[#items + 1] = TextBoxWidget:new{
                text = subtitle_text,
                face = self:getUiFace(math.max(14, sizes.banner_px - 2)),
                fgcolor = COLOR_TEXT_MUTED,
                width = inner_w,
                alignment = "left",
            }
        end
        local kobo_status = (self:getNativePlatform() == "kobo") and self:getKoboNativeStatus() or nil
        if kobo_status then
            local kobo_line
            if kobo_status.installed and kobo_status.meta and kobo_status.meta.bookname then
                kobo_line = string.format(
                    self:t("Kobo native slot: %s (%s)"),
                    kobo_status.meta.bookname,
                    kobo_status.filename or ""
                )
            elseif kobo_status.installed then
                kobo_line = string.format(
                    self:t("Kobo native slot: Custom file (%s)"),
                    kobo_status.filename or ""
                )
            else
                kobo_line = self:t("Kobo native slot: Not set (tap a dictionary below to install)")
            end
            items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(4) }
            items[#items + 1] = TextBoxWidget:new{
                text = kobo_line,
                face = self:getUiFace(math.max(13, sizes.banner_px - 3)),
                fgcolor = COLOR_TEXT_MUTED,
                width = inner_w,
                alignment = "left",
            }
        end
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(4) }

        if not manifest then
            local card_inner_w = math.max(140, inner_w - Screen:scaleBySize(40))
            local msg
            if self.dict_mgr_fetch_err == "wifi_off" then
                msg = self:t("Wi-Fi is off. On Kobo, please turn on Wi-Fi in Kobo's home screen before opening KOReader, then tap Retry.")
            elseif self.dict_mgr_fetch_err == "cancelled" then
                msg = self:t("Update check cancelled. Tap Retry when you are ready.")
            elseif self.dict_mgr_fetch_err then
                msg = self:t("Could not load the dictionary list. Connect to Wi-Fi and tap Retry.")
            else
                msg = self:t("Checking available dictionaries...")
            end
            local retry_cb = function()
                self:openOfficialDownloads({ force_refresh = true })
            end
            local guide_cb = function()
                self:openDictGuide(true)
            end
            state_snapshot.retry_callback = retry_cb

            local btn_w = math.min(Screen:scaleBySize(150), math.floor((card_inner_w - Screen:scaleBySize(12)) / 2))
            local retry_btn = buildPillButton(self:t("Retry"), {
                width = btn_w,
                bordersize = 2, -- unscaled_size_check: ignore
                color = Blitbuffer.COLOR_BLACK,
                bold = true,
            }, retry_cb)
            local guide_btn = buildPillButton(self:t("Import guide"), {
                width = btn_w,
                bordersize = 1, -- unscaled_size_check: ignore
                color = Blitbuffer.COLOR_GRAY,
            }, guide_cb)

            local err_body = VerticalGroup:new{
                align = "center",
                TextBoxWidget:new{
                    text = msg,
                    face = self:getUiFace(sizes.ui_px),
                    fgcolor = COLOR_TEXT_MUTED,
                    width = card_inner_w,
                    alignment = "center",
                },
                VerticalSpan:new{ width = Screen:scaleBySize(18) },
                HorizontalGroup:new{
                    align = "center",
                    retry_btn,
                    HorizontalSpan:new{ width = Screen:scaleBySize(12) },
                    guide_btn,
                },
            }
            items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(14) }
            items[#items + 1] = makeCard(err_body, inner_w, {
                radius = 14, -- unscaled_size_check: ignore
                bordersize = 1, -- unscaled_size_check: ignore
                color = Blitbuffer.COLOR_GRAY,
                padding = 22, -- unscaled_size_check: ignore
            })
        else
            local locale = self:getActiveLocaleKey()
            local scanned = self:getScannedDicts()
            local reconciled = self.dict_mgr:reconcileOfficialManifest(manifest, scanned)
            local start_idx = (official_cur_page - 1) * official_per_page + 1
            local end_idx = math.min(#reconciled, start_idx + official_per_page - 1)

            local card_pad_h = Screen:scaleBySize(12)
            local card_inner_w = math.max(140, inner_w - card_pad_h * 2 - Screen:scaleBySize(2))
            local pill_w = math.min(Screen:scaleBySize(108), math.floor(card_inner_w * 0.27))
            local gap_w = Screen:scaleBySize(8)
            local left_w = math.max(80, card_inner_w - pill_w - gap_w)

            local title_px = math.max(14, sizes.ui_px - 2)
            local summary_px = math.max(12, sizes.banner_px - 3)
            local meta_px = math.max(12, sizes.banner_px - 3)
            local card_gap = Screen:scaleBySize(4)
            local safety_pad = Screen:scaleBySize(2)
            local used_h = 0
            for idx = 1, #items do
                local w = items[idx]
                if type(w) == "table" and type(w.getSize) == "function" then
                    local ok_sz, sz = pcall(function() return w:getSize() end)
                    if ok_sz and type(sz) == "table" and tonumber(sz.h) then
                        used_h = used_h + tonumber(sz.h)
                    end
                end
            end
            local rendered_count = 0
            local clipped = false

            for i = start_idx, end_idx do
                local item = reconciled[i]
                local title = self.dict_mgr.localizedManifestField(item.title_i18n, locale, item.bookname)
                local summary = self.dict_mgr.localizedManifestField(item.summary_i18n, locale, "")
                local title_line = (item.recommended and ("★ " .. title) or title)

                local meta_parts = {}
                if item.wordcount and item.wordcount > 0 and self.dict_mgr.formatEntryCount then
                    meta_parts[#meta_parts + 1] = self.dict_mgr.formatEntryCount(item.wordcount) .. self:t(" entries")
                end
                if item.zip_size_bytes and item.zip_size_bytes > 0 and self.dict_mgr.formatSize then
                    meta_parts[#meta_parts + 1] = self.dict_mgr.formatSize(item.zip_size_bytes)
                end
                if item.status == "update_available" and item.version and item.version ~= "" then
                    meta_parts[#meta_parts + 1] = item.version
                end
                if kobo_status and kobo_status.installed
                    and kobo_status.meta and kobo_status.meta.id == item.id then
                    meta_parts[#meta_parts + 1] = self:t("Kobo native")
                end

                local open_confirm = function()
                    self:openOfficialDictConfirm(item, {})
                end

                local text_nodes = {
                    align = "left",
                    TextWidget:new{
                        text = title_line,
                        face = self:getUiFace(title_px),
                        bold = true,
                        fgcolor = Blitbuffer.COLOR_BLACK,
                        max_width = left_w,
                    },
                }
                if summary ~= "" then
                    text_nodes[#text_nodes + 1] = TextWidget:new{
                        text = summary,
                        face = self:getUiFace(summary_px),
                        fgcolor = COLOR_TEXT_MUTED,
                        max_width = left_w,
                    }
                end
                if #meta_parts > 0 then
                    text_nodes[#text_nodes + 1] = TextWidget:new{
                        text = table.concat(meta_parts, " · "),
                        face = self:getUiFace(meta_px),
                        fgcolor = COLOR_TEXT_MUTED,
                        max_width = left_w,
                    }
                end

                local left_tap = TappableBox:new{
                    FrameContainer:new{
                        width = left_w,
                        bordersize = 0,
                        padding = 0,
                        margin = 0,
                        background = nil,
                        VerticalGroup:new(text_nodes),
                    },
                    on_tap = open_confirm,
                    on_hold = open_confirm,
                }

                local pill_text, pill_opts
                if item.status == "update_available" then
                    pill_text = self:t("Update available")
                    pill_opts = {
                        width = pill_w,
                        bordersize = 2, -- unscaled_size_check: ignore
                        color = theme.accent_border,
                        background = theme.accent_bg,
                        bold = true,
                    }
                elseif item.status == "installed" then
                    pill_text = "✓ " .. self:t("Installed")
                    pill_opts = {
                        width = pill_w,
                        bordersize = 1, -- unscaled_size_check: ignore
                        color = theme.success_border,
                        background = theme.success_bg,
                        bold = false,
                    }
                else
                    pill_text = self:t("Download")
                    pill_opts = {
                        width = pill_w,
                        bordersize = 2, -- unscaled_size_check: ignore
                        color = theme.active_border,
                        background = theme.active_bg,
                        bold = true,
                    }
                end
                local action_pill = buildPillButton(pill_text, pill_opts, open_confirm)

                local card = makeCard(
                    HorizontalGroup:new{
                        align = "center",
                        left_tap,
                        HorizontalSpan:new{ width = gap_w },
                        action_pill,
                    },
                    inner_w,
                    {
                        radius = 12, -- unscaled_size_check: ignore
                        bordersize = 1, -- unscaled_size_check: ignore
                        color = (item.status == "installed") and Blitbuffer.COLOR_GRAY or Blitbuffer.COLOR_DARK_GRAY,
                        padding_top = 4,
                        padding_bottom = 4,
                        padding_left = 12,
                        padding_right = 12,
                    }
                )
                local card_h = 0
                local ok_csz, csz = pcall(function() return card:getSize() end)
                if ok_csz and type(csz) == "table" and tonumber(csz.h) then
                    card_h = tonumber(csz.h)
                end
                local needed_gap = (rendered_count > 0) and card_gap or 0
                if rendered_count > 0 and type(body_h) == "number" and body_h > 0 and card_h > 0
                    and (used_h + needed_gap + card_h + safety_pad) > body_h then
                    clipped = true
                    break
                end
                if rendered_count > 0 then
                    items[#items + 1] = VerticalSpan:new{ width = card_gap }
                    used_h = used_h + card_gap
                end
                items[#items + 1] = card
                used_h = used_h + card_h
                rendered_count = rendered_count + 1

                state_snapshot.official_cards[#state_snapshot.official_cards + 1] = {
                    id = item.id,
                    title = title_line,
                    summary = summary,
                    status = item.status,
                    pill_text = pill_text,
                    callback = open_confirm,
                }
            end
            if clipped and rendered_count > 0 then
                local cache_key = officialLayoutKey(self, sizes, kobo_status ~= nil)
                self._official_measured_per_page = { key = cache_key, count = rendered_count }
                state_snapshot.official_total_pages = math.max(1, math.ceil(#reconciled / rendered_count))
            end
        end
    elseif active_tab == "curated" then
        local cur_cat = self.dict_mgr_curated_cat or self:defaultCuratedCategory()
        self.dict_mgr_curated_cat = cur_cat
        local curated_items, available = self.dict_mgr.loadCuratedCatalog(cur_cat, self.curated_catalog_override)

        local filter_defs = {
            { key = "all", label = self:t("Filter: All") },
            { key = "zh", label = self:t("Filter: ZH") },
            { key = "en", label = self:t("Filter: EN") },
            { key = "ja_ko", label = self:t("Filter: JA/KO") },
        }
        local f_gap = Screen:scaleBySize(8)
        local f_pill_w = math.max(58, math.floor((inner_w - f_gap * (#filter_defs - 1)) / #filter_defs))
        local filter_row_items = { align = "center" }
        for i = 1, #filter_defs do
            local fd = filter_defs[i]
            local is_cur = (cur_cat == fd.key)
            local f_cb = function()
                self.dict_mgr_curated_cat = fd.key
                self.dict_mgr_curated_page = 1
                self:rebuildUI()
            end
            state_snapshot.curated_filters[i] = {
                key = fd.key,
                label = fd.label,
                active = is_cur,
                callback = f_cb,
            }
            if i > 1 then
                filter_row_items[#filter_row_items + 1] = HorizontalSpan:new{ width = f_gap }
            end
            filter_row_items[#filter_row_items + 1] = buildPillButton(
                is_cur and ("✓ " .. fd.label) or fd.label,
                is_cur and {
                    width = f_pill_w,
                    bordersize = 2, -- unscaled_size_check: ignore
                    color = theme.active_border,
                    background = theme.active_bg,
                    bold = true,
                } or {
                    width = f_pill_w,
                    bordersize = 1, -- unscaled_size_check: ignore
                    color = theme.border,
                    background = Blitbuffer.COLOR_WHITE,
                    bold = false,
                },
                f_cb
            )
        end
        items[#items + 1] = HorizontalGroup:new(filter_row_items)
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(10) }

        if not available or #curated_items == 0 then
            local card_inner_w = math.max(140, inner_w - Screen:scaleBySize(40))
            local empty_msg = (not available)
                and self:t("Catalog unavailable on this KOReader build.")
                or self:t("No matching dictionaries in this category.")
            items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(12) }
            items[#items + 1] = makeCard(
                TextBoxWidget:new{
                    text = empty_msg,
                    face = self:getUiFace(sizes.ui_px),
                    fgcolor = COLOR_TEXT_MUTED,
                    width = card_inner_w,
                    alignment = "center",
                },
                inner_w,
                { radius = 14, bordersize = 1, color = Blitbuffer.COLOR_GRAY, padding = 22 } -- unscaled_size_check: ignore
            )
        else
            local per_page = self:dictManagerCuratedPerPage()
            local total_pages = math.max(1, math.ceil(#curated_items / per_page))
            local cur_page = self.dict_mgr_curated_page or 1
            if cur_page > total_pages then cur_page = total_pages end
            if cur_page < 1 then cur_page = 1 end
            self.dict_mgr_curated_page = cur_page
            state_snapshot.curated_category = cur_cat
            state_snapshot.curated_page = cur_page
            state_snapshot.curated_total_pages = total_pages

            local helper_line = self:t("Curated from KOReader · More in Dictionary settings")
            items[#items + 1] = TextWidget:new{
                text = helper_line,
                face = self:getUiFace(math.max(13, sizes.banner_px - 3)),
                fgcolor = COLOR_TEXT_MUTED,
                max_width = inner_w,
            }
            items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(6) }

            -- Map installed names & aliases to mark already-installed catalog entries
            local installed_names = {}
            for i = 1, #dicts do
                local dname = dicts[i]
                installed_names[dname:lower()] = true
                local alias = self:catalogAliasFor(dname, self._dictionary_scan_cache)
                if type(alias) == "string" and alias ~= "" then
                    installed_names[alias:lower()] = true
                end
            end

            local start_idx = (cur_page - 1) * per_page + 1
            local end_idx = math.min(#curated_items, start_idx + per_page - 1)
            local card_pad_h = Screen:scaleBySize(14)
            local card_inner_w = math.max(140, inner_w - card_pad_h * 2 - Screen:scaleBySize(2))
            local pill_w = math.min(Screen:scaleBySize(112), math.floor(card_inner_w * 0.28))
            local gap_w = Screen:scaleBySize(10)
            local left_w = math.max(80, card_inner_w - pill_w - gap_w)

            for i = start_idx, end_idx do
                local item = curated_items[i]
                local dir_label = item.dir_tag and self:t(item.dir_tag) or ""
                local short_name = truncateUtf8(item.name or "", 38)
                local title_line = (item.recommended and ("★ " .. short_name) or short_name)
                local is_installed = installed_names[(item.name or ""):lower()] == true

                local meta_parts = {}
                if dir_label ~= "" then
                    meta_parts[#meta_parts + 1] = "[" .. dir_label .. "]"
                end
                if item.entries and item.entries > 0 and self.dict_mgr.formatEntryCount then
                    meta_parts[#meta_parts + 1] = self.dict_mgr.formatEntryCount(item.entries) .. self:t(" entries")
                end
                if item.license and item.license ~= "" then
                    meta_parts[#meta_parts + 1] = truncateUtf8(item.license, 22)
                end

                local open_confirm = function()
                    self:openCuratedDictConfirm(item)
                end

                local left_tap = TappableBox:new{
                    FrameContainer:new{
                        width = left_w,
                        bordersize = 0,
                        padding = 0,
                        margin = 0,
                        background = nil,
                        VerticalGroup:new{
                            align = "left",
                            TextWidget:new{
                                text = title_line,
                                face = self:getUiFace(sizes.ui_px),
                                bold = true,
                                fgcolor = Blitbuffer.COLOR_BLACK,
                                max_width = left_w,
                            },
                            VerticalSpan:new{ width = Screen:scaleBySize(3) },
                            TextWidget:new{
                                text = table.concat(meta_parts, " · "),
                                face = self:getUiFace(math.max(13, sizes.banner_px - 2)),
                                fgcolor = COLOR_TEXT_MUTED,
                                max_width = left_w,
                            },
                        },
                    },
                    on_tap = open_confirm,
                    on_hold = open_confirm,
                }

                local pill_text = is_installed and ("✓ " .. self:t("Installed")) or self:t("Download")
                local action_pill = buildPillButton(
                    pill_text,
                    is_installed and {
                        width = pill_w,
                        bordersize = 1, -- unscaled_size_check: ignore
                        color = theme.success_border,
                        background = theme.success_bg,
                        bold = false,
                    } or {
                        width = pill_w,
                        bordersize = 2, -- unscaled_size_check: ignore
                        color = theme.active_border,
                        background = theme.active_bg,
                        bold = true,
                    },
                    open_confirm
                )

                local card = makeCard(
                    HorizontalGroup:new{
                        align = "center",
                        left_tap,
                        HorizontalSpan:new{ width = gap_w },
                        action_pill,
                    },
                    inner_w,
                    {
                        radius = 12, -- unscaled_size_check: ignore
                        bordersize = 1, -- unscaled_size_check: ignore
                        color = is_installed and Blitbuffer.COLOR_GRAY or Blitbuffer.COLOR_DARK_GRAY,
                        padding_top = 6,
                        padding_bottom = 6,
                        padding_left = 14,
                        padding_right = 14,
                    }
                )
                items[#items + 1] = card
                items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(5) }

                state_snapshot.curated_cards[#state_snapshot.curated_cards + 1] = {
                    name = item.name,
                    title = title_line,
                    meta = table.concat(meta_parts, " · "),
                    recommended = item.recommended,
                    installed = is_installed,
                    pill_text = pill_text,
                    callback = open_confirm,
                }
            end
        end
    end

    self.last_dict_mgr_state = state_snapshot

    return FrameContainer:new{
        width = content_w,
        height = body_h,
        bordersize = 0,
        padding_top = 0,
        padding_bottom = 0,
        padding_left = outer_pad,
        padding_right = outer_pad,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new(items),
    }
end

function ZhDictWindow:buildDictListBody(content_w, body_h)
    local sizes = self:getFontSizes()
    local entries = self:buildDictEntries()
    if #entries == 0 then
        local card_w = math.max(180, math.floor(content_w * 0.88))
        local pad = Screen:scaleBySize(18)
        local text = table.concat({
            self:t("No dictionaries found"),
            "",
            self:t("No StarDict dictionaries found in data/dict."),
            "",
            self:t("StarDict dictionary path: koreader/data/dict/"),
        }, "\n")
        local box = TextBoxWidget:new{
            text = text,
            face = self:getUiFace(sizes.ui_px),
            width = math.max(100, card_w - pad * 2),
            alignment = "center",
        }
        return CenterContainer:new{
            dimen = Geom:new{ w = content_w, h = body_h },
            makeCard(box, card_w, { radius = 12, bordersize = 1, color = Blitbuffer.COLOR_GRAY, padding = 18 }), -- unscaled_size_check: ignore
        }
    end

    local opts = self.get_options()
    local active = (type(opts.active_dict) == "string" and opts.active_dict ~= "") and opts.active_dict or nil

    local approx_header_h = Screen:scaleBySize(64)
    local list_h = math.max(100, body_h - approx_header_h)
    local per_page = self:listRowsPerPage(list_h)
    local total_pages = math.max(1, math.ceil(#entries / per_page))
    if self.dict_page > total_pages then
        self.dict_page = total_pages
    end
    if self.dict_page < 1 then
        self.dict_page = 1
    end

    local header_title = self:t("Choose a dictionary")
    if total_pages > 1 then
        header_title = header_title .. string.format(" (%d / %d)", self.dict_page, total_pages)
    end
    local header = self:buildSectionHeader(content_w, header_title, self:t("Tap any dictionary to start typing right away"))

    local builtin_by_name = {}
    local external_by_name = {}
    if self.dict_mgr then
        local scanned = self:getScannedDicts()
        for i = 1, #scanned do
            local scanned_entry = scanned[i]
            if scanned_entry.is_builtin then
                builtin_by_name[scanned_entry.name] = scanned_entry
            elseif not external_by_name[scanned_entry.name] then
                external_by_name[scanned_entry.name] = scanned_entry
            end
        end
    end

    local outer_pad = Screen:scaleBySize(10)
    local card_w = math.max(100, content_w - outer_pad * 2)
    local card_border = Screen:scaleBySize(1)
    local table_w = math.max(80, card_w - (card_border + Screen:scaleBySize(4)) * 2)
    local start_idx = (self.dict_page - 1) * per_page + 1
    local end_idx = math.min(#entries, start_idx + per_page - 1)
    local rows = {}
    for i = start_idx, end_idx do
        local entry = entries[i]
        local is_active = (entry.dict_name == active)
        local display_label
        if is_active then
            display_label = "● " .. string.format(self:t("%s (%s)"), entry.label, self:t("In use"))
        elseif entry.dict_name == nil then
            display_label = "◆ " .. string.format(self:t("%s (%s)"), entry.label, self:t("All installed dictionaries"))
        else
            display_label = "○ " .. entry.label
        end
        local hold_cb = nil
        if entry.dict_name ~= nil then
            local ext_entry = external_by_name[entry.dict_name]
            local builtin_entry = builtin_by_name[entry.dict_name]
            hold_cb = function()
                self:openDictionaryDetails(
                    entry.dict_name,
                    builtin_entry,
                    ext_entry,
                    self.get_options().disabled_dicts or {}
                )
            end
        end
        rows[#rows + 1] = {
            {
                text = display_label,
                align = "left",
                callback = function()
                    self:selectDictionary(entry.dict_name, true)
                end,
                hold_callback = hold_cb,
            },
        }
    end

    applyButtonStyle(rows, sizes.ui_px, self:getUiFaceName())
    local table_widget = ButtonTable:new{
        width = table_w,
        buttons = rows,
        show_parent = self,
    }
    local card_wrap = FrameContainer:new{
        width = content_w,
        bordersize = 0,
        padding_top = 0,
        padding_bottom = Screen:scaleBySize(6),
        padding_left = outer_pad,
        padding_right = outer_pad,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        makeCard(table_widget, card_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 8,
            padding_bottom = 8,
            padding_left = 4,
            padding_right = 4,
        }),
    }
    return FrameContainer:new{
        width = content_w,
        height = body_h,
        bordersize = 0,
        padding = 0,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{
            align = "left",
            header,
            card_wrap,
        },
    }
end

end
