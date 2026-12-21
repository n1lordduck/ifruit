local Phone = DuckIFruit
local D = Phone.Draw
local C = Phone.Colors

local TOAST_LIFETIME = 4.5
local TOAST_WIDTH, TOAST_HEIGHT = 320, 64

local uiTarget = GetRenderTarget("IFruitUI", 512, 1024)

Phone.UIMat = CreateMaterial("IFruitUIMat", "UnlitGeneric", {
    ["$basetexture"] = uiTarget:GetName(),
    ["$vertexcolor"] = 1,
    ["$vertexalpha"] = 1,
})

local renderFailureReported = false
local nextScreenRender = 0
local uiFpsConVar
local brightnessConVar

---@param app table|nil
---@return number redraws per second, 0 for every frame
local function screenRate(app)
    uiFpsConVar = uiFpsConVar or GetConVar("ifruit_uifps")

    local rate = uiFpsConVar:GetFloat()

    if rate <= 0 then return 0 end

    local appRate = app and app.UIFps

    return appRate and math.max(rate, appRate) or rate
end

local function screenRenderDue()
    local rate = screenRate(Phone.GetScreenTarget())

    if rate <= 0 then return true end

    local now = RealTime()

    if now < nextScreenRender then return false end

    nextScreenRender = math.max(nextScreenRender + 1 / rate, now)

    return true
end

function Phone.RequestRedraw()
    nextScreenRender = 0

    if Phone.DropHintCache then Phone.DropHintCache() end
end

---@return string
function Phone.TempText()
    local info = Phone.WeatherInfo and Phone.WeatherInfo()

    if info and info.temp then return info.temp end

    local hour = tonumber(os.date("%H"))
    local temp = 68 + math.floor(8 * math.sin((hour - 9) / 24 * math.pi * 2))

    return temp .. "\194\176"
end

local function clockText()
    local text = string.lower(os.date("%I:%M %p"))

    return (string.gsub(text, "^0", ""))
end

local function drawStatusBar(target)
    local color = target.StatusDark and C.text or C.textLight

    D.Text(clockText(), "IFruit_18B", 28, 14, color)
    D.Text(Phone.TempText(), "IFruit_15B", Phone.W - 28, 16, color, TEXT_ALIGN_RIGHT)
    D.Circle(Phone.W - 92, 26, 5, Color(255, 205, 60), 12)

    local x = Phone.W - 112

    for _, badge in ipairs(Phone.Sys.Badges()) do
        D.Text(badge, "IFruit_11", x, 18, color, TEXT_ALIGN_RIGHT)
        x = x - 40
    end
end

Phone.DrawStatusBar = drawStatusBar

---@param w number
---@param h number
function Phone.DrawBehindOverlay(w, h)
    local target = Phone.Current or Phone.Home

    Phone.CallApp(target, "Draw", w, h)

    if not target.FullScreen then drawStatusBar(target) end
end

local function drawBrightness()
    brightnessConVar = brightnessConVar or GetConVar("ifruit_brightness")

    local dim = 1 - math.Clamp(brightnessConVar:GetFloat(), 0.3, 1)

    D.Rect(0, 0, Phone.W, Phone.H, Color(0, 0, 0, dim * 220))
end

local function drawFailure(app)
    D.Rect(0, 0, Phone.W, Phone.H, Color(34, 12, 16))
    D.Text(Phone.L("render.appFailed"), "IFruit_22B", Phone.W / 2, 300, color_white, TEXT_ALIGN_CENTER)
    D.Text(Phone.AppName(app), "IFruit_15", Phone.W / 2, 346, Color(255, 200, 200), TEXT_ALIGN_CENTER)
    D.Text(Phone.L("render.pressBack"), "IFruit_13", Phone.W / 2, 390, Color(255, 255, 255, 170), TEXT_ALIGN_CENTER)
end

local function drawScreen()
    local target = Phone.GetScreenTarget()

    surface.SetDrawColor(0, 0, 0, 255)
    surface.DrawRect(0, 0, Phone.W, Phone.H)

    if target.Failed then
        drawFailure(target)
    else
        Phone.CallApp(target, "Draw", Phone.W, Phone.H)
    end

    if not target.FullScreen then
        drawStatusBar(target)
    end

    Phone.DrawTextInput(Phone.W, Phone.H)
    drawBrightness()

    if not Phone.FlatActive and not (Phone.ModelAvailable and Phone.ModelAvailable()) then
        D.CornerMasks(Phone.W, Phone.H, 44, C.body)
    end
end

hook.Add("PreRender", "DuckIFruit.RenderScreen", function()
    if Phone.Anim <= 0.001 then
        nextScreenRender = 0
        return
    end

    if not screenRenderDue() then return end

    render.PushRenderTarget(uiTarget)
    render.Clear(0, 0, 0, 255, true, true)
    cam.Start2D()

    local ok, err = pcall(drawScreen)

    cam.End2D()
    render.PopRenderTarget()

    if not ok and not renderFailureReported then
        renderFailureReported = true
        Phone:Error("failed to draw the screen: " .. tostring(err))
    end
end)

