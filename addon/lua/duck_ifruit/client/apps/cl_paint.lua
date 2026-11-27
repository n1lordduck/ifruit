local Phone = DuckIFruit
local D = Phone.Draw
local C = Phone.Colors

local CANVAS_W, CANVAS_H = Phone.PhotoW, Phone.PhotoH
local HEADER_HEIGHT = 96
local CANVAS_MARGIN = 12
local CANVAS_TOP = 102
local PALETTE_TOP = 628
local PALETTE_COLUMNS = 6
local PALETTE_STEP = 62
local PALETTE_RADIUS = 20

local BASE_SPEED, TOP_SPEED, RAMP_SECONDS = 130, 440, 0.9
local MOUSE_SCALE = 0.6
local BRUSH_SIZES = { 4, 8, 14, 26 }
local MAX_POINTS_PER_STROKE = 1500
local MAX_STROKES = 300
local SAVE_QUALITIES = { 90, 78, 66, 54, 44 }
local SAVE_TARGET_BYTES = 58000
local CLEAR_CONFIRM_SECONDS = 3
local LEAVE_CONFIRM_SECONDS = 3

local PALETTE = {
    Color(20, 20, 24), Color(255, 255, 255), Color(235, 64, 52), Color(255, 150, 40), Color(255, 214, 51), Color(76, 187, 82),
    Color(38, 186, 176), Color(52, 120, 246), Color(124, 77, 255), Color(236, 94, 170), Color(139, 92, 55), Color(150, 156, 168),
}

local WHITE = Color(255, 255, 255)

local canvasTarget = GetRenderTarget("IFruitPaint", CANVAS_W, CANVAS_H)

local canvasMaterial = CreateMaterial("IFruitPaintMat", "UnlitGeneric", {
    ["$basetexture"] = canvasTarget:GetName(),
    ["$vertexcolor"] = 1,
    ["$vertexalpha"] = 1,
})

local Paint = {
    Name = "app.paint",
    Order = 5.5,
    StatusDark = true,
    UIFps = 60,
}

local state = {
    cursorX = CANVAS_W / 2,
    cursorY = CANVAS_H / 2,
    penDown = false,
    colorIndex = 1,
    sizeIndex = 2,
    eraser = false,
    strokes = {},
    current = nil,
    pending = {},
    redraw = true,
    holdStarted = nil,
    saveRequested = false,
    clearArmedUntil = 0,
    leaveArmedUntil = 0,
    dirty = false,
}

local function backgroundColor()
    for index = #state.strokes, 1, -1 do
        if state.strokes[index].kind == "fill" then return state.strokes[index].color end
    end

    return WHITE
end

local function brushColor()
    if state.eraser then return backgroundColor() end

    return PALETTE[state.colorIndex]
end

local function brushSize()
    return BRUSH_SIZES[state.sizeIndex]
end

local function paintDot(x, y, size, color)
    D.Circle(x, y, size / 2, color, 14)
end

local function paintSegment(from, to, size, color)
    local dx, dy = to.x - from.x, to.y - from.y
    local distance = math.sqrt(dx * dx + dy * dy)
    local step = math.max(1, size * 0.35)
    local count = math.max(1, math.ceil(distance / step))

    for i = 0, count do
        local t = i / count

        paintDot(from.x + dx * t, from.y + dy * t, size, color)
    end
end

local function replayStroke(stroke)
    if stroke.kind == "fill" then
        D.Rect(0, 0, CANVAS_W, CANVAS_H, stroke.color)

        return
    end

    local points = stroke.points

    paintDot(points[1].x, points[1].y, stroke.size, stroke.color)

    for index = 2, #points do
        paintSegment(points[index - 1], points[index], stroke.size, stroke.color)
    end
end

local function applyOp(op)
    if op.kind == "dot" then
        paintDot(op.x, op.y, op.size, op.color)
    else
        paintSegment(op.from, op.to, op.size, op.color)
    end
end

