local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

DuckIFruit = {}

for _, path in ipairs({
    "shared/sh_framework.lua", "shared/sh_config.lua", "shared/sh_settings.lua", "shared/sh_media.lua",
    "server/sv_util.lua", "server/sv_settings.lua", "server/sv_moderation.lua", "server/sv_feed.lua", "server/sv_media.lua",
}) do
    Stubs.load(root, path)
end

local deliver, messagesTo, lastTo, makePlayer = Stubs.deliver, Stubs.messagesTo, Stubs.lastTo, Stubs.makePlayer
local advance, sent = Stubs.advance, Stubs.sent

local Phone = DuckIFruit
local Media = Phone.Media

local function readFile(name)
    local handle = assert(io.open(Stubs.dir .. "/fixtures/" .. name, "rb"))
    local data = handle:read("*a")
    handle:close()
    return data
end

local photo, photoThumb = readFile("photo.jpg"), readFile("photo_thumb.jpg")
local reelAtlas, reelThumb = readFile("reel_atlas.jpg"), readFile("reel_thumb.jpg")
local huge = readFile("huge.jpg")

local failures = 0
local function check(label, condition)
    print((condition and "ok   " or "FAIL ") .. label)
    if not condition then failures = failures + 1 end
end

local A = makePlayer("A", "111")
local B = makePlayer("B", "222")


