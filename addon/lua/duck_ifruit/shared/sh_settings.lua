local Phone = DuckIFruit

Phone.Settings = Phone.Settings or { Definitions = {}, Order = {}, Groups = {} }

local Settings = Phone.Settings

Settings.Groups = {
    phone = "Phone",
    uploads = "Uploads",
    feed = "Feed and storage",
    chat = "Messages",
    calls = "Calls",
    status = "Status",
    videos = "Reels videos",
    moderation = "Moderation",
    retention = "Automatic cleanup",
    audit = "Audit",
}

Settings.GroupOrder = { "phone", "uploads", "feed", "retention", "chat", "status", "calls", "videos", "moderation", "audit" }

local TRUE_WORDS = { ["1"] = true, ["true"] = true, ["yes"] = true, ["sim"] = true, ["on"] = true }
local FALSE_WORDS = { ["0"] = true, ["false"] = true, ["no"] = true, ["nao"] = true, ["off"] = true }

local MAX_STRING = 500

---@param id string setting id
---@return string group name
function Settings.GroupLabel(id)
    local def = Settings.Definitions[id]
    local group = def and def.group or ""

    return Settings.Groups[group] or group
end

---@param def table a definition or any table carrying its id
---@param field string title, summary, details or impact
---@return string
function Settings.Text(def, field)
    local source = Settings.Definitions[def.id] or def

    return source[field] or ""
end

