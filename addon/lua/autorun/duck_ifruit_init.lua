DuckIFruit = DuckIFruit or {}

local ROOT = "duck_ifruit/"

local packages = {
    {
        name = "core",

        shared = {
            "shared/sh_text.lua",
            "shared/sh_lang.lua",
            "shared/lang/en.lua",
            "shared/lang/pt-br.lua",
            "shared/lang/de.lua",
            "shared/lang/ru.lua",
            "shared/lang/es.lua",
            "shared/sh_config.lua",
            "shared/sh_settings.lua",
            "shared/sh_media.lua",
            "shared/sh_netstrings.lua",
            "shared/integrations/sh_darkrp.lua",
        },

        server = {
            "server/sv_util.lua",
            "server/sv_settings.lua",
            "server/sv_resources.lua",
            "server/sv_moderation.lua",
            "server/sv_state.lua",
            "server/sv_payments.lua",
            "server/sv_feed.lua",
            "server/sv_media.lua",
            "server/sv_chat.lua",
            "server/sv_system.lua",
            "server/sv_status.lua",
            "server/sv_calls.lua",
            "server/sv_videos.lua",
            "server/sv_flatmode.lua",
            "server/sv_maps.lua",
            "server/integrations/sv_darkrp.lua",
        },

        client = {
            "client/cl_convars.lua",
            "client/cl_draw.lua",
            "client/cl_avatars.lua",
            "client/cl_qrcode.lua",
            "client/cl_registry.lua",
            "client/cl_layout.lua",
            "client/cl_state.lua",
            "client/cl_helpers.lua",
            "client/cl_system.lua",
            "client/cl_textinput.lua",
            "client/cl_input.lua",
            "client/cl_render.lua",
            "client/cl_flat.lua",
            "client/cl_effects.lua",
            "client/hold/cl_frame.lua",
            "client/hold/cl_arm.lua",
            "client/hold/cl_occlusion.lua",
            "client/hold/cl_camera.lua",
            "client/hold/cl_qrscreen.lua",
            "client/hold/cl_phonemodel.lua",
            "client/cl_view.lua",
            "client/cl_circles.lua",
            "client/cl_net.lua",
            "client/cl_media.lua",
            "client/cl_feed.lua",
            "client/cl_preload.lua",
            "client/cl_thumbs.lua",
            "client/cl_reelrecorder.lua",
            "client/cl_storage.lua",
            "client/cl_home.lua",
            "client/cl_lock.lua",
            "client/cl_shade.lua",
            "client/cl_qmenu.lua",
            "client/cl_doctor.lua",

            "client/apps/cl_camera.lua",
            "client/apps/cl_photos.lua",
            "client/apps/cl_paint.lua",
            "client/apps/cl_snapmatic.lua",
            "client/apps/cl_whatup.lua",
            "client/apps/cl_status.lua",
            "client/apps/cl_contacts.lua",
            "client/apps/cl_call.lua",
            "client/apps/cl_recents.lua",
            "client/apps/cl_phoneapp.lua",
            "client/apps/cl_maps.lua",
            "client/apps/cl_misc.lua",
            "client/apps/cl_notes.lua",
            "client/apps/cl_calculator.lua",

            "client/integrations/cl_gweather.lua",
            "client/integrations/cl_darkrp.lua",
        },
    },

    {
        name = "utilities",

        shared = {
            "utilities/shared/sh_admin.lua",
        },

        server = {
            "utilities/server/sv_audit.lua",
            "utilities/server/sv_inventory.lua",
            "utilities/server/sv_admin.lua",
            "utilities/server/sv_admincmd.lua",
            "utilities/server/sv_adminnet.lua",
        },

        client = {
            "utilities/client/cl_adminpanel.lua",
        },
    },
}

local frameworkPath = ROOT .. "shared/sh_framework.lua"

AddCSLuaFile(frameworkPath)
include(frameworkPath)

local loadedCount = 0

DuckIFruit.LoadErrors = {}

local function loadFile(path)
    local ok, err = pcall(include, ROOT .. path)

    if not ok then
        DuckIFruit:Error("failed to load " .. path .. ": " .. tostring(err))
        DuckIFruit.LoadErrors[#DuckIFruit.LoadErrors + 1] = path .. ": " .. tostring(err)
        return
    end

    loadedCount = loadedCount + 1
    DuckIFruit:Debug("[OK] " .. path)
end

local function sendToClients(path)
    AddCSLuaFile(ROOT .. path)
    DuckIFruit:Debug("[CLIENT] " .. path)
end

local function loadPackage(package)
    for _, path in ipairs(package.shared) do
        AddCSLuaFile(ROOT .. path)
        loadFile(path)
    end

    if SERVER then
        for _, path in ipairs(package.server) do
            loadFile(path)
        end

        for _, path in ipairs(package.client) do
            sendToClients(path)
        end
    end

    if CLIENT then
        for _, path in ipairs(package.client) do
            loadFile(path)
        end
    end
end

for _, package in ipairs(packages) do
    loadPackage(package)
end

DuckIFruit:Print(string.format("v%s loaded (%d files)", DuckIFruit.Version, loadedCount))
