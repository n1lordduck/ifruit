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

---@param flag string dnd, silent or airplane
---@return boolean
function Sys.Get(flag)
    return GetConVar(FLAGS[flag]):GetBool()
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
function Phone.PushNotification(app, title, text)
    local list = Phone.Notifications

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

local function statusBadges()
    local badges = {}

    if Sys.Get("airplane") then badges[#badges + 1] = "AIR" end
    if Sys.Get("dnd") then badges[#badges + 1] = "DND" elseif Sys.Get("silent") then badges[#badges + 1] = "MUTE" end

    return badges
end

---@return string[]
function Sys.Badges()
    return statusBadges()
end
