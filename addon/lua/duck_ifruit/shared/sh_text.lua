local Phone = DuckIFruit

Phone.Text = Phone.Text or {}

local Text = Phone.Text

local NAME_LIMIT = 32

local INVISIBLE = {
    "\226\128\139", "\226\128\140", "\226\128\141", "\226\128\142", "\226\128\143",
    "\226\128\170", "\226\128\171", "\226\128\172", "\226\128\173", "\226\128\174",
    "\226\129\166", "\226\129\167", "\226\129\168", "\226\129\169", "\239\187\191",
}

local function validUtf8(text)
    if utf8.len(text) then return text end

    local out = {}
    local position = 1

    while position <= #text do
        local ok, length = pcall(utf8.len, text, position, position)

        if ok and length then
            local nextPosition = utf8.offset(text, 2, position)

            out[#out + 1] = string.sub(text, position, (nextPosition or #text + 1) - 1)
            position = nextPosition or #text + 1
        else
            position = position + 1
        end
    end

    return table.concat(out)
end

---@param text any
---@param maxChars number characters to keep, never cuts inside a letter
---@return string
function Text.Truncate(text, maxChars)
    text = tostring(text or "")

    local cut = utf8.offset(text, maxChars + 1)

    if not cut then return text end

    return string.sub(text, 1, cut - 1)
end

---@param text any
---@param maxChars number|nil
---@return string text that is valid UTF-8 with no control, direction or zero width characters
function Text.Sanitize(text, maxChars)
    text = tostring(text or "")

    if string.find(text, "^[%w ]*$") then
        return maxChars and Text.Truncate(string.Trim(text), maxChars) or string.Trim(text)
    end

    text = validUtf8(string.gsub(text, "%c", " "))

    if string.find(text, "[\226\239]") then
        for _, invisible in ipairs(INVISIBLE) do
            text = string.gsub(text, invisible, "")
        end
    end

    if maxChars then text = Text.Truncate(text, maxChars) end

    return string.Trim(text)
end

---@param sid string a SteamID64
---@return string key safe to use as a JSON object key (digit only keys lose their last digits in util.JSONToTable)
function Text.KeyOf(sid)
    return "p" .. tostring(sid)
end

---@param key any
---@return string|nil sid the SteamID64 inside a key made by KeyOf
function Text.SidOf(key)
    return type(key) == "string" and string.match(key, "^p(%d+)$") or nil
end

---@param map table<string, any> keyed by SteamID64
---@return table<string, any> copy keyed by KeyOf, ready for util.TableToJSON
function Text.EncodeSidMap(map)
    local out = {}

    for sid, value in pairs(map) do out[Text.KeyOf(sid)] = value end

    return out
end

---@param raw any table that came out of util.JSONToTable
---@return table<string, any> map keyed by SteamID64, keys that are not safe are dropped
function Text.DecodeSidMap(raw)
    local out = {}

    if type(raw) ~= "table" then return out end

    for key, value in pairs(raw) do
        local sid = Text.SidOf(key)

        if sid then out[sid] = value end
    end

    return out
end

local NAME_CACHE_LIMIT = 512

local nameCache, nameCacheSize = {}, 0

---@param ply Player
---@return string name safe to store, send and draw
function Phone.Nick(ply)
    local raw = ply:Nick()
    local cached = nameCache[raw]

    if cached then return cached end

    local name = Text.Sanitize(raw, NAME_LIMIT)

    if name == "" then name = "?" end

    if nameCacheSize >= NAME_CACHE_LIMIT then nameCache, nameCacheSize = {}, 0 end

    nameCache[raw] = name
    nameCacheSize = nameCacheSize + 1

    return name
end
