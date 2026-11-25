local Phone = DuckIFruit

Phone.Media = Phone.Media or {}

local Media = Phone.Media

Media.ChunkSize = 40000

Media.Variant = {
    Thumb = 1,
    Full = 2,
}

Media.Limits = {
    photo = {
        full = 60000,
        thumb = 9000,
        maxWidth = 720,
        maxHeight = 960,
        thumbMaxWidth = 200,
        thumbMaxHeight = 280,
    },

    reel = {
        full = 450000,
        thumb = 12000,
        maxWidth = 1024,
        maxHeight = 2048,
        thumbMaxWidth = 200,
        thumbMaxHeight = 360,
    },
}

Media.Reel = {
    Columns = 8,
    CellWidth = 128,
    CellHeight = 224,
    AtlasWidth = 1024,
    AtlasHeight = 2048,
    MaxFrames = 48,
    MinFrames = 8,
    Fps = 8,
}

Media.PhotoThumb = { width = 96, height = 128 }
Media.ReelThumb = { width = 96, height = 168 }

local JPEG_MARKER_START = 0xC0
local JPEG_MARKER_END = 0xCF

local function isFrameMarker(marker)
    if marker < JPEG_MARKER_START or marker > JPEG_MARKER_END then return false end

    return marker ~= 0xC4 and marker ~= 0xC8 and marker ~= 0xCC
end

local function isStandaloneMarker(marker)
    return marker == 0xD8 or marker == 0x01 or (marker >= 0xD0 and marker <= 0xD7)
end

---@param data string
---@return boolean
function Media.IsJpeg(data)
    return isstring(data) and string.sub(data, 1, 3) == "\255\216\255"
end

---@param data string
---@return number|nil width
---@return number|nil height
function Media.JpegSize(data)
    if not Media.IsJpeg(data) then return nil end

    local position = 3
    local length = #data

    while position + 8 < length do
        if string.byte(data, position) ~= 0xFF then return nil end

        local marker = string.byte(data, position + 1)

        if marker == 0xFF then
            position = position + 1
        elseif isFrameMarker(marker) then
            local h1, h2, w1, w2 = string.byte(data, position + 5, position + 8)

            return w1 * 256 + w2, h1 * 256 + h2
        elseif isStandaloneMarker(marker) then
            position = position + 2
        else
            local l1, l2 = string.byte(data, position + 2, position + 3)

            position = position + 2 + l1 * 256 + l2
        end
    end

    return nil
end

---@param data string
---@param size number|nil
---@return string[]
function Media.SplitChunks(data, size)
    size = size or Media.ChunkSize

    local chunks = {}

    for start = 1, #data, size do
        chunks[#chunks + 1] = string.sub(data, start, start + size - 1)
    end

    return chunks
end

---@param kind string
---@param variant number
---@return string
function Media.FileName(id, variant)
    return id .. "_" .. variant .. ".jpg"
end
