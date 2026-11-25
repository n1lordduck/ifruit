local Phone = DuckIFruit

Phone.Lang = Phone.Lang or { Strings = {} }

local Lang = Phone.Lang

Lang.Default = "en"
Lang.Codes = { "en", "pt-br", "de", "ru", "es" }

Lang.Names = {
    ["en"] = "English",
    ["pt-br"] = "Português (Brasil)",
    ["de"] = "Deutsch",
    ["ru"] = "Русский",
    ["es"] = "Español",
}

local PREFIXES = { pt = "pt-br", en = "en", de = "de", ru = "ru", es = "es" }

local AUTO = "auto"

---@param code string
---@param entries table<string, string>
function Lang.Add(code, entries)
    local bucket = Lang.Strings[code] or {}

    Lang.Strings[code] = bucket

    for key, text in pairs(entries) do
        bucket[key] = text
    end
end

---@param code any
---@return string|nil supported language code, nil when it is not supported
function Lang.Normalize(code)
    if not isstring(code) then return nil end

    local lowered = string.lower(string.gsub(code, "_", "-"))

    if Lang.Strings[lowered] then return lowered end

    return PREFIXES[string.match(lowered, "^(%a+)")]
end

---@param code string|nil
---@param key string
---@return string|nil
function Lang.Lookup(code, key)
    local bucket = Lang.Strings[code or Lang.Default]

    return bucket and bucket[key]
end

---@param code string
---@param key string
---@param ... any
---@return string
function Lang.Get(code, key, ...)
    local text = Lang.Lookup(code, key) or Lang.Lookup(Lang.Default, key)

    if not text then return key end

    if select("#", ...) == 0 then return text end

    local ok, formatted = pcall(string.format, text, ...)

    return ok and formatted or text
end

---@param key string
---@return boolean
function Lang.Has(key)
    return Lang.Lookup(Lang.Default, key) ~= nil
end

Lang.AUTO = AUTO

if SERVER then
    local serverLanguage = CreateConVar("ifruit_serverlang", "en", FCVAR_ARCHIVE, "Language for messages without a player (console): en, pt-br, de, ru or es")

    ---@return string
    function Phone.ServerLanguage()
        return Lang.Normalize(serverLanguage:GetString()) or Lang.Default
    end

    ---@param ply Player|nil
    ---@return string
    function Phone.LanguageOf(ply)
        if not IsValid(ply) then return Phone.ServerLanguage() end

        return Lang.Normalize(ply:GetInfo("ifruit_langcode")) or Lang.Default
    end

    ---@param ply Player|nil
    ---@param key string
    ---@param ... any
    ---@return string
    function Phone.LP(ply, key, ...)
        return Lang.Get(Phone.LanguageOf(ply), key, ...)
    end

    return
end

local choice = CreateClientConVar("ifruit_lang", AUTO, true, true, "iFruit language: auto, en, pt-br, de, ru or es")
local resolved = CreateClientConVar("ifruit_langcode", Lang.Default, false, true, "Language in use (set by iFruit, do not edit)")

---@return string
local function detectLanguage()
    local wanted = choice:GetString()

    if wanted ~= AUTO and Lang.Normalize(wanted) then
        return Lang.Normalize(wanted)
    end

    local game = GetConVar("gmod_language")

    return Lang.Normalize(game and game:GetString()) or Lang.Default
end

local current = Lang.Default

local function applyLanguage()
    current = detectLanguage()

if resolved:GetString() ~= current then
    RunConsoleCommand("ifruit_langcode", current)
end

    if resolved:GetString() ~= current then
        RunConsoleCommand("ifruit_langcode", current)
    end

    hook.Run("DuckIFruitLanguageChanged", current)
end

---@return string
function Phone.Language()
    return current
end

---@param key string
---@param ... any
---@return string
function Phone.L(key, ...)
    return Lang.Get(current, key, ...)
end

---@param text any a translation key or plain text
---@return string plain text is returned untouched
function Phone.Tr(text)
    if isstring(text) and Lang.Has(text) then
        return Lang.Get(current, text)
    end

    return text
end

---@param code string auto or a supported language code
---@return boolean
function Phone.SetLanguage(code)
    if code ~= AUTO and not Lang.Normalize(code) then return false end

    RunConsoleCommand("ifruit_lang", code)

    return true
end

---@return string
function Phone.LanguageChoice()
    return choice:GetString()
end

cvars.AddChangeCallback("ifruit_lang", function()
    timer.Simple(0, applyLanguage)
end, "DuckIFruit.Lang")

cvars.AddChangeCallback("gmod_language", function()
    timer.Simple(0, applyLanguage)
end, "DuckIFruit.LangGame")

hook.Add("InitPostEntity", "DuckIFruit.LangInit", applyLanguage)

current = detectLanguage()

if resolved:GetString() ~= current then
    RunConsoleCommand("ifruit_langcode", current)
end
