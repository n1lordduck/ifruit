local Phone = DuckIFruit

local CACHE_DIR = "duck_ifruit/cache"
local PHOTO_DIR = "duck_ifruit/photos"

file.CreateDir("duck_ifruit")
file.CreateDir(CACHE_DIR)
file.CreateDir(PHOTO_DIR)

Phone.Videos = Phone.Videos or {}
Phone.Threads = Phone.Threads or {}
Phone.ChatHist = Phone.ChatHist or {}
Phone.ChatNames = Phone.ChatNames or {}
Phone.ChatUnread = Phone.ChatUnread or {}
Phone.Typing = Phone.Typing or {}
Phone.PhotoMats = Phone.PhotoMats or {}

local function readBlob()
    local len = net.ReadUInt(16)
    local packed = net.ReadData(len)
    local json = util.Decompress(packed or "")
    if not json then return nil end

    return util.JSONToTable(json)
end

local function isOpenApp(id)
    return Phone.Current and Phone.Current.Id == id
end

local function chatAllowed()
    return not Phone.Sys.Get("airplane")
end

function Phone.MySid()
    return Phone.PlayerKey(LocalPlayer())
end

function Phone.RequestVideos()
    net.Start("IFruit_ReqVideos")
    net.SendToServer()
end

local CHAT_DIR = "duck_ifruit/chats"
local CHAT_MEDIA_DIR = "duck_ifruit/chatmedia"
local MAX_STORED = 300
local MEDIA_MAX_FILES = 250
local MEDIA_KEEP_FILES = 200
local PENDING_IMAGE_LIFETIME = 60

file.CreateDir(CHAT_DIR)
file.CreateDir(CHAT_MEDIA_DIR)

---@param name string chat image file name
---@return string
function Phone.ChatMediaPath(name)
    return CHAT_MEDIA_DIR .. "/" .. name
end

local function forgetChatImage(name)
    file.Delete(Phone.ChatMediaPath(name))

    if Phone.ForgetChatImage then Phone.ForgetChatImage(name) end
end

local function chatPath(otherSid)
    return CHAT_DIR .. "/" .. Phone.MySid() .. "_" .. otherSid .. ".json"
end

function Phone.LoadChat(sid)
    local raw = file.Read(chatPath(sid), "DATA")
    local data = raw and util.JSONToTable(raw) or {}

    Phone.ChatHist[sid] = data.msgs or {}
    Phone.ChatNames[sid] = data.name or Phone.ChatNames[sid] or sid
    Phone.ChatUnread[sid] = data.unread or 0
end

function Phone.SaveChat(sid)
    local msgs = Phone.ChatHist[sid] or {}

    while #msgs > MAX_STORED do
        local removed = table.remove(msgs, 1)

        if removed.img then forgetChatImage(removed.img) end
    end

    file.Write(chatPath(sid), util.TableToJSON({ name = Phone.ChatNames[sid] or sid, msgs = msgs, unread = Phone.ChatUnread[sid] or 0 }))
end

---@param sid string other player key
---@return number images deleted along with the conversation
function Phone.DeleteChat(sid)
    Phone.LoadChat(sid)

    local images = 0

    for _, msg in ipairs(Phone.ChatHist[sid]) do
        if msg.img then
            forgetChatImage(msg.img)
            images = images + 1
        end
    end

    file.Delete(chatPath(sid))

    Phone.Unread = math.max(0, Phone.Unread - (Phone.ChatUnread[sid] or 0))
    Phone.ChatUnread[sid] = nil
    Phone.ChatHist[sid] = nil
    Phone.ChatNames[sid] = nil

    return images
end

function Phone.IsOnline(sid)
    return IsValid(Phone.FindPlayer(sid))
end

function Phone.RequestChat(sid)
    Phone.LoadChat(sid)
end

local threadCache = {}

local function readThread(fileName)
    local sid = string.match(fileName, "^%d+_(%d+)%.json$")
    if not sid then return nil end

    local path = CHAT_DIR .. "/" .. fileName
    local modified = file.Time and file.Time(path, "DATA")
    local cached = threadCache[fileName]

    if cached and modified and cached.modified == modified then
        cached.thread.online = Phone.IsOnline(sid)

        return cached.thread
    end

    local thread = Phone.ParseThread(sid, file.Read(path, "DATA"))

    threadCache[fileName] = modified and thread and { modified = modified, thread = thread } or nil

    return thread
end

