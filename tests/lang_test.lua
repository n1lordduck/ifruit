local root = arg[1] or "."

local failures = 0
local function check(label, condition, detail)
    print((condition and "ok   " or "FAIL ") .. label .. ((not condition and detail) and (" -> " .. detail) or ""))
    if not condition then failures = failures + 1 end
end

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

DuckIFruit = DuckIFruit or {}
SERVER = true
CLIENT = false
CreateConVar = CreateConVar or function() return { GetString = function() return "pt-br" end } end
FCVAR_ARCHIVE = FCVAR_ARCHIVE or 0
IsValid = IsValid or function(o) return o ~= nil end

dofile(root .. "/lua/duck_ifruit/shared/sh_lang.lua")

local Lang = DuckIFruit.Lang
local codes = { "en", "pt-br", "de", "ru", "es" }

for _, code in ipairs(codes) do
    dofile(root .. "/lua/duck_ifruit/shared/lang/" .. code .. ".lua")
end

local function keysOf(code)
    local keys = {}
    for key in pairs(Lang.Strings[code]) do keys[key] = true end
    return keys
end

local base = keysOf("en")

for _, code in ipairs(codes) do
    local keys = keysOf(code)
    local missing, extra = {}, {}

    for key in pairs(base) do if not keys[key] then missing[#missing + 1] = key end end
    for key in pairs(keys) do if not base[key] then extra[#extra + 1] = key end end

    check(code .. " has every key", #missing == 0, table.concat(missing, ", "))
    check(code .. " has no stray key", #extra == 0, table.concat(extra, ", "))
end

local function specifiers(text)
    local found = {}
    for spec in string.gmatch(text, "%%[%d%.%-]*[sdfx]") do found[#found + 1] = spec end
    return table.concat(found, " ")
end

local badFormat = {}

for key, english in pairs(Lang.Strings["en"]) do
    for _, code in ipairs(codes) do
        if specifiers(Lang.Strings[code][key] or "") ~= specifiers(english) then
            badFormat[#badFormat + 1] = code .. ":" .. key
        end
    end
end

check("format specifiers match in every language", #badFormat == 0, table.concat(badFormat, ", "))

local function listLua(dir)
    local handle = io.popen('find "' .. dir .. '" -name "*.lua"')
    local files = {}
    for line in handle:lines() do files[#files + 1] = line end
    handle:close()
    return files
end

local usedMissing = {}
local settingIds = {}

for _, path in ipairs(listLua(root .. "/lua/duck_ifruit")) do
    local handle = io.open(path)
    local source = handle:read("*a")
    handle:close()

    for id in string.gmatch(source, 'id = "([%w%.]+)"') do settingIds[id] = true end
end

for _, path in ipairs(listLua(root .. "/lua/duck_ifruit")) do
    if not string.find(path, "/shared/lang/", 1, true) then
        local handle = io.open(path)
        local source = handle:read("*a")
        handle:close()

        for literal in string.gmatch(source, '"([%w%.]+)"') do
            local ok = false
            for _, prefix in ipairs({ "app", "bg", "buck", "call", "camera", "filter", "common", "contacts", "hint", "home", "key", "maps", "net", "notes", "photos", "reel", "render", "settings", "snap", "feed", "srv", "time", "upload", "waink", "weather", "whatup", "qmenu", "admin", "group", "paint", "toast" }) do
                if string.sub(literal, 1, #prefix + 1) == prefix .. "." and string.sub(literal, -1) ~= "." then ok = true end
            end

            if ok and not base[literal] and not settingIds[literal] and not string.find(literal, "%.lua$") then
                usedMissing[#usedMissing + 1] = literal .. " (" .. path:match("[^/]+$") .. ")"
            end
        end
    end
end

check("every key used in code exists", #usedMissing == 0, table.concat(usedMissing, ", "))

check("normalize maps game codes", Lang.Normalize("pt-BR") == "pt-br" and Lang.Normalize("es-ES") == "es" and Lang.Normalize("de") == "de" and Lang.Normalize("ru_RU") == "ru" and Lang.Normalize("fr") == nil)
check("lookup falls back to english", Lang.Get("fr", "hint.exit") == "Exit")
check("unknown key returns the key", Lang.Get("en", "nope.nothing") == "nope.nothing")
check("format arguments are applied", Lang.Get("de", "time.minutes", 5) == "5 Min.")

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
