local Phone = DuckIFruit

local confirmations = {}
local CONFIRM_SECONDS = 3

---@param id string what is being confirmed, include the item when it matters
---@param seconds number|nil how long the first press stays armed
---@return boolean confirmed false on the first press (it arms), true on the second press in time
function Phone.Confirm(id, seconds)
    local now = RealTime()

    if (confirmations[id] or 0) > now then
        confirmations[id] = nil

        return true
    end

    confirmations[id] = now + (seconds or CONFIRM_SECONDS)

    return false
end

---@param selected number selected row
---@param total number rows in the list
---@param rows number rows that fit on screen
---@return number first first visible row so the selection stays in view
function Phone.WindowStart(selected, total, rows)
    return math.Clamp(selected - rows + 1, 1, math.max(1, total - rows + 1))
end

---@return table|nil decoded table sent with Util.SendJson, nil when it is damaged
function Phone.ReadBlob()
    local length = net.ReadUInt(16)
    local packed = net.ReadData(length)
    local json = util.Decompress(packed or "")

    return json and util.JSONToTable(json) or nil
end
