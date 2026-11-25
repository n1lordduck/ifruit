local Phone = DuckIFruit

local FOLDERS = {
    "models/duck_ifruit",
    "materials/models/duck_ifruit",
}

local function addFolder(folder)
    local files = file.Find(folder .. "/*", "GAME") or {}

    for _, name in ipairs(files) do
        resource.AddSingleFile(folder .. "/" .. name)
    end

    return #files
end

---@return number count of files sent to clients
function Phone.RegisterResources()
    local total = 0

    for _, folder in ipairs(FOLDERS) do
        total = total + addFolder(folder)
    end

    Phone:Debug("phone resources sent to clients: " .. total)

    return total
end

Phone.RegisterResources()
