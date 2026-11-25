--- @type GLuaTest_TestGroup
return {
    groupName = "iFruit loading",

    cases = {
        {
            name = "The global table and API version exist",
            func = function()
                expect( DuckIFruit ).to.exist()
                expect( DuckIFruit.APIVersion ).to.beA( "number" )
                expect( DuckIFruit.Version ).to.beA( "string" )
            end
        },

        {
            name = "Every Lua file of the addon compiles",
            func = function()
                local files = {}

                local function collect( dir )
                    local found, folders = file.Find( dir .. "/*", "LUA" )

                    for _, name in ipairs( found ) do
                        if string.EndsWith( name, ".lua" ) then files[#files + 1] = dir .. "/" .. name end
                    end

                    for _, folder in ipairs( folders ) do collect( dir .. "/" .. folder ) end
                end

                collect( "duck_ifruit" )
                files[#files + 1] = "autorun/duck_ifruit_init.lua"

                local errors = {}

                for _, path in ipairs( files ) do
                    local compiled = CompileString( file.Read( path, "LUA" ), path, false )

                    if isstring( compiled ) then errors[#errors + 1] = compiled end
                end

                expect( #files ).to.beGreaterThan( 50 )
                expect( table.concat( errors, "\n" ) ).to.equal( "" )
            end
        },

        {
            name = "Every net string is registered",
            func = function()
                for _, name in ipairs( DuckIFruit.NetStrings ) do
                    expect( util.NetworkStringToID( name ) ).toNot.equal( 0 )
                end
            end
        },

        {
            name = "Server pieces are loaded",
            func = function()
                expect( DuckIFruit.GetSetting ).to.beA( "function" )
                expect( DuckIFruit.RegisterPaymentProvider ).to.beA( "function" )
                expect( DuckIFruit.SetPresenting ).to.beA( "function" )
                expect( DuckIFruit.Moderation ).to.beA( "table" )
                expect( DuckIFruit.IsOperator ).to.beA( "function" )
            end
        },

        {
            name = "The model files ship with the addon",
            func = function()
                expect( file.Exists( "models/duck_ifruit/phone.mdl", "GAME" ) ).to.beTrue()
                expect( file.Exists( "models/duck_ifruit/phone.vvd", "GAME" ) ).to.beTrue()
            end
        },
    }
}
