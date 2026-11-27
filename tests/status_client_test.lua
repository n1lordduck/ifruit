local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
TEXT_ALIGN_CENTER, TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT = 1, 0, 2
KEY_A, KEY_V, KEY_D = 11, 22, 14

local counter = Stubs.counter()
local check = counter.check

local clock = 100
RealTime = function() return clock end
IsValid = function(o) return type(o) == "table" and o.valid ~= false end
surface = setmetatable({}, { __index = function() return function() end end })
draw = { NoTexture = function() end }
LocalPlayer = function() return { valid = true, key = "1", Nick = function() return "Me" end } end

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")
Stubs.load(root, "shared/sh_config.lua")

dofile(root .. "/lua/duck_ifruit/client/cl_helpers.lua")

Phone.Colors = { dark = setmetatable({}, { __index = function() return Color(0, 0, 0) end }) }
Phone.Draw = setmetatable({ TimeAgo = function() return "now" end, Wrap = function(text) return { text } end }, { __index = function() return function() end end })
Phone.Avatars = { Draw = function() end }
Phone.MySid = function() return "1" end
Phone.Nick = function(ply) return ply:Nick() end
Phone.Sys = { Get = function() return Stubs.airplane == true end }
Phone.DrawWhatUpHeader = function() end
Phone.LocalMaterial = function() return { IsError = function() return false end } end
Phone.Media = { IsJpeg = function() return true end }
Phone.ListPhotos = function() return { "a.jpg", "b.jpg" } end
Phone.PhotoPath = function(name) return "photos/" .. name end
Phone.GetPhotoMat = function() return {} end
Phone.PhotoFilter = function() return "normal" end
Phone.DrawFiltered = function() end
Phone.OnReady = function() end
Phone.Throttle = function() return true end

local toasts, asked, thumbRequest = {}, nil, nil
Phone.Toast = function(_, text) toasts[#toasts + 1] = text end
Phone.PushNotification = function(_, _, text) toasts[#toasts + 1] = text end
Phone.AskText = function(title, default, max, onSubmit) asked = { title = title, submit = onSubmit } end
Phone.Thumbs = { Make = function(request) thumbRequest = request end }

for name, default in pairs({ ifruit_statusaudience = "0", ifruit_statuscolor = "1" }) do CreateConVar(name, default) end
GetConVar = function(name) return Stubs.convars[name] end
RunConsoleCommand = function(name, value) Stubs.convars[name]:SetString(value) end

dofile(root .. "/lua/duck_ifruit/client/apps/cl_status.lua")

local Status = Phone.Status

local function feed(items)
    Stubs.nextBlob = { items = items, hours = 24 }
    Phone.ReadBlob = function() return Stubs.nextBlob end
    Stubs.deliver("IFruit_StatusFeed", nil)
end

local function item(id, sid, name, at, seen, extra)
    local entry = { id = id, sid = sid, name = name, kind = "text", text = "t" .. id, bg = 0, at = at, audience = 0, seen = seen }

    for key, value in pairs(extra or {}) do entry[key] = value end

    return entry
end

feed({
    item(1, "1", "Me", 100, true, { views = { { sid = "2", name = "Bob", at = 101 } }, viewCount = 1 }),
    item(2, "2", "Bob", 300, false),
    item(3, "2", "Bob", 200, true),
    item(4, "3", "Cat", 400, true),
})

check("my statuses are kept apart from the others", #Status.Mine == 1 and #Status.Groups == 2)
check("people with something new come first", Status.Groups[1].sid == "2" and Status.Groups[1].unseen == 1)
check("a person's statuses play from the oldest", Status.Groups[1].items[1].id == 3 and Status.Groups[1].items[2].id == 2)
check("the unseen count is available", Status.UnseenCount() == 1)

Status.View = "list"
Status.Sel = 2
Stubs.toServer = {}
Status.Key("enter")
check("opening a person starts at the first unseen status", Status.View == "viewer" and Status.Viewing.index == 2)
check("showing a status tells the server it was seen", Stubs.toServer[1] and Stubs.toServer[1].name == "IFruit_StatusView")
check("it is not unseen any more", Status.UnseenCount() == 0)

Stubs.toServer = {}
Status.Key("left")
Status.Key("right")
Status.Key("right")
check("going past the last status returns to the list", Status.View == "list")

Status.Sel = 1
Status.Key("enter")
check("my own status opens in the viewer", Status.View == "viewer" and Status.Viewing.own == true)
local sentViews = 0
for _, message in ipairs(Stubs.toServer) do if message.name == "IFruit_StatusView" then sentViews = sentViews + 1 end end
check("looking at my own status does not count as a view", sentViews == 0)

Status.Key(nil, KEY_V)
check("V shows who viewed", Status.View == "viewers")
check("BACKSPACE returns from the viewer list", Status.Back() == true and Status.View == "viewer")

Stubs.toServer = {}
Status.Key(nil, KEY_D)
check("deleting needs a confirmation", #Status.Mine == 1)
Status.Key(nil, KEY_D)
local deleteSent = false
for _, message in ipairs(Stubs.toServer) do if message.name == "IFruit_StatusDelete" then deleteSent = true end end
check("the second press deletes and tells the server", #Status.Mine == 0 and deleteSent)
check("with nothing left the viewer closes", Status.View == "list")

Status.Sel = 1
Status.Key("enter")
check("with no status, ENTER on mine opens the composer", Status.View == "compose")

Stubs.toServer = {}
Status.Key("enter")
asked.submit("hello world")
local posted = Stubs.toServer[#Stubs.toServer]
check("a text status is sent", posted and posted.name == "IFruit_StatusPost" and posted.values[1] == "text" and posted.values[4] == "hello world")

Status.Sel = 3
Status.Key("right")
check("the audience can be changed", Stubs.convars.ifruit_statusaudience.value == "1")
Status.Key("right")
Status.Key("right")
check("the audience wraps around", Stubs.convars.ifruit_statusaudience.value == "0")

Status.Sel = 4
Status.Key("left")
check("the color wraps around", Stubs.convars.ifruit_statuscolor.value == "8")

Status.Sel = 2
Status.Key("enter")
check("the photo option opens the picker", Status.View == "photo")
Status.Key("right")
Status.Key("enter")
asked.submit("caption")
check("the chosen photo is shrunk before it is sent", thumbRequest and thumbRequest.source == "photos/b.jpg")

Stubs.toServer = {}
Stubs.airplane = true
clock = clock + 10
Status.View = "compose"
Status.Sel = 1
Status.Key("enter")
asked.submit("while offline")
check("airplane mode stops status posts", #Stubs.toServer == 0)

Stubs.deliver("IFruit_StatusPing", nil, "Dana")
check("a ping counts as something new", Status.Pending == 1)

counter.finish()
