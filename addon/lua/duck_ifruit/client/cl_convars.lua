local definitions = {
    { "ifruit_key", tostring(KEY_N), "Key that opens the phone (key code)" },
    { "ifruit_wallpaper", "1", "Wallpaper (1 to 3 built in, 4 gallery photo)" },
    { "ifruit_wallpaperphoto", "", "Gallery photo used as the wallpaper" },
    { "ifruit_brightness", "0.7", "Screen brightness (0.3 to 1)" },
    { "ifruit_uifps", "30", "Most times per second the phone screen is redrawn (0 redraws every frame)" },
    { "ifruit_prefsversion", "0", "Preferences version, used to migrate new defaults (do not edit)" },
    { "ifruit_flat", "0", "Use the simple 2D phone instead of the 3D one (0 or 1)" },
    { "ifruit_ignoreforce", "0", "Your 2D or 3D choice wins even if the server forces 2D (0 or 1)" },
    { "ifruit_preload", "1", "Download Snapmatic reels and photos in the background after joining (0 or 1)" },
    { "ifruit_preloaddelay", "3", "Seconds to wait after joining before downloading starts" },

    { "ifruit_camlight", "0", "Camera light for photos in the dark (0 off, 1 soft, 2 bright)" },
    { "ifruit_dnd", "0", "Do not disturb: notifications are kept but make no sound and show no pop-up (0 or 1)" },
    { "ifruit_silent", "0", "Silent: no ring and no notification sound (0 or 1)" },
    { "ifruit_airplane", "0", "Airplane mode: no calls and no WhatUp messages (0 or 1)" },
    { "ifruit_buckalerts", "1", "Show a pop-up and a notification when your BuckMe balance changes (0 or 1)" },
    { "ifruit_readreceipts", "1", "Tell people when you read their WhatUp messages and when you are typing (0 or 1)" },
    { "ifruit_lockwallpaper", "0", "Lock screen wallpaper (0 same as home, 1 to 3 built in, 4 gallery photo)" },
    { "ifruit_lockphoto", "", "Gallery photo used on the lock screen" },
    { "ifruit_ringtone", "1", "Ringtone (number in the Settings list)" },
    { "ifruit_gweatherpromo", "0", "Set to 1 once the GWeather tip in the Weather app has been shown (do not edit)" },
    { "ifruit_statusaudience", "0", "Who sees your next status (0 everyone, 1 friends, 2 close friends)" },
    { "ifruit_statuscolor", "1", "Background color of your next text status (1 to 8)" },
    { "ifruit_lockmode", "none", "Lock screen: none, swipe, pin or pattern" },
    { "ifruit_lockcode", "", "Hash of the lock code (do not edit)" },
    { "ifruit_lockgrace", "10", "Seconds the phone stays unlocked after being put away (0 locks every time)" },

    { "ifruit_mapplayers", "1", "Show other players on the Maps app (0 or 1)" },
    { "ifruit_keepphotos", "0", "Keep only this many of your newest photos, older ones are deleted automatically (0 keeps all)" },
    { "ifruit_keepreels", "0", "Keep only this many of your newest reels, older ones are deleted automatically (0 keeps all)" },

    { "ifruit_callopenmic", "1", "Open the microphone automatically during calls (0 or 1)" },
    { "ifruit_callvideofps", "15", "Frames per second of the video call view" },
    { "ifruit_ear", "0 6.5 -1", "Phone position at the ear during a call: forward side height" },

    { "ifruit_size", "0.0105", "Phone size (units per pixel)" },
    { "ifruit_hold", "10 2.5 -15", "Phone position: forward side height" },
    { "ifruit_selfie", "28 9 -2", "Phone position in selfie: forward side height" },
    { "ifruit_present", "22 4 0", "Phone position when showing a QR: forward side height" },
    { "ifruit_handgrip", "4 2", "Old grip (style 0): wrist to phone center, up back" },
    { "ifruit_gripstyle", "1", "Grip: 1 fingers wrapped around the edge, 0 open hand behind" },
    { "ifruit_gripangle", "15", "Finger upward angle in degrees (grip 1)" },
    { "ifruit_gripcurl", "1", "How much the fingers curl (0 to 1.5)" },
    { "ifruit_posture", "10", "Head pitch in degrees while the phone is out, so the character stands straight (positive looks down)" },
    { "ifruit_camdist", "22", "Camera distance to the phone" },
    { "ifruit_camyaw", "30", "Preferred camera side in degrees (positive: player right)" },
    { "ifruit_campitch", "20", "Preferred camera pitch in degrees" },
    { "ifruit_orbitspeed", "0.35", "Camera orbit speed with the mouse (lower is calmer)" },
    { "ifruit_roll", "0", "Hand roll in degrees" },
    { "ifruit_tilt", "12", "Tilt of the top of the phone" },
    { "ifruit_modelyaw", "0", "Extra phone model rotation in degrees" },
}

for _, definition in ipairs(definitions) do
    CreateClientConVar(definition[1], definition[2], true, false, definition[3])
end

local PREFS_VERSION = 5

local function resetWhenStillOldDefault(name, oldDefault)
    local convar = GetConVar(name)

    if math.abs(convar:GetFloat() - oldDefault) < 0.001 then
        RunConsoleCommand(name, convar:GetDefault())
    end
end

local function resetWhenStillOldText(name, oldDefault)
    local convar = GetConVar(name)

    if convar:GetString() == oldDefault then
        RunConsoleCommand(name, convar:GetDefault())
    end
end

local MIGRATIONS = {
    [1] = function() resetWhenStillOldDefault("ifruit_brightness", 1) end,
    [2] = function() resetWhenStillOldDefault("ifruit_key", KEY_B) end,
    [3] = function() resetWhenStillOldDefault("ifruit_key", 0) end,
    [4] = function()
        resetWhenStillOldText("ifruit_hold", "15 5 -4")
        resetWhenStillOldDefault("ifruit_campitch", 12)
    end,
    [5] = function() resetWhenStillOldText("ifruit_hold", "13 6 -14") end,
}

local function migratePreferences()
    local current = GetConVar("ifruit_prefsversion"):GetInt()

    if current >= PREFS_VERSION then return end

    for version = current + 1, PREFS_VERSION do
        MIGRATIONS[version]()
    end

    RunConsoleCommand("ifruit_prefsversion", tostring(PREFS_VERSION))
end

timer.Simple(0, migratePreferences)
