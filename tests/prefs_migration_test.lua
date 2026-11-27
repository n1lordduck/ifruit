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
    function convar:GetString() return tostring(self.value) end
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
check("the preferences version is bumped", convars.ifruit_prefsversion:GetInt() == 5)

scenario(30, 0.7, 1)
check("a player who chose another key keeps it", convars.ifruit_key:GetInt() == 30)

scenario(KEY_B, 1, 0)
check("a brand new profile migrates brightness and key", convars.ifruit_brightness:GetFloat() == 0.7 and convars.ifruit_key:GetInt() == KEY_N)

scenario(KEY_B, 0.7, 2)
check("an up to date profile is left alone", convars.ifruit_key:GetInt() == KEY_B)

scenario(0, 0.7, 2)
check("a profile with no key configured gets N", convars.ifruit_key:GetInt() == KEY_N)

scenario(KEY_N, 0.7, 3)
convars.ifruit_hold.value = "15 5 -4"
convars.ifruit_campitch.value = "12"
convars.ifruit_prefsversion.value = "3"
Stubs.timers = {}
local runMigration = migrate()
convars.ifruit_hold.value = "15 5 -4"
convars.ifruit_campitch.value = "12"
convars.ifruit_prefsversion.value = "3"
runMigration()
check("the old hold position moves to the lower default", convars.ifruit_hold:GetString() == convars.ifruit_hold:GetDefault())
check("the old camera pitch moves to the new default", convars.ifruit_campitch:GetFloat() == 20)

local customRun = migrate()
convars.ifruit_hold.value = "10 3 -8"
convars.ifruit_campitch.value = "30"
convars.ifruit_prefsversion.value = "3"
customRun()
check("a hold position the player chose is kept", convars.ifruit_hold:GetString() == "10 3 -8")
check("a camera pitch the player chose is kept", convars.ifruit_campitch:GetFloat() == 30)

local fiveRun = migrate()
convars.ifruit_hold.value = "13 6 -14"
convars.ifruit_prefsversion.value = "4"
fiveRun()
check("the previous default hold moves to the natural one", convars.ifruit_hold:GetString() == convars.ifruit_hold:GetDefault())

local keepRun = migrate()
convars.ifruit_hold.value = "9 3 -12"
convars.ifruit_prefsversion.value = "4"
keepRun()
check("a hold position chosen by the player survives this migration too", convars.ifruit_hold:GetString() == "9 3 -12")

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
