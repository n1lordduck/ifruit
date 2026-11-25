local Phone = DuckIFruit
local Hold = Phone.Hold

local MODEL_PATH = "models/duck_ifruit/phone.mdl"
local MODEL_SCALE = 0.0085
local SHOW_AFTER = 0.35

local THICKNESS = 54
local SCREEN_UV = 400 / 512
local OUTLINE_STEPS = 8

local uiTextureName = GetRenderTarget("IFruitUI", 512, 1024):GetName()

local function whiteMaterial(name, extra)
    local params = {
        ["$basetexture"] = "vgui/white",
        ["$vertexcolor"] = 1,
        ["$vertexalpha"] = 1,
        ["$nocull"] = 1,
    }

    for key, value in pairs(extra or {}) do
        params[key] = value
    end

    return CreateMaterial(name, "UnlitGeneric", params)
end

local solidMaterial = whiteMaterial("IFruitSolid")
local detailMaterial = whiteMaterial("IFruitDetail", { ["$decal"] = 1 })

local meshScreenMaterial = CreateMaterial("IFruitScreen3D", "UnlitGeneric", {
    ["$basetexture"] = uiTextureName,
    ["$vertexcolor"] = 1,
    ["$vertexalpha"] = 1,
    ["$nocull"] = 1,
    ["$decal"] = 1,
    ["$color"] = "[0.74 0.74 0.74]",
})

local modelScreenMaterial = CreateMaterial("IFruitScreenModel", "UnlitGeneric", {
    ["$basetexture"] = uiTextureName,
    ["$color"] = "[0.74 0.74 0.74]",
})

local otherScreenMaterial = CreateMaterial("IFruitScreenOther", "UnlitGeneric", {
    ["$basetexture"] = "vgui/white",
    ["$color"] = "[0.2 0.12 0.45]",
})

local modelChecked, modelExists
local phoneEntity
local meshes

---@return boolean
function Phone.ModelAvailable()
    if not modelChecked then
        modelExists = file.Exists(MODEL_PATH, "GAME")
        modelChecked = true
    end

    return modelExists
end

local function getPhoneEntity()
    if IsValid(phoneEntity) then return phoneEntity end

    phoneEntity = ClientsideModel(MODEL_PATH, RENDERGROUP_OPAQUE)

    if not IsValid(phoneEntity) then return nil end

    phoneEntity:SetNoDraw(true)

    return phoneEntity
end

local function screenMaterialIndex(entity)
    for index, name in ipairs(entity:GetMaterials()) do
        if string.find(name, "phone_screen", 1, true) then
            return index - 1
        end
    end
end

local function screenMaterialFor(ply)
    if ply == LocalPlayer() then return modelScreenMaterial end

    local payload = ply:GetNWString("IFruitQR")

    if payload ~= "" and Hold.IsPresenting(ply) then
        local material = Hold.QRScreenMaterial(payload)

        if material then return material end
    end

    return otherScreenMaterial
end

local function drawModel(ply, frame)
    if not Phone.ModelAvailable() then return false end

    local entity = getPhoneEntity()

    if not entity then return false end

    local angles = frame.n:AngleEx(frame.u)
    local extraYaw = GetConVar("ifruit_modelyaw"):GetFloat()

    if extraYaw ~= 0 then
        angles:RotateAroundAxis(angles:Up(), extraYaw)
    end

    entity:SetModelScale(GetConVar("ifruit_size"):GetFloat() * Hold.PhoneScale(ply) / MODEL_SCALE, 0)
    entity:SetPos(frame.P)
    entity:SetAngles(angles)
    entity:SetupBones()

    local screenIndex = screenMaterialIndex(entity)
    local screenMaterial = screenMaterialFor(ply)

    if screenIndex then
        render.MaterialOverrideByIndex(screenIndex, screenMaterial)
    end

    entity:DrawModel()

    if screenIndex then
        render.MaterialOverrideByIndex()
    end

    return true
end

local function roundedOutline(width, height, radius)
    local points = {}

    local corners = {
        { width / 2 - radius, height / 2 - radius, 0 },
        { -width / 2 + radius, height / 2 - radius, 90 },
        { -width / 2 + radius, -height / 2 + radius, 180 },
        { width / 2 - radius, -height / 2 + radius, 270 },
    }

    for _, corner in ipairs(corners) do
        for step = 0, OUTLINE_STEPS do
            local angle = math.rad(corner[3] + 90 * step / OUTLINE_STEPS)

            points[#points + 1] = {
                y = corner[1] + math.cos(angle) * radius,
                z = corner[2] + math.sin(angle) * radius,
            }
        end
    end

    return points
end

local function vertex(x, y, z, u, v, color)
    mesh.Position(Vector(x, y, z))
    mesh.TexCoord(0, u, v)
    mesh.Color(color.r, color.g, color.b, color.a or 255)
    mesh.AdvanceVertex()
end

