local Phone = DuckIFruit
local Media = Phone.Media

Phone.Reel = Phone.Reel or {}

local Reel = Phone.Reel
local Layout = Media.Reel

local REELS_DIR = "duck_ifruit/reels"
local THUMBS_DIR = REELS_DIR .. "/thumbs"
local MAX_QUALITY, MIN_QUALITY = 45, 12
local QUALITY_STEP_DOWN = 3
local QUALITY_STEP_UP = 3
local COMFORT_RATIO = 0.6
local MAX_ENCODE_ATTEMPTS = 6
local SIZE_EXPONENT = 0.8

file.CreateDir("duck_ifruit")
file.CreateDir(REELS_DIR)
file.CreateDir(THUMBS_DIR)

local screenCopy = CreateMaterial("IFruitReelScreen", "UnlitGeneric", {
    ["$basetexture"] = "_rt_FullFrameFB",
    ["$vertexcolor"] = 1,
    ["$vertexalpha"] = 1,
})

local function atlasTarget()
    return GetRenderTarget("IFruitReelAtlas", Layout.AtlasWidth, Layout.AtlasHeight)
end

---@return string
function Reel.Dir()
    return REELS_DIR
end

---@param name string
---@return string
function Reel.ThumbPath(name)
    return THUMBS_DIR .. "/" .. name
end

---@param name string
---@return number frames
---@return number fps
function Reel.ParseName(name)
    local frames, fps = string.match(name, "^%d+_(%d+)_(%d+)%.jpg$")

    return tonumber(frames) or 0, tonumber(fps) or Layout.Fps
end

---@return string[]
function Reel.List()
    return file.Find(REELS_DIR .. "/*.jpg", "DATA", "datedesc") or {}
end

---@return boolean
function Reel.IsRecording()
    return Reel.State ~= nil
end

---@return number seconds
---@return number maxSeconds
function Reel.Elapsed()
    local state = Reel.State

    if not state then return 0, Layout.MaxFrames / Layout.Fps end

    return state.frames / Layout.Fps, Layout.MaxFrames / Layout.Fps
end

function Reel.Start()
    if Reel.State or Reel.Job then return end

    render.PushRenderTarget(atlasTarget())
    render.Clear(0, 0, 0, 255, true, true)
    render.PopRenderTarget()

    Reel.State = {
        frames = 0,
        nextFrame = RealTime(),
        startedAt = os.time(),
        stopRequested = false,
    }
end

function Reel.Stop()
    if Reel.State then
        Reel.State.stopRequested = true
    end
end

local function cropRegion()
    local screenWidth, screenHeight = ScrW(), ScrH()
    local cropWidth = screenHeight * Layout.CellWidth / Layout.CellHeight
    local left = (screenWidth - cropWidth) / 2

    return left / screenWidth, (left + cropWidth) / screenWidth
end

local function drawFrame(frameIndex)
    local column = frameIndex % Layout.Columns
    local row = math.floor(frameIndex / Layout.Columns)
    local u0, u1 = cropRegion()

    render.CopyRenderTargetToTexture(render.GetScreenEffectTexture())
    render.PushRenderTarget(atlasTarget())
    cam.Start2D()

    surface.SetMaterial(screenCopy)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawTexturedRectUV(column * Layout.CellWidth, row * Layout.CellHeight, Layout.CellWidth, Layout.CellHeight, u0, 0, u1, 1)

    cam.End2D()
    render.PopRenderTarget()
end

local function captureAtlas(quality)
    render.PushRenderTarget(atlasTarget())

    local data = render.Capture({
        format = "jpeg",
        quality = quality,
        x = 0,
        y = 0,
        w = Layout.AtlasWidth,
        h = Layout.AtlasHeight,
    })

    render.PopRenderTarget()

    return data
end

local function saveThumb(name)
    local frameWidth = Layout.CellWidth / Layout.AtlasWidth
    local frameHeight = Layout.CellHeight / Layout.AtlasHeight

    Phone.Thumbs.Make({
        source = REELS_DIR .. "/" .. name,
        dest = Reel.ThumbPath(name),
        width = Media.ReelThumb.width,
        height = Media.ReelThumb.height,
        uv = { 0, 0, frameWidth, frameHeight },
    })
end

---@return boolean
function Reel.IsProcessing()
    return Reel.Job ~= nil
end

local function nextQuality(job, size)
    local scaled = math.floor(job.quality * (job.limit / size) ^ SIZE_EXPONENT)

    return math.max(MIN_QUALITY, math.min(job.quality - QUALITY_STEP_DOWN, scaled))
end

local function rememberQuality(job, size)
    local roomy = size < job.limit * COMFORT_RATIO

    Reel.Quality = math.min(MAX_QUALITY, job.quality + (roomy and QUALITY_STEP_UP or 0))
end

local function abortJob(message)
    Reel.Job = nil
    Phone.Toast("Reel", message)
end

local function completeJob(job, data)
    local name = string.format("%d_%d_%d.jpg", os.time(), job.frames, Layout.Fps)

    Reel.Job = nil
    rememberQuality(job, #data)

    file.Write(REELS_DIR .. "/" .. name, data)
    saveThumb(name)

    surface.PlaySound("npc/scanner/scanner_photo1.wav")
    Phone.Toast(Phone.L("reel.saved"), Phone.L("reel.saveHint"))
end

local function encodeStep(job)
    job.attempts = job.attempts + 1

    local data = captureAtlas(job.quality)

    if data and #data <= job.limit then
        completeJob(job, data)
        return
    end

    local exhausted = job.attempts >= MAX_ENCODE_ATTEMPTS or job.quality <= MIN_QUALITY

    if not data or exhausted then
        abortJob(Phone.L("reel.tooBig"))
        return
    end

    job.quality = nextQuality(job, #data)
end

local function finish(state)
    Reel.State = nil

    if state.frames < Layout.MinFrames then
        Phone.Toast("Reel", Phone.L("reel.tooShort"))
        return
    end

    Reel.Quality = Reel.Quality or MAX_QUALITY

    Reel.Job = {
        frames = state.frames,
        quality = Reel.Quality,
        limit = Media.Limits.reel.full,
        attempts = 0,
    }

    Phone.Toast("Reel", Phone.L("reel.processing"))
end

hook.Add("PostRender", "DuckIFruit.RecordReel", function()
    local state = Reel.State

    if Reel.Job then
        encodeStep(Reel.Job)
        return
    end

    if not state then return end

    local now = RealTime()

    if now >= state.nextFrame and state.frames < Layout.MaxFrames and not state.stopRequested then
        drawFrame(state.frames)

        state.frames = state.frames + 1
        state.nextFrame = math.max(state.nextFrame + 1 / Layout.Fps, now - 1 / Layout.Fps)
    end

    if state.stopRequested or state.frames >= Layout.MaxFrames then
        finish(state)
    end
end)
