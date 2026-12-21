local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
TEXT_ALIGN_CENTER, TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT = 1, 0, 2
KEY_0, KEY_PAD_0 = 1, 37

local counter = Stubs.counter()
local check = counter.check

local clock = 100
RealTime = function() return clock end

util.SHA256 = function(text) return "h:" .. text end
surface = setmetatable({}, { __index = function() return function() end end })

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

Phone.Draw = setmetatable({}, { __index = function() return function() end end })
Phone.RequestRedraw = function() end
Phone.DrawWallpaper = function() end
Phone.Sys = { Badges = function() return {} end }
Phone.Notifications = {}
Phone.Calls = { state = "idle" }

local overlays = {}
Phone.AddOverlay = function(id, provider) overlays[id] = provider end

local toasts = {}
Phone.Toast = function(_, text) toasts[#toasts + 1] = text end

for name, default in pairs({ ifruit_lockmode = "none", ifruit_lockcode = "", ifruit_lockgrace = "10" }) do
    CreateConVar(name, default)
end

GetConVar = function(name) return Stubs.convars[name] end
RunConsoleCommand = function(name, value) Stubs.convars[name]:SetString(value) end

dofile(root .. "/lua/duck_ifruit/client/cl_lock.lua")

local Lock = Phone.Lock

local function open() Stubs.hooks["DuckIFruitOpened"]["DuckIFruit.LockOnOpen"]() end
local function close() Stubs.hooks["DuckIFruitClosed"]["DuckIFruit.LockOnClose"]() end
local function pressDigits(text) for digit in text:gmatch("%d") do Lock.Key(nil, KEY_0 + tonumber(digit)) end end

open()
check("with no lock the phone opens unlocked", Phone.Locked == false and overlays.lock() == nil)

Lock.Choose("swipe")
close()
clock = clock + 60
open()
check("a swipe lock locks the phone when it was away long enough", Phone.Locked == true and overlays.lock() == Lock)
Lock.Key("down")
check("only swiping up unlocks", Phone.Locked == true)
Lock.Key("up")
check("swiping up unlocks", Phone.Locked == false)

close()
clock = clock + 3
open()
check("putting the phone away briefly keeps it unlocked", Phone.Locked == false)

Lock.Choose("pin")
check("choosing a PIN starts the setup screen", overlays.lock() == Lock and Lock.IsSetupActive())
pressDigits("12")
Lock.Key("enter")
check("a short PIN is refused", Lock.Setup.first == nil)
Lock.Back()
Lock.Back()
check("BACKSPACE erases digits", Lock.Entry == "")
pressDigits("1357")
Lock.Key("enter")
check("the first entry is kept for confirmation", Lock.Setup.first == "1357")
pressDigits("1111")
Lock.Key("enter")
check("a mismatching confirmation restarts the setup", Lock.Setup and Lock.Setup.first == nil)
pressDigits("1357")
Lock.Key("enter")
pressDigits("1357")
Lock.Key("enter")
check("a matching confirmation saves the PIN", Lock.Mode() == "pin" and not Lock.IsSetupActive())
check("the code is stored hashed", Stubs.convars.ifruit_lockcode:GetString() ~= "1357" and Lock.Matches("1357") and not Lock.Matches("1358"))

close()
clock = clock + 60
open()
check("the PIN lock locks the phone", Phone.Locked == true)
pressDigits("0000")
Lock.Key("enter")
check("a wrong PIN stays locked", Phone.Locked == true)
pressDigits("1357")
Lock.Key("enter")
check("the right PIN unlocks", Phone.Locked == false)

close()
clock = clock + 60
open()
for _ = 1, 5 do
    pressDigits("9999")
    Lock.Key("enter")
end
check("five wrong tries lock the phone out for a while", Lock.LockoutLeft() > 0)
pressDigits("1357")
Lock.Key("enter")
check("the right PIN is ignored during the lockout", Phone.Locked == true)
clock = clock + 31
pressDigits("1357")
Lock.Key("enter")
check("the lockout ends", Phone.Locked == false)

Lock.Choose("pattern")
local function draw(path)
    for _, node in ipairs(path) do
        Lock.Cursor = node
        Lock.Key("enter")
    end

    Lock.Key("enter")
end
draw({ 1, 2, 3, 6 })
draw({ 1, 2, 3, 6 })
check("a pattern can be saved", Lock.Mode() == "pattern")

close()
clock = clock + 60
open()
draw({ 1, 4, 7, 8 })
check("a wrong pattern stays locked", Phone.Locked == true)
draw({ 1, 2, 3, 6 })
check("the right pattern unlocks", Phone.Locked == false)

Lock.Choose("none")
close()
clock = clock + 60
open()
check("removing the lock opens straight away", Phone.Locked == false)

Lock.Choose("swipe")
close()
clock = clock + 60
Phone.Calls.state = "incoming"
open()
check("an incoming call is never hidden behind the lock", Phone.Locked == false)

Lock.Choose("pin")
pressDigits("1357")
Lock.Key("enter")
pressDigits("1357")
Lock.Key("enter")
Phone.Calls.state = "idle"
close()
clock = clock + 60
open()
check("the PIN lock is back before the call test", Phone.Locked == true)
close()
Phone.Calls.state = "incoming"
open()
check("opening the phone during a call does not drop the lock", Phone.Locked == true)
check("the call screen is reachable without the code", overlays.lock() == nil)
Phone.Calls.state = "idle"
check("the lock screen returns when the call ends", overlays.lock() == Lock)

Lock.Choose("swipe")
clock = clock + 60
close()
open()
check("the swipe lock is back before the slide test", Phone.Locked == true)
Phone.IsOpen = true
Lock.Key("up", 0)
check("sliding up unlocks the phone", Phone.Locked == false)
check("the lock screen stays on screen while it slides away", overlays.lock() == Lock and Lock.Unlocking())
local pushed = 0
cam = { PushModelMatrix = function() pushed = pushed + 1 end, PopModelMatrix = function() end }
Matrix = function() return { Translate = function() end } end
Vector = Vector or function() return {} end
Phone.CallApp = function() end
Phone.DrawStatusBar = function() end
Phone.Home = {}
Phone.DrawLockWallpaper = function() end
Lock.Draw(400, 800)
check("the slide draws the lock screen moved up", pushed == 1)
Lock.Key("up", 0)
check("keys are ignored while it slides", Phone.Locked == false)
clock = clock + 1
check("the lock screen is gone once the slide ends", overlays.lock() == nil and not Lock.Unlocking())
Phone.IsOpen = false

counter.finish()
