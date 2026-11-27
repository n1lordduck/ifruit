local Phone = DuckIFruit
local D = Phone.Draw
local T = Phone.Colors.dark

local ROW_HEIGHT = 72
local HEADER_HEIGHT = 100
local TEXT_LIMIT = 150
local POST_SPACING = 3
local REQUEST_SPACING = 1
local IMAGE_RETRY_SECONDS = 5
local OUT_PATH = "duck_ifruit/cache/status_out.jpg"

local ACCENT = T.accent
local WHITE = Color(255, 255, 255)
local SOFT = Color(255, 255, 255, 170)

local PALETTE = {
    { Color(37, 211, 102), Color(7, 94, 84) },
    { Color(255, 112, 67), Color(191, 54, 12) },
    { Color(66, 133, 244), Color(26, 35, 126) },
    { Color(171, 71, 188), Color(74, 20, 140) },
    { Color(255, 193, 7), Color(230, 81, 0) },
    { Color(239, 83, 80), Color(136, 14, 79) },
    { Color(38, 198, 218), Color(0, 96, 100) },
    { Color(120, 144, 156), Color(38, 50, 56) },
}

local AUDIENCES = { "status.everyone", "status.friends", "status.close" }

local Status = {
    Items = {},
    Groups = {},
    Mine = {},
    View = "list",
    Sel = 1,
    Pending = 0,
    Loading = {},
}

Phone.Status = Status

---@return boolean
function Status.Available()
    return GetGlobalBool("IFruitStatusEnabled", true)
end

local function photosAllowed()
    return GetGlobalBool("IFruitStatusPhotos", true)
end

