local Phone = DuckIFruit
local Util = Phone.Util

local VIDEO_FILE = Util.DataDir .. "/videos.json"

local videos = Util.ReadJson(VIDEO_FILE, {})

local function isValidUrl(url)
    if #url > 300 then return false end

    return string.match(url, "^https://[%w%-%._~:/%?&=%%%+,@#]+$") ~= nil
end

local function canManage(ply)
    return Phone.IsOperator(ply)
end

net.Receive("IFruit_ReqVideos", function(_, ply)
    if not Phone.GetSetting("videos.enabled") then
        Util.SendJson("IFruit_Videos", {}, ply)

        return
    end

    if Util.Cooldown(ply, "videos", 1) then
        Util.SendJson("IFruit_Videos", videos, ply)
    end
end)

concommand.Add("ifruit_addvideo", function(ply, _, args)
    if not canManage(ply) then return end

    local title = Util.CleanText(args[1], 40)
    local url = tostring(args[2] or "")

    if title == "" or not isValidUrl(url) then
        Phone:Print("usage: ifruit_addvideo \"title\" \"https://host/file.webm\"")
        return
    end

    videos[#videos + 1] = { title = title, url = url }
    Util.WriteJson(VIDEO_FILE, videos)
    Phone.Audit(ply, "video", "added: " .. title .. " " .. url)

    Phone:Print("video added: " .. title)
end)

concommand.Add("ifruit_delvideo", function(ply, _, args)
    if not canManage(ply) then return end

    local index = tonumber(args[1])

    if not index or not videos[index] then return end

    Phone.Audit(ply, "video", "removed: " .. videos[index].title)
    table.remove(videos, index)
    Util.WriteJson(VIDEO_FILE, videos)
end)
