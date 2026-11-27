local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
TEXT_ALIGN_CENTER, TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT = 1, 0, 2
KEY_P = 16

local counter = Stubs.counter()
local check = counter.check

RealTime = function() return 50 end
FrameTime = function() return 0.016 end
IsValid = function(o) return type(o) == "table" and o.valid ~= false end

local globals = {}
GetGlobalBool = function(name, default)
    if globals[name] == nil then return default end

    return globals[name]
end

GetRenderTarget = function() return { GetName = function() return "rt" end } end
local materials = {}
CreateMaterial = function(name, _, params) materials[name] = params return {} end
render = setmetatable({}, { __index = function() return function() end end })
surface = setmetatable({}, { __index = function() return function() end end })
draw = { NoTexture = function() end }
game = { GetMap = function() return "gm_test" end }
Angle = function(p, y, r) return { p = p, y = y, r = r } end
Vector = function(x, y, z) return { x = x, y = y, z = z } end

local me = { valid = true, Alive = function() return true end, GetPos = function() return { x = 0, y = 0, z = 0 } end,
    EyeAngles = function() return { y = 0 } end }
LocalPlayer = function() return me end

local function other(name, x, y)
    return { valid = true, Alive = function() return true end, Nick = function() return name end, GetPos = function() return { x = x, y = y, z = 0 } end }
end

Stubs.players = { me, other("Bob", 100, 100), other("Eve", -200, 50) }
player.GetAll = function() return Stubs.players end

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

local blips = 0
Phone.Draw = setmetatable({}, { __index = function() return function() end end })
Phone.Draw.Circle = function(_, _, radius) if radius == 8 then blips = blips + 1 end end
Phone.Colors = setmetatable({}, { __index = function() return Color(0, 0, 0) end })

local toasts = {}
Phone.Toast = function(_, text) toasts[#toasts + 1] = text end

CreateConVar("ifruit_mapplayers", "1")
GetConVar = function(name) return Stubs.convars[name] end
RunConsoleCommand = function(name, value) Stubs.convars[name]:SetString(value) end

local app
Phone.RegisterApp = function(_, def) app = def end

dofile(root .. "/lua/duck_ifruit/client/apps/cl_maps.lua")

local function drawnBlips()
    blips = 0
    app.Draw(400, 800)

    return blips
end

check("the map texture ignores the depth stored in the alpha channel", materials.IFruitMapMat ~= nil and materials.IFruitMapMat["$vertexalpha"] == nil)
check("the map is available by default", Phone.MapAvailable() == true and app.Hidden() == false)
check("other players show by default, next to the own marker", drawnBlips() == 3)

local hints = app.Hints()
check("the hints offer the players toggle", hints[3][1] == "hint.mapPlayers" and hints[3][2] == "P")

app.Key(nil, KEY_P)
check("P hides the other players", Stubs.convars.ifruit_mapplayers.value == "0" and drawnBlips() == 1)

app.Key(nil, KEY_P)
check("P shows them again", Stubs.convars.ifruit_mapplayers.value == "1" and drawnBlips() == 3)

globals.IFruitMapPlayers = false
check("the server can hide players for everyone", drawnBlips() == 1 and Phone.MapPlayersAllowed() == false)
check("the toggle is not offered when the server hides players", #app.Hints() == 3 and app.Hints()[3][1] == "hint.exit")

app.Key(nil, KEY_P)
check("pressing P explains that the server decides", string.find(toasts[#toasts], "server", 1, true) ~= nil and Stubs.convars.ifruit_mapplayers.value == "1")

globals.IFruitMapPlayers = nil
globals.IFruitMapEnabled = false
check("the server can turn the whole app off", app.Hidden() == true and Phone.MapAvailable() == false)

app.Key("up")
check("zooming still works", app.Range < 1500)

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
