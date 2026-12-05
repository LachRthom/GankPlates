-- Plates: our own simple plate on each enemy (health box, name, raid marker,
-- list border, target glow, dimming). Blizzard's plate art is hidden.
local ADDON, GP = ...

GP.plates = {}      -- unit token ("nameplate3") -> our overlay frame
GP.listLookup = {}  -- lower-case name or NPC ID -> position in the kill list

local WHITE = "Interface\\Buttons\\WHITE8X8"

---------------------------------------------------------------------------
-- Kill list matching
---------------------------------------------------------------------------
-- Rebuilds name/ID matching from the active kill list (zone list or Everywhere).
function GP.RebuildLookup()
    wipe(GP.listLookup)
    GP.activeEntries = GP.ActiveList()
    for i, e in ipairs(GP.activeEntries) do
        if e.id then GP.listLookup[e.id] = GP.listLookup[e.id] or i end
        if e.name then
            local key = e.name:lower()
            GP.listLookup[key] = GP.listLookup[key] or i
        end
    end
end

-- Position in the kill list by name, then NPC ID. Nil if not listed or hidden.
function GP.MatchList(unit, name)
    if type(name) ~= "nil" and not GP.IsSecret(name) then
        local idx = GP.listLookup[name:lower()]
        if idx then return idx end
    end
    local guid = UnitGUID(unit)
    GP.Probe("guid", guid)
    if type(guid) ~= "nil" and not GP.IsSecret(guid) then
        local npcID = tonumber((select(6, strsplit("-", guid))))
        GP.Probe("npcID", npcID)
        if npcID then return GP.listLookup[npcID] end
    end
    return nil
end

---------------------------------------------------------------------------
-- Building blocks
---------------------------------------------------------------------------
-- 1 pixel black outline around a frame.
function GP.AddOutline(frame)
    local b = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    b:SetPoint("TOPLEFT", -1, 1)
    b:SetPoint("BOTTOMRIGHT", 1, -1)
    b:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
    b:SetBackdropBorderColor(0, 0, 0, 1)
    b:SetFrameLevel(frame:GetFrameLevel())
    return b
end

local function MakeBorder(parent, anchor, size, gap, color)
    local b = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    b:SetPoint("TOPLEFT", anchor, "TOPLEFT", -gap, gap)
    b:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", gap, -gap)
    b:SetBackdrop({ edgeFile = WHITE, edgeSize = size })
    b:SetBackdropBorderColor(color[1], color[2], color[3], 1)
    b:Hide()
    return b
end

local function GetOverlay(plate)
    if plate.GankPlates then return plate.GankPlates end
    local o = CreateFrame("Frame", nil, plate)
    o:SetAllPoints(plate)
    o:SetFrameLevel(plate:GetFrameLevel() + 10)
    o.plate = plate

    -- Health box
    o.health = CreateFrame("StatusBar", nil, o)
    o.health:SetPoint("CENTER", o, "CENTER", 0, 0)
    o.health:SetStatusBarTexture(WHITE)
    o.health.bg = o.health:CreateTexture(nil, "BACKGROUND")
    o.health.bg:SetAllPoints()
    o.health.bg:SetColorTexture(unpack(GP.colors.healthBg))
    GP.AddOutline(o.health)
    o.health.pct = o.health:CreateFontString(nil, "OVERLAY")
    o.health.pct:SetPoint("CENTER")
    o.anchor = o.health

    -- Name above the health box
    o.name = o:CreateFontString(nil, "OVERLAY")
    o.name:SetPoint("BOTTOM", o.health, "TOP", 0, 3)

    -- Kill-order marker (drawn by us, only you see it), left of the health box
    o.mark = o:CreateTexture(nil, "OVERLAY")
    o.mark:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    o.mark:SetPoint("RIGHT", o.health, "LEFT", -4, 0)
    o.mark:Hide()

    -- Kill-order number, used when there are more list mobs than markers
    o.prio = o:CreateFontString(nil, "OVERLAY")
    o.prio:SetPoint("RIGHT", o.health, "LEFT", -4, 0)
    o.prio:SetTextColor(1, 0.82, 0)

    -- Real raid marker (placed by someone in your group), right of the health box
    o.raid = o:CreateTexture(nil, "OVERLAY")
    o.raid:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    o.raid:SetPoint("LEFT", o.health, "RIGHT", 4, 0)
    o.raid:Hide()

    o.listBorder = MakeBorder(o, o.health, 2, 2, GP.colors.listBorder)
    o.targetGlow = MakeBorder(o, o.health, 2, 5, GP.colors.targetGlow)

    GP.CreateCastBar(o)
    plate.GankPlates = o
    GP.ApplyLayout(o)
    return o
end

