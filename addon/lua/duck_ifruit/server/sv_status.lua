local Phone = DuckIFruit
local Util = Phone.Util
local Media = Phone.Media

local STATUS_FILE = Util.DataDir .. "/statuses.json"
local CIRCLE_FILE = Util.DataDir .. "/circles.json"
local IMAGE_DIR = Util.DataDir .. "/status"

local MAX_ACTIVE_PER_PLAYER = 10
local MAX_TOTAL = 300
local MAX_FEED_ITEMS = 120
local MAX_VIEWS_PER_STATUS = 200
local MAX_VIEWS_SENT = 60
local MAX_CIRCLE_ENTRIES = 200
local TEXT_LIMIT = 150
local COLOR_COUNT = 8
local POST_COOLDOWN = 3
local SWEEP_SECONDS = 120
local SAVE_DELAY = 2
local SECONDS_PER_HOUR = 3600
local MIN_IMAGE_BYTES = 100

local NORMAL, FRIEND, CLOSE, BLOCKED = 0, 1, 2, 3
local EVERYONE, FRIENDS, CLOSE_FRIENDS = 0, 1, 2

file.CreateDir(IMAGE_DIR)

Phone.Circles = Phone.Circles or {}

local Circles = Phone.Circles

Circles.Level = { Normal = NORMAL, Friend = FRIEND, Close = CLOSE, Blocked = BLOCKED }

local Text = Phone.Text

local function decodeCircles(raw)
    local out = {}

    for owner, list in pairs(Text.DecodeSidMap(raw)) do
        out[owner] = Text.DecodeSidMap(list)
    end

    return out
end

local function encodeCircles(map)
    local out = {}

    for owner, list in pairs(map) do out[Text.KeyOf(owner)] = Text.EncodeSidMap(list) end

    return out
end

Phone.Circles.Encode, Phone.Circles.Decode = encodeCircles, decodeCircles

---@type table<string, table<string, number>> circles[owner][other] = level
local circles = decodeCircles(Util.ReadJson(CIRCLE_FILE, {}))

local store = Util.ReadJson(STATUS_FILE, { nextId = 1, list = {} })

local function scheduleSave(name, path, data)
    timer.Create("DuckIFruit.Save" .. name, SAVE_DELAY, 1, function()
        Util.WriteJson(path, data())
    end)
end

local function saveCircles()
    scheduleSave("Circles", CIRCLE_FILE, function() return encodeCircles(circles) end)
end

local function saveStatuses()
    scheduleSave("Statuses", STATUS_FILE, function() return store end)
end

---@param owner string player key of the person who keeps the list
---@param other string
---@return number level 0 normal, 1 friend, 2 close friend, 3 blocked
function Circles.Get(owner, other)
    local list = circles[owner]

    return list and list[other] or NORMAL
end

---@param a string
---@param b string
---@return boolean true when either of them blocked the other
function Circles.IsBlockedBetween(a, b)
    return Circles.Get(a, b) == BLOCKED or Circles.Get(b, a) == BLOCKED
end

local function countEntries(list)
    local total = 0

    for _ in pairs(list) do total = total + 1 end

    return total
end

local function readCircleChanges(ownKey)
    local changes = {}
    local count = math.min(net.ReadUInt(16), MAX_CIRCLE_ENTRIES)

    for _ = 1, count do
        local key = net.ReadString()
        local level = net.ReadUInt(2)

        if Util.IsPlayerKey(key) and key ~= ownKey then changes[key] = level end
    end

    return changes
end

net.Receive("IFruit_CircleSet", function(_, ply)
    if not Util.Cooldown(ply, "circles", 0.3) then return end

    local ownKey = Phone.PlayerKey(ply)
    local replace = net.ReadBool()
    local changes = readCircleChanges(ownKey)
    local list = replace and {} or (circles[ownKey] or {})

    for key, level in pairs(changes) do
        if level == NORMAL then
            list[key] = nil
        elseif list[key] or countEntries(list) < MAX_CIRCLE_ENTRIES then
            list[key] = level
        end
    end

    circles[ownKey] = next(list) and list or nil

    saveCircles()
end)

local function statusLifetime()
    return Phone.GetSetting("status.hours") * SECONDS_PER_HOUR
end

local function expired(status)
    return os.time() - status.at >= statusLifetime()
end

local function imagePath(id)
    return IMAGE_DIR .. "/" .. id .. ".jpg"
