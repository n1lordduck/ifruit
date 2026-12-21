local Phone = DuckIFruit
local D = Phone.Draw

local Camera = {
    Name = "app.camera",
    Order = 3,
    FullScreen = true,
    FreeLook = true,
    Selfie = false,
    Mode = "photo",
    Grid = false,
    Filter = 1,
    Zoom = 1,
    SmoothZoom = 1,
}

local filterOverlays = {
    normal = nil,
    warm = Color(255, 150, 60, 38),
    cool = Color(70, 140, 255, 38),
    faded = Color(255, 255, 255, 60),
    vivid = Color(255, 40, 120, 22),
}

local screenCopy = CreateMaterial("IFruitScreenCopy", "UnlitGeneric", {
    ["$basetexture"] = "_rt_FullFrameFB",
    ["$vertexcolor"] = 1,
})

function Phone.DrawFiltered(mat, x, y, w, h, filter, u1, v1, u0, v0)
    surface.SetMaterial(mat)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawTexturedRectUV(x, y, w, h, u0 or 0, v0 or 0, u1 or 1, v1 or 1)
    draw.NoTexture()

    local overlay = filterOverlays[filter]
    if overlay then D.Rect(x, y, w, h, overlay) end

    if filter == "vivid" then
        surface.SetMaterial(Material("gui/gradient"))
        surface.SetDrawColor(0, 0, 0, 90)
        surface.DrawTexturedRect(x, y, w * 0.3, h)
        surface.DrawTexturedRectUV(x + w * 0.7, y, w * 0.3, h, 1, 0, 0, 1)
        draw.NoTexture()
    end
end

local LIGHT_STEPS = {
    { brightness = 0, size = 0 },
    { brightness = 2, size = 380 },
    { brightness = 4, size = 640 },
}
local LIGHT_LABELS = { "camera.light1", "camera.light2" }
local LIGHT_FORWARD = 45
local LIGHT_COLOR = { r = 255, g = 244, b = 225 }

