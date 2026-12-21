local Phone = DuckIFruit
local D = Phone.Draw

local Lock = { Id = "lock", Name = "app.lock", FullScreen = true, Blocking = true }

Phone.Lock = Lock

local MODES = { "none", "swipe", "pin", "pattern" }
local SECRET_MODES = { pin = true, pattern = true }

local PIN_MIN, PIN_MAX = 4, 8
local PATTERN_MIN = 4
local MAX_FAILS = 5
local LOCKOUT_SECONDS = 30
local GRID = 3
local UNLOCK_SECONDS = 0.38
local UNLOCK_DIM = 120

local WHITE = Color(255, 255, 255)
local SOFT = Color(255, 255, 255, 170)
local ACCENT = Color(120, 170, 255)
local ERROR = Color(255, 110, 110)

Phone.Locked = false

Lock.Entry = ""
Lock.Path = {}
Lock.Cursor = 5
Lock.Fails = 0
Lock.Message = nil
Lock.MessageUntil = 0
Lock.Setup = nil

local lastClosedAt = -math.huge

local modeConVar

---@return string
function Lock.Mode()
    modeConVar = modeConVar or GetConVar("ifruit_lockmode")

    local mode = modeConVar:GetString()

    return table.HasValue(MODES, mode) and mode or "none"
end

---@param code string
---@param mode string
---@return string
function Lock.Hash(code, mode)
    return util.SHA256("ifruit|" .. mode .. "|" .. code)
end

---@param code string
---@return boolean
function Lock.Matches(code)
    local stored = GetConVar("ifruit_lockcode"):GetString()

    return stored ~= "" and Lock.Hash(code, Lock.Mode()) == stored
end

local function patternCode(path)
    return table.concat(path, "")
end

local function callInProgress()
    return Phone.Calls ~= nil and Phone.Calls.state ~= "idle"
end

local function resetEntry()
    Lock.Entry = ""
    Lock.Path = {}
    Lock.Cursor = 5
end

local function say(textKey, ...)
    Lock.Message = Phone.L(textKey, ...)
    Lock.MessageUntil = RealTime() + 2.5
end

---@return boolean true while the lock screen is sliding away
function Lock.Unlocking()
    return Lock.UnlockStart ~= nil and RealTime() - Lock.UnlockStart < UNLOCK_SECONDS
end

function Lock.Unlock()
    Lock.UnlockStart = Phone.IsOpen == true and RealTime() or nil
    Phone.Locked = false
    Lock.Fails = 0
    Lock.LockedOutUntil = nil

    resetEntry()
    Phone.RequestRedraw()
end

---@return number seconds left of the lockout, 0 when none
function Lock.LockoutLeft()
    return math.max(0, math.ceil((Lock.LockedOutUntil or 0) - RealTime()))
end

local function failAttempt()
    Lock.Fails = Lock.Fails + 1

    resetEntry()

    if Lock.Fails >= MAX_FAILS then
        Lock.Fails = 0
        Lock.LockedOutUntil = RealTime() + LOCKOUT_SECONDS
        return
    end

    say("lock.wrong", MAX_FAILS - Lock.Fails)
end

local function currentCode()
    if Lock.Setup then return Lock.Setup.mode == "pin" and Lock.Entry or patternCode(Lock.Path) end

    return Lock.Mode() == "pin" and Lock.Entry or patternCode(Lock.Path)
end

local function activeMode()
    return Lock.Setup and Lock.Setup.mode or Lock.Mode()
end

local function entryLongEnough()
    if activeMode() == "pin" then return #Lock.Entry >= PIN_MIN end

    return #Lock.Path >= PATTERN_MIN
end

local function finishSetup(code)
    local setup = Lock.Setup

    if not setup.first then
        setup.first = code
        resetEntry()
        return
    end

    if setup.first ~= code then
        setup.first = nil
        resetEntry()
        say("lock.mismatch")
        return
    end

    RunConsoleCommand("ifruit_lockcode", Lock.Hash(code, setup.mode))
    RunConsoleCommand("ifruit_lockmode", setup.mode)

    Lock.Setup = nil

    resetEntry()
    Phone.Toast(Phone.L("app.settings"), Phone.L("lock.saved"))
end

local function submit()
    if not entryLongEnough() then
        say(activeMode() == "pin" and "lock.tooShortPin" or "lock.tooShortPattern")
        return
    end

    local code = currentCode()

    if Lock.Setup then
        finishSetup(code)
        return
    end

    if Lock.Matches(code) then
        Lock.Unlock()
    else
        failAttempt()
    end
end

---@param mode string none, swipe, pin or pattern
function Lock.Choose(mode)
    if not table.HasValue(MODES, mode) then return end

    if SECRET_MODES[mode] then
        Lock.Setup = { mode = mode }
        resetEntry()
        return
    end

    RunConsoleCommand("ifruit_lockmode", mode)
    RunConsoleCommand("ifruit_lockcode", "")
end

