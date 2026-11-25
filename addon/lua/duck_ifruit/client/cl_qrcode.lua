local Phone = DuckIFruit

Phone.QR = Phone.QR or {}

local QR = Phone.QR

local bxor, band, lshift, rshift = bit.bxor, bit.band, bit.lshift, bit.rshift

local GF_PRIMITIVE = 0x11D
local MAX_VERSION = 6

local expTable, logTable = {}, {}

do
    local value = 1

    for i = 0, 254 do
        expTable[i] = value
        logTable[value] = i

        value = lshift(value, 1)

        if value >= 256 then
            value = bxor(value, GF_PRIMITIVE)
        end
    end

    for i = 255, 511 do
        expTable[i] = expTable[i - 255]
    end
end

local function gfMultiply(a, b)
    if a == 0 or b == 0 then return 0 end

    return expTable[logTable[a] + logTable[b]]
end

local function generatorPolynomial(degree)
    local poly = { 1 }

    for i = 0, degree - 1 do
        local nextPoly = {}

        for j = 1, #poly + 1 do
            nextPoly[j] = 0
        end

        for j = 1, #poly do
            nextPoly[j] = bxor(nextPoly[j], poly[j])
            nextPoly[j + 1] = bxor(nextPoly[j + 1], gfMultiply(poly[j], expTable[i]))
        end

        poly = nextPoly
    end

    return poly
end

local function reedSolomon(data, ecCount)
    local generator = generatorPolynomial(ecCount)
    local remainder = {}

    for i = 1, ecCount do
        remainder[i] = 0
    end

    for _, byte in ipairs(data) do
        local factor = bxor(byte, remainder[1])

        table.remove(remainder, 1)
        remainder[ecCount] = 0

        for i = 1, ecCount do
            remainder[i] = bxor(remainder[i], gfMultiply(generator[i + 1], factor))
        end
    end

    return remainder
end

--[[ error correction level M, versions 1 to 6 ]]
local VERSIONS = {
    [1] = { total = 26, ec = 10, blocks = { { 1, 16 } }, align = {} },
    [2] = { total = 44, ec = 16, blocks = { { 1, 28 } }, align = { 6, 18 } },
    [3] = { total = 70, ec = 26, blocks = { { 1, 44 } }, align = { 6, 22 } },
    [4] = { total = 100, ec = 18, blocks = { { 2, 32 } }, align = { 6, 26 } },
    [5] = { total = 134, ec = 24, blocks = { { 2, 43 } }, align = { 6, 30 } },
    [6] = { total = 172, ec = 16, blocks = { { 4, 27 } }, align = { 6, 34 } },
}

local FORMAT_ECC_M = 0

local function dataCodewordCount(info)
    local count = 0

    for _, group in ipairs(info.blocks) do
        count = count + group[1] * group[2]
    end

    return count
end

local function chooseVersion(byteCount)
    for version = 1, MAX_VERSION do
        local capacityBits = dataCodewordCount(VERSIONS[version]) * 8

        if 4 + 8 + byteCount * 8 <= capacityBits then
            return version
        end
    end
end

local function textToBytes(text)
    local bytes = {}

    for i = 1, #text do
        bytes[i] = string.byte(text, i)
    end

    return bytes
end

