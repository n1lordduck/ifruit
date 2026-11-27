local Phone = DuckIFruit
local Util = Phone.Util
local Media = Phone.Media

Phone.FeedStore = Phone.FeedStore or {}

local Store = Phone.FeedStore

local FEED_FILE = Util.DataDir .. "/feed.json"
local MEDIA_DIR = Util.DataDir .. "/media"
local LEGACY_IMAGE_DIR = Util.DataDir .. "/img"

local MAX_PAGE = 16
local DEFAULT_PAGE = 10
local SECONDS_PER_DAY = 86400
local BYTES_PER_MB = 1024 * 1024

local VALID_KINDS = { photo = true, reel = true }

file.CreateDir(MEDIA_DIR)

local feed = Util.ReadJson(FEED_FILE, { nextId = 1, posts = {} })

local knownNames = {}

local function rememberName(key, name)
    if key and name and name ~= "" then
        knownNames[key] = name
    end
end

local function seedNames()
    for _, post in ipairs(feed.posts) do
        rememberName(post.sid, post.name)

        for _, comment in ipairs(post.comments or {}) do
            rememberName(comment.sid, comment.name)
        end
    end
end

seedNames()

local function refreshOnlineNames()
    for _, ply in ipairs(player.GetAll()) do
        rememberName(Phone.PlayerKey(ply), Phone.Nick(ply))
    end
end

---@param key string player key
---@return string|nil
function Store.NameOf(key)
    return knownNames[key]
end

local function renamedComments(comments)
    local out = {}

    for i, comment in ipairs(comments or {}) do
        out[i] = { name = knownNames[comment.sid] or comment.name, sid = comment.sid, text = comment.text }
    end

    return out
end

---@param post table
---@return table copy with current player names, the stored post is untouched
function Store.WithNames(post)
    refreshOnlineNames()

    local copy = table.Copy(post)

    copy.name = knownNames[post.sid] or post.name
    copy.comments = renamedComments(post.comments)

    return copy
end

local function namedList(posts)
    local out = {}

    for i, post in ipairs(posts) do
        out[i] = Store.WithNames(post)
    end

    return out
end

hook.Add("PlayerInitialSpawn", "DuckIFruit.RememberName", function(ply)
    rememberName(Phone.PlayerKey(ply), Phone.Nick(ply))
end)

local function scheduleSave()
    timer.Create("DuckIFruit.SaveFeed", 2, 1, function()
        Util.WriteJson(FEED_FILE, feed)
    end)
end

hook.Add("ShutDown", "DuckIFruit.FlushFeed", function()
    if timer.Exists("DuckIFruit.SaveFeed") then Util.WriteJson(FEED_FILE, feed) end
end)

local function kindOf(post)
    return post.kind or "photo"
end

local function postBytes(post)
    return (post.fullSize or 0) + (post.thumbSize or 0)
end

local function mediaPath(id, variant)
    return MEDIA_DIR .. "/" .. Media.FileName(id, variant)
end

local function findPost(id)
    for _, post in ipairs(feed.posts) do
        if post.id == id then return post end
    end
end

local function deletePostFiles(post)
    file.Delete(mediaPath(post.id, Media.Variant.Thumb))
    file.Delete(mediaPath(post.id, Media.Variant.Full))
    file.Delete(LEGACY_IMAGE_DIR .. "/" .. post.id .. ".jpg")
end

local function announceRemoval(ids)
    if #ids == 0 then return end

    Util.SendJson("IFruit_PostRemoved", { ids = ids })
end

---@param id number
---@return table|nil
function Store.Find(id)
    return findPost(id)
end

---@return table[] posts oldest first, the live list: do not modify
function Store.All()
    return feed.posts
end

---@param id number
---@param variant number
---@return string|nil data
function Store.ReadMedia(id, variant)
    local data = file.Read(mediaPath(id, variant), "DATA")

    if data then return data end

    local post = findPost(id)

    if not post or post.thumbSize then return nil end

    return file.Read(LEGACY_IMAGE_DIR .. "/" .. id .. ".jpg", "DATA")
end

