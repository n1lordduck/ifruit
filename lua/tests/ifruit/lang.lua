--- @type GLuaTest_TestGroup
return {
    groupName = "iFruit languages",

    cases = {
        {
            name = "Every language has exactly the English keys",
            func = function()
                local Lang = DuckIFruit.Lang
                local missing = {}

                for _, code in ipairs( Lang.Codes ) do
                    for key in pairs( Lang.Strings.en ) do
                        if Lang.Strings[code][key] == nil then missing[#missing + 1] = code .. ":" .. key end
                    end

                    for key in pairs( Lang.Strings[code] ) do
                        if Lang.Strings.en[key] == nil then missing[#missing + 1] = code .. ": extra " .. key end
                    end
                end

                expect( table.concat( missing, "\n" ) ).to.equal( "" )
            end
        },

        {
            name = "Every translation keeps the placeholders of the English text",
            func = function()
                local Lang = DuckIFruit.Lang
                local broken = {}

                local function placeholders( text )
                    local list = {}

                    for token in string.gmatch( text, "%%[%-%d%.]*[sdfx]" ) do list[#list + 1] = token end

                    table.sort( list )

                    return table.concat( list, " " )
                end

                for _, code in ipairs( Lang.Codes ) do
                    for key, text in pairs( Lang.Strings[code] ) do
                        local english = Lang.Strings.en[key]

                        if english and placeholders( english ) ~= placeholders( text ) then
                            broken[#broken + 1] = code .. ":" .. key
                        end
                    end
                end

                expect( table.concat( broken, "\n" ) ).to.equal( "" )
            end
        },

        {
            name = "Game language codes map to supported languages",
            func = function()
                local Lang = DuckIFruit.Lang

                expect( Lang.Normalize( "pt-BR" ) ).to.equal( "pt-br" )
                expect( Lang.Normalize( "es-ES" ) ).to.equal( "es" )
                expect( Lang.Normalize( "de" ) ).to.equal( "de" )
                expect( Lang.Normalize( "xx" ) ).to.beNil()
            end
        },

        {
            name = "Lang.Add lets another addon translate its own keys",
            cleanup = function()
                DuckIFruit.Lang.Strings.en["gluatest.key"] = nil
            end,
            func = function()
                DuckIFruit.Lang.Add( "en", { ["gluatest.key"] = "Hello %s" } )

                expect( DuckIFruit.Lang.Get( "en", "gluatest.key", "there" ) ).to.equal( "Hello there" )
                expect( DuckIFruit.Lang.Get( "pt-br", "gluatest.key", "there" ) ).to.equal( "Hello there" )
            end
        },
    }
}