local function lightLevel()
    return math.Clamp(GetConVar("ifruit_camlight"):GetInt(), 0, #LIGHT_STEPS - 1)
end

local function setLightSource(pos, ang)
    Camera.LightPos = pos + ang:Forward() * LIGHT_FORWARD
end

function Camera.ViewOverride(ply, pos, ang, fov)
    Phone.CamPos = pos
    Camera.SmoothZoom = Lerp(math.min(1, FrameTime() * 8), Camera.SmoothZoom, Camera.Zoom)
    local zoomedFov = fov / Camera.SmoothZoom
    if not Camera.Selfie then
        setLightSource(pos, ang)

        return pos, ang, zoomedFov
    end
    local frame = Phone.Hold.FrameFor(ply)
    local origin = frame.P + frame.n * 1.5
    local lookAng = (pos - origin):Angle()

    setLightSource(origin, lookAng)

    return origin, lookAng, zoomedFov
end

function Camera.CycleLight()
    local level = (lightLevel() + 1) % #LIGHT_STEPS

    RunConsoleCommand("ifruit_camlight", tostring(level))

    return level
end

local function lightActive()
    return Phone.IsOpen == true and Phone.Current ~= nil and Phone.Current.Id == "camera" and lightLevel() > 0 and Camera.LightPos ~= nil
end

function Camera.LightEnabled()
    return lightActive()
end

hook.Add("Think", "IFruit.CameraLight", function()
    if not lightActive() then return end

    local step = LIGHT_STEPS[lightLevel() + 1]
    local light = DynamicLight(LocalPlayer():EntIndex() + 4096)

    if not light then return end

    light.pos = Camera.LightPos
    light.r, light.g, light.b = LIGHT_COLOR.r, LIGHT_COLOR.g, LIGHT_COLOR.b
    light.brightness = step.brightness
    light.size = step.size
    light.decay = step.size * 4
    light.dietime = CurTime() + 0.1
end)

local PHOTO_QUALITIES = { 70, 58, 48, 38, 30 }

local function savePhoto(data)
    local name = os.time() .. "_" .. Phone.Filters[Camera.Filter] .. ".jpg"

    file.Write(Phone.PhotoPath(name), data)
    Phone.PhotoMats[name] = nil

    Phone.Thumbs.Make({
        source = Phone.PhotoPath(name),
        dest = Phone.PhotoThumbPath(name),
        width = Phone.Media.PhotoThumb.width,
        height = Phone.Media.PhotoThumb.height,
    })

    return name
end

local function captureJpeg(w, h)
    local limit = Phone.Media.Limits.photo.full
    local smallest

    for _, quality in ipairs(PHOTO_QUALITIES) do
        local data = render.Capture({ format = "jpeg", quality = quality, x = 0, y = 0, w = w, h = h })

        smallest = data

        if data and #data <= limit then return data end
    end

    return smallest
end

local function cropRegion()
    local sw, sh = ScrW(), ScrH()
    local cropW = sh * Phone.PhotoW / Phone.PhotoH
    local x0 = (sw - cropW) / 2

    return x0 / sw, (x0 + cropW) / sw
end

local function captureScreen()
    local w, h = Phone.PhotoW, Phone.PhotoH

    render.CopyRenderTargetToTexture(render.GetScreenEffectTexture())

    local u0, u1 = cropRegion()

    render.PushRenderTarget(GetRenderTarget("IFruitShot", w, h))
    render.Clear(0, 0, 0, 255, true, true)

    cam.Start2D()
    surface.SetMaterial(screenCopy)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawTexturedRectUV(0, 0, w, h, u0, 0, u1, 1)
    cam.End2D()

    local data = captureJpeg(w, h)
    render.PopRenderTarget()

    return data
end

hook.Add("PostRender", "IFruit_Shot", function()
    if not Phone.Shooting then return end

    Phone.Shooting = false
    local data = captureScreen()
    if not data then return end

    Camera.LastShot = savePhoto(data)
    Phone.Flash = 0.9

    surface.PlaySound("npc/scanner/scanner_photo1.wav")
end)

function Camera.Open()
    Camera.Zoom = 1
    Camera.SmoothZoom = 1
end

function Camera.Close()
    Camera.Selfie = false
    Phone.Reel.Stop()
end

local function drawBrackets(w, h)
    local cx, cy = w / 2, h / 2
    local half, len, thick = h * 0.07, h * 0.022, 2
    local white = Color(255, 255, 255, 230)

    for _, sx in ipairs({ -1, 1 }) do
        for _, sy in ipairs({ -1, 1 }) do
            local x, y = cx + sx * half, cy + sy * half
            D.Rect(sx < 0 and x or x - len, sy < 0 and y or y - thick, len, thick, white)
            D.Rect(sx < 0 and x or x - thick, sy < 0 and y or y - len, thick, len, white)
        end
    end
end

local function drawGrid(x0, cropW, h)
    local col = Color(255, 255, 255, 70)

    for i = 1, 2 do
        D.Rect(x0 + cropW * i / 3, 0, 1, h, col)
        D.Rect(x0, h * i / 3, cropW, 1, col)
    end
end

local function drawInfo(w, h)
    local filter = Phone.L("filter." .. Phone.Filters[Camera.Filter])
    local mode = Camera.Mode == "reel" and Phone.L("camera.modeReel") or Phone.L("camera.modePhoto")

    D.Text(string.format("%.1fx", Camera.SmoothZoom), "IFruit_Hud", w / 2, 30, color_white, TEXT_ALIGN_CENTER)
    D.Text(mode .. "  " .. filter, "IFruit_Hud", w / 2, 60, Color(255, 255, 255, 190), TEXT_ALIGN_CENTER)
    local row = 90

    if Camera.Selfie then
        D.Text(Phone.L("camera.selfie"), "IFruit_Hud", w / 2, row, Color(255, 255, 255, 190), TEXT_ALIGN_CENTER)
        row = row + 30
    end

    if lightLevel() > 0 then
        D.Text(Phone.L(LIGHT_LABELS[lightLevel()]), "IFruit_Hud", w / 2, row, Color(255, 226, 140, 230), TEXT_ALIGN_CENTER)
    end
end

local function cropWidthFor(h)
    if Camera.Mode == "reel" then
        local layout = Phone.Media.Reel

        return h * layout.CellWidth / layout.CellHeight
    end

    return h * Phone.PhotoW / Phone.PhotoH
end

local function drawRecording(x0)
    local elapsed, maxSeconds = Phone.Reel.Elapsed()
    local blink = math.floor(RealTime() * 2) % 2 == 0

    if blink then D.Circle(x0 - 90, 56, 10, Color(255, 50, 60), 16) end

    D.Text(string.format("%.1f / %.0f s", elapsed, maxSeconds), "IFruit_Hud", x0 - 70, 56, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

local function drawLastShot(h)
    local last = Camera.LastShot
    if not last then return end
    local th = h * 0.16
    local tw = th * Phone.PhotoW / Phone.PhotoH

    D.Rect(38, h - th - 62, tw + 4, th + 4, color_white)
    Phone.DrawFiltered(Phone.GetPhotoMat(last), 40, h - th - 60, tw, th, Phone.PhotoFilter(last))
end

local TIMER_STEPS = { 0, 3, 10 }
local TIMER_STALE_GRACE = 1
local TIMER_BEEP = "buttons/button17.wav"

Camera.TimerStep = 1

local function timerSeconds()
    return TIMER_STEPS[Camera.TimerStep]
end

local function cancelTimer()
    Camera.TimerEnd = nil
end

local function tickTimer(w, h)
    local finish = Camera.TimerEnd

    if not finish then return end

    local now = RealTime()

    if now > finish + TIMER_STALE_GRACE then
        cancelTimer()
        return
    end

    local left = math.ceil(finish - now)

    if left ~= Camera.TimerShown and left > 0 then surface.PlaySound(TIMER_BEEP) end

    Camera.TimerShown = left

    if now >= finish then
        cancelTimer()
        Phone.Shooting = true
        return
    end

    D.Text(tostring(left), "IFruit_44B", w / 2, h / 2 - 30, Color(255, 255, 255, 230), TEXT_ALIGN_CENTER)
end

function Camera.HudDraw(w, h)
    local overlay = filterOverlays[Phone.Filters[Camera.Filter]]
    if overlay then D.Rect(0, 0, w, h, Color(overlay.r, overlay.g, overlay.b, overlay.a * 0.8)) end
    local cropW = cropWidthFor(h)
    local x0 = (w - cropW) / 2

    D.Rect(0, 0, x0, h, Color(0, 0, 0, 150))
    D.Rect(x0 + cropW, 0, x0, h, Color(0, 0, 0, 150))

    if Phone.Reel.IsRecording() then
        drawRecording(x0)
        return
    end

    if Camera.Grid then drawGrid(x0, cropW, h) end
    drawBrackets(w, h)
    tickTimer(w, h)
    drawInfo(w, h)
    drawLastShot(h)
end

function Camera.Draw(w, h)
    D.Rect(0, 0, w, h, Color(0, 0, 0))
end

function Camera.Hints()
    if Phone.Reel.IsRecording() then
        return { { "hint.stopRecording", "ENTER" } }
    end

    local action = Camera.Mode == "reel" and "hint.recordReel" or "hint.takePhoto"

    return {
        { action, "ENTER" },
        { "hint.photoOrReel", "R" },
        { "hint.zoomAdjust", "key.upDown" },
        { "hint.filter", "key.leftRight" },
        { "hint.grid", "G" },
        { "hint.selfTimer", "T" },
        { "hint.selfie", "X" },
        { "hint.cameraLight", "F" },
        { "hint.exit", "BACKSPACE" },
    }
end

local SHUTTER_SPACING = 0.6
local REEL_TOGGLE_SPACING = 0.8

local function pressShutter()
    if Camera.Mode ~= "reel" then
        if Camera.TimerEnd then
            cancelTimer()
        elseif timerSeconds() > 0 and Phone.Throttle("shutter", SHUTTER_SPACING) then
            Camera.TimerEnd = RealTime() + timerSeconds()
            Camera.TimerShown = nil
        elseif Phone.Throttle("shutter", SHUTTER_SPACING) then
            Phone.Shooting = true
        end

        return
    end

    if not Phone.Throttle("reeltoggle", REEL_TOGGLE_SPACING) then return end

    if Phone.Reel.IsRecording() then
        Phone.Reel.Stop()
    elseif Phone.Reel.IsProcessing() then
        Phone.Toast("Reel", Phone.L("reel.processing"))
    else
        Phone.Reel.Start()
    end
end

function Camera.Key(name, key)
    if name == "enter" then pressShutter() end
    if key == KEY_R and not Phone.Reel.IsRecording() then
        Camera.Mode = Camera.Mode == "reel" and "photo" or "reel"
    end

    if name == "up" then Camera.Zoom = math.min(5, Camera.Zoom + 0.25) end
    if name == "down" then Camera.Zoom = math.max(1, Camera.Zoom - 0.25) end
    if name == "left" then Camera.Filter = (Camera.Filter - 2) % #Phone.Filters + 1 end
    if name == "right" then Camera.Filter = Camera.Filter % #Phone.Filters + 1 end
    if key == KEY_X then Camera.Selfie = not Camera.Selfie end
    if key == KEY_G then Camera.Grid = not Camera.Grid end
    if key == KEY_F then
        local level = Camera.CycleLight()

        Phone.Toast(Phone.L("app.camera"), Phone.L(level == 0 and "camera.lightOff" or LIGHT_LABELS[level]))
    end

    if key == KEY_T and not Camera.TimerEnd then
        Camera.TimerStep = Camera.TimerStep % #TIMER_STEPS + 1
        Phone.Toast(Phone.L("app.camera"), timerSeconds() == 0 and Phone.L("camera.timerOff") or Phone.L("camera.timerOn", timerSeconds()))
    end
end

Phone.RegisterApp("camera", Camera)
