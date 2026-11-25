local root = arg[1]
local here = arg[0]:match("^(.*)/[^/]*$") or "."

dofile(here .. "/gmod_stubs.lua")

local counter = Stubs.counter()
local check = counter.check

DuckIFruit = {}

for _, path in ipairs({
    "shared/sh_framework.lua", "shared/sh_config.lua", "shared/sh_settings.lua",
    "server/sv_util.lua", "server/sv_settings.lua", "server/sv_payments.lua",
}) do
    Stubs.load(root, path)
end

local Phone = DuckIFruit
local notified = {}

Phone.Notify = function(ply, title, text) notified[#notified + 1] = { ply = ply, title = title, text = text } end

dofile(here .. "/../examples/ifruit_example/lua/autorun/ifruit_example.lua")
Stubs.hooks.Initialize.IFruitExample()

local alice = Stubs.makePlayer("Alice", "76561198000000001")
local bob = Stubs.makePlayer("Bob", "76561198000000002")

check("the wallet provider is registered", Phone.PaymentProviders.example_wallet ~= nil)
check("the wallet is off until its convar is enabled", Phone.GetPaymentProvider() == nil)

CreateConVar("ifruit_example_wallet", "0"):SetString("1")

check("the wallet becomes the active provider", Phone.GetPaymentProvider().Id == "example_wallet")
check("a new wallet starts with 500 coins", Phone.GetBalance(alice) == 500)

local ok = Phone.Transfer(alice, bob, 200, "test")

check("a transfer succeeds", ok == true)
check("the payer lost the amount", Phone.GetBalance(alice) == 300)
check("the receiver got the amount", Phone.GetBalance(bob) == 700)

local failed, err = Phone.Transfer(alice, bob, 9999, "test")

check("an overdraft is refused", failed == false and err == "insufficient")

check("the operator setting is registered", Phone.Settings.Definitions["example.greeting"] ~= nil)
check("the setting has its default value", Phone.GetSetting("example.greeting") == "Hello from the example addon")

Stubs.commands.ifruit_example_notify(alice)

check("the command notifies the caller", #notified == 1 and notified[1].ply == alice and notified[1].text == "Hello from the example addon")

print(counter.failures == 0 and "ALL PASSED" or "FAILURES")
