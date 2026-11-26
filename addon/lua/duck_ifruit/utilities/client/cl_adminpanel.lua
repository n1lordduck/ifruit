local Phone = DuckIFruit
local Shared = Phone.AdminShared
local L = Phone.L
local Text = function(def, field) return Phone.Settings.Text(def, field) end

local FRAME_MARGIN = 80
local MAX_FRAME_WIDTH, MAX_FRAME_HEIGHT = 1100, 700

local frame
local data = {}
local views = {}
local postFilter = ""

local PANEL_COLOR = Color(40, 42, 48)
local CARD_COLOR = Color(30, 32, 37)
local ROW_COLOR = Color(36, 38, 44)
local ROW_ALT_COLOR = Color(32, 34, 39)
local HOVER_COLOR = Color(52, 56, 66)
local SELECTED_COLOR = Color(98, 76, 214)
local LINE_COLOR = Color(58, 61, 70)
local TEXT_COLOR = Color(235, 237, 242)
local MUTED_COLOR = Color(160, 165, 178)
local ROW_HEIGHT = 24

local function fillRect(color, width, height)
    surface.SetDrawColor(color)
    surface.DrawRect(0, 0, width, height)
end

local function paintDark(_, width, height)
    fillRect(PANEL_COLOR, width, height)
end

local function paintCard(_, width, height)
    fillRect(CARD_COLOR, width, height)
end

local function readBlob()
    local length = net.ReadUInt(16)
    local packed = net.ReadData(length)
    local json = util.Decompress(packed or "")

    return json and util.JSONToTable(json)
end

local function request(section, arg)
    net.Start("IFruit_AdminOpen")
    net.WriteString(section)
    net.WriteString(arg or "")
    net.SendToServer()
end

local function sendAction(action, arg, token)
    net.Start("IFruit_AdminAct")
    net.WriteString(action)
    net.WriteString(arg or "")
    net.WriteString(token or "")
    net.SendToServer()
end

local function sendSetting(id, value, reset)
    net.Start("IFruit_AdminSet")
    net.WriteString(id)
    net.WriteString(value or "")
    net.WriteBool(reset == true)
    net.SendToServer()
end

local function formatBytes(bytes)
    bytes = bytes or 0

    if bytes >= 1048576 then return string.format("%.1f MB", bytes / 1048576) end
    if bytes >= 1024 then return string.format("%.1f KB", bytes / 1024) end

    return bytes .. " B"
end

local function formatDate(timestamp)
    return os.date("%Y-%m-%d %H:%M", timestamp or 0)
end

local function yesNo(value)
    return L(value and "admin.yes" or "admin.no")
end

local function styleHeader(column)
    column.Header:SetTextColor(MUTED_COLOR)

    column.Header.Paint = function(_, width, height)
        fillRect(CARD_COLOR, width, height)
        surface.SetDrawColor(LINE_COLOR)
        surface.DrawRect(0, height - 1, width, 1)
    end
end

local function styleScrollBar(bar)
    bar.Paint = paintCard
    bar.btnUp.Paint = paintCard
    bar.btnDown.Paint = paintCard

    bar.btnGrip.Paint = function(_, width, height)
        fillRect(LINE_COLOR, width, height)
    end
end

local function newList(parent, columns)
    local list = vgui.Create("DListView", parent)

    list:Dock(FILL)
    list:SetMultiSelect(false)
    list:SetDataHeight(ROW_HEIGHT)
    list:SetHeaderHeight(26)
    list.Paint = paintCard

    styleScrollBar(list.VBar)

    for _, column in ipairs(columns) do
        local added = list:AddColumn(column[1])

        if column[2] then added:SetFixedWidth(column[2]) end

        styleHeader(added)
    end

    return list
end

local function styleLine(line, index)
    line.Paint = function(self, width, height)
        local color = index % 2 == 0 and ROW_ALT_COLOR or ROW_COLOR

        if self:IsSelected() then
            color = SELECTED_COLOR
        elseif self:IsHovered() then
            color = HOVER_COLOR
        end

        fillRect(color, width, height)
    end

    line.ApplySchemeSettings = function(self)
        for _, label in pairs(self.Columns) do
            label:SetTextColor(TEXT_COLOR)
        end
    end

    line:ApplySchemeSettings()
end

