local Phone = DuckIFruit
local Hold = Phone.Hold

local ARM_SPEED = 2.4
local WATCHDOG_FRAMES = 90
local REFRESH_COOLDOWN = 1
local LEFT_ARM_REACH = 0.96

local GRIP_EDGE_PX = 20
local GRIP_OUT_PX = 70
local GRIP_BEHIND_PX = 60
local GRIP_DROP_PX = 40

local COMFORT_REACH = 0.72
local CLEARANCE_PX = 70
local MAX_EXTRA_BEHIND_PX = 140
local EXTRA_BEHIND_RATE = 0.5
local SETTLED_STRENGTH = 0.98
local SCREEN_MARGIN_PX = 20
local FRONT_PLANE_PX = 6
local TIP_EXTENSION = 0.8
local OVERLAP_STEP = 0.25
local OVERLAP_STEPS = 4

local FINGER_CURL = { 8, 50, 40 }
local THUMB_CURL = { 10, 25, 20 }
local SWAY_DEGREES = 3
local SWAY_SPEED = 1.4

local FINGER_NAMES = {
    { "Finger1", "Finger11", "Finger12" },
    { "Finger2", "Finger21", "Finger22" },
    { "Finger3", "Finger31", "Finger32" },
    { "Finger4", "Finger41", "Finger42" },
}

local THUMB_NAMES = { "Finger0", "Finger01", "Finger02" }

local rodrigues = Hold.Rodrigues
local armCache = {}

---@type table<Entity, Player>
local hiddenWeapons = setmetatable({}, { __mode = "k" })

local SIDE_PREFIX = { right = "ValveBiped.Bip01_R_", left = "ValveBiped.Bip01_L_" }

local function arcBetween(from, to)
    from, to = from:GetNormalized(), to:GetNormalized()

    local axis = from:Cross(to)
    local length = axis:Length()

    if length < 0.00001 then
        return { axis = Vector(0, 0, 1), deg = 0 }
    end

    local degrees = math.deg(math.acos(math.Clamp(from:Dot(to), -1, 1)))

    return { axis = axis / length, deg = degrees }
end

local function rotationMatrix(axis, degrees)
    local radians = math.rad(degrees)
    local cosine, sine = math.cos(radians), math.sin(radians)
    local rest = 1 - cosine
    local x, y, z = axis.x, axis.y, axis.z

    return {
        rest * x * x + cosine, rest * x * y - sine * z, rest * x * z + sine * y,
        rest * x * y + sine * z, rest * y * y + cosine, rest * y * z - sine * x,
        rest * x * z - sine * y, rest * y * z + sine * x, rest * z * z + cosine,
    }
end

local function rotateNumbers(matrix, x, y, z)
    return matrix[1] * x + matrix[2] * y + matrix[3] * z,
        matrix[4] * x + matrix[5] * y + matrix[6] * z,
        matrix[7] * x + matrix[8] * y + matrix[9] * z
end

local function applyRigid(matrix, transform)
    local angles = matrix:GetAngles()
    local forward, up = angles:Forward(), angles:Up()
    local position = matrix:GetTranslation()
    local from = transform.p0

    local ox, oy, oz = position.x - from.x, position.y - from.y, position.z - from.z
    local fx, fy, fz = forward.x, forward.y, forward.z
    local ux, uy, uz = up.x, up.y, up.z

    for _, rotation in ipairs(transform.rots) do
        local rotationValues = rotation.matrix

        if not rotationValues then
            rotationValues = rotationMatrix(rotation.axis, rotation.deg)
            rotation.matrix = rotationValues
        end

        ox, oy, oz = rotateNumbers(rotationValues, ox, oy, oz)
        fx, fy, fz = rotateNumbers(rotationValues, fx, fy, fz)
        ux, uy, uz = rotateNumbers(rotationValues, ux, uy, uz)
    end

    local to = transform.p1
    local result = Matrix()

    result:SetTranslation(Vector(to.x + ox, to.y + oy, to.z + oz))
    result:SetAngles(Vector(fx, fy, fz):AngleEx(Vector(ux, uy, uz)))

    return result
end

local function ownerOf(ply, bone, ids)
    local current = bone

    while current and current >= 0 do
        if current == ids.hand then return "hand" end
        if current == ids.fore then return "fore" end
        if current == ids.upper then return "upper" end

        current = ply:GetBoneParent(current)
    end
