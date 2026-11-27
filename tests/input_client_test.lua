local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

local failures = 0
local function check(label, condition)
    print((condition and "ok   " or "FAIL ") .. label)
    if not condition then failures = failures + 1 end
end

KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_PAD_ENTER, KEY_BACKSPACE, KEY_B, KEY_C = 1, 2, 3, 4, 5, 6, 7, 8, 9

local clock = 100
RealTime = function() return clock end
local function tick(seconds) clock = clock + seconds end

local ply = { IsTyping = function() return false end, Alive = function() return true end }
LocalPlayer = function() return ply end
IsValid = function(o) return o ~= nil and o.valid ~= false end
vgui = { GetKeyboardFocus = function() return nil end }
gui = { IsGameUIVisible = function() return false end }
IsFirstTimePredicted = function() return true end
KEY_LAST = 20
KEY_N = 14
local held = {}
input = { IsKeyDown = function(key) return held[key] == true end }
CreateConVar("ifruit_key", tostring(KEY_B))
GetConVar = function(name) return Stubs.convars[name] end
concommand = { Add = function() end }

DuckIFruit = {}
local Phone = DuckIFruit
local opened, backs, keys = 0, 0, {}

Phone.IsOpen = true
Phone.SetOpen = function() opened = opened + 1 end
Phone.Back = function() backs = backs + 1 end
Phone.GetScreenTarget = function() return { Id = "stub" } end
Phone.CallApp = function(_, call, name, key) if call == "Key" then keys[#keys + 1] = key end end

dofile(root .. "/lua/duck_ifruit/client/cl_input.lua")

local poll = Stubs.hooks["Think"]["DuckIFruit.Keys"]

poll()

local function press(_, key)
    held[key] = true
    poll()
    held[key] = false
    poll()
end

press(ply, KEY_ENTER)
tick(0.05)
press(ply, KEY_ENTER)
check("a second enter within the debounce window is ignored", #keys == 1)

tick(0.3)
press(ply, KEY_ENTER)
check("enter works again after the window", #keys == 2)

Phone.InputClosedAt = clock
press(ply, KEY_BACKSPACE)
check("backspace right after a text box closes does not leave the app", backs == 0)

tick(0.3)
press(ply, KEY_BACKSPACE)
check("backspace works once the grace period is over", backs == 1)

press(ply, KEY_B)
press(ply, KEY_B)
check("the phone key is debounced", opened == 1)

tick(0.5)
press(ply, KEY_B)
check("the phone key works again later", opened == 2)

local before = #keys
tick(1)
press(ply, KEY_UP)
tick(0.06)
press(ply, KEY_DOWN)
tick(0.06)
press(ply, KEY_UP)
check("arrows keep a quick repeat", #keys == before + 3)

tick(1)
local beforeHold = #keys
held[KEY_C] = true
poll()
poll()
poll()
held[KEY_C] = false
poll()
check("holding a key down counts as a single press", #keys == beforeHold + 1)

check("the key hook does not depend on PlayerButtonDown, which singleplayer never calls on the client", Stubs.hooks.PlayerButtonDown == nil or Stubs.hooks.PlayerButtonDown["DuckIFruit.Keys"] == nil)

Phone.IsOpen = false
local checked = 0
local realIsKeyDown = input.IsKeyDown
input.IsKeyDown = function(key) checked = checked + 1; return realIsKeyDown(key) end
poll()
check("with the phone closed only the phone key is read", checked == 1)

tick(1)
local beforeOpen = #keys
held[KEY_ENTER] = true
Phone.IsOpen = true
poll()
poll()
check("a key already held when the phone opens is not counted as a press", #keys == beforeOpen)
held[KEY_ENTER] = false
poll()
input.IsKeyDown = realIsKeyDown

local realFocus = vgui.GetKeyboardFocus
vgui.GetKeyboardFocus = function() return { valid = false } end
tick(1)
local beforeNull = #keys
press(ply, KEY_C)
check("an invalid (NULL) keyboard focus does not block the keys", #keys == beforeNull + 1)

vgui.GetKeyboardFocus = function() return { valid = true } end
tick(1)
beforeNull = #keys
press(ply, KEY_C)
check("a real focused panel still blocks the keys", #keys == beforeNull)
vgui.GetKeyboardFocus = realFocus

local blockArrows = Stubs.hooks["PlayerBindPress"]["DuckIFruit.BlockArrows"]

Phone.IsOpen = true
check("the arrow keys do not turn or walk while the phone is open", blockArrows(ply, "+left", true, KEY_LEFT) == true and blockArrows(ply, "+forward", true, KEY_UP) == true)
check("other keys keep their binds", blockArrows(ply, "+forward", true, KEY_C) == nil)
check("older clients without the key code still lose the turn binds", blockArrows(ply, "+right", true, nil) == true and blockArrows(ply, "+forward", true, nil) == nil)

Phone.Input = {}
check("arrows keep working inside a text box", blockArrows(ply, "+left", true, KEY_LEFT) == nil)
Phone.Input = nil

Phone.IsOpen = false
check("the arrow keys work normally with the phone closed", blockArrows(ply, "+left", true, KEY_LEFT) == nil)

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
