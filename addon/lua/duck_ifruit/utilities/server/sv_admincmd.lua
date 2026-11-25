local Phone = DuckIFruit
local Util = Phone.Util
local Admin = Phone.Admin
local Store = Phone.FeedStore
local Settings = Phone.Settings
local Shared = Phone.AdminShared

local DEFAULT_LIST = 20
local MAX_LIST = 100

local COMMANDS = {}

local function makePrinter(actor)
    if IsValid(actor) then
        return function(text) actor:PrintMessage(HUD_PRINTCONSOLE, text .. "\n") end
    end

    return function(text) print(text) end
end

local function formatDate(timestamp)
    return os.date("%Y-%m-%d %H:%M", timestamp or 0)
end

local function findPlayerKey(text)
    if Util.IsPlayerKey(text) then return text end

    local needle = string.lower(text or "")

    for _, ply in ipairs(player.GetAll()) do
        if string.find(string.lower(ply:Nick()), needle, 1, true) then
            return Phone.PlayerKey(ply)
        end
    end
end

local function lastArgIsConfirm(args)
    return args[#args] == "confirm"
end

local function joined(args, first, last)
    local parts = {}

    for i = first, last do
        parts[#parts + 1] = args[i]
    end

    return table.concat(parts, " ")
end

local function runAction(out, actor, action, arg, confirmed)
    local result = Admin.Run(actor, action, arg, confirmed and "confirm" or nil)

    if result.needConfirm then
        out(result.message)
        out("To run it, repeat the command with the word confirm at the end.")

        return
    end

    out(result.ok and result.message or ("error: " .. tostring(result.message)))
end

COMMANDS.help = function(out)
    for line in string.gmatch(Phone.Lang.Get("en", "admin.helpText"), "[^\n]*") do
        out(line)
    end

    out("")
    out("COMMANDS")
    out("  status                       summary of what the server stores")
    out("  storage                      files, sizes and what is NOT stored")
    out("  settings [get|set|reset]     view and change settings")
    out("  posts [photo|reel] [n]       list posts")
    out("  delete <id>                  delete one post")
    out("  player <steamid64|name>      data about one person")
    out("  block <steamid64> [reason]   block the person")
    out("  unblock <steamid64>          unblock")
    out("  forget <steamid64> confirm   delete EVERYTHING of the person")
    out("  purge <target> confirm       bulk delete: all, photo, reel, player:<id>, older:<days>")
    out("  sweep                        apply the limit and age rules now")
    out("  export                       back up the Snapmatic index")
    out("  audit [n]                    latest audit lines")
    out("  catalog                      what each stored item is")
end

COMMANDS.status = function(out)
    local overview = Admin.Overview()
    local stats = overview.stats

    out("DuckIFruit " .. overview.version)
    out(string.format("posts: %d (%d photos, %d reels), %s", stats.posts, stats.photos, stats.reels, Admin.FormatBytes(stats.bytes)))
    out(string.format("audit: %d entries, blocked: %d", overview.auditCount, overview.blockedCount))
    out("payments: " .. (overview.paymentProvider or "no provider"))
    out("uploads: " .. (Phone.GetSetting("uploads.enabled") and "enabled" or "OFF"))
end

COMMANDS.storage = function(out)
    out("WHAT THE SERVER STORES")

    for _, item in ipairs(Phone.Inventory.Scan()) do
        out(string.format("- %s%s", item.title, item.personal and " [personal data]" or ""))
        out("    where:    " .. item.path)
        out(string.format("    size:     %d items, %s", item.count, Admin.FormatBytes(item.bytes)))
        out("    contains: " .. item.contains)
        out("    kept:     " .. item.retention)
        out("    control:  " .. item.control)
    end

    out("")
    out("WHAT THE SERVER DOES NOT STORE")

    for _, line in ipairs(Shared.NotStored) do
        out("- " .. line)
    end
end

COMMANDS.catalog = COMMANDS.storage

local function printSettingLine(out, def)
    local value = Phone.GetSetting(def.id)
    local marker = value == def.default and "" or "  (changed)"

    out(string.format("  %-26s = %-8s default %-8s %s%s", def.id, tostring(value), tostring(def.default), def.title, marker))
end

local function printSettingDetails(out, def)
    out(def.id .. " - " .. def.title)
    out("  value: " .. tostring(Phone.GetSetting(def.id)) .. ", default: " .. tostring(def.default) .. (def.unit and (" " .. def.unit) or ""))
    out("  convar: " .. Settings.ConVarName(def.id))
    out("  " .. def.summary)
    out("  " .. def.details)
    out("  Effect: " .. def.impact)
end

local function listSettings(out)
    local current

    for _, def in ipairs(Settings.List()) do
        if def.group ~= current then
            current = def.group
            out("[" .. (Settings.Groups[def.group] or def.group) .. "]")
        end

        printSettingLine(out, def)
    end
end

COMMANDS.settings = function(out, actor, args)
    local verb = args[2]

    if not verb or verb == "list" then
        listSettings(out)
        return
    end

    local def = Settings.Definitions[args[3] or ""]

    if not def then
        out("unknown setting. Use settings to see the list.")
        return
    end

    if verb == "get" then
        printSettingDetails(out, def)
        return
    end

    if verb == "set" then
        local ok, err = Phone.SetSetting(def.id, joined(args, 4, #args), actor)

        out(ok and (def.id .. " = " .. tostring(Phone.GetSetting(def.id))) or ("error: " .. tostring(err)))
        return
    end

    if verb == "reset" then
        Phone.ResetSetting(def.id, actor)
        out(def.id .. " reset to default: " .. tostring(def.default))

        return
    end

    out("use: settings [list|get <id>|set <id> <value>|reset <id>]")
end

COMMANDS.posts = function(out, _, args)
    local kind = (args[2] == "photo" or args[2] == "reel") and args[2] or nil
    local count = tonumber(args[kind and 3 or 2]) or DEFAULT_LIST

    for _, post in ipairs(Admin.PostList(kind, math.Clamp(count, 1, MAX_LIST))) do
        out(string.format("#%-5d %-5s %-16s %s %8s  likes %-3d comments %-3d  %s",
            post.id, post.kind, string.sub(post.name, 1, 16), formatDate(post.time),
            Admin.FormatBytes(post.bytes), post.likes, post.comments, post.caption))
    end
end

COMMANDS.delete = function(out, actor, args)
    runAction(out, actor, "deletePost", args[2] or "", true)
end

COMMANDS.player = function(out, _, args)
    local key = findPlayerKey(joined(args, 2, #args))

    if not key then
        out("player not found")
        return
    end

    local counts = Store.CountFor(key)

    out("SteamID64: " .. key)
    out(string.format("posts: %d, comments: %d, likes: %d", counts.posts, counts.comments, counts.likes))
    out("blocked: " .. (Phone.Moderation.IsBlocked(key) and "yes" or "no"))
    out("To delete everything of this person: forget " .. key .. " confirm")
end

COMMANDS.block = function(out, actor, args)
    local key = findPlayerKey(args[2] or "")

    if not key then
        out("player not found")
        return
    end

    runAction(out, actor, "block", key .. " " .. joined(args, 3, #args), true)
end

COMMANDS.unblock = function(out, actor, args)
    runAction(out, actor, "unblock", args[2] or "", true)
end

COMMANDS.forget = function(out, actor, args)
    runAction(out, actor, "forget", args[2] or "", lastArgIsConfirm(args))
end

COMMANDS.purge = function(out, actor, args)
    runAction(out, actor, "purge", args[2] or "", lastArgIsConfirm(args))
end

COMMANDS.sweep = function(out, actor)
    runAction(out, actor, "sweep", "", true)
end

COMMANDS.export = function(out, actor)
    runAction(out, actor, "export", "", true)
end

COMMANDS.audit = function(out, _, args)
    local count = math.Clamp(tonumber(args[2]) or DEFAULT_LIST, 1, 200)

    for _, entry in ipairs(Phone.AuditLog.Recent(count)) do
        out(string.format("%s  %-12s %-30s %s", formatDate(entry.t), entry.action, entry.who, entry.detail))
    end
end

---@param out function(text)
---@param actor Player|nil
---@param args string[] args[1] is the subcommand
function Admin.Dispatch(out, actor, args)
    local handler = COMMANDS[args[1] or "help"]

    if not handler then
        out("unknown command. Use: ifruit_admin help")
        return
    end

    handler(out, actor, args)
end

local SUBCOMMANDS = {}

for name in pairs(COMMANDS) do
    SUBCOMMANDS[#SUBCOMMANDS + 1] = name
end

table.sort(SUBCOMMANDS)

concommand.Add("ifruit_admin", function(ply, _, args)
    if not Phone.IsOperator(ply) then
        Phone.Audit(ply, "denied", "ifruit_admin " .. table.concat(args, " "))

        return
    end

    Admin.Dispatch(makePrinter(ply), ply, args)
end)
