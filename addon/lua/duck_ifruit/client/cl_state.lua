local Phone = DuckIFruit

Phone.IsOpen = false
Phone.Anim = 0
Phone.Current = nil
Phone.Unread = 0
Phone.Toasts = {}
Phone.Flash = 0
Phone.Shooting = false
Phone.SelfieRender = false

local ANIM_SPEED = 3.4
local FLASH_SPEED = 2.5
local MAX_TOASTS = 5

local reportedErrors = {}

---@return number
function Phone.Ease()
    return 1 - (1 - Phone.Anim) ^ 3
end

---@return boolean
function Phone.InCameraView()
    return Phone.Shooting or (Phone.Current ~= nil and Phone.Current.ViewOverride ~= nil)
end

---@return table|nil
function Phone.GetScreenTarget()
    return Phone.ActiveOverlay() or Phone.Current or Phone.Home
end

local overlays = {}

---@param id string
---@param provider fun(): table|nil returns the screen to show over everything, or nil
---@param priority number higher wins
function Phone.AddOverlay(id, provider, priority)
    overlays[id] = { provider = provider, priority = priority or 0 }
end

---@return table|nil
function Phone.ActiveOverlay()
    local best, bestPriority

    for _, overlay in pairs(overlays) do
        local screen = overlay.provider()

        if screen and (not bestPriority or overlay.priority > bestPriority) then
            best, bestPriority = screen, overlay.priority
        end
    end

    return best
end

local TOAST_REPEAT_WINDOW = 1.5

local throttleStamps = {}

---@param id string action name
---@param seconds number minimum time between two accepted calls
---@return boolean allowed true when enough time passed since the last accepted call
function Phone.Throttle(id, seconds)
    local now = RealTime()

    if now - (throttleStamps[id] or -math.huge) < seconds then return false end

    throttleStamps[id] = now

    return true
end

local function refreshRepeatedToast(title, text)
    local now = CurTime()

    for _, toast in ipairs(Phone.Toasts) do
        if toast.title == title and toast.text == text and now - toast.born < TOAST_REPEAT_WINDOW then
            toast.born = now

            return true
        end
    end

    return false
end

---@param title string
---@param text string
function Phone.Toast(title, text)
    title, text = tostring(title), tostring(text)

    if refreshRepeatedToast(title, text) then return end

    if #Phone.Toasts >= MAX_TOASTS then
        table.remove(Phone.Toasts, 1)
    end

    Phone.Toasts[#Phone.Toasts + 1] = {
        title = title,
        text = text,
        born = CurTime(),
    }

    Phone.PlayAlert("buttons/button14.wav")
end

---@param title string
---@param text string
function Phone.Notify(title, text)
    Phone.PushNotification(nil, tostring(title), tostring(text or ""))
end

function Phone.ReportAppError(app, callName, err)
    local key = app.Id .. ":" .. callName

    if callName == "Draw" then
        app.Failed = true
    end

    app.LastError = tostring(err)

    if reportedErrors[key] then return end

    reportedErrors[key] = true

    Phone:Error(string.format("app '%s' failed in %s: %s", app.Id, callName, tostring(err)))
end

local function clearAppErrors(app)
    app.Failed = false
    app.LastError = nil

    for key in pairs(reportedErrors) do
        if string.StartWith(key, app.Id .. ":") then
            reportedErrors[key] = nil
        end
    end
end

---@param app table|nil
---@param callName string
---@return any
function Phone.CallApp(app, callName, ...)
    local callback = app and app[callName]

    if not isfunction(callback) then return nil end

    local ok, result = pcall(callback, ...)

    if ok then return result end

    Phone.ReportAppError(app, callName, result)

    return nil
end

local function sendState(isOpen)
    net.Start("IFruit_State")
    net.WriteBool(isOpen)
    net.SendToServer()
end

function Phone.GoHome()
    local app = Phone.Current

    if Phone.CancelInput then
        Phone.CancelInput()
    end

    if app then
        Phone.CallApp(app, "Close")
    end

    Phone.Current = nil

    if app then
        hook.Run("DuckIFruitAppClosed", app)
    end
end

---@return boolean
function Phone.CanOpen()
    local ply = LocalPlayer()

    if not IsValid(ply) or not ply:Alive() then return false end
    if ply:InVehicle() or ply:GetObserverMode() ~= OBS_MODE_NONE then return false end
    if ply:GetNWBool("IFruitLocked") then return false end

    return hook.Run("DuckIFruitCanOpen", ply) ~= false
end

local function canStayOpen()
    local ply = LocalPlayer()

    if not IsValid(ply) or not ply:Alive() then return false end

    return not ply:InVehicle() and ply:GetObserverMode() == OBS_MODE_NONE
end

---@param isOpen boolean
function Phone.SetOpen(isOpen)
    if isOpen == Phone.IsOpen then return end
    if isOpen and not Phone.CanOpen() then return end

    if isOpen and Phone.ResolveFlatMode then
        Phone.FlatActive = Phone.ResolveFlatMode(LocalPlayer())
    end

    Phone.IsOpen = isOpen

    if not isOpen then
        Phone.GoHome()
        Phone.Shooting = false
        Phone.LockAng = nil
    end

    sendState(isOpen)
    hook.Run(isOpen and "DuckIFruitOpened" or "DuckIFruitClosed")
    surface.PlaySound(isOpen and "buttons/button9.wav" or "buttons/button10.wav")
end

---@param id string
function Phone.OpenApp(id)
    local app = Phone.Apps[id]

    if not app then return end
    if Phone.ActiveOverlay() and Phone.ActiveOverlay().Blocking and id ~= "call" then return end
    if app.Hidden and Phone.CallApp(app, "Hidden") then return end

    if Phone.Current then
        Phone.GoHome()
    end

    clearAppErrors(app)
    Phone.CallApp(app, "Open")

    Phone.Current = app

    hook.Run("DuckIFruitAppOpened", app)
    surface.PlaySound("buttons/button15.wav")
end

function Phone.Back()
    local overlay = Phone.ActiveOverlay()

    if overlay then
        if not Phone.CallApp(overlay, "Back") then Phone.SetOpen(false) end

        return
    end

    local app = Phone.Current

    if not app then
        if Phone.CallApp(Phone.Home, "Back") then return end

        Phone.SetOpen(false)
        return
    end

    if Phone.CallApp(app, "Back") then return end

    Phone.GoHome()
end

net.Receive("IFruit_Notify", function()
    Phone.Notify(net.ReadString(), net.ReadString())
end)

net.Receive("IFruit_Close", function()
    Phone.SetOpen(false)
end)

hook.Add("Think", "DuckIFruit.State", function()
    Phone.Anim = math.Approach(Phone.Anim, Phone.IsOpen and 1 or 0, FrameTime() * ANIM_SPEED)
    Phone.Flash = math.max(0, Phone.Flash - FrameTime() * FLASH_SPEED)

    if Phone.IsOpen and not canStayOpen() then
        Phone.SetOpen(false)
        Phone.Anim = 0
    end

    if Phone.Input and (not Phone.IsOpen or gui.IsGameUIVisible()) then
        Phone.CancelInput()
    end
end)

local TEST_TOAST_DEFAULT = 3
local TEST_TOAST_MAX = 5

concommand.Add("ifruit_toast", function(_, _, args)
    local count = math.Clamp(math.floor(tonumber(args[1]) or TEST_TOAST_DEFAULT), 1, TEST_TOAST_MAX)

    for i = 1, count do
        Phone.Toast("iFruit", Phone.L("toast.testBody", i))
    end
end, nil, "Shows test notifications: ifruit_toast [count from 1 to 5]")
