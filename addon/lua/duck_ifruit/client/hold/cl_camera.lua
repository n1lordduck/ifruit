local Phone = DuckIFruit
local Hold = Phone.Hold

local YAWS = { 0, 15, 30, 45, 60, 75, 90, -15, -30, -45, -60 }
local PITCHES = { 0, 10, 20, 30, 45 }

local MIN_DISTANCE = 9
local WALL_MARGIN = 3
local PITCH_WEIGHT = 0.6
local SIDE_PROBE_DEGREES = 10

local PIVOT_SMOOTHING = 9
local CAMERA_SMOOTHING = 9
local ORBIT_SMOOTHING = 4
local ZOOM_SMOOTHING = 3
local ZOOM_DISTANCE_CUT = 0.45
local MIN_PITCH, MAX_PITCH = -10, 80
local REASSESS_INTERVAL = 0.5
local BLOCKED_LIMIT = 3

local WORLD_UP = Vector(0, 0, 1)

Hold.Orbit = Hold.Orbit or {}

local Orbit = Hold.Orbit

local function preferences()
    local yaw = GetConVar("ifruit_camyaw"):GetFloat()
    local pitch = GetConVar("ifruit_campitch"):GetFloat()
    local distance = GetConVar("ifruit_camdist"):GetFloat()

    return yaw, pitch, distance
end

local function sortedCandidates(preferredYaw, preferredPitch)
    local list = {}

    for _, yaw in ipairs(YAWS) do
        for _, pitch in ipairs(PITCHES) do
            list[#list + 1] = {
                yaw = yaw,
                pitch = pitch,
                cost = math.abs(yaw - preferredYaw) + PITCH_WEIGHT * math.abs(pitch - preferredPitch),
            }
        end
    end

    table.sort(list, function(a, b) return a.cost < b.cost end)

    return list
end

local function sideSignFor(ply, baseDirection)
    local _, right = Hold.YawFrame(ply)
    local probe = Hold.Rodrigues(baseDirection, WORLD_UP, SIDE_PROBE_DEGREES)

    return probe:Dot(right) > baseDirection:Dot(right) and 1 or -1
end

local function usableDistance(from, direction, distance)
    local trace = util.TraceLine({
        start = from,
        endpos = from + direction * distance,
        mask = MASK_SOLID_BRUSHONLY,
    })

    if trace.Hit then
        return distance * trace.Fraction - WALL_MARGIN
    end

    return distance
end

local function candidatePosition(phonePos, baseDirection, sideSign, candidate, distance)
    local rotated = Hold.Rodrigues(baseDirection, WORLD_UP, candidate.yaw * sideSign)
    local radians = math.rad(candidate.pitch)
    local direction = (rotated * math.cos(radians) + WORLD_UP * math.sin(radians)):GetNormalized()
    local usable = usableDistance(phonePos, direction, distance)

    if usable < MIN_DISTANCE then return nil end

    return phonePos + direction * usable
end

local function keepsCurrentChoice(ply, context)
    local choice = ply.IFruitCamChoice

    if not choice then return nil end

    local position = candidatePosition(context.phonePos, context.baseDirection, context.sideSign, choice, context.distance)

    if position and Hold.CountBlocked(position, context.points, context.spheres) == 0 then
        return position
    end
end

---@param ply Player
---@param frame table phone frame
---@return Vector
function Hold.ChooseCamera(ply, frame)
    local preferredYaw, preferredPitch, baseDistance = preferences()
    local baseDirection = frame.view or (ply:EyePos() - frame.P):GetNormalized()

    local context = {
        phonePos = frame.P,
        baseDirection = baseDirection,
        sideSign = sideSignFor(ply, baseDirection),
        distance = baseDistance * Hold.ModelScale(ply),
        spheres = Hold.BodySpheres(ply),
        points = Hold.PhonePoints(ply, frame),
    }

    local kept = keepsCurrentChoice(ply, context)

    if kept then return kept end

    local bestPosition, bestChoice, bestBlocked = nil, nil, math.huge

    for _, candidate in ipairs(sortedCandidates(preferredYaw, preferredPitch)) do
        local position = candidatePosition(context.phonePos, context.baseDirection, context.sideSign, candidate, context.distance)

        if position then
            local blocked = Hold.CountBlocked(position, context.points, context.spheres)

            if blocked < bestBlocked then
                bestPosition, bestChoice, bestBlocked = position, candidate, blocked
            end

            if blocked == 0 then break end
        end
    end

    ply.IFruitCamChoice = bestChoice

    return bestPosition or (frame.P + baseDirection * context.distance)
end

local function wrapDegrees(value)
    return (value + 180) % 360 - 180
end