-- Sizes and fonts from settings. Called on create and when sliders move.
function GP.ApplyLayout(o)
    local db = GP.db
    o.health:SetSize(db.healthWidth, db.healthHeight)
    o.health.pct:SetFont(STANDARD_TEXT_FONT, math.max(8, db.healthHeight - 2), "OUTLINE")
    o.prio:SetFont(STANDARD_TEXT_FONT, db.nameFontSize + 3, "THICKOUTLINE")
    o.raid:SetSize(db.healthHeight + 6, db.healthHeight + 6)
    o.mark:SetSize(db.healthHeight + 10, db.healthHeight + 10)
    o.name:SetFont(STANDARD_TEXT_FONT, o.isTarget and db.targetNameFontSize or db.nameFontSize, "OUTLINE")
    GP.LayoutCastBar(o)
end

function GP.ApplyLayoutAll()
    for _, o in pairs(GP.plates) do GP.ApplyLayout(o) end
    GP.UpdateTarget()
end

---------------------------------------------------------------------------
-- Hide Blizzard's plate art (health bar, name, cast bar, marker).
-- Clicking the plate to target still works.
---------------------------------------------------------------------------
local function HideBlizzard(plate)
    if not GP.db.hideBlizzardPlate then return end
    GP.Safe("hideBlizzardPlate", function()
        local uf = plate.UnitFrame
        if not uf then
            GP.Log("WARN", "plate:noBlizzardUnitFrame")
            return
        end
        uf:SetAlpha(0)
        if not uf.GankPlatesHooked then
            uf.GankPlatesHooked = true
            -- Blizzard sets it visible again on some updates: put it straight back.
            -- (Removed in 0.5.0, restored in 0.6.1: without it Blizzard's plate shows through.)
            hooksecurefunc(uf, "SetAlpha", function(self, a)
                if self.GankPlatesLock or not GP.db.hideBlizzardPlate then return end
                if GP.IsSecret(a) or a > 0 then
                    self.GankPlatesLock = true
                    self:SetAlpha(0)
                    self.GankPlatesLock = false
                end
            end)
        end
    end)
end

---------------------------------------------------------------------------
-- Health
---------------------------------------------------------------------------
function GP.UpdateHealth(o)
    local unit = o.unit
    local hp, maxHp = UnitHealth(unit), UnitHealthMax(unit)
    o.health:SetMinMaxValues(0, maxHp)
    o.health:SetValue(hp)

    if UnitHealthPercent and CurveConstants and CurveConstants.ScaleTo100 then
        o.health.pct:SetFormattedText("%.0f%%", UnitHealthPercent(unit, true, CurveConstants.ScaleTo100))
    elseif not GP.IsSecret(hp) and not GP.IsSecret(maxHp) and maxHp and maxHp > 0 then
        o.health.pct:SetFormattedText("%.0f%%", hp / maxHp * 100)
    else
        o.health.pct:SetText("")
    end
end

-- Threat colour if you're on its threat list, otherwise enemy/neutral colour.
-- UnitThreatSituation: nil = not fighting you, 0 = safe, 1 = close to pulling,
-- 2/3 = it's attacking you.
-- Tapped (claimed by a player outside your group) wins over everything else.
local function UpdateHealthColor(o)
    local c = GP.colors
    local r, g, b
    local status = GP.db.useThreatColors and UnitThreatSituation("player", o.unit)
    if GP.db.useThreatColors then GP.Probe("threat", status) end
    if type(status) == "number" and not GP.IsSecret(status) then
        local tc = status >= 2 and c.threatAggro or status == 1 and c.threatWarning or c.threatSafe
        r, g, b = tc[1], tc[2], tc[3]
    else
        r, g, b = GP.PickColor(UnitIsEnemy("player", o.unit), c.hostile, c.neutral)
    end
    local tapped = UnitIsTapDenied(o.unit)
    if type(tapped) ~= "nil" then
        r, g, b = GP.PickColor(tapped, c.tapped, { r, g, b })
    end
    o.health:GetStatusBarTexture():SetVertexColor(r, g, b)
end
GP.UpdateHealthColor = UpdateHealthColor

-- Re-applies colours after they're changed in /gp.
function GP.RefreshColors()
    local c = GP.colors
    for _, o in pairs(GP.plates) do
        GP.Safe("healthColor", UpdateHealthColor, o)
        o.listBorder:SetBackdropBorderColor(c.listBorder[1], c.listBorder[2], c.listBorder[3], 1)
        o.targetGlow:SetBackdropBorderColor(c.targetGlow[1], c.targetGlow[2], c.targetGlow[3], 1)
        GP.UpdateListVisuals(o)
        if o.cast.casting then GP.ColorCast(o) end
    end
end

---------------------------------------------------------------------------
-- Raid marker
---------------------------------------------------------------------------
function GP.UpdateRaidIcon(o)
    local idx = GetRaidTargetIndex(o.unit)
    if type(idx) == "nil" then
        o.raid:Hide()
        return
    end
    SetRaidTargetIconTexture(o.raid, idx) -- works with hidden values too
    o.raid:Show()
end

---------------------------------------------------------------------------
-- List visuals, target glow, dimming
---------------------------------------------------------------------------
function GP.UpdateListVisuals(o)
    if o.listIndex then
        o.listBorder:Show()
        o.name:SetTextColor(unpack(GP.colors.listName))
    else
        o.listBorder:Hide()
        o.name:SetTextColor(1, 1, 1)
    end
    GP.UpdateListMarker(o)
end

function GP.RematchAll()
    for unit, o in pairs(GP.plates) do
        o.listIndex = GP.MatchList(unit, UnitName(unit))
        GP.UpdateListVisuals(o)
    end
    GP.UpdateTarget()
end

-- Works out the opacity for one plate: target / kill list / normal sliders.
function GP.UpdateAlpha(o, hasTarget)
    local db = GP.db
    local alpha
    if o.isTarget then
        alpha = db.targetAlpha
    elseif (db.dimOnlyWithTarget and not hasTarget)
        or (db.keepCastersBright and o.cast and o.cast.casting) then
        alpha = 1
    elseif o.listIndex then
        alpha = db.listAlpha
    else
        alpha = db.nonTargetAlpha
    end
    o:SetAlpha(alpha)
end

function GP.UpdateTarget()
    local targetPlate = C_NamePlate.GetNamePlateForUnit("target")
    local hasTarget = targetPlate ~= nil
    for _, o in pairs(GP.plates) do
        o.isTarget = hasTarget and o.plate == targetPlate
        o.targetGlow:SetShown(o.isTarget)
        o.name:SetFont(STANDARD_TEXT_FONT, o.isTarget and GP.db.targetNameFontSize or GP.db.nameFontSize, "OUTLINE")
        GP.UpdateAlpha(o, hasTarget)
    end
    if GP.UpdateCombo then
        GP.UpdateCombo()
        for _, o in pairs(GP.plates) do GP.LayoutCastBar(o) end
    end
end

---------------------------------------------------------------------------
-- Plate events
---------------------------------------------------------------------------
local function OnPlateAdded(unit)
    if not GP.db then return end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not plate then
        GP.Log("WARN", "plate:notFound")
        return
    end

    -- Only enemies. If the game hides the answer, treat it as an enemy.
    local canAttack = UnitCanAttack("player", unit)
    GP.Probe("canAttack", canAttack)
    if not GP.IsSecret(canAttack) and canAttack == false then
        if plate.GankPlates then plate.GankPlates:Hide() end
        return
    end

    local o = GetOverlay(plate)
    o.unit = unit
    GP.plates[unit] = o
    HideBlizzard(plate)

    local name = UnitName(unit)
    GP.Probe("name", name)
    o.name:SetText(name) -- hidden names can still be displayed

    o.listIndex = GP.MatchList(unit, name)
    GP.UpdateListVisuals(o)
    GP.Safe("recordMob", GP.RecordMob, unit, name)
    GP.Safe("health", GP.UpdateHealth, o)
    GP.Safe("healthColor", UpdateHealthColor, o)
    GP.Safe("raidIcon", GP.UpdateRaidIcon, o)
    o:Show()

    GP.CastCheckExisting(o)
    GP.UpdateTarget()
end

local function OnPlateRemoved(unit)
    local o = GP.plates[unit]
    if not o then return end
    GP.plates[unit] = nil
    GP.CastStop(o)
    o.unit = nil
    o.listIndex = nil
    o.isTarget = nil
    o:Hide()
end

local function forPlate(fn)
    return function(unit)
        local o = GP.plates[unit]
        if o then fn(o) end
    end
end

GP.On("NAME_PLATE_UNIT_ADDED", OnPlateAdded)
GP.On("NAME_PLATE_UNIT_REMOVED", OnPlateRemoved)
GP.On("PLAYER_TARGET_CHANGED", function() GP.UpdateTarget() end)
GP.On("UNIT_HEALTH", forPlate(GP.UpdateHealth))
GP.On("UNIT_MAXHEALTH", forPlate(GP.UpdateHealth))
GP.On("UNIT_FACTION", forPlate(UpdateHealthColor))
GP.On("UNIT_FLAGS", forPlate(UpdateHealthColor))
GP.On("UNIT_THREAT_LIST_UPDATE", forPlate(UpdateHealthColor))
GP.On("UNIT_THREAT_SITUATION_UPDATE", function()
    -- Fires for "player" when your threat changes anywhere: recolour all plates.
    for _, o in pairs(GP.plates) do GP.Safe("healthColor", UpdateHealthColor, o) end
end)
GP.On("PLAYER_REGEN_ENABLED", function()
    for _, o in pairs(GP.plates) do GP.Safe("healthColor", UpdateHealthColor, o) end
end)
GP.On("RAID_TARGET_UPDATE", function()
    for _, o in pairs(GP.plates) do GP.Safe("raidIcon", GP.UpdateRaidIcon, o) end
end)

GP.OnInit(function()
    GP.RebuildLookup()
end)
