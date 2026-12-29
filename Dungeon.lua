local _, ns = ...
local issecretvalue = issecretvalue or function() return false end

-- Dungeon Mode: colors the health bar of enemies by category (priority, caster ...), before and during a fight.
-- A category comes from the player's own mob database (assigned in the panel, MobPanel.lua), else from what the game reveals.
-- In dungeons the game hides an enemy's name, id and class from addons. There an enemy is stored by its profile instead:
-- dungeon, level, rank and power type. Two kinds of enemy with the same profile therefore share their category.
-- The raid marker is secret too, but the engine may turn it into an alpha: that is the skull overlay (Capsule.lua).

local PLACES = { dungeon = true, instance = true, everywhere = true }
local RULES = { warn = true, threat = true, kind = true }
local MINIBOSS_RANK = { rare = true, rareelite = true }
local MANA, SKULL = 0, 8
ns.MAX_CATEGORIES, ns.CATEGORY_NAME_MAX = 16, 24

-- The built-in categories: they can be renamed and recolored, not deleted. The colors stay clear of the threat colors.
ns.CATEGORIES = {
    { key = "priority", name = "Priority", color = { 0.80, 0.20, 1.00 } },
    { key = "caster", name = "Caster", color = { 0.15, 0.55, 1.00 } },
    { key = "frontal", name = "Frontal", color = { 1.00, 0.45, 0.75 } },
    { key = "miniboss", name = "Mini-boss", color = { 0.75, 0.92, 1.00 } },
    { key = "trash", name = "Trash", color = { 0.55, 0.50, 0.45 } },
}
local builtIn = {}
for _, c in ipairs(ns.CATEGORIES) do builtIn[c.key] = c end

ns.dungeonDefaults = {
    enabled = false,
    where = "dungeon",   -- dungeon | instance (dungeons and raids) | everywhere
    combat = "warn",     -- in a fight: warn = the type color gives way only to a threat problem | threat = always | kind = never
    skull = true,        -- the enemy with the skull marker counts as a priority target
    panel = true,        -- the category panel shows where Dungeon Mode is active and while the settings are open
    -- categories = { { key, name (nil = the built-in name), color } ... }
    -- mobs = { ["id:<npc id>"] or ["like:<map>:<level>:<rank>:<power>"] = category key or "none" }
    -- panelPos = { point, relative point, x, y }
}

local function cleanColor(color, fallback)
    local clean = {}
    for i = 1, 3 do
        local value = type(color) == "table" and tonumber(color[i])
        clean[i] = value and value == value and math.max(0, math.min(1, value)) or fallback[i]
    end
    return clean
end

-- nil for anything that leaves no visible name. The pipe starts a text escape in the game, so it goes.
function ns.CleanCategoryName(name)
    if type(name) ~= "string" then return nil end
    name = name:gsub("[|%c]", ""):match("^%s*(.-)%s*$")
    return name ~= "" and name or nil
end

