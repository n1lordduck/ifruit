local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true

local counter = Stubs.counter()
local check = counter.check

KEY_N = 24
table.Count = function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_PAD_ENTER, KEY_BACKSPACE = 1, 2, 3, 4, 5, 6, 7

local keyNames = { n = 24 }
input = {
    GetKeyCode = function(name) return keyNames[string.lower(name)] end,
    GetKeyName = function(code) return code == 24 and "n" or nil end,
}

local focus = { GetClassName = function() return "TextEntry" end, GetName = function() return "DTextEntry" end, valid = true }
local focused = nil
vgui = { GetKeyboardFocus = function() return focused end }
gui = { IsGameUIVisible = function() return false end }

local ply = Stubs.makePlayer("Local", "76561198000000009")
function ply:Alive() return true end
function ply:InVehicle() return false end
function ply:GetObserverMode() return 0 end
function ply:GetNWBool() return false end
function ply:IsTyping() return false end
LocalPlayer = function() return ply end

hook.GetTable = function() return { Think = { ["DuckIFruit.Keys"] = function() end } } end

DuckIFruit = {}
local Phone = DuckIFruit
Phone.Apps = { a = {}, b = {} }
Phone.CanOpen = function() return true end
Phone.IsOpen = false
Phone.Version, Phone.APIVersion, Phone.IsReady = "9.9.9", 1, true
Phone.LoadErrors = { "client/cl_broken.lua: boom" }

local printed = {}
function Phone:Print(text) printed[#printed + 1] = text end

CreateConVar("ifruit_key", "24")
GetConVar = function(name) return Stubs.convars[name] end

dofile(root .. "/lua/duck_ifruit/client/cl_input.lua")

check("a numeric key code is used as it is", Phone.PhoneKeyCode() == 24)

Stubs.convars.ifruit_key.value = "n"
check("a key name typed in the console is understood", Phone.PhoneKeyCode() == 24)

Stubs.convars.ifruit_key.value = "nonsense"
check("an unknown or empty key falls back to N instead of leaving the phone without a key", Phone.PhoneKeyCode() == 24)

Stubs.convars.ifruit_key.value = "24"
dofile(root .. "/lua/duck_ifruit/client/cl_doctor.lua")
Stubs.commands.ifruit_doctor()

local text = table.concat(printed, "\n")

check("the report shows the version", string.find(text, "version 9.9.9", 1, true) ~= nil)
check("the report lists files that failed to load", string.find(text, "cl_broken.lua: boom", 1, true) ~= nil)
check("the report shows the phone key", string.find(text, "code 24 (n)", 1, true) ~= nil)
check("the report says the key hook is registered", string.find(text, "key hook registered: yes", 1, true) ~= nil)
check("the report says the phone can open", string.find(text, "can open right now: yes", 1, true) ~= nil)

printed = {}
focused = focus
Stubs.commands.ifruit_doctor()

check("the report names the panel that holds keyboard focus", string.find(table.concat(printed, "\n"), "TextEntry (DTextEntry)", 1, true) ~= nil)

-- hand report

CreateConVar("ifruit_gripstyle", "1")
CreateConVar("ifruit_gripcurl", "1")
CreateConVar("ifruit_size", "0.0105")
CreateConVar("ifruit_hold", "13 6 -14")

Phone.Hold = {
    Anchor = function() return { x = 0, y = 0, z = 64 } end,
    YawFrame = function() return { x = 1, y = 0, z = 0 }, { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 } end,
    ExtraBehind = function() return 42 end,
    HandRatio = function() return 1.06 end,
    HasBigHands = function() return false end,
}

local pending
local realSimple = timer.Simple
timer.Simple = function(_, fn) pending = fn end

printed = {}
Phone.IsOpen = false
Stubs.commands.ifruit_handinfo()
check("the hand report asks to open the phone first", string.find(table.concat(printed, "\n"), "open the phone first", 1, true) ~= nil)

printed = {}
Phone.IsOpen = true
Stubs.commands.ifruit_handinfo()
check("the hand report asks the arm code to capture the next frame", Phone.Hold.CaptureTips == true)

function ply:GetModel() return "models/killy.mdl" end
ply.IFruitFrame = { P = { x = 13, y = -6, z = 50 } }
ply.IFruitAnchorBone = 7
ply.IFruitTips = {
    { name = "index", x = -120, y = 40, z = 12, overlaps = true },
    { name = "thumb", x = 200, y = -380, z = -30, overlaps = false },
}
pending()

local handText = table.concat(printed, "\n")

check("the hand report places the phone relative to the head", string.find(handText, "13.0 in front, 6.0 to the right and -14.0 up from the head bone", 1, true) ~= nil)
check("the hand report shows how far the hand was pushed back", string.find(handText, "pushed back 42 px", 1, true) ~= nil)
check("the hand report lists the hand ratio", string.find(handText, "hand ratio 1.06", 1, true) ~= nil)
check("the hand report flags a tip over the screen", string.find(handText, "index", 1, true) ~= nil and string.find(handText, "OVER THE SCREEN", 1, true) ~= nil)
check("the hand report lists a tip that is fine", string.find(handText, "thumb", 1, true) ~= nil and string.find(handText, "ok", 1, true) ~= nil)

timer.Simple = realSimple

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
