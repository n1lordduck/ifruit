local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true

local counter = Stubs.counter()
local check = counter.check

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

dofile(root .. "/lua/duck_ifruit/client/cl_layout.lua")

local Layout = Phone.Layout

local function app(id) return { Id = id } end
local function ids(list)
    local out = {}

    for index, entry in ipairs(list) do out[index] = entry.Id end

    return table.concat(out, ",")
end

local defaults = { app("a"), app("b"), app("c"), app("d") }

check("without a layout the default order is kept", ids(Layout.Arrange(defaults, false)) == "a,b,c,d")

local shown = Layout.Arrange(defaults, false)
Layout.Move(shown, 1, 3)
check("moving an icon changes the list in place", ids(shown) == "b,c,a,d")
check("the new order is remembered", ids(Layout.Arrange(defaults, false)) == "b,c,a,d")

local withNew = { app("a"), app("b"), app("c"), app("d"), app("e") }
check("an app installed later goes to the end", ids(Layout.Arrange(withNew, false)) == "b,c,a,d,e")

Layout.ToggleHidden("c")
check("hidden apps leave the home screen", ids(Layout.Arrange(defaults, false)) == "b,a,d")
check("hidden apps are listed while arranging", ids(Layout.Arrange(defaults, true)) == "b,c,a,d")
check("hiding is remembered per app", Layout.IsHidden("c") and not Layout.IsHidden("a"))

local editing = Layout.Arrange(defaults, true)
Layout.Move(editing, 4, 9)
check("moving past the end is ignored", ids(editing) == "b,c,a,d")

Layout.ToggleHidden("c")
check("showing an app again brings it back in place", ids(Layout.Arrange(defaults, false)) == "b,c,a,d")

local saved = Stubs.files["duck_ifruit/layout.json"]
check("the layout is saved to disk", saved ~= nil)

Layout.Reset()
check("reset restores the default order and shows everything", ids(Layout.Arrange(defaults, false)) == "a,b,c,d")

local drops = 0
Phone.DropVisibleAppsCache = function() drops = drops + 1 end
Layout.ToggleHidden("a")
Layout.Move(Layout.Arrange(defaults, true), 1, 2)
Layout.Reset()
check("every layout change drops the visible apps cache", drops == 3)

counter.finish()