end

---@param viewerKey string
---@param status table
---@return boolean
function Phone.CanSeeStatus(viewerKey, status)
    if status.sid == viewerKey then return true end
    if Circles.IsBlockedBetween(status.sid, viewerKey) then return false end

    local level = Circles.Get(status.sid, viewerKey)

    if status.audience == EVERYONE then return true end
    if status.audience == FRIENDS then return level >= FRIEND end

    return level == CLOSE
end

local function findStatus(id)
    for _, status in ipairs(store.list) do
        if status.id == id then return status end
    end
end

local viewSets = setmetatable({}, { __mode = "k" })

local function viewSetOf(status)
    local set = viewSets[status]

    if set then return set end

    set = {}

    for _, view in ipairs(status.views) do set[view.sid] = true end

    viewSets[status] = set

    return set
end

local function hasViewed(status, key)
    return viewSetOf(status)[key] == true
end

local function removeStatus(status)
    for index, candidate in ipairs(store.list) do
        if candidate == status then
            table.remove(store.list, index)
            break
        end
    end

    if status.kind == "photo" then file.Delete(imagePath(status.id)) end
end

local function sweepExpired()
    for index = #store.list, 1, -1 do
        if expired(store.list[index]) then removeStatus(store.list[index]) end
    end

    saveStatuses()
end

timer.Create("DuckIFruit.StatusSweep", SWEEP_SECONDS, 0, sweepExpired)

