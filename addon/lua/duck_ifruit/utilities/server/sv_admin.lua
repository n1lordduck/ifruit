local Phone = DuckIFruit
local Util = Phone.Util
local Store = Phone.FeedStore
local Moderation = Phone.Moderation
local Settings = Phone.Settings
local Shared = Phone.AdminShared

Phone.Admin = Phone.Admin or {}

local Admin = Phone.Admin

local TOKEN_LIFETIME = 60
local BACKUP_DIR = Util.DataDir .. "/backups"
local SECONDS_PER_DAY = 86400

file.CreateDir(BACKUP_DIR)

---@type table<string, table>
local pending = {}

local function actorKey(actor)
    if not IsValid(actor) then return "console" end

    return Phone.PlayerKey(actor)
end

---@param bytes number
---@return string
function Admin.FormatBytes(bytes)
    if bytes >= 1048576 then return string.format("%.1f MB", bytes / 1048576) end
    if bytes >= 1024 then return string.format("%.1f KB", bytes / 1024) end

    return bytes .. " B"
end

local function postBytes(post)
    return (post.fullSize or 0) + (post.thumbSize or 0)
end

local function sumBytes(posts)
    local total = 0

    for _, post in ipairs(posts) do
        total = total + postBytes(post)
    end

    return total
end

local function issueToken(actor, action, arg)
    local token = string.format("%06X", math.random(0, 16777215))

    pending[actorKey(actor)] = {
        token = token,
        action = action,
        arg = arg,
        expires = CurTime() + TOKEN_LIFETIME,
    }

    return token
end

local function consumeToken(actor, action, arg, token)
    if token == "confirm" then return true end

    local entry = pending[actorKey(actor)]

    if not entry or entry.token ~= token then return false end
    if entry.action ~= action or entry.arg ~= arg or CurTime() > entry.expires then return false end

    pending[actorKey(actor)] = nil

    return true
end

local function planDeletePost(arg)
    local post = Store.Find(tonumber(arg) or -1)

    if not post then return nil, "post not found" end

    return {
        description = string.format("delete post %d by %s (%s)", post.id, post.name, Admin.FormatBytes(postBytes(post))),
        count = 1,
        bytes = postBytes(post),
        run = function()
            Store.RemovePosts({ post })

            return "post deleted"
        end,
    }
end

local function purgeSelector(arg)
    if arg == "all" then return function() return true end, "ALL posts" end
    if arg == "photo" then return function(post) return (post.kind or "photo") == "photo" end, "all photos" end
    if arg == "reel" then return function(post) return post.kind == "reel" end, "all reels" end

    local key = string.match(arg, "^player:(%d+)$")

    if key then return function(post) return post.sid == key end, "the posts of " .. key end

    local days = tonumber(string.match(arg, "^older:(%d+)$"))

    if days then
        local limit = os.time() - days * SECONDS_PER_DAY

        return function(post) return post.time < limit end, "posts older than " .. days .. " days"
    end
end

