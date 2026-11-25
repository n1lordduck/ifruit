local PREFIX = "IFruitExample"

local function registerLanguages(phone)
    phone.Lang.Add("en", {
        ["example.title"] = "Counter",
        ["example.count"] = "Taps: %d",
        ["example.tap"] = "Tap",
        ["example.reset"] = "Reset",
    })

    phone.Lang.Add("pt-br", {
        ["example.title"] = "Contador",
        ["example.count"] = "Toques: %d",
        ["example.tap"] = "Tocar",
        ["example.reset"] = "Zerar",
    })
end

local function counterApp(phone)
    local taps = 0

    return {
        Name = "example.title",
        Order = 30,
        Color = Color(255, 120, 60),

        Draw = function(w, h)
            phone.Draw.VGradient(0, 0, w, h, Color(40, 24, 60), Color(14, 10, 24), 40)
            phone.Draw.Text(phone.L("example.count", taps), "IFruit_44B", w / 2, h / 2 - 30, color_white, TEXT_ALIGN_CENTER)
        end,

        Key = function(name)
            if name == "enter" then taps = taps + 1 end
            if name == "down" then taps = 0 end
        end,

        Hints = {
            { "example.tap", "ENTER" },
            { "example.reset", "key.down" },
            { "hint.exit", "BACKSPACE" },
        },
    }
end

local function weatherProvider()
    return {
        Priority = 10,
        IsAvailable = function() return GetConVar("ifruit_example_weather"):GetBool() end,
        Get = function()
            return {
                label = "Always sunny",
                temp = "25\194\176C",
                place = "Example City",
                detail = "Registered by ifruit_example",
                top = Color(255, 170, 60),
                bottom = Color(255, 225, 140),
            }
        end,
    }
end

local function registerClient(phone)
    registerLanguages(phone)

    phone.RegisterApp("example_counter", counterApp(phone))
    phone.RegisterWeatherProvider("example_weather", weatherProvider())

    hook.Add("DuckIFruitBalance", PREFIX, function()
        if GetConVar("ifruit_example_balance"):GetBool() then return 1234, "$1,234" end
    end)
end

local function walletProvider()
    local wallets = {}

    local function balanceOf(ply)
        return wallets[ply:SteamID64()] or 500
    end

    return {
        Name = "Example wallet",
        Currency = "coins",
        Priority = 10,
        IsAvailable = function() return GetConVar("ifruit_example_wallet"):GetBool() end,
        GetBalance = balanceOf,

        Take = function(ply, amount)
            if balanceOf(ply) < amount then return false end

            wallets[ply:SteamID64()] = balanceOf(ply) - amount

            return true
        end,

        Give = function(ply, amount)
            wallets[ply:SteamID64()] = balanceOf(ply) + amount

            return true
        end,
    }
end

local function registerSetting(phone)
    phone.Settings.Register({
        id = "example.greeting",
        type = "string",
        default = "Hello from the example addon",
        group = "phone",
        title = "Example greeting",
        summary = "Text sent by the ifruit_example_notify command.",
        details = "Shows how an addon adds its own operator setting. It appears in the operator panel and in the generated docs.",
        impact = "Nothing is stored about players.",
    })
end

local function registerServer(phone)
    registerSetting(phone)

    phone.RegisterPaymentProvider("example_wallet", walletProvider())

    concommand.Add("ifruit_example_notify", function(ply)
        phone.Notify(ply, "Example", phone.GetSetting("example.greeting"))
    end)

    hook.Add("DuckIFruitTransfer", PREFIX, function(from, to, amount)
        phone:Print(string.format("transfer: %s -> %s, %d", from:Nick(), to:Nick(), amount))
    end)
end

CreateConVar("ifruit_example_weather", "1", FCVAR_ARCHIVE, "Example weather provider on or off (0 or 1)")
CreateConVar("ifruit_example_balance", "1", FCVAR_ARCHIVE, "Example BuckMe balance on or off (0 or 1)")
CreateConVar("ifruit_example_wallet", "0", FCVAR_ARCHIVE, "Example payment provider on or off (0 or 1)")

if CLIENT then
    hook.Add("DuckIFruitReady", PREFIX, registerClient)
end

if SERVER then
    hook.Add("Initialize", PREFIX, function()
        registerServer(DuckIFruit)
    end)
end
