local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
TEXT_ALIGN_CENTER, TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT = 1, 0, 2
KEY_C = 3

local counter = Stubs.counter()
local check = counter.check

RealTime = function() return 100 end
surface = setmetatable({}, { __index = function() return function() end end })

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

Phone.Draw = setmetatable({}, { __index = function() return function() end end })
Phone.Notifications = {}
Phone.Apps = {}
Phone.RequestRedraw = function() end
Phone.Sys = { Get = function() return false end, Toggle = function() end }
Phone.Lock = { Mode = function() return "none" end }
Phone.AddOverlay = function() end
Phone.WindowStart = function() return 1 end
Phone.Toast = function() end
Phone.OpenApp = function() end
Phone.DismissNotification = function(index) table.remove(Phone.Notifications, index) end
Phone.ClearNotifications = function() Phone.Notifications = {} end

CreateConVar("ifruit_brightness", "0.7")
GetConVar = function(name) return Stubs.convars[name] end
RunConsoleCommand = function() end

dofile(root .. "/lua/duck_ifruit/client/cl_shade.lua")

local Shade = Phone.Shade

Phone.Notifications = { { app = "x", title = "a", text = "1", at = 1 }, { app = "x", title = "b", text = "2", at = 2 } }
Phone.OpenShade()
Shade.Sel = 7
Shade.Key("left")
check("dismissing a notification keeps the selection on a real row", Shade.Sel == 7 and #Phone.Notifications == 1)
Shade.Key("left")
check("dismissing the last notification moves the selection to the slider", Shade.Sel == 6 and #Phone.Notifications == 0)

Phone.Notifications = { { app = "x", title = "a", text = "1", at = 1 } }
Shade.Sel = 7
Shade.Key(nil, KEY_C)
check("clearing all leaves the selection on the slider", Shade.Sel == 6 and #Phone.Notifications == 0)

counter.finish()
