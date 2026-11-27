local Phone = DuckIFruit
local D = Phone.Draw
local C = Phone.Colors

local Home = { Id = "home", Name = "Home", Sel = 1 }
Phone.Home = Home

local COLS = 4
local ICON_R = 31
local COL_START = 55
local COL_STEP = 97
local ROW_START = 245
local ROW_STEP = 108

local wallpapers = {
    { Color(10, 14, 48), Color(110, 70, 170), Color(255, 130, 140) },
    { Color(8, 40, 70), Color(30, 120, 150), Color(250, 200, 120) },
    { Color(30, 10, 40), Color(150, 40, 90), Color(255, 150, 70) },
}

local GALLERY_WALLPAPER = 4
local SHADE_TOP = 70
local SHADE_BOTTOM = 150

local stars = {}

for i = 1, 70 do
    stars[i] = { x = math.random(0, Phone.W), y = math.random(0, 460), a = math.random(60, 200) }
end

local EXISTS_SECONDS = 2

local existsCache = {}

local function photoExists(name)
    local entry = existsCache[name]
    local now = RealTime()

    if entry and now < entry.until_ then return entry.exists end

    entry = { exists = file.Exists(Phone.PhotoPath(name), "DATA"), until_ = now + EXISTS_SECONDS }
    existsCache[name] = entry

    return entry.exists
end

local convarCache = {}

local function convarOf(name)
    local convar = convarCache[name]

    if not convar then
        convar = GetConVar(name)
        convarCache[name] = convar
    end

    return convar
end

---@param cvarName string
---@return string|nil photo gallery photo named by the convar, nil when it is missing
local function photoFrom(cvarName)
    local name = convarOf(cvarName):GetString()

    if name == "" or not photoExists(name) then return nil end

    return name
end

---@return string|nil file name of the gallery photo used as wallpaper, nil when it is missing
local function galleryPhoto()
    if convarOf("ifruit_wallpaper"):GetInt() ~= GALLERY_WALLPAPER then return nil end

    return photoFrom("ifruit_wallpaperphoto")
end

---@param name string
function Phone.SetWallpaperPhoto(name)
    RunConsoleCommand("ifruit_wallpaperphoto", name)
    RunConsoleCommand("ifruit_wallpaper", tostring(GALLERY_WALLPAPER))
end

---@param name string
function Phone.SetLockPhoto(name)
    RunConsoleCommand("ifruit_lockphoto", name)
    RunConsoleCommand("ifruit_lockwallpaper", tostring(GALLERY_WALLPAPER))
end

---@param name string photo that is being deleted
function Phone.ForgetWallpaperPhoto(name)
    if GetConVar("ifruit_wallpaperphoto"):GetString() == name then
        RunConsoleCommand("ifruit_wallpaperphoto", "")
        RunConsoleCommand("ifruit_wallpaper", "1")
    end

    if GetConVar("ifruit_lockphoto"):GetString() == name then
        RunConsoleCommand("ifruit_lockphoto", "")
        RunConsoleCommand("ifruit_lockwallpaper", "0")
    end
end

local function drawGalleryWallpaper(name, w, h)
    local coverWidth = h * Phone.PhotoW / Phone.PhotoH
    local crop = (coverWidth - w) / 2 / coverWidth

    Phone.DrawFiltered(Phone.GetPhotoMat(name), 0, 0, w, h, Phone.PhotoFilter(name), 1 - crop, 1, crop, 0)
    D.VGradient(0, 0, w, h * 0.5, Color(0, 0, 0, SHADE_TOP), Color(0, 0, 0, 0), 20)
    D.VGradient(0, h * 0.4, w, h * 0.6, Color(0, 0, 0, 0), Color(0, 0, 0, SHADE_BOTTOM), 30)
end

