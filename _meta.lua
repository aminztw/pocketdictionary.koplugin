local src = debug.getinfo(1, "S").source
local plugin_dir = src:sub(1, 1) == "@" and src:sub(2):match("^(.*)[/\\][^/\\]+$") or "."
local l10n = dofile(plugin_dir .. "/zhdict_l10n.lua")

return {
    name = "zhdict",
    fullname = l10n("Chinese Dictionary"),
    description = l10n("Standalone offline Chinese dictionary with Traditional/Simplified, variant-character, and erhua lookup."),
}
