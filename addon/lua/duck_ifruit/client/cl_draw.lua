DuckIFruit = DuckIFruit or {}
local Phone = DuckIFruit

Phone.W = 400
Phone.H = 800

local fontDefs = {
    { "IFruit_11", 14, 600 },
    { "IFruit_13", 17, 500 },
    { "IFruit_15", 19, 500 },
    { "IFruit_15B", 19, 800 },
    { "IFruit_18B", 23, 800 },
    { "IFruit_22B", 28, 800 },
    { "IFruit_30B", 38, 800 },
    { "IFruit_44B", 56, 800 },
}

for _, def in ipairs(fontDefs) do
    surface.CreateFont(def[1], { font = "Tahoma", size = def[2], weight = def[3], extended = true, antialias = true })
end

surface.CreateFont("IFruit_Hud", { font = "Tahoma", size = math.max(16, math.floor(ScrH() * 0.026)), weight = 800, extended = true, antialias = true })

Phone.Colors = {
    body = Color(236, 238, 242),
    bodyShade = Color(190, 194, 202),
    text = Color(20, 22, 30),
    textLight = Color(255, 255, 255),
    muted = Color(120, 126, 140),
    blue = Color(36, 112, 255),
    bubbleOther = Color(228, 230, 236),
    card = Color(255, 255, 255),
    like = Color(255, 70, 110),

    dark = {
        bg = Color(11, 20, 26),
        header = Color(31, 44, 52),
        surface = Color(24, 35, 42),
        selected = Color(38, 54, 64),
        accent = Color(37, 211, 102),
        incoming = Color(32, 44, 51),
        outgoing = Color(0, 92, 75),
        text = Color(233, 237, 239),
        muted = Color(134, 150, 160),
        input = Color(42, 57, 66),
    },
}

local D = {}
Phone.Draw = D

function D.Rect(x, y, w, h, col)
    surface.SetDrawColor(col)
    surface.DrawRect(x, y, w, h)
end

function D.Round(x, y, w, h, r, col)
    draw.RoundedBox(r, x, y, w, h, col)
end

function D.Text(text, font, x, y, col, ax, ay)
    draw.SimpleText(text, font, x, y, col, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_TOP)
end

function D.Poly(points, col)
    draw.NoTexture()
    surface.SetDrawColor(col)
    surface.DrawPoly(points)
end

