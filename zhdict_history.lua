local History = {}
History.__index = History

local SETTING_KEY = "zhdict_history"
local DEFAULT_MAX_ITEMS = 50

local function cloneArray(src)
    local out = {}
    if type(src) ~= "table" then
        return out
    end
    for i = 1, #src do
        if type(src[i]) == "string" and src[i] ~= "" then
            out[#out + 1] = src[i]
        end
    end
    return out
end

function History:new(max_items)
    local items = {}
    if G_reader_settings and G_reader_settings.readSetting then
        items = cloneArray(G_reader_settings:readSetting(SETTING_KEY))
    end
    return setmetatable({
        max_items = max_items or DEFAULT_MAX_ITEMS,
        items = items,
    }, self)
end

function History:save()
    if G_reader_settings and G_reader_settings.saveSetting then
        G_reader_settings:saveSetting(SETTING_KEY, cloneArray(self.items))
    end
end

function History:list()
    return cloneArray(self.items)
end

function History:add(word)
    if type(word) ~= "string" then
        return false
    end
    local trimmed = word:match("^%s*(.-)%s*$")
    if not trimmed or trimmed == "" then
        return false
    end

    for i = #self.items, 1, -1 do
        if self.items[i] == trimmed then
            table.remove(self.items, i)
        end
    end

    table.insert(self.items, 1, trimmed)
    while #self.items > self.max_items do
        table.remove(self.items)
    end

    self:save()
    return true
end

function History:remove(word)
    if type(word) ~= "string" then
        return false
    end
    local removed = false
    for i = #self.items, 1, -1 do
        if self.items[i] == word then
            table.remove(self.items, i)
            removed = true
        end
    end
    if removed then
        self:save()
    end
    return removed
end

function History:clear()
    self.items = {}
    self:save()
end

return History
