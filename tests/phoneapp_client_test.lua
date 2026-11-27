local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
TEXT_ALIGN_CENTER, TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT = 1, 0, 2

local counter = Stubs.counter()
local check = counter.check

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

Phone.Colors = { dark = setmetatable({}, { __index = function() return Color(0, 0, 0) end }) }
Phone.Draw = setmetatable({}, { __index = function() return function() end end })
Phone.Apps = {}
Phone.CallApp = function(target, name, ...) return target[name](...) end

local unseen = 0
Phone.CallLog = { Unseen = function() return unseen end }

local opened, drawn, keys = {}, {}, {}

local function fakeApp(id, hints)
    local app = { Id = id, Hints = hints }

    function app.Open() opened[#opened + 1] = id end
    function app.Draw(w, h) drawn[#drawn + 1] = { id = id, h = h, mode = app.Mode } end
    function app.Key(name, key) keys[#keys + 1] = { id = id, name = name, key = key } end

    Phone.Apps[id] = app

    return app
end

local recents = fakeApp("recents", function() return { { "hint.callVoice", "ENTER" }, { "hint.exit", "BACKSPACE" } } end)
local contacts = fakeApp("contacts", { { "hint.sendMessage", "ENTER" }, { "hint.move", "key.upDown" }, { "hint.exit", "BACKSPACE" } })
contacts.Search = ""
contacts.Sel = 1
function contacts.ClearSearch()
    if contacts.Search == "" then return false end
    contacts.Search = ""
    return true
end

local app
Phone.RegisterApp = function(id, def) app = def; def.Id = id end

dofile(root .. "/lua/duck_ifruit/client/apps/cl_phoneapp.lua")

app.Open()
check("the app opens on Recents", opened[#opened] == "recents")

app.Draw(400, 800)
check("the tab content leaves room for the tab bar", drawn[#drawn].id == "recents" and drawn[#drawn].h < 800)

app.Key("right")
check("RIGHT moves to Favorites", contacts.Mode == "favorites" and opened[#opened] == "contacts")
app.Draw(400, 800)
check("Favorites draws the contacts list in favorites mode", drawn[#drawn].id == "contacts" and drawn[#drawn].mode == "favorites")

app.Key("right")
check("RIGHT again moves to Contacts", contacts.Mode == "contacts")
app.Key("right")
check("the tabs stop at the last one", contacts.Mode == "contacts")

app.Key("enter")
check("other keys go to the tab", keys[#keys].id == "contacts" and keys[#keys].name == "enter")

contacts.Search = "bo"
check("BACKSPACE clears a search before leaving", app.Back() == true and contacts.Search == "")
check("BACKSPACE then leaves the app", app.Back() == false)

app.Key("left")
app.Key("left")
check("LEFT goes back to Recents", opened[#opened] == "recents")
check("BACKSPACE on Recents leaves the app", app.Back() == false)

local hints = app.Hints()
local names = {}
for _, hint in ipairs(hints) do names[#names + 1] = hint[1] end
check("the hints of the tab are kept with the tab hint added", names[1] == "hint.phoneTabs" and table.concat(names, ","):find("hint.callVoice", 1, true) ~= nil)
check("the exit hint appears once", select(2, table.concat(names, ","):gsub("hint.exit", "")) == 1)

app.Key("right")
unseen = 2
app.Open()
check("a missed call brings the app back to Recents", opened[#opened] == "recents")
check("the badge counts missed calls", app.Badge() == 2)

counter.finish()
