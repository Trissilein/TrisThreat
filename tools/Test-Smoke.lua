-- Smoke test: runs the UI and nameplate code against a permissive WoW API stub, for every mode and side.
local realPrint = print
local function check(name, condition, detail)
    if not condition then error("FAIL " .. name .. (detail and (" " .. detail) or "")) end
    realPrint("PASS " .. name)
end

local calls = {}
local Stub
local returns = {
    GetFrameLevel = function() return 1 end,
    GetAlpha = function(self) return rawget(self, "__alpha") or 1 end,
    SetAlpha = function(self, alpha)
        assert(type(alpha) == "number", "SetAlpha requires a number")
        rawset(self, "__alpha", alpha)
    end,
    Play = function(self) local finish = rawget(self, "__script_OnFinished"); if finish then finish(self) end end,
    GetWidth = function() return 190 end,
    GetHeight = function() return 20 end,
    GetScale = function() return 1 end,
    GetFrameStrata = function() return "DIALOG" end,
    IsShown = function() return true end,
    IsVisible = function() return true end,
    GetChecked = function() return true end,
    GetPoint = function(self) return "TOPLEFT", Stub(), "TOPRIGHT", 5, 3 end,
    GetAtlas = function() return "atlas" end,
    GetText = function() return "" end,
    GetStatusBarTexture = function() return Stub() end,
    CreateTexture = function() return Stub() end,
    CreateMaskTexture = function() return Stub() end,
    CreateFontString = function() return Stub() end,
    GetName = function() return nil end,
    GetStringWidth = function() return 80 end,
    CreateAnimationGroup = function() return Stub() end,
    CreateAnimation = function() return Stub() end,
    IsPlaying = function() return false end,
    GetEffectiveScale = function() return 1 end,
}
-- Unknown keys return a callable stub: works both as a method (obj:Foo()) and as a child region (obj.Low:SetText()).
function Stub(name)
    local obj = {}
    return setmetatable(obj, {
        __index = function(t, key)
            if returns[key] then return returns[key] end
            -- WoW methods and template regions are capitalized; lowercase keys are plain fields (nil when unset).
            if type(key) ~= "string" or not key:match("^%u") then return nil end
            local child = Stub(key)
            rawset(t, key, child)
            return child
        end,
        __call = function(self, owner, ...)
            calls[name or "?"] = (calls[name or "?"] or 0) + 1
            if name == "SetScript" and type(owner) == "table" then rawset(owner, "__script_" .. tostring(select(1, ...)), select(2, ...)) end
        end,
    })
end

