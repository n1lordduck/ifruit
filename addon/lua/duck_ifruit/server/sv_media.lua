local Phone = DuckIFruit
local Util = Phone.Util
local Media = Phone.Media
local Store = Phone.FeedStore

local UPLOAD_IDLE_LIMIT = 45
local PUMP_INTERVAL = 0.12
local MAX_QUEUED_JOBS = 24
local BYTES_PER_KB = 1000
local CHUNK_CACHE_LIMIT = 32
local DEFAULT_SERVER_KBPS = 4096

local COOLDOWN_SETTINGS = { photo = "uploads.cooldownPhoto", reel = "uploads.cooldownReel" }
local ENABLED_SETTINGS = { photo = "uploads.photos", reel = "uploads.reels" }
local SIZE_SETTINGS = { photo = "uploads.maxPhotoKB", reel = "uploads.maxReelKB" }

local PART_THUMB = 0
local PART_FULL = 1

---@type table<Player, table>
local uploads = {}

---@type table<Player, table[]>
local downloads = {}

---@type table<Player, table<string, number>>
local lastBegan = {}

---@type table<Player, string>
local retryable = {}

---@type table<string, string[]>
local chunkCache = {}

---@type string[]
local chunkCacheOrder = {}

local pumpCursor = 0

local function signatureOf(request)
    return table.concat({ request.kind, request.fullSize, request.thumbSize, request.frames, request.caption }, "|")
end

local function cooldownLeft(ply, kind)
    local wait = Phone.GetSetting(COOLDOWN_SETTINGS[kind])
    local began = lastBegan[ply] and lastBegan[ply][kind] or -math.huge

    return began + wait - CurTime()
end

local function markBegan(ply, kind)
    lastBegan[ply] = lastBegan[ply] or {}
    lastBegan[ply][kind] = CurTime()
end

local function isRetry(ply, signature)
    local session = uploads[ply]

    return retryable[ply] == signature or (session ~= nil and session.signature == signature)
end

local function dropSession(ply)
    local session = uploads[ply]

    if session then retryable[ply] = session.signature end

    uploads[ply] = nil
end

local function sendAck(ply, ok, message)
    net.Start("IFruit_UpAck")
    net.WriteBool(ok)
    net.WriteString(message or "")
    net.Send(ply)
end

local function sendDone(ply, ok, message, id)
    net.Start("IFruit_UpDone")
    net.WriteBool(ok)
    net.WriteString(message or "")
    net.WriteUInt(id or 0, 32)
    net.Send(ply)
end

local function readBegin()
    return {
        kind = net.ReadString(),
        caption = Util.CleanText(net.ReadString(), Phone.MaxCaption),
        fullSize = net.ReadUInt(32),
        thumbSize = net.ReadUInt(16),
        frames = net.ReadUInt(8),
        fps = net.ReadUInt(8),
    }
end

local function fullLimit(kind)
    local configured = Phone.GetSetting(SIZE_SETTINGS[kind]) * BYTES_PER_KB

    return math.min(configured, Media.Limits[kind].full)
end

local function validateBegin(ply, request)
    local limits = Media.Limits[request.kind]

    if not limits then return Phone.LP(ply, "srv.badKind") end
    if request.fullSize < 500 or request.fullSize > fullLimit(request.kind) then return Phone.LP(ply, "srv.fileTooBig") end
    if request.thumbSize < 100 or request.thumbSize > limits.thumb then return Phone.LP(ply, "srv.badThumb") end

    if request.kind == "reel" then
        local reel = Media.Reel

        if request.frames < reel.MinFrames or request.frames > reel.MaxFrames then return Phone.LP(ply, "srv.badFrames") end
        if request.fps < 4 or request.fps > 12 then return Phone.LP(ply, "srv.badFps") end
    end

    return nil
end

