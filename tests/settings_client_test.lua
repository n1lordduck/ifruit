local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
TEXT_ALIGN_CENTER, TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT = 1, 0, 2

local counter = Stubs.counter()
local check = counter.check

local clock = 100
math.Round = function(value, places) local scale = 10 ^ (places or 0) return math.floor(value * scale + 0.5) / scale end
CurTime = function() return clock end
FrameTime = function() return 0.016 end
surface = setmetatable({}, { __index = function() return function() end end })
input = { GetKeyName = function() return "n" end }
vgui = { GetKeyboardFocus = function() return nil end }

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

Phone.Draw = setmetatable({}, { __index = function() return function() end end })
Phone.Colors = setmetatable({}, { __index = function() return Color(0, 0, 0) end })
Phone.PhoneKeyCode = function() return 24 end
Phone.PlayerKey = function() return "1" end
Phone.WeatherInfo = nil

local counts = { photos = 7, reels = 2, cache = 4096 }
local ran = {}

Phone.ListPhotos = function() local list = {} for index = 1, counts.photos do list[index] = "p" .. index end return list end
Phone.Reel = { List = function() local list = {} for index = 1, counts.reels do list[index] = "r" .. index end return list end }
Phone.Storage = {
    FormatBytes = function(bytes) return bytes .. " B" end,
    CacheBytes = function() return counts.cache end,
    DeletePhotos = function() ran[#ran + 1] = "photos"; local n = counts.photos; counts.photos = 0; return n end,
    DeleteReels = function() ran[#ran + 1] = "reels"; local n = counts.reels; counts.reels = 0; return n end,
    ClearCache = function() ran[#ran + 1] = "cache"; counts.cache = 0; return 3 end,
}

local toasts = {}
Phone.Toast = function(_, text) toasts[#toasts + 1] = text end

for name, default in pairs({ ifruit_wallpaper = "1", ifruit_brightness = "0.7", ifruit_mapplayers = "1", ifruit_callopenmic = "1", ifruit_keepphotos = "0", ifruit_keepreels = "0", ifruit_airplane = "0", ifruit_lockwallpaper = "0", ifruit_ringtone = "1", ifruit_readreceipts = "1", ifruit_buckalerts = "1", ifruit_dnd = "0", ifruit_silent = "0", ifruit_gweatherpromo = "0", ifruit_lockmode = "none", ifruit_lockgrace = "10" }) do
    CreateConVar(name, default)
end

GetConVar = function(name) return Stubs.convars[name] end
RunConsoleCommand = function(name, value) Stubs.convars[name]:SetString(value) end

Phone.Layout = { Order = {}, Hidden = {}, Reset = function() end }
Phone.Ringtones = function() return { { id = "bell", path = "x.wav" } } end
Phone.Lock = { Mode = function() return GetConVar("ifruit_lockmode"):GetString() end, Choose = function() end }

local apps = {}
Phone.RegisterApp = function(id, def) apps[id] = def end

dofile(root .. "/lua/duck_ifruit/client/apps/cl_misc.lua")

local app = apps.settings

app.Open()

local function pressDown(times) for _ = 1, times do app.Key("down") end end

check("the first selectable row is selected, not a section header", app.Sel == 2)

app.Draw(400, 800)

app.Key("up")
check("moving up from the first row stays on it", app.Sel == 2)

pressDown(3)
check("moving down skips the section header", app.Sel == 6)

app.Key("enter")
check("ENTER flips a toggle", Stubs.convars.ifruit_mapplayers.value == "0")
app.Key("left")
check("left also flips a toggle", Stubs.convars.ifruit_mapplayers.value == "1")

app.Key("down")
check("the next toggle is reached across its header", app.Sel == 8)
app.Key("enter")
check("the call microphone toggle works", Stubs.convars.ifruit_callopenmic.value == "0")

app.Key("down")
check("the keep photos slider is next", app.Sel == 10)
app.Key("right")
check("right raises a slider by its step", tonumber(Stubs.convars.ifruit_keepphotos.value) == 10)
app.Key("right")
app.Key("right")
check("the slider keeps climbing", tonumber(Stubs.convars.ifruit_keepphotos.value) == 30)
for _ = 1, 4 do app.Key("left") end
check("a slider never goes below its minimum", tonumber(Stubs.convars.ifruit_keepphotos.value) == 0)

app.Key("down")
app.Key("right")
check("the reels slider has its own step", app.Sel == 11 and tonumber(Stubs.convars.ifruit_keepreels.value) == 5)

app.Key("down")
check("the delete photos action is next", app.Sel == 12 and app.Hints()[1][1] == "hint.settingsRun")
app.Key("enter")
check("the first ENTER on an action only asks", #ran == 0 and string.find(toasts[#toasts], "7", 1, true) ~= nil)
app.Key("enter")
check("the second ENTER runs the action", ran[1] == "photos" and toasts[#toasts] == Phone.L("settings.doneDeleted", 7))

app.Key("down")
app.Key("enter")
clock = clock + 5
app.Key("enter")
check("a late second press has to be confirmed again", #ran == 1)

clock = clock + 1
app.Key("enter")
check("the reels action runs after confirmation", ran[2] == "reels")

app.Key("down")
check("the cache action is the last selectable row", app.Sel == 14)
app.Key("enter")
check("the cache action tells how much it will clear", string.find(toasts[#toasts], "4096 B", 1, true) ~= nil)
app.Key("enter")
check("the cache action clears the cache", ran[3] == "cache" and toasts[#toasts] == Phone.L("settings.doneCache"))

app.Key("enter")
check("pressing ENTER after an action starts a new confirmation", #ran == 3)

for _ = 1, 30 do app.Key("down") end
local lastSelectable = app.Sel
app.Key("down")
check("the info lines at the end are not selectable", app.Sel == lastSelectable and lastSelectable == 27)

for _ = 1, 40 do app.Draw(400, 800) end
check("the list scrolls to keep the selection visible", app.Scroll > 0)

app.Open()
check("opening the app refreshes the storage counts", app.Counts.photos == 0 and app.Counts.reels == 0)

RealTime = RealTime or function() return 0 end
local weather = apps.weather

weather.Open()
weather.Draw(400, 800)
weather.Close()
check("the GWeather tip is remembered after it was shown once", Stubs.convars.ifruit_gweatherpromo.value == "1")

weather.Open()
weather.Draw(400, 800)
check("the tip is not drawn again", weather.PromoShown == false)

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
