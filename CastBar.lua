-- CastBar: big cast bar under each enemy plate, coloured by kick state.
local ADDON, GP = ...

local TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local kickOnCD = false
local kickCDEnd -- time kick is ready again, only when the game lets us read it

function GP.CreateCastBar(o)
    local db = GP.db
    local bar = CreateFrame("StatusBar", nil, o)
    bar:SetSize(db.castBarWidth, db.castBarHeight)
    bar:SetPoint("TOP", o.anchor, "BOTTOM", 0, -3)
    bar:SetStatusBarTexture(TEXTURE)

    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(0, 0, 0, 0.75)

    bar.icon = bar:CreateTexture(nil, "OVERLAY")
    bar.icon:SetSize(db.castBarHeight, db.castBarHeight)
    bar.icon:SetPoint("RIGHT", bar, "LEFT", -2, 0)

    bar.text = bar:CreateFontString(nil, "OVERLAY")
    bar.text:SetFont(STANDARD_TEXT_FONT, db.castFontSize, "OUTLINE")
    bar.text:SetPoint("CENTER")
    bar.text:SetWidth(db.castBarWidth - 4)
    bar.text:SetWordWrap(false)

    -- Small kick icon with cooldown swipe, shown while kick is on cooldown.
    bar.kick = CreateFrame("Frame", nil, bar)
    bar.kick:SetSize(db.castBarHeight, db.castBarHeight)
    bar.kick:SetPoint("LEFT", bar, "RIGHT", 2, 0)
    bar.kick.tex = bar.kick:CreateTexture(nil, "ARTWORK")
    bar.kick.tex:SetAllPoints()
    bar.kick.cd = CreateFrame("Cooldown", nil, bar.kick, "CooldownFrameTemplate")
    bar.kick.cd:SetAllPoints()
    bar.kick:Hide()

    bar.token = 0
    bar:Hide()
    o.cast = bar
end

-- Picks the bar colour. Order: yellow base -> red if list/important ->
-- purple/orange if kick on cooldown -> blue if out of range -> grey if can't kick.
function GP.ColorCast(o)
    local bar = o.cast
    if not bar.casting then return end
    local c = GP.colors
    local r, g, b = unpack(c.kickable)

    if o.listIndex then
        r, g, b = unpack(c.important)
    elseif type(bar.isImportant) ~= "nil" then
        r, g, b = GP.PickColor(bar.isImportant, c.important, { r, g, b })
    end

    if kickOnCD then
        local inTime = kickCDEnd and bar.endTime and (kickCDEnd + 0.2 < bar.endTime)
        r, g, b = unpack(inTime and c.readyInTime or c.kickCD)
    elseif C_Spell and C_Spell.IsSpellInRange then
        local inRange = C_Spell.IsSpellInRange(GP.db.kickSpellID, o.unit)
        if GP.IsSecret(inRange) then
            r, g, b = GP.PickColor(inRange, { r, g, b }, c.outOfRange)
        elseif inRange == false then
            r, g, b = unpack(c.outOfRange)
        end
    end

    if type(bar.notInt) ~= "nil" then
        r, g, b = GP.PickColor(bar.notInt, c.notKickable, { r, g, b })
    end

    bar:GetStatusBarTexture():SetVertexColor(r, g, b)
end

local function UpdateKickIcon(bar)
    if not kickOnCD then
        bar.kick:Hide()
        return
    end
    local id = GP.db.kickSpellID
    bar.kick.tex:SetTexture(C_Spell.GetSpellTexture(id))
    GP.Safe("kickSwipe", function()
        if C_Spell.GetSpellCooldownDuration and bar.kick.cd.SetCooldownFromDurationObject then
            bar.kick.cd:SetCooldownFromDurationObject(C_Spell.GetSpellCooldownDuration(id))
        else
            local info = C_Spell.GetSpellCooldown(id)
            bar.kick.cd:SetCooldown(info.startTime, info.duration)
        end
    end)
    bar.kick:Show()
end

-- Starts the bar from the unit's current cast or channel.
function GP.CastStart(o, isChannel)
    local unit, bar = o.unit, o.cast
    local name, text, texture, startMS, endMS, notInt, spellID, _
    if isChannel then
        name, text, texture, startMS, endMS, _, notInt, spellID = UnitChannelInfo(unit)
    else
        name, text, texture, startMS, endMS, _, _, notInt, spellID = UnitCastingInfo(unit)
    end
    if type(name) == "nil" then
        GP.CastStop(o)
        return
    end

    GP.Probe("castName", name)
    GP.Probe("castSpellID", spellID)
    GP.Probe("castNotInterruptible", notInt)
    GP.Probe("castEndTime", endMS)

    bar.token = bar.token + 1
    bar.casting = true
    bar.isChannel = isChannel
    bar.notInt = notInt
    bar.isImportant = nil
    if C_Spell.IsSpellImportant and type(spellID) ~= "nil" then
        local ok, imp = pcall(C_Spell.IsSpellImportant, spellID)
        if ok then bar.isImportant = imp end
    end
    bar.endTime = nil
    if not GP.IsSecret(endMS) and endMS then bar.endTime = endMS / 1000 end

    -- Drive the bar: modern timer object first, plain times as a fallback.
    local duration
    if isChannel and UnitChannelDuration then duration = UnitChannelDuration(unit)
    elseif not isChannel and UnitCastingDuration then duration = UnitCastingDuration(unit) end

    bar:SetScript("OnUpdate", nil)
    if type(duration) ~= "nil" and bar.SetTimerDuration then
        bar:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate,
            isChannel and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime)
    elseif not GP.IsSecret(startMS) and not GP.IsSecret(endMS) and startMS and endMS then
        local s, e = startMS / 1000, endMS / 1000
        bar:SetMinMaxValues(s, e)
        bar:SetScript("OnUpdate", function(self)
            local now = GetTime()
            self:SetValue(isChannel and (s + e - now) or now)
        end)
    else
        GP.Log("WARN", "cast:noTimer")
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)
    end

    bar.text:SetText(name)
    bar.text:SetTextColor(1, 1, 1)
    bar.icon:SetTexture(texture)
    GP.ColorCast(o)
    UpdateKickIcon(bar)
    bar:Show()

    -- Keep Blizzard's cast bar hidden.
    if GP.db.hideBlizzardCastBar then
        GP.Safe("hideBlizzardCastBar", function()
            local cb = o.plate.UnitFrame and o.plate.UnitFrame.castBar
            if cb then cb:SetAlpha(0) end
        end)
    end
