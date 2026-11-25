local Phone = DuckIFruit

local function darkRpReady()
    return istable(DarkRP) and isfunction(DarkRP.formatMoney)
end

local function jobOf(ply)
    local ok, job = pcall(function() return ply:getDarkRPVar("job") end)

    if ok and isstring(job) and job ~= "" then return job end

    return nil
end

hook.Add("DuckIFruitBalance", "DuckIFruit.DarkRPBalance", function(ply)
    if not darkRpReady() or not isfunction(ply.getDarkRPVar) then return end

    local money = tonumber(ply:getDarkRPVar("money"))

    if not money then return end

    return money, DarkRP.formatMoney(money)
end)

hook.Add("DuckIFruitContactInfo", "DuckIFruit.DarkRPJob", function(ply)
    if not darkRpReady() or not isfunction(ply.getDarkRPVar) then return end

    local job = jobOf(ply)

    if not job then return end

    return job, team.GetColor(ply:Team())
end)
