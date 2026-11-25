---@class DuckIFruit
---@field Name string
---@field Version string
---@field APIVersion number
DuckIFruit = DuckIFruit or {}

DuckIFruit.Name = "DuckIFruit"
DuckIFruit.Version = "0.3.0"
DuckIFruit.APIVersion = 1

DuckIFruit.LogColors = {
    Prefix = Color(150, 90, 240),
    Server = Color(13, 221, 176),
    Client = Color(6, 240, 37),
    Warning = Color(255, 190, 60),
    Error = Color(255, 90, 90),
}

local debugConVar = CreateConVar("ifruit_debug", "0", FCVAR_ARCHIVE, "Shows extra phone logs (0 or 1)")

local function realmTag()
    if SERVER then
        return DuckIFruit.LogColors.Server, " [SERVER] "
    end

    return DuckIFruit.LogColors.Client, " [CLIENT] "
end

local function writeLog(messageColor, message)
    local tagColor, tag = realmTag()

    MsgC(
        DuckIFruit.LogColors.Prefix, "[" .. DuckIFruit.Name .. "]",
        tagColor, tag,
        messageColor, tostring(message), "\n"
    )
end

---@param message any
function DuckIFruit:Print(message)
    writeLog(color_white, message)
end

---@param message any
function DuckIFruit:Warn(message)
    writeLog(self.LogColors.Warning, message)
end

---@param message any
function DuckIFruit:Error(message)
    writeLog(self.LogColors.Error, message)
end

---@param message any
function DuckIFruit:Debug(message)
    if debugConVar:GetBool() then
        writeLog(color_white, message)
    end
end

---@param ply Player
---@return string
function DuckIFruit.PlayerKey(ply)
    if not IsValid(ply) then return "0" end

    local steamId = ply:SteamID64()

    if steamId and steamId ~= "" then
        return steamId
    end

    return "0" .. tostring(ply:UserID())
end

---@param key string
---@return Player|nil
function DuckIFruit.FindPlayer(key)
    for _, ply in ipairs(player.GetAll()) do
        if DuckIFruit.PlayerKey(ply) == key then
            return ply
        end
    end
end
