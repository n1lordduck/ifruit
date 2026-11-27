local Phone = DuckIFruit
local D = Phone.Draw
local T = Phone.Colors.dark

local VIDEO_W, VIDEO_H = 256, 512
local VIDEO_FOV = 62
local FRONT_CAMERA_OFFSET = 0.8
local RING_SECONDS = 3
local RING_TIMER = "IFruit.Ring"

local GREEN = Color(46, 190, 110)
local RED = Color(235, 70, 70)

local Calls = Phone.Calls or {}

Phone.Calls = Calls

Calls.state = Calls.state or "idle"
Calls.cam = Calls.cam or "front"
Calls.muted = Calls.muted or false

local Call = {
    Name = "app.call",
    Order = 2.5,
    FullScreen = true,
    Color = GREEN,
}

local viewTarget = GetRenderTarget("IFruitCallView", VIDEO_W, VIDEO_H)

local viewMaterial = CreateMaterial("IFruitCallViewMat", "UnlitGeneric", {
    ["$basetexture"] = viewTarget:GetName(),
    ["$vertexcolor"] = 1,
})

local micOn = false
local nextViewRender = 0
local openMicConVar
local videoFpsConVar

local function partnerName()
    if IsValid(Calls.partner) then return Phone.Nick(Calls.partner) end

    return Calls.lastPartnerName or "?"
end

local function elapsedText()
    local seconds = math.max(0, math.floor(RealTime() - (Calls.startedAt or RealTime())))

    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function sendOptions()
    net.Start("IFruit_CallOptions")
    net.WriteString(Calls.cam)
    net.WriteBool(Calls.muted)
    net.SendToServer()
end

---@param ply Player
---@param video boolean
function Calls.Dial(ply, video)
    if Calls.state ~= "idle" or not IsValid(ply) then return end

    if Phone.Sys.Get("airplane") then
        Phone.Toast(Phone.L("app.call"), Phone.L("call.airplane"))
        return
    end

    net.Start("IFruit_CallDial")
    net.WriteString(Phone.PlayerKey(ply))
    net.WriteBool(video == true)
    net.SendToServer()
end

function Calls.Answer()
    if Calls.state ~= "incoming" then return end

    net.Start("IFruit_CallReply")
    net.WriteBool(true)
    net.SendToServer()
end

function Calls.HangUp()
    if Calls.state == "idle" then return end

    net.Start("IFruit_CallEnd")
    net.SendToServer()
end

---@return string|nil pose "ear" while the phone is away, nil when it is open: the phone is held the same way whichever camera is in use
function Calls.Pose()
    if Calls.state ~= "active" or Phone.IsOpen then return nil end

    return "ear"
end

local function updateMicrophone()
    openMicConVar = openMicConVar or GetConVar("ifruit_callopenmic")

    local wanted = Calls.state == "active" and not Calls.muted and openMicConVar:GetBool()

    if wanted == micOn then return end

    micOn = wanted

    if permissions and permissions.EnableVoiceChat then
        permissions.EnableVoiceChat(wanted)
    end
end

local function stopRinging()
    timer.Remove(RING_TIMER)
end

local function startRinging()
    stopRinging()
    Phone.PlayAlert(Phone.RingSound())
    timer.Create(RING_TIMER, RING_SECONDS, 0, function() Phone.PlayAlert(Phone.RingSound()) end)
end

local ENDED_TEXTS = {
    ended = "call.ended",
    declined = "call.declined",
    busy = "call.busy",
    unavailable = "call.unavailable",
    disabled = "call.disabled",
    airplane = "call.airplane",
}

local function announceEnd(reason)
    if reason == "missed" then
        Phone.PushNotification("phone", Phone.L("app.call"), Phone.L("call.missed", partnerName()))
        return
    end

    local key = ENDED_TEXTS[reason]

    if key then Phone.Toast(Phone.L("app.call"), Phone.L(key)) end
end

local function endLocalCall(reason)
    local wasIdle = Calls.state == "idle"

    if not wasIdle then
        hook.Run("DuckIFruitCallLog", "ended", reason, Calls.partner, Calls.lastPartnerName, Calls.video)
    end

    stopRinging()
    Phone.ClearNotificationsOf("call")

    Calls.state = "idle"
    Calls.muted = false
    Calls.cam = "front"
    Calls.viewReady = false

    updateMicrophone()

    if not wasIdle or reason ~= "" then announceEnd(reason) end

    if Phone.Current == Call then Phone.GoHome() end