end

function GP.CastStop(o)
    local bar = o.cast
    if not bar then return end
    bar.casting = false
    bar:SetScript("OnUpdate", nil)
    bar:Hide()
end

-- Shows "INTERRUPTED" briefly, then hides.
local function CastInterrupted(o)
    local bar = o.cast
    if not bar.casting then return end
    bar.casting = false
    bar:SetScript("OnUpdate", nil)
    bar.text:SetText("INTERRUPTED")
    bar:GetStatusBarTexture():SetVertexColor(0.1, 0.9, 0.1)
    local token = bar.token
    C_Timer.After(0.6, function()
        if bar.token == token and not bar.casting then bar:Hide() end
    end)
end

-- Called when a plate appears: the mob may already be casting.
function GP.CastCheckExisting(o)
    local name = UnitCastingInfo(o.unit)
    if type(name) ~= "nil" then return GP.CastStart(o, false) end
    name = UnitChannelInfo(o.unit)
    if type(name) ~= "nil" then return GP.CastStart(o, true) end
    GP.CastStop(o)
end

-- Cast events for nameplate units.
local function forPlate(fn)
    return function(unit, ...)
        local o = GP.plates[unit]
        if o and o.cast then fn(o, ...) end
    end
end

GP.On("UNIT_SPELLCAST_START", forPlate(function(o) GP.CastStart(o, false) end))
GP.On("UNIT_SPELLCAST_DELAYED", forPlate(function(o) GP.CastStart(o, false) end))
GP.On("UNIT_SPELLCAST_CHANNEL_START", forPlate(function(o) GP.CastStart(o, true) end))
GP.On("UNIT_SPELLCAST_CHANNEL_UPDATE", forPlate(function(o) GP.CastStart(o, true) end))
GP.On("UNIT_SPELLCAST_STOP", forPlate(function(o) if not o.cast.isChannel then GP.CastStop(o) end end))
GP.On("UNIT_SPELLCAST_CHANNEL_STOP", forPlate(function(o) if o.cast.isChannel then GP.CastStop(o) end end))
GP.On("UNIT_SPELLCAST_FAILED", forPlate(function(o) GP.CastStop(o) end))
GP.On("UNIT_SPELLCAST_INTERRUPTED", forPlate(CastInterrupted))
GP.On("UNIT_SPELLCAST_INTERRUPTIBLE", forPlate(function(o) o.cast.notInt = false; GP.ColorCast(o) end))
GP.On("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", forPlate(function(o) o.cast.notInt = true; GP.ColorCast(o) end))

-- Kick cooldown tracking.
local function ReadKick()
    if not GP.db then return end
    local info = C_Spell.GetSpellCooldown(GP.db.kickSpellID)
    if not info then
        GP.Log("WARN", "kick:noCooldownInfo", GP.db.kickSpellID)
        return
    end
    GP.Probe("kickIsActive", info.isActive)
    local active = info.isActive
    if GP.IsSecret(active) then return end
    if active == nil then
        active = not GP.IsSecret(info.duration) and (info.duration or 0) > 1.5
    end
    local onGCD = info.isOnGCD
    if GP.IsSecret(onGCD) then onGCD = false end
    local wasOnCD = kickOnCD
    kickOnCD = active and not onGCD or false

    kickCDEnd = nil
    if kickOnCD and not GP.IsSecret(info.startTime) and not GP.IsSecret(info.duration) and info.startTime then
        kickCDEnd = info.startTime + info.duration
    end

    if wasOnCD ~= kickOnCD then
        for _, o in pairs(GP.plates) do
            if o.cast.casting then
                GP.ColorCast(o)
                UpdateKickIcon(o.cast)
            end
        end
    end
end

GP.On("SPELL_UPDATE_COOLDOWN", ReadKick)

GP.OnInit(function()
    if C_SpellBook and C_SpellBook.IsSpellKnown and not C_SpellBook.IsSpellKnown(GP.db.kickSpellID) then
        GP.Log("WARN", "kick:spellNotKnown", GP.db.kickSpellID)
    end
    -- Re-check range and kick state 5 times a second for bars that are casting.
    C_Timer.NewTicker(0.2, function()
        GP.Safe("ticker", function()
            ReadKick()
            for _, o in pairs(GP.plates) do
                if o.cast.casting then GP.ColorCast(o) end
            end
        end)
    end)
end)
