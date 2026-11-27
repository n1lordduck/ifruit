local Phone = DuckIFruit
local D = Phone.Draw

Phone.Apps = Phone.Apps or {}
Phone.AppList = Phone.AppList or {}

local FALLBACK_ICON_COLOR = Color(90, 90, 100)

local function rebuildAppList()
    Phone.AppList = {}

    for _, app in pairs(Phone.Apps) do
        if app.Order then
            Phone.AppList[#Phone.AppList + 1] = app
        end
    end

    table.sort(Phone.AppList, function(a, b)
        if a.Order == b.Order then return a.Id < b.Id end

        return a.Order < b.Order
    end)
end

---@param app table
---@return string translated display name
function Phone.AppName(app)
    return Phone.Tr(app.Name or app.Id)
end

---@param id string
---@param def table
---@return boolean
function Phone.RegisterApp(id, def)
    if not isstring(id) or id == "" or not istable(def) then
        Phone:Error("RegisterApp needs (id string, def table)")

        return false
    end

    def.Id = id
    def.Name = def.Name or id

    Phone.Apps[id] = def
    rebuildAppList()
    if Phone.DropVisibleAppsCache then Phone.DropVisibleAppsCache() end

    return true
end

---@param id string
function Phone.UnregisterApp(id)
    if Phone.Current and Phone.Current.Id == id then
        Phone.GoHome()
    end

    Phone.Apps[id] = nil
    rebuildAppList()
    if Phone.DropVisibleAppsCache then Phone.DropVisibleAppsCache() end
end

local VISIBLE_CACHE_SECONDS = 0.2

local visibleCache = { at = -math.huge }

local function dropVisibleCache()
    visibleCache.at = -math.huge
end

Phone.DropVisibleAppsCache = dropVisibleCache

---@return table[]
function Phone.GetVisibleApps()
    local now = RealTime()

    if visibleCache.list and visibleCache.editing == (Phone.HomeEditing == true) and now - visibleCache.at < VISIBLE_CACHE_SECONDS then
        return visibleCache.list
    end

    local list = Phone.ComputeVisibleApps()

    visibleCache.at, visibleCache.list, visibleCache.editing = now, list, Phone.HomeEditing == true

    return list
end

---@return table[]
function Phone.ComputeVisibleApps()
    local visible = {}

    for _, app in ipairs(Phone.AppList) do
        local hidden = app.Hidden and Phone.CallApp(app, "Hidden")

        if not hidden then
            visible[#visible + 1] = app
        end
    end

    if Phone.Layout then return Phone.Layout.Arrange(visible, Phone.HomeEditing == true) end

    return visible
end

---@param app table
---@return number
function Phone.AppBadge(app)
    if not app.Badge then return 0 end

    return tonumber(Phone.CallApp(app, "Badge")) or 0
end

local function drawMaterialIcon(app, x, y, r)
    D.Circle(x, y, r, color_white)

    surface.SetMaterial(Material(app.IconMaterial, "smooth"))
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawTexturedRect(x - r * 0.7, y - r * 0.7, r * 1.4, r * 1.4)

    draw.NoTexture()
end

local function drawLetterIcon(app, x, y, r)
    D.Circle(x, y, r, app.Color or FALLBACK_ICON_COLOR)

    local name = Phone.AppName(app)
    local letter = string.upper(string.sub(name, 1, (utf8.offset(name, 2) or 2) - 1))

    D.Text(letter, "IFruit_30B", x, y, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

---@param app table
---@param x number
---@param y number
---@param r number
function Phone.DrawAppIcon(app, x, y, r)
    if app.Icon then
        local ok = pcall(app.Icon, x, y, r)

        if not ok then
            D.Circle(x, y, r, FALLBACK_ICON_COLOR)
        end

        return
    end

    if app.IconMaterial then
        drawMaterialIcon(app, x, y, r)
        return
    end

    if D.Glyphs[app.Id] then
        D.Glyph(app.Id, x, y, r)
        return
    end

    drawLetterIcon(app, x, y, r)
end

local function markReady()
    Phone.IsReady = true

    hook.Run("DuckIFruitReady", Phone)
end

---@param callback function
function Phone.OnReady(callback)
    if Phone.IsReady then
        callback(Phone)

        return
    end

    hook.Add("DuckIFruitReady", "DuckIFruit.OnReady." .. tostring(callback), callback)
end

hook.Add("InitPostEntity", "DuckIFruit.Ready", markReady)

if IsValid(LocalPlayer()) then
    timer.Simple(0, markReady)
end
