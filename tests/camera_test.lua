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
function V:Length() return math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2) end
function V:LengthSqr() return self.x ^ 2 + self.y ^ 2 + self.z ^ 2 end
function V:Dot(o) return self.x * o.x + self.y * o.y + self.z * o.z end
function V:DistToSqr(o) return (self - o):LengthSqr() end
function V:Cross(o) return Vector(self.y * o.z - self.z * o.y, self.z * o.x - self.x * o.z, self.x * o.y - self.y * o.x) end
function V:GetNormalized() local l = self:Length(); return Vector(self.x / l, self.y / l, self.z / l) end
Vector = function(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end

Angle = function(p, y, r)
    local rad = math.rad(y)
    return {
        Forward = function() return Vector(math.cos(rad), math.sin(rad), 0) end,
        Right = function() return Vector(math.sin(rad), -math.cos(rad), 0) end,
        Up = function() return Vector(0, 0, 1) end,
    }
end

math.Clamp = function(v, lo, hi) return math.max(lo, math.min(hi, v)) end
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
LerpVector = function(t, a, b) return a + (b - a) * t end
FrameTime = function() return 0.016 end
CurTime = function() return 0 end

local convars = { ifruit_size = "0.0105", ifruit_camyaw = "30", ifruit_campitch = "12", ifruit_camdist = "22", ifruit_tilt = "12" }
local mouseDown = false
input = { IsMouseDown = function() return mouseDown end }
MOUSE_RIGHT = 108
GetConVar = function(name)
    return { GetFloat = function() return tonumber(convars[name]) end, GetString = function() return convars[name] end }
end

local traceFraction = 1
util = { TraceLine = function() return { Hit = traceFraction < 1, Fraction = traceFraction } end }
MASK_SOLID_BRUSHONLY = 0

DuckIFruit = { W = 400, H = 800 }
local Phone = DuckIFruit
for _, file in ipairs({ "cl_frame", "cl_occlusion", "cl_camera" }) do
    dofile(root .. "/lua/duck_ifruit/client/hold/" .. file .. ".lua")
end
local Hold = Phone.Hold

local bones = {}
local scale = 1

local function newPlayer()
    local ply = {}
    function ply:EyePos() return Vector(0, 0, 64) end
    function ply:EyeAngles() return { y = 0 } end
    function ply:GetPos() return self.origin or Vector(0, 0, 0) end
    function ply:GetModelScale() return scale end
    function ply:SetupBones() end
    function ply:LookupBone(name) return bones[name] and name or nil end
    function ply:GetBonePosition(name) return bones[name] end
    return ply
end

local failures = 0
local function check(label, condition)
    print((condition and "ok   " or "FAIL ") .. label)
    if not condition then failures = failures + 1 end
end

local function phoneFrame()
    local eye = Vector(0, 0, 64)
    local center = Vector(15, -5, 60)
    local normal = (eye - center):GetNormalized()
    local up = Vector(0, 0, 1)
    local screenUp = (up - normal * up:Dot(normal)):GetNormalized()

    return { P = center, n = normal, u = screenUp, r = screenUp:Cross(normal):GetNormalized() }
end

local function blockedCount(ply, frame, position)
    return Hold.CountBlocked(position, Hold.PhonePoints(ply, frame), Hold.BodySpheres(ply))
end

local frame = phoneFrame()

bones["ValveBiped.Bip01_Head1"] = Vector(0, 0, 64)
local ply = newPlayer()
local first = Hold.ChooseCamera(ply, frame)
check("clear view with the preferred camera", blockedCount(ply, frame, first) == 0)
local choice = ply.IFruitCamChoice
check("preferred camera uses the configured side and height", choice.yaw == 30 and choice.pitch == 10)
check("camera sits at the configured distance", math.abs((first - frame.P):Length() - 22) < 0.01)

local again = Hold.ChooseCamera(ply, frame)
check("same choice is kept while still clear", again.x == first.x and again.y == first.y and again.z == first.z)

local middle = frame.P + (first - frame.P) / 2
bones["ValveBiped.Bip01_Head1"] = middle
bones["ValveBiped.Bip01_Spine4"] = Vector(500, 500, 0)
local blockedBefore = blockedCount(ply, frame, first)
check("a body part in the way blocks the old camera", blockedBefore > 0)

local moved = Hold.ChooseCamera(ply, frame)
check("camera moves to a clear spot", blockedCount(ply, frame, moved) == 0)
check("new spot differs from the blocked one", (moved - first):Length() > 1)

scale = 2
bones["ValveBiped.Bip01_Head1"] = Vector(0, 0, 64)
bones["ValveBiped.Bip01_Spine4"] = nil
local big = newPlayer()
local bigCamera = Hold.ChooseCamera(big, frame)
check("camera distance scales with the model", math.abs((bigCamera - frame.P):Length() - 44) < 0.01)
scale = 1

bones["ValveBiped.Bip01_Head1"] = frame.P
bones["ValveBiped.Bip01_Neck1"] = frame.P
local boxed = newPlayer()
local fallback = Hold.ChooseCamera(boxed, frame)
check("fully blocked scene still returns a position", fallback ~= nil)

bones = {}
traceFraction = 0.2
local wall = newPlayer()
local wallCamera = Hold.ChooseCamera(wall, frame)
check("wall too close falls back instead of failing", wallCamera ~= nil)
traceFraction = 1

local fresh = newPlayer()
bones = {}
local noBones = Hold.ChooseCamera(fresh, phoneFrame())
check("model without bones uses fallback spheres", noBones ~= nil)

local function near(a, b) return math.abs(a - b) < 0.001 end
local function nearVector(a, b) return (a - b):Length() < 0.001 end

local forward, right, up = Vector(1, 0, 0), Vector(0, -1, 0), Vector(0, 0, 1)

local behind = Hold.OrbitDirection(forward, right, up, 0, 0)
check("orbit yaw 0 is straight behind", nearVector(behind, Vector(-1, 0, 0)))
local toRight = Hold.OrbitDirection(forward, right, up, 90, 0)
check("orbit yaw 90 is to the player's right", nearVector(toRight, right))
local above = Hold.OrbitDirection(forward, right, up, 0, 90)
check("orbit pitch 90 is straight up", nearVector(above, up))

for _, pair in ipairs({ { 0, 0 }, { 30, 12 }, { -75, 40 }, { 170, 10 }, { -120, 70 } }) do
    local direction = Hold.OrbitDirection(forward, right, up, pair[1], pair[2])
    local yaw, pitch = Hold.OrbitAngles(forward, right, up, direction)
    check("orbit roundtrip " .. pair[1] .. "/" .. pair[2], near(yaw, pair[1]) and near(pitch, pair[2]))
end

local axis = Vector(0, 0, 1)
check("roll aligns an offset to the wanted side", near(Hold.RollToAlign(Vector(1, 0, 0), Vector(0, 1, 0), axis), 90))
check("roll is signed", near(Hold.RollToAlign(Vector(1, 0, 0), Vector(0, -1, 0), axis), -90))
check("roll of a half turn", near(math.abs(Hold.RollToAlign(Vector(1, 0, 0), Vector(-1, 0, 0), axis)), 180))
check("no roll when already aligned", near(Hold.RollToAlign(Vector(1, 0, 0), Vector(2, 0, 0), axis), 0))
check("degenerate input gives zero", Hold.RollToAlign(Vector(0, 0, 1), Vector(1, 0, 0), axis) == 0)

local rolled = Hold.Rodrigues(Vector(1, 0, 0), axis, Hold.RollToAlign(Vector(1, 0, 0), Vector(0, 1, 0), axis))
check("applying the roll lands on the wanted side", nearVector(rolled, Vector(0, 1, 0)))

local walker = newPlayer()
walker.origin = Vector(0, 0, 0)
local walkFrame = phoneFrame()
walkFrame.origin = Vector(0, 0, 0)
Hold.ResetCamera()
local standing, standingPivot = Hold.OrbitCamera(walker, walkFrame)
local relative = standing - standingPivot

walker.origin = Vector(400, 0, 0)
walkFrame = phoneFrame()
walkFrame.P = walkFrame.P + Vector(400, 0, 0)
walkFrame.origin = Vector(400, 0, 0)
local moved2, movedPivot = Hold.OrbitCamera(walker, walkFrame)
check("pivot follows a 400 unit walk with no lag", (movedPivot - standingPivot - Vector(400, 0, 0)):Length() < 0.001)
check("camera keeps its offset while walking", ((moved2 - movedPivot) - relative):Length() < 0.001)
Hold.ResetCamera()

local yawTest = 0
local pitchTest = 0
Hold.Orbit.yaw, Hold.Orbit.pitch = 170, 20
Hold.Orbit.targetYaw, Hold.Orbit.targetPitch = 170, 20
Hold.AddOrbit(30, 100)
check("orbit wraps the target yaw", near(Hold.Orbit.targetYaw, -160))
check("orbit clamps the target pitch", near(Hold.Orbit.targetPitch, 80))
check("the shown angle does not jump to the target", near(Hold.Orbit.yaw, 170) and near(Hold.Orbit.pitch, 20))
check("orbit remembers the user moved", Hold.Orbit.userMoved == true)
local glider = newPlayer()
local glideFrame = phoneFrame()
Hold.ResetCamera()
Hold.OrbitCamera(glider, glideFrame)
local startYaw = Hold.Orbit.yaw
Hold.Orbit.targetYaw = startYaw + 60
Hold.OrbitCamera(glider, glideFrame)
local firstStep = Hold.Orbit.yaw - startYaw
check("the camera turns slowly, only a small step per frame", firstStep > 0 and firstStep < 6)
for _ = 1, 400 do Hold.OrbitCamera(glider, glideFrame) end
check("the camera settles on the target angle", near(Hold.Orbit.yaw, startYaw + 60))

Hold.ResetCamera()
Phone.IsOpen = true
local normalCamera, normalPivot = Hold.OrbitCamera(glider, glideFrame)
local normalDistance = (normalCamera - normalPivot):Length()
mouseDown = true
local zoomAfter1 = (function() Hold.OrbitCamera(glider, glideFrame) return Hold.Zoom end)()
check("zoom eases in instead of snapping", zoomAfter1 > 0 and zoomAfter1 < 0.2)
local zoomedCamera, zoomedPivot
for _ = 1, 400 do zoomedCamera, zoomedPivot = Hold.OrbitCamera(glider, glideFrame) end
check("holding the right button reaches full zoom", near(Hold.Zoom, 1) or Hold.Zoom > 0.99)
check("zoom brings the camera closer", (zoomedCamera - zoomedPivot):Length() < normalDistance * 0.7)
mouseDown = false
for _ = 1, 400 do Hold.OrbitCamera(glider, glideFrame) end
check("releasing the button eases back out", Hold.Zoom < 0.01)
Phone.IsOpen = false

Hold.ResetCamera()
check("reset clears the orbit", Hold.Orbit.yaw == nil and Hold.CameraOffset == nil and Hold.PivotOffset == nil)

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