local function audience()
    return math.Clamp(GetConVar("ifruit_statusaudience"):GetInt(), 0, #AUDIENCES - 1)
end

local function color()
    return math.Clamp(GetConVar("ifruit_statuscolor"):GetInt(), 1, #PALETTE)
end

local function imagePath(id)
    return "duck_ifruit/cache/status_" .. id .. ".jpg"
end

function Status.Request()
    if not Phone.Throttle("statusRequest", REQUEST_SPACING) then return end

    net.Start("IFruit_StatusReq")
    net.SendToServer()
end

local function byNewest(a, b)
    return a.at > b.at
end

local function groupNewestFirst(a, b)
    if (a.unseen > 0) ~= (b.unseen > 0) then return a.unseen > 0 end

    return a.newest > b.newest
end

local function rebuild()
    local mySid = Phone.MySid()
    local groups, byAuthor, mine = {}, {}, {}

    table.sort(Status.Items, byNewest)

    for _, item in ipairs(Status.Items) do
        if item.sid == mySid then
            table.insert(mine, 1, item)
        else
            local group = byAuthor[item.sid]

            if not group then
                group = { sid = item.sid, name = item.name, items = {}, unseen = 0, newest = item.at }
                byAuthor[item.sid] = group
                groups[#groups + 1] = group
            end

            table.insert(group.items, 1, item)

            if not item.seen then group.unseen = group.unseen + 1 end
        end
    end

    table.sort(groups, groupNewestFirst)

    Status.Groups = groups
    Status.Mine = mine
end

---@return number statuses from other people that were not seen
function Status.UnseenCount()
    local total = 0

    for _, group in ipairs(Status.Groups) do total = total + group.unseen end

    return total
end

net.Receive("IFruit_StatusFeed", function()
    local data = Phone.ReadBlob()

    if not data or not istable(data.items) then return end

    Status.Items = data.items
    Status.Hours = data.hours

    rebuild()

    Status.Sel = math.Clamp(Status.Sel, 1, #Status.Groups + 1)
end)

net.Receive("IFruit_StatusImg", function()
    local id = net.ReadUInt(32)
    local length = net.ReadUInt(16)
    local data = net.ReadData(length)

    Status.Loading[id] = nil

    if not data or #data ~= length or not Phone.Media.IsJpeg(data) then return end

    file.Write(imagePath(id), data)
end)

net.Receive("IFruit_StatusResult", function()
    local ok = net.ReadBool()
    local message = net.ReadString()

    if not ok then
        Phone.Toast("WhatUp", message)
        return
    end

    Phone.Toast("WhatUp", Phone.L("status.posted"))

    Status.View = "list"
    Status.Sel = 1
    Status.Request()
end)

net.Receive("IFruit_StatusPing", function()
    local name = net.ReadString()

    Status.Pending = Status.Pending + 1

    Phone.PushNotification("whatup", "WhatUp", Phone.L("status.pinged", name), true)
end)

function Status.Open()
    Status.View = "list"
    Status.Sel = 1
    Status.Pending = 0

    Status.Request()
end

local function airplane()
    if not Phone.Sys.Get("airplane") then return false end

    Phone.Toast("WhatUp", Phone.L("whatup.airplane"))

    return true
end

local function sendPost(kind, text, data)
    if airplane() or not Phone.Throttle("statusPost", POST_SPACING) then return end

    net.Start("IFruit_StatusPost")
    net.WriteString(kind)
    net.WriteUInt(audience(), 2)
    net.WriteUInt(color() - 1, 8)
    net.WriteString(text)

    if data then
        net.WriteUInt(#data, 16)
        net.WriteData(data, #data)
    end

    net.SendToServer()
end

local function postText()
    Phone.AskText(Phone.L("status.write"), "", TEXT_LIMIT, function(text)
        if text ~= "" then sendPost("text", text) end
    end)
end

local function transmitPhoto(caption)
    local data = file.Read(OUT_PATH, "DATA")

    file.Delete(OUT_PATH)

    if not data or #data > Phone.ChatImage.MaxBytes then
        Phone.Toast("WhatUp", Phone.L("upload.tooBig"))
        return
    end

    sendPost("photo", caption, data)
end

local function postPhoto(name)
    Phone.AskText(Phone.L("whatup.captionOptional"), "", TEXT_LIMIT, function(caption)
        file.Delete(OUT_PATH)

        Phone.Thumbs.Make({
            source = Phone.PhotoPath(name),
            dest = OUT_PATH,
            width = Phone.ChatImage.Width,
            height = Phone.ChatImage.Height,
            quality = Phone.ChatImage.Quality,
            callback = function(ok)
                if ok then transmitPhoto(caption) else Phone.Toast("WhatUp", Phone.L("net.photoFailed")) end
            end,
        })
    end)
end

local function drawRowAvatar(sid, name, y, ring, selected)
    local x = 46

    if ring then D.Circle(x, y, 27, ACCENT, 28) end

    Phone.Avatars.Draw(sid, x, y, ring and 24 or 25, name, selected and T.selected or T.bg)
end

local function rowCount()
    return #Status.Groups + 1
end

local function drawMine(y, w, selected)
    if selected then D.Round(8, y, w - 16, ROW_HEIGHT - 6, 14, T.selected) end

    local count = #Status.Mine

    drawRowAvatar(Phone.MySid(), Phone.Nick(LocalPlayer()), y + ROW_HEIGHT / 2 - 3, count > 0, selected)
    D.Text(Phone.L("status.mine"), "IFruit_15B", 86, y + 14, T.text)
    D.Text(count > 0 and Phone.L("status.activeCount", count) or Phone.L("status.addHint"), "IFruit_13", 86, y + 40, T.muted)
end

local function drawGroup(group, y, w, selected)
    if selected then D.Round(8, y, w - 16, ROW_HEIGHT - 6, 14, T.selected) end

    drawRowAvatar(group.sid, group.name, y + ROW_HEIGHT / 2 - 3, group.unseen > 0, selected)
    D.Text(group.name, "IFruit_15B", 86, y + 14, T.text)
    D.Text(D.TimeAgo(group.newest) .. "  -  " .. Phone.L("status.activeCount", #group.items), "IFruit_13", 86, y + 40, group.unseen > 0 and ACCENT or T.muted)
end

local function drawList(w, h)
    D.Rect(0, 0, w, h, T.bg)

    local rows = math.max(1, math.floor((h - HEADER_HEIGHT - 6) / ROW_HEIGHT))
    local first = Phone.WindowStart(Status.Sel, rowCount(), rows)

    for row = 0, rows - 1 do
        local index = first + row

        if index > rowCount() then break end

        local y = HEADER_HEIGHT + 6 + row * ROW_HEIGHT

        if index == 1 then drawMine(y, w, Status.Sel == 1) else drawGroup(Status.Groups[index - 1], y, w, Status.Sel == index) end
    end

    if #Status.Groups == 0 then
        D.Text(Phone.L("status.nobody"), "IFruit_13", w / 2, h - 90, T.muted, TEXT_ALIGN_CENTER)
    end

    Phone.DrawWhatUpHeader(w, 2)
end

local ready = {}

local function material(item)
    local path = imagePath(item.id)

    if ready[item.id] then return Phone.LocalMaterial(path) end

    if file.Exists(path, "DATA") then
        ready[item.id] = true

        return Phone.LocalMaterial(path)
    end

    local requestedAt = Status.Loading[item.id]

    if not requestedAt or RealTime() - requestedAt > IMAGE_RETRY_SECONDS then
        Status.Loading[item.id] = RealTime()

        net.Start("IFruit_StatusImgReq")
        net.WriteUInt(item.id, 32)
        net.SendToServer()
    end

    return nil
end

local function drawPhoto(item, w, h)
    local mat = material(item)

    D.Rect(0, 0, w, h, Color(0, 0, 0))

    if not mat or mat:IsError() then
        D.Text(Phone.L("status.loading"), "IFruit_15", w / 2, h / 2, SOFT, TEXT_ALIGN_CENTER)
        return
    end

    local aspect = Phone.ChatImage.Width / Phone.ChatImage.Height
    local crop = (h * aspect - w) / 2 / (h * aspect)

    surface.SetMaterial(mat)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawTexturedRectUV(0, 0, w, h, math.max(0, crop), 0, 1 - math.max(0, crop), 1)
    draw.NoTexture()

    if item.text ~= "" then
        D.VGradient(0, h - 190, w, 190, Color(0, 0, 0, 0), Color(0, 0, 0, 170), 20)

        local lines = D.Wrap(item.text, "IFruit_15", w - 56)

        for index, line in ipairs(lines) do
            D.Text(line, "IFruit_15", w / 2, h - 150 + (index - 1) * 24, WHITE, TEXT_ALIGN_CENTER)
        end
    end
end

local function drawTextCard(item, w, h)
    local pair = PALETTE[math.Clamp((item.bg or 0) + 1, 1, #PALETTE)]

    D.VGradient(0, 0, w, h, pair[1], pair[2], 40)

    local lines = D.Wrap(item.text, "IFruit_22B", w - 70)
    local start = h / 2 - #lines * 17

    for index, line in ipairs(lines) do
        D.Text(line, "IFruit_22B", w / 2, start + (index - 1) * 34, WHITE, TEXT_ALIGN_CENTER)
    end
end

local function markViewed(item)
    if item.seen then return end

    item.seen = true

    net.Start("IFruit_StatusView")
    net.WriteUInt(item.id, 32)
    net.SendToServer()

    rebuild()
end

local function showCurrent()
    local viewing = Status.Viewing
    local item = viewing.items[viewing.index]

    if item and not viewing.own then markViewed(item) end
end

local function startViewing(items, own, index)
    Status.Viewing = { items = items, own = own, index = index }
    Status.View = "viewer"

    showCurrent()
end

local function drawSegments(w, viewing)
    local count = #viewing.items
    local width = (w - 24 - (count - 1) * 4) / count

    for index = 1, count do
        D.Round(12 + (index - 1) * (width + 4), HEADER_HEIGHT - 28, width, 4, 2, index <= viewing.index and WHITE or Color(255, 255, 255, 80))
    end
end

local function drawViewer(w, h)
    local viewing = Status.Viewing
    local item = viewing.items[viewing.index]

    if not item then return end

    if item.kind == "photo" then drawPhoto(item, w, h) else drawTextCard(item, w, h) end

    D.VGradient(0, 0, w, 150, Color(0, 0, 0, 140), Color(0, 0, 0, 0), 20)
    drawSegments(w, viewing)

    Phone.Avatars.Draw(item.sid, 40, HEADER_HEIGHT + 12, 18, item.name, Color(0, 0, 0))
    D.Text(viewing.own and Phone.L("status.mine") or item.name, "IFruit_15B", 70, HEADER_HEIGHT, WHITE)
    D.Text(D.TimeAgo(item.at) .. "  -  " .. Phone.L(AUDIENCES[(item.audience or 0) + 1]), "IFruit_11", 70, HEADER_HEIGHT + 22, SOFT)

    if viewing.own then
        D.Round(w / 2 - 80, h - 56, 160, 34, 17, Color(0, 0, 0, 150))
        D.Text(Phone.L("status.views", item.viewCount or 0), "IFruit_13", w / 2, h - 39, WHITE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

local function drawViewers(w, h)
    local viewing = Status.Viewing
    local item = viewing.items[viewing.index]
    local views = item and item.views or {}

    D.Rect(0, 0, w, h, T.bg)
    D.Rect(0, 0, w, HEADER_HEIGHT, T.header)
    D.Text(Phone.L("status.views", item and item.viewCount or 0), "IFruit_22B", 24, 52, T.text)

    if #views == 0 then
        D.Text(Phone.L("status.noViews"), "IFruit_15", w / 2, 340, T.muted, TEXT_ALIGN_CENTER)
    end

    local rows = math.max(1, math.floor((h - HEADER_HEIGHT - 6) / ROW_HEIGHT))

    for row = 0, math.min(rows, #views) - 1 do
        local view = views[row + 1]
        local y = HEADER_HEIGHT + 6 + row * ROW_HEIGHT

        Phone.Avatars.Draw(view.sid, 46, y + ROW_HEIGHT / 2 - 3, 24, view.name, T.bg)
        D.Text(view.name, "IFruit_15B", 86, y + 14, T.text)
        D.Text(D.TimeAgo(view.at), "IFruit_13", 86, y + 40, T.muted)
    end
end

local function drawCompose(w, h)
    D.Rect(0, 0, w, h, T.bg)
    D.Rect(0, 0, w, HEADER_HEIGHT, T.header)
    D.Text(Phone.L("status.new"), "IFruit_22B", 24, 52, T.text)

    local pair = PALETTE[color()]

    D.VGradient(40, 124, w - 80, 150, pair[1], pair[2], 24)
    D.Text(Phone.L("status.previewText"), "IFruit_18B", w / 2, 188, WHITE, TEXT_ALIGN_CENTER)

    local rows = {
        { Phone.L("status.text"), "" },
        { Phone.L("status.photo"), photosAllowed() and "" or Phone.L("status.photosOff") },
        { Phone.L("status.audience"), Phone.L(AUDIENCES[audience() + 1]) },
        { Phone.L("status.color"), tostring(color()) .. "/" .. #PALETTE },
    }

    for index, row in ipairs(rows) do
        local y = 300 + (index - 1) * 64

        if Status.Sel == index then D.Round(8, y, w - 16, 58, 14, T.selected) end

        D.Text(row[1], "IFruit_15B", 28, y + 20, T.text)
        D.Text(row[2], "IFruit_15B", w - 28, y + 20, ACCENT, TEXT_ALIGN_RIGHT)
    end
end

local function drawPhotoPicker(w, h)
    local picker = Status.Picker

    D.Rect(0, 0, w, h, T.bg)
    D.Rect(0, 0, w, HEADER_HEIGHT, T.header)
    D.Text(Phone.L("whatup.pickPhoto"), "IFruit_18B", w / 2, 56, T.text, TEXT_ALIGN_CENTER)

    if #picker.items == 0 then
        D.Text(Phone.L("photos.empty"), "IFruit_15", w / 2, 340, T.muted, TEXT_ALIGN_CENTER)
        return
    end

    local name = picker.items[picker.sel]
    local width = (h - HEADER_HEIGHT - 70) * Phone.PhotoW / Phone.PhotoH

    Phone.DrawFiltered(Phone.GetPhotoMat(name), (w - width) / 2, HEADER_HEIGHT + 10, width, h - HEADER_HEIGHT - 70, Phone.PhotoFilter(name))
    D.Text(picker.sel .. "/" .. #picker.items, "IFruit_13", w / 2, h - 44, T.muted, TEXT_ALIGN_CENTER)
end

function Status.Draw(w, h)
    if Status.View == "viewer" then drawViewer(w, h) return end
    if Status.View == "viewers" then drawViewers(w, h) return end
    if Status.View == "compose" then drawCompose(w, h) return end
    if Status.View == "photo" then drawPhotoPicker(w, h) return end

    drawList(w, h)
end

function Status.Hints()
    if Status.View == "viewer" then
        local hints = { { "hint.statusNext", "key.leftRight" } }

        if Status.Viewing.own then
            hints[#hints + 1] = { "hint.statusViewers", "V" }
            hints[#hints + 1] = { "hint.delete", "D" }
        end

        hints[#hints + 1] = { "hint.back", "BACKSPACE" }

        return hints
    end

    if Status.View == "compose" then
        return { { "hint.choose", "ENTER" }, { "hint.decreaseIncrease", "key.leftRight" }, { "hint.move", "key.upDown" }, { "hint.cancel", "BACKSPACE" } }
    end

    if Status.View == "photo" then
        return { { "hint.choose", "ENTER" }, { "hint.prevNext", "key.leftRight" }, { "hint.cancel", "BACKSPACE" } }
    end

    if Status.View == "viewers" then return { { "hint.back", "BACKSPACE" } } end

    return { { "hint.open", "ENTER" }, { "hint.statusAdd", "A" }, { "hint.move", "key.upDown" }, { "hint.statusChats", "key.left" }, { "hint.exit", "BACKSPACE" } }
end

local function openGroup(group)
    local first = 1

    for index, item in ipairs(group.items) do
        if not item.seen then
            first = index
            break
        end
    end

    startViewing(group.items, false, first)
end

local function openCompose()
    if airplane() then return end

    Status.View = "compose"
    Status.Sel = 1
end

local function activateList()
    if Status.Sel == 1 then
        if #Status.Mine > 0 then startViewing(Status.Mine, true, #Status.Mine) else openCompose() end
        return
    end

    local group = Status.Groups[Status.Sel - 1]

    if group then openGroup(group) end
end

local function listKey(name, key)
    if name == "up" then Status.Sel = math.max(1, Status.Sel - 1) end
    if name == "down" then Status.Sel = math.min(rowCount(), Status.Sel + 1) end
    if name == "enter" then activateList() end
    if key == KEY_A then openCompose() end
    if name == "left" then return "chats" end
end

local function leaveViewer()
    Status.View = "list"
    Status.Request()
end

local function deleteCurrent()
    local viewing = Status.Viewing
    local item = viewing.items[viewing.index]

    if not item or not Phone.Confirm("statusDelete" .. item.id) then
        if item then Phone.Toast("WhatUp", Phone.L("status.deleteConfirm")) end
        return
    end

    net.Start("IFruit_StatusDelete")
    net.WriteUInt(item.id, 32)
    net.SendToServer()

    table.remove(viewing.items, viewing.index)

    for index, candidate in ipairs(Status.Items) do
        if candidate == item then table.remove(Status.Items, index) break end
    end

    rebuild()

    if #viewing.items == 0 then leaveViewer() return end

    viewing.index = math.min(viewing.index, #viewing.items)
end

local function viewerKey(name, key)
    local viewing = Status.Viewing

    if name == "left" then
        if viewing.index == 1 then leaveViewer() return end

        viewing.index = viewing.index - 1
        showCurrent()
    end

    if name == "right" or name == "enter" then
        if viewing.index >= #viewing.items then leaveViewer() return end

        viewing.index = viewing.index + 1
        showCurrent()
    end

    if viewing.own and key == KEY_V then Status.View = "viewers" end
    if viewing.own and key == KEY_D then deleteCurrent() end
end

local function composeKey(name)
    if name == "up" then Status.Sel = math.max(1, Status.Sel - 1) end
    if name == "down" then Status.Sel = math.min(4, Status.Sel + 1) end

    local step = (name == "right" and 1) or (name == "left" and -1) or 0

    if Status.Sel == 3 and step ~= 0 then
        RunConsoleCommand("ifruit_statusaudience", tostring((audience() + step) % #AUDIENCES))
    end

    if Status.Sel == 4 and step ~= 0 then
        RunConsoleCommand("ifruit_statuscolor", tostring((color() - 1 + step) % #PALETTE + 1))
    end

    if name ~= "enter" then return end

    if Status.Sel == 1 then postText() end

    if Status.Sel == 2 then
        if not photosAllowed() then
            Phone.Toast("WhatUp", Phone.L("status.photosOff"))
            return
        end

        Status.Picker = { items = Phone.ListPhotos(), sel = 1 }
        Status.View = "photo"
    end
end

local function photoKey(name)
    local picker = Status.Picker

    if name == "left" then picker.sel = math.max(1, picker.sel - 1) end
    if name == "right" then picker.sel = math.min(#picker.items, picker.sel + 1) end

    if name == "enter" and picker.items[picker.sel] then postPhoto(picker.items[picker.sel]) end
end

---@return string|nil request "chats" when the user wants to go back to the chat list
function Status.Key(name, key)
    if Status.View == "viewer" then viewerKey(name, key) return end
    if Status.View == "compose" then composeKey(name) return end
    if Status.View == "photo" then photoKey(name) return end
    if Status.View == "viewers" then return end

    return listKey(name, key)
end

---@return boolean true when the back key was used inside the status screens
function Status.Back()
    if Status.View == "viewers" then Status.View = "viewer" return true end
    if Status.View == "photo" then Status.View = "compose" return true end
    if Status.View == "compose" or Status.View == "viewer" then
        Status.View = "list"
        Status.Request()

        return true
    end

    return false
end
