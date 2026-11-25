local Phone = DuckIFruit
local Hold = Phone.Hold
local D = Phone.Draw

local TARGET_WIDTH, TARGET_HEIGHT = 256, 512
local SLOT_COUNT = 4
local LOGICAL_SCALE = 0.5
local QR_SIDE = 340

local slots = {}

for index = 1, SLOT_COUNT do
    local target = GetRenderTarget("IFruitQR" .. index, TARGET_WIDTH, TARGET_HEIGHT)

    slots[index] = {
        target = target,
        material = CreateMaterial("IFruitQRScreen" .. index, "UnlitGeneric", {
            ["$basetexture"] = target:GetName(),
            ["$color"] = "[0.86 0.86 0.86]",
        }),
        payload = nil,
        rendered = false,
        lastUsed = 0,
    }
end

local function findSlot(payload)
    for _, slot in ipairs(slots) do
        if slot.payload == payload then return slot end
    end
end

local function leastRecentSlot()
    local oldest = slots[1]

    for _, slot in ipairs(slots) do
        if slot.lastUsed < oldest.lastUsed then
            oldest = slot
        end
    end

    return oldest
end

---@param payload string text encoded in the QR
---@return IMaterial|nil material nil until the first render finished
function Hold.QRScreenMaterial(payload)
    local slot = findSlot(payload)

    if not slot then
        slot = leastRecentSlot()
        slot.payload = payload
        slot.rendered = false
    end

    slot.lastUsed = CurTime()

    return slot.rendered and slot.material or nil
end

---@param payload string
---@return table|nil theme { top, bottom, accent } colors, optional
local function themeFor(payload)
    if isfunction(Phone.QRScreenTheme) then return Phone.QRScreenTheme(payload) end
end

local function drawContents(payload)
    local qr = Phone.QR.Encode(payload)
    local theme = themeFor(payload) or {}

    D.VGradient(0, 0, Phone.W, Phone.H, theme.top or Color(24, 20, 44), theme.bottom or Color(8, 8, 18), 40)

    if isfunction(Phone.QRScreenHeader) then
        Phone.QRScreenHeader(payload, theme)
    end

    if qr then
        D.QR(qr, (Phone.W - QR_SIDE) / 2, 250, QR_SIDE)
    end
end

local function renderSlot(slot)
    render.PushRenderTarget(slot.target)
    render.Clear(10, 10, 20, 255, true, true)
    cam.Start2D()

    local matrix = Matrix()

    matrix:Scale(Vector(LOGICAL_SCALE, LOGICAL_SCALE, 1))
    cam.PushModelMatrix(matrix)

    local ok, err = pcall(drawContents, slot.payload)

    cam.PopModelMatrix()
    cam.End2D()
    render.PopRenderTarget()

    slot.rendered = true

    if not ok then
        Phone:Error("failed to draw the QR on the phone: " .. tostring(err))
    end
end

hook.Add("PreRender", "DuckIFruit.RenderQRScreens", function()
    for _, slot in ipairs(slots) do
        if slot.payload and not slot.rendered then
            renderSlot(slot)
        end
    end
end)
