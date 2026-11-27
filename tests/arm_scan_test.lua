local root = arg[1]

local V = {}
V.__index = V
V.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = function(a, b)
    if type(a) == "number" then a, b = b, a end
    return Vector(a.x * b, a.y * b, a.z * b)
end
V.__div = function(a, s) return Vector(a.x / s, a.y / s, a.z / s) end
V.__unm = function(a) return Vector(-a.x, -a.y, -a.z) end
function V:Length() return math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2) end
function V:Dot(o) return self.x * o.x + self.y * o.y + self.z * o.z end
function V:Cross(o) return Vector(self.y * o.z - self.z * o.y, self.z * o.x - self.x * o.z, self.x * o.y - self.y * o.x) end
function V:GetNormalized() local l = self:Length(); return Vector(self.x / l, self.y / l, self.z / l) end
function V:AngleEx(up)
    local f = self:GetNormalized()
    local u = (up - f * up:Dot(f)):GetNormalized()
    return Angle(0, 0, 0, f, u)
end
Vector = function(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end

Angle = function(p, y, r, f, u)
    if not f then
        local rad = math.rad(y)
        f, u = Vector(math.cos(rad), math.sin(rad), 0), Vector(0, 0, 1)
    end
    return {
        Forward = function() return f end,
        Up = function() return u end,
        Right = function() return f:Cross(u) end,
    }
end

local M = {}
M.__index = M
Matrix = function() return setmetatable({ pos = Vector(0, 0, 0), ang = Angle(0, 0, 0) }, M) end
function M:GetTranslation() return self.pos end
function M:SetTranslation(v) self.pos = v end
function M:GetAngles() return self.ang end
function M:SetAngles(a) self.ang = a end

math.Clamp = function(v, lo, hi) return math.max(lo, math.min(hi, v)) end
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
LerpVector = function(t, a, b) return a + (b - a) * t end
FrameTime = function() return 0.016 end
local clock = 0
CurTime = function() return clock end
FrameNumber = function() return 1 end
isfunction = function(v) return type(v) == "function" end
IsValid = function(o) return o ~= nil end

local convars = {
    ifruit_size = "0.0105", ifruit_hold = "15 5 -4", ifruit_selfie = "28 9 -2", ifruit_present = "22 4 0",
    ifruit_tilt = "12", ifruit_roll = "0", ifruit_gripstyle = "1", ifruit_gripangle = "15",
    ifruit_gripcurl = "1", ifruit_handgrip = "4 2",
}
GetConVar = function(name)
    return {
        GetFloat = function() return tonumber(convars[name]) end,
        GetInt = function() return math.floor(tonumber(convars[name])) end,
        GetString = function() return convars[name] end,
    }
end

local thinkFns = {}
hook = { Add = function(name, id, fn) if name == "Think" then thinkFns[id] = fn end end }
local playersList = {}
player = { GetAll = function() return playersList end }
local localPlayer = {}
LocalPlayer = function() return localPlayer end


math.Approach = function(current, goal, step)
    if current < goal then return math.min(goal, current + step) end

    return math.max(goal, current - step)
end

DuckIFruit = { W = 400, H = 800 }
local Phone = DuckIFruit
dofile(root .. "/lua/duck_ifruit/client/hold/cl_frame.lua")
dofile(root .. "/lua/duck_ifruit/client/hold/cl_arm.lua")

local failures = 0
local function check(label, condition)
    print((condition and "ok   " or "FAIL ") .. label)
    if not condition then failures = failures + 1 end
end

local function fakePlayer()
    local ply = { open = false, added = 0, removed = 0 }

    function ply:Alive() return true end
    function ply:GetNWBool() return self.open end
    function ply:GetNWString() return self.pose or "" end
    function ply:InVehicle() return self.inVehicle == true end
    function ply:GetModel() return "m.mdl" end
    function ply:GetActiveWeapon() return nil end
    function ply:AddCallback() self.added = self.added + 1 return self.added end
    function ply:RemoveCallback() self.removed = self.removed + 1 end

    return ply
end

local me = fakePlayer()
LocalPlayer = function() return me end
Phone.IsOpen = false

local crowd = {}
for i = 1, 40 do crowd[i] = fakePlayer() end
playersList = crowd
playersList[#playersList + 1] = me

local think = thinkFns["DuckIFruit.UpdateArms"]

local function frames(count)
    for _ = 1, count do
        clock = clock + 0.016
        think()
    end
end

frames(120)

local anyCallback = false
for _, ply in ipairs(crowd) do if ply.added > 0 then anyCallback = true end end

check("players without a phone get no bone callback", not anyCallback)

local earer = fakePlayer()
crowd[#crowd + 1] = earer
earer.pose = "ear"
frames(10)

check("a remote player holding the phone at the ear raises an arm", earer.added == 1)

earer.pose = ""
earer.inVehicle = false
frames(120)

check("when the call ends the arm is lowered again", earer.removed >= 1)

earer.pose = "ear"
earer.inVehicle = true
frames(10)

check("nobody raises an arm for a call from inside a vehicle", earer.added == 1)

earer.pose = ""

crowd[3].open = true
frames(10)

check("a remote player who raises a phone is picked up within a few frames", crowd[3].added == 1)
check("only that player got a callback", crowd[4].added == 0 and crowd[2].added == 0)

frames(60)

check("the raised arm progresses", crowd[3].IFruitArm ~= nil and crowd[3].IFruitArm > 0.9)

crowd[3].open = false
frames(60)

check("when the phone goes away the callback is removed", crowd[3].removed >= 1)
check("the arm returns to zero", (crowd[3].IFruitArm or 0) == 0)

local addedBefore = crowd[3].added
frames(30)

check("a retired player costs nothing and stays retired", crowd[3].added == addedBefore)

crowd[3].open = true
frames(10)

check("the same player can raise the phone again", crowd[3].added == addedBefore + 1)

Phone.IsOpen = true
frames(1)

check("the local player is picked up on the very next frame", me.added == 1)

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
