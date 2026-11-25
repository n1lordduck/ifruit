local Phone = DuckIFruit
local Hold = Phone.Hold

local BODY_PROXIES = {
    { "ValveBiped.Bip01_Head1", 6.5 },
    { "ValveBiped.Bip01_Neck1", 3.5 },
    { "ValveBiped.Bip01_Spine4", 8 },
    { "ValveBiped.Bip01_Spine2", 8 },
    { "ValveBiped.Bip01_Pelvis", 8 },
    { "ValveBiped.Bip01_R_UpperArm", 3.8 },
    { "ValveBiped.Bip01_R_Forearm", 3.2 },
    { "ValveBiped.Bip01_L_UpperArm", 3.8 },
    { "ValveBiped.Bip01_L_Forearm", 3.2 },
    { "ValveBiped.Bip01_L_Hand", 3 },
}

local MIDPOINTS = {
    { "ValveBiped.Bip01_Spine4", "ValveBiped.Bip01_Pelvis", 8 },
    { "ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_R_Forearm", 3.6 },
    { "ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_L_Forearm", 3.6 },
    { "ValveBiped.Bip01_L_Forearm", "ValveBiped.Bip01_L_Hand", 3.2 },
}

local FALLBACK_EYE_RADIUS = 7
local FALLBACK_BODY_RADIUS = 11
local POINT_MARGIN = 0.9

local function bonePosition(ply, name)
    local bone = ply:LookupBone(name)

    if not bone then return nil end

    return (ply:GetBonePosition(bone))
end

local function addFallbackSpheres(ply, spheres, scale)
    local eye = ply:EyePos()

    spheres[#spheres + 1] = { pos = eye, radius = FALLBACK_EYE_RADIUS * scale }
    spheres[#spheres + 1] = { pos = eye - Vector(0, 0, 28 * scale), radius = FALLBACK_BODY_RADIUS * scale }
end

---@param ply Player
---@return table[] spheres { pos, radius }
function Hold.BodySpheres(ply)
    local scale = Hold.ModelScale(ply)
    local spheres = {}

    ply:SetupBones()

    for _, proxy in ipairs(BODY_PROXIES) do
        local pos = bonePosition(ply, proxy[1])

        if pos then
            spheres[#spheres + 1] = { pos = pos, radius = proxy[2] * scale }
        end
    end

    for _, pair in ipairs(MIDPOINTS) do
        local first, second = bonePosition(ply, pair[1]), bonePosition(ply, pair[2])

        if first and second then
            spheres[#spheres + 1] = { pos = (first + second) / 2, radius = pair[3] * scale }
        end
    end

    if #spheres == 0 then
        addFallbackSpheres(ply, spheres, scale)
    end

    return spheres
end

---@param ply Player
---@param frame table phone frame
---@return Vector[] points sample points over the phone screen
function Hold.PhonePoints(ply, frame)
    local size = GetConVar("ifruit_size"):GetFloat() * Hold.PhoneScale(ply)
    local halfWidth = Phone.W / 2 * size * POINT_MARGIN
    local halfHeight = Phone.H / 2 * size * POINT_MARGIN
    local center = frame.P
    local points = { center }

    for _, side in ipairs({ -1, 1 }) do
        points[#points + 1] = center + frame.r * (halfWidth * side)
        points[#points + 1] = center + frame.u * (halfHeight * side)

        for _, other in ipairs({ -1, 1 }) do
            points[#points + 1] = center + frame.r * (halfWidth * side) + frame.u * (halfHeight * other)
        end
    end

    return points
end

---@param from Vector
---@param to Vector
---@param spheres table[]
---@return boolean
function Hold.SegmentBlocked(from, to, spheres)
    local direction = to - from
    local lengthSquared = direction:LengthSqr()

    if lengthSquared < 0.0001 then return false end

    for _, sphere in ipairs(spheres) do
        local along = math.Clamp((sphere.pos - from):Dot(direction) / lengthSquared, 0, 1)
        local closest = from + direction * along

        if closest:DistToSqr(sphere.pos) < sphere.radius * sphere.radius then
            return true
        end
    end

    return false
end

---@param camera Vector
---@param points Vector[]
---@param spheres table[]
---@return number blockedCount
function Hold.CountBlocked(camera, points, spheres)
    local blocked = 0

    for _, point in ipairs(points) do
        if Hold.SegmentBlocked(camera, point, spheres) then
            blocked = blocked + 1
        end
    end

    return blocked
end
