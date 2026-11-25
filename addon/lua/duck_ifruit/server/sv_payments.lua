local Phone = DuckIFruit

Phone.PaymentProviders = Phone.PaymentProviders or {}

local MAX_TRANSFER = 1000000

local REQUIRED_FUNCTIONS = { "GetBalance", "Take", "Give" }

---@param id string
---@param def table { Name, Currency, Priority, IsAvailable, GetBalance, Take, Give }
---@return boolean
function Phone.RegisterPaymentProvider(id, def)
    if not isstring(id) or id == "" or not istable(def) then
        Phone:Error("RegisterPaymentProvider needs (id string, def table)")

        return false
    end

    for _, name in ipairs(REQUIRED_FUNCTIONS) do
        if not isfunction(def[name]) then
            Phone:Error("payment provider '" .. id .. "' is missing the function " .. name)

            return false
        end
    end

    def.Id = id
    def.Name = def.Name or id
    def.Currency = def.Currency or "coins"
    def.Priority = def.Priority or 50

    Phone.PaymentProviders[id] = def

    return true
end

---@param id string
function Phone.UnregisterPaymentProvider(id)
    Phone.PaymentProviders[id] = nil
end

local function isAvailable(provider)
    if not provider.IsAvailable then return true end

    local ok, available = pcall(provider.IsAvailable)

    return ok and available == true
end

---@return table|nil
function Phone.GetPaymentProvider()
    local best

    for _, provider in pairs(Phone.PaymentProviders) do
        local better = not best or provider.Priority > best.Priority

        if better and isAvailable(provider) then
            best = provider
        end
    end

    return best
end

---@param ply Player
---@return number
function Phone.GetBalance(ply)
    local provider = Phone.GetPaymentProvider()

    if not provider or not IsValid(ply) then return 0 end

    local ok, balance = pcall(provider.GetBalance, ply)

    return ok and tonumber(balance) or 0
end

local function safeCall(provider, name, ...)
    local ok, result = pcall(provider[name], ...)

    if not ok then
        Phone:Error("provider '" .. provider.Id .. "' failed in " .. name .. ": " .. tostring(result))
        return false
    end

    return result
end

---@param from Player
---@param to Player
---@param amount number
---@param reason string
---@return boolean ok
---@return string|nil err one of: invalid, unavailable, insufficient, failed
function Phone.Transfer(from, to, amount, reason)
    amount = math.floor(tonumber(amount) or 0)

    if amount < 1 or amount > MAX_TRANSFER then return false, "invalid" end
    if not IsValid(from) or not IsValid(to) or from == to then return false, "invalid" end

    local provider = Phone.GetPaymentProvider()

    if not provider then return false, "unavailable" end

    if Phone.GetBalance(from) < amount then return false, "insufficient" end

    if safeCall(provider, "Take", from, amount, reason) ~= true then
        return false, "insufficient"
    end

    if safeCall(provider, "Give", to, amount, reason) ~= true then
        safeCall(provider, "Give", from, amount, reason .. ":refund")
        return false, "failed"
    end

    hook.Run("DuckIFruitTransfer", from, to, amount, reason, provider.Id)

    return true
end
