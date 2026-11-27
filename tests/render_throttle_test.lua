local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
TEXT_ALIGN_CENTER, TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT = 1, 0, 2

local counter = Stubs.counter()
local check = counter.check

local clock = 100
RealTime = function() return clock end

local pushes = 0
render = {
    PushRenderTarget = function() pushes = pushes + 1 end,
    PopRenderTarget = function() end,
    Clear = function() end,
}
cam = { Start2D = function() end, End2D = function() end }
surface = setmetatable({}, { __index = function() return function() end end })
GetRenderTarget = function() return { GetName = function() return "rt" end } end
CreateMaterial = function() return {} end

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

Phone.Colors = setmetatable({}, { __index = function() return Color(0, 0, 0) end })
Phone.Draw = setmetatable({}, { __index = function() return function() end end })
Phone.W, Phone.H = 400, 800
Phone.GetScreenTarget = function() return Phone.CurrentTarget or {} end
Phone.Anim = 1
Phone.Error = function() end

local uiFps = CreateConVar("ifruit_uifps", "30")
CreateConVar("ifruit_brightness", "0.7")

dofile(root .. "/lua/duck_ifruit/client/cl_render.lua")

local render = Stubs.hooks.PreRender["DuckIFruit.RenderScreen"]

local function framesAt(fps, seconds)
    pushes = 0

    for _ = 1, fps * seconds do
        clock = clock + 1 / fps
        render()
    end

    return pushes
end

local at144 = framesAt(144, 2)
check("a 144 fps game redraws the screen about 30 times a second", at144 >= 55 and at144 <= 65)

uiFps:SetString("0")
check("0 redraws every frame", framesAt(60, 1) == 60)

uiFps:SetString("30")
Phone.CurrentTarget = { UIFps = 60 }
local fast = framesAt(144, 1)
check("an app can ask for a faster redraw", fast >= 55 and fast <= 65)
Phone.CurrentTarget = nil

framesAt(144, 1)
pushes = 0
Phone.RequestRedraw()
render()
check("RequestRedraw draws on the very next frame", pushes == 1)

Phone.Anim = 0
pushes = 0
render()
check("nothing is drawn while the phone is away", pushes == 0)

Phone.Anim = 1
pushes = 0
render()
check("the first frame after the phone appears is drawn at once", pushes == 1)

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
