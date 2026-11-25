local Phone = DuckIFruit
local Util = Phone.Util
local Media = Phone.Media

local IMAGE_COOLDOWN = 3
local MIN_IMAGE_BYTES = 100

local function deliverMessage(from, target, text)
    local timestamp = os.time()

    for _, receiver in ipairs({ from, target }) do
        net.Start("IFruit_Chat")
        net.WriteString(Phone.PlayerKey(from))
        net.WriteString(from:Nick())
        net.WriteString(Phone.PlayerKey(target))
        net.WriteString(text)
        net.WriteUInt(timestamp, 32)
        net.Send(receiver)
    end
end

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
    net.WriteString(from:Nick())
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

    local timestamp = relayImage(ply, target, text, request.data)

    sendAck(ply, id, true, "", timestamp)
end)
