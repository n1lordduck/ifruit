local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
KEY_B, KEY_N = 12, 24

local counter = Stubs.counter()
local check = counter.check

local convars = {}

local function newConVar(name, default)
    local convar = { value = tostring(default), default = tostring(default) }

    function convar:GetInt() return math.floor(tonumber(self.value) or 0) end
    function convar:GetFloat() return tonumber(self.value) or 0 end
    function convar:GetDefault() return self.default end

    convars[name] = convar

    return convar
end

CreateClientConVar = newConVar
GetConVar = function(name) return convars[name] end
RunConsoleCommand = function(name, value) convars[name].value = tostring(value) end

local function migrate()
    local migrateFn

    timer.Simple = function(_, fn) migrateFn = fn end
    dofile(root .. "/lua/duck_ifruit/client/cl_convars.lua")

    return migrateFn
end

local function scenario(keyValue, brightness, version)
    local fn = migrate()

    convars.ifruit_key.value = tostring(keyValue)
    convars.ifruit_brightness.value = tostring(brightness)
    convars.ifruit_prefsversion.value = tostring(version)

    fn()
end

scenario(KEY_B, 0.7, 1)
check("the default key is now N", convars.ifruit_key:GetDefault() == tostring(KEY_N))
check("a player still on the old B default moves to N", convars.ifruit_key:GetInt() == KEY_N)
check("the preferences version is bumped", convars.ifruit_prefsversion:GetInt() == 3)

scenario(30, 0.7, 1)
check("a player who chose another key keeps it", convars.ifruit_key:GetInt() == 30)

scenario(KEY_B, 1, 0)
check("a brand new profile migrates brightness and key", convars.ifruit_brightness:GetFloat() == 0.7 and convars.ifruit_key:GetInt() == KEY_N)

scenario(KEY_B, 0.7, 2)
check("an up to date profile is left alone", convars.ifruit_key:GetInt() == KEY_B)

scenario(0, 0.7, 2)
check("a profile with no key configured gets N", convars.ifruit_key:GetInt() == KEY_N)

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
