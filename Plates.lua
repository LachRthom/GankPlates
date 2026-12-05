-- Plates: our own simple plate on each enemy (health box, name, raid marker,
-- target box, dimming). Blizzard's plate art is hidden.
-- Layout: name on top or bottom of the health box (setting), status icons on
-- the other side. Under the health box, in order: bottom item, combo points, cast box.
local ADDON, GP = ...

GP.plates = {} -- unit token ("nameplate3") -> our overlay frame

local WHITE = "Interface\\Buttons\\WHITE8X8"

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

    o.name = o:CreateFontString(nil, "OVERLAY")

    -- Real raid marker (placed by someone in your group), right of the health box
    o.raid = o:CreateTexture(nil, "OVERLAY")
    o.raid:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    o.raid:SetPoint("LEFT", o.health, "RIGHT", 4, 0)
    o.raid:Hide()

    o.targetGlow = MakeBorder(o, o.health, 2, 5, GP.colors.targetGlow)

    GP.CreateAuras(o)
    GP.CreateCastBar(o)
    plate.GankPlates = o
    GP.ApplyLayout(o)
    return o
end

-- Height of whatever sits directly under the health box (name or status icons).
function GP.BottomItemHeight(o)
    if GP.db.nameBelow then
        return (o.isTarget and GP.db.targetNameFontSize or GP.db.nameFontSize) + 2
    end
    if GP.db.showAuras then
        return GP.AuraRowHeight() + 2 -- debuff icon row
    end
    return 0
end

-- Where the cast box and combo points start under the health box.
function GP.BottomOffset(o)
    return -2 - GP.BottomItemHeight(o)
end

-- Sizes, fonts and positions from settings. Called on create and when options change.
function GP.ApplyLayout(o)
    local db = GP.db
    o.health:SetSize(db.healthWidth, db.healthHeight)
    o.health.pct:SetFont(STANDARD_TEXT_FONT, math.max(8, db.healthHeight - 2), "OUTLINE")
    o.raid:SetSize(db.healthHeight + 6, db.healthHeight + 6)
    o.name:SetFont(STANDARD_TEXT_FONT, o.isTarget and db.targetNameFontSize or db.nameFontSize, "OUTLINE")

    o.name:ClearAllPoints()
    if db.nameBelow then
        o.name:SetPoint("TOP", o.health, "BOTTOM", 0, -2)
    else
        o.name:SetPoint("BOTTOM", o.health, "TOP", 0, 3)
    end
    GP.LayoutCastBar(o)
    GP.LayoutAuras(o)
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

-- Threat colour if it's fighting you, otherwise enemy/neutral colour.
-- Claimed by a player outside your group wins over everything.
-- UnitThreatSituation: nil = not fighting you, 0 = safe, 1 = close to pulling, 2/3 = attacking you.
local function UpdateHealthColor(o)
    local c = GP.colors
    local r, g, b
    local status = GP.db.useThreatColors and UnitThreatSituation("player", o.unit)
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
        o.targetGlow:SetBackdropBorderColor(c.targetGlow[1], c.targetGlow[2], c.targetGlow[3], 1)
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
-- Target box and dimming
---------------------------------------------------------------------------
function GP.UpdateAlpha(o, hasTarget)
    local db = GP.db
    local alpha
    if o.isTarget then
        alpha = db.targetAlpha
    elseif (db.dimOnlyWithTarget and not hasTarget)
        or (db.keepCastersBright and o.cast and o.cast.casting) then
        alpha = 1
    else
        alpha = db.nonTargetAlpha
    end
    o:SetAlpha(alpha)
end

function GP.UpdateTarget()
    local targetPlate = C_NamePlate.GetNamePlateForUnit("target")
    local hasTarget = targetPlate ~= nil
    for _, o in pairs(GP.plates) do
        local wasTarget = o.isTarget
        o.isTarget = hasTarget and o.plate == targetPlate
        o.targetGlow:SetShown(o.isTarget)
        if wasTarget ~= o.isTarget then
            GP.ApplyLayout(o) -- target name size changes the layout
            GP.Safe("auras", GP.UpdateAuras, o)
        end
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
    if not GP.IsSecret(canAttack) and canAttack == false then
        if plate.GankPlates then plate.GankPlates:Hide() end
        return
    end

    local o = GetOverlay(plate)
    o.unit = unit
    GP.ClearAuraCache(unit) -- plate tokens are reused: never show the last mob's auras
    o.isTarget = nil
    GP.plates[unit] = o
    HideBlizzard(plate)

    o.name:SetText(UnitName(unit)) -- hidden names can still be displayed
    GP.Safe("health", GP.UpdateHealth, o)
    GP.Safe("healthColor", UpdateHealthColor, o)
    GP.Safe("raidIcon", GP.UpdateRaidIcon, o)
    o:Show()

    GP.CastCheckExisting(o)
    GP.UpdateTarget()
    GP.ApplyLayout(o)
    GP.Safe("auras", GP.UpdateAuras, o)
end

local function OnPlateRemoved(unit)
    local o = GP.plates[unit]
    if not o then return end
    GP.plates[unit] = nil
    GP.ClearAuraCache(unit)
    GP.CastStop(o)
    o.unit = nil
    o.isTarget = nil
    o:Hide()
end

local function forPlate(fn)
    return function(unit)
        local o = GP.plates[unit]
        if o then fn(o) end
    end
end
GP.ForPlate = forPlate

GP.On("NAME_PLATE_UNIT_ADDED", OnPlateAdded)
GP.On("NAME_PLATE_UNIT_REMOVED", OnPlateRemoved)
GP.On("PLAYER_TARGET_CHANGED", function() GP.UpdateTarget() end)
GP.On("UNIT_HEALTH", forPlate(GP.UpdateHealth))
GP.On("UNIT_MAXHEALTH", forPlate(GP.UpdateHealth))
GP.On("UNIT_FACTION", forPlate(UpdateHealthColor))
GP.On("UNIT_FLAGS", forPlate(UpdateHealthColor))
GP.On("UNIT_THREAT_LIST_UPDATE", forPlate(UpdateHealthColor))
GP.On("UNIT_THREAT_SITUATION_UPDATE", function()
    for _, o in pairs(GP.plates) do GP.Safe("healthColor", UpdateHealthColor, o) end
end)
GP.On("PLAYER_REGEN_ENABLED", function()
    for _, o in pairs(GP.plates) do GP.Safe("healthColor", UpdateHealthColor, o) end
end)
GP.On("RAID_TARGET_UPDATE", function()
    for _, o in pairs(GP.plates) do GP.Safe("raidIcon", GP.UpdateRaidIcon, o) end
end)
