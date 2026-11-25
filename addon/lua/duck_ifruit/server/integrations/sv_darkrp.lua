local Phone = DuckIFruit

local DEFAULT_SYMBOL = "$"

local function playerMeta()
    return FindMetaTable("Player")
end

local function darkRpReady()
    local meta = playerMeta()

    return istable(DarkRP)
        and isfunction(DarkRP.formatMoney)
        and isfunction(meta.addMoney)
        and isfunction(meta.canAfford)
        and isfunction(meta.getDarkRPVar)
end

---@return string currency symbol DarkRP puts in front of money
local function currencySymbol()
    local ok, text = pcall(DarkRP.formatMoney, 0)

    if not ok or not isstring(text) then return DEFAULT_SYMBOL end

    local symbol = (string.gsub(text, "[%d%s%.,]", ""))

    return symbol ~= "" and symbol or DEFAULT_SYMBOL
end

local provider

provider = {
    Name = "DarkRP",
    Currency = DEFAULT_SYMBOL,
    Priority = 80,

    IsAvailable = function()
        if not darkRpReady() then return false end

        provider.Currency = currencySymbol()

        return true
    end,

    GetBalance = function(ply)
        return math.floor(tonumber(ply:getDarkRPVar("money")) or 0)
    end,

    Take = function(ply, amount)
        if not isnumber(amount) or amount <= 0 or not ply:canAfford(amount) then return false end

        ply:addMoney(-amount)

        return true
    end,

    Give = function(ply, amount)
        if not isnumber(amount) or amount <= 0 then return false end

        ply:addMoney(amount)

        return true
    end,
}

Phone.RegisterPaymentProvider("darkrp", provider)

local function closeIfArrested(criminal)
    if IsValid(criminal) then Phone.ForceClose(criminal) end
end

hook.Add("playerArrested", "DuckIFruit.DarkRPArrested", closeIfArrested)
