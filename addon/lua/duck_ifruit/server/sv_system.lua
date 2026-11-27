local Phone = DuckIFruit
local Util = Phone.Util

local AIRPLANE_COOLDOWN = 0.5

---@param ply Player
---@return boolean
function Phone.IsAirplane(ply)
    return ply:GetNWBool("IFruitAirplane")
end

net.Receive("IFruit_Airplane", function(_, ply)
    if not Util.Cooldown(ply, "airplane", AIRPLANE_COOLDOWN) then return end

    local on = net.ReadBool()

    ply:SetNWBool("IFruitAirplane", on)

    if on and Phone.EndCall then Phone.EndCall(ply) end
    if not on and Phone.FlushPendingChat then Phone.FlushPendingChat(ply) end
end)
