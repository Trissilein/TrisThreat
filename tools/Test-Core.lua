local function check(name, condition, detail)
    if not condition then error("FAIL " .. name .. (detail and (" " .. detail) or "")) end
    print("PASS " .. name)
end

-- Normalize: defaults, repair, clamp, idempotent
local db = ns.NormalizeDB(nil)
check("threat scale defaults to absolute and preserves relative", db.threatScale == "absolute"
    and ns.NormalizeDB({ threatScale = "relative" }).threatScale == "relative"
    and ns.NormalizeDB({ threatScale = "invalid" }).threatScale == "absolute")
check("empty db gets defaults", db.enabled and db.role == "auto" and db.offsetX == 0
    and db.scale == 1 and db.minimap.hide == false and db.colorBar == false)
local bad = ns.NormalizeDB({ role = "x", offsetX = 500, offsetY = -500, scale = 9, hideTrivial = false,
    minimap = { hide = true } })
check("bad values are repaired", bad.role == "auto" and bad.offsetX == 400
    and bad.offsetY == -400 and bad.scale == 2)
check("explicit false and minimap hide survive", bad.hideTrivial == false and bad.minimap.hide == true)
check("the diagnostic log is off by default, a saved value stays, and it stays a boolean",
    ns.NormalizeDB(nil).debugLog == false and ns.NormalizeDB({ debugLog = true }).debugLog == true
    and ns.NormalizeDB({ debugLog = false }).debugLog == false and ns.NormalizeDB({ debugLog = "yes" }).debugLog == false)
local twice = ns.NormalizeDB(ns.NormalizeDB({ offsetX = 12.4 }))
check("idempotent and rounded offsets", twice.offsetX == 12)
check("offset limit is 400 in every direction", ns.ClampOffset(401) == 400 and ns.ClampOffset(-401) == -400
    and ns.ClampOffset("abc") == 0 and ns.ClampOffset(nil) == 0)

-- Safe target: status nil/0 only; select one candidate by target, lead, and holder priority.
check("safe status: not on the list or 0", ns.IsSafeStatus(nil) and ns.IsSafeStatus(0))
check("unsafe status: 1..3 and unreadable", not ns.IsSafeStatus(1) and not ns.IsSafeStatus(2)
    and not ns.IsSafeStatus(3) and not ns.IsSafeStatus(false))
-- Safe = A (holder leads clearly) and B (your threat is low) and C (holder targets this enemy). Full matrix;
-- "secret" = the API value was not readable, so the field is nil.
local SECRET = nil
local function info(a, b, c, variant)
    local t = { targeted = c, status = 0, share = 20, lead = 200 }
    if not a then t.lead = 120 end                 -- readable lead below 150
    if not b then t.share = 85 end                 -- readable share at/above 60 %
    if variant == "secret" then t.lead, t.leadCategory = SECRET, a and 0 or 2; t.share = SECRET end
    if variant == "secret" and not b then t.status = 1 end -- secret share: only the status can say "not low"
    return t
end
local matrixOK, matrixDetail = true, ""
for _, variant in ipairs({ "readable", "secret" }) do
    for _, a in ipairs({ true, false }) do for _, b in ipairs({ true, false }) do for _, c in ipairs({ true, false }) do
        local got = ns.IsSafeTarget(info(a, b, c, variant)) == true
        if got ~= (a and b and c) then
            matrixOK = false
            matrixDetail = matrixDetail .. string.format(" %s A=%s B=%s C=%s->%s", variant, tostring(a), tostring(b), tostring(c), tostring(got))
        end
    end end end
