local Phone = DuckIFruit
local D = Phone.Draw
local T = Phone.Colors.dark

local HEADER_HEIGHT = 100
local INPUT_HEIGHT = 96
local BUBBLE_MAX_WIDTH = 290
local LINE_HEIGHT = 24
local SCROLL_STEP = 56
local ROW_HEIGHT = 80
local MESSAGE_SPACING = 0.9
local IMAGE_SPACING = 3.2
local IMAGE_WIDTH, IMAGE_HEIGHT, IMAGE_GAP = 150, 200, 8
local PICKER_COLUMNS, PICKER_CELL_WIDTH, PICKER_CELL_HEIGHT, PICKER_GAP = 3, 120, 160, 8
local PICKER_TOP = HEADER_HEIGHT + 8

local OUTGOING_TIME = Color(160, 200, 190)
local TYPING_TIMER = "IFruit.Typing"
local TYPING_PING = 2

local WhatUp = {
    Name = "WhatUp",
    Order = 1,
    View = "threads",
    Badge = function() return Phone.Unread + (Phone.Status and Phone.Status.Pending or 0) end,
    Sel = 1,
    Scroll = 0,
    MaxScroll = 0,
}

local layoutCache = setmetatable({}, { __mode = "k" })

function Phone.OpenChat(sid, name)
    Phone.ChatOpenSid = sid
    Phone.ChatName = name

    WhatUp.View = "chat"
    WhatUp.Scroll = 0

    Phone.RequestChat(sid)
    Phone.MarkChatRead(sid)
end

function WhatUp.Open()
    WhatUp.Picker = nil
    WhatUp.View = "threads"
    Phone.ChatOpenSid = nil
    Phone.RequestThreads()
end

function WhatUp.Close()
    Phone.ChatOpenSid = nil
    WhatUp.Picker = nil
end

local function drawAvatar(key, x, y, radius, name, backdrop)
    Phone.Avatars.Draw(key, x, y, radius, name, backdrop)
end

---@param w number
---@param active number 1 chats, 2 status
function Phone.DrawWhatUpHeader(w, active)
    D.Rect(0, 0, w, HEADER_HEIGHT, T.header)
    D.Text("WhatUp", "IFruit_30B", 24, 40, T.accent)

    local tabs = { Phone.L("whatup.tabChats"), Phone.L("whatup.tabStatus") }

    for index, label in ipairs(tabs) do
        local x = 24 + (index - 1) * 110
        local selected = index == active

        D.Text(label, selected and "IFruit_15B" or "IFruit_15", x, 74, selected and T.text or T.muted)

        if selected then D.Round(x, 94, 80, 3, 2, T.accent) end
    end

    if active == 1 and Phone.Status and Phone.Status.Pending > 0 then
        D.Circle(24 + 110 + 82, 80, 5, T.accent, 10)
    end
end

local function drawThreadsHeader(w)
    Phone.DrawWhatUpHeader(w, 1)
end

