local Phone = DuckIFruit

local CIRCLES_FILE = "duck_ifruit/circles.json"
local MAX_ENTRIES = 200
local SYNC_DELAY = 5

local NORMAL, FRIEND, CLOSE, BLOCKED = 0, 1, 2, 3
local LEVEL_COUNT = 4

local Circles = { Level = { Normal = NORMAL, Friend = FRIEND, Close = CLOSE, Blocked = BLOCKED } }

Phone.Circles = Circles

local function load()
    local raw = file.Read(CIRCLES_FILE, "DATA")

    return Phone.Text.DecodeSidMap(raw and util.JSONToTable(raw))
end

local mine = load()

local function save()
    file.Write(CIRCLES_FILE, util.TableToJSON(Phone.Text.EncodeSidMap(mine)))
end

---@param key string player key
---@return number level 0 normal, 1 friend, 2 close friend, 3 blocked
function Circles.Get(key)
    return mine[key] or NORMAL
end

local function count()
    local total = 0

    for _ in pairs(mine) do total = total + 1 end

    return total
end

local function send(replace, entries)
    net.Start("IFruit_CircleSet")
    net.WriteBool(replace)
    net.WriteUInt(#entries, 16)

    for _, entry in ipairs(entries) do
        net.WriteString(entry.key)
        net.WriteUInt(entry.level, 2)
    end

    net.SendToServer()
end

---@param key string
---@param level number
---@return boolean saved false when the list is full
function Circles.Set(key, level)
    if level ~= NORMAL and not mine[key] and count() >= MAX_ENTRIES then return false end

    mine[key] = level ~= NORMAL and level or nil

    save()
    send(false, { { key = key, level = level } })

    return true
end

---@param key string
---@return number level the new level
function Circles.Cycle(key)
    local current = Circles.Get(key)
    local nextLevel = (current + 1) % LEVEL_COUNT

    if not Circles.Set(key, nextLevel) then return current end

    return nextLevel
end

---@param key string
---@return boolean
function Circles.IsBlocked(key)
    return Circles.Get(key) == BLOCKED
end

local function syncAll()
    local entries = {}

    for key, level in pairs(mine) do entries[#entries + 1] = { key = key, level = level } end

    send(true, entries)
end

Phone.OnReady(function()
    timer.Simple(SYNC_DELAY, syncAll)
end)

local LABELS = { [FRIEND] = "circles.friend", [CLOSE] = "circles.close", [BLOCKED] = "circles.blocked" }
local COLORS = { [FRIEND] = Color(90, 170, 255), [CLOSE] = Color(255, 200, 60), [BLOCKED] = Color(255, 90, 90) }

---@param key string
---@return string|nil label text for the level, nil for normal
---@return Color|nil color
function Circles.Describe(key)
    local level = Circles.Get(key)

    if level == NORMAL then return nil end

    return Phone.L(LABELS[level]), COLORS[level]
end
