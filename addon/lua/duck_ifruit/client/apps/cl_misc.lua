local Phone = DuckIFruit
local D = Phone.Draw
local C = Phone.Colors

local NOTES_FILE = "duck_ifruit/notes.json"

local function loadNotes()
    local raw = file.Read(NOTES_FILE, "DATA")

    return raw and util.JSONToTable(raw) or {}
end

local function saveNotes(notes)
    file.Write(NOTES_FILE, util.TableToJSON(notes))
end

local Notes = {
    Name = "app.reminders",
    Order = 10,
    StatusDark = true,
    Sel = 1,
    List = loadNotes(),
}

function Phone.PendingNotes()
    local count = 0

    for _, note in ipairs(Notes.List) do
        if not note.done then count = count + 1 end
    end

    return count
end

function Notes.Draw(w, h)
    D.Rect(0, 0, w, h, C.card)
    D.Text(Phone.L("app.reminders"), "IFruit_30B", 28, 56, C.text)

    if #Notes.List == 0 then
        D.Text(Phone.L("notes.empty"), "IFruit_18B", w / 2, 360, C.muted, TEXT_ALIGN_CENTER)
        return
    end

    for i, note in ipairs(Notes.List) do
        local y = 104 + (i - 1) * 56
        if y > h - 70 then break end

        if i == Notes.Sel then D.Round(10, y, w - 20, 50, 12, Color(232, 226, 255)) end
        D.Circle(38, y + 25, 11, note.done and Color(120, 90, 240) or Color(200, 200, 210), 16)

        local col = note.done and C.muted or C.text
        D.Text(string.sub(note.text, 1, 30), "IFruit_15", 64, y + 15, col)
    end
end

Notes.Hints = {
    { "hint.newReminder", "ENTER" },
    { "hint.complete", "key.right" },
    { "hint.delete", "key.left" },
    { "hint.exit", "BACKSPACE" },
}

