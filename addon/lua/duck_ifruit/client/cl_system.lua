local Phone = DuckIFruit

Phone.Sys = Phone.Sys or {}
Phone.Notifications = Phone.Notifications or {}

local Sys = Phone.Sys

local NOTIFICATION_LIMIT = 30
local AIRPLANE_SYNC_DELAY = 4

local FLAGS = {
    dnd = "ifruit_dnd",
    silent = "ifruit_silent",
    airplane = "ifruit_airplane",
}

local convars = {}

---@param flag string dnd, silent or airplane
---@return boolean
function Sys.Get(flag)
    local convar = convars[flag]

    if not convar then
        convar = GetConVar(FLAGS[flag])
        convars[flag] = convar
    end

    return convar:GetBool()
end

---@param flag string
---@param on boolean
function Sys.Set(flag, on)
    RunConsoleCommand(FLAGS[flag], on and "1" or "0")
end

---@param flag string
function Sys.Toggle(flag)
    Sys.Set(flag, not Sys.Get(flag))
end

---@return boolean true when alerts must stay quiet
function Sys.Quiet()
    return Sys.Get("silent") or Sys.Get("dnd")
end

local RINGTONES = {
    { id = "bell", path = "ambient/alarms/warningbell1.wav" },
    { id = "elevator", path = "plats/elevbell1.wav" },
    { id = "brass", path = "ambient/misc/brass_bell_C.wav" },
    { id = "klaxon", path = "ambient/alarms/klaxon1.wav" },
    { id = "blip", path = "buttons/blip1.wav" },
}

---@return table[] ringtones the phone can use: { id = string, path = string }
function Phone.Ringtones()
    return RINGTONES
end

---@return table ringtone the chosen one
function Phone.Ringtone()
    local index = math.Clamp(GetConVar("ifruit_ringtone"):GetInt(), 1, #RINGTONES)

    return RINGTONES[index]
end

---@return string sound path of the chosen ringtone
function Phone.RingSound()
    return Phone.Ringtone().path
end

---@param path string sound that announces something (ring, notification)
function Phone.PlayAlert(path)
    if Sys.Quiet() then return end

    surface.PlaySound(path)
end

---@param app string|nil app id opened when the notification is chosen
---@param title string
---@param text string
---@param collapse boolean|nil replace the newest notification when it has the same app and title
function Phone.PushNotification(app, title, text, collapse)
    local list = Phone.Notifications
    local newest = list[1]

    if collapse and newest and newest.app == app and newest.title == title then table.remove(list, 1) end

    table.insert(list, 1, { app = app, title = title, text = text, at = os.time() })

    if #list > NOTIFICATION_LIMIT then list[#list] = nil end

    if not Sys.Get("dnd") then Phone.Toast(title, text) end
end

---@param index number
function Phone.DismissNotification(index)
    table.remove(Phone.Notifications, index)
end

function Phone.ClearNotifications()
    Phone.Notifications = {}
end

---@param app string
function Phone.ClearNotificationsOf(app)
    local kept = {}

    for _, entry in ipairs(Phone.Notifications) do
        if entry.app ~= app then kept[#kept + 1] = entry end
    end

    Phone.Notifications = kept
end

local function sendAirplane()
    net.Start("IFruit_Airplane")
    net.WriteBool(Sys.Get("airplane"))
    net.SendToServer()
end

cvars.AddChangeCallback(FLAGS.airplane, function()
    timer.Simple(0, sendAirplane)
end, "DuckIFruit.Airplane")

hook.Add("InitPostEntity", "DuckIFruit.AirplaneSync", function()
    timer.Simple(AIRPLANE_SYNC_DELAY, sendAirplane)
end)

hook.Add("DuckIFruitAppOpened", "DuckIFruit.ClearAppNotifications", function(app)
    Phone.ClearNotificationsOf(app.Id)
end)

local badgeState, badgeList = "", {}

---@return string[]
function Sys.Badges()
    local state = (Sys.Get("airplane") and "1" or "0") .. (Sys.Get("dnd") and "1" or "0") .. (Sys.Get("silent") and "1" or "0")

    if state == badgeState then return badgeList end

    badgeState, badgeList = state, {}

    if Sys.Get("airplane") then badgeList[#badgeList + 1] = "AIR" end
    if Sys.Get("dnd") then badgeList[#badgeList + 1] = "DND" elseif Sys.Get("silent") then badgeList[#badgeList + 1] = "MUTE" end

    return badgeList
end
