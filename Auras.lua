-- Auras: status icons (debuffs with timers) on our plates.
--
-- On WoW Forever addons can't read enemy auras in combat: GetUnitAuras (0.7.0),
-- the UNIT_AURA event details (0.7.1) and GetAuraSlots (0.7.2) are all blocked
-- ("Auras cannot be accessed when secret while tainted").
-- Blizzard's own nameplate draws them in its own code, and Plater uses that list
-- (UnitFrame.AurasFrame.DebuffListFrame, Plater_Auras.lua ~line 3593).
-- So we keep Blizzard's debuff list visible (everything else of Blizzard's plate
-- stays hidden) and move it onto our plate, above or below the health box.
-- Blizzard decides which debuffs show (normally yours plus crowd control).
local ADDON, GP = ...

local ICON_HEIGHT = 22 -- approximate height of Blizzard's debuff row at scale 1

-- Our anchor box where the debuff row goes (also used for layout spacing).
function GP.CreateAuras(o)
    o.auras = CreateFrame("Frame", nil, o)
end

local function BlizzardAuras(o)
    local uf = o.plate and o.plate.UnitFrame
    return uf and uf.AurasFrame
end

-- Height the debuff row takes up (for placing the cast box under it).
function GP.AuraRowHeight()
    return math.floor(ICON_HEIGHT * GP.db.auraScale + 0.5)
end

-- Shows/places Blizzard's debuff row on our plate.
local function PlaceBlizzardAuras(o)
    local db = GP.db
    local af = BlizzardAuras(o)
    if not af then
        GP.Log("WARN", "aura:noBlizzardAuraFrame")
        return
    end
    GP.Log("INFO", "aura:blizzardFrameFound")

    if not db.showAuras or not db.hideBlizzardPlate then
        -- Off: let it follow Blizzard's (hidden) plate again.
        af:SetIgnoreParentAlpha(false)
        return
    end
    if InCombatLockdown() and af:IsProtected() then
        GP.Log("WARN", "aura:protectedInCombat") -- will be placed after combat
        return
    end

    -- Visible even though the rest of Blizzard's plate is invisible.
    af:SetIgnoreParentAlpha(true)
    -- Debuffs only: hide Blizzard's buff row.
    if af.BuffListFrame then af.BuffListFrame:SetAlpha(0) end
    af:SetScale(db.auraScale)
    af:ClearAllPoints()
    af:SetPoint("TOPLEFT", o.auras, "TOPLEFT", 0, 0)
    -- Only on my target: fade it on everything else.
    af:SetAlpha((db.auraOnlyTarget and not o.isTarget) and 0 or 1)
end

-- Places our anchor box above or below the health box (opposite the name).
function GP.LayoutAuras(o)
    local db = GP.db
    o.auras:ClearAllPoints()
    o.auras:SetSize(db.healthWidth, GP.AuraRowHeight())
    if db.nameBelow then
        o.auras:SetPoint("BOTTOMLEFT", o.health, "TOPLEFT", 0, 4)
    else
        o.auras:SetPoint("TOPLEFT", o.health, "BOTTOMLEFT", 0, -2)
    end
    GP.Safe("placeAuras", PlaceBlizzardAuras, o)
end

function GP.UpdateAuras(o)
    if o.unit then GP.Safe("placeAuras", PlaceBlizzardAuras, o) end
end

function GP.UpdateAurasAll()
    for _, o in pairs(GP.plates) do GP.UpdateAuras(o) end
end

function GP.ClearAuraCache() end -- nothing cached (kept for Plates.lua)

-- Blizzard may re-place its row when auras change: put it back on our plate.
GP.On("UNIT_AURA", function(unit)
    local o = GP.plates[unit]
    if o then GP.UpdateAuras(o) end
end)
GP.On("PLAYER_REGEN_ENABLED", function() GP.UpdateAurasAll() end)
