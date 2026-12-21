local Phone = DuckIFruit
local D = Phone.Draw

local BEZEL = 16
local BODY_RADIUS = 58
local SCREEN_RADIUS = 44
local HEIGHT_RATIO = 0.74
local WIDTH_RATIO = 0.3
local MARGIN_RATIO = 0.03
local TILT_DEGREES = -7
local HINT_GAP = 28
local DEFAULT_HINT_EDGE = 40

local FAN_SWEEP_DEGREES = 82
local FAN_SPEED = 2.3
local FAN_OVERSHOOT = 1.35
local START_SCALE = 0.86
local ARC_STEPS = 12
local ORIGIN = 48

local BODY = Color(16, 17, 22)
local BODY_EDGE = Color(70, 72, 82)
local SHADOW = Color(0, 0, 0, 90)
local SPEAKER = Color(46, 48, 58)

local SCREEN_UV = 400 / 512

local progress = 0

Phone.FlatActive = false

---@param ply Player
---@return boolean true when the playermodel cannot hold the 3D phone safely
local function modelUnsupported(ply)
    local hold = Phone.Hold

    if not hold then return false end
    if hold.HasArm and not hold.HasArm(ply) then return true end

    return hold.HandsTooBig and hold.HandsTooBig(ply) or false
end

---Decides which phone this player gets. The player's own choice only beats the server when
---"Force this no matter what" is ticked.
---@param ply Player|nil
---@return boolean flat
function Phone.ResolveFlatMode(ply)
    ply = ply or LocalPlayer()

    local preferred = GetConVar("ifruit_flat"):GetBool()

    if GetConVar("ifruit_ignoreforce"):GetBool() then return preferred end
    if GetGlobalBool("IFruitForce2D", false) then return true end
    if preferred then return true end

    return IsValid(ply) and modelUnsupported(ply)
end

---@return boolean
function Phone.IsFlat()
    return Phone.FlatActive == true
end

---@param t number 0 to 1
---@return number eased overshoots a little past 1 before settling, like a fan snapping open
local function easeOutBack(t)
    local c3 = FAN_OVERSHOOT + 1
    local shifted = t - 1

    return 1 + c3 * shifted ^ 3 + FAN_OVERSHOOT * shifted ^ 2
end

local function updateProgress()
    local goal = (Phone.FlatActive and Phone.IsOpen) and 1 or 0

    progress = math.Approach(progress, goal, FrameTime() * FAN_SPEED)

    return progress
end

---@return number 0 closed, 1 fully open
function Phone.FlatProgress()
    return progress
end

---A triangle is the only polygon the engine always draws right, so every curved shape is built from them.
---@param a table
---@param b table
---@param c table
---@param color table
local function triangle(a, b, c, color)
    local cross = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)

    if cross < 0 then b, c = c, b end

    draw.NoTexture()
    surface.SetDrawColor(color)
    surface.DrawPoly({ a, b, c })
end

---@param cornerX number where the square corner of the screen is
---@param cornerY number
---@param centerX number center of the rounded corner arc
---@param centerY number
---@param fromDegrees number
---@param color table
local function cornerWedge(cornerX, cornerY, centerX, centerY, fromDegrees, color)
    local origin = { x = cornerX, y = cornerY }
    local previous

    for step = 0, ARC_STEPS do
        local angle = math.rad(fromDegrees + 90 * step / ARC_STEPS)
        local point = { x = centerX + math.cos(angle) * SCREEN_RADIUS, y = centerY + math.sin(angle) * SCREEN_RADIUS }

        if previous then triangle(origin, previous, point, color) end

        previous = point
    end
end

local function rotated(dx, dy, degrees)
    local radians = math.rad(degrees)
    local cosine, sine = math.cos(radians), math.sin(radians)

    return dx * cosine - dy * sine, dx * sine + dy * cosine
end

---Where the phone rests: its bottom right corner is the fan pivot, moved so the tilted body stays on screen.
local function layout()
    local height = ScrH() * HEIGHT_RATIO
    local scale = math.min(height / (Phone.H + BEZEL * 2), ScrW() * WIDTH_RATIO / (Phone.W + BEZEL * 2))
    local margin = ScrH() * MARGIN_RATIO
    local cornerX, cornerY = Phone.W + BEZEL, Phone.H + BEZEL
    local minX, maxX, maxY = math.huge, -math.huge, -math.huge

    for _, local_ in ipairs({ { -BEZEL, -BEZEL }, { cornerX, -BEZEL }, { -BEZEL, cornerY }, { cornerX, cornerY } }) do
        local x, y = rotated((local_[1] - cornerX) * scale, (local_[2] - cornerY) * scale, TILT_DEGREES)

        minX, maxX, maxY = math.min(minX, x), math.max(maxX, x), math.max(maxY, y)
    end

    return {
        scale = scale,
        cornerX = cornerX,
        cornerY = cornerY,
        pivotX = ScrW() - margin - maxX,
        pivotY = ScrH() - margin - maxY,
        leftEdge = ScrW() - margin - maxX + minX,
    }