local function viewsFor(status)
    local out = {}

    for index = #status.views, 1, -1 do
        out[#out + 1] = status.views[index]

        if #out >= MAX_VIEWS_SENT then break end
    end

    return out
end

local function describe(status, viewerKey)
    local item = {
        id = status.id,
        sid = status.sid,
        name = status.name,
        kind = status.kind,
        text = status.text,
        bg = status.bg,
        at = status.at,
        audience = status.audience,
        seen = status.sid == viewerKey or hasViewed(status, viewerKey),
    }

    if status.sid == viewerKey then
        item.views = viewsFor(status)
        item.viewCount = #status.views
    end

    return item
end

local function sendFeed(ply)
    local key = Phone.PlayerKey(ply)
    local items = {}

    for index = #store.list, 1, -1 do
        local status = store.list[index]

        if not expired(status) and Phone.CanSeeStatus(key, status) then
            items[#items + 1] = describe(status, key)

            if #items >= MAX_FEED_ITEMS then break end
        end
    end

    Util.SendJson("IFruit_StatusFeed", { items = items, now = os.time(), hours = Phone.GetSetting("status.hours") }, ply)
end

net.Receive("IFruit_StatusReq", function(_, ply)
    if not Util.Cooldown(ply, "statusReq", 1) then return end
    if not Phone.GetSetting("status.enabled") then return end

    sendFeed(ply)
end)

net.Receive("IFruit_StatusView", function(_, ply)
    if not Util.Cooldown(ply, "statusView", 0.1) then return end

    local status = findStatus(net.ReadUInt(32))
    local key = Phone.PlayerKey(ply)

    if not status or status.sid == key or expired(status) then return end
    if not Phone.CanSeeStatus(key, status) or hasViewed(status, key) then return end
    if #status.views >= MAX_VIEWS_PER_STATUS then return end

    status.views[#status.views + 1] = { sid = key, name = Phone.Nick(ply), at = os.time() }
    viewSetOf(status)[key] = true

    saveStatuses()
end)

net.Receive("IFruit_StatusImgReq", function(_, ply)
    if not Util.Cooldown(ply, "statusImg", 0.2) then return end

    local status = findStatus(net.ReadUInt(32))

    if not status or status.kind ~= "photo" or expired(status) then return end
    if not Phone.CanSeeStatus(Phone.PlayerKey(ply), status) then return end

    local data = file.Read(imagePath(status.id), "DATA")

    if not data or #data > Phone.ChatImage.MaxBytes then return end

    net.Start("IFruit_StatusImg")
    net.WriteUInt(status.id, 32)
    net.WriteUInt(#data, 16)
    net.WriteData(data, #data)
    net.Send(ply)
end)

local function sendResult(ply, ok, message)
    net.Start("IFruit_StatusResult")
    net.WriteBool(ok)
    net.WriteString(message or "")
    net.Send(ply)
end

local function dropOldestOf(key)
    local mine = {}

    for _, status in ipairs(store.list) do
        if status.sid == key then mine[#mine + 1] = status end
    end

    while #mine >= MAX_ACTIVE_PER_PLAYER do removeStatus(table.remove(mine, 1)) end
end

local function dropOldestOverall()
    while #store.list >= MAX_TOTAL do removeStatus(store.list[1]) end
end

local function notifyViewers(ply, status)
    for _, other in ipairs(player.GetAll()) do
        if other ~= ply and not Phone.IsAirplane(other) and Phone.CanSeeStatus(Phone.PlayerKey(other), status) then
            net.Start("IFruit_StatusPing")
            net.WriteString(status.name)
            net.Send(other)
        end
    end
end

local function readImage(ply)
    local length = net.ReadUInt(16)

    if length < MIN_IMAGE_BYTES or length > Phone.ChatImage.MaxBytes then return nil, Phone.LP(ply, "srv.fileTooBig") end

    local data = net.ReadData(length)

    if not data or #data ~= length or not Media.IsJpeg(data) then return nil, Phone.LP(ply, "srv.badImage") end

    local width, height = Media.JpegSize(data)

    if not width or width > Phone.ChatImage.Width or height > Phone.ChatImage.Height then return nil, Phone.LP(ply, "srv.badImage") end

    return data
end

local function create(ply, kind, text, bg, audience, data)
    local key = Phone.PlayerKey(ply)

    dropOldestOf(key)
    dropOldestOverall()

    local id = store.nextId

    store.nextId = id + 1

    local status = {
        id = id,
        sid = key,
        name = Phone.Nick(ply),
        kind = kind,
        text = text,
        bg = bg,
        at = os.time(),
        audience = audience,
        views = {},
    }

    store.list[#store.list + 1] = status

    if data then file.Write(imagePath(id), data) end

    saveStatuses()
    notifyViewers(ply, status)

    return status
end

net.Receive("IFruit_StatusPost", function(_, ply)
    if not Util.Cooldown(ply, "statusPost", POST_COOLDOWN) then return sendResult(ply, false, Phone.LP(ply, "srv.cooldown", POST_COOLDOWN)) end

    local kind = net.ReadString()
    local audience = math.min(net.ReadUInt(2), CLOSE_FRIENDS)
    local bg = net.ReadUInt(8) % COLOR_COUNT
    local text = Util.CleanText(net.ReadString(), TEXT_LIMIT)

    if not Phone.GetSetting("status.enabled") or Phone.IsAirplane(ply) then return sendResult(ply, false, Phone.LP(ply, "srv.statusOff")) end

    local allowed, reason = Phone.Moderation.Check(ply, text)

    if not allowed then return sendResult(ply, false, reason) end

    if kind == "text" then
        if text == "" then return sendResult(ply, false, Phone.LP(ply, "srv.statusEmpty")) end

        create(ply, "text", text, bg, audience)
        return sendResult(ply, true, "")
    end

    if kind ~= "photo" or not Phone.GetSetting("status.photos") then return sendResult(ply, false, Phone.LP(ply, "srv.statusOff")) end

    local data, problem = readImage(ply)

    if not data then return sendResult(ply, false, problem) end

    create(ply, "photo", text, bg, audience, data)
    sendResult(ply, true, "")
end)

net.Receive("IFruit_StatusDelete", function(_, ply)
    if not Util.Cooldown(ply, "statusDelete", 0.3) then return end

    local status = findStatus(net.ReadUInt(32))

    if not status or status.sid ~= Phone.PlayerKey(ply) then return end

    removeStatus(status)
    saveStatuses()
    sendFeed(ply)
end)

---@return table[] statuses the live list, do not modify
function Phone.AllStatuses()
    return store.list
end

local PUBLISHED = {
    ["status.enabled"] = "IFruitStatusEnabled",
    ["status.photos"] = "IFruitStatusPhotos",
}

local function publish(id)
    SetGlobalBool(PUBLISHED[id], Phone.GetSetting(id) == true)
end

local function publishAll()
    for id in pairs(PUBLISHED) do publish(id) end
end

hook.Add("DuckIFruitSettingChanged", "DuckIFruit.PublishStatus", function(id)
    if PUBLISHED[id] then publish(id) end
end)

hook.Add("InitPostEntity", "DuckIFruit.PublishStatusOnStart", publishAll)

timer.Simple(0, publishAll)
