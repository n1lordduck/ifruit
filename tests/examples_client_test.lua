local root = arg[1]
local here = arg[0]:match("^(.*)/[^/]*$") or "."

dofile(here .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
local fakeNow = 0
RealTime = function() fakeNow = fakeNow + 2 return fakeNow end
TEXT_ALIGN_CENTER, TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT = 1, 0, 2
KEY_B = 12

local counter = Stubs.counter()
local check = counter.check

local drawn = {}

DuckIFruit = {}
Stubs.load(root, "shared/sh_framework.lua")

local Phone = DuckIFruit

Phone.Colors = setmetatable({}, { __index = function() return Color(0, 0, 0) end })
Phone.Draw = setmetatable({ Glyphs = {} }, {
    __index = function(_, name)
        return function(...) drawn[#drawn + 1] = { name = name, args = { ... } } end
    end,
})

LocalPlayer = function() return Stubs.makePlayer("Local", "76561198000000009") end
surface = { SetFont = function() end, GetTextSize = function(text) return #tostring(text) * 7, 14 end }
Phone.GoHome = function() end

dofile(root .. "/lua/duck_ifruit/client/cl_registry.lua")
dofile(root .. "/lua/duck_ifruit/client/apps/cl_misc.lua")

dofile(here .. "/../examples/ifruit_example/lua/autorun/ifruit_example.lua")
hook.Run("DuckIFruitReady", Phone)

local app = Phone.Apps.example_counter

check("the example app is registered", app ~= nil)
check("the app is listed on the home screen", Phone.AppList[#Phone.AppList] == app)
check("the app name is translated", Phone.AppName(app) == "Counter")

app.Draw(400, 800)
check("the app draws its counter", drawn[#drawn].args[1] == "Taps: 0")

app.Key("enter")
app.Key("enter")
app.Draw(400, 800)
check("ENTER counts a tap", drawn[#drawn].args[1] == "Taps: 2")

app.Key("down")
app.Draw(400, 800)
check("DOWN resets the counter", drawn[#drawn].args[1] == "Taps: 0")

local info = Phone.WeatherInfo()

check("the weather provider feeds the Weather app", info ~= nil and info.label == "Always sunny" and info.place == "Example City")

CreateConVar("ifruit_example_weather", "1"):SetString("0")

check("the provider steps aside when disabled", Phone.WeatherInfo() == nil)

local value, text = Stubs.hooks.DuckIFruitBalance.IFruitExample()

check("the balance hook returns the amount and its text", value == 1234 and text == "$1,234")

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