_G.CreateFrame = function() return Stub() end
_G.UIParent = Stub()
_G.UISpecialFrames = {}
_G.STANDARD_TEXT_FONT = "font"
_G.GetLocale = function() return "enUS" end
_G.hooksecurefunc = function() end
_G.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, GetRGB = function(c) return c.r, c.g, c.b end } end
_G.C_CurveUtil = { CreateColorCurve = function()
    local points = {}
    return { SetType = function() end, AddPoint = function(_, x, c) points[#points + 1] = { x, c } end,
        Evaluate = function(_, x)
            if _G.issecretvalue and _G.issecretvalue(x) then return points[#points][2] end
            local best = points[1][2]; for _, p in ipairs(points) do if x >= p[1] then best = p[2] end end; return best
        end }
end }
_G.C_CurveUtil.CreateCurve = function() -- float curve: Step takes the value of the last point at or below x
    local points, kind = {}, nil
    return { SetType = function(_, k) kind = k end, AddPoint = function(_, x, y) points[#points + 1] = { x, y } end,
        points = points, GetKind = function() return kind end,
        Evaluate = function(_, x)
            assert(not (_G.issecretvalue and _G.issecretvalue(x)), "mock curve got a secret input")
            local best = points[1][2]; for _, p in ipairs(points) do if x >= p[1] then best = p[2] end end; return best
        end }
end
_G.Enum = { LuaCurveType = { Linear = 1, Step = 2 } }
_G.C_Texture = { GetAtlasInfo = function() return {} end }
_G.C_Timer = { After = function(_, fn) fn() end }
_G.C_StringUtil = { RoundToNearestString = function(v)
    if _G.issecretvalue and _G.issecretvalue(v) then return "protected" end
    return tostring(math.floor(v + 0.5))
end }
_G.UIDropDownMenu_SetWidth = function() end
_G.UIDropDownMenu_Initialize = function(_, fn) fn() end
_G.UIDropDownMenu_CreateInfo = function() return {} end
_G.UIDropDownMenu_AddButton = function() end
_G.UIDropDownMenu_SetText = function() end
_G.UIDropDownMenu_EnableDropDown = function(dd) rawset(dd, "__ddEnabled", true) end
_G.UIDropDownMenu_DisableDropDown = function(dd) rawset(dd, "__ddEnabled", false) end
_G.SlashCmdList = {}
_G.InCombatLockdown = function() return false end
local clock = 0
_G.GetTime = function() return clock end
_G.GetServerTime = function() return 1700000000 end -- ns.Log stamps entries with it (the harness has no os time())
_G.UnitHasEffectivelyTankAura = function() return false end
_G.UnitGroupRolesAssigned = function() return "NONE" end
_G.UnitThreatSituation = function() return 1 end
_G.UnitDetailedThreatSituation = function() return false, 1, 55, 60, 1000 end
_G.UnitThreatPercentageOfLead = function() return 130 end
_G.UnitCanAttack = function() return true end
_G.UnitIsDead = function() return false end
_G.UnitClassification = function() return "elite" end
_G.UnitExists = function() return false end
_G.IsInInstance = function() return false end
_G.IsInRaid = function() return false end
_G.IsInGroup = function() return false end
_G.print = function() end

local uf = Stub()
local bar = Stub()
bar.LeftText = Stub()
uf.HealthBarsContainer = { healthBar = bar }
uf.PlayerLevelDiffFrame = Stub()
uf.name = Stub()
uf.RaidTargetFrame = Stub()
uf.AurasFrame = { CrowdControlListFrame = Stub(), LossOfControlFrame = Stub() }
uf.UpdateAnchors = function() end
local plate = Stub()
plate.UnitFrame = uf
plate.namePlateUnitToken = "nameplate1"
_G.C_NamePlate = { GetNamePlateForUnit = function() return plate end, GetNamePlates = function() return { plate } end }

-- Secret-value stand-in: the API returns it, the addon must treat it as unreadable.
local SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
_G.issecretvalue = function(value) return value == SECRET end

for _, chunk in ipairs(MODULES) do chunk("TrisThreat", ns) end
TrisThreatDB = ns.NormalizeDB({})

do
    local createWidget = ns.CreateManaGoWidget
    local raid, party = false, false
    -- units[token] = { name, realm (nil = home realm), role, class }
    local units = { player = { "Self", nil, "DAMAGER", "MAGE" } }
    local power, protectedUnit = 0.75, nil
    local widgets = {}
    local function mockGlobal(name, fn)
        local old = _G[name]
        _G[name] = fn
        return function() _G[name] = old end
    end
    local restore = {
        mockGlobal("IsInRaid", function() return raid end),
        mockGlobal("IsInGroup", function() return raid or party end),
        mockGlobal("GetNumGroupMembers", function() return 5 end),
        mockGlobal("GetNumSubgroupMembers", function() return 2 end),
        mockGlobal("GetNormalizedRealmName", function() return "Home" end),
        mockGlobal("UnitExists", function(unit) return units[unit] ~= nil end),
        mockGlobal("UnitIsPlayer", function(unit) return units[unit] ~= nil end),
        mockGlobal("UnitFullName", function(unit) local u = units[unit]; if u then return u[1], u[2] end end),
        mockGlobal("UnitClass", function(unit) local u = units[unit]; if u then return u[4], u[4], 1 end end),
        mockGlobal("UnitGroupRolesAssigned", function(unit) return units[unit] and units[unit][3] end),
        mockGlobal("UnitIsUnit", function(a, b) return units[a] and units[b] and units[a][1] == units[b][1] end),
        mockGlobal("UnitPowerMax", function() return 5000 end),
        mockGlobal("UnitPowerPercent", function(unit, _, _, curve)
            if curve then return curve:Evaluate(power) end
            return unit == protectedUnit and SECRET or power
        end),
    }
    ns.CreateManaGoWidget = function(parent)
        local widget = createWidget(parent)
        widgets[#widgets + 1] = widget
        widget.Show = function(self) self.shown = true end
        widget.Hide = function(self) self.shown = false end
        widget.bar.SetValue = function(self, value) self.value = value end
        widget.light.SetVertexColor = function(self, r, g, b) self.rgb = { r, g, b } end
        widget.name.SetText = function(self, value) self.text = value end
        for _, key in ipairs({ "plus", "close", "grip", "dockBar", "dockName", "lockIcon" }) do
            widget[key].SetShown = function(self, value) self.shown = value end
            widget[key].SetPoint = function(self, point, rel, relPoint, x, y) self.at = { point, rel, relPoint, x, y } end
        end
        widget.zone.SetScale = function(self, value) self.scale = value end
        return widget
    end
    local function visible()
        local count = 0
        for _, widget in ipairs(widgets) do if widget.shown then count = count + 1 end end
        return count
    end
    local function near(a, b) return math.abs(a - b) < 1e-9 end

    -- Color: fixed ramp, same formula as the curve.
    local stops = ns.MANAGO_STOPS
    check("ManaGo ramp is 0 red, 33 orange, 50 yellow, 66 light green, 100 green",
        #stops == 5 and stops[1][1] == 0 and stops[2][1] == 0.33 and stops[3][1] == 0.5 and stops[4][1] == 0.66 and stops[5][1] == 1)
    local stopsOK = true
    for _, s in ipairs(stops) do
        local r, g, b = ns.GetManaGoColor(s[1] * 100)
        stopsOK = stopsOK and near(r, s[2]) and near(g, s[3]) and near(b, s[4])
    end
    check("ManaGo color hits every stop exactly", stopsOK)
    local mr, mg, mb = ns.GetManaGoColor(16.5)
    check("ManaGo color blends linearly between stops", near(mr, (stops[1][2] + stops[2][2]) / 2)
        and near(mg, (stops[1][3] + stops[2][3]) / 2) and near(mb, (stops[1][4] + stops[2][4]) / 2))
    local lr = ns.GetManaGoColor(-20)
    local hr = ns.GetManaGoColor(250)
    check("ManaGo color clamps out-of-range percents", near(lr, stops[1][2]) and near(hr, stops[5][2]))
    local sr, sg = ns.GetManaGoColor(SECRET)
    check("ManaGo color of a secret value is grey, no error", sr == 0.5 and sg == 0.5)
    check("ManaGo bar color is mana blue", ns.MANAGO_BAR_COLOR[3] > 0.9 and ns.MANAGO_BAR_COLOR[1] < 0.3)

    -- Curve points: Linear, one point per stop.
    local curves, createCurve = {}, _G.C_CurveUtil.CreateColorCurve
    _G.C_CurveUtil.CreateColorCurve = function()
        local c = createCurve()
        local setType, addPoint = c.SetType, c.AddPoint
        c.points = {}
        c.SetType = function(self, kind) self.type = kind; return setType(self, kind) end
        c.AddPoint = function(self, x, color) self.points[#self.points + 1] = { x, color }; return addPoint(self, x, color) end
        curves[#curves + 1] = c
        return c
    end
    local built = ns.BuildManaGoCurve()
    _G.C_CurveUtil.CreateColorCurve = createCurve
    local pointsOK = built ~= nil and built.type == Enum.LuaCurveType.Linear and #built.points == 5
    for i, s in ipairs(stops) do
        local p = built and built.points[i]
        pointsOK = pointsOK and p and p[1] == s[1] and p[2].r == s[2] and p[2].g == s[3] and p[2].b == s[4]
    end
    check("ManaGo curve is Linear with the five ramp points", pointsOK)

    -- Name-Realm identity.
    check("ManaGo key adds the home realm", ns.ManaGoKey("Bob", nil, "Home") == "Bob-Home" and ns.ManaGoKey("Bob", "", "Home") == "Bob-Home")
    check("ManaGo key keeps a foreign realm and drops its spaces", ns.ManaGoKey("Bob", "Other Realm", "Home") == "Bob-OtherRealm")
    check("ManaGo key rejects a protected name", ns.ManaGoKey(SECRET, nil, "Home") == nil)

    party = true
    units.party1 = { "Healer", "Other Realm", "HEALER", "PRIEST" }
    units.party2 = { "Mage", nil, "DAMAGER", "MAGE" }
    local candidates = ns.GetManaGoCandidates()
    local healer = ns.ResolveManaGo("Healer-OtherRealm", candidates)
    check("ManaGo resolves Name-Realm to the group unit", #candidates == 3 and healer and healer.unit == "party1"
        and healer.role == "HEALER" and healer.class == "PRIEST" and ns.ResolveManaGo("Self-Home", candidates).unit == "player")
    units.party1, units.party2 = units.party2, units.party1
    healer = ns.ResolveManaGo("Healer-OtherRealm", ns.GetManaGoCandidates())
    check("ManaGo resolves the same name after the roster tokens moved", healer and healer.unit == "party2")
    check("ManaGo does not resolve a name that left the group or an empty assignment",
        ns.ResolveManaGo("Gone-Home", candidates) == nil and ns.ResolveManaGo(nil, candidates) == nil)
    units.party1, units.party2 = units.party2, units.party1

    -- Migration: the old shape is dropped, one start bubble points at the player.
    local old = { enabled = true, auto = false, dock = "left", hidden = { a = true }, manual = { player = true },
        widgets = { x = {} }, group = { x = 1, perLine = 4 }, thresholds = { 25, 75 }, colors = { { 1, 0, 0 } } }
    local migrated = ns.NormalizeManaGo(old)
    check("ManaGo migration drops hidden/manual/widgets/group/dock/thresholds/colors", migrated == old
        and old.hidden == nil and old.manual == nil and old.widgets == nil and old.group == nil and old.dock == nil
        and old.thresholds == nil and old.colors == nil)
    check("ManaGo migration keeps enable/auto and adds one start bubble for the player",
        old.enabled == true and old.auto == false and #old.lights == 1 and old.lights[1].who == "Self-Home"
        and old.lights[1].scale == 1 and old.lights[1].bar == "bottom" and old.lights[1].name == "top")
    local fresh = ns.NormalizeManaGo(nil)
    check("ManaGo defaults: off, auto on, unlocked, one bubble", fresh.enabled == false and fresh.auto == true
        and fresh.locked == false and #fresh.lights == 1)
    local repaired = ns.NormalizeManaGo({ lights = { { who = "A-B", x = "bad", scale = 9, bar = "zzz", name = 5 }, "junk" } })
    local rl = repaired.lights[1]
    check("ManaGo repairs broken bubble fields and drops junk entries", #repaired.lights == 1 and rl.who == "A-B"
        and rl.x == 0 and rl.scale == 2 and rl.bar == "bottom" and rl.name == "top")
    local again = ns.NormalizeManaGo(old)
    check("ManaGo normalization is idempotent", again.lights == old.lights and #old.lights == 1)

    -- Controls: the x exists only from bubble 2 on, nothing editable while locked.
    local c1, c2 = ns.ManaGoControls(1, 3, false), ns.ManaGoControls(2, 3, false)
    check("ManaGo x is hidden on bubble 1 and offered on bubble 2+", c1.close == false and c2.close == true
        and ns.ManaGoControls(7, 9, false).close == true)
    local locked = ns.ManaGoControls(2, 3, true)
    check("ManaGo lock removes plus, x, resize and arrows", not locked.plus and not locked.close and not locked.size
        and not locked.dock and locked.lock and c2.plus and c2.size and c2.dock and not c2.lock)
    check("ManaGo stops adding bubbles at the limit", ns.ManaGoControls(2, 20, false).plus == false)

    -- Dock: same side vocabulary and gaps as the nameplate badge layout, centered on the bubble.
    local function dock(side) local p, rp, x, y = ns.ManaGoDock(side); return p, rp, x, y end
    local tp, trp, _, ty = dock("top")
    local bp, brp, _, by = dock("bottom")
    local lp, lrp, lx = dock("left")
    local rp2, rrp, rx = dock("right")
    check("ManaGo dock anchors centered on every side", tp == "BOTTOM" and trp == "TOP" and ty > 0 and bp == "TOP" and brp == "BOTTOM" and by < 0
        and lp == "RIGHT" and lrp == "LEFT" and lx == -ns.BADGE_GAP and rp2 == "LEFT" and rrp == "RIGHT" and rx == ns.BADGE_GAP)

    -- Bubbles in the world.
    local cfg = TrisThreatDB.manaGo
    cfg.enabled = true
    party = false -- solo first
    power = 0
    ns.RefreshManaGo()
    check("ManaGo shows the start bubble on the player", visible() == 1 and widgets[1].shown and widgets[1].name.text == "Self")
    check("ManaGo lens is red at zero mana", widgets[1].bar.value == 0 and widgets[1].light.rgb[1] == stops[1][2]
        and widgets[1].light.rgb[2] == stops[1][3])
    check("ManaGo bubble 1 offers no x", widgets[1].close.shown == false and widgets[1].plus.shown == true)

    -- Auto: the healer who has no bubble gets a temporary one, with an x.
    raid, party = false, true
    power, protectedUnit = 0.75, nil
    ns.RefreshManaGo()
    check("ManaGo auto adds a temporary bubble for a healer", visible() == 2 and #cfg.lights == 1 and widgets[2].shown
        and widgets[2].close.shown == true)
    local r75, g75 = ns.GetManaGoColor(75)
    check("ManaGo readable power colors the lens by the ramp", near(widgets[1].light.rgb[2], g75) and widgets[1].bar.value == 0.75)
    protectedUnit = "party1"
    ns.RefreshManaGo()
    check("ManaGo forwards protected power to the bar and takes the curve color",
        widgets[2].bar.value == SECRET and widgets[2].light.rgb ~= nil and widgets[2].light.rgb[1] == stops[4][2])
    protectedUnit = nil
    cfg.auto = false
    ns.RefreshManaGo()
    check("ManaGo auto off removes the temporary bubble", visible() == 1)
    cfg.auto = true

    -- Touching a temporary bubble saves it as a real one.
    ns.RefreshManaGo()
    local shownBefore = visible()
    widgets[2].dockName.__script_OnClick(widgets[2].dockName)
    check("ManaGo saves a temporary bubble when its name arrow is clicked", #cfg.lights == 2 and cfg.lights[2].who == "Healer-OtherRealm"
        and cfg.lights[2].name == "right" and visible() == shownBefore)
    widgets[2].dockBar.__script_OnClick(widgets[2].dockBar)
    check("ManaGo bar arrow steps clockwise", cfg.lights[2].bar == "left")
    widgets[2].plus.__script_OnClick(widgets[2].plus)
    check("ManaGo plus adds an unassigned bubble beside it", #cfg.lights == 3 and cfg.lights[3].who == nil
        and cfg.lights[3].x > cfg.lights[2].x and widgets[3].name.text == "Select character")
    widgets[3].close.__script_OnClick(widgets[3].close)
    check("ManaGo x removes bubble 3", #cfg.lights == 2 and visible() == shownBefore)
    widgets[1].close.__script_OnClick(widgets[1].close)
    check("ManaGo bubble 1 survives a click on a hidden x", #cfg.lights == 2)

    -- Absent character: grey, stays visible.
    cfg.lights[2].who = "Gone-Home"
    cfg.auto = false
    ns.RefreshManaGo()
    check("ManaGo keeps a bubble of a character who is not in the group, grey", visible() == 2 and widgets[2].name.text == "Gone"
        and widgets[2].bar.value == 0 and near(widgets[2].light.rgb[1], widgets[2].light.rgb[2] - 0.02))
    cfg.lights[2].who = "Healer-OtherRealm"
    cfg.auto = true

    -- Lock: only the lock mark, no editing.
    cfg.locked = true
    ns.RefreshManaGo()
    check("ManaGo locked hides plus, x, resize and arrows and shows the lock mark", widgets[2].close.shown == false
        and widgets[2].plus.shown == false and widgets[2].grip.shown == false and widgets[2].dockBar.shown == false
        and widgets[2].lockIcon.shown == true)
    widgets[2].dockBar.__script_OnClick(widgets[2].dockBar)
    check("ManaGo locked ignores arrow clicks", cfg.lights[2].bar == "left")
    cfg.locked = false

    -- Combat: nothing changes.
    local undoCombat = mockGlobal("InCombatLockdown", function() return true end)
    widgets[2].dockBar.__script_OnClick(widgets[2].dockBar)
    check("ManaGo ignores controls in combat", cfg.lights[2].bar == "left")
    undoCombat()

    -- Low-mana warning: flash 3x + sound when a readable value ENTERS red; protected values only drive the pulse alpha.
    do
        local sounds, plays = {}, {}
        local undoSound = mockGlobal("PlaySound", function(id) sounds[#sounds + 1] = id end)
        for i, widget in ipairs(widgets) do
            plays[i] = 0
            widget.flashGroup.Play = function() plays[i] = plays[i] + 1 end
        end
        local function step(newPower, secretUnit, advance)
            clock = clock + (advance or 10)
            power, protectedUnit = newPower, secretUnit
            ns.RefreshManaGo()
        end
        check("ManaGo flash and pulse overlays exist on every bubble", widgets[1].flashGroup ~= nil and widgets[1].pulseGroup ~= nil
            and widgets[1].pulse ~= nil)
        check("ManaGo sound list: None first, every other entry has a numeric SOUNDKIT id", ns.MANAGO_SOUNDS[1].key == "none"
            and ns.MANAGO_SOUNDS[1].id == nil and #ns.MANAGO_SOUNDS >= 4 and ns.MANAGO_SOUNDS[2].id == 8959)
        for i = 2, #ns.MANAGO_SOUNDS do
            check("ManaGo sound " .. ns.MANAGO_SOUNDS[i].key .. " has a numeric id", type(ns.MANAGO_SOUNDS[i].id) == "number")
        end

        -- readable: green -> red flashes and plays once, red -> red does not repeat, leaving and re-entering red does
        cfg.warnSound = "raid"
        step(0.8)
        check("ManaGo green does not flash or sound", plays[1] == 0 and plays[2] == 0 and #sounds == 0)
        step(0.2)
        check("ManaGo readable green -> red flashes each red bubble once", plays[1] == 1 and plays[2] == 1)
        check("ManaGo readable green -> red plays the sound once, even for several bubbles", #sounds == 1 and sounds[1] == 8959)
        step(0.1)
        step(0.0)
        check("ManaGo red -> red does not flash or sound again", plays[1] == 1 and plays[2] == 1 and #sounds == 1)
        step(0.8)
        step(0.2)
        check("ManaGo leaving red and entering it again flashes and sounds again", plays[1] == 2 and #sounds == 2)
        step(0.8, nil, 0.2)
        step(0.2, nil, 0.2)
        check("ManaGo the sound is debounced, the flash is not", plays[1] == 3 and #sounds == 2)

        -- protected: no comparison, no flash, no sound; the alpha curve (step) drives the pulse
        step(0.8)
        local flashes, played = plays[2], #sounds
        step(0.1, "party1")
        check("ManaGo protected red: that bubble neither flashes nor sounds (the one sound is the readable bubble entering red)", plays[2] == flashes and #sounds == played + 1 and plays[1] == 4)
        check("ManaGo protected red: the pulse alpha comes from the curve (1)", widgets[2].pulse:GetAlpha() == 1)
        step(0.8, "party1")
        check("ManaGo protected green: the pulse alpha comes from the curve (0), still silent",
            widgets[2].pulse:GetAlpha() == 0 and plays[2] == flashes)
        step(0.1, "party1")
        step(0.1, "party1")
        check("ManaGo protected value never flashes, however often it updates", plays[2] == flashes)
        check("ManaGo readable bubble keeps its pulse off", widgets[1].pulse:GetAlpha() == 0)
        local step1 = ns.BuildManaGoAlphaCurve()
        check("ManaGo alpha curve is a Step curve: 1 below 33 %, 0 from 33 %", step1 and step1.GetKind() == Enum.LuaCurveType.Step
            and step1:Evaluate(0) == 1 and step1:Evaluate(0.32) == 1 and step1:Evaluate(0.33) == 0 and step1:Evaluate(1) == 0)

        -- combat end: still red and readable -> flash + sound again; not red or protected -> nothing
        step(0.1)
        local p1, s1 = plays[1], #sounds
        step(0.1)
        check("ManaGo a plain refresh while red stays quiet", plays[1] == p1 and #sounds == s1)
        clock = clock + 10
        ns.ManaGoCombatEnded()
        check("ManaGo combat end while still red flashes again and plays the sound", plays[1] == p1 + 1 and #sounds == s1 + 1)
        step(0.1)
        check("ManaGo the flag from combat end does not stick", plays[1] == p1 + 1)
        step(0.8)
        local p2, s2 = plays[1], #sounds
        clock = clock + 10
        ns.ManaGoCombatEnded()
        check("ManaGo combat end while not red stays quiet", plays[1] == p2 and #sounds == s2)
        step(0.1, "party1")
        local p3, s3 = plays[2], #sounds
        clock = clock + 10
        ns.ManaGoCombatEnded()
        check("ManaGo combat end with a protected value does not flash that bubble", plays[2] == p3)

        -- sound None stays silent (the flash still shows)
        cfg.warnSound = "none"
        step(0.8)
        local p4 = plays[1]
        local silent = #sounds
        step(0.1)
        clock = clock + 10
        ns.ManaGoCombatEnded()
        check("ManaGo sound None stays silent on entry and at combat end", #sounds == silent and plays[1] == p4 + 2)
        check("ManaGo PlayManaGoSound ignores None and unknown keys", ns.PlayManaGoSound("none") == false
            and ns.PlayManaGoSound("nope") == false and #sounds == silent)
        check("ManaGo PlayManaGoSound plays a chosen entry", ns.PlayManaGoSound("alarm") and sounds[#sounds] == 12889)
        check("ManaGo normalization keeps a valid sound and falls back to None", ns.NormalizeManaGo({ warnSound = "ping" }).warnSound == "ping"
            and ns.NormalizeManaGo({ warnSound = "boom" }).warnSound == "none" and ns.NormalizeManaGo(nil).warnSound == "none")

        step(0.75)
        cfg.warnSound = "none"
        undoSound()
    end

    -- Capsules have fixed anchors (never move with the bar/name docking) and a counter-scaled container;
    -- right-click unlocks from the lock icon and the name.
    local keys, sideNames, saved = { "plus", "close", "grip", "dockBar", "dockName", "lockIcon" }, { "top", "right", "bottom", "left" }, cfg.lights[1]
    local oldBar, oldName, oldScale = saved.bar, saved.name, saved.scale
    local function anchors()
        local out = {}
        for _, key in ipairs(keys) do
            local at = widgets[1][key].at
            out[#out + 1] = string.format("%s:%s,%s,%.3f,%.3f", key, at[1], at[3], at[4], at[5])
        end
        return table.concat(out, ";")
    end
    saved.scale = 1
    local fixedOK, reference = true, nil
    for _, barSide in ipairs(sideNames) do
        for _, nameSide in ipairs(sideNames) do
            saved.bar, saved.name = barSide, nameSide
            ns.RefreshManaGo()
            reference = reference or anchors()
            fixedOK = fixedOK and anchors() == reference and widgets[1].zone.scale == 1
        end
    end
    check("ManaGo capsule anchors are identical for all 16 bar/name side combinations", fixedOK and reference ~= nil)
    local scaleOK = true
    for _, s in ipairs({ 0.5, 1, 1.35, 2 }) do
        saved.scale = s
        ns.RefreshManaGo()
        scaleOK = scaleOK and near(widgets[1].zone.scale, 1 / s)
    end
    check("ManaGo controls container scale is 1 / bubble scale", scaleOK)
    local lay = ns.ManaGoControlLayout(1)
    local s1 = lay.slots
    check("ManaGo capsule layout: left + / bar / name, right x / resize, lock where + is, all outside the bubble and covered by the zone",
        s1.plus[1] < -24 and s1.dockBar[1] < -24 and s1.dockName[1] < -24 and s1.close[1] > 24 and s1.grip[1] > 24
        and s1.lockIcon[1] == s1.plus[1] and s1.lockIcon[2] == s1.plus[2] and s1.plus[2] > 0 and s1.dockBar[2] < 0
        and s1.dockName[2] < s1.dockBar[2] and s1.close[2] > 0 and s1.grip[2] < 0
        and lay.w / 2 >= s1.close[1] + 18 and lay.h / 2 >= -s1.dockName[2] + 9 and lay.h >= 48)
    check("ManaGo capsule columns clear a vertical bar at every scale",
        ns.ManaGoControlLayout(2).slots.close[1] - 18 >= 24 * 2 + (9 + ns.BADGE_GAP) * 2
        and ns.ManaGoControlLayout(0.5).slots.close[1] - 18 >= 24 * 0.5 + (9 + ns.BADGE_GAP) * 0.5)
    saved.bar, saved.name, saved.scale = oldBar, oldName, oldScale
    cfg.locked = true
    ns.RefreshManaGo()
    widgets[2].lockIcon.__script_OnClick(widgets[2].lockIcon, "RightButton")
    check("ManaGo right-click on the lock icon unlocks", cfg.locked == false)
    cfg.locked = true
    widgets[2].lockIcon.__script_OnClick(widgets[2].lockIcon, "LeftButton")
    check("ManaGo left-click on the lock icon unlocks too", cfg.locked == false)
    widgets[1].nameButton.__script_OnClick(widgets[1].nameButton, "RightButton")
    check("ManaGo right-click on the name locks (the bubble's own right-click)", cfg.locked == true)
    widgets[2].__script_OnMouseUp(widgets[2], "RightButton")
    check("ManaGo right-click on the bubble unlocks", cfg.locked == false)
    local undoLockCombat = mockGlobal("InCombatLockdown", function() return true end)
    widgets[2].__script_OnMouseUp(widgets[2], "RightButton")
    widgets[2].lockIcon.__script_OnClick(widgets[2].lockIcon, "RightButton")
    undoLockCombat()
    check("ManaGo the lock does not toggle in combat", cfg.locked == false)
    ns.RefreshManaGo()

    -- Name menu: MenuUtil when present, stepping through free members without it.
    local menu
    _G.MenuUtil = { CreateContextMenu = function(owner, generator)
        menu = { items = {}, owner = owner }
        generator(owner, { CreateButton = function(_, label, fn) menu.items[#menu.items + 1] = { label, fn } end })
    end }
    ns.RefreshManaGo()
    widgets[1].nameButton.__script_OnClick(widgets[1].nameButton)
    check("ManaGo name menu lists the free group members in class color", menu and #menu.items == 2
        and menu.items[1][1]:find("|cff", 1, true) == 1)
    menu.items[2][2]()
    check("ManaGo name menu assigns the chosen member by Name-Realm", cfg.lights[1].who == "Mage-Home")
    _G.MenuUtil = nil
    widgets[1].nameButton.__script_OnClick(widgets[1].nameButton)
    check("ManaGo falls back to stepping through members without MenuUtil", cfg.lights[1].who == "Self-Home")

    -- Drag hidden mid-way: OnDragStop never comes, so the flag must reset.
    local drag = widgets[1]
    local stops2 = 0
    drag.StopMovingOrSizing = function() stops2 = stops2 + 1 end
    check("ManaGo widget resets a drag when it gets hidden", drag.__script_OnHide ~= nil)
    drag.__script_OnDragStart(drag)
    local shownDuringDrag = visible()
    cfg.enabled = false
    ns.RefreshManaGo()
    check("ManaGo refresh waits while a drag is running", visible() == shownDuringDrag)
    drag.__script_OnHide(drag)
    ns.RefreshManaGo()
    check("ManaGo drag flag is released by OnHide", stops2 == 1 and visible() == 0)
    drag.StopMovingOrSizing = nil

    cfg.enabled = true
    ns.RefreshManaGo()
    check("ManaGo toggle on shows the bubbles again", visible() >= 1)
    cfg.enabled = false
    ns.RefreshManaGo()
    check("ManaGo toggle off hides all bubbles", visible() == 0)
    cfg.enabled = true
    local function inCombat(flag) return mockGlobal("InCombatLockdown", function() return flag end) end
    cfg.visibility = "combat"
    local undoVis = inCombat(false); ns.RefreshManaGo()
    check("ManaGo In Combat hides the bubbles out of combat", visible() == 0)
    undoVis(); undoVis = inCombat(true); ns.RefreshManaGo()
    check("ManaGo In Combat shows the bubbles in combat", visible() >= 1)
    cfg.visibility = "idle"; ns.RefreshManaGo()
    check("ManaGo Out of Combat hides the bubbles in combat", visible() == 0)
    undoVis(); undoVis = inCombat(false); ns.RefreshManaGo()
    check("ManaGo Out of Combat shows the bubbles out of combat", visible() >= 1)
    undoVis()
    cfg.visibility = "always"
    cfg.enabled = false
    ns.RefreshManaGo()
    ns.CreateManaGoWidget = createWidget

    -- Options: Enable, Auto, Lock, Reset, nothing else.
    local createFrame, byCaption, boxes = _G.CreateFrame, {}, {}
    local undoFrames = mockGlobal("CreateFrame", function(kind, ...)
        local frame = createFrame(kind, ...)
        frame.kind = kind
        frame.SetText = function(self, caption) byCaption[caption] = self end
        frame.SetChecked = function(self, value) self.checked = value end
        frame.GetChecked = function() return true end
        if kind == "CheckButton" then boxes[#boxes + 1] = frame end
        return frame
    end)
    cfg = TrisThreatDB.manaGo
    cfg.lights[1].x = 55
    local picks, played = {}, {}
    local undoMenu = mockGlobal("UIDropDownMenu_AddButton", function(info) picks[#picks + 1] = info end)
    local undoPlay = mockGlobal("PlaySound", function(id) played[#played + 1] = id end)
    local refreshOptions = ns.BuildManaGoOptions(Stub())
    undoMenu()
    check("ManaGo options hold the three checkboxes and the reset button", #boxes == 3 and byCaption["Reset ManaGo"] ~= nil)
    check("ManaGo options offer Always, In Combat and Out of Combat, then None plus the sounds, then the five channels", #picks == 3 + #ns.MANAGO_SOUNDS + #ns.MANAGO_CHANNELS
        and picks[1].text == "Always" and picks[2].text == "In Combat" and picks[3].text == "Out of Combat"
        and picks[4].text == "None" and picks[3 + #ns.MANAGO_SOUNDS + 1].text == "Master" and #ns.MANAGO_CHANNELS == 5)
    picks[2].func()
    check("ManaGo options In Combat stores the visibility", cfg.visibility == "combat")
    picks[1].func()
    check("ManaGo options Always stores the visibility", cfg.visibility == "always")
    picks[3].func()
    check("ManaGo options Out of Combat stores the visibility", cfg.visibility == "idle")
    picks[1].func()
    table.remove(picks, 1); table.remove(picks, 1); table.remove(picks, 1)
    picks[3].func()
    check("ManaGo options choosing a sound stores it and plays it once", cfg.warnSound == ns.MANAGO_SOUNDS[3].key
        and #played == 1 and played[1] == ns.MANAGO_SOUNDS[3].id)
    picks[1].func()
    check("ManaGo options choosing None stores it and stays silent", cfg.warnSound == "none" and #played == 1)
    undoPlay()
    boxes[3].__script_OnClick(boxes[3])
    check("ManaGo options Lock toggles the lock", cfg.locked == true)
    boxes[1].__script_OnClick(boxes[1])
    check("ManaGo options Enable toggles the feature", cfg.enabled == true)
    byCaption["Reset ManaGo"].__script_OnClick(byCaption["Reset ManaGo"])
    check("ManaGo options Reset restores the single start bubble", #cfg.lights == 1 and cfg.lights[1].x == 0 and cfg.lights[1].who == "Self-Home")
    refreshOptions()
    undoFrames()
    cfg.enabled, cfg.locked = false, false
    ns.RefreshManaGo()

    TrisThreatDB.manaGo = ns.NormalizeManaGo(nil)
    for _, undo in ipairs(restore) do undo() end
end

-- Glow geometry, from the anchors the code really sets (y grows downwards here; WoW offsets are y-up).
-- Regions, the glow frame, the strip element and its artwork record SetPoint/SetSize; rectOf() resolves them.
do
    local ATLAS = ns.GLOW_ATLAS
    check("glow atlas layout is exposed for the geometry checks", ATLAS ~= nil)
    local BAR = { l = 0, t = 0, r = 190, b = 20 }
    local rects = {}
    local function track(frame)
        frame.pts, frame.size = {}, nil
        frame.ClearAllPoints = function(self) self.pts = {} end
        frame.SetPoint = function(self, point, rel, relPoint, x, y) self.pts[point] = { rel, relPoint, x or 0, y or 0 } end
        frame.SetSize = function(self, w, h) self.size = { w, h } end
        frame.SetHeight = function(self, h) self.size = { self.size and self.size[1], h } end
        return frame
    end
    local function rectOf(frame)
        local l, r, t, b
        local w, h = frame.size and frame.size[1], frame.size and frame.size[2]
        for point, p in pairs(frame.pts) do
            local rel = rects[p[1]]
            if not rel then error("FAIL anchor to an unknown frame") end
            local x = (p[2]:find("LEFT") and rel.l or p[2]:find("RIGHT") and rel.r or (rel.l + rel.r) / 2) + p[3]
            local y = (p[2]:find("TOP") and rel.t or p[2]:find("BOTTOM") and rel.b or (rel.t + rel.b) / 2) - p[4]
            if point:find("LEFT") then l = x elseif point:find("RIGHT") then r = x end
            if point:find("TOP") then t = y elseif point:find("BOTTOM") then b = y end
        end
        if l and not r and w then r = l + w elseif r and not l and w then l = r - w end
        if t and not b and h then b = t + h elseif b and not t and h then t = b - h end
        if not (l and r and t and b) then error("FAIL frame is not fully anchored") end
        return { l = l, t = t, r = r, b = b }
    end
    local function hypot(x, y) return math.sqrt(x * x + y * y) end
    local count = 0
    local function q(name, condition, detail) -- quiet check: many geometry assertions, one PASS line at the end
        if not condition then error("FAIL " .. name .. (detail and (" " .. detail) or "")) end
        count = count + 1
    end
    local function overlap(a, b) return a.l < b.r and b.l < a.r and a.t < b.b and b.t < a.b end
    local function area(a) return (a.r - a.l) * (a.b - a.t) end
    local function distance(x, y, a) -- distance from a point to a rectangle (0 on or inside it)
        return hypot(math.max(a.l - x, 0, x - a.r), math.max(a.t - y, 0, y - a.b))
    end

    local glow = track(ns.CreateBroadGlow({ 0.2, 0.8, 0.3 }))
    for _, region in ipairs(glow.regions) do
        track(region)
        region.SetTexCoord = function(self, ...) self.uv = { ... } end
        region.SetVertexColor = function(self, ...) self.tint = { ... } end
    end
    bar.GetWidth = function() return BAR.r - BAR.l end
    rects[bar] = BAR
    local parts = { uf = uf, bar = bar }

    -- Checks the three regions of `glow` against the rectangle `inner`, whose top edge they must sit on.
    local function checkRing(label, reach, inner)
        local g = rectOf(glow)
        rects[glow] = g
        q(label .. ": glow frame is reach tall, on the inner top edge, reach wider on both sides",
            g.l == inner.l - reach and g.r == inner.r + reach and g.t == inner.t - reach and g.b == inner.t)
        local sum = 0
        for _, region in ipairs(glow.regions) do region.rect = rectOf(region) end
        for i, region in ipairs(glow.regions) do
            local a = region.rect
            sum = sum + area(a)
            q(label .. ": region " .. i .. " has size and lies inside the glow frame",
                a.l < a.r and a.t < a.b and a.l >= g.l and a.r <= g.r and a.t >= g.t and a.b <= g.b)
            q(label .. ": region " .. i .. " leaves the bar rectangle free", not overlap(a, inner))
            for j = i + 1, #glow.regions do
                q(label .. ": regions " .. i .. " and " .. j .. " do not overlap", not overlap(a, glow.regions[j].rect))
            end
        end
        q(label .. ": the three regions cover the glow frame without a gap", #glow.regions == 3 and sum == area(g))
        for _, key in ipairs({ "topLeft", "topRight" }) do
            local a = glow[key].rect
            q(label .. ": " .. key .. " is a reach-sized square", a.r - a.l == reach and a.b - a.t == reach)
        end
        -- UV: the texture's bright side (small tile coordinates) must face the bar, the dark side the outside.
        local span = ATLAS.tile - 1
        for _, region in ipairs(glow.regions) do
            local a, uv = region.rect, region.uv
            local function tile(corner) -- tile coordinates (0 = bright inner corner, 1 = faded) at a region corner
                local sx, sy = corner[1] == "l" and 0 or 1, corner[2] == "t" and 0 or 1
                local u = uv[1] + (uv[2] - uv[1]) * sx
                local v = uv[3] + (uv[4] - uv[3]) * sy
                return (u * ATLAS.w - 0.5) % ATLAS.cell - ATLAS.gutter, (v * ATLAS.h - 0.5) % ATLAS.cell - ATLAS.gutter
            end
            local corners = {}
            for _, cx in ipairs({ "l", "r" }) do for _, cy in ipairs({ "t", "b" }) do
                local tx, ty = tile({ cx, cy })
                tx, ty = tx / span, ty / span
                local c = { px = a[cx], py = a[cy], d = hypot(tx, ty), tx = tx, ty = ty }
                c.near = distance(c.px, c.py, inner)
                corners[#corners + 1] = c
                q(label .. ": UV stays inside the feather tile, away from the gutter",
                    tx > -1e-6 and tx < 1 + 1e-6 and ty > -1e-6 and ty < 1 + 1e-6)
            end end
            for _, c1 in ipairs(corners) do for _, c2 in ipairs(corners) do
                if c1.near < c2.near - 1e-9 then
                    q(label .. ": brighter texels lie nearer the bar", c1.d < c2.d + 1e-9)
                elseif math.abs(c1.near - c2.near) < 1e-9 then
                    q(label .. ": equally distant corners are equally bright", math.abs(c1.d - c2.d) < 1e-6)
                end
            end end
            for _, c in ipairs(corners) do
                if c.near == 0 then q(label .. ": the texel at the bar edge is the brightest one", c.d < 1e-6) end
            end
        end
    end

    local inner = { l = BAR.l - 2, t = BAR.t - 2, r = BAR.r + 2, b = BAR.b + 2 } -- bar plus GLOW_GAP
    for _, reach in ipairs({ 10, 40, 80 }) do
        TrisThreatDB.glowReach = reach
        ns.PlaceBroadGlow(glow, parts)
        checkRing("reach " .. reach, reach, inner)
    end
    TrisThreatDB.glowReach = 40
    ns.PlaceBroadGlow(glow, parts)

    -- The retired width/offset sliders are ignored: a stale saved value must not narrow or lower the glow.
    TrisThreatDB.glowWidth, TrisThreatDB.glowOffset = -28, -4
    ns.PlaceBroadGlow(glow, parts)
    checkRing("stale glowWidth/glowOffset", 40, inner)
    TrisThreatDB.glowWidth, TrisThreatDB.glowOffset = nil, nil

    -- Blizzard centers the name over bar + level badge (badge right of the bar): the glow spans the same width, so
    -- its left and right extents are symmetric around the name's center.
    local badge = { IsShown = function() return true end, GetWidth = function() return 28 end,
        GetHeight = function() return 23 end, GetPoint = function() return "TOPLEFT", bar, "TOPRIGHT", 5, 3 end }
    ns.PlaceBroadGlow(glow, { uf = uf, bar = bar, level = badge })
    local g = rectOf(glow)
    local nameL, nameR = BAR.l, BAR.r + 5 + 28
    q("glow is centered on the name span", g.l - nameL == nameR - g.r and g.l == nameL - 42 and g.r == nameR + 42)
    ns.PlaceBroadGlow(glow, parts)

    -- The anchors follow the bar; a resized bar needs no relayout of the regions.
    local before = glow.top.pts
    BAR.r = 260
    ns.PlaceBroadGlow(glow, parts)
    check("resized bar: regions were not re-anchored", glow.top.pts == before)
    inner.r = BAR.r + 2
    checkRing("resized bar", 40, inner)
    BAR.r = 190
    inner.r = BAR.r + 2
    ns.PlaceBroadGlow(glow, parts)

    -- Feather and Strength
    local u = glow.topLeft.uv[1]
    TrisThreatDB.glowFeather, TrisThreatDB.glowStrength = 5, 35
    ns.PlaceBroadGlow(glow, parts)
    check("Feather selects a different radial profile", glow.topLeft.uv[1] ~= u)
    check("Strength controls opacity independently", glow.topLeft.tint[4] == 0.35)
    check("end cap profile meets the straight edge", glow.topLeft.uv[2] == glow.top.uv[1]
        and glow.topRight.uv[1] == glow.top.uv[2])
    checkRing("feather 5", 40, inner)
    for feather = 5, 100, 5 do
        TrisThreatDB.glowFeather = feather
        ns.PlaceBroadGlow(glow, parts)
        for _, region in ipairs(glow.regions) do
            local uv = region.uv
            local col, row = math.floor(uv[1] * ATLAS.w / ATLAS.cell), math.floor(uv[3] * ATLAS.h / ATLAS.cell)
            q("feather " .. feather .. ": UVs stay in one atlas cell",
                col == math.floor(uv[2] * ATLAS.w / ATLAS.cell) and row == math.floor(uv[4] * ATLAS.h / ATLAS.cell))
        end
    end
    TrisThreatDB = ns.NormalizeDB({})

    -- Strip mode: the glow wraps the bar and the strip's real artwork (as placed by PlaceElement).
    for _, side in ipairs({ "top", "bottom" }) do
        TrisThreatDB.mode, TrisThreatDB.side = "strip", side
        local el = track(ns.CreateElement())
        track(el.bg)
        local spec = ns.Layout("strip", side, ns.Measure(parts), TrisThreatDB)
        ns.PlaceElement(el, parts, spec)
        check("strip element is in strip look on " .. side, el.look == "strip")
        local stripRect = rectOf(el)
        rects[el] = stripRect
        local art = rectOf(el.bg)
        check("strip artwork lies beside the bar on " .. side, art.t < BAR.t or art.b > BAR.b)
        ns.PlaceBroadGlow(glow, parts, el)
        local want = {
            l = math.min(BAR.l, art.l) - 2, r = math.max(BAR.r, art.r) + 2,
            t = math.min(BAR.t, art.t) - 2, b = math.max(BAR.b, art.b) + 2,
        }
        checkRing("strip " .. side, 40, want)
    end
    TrisThreatDB = ns.NormalizeDB({})
    bar.GetWidth = nil
    realPrint("PASS glow geometry: " .. count .. " ring, UV orientation and gutter checks")
end

-- Strip number: shadowed, so it stays readable on the glow's bright inner edge.
do
    local el = ns.CreateElement()
    local shadow
    el.text.SetShadowOffset = function(_, x, y) shadow = { x, y } end
    ns.PlaceElement(el, { uf = uf, bar = bar }, ns.Layout("strip", "top", ns.Measure({ bar = bar }), TrisThreatDB))
    check("strip number has a shadow", shadow ~= nil and shadow[1] ~= 0)
end

-- Capture the dropdown menus (each choice's text and click handler) and the displayed texts.
local menuInfos, shownTexts = {}, {}
_G.UIDropDownMenu_AddButton = function(info) menuInfos[#menuInfos + 1] = info end
_G.UIDropDownMenu_SetText = function(_, text) shownTexts[#shownTexts + 1] = text end
returns.SetShown = function(self, shown) rawset(self, "__shown", shown) end
TrisThreatDB.openSection = "role" -- saved by an older version
ns.ToggleOptions()
check("options window builds and opens", calls.Show ~= nil)
check("old saved section 'role' opens Threat Bar", TrisThreatDB.openSection == "threatBar")

do
    local function choose(text)
        for _, info in ipairs(menuInfos) do
            if info.text == text then mark = #shownTexts; info.func(); return true end
        end
        error("no menu entry " .. text)
    end
    -- Did a dropdown display `text` since the last choose()? (A refresh runs every control, so "last" is not enough.)
    local mark = 0
    local function shown(text)
        for i = mark + 1, #shownTexts do if shownTexts[i] == text then return true end end
        return false
    end

    -- Show: one dropdown over showSolo / showInGroup.
    local db = TrisThreatDB
    choose("Solo only")
    check("Show > Solo only: solo on, group off", db.showSolo == true and db.showInGroup == false and ns.ShowChoice(db) == "solo")
    check("Show shows Solo only", shown("Solo only"))
    choose("Group only")
    check("Show > Group only: solo off, group on", db.showSolo == false and db.showInGroup == true and ns.ShowChoice(db) == "group")
    choose("Always")
    check("Show > Always: both on", db.showSolo == true and db.showInGroup == true and ns.ShowChoice(db) == "always")
    check("ShouldShow follows the Show choice", ns.ShouldShow(db, "elite", false, false) and ns.ShouldShow(db, "elite", false, true))
    choose("Group only")
    check("ShouldShow: Group only hides solo", not ns.ShouldShow(db, "elite", false, false) and ns.ShouldShow(db, "elite", false, true))
    choose("Solo only")
    check("ShouldShow: Solo only hides in group", ns.ShouldShow(db, "elite", false, false) and not ns.ShouldShow(db, "elite", false, true))
    for _, case in ipairs({ { true, true, "always" }, { true, false, "solo" }, { false, true, "group" }, { false, false, "never" } }) do
        db.showSolo, db.showInGroup = case[1], case[2]
        check("Show reads solo=" .. tostring(case[1]) .. " group=" .. tostring(case[2]) .. " as " .. case[3], ns.ShowChoice(db) == case[3])
        local from = #shownTexts
        ns.RefreshOptions()
        local want = case[3] == "never" and "Never" or case[3] == "always" and "Always" or case[3] == "solo" and "Solo only" or "Group only"
        local seen = false
        for i = from + 1, #shownTexts do if shownTexts[i] == want then seen = true end end
        check("Show displays " .. want .. " after a refresh", seen)
    end
    local offered = false
    for _, info in ipairs(menuInfos) do if info.text == "Never" then offered = true end end
    check("Never is not offered in the menu", not offered)
    choose("Always")

    -- Color: one dropdown over colorText / colorBackground.
    for _, case in ipairs({ { "Number", true, false }, { "Background", false, true }, { "Both", true, true }, { "Off", false, false } }) do
        choose(case[1])
        check("Color > " .. case[1], db.colorText == case[2] and db.colorBackground == case[3]
            and ns.ColorChoice(db) == case[1]:lower())
        check("Color shows " .. case[1], shown(case[1]))
    end
    for _, case in ipairs({ { true, false, "number" }, { false, true, "background" }, { true, true, "both" }, { false, false, "off" } }) do
        db.colorText, db.colorBackground = case[1], case[2]
        check("Color reads text=" .. tostring(case[1]) .. " background=" .. tostring(case[2]) .. " as " .. case[3], ns.ColorChoice(db) == case[3])
    end
    choose("Number")

    -- openSection migration.
    for _, old in ipairs({ "look", "role", "glow", "general" }) do
        check("openSection " .. old .. " becomes threatBar", ns.MigrateOpenSection(old) == "threatBar")
    end
    check("openSection keeps the other values", ns.MigrateOpenSection("manaGo") == "manaGo"
        and ns.MigrateOpenSection("threatList") == "threatList" and ns.MigrateOpenSection("threatBar") == "threatBar"
        and ns.MigrateOpenSection(false) == false and ns.MigrateOpenSection(nil) == nil)

    -- Off-tank preview checkbox: tanks only.
    local off = ns.offTankCheck
    db.role = "damage"
    ns.RefreshOptions()
    check("Off-tank checkbox is hidden for a damage dealer", rawget(off, "__shown") == false)
    db.role = "tank"
    ns.RefreshOptions()
    check("Off-tank checkbox shows for a tank", rawget(off, "__shown") == true)
    db.role = "auto"
    ns.RefreshOptions()

    -- /tt log toggles the diagnostic log.
    local said = {}
    _G.print = function(text) said[#said + 1] = text end
    db.debugLog = false
    SlashCmdList["TRISTHREAT"]("log")
    check("/tt log turns the log on and says so", db.debugLog == true and said[#said]:find("log on", 1, true) ~= nil, said[#said])
    SlashCmdList["TRISTHREAT"](" LOG ")
    check("/tt log turns it off again and says so", db.debugLog == false and said[#said]:find("log off", 1, true) ~= nil, said[#said])
    _G.print = function() end
end
_G.UIDropDownMenu_AddButton = function() end
_G.UIDropDownMenu_SetText = function() end

local AdjustBefore = calls.AdjustPointsOffset or 0
for _, mode in ipairs({ "badge", "segment", "strip", "floating" }) do
    for _, side in ipairs({ "left", "right", "top", "bottom" }) do
        TrisThreatDB.mode, TrisThreatDB.side = mode, side
        ns.RefreshOptions()
        ns.UpdateUnit("nameplate1")
        ns.ShowPreview()
    end
end
check("every mode and side updates a nameplate and the mock", true)
check("make room moved Blizzard elements", (calls.AdjustPointsOffset or 0) > AdjustBefore)

-- dragging the preview element: snap spots pick mode and side, anywhere else is free placement
local mock = ns.mock
local function dragTo(x, y)
    _G.GetCursorPosition = function() return x, y end
    mock.element.__script_OnDragStart()
    mock.dragger.__script_OnUpdate()
    mock.element.__script_OnDragStop()
end
local function dragToZone(mode, side)
    for _, zone in ipairs(ns.MOCK_ZONES) do
        if zone.mode == mode and zone.side == side then
            local l, b, r, t = ns.MockZoneSnapRect(zone)
            dragTo((l + r) / 2, (b + t) / 2)
            return
        end
    end
    error("missing snap zone " .. mode .. "/" .. side)
end
dragToZone("badge", "topRight")
check("dropping on the badge top-right spot snaps there", TrisThreatDB.mode == "badge" and TrisThreatDB.side == "topRight")
dragToZone("strip", "top")
check("dropping on the strip spot turns it into the strip", TrisThreatDB.mode == "strip" and TrisThreatDB.side == "top")
dragToZone("badge", "left")
check("dropping on the badge-left spot snaps there", TrisThreatDB.mode == "badge" and TrisThreatDB.side == "left")
dragToZone("segment", "left")
check("dropping inside the bar's left end makes the segment", TrisThreatDB.mode == "segment" and TrisThreatDB.side == "left")
dragTo(600, 130)
check("dropping elsewhere places freely, far to the right", TrisThreatDB.mode == "floating" and TrisThreatDB.offsetX > 150)
TrisThreatDB.mode, TrisThreatDB.side, TrisThreatDB.offsetX, TrisThreatDB.offsetY = "badge", "right", 0, 0
ns.FlashGlow()
check("flashing the glow runs and restores the preview", true)
local safeTestCalled, testSafeGlow = false, ns.TestSafeGlow
ns.TestSafeGlow = function(...) safeTestCalled = true; return testSafeGlow(...) end
ns.FlashGlow("safe")
ns.TestSafeGlow = testSafeGlow
local safeGlow = ns.safeGlows.nameplate1
check("safe-glow test button tests the target and cleans up", safeTestCalled and safeGlow == nil)

-- room bookkeeping: switching back to floating leaves nothing applied
TrisThreatDB.mode = "badge"; TrisThreatDB.side = "left"
ns.UpdateUnit("nameplate1")
check("badge left applies room", uf.trisThreatRoom ~= nil and uf.trisThreatRoom.leftX < 0)
TrisThreatDB.mode = "floating"
ns.UpdateUnit("nameplate1")
check("floating gives the room back", uf.trisThreatRoom == nil)
TrisThreatDB.makeRoom = false; TrisThreatDB.mode = "strip"
ns.UpdateUnit("nameplate1")
check("make room off applies nothing", uf.trisThreatRoom == nil)

-- not on the threat list: element released and room restored
TrisThreatDB.makeRoom = true; TrisThreatDB.mode = "badge"; TrisThreatDB.side = "top"
ns.UpdateUnit("nameplate1")
_G.UnitThreatSituation = function() return nil end
ns.UpdateUnit("nameplate1")
check("leaving the threat list restores the layout", uf.trisThreatRoom == nil)

-- Tank holding the enemy: strip fill runs on the lead (100..200)
TrisThreatDB.role = "tank"; TrisThreatDB.mode = "strip"
_G.UnitThreatSituation = function() return 3 end
ns.UpdateUnit("nameplate1")
check("tank strip updates with the lead", true)
TrisThreatDB.role = "auto"

-- Safe target: a TANK party member holds the mob, the player is not on its list -> green halo; off when it is.
do
    local real = { IsInGroup = _G.IsInGroup, GetNum = _G.GetNumSubgroupMembers, Roles = _G.UnitGroupRolesAssigned,
        IsUnit = _G.UnitIsUnit, Exists = _G.UnitExists, Threat = _G.UnitThreatSituation,
        Lead = _G.UnitThreatPercentageOfLead, Detailed = _G.UnitDetailedThreatSituation,
        LeadSit = _G.UnitThreatLeadSituation, Plates = C_NamePlate.GetNamePlates }
    _G.IsInGroup = function() return true end
    _G.GetNumSubgroupMembers = function() return 1 end
    _G.UnitGroupRolesAssigned = function() return "TANK" end
    _G.UnitExists = function() return true end
    local tankTarget = { party1 = "nameplate1" }
    local isUnitNil, platesByUnit = false, { nameplate1 = plate }
    local realGetPlate = C_NamePlate.GetNamePlateForUnit
    C_NamePlate.GetNamePlateForUnit = function(token)
        local holder = token:match("^(.+)target$")
        if holder then return platesByUnit[tankTarget[holder]] end
        return realGetPlate(token)
    end
    _G.UnitIsUnit = function(a, b)
        local holder = a:match("^(.-)target$")
        if holder then
            if isUnitNil then return nil end
            local t = tankTarget[holder]
            if t == SECRET then return SECRET end
            return t == b
        end
        return a == b
    end
    local lead, leadSit, share = 160, nil, 20
    _G.UnitThreatPercentageOfLead = function() return lead end
    _G.UnitThreatLeadSituation = function() return leadSit end
    _G.UnitDetailedThreatSituation = function() return false, 0, share, share, 1000 end
    local playerStatus = 0
    _G.UnitThreatSituation = function(unit) if unit == "player" then return playerStatus end return 3 end
    TrisThreatDB.role, TrisThreatDB.safeGlow, TrisThreatDB.enabled = "damage", true, true
    local function settle() ns.RefreshSafe(); clock = clock + 0.31; ns.RefreshSafe() end
    TrisThreatDB.debugLog = true
    ns.Log.Clear("glow")
    ns.Log.Clear("safe")
    settle()
    check("tank targets it, clear lead, your threat low: safe glow on", ns.safeGlows.nameplate1 ~= nil)
    local decisions = ns.Log.Lines("safe")
    check("automatic log: one context line and one decision line per plate",
        #decisions == 2 and decisions[1]:find("ctx role=damage", 1, true) and decisions[2]:find("nameplate1 status 0, holder party1", 1, true)
        and decisions[2]:find("-> SAFE", 1, true), #decisions)
    settle()
    settle()
    check("automatic log: unchanged decisions write nothing more", #ns.Log.Lines("safe") == 2, #ns.Log.Lines("safe"))
    local glowLog = ns.Log.Lines("glow")
    check("log option on: the glow-on change is logged once with its holder",
        #glowLog == 1 and glowLog[1]:find("nameplate1 on, holder party1", 1, true) ~= nil, glowLog[1])
    playerStatus = 2
    ns.RefreshSafe()
    check("you pulled it: safe glow off", ns.safeGlows.nameplate1 == nil)
    glowLog = ns.Log.Lines("glow")
    check("the glow-off change is logged", #glowLog == 2 and glowLog[2]:find("nameplate1 off", 1, true) ~= nil, glowLog[2])
    check("automatic log: a changed decision (you pulled it) is written once",
        #ns.Log.Lines("safe") == 3 and ns.Log.Lines("safe")[3]:find("status 2", 1, true) ~= nil, #ns.Log.Lines("safe"))
    TrisThreatDB.debugLog = false
    playerStatus = 0
    settle()
    tankTarget.party1 = "nameplate9"
    settle()
    check("tank targets another enemy: no glow (C)", ns.safeGlows.nameplate1 == nil)
    tankTarget.party1 = SECRET
    settle()
    check("tank target unreadable and no plate answer: not a veto, the glow stays (live log 2026-11-29)",
        ns.safeGlows.nameplate1 ~= nil)
    platesByUnit.nameplate9 = Stub() -- a different, real plate for the lookup
    isUnitNil = true -- in combat UnitIsUnit(holder.."target", plateUnit) came back nil: the nameplate lookup decides
    tankTarget.party1 = "nameplate1"
    settle()
    check("UnitIsUnit nil, holder's target wears this plate: glow", ns.safeGlows.nameplate1 ~= nil)
    tankTarget.party1 = "nameplate9"
    settle()
    check("UnitIsUnit nil, holder's target wears another plate: no glow", ns.safeGlows.nameplate1 == nil)
    isUnitNil = false
    tankTarget.party1 = "nameplate1"
    lead, leadSit, share = SECRET, 0, 85
    settle()
    check("status 0 but your raw share 85 %: no glow (B)", ns.safeGlows.nameplate1 == nil)
    share = SECRET
    settle()
    check("share secret, lead category 0: status and category decide, glow on", ns.safeGlows.nameplate1 ~= nil)
    leadSit = SECRET
    settle()
    check("lead number and category secret: no glow (A unknown)", ns.safeGlows.nameplate1 == nil)
    lead, leadSit = 140, nil
    settle()
    check("status 0 with lead 140 (near aggro): no glow", ns.safeGlows.nameplate1 == nil)
    lead, share = 160, 20
    -- Two tanks, each on its own enemy: both glow.
    local plate2 = Stub()
    plate2.UnitFrame, plate2.namePlateUnitToken = uf, "nameplate2"
    platesByUnit.nameplate2 = plate2
    C_NamePlate.GetNamePlates = function() return { plate, plate2 } end
    _G.GetNumSubgroupMembers = function() return 2 end
    _G.UnitThreatSituation = function(unit, mob)
        if unit == "player" then return playerStatus end
        if (unit == "party1" and mob == "nameplate1") or (unit == "party2" and mob == "nameplate2") then return 3 end
        return 0
    end
    tankTarget.party2 = "nameplate2"
    settle()
    check("two tanks on two enemies: both glow", ns.safeGlows.nameplate1 ~= nil and ns.safeGlows.nameplate2 ~= nil)
    tankTarget.party2 = "nameplate1"
    settle()
    check("second tank looks elsewhere: only the first tank's enemy glows",
        ns.safeGlows.nameplate1 ~= nil and ns.safeGlows.nameplate2 == nil)
    C_NamePlate.GetNamePlates = real.Plates
    _G.GetNumSubgroupMembers = function() return 1 end
    _G.UnitThreatSituation = function(unit) if unit == "player" then return playerStatus end return 3 end
    ns.RefreshSafe()
    check("plate gone: its glow is removed", ns.safeGlows.nameplate2 == nil)
    -- Settings Test button: glows on the target whatever its threat, then goes away.
    playerStatus = 2
    ns.RefreshSafe()
    local realAfter, later = C_Timer.After, nil
    C_Timer.After = function(_, fn) later = fn end
    ns.TestSafeGlow()
    check("test button glows on an unsafe target immediately", ns.safeGlows.nameplate1 ~= nil and later ~= nil)
    later()
    C_Timer.After = realAfter
    check("test button glow ends with the timer", ns.safeGlows.nameplate1 == nil)
    playerStatus = 0
    TrisThreatDB.role = "tank"
    ns.RefreshSafe()
    check("tanks get no safe glow", ns.safeGlows.nameplate1 == nil)
    TrisThreatDB.role, TrisThreatDB.safeGlow = "damage", false
    ns.RefreshSafe()
    check("option off: no safe glow", ns.safeGlows.nameplate1 == nil)
    TrisThreatDB.safeGlow = true
    -- Secret GUIDs (Forever instances) and a failing threat API must never raise an error.
    local realGUID, stubThreat = _G.UnitGUID, _G.UnitThreatSituation
    TrisThreatDB.safeTankGUID = "G-tank"
    _G.UnitGUID = function() return SECRET end
    local okSecretGuid, secretUnit = pcall(ns.GetSafeTankUnit)
    check("secret GUID: the manual tank is not found, no error", okSecretGuid and secretUnit == nil)
    check("secret GUID: safe-tank presence check does not error", pcall(ns.SafeTankGUIDPresent, "G-tank"))
    _G.UnitGUID = function() return "G-tank" end
    check("readable GUID: the manual tank is found", ns.GetSafeTankUnit() == "party1")
    TrisThreatDB.safeTankGUID, _G.UnitGUID = nil, realGUID
    _G.UnitThreatSituation = function() error("threat API failed") end
    check("threat API error: safe glow refresh does not error", pcall(ns.RefreshSafe))
    check("threat API error: nameplate update does not error", pcall(ns.UpdateUnit, "nameplate1"))
    _G.UnitThreatSituation = stubThreat
    _G.IsInGroup, _G.GetNumSubgroupMembers, _G.UnitGroupRolesAssigned = real.IsInGroup, real.GetNum, real.Roles
    _G.UnitIsUnit, _G.UnitExists, _G.UnitThreatSituation = real.IsUnit, real.Exists, real.Threat
    C_NamePlate.GetNamePlateForUnit = realGetPlate
    _G.UnitThreatPercentageOfLead = real.Lead
    _G.UnitDetailedThreatSituation, _G.UnitThreatLeadSituation = real.Detailed, real.LeadSit
    TrisThreatDB.role = "auto"
end

-- /tt safe: the report goes to the "safe" log stream, not to TrisThreatDB.safeReport.
do
    ns.Log.Clear("safe")
    TrisThreatDB.debugLog = false
    SlashCmdList["TRISTHREAT"]("safe")
    check("log option off: /tt safe writes nothing to the log", #ns.Log.Lines("safe") == 0)
    TrisThreatDB.debugLog = true
    SlashCmdList["TRISTHREAT"]("safe")
    local lines = ns.Log.Lines("safe")
    check("/tt safe adds its lines to the safe log", #lines > 0 and lines[1]:find("safe: ctx role=", 1, true) ~= nil, lines[1])
    check("/tt safe no longer writes TrisThreatDB.safeReport", TrisThreatDB.safeReport == nil)
    TrisThreatDB.debugLog = false
end

-- Foreign icon (Questie style): pushed out of a left badge and kept there when its addon re-anchors it.
do
    local realHook = _G.hooksecurefunc
    _G.hooksecurefunc = function(obj, name, post)
        local orig = obj[name]
        obj[name] = function(...) local r = orig(...); post(...); return r end
    end
    local function plainFrame(left, bottom, w, h)
        local f = { x = 0, y = 0 }
        function f:GetRect() return left + self.x, bottom + self.y, w, h end
        function f:GetEffectiveScale() return 1 end
        function f:IsVisible() return true end
        function f:SetPoint(_, x, y) self.x, self.y = x or 0, y or 0 end
        function f:AdjustPointsOffset(dx, dy) self.x, self.y = self.x + dx, self.y + dy end
        return f
    end
    local icon = plainFrame(95, 4, 16, 16)          -- overlaps the badge's left part
    local holder = Stub()
    holder.GetChildren = function() return icon end
    holder.GetParent = function() return nil end
    local el = plainFrame(100, 0, 50, 25)
    ns.PushForeign(el, { uf = holder }, "left")
    check("overlapping icon is pushed left of the badge", icon.x == -(95 + 16 - (100 - 2)))
    local pushed = icon.x
    icon:SetPoint("LEFT", 0, 0)                     -- its addon re-anchors it
    check("the push survives the other addon's SetPoint", icon.x == pushed)
    ns.ReleaseForeign(el)
    check("release gives the icon its own position back", icon.x == 0)
    _G.hooksecurefunc = realHook
end

-- Relative strip width uses only comparable, player-held leads. Absolute values remain for fallbacks.
do
    local originalDB, realPaint = TrisThreatDB, ns.PaintElement
    local real = {
        getPlate = C_NamePlate.GetNamePlateForUnit, getPlates = C_NamePlate.GetNamePlates,
        threat = UnitThreatSituation, detailed = UnitDetailedThreatSituation, lead = UnitThreatPercentageOfLead,
        canAttack = UnitCanAttack, dead = UnitIsDead, classification = UnitClassification,
        isInGroup = IsInGroup, isInRaid = IsInRaid, groupCount = GetNumSubgroupMembers,
        exists = UnitExists, isUnit = UnitIsUnit, groupRole = UnitGroupRolesAssigned,
    }
    TrisThreatDB = ns.NormalizeDB({})
    TrisThreatDB.role, TrisThreatDB.threatScale = "tank", "relative"
    TrisThreatDB.mode, TrisThreatDB.stripText = "strip", false
    TrisThreatDB.safeGlow, TrisThreatDB.colorBar, TrisThreatDB.debugLog = false, false, false

    local plate1, frame1 = plate, uf
    local bar2, frame2, plate2 = Stub(), Stub(), Stub()
    frame2.HealthBarsContainer = { healthBar = bar2 }
    frame2.PlayerLevelDiffFrame = Stub()
    plate2.UnitFrame, plate2.namePlateUnitToken = frame2, "nameplate2"
    plate1.namePlateUnitToken = "nameplate1"
    local plates = { plate1, plate2 }
    local byUnit = { nameplate1 = plate1, nameplate2 = plate2 }
    local status, owns, leads, otherStatus = {}, {}, {}, {}
    local unitByFrame = { [frame1] = "nameplate1", [frame2] = "nameplate2" }
    local rendered = {}
    C_NamePlate.GetNamePlates = function() return plates end
    C_NamePlate.GetNamePlateForUnit = function(unit) return byUnit[unit] end
    _G.UnitCanAttack = function() return true end
    _G.UnitIsDead = function() return false end
    _G.UnitClassification = function() return "elite" end
    _G.IsInGroup = function() return true end
    _G.IsInRaid = function() return false end
    _G.GetNumSubgroupMembers = function() return 1 end
    _G.UnitExists = function(unit) return unit == "party1" end
    _G.UnitIsUnit = function() return false end
    _G.UnitGroupRolesAssigned = function() return "DAMAGER" end
    _G.UnitThreatSituation = function(unit, mob)
        if unit == "player" then return status[mob] end
        if unit == "party1" then return otherStatus[mob] end
    end
    _G.UnitDetailedThreatSituation = function(_, mob)
        return owns[mob], status[mob], 60, 55, 1000
    end
    _G.UnitThreatPercentageOfLead = function(_, mob) return leads[mob] end
    ns.PaintElement = function(el, color, text, value, selected, low, high, fallback)
        local marker = el.relativeMarker
        if marker and not rawget(marker, "__recordShown") then
            marker.SetShown = function(self, shown) rawset(self, "__shown", shown) end
            rawset(marker, "__recordShown", true)
        end
        local unit = el.parts and unitByFrame[el.parts.uf]
        local result = realPaint(el, color, text, value, selected, low, high, fallback)
        if unit then rendered[unit] = { value = value, low = low, high = high, text = text,
            fallback = fallback, color = color, markerShown = marker and rawget(marker, "__shown") } end
        return result
    end

    local function scan()
        rendered = {}
        ns.RefreshAll()
    end
    local function close(a, b) return math.abs(a - b) < 0.0001 end
    status.nameplate1, status.nameplate2 = 2, 3
    owns.nameplate1, owns.nameplate2 = true, true
    leads.nameplate1, leads.nameplate2 = 120, 180
    otherStatus.nameplate1, otherStatus.nameplate2 = 1, 1
    scan()
    check("relative lead normalizes visible tank rows", close(rendered.nameplate1.value, 200 / 3)
        and rendered.nameplate1.low == 0 and rendered.nameplate1.high == 100
        and rendered.nameplate2.value == 100)
    check("relative width keeps absolute lead text", rendered.nameplate1.text == "120%")

    leads.nameplate1, leads.nameplate2 = 150, 150
    scan()
    check("equal leads get equal full width", rendered.nameplate1.value == rendered.nameplate2.value
        and rendered.nameplate1.value == 100)
    leads.nameplate2 = 300
    scan()
    check("a larger lead shrinks another held strip", rendered.nameplate1.value == 50)
    plates = { plate1 }
    scan()
    check("removing the largest lead rescales the remaining strip", rendered.nameplate1.value == 100
        and rendered.nameplate2 == nil)

    plates = { plate1, plate2 }
    leads.nameplate2 = 600
    scan()
    check("reused nameplate joins with its new lead", rendered.nameplate1.value == 25 and rendered.nameplate2.value == 100)
    leads.nameplate1, leads.nameplate2 = 0, 150
    scan()
    check("synthetic lone lead does not shrink comparable row", rendered.nameplate2.value == 100
        and rendered.nameplate2.low == 0 and rendered.nameplate2.high == 100)

    _G.IsInGroup = function() return false end
    leads.nameplate1, leads.nameplate2 = 400, 120
    scan()
    check("alone rows keep absolute full-green fill without fallback marker",
        rendered.nameplate1.low == 0 and rendered.nameplate1.high == 1 and not rendered.nameplate1.fallback
        and rendered.nameplate1.color == ns.COLORS.good)

    _G.IsInGroup = function() return true end
    leads.nameplate1, leads.nameplate2 = SECRET, 100
    scan()
    check("protected lead stays absolute and shows fallback dot",
        rendered.nameplate1.fallback == true and rendered.nameplate1.value == SECRET
        and rendered.nameplate1.low == 100 and rendered.nameplate1.high == 200
        and rendered.nameplate2.value == 100)
    check("fallback dot stays visible with strip text off", TrisThreatDB.stripText == false
        and rendered.nameplate1.markerShown == true and rendered.nameplate1.text == "protected%")

    -- 1B.4: the dot belongs to the strip look only (old code showed it in every look).
    TrisThreatDB.mode = "badge"
    scan()
    check("fallback dot is hidden outside the strip look", rendered.nameplate1.fallback == true
        and not rendered.nameplate1.markerShown)
    TrisThreatDB.mode = "strip"

    -- 1B.2: alone + secret lead: full green, no dot (old code set fallback for a secret lead).
    _G.IsInGroup = function() return false end
    scan()
    check("alone with a secret lead shows full green without the dot", rendered.nameplate1.low == 0
        and rendered.nameplate1.high == 1 and rendered.nameplate1.color == ns.COLORS.good
        and not rendered.nameplate1.fallback and not rendered.nameplate1.markerShown)
    _G.IsInGroup = function() return true end

    -- 1B.3 / E1: readable lead <= 0 while someone else is on the list: like alone (old code: fallback dot, absolute fill).
    for _, zero in ipairs({ 0, -5 }) do
        leads.nameplate1, leads.nameplate2 = zero, 100
        scan()
        check("readable lead " .. zero .. " while grouped is full green, no dot", rendered.nameplate1.low == 0
            and rendered.nameplate1.high == 1 and rendered.nameplate1.color == ns.COLORS.good
            and not rendered.nameplate1.fallback and not rendered.nameplate1.markerShown
            and rendered.nameplate2.value == 100)
    end

    -- 1B.5: a huge lead cannot be normalized (old code: maximum = inf, rows became 0 / nan).
    leads.nameplate1, leads.nameplate2 = math.huge, 100
    scan()
    check("a huge lead falls back and does not squash the cohort", rendered.nameplate1.fallback == true
        and rendered.nameplate1.low == 100 and rendered.nameplate2.value == 100)

    -- 1B.1: a hidden plate stays displayable (like absolute) but leaves the cohort (old code: not displayed at all).
    leads.nameplate1, leads.nameplate2 = 120, 600
    plate2.IsShown = function() return false end
    scan()
    check("hidden plate is still painted but not part of the relative cohort", rendered.nameplate2 ~= nil
        and rendered.nameplate2.low == 100 and rendered.nameplate2.high == 200 and rendered.nameplate1.value == 100)
    plate2.IsShown = nil

    -- 1B.6: marker color is yellow (old code: orange 1, 0.65, 0).
    do
        local realCreate = returns.CreateTexture
        returns.CreateTexture = function()
            local t = Stub()
            t.SetColorTexture = function(self, r, g, b) rawset(self, "__rgb", { r, g, b }) end
            return t
        end
        local el = ns.CreateElement()
        returns.CreateTexture = realCreate
        local rgb = rawget(el.relativeMarker, "__rgb")
        check("relative marker is yellow", rgb and rgb[1] == 1 and rgb[2] == 0.85 and rgb[3] == 0)
    end

    status.nameplate1, status.nameplate2 = 2, 3
    owns.nameplate1, owns.nameplate2 = false, true
    leads.nameplate1, leads.nameplate2 = 160, 100
    scan()
    check("status 2 without player ownership stays absolute", rendered.nameplate1.low == 100
        and rendered.nameplate1.high == 200 and not rendered.nameplate1.fallback)
    owns.nameplate1 = true
    _G.UnitThreatSituation = function(unit, mob)
        if unit == "player" then return status[mob] end
        if unit == "party1" then return 3 end
    end
    scan()
    check("status 2 ownership cannot normalize off-tank row", rendered.nameplate1.color == ns.COLORS.offtank
        and rendered.nameplate1.low == 0 and rendered.nameplate1.high == 100
        and rendered.nameplate1.value ~= 100)

    ns.PaintElement = realPaint
    TrisThreatDB = originalDB
    C_NamePlate.GetNamePlateForUnit, C_NamePlate.GetNamePlates = real.getPlate, real.getPlates
    _G.UnitThreatSituation, _G.UnitDetailedThreatSituation = real.threat, real.detailed
    _G.UnitThreatPercentageOfLead = real.lead
    _G.UnitCanAttack, _G.UnitIsDead, _G.UnitClassification = real.canAttack, real.dead, real.classification
    _G.IsInGroup, _G.IsInRaid, _G.GetNumSubgroupMembers = real.isInGroup, real.isInRaid, real.groupCount
    _G.UnitExists, _G.UnitIsUnit, _G.UnitGroupRolesAssigned = real.exists, real.isUnit, real.groupRole
    ns.RefreshAll()
end

-- 1B.7: the "Bars" dropdown is only active for tanks (old code: always full alpha, never disabled).
do
    local oldRole = TrisThreatDB.role
    TrisThreatDB.role = "damage"
    ns.RefreshOptions()
    check("Bars dropdown is dimmed and disabled for a non-tank", ns.barsDropdown:GetAlpha() < 1
        and rawget(ns.barsDropdown, "__ddEnabled") == false)
    TrisThreatDB.role = "tank"
    ns.RefreshOptions()
    check("Bars dropdown is active for a tank", ns.barsDropdown:GetAlpha() == 1
        and rawget(ns.barsDropdown, "__ddEnabled") == true)
    TrisThreatDB.role = oldRole
    ns.RefreshOptions()
end

-- Broker text (Titan Panel): role, bar scaling only for tanks, "Off" when disabled.
do
    local db = TrisThreatDB
    local old = { role = db.role, scale = db.threatScale, enabled = db.enabled }
    db.enabled, db.role, db.threatScale = true, "tank", "relative"
    check("Broker text tank + relative", ns.BrokerText() == "Tank* \194\183 Relative", ns.BrokerText())
    db.threatScale = "absolute"
    check("Broker text tank + absolute", ns.BrokerText() == "Tank* \194\183 Absolute", ns.BrokerText())
    db.role, db.threatScale = "damage", "relative"
    check("Broker text damage has no scaling", ns.BrokerText() == "Damage*", ns.BrokerText())
    db.role = "healer"
    check("Broker text healer", ns.BrokerText() == "Healer*", ns.BrokerText())
    db.role = "auto"
    check("Broker text auto role has no hand mark", not ns.BrokerText():find("*", 1, true), ns.BrokerText())
    db.enabled = false
    check("Broker text disabled is Off", ns.BrokerText() == "Off")
    db.role, db.threatScale, db.enabled = old.role, old.scale, old.enabled
    ns.UpdateModeDisplay() -- no launcher yet (no LibStub): must not error
end

-- ManaGo sound: channel goes to PlaySound, the volume CVar is scaled and always restored.
do
    local cfg = TrisThreatDB.manaGo
    local cvars = { Sound_MasterVolume = "0.8", Sound_SFXVolume = "0.5", Sound_MusicVolume = "0.4" }
    local sets, plays, timers, failPlay = {}, {}, {}, false
    local oldGet, oldSet, oldPlay, oldAfter = _G.GetCVar, _G.SetCVar, _G.PlaySound, _G.C_Timer.After
    _G.GetCVar = function(name) return cvars[name] end
    _G.SetCVar = function(name, value) cvars[name] = tostring(value); sets[#sets + 1] = name end
    _G.PlaySound = function(id, channel)
        plays[#plays + 1] = { id, channel, cvars.Sound_SFXVolume }
        if failPlay then error("boom") end
    end
    _G.C_Timer.After = function(_, fn) timers[#timers + 1] = fn end

    cfg.warnChannel, cfg.warnVolume = "Music", 100
    check("ManaGo PlaySound receives the chosen channel", ns.PlayManaGoSound("alarm") and plays[1][1] == 12889 and plays[1][2] == "Music")
    check("ManaGo volume 100 leaves every CVar alone", #sets == 0 and #timers == 0)

    cfg.warnChannel, cfg.warnVolume = "SFX", 40
    ns.PlayManaGoSound("alarm")
    check("ManaGo volume scales the channel CVar during playback", plays[2][2] == "SFX" and math.abs(tonumber(plays[2][3]) - 0.2) < 1e-9
        and TrisThreatDB.manaGoSaved.Sound_SFXVolume == "0.5")
    check("ManaGo volume CVar is restored by the timer", #timers == 1)
    timers[1]()
    check("ManaGo volume CVar is back to the user's value and the save is cleared", cvars.Sound_SFXVolume == "0.5" and TrisThreatDB.manaGoSaved == nil)

    -- overlapping plays keep the original, a stale timer does not restore early
    timers = {}
    ns.PlayManaGoSound("alarm"); ns.PlayManaGoSound("alarm")
    check("ManaGo second overlapping play keeps the first original", TrisThreatDB.manaGoSaved.Sound_SFXVolume == "0.5")
    timers[1]()
    check("ManaGo a stale timer does not restore early", cvars.Sound_SFXVolume ~= "0.5")
    timers[2]()
    check("ManaGo the last timer restores", cvars.Sound_SFXVolume == "0.5" and TrisThreatDB.manaGoSaved == nil)

    -- PlaySound errors: restored at once
    failPlay = true
    check("ManaGo failing PlaySound returns false", ns.PlayManaGoSound("alarm") == false)
    check("ManaGo failing PlaySound still restores the CVar", cvars.Sound_SFXVolume == "0.5" and TrisThreatDB.manaGoSaved == nil)
    failPlay = false

    -- reload/logout while lowered
    timers = {}
    ns.PlayManaGoSound("alarm")
    ns.RestoreManaGoVolume()
    check("ManaGo logout/reload restore puts the volume back", cvars.Sound_SFXVolume == "0.5" and TrisThreatDB.manaGoSaved == nil)
    -- crash: saved originals are still in the DB at the next login
    cvars.Sound_SFXVolume = "0.2"
    TrisThreatDB.manaGoSaved = { Sound_SFXVolume = "0.5" }
    ns.RestoreManaGoVolume()
    check("ManaGo next login restores originals left by a crash", cvars.Sound_SFXVolume == "0.5" and TrisThreatDB.manaGoSaved == nil)

    local n = ns.NormalizeManaGo({ warnChannel = "Bogus", warnVolume = 250 })
    check("ManaGo normalization clamps channel and volume", n.warnChannel == "Master" and n.warnVolume == 100
        and ns.NormalizeManaGo({ warnVolume = -5 }).warnVolume == 0 and ns.NormalizeManaGo(nil).warnVolume == 100
        and ns.NormalizeManaGo({ warnChannel = "Dialog" }).warnChannel == "Dialog")

    _G.GetCVar, _G.SetCVar, _G.PlaySound, _G.C_Timer.After = oldGet, oldSet, oldPlay, oldAfter
    cfg.warnChannel, cfg.warnVolume = "Master", 100
end