---@return table stats { posts, photos, reels, bytes, oldest, newest }
function Store.Stats()
    local stats = { posts = #feed.posts, photos = 0, reels = 0, bytes = 0, oldest = nil, newest = nil }

    for _, post in ipairs(feed.posts) do
        stats.bytes = stats.bytes + postBytes(post)
        stats[kindOf(post) == "reel" and "reels" or "photos"] = stats[kindOf(post) == "reel" and "reels" or "photos"] + 1
        stats.oldest = math.min(stats.oldest or post.time, post.time)
        stats.newest = math.max(stats.newest or post.time, post.time)
    end

    return stats
end

---@param predicate function(post): boolean
---@return table[] matches
function Store.Select(predicate)
    local matches = {}

    for _, post in ipairs(feed.posts) do
        if predicate(post) then
            matches[#matches + 1] = post
        end
    end

    return matches
end

---@param posts table[] posts to remove
---@return number count
---@return number bytes
function Store.RemovePosts(posts)
    local doomed, ids, bytes = {}, {}, 0

    for _, post in ipairs(posts) do
        doomed[post.id] = post
    end

    for index = #feed.posts, 1, -1 do
        local post = feed.posts[index]

        if doomed[post.id] then
            table.remove(feed.posts, index)
            deletePostFiles(post)

            ids[#ids + 1] = post.id
            bytes = bytes + postBytes(post)
        end
    end

    if #ids > 0 then
        scheduleSave()
        announceRemoval(ids)
    end

    return #ids, bytes
end

local function oldestFirst(a, b)
    return a.time < b.time or (a.time == b.time and a.id < b.id)
end

local function expiredPosts()
    local days = Phone.GetSetting("feed.retentionDays")

    if days <= 0 then return {} end

    local limit = os.time() - days * SECONDS_PER_DAY

    return Store.Select(function(post) return post.time < limit end)
end

local function overPlayerLimit()
    local limit = Phone.GetSetting("feed.maxPerPlayer")

    if limit <= 0 then return {} end

    local byPlayer, doomed = {}, {}

    for _, post in ipairs(feed.posts) do
        byPlayer[post.sid] = byPlayer[post.sid] or {}
        table.insert(byPlayer[post.sid], post)
    end

    for _, posts in pairs(byPlayer) do
        table.sort(posts, oldestFirst)

        for i = 1, #posts - limit do
            doomed[#doomed + 1] = posts[i]
        end
    end

    return doomed
end

local function overCountLimit()
    local excess = #feed.posts - Phone.GetSetting("feed.maxPosts")

    if excess <= 0 then return {} end

    local sorted = table.Copy(feed.posts)

    table.sort(sorted, oldestFirst)

    return { unpack(sorted, 1, excess) }
end

local function overStorageLimit()
    local cap = Phone.GetSetting("feed.maxStorageMB") * BYTES_PER_MB
    local sorted = table.Copy(feed.posts)
    local total, doomed = 0, {}

    for _, post in ipairs(sorted) do
        total = total + postBytes(post)
    end

    table.sort(sorted, oldestFirst)

    for _, post in ipairs(sorted) do
        if total <= cap then break end

        doomed[#doomed + 1] = post
        total = total - postBytes(post)
    end

    return doomed
end

local RULES = {
    { label = "validade", select = expiredPosts },
    { label = "per-player limit", select = overPlayerLimit },
    { label = "post limit", select = overCountLimit },
    { label = "storage limit", select = overStorageLimit },
}

---@return table summary list of { label, count, bytes } for the rules that removed something
function Store.Enforce()
    local summary = {}

    for _, rule in ipairs(RULES) do
        local count, bytes = Store.RemovePosts(rule.select())

        if count > 0 then
            summary[#summary + 1] = { label = rule.label, count = count, bytes = bytes }
            Phone.Audit(nil, "retencao", string.format("%s: %d posts, %d bytes", rule.label, count, bytes))
        end
    end

    return summary
end

---@param ply Player
---@param request table { kind, caption, frames, fps }
---@param thumbData string
---@param fullData string
---@return table post
function Store.Create(ply, request, thumbData, fullData)
    local width, height = Media.JpegSize(fullData)

    local post = {
        id = feed.nextId,
        kind = request.kind,
        sid = Phone.PlayerKey(ply),
        name = Phone.Nick(ply),
        caption = request.caption,
        time = os.time(),
        likes = {},
        comments = {},
        w = width,
        h = height,
        fullSize = #fullData,
        thumbSize = #thumbData,
        frames = request.frames,
        fps = request.fps,
    }

    feed.nextId = feed.nextId + 1
    feed.posts[#feed.posts + 1] = post

    file.Write(mediaPath(post.id, Media.Variant.Thumb), thumbData)
    file.Write(mediaPath(post.id, Media.Variant.Full), fullData)

    scheduleSave()
    Store.Enforce()

    if findPost(post.id) then
        Util.SendJson("IFruit_PostUpdate", Store.WithNames(post))
    end

    return post
end

---@param kind string
---@param beforeId number 0 means from the newest
---@param limit number
---@return table[] posts
---@return boolean hasMore
function Store.Page(kind, beforeId, limit)
    local posts, hasMore = {}, false

    for i = #feed.posts, 1, -1 do
        local post = feed.posts[i]
        local newer = beforeId ~= 0 and post.id >= beforeId

        if not newer and kindOf(post) == kind then
            if #posts >= limit then
                hasMore = true
                break
            end

            posts[#posts + 1] = post
        end
    end

    return posts, hasMore
end

---@param key string player key
---@return table summary { posts, comments, likes }
function Store.CountFor(key)
    local summary = { posts = 0, comments = 0, likes = 0 }

    for _, post in ipairs(feed.posts) do
        if post.sid == key then summary.posts = summary.posts + 1 end
        if table.HasValue(post.likes or {}, key) then summary.likes = summary.likes + 1 end

        for _, comment in ipairs(post.comments or {}) do
            if comment.sid == key then summary.comments = summary.comments + 1 end
        end
    end

    return summary
end

---@param key string player key
---@return table summary { posts, comments, likes } what was removed
function Store.ForgetPlayer(key)
    local removed = Store.CountFor(key)

    Store.RemovePosts(Store.Select(function(post) return post.sid == key end))

    for _, post in ipairs(feed.posts) do
        table.RemoveByValue(post.likes, key)

        for index = #post.comments, 1, -1 do
            if post.comments[index].sid == key then
                table.remove(post.comments, index)
            end
        end
    end

    scheduleSave()
    Phone.Moderation.Forget(key)

    return removed
end

local function sendPage(ply, kind, beforeId, limit)
    local posts, hasMore = Store.Page(kind, beforeId, limit)

    posts = namedList(posts)

    while #posts > 0 do
        local payload = { kind = kind, beforeId = beforeId, posts = posts, hasMore = hasMore }

        if Util.SendJson("IFruit_Feed", payload, ply) then return end

        table.remove(posts)
        hasMore = true
    end

    Util.SendJson("IFruit_Feed", { kind = kind, beforeId = beforeId, posts = {}, hasMore = false }, ply)
end

local function toggleLike(post, key)
    if table.HasValue(post.likes, key) then
        table.RemoveByValue(post.likes, key)
    else
        post.likes[#post.likes + 1] = key
    end
end

net.Receive("IFruit_ReqFeed", function(_, ply)
    if not Util.Cooldown(ply, "feed", 0.25) then return end

    local kind = net.ReadString()
    local beforeId = net.ReadUInt(32)
    local limit = math.Clamp(net.ReadUInt(8), 1, MAX_PAGE)

    if not VALID_KINDS[kind] then return end

    sendPage(ply, kind, beforeId, limit == 0 and DEFAULT_PAGE or limit)
end)

net.Receive("IFruit_Like", function(_, ply)
    if not Util.Cooldown(ply, "like", 0.3) then return end
    if not Phone.GetSetting("feed.likesEnabled") then return end
    if Phone.Moderation.IsBlocked(ply) then return end

    local post = findPost(net.ReadUInt(32))

    if not post then return end

    toggleLike(post, Phone.PlayerKey(ply))
    scheduleSave()

    Util.SendJson("IFruit_PostUpdate", Store.WithNames(post))
end)

net.Receive("IFruit_DeletePost", function(_, ply)
    if not Util.Cooldown(ply, "deletePost", 1) then return end

    local post = findPost(net.ReadUInt(32))

    if not post or post.sid ~= Phone.PlayerKey(ply) then return end

    Store.RemovePosts({ post })
end)

net.Receive("IFruit_Comment", function(_, ply)
    if not Util.Cooldown(ply, "comment", 2) then return end
    if not Phone.GetSetting("feed.commentsEnabled") then return end

    local post = findPost(net.ReadUInt(32))
    local text = Util.CleanText(net.ReadString(), 120)

    if not post or text == "" then return end
    if not Phone.Moderation.Check(ply, text) then return end

    rememberName(Phone.PlayerKey(ply), Phone.Nick(ply))

    post.comments[#post.comments + 1] = { name = Phone.Nick(ply), sid = Phone.PlayerKey(ply), text = text }

    while #post.comments > Phone.GetSetting("feed.maxComments") do
        table.remove(post.comments, 1)
    end

    scheduleSave()

    Util.SendJson("IFruit_PostUpdate", Store.WithNames(post))
end)

timer.Create("DuckIFruit.RetentionSweep", 60, 0, function()
    local interval = Phone.GetSetting("retention.sweepMinutes") * 60
    local now = CurTime()

    if now < (Store.NextSweep or 0) then return end

    Store.NextSweep = now + interval
    Store.Enforce()
end)
