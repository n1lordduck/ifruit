# Operator guide

This guide is for whoever runs the server. It explains what DuckIFruit stores, where, for how long, how to limit it, how to delete it and how to prove what was done. It is generated from the code itself (`tests/gen_operator_docs.lua`), so the list of settings here never falls behind the installed version.

Addon version: 0.3.0

---

## Who has access

Only **superadmins** and the **server console** (including rcon). Nobody else.

- The settings are `ifruit_cfg_*` server ConVars marked as protected and **not replicated**: a regular player can neither read nor change the values.
- The `ifruit_admin` command and the `ifruit_adminpanel` panel check `IsSuperAdmin` **on the server** on every request. Anyone who is not a superadmin gets no answer and the attempt is written to the audit log as `denied`.
- Actions that delete data ask for two step confirmation and are logged with the name and SteamID64 of who did it.
- The panel's Lua file is sent to all players like any client file. That exposes nothing: the screen code is no secret, the data comes from the server and is only sent to superadmins.
- Every value that comes from the client is validated again on the server (type, range, size, image format), and settings are clamped to the allowed range even if someone edits the ConVar by hand.

---

## What the server stores

Everything lives in `garrysmod/data/duck_ifruit`. The addon sends nothing outside the server (the only exception is the videos on the Reels tab, which the client downloads from the address you registered; see the `videos.enabled` setting).

### Snapmatic index

- Where: `garrysmod/data/duck_ifruit/feed.json`
- Contains: One row per post: number, type (photo or reel), the player's name at the time of the post, SteamID64, caption, date, size, who liked it (SteamID64) and the comments (name, SteamID64 and text).
- Personal data: yes
- How long: Until the post is deleted by the limit and age rules or by an operator.
- How to control: Feed and Automatic cleanup settings; panel, Content tab; ifruit_admin posts, delete, purge, forget.

### Post images

