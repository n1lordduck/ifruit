local Phone = DuckIFruit
local Media = Phone.Media

local CACHE_DIR = "duck_ifruit/cache"

local MAX_IN_FLIGHT = 3
local WANT_WINDOW = 1.5
local REQUEST_TIMEOUT = 15
local RETRY_DELAY = 20
local FADE_SECONDS = 0.35

local CACHE_MAX_FILES = 500
local CACHE_KEEP_FILES = 400
local CACHE_CHECK_INTERVAL = 120

local UPLOAD_CHUNK_INTERVAL = 0.12
local UPLOAD_ACK_TIMEOUT = 8
local PRIORITY_RESET = 0.2
local BACKGROUND_PRIORITY = 1
local BACKGROUND_SLOTS = 1

file.CreateDir("duck_ifruit")
file.CreateDir(CACHE_DIR)

Media.Entries = Media.Entries or {}

local function keyFor(id, variant)
    return id .. ":" .. variant
end

local function cachePath(id, variant)
    return CACHE_DIR .. "/" .. Media.FileName(id, variant)
end

local function loadMaterial(path)
    local material = Material("../data/" .. path, "smooth noclamp vertexalpha")

    if not material or material:IsError() then return nil end

    return material
end

---@param id number
---@param variant number
---@return table entry
function Media.Entry(id, variant)
    local key = keyFor(id, variant)
    local entry = Media.Entries[key]

    if entry then return entry end

    entry = {
        id = id,
        variant = variant,
        key = key,
        path = cachePath(id, variant),
        state = "idle",
        priority = 0,
        wantedAt = -1000,
    }

    Media.Entries[key] = entry

    return entry
end

local function markReady(entry, material)
    entry.state = "ready"
    entry.material = material
    entry.parts = nil
    entry.received = nil
    entry.readyAt = RealTime()
end

local function markFailed(entry)
    entry.state = "failed"
    entry.failedAt = RealTime()
    entry.parts = nil
end

local function loadFromDisk(entry)
    if not file.Exists(entry.path, "DATA") then return false end

    local material = loadMaterial(entry.path)

    if not material then return false end

    markReady(entry, material)

    return true
end

---@param id number
function Media.Forget(id)
    for _, variant in pairs(Media.Variant) do
        local key = keyFor(id, variant)
        local entry = Media.Entries[key]

        if entry then
            file.Delete(entry.path)
            Media.Entries[key] = nil
        end
    end
end

---@param entry table
---@param priority number higher is fetched first
function Media.Want(entry, priority)
    local now = RealTime()

    if entry.state == "failed" then
        if now - entry.failedAt < RETRY_DELAY then return end

        entry.state = "idle"
    end

    if entry.state == "idle" then
        if loadFromDisk(entry) then return end

        entry.state = "queued"
    end

    if now - entry.wantedAt > PRIORITY_RESET then
        entry.priority = priority
    else
        entry.priority = math.max(entry.priority, priority)
    end

    entry.wantedAt = now
    entry.background = entry.priority <= BACKGROUND_PRIORITY
end

---@param id number
---@param variant number
---@param priority number
---@return IMaterial|nil material
---@return table entry
function Media.Get(id, variant, priority)
    local entry = Media.Entry(id, variant)

    if entry.state == "ready" then
        entry.wantedAt = RealTime()

        return entry.material, entry
    end

    Media.Want(entry, priority or 1)

    if entry.state == "ready" then
        return entry.material, entry
    end

    return nil, entry
end

---@param id number
---@param variant number
---@param priority number
function Media.Prefetch(id, variant, priority)
    Media.Want(Media.Entry(id, variant), priority)
end

---@param entry table
---@return number alpha 0 to 255, rises the first time an image is shown
function Media.Fade(entry)
    if not entry.firstShown then
        entry.firstShown = RealTime()
    end

    local progress = math.Clamp((RealTime() - entry.firstShown) / FADE_SECONDS, 0, 1)

    return math.floor(progress * 255)
end

---@param entry table
---@return number fraction 0 to 1
function Media.Progress(entry)
    if entry.state == "ready" then return 1 end
    if not entry.count or entry.count == 0 then return 0 end

    return (entry.received or 0) / entry.count
end

local function sendRequest(entry)
    entry.state = "loading"
    entry.startedAt = RealTime()
    entry.parts = {}
    entry.received = 0
    entry.count = nil

    net.Start("IFruit_MediaReq")
    net.WriteUInt(entry.id, 32)
    net.WriteUInt(entry.variant, 4)
    net.SendToServer()