local function buildDataCodewords(bytes, info)
    local bits = {}

    local function put(value, count)
        for i = count - 1, 0, -1 do
            bits[#bits + 1] = band(rshift(value, i), 1)
        end
    end

    put(4, 4)
    put(#bytes, 8)

    for _, byte in ipairs(bytes) do
        put(byte, 8)
    end

    local capacity = dataCodewordCount(info) * 8

    for _ = 1, math.min(4, capacity - #bits) do
        bits[#bits + 1] = 0
    end

    while #bits % 8 ~= 0 do
        bits[#bits + 1] = 0
    end

    local codewords = {}

    for i = 1, #bits, 8 do
        local value = 0

        for j = 0, 7 do
            value = value * 2 + bits[i + j]
        end

        codewords[#codewords + 1] = value
    end

    local padIndex = 0

    while #codewords < capacity / 8 do
        codewords[#codewords + 1] = (padIndex % 2 == 0) and 0xEC or 0x11
        padIndex = padIndex + 1
    end

    return codewords
end

local function splitBlocks(codewords, info)
    local blocks = {}
    local position = 1

    for _, group in ipairs(info.blocks) do
        for _ = 1, group[1] do
            local data = {}

            for i = 1, group[2] do
                data[i] = codewords[position]
                position = position + 1
            end

            blocks[#blocks + 1] = { data = data, ecc = reedSolomon(data, info.ec) }
        end
    end

    return blocks
end

local function interleave(blocks, info)
    local result = {}
    local longest = 0

    for _, block in ipairs(blocks) do
        longest = math.max(longest, #block.data)
    end

    for i = 1, longest do
        for _, block in ipairs(blocks) do
            if block.data[i] then
                result[#result + 1] = block.data[i]
            end
        end
    end

    for i = 1, info.ec do
        for _, block in ipairs(blocks) do
            result[#result + 1] = block.ecc[i]
        end
    end

    return result
end

local function newGrid(size, value)
    local grid = {}

    for y = 0, size - 1 do
        grid[y] = {}

        for x = 0, size - 1 do
            grid[y][x] = value
        end
    end

    return grid
end

local function getBit(value, index)
    return band(rshift(value, index), 1)
end

local Builder = {}

Builder.__index = Builder

local function newBuilder(version)
    local size = 17 + 4 * version

    return setmetatable({
        version = version,
        size = size,
        modules = newGrid(size, 0),
        reserved = newGrid(size, false),
    }, Builder)
end

function Builder:setFunction(x, y, dark)
    self.modules[y][x] = dark and 1 or 0
    self.reserved[y][x] = true
end

function Builder:drawFinder(centerX, centerY)
    for dy = -4, 4 do
        for dx = -4, 4 do
            local distance = math.max(math.abs(dx), math.abs(dy))
            local x, y = centerX + dx, centerY + dy

            if x >= 0 and x < self.size and y >= 0 and y < self.size then
                self:setFunction(x, y, distance ~= 2 and distance ~= 4)
            end
        end
    end
end

function Builder:drawAlignment(centerX, centerY)
    for dy = -2, 2 do
        for dx = -2, 2 do
            self:setFunction(centerX + dx, centerY + dy, math.max(math.abs(dx), math.abs(dy)) ~= 1)
        end
    end
end

function Builder:drawFormatBits(mask)
    local data = lshift(FORMAT_ECC_M, 3) + mask
    local remainder = data

    for _ = 0, 9 do
        remainder = bxor(lshift(remainder, 1), rshift(remainder, 9) * 0x537)
    end

    local bits = bxor(lshift(data, 10) + remainder, 0x5412)
    local size = self.size

    for i = 0, 5 do
        self:setFunction(8, i, getBit(bits, i) == 1)
    end

    self:setFunction(8, 7, getBit(bits, 6) == 1)
    self:setFunction(8, 8, getBit(bits, 7) == 1)
    self:setFunction(7, 8, getBit(bits, 8) == 1)

    for i = 9, 14 do
        self:setFunction(14 - i, 8, getBit(bits, i) == 1)
    end

    for i = 0, 7 do
        self:setFunction(size - 1 - i, 8, getBit(bits, i) == 1)
    end

    for i = 8, 14 do
        self:setFunction(8, size - 15 + i, getBit(bits, i) == 1)
    end

    self:setFunction(8, size - 8, true)
end

function Builder:drawFunctionPatterns(info)
    local size = self.size

    for i = 0, size - 1 do
        self:setFunction(6, i, i % 2 == 0)
        self:setFunction(i, 6, i % 2 == 0)
    end

    self:drawFinder(3, 3)
    self:drawFinder(size - 4, 3)
    self:drawFinder(3, size - 4)

    local positions = info.align
    local last = #positions

    for i = 1, last do
        for j = 1, last do
            local skip = (i == 1 and j == 1) or (i == 1 and j == last) or (i == last and j == 1)

            if not skip then
                self:drawAlignment(positions[i], positions[j])
            end
        end
    end

    self:drawFormatBits(0)
end

function Builder:drawCodewords(data)
    local size = self.size
    local bitIndex = 0
    local totalBits = #data * 8
    local right = size - 1

    while right >= 1 do
        if right == 6 then
            right = 5
        end

        for vertical = 0, size - 1 do
            for j = 0, 1 do
                local x = right - j
                local upward = band(right + 1, 2) == 0
                local y = upward and (size - 1 - vertical) or vertical

                if not self.reserved[y][x] and bitIndex < totalBits then
                    local byte = data[rshift(bitIndex, 3) + 1]

                    self.modules[y][x] = getBit(byte, 7 - band(bitIndex, 7))
                    bitIndex = bitIndex + 1
                end
            end
        end

        right = right - 2
    end
end

local function maskApplies(mask, x, y)
    if mask == 0 then return (x + y) % 2 == 0 end
    if mask == 1 then return y % 2 == 0 end
    if mask == 2 then return x % 3 == 0 end
    if mask == 3 then return (x + y) % 3 == 0 end
    if mask == 4 then return (math.floor(x / 3) + math.floor(y / 2)) % 2 == 0 end
    if mask == 5 then return (x * y) % 2 + (x * y) % 3 == 0 end
    if mask == 6 then return ((x * y) % 2 + (x * y) % 3) % 2 == 0 end

    return ((x + y) % 2 + (x * y) % 3) % 2 == 0
end

function Builder:applyMask(mask)
    for y = 0, self.size - 1 do
        for x = 0, self.size - 1 do
            if not self.reserved[y][x] and maskApplies(mask, x, y) then
                self.modules[y][x] = 1 - self.modules[y][x]
            end
        end
    end
end

local FINDER_LIKE_A = { 1, 0, 1, 1, 1, 0, 1, 0, 0, 0, 0 }
local FINDER_LIKE_B = { 0, 0, 0, 0, 1, 0, 1, 1, 1, 0, 1 }

local function runPenalty(line, size)
    local penalty = 0
    local runLength = 1

    for i = 2, size do
        if line[i] == line[i - 1] then
            runLength = runLength + 1
        else
            if runLength >= 5 then penalty = penalty + 3 + (runLength - 5) end

            runLength = 1
        end
    end

    if runLength >= 5 then penalty = penalty + 3 + (runLength - 5) end

    return penalty
end

local function windowMatches(line, start, pattern)
    for i = 1, 11 do
        if line[start + i - 1] ~= pattern[i] then return false end
    end

    return true
end

local function finderPenalty(line, size)
    local penalty = 0

    for start = 1, size - 10 do
        if windowMatches(line, start, FINDER_LIKE_A) or windowMatches(line, start, FINDER_LIKE_B) then
            penalty = penalty + 40
        end
    end

    return penalty
end

function Builder:penalty()
    local size = self.size
    local total = 0
    local dark = 0

    for y = 0, size - 1 do
        local row, column = {}, {}

        for i = 0, size - 1 do
            row[i + 1] = self.modules[y][i]
            column[i + 1] = self.modules[i][y]
            dark = dark + self.modules[y][i]
        end

        total = total + runPenalty(row, size) + runPenalty(column, size)
        total = total + finderPenalty(row, size) + finderPenalty(column, size)
    end

    for y = 0, size - 2 do
        for x = 0, size - 2 do
            local color = self.modules[y][x]

            if color == self.modules[y][x + 1]
                and color == self.modules[y + 1][x]
                and color == self.modules[y + 1][x + 1] then
                total = total + 3
            end
        end
    end

    local cells = size * size
    local steps = math.ceil(math.abs(dark * 20 - cells * 10) / cells) - 1

    return total + math.max(steps, 0) * 10
end

local function copyGrid(grid, size)
    local copy = {}

    for y = 0, size - 1 do
        copy[y] = {}

        for x = 0, size - 1 do
            copy[y][x] = grid[y][x]
        end
    end

    return copy
end

function Builder:chooseBestMask()
    local bestMask, bestPenalty = 0, math.huge

    for mask = 0, 7 do
        self:applyMask(mask)
        self:drawFormatBits(mask)

        local penalty = self:penalty()

        if penalty < bestPenalty then
            bestMask, bestPenalty = mask, penalty
        end

        self:applyMask(mask)
    end

    return bestMask
end

---@param text string
---@return table|nil result { size, version, modules }, with modules[y][x] as 0 or 1 (0 based)
---@return string|nil err
function QR.Encode(text)
    if not isstring(text) or text == "" then
        return nil, "texto vazio"
    end

    local bytes = textToBytes(text)
    local version = chooseVersion(#bytes)

    if not version then
        return nil, "texto grande demais"
    end

    local info = VERSIONS[version]
    local codewords = buildDataCodewords(bytes, info)
    local final = interleave(splitBlocks(codewords, info), info)

    local builder = newBuilder(version)

    builder:drawFunctionPatterns(info)
    builder:drawCodewords(final)

    local mask = builder:chooseBestMask()

    builder:applyMask(mask)
    builder:drawFormatBits(mask)

    return {
        size = builder.size,
        version = version,
        mask = mask,
        modules = copyGrid(builder.modules, builder.size),
    }
end
