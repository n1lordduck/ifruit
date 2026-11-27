local now = 1000000

bit = {
    bxor = function(a, b) return a ~ b end,
    band = function(a, b) return a & b end,
    lshift = function(a, b) return a << b end,
    rshift = function(a, b) return a >> b end,
    bor = function(a, b) return a | b end,
}

SERVER, CLIENT = true, false
FCVAR_ARCHIVE, FCVAR_PROTECTED = 1, 2
IN_ATTACK, IN_ATTACK2, IN_USE, IN_RELOAD, OBS_MODE_NONE = 1, 2, 4, 8, 0
HUD_PRINTCONSOLE = 2

Stubs = { toServer = {}, files = {}, sent = {}, receivers = {}, timers = {}, hooks = {}, commands = {}, convars = {}, players = {} }

function Stubs.setTime(value) now = value end
function Stubs.advance(seconds) now = now + seconds end

CurTime = function() return now end
Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a or 255 } end
color_white = Color(255, 255, 255)
MsgC = function() end
isstring = function(v) return type(v) == "string" end
isfunction = function(v) return type(v) == "function" end
istable = function(v) return type(v) == "table" end
isbool = function(v) return type(v) == "boolean" end
IsValid = function(o) return type(o) == "table" and o.valid ~= false end
unpack = unpack or table.unpack
math.Clamp = function(v, lo, hi) return math.max(lo, math.min(hi, v)) end
string.Trim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
string.StartWith = function(s, prefix) return string.sub(s, 1, #prefix) == prefix end

table.Copy = function(source)
    if type(source) ~= "table" then return source end
    local copy = {}
    for key, value in pairs(source) do copy[key] = table.Copy(value) end
    return copy
end
table.HasValue = function(list, value)
    for _, item in ipairs(list) do if item == value then return true end end
    return false
end
table.RemoveByValue = function(list, value)
    for index, item in ipairs(list) do
        if item == value then table.remove(list, index) return index end
    end
end

CreateConVar = function(name, default)
    local convar = Stubs.convars[name]
    if not convar then
        convar = { value = tostring(default) }
        function convar:GetBool() return self.value == "1" or self.value == "true" end
        function convar:GetInt() return math.floor(tonumber(self.value) or 0) end
        function convar:GetFloat() return tonumber(self.value) or 0 end
        function convar:GetString() return self.value end
        function convar:SetString(v) self.value = tostring(v) end
        Stubs.convars[name] = convar
    end
    return convar
end

local function directoryOf(path)
    return (path:match("^(.*)/[^/]*$")) or ""
end

file = {
    CreateDir = function() end,
    Read = function(path) return Stubs.files[path] end,
    Write = function(path, data) Stubs.files[path] = data end,
    Delete = function(path) Stubs.files[path] = nil end,
    Exists = function(path) return Stubs.files[path] ~= nil end,
    Size = function(path) return Stubs.files[path] and #Stubs.files[path] or -1 end,
    Find = function(pattern)
        local dir = directoryOf(pattern)
        local list = {}
        for path in pairs(Stubs.files) do
            if directoryOf(path) == dir then list[#list + 1] = path:match("[^/]*$") end
        end
        table.sort(list)
        return list, {}
    end,
}

local function serialize(v)
    if type(v) == "table" then
        local parts = {}
        for k, x in pairs(v) do parts[#parts + 1] = "[" .. string.format("%q", k) .. "]=" .. serialize(x) end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    if type(v) == "boolean" or type(v) == "number" then return tostring(v) end
    return (string.format("%q", v):gsub("\\\n", "\\n"))
end

util = {
    AddNetworkString = function() end,
    TableToJSON = function(t) return "return " .. serialize(t) end,
    JSONToTable = function(s) local chunk = load(s); return chunk and chunk() end,
    Compress = function(s) return s end,
    Decompress = function(s) return s end,
}

hook = {
    Add = function(name, id, fn) Stubs.hooks[name] = Stubs.hooks[name] or {}; Stubs.hooks[name][id] = fn end,
    Run = function(name, ...)
        for _, fn in pairs(Stubs.hooks[name] or {}) do fn(...) end
    end,
}
timer = { Create = function(id, _, _, fn) Stubs.timers[id] = fn end, Remove = function(id) Stubs.timers[id] = nil end }
concommand = { Add = function(name, fn) Stubs.commands[name] = fn end }

local current, incoming
net = {
    Start = function(name) current = { name = name, values = {} } end,
    WriteString = function(v) table.insert(current.values, v) end,
    WriteUInt = function(v) table.insert(current.values, v) end,
    WriteBool = function(v) table.insert(current.values, v) end,
    WriteData = function(v) table.insert(current.values, v) end,
    WriteEntity = function(v) table.insert(current.values, v) end,
    WriteFloat = function(v) table.insert(current.values, v) end,
    Send = function(ply) current.to = ply; table.insert(Stubs.sent, current); current = nil end,
    SendToServer = function() table.insert(Stubs.toServer, current); current = nil end,
    Broadcast = function() table.insert(Stubs.sent, current); current = nil end,
    Receive = function(name, fn) Stubs.receivers[name] = fn end,
    ReadString = function() return table.remove(incoming, 1) end,
    ReadUInt = function() return table.remove(incoming, 1) end,
    ReadBool = function() return table.remove(incoming, 1) end,
    ReadData = function() return table.remove(incoming, 1) end,
    ReadEntity = function() return table.remove(incoming, 1) end,
    ReadFloat = function() return table.remove(incoming, 1) end,
}

function Stubs.deliver(name, ply, ...)
    incoming = { ... }
    Stubs.receivers[name](0, ply)
end

function Stubs.messagesTo(ply, name)
    local list = {}
    for _, message in ipairs(Stubs.sent) do
        if message.to == ply and message.name == name then list[#list + 1] = message end
    end
    return list
end

function Stubs.lastTo(ply, name)
    local list = Stubs.messagesTo(ply, name)
    return list[#list]
end

function Stubs.decoded(message)
    return util.JSONToTable(message.values[2])
end

function Stubs.makePlayer(name, key, options)
    options = options or {}
    local ply = { name = name, key = key, valid = true, superadmin = options.superadmin == true, printed = {} }
    function ply:Nick() return self.name end
    function ply:SteamID64() return self.key end
    function ply:UserID() return 1 end
    function ply:IsSuperAdmin() return self.superadmin end
    function ply:PrintMessage(_, text) table.insert(self.printed, text) end
    function ply:GetInfo() return options.lang or "en" end
    ply.nw = {}
    function ply:SetNWBool(name, value) self.nw[name] = value end
    function ply:GetNWBool(name) return self.nw[name] == true end
    Stubs.players[#Stubs.players + 1] = ply
    return ply
end

player = { GetAll = function() return Stubs.players end }

CreateClientConVar = CreateClientConVar or function(name, default) return CreateConVar(name, default) end
GetConVar = GetConVar or function(name) return Stubs.convars[name] end
RunConsoleCommand = RunConsoleCommand or function() end
cvars = cvars or { AddChangeCallback = function() end }
timer.Simple = timer.Simple or function(_, fn) fn() end
isstring = isstring or function(v) return type(v) == "string" end

local LANGUAGES = { "en", "pt-br", "de", "ru", "es" }

function Stubs.loadLang(root)
    dofile(root .. "/lua/duck_ifruit/shared/sh_lang.lua")

    for _, code in ipairs(LANGUAGES) do
        dofile(root .. "/lua/duck_ifruit/shared/lang/" .. code .. ".lua")
    end
end

function Stubs.load(root, path)
    dofile(root .. "/lua/duck_ifruit/" .. path)

    if path == "shared/sh_framework.lua" then
        dofile(root .. "/lua/duck_ifruit/shared/sh_text.lua")
        Stubs.loadLang(root)
    end
end

Stubs.dir = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "."

function Stubs.readFixture(root, name)
    local handle = assert(io.open(Stubs.dir .. "/fixtures/" .. name, "rb"))
    local data = handle:read("*a")
    handle:close()
    return data
end

function Stubs.counter()
    local state = { failures = 0 }
    function state.check(label, condition)
        print((condition and "ok   " or "FAIL ") .. label)
        if not condition then state.failures = state.failures + 1 end
    end
    function state.finish()
        print(state.failures == 0 and "ALL PASSED" or (state.failures .. " FAILED"))
        os.exit(state.failures == 0 and 0 or 1)
    end
    return state
end

table.KeyFromValue = table.KeyFromValue or function(tbl, value) for k, v in pairs(tbl) do if v == value then return k end end end
table.Count = table.Count or function(tbl) local n = 0 for _ in pairs(tbl) do n = n + 1 end return n end
Stubs.globals = Stubs.globals or {}
SetGlobalBool = SetGlobalBool or function(name, value) Stubs.globals[name] = value end
GetGlobalBool = GetGlobalBool or function(name, default) if Stubs.globals[name] == nil then return default end return Stubs.globals[name] end
