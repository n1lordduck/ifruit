local Phone = DuckIFruit
local D = Phone.Draw

local Shade = { Id = "shade", Name = "app.shade", FullScreen = true, Sel = 1, Scroll = 0 }

Phone.Shade = Shade

local COLS = 3
local TILE_W, TILE_H = 108, 92
local TILE_GAP = 12
local TILES_TOP = 130
local SLIDER_ROW = 6
local FIRST_NOTIFICATION = 7
local NOTE_H = 64
local BRIGHTNESS_STEP = 0.1
local BRIGHTNESS_MIN, BRIGHTNESS_MAX = 0.3, 1
local SLIDE_SECONDS = 0.3
local SLIDE_DIM = 110

local ON = Color(60, 130, 255)
local OFF = Color(255, 255, 255, 30)
local WHITE = Color(255, 255, 255)
local SOFT = Color(255, 255, 255, 160)

local function lockNow()
    if Phone.Lock.Mode() == "none" then
        Phone.Toast(Phone.L("app.settings"), Phone.L("shade.noLock"))
        return
    end

    Phone.Locked = true
    Phone.CloseShade()
    Phone.RequestRedraw()
end

local function openSettings()
    Phone.CloseShade()
    Phone.OpenApp("settings")
end

local tiles = {
    { label = "shade.airplane", flag = "airplane" },
    { label = "shade.dnd", flag = "dnd" },
    { label = "shade.silent", flag = "silent" },
    { label = "shade.lock", action = lockNow },
    { label = "shade.settings", action = openSettings },
}

local function slideProgress()
    if not Shade.SlideStart then return 1 end

    return math.Clamp((RealTime() - Shade.SlideStart) / SLIDE_SECONDS, 0, 1)
end

---@return boolean true while the panel is sliding in or out
function Shade.Sliding()
    return Shade.SlideStart ~= nil and slideProgress() < 1
end

function Phone.OpenShade()
    Shade.Sel = 1
    Shade.Scroll = 0
    Shade.Closing = false
    Shade.SlideStart = Phone.IsOpen == true and RealTime() or nil
    Phone.ShadeOpen = true

    Phone.RequestRedraw()
end

function Phone.CloseShade()
    if Phone.ShadeOpen and Phone.IsOpen == true then
        Shade.Closing = true
        Shade.SlideStart = RealTime()
    end

    Phone.ShadeOpen = false

    Phone.RequestRedraw()
end

Phone.AddOverlay("shade", function()
    if Phone.ShadeOpen then return Shade end

    if Shade.Closing and Shade.Sliding() then return Shade end

    Shade.Closing = false

    return nil
end, 50)

hook.Add("DuckIFruitClosed", "DuckIFruit.CloseShade", function()
    Phone.ShadeOpen = false
    Shade.Closing = false
    Shade.SlideStart = nil
end)

local function tileOn(tile)
    return tile.flag ~= nil and Phone.Sys.Get(tile.flag)
end

