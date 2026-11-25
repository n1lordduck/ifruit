local Phone = DuckIFruit
local Hold = Phone.Hold

local CAMERA_FOV = 56
local ZOOM_FOV = 44

function Phone.CamView(ply, pos, ang, fov)
    local app = Phone.Current

    if app and app.ViewOverride then
        return app.ViewOverride(ply, pos, ang, fov)
    end

    local strength = Phone.Ease()
    local frame = Hold.FrameFor(ply)
    local goal, pivot = Hold.OrbitCamera(ply, frame)

    Phone.CamPos = goal

    local look = (pivot - goal):Angle()

    look = Angle(look.p, look.y, 0)

    return LerpVector(strength, pos, goal),
        LerpAngle(strength, ang, look),
        Lerp(strength, fov, Lerp(Hold.Zoom or 0, CAMERA_FOV, ZOOM_FOV))
end

hook.Add("CalcView", "DuckIFruit.CalcView", function(ply, pos, ang, fov)
    if Phone.Ease() < 0.001 then
        Hold.ResetCamera()

        return
    end

    local app = Phone.Current

    if Phone.FlatActive and not (app and app.ViewOverride) then
        Hold.ResetCamera()
        return
    end

    local origin, angles, newFov = Phone.CamView(ply, pos, ang, fov)
    local showSelf = not (app and app.ViewOverride) or app.Selfie == true

    return {
        origin = origin,
        angles = angles,
        fov = newFov,
        drawviewer = showSelf,
    }
end)

hook.Add("CreateMove", "DuckIFruit.LockView", function(cmd)
    local app = Phone.Current
    local freeLook = app and app.FreeLook

    if isfunction(freeLook) then freeLook = freeLook() end

    local locked = Phone.IsOpen and not freeLook and not Phone.FlatActive

    if not locked then
        Phone.LockAng = nil
        return
    end

    Phone.LockAng = Phone.LockAng or cmd:GetViewAngles()

    if not Phone.Input and Hold.OrbitActive() then
        local degreesPerUnit = GetConVar("m_yaw"):GetFloat()
            * GetConVar("sensitivity"):GetFloat()
            * GetConVar("ifruit_orbitspeed"):GetFloat()

        Hold.AddOrbit(-cmd:GetMouseX() * degreesPerUnit, cmd:GetMouseY() * degreesPerUnit)
    end

    cmd:SetViewAngles(Phone.LockAng)
    cmd:SetMouseX(0)
    cmd:SetMouseY(0)
end)

hook.Add("ShouldDrawLocalPlayer", "DuckIFruit.DrawLocalPlayer", function()
    if Phone.ScanRender then return false end
    if Phone.SelfieRender then return true end
    if Phone.Anim <= 0.01 then return end

    local app = Phone.Current

    if Phone.FlatActive and not (app and app.ViewOverride) then return end

    if app and app.ViewOverride then
        return app.Selfie == true
    end

    return true
end)

hook.Add("HUDShouldDraw", "DuckIFruit.HideHud", function(name)
    if Phone.Shooting then return false end

    if Phone.Anim > 0.05 and name == "CHudCrosshair" then
        return false
    end
end)

hook.Add("PreDrawViewModel", "DuckIFruit.HideViewModel", function()
    if Phone.Anim > 0.05 then return true end
end)

hook.Add("PreDrawPlayerHands", "DuckIFruit.HideHands", function()
    if Phone.Anim > 0.05 then return true end
end)
