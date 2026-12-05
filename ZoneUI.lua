-- ZoneUI: the "Zone lists" window (/gp zones, or Shift-click the minimap button).
-- Left: mobs seen in the dungeon/zone, click Add. Right: kill list, top = first kill,
-- with icon (click to change), up/down and remove. Bottom: create a list for a
-- dungeon you haven't been to yet, and paste mob names into it.
local ADDON, GP = ...

local WHITE = "Interface\\Buttons\\WHITE8X8"
local ROW = 20
local win, viewKey
local seenRows, killRows = {}, {}

local function SmallButton(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 18)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- Scrolling list area. Returns the scroll frame and its content frame.
local function ListArea(parent, x, y, w, h, title)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(title)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", x, y - 18)
    scroll:SetSize(w, h)
    local bg = scroll:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.4)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(w, 1)
    scroll:SetScrollChild(content)
    return scroll, content
end

-- Zones in name order, with the current one always included.
local function ZoneKeys()
    local keys = {}
    for k in pairs(GP.db.zones) do table.insert(keys, k) end
    table.sort(keys, function(a, b) return GP.db.zones[a].name < GP.db.zones[b].name end)
    return keys
end

local function StepZone(step)
    local keys = ZoneKeys()
    if #keys == 0 then return end
    local pos = 1
    for i, k in ipairs(keys) do if k == viewKey then pos = i end end
    viewKey = keys[(pos - 1 + step) % #keys + 1]
    GP.RefreshZoneWindow()
end

local function ViewCurrent()
    local cz = GP.currentZone
    if cz then
        viewKey = GP.EnsureZone(cz.kind, cz.name)
    end
    GP.RefreshZoneWindow()
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function SeenRow(i)
    if seenRows[i] then return seenRows[i] end
    local r = CreateFrame("Frame", nil, win.seenContent)
    r:SetSize(260, ROW)
    r:SetPoint("TOPLEFT", 4, -(i - 1) * ROW)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", 2, 0)
    r.name:SetWidth(200)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.add = SmallButton(r, "Add", 44, function()
        GP.AddToKill(viewKey, r.entry.name, r.entry.id)
    end)
    r.add:SetPoint("RIGHT", -2, 0)
    seenRows[i] = r
    return r
end

local function KillRow(i)
    if killRows[i] then return killRows[i] end
    local r = CreateFrame("Frame", nil, win.killContent)
    r:SetSize(300, ROW)
    r:SetPoint("TOPLEFT", 4, -(i - 1) * ROW)

    r.num = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.num:SetPoint("LEFT", 2, 0)
    r.num:SetWidth(18)

    -- Icon: left-click next, right-click previous.
    r.icon = CreateFrame("Button", nil, r)
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", 22, 0)
    r.icon:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.icon.tex = r.icon:CreateTexture(nil, "ARTWORK")
    r.icon.tex:SetAllPoints()
    r.icon.tex:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    r.icon.none = r.icon:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.icon.none:SetPoint("CENTER")
    r.icon.none:SetText("#")
    r.icon:SetScript("OnClick", function(_, mouse)
        GP.CycleMarker(viewKey, r.index, mouse == "RightButton" and -1 or 1)
    end)
    r.icon:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Icon on this mob's plate")
        GameTooltip:AddLine("Click: next icon. Right-click: previous.", 1, 1, 1)
        GameTooltip:AddLine("# = show the kill number instead.", 1, 1, 1)
        GameTooltip:Show()
    end)
    r.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)

    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", 46, 0)
    r.name:SetWidth(170)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)

    r.remove = SmallButton(r, "X", 22, function() GP.RemoveKill(viewKey, r.index) end)
    r.remove:SetPoint("RIGHT", -2, 0)
    r.down = SmallButton(r, "v", 22, function() GP.MoveKill(viewKey, r.index, 1) end)
    r.down:SetPoint("RIGHT", r.remove, "LEFT", -2, 0)
    r.up = SmallButton(r, "^", 22, function() GP.MoveKill(viewKey, r.index, -1) end)
    r.up:SetPoint("RIGHT", r.down, "LEFT", -2, 0)
    killRows[i] = r
    return r