local function planPurge(arg)
    local selector, label = purgeSelector(tostring(arg))

    if not selector then return nil, "use: all, photo, reel, player:<steamid64> or older:<days>" end

    local posts = Store.Select(selector)

    return {
        description = string.format("delete %s: %d posts, %s", label, #posts, Admin.FormatBytes(sumBytes(posts))),
        count = #posts,
        bytes = sumBytes(posts),
        run = function()
            local count, bytes = Store.RemovePosts(posts)

            return string.format("%d posts deleted (%s)", count, Admin.FormatBytes(bytes))
        end,
    }
end

local function planForget(arg)
    if not Util.IsPlayerKey(arg) then return nil, "enter a SteamID64 (digits only)" end

    local counts = Store.CountFor(arg)

    return {
        description = string.format(
            "delete EVERYTHING of %s: %d posts, %d comments, %d likes and the block",
            arg, counts.posts, counts.comments, counts.likes
        ),
        count = counts.posts + counts.comments + counts.likes,
        bytes = 0,
        run = function()
            local removed = Store.ForgetPlayer(arg)

            return string.format("removed: %d posts, %d comments, %d likes", removed.posts, removed.comments, removed.likes)
        end,
    }
end

local function planClearAudit()
    return {
        description = "clear the audit log (" .. Phone.AuditLog.Count() .. " entries)",
        count = Phone.AuditLog.Count(),
        bytes = 0,
        run = function(actor)
            return Phone.AuditLog.Clear(actor) .. " entries removed"
        end,
    }
end

local function planExport(_, actor)
    return {
        description = "back up the Snapmatic index",
        count = 0,
        bytes = 0,
        run = function()
            local name = BACKUP_DIR .. "/feed_" .. os.date("%Y%m%d_%H%M%S") .. ".json"

            Util.WriteJson(name, {
                created = os.time(),
                by = Phone.ActorLabel(actor),
                stats = Store.Stats(),
                posts = Store.All(),
            })

            return "backup created at garrysmod/data/" .. name
        end,
    }
end

local function planBlock(arg)
    local key, reason = string.match(arg, "^(%d+)%s*(.*)$")

    if not key then return nil, "use: block <steamid64> [reason]" end

    return {
        description = "block " .. key,
        count = 1,
        bytes = 0,
        run = function(actor)
            Moderation.Block(key, reason, actor)

            return "blocked"
        end,
    }
end

local function planUnblock(arg)
    if not Util.IsPlayerKey(arg) then return nil, "enter a SteamID64" end

    return {
        description = "unblock " .. arg,
        count = 1,
        bytes = 0,
        run = function(actor)
            if Moderation.Unblock(arg, actor) then return "unblocked" end

            return "that person was not blocked"
        end,
    }
end

local function planSweep()
    return {
        description = "apply the limit and age rules now",
        count = 0,
        bytes = 0,
        run = function()
            local summary = Store.Enforce()

            if #summary == 0 then return "nothing to delete" end

            local parts = {}

            for _, rule in ipairs(summary) do
                parts[#parts + 1] = string.format("%s: %d posts", rule.label, rule.count)
            end

            return table.concat(parts, "; ")
        end,
    }
end

local ACTIONS = {
    deletePost = { confirm = false, plan = planDeletePost },
    purge = { confirm = true, plan = planPurge },
    forget = { confirm = true, plan = planForget },
    clearAudit = { confirm = true, plan = planClearAudit },
    export = { confirm = false, plan = planExport },
    block = { confirm = false, plan = planBlock },
    unblock = { confirm = false, plan = planUnblock },
    sweep = { confirm = false, plan = planSweep },
}

---@param actor Player|nil
---@param action string
---@param arg string
---@param token string|nil
---@return table result { ok, message, needConfirm, token, count, bytes }
function Admin.Run(actor, action, arg, token)
    if not Phone.IsOperator(actor) then
        return { ok = false, message = "denied" }
    end

    local definition = ACTIONS[action]

    if not definition then return { ok = false, message = "unknown action" } end

    arg = tostring(arg or "")

    local plan, err = definition.plan(arg, actor)

    if not plan then return { ok = false, message = err } end

    if definition.confirm and not consumeToken(actor, action, arg, token) then
        return {
            ok = false,
            needConfirm = true,
            token = issueToken(actor, action, arg),
            message = plan.description .. ". This cannot be undone.",
            count = plan.count,
            bytes = plan.bytes,
        }
    end

    local message = plan.run(actor)

    Phone.Audit(actor, action, plan.description)

    return { ok = true, message = message }
end

---@return table
function Admin.Overview()
    local blockedCount = 0

    for _ in pairs(Moderation.List()) do
        blockedCount = blockedCount + 1
    end

    local provider = Phone.GetPaymentProvider and Phone.GetPaymentProvider()

    return {
        version = Phone.Version,
        stats = Store.Stats(),
        items = Phone.Inventory.Scan(),
        notStored = Shared.NotStored,
        auditCount = Phone.AuditLog.Count(),
        blockedCount = blockedCount,
        paymentProvider = provider and provider.Name or nil,
    }
end

---@return table[]
function Admin.SettingsList()
    local list = {}

    for _, def in ipairs(Settings.List()) do
        list[#list + 1] = {
            id = def.id,
            group = Settings.Groups[def.group] or def.group,
            type = def.type,
            title = def.title,
            summary = def.summary,
            details = def.details,
            impact = def.impact,
            unit = def.unit,
            min = def.min,
            max = def.max,
            default = def.default,
            value = Phone.GetSetting(def.id),
            convar = Settings.ConVarName(def.id),
        }
    end

    return list
end

---@param kind string|nil photo, reel or nil for both
---@param limit number
---@return table[]
function Admin.PostList(kind, limit)
    local list = {}
    local posts = Store.All()

    for i = #posts, 1, -1 do
        local post = posts[i]

        if (not kind or kind == "" or (post.kind or "photo") == kind) and #list < limit then
            list[#list + 1] = {
                id = post.id,
                kind = post.kind or "photo",
                name = post.name,
                sid = post.sid,
                time = post.time,
                bytes = postBytes(post),
                likes = #(post.likes or {}),
                comments = #(post.comments or {}),
                caption = string.sub(post.caption or "", 1, 80),
            }
        end
    end

    return list
end

local function playerRow(key, name, online)
    local counts = Store.CountFor(key)

    return {
        key = key,
        name = name,
        online = online,
        blocked = Moderation.IsBlocked(key),
        posts = counts.posts,
        comments = counts.comments,
        likes = counts.likes,
    }
end

---@return table[]
function Admin.PlayerList()
    local rows, seen = {}, {}

    for _, ply in ipairs(player.GetAll()) do
        local key = Phone.PlayerKey(ply)

        seen[key] = true
        rows[#rows + 1] = playerRow(key, ply:Nick(), true)
    end

    for _, post in ipairs(Store.All()) do
        if not seen[post.sid] then
            seen[post.sid] = true
            rows[#rows + 1] = playerRow(post.sid, post.name, false)
        end
    end

    for key, entry in pairs(Moderation.List()) do
        if not seen[key] then
            seen[key] = true
            rows[#rows + 1] = playerRow(key, entry.name or key, false)
        end
    end

    return rows
end
