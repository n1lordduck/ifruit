local Phone = DuckIFruit
local D = Phone.Draw

local MAX_DIGITS = 12
local RESULT_FORMAT = "%.12g"

local Engine = { Display = "0", Accumulator = nil, Operator = nil, Fresh = true, Failed = false }

Phone.Calculator = Engine

local OPERATORS = { ["+"] = true, ["-"] = true, ["*"] = true, ["/"] = true }

local function format(value)
    if value ~= value or value == math.huge or value == -math.huge then return nil end

    local text = string.format(RESULT_FORMAT, value)

    return text == "-0" and "0" or text
end

local function compute(left, operator, right)
    if operator == "+" then return left + right end
    if operator == "-" then return left - right end
    if operator == "*" then return left * right end
    if operator == "/" and right ~= 0 then return left / right end

    return nil
end

function Engine.Reset()
    Engine.Display = "0"
    Engine.Accumulator = nil
    Engine.Operator = nil
    Engine.Fresh = true
    Engine.Failed = false
end

local function fail()
    Engine.Reset()
    Engine.Display = "Error"
    Engine.Failed = true
end

local function pressDigit(digit)
    if Engine.Fresh or Engine.Display == "0" then
        Engine.Display = digit
    elseif #Engine.Display < MAX_DIGITS then
        Engine.Display = Engine.Display .. digit
    end

    Engine.Fresh = false
end

local function pressPoint()
    if Engine.Fresh then
        Engine.Display = "0."
        Engine.Fresh = false
    elseif not string.find(Engine.Display, ".", 1, true) and #Engine.Display < MAX_DIGITS then
        Engine.Display = Engine.Display .. "."
    end
end

local function resolve()
    local result = compute(Engine.Accumulator, Engine.Operator, tonumber(Engine.Display))
    local text = result and format(result)

    if not text then
        fail()
        return false
    end

    Engine.Display = text

    return true
end

local function pressOperator(operator)
    if Engine.Operator and not Engine.Fresh then
        if not resolve() then return end
    end

    Engine.Accumulator = tonumber(Engine.Display)
    Engine.Operator = operator
    Engine.Fresh = true
end

local function pressEquals()
    if not Engine.Operator then return end

    local ok = resolve()

    Engine.Accumulator = nil
    Engine.Operator = nil
    Engine.Fresh = true

    return ok
end

local function pressBack()
    if Engine.Fresh then return end

    Engine.Display = string.sub(Engine.Display, 1, -2)

    if Engine.Display == "" or Engine.Display == "-" then
        Engine.Display = "0"
        Engine.Fresh = true
    end
end

local function pressNegate()
    if Engine.Display == "0" then return end

    Engine.Display = string.sub(Engine.Display, 1, 1) == "-" and string.sub(Engine.Display, 2) or "-" .. Engine.Display
end

local function pressPercent()
    local text = format(tonumber(Engine.Display) / 100)

    if text then
        Engine.Display = text
        Engine.Fresh = true
    end
end

---@param token string a digit, ".", an operator, "=", "C", "neg", "%" or "back"
function Engine.Press(token)
    if Engine.Failed then Engine.Reset() end

    if string.match(token, "^%d$") then pressDigit(token) end
    if token == "." then pressPoint() end
    if OPERATORS[token] then pressOperator(token) end
    if token == "=" then pressEquals() end
    if token == "C" then Engine.Reset() end
    if token == "neg" then pressNegate() end
    if token == "%" then pressPercent() end
    if token == "back" then pressBack() end
end

---@return boolean true when there is something to erase with BACKSPACE
function Engine.CanErase()
    return not Engine.Fresh and not Engine.Failed
end

local COLS = 4
local KEYPAD = {
    { "C", "neg", "%", "/" },
    { "7", "8", "9", "*" },
    { "4", "5", "6", "-" },
    { "1", "2", "3", "+" },
    { "0", "0", ".", "=" },
}

local LABELS = { neg = "+/-", ["*"] = "x", ["/"] = "/" }

local BUTTON_R = 38
local GRID_TOP = 330
local ROW_STEP = 92
local COL_STEP = 92

local Calc = {
    Name = "app.calculator",
    Order = 12,
    Color = Color(255, 150, 40),
    FullScreen = false,
    StatusDark = false,
    Row = 2,
    Col = 1,
}

local BACKGROUND = Color(18, 18, 22)
local NUMBER_COLOR = Color(60, 60, 68)
local FUNCTION_COLOR = Color(150, 150, 160)
local OPERATOR_COLOR = Color(255, 150, 40)
local SELECT_RING = Color(255, 255, 255)