end
check("safe matrix: glow only when A, B and C hold (readable and secret values)", matrixOK, matrixDetail)
check("holder target alone is not enough: high own share", not ns.IsSafeTarget({ targeted = true, status = 0, share = 90, leadCategory = 0 }))
check("status 0 near aggro (lead 140) gets no glow", not ns.IsSafeTarget({ targeted = true, status = 0, lead = 140 }))
check("not targeted by the holder: no glow even with a huge lead", not ns.IsSafeTarget({ targeted = false, status = nil, lead = 0 }))
check("holder target unreadable (nil): not a veto, the other conditions decide",
    ns.IsSafeTarget({ targeted = nil, status = 0, share = 20, lead = 200 })
    and not ns.IsSafeTarget({ targeted = nil, status = 0, share = 90, lead = 200 })
    and not ns.IsSafeTarget({ targeted = nil, status = 0, lead = 120 })
    and not ns.IsSafeTarget({ targeted = nil, status = 2, lead = 200 }))
check("not on the list and holder alone on it: safe", ns.IsSafeTarget({ targeted = true, status = nil, lead = 0 }))
check("not on the list: a stale share does not matter", ns.IsSafeTarget({ targeted = true, status = nil, share = 99, lead = 300 }))
check("everything secret: no glow", not ns.IsSafeTarget({ targeted = true, status = 0 })
    and not ns.IsSafeTarget({ targeted = true, status = false, leadCategory = 0 }))
check("share threshold is 60 %", ns.IsSafeTarget({ targeted = true, status = 0, share = 59.9, lead = 150 })
    and not ns.IsSafeTarget({ targeted = true, status = 0, share = 60, lead = 150 }))

local picks = ns.PickSafe({
    a = { holder = "party1", leadScore = 200 },
    b = { holder = "party2", leadScore = -1 },
})
check("two tanks, two targets: both glow", picks.a and picks.b)
picks = ns.PickSafe({
    a = { holder = "party1", leadScore = 160 },
    b = { holder = "party1", leadScore = 300 },
})
check("one holder, two candidates: only the larger lead", picks.b and not picks.a)
check("no candidates: nothing", next(ns.PickSafe({})) == nil)
check("safeGlow defaults on and normalizes", ns.NormalizeDB({}).safeGlow == true
    and ns.NormalizeDB({ safeGlow = false }).safeGlow == false)

-- Glow settings and profile
local gd = ns.NormalizeDB({ glowReach = 500, glowStrength = 1, glowFeather = "x" })
check("glow settings are clamped and defaulted", gd.glowReach == 80 and gd.glowStrength == 10 and gd.glowFeather == 100)
local wd = ns.NormalizeDB({ glowWidth = -28, glowOffset = -4 })
check("retired glow width and offset are dropped", wd.glowWidth == nil and wd.glowOffset == nil)
-- Indicators: glow Length/X/Y and the Arrows
local id = ns.NormalizeDB({})
check("indicator defaults: glow offsets 0, cyan glow, arrows off with a cyan 1.0 / gap 4 / y 0 look",
    id.glowLength == 0 and id.glowX == 0 and id.glowY == 0 and id.safeGlowColor[1] == 0.2 and id.safeGlowColor[2] == 0.85
    and id.safeGlowColor[3] == 1 and id.arrows == false and id.arrowColor[1] == 0.2 and id.arrowColor[2] == 0.85
    and id.arrowColor[3] == 1 and id.arrowScale == 1 and id.arrowGap == 4 and id.arrowY == 0)
local sc = ns.NormalizeDB({ safeGlowColor = { 0.18, 0.85, 0.30 } })
check("a saved glow color stays (no migration to the new default)", sc.safeGlowColor[1] == 0.18 and sc.safeGlowColor[3] == 0.30)
local sc = ns.NormalizeDB({ scaleUp = "yes", scaleMax = 9 })
local sc2 = ns.NormalizeDB({ scaleMax = 0.2 })
check("Scale defaults off at 1.5, clamps to 1..2 and rejects junk", ns.NormalizeDB({}).scaleUp == false
    and ns.NormalizeDB({}).scaleMax == 1.5 and sc.scaleUp == false and sc.scaleMax == 2 and sc2.scaleMax == 1)
