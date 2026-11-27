local Phone = DuckIFruit

Phone.Text = Phone.Text or {}

local Text = Phone.Text

local NAME_LIMIT = 32

local INVISIBLE = {
    "\226\128\139", "\226\128\140", "\226\128\141", "\226\128\142", "\226\128\143",
    "\226\128\170", "\226\128\171", "\226\128\172", "\226\128\173", "\226\128\174",
    "\226\129\166", "\226\129\167", "\226\129\168", "\226\129\169", "\239\187\191",
}

local function validUtf8(text)
    if utf8.len(text) then return text end

    local out = {}
    local position = 1

    while position <= #text do
        local ok, length = pcall(utf8.len, text, position, position)

        if ok and length then
            local nextPosition = utf8.offset(text, 2, position)

            out[#out + 1] = string.sub(text, position, (nextPosition or #text + 1) - 1)
            position = nextPosition or #text + 1
        else
            position = position + 1
        end
    end

    return table.concat(out)
end

---@param text any
---@param maxChars number characters to keep, never cuts inside a letter
---@return string
function Text.Truncate(text, maxChars)
    text = tostring(text or "")

    local cut = utf8.offset(text, maxChars + 1)

    if not cut then return text end

    return string.sub(text, 1, cut - 1)
end

---@param text any
---@param maxChars number|nil
---@return string text that is valid UTF-8 with no control, direction or zero width characters
function Text.Sanitize(text, maxChars)
    text = validUtf8(string.gsub(tostring(text or ""), "%c", " "))

    for _, invisible in ipairs(INVISIBLE) do
        text = string.gsub(text, invisible, "")
    end

    if maxChars then text = Text.Truncate(text, maxChars) end

    return string.Trim(text)
end

---@param ply Player
---@return string name safe to store, send and draw
function Phone.Nick(ply)
    local name = Text.Sanitize(ply:Nick(), NAME_LIMIT)

    return name ~= "" and name or "?"
end
