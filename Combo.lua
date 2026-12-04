-- Combo: combo point pips under your target's health box.
-- On WoW Forever combo points sit on the target (Classic style), so they are
-- read with GetComboPoints("player", "target"), the same way Plater does it.
local ADDON, GP = ...

local MAX_PIPS = 7
local PIP_HEIGHT = 5
local combo -- one shared row of pips, moved to whichever plate is your target

GP.COMBO_SPACE = PIP_HEIGHT + 2 -- room the cast box leaves for the pips

local function Create()
    combo = CreateFrame("Frame", nil, UIParent)
    combo:SetHeight(PIP_HEIGHT)
    combo.pips = {}
    for i = 1, MAX_PIPS do
        local pip = CreateFrame("Frame", nil, combo)
        pip.fill = pip:CreateTexture(nil, "ARTWORK")
        pip.fill:SetAllPoints()
        pip.fill:SetColorTexture(1, 0.82, 0)
        pip.bg = pip:CreateTexture(nil, "BACKGROUND")
        pip.bg:SetAllPoints()
        pip.bg:SetColorTexture(0.1, 0.1, 0.1, 0.9)
        GP.AddOutline(pip)
        combo.pips[i] = pip
    end
    combo:Hide()
end

local function ReadCombo()
    local cp
    if GetComboPoints then
        cp = GetComboPoints("player", "target")
    else
        cp = UnitPower("player", Enum.PowerType.ComboPoints)
    end
    local max = UnitPowerMax("player", Enum.PowerType.ComboPoints)
    GP.Probe("comboPoints", cp)
    if GP.IsSecret(max) or type(max) ~= "number" or max < 1 then max = 5 end
    return cp, math.min(max, MAX_PIPS)
end

-- The plate that should carry the pips (your target), or nil.
local function TargetOverlay()
    for _, o in pairs(GP.plates) do
        if o.isTarget then return o end
    end
end

function GP.UpdateCombo()
    if not combo then Create() end
    local o = TargetOverlay()
    if not GP.db.showComboPoints or not o then
        combo:Hide()
        return
    end

    local cp, max = ReadCombo()
    if GP.IsSecret(cp) then
        combo:Hide() -- can't count hidden points; the log will show this
        return
    end
    cp = cp or 0

    combo:SetParent(o)
    combo:SetFrameLevel(o.health:GetFrameLevel() + 3)
    combo:ClearAllPoints()
    combo:SetPoint("TOPLEFT", o.health, "BOTTOMLEFT", 0, -2)
    combo:SetPoint("TOPRIGHT", o.health, "BOTTOMRIGHT", 0, -2)

    local gap = 2
    local width = (GP.db.healthWidth - gap * (max - 1)) / max
    for i = 1, MAX_PIPS do
        local pip = combo.pips[i]
        if i <= max then
            pip:ClearAllPoints()
            pip:SetSize(width, PIP_HEIGHT)
            pip:SetPoint("LEFT", combo, "LEFT", (i - 1) * (width + gap), 0)
            pip.fill:SetShown(i <= cp)
            pip:Show()
        else
            pip:Hide()
        end
    end
    -- Show the row only when you have points, so it doesn't clutter the plate.
    combo:SetShown(cp > 0)
end

-- Whether the pips row is taking space under this plate's health box.
function GP.ComboShownOn(o)
    return combo ~= nil and combo:IsShown() and combo:GetParent() == o
end

local function Refresh()
    GP.UpdateCombo()
    for _, o in pairs(GP.plates) do GP.LayoutCastBar(o) end
end

GP.On("UNIT_POWER_FREQUENT", function(unit) if unit == "player" then Refresh() end end)
GP.On("UNIT_MAXPOWER", function(unit) if unit == "player" then Refresh() end end)
GP.On("PLAYER_TARGET_CHANGED", Refresh)
