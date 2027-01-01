local _, ns = ...
local issecretvalue = issecretvalue or function() return false end

-- Dungeon Mode: colors the health bar of the enemies the game lets addons recognize, before and during a fight: casters
-- (mana, or seen casting), mini-bosses (rare or lieutenant) and the skull target. In dungeons name, id and class are
-- hidden, so there is no per-mob database. The raid marker is secret too, but the engine may turn it into an alpha: that
-- is the skull overlay (Capsule.lua).

local PLACES = { dungeon = true, instance = true, everywhere = true }
local RULES = { warn = true, threat = true, kind = true }
local MINIBOSS_RANK = { rare = true, rareelite = true }
local MANA, SKULL = 0, 8

-- The colors stay clear of the threat colors.
ns.dungeonDefaults = {
    enabled = false,
    where = "dungeon", -- dungeon | instance (dungeons and raids) | everywhere
    combat = "warn",   -- in a fight: warn = the type color gives way only to a threat problem | threat = always | kind = never
    skull = true,      -- the enemy with the skull marker gets the priority color
    colors = { priority = { 0.80, 0.20, 1.00 }, caster = { 0.15, 0.55, 1.00 }, miniboss = { 0.75, 0.92, 1.00 } },
}

local function cleanColor(color, fallback)
    local clean = {}
    for i = 1, 3 do
        local value = type(color) == "table" and tonumber(color[i])
        clean[i] = value and value == value and math.max(0, math.min(1, value)) or fallback[i]
    end
    return clean
end

function ns.NormalizeDungeon(cfg)
    cfg = type(cfg) == "table" and cfg or {}
    local d = ns.dungeonDefaults
    local colors = {}
    for kind, color in pairs(d.colors) do
        colors[kind] = cleanColor(type(cfg.colors) == "table" and cfg.colors[kind], color)
    end
    return {
        enabled = cfg.enabled == true,
        where = PLACES[cfg.where] and cfg.where or d.where,
        combat = RULES[cfg.combat] and cfg.combat or d.combat,
        skull = cfg.skull ~= false,
        colors = colors,
    }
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

local casters = {} -- nameplate token -> true: seen casting, for casters without a mana bar

-- The cast events may keep secret whose cast it is, so every nameplate token gets its own frame that hears only that unit.
local watchers = {}
function ns.WatchCasts(unit, onFirstCast)
    if watchers[unit] then return end
    local f = CreateFrame("Frame")
    watchers[unit] = f
    f:SetScript("OnEvent", function()
        if casters[unit] then return end
        casters[unit] = true
        onFirstCast(unit)
    end)
    f:RegisterUnitEvent("UNIT_SPELLCAST_START", unit)
    f:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", unit)
end

function ns.ForgetMob(unit) casters[unit] = nil end -- the token is reused for the next enemy

-- "caster", "miniboss" or nil, from what the game reveals.
function ns.MobKind(unit)
    if read(UnitIsPlayer, unit) then return nil end
    if MINIBOSS_RANK[read(UnitClassification, unit) or ""] or read(UnitIsLieutenant, unit) == true then return "miniboss" end
    if casters[unit] then return "caster" end
    -- Melee creatures report rage or energy. A readable maximum of 0 rules out one without any power; a secret one does not.
    if read(UnitPowerType, unit) == MANA and read(UnitPowerMax, unit, MANA) ~= 0 then return "caster" end
    return nil
end

function ns.MobColor(unit)
    if not ns.DungeonActive() then return nil end
    local kind = ns.MobKind(unit)
    return kind and TrisThreatDB.dungeon.colors[kind] or nil
end

-- Whether a bar with a type color shows the threat color instead. threat = { color, danger }, nil = you are not fighting it.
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
