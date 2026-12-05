-- UI: options window (/gp) and log viewer (/gp log).
local ADDON, GP = ...

-- A movable window with a scrolling text box. rightGap leaves room on the right.
local function MakeWindow(globalName, title, width, height, rightGap, noEdit)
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

    if noEdit then return f end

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
-- Wireframe preview: hover an option to see a sketch of a plate with the
-- part it changes highlighted in yellow.
---------------------------------------------------------------------------
local WHITE = "Interface\\Buttons\\WHITE8X8"
local GREY = { 0.45, 0.45, 0.45 }
local HILITE = { 1, 0.82, 0 }

-- What each option says and which sketch parts it lights up.
local TIPS = {
    nonTargetAlpha     = { "How see-through mobs are when they aren't your target.", { "other" }, "nonTargetAlpha" },
    targetAlpha        = { "How see-through your current target is.", { "name", "health", "cast", "target" } },
    healthWidth        = { "Width of the health box. The cast box, combo row and status row match it.", { "health", "cast", "combo", "auras" } },
    healthHeight       = { "Height of the health box. Also sizes the % text and raid marker.", { "health", "raid" } },
    castHeight         = { "Height of the cast box, spell icon and Kick icon.", { "cast", "icon", "kick" } },
    nameFontSize       = { "Name text size on plates that aren't your target.", { "otherName" } },
    targetNameFontSize = { "Name text size on your target.", { "name" } },
    castFontSize       = { "Spell name and time-left text in the cast box.", { "cast" } },
    auraSize           = { "Size of the status icons. Their timer text scales with them.", { "auras" } },
    auraMax            = { "Most status icons shown on one plate.", { "auras" } },
    nameBelow          = { "Off: name above the health box, status icons below.\nOn: name below, status icons above.", { "name", "auras" } },
    showAuras          = { "Status icons with countdown timers on enemy plates.", { "auras" } },
    auraCC             = { "Crowd control on the mob (stuns, fears, incapacitates) from anyone. Shown first.", { "auras" } },
    auraMine           = { "Your own debuffs on the mob: DoTs, poisons, bleeds.", { "auras" } },
    auraOnlyTarget     = { "Status icons only on your current target, to keep other plates clean.", { "auras" } },
    dimOnlyWithTarget  = { "On: nothing fades until you have a target. Off: plates fade even with no target.", { "other" } },
    keepCastersBright  = { "Mobs that are casting never fade, so you don't miss a kick.", { "other" } },
    showComboPoints    = { "Combo point pips under your target's health box. Shown once you have points.", { "combo" } },
    useThreatColors    = { "Health box colour shows your threat on mobs fighting you: safe, close to pulling, or attacking you.", { "health" } },
    hideBlizzardPlate  = { "Hides Blizzard's own plate art so only these boxes show. /reload to bring it back.", { "health", "cast", "name" } },
    debugToChat        = { "Prints log lines to chat as they happen. For testing only.", {} },
    showMinimapButton  = { "Button on the minimap edge. Left-click: options. Right-click: log. Drag to move.", {} },
    ["color:kickable"]      = { "Cast box: mob is casting and you can kick it.", { "cast" } },
    ["color:important"]     = { "Cast box: a cast Blizzard marks as important.", { "cast" } },
    ["color:kickCD"]        = { "Cast box: your Kick is on cooldown.", { "cast", "kick" } },
    ["color:readyInTime"]   = { "Cast box: Kick is on cooldown but will be back before the cast ends.", { "cast", "kick" } },
    ["color:outOfRange"]    = { "Cast box: you're too far away to kick.", { "cast" } },
    ["color:notKickable"]   = { "Cast box: this cast can't be interrupted.", { "cast" } },
    ["color:hostile"]       = { "Health box: enemy (not fighting you, or threat colours off).", { "health" } },
    ["color:neutral"]       = { "Health box: neutral mob.", { "health" } },
    ["color:tapped"]        = { "Health box: claimed by a player outside your group (you won't get credit).", { "health" } },
    ["color:threatSafe"]    = { "Health box: fighting, but you don't have its attention.", { "health" } },
    ["color:threatWarning"] = { "Health box: you're close to pulling it onto you.", { "health" } },
    ["color:threatAggro"]   = { "Health box: it's attacking you.", { "health" } },
    ["color:targetGlow"]    = { "White box around your current target.", { "target" } },
}

local preview

local function Box(parent, w, h, x, y, text)
    local b = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    b:SetSize(w, h)
    b:SetPoint("TOPLEFT", x, y)
    b:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
    if text then
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.text:SetPoint("CENTER")
        b.text:SetText(text)
    end
    return b
end

