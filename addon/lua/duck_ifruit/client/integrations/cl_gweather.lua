local Phone = DuckIFruit

local DEGREE = "\194\176"

local function gWeatherReady()
    return gWeatherInstalled == true and istable(gWeather) and isfunction(gWeather.GetTemperature)
end

local function weatherEntity()
    local ent = gWeather:GetCurrentWeather()
    if IsValid(ent) then return ent end
end

local function tierOf(ent)
    if not ent then return 0 end
    return tonumber(string.match(ent:GetClass(), "^gw_t(%d+)_")) or 0
end

local function entityName(ent)
    if not ent then return nil end
    if isstring(ent.PrintName) and ent.PrintName ~= "" then return ent.PrintName end
    local stored = scripted_ents.Get(ent:GetClass())

    return stored and stored.PrintName
end

local function conditionLabel(ent)
    local name = entityName(ent)
    if name then return name end
    if gWeather:IsSnowing() then return Phone.L("weather.snow") end
    if gWeather:IsRaining() then return Phone.L("weather.rain") end

    return Phone.L("weather.clear")
end

local function palette(tier, snowing, raining)
    if tier >= 5 then return Color(60, 10, 20), Color(150, 50, 40) end
    if snowing then return Color(120, 150, 190), Color(225, 235, 245) end
    if raining then return Color(45, 60, 85), Color(110, 125, 145) end
    if tier >= 2 then return Color(60, 60, 80), Color(130, 120, 140) end

    return Color(60, 150, 255), Color(160, 215, 255)
end

local function detailText()
    local parts = {}
    local humidity = gWeather:GetHumidity()
    local rain = gWeather:GetPrecipitation()
    if humidity then parts[#parts + 1] = Phone.L("weather.humidity", math.Round(humidity)) end
    if rain then parts[#parts + 1] = Phone.L("weather.precipitation", math.Round(rain * 100)) end

    return table.concat(parts, "  ")
end

local function readWeather()
    local temp = gWeather:GetTemperature()
    if not temp then return nil end
    local ent = weatherEntity()
    local top, bottom = palette(tierOf(ent), gWeather:IsSnowing() == true, gWeather:IsRaining() == true)

    return {
        label = conditionLabel(ent),
        temp = math.Round(temp) .. DEGREE .. "C",
        place = game.GetMap(),
        detail = detailText(),
        top = top,
        bottom = bottom,
    }
end

Phone.RegisterWeatherProvider("gweather", {
    Priority = 100,
    IsAvailable = gWeatherReady,
    Get = readWeather,
})
