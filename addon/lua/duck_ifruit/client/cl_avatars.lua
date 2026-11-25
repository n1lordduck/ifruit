local Phone = DuckIFruit
local D = Phone.Draw

Phone.Avatars = Phone.Avatars or {}

local Avatars = Phone.Avatars

local SOURCE_SIZE = 64
local MAX_PANELS = 64
local OFFSCREEN = -4096

local FALLBACK_COLORS = {
    Color(150, 70, 230),
    Color(255, 90, 140),
    Color(60, 170, 200),
    Color(230, 150, 50),
    Color(0, 168, 132),
}

local panels = {}
local order = {}
local used = {}

---@param key any
---@return boolean
function Avatars.IsSteamKey(key)
    return isstring(key) and string.match(key, "^7656%d+$") ~= nil
end

local function touch(key)
    used[key] = (used[key] or 0) + 1
    order[#order + 1] = key
end

local function evictOldest()
    while table.Count(panels) > MAX_PANELS and #order > 0 do
        local key = table.remove(order, 1)

        used[key] = (used[key] or 1) - 1

        if used[key] <= 0 then
            used[key] = nil

            if IsValid(panels[key]) then panels[key]:Remove() end

            panels[key] = nil
        end
    end

    if #order > MAX_PANELS * 8 then
        order = {}

        for key in pairs(panels) do
            order[#order + 1] = key
            used[key] = 1
        end
    end
end

local function createPanel(key, size)
    local panel = vgui.Create("AvatarImage")

    panel:SetPos(OFFSCREEN, OFFSCREEN)
    panel:SetSize(size, size)
    panel:SetPaintedManually(true)
    panel:SetSteamID(key, SOURCE_SIZE)
    panel:InvalidateLayout(true)

    return panel
end

local function cacheKey(key, size)
    return key .. "@" .. size
end

---@param key string SteamID64
---@param size number display size in pixels, rounded to an even number
---@return Panel|nil
function Avatars.Get(key, size)
    if not Avatars.IsSteamKey(key) then return nil end

    size = math.max(8, 2 * math.floor((size or SOURCE_SIZE) / 2))

    local id = cacheKey(key, size)
    local panel = panels[id]

    if not IsValid(panel) then
        panel = createPanel(key, size)
        panels[id] = panel
    end

    touch(id)
    evictOldest()

    return panel
end

---@return number
function Avatars.Count()
    return table.Count(panels)
end

function Avatars.Clear()
    for key, panel in pairs(panels) do
        if IsValid(panel) then panel:Remove() end

        panels[key] = nil
    end

    order = {}
    used = {}
end

local function fallbackColor(name)
    local sum = 0

    for i = 1, #name do
        sum = sum + string.byte(name, i)
    end

    return FALLBACK_COLORS[sum % #FALLBACK_COLORS + 1]
end

local function firstLetter(name)
    local stop = utf8.offset(name, 2)

    return string.sub(name, 1, stop and stop - 1 or 1)
end

local function drawFallback(cx, cy, radius, name)
    D.Circle(cx, cy, radius, fallbackColor(name))
    D.Text(string.upper(firstLetter(name)), "IFruit_18B", cx, cy, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

---@param key string|nil SteamID64
---@param cx number
---@param cy number
---@param radius number
---@param name string
---@param backdrop table color behind the avatar, used to round the corners
function Avatars.Draw(key, cx, cy, radius, name, backdrop)
    name = name or "?"

    drawFallback(cx, cy, radius, name)

    local size = 2 * math.floor(radius)
    local panel = Avatars.Get(key, size)

    if not panel then return end

    local left, top = cx - size / 2, cy - size / 2

    render.SetScissorRect(left, top, left + size, top + size, true)
    panel:PaintAt(left, top)
    render.SetScissorRect(0, 0, 0, 0, false)

    D.CircleCrop(left, top, size, backdrop)
end

hook.Add("ShutDown", "DuckIFruit.AvatarsClear", Avatars.Clear)
