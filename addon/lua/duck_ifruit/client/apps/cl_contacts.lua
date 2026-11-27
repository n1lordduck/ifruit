local Phone = DuckIFruit
local D = Phone.Draw
local T = Phone.Colors.dark

local HEADER_HEIGHT = 100
local ROW_HEIGHT = 72

local Contacts = {
    Name = "app.contacts",
    Order = 2,
    Sel = 1,
    List = {},
}

local function refreshList()
    Contacts.List = {}

    for _, ply in ipairs(player.GetAll()) do
        if ply ~= LocalPlayer() then
            Contacts.List[#Contacts.List + 1] = ply
        end
    end

    table.sort(Contacts.List, function(a, b) return a:Nick() < b:Nick() end)

    Contacts.Sel = math.Clamp(Contacts.Sel, 1, math.max(1, #Contacts.List))
end

function Contacts.Open()
    refreshList()
end

local function drawRow(ply, y, w, selected)
    if selected then
        D.Round(8, y, w - 16, ROW_HEIGHT - 6, 14, T.selected)
    end

    Phone.Avatars.Draw(Phone.PlayerKey(ply), 46, y + ROW_HEIGHT / 2 - 3, 22, ply:Nick(), selected and T.selected or T.bg)
    D.Text(ply:Nick(), "IFruit_15B", 86, y + 14, T.text)
    local info, color = hook.Run("DuckIFruitContactInfo", ply)

    D.Text(info or Phone.L("common.online"), "IFruit_13", 86, y + 40, color or T.accent)
end

function Contacts.Draw(w, h)
    D.Rect(0, 0, w, h, T.bg)
    refreshList()

    if #Contacts.List == 0 then
        D.Text(Phone.L("contacts.nobody"), "IFruit_18B", w / 2, 340, T.text, TEXT_ALIGN_CENTER)
    end

    for i, ply in ipairs(Contacts.List) do
        local y = HEADER_HEIGHT + 6 + (i - 1) * ROW_HEIGHT

        if y > h - ROW_HEIGHT then break end

        drawRow(ply, y, w, i == Contacts.Sel)
    end

    D.Rect(0, 0, w, HEADER_HEIGHT, T.header)
    D.Text(Phone.L("app.contacts"), "IFruit_30B", 24, 52, T.text)
end

Contacts.Hints = {
    { "hint.sendMessage", "ENTER" },
    { "hint.callVoice", "C" },
    { "hint.callVideo", "V" },
    { "hint.move", "key.upDown" },
    { "hint.exit", "BACKSPACE" },
}

local function openChatWithSelected()
    local ply = Contacts.List[Contacts.Sel]

    if not IsValid(ply) then return end

    Phone.GoHome()
    Phone.OpenApp("whatup")
    Phone.OpenChat(Phone.PlayerKey(ply), ply:Nick())
end

local function callSelected(video)
    local ply = Contacts.List[Contacts.Sel]

    if IsValid(ply) and Phone.Calls then Phone.Calls.Dial(ply, video) end
end

function Contacts.Key(name, key)
    if name == "up" then Contacts.Sel = math.max(1, Contacts.Sel - 1) end
    if name == "down" then Contacts.Sel = math.min(math.max(1, #Contacts.List), Contacts.Sel + 1) end
    if name == "enter" then openChatWithSelected() end
    if key == KEY_C then callSelected(false) end
    if key == KEY_V then callSelected(true) end
end

Phone.RegisterApp("contacts", Contacts)
