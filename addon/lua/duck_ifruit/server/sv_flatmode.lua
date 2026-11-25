local Phone = DuckIFruit

local GLOBAL_NAME = "IFruitForce2D"
local SETTING_ID = "phone.force2d"

local function publish()
    SetGlobalBool(GLOBAL_NAME, Phone.GetSetting(SETTING_ID) == true)
end

hook.Add("DuckIFruitSettingChanged", "DuckIFruit.PublishForce2D", function(id)
    if id == SETTING_ID then publish() end
end)

hook.Add("InitPostEntity", "DuckIFruit.PublishForce2DOnStart", publish)

timer.Simple(0, publish)
