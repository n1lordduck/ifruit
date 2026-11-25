local Phone = DuckIFruit

Phone.Util = Phone.Util or {}

local Util = Phone.Util

Util.DataDir = "duck_ifruit"

file.CreateDir(Util.DataDir)

local cooldowns = {}

---@param path string
---@param default table
---@return table
function Util.ReadJson(path, default)
    local raw = file.Read(path, "DATA")

    if not raw then return default end

    return util.JSONToTable(raw) or default
end

---@param path string
---@param tbl table
function Util.WriteJson(path, tbl)
    file.Write(path, util.TableToJSON(tbl))
end

---@param ply Player
---@param key string
---@param seconds number
---@return boolean
function Util.Cooldown(ply, key, seconds)
    cooldowns[ply] = cooldowns[ply] or {}

    local now = CurTime()

    if (cooldowns[ply][key] or 0) > now then return false end

    cooldowns[ply][key] = now + seconds

    return true
end

---@param text any
---@param maxLength number
---@return string
function Util.CleanText(text, maxLength)
    text = string.gsub(tostring(text or ""), "[%c]", " ")

    return string.Trim(string.sub(text, 1, maxLength))
end

---@param text any
---@return boolean
function Util.IsPlayerKey(text)
    return isstring(text)
        and #text < 25
        and string.match(text, "^%d+$") ~= nil
end

---@param name string
---@param tbl table
---@param target Player|nil
---@return boolean
function Util.SendJson(name, tbl, target)
    local packed = util.Compress(util.TableToJSON(tbl))

    if not packed or #packed > 60000 then return false end

    net.Start(name)
    net.WriteUInt(#packed, 16)
    net.WriteData(packed, #packed)

    if target then
        net.Send(target)
    else
        net.Broadcast()
    end

    return true
end

hook.Add("PlayerDisconnected", "DuckIFruit.ForgetCooldowns", function(ply)
    cooldowns[ply] = nil
end)
