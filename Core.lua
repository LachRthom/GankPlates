-- Core: settings, logging, safe wrappers, event routing, slash commands.
local ADDON, GP = ...
GP.version = "0.7.2"

-- Default settings. Saved per account in GankPlatesDB.
local defaults = {
    hideBlizzardPlate = true,     -- hide Blizzard's plate art, we draw our own
    kickSpellID = 1768,           -- Kick on WoW Forever (found by name at login if possible)
    healthWidth = 140,
    healthHeight = 12,
    castHeight = 14,
    nameFontSize = 11,
    targetNameFontSize = 13,
    castFontSize = 10,
    nameBelow = false,            -- name under the health box (status icons go on top)
    nonTargetAlpha = 0.5,         -- opacity of mobs that aren't your target
    targetAlpha = 1,              -- opacity of your target
    dimOnlyWithTarget = true,     -- no target = nothing dimmed
    keepCastersBright = false,    -- casting mobs never dimmed
    useThreatColors = true,       -- colour health boxes by your threat
    showComboPoints = true,       -- combo point pips under your target's health box
    showAuras = true,             -- status icons with timers
    auraMine = true,              -- your debuffs (DoTs, poisons...)
    auraCC = true,                -- crowd control on the mob (stuns, fears...), from anyone
    auraOnlyTarget = false,       -- status icons on your target only
    auraSize = 18,
    auraMax = 6,
    showMinimapButton = true,
    minimapAngle = 225,           -- position around the minimap edge, in degrees
    colors = {},                  -- colours you changed in /gp (overrides the defaults below)
    debugToChat = false,
}

-- Settings from removed features (kill lists, zone lists, markers, kick announce).
-- Cleared on load so the saved file stays tidy.
local removedSettings = {
    "mobList", "markers", "showListMarkers", "listAlpha", "announceKicks", "recordMobs", "zones",
    "keepListBright", "autoMark", "hideBlizzardName", "hideBlizzardCastBar", "castBarWidth", "castBarHeight",
}

-- Colours (r, g, b). Changed in /gp, saved in GankPlatesDB.colors.
GP.colors = {
    kickable      = { 1.00, 0.82, 0.00 }, -- cast: can kick
    important     = { 1.00, 0.15, 0.15 }, -- cast: Blizzard marks it important
    kickCD        = { 0.60, 0.30, 0.90 }, -- cast: your Kick is on cooldown
    readyInTime   = { 1.00, 0.50, 0.00 }, -- cast: Kick back before the cast ends
    outOfRange    = { 0.20, 0.55, 1.00 }, -- cast: too far away to kick
    notKickable   = { 0.55, 0.55, 0.55 }, -- cast: can't be kicked
    hostile       = { 0.85, 0.20, 0.20 }, -- health: enemy
    neutral       = { 0.85, 0.80, 0.20 }, -- health: neutral
    tapped        = { 0.50, 0.50, 0.50 }, -- health: claimed by a player outside your group
    threatSafe    = { 0.25, 0.60, 0.25 }, -- health: fighting, you don't have threat
    threatWarning = { 1.00, 0.60, 0.00 }, -- health: you're close to pulling threat
    threatAggro   = { 0.90, 0.10, 0.60 }, -- health: it's attacking you
    healthBg      = { 0.08, 0.08, 0.08 },
    targetGlow    = { 1.00, 1.00, 1.00 },
}

-- Copy of the colours above, for "Reset colours".
GP.colorDefaults = {}
for k, c in pairs(GP.colors) do GP.colorDefaults[k] = { c[1], c[2], c[3] } end

---------------------------------------------------------------------------
-- Hidden ("secret") value helpers. On the modern client some combat values
-- are hidden from addons. They can be displayed but not compared.
---------------------------------------------------------------------------
local isSecret = issecretvalue or function() return false end
function GP.IsSecret(v) return isSecret(v) end

-- Returns a if cond is true, otherwise b. Works even when cond is hidden.
function GP.Pick(cond, a, b)
    if isSecret(cond) then
        if C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean then
            return C_CurveUtil.EvaluateColorValueFromBoolean(cond, a, b)
        end
        return b
    end
    if cond then return a end
    return b
end

function GP.PickColor(cond, c1, c2)
    return GP.Pick(cond, c1[1], c2[1]), GP.Pick(cond, c1[2], c2[2]), GP.Pick(cond, c1[3], c2[3])
end

-- Text for logs: never print a hidden value.
function GP.Show(v)
    if isSecret(v) then return "<hidden>" end
    return tostring(v)
end

---------------------------------------------------------------------------
-- Logging. Written to GankPlatesLog (saved to disk on /reload or logout).
-- stats = count per key. Lines = first 5 of each key, last 3000 overall.
---------------------------------------------------------------------------
local MAX_LINES = 3000
local LINES_PER_KEY = 5

