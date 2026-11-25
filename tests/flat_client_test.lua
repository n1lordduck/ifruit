local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true

local failures = 0
local function check(label, condition)
    print((condition and "ok   " or "FAIL ") .. label)
    if not condition then failures = failures + 1 end
end

CreateConVar("ifruit_flat", "0")
CreateConVar("ifruit_ignoreforce", "0")
GetConVar = function(name) return Stubs.convars[name] end

local forced = false
GetGlobalBool = function() return forced end
ScrW = function() return 1920 end
ScrH = function() return 1080 end
IsValid = function(o) return o ~= nil end
Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a or 255 } end
LocalPlayer = function() return { name = "me" } end

local clock = 0
FrameTime = function() return 0.05 end
math.Approach = function(current, goal, step)
    if current < goal then return math.min(goal, current + step) end

    return math.max(goal, current - step)
end
Lerp = function(t, a, b) return a + (b - a) * t end
Vector = function(x, y, z) return { x = x, y = y, z = z } end
Angle = function(p, y, r) return { p = p, y = y, r = r } end

local rotations, polygons = {}, {}
Matrix = function()
    local matrix = {}
    function matrix:Translate() end
    function matrix:Scale() end
    function matrix:Rotate(angle) rotations[#rotations + 1] = angle.y end
    return matrix
end
cam = { PushModelMatrix = function() end, PopModelMatrix = function() end }
surface = {
    SetMaterial = function() end,
    SetDrawColor = function() end,
    SetAlphaMultiplier = function() end,
    DrawPoly = function(points) polygons[#polygons + 1] = points end,
    DrawTexturedRectUV = function() end,
}
draw = { NoTexture = function() end }

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

Phone.W, Phone.H = 400, 800
Phone.Anim = 0
local drawCalls = {}
Phone.Draw = setmetatable({}, { __index = function(_, name)
    return function(...) drawCalls[#drawCalls + 1] = { name = name, args = { ... } } end
end })
Phone.UIMat = {}
Phone.IsOpen = false
Phone.Shooting = false
Phone.Hold = { HasArm = function() return true end, HandsTooBig = function() return false end }

Stubs.load(root, "client/cl_flat.lua")

local function setPrefs(flat, ignore)
    Stubs.convars.ifruit_flat.value = flat and "1" or "0"
    Stubs.convars.ifruit_ignoreforce.value = ignore and "1" or "0"
end

setPrefs(false, false)
check("the 3D phone is the default", Phone.ResolveFlatMode() == false)

setPrefs(true, false)
check("a player can choose the 2D phone", Phone.ResolveFlatMode() == true)

setPrefs(false, false)
forced = true
check("the server can force the 2D phone", Phone.ResolveFlatMode() == true)

setPrefs(false, true)
check("force this no matter what lets the player keep 3D against the server", Phone.ResolveFlatMode() == false)

setPrefs(true, true)
check("and keep 2D too", Phone.ResolveFlatMode() == true)

forced = false
setPrefs(false, false)
Phone.Hold.HasArm = function() return false end
check("a playermodel without arm bones gets the 2D phone by itself", Phone.ResolveFlatMode() == true)

setPrefs(false, true)
check("unless the player forces 3D", Phone.ResolveFlatMode() == false)

Phone.Hold.HasArm = function() return true end
Phone.Hold.HandsTooBig = function() return true end
setPrefs(false, false)
check("absurdly large hands get the 2D phone by themselves", Phone.ResolveFlatMode() == true)
Phone.Hold.HandsTooBig = function() return false end

check("the hints keep their usual place when the 3D phone is used", Phone.HudRightEdge() == 1880)

local paint = Stubs.hooks["HUDPaint"]["DuckIFruit.FlatPhone"]

Phone.FlatActive = true
Phone.IsOpen = false
paint()
check("nothing is drawn while the phone is closed", #polygons == 0 and Phone.FlatProgress() == 0)

Phone.IsOpen = true
rotations, polygons = {}, {}
paint()
local firstAngle = rotations[#rotations]
check("the phone starts folded like a closed fan", firstAngle > 30)
local onlyTriangles, clockwise = #polygons > 20, true
for _, points in ipairs(polygons) do
    if #points ~= 3 then onlyTriangles = false end

    local a, b, c = points[1], points[2], points[3]

    if (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) <= 0 then clockwise = false end
end
local nonNegative = true
for _, points in ipairs(polygons) do
    for _, point in ipairs(points) do
        if point.x < 0 or point.y < 0 then nonNegative = false end
    end
end
for _, call in ipairs(drawCalls) do
    if call.name == "Round" and (call.args[1] < 0 or call.args[2] < 0) then nonNegative = false end
end
check("nothing is drawn at a negative local coordinate, which the engine clips away", nonNegative)
check("the screen corners are built from triangles only", onlyTriangles)
check("every triangle winds clockwise so the engine draws it", clockwise)

for _ = 1, 40 do paint() end
check("the phone reaches full opening", Phone.FlatProgress() == 1)
check("and rests with a small tilt", math.abs(rotations[#rotations] - (-7)) < 0.001)

local overshot = false
for _, angle in ipairs(rotations) do if angle < -7 - 0.5 then overshot = true end end
check("the fan swings a little past the final angle before settling", overshot)

check("the hints move left of the flat phone", Phone.HudRightEdge() < 1880 - 300)
check("the flat phone is reported", Phone.IsFlat() == true)

Phone.IsOpen = false
rotations = {}
for _ = 1, 40 do paint() end
check("closing folds the phone back and removes it", Phone.FlatProgress() == 0 and #rotations > 0)
check("the hints return to their place after closing", Phone.HudRightEdge() == 1880)

check("a diagnostic command exists", Stubs.commands["ifruit_flatinfo"] ~= nil)
Stubs.commands["ifruit_flatinfo"]()

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