local hi = ns.NormalizeDB({ glowLength = 99, glowX = 99.4, glowY = -99, arrowScale = 9, arrowGap = 99, arrowY = -99 })
local lo = ns.NormalizeDB({ glowLength = -99, glowX = -99, glowY = 99, arrowScale = 0.1, arrowGap = -99, arrowY = 99 })
check("glow Length, X and Y clamp to -40..40", hi.glowLength == 40 and hi.glowX == 40 and hi.glowY == -40
    and lo.glowLength == -40 and lo.glowX == -40 and lo.glowY == 40)
check("arrow size clamps to 0.5..2, distance to -10..30, Y to -20..20", hi.arrowScale == 2 and hi.arrowGap == 30
    and hi.arrowY == -20 and lo.arrowScale == 0.5 and lo.arrowGap == -10 and lo.arrowY == 20)
local junk = ns.NormalizeDB({ glowLength = "x", glowX = {}, arrowScale = 0.74, arrowGap = 3.6, arrows = "yes",
    arrowColor = { 5, "x", -1 } })
check("garbage indicator values fall back or round; arrows stays a boolean; colors clamp",
    junk.glowLength == 0 and junk.glowX == 0 and junk.arrowScale == 0.7 and junk.arrowGap == 4 and junk.arrows == false
    and junk.arrowColor[1] == 1 and junk.arrowColor[2] == 0.85 and junk.arrowColor[3] == 0)
check("arrows can be switched on and normalizing twice changes nothing", ns.NormalizeDB({ arrows = true }).arrows == true
    and ns.NormalizeDB(ns.NormalizeDB({ arrowScale = 1.3, glowX = -7 })).arrowScale == 1.3
    and ns.NormalizeDB(ns.NormalizeDB({ glowX = -7 })).glowX == -7)
-- My target / Safe enemy groups
local tg = ns.NormalizeDB({})
check("group defaults: Safe enemy on, My target off with arrows + scale 1.3 and a gold look",
    tg.safeMark == true and tg.targetMark == false and tg.targetArrows == true and tg.targetScaleUp == true
    and tg.targetScale == 1.3 and tg.targetArrowColor[1] == 1 and tg.targetArrowColor[2] == 0.82 and tg.targetArrowColor[3] == 0
    and tg.targetArrowScale == 1 and tg.targetArrowGap == 4 and tg.targetArrowY == 0)
local tj = ns.NormalizeDB({ targetMark = "yes", targetScale = 9, targetArrowScale = 9, targetArrowGap = -99, targetArrowY = 99,
    targetArrowColor = { 5, "x", -1 }, safeMark = 0 })
check("target values clamp, junk falls back, switches stay booleans (a saved safeMark=false is not forced on)",
    tj.targetMark == false and tj.targetScale == 2 and tj.targetArrowScale == 2 and tj.targetArrowGap == -10
    and tj.targetArrowY == 20 and tj.targetArrowColor[1] == 1 and tj.targetArrowColor[2] == 0.82 and tj.targetArrowColor[3] == 0
    and tj.safeMark == false and ns.NormalizeDB({ safeMark = false }).safeMark == false)
check("arrow side shifts default to 0; left clamps to -80..30, right to -30..80", id.arrowLeftX == 0 and id.arrowRightX == 0 and tg.targetArrowRightX == 0
    and ns.NormalizeDB({ arrowRightX = 999 }).arrowRightX == 80 and ns.NormalizeDB({ targetArrowLeftX = -999 }).targetArrowLeftX == -80 and ns.NormalizeDB({ arrowLeftX = 999 }).arrowLeftX == 30)
check("the target's arrow look is independent of the safe enemy's", ns.NormalizeDB({ arrowGap = 20 }).targetArrowGap == 4
    and ns.NormalizeDB({ targetArrowGap = 20 }).arrowGap == 4)
check("glow coverage: full at the bar, none past the reach", ns.GlowCoverage(1, 24, 100) == 1 and ns.GlowCoverage(25, 24, 100) == 0)
check("glow coverage falls monotonically", ns.GlowCoverage(6, 24, 100) > ns.GlowCoverage(12, 24, 100)
    and ns.GlowCoverage(12, 24, 100) > ns.GlowCoverage(20, 24, 100))
