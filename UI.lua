-- UI: options window (/gp) and log viewer (/gp log).
local ADDON, GP = ...

-- A movable window with a scrolling text box. rightGap leaves room on the right.
local function MakeWindow(globalName, title, width, height, rightGap)
    local f = CreateFrame("Frame", globalName, UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    table.insert(UISpecialFrames, globalName) -- Esc closes it

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.title:SetPoint("TOP", 0, -5)
    f.title:SetText(title)

    f.help = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.help:SetPoint("TOPLEFT", 14, -30)
    f.help:SetJustifyH("LEFT")

    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -56)
    scroll:SetPoint("BOTTOMRIGHT", -(32 + (rightGap or 0)), 44)

    local bg = scroll:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.4)

    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetFontObject(ChatFontNormal)
    edit:SetWidth(width - 50 - (rightGap or 0))
    edit:SetAutoFocus(false)
    edit:SetScript("OnEscapePressed", edit.ClearFocus)
    scroll:SetScrollChild(edit)
    f.edit = edit

    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", function() edit:SetFocus() end)
    return f
end

local function MakeButton(parent, text, x, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(110, 24)
    b:SetPoint("BOTTOMLEFT", x, 12)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- Slider bound to a setting. fmt turns the value into display text.
local function MakeSlider(parent, x, y, label, key, minV, maxV, step, fmt, onChange)
    local s = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    s:SetOrientation("HORIZONTAL")
    s:SetSize(230, 16)
    s:SetPoint("TOPLEFT", x, y)
    s:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)

    s.label = s:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    s.label:SetPoint("BOTTOMLEFT", s, "TOPLEFT", 0, 2)

    s:SetScript("OnValueChanged", function(self, v)
        v = math.floor(v / step + 0.5) * step
        self.label:SetText(label .. ": " .. fmt(v))
        if self.loading then return end
        GP.db[key] = v
        GP.Safe("option:" .. key, onChange)
    end)
    s.Refresh = function(self)
        self.loading = true
        self:SetValue(GP.db[key])
        self.label:SetText(label .. ": " .. fmt(GP.db[key]))
        self.loading = false
    end
    return s
end

local function MakeCheck(parent, x, y, label, key, onChange)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    c:SetPoint("TOPLEFT", x, y)
    c.label = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.label:SetPoint("LEFT", c, "RIGHT", 2, 0)
    c.label:SetText(label)
    c:SetScript("OnClick", function(self)
        GP.db[key] = self:GetChecked() and true or false
        GP.Safe("option:" .. key, onChange or function() end)
    end)
    c.Refresh = function(self) self:SetChecked(GP.db[key]) end
    return c
end

---------------------------------------------------------------------------
-- Options window
---------------------------------------------------------------------------
local options
local controls = {}

local function SaveList()
    local list = {}
    for line in (options.edit:GetText() .. "\n"):gmatch("(.-)\n") do
        local entry = line:match("^%s*(.-)%s*$")
        if entry ~= "" then table.insert(list, entry) end
    end
    GP.db.mobList = list
    GP.RebuildLookup()
    GP.RematchAll()
    GP.UpdateMacro()
    GP.Log("INFO", "list:saved", #list .. " mobs")
    GP.Say("saved " .. #list .. " mobs" .. (InCombatLockdown() and " (macro updates after combat)" or ""))
end

local pct = function(v) return math.floor(v * 100 + 0.5) .. "%" end
local num = function(v) return tostring(v) end

local function BuildOptions()
    options = MakeWindow("GankPlatesOptions", "GankPlates " .. GP.version, 640, 590, 290)
    options.help:SetText("Kill list: one mob per line, first kill at the top. Name or NPC ID.")
    MakeButton(options, "Save list", 12, SaveList)
    MakeButton(options, "Close", 128, function() options:Hide() end)

    local x, y = 360, -70
    local layout = function() GP.ApplyLayoutAll() end
    local target = function() GP.UpdateTarget() end
    local function slider(...)
        table.insert(controls, MakeSlider(options, x, y, ...))
        y = y - 42
    end
    local function check(...)
        table.insert(controls, MakeCheck(options, x - 4, y, ...))
        y = y - 26
    end

    slider("Non-target opacity", "nonTargetAlpha", 0.1, 1, 0.05, pct, target)
    slider("Health box width", "healthWidth", 80, 250, 5, num, layout)
    slider("Health box height", "healthHeight", 6, 30, 1, num, layout)
    slider("Cast box height", "castHeight", 8, 30, 1, num, layout)
    slider("Name size", "nameFontSize", 8, 24, 1, num, layout)
    slider("Target name size", "targetNameFontSize", 8, 28, 1, num, layout)
    slider("Cast text size", "castFontSize", 8, 20, 1, num, layout)
    y = y + 6
    check("Only dim when I have a target", "dimOnlyWithTarget", target)
    check("Never dim kill-list mobs", "keepListBright", target)
    check("Never dim casting mobs", "keepCastersBright", target)
    check("Kill-order markers (only you see them)", "showListMarkers", function() GP.RematchAll() end)
    check("Hide Blizzard plate (/reload to undo)", "hideBlizzardPlate")
    check("Debug log to chat", "debugToChat")
end

function GP.ToggleOptions()
    if not options then BuildOptions() end
    if options:IsShown() then
        options:Hide()
        return
    end
    options.edit:SetText(table.concat(GP.db.mobList, "\n"))
    for _, c in ipairs(controls) do c:Refresh() end
    options:Show()
end

---------------------------------------------------------------------------
-- Log window: counts summary first, then the log lines. Ctrl+A, Ctrl+C to copy.
---------------------------------------------------------------------------
local logWin

local function LogText()
    local log = GankPlatesLog
    local keys = {}
    for k in pairs(log.stats) do table.insert(keys, k) end
    table.sort(keys)
    local out = { "== Counts ==" }
    for _, k in ipairs(keys) do table.insert(out, k .. " = " .. log.stats[k]) end
    table.insert(out, "")
    table.insert(out, "== Log ==")
    for _, line in ipairs(log.lines) do table.insert(out, line) end
    return table.concat(out, "\n")
end

function GP.ToggleLog()
    if not logWin then
        logWin = MakeWindow("GankPlatesLogWindow", "GankPlates - Log", 620, 480)
        logWin.help:SetText("Click the text, Ctrl+A then Ctrl+C to copy. Saved to disk on /reload or logout.")
        MakeButton(logWin, "Refresh", 12, function() logWin.edit:SetText(LogText()) end)
        MakeButton(logWin, "Clear log", 128, function()
            GankPlatesLog.lines, GankPlatesLog.stats = {}, {}
            logWin.edit:SetText(LogText())
        end)
        MakeButton(logWin, "Close", 244, function() logWin:Hide() end)
    end
    if logWin:IsShown() then
        logWin:Hide()
    else
        logWin.edit:SetText(LogText())
        logWin:Show()
    end
end
