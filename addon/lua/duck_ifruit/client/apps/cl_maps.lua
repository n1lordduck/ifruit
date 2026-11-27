local Phone = DuckIFruit
local D = Phone.Draw
local C = Phone.Colors

local MAP_SIZE = 512
local CAMERA_RISE = 3500
local CEILING_MARGIN = 24
local MIN_RISE = 300
local LAND = Color(232, 228, 216)
local HAZE = Color(255, 250, 238, 70)
local CARD = Color(255, 255, 255, 245)
local INK = Color(32, 33, 36)
local INK_SOFT = Color(95, 99, 104)
local GOOGLE_BLUE = Color(66, 133, 244)

local Maps = {
    Name = "app.maps",
    Order = 6,
    FullScreen = true,
    Range = 1500,
    Active = false,
    NextRender = 0,
}

---@return boolean false when the server turned the Maps app off
function Phone.MapAvailable()
    return GetGlobalBool("IFruitMapEnabled", true)
end

---@return boolean false when the server hides other players on the map
function Phone.MapPlayersAllowed()
    return GetGlobalBool("IFruitMapPlayers", true)
end

local function playersShown()
    return Phone.MapPlayersAllowed() and GetConVar("ifruit_mapplayers"):GetBool()
end

function Maps.Hidden()
    return not Phone.MapAvailable()
end

local function mapTarget()
    return GetRenderTarget("IFruitMap", MAP_SIZE, MAP_SIZE)
end

local mapMat = CreateMaterial("IFruitMapMat", "UnlitGeneric", {
    ["$basetexture"] = mapTarget():GetName(),
    ["$vertexcolor"] = 1,
})

local function cameraHeight(ply)
    local from = ply:GetPos()
    local trace = util.TraceLine({
        start = from + Vector(0, 0, 8),
        endpos = from + Vector(0, 0, CAMERA_RISE),
        mask = MASK_SOLID_BRUSHONLY,
    })

    local rise = trace.Hit and trace.HitPos.z - from.z - CEILING_MARGIN or CAMERA_RISE

    return from + Vector(0, 0, math.max(MIN_RISE, rise))
end

local function mapView()
    local ply = LocalPlayer()
    local r = Maps.Range
    local origin = cameraHeight(ply)

    return {
        origin = origin,
        angles = Angle(90, 0, 0),
        x = 0,
        y = 0,
        w = MAP_SIZE,
        h = MAP_SIZE,
        ortho = { left = -r, right = r, top = -r, bottom = r },
        znear = 1,
        zfar = CAMERA_RISE + 1500,
        drawviewmodel = false,
        drawhud = false,
        dopostprocess = false,
    }
end

local function renderMap()
    render.PushRenderTarget(mapTarget())
    render.Clear(LAND.r, LAND.g, LAND.b, 255, true, true)
    render.SetLightingMode(1)
    render.SetWriteDepthToDestAlpha(false)
    render.RenderView(mapView())
    render.SetWriteDepthToDestAlpha(true)
    render.SetLightingMode(0)
    render.PopRenderTarget()
end

hook.Add("PreRender", "IFruit_Maps", function()
    if not Maps.Active or CurTime() < Maps.NextRender then return end
    Maps.NextRender = CurTime() + 0.12
    renderMap()
end)

function Maps.Open()
    Maps.Active = true
    Maps.NextRender = 0
end

function Maps.Close()
    Maps.Active = false
end

local function worldToMap(pos, w, h)
    local center = LocalPlayer():GetPos()
    local half = w / 2
    local dx, dy = pos.x - center.x, pos.y - center.y

    return half - dy / Maps.Range * half, h / 2 - dx / Maps.Range * half
end

local function drawBlip(x, y, col, name)
    D.Circle(x, y, 8, color_white, 14)
    D.Circle(x, y, 6, col, 14)

    if name then
        D.Text(name, "IFruit_11", x + 1, y - 19, Color(255, 255, 255, 230), TEXT_ALIGN_CENTER)
        D.Text(name, "IFruit_11", x, y - 20, INK, TEXT_ALIGN_CENTER)
    end
end

local function drawSelf(w, h)
    local yaw = math.rad(LocalPlayer():EyeAngles().y)
    local cx, cy = w / 2, h / 2
    local dirX, dirY = -math.sin(yaw), -math.cos(yaw)
    local perpX, perpY = -dirY, dirX
    local pulse = 20 + 4 * math.sin(RealTime() * 2.5)

    D.Circle(cx, cy, pulse, Color(66, 133, 244, 60), 28)
    D.Circle(cx, cy, 11, color_white, 20)
    D.Circle(cx, cy, 8, GOOGLE_BLUE, 20)

    D.Poly({
        { x = cx + dirX * 22, y = cy + dirY * 22 },
        { x = cx + dirX * 12 + perpX * 6, y = cy + dirY * 12 + perpY * 6 },
        { x = cx + dirX * 12 - perpX * 6, y = cy + dirY * 12 - perpY * 6 },
    }, GOOGLE_BLUE)
end

function Maps.Draw(w, h)
    D.Rect(0, 0, w, h, LAND)

    surface.SetMaterial(mapMat)
    surface.SetDrawColor(255, 255, 255, 255)
    local side = w
    surface.DrawTexturedRect(0, (h - side) / 2, side, side)
    draw.NoTexture()

    D.Rect(0, 0, w, h, HAZE)

    if playersShown() then
        for _, ply in ipairs(player.GetAll()) do
            if ply ~= LocalPlayer() and ply:Alive() then
                local x, y = worldToMap(ply:GetPos(), w, h)
                if x > 0 and x < w and y > 0 and y < h then drawBlip(x, y, Color(255, 90, 140), Phone.Nick(ply)) end
            end
        end
    end

    drawSelf(w, h)

    D.Round(16, 14, w - 32, 62, 31, CARD)
    D.Circle(46, 45, 11, GOOGLE_BLUE, 20)
    D.Circle(46, 45, 4, color_white, 12)

    D.Text(Phone.L("app.maps"), "IFruit_18B", 70, 24, INK)
    D.Text(game.GetMap(), "IFruit_13", 70, 48, INK_SOFT)
    D.Text(Phone.L("maps.units", math.floor(Maps.Range)), "IFruit_13", w - 34, 36, INK_SOFT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

    if not playersShown() then
        D.Text(Phone.L("maps.playersOff"), "IFruit_11", w - 34, 54, INK_SOFT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end
end

function Maps.Hints()
    local hints = {
        { "hint.zoomIn", "key.up" },
        { "hint.zoomOut", "key.down" },
    }

    if Phone.MapPlayersAllowed() then hints[#hints + 1] = { "hint.mapPlayers", "P" } end

    hints[#hints + 1] = { "hint.exit", "BACKSPACE" }

    return hints
end

local function togglePlayers()
    if not Phone.MapPlayersAllowed() then
        Phone.Toast(Phone.L("app.maps"), Phone.L("maps.playersLocked"))

        return
    end

    RunConsoleCommand("ifruit_mapplayers", GetConVar("ifruit_mapplayers"):GetBool() and "0" or "1")
end

function Maps.Key(name, key)
    if name == "up" then Maps.Range = math.max(300, Maps.Range * 0.8) end
    if name == "down" then Maps.Range = math.min(8000, Maps.Range * 1.25) end
    if key == KEY_P then togglePlayers() end
end

Phone.RegisterApp("maps", Maps)
