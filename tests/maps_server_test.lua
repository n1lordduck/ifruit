local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

local counter = Stubs.counter()
local check = counter.check

local globals = {}
SetGlobalBool = function(name, value) globals[name] = value end

DuckIFruit = {}

for _, path in ipairs({ "shared/sh_framework.lua", "shared/sh_config.lua", "shared/sh_settings.lua", "server/sv_util.lua", "server/sv_settings.lua" }) do
    Stubs.load(root, path)
end

local Phone = DuckIFruit

timer.Simple = function(_, fn) fn() end
Stubs.load(root, "server/sv_maps.lua")

check("the map rules are published when the server starts", globals.IFruitMapEnabled == true and globals.IFruitMapPlayers == true)

Phone.SetSetting("maps.showPlayers", false)
check("hiding players is published to every client", globals.IFruitMapPlayers == false and globals.IFruitMapEnabled == true)

Phone.SetSetting("maps.enabled", false)
check("turning the app off is published", globals.IFruitMapEnabled == false)

Phone.ResetSetting("maps.enabled")
Phone.ResetSetting("maps.showPlayers")
check("resetting the settings republishes the defaults", globals.IFruitMapEnabled == true and globals.IFruitMapPlayers == true)

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
