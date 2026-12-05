-- Auras: status icons with countdown timers on enemy plates.
-- Shows crowd control on the mob (stuns, fears... from anyone) first, then your
-- own debuffs (DoTs, poisons). Uses the modern aura functions Plater uses on this
-- client: C_UnitAuras.GetUnitAuras with "HARMFUL|CROWD_CONTROL" / "HARMFUL|PLAYER",
-- and C_UnitAuras.GetAuraDuration for the timer (works even when values are hidden).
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

-- Collects auras for one filter, skipping ones already in the list.
local function Collect(unit, filter, list, seen, max)
    if #list >= max then return end
    local ok, auras = pcall(C_UnitAuras.GetUnitAuras, unit, filter, max)
    if not ok or type(auras) ~= "table" then
        GP.Log("WARN", "aura:readFailed:" .. filter, not ok and auras or nil)
        return
    end
    for _, a in ipairs(auras) do
        if #list >= max then return end
        local id = a.auraInstanceID
        local key = (type(id) == "number" and not GP.IsSecret(id)) and id or nil
        if not key or not seen[key] then
            if key then seen[key] = true end
            table.insert(list, a)
        end
    end
end

function GP.UpdateAuras(o)
    local db = GP.db
    if not o.unit or not db.showAuras or (db.auraOnlyTarget and not o.isTarget)
        or not (C_UnitAuras and C_UnitAuras.GetUnitAuras) then
        HideAll(o)
        return
    end

    local max = math.min(db.auraMax, MAX_ICONS)
    local list, seen = {}, {}
    if db.auraCC then Collect(o.unit, "HARMFUL|CROWD_CONTROL", list, seen, max) end
    if db.auraMine then Collect(o.unit, "HARMFUL|PLAYER", list, seen, max) end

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
        if C_UnitAuras.GetAuraDuration and type(a.auraInstanceID) ~= "nil" then
            duration = C_UnitAuras.GetAuraDuration(o.unit, a.auraInstanceID)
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

GP.On("UNIT_AURA", function(unit)
    local o = GP.plates[unit]
    if o then GP.UpdateAuras(o) end
end)
