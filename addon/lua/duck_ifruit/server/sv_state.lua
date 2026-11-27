local Phone = DuckIFruit
local Util = Phone.Util

local BLOCKED_KEYS = bit.bor(IN_ATTACK, IN_ATTACK2, IN_USE, IN_RELOAD)
local CALL_BLOCKED_KEYS = bit.bor(IN_ATTACK, IN_ATTACK2, IN_RELOAD)

---@param ply Player
---@return boolean
function Phone.IsPhoneOpen(ply)
    return IsValid(ply) and ply:GetNWBool("IFruitOpen")
end

---@param ply Player
function Phone.ForceClose(ply)
    if not IsValid(ply) then return end

    ply:SetNWBool("IFruitOpen", false)
    Phone.SetPresenting(ply, nil)

    net.Start("IFruit_Close")
    net.Send(ply)

    hook.Run("DuckIFruitClosed", ply)
end

---@param ply Player
---@param locked boolean
function Phone.SetLocked(ply, locked)
    if not IsValid(ply) then return end

    ply:SetNWBool("IFruitLocked", locked and true or false)

    if locked then
        Phone.ForceClose(ply)
    end
end

---@param ply Player
---@param payload string|nil text shown as a QR on the phone screen, nil clears it
function Phone.SetPresenting(ply, payload)
    if not IsValid(ply) then return end

    local value = isstring(payload) and string.sub(payload, 1, 120) or ""

    ply:SetNWString("IFruitQR", value)
    ply:SetNWBool("IFruitPresenting", value ~= "")
end

---@param ply Player|nil nil sends to everyone
---@param title string
---@param text string
function Phone.Notify(ply, title, text)
    net.Start("IFruit_Notify")
    net.WriteString(string.sub(tostring(title), 1, 40))
    net.WriteString(string.sub(tostring(text or ""), 1, 120))

    if IsValid(ply) then
        net.Send(ply)
    else
        net.Broadcast()
    end
end

local function canOpenPhone(ply)
    if not ply:Alive() then return false end
    if ply:InVehicle() then return false end
    if ply:GetObserverMode() ~= OBS_MODE_NONE then return false end
    if ply:GetNWBool("IFruitLocked") then return false end

    return hook.Run("DuckIFruitCanOpen", ply) ~= false
end

net.Receive("IFruit_State", function(_, ply)
    if not Util.Cooldown(ply, "state", 0.25) then return end

    local wantsOpen = net.ReadBool()

    if wantsOpen and not canOpenPhone(ply) then
        Phone.ForceClose(ply)
        return
    end

    ply:SetNWBool("IFruitOpen", wantsOpen)

    if not wantsOpen then
        Phone.SetPresenting(ply, nil)
    end

    hook.Run(wantsOpen and "DuckIFruitOpened" or "DuckIFruitClosed", ply)
end)

hook.Add("StartCommand", "DuckIFruit.BlockInteract", function(ply, cmd)
    if ply:GetNWBool("IFruitOpen") then
        cmd:RemoveKey(BLOCKED_KEYS)
        cmd:SetImpulse(0)

        return
    end

    if ply:GetNWBool("IFruitInCall") and ply:GetNWString("IFruitCallPose") == "ear" then
        cmd:RemoveKey(CALL_BLOCKED_KEYS)
    end
end)

local function blockWhileOpen(ply)
    if ply:GetNWBool("IFruitOpen") then return false end
end

hook.Add("PlayerUse", "DuckIFruit.BlockUse", blockWhileOpen)
hook.Add("AllowPlayerPickup", "DuckIFruit.BlockPickup", blockWhileOpen)
hook.Add("PlayerSwitchFlashlight", "DuckIFruit.BlockFlashlight", blockWhileOpen)

hook.Add("PlayerSwitchWeapon", "DuckIFruit.BlockWeaponSwitch", function(ply)
    if ply:GetNWBool("IFruitOpen") then return true end
end)

hook.Add("PlayerSpray", "DuckIFruit.BlockSpray", function(ply)
    if ply:GetNWBool("IFruitOpen") then return true end
end)

local function closeSilently(ply)
    ply:SetNWBool("IFruitOpen", false)
    Phone.SetPresenting(ply, nil)
end

hook.Add("PlayerDeath", "DuckIFruit.CloseOnDeath", closeSilently)
hook.Add("PlayerSilentDeath", "DuckIFruit.CloseOnSilentDeath", closeSilently)
hook.Add("PlayerSpawn", "DuckIFruit.CloseOnSpawn", closeSilently)

hook.Add("PlayerEnteredVehicle", "DuckIFruit.CloseInVehicle", function(ply)
    if Phone.IsPhoneOpen(ply) then
        Phone.ForceClose(ply)
    end
end)
