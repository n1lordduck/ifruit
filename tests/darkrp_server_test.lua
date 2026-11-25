local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

local failures = 0
local function check(label, condition)
    print((condition and "ok   " or "FAIL ") .. label)
    if not condition then failures = failures + 1 end
end

isnumber = function(v) return type(v) == "number" end
isfunction = function(v) return type(v) == "function" end
istable = function(v) return type(v) == "table" end

local playerMeta = {}
FindMetaTable = function() return playerMeta end

DuckIFruit = {}
local Phone = DuckIFruit

Stubs.load(root, "shared/sh_framework.lua")
Stubs.load(root, "server/sv_payments.lua")

local closed = {}
Phone.ForceClose = function(ply) closed[#closed + 1] = ply end

Stubs.load(root, "shared/integrations/sh_darkrp.lua")
Stubs.load(root, "server/integrations/sv_darkrp.lua")

local provider = Phone.PaymentProviders.darkrp

check("the DarkRP provider is registered", provider ~= nil and provider.Name == "DarkRP")
check("the provider is unavailable while DarkRP has not loaded", Phone.GetPaymentProvider() == nil)

DarkRP = { formatMoney = function(n) return "\226\130\166" .. tostring(n) end }
playerMeta.addMoney = function(self, amount) self.money = self.money + amount end
playerMeta.canAfford = function(self, amount) return self.money >= amount end
playerMeta.getDarkRPVar = function(self, name) if name == "money" then return self.money end end
playerMeta.isArrested = function(self) return self.arrested == true end

local function newPlayer(money, arrested)
    return setmetatable({ money = money, arrested = arrested, valid = true }, { __index = playerMeta })
end

local rich, poor = newPlayer(1000), newPlayer(5)

check("the provider becomes available once DarkRP is loaded", Phone.GetPaymentProvider() == provider)
check("the currency symbol comes from DarkRP.formatMoney", provider.Currency == "\226\130\166")
check("the balance is the DarkRP wallet", provider.GetBalance(rich) == 1000)

check("taking money removes it from the wallet", provider.Take(rich, 300) == true and rich.money == 700)
check("taking more than the wallet is refused", provider.Take(poor, 50) == false and poor.money == 5)
check("zero and negative amounts are refused", provider.Take(rich, 0) == false and provider.Take(rich, -10) == false and provider.Give(rich, -10) == false)
check("giving money adds it to the wallet", provider.Give(poor, 95) == true and poor.money == 100)

local arrested = newPlayer(10, true)
check("an arrested player cannot open the phone", Stubs.hooks["DuckIFruitCanOpen"]["DuckIFruit.DarkRPArrested"](arrested) == false)
check("a free player can", Stubs.hooks["DuckIFruitCanOpen"]["DuckIFruit.DarkRPArrested"](rich) == nil)

Stubs.hooks["playerArrested"]["DuckIFruit.DarkRPArrested"](arrested, 120, rich)
check("arresting a player closes their phone", closed[1] == arrested)

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