local function drawKeyHint(label, key, x, y)
    label, key = Phone.Tr(label), Phone.Tr(key)

    surface.SetFont("IFruit_Hud")

    local keyWidth = math.max(34, surface.GetTextSize(key) + 20)

    D.Text(label, "IFruit_Hud", x - keyWidth - 12, y, color_white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    D.Round(x - keyWidth, y - 16, keyWidth, 32, 16, Color(255, 255, 255, 235))
    D.Text(key, "IFruit_Hud", x - keyWidth / 2, y, Color(20, 20, 24), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

local HINT_CACHE_SECONDS = 0.1

local hintCache = { at = -math.huge }

local function computeHints()
    if Phone.Input then
        return { { "hint.send", "ENTER" }, { "hint.cancelEmpty", "BACKSPACE" } }
    end

    local hints = Phone.GetScreenTarget().Hints

    if isfunction(hints) then
        local ok, value = pcall(hints)

        hints = ok and value or nil
    end

    hints = hints or { { "hint.back", "BACKSPACE" } }

    if Phone.Current and Phone.Current.ViewOverride then return hints end

    local withZoom = table.Copy(hints)

    withZoom[#withZoom + 1] = { "hint.zoom", "key.rightMouse" }

    return withZoom
end

function Phone.DropHintCache()
    hintCache.at = -math.huge
end

local function currentHints()
    local now = RealTime()
    local target = Phone.GetScreenTarget()

    if hintCache.target == target and hintCache.input == Phone.Input and now - hintCache.at < HINT_CACHE_SECONDS then return hintCache.list end

    hintCache.at, hintCache.target, hintCache.input = now, target, Phone.Input
    hintCache.list = computeHints()

    return hintCache.list
end

local function drawHints()
    local hints = currentHints()
    local x, y = Phone.HudRightEdge and Phone.HudRightEdge() or ScrW() - 40, ScrH() - 50

    for i = #hints, 1, -1 do
        drawKeyHint(hints[i][1], hints[i][2], x, y)
        y = y - 44
    end
end

local function drawToast(toast, y, age)
    local slide = math.min(1, age * 5) * math.min(1, (TOAST_LIFETIME - age) * 5)
    local x = ScrW() - (TOAST_WIDTH + 30) * slide

    D.Round(x, y, TOAST_WIDTH, TOAST_HEIGHT, 14, Color(18, 20, 28, 235))
    D.Text(toast.title, "IFruit_15B", x + 16, y + 10, color_white)
    D.Text(Phone.Text.Truncate(toast.text, 38), "IFruit_13", x + 16, y + 34, Color(200, 205, 215))
end

local function drawToasts()
    local now = CurTime()
    local y = 40

    for i = #Phone.Toasts, 1, -1 do
        local toast = Phone.Toasts[i]
        local age = now - toast.born

        if age > TOAST_LIFETIME then
            table.remove(Phone.Toasts, i)
        else
            drawToast(toast, y, age)
            y = y + TOAST_HEIGHT + 8
        end
    end
end

local JOB_WIDTH, JOB_HEIGHT = 250, 46

local function backgroundJob()
    if Phone.Reel and Phone.Reel.IsProcessing() then
        return Phone.L("bg.processing"), nil
    end

    local upload = Phone.Media and Phone.Media.Upload
    local progress = upload and upload.Progress()

    if not progress then return nil end

    local text = Phone.L("bg.uploading", math.floor(progress * 100))
    local queued = upload.QueueLength()

    if queued > 0 then
        text = text .. "  +" .. queued
    end

    return text, progress
end

local function drawBackgroundJob()
    local text, progress = backgroundJob()

    if not text then return end

    local x, y = 24, ScrH() - 110

    D.Round(x, y, JOB_WIDTH, JOB_HEIGHT, 14, Color(18, 20, 28, 235))
    D.Text(text, "IFruit_13", x + 14, y + 8, color_white)

    D.Rect(x + 14, y + 32, JOB_WIDTH - 28, 4, Color(255, 255, 255, 40))

    if progress then
        D.Rect(x + 14, y + 32, (JOB_WIDTH - 28) * progress, 4, Color(255, 90, 140))
        return
    end

    local sweep = (RealTime() * 1.5) % 1

    D.Rect(x + 14 + (JOB_WIDTH - 28 - 40) * sweep, y + 32, 40, 4, Color(255, 90, 140))
end

local function drawFlash()
    if Phone.Flash <= 0 then return end

    surface.SetDrawColor(255, 255, 255, 255 * Phone.Flash)
    surface.DrawRect(0, 0, ScrW(), ScrH())
end

local hudErrors = {}

local function safeHud(name, fn, ...)
    local ok, err = pcall(fn, ...)

    if ok or hudErrors[name] then return end

    hudErrors[name] = true
    Phone:Error("failed to draw " .. name .. " on the screen: " .. tostring(err))
end

local function drawAppHud()
    local app = Phone.Current

    if Phone.IsOpen and app and app.HudDraw then
        Phone.CallApp(app, "HudDraw", ScrW(), ScrH())
    end
end

local function hudIdle()
    if Phone.IsOpen or Phone.Flash > 0 or #Phone.Toasts > 0 then return false end

    return not (Phone.Reel and Phone.Reel.IsProcessing()) and not (Phone.Media and Phone.Media.Upload and Phone.Media.Upload.Progress())
end

hook.Add("HUDPaint", "DuckIFruit.DrawHud", function()
    if Phone.Shooting or hudIdle() then return end

    safeHud("app", drawAppHud)

    if Phone.IsOpen then
        safeHud("hints", drawHints)
    end

    safeHud("upload", drawBackgroundJob)
    safeHud("toasts", drawToasts)
    safeHud("flash", drawFlash)
end)
