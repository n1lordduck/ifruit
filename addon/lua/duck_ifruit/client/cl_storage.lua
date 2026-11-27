local Phone = DuckIFruit

Phone.Storage = Phone.Storage or {}

local Storage = Phone.Storage

local CACHE_DIR = "duck_ifruit/cache"
local STARTUP_TRIM_DELAY = 6

local function fileBytes(path)
    local size = file.Size(path, "DATA")

    return size and size > 0 and size or 0
end

local function sumBytes(paths)
    local total = 0

    for _, path in ipairs(paths) do total = total + fileBytes(path) end

    return total
end

local function photoPaths(names)
    local paths = {}

    for _, name in ipairs(names) do paths[#paths + 1] = Phone.PhotoPath(name) end

    return paths
end

local function reelPaths(names)
    local paths = {}

    for _, name in ipairs(names) do paths[#paths + 1] = Phone.Reel.Dir() .. "/" .. name end

    return paths
end

---@param bytes number
---@return string
function Storage.FormatBytes(bytes)
    if bytes >= 1048576 then return string.format("%.1f MB", bytes / 1048576) end
    if bytes >= 1024 then return string.format("%.0f KB", bytes / 1024) end

    return bytes .. " B"
end

---@return string[]
function Storage.CacheFiles()
    local names = file.Find(CACHE_DIR .. "/*.jpg", "DATA") or {}
    local paths = {}

    for _, name in ipairs(names) do paths[#paths + 1] = CACHE_DIR .. "/" .. name end

    return paths
end

---@param names string[]|nil photo file names, nil means every photo
---@return number bytes
function Storage.PhotoBytes(names)
    return sumBytes(photoPaths(names or Phone.ListPhotos()))
end

---@param names string[]|nil reel file names, nil means every reel
---@return number bytes
function Storage.ReelBytes(names)
    return sumBytes(reelPaths(names or Phone.Reel.List()))
end

---@return number bytes
function Storage.CacheBytes()
    return sumBytes(Storage.CacheFiles())
end

---@param names string[]|nil photo file names, nil deletes every photo
---@return number deleted
function Storage.DeletePhotos(names)
    names = names or Phone.ListPhotos()

    for _, name in ipairs(names) do
        Phone.ForgetWallpaperPhoto(name)
        file.Delete(Phone.PhotoPath(name))
        file.Delete(Phone.PhotoThumbPath(name))

        Phone.PhotoMats[name] = nil
        Phone.LocalMaterials[Phone.PhotoThumbPath(name)] = nil
    end

    return #names
end

---@param names string[]|nil reel file names, nil deletes every reel
---@return number deleted
function Storage.DeleteReels(names)
    names = names or Phone.Reel.List()

    for _, name in ipairs(names) do
        file.Delete(Phone.Reel.Dir() .. "/" .. name)
        file.Delete(Phone.Reel.ThumbPath(name))

        Phone.LocalMaterials[Phone.Reel.ThumbPath(name)] = nil
    end

    return #names
end

---@return number deleted
function Storage.ClearCache()
    local paths = Storage.CacheFiles()

    for _, path in ipairs(paths) do file.Delete(path) end

    for key in pairs(Phone.Media.Entries) do Phone.Media.Entries[key] = nil end

    return #paths
end

local function olderThan(list, keep)
    local older = {}

    for index = keep + 1, #list do older[#older + 1] = list[index] end

    return older
end

---@return number photos deleted
---@return number reels deleted
function Storage.Trim()
    local keepPhotos = GetConVar("ifruit_keepphotos"):GetInt()
    local keepReels = GetConVar("ifruit_keepreels"):GetInt()
    local photos, reels = 0, 0

    if keepPhotos > 0 then
        photos = Storage.DeletePhotos(olderThan(Phone.ListPhotos(), keepPhotos))
    end

    if keepReels > 0 then
        reels = Storage.DeleteReels(olderThan(Phone.Reel.List(), keepReels))
    end

    return photos, reels
end

hook.Add("DuckIFruitOpened", "DuckIFruit.StorageTrim", Storage.Trim)

timer.Simple(STARTUP_TRIM_DELAY, Storage.Trim)
