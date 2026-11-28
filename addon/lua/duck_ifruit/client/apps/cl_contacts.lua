local Phone = DuckIFruit
local D = Phone.Draw
local T = Phone.Colors.dark

local HEADER_HEIGHT = 100
local ROW_HEIGHT = 72

local Contacts = {
    Name = "app.contacts",
    Sel = 1,
    List = {},
    Mode = "all",
    Search = "",
}

local FAVORITES_FILE = "duck_ifruit/favorites.json"
local STAR_COLOR = Color(255, 200, 60)

local function loadFavorites()
    local raw = file.Read(FAVORITES_FILE, "DATA")

    return Phone.Text.DecodeSidMap(raw and util.JSONToTable(raw))
end

local favorites = loadFavorites()

local function saveFavorites()
    file.Write(FAVORITES_FILE, util.TableToJSON(Phone.Text.EncodeSidMap(favorites)))
end

local function isFavorite(ply)
    return favorites[Phone.PlayerKey(ply)] == true
end

local function before(a, b)
    local favA, favB = isFavorite(a), isFavorite(b)

    if favA ~= favB then return favA end

    return Phone.Nick(a) < Phone.Nick(b)
end

local function listed(ply)
    if ply == LocalPlayer() then return false end
    if Contacts.Mode == "favorites" and not isFavorite(ply) then return false end

    return Contacts.Search == "" or string.find(string.lower(Phone.Nick(ply)), Contacts.Search, 1, true) ~= nil
end

local REFRESH_SECONDS = 0.25

local function refreshList(force)
    local now = RealTime()

    if not force and now < (Contacts.NextRefresh or 0) then return end

    Contacts.NextRefresh = now + REFRESH_SECONDS

    local selected = Contacts.List[Contacts.Sel]

    Contacts.List = {}

    for _, ply in ipairs(player.GetAll()) do
        if listed(ply) then Contacts.List[#Contacts.List + 1] = ply end
    end

    table.sort(Contacts.List, before)

    for index, ply in ipairs(Contacts.List) do
        if ply == selected then Contacts.Sel = index end
    end

    Contacts.Sel = math.Clamp(Contacts.Sel, 1, math.max(1, #Contacts.List))
end

function Contacts.Open()
    refreshList(true)
end

local function statusOf(ply)
    if ply:GetNWBool("IFruitInCall") then return Phone.L("contacts.inCall"), T.muted end

    local info, color = hook.Run("DuckIFruitContactInfo", ply)

    return info or Phone.L("common.online"), color or T.accent
end

local function drawRow(ply, y, w, selected)
    if selected then
        D.Round(8, y, w - 16, ROW_HEIGHT - 6, 14, T.selected)
    end

    Phone.Avatars.Draw(Phone.PlayerKey(ply), 46, y + ROW_HEIGHT / 2 - 3, 22, Phone.Nick(ply), selected and T.selected or T.bg)
    D.Text(Phone.Nick(ply), "IFruit_15B", 86, y + 14, T.text)

    local info, color = statusOf(ply)
    local tag, tagColor = Phone.Circles.Describe(Phone.PlayerKey(ply))

    D.Text(info, "IFruit_13", 86, y + 40, color)

    if tag then D.Text(tag, "IFruit_11", w - 56, y + 46, tagColor, TEXT_ALIGN_RIGHT) end

    if isFavorite(ply) then D.Circle(w - 30, y + ROW_HEIGHT / 2 - 3, 6, STAR_COLOR, 12) end
end

local function visibleRows(h)
    return math.max(1, math.floor((h - HEADER_HEIGHT - 6) / ROW_HEIGHT))
end

function Contacts.Draw(w, h)
    D.Rect(0, 0, w, h, T.bg)
    refreshList()

    if #Contacts.List == 0 then
        local empty = Contacts.Mode == "favorites" and "contacts.noFavorites" or "contacts.nobody"

        D.Text(Phone.L(empty), "IFruit_18B", w / 2, 340, T.text, TEXT_ALIGN_CENTER)
    end

    local rows = visibleRows(h)
    local first = Phone.WindowStart(Contacts.Sel, #Contacts.List, rows)

    for row = 0, rows - 1 do
        local ply = Contacts.List[first + row]

        if not ply then break end

        drawRow(ply, HEADER_HEIGHT + 6 + row * ROW_HEIGHT, w, first + row == Contacts.Sel)
    end

    D.Rect(0, 0, w, HEADER_HEIGHT, T.header)
    D.Text(Phone.L(Contacts.Mode == "favorites" and "phone.tabFavorites" or "app.contacts"), "IFruit_30B", 24, 52, T.text)

    if Contacts.Search ~= "" then
        D.Text(Phone.L("contacts.searching", Contacts.Search), "IFruit_13", w - 24, 60, T.muted, TEXT_ALIGN_RIGHT)
    end
end

Contacts.Hints = {
    { "hint.sendMessage", "ENTER" },
    { "hint.callVoice", "C" },
    { "hint.callVideo", "V" },
    { "hint.favorite", "F" },
    { "hint.search", "S" },
    { "hint.circle", "G" },
    { "hint.move", "key.upDown" },
    { "hint.exit", "BACKSPACE" },
}

local function openChatWithSelected()
    local ply = Contacts.List[Contacts.Sel]

    if not IsValid(ply) then return end

    Phone.GoHome()
    Phone.OpenApp("whatup")
    Phone.OpenChat(Phone.PlayerKey(ply), Phone.Nick(ply))
end

local function callSelected(video)
    local ply = Contacts.List[Contacts.Sel]

    if IsValid(ply) and Phone.Calls then Phone.Calls.Dial(ply, video) end
end

local function toggleFavorite()
    local ply = Contacts.List[Contacts.Sel]

    if not IsValid(ply) then return end

    local key = Phone.PlayerKey(ply)

    favorites[key] = not favorites[key] or nil
    saveFavorites()
    Contacts.NextRefresh = 0
end

local function cycleCircle()
    local ply = Contacts.List[Contacts.Sel]

    if not IsValid(ply) then return end

    local key = Phone.PlayerKey(ply)

    Phone.Circles.Cycle(key)
    Contacts.NextRefresh = 0

    local tag = Phone.Circles.Describe(key)

    Phone.Toast(Phone.L("app.contacts"), Phone.L("circles.set", Phone.Nick(ply), tag or Phone.L("circles.normal")))
end

local function askSearch()
    Phone.AskText(Phone.L("contacts.searchTitle"), Contacts.Search, 24, function(text)
        Contacts.Search = string.lower(string.Trim(text))
        Contacts.Sel = 1
        Contacts.NextRefresh = 0
    end)
end

---@return boolean true when a search was active and has been cleared
function Contacts.ClearSearch()
    if Contacts.Search == "" then return false end

    Contacts.Search = ""
    Contacts.NextRefresh = 0
    Contacts.Sel = 1

    return true
end

function Contacts.Key(name, key)
    if name == "up" then Contacts.Sel = math.max(1, Contacts.Sel - 1) end
    if name == "down" then Contacts.Sel = math.min(math.max(1, #Contacts.List), Contacts.Sel + 1) end
    if name == "enter" then openChatWithSelected() end
    if key == KEY_C then callSelected(false) end
    if key == KEY_V then callSelected(true) end
    if key == KEY_F then toggleFavorite() end
    if key == KEY_S then askSearch() end
    if key == KEY_G then cycleCircle() end
end

Phone.RegisterApp("contacts", Contacts)
