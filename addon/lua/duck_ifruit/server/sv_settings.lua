local Phone = DuckIFruit
local Settings = Phone.Settings

local CONVAR_FLAGS = bit.bor(FCVAR_ARCHIVE, FCVAR_PROTECTED)

---@type table<string, ConVar>
local convars = {}

---@type table<string, any>
local known = {}

local function readConVar(def, convar)
    if def.type == "bool" then return convar:GetBool() end

    if def.type == "int" then
        return math.Clamp(math.floor(convar:GetInt()), def.min, def.max)
    end

    if def.type == "float" then
        return math.Clamp(convar:GetFloat(), def.min, def.max)
    end

    return convar:GetString()
end

local function announceConsoleChange(def)
    local value = readConVar(def, convars[def.id])
    local previous = known[def.id]

    if value == previous then return end

    known[def.id] = value

    hook.Run("DuckIFruitSettingChanged", def.id, previous, value, nil)
    Phone.Audit(nil, "config", string.format("%s: %s -> %s", def.id, tostring(previous), tostring(value)))
end

local function createConVar(def)
    if convars[def.id] then return end

    local name = Settings.ConVarName(def.id)

    convars[def.id] = CreateConVar(name, Settings.ToString(def, def.default), CONVAR_FLAGS, def.summary)
    known[def.id] = readConVar(def, convars[def.id])

    cvars.AddChangeCallback(name, function() announceConsoleChange(def) end, "DuckIFruit.Setting." .. def.id)
end

Settings.OnRegister = createConVar

for _, def in pairs(Settings.Definitions) do
    createConVar(def)
end

---@param id string
---@return any|nil value setting value, clamped to the allowed range
function Phone.GetSetting(id)
    local def = Settings.Definitions[id]

    if not def then return nil end

    local convar = convars[id]

    if not convar then return def.default end

    return readConVar(def, convar)
end

---@param actor Player|nil nil means the server console
---@return string
function Phone.ActorLabel(actor)
    if not IsValid(actor) then return "console" end

    return actor:Nick() .. " (" .. Phone.PlayerKey(actor) .. ")"
end

---@param actor Player|nil
---@param action string
---@param detail string
function Phone.Audit(actor, action, detail)
    hook.Run("DuckIFruitAudit", actor, action, detail)
end

---@param actor Player|nil nil means the server console
---@return boolean
function Phone.IsOperator(actor)
    return not IsValid(actor) or actor:IsSuperAdmin()
end

---@param id string
---@param raw any
---@param actor Player|nil
---@return boolean ok
---@return string|nil err
function Phone.SetSetting(id, raw, actor)
    local def = Settings.Definitions[id]

    if not def then return false, "unknown setting" end

    local value, err = Settings.Coerce(def, raw)

    if value == nil then return false, err end

    local old = Phone.GetSetting(id)

    known[id] = value
    convars[id]:SetString(Settings.ToString(def, value))
    known[id] = readConVar(def, convars[id])

    if old ~= value then
        hook.Run("DuckIFruitSettingChanged", id, old, value, actor)
        Phone.Audit(actor, "config", string.format("%s: %s -> %s", id, tostring(old), tostring(value)))
    end

    return true
end

---@param id string
---@param actor Player|nil
---@return boolean ok
---@return string|nil err
function Phone.ResetSetting(id, actor)
    local def = Settings.Definitions[id]

    if not def then return false, "unknown setting" end

    return Phone.SetSetting(id, def.default, actor)
end
