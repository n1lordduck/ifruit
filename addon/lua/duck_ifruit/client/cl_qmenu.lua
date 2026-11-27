local Phone = DuckIFruit
local L = Phone.L

local CATEGORY = "iFruit"
local TAB = "Utilities"

local DEFAULT_CVARS = {
    "ifruit_flat", "ifruit_ignoreforce", "ifruit_key", "ifruit_wallpaper", "ifruit_brightness", "ifruit_uifps", "ifruit_callopenmic", "ifruit_mapplayers", "ifruit_keepphotos", "ifruit_keepreels", "ifruit_callvideofps", "ifruit_ear", "ifruit_posture", "ifruit_size", "ifruit_gripstyle",
    "ifruit_gripangle", "ifruit_gripcurl", "ifruit_camdist", "ifruit_camyaw", "ifruit_campitch",
    "ifruit_orbitspeed", "ifruit_preload", "ifruit_roll", "ifruit_tilt", "ifruit_modelyaw",
}

local SLIDERS = {
    phone = {
        { "qmenu.wallpaper", "ifruit_wallpaper", 1, 4, 0 },
        { "qmenu.brightness", "ifruit_brightness", 0.3, 1, 2 },
        { "qmenu.uifps", "ifruit_uifps", 0, 120, 0 },
        { "qmenu.callVideoFps", "ifruit_callvideofps", 5, 30, 0 },
    },
    camera = {
        { "qmenu.posture", "ifruit_posture", -20, 45, 0 },
        { "qmenu.camDistance", "ifruit_camdist", 10, 40, 0 },
        { "qmenu.camYaw", "ifruit_camyaw", -75, 90, 0 },
        { "qmenu.camPitch", "ifruit_campitch", 0, 45, 0 },
        { "qmenu.orbitSpeed", "ifruit_orbitspeed", 0.1, 1, 2 },
    },
    hand = {
        { "qmenu.phoneSize", "ifruit_size", 0.008, 0.014, 4 },
        { "qmenu.gripAngle", "ifruit_gripangle", -20, 45, 0 },
        { "qmenu.gripCurl", "ifruit_gripcurl", 0, 1.5, 2 },
        { "qmenu.roll", "ifruit_roll", -45, 45, 0 },
        { "qmenu.tilt", "ifruit_tilt", -10, 35, 0 },
        { "qmenu.modelYaw", "ifruit_modelyaw", -180, 180, 0 },
    },
}

local rebuilders = {}

local function addHeader(form, key)
    local label = form:Help(L(key))

    label:SetTextColor(Color(90, 90, 100))
end

local function addSliders(form, list)
    for _, def in ipairs(list) do
        form:NumSlider(L(def[1]), def[2], def[3], def[4], def[5])
    end
end

local function addLanguageChooser(form)
    local combo = vgui.Create("DComboBox")
    local current = Phone.LanguageChoice()

    combo:SetSortItems(false)
    combo:AddChoice(L("qmenu.langAuto"), Phone.Lang.AUTO, current == Phone.Lang.AUTO)

    for _, code in ipairs(Phone.Lang.Codes) do
        combo:AddChoice(Phone.Lang.Names[code], code, Phone.Lang.Normalize(current) == code and current ~= Phone.Lang.AUTO)
    end

    combo.OnSelect = function(_, _, _, code)
        Phone.SetLanguage(code)
    end

    form:AddItem(combo)
end

local function addKeyBinder(form)
    local binder = vgui.Create("DBinder")

    binder:SetTall(30)
    binder:SetValue(Phone.PhoneKeyCode())

    binder.OnChange = function(_, code)
        RunConsoleCommand("ifruit_key", tostring(code))
    end

    form:AddItem(binder)
end

local function resetPreferences()
    for _, name in ipairs(DEFAULT_CVARS) do
        local cvar = GetConVar(name)

        if cvar then RunConsoleCommand(name, cvar:GetDefault()) end
    end

    Phone.Toast("iFruit", L("qmenu.resetDone"))
end

local function newForm(parent, titleKey)
    local form = vgui.Create("DForm")

    form:SetLabel(L(titleKey))
    form:SetExpanded(true)
    form:Dock(TOP)
    form:DockMargin(8, 8, 8, 0)
    parent:AddItem(form)

    return form
end

local function buildPreferences(panel)
    panel:Clear()

    local mode = newForm(panel, "qmenu.modeTitle")

    mode:CheckBox(L("qmenu.forceNoMatter"), "ifruit_ignoreforce")
    mode:CheckBox(L("qmenu.flat"), "ifruit_flat")
    addHeader(mode, "qmenu.flatHelp")

    local language = newForm(panel, "qmenu.languageTitle")

    addHeader(language, "qmenu.languageHelp")
    addLanguageChooser(language)

    local phone = newForm(panel, "qmenu.phoneTitle")

    addHeader(phone, "qmenu.keyHelp")
    addKeyBinder(phone)
    addHeader(phone, "qmenu.wallpaperHelp")
    addSliders(phone, SLIDERS.phone)
    phone:CheckBox(L("qmenu.preload"), "ifruit_preload")
    phone:CheckBox(L("qmenu.callMic"), "ifruit_callopenmic")

    local camera = newForm(panel, "qmenu.cameraTitle")

    addHeader(camera, "qmenu.cameraHelp")
    addSliders(camera, SLIDERS.camera)

    local hand = newForm(panel, "qmenu.handTitle")

    addHeader(hand, "qmenu.handHelp")
    hand:CheckBox(L("qmenu.wrapGrip"), "ifruit_gripstyle")
    addSliders(hand, SLIDERS.hand)

    local actions = newForm(panel, "qmenu.moreTitle")
    local reset = actions:Button(L("qmenu.reset"))

    reset.DoClick = resetPreferences
end

local function operatorPanelAvailable()
    return concommand.GetTable()["ifruit_adminpanel"] ~= nil
end

local function buildServer(panel)
    panel:Clear()

    local form = newForm(panel, "qmenu.serverTitle")

    addHeader(form, "qmenu.serverHelp")

    if not operatorPanelAvailable() then
        addHeader(form, "qmenu.serverMissing")
        return
    end

    if not LocalPlayer():IsSuperAdmin() then
        addHeader(form, "qmenu.serverDenied")
        return
    end

    local open = form:Button(L("qmenu.openPanel"))

    open.DoClick = function() RunConsoleCommand("ifruit_adminpanel") end

    addHeader(form, "qmenu.serverFooter")
end

local function register(id, titleKey, builder)
    spawnmenu.AddToolMenuOption(TAB, CATEGORY, id, L(titleKey), "", "", function(panel)
        rebuilders[id] = function() builder(panel) end
        builder(panel)
    end)
end

hook.Add("PopulateToolMenu", "DuckIFruit.QMenu", function()
    register("ifruit_preferences", "qmenu.prefsPage", buildPreferences)
    register("ifruit_server", "qmenu.serverPage", buildServer)
end)

hook.Add("DuckIFruitLanguageChanged", "DuckIFruit.QMenuRefresh", function()
    for _, rebuild in pairs(rebuilders) do
        local ok = pcall(rebuild)

        if not ok then Phone:Debug("failed to rebuild the Q menu page") end
    end
end)
