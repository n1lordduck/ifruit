local Phone = DuckIFruit
local D = Phone.Draw
local C = Phone.Colors

local NOTES_FILE = "duck_ifruit/usernotes.json"
local NOTE_LIMIT = 100
local TEXT_MAX = 400
local ROW_HEIGHT = 74
local HEADER_HEIGHT = 100
local READ_LINE = 26
local SCROLL_STEP = 52
local CONFIRM_SECONDS = 3

local PAPER = Color(255, 247, 214)
local PIN_COLOR = Color(255, 160, 40)

local Notes = {
    Name = "app.notes",
    Order = 13,
    Color = Color(250, 200, 50),
    StatusDark = true,
    View = "list",
    Sel = 1,
    Scroll = 0,
    List = {},
}

local function load()
    local raw = file.Read(NOTES_FILE, "DATA")
    local data = raw and util.JSONToTable(raw)

    return istable(data) and data or {}
end

local function save()
    file.Write(NOTES_FILE, util.TableToJSON(Notes.List))
end

local function sortNotes()
    table.sort(Notes.List, function(a, b)
        if (a.pinned == true) ~= (b.pinned == true) then return a.pinned == true end

        return a.at > b.at
    end)
end

Notes.List = load()
sortNotes()

local function title(note)
    local first = string.match(note.text, "^[^\n]*") or ""

    return string.sub(first, 1, 28)
end

local function selected()
    return Notes.List[Notes.Sel]
end

local function selectNote(note)
    sortNotes()

    for index, candidate in ipairs(Notes.List) do
        if candidate == note then Notes.Sel = index end
    end
end

function Notes.Open()
    Notes.View = "list"
    Notes.Sel = math.Clamp(Notes.Sel, 1, math.max(1, #Notes.List))
end

local function visibleRows(h)
    return math.max(1, math.floor((h - HEADER_HEIGHT - 6) / ROW_HEIGHT))
end

local function drawRow(note, y, w, isSelected)
    if isSelected then D.Round(10, y, w - 20, ROW_HEIGHT - 8, 14, Color(255, 236, 170)) end

    D.Text(title(note), "IFruit_15B", 30, y + 12, C.text)
    D.Text(os.date("%d/%m %H:%M", note.at), "IFruit_11", 30, y + 40, C.muted)

    if note.pinned then D.Circle(w - 34, y + 22, 7, PIN_COLOR, 12) end
end

local function drawList(w, h)
    D.Rect(0, 0, w, h, PAPER)

    if #Notes.List == 0 then
        D.Text(Phone.L("notes2.empty"), "IFruit_18B", w / 2, 340, C.muted, TEXT_ALIGN_CENTER)
        D.Text(Phone.L("notes2.emptyHint"), "IFruit_13", w / 2, 376, C.muted, TEXT_ALIGN_CENTER)
    end

    local rows = visibleRows(h)
    local first = math.Clamp(Notes.Sel - rows + 1, 1, math.max(1, #Notes.List - rows + 1))

    for row = 0, rows - 1 do
        local note = Notes.List[first + row]

        if not note then break end

        drawRow(note, HEADER_HEIGHT + 6 + row * ROW_HEIGHT, w, first + row == Notes.Sel)
    end

    D.Rect(0, 0, w, HEADER_HEIGHT - 6, PAPER)
    D.Text(Phone.L("app.notes"), "IFruit_30B", 28, 56, C.text)
end

local function drawRead(w, h)
    local note = selected()

    D.Rect(0, 0, w, h, PAPER)

    if not note then return end

    local lines = {}

    for paragraph in string.gmatch(note.text .. "\n", "([^\n]*)\n") do
        for _, line in ipairs(D.Wrap(paragraph, "IFruit_15", w - 60)) do lines[#lines + 1] = line end
    end

    local visible = math.floor((h - HEADER_HEIGHT - 20) / READ_LINE)

    Notes.MaxScroll = math.max(0, #lines - visible)
    Notes.Scroll = math.Clamp(Notes.Scroll, 0, Notes.MaxScroll)

    for index = 1, visible do
        local line = lines[Notes.Scroll + index]

        if not line then break end

        D.Text(line, "IFruit_15", 30, HEADER_HEIGHT + 8 + (index - 1) * READ_LINE, C.text)
    end

    D.Rect(0, 0, w, HEADER_HEIGHT - 6, PAPER)
    D.Text(os.date("%d/%m/%Y %H:%M", note.at), "IFruit_13", 28, 60, C.muted)
end

function Notes.Draw(w, h)
    if Notes.View == "read" then drawRead(w, h) else drawList(w, h) end
end

function Notes.Hints()
    if Notes.View == "read" then
        return {
            { "hint.edit", "E" },
            { "hint.notePin", "P" },
            { "hint.deleteEntry", "D" },
            { "hint.scroll", "key.upDown" },
            { "hint.back", "BACKSPACE" },
        }
    end

    return { { "hint.open", "ENTER" }, { "hint.noteNew", "A" }, { "hint.notePin", "P" }, { "hint.move", "key.upDown" }, { "hint.exit", "BACKSPACE" } }
end

local function newNote()
    if #Notes.List >= NOTE_LIMIT then
        Phone.Toast(Phone.L("app.notes"), Phone.L("notes2.full"))
        return
    end

    Phone.AskText(Phone.L("notes2.new"), "", TEXT_MAX, function(text)
        if text == "" then return end

        local note = { text = text, at = os.time() }

        Notes.List[#Notes.List + 1] = note

        selectNote(note)
        save()
    end)
end

local function editNote(note)
    Phone.AskText(Phone.L("notes2.edit"), note.text, TEXT_MAX, function(text)
        if text == "" then return end

        note.text = text
        note.at = os.time()

        selectNote(note)
        save()
    end)
end

local function togglePin(note)
    note.pinned = not note.pinned or nil

    selectNote(note)
    save()
end

local function deleteNote()
    if (Notes.ArmedUntil or 0) < CurTime() then
        Notes.ArmedUntil = CurTime() + CONFIRM_SECONDS
        Phone.Toast(Phone.L("app.notes"), Phone.L("notes2.armDelete"))
        return
    end

    Notes.ArmedUntil = nil

    table.remove(Notes.List, Notes.Sel)

    Notes.Sel = math.Clamp(Notes.Sel, 1, math.max(1, #Notes.List))
    Notes.View = "list"
    save()
end

function Notes.Key(name, key)
    if Notes.View == "read" then
        if name == "up" then Notes.Scroll = math.max(0, Notes.Scroll - 1) end
        if name == "down" then Notes.Scroll = math.min(Notes.MaxScroll or 0, Notes.Scroll + 1) end

        local note = selected()

        if note and key == KEY_E then editNote(note) end
        if note and key == KEY_P then togglePin(note) end
        if note and key == KEY_D then deleteNote() end

        return
    end

    if name == "up" then Notes.Sel = math.max(1, Notes.Sel - 1) end
    if name == "down" then Notes.Sel = math.min(math.max(1, #Notes.List), Notes.Sel + 1) end
    if key == KEY_A then newNote() end

    local note = selected()

    if not note then return end

    if name == "enter" then
        Notes.View = "read"
        Notes.Scroll = 0
    end

    if key == KEY_P then togglePin(note) end
end

function Notes.Back()
    if Notes.View ~= "read" then return false end

    Notes.View = "list"

    return true
end

Phone.RegisterApp("notes", Notes)
