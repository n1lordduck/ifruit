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

---@return string|nil file name of the gallery photo used as wallpaper, nil when it is missing
local function galleryPhoto()
    if GetConVar("ifruit_wallpaper"):GetInt() ~= GALLERY_WALLPAPER then return nil end

    local name = GetConVar("ifruit_wallpaperphoto"):GetString()

    if name == "" or not file.Exists(Phone.PhotoPath(name), "DATA") then return nil end

    return name
end

---@param name string
function Phone.SetWallpaperPhoto(name)
    RunConsoleCommand("ifruit_wallpaperphoto", name)
    RunConsoleCommand("ifruit_wallpaper", tostring(GALLERY_WALLPAPER))
end

---@param name string photo that is being deleted
function Phone.ForgetWallpaperPhoto(name)
    if GetConVar("ifruit_wallpaperphoto"):GetString() ~= name then return end

    RunConsoleCommand("ifruit_wallpaperphoto", "")
    RunConsoleCommand("ifruit_wallpaper", "1")
end

local function drawGalleryWallpaper(name, w, h)
    local coverWidth = h * Phone.PhotoW / Phone.PhotoH
    local crop = (coverWidth - w) / 2 / coverWidth

    Phone.DrawFiltered(Phone.GetPhotoMat(name), 0, 0, w, h, Phone.PhotoFilter(name), 1 - crop, 1, crop, 0)
    D.VGradient(0, 0, w, h * 0.5, Color(0, 0, 0, SHADE_TOP), Color(0, 0, 0, 0), 20)
    D.VGradient(0, h * 0.4, w, h * 0.6, Color(0, 0, 0, 0), Color(0, 0, 0, SHADE_BOTTOM), 30)
end

local function drawWallpaper(w, h)
    local photo = galleryPhoto()

    if photo then
        drawGalleryWallpaper(photo, w, h)
        return
    end

    local set = wallpapers[math.Clamp(GetConVar("ifruit_wallpaper"):GetInt(), 1, #wallpapers)]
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

local function iconPos(index)
    local col = (index - 1) % COLS
    local row = math.floor((index - 1) / COLS)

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

    Home.RingX = Home.RingX and Lerp(math.min(1, FrameTime() * RING_SPEED), Home.RingX, x) or x
    Home.RingY = Home.RingY and Lerp(math.min(1, FrameTime() * RING_SPEED), Home.RingY, y) or y

    D.Circle(Home.RingX, Home.RingY, ICON_R + 6, Color(255, 255, 255, 235), 32)
    D.Circle(Home.RingX, Home.RingY, ICON_R + 3, Color(20, 24, 50), 32)
end

local function drawIcons()
    if #Phone.GetVisibleApps() > 0 then drawRing() end

    for i, app in ipairs(Phone.GetVisibleApps()) do
        local x, y = iconPos(i)

        Phone.DrawAppIcon(app, x, y, ICON_R)
        drawBadge(app, x, y)
    end
end

local function drawSelectedName()
    local app = Phone.GetVisibleApps()[Home.Sel]
    if not app then return end
    surface.SetFont("IFruit_15B")
    local name = Phone.AppName(app)
    local tw = surface.GetTextSize(name)

    D.Round(Phone.W / 2 - tw / 2 - 18, 690, tw + 36, 34, 17, Color(20, 24, 40, 190))
    D.Text(name, "IFruit_15B", Phone.W / 2, 707, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

function Home.Draw(w, h)
    drawWallpaper(w, h)
    drawWidget()
    drawIcons()
    drawSelectedName()
end

Home.Hints = {
    { "hint.select", "ENTER" },
    { "hint.move", "key.arrows" },
    { "hint.putAway", "BACKSPACE" },
}

local function moveSelection(name)
    local count = #Phone.GetVisibleApps()
    if count == 0 then return end

    local sel = Home.Sel
    if name == "left" then sel = sel - 1 end
    if name == "right" then sel = sel + 1 end
    if name == "up" then sel = sel - COLS end
    if name == "down" then sel = sel + COLS end

    sel = math.Clamp(sel, 1, count)
    if sel ~= Home.Sel then surface.PlaySound("buttons/button15.wav") end

    Home.Sel = sel
end

function Home.Key(name)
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
