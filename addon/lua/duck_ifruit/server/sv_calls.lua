local Phone = DuckIFruit
local Util = Phone.Util

local DIAL_COOLDOWN = 2
local OPTIONS_COOLDOWN = 0.2
local LIMIT_CHECK_SECONDS = 5

local CAMERAS = { front = true, back = true }

---@type table<Player, table>
local callOf = {}

local function partnerOf(call, ply)
    return call.caller == ply and call.callee or call.caller
end

local function elapsed(call)
    if call.state ~= "active" then return 0 end

    return CurTime() - call.startedAt
end

local function poseFor(ply, call)
    if not call or call.state ~= "active" then return "" end

    if Phone.IsPhoneOpen(ply) then return "" end

    return "ear"
end

---@param ply Player
function Phone.RefreshCallPose(ply)
    if not IsValid(ply) then return end

    local call = callOf[ply]

    ply:SetNWBool("IFruitInCall", call ~= nil and call.state == "active")
    ply:SetNWString("IFruitCallPose", poseFor(ply, call))
end

local function sendState(ply, state, reason, call)
    if not IsValid(ply) then return end

    local partner = call and partnerOf(call, ply) or NULL

    net.Start("IFruit_CallState")
    net.WriteString(state)
    net.WriteString(reason or "")
    net.WriteEntity(partner)
    net.WriteBool(call and call.video or false)
    net.WriteBool(call and IsValid(partner) and call.muted[partner] == true or false)
    net.WriteString(call and IsValid(partner) and call.cam[partner] or "front")
    net.WriteFloat(call and elapsed(call) or 0)
    net.Send(ply)
end

local function describe(call, ply)
    if call.state == "ringing" then
        return call.caller == ply and "ringing" or "incoming"
    end

    return "active"
end

local function pushState(call)
    for _, ply in ipairs({ call.caller, call.callee }) do
        sendState(ply, describe(call, ply), "", call)
        Phone.RefreshCallPose(ply)
    end
end

local function ringTimerName(call)
    return "DuckIFruit.CallRing." .. call.id
end

local function endCall(call, reasonForCaller, reasonForCallee)
    timer.Remove(ringTimerName(call))

    for ply, reason in pairs({ [call.caller] = reasonForCaller, [call.callee] = reasonForCallee }) do
        if IsValid(ply) then
            callOf[ply] = nil
            sendState(ply, "idle", reason, nil)
            Phone.RefreshCallPose(ply)
        end
    end

    hook.Run("DuckIFruitCallEnded", call.caller, call.callee)
end

---@param ply Player
---@return table|nil call
function Phone.GetCall(ply)
    return callOf[ply]
end

---@param ply Player
function Phone.EndCall(ply)
    local call = callOf[ply]

    if call then endCall(call, "ended", "ended") end
end

local function refusal(ply, reason)
    sendState(ply, "idle", reason, nil)
end

local function canCall(ply)
    if not Phone.GetSetting("calls.enabled") then return false, "disabled" end
    if Phone.IsAirplane(ply) then return false, "airplane" end
    if not ply:Alive() or ply:GetNWBool("IFruitLocked") then return false, "unavailable" end
    if Phone.Moderation.IsBlocked(Phone.PlayerKey(ply)) then return false, "unavailable" end
    if hook.Run("DuckIFruitCanCall", ply) == false then return false, "unavailable" end

    return true
end

local nextCallId = 0

local function startRinging(call)
    timer.Create(ringTimerName(call), Phone.GetSetting("calls.ringSeconds"), 1, function()
        if callOf[call.caller] == call and call.state == "ringing" then
            endCall(call, "ended", "missed")
        end
    end)
end

local function newCall(caller, callee, video)
    nextCallId = nextCallId + 1

    return {
        id = nextCallId,
        caller = caller,
        callee = callee,
        state = "ringing",
        video = video and Phone.GetSetting("calls.video"),
        muted = {},
        cam = { [caller] = "front", [callee] = "front" },
    }
end

