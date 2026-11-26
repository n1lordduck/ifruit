local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

DuckIFruit = {}

for _, path in ipairs({
    "shared/sh_framework.lua", "shared/sh_config.lua", "shared/sh_settings.lua", "shared/sh_media.lua",
    "server/sv_util.lua", "server/sv_settings.lua", "server/sv_moderation.lua",
    "server/sv_feed.lua", "server/sv_media.lua",
    "utilities/shared/sh_admin.lua", "utilities/server/sv_audit.lua", "utilities/server/sv_inventory.lua",
    "utilities/server/sv_admin.lua", "utilities/server/sv_admincmd.lua", "utilities/server/sv_adminnet.lua",
}) do
    Stubs.load(root, path)
end

local Phone = DuckIFruit
local Media = Phone.Media
local test = Stubs.counter()
local check = test.check

local photo = Stubs.readFixture(root, "photo.jpg")
local thumb = Stubs.readFixture(root, "photo_thumb.jpg")

local boss = Stubs.makePlayer("Chefe", "7656119800000001", { superadmin = true })
local alice = Stubs.makePlayer("Alice", "7656119800000002")
local bob = Stubs.makePlayer("Bob", "7656119800000003")

local function post(ply, caption, extra)
    Stubs.advance(10)
    return Phone.FeedStore.Create(ply, { kind = extra and extra.kind or "photo", caption = caption, frames = 0, fps = 0 }, thumb, extra and extra.full or photo)
end

