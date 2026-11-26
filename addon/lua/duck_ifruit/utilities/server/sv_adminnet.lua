local Phone = DuckIFruit
local Util = Phone.Util
local Admin = Phone.Admin
local Shared = Phone.AdminShared

local POST_LIST_LIMIT = 120
local AUDIT_LIST_LIMIT = 200
local DENIED_AUDIT_SPACING = 5

local function sendResult(ply, result, extra)
    local payload = table.Copy(result)

    for key, value in pairs(extra or {}) do
        payload[key] = value
    end

    Util.SendJson("IFruit_AdminResult", payload, ply)
end

local function authorize(ply, what)
    if IsValid(ply) and Phone.IsOperator(ply) then return true end

    if IsValid(ply) and Util.Cooldown(ply, "adminDenied", DENIED_AUDIT_SPACING) then
        Phone.Audit(ply, "denied", what)
    end

    if IsValid(ply) then
        sendResult(ply, { ok = false, message = Phone.LP(ply, "admin.denied") })
    end

    return false
end

local SECTIONS = {
    overview = function() return Admin.Overview() end,
    settings = function() return Admin.SettingsList() end,
    posts = function(arg) return Admin.PostList(arg, POST_LIST_LIMIT) end,
    players = function() return Admin.PlayerList() end,
    audit = function() return Phone.AuditLog.Recent(AUDIT_LIST_LIMIT) end,
    help = function() return { text = Phone.Lang.Get("en", "admin.helpText") } end,
}

local function sendSection(ply, section, arg)
    local build = SECTIONS[section]

    if not build then return end

    Util.SendJson("IFruit_AdminData", { section = section, arg = arg, data = build(arg) }, ply)
end

net.Receive("IFruit_AdminOpen", function(_, ply)
    local section = net.ReadString()
    local arg = net.ReadString()

    local cooldownKey = SECTIONS[section] and section or "other"

    if not Util.Cooldown(ply, "adminOpen:" .. cooldownKey, 0.2) then return end

    if not authorize(ply, "panel: " .. section) then return end

    sendSection(ply, section, arg)
end)

net.Receive("IFruit_AdminSet", function(_, ply)
    if not Util.Cooldown(ply, "adminSet", 0.2) then return end

    local id = net.ReadString()
    local value = net.ReadString()
    local reset = net.ReadBool()

    if not authorize(ply, "setting: " .. id) then return end

    local ok, err

    if reset then
        ok, err = Phone.ResetSetting(id, ply)
    else
        ok, err = Phone.SetSetting(id, value, ply)
    end

    sendResult(ply, { ok = ok, message = ok and "saved" or err }, { kind = "setting", id = id })
    sendSection(ply, "settings")
end)

local REFRESH_AFTER = {
    deletePost = { "posts", "overview", "players" },
    purge = { "posts", "overview", "players" },
    forget = { "posts", "overview", "players" },
    clearAudit = { "audit" },
    export = { "overview" },
    block = { "players" },
    unblock = { "players" },
    sweep = { "posts", "overview", "players" },
}

net.Receive("IFruit_AdminAct", function(_, ply)
    if not Util.Cooldown(ply, "adminAct", 0.3) then return end

    local action = net.ReadString()
    local arg = net.ReadString()
    local token = net.ReadString()

    if not authorize(ply, "action: " .. action) then return end

    local result = Admin.Run(ply, action, arg, token)

    sendResult(ply, result, { kind = "action", action = action, arg = arg })

    if result.ok then
        for _, section in ipairs(REFRESH_AFTER[action] or {}) do
            sendSection(ply, section)
        end
    end
end)
