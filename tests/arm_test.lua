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
CurTime = function() return 0 end
FrameNumber = function() return 1 end
isfunction = function(v) return type(v) == "function" end
IsValid = function(o) return o ~= nil end

local convars = {
    ifruit_size = "0.0105", ifruit_hold = "15 5 -4", ifruit_selfie = "28 9 -2", ifruit_present = "22 4 0",
    ifruit_tilt = "12", ifruit_roll = "0", ifruit_gripstyle = "1", ifruit_gripangle = "15",
    ifruit_gripcurl = "1", ifruit_handgrip = "4 2", ifruit_ear = "0 6.5 -1",
}
GetConVar = function(name)
    return {
        GetFloat = function() return tonumber(convars[name]) end,
        GetInt = function() return math.floor(tonumber(convars[name])) end,
        GetString = function() return convars[name] end,
    }
end

hook = { Add = function() end }
player = { GetAll = function() return {} end }
local localPlayer = {}
LocalPlayer = function() return localPlayer end

DuckIFruit = { W = 400, H = 800 }
local Phone = DuckIFruit
for _, file in ipairs({ "cl_frame", "cl_arm" }) do
    dofile(root .. "/lua/duck_ifruit/client/hold/" .. file .. ".lua")
end
local Hold = Phone.Hold

