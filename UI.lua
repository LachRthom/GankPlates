-- UI: mob list window (/gp) and log viewer window (/gp log).
local ADDON, GP = ...

local function MakeWindow(globalName, title, width, height)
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
    scroll:SetPoint("TOPLEFT", 12, -50)
    scroll:SetPoint("BOTTOMRIGHT", -32, 44)

    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetFontObject(ChatFontNormal)
    edit:SetWidth(width - 50)
    edit:SetAutoFocus(false)
    edit:SetScript("OnEscapePressed", edit.ClearFocus)
    scroll:SetScrollChild(edit)
    f.edit = edit

    -- Clicking anywhere in the box focuses it.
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

---------------------------------------------------------------------------
-- Mob list window
---------------------------------------------------------------------------
local options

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

function GP.ToggleOptions()
    if not options then
        options = MakeWindow("GankPlatesOptions", "GankPlates - Kill list", 360, 420)
        options.help:SetText("One mob per line, first kill at the top.\nName or NPC ID.")
        MakeButton(options, "Save", 12, SaveList)
        MakeButton(options, "Close", 128, function() options:Hide() end)
    end
    if options:IsShown() then
        options:Hide()
    else
        options.edit:SetText(table.concat(GP.db.mobList, "\n"))
        options:Show()
    end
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
