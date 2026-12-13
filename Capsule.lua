local addonName, ns = ...
local issecretvalue = issecretvalue or function() return false end

local active = {}   -- unit token -> element
local pool = {}
local tints = {}    -- unit token -> color currently applied to the Blizzard health bar (threat color or safe purple)
local normalTints = {} -- unit token -> the threat color UpdateUnit wants (option "Color the health bar")
local safeTints = {}   -- unit token -> the safe enemy's purple, set and removed by RefreshSafe; it wins over normalTints
local safeArrows, arrowPool = {}, {} -- the safe enemy's Arrows
local targetArrows = {} -- the target's arrows (same pool of frames)
local safeSince = {} -- unit token -> GetTime() since it became a safe pick
local scaledLogged = {} -- unit token -> "readable" / "secret" / "nil": last logged class of its threat percentage
local preview       -- element shown on the target while the options window is open

----------------------------------------------------------------------------------------------------
-- Nameplate parts. Blizzard plates get the integrated modes; any other nameplate addon gets the floating
-- badge anchored to the plate (no knowledge of other addons' internals is used).
----------------------------------------------------------------------------------------------------

local function getParts(plate)
    local uf = plate.UnitFrame
    local container = uf and uf.HealthBarsContainer
    local bar = container and container.healthBar
    if bar and uf.IsVisible and uf:IsVisible() then
        local level = uf.PlayerLevelDiffFrame
        return { uf = uf, bar = bar, level = level, blizzard = true }
    end
    return { uf = plate, bar = plate, blizzard = false }
end
ns.GetParts = getParts

local function safeNumber(fn, obj)
    local ok, value = pcall(fn, obj)
    if ok and type(value) == "number" and not issecretvalue(value) then return value end
    return nil
end

-- Measurements for ns.Layout from the live (or mock) parts.
function ns.Measure(parts)
    local m = { barW = safeNumber(parts.bar.GetWidth, parts.bar) or 190, barH = safeNumber(parts.bar.GetHeight, parts.bar) or 20 }
    local level = parts.level
    if level and level:IsShown() then
        m.levelShown = true
        m.levelW = safeNumber(level.GetWidth, level)
        m.levelH = safeNumber(level.GetHeight, level)
        -- Forever anchors the badge to the bar's right edge, Retail to its left: read the side from the anchor.
        local ok, _, _, relPoint, offX = pcall(level.GetPoint, level, 1)
        m.levelRight = ok and type(relPoint) == "string" and relPoint:find("RIGHT") ~= nil
        m.levelGap = ok and type(offX) == "number" and not issecretvalue(offX) and math.abs(offX) or 0
        if not (m.levelW and m.levelH) then m.levelShown = false end
    end
    return m
end

local function hookLayout(uf)
    if uf.trisThreatHooked or type(uf.UpdateAnchors) ~= "function" then return end
    uf.trisThreatHooked = true
    hooksecurefunc(uf, "UpdateAnchors", function(self) ns.RoomWasReset(self) end)
end

-- Places an element on parts with the current settings. Returns the spec.
function ns.Arrange(el, parts)
    local db = TrisThreatDB
    local mode = (parts.blizzard or parts.mock) and db.mode or "floating"
    local spec = ns.Layout(mode, db.side, ns.Measure(parts), db)
    ns.PlaceElement(el, parts, spec)
    if parts.blizzard or parts.mock then
        if parts.blizzard then hookLayout(parts.uf) end
        local makeRoom = db.makeRoom and mode ~= "floating"
        ns.SyncRoom(parts.uf, makeRoom and spec.room or nil)
        -- Other addons' icons (quest markers ...) under a badge or strip move outward as well.
        if parts.blizzard and makeRoom and (mode == "badge" or mode == "strip") then
            ns.PushForeign(el, parts, ns.EffectiveSide(mode, db.side))
        else
            ns.ReleaseForeign(el)
        end
    end
    return spec
end

----------------------------------------------------------------------------------------------------
-- Health bar tint (Blizzard plates only, option "Color the health bar")
----------------------------------------------------------------------------------------------------

local function applyTint(bar, color)
    local texture = bar and bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    if texture and texture.SetVertexColor then
        pcall(texture.SetVertexColor, texture, color[1], color[2], color[3], 1)
    end
end

if CompactUnitFrame_UpdateHealthColor then
    hooksecurefunc("CompactUnitFrame_UpdateHealthColor", function(frame)
        local unit = frame and frame.unit
        if unit and not issecretvalue(unit) and frame.healthBar then
            if tints[unit] then applyTint(frame.healthBar, tints[unit]) end
        end
    end)
end

local function clearTint(unit, parts)
    if not tints[unit] then return end
    tints[unit] = nil
    if parts and parts.blizzard and CompactUnitFrame_UpdateHealthColor then
        pcall(CompactUnitFrame_UpdateHealthColor, parts.uf)
    end
end

-- The bar's tint is the safe purple while RefreshSafe wants it, otherwise the threat color (or Blizzard's own).
local function syncTint(unit, parts)
    local color = safeTints[unit] or normalTints[unit]
    if color and parts and parts.blizzard then
        tints[unit] = color
        applyTint(parts.bar, color)
    else
        clearTint(unit, parts)
    end
end

-- A removed nameplate token must keep no color: the token is reused for the next enemy.
local function forgetTint(unit)
    safeTints[unit], normalTints[unit], tints[unit] = nil, nil, nil
end

----------------------------------------------------------------------------------------------------
-- Pool
----------------------------------------------------------------------------------------------------

local function acquire()
    return table.remove(pool) or ns.CreateElement()
end