local function buildBodyMesh()
    local outline = roundedOutline(Phone.W + 40, Phone.H + 60, 64)
    local count = #outline
    local body = Mesh()

    local frontColor = Color(236, 238, 242)
    local sideColor = Color(158, 162, 172)
    local backColor = Color(120, 124, 134)
    local half = THICKNESS / 2

    mesh.Begin(body, MATERIAL_TRIANGLES, count * 4)

    for i = 1, count do
        local a, b = outline[i], outline[i % count + 1]

        vertex(half, a.y, a.z, 0, 0, frontColor)
        vertex(half, b.y, b.z, 0, 0, frontColor)
        vertex(half, 0, 0, 0, 0, frontColor)

        vertex(-half, a.y, a.z, 0, 0, backColor)
        vertex(-half, b.y, b.z, 0, 0, backColor)
        vertex(-half, 0, 0, 0, 0, backColor)

        vertex(half, a.y, a.z, 0, 0, sideColor)
        vertex(-half, a.y, a.z, 0, 0, sideColor)
        vertex(-half, b.y, b.z, 0, 0, sideColor)

        vertex(half, a.y, a.z, 0, 0, sideColor)
        vertex(-half, b.y, b.z, 0, 0, sideColor)
        vertex(half, b.y, b.z, 0, 0, sideColor)
    end

    mesh.End()

    return body
end

local function screenUV(y, z)
    local u = (y + Phone.W / 2) / Phone.W * SCREEN_UV
    local v = (1 - (z + Phone.H / 2) / Phone.H) * SCREEN_UV

    return u, v
end

local function buildScreenMesh(useTexture)
    local screen = Mesh()
    local x = THICKNESS / 2 + 22
    local halfWidth, halfHeight = Phone.W / 2, Phone.H / 2

    local corners = {
        { -halfWidth, halfHeight }, { halfWidth, halfHeight }, { halfWidth, -halfHeight },
        { -halfWidth, halfHeight }, { halfWidth, -halfHeight }, { -halfWidth, -halfHeight },
    }

    mesh.Begin(screen, MATERIAL_TRIANGLES, 2)

    for _, corner in ipairs(corners) do
        local u, v = screenUV(corner[1], corner[2])
        local mix = 1 - (corner[2] + halfHeight) / Phone.H
        local color = color_white

        if not useTexture then
            color = Color(Lerp(mix, 10, 255), Lerp(mix, 14, 130), Lerp(mix, 48, 140))
        end

        vertex(x, corner[1], corner[2], useTexture and u or 0, useTexture and v or 0, color)
    end

    mesh.End()

    return screen
end

local function addQuad(x, y0, y1, z0, z1, color)
    vertex(x, y0, z1, 0, 0, color)
    vertex(x, y1, z1, 0, 0, color)
    vertex(x, y1, z0, 0, 0, color)

    vertex(x, y0, z1, 0, 0, color)
    vertex(x, y1, z0, 0, 0, color)
    vertex(x, y0, z0, 0, 0, color)
end

local function buildDetailMesh()
    local details = Mesh()
    local x = THICKNESS / 2 + 12
    local top = Phone.H / 2 + 22
    local bottom = -Phone.H / 2 - 20

    mesh.Begin(details, MATERIAL_TRIANGLES, 6)

    addQuad(x, -50, 50, top - 4, top + 4, Color(60, 62, 70))
    addQuad(x, 64, 76, top - 6, top + 6, Color(40, 42, 50))
    addQuad(x, -28, 28, bottom - 5, bottom + 5, Color(190, 194, 202))

    mesh.End()

    return details
end

local function ensureMeshes()
    if meshes then return meshes end

    meshes = {
        body = buildBodyMesh(),
        screen = buildScreenMesh(true),
        screenOther = buildScreenMesh(false),
        details = buildDetailMesh(),
    }

    return meshes
end

local function meshMatrix(ply, frame)
    local scale = GetConVar("ifruit_size"):GetFloat() * Hold.PhoneScale(ply)
    local matrix = Matrix()

    matrix:Translate(frame.P)
    matrix:Rotate(frame.n:AngleEx(frame.u))
    matrix:Scale(Vector(scale, scale, scale))

    return matrix
end

local function drawMesh(ply, frame)
    local set = ensureMeshes()

    cam.PushModelMatrix(meshMatrix(ply, frame))

    render.SetMaterial(solidMaterial)
    set.body:Draw()

    render.SetMaterial(detailMaterial)
    set.details:Draw()

    if ply == LocalPlayer() then
        render.SetMaterial(meshScreenMaterial)
        set.screen:Draw()
    else
        render.SetMaterial(detailMaterial)
        set.screenOther:Draw()
    end

    cam.PopModelMatrix()
end

hook.Add("PostPlayerDraw", "DuckIFruit.DrawPhone", function(ply)
    if (ply.IFruitArm or 0) < SHOW_AFTER or not ply:Alive() then return end
    if Hold.IsSelfie(ply) then return end

    local frame = Hold.FrameFor(ply)

    if not drawModel(ply, frame) then
        drawMesh(ply, frame)
    end
end)