end

local function enterState(state)
    if state == "incoming" then
        startRinging()
        Phone.PushNotification("call", Phone.L("app.call"), Phone.L("call.ringToast", partnerName(), string.upper(input.GetKeyName(Phone.PhoneKeyCode()) or "?")))
    elseif state == "active" then
        stopRinging()
        Phone.ClearNotificationsOf("call")
    end

    if Phone.IsOpen then Phone.OpenApp("call") end
end

local function applyState(state, reason, partner, video, partnerMuted, partnerCam, elapsed)
    if state == "idle" then
        endLocalCall(reason)
        return
    end

    local previous = Calls.state

    if IsValid(partner) then
        Calls.partner = partner
        Calls.lastPartnerName = Phone.Nick(partner)
    end

    Calls.video = video
    Calls.partnerMuted = partnerMuted
    Calls.partnerCam = partnerCam
    Calls.state = state

    if state == "active" and previous ~= "active" then
        Calls.startedAt = RealTime() - elapsed
    end

    if previous == "idle" then
        Calls.cam = "front"
        Calls.muted = false
    end

    updateMicrophone()

    if state ~= previous then
        hook.Run("DuckIFruitCallLog", state, reason, partner, Calls.lastPartnerName, video)
        enterState(state)
    end
end

net.Receive("IFruit_CallState", function()
    local state = net.ReadString()
    local reason = net.ReadString()
    local partner = net.ReadEntity()
    local video = net.ReadBool()
    local partnerMuted = net.ReadBool()
    local partnerCam = net.ReadString()
    local elapsed = net.ReadFloat()

    applyState(state, reason, partner, video, partnerMuted, partnerCam, elapsed)
end)

local function frontCameraView(partner)
    local frame = Phone.Hold.FrameFor(partner)
    local origin = frame.P + frame.n * FRONT_CAMERA_OFFSET

    return origin, (partner:EyePos() - origin):Angle()
end

local function partnerCameraView(partner, mode)
    if mode == "back" then return partner:EyePos(), partner:EyeAngles() end

    return frontCameraView(partner)
end

local function videoRate()
    videoFpsConVar = videoFpsConVar or GetConVar("ifruit_callvideofps")

    return math.max(1, videoFpsConVar:GetFloat())
end

local function videoVisible()
    return Calls.state == "active" and Calls.video and Phone.IsOpen and Phone.Current == Call and Phone.Anim > 0.5
end

local function renderPartnerView()
    local partner = Calls.partner

    if not IsValid(partner) or partner:IsDormant() then
        Calls.viewReady = false
        return
    end

    local origin, angles = partnerCameraView(partner, Calls.partnerCam)

    render.PushRenderTarget(viewTarget)
    render.Clear(0, 0, 0, 255, true, true)

    render.SetWriteDepthToDestAlpha(false)

    render.RenderView({
        origin = origin,
        angles = angles,
        x = 0,
        y = 0,
        w = VIDEO_W,
        h = VIDEO_H,
        fov = VIDEO_FOV,
        aspectratio = VIDEO_W / VIDEO_H,
        drawviewmodel = false,
        drawhud = false,
        dopostprocess = false,
    })

    render.SetWriteDepthToDestAlpha(true)
    render.PopRenderTarget()

    Calls.viewReady = true
end

hook.Add("PreRender", "DuckIFruit.CallVideo", function()
    if not videoVisible() then return end

    local now = RealTime()

    if now < nextViewRender then return end

    nextViewRender = now + 1 / videoRate()

    renderPartnerView()
end)

hook.Add("DuckIFruitOpened", "DuckIFruit.CallOpen", function()
    if Calls.state ~= "idle" then Phone.OpenApp("call") end
end)

function Call.Hidden()
    return Calls.state == "idle"
end

function Call.Badge()
    return Calls.state == "incoming" and 1 or 0
end

local function drawBackground(w, h)
    D.VGradient(0, 0, w, h, Color(16, 44, 36), Color(8, 14, 20), 40)
end

