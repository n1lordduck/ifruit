local Phone = DuckIFruit

Phone.Feeds = Phone.Feeds or {}
Phone.Feed = Phone.Feed or {}

local Feed = Phone.Feed

local PAGE_SIZE = 10
local REQUEST_SPACING = 0.4
local LOADING_TIMEOUT = 6

local function newFeed()
    return {
        posts = {},
        hasMore = true,
        loading = false,
        loaded = false,
        requestedAt = -1000,
    }
end

Phone.Feeds.photo = Phone.Feeds.photo or newFeed()
Phone.Feeds.reel = Phone.Feeds.reel or newFeed()

local function readBlob()
    local length = net.ReadUInt(16)
    local packed = net.ReadData(length)
    local json = util.Decompress(packed or "")

    if not json then return nil end

    return util.JSONToTable(json)
end

local function indexOf(posts, id)
    for index, post in ipairs(posts) do
        if post.id == id then return index end
    end
end

local function sortNewestFirst(posts)
    table.sort(posts, function(a, b) return a.id > b.id end)
end

local function requestPage(kind, beforeId)
    net.Start("IFruit_ReqFeed")
    net.WriteString(kind)
    net.WriteUInt(beforeId, 32)
    net.WriteUInt(PAGE_SIZE, 8)
    net.SendToServer()
end

---@param kind string photo or reel
---@return boolean requested
function Feed.RequestNext(kind)
    local feed = Phone.Feeds[kind]

    if not feed then return false end

    local now = RealTime()

    if feed.loading and now - feed.requestedAt > LOADING_TIMEOUT then
        feed.loading = false
    end

    if feed.loading or not feed.hasMore then return false end
    if now - feed.requestedAt < REQUEST_SPACING then return false end

    local last = feed.posts[#feed.posts]

    feed.loading = true
    feed.requestedAt = now

    requestPage(kind, last and last.id or 0)

    return true
end

---@param kind string
function Feed.Refresh(kind)
    local feed = Phone.Feeds[kind]

    if not feed then return end

    feed.hasMore = true
    feed.loading = true
    feed.requestedAt = RealTime()

    requestPage(kind, 0)
end

local function mergePage(feed, posts)
    for _, post in ipairs(posts) do
        if not indexOf(feed.posts, post.id) then
            feed.posts[#feed.posts + 1] = post
        end
    end

    sortNewestFirst(feed.posts)
end

net.Receive("IFruit_Feed", function()
    local data = readBlob()

    if not data then return end

    local feed = Phone.Feeds[data.kind]

    if not feed then return end

    mergePage(feed, data.posts or {})

    feed.hasMore = data.hasMore == true
    feed.loading = false
    feed.loaded = true
end)

net.Receive("IFruit_PostRemoved", function()
    local data = readBlob()

    if not data or not data.ids then return end

    for _, id in ipairs(data.ids) do
        for _, feed in pairs(Phone.Feeds) do
            local index = indexOf(feed.posts, id)

            if index then table.remove(feed.posts, index) end
        end

        Phone.Media.Forget(id)
    end
end)

net.Receive("IFruit_PostUpdate", function()
    local post = readBlob()

    if not post then return end

    local feed = Phone.Feeds[post.kind or "photo"]

    if not feed then return end

    local index = indexOf(feed.posts, post.id)

    if index then
        feed.posts[index] = post
        return
    end

    feed.posts[#feed.posts + 1] = post
    sortNewestFirst(feed.posts)

    if post.sid ~= Phone.MySid() then
        local key = post.kind == "reel" and "feed.postedReel" or "feed.postedPhoto"

        Phone.PushNotification("snapmatic", "Snapmatic", Phone.L(key, post.name), true)
    end
end)