local function drawThreadRow(thread, y, w, selected)
    if selected then
        D.Round(8, y, w - 16, ROW_HEIGHT - 6, 14, T.selected)
    end

    drawAvatar(thread.sid, 46, y + ROW_HEIGHT / 2 - 3, 24, thread.name, selected and T.selected or T.bg)
    D.Text(thread.name, "IFruit_15B", 86, y + 12, T.text)

    if Phone.IsTyping(thread.sid) then
        D.Text(Phone.L("whatup.typing"), "IFruit_13", 86, y + 42, T.accent)
    else
        D.Text(Phone.Text.Truncate(thread.last, 30), "IFruit_13", 86, y + 42, thread.unread > 0 and T.text or T.muted)
    end

    local status = thread.online and D.TimeAgo(thread.ts) or Phone.L("common.offline")

    D.Text(status, "IFruit_11", w - 22, y + 14, thread.online and T.accent or T.muted, TEXT_ALIGN_RIGHT)

    if thread.unread > 0 then
        D.Circle(w - 34, y + 48, 11, T.accent, 16)
        D.Text(tostring(math.min(thread.unread, 99)), "IFruit_11", w - 34, y + 48, Color(0, 0, 0), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

local function drawThreads(w, h)
    D.Rect(0, 0, w, h, T.bg)

    if #Phone.Threads == 0 then
        D.Text(Phone.L("whatup.noThreads"), "IFruit_18B", w / 2, 340, T.text, TEXT_ALIGN_CENTER)
        D.Text(Phone.L("whatup.openContacts"), "IFruit_13", w / 2, 380, T.muted, TEXT_ALIGN_CENTER)
    end

    for i, thread in ipairs(Phone.Threads) do
        local y = HEADER_HEIGHT + 6 + (i - 1) * ROW_HEIGHT

        if y > h - ROW_HEIGHT then break end

        drawThreadRow(thread, y, w, i == WhatUp.Sel)
    end

    drawThreadsHeader(w)
end

local function layoutFor(message)
    local cached = layoutCache[message]

    if cached then return cached end

    local lines = D.Wrap(message.t or "", "IFruit_15", BUBBLE_MAX_WIDTH - 28)
    local imageBlock = message.img and (IMAGE_HEIGHT + IMAGE_GAP) or 0
    local widest = 0

    surface.SetFont("IFruit_15")

    for _, line in ipairs(lines) do
        widest = math.max(widest, (surface.GetTextSize(line)))
    end

    local timeText = os.date("%H:%M", message.ts)

    surface.SetFont("IFruit_11")

    local timeWidth = surface.GetTextSize(timeText)

    cached = {
        lines = lines,
        timeText = timeText,
        width = math.max(widest, timeWidth + 20, message.img and IMAGE_WIDTH or 0) + 28,
        height = imageBlock + #lines * LINE_HEIGHT + 34,
        imageBlock = imageBlock,
    }

    layoutCache[message] = cached

    return cached
end

local imageExists = {}

local function chatImageExists(name)
    local known = imageExists[name]

    if known == nil then
        known = file.Exists(Phone.ChatMediaPath(name), "DATA")
        imageExists[name] = known
    end

    return known
end

function Phone.ForgetChatImage(name)
    imageExists[name] = nil
end

local function drawChatImage(name, x, y)
    D.Rect(x, y, IMAGE_WIDTH, IMAGE_HEIGHT, Color(0, 0, 0, 90))

    if not chatImageExists(name) then return end

    local material = Phone.LocalMaterial(Phone.ChatMediaPath(name))

    if not material or material:IsError() then return end

    surface.SetMaterial(material)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawTexturedRect(x, y, IMAGE_WIDTH, IMAGE_HEIGHT)
    draw.NoTexture()
end

local TICK_GRAY = Color(160, 200, 190)
local TICK_READ = Color(80, 190, 255)
local TICK_SIZE = 5

local function drawTick(x, y, color)
    surface.SetDrawColor(color)
    surface.DrawLine(x, y, x + TICK_SIZE * 0.5, y + TICK_SIZE * 0.6)
    surface.DrawLine(x + TICK_SIZE * 0.5, y + TICK_SIZE * 0.6, x + TICK_SIZE * 1.5, y - TICK_SIZE * 0.7)
end

local function drawReceipt(message, right, bottom)
    local status = message.s or 0
    local color = status >= 2 and TICK_READ or TICK_GRAY

    drawTick(right - TICK_SIZE * 1.6, bottom, color)

    if status >= 1 then drawTick(right - TICK_SIZE * 0.6, bottom, color) end
end

local function drawBubble(message, layout, top, w, isMine)
    local x = isMine and (w - layout.width - 14) or 14

    D.Round(x, top, layout.width, layout.height, 16, isMine and T.outgoing or T.incoming)

    if message.img then
        drawChatImage(message.img, x + 14, top + 8)
    end

    for i, line in ipairs(layout.lines) do
        D.Text(line, "IFruit_15", x + 14, top + 8 + layout.imageBlock + (i - 1) * LINE_HEIGHT, T.text)
    end

    local right = x + layout.width - 12

    if isMine then
        drawReceipt(message, right, top + layout.height - 13)
        right = right - TICK_SIZE * 3
    end

    D.Text(layout.timeText, "IFruit_11", right, top + layout.height - 6, isMine and OUTGOING_TIME or T.muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
end

local function spacingBetween(older, newer)
    if older and older.f == newer.f then return 4 end

    return 10
end

local function drawMessages(w, h)
    local messages = Phone.ChatHist[Phone.ChatOpenSid] or {}
    local mySid = Phone.MySid()
    local visibleHeight = h - HEADER_HEIGHT - INPUT_HEIGHT - 12
    local bottom = h - INPUT_HEIGHT - 12 + WhatUp.Scroll
    local totalHeight = 0

    if #messages == 0 then
        D.Text(Phone.L("whatup.noMessages"), "IFruit_15B", w / 2, 340, T.text, TEXT_ALIGN_CENTER)
        D.Text(Phone.L("whatup.sayHi"), "IFruit_13", w / 2, 374, T.muted, TEXT_ALIGN_CENTER)
    end

    for i = #messages, 1, -1 do
        local message = messages[i]
        local layout = layoutFor(message)
        local top = bottom - layout.height

        if top < h and bottom > 0 then
            drawBubble(message, layout, top, w, message.f == mySid)
        end

        local gap = spacingBetween(messages[i - 1], message)

        bottom = top - gap
        totalHeight = totalHeight + layout.height + gap
    end

    WhatUp.MaxScroll = math.max(0, totalHeight - visibleHeight)
    WhatUp.Scroll = math.min(WhatUp.Scroll, WhatUp.MaxScroll)
end

local function drawChatHeader(w, online)
    local name = Phone.ChatName or Phone.L("whatup.conversation")

    D.Rect(0, 0, w, HEADER_HEIGHT, T.header)
    drawAvatar(Phone.ChatOpenSid, 46, 66, 22, name, T.header)
    D.Text(name, "IFruit_18B", 82, 48, T.text)
    if Phone.IsTyping(Phone.ChatOpenSid) then
        D.Text(Phone.L("whatup.typing"), "IFruit_13", 82, 76, T.accent)
        return
    end

    D.Text(Phone.L(online and "common.online" or "common.offline"), "IFruit_13", 82, 76, online and T.accent or T.muted)
end

local function drawInputBar(w, h, online)
    D.Rect(0, h - INPUT_HEIGHT, w, INPUT_HEIGHT, T.header)
    D.Round(14, h - INPUT_HEIGHT + 18, w - 28, 58, 29, T.input)

    local label = Phone.L(online and "whatup.message" or "whatup.personOffline")

    D.Text(label, "IFruit_15", 40, h - INPUT_HEIGHT + 47, T.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    if online then
        D.Text("ENTER", "IFruit_11", w - 40, h - INPUT_HEIGHT + 47, T.accent, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end
end

local function drawChat(w, h)
    local online = Phone.IsOnline(Phone.ChatOpenSid)

    D.Rect(0, 0, w, h, T.bg)
    drawMessages(w, h)
    drawChatHeader(w, online)
    drawInputBar(w, h, online)
end

local function drawPickerCell(name, x, y, selected)
    D.Rect(x, y, PICKER_CELL_WIDTH, PICKER_CELL_HEIGHT, T.incoming)
    Phone.DrawFiltered(Phone.GetPhotoMat(name), x, y, PICKER_CELL_WIDTH, PICKER_CELL_HEIGHT, Phone.PhotoFilter(name))

    if selected then
        surface.SetDrawColor(T.accent)
        surface.DrawOutlinedRect(x, y, PICKER_CELL_WIDTH, PICKER_CELL_HEIGHT, 4)
    end
end

local function drawPicker(w, h)
    local picker = WhatUp.Picker

    D.Rect(0, 0, w, h, T.bg)
    D.Rect(0, 0, w, HEADER_HEIGHT, T.header)
    D.Text(Phone.L("whatup.pickPhoto"), "IFruit_18B", w / 2, 56, T.text, TEXT_ALIGN_CENTER)

    if #picker.items == 0 then
        D.Text(Phone.L("photos.empty"), "IFruit_15", w / 2, 340, T.muted, TEXT_ALIGN_CENTER)
        D.Text(Phone.L("photos.emptyHint"), "IFruit_13", w / 2, 372, T.muted, TEXT_ALIGN_CENTER)

        return
    end

    local visibleRows = math.floor((h - PICKER_TOP) / (PICKER_CELL_HEIGHT + PICKER_GAP))
    local selectedRow = math.floor((picker.sel - 1) / PICKER_COLUMNS)
    local firstRow = math.max(0, selectedRow - visibleRows + 1)

    for i, name in ipairs(picker.items) do
        local row = math.floor((i - 1) / PICKER_COLUMNS) - firstRow

        if row >= 0 and row < visibleRows then
            local column = (i - 1) % PICKER_COLUMNS

            drawPickerCell(name, 12 + column * (PICKER_CELL_WIDTH + PICKER_GAP), PICKER_TOP + row * (PICKER_CELL_HEIGHT + PICKER_GAP), i == picker.sel)
        end
    end
end

function WhatUp.Draw(w, h)
    if WhatUp.View == "status" then
        Phone.Status.Draw(w, h)
        return
    end

    if WhatUp.Picker then
        drawPicker(w, h)
    elseif WhatUp.View == "chat" then
        drawChat(w, h)
    else
        drawThreads(w, h)
    end
end

function WhatUp.Hints()
    if WhatUp.View == "status" then return Phone.Status.Hints() end

    if WhatUp.Picker then
        return { { "hint.choose", "ENTER" }, { "hint.move", "key.arrows" }, { "hint.cancel", "BACKSPACE" } }
    end

    if WhatUp.View == "chat" then
        return { { "hint.write", "ENTER" }, { "hint.attachPhoto", "A" }, { "hint.scroll", "key.upDown" }, { "hint.threads", "BACKSPACE" } }
    end

    return { { "hint.open", "ENTER" }, { "hint.move", "key.upDown" }, { "hint.deleteChat", "D" }, { "hint.statusTab", "key.right" }, { "hint.exit", "BACKSPACE" } }
end

function WhatUp.Back()
    if WhatUp.View == "status" then
        if Phone.Status.Back() then return true end

        WhatUp.View = "threads"

        return true
    end

    if WhatUp.Picker then
        WhatUp.Picker = nil

        return true
    end

    if WhatUp.View ~= "chat" then return false end

    WhatUp.View = "threads"
    Phone.ChatOpenSid = nil
    Phone.RequestThreads()

    return true
end

local function askMessage()
    local sid = Phone.ChatOpenSid

    if not sid then return end

    if not Phone.IsOnline(sid) then
        Phone.Toast("WhatUp", Phone.L("whatup.offlineToast"))
        return
    end

    Phone.AskText(Phone.L("whatup.messageTo", Phone.ChatName or ""), "", Phone.MaxMessage, function(text)
        timer.Remove(TYPING_TIMER)
        Phone.SendTyping(sid, false)

        if text == "" then return end

        if not Phone.Throttle("message", MESSAGE_SPACING) then
            Phone.Toast("WhatUp", Phone.L("common.slowDown"))
            return
        end

        Phone.SendMessage(sid, text)
        WhatUp.Scroll = 0
    end)

    local ownInput = Phone.Input

    local function stopTyping()
        timer.Remove(TYPING_TIMER)
        Phone.SendTyping(sid, false)
    end

    timer.Create(TYPING_TIMER, TYPING_PING, 0, function()
        if Phone.Input ~= ownInput or not IsValid(ownInput.panel) then
            stopTyping()
            return
        end

        if ownInput.panel:GetValue() ~= "" then Phone.SendTyping(sid, true) end
    end)
end

local function openPicker()
    local sid = Phone.ChatOpenSid

    if not sid then return end

    if not Phone.IsOnline(sid) then
        Phone.Toast("WhatUp", Phone.L("whatup.offlineToast"))
        return
    end

    WhatUp.Picker = { items = Phone.ListPhotos(), sel = 1 }
end

local function sendPicked()
    local picker = WhatUp.Picker
    local name = picker.items[picker.sel]
    local sid = Phone.ChatOpenSid

    if not name or not sid then return end

    WhatUp.Picker = nil

    Phone.AskText(Phone.L("whatup.captionOptional"), "", Phone.MaxMessage, function(text)
        if not Phone.Throttle("chatimage", IMAGE_SPACING) then
            Phone.Toast("WhatUp", Phone.L("common.slowDown"))

            return
        end

        Phone.SendImageMessage(sid, text, name)
        WhatUp.Scroll = 0
    end)
end

local function handlePickerKey(name)
    local picker = WhatUp.Picker
    local steps = { left = -1, right = 1, up = -PICKER_COLUMNS, down = PICKER_COLUMNS }

    if steps[name] then
        picker.sel = math.Clamp(picker.sel + steps[name], 1, math.max(1, #picker.items))
    end

    if name == "enter" then sendPicked() end
end

local function openSelectedThread()
    local thread = Phone.Threads[WhatUp.Sel]

    if thread then
        Phone.OpenChat(thread.sid, thread.name)
    end
end

local function handleChatKey(name)
    if name == "enter" then askMessage() end
    if name == "up" then WhatUp.Scroll = math.min(WhatUp.MaxScroll, WhatUp.Scroll + SCROLL_STEP) end
    if name == "down" then WhatUp.Scroll = math.max(0, WhatUp.Scroll - SCROLL_STEP) end
end

local function deleteSelectedThread()
    local thread = Phone.Threads[WhatUp.Sel]

    if not thread then return end

    if not Phone.Confirm("chatDelete" .. thread.sid) then
        Phone.Toast("WhatUp", Phone.L("whatup.deleteConfirm", thread.name))
        return
    end

    Phone.DeleteChat(thread.sid)
    Phone.RequestThreads()

    WhatUp.Sel = math.Clamp(WhatUp.Sel, 1, math.max(1, #Phone.Threads))
    Phone.Toast("WhatUp", Phone.L("whatup.deleted"))
end

local function openStatusTab()
    if not Phone.Status.Available() then
        Phone.Toast("WhatUp", Phone.L("status.off"))
        return
    end

    WhatUp.View = "status"
    Phone.Status.Open()
end

function WhatUp.Key(name, key)
    if WhatUp.View == "status" then
        if Phone.Status.Key(name, key) == "chats" then
            WhatUp.View = "threads"
            Phone.RequestThreads()
        end

        return
    end

    if WhatUp.Picker then
        handlePickerKey(name)

        return
    end

    if WhatUp.View == "chat" then
        if key == KEY_A then openPicker() end

        handleChatKey(name)
        return
    end

    if name == "right" then openStatusTab() return end
    if name == "enter" then openSelectedThread() end
    if key == KEY_D then deleteSelectedThread() end
    if name == "up" then WhatUp.Sel = math.max(1, WhatUp.Sel - 1) end
    if name == "down" then WhatUp.Sel = math.min(math.max(1, #Phone.Threads), WhatUp.Sel + 1) end
end

Phone.RegisterApp("whatup", WhatUp)
