local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true

local counter = Stubs.counter()
local check = counter.check

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

local PHOTOS, REELS, CACHE = "duck_ifruit/photos", "duck_ifruit/reels", "duck_ifruit/cache"

local function sortedDesc(directory)
    local names = file.Find(directory .. "/*.jpg") or {}

    table.sort(names, function(a, b) return a > b end)

    return names
end

file.Size = function(path) return Stubs.files[path] and #Stubs.files[path] or -1 end

Phone.PhotoMats = {}
Phone.LocalMaterials = {}
Phone.Media = { Entries = { a = {}, b = {} } }
Phone.PhotoPath = function(name) return PHOTOS .. "/" .. name end
Phone.PhotoThumbPath = function(name) return PHOTOS .. "/thumbs/" .. name end
Phone.ListPhotos = function() return sortedDesc(PHOTOS) end
Phone.Reel = {
    Dir = function() return REELS end,
    ThumbPath = function(name) return REELS .. "/thumbs/" .. name end,
    List = function() return sortedDesc(REELS) end,
}

local forgotten = {}
Phone.ForgetWallpaperPhoto = function(name) forgotten[#forgotten + 1] = name end

CreateConVar("ifruit_keepphotos", "0")
CreateConVar("ifruit_keepreels", "0")
GetConVar = function(name) return Stubs.convars[name] end

dofile(root .. "/lua/duck_ifruit/client/cl_storage.lua")

local Storage = Phone.Storage

local function seed()
    Stubs.files = {}

    for index = 1, 5 do
        local name = "170000000" .. index .. "_normal.jpg"

        Stubs.files[PHOTOS .. "/" .. name] = string.rep("p", 1000 * index)
        Stubs.files[PHOTOS .. "/thumbs/" .. name] = "t"
        Stubs.files[REELS .. "/170000000" .. index .. "_24_12.jpg"] = string.rep("r", 2000)
        Stubs.files[REELS .. "/thumbs/170000000" .. index .. "_24_12.jpg"] = "t"
        Stubs.files[CACHE .. "/post" .. index .. ".jpg"] = string.rep("c", 500)
    end
end

seed()

check("sizes are summed over the photos", Storage.PhotoBytes() == 15000)
check("sizes are summed over the reels", Storage.ReelBytes() == 10000)
check("the downloads cache is measured", Storage.CacheBytes() == 2500)
check("bytes are written for people", Storage.FormatBytes(900) == "900 B" and Storage.FormatBytes(2048) == "2 KB" and Storage.FormatBytes(3 * 1048576) == "3.0 MB")

local newest = Phone.ListPhotos()[1]
local removed = Storage.DeletePhotos({ newest })

check("deleting named photos removes only those", removed == 1 and #Phone.ListPhotos() == 4)
check("the thumbnail goes with the photo", Stubs.files[PHOTOS .. "/thumbs/" .. newest] == nil)
check("a deleted photo stops being the wallpaper", forgotten[1] == newest)

removed = Storage.DeletePhotos()
check("deleting with no names clears every photo", removed == 4 and #Phone.ListPhotos() == 0)

removed = Storage.DeleteReels({ Phone.Reel.List()[1] })
check("deleting named reels removes only those", removed == 1 and #Phone.Reel.List() == 4)

removed = Storage.DeleteReels()
check("deleting with no names clears every reel and thumbnail", removed == 4 and #Phone.Reel.List() == 0 and Stubs.files[REELS .. "/thumbs/1700000002_24_12.jpg"] == nil)

local cleared = Storage.ClearCache()
check("clearing the cache removes the files and forgets the entries", cleared == 5 and #Storage.CacheFiles() == 0 and next(Phone.Media.Entries) == nil)

seed()
Stubs.convars.ifruit_keepphotos:SetString("0")
Storage.Trim()
check("a limit of zero keeps everything", #Phone.ListPhotos() == 5 and #Phone.Reel.List() == 5)

Stubs.convars.ifruit_keepphotos:SetString("2")
Stubs.convars.ifruit_keepreels:SetString("3")
local photos, reels = Storage.Trim()

check("trimming reports what it deleted", photos == 3 and reels == 2)
check("trimming keeps the newest photos", table.concat(Phone.ListPhotos(), ",") == "1700000005_normal.jpg,1700000004_normal.jpg")
check("trimming keeps the newest reels", #Phone.Reel.List() == 3 and Phone.Reel.List()[1] == "1700000005_24_12.jpg")

photos, reels = Storage.Trim()
check("trimming again with nothing extra deletes nothing", photos == 0 and reels == 0)

check("the phone trims when it opens", Stubs.hooks.DuckIFruitOpened["DuckIFruit.StorageTrim"] == Storage.Trim)

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