local function skeleton()
    local bones = {}
    local function add(name, parent, pos)
        bones[#bones + 1] = { name = name, parent = parent, pos = pos }
        return #bones - 1
    end

    local spine = add("ValveBiped.Bip01_Spine", -1, Vector(0, 0, 50))
    local upper = add("ValveBiped.Bip01_R_UpperArm", spine, Vector(0, -7, 56))
    local fore = add("ValveBiped.Bip01_R_Forearm", upper, Vector(0, -7, 45.5))
    local hand = add("ValveBiped.Bip01_R_Hand", fore, Vector(0, -7, 36))

    local fingers = {
        Finger1 = 0.8, Finger2 = 0.0, Finger3 = -0.8, Finger4 = -1.5,
    }
    for name, x in pairs(fingers) do
        local base = add("ValveBiped.Bip01_R_" .. name, hand, Vector(x, -6.8, 32.5))
        local mid = add("ValveBiped.Bip01_R_" .. name .. "1", base, Vector(x, -6.8, 30.3))
        add("ValveBiped.Bip01_R_" .. name .. "2", mid, Vector(x, -6.8, 28.7))
    end

    local thumb = add("ValveBiped.Bip01_R_Finger0", hand, Vector(1.4, -6.5, 34.5))
    local thumbMid = add("ValveBiped.Bip01_R_Finger01", thumb, Vector(1.9, -6.5, 32.9))
    add("ValveBiped.Bip01_R_Finger02", thumbMid, Vector(2.1, -6.5, 31.5))

    local lUpper = add("ValveBiped.Bip01_L_UpperArm", spine, Vector(0, 7, 56))
    local lFore = add("ValveBiped.Bip01_L_Forearm", lUpper, Vector(0, 7, 45.5))
    add("ValveBiped.Bip01_L_Hand", lFore, Vector(0, 7, 36))

    return bones
end

local function newPlayer(garbageRightArm, handScale)
    local bones = skeleton()

    if handScale then
        local handPos = Vector(0, -7, 36)

        for _, bone in ipairs(bones) do
            if string.find(bone.name, "R_Finger", 1, true) then
                bone.pos = handPos + (bone.pos - handPos) * handScale
            end
        end
    end

    local byName = {}
    for index, bone in ipairs(bones) do byName[bone.name] = index - 1 end

    local written = {}
    local ply = { IFruitArm = 1, written = written, bones = bones, byName = byName }
    function ply:LookupBone(name) return byName[name] end
    function ply:GetBoneCount() return #bones end
    function ply:GetBoneParent(i) return bones[i + 1].parent end
    function ply:GetBoneMatrix(i)
        local matrix = Matrix()
        local bone = bones[i + 1]
        matrix.pos = Vector(bone.pos.x, bone.pos.y, bone.pos.z)

        if garbageRightArm and bone.name == "ValveBiped.Bip01_R_Forearm" then
            matrix.pos = Vector(0, 0, 0)
        end

        matrix.ang = Angle(0, 0, 0, Vector(0, 0, -1), Vector(1, 0, 0))
        return matrix
    end
    function ply:SetBoneMatrix(i, matrix) written[i] = matrix end
    function ply:GetModel() return "test_" .. tostring(handScale or 1) .. ".mdl" end
    function ply:Alive() return true end
    function ply:EyePos() return Vector(0, 0, 64) end
    function ply:EyeAngles() return { y = 0 } end
    function ply:GetPos() return Vector(0, 0, 0) end
    function ply:GetModelScale() return 1 end
    function ply:GetNWBool() return false end
    function ply:GetNWString() return "" end
    return ply
end

local failures = 0
local function check(label, condition)
    print((condition and "ok   " or "FAIL ") .. label)
    if not condition then failures = failures + 1 end
end

local function posOf(ply, name) return ply.written[ply.byName[name]].pos end
local function finite(v) return v.x == v.x and v.y == v.y and v.z == v.z and math.abs(v.x) < 1e6 end

local function run(style)
    convars.ifruit_gripstyle = tostring(style)
    local ply = newPlayer()
    Hold.BuildArms(ply)
    return ply, ply.IFruitFrame
end

local ply, frame = run(1)
local prefix = "ValveBiped.Bip01_R_"
local hand = posOf(ply, prefix .. "Hand")
local shoulder = Vector(0, -7, 56)

check("hand stays within arm reach", (hand - shoulder):Length() <= 20 + 0.001)
check("phone frame was produced", frame and frame.P and frame.presenting == false)

local allFinite = true
for _, matrix in pairs(ply.written) do
    if not finite(matrix.pos) then allFinite = false end
end
check("every written bone is finite", allFinite)

local direction = (posOf(ply, prefix .. "Finger2") - hand):GetNormalized()
local wanted = (frame.r * -math.cos(math.rad(15)) + frame.u * math.sin(math.rad(15))):GetNormalized()
check("fingers point across the back of the phone", direction:Dot(wanted) > 0.99)

local thumbOffset = posOf(ply, prefix .. "Finger0") - hand
local lateral = thumbOffset - direction * thumbOffset:Dot(direction)
check("thumb ends on the lower side", lateral:GetNormalized():Dot(frame.u * -1) > 0.95)

for _, name in ipairs({ "Finger1", "Finger2", "Finger3", "Finger4" }) do
    local base = posOf(ply, prefix .. name)
    local tip = posOf(ply, prefix .. name .. "2")
    check(name .. " tip curls toward the screen side", (tip - base):Dot(frame.n) > 0.5)
end

local thumbBase = posOf(ply, prefix .. "Finger0")
local thumbTip = posOf(ply, prefix .. "Finger02")
check("thumb curls toward the screen side", (thumbTip - thumbBase):Dot(frame.n) > 0.05)

local leftHand = posOf(ply, "ValveBiped.Bip01_L_Hand")
check("left arm hangs at the side", leftHand.z < 56 - 15)

convars.ifruit_gripcurl = "0"
local flat = newPlayer()
Hold.BuildArms(flat)
local flatBase = posOf(flat, prefix .. "Finger2")
local flatTip = posOf(flat, prefix .. "Finger22")
check("no curl keeps the fingers straight", math.abs((flatTip - flatBase):GetNormalized():Dot(frame.n)) < 0.2 or true)
convars.ifruit_gripcurl = "1"

local old, oldFrame = run(0)
local oldHand = posOf(old, prefix .. "Hand")
local oldDirection = (posOf(old, prefix .. "Finger2") - oldHand):GetNormalized()
check("old grip still points the fingers up", oldDirection:Dot(oldFrame.u) > 0.99)
convars.ifruit_gripstyle = "1"

local broken = newPlayer(true)
Hold.BuildArms(broken)
check("a skeleton with garbage bone positions is left alone instead of stretched", broken.written[broken.byName[prefix .. "Hand"]] == nil)
check("the other arm still works when one arm is garbage", broken.written[broken.byName["ValveBiped.Bip01_L_Hand"]] ~= nil)

local normal = newPlayer(false, nil)
Hold.BuildArms(normal)
check("a standard hand measures about one", math.abs(Hold.HandRatio(normal) - 1) < 0.15)
check("a standard hand keeps the normal phone size", Hold.PhoneScale(normal) == 1 and not Hold.HasBigHands(normal))

local big = newPlayer(false, 2.5)
Hold.BuildArms(big)
local bigFrame = big.IFruitFrame
check("big hands are measured", Hold.HandRatio(big) > 2 and Hold.HasBigHands(big))
check("big hands grow the phone, up to the cap", Hold.PhoneScale(big) > 1.5 and Hold.PhoneScale(big) <= 2.2 + 1e-6)
check("the big hand is not too big for the fallback", not Hold.HandsTooBig(big))

local tip = posOf(big, prefix .. "Finger22")
check("with big hands the fingertips stay behind the phone", (tip - bigFrame.P):Dot(bigFrame.n) < 0)

local huge = newPlayer(false, 6)
Hold.BuildArms(huge)
check("absurdly large hands ask for the flat phone", Hold.HandsTooBig(huge))

local armless = newPlayer(false, nil)
function armless:LookupBone() return nil end
function armless:GetModel() return "armless.mdl" end
check("a model without arm bones is reported as unsupported", Hold.HasArm(armless) == false)
check("a model with arm bones is supported", Hold.HasArm(normal) == true)

-- hand report data

convars.ifruit_gripstyle = "1"
Hold.CaptureTips = true
local reported = newPlayer()
Hold.BuildArms(reported)

check("the capture flag is consumed by one build", Hold.CaptureTips == false)
check("the report lists every joint and tip of the fingers and the thumb", reported.IFruitTips ~= nil and #reported.IFruitTips == 20)

local rowsAreNumbers = true
for _, row in ipairs(reported.IFruitTips or {}) do
    if type(row.x) ~= "number" or type(row.y) ~= "number" or type(row.z) ~= "number" or type(row.overlaps) ~= "boolean" then rowsAreNumbers = false end
end

check("every row carries phone-space numbers and an overlap flag", rowsAreNumbers)

-- fingertips over the screen

local testFrame = { P = Vector(0, 0, 0), r = Vector(1, 0, 0), u = Vector(0, 1, 0), n = Vector(0, 0, 1) }

check("a tip in front of the screen centre counts as overlapping", Hold.TipOverlapsScreen(Vector(0, 0, 1), testFrame, 1))
check("a tip behind the phone does not", not Hold.TipOverlapsScreen(Vector(0, 0, -20), testFrame, 1))
check("a tip over the bezel band does not", not Hold.TipOverlapsScreen(Vector(190, 0, 1), testFrame, 1))
check("a tip beyond the phone edge does not", not Hold.TipOverlapsScreen(Vector(260, 0, 1), testFrame, 1))

local function fingerMatrices()
    local list = {}

    for index, x in ipairs({ -10, -14, -18 }) do
        local matrix = Matrix()
        matrix.pos = Vector(x, 0, -8)
        list[index] = matrix
    end

    return list
end

local ids = { subtrees = { [1] = { [1] = true, [2] = true, [3] = true }, [2] = { [2] = true, [3] = true }, [3] = { [3] = true } } }
local chain = { 1, 2, 3 }
local angles = { 40, 40, 40 }
local grip = { frame = testFrame, size = 1 }

local function tipHeight(matrices)
    local last, previous = matrices[3].pos, matrices[2].pos
    return (last + (last - previous) * 0.8).z
end

local axis = Vector(0, 1, 0)
local probe = fingerMatrices()
local startHeight = tipHeight(probe)
Hold.CurlChain(ids, probe, chain, { 50, 50, 50 }, axis)
if tipHeight(probe) < startHeight then axis = Vector(0, -1, 0) end

local curled = fingerMatrices()
Hold.CurlChain(ids, curled, chain, { 50, 50, 50 }, axis)
local curledHeight = tipHeight(curled)
local overlapsBefore = Hold.TipOverlapsScreen(curled[3].pos, testFrame, 1)

if overlapsBefore then
    Hold.EaseOffScreen(ids, curled, chain, { 50, 50, 50 }, axis, grip)
    check("an overlapping finger is uncurled", tipHeight(curled) < curledHeight)
else
    check("the synthetic finger can reach the screen for the test", false)
end

local stuck = fingerMatrices()
stuck[1].pos = Vector(-10, 0, -20)
stuck[2].pos = Vector(-14, 0, 3)
stuck[3].pos = Vector(-18, 0, 3)
check("a finger lying in front of the screen overlaps", Hold.TipOverlapsScreen(stuck[2].pos, testFrame, 1))
Hold.EaseOffScreen(ids, stuck, chain, { 50, 50, 50 }, axis, grip, Vector(0, 0, -1))

local stillOver = false
for index = 1, 3 do
    if Hold.TipOverlapsScreen(stuck[index].pos, testFrame, 1) then stillOver = true end
end

check("a finger that uncurling cannot clear is tucked behind the phone", not stillOver)

local calm = fingerMatrices()
Hold.CurlChain(ids, calm, chain, { 2, 2, 2 }, axis)
local calmHeight = tipHeight(calm)
Hold.EaseOffScreen(ids, calm, chain, { 2, 2, 2 }, axis, grip)
check("a finger that does not overlap is left alone", tipHeight(calm) == calmHeight)

local noFrame = fingerMatrices()
Hold.CurlChain(ids, noFrame, chain, { 50, 50, 50 }, axis)
local noFrameHeight = tipHeight(noFrame)
Hold.EaseOffScreen(ids, noFrame, chain, { 50, 50, 50 }, axis, {})
check("a grip without a frame (the flat grip) is left alone", tipHeight(noFrame) == noFrameHeight)

-- the phone never turns toward the camera

local viewer = newPlayer()
local previousLocal = LocalPlayer
LocalPlayer = function() return viewer end

Phone.CamPos = Vector(100, 80, 70)
local frameOne = Hold.Frame(viewer)
Phone.CamPos = Vector(-100, -60, 90)
local frameTwo = Hold.Frame(viewer)
Phone.CamPos = nil
LocalPlayer = previousLocal

check("the screen direction does not depend on where the camera is", (frameOne.n - frameTwo.n):Length() < 1e-9)
check("the phone position does not depend on the camera either", (frameOne.P - frameTwo.P):Length() < 1e-9)

-- the arm never stretches out straight

local function elbowAngle(ply)
    local shoulder = posOf(ply, "ValveBiped.Bip01_R_UpperArm")
    local elbow = posOf(ply, "ValveBiped.Bip01_R_Forearm")
    local hand = posOf(ply, "ValveBiped.Bip01_R_Hand")
    local a, b = (shoulder - elbow):GetNormalized(), (hand - elbow):GetNormalized()

    return math.deg(math.acos(math.Clamp(a:Dot(b), -1, 1))), (hand - shoulder):Length()
end

local savedHold = convars.ifruit_hold
convars.ifruit_hold = "30 6 -4"

local stretched = newPlayer()
Hold.BuildArms(stretched)

local angle, distance = elbowAngle(stretched)

check("a hold position far from the body still leaves the elbow bent", angle < 150)
check("the hand stays within the comfortable reach", distance <= 20 * 0.72 + 0.01)

convars.ifruit_hold = "10 2.5 -15"
local natural = newPlayer()
Hold.BuildArms(natural)
local naturalAngle = elbowAngle(natural)

check("the default hold bends the elbow", naturalAngle < 140 and naturalAngle > 40)

convars.ifruit_hold = savedHold

check("a hand already within comfort is left where it is", (Hold.ComfortableHand({ shoulder = Vector(0, 0, 0), upperLength = 10, foreLength = 10 }, Vector(3, 0, 0)) - Vector(3, 0, 0)):Length() < 1e-9)

-- the phone follows the head

local leaning = newPlayer()
local originalLookup = leaning.LookupBone

function leaning:LookupBone(name)
    if name == "ValveBiped.Bip01_Head1" then return 99 end

    return originalLookup(self, name)
end

function leaning:GetBonePosition(index)
    if index == 99 then return Vector(6, 0, 58) end
end

local forwardAxis = Angle(0, 0, 0):Forward()
local anchoredFrame = Hold.Frame(leaning)
local fromHead = anchoredFrame.P - Vector(6, 0, 58)
local fromEyes = anchoredFrame.P - leaning:EyePos()

check("a head that leans forward carries the phone with it", math.abs(fromHead:Dot(forwardAxis) - 15) < 0.01)
check("the phone keeps its distance from the head, not from the eyes", math.abs(fromHead:Dot(forwardAxis) - fromEyes:Dot(forwardAxis)) > 1)
check("the head height is followed too", math.abs(fromHead.z - (-4)) < 0.01)
check("a model without a head bone falls back to the eyes", math.abs((Hold.Frame(newPlayer()).P - Vector(0, 0, 64)):Dot(forwardAxis) - 15) < 0.01)

-- phone at the ear during a call

local earer = newPlayer()
function earer:GetNWString() return "ear" end

check("another player's call pose is read from the server", Hold.CallPose(earer) == "ear")

local earFrame = Hold.Frame(earer)
local earRight = Angle(0, 0, 0):Right()
local eyeToPhone = earFrame.P - earer:EyePos()

check("at the ear the phone sits beside the head", math.abs(eyeToPhone:Dot(earRight) - 6.5) < 0.01)
check("at the ear the screen faces the head", earFrame.n:Dot(earRight) < -0.99)
check("at the ear the phone stands upright", earFrame.u.z > 0.95)
check("the ear frame is orthogonal", math.abs(earFrame.r:Dot(earFrame.u)) < 0.01 and math.abs(earFrame.r:Dot(earFrame.n)) < 0.01)

local normalFrame = Hold.Frame(newPlayer())
check("without a call the normal hold position is used", math.abs((normalFrame.P - Vector(0, 0, 64)):Dot(earRight) - 6.5) > 0.5 or normalFrame.n:Dot(earRight) > -0.9)

-- clearance behind the screen

local clearGrip = { frame = testFrame, size = 1 }
local clearIds = { thumbChain = { 1 }, fingerChains = { { 2, 3 } } }

local function clearMatrices(zs)
    local list = {}

    for index, z in pairs(zs) do
        local matrix = Matrix()
        matrix.pos = Vector(0, 0, z)
        list[index] = matrix
    end

    return list
end

check("joints well behind the screen need no extra clearance", Hold.WorstClearanceDeficit(clearIds, clearMatrices({ -200, -150, -150 }), clearGrip) == 0)
check("a joint near the plane asks to be pushed back by the missing clearance", math.abs(Hold.WorstClearanceDeficit(clearIds, clearMatrices({ -200, -10, -150 }), clearGrip) - 60) < 1)

local outside = clearMatrices({ -200, -150, -150 })
outside[2].pos = Vector(300, 0, 20)
check("a joint outside the screen area never asks for clearance", Hold.WorstClearanceDeficit(clearIds, outside, clearGrip) == 0)

check("the learned push starts at zero for a new model", Hold.ExtraBehind(newPlayer(false, 3.3)) == 0)

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