---@param deltaYaw number
---@param deltaPitch number
function Hold.AddOrbit(deltaYaw, deltaPitch)
    if not Orbit.yaw then return end

    Orbit.targetYaw = wrapDegrees(Orbit.targetYaw + deltaYaw)
    Orbit.targetPitch = math.Clamp(Orbit.targetPitch + deltaPitch, MIN_PITCH, MAX_PITCH)
    Orbit.userMoved = true
end

local function advanceOrbit()
    local blend = 1 - math.exp(-FrameTime() * ORBIT_SMOOTHING)

    Orbit.yaw = wrapDegrees(Orbit.yaw + wrapDegrees(Orbit.targetYaw - Orbit.yaw) * blend)
    Orbit.pitch = Orbit.pitch + (Orbit.targetPitch - Orbit.pitch) * blend
end

local function zoomWanted()
    return Phone.IsOpen and not Phone.Input and input.IsMouseDown(MOUSE_RIGHT)
end

local function advanceZoom()
    local goal = zoomWanted() and 1 or 0
    local blend = 1 - math.exp(-FrameTime() * ZOOM_SMOOTHING)

    Hold.Zoom = (Hold.Zoom or 0) + (goal - (Hold.Zoom or 0)) * blend

    return Hold.Zoom
end

local function seedOrbit(ply, frame)
    local position = Hold.ChooseCamera(ply, frame)
    local forward, right, up = Hold.YawFrame(ply)
    local direction = (position - frame.P):GetNormalized()

    Orbit.yaw, Orbit.pitch = Hold.OrbitAngles(forward, right, up, direction)
    Orbit.pitch = math.Clamp(Orbit.pitch, MIN_PITCH, MAX_PITCH)
    Orbit.targetYaw, Orbit.targetPitch = Orbit.yaw, Orbit.pitch
    Orbit.userMoved = false
    Orbit.presenting = frame.presenting
    Orbit.nextCheck = CurTime() + REASSESS_INTERVAL
end

local function smoothedOffset(previous, wanted, speed)
    local blend = 1 - math.exp(-FrameTime() * speed)

    return previous and LerpVector(blend, previous, wanted) or wanted
end

local function smoothPivot(ply, frame)
    local origin = ply:GetPos()
    local relative = frame.P - (frame.origin or origin)

    Hold.PivotOffset = smoothedOffset(Hold.PivotOffset, relative, PIVOT_SMOOTHING)

    return origin + Hold.PivotOffset
end

local function orbitTarget(ply, pivot)
    local forward, right, up = Hold.YawFrame(ply)
    local direction = Hold.OrbitDirection(forward, right, up, Orbit.yaw, Orbit.pitch)
    local _, _, baseDistance = preferences()
    local closer = 1 - ZOOM_DISTANCE_CUT * (Hold.Zoom or 0)
    local distance = baseDistance * Hold.ModelScale(ply) * closer
    local usable = math.max(MIN_DISTANCE, usableDistance(pivot, direction, distance))

    return pivot + direction * usable
end

local function shouldReseed(ply, frame, target)
    if Orbit.yaw == nil or Orbit.presenting ~= frame.presenting then return true end
    if Orbit.userMoved or CurTime() < Orbit.nextCheck then return false end

    Orbit.nextCheck = CurTime() + REASSESS_INTERVAL

    local blocked = Hold.CountBlocked(target, Hold.PhonePoints(ply, frame), Hold.BodySpheres(ply))

    return blocked >= BLOCKED_LIMIT
end

---@param ply Player
---@param frame table
---@return Vector camera
---@return Vector pivot
function Hold.OrbitCamera(ply, frame)
    local pivot = smoothPivot(ply, frame)

    if Orbit.yaw == nil then
        seedOrbit(ply, frame)
    end

    advanceZoom()
    advanceOrbit()

    local target = orbitTarget(ply, pivot)

    if shouldReseed(ply, frame, target) then
        seedOrbit(ply, frame)
        target = orbitTarget(ply, pivot)
    end

    Hold.CameraOffset = smoothedOffset(Hold.CameraOffset, target - pivot, CAMERA_SMOOTHING)

    return pivot + Hold.CameraOffset, pivot
end

---@return boolean
function Hold.OrbitActive()
    local app = Phone.Current

    return Phone.IsOpen and not (app and app.ViewOverride)
end

function Hold.ResetCamera()
    Hold.CameraOffset = nil
    Hold.PivotOffset = nil

    Orbit.yaw = nil
    Orbit.pitch = nil
    Orbit.targetYaw = nil
    Orbit.targetPitch = nil
    Orbit.userMoved = false
    Hold.Zoom = 0
    Orbit.presenting = nil
end
