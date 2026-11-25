local Phone = DuckIFruit
local Util = Phone.Util

Phone.AuditLog = Phone.AuditLog or {}

local AuditLog = Phone.AuditLog

local AUDIT_FILE = Util.DataDir .. "/audit.json"
local MAX_DETAIL = 300

local entries = Util.ReadJson(AUDIT_FILE, {})

local function save()
    timer.Create("DuckIFruit.SaveAudit", 2, 1, function()
        Util.WriteJson(AUDIT_FILE, entries)
    end)
end

hook.Add("ShutDown", "DuckIFruit.FlushAudit", function()
    if timer.Exists("DuckIFruit.SaveAudit") then Util.WriteJson(AUDIT_FILE, entries) end
end)

local function trimToLimit()
    local limit = Phone.GetSetting("audit.maxEntries")

    while #entries > limit do
        table.remove(entries, 1)
    end
end

hook.Add("DuckIFruitAudit", "DuckIFruit.AuditWrite", function(actor, action, detail)
    if not Phone.GetSetting("audit.enabled") then return end

    entries[#entries + 1] = {
        t = os.time(),
        who = Phone.ActorLabel(actor),
        action = tostring(action),
        detail = string.sub(tostring(detail or ""), 1, MAX_DETAIL),
    }

    trimToLimit()
    save()
end)

---@param count number
---@return table[] entries newest first
function AuditLog.Recent(count)
    local list = {}

    for i = #entries, math.max(1, #entries - count + 1), -1 do
        list[#list + 1] = entries[i]
    end

    return list
end

---@return number
function AuditLog.Count()
    return #entries
end

---@param actor Player|nil
---@return number removed
function AuditLog.Clear(actor)
    local removed = #entries

    entries = {}
    Phone.Audit(actor, "audit", "log cleared (" .. removed .. " entries)")

    return removed
end