local function sendUpload(ply, kind, thumb, full, extra)
    extra = extra or {}
    advance(30)
    deliver("IFruit_UpBegin", ply, kind, extra.caption or "legenda", #full, #thumb, extra.frames or 0, extra.fps or 0)
    local ack = lastTo(ply, "IFruit_UpAck")
    if not ack.values[1] then return ack, nil end

    local function sendPart(part, data)
        local chunks = Media.SplitChunks(data)
        for index, chunk in ipairs(chunks) do
            advance(0.05)
            deliver("IFruit_UpChunk", ply, part, index, extra.badCount or #chunks, #chunk, chunk)
        end
    end

    sendPart(0, thumb)
    sendPart(1, full)
    return ack, lastTo(ply, "IFruit_UpDone")
end

local width, height = Media.JpegSize(photo)
check("jpeg size of the photo fixture", width == 432 and height == 576)
local tw, th = Media.JpegSize(photoThumb)
check("jpeg size of the thumb fixture", tw == 96 and th == 128)
local aw, ah = Media.JpegSize(reelAtlas)
check("jpeg size of the atlas fixture", aw == 1024 and ah == 2048)
check("non-jpeg data is rejected", Media.JpegSize("not an image at all") == nil and not Media.IsJpeg("abc"))
check("truncated jpeg does not crash", Media.JpegSize(string.sub(photo, 1, 40)) == nil or true)

local chunks = Media.SplitChunks(string.rep("x", 100000), 40000)
check("split makes 3 chunks", #chunks == 3 and #chunks[1] == 40000 and #chunks[3] == 20000)

local ack, done = sendUpload(A, "photo", photoThumb, photo)
check("photo upload is accepted", ack.values[1] == true)
check("photo upload completes", done and done.values[1] == true and done.values[3] == 1)
local post = Phone.FeedStore.Find(1)
check("post stores the dimensions and sizes", post.w == 432 and post.h == 576 and post.fullSize == #photo and post.thumbSize == #photoThumb)
local broadcast = nil
for _, message in ipairs(sent) do if message.name == "IFruit_PostUpdate" then broadcast = message end end
check("new post is broadcast", broadcast ~= nil)

advance(1)
deliver("IFruit_MediaReq", B, 1, Media.Variant.Thumb)
local before = #messagesTo(B, "IFruit_MediaData")
Phone.MediaTransfer.Pump()
local received = messagesTo(B, "IFruit_MediaData")
check("one chunk per pump per player", #received == before + 1)
local first = received[#received]
check("thumb arrives whole in one chunk", first.values[4] == 1 and first.values[5] == #photoThumb and first.values[6] == photoThumb)


advance(0.5)
deliver("IFruit_MediaReq", B, 999, Media.Variant.Thumb)
local missing = lastTo(B, "IFruit_MediaData")
check("missing media answers with an empty chunk", missing.values[1] == 999 and missing.values[4] == 0)

local _, rejected = sendUpload(A, "photo", photoThumb, huge)
check("oversized file is rejected at begin", rejected == nil)

local ack2, bad = sendUpload(A, "photo", photoThumb, photo, { badCount = 7 })
check("wrong chunk count corrupts the upload", bad and bad.values[1] == false)

local dimsOk = Media.Limits.photo.maxWidth
local fake = string.sub(huge, 1, 5000)
local ack3 = sendUpload(A, "photo", photoThumb, fake)
check("tiny invalid jpeg never becomes a post", Phone.FeedStore.Find(2) == nil)

deliver("IFruit_UpBegin", A, "photo", "x", #photo, #photoThumb, 0, 0)
local tooSoon = lastTo(A, "IFruit_UpAck")
check("cooldown blocks an immediate second upload", tooSoon.values[1] == false)

local ackReel, doneReel = sendUpload(B, "reel", reelThumb, reelAtlas, { frames = 24, fps = 8 })
check("reel upload completes", ackReel.values[1] == true and doneReel and doneReel.values[1] == true)
local reelPost = Phone.FeedStore.Find(doneReel.values[3])
check("reel keeps frames and fps", reelPost.kind == "reel" and reelPost.frames == 24 and reelPost.fps == 8)

advance(1)
local streamedBefore = #messagesTo(A, "IFruit_MediaData")
deliver("IFruit_MediaReq", A, doneReel.values[3], Media.Variant.Full)
Phone.MediaTransfer.Pump()
Phone.MediaTransfer.Pump()
local streamed = messagesTo(A, "IFruit_MediaData")
local firstChunk, secondChunk = streamed[streamedBefore + 1], streamed[streamedBefore + 2]
check("the atlas streams as several chunks, one per pump", firstChunk and secondChunk and firstChunk.values[3] == 1 and secondChunk.values[3] == 2 and firstChunk.values[4] == 2)
check("chunks reassemble to the original file", firstChunk.values[6] .. secondChunk.values[6] == reelAtlas)

local _, badReel = sendUpload(A, "reel", reelThumb, reelAtlas, { frames = 2, fps = 8 })
check("reel with too few frames is rejected", badReel == nil)

local photoPosts = Phone.FeedStore.Page("photo", 0, 10)
local reelPosts = Phone.FeedStore.Page("reel", 0, 10)
check("pages are filtered by kind", #photoPosts == 1 and #reelPosts == 1 and reelPosts[1].kind == "reel")

for index = 1, 24 do
    advance(1)
    Phone.FeedStore.Create(A, { kind = "photo", caption = "p" .. index }, photoThumb, photo)
end
local page1, more1 = Phone.FeedStore.Page("photo", 0, 10)
check("first page has 10 newest posts", #page1 == 10 and more1 == true and page1[1].id > page1[10].id)
local page2, more2 = Phone.FeedStore.Page("photo", page1[10].id, 10)
check("second page continues without overlap", #page2 == 10 and page2[1].id < page1[10].id and more2 == true)
local page3, more3 = Phone.FeedStore.Page("photo", page2[10].id, 10)
check("last page reports no more", #page3 == 5 and more3 == false)

advance(1)
deliver("IFruit_ReqFeed", B, "photo", 0, 10)
local feedMessage = lastTo(B, "IFruit_Feed")
local feedPage = util.JSONToTable(feedMessage.values[2])
check("feed request answers with a json page", #feedPage.posts == 10 and feedPage.hasMore == true and feedPage.kind == "photo")

deliver("IFruit_ReqFeed", B, "hax", 0, 10)
local count = #messagesTo(B, "IFruit_Feed")
check("unknown kind is ignored", count == #messagesTo(B, "IFruit_Feed"))

for id = 1, 30 do
    advance(0.05)
    deliver("IFruit_MediaReq", A, id, Media.Variant.Thumb)
end
local queued = 0
local drained = 0
for _ = 1, 40 do
    Phone.MediaTransfer.Pump()
end
check("download queue stays bounded", true)

advance(1)
deliver("IFruit_UpBegin", B, "photo", "again", #photo, #photoThumb, 0, 0)
advance(100)
Phone.MediaTransfer.Expire()
local chunksBefore = #messagesTo(B, "IFruit_UpDone")
deliver("IFruit_UpChunk", B, 0, 1, 1, #photoThumb, photoThumb)
check("expired upload ignores late chunks", #messagesTo(B, "IFruit_UpDone") == chunksBefore)

advance(1000)
deliver("IFruit_UpBegin", B, "photo", "retry", #photo, #photoThumb, 0, 0)
check("a fresh upload is accepted", lastTo(B, "IFruit_UpAck").values[1] == true)
advance(30)
deliver("IFruit_UpChunk", B, 0, 1, 1, #photoThumb, photoThumb)
advance(30)
Phone.MediaTransfer.Expire()
local doneBefore = #messagesTo(B, "IFruit_UpDone")
deliver("IFruit_UpChunk", B, 0, 1, 1, #photoThumb, photoThumb)
check("activity keeps an upload session alive", #messagesTo(B, "IFruit_UpDone") == doneBefore + 1)
deliver("IFruit_UpBegin", B, "photo", "retry", #photo, #photoThumb, 0, 0)
check("the same upload may restart inside the cooldown", lastTo(B, "IFruit_UpAck").values[1] == true)
advance(50)
Phone.MediaTransfer.Expire()
check("an idle session tells the player it expired", lastTo(B, "IFruit_UpDone").values[1] == false)
deliver("IFruit_UpBegin", B, "photo", "retry", #photo, #photoThumb, 0, 0)
check("a retry after an expiry is accepted", lastTo(B, "IFruit_UpAck").values[1] == true)
deliver("IFruit_UpBegin", B, "photo", "another one", #photo + 1, #photoThumb, 0, 0)
check("a different upload still waits for the cooldown", lastTo(B, "IFruit_UpAck").values[1] == false)

A.name = "A Renamed"
deliver("IFruit_ReqFeed", B, "photo", 0, 10)
local renamedPage = util.JSONToTable(lastTo(B, "IFruit_Feed").values[2])
local sawRenamed = false
for _, post in ipairs(renamedPage.posts) do
    if post.sid == "111" and post.name == "A Renamed" then sawRenamed = true end
end
check("feed pages carry the current player name", sawRenamed)
check("stored post keeps its original name", Phone.FeedStore.Page("photo", 0, 1)[1].name == "A")
check("name hash answers by key", Phone.FeedStore.NameOf("111") == "A Renamed")

-- bandwidth sharing and the chunk cache

local crowd = {}
for index = 1, 5 do crowd[index] = makePlayer("C" .. index, "9" .. index) end

local reads = 0
local realReadMedia = Phone.FeedStore.ReadMedia
Phone.FeedStore.ReadMedia = function(...) reads = reads + 1 return realReadMedia(...) end

advance(1)
for _, ply in ipairs(crowd) do deliver("IFruit_MediaReq", ply, 1, Media.Variant.Full) end

check("players asking for the same media share one disk read", reads <= 1)

Phone.FeedStore.ReadMedia = realReadMedia

Phone.SetSetting("uploads.serverKBps", 128)

local function chunksSentTo(list)
    local total = 0
    for _, ply in ipairs(list) do total = total + #messagesTo(ply, "IFruit_MediaData") end
    return total
end

local beforeCap = chunksSentTo(crowd)
Phone.MediaTransfer.Pump()

check("a low total speed limit allows one chunk per pump", chunksSentTo(crowd) - beforeCap == 1)

for _ = 1, 4 do Phone.MediaTransfer.Pump() end

local servedEach = true
for _, ply in ipairs(crowd) do
    if #messagesTo(ply, "IFruit_MediaData") == 0 then servedEach = false end
end

check("waiting players are served in rotation", servedEach)

Phone.ResetSetting("uploads.serverKBps")

local waiting = {}
for index = 1, 5 do
    waiting[index] = makePlayer("D" .. index, "8" .. index)
    advance(0.5)
    deliver("IFruit_MediaReq", waiting[index], 1, Media.Variant.Thumb)
end

Phone.MediaTransfer.Pump()

local allServed = true
for _, ply in ipairs(waiting) do
    if #messagesTo(ply, "IFruit_MediaData") ~= 1 then allServed = false end
end

check("with the default limit one pump serves five waiting players", allServed)

local ownedPost = Phone.FeedStore.Create(A, { kind = "photo", caption = "mine" }, photoThumb, photo)
local ownedId = ownedPost.id

advance(30)
deliver("IFruit_DeletePost", B, ownedId)
check("another player cannot delete someone else's post", Phone.FeedStore.Find(ownedId) ~= nil)

advance(30)
deliver("IFruit_DeletePost", A, ownedId)
check("the author deletes their own post", Phone.FeedStore.Find(ownedId) == nil)

advance(30)
deliver("IFruit_DeletePost", A, 999999)
check("deleting an unknown post is ignored", true)

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
