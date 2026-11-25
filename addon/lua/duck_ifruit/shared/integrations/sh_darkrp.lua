local Phone = DuckIFruit

---@return boolean
local function darkRpLoaded()
    return istable(DarkRP)
end

---@param ply Player
---@return boolean
local function isArrested(ply)
    return IsValid(ply) and isfunction(ply.isArrested) and ply:isArrested() == true
end

hook.Add("DuckIFruitCanOpen", "DuckIFruit.DarkRPArrested", function(ply)
    if darkRpLoaded() and isArrested(ply) then return false end
end)

Phone.DarkRP = Phone.DarkRP or {}

---@return boolean
function Phone.DarkRP.IsLoaded()
    return darkRpLoaded()
end
