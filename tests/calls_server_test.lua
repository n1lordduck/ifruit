local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

local counter = Stubs.counter()
local check = counter.check

NULL = { valid = false }
IsValid = function(o) return type(o) == "table" and o.valid ~= false end

local pvsAdded = {}
AddOriginToPVS = function(position) pvsAdded[#pvsAdded + 1] = position end

DuckIFruit = {}

for _, path in ipairs({
    "shared/sh_framework.lua", "shared/sh_config.lua", "shared/sh_settings.lua",
    "server/sv_util.lua", "server/sv_settings.lua", "server/sv_moderation.lua", "server/sv_state.lua", "server/sv_system.lua", "server/sv_status.lua", "server/sv_calls.lua",
}) do
    Stubs.load(root, path)
end

local Phone = DuckIFruit

local function decorate(ply)
    ply.nw = {}
    function ply:SetNWBool(name, value) self.nw[name] = value end
    function ply:GetNWBool(name) return self.nw[name] == true end
    function ply:SetNWString(name, value) self.nw[name] = value end
    function ply:GetNWString(name) return self.nw[name] or "" end
    function ply:Alive() return true end
    function ply:EyePos() return { x = 1, y = 2, z = 3, owner = self.name } end
    return ply
end

local alice = decorate(Stubs.makePlayer("Alice", "76561198000000001"))
local bob = decorate(Stubs.makePlayer("Bob", "76561198000000002"))
local carol = decorate(Stubs.makePlayer("Carol", "76561198000000003"))

local advance = Stubs.advance

local function lastState(ply)
    local message = Stubs.lastTo(ply, "IFruit_CallState")

    if not message then return nil end

    local v = message.values

    return { state = v[1], reason = v[2], partner = v[3], video = v[4], partnerMuted = v[5], partnerCam = v[6], elapsed = v[7] }
end

local function dial(from, to, video)
    advance(3)
    Stubs.deliver("IFruit_CallDial", from, to.key, video == true)
end

local function reply(ply, accept) Stubs.deliver("IFruit_CallReply", ply, accept) end
local function hangUp(ply) Stubs.deliver("IFruit_CallEnd", ply) end
local function options(ply, camera, muted) advance(1); Stubs.deliver("IFruit_CallOptions", ply, camera, muted) end

local function voiceHook(listener, talker) return Stubs.hooks.PlayerCanHearPlayersVoice["DuckIFruit.CallVoice"](listener, talker) end

dial(alice, bob, false)

check("the caller sees the call ringing", lastState(alice).state == "ringing" and lastState(alice).partner == bob)
check("the person called sees an incoming call", lastState(bob).state == "incoming" and lastState(bob).partner == alice)
check("nobody can hear anybody before the call is answered", voiceHook(bob, alice) == nil and voiceHook(alice, bob) == nil)

reply(bob, true)

check("answering makes the call active for both", lastState(alice).state == "active" and lastState(bob).state == "active")
check("both players are flagged as in a call", alice:GetNWBool("IFruitInCall") and bob:GetNWBool("IFruitInCall"))
check("with the phone closed both hold it at the ear", alice:GetNWString("IFruitCallPose") == "ear" and bob:GetNWString("IFruitCallPose") == "ear")

local hearsAlice, threeD = voiceHook(bob, alice)
check("the other side hears the voice at any distance", hearsAlice == true)
check("the call voice is 2D like a phone", threeD == false)
check("both directions work", voiceHook(alice, bob) == true)
check("a third player does not hear the call", voiceHook(carol, alice) == nil and voiceHook(alice, carol) == nil)

options(alice, "back", true)
check("a muted caller is not heard", voiceHook(bob, alice) == nil)
check("the muted player still hears the other side", voiceHook(alice, bob) == true)
check("the other side is told about the mute and the camera", lastState(bob).partnerMuted == true and lastState(bob).partnerCam == "back")

options(alice, "sideways", false)
check("an unknown camera falls back to front", lastState(bob).partnerCam == "front" and voiceHook(bob, alice) == true)

dial(carol, bob, false)
check("calling someone who is busy is refused", lastState(carol).state == "idle" and lastState(carol).reason == "busy")

hangUp(alice)
check("hanging up ends the call for both", lastState(alice).state == "idle" and lastState(bob).state == "idle")
check("nobody is flagged as in a call afterwards", not alice:GetNWBool("IFruitInCall") and not bob:GetNWBool("IFruitInCall"))
check("the voice route is gone", voiceHook(bob, alice) == nil)

dial(alice, bob, false)
reply(bob, false)
check("declining tells the caller", lastState(alice).state == "idle" and lastState(alice).reason == "declined")

dial(alice, bob, false)
Stubs.timers["DuckIFruit.CallRing.3"]()
check("an unanswered call is missed for the person called", lastState(bob).reason == "missed" and lastState(alice).state == "idle")

dial(alice, bob, false)
hangUp(alice)
check("cancelling a ringing call is a missed call for the other side", lastState(bob).reason == "missed")

dial(alice, bob, true)
reply(bob, true)
check("video calls are marked as video", lastState(alice).video == true)

pvsAdded = {}
Stubs.hooks.SetupPlayerVisibility["DuckIFruit.CallVideo"](alice)
check("a video call adds the other player to the caller's visibility", #pvsAdded == 1 and pvsAdded[1].owner == "Bob")

bob.nw.IFruitOpen = true
Stubs.hooks.DuckIFruitOpened["DuckIFruit.CallPoseOpened"](bob)
options(bob, "back", false)
check("with the phone open the phone is held normally, whichever camera is in use", bob:GetNWString("IFruitCallPose") == "")

alice.nw.IFruitOpen = false
Stubs.hooks.PlayerDisconnected["DuckIFruit.CallDisconnect"](bob)
check("a disconnect ends the call", lastState(alice).state == "idle")

Phone.SetSetting("calls.video", false)
dial(alice, bob, true)
reply(bob, true)
check("video is dropped when the server disables it", lastState(alice).video == false)
pvsAdded = {}
Stubs.hooks.SetupPlayerVisibility["DuckIFruit.CallVideo"](alice)
check("a voice only call adds nothing to the visibility", #pvsAdded == 0)
hangUp(alice)
Phone.ResetSetting("calls.video")

Phone.SetSetting("calls.enabled", false)
dial(alice, bob, false)
check("calls can be turned off by the operator", lastState(alice).reason == "disabled")
Phone.ResetSetting("calls.enabled")

Phone.SetSetting("calls.maxMinutes", 1)
dial(alice, bob, false)
reply(bob, true)
advance(61)
Stubs.timers["DuckIFruit.CallLimits"]()
check("a call longer than the limit is ended", lastState(alice).state == "idle")
Phone.ResetSetting("calls.maxMinutes")

dial(alice, alice, false)
check("nobody can call themselves", lastState(alice).reason == "unavailable")


advance(1)
Stubs.deliver("IFruit_Airplane", carol, true)
dial(alice, carol, false)
check("nobody can call a phone in airplane mode", lastState(alice).reason == "unavailable")

dial(carol, alice, false)
check("a phone in airplane mode cannot call", lastState(carol).reason == "airplane")

advance(1)
Stubs.deliver("IFruit_Airplane", carol, false)
dial(carol, alice, false)
check("turning airplane mode off allows calls again", lastState(carol).state == "ringing")
hangUp(carol)

dial(alice, bob, false)
reply(bob, true)
advance(1)
Stubs.deliver("IFruit_Airplane", bob, true)
check("airplane mode ends the call in progress", lastState(alice).state == "idle")
advance(1)
Stubs.deliver("IFruit_Airplane", bob, false)

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
