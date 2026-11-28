local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

local counter = Stubs.counter()
local check = counter.check

DuckIFruit = {}
Stubs.load(root, "shared/sh_framework.lua")

local Text = DuckIFruit.Text

check("truncating never cuts a letter in half", Text.Truncate(string.rep("\195\169", 10), 4) == string.rep("\195\169", 4))
check("a short text is returned whole", Text.Truncate("abc", 10) == "abc")
check("a text of exactly the limit is kept", Text.Truncate("abcd", 4) == "abcd")

check("control characters become spaces", Text.Sanitize("a\nb\tc\0d") == "a b c d")
check("right to left override is removed", Text.Sanitize("evil\226\128\174txt.exe") == "eviltxt.exe")
check("zero width characters are removed", Text.Sanitize("a\226\128\139b\239\187\191c") == "abc")
check("invalid UTF-8 bytes are dropped", utf8.len(Text.Sanitize("ok\255\254bad")) ~= nil and Text.Sanitize("ok\255\254bad") == "okbad")
check("a cut in the middle of a letter is repaired", utf8.len(Text.Sanitize("abc\195")) ~= nil)
check("sanitizing can limit the length in characters", Text.Sanitize(string.rep("\195\169", 50), 5) == string.rep("\195\169", 5))
check("whitespace around the text is trimmed", Text.Sanitize("   hi   ") == "hi")
check("nil becomes an empty text", Text.Sanitize(nil) == "")

local ply = { Nick = function() return "\226\128\174Mallory\n" .. string.rep("x", 60) end }
local name = DuckIFruit.Nick(ply)
check("player names are cleaned and limited", utf8.len(name) <= 32 and not name:find("\226\128\174", 1, true) and not name:find("\n", 1, true))
check("an empty name falls back to a mark", DuckIFruit.Nick({ Nick = function() return "\226\128\174" end }) == "?")

local calls = 0
local counted = { Nick = function() calls = calls + 1 return "Same Name" end }
DuckIFruit.Nick(counted)
local firstCalls = calls
for _ = 1, 50 do DuckIFruit.Nick(counted) end
check("a cleaned name is remembered", DuckIFruit.Nick(counted) == "Same Name" and calls == firstCalls + 51)

local start = os.clock()
for _ = 1, 20000 do Text.Sanitize("PlainAsciiName 123") end
check("plain names take the fast path", os.clock() - start < 0.5)

local sid = "76561198123456789"
local encoded = Text.EncodeSidMap({ [sid] = 2, ["76561198000000001"] = 1 })
local safe = true
for key in pairs(encoded) do if key:match("^%d+$") or not key:match("^p%d+$") then safe = false end end
check("saved keys are never digit only", safe and encoded["p" .. sid] == 2)
check("a saved map reads back to the same ids", Text.DecodeSidMap(encoded)[sid] == 2 and Text.DecodeSidMap(encoded)["76561198000000001"] == 1)
check("digit only and float keys from old data are dropped", next(Text.DecodeSidMap({ ["76561198123456789"] = 1, ["7.6561198123457e+16"] = 1 })) == nil)
check("garbage in gives an empty map", next(Text.DecodeSidMap("x")) == nil and next(Text.DecodeSidMap(nil)) == nil)
check("a key made from an id gives the id back", Text.SidOf(Text.KeyOf(sid)) == sid and Text.SidOf("12") == nil)

counter.finish()
