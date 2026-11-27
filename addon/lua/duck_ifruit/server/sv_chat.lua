local Phone = DuckIFruit
local Util = Phone.Util
local Media = Phone.Media

local IMAGE_COOLDOWN = 3
local MIN_IMAGE_BYTES = 100

local MAX_PENDING = 20
local PENDING_SECONDS = 3600
local STATUS_COOLDOWN = 0.05
local TYPING_COOLDOWN = 0.5

local DELIVERED, READ = 1, 2

---@type table<string, table[]> messages waiting for a phone that is in airplane mode, by target key
local pending = {}

local function sendChat(receiver, entry)
    net.Start("IFruit_Chat")
    net.WriteString(entry.fromKey)
    net.WriteString(entry.fromName)
    net.WriteString(entry.targetKey)
    net.WriteString(entry.text)
    net.WriteUInt(entry.timestamp, 32)
    net.Send(receiver)
end

local function holdMessage(entry)
    local queue = pending[entry.targetKey] or {}

    pending[entry.targetKey] = queue

    queue[#queue + 1] = entry

    if #queue > MAX_PENDING then table.remove(queue, 1) end
end

---@param ply Player phone that left airplane mode
function Phone.FlushPendingChat(ply)
    local queue = pending[Phone.PlayerKey(ply)]

    pending[Phone.PlayerKey(ply)] = nil

    for _, entry in ipairs(queue or {}) do
        if os.time() - entry.timestamp <= PENDING_SECONDS then sendChat(ply, entry) end
    end
end

hook.Add("PlayerDisconnected", "DuckIFruit.DropPendingChat", function(ply)
    pending[Phone.PlayerKey(ply)] = nil
end)

local function deliverMessage(from, target, text)
    local entry = {
        fromKey = Phone.PlayerKey(from),
        fromName = Phone.Nick(from),
        targetKey = Phone.PlayerKey(target),
        text = text,
        timestamp = os.time(),
    }

    sendChat(from, entry)

    if Phone.Circles.IsBlockedBetween(entry.fromKey, entry.targetKey) then return end

    if Phone.IsAirplane(target) then
        holdMessage(entry)
    else
        sendChat(target, entry)
    end
end

local function relayTo(ply, targetKey, writer)
    if not Phone.GetSetting("chat.enabled") or Phone.Moderation.IsBlocked(ply) then return end

    local target = Util.IsPlayerKey(targetKey) and Phone.FindPlayer(targetKey)

    if not IsValid(target) or target == ply then return end
    if Phone.IsAirplane(ply) or Phone.IsAirplane(target) then return end
    if Phone.Circles.IsBlockedBetween(Phone.PlayerKey(ply), Phone.PlayerKey(target)) then return end

    writer(target)
end

local function relayStatus(ply, status)
    if not Util.Cooldown(ply, "chatStatus" .. status, STATUS_COOLDOWN) then return end

    local peerKey = net.ReadString()
    local timestamp = net.ReadUInt(32)

    relayTo(ply, peerKey, function(target)
        net.Start("IFruit_ChatStatus")
        net.WriteString(Phone.PlayerKey(ply))
        net.WriteUInt(timestamp, 32)
        net.WriteUInt(status, 2)
        net.Send(target)
    end)
end

net.Receive("IFruit_ChatRecv", function(_, ply) relayStatus(ply, DELIVERED) end)
net.Receive("IFruit_ChatRead", function(_, ply) relayStatus(ply, READ) end)

net.Receive("IFruit_ChatTyping", function(_, ply)
    if not Util.Cooldown(ply, "chatTyping", TYPING_COOLDOWN) then return end

    local peerKey = net.ReadString()
    local typing = net.ReadBool()

    relayTo(ply, peerKey, function(target)
        net.Start("IFruit_ChatTypingState")
        net.WriteString(Phone.PlayerKey(ply))
        net.WriteBool(typing)
        net.Send(target)
    end)
end)

net.Receive("IFruit_Msg", function(_, ply)
    if not Util.Cooldown(ply, "msg", 0.8) then return end
    if not Phone.GetSetting("chat.enabled") then return end

    local targetKey = net.ReadString()
    local text = Util.CleanText(net.ReadString(), Phone.GetSetting("chat.maxLength"))

    if not Util.IsPlayerKey(targetKey) or text == "" then return end
    if not Phone.Moderation.Check(ply, text) then return end

    local target = Phone.FindPlayer(targetKey)

    if not IsValid(target) or target == ply then return end

    deliverMessage(ply, target, text)
end)

local function sendAck(ply, id, ok, message, timestamp)
    net.Start("IFruit_ChatAck")
    net.WriteUInt(id, 16)
    net.WriteBool(ok)
    net.WriteString(message or "")
    net.WriteUInt(timestamp or 0, 32)
    net.Send(ply)
end

local function imageProblem(ply, data)
    local limits = Phone.ChatImage

    if not Media.IsJpeg(data) then return Phone.LP(ply, "srv.badImage") end

    local width, height = Media.JpegSize(data)

    if not width or width > limits.Width or height > limits.Height then
        return Phone.LP(ply, "srv.badImage")
    end

    return nil
end

local function relayImage(from, target, text, data)
    local timestamp = os.time()

    net.Start("IFruit_ChatImage")
    net.WriteString(Phone.PlayerKey(from))
    net.WriteString(Phone.Nick(from))
    net.WriteString(Phone.PlayerKey(target))
    net.WriteString(text)
    net.WriteUInt(timestamp, 32)
    net.WriteUInt(#data, 16)
    net.WriteData(data, #data)
    net.Send(target)

    return timestamp
end

local function readImageRequest()
    local request = {
        targetKey = net.ReadString(),
        text = net.ReadString(),
        id = net.ReadUInt(16),
        length = net.ReadUInt(16),
    }

    if request.length < MIN_IMAGE_BYTES or request.length > Phone.ChatImage.MaxBytes then return request end

    request.data = net.ReadData(request.length)

    return request
end

net.Receive("IFruit_MsgImage", function(_, ply)
    local request = readImageRequest()
    local id = request.id

    if not Util.Cooldown(ply, "msgimage", IMAGE_COOLDOWN) then
        sendAck(ply, id, false, Phone.LP(ply, "srv.cooldown", IMAGE_COOLDOWN))
        return
    end

    if not Phone.GetSetting("chat.enabled") or not Phone.GetSetting("chat.images") then
        sendAck(ply, id, false, Phone.LP(ply, "srv.imagesOff"))
        return
    end

    if not request.data or #request.data ~= request.length then
        sendAck(ply, id, false, Phone.LP(ply, "srv.fileTooBig"))
        return
    end

    local problem = imageProblem(ply, request.data)

    if problem then
        sendAck(ply, id, false, problem)
        return
    end

    local text = Util.CleanText(request.text, Phone.GetSetting("chat.maxLength"))
    local allowed, reason = Phone.Moderation.Check(ply, text)

    if not allowed then
        sendAck(ply, id, false, reason)
        return
    end

    local target = Util.IsPlayerKey(request.targetKey) and Phone.FindPlayer(request.targetKey)

    if not IsValid(target) or target == ply then
        sendAck(ply, id, false, Phone.LP(ply, "srv.targetOffline"))
        return
    end

    if Phone.Circles.IsBlockedBetween(Phone.PlayerKey(ply), Phone.PlayerKey(target)) then
        sendAck(ply, id, true, "", os.time())
        return
    end

    if Phone.IsAirplane(target) then
        sendAck(ply, id, false, Phone.LP(ply, "srv.targetAirplane"))
        return
    end

    local timestamp = relayImage(ply, target, text, request.data)

    sendAck(ply, id, true, "", timestamp)
end)
