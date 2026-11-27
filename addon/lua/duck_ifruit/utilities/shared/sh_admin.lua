local Phone = DuckIFruit

Phone.AdminShared = Phone.AdminShared or {}

local Shared = Phone.AdminShared

Shared.NetStrings = {
    "IFruit_AdminOpen",
    "IFruit_AdminData",
    "IFruit_AdminSet",
    "IFruit_AdminAct",
    "IFruit_AdminResult",
}

if SERVER then
    for _, name in ipairs(Shared.NetStrings) do
        util.AddNetworkString(name)
    end
end

Shared.Catalog = {
    {
        id = "feed_index",
        title = "Snapmatic index",
        path = "garrysmod/data/duck_ifruit/feed.json",
        contains = "One row per post: number, type (photo or reel), the player's name at the time of the post, SteamID64, caption, date, size, who liked it (SteamID64) and the comments (name, SteamID64 and text).",
        personal = true,
        retention = "Until the post is deleted by the limit and age rules or by an operator.",
        control = "Feed and Automatic cleanup settings; panel, Content tab; ifruit_admin posts, delete, purge, forget.",
    },
    {
        id = "post_media",
        title = "Post images",
        path = "garrysmod/data/duck_ifruit/media/",
        contains = "For each post, a thumbnail and the full image (the photo, or the reel's frame sheet). Photos may show players and the map.",
        personal = true,
        retention = "Deleted together with the post.",
        control = "Same controls as the index. The disk space limit applies to this folder.",
    },
    {
        id = "legacy_images",
        title = "Images from the old version",
        path = "garrysmod/data/duck_ifruit/img/",
        contains = "Photos posted before version 0.3, one per post, without a thumbnail.",
        personal = true,
        retention = "Deleted together with the post.",
        control = "Same controls as the index.",
    },
    {
        id = "videos",
        title = "Reels video list",
        path = "garrysmod/data/duck_ifruit/videos.json",
        contains = "Title and address (https) of each video added by a superadmin. Holds no player data.",
        personal = false,
        retention = "Until removed with ifruit_delvideo.",
        control = "ifruit_addvideo, ifruit_delvideo and the videos.enabled setting.",
    },
    {
        id = "blocked",
        title = "Blocked players",
        path = "garrysmod/data/duck_ifruit/blocked.json",
        contains = "Name, SteamID64, reason, date and who blocked, for each player kept from posting, commenting, liking and sending messages.",
        personal = true,
        retention = "Until unblocked or the person's data is deleted.",
        control = "Panel, Players tab; ifruit_admin block, unblock, forget.",
    },
    {
        id = "audit",
        title = "Audit log",
        path = "garrysmod/data/duck_ifruit/audit.json",
        contains = "Date, who did it (name and SteamID64, or console), the action and a short summary. It does not store captions, comments, messages or images.",
        personal = true,
        retention = "The oldest entries drop once the entry limit is passed.",
        control = "audit.enabled and audit.maxEntries settings; panel, Audit tab; ifruit_admin audit.",
    },
    {
        id = "backups",
        title = "Manual backups",
        path = "garrysmod/data/duck_ifruit/backups/",
        contains = "A copy of the Snapmatic index (without the images) made by ifruit_admin export. It holds the same personal data as the index.",
        personal = true,
        retention = "They stay until you delete the files. They are not cleaned automatically.",
        control = "Delete the files by hand. When you delete a person's data, remember to delete old backups too.",
    },
    {
        id = "settings",
        title = "Operator settings",
        path = "ifruit_cfg_* ConVars in the server config file",
        contains = "The setting values. They hold no player data.",
        personal = false,
        retention = "Permanent until changed.",
        control = "Panel, Settings tab; ifruit_admin settings; or lines in server.cfg.",
    },
}

Shared.NotStored = {
    "WhatUp messages and attached photos: the server only relays them from one online player to another and forgets. The history and the photos stay on each player's computer, in garrysmod/data/duck_ifruit/chats and chatmedia.",
    "Photos taken and reels recorded before they are posted: they stay only on the player's computer (garrysmod/data/duck_ifruit/photos and reels). They only reach the server when the person posts.",
    "Calls: who is calling whom lives only in the server's memory while the call lasts. Voice goes through the game's own voice system and video is rendered on each player's computer from the world state, so nothing is recorded or stored.",
    "IP addresses: the addon never reads or stores them. (The game server and your firewall keep their own records, out of the addon's reach.)",
    "Position, inventory, weapons or any other game data of the player.",
    "Wallet balance: it belongs to the economy addon (for example DarkRP). The phone only asks to debit and credit.",
}
