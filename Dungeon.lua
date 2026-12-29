local _, ns = ...
local issecretvalue = issecretvalue or function() return false end

-- Dungeon Mode: colors the health bar of enemies by what they are (priority target, caster), before and during a fight.
-- In dungeons the game hides an enemy's name, id and class from addons, so a list of mobs per dungeon cannot work.
-- What stays readable decides instead: rank, power type and the fact that a cast started. The raid marker is secret too,
-- but the engine may turn it into an alpha: that is the skull overlay (Capsule.lua).

local PLACES = { dungeon = true, instance = true, everywhere = true }
local RULES = { warn = true, threat = true, kind = true }
local PRIORITY_RANK = { rare = true, rareelite = true }
local MANA, SKULL = 0, 8

ns.dungeonDefaults = {
    enabled = false,
    where = "dungeon",   -- dungeon | instance (dungeons and raids) | everywhere
    combat = "warn",     -- in a fight: warn = the type color gives way only to a threat problem | threat = always | kind = never
    skull = true,        -- the enemy with the skull marker counts as a priority target
    priorityColor = { 0.80, 0.20, 1.00 },
    casterColor = { 0.15, 0.55, 1.00 },
}

function ns.NormalizeDungeon(cfg)
    cfg = type(cfg) == "table" and cfg or {}
    local d = ns.dungeonDefaults
    cfg.enabled = cfg.enabled == true
    cfg.skull = cfg.skull ~= false
    cfg.where = PLACES[cfg.where] and cfg.where or d.where
    cfg.combat = RULES[cfg.combat] and cfg.combat or d.combat
    for _, key in ipairs({ "priorityColor", "casterColor" }) do
        local color, clean = type(cfg[key]) == "table" and cfg[key] or d[key], {}
        for i = 1, 3 do
            local value = tonumber(color[i])
            clean[i] = value and value == value and math.max(0, math.min(1, value)) or d[key][i]
        end
        cfg[key] = clean
    end
    return cfg
end

-- Whether the type colors apply where the player is now.
function ns.DungeonActive()
    local db = TrisThreatDB
    local cfg = db and db.dungeon
    if not (cfg and cfg.enabled) then return false end
    if cfg.where == "everywhere" then return true end
    local _, kind = IsInInstance()
    return kind == "party" or (kind == "raid" and cfg.where == "instance")
end

local function read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and not issecretvalue(value) then return value end
    return nil
end

local casters = {} -- unit token -> true: seen casting, for casters without a mana bar

-- The cast events may keep secret whose cast it is, so every nameplate token gets its own frame that hears only that unit.
local watchers = {}
function ns.WatchCasts(unit, onFirstCast)
    if watchers[unit] then return end
    local f = CreateFrame("Frame")
    watchers[unit] = f
    f:SetScript("OnEvent", function()
        if casters[unit] or not ns.DungeonActive() then return end
        casters[unit] = true
        onFirstCast(unit)
    end)
    f:RegisterUnitEvent("UNIT_SPELLCAST_START", unit)
    f:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", unit)
end

function ns.ForgetMob(unit) casters[unit] = nil end -- the token is reused for the next enemy

-- "priority" | "caster" | nil
function ns.MobKind(unit)
    if read(UnitIsPlayer, unit) then return nil end
    if PRIORITY_RANK[read(UnitClassification, unit) or ""] or read(UnitIsLieutenant, unit) == true then return "priority" end
    if casters[unit] then return "caster" end
    -- Melee creatures report rage or energy. A readable maximum of 0 rules out one without any power; a secret one does not.
    if read(UnitPowerType, unit) == MANA and read(UnitPowerMax, unit, MANA) ~= 0 then return "caster" end
    return nil
end

function ns.MobColor(unit)
    if not ns.DungeonActive() then return nil end
    local kind = ns.MobKind(unit)
    return kind and TrisThreatDB.dungeon[kind .. "Color"] or nil
end

-- Which color a bar with a type color shows. threat = { color, danger } of the enemy, nil = you are not fighting it.
function ns.MobColorYields(rule, threat)
    return threat ~= nil and (rule == "threat" or (rule == "warn" and threat.danger))
end

-- Opacity of the priority overlay for an enemy's (possibly secret) raid marker: 1 for the skull, else 0.
local skullCurve
function ns.SkullAlpha(unit)
    if type(GetRaidTargetIndex) ~= "function" then return 0 end
    local ok, index = pcall(GetRaidTargetIndex, unit)
    if not ok then return 0 end
    if not issecretvalue(index) then return index == SKULL and 1 or 0 end
    if skullCurve == nil then
        local made, curve = pcall(function()
            local c = C_CurveUtil.CreateCurve()
            c:SetType(Enum.LuaCurveType.Step)
            c:AddPoint(0, 0)
            c:AddPoint(SKULL - 0.5, 0) -- right whether the client snaps to the previous or the next point
            c:AddPoint(SKULL, 1)
            return c
        end)
        skullCurve = made and curve or false
    end
    if not skullCurve then return 0 end
    local fine, alpha = pcall(skullCurve.Evaluate, skullCurve, index) -- no marker at all: Evaluate refuses it
    if fine then return alpha end -- secret: no truth test on it
    return 0
end

-- "/trist mobs": what the game reveals about every visible enemy and which type it got. Chat, and the "mobs" log stream.
function ns.MobReport()
    local function show(fn, ...)
        if type(fn) ~= "function" then return "n/a" end
        local ok, value = pcall(fn, ...)
        if not ok then return "error" end
        return issecretvalue(value) and "secret" or tostring(value)
    end
    local function out(text)
        print("|cff8bd3ffTrisThreat|r " .. text)
        if ns.Log then ns.Log.Add("mobs", text) end
    end
    local _, place = IsInInstance()
    out("Dungeon Mode active=" .. tostring(ns.DungeonActive()) .. ", place=" .. tostring(place))
    for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
        local unit = plate.namePlateUnitToken
        if unit and not issecretvalue(unit) and read(UnitCanAttack, "player", unit) ~= false then
            out(unit .. ": rank=" .. show(UnitClassification, unit) .. ", level=" .. show(UnitLevel, unit)
                .. ", lieutenant=" .. show(UnitIsLieutenant, unit) .. ", boss=" .. show(UnitIsBossMob, unit)
                .. ", power=" .. show(UnitPowerType, unit) .. ", maxMana=" .. show(UnitPowerMax, unit, MANA)
                .. ", id=" .. show(UnitGUID, unit) .. ", marker=" .. show(GetRaidTargetIndex, unit)
                .. ", seenCasting=" .. tostring(casters[unit] == true) .. " -> " .. tostring(ns.MobKind(unit) or "normal"))
        end
    end
end
