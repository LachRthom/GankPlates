-- Auras: status icons with countdown timers on enemy plates.
-- Shows crowd control on the mob (stuns, fears... from anyone) first, then your
-- own debuffs (DoTs, poisons). Reads auras the way Plater does on this client
-- (see the cache section below) and uses C_UnitAuras.GetAuraDuration for the
-- timer, which works even when the values are hidden.
local ADDON, GP = ...

local MAX_ICONS = 12

local function CreateIcon(o, i)
    local f = CreateFrame("Frame", nil, o.auras)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    GP.AddOutline(f)

    f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
    f.cd:SetAllPoints()
    f.cd:SetDrawEdge(false)
    f.cd:SetReverse(true)
    f.cd:SetHideCountdownNumbers(false) -- the game draws the seconds left

    f.count = f:CreateFontString(nil, "OVERLAY")
    f.count:SetPoint("BOTTOMRIGHT", 2, -1)
    f:Hide()
    o.auras.icons[i] = f
    return f
end

function GP.CreateAuras(o)
    o.auras = CreateFrame("Frame", nil, o)
    o.auras:SetFrameLevel(o.health:GetFrameLevel() + 3)
    o.auras.icons = {}
end

-- Places the icon row above or below the health box (opposite the name).
function GP.LayoutAuras(o)
    local db = GP.db
    local size = db.auraSize
    o.auras:ClearAllPoints()
    o.auras:SetHeight(size)
    o.auras:SetWidth(db.healthWidth)
    if db.nameBelow then
        o.auras:SetPoint("BOTTOMLEFT", o.health, "TOPLEFT", 0, 4)
    else
        o.auras:SetPoint("TOPLEFT", o.health, "BOTTOMLEFT", 0, -2)
    end
    for i, f in ipairs(o.auras.icons) do
        f:SetSize(size, size)
        f:ClearAllPoints()
        f:SetPoint("LEFT", o.auras, "LEFT", (i - 1) * (size + 2), 0)
        f.count:SetFont(STANDARD_TEXT_FONT, math.max(8, math.floor(size * 0.55)), "OUTLINE")
        -- Countdown text size follows the icon size.
        local text = f.cd.GetCountdownFontString and f.cd:GetCountdownFontString()
        if text then text:SetFont(STANDARD_TEXT_FONT, math.max(8, math.floor(size * 0.6)), "OUTLINE") end
    end
end

local function HideAll(o)
    for _, f in ipairs(o.auras.icons) do f:Hide() end
end

---------------------------------------------------------------------------
-- Aura cache per plate unit, kept the way Plater does it on this client:
-- 0.7.0 called C_UnitAuras.GetUnitAuras, which Forever blocks for addons
-- ("Auras cannot be accessed when secret while tainted"). Instead:
--  * UNIT_AURA hands us added auras directly (no read call needed),
--  * removed/updated auras are tracked by their ID,
--  * a full scan reads slot by slot (GetAuraSlots + GetAuraDataBySlot),
--  * CC vs your own debuffs is sorted with IsAuraFilteredOutByInstanceID.
---------------------------------------------------------------------------
local cache = {} -- unit -> { [auraInstanceID] = aura data }

local function UsableID(id)
    return type(id) == "number" and not GP.IsSecret(id)
end

-- True if the aura matches the filter (e.g. "HARMFUL|PLAYER").
-- Hidden answer = treat as matching, so it still shows.
local function Matches(unit, id, filter)
    if not C_UnitAuras.IsAuraFilteredOutByInstanceID then return true end
    local ok, out = pcall(C_UnitAuras.IsAuraFilteredOutByInstanceID, unit, id, filter)
    if not ok then
        GP.Log("WARN", "aura:filterFailed:" .. filter, out)
        return true
    end
    GP.Probe("auraFilter", out)
    if GP.IsSecret(out) then return true end
    return not out
end