local function statusText()
    if Calls.state == "incoming" then
        return Phone.L(Calls.video and "call.incomingVideo" or "call.incoming")
    end

    if Calls.state == "ringing" then
        return Phone.L(Calls.video and "call.callingVideo" or "call.calling")
    end

    return elapsedText() .. "  -  " .. Phone.L(Calls.video and "call.video" or "call.voice")
end

local function drawVoiceScreen(w, h)
    drawBackground(w, h)

    local partner = Calls.partner
    local key = IsValid(partner) and Phone.PlayerKey(partner) or "0"

    Phone.Avatars.Draw(key, w / 2, 250, 78, partnerName(), Color(16, 44, 36))
    D.Text(partnerName(), "IFruit_30B", w / 2, 360, T.text, TEXT_ALIGN_CENTER)
    D.Text(statusText(), "IFruit_18B", w / 2, 410, Color(255, 255, 255, 190), TEXT_ALIGN_CENTER)

    if Calls.muted then
        D.Round(w / 2 - 70, 470, 140, 38, 19, Color(255, 255, 255, 30))
        D.Text(Phone.L("call.muted"), "IFruit_15B", w / 2, 480, RED, TEXT_ALIGN_CENTER)
    end

    if Calls.partnerMuted and Calls.state == "active" then
        D.Text(Phone.L("call.partnerMuted"), "IFruit_13", w / 2, 530, Color(255, 255, 255, 140), TEXT_ALIGN_CENTER)
    end
end

local function drawVideoScreen(w, h)
    D.Rect(0, 0, w, h, Color(0, 0, 0))

    if Calls.viewReady then
        surface.SetMaterial(viewMaterial)
        surface.SetDrawColor(255, 255, 255, 255)
        surface.DrawTexturedRect(0, 0, w, h)
        draw.NoTexture()
    else
        D.Text(Phone.L("call.noSignal"), "IFruit_18B", w / 2, h / 2 - 10, Color(255, 255, 255, 170), TEXT_ALIGN_CENTER)
    end

    D.Rect(0, 0, w, 90, Color(0, 0, 0, 110))
    D.Text(partnerName(), "IFruit_22B", 20, 18, T.text)
    D.Text(elapsedText(), "IFruit_15", 20, 52, Color(255, 255, 255, 190))
    D.Text(Phone.L(Calls.partnerCam == "back" and "call.camBack" or "call.camFront"), "IFruit_13", w - 20, 22, Color(255, 255, 255, 190), TEXT_ALIGN_RIGHT)

    if Calls.muted then
        D.Round(w - 120, 48, 100, 30, 15, Color(0, 0, 0, 150))
        D.Text(Phone.L("call.muted"), "IFruit_13", w - 70, 55, RED, TEXT_ALIGN_CENTER)
    end
end

function Call.Draw(w, h)
    if Calls.state == "active" and Calls.video then
        drawVideoScreen(w, h)
    else
        drawVoiceScreen(w, h)
    end
end

function Call.Hints()
    if Calls.state == "incoming" then
        return { { "hint.callAnswer", "ENTER" }, { "hint.callDecline", "BACKSPACE" } }
    end

    if Calls.state == "ringing" then
        return { { "hint.callCancel", "BACKSPACE" } }
    end

    local hints = { { "hint.callMute", "M" }, { "hint.callHangUp", "BACKSPACE" } }

    if Calls.video then table.insert(hints, 2, { "hint.callCamera", "C" }) end

    return hints
end

local function toggleMute()
    Calls.muted = not Calls.muted

    updateMicrophone()
    sendOptions()
end

local function switchCamera()
    Calls.cam = Calls.cam == "front" and "back" or "front"

    sendOptions()
end

function Call.Key(name, key)
    if name == "enter" then Calls.Answer() end

    if Calls.state ~= "active" then return end

    if key == KEY_M then toggleMute() end
    if key == KEY_C and Calls.video then switchCamera() end
end

function Call.Back()
    if Calls.state == "idle" then return false end

    Calls.HangUp()

    return true
end

Phone.RegisterApp("call", Call)

concommand.Add("ifruit_answer", function() Calls.Answer() end, nil, "Answers an incoming iFruit call")
concommand.Add("ifruit_hangup", function() Calls.HangUp() end, nil, "Hangs up, declines or cancels an iFruit call")
