local Phone = DuckIFruit

local KEY_NAMES = {
    [KEY_UP] = "up",
    [KEY_DOWN] = "down",
    [KEY_LEFT] = "left",
    [KEY_RIGHT] = "right",
    [KEY_ENTER] = "enter",
    [KEY_PAD_ENTER] = "enter",
    [KEY_BACKSPACE] = "back",
}

local DEFAULT_PHONE_KEY = KEY_N
local INPUT_CLOSE_GRACE = 0.25
local PHONE_KEY_DEBOUNCE = 0.3
local ACTION_DEBOUNCE = 0.16
local MOVE_DEBOUNCE = 0.04

local lastPressed = {}

local function debounceFor(key)
    local name = KEY_NAMES[key]

    if name == "enter" or name == "back" then return ACTION_DEBOUNCE end
    if name then return MOVE_DEBOUNCE end

    return ACTION_DEBOUNCE
end

local function justClosedInput()
    return RealTime() - (Phone.InputClosedAt or -math.huge) < INPUT_CLOSE_GRACE
end

local function pressedTooSoon(key, window)
    local now = RealTime()

    if now - (lastPressed[key] or -math.huge) < window then return true end

    lastPressed[key] = now

    return false
end

local phoneKeyConVar

---@return number code key code of the phone key, N when ifruit_key is empty or not a valid key
function Phone.PhoneKeyCode()
    phoneKeyConVar = phoneKeyConVar or GetConVar("ifruit_key")

    local convar = phoneKeyConVar
    local code = convar:GetInt()

    if code > 0 then return code end

    local byName = input.GetKeyCode(convar:GetString())

    return byName and byName > 0 and byName or DEFAULT_PHONE_KEY
end

local function canReadKeys(ply)
    if not IsValid(ply) or not ply:Alive() then return false end
    if IsValid(vgui.GetKeyboardFocus()) or gui.IsGameUIVisible() then return false end

    return not ply:IsTyping()
end

local function sendKeyToScreen(name, key)
    Phone.CallApp(Phone.GetScreenTarget(), "Key", name, key)
end

local function handlePhoneKey(key)
    local name = KEY_NAMES[key]

    if Phone.RequestRedraw then Phone.RequestRedraw() end

    if name == "back" then
        Phone.Back()
        return
    end

    sendKeyToScreen(name, key)
end

local function isInteractBind(bind)
    local lowered = string.lower(bind)

    if string.find(lowered, "attack", 1, true) then return true end
    if string.find(lowered, "+use", 1, true) then return true end
    if string.find(lowered, "reload", 1, true) then return true end
    if string.find(lowered, "impulse", 1, true) then return true end

    return string.find(lowered, "^slot") ~= nil
        or lowered == "lastinv"
        or lowered == "phys_swap"
end

local function onKeyPressed(key)
    if key == Phone.PhoneKeyCode() then
        if pressedTooSoon(key, PHONE_KEY_DEBOUNCE) then return end

        Phone.SetOpen(not Phone.IsOpen)
        return
    end

    if not Phone.IsOpen then return end
    if justClosedInput() then return end
    if pressedTooSoon(key, debounceFor(key)) then return end

    handlePhoneKey(key)
end

local keyWasDown = {}
local wasOpenLastFrame = false

local function scanKeys(first, last, fire)
    for key = first, last do
        local isDown = input.IsKeyDown(key)

        if fire and isDown and not keyWasDown[key] then onKeyPressed(key) end

        keyWasDown[key] = isDown
    end
end

hook.Add("Think", "DuckIFruit.Keys", function()
    local ply = LocalPlayer()

    if not IsValid(ply) then return end

    local readable = canReadKeys(ply)

    if not Phone.IsOpen then
        local phoneKey = Phone.PhoneKeyCode()

        if phoneKey > 0 then scanKeys(phoneKey, phoneKey, readable) end

        wasOpenLastFrame = false

        return
    end

    scanKeys(1, KEY_LAST, readable and wasOpenLastFrame)

    wasOpenLastFrame = true
end)

hook.Add("PlayerBindPress", "DuckIFruit.BlockInteract", function(ply, bind)
    if not Phone.IsOpen then return end
    if hook.Run("DuckIFruitAllowBind", bind) == true then return end

    if isInteractBind(bind) then
        return true
    end
end)

local BLOCKED_BINDS = { "noclip", "menu_context" }

local function isBlockedBind(bind)
    bind = string.lower(bind)

    for _, name in ipairs(BLOCKED_BINDS) do
        if string.find(bind, name, 1, true) then return true end
    end

    return false
end

hook.Add("PlayerBindPress", "DuckIFruit.BlockMenus", function(ply, bind)
    if not Phone.IsOpen then return end

    if isBlockedBind(bind) then return true end
end)

local ARROW_KEYS = {
    [KEY_UP] = true,
    [KEY_DOWN] = true,
    [KEY_LEFT] = true,
    [KEY_RIGHT] = true,
}

local ARROW_BINDS = { ["+left"] = true, ["+right"] = true }

hook.Add("PlayerBindPress", "DuckIFruit.BlockArrows", function(ply, bind, _, code)
    if not Phone.IsOpen then return end
    if Phone.Input then return end

    if code and ARROW_KEYS[code] then return true end
    if not code and ARROW_BINDS[bind] then return true end
end)

hook.Add("PlayerBindPress", "DuckIFruit.Scroll", function(ply, bind)
    if not Phone.IsOpen or not canReadKeys(ply) then return end

    if bind == "invprev" then
        sendKeyToScreen("up", KEY_UP)
        return true
    end

    if bind == "invnext" then
        sendKeyToScreen("down", KEY_DOWN)
        return true
    end
end)

concommand.Add("ifruit", function()
    Phone.SetOpen(not Phone.IsOpen)
end)