local function addRow(list, ...)
    local line = list:AddLine(...)

    styleLine(line, #list:GetLines())

    return line
end

local function newBar(parent)
    local bar = vgui.Create("DPanel", parent)

    bar:Dock(BOTTOM)
    bar:SetTall(36)
    bar:DockMargin(0, 6, 0, 0)
    bar:SetPaintBackground(false)

    return bar
end

local function addButton(bar, text, width, callback)
    local button = vgui.Create("DButton", bar)

    button:SetText(text)
    button:SetWide(width)
    button:Dock(LEFT)
    button:DockMargin(0, 0, 6, 0)
    button.DoClick = callback

    return button
end

local function newReadOnlyText(parent)
    local entry = vgui.Create("DTextEntry", parent)

    entry:SetMultiline(true)
    entry:SetEditable(false)
    entry:SetVerticalScrollbarEnabled(true)

    entry.Paint = function(self, width, height)
        fillRect(CARD_COLOR, width, height)
        self:DrawTextEntryText(TEXT_COLOR, SELECTED_COLOR, TEXT_COLOR)
    end

    return entry
end

local function selectedLine(list)
    local id = list:GetSelectedLine()

    return id and list:GetLine(id)
end

local function buildOverview(parent)
    local panel = vgui.Create("DPanel", parent)
    local summary = vgui.Create("DLabel", panel)
    local list
    local detail = newReadOnlyText(panel)
    local bar = newBar(panel)

    panel.Paint = paintDark

    summary:Dock(TOP)
    summary:SetTall(70)
    summary:SetWrap(true)
    summary:SetTextColor(TEXT_COLOR)

    local listHolder = vgui.Create("DPanel", panel)

    listHolder:Dock(TOP)
    listHolder:SetTall(230)
    listHolder:SetPaintBackground(false)

    list = newList(listHolder, {
        { L("admin.col.item"), 220 }, { L("admin.col.items"), 60 }, { L("admin.col.size"), 90 }, { L("admin.col.personal"), 70 }, { L("admin.col.where"), 280 }, { L("admin.col.control") },
    })

    detail:Dock(FILL)
    detail:DockMargin(0, 6, 0, 0)

    list.OnRowSelected = function(_, _, line)
        local item = line.item

        detail:SetText(L("admin.contains") .. "\n" .. item.contains .. "\n\n" .. L("admin.duration") .. "\n" .. item.retention .. "\n\n" .. L("admin.control") .. "\n" .. item.control)
    end

    addButton(bar, L("admin.refresh"), 100, function() request("overview") end)
    addButton(bar, L("admin.applyRules"), 190, function() sendAction("sweep", "") end)
    addButton(bar, L("admin.backup"), 200, function() sendAction("export", "") end)

    views.overview = function()
        local overview = data.overview

        if not overview then return end

        local stats = overview.stats

        summary:SetText(string.format(
            L("admin.summary"),
            overview.version, stats.posts, stats.photos, stats.reels, formatBytes(stats.bytes),
            overview.auditCount, overview.blockedCount, overview.paymentProvider or L("admin.noProvider")
        ))

        list:Clear()

        for _, item in ipairs(overview.items) do
            local line = addRow(list, item.title, item.count, formatBytes(item.bytes), yesNo(item.personal), item.path, item.control)

            line.item = item
        end

        local lines = { L("admin.notStored") }

        for _, text in ipairs(overview.notStored) do
            lines[#lines + 1] = "- " .. text
        end

        detail:SetText(table.concat(lines, "\n"))
    end

    return panel
end

local function drawEditorFor(holder, def)
    holder:Clear()

    local control

    if def.type == "bool" then
        control = vgui.Create("DCheckBoxLabel", holder)
        control:SetText(L("admin.on"))
        control:SetValue(def.value and 1 or 0)
        control:SizeToContents()
    elseif def.type == "int" or def.type == "float" then
        control = vgui.Create("DNumberWang", holder)
        control:SetMin(def.min)
        control:SetMax(def.max)
        control:SetDecimals(def.type == "int" and 0 or 2)
        control:SetValue(def.value)
        control:SetWide(140)
    else
        control = vgui.Create("DTextEntry", holder)
        control:SetValue(def.value)
        control:SetWide(420)
    end

    control:Dock(TOP)
    control:DockMargin(0, 6, 0, 0)

    return control
end

local function currentEditorValue(control, def)
    if def.type == "bool" then return control:GetChecked() and "1" or "0" end

    return tostring(control:GetValue())
end

local function buildSettings(parent)
    local panel = vgui.Create("DPanel", parent)
    local left = vgui.Create("DPanel", panel)
    local right = vgui.Create("DScrollPanel", panel)
    local title = vgui.Create("DLabel", right)
    local text = vgui.Create("DLabel", right)
    local holder = vgui.Create("DPanel", right)
    local bar = newBar(right)
    local selected, editor

    panel.Paint = paintDark

    title:SetText(L("admin.pickSetting"))
    text:SetText("")

    left:Dock(LEFT)
    left:SetWide(500)
    left:SetPaintBackground(false)

    right:Dock(FILL)
    right:DockMargin(12, 0, 0, 0)
    right:GetVBar():SetWide(8)
    styleScrollBar(right:GetVBar())

    title:Dock(TOP)
    title:SetFont("DermaLarge")
    title:SetTextColor(TEXT_COLOR)
    title:SetAutoStretchVertical(true)
    title:SetWrap(true)

    text:Dock(TOP)
    text:DockMargin(0, 6, 0, 0)
    text:SetWrap(true)
    text:SetAutoStretchVertical(true)
    text:SetTextColor(MUTED_COLOR)

    holder:Dock(TOP)
    holder:SetTall(70)
    holder:SetPaintBackground(false)

    local list = newList(left, { { L("admin.col.group"), 110 }, { L("admin.col.setting") }, { L("admin.col.value"), 80 }, { L("admin.col.default"), 80 } })

    list.OnRowSelected = function(_, _, line)
        selected = line.def
        title:SetText(Text(selected, "title"))
        text:SetText(Text(selected, "summary") .. "\n\n" .. Text(selected, "details") .. "\n\n" .. L("admin.effect") .. " " .. Text(selected, "impact") .. "\n\nConVar: " .. selected.convar .. (selected.unit and ("\n" .. L("admin.unit") .. " " .. selected.unit) or ""))
        editor = drawEditorFor(holder, selected)
    end

    addButton(bar, L("admin.apply"), 100, function()
        if selected and editor then sendSetting(selected.id, currentEditorValue(editor, selected), false) end
    end)

    addButton(bar, L("admin.resetDefault"), 190, function()
        if selected then sendSetting(selected.id, "", true) end
    end)

    views.settings = function()
        local settings = data.settings

        if not settings then return end

        list:Clear()

        for _, def in ipairs(settings) do
            local line = addRow(list, Phone.Settings.GroupLabel(def.id), Text(def, "title"), tostring(def.value), tostring(def.default))

            line.def = def
        end
    end

    return panel
end

local function buildPosts(parent)
    local panel = vgui.Create("DPanel", parent)
    local bar = newBar(panel)
    local list = newList(panel, {
        { "ID", 50 }, { L("admin.col.type"), 60 }, { L("admin.col.author"), 140 }, { L("admin.col.date"), 130 }, { L("admin.col.size"), 80 }, { L("admin.col.likes"), 70 }, { L("admin.col.comments"), 70 }, { L("admin.col.caption") },
    })

    panel.Paint = paintDark

    local function selectedPost()
        local line = selectedLine(list)

        return line and line.post
    end

    addButton(bar, L("admin.refresh"), 90, function() request("posts", postFilter) end)

    addButton(bar, L("admin.deletePost"), 150, function()
        local post = selectedPost()

        if post then sendAction("deletePost", tostring(post.id)) end
    end)

    addButton(bar, L("admin.deleteByAuthor"), 230, function()
        local post = selectedPost()

        if post then sendAction("purge", "player:" .. post.sid) end
    end)

    addButton(bar, L("admin.deletePhotos"), 170, function() sendAction("purge", "photo") end)
    addButton(bar, L("admin.deleteReels"), 170, function() sendAction("purge", "reel") end)
    addButton(bar, L("admin.deleteAll"), 150, function() sendAction("purge", "all") end)

    views.posts = function()
        local posts = data.posts

        if not posts then return end

        list:Clear()

        for _, post in ipairs(posts) do
            local line = addRow(list, post.id, post.kind, post.name, formatDate(post.time), formatBytes(post.bytes), post.likes, post.comments, post.caption)

            line.post = post
        end
    end

    return panel
end

local function buildPlayers(parent)
    local panel = vgui.Create("DPanel", parent)
    local bar = newBar(panel)
    local list = newList(panel, {
        { L("admin.col.player"), 200 }, { "SteamID64", 160 }, { L("admin.col.online"), 70 }, { L("admin.col.posts"), 60 }, { L("admin.col.comments"), 70 }, { L("admin.col.likes"), 70 }, { L("admin.col.blocked"), 100 },
    })

    panel.Paint = paintDark

    local function selectedRow()
        local line = selectedLine(list)

        return line and line.row
    end

    addButton(bar, L("admin.refresh"), 90, function() request("players") end)

    addButton(bar, L("admin.block"), 130, function()
        local row = selectedRow()

        if row then sendAction("block", row.key .. " " .. L("admin.blockedByPanel")) end
    end)

    addButton(bar, L("admin.unblock"), 150, function()
        local row = selectedRow()

        if row then sendAction("unblock", row.key) end
    end)

    addButton(bar, L("admin.forget"), 300, function()
        local row = selectedRow()

        if row then sendAction("forget", row.key) end
    end)

    views.players = function()
        local players = data.players

        if not players then return end

        list:Clear()

        for _, row in ipairs(players) do
            local line = addRow(list, row.name, row.key, yesNo(row.online), row.posts, row.comments, row.likes, yesNo(row.blocked))

            line.row = row
        end
    end

    return panel
end

local function buildAudit(parent)
    local panel = vgui.Create("DPanel", parent)
    local bar = newBar(panel)
    local list = newList(panel, { { L("admin.col.date"), 130 }, { L("admin.col.action"), 100 }, { L("admin.col.who"), 240 }, { L("admin.col.detail") } })

    panel.Paint = paintDark

    addButton(bar, L("admin.refresh"), 90, function() request("audit") end)
    addButton(bar, L("admin.clearAudit"), 170, function() sendAction("clearAudit", "") end)

    views.audit = function()
        local entries = data.audit

        if not entries then return end

        list:Clear()

        for _, entry in ipairs(entries) do
            addRow(list, formatDate(entry.t), entry.action, entry.who, entry.detail)
        end
    end

    return panel
end

local function buildHelp(parent)
    local panel = vgui.Create("DPanel", parent)
    local text = newReadOnlyText(panel)

    panel.Paint = paintDark
    text:Dock(FILL)
    text:SetText(L("admin.helpText"))

    return panel
end

local TABS = {
    { "admin.tab.overview", buildOverview, "overview" },
    { "admin.tab.settings", buildSettings, "settings" },
    { "admin.tab.content", buildPosts, "posts" },
    { "admin.tab.players", buildPlayers, "players" },
    { "admin.tab.audit", buildAudit, "audit" },
    { "admin.tab.help", buildHelp },
}

local function buildFrame()
    frame = vgui.Create("DFrame")

    frame:SetTitle(L("admin.title"))
    frame:SetSize(math.min(ScrW() - FRAME_MARGIN, MAX_FRAME_WIDTH), math.min(ScrH() - FRAME_MARGIN, MAX_FRAME_HEIGHT))
    frame:Center()
    frame:MakePopup()

    frame.Paint = function(_, width, height)
        fillRect(CARD_COLOR, width, height)
    end

    frame.lblTitle:SetTextColor(TEXT_COLOR)

    frame.OnClose = function()
        frame = nil
        views = {}
    end

    local sheet = vgui.Create("DPropertySheet", frame)

    sheet:Dock(FILL)

    for _, tab in ipairs(TABS) do
        sheet:AddSheet(L(tab[1]), tab[2](sheet))

        if tab[3] and tab[3] ~= "overview" then
            request(tab[3])
        end
    end
end

net.Receive("IFruit_AdminData", function()
    local payload = readBlob()

    if not payload then return end

    data[payload.section] = payload.data

    if payload.section == "overview" and not IsValid(frame) then
        buildFrame()
    end

    if views[payload.section] then
        local ok, err = pcall(views[payload.section])

        if not ok then
            Phone:Error("operator panel, " .. tostring(payload.section) .. " tab: " .. tostring(err))
        end
    end
end)

local function askToConfirm(result)
    Derma_Query(result.message, L("admin.confirmTitle"), L("admin.confirmYes"), function()
        sendAction(result.action, result.arg, result.token)
    end, L("admin.cancel"))
end

net.Receive("IFruit_AdminResult", function()
    local result = readBlob()

    if not result then return end

    if result.needConfirm then
        askToConfirm(result)
        return
    end

    local kind = result.ok and NOTIFY_GENERIC or NOTIFY_ERROR

    notification.AddLegacy(tostring(result.message), kind, 5)
    surface.PlaySound(result.ok and "buttons/button14.wav" or "buttons/button10.wav")
end)

concommand.Add("ifruit_adminpanel", function()
    if IsValid(frame) then
        frame:MakePopup()

        return
    end

    request("overview")
end)