local function drawTile(index, tile)
    local col, row = (index - 1) % COLS, math.floor((index - 1) / COLS)
    local x = 22 + col * (TILE_W + TILE_GAP)
    local y = TILES_TOP + row * (TILE_H + TILE_GAP)
    local on = tileOn(tile)

    D.Round(x, y, TILE_W, TILE_H, 20, on and ON or OFF)

    if Shade.Sel == index then
        D.Round(x - 3, y - 3, TILE_W + 6, TILE_H + 6, 22, Color(255, 255, 255, 60))
        D.Round(x, y, TILE_W, TILE_H, 20, on and ON or Color(60, 66, 84))
    end

    D.Text(Phone.L(tile.label), "IFruit_13", x + TILE_W / 2, y + TILE_H / 2, WHITE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    if tile.flag then
        D.Text(Phone.L(on and "shade.on" or "shade.off"), "IFruit_11", x + TILE_W / 2, y + TILE_H - 22, SOFT, TEXT_ALIGN_CENTER)
    end
end

local function brightness()
    return GetConVar("ifruit_brightness"):GetFloat()
end

local function drawSlider(w)
    local y = TILES_TOP + 2 * (TILE_H + TILE_GAP) + 6
    local fraction = (brightness() - BRIGHTNESS_MIN) / (BRIGHTNESS_MAX - BRIGHTNESS_MIN)

    D.Text(Phone.L("shade.brightness"), "IFruit_13", 28, y, SOFT)
    D.Round(28, y + 26, w - 56, 14, 7, Shade.Sel == SLIDER_ROW and Color(255, 255, 255, 70) or OFF)
    D.Round(28, y + 26, math.max(14, (w - 56) * fraction), 14, 7, ON)
end

local function notificationsTop()
    return TILES_TOP + 2 * (TILE_H + TILE_GAP) + 86
end

local function drawNotification(entry, index, y, w)
    local selected = Shade.Sel == FIRST_NOTIFICATION + index - 1

    D.Round(22, y, w - 44, NOTE_H - 6, 16, selected and Color(60, 66, 84) or OFF)
    D.Text(Phone.Text.Truncate(entry.title, 26), "IFruit_13", 38, y + 10, WHITE)
    D.Text(Phone.Text.Truncate(entry.text, 34), "IFruit_13", 38, y + 30, SOFT)
    D.Text(D.TimeAgo(entry.at), "IFruit_11", w - 36, y + 10, SOFT, TEXT_ALIGN_RIGHT)
end

local function drawNotifications(w, h)
    local top = notificationsTop()
    local list = Phone.Notifications

    D.Text(Phone.L("shade.notifications"), "IFruit_15B", 28, top - 30, WHITE)

    if #list == 0 then
        D.Text(Phone.L("shade.noNotifications"), "IFruit_13", w / 2, top + 30, SOFT, TEXT_ALIGN_CENTER)
        return
    end

    local rows = math.max(1, math.floor((h - top - 30) / NOTE_H))
    local selected = Shade.Sel - FIRST_NOTIFICATION + 1
    local first = Phone.WindowStart(selected, #list, rows)

    for row = 0, rows - 1 do
        local entry = list[first + row]

        if not entry then break end

        drawNotification(entry, first + row, top + row * NOTE_H, w)
    end
end

local function drawPanel(w, h)
    Phone.DrawWallpaper(w, h)
    D.Rect(0, 0, w, h, Color(10, 12, 22, 215))

    D.Text(os.date("%H:%M"), "IFruit_30B", 28, 40, WHITE)
    D.Text(os.date("%A, %d/%m"), "IFruit_13", 28, 84, SOFT)

    for index, tile in ipairs(tiles) do drawTile(index, tile) end

    drawSlider(w)
    drawNotifications(w, h)
end

local function smoothstep(t)
    return t * t * (3 - 2 * t)
end

local function slideOffset(h)
    local progress = slideProgress()

    if Shade.Closing then return -h * smoothstep(progress), progress end

    return -h * (1 - smoothstep(progress)), 1 - progress
end

local function drawSliding(w, h)
    local offset, dimming = slideOffset(h)
    local matrix = Matrix()

    Phone.DrawBehindOverlay(w, h)
    D.Rect(0, 0, w, h, Color(0, 0, 0, SLIDE_DIM * (1 - dimming)))

    matrix:Translate(Vector(0, offset, 0))

    cam.PushModelMatrix(matrix)
    drawPanel(w, h)
    cam.PopModelMatrix()

    Phone.RequestRedraw()
end

function Shade.Draw(w, h)
    if Shade.Sliding() then
        drawSliding(w, h)
        return
    end

    drawPanel(w, h)
end

function Shade.Hints()
    local sel = Shade.Sel

    if sel == SLIDER_ROW then
        return { { "hint.decreaseIncrease", "key.leftRight" }, { "hint.move", "key.upDown" }, { "hint.shadeClose", "BACKSPACE" } }
    end

    if sel >= FIRST_NOTIFICATION then
        return { { "hint.open", "ENTER" }, { "hint.dismiss", "key.left" }, { "hint.clearAll", "C" }, { "hint.shadeClose", "BACKSPACE" } }
    end

    return { { "hint.settingsToggle", "ENTER" }, { "hint.move", "key.arrows" }, { "hint.shadeClose", "BACKSPACE" } }
end

local function lastSelectable()
    if #Phone.Notifications == 0 then return SLIDER_ROW end

    return FIRST_NOTIFICATION + #Phone.Notifications - 1
end

local function moveFromTiles(name)
    local index = Shade.Sel
    local col, row = (index - 1) % COLS, math.floor((index - 1) / COLS)

    if name == "left" then Shade.Sel = math.max(1, index - 1) end
    if name == "right" then Shade.Sel = math.min(#tiles, index + 1) end

    if name == "down" then
        local below = index + COLS

        Shade.Sel = below <= #tiles and below or SLIDER_ROW
    end

    if name == "up" then
        if row == 0 then
            Phone.CloseShade()
        else
            Shade.Sel = col + 1
        end
    end
end

local function adjustBrightness(direction)
    local value = math.Clamp(brightness() + direction * BRIGHTNESS_STEP, BRIGHTNESS_MIN, BRIGHTNESS_MAX)

    RunConsoleCommand("ifruit_brightness", tostring(math.Round(value, 1)))
end

local function moveFromSlider(name)
    if name == "left" then adjustBrightness(-1) end
    if name == "right" then adjustBrightness(1) end
    if name == "up" then Shade.Sel = #tiles end

    if name == "down" and #Phone.Notifications > 0 then Shade.Sel = FIRST_NOTIFICATION end
end

local function openNotification(index)
    local entry = Phone.Notifications[index]

    if not entry then return end

    Phone.DismissNotification(index)

    if entry.app and Phone.Apps[entry.app] then
        Phone.CloseShade()
        Phone.OpenApp(entry.app)
    end

    Shade.Sel = math.min(Shade.Sel, lastSelectable())
end

local function moveFromNotifications(name)
    local index = Shade.Sel - FIRST_NOTIFICATION + 1

    if name == "up" then Shade.Sel = index == 1 and SLIDER_ROW or Shade.Sel - 1 end
    if name == "down" then Shade.Sel = math.min(lastSelectable(), Shade.Sel + 1) end

    if name == "left" then
        Phone.DismissNotification(index)

        Shade.Sel = math.min(Shade.Sel, lastSelectable())
    end

    if name == "enter" then openNotification(index) end
end

local function activateTile()
    local tile = tiles[Shade.Sel]

    if tile.flag then Phone.Sys.Toggle(tile.flag) end
    if tile.action then tile.action() end
end

function Shade.Key(name, key)
    if Shade.Closing then return end

    if key == KEY_C then
        Phone.ClearNotifications()

        if Shade.Sel >= FIRST_NOTIFICATION then Shade.Sel = SLIDER_ROW end

        return
    end

    if Shade.Sel <= #tiles then
        if name == "enter" then activateTile() end

        moveFromTiles(name)
    elseif Shade.Sel == SLIDER_ROW then
        moveFromSlider(name)
    else
        moveFromNotifications(name)
    end
end

function Shade.Back()
    Phone.CloseShade()

    return true
end

concommand.Add("ifruit_shade", function()
    if Phone.IsOpen and Phone.Current == nil and not Phone.ActiveOverlay() then Phone.OpenShade() end
end, nil, "Opens the iFruit quick settings panel")
