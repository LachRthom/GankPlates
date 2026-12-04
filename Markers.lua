-- Markers: auto raid markers on kill-list mobs as their plates appear,
-- plus the "GP Target" macro that targets the top list mob in range.
local ADDON, GP = ...

local pending = false
local MARK_NAMES = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }

local function CanMark()
    if IsInRaid() and not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then
        GP.Log("WARN", "mark:noRaidPermission")
        return false
    end
    return true
end

-- Waits a moment so a whole pack's plates arrive, then marks in kill order.
function GP.QueueMarking()
    if not GP.db or not GP.db.autoMark or pending then return end
    pending = true
    C_Timer.After(0.2, function()
        pending = false
        GP.Safe("marking", GP.RunMarking)
    end)
end

function GP.RunMarking()
    if not CanMark() then return end
    local used, candidates = {}, {}

    for unit, o in pairs(GP.plates) do
        local idx = GetRaidTargetIndex(unit)
        GP.Probe("raidTargetIndex", idx)
        if GP.IsSecret(idx) then
            -- Can't tell if it's marked: leave it alone.
        elseif type(idx) ~= "nil" then
            used[idx] = true
        elseif o.listIndex then
            local dead = UnitIsDead(unit)
            if GP.IsSecret(dead) or not dead then
                table.insert(candidates, o)
            end
        end
    end

    table.sort(candidates, function(a, b) return a.listIndex < b.listIndex end)

    for _, o in ipairs(candidates) do
        local marker
        for _, m in ipairs(GP.db.markers) do
            if not used[m] then marker = m break end
        end
        if not marker then return end -- all markers in use
        used[marker] = true
        local unit = o.unit
        local ok = GP.Safe("SetRaidTarget", SetRaidTarget, unit, marker)
        GP.Log("INFO", "mark:attempt", MARK_NAMES[marker] .. " on list #" .. o.listIndex .. (ok and "" or " (error)"))

        -- Check it actually stuck.
        C_Timer.After(0.5, function()
            if o.unit ~= unit then return end
            local now = GetRaidTargetIndex(unit)
            if GP.IsSecret(now) then
                GP.Log("INFO", "mark:verifyHidden")
            elseif now == marker then
                GP.Log("INFO", "mark:ok")
            else
                GP.Log("WARN", "mark:notApplied", "got " .. GP.Show(now))
            end
        end)
    end
end

GP.On("RAID_TARGET_UPDATE", function() GP.QueueMarking() end)

---------------------------------------------------------------------------
-- "GP Target" macro. Lines go lowest priority first, so the last match
-- (highest priority) is who you end up targeting. Macros can't be edited
-- in combat, so changes wait until combat ends.
---------------------------------------------------------------------------
local MACRO_NAME = "GP Target"
local macroPending = false

function GP.UpdateMacro()
    if InCombatLockdown() then
        macroPending = true
        return
    end
    macroPending = false
    local lines = {}
    for i = #GP.db.mobList, 1, -1 do
        local entry = GP.db.mobList[i]
        if not tonumber(entry) then
            table.insert(lines, "/targetexact " .. entry)
        end
    end
    local body = table.concat(lines, "\n")
    if #body > 255 then
        body = body:sub(1, 255):match("^(.*)\n") or ""
        GP.Log("WARN", "macro:tooLong", "only the lowest-priority names were dropped")
    end
    if body == "" then return end

    GP.Safe("macro", function()
        local index = GetMacroIndexByName(MACRO_NAME)
        if index == 0 then
            CreateMacro(MACRO_NAME, "INV_MISC_QUESTIONMARK", body, true)
            GP.Log("INFO", "macro:created")
        else
            EditMacro(index, MACRO_NAME, nil, body)
            GP.Log("INFO", "macro:updated")
        end
    end)
end

GP.On("PLAYER_REGEN_ENABLED", function()
    if macroPending then GP.UpdateMacro() end
end)
