-- Markers: kill-order markers drawn by the addon (only you see them),
-- plus the "GP Target" macro that targets the top list mob in range.
-- Real raid markers can't be placed by addons on WoW Forever (log showed
-- SetRaidTarget is forbidden), so this replaces auto marking.
local ADDON, GP = ...

-- Shows the icon chosen for this mob's kill-list entry. Entries set to
-- "number only" (or with no icon) show their kill-order number instead.
function GP.UpdateListMarker(o)
    local idx = o.listIndex
    if not idx or not GP.db.showListMarkers then
        o.mark:Hide()
        o.prio:SetText(idx and GP.db.showListMarkers == false and idx or "")
        return
    end
    local entry = GP.activeEntries[idx]
    local marker = entry and entry.marker
    if marker and marker > 0 then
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
    local list = GP.activeEntries or {}
    for i = #list, 1, -1 do
        if list[i].name then
            table.insert(lines, "/targetexact " .. list[i].name)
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