check("low feather stays bright, then drops", ns.GlowCoverage(12, 24, 10) == 1 and ns.GlowCoverage(24, 24, 10) < 0.5)

-- Role resolution
local function api(tank, group, spec)
    return { tankAura = function() return tank end, groupRole = function() return group end, specRole = function() return spec end }
end
check("tank aura wins", ns.ResolveRole(api(true, "DAMAGER", nil)) == "tank")
check("group role tank", ns.ResolveRole(api(false, "TANK", nil)) == "tank")
check("group role healer", ns.ResolveRole(api(nil, "HEALER", nil)) == "healer")
check("group role damager", ns.ResolveRole(api(nil, "DAMAGER", "TANK")) == "damage")
check("no group role falls to spec role", ns.ResolveRole(api(nil, "NONE", "TANK")) == "tank")
check("spec healer", ns.ResolveRole(api(nil, nil, "HEALER")) == "healer")
check("nothing known is damage", ns.ResolveRole(api(nil, nil, nil)) == "damage")
check("erroring api is ignored", ns.ResolveRole({ tankAura = function() error("boom") end, groupRole = function() return "HEALER" end }) == "healer")
check("missing api table functions", ns.ResolveRole({}) == "damage")

-- Colors
local function key(status, role, off) return ns.StatusColorKey(status, role, off) end
check("not on threat list hides", key(nil, "tank") == nil and key(nil, "damage") == nil)
check("unreadable is grey", key(false, "tank") == "unknown" and key(false, "damage") == "unknown")
check("dps: 0 green 1 orange 2/3 red", key(0, "damage") == "good" and key(1, "damage") == "warn"
    and key(2, "damage") == "bad" and key(3, "damage") == "bad")
check("healer behaves like dps", key(3, "healer") == "bad" and key(0, "healer") == "good")
check("tank: 3 green 2 orange 1/0 red", key(3, "tank") == "good" and key(2, "tank") == "warn"
    and key(1, "tank") == "bad" and key(0, "tank") == "bad")
check("tank off-tank is blue below 2", key(0, "tank", true) == "offtank" and key(1, "tank", true) == "offtank"
    and key(2, "tank", true) == "warn")
check("off-tank never colors dps", key(0, "damage", true) == "good")

-- Filters
local d = ns.NormalizeDB({})
check("shown by default", ns.ShouldShow(d, "normal", false))
check("trivial hidden", not ns.ShouldShow(d, "trivial", false) and not ns.ShouldShow(d, "minus", false))
d.hideTrivial = false
check("trivial shown when allowed", ns.ShouldShow(d, "trivial", false))
d.showSolo = false
check("solo disabled and group remains visible", not ns.ShouldShow(d, "normal", false, false)
    and ns.ShouldShow(d, "normal", false, true))
d.enabled = false
check("disabled hides all", not ns.ShouldShow(d, "normal", true))

-- Gradient: green at 0 %, red at 100 %, mirrored for tanks, clamped
local function near(a, b) return math.abs(a - b) < 0.001 end
local g0, g50, g100 = ns.GradientColor(0, false), ns.GradientColor(50, false), ns.GradientColor(100, false)
check("dps gradient endpoints", near(g0[2], 0.85) and near(g0[1], 0.18) and near(g100[1], 0.90) and near(g100[2], 0.15))
check("dps gradient midpoint is yellow", near(g50[1], 0.97) and near(g50[2], 0.82))
local t0, t100 = ns.GradientColor(0, true), ns.GradientColor(100, true)
check("tank gradient is mirrored", near(t0[1], 0.90) and near(t100[2], 0.85))
local q = ns.GradientColor(25, false)
check("per-percent interpolation", q[1] > g0[1] and q[1] < g50[1] and q[2] < g0[2] and q[2] > g50[2])
check("gradient clamps and tolerates junk", near(ns.GradientColor(250, false)[1], 0.90) and near(ns.GradientColor(-5, false)[2], 0.85)
    and ns.GradientColor("x", false)[1] ~= nil)