function D.Circle(cx, cy, r, col, segments)
    segments = segments or 28
    local points = {}

    for i = 0, segments - 1 do
        local a = (i / segments) * math.pi * 2
        points[#points + 1] = { x = cx + math.sin(a) * r, y = cy - math.cos(a) * r }
    end

    D.Poly(points, col)
end

function D.VGradient(x, y, w, h, top, bottom, steps)
    steps = steps or 40
    local stepH = h / steps

    for i = 0, steps - 1 do
        local t = i / (steps - 1)
        surface.SetDrawColor(
            Lerp(t, top.r, bottom.r),
            Lerp(t, top.g, bottom.g),
            Lerp(t, top.b, bottom.b),
            Lerp(t, top.a or 255, bottom.a or 255)
        )
        surface.DrawRect(x, y + i * stepH, w, math.ceil(stepH) + 1)
    end
end

---@param qr table result of DuckIFruit.QR.Encode
---@param x number
---@param y number
---@param side number size of the white card
function D.QR(qr, x, y, side)
    local cells = qr.size + 4
    local cell = math.floor(side / cells)
    local total = cell * cells
    local startX = x + (side - total) / 2
    local startY = y + (side - total) / 2

    draw.RoundedBox(20, x, y, side, side, color_white)
    surface.SetDrawColor(0, 0, 0, 255)

    for row = 0, qr.size - 1 do
        local column = 0

        while column < qr.size do
            if qr.modules[row][column] == 1 then
                local runStart = column

                while column < qr.size and qr.modules[row][column] == 1 do
                    column = column + 1
                end

                surface.DrawRect(startX + (runStart + 2) * cell, startY + (row + 2) * cell, (column - runStart) * cell, cell)
            else
                column = column + 1
            end
        end
    end
end

local function widthOf(text)
    return (surface.GetTextSize(text))
end

local function breakLongWord(word, maxW)
    local pieces, piece = {}, ""

    for character in string.gmatch(word, utf8.charpattern) do
        if piece ~= "" and widthOf(piece .. character) > maxW then
            pieces[#pieces + 1] = piece
            piece = character
        else
            piece = piece .. character
        end
    end

    if piece ~= "" then pieces[#pieces + 1] = piece end

    return pieces
end

function D.Wrap(text, font, maxW)
    surface.SetFont(font)
    local lines, line = {}, ""

    for word in string.gmatch(tostring(text), "%S+") do
        local pieces = widthOf(word) > maxW and breakLongWord(word, maxW) or { word }

        for _, piece in ipairs(pieces) do
            local test = line == "" and piece or (line .. " " .. piece)

            if widthOf(test) > maxW and line ~= "" then
                lines[#lines + 1] = line
                line = piece
            else
                line = test
            end
        end
    end

    if line ~= "" then lines[#lines + 1] = line end
    return lines
end

function D.TimeAgo(ts)
    local diff = math.max(0, os.time() - (tonumber(ts) or 0))
    if diff < 60 then return Phone.L("time.now") end
    if diff < 3600 then return Phone.L("time.minutes", math.floor(diff / 60)) end
    if diff < 86400 then return Phone.L("time.hours", math.floor(diff / 3600)) end

    return Phone.L("time.days", math.floor(diff / 86400))
end

local function arcPoints(cx, cy, r, from, to, steps)
    local out = {}

    for i = 0, steps do
        local a = math.rad(Lerp(i / steps, from, to))
        out[#out + 1] = { x = cx + math.cos(a) * r, y = cy + math.sin(a) * r }
    end

    return out
end

local function cornerPoly(x, y, r, flipX, flipY)
    local pts = { { x = 0, y = 0 }, { x = r, y = 0 } }

    for _, p in ipairs(arcPoints(r, r, r, -90, -180, 8)) do pts[#pts + 1] = p end
    pts[#pts + 1] = { x = 0, y = r }
    local out = {}

    for _, p in ipairs(pts) do
        local px = flipX and (r - p.x) or p.x
        local py = flipY and (r - p.y) or p.y

        out[#out + 1] = { x = x + px, y = y + py }
    end

    if flipX ~= flipY then
        local reversed = {}
        for i = #out, 1, -1 do reversed[#reversed + 1] = out[i] end

        return reversed
    end

    return out
end

local function polyBothWindings(points, col)
    D.Poly(points, col)
    local reversed = {}
    for i = #points, 1, -1 do reversed[#reversed + 1] = points[i] end
    D.Poly(reversed, col)
end

function D.CornerMasks(w, h, r, col)
    polyBothWindings(cornerPoly(0, 0, r, false, false), col)
    polyBothWindings(cornerPoly(w - r, 0, r, true, false), col)
    polyBothWindings(cornerPoly(0, h - r, r, false, true), col)
    polyBothWindings(cornerPoly(w - r, h - r, r, true, true), col)
end

---@param x number
---@param y number
---@param size number square side
---@param col table backdrop color painted over the square corners
function D.CircleCrop(x, y, size, col)
    local r = size / 2

    polyBothWindings(cornerPoly(x, y, r, false, false), col)
    polyBothWindings(cornerPoly(x + r, y, r, true, false), col)
    polyBothWindings(cornerPoly(x, y + r, r, false, true), col)
    polyBothWindings(cornerPoly(x + r, y + r, r, true, true), col)
end

local HEART_STEPS = 28
local heartShape

local function buildHeartShape()
    local out = {}

    for i = 0, HEART_STEPS do
        local t = i / HEART_STEPS * math.pi * 2
        local hx = 16 * math.sin(t) ^ 3
        local hy = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)

        out[#out + 1] = { x = hx / 17, y = -hy / 17 }
    end

    return out
end

---@param cx number
---@param cy number
---@param size number width of the heart
---@param col table
function D.Heart(cx, cy, size, col)
    heartShape = heartShape or buildHeartShape()

    local half = size / 2
    local centerY = cy + size * 0.04

    for i = 1, #heartShape - 1 do
        local a, b = heartShape[i], heartShape[i + 1]

        polyBothWindings({
            { x = cx, y = centerY },
            { x = cx + a.x * half, y = cy + a.y * half },
            { x = cx + b.x * half, y = cy + b.y * half },
        }, col)
    end
end

---@param cx number
---@param cy number
---@param size number
---@param thickness number
---@param col table
---@param backdrop table fill color inside the outline
function D.HeartOutline(cx, cy, size, thickness, col, backdrop)
    D.Heart(cx, cy, size, col)
    D.Heart(cx, cy + thickness * 0.15, size - thickness * 2, backdrop)
end

local glyphs = {}
D.Glyphs = glyphs

function glyphs.whatup(cx, cy, r)
    D.Circle(cx, cy, r, Color(28, 150, 255))
    D.Round(cx - r * 0.55, cy - r * 0.42, r * 1.1, r * 0.8, 8, color_white)
    for i = -1, 1 do D.Circle(cx + i * r * 0.28, cy - r * 0.02, r * 0.09, Color(28, 150, 255), 10) end
end

function glyphs.contacts(cx, cy, r)
    D.Circle(cx, cy, r, Color(52, 190, 90))
    D.Circle(cx, cy - r * 0.2, r * 0.22, color_white, 16)
    D.Round(cx - r * 0.4, cy + r * 0.12, r * 0.8, r * 0.38, 10, color_white)
end

function glyphs.phone(cx, cy, r)
    D.Circle(cx, cy, r, Color(52, 190, 90))

    for step = 0, 8 do
        local angle = math.rad(200 + step * 16)

        D.Circle(cx + math.cos(angle) * r * 0.42 + r * 0.04, cy - math.sin(angle) * r * 0.42 + r * 0.04, r * 0.11, color_white, 8)
    end

    D.Circle(cx - r * 0.38, cy - r * 0.3, r * 0.2, color_white, 12)
    D.Circle(cx + r * 0.3, cy + r * 0.36, r * 0.2, color_white, 12)
end

function glyphs.camera(cx, cy, r)
    D.Circle(cx, cy, r, Color(18, 18, 20))
    D.Round(cx - r * 0.55, cy - r * 0.32, r * 1.1, r * 0.78, 6, color_white)
    D.Round(cx - r * 0.2, cy - r * 0.48, r * 0.4, r * 0.2, 4, color_white)
    D.Circle(cx, cy + r * 0.07, r * 0.26, Color(18, 18, 20), 18)
end

function glyphs.snapmatic(cx, cy, r)
    D.Circle(cx, cy, r, Color(150, 70, 230))
    D.Circle(cx + r * 0.3, cy + r * 0.3, r * 0.7, Color(255, 90, 140))
    D.Round(cx - r * 0.5, cy - r * 0.5, r, r, 8, color_white)
    D.Circle(cx, cy, r * 0.28, Color(150, 70, 230), 16)
end

function glyphs.photos(cx, cy, r)
    D.Circle(cx, cy, r, color_white)
    local cols = { Color(255, 90, 90), Color(255, 180, 50), Color(250, 230, 60), Color(70, 200, 110), Color(60, 150, 255), Color(170, 90, 240) }

    for i = 0, 5 do
        local a = math.rad(i * 60)
        D.Circle(cx + math.cos(a) * r * 0.38, cy + math.sin(a) * r * 0.38, r * 0.3, cols[i + 1], 14)
    end
end

function glyphs.maps(cx, cy, r)
    D.Circle(cx, cy, r, Color(60, 190, 120))
    D.Circle(cx, cy - r * 0.15, r * 0.34, color_white, 18)
    D.Poly({
        { x = cx - r * 0.3, y = cy - r * 0.05 },
        { x = cx + r * 0.3, y = cy - r * 0.05 },
        { x = cx, y = cy + r * 0.55 },
    }, color_white)
    D.Circle(cx, cy - r * 0.15, r * 0.12, Color(60, 190, 120), 10)
end

function glyphs.weather(cx, cy, r)
    D.Circle(cx, cy, r, Color(70, 170, 255))
    D.Circle(cx - r * 0.2, cy - r * 0.2, r * 0.3, Color(255, 220, 70), 18)
    D.Circle(cx - r * 0.15, cy + r * 0.2, r * 0.25, color_white, 14)
    D.Circle(cx + r * 0.15, cy + r * 0.12, r * 0.32, color_white, 14)
    D.Round(cx - r * 0.4, cy + r * 0.2, r * 0.85, r * 0.25, 8, color_white)
end

function glyphs.settings(cx, cy, r)
    D.Circle(cx, cy, r, Color(130, 134, 144))

    for i = 0, 7 do
        local a = math.rad(i * 45)
        D.Circle(cx + math.cos(a) * r * 0.5, cy + math.sin(a) * r * 0.5, r * 0.14, color_white, 8)
    end

    D.Circle(cx, cy, r * 0.46, color_white, 20)
    D.Circle(cx, cy, r * 0.2, Color(130, 134, 144), 14)
end

function glyphs.waink(cx, cy, r)
    D.Circle(cx, cy, r, Color(255, 70, 120))
    local heights = { 0.5, 0.9, 0.65, 0.35 }

    for i, hgt in ipairs(heights) do
        D.Round(cx - r * 0.55 + (i - 1) * r * 0.3, cy - r * hgt * 0.5, r * 0.18, r * hgt, 4, color_white)
    end
end

function glyphs.buckme(cx, cy, r)
    D.Circle(cx, cy, r, Color(40, 170, 90))
    D.Text("$", "IFruit_30B", cx, cy, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

function glyphs.reminders(cx, cy, r)
    D.Circle(cx, cy, r, Color(120, 90, 240))
    D.Round(cx - r * 0.45, cy - r * 0.5, r * 0.9, r, 8, color_white)

    for i = 0, 2 do
        D.Circle(cx - r * 0.25, cy - r * 0.28 + i * r * 0.28, r * 0.07, Color(120, 90, 240), 8)
        D.Round(cx - r * 0.1, cy - r * 0.32 + i * r * 0.28, r * 0.42, r * 0.08, 3, Color(120, 90, 240))
    end
end

function D.Glyph(id, cx, cy, r)
    local fn = glyphs[id]
    if fn then fn(cx, cy, r) else D.Circle(cx, cy, r, Color(90, 90, 100)) end
end