---@param ply Player
---@param request table
---@return string|nil reason why the upload is refused, nil when allowed
function Phone.UploadBlockedReason(ply, request)
    if not Phone.GetSetting("uploads.enabled") then return Phone.LP(ply, "srv.uploadsOff") end
    if not Phone.GetSetting(ENABLED_SETTINGS[request.kind]) then return Phone.LP(ply, "srv.kindOff") end

    local allowed, reason = Phone.Moderation.Check(ply, request.caption)

    if not allowed then return reason end

    return nil
end

local function chunkCount(size)
    return math.ceil(size / Media.ChunkSize)
end

local function newSession(request)
    return {
        request = request,
        signature = signatureOf(request),
        expires = CurTime() + UPLOAD_IDLE_LIMIT,
        parts = {
            [PART_THUMB] = { size = request.thumbSize, chunks = {}, received = 0 },
            [PART_FULL] = { size = request.fullSize, chunks = {}, received = 0 },
        },
    }
end

local function isComplete(session)
    for _, part in pairs(session.parts) do
        if part.received ~= part.size then return false end
    end

    return true
end

local function validateImage(data, maxWidth, maxHeight)
    if not Media.IsJpeg(data) then return false end

    local width, height = Media.JpegSize(data)

    return width ~= nil and width <= maxWidth and height <= maxHeight
end

local function finalizeUpload(ply, session)
    local request = session.request
    local limits = Media.Limits[request.kind]
    local thumb = table.concat(session.parts[PART_THUMB].chunks)
    local full = table.concat(session.parts[PART_FULL].chunks)

    local valid = validateImage(thumb, limits.thumbMaxWidth, limits.thumbMaxHeight)
        and validateImage(full, limits.maxWidth, limits.maxHeight)

    if not valid then
        sendDone(ply, false, Phone.LP(ply, "srv.badImage"))
        return
    end

    local post = Store.Create(ply, request, thumb, full)

    sendDone(ply, true, Phone.LP(ply, "srv.posted"), post.id)
end

local function startUpload(ply, request)
    local problem = validateBegin(ply, request)

    if not problem then problem = Phone.UploadBlockedReason(ply, request) end

    if problem then
        sendAck(ply, false, problem)
        return
    end

    local wait = cooldownLeft(ply, request.kind)

    if wait > 0 and not isRetry(ply, signatureOf(request)) then
        sendAck(ply, false, Phone.LP(ply, "srv.cooldown", math.ceil(wait)))
        return
    end

    markBegan(ply, request.kind)
    retryable[ply] = nil
    uploads[ply] = newSession(request)
    sendAck(ply, true, "")
end

local function storeChunk(session, partId, index, count, data)
    local part = session.parts[partId]

    if not part or part.chunks[index] then return false end
    if count ~= chunkCount(part.size) or index < 1 or index > count then return false end
    if part.received + #data > part.size then return false end

    part.chunks[index] = data
    part.received = part.received + #data

    return true
end

net.Receive("IFruit_UpBegin", function(_, ply)
    startUpload(ply, readBegin())
end)

net.Receive("IFruit_UpChunk", function(_, ply)
    local session = uploads[ply]
    local partId = net.ReadUInt(2)
    local index = net.ReadUInt(16)
    local count = net.ReadUInt(16)
    local length = net.ReadUInt(16)

    if not session or length < 1 or length > Media.ChunkSize then return end

    local data = net.ReadData(length)

    if not data or #data ~= length then return end

    if not storeChunk(session, partId, index, count, data) then
        dropSession(ply)
        sendDone(ply, false, Phone.LP(ply, "srv.corrupt"))

        return
    end

    session.expires = CurTime() + UPLOAD_IDLE_LIMIT

    if isComplete(session) then
        uploads[ply] = nil
        finalizeUpload(ply, session)
    end
end)

local function sendMissing(ply, id, variant)
    net.Start("IFruit_MediaData")
    net.WriteUInt(id, 32)
    net.WriteUInt(variant, 4)
    net.WriteUInt(0, 16)
    net.WriteUInt(0, 16)
    net.WriteUInt(0, 16)
    net.Send(ply)
