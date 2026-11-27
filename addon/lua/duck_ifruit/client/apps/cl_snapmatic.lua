local Phone = DuckIFruit
local D = Phone.Draw
local Media = Phone.Media

local HEADER_HEIGHT = 96
local PAGE_HEIGHT = 704
local PREFETCH_AHEAD = 3
local SCROLL_SPEED = 10
local NEAR_END = 3
local BURST_SECONDS = 0.7
local LIKE_SPACING = 0.45
local COMMENT_SPACING = 2.2
local POP_SECONDS = 0.3
local COMMENTS_SHOWN = 4
local COMMENT_AVATAR = 16

local PICKER_COLUMNS = 3
local PICKER_CELL_WIDTH, PICKER_CELL_HEIGHT, PICKER_GAP = 120, 160, 8

local THEME = {
    bg = Color(10, 10, 13),
    card = Color(24, 24, 30),
    text = Color(240, 240, 244),
    muted = Color(140, 140, 152),
    accent = Color(255, 90, 140),
    like = Color(237, 73, 86),
    heartEmpty = Color(235, 235, 240),
}

local TABS = {
    { name = "snap.tabFeed", kind = "photo" },
    { name = "snap.tabReels", kind = "reel" },
    { name = "snap.tabVideos", kind = "video" },
}

local Snap = {
    Name = "Snapmatic",
    Order = 4,
    Tab = 1,
    Index = { photo = 1, reel = 1 },
    Scroll = { photo = 0, reel = 0 },
    ShowComments = false,
    Picker = nil,
    VideoIdx = 1,
    Html = nil,
}

local burst = {}
local pop = {}
local playStart = {}

local function currentKind()
    return TABS[Snap.Tab].kind
end

local function textWidth(font, text)
    surface.SetFont(font)

    return (surface.GetTextSize(text))
end

local function drawAvatar(key, x, y, radius, name, backdrop)
    Phone.Avatars.Draw(key, x, y, radius, name, backdrop or THEME.bg)
end

local function drawImage(material, rect, alpha)
    surface.SetMaterial(material)
    surface.SetDrawColor(255, 255, 255, alpha)
    surface.DrawTexturedRect(rect.x, rect.y, rect.w, rect.h)
    draw.NoTexture()
end

local function drawLoading(rect, fraction)
    local barWidth = 120
    local x = rect.x + (rect.w - barWidth) / 2
    local y = rect.y + rect.h / 2

    D.Rect(x, y, barWidth, 4, Color(255, 255, 255, 40))

    if fraction > 0 then
        D.Rect(x, y, barWidth * fraction, 4, THEME.accent)
        return
    end

    local sweep = (RealTime() * 1.5) % 1

    D.Rect(x + (barWidth - 30) * sweep, y, 30, 4, THEME.accent)
end

local function hasLiked(post)
    return table.HasValue(post.likes or {}, Phone.MySid())
end

