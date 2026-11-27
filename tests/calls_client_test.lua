local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
TEXT_ALIGN_CENTER, TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT = 1, 0, 2
KEY_M, KEY_C = 13, 3

local counter = Stubs.counter()
local check = counter.check

local clock = 100
RealTime = function() return clock end
IsValid = function(o) return type(o) == "table" and o.valid ~= false end

render = { PushRenderTarget = function() end, PopRenderTarget = function() end, Clear = function() end, RenderView = function() end }
surface = setmetatable({ PlaySound = function(sound) Stubs.played = Stubs.played or {}; Stubs.played[#Stubs.played + 1] = sound end }, { __index = function() return function() end end })
draw = { NoTexture = function() end }
GetRenderTarget = function() return { GetName = function() return "rt" end } end
local materials = {}
CreateMaterial = function(name, _, params) materials[name] = params return {} end
render.SetWriteDepthToDestAlpha = function() end
input = { GetKeyName = function() return "n" end }

local micCalls = {}
permissions = { EnableVoiceChat = function(on) micCalls[#micCalls + 1] = on end }

local ringTimers = {}
timer.Create = function(id, _, _, fn) ringTimers[id] = fn end
timer.Remove = function(id) ringTimers[id] = nil end

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

Phone.Colors = { dark = setmetatable({}, { __index = function() return Color(0, 0, 0) end }) }
Phone.Draw = setmetatable({}, { __index = function() return function() end end })
Phone.Avatars = { Draw = function() end }
Phone.PlayerKey = function(ply) return ply.key end
Phone.PhoneKeyCode = function() return 24 end
Phone.IsOpen = false
Phone.Anim = 1

local toasts, opened, wentHome = {}, {}, 0
Phone.Sys = { Get = function() return false end }
Phone.ClearNotificationsOf = function(app) Stubs.cleared = Stubs.cleared or {}; Stubs.cleared[#Stubs.cleared + 1] = app end
Phone.RingSound = function() return "ring.wav" end
Phone.PlayAlert = function(sound) Stubs.played = Stubs.played or {}; Stubs.played[#Stubs.played + 1] = sound end
Phone.PushNotification = function(_, title, text) toasts[#toasts + 1] = text end
Phone.Toast = function(title, text) toasts[#toasts + 1] = text end
Phone.OpenApp = function(id) opened[#opened + 1] = id end
Phone.GoHome = function() wentHome = wentHome + 1 end

local app
Phone.RegisterApp = function(id, def) app = def; app.Id = id end

CreateConVar("ifruit_callopenmic", "1")
CreateConVar("ifruit_callvideofps", "15")
GetConVar = function(name) return Stubs.convars[name] end

dofile(root .. "/lua/duck_ifruit/client/apps/cl_call.lua")
local Calls = Phone.Calls

local bob = { valid = true, key = "76561198000000002", Nick = function() return "Bob" end, IsDormant = function() return false end }

local function deliver(state, reason, partner, video, partnerMuted, partnerCam, elapsed)
    Stubs.deliver("IFruit_CallState", nil, state, reason or "", partner or bob, video == true, partnerMuted == true, partnerCam or "front", elapsed or 0)
end

local function lastSent()
    return Stubs.toServer[#Stubs.toServer]
end

check("the video view ignores the depth stored in the alpha channel", materials.IFruitCallViewMat ~= nil and materials.IFruitCallViewMat["$vertexalpha"] == nil)
check("the call app is hidden when there is no call", app.Hidden() == true and app.Badge() == 0)

deliver("incoming", "", bob, false)

check("an incoming call starts the ringtone", ringTimers["IFruit.Ring"] ~= nil and Stubs.played[1] ~= nil)
check("an incoming call shows who is calling and which key answers", string.find(toasts[#toasts], "Bob", 1, true) ~= nil and string.find(toasts[#toasts], "N", 1, true) ~= nil)
check("the app shows a badge while a call is incoming", app.Badge() == 1 and app.Hidden() == false)
check("a closed phone is not opened by the call", #opened == 0)

Phone.IsOpen = true
deliver("incoming", "", bob, false)
check("an open phone is not re-opened for the same state", #opened == 0)

app.Key("enter")
check("enter answers", lastSent().name == "IFruit_CallReply" and lastSent().values[1] == true)

deliver("active", "", bob, true, false, "front", 12)

check("answering stops the ringtone", ringTimers["IFruit.Ring"] == nil)
check("the open phone jumps to the call", opened[#opened] == "call")
check("an active call opens the microphone", micCalls[#micCalls] == true)

check("with the phone open the pose is the normal hold whichever camera is used", Calls.Pose() == nil)
Phone.IsOpen = false
check("with the phone closed the call is held at the ear", Calls.Pose() == "ear")
Phone.IsOpen = true

clock = clock + 75
check("the timer counts from the server's elapsed time", Calls.state == "active" and math.floor(clock - Calls.startedAt) == 87)

app.Key(nil, KEY_M)
check("M mutes and closes the microphone", Calls.muted == true and micCalls[#micCalls] == false)
check("muting is sent to the server", lastSent().name == "IFruit_CallOptions" and lastSent().values[2] == true)

app.Key(nil, KEY_M)
check("M again unmutes and reopens the microphone", Calls.muted == false and micCalls[#micCalls] == true)

app.Key(nil, KEY_C)
check("C switches the camera in a video call", Calls.cam == "back" and lastSent().values[1] == "back")
app.Key(nil, KEY_C)
check("C switches back", Calls.cam == "front")

local hints = app.Hints()
check("a video call offers camera, mute and hang up", #hints == 3 and hints[2][1] == "hint.callCamera")

check("backspace hangs up and is consumed", app.Back() == true and lastSent().name == "IFruit_CallEnd")

app.Key("enter")
check("enter does nothing once the call is active", lastSent().name == "IFruit_CallEnd")

Phone.Current = app
deliver("idle", "ended")

check("the end of a call announces it", string.find(toasts[#toasts], "Call ended", 1, true) ~= nil)
check("the app leaves for the home screen", wentHome == 1)
check("the microphone is closed after the call", micCalls[#micCalls] == false)
check("the app hides again", app.Hidden() == true and Calls.Pose() == nil)
Phone.Current = nil

deliver("incoming", "", bob, false)
deliver("idle", "missed")
check("a missed call names the caller", string.find(toasts[#toasts], "Missed call from Bob", 1, true) ~= nil)
check("a missed call stops the ringtone", ringTimers["IFruit.Ring"] == nil)

deliver("active", "", bob, false, false, "front", 0)
check("a voice call has no camera key", #app.Hints() == 2)
app.Key(nil, KEY_C)
check("the camera key is ignored in a voice call", Calls.cam == "front")
check("a voice call with the phone open has no special pose", Calls.Pose() == nil)
deliver("idle", "ended")

deliver("idle", "busy")
check("a refused call explains why", string.find(toasts[#toasts], "Line busy", 1, true) ~= nil)

Calls.Dial(bob, true)
check("dialing sends the key and the video flag", lastSent().name == "IFruit_CallDial" and lastSent().values[1] == bob.key and lastSent().values[2] == true)

deliver("ringing", "", bob, true)
check("an outgoing call rings without a ringtone", ringTimers["IFruit.Ring"] == nil and app.Hints()[1][1] == "hint.callCancel")
local sentBefore = #Stubs.toServer
Calls.Dial(bob, false)
check("a second dial while ringing is ignored", #Stubs.toServer == sentBefore)
deliver("idle", "declined")
check("a declined call is announced", string.find(toasts[#toasts], "declined", 1, true) ~= nil)

check("the incoming call notification is removed when the call ends", Stubs.cleared and Stubs.cleared[#Stubs.cleared] == "call")

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