end

local function lookupChain(ply, prefix, names)
    local chain = {}

    for _, name in ipairs(names) do
        local bone = ply:LookupBone(prefix .. name)

        if bone then
            chain[#chain + 1] = bone
        end
    end

    return chain
end

local function collectSubtree(ply, ids, root)
    local members = {}

    for bone in pairs(ids.owner) do
        local current = bone

        while current and current >= 0 do
            if current == root then
                members[bone] = true
                break
            end

            current = ply:GetBoneParent(current)
        end
    end

    return members
end

local function lookupFingers(ply, ids, prefix)
    ids.thumbChain = lookupChain(ply, prefix, THUMB_NAMES)
    ids.fingerChains = {}
    ids.fingerLabels = {}
    ids.subtrees = {}

    for _, names in ipairs(FINGER_NAMES) do
        local chain = lookupChain(ply, prefix, names)

        if #chain > 0 then
            ids.fingerChains[#ids.fingerChains + 1] = chain
            ids.fingerLabels[#ids.fingerChains] = names[1]
        end
    end

    local function registerSubtrees(chain)
        for _, bone in ipairs(chain) do
            ids.subtrees[bone] = collectSubtree(ply, ids, bone)
        end
    end

    registerSubtrees(ids.thumbChain)

    for _, chain in ipairs(ids.fingerChains) do
        registerSubtrees(chain)
    end
end

local function lookupArm(ply, side)
    local prefix = SIDE_PREFIX[side]

    local ids = {
        upper = ply:LookupBone(prefix .. "UpperArm"),
        fore = ply:LookupBone(prefix .. "Forearm"),
        hand = ply:LookupBone(prefix .. "Hand"),
        finger = ply:LookupBone(prefix .. "Finger2"),
        thumb = ply:LookupBone(prefix .. "Finger0"),
        owner = {},
    }

    if not (ids.upper and ids.fore and ids.hand) then return false end

    for bone = 0, ply:GetBoneCount() - 1 do
        local key = ownerOf(ply, bone, ids)

        if key then
            ids.owner[bone] = key
        end
    end

    lookupFingers(ply, ids, prefix)

    return ids
end

local function findArm(ply, side)
    local model = ply:GetModel()

    armCache[model] = armCache[model] or {}

    if armCache[model][side] == nil then
        armCache[model][side] = lookupArm(ply, side)
    end

    return armCache[model][side]
end

local function solveElbow(shoulder, hand, upperLength, foreLength, pole)
    local minReach = math.abs(upperLength - foreLength) + 0.05
    local maxReach = upperLength + foreLength - 0.05
    local distance = math.Clamp((hand - shoulder):Length(), minReach, maxReach)
    local direction = (hand - shoulder):GetNormalized()

    hand = shoulder + direction * distance

    local along = (upperLength ^ 2 - foreLength ^ 2 + distance ^ 2) / (2 * distance)
    local height = math.sqrt(math.max(upperLength ^ 2 - along ^ 2, 0))
    local side = pole - direction * pole:Dot(direction)

    if side:Length() < 0.001 then
        side = Vector(0, 0, -1)
    end

    return shoulder + direction * along + side:GetNormalized() * height, hand
end

local function fingerDirection(ply, ids, handMatrix)
    if ids.finger then
        local fingerMatrix = ply:GetBoneMatrix(ids.finger)

        if fingerMatrix then
            return fingerMatrix:GetTranslation() - handMatrix:GetTranslation()
        end
    end

    return handMatrix:GetAngles():Forward()
end

local function blendedPole(shoulder, elbow, hand, strength, goal)
    local reach = (hand - shoulder):GetNormalized()
    local current = (elbow - shoulder):GetNormalized()

    return LerpVector(strength, current - reach * current:Dot(reach), goal)
end

local MIN_BONE_LENGTH, MAX_BONE_LENGTH = 1.5, 45
local MAX_SHOULDER_DISTANCE = 120

local function isFinite(value)
    return value == value and math.abs(value) < 1e7
end

local function plausibleArm(ply, arm)
    local scale = Hold.ModelScale(ply)
    local lengths = { arm.upperLength, arm.foreLength }

    for _, length in ipairs(lengths) do
        if not isFinite(length) then return false end
        if length < MIN_BONE_LENGTH * scale or length > MAX_BONE_LENGTH * scale then return false end
    end

    local fromFeet = (arm.shoulder - ply:GetPos()):Length()

    return isFinite(fromFeet) and fromFeet <= MAX_SHOULDER_DISTANCE * scale
end

local function readArm(ply, ids)
    local upperMatrix = ply:GetBoneMatrix(ids.upper)
    local foreMatrix = ply:GetBoneMatrix(ids.fore)
    local handMatrix = ply:GetBoneMatrix(ids.hand)

    if not (upperMatrix and foreMatrix and handMatrix) then return nil end

    local arm = {
        handMatrix = handMatrix,
        shoulder = upperMatrix:GetTranslation(),
        elbow0 = foreMatrix:GetTranslation(),
        hand0 = handMatrix:GetTranslation(),
    }

    arm.upperLength = (arm.elbow0 - arm.shoulder):Length()
    arm.foreLength = (arm.hand0 - arm.elbow0):Length()

    if not plausibleArm(ply, arm) then return nil end

    return arm
end

---@param arm table shoulder, upperLength, foreLength
---@param wanted Vector hand position the grip asks for
---@return Vector the same position, pulled toward the shoulder when it would straighten the arm
function Hold.ComfortableHand(arm, wanted)
    local reach = (arm.upperLength + arm.foreLength) * COMFORT_REACH
    local offset = wanted - arm.shoulder
    local length = offset:Length()

    if length <= reach then return wanted end

    return arm.shoulder + offset * (reach / length)
end

local function solveArm(arm, wantedHand, poleGoal, strength)
    local pole = blendedPole(arm.shoulder, arm.elbow0, arm.hand0, strength, poleGoal)
    local target = LerpVector(strength, arm.hand0, wantedHand)

    return solveElbow(arm.shoulder, target, arm.upperLength, arm.foreLength, pole)
end

local function computeMatrices(ply, ids, arm, elbow, hand, handRotations)
    local transforms = {
        upper = {
            p0 = arm.shoulder,
            p1 = arm.shoulder,
            rots = { arcBetween(arm.elbow0 - arm.shoulder, elbow - arm.shoulder) },
        },
        fore = {
            p0 = arm.elbow0,
            p1 = elbow,
            rots = { arcBetween(arm.hand0 - arm.elbow0, hand - elbow) },
        },
        hand = { p0 = arm.hand0, p1 = hand, rots = handRotations },
    }

    local matrices = {}

    for bone, key in pairs(ids.owner) do
        local matrix = ply:GetBoneMatrix(bone)

        if matrix then
            matrices[bone] = applyRigid(matrix, transforms[key])
        end
    end

    return matrices
end

local function commitMatrices(ply, matrices)
    for bone, matrix in pairs(matrices) do
        ply:SetBoneMatrix(bone, matrix)
    end
end

local function curlChain(ids, matrices, chain, angles, axis)
    for index, bone in ipairs(chain) do
        local pivotMatrix = matrices[bone]

        if pivotMatrix and angles[index] then
            local pivot = pivotMatrix:GetTranslation()
            local transform = { p0 = pivot, p1 = pivot, rots = { { axis = axis, deg = angles[index] } } }

            for member in pairs(ids.subtrees[bone] or { [bone] = true }) do
                if matrices[member] then
                    matrices[member] = applyRigid(matrices[member], transform)
                end
            end
        end
    end
end

local function curlAngles(base, multiplier, phase)
    local angles = {}

    for joint, degrees in ipairs(base) do
        local sway = math.sin(CurTime() * SWAY_SPEED + phase + joint) * SWAY_DEGREES

        angles[joint] = degrees * multiplier + sway * multiplier
    end

    return angles
end

---@param tip Vector world position of a fingertip
---@param frame table phone frame (P, r, u, n)
---@param size number world units per logical screen pixel
---@return boolean true when the tip is in front of the screen, away from the bezel
function Hold.TipOverlapsScreen(tip, frame, size)
    local offset = tip - frame.P
    local halfWidth = (Phone.W / 2 - SCREEN_MARGIN_PX) * size
    local halfHeight = (Phone.H / 2 - SCREEN_MARGIN_PX) * size

    return math.abs(offset:Dot(frame.r)) < halfWidth
        and math.abs(offset:Dot(frame.u)) < halfHeight
        and offset:Dot(frame.n) > -FRONT_PLANE_PX * size
end

local function fingertipOf(matrices, chain)
    local last = matrices[chain[#chain]]
    local previous = matrices[chain[#chain - 1]]

    if not last then return nil end

    local position = last:GetTranslation()

    if not previous then return position end

    return position + (position - previous:GetTranslation()) * TIP_EXTENSION
end

local function chainOverlapsScreen(matrices, chain, grip)
    local tip = fingertipOf(matrices, chain)

    if not tip then return false end

    if Hold.TipOverlapsScreen(tip, grip.frame, grip.size) then return true end

    for _, bone in ipairs(chain) do
        local matrix = matrices[bone]

        if matrix and Hold.TipOverlapsScreen(matrix:GetTranslation(), grip.frame, grip.size) then return true end
    end

    return false
end

---@type table<string, number> pixels each playermodel's hand is pushed back, learned from how far its fingers poke toward the screen
local learnedBehind = {}

---@param ply Player
---@return number pixels behind the standard grip depth
function Hold.ExtraBehind(ply)
    return learnedBehind[ply:GetModel()] or 0
end

---@param position Vector world position of a finger joint or tip
---@param grip table wrap grip (frame, size)
---@return number pixels the point is short of the clearance behind the screen, 0 when it is clear or outside the screen area
local function clearanceDeficit(position, grip)
    local offset = position - grip.frame.P
    local size = grip.size
    local x, y = offset:Dot(grip.frame.r) / size, offset:Dot(grip.frame.u) / size
    local z = offset:Dot(grip.frame.n) / size

    if math.abs(x) >= Phone.W / 2 or math.abs(y) >= Phone.H / 2 then return 0 end

    return math.max(0, z + CLEARANCE_PX)
end

---@param ids table
---@param matrices table
---@param grip table
---@return number worst deficit over every joint and tip of the fingers and the thumb
function Hold.WorstClearanceDeficit(ids, matrices, grip)
    local worst = 0

    local function check(chain)
        local tip = fingertipOf(matrices, chain)

        if tip then worst = math.max(worst, clearanceDeficit(tip, grip)) end

        for _, bone in ipairs(chain) do
            local matrix = matrices[bone]

            if matrix then worst = math.max(worst, clearanceDeficit(matrix:GetTranslation(), grip)) end
        end
    end

    for _, chain in ipairs(ids.fingerChains) do check(chain) end

    check(ids.thumbChain)

    return worst
end

local function learnExtraBehind(ply, deficit)
    local model = ply:GetModel()
    local extra = (learnedBehind[model] or 0) + deficit * EXTRA_BEHIND_RATE

    learnedBehind[model] = math.Clamp(extra, 0, MAX_EXTRA_BEHIND_PX)
end

local function tuckBehind(ids, matrices, chain, direction)
    local base = matrices[chain[1]]
    local tip = fingertipOf(matrices, chain)

    if not base or not tip then return end

    local pivot = base:GetTranslation()
    local current = tip - pivot

    if current:Length() < 0.0001 then return end

    local transform = { p0 = pivot, p1 = pivot, rots = { arcBetween(current:GetNormalized(), direction) } }

    for member in pairs(ids.subtrees[chain[1]] or { [chain[1]] = true }) do
        if matrices[member] then
            matrices[member] = applyRigid(matrices[member], transform)
        end
    end
end

local function easeOffScreen(ids, matrices, chain, angles, axis, grip, safeDirection)
    if not grip.frame then return end

    for _ = 1, OVERLAP_STEPS do
        if not chainOverlapsScreen(matrices, chain, grip) then return end

        local undo = {}

        for joint, degrees in ipairs(angles) do
            undo[joint] = -degrees * OVERLAP_STEP
        end

        curlChain(ids, matrices, chain, undo, axis)
    end

    if safeDirection and chainOverlapsScreen(matrices, chain, grip) then
        tuckBehind(ids, matrices, chain, safeDirection)
    end
end

local function applyCurl(ids, matrices, grip, strength)
    local multiplier = GetConVar("ifruit_gripcurl"):GetFloat() * strength

    for index, chain in ipairs(ids.fingerChains) do
        local angles = curlAngles(FINGER_CURL, multiplier, index)

        curlChain(ids, matrices, chain, angles, grip.fingerAxis)
        easeOffScreen(ids, matrices, chain, angles, grip.fingerAxis, grip, grip.tuckFinger)
    end

    local thumbAngles = curlAngles(THUMB_CURL, multiplier, 0)

    curlChain(ids, matrices, ids.thumbChain, thumbAngles, grip.thumbAxis)
    easeOffScreen(ids, matrices, ids.thumbChain, thumbAngles, grip.thumbAxis, grip, grip.tuckThumb)
end

local function gripOffsets(scale)
    local numbers = Hold.ConVarNumbers("ifruit_handgrip", 2)

    return numbers[1] * scale, numbers[2] * scale
end

local BIG_HAND_PALM_DEPTH = 0.45

local function flatGrip(frame, scale, ratio)
    local grow = math.max(1, ratio or 1)
    local gripUp, gripBack = gripOffsets(scale * grow)

    if grow > Hold.BigHandRatio then
        gripBack = gripBack + Hold.ReferenceHandLength * grow * scale * BIG_HAND_PALM_DEPTH
    end

    return {
        direction = frame.u,
        thumbSide = frame.r * -1,
        wantedHand = frame.P - frame.u * gripUp - frame.n * gripBack,
        restore = function(hand)
            return hand + frame.u * gripUp + frame.n * gripBack
        end,
    }
end

local function wrapGrip(ply, frame, scale)
    local size = GetConVar("ifruit_size"):GetFloat() * Hold.PhoneScale(ply)
    local tilt = math.rad(GetConVar("ifruit_gripangle"):GetFloat())
    local outside = (Phone.W / 2 + GRIP_EDGE_PX + GRIP_OUT_PX) * size
    local behind = (GRIP_BEHIND_PX + Hold.ExtraBehind(ply)) * size
    local drop = GRIP_DROP_PX * size

    local direction = (frame.r * -math.cos(tilt) + frame.u * math.sin(tilt)):GetNormalized()
    local thumbSide = frame.u * -1

    return {
        direction = direction,
        thumbSide = thumbSide,
        curl = true,
        frame = frame,
        size = size,
        tuckFinger = (direction * 0.5 - frame.n * 0.85):GetNormalized(),
        tuckThumb = (thumbSide * 0.6 - frame.n * 0.8):GetNormalized(),
        fingerAxis = direction:Cross(frame.n):GetNormalized(),
        thumbAxis = thumbSide:Cross(frame.n):GetNormalized(),
        wantedHand = frame.P + frame.r * outside - frame.n * behind - frame.u * drop,
        restore = function(hand)
            return hand - frame.r * outside + frame.n * behind + frame.u * drop
        end,
    }
end

local function chooseGrip(ply, frame, scale)
    local ratio = Hold.HandRatio(ply)

    if GetConVar("ifruit_gripstyle"):GetInt() == 0 or Hold.HasBigHands(ply) then
        return flatGrip(frame, scale, ratio)
    end

    return wrapGrip(ply, frame, scale)
end

local function thumbRoll(ply, ids, arm, aim, direction, desiredSide)
    local thumb = ids.thumb and ply:GetBoneMatrix(ids.thumb)

    if not thumb then return 0 end

    local offset = thumb:GetTranslation() - arm.hand0

    offset = rodrigues(offset, aim.axis, aim.deg)

    return Hold.RollToAlign(offset, desiredSide, direction)
end

local function measureMiddleFinger(ply, ids, arm)
    local chain = ids.fingerChains[2] or ids.fingerChains[1]

    if not chain or #chain < 2 then return nil end

    local length, previous = 0, arm.hand0

    for _, bone in ipairs(chain) do
        local matrix = ply:GetBoneMatrix(bone)

        if not matrix then return nil end

        length = length + (matrix:GetTranslation() - previous):Length()
        previous = matrix:GetTranslation()
    end

    return length
end

local function rememberHand(ply, ids, arm)
    local model = ply:GetModel()

    if Hold.HandRatios[model] then return end

    Hold.RememberHand(model, measureMiddleFinger(ply, ids, arm), Hold.ModelScale(ply))
end

---@return table[] one row per joint and tip: name, x, y, z in phone pixels (x right, y up, z toward the viewer) and whether it is over the screen
local function describeTips(ids, matrices, frame, grip)
    local rows = {}
    local size = grip.size or GetConVar("ifruit_size"):GetFloat()

    local function row(name, position)
        local offset = position - frame.P

        rows[#rows + 1] = {
            name = name,
            x = offset:Dot(frame.r) / size,
            y = offset:Dot(frame.u) / size,
            z = offset:Dot(frame.n) / size,
            overlaps = Hold.TipOverlapsScreen(position, frame, size),
        }
    end

    local function describe(label, chain)
        for index, bone in ipairs(chain) do
            local matrix = matrices[bone]

            if matrix then row(label .. "/" .. index, matrix:GetTranslation()) end
        end

        local tip = fingertipOf(matrices, chain)

        if tip then row(label .. "/tip", tip) end
    end

    for index, chain in ipairs(ids.fingerChains) do
        describe(ids.fingerLabels and ids.fingerLabels[index] or ("Finger" .. index), chain)
    end

    describe("Finger0", ids.thumbChain)

    return rows
end

local function buildRightArm(ply, strength)
    local ids = findArm(ply, "right")

    if not ids then return end

    local arm = readArm(ply, ids)

    if not arm then return end

    rememberHand(ply, ids, arm)

    local scale = Hold.ModelScale(ply)
    local frame = Hold.Frame(ply)
    local grip = chooseGrip(ply, frame, scale)

    local forward, right, up = Hold.YawFrame(ply)
    local poleGoal = (right * 0.6 - up * 1.0 - forward * 0.2):GetNormalized()
    local elbow, hand = solveArm(arm, Hold.ComfortableHand(arm, grip.wantedHand), poleGoal, strength)

    frame.P = grip.restore(hand)
    ply.IFruitFrame = frame
    ply.IFruitFrameStamp = FrameNumber()

    local direction0 = fingerDirection(ply, ids, arm.handMatrix)
    local direction = LerpVector(strength, direction0:GetNormalized(), grip.direction):GetNormalized()
    local aim = arcBetween(direction0, direction)
    local userRoll = GetConVar("ifruit_roll"):GetFloat()
    local roll = (thumbRoll(ply, ids, arm, aim, direction, grip.thumbSide) + userRoll) * strength

    local matrices = computeMatrices(ply, ids, arm, elbow, hand, {
        aim,
        { axis = direction, deg = roll },
    })

    if grip.curl then
        applyCurl(ids, matrices, grip, strength)

        if strength >= SETTLED_STRENGTH then
            learnExtraBehind(ply, Hold.WorstClearanceDeficit(ids, matrices, grip))
        end
    end

    if Hold.CaptureTips then
        Hold.CaptureTips = false
        ply.IFruitTips = describeTips(ids, matrices, frame, grip)
    end

    commitMatrices(ply, matrices)
end

local function buildLeftArm(ply, strength)
    local ids = findArm(ply, "left")

    if not ids then return end

    local arm = readArm(ply, ids)

    if not arm then return end

    local forward, right, up = Hold.YawFrame(ply)
    local hanging = (up * -1 - right * 0.18 - forward * 0.05):GetNormalized()
    local reach = (arm.upperLength + arm.foreLength) * LEFT_ARM_REACH
    local wantedHand = arm.shoulder + hanging * reach
    local poleGoal = (-right * 0.5 - forward * 0.6):GetNormalized()
    local elbow, hand = solveArm(arm, wantedHand, poleGoal, strength)

    commitMatrices(ply, computeMatrices(ply, ids, arm, elbow, hand, {
        arcBetween(arm.hand0 - arm.elbow0, hand - elbow),
    }))
end

local function buildArms(ply)
    ply.IFruitLastBuild = FrameNumber()

    local rawProgress = ply.IFruitArm or 0

    if rawProgress <= 0.001 or not ply:Alive() then return end

    local strength = 1 - (1 - rawProgress) ^ 3

    buildRightArm(ply, strength)
    buildLeftArm(ply, strength)
end

local function removeCallback(ply)
    if not ply.IFruitCallback then return end

    pcall(ply.RemoveCallback, ply, "BuildBonePositions", ply.IFruitCallback)

    ply.IFruitCallback = nil
end

local function registerCallback(ply)
    removeCallback(ply)

    ply.IFruitCallback = ply:AddCallback("BuildBonePositions", buildArms)
    ply.IFruitCallbackModel = ply:GetModel()
    ply.IFruitLastBuild = FrameNumber()
    ply.IFruitNextRefresh = CurTime() + REFRESH_COOLDOWN
end

local function callbackNeedsRefresh(ply)
    if not ply.IFruitCallback then return true end
    if ply.IFruitCallbackModel ~= ply:GetModel() then return true end

    local justRespawned = ply:Alive() and ply.IFruitWasAlive == false

    if justRespawned then return true end
    if CurTime() < (ply.IFruitNextRefresh or 0) then return false end

    local isHolding = (ply.IFruitArm or 0) > 0.01
    local starved = FrameNumber() - (ply.IFruitLastBuild or 0) > WATCHDOG_FRAMES

    return isHolding and starved
end

local function holdsPhoneAtEar(ply)
    return Hold.CallPose(ply) == "ear" and not ply:InVehicle()
end

local function wantsPhone(ply)
    if not ply:Alive() then return false end
    if ply ~= LocalPlayer() then return ply:GetNWBool("IFruitOpen") or holdsPhoneAtEar(ply) end

    if not Phone.IsOpen then
        return holdsPhoneAtEar(ply) and not Phone.ResolveFlatMode(ply)
    end

    if Phone.FlatActive then return false end

    local app = Phone.Current

    if app and app.ViewOverride then return app.Selfie == true end

    return true
end

local function restoreWeapons()
    for weapon in pairs(hiddenWeapons) do
        if IsValid(weapon) then
            weapon:SetNoDraw(false)
        end

        hiddenWeapons[weapon] = nil
    end
end

local function hideActiveWeapon(ply)
    local weapon = ply:GetActiveWeapon()

    if not IsValid(weapon) then return end

    weapon:SetNoDraw(true)
    hiddenWeapons[weapon] = ply
end

local function syncWeapons(ply, isHolding)
    if isHolding then
        hideActiveWeapon(ply)

        return
    end

    for weapon, owner in pairs(hiddenWeapons) do
        if owner == ply then
            if IsValid(weapon) then
                weapon:SetNoDraw(false)
            end

            hiddenWeapons[weapon] = nil
        end
    end
end

local function updatePlayer(ply)
    local goal = wantsPhone(ply) and 1 or 0

    if not ply:Alive() then
        ply.IFruitArm = 0
    else
        ply.IFruitArm = math.Approach(ply.IFruitArm or 0, goal, FrameTime() * ARM_SPEED)
    end

    if callbackNeedsRefresh(ply) then
        registerCallback(ply)
    end

    ply.IFruitWasAlive = ply:Alive()

    local localHolding = ply == LocalPlayer() and Phone.IsOpen and not Phone.FlatActive
    local isHolding = ply:Alive() and (ply.IFruitArm > 0.01 or localHolding)

    syncWeapons(ply, isHolding)
end

local SCAN_INTERVAL = 0.1

local activePlayers = {}
local nextScan = 0

local function retirePlayer(ply)
    removeCallback(ply)
    syncWeapons(ply, false)

    ply.IFruitArm = 0
    activePlayers[ply] = nil
end

local function scanForPhones()
    for _, ply in ipairs(player.GetAll()) do
        if not activePlayers[ply] and wantsPhone(ply) then
            activePlayers[ply] = true
        end
    end
end

local function activateLocalPlayer()
    local ply = LocalPlayer()

    if IsValid(ply) and not activePlayers[ply] and wantsPhone(ply) then
        activePlayers[ply] = true
    end
end

local function updateActivePlayers()
    for ply in pairs(activePlayers) do
        if not IsValid(ply) then
            activePlayers[ply] = nil
        else
            updatePlayer(ply)

            if (ply.IFruitArm or 0) <= 0 and not wantsPhone(ply) then
                retirePlayer(ply)
            end
        end
    end
end

hook.Add("Think", "DuckIFruit.UpdateArms", function()
    if CurTime() >= nextScan then
        nextScan = CurTime() + SCAN_INTERVAL
        scanForPhones()
    end

    activateLocalPlayer()
    updateActivePlayers()
end)

hook.Add("ShutDown", "DuckIFruit.RestoreWeapons", restoreWeapons)

---@param ply Player
---@return boolean true when the playermodel has the standard right arm bones
function Hold.HasArm(ply)
    return findArm(ply, "right") ~= false
end

Hold.BuildArms = buildArms
Hold.CurlChain = curlChain
Hold.EaseOffScreen = easeOffScreen