function Lock.CancelSetup()
    Lock.Setup = nil

    resetEntry()
end

---@return boolean
function Lock.IsSetupActive()
    return Lock.Setup ~= nil
end

local function shouldLockOnOpen()
    if Lock.Mode() == "none" then return false end

    if Phone.Locked then return true end

    if callInProgress() then return false end

    return RealTime() - lastClosedAt >= GetConVar("ifruit_lockgrace"):GetFloat()
end

hook.Add("DuckIFruitOpened", "DuckIFruit.LockOnOpen", function()
    Phone.Locked = shouldLockOnOpen()
    Lock.Setup = nil

    resetEntry()
end)

hook.Add("DuckIFruitClosed", "DuckIFruit.LockOnClose", function()
    lastClosedAt = RealTime()
    Lock.Setup = nil
end)

Phone.AddOverlay("lock", function()
    if Lock.Setup then return Lock end

    if Lock.Unlocking() then return Lock end

    if Phone.Locked and Lock.Mode() ~= "none" and not callInProgress() then return Lock end

    if Phone.Locked and Lock.Mode() == "none" then Phone.Locked = false end

    return nil
end, 100)

local DIGIT_KEYS = {}

for digit = 0, 9 do
    DIGIT_KEYS[KEY_0 + digit] = tostring(digit)
    DIGIT_KEYS[KEY_PAD_0 + digit] = tostring(digit)
end

local function addDigit(digit)
    if #Lock.Entry < PIN_MAX then Lock.Entry = Lock.Entry .. digit end
end

local function moveCursor(name)
    local row, col = math.floor((Lock.Cursor - 1) / GRID), (Lock.Cursor - 1) % GRID

    if name == "left" then col = math.max(0, col - 1) end
    if name == "right" then col = math.min(GRID - 1, col + 1) end
    if name == "up" then row = math.max(0, row - 1) end
    if name == "down" then row = math.min(GRID - 1, row + 1) end

    Lock.Cursor = row * GRID + col + 1
end