local function buttonStyle(token)
    if OPERATORS[token] or token == "=" then return OPERATOR_COLOR, color_white end
    if token == "C" or token == "neg" or token == "%" then return FUNCTION_COLOR, Color(0, 0, 0) end

    return NUMBER_COLOR, color_white
end

local function buttonPosition(row, col, w)
    local x = w / 2 + (col - (COLS + 1) / 2) * COL_STEP

    return x, GRID_TOP + (row - 1) * ROW_STEP
end

local function isWide(row, col)
    return row == #KEYPAD and col == 1
end

local function isSelected(row, col)
    if row ~= Calc.Row then return false end

    if isWide(row, col) then return Calc.Col <= 2 end

    return col == Calc.Col
end

local function drawButton(row, col, w)
    if row == #KEYPAD and col == 2 then return end

    local token = KEYPAD[row][col]
    local x, y = buttonPosition(row, col, w)
    local fill, text = buttonStyle(token)
    local wide = isWide(row, col)
    local width = wide and COL_STEP + BUTTON_R * 2 or BUTTON_R * 2

    if wide then
        D.Round(x - BUTTON_R, y - BUTTON_R, width, BUTTON_R * 2, BUTTON_R, fill)
        x = x + COL_STEP / 2
    else
        D.Circle(x, y, BUTTON_R, fill, 28)
    end

    if isSelected(row, col) then
        surface.SetDrawColor(SELECT_RING)
        surface.DrawOutlinedRect(x - width / 2 - 3, y - BUTTON_R - 3, width + 6, BUTTON_R * 2 + 6, 2)
    end

    D.Text(LABELS[token] or token, "IFruit_22B", x, y, text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

local function drawDisplay(w)
    local font = #Engine.Display > 9 and "IFruit_30B" or "IFruit_44B"

    if Engine.Operator then
        D.Text(string.format("%s %s", format(Engine.Accumulator) or "", LABELS[Engine.Operator] or Engine.Operator), "IFruit_18B", w - 28, 140, FUNCTION_COLOR, TEXT_ALIGN_RIGHT)
    end

    D.Text(Engine.Display, font, w - 28, 190, color_white, TEXT_ALIGN_RIGHT)
end

function Calc.Draw(w, h)
    D.Rect(0, 0, w, h, BACKGROUND)
    drawDisplay(w)

    for row, line in ipairs(KEYPAD) do
        for col in ipairs(line) do drawButton(row, col, w) end
    end
end

Calc.Hints = {
    { "hint.calcPress", "ENTER" },
    { "hint.calcType", "0-9" },
    { "hint.move", "key.arrows" },
    { "hint.lockErase", "BACKSPACE" },
}

local DIRECT_KEYS = {}

local function bind(constantName, token)
    local code = rawget(_G, constantName)

    if code then DIRECT_KEYS[code] = token end
end

for digit = 0, 9 do
    bind("KEY_" .. digit, tostring(digit))
    bind("KEY_PAD_" .. digit, tostring(digit))
end

bind("KEY_PERIOD", ".")
bind("KEY_PAD_DECIMAL", ".")
bind("KEY_PAD_PLUS", "+")
bind("KEY_PAD_MINUS", "-")
bind("KEY_MINUS", "-")
bind("KEY_PAD_MULTIPLY", "*")
bind("KEY_PAD_DIVIDE", "/")
bind("KEY_SLASH", "/")
bind("KEY_EQUAL", "=")
bind("KEY_C", "C")

local function moveCursor(name)
    local rows = #KEYPAD

    if name == "up" then Calc.Row = math.max(1, Calc.Row - 1) end
    if name == "down" then Calc.Row = math.min(rows, Calc.Row + 1) end
    if name == "left" then Calc.Col = math.max(1, Calc.Col - 1) end
    if name == "right" then Calc.Col = math.min(COLS, Calc.Col + 1) end

    Calc.Col = math.min(Calc.Col, #KEYPAD[Calc.Row])
end

function Calc.Key(name, key)
    if name == "enter" then
        Engine.Press(KEYPAD[Calc.Row][Calc.Col])
        return
    end

    if name then
        moveCursor(name)
        return
    end

    local token = DIRECT_KEYS[key]

    if token then Engine.Press(token) end
end

function Calc.Back()
    if not Engine.CanErase() then return false end

    Engine.Press("back")

    return true
end

Phone.RegisterApp("calculator", Calc)