local function addNote()
    Phone.AskText(Phone.L("notes.new"), "", 60, function(text)
        if text == "" then return end
        Notes.List[#Notes.List + 1] = { text = string.sub(text, 1, 60), done = false }
        saveNotes(Notes.List)
    end)
end

function Notes.Key(name)
    if name == "enter" then addNote() end
    if name == "up" then Notes.Sel = math.max(1, Notes.Sel - 1) end
    if name == "down" then Notes.Sel = math.min(math.max(1, #Notes.List), Notes.Sel + 1) end

    local note = Notes.List[Notes.Sel]
    if not note then return end

    if name == "right" then
        note.done = not note.done
        saveNotes(Notes.List)
    end

    if name == "left" then
        table.remove(Notes.List, Notes.Sel)
        Notes.Sel = math.Clamp(Notes.Sel, 1, math.max(1, #Notes.List))
        saveNotes(Notes.List)
    end
end

Phone.RegisterApp("reminders", Notes)

local Weather = {
    Name = "app.weather",
    Order = 7,
}

local providers = {}

function Phone.RegisterWeatherProvider(id, def)
    if type(id) ~= "string" or type(def) ~= "table" or type(def.Get) ~= "function" then return false end
    def.Id = id
    def.Priority = def.Priority or 50
    providers[id] = def

    return true
end

function Phone.UnregisterWeatherProvider(id)
    providers[id] = nil
end

local function sortedProviders()
    local list = {}

    for _, def in pairs(providers) do list[#list + 1] = def end
    table.sort(list, function(a, b) return a.Priority > b.Priority end)
    return list
end

local function providerInfo(def)
    if def.IsAvailable and not def.IsAvailable() then return nil end
    local ok, info = pcall(def.Get)
    if ok and type(info) == "table" and info.label then return info end
end

function Phone.WeatherInfo()
    for _, def in ipairs(sortedProviders()) do
        local info = providerInfo(def)
        if info then return info end
    end
end

function Phone.HasWeatherProvider()
    return Phone.WeatherInfo() ~= nil
end

function Phone.IsWeatherProviderReady(id)
    local def = providers[id]
    if not def then return false end

    return not def.IsAvailable or def.IsAvailable() == true
end

local function drawWeatherInfo(info, w, h)
    D.VGradient(0, 0, w, h, info.top or Color(60, 150, 255), info.bottom or Color(160, 215, 255), 50)
    D.Text(info.place or "", "IFruit_22B", w / 2, 130, color_white, TEXT_ALIGN_CENTER)
    D.Text(info.temp or "--", "IFruit_44B", w / 2, 190, color_white, TEXT_ALIGN_CENTER)
    D.Text(info.label, "IFruit_18B", w / 2, 260, color_white, TEXT_ALIGN_CENTER)
    D.Text(info.detail or "", "IFruit_13", w / 2, 300, Color(255, 255, 255, 180), TEXT_ALIGN_CENTER)
end

local function drawWeatherEmpty(w, h)
    D.VGradient(0, 0, w, h, Color(60, 150, 255), Color(160, 215, 255), 50)
    D.Text(Phone.L("weather.none"), "IFruit_18B", w / 2, 220, color_white, TEXT_ALIGN_CENTER)
end

local function drawGWeatherPromo(w, h)
    local boxH = 112
    local y = h - boxH - 70

    D.Round(24, y, w - 48, boxH, 22, Color(255, 255, 255, 235))
    D.Text(Phone.L("weather.promoTitle"), "IFruit_18B", w / 2, y + 22, Color(32, 33, 36), TEXT_ALIGN_CENTER)
    D.Text(Phone.L("weather.promoLine1"), "IFruit_13", w / 2, y + 56, Color(95, 99, 104), TEXT_ALIGN_CENTER)
    D.Text(Phone.L("weather.promoLine2"), "IFruit_13", w / 2, y + 76, Color(95, 99, 104), TEXT_ALIGN_CENTER)
end

function Weather.Draw(w, h)
    local info = Phone.WeatherInfo()

    if info then drawWeatherInfo(info, w, h) else drawWeatherEmpty(w, h) end

    if not Phone.IsWeatherProviderReady("gweather") then drawGWeatherPromo(w, h) end
end

Weather.Hints = { { "hint.exit", "BACKSPACE" } }

Phone.RegisterApp("weather", Weather)

local Waink = {
    Name = "WAiNK",
    Order = 8,
    ScanEnt = nil,
    ScanStart = 0,
}

local function aimedEntity()
    local ply = LocalPlayer()
    local tr = util.TraceLine({
        start = ply:EyePos(),
        endpos = ply:EyePos() + ply:EyeAngles():Forward() * 600,
        filter = ply,
    })
    local ent = tr.Entity
    if IsValid(ent) and not ent:IsWorld() then return ent end
end

local function entityOwner(ent)
    if ent.CPPIGetOwner then
        local owner = ent:CPPIGetOwner()
        if IsValid(owner) then return owner:Nick() end
    end

    return Phone.L("waink.unknown")
end

local function estimatedValue(ent)
    local phys = ent:GetPhysicsObject()
    local mass = IsValid(phys) and phys:GetMass() or 50

    return math.floor(mass * 3 + 40)
end

local function drawScanInfo(ent, w)
    local model = string.GetFileFromFilename(ent:GetModel() or "?")
    local rows = {
        { Phone.L("waink.class"), ent:GetClass() },
        { Phone.L("waink.model"), string.sub(model, 1, 24) },
        { Phone.L("waink.health"), ent:Health() .. "" },
        { Phone.L("waink.owner"), entityOwner(ent) },
        { Phone.L("waink.value"), "$" .. estimatedValue(ent) },
    }

    for i, row in ipairs(rows) do
        local y = 330 + (i - 1) * 52
        D.Text(row[1], "IFruit_13", 40, y, Color(255, 255, 255, 150))
        D.Text(row[2], "IFruit_18B", 40, y + 16, color_white)
    end
end

function Waink.Draw(w, h)
    D.VGradient(0, 0, w, h, Color(40, 10, 30), Color(10, 8, 20), 40)
    D.Text("WAiNK", "IFruit_30B", w / 2, 110, Color(255, 70, 120), TEXT_ALIGN_CENTER)
    local ent = aimedEntity()

    if ent ~= Waink.ScanEnt then
        Waink.ScanEnt = ent
        Waink.ScanStart = CurTime()
    end

    if not ent then
        D.Text(Phone.L("waink.aim"), "IFruit_15", w / 2, 360, Color(255, 255, 255, 170), TEXT_ALIGN_CENTER)
        return
    end

    local progress = math.Clamp((CurTime() - Waink.ScanStart) / 1.2, 0, 1)
    D.Rect(40, 170, w - 80, 8, Color(255, 255, 255, 40))
    D.Rect(40, 170, (w - 80) * progress, 8, Color(255, 70, 120))

    if progress < 1 then
        D.Text(Phone.L("waink.scanning"), "IFruit_15B", w / 2, 200, color_white, TEXT_ALIGN_CENTER)
        return
    end

    drawScanInfo(ent, w)
end

Waink.Hints = { { "hint.exit", "BACKSPACE" } }

Phone.RegisterApp("waink", Waink)

local Buck = {
    Name = "BuckMe",
    Order = 9,
}

local function balance()
    local value, formatted = hook.Run("DuckIFruitBalance", LocalPlayer())
    if formatted then return formatted end
    if value then return "$" .. string.Comma(value) end
end

function Buck.Draw(w, h)
    D.VGradient(0, 0, w, h, Color(20, 80, 50), Color(8, 20, 16), 40)
    D.Text("BuckMe", "IFruit_30B", w / 2, 110, color_white, TEXT_ALIGN_CENTER)
    local value = balance()

    if value then
        D.Text(Phone.L("buck.balance"), "IFruit_15", w / 2, 250, Color(255, 255, 255, 170), TEXT_ALIGN_CENTER)
        D.Text(value, "IFruit_44B", w / 2, 280, color_white, TEXT_ALIGN_CENTER)
    else
        D.Text(Phone.L("buck.noAccount"), "IFruit_18B", w / 2, 300, color_white, TEXT_ALIGN_CENTER)
        D.Text(Phone.L("buck.noEconomy"), "IFruit_13", w / 2, 336, Color(255, 255, 255, 150), TEXT_ALIGN_CENTER)
    end
end

Buck.Hints = { { "hint.exit", "BACKSPACE" } }

Phone.RegisterApp("buckme", Buck)

local Settings = {
    Name = "app.settings",
    Order = 11,
    StatusDark = true,
    Sel = 1,
}

local rows = {
    { "settings.wallpaper", "ifruit_wallpaper", 1, 4, 1, wallpaper = true },
    { "settings.brightness", "ifruit_brightness", 0.3, 1, 0.1 },
    { "settings.language", language = true },
}

local function languageChoices()
    local list = { Phone.Lang.AUTO }

    for _, code in ipairs(Phone.Lang.Codes) do
        list[#list + 1] = code
    end

    return list
end

local function languageLabel()
    local choice = Phone.LanguageChoice()

    if choice == Phone.Lang.AUTO then
        return Phone.L("settings.auto") .. " (" .. Phone.Lang.Names[Phone.Language()] .. ")"
    end

    return Phone.Lang.Names[Phone.Lang.Normalize(choice)] or choice
end

local function cycleLanguage(direction)
    local choices = languageChoices()
    local index = table.KeyFromValue(choices, Phone.LanguageChoice()) or 1

    index = (index - 1 + direction) % #choices + 1

    Phone.SetLanguage(choices[index])
end

local function wallpaperLabel()
    local value = GetConVar("ifruit_wallpaper"):GetInt()

    if value == 4 then return Phone.L("settings.wallpaperGallery") end

    return tostring(value)
end

local function rowValue(row)
    if row.language then return languageLabel() end
    if row.wallpaper then return wallpaperLabel() end

    return string.format("%.1f", GetConVar(row[2]):GetFloat())
end

function Settings.Draw(w, h)
    D.Rect(0, 0, w, h, Color(242, 243, 248))
    D.Text(Phone.L("app.settings"), "IFruit_30B", 28, 56, C.text)

    for i, row in ipairs(rows) do
        local y = 110 + (i - 1) * 70
        if i == Settings.Sel then D.Round(10, y, w - 20, 62, 14, Color(220, 232, 255)) else D.Round(10, y, w - 20, 62, 14, C.card) end
        D.Text(Phone.L(row[1]), "IFruit_15B", 28, y + 20, C.text)
        D.Text(rowValue(row), "IFruit_15B", w - 28, y + 20, C.blue, TEXT_ALIGN_RIGHT)
    end

    local key = input.GetKeyName(GetConVar("ifruit_key"):GetInt()) or "?"
    D.Text(Phone.L("settings.phoneKey", string.upper(key)), "IFruit_13", 28, 330, C.muted)
    D.Text(Phone.L("settings.changeKey"), "IFruit_11", 28, 352, C.muted)
end

Settings.Hints = {
    { "hint.decreaseIncrease", "key.leftRight" },
    { "hint.move", "key.upDown" },
    { "hint.exit", "BACKSPACE" },
}

local function adjust(direction)
    local row = rows[Settings.Sel]

    if row.language then
        cycleLanguage(direction)
        return
    end

    local cvar = GetConVar(row[2])
    local value = math.Clamp(cvar:GetFloat() + direction * row[5], row[3], row[4])

    RunConsoleCommand(row[2], tostring(math.Round(value, 2)))
end

function Settings.Key(name)
    if name == "up" then Settings.Sel = math.max(1, Settings.Sel - 1) end
    if name == "down" then Settings.Sel = math.min(#rows, Settings.Sel + 1) end
    if name == "left" then adjust(-1) end
    if name == "right" then adjust(1) end
end

Phone.RegisterApp("settings", Settings)
