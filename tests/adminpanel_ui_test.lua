local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true

local counter = Stubs.counter()
local check = counter.check

local CHILD_FIELDS = { VBar = true, btnUp = true, btnDown = true, btnGrip = true, lblTitle = true, Header = true }

local addedLines = 0
local frames = 0

local function proxy(class)
    local object = { class = class, lines = {} }

    return setmetatable(object, {
        __index = function(self, key)
            if CHILD_FIELDS[key] then
                local child = proxy(key)
                rawset(self, key, child)

                return child
            end

            return function() end
        end,
    })
end

local function newLine()
    local line = proxy("DListView_Line")

    line.Columns = { proxy("label"), proxy("label") }

    return line
end

vgui = {
    Create = function(class)
        local panel = proxy(class)

        if class == "DFrame" then frames = frames + 1 end

        if class == "DListView" then
            function panel:AddLine()
                addedLines = addedLines + 1
                local line = newLine()
                self.lines[#self.lines + 1] = line

                return line
            end

            function panel:GetLines() return self.lines end
            function panel:AddColumn() return proxy("column") end
            function panel:Clear() self.lines = {} end
        end

        function panel:GetVBar() return self.VBar end

        return panel
    end,
}

ScrW, ScrH = function() return 1920 end, function() return 1080 end
NOTIFY_GENERIC, NOTIFY_ERROR = 0, 1
notification = { AddLegacy = function() end }
surface = { SetDrawColor = function() end, DrawRect = function() end, PlaySound = function() end }
Derma_Query = function() end
TEXT_ALIGN_LEFT = 0

DuckIFruit = {}
local Phone = DuckIFruit

for _, path in ipairs({ "shared/sh_framework.lua", "shared/sh_config.lua", "shared/sh_settings.lua", "utilities/shared/sh_admin.lua" }) do
    Stubs.load(root, path)
end

local errors = {}
function Phone:Error(message) errors[#errors + 1] = message end

dofile(root .. "/lua/duck_ifruit/utilities/client/cl_adminpanel.lua")

local function deliverSection(section, payload)
    local json = util.TableToJSON({ section = section, data = payload })

    Stubs.deliver("IFruit_AdminData", nil, #json, json)
end

local function requestsSent()
    local names = {}

    for _, message in ipairs(Stubs.toServer) do
        if message.name == "IFruit_AdminOpen" then names[#names + 1] = message.values[1] end
    end

    return names
end

deliverSection("overview", {
    version = "1.0.0",
    stats = { posts = 3, photos = 2, reels = 1, bytes = 2048 },
    auditCount = 4,
    blockedCount = 0,
    items = { { title = "Feed", count = 3, bytes = 100, personal = true, path = "feed.json", control = "limits", contains = "posts", retention = "forever" } },
    notStored = { "chats" },
})

check("the first overview builds the frame once", frames == 1)
check("opening the frame asks for the four data tabs", table.concat(requestsSent(), ",") == "settings,posts,players,audit")

local before = addedLines

deliverSection("settings", {
    { id = "feed.maxPosts", group = "Feed and storage", type = "int", title = "Maximum stored posts", summary = "s", details = "d", impact = "i", min = 10, max = 5000, default = 200, value = 200, convar = "ifruit_cfg_feed_maxPosts" },
    { id = "feed.maxComments", group = "Feed and storage", type = "int", title = "Comments", summary = "s", details = "d", impact = "i", min = 1, max = 99, default = 5, value = 5, convar = "ifruit_cfg_feed_maxComments" },
})

check("the settings tab gets one row per setting", addedLines - before == 2)

before = addedLines

deliverSection("posts", { { id = 1, kind = "photo", name = "A", time = 0, bytes = 10, likes = 0, comments = 0, caption = "c", sid = "1" } })
deliverSection("players", { { name = "A", key = "1", online = true, posts = 1, comments = 0, likes = 0, blocked = false } })
deliverSection("audit", { { t = 0, action = "config", who = "console", detail = "x" } })

check("posts, players and audit each get their rows", addedLines - before == 3)
check("no tab raised an error while drawing", #errors == 0)

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
