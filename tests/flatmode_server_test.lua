local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

local failures = 0
local function check(label, condition)
    print((condition and "ok   " or "FAIL ") .. label)
    if not condition then failures = failures + 1 end
end

local callbacks = {}
cvars = { AddChangeCallback = function(name, fn) callbacks[name] = fn end }

local published = {}
SetGlobalBool = function(name, value) published[#published + 1] = { name = name, value = value } end
timer.Simple = function(_, fn) fn() end

DuckIFruit = {}
local Phone = DuckIFruit

for _, path in ipairs({ "shared/sh_framework.lua", "shared/sh_config.lua", "shared/sh_settings.lua", "server/sv_util.lua", "server/sv_settings.lua", "server/sv_flatmode.lua" }) do
    Stubs.load(root, path)
end

local function last() return published[#published] end

check("the server publishes the setting when it loads", last() and last().name == "IFruitForce2D" and last().value == false)

Phone.SetSetting("phone.force2d", true)
check("turning it on reaches the clients", last().value == true)

Phone.SetSetting("phone.force2d", false)
check("turning it off reaches the clients", last().value == false)

local before = #published
Phone.SetSetting("chat.enabled", false)
check("other settings do not republish it", #published == before)

local function changeFromConsole(id, value)
    local name = Phone.Settings.ConVarName(id)

    Stubs.convars[name]:SetString(value)
    callbacks[name](name, "", value)
end

before = #published
changeFromConsole("phone.force2d", "1")
check("a change typed in the server console or server.cfg reaches the clients", #published == before + 1 and last().value == true)
check("the console change reads back as the new value", Phone.GetSetting("phone.force2d") == true)

changeFromConsole("phone.force2d", "0")
check("turning it off from the console reaches the clients too", last().value == false)

before = #published
Phone.SetSetting("phone.force2d", true)
check("a change made through SetSetting publishes only once", #published == before + 1)

before = #published
changeFromConsole("phone.force2d", "1")
check("repeating the same console value does not republish", #published == before)

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