end

local function alreadyQueued(queue, id, variant)
    for _, job in ipairs(queue) do
        if job.id == id and job.variant == variant then return true end
    end

    return false
end

local function rememberChunks(key, chunks)
    if #chunkCacheOrder >= CHUNK_CACHE_LIMIT then
        chunkCache[table.remove(chunkCacheOrder, 1)] = nil
    end

    chunkCache[key] = chunks
    chunkCacheOrder[#chunkCacheOrder + 1] = key
end

local function chunksFor(id, variant)
    local key = id .. ":" .. variant
    local cached = chunkCache[key]

    if cached then return cached end

    local data = Store.ReadMedia(id, variant)

    if not data then return nil end

    local chunks = Media.SplitChunks(data)

    rememberChunks(key, chunks)

    return chunks
end

local function enqueueDownload(ply, id, variant)
    if variant ~= Media.Variant.Thumb and variant ~= Media.Variant.Full then return end

    local queue = downloads[ply] or {}

    downloads[ply] = queue

    if alreadyQueued(queue, id, variant) or #queue >= MAX_QUEUED_JOBS then return end

    local chunks = Store.Find(id) and chunksFor(id, variant)

    if not chunks then
        sendMissing(ply, id, variant)
        return
    end

    queue[#queue + 1] = { id = id, variant = variant, chunks = chunks, index = 0 }
end

net.Receive("IFruit_MediaReq", function(_, ply)
    if not Util.Cooldown(ply, "mediareq", 0.03) then return end

    enqueueDownload(ply, net.ReadUInt(32), net.ReadUInt(4))
end)

local function sendNextChunk(ply, job)
    job.index = job.index + 1

    local data = job.chunks[job.index]

    net.Start("IFruit_MediaData")
    net.WriteUInt(job.id, 32)
    net.WriteUInt(job.variant, 4)
    net.WriteUInt(job.index, 16)
    net.WriteUInt(#job.chunks, 16)
    net.WriteUInt(#data, 16)
    net.WriteData(data, #data)
    net.Send(ply)
end

local function waitingPlayers()
    local list = {}

    for ply, queue in pairs(downloads) do
        if not IsValid(ply) then
            downloads[ply] = nil
        elseif queue[1] then
            list[#list + 1] = ply
        end
    end

    return list
end

local function chunkBudget()
    local kbps = Phone.GetSetting("uploads.serverKBps") or DEFAULT_SERVER_KBPS
    local chunkKB = Media.ChunkSize / BYTES_PER_KB

    return math.max(1, math.floor(kbps * PUMP_INTERVAL / chunkKB))
end

local function pumpDownloads()
    local players = waitingPlayers()
    local count = #players

    if count == 0 then return end

    local budget = math.min(count, chunkBudget())

    for step = 1, budget do
        local ply = players[(pumpCursor + step - 1) % count + 1]
        local queue = downloads[ply]

        sendNextChunk(ply, queue[1])

        if queue[1].index >= #queue[1].chunks then
            table.remove(queue, 1)
        end
    end

    pumpCursor = (pumpCursor + budget) % count
end

local function expireUploads()
    for ply, session in pairs(uploads) do
        if not IsValid(ply) then
            uploads[ply] = nil
        elseif CurTime() > session.expires then
            dropSession(ply)
            sendDone(ply, false, Phone.LP(ply, "srv.expired"))
        end
    end
end

timer.Create("DuckIFruit.MediaPump", PUMP_INTERVAL, 0, pumpDownloads)
timer.Create("DuckIFruit.MediaExpire", 5, 0, expireUploads)

hook.Add("PlayerDisconnected", "DuckIFruit.MediaCleanup", function(ply)
    uploads[ply] = nil
    downloads[ply] = nil
    lastBegan[ply] = nil
    retryable[ply] = nil
end)

Phone.MediaTransfer = {
    Pump = pumpDownloads,
    Expire = expireUploads,
}
