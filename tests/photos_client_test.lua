local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
TEXT_ALIGN_CENTER = 1
KEY_DELETE, KEY_W, KEY_TAB, KEY_S, KEY_A, KEY_L = 1, 2, 3, 4, 5, 6

local counter = Stubs.counter()
local check = counter.check

local clock = 100
CurTime = function() return clock end
FrameTime = function() return 0.016 end
surface = setmetatable({}, { __index = function() return function() end end })

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

local drawn = 0
Phone.Draw = setmetatable({}, { __index = function() return function() drawn = drawn + 1 end end })
Phone.Colors = setmetatable({}, { __index = function() return Color(0, 0, 0) end })
Phone.PhotoW, Phone.PhotoH, Phone.MaxCaption = 432, 576, 80
Phone.DrawFiltered = function() drawn = drawn + 1 end
Phone.GetPhotoMat = function() return {} end
Phone.LocalMaterial = function() return {} end
Phone.PhotoFilter = function() return "normal" end
Phone.PhotoThumbPath = function(name) return "thumb/" .. name end

local photoNames, reelNames = {}, {}

for index = 12, 1, -1 do photoNames[#photoNames + 1] = "p" .. index .. "_normal.jpg" end
for index = 4, 1, -1 do reelNames[#reelNames + 1] = "r" .. index .. "_24_12.jpg" end

Phone.ListPhotos = function() return table.Copy(photoNames) end
Phone.Reel = {
    Dir = function() return "reels" end,
    List = function() return table.Copy(reelNames) end,
    ThumbPath = function(name) return "reelthumb/" .. name end,
    ParseName = function() return 24, 12 end,
}

local deleted = { photos = {}, reels = {} }

local function without(list, names)
    local gone = {}

    for _, name in ipairs(names) do gone[name] = true end

    local kept = {}

    for _, name in ipairs(list) do
        if not gone[name] then kept[#kept + 1] = name end
    end

    return kept
end

Phone.Storage = {
    FormatBytes = function(bytes) return bytes .. " B" end,
    PhotoBytes = function(names) return #names * 1000 end,
    ReelBytes = function(names) return #names * 2000 end,
    DeletePhotos = function(names)
        for _, name in ipairs(names) do deleted.photos[#deleted.photos + 1] = name end
        photoNames = without(photoNames, names)

        return #names
    end,
    DeleteReels = function(names)
        for _, name in ipairs(names) do deleted.reels[#deleted.reels + 1] = name end
        reelNames = without(reelNames, names)

        return #names
    end,
}

local toasts = {}
Phone.Toast = function(_, text) toasts[#toasts + 1] = text end

local captions, posted = {}, {}
Phone.AskText = function(_, _, _, callback) callback("hello") end
Phone.PostPhoto = function(name, text) posted[#posted + 1] = { "photo", name, text } end
Phone.PostReel = function(name, text) posted[#posted + 1] = { "reel", name, text } end
Phone.SetWallpaperPhoto = function(name) posted[#posted + 1] = { "wallpaper", name } end
Phone.SetLockPhoto = function(name) posted[#posted + 1] = { "lockwallpaper", name } end

local app
Phone.RegisterApp = function(_, def) app = def end

file.Exists = function() return true end

dofile(root .. "/lua/duck_ifruit/client/apps/cl_photos.lua")

app.Open()

check("the photos tab is the default and lists every photo", app.Tab == "photos" and #app.List == 12)
check("the header counts the photos and their size", string.find(app.Info, "12 photos", 1, true) ~= nil and string.find(app.Info, "12000 B", 1, true) ~= nil)

app.Draw(400, 800)
check("the grid draws without errors", drawn > 0)

app.Key(nil, KEY_TAB)
check("TAB switches to the reels tab", app.Tab == "reels" and #app.List == 4)
check("the reels header counts reels", string.find(app.Info, "4 reels", 1, true) ~= nil)
app.Draw(400, 800)

app.Key(nil, KEY_TAB)
check("TAB switches back to photos", app.Tab == "photos" and #app.List == 12)

app.Key(nil, KEY_S)
check("S enters select mode", app.Selecting == true and app.Hints()[1][1] == "hint.photosMark")

app.Key("enter")
app.Key("right")
app.Key("enter")
check("ENTER marks the highlighted photo", app.Marked[app.List[1]] == true and app.Marked[app.List[2]] == true and app.Marked[app.List[3]] == nil)

app.Key(nil, KEY_A)
check("A marks everything", next(app.Marked) ~= nil and (function() local n = 0 for _ in pairs(app.Marked) do n = n + 1 end return n end)() == 12)
app.Key(nil, KEY_A)
check("A again unmarks everything", next(app.Marked) == nil)

app.Key(nil, KEY_DELETE)
check("deleting with nothing marked says so", toasts[#toasts] == Phone.L("photos.nothingMarked"))

app.Key("enter")
app.Key("left")
app.Key("enter")
app.Key(nil, KEY_DELETE)
check("the first DELETE only asks for confirmation", #deleted.photos == 0 and string.find(toasts[#toasts], "2", 1, true) ~= nil)

app.Key(nil, KEY_DELETE)
check("the second DELETE removes the marked photos", #deleted.photos == 2 and #app.List == 10)
check("the list refreshes and the marks are gone", next(app.Marked) == nil and toasts[#toasts] == Phone.L("photos.deleted", 2))

app.Key(nil, KEY_A)
app.Key(nil, KEY_DELETE)
clock = clock + 5
app.Key(nil, KEY_DELETE)
check("a late second press has to be confirmed again", #deleted.photos == 2)

clock = clock + 1
app.Key(nil, KEY_DELETE)
check("pressing again in time deletes all of them", #deleted.photos == 12 and #app.List == 0 and app.Selecting == false)

app.Draw(400, 800)
check("an empty gallery draws its hint", drawn > 0)

photoNames = { "p3_normal.jpg", "p2_normal.jpg", "p1_normal.jpg" }
app.Open()

check("opening the app again reloads the list", #app.List == 3 and app.Viewing == false)

app.Key("enter")
check("ENTER opens the viewer", app.Viewing == true)
check("the viewer offers the wallpaper for photos", app.Hints()[2][1] == "hint.setWallpaper")

app.Key("enter")
check("ENTER in the viewer posts with a caption", posted[#posted][1] == "photo" and posted[#posted][3] == "hello")

app.Key(nil, KEY_W)
check("W sets the wallpaper", posted[#posted][1] == "wallpaper")

app.Key("right")
check("arrows browse inside the viewer", app.Sel == 2)

app.Key(nil, KEY_DELETE)
app.Key(nil, KEY_DELETE)
check("deleting from the viewer removes one photo and leaves the viewer", #app.List == 2 and app.Viewing == false)

check("backspace leaves the viewer first", (function() app.Key("enter") return app.Back() == true and app.Viewing == false end)())

app.Key(nil, KEY_TAB)
app.Key("enter")
check("a reel opens in the viewer", app.Viewing == true and app.Hints()[2][1] ~= "hint.setWallpaper")
app.Draw(400, 800)
app.Key("enter")
check("a reel is posted as a reel", posted[#posted][1] == "reel")
app.Key(nil, KEY_W)
check("reels have no wallpaper action", posted[#posted][1] == "reel")
app.Key(nil, KEY_DELETE)
app.Key(nil, KEY_DELETE)
check("a reel can be deleted from the viewer", #deleted.reels == 1 and #app.List == 3)

app.Key(nil, KEY_S)
check("backspace leaves select mode", app.Back() == true and app.Selecting == false)
check("backspace in the grid goes home", app.Back() == false)

photoNames = {}
for index = 40, 1, -1 do photoNames[#photoNames + 1] = "q" .. index .. "_normal.jpg" end
app.Tab = "photos"
app.Open()

for _ = 1, 25 do app.Key("down") end
for _ = 1, 40 do app.Draw(400, 800) end

check("the grid scrolls smoothly toward the selection", app.Scroll > 2 and app.Scroll <= app.ScrollTarget + 0.01)

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