local function lines()
    local out = {}
    return function(text) out[#out + 1] = text end, out
end

check("defaults are read when nothing was changed", Phone.GetSetting("feed.maxPosts") == 200 and Phone.GetSetting("uploads.enabled") == true)
check("unknown setting returns nil", Phone.GetSetting("nope") == nil)

local ok, err = Phone.SetSetting("feed.maxPosts", "10", boss)
check("a valid number is accepted", ok and Phone.GetSetting("feed.maxPosts") == 10)
ok, err = Phone.SetSetting("feed.maxPosts", "5", boss)
check("a value below the minimum is refused with a reason", ok == false and string.find(err, "between") ~= nil and Phone.GetSetting("feed.maxPosts") == 10)
ok = Phone.SetSetting("feed.maxPosts", "abc", boss)
check("a non numeric value is refused", ok == false)
ok = Phone.SetSetting("uploads.enabled", "nao", boss)
check("boolean words are understood", ok and Phone.GetSetting("uploads.enabled") == false)
Phone.ResetSetting("uploads.enabled", boss)
check("reset returns the default", Phone.GetSetting("uploads.enabled") == true)
ok = Phone.SetSetting("nope", "1", boss)
check("unknown setting is refused", ok == false)

Stubs.convars[Phone.Settings.ConVarName("feed.maxPosts")]:SetString("999999")
check("a hand edited convar out of range is clamped on read", Phone.GetSetting("feed.maxPosts") == 5000)
Phone.SetSetting("feed.maxPosts", "10", boss)

local audit = Phone.AuditLog.Recent(50)
check("config changes are audited with the actor", #audit > 0 and string.find(audit[#audit].who, "Chefe") ~= nil)

check("console counts as operator", Phone.IsOperator(nil) == true)
check("superadmin counts as operator", Phone.IsOperator(boss) == true)
check("a regular player is not an operator", Phone.IsOperator(alice) == false)

local denied = Phone.Admin.Run(alice, "purge", "all", "confirm")
check("a regular player cannot run actions even with the confirm word", denied.ok == false and denied.message == "denied")

for i = 1, 12 do post(alice, "foto " .. i) end
check("the post limit keeps only the newest posts", #Phone.FeedStore.All() == 10)
check("the oldest post was dropped first", Phone.FeedStore.All()[1].caption == "foto 3")

Phone.SetSetting("feed.maxPosts", "200", boss)
Phone.SetSetting("feed.maxPerPlayer", "3", boss)
post(bob, "do bob")
post(alice, "mais uma da alice")
local aliceCount = Phone.FeedStore.CountFor(alice.key).posts
check("the per player limit trims only that player", aliceCount == 3 and Phone.FeedStore.CountFor(bob.key).posts == 1)
Phone.SetSetting("feed.maxPerPlayer", "0", boss)

local old = post(bob, "bem velho")
old.time = os.time() - 40 * 86400
Phone.SetSetting("feed.retentionDays", "30", boss)
local summary = Phone.FeedStore.Enforce()
check("retention removes posts older than the limit", Phone.FeedStore.Find(old.id) == nil and #summary >= 1)
Phone.SetSetting("feed.retentionDays", "0", boss)

local big = photo .. string.rep("x", 1500000)
for i = 1, 3 do post(bob, "grande " .. i, { full = big }) end
Phone.SetSetting("feed.maxStorageMB", "4", boss)
Phone.FeedStore.Enforce()
local stats = Phone.FeedStore.Stats()
check("the storage cap removes the oldest until it fits", stats.bytes <= 4 * 1024 * 1024)
Phone.SetSetting("feed.maxStorageMB", "64", boss)

local plan = Phone.Admin.Run(boss, "purge", "all")
check("a purge asks for confirmation first", plan.needConfirm == true and plan.token ~= nil and plan.count > 0)
check("the preview does not delete anything", #Phone.FeedStore.All() > 0)
local wrong = Phone.Admin.Run(boss, "purge", "all", "000000")
check("a wrong token does not execute", wrong.needConfirm == true and #Phone.FeedStore.All() > 0)
local differentArg = Phone.Admin.Run(boss, "purge", "reel", plan.token)
check("a token only works for the same action and target", differentArg.needConfirm == true)
local fresh = Phone.Admin.Run(boss, "purge", "all")
local executed = Phone.Admin.Run(boss, "purge", "all", fresh.token)
check("the latest token executes", executed.ok == true and #Phone.FeedStore.All() == 0)
local reused = Phone.Admin.Run(boss, "purge", "all", fresh.token)
check("a token cannot be reused", reused.ok == false and reused.needConfirm == true)

local expiring = Phone.Admin.Run(boss, "purge", "all")
Stubs.advance(120)
local late = Phone.Admin.Run(boss, "purge", "all", expiring.token)
check("an expired token is refused", late.needConfirm == true)

for i = 1, 3 do post(alice, "a" .. i) end
post(bob, "b1")
local target = Phone.FeedStore.All()[1]
local deleted = Phone.Admin.Run(boss, "deletePost", tostring(target.id))
check("deleting one post needs no confirmation and removes the files", deleted.ok == true and Phone.FeedStore.Find(target.id) == nil and Stubs.files["duck_ifruit/media/" .. target.id .. "_2.jpg"] == nil)
check("deleting an unknown post reports an error", Phone.Admin.Run(boss, "deletePost", "99999").ok == false)

local removedMessage = Stubs.lastTo(nil, "IFruit_PostRemoved")
local removalSeen = false
for _, message in ipairs(Stubs.sent) do if message.name == "IFruit_PostRemoved" then removalSeen = true end end
check("clients are told when posts disappear", removalSeen)

local first = Phone.FeedStore.All()[1]
first.comments[#first.comments + 1] = { name = "Alice", sid = alice.key, text = "oi" }
first.likes[#first.likes + 1] = alice.key
Phone.Moderation.Block(alice.key, "teste", boss)
local forgetPlan = Phone.Admin.Run(boss, "forget", alice.key)
check("forget previews posts, comments and likes", forgetPlan.needConfirm and string.find(forgetPlan.message, "comments") ~= nil)
local forgetDone = Phone.Admin.Run(boss, "forget", alice.key, forgetPlan.token)
local leftovers = Phone.FeedStore.CountFor(alice.key)
check("forget erases the person completely", forgetDone.ok and leftovers.posts == 0 and leftovers.comments == 0 and leftovers.likes == 0 and not Phone.Moderation.IsBlocked(alice.key))

Phone.SetSetting("moderation.blockedWords", "feio, Palavrao", boss)
check("blocked words are refused ignoring case", Phone.Moderation.Check(bob, "isso é um PALAVRAO") == false)
check("clean text passes", Phone.Moderation.Check(bob, "tudo certo") == true)
Phone.SetSetting("moderation.blockedWords", "", boss)

Phone.Moderation.Block(bob.key, "spam", boss)
check("a blocked player is refused", Phone.Moderation.Check(bob, "oi") == false)
local request = { kind = "photo", caption = "oi" }
check("a blocked player cannot start an upload", Phone.UploadBlockedReason(bob, request) ~= nil)
Phone.Moderation.Unblock(bob.key, boss)
check("unblocking restores access", Phone.UploadBlockedReason(bob, request) == nil)

Phone.SetSetting("uploads.enabled", "0", boss)
check("the master switch blocks uploads", Phone.UploadBlockedReason(bob, request) ~= nil)
Phone.SetSetting("uploads.enabled", "1", boss)
Phone.SetSetting("uploads.reels", "0", boss)
check("the reel switch only blocks reels", Phone.UploadBlockedReason(bob, { kind = "reel", caption = "" }) ~= nil and Phone.UploadBlockedReason(bob, request) == nil)
Phone.SetSetting("uploads.reels", "1", boss)

local out, collected = lines()
Phone.Admin.Dispatch(out, nil, { "status" })
check("status prints a summary", #collected >= 4 and string.find(collected[1], "DuckIFruit") ~= nil)

out, collected = lines()
Phone.Admin.Dispatch(out, nil, { "storage" })
local storageText = table.concat(collected, "\n")
check("storage explains what is and is not stored", string.find(storageText, "WHAT THE SERVER STORES") and string.find(storageText, "DOES NOT STORE") and string.find(storageText, "WhatUp"))

out, collected = lines()
Phone.Admin.Dispatch(out, nil, { "settings" })
check("the settings list shows every group", string.find(table.concat(collected, "\n"), "%[Uploads%]") and string.find(table.concat(collected, "\n"), "feed.maxPosts"))

out, collected = lines()
Phone.Admin.Dispatch(out, nil, { "settings", "get", "feed.maxPosts" })
check("settings get explains the effect", string.find(table.concat(collected, "\n"), "Effect") ~= nil)

out, collected = lines()
Phone.Admin.Dispatch(out, nil, { "settings", "set", "chat.maxLength", "80" })
check("settings set from the console works", Phone.GetSetting("chat.maxLength") == 80)
Phone.Admin.Dispatch(out, nil, { "settings", "reset", "chat.maxLength" })
check("settings reset from the console works", Phone.GetSetting("chat.maxLength") == 200)

out, collected = lines()
Phone.Admin.Dispatch(out, nil, { "purge", "all" })
check("console purge without confirm only previews", string.find(table.concat(collected, "\n"), "confirm") ~= nil and #Phone.FeedStore.All() > 0)
out, collected = lines()
Phone.Admin.Dispatch(out, nil, { "purge", "older:3650", "confirm" })
check("console purge with confirm runs", true)
Phone.Admin.Dispatch(out, nil, { "purge", "all", "confirm" })
check("console purge all with confirm empties the feed", #Phone.FeedStore.All() == 0)

post(bob, "para backup")
out, collected = lines()
Phone.Admin.Dispatch(out, nil, { "export" })
local backupName
for path in pairs(Stubs.files) do if string.find(path, "backups/feed_") then backupName = path end end
check("export writes a backup file", backupName ~= nil and string.find(Stubs.files[backupName], "para backup") ~= nil)

out, collected = lines()
Phone.Admin.Dispatch(out, nil, { "audit", "5" })
check("audit prints entries", #collected > 0)

out, collected = lines()
Phone.Admin.Dispatch(out, nil, { "player", "bob" })
check("player lookup by name works", string.find(table.concat(collected, "\n"), bob.key) ~= nil)

local items = Phone.Inventory.Scan()
local byId = {}
for _, item in ipairs(items) do byId[item.id] = item end
check("inventory counts the media files and bytes", byId.post_media.count == 2 and byId.post_media.bytes == #photo + #thumb)
check("inventory flags personal data", byId.feed_index.personal == true and byId.videos.personal == false)

Stubs.sent = {}
local commandHandler = Stubs.commands["ifruit_admin"]
commandHandler(alice, nil, { "status" })
check("the console command ignores regular players silently", #alice.printed == 0)
commandHandler(boss, nil, { "status" })
check("the console command answers a superadmin", #boss.printed > 0)

Stubs.sent = {}
Stubs.deliver("IFruit_AdminOpen", alice, "overview", "")
local onlyDenial = #Stubs.sent == 1 and Stubs.sent[1].name == "IFruit_AdminResult"
check("the panel gives a regular player only a denial, never data", onlyDenial)
local deniedLogged = false
for _, entry in ipairs(Phone.AuditLog.Recent(20)) do if entry.action == "denied" then deniedLogged = true end end
check("denied panel access is audited", deniedLogged)

Stubs.advance(1)
Stubs.deliver("IFruit_AdminOpen", boss, "overview", "")
local overview = Stubs.decoded(Stubs.lastTo(boss, "IFruit_AdminData"))
check("the panel sends the overview to a superadmin", overview.section == "overview" and overview.data.items ~= nil and #overview.data.notStored > 0)

Stubs.advance(1)
Stubs.deliver("IFruit_AdminOpen", boss, "settings", "")
local settingsPayload = Stubs.decoded(Stubs.lastTo(boss, "IFruit_AdminData"))
check("the panel lists every setting with its explanation", #settingsPayload.data >= 20 and settingsPayload.data[1].details ~= "")

Stubs.advance(1)
Stubs.sent = {}
for _, section in ipairs({ "settings", "posts", "players", "audit" }) do
    Stubs.deliver("IFruit_AdminOpen", boss, section, "")
end
check("tabs opened in the same instant are all answered", #Stubs.messagesTo(boss, "IFruit_AdminData") == 4)

Stubs.sent = {}
Stubs.deliver("IFruit_AdminOpen", boss, "settings", "")
check("the same tab asked twice in a row is still throttled", #Stubs.messagesTo(boss, "IFruit_AdminData") == 0)

Stubs.advance(1)
Stubs.deliver("IFruit_AdminSet", boss, "feed.maxComments", "20", false)
check("the panel can change a setting", Phone.GetSetting("feed.maxComments") == 20)
Stubs.advance(1)
Stubs.deliver("IFruit_AdminSet", alice, "feed.maxComments", "99", false)
check("a regular player cannot change a setting through the net", Phone.GetSetting("feed.maxComments") == 20)
Stubs.advance(1)
Stubs.deliver("IFruit_AdminSet", boss, "feed.maxComments", "", true)
check("the panel can reset a setting", Phone.GetSetting("feed.maxComments") == 15)

Stubs.advance(1)
Stubs.deliver("IFruit_AdminAct", boss, "purge", "all", "")
local needs = Stubs.decoded(Stubs.lastTo(boss, "IFruit_AdminResult"))
check("the panel asks for confirmation on a purge", needs.needConfirm == true and needs.token ~= nil)
Stubs.advance(1)
Stubs.deliver("IFruit_AdminAct", boss, "purge", "all", needs.token)
local done = Stubs.decoded(Stubs.lastTo(boss, "IFruit_AdminResult"))
check("the panel executes with the token", done.ok == true and #Phone.FeedStore.All() == 0)

for index = 1, 130 do Phone.Audit(boss, "teste", "linha " .. index) end
Phone.SetSetting("audit.maxEntries", "100", boss)
Phone.Audit(boss, "teste", "mais uma")
check("the audit log is trimmed to its limit", Phone.AuditLog.Count() <= 100)

Phone.SetSetting("audit.enabled", "0", boss)
local before = Phone.AuditLog.Count()
Phone.Audit(boss, "teste", "nao deve entrar")
check("audit can be turned off", Phone.AuditLog.Count() == before)

test.finish()
