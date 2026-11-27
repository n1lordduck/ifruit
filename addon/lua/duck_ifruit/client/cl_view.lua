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

local function appMouseConsumed(app, cmd)
    if not app or not app.MouseMove or Phone.Input then return false end

    return Phone.CallApp(app, "MouseMove", cmd:GetMouseX(), cmd:GetMouseY()) == true
end

local POSTURE_SPEED = 6

local postureConVar

local function straighten(angles)
    postureConVar = postureConVar or GetConVar("ifruit_posture")

    local blend = 1 - math.exp(-FrameTime() * POSTURE_SPEED)
    local pitch = angles.p + (postureConVar:GetFloat() - angles.p) * blend

    return Angle(pitch, angles.y, 0)
end

local function freezeView(cmd, upright)
    Phone.LockAng = Phone.LockAng or cmd:GetViewAngles()

    if upright then Phone.LockAng = straighten(Phone.LockAng) end

    cmd:SetViewAngles(Phone.LockAng)
    cmd:SetMouseX(0)
    cmd:SetMouseY(0)
end

local function orbitWithMouse(cmd)
    local degreesPerUnit = GetConVar("m_yaw"):GetFloat()
        * GetConVar("sensitivity"):GetFloat()
        * GetConVar("ifruit_orbitspeed"):GetFloat()

    Hold.AddOrbit(-cmd:GetMouseX() * degreesPerUnit, cmd:GetMouseY() * degreesPerUnit)
end

hook.Add("CreateMove", "DuckIFruit.LockView", function(cmd)
    local app = Phone.Current
    local freeLook = app and app.FreeLook

    if isfunction(freeLook) then freeLook = freeLook() end

    local locked = Phone.IsOpen and not freeLook and not Phone.FlatActive

    if not locked then
        local consumed = Phone.IsOpen and appMouseConsumed(app, cmd)

        if consumed then
            freezeView(cmd)
        else
            Phone.LockAng = nil
        end

        return
    end

    Phone.LockAng = Phone.LockAng or cmd:GetViewAngles()

    if not appMouseConsumed(app, cmd) and not Phone.Input and Hold.OrbitActive() then
        orbitWithMouse(cmd)
    end

    freezeView(cmd, true)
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
