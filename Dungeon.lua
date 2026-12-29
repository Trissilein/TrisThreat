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

-- "Creature-0-<server>-<map>-<zone>-<npc id>-<spawn>" -> npc id
function ns.NpcFromGUID(guid)
    return type(guid) == "string" and tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")) or nil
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

----------------------------------------------------------------------------------------------------
-- Diagnostic log (stream "mobs", only while the log is on): writes by itself what the game reveals about the enemies met.
-- It answers two questions: can an enemy ever be identified (nameplate, target, mouseover, tooltip, corpse), and how well
-- do level, rank and power type tell the enemies of one dungeon apart.
----------------------------------------------------------------------------------------------------

if ns.Log then ns.Log.SetCap("mobs", 1500) end

local function show(fn, ...)
    if type(fn) ~= "function" then return "n/a" end
    local ok, value = pcall(fn, ...)
    if not ok then return "error" end
    if issecretvalue(value) then return "secret" end
    return tostring(value)
end

local function plateName(unit)
    return C_NamePlate.GetNamePlateForUnit(unit).UnitFrame.name:GetText()
end
local function tooltipName(unit)
    return C_TooltipInfo.GetUnit(unit).lines[1].leftText
end

local logged = {} -- one line per kind of enemy, place and situation
function ns.LogMob(source, unit)
    if not (TrisThreatDB and TrisThreatDB.debugLog) or read(UnitExists, unit) ~= true then return end
    if read(UnitIsPlayer, unit) or read(UnitCanAttack, "player", unit) == false then return end
    local _, kind, _, _, _, _, _, map = GetInstanceInfo()
    local situation = source .. " place=" .. tostring(kind) .. "/" .. tostring(map)
        .. " combat=" .. tostring(InCombatLockdown()) .. " dead=" .. show(UnitIsDead, unit)
    local guid, name, plate, tip = show(UnitGUID, unit), show(UnitName, unit), show(plateName, unit), show(tooltipName, unit)
    local identity = " id=" .. tostring(ns.NpcFromGUID(guid) or guid) .. " name=" .. name .. " plateText=" .. plate .. " tooltip=" .. tip
        .. " restricted=" .. show(C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret, unit)
    local traits = " level=" .. show(UnitLevel, unit) .. " rank=" .. show(UnitClassification, unit)
        .. " power=" .. show(UnitPowerType, unit) .. " maxMana=" .. show(UnitPowerMax, unit, MANA)
        .. " lieutenant=" .. show(UnitIsLieutenant, unit) .. " boss=" .. show(UnitIsBossMob, unit)
        .. " type=" .. show(UnitCreatureType, unit) .. " casts=" .. tostring(casters[unit] == true)
        .. " -> " .. tostring(ns.MobKind(unit) or "normal")
    -- Outside, where every enemy differs, one line per level of access is enough.
    local key = situation .. (kind == "none" and tostring(name == "secret") .. tostring(tip == "secret") or identity .. traits)
    if logged[key] then return end
    logged[key] = true
    ns.DebugLog("mobs", situation .. identity .. traits)
end

local listener = CreateFrame("Frame")
for event, unit in pairs({ UPDATE_MOUSEOVER_UNIT = "mouseover", PLAYER_TARGET_CHANGED = "target", NAME_PLATE_UNIT_ADDED = false }) do
    pcall(listener.RegisterEvent, listener, event)
    listener[event] = unit
end
listener:SetScript("OnEvent", function(self, event, token)
    local unit = self[event] or token
    ns.LogMob(event == "NAME_PLATE_UNIT_ADDED" and "plate" or unit, unit)
end)
