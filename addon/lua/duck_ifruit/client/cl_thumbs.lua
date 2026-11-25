local Phone = DuckIFruit

Phone.Thumbs = Phone.Thumbs or {}

local Thumbs = Phone.Thumbs

local TARGET_WIDTH, TARGET_HEIGHT = 256, 512
local MAX_ATTEMPTS = 50
local RETRY_DELAY = 0.1
local DEFAULT_QUALITY = 45

local queue = {}

local function thumbTarget()
    return GetRenderTarget("IFruitThumb", TARGET_WIDTH, TARGET_HEIGHT)
end

---@param request table { source, dest, width, height, uv, quality, callback }
function Thumbs.Make(request)
    request.attempts = 0
    queue[#queue + 1] = request
end

local function finish(request, ok)
    if request.callback then
        request.callback(ok)
    end
end

local function drawThumb(request, material)
    local uv = request.uv or { 0, 0, 1, 1 }

    render.PushRenderTarget(thumbTarget())
    render.Clear(0, 0, 0, 255, true, true)
    cam.Start2D()

    surface.SetMaterial(material)
    surface.SetDrawColor(255, 255, 255, 255)
    surface.DrawTexturedRectUV(0, 0, request.width, request.height, uv[1], uv[2], uv[3], uv[4])

    cam.End2D()

    local data = render.Capture({
        format = "jpeg",
        quality = request.quality or DEFAULT_QUALITY,
        x = 0,
        y = 0,
        w = request.width,
        h = request.height,
    })

    render.PopRenderTarget()

    return data
end

local function process(request)
    if request.retryAt and RealTime() < request.retryAt then
        queue[#queue + 1] = request

        return
    end

    local material = Material("../data/" .. request.source, "smooth noclamp")

    if not material or material:IsError() then
        request.attempts = request.attempts + 1
        request.retryAt = RealTime() + RETRY_DELAY

        if request.attempts < MAX_ATTEMPTS then
            queue[#queue + 1] = request
        else
            finish(request, false)
        end

        return
    end

    local data = drawThumb(request, material)

    if not data or #data < 100 then
        finish(request, false)
        return
    end

    file.Write(request.dest, data)
    finish(request, true)
end

hook.Add("PostRender", "DuckIFruit.MakeThumbs", function()
    local request = table.remove(queue, 1)

    if request then
        process(request)
    end
end)
