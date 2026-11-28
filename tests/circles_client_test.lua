local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true

local counter = Stubs.counter()
local check = counter.check

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

local ready
Phone.OnReady = function(callback) ready = callback end

dofile(root .. "/lua/duck_ifruit/client/cl_circles.lua")

local Circles = Phone.Circles

check("everybody starts as normal", Circles.Get("5") == 0)

check("the first press makes a friend", Circles.Cycle("5") == 1)
check("then a close friend", Circles.Cycle("5") == 2)
check("then blocked", Circles.Cycle("5") == 3 and Circles.IsBlocked("5"))
check("then back to normal", Circles.Cycle("5") == 0 and not Circles.IsBlocked("5"))

local sent = Stubs.toServer[#Stubs.toServer]
check("every change is sent to the server", sent and sent.name == "IFruit_CircleSet" and sent.values[3] == "5" and sent.values[4] == 0)

Circles.Set("7", 2)
check("the list is saved on disk", Stubs.files["duck_ifruit/circles.json"] ~= nil and Stubs.files["duck_ifruit/circles.json"]:find('"p7"', 1, true) ~= nil)

local label, color = Circles.Describe("7")
check("a close friend has a label", label ~= nil and color ~= nil)
check("a normal contact has none", Circles.Describe("9") == nil)

for index = 1, 200 do Circles.Set("k" .. index, 1) end
check("the list stops growing at the limit", Circles.Set("one-more", 1) == false)

check("the whole list is sent again after joining", ready ~= nil)

counter.finish()
