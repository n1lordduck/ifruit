local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

DuckIFruit = {}

for _, path in ipairs({
    "shared/sh_framework.lua", "shared/sh_config.lua", "shared/sh_settings.lua", "shared/sh_media.lua",
    "utilities/shared/sh_admin.lua",
}) do
    Stubs.load(root, path)
end

local Phone = DuckIFruit
local Settings = Phone.Settings
local Shared = Phone.AdminShared

local out = {}

local function line(text)
    out[#out + 1] = text or ""
end

local function valueText(def, value)
    if def.type == "bool" then return value and "on" or "off" end

    return tostring(value) .. (def.unit and (" " .. def.unit) or "")
end

local function rangeText(def)
    if def.type == "bool" then return "on or off" end
    if def.type == "string" then return "text" end

    return string.format("%s to %s", def.min, def.max)
end

line("# Operator guide")
line()
line("This guide is for whoever runs the server. It explains what DuckIFruit stores, where, for how long, how to limit it, how to delete it and how to prove what was done. It is generated from the code itself (`tests/gen_operator_docs.lua`), so the list of settings here never falls behind the installed version.")
line()
line("Addon version: " .. Phone.Version)
line()
line("---")
line()
line("## Who has access")
line()
line("Only **superadmins** and the **server console** (including rcon). Nobody else.")
line()
line("- The settings are `ifruit_cfg_*` server ConVars marked as protected and **not replicated**: a regular player can neither read nor change the values.")
line("- The `ifruit_admin` command and the `ifruit_adminpanel` panel check `IsSuperAdmin` **on the server** on every request. Anyone who is not a superadmin gets no answer and the attempt is written to the audit log as `denied`.")
line("- Actions that delete data ask for two step confirmation and are logged with the name and SteamID64 of who did it.")
line("- The panel's Lua file is sent to all players like any client file. That exposes nothing: the screen code is no secret, the data comes from the server and is only sent to superadmins.")
line("- Every value that comes from the client is validated again on the server (type, range, size, image format), and settings are clamped to the allowed range even if someone edits the ConVar by hand.")
line()
line("---")
line()
line("## What the server stores")
line()
line("Everything lives in `garrysmod/data/duck_ifruit`. The addon sends nothing outside the server (the only exception is the videos on the Reels tab, which the client downloads from the address you registered; see the `videos.enabled` setting).")
line()

for _, item in ipairs(Shared.Catalog) do
    line("### " .. item.title)
    line()
    line("- Where: `" .. item.path .. "`")
    line("- Contains: " .. item.contains)
    line("- Personal data: " .. (item.personal and "yes" or "no"))
    line("- How long: " .. item.retention)
    line("- How to control: " .. item.control)
    line()
end

line("### What the server does NOT store")
line()

for _, text in ipairs(Shared.NotStored) do
    line("- " .. text)
end

line()
line("---")
line()
line("## Settings")
line()
line("Each setting has a ConVar named `ifruit_cfg_` followed by the identifier with `.` replaced by `_`. You can change it three ways: in the panel, with `ifruit_admin settings set <id> <value>`, or by putting the line in `server.cfg`. For a change to survive a restart, also keep the line in `server.cfg`.")
line()

local currentGroup

for _, def in ipairs(Settings.List()) do
    if def.group ~= currentGroup then
        currentGroup = def.group
        line("### " .. (Settings.Groups[def.group] or def.group))
        line()
    end

    line("#### " .. def.title)
    line()
    line("| Field | Value |")
    line("|-------|-------|")
    line("| Identifier | `" .. def.id .. "` |")
    line("| ConVar | `" .. Settings.ConVarName(def.id) .. "` |")
    line("| Default | " .. valueText(def, def.default) .. " |")
    line("| Range | " .. rangeText(def) .. " |")
    line()
    line(def.summary)
    line()
    line(def.details)
    line()
    line("Effect: " .. def.impact)
    line()
end

line("---")
line()
line("## Console commands")
line()
line("All start with `ifruit_admin` and work on the server console, in rcon and in a superadmin's console inside the game.")
line()
line("| Command | What it does |")
line("|---------|--------------|")
line("| `help` | shows this guide in short |")
line("| `status` | summary: posts, size, audit, blocked players and payment provider |")
line("| `storage` | list of everything that is stored, with sizes, and of what is not |")
line("| `catalog` | same as `storage` |")
line("| `settings` | lists every setting with its value and default |")
line("| `settings get <id>` | explains one setting |")
line("| `settings set <id> <value>` | changes a setting |")
line("| `settings reset <id>` | back to the default |")
line("| `posts [photo\\|reel] [n]` | lists the newest posts |")
line("| `delete <id>` | deletes one post |")
line("| `player <steamid64\\|name>` | shows what exists about one person |")
line("| `block <steamid64> [reason]` | keeps the person from posting, commenting, liking and sending messages |")
line("| `unblock <steamid64>` | unblocks |")
line("| `forget <steamid64> confirm` | deletes everything of the person: posts, likes, comments and the block |")
line("| `purge <target> confirm` | bulk delete. Targets: `all`, `photo`, `reel`, `player:<steamid64>`, `older:<days>` |")
line("| `sweep` | applies the limit and age rules now |")
line("| `export` | makes a backup of the Snapmatic index |")
line("| `audit [n]` | latest audit lines |")
line()
line("Commands that delete data first show how many posts and bytes will be deleted. To run them, repeat the command with the word `confirm` at the end.")
line()
line("The old `ifruit_addvideo` and `ifruit_delvideo` commands still exist and now also go into the audit log.")
line()
line("---")
line()
line("## In-game panel")
line()
line("Type `ifruit_adminpanel` in the console, or open the Q menu, Utilities, iFruit, Server. Tabs:")
line()
line("- **Overview**: counters, the table of what is stored (click a row to read the detail) and the list of what is not stored. Buttons to apply the rules now and to back up the index.")
line("- **Settings**: all settings. Select one to read the full explanation and effect, edit the value and apply it or go back to the default.")
line("- **Content**: newest posts, with author, date, size, likes and comments. Delete one post, all of the author's, only photos, only reels or everything.")
line("- **Players**: who is online and who posted, with post, comment and like counts. Block, unblock or delete all of a person's data.")
line("- **Audit**: who did what and when.")
line("- **Help**: the short guide.")
line()
line("Any action that deletes data opens a confirmation window with the impact before it runs.")
line()
line("---")
line()
line("## Limit and age rules")
line()
line("They run on every new post and on the periodic sweep (`retention.sweepMinutes`). Order of application:")
line()
line("1. Age (`feed.retentionDays`): deletes posts older than the deadline.")
line("2. Per player limit (`feed.maxPerPlayer`): deletes the oldest of whoever went past it.")
line("3. Post limit (`feed.maxPosts`): deletes the oldest on the server.")
line("4. Space limit (`feed.maxStorageMB`): deletes the oldest until it fits again.")
line()
line("Every run that deleted something writes an audit line with the reason, the count and the bytes. Clients are told and remove the post from the screen and from the local cache.")
line()
line("---")
line()
line("## Backup and restore")
line()
line("- `ifruit_admin export` copies the **index** (who posted what) to `data/duck_ifruit/backups`. It does not include the images.")
line("- For a full backup, copy the whole `garrysmod/data/duck_ifruit` folder with the server stopped.")
line("- To restore, stop the server, copy the folder back and start it. The index is `feed.json` and the images are in `media/`.")
line("- Backups contain personal data. When you delete a person's data, also delete old backups that include them.")
line()
line("---")
line()
line("## Network and performance")
line()
line("- Media travels in 40 KB chunks, compressed at the source: small thumbnails, photos at decreasing quality until they fit (60 KB limit) and reels as a sheet of frames in a single JPEG (450 KB limit).")
line("- The server sends **one chunk per player every 0.12 s**, which is at most about 330 KB/s per player, and accepts up to 24 queued requests from each. All players together are also capped by `uploads.serverKBps` (default 4096 KB/s); when more players are waiting than that allows they are served in rotation, so a wave of joins cannot flood your connection.")
line("- Recently served photos and reels (the newest 32 files) are kept split in memory and shared between players, so a crowd asking for the same media costs one disk read, not one per player.")
line("- The client downloads at most 3 items at a time, in priority order (what is on screen first, then the next ones), and ignores what is no longer being viewed.")
line("- Preloading: 3 seconds after joining, each client downloads in the background the 10 newest posts of each kind (thumbnails) and the 4 newest reels and 3 newest photos in full, with at most one background download at a time. Players who do not want it can turn it off with `ifruit_preload 0`. It adds a little traffic when each player joins.")
line("- Client cache in `data/duck_ifruit/cache`, limited to 500 files (the oldest are deleted).")
line("- The feed is paginated: 10 posts per page, requested when the player gets close to the end.")
line("- Language: each player picks their own (phone, Q menu); the server translates the messages it sends using the language each client publishes. The `ifruit_serverlang` ConVar (default en) applies to messages with no player, like the console.")
line("- Profile pictures come straight from Steam: each client loads them through the game itself (AvatarImage panel), with at most 64 in memory, and the server neither sends nor stores any image. The server keeps only an in-memory table with the latest name of each SteamID64, used to update names on old posts and comments; it never goes to disk.")
line("- To ease network and disk quickly: turn off `uploads.reels`, lower `uploads.maxReelKB` or `feed.maxStorageMB`.")
line()
line("---")
line()
line("## Privacy and deletion requests")
line()
line("1. `ifruit_admin player <steamid64>` shows what exists about the person.")
line("2. `ifruit_admin forget <steamid64> confirm` deletes posts, images, likes, comments and the block.")
line("3. Delete old backups that contain the index.")
line("4. Comments made before version 0.3 do not store the SteamID64 and only go away if the post is deleted.")
line()
line("WhatUp history lives on each player's computer, so the server can neither delete nor read it.")
line()
line("This is a technical guide and not legal advice.")
line()
line("---")
line()
line("## Common problems")
line()
line("- **The panel does not open**: check that you are a superadmin (`ulx`/`sam` depending on your admin mod) and that the addon loaded without errors in the console (`ifruit_debug 1` lists every file).")
line("- **A player says they cannot post**: check `status` (uploads on?), the setting for each kind, the interval between uploads and whether they are blocked (`player`).")
line("- **The feed shrank on its own**: check `feed.maxPosts`, `feed.maxStorageMB`, `feed.maxPerPlayer` and `feed.retentionDays`; every automatic deletion is in the audit log with the reason.")
line("- **I changed a setting and it came back after a restart**: put the `ifruit_cfg_...` line in `server.cfg`.")
line("- **New files do not reach the players**: the `models/duck_ifruit` model and the materials must reach clients through FastDL or a CDN (the addon registers them with `resource.AddSingleFile`).")
line()
line("---")
line()
line("## Checklist before opening the server")
line()
line("- [ ] Set `feed.maxStorageMB` and `feed.maxPosts` to match your disk.")
line("- [ ] Decide `feed.retentionDays` (zero keeps forever).")
line("- [ ] Review the blocked words.")
line("- [ ] Make sure only trusted superadmins exist.")
line("- [ ] Put the `ifruit_cfg_*` lines in `server.cfg`.")
line("- [ ] Send the model and materials through FastDL or a CDN.")
line("- [ ] Test one post, one reel, one deletion and one `export`.")

print(table.concat(out, "\n"))
