local Phone = DuckIFruit

Phone.Hold = Phone.Hold or {}

local Hold = Phone.Hold

local FRESH_FRAMES = 2

local parsedNumbers = {}

local function parseNumbers(text, count)
    local byText = parsedNumbers[count]

    if not byText then
        byText = {}
        parsedNumbers[count] = byText
    end

    local cached = byText[text]

    if cached then return cached end

    local numbers = {}

    for token in string.gmatch(text, "%-?[%d%.]+") do
        numbers[#numbers + 1] = tonumber(token)
    end

    for index = 1, count do
        numbers[index] = numbers[index] or 0
    end

    byText[text] = numbers

    return numbers
end

---@param vector Vector
---@param axis Vector unit vector
---@param degrees number
---@return Vector
function Hold.Rodrigues(vector, axis, degrees)
    local radians = math.rad(degrees)
    local cosine, sine = math.cos(radians), math.sin(radians)

    return vector * cosine
        + axis:Cross(vector) * sine
        + axis * (axis:Dot(vector)) * (1 - cosine)
end

---@param ply Player
---@return number
function Hold.ModelScale(ply)
    local scale = ply.GetModelScale and ply:GetModelScale() or 1

    return math.Clamp(scale or 1, 0.25, 6)
end

local REFERENCE_HAND_LENGTH = 7
local BIG_HAND_RATIO = 1.25
local PHONE_GROWTH_MAX = 2.2
local UNSUPPORTED_HAND_RATIO = 4

Hold.HandRatios = Hold.HandRatios or {}

Hold.ReferenceHandLength = REFERENCE_HAND_LENGTH
Hold.BigHandRatio = BIG_HAND_RATIO

---@param model string
---@param measuredLength number world length of the middle finger chain
---@param modelScale number
function Hold.RememberHand(model, measuredLength, modelScale)
    if Hold.HandRatios[model] or not measuredLength or measuredLength <= 0 then return end

    local ratio = measuredLength / (REFERENCE_HAND_LENGTH * modelScale)

    if ratio ~= ratio then return end

    Hold.HandRatios[model] = math.Clamp(ratio, 0.25, 12)
end

---@param ply Player
---@return number ratio hand size against the standard citizen hand, 1 when unknown
function Hold.HandRatio(ply)
    local model = ply.GetModel and ply:GetModel()

    return model and Hold.HandRatios[model] or 1
end

---@param ply Player
---@return boolean
function Hold.HasBigHands(ply)
    return Hold.HandRatio(ply) > BIG_HAND_RATIO
end

---@param ply Player
---@return boolean true when the hands are too large for any phone size to look right
function Hold.HandsTooBig(ply)
    return Hold.HandRatio(ply) > UNSUPPORTED_HAND_RATIO
end

---@param ply Player
---@return number scale the phone grows with big hands, so fingers do not swallow it
function Hold.PhoneScale(ply)
    local scale = Hold.ModelScale(ply)
    local ratio = Hold.HandRatio(ply)

    if ratio <= BIG_HAND_RATIO then return scale end

    return scale * math.min(ratio, PHONE_GROWTH_MAX)
end

---@param name string
---@param count number
---@return number[]
function Hold.ConVarNumbers(name, count)
    return parseNumbers(GetConVar(name):GetString(), count)
end

---@param name string
---@return Vector
function Hold.ConVarVector(name)
    local numbers = parseNumbers(GetConVar(name):GetString(), 3)

    return Vector(numbers[1], numbers[2], numbers[3])
end

---@param from Vector
---@param to Vector
---@param axis Vector unit vector
---@return number degrees rotation about axis that carries from onto to
function Hold.RollToAlign(from, to, axis)
    local a = from - axis * from:Dot(axis)
    local b = to - axis * to:Dot(axis)

    if a:Length() < 0.0001 or b:Length() < 0.0001 then return 0 end

    a, b = a:GetNormalized(), b:GetNormalized()

    return math.deg(math.atan2(b:Dot(axis:Cross(a)), b:Dot(a)))
end

---@param forward Vector
---@param right Vector
---@param up Vector
---@param yawDegrees number 0 is straight behind, positive is to the right
---@param pitchDegrees number above the horizon
---@return Vector direction from the pivot toward the camera
function Hold.OrbitDirection(forward, right, up, yawDegrees, pitchDegrees)
    local yaw, pitch = math.rad(yawDegrees), math.rad(pitchDegrees)
    local horizontal = math.cos(pitch)

    return (forward * (-math.cos(yaw) * horizontal)
        + right * (math.sin(yaw) * horizontal)
        + up * math.sin(pitch)):GetNormalized()
end

---@return number yawDegrees
---@return number pitchDegrees
function Hold.OrbitAngles(forward, right, up, direction)
    local yaw = math.deg(math.atan2(direction:Dot(right), direction:Dot(forward * -1)))
    local pitch = math.deg(math.asin(math.Clamp(direction:Dot(up), -1, 1)))

    return yaw, pitch
end

---@param ply Player
---@return Vector forward
---@return Vector right
---@return Vector up
function Hold.YawFrame(ply)
    local yawAngle = Angle(0, ply:EyeAngles().y, 0)

    return yawAngle:Forward(), yawAngle:Right(), yawAngle:Up()
end

---@param ply Player
---@return boolean
function Hold.IsSelfie(ply)
    return ply == LocalPlayer()
        and Phone.Current ~= nil
        and Phone.Current.Selfie == true
end

---@param ply Player
---@return boolean
function Hold.IsPresenting(ply)
    if ply ~= LocalPlayer() then
        return ply:GetNWBool("IFruitPresenting")
    end

    local app = Phone.Current

    if not app or not app.Presenting then return false end
    if isfunction(app.Presenting) then
        return Phone.CallApp(app, "Presenting") == true
    end

    return app.Presenting == true
end

local function offsetConVar(isSelfie, isPresenting)
    if isSelfie then return "ifruit_selfie" end
    if isPresenting then return "ifruit_present" end

    return "ifruit_hold"
end

local HEAD_BONE = "ValveBiped.Bip01_Head1"

---@param ply Player
---@return Vector head position: the head bone when the model has one, so the phone follows a head that leans with the spine, the eyes otherwise
function Hold.Anchor(ply)
    local model = ply:GetModel()

    if ply.IFruitAnchorModel ~= model then
        ply.IFruitAnchorModel = model
        ply.IFruitAnchorBone = ply:LookupBone(HEAD_BONE) or false
    end

    local bone = ply.IFruitAnchorBone

    if not bone then return ply:EyePos() end

    return ply:GetBonePosition(bone) or ply:EyePos()
end

---@param ply Player
---@return string|nil pose "ear", or "front" and "back" for a video call with the phone open
function Hold.CallPose(ply)
    if ply == LocalPlayer() then
        return Phone.Calls and Phone.Calls.Pose() or nil
    end

    local pose = ply:GetNWString("IFruitCallPose")

    return pose ~= "" and pose or nil
end

local EAR_TILT = math.rad(12)

local function earFrame(ply, forward, right, up, scale)
    local offset = Hold.ConVarVector("ifruit_ear") * scale
    local center = Hold.Anchor(ply) + forward * offset.x + right * offset.y + up * offset.z
    local normal = right * -1
    local screenUp = (up * math.cos(EAR_TILT) + forward * math.sin(EAR_TILT)):GetNormalized()

    return {
        origin = ply:GetPos(),
        P = center,
        n = normal,
        u = screenUp,
        r = screenUp:Cross(normal):GetNormalized(),
        view = normal,
        presenting = false,
    }
end

---@param ply Player
---@return table frame
function Hold.Frame(ply)
    local forward, right, up = Hold.YawFrame(ply)
    local pose = Hold.CallPose(ply)

    if pose == "ear" then
        return earFrame(ply, forward, right, up, Hold.ModelScale(ply))
    end

    local isSelfie = Hold.IsSelfie(ply) or pose == "front"
    local isPresenting = not isSelfie and Hold.IsPresenting(ply)
    local scale = Hold.ModelScale(ply)

    local offset = Hold.ConVarVector(offsetConVar(isSelfie, isPresenting)) * scale
    local eye = Hold.Anchor(ply)
    local center = eye + forward * offset.x + right * offset.y + up * offset.z
    local towardEye = (eye - center):GetNormalized()

    local normal = towardEye

    if isPresenting then
        normal = forward
    end

    local worldUp = Vector(0, 0, 1)
    local screenUp = (worldUp - normal * worldUp:Dot(normal)):GetNormalized()
    local tilt = math.rad(GetConVar("ifruit_tilt"):GetFloat())

    screenUp = (screenUp * math.cos(tilt) - normal * math.sin(tilt)):GetNormalized()

    return {
        origin = ply:GetPos(),
        P = center,
        n = normal,
        u = screenUp,
        r = screenUp:Cross(normal):GetNormalized(),
        view = isPresenting and normal or towardEye,
        presenting = isPresenting,
    }
end

---@param ply Player
---@return table|nil
function Hold.FreshFrame(ply)
    local frame = ply.IFruitFrame

    if frame and FrameNumber() - (ply.IFruitFrameStamp or -999) <= FRESH_FRAMES then
        return frame
    end
end

---@param ply Player
---@return table frame computed live when the arm pose is not fresh
function Hold.FrameFor(ply)
    return Hold.FreshFrame(ply) or Hold.Frame(ply)
end
