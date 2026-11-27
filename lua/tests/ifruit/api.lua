--- @type GLuaTest_TestGroup
return {
    groupName = "iFruit server API",

    cases = {
        {
            name = "Every setting has a protected ConVar and a readable value",
            func = function()
                local Settings = DuckIFruit.Settings
                local count = 0

                for id, def in pairs( Settings.Definitions ) do
                    count = count + 1

                    expect( GetConVar( Settings.ConVarName( def.id ) ) ).to.exist()
                    expect( DuckIFruit.GetSetting( id ) ).toNot.beNil()
                end

                expect( count ).to.beGreaterThan( 10 )
            end
        },

        {
            name = "A setting can be changed, clamped and reset",
            cleanup = function()
                DuckIFruit.ResetSetting( "feed.maxPosts" )
            end,
            func = function()
                local Phone = DuckIFruit

                expect( Phone.SetSetting( "feed.maxPosts", 50 ) ).to.beTrue()
                expect( Phone.GetSetting( "feed.maxPosts" ) ).to.equal( 50 )

                GetConVar( Phone.Settings.ConVarName( "feed.maxPosts" ) ):SetString( "99999999" )

                expect( Phone.GetSetting( "feed.maxPosts" ) ).to.equal( Phone.Settings.Definitions["feed.maxPosts"].max )

                Phone.ResetSetting( "feed.maxPosts" )

                expect( Phone.GetSetting( "feed.maxPosts" ) ).to.equal( Phone.Settings.Definitions["feed.maxPosts"].default )
            end
        },

        {
            name = "An unknown setting is refused",
            func = function()
                local ok, err = DuckIFruit.SetSetting( "no.such.setting", 1 )

                expect( ok ).to.beFalse()
                expect( err ).to.beA( "string" )
            end
        },

        {
            name = "An addon can register its own setting",
            func = function()
                expect( DuckIFruit.Settings.Register( {
                    id = "gluatest.flag",
                    type = "bool",
                    default = true,
                    title = "GLuaTest flag",
                } ) ).toNot.beFalse()

                expect( DuckIFruit.GetSetting( "gluatest.flag" ) ).to.beTrue()
            end
        },

        {
            name = "Payment providers are validated, ranked and removable",
            cleanup = function()
                DuckIFruit.UnregisterPaymentProvider( "gluatest_low" )
                DuckIFruit.UnregisterPaymentProvider( "gluatest_high" )
            end,
            func = function()
                local Phone = DuckIFruit

                expect( Phone.RegisterPaymentProvider( "gluatest_bad", {} ) ).to.beFalse()

                local function provider( priority )
                    return {
                        Priority = priority,
                        IsAvailable = function() return true end,
                        GetBalance = function() return 10 end,
                        Take = function() return true end,
                        Give = function() return true end,
                    }
                end

                expect( Phone.RegisterPaymentProvider( "gluatest_low", provider( 1 ) ) ).to.beTrue()
                expect( Phone.RegisterPaymentProvider( "gluatest_high", provider( 999 ) ) ).to.beTrue()
                expect( Phone.GetPaymentProvider().Id ).to.equal( "gluatest_high" )

                Phone.UnregisterPaymentProvider( "gluatest_high" )

                expect( Phone.GetPaymentProvider().Id ).to.equal( "gluatest_low" )
            end
        },

        {
            name = "A transfer between invalid players is refused",
            func = function()
                local ok, err = DuckIFruit.Transfer( NULL, NULL, 10, "gluatest" )

                expect( ok ).to.beFalse()
                expect( err ).to.equal( "invalid" )
            end
        },

        {
            name = "JSON helpers round trip through the real data folder",
            cleanup = function()
                file.Delete( "duck_ifruit/gluatest_roundtrip.json" )
            end,
            func = function()
                local Util = DuckIFruit.Util
                local path = Util.DataDir .. "/gluatest_roundtrip.json"

                Util.WriteJson( path, { name = "iFruit", list = { 1, 2, 3 } } )

                local back = Util.ReadJson( path, {} )

                expect( back.name ).to.equal( "iFruit" )
                expect( #back.list ).to.equal( 3 )
                expect( Util.ReadJson( Util.DataDir .. "/gluatest_missing.json", { fallback = true } ).fallback ).to.beTrue()
            end
        },

        {
            name = "The call hooks are registered",
            func = function()
                expect( hook.GetTable().PlayerCanHearPlayersVoice["DuckIFruit.CallVoice"] ).to.beA( "function" )
                expect( hook.GetTable().SetupPlayerVisibility["DuckIFruit.CallVideo"] ).to.beA( "function" )
                expect( DuckIFruit.GetCall ).to.beA( "function" )
                expect( DuckIFruit.EndCall ).to.beA( "function" )
            end
        },

        {
            name = "The call settings exist with safe defaults",
            func = function()
                expect( DuckIFruit.GetSetting( "calls.enabled" ) ).to.beTrue()
                expect( DuckIFruit.GetSetting( "calls.maxMinutes" ) ).to.beA( "number" )
                expect( DuckIFruit.GetSetting( "calls.ringSeconds" ) ).to.beGreaterThan( 9 )
            end
        },

        {
            name = "The map rules are published to the clients",
            func = function()
                expect( GetGlobalBool( "IFruitMapEnabled", false ) ).to.beTrue()
                expect( GetGlobalBool( "IFruitMapPlayers", false ) ).to.beTrue()
            end
        },

        {
            name = "Player keys are stable digit strings",
            func = function()
                expect( DuckIFruit.PlayerKey( NULL ) ).to.equal( "0" )
            end
        },
    }
}