check("off-tank color beats the gradient for tanks only", ns.ColorForPercent(10, "tank", true) == ns.COLORS.offtank
    and ns.ColorForPercent(10, "damage", true) ~= ns.COLORS.offtank)

-- Layout
local m = { barW = 190, barH = 20, levelShown = true, levelRight = true, levelW = 28, levelH = 25 }
local db2 = ns.NormalizeDB({})
check("defaults: badge right, make room, color number", db2.mode == "badge" and db2.side == "right" and db2.makeRoom
    and db2.colorText and not db2.colorBackground and not db2.colorBar and db2.stripText)
check("normalize repairs mode and side", ns.NormalizeDB({ mode = "x", side = "y" }).mode == "badge"
    and ns.NormalizeDB({ side = "middle" }).side == "right")
local b = ns.Layout("badge", "right", m, db2)
check("badge right chains to the level badge", b.points[1][2] == "level" and b.points[1][4] == 5 and b.room.rightX == b.w + 5
    and b.h == 25 and b.w == 50)
local bNoLevel = ns.Layout("badge", "right", { barW = 190, barH = 20 }, db2)
check("badge right without level badge sits on the bar", bNoLevel.points[1][2] == "bar" and bNoLevel.h == 25)
local bl = ns.Layout("badge", "left", m, db2)
check("badge left pushes raid icon left", bl.points[1][1] == "RIGHT" and bl.room.leftX == -(bl.w + 5) and bl.room.rightX == 0)
check("badge top pushes the name up", ns.Layout("badge", "top", m, db2).room.nameY == 27)
check("badge bottom lifts the health bar above the cast bar", ns.Layout("badge", "bottom", m, db2).room.nameY == 0
    and ns.Layout("badge", "bottom", m, db2).room.barY == 32)
local seg = ns.Layout("segment", "top", m, db2)
check("segment coerces top to left, no room", seg.look == "segment" and seg.points[1][1] == "LEFT" and seg.points[1][4] == 2 and seg.h == 17 and seg.room.healthTextX == 0)
check("segment right shifts the health text", ns.Layout("segment", "right", m, db2).room.healthTextX == -42)
local st = ns.Layout("strip", "left", m, db2)
check("strip coerces to top, full bar width, pushes name", st.look == "strip" and #st.points == 2 and st.w == 190
    and st.h == 7 and st.room.nameY == 12)
check("strip bottom lifts the health bar", ns.Layout("strip", "bottom", m, db2).points[1][1] == "TOPLEFT"
    and ns.Layout("strip", "bottom", m, db2).room.barY == 14)
local fl = ns.Layout("floating", "right", m, ns.NormalizeDB({ offsetX = 20, offsetY = -10, scale = 2 }))
check("floating uses offsets and scale", fl.scale == 2 and fl.points[1][4] == 10 and fl.points[1][5] == -3.5)

local tr = ns.Layout("badge", "topRight", m, db2)
check("badge top right sits on the bar's top-right corner and pushes the name", tr.points[1][1] == "BOTTOMRIGHT"
    and tr.points[1][3] == "TOPRIGHT" and tr.room.nameY == ns.Layout("badge", "top", m, db2).room.nameY)
check("topRight is a valid side", ns.NormalizeDB({ side = "topRight" }).side == "topRight")
local legacyDiag = ns.NormalizeDB({ safeReport = { "x" }, dump = { build = 1, lines = {} } })
check("normalize drops the legacy safeReport and dump keys", legacyDiag.safeReport == nil and legacyDiag.dump == nil)

-- Settings preview: snap spots and free placement
local zoneRects, inside = {}, true
for i, z in ipairs(ns.MOCK_ZONES) do
    local l, b, r, t = ns.MockZoneSnapRect(z)
    zoneRects[i] = { l, b, r, t }
    inside = inside and l >= 0 and b >= 0 and r <= ns.MOCK_W and t <= ns.MOCK_H and r > l and t > b
