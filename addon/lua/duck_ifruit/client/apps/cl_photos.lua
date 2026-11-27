local Phone = DuckIFruit
local D = Phone.Draw
local C = Phone.Colors

local Photos = {
    Name = "app.photos",
    Order = 5,
    StatusDark = true,
    Tab = "photos",
    Sel = 1,
    Viewing = false,
    Selecting = false,
    List = {},
    Marked = {},
    Info = "",
    Scroll = 0,
    ScrollTarget = 0,
}

local COLS = 3
local GAP = 3
local THUMB_W, THUMB_H = 126, 168
local GRID_TOP = 150
local CONFIRM_SECONDS = 3
local SCROLL_SPEED = 14
local REEL_CROP = 0.12

local mats = {}

local function isReels()
    return Photos.Tab == "reels"
end

local function listForTab()
    return isReels() and Phone.Reel.List() or Phone.ListPhotos()
end

local function infoText()
    local Storage = Phone.Storage
    local count = #Photos.List
    local bytes = isReels() and Storage.ReelBytes(Photos.List) or Storage.PhotoBytes(Photos.List)

    return Phone.L(isReels() and "photos.countReels" or "photos.countPhotos", count) .. "  -  " .. Storage.FormatBytes(bytes)
end

local function refresh()
    Photos.List = listForTab()
    Photos.Sel = math.Clamp(Photos.Sel, 1, math.max(1, #Photos.List))
    Photos.Marked = {}
    Photos.Info = infoText()

    mats = {}
end

function Photos.Open()
    Photos.Viewing = false
    Photos.Selecting = false
    Photos.Scroll = 0
    Photos.ScrollTarget = 0

    refresh()
end

local function thumbMaterial(name)
    local key = Photos.Tab .. ":" .. name

    if mats[key] == nil then
        local path = isReels() and Phone.Reel.ThumbPath(name) or Phone.PhotoThumbPath(name)

        if file.Exists(path, "DATA") then
            mats[key] = Phone.LocalMaterial(path)
        else
            mats[key] = (not isReels()) and Phone.GetPhotoMat(name) or false
        end
    end

    return mats[key] or nil
end

local function drawThumb(name, x, y)
    local mat = thumbMaterial(name)

    if not mat then
        D.Rect(x, y, THUMB_W, THUMB_H, Color(60, 62, 72))
        return
    end

    if isReels() then
        Phone.DrawFiltered(mat, x, y, THUMB_W, THUMB_H, "normal", 1, 1 - REEL_CROP, 0, REEL_CROP)
    else
        Phone.DrawFiltered(mat, x, y, THUMB_W, THUMB_H, Phone.PhotoFilter(name))
    end
end

local function drawCheck(x, y, marked)
    local cx, cy = x + THUMB_W - 17, y + 17

    D.Circle(cx, cy, 13, color_white, 18)
    D.Circle(cx, cy, 11, marked and C.blue or Color(0, 0, 0, 90), 18)

    if not marked then return end

    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawLine(cx - 5, cy, cx - 1, cy + 4)
    surface.DrawLine(cx - 1, cy + 4, cx + 6, cy - 4)
end

local function drawCell(name, index, x, y)
    drawThumb(name, x, y)

    local marked = Photos.Marked[name] == true

    if marked then D.Rect(x, y, THUMB_W, THUMB_H, Color(20, 60, 140, 70)) end

    if Photos.Selecting then drawCheck(x, y, marked) end

    if index == Photos.Sel then
        surface.SetDrawColor(C.blue)
        surface.DrawOutlinedRect(x, y, THUMB_W, THUMB_H, 4)
    end
end

local function easeScroll(rowsVisible)
    local selRow = math.floor((Photos.Sel - 1) / COLS)

    if selRow < Photos.ScrollTarget then Photos.ScrollTarget = selRow end
    if selRow > Photos.ScrollTarget + rowsVisible - 1 then Photos.ScrollTarget = selRow - rowsVisible + 1 end

    local blend = 1 - math.exp(-FrameTime() * SCROLL_SPEED)

    Photos.Scroll = Photos.Scroll + (Photos.ScrollTarget - Photos.Scroll) * blend
end

local function drawGrid(w, h)
    local rowHeight = THUMB_H + GAP
    local rowsVisible = math.max(1, math.floor((h - GRID_TOP) / rowHeight))

    easeScroll(rowsVisible)

    for index, name in ipairs(Photos.List) do
        local row = math.floor((index - 1) / COLS)
        local y = GRID_TOP + (row - Photos.Scroll) * rowHeight

        if y > -THUMB_H and y < h then
            drawCell(name, index, GAP + ((index - 1) % COLS) * (THUMB_W + GAP), y)
        end
    end
end

local function markedCount()
    local count = 0

    for _, name in ipairs(Photos.List) do
        if Photos.Marked[name] then count = count + 1 end
    end

    return count
end

local function drawTabs()
    local tabs = { { "photos", "photos.tabPhotos" }, { "reels", "photos.tabReels" } }
    local x = 28

    for _, tab in ipairs(tabs) do
        local active = Photos.Tab == tab[1]
        local label = Phone.L(tab[2])
        local width = #label * 9

        D.Text(label, "IFruit_15B", x, 112, active and C.text or C.muted)

        if active then D.Rect(x, 136, width, 3, C.blue) end

        x = x + width + 26
    end
end

local function drawHeader(w)
    D.Rect(0, 0, w, GRID_TOP, C.card)
    D.Text(Phone.L("app.photos"), "IFruit_30B", 28, 46, C.text)

    local subtitle = Photos.Selecting and Phone.L("photos.selectedCount", markedCount()) or Photos.Info

    D.Text(subtitle, "IFruit_13", 28, 86, Photos.Selecting and C.blue or C.muted)

    drawTabs()
end

local function drawEmpty(w)
    local key = isReels() and "photos.emptyReels" or "photos.empty"
    local hint = isReels() and "photos.emptyReelsHint" or "photos.emptyHint"

    D.Text(Phone.L(key), "IFruit_18B", w / 2, 380, C.muted, TEXT_ALIGN_CENTER)
    D.Text(Phone.L(hint), "IFruit_15", w / 2, 412, C.muted, TEXT_ALIGN_CENTER)
end

local function drawPhotoViewer(w, h, name)
    local height = w * Phone.PhotoH / Phone.PhotoW

    Phone.DrawFiltered(Phone.GetPhotoMat(name), 0, (h - height) / 2, w, height, Phone.PhotoFilter(name))
end

local function drawReelViewer(w, h, name)
    local mat = thumbMaterial(name)
    local frames, fps = Phone.Reel.ParseName(name)

    if mat then
        Phone.DrawFiltered(mat, 0, 0, w, h, "normal", 1, 1, 0, 0)
    end

    D.Rect(0, h - 120, w, 120, Color(0, 0, 0, 150))
    D.Text(Phone.L("photos.reelInfo", frames, fps, frames / math.max(1, fps)), "IFruit_15B", w / 2, h - 88, color_white, TEXT_ALIGN_CENTER)
end

local function drawViewer(w, h)
    local name = Photos.List[Photos.Sel]

    if not name then return end

    D.Rect(0, 0, w, h, Color(0, 0, 0))

    if isReels() then drawReelViewer(w, h, name) else drawPhotoViewer(w, h, name) end

    D.Text(Photos.Sel .. " / " .. #Photos.List, "IFruit_13", w / 2, h - 50, color_white, TEXT_ALIGN_CENTER)
end

function Photos.Draw(w, h)
    D.Rect(0, 0, w, h, C.card)

    if Photos.Viewing then
        drawViewer(w, h)
        return
    end

    if #Photos.List > 0 then drawGrid(w, h) end

    drawHeader(w)

    if #Photos.List == 0 then drawEmpty(w) end
end

function Photos.Hints()
    if Photos.Viewing then
        local hints = {
            { "hint.postSnapmatic", "ENTER" },
            { "hint.delete", "DELETE" },
            { "hint.prevNext", "key.leftRight" },
            { "hint.grid", "BACKSPACE" },
        }

        if not isReels() then
            table.insert(hints, 2, { "hint.setWallpaper", "W" })
            table.insert(hints, 3, { "hint.setLockWallpaper", "L" })
        end

        return hints
    end

    if Photos.Selecting then
        return {
            { "hint.photosMark", "ENTER" },
            { "hint.photosAll", "A" },
            { "hint.delete", "DELETE" },
            { "hint.move", "key.arrows" },
            { "hint.photosDone", "S" },
        }
    end

    return {
        { "hint.open", "ENTER" },
        { "hint.photosSelect", "S" },
        { "hint.photosTab", "TAB" },
        { "hint.move", "key.arrows" },
        { "hint.exit", "BACKSPACE" },
    }
end

function Photos.Back()
    if Photos.Viewing then
        Photos.Viewing = false

        return true
    end

    if Photos.Selecting then
        Photos.Selecting = false
        Photos.Marked = {}

        return true
    end

    return false
end

local function moveSelection(name)
    local count = #Photos.List

    if count == 0 then return end

    local step = 0

    if name == "left" then step = -1 end
    if name == "right" then step = 1 end

    if not Photos.Viewing then
        if name == "up" then step = -COLS end
        if name == "down" then step = COLS end
    end

    Photos.Sel = math.Clamp(Photos.Sel + step, 1, count)
end

local function switchTab()
    Photos.Tab = isReels() and "photos" or "reels"
    Photos.Sel = 1
    Photos.Scroll = 0
    Photos.ScrollTarget = 0
    Photos.Selecting = false

    refresh()
end

local function toggleSelecting()
    Photos.Selecting = not Photos.Selecting
    Photos.Marked = {}
end

local function toggleMark()
    local name = Photos.List[Photos.Sel]

    if not name then return end

    Photos.Marked[name] = not Photos.Marked[name] or nil
end

local function markAll()
    local everything = markedCount() == #Photos.List

    Photos.Marked = {}

    if everything then return end

    for _, name in ipairs(Photos.List) do Photos.Marked[name] = true end
end

local function confirmed(count)
    if (Photos.DeleteArmed or 0) >= CurTime() then
        Photos.DeleteArmed = 0

        return true
    end

    Photos.DeleteArmed = CurTime() + CONFIRM_SECONDS
    Phone.Toast(Phone.L("app.photos"), Phone.L(count > 1 and "photos.deleteMany" or "photos.deleteAgain", count))

    return false
end

local function deleteNames(names)
    local deleted = isReels() and Phone.Storage.DeleteReels(names) or Phone.Storage.DeletePhotos(names)

    Photos.Viewing = false

    refresh()

    if #Photos.List == 0 then Photos.Selecting = false end

    Phone.Toast(Phone.L("app.photos"), Phone.L("photos.deleted", deleted))
end

local function deleteMarked()
    local names = {}

    for _, name in ipairs(Photos.List) do
        if Photos.Marked[name] then names[#names + 1] = name end
    end

    if #names == 0 then
        Phone.Toast(Phone.L("app.photos"), Phone.L("photos.nothingMarked"))

        return
    end

    if confirmed(#names) then deleteNames(names) end
end

local function deleteCurrent()
    local name = Photos.List[Photos.Sel]

    if name and confirmed(1) then deleteNames({ name }) end
end

local function askCaption()
    local name = Photos.List[Photos.Sel]

    if not name then return end

    Phone.AskText(Phone.L("photos.caption"), "", Phone.MaxCaption, function(text)
        if isReels() then Phone.PostReel(name, text) else Phone.PostPhoto(name, text) end
    end)
end

local function setWallpaper()
    local name = Photos.List[Photos.Sel]

    if not name or isReels() then return end

    Phone.SetWallpaperPhoto(name)
    Phone.Toast(Phone.L("app.photos"), Phone.L("photos.wallpaperSet"))
end

local function setLockWallpaper()
    local name = Photos.List[Photos.Sel]

    if not name or isReels() then return end

    Phone.SetLockPhoto(name)
    Phone.Toast(Phone.L("app.photos"), Phone.L("photos.lockWallpaperSet"))
end

local function viewerKey(name, key)
    if name == "enter" then askCaption() end
    if key == KEY_DELETE then deleteCurrent() end
    if key == KEY_W then setWallpaper() end
    if key == KEY_L then setLockWallpaper() end
    if name == "left" or name == "right" then moveSelection(name) end
end

local function gridKey(name, key)
    if key == KEY_TAB then switchTab() return end
    if key == KEY_S then toggleSelecting() return end

    if Photos.Selecting then
        if name == "enter" then toggleMark() return end
        if key == KEY_A then markAll() return end
        if key == KEY_DELETE then deleteMarked() return end
    elseif name == "enter" then
        if #Photos.List > 0 then Photos.Viewing = true end

        return
    end

    if name then moveSelection(name) end
end

function Photos.Key(name, key)
    if Photos.Viewing then
        viewerKey(name, key)
    else
        gridKey(name, key)
    end
end

Phone.RegisterApp("photos", Photos)