local function toggleLikeLocally(post)
    local mine = Phone.MySid()

    post.likes = post.likes or {}

    if hasLiked(post) then
        table.RemoveByValue(post.likes, mine)
    else
        post.likes[#post.likes + 1] = mine
        burst[post.id] = RealTime()
    end

    pop[post.id] = RealTime()
end

local function drawBurst(post, rect)
    local started = burst[post.id]

    if not started then return end

    local progress = (RealTime() - started) / BURST_SECONDS

    if progress >= 1 then
        burst[post.id] = nil
        return
    end

    local scale = math.min(1, progress * 4)
    local size = 40 + 90 * (1 - (1 - scale) ^ 2)
    local alpha = progress < 0.6 and 255 or 255 * (1 - (progress - 0.6) / 0.4)

    D.Heart(rect.x + rect.w / 2, rect.y + rect.h / 2, size, ColorAlpha(color_white, alpha))
end

local function drawAuthor(post, top)
    drawAvatar(post.sid, 46, top + 32, 20, post.name)
    D.Text(post.name, "IFruit_15B", 76, top + 12, THEME.text)
    D.Text(D.TimeAgo(post.time), "IFruit_11", 76, top + 36, THEME.muted)
end

local function popScale(post)
    local started = pop[post.id]

    if not started then return 1 end

    local progress = (RealTime() - started) / POP_SECONDS

    if progress >= 1 then
        pop[post.id] = nil
        return 1
    end

    return 1 + 0.4 * math.sin(progress * math.pi)
end

local function drawLikeHeart(post, cx, cy)
    local size = 24 * popScale(post)

    if hasLiked(post) then
        D.Heart(cx, cy, size, THEME.like)
    else
        D.HeartOutline(cx, cy, size, 3, THEME.heartEmpty, THEME.bg)
    end
end

local function drawActions(post, y, w)
    drawLikeHeart(post, 40, y + 14)
    D.Text(tostring(#(post.likes or {})), "IFruit_15B", 62, y + 4, THEME.text)
    D.Text(Phone.L("snap.commentCount", #(post.comments or {})), "IFruit_13", w - 24, y + 6, THEME.muted, TEXT_ALIGN_RIGHT)
end

local function drawCaption(post, y, w, maxLines)
    local lines = D.Wrap(post.caption or "", "IFruit_15", w - 56)

    for i = 1, math.min(maxLines, #lines) do
        D.Text(lines[i], "IFruit_15", 28, y + (i - 1) * 24, THEME.text)
    end
end

local function drawComments(post, rect)
    local comments = post.comments or {}
    local top = rect.y + rect.h * 0.35

    D.Round(rect.x, top, rect.w, rect.h * 0.65, 16, Color(10, 10, 13, 235))
    D.Text(Phone.L("snap.comments"), "IFruit_15B", rect.x + 16, top + 12, THEME.text)

    local y = top + 46
    local back = Color(10, 10, 13)

    for i = math.max(1, #comments - COMMENTS_SHOWN + 1), #comments do
        local comment = comments[i]
        local lines = D.Wrap(comment.text, "IFruit_13", rect.w - 36 - COMMENT_AVATAR * 2)
        local textX = rect.x + 16 + COMMENT_AVATAR * 2 + 10

        drawAvatar(comment.sid, rect.x + 16 + COMMENT_AVATAR, y + COMMENT_AVATAR, COMMENT_AVATAR, comment.name, back)
        D.Text(comment.name, "IFruit_13", textX, y, THEME.accent)
        D.Text(lines[1] or "", "IFruit_13", textX, y + 18, THEME.text)

        if lines[2] then
            D.Text(lines[2], "IFruit_13", textX, y + 34, THEME.text)
        end

        y = y + 60
    end

    if #comments == 0 then
        D.Text(Phone.L("snap.noComments"), "IFruit_13", rect.x + 16, y, THEME.muted)
    end
end

local function drawPhotoItem(post, top, w, focused)
    local rect = { x = 20, y = top + 66, w = 360, h = 480 }

    drawAuthor(post, top)
    D.Rect(rect.x, rect.y, rect.w, rect.h, THEME.card)

    local thumb = Media.Get(post.id, Media.Variant.Thumb, focused and 12 or 5)

    if thumb then drawImage(thumb, rect, 255) end

    local full, entry = Media.Get(post.id, Media.Variant.Full, focused and 10 or 3)

    if full then
        drawImage(full, rect, Media.Fade(entry))
    else
        drawLoading(rect, Media.Progress(entry))
    end

    drawBurst(post, rect)

    if focused and Snap.ShowComments then drawComments(post, rect) end

    drawActions(post, top + 556, w)
    drawCaption(post, top + 596, w, 3)
end

local function reelFrameUV(post)
    local layout = Media.Reel
    local frames = math.max(1, post.frames or 1)
    local fps = post.fps or layout.Fps
    local started = playStart[post.id] or RealTime()

    local index = math.floor((RealTime() - started) * fps) % frames
    local column = index % layout.Columns
    local row = math.floor(index / layout.Columns)

    local u0 = column * layout.CellWidth / layout.AtlasWidth
    local v0 = row * layout.CellHeight / layout.AtlasHeight

    return u0, v0, u0 + layout.CellWidth / layout.AtlasWidth, v0 + layout.CellHeight / layout.AtlasHeight
end

local function drawReelPlayback(post, rect, focused)
    local atlas, entry = Media.Get(post.id, Media.Variant.Full, focused and 11 or 4)

    if not atlas then
        drawLoading(rect, Media.Progress(entry))
        return
    end

    if focused and not playStart[post.id] then
        playStart[post.id] = RealTime()
    end

    local u0, v0, u1, v1 = reelFrameUV(post)

    surface.SetMaterial(atlas)
    surface.SetDrawColor(255, 255, 255, focused and Media.Fade(entry) or 255)
    surface.DrawTexturedRectUV(rect.x, rect.y, rect.w, rect.h, u0, v0, u1, v1)
    draw.NoTexture()

    if not focused then return end

    local duration = math.max(1, post.frames or 1) / (post.fps or Media.Reel.Fps)
    local progress = ((RealTime() - playStart[post.id]) % duration) / duration

    D.Rect(rect.x, rect.y + rect.h - 4, rect.w * progress, 4, THEME.accent)
end

local function drawReelItem(post, top, w, focused)
    local rect = { x = 40, y = top + 62, w = 320, h = 560 }

    drawAuthor(post, top - 4)
    D.Rect(rect.x, rect.y, rect.w, rect.h, THEME.card)

    local poster = Media.Get(post.id, Media.Variant.Thumb, focused and 12 or 6)

    if poster then drawImage(poster, rect, 255) end

    drawReelPlayback(post, rect, focused)
    drawBurst(post, rect)

    if focused and Snap.ShowComments then drawComments(post, rect) end

    drawActions(post, top + 630, w)
    drawCaption(post, top + 664, w, 1)
end

local function prefetchAhead(kind, index)
    local feed = Phone.Feeds[kind]

    for offset = 1, PREFETCH_AHEAD do
        local post = feed.posts[index + offset]

        if post then
            Media.Prefetch(post.id, Media.Variant.Thumb, 9 - offset)

            if offset == 1 then
                Media.Prefetch(post.id, Media.Variant.Full, 8)
            end
        end
    end

    local previous = feed.posts[index - 1]

    if previous then
        Media.Prefetch(previous.id, Media.Variant.Thumb, 2)
    end

    if index >= #feed.posts - NEAR_END then
        Phone.Feed.RequestNext(kind)
    end
end

local function drawEmpty(kind, w)
    local feed = Phone.Feeds[kind]

    if feed.loading or not feed.loaded then
        D.Text(Phone.L("common.loading"), "IFruit_18B", w / 2, 360, THEME.muted, TEXT_ALIGN_CENTER)
        return
    end

    local hintKey = kind == "reel" and "snap.emptyHintReel" or "snap.emptyHintPhoto"

    D.Text(Phone.L("snap.empty"), "IFruit_18B", w / 2, 340, THEME.text, TEXT_ALIGN_CENTER)
    D.Text(Phone.L(hintKey), "IFruit_13", w / 2, 380, THEME.muted, TEXT_ALIGN_CENTER)
end

local function drawPager(kind, w, h)
    local posts = Phone.Feeds[kind].posts

    if #posts == 0 then
        drawEmpty(kind, w)
        return
    end

    local index = math.Clamp(Snap.Index[kind], 1, #posts)
    local scroll = Snap.Scroll[kind]

    Snap.Index[kind] = index
    scroll = scroll + (index - 1 - scroll) * math.min(1, FrameTime() * SCROLL_SPEED)
    Snap.Scroll[kind] = scroll

    local drawItem = kind == "reel" and drawReelItem or drawPhotoItem
    local first = math.max(1, math.floor(scroll))
    local last = math.min(#posts, math.ceil(scroll) + 2)

    for i = first, last do
        local top = HEADER_HEIGHT + (i - 1 - scroll) * PAGE_HEIGHT

        if top < h and top + PAGE_HEIGHT > HEADER_HEIGHT then
            drawItem(posts[i], top, w, i == index)
        end
    end

    prefetchAhead(kind, index)
end

local function drawVideoSurface(rect)
    D.Rect(rect.x, rect.y, rect.w, rect.h, Color(0, 0, 0))

    local html = Snap.Html

    if not IsValid(html) then
        D.Text(Phone.L("snap.pressPlay"), "IFruit_15B", rect.x + rect.w / 2, rect.y + rect.h / 2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        return
    end

    html:UpdateHTMLTexture()

    local material = html:GetHTMLMaterial()

    if not material then return end

    surface.SetMaterial(material)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawTexturedRectUV(rect.x, rect.y, rect.w, rect.h, 0, 0, html:GetWide() / material:Width(), html:GetTall() / material:Height())
    draw.NoTexture()
end

local function drawVideos(w)
    local video = Phone.Videos[Snap.VideoIdx]

    if not video then
        D.Text(Phone.L("snap.noVideo"), "IFruit_18B", w / 2, 360, THEME.text, TEXT_ALIGN_CENTER)
        D.Text(Phone.L("snap.noVideoHint"), "IFruit_13", w / 2, 396, THEME.muted, TEXT_ALIGN_CENTER)

        return
    end

    D.Text(video.title, "IFruit_18B", 28, HEADER_HEIGHT + 20, THEME.text)
    drawVideoSurface({ x = 20, y = HEADER_HEIGHT + 60, w = w - 40, h = 540 })
    D.Text(Snap.VideoIdx .. " / " .. #Phone.Videos, "IFruit_13", w / 2, HEADER_HEIGHT + 620, THEME.muted, TEXT_ALIGN_CENTER)
end

local function pickerItems(kind)
    if kind == "reel" then return Phone.Reel.List() end

    return Phone.ListPhotos()
end

local function pickerMaterial(kind, name)
    local thumbPath = kind == "reel" and Phone.Reel.ThumbPath(name) or Phone.PhotoThumbPath(name)

    if file.Exists(thumbPath, "DATA") then
        return Phone.LocalMaterial(thumbPath)
    end

    if kind == "photo" then return Phone.GetPhotoMat(name) end
end

local function drawPickerCell(kind, name, x, y, selected)
    D.Rect(x, y, PICKER_CELL_WIDTH, PICKER_CELL_HEIGHT, THEME.card)

    local material = pickerMaterial(kind, name)

    if material then
        drawImage(material, { x = x, y = y, w = PICKER_CELL_WIDTH, h = PICKER_CELL_HEIGHT }, 255)
    end

    if selected then
        surface.SetDrawColor(THEME.accent)
        surface.DrawOutlinedRect(x, y, PICKER_CELL_WIDTH, PICKER_CELL_HEIGHT, 4)
    end
end

local function drawPicker(w, h)
    local picker = Snap.Picker
    local title = Phone.L(picker.kind == "reel" and "snap.pickReel" or "snap.pickPhoto")

    D.Rect(0, 0, w, h, THEME.bg)
    D.Text(title, "IFruit_18B", w / 2, HEADER_HEIGHT + 20, THEME.text, TEXT_ALIGN_CENTER)

    if #picker.items == 0 then
        D.Text(Phone.L("snap.nothingRecorded"), "IFruit_15", w / 2, 360, THEME.muted, TEXT_ALIGN_CENTER)
        return
    end

    local top = HEADER_HEIGHT + 60
    local visibleRows = math.floor((h - top) / (PICKER_CELL_HEIGHT + PICKER_GAP))
    local selectedRow = math.floor((picker.sel - 1) / PICKER_COLUMNS)
    local firstRow = math.max(0, selectedRow - visibleRows + 1)

    for i, name in ipairs(picker.items) do
        local row = math.floor((i - 1) / PICKER_COLUMNS) - firstRow
        local column = (i - 1) % PICKER_COLUMNS

        if row >= 0 and row < visibleRows then
            local x = 12 + column * (PICKER_CELL_WIDTH + PICKER_GAP)
            local y = top + row * (PICKER_CELL_HEIGHT + PICKER_GAP)

            drawPickerCell(picker.kind, name, x, y, i == picker.sel)
        end
    end
end

local function drawHeader(w)
    D.VGradient(0, 0, w, HEADER_HEIGHT, Color(150, 70, 230), Color(255, 90, 140), 12)
    D.Text("Snapmatic", "IFruit_22B", 20, 50, color_white)

    local gap, total = 16, 0

    for _, tab in ipairs(TABS) do
        total = total + textWidth("IFruit_15B", Phone.Tr(tab.name)) + gap
    end

    local x = w - 14 - total + gap

    for i, tab in ipairs(TABS) do
        local width = textWidth("IFruit_15B", Phone.Tr(tab.name))

        D.Text(Phone.Tr(tab.name), "IFruit_15B", x, 60, i == Snap.Tab and color_white or Color(255, 255, 255, 150))

        if i == Snap.Tab then
            D.Rect(x, 84, width, 3, color_white)
        end

        x = x + width + gap
    end

    local progress = Media.Upload.Progress()

    if progress then
        D.Rect(0, HEADER_HEIGHT - 4, w * progress, 4, color_white)
    end
end

function Snap.Open()
    Snap.ShowComments = false
    Snap.Picker = nil

    for _, kind in ipairs({ "photo", "reel" }) do
        local feed = Phone.Feeds[kind]

        if not feed.loaded and not feed.loading then
            Phone.Feed.Refresh(kind)
        end
    end

    Phone.RequestVideos()
end

local function closeVideo()
    if IsValid(Snap.Html) then
        Snap.Html:Remove()
    end

    Snap.Html = nil
end

function Snap.Close()
    closeVideo()
end

function Snap.Draw(w, h)
    D.Rect(0, 0, w, h, THEME.bg)

    if Snap.Picker then
        drawPicker(w, h)
    elseif currentKind() == "video" then
        drawVideos(w)
    else
        drawPager(currentKind(), w, h)
    end

    drawHeader(w)
end

function Snap.Hints()
    if Snap.Picker then
        return { { "hint.choose", "ENTER" }, { "hint.move", "key.arrows" }, { "hint.cancel", "BACKSPACE" } }
    end

    local kind = currentKind()

    if kind == "video" then
        return { { "hint.play", "ENTER" }, { "hint.next", "key.upDown" }, { "hint.tab", "key.leftRight" } }
    end

    return {
        { "hint.like", "ENTER" },
        { "hint.comment", "C" },
        { "hint.viewComments", "V" },
        { "hint.post", "P" },
        { "hint.deletePost", "D" },
        { "hint.next", "key.upDown" },
        { "hint.tab", "key.leftRight" },
    }
end

function Snap.Back()
    if Snap.Picker then
        Snap.Picker = nil

        return true
    end

    if Snap.ShowComments then
        Snap.ShowComments = false
        return true
    end

    return false
end

local function currentPost()
    local kind = currentKind()

    return Phone.Feeds[kind] and Phone.Feeds[kind].posts[Snap.Index[kind]]
end

local function askComment()
    local post = currentPost()

    if not post then return end

    Phone.AskText(Phone.L("snap.yourComment"), "", 120, function(text)
        if text == "" then return end

        if Phone.Throttle("comment", COMMENT_SPACING) then
            Phone.SendComment(post.id, text)
        else
            Phone.Toast("Snapmatic", Phone.L("common.slowDown"))
        end
    end)
end

local function likeCurrent()
    local post = currentPost()

    if not post then return end
    if not Phone.Throttle("like", LIKE_SPACING) then return end

    toggleLikeLocally(post)
    Phone.SendLike(post.id)
end

local DELETE_ARM_SECONDS = 3

local function deleteCurrent()
    local post = currentPost()

    if not post or post.sid ~= Phone.PlayerKey(LocalPlayer()) then
        if post then Phone.Toast("Snapmatic", Phone.L("snap.notYours")) end
        return
    end

    if Snap.DeleteArmed ~= post.id or RealTime() > (Snap.DeleteUntil or 0) then
        Snap.DeleteArmed = post.id
        Snap.DeleteUntil = RealTime() + DELETE_ARM_SECONDS
        Phone.Toast("Snapmatic", Phone.L("snap.deleteConfirm"))
        return
    end

    Snap.DeleteArmed = nil
    Phone.SendDeletePost(post.id)
    Phone.Toast("Snapmatic", Phone.L("snap.deleted"))
end

local function moveIndex(kind, step)
    local posts = Phone.Feeds[kind].posts

    Snap.Index[kind] = math.Clamp(Snap.Index[kind] + step, 1, math.max(1, #posts))
    Snap.ShowComments = false
end

local function switchTab(step)
    Snap.Tab = math.Clamp(Snap.Tab + step, 1, #TABS)
    Snap.ShowComments = false

    closeVideo()
end

local function startVideo(video)
    closeVideo()

    local html = vgui.Create("DHTML")

    html:SetSize(360, 540)
    html:SetPos(ScrW() + 10, 0)
    html:SetPaintedManually(true)
    html:SetHTML('<html><body style="margin:0;background:#000"><video src="' .. video.url .. '" autoplay loop style="width:100%;height:100%;object-fit:cover"></video></body></html>')

    Snap.Html = html
end

local function stepVideo(step)
    Snap.VideoIdx = math.Clamp(Snap.VideoIdx + step, 1, math.max(1, #Phone.Videos))

    closeVideo()
end

local function handleVideoKey(name)
    if name == "up" then stepVideo(-1) end
    if name == "down" then stepVideo(1) end

    if name == "enter" and Phone.Videos[Snap.VideoIdx] then
        startVideo(Phone.Videos[Snap.VideoIdx])
    end
end

local function openPicker(kind)
    Snap.Picker = { kind = kind, items = pickerItems(kind), sel = 1 }
end

local function postSelected()
    local picker = Snap.Picker
    local name = picker.items[picker.sel]

    if not name then return end

    local kind = picker.kind

    Snap.Picker = nil

    Phone.AskText(Phone.L("snap.caption"), "", Phone.MaxCaption, function(text)
        if kind == "reel" then
            Phone.PostReel(name, text)
        else
            Phone.PostPhoto(name, text)
        end
    end)
end

local function handlePickerKey(name)
    local picker = Snap.Picker
    local steps = { left = -1, right = 1, up = -PICKER_COLUMNS, down = PICKER_COLUMNS }

    if steps[name] then
        picker.sel = math.Clamp(picker.sel + steps[name], 1, math.max(1, #picker.items))
    end

    if name == "enter" then postSelected() end
end

function Snap.Key(name, key)
    if Snap.Picker then
        handlePickerKey(name)

        return
    end

    if name == "left" then switchTab(-1) end
    if name == "right" then switchTab(1) end

    local kind = currentKind()

    if kind == "video" then
        handleVideoKey(name)
        return
    end

    if name == "up" then moveIndex(kind, -1) end
    if name == "down" then moveIndex(kind, 1) end
    if name == "enter" then likeCurrent() end

    if key == KEY_C then askComment() end
    if key == KEY_V then Snap.ShowComments = not Snap.ShowComments end
    if key == KEY_P then openPicker(kind) end
    if key == KEY_D then deleteCurrent() end
end

Phone.RegisterApp("snapmatic", Snap)
