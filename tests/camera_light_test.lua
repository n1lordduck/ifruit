local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
TEXT_ALIGN_CENTER, TEXT_ALIGN_LEFT = 1, 0
KEY_F = 6

local counter = Stubs.counter()
local check = counter.check

local now = 10
CurTime = function() return now end
FrameTime = function() return 0.016 end
CreateMaterial = function() return {} end
Material = function() return {} end
Lerp = function(t, a, b) return a + (b - a) * t end

local lights = {}
DynamicLight = function(index)
    local light = { index = index }
    lights[#lights + 1] = light

    return light
end

local thinkHooks = {}
hook = { Add = function(event, name, fn) if event == "Think" then thinkHooks[name] = fn end end }

LocalPlayer = function() return { EntIndex = function() return 1 end } end

DuckIFruit = { IsOpen = true }
local Phone = DuckIFruit
Phone.Draw = setmetatable({}, { __index = function() return function() end end })
Phone.Filters = { "normal" }
Phone.Reel = { Stop = function() end, IsRecording = function() return false end }
Phone.L = function(key) return key end
local toasts = {}
Phone.Toast = function(_, text) toasts[#toasts + 1] = text end
Phone.RegisterApp = function(id, def) Phone.Current = Phone.Current or def end

CreateConVar("ifruit_camlight", "0")
GetConVar = function(name) return Stubs.convars[name] end
RunConsoleCommand = function(name, value) Stubs.convars[name]:SetString(value) end

dofile(root .. "/lua/duck_ifruit/client/apps/cl_camera.lua")

local Camera = Phone.Current
Camera.Id = "camera"
Phone.Current = Camera

local function angle()
    return { Forward = function() return Vector(1, 0, 0) end }
end

Vector = Vector or function(x, y, z)
    return setmetatable({ x = x, y = y, z = z }, { __add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end, __mul = function(a, k) return Vector(a.x * k, a.y * k, a.z * k) end })
end

Camera.ViewOverride({}, Vector(100, 0, 50), angle(), 90)

local think = thinkHooks["IFruit.CameraLight"]

check("the light hook exists", think ~= nil)

think()
check("no light while the camera light is off", #lights == 0)

Camera.Key("", KEY_F)
check("F turns on the soft light", GetConVar("ifruit_camlight"):GetInt() == 1)
check("F shows a toast", toasts[#toasts] == "camera.light1")

think()
check("a dynamic light is made while the camera is open", #lights == 1)
check("the light sits in front of the camera", lights[1].pos.x > 100)
check("the soft light is dimmer than the bright one", lights[1].brightness == 2)

Camera.Key("", KEY_F)
think()
check("a second press makes it bright", lights[2].brightness == 4)

Phone.IsOpen = false
think()
check("no light once the phone is closed", #lights == 2)

Phone.IsOpen = true
Camera.Key("", KEY_F)
check("a third press turns it off", GetConVar("ifruit_camlight"):GetInt() == 0)
check("the off toast is shown", toasts[#toasts] == "camera.lightOff")

counter.finish()