net.Receive("IFruit_CallDial", function(_, ply)
    if not Util.Cooldown(ply, "callDial", DIAL_COOLDOWN) then return end

    local targetKey = net.ReadString()
    local wantsVideo = net.ReadBool()
    local target = Util.IsPlayerKey(targetKey) and Phone.FindPlayer(targetKey)

    if not IsValid(target) or target == ply then return refusal(ply, "unavailable") end
    if callOf[ply] then return end

    local allowed, why = canCall(ply)

    if not allowed then return refusal(ply, why) end
    if callOf[target] then return refusal(ply, "busy") end

    local targetAllowed = canCall(target)

    if not targetAllowed then return refusal(ply, "unavailable") end
    if Phone.Circles.IsBlockedBetween(Phone.PlayerKey(ply), Phone.PlayerKey(target)) then return refusal(ply, "unavailable") end

    local call = newCall(ply, target, wantsVideo)

    callOf[ply], callOf[target] = call, call

    startRinging(call)
    pushState(call)
    hook.Run("DuckIFruitCallStarted", ply, target, call.video)
end)

net.Receive("IFruit_CallReply", function(_, ply)
    local accept = net.ReadBool()
    local call = callOf[ply]

    if not call or call.callee ~= ply or call.state ~= "ringing" then return end

    if not accept then
        endCall(call, "declined", "ended")
        return
    end

    timer.Remove(ringTimerName(call))

    call.state = "active"
    call.startedAt = CurTime()

    pushState(call)
end)

net.Receive("IFruit_CallEnd", function(_, ply)
    local call = callOf[ply]

    if not call then return end

    if call.state == "ringing" then
        if call.callee == ply then
            endCall(call, "declined", "ended")
        else
            endCall(call, "ended", "missed")
        end

        return
    end

    endCall(call, "ended", "ended")
end)

net.Receive("IFruit_CallOptions", function(_, ply)
    if not Util.Cooldown(ply, "callOptions", OPTIONS_COOLDOWN) then return end

    local camera = net.ReadString()
    local muted = net.ReadBool()
    local call = callOf[ply]

    if not call or call.state ~= "active" then return end

    call.cam[ply] = CAMERAS[camera] and camera or "front"
    call.muted[ply] = muted

    pushState(call)
end)

hook.Add("PlayerCanHearPlayersVoice", "DuckIFruit.CallVoice", function(listener, talker)
    local call = callOf[talker]

    if not call or call.state ~= "active" or call.muted[talker] then return end

    if callOf[listener] == call then return true, false end
end)

hook.Add("SetupPlayerVisibility", "DuckIFruit.CallVideo", function(ply)
    local call = callOf[ply]

    if not call or call.state ~= "active" or not call.video then return end

    local partner = partnerOf(call, ply)

    if IsValid(partner) then AddOriginToPVS(partner:EyePos()) end
end)

local function endCallsOf(ply)
    local call = callOf[ply]

    if call then endCall(call, "ended", "ended") end
end

hook.Add("PlayerDisconnected", "DuckIFruit.CallDisconnect", endCallsOf)
hook.Add("PlayerDeath", "DuckIFruit.CallDeath", endCallsOf)
hook.Add("PlayerSilentDeath", "DuckIFruit.CallSilentDeath", endCallsOf)

local function refreshPoseOf(ply)
    Phone.RefreshCallPose(ply)
end

hook.Add("DuckIFruitOpened", "DuckIFruit.CallPoseOpened", refreshPoseOf)
hook.Add("DuckIFruitClosed", "DuckIFruit.CallPoseClosed", refreshPoseOf)

local function enforceLimits()
    local limit = Phone.GetSetting("calls.maxMinutes") * 60

    if limit <= 0 then return end

    for _, call in pairs(callOf) do
        if call.state == "active" and elapsed(call) > limit then
            endCall(call, "ended", "ended")
        end
    end
end

timer.Create("DuckIFruit.CallLimits", LIMIT_CHECK_SECONDS, 0, enforceLimits)
