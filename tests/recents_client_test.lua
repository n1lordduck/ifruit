local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
TEXT_ALIGN_CENTER, TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT = 1, 0, 2
KEY_V, KEY_D, KEY_C = 22, 14, 3

local counter = Stubs.counter()
local check = counter.check

local clock = 100
RealTime = function() return clock end
IsValid = function(o) return type(o) == "table" and o.valid ~= false end

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

Phone.Colors = { dark = setmetatable({}, { __index = function() return Color(0, 0, 0) end }) }
Phone.Draw = setmetatable({}, { __index = function() return function() end end })
Phone.Avatars = { Draw = function() end }
Phone.PlayerKey = function(ply) return ply.key end

local toasts, dialed = {}, {}
Phone.Toast = function(_, text) toasts[#toasts + 1] = text end
Phone.Calls = { Dial = function(ply, video) dialed[#dialed + 1] = { ply = ply, video = video } end }

local online = {}
Phone.FindPlayer = function(key) return online[key] end

local app
Phone.RegisterApp = function(id, def) app = def; app.Id = id end

dofile(root .. "/lua/duck_ifruit/client/cl_helpers.lua")
dofile(root .. "/lua/duck_ifruit/client/apps/cl_recents.lua")

local bob = { valid = true, key = "76561198000000002" }
online[bob.key] = bob

local function log(state, reason, video) Phone.CallLog.Update(state, reason, bob, "Bob", video == true) end

log("incoming")
log("ended", "missed")
check("an unanswered incoming call is logged as missed", app.Log[1].dir == "missed" and Phone.CallLog.Unseen() == 1)

log("incoming")
log("ended", "ended")
check("a call the user declined is logged as declined", app.Log[1].dir == "declined" and Phone.CallLog.Unseen() == 1)

log("ringing")
clock = clock + 5
log("active", "", true)
clock = clock + 65
log("ended", "ended")
check("an answered outgoing call keeps its length and kind", app.Log[1].dir == "out" and app.Log[1].duration == 65 and app.Log[1].video == true)

log("ringing")
log("ended", "declined")
check("an outgoing call nobody answered has no duration", app.Log[1].dir == "out" and app.Log[1].duration == 0)

app.Open()
check("opening the app clears the missed badge", Phone.CallLog.Unseen() == 0)

app.Sel = 1
app.Key("enter")
check("ENTER calls the person back by voice", dialed[1] and dialed[1].ply == bob and dialed[1].video == false)
app.Key(nil, KEY_V)
check("V calls back with video", dialed[2] and dialed[2].video == true)

online[bob.key] = nil
app.Key("enter")
check("calling back someone who left is refused", #dialed == 2)

local before = #app.Log
app.Key(nil, KEY_D)
check("D deletes the selected entry", #app.Log == before - 1)

app.Key(nil, KEY_C)
check("clearing needs a confirmation", #app.Log == before - 1)
app.Key(nil, KEY_C)
check("the second press clears the history", #app.Log == 0)

counter.finish()
