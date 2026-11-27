local root = arg[1]

dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/gmod_stubs.lua")

SERVER, CLIENT = false, true
TEXT_ALIGN_CENTER, TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT = 1, 0, 2
KEY_A, KEY_E, KEY_P, KEY_D = 11, 15, 26, 14
KEY_C = 13

local counter = Stubs.counter()
local check = counter.check

Stubs.now = 100
CurTime = function() return Stubs.now end
RealTime = function() return Stubs.now end
for digit = 0, 9 do _G["KEY_" .. digit] = 1 + digit; _G["KEY_PAD_" .. digit] = 37 + digit end
surface = setmetatable({}, { __index = function() return function() end end })

DuckIFruit = {}
local Phone = DuckIFruit
Stubs.load(root, "shared/sh_framework.lua")

Phone.Colors = { text = Color(0, 0, 0), muted = Color(0, 0, 0) }
Phone.Draw = setmetatable({ Wrap = function(text) return { text } end }, { __index = function() return function() end end })

local apps = {}
Phone.RegisterApp = function(id, def) apps[id] = def; def.Id = id end

local toasts, asked = {}, nil
Phone.Toast = function(_, text) toasts[#toasts + 1] = text end
Phone.AskText = function(title, default, max, onSubmit) asked = { title = title, default = default, submit = onSubmit } end

dofile(root .. "/lua/duck_ifruit/client/cl_helpers.lua")
dofile(root .. "/lua/duck_ifruit/client/apps/cl_calculator.lua")
dofile(root .. "/lua/duck_ifruit/client/apps/cl_notes.lua")

local Engine = Phone.Calculator

local function press(...)
    for _, token in ipairs({ ... }) do Engine.Press(token) end
end

local function result(...)
    Engine.Reset()
    press(...)

    return Engine.Display
end

check("digits build a number", result("1", "2", "3") == "123")
check("leading zeros are dropped", result("0", "0", "7") == "7")
check("a point starts a decimal", result(".", "5") == "0.5")
check("a second point is ignored", result("1", ".", "5", ".", "2") == "1.52")
check("addition", result("2", "+", "3", "=") == "5")
check("subtraction", result("9", "-", "4", "=") == "5")
check("multiplication", result("6", "*", "7", "=") == "42")
check("division", result("1", "0", "/", "4", "=") == "2.5")
check("chaining operators computes as it goes", result("2", "+", "3", "*", "4", "=") == "20")
check("changing the operator before the second number replaces it", result("5", "+", "-", "2", "=") == "3")
check("dividing by zero shows an error", result("5", "/", "0", "=") == "Error")
check("the next press after an error starts over", result("5", "/", "0", "=", "7") == "7")
check("percent divides by one hundred", result("5", "0", "%") == "0.5")
check("negate flips the sign", result("8", "neg") == "-8")
check("negate twice returns", result("8", "neg", "neg") == "8")
check("backspace erases the last digit", result("1", "2", "back") == "1")
check("erasing everything shows zero", result("5", "back") == "0")
check("floating point noise is trimmed", result("0", ".", "1", "+", "0", ".", "2", "=") == "0.3")
check("clear resets", result("1", "+", "2", "C") == "0" and Engine.Operator == nil)
check("a result can be used for the next operation", result("2", "+", "2", "=", "*", "3", "=") == "12")
check("numbers stop growing past the limit", #result("1", "1", "1", "1", "1", "1", "1", "1", "1", "1", "1", "1", "1", "1", "1") == 12)

check("results keep twelve digits", result("1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "1", "2", "+", "1", "=") == "123456789013")

local calc = apps.calculator
Engine.Reset()
calc.Row, calc.Col = 2, 1
calc.Key("enter")
check("ENTER presses the highlighted button", Engine.Display == "7")
calc.Key(nil, KEY_0 + 5)
check("typing a digit works directly", Engine.Display == "75")
check("BACKSPACE erases while there is something to erase", calc.Back() == true and Engine.Display == "7")
check("BACKSPACE leaves the app when nothing is left", calc.Back() == true and calc.Back() == false)

local notes = apps.notes

check("the notes app starts empty", #notes.List == 0)
notes.Key(nil, KEY_A)
check("A asks for a new note", asked and asked.title == Phone.L("notes2.new"))
asked.submit("Shopping list\nmilk")
check("a note is saved with its first line as title", #notes.List == 1 and notes.List[1].text == "Shopping list\nmilk")

asked = nil
notes.Key("enter")
check("ENTER opens the note", notes.View == "read")
notes.Key(nil, KEY_P)
check("P pins the note", notes.List[1].pinned == true)

notes.Key(nil, KEY_E)
asked.submit("Shopping list v2")
check("E edits the note", notes.List[1].text == "Shopping list v2")

check("BACKSPACE returns to the list", notes.Back() == true and notes.View == "list" and notes.Back() == false)

notes.Key(nil, KEY_A)
asked.submit("Second")
check("pinned notes stay on top", notes.List[1].pinned == true and #notes.List == 2)

notes.Key("down")
notes.Key("enter")
notes.Key(nil, KEY_D)
check("deleting needs a confirmation", #notes.List == 2)
notes.Key(nil, KEY_D)
check("the second press deletes", #notes.List == 1 and notes.View == "list")

counter.finish()
