local Phone = DuckIFruit
local D = Phone.Draw
local T = Phone.Colors.dark

local LOG_FILE = "duck_ifruit/calllog.json"
local LOG_LIMIT = 60
local ROW_HEIGHT = 72
local HEADER_HEIGHT = 100
local CONFIRM_SECONDS = 3

local MISSED = Color(255, 90, 90)
local OUTGOING = Color(120, 200, 255)

local Recents = {
    Name = "app.recents",
    Order = 2.2,
    Color = Color(52, 152, 219),
    Sel = 1,
    Log = {},
}

local Log = {}

Phone.CallLog = Log

local function load()
    local raw = file.Read(LOG_FILE, "DATA")
    local data = raw and util.JSONToTable(raw)

    return istable(data) and data or {}
end

local function save()
    file.Write(LOG_FILE, util.TableToJSON(Recents.Log))
end

Recents.Log = load()

local current
local unseen = 0

local function keyOf(ply)
    return IsValid(ply) and Phone.PlayerKey(ply) or nil
end

local function finish(entry)
    if not entry then return end

    table.insert(Recents.Log, 1, entry)

    while #Recents.Log > LOG_LIMIT do Recents.Log[#Recents.Log] = nil end

    if entry.dir == "missed" then unseen = unseen + 1 end

    save()
end

local function begin(dir, ply, name, video)
    current = { dir = dir, sid = keyOf(ply), name = name or "?", video = video == true, at = os.time(), duration = 0 }
end

---@param state string ringing, incoming, active or ended
---@param reason string
---@param ply Player|nil
---@param name string|nil
---@param video boolean
function Log.Update(state, reason, ply, name, video)
    if state == "ringing" then begin("out", ply, name, video) end
    if state == "incoming" then begin("in", ply, name, video) end

    if state == "active" and current then
        current.answeredAt = RealTime()
        current.video = video == true
    end

    if state ~= "ended" or not current then return end

    if current.answeredAt then
        current.duration = math.floor(RealTime() - current.answeredAt)
    elseif current.dir == "in" then
        current.dir = reason == "missed" and "missed" or "declined"
    end

    current.answeredAt = nil

    finish(current)

    current = nil
end

hook.Add("DuckIFruitCallLog", "DuckIFruit.CallLog", Log.Update)

function Recents.Open()
    unseen = 0
    Recents.Sel = 1
end

function Recents.Badge()
    return unseen
end

local function durationText(seconds)
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function describe(entry)
    if entry.dir == "missed" then return Phone.L("recents.missed"), MISSED end
    if entry.dir == "declined" then return Phone.L("recents.declined"), T.muted end

    local label = Phone.L(entry.dir == "out" and "recents.outgoing" or "recents.incoming")

    if entry.duration > 0 then label = label .. "  " .. durationText(entry.duration) end

    return label, entry.dir == "out" and OUTGOING or T.accent
end

local function drawRow(entry, y, w, selected)
    if selected then D.Round(8, y, w - 16, ROW_HEIGHT - 6, 14, T.selected) end

    Phone.Avatars.Draw(entry.sid or "0", 46, y + ROW_HEIGHT / 2 - 3, 22, entry.name, selected and T.selected or T.bg)

    local text, color = describe(entry)

    D.Text(entry.name, "IFruit_15B", 86, y + 12, entry.dir == "missed" and MISSED or T.text)
    D.Text((entry.video and Phone.L("call.video") or Phone.L("call.voice")) .. "  -  " .. text, "IFruit_13", 86, y + 38, color)
    D.Text(D.TimeAgo(entry.at), "IFruit_11", w - 24, y + 14, T.muted, TEXT_ALIGN_RIGHT)
end

local function visibleRows(h)
    return math.max(1, math.floor((h - HEADER_HEIGHT - 6) / ROW_HEIGHT))
end

function Recents.Draw(w, h)
    D.Rect(0, 0, w, h, T.bg)

    local log = Recents.Log

    if #log == 0 then
        D.Text(Phone.L("recents.empty"), "IFruit_18B", w / 2, 340, T.text, TEXT_ALIGN_CENTER)
    end

    local rows = visibleRows(h)
    local first = math.Clamp(Recents.Sel - rows + 1, 1, math.max(1, #log - rows + 1))

    for row = 0, rows - 1 do
        local entry = log[first + row]

        if not entry then break end

        drawRow(entry, HEADER_HEIGHT + 6 + row * ROW_HEIGHT, w, first + row == Recents.Sel)
    end

    D.Rect(0, 0, w, HEADER_HEIGHT, T.header)
    D.Text(Phone.L("app.recents"), "IFruit_30B", 24, 52, T.text)
end

Recents.Hints = function()
    return {
        { "hint.callVoice", "ENTER" },
        { "hint.callVideo", "V" },
        { "hint.deleteEntry", "D" },
        { "hint.clearAll", "C" },
        { "hint.move", "key.upDown" },
        { "hint.exit", "BACKSPACE" },
    }
end

local function callBack(video)
    local entry = Recents.Log[Recents.Sel]
    local ply = entry and entry.sid and Phone.FindPlayer(entry.sid)

    if not IsValid(ply) then
        Phone.Toast(Phone.L("app.call"), Phone.L("call.unavailable"))
        return
    end

    Phone.Calls.Dial(ply, video)
end

local function deleteSelected()
    if not Recents.Log[Recents.Sel] then return end

    table.remove(Recents.Log, Recents.Sel)

    Recents.Sel = math.Clamp(Recents.Sel, 1, math.max(1, #Recents.Log))
    save()
end

local function clearAll()
    if #Recents.Log == 0 then return end

    if (Recents.ArmedUntil or 0) < CurTime() then
        Recents.ArmedUntil = CurTime() + CONFIRM_SECONDS
        Phone.Toast(Phone.L("app.recents"), Phone.L("recents.armClear"))
        return
    end

    Recents.ArmedUntil = nil
    Recents.Log = {}
    Recents.Sel = 1
    save()
end

function Recents.Key(name, key)
    if name == "up" then Recents.Sel = math.max(1, Recents.Sel - 1) end
    if name == "down" then Recents.Sel = math.min(math.max(1, #Recents.Log), Recents.Sel + 1) end
    if name == "enter" then callBack(false) end
    if key == KEY_V then callBack(true) end
    if key == KEY_D then deleteSelected() end
    if key == KEY_C then clearAll() end
end

Phone.RegisterApp("recents", Recents)