function Phone.ParseThread(sid, raw)
    local data = raw and util.JSONToTable(raw)
    local last = data and data.msgs and data.msgs[#data.msgs]
    if not last then return nil end

    local preview = last.t

    if preview == "" and last.img then preview = Phone.L("whatup.photoPreview") end

    return { sid = sid, name = data.name or sid, last = preview, ts = last.ts, online = Phone.IsOnline(sid), unread = data.unread or 0 }
end

function Phone.RequestThreads()
    local out = {}

    for _, fileName in ipairs(file.Find(CHAT_DIR .. "/" .. Phone.MySid() .. "_*.json", "DATA")) do
        local thread = readThread(fileName)
        if thread then out[#out + 1] = thread end
    end

    table.sort(out, function(a, b) return a.ts > b.ts end)
    Phone.Threads = out
end


function Phone.SendMessage(sid, text)
    if not chatAllowed() then
        Phone.Toast("WhatUp", Phone.L("whatup.airplane"))
        return
    end

    net.Start("IFruit_Msg")
    net.WriteString(sid)
    net.WriteString(text)
    net.SendToServer()
end

function Phone.SendLike(id)
    net.Start("IFruit_Like")
    net.WriteUInt(id, 32)
    net.SendToServer()
end

function Phone.SendDeletePost(id)
    net.Start("IFruit_DeletePost")
    net.WriteUInt(id, 32)
    net.SendToServer()
end

function Phone.SendComment(id, text)
    net.Start("IFruit_Comment")
    net.WriteUInt(id, 32)
    net.WriteString(text)
    net.SendToServer()
end

function Phone.PhotoPath(name)
    return PHOTO_DIR .. "/" .. name
end

local THUMB_PHOTO_DIR = PHOTO_DIR .. "/thumbs"

file.CreateDir(THUMB_PHOTO_DIR)

Phone.LocalMaterials = Phone.LocalMaterials or {}

---@param path string path under the data folder
---@return IMaterial
function Phone.LocalMaterial(path)
    if not Phone.LocalMaterials[path] then
        Phone.LocalMaterials[path] = Material("../data/" .. path, "smooth noclamp")
    end

    return Phone.LocalMaterials[path]
end

---@param name string
---@return string
function Phone.PhotoThumbPath(name)
    return THUMB_PHOTO_DIR .. "/" .. name
end

local function ensureThumb(source, dest, spec, callback)
    if file.Exists(dest, "DATA") then
        callback(true)

        return
    end

    Phone.Thumbs.Make({
        source = source,
        dest = dest,
        width = spec.width,
        height = spec.height,
        uv = spec.uv,
        callback = callback,
    })
end

---@param name string photo file name
---@param caption string
function Phone.PostPhoto(name, caption)
    local source = Phone.PhotoPath(name)
    local thumb = Phone.PhotoThumbPath(name)

    ensureThumb(source, thumb, Phone.Media.PhotoThumb, function(ok)
        if not ok then
            Phone.Toast("Snapmatic", Phone.L("net.photoFailed"))

            return
        end

        Phone.Media.Upload.Start({ kind = "photo", caption = caption, thumbPath = thumb, fullPath = source })
    end)
end

---@param name string reel file name
---@param caption string
function Phone.PostReel(name, caption)
    local frames, fps = Phone.Reel.ParseName(name)
    local layout = Phone.Media.Reel
    local spec = {
        width = Phone.Media.ReelThumb.width,
        height = Phone.Media.ReelThumb.height,
        uv = { 0, 0, layout.CellWidth / layout.AtlasWidth, layout.CellHeight / layout.AtlasHeight },
    }
    local source = Phone.Reel.Dir() .. "/" .. name
    local thumb = Phone.Reel.ThumbPath(name)

    ensureThumb(source, thumb, spec, function(ok)
        if not ok then
            Phone.Toast("Snapmatic", Phone.L("net.reelFailed"))

            return
        end

        Phone.Media.Upload.Start({
            kind = "reel",
            caption = caption,
            thumbPath = thumb,
            fullPath = source,
            frames = frames,
            fps = fps,
        })
    end)
end

function Phone.ListPhotos()
    local files = file.Find(PHOTO_DIR .. "/*.jpg", "DATA", "datedesc")
    return files or {}
end

function Phone.GetPhotoMat(name)
    if not Phone.PhotoMats[name] then
        Phone.PhotoMats[name] = Material("../data/" .. PHOTO_DIR .. "/" .. name, "smooth noclamp")
    end

    return Phone.PhotoMats[name]
end

function Phone.PhotoFilter(name)
    return string.match(name, "_(%a+)%.jpg$") or "normal"
end

net.Receive("IFruit_Videos", function()
    Phone.Videos = readBlob() or {}
end)

local function rememberSender(fromSid, otherSid, fromName, toSid)
    local mine = Phone.MySid()

    if fromSid ~= mine then
        Phone.ChatNames[otherSid] = fromName
        return
    end

    local other = Phone.FindPlayer(toSid)

    if IsValid(other) then Phone.ChatNames[otherSid] = Phone.Nick(other) end
end

local function sendReceipt(netName, sid, ts)
    if not chatAllowed() then return end

    net.Start(netName)
    net.WriteString(sid)
    net.WriteUInt(ts, 32)
    net.SendToServer()
end

---@param sid string conversation the user is looking at
function Phone.MarkChatRead(sid)
    local unread = Phone.ChatUnread[sid] or 0
    local history = Phone.ChatHist[sid] or {}
    local mine = Phone.MySid()

    Phone.Unread = math.max(0, Phone.Unread - unread)
    Phone.ChatUnread[sid] = 0

    if unread > 0 then Phone.SaveChat(sid) end

    if not GetConVar("ifruit_readreceipts"):GetBool() then return end

    for index = #history, 1, -1 do
        if history[index].f ~= mine then
            sendReceipt("IFruit_ChatRead", sid, history[index].ts)
            return
        end
    end
end

local function rebuildUnreadTotal()
    local total = 0

    for _, fileName in ipairs(file.Find(CHAT_DIR .. "/" .. Phone.MySid() .. "_*.json", "DATA")) do
        local raw = file.Read(CHAT_DIR .. "/" .. fileName, "DATA")
        local data = raw and util.JSONToTable(raw)

        total = total + (data and tonumber(data.unread) or 0)
    end

    Phone.Unread = total
end

Phone.OnReady(rebuildUnreadTotal)

local RECEIPT_RANK = { [1] = 1, [2] = 2 }

---@param peer string conversation the receipt belongs to
---@param ts number messages of mine up to this time
---@param status number 1 delivered, 2 read
function Phone.ApplyReceipt(peer, ts, status)
    Phone.LoadChat(peer)

    local mine, changed = Phone.MySid(), false

    for _, message in ipairs(Phone.ChatHist[peer]) do
        if message.f == mine and message.ts <= ts and (message.s or 0) < RECEIPT_RANK[status] then
            message.s = status
            changed = true
        end
    end

    if changed then Phone.SaveChat(peer) end
end

net.Receive("IFruit_ChatStatus", function()
    local peer = net.ReadString()
    local ts = net.ReadUInt(32)
    local status = net.ReadUInt(2)

    if RECEIPT_RANK[status] then Phone.ApplyReceipt(peer, ts, status) end
end)

local TYPING_SECONDS = 6

net.Receive("IFruit_ChatTypingState", function()
    local peer = net.ReadString()

    Phone.Typing[peer] = net.ReadBool() and RealTime() + TYPING_SECONDS or nil
end)

---@param sid string
---@return boolean
function Phone.IsTyping(sid)
    return (Phone.Typing[sid] or 0) > RealTime()
end

---@param sid string
---@param isTyping boolean
function Phone.SendTyping(sid, isTyping)
    if not chatAllowed() or not GetConVar("ifruit_readreceipts"):GetBool() then return end

    net.Start("IFruit_ChatTyping")
    net.WriteString(sid)
    net.WriteBool(isTyping)
    net.SendToServer()
end

local function recordMessage(fromSid, fromName, toSid, text, ts, img)
    local mine = Phone.MySid()
    local otherSid = (fromSid == mine) and toSid or fromSid

    Phone.LoadChat(otherSid)
    rememberSender(fromSid, otherSid, fromName, toSid)

    table.insert(Phone.ChatHist[otherSid], { f = fromSid, t = text, ts = ts, img = img })
    Phone.SaveChat(otherSid)

    if fromSid ~= mine then
        Phone.Typing[otherSid] = nil

        sendReceipt("IFruit_ChatRecv", otherSid, ts)

        if isOpenApp("whatup") and Phone.ChatOpenSid == otherSid then
            Phone.MarkChatRead(otherSid)
        else
            Phone.ChatUnread[otherSid] = (Phone.ChatUnread[otherSid] or 0) + 1
            Phone.Unread = Phone.Unread + 1
            Phone.SaveChat(otherSid)

            local preview = text

            if preview == "" then preview = Phone.L("whatup.photoPreview") end

            Phone.PushNotification("whatup", fromName, preview)
        end
    end

    if isOpenApp("whatup") then Phone.RequestThreads() end
end

net.Receive("IFruit_Chat", function()
    local fromSid = net.ReadString()
    local fromName = net.ReadString()
    local toSid = net.ReadString()
    local text = net.ReadString()
    local ts = net.ReadUInt(32)

    recordMessage(fromSid, fromName, toSid, text, ts, nil)
end)

net.Receive("IFruit_ChatImage", function()
    local fromSid = net.ReadString()
    local fromName = net.ReadString()
    local toSid = net.ReadString()
    local text = net.ReadString()
    local ts = net.ReadUInt(32)
    local length = net.ReadUInt(16)
    local data = net.ReadData(length)

    if not data or #data ~= length or not Phone.Media.IsJpeg(data) then return end

    local name = fromSid .. "_" .. ts .. "_" .. math.random(1000, 9999) .. ".jpg"

    file.Write(Phone.ChatMediaPath(name), data)
    if Phone.ForgetChatImage then Phone.ForgetChatImage(name) end
    recordMessage(fromSid, fromName, toSid, text, ts, name)
end)

local sentImages = {}
local imageNonce = 0

local function purgeOldSentImages()
    local now = RealTime()

    for id, entry in pairs(sentImages) do
        if now - entry.sentAt > PENDING_IMAGE_LIFETIME then
            file.Delete(entry.path)
            sentImages[id] = nil
        end
    end
end

local function transmitImage(id, sid, text, path)
    local data = file.Read(path, "DATA")

    if not data or #data > Phone.ChatImage.MaxBytes then
        file.Delete(path)
        Phone.Toast("WhatUp", Phone.L("upload.tooBig"))

        return
    end

    sentImages[id] = { sid = sid, text = text, path = path, sentAt = RealTime() }

    net.Start("IFruit_MsgImage")
    net.WriteString(sid)
    net.WriteString(text)
    net.WriteUInt(id, 16)
    net.WriteUInt(#data, 16)
    net.WriteData(data, #data)
    net.SendToServer()
end

---@param sid string recipient key
---@param text string caption, may be empty
---@param photoName string file name in the gallery
function Phone.SendImageMessage(sid, text, photoName)
    if not chatAllowed() then
        Phone.Toast("WhatUp", Phone.L("whatup.airplane"))
        return
    end

    purgeOldSentImages()

    imageNonce = imageNonce % 65000 + 1

    local id = imageNonce
    local path = Phone.ChatMediaPath("out_" .. id .. ".jpg")

    file.Delete(path)

    Phone.Thumbs.Make({
        source = Phone.PhotoPath(photoName),
        dest = path,
        width = Phone.ChatImage.Width,
        height = Phone.ChatImage.Height,
        quality = Phone.ChatImage.Quality,
        callback = function(ok)
            if not ok then
                Phone.Toast("WhatUp", Phone.L("net.photoFailed"))
                return
            end

            transmitImage(id, sid, text, path)
        end,
    })
end

net.Receive("IFruit_ChatAck", function()
    local id = net.ReadUInt(16)
    local ok = net.ReadBool()
    local message = net.ReadString()
    local ts = net.ReadUInt(32)
    local entry = sentImages[id]

    if not entry then return end

    sentImages[id] = nil

    if not ok then
        file.Delete(entry.path)
        Phone.Toast("WhatUp", message)

        return
    end

    local name = Phone.MySid() .. "_" .. ts .. "_" .. id .. ".jpg"

    file.Rename(entry.path, Phone.ChatMediaPath(name))
    if Phone.ForgetChatImage then Phone.ForgetChatImage(name) end
    recordMessage(Phone.MySid(), Phone.Nick(LocalPlayer()), entry.sid, entry.text, ts, name)
end)

local function trimChatMedia()
    local files = file.Find(CHAT_MEDIA_DIR .. "/*.jpg", "DATA", "dateasc")

    if not files or #files <= MEDIA_MAX_FILES then return end

    for i = 1, #files - MEDIA_KEEP_FILES do
        file.Delete(CHAT_MEDIA_DIR .. "/" .. files[i])
    end
end

timer.Simple(10, trimChatMedia)
