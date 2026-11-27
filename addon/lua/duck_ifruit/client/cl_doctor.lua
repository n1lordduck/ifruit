local Phone = DuckIFruit

local function report(text)
    Phone:Print("doctor: " .. text)
end

local function yesNo(value)
    return value and "yes" or "no"
end

local function loadReport()
    report(string.format("version %s, API %s, ready: %s", tostring(Phone.Version), tostring(Phone.APIVersion), yesNo(Phone.IsReady)))
    report(string.format("apps registered: %d", table.Count(Phone.Apps or {})))

    local errors = Phone.LoadErrors or {}

    report(#errors == 0 and "files that failed to load: none" or "files that failed to load:")

    for _, message in ipairs(errors) do
        report("  " .. message)
    end
end

local function keyReport()
    local convar = GetConVar("ifruit_key")
    local code = Phone.PhoneKeyCode()
    local hooks = hook.GetTable().Think

    report(string.format("phone key: ifruit_key = %q, code %d (%s)", convar:GetString(), code, tostring(input.GetKeyName(code))))
    report("key hook registered: " .. yesNo(hooks and hooks["DuckIFruit.Keys"] ~= nil))
end

local function focusName()
    local focus = vgui.GetKeyboardFocus()

    if not IsValid(focus) then return "none" end

    return focus:GetClassName() .. " (" .. tostring(focus:GetName()) .. ")"
end

local function stateReport()
    local ply = LocalPlayer()

    report(string.format("alive: %s, in vehicle: %s, observer mode: %d", yesNo(ply:Alive()), yesNo(ply:InVehicle()), ply:GetObserverMode()))
    report("locked by the server: " .. yesNo(ply:GetNWBool("IFruitLocked")))
    report("blocked by another addon (DuckIFruitCanOpen): " .. yesNo(hook.Run("DuckIFruitCanOpen", ply) == false))
    report(string.format("typing in chat: %s, keyboard focus: %s", yesNo(ply:IsTyping()), focusName()))
    report(string.format("game menu or console open: %s (yes is normal while you run this command from the console)", yesNo(gui.IsGameUIVisible())))
    report(string.format("can open right now: %s, open: %s", yesNo(Phone.CanOpen()), yesNo(Phone.IsOpen)))
end

concommand.Add("ifruit_doctor", function()
    loadReport()
    keyReport()
    stateReport()
end, nil, "Prints what could stop the iFruit phone from opening. Paste the output when reporting a bug")

local TIPS_WAIT = 0.4

local function component(a, b, vector)
    return (a.x - b.x) * vector.x + (a.y - b.y) * vector.y + (a.z - b.z) * vector.z
end

local function reportPhonePlacement(ply, frame)
    local Hold = Phone.Hold
    local anchor = Hold.Anchor(ply)
    local forward, right, up = Hold.YawFrame(ply)
    local source = ply.IFruitAnchorBone and "head bone" or "eyes"

    report(string.format("hand: phone is %.1f in front, %.1f to the right and %.1f up from the %s, ifruit_hold = %q",
        component(frame.P, anchor, forward), component(frame.P, anchor, right), component(frame.P, anchor, up), source,
        GetConVar("ifruit_hold"):GetString()))
end

local function printTips(ply)
    local tips = ply.IFruitTips

    if not tips then
        report("hand: no data, hold the phone with the wrap grip and try again")
        return
    end

    local frame = ply.IFruitFrame
    local ratio = Phone.Hold.HandRatio(ply)

    report(string.format("hand: model %s, hand ratio %.2f, grip style %d, curl %.2f", ply:GetModel(), ratio, GetConVar("ifruit_gripstyle"):GetInt(), GetConVar("ifruit_gripcurl"):GetFloat()))
    report(string.format("hand: phone size %.4f, big hands: %s", GetConVar("ifruit_size"):GetFloat(), yesNo(Phone.Hold.HasBigHands(ply))))
    report(string.format("hand: pushed back %.0f px to keep the fingers behind the screen", Phone.Hold.ExtraBehind(ply)))
    if frame then reportPhonePlacement(ply, frame) end

    report(frame and "hand: joints and tips in phone pixels, x right, y up, z toward you (screen is 400 x 800)" or "hand: no frame")

    for _, row in ipairs(tips) do
        report(string.format("  %-12s x %7.0f  y %7.0f  z %7.0f  %s", row.name, row.x, row.y, row.z, row.overlaps and "OVER THE SCREEN" or "ok"))
    end
end

concommand.Add("ifruit_handinfo", function()
    local ply = LocalPlayer()

    if not Phone.IsOpen then
        report("hand: open the phone first, then run ifruit_handinfo again")
        return
    end

    ply.IFruitTips = nil
    Phone.Hold.CaptureTips = true

    timer.Simple(TIPS_WAIT, function() printTips(ply) end)
end, nil, "Prints where your fingertips are relative to the phone, to help fix hands that clip. Open the phone first")