end

local function EntryLabel(e)
    if e.name and e.id then return e.name .. " |cff888888(" .. e.id .. ")|r" end
    return e.name or ("NPC " .. tostring(e.id))
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------
function GP.RefreshZoneWindow()
    if not win or not win:IsShown() then return end
    local z = viewKey and GP.db.zones[viewKey]

    if not z then
        win.zoneLabel:SetText("No zone yet - walk into one, or create a list below")
    else
        local here = GP.currentZone and GP.currentZone.key == viewKey
        win.zoneLabel:SetText(z.name .. " |cff888888(" .. z.kind .. ")|r" .. (here and "  |cff00ff00you are here|r" or ""))
    end

    -- Seen list, alphabetical. Mobs already on the kill list show "added".
    local inKill = {}
    if z then
        for _, e in ipairs(z.kill) do
            if e.id then inKill[e.id] = true end
            if e.name then inKill[e.name:lower()] = true end
        end
    end
    local seen = {}
    if z then for _, e in pairs(z.seen) do table.insert(seen, e) end end
    table.sort(seen, function(a, b) return (a.name or "") < (b.name or "") end)
    for i, e in ipairs(seen) do
        local r = SeenRow(i)
        r.entry = e
        r.name:SetText(EntryLabel(e))
        local added = (e.id and inKill[e.id]) or (e.name and inKill[e.name:lower()])
        r.add:SetEnabled(not added)
        r.add:SetText(added and "added" or "Add")
        r:Show()
    end
    for i = #seen + 1, #seenRows do seenRows[i]:Hide() end
    win.seenContent:SetHeight(math.max(1, #seen * ROW))
    win.seenEmpty:SetShown(#seen == 0)

    -- Kill list in order.
    local kill = z and z.kill or {}
    for i, e in ipairs(kill) do
        local r = KillRow(i)
        r.index = i
        r.num:SetText(i .. ".")
        r.name:SetText(EntryLabel(e))
        if e.marker and e.marker > 0 then
            SetRaidTargetIconTexture(r.icon.tex, e.marker)
            r.icon.tex:Show()
            r.icon.none:Hide()
        else
            r.icon.tex:Hide()
            r.icon.none:Show()
        end
        r.up:SetEnabled(i > 1)
        r.down:SetEnabled(i < #kill)
        r:Show()
    end
    for i = #kill + 1, #killRows do killRows[i]:Hide() end
    win.killContent:SetHeight(math.max(1, #kill * ROW))
    win.killEmpty:SetShown(#kill == 0)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function Build()
    win = CreateFrame("Frame", "GankPlatesZoneWindow", UIParent, "BasicFrameTemplateWithInset")
    win:SetSize(660, 560)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:Hide()
    table.insert(UISpecialFrames, "GankPlatesZoneWindow")

    local title = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("GankPlates - Zone lists")

    -- Zone picker
    local prev = SmallButton(win, "<", 24, function() StepZone(-1) end)
    prev:SetPoint("TOPLEFT", 14, -32)
    local nextB = SmallButton(win, ">", 24, function() StepZone(1) end)
    nextB:SetPoint("LEFT", prev, "RIGHT", 4, 0)
    local current = SmallButton(win, "Where I am", 90, ViewCurrent)
    current:SetPoint("LEFT", nextB, "RIGHT", 6, 0)
    win.zoneLabel = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    win.zoneLabel:SetPoint("LEFT", current, "RIGHT", 10, 0)
    win.zoneLabel:SetJustifyH("LEFT")

    -- Lists
    win.seenScroll, win.seenContent = ListArea(win, 14, -62, 270, 300, "Seen here (click Add)")
    win.seenEmpty = win.seenScroll:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.seenEmpty:SetPoint("TOP", 0, -10)
    win.seenEmpty:SetWidth(250)
    win.seenEmpty:SetText("Nothing seen here yet. Enemies are recorded as their plates appear.")

    win.killScroll, win.killContent = ListArea(win, 320, -62, 310, 300, "Kill list (top = first kill)")
    win.killEmpty = win.killScroll:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.killEmpty:SetPoint("TOP", 0, -10)
    win.killEmpty:SetWidth(290)
    win.killEmpty:SetText("Empty. While empty, the Everywhere list from /gp is used here.")

    -- Create a list for a dungeon/zone before you get there
    local newLabel = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    newLabel:SetPoint("TOPLEFT", 14, -392)
    newLabel:SetText("New list for a place you haven't been (name exactly as the game shows it):")
    local nameBox = CreateFrame("EditBox", nil, win, "InputBoxTemplate")
    nameBox:SetSize(240, 20)
    nameBox:SetPoint("TOPLEFT", 20, -410)
    nameBox:SetAutoFocus(false)
    local function create(kind)
        local name = nameBox:GetText():match("^%s*(.-)%s*$")
        if name == "" then return end
        viewKey = GP.EnsureZone(kind, name)
        nameBox:SetText("")
        nameBox:ClearFocus()
        GP.UpdateZone() -- in case it's where you are now
        GP.RefreshZoneWindow()
    end
    SmallButton(win, "Create dungeon list", 130, function() create("dungeon") end):SetPoint("LEFT", nameBox, "RIGHT", 8, 0)
    SmallButton(win, "Create zone list", 110, function() create("zone") end):SetPoint("LEFT", nameBox, "RIGHT", 142, 0)

    -- Paste names into the viewed list
    local pasteLabel = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pasteLabel:SetPoint("TOPLEFT", 14, -440)
    pasteLabel:SetText("Add mob names to this kill list (one per line, first kill first, Excel column OK):")
    local pasteScroll = CreateFrame("ScrollFrame", nil, win, "UIPanelScrollFrameTemplate")
    pasteScroll:SetPoint("TOPLEFT", 14, -458)
    pasteScroll:SetSize(470, 60)
    local pbg = pasteScroll:CreateTexture(nil, "BACKGROUND")
    pbg:SetAllPoints()
    pbg:SetColorTexture(0, 0, 0, 0.4)
    local paste = CreateFrame("EditBox", nil, pasteScroll)
    paste:SetMultiLine(true)
    paste:SetFontObject(ChatFontNormal)
    paste:SetWidth(460)
    paste:SetAutoFocus(false)
    paste:SetScript("OnEscapePressed", paste.ClearFocus)
    pasteScroll:SetScrollChild(paste)
    pasteScroll:EnableMouse(true)
    pasteScroll:SetScript("OnMouseDown", function() paste:SetFocus() end)
    local addNames = SmallButton(win, "Add to kill list", 120, function()
        if not viewKey or not GP.db.zones[viewKey] then return end
        for line in (paste:GetText() .. "\n"):gmatch("(.-)\n") do
            -- From Excel: keep only the first column (columns are tab-separated).
            local name = (line:match("^([^\t]*)") or ""):match("^%s*(.-)%s*$")
            if name ~= "" then
                local id = tonumber(name)
                GP.AddToKill(viewKey, not id and name or nil, id)
            end
        end
        paste:SetText("")
        paste:ClearFocus()
    end)
    addNames:SetPoint("TOPLEFT", pasteScroll, "TOPRIGHT", 30, 0)

    -- Bottom buttons
    local clear = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    clear:SetSize(130, 24)
    clear:SetPoint("BOTTOMLEFT", 12, 12)
    clear:SetText("Clear kill list")
    clear:SetScript("OnClick", function()
        local z = viewKey and GP.db.zones[viewKey]
        if z then wipe(z.kill) GP.ListChanged() end
    end)
    local close = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    close:SetSize(110, 24)
    close:SetPoint("BOTTOMRIGHT", -12, 12)
    close:SetText("Close")
    close:SetScript("OnClick", function() win:Hide() end)
end

function GP.ToggleZoneWindow()
    if not win then Build() end
    if win:IsShown() then
        win:Hide()
        return
    end
    win:Show()
    ViewCurrent()
end