local function drawBuiltInWallpaper(index, w, h)
    local set = wallpapers[math.Clamp(index, 1, #wallpapers)]

    D.VGradient(0, 0, w, h * 0.55, set[1], set[2], 40)
    D.VGradient(0, h * 0.55, w, h * 0.45, set[2], set[3], 40)

    for _, star in ipairs(stars) do
        D.Rect(star.x, star.y, 2, 2, Color(255, 255, 255, star.a * (1 - star.y / 520)))
    end

    D.Rect(0, h - 120, w, 120, Color(14, 12, 28))
    surface.SetDrawColor(10, 8, 20)
    local baseX, baseY = w / 2, h - 118

    for i = -1, 1, 2 do
        surface.DrawLine(baseX + i * 36, baseY, baseX + i * 12, baseY - 150)
        surface.DrawLine(baseX + i * 38, baseY, baseX + i * 14, baseY - 150)
    end

    D.Rect(baseX - 20, baseY - 170, 40, 22, Color(10, 8, 20))
    surface.DrawLine(baseX, baseY - 170, baseX, baseY - 205)
end

local function drawWallpaper(w, h)
    local photo = galleryPhoto()

    if photo then
        drawGalleryWallpaper(photo, w, h)
        return
    end

    drawBuiltInWallpaper(convarOf("ifruit_wallpaper"):GetInt(), w, h)
end

---@param w number
---@param h number
function Phone.DrawLockWallpaper(w, h)
    local choice = convarOf("ifruit_lockwallpaper"):GetInt()

    if choice == 0 then
        drawWallpaper(w, h)
        return
    end

    local photo = choice == GALLERY_WALLPAPER and photoFrom("ifruit_lockphoto")

    if photo then
        drawGalleryWallpaper(photo, w, h)
        return
    end

    drawBuiltInWallpaper(choice == GALLERY_WALLPAPER and 1 or choice, w, h)
end

Phone.DrawWallpaper = drawWallpaper

local function pendingNotes()
    return Phone.PendingNotes and Phone.PendingNotes() or 0
end

local function drawWidget()
    D.Round(26, 80, Phone.W - 52, 78, 22, Color(10, 14, 40, 170))
    D.Glyph("snapmatic", 62, 108, 13)
    D.Text(Phone.L("home.reminders"), "IFruit_22B", 88, 94, color_white)
    local total = pendingNotes() + Phone.Unread + (Phone.ExtraNotifications and Phone.ExtraNotifications() or 0)
    D.Text(Phone.L("home.notifications", total), "IFruit_15", 52, 124, Color(225, 228, 240))
end

local ROWS = 4
local PAGE_SIZE = COLS * ROWS
local PAGE_DOTS_Y = 668
local WIGGLE = 2.2
local DIMMED = Color(0, 0, 0, 150)

local function pageOf(index)
    return math.floor((index - 1) / PAGE_SIZE) + 1
end

local function iconPos(index)
    local slot = (index - 1) % PAGE_SIZE
    local col = slot % COLS
    local row = math.floor(slot / COLS)

    return COL_START + col * COL_STEP, ROW_START + row * ROW_STEP
end

local function drawBadge(app, x, y)
    if Phone.AppBadge(app) > 0 then
        D.Circle(x + ICON_R - 4, y - ICON_R + 4, 8, Color(255, 70, 60), 14)
    end
end

local RING_SPEED = 16

local function drawRing()
    local x, y = iconPos(Home.Sel)
    local page = pageOf(Home.Sel)

    if Home.RingPage ~= page then
        Home.RingPage = page
        Home.RingX, Home.RingY = nil, nil
    end

    Home.RingX = Home.RingX and Lerp(math.min(1, FrameTime() * RING_SPEED), Home.RingX, x) or x
    Home.RingY = Home.RingY and Lerp(math.min(1, FrameTime() * RING_SPEED), Home.RingY, y) or y

    local grabbed = Home.Grabbed and Color(255, 200, 80, 240) or Color(255, 255, 255, 235)

    D.Circle(Home.RingX, Home.RingY, ICON_R + 6, grabbed, 32)
    D.Circle(Home.RingX, Home.RingY, ICON_R + 3, Color(20, 24, 50), 32)
end

local GLIDE_SPEED = 14
local LIFT_SCALE = 1.18
local SNAP_DISTANCE = 0.5

local glide = {}

local function glidePosition(app, targetX, targetY)
    local state = glide[app.Id]

    if not state or Home.GlideReset then
        state = { x = targetX, y = targetY }
        glide[app.Id] = state
    end

    local blend = 1 - math.exp(-FrameTime() * GLIDE_SPEED)

    state.x = state.x + (targetX - state.x) * blend
    state.y = state.y + (targetY - state.y) * blend

    if math.abs(targetX - state.x) < SNAP_DISTANCE and math.abs(targetY - state.y) < SNAP_DISTANCE then
        state.x, state.y = targetX, targetY
    end

    return state.x, state.y
end

local function drawIcon(app, x, y, index)
    x, y = glidePosition(app, x, y)

    local lifted = Phone.HomeEditing and Home.Grabbed and index == Home.Sel

    if Phone.HomeEditing and index ~= Home.Sel then
        x = x + math.sin(RealTime() * 14 + index) * WIGGLE
    end

    if lifted then
        D.Circle(x + 3, y + 7, ICON_R * LIFT_SCALE, Color(0, 0, 0, 90), 28)
    end

    Phone.DrawAppIcon(app, x, y, lifted and ICON_R * LIFT_SCALE or ICON_R)
    drawBadge(app, x, y)

    if Phone.HomeEditing and Phone.Layout.IsHidden(app.Id) then D.Circle(x, y, ICON_R, DIMMED, 28) end
end

local function drawPageDots(count)
    local pages = pageOf(math.max(1, count))

    if pages <= 1 then return end

    local startX = Phone.W / 2 - (pages - 1) * 10

    for page = 1, pages do
        D.Circle(startX + (page - 1) * 20, PAGE_DOTS_Y, page == pageOf(Home.Sel) and 5 or 3, Color(255, 255, 255, page == pageOf(Home.Sel) and 230 or 110), 10)
    end
end

local function drawIcons(apps)
    if #apps > 0 then drawRing() end

    local first = (pageOf(Home.Sel) - 1) * PAGE_SIZE + 1

    if Home.GlidePage ~= pageOf(Home.Sel) then
        Home.GlidePage = pageOf(Home.Sel)
        Home.GlideReset = true
    end

    for index = first, math.min(#apps, first + PAGE_SIZE - 1) do
        local x, y = iconPos(index)

        drawIcon(apps[index], x, y, index)
    end

    Home.GlideReset = false

    drawPageDots(#apps)
end

local function drawSelectedName(apps)
    local app = apps[Home.Sel]
    if not app then return end
    surface.SetFont("IFruit_15B")
    local name = Phone.AppName(app)
    local tw = surface.GetTextSize(name)

    D.Round(Phone.W / 2 - tw / 2 - 18, 690, tw + 36, 34, 17, Color(20, 24, 40, 190))
    D.Text(name, "IFruit_15B", Phone.W / 2, 707, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

function Home.Draw(w, h)
    local apps = Phone.GetVisibleApps()

    Home.Sel = math.Clamp(Home.Sel, 1, math.max(1, #apps))

    drawWallpaper(w, h)
    drawWidget()
    drawIcons(apps)
    drawSelectedName(apps)
end

function Home.Hints()
    if Phone.HomeEditing then
        return { { "hint.homeGrab", "ENTER" }, { "hint.homeHide", "H" }, { "hint.move", "key.arrows" }, { "hint.homeDone", "BACKSPACE" } }
    end

    return {
        { "hint.select", "ENTER" },
        { "hint.move", "key.arrows" },
        { "hint.homeEdit", "E" },
        { "hint.putAway", "BACKSPACE" },
    }
end

local STEPS = { left = -1, right = 1, up = -COLS, down = COLS }

local function targetIndex(name, count)
    return math.Clamp(Home.Sel + (STEPS[name] or 0), 1, count)
end

local function moveSelection(name)
    local count = #Phone.GetVisibleApps()
    if count == 0 then return end

    local sel = targetIndex(name, count)

    if sel ~= Home.Sel then surface.PlaySound("buttons/button15.wav") end

    Home.Sel = sel
end

local function moveGrabbed(name)
    local apps = Phone.GetVisibleApps()
    local target = targetIndex(name, #apps)

    if target == Home.Sel then return end

    Phone.Layout.Move(apps, Home.Sel, target)

    Home.Sel = target
end

local function stopEditing()
    Phone.HomeEditing = false
    Home.Grabbed = false
    Home.Sel = math.Clamp(Home.Sel, 1, math.max(1, #Phone.GetVisibleApps()))
end

function Home.Back()
    if not Phone.HomeEditing then return false end

    stopEditing()

    return true
end

local function editKey(name, key)
    local app = Phone.GetVisibleApps()[Home.Sel]

    if key == KEY_E then stopEditing() return end
    if key == KEY_H and app then Phone.Layout.ToggleHidden(app.Id) end
    if name == "enter" then Home.Grabbed = not Home.Grabbed end

    if not STEPS[name] then return end

    if Home.Grabbed then moveGrabbed(name) else moveSelection(name) end
end

function Home.Key(name, key)
    if Phone.HomeEditing then
        editKey(name, key)
        return
    end

    if key == KEY_E then
        Phone.HomeEditing = true
        return
    end

    if name == "enter" then
        local app = Phone.GetVisibleApps()[Home.Sel]
        if app then Phone.OpenApp(app.Id) end

        return
    end

    if name == "up" and Home.Sel <= COLS and Phone.OpenShade then
        Phone.OpenShade()
        return
    end

    if name then moveSelection(name) end
end

hook.Add("DuckIFruitClosed", "DuckIFruit.StopHomeEditing", function()
    Phone.HomeEditing = false
    Home.Grabbed = false
end)
