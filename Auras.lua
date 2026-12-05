-- Auras: status icons with countdown timers on enemy plates.
-- Shows crowd control on the mob (stuns, fears... from anyone) first, then your
-- own debuffs (DoTs, poisons). Reads auras the way Plater does on this client
-- (see the notes below) and uses C_UnitAuras.GetAuraDuration for the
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
-- Reading auras on Forever (learned from the logs):
--  * 0.7.0: C_UnitAuras.GetUnitAuras is blocked for addons when auras are hidden.
--  * 0.7.1: the UNIT_AURA event's details (isFullUpdate...) are hidden in combat,
--    and aura IDs can be hidden, so an ID-keyed cache doesn't work.
--  * 0.7.2: on every aura change, re-read slot by slot (GetAuraSlots +
--    GetAuraDataBySlot), which ran without errors. The slot read filters to
--    crowd control or your own debuffs itself, so nothing hidden is compared.
--    Duplicates (your own stun is both) are removed by slot number.
---------------------------------------------------------------------------
-- Reads up to max auras for one filter, adding to list. Skips slots already used.
local function ReadSlots(unit, filter, list, usedSlots, max)
    if #list >= max then return end
    if not (C_UnitAuras.GetAuraSlots and C_UnitAuras.GetAuraDataBySlot) then
        GP.Log("WARN", "aura:noSlotFunctions")
        return
    end
    local ok, err = pcall(function()
        local token
        repeat
            -- First value is the continuation token (often nil), then slot numbers.
            -- Count with select("#") because a leading nil can make #slots 0.
            local function pack(...) return select("#", ...), { ... } end
            local n, slots = pack(C_UnitAuras.GetAuraSlots(unit, filter, max, token))
            token = slots[1]
            for i = 2, n do
                if #list >= max then return end
                local slot = slots[i]
                GP.Probe("auraSlot", slot)
                local slotKey = (type(slot) == "number" and not GP.IsSecret(slot)) and slot or nil
                if not (slotKey and usedSlots[slotKey]) then
                    local aura = C_UnitAuras.GetAuraDataBySlot(unit, slot)
                    if aura then
                        if slotKey then usedSlots[slotKey] = true end
                        table.insert(list, aura)
                    end
                end
            end
        until token == nil
    end)
    if not ok then GP.Log("WARN", "aura:slotReadFailed:" .. filter, err) end
end

function GP.UpdateAuras(o)
    local db = GP.db
    if not o.unit or not db.showAuras or (db.auraOnlyTarget and not o.isTarget) or not C_UnitAuras then
        HideAll(o)
        return
    end
    local unit = o.unit

    -- Crowd control first, then your own debuffs.
    local max = math.min(db.auraMax, MAX_ICONS)
    local list, usedSlots = {}, {}
    if db.auraCC then ReadSlots(unit, "HARMFUL|CROWD_CONTROL", list, usedSlots, max) end
    if db.auraMine then ReadSlots(unit, "HARMFUL|PLAYER", list, usedSlots, max) end

    for i, a in ipairs(list) do
        local f = o.auras.icons[i]
        if not f then
            f = CreateIcon(o, i)
            GP.LayoutAuras(o)
        end
        GP.Probe("auraIcon", a.icon)
        f.tex:SetTexture(a.icon)

        -- Timer: the game's duration object drives the swipe and the seconds.
        GP.Probe("auraID", a.auraInstanceID)
        local duration
        if C_UnitAuras.GetAuraDuration and type(a.auraInstanceID) ~= "nil" then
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

-- Nothing is cached any more (kept so Plates.lua can still call it).
function GP.ClearAuraCache(unit) end

-- Any aura change on a plate: re-read its auras. The event's details are not used.
GP.On("UNIT_AURA", function(unit)
    local o = GP.plates[unit]
    if o then GP.UpdateAuras(o) end
end)
