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
