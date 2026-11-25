local Phone = DuckIFruit

local VIGNETTE_ALPHA = 150

local function effectStrength()
    local strength = Phone.Ease()

    if strength < 0.01 or Phone.InCameraView() then return 0 end

    return strength
end

hook.Add("RenderScreenspaceEffects", "DuckIFruit.ColorGrade", function()
    local strength = effectStrength()

    if strength == 0 then return end

    DrawColorModify({
        ["$pp_colour_addr"] = 0.01 * strength,
        ["$pp_colour_addg"] = 0,
        ["$pp_colour_addb"] = 0.02 * strength,
        ["$pp_colour_brightness"] = -0.06 * strength,
        ["$pp_colour_contrast"] = 1 + 0.08 * strength,
        ["$pp_colour_colour"] = 1 + 0.12 * strength,
        ["$pp_colour_mulr"] = 0,
        ["$pp_colour_mulg"] = 0,
        ["$pp_colour_mulb"] = 0,
    })
end)

hook.Add("HUDPaintBackground", "DuckIFruit.Vignette", function()
    local strength = effectStrength()

    if strength == 0 then return end

    local width, height = ScrW(), ScrH()

    surface.SetMaterial(Material("gui/gradient"))
    surface.SetDrawColor(0, 0, 0, VIGNETTE_ALPHA * strength)
    surface.DrawTexturedRect(0, 0, width * 0.35, height)
    surface.DrawTexturedRectUV(width * 0.65, 0, width * 0.35, height, 1, 0, 0, 1)

    draw.NoTexture()
end)
