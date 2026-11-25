local Phone = DuckIFruit
local Util = Phone.Util
local Shared = Phone.AdminShared

Phone.Inventory = Phone.Inventory or {}

local Inventory = Phone.Inventory

local DATA_DIR = Util.DataDir

local function folderStats(path)
    local files = file.Find(path .. "/*", "DATA") or {}
    local bytes = 0

    for _, name in ipairs(files) do
        bytes = bytes + (file.Size(path .. "/" .. name, "DATA") or 0)
    end

    return #files, bytes
end

local function singleFileStats(path)
    if not file.Exists(path, "DATA") then return 0, 0 end

    return 1, file.Size(path, "DATA") or 0
end

local LOCATIONS = {
    feed_index = function() return singleFileStats(DATA_DIR .. "/feed.json") end,
    post_media = function() return folderStats(DATA_DIR .. "/media") end,
    legacy_images = function() return folderStats(DATA_DIR .. "/img") end,
    videos = function() return singleFileStats(DATA_DIR .. "/videos.json") end,
    blocked = function() return singleFileStats(DATA_DIR .. "/blocked.json") end,
    audit = function() return singleFileStats(DATA_DIR .. "/audit.json") end,
    backups = function() return folderStats(DATA_DIR .. "/backups") end,
    settings = function() return 0, 0 end,
}

---@return table[] items catalog entries with count and bytes filled in
function Inventory.Scan()
    local items = {}

    for _, entry in ipairs(Shared.Catalog) do
        local item = table.Copy(entry)
        local measure = LOCATIONS[entry.id]

        item.count, item.bytes = 0, 0

        if measure then
            item.count, item.bytes = measure()
        end

        items[#items + 1] = item
    end

    return items
end

---@return number total bytes the addon keeps in the data folder
function Inventory.TotalBytes()
    local total = 0

    for _, item in ipairs(Inventory.Scan()) do
        total = total + item.bytes
    end

    return total
end
