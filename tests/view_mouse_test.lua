local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true

local counter = Stubs.counter()
local check = counter.check

DuckIFruit = {}
local Phone = DuckIFruit
Angle = function(p, y, r) return { p = p, y = y, r = r } end
FrameTime = function() return 0.016 end
CreateConVar("ifruit_posture", "10")
GetConVar = function(name) return Stubs.convars[name] end
Phone.Hold = { OrbitActive = function() return false end, AddOrbit = function() end, ResetCamera = function() end }
Phone.Ease = function() return 1 end
Phone.CallApp = function(app, name, ...) return app[name](...) end
Phone.Anim = 1

dofile(root .. "/lua/duck_ifruit/client/cl_view.lua")

local createMove = Stubs.hooks.CreateMove["DuckIFruit.LockView"]

local function makeCmd(mouseX, mouseY, angles)
    local cmd = { mouseX = mouseX, mouseY = mouseY, angles = angles }
    function cmd:GetMouseX() return self.mouseX end
    function cmd:GetMouseY() return self.mouseY end
    function cmd:SetMouseX(v) self.mouseX = v end
    function cmd:SetMouseY(v) self.mouseY = v end
    function cmd:GetViewAngles() return self.angles end
    function cmd:SetViewAngles(a) self.angles = a end
    return cmd
end

local received
local app = { consume = true }

function app.MouseMove(dx, dy)
    received = { dx, dy }

    return app.consume
end

Phone.IsOpen = true
Phone.Current = app

for _, flat in ipairs({ false, true }) do
    Phone.FlatActive = flat
    Phone.LockAng = nil
    received = nil
    app.consume = true

    local cmd = makeCmd(12, -4, { p = 50, y = 10, r = 0 })
    createMove(cmd)

    local label = flat and "2D phone" or "3D phone"

    check(label .. ": the app receives the mouse delta", received ~= nil and received[1] == 12 and received[2] == -4)
    check(label .. ": a consumed mouse is zeroed so the view does not move", cmd.mouseX == 0 and cmd.mouseY == 0)

    app.consume = false
    Phone.LockAng = nil

    local free = makeCmd(5, 5, { p = 50, y = 10, r = 0 })
    createMove(free)

    check(label .. ": an unconsumed mouse is " .. (flat and "left alone" or "still locked"), flat and free.mouseX == 5 or (not flat and free.mouseX == 0))
end

Phone.FlatActive = false
Phone.LockAng = nil
app.consume = false

local looking = makeCmd(0, 0, { p = 70, y = 33, r = 0 })

for _ = 1, 3 do createMove(looking) end

check("opening the phone while looking down starts to straighten the head", looking.angles.p < 70 and looking.angles.p > 10)

for _ = 1, 400 do createMove(looking) end

check("the head settles at the posture angle", math.abs(looking.angles.p - 10) < 0.5)
check("the heading is never changed by the posture", looking.angles.y == 33)

Phone.LockAng = nil
local lookingUp = makeCmd(0, 0, { p = -60, y = 0, r = 0 })

for _ = 1, 400 do createMove(lookingUp) end

check("looking up is straightened too", math.abs(lookingUp.angles.p - 10) < 0.5)

Phone.FlatActive = true
Phone.LockAng = nil
app.consume = true
local flat = makeCmd(4, 4, { p = 55, y = 0, r = 0 })

for _ = 1, 50 do createMove(flat) end

check("the 2D phone never moves the head", flat.angles.p == 55)

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
