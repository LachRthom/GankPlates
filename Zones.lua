-- Zones: kill lists per dungeon and per open-world zone.
-- Records every enemy you see under the current dungeon/zone ("seen" list),
-- and switches the active kill list automatically when you change zone.
-- If the current zone has no kill list, the "Everywhere" list from /gp is used.
local ADDON, GP = ...

GP.currentZone = nil      -- { key, name, kind } where you are now
GP.activeEntries = {}     -- kill list in use: { name, id, marker } per mob, first kill first

-- Kill order for new entries: Skull, Cross, Square, Moon, Triangle, Diamond, Circle, Star.
GP.MARKER_ORDER = { 8, 7, 6, 5, 4, 3, 2, 1 }

function GP.ZoneKey(kind, name)
    return kind .. ":" .. name:lower()
end

-- Creates the saved entry for a dungeon/zone if it doesn't exist yet.
function GP.EnsureZone(kind, name)
    local key = GP.ZoneKey(kind, name)
    local z = GP.db.zones[key]
    if not z then
        z = { name = name, kind = kind, seen = {}, kill = {} }
        GP.db.zones[key] = z
    end
    return key, z
end

-- Works out where you are: a dungeon/raid by name, otherwise the zone
-- (caves and towns inside a zone count as that zone).
local function DetectZone()
    local name, instanceType = GetInstanceInfo()
    if instanceType and instanceType ~= "none" and name and name ~= "" then
        return "dungeon", name
    end
    local mapID = C_Map.GetBestMapForUnit("player")
    local info = mapID and C_Map.GetMapInfo(mapID)
    local zoneType = Enum.UIMapType and Enum.UIMapType.Zone or 3
    while info and info.mapType and info.mapType > zoneType and info.parentMapID and info.parentMapID > 0 do
        info = C_Map.GetMapInfo(info.parentMapID)
    end
    if info and info.name and info.name ~= "" then return "zone", info.name end
    local zoneText = GetRealZoneText()
    if zoneText and zoneText ~= "" then return "zone", zoneText end
end

-- The kill list in use right now.
function GP.ActiveList()
    local cz = GP.currentZone
    local z = cz and GP.db.zones[cz.key]
    if z and #z.kill > 0 then return z.kill, cz.name end
    -- Everywhere list (text box in /gp): markers follow list position.
    local list = {}
    for i, entry in ipairs(GP.db.mobList) do
        local id = tonumber(entry)
        table.insert(list, { name = not id and entry or nil, id = id, marker = GP.db.markers[i] or 0 })
    end
    return list, "Everywhere"
end

-- Call after any kill list change: rebuilds matching, plates and the macro.
function GP.ListChanged()
    GP.RebuildLookup()
    GP.RematchAll()
    GP.UpdateMacro()
    if GP.RefreshZoneWindow then GP.RefreshZoneWindow() end
end

function GP.UpdateZone()
    local kind, name = DetectZone()
    if not name then
        GP.Log("WARN", "zone:unknown")
        return
    end
    local key = GP.ZoneKey(kind, name)
    if GP.currentZone and GP.currentZone.key == key then return end
    GP.currentZone = { key = key, name = name, kind = kind }
    local _, listName = GP.ActiveList()
    GP.Log("INFO", "zone:changed", kind .. " " .. name .. " (list: " .. listName .. ")")
    GP.ListChanged()
end

-- Records an enemy you've seen under the current zone.
function GP.RecordMob(unit, name)
    if not GP.db.recordMobs or not GP.currentZone then return end
    if type(name) ~= "string" or GP.IsSecret(name) then return end
    local isPlayer = UnitIsPlayer(unit)
    if not GP.IsSecret(isPlayer) and isPlayer then return end

    local id
    local guid = UnitGUID(unit)
    if type(guid) == "string" and not GP.IsSecret(guid) then
        local unitType, _, _, _, _, npcID = strsplit("-", guid)
        if unitType ~= "Creature" and unitType ~= "Vehicle" then return end -- skip pets etc.
        id = tonumber(npcID)
    end

    local cz = GP.currentZone
    local _, z = GP.EnsureZone(cz.kind, cz.name)
    local k = id or name:lower()
    if not z.seen[k] then
        z.seen[k] = { name = name, id = id }
        GP.Log("INFO", "record:new")
        if GP.RefreshZoneWindow then GP.RefreshZoneWindow() end
    end
end

---------------------------------------------------------------------------
-- Kill list editing (used by the Zone lists window)
---------------------------------------------------------------------------
local function NextFreeMarker(kill)
    local used = {}
    for _, e in ipairs(kill) do used[e.marker or 0] = true end
    for _, m in ipairs(GP.MARKER_ORDER) do
        if not used[m] then return m end
    end
    return 0 -- all used: show the number instead
end

function GP.AddToKill(key, name, id)
    local z = GP.db.zones[key]
    if not z then return end
    for _, e in ipairs(z.kill) do
        if (id and e.id == id) or (name and e.name and e.name:lower() == name:lower()) then return end
    end
    table.insert(z.kill, { name = name, id = id, marker = NextFreeMarker(z.kill) })
    GP.ListChanged()
end

function GP.MoveKill(key, index, delta)
    local kill = GP.db.zones[key] and GP.db.zones[key].kill
    local other = index + delta
    if not kill or not kill[other] then return end
    kill[index], kill[other] = kill[other], kill[index]
    GP.ListChanged()
end

function GP.RemoveKill(key, index)
    local kill = GP.db.zones[key] and GP.db.zones[key].kill
    if not kill then return end
    table.remove(kill, index)
    GP.ListChanged()
end

-- Steps the icon through Skull, Cross ... Star, then "number only".
function GP.CycleMarker(key, index, step)
    local e = GP.db.zones[key] and GP.db.zones[key].kill[index]
    if not e then return end
    local cycle = { 8, 7, 6, 5, 4, 3, 2, 1, 0 }
    local pos = 1
    for i, m in ipairs(cycle) do if m == (e.marker or 0) then pos = i end end
    pos = (pos - 1 + step) % #cycle + 1
    e.marker = cycle[pos]
    GP.ListChanged()
end

GP.On("PLAYER_ENTERING_WORLD", function() GP.UpdateZone() end)
GP.On("ZONE_CHANGED_NEW_AREA", function() GP.UpdateZone() end)
