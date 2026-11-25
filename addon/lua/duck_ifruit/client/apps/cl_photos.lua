local Phone = DuckIFruit
local D = Phone.Draw
local C = Phone.Colors

local Photos = {
    Name = "app.photos",
    Order = 5,
    StatusDark = true,
    Sel = 1,
    Viewing = false,
    List = {},
}

local COLS = 3
local THUMB_W, THUMB_H = 126, 168
local GRID_TOP = 100

function Photos.Open()
    Photos.List = Phone.ListPhotos()
    Photos.Sel = math.Clamp(Photos.Sel, 1, math.max(1, #Photos.List))
    Photos.Viewing = false
end

local function drawEmpty(w)
    D.Text(Phone.L("photos.empty"), "IFruit_18B", w / 2, 360, C.muted, TEXT_ALIGN_CENTER)
    D.Text(Phone.L("photos.emptyHint"), "IFruit_15", w / 2, 392, C.muted, TEXT_ALIGN_CENTER)
end

local function drawGrid(w, h)
    local rowsVisible = math.floor((h - GRID_TOP - 10) / (THUMB_H + 3))
    local selRow = math.floor((Photos.Sel - 1) / COLS)
    local firstRow = math.max(0, selRow - rowsVisible + 1)

    for i, name in ipairs(Photos.List) do
        local row = math.floor((i - 1) / COLS) - firstRow

        if row >= 0 and row < rowsVisible then
            local col = (i - 1) % COLS
            local x = 3 + col * (THUMB_W + 3)
            local y = GRID_TOP + row * (THUMB_H + 3)

            Phone.DrawFiltered(Phone.GetPhotoMat(name), x, y, THUMB_W, THUMB_H, Phone.PhotoFilter(name))

            if i == Photos.Sel then
                surface.SetDrawColor(C.blue)
                surface.DrawOutlinedRect(x, y, THUMB_W, THUMB_H, 4)
            end
        end
    end
end

local function drawViewer(w, h)
    local name = Photos.List[Photos.Sel]
    if not name then return end
    D.Rect(0, 0, w, h, Color(0, 0, 0))
    local vw = w
    local vh = vw * Phone.PhotoH / Phone.PhotoW

    Phone.DrawFiltered(Phone.GetPhotoMat(name), 0, (h - vh) / 2, vw, vh, Phone.PhotoFilter(name))
    D.Text(Photos.Sel .. " / " .. #Photos.List, "IFruit_13", w / 2, h - 50, color_white, TEXT_ALIGN_CENTER)
end

function Photos.Draw(w, h)
    D.Rect(0, 0, w, h, C.card)

    if Photos.Viewing then
        drawViewer(w, h)
        return
    end

    D.Text(Phone.L("app.photos"), "IFruit_30B", 28, 56, C.text)

    if #Photos.List == 0 then
        drawEmpty(w)
    else
        drawGrid(w, h)
    end
end

function Photos.Hints()
    if Photos.Viewing then
        return {
            { "hint.postSnapmatic", "ENTER" },
            { "hint.setWallpaper", "W" },
            { "hint.delete", "DELETE" },
            { "hint.prevNext", "key.leftRight" },
            { "hint.grid", "BACKSPACE" },
        }
    end

    return {
        { "hint.open", "ENTER" },
        { "hint.move", "key.arrows" },
        { "hint.exit", "BACKSPACE" },
    }
end

function Photos.Back()
    if Photos.Viewing then
        Photos.Viewing = false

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

local function askCaption()
    local name = Photos.List[Photos.Sel]
    if not name then return end
    Phone.AskText(Phone.L("photos.caption"), "", Phone.MaxCaption, function(text)
        Phone.PostPhoto(name, text)
    end)
end

local function setWallpaper()
    local name = Photos.List[Photos.Sel]
    if not name then return end
    Phone.SetWallpaperPhoto(name)
    Phone.Toast(Phone.L("app.photos"), Phone.L("photos.wallpaperSet"))
end

local function askDelete()
    local name = Photos.List[Photos.Sel]
    if not name then return end
    if (Photos.DeleteArmed or 0) < CurTime() then
        Photos.DeleteArmed = CurTime() + 3
        Phone.Toast(Phone.L("app.photos"), Phone.L("photos.deleteAgain"))

        return
    end

    Photos.DeleteArmed = 0
    Phone.ForgetWallpaperPhoto(name)
    file.Delete(Phone.PhotoPath(name))
    Phone.PhotoMats[name] = nil

    Photos.List = Phone.ListPhotos()
    Photos.Sel = math.Clamp(Photos.Sel, 1, math.max(1, #Photos.List))
    Photos.Viewing = false
end

function Photos.Key(name, key)
    if name == "enter" then
        if Photos.Viewing then askCaption() elseif #Photos.List > 0 then Photos.Viewing = true end

        return
    end

    if key == KEY_DELETE and Photos.Viewing then
        askDelete()
        return
    end

    if key == KEY_W and Photos.Viewing then
        setWallpaper()
        return
    end

    if name then moveSelection(name) end
end

Phone.RegisterApp("photos", Photos)