local function flushCanvas()
    if not state.redraw and #state.pending == 0 then return end

    render.PushRenderTarget(canvasTarget)

    if state.redraw then
        render.Clear(WHITE.r, WHITE.g, WHITE.b, 255, true, true)
    end

    cam.Start2D()

    if state.redraw then
        for _, stroke in ipairs(state.strokes) do
            replayStroke(stroke)
        end
    else
        for _, op in ipairs(state.pending) do
            applyOp(op)
        end
    end

    cam.End2D()
    render.PopRenderTarget()

    state.redraw = false
    state.pending = {}
end

hook.Add("PreRender", "DuckIFruit.PaintCanvas", function()
    if Phone.Anim <= 0.001 then return end

    flushCanvas()
end)

local function closeStroke()
    state.current = nil
end

local function openStroke()
    state.dirty = true

    if #state.strokes >= MAX_STROKES then table.remove(state.strokes, 1) end

    local point = { x = state.cursorX, y = state.cursorY }

    state.current = { kind = "stroke", color = brushColor(), size = brushSize(), points = { point } }
    state.strokes[#state.strokes + 1] = state.current

    state.pending[#state.pending + 1] = { kind = "dot", x = point.x, y = point.y, size = state.current.size, color = state.current.color }
end

local function extendStroke(oldX, oldY)
    local stroke = state.current

    if not stroke then return end

    if #stroke.points >= MAX_POINTS_PER_STROKE then
        closeStroke()
        openStroke()

        return
    end

    local point = { x = state.cursorX, y = state.cursorY }

    stroke.points[#stroke.points + 1] = point

    state.pending[#state.pending + 1] = {
        kind = "segment",
        from = { x = oldX, y = oldY },
        to = point,
        size = stroke.size,
        color = stroke.color,
    }
end

local function heldDirection()
    local x, y = 0, 0

    if input.IsKeyDown(KEY_LEFT) then x = x - 1 end
    if input.IsKeyDown(KEY_RIGHT) then x = x + 1 end
    if input.IsKeyDown(KEY_UP) then y = y - 1 end
    if input.IsKeyDown(KEY_DOWN) then y = y + 1 end

    return x, y
end

local function currentSpeed(now)
    state.holdStarted = state.holdStarted or now

    local ramp = math.Clamp((now - state.holdStarted) / RAMP_SECONDS, 0, 1)

    return Lerp(ramp, BASE_SPEED, TOP_SPEED)
end

local function canMove()
    return Phone.IsOpen and Phone.Current == Paint and not Phone.Input and not IsValid(vgui.GetKeyboardFocus()) and Phone.Anim > 0.5
end

local function moveCursorBy(dx, dy)
    local oldX, oldY = state.cursorX, state.cursorY

    state.cursorX = math.Clamp(state.cursorX + dx, 0, CANVAS_W)
    state.cursorY = math.Clamp(state.cursorY + dy, 0, CANVAS_H)

    if state.penDown then extendStroke(oldX, oldY) end
end

hook.Add("Think", "DuckIFruit.PaintMove", function()
    if not canMove() then
        state.holdStarted = nil

        return
    end

    local dx, dy = heldDirection()

    if dx == 0 and dy == 0 then
        state.holdStarted = nil
        return
    end

    local length = math.sqrt(dx * dx + dy * dy)
    local travel = currentSpeed(RealTime()) * FrameTime() / length

    moveCursorBy(dx * travel, dy * travel)
end)

local function togglePen()
    state.penDown = not state.penDown

    if state.penDown then
        openStroke()
    else
        closeStroke()
    end
end

local function undo()
    closeStroke()

    if #state.strokes == 0 then return end

    table.remove(state.strokes)
    state.redraw = true
    state.dirty = true

    if state.penDown then openStroke() end
end

local function fillCanvas()
    closeStroke()

    state.strokes[#state.strokes + 1] = { kind = "fill", color = PALETTE[state.colorIndex] }
    state.redraw = true
    state.dirty = true

    if state.penDown then openStroke() end
end

local function clearCanvas()
    if state.clearArmedUntil < CurTime() then
        state.clearArmedUntil = CurTime() + CLEAR_CONFIRM_SECONDS
        Phone.Toast(Phone.L("app.paint"), Phone.L("paint.clearAgain"))

        return
    end

    state.clearArmedUntil = 0
    state.strokes = {}
    state.current = nil
    state.redraw = true
    state.dirty = false

    if state.penDown then openStroke() end

    Phone.Toast(Phone.L("app.paint"), Phone.L("paint.cleared"))
end

local function cycleColor()
    state.colorIndex = state.colorIndex % #PALETTE + 1
    state.eraser = false

    if state.penDown then closeStroke() openStroke() end
end

local function cycleSize()
    state.sizeIndex = state.sizeIndex % #BRUSH_SIZES + 1

    if state.penDown then closeStroke() openStroke() end
end

local function toggleEraser()
    state.eraser = not state.eraser

    if state.penDown then closeStroke() openStroke() end
end

local function freeFileName()
    local stamp = os.time()

    while file.Exists(Phone.PhotoPath(stamp .. "_normal.jpg"), "DATA") do
        stamp = stamp + 1
    end

    return stamp .. "_normal.jpg"
end

local function captureCanvas()
    local best

    for _, quality in ipairs(SAVE_QUALITIES) do
        local data = render.Capture({ format = "jpeg", quality = quality, x = 0, y = 0, w = CANVAS_W, h = CANVAS_H })

        if data then
            best = data
            if #data <= SAVE_TARGET_BYTES then break end
        end
    end

    return best
end

local function saveToGallery()
    render.PushRenderTarget(canvasTarget)

    local data = captureCanvas()

    render.PopRenderTarget()

    if not data then
        Phone.Toast(Phone.L("app.paint"), Phone.L("paint.saveFailed"))
        return
    end

    local name = freeFileName()

    file.Write(Phone.PhotoPath(name), data)
    Phone.PhotoMats[name] = nil

    Phone.Thumbs.Make({
        source = Phone.PhotoPath(name),
        dest = Phone.PhotoThumbPath(name),
        width = Phone.Media.PhotoThumb.width,
        height = Phone.Media.PhotoThumb.height,
    })

    state.dirty = false

    surface.PlaySound("npc/scanner/scanner_photo1.wav")
    Phone.Toast(Phone.L("app.paint"), Phone.L("paint.saved"))
end

hook.Add("PostRender", "DuckIFruit.PaintSave", function()
    if not state.saveRequested then return end

    state.saveRequested = false
    saveToGallery()
end)

local function canvasRect(w)
    local side = (w - CANVAS_MARGIN * 2) / CANVAS_W

    return CANVAS_MARGIN, CANVAS_TOP, CANVAS_W * side, CANVAS_H * side, side
end

local function drawCanvas(w)
    local x, y, width, height = canvasRect(w)

    D.Round(x - 3, y - 3, width + 6, height + 6, 8, Color(40, 44, 56))
    surface.SetMaterial(canvasMaterial)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawTexturedRect(x, y, width, height)
    draw.NoTexture()
end

local function drawCursor(w)
    local x, y, _, _, scale = canvasRect(w)
    local cx, cy = x + state.cursorX * scale, y + state.cursorY * scale
    local radius = math.max(4, brushSize() * scale / 2)
    local ring = state.penDown and Color(255, 255, 255) or Color(20, 20, 24)

    D.Circle(cx, cy, radius + 2, ring, 20)
    D.Circle(cx, cy, math.max(1, radius - 1), brushColor(), 20)

    if not state.penDown then
        D.Circle(cx, cy, 2, ring, 8)
    end
end

local function drawHeader(w)
    D.Rect(0, 0, w, HEADER_HEIGHT, C.card)
    D.Text(Phone.L("app.paint"), "IFruit_22B", 24, 52, C.text)

    local status = Phone.L(state.penDown and "paint.penDown" or "paint.penUp")
    local tool = state.eraser and Phone.L("paint.eraser") or Phone.L("paint.brush", brushSize())

    D.Text(status, "IFruit_13", w - 24, 48, state.penDown and C.blue or C.muted, TEXT_ALIGN_RIGHT)
    D.Text(tool, "IFruit_13", w - 24, 68, C.muted, TEXT_ALIGN_RIGHT)
end

local function drawPalette(w)
    local totalWidth = (PALETTE_COLUMNS - 1) * PALETTE_STEP
    local startX = (w - totalWidth) / 2

    for index, color in ipairs(PALETTE) do
        local column = (index - 1) % PALETTE_COLUMNS
        local row = math.floor((index - 1) / PALETTE_COLUMNS)
        local cx, cy = startX + column * PALETTE_STEP, PALETTE_TOP + row * 56 + PALETTE_RADIUS

        if index == state.colorIndex and not state.eraser then
            D.Circle(cx, cy, PALETTE_RADIUS + 5, C.blue, 24)
        end

        D.Circle(cx, cy, PALETTE_RADIUS + 1, Color(120, 124, 136), 24)
        D.Circle(cx, cy, PALETTE_RADIUS - 1, color, 24)
    end
end

function Paint.Draw(w, h)
    D.Rect(0, 0, w, h, Color(242, 243, 248))
    drawCanvas(w)
    drawCursor(w)
    drawHeader(w)
    drawPalette(w)
end

function Paint.Hints()
    local hints = {
        { "hint.paintPen", "ENTER" },
        { "hint.move", "key.arrows" },
        { "hint.paintColor", "C" },
        { "hint.paintSize", "B" },
        { "hint.paintEraser", "E" },
        { "hint.paintFill", "F" },
        { "hint.paintUndo", "Z" },
        { "hint.paintSave", "S" },
        { "hint.paintClear", "DELETE" },
        { "hint.exit", "BACKSPACE" },
    }

    if state.penDown then
        table.insert(hints, 3, { "hint.paintMouse", "key.mouse" })
    end

    return hints
end

---@param dx number mouse counts moved since the last frame
---@param dy number
---@return boolean consumed true while the pen is down, so the camera does not orbit
function Paint.MouseMove(dx, dy)
    if not state.penDown or not canMove() then return false end

    moveCursorBy(dx * MOUSE_SCALE, dy * MOUSE_SCALE)

    return true
end

local KEY_ACTIONS = {
    [KEY_C] = cycleColor,
    [KEY_B] = cycleSize,
    [KEY_E] = toggleEraser,
    [KEY_F] = fillCanvas,
    [KEY_Z] = undo,
    [KEY_DELETE] = clearCanvas,
    [KEY_S] = function() state.saveRequested = true end,
}

function Paint.Key(name, key)
    if name == "enter" then
        togglePen()

        return
    end

    local action = KEY_ACTIONS[key]

    if action then action() end
end

---@return number strokes currently on the canvas
function Paint.StrokeCount()
    return #state.strokes
end

function Paint.Back()
    if not state.dirty or #state.strokes == 0 then return false end

    if state.leaveArmedUntil >= CurTime() then
        state.leaveArmedUntil = 0
        return false
    end

    state.leaveArmedUntil = CurTime() + LEAVE_CONFIRM_SECONDS
    Phone.Toast(Phone.L("app.paint"), Phone.L("paint.leaveAgain"))

    return true
end

function Paint.Close()
    closeStroke()
    state.penDown = false
    state.holdStarted = nil
end

function Paint.Icon(x, y, r)
    D.Circle(x, y, r, Color(255, 160, 60))
    D.Circle(x - r * 0.38, y - r * 0.1, r * 0.2, Color(235, 64, 52), 12)
    D.Circle(x + r * 0.05, y - r * 0.42, r * 0.2, Color(255, 214, 51), 12)
    D.Circle(x + r * 0.42, y - r * 0.05, r * 0.2, Color(52, 120, 246), 12)
    D.Circle(x + r * 0.05, y + r * 0.38, r * 0.2, Color(76, 187, 82), 12)
end

Phone.RegisterApp("paint", Paint)
