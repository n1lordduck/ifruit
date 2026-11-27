local Phone = DuckIFruit

local LAYOUT_FILE = "duck_ifruit/layout.json"

local Layout = { Order = {}, Hidden = {} }

Phone.Layout = Layout

local function load()
    local raw = file.Read(LAYOUT_FILE, "DATA")
    local data = raw and util.JSONToTable(raw)

    if not istable(data) then return end

    Layout.Order = istable(data.order) and data.order or {}
    Layout.Hidden = istable(data.hidden) and data.hidden or {}
end

local function save()
    file.Write(LAYOUT_FILE, util.TableToJSON({ order = Layout.Order, hidden = Layout.Hidden }))
end

load()

---@param id string
---@return boolean
function Layout.IsHidden(id)
    return Layout.Hidden[id] == true
end

---@param id string
function Layout.ToggleHidden(id)
    Layout.Hidden[id] = not Layout.Hidden[id] or nil
    save()
    if Phone.DropVisibleAppsCache then Phone.DropVisibleAppsCache() end
end

---@param apps table[] apps in their default order
---@param showHidden boolean keep the apps the user hid
---@return table[]
function Layout.Arrange(apps, showHidden)
    local rank = {}

    for index, id in ipairs(Layout.Order) do rank[id] = index end

    local arranged = {}

    for position, app in ipairs(apps) do
        if showHidden or not Layout.Hidden[app.Id] then
            arranged[#arranged + 1] = { app = app, key = rank[app.Id] or (#Layout.Order + position) }
        end
    end

    table.sort(arranged, function(a, b) return a.key < b.key end)

    local out = {}

    for index, entry in ipairs(arranged) do out[index] = entry.app end

    return out
end

---@param list table[] the arranged list that is on screen, changed in place
---@param from number
---@param to number
function Layout.Move(list, from, to)
    if from == to or not list[from] or to < 1 or to > #list then return end

    table.insert(list, to, table.remove(list, from))

    Layout.Order = {}

    for index, app in ipairs(list) do Layout.Order[index] = app.Id end

    save()
    if Phone.DropVisibleAppsCache then Phone.DropVisibleAppsCache() end
end

function Layout.Reset()
    Layout.Order = {}
    Layout.Hidden = {}
    save()
    if Phone.DropVisibleAppsCache then Phone.DropVisibleAppsCache() end
end