local function release(unit)
    local el = active[unit]
    if not el then return end
    active[unit] = nil
    for _, spec in ipairs({ { "safeArrows", safeArrows }, { "targetArrows", targetArrows } }) do
        local arrows = el[spec[1]]
        if arrows then
            spec[2][unit] = nil
            ns.DetachArrows(arrows)
            arrowPool[#arrowPool + 1] = arrows
            el[spec[1]] = nil
        end
    end
    ns.ReleaseForeign(el)
    normalTints[unit] = nil
    if el.parts then
        syncTint(unit, el.parts) -- the safe purple (RefreshSafe's) stays, the threat color goes
        if el.parts.blizzard then ns.SyncRoom(el.parts.uf, nil) end
    end
    el.parts = nil
    el:Hide()
    el:ClearAllPoints()
    el:SetParent(UIParent)
    pool[#pool + 1] = el
end

----------------------------------------------------------------------------------------------------
-- Gradient: a color curve evaluated by the engine, so a secret percentage still gives a color
----------------------------------------------------------------------------------------------------

local curves = {}   -- "dps" | "tank" | "lead" -> color curve (false = unavailable)

-- dps: scaled 0 green -> 100 red. tank: mirrored. lead: a tank's lead over the next player,
-- 100 % (about to lose it) yellow -> 200 % (twice the next player's threat) green.
local function buildCurve(kind)
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return false end
    local ok, curve = pcall(C_CurveUtil.CreateColorCurve)
    if not ok or not curve then return false end
    pcall(function()
        if curve.SetType and Enum and Enum.LuaCurveType then curve:SetType(Enum.LuaCurveType.Linear) end
        if kind == "lead" then
            for _, lead in ipairs({ 100, 200, 10000 }) do -- beyond 200 % keep the green
                local c = ns.LeadColor(lead)
                curve:AddPoint(lead, CreateColor(c[1], c[2], c[3], 1))
            end
            return
        end
        for _, stop in ipairs(ns.GRADIENT_STOPS) do
            local c = ns.GradientColor(stop[1], kind ~= "dps")
            curve:AddPoint(stop[1], CreateColor(c[1], c[2], c[3], 1))
        end
        -- Beyond the last stop (raw percentages can exceed it) keep the end color.
        local last = ns.GradientColor(100, kind ~= "dps")
        curve:AddPoint(10000, CreateColor(last[1], last[2], last[3], 1))
    end)
    return curve
end

-- Returns { r, g, b } (the numbers may be secret values) or nil when the curve cannot be evaluated.
local function curveColor(key, value)
    if value == nil then return nil end
    if key ~= "lead" then key = key == "tank" and "tank" or "dps" end
    if curves[key] == nil then curves[key] = buildCurve(key) end
    local curve = curves[key]
    if not curve then return nil end
    local ok, color = pcall(curve.Evaluate, curve, value)
    if not ok or not color then return nil end
    local ok2, r, g, b = pcall(color.GetRGB, color)
    if not ok2 or r == nil then return nil end
    return { r, g, b }
end

-- Used by /trist probe.
function ns.ProbeCurve(value)
    local color = curveColor("dps", value)
    return color ~= nil, color
end

----------------------------------------------------------------------------------------------------
-- Threat reading (every API result is checked for secret values before it is compared)
----------------------------------------------------------------------------------------------------

local function readStatus(unit)
    local ok, status = pcall(UnitThreatSituation, "player", unit)
    if not ok then return false end -- the API failed: unreadable, never an error in the update loop
    if status == nil then return nil end
    if issecretvalue(status) then return false end
    return status
end

-- A readable GUID or nil: on Forever UnitGUID can be secret in instances, and comparing a secret throws.
local function guidOf(unit)
    local ok, guid = pcall(UnitGUID, unit)
    if ok and type(guid) == "string" and not issecretvalue(guid) then return guid end
    return nil
end
ns.GuidOf = guidOf

local function formatPercent(value, prefix)
    if value == nil then return "" end
    if C_StringUtil and C_StringUtil.RoundToNearestString then
        return (prefix or "") .. C_StringUtil.RoundToNearestString(value) .. "%"
    end
    if issecretvalue(value) then return "" end
    return (prefix or "") .. math.floor(value + 0.5) .. "%"
end

local function holds(tankUnit, unit)
    if not UnitExists(tankUnit) then return false end
    local ok, status = pcall(UnitThreatSituation, tankUnit, unit)
    return ok and status ~= nil and not issecretvalue(status) and status == 3
end

-- A readable number from a threat API, or nil (missing, error, secret).
local function readNumber(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and type(value) == "number" and not issecretvalue(value) then return value end
    return nil
end

-- Your raw threat in % of the holder's (4th return of UnitDetailedThreatSituation), nil when secret.
local function rawShare(unit)
    if type(UnitDetailedThreatSituation) ~= "function" then return nil end
    local ok, _, _, _, raw = pcall(UnitDetailedThreatSituation, "player", unit)
    if ok and type(raw) == "number" and not issecretvalue(raw) then return raw end
    return nil
end

local function isMainTank(holder)
    if holder == "pet" or type(GetPartyAssignment) ~= "function" then return false end
    local ok, assigned = pcall(GetPartyAssignment, "MAINTANK", holder)
    return ok and not issecretvalue(assigned) and assigned == true
end

-- Only a holder's current target is a useful recommendation; prefer the assigned main tank when several hold it.
-- Returns true/false when it can be told, nil when not: in combat UnitIsUnit(holder.."target", plateUnit) comes back
-- nil (seen in the live log); then the nameplate system is asked whose plate the holder's target wears. Without an
-- answer the target is unknown (nil), which does not veto the safe enemy (see ns.IsSafeTarget).
local function targetedBy(holder, unit, plate)
    local same = UnitIsUnit(holder .. "target", unit)
    if same ~= nil and not issecretvalue(same) then return same == true end
    if plate and C_NamePlate and C_NamePlate.GetNamePlateForUnit then
        local ok, other = pcall(C_NamePlate.GetNamePlateForUnit, holder .. "target")
        if ok and other ~= nil and not issecretvalue(other) then return other == plate end
    end
    return nil
end

-- Is anybody besides the player (group members, their pets, your pet) on the mob's threat list?
local function onList(other, unit)
    if not UnitExists(other) then return false end
    local ok, status = pcall(UnitThreatSituation, other, unit)
    if not ok or status == nil then return false end
    return true -- a secret status still means "on the list"
end

function ns.OthersOnThreatList(unit)
    if onList("pet", unit) then return true end
    local prefix, count
    if IsInRaid and IsInRaid() then prefix, count = "raid", GetNumGroupMembers()
    elseif IsInGroup and IsInGroup() then prefix, count = "party", GetNumSubgroupMembers()
    else return false end
    for index = 1, count do
        local member = prefix .. index
        local same = UnitIsUnit(member, "player")
        if same == nil or issecretvalue(same) or not same then
            if onList(member, unit) or onList(prefix .. "pet" .. index, unit) then return true end
        end
    end
    return false
end

-- Prefer a group tank; without an assigned tank, allow another group member or your pet to qualify.
-- tanksOnly (the teal off-tank color): a healer or damage dealer holding it is no off-tank, only tanks and pets count.
local function holderOf(unit, tanksOnly)
    local pet = holds("pet", unit) and "pet" or nil
    local prefix, count
    if IsInRaid and IsInRaid() then prefix, count = "raid", GetNumGroupMembers()
    elseif IsInGroup and IsInGroup() then prefix, count = "party", GetNumSubgroupMembers()
    else return pet end
    local override = TrisThreatDB and TrisThreatDB.safeTankGUID
    if override then
        for index = 1, count do
            local member = prefix .. index
            local same = UnitIsUnit(member, "player")
            if same ~= nil and not issecretvalue(same) and not same
                and guidOf(member) == override then
                return holds(member, unit) and member or nil
            end
        end
        return nil
    end
    local firstTank, firstMember, hasTankRole
    for index = 1, count do
        local member = prefix .. index
        local same = UnitIsUnit(member, "player")
        if same ~= nil and not issecretvalue(same) and not same then
            local role = UnitGroupRolesAssigned(member)
            local tankAura = false
            if type(UnitHasEffectivelyTankAura) == "function" then
                local ok, value = pcall(UnitHasEffectivelyTankAura, member)
                tankAura = ok and value == true and not issecretvalue(value)
            end
            if role == "TANK" or tankAura then
                hasTankRole = true
                if holds(member, unit) then
                    if isMainTank(member) then return member end
                    firstTank = firstTank or member
                end
            elseif not issecretvalue(role) and holds(member, unit) then
                firstMember = firstMember or member
            end
        end
    end
    if tanksOnly then return firstTank or pet end
    return firstTank or (hasTankRole and pet) or firstMember or pet
end

local function otherHolds(unit) return holderOf(unit, true) ~= nil end

function ns.SafeTankGUIDPresent(guid)
    local prefix, count
    if IsInRaid and IsInRaid() then prefix, count = "raid", GetNumGroupMembers()
    elseif IsInGroup and IsInGroup() then prefix, count = "party", GetNumSubgroupMembers()
    else return false end
    for index = 1, count do
        local unit = prefix .. index
        local same = UnitIsUnit(unit, "player")
        if same ~= nil and not issecretvalue(same) and not same and guidOf(unit) == guid then return true end
    end
    return false
end

function ns.GetSafeTankUnit()
    local db = TrisThreatDB
    if db and db.safeTankGUID then
        local prefix, count
        if IsInRaid and IsInRaid() then prefix, count = "raid", GetNumGroupMembers()
        elseif IsInGroup and IsInGroup() then prefix, count = "party", GetNumSubgroupMembers()
        else return nil end
        for index = 1, count do
            local unit = prefix .. index
            local same = UnitIsUnit(unit, "player")
            if same ~= nil and not issecretvalue(same) and not same and guidOf(unit) == db.safeTankGUID then
                return unit, "manual"
            end
        end
        return nil
    end
    local prefix, count
    if IsInRaid and IsInRaid() then prefix, count = "raid", GetNumGroupMembers()
    elseif IsInGroup and IsInGroup() then prefix, count = "party", GetNumSubgroupMembers()
    else return nil end
    local best, bestRank
    for index = 1, count do
        local unit = prefix .. index
        local same = UnitIsUnit(unit, "player")
        if same ~= nil and not issecretvalue(same) and not same then
            local rank
            local assigned = type(GetPartyAssignment) == "function" and GetPartyAssignment("MAINTANK", unit)
            if assigned == true and not issecretvalue(assigned) then rank = 0
            elseif UnitGroupRolesAssigned(unit) == "TANK" then rank = 1
            elseif type(UnitHasEffectivelyTankAura) == "function" then
                local ok, aura = pcall(UnitHasEffectivelyTankAura, unit)
                if ok and aura == true and not issecretvalue(aura) then rank = 2 end
            end
            if rank and (not bestRank or rank < bestRank) then best, bestRank = unit, rank end
        end
    end
    if best then return best, "automatic" end
    local targetHolder = UnitExists("target") and holderOf("target")
    return targetHolder, targetHolder and "threat" or nil
end

local function safeClassification(unit)
    local value = UnitClassification and UnitClassification(unit)
    if issecretvalue(value) then return nil end
    return value
end

local function isTargetPlate(plate)
    return plate ~= nil and plate == C_NamePlate.GetNamePlateForUnit("target")
end

local function visiblePlate(plate)
    if not plate then return false end
    if type(plate.IsShown) == "function" then
        local ok, shown = pcall(plate.IsShown, plate)
        if ok and not issecretvalue(shown) and shown == false then return false end
    end
    return true
end

local function shouldDisplay(unit, db)
    local attackable = UnitCanAttack("player", unit)
    if issecretvalue(attackable) then attackable = true end
    local dead = UnitIsDead(unit)
    if issecretvalue(dead) then dead = false end
    return attackable and not dead and ns.ShouldShow(db, safeClassification(unit),
        IsInInstance and IsInInstance() or false, IsInGroup and IsInGroup() or false)
end

----------------------------------------------------------------------------------------------------
-- Update
----------------------------------------------------------------------------------------------------

function ns.UpdateUnit(unit, relative)
    local db = TrisThreatDB
    if not db then return end
    if db.threatScale == "relative" and relative == nil then
        if ns.QueueRefresh then ns.QueueRefresh() else ns.RefreshAll() end
        return
    end
    local relativeRow = relative and relative[unit]
    local plate = relativeRow and relativeRow.plate or C_NamePlate.GetNamePlateForUnit(unit)
    if not plate then release(unit); return end
    if (relativeRow and not relativeRow.displayable) or (not relativeRow and not shouldDisplay(unit, db)) then
        release(unit); return
    end
    local status
    if relativeRow and relativeRow.hasStatus then status = relativeRow.status
    else status = readStatus(unit) end
    if status == nil then release(unit); return end

    local role = ns.GetRole()
    local offTank
    if relativeRow and relativeRow.offTank ~= nil then offTank = relativeRow.offTank
    else offTank = status ~= false and role == "tank" and status < 3 and otherHolds(unit) end
    local color = ns.COLORS[ns.StatusColorKey(status, role, offTank)] or ns.COLORS.unknown
    local relativeFallback = relativeRow and relativeRow.fallback == true
    local _, _, _, scaled = pcall(UnitDetailedThreatSituation, "player", unit)
    -- Diagnostic: can the threat percentage be compared in Lua (readable) or only displayed (secret)? One line per change.
    if db.debugLog == true then
        local class = scaled == nil and "nil" or (issecretvalue(scaled) and "secret" or "readable")
        if scaledLogged[unit] ~= class then
            scaledLogged[unit] = class
            ns.DebugLog("safe", unit .. " threat percent " .. class .. (class == "readable" and (" " .. tostring(scaled)) or "")
                .. ", role " .. tostring(role) .. ", status " .. (status == false and "secret" or tostring(status)))
        end
    end
    -- Strip fill: value on [low, high]. Secret numbers are fine, the engine computes the fill.
    local fill, low, high = scaled, 0, 100
    local text = formatPercent(scaled) -- 0..100, 100 % = the aggro changes hands
    local holding = role == "tank" and status ~= false and status >= 2
    if offTank then
        color = ns.COLORS.offtank
    elseif holding and UnitThreatPercentageOfLead then
        -- Tanking: full and green with a big lead, shrinking and turning red as the next player closes in.
        local lead = relativeRow and relativeRow.lead
        if relativeRow and relativeRow.leadUnavailable then lead = nil
        elseif lead == nil then
            local okLead
            okLead, lead = pcall(UnitThreatPercentageOfLead, "player", unit)
            if not okLead then lead = nil end
        end
        -- Alone on the threat list there is no next player: a readable 0 means "all yours", so full and green.
        if lead ~= nil and not issecretvalue(lead) and lead <= 0 then lead = 200 end
        -- Nobody else on the threat list (solo, or the group has not touched it yet): the lead is then a secret 0
        -- (no next player), which would show an empty bar. The threat status of the others is readable, so
        -- check it: if none of them is on the list, it is all yours, full and green.
        local alone
        if relativeRow and relativeRow.alone ~= nil then alone = relativeRow.alone
        else alone = not ns.OthersOnThreatList(unit) end
        if alone then
            fill, low, high = 1, 0, 1
            color = ns.COLORS.good
        elseif lead ~= nil then
            fill, low, high = lead, 100, 200
            text = formatPercent(lead) -- holding it as a tank: how far you lead the next player
            color = curveColor("lead", lead) or color
        end
    elseif role == "tank" then
        -- A tank that lost the enemy; the fill shows how close it is to taking it back. Color by who has it: a healer deep
        -- dark red, a damage dealer orange, nobody readable red (a tank or pet holding it is the teal off-tank above).
        local holder = holderOf(unit)
        local holderRole = holder and holder ~= "pet" and UnitGroupRolesAssigned(holder)
        if issecretvalue(holderRole) then holderRole = nil end
        if holderRole == "HEALER" then color = ns.COLORS.healerHolds
        elseif holderRole == "DAMAGER" or holderRole == "NONE" then color = ns.COLORS.warn
        else color = ns.COLORS.bad end
    elseif scaled ~= nil then
        color = curveColor(role, scaled) or color
    end
    if relativeRow and relativeRow.fill ~= nil and not offTank then fill, low, high = relativeRow.fill, 0, 100 end

    local el = active[unit]
    if not el then el = acquire(); active[unit] = el end
    local parts = getParts(plate)
    if el.parts and el.parts.uf ~= parts.uf and el.parts.blizzard then ns.SyncRoom(el.parts.uf, nil) end
    el.parts = parts
    ns.Arrange(el, parts)
    ns.PaintElement(el, color, text, fill, isTargetPlate(plate), low, high, relativeFallback)

    -- Worth attacking (damage: nothing on you yet) or worth picking up (tank: lost it): the element grows (readable status).
    if status ~= false and (role == "tank" and status < 3 or role ~= "tank" and status == 0) then
        el:SetScale(el:GetScale() * 1.3)
    end

    normalTints[unit] = db.colorBar and parts.blizzard and color or nil
    syncTint(unit, parts) -- keeps the safe purple while this unit is the safe pick
end

local function plateUnit(plate)
    local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
    if unit == nil or issecretvalue(unit) then return nil end
    return unit
end

local function measuredTankLead(unit)
    if type(UnitThreatPercentageOfLead) ~= "function" then return nil, false end
    local ok, lead = pcall(UnitThreatPercentageOfLead, "player", unit)
    if not ok or lead == nil then return nil, false end
    if issecretvalue(lead) or type(lead) == "number" then return lead, true end
    return nil, false
end

local function readableOwnership(unit)
    if type(UnitDetailedThreatSituation) ~= "function" then return nil end
    local ok, tanking = pcall(UnitDetailedThreatSituation, "player", unit)
    if ok and type(tanking) == "boolean" and not issecretvalue(tanking) then return tanking end
    return nil
end

-- Only comparable player-held visible rows with a readable positive lead join the relative cohort.
local function relativeRows(plates, db, role)
    if db.threatScale ~= "relative" then return nil end
    local rows = {}
    local leads, maximum = {}, 0
    for _, plate in ipairs(plates) do
        local unit = plateUnit(plate)
        if unit then
            local row = { plate = plate, displayable = shouldDisplay(unit, db) }
            rows[unit] = row
            if role == "tank" and row.displayable then
                local status = readStatus(unit)
                row.hasStatus, row.status = true, status
                if status == false then
                    row.offTank, row.fallback = false, true
                elseif status ~= nil then
                    row.offTank = status < 3 and otherHolds(unit) or false
                    if status >= 2 then
                        row.alone = not ns.OthersOnThreatList(unit)
                        local lead, measured = measuredTankLead(unit)
                        local readable = measured and type(lead) == "number" and not issecretvalue(lead)
                        if measured then row.lead = lead else row.leadUnavailable = true end
                        local owns = status == 3 and true or readableOwnership(unit)
                        if not row.offTank and owns == nil then
                            row.fallback = true
                        elseif not row.offTank and owns == true then
                            -- A readable lead <= 0 while others are on the list: no next player either, same as alone.
                            if not row.alone and readable and lead <= 0 then row.alone = true end
                            if row.alone then
                                -- No comparison target: absolute full green, never a fallback marker (even if the lead is secret).
                            elseif readable and lead > 0 and lead < math.huge then
                                -- Only visible plates join the cohort (hidden ones must not shrink the others).
                                if visiblePlate(plate) then
                                    leads[unit] = lead
                                    if lead > maximum then maximum = lead end
                                end
                            else
                                row.fallback = true
                            end
                        end
                    end
                end
            end
        end
    end
    if maximum > 0 then
        for unit, lead in pairs(leads) do
            rows[unit].fill = lead / maximum * 100
        end
    end
    return rows
end

----------------------------------------------------------------------------------------------------
-- Safe target: a purple health bar on every enemy a tank (or pet) targets and leads clearly while your threat is low
----------------------------------------------------------------------------------------------------

ns.safeTints = safeTints
ns.safeArrows = safeArrows
ns.targetArrows = targetArrows

-- One set of arrows of one plate: faded in while `on`, faded out, detached and pooled when not.
-- registry[unit] = the frame, owner field = where the plate's element remembers it; place(frame) anchors it.
local function syncSafe(registry, pool, field, unit, on, make, place)
    local g = registry[unit]
    if not on then
        if g and not g.removing then
            g.removing = true
            ns.FadeBroadGlow(g, g:GetAlpha(), 0, 0.1, function()
                if registry[unit] ~= g or not g.removing then return end
                registry[unit] = nil
                if active[unit] and active[unit][field] == g then active[unit][field] = nil end
                ns.DetachBroadGlow(g)
                pool[#pool + 1] = g
            end)
        end
        return
    end
    local needsFade = not g or g.removing
    if not g then
        g = table.remove(pool) or make()
        g:SetAlpha(0)
        registry[unit] = g
    end
    g.removing = false
    if active[unit] then active[unit][field] = g end
    place(g)
    g:Show()
    if needsFade then ns.FadeBroadGlow(g, g:GetAlpha(), 1, 0.15) end
end

-- The target's larger nameplate (its UnitFrame, which carries bar, name and our parts) grows to
-- db.targetScale. Probed in game (/trist scale): SetScale on a Blizzard plate frame works in and out of combat, is not
-- protected, and Blizzard does not reset it. Plates are recycled, so the old scale is put back whenever the indicator
-- goes off, the unit changes plate or the plate is removed.
local scaledPlates = {} -- unit token -> { uf = UnitFrame, old = scale before we touched it }
local function resetPlateScale(unit)
    local s = scaledPlates[unit]
    if not s then return end
    scaledPlates[unit] = nil
    pcall(s.uf.SetScale, s.uf, s.old)
    if s.pinned then -- Blizzard anchors the UnitFrame with SetAllPoints(plate): put that back
        pcall(s.uf.ClearAllPoints, s.uf)
        pcall(s.uf.SetAllPoints, s.uf, s.plate)
    end
end
ns.ResetPlateScale = resetPlateScale

local function syncPlateScale(unit, plate, size) -- size: the scale to give the plate, nil/false = back to normal
    local parts = size and plate and getParts(plate)
    if not (parts and parts.blizzard) then resetPlateScale(unit); return end
    local s = scaledPlates[unit]
    if s and s.uf ~= parts.uf then resetPlateScale(unit); s = nil end
    if not s then
        local ok, old = pcall(parts.uf.GetScale, parts.uf)
        if not (ok and type(old) == "number" and not issecretvalue(old)) then old = 1 end
        s = { uf = parts.uf, old = old }
        scaledPlates[unit] = s
    end
    -- Blizzard anchors the UnitFrame with SetAllPoints(plate), so a plain SetScale would grow only what has a fixed size
    -- (bar height, text) while the width stays: a chubby bar. Pinning it to the plate's center with the plate's size
    -- makes the whole frame grow evenly. An unreadable plate size keeps the plain scale.
    if not s.pinned then
        local okS, w, h = pcall(plate.GetSize, plate)
        if okS and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 and not issecretvalue(w) and not issecretvalue(h) then
            s.pinned, s.plate, s.w, s.h = true, plate, w, h
            pcall(s.uf.ClearAllPoints, s.uf)
            pcall(s.uf.SetPoint, s.uf, "CENTER", plate, "CENTER", 0, 0)
            pcall(s.uf.SetSize, s.uf, w, h)
        end
    end
    pcall(s.uf.SetScale, s.uf, size)
    if TrisThreatDB and TrisThreatDB.debugLog == true and not s.logged then -- one measurement per scaled plate (/trist log)
        s.logged = true
        local function num(frame, method)
            if not frame then return "-" end
            local ok, v = pcall(frame[method], frame)
            return ok and type(v) == "number" and not issecretvalue(v) and ("%.1f"):format(v) or "?"
        end
        local function measure(label)
            local uf, container = s.uf, s.uf.HealthBarsContainer
            ns.DebugLog("scale", ("%s %s: pinned %s (plate size %sx%s), scale %s, uf %sx%s, bar %sx%s, plate %sx%s, effective %s"):format(
                unit, label, tostring(s.pinned == true), tostring(s.w), tostring(s.h),
                num(uf, "GetScale"), num(uf, "GetWidth"), num(uf, "GetHeight"), num(container, "GetWidth"), num(container, "GetHeight"),
                num(plate, "GetWidth"), num(plate, "GetHeight"), num(uf, "GetEffectiveScale")))
        end
        pcall(measure, "now")
        C_Timer.After(0.3, function() pcall(measure, "0.3 s later") end)
    end
end

-- One plate's marks. safeOn: it is the safe pick (Arrows: arrows). tintOn: its bar shows the safe purple (the safe
-- pick that is not your target). targetOn: it is your target (Arrows: targetArrows, Size: targetScaleUp). Both: the
-- target's arrows replace the safe ones (two pairs on one bar would overlap).
local function setMarks(unit, plate, safeOn, targetOn, tintOn)
    local db = TrisThreatDB
    syncPlateScale(unit, plate, targetOn and db.targetScaleUp and (db.targetScale or 1.3) or nil)
    local parts = plate and getParts(plate)
    local was = safeTints[unit]
    safeTints[unit] = tintOn and parts and parts.blizzard and db.safeColor or nil
    if was ~= nil or safeTints[unit] ~= nil then syncTint(unit, parts) end -- also re-applies after Blizzard repainted
    local targetArrowsOn = targetOn and db.targetArrows
    syncSafe(safeArrows, arrowPool, "safeArrows", unit, safeOn and db.arrows and not targetArrowsOn, ns.CreateArrows, function(f)
        ns.PlaceArrows(f, getParts(plate))
    end)
    syncSafe(targetArrows, arrowPool, "targetArrows", unit, targetArrowsOn, ns.CreateArrows, function(f)
        ns.PlaceArrows(f, getParts(plate), "target")
    end)
end

-- Settings "Test" button: shows the safe purple on the current target for a moment, whatever its real threat
-- (and although it is the target, which normally shows the threat colors).
local testUnit
function ns.TestSafe()
    local plate = C_NamePlate.GetNamePlateForUnit("target")
    local unit = plate and plateUnit(plate)
    if not unit then return false end
    testUnit = unit
    ns.RefreshSafe()
    C_Timer.After(1.6, function() testUnit = nil; ns.RefreshSafe() end)
    return true
end

local function safeInfo(unit, status, holder, plate)
    return {
        status = status,
        share = status ~= nil and rawShare(unit) or nil,
        lead = readNumber(UnitThreatPercentageOfLead, holder, unit),
        leadCategory = readNumber(UnitThreatLeadSituation, holder, unit),
        targeted = targetedBy(holder, unit, plate),
    }
end

if ns.Log then ns.Log.SetCap("safe", 600); ns.Log.SetCap("scale", 60); ns.Log.SetCap("reach", 20) end

local function show(value)
    if value == nil then return "-" end
    if issecretvalue(value) then return "secret" end
    return tostring(value)
end

-- Coarse classes, so the automatic log only writes when the decision really changes (not on every lead number).
local function leadClass(value)
    if type(value) ~= "number" then return show(value) end
    if value <= 0 then return "alone" end
    return value >= ns.SAFE_LEAD and ">=" .. ns.SAFE_LEAD or "<" .. ns.SAFE_LEAD
end
local function shareClass(value)
    if type(value) ~= "number" then return show(value) end
    return value >= ns.SAFE_SHARE and ">=" .. ns.SAFE_SHARE or "<" .. ns.SAFE_SHARE
end

-- Everything the safe decision sees for one plate: (full text, coarse signature).
local function describeUnit(unit, status, holder, info)
    local s = status == false and "secret" or show(status)
    if not holder then
        local text = "status " .. s .. ", no holder"
        return text, text
    end
    local raw = UnitIsUnit(holder .. "target", unit)
    local lookup = "-"
    if C_NamePlate and C_NamePlate.GetNamePlateForUnit then
        local ok, other = pcall(C_NamePlate.GetNamePlateForUnit, holder .. "target")
        lookup = not ok and "error" or other == nil and "none" or issecretvalue(other) and "secret"
            or (other == C_NamePlate.GetNamePlateForUnit(unit) and "same" or "other")
    end
    local safe = ns.IsSafeTarget(info) and "SAFE" or "no"
    local text = "status " .. s .. ", holder " .. holder .. ", holder target exists " .. show(UnitExists(holder .. "target"))
        .. ", same raw " .. show(raw) .. " (" .. type(raw) .. "), plate lookup " .. lookup .. ", targeted " .. show(info.targeted)
        .. ", lead " .. show(info.lead) .. ", leadCat " .. show(info.leadCategory) .. ", share " .. show(info.share)
        .. " -> " .. safe
    -- "not on the list" (nil) and 0 flap against each other while fighting: one class, or the log fills with pairs
    local statusClass = (status == nil or status == 0) and "low" or s
    local sig = "status " .. statusClass .. ", holder " .. holder .. ", lookup " .. lookup .. ", targeted " .. show(info.targeted) .. ", lead "
        .. leadClass(info.lead) .. ", leadCat " .. show(info.leadCategory) .. ", share " .. shareClass(info.share) .. " -> " .. safe
    return text, sig
end

local logSig = {} -- key -> last coarse signature that was written
local function logChange(key, text, sig)
    sig = sig or text
    if logSig[key] == sig then return end
    logSig[key] = sig
    ns.DebugLog("safe", text)
end

-- Role, group and combat context; with the role at "tank" the safe enemy is never computed, so this line matters.
local function contextText()
    local role = ns.GetRole()
    local _, why = ns.DetectRole()
    return "ctx role=" .. tostring(role) .. " (" .. tostring(why) .. "), enabled=" .. tostring(TrisThreatDB.enabled)
        .. ", safeMark=" .. tostring(TrisThreatDB.safeMark) .. ", arrows=" .. tostring(TrisThreatDB.arrows) .. ", group=" .. tostring(IsInGroup and IsInGroup())
        .. ", instance=" .. tostring(IsInInstance and IsInInstance()) .. ", combat=" .. tostring(InCombatLockdown and InCombatLockdown())
end

-- "/trist safe": what the safe-enemy decision sees for every nameplate (also written automatically, see RefreshSafe).
function ns.SafeReport()
    local rows = 0
    local function out(text)
        print(text)
        ns.DebugLog("safe", text)
    end
    out("|cffe0ad3dTrisThreat|r safe: " .. contextText())
    for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
        local unit = plateUnit(plate)
        if unit then
            rows = rows + 1
            local status = readStatus(unit)
            local holder = ns.IsSafeStatus(status) and holderOf(unit)
            local info = holder and safeInfo(unit, status, holder, plate)
            out("  " .. rows .. ". " .. (describeUnit(unit, status, holder, info)))
        end
    end
    if rows == 0 then out("  no nameplates") end
end

function ns.RefreshSafe()
    local db = TrisThreatDB
    local plates, candidates = {}, {}
    local logging = db and db.debugLog == true
    if logging then
        local context = contextText()
        logChange("ctx", context, (context:gsub("combat=%a+", "")))
    end
    -- "Safe enemy" marks: not for tanks. "My target" marks: any role, any target you can attack.
    local safeWanted = db and db.enabled and db.safeMark and ns.GetRole() ~= "tank"
    local targetWanted = db and db.enabled and db.targetMark and (db.targetArrows or db.targetScaleUp)
    local currentTarget = C_NamePlate.GetNamePlateForUnit("target") -- the safe purple gives way to the threat colors on it
    local targetPlate = targetWanted and currentTarget
    local targetUnit
    -- With every mark off the plates are still walked while a purple bar exists, to take it off again.
    if safeWanted or targetWanted or (db and db.enabled and testUnit) or next(safeTints) then
        for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
            local unit = plateUnit(plate)
            if unit then
                plates[unit] = plate
                local attackable = UnitCanAttack("player", unit)
                if issecretvalue(attackable) then attackable = true end
                local dead = UnitIsDead(unit)
                if issecretvalue(dead) then dead = false end
                if targetPlate and plate == targetPlate and attackable and not dead then targetUnit = unit end
                local showUnit = safeWanted and attackable and not dead
                    and ns.ShouldShow(db, safeClassification(unit), IsInInstance and IsInInstance() or false,
                        IsInGroup and IsInGroup() or false)
                if not safeWanted then
                    -- nothing to decide for the safe pick
                elseif showUnit then
                    local status = readStatus(unit)
                    local holder = ns.IsSafeStatus(status) and holderOf(unit)
                    local info = holder and safeInfo(unit, status, holder, plate)
                    if holder then
                        local safe, leadScore = ns.IsSafeTarget(info)
                        if safe then candidates[unit] = { holder = holder, leadScore = leadScore } end
                    end
                    if logging then
                        local text, sig = describeUnit(unit, status, holder, info)
                        logChange("u:" .. unit, unit .. " " .. text, unit .. " " .. sig)
                    end
                elseif logging then
                    logChange("u:" .. unit, unit .. " skipped (attackable=" .. show(attackable) .. ", dead=" .. show(dead)
                        .. ", visibility filter)")
                end
            end
        end
    end
    local picks, now = ns.PickSafe(candidates), GetTime()
    -- A new pick must hold for 0.3 s before it turns purple (no flicker); losing it is immediate.
    for unit in pairs(safeSince) do
        if not picks[unit] then safeSince[unit] = nil end
    end
    for unit in pairs(picks) do safeSince[unit] = safeSince[unit] or now end
    for unit, plate in pairs(plates) do
        local on = unit == testUnit or (safeSince[unit] ~= nil and now - safeSince[unit] >= 0.3)
        local tintOn = on and db.safeMark and (unit == testUnit or plate ~= currentTarget)
        setMarks(unit, plate, on, unit == targetUnit, tintOn)
    end
    for _, registry in ipairs({ safeTints, safeArrows, targetArrows, scaledPlates }) do
        for unit in pairs(registry) do
            if not plates[unit] then setMarks(unit, nil, false, false, false) end
        end
    end
end

function ns.RefreshAll()
    local plates = C_NamePlate.GetNamePlates() or {}
    local db = TrisThreatDB
    local snapshot
    if db and db.threatScale == "relative" then
        snapshot = relativeRows(plates, db, ns.GetRole())
    end
    local seen = {}
    for _, plate in ipairs(plates) do
        local unit = plateUnit(plate)
        if unit then
            seen[unit] = true
            ns.UpdateUnit(unit, snapshot)
        end
    end
    for unit in pairs(active) do
        if not seen[unit] then release(unit) end
    end
    ns.RefreshSafe()
    if preview and preview:IsShown() then ns.ShowPreview() end
    if ns.UpdateModeDisplay then ns.UpdateModeDisplay() end
end

-- Settings changed (mode, side, offsets, colors): re-place everything.
function ns.ApplyLayout()
    ns.RefreshAll()
end

----------------------------------------------------------------------------------------------------
-- Test mode: an element on the current target while the options window is open (no combat needed)
----------------------------------------------------------------------------------------------------

ns.previewPercent = 70
ns.previewOffTank = false
local previewParts, previewUnit

local function clearPreview()
    if previewParts then
        if preview then ns.ReleaseForeign(preview) end
        if previewUnit and not active[previewUnit] then
            clearTint(previewUnit, previewParts)
            if previewParts.blizzard then ns.SyncRoom(previewParts.uf, nil) end
        end
        previewParts, previewUnit = nil, nil
    end
end

function ns.ShowPreview()
    local plate = C_NamePlate.GetNamePlateForUnit("target")
    local unit = plate and plateUnit(plate)
    if not plate or (unit and active[unit]) then
        -- No target, or the target already shows its real threat element.
        clearPreview()
        if preview then preview:Hide() end
        return plate ~= nil
    end
    local parts = getParts(plate)
    if previewParts and previewParts.uf ~= parts.uf then clearPreview() end
    preview = preview or ns.CreateElement()
    previewParts, previewUnit = parts, unit
    preview.parts = parts
    ns.Arrange(preview, parts)
    local color = ns.ColorForPercent(ns.previewPercent, ns.GetRole(), ns.previewOffTank)
    ns.PaintElement(preview, color, ns.previewPercent .. "%", ns.previewPercent, true, 0, 100)
    if TrisThreatDB.colorBar and parts.blizzard and unit then
        tints[unit] = color
        applyTint(parts.bar, color)
    elseif unit then
        clearTint(unit, parts)
    end
    return true
end

function ns.HidePreview()
    clearPreview()
    if preview then preview:Hide() end
end

----------------------------------------------------------------------------------------------------
-- Events
----------------------------------------------------------------------------------------------------

local dirty, elapsed = false, 0
local safeDirty, safeTick = false, 0
local lastRole

function ns.QueueRefresh() dirty = true end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then return end
        TrisThreatDB = ns.NormalizeDB(TrisThreatDB)
        self:UnregisterEvent("ADDON_LOADED")
        for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
            "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
            "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_EQUIPMENT_CHANGED",
            "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TARGET_CHANGED" }) do
            pcall(self.RegisterEvent, self, name)
        end
        self:RegisterUnitEvent("UNIT_AURA", "player")
        self:SetScript("OnUpdate", function(_, delta)
            elapsed, safeTick = elapsed + delta, safeTick + delta
            if dirty and elapsed >= 0.1 then
                dirty, safeDirty, elapsed, safeTick = false, false, 0, 0
                ns.RefreshAll()
            elseif safeTick >= 0.5 or (safeDirty and safeTick >= 0.1) then
                -- Who a tank targets changes without a threat event: re-check twice a second.
                safeDirty, safeTick = false, 0
                ns.RefreshSafe()
            end
        end)
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        if TrisThreatDB and TrisThreatDB.threatScale == "relative" then dirty = true
        else ns.UpdateUnit(arg1) end
        safeDirty = true
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        safeTints[arg1] = nil -- release() then gives the bar Blizzard's color back
        release(arg1)
        forgetTint(arg1)
        resetPlateScale(arg1)
        if TrisThreatDB and TrisThreatDB.threatScale == "relative" then dirty = true end
        safeDirty = true
        if arg1 == previewUnit then clearPreview(); if preview then preview:Hide() end end
    elseif event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_THREAT_SITUATION_UPDATE" then
        if type(arg1) == "string" and not issecretvalue(arg1) and arg1:find("^nameplate") then
            if TrisThreatDB and TrisThreatDB.threatScale == "relative" then dirty = true
            else ns.UpdateUnit(arg1) end
            safeDirty = true
        else
            dirty = true
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        -- Target border on the badge, and the test element follows the target while the options are open.
        dirty = true
        safeDirty = true -- the target's own marks (arrows, size) move to the new target
        if ns.nameplatePreviewWanted and ns.nameplatePreviewWanted() then
            C_Timer.After(0, ns.ShowPreview) -- the new target's plate exists one frame later
        end
    elseif event == "UNIT_AURA" then
        -- A tank buff (Righteous Fury, Bear Form aura...) can change the detected role.
        local role = ns.GetRole()
        if role ~= lastRole then lastRole = role; dirty = true end
    else
        if event == "GROUP_ROSTER_UPDATE" and TrisThreatDB.safeTankGUID
            and not ns.SafeTankGUIDPresent(TrisThreatDB.safeTankGUID) then
            TrisThreatDB.safeTankGUID = nil
        end
        lastRole = ns.GetRole()
        dirty = true
    end
end)
