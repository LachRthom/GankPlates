-- Markers: kill-order markers drawn by the addon (only you see them),
-- plus the "GP Target" macro that targets the top list mob in range.
-- Real raid markers can't be placed by addons on WoW Forever (log showed
-- SetRaidTarget is forbidden), so this replaces auto marking.
local ADDON, GP = ...

-- Shows the marker for this plate's kill-list position (Skull for #1, Cross for #2...).
-- Lists longer than the marker list fall back to the number.
function GP.UpdateListMarker(o)
    local idx = o.listIndex
    if not idx or not GP.db.showListMarkers then
        o.mark:Hide()
        o.prio:SetText(idx and GP.db.showListMarkers == false and idx or "")
        return
    end
    local marker = GP.db.markers[idx]
    if marker then
        SetRaidTargetIconTexture(o.mark, marker)
        o.mark:Show()
        o.prio:SetText("")
    else
        o.mark:Hide()
        o.prio:SetText(idx)
    end
end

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