local function FullScan(unit)
    local list = {}
    cache[unit] = list
    if not (C_UnitAuras.GetAuraSlots and C_UnitAuras.GetAuraDataBySlot) then
        GP.Log("WARN", "aura:noSlotFunctions")
        return
    end
    local ok, err = pcall(function()
        local token
        repeat
            local slots = { C_UnitAuras.GetAuraSlots(unit, "HARMFUL", 40, token) }
            token = slots[1]
            for i = 2, #slots do
                local aura = C_UnitAuras.GetAuraDataBySlot(unit, slots[i])
                if aura and UsableID(aura.auraInstanceID) then
                    list[aura.auraInstanceID] = aura
                end
            end
        until token == nil
    end)
    if not ok then GP.Log("WARN", "aura:slotScanFailed", err) end
end

local function OnAuraEvent(unit, info)
    if not cache[unit] or not info or info.isFullUpdate then
        FullScan(unit)
        return
    end
    local list = cache[unit]
    for _, aura in ipairs(info.addedAuras or {}) do
        local id = aura.auraInstanceID
        if UsableID(id) and Matches(unit, id, "HARMFUL") then list[id] = aura end
    end
    for _, id in ipairs(info.updatedAuraInstanceIDs or {}) do
        if UsableID(id) and list[id] and C_UnitAuras.GetAuraDataByAuraInstanceID then
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, unit, id)
            if ok and aura then list[id] = aura end
        end
    end
    for _, id in ipairs(info.removedAuraInstanceIDs or {}) do
        if UsableID(id) then list[id] = nil end
    end
end

function GP.UpdateAuras(o)
    local db = GP.db
    if not o.unit or not db.showAuras or (db.auraOnlyTarget and not o.isTarget) or not C_UnitAuras then
        HideAll(o)
        return
    end
    local unit = o.unit
    if not cache[unit] then FullScan(unit) end

    -- Crowd control first, then your own debuffs.
    local max = math.min(db.auraMax, MAX_ICONS)
    local cc, mine = {}, {}
    for id, aura in pairs(cache[unit]) do
        if db.auraCC and Matches(unit, id, "HARMFUL|CROWD_CONTROL") then
            table.insert(cc, aura)
        elseif db.auraMine and Matches(unit, id, "HARMFUL|PLAYER") then
            table.insert(mine, aura)
        end
    end
    local list = {}
    for _, a in ipairs(cc) do if #list < max then table.insert(list, a) end end
    for _, a in ipairs(mine) do if #list < max then table.insert(list, a) end end

    for i, a in ipairs(list) do
        local f = o.auras.icons[i]
        if not f then
            f = CreateIcon(o, i)
            GP.LayoutAuras(o)
        end
        GP.Probe("auraIcon", a.icon)
        f.tex:SetTexture(a.icon)

        -- Timer: the game's duration object drives the swipe and the seconds.
        local duration
        if C_UnitAuras.GetAuraDuration then
            local ok, d = pcall(C_UnitAuras.GetAuraDuration, unit, a.auraInstanceID)
            if ok then duration = d else GP.Log("WARN", "aura:durationFailed", d) end
        end
        GP.Probe("auraDuration", duration)
        if type(duration) ~= "nil" and f.cd.SetCooldownFromDurationObject then
            f.cd:SetCooldownFromDurationObject(duration)
            f.cd:Show()
        else
            f.cd:Clear()
        end

        -- Stacks: only shown when readable and more than 1.
        local stacks = a.applications
        if type(stacks) == "number" and not GP.IsSecret(stacks) and stacks > 1 then
            f.count:SetText(stacks)
        else
            f.count:SetText("")
        end
        f:Show()
    end
    for i = #list + 1, #o.auras.icons do o.auras.icons[i]:Hide() end
end

function GP.UpdateAurasAll()
    for _, o in pairs(GP.plates) do GP.Safe("auras", GP.UpdateAuras, o) end
end

-- Plate removed or reused: start fresh next time.
function GP.ClearAuraCache(unit)
    cache[unit] = nil
end

GP.On("UNIT_AURA", function(unit, info)
    local o = GP.plates[unit]
    if not o then return end
    GP.Safe("auraEvent", OnAuraEvent, unit, info)
    GP.UpdateAuras(o)
end)
