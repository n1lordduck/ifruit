local Phone = DuckIFruit
local D = Phone.Draw
local C = Phone.Colors

local DEFAULT_MAX_LENGTH = 120
local CANCEL_DELAY = 0.35

function Phone.CancelInput()
    local input = Phone.Input

    if not input then return end

    Phone.Input = nil
    Phone.InputClosedAt = RealTime()

    if IsValid(input.panel) then
        input.panel:Remove()
    end

    if input.onCancel then
        input.onCancel()
    end
end

function Phone.SubmitInput()
    local input = Phone.Input

    if not input then return end

    local text = ""

    if IsValid(input.panel) then
        text = string.sub(input.panel:GetValue(), 1, input.max)
        input.panel:Remove()
    end

    Phone.Input = nil
    Phone.InputClosedAt = RealTime()

    if input.onSubmit then
        input.onSubmit(string.Trim(text))
    end
end

local function limitLength(panel, maxLength)
    local text = panel:GetValue()

    if #text <= maxLength then return end

    panel:SetText(string.sub(text, 1, maxLength))
    panel:SetCaretPos(maxLength)
end

local function createHiddenPanel(defaultText)
    local panel = vgui.Create("DTextEntry")

    panel:SetSize(2, 2)
    panel:SetPos(0, 0)
    panel:SetAlpha(0)
    panel:SetText(defaultText or "")

    panel:MakePopup()
    panel:SetMouseInputEnabled(false)
    panel:SetKeyboardInputEnabled(true)
    panel:RequestFocus()

    return panel
end

---@param title string
---@param defaultText string|nil
---@param maxLength number|nil
---@param onSubmit function
---@param onCancel function|nil
function Phone.AskText(title, defaultText, maxLength, onSubmit, onCancel)
    Phone.CancelInput()

    local maxChars = maxLength or DEFAULT_MAX_LENGTH
    local panel = createHiddenPanel(defaultText)

    local input = {
        title = title,
        max = maxChars,
        panel = panel,
        onSubmit = onSubmit,
        onCancel = onCancel,
        lastChange = CurTime(),
    }

    panel.OnEnter = function()
        Phone.SubmitInput()
    end

    panel.OnChange = function(self)
        input.lastChange = CurTime()
        limitLength(self, maxChars)
    end

    panel.OnKeyCode = function(self, code)
        local isEmpty = #self:GetValue() == 0
        local waited = CurTime() - input.lastChange > CANCEL_DELAY

        if code == KEY_BACKSPACE and isEmpty and waited then
            Phone.CancelInput()
        end
    end

    Phone.Input = input
end

---@param w number
---@param h number
function Phone.DrawTextInput(w, h)
    local input = Phone.Input

    if not input then return end

    if not IsValid(input.panel) then
        Phone.Input = nil
        return
    end

    local boxHeight = 210
    local boxY = h - boxHeight - 30
    local text = input.panel:GetValue()
    local caret = (CurTime() % 1 < 0.55) and "|" or " "
    local lines = D.Wrap(text .. caret, "IFruit_18B", w - 90)
    local firstLine = math.max(1, #lines - 4)

    D.Rect(0, 0, w, h, Color(0, 0, 0, 130))
    D.Round(16, boxY, w - 32, boxHeight, 26, C.card)
    D.Text(input.title, "IFruit_15B", 38, boxY + 18, C.text)

    for i = firstLine, #lines do
        D.Text(lines[i], "IFruit_18B", 38, boxY + 52 + (i - firstLine) * 28, C.text)
    end

    D.Text(#text .. "/" .. input.max, "IFruit_11", w - 38, boxY + boxHeight - 26, C.muted, TEXT_ALIGN_RIGHT)
end
