-- Plates: our overlay on each enemy nameplate (name, list border, target glow).
local ADDON, GP = ...

GP.plates = {}      -- unit token ("nameplate3") -> our overlay frame
GP.listLookup = {}  -- lower-case name or NPC ID -> position in the kill list

local WHITE = "Interface\\Buttons\\WHITE8X8"

-- Rebuilds the name/ID lookup from the saved kill list.
function GP.RebuildLookup()
    wipe(GP.listLookup)
    for i, entry in ipairs(GP.db.mobList) do
        local id = tonumber(entry)
        if id then
            GP.listLookup[id] = GP.listLookup[id] or i
        else
            local key = entry:lower()
            GP.listLookup[key] = GP.listLookup[key] or i
        end
    end
end

-- Finds the mob's position in the kill list, by name first, then NPC ID.
-- Returns nil when it isn't on the list or the game hides the info.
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

-- A plain square border made of a backdrop edge.
local function MakeBorder(parent, anchor, size, gap, color)
    local b = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    b:SetPoint("TOPLEFT", anchor, "TOPLEFT", -gap, gap)
    b:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", gap, -gap)
    b:SetBackdrop({ edgeFile = WHITE, edgeSize = size })
    b:SetBackdropBorderColor(color[1], color[2], color[3], 1)
    b:Hide()
    return b
end

-- Blizzard's health bar on the plate, if the game lets us see it.
local function HealthBar(plate)
    local ok, hb = pcall(function() return plate.UnitFrame and plate.UnitFrame.healthBar end)
    if ok and hb then return hb end
    GP.Log("WARN", "plate:noHealthBar")
    return plate
end

local function GetOverlay(plate)
    if plate.GankPlates then return plate.GankPlates end
    local db = GP.db
    local o = CreateFrame("Frame", nil, plate)
    o:SetAllPoints(plate)
    o:SetFrameLevel(plate:GetFrameLevel() + 10)
    o.plate = plate
    o.anchor = HealthBar(plate)

    o.name = o:CreateFontString(nil, "OVERLAY")
    o.name:SetFont(STANDARD_TEXT_FONT, db.nameFontSize, "THICKOUTLINE")
    o.name:SetPoint("BOTTOM", o.anchor, "TOP", 0, 4)

    o.prio = o:CreateFontString(nil, "OVERLAY")
    o.prio:SetFont(STANDARD_TEXT_FONT, db.nameFontSize + 2, "THICKOUTLINE")
    o.prio:SetPoint("RIGHT", o.name, "LEFT", -4, 0)
    o.prio:SetTextColor(1, 0.82, 0)

    o.listBorder = MakeBorder(o, o.anchor, 3, 3, GP.colors.listBorder)
    o.targetGlow = MakeBorder(o, o.anchor, 2, 7, GP.colors.targetGlow)

    GP.CreateCastBar(o)

    -- Keep Blizzard's own name and cast bar hidden whenever they show.
    GP.Safe("hookBlizzard", function()
        local uf = plate.UnitFrame
        if uf and uf.castBar then
            uf.castBar:HookScript("OnShow", function(self)
                if GP.db.hideBlizzardCastBar then self:SetAlpha(0) end
            end)
        end
    end)

    plate.GankPlates = o
    return o
end

local function HideBlizzardName(plate)
    if not GP.db.hideBlizzardName then return end
    GP.Safe("hideBlizzardName", function()
        if plate.UnitFrame and plate.UnitFrame.name then plate.UnitFrame.name:SetAlpha(0) end
    end)
end

function GP.UpdateListVisuals(o)
    if o.listIndex then
        o.listBorder:Show()
        o.prio:SetText(o.listIndex)
        o.name:SetTextColor(unpack(GP.colors.listName))
    else
        o.listBorder:Hide()
        o.prio:SetText("")
        o.name:SetTextColor(1, 1, 1)
    end
end

-- Re-checks every visible plate against the list (after the list is saved).
function GP.RematchAll()
    for unit, o in pairs(GP.plates) do
        o.listIndex = GP.MatchList(unit, UnitName(unit))
        GP.UpdateListVisuals(o)
    end
    GP.QueueMarking()
end

function GP.UpdateTarget()
    local targetPlate = C_NamePlate.GetNamePlateForUnit("target")
    for _, o in pairs(GP.plates) do
        local isTarget = targetPlate ~= nil and o.plate == targetPlate
        o.targetGlow:SetShown(isTarget)
        o.name:SetFont(STANDARD_TEXT_FONT, isTarget and GP.db.targetNameFontSize or GP.db.nameFontSize, "THICKOUTLINE")
    end
end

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

    local name = UnitName(unit)
    GP.Probe("name", name)
    o.name:SetText(name) -- hidden names can still be displayed
    HideBlizzardName(plate)

    o.listIndex = GP.MatchList(unit, name)
    GP.UpdateListVisuals(o)
    o:Show()

    GP.UpdateTarget()
    GP.CastCheckExisting(o)
    GP.QueueMarking()
end

local function OnPlateRemoved(unit)
    local o = GP.plates[unit]
    if not o then return end
    GP.plates[unit] = nil
    GP.CastStop(o)
    o.unit = nil
    o.listIndex = nil
    o:Hide()
end

GP.On("NAME_PLATE_UNIT_ADDED", OnPlateAdded)
GP.On("NAME_PLATE_UNIT_REMOVED", OnPlateRemoved)
GP.On("PLAYER_TARGET_CHANGED", function() GP.UpdateTarget() end)

GP.OnInit(function()
    GP.RebuildLookup()
    -- Blizzard re-shows plate names on some updates; hide them again after.
    if CompactUnitFrame_UpdateName then
        hooksecurefunc("CompactUnitFrame_UpdateName", function(frame)
            if GP.db.hideBlizzardName and frame and frame.name and frame:GetParent()
                and frame:GetParent().GankPlates then
                frame.name:SetAlpha(0)
            end
        end)
    else
        GP.Log("INFO", "hook:CompactUnitFrame_UpdateName:missing")
    end
end)