---@param def table
---@return boolean
function Settings.Register(def)
    local valid = isstring(def.id) and def.id ~= "" and isstring(def.type) and def.default ~= nil

    if not valid then
        Phone:Error("invalid setting (needs id, type and default)")
        return false
    end

    def.group = def.group or "feed"
    def.title = def.title or def.id
    def.summary = def.summary or ""
    def.details = def.details or ""
    def.impact = def.impact or ""

    if def.type == "int" or def.type == "float" then
        def.min = def.min or -2147483648
        def.max = def.max or 2147483647
    end

    if not Settings.Definitions[def.id] then
        Settings.Order[#Settings.Order + 1] = def.id
    end

    Settings.Definitions[def.id] = def

    if Settings.OnRegister then
        Settings.OnRegister(def)
    end

    return true
end

---@param def table
---@param raw any
---@return any|nil value
---@return string|nil err
function Settings.Coerce(def, raw)
    if def.type == "bool" then
        if isbool(raw) then return raw end

        local word = string.lower(tostring(raw))

        if TRUE_WORDS[word] then return true end
        if FALSE_WORDS[word] then return false end

        return nil, "use yes or no (1 or 0)"
    end

    if def.type == "int" or def.type == "float" then
        local number = tonumber(raw)

        if not number then return nil, "must be a number" end
        if def.type == "int" then number = math.floor(number) end

        if number < def.min or number > def.max then
            return nil, string.format("must be between %s and %s", def.min, def.max)
        end

        return number
    end

    return string.sub(tostring(raw), 1, MAX_STRING)
end

---@param def table
---@param value any
---@return string
function Settings.ToString(def, value)
    if def.type == "bool" then return value and "1" or "0" end

    return tostring(value)
end

---@param id string
---@return string
function Settings.ConVarName(id)
    return "ifruit_cfg_" .. string.gsub(id, "%.", "_")
end

---@return table[] definitions in display order
function Settings.List()
    local list = {}

    for _, groupId in ipairs(Settings.GroupOrder) do
        for _, id in ipairs(Settings.Order) do
            local def = Settings.Definitions[id]

            if def.group == groupId then
                list[#list + 1] = def
            end
        end
    end

    return list
end

Settings.Register({
    id = "phone.force2d",
    type = "bool",
    default = false,
    group = "phone",
    title = "Force the simple 2D phone",
    summary = "Everyone uses the flat 2D phone instead of the 3D phone in hand.",
    details = "The 2D phone shows in a corner of the screen, with no arm, no third-person camera and no weapon put away. Useful for servers with many playermodels that have a non-standard skeleton or huge hands. Each player can still ignore this by ticking \"Force this no matter what\" in the Q menu preferences and choosing their own mode. Playermodels without the standard arm bones already get the 2D phone by themselves.",
    impact = "Deletes nothing. Applies the next time each player opens the phone.",
})

Settings.Register({
    id = "uploads.enabled",
    type = "bool",
    default = true,
    group = "uploads",
    title = "Uploads enabled",
    summary = "Master switch for posting photos and reels on Snapmatic.",
    details = "When off, nobody can publish anything new. What is already posted stays visible, and likes and comments keep working (unless you turn them off under Feed). Use it to freeze Snapmatic during an investigation, maintenance or an event.",
    impact = "Deletes nothing. Cuts upload network traffic to zero.",
})

Settings.Register({
    id = "uploads.photos",
    type = "bool",
    default = true,
    group = "uploads",
    title = "Photos enabled",
    summary = "Allows posting photos.",
    details = "Fine control under the master switch. Handy to allow only reels, or only photos.",
    impact = "No data is removed.",
})

Settings.Register({
    id = "uploads.reels",
    type = "bool",
    default = true,
    group = "uploads",
    title = "Reels enabled",
    summary = "Allows posting reels.",
    details = "Reels are the heaviest Snapmatic files (up to 450 KB each) and cause more traffic when watched. Turning them off is the quickest way to ease network and disk without touching photos.",
    impact = "Reduces disk and network over time. No data is removed.",
})

Settings.Register({
    id = "uploads.cooldownPhoto",
    type = "int",
    default = 8,
    min = 0,
    max = 3600,
    unit = "seconds",
    group = "uploads",
    title = "Interval between photos",
    summary = "Minimum time between two photos from the same player.",
    details = "Counted from the start of the previous upload. Zero turns the interval off, which is not recommended on a public server because one player can fill the feed and push everyone else's content past the post limit.",
    impact = "Protects the feed from flooding and the disk from abuse.",
})

Settings.Register({
    id = "uploads.cooldownReel",
    type = "int",
    default = 25,
    min = 0,
    max = 3600,
    unit = "seconds",
    group = "uploads",
    title = "Interval between reels",
    summary = "Minimum time between two reels from the same player.",
    details = "Reels are large, so the default interval is longer than the one for photos.",
    impact = "Protects network and disk.",
})

Settings.Register({
    id = "uploads.maxPhotoKB",
    type = "int",
    default = 60,
    min = 10,
    max = 60,
    unit = "KB",
    group = "uploads",
    title = "Maximum photo size",
    summary = "Largest photo file accepted, in kilobytes.",
    details = "The 60 KB ceiling comes from the protocol itself (a Garry's Mod net message is limited to 64 KB). The client compresses the photo at decreasing quality until it fits. Lower values force more compressed photos and keep the feed lighter.",
    impact = "Lower values save disk and network, at the cost of quality.",
})

Settings.Register({
    id = "uploads.maxReelKB",
    type = "int",
    default = 450,
    min = 50,
    max = 450,
    unit = "KB",
    group = "uploads",
    title = "Maximum reel size",
    summary = "Largest reel file accepted, in kilobytes.",
    details = "A reel is a sheet of frames in a single JPEG. If the client cannot compress it down to this size the reel is discarded on the client and nothing is sent.",
    impact = "Lower values save disk and network. Long or very detailed reels may stop fitting.",
})

Settings.Register({
    id = "uploads.serverKBps",
    type = "int",
    default = 4096,
    min = 128,
    max = 102400,
    unit = "KB/s",
    group = "uploads",
    title = "Total download speed",
    summary = "Most data per second the server spends sending Snapmatic photos and reels to all players together.",
    details = "Each player already gets at most one 40 KB chunk every 0.12 s. This limit is shared by everyone, so a wave of players joining at the same time cannot flood your connection. When more players are waiting than the limit allows, they are served in rotation.",
    impact = "Removes no data. Lower values make media load slower for everyone when many players download at once.",
})

Settings.Register({
    id = "maps.enabled",
    type = "bool",
    default = true,
    group = "phone",
    title = "Maps app enabled",
    summary = "Turns the Maps app on or off for everyone.",
    details = "The Maps app draws a live top-down view of the map around the player. With it off the app disappears from the phone.",
    impact = "Removes no data.",
})

Settings.Register({
    id = "maps.showPlayers",
    type = "bool",
    default = true,
    group = "phone",
    title = "Show players on Maps",
    summary = "Lets the Maps app show other players as markers.",
    details = "When off, the Maps app only shows the map and the player's own position. Players can already hide other players on their own phone, this switch makes it a server rule. Turn it off on servers where knowing where everyone is would break the game, such as hide and seek or roleplay with secrecy.",
    impact = "Removes no data.",
})

Settings.Register({
    id = "calls.enabled",
    type = "bool",
    default = true,
    group = "calls",
    title = "Calls enabled",
    summary = "Allows voice and video calls between players.",
    details = "While a call is active the two players hear each other through the game's own voice system at any distance, even on servers with proximity voice chat, in 2D like a phone. Nothing is recorded. Turn it off to remove the Call feature without removing the addon.",
    impact = "Ends no data. Calls in progress keep running until they end.",
})

Settings.Register({
    id = "calls.video",
    type = "bool",
    default = true,
    group = "calls",
    title = "Video calls enabled",
    summary = "Allows video calls, shown as a live view from the other player's phone camera.",
    details = "Video is not streamed. While a video call is active the server keeps the other player's position in your visibility set so your game can render what their camera sees. This costs a little server network traffic for each player in a video call. With it off, calls are voice only.",
    impact = "No data is removed. Video calls in progress keep running until they end.",
})

Settings.Register({
    id = "calls.ringSeconds",
    type = "int",
    default = 30,
    min = 10,
    max = 120,
    unit = "seconds",
    group = "calls",
    title = "Ring time",
    summary = "How long a call rings before it counts as missed.",
    details = "After this time without an answer the call ends and the person called sees a missed call.",
    impact = "Removes no data.",
})

Settings.Register({
    id = "status.enabled",
    type = "bool",
    default = true,
    group = "status",
    title = "WhatUp status enabled",
    summary = "Lets players post statuses that their friends can see for a day.",
    details = "A status is a short text or a gallery photo. The poster chooses who can see it: everyone, friends or close friends, using the lists they keep in the Phone app. The server stores the text, the photo (at most 40 KB) and the list of who viewed it, and deletes them when they expire.",
    impact = "Turning it off hides the Status tab. Statuses already posted are kept until they expire.",
})

Settings.Register({
    id = "status.photos",
    type = "bool",
    default = true,
    group = "status",
    title = "Photo statuses enabled",
    summary = "Allows a gallery photo as a status.",
    details = "Each photo is shrunk to at most 216x288 and 40 KB and is stored in garrysmod/data/duck_ifruit/status until it expires.",
    impact = "Photos already posted are kept until they expire.",
})

Settings.Register({
    id = "status.hours",
    type = "int",
    default = 24,
    min = 1,
    max = 72,
    unit = "hours",
    group = "status",
    title = "How long a status lasts",
    summary = "Statuses disappear after this many hours.",
    details = "Every player can have at most 10 statuses at once, and the server keeps at most 300 in total, removing the oldest first.",
    impact = "Shortening it removes older statuses on the next cleanup, within a few minutes.",
})

Settings.Register({
    id = "calls.maxMinutes",
    type = "int",
    default = 0,
    min = 0,
    max = 240,
    unit = "minutes",
    group = "calls",
    title = "Longest call",
    summary = "Calls are ended after this many minutes. Zero means no limit.",
    details = "A safety net against calls left open by players who walked away.",
    impact = "Ends calls that last longer than the limit.",
})

Settings.Register({
    id = "feed.maxPosts",
    type = "int",
    default = 200,
    min = 10,
    max = 5000,
    group = "feed",
    title = "Maximum stored posts",
    summary = "Total number of posts (photos and reels) the server keeps.",
    details = "When a new post goes past the limit, the oldest ones are deleted together with their image files. This is the main control over what the server accumulates.",
    impact = "Permanently deletes old posts when you lower the value while more posts are stored.",
})

Settings.Register({
    id = "feed.maxPerPlayer",
    type = "int",
    default = 0,
    min = 0,
    max = 1000,
    group = "feed",
    title = "Maximum posts per player",
    summary = "How many posts each player keeps. Zero means no limit.",
    details = "When a player goes past the limit, their oldest posts are deleted. Keeps one person from taking over the whole feed.",
    impact = "Permanently deletes that player's old posts.",
})

Settings.Register({
    id = "feed.maxStorageMB",
    type = "int",
    default = 64,
    min = 4,
    max = 4096,
    unit = "MB",
    group = "feed",
    title = "Maximum disk space",
    summary = "Maximum total size of the Snapmatic image files on the server.",
    details = "Counts photos, reels and thumbnails. Past the limit, the oldest posts are deleted until it fits again. The files live in garrysmod/data/duck_ifruit/media.",
    impact = "Permanently deletes old posts. Also caps the size of a manual backup of the folder.",
})

Settings.Register({
    id = "feed.retentionDays",
    type = "int",
    default = 0,
    min = 0,
    max = 3650,
    unit = "days",
    group = "feed",
    title = "Post lifetime",
    summary = "Posts older than this are deleted. Zero means forever.",
    details = "The most direct privacy policy: nothing is kept past the deadline. The check runs on every new post and on the periodic sweep.",
    impact = "Permanently deletes old posts.",
})

Settings.Register({
    id = "feed.commentsEnabled",
    type = "bool",
    default = true,
    group = "feed",
    title = "Comments enabled",
    summary = "Allows commenting on posts.",
    details = "When off, existing comments stay visible but nobody can write new ones.",
    impact = "No data is removed.",
})

Settings.Register({
    id = "feed.maxComments",
    type = "int",
    default = 15,
    min = 1,
    max = 100,
    group = "feed",
    title = "Comments kept per post",
    summary = "How many comments each post keeps.",
    details = "Past the limit, the post's oldest comment is deleted. Each comment stores the player name, the SteamID64 and the text.",
    impact = "Lowering it deletes old comments the next time the post gets a comment.",
})

Settings.Register({
    id = "feed.likesEnabled",
    type = "bool",
    default = true,
    group = "feed",
    title = "Likes enabled",
    summary = "Allows liking posts.",
    details = "Each like stores only the SteamID64 of who liked, inside the post.",
    impact = "No data is removed.",
})

Settings.Register({
    id = "retention.sweepMinutes",
    type = "int",
    default = 10,
    min = 1,
    max = 1440,
    unit = "minutes",
    group = "retention",
    title = "Sweep interval",
    summary = "How often the age and limit rules are applied.",
    details = "Besides the sweep, the rules also run on every new post. Short intervals cost a little CPU on large feeds.",
    impact = "Removes no data by itself, it only changes when the rules are applied.",
})

Settings.Register({
    id = "chat.enabled",
    type = "bool",
    default = true,
    group = "chat",
    title = "WhatUp enabled",
    summary = "Allows messages between online players.",
    details = "The server does NOT store messages: it only relays them from one player to another and forgets. The history stays on each player's computer, in garrysmod/data/duck_ifruit/chats. Turning it off stops new messages.",
    impact = "No server data is removed, because the server does not keep conversations.",
})

Settings.Register({
    id = "chat.images",
    type = "bool",
    default = true,
    group = "chat",
    title = "Photos in WhatUp enabled",
    summary = "Allows attaching a gallery photo to a message.",
    details = "The photo is sent shrunk (at most 216x288 and 40 KB) and the server does NOT keep it: it only checks that it is a valid image and relays it to the recipient, who is online and saves it on their own computer, in garrysmod/data/duck_ifruit/chatmedia. The caption goes through the same moderation as messages. There is a 3 second interval between photos.",
    impact = "No server data is removed, because the server does not keep chat photos.",
})

Settings.Register({
    id = "chat.maxLength",
    type = "int",
    default = 200,
    min = 20,
    max = 200,
    group = "chat",
    title = "Maximum message length",
    summary = "Maximum number of characters per message.",
    details = "The 200 ceiling comes from the protocol.",
    impact = "None.",
})

Settings.Register({
    id = "videos.enabled",
    type = "bool",
    default = true,
    group = "videos",
    title = "Videos tab enabled",
    summary = "Shows the video list added by superadmins with ifruit_addvideo.",
    details = "Videos play in a browser embedded in the client and download from the address you registered, so players' IPs reach the owner of that address. That is why only superadmins can add them. Turn it off if you want no external connection at all.",
    impact = "No data is removed.",
})

Settings.Register({
    id = "moderation.blockedWords",
    type = "string",
    default = "",
    group = "moderation",
    title = "Blocked words",
    summary = "Comma separated list. Texts containing any of them are refused.",
    details = "Applies to captions, comments and messages. The comparison ignores case and looks for the word inside the text. Example: word1,word2. The player gets a generic notice and nothing is stored.",
    impact = "Nothing is removed. It only affects new texts.",
})

Settings.Register({
    id = "audit.enabled",
    type = "bool",
    default = true,
    group = "audit",
    title = "Audit enabled",
    summary = "Records who changed settings and who deleted data.",
    details = "The log stores date, who did it (name and SteamID64, or console), the action and a short summary. It does not store post contents or messages. Denied attempts to open the panel are logged too.",
    impact = "A small file at garrysmod/data/duck_ifruit/audit.json.",
})

Settings.Register({
    id = "audit.maxEntries",
    type = "int",
    default = 2000,
    min = 100,
    max = 20000,
    group = "audit",
    title = "Audit entries kept",
    summary = "How many audit lines the server keeps.",
    details = "Past the limit, the oldest are discarded.",
    impact = "Lowering it deletes old audit entries.",
})
