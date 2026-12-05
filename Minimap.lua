-- Minimap: a button on the minimap edge that opens the options window.
-- Left-click: options. Right-click: log. Drag: move it around the minimap.
-- Also adds GankPlates to the Addon Compartment (the addons button by the minimap).
local ADDON, GP = ...

local button

local function Position()
    local angle = math.rad(GP.db.minimapAngle)
    local radius = (Minimap:GetWidth() / 2) + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function OnDragUpdate()
    local mx, my = Minimap:GetCenter()
    local px, py = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    px, py = px / scale, py / scale
    GP.db.minimapAngle = math.deg(math.atan2(py - my, px - mx))
    Position()
end

local function Create()
    button = CreateFrame("Button", "GankPlatesMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(C_Spell.GetSpellTexture(GP.db.kickSpellID) or "Interface\\Icons\\Ability_Kick")
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", 7, -6)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    button:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then GP.ToggleLog()
        elseif IsShiftKeyDown() then GP.ToggleZoneWindow()
        else GP.ToggleOptions() end
    end)
    button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", OnDragUpdate) end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("GankPlates " .. GP.version)
        GameTooltip:AddLine("Left-click: options", 1, 1, 1)
        GameTooltip:AddLine("Shift-click: zone lists", 1, 1, 1)
        GameTooltip:AddLine("Right-click: log", 1, 1, 1)
        GameTooltip:AddLine("Drag: move", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function GP.UpdateMinimapButton()
    if not button then Create() end
    Position()
    button:SetShown(GP.db.showMinimapButton)
end

GP.OnInit(function() GP.Safe("minimap", GP.UpdateMinimapButton) end)

-- Addon Compartment entry (named in GankPlates.toc).
function GankPlates_OnCompartmentClick(_, mouse)
    if mouse == "RightButton" then GP.ToggleLog() else GP.ToggleOptions() end
end
