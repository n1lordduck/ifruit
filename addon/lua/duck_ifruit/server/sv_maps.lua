local Phone = DuckIFruit

local PUBLISHED = {
    ["maps.enabled"] = "IFruitMapEnabled",
    ["maps.showPlayers"] = "IFruitMapPlayers",
}

local function publish(id)
    SetGlobalBool(PUBLISHED[id], Phone.GetSetting(id) == true)
end

local function publishAll()
    for id in pairs(PUBLISHED) do publish(id) end
end

hook.Add("DuckIFruitSettingChanged", "DuckIFruit.PublishMaps", function(id)
    if PUBLISHED[id] then publish(id) end
end)

hook.Add("InitPostEntity", "DuckIFruit.PublishMapsOnStart", publishAll)

timer.Simple(0, publishAll)
