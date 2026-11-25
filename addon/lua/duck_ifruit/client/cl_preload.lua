local Phone = DuckIFruit
local Media = Phone.Media

Phone.Preload = Phone.Preload or {}

local Preload = Phone.Preload

local THUMB_COUNT = 10
local FULL_COUNT = { reel = 4, photo = 3 }
local KINDS = { "reel", "photo" }
local TICK = 0.4
local BATCH = 3
local FEED_SPACING = 0.6
local MAX_TICKS = 300

local started = false
local ticks = 0

local function enabled()
    return GetConVar("ifruit_preload"):GetBool()
end

local function jobList()
    local list = {}

    for _, kind in ipairs(KINDS) do
        local posts = Phone.Feeds[kind].posts

        for index = 1, math.min(THUMB_COUNT, #posts) do
            list[#list + 1] = { id = posts[index].id, variant = Media.Variant.Thumb }
        end
    end

    for index = 1, math.max(FULL_COUNT.reel, FULL_COUNT.photo) do
        for _, kind in ipairs(KINDS) do
            local post = Phone.Feeds[kind].posts[index]

            if post and index <= FULL_COUNT[kind] then
                list[#list + 1] = { id = post.id, variant = Media.Variant.Full }
            end
        end
    end

    return list
end

---@return table[] jobs that are still missing, most important first
function Preload.Pending()
    local pending = {}

    for _, job in ipairs(jobList()) do
        if Media.Entry(job.id, job.variant).state ~= "ready" then
            pending[#pending + 1] = job
        end
    end

    return pending
end

local function feedsLoaded()
    for _, kind in ipairs(KINDS) do
        if not Phone.Feeds[kind].loaded then return false end
    end

    return true
end

local function stopTicking()
    timer.Remove("DuckIFruit.PreloadTick")
end

local function tick()
    ticks = ticks + 1

    if not enabled() or ticks > MAX_TICKS then
        stopTicking()
        return
    end

    local pending = Preload.Pending()

    if #pending == 0 and feedsLoaded() then
        stopTicking()
        return
    end

    for index = 1, math.min(BATCH, #pending) do
        Media.Prefetch(pending[index].id, pending[index].variant, Media.BackgroundPriority())
    end
end

local function requestFeeds()
    for order, kind in ipairs(KINDS) do
        local feed = Phone.Feeds[kind]

        if not feed.loaded and not feed.loading then
            timer.Simple((order - 1) * FEED_SPACING, function()
                Phone.Feed.Refresh(kind)
            end)
        end
    end
end

---@return boolean running
function Preload.Kick()
    if not enabled() then return false end

    ticks = 0

    requestFeeds()
    timer.Create("DuckIFruit.PreloadTick", TICK, 0, tick)

    return true
end

hook.Add("InitPostEntity", "DuckIFruit.PreloadStart", function()
    if started then return end

    started = true

    local delay = math.max(0, GetConVar("ifruit_preloaddelay"):GetFloat())

    timer.Simple(delay, Preload.Kick)
end)

hook.Add("DuckIFruitOpened", "DuckIFruit.PreloadResume", function()
    if started then Preload.Kick() end
end)