function GP.Log(level, key, msg)
    local log = GankPlatesLog
    if not log then return end
    local count = (log.stats[key] or 0) + 1
    log.stats[key] = count
    if count > LINES_PER_KEY then return end
    local line = string.format("%s [%s] %s %s %s", date("%H:%M:%S"), level,
        InCombatLockdown() and "COMBAT" or "OOC", key, msg and ("- " .. tostring(msg)) or "")
    table.insert(log.lines, line)
    if #log.lines > MAX_LINES then table.remove(log.lines, 1) end
    if GP.db and GP.db.debugToChat then
        print("|cffff5555GankPlates|r " .. line)
    end
end

-- Records whether a value was readable, hidden or empty, in or out of combat.
function GP.Probe(what, value)
    local state
    if isSecret(value) then state = "HIDDEN"
    elseif value == nil then state = "nil"
    else state = "readable" end
    GP.Log("PROBE", "probe:" .. what .. ":" .. state .. ":" .. (InCombatLockdown() and "COMBAT" or "OOC"))
end

-- Runs fn and logs any error with a short stack, instead of breaking the UI.
local function errorHandler(err)
    return tostring(err) .. " | " .. (debugstack(2, 6, 0) or ""):gsub("\n", " | ")
end

function GP.Safe(where, fn, ...)
    local args, n = { ... }, select("#", ...)
    local ok, err = xpcall(function() return fn(unpack(args, 1, n)) end, errorHandler)
    if not ok then
        local firstLine = tostring(err):match("^[^|]*") or "?"
        GP.Log("ERROR", "error:" .. where .. ":" .. firstLine, err)
    end
    return ok, err
end

---------------------------------------------------------------------------
-- Event routing. Every handler runs inside GP.Safe.
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
GP.frame = frame
local handlers = {}

function GP.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        local ok = pcall(frame.RegisterEvent, frame, event)
        if not ok then GP.Log("WARN", "event:cantRegister:" .. event) end
    end
    table.insert(handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(handlers[event]) do
        GP.Safe(event, fn, ...)
    end
end)

-- Functions that run once settings are loaded.
GP.initFns = {}
function GP.OnInit(fn) table.insert(GP.initFns, fn) end

GP.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    GankPlatesDB = GankPlatesDB or {}
    for k, v in pairs(defaults) do
        if GankPlatesDB[k] == nil then GankPlatesDB[k] = v end
    end
    GP.db = GankPlatesDB
    for _, k in ipairs(removedSettings) do GankPlatesDB[k] = nil end

    GankPlatesLog = GankPlatesLog or {}
    GankPlatesLog.lines = GankPlatesLog.lines or {}
    GankPlatesLog.stats = GankPlatesLog.stats or {}

    local version, build, _, interface = GetBuildInfo()
    local _, class = UnitClass("player")
    table.insert(GankPlatesLog.lines, string.format("==== %s session start: GankPlates %s, client %s (%s), interface %s, class %s ====",
        date("%Y-%m-%d %H:%M:%S"), GP.version, tostring(version), tostring(build), tostring(interface), tostring(class)))

    for k, c in pairs(GP.db.colors) do
        if GP.colors[k] then GP.colors[k] = { c[1], c[2], c[3] } end
    end

    for _, fn in ipairs(GP.initFns) do GP.Safe("init", fn) end
end)

-- Catch errors that happen outside our own wrappers (for example in Blizzard
-- code, blamed on us) and put them in the log too. Every error is still passed
-- on to the normal handler, so BugSack keeps working.
GP.On("PLAYER_LOGIN", function()
    local previous = geterrorhandler()
    seterrorhandler(function(msg, ...)
        if type(msg) == "string" and msg:find("GankPlates") then
            local firstLine = msg:match("^[^\n]*") or "?"
            GP.Log("ERROR", "uncaught:" .. firstLine, (msg:gsub("\n", " | ")) .. " | " .. (debugstack(3, 6, 0) or ""):gsub("\n", " | "))
        end
        return previous(msg, ...)
    end)
end)

-- The game tells us when it blocked something our addon tried to do.
GP.On("ADDON_ACTION_BLOCKED", function(addon, func)
    if addon == ADDON then GP.Log("ERROR", "blocked:" .. tostring(func)) end
end)
GP.On("ADDON_ACTION_FORBIDDEN", function(addon, func)
    if addon == ADDON then GP.Log("ERROR", "forbidden:" .. tostring(func)) end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function say(msg) print("|cffff5555GankPlates|r " .. msg) end
GP.Say = say

SLASH_GANKPLATES1 = "/gp"
SLASH_GANKPLATES2 = "/gankplates"
SlashCmdList.GANKPLATES = function(input)
    local cmd, arg = (input or ""):lower():match("^(%S*)%s*(.-)$")
    if cmd == "" then
        GP.ToggleOptions()
    elseif cmd == "log" then
        GP.ToggleLog()
    elseif cmd == "debug" then
        GP.db.debugToChat = not GP.db.debugToChat
        say("debug to chat: " .. (GP.db.debugToChat and "ON" or "OFF"))
    elseif cmd == "clearlog" then
        GankPlatesLog.lines, GankPlatesLog.stats = {}, {}
        say("log cleared")
    else
        say("commands: /gp (options), /gp log, /gp debug, /gp clearlog")
    end
end