function ns.NormalizeDungeon(cfg)
    cfg = type(cfg) == "table" and cfg or {}
    local d = ns.dungeonDefaults
    cfg.enabled = cfg.enabled == true
    cfg.skull = cfg.skull ~= false
    cfg.panel = cfg.panel ~= false
    cfg.where = PLACES[cfg.where] and cfg.where or d.where
    cfg.combat = RULES[cfg.combat] and cfg.combat or d.combat
    local list, known = {}, {}
    for _, c in ipairs(type(cfg.categories) == "table" and cfg.categories or {}) do
        local base = type(c) == "table" and builtIn[c.key]
        local name = type(c) == "table" and ns.CleanCategoryName(c.name) or nil
        if type(c) == "table" and type(c.key) == "string" and c.key ~= "none" and not known[c.key] and (base or name) then
            known[c.key] = true
            list[#list + 1] = { key = c.key, name = name, color = cleanColor(c.color, base and base.color or { 1, 1, 1 }) }
        end
    end
    for _, c in ipairs(ns.CATEGORIES) do
        if not known[c.key] then
            known[c.key] = true
            list[#list + 1] = { key = c.key, color = cleanColor(c.color, c.color) }
        end
    end
    cfg.categories = list
    local mobs = {}
    for id, key in pairs(type(cfg.mobs) == "table" and cfg.mobs or {}) do
        if type(id) == "string" and (known[key] or key == "none") then mobs[id] = key end
    end
    cfg.mobs = mobs
    local pos = cfg.panelPos
    if not (type(pos) == "table" and type(pos[1]) == "string" and type(pos[2]) == "string" and tonumber(pos[3]) and tonumber(pos[4])) then
        cfg.panelPos = nil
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
        if casters[unit] then return end
        casters[unit] = true
        onFirstCast(unit)
        ns.LogMob("cast", unit)
    end)
    f:RegisterUnitEvent("UNIT_SPELLCAST_START", unit)
    f:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", unit)
end

-- "Creature-0-<server>-<map>-<zone>-<npc id>-<spawn>" -> npc id
function ns.NpcFromGUID(guid)
    return type(guid) == "string" and tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")) or nil
end

local exactKeys = {} -- nameplate token -> "id:<npc id>" read earlier: outside the id may turn secret once the fight starts

function ns.ForgetMob(unit) casters[unit], exactKeys[unit] = nil, nil end -- the token is reused for the next enemy

-- The nameplate token of a unit ("target" -> "nameplate3"), or nil.
local function tokenOf(unit)
    if unit:find("^nameplate") then return unit end
    local plate = read(C_NamePlate.GetNamePlateForUnit, unit)
    local token = plate and plate.namePlateUnitToken
    if issecretvalue(token) then return nil end
    return token
end

local function sawCast(unit) return casters[tokenOf(unit) or unit] == true end

-- What the game reveals without a database entry: category key or nil.
local function automaticKind(unit)
    if MINIBOSS_RANK[read(UnitClassification, unit) or ""] or read(UnitIsLieutenant, unit) == true then return "miniboss" end
    if sawCast(unit) then return "caster" end
    -- Melee creatures report rage or energy. A readable maximum of 0 rules out one without any power; a secret one does not.
    if read(UnitPowerType, unit) == MANA and read(UnitPowerMax, unit, MANA) ~= 0 then return "caster" end
    return nil
end

----------------------------------------------------------------------------------------------------
-- The mob database
----------------------------------------------------------------------------------------------------

function ns.IsMob(unit)
    return read(UnitExists, unit) == true and read(UnitIsPlayer, unit) ~= true and read(UnitCanAttack, "player", unit) ~= false
end

-- The database key of an enemy, and whether it is exact (npc id) or a profile. nil: it cannot be told apart from others.
-- Profiles only count inside instances; outside, level and rank would match half a continent.
function ns.MobKey(unit)
    local id = ns.NpcFromGUID(read(UnitGUID, unit))
    local token = tokenOf(unit)
    if id then
        if token then exactKeys[token] = "id:" .. id end
        return "id:" .. id, true
    end
    if token and exactKeys[token] then return exactKeys[token], true end
    local _, place, _, _, _, _, _, map = GetInstanceInfo()
    if place ~= "party" and place ~= "raid" then return nil end
    local level, rank, power = read(UnitLevel, unit), read(UnitClassification, unit), read(UnitPowerType, unit)
    if not (map and level and rank and power) then return nil end
    return "like:" .. map .. ":" .. level .. ":" .. rank .. ":" .. power, false
end

function ns.FindCategory(key)
    for i, c in ipairs(TrisThreatDB.dungeon.categories) do
        if c.key == key then return c, i end
    end
end

function ns.CategoryName(category)
    local base = builtIn[category.key]
    return category.name or base and (ns.L[base.name] or base.name) or category.key
end

function ns.CategoryIsBuiltIn(key) return builtIn[key] ~= nil end

-- kind: a category key, "none" (never colored) or nil (forget the entry: automatic again). False: the enemy has no key.
function ns.AssignMob(unit, kind)
    local key = ns.IsMob(unit) and ns.MobKey(unit)
    if not key then return false end
    TrisThreatDB.dungeon.mobs[key] = kind
    return true
end

function ns.AddCategory(name)
    local list = TrisThreatDB.dungeon.categories
    name = ns.CleanCategoryName(name)
    if not name or #list >= ns.MAX_CATEGORIES then return nil end
    local n = 1
    while ns.FindCategory("own" .. n) do n = n + 1 end
    local category = { key = "own" .. n, name = name, color = { 1, 1, 1 } }
    list[#list + 1] = category
    return category
end

-- An empty name gives a built-in category its own name back and leaves the others unchanged.
function ns.RenameCategory(key, name)
    local category = ns.FindCategory(key)
    if not category then return end
    name = ns.CleanCategoryName(name)
    if name or builtIn[key] then category.name = name end
end

function ns.DeleteCategory(key)
    local _, index = ns.FindCategory(key)
    if not index or builtIn[key] then return false end
    local cfg = TrisThreatDB.dungeon
    table.remove(cfg.categories, index)
    for mob, kind in pairs(cfg.mobs) do
        if kind == key then cfg.mobs[mob] = nil end
    end
    return true
end

-- The category key an enemy shows, or nil. Second value: true when it comes from the database.
function ns.MobKind(unit)
    if read(UnitIsPlayer, unit) then return nil end
    local key = ns.MobKey(unit)
    local stored = key and TrisThreatDB.dungeon.mobs[key]
    if stored then return stored ~= "none" and stored or nil, true end
    return automaticKind(unit), false
end

function ns.MobColor(unit)
    if not ns.DungeonActive() then return nil end
    local kind = ns.MobKind(unit)
    local category = kind and ns.FindCategory(kind)
    return category and category.color or nil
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
    if not (TrisThreatDB and TrisThreatDB.debugLog and ns.IsMob(unit)) then return end
    local _, kind, _, _, _, _, _, map = GetInstanceInfo()
    local situation = source .. " place=" .. tostring(kind) .. "/" .. tostring(map)
        .. " combat=" .. tostring(InCombatLockdown()) .. " dead=" .. show(UnitIsDead, unit)
    local guid, name, plate, tip = show(UnitGUID, unit), show(UnitName, unit), show(plateName, unit), show(tooltipName, unit)
    local identity = " id=" .. tostring(ns.NpcFromGUID(guid) or guid) .. " name=" .. name .. " plateText=" .. plate .. " tooltip=" .. tip
        .. " restricted=" .. show(C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret, unit)
    local traits = " level=" .. show(UnitLevel, unit) .. " rank=" .. show(UnitClassification, unit)
        .. " power=" .. show(UnitPowerType, unit) .. " maxMana=" .. show(UnitPowerMax, unit, MANA)
        .. " lieutenant=" .. show(UnitIsLieutenant, unit) .. " boss=" .. show(UnitIsBossMob, unit)
        .. " type=" .. show(UnitCreatureType, unit) .. " casts=" .. tostring(sawCast(unit))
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