end

local function byPriority(a, b)
    if a.priority ~= b.priority then return a.priority > b.priority end

    return a.wantedAt > b.wantedAt
end

---@return table[] candidates queued entries still wanted, best first
function Media.Candidates()
    local now = RealTime()
    local list = {}

    for _, entry in pairs(Media.Entries) do
        if entry.state == "queued" and now - entry.wantedAt <= WANT_WINDOW then
            list[#list + 1] = entry
        end
    end

    table.sort(list, byPriority)

    return list
end

local function countLoading()
    local now = RealTime()
    local loading = 0

    for _, entry in pairs(Media.Entries) do
        if entry.state == "loading" then
            if now - entry.startedAt > REQUEST_TIMEOUT then
                markFailed(entry)
            else
                loading = loading + 1
            end
        end
    end

    return loading
end

local function countBackground()
    local count = 0

    for _, entry in pairs(Media.Entries) do
        if entry.state == "loading" and entry.background then count = count + 1 end
    end

    return count
end

---@return number priority value used by background preloading
function Media.BackgroundPriority()
    return BACKGROUND_PRIORITY
end

function Media.Pump()
    local loading = countLoading()

    if loading >= MAX_IN_FLIGHT then return end

    local background = countBackground()

    for _, entry in ipairs(Media.Candidates()) do
        if loading >= MAX_IN_FLIGHT then break end

        if not entry.background or background < BACKGROUND_SLOTS then
            sendRequest(entry)
            loading = loading + 1

            if entry.background then background = background + 1 end
        end
    end
end

local function assemble(entry)
    local pieces = {}

    for index = 1, entry.count do
        if not entry.parts[index] then
            markFailed(entry)

            return
        end

        pieces[index] = entry.parts[index]
    end

    local data = table.concat(pieces)

    if not Media.IsJpeg(data) then
        markFailed(entry)
        return
    end

    file.Write(entry.path, data)

    local material = loadMaterial(entry.path)

    if material then
        markReady(entry, material)
    else
        markFailed(entry)
    end
end

net.Receive("IFruit_MediaData", function()
    local id = net.ReadUInt(32)
    local variant = net.ReadUInt(4)
    local index = net.ReadUInt(16)
    local count = net.ReadUInt(16)
    local length = net.ReadUInt(16)
    local entry = Media.Entries[keyFor(id, variant)]

    if count == 0 then
        if entry then markFailed(entry) end
        return
    end

    local data = net.ReadData(length)

    if not entry or entry.state ~= "loading" or not data then return end

    entry.count = count
    entry.startedAt = RealTime()

    if not entry.parts[index] then
        entry.parts[index] = data
        entry.received = entry.received + 1
    end

    if entry.received >= count then
        assemble(entry)
    end
end)

local function trimCache()
    local files = file.Find(CACHE_DIR .. "/*.jpg", "DATA", "dateasc")

    if not files or #files <= CACHE_MAX_FILES then return end

    for i = 1, #files - CACHE_KEEP_FILES do
        file.Delete(CACHE_DIR .. "/" .. files[i])
    end
end

timer.Create("DuckIFruit.MediaPump", 0.05, 0, Media.Pump)
timer.Create("DuckIFruit.MediaTrim", CACHE_CHECK_INTERVAL, 0, trimCache)
timer.Simple(5, trimCache)

Media.Upload = Media.Upload or {}

local Upload = Media.Upload

local function readLimit(kind)
    return Media.Limits[kind]
end

local function buildQueue(request)
    local queue = {}

    for part, chunks in pairs({ [0] = request.thumbChunks, [1] = request.fullChunks }) do
        for index, data in ipairs(chunks) do
            queue[#queue + 1] = { part = part, index = index, count = #chunks, data = data }
        end
    end

    table.sort(queue, function(a, b)
        if a.part ~= b.part then return a.part < b.part end

        return a.index < b.index
    end)

    return queue
end

local MAX_QUEUED_UPLOADS = 3
local MAX_RETRIES = 2
local FINISH_TIMEOUT = 20

Upload.Pending = Upload.Pending or {}

local startNext

local function finishUpload(ok, message)
    Upload.State = nil

    if message and message ~= "" then
        Phone.Toast("Snapmatic", message)
    end

    startNext()

    return ok
end

local function sendBegin(request)
    net.Start("IFruit_UpBegin")
    net.WriteString(request.kind)
    net.WriteString(request.caption)
    net.WriteUInt(request.fullSize, 32)
    net.WriteUInt(request.thumbSize, 16)
    net.WriteUInt(request.frames or 0, 8)
    net.WriteUInt(request.fps or 0, 8)
    net.SendToServer()
end

local function beginSession(request, attempt)
    Upload.State = {
        request = request,
        stage = "waiting",
        queue = buildQueue(request),
        sentBytes = 0,
        totalBytes = request.fullSize + request.thumbSize,
        beganAt = RealTime(),
        attempt = attempt or 0,
    }

    sendBegin(request)
end

startNext = function()
    if Upload.State then return end

    local request = table.remove(Upload.Pending, 1)

    if request then
        beginSession(request)
    end
end

local function prepare(request)
    local limits = readLimit(request.kind)
    local thumb = file.Read(request.thumbPath, "DATA")
    local full = file.Read(request.fullPath, "DATA")

    if not limits or not thumb or not full then
        return false, Phone.L("upload.fileMissing")
    end

    if #full > limits.full or #thumb > limits.thumb then
        return false, Phone.L("upload.tooBig")
    end

    request.fullSize, request.thumbSize = #full, #thumb
    request.thumbChunks = Media.SplitChunks(thumb)
    request.fullChunks = Media.SplitChunks(full)

    return true
end

---@param request table { kind, caption, thumbPath, fullPath, frames, fps }
---@return boolean accepted
function Upload.Start(request)
    if #Upload.Pending >= MAX_QUEUED_UPLOADS then
        Phone.Toast("Snapmatic", Phone.L("upload.queueFull"))

        return false
    end

    local ok, problem = prepare(request)

    if not ok then
        Phone.Toast("Snapmatic", problem)
        return false
    end

    if Upload.State then
        Upload.Pending[#Upload.Pending + 1] = request
        Phone.Toast("Snapmatic", Phone.L("upload.queued"))

        return true
    end

    beginSession(request)

    return true
end

---@return number|nil fraction nil when nothing is being sent
function Upload.Progress()
    local state = Upload.State

    if not state then return nil end
    if state.stage == "waiting" then return 0 end

    return state.sentBytes / state.totalBytes
end

---@return number pending uploads waiting behind the current one
function Upload.QueueLength()
    return #Upload.Pending
end

local function sendNextChunk(state)
    local chunk = table.remove(state.queue, 1)

    if not chunk then
        state.stage = "finishing"
        state.finishedAt = RealTime()

        return
    end

    net.Start("IFruit_UpChunk")
    net.WriteUInt(chunk.part, 2)
    net.WriteUInt(chunk.index, 16)
    net.WriteUInt(chunk.count, 16)
    net.WriteUInt(#chunk.data, 16)
    net.WriteData(chunk.data, #chunk.data)
    net.SendToServer()

    state.sentBytes = state.sentBytes + #chunk.data
end

local function retryOrFail(state)
    if state.attempt >= MAX_RETRIES then
        finishUpload(false, Phone.L("upload.noAnswer"))

        return
    end

    beginSession(state.request, state.attempt + 1)
end

local function stalled(state, now)
    if state.stage == "waiting" then return now - state.beganAt > UPLOAD_ACK_TIMEOUT end
    if state.stage == "finishing" then return now - state.finishedAt > FINISH_TIMEOUT end

    return false
end

function Upload.Pump()
    local state = Upload.State

    if not state then return end

    if stalled(state, RealTime()) then
        retryOrFail(state)
        return
    end

    if state.stage == "sending" then
        sendNextChunk(state)
    end
end

net.Receive("IFruit_UpAck", function()
    local ok = net.ReadBool()
    local message = net.ReadString()
    local state = Upload.State

    if not state then return end

    if not ok then
        finishUpload(false, message)
        return
    end

    state.stage = "sending"
end)

net.Receive("IFruit_UpDone", function()
    local ok = net.ReadBool()
    local message = net.ReadString()

    net.ReadUInt(32)

    local state = Upload.State

    if not state then return end

    if not ok and state.stage == "sending" and state.attempt < MAX_RETRIES then
        beginSession(state.request, state.attempt + 1)
        return
    end

    finishUpload(ok, ok and Phone.L("upload.posted") or message)
end)

timer.Create("DuckIFruit.UploadPump", UPLOAD_CHUNK_INTERVAL, 0, Upload.Pump)
