local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

local failures = 0
local function check(label, condition)
    print((condition and "ok   " or "FAIL ") .. label)
    if not condition then failures = failures + 1 end
end

local created, removed = 0, 0
vgui = {
    Create = function()
        created = created + 1
        local panel = { valid = true }
        function panel:SetPos() end
        function panel:SetSize() end
        function panel:SetPaintedManually() end
        function panel:SetSteamID() end
        function panel:InvalidateLayout() end
        function panel:PaintAt() end
        function panel:Remove() self.valid = false removed = removed + 1 end
        return panel
    end,
}
hook = hook or { Add = function() end }
table.Count = table.Count or function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

DuckIFruit = DuckIFruit or {}
DuckIFruit.Draw = DuckIFruit.Draw or {}
DuckIFruit.Draw.Circle = function() end
DuckIFruit.Draw.Text = function() end
DuckIFruit.Draw.CircleCrop = function() end
render = render or { SetScissorRect = function() end }

dofile(root .. "/lua/duck_ifruit/client/cl_avatars.lua")

local Avatars = DuckIFruit.Avatars

check("steam keys accepted", Avatars.IsSteamKey("76561198000000001"))
check("fake and bot keys rejected", not Avatars.IsSteamKey("01") and not Avatars.IsSteamKey("0") and not Avatars.IsSteamKey(nil))
check("non steam key creates no panel", Avatars.Get("0123") == nil and created == 0)

local first = Avatars.Get("76561198000000001")
local again = Avatars.Get("76561198000000001")
check("same key reuses one panel", first == again and created == 1)

for i = 2, 100 do
    Avatars.Get("7656119800000" .. string.format("%04d", i))
end
check("cache stays at the limit", Avatars.Count() <= 64)
check("evicted panels are removed", removed >= 36)

Avatars.Draw("0", 10, 10, 8, "Bot", {})
Avatars.Draw("76561198000000001", 10, 10, 8, "Duck", {})
check("draw handles fake and real keys", true)

Avatars.Clear()
check("clear empties the cache", Avatars.Count() == 0)

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