- Where: `garrysmod/data/duck_ifruit/media/`
- Contains: For each post, a thumbnail and the full image (the photo, or the reel's frame sheet). Photos may show players and the map.
- Personal data: yes
- How long: Deleted together with the post.
- How to control: Same controls as the index. The disk space limit applies to this folder.

### Images from the old version

- Where: `garrysmod/data/duck_ifruit/img/`
- Contains: Photos posted before version 0.3, one per post, without a thumbnail.
- Personal data: yes
- How long: Deleted together with the post.
- How to control: Same controls as the index.

### Reels video list

- Where: `garrysmod/data/duck_ifruit/videos.json`
- Contains: Title and address (https) of each video added by a superadmin. Holds no player data.
- Personal data: no
- How long: Until removed with ifruit_delvideo.
- How to control: ifruit_addvideo, ifruit_delvideo and the videos.enabled setting.

### Blocked players

- Where: `garrysmod/data/duck_ifruit/blocked.json`
- Contains: Name, SteamID64, reason, date and who blocked, for each player kept from posting, commenting, liking and sending messages.
- Personal data: yes
- How long: Until unblocked or the person's data is deleted.
- How to control: Panel, Players tab; ifruit_admin block, unblock, forget.

### Audit log

- Where: `garrysmod/data/duck_ifruit/audit.json`
- Contains: Date, who did it (name and SteamID64, or console), the action and a short summary. It does not store captions, comments, messages or images.
- Personal data: yes
- How long: The oldest entries drop once the entry limit is passed.
- How to control: audit.enabled and audit.maxEntries settings; panel, Audit tab; ifruit_admin audit.

### Manual backups

- Where: `garrysmod/data/duck_ifruit/backups/`
- Contains: A copy of the Snapmatic index (without the images) made by ifruit_admin export. It holds the same personal data as the index.
- Personal data: yes
- How long: They stay until you delete the files. They are not cleaned automatically.
- How to control: Delete the files by hand. When you delete a person's data, remember to delete old backups too.

### Operator settings

- Where: `ifruit_cfg_* ConVars in the server config file`
- Contains: The setting values. They hold no player data.
- Personal data: no
- How long: Permanent until changed.
- How to control: Panel, Settings tab; ifruit_admin settings; or lines in server.cfg.

### What the server does NOT store

- WhatUp messages and attached photos: the server only relays them from one online player to another and forgets. The history and the photos stay on each player's computer, in garrysmod/data/duck_ifruit/chats and chatmedia.
- Photos taken and reels recorded before they are posted: they stay only on the player's computer (garrysmod/data/duck_ifruit/photos and reels). They only reach the server when the person posts.
- Calls: who is calling whom lives only in the server's memory while the call lasts. Voice goes through the game's own voice system and video is rendered on each player's computer from the world state, so nothing is recorded or stored.
- IP addresses: the addon never reads or stores them. (The game server and your firewall keep their own records, out of the addon's reach.)
- Position, inventory, weapons or any other game data of the player.
- Wallet balance: it belongs to the economy addon (for example DarkRP). The phone only asks to debit and credit.

---

## Settings

Each setting has a ConVar named `ifruit_cfg_` followed by the identifier with `.` replaced by `_`. You can change it three ways: in the panel, with `ifruit_admin settings set <id> <value>`, or by putting the line in `server.cfg`. For a change to survive a restart, also keep the line in `server.cfg`.

### Phone

#### Force the simple 2D phone

| Field | Value |
|-------|-------|
| Identifier | `phone.force2d` |
| ConVar | `ifruit_cfg_phone_force2d` |
| Default | off |
| Range | on or off |

Everyone uses the flat 2D phone instead of the 3D phone in hand.

The 2D phone shows in a corner of the screen, with no arm, no third-person camera and no weapon put away. Useful for servers with many playermodels that have a non-standard skeleton or huge hands. Each player can still ignore this by ticking "Force this no matter what" in the Q menu preferences and choosing their own mode. Playermodels without the standard arm bones already get the 2D phone by themselves.

Effect: Deletes nothing. Applies the next time each player opens the phone.

#### Maps app enabled

| Field | Value |
|-------|-------|
| Identifier | `maps.enabled` |
| ConVar | `ifruit_cfg_maps_enabled` |
| Default | on |
| Range | on or off |

Turns the Maps app on or off for everyone.

The Maps app draws a live top-down view of the map around the player. With it off the app disappears from the phone.

Effect: Removes no data.

#### Show players on Maps

| Field | Value |
|-------|-------|
| Identifier | `maps.showPlayers` |
| ConVar | `ifruit_cfg_maps_showPlayers` |
| Default | on |
| Range | on or off |

Lets the Maps app show other players as markers.

When off, the Maps app only shows the map and the player's own position. Players can already hide other players on their own phone, this switch makes it a server rule. Turn it off on servers where knowing where everyone is would break the game, such as hide and seek or roleplay with secrecy.

Effect: Removes no data.

### Uploads

#### Uploads enabled

| Field | Value |
|-------|-------|
| Identifier | `uploads.enabled` |
| ConVar | `ifruit_cfg_uploads_enabled` |
| Default | on |
| Range | on or off |

Master switch for posting photos and reels on Snapmatic.

When off, nobody can publish anything new. What is already posted stays visible, and likes and comments keep working (unless you turn them off under Feed). Use it to freeze Snapmatic during an investigation, maintenance or an event.

Effect: Deletes nothing. Cuts upload network traffic to zero.

#### Photos enabled

| Field | Value |
|-------|-------|
| Identifier | `uploads.photos` |
| ConVar | `ifruit_cfg_uploads_photos` |
| Default | on |
| Range | on or off |

Allows posting photos.

Fine control under the master switch. Handy to allow only reels, or only photos.

Effect: No data is removed.

#### Reels enabled

| Field | Value |
|-------|-------|
| Identifier | `uploads.reels` |
| ConVar | `ifruit_cfg_uploads_reels` |
| Default | on |
| Range | on or off |

Allows posting reels.

Reels are the heaviest Snapmatic files (up to 450 KB each) and cause more traffic when watched. Turning them off is the quickest way to ease network and disk without touching photos.

Effect: Reduces disk and network over time. No data is removed.

#### Interval between photos

| Field | Value |
|-------|-------|
| Identifier | `uploads.cooldownPhoto` |
| ConVar | `ifruit_cfg_uploads_cooldownPhoto` |
| Default | 8 seconds |
| Range | 0 to 3600 |

Minimum time between two photos from the same player.

Counted from the start of the previous upload. Zero turns the interval off, which is not recommended on a public server because one player can fill the feed and push everyone else's content past the post limit.

Effect: Protects the feed from flooding and the disk from abuse.

#### Interval between reels

| Field | Value |
|-------|-------|
| Identifier | `uploads.cooldownReel` |
| ConVar | `ifruit_cfg_uploads_cooldownReel` |
| Default | 25 seconds |
| Range | 0 to 3600 |

Minimum time between two reels from the same player.

Reels are large, so the default interval is longer than the one for photos.

Effect: Protects network and disk.

#### Maximum photo size

| Field | Value |
|-------|-------|
| Identifier | `uploads.maxPhotoKB` |
| ConVar | `ifruit_cfg_uploads_maxPhotoKB` |
| Default | 60 KB |
| Range | 10 to 60 |

Largest photo file accepted, in kilobytes.

The 60 KB ceiling comes from the protocol itself (a Garry's Mod net message is limited to 64 KB). The client compresses the photo at decreasing quality until it fits. Lower values force more compressed photos and keep the feed lighter.

Effect: Lower values save disk and network, at the cost of quality.

#### Maximum reel size

| Field | Value |
|-------|-------|
| Identifier | `uploads.maxReelKB` |
| ConVar | `ifruit_cfg_uploads_maxReelKB` |
| Default | 450 KB |
| Range | 50 to 450 |

Largest reel file accepted, in kilobytes.

A reel is a sheet of frames in a single JPEG. If the client cannot compress it down to this size the reel is discarded on the client and nothing is sent.

Effect: Lower values save disk and network. Long or very detailed reels may stop fitting.

#### Total download speed

| Field | Value |
|-------|-------|
| Identifier | `uploads.serverKBps` |
| ConVar | `ifruit_cfg_uploads_serverKBps` |
| Default | 4096 KB/s |
| Range | 128 to 102400 |

Most data per second the server spends sending Snapmatic photos and reels to all players together.

Each player already gets at most one 40 KB chunk every 0.12 s. This limit is shared by everyone, so a wave of players joining at the same time cannot flood your connection. When more players are waiting than the limit allows, they are served in rotation.

Effect: Removes no data. Lower values make media load slower for everyone when many players download at once.

### Feed and storage

#### Maximum stored posts

| Field | Value |
|-------|-------|
| Identifier | `feed.maxPosts` |
| ConVar | `ifruit_cfg_feed_maxPosts` |
| Default | 200 |
| Range | 10 to 5000 |

Total number of posts (photos and reels) the server keeps.

When a new post goes past the limit, the oldest ones are deleted together with their image files. This is the main control over what the server accumulates.

Effect: Permanently deletes old posts when you lower the value while more posts are stored.

#### Maximum posts per player

| Field | Value |
|-------|-------|
| Identifier | `feed.maxPerPlayer` |
| ConVar | `ifruit_cfg_feed_maxPerPlayer` |
| Default | 0 |
| Range | 0 to 1000 |

How many posts each player keeps. Zero means no limit.

When a player goes past the limit, their oldest posts are deleted. Keeps one person from taking over the whole feed.

Effect: Permanently deletes that player's old posts.

#### Maximum disk space

| Field | Value |
|-------|-------|
| Identifier | `feed.maxStorageMB` |
| ConVar | `ifruit_cfg_feed_maxStorageMB` |
| Default | 64 MB |
| Range | 4 to 4096 |

Maximum total size of the Snapmatic image files on the server.

Counts photos, reels and thumbnails. Past the limit, the oldest posts are deleted until it fits again. The files live in garrysmod/data/duck_ifruit/media.

Effect: Permanently deletes old posts. Also caps the size of a manual backup of the folder.

#### Post lifetime

| Field | Value |
|-------|-------|
| Identifier | `feed.retentionDays` |
| ConVar | `ifruit_cfg_feed_retentionDays` |
| Default | 0 days |
| Range | 0 to 3650 |

Posts older than this are deleted. Zero means forever.

The most direct privacy policy: nothing is kept past the deadline. The check runs on every new post and on the periodic sweep.

Effect: Permanently deletes old posts.

#### Comments enabled

| Field | Value |
|-------|-------|
| Identifier | `feed.commentsEnabled` |
| ConVar | `ifruit_cfg_feed_commentsEnabled` |
| Default | on |
| Range | on or off |

Allows commenting on posts.

When off, existing comments stay visible but nobody can write new ones.

Effect: No data is removed.

#### Comments kept per post

| Field | Value |
|-------|-------|
| Identifier | `feed.maxComments` |
| ConVar | `ifruit_cfg_feed_maxComments` |
| Default | 15 |
| Range | 1 to 100 |

How many comments each post keeps.

Past the limit, the post's oldest comment is deleted. Each comment stores the player name, the SteamID64 and the text.

Effect: Lowering it deletes old comments the next time the post gets a comment.

#### Likes enabled

| Field | Value |
|-------|-------|
| Identifier | `feed.likesEnabled` |
| ConVar | `ifruit_cfg_feed_likesEnabled` |
| Default | on |
| Range | on or off |

Allows liking posts.

Each like stores only the SteamID64 of who liked, inside the post.

Effect: No data is removed.

### Automatic cleanup

#### Sweep interval

| Field | Value |
|-------|-------|
| Identifier | `retention.sweepMinutes` |
| ConVar | `ifruit_cfg_retention_sweepMinutes` |
| Default | 10 minutes |
| Range | 1 to 1440 |

How often the age and limit rules are applied.

Besides the sweep, the rules also run on every new post. Short intervals cost a little CPU on large feeds.

Effect: Removes no data by itself, it only changes when the rules are applied.

### Messages

#### WhatUp enabled

| Field | Value |
|-------|-------|
| Identifier | `chat.enabled` |
| ConVar | `ifruit_cfg_chat_enabled` |
| Default | on |
| Range | on or off |

Allows messages between online players.

The server does NOT store messages: it only relays them from one player to another and forgets. The history stays on each player's computer, in garrysmod/data/duck_ifruit/chats. Turning it off stops new messages.

Effect: No server data is removed, because the server does not keep conversations.

#### Photos in WhatUp enabled

| Field | Value |
|-------|-------|
| Identifier | `chat.images` |
| ConVar | `ifruit_cfg_chat_images` |
| Default | on |
| Range | on or off |

Allows attaching a gallery photo to a message.

The photo is sent shrunk (at most 216x288 and 40 KB) and the server does NOT keep it: it only checks that it is a valid image and relays it to the recipient, who is online and saves it on their own computer, in garrysmod/data/duck_ifruit/chatmedia. The caption goes through the same moderation as messages. There is a 3 second interval between photos.

Effect: No server data is removed, because the server does not keep chat photos.

#### Maximum message length

| Field | Value |
|-------|-------|
| Identifier | `chat.maxLength` |
| ConVar | `ifruit_cfg_chat_maxLength` |
| Default | 200 |
| Range | 20 to 200 |

Maximum number of characters per message.

The 200 ceiling comes from the protocol.

Effect: None.

### Status

#### WhatUp status enabled

| Field | Value |
|-------|-------|
| Identifier | `status.enabled` |
| ConVar | `ifruit_cfg_status_enabled` |
| Default | on |
| Range | on or off |

Lets players post statuses that their friends can see for a day.

A status is a short text or a gallery photo. The poster chooses who can see it: everyone, friends or close friends, using the lists they keep in the Phone app. The server stores the text, the photo (at most 40 KB) and the list of who viewed it, and deletes them when they expire.

Effect: Turning it off hides the Status tab. Statuses already posted are kept until they expire.

#### Photo statuses enabled

| Field | Value |
|-------|-------|
| Identifier | `status.photos` |
| ConVar | `ifruit_cfg_status_photos` |
| Default | on |
| Range | on or off |

Allows a gallery photo as a status.

Each photo is shrunk to at most 216x288 and 40 KB and is stored in garrysmod/data/duck_ifruit/status until it expires.

Effect: Photos already posted are kept until they expire.

#### How long a status lasts

| Field | Value |
|-------|-------|
| Identifier | `status.hours` |
| ConVar | `ifruit_cfg_status_hours` |
| Default | 24 hours |
| Range | 1 to 72 |

Statuses disappear after this many hours.

Every player can have at most 10 statuses at once, and the server keeps at most 300 in total, removing the oldest first.

Effect: Shortening it removes older statuses on the next cleanup, within a few minutes.

### Calls

#### Calls enabled

| Field | Value |
|-------|-------|
| Identifier | `calls.enabled` |
| ConVar | `ifruit_cfg_calls_enabled` |
| Default | on |
| Range | on or off |

Allows voice and video calls between players.

While a call is active the two players hear each other through the game's own voice system at any distance, even on servers with proximity voice chat, in 2D like a phone. Nothing is recorded. Turn it off to remove the Call feature without removing the addon.

Effect: Ends no data. Calls in progress keep running until they end.

#### Video calls enabled

| Field | Value |
|-------|-------|
| Identifier | `calls.video` |
| ConVar | `ifruit_cfg_calls_video` |
| Default | on |
| Range | on or off |

Allows video calls, shown as a live view from the other player's phone camera.

Video is not streamed. While a video call is active the server keeps the other player's position in your visibility set so your game can render what their camera sees. This costs a little server network traffic for each player in a video call. With it off, calls are voice only.

Effect: No data is removed. Video calls in progress keep running until they end.

#### Ring time

| Field | Value |
|-------|-------|
| Identifier | `calls.ringSeconds` |
| ConVar | `ifruit_cfg_calls_ringSeconds` |
| Default | 30 seconds |
| Range | 10 to 120 |

How long a call rings before it counts as missed.

After this time without an answer the call ends and the person called sees a missed call.

Effect: Removes no data.

#### Longest call

| Field | Value |
|-------|-------|
| Identifier | `calls.maxMinutes` |
| ConVar | `ifruit_cfg_calls_maxMinutes` |
| Default | 0 minutes |
| Range | 0 to 240 |

Calls are ended after this many minutes. Zero means no limit.

A safety net against calls left open by players who walked away.

Effect: Ends calls that last longer than the limit.

### Reels videos

#### Videos tab enabled

| Field | Value |
|-------|-------|
| Identifier | `videos.enabled` |
| ConVar | `ifruit_cfg_videos_enabled` |
| Default | on |
| Range | on or off |

Shows the video list added by superadmins with ifruit_addvideo.

Videos play in a browser embedded in the client and download from the address you registered, so players' IPs reach the owner of that address. That is why only superadmins can add them. Turn it off if you want no external connection at all.

Effect: No data is removed.

### Moderation

#### Blocked words

| Field | Value |
|-------|-------|
| Identifier | `moderation.blockedWords` |
| ConVar | `ifruit_cfg_moderation_blockedWords` |
| Default |  |
| Range | text |

Comma separated list. Texts containing any of them are refused.

Applies to captions, comments and messages. The comparison ignores case and looks for the word inside the text. Example: word1,word2. The player gets a generic notice and nothing is stored.

Effect: Nothing is removed. It only affects new texts.

### Audit

#### Audit enabled

| Field | Value |
|-------|-------|
| Identifier | `audit.enabled` |
| ConVar | `ifruit_cfg_audit_enabled` |
| Default | on |
| Range | on or off |

Records who changed settings and who deleted data.

The log stores date, who did it (name and SteamID64, or console), the action and a short summary. It does not store post contents or messages. Denied attempts to open the panel are logged too.

Effect: A small file at garrysmod/data/duck_ifruit/audit.json.

#### Audit entries kept

| Field | Value |
|-------|-------|
| Identifier | `audit.maxEntries` |
| ConVar | `ifruit_cfg_audit_maxEntries` |
| Default | 2000 |
| Range | 100 to 20000 |

How many audit lines the server keeps.

Past the limit, the oldest are discarded.

Effect: Lowering it deletes old audit entries.

---

## Console commands

All start with `ifruit_admin` and work on the server console, in rcon and in a superadmin's console inside the game.

| Command | What it does |
|---------|--------------|
| `help` | shows this guide in short |
| `status` | summary: posts, size, audit, blocked players and payment provider |
| `storage` | list of everything that is stored, with sizes, and of what is not |
| `catalog` | same as `storage` |
| `settings` | lists every setting with its value and default |
| `settings get <id>` | explains one setting |
| `settings set <id> <value>` | changes a setting |
| `settings reset <id>` | back to the default |
| `posts [photo\|reel] [n]` | lists the newest posts |
| `delete <id>` | deletes one post |
| `player <steamid64\|name>` | shows what exists about one person |
| `block <steamid64> [reason]` | keeps the person from posting, commenting, liking and sending messages |
| `unblock <steamid64>` | unblocks |
| `forget <steamid64> confirm` | deletes everything of the person: posts, likes, comments and the block |
| `purge <target> confirm` | bulk delete. Targets: `all`, `photo`, `reel`, `player:<steamid64>`, `older:<days>` |
| `sweep` | applies the limit and age rules now |
| `export` | makes a backup of the Snapmatic index |
| `audit [n]` | latest audit lines |

Commands that delete data first show how many posts and bytes will be deleted. To run them, repeat the command with the word `confirm` at the end.

The old `ifruit_addvideo` and `ifruit_delvideo` commands still exist and now also go into the audit log.

---

## In-game panel

Type `ifruit_adminpanel` in the console, or open the Q menu, Utilities, iFruit, Server. Tabs:

- **Overview**: counters, the table of what is stored (click a row to read the detail) and the list of what is not stored. Buttons to apply the rules now and to back up the index.
- **Settings**: all settings. Select one to read the full explanation and effect, edit the value and apply it or go back to the default.
- **Content**: newest posts, with author, date, size, likes and comments. Delete one post, all of the author's, only photos, only reels or everything.
- **Players**: who is online and who posted, with post, comment and like counts. Block, unblock or delete all of a person's data.
- **Audit**: who did what and when.
- **Help**: the short guide.

Any action that deletes data opens a confirmation window with the impact before it runs.

---

## Limit and age rules

They run on every new post and on the periodic sweep (`retention.sweepMinutes`). Order of application:

1. Age (`feed.retentionDays`): deletes posts older than the deadline.
2. Per player limit (`feed.maxPerPlayer`): deletes the oldest of whoever went past it.
3. Post limit (`feed.maxPosts`): deletes the oldest on the server.
4. Space limit (`feed.maxStorageMB`): deletes the oldest until it fits again.

Every run that deleted something writes an audit line with the reason, the count and the bytes. Clients are told and remove the post from the screen and from the local cache.

---

## Backup and restore

- `ifruit_admin export` copies the **index** (who posted what) to `data/duck_ifruit/backups`. It does not include the images.
- For a full backup, copy the whole `garrysmod/data/duck_ifruit` folder with the server stopped.
- To restore, stop the server, copy the folder back and start it. The index is `feed.json` and the images are in `media/`.
- Backups contain personal data. When you delete a person's data, also delete old backups that include them.

---

## Network and performance

- Media travels in 40 KB chunks, compressed at the source: small thumbnails, photos at decreasing quality until they fit (60 KB limit) and reels as a sheet of frames in a single JPEG (450 KB limit).
- The server sends **one chunk per player every 0.12 s**, which is at most about 330 KB/s per player, and accepts up to 24 queued requests from each. All players together are also capped by `uploads.serverKBps` (default 4096 KB/s); when more players are waiting than that allows they are served in rotation, so a wave of joins cannot flood your connection.
- Recently served photos and reels (the newest 32 files) are kept split in memory and shared between players, so a crowd asking for the same media costs one disk read, not one per player.
- The client downloads at most 3 items at a time, in priority order (what is on screen first, then the next ones), and ignores what is no longer being viewed.
- Preloading: 3 seconds after joining, each client downloads in the background the 10 newest posts of each kind (thumbnails) and the 4 newest reels and 3 newest photos in full, with at most one background download at a time. Players who do not want it can turn it off with `ifruit_preload 0`. It adds a little traffic when each player joins.
- Client cache in `data/duck_ifruit/cache`, limited to 500 files (the oldest are deleted).
- The feed is paginated: 10 posts per page, requested when the player gets close to the end.
- Language: each player picks their own (phone, Q menu); the server translates the messages it sends using the language each client publishes. The `ifruit_serverlang` ConVar (default en) applies to messages with no player, like the console.
- Profile pictures come straight from Steam: each client loads them through the game itself (AvatarImage panel), with at most 64 in memory, and the server neither sends nor stores any image. The server keeps only an in-memory table with the latest name of each SteamID64, used to update names on old posts and comments; it never goes to disk.
- To ease network and disk quickly: turn off `uploads.reels`, lower `uploads.maxReelKB` or `feed.maxStorageMB`.

---

## Privacy and deletion requests

1. `ifruit_admin player <steamid64>` shows what exists about the person.
2. `ifruit_admin forget <steamid64> confirm` deletes posts, images, likes, comments and the block.
3. Delete old backups that contain the index.
4. Comments made before version 0.3 do not store the SteamID64 and only go away if the post is deleted.

WhatUp history lives on each player's computer, so the server can neither delete nor read it.

This is a technical guide and not legal advice.

---

## Common problems

- **The panel does not open**: check that you are a superadmin (`ulx`/`sam` depending on your admin mod) and that the addon loaded without errors in the console (`ifruit_debug 1` lists every file).
- **A player says they cannot post**: check `status` (uploads on?), the setting for each kind, the interval between uploads and whether they are blocked (`player`).
- **The feed shrank on its own**: check `feed.maxPosts`, `feed.maxStorageMB`, `feed.maxPerPlayer` and `feed.retentionDays`; every automatic deletion is in the audit log with the reason.
- **I changed a setting and it came back after a restart**: put the `ifruit_cfg_...` line in `server.cfg`.
- **New files do not reach the players**: the `models/duck_ifruit` model and the materials must reach clients through FastDL or a CDN (the addon registers them with `resource.AddSingleFile`).

---

## Checklist before opening the server

- [ ] Set `feed.maxStorageMB` and `feed.maxPosts` to match your disk.
- [ ] Decide `feed.retentionDays` (zero keeps forever).
- [ ] Review the blocked words.
- [ ] Make sure only trusted superadmins exist.
- [ ] Put the `ifruit_cfg_*` lines in `server.cfg`.
- [ ] Send the model and materials through FastDL or a CDN.
- [ ] Test one post, one reel, one deletion and one `export`.