local function BuildPreview()
    preview = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    preview:SetSize(270, 170)
    preview:SetFrameStrata("TOOLTIP")
    preview:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    preview:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
    preview:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)

    preview.title = preview:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    preview.title:SetPoint("TOPLEFT", 8, -8)
    preview.desc = preview:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    preview.desc:SetPoint("TOPLEFT", 8, -26)
    preview.desc:SetWidth(254)
    preview.desc:SetJustifyH("LEFT")

    -- Sketch of your target (left) and another mob (right).
    local p = {}
    p.name   = Box(preview, 90, 12, 40, -80, "Target name")
    p.aura1  = Box(preview, 12, 12, 36, -64)
    p.aura2  = Box(preview, 12, 12, 50, -64)
    p.aura3  = Box(preview, 12, 12, 64, -64)
    p.health = Box(preview, 120, 12, 36, -97, "75%")
    p.raid   = Box(preview, 12, 12, 160, -97)
    p.combo  = Box(preview, 120, 5, 36, -111)
    p.cast   = Box(preview, 120, 12, 36, -118, "Spell        1.3")
    p.icon   = Box(preview, 12, 12, 22, -118)
    p.kick   = Box(preview, 12, 12, 158, -118)
    p.target = Box(preview, 126, 18, 33, -94) -- white target glow
    p.target:SetBackdropBorderColor(1, 1, 1, 0.5)

    p.other = CreateFrame("Frame", nil, preview)
    p.other:SetSize(80, 40)
    p.other:SetPoint("TOPLEFT", 182, -84)
    p.otherName = Box(p.other, 70, 10, 5, 0, "Other mob")
    p.otherHealth = Box(p.other, 70, 9, 5, -13, "40%")
    preview.parts = p
    preview:Hide()
end

local function SetPartColor(box, c)
    box:SetBackdropBorderColor(c[1], c[2], c[3], 1)
    if box.text then box.text:SetTextColor(c[1], c[2], c[3]) end
end

local function ShowPreview(owner, label, key)
    if not preview then BuildPreview() end
    local tip = TIPS[key]
    if not tip then return end
    local p = preview.parts
    local lit = {}
    for _, name in ipairs(tip[2]) do lit[name] = true end

    for _, name in ipairs({ "name", "health", "raid", "combo", "cast", "icon", "kick" }) do
        SetPartColor(p[name], lit[name] and HILITE or GREY)
    end
    for _, name in ipairs({ "aura1", "aura2", "aura3" }) do
        SetPartColor(p[name], lit.auras and HILITE or GREY)
    end
    SetPartColor(p.otherName, (lit.other or lit.otherName) and HILITE or GREY)
    SetPartColor(p.otherHealth, lit.other and HILITE or GREY)
    SetPartColor(p.target, lit.target and HILITE or { 1, 1, 1 })
    -- The other mob shows the opacity this option sets, so sliders preview live.
    preview.alphaKey = tip[3] or "nonTargetAlpha"
    p.other:SetAlpha(GP.db[preview.alphaKey])

    preview.title:SetText(label)
    preview.desc:SetText(tip[1])
    preview:ClearAllPoints()
    preview:SetPoint("TOPLEFT", owner:GetParent(), "TOPRIGHT", 6, select(5, owner:GetPoint(1)) + 10)
    preview:Show()
end

local function AttachTip(control, label, key)
    control:HookScript("OnEnter", function(self) GP.Safe("preview", ShowPreview, self, label, key) end)
    control:HookScript("OnLeave", function() if preview then preview:Hide() end end)
    -- Moving a slider updates the live opacity in the sketch.
    if key == "nonTargetAlpha" then
        control:HookScript("OnValueChanged", function(self)
            if preview and preview:IsShown() then preview.parts.other:SetAlpha(GP.db[key]) end
        end)
    end
end

-- Colour square that opens Blizzard's colour picker.
local function MakeSwatch(parent, x, y, label, colorKey)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(16, 16)
    b:SetPoint("TOPLEFT", x, y)
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    b:SetBackdropBorderColor(0, 0, 0, 1)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("LEFT", b, "RIGHT", 6, 0)
    b.label:SetText(label)
    b.Refresh = function(self)
        local c = GP.colors[colorKey]
        self:SetBackdropColor(c[1], c[2], c[3], 1)
    end
    local function apply(r, g, bl)
        GP.colors[colorKey] = { r, g, bl }
        GP.db.colors[colorKey] = { r, g, bl }
        b:Refresh()
        GP.Safe("refreshColors", GP.RefreshColors)
    end
    b:SetScript("OnClick", function()
        if not (ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow) then
            GP.Log("WARN", "colorPicker:missing")
            return
        end
        local c = GP.colors[colorKey]
        local old = { c[1], c[2], c[3] }
        ColorPickerFrame:SetupColorPickerAndShow({
            r = c[1], g = c[2], b = c[3], hasOpacity = false,
            swatchFunc = function() apply(ColorPickerFrame:GetColorRGB()) end,
            cancelFunc = function() apply(old[1], old[2], old[3]) end,
        })
    end)
    return b
end

---------------------------------------------------------------------------
-- Options window
---------------------------------------------------------------------------
local options
local controls = {}

local pct = function(v) return math.floor(v * 100 + 0.5) .. "%" end
local num = function(v) return tostring(v) end

