local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
local clock = 100
RealTime = function() return clock end
local function tick(seconds) clock = clock + seconds end

Material = function(path)
    local relative = path:gsub("^%.%./data/", "")
    local exists = Stubs.files[relative] ~= nil
    return { path = path, IsError = function() return not exists end }
end

DuckIFruit = {}
local toasts = {}
DuckIFruit.Toast = function(title, text) toasts[#toasts + 1] = title .. ":" .. text end
timer.Simple = function() end

Stubs.load(root, "shared/sh_framework.lua")
Stubs.load(root, "shared/sh_config.lua")
Stubs.load(root, "shared/sh_media.lua")
Stubs.load(root, "client/cl_media.lua")

local Phone = DuckIFruit
local Media = Phone.Media
local test = Stubs.counter()
local check = test.check

local photo = Stubs.readFixture(root, "photo.jpg")
local thumb = Stubs.readFixture(root, "photo_thumb.jpg")
local atlas = Stubs.readFixture(root, "reel_atlas.jpg")

local function requestedIds()
    local ids = {}
    for _, message in ipairs(Stubs.toServer) do
        if message.name == "IFruit_MediaReq" then ids[#ids + 1] = message.values[1] end
    end
    return ids
end

local function receiveChunk(id, variant, index, count, data)
    Stubs.deliver("IFruit_MediaData", nil, id, variant, index, count, #data, data)
end

Media.Want(Media.Entry(1, 1), 12)
Media.Want(Media.Entry(2, 1), 10)
Media.Want(Media.Entry(3, 1), 5)
Media.Want(Media.Entry(4, 1), 1)
Media.Pump()
local ids = requestedIds()
check("only three downloads run at once, best priority first", #ids == 3 and ids[1] == 1 and ids[2] == 2 and ids[3] == 3)
check("the fourth waits in the queue", Media.Entry(4, 1).state == "queued")

Media.Pump()
check("pumping again does not send more while three are in flight", #requestedIds() == 3)

receiveChunk(1, 1, 1, 1, thumb)
local first = Media.Entry(1, 1)
check("a single chunk completes the download", first.state == "ready" and first.material ~= nil)
check("the file was cached on disk", Stubs.files["duck_ifruit/cache/1_1.jpg"] == thumb)

Media.Want(Media.Entry(4, 1), 1)
Media.Pump()
check("a free slot lets the next one start", #requestedIds() == 4)

receiveChunk(2, 1, 1, 1, thumb)
receiveChunk(3, 1, 1, 1, thumb)
receiveChunk(4, 1, 1, 1, thumb)

local big = atlas
local chunks = Media.SplitChunks(big, 30000)
Media.Want(Media.Entry(5, 2), 20)
tick(0.1)
Media.Pump()
receiveChunk(5, 2, 2, #chunks, chunks[2])
local multi = Media.Entry(5, 2)
check("progress follows the chunks received", math.abs(Media.Progress(multi) - 1 / #chunks) < 0.001)
receiveChunk(5, 2, 1, #chunks, chunks[1])
check("chunks can arrive out of order", multi.state == "ready" or #chunks > 2)
for index = 3, #chunks do receiveChunk(5, 2, index, #chunks, chunks[index]) end
check("the reassembled file matches", multi.state == "ready" and Stubs.files["duck_ifruit/cache/5_2.jpg"] == atlas)

check("progress of a ready entry is complete", Media.Progress(multi) == 1)

Media.Want(Media.Entry(6, 1), 3)
tick(0.1)
Media.Pump()
receiveChunk(6, 1, 1, 1, "this is not a jpeg")
check("a non jpeg payload is rejected", Media.Entry(6, 1).state == "failed" and Stubs.files["duck_ifruit/cache/6_1.jpg"] == nil)

tick(1)
Media.Want(Media.Entry(6, 1), 3)
check("a failed entry is not retried right away", Media.Entry(6, 1).state == "failed")
tick(25)
Media.Want(Media.Entry(6, 1), 3)
check("a failed entry is retried after the delay", Media.Entry(6, 1).state == "queued")

Stubs.deliver("IFruit_MediaData", nil, 7, 1, 0, 0, 0)
Media.Want(Media.Entry(7, 1), 2)
tick(0.1)
Media.Pump()
Stubs.deliver("IFruit_MediaData", nil, 7, 1, 0, 0, 0)
check("an empty answer marks the media as missing", Media.Entry(7, 1).state == "failed")

Stubs.files["duck_ifruit/cache/8_1.jpg"] = thumb
local before = #requestedIds()
local material = Media.Get(8, 1, 5)
check("a cached file is used without asking the server", material ~= nil and #requestedIds() == before)

Media.Want(Media.Entry(9, 1), 2)
tick(3)
Media.Pump()
check("a stale want is not downloaded", Media.Entry(9, 1).state == "queued" and #requestedIds() == before)

Media.Want(Media.Entry(10, 1), 5)
Media.Want(Media.Entry(10, 1), 9)
check("priority keeps the highest value in the same moment", Media.Entry(10, 1).priority == 9)

Media.Want(Media.Entry(11, 1), 1)
tick(1)
Media.Pump()
local started = Media.Entry(11, 1)
tick(20)
Media.Pump()
check("a request that never answers times out", started.state == "failed")

local entry = Media.Entry(1, 1)
check("the first fade value starts at zero", Media.Fade(entry) == 0)
tick(1)
check("the fade reaches full opacity", Media.Fade(entry) == 255)

Media.Forget(1)
check("forget drops the entry and its file", Media.Entries["1:1"] == nil and Stubs.files["duck_ifruit/cache/1_1.jpg"] == nil)

Stubs.toServer = {}
local started = Media.Upload.Start({ kind = "photo", caption = "oi", thumbPath = "t.jpg", fullPath = "f.jpg" })
check("an upload without files is refused", started == false)
Stubs.files["t.jpg"], Stubs.files["f.jpg"] = thumb, photo
started = Media.Upload.Start({ kind = "photo", caption = "oi", thumbPath = "t.jpg", fullPath = "f.jpg" })
local begin = Stubs.toServer[1]
check("an upload announces its sizes first", started and begin.name == "IFruit_UpBegin" and begin.values[3] == #photo and begin.values[4] == #thumb)
check("a second upload waits in the queue while one is running", Media.Upload.Start({ kind = "photo", caption = "x", thumbPath = "t.jpg", fullPath = "f.jpg" }) == true and Media.Upload.QueueLength() == 1 and #Stubs.toServer == 1)
Media.Upload.Pump()
check("no chunk is sent before the server accepts", #Stubs.toServer == 1)

Stubs.deliver("IFruit_UpAck", nil, true, "")
Media.Upload.Pump()
local firstChunk = Stubs.toServer[2]
check("the thumbnail goes first", firstChunk.name == "IFruit_UpChunk" and firstChunk.values[1] == 0 and firstChunk.values[2] == 1)
Media.Upload.Pump()
check("then the full image", Stubs.toServer[3].values[1] == 1)
check("progress rises while sending", Media.Upload.Progress() > 0)
for _ = 1, 5 do Media.Upload.Pump() end
Stubs.deliver("IFruit_UpDone", nil, true, "Postado", 42)
local lastSent = Stubs.toServer[#Stubs.toServer]
check("the queued upload starts by itself when the first finishes", Media.Upload.QueueLength() == 0 and Media.Upload.State ~= nil and lastSent.name == "IFruit_UpBegin" and lastSent.values[2] == "x")
Stubs.deliver("IFruit_UpAck", nil, false, "refused")
check("the upload state clears when the server refuses", Media.Upload.State == nil and Media.Upload.Progress() == nil)

Stubs.toServer = {}
Stubs.files["t.jpg"], Stubs.files["f.jpg"] = thumb, string.rep("x", 70000)
check("a file above the photo limit is refused locally", Media.Upload.Start({ kind = "photo", caption = "", thumbPath = "t.jpg", fullPath = "f.jpg" }) == false)

Stubs.files["f.jpg"] = photo
Media.Upload.Start({ kind = "photo", caption = "", thumbPath = "t.jpg", fullPath = "f.jpg" })
local beginsBefore = 0
for _, message in ipairs(Stubs.toServer) do if message.name == "IFruit_UpBegin" then beginsBefore = beginsBefore + 1 end end
tick(20)
Media.Upload.Pump()
local beginsAfter = 0
for _, message in ipairs(Stubs.toServer) do if message.name == "IFruit_UpBegin" then beginsAfter = beginsAfter + 1 end end
check("a silent server makes the upload start over instead of dying", Media.Upload.State ~= nil and beginsAfter == beginsBefore + 1)
tick(20)
Media.Upload.Pump()
tick(20)
Media.Upload.Pump()
check("an upload gives up after the retries when the server never answers", Media.Upload.State == nil)

Media.Upload.Start({ kind = "photo", caption = "", thumbPath = "t.jpg", fullPath = "f.jpg" })
Stubs.deliver("IFruit_UpAck", nil, true, "")
for _ = 1, 40 do Media.Upload.Pump() end
tick(30)
Media.Upload.Pump()
check("a lost final answer restarts the upload", Media.Upload.State ~= nil and Media.Upload.State.stage == "waiting")

Stubs.deliver("IFruit_UpAck", nil, true, "")
Media.Upload.Pump()
Stubs.deliver("IFruit_UpDone", nil, false, "expired", 0)
check("a server failure while sending restarts the upload", Media.Upload.State ~= nil and Media.Upload.State.stage == "waiting" and Media.Upload.State.attempt == 2)

tick(100)
Stubs.toServer = {}
Media.Want(Media.Entry(50, 1), Media.BackgroundPriority())
Media.Want(Media.Entry(51, 1), Media.BackgroundPriority())
Media.Want(Media.Entry(52, 1), Media.BackgroundPriority())
Media.Pump()
local backgroundIds = requestedIds()
check("background downloads use a single slot", #backgroundIds == 1 and (Media.Entry(50, 1).state == "queued" and 1 or 0) + (Media.Entry(51, 1).state == "queued" and 1 or 0) + (Media.Entry(52, 1).state == "queued" and 1 or 0) == 2)
Media.Want(Media.Entry(53, 1), 9)
Media.Pump()
local withScreen = requestedIds()
check("a screen request still gets a slot beside the background one", #withScreen == 2 and withScreen[2] == 53)
check("background entries are flagged and screen entries are not", Media.Entry(backgroundIds[1], 1).background == true and Media.Entry(53, 1).background == false)

test.finish()
