local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true

local counter = Stubs.counter()
local check = counter.check

DuckIFruit = {}
local Phone = DuckIFruit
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

    local cmd = makeCmd(12, -4, "A")
    createMove(cmd)

    local label = flat and "2D phone" or "3D phone"

    check(label .. ": the app receives the mouse delta", received ~= nil and received[1] == 12 and received[2] == -4)
    check(label .. ": a consumed mouse is zeroed so the view does not move", cmd.mouseX == 0 and cmd.mouseY == 0)

    app.consume = false
    Phone.LockAng = nil

    local free = makeCmd(5, 5, "B")
    createMove(free)

    check(label .. ": an unconsumed mouse is " .. (flat and "left alone" or "still locked"), flat and free.mouseX == 5 or (not flat and free.mouseX == 0))
end

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
