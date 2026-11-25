local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true

local failures = 0
local function check(label, condition)
    print((condition and "ok   " or "FAIL ") .. label)
    if not condition then failures = failures + 1 end
end

KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT = 1, 2, 3, 4
KEY_C, KEY_B, KEY_E, KEY_F, KEY_Z, KEY_S, KEY_DELETE = 10, 11, 12, 13, 14, 15, 16
TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT = 0, 2

local held = {}
input = { IsKeyDown = function(key) return held[key] == true end }
vgui = { GetKeyboardFocus = function() return nil end }
GetRenderTarget = function(name) return { GetName = function() return name end } end
CreateMaterial = function() return {} end
render = { PushRenderTarget = function() end, PopRenderTarget = function() end, Clear = function() end, Capture = function() return string.rep("j", 1000) end }
cam = { Start2D = function() end, End2D = function() end }
surface = { SetMaterial = function() end, SetDrawColor = function() end, DrawTexturedRect = function() end, PlaySound = function() end }
draw = { NoTexture = function() end }
Lerp = function(t, a, b) return a + (b - a) * t end
local clock = 100
FrameTime = function() return 0.1 end
RealTime = function() return clock end
CurTime = function() return clock end
file.Exists = function() return false end
file.Write = function(path, data) Stubs.written = Stubs.written or {}; Stubs.written[path] = data end

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")
Stubs.load(root, "shared/sh_config.lua")

local toasts, thumbs = {}, {}
Phone.Draw = setmetatable({}, { __index = function() return function() end end })
Phone.Colors = setmetatable({}, { __index = function() return Color(0, 0, 0) end })
Phone.Toast = function(title, text) toasts[#toasts + 1] = text end
Phone.PhotoMats = {}
Phone.PhotoPath = function(name) return "photos/" .. name end
Phone.PhotoThumbPath = function(name) return "photos/thumbs/" .. name end
Phone.Media = { PhotoThumb = { width = 10, height = 10 } }
Phone.Thumbs = { Make = function(request) thumbs[#thumbs + 1] = request end }
Phone.IsOpen = true
Phone.Anim = 1
Phone.RegisterApp = function(id, def) Phone.Apps = { [id] = def }; Phone.PaintApp = def end

Stubs.load(root, "client/apps/cl_paint.lua")

local Paint = Phone.PaintApp
Phone.Current = Paint

local function think() Stubs.hooks["Think"]["DuckIFruit.PaintMove"]() end

check("paint registers with a translation key name", Paint.Name == "app.paint")

Paint.Key("enter")
held[KEY_RIGHT] = true
for _ = 1, 5 do think() end
held[KEY_RIGHT] = false
Paint.Key("enter")
check("moving with the pen down draws one stroke", Paint.StrokeCount() == 1)

Paint.Key(nil, KEY_C)
Paint.Key("enter")
held[KEY_DOWN] = true
for _ = 1, 3 do think() end
held[KEY_DOWN] = false
Paint.Key("enter")

check("a second stroke is added", Paint.StrokeCount() == 2)
Paint.Key(nil, KEY_Z)
check("undo removes the last stroke", Paint.StrokeCount() == 1)
Paint.Key(nil, KEY_F)
check("fill adds an entry that undo can remove", Paint.StrokeCount() == 2)
Paint.Key(nil, KEY_DELETE)
check("clearing the canvas asks for a second press", #toasts >= 1)
Paint.Key(nil, KEY_DELETE)
check("the second press empties the canvas", Paint.StrokeCount() == 0)

Paint.Key(nil, KEY_S)
Stubs.hooks["PostRender"]["DuckIFruit.PaintSave"]()
local savedName
for path in pairs(Stubs.written or {}) do savedName = path end
check("saving writes a gallery jpeg and queues a thumbnail", savedName ~= nil and string.find(savedName, "_normal%.jpg$") ~= nil and #thumbs == 1)

check("the mouse is ignored with the pen up", Paint.MouseMove(30, 0) == false)

Paint.Key("enter")
local strokesBefore = Paint.StrokeCount()
local consumed = Paint.MouseMove(30, 10)
Paint.Key("enter")

check("the mouse is consumed with the pen down and stays in one stroke", consumed == true and Paint.StrokeCount() == strokesBefore)

Paint.Key("enter")
local mouseHints = Paint.Hints()
Paint.Key("enter")

check("the mouse hint only shows with the pen down", #mouseHints == #Paint.Hints() + 1)

local hints = Paint.Hints()
check("hints use translation keys", hints[1][1] == "hint.paintPen" and hints[#hints][1] == "hint.exit")

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