end

---@return number x where the right edge of the key hints should be
function Phone.HudRightEdge()
    if not Phone.FlatActive or progress <= 0.001 then return ScrW() - DEFAULT_HINT_EDGE end

    return layout().leftEdge - HINT_GAP
end

local function phoneMatrix(box, fan)
    local sweep = FAN_SWEEP_DEGREES * (1 - fan)
    local grow = Lerp(math.Clamp(fan, 0, 1), START_SCALE, 1)
    local matrix = Matrix()

    matrix:Translate(Vector(box.pivotX, box.pivotY, 0))
    matrix:Rotate(Angle(0, TILT_DEGREES + sweep, 0))
    matrix:Scale(Vector(box.scale * grow, box.scale * grow, 1))
    matrix:Translate(Vector(-box.cornerX - ORIGIN, -box.cornerY - ORIGIN, 0))

    return matrix
end

local function drawBody()
    local width, height = Phone.W + BEZEL * 2, Phone.H + BEZEL * 2
    local left, top = ORIGIN - BEZEL, ORIGIN - BEZEL

    D.Round(left + 7, top + 12, width, height, BODY_RADIUS, SHADOW)
    D.Round(left - 2, top - 2, width + 4, height + 4, BODY_RADIUS + 2, BODY_EDGE)
    D.Round(left, top, width, height, BODY_RADIUS, BODY)
    D.Round(ORIGIN + Phone.W / 2 - 36, top + 4, 72, 7, 3, SPEAKER)
    D.Circle(ORIGIN + Phone.W / 2 + 52, top + 8, 5, SPEAKER, 14)
end

local function drawScreen()
    local r = SCREEN_RADIUS
    local left, top = ORIGIN, ORIGIN
    local right, bottom = ORIGIN + Phone.W, ORIGIN + Phone.H

    surface.SetMaterial(Phone.UIMat)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawTexturedRectUV(left, top, Phone.W, Phone.H, 0, 0, SCREEN_UV, SCREEN_UV)
    draw.NoTexture()

    cornerWedge(left, top, left + r, top + r, 180, BODY)
    cornerWedge(right, top, right - r, top + r, 270, BODY)
    cornerWedge(right, bottom, right - r, bottom - r, 0, BODY)
    cornerWedge(left, bottom, left + r, bottom - r, 90, BODY)
end

local function shouldDraw()
    if not Phone.FlatActive or progress <= 0.001 or Phone.Shooting then return false end

    local app = Phone.Current

    return not (app and app.ViewOverride)
end

hook.Add("HUDPaint", "DuckIFruit.FlatPhone", function()
    local fan = easeOutBack(updateProgress())

    if not shouldDraw() then return end

    local box = layout()

    cam.PushModelMatrix(phoneMatrix(box, fan))
    surface.SetAlphaMultiplier(math.Clamp(progress * 1.8, 0, 1))

    local ok, err = pcall(function()
        drawBody()
        drawScreen()
    end)

    surface.SetAlphaMultiplier(1)
    cam.PopModelMatrix()

    if not ok and not Phone.FlatDrawFailed then
        Phone.FlatDrawFailed = true
        Phone:Error("failed to draw the 2D phone: " .. tostring(err))
    end
end)

concommand.Add("ifruit_flatinfo", function()
    local box = layout()

    Phone:Print(string.format(
        "2D choice: server forces 2D=%s, your ifruit_flat=%s, your ifruit_ignoreforce=%s, model unsupported=%s, result=%s",
        tostring(GetGlobalBool("IFruitForce2D", false)),
        tostring(GetConVar("ifruit_flat"):GetBool()),
        tostring(GetConVar("ifruit_ignoreforce"):GetBool()),
        tostring(modelUnsupported(LocalPlayer())),
        tostring(Phone.ResolveFlatMode(LocalPlayer()))
    ))

    Phone:Print(string.format(
        "2D phone: active=%s progress=%.2f screen=%dx%d scale=%.3f pivot=%.0f,%.0f left edge=%.0f",
        tostring(Phone.FlatActive), progress, ScrW(), ScrH(), box.scale, box.pivotX, box.pivotY, box.leftEdge
    ))
end, nil, "Shows the position and size of the 2D phone (for diagnosing)")
