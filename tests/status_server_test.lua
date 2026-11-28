local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

DuckIFruit = {}

for _, path in ipairs({
    "shared/sh_framework.lua", "shared/sh_config.lua", "shared/sh_settings.lua", "shared/sh_media.lua",
    "server/sv_util.lua", "server/sv_settings.lua", "server/sv_moderation.lua", "server/sv_chat.lua", "server/sv_system.lua", "server/sv_status.lua",
}) do
    Stubs.load(root, path)
end

local Phone = DuckIFruit
local deliver, messagesTo, lastTo, makePlayer, advance = Stubs.deliver, Stubs.messagesTo, Stubs.lastTo, Stubs.makePlayer, Stubs.advance

local counter = Stubs.counter()
local check = counter.check

local function readFile(name)
    local handle = assert(io.open(Stubs.dir .. "/fixtures/" .. name, "rb"))
    local data = handle:read("*a")
    handle:close()
    return data
end

local thumb = readFile("photo_thumb.jpg")

local owner = makePlayer("Owner", "76561198000000001")
local close = makePlayer("Close", "76561198000000002")
local friend = makePlayer("Friend", "76561198000000003")
local stranger = makePlayer("Stranger", "76561198000000004")

local function setLevel(by, other, level)
    advance(1)
    deliver("IFruit_CircleSet", by, false, 1, other.key, level)
end

local function post(ply, kind, audience, text, withImage)
    advance(5)

    if withImage then
        deliver("IFruit_StatusPost", ply, kind, audience, 3, text, #thumb, thumb)
    else
        deliver("IFruit_StatusPost", ply, kind, audience, 3, text)
    end

    return lastTo(ply, "IFruit_StatusResult")
end

local function feedFor(ply)
    advance(2)
    deliver("IFruit_StatusReq", ply)

    local message = lastTo(ply, "IFruit_StatusFeed")

    return message and Stubs.decoded(message).items or {}
end

setLevel(owner, close, 2)
setLevel(owner, friend, 1)

check("a text status is accepted", post(owner, "text", 0, "hello everyone").values[1] == true)
check("an empty text status is refused", post(owner, "text", 0, "   ").values[1] == false)
check("an unknown kind is refused", post(owner, "video", 0, "x").values[1] == false)

check("everybody sees an everyone status", #feedFor(stranger) == 1 and #feedFor(friend) == 1)

post(owner, "text", 1, "friends only")
check("friends status hides from normal players", #feedFor(stranger) == 1)
check("friends status shows to friends", #feedFor(friend) == 2)
check("friends status shows to close friends", #feedFor(close) == 2)

post(owner, "text", 2, "close only")
check("close status shows only to close friends", #feedFor(close) == 3 and #feedFor(friend) == 2 and #feedFor(stranger) == 1)

setLevel(owner, friend, 3)
check("a blocked player sees nothing", #feedFor(friend) == 0)

setLevel(owner, friend, 1)
setLevel(friend, owner, 3)
check("blocking the poster also hides their statuses", #feedFor(friend) == 0)
setLevel(friend, owner, 0)

local items = feedFor(stranger)
advance(1)
deliver("IFruit_StatusView", stranger, items[1].id)
advance(1)
deliver("IFruit_StatusView", stranger, items[1].id)

local mine = feedFor(owner)
local seenBy
for _, item in ipairs(mine) do
    if item.id == items[1].id then seenBy = item.views end
end
check("the poster sees who viewed, once per person", seenBy and #seenBy == 1 and seenBy[1].sid == stranger.key)
check("viewers do not receive the viewer list", feedFor(stranger)[1].views == nil)
check("the viewer sees the status as seen", feedFor(stranger)[1].seen == true)

local hidden
for _, item in ipairs(feedFor(owner)) do if item.audience == 2 then hidden = item end end
advance(1)
deliver("IFruit_StatusView", stranger, hidden.id)
local afterHidden
for _, item in ipairs(feedFor(owner)) do if item.id == hidden.id then afterHidden = item end end
check("someone who cannot see a status cannot leave a view", afterHidden.viewCount == 0)

check("a photo status is accepted", post(owner, "photo", 0, "pic", true).values[1] == true)
local photoItem
for _, item in ipairs(feedFor(stranger)) do if item.kind == "photo" then photoItem = item end end
advance(1)
deliver("IFruit_StatusImgReq", stranger, photoItem.id)
check("a viewer can download the photo", lastTo(stranger, "IFruit_StatusImg") ~= nil)

advance(1)
deliver("IFruit_StatusImgReq", friend, photoItem.id)
setLevel(owner, friend, 3)
advance(1)
local before = #messagesTo(friend, "IFruit_StatusImg")
deliver("IFruit_StatusImgReq", friend, photoItem.id)
check("a blocked player cannot download the photo", #messagesTo(friend, "IFruit_StatusImg") == before)

check("a photo that is not a JPEG is refused", (function()
    advance(5)
    deliver("IFruit_StatusPost", owner, "photo", 0, 3, "bad", 150, string.rep("x", 150))
    return lastTo(owner, "IFruit_StatusResult").values[1] == false
end)())

advance(1)
deliver("IFruit_StatusDelete", stranger, photoItem.id)
check("only the owner can delete a status", #feedFor(stranger) >= 1 and (function()
    for _, item in ipairs(feedFor(stranger)) do if item.id == photoItem.id then return true end end
end)())
advance(1)
deliver("IFruit_StatusDelete", owner, photoItem.id)
local stillThere = false
for _, item in ipairs(feedFor(stranger)) do if item.id == photoItem.id then stillThere = true end end
check("the owner can delete a status", not stillThere)

for index = 1, 12 do post(owner, "text", 0, "n" .. index) end
local count = 0
for _, status in ipairs(Phone.AllStatuses()) do if status.sid == owner.key then count = count + 1 end end
check("a player keeps at most ten statuses", count == 10)

local realTime, offset = os.time, 60 * 60 * 25
os.time = function(t) if t then return realTime(t) end return realTime() + offset end
Stubs.timers["DuckIFruit.StatusSweep"]()
check("statuses expire after the configured hours", #Phone.AllStatuses() == 0)

setLevel(owner, stranger, 3)
check("a blocked sender's messages are not delivered", (function()
    advance(2)
    local before = #messagesTo(owner, "IFruit_Chat")
    deliver("IFruit_Msg", stranger, owner.key, "hi")
    return #messagesTo(owner, "IFruit_Chat") == before and #messagesTo(stranger, "IFruit_Chat") > 0
end)())

Stubs.timers["DuckIFruit.SaveCircles"]()
local savedCircles = Stubs.files["duck_ifruit/circles.json"]
check("the circles file never uses digit only keys", savedCircles ~= nil and savedCircles:find('"76561198000000001"', 1, true) == nil and savedCircles:find('"p76561198000000001"', 1, true) ~= nil)
local reloaded = Phone.Circles.Decode(util.JSONToTable(savedCircles))
check("the circles file reads back", reloaded[owner.key] ~= nil and reloaded[owner.key][stranger.key] == 3)

counter.finish()
