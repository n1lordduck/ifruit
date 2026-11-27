local Phone = DuckIFruit
local D = Phone.Draw
local T = Phone.Colors.dark

local TAB_HEIGHT = 74

local ACCENT = Color(52, 190, 90)
local BADGE = Color(255, 70, 60)

local PhoneApp = {
    Name = "app.phone",
    Order = 2,
    Tab = 1,
}

local TABS = {
    { id = "recents", label = "phone.tabRecents" },
    { id = "favorites", label = "phone.tabFavorites" },
    { id = "contacts", label = "phone.tabContacts" },
}

local function recents()
    return Phone.Apps.recents
end

local function contacts()
    return Phone.Apps.contacts
end

local function tabApp()
    local id = TABS[PhoneApp.Tab].id

    if id == "recents" then return recents() end

    contacts().Mode = id

    return contacts()
end

local function enterTab()
    local app = tabApp()

    Phone.CallApp(app, "Open")
end

function PhoneApp.Badge()
    return Phone.CallLog.Unseen()
end

function PhoneApp.Open()
    if Phone.CallLog.Unseen() > 0 then PhoneApp.Tab = 1 end

    contacts().Search = ""

    enterTab()
end

local function drawTabBar(w, h)
    local top = h - TAB_HEIGHT
    local width = w / #TABS

    D.Rect(0, top, w, TAB_HEIGHT, T.header)
    D.Rect(0, top, w, 1, T.selected)

    for index, tab in ipairs(TABS) do
        local active = index == PhoneApp.Tab
        local x = (index - 0.5) * width

        D.Text(Phone.L(tab.label), active and "IFruit_15B" or "IFruit_15", x, top + 26, active and ACCENT or T.muted, TEXT_ALIGN_CENTER)

        if active then D.Round(x - 24, top + 54, 48, 4, 2, ACCENT) end

        if tab.id == "recents" and Phone.CallLog.Unseen() > 0 then
            D.Circle(x + 44, top + 20, 9, BADGE, 14)
            D.Text(tostring(math.min(Phone.CallLog.Unseen(), 9)), "IFruit_11", x + 44, top + 20, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
end

function PhoneApp.Draw(w, h)
    Phone.CallApp(tabApp(), "Draw", w, h - TAB_HEIGHT)
    drawTabBar(w, h)
end

function PhoneApp.Hints()
    local app = tabApp()
    local hints = app.Hints

    if isfunction(hints) then hints = hints() end

    local out = { { "hint.phoneTabs", "key.leftRight" } }

    for _, hint in ipairs(hints or {}) do
        if hint[1] ~= "hint.exit" and hint[1] ~= "hint.move" then out[#out + 1] = hint end
    end

    out[#out + 1] = { "hint.move", "key.upDown" }
    out[#out + 1] = { "hint.exit", "BACKSPACE" }

    return out
end

local function switchTab(step)
    PhoneApp.Tab = math.Clamp(PhoneApp.Tab + step, 1, #TABS)

    contacts().Sel = 1

    enterTab()
end

function PhoneApp.Key(name, key)
    if name == "left" then switchTab(-1) return end
    if name == "right" then switchTab(1) return end

    Phone.CallApp(tabApp(), "Key", name, key)
end

function PhoneApp.Back()
    if TABS[PhoneApp.Tab].id ~= "recents" and contacts().ClearSearch() then return true end

    return false
end

Phone.RegisterApp("phone", PhoneApp)