end
check("every snap spot lies inside the preview", inside and #zoneRects == 8)
local function spot(mode, side) for i, z in ipairs(ns.MOCK_ZONES) do if z.mode == mode and z.side == side then return i end end end
local function centerOf(i) local r = zoneRects[i]; return (r[1] + r[3]) / 2, (r[2] + r[4]) / 2 end
local ok = true
for i = 1, #zoneRects do
    local x, y = centerOf(i)
    ok = ok and ns.PickMockZone(x, y, zoneRects) == i
end
check("the center of each snap spot picks that spot", ok)
check("far from every spot picks none", ns.PickMockZone(600, 130, zoneRects) == nil)
local ox, oy = ns.MockFreeOffsets(500, 60, 1)
check("free offsets put the element center under the cursor", ox == 272 and math.abs(oy + 32.5) <= 1)
local cx0, cy0 = ns.MockFreeOffsets(-50, 500, 1)
check("free placement stays inside the preview", cx0 < 0 and cx0 > -210 and cy0 > 0 and cy0 < 80)
local fx = ns.MockFreeOffsets(1000, 60, 2)
check("free placement on the far right is reachable", fx > 250 and fx <= ns.OFFSET_LIMIT)

-- Tank lead: 100 % red, 150 % yellow, 200 % and more green
check("lead 100 is red", near(ns.LeadColor(100)[1], 0.90) and near(ns.LeadColor(100)[2], 0.15))
check("lead 150 is yellow", near(ns.LeadColor(150)[1], 0.97))
check("lead 200+ is green", near(ns.LeadColor(200)[2], 0.85) and near(ns.LeadColor(400)[2], 0.85))

-- Shield (Forever): tank unless the group role says otherwise; spec comes after it
local function apiS(tank, group, shield, spec)
    return { tankAura = function() return tank end, groupRole = function() return group end,
        shieldTank = function() return shield end, specRole = function() return spec end }
end
check("shield makes a solo warrior or paladin a tank", ns.ResolveRole(apiS(false, "NONE", true, "DAMAGER")) == "tank")
check("group role healer beats the shield", ns.ResolveRole(apiS(false, "HEALER", true, nil)) == "healer")
check("no shield falls through to spec", ns.ResolveRole(apiS(false, "NONE", false, "DAMAGER")) == "damage")

check("shield beats the default DAMAGER party role", ns.ResolveRole(apiS(false, "DAMAGER", true, nil)) == "tank")

-- Shield and another tank in the group
local function apiO(group, shield, other)
    return { groupRole = function() return group end, shieldTank = function() return shield end,
        otherTank = function() return other end }
end
local role, why = ns.ResolveRole(apiO("DAMAGER", true, false))
check("shield, no other tank: tank", role == "tank" and why == "shield")
role, why = ns.ResolveRole(apiO("DAMAGER", true, true))
check("shield, another tank in the group: damage", role == "damage" and why == "shieldOtherTank")
role, why = ns.ResolveRole(apiO("TANK", true, true))
check("own TANK role wins over another tank", role == "tank" and why == "groupTank")
check("every reason has a text", ns.ROLE_REASONS[why] ~= nil and ns.ROLE_REASONS.default ~= nil)

-- Holy paladin with a shield
local function apiH(group, shield, lean, other)
    return { groupRole = function() return group end, shieldTank = function() return shield end,
        talentLean = function() return lean end, otherTank = function() return other end }
end
role, why = ns.ResolveRole(apiH("DAMAGER", true, "healer", false))
check("shield with mostly Holy talents heals", role == "healer" and why == "shieldHoly")
check("talent lean needs 5 more Holy points", ns.TalentLean("PALADIN", 10, 6) == nil and ns.TalentLean("PALADIN", 11, 6) == "healer"
    and ns.TalentLean("WARRIOR", 30, 0) == nil and ns.TalentLean("PALADIN", nil, 3) == nil)
