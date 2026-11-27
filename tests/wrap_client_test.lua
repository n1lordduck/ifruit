local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true

local counter = Stubs.counter()
local check = counter.check

ScrH = function() return 1080 end
surface = setmetatable({
    CreateFont = function() end,
    SetFont = function() end,
    GetTextSize = function(text) return #text * 8, 16 end,
}, { __index = function() return function() end end })

DuckIFruit = {}
Stubs.load(root, "shared/sh_framework.lua")
dofile(root .. "/lua/duck_ifruit/client/cl_draw.lua")

local Wrap = DuckIFruit.Draw.Wrap
local MAX = 80

local function fits(lines)
    for _, line in ipairs(lines) do
        if #line * 8 > MAX then return false end
    end

    return true
end

local normal = Wrap("hello there my friend", "f", MAX)
check("normal text wraps at spaces", #normal == 3 and fits(normal))

local long = Wrap(string.rep("a", 45), "f", MAX)
check("a word without spaces is broken to fit", #long == 5 and fits(long))
check("breaking a word loses no characters", table.concat(long) == string.rep("a", 45))

local mixed = Wrap("hi " .. string.rep("b", 25) .. " end", "f", MAX)
check("long words inside a sentence are broken too", fits(mixed) and table.concat(mixed, ""):gsub(" ", "") == "hi" .. string.rep("b", 25) .. "end")

local accents = Wrap(string.rep("\195\169", 30), "f", 160)
local rebuilt = table.concat(accents)
check("accented letters are never cut in half", rebuilt == string.rep("\195\169", 30) and utf8.len(rebuilt) == 30)

check("empty text gives no lines", #Wrap("", "f", MAX) == 0)

counter.finish()