local function patternKey(name)
    if name == "enter" then
        local last = Lock.Path[#Lock.Path]

        if last == Lock.Cursor then
            submit()
        elseif not table.HasValue(Lock.Path, Lock.Cursor) then
            Lock.Path[#Lock.Path + 1] = Lock.Cursor
        end

        return
    end

    if name then moveCursor(name) end
end

local function pinKey(name, key)
    if DIGIT_KEYS[key] then addDigit(DIGIT_KEYS[key]) end
    if name == "enter" then submit() end
end

function Lock.Key(name, key)
    if Lock.LockoutLeft() > 0 or Lock.Unlocking() then return end

    local mode = activeMode()

    if mode == "swipe" then
        if name == "up" or name == "enter" then Lock.Unlock() end
    elseif mode == "pin" then
        pinKey(name, key)
    elseif mode == "pattern" then
        patternKey(name)
    end
end

function Lock.Back()
    if Lock.Setup then
        if Lock.Entry ~= "" or #Lock.Path > 0 then
            Lock.Entry = string.sub(Lock.Entry, 1, -2)
            Lock.Path[#Lock.Path] = nil
        elseif Lock.Setup.first then
            Lock.Setup.first = nil
        else
            Lock.CancelSetup()
        end

        return true
    end

    if Lock.Entry ~= "" then
        Lock.Entry = string.sub(Lock.Entry, 1, -2)
        return true
    end

    if #Lock.Path > 0 then
        Lock.Path[#Lock.Path] = nil
        return true
    end

    return false
end

function Lock.Hints()
    local mode = activeMode()

    if mode == "pin" then
        return { { "hint.lockDigits", "0-9" }, { "hint.unlock", "ENTER" }, { "hint.lockErase", "BACKSPACE" } }
    end

    if mode == "pattern" then
        return { { "hint.move", "key.arrows" }, { "hint.lockNode", "ENTER" }, { "hint.lockErase", "BACKSPACE" } }
    end

    return { { "hint.unlock", "key.up" }, { "hint.putAway", "BACKSPACE" } }
end

local function clockText()
    return os.date("%H:%M")
end

local function drawNotifications(w, top, limit)
    local shown = 0

    for _, entry in ipairs(Phone.Notifications) do
        if shown >= limit then break end

        local y = top + shown * 66

        D.Round(24, y, w - 48, 58, 16, Color(255, 255, 255, 40))
        D.Text(Phone.Text.Truncate(entry.title, 26), "IFruit_13", 40, y + 10, WHITE)
        D.Text(Phone.Text.Truncate(entry.text, 34), "IFruit_13", 40, y + 32, SOFT)

        shown = shown + 1
    end
end

local function drawBadges(w)
    local x = w - 24

    for _, badge in ipairs(Phone.Sys.Badges()) do
        D.Text(badge, "IFruit_11", x, 20, SOFT, TEXT_ALIGN_RIGHT)
        x = x - 46
    end
end

local function drawSwipe(w, h)
    local bounce = math.abs(math.sin(RealTime() * 2.4)) * 10

    D.Text(Phone.L("lock.swipeUp"), "IFruit_15", w / 2, h - 110 - bounce, SOFT, TEXT_ALIGN_CENTER)
    D.Round(w / 2 - 50, h - 40, 100, 5, 3, SOFT)
end

local function drawDots(w, y)
    local count = math.max(PIN_MIN, #Lock.Entry)
    local startX = w / 2 - (count - 1) * 18

    for index = 1, count do
        local filled = index <= #Lock.Entry

        D.Circle(startX + (index - 1) * 36, y, filled and 8 or 6, filled and WHITE or Color(255, 255, 255, 90), 14)
    end
end

local function drawKeypad(w, h)
    local keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "" }

    for index, digit in ipairs(keys) do
        if digit ~= "" then
            local x = w / 2 + ((index - 1) % 3 - 1) * 96
            local y = h - 330 + math.floor((index - 1) / 3) * 74

            D.Circle(x, y, 30, Color(255, 255, 255, 36), 24)
            D.Text(digit, "IFruit_30B", x, y, WHITE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
end

local function nodePosition(index, w, h)
    local col, row = (index - 1) % GRID, math.floor((index - 1) / GRID)

    return w / 2 + (col - 1) * 96, h - 300 + row * 96
end

local function drawPattern(w, h)
    surface.SetDrawColor(ACCENT.r, ACCENT.g, ACCENT.b, 220)

    for index = 2, #Lock.Path do
        local x1, y1 = nodePosition(Lock.Path[index - 1], w, h)
        local x2, y2 = nodePosition(Lock.Path[index], w, h)

        for offset = -1, 1 do surface.DrawLine(x1 + offset, y1, x2 + offset, y2) end
    end

    for index = 1, GRID * GRID do
        local x, y = nodePosition(index, w, h)
        local chosen = table.HasValue(Lock.Path, index)

        if index == Lock.Cursor then D.Circle(x, y, 26, Color(255, 255, 255, 50), 24) end

        D.Circle(x, y, chosen and 11 or 8, chosen and ACCENT or WHITE, 16)
    end
end

local function drawPrompt(w)
    local text

    if Lock.Setup then
        local key = Lock.Setup.mode == "pin" and "lock.setupPin" or "lock.setupPattern"

        text = Lock.Setup.first and Phone.L("lock.confirm") or Phone.L(key)
    elseif Lock.LockoutLeft() > 0 then
        text = Phone.L("lock.tryAgain", Lock.LockoutLeft())
    elseif RealTime() < Lock.MessageUntil then
        text = Lock.Message
    else
        text = Phone.L(activeMode() == "pin" and "lock.enterPin" or "lock.drawPattern")
    end

    local failed = RealTime() < Lock.MessageUntil or Lock.LockoutLeft() > 0

    D.Text(text, "IFruit_15", w / 2, 345, failed and ERROR or SOFT, TEXT_ALIGN_CENTER)
end

local function drawLocked(w, h)
    Phone.DrawLockWallpaper(w, h)
    D.Rect(0, 0, w, h, Color(0, 0, 0, 90))
    drawBadges(w)

    D.Text(clockText(), "IFruit_44B", w / 2, 90, WHITE, TEXT_ALIGN_CENTER)
    D.Text(os.date("%A, %d/%m"), "IFruit_15", w / 2, 150, SOFT, TEXT_ALIGN_CENTER)

    local mode = activeMode()

    if mode == "swipe" or mode == "none" then
        drawNotifications(w, 220, 3)
        drawSwipe(w, h)
        return
    end

    if Lock.Setup and not Lock.Setup.first then
        D.Text(Phone.L("lock.setupTitle"), "IFruit_22B", w / 2, 230, WHITE, TEXT_ALIGN_CENTER)
    elseif not Lock.Setup then
        drawNotifications(w, 190, 2)
    end

    drawPrompt(w)

    if mode == "pin" then
        drawDots(w, 395)
        drawKeypad(w, h)
    else
        drawPattern(w, h)
    end
end

local function smoothstep(t)
    return t * t * (3 - 2 * t)
end

local function drawUnlock(w, h)
    local progress = math.Clamp((RealTime() - Lock.UnlockStart) / UNLOCK_SECONDS, 0, 1)
    local matrix = Matrix()

    Phone.CallApp(Phone.Home, "Draw", w, h)
    Phone.DrawStatusBar(Phone.Home)
    D.Rect(0, 0, w, h, Color(0, 0, 0, UNLOCK_DIM * (1 - progress)))

    matrix:Translate(Vector(0, -h * smoothstep(progress), 0))

    cam.PushModelMatrix(matrix)
    drawLocked(w, h)
    cam.PopModelMatrix()

    Phone.RequestRedraw()
end

function Lock.Draw(w, h)
    if Lock.Unlocking() then
        drawUnlock(w, h)
        return
    end

    drawLocked(w, h)
end