local function BuildOptions()
    options = MakeWindow("GankPlatesOptions", "GankPlates " .. GP.version, 600, 740, nil, true)
    options.help:SetText("Hover an option to see what it changes.")
    local close = CreateFrame("Button", nil, options, "UIPanelButtonTemplate")
    close:SetSize(110, 24)
    close:SetPoint("BOTTOMRIGHT", -12, 12)
    close:SetText("Close")
    close:SetScript("OnClick", function() options:Hide() end)

    local x, y = 24, -60
    local layout = function() GP.ApplyLayoutAll() GP.UpdateAurasAll() end
    local target = function() GP.UpdateTarget() end
    local colours = function() GP.RefreshColors() end
    local auras = function() GP.ApplyLayoutAll() GP.UpdateAurasAll() end
    local function slider(label, key, ...)
        local c = MakeSlider(options, x, y - 10, label, key, ...)
        AttachTip(c, label, key)
        table.insert(controls, c)
        y = y - 42
    end
    local function check(label, key, ...)
        local c = MakeCheck(options, x - 4, y, label, key, ...)
        AttachTip(c, label, key)
        table.insert(controls, c)
        y = y - 26
    end
    local function header(text)
        local h = options:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        h:SetPoint("TOPLEFT", x - 2, y)
        h:SetText(text)
        y = y - 20
    end

    -- Column 1: opacity, sizes, general
    header("Opacity and size")
    slider("Non-target opacity", "nonTargetAlpha", 0.1, 1, 0.05, pct, target)
    slider("Target opacity", "targetAlpha", 0.1, 1, 0.05, pct, target)
    slider("Health box width", "healthWidth", 80, 250, 5, num, layout)
    slider("Health box height", "healthHeight", 6, 30, 1, num, layout)
    slider("Cast box height", "castHeight", 8, 30, 1, num, layout)
    slider("Name size", "nameFontSize", 8, 24, 1, num, layout)
    slider("Target name size", "targetNameFontSize", 8, 28, 1, num, layout)
    slider("Cast text size", "castFontSize", 8, 20, 1, num, layout)
    slider("Status icon size", "auraSize", 10, 32, 1, num, auras)
    slider("Status icons per plate", "auraMax", 1, 12, 1, num, auras)
    y = y + 4
    check("Only dim when I have a target", "dimOnlyWithTarget", target)
    check("Never dim casting mobs", "keepCastersBright", target)
    check("Hide Blizzard plate (/reload to undo)", "hideBlizzardPlate")
    check("Minimap button", "showMinimapButton", function() GP.UpdateMinimapButton() end)
    check("Debug log to chat", "debugToChat")

    -- Column 2: layout, status icons, combat, colours
    x, y = 320, -60
    header("Layout")
    check("Name below health box (status icons above)", "nameBelow", auras)
    y = y - 6
    header("Status icons (with timers)")
    check("Show status icons", "showAuras", auras)
    check("Crowd control (from anyone)", "auraCC", auras)
    check("My debuffs (DoTs, poisons)", "auraMine", auras)
    check("Only on my target", "auraOnlyTarget", auras)
    y = y - 6
    header("Combat")
    check("Threat colours on health box", "useThreatColors", colours)
    check("Combo points on target", "showComboPoints", target)
    y = y - 6
    header("Colours (click to change)")
    local swatches = {
        { "Cast: can kick", "kickable" },
        { "Cast: important", "important" },
        { "Cast: Kick on cooldown", "kickCD" },
        { "Cast: Kick back in time", "readyInTime" },
        { "Cast: out of range", "outOfRange" },
        { "Cast: can't kick", "notKickable" },
        { "Health: enemy", "hostile" },
        { "Health: neutral", "neutral" },
        { "Health: claimed by others", "tapped" },
        { "Threat: safe", "threatSafe" },
        { "Threat: close to pulling", "threatWarning" },
        { "Threat: attacking you", "threatAggro" },
        { "Target box", "targetGlow" },
    }
    for _, sw in ipairs(swatches) do
        local b = MakeSwatch(options, x, y, sw[1], sw[2])
        AttachTip(b, sw[1], "color:" .. sw[2])
        table.insert(controls, b)
        y = y - 22
    end
    y = y - 6
    local reset = CreateFrame("Button", nil, options, "UIPanelButtonTemplate")
    reset:SetSize(130, 22)
    reset:SetPoint("TOPLEFT", x, y)
    reset:SetText("Reset colours")
    reset:SetScript("OnClick", function()
        wipe(GP.db.colors)
        for k, c in pairs(GP.colorDefaults) do GP.colors[k] = { c[1], c[2], c[3] } end
        for _, c in ipairs(controls) do c:Refresh() end
        GP.Safe("refreshColors", GP.RefreshColors)
    end)
end

function GP.ToggleOptions()
    if not options then BuildOptions() end
    if options:IsShown() then
        options:Hide()
        return
    end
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
