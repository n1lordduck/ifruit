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

local ROW_H = 56
local LIST_TOP = 130
local LIST_BOTTOM_MARGIN = 80
local NOTE_MAX = 60

local removed

local function openCount()
    local open = 0

    for _, note in ipairs(Notes.List) do
        if not note.done then open = open + 1 end
    end

    return open
end

local function visibleRows(h)
    return math.max(1, math.floor((h - LIST_TOP - LIST_BOTTOM_MARGIN) / ROW_H))
end

local function firstRow(h)
    return Phone.WindowStart(Notes.Sel, #Notes.List, visibleRows(h))
end

local function drawNote(note, y, w, selected)
    if selected then D.Round(10, y, w - 20, 50, 12, Color(232, 226, 255)) end

    D.Circle(38, y + 25, 11, note.done and Color(120, 90, 240) or Color(200, 200, 210), 16)

    local text = Phone.Text.Truncate(note.text, 30)

    D.Text(text, "IFruit_15", 64, y + 15, note.done and C.muted or C.text)

    if note.done then
        surface.SetFont("IFruit_15")

        local width = surface.GetTextSize(text)

        D.Rect(64, y + 25, width, 2, C.muted)
    end
end

function Notes.Draw(w, h)
    D.Rect(0, 0, w, h, C.card)
    D.Text(Phone.L("app.reminders"), "IFruit_30B", 28, 56, C.text)

    if #Notes.List == 0 then
        D.Text(Phone.L("notes.empty"), "IFruit_18B", w / 2, 360, C.muted, TEXT_ALIGN_CENTER)
        return
    end

    D.Text(Phone.L("notes.counts", openCount(), #Notes.List - openCount()), "IFruit_13", 28, 96, C.muted)

    local first = firstRow(h)

    for row = 0, visibleRows(h) - 1 do
        local note = Notes.List[first + row]

        if not note then break end

        drawNote(note, LIST_TOP + row * ROW_H, w, first + row == Notes.Sel)
    end
end

function Notes.Hints()
    local hints = {
        { "hint.newReminder", "ENTER" },
        { "hint.complete", "key.right" },
        { "hint.delete", "key.left" },
        { "hint.edit", "E" },
        { "hint.clearDone", "C" },
    }

    if removed then table.insert(hints, { "hint.undo", "U" }) end

    hints[#hints + 1] = { "hint.exit", "BACKSPACE" }

    return hints
end

local function addNote()
    Phone.AskText(Phone.L("notes.new"), "", NOTE_MAX, function(text)
        if text == "" then return end

        Notes.List[#Notes.List + 1] = { text = Phone.Text.Truncate(text, NOTE_MAX), done = false }
        Notes.Sel = #Notes.List
        saveNotes(Notes.List)
    end)
end

local function editNote(note)
    Phone.AskText(Phone.L("notes.edit"), note.text, NOTE_MAX, function(text)
        if text == "" then return end

        note.text = Phone.Text.Truncate(text, NOTE_MAX)
        saveNotes(Notes.List)
    end)
end

local function deleteSelected()
    removed = { note = table.remove(Notes.List, Notes.Sel), index = Notes.Sel }

    Notes.Sel = math.Clamp(Notes.Sel, 1, math.max(1, #Notes.List))
    saveNotes(Notes.List)
end

local function undoDelete()
    if not removed then return end

    table.insert(Notes.List, math.min(removed.index, #Notes.List + 1), removed.note)

    Notes.Sel = math.min(removed.index, #Notes.List)
    removed = nil
    saveNotes(Notes.List)
end

local function clearDone()
    local kept, cleared = {}, 0

    for _, note in ipairs(Notes.List) do
        if note.done then cleared = cleared + 1 else kept[#kept + 1] = note end
    end

    if cleared == 0 then return end

    Notes.List = kept
    Notes.Sel = math.Clamp(Notes.Sel, 1, math.max(1, #kept))
    removed = nil
    saveNotes(kept)
    Phone.Toast(Phone.L("app.reminders"), Phone.L("notes.cleared", cleared))
end

function Notes.Key(name, key)
    if name == "enter" then addNote() end
    if name == "up" then Notes.Sel = math.max(1, Notes.Sel - 1) end
    if name == "down" then Notes.Sel = math.min(math.max(1, #Notes.List), Notes.Sel + 1) end
    if key == KEY_U then undoDelete() end
    if key == KEY_C then clearDone() end

    local note = Notes.List[Notes.Sel]
    if not note then return end

    if key == KEY_E then editNote(note) end

    if name == "right" then
        note.done = not note.done
        saveNotes(Notes.List)
    end

    if name == "left" then deleteSelected() end
end

Phone.RegisterApp("reminders", Notes)

local Weather = {
    Name = "app.weather",
    Order = 7,
}

local providers = {}
local sortedCache
local weatherCache = { at = -math.huge }

function Phone.RegisterWeatherProvider(id, def)
    if type(id) ~= "string" or type(def) ~= "table" or type(def.Get) ~= "function" then return false end
    def.Id = id
    def.Priority = def.Priority or 50
    providers[id] = def
    sortedCache = nil
    weatherCache.at = -math.huge

    return true
end

function Phone.UnregisterWeatherProvider(id)
    providers[id] = nil
    sortedCache = nil
    weatherCache.at = -math.huge
end

local function sortedProviders()
    if sortedCache then return sortedCache end

    local list = {}

    for _, def in pairs(providers) do list[#list + 1] = def end
    table.sort(list, function(a, b) return a.Priority > b.Priority end)

    sortedCache = list

    return list
end

local function providerInfo(def)
    if def.IsAvailable and not def.IsAvailable() then return nil end
    local ok, info = pcall(def.Get)
    if ok and type(info) == "table" and info.label then return info end
end

local WEATHER_CACHE_SECONDS = 1

function Phone.WeatherInfo()
    local now = RealTime()

    if now - weatherCache.at < WEATHER_CACHE_SECONDS then return weatherCache.info end

    weatherCache.at = now
    weatherCache.info = nil

    for _, def in ipairs(sortedProviders()) do
        local info = providerInfo(def)

        if info then
            weatherCache.info = info
            break
        end
    end

    return weatherCache.info
end

function Phone.HasWeatherProvider()
    return Phone.WeatherInfo() ~= nil
end

function Phone.IsWeatherProviderReady(id)
    local def = providers[id]
    if not def then return false end

    return not def.IsAvailable or def.IsAvailable() == true
end

local WEATHER_FADE_SECONDS = 0.6

local function weatherFade()
    return math.Clamp((RealTime() - (Weather.OpenedAt or 0)) / WEATHER_FADE_SECONDS, 0, 1)
end

function Weather.Open()
    Weather.OpenedAt = RealTime()
    Weather.PromoShown = false
end

function Weather.Close()
    if Weather.PromoShown then RunConsoleCommand("ifruit_gweatherpromo", "1") end
end

local function promoWanted()
    return not Phone.IsWeatherProviderReady("gweather") and not GetConVar("ifruit_gweatherpromo"):GetBool()
end

local function drawWeatherInfo(info, w, h)
    local fade = weatherFade()
    local white = Color(255, 255, 255, 255 * fade)
    local soft = Color(255, 255, 255, 180 * fade)
    local lift = (1 - fade) * 14

    D.VGradient(0, 0, w, h, info.top or Color(60, 150, 255), info.bottom or Color(160, 215, 255), 50)
    D.Text(os.date("%A, %d/%m  %H:%M"), "IFruit_13", w / 2, 96 + lift, soft, TEXT_ALIGN_CENTER)
    D.Text(info.place or "", "IFruit_22B", w / 2, 130 + lift, white, TEXT_ALIGN_CENTER)
    D.Text(info.temp or "--", "IFruit_44B", w / 2, 190 + lift, white, TEXT_ALIGN_CENTER)
    D.Text(info.label, "IFruit_18B", w / 2, 260 + lift, white, TEXT_ALIGN_CENTER)
    D.Text(info.detail or "", "IFruit_13", w / 2, 300 + lift, soft, TEXT_ALIGN_CENTER)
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

    if promoWanted() then
        Weather.PromoShown = true
        drawGWeatherPromo(w, h)
    end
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
        if IsValid(owner) then return Phone.Nick(owner) end
    end

    return Phone.L("waink.unknown")
end

local function estimatedValue(ent)
    local phys = ent:GetPhysicsObject()
    local mass = IsValid(phys) and phys:GetMass() or 50

    return math.floor(mass * 3 + 40)
end

local HISTORY_LIMIT = 8
local SCAN_SECONDS = 1.2

local scans = {}

local function describeEntity(ent)
    return ent:IsPlayer() and Phone.Nick(ent) or ent:GetClass()
end

local function saveScan(ent)
    local entry = { name = describeEntity(ent), value = estimatedValue(ent), at = os.time() }

    table.insert(scans, 1, entry)

    if #scans > HISTORY_LIMIT then scans[#scans] = nil end

    Phone.Toast("WAiNK", Phone.L("waink.saved", entry.name))
end

local function distanceMeters(ent)
    return math.Round(LocalPlayer():GetPos():Distance(ent:GetPos()) * 0.0254, 1)
end

local function drawScanHistory(w)
    D.Text(Phone.L("waink.history"), "IFruit_22B", 40, 170, color_white)

    if #scans == 0 then
        D.Text(Phone.L("waink.noHistory"), "IFruit_15", 40, 214, Color(255, 255, 255, 150))
        return
    end

    for index, entry in ipairs(scans) do
        local y = 214 + (index - 1) * 48

        D.Text(Phone.Text.Truncate(entry.name, 20), "IFruit_15B", 40, y, color_white)
        D.Text(os.date("%H:%M", entry.at) .. "  $" .. entry.value, "IFruit_13", 40, y + 20, Color(255, 255, 255, 150))
    end
end

local function drawScanInfo(ent, w)
    local model = string.GetFileFromFilename(ent:GetModel() or "?")
    local rows = {
        { Phone.L("waink.class"), ent:GetClass() },
        { Phone.L("waink.model"), Phone.Text.Truncate(model, 24) },
        { Phone.L("waink.health"), ent:Health() .. "" },
        { Phone.L("waink.owner"), entityOwner(ent) },
        { Phone.L("waink.value"), "$" .. estimatedValue(ent) },
        { Phone.L("waink.distance"), distanceMeters(ent) .. " m" },
    }

    for i, row in ipairs(rows) do
        local y = 300 + (i - 1) * 52
        D.Text(row[1], "IFruit_13", 40, y, Color(255, 255, 255, 150))
        D.Text(row[2], "IFruit_18B", 40, y + 16, color_white)
    end
end

function Waink.Draw(w, h)
    D.VGradient(0, 0, w, h, Color(40, 10, 30), Color(10, 8, 20), 40)
    D.Text("WAiNK", "IFruit_30B", w / 2, 110, Color(255, 70, 120), TEXT_ALIGN_CENTER)
    if Waink.ShowHistory then
        drawScanHistory(w)
        return
    end

    local ent = aimedEntity()

    if ent ~= Waink.ScanEnt then
        Waink.ScanEnt = ent
        Waink.ScanStart = CurTime()
    end

    if not ent then
        D.Text(Phone.L("waink.aim"), "IFruit_15", w / 2, 360, Color(255, 255, 255, 170), TEXT_ALIGN_CENTER)
        return
    end

    local progress = math.Clamp((CurTime() - Waink.ScanStart) / SCAN_SECONDS, 0, 1)
    D.Rect(40, 170, w - 80, 8, Color(255, 255, 255, 40))
    D.Rect(40, 170, (w - 80) * progress, 8, Color(255, 70, 120))

    if progress < 1 then
        D.Text(Phone.L("waink.scanning"), "IFruit_15B", w / 2, 200, color_white, TEXT_ALIGN_CENTER)
        return
    end

    drawScanInfo(ent, w)
end

function Waink.Hints()
    if Waink.ShowHistory then
        return { { "hint.scanner", "H" }, { "hint.exit", "BACKSPACE" } }
    end

    return { { "hint.saveScan", "ENTER" }, { "hint.history", "H" }, { "hint.exit", "BACKSPACE" } }
end

function Waink.Key(name, key)
    if key == KEY_H then Waink.ShowHistory = not Waink.ShowHistory end

    if name ~= "enter" or Waink.ShowHistory then return end

    local ent = Waink.ScanEnt

    if IsValid(ent) and CurTime() - Waink.ScanStart >= SCAN_SECONDS then saveScan(ent) end
end

function Waink.Back()
    if not Waink.ShowHistory then return false end

    Waink.ShowHistory = false

    return true
end

Phone.RegisterApp("waink", Waink)

local Buck = {
    Name = "BuckMe",
    Order = 9,
}

local HISTORY_MAX = 30
local WATCH_SECONDS = 2
local COUNT_SPEED = 6
local GAIN = Color(110, 230, 150)
local LOSS = Color(255, 110, 110)

local history = {}
local lastValue
local shown

local function balanceInfo()
    local value, formatted = hook.Run("DuckIFruitBalance", LocalPlayer())

    return value, formatted
end

local function signed(delta)
    return (delta > 0 and "+$" or "-$") .. string.Comma(math.abs(delta))
end

local function recordChange(value)
    if lastValue and value ~= lastValue then
        local delta = value - lastValue

        table.insert(history, 1, { delta = delta, at = os.time() })

        if #history > HISTORY_MAX then history[#history] = nil end

        if GetConVar("ifruit_buckalerts"):GetBool() then
            Phone.PushNotification("buckme", "BuckMe", signed(delta), true)
        end
    end

    lastValue = value
end

timer.Create("IFruit.BuckWatch", WATCH_SECONDS, 0, function()
    if not IsValid(LocalPlayer()) then return end

    local value = balanceInfo()

    if isnumber(value) then recordChange(value) end
end)

local function displayValue(value, formatted)
    if not isnumber(value) then return formatted end

    shown = shown or value
    shown = Lerp(math.min(1, FrameTime() * COUNT_SPEED), shown, value)

    if math.abs(shown - value) < 1 then shown = value end

    return "$" .. string.Comma(math.Round(shown))
end

local function drawHistory(w, h)
    D.Text(Phone.L("buck.activity"), "IFruit_15B", 28, 360, Color(255, 255, 255, 200))

    if #history == 0 then
        D.Text(Phone.L("buck.noActivity"), "IFruit_13", 28, 392, Color(255, 255, 255, 120))
        return
    end

    for index, entry in ipairs(history) do
        local y = 392 + (index - 1) * 34

        if y > h - 90 then break end

        D.Text(os.date("%H:%M", entry.at), "IFruit_13", 28, y, Color(255, 255, 255, 140))
        D.Text(signed(entry.delta), "IFruit_15B", w - 28, y - 2, entry.delta > 0 and GAIN or LOSS, TEXT_ALIGN_RIGHT)
    end
end

function Buck.Draw(w, h)
    D.VGradient(0, 0, w, h, Color(20, 80, 50), Color(8, 20, 16), 40)
    D.Text("BuckMe", "IFruit_30B", w / 2, 110, color_white, TEXT_ALIGN_CENTER)

    local value, formatted = balanceInfo()
    local text = displayValue(value, formatted)

    if text then
        D.Text(Phone.L("buck.balance"), "IFruit_15", w / 2, 250, Color(255, 255, 255, 170), TEXT_ALIGN_CENTER)
        D.Text(text, "IFruit_44B", w / 2, 280, color_white, TEXT_ALIGN_CENTER)

        if isnumber(value) then drawHistory(w, h) end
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
    Sel = 2,
    Scroll = 0,
    ScrollTarget = 0,
    Counts = {},
}

local LIST_TOP = 100
local HEADER_HEIGHT = 46
local ROW_HEIGHT = 58
local INFO_HEIGHT = 26
local CONFIRM_SECONDS = 3
local SCROLL_SPEED = 12
local SCROLL_PADDING = 10

local items = {
    { header = "settings.sectionDisplay" },
    { label = "settings.wallpaper", kind = "slider", cvar = "ifruit_wallpaper", min = 1, max = 4, step = 1, digits = 0, wallpaper = true },
    { label = "settings.brightness", kind = "slider", cvar = "ifruit_brightness", min = 0.3, max = 1, step = 0.1, digits = 1 },
    { label = "settings.language", kind = "language" },
    { header = "settings.sectionMaps" },
    { label = "settings.mapPlayers", kind = "toggle", cvar = "ifruit_mapplayers" },
    { header = "settings.sectionCalls" },
    { label = "settings.callMic", kind = "toggle", cvar = "ifruit_callopenmic" },
    { header = "settings.sectionStorage" },
    { label = "settings.keepPhotos", kind = "slider", cvar = "ifruit_keepphotos", min = 0, max = 500, step = 10, digits = 0, zeroText = "settings.keepAll" },
    { label = "settings.keepReels", kind = "slider", cvar = "ifruit_keepreels", min = 0, max = 100, step = 5, digits = 0, zeroText = "settings.keepAll" },
    { label = "settings.deletePhotos", kind = "action", action = "photos" },
    { label = "settings.deleteReels", kind = "action", action = "reels" },
    { label = "settings.clearCache", kind = "action", action = "cache" },
    { header = "settings.sectionSound" },
    { label = "settings.ringtone", kind = "ringtone" },
    { label = "shade.airplane", kind = "toggle", cvar = "ifruit_airplane" },
    { label = "shade.dnd", kind = "toggle", cvar = "ifruit_dnd" },
    { label = "shade.silent", kind = "toggle", cvar = "ifruit_silent" },
    { label = "settings.readReceipts", kind = "toggle", cvar = "ifruit_readreceipts" },
    { label = "settings.buckAlerts", kind = "toggle", cvar = "ifruit_buckalerts" },
    { header = "settings.sectionSecurity" },
    { label = "settings.lockMode", kind = "lockmode" },
    { label = "settings.lockGrace", kind = "slider", cvar = "ifruit_lockgrace", min = 0, max = 120, step = 5, digits = 0, zeroText = "settings.lockAlways" },
    { label = "settings.lockWallpaper", kind = "slider", cvar = "ifruit_lockwallpaper", min = 0, max = 4, step = 1, digits = 0, wallpaper = true, zeroText = "settings.sameAsHome" },
    { header = "settings.sectionHome" },
    { label = "settings.resetLayout", kind = "action", action = "layout" },
    { header = "settings.sectionPhone" },
    { kind = "info", text = "phoneKey" },
    { kind = "info", text = "changeKey" },
}

local actions = {
    photos = {
        count = function() return #Phone.ListPhotos() end,
        run = function() return Phone.Storage.DeletePhotos() end,
        arm = function(count) return Phone.L("settings.armPhotos", count) end,
        done = function(count) return Phone.L("settings.doneDeleted", count) end,
    },
    reels = {
        count = function() return #Phone.Reel.List() end,
        run = function() return Phone.Storage.DeleteReels() end,
        arm = function(count) return Phone.L("settings.armReels", count) end,
        done = function(count) return Phone.L("settings.doneDeleted", count) end,
    },
    layout = {
        count = function() return #Phone.Layout.Order + table.Count(Phone.Layout.Hidden) end,
        run = function() Phone.Layout.Reset() return 0 end,
        arm = function() return Phone.L("settings.armLayout") end,
        done = function() return Phone.L("settings.doneLayout") end,
    },
    cache = {
        count = function() return Phone.Storage.CacheBytes() end,
        run = function() return Phone.Storage.ClearCache() end,
        arm = function(bytes) return Phone.L("settings.armCache", Phone.Storage.FormatBytes(bytes)) end,
        done = function() return Phone.L("settings.doneCache") end,
        format = function(bytes) return Phone.Storage.FormatBytes(bytes) end,
    },
}

local function refreshCounts()
    for id, action in pairs(actions) do Settings.Counts[id] = action.count() end
end

function Settings.Open()
    refreshCounts()
end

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

local function sliderValue(item)
    local value = GetConVar(item.cvar):GetFloat()

    if item.wallpaper and value == 4 then return Phone.L("settings.wallpaperGallery") end
    if value == 0 and item.zeroText then return Phone.L(item.zeroText) end

    return string.format("%." .. item.digits .. "f", value)
end

local LOCK_MODES = { "none", "swipe", "pin", "pattern" }

local function cycleLockMode(direction)
    local index = table.KeyFromValue(LOCK_MODES, Phone.Lock.Mode()) or 1

    index = (index - 1 + direction) % #LOCK_MODES + 1

    Phone.Lock.Choose(LOCK_MODES[index])
end

local function cycleRingtone(direction)
    local count = #Phone.Ringtones()
    local index = (GetConVar("ifruit_ringtone"):GetInt() - 1 + direction) % count + 1

    RunConsoleCommand("ifruit_ringtone", tostring(index))

    if not Phone.Sys.Get("silent") then surface.PlaySound(Phone.Ringtones()[index].path) end
end

local function itemValue(item)
    if item.kind == "ringtone" then
        local index = math.Clamp(GetConVar("ifruit_ringtone"):GetInt(), 1, #Phone.Ringtones())

        return Phone.L("ringtone." .. Phone.Ringtones()[index].id)
    end

    if item.kind == "lockmode" then return Phone.L("lock.mode." .. Phone.Lock.Mode()) end
    if item.kind == "language" then return languageLabel() end
    if item.kind == "slider" then return sliderValue(item) end

    if item.kind == "action" then
        local action = actions[item.action]
        local count = Settings.Counts[item.action] or 0

        return action.format and action.format(count) or tostring(count)
    end

    return ""
end

local function selectable(item)
    return item.kind ~= nil and item.kind ~= "info"
end

local function heightOf(item)
    if item.header then return HEADER_HEIGHT end
    if item.kind == "info" then return INFO_HEIGHT end

    return ROW_HEIGHT
end

local function layout()
    local positions, y = {}, 0

    for index, item in ipairs(items) do
        positions[index] = y
        y = y + heightOf(item)
    end

    return positions, y
end

local function drawToggle(x, y, on)
    D.Round(x, y, 52, 30, 15, on and Color(52, 199, 89) or Color(190, 192, 200))
    D.Circle(on and x + 37 or x + 15, y + 15, 12, color_white, 18)
end

local function drawRow(item, y, w, selected)
    D.Round(10, y, w - 20, ROW_HEIGHT - 8, 14, selected and Color(220, 232, 255) or C.card)
    D.Text(Phone.L(item.label), "IFruit_15B", 28, y + 17, C.text)

    if item.kind == "toggle" then
        drawToggle(w - 28 - 52, y + 9, GetConVar(item.cvar):GetBool())
        return
    end

    local color = item.kind == "action" and Color(235, 64, 52) or C.blue

    D.Text(itemValue(item), "IFruit_15B", w - 28, y + 17, color, TEXT_ALIGN_RIGHT)
end

local function infoLine(item)
    if item.text == "phoneKey" then
        return Phone.L("settings.phoneKey", string.upper(input.GetKeyName(Phone.PhoneKeyCode()) or "?"))
    end

    return Phone.L("settings.changeKey")
end

local function easeScroll(positions, total, viewHeight)
    local item = items[Settings.Sel]
    local top = positions[Settings.Sel]
    local bottom = top + heightOf(item)

    if top - HEADER_HEIGHT < Settings.ScrollTarget then Settings.ScrollTarget = math.max(0, top - HEADER_HEIGHT) end
    if bottom + SCROLL_PADDING > Settings.ScrollTarget + viewHeight then Settings.ScrollTarget = bottom + SCROLL_PADDING - viewHeight end

    Settings.ScrollTarget = math.Clamp(Settings.ScrollTarget, 0, math.max(0, total - viewHeight))

    local blend = 1 - math.exp(-FrameTime() * SCROLL_SPEED)

    Settings.Scroll = Settings.Scroll + (Settings.ScrollTarget - Settings.Scroll) * blend
end

function Settings.Draw(w, h)
    D.Rect(0, 0, w, h, Color(242, 243, 248))

    local positions, total = layout()

    easeScroll(positions, total, h - LIST_TOP)

    for index, item in ipairs(items) do
        local y = LIST_TOP + positions[index] - Settings.Scroll

        if y > LIST_TOP - ROW_HEIGHT and y < h then
            if item.header then
                D.Text(string.upper(Phone.L(item.header)), "IFruit_13", 28, y + 18, C.muted)
            elseif item.kind == "info" then
                D.Text(infoLine(item), item.text == "phoneKey" and "IFruit_13" or "IFruit_11", 28, y + 4, C.muted)
            else
                drawRow(item, y, w, index == Settings.Sel)
            end
        end
    end

    D.Rect(0, 0, w, LIST_TOP - 6, Color(242, 243, 248))
    D.Text(Phone.L("app.settings"), "IFruit_30B", 28, 56, C.text)
end

function Settings.Hints()
    local item = items[Settings.Sel]

    if item.kind == "toggle" then
        return { { "hint.settingsToggle", "ENTER" }, { "hint.move", "key.upDown" }, { "hint.exit", "BACKSPACE" } }
    end

    if item.kind == "action" then
        return { { "hint.settingsRun", "ENTER" }, { "hint.move", "key.upDown" }, { "hint.exit", "BACKSPACE" } }
    end

    return { { "hint.decreaseIncrease", "key.leftRight" }, { "hint.move", "key.upDown" }, { "hint.exit", "BACKSPACE" } }
end

local function move(direction)
    local index = Settings.Sel

    repeat
        index = index + direction
    until index < 1 or index > #items or selectable(items[index])

    if index >= 1 and index <= #items then Settings.Sel = index end
end

local function adjustSlider(item, direction)
    local value = math.Clamp(GetConVar(item.cvar):GetFloat() + direction * item.step, item.min, item.max)

    RunConsoleCommand(item.cvar, tostring(math.Round(value, 2)))
end

local function flipToggle(item)
    RunConsoleCommand(item.cvar, GetConVar(item.cvar):GetBool() and "0" or "1")
end

local function adjust(direction)
    local item = items[Settings.Sel]

    if item.kind == "language" then cycleLanguage(direction) end
    if item.kind == "lockmode" then cycleLockMode(direction) end
    if item.kind == "ringtone" then cycleRingtone(direction) end
    if item.kind == "slider" then adjustSlider(item, direction) end
    if item.kind == "toggle" then flipToggle(item) end
end

local function runAction(item)
    local action = actions[item.action]
    local count = action.count()

    if (Settings.Armed or "") ~= item.action or (Settings.ArmedUntil or 0) < CurTime() then
        Settings.Armed = item.action
        Settings.ArmedUntil = CurTime() + CONFIRM_SECONDS
        Phone.Toast(Phone.L("app.settings"), action.arm(count))

        return
    end

    Settings.Armed = nil

    local result = action.run()

    refreshCounts()
    Phone.Toast(Phone.L("app.settings"), action.done(result))
end

local function activate()
    local item = items[Settings.Sel]

    if item.kind == "toggle" then flipToggle(item) end
    if item.kind == "action" then runAction(item) end

    if item.kind == "lockmode" and (Phone.Lock.Mode() == "pin" or Phone.Lock.Mode() == "pattern") then
        Phone.Lock.Choose(Phone.Lock.Mode())
    end
end

function Settings.Key(name)
    if name == "up" then move(-1) end
    if name == "down" then move(1) end
    if name == "left" then adjust(-1) end
    if name == "right" then adjust(1) end
    if name == "enter" then activate() end
end

Phone.RegisterApp("settings", Settings)
