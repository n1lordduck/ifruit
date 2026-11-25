local Phone = DuckIFruit
local Util = Phone.Util

Phone.Moderation = Phone.Moderation or {}

local Moderation = Phone.Moderation

local BLOCKED_FILE = Util.DataDir .. "/blocked.json"

local blocked = Util.ReadJson(BLOCKED_FILE, {})

local function save()
    Util.WriteJson(BLOCKED_FILE, blocked)
end

---@param target Player|string player or player key
---@return string
local function keyOf(target)
    if isstring(target) then return target end

    return Phone.PlayerKey(target)
end

---@param target Player|string
---@return boolean
function Moderation.IsBlocked(target)
    return blocked[keyOf(target)] ~= nil
end

---@param target Player|string
---@param reason string
---@param actor Player|nil
function Moderation.Block(target, reason, actor)
    local key = keyOf(target)
    local name = IsValid(target) and target:Nick() or key

    blocked[key] = {
        name = name,
        reason = string.sub(tostring(reason or ""), 1, 120),
        time = os.time(),
        by = Phone.ActorLabel(actor),
    }

    save()
    Phone.Audit(actor, "block", name .. " (" .. key .. ")")
end

---@param target Player|string
---@param actor Player|nil
---@return boolean removed
function Moderation.Unblock(target, actor)
    local key = keyOf(target)

    if not blocked[key] then return false end

    blocked[key] = nil
    save()
    Phone.Audit(actor, "unblock", key)

    return true
end

---@return table<string, table>
function Moderation.List()
    return blocked
end

local function splitWords(text)
    local words = {}

    for word in string.gmatch(string.lower(text), "[^,]+") do
        word = string.Trim(word)

        if word ~= "" then
            words[#words + 1] = word
        end
    end

    return words
end

---@param text string
---@return boolean allowed
function Moderation.TextAllowed(text)
    local list = Phone.GetSetting("moderation.blockedWords")

    if not list or list == "" then return true end

    local lowered = string.lower(text)

    for _, word in ipairs(splitWords(list)) do
        if string.find(lowered, word, 1, true) then
            return false
        end
    end

    return true
end

---@param ply Player
---@param text string
---@return boolean allowed
---@return string|nil reason
function Moderation.Check(ply, text)
    if Moderation.IsBlocked(ply) then
        return false, Phone.LP(ply, "srv.blocked")
    end

    if not Moderation.TextAllowed(text or "") then
        return false, Phone.LP(ply, "srv.textNotAllowed")
    end

    return true
end

---@param key string
---@return boolean removed
function Moderation.Forget(key)
    if not blocked[key] then return false end

    blocked[key] = nil
    save()

    return true
end
