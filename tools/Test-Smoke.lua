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
        assert(type(alpha) == "number" or (type(alpha) == "table" and alpha.n ~= nil), "SetAlpha requires a number")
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

local createdFrames = {}
_G.CreateFrame = function() local f = Stub(); createdFrames[#createdFrames + 1] = f; return f end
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
_G.wipe = _G.wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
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
-- Recording tooltip: the hover tests enter a control and read back what it showed.
local tooltip = { lines = {} }
_G.GameTooltip = {
    SetOwner = function() tooltip.title, tooltip.lines = nil, {} end,
    SetText = function(_, text) tooltip.title = text end,
    AddLine = function(_, text) tooltip.lines[#tooltip.lines + 1] = text end,
    Show = function() end,
    Hide = function() end,
}
local capsuleTips = {} -- English texts of the ManaGo hover capsules, checked for a German text with the rest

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
-- A secret NUMBER (what a protected value's step-curve result is in the real client): a widget accepts it, Lua cannot read it.
local SECRET_NUMBER = {}
_G.curveSecret = true -- false: the client hands curve results back readable
function _G.curveResult(value)
    if _G.curveSecret and type(value) == "number" then return setmetatable({ n = value }, SECRET_NUMBER) end
    return value
end
function _G.pulseAlpha(widget) -- the alpha number behind whatever the stub stored
    local alpha = widget.pulse:GetAlpha()
    return type(alpha) == "table" and alpha.n or alpha
end
_G.issecretvalue = function(value) return value == SECRET or getmetatable(value) == SECRET_NUMBER end

local capsuleFrame -- Capsule.lua's event frame: the first frame with an OnEvent script created by the chunk that defines RefreshSafe
local manaGoDriver -- ManaGo.lua's event frame: the last one with an OnEvent script (the volume guard comes before it)
for _, chunk in ipairs(MODULES) do
    local first = #createdFrames + 1
    local hadManaGo = ns.RefreshManaGo ~= nil
    chunk("TrisThreat", ns)
    if ns.RefreshManaGo and not hadManaGo then
        for i = #createdFrames, first, -1 do
            if rawget(createdFrames[i], "__script_OnEvent") then manaGoDriver = createdFrames[i]; break end
        end
    end
    if ns.RefreshSafe and not capsuleFrame then
        for i = first, #createdFrames do
            if rawget(createdFrames[i], "__script_OnEvent") then capsuleFrame = createdFrames[i]; break end
        end
    end
end
TrisThreatDB = ns.NormalizeDB({})

do
    local createWidget = ns.CreateManaGoWidget
    local raid, party = false, false
    local zoneKind = "party" -- what the mocked IsInInstance reports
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
        mockGlobal("IsInInstance", function() return zoneKind ~= "none", zoneKind end),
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
            if curve then return curveResult(curve:Evaluate(power)) end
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
    local ordered = ns.GetManaGoCandidates()
    healer = ns.ResolveManaGo("Healer-OtherRealm", ordered)
    check("ManaGo resolves the same name after the roster tokens moved", healer and healer.unit == "party2")
    check("ManaGo candidates list healers first, then group order; the player has no special place",
        #ordered == 3 and ordered[1].role == "HEALER" and ordered[1].unit == "party2"
        and ordered[2].unit == "player" and ordered[3].unit == "party1")
    local autoView = ns.BuildManaGoView({ auto = true, lights = {}, placeholder = { x = 0, y = 100, scale = 1, bar = "bottom", name = "top" } },
        { { key = "H1-Home", role = "HEALER" }, { key = "T-Home", role = "TANK" }, { key = "H2-Home", role = "HEALER" } })
    check("ManaGo auto bubbles keep the candidate order and skip non-healers", #autoView == 2
        and autoView[1].light.who == "H1-Home" and autoView[2].light.who == "H2-Home" and autoView[1].virtual and autoView[2].virtual
        and autoView[2].light.x > autoView[1].light.x)
    check("ManaGo does not resolve a name that left the group or an empty assignment",
        ns.ResolveManaGo("Gone-Home", candidates) == nil and ns.ResolveManaGo(nil, candidates) == nil)
    units.party1, units.party2 = units.party2, units.party1

    -- Migration: no bubble is bound to the player any more, saved lights stay.
    local old = { enabled = true, auto = false }
    local migrated = ns.NormalizeManaGo(old)
    check("ManaGo migration keeps enable/auto and adds no bubble for the player", migrated == old
        and old.enabled == true and old.auto == false and #old.lights == 0 and old.pendingSelf == nil)
    local fresh = ns.NormalizeManaGo(nil)
    check("ManaGo defaults: off, auto on, unlocked, no bubble, no pendingSelf", fresh.enabled == false and fresh.auto == true
        and fresh.locked == false and #fresh.lights == 0 and fresh.pendingSelf == nil)
    local ph = fresh.placeholder
    check("ManaGo default placeholder: x 0, y 100, scale 1, bar bottom, name top, no character",
        ph and ph.x == 0 and ph.y == 100 and ph.scale == 1 and ph.bar == "bottom" and ph.name == "top" and ph.who == nil)
    local savedOld = ns.NormalizeManaGo({ pendingSelf = true, lights = { { who = "Self-Home", x = 10, y = 20, scale = 1.5, bar = "left", name = "right" } } })
    check("ManaGo an old save with a self bubble keeps it as it is and drops pendingSelf", #savedOld.lights == 1
        and savedOld.pendingSelf == nil and savedOld.lights[1].who == "Self-Home" and savedOld.lights[1].x == 10
        and savedOld.lights[1].scale == 1.5 and savedOld.lights[1].bar == "left" and savedOld.lights[1].name == "right")
    local repaired = ns.NormalizeManaGo({ lights = { { who = "A-B", x = "bad", scale = 9, bar = "zzz", name = 5 }, "junk" } })
    local rl = repaired.lights[1]
    check("ManaGo repairs broken bubble fields and drops junk entries", #repaired.lights == 1 and rl.who == "A-B"
        and rl.x == 0 and rl.scale == 2 and rl.bar == "bottom" and rl.name == "top")
    check("ManaGo repairs a broken placeholder and never lets it hold a character",
        ns.NormalizeManaGo({ placeholder = { who = "X-Y", x = "bad", scale = 0 } }).placeholder.who == nil
        and ns.NormalizeManaGo({ placeholder = "junk" }).placeholder.y == 100
        and ns.NormalizeManaGo({ placeholder = { scale = 0 } }).placeholder.scale == 0.5)
    local again = ns.NormalizeManaGo(old)
    check("ManaGo normalization is idempotent and keeps zero lights", again.lights == old.lights and #old.lights == 0
        and again.placeholder == old.placeholder)

    -- Empty view: the placeholder; auto healers instead of it, starting at its position.
    local pv = ns.BuildManaGoView({ auto = false, lights = {}, placeholder = fresh.placeholder }, {}, nil, false, true)
    check("ManaGo an empty view shows one placeholder at cfg.placeholder", #pv == 1 and pv[1].placeholder == true
        and pv[1].light == fresh.placeholder and pv[1].index == 0 and pv[1].light.who == nil)
    local withHealer = ns.BuildManaGoView({ auto = true, lights = {}, placeholder = { x = 40, y = 50, scale = 1, bar = "bottom", name = "top" } },
        { { key = "H1-Home", role = "HEALER" } }, nil)
    check("ManaGo auto healers replace the placeholder and start at its position", #withHealer == 1 and not withHealer[1].placeholder
        and withHealer[1].light.x == 40 and withHealer[1].light.y == 50)
    check("ManaGo a dismissed auto healer brings the placeholder back", ns.BuildManaGoView(
        { auto = true, lights = {}, placeholder = fresh.placeholder }, { { key = "H1-Home", role = "HEALER" } }, { ["H1-Home"] = true }, false, true)[1].placeholder == true
        and #ns.BuildManaGoView({ auto = false, lights = {}, placeholder = fresh.placeholder }, {}, nil) == 0)

    -- Controls: x on every bubble except the only one shown, no x or plus on the placeholder, nothing editable while locked.
    local c1, c2 = ns.ManaGoControls(1, 3, false), ns.ManaGoControls(2, 3, false)
    check("ManaGo x is offered on the first bubble too", c1.close == true and c2.close == true and ns.ManaGoControls(7, 9, false).close == true)
    check("ManaGo x is hidden on the last bubble when nothing else shows",
        ns.ManaGoControls(1, 1, false).close == false and ns.ManaGoControls(1, 1, false, 1).close == false
        and ns.ManaGoControls(1, 1, false, 2).close == true and ns.ManaGoControls(2, 0, false, 2).close == true)
    local pc = ns.ManaGoControls(0, 0, false, 1)
    check("ManaGo placeholder has no x and no +, but resize and arrows", pc.close == false and pc.plus == false and pc.size and pc.dock)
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
    check("ManaGo the placeholder stays hidden while the settings are closed", visible() == 0 and #cfg.lights == 0)
    _G.ns_previewOpen = true
    ns.previewWanted = function() return _G.ns_previewOpen end
    ns.RefreshManaGo()
    check("ManaGo solo with no bubble shows only the placeholder (settings open)", visible() == 1 and #cfg.lights == 0
        and widgets[1].name.text == "Select character" and widgets[1].close.shown == false and widgets[1].plus.shown == false
        and widgets[1].grip.shown == true and widgets[1].bar.value == 0)
    widgets[1].dockName.__script_OnClick(widgets[1].dockName)
    check("ManaGo editing the placeholder changes it in place, no bubble is created", #cfg.lights == 0
        and cfg.placeholder.name == "right" and visible() == 1)
    cfg.placeholder.x, cfg.placeholder.y = 33, 44
    local menuPicks
    _G.MenuUtil = { CreateContextMenu = function(owner, generator)
        menuPicks = {}
        generator(owner, { CreateButton = function(_, label, fn) menuPicks[#menuPicks + 1] = fn end })
    end }
    widgets[1].nameButton.__script_OnClick(widgets[1].nameButton)
    menuPicks[1]()
    _G.MenuUtil = nil
    _G.ns_previewOpen = false
    ns.previewWanted = nil
    check("ManaGo choosing a character on the placeholder makes it the first saved bubble at its position",
        #cfg.lights == 1 and cfg.lights[1].who == "Self-Home" and cfg.lights[1].x == 33 and cfg.lights[1].y == 44
        and cfg.lights[1].name == "right" and visible() == 1 and widgets[1].name.text == "Self")
    cfg.lights[1].name = "top"
    ns.RefreshManaGo()
    check("ManaGo lens is red at zero mana", widgets[1].bar.value == 0 and widgets[1].light.rgb[1] == stops[1][2]
        and widgets[1].light.rgb[2] == stops[1][3])
    check("ManaGo the only bubble offers no x", widgets[1].close.shown == false and widgets[1].plus.shown == true)
    do -- every hover capsule and the name button have a one-line tooltip
        local missing = {}
        for _, key in ipairs({ "plus", "close", "grip", "lockIcon", "dockBar", "dockName", "nameButton" }) do
            local control = widgets[1][key]
            local enter = control.__script_OnEnter
            if type(enter) ~= "function" then missing[#missing + 1] = key
            else
                tooltip.title = nil
                enter(control)
                if type(tooltip.title) ~= "string" or tooltip.title == "" or #tooltip.title > 60 then missing[#missing + 1] = key
                else capsuleTips[#capsuleTips + 1] = tooltip.title end
            end
        end
        check("ManaGo hover capsules and the name button each show a short tooltip", #missing == 0, table.concat(missing, ","))
    end
    widgets[1].close.__script_OnClick(widgets[1].close)
    check("ManaGo a click on the hidden x of the only bubble removes nothing", #cfg.lights == 1)

    -- Auto: the healer who has no bubble gets a temporary one, with an x.
    raid, party = false, true
    power, protectedUnit = 0.75, nil
    ns.RefreshManaGo()
    check("ManaGo auto adds a temporary bubble for a healer", visible() == 2 and #cfg.lights == 1 and widgets[2].shown
        and widgets[2].close.shown == true and widgets[1].close.shown == true)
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
    local first = cfg.lights[1]
    widgets[1].close.__script_OnClick(widgets[1].close)
    check("ManaGo x removes the first saved bubble", #cfg.lights == 1 and cfg.lights[1].who == "Healer-OtherRealm" and visible() == 1)
    check("ManaGo x is hidden on the last bubble when nothing else shows", widgets[1].close.shown == false)
    table.insert(cfg.lights, 1, first)
    ns.RefreshManaGo()
    check("ManaGo both bubbles are back", #cfg.lights == 2 and visible() == 2 and widgets[1].close.shown == true)

    -- Absent character: grey, stays visible.
    check("ManaGo an adopted auto bubble is flagged auto, the hand-picked one is not", cfg.lights[2].auto == true and cfg.lights[1].auto == nil)
    cfg.lights[2].who = "Gone-Home"
    cfg.auto = false
    _G.ns_previewOpen = true
    ns.previewWanted = function() return _G.ns_previewOpen end
    ns.RefreshManaGo()
    check("ManaGo settings open: a bubble of a character who is not in the group stays, grey, and is not deleted", visible() == 2
        and #cfg.lights == 2 and widgets[2].name.text == "Gone"
        and widgets[2].bar.value == 0 and near(widgets[2].light.rgb[1], widgets[2].light.rgb[2] - 0.02))

    -- Left the group, settings closed: the adopted auto bubble is deleted, the hand-picked one is hidden but kept.
    _G.ns_previewOpen = false
    ns.RefreshManaGo()
    check("ManaGo an adopted auto bubble is deleted after its character left the group", #cfg.lights == 1
        and cfg.lights[1].who == "Self-Home" and visible() == 1)
    cfg.lights[2] = { who = "Back-Home", x = 5, y = 6, scale = 1, bar = "bottom", name = "top" } -- picked by hand
    ns.RefreshManaGo()
    check("ManaGo a hand-picked bubble of a character who is not in the group is hidden but kept", #cfg.lights == 2
        and cfg.lights[2].who == "Back-Home" and visible() == 1)
    units.party2 = { "Back", nil, "DAMAGER", "MAGE" }
    local undoMembers = mockGlobal("GetNumSubgroupMembers", function() return 2 end)
    ns.RefreshManaGo()
    check("ManaGo the hand-picked bubble is shown again when its character returns", visible() == 2 and widgets[2].name.text == "Back")
    units.party2 = { "Mage", nil, "DAMAGER", "MAGE" }
    undoMembers()
    check("ManaGo a bubble pointing at yourself is always resolvable", #cfg.lights == 2 and cfg.lights[1].who == "Self-Home")
    cfg.lights[1].auto = true
    ns.RefreshManaGo()
    check("ManaGo an auto bubble of yourself is never deleted", #cfg.lights == 2 and cfg.lights[1].who == "Self-Home")
    cfg.lights[1].auto = nil

    -- Roster not ready: no deletion, no hiding.
    cfg.lights[2].auto = true
    local undoNum = mockGlobal("GetNumGroupMembers", function() return 0 end)
    ns.RefreshManaGo()
    check("ManaGo in a group with 0 counted members nothing is deleted or hidden", #cfg.lights == 2 and visible() == 2)
    undoNum()
    local pending
    local realAfter = _G.C_Timer.After
    _G.C_Timer.After = function(_, fn) pending = fn end
    ns.StartManaGoGrace()
    ns.RefreshManaGo()
    check("ManaGo during the grace after entering the world nothing is deleted or hidden", #cfg.lights == 2 and visible() == 2 and pending ~= nil)
    pending()
    check("ManaGo after the grace the auto bubble of a missing character is deleted", #cfg.lights == 1 and visible() == 1)
    _G.C_Timer.After = realAfter
    units.party2 = nil
    local undoMissing = mockGlobal("GetNumSubgroupMembers", function() return 2 end)
    cfg.lights[2] = { who = "Late-Home", auto = true, x = 0, y = 0, scale = 1, bar = "bottom", name = "top" }
    ns.RefreshManaGo()
    check("ManaGo a counted group unit that is missing keeps every bubble", #cfg.lights == 2 and visible() == 2)
    undoMissing()
    units.party2 = { "Mage", nil, "DAMAGER", "MAGE" }

    -- Secret names: the member cannot be read, so nobody counts as left.
    cfg.lights[2].who = "Secretive-Home"
    units.party2 = { SECRET, nil, "DAMAGER", "MAGE" }
    ns.RefreshManaGo()
    check("ManaGo an unreadable name never counts as left: no deletion, no hiding", #cfg.lights == 2 and visible() == 2)
    units.party2 = { "Mage", nil, "DAMAGER", "MAGE" }
    ns.RefreshManaGo() -- name readable again and not in the group: now it is gone
    check("ManaGo with every name readable the missing auto bubble is deleted", #cfg.lights == 1)
    cfg.lights[2] = { who = "Healer-OtherRealm", x = 0, y = 0, scale = 1, bar = "left", name = "right" }
    check("ManaGo normalization drops a non-boolean auto flag", ns.NormalizeManaGo({ lights = { { who = "A-B", auto = "yes" } } }).lights[1].auto == nil)
    ns.previewWanted = nil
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

        -- readable: dropping below 25 % flashes and plays once, staying low does not repeat, recovering and dropping again does
        cfg.warnSound = "raid"
        step(0.8)
        check("ManaGo green does not flash or sound", plays[1] == 0 and plays[2] == 0 and #sounds == 0)
        step(0.2)
        check("ManaGo readable drop below 25 % flashes each low bubble once", plays[1] == 1 and plays[2] == 1)
        check("ManaGo readable drop below 25 % plays the sound once, even for several bubbles", #sounds == 1 and sounds[1] == 8959)
        step(0.1)
        step(0.0)
        check("ManaGo staying low does not flash or sound again", plays[1] == 1 and plays[2] == 1 and #sounds == 1)
        step(0.8)
        step(0.2)
        check("ManaGo recovering and dropping again flashes and sounds again", plays[1] == 2 and #sounds == 2)
        step(0.8, nil, 0.2)
        step(0.2, nil, 0.2)
        check("ManaGo the sound is debounced, the flash is not", plays[1] == 3 and #sounds == 2)

        -- protected: no comparison, no flash, no sound; the alpha curve (step) drives the pulse
        step(0.8)
        local flashes, played = plays[2], #sounds
        step(0.1, "party1")
        check("ManaGo protected red: that bubble neither flashes nor sounds (the one sound is the readable bubble entering red)", plays[2] == flashes and #sounds == played + 1 and plays[1] == 4)
        check("ManaGo protected red: the pulse alpha comes from the curve (1)", pulseAlpha(widgets[2]) == 1)
        step(0.8, "party1")
        check("ManaGo protected green: the pulse alpha comes from the curve (0), still silent",
            pulseAlpha(widgets[2]) == 0 and plays[2] == flashes)
        step(0.1, "party1")
        step(0.1, "party1")
        check("ManaGo protected value never flashes, however often it updates", plays[2] == flashes)
        check("ManaGo readable bubble keeps its pulse off", pulseAlpha(widgets[1]) == 0)

        -- the silent probe: what a protected bubble lets Lua see, one line per distinct outcome, no command needed
        local function probeLines()
            local out, db = {}, _G.TrisThreatLogDB
            local list = db and db.streams and db.streams.manago or {}
            for _, entry in ipairs(list) do if entry.s:find("^probe") then out[#out + 1] = entry.s end end
            return out
        end
        local lines = probeLines()
        check("ManaGo protected bubble: the probe logged that the curve result is secret and cannot be compared",
            #lines >= 1 and #lines <= 2 and lines[1]:find("secret", 1, true) and lines[1]:find("compare blocked", 1, true)
            and lines[1]:find("unit party1", 1, true) ~= nil, lines[1])

        -- if the client hands the step-curve result back READABLE, it is the low / not-low answer: flash + sound, once
        _G.curveSecret = false
        step(0.8, "party1")
        local flashR, soundsR = plays[2], #sounds
        step(0.1, "party1")
        check("ManaGo readable curve result: a protected bubble flashes and the sound plays once", plays[2] == flashR + 1 and #sounds == soundsR + 1)
        step(0.05, "party1")
        check("ManaGo readable curve result: staying low does not repeat", plays[2] == flashR + 1 and #sounds == soundsR + 1)
        step(0.8, "party1")
        step(0.1, "party1")
        check("ManaGo readable curve result: recovering and dropping again flashes and sounds again", plays[2] == flashR + 2 and #sounds == soundsR + 2)
        lines = probeLines()
        check("ManaGo the probe also logs the readable outcome (compare works)", lines[#lines]:find("compare works", 1, true) ~= nil and #lines <= 3, lines[#lines])
        _G.curveSecret = true
        step(0.8, "party1")

        -- power events: only mana of a shown bubble's own unit repaints it
        step(0.8)
        power = 0.3
        local function fire(...) manaGoDriver.__script_OnEvent(manaGoDriver, ...) end
        fire("UNIT_POWER_UPDATE", widgets[1].unit, "RAGE")
        fire("UNIT_POWER_UPDATE", "nameplate7", "MANA")
        check("ManaGo non-mana power events and other units repaint nothing", widgets[1].unit ~= nil and widgets[2].unit ~= nil
            and widgets[1].bar.value == 0.8 and widgets[2].bar.value == 0.8)
        fire("UNIT_POWER_UPDATE", widgets[1].unit, "MANA")
        check("ManaGo a mana power event repaints that bubble only", widgets[1].bar.value == 0.3 and widgets[2].bar.value == 0.8)
        fire("UNIT_DISPLAYPOWER", widgets[2].unit)
        check("ManaGo a display power change repaints that bubble", widgets[2].bar.value == 0.3)
        local step1 = ns.BuildManaGoAlphaCurve()
        check("ManaGo alpha curve is a Step curve: 1 below 25 %, 0 from 25 %", step1 and step1.GetKind() == Enum.LuaCurveType.Step
            and step1:Evaluate(0) == 1 and step1:Evaluate(0.24) == 1 and step1:Evaluate(0.25) == 0 and step1:Evaluate(0.33) == 0 and step1:Evaluate(1) == 0)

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
        local seen, realRefresh, realHandler = {}, ns.RefreshManaGo, _G.geterrorhandler
        _G.geterrorhandler = function() return function(err) seen[#seen + 1] = err end end
        ns.RefreshManaGo = function() error("boom") end
        local survived = pcall(ns.ManaGoCombatEnded) and pcall(ns.ManaGoCombatStarted)
        ns.RefreshManaGo, _G.geterrorhandler = realRefresh, realHandler
        check("ManaGo a failing refresh at combat start/end reaches the error handler and does not break the event", survived and #seen == 2)

        -- 25 % threshold: once on the drop, re-armed at 27 %
        step(0.8)
        local t1, ts1 = plays[1], #sounds
        step(0.26)
        step(0.25)
        check("ManaGo 26 % and exactly 25 % do not trigger", plays[1] == t1 and #sounds == ts1)
        step(0.30)
        step(0.24)
        check("ManaGo a drop from 30 % to 24 % triggers once", plays[1] == t1 + 1 and #sounds == ts1 + 1)
        step(0.20)
        step(0.10)
        check("ManaGo 24 % to 20 % does not repeat", plays[1] == t1 + 1 and #sounds == ts1 + 1)
        step(0.26)
        step(0.24)
        check("ManaGo coming back to 26 % does not re-arm", plays[1] == t1 + 1 and #sounds == ts1 + 1)
        step(0.28)
        step(0.24)
        check("ManaGo recovery to 28 % re-arms: the next drop triggers", plays[1] == t1 + 2 and #sounds == ts1 + 2)

        -- pull: every shown readable bubble below 25 % alarms once, one sound for several bubbles
        step(0.20)
        local c1, cs1, b1 = plays[1], #sounds, plays[2]
        step(0.20)
        check("ManaGo a plain refresh while low stays quiet", plays[1] == c1 and #sounds == cs1)
        clock = clock + 10
        ns.ManaGoCombatStarted()
        check("ManaGo combat start with two readable 20 % bubbles flashes both and sounds once",
            plays[1] == c1 + 1 and plays[2] == b1 + 1 and #sounds == cs1 + 1)
        local c2 = plays[2]
        step(0.20)
        check("ManaGo the combat-start flag does not stick", plays[1] == c1 + 1 and plays[2] == c2 and #sounds == cs1 + 1)
        step(0.30)
        local c3, cs3 = plays[1], #sounds
        clock = clock + 10
        ns.ManaGoCombatStarted()
        check("ManaGo combat start with a bubble above 25 % stays quiet", plays[1] == c3 and #sounds == cs3)
        -- secret at combat start: no comparison, no flash. The mock throws on a compare, and ManaGoCombatStarted
        -- swallows errors, so the proof that the update ran through is the pulse alpha coming from the curve.
        step(0.8, "party1")
        local c4 = plays[2]
        power, protectedUnit = 0.1, "party1"
        clock = clock + 10
        ns.ManaGoCombatStarted()
        check("ManaGo combat start with a secret value flashes nothing and raises no compare error",
            plays[2] == c4 and pulseAlpha(widgets[2]) == 1)
        -- visibility: hidden bubbles do not alarm; "In combat" shows them exactly at the pull and alarms then
        step(0.20)
        local undoVis = mockGlobal("InCombatLockdown", function() return false end)
        cfg.visibility = "combat"
        ns.RefreshManaGo()
        local v1, vs1 = plays[1], #sounds
        undoVis()
        undoVis = mockGlobal("InCombatLockdown", function() return true end)
        clock = clock + 10
        ns.ManaGoCombatStarted()
        check("ManaGo visibility In Combat: the bubbles appear at the pull and alarm then", visible() >= 1 and plays[1] == v1 + 1 and #sounds == vs1 + 1)
        cfg.visibility = "idle"
        ns.RefreshManaGo()
        local v2, vs2 = plays[1], #sounds
        clock = clock + 10
        ns.ManaGoCombatStarted()
        check("ManaGo visibility Out of Combat: no alarm at the pull while the bubbles are hidden", visible() == 0 and plays[1] == v2 and #sounds == vs2)
        undoVis()
        cfg.visibility = "always"
        step(0.8)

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
        check("ManaGo normalization keeps a valid sound and falls back to None", ns.NormalizeManaGo({ warnSound = "kit:MAP_PING" }).warnSound == "kit:MAP_PING"
            and ns.NormalizeManaGo({ warnSound = "boom" }).warnSound == "none" and ns.NormalizeManaGo(nil).warnSound == "none")

        -- ---- sound keys, shared media, threshold, pull announcement ----
        local files, libFiles = {}, { Alpha = "Interface\\AddOns\\Pack\\alpha.ogg", Beta = 567890 }
        local undoFile = mockGlobal("PlaySoundFile", function(file, channel) files[#files + 1] = { file, channel } end)
        local undoLib = mockGlobal("LibStub", nil)
        local lsm = {
            List = function(_, kind) assert(kind == "sound"); return { "Alpha", "Beta", "None" } end,
            Fetch = function(_, kind, name) assert(kind == "sound"); return libFiles[name] end,
        }
        local function withLib()
            _G.LibStub = function(name, silent)
                if name == "LibSharedMedia-3.0" then return lsm end
                if not silent then error("no such library") end
            end
        end

        local keys, ids, listOK = {}, {}, true
        for i = 2, #ns.MANAGO_SOUNDS do
            local e = ns.MANAGO_SOUNDS[i]
            listOK = listOK and e.key:find("^kit:%u[%u%d_]+$") ~= nil and not keys[e.key] and not ids[e.id] and type(e.label) == "string"
            keys[e.key], ids[e.id] = true, true
        end
        check("ManaGo built-in sounds: None plus 18 with unique kit: keys and unique ids", listOK and #ns.MANAGO_SOUNDS == 19)
        check("ManaGo old sound keys migrate: raid, alarm, ready, ping; none stays",
            ns.NormalizeManaGo({ warnSound = "raid" }).warnSound == "kit:RAID_WARNING"
            and ns.NormalizeManaGo({ warnSound = "alarm" }).warnSound == "kit:ALARM_CLOCK_WARNING_3"
            and ns.NormalizeManaGo({ warnSound = "ready" }).warnSound == "kit:READY_CHECK"
            and ns.NormalizeManaGo({ warnSound = "ping" }).warnSound == "kit:MAP_PING"
            and ns.NormalizeManaGo({ warnSound = "none" }).warnSound == "none")
        check("ManaGo new keys stay; unknown keys fall to None; a shared key is kept even without the library",
            ns.NormalizeManaGo({ warnSound = "kit:TELL_MESSAGE" }).warnSound == "kit:TELL_MESSAGE"
            and ns.NormalizeManaGo({ warnSound = "kit:NOPE" }).warnSound == "none"
            and ns.NormalizeManaGo({ warnSound = "lsm:Some Sound" }).warnSound == "lsm:Some Sound"
            and ns.NormalizeManaGo({ warnSound = "lsm:" }).warnSound == "none" and ns.NormalizeManaGo({ warnSound = 5 }).warnSound == "none")
        local s0, f0 = #sounds, #files
        check("ManaGo an old sound key still plays", ns.PlayManaGoSound("ready") and sounds[#sounds] == 8960 and #sounds == s0 + 1)
        s0 = #sounds

        -- LibSharedMedia absent: only the built-ins, nothing errors
        check("ManaGo without LibSharedMedia: no shared sounds, a shared key plays nothing and raises nothing",
            #ns.GetManaGoSharedSounds() == 0 and ns.ResolveManaGoSound("lsm:Alpha") == nil
            and ns.PlayManaGoSound("lsm:Alpha") == false and #sounds == s0 and #files == f0)

        -- LibSharedMedia present (mock): list, play through PlaySoundFile with the channel
        withLib()
        local shared = ns.GetManaGoSharedSounds()
        check("ManaGo shared sounds list the library's names, its own None left out", #shared == 2 and shared[1] == "Alpha" and shared[2] == "Beta")
        cfg.warnChannel = "SFX"
        check("ManaGo a shared sound plays through PlaySoundFile on the chosen channel", ns.PlayManaGoSound("lsm:Alpha") and #files == f0 + 1
            and files[#files][1] == libFiles.Alpha and files[#files][2] == "SFX" and #sounds == s0)
        check("ManaGo a shared sound that is a FileDataID plays too", ns.PlayManaGoSound("lsm:Beta") and files[#files][1] == 567890)
        cfg.warnChannel = "Master"
        cfg.warnSound = "lsm:Alpha"
        step(0.8)
        f0 = #files
        local pl0 = plays[1]
        step(0.2)
        check("ManaGo the low-mana alarm plays a shared sound once", #files == f0 + 1 and #sounds == s0 and plays[1] == pl0 + 1)

        -- a shared sound that vanished: reads as None, silent, no error, the key waits for the library
        libFiles.Alpha = nil
        f0 = #files
        check("ManaGo a vanished shared sound resolves to nothing and plays nothing", ns.ResolveManaGoSound("lsm:Alpha") == nil
            and ns.PlayManaGoSound("lsm:Alpha") == false and #files == f0)
        step(0.8)
        pl0 = plays[1]
        step(0.2)
        check("ManaGo the alarm with a vanished shared sound still flashes but stays silent", plays[1] == pl0 + 1 and #files == f0 and #sounds == s0)
        check("ManaGo the saved shared key survives until the library is back", cfg.warnSound == "lsm:Alpha")
        libFiles.Alpha = "Interface\\AddOns\\Pack\\alpha.ogg"
        check("ManaGo the shared sound plays again when it is registered again", ns.PlayManaGoSound("lsm:Alpha") and #files == f0 + 1)
        _G.LibStub = nil
        check("ManaGo the library going away leaves no shared sounds and no error", #ns.GetManaGoSharedSounds() == 0
            and ns.ResolveManaGoSound("lsm:Alpha") == nil)
        withLib()
        local goodFetch = lsm.Fetch
        lsm.Fetch = function() error("broken library") end
        check("ManaGo a failing library call resolves to nothing without an error", ns.ResolveManaGoSound("lsm:Alpha") == nil and ns.PlayManaGoSound("lsm:Alpha") == false)
        lsm.Fetch = goodFetch
        undoLib()

        -- threshold: setting, clamp, effect on the trigger, curve rebuild
        local function level(value) return ns.NormalizeManaGo({ alarmBelow = value }).alarmBelow end
        check("ManaGo threshold: default 25, steps of 5, clamped to 5..60, junk falls back to 25",
            level(nil) == 25 and level(40) == 40 and level(3) == 5 and level(99) == 60 and level(27) == 25 and level(28) == 30
            and level("x") == 25 and level(SECRET) == 25 and level(0 / 0) == 25 and level(5) == 5 and level(60) == 60)
        cfg.warnSound, cfg.alarmBelow = "kit:RAID_WARNING", 40
        step(0.8)
        local h1, hs1 = plays[1], #sounds
        step(0.41)
        check("ManaGo threshold 40 %: 41 % does not trigger", plays[1] == h1 and #sounds == hs1)
        step(0.39)
        check("ManaGo threshold 40 %: a drop to 39 % triggers once, with sound", plays[1] == h1 + 1 and #sounds == hs1 + 1)
        step(0.41)
        step(0.35)
        check("ManaGo threshold 40 %: 41 % is below the re-arm point (42 %), the next drop is quiet", plays[1] == h1 + 1)
        step(0.42)
        step(0.35)
        check("ManaGo threshold 40 %: back at 42 % re-arms, the next drop triggers", plays[1] == h1 + 2 and #sounds == hs1 + 2)
        step(0.35, "party1")
        check("ManaGo the pulse curve follows the threshold: 35 % protected pulses at 40 %", pulseAlpha(widgets[2]) == 1)
        step(0.45, "party1")
        check("ManaGo the pulse curve at 40 %: 45 % protected does not pulse", pulseAlpha(widgets[2]) == 0)
        cfg.alarmBelow = 25
        step(0.35, "party1")
        check("ManaGo lowering the threshold rebuilds the pulse curve: 35 % no longer pulses", pulseAlpha(widgets[2]) == 0)
        local c40, c25 = ns.BuildManaGoAlphaCurve(40), ns.BuildManaGoAlphaCurve()
        check("ManaGo the alpha curve is built at the given percent, default the saved one",
            c40:Evaluate(0.39) == 1 and c40:Evaluate(0.4) == 0 and c25:Evaluate(0.24) == 1 and c25:Evaluate(0.25) == 0)
        step(0.8)

        -- pull announcement: spoken line and warning text, readable bubbles below the threshold only
        local spoken = {}
        local voices = { { voiceID = 1, name = "Microsoft David - English (United States)" }, { voiceID = 2, name = "Microsoft Mark - English (United States)" } }
        local undoVoice = mockGlobal("C_VoiceChat", { SpeakText = function(...) spoken[#spoken + 1] = { ... } end, GetTtsVoices = function() return voices end })
        local undoName = mockGlobal("UnitName", function() return "Self" end)
        ns.ShowManaGoWarning({})
        local fr = ns.MANAGO_WARNING.frame
        fr.Show = function(self) self.shown = true end
        fr.Hide = function(self) self.shown = false end
        fr.text.SetText = function(self, value) self.value = value end
        fr.shown = false
        local function pull() clock = clock + 10; ns.ManaGoCombatStarted() end
        cfg.warnSound, cfg.alarmBelow, cfg.pullText, cfg.speakPull = "none", 25, true, false
        step(0.2)
        local first = widgets[1].name.text
        pull()
        check("ManaGo pull with speech off (the default): nothing is spoken, the warning text shows", #spoken == 0 and fr.shown == true)
        check("ManaGo the warning text is the red line with the class-colored name",
            fr.text.value:find("^|cff%x%x%x%x%x%x") ~= nil and fr.text.value:find(first .. "|r", 1, true) ~= nil
            and fr.text.value:find(" OOM$") ~= nil)
        cfg.speakPull = true
        pull()
        check("ManaGo pull with speech on: one spoken line for several low bubbles, Mark voice, normal rate, full volume",
            #spoken == 1 and spoken[1][1] == 2 and spoken[1][2] == first .. " is low on mana" and spoken[1][3] == 0
            and spoken[1][4] == 100 and spoken[1][5] == false)
        fr.shown = false
        step(0.8)
        step(0.2)
        step(0.1)
        check("ManaGo a plain drop speaks nothing and shows no text (pull only)", #spoken == 1 and fr.shown == false)
        step(0.8)
        pull()
        check("ManaGo pull while every bubble is above the threshold: quiet", #spoken == 1 and fr.shown == false)
        cfg.alarmBelow = 40
        step(0.35)
        pull()
        check("ManaGo pull follows the threshold: 35 % speaks at 40 %", #spoken == 2 and fr.shown == true)
        cfg.alarmBelow = 25
        step(0.35)
        fr.shown = false
        pull()
        check("ManaGo pull follows the threshold: 35 % is quiet at 25 %", #spoken == 2 and fr.shown == false)
        cfg.pullText = false
        step(0.2)
        pull()
        check("ManaGo pull with the text off: spoken, no text", #spoken == 3 and fr.shown == false)
        cfg.pullText, cfg.speakPull = true, false
        local undoSecret = mockGlobal("UnitPowerPercent", function(_, _, _, curve)
            if curve then return curveResult(curve:Evaluate(power)) end
            return SECRET
        end)
        step(0.1)
        cfg.speakPull = true
        pull()
        check("ManaGo pull with only protected values: no speech, no text, no compare error (the curve still ran)",
            #spoken == 3 and fr.shown == false and pulseAlpha(widgets[1]) == 1)
        undoSecret()
        step(0.8)
        check("ManaGo speech skips an unreadable name", ns.SpeakManaGo(SECRET) and spoken[#spoken][2] == "A healer is low on mana"
            and ns.SpeakManaGo(nil) and spoken[#spoken][2] == "A healer is low on mana")
        ns.ShowManaGoWarning({ { name = SECRET } })
        check("ManaGo the warning text skips an unreadable name", fr.text.value == "HEALER OOM")
        local undoColors = mockGlobal("RAID_CLASS_COLORS", { MAGE = { r = 0.25, g = 0.78, b = 0.92 } })
        ns.ShowManaGoWarning({ { name = "Bob", class = "MAGE" }, { name = "Al" }, { name = "Cy" }, { name = "Di" } })
        check("ManaGo the warning text lists up to three names, class-colored", fr.text.value
            == "|cff40c7ebBob|r, |cffffffffAl|r, |cffffffffCy|r OOM")
        undoColors()
        local tick = fr.__script_OnUpdate
        local scales = {}
        fr.SetScale = function(self, value) scales[#scales + 1] = value end
        tick(fr, 0.1)
        tick(fr, 0.15)
        check("ManaGo the warning text pulses while it holds: it swells (max +12 %) and returns", #scales == 2
            and scales[1] > 1 and scales[1] <= 1.12 + 1e-9 and scales[2] > scales[1])
        fr.SetScale = nil
        tick(fr, 0.75)
        check("ManaGo the warning text holds, fades, then hides itself", fr.shown and fr:GetAlpha() == 1)
        tick(fr, 1.5)
        check("ManaGo the warning text fades out after about 2 s", fr.shown and near(fr:GetAlpha(), 1 - (2.5 - 2.2) / 0.8))
        tick(fr, 1)
        check("ManaGo the warning text hides after about 3 s and stops updating", fr.shown == false and fr.__script_OnUpdate == nil)
        check("ManaGo test buttons: speech and text show the player", ns.TestManaGoSpeech() and spoken[#spoken][2] == "Self is low on mana"
            and (ns.TestManaGoWarning() or fr.shown) and fr.text.value:find("Self", 1, true) ~= nil)
        -- voice choice, as in WoWraVox
        local undoLocale = mockGlobal("GetLocale", function() return "deDE" end)
        local systemVoice = 4
        local undoTTS = mockGlobal("C_TTSSettings", { GetVoiceOptionID = function() return systemVoice end })
        Enum.TtsVoiceType = { Standard = 0 }
        voices = { { voiceID = 1, name = "Microsoft David - English (United States)" }, { voiceID = 3, name = "Microsoft Hedda - German (Germany)" },
            { voiceID = 4, name = "Microsoft Katja - German (Germany)" } }
        ns.SpeakManaGo("Bob")
        check("ManaGo voice: the system voice when it fits the game language", spoken[#spoken][1] == 4)
        systemVoice = 1
        ns.SpeakManaGo("Bob")
        check("ManaGo voice: otherwise the first voice that fits the game language", spoken[#spoken][1] == 3)
        undoLocale()
        undoLocale = mockGlobal("GetLocale", function() return "frFR" end)
        ns.SpeakManaGo("Bob")
        check("ManaGo voice: no fitting voice falls back to the system voice", spoken[#spoken][1] == 1)
        undoTTS()
        voices = {}
        ns.SpeakManaGo("Bob")
        check("ManaGo voice: no voices at all uses voice 0", spoken[#spoken][1] == 0)
        Enum.TtsVoiceType = nil
        undoLocale()
        local nSpoken = #spoken
        C_VoiceChat.SpeakText = function() error("boom") end
        check("ManaGo a failing SpeakText returns false without an error", ns.SpeakManaGo("Bob") == false)
        undoVoice()
        undoVoice = mockGlobal("C_VoiceChat", nil)
        cfg.speakPull = true
        step(0.2)
        pull()
        check("ManaGo without C_VoiceChat speech returns false and a pull raises no error", ns.SpeakManaGo("Bob") == false and #spoken == nSpoken and fr.shown == true)
        undoVoice()
        undoName()
        undoFile()
        cfg.speakPull, cfg.pullText, cfg.alarmBelow, cfg.warnSound = false, true, 25, "none"
        step(0.8)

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

    -- Lock also locks the position: no drag while locked, the character pick stays allowed.
    local drag = widgets[1]
    local starts, stops2 = 0, 0
    drag.StartMoving = function() starts = starts + 1 end
    drag.StopMovingOrSizing = function() stops2 = stops2 + 1 end
    cfg.locked = true
    ns.RefreshManaGo()
    drag.__script_OnDragStart(drag)
    check("ManaGo a drag is refused while locked", starts == 0)
    local whoBefore = cfg.lights[1].who
    widgets[1].nameButton.__script_OnClick(widgets[1].nameButton, "LeftButton")
    check("ManaGo picking the character still works while locked", cfg.lights[1].who ~= whoBefore and cfg.locked == true)
    cfg.locked = false
    ns.RefreshManaGo()
    drag.__script_OnDragStart(drag)
    check("ManaGo a drag starts when unlocked", starts == 1)
    drag.__script_OnHide(drag) -- releases the drag flag (OnDragStop never comes in the harness)
    stops2 = 0
    ns.RefreshManaGo()

    -- Click on a bubble calls "<name> is OOM" into the group; a drag, a solo player and a second click within 5 s do not.
    local sent, clock, instanceGroup = {}, 100, false
    local undoChat = {
        mockGlobal("SendChatMessage", function(message, channel) sent[#sent + 1] = { message, channel } end),
        mockGlobal("GetTime", function() return clock end),
        mockGlobal("IsInGroup", function(kind)
            if kind ~= nil then return instanceGroup end
            return raid or party
        end),
    }
    _G.LE_PARTY_CATEGORY_INSTANCE = 2
    local click = widgets[1]
    local name = click.entry and click.entry.candidate and click.entry.candidate.name
    click.__script_OnMouseDown(click, "LeftButton")
    click.__script_OnMouseUp(click, "LeftButton")
    check("ManaGo a left-click on a bubble above the alarm threshold says the mana state in party chat",
        #sent == 1 and sent[1][2] == "PARTY" and sent[1][1] == name .. " has 75% mana - all good.")
    clock = 102
    click.__script_OnMouseUp(click, "LeftButton")
    check("ManaGo a second click within 5 s says nothing", #sent == 1)
    clock = 106
    click.__script_OnMouseDown(click, "LeftButton")
    click.__script_OnDragStart(click)
    click.__script_OnMouseUp(click, "LeftButton")
    click.__script_OnHide(click)
    check("ManaGo a drag is no click", #sent == 1)
    instanceGroup, clock = true, 120
    click.__script_OnMouseDown(click, "LeftButton")
    click.__script_OnMouseUp(click, "LeftButton")
    instanceGroup, raid, clock = false, true, 140
    click.__script_OnMouseDown(click, "LeftButton")
    click.__script_OnMouseUp(click, "LeftButton")
    check("ManaGo the call uses instance chat in an instance group, raid chat in a raid",
        #sent == 3 and sent[2][2] == "INSTANCE_CHAT" and sent[3][2] == "RAID")
    raid, party, clock = false, false, 160
    local printed = {}
    local undoPrint = mockGlobal("print", function(...) printed[#printed + 1] = table.concat({ ... }, " ") end)
    click.__script_OnMouseDown(click, "LeftButton")
    click.__script_OnMouseUp(click, "LeftButton")
    undoPrint()
    check("ManaGo without a group nothing is sent, the line only prints locally as a test", #sent == 3 and #printed == 1 and printed[1]:find("test", 1, true) ~= nil)
    party, clock, power = true, 200, 0.1
    click.__script_OnMouseDown(click, "LeftButton")
    click.__script_OnMouseUp(click, "LeftButton")
    check("ManaGo a click on a bubble below the alarm threshold says a dramatic line", sent[4] and sent[4][1] == name .. " has 10% mana - running dry!!")
    clock, power, protectedUnit = 210, 0.75, click.unit
    click.__script_OnMouseDown(click, "LeftButton")
    click.__script_OnMouseUp(click, "LeftButton")
    check("ManaGo a protected value never goes into the chat line and never claims a state", sent[5] and sent[5][1]:find(name, 1, true) ~= nil and sent[5][1]:find("%", 1, true) == nil)
    protectedUnit = nil
    local function line(p) return ns.ManaGoCallLine("Bob", p) end
    check("ManaGo the call line gets more dramatic with every step down",
        line(0.9) == "Bob has 90% mana - all good." and line(0.6) == "Bob has 60% mana - still fine."
        and line(0.5) == "Bob has 50% mana - still fine." and line(0.4) == "Bob has 40% mana - careful."
        and line(0.25) == "Bob has 25% mana - getting low!" and line(0.1) == "Bob has 10% mana - running dry!!"
        and line(0.05) == "Bob has only 5% mana - almost OOM!!!" and line(0) == "Bob is OOM!!!" and line(0.004) == "Bob is OOM!!!"
        and ns.ManaGoCallLine("Bob", SECRET, "en", "low", 1) == "Bob is getting low on mana!" and ns.ManaGoCallLine("Bob", SECRET, "en", "oom", 1) == "Bob is OOM!!!"
        and ns.ManaGoCallLine("Bob", 0.6, "en", "oom") == "Bob has 60% mana - still fine."
        and ns.ManaGoCallLine(SECRET, 0.6) == "Healer has 60% mana - still fine."
        and ns.ManaGoCallLine("Bob", 0.4, "de") == "Bob hat 40% Mana - Vorsicht." and ns.ManaGoCallLine("Bob", 0, "de") == "Bob ist OOM!!!"
        and ns.ManaGoCallLine(SECRET, nil, "de", nil, 1) == "Achtung, Team: Das Mana von Heiler verdient einen Blick." and ns.ManaGoCallLine("Bob", SECRET, "de", "oom", 1) == "Bob ist OOM!!!")
    -- The jokes: every pool line names the healer, formats cleanly in both languages, and is unique; a random pick never repeats.
    local pools, jokesOK, seen, total = ns.MANAGO_CALL_POOLS, true, {}, 0
    for key, pool in pairs(pools) do
        for n, entry in ipairs(pool) do
            for lang = 1, 2 do
                local text = entry[lang]
                total = total + 1
                local built = ns.ManaGoCallLine("Bob", SECRET, lang == 2 and "de" or "en", key == "watch" and nil or key, n)
                if seen[text] or text:find("%s", 1, true) == nil or built:find("Bob", 1, true) == nil or built:find("%", 1, true) then jokesOK = false end
                seen[text] = true
            end
        end
    end
    check("ManaGo every joke line names the healer, formats cleanly and none is used twice (" .. total .. " lines)", jokesOK and #pools.watch >= 10 and #pools.low >= 6 and #pools.oom >= 6)
    local last, repeats = nil, 0
    for _ = 1, 200 do
        local picked = ns.ManaGoCallLine("Bob", SECRET, "en")
        if picked == last then repeats = repeats + 1 end
        last = picked
    end
    check("ManaGo a click never repeats the line before it", repeats == 0)
    cfg.callLang = "de"
    clock = 300
    click.__script_OnMouseDown(click, "LeftButton")
    click.__script_OnMouseUp(click, "LeftButton")
    check("ManaGo the click line follows the Chat language setting", sent[6] and sent[6][1] == name .. " hat 75% Mana - alles gut.")
    cfg.callLang = "en"
    check("ManaGo Chat language defaults to English and repairs junk", ns.NormalizeManaGo({}).callLang == "en"
        and ns.NormalizeManaGo({ callLang = "fr" }).callLang == "en" and ns.NormalizeManaGo({ callLang = "de" }).callLang == "de")
    for _, undo in ipairs(undoChat) do undo() end
    _G.LE_PARTY_CATEGORY_INSTANCE = nil
    stops2 = 0
    ns.RefreshManaGo()

    -- Drag hidden mid-way: OnDragStop never comes, so the flag must reset.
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

    -- Zone: default dungeons and raids only; "everywhere" and the open settings window lift it.
    check("ManaGo zone defaults to instance", ns.NormalizeManaGo(nil).zone == "instance" and ns.NormalizeManaGo({ zone = "x" }).zone == "instance"
        and ns.NormalizeManaGo({ zone = "everywhere" }).zone == "everywhere" and ns.NormalizeManaGo({ enabled = true }).zone == "instance")
    zoneKind = "none"
    ns.RefreshManaGo()
    check("ManaGo zone instance: hidden in the open world", visible() == 0)
    zoneKind = "party"; ns.RefreshManaGo()
    check("ManaGo zone instance: shown in a dungeon", visible() >= 1)
    zoneKind = "raid"; ns.RefreshManaGo()
    check("ManaGo zone instance: shown in a raid", visible() >= 1)
    zoneKind = "pvp"; ns.RefreshManaGo()
    check("ManaGo zone instance: hidden in a battleground", visible() == 0)
    zoneKind = "none"
    cfg.zone = "everywhere"; ns.RefreshManaGo()
    check("ManaGo zone everywhere: shown in the open world", visible() >= 1)
    cfg.zone = "instance"; ns.RefreshManaGo()
    check("ManaGo zone instance: hidden again", visible() == 0)
    _G.ns_previewOpen = true
    ns.previewWanted = function() return _G.ns_previewOpen end
    ns.RefreshManaGo()
    check("ManaGo settings open bypass the zone", visible() >= 1)
    _G.ns_previewOpen = false
    ns.previewWanted = nil
    zoneKind = "party"
    cfg.enabled = false
    ns.RefreshManaGo()
    ns.CreateManaGoWidget = createWidget

    -- Options: checkboxes, buttons, sliders, the visibility and channel dropdowns, the scrolling sound menu.
    local createFrame, byCaption, boxes, buttons, sliders = _G.CreateFrame, {}, {}, {}, {}
    local undoFrames = mockGlobal("CreateFrame", function(kind, ...)
        local frame = createFrame(kind, ...)
        frame.kind = kind
        frame.SetText = function(self, caption) byCaption[caption] = self; self.caption = caption end
        frame.SetChecked = function(self, value) self.checked = value end
        frame.GetChecked = function() return true end
        if kind == "CheckButton" then boxes[#boxes + 1] = frame end
        if kind == "Button" then buttons[#buttons + 1] = frame end
        if kind == "Slider" then sliders[#sliders + 1] = frame end
        return frame
    end)
    cfg = TrisThreatDB.manaGo
    cfg.lights[1].x = 55
    cfg.placeholder.x = 77
    local picks, played, files = {}, {}, {}
    local undoMenu = mockGlobal("UIDropDownMenu_AddButton", function(info) picks[#picks + 1] = info end)
    local undoPlay = mockGlobal("PlaySound", function(id) played[#played + 1] = id end)
    local undoFile = mockGlobal("PlaySoundFile", function(file, channel) files[#files + 1] = { file, channel } end)
    local refreshOptions = ns.BuildManaGoOptions(Stub())
    undoMenu()
    check("ManaGo options hold four checkboxes (no Enable: that is the header toggle), five buttons (Reset, sound, Play, two Test) and two sliders",
        #boxes == 4 and #buttons == 5 and #sliders == 2 and byCaption["Reset ManaGo"] ~= nil and byCaption["Play"] ~= nil)
    check("ManaGo options rows fit the taller box", ns.ManaGoOptionsHeight >= 316)
    check("ManaGo options offer Always, In Combat and Out of Combat, then the five channels (the sound has its own menu)",
        #picks == 7 + #ns.MANAGO_CHANNELS and picks[1].text == "Always" and picks[2].text == "In Combat" and picks[3].text == "Out of Combat"
        and picks[6].text == "Master" and #ns.MANAGO_CHANNELS == 5 and picks[11].text == "English" and picks[12].text == "Deutsch")
    picks[2].func()
    check("ManaGo options In Combat stores the visibility", cfg.visibility == "combat")
    picks[1].func()
    check("ManaGo options Always stores the visibility", cfg.visibility == "always")
    picks[3].func()
    check("ManaGo options Out of Combat stores the visibility", cfg.visibility == "idle")
    picks[1].func()
    check("ManaGo options offer Dungeons and raids / Everywhere", picks[4].text == "Dungeons and raids" and picks[5].text == "Everywhere")
    picks[5].func()
    check("ManaGo options Everywhere stores the zone", cfg.zone == "everywhere")
    picks[4].func()
    check("ManaGo options Dungeons and raids stores the zone", cfg.zone == "instance")
    -- sound menu: scrolls, grouped Built-in / SharedMedia, picking stores the key and previews it
    local soundButton, playButton = buttons[2], byCaption["Play"]
    local menu
    local undoMenuUtil = mockGlobal("MenuUtil", { CreateContextMenu = function(owner, generator)
        menu = { owner = owner, items = {} }
        function menu.SetScrollMode(_, extent) menu.scroll = extent end
        function menu.CreateTitle(_, title) menu.items[#menu.items + 1] = { title = title } end
        function menu.CreateRadio(_, label, isSelected, set) menu.items[#menu.items + 1] = { text = label, selected = isSelected, set = set } end
        generator(owner, menu)
    end })
    cfg.warnSound = "none"
    refreshOptions()
    check("ManaGo options the sound button shows None by default", soundButton.caption == "None")
    soundButton.__script_OnClick(soundButton)
    check("ManaGo options sound menu: scrolling, Built-in title, None and the sounds, no SharedMedia group without the library",
        menu.owner == soundButton and type(menu.scroll) == "number" and menu.scroll > 0 and menu.items[1].title == "Built-in"
        and #menu.items == 1 + #ns.MANAGO_SOUNDS and menu.items[2].text == "None" and menu.items[3].text == "Raid warning")
    _G.MenuResponse = { Refresh = "refresh", Close = "close" }
    local response = menu.items[3].set()
    check("ManaGo options choosing a sound keeps the menu open (Refresh) so the next one can be tried", response == "refresh")
    _G.MenuResponse = nil
    check("ManaGo options choosing a sound stores its key, plays it once and shows it", cfg.warnSound == "kit:RAID_WARNING"
        and #played == 1 and played[1] == 8959 and soundButton.caption == "Raid warning"
        and menu.items[3].selected() == true and menu.items[2].selected() == false)
    menu.items[2].set()
    check("ManaGo options choosing None stores it and stays silent", cfg.warnSound == "none" and #played == 1 and soundButton.caption == "None")
    cfg.warnSound = "kit:MAP_PING"
    playButton.__script_OnClick(playButton)
    check("ManaGo options Play plays the current choice", #played == 2 and played[2] == 3175)
    local undoLib = mockGlobal("LibStub", function(name)
        if name ~= "LibSharedMedia-3.0" then return nil end
        return { List = function() return { "Alpha", "Beta" } end, Fetch = function(_, _, key) return key == "Alpha" and "alpha.ogg" or nil end }
    end)
    soundButton.__script_OnClick(soundButton)
    local n = #menu.items
    check("ManaGo options sound menu adds a SharedMedia group with the library's sounds", n == 1 + #ns.MANAGO_SOUNDS + 1 + 2
        and menu.items[n - 2].title == "SharedMedia" and menu.items[n - 1].text == "Alpha" and menu.items[n].text == "Beta")
    menu.items[n - 1].set()
    check("ManaGo options a shared sound stores its lsm: key, plays through PlaySoundFile and shows its name",
        cfg.warnSound == "lsm:Alpha" and #files == 1 and files[1][1] == "alpha.ogg" and files[1][2] == "Master" and #played == 2
        and soundButton.caption == "Alpha" and menu.items[n - 1].selected() == true)
    undoLib()
    refreshOptions()
    check("ManaGo options a vanished shared sound reads as None, plays nothing and keeps its key",
        soundButton.caption == "None" and cfg.warnSound == "lsm:Alpha" and ns.PlayManaGoSound(cfg.warnSound) == false and #files == 1)
    -- no modern menu: the old dropdown with the same entries; with neither nothing breaks
    undoMenuUtil()
    local infos, toggled = {}, 0
    local undoAdd = mockGlobal("UIDropDownMenu_AddButton", function(info) infos[#infos + 1] = info end)
    local undoToggle = mockGlobal("ToggleDropDownMenu", function() toggled = toggled + 1 end)
    soundButton.__script_OnClick(soundButton)
    check("ManaGo options without MenuUtil: the old dropdown lists the same entries", toggled == 1 and #infos == 1 + #ns.MANAGO_SOUNDS
        and infos[1].isTitle == true and infos[2].text == "None" and infos[3].text == "Raid warning")
    infos[3].func()
    check("ManaGo options the old dropdown picks a sound too", cfg.warnSound == "kit:RAID_WARNING" and played[#played] == 8959)
    undoToggle()
    undoAdd()
    check("ManaGo options without any menu API the sound button does nothing and raises nothing", pcall(soundButton.__script_OnClick, soundButton))
    cfg.warnSound = "none"
    undoPlay()
    undoFile()

    -- sliders: volume and threshold round to their steps and store; showing a value does not write it back
    sliders[1].__script_OnValueChanged(sliders[1], 47)
    check("ManaGo options the volume slider rounds to steps of 5 and stores", cfg.warnVolume == 45)
    cfg.warnVolume = 100
    sliders[2].__script_OnValueChanged(sliders[2], 42)
    check("ManaGo options the threshold slider rounds to steps of 5 and stores", cfg.alarmBelow == 40)
    sliders[2].__script_OnValueChanged(sliders[2], 3)
    check("ManaGo options the threshold slider stops at 5 %", cfg.alarmBelow == 5)
    sliders[2].__script_OnValueChanged(sliders[2], 99)
    check("ManaGo options the threshold slider stops at 60 %", cfg.alarmBelow == 60)
    cfg.alarmBelow = 30
    sliders[2].SetValue = function(self, value) self.__script_OnValueChanged(self, value + 7) end -- the game fires OnValueChanged from SetValue
    refreshOptions()
    check("ManaGo options showing the threshold does not write it back", cfg.alarmBelow == 30)
    cfg.alarmBelow = 25

    -- checkboxes (Auto, Lock, Speak, Text) and the Test buttons
    boxes[2].__script_OnClick(boxes[2])
    check("ManaGo options Lock toggles the lock", cfg.locked == true)
    boxes[1].GetChecked = function() return false end
    boxes[1].__script_OnClick(boxes[1])
    check("ManaGo options the auto healers checkbox stores auto", cfg.auto == false)
    boxes[1].GetChecked = function() return true end
    boxes[1].__script_OnClick(boxes[1])
    check("ManaGo options the auto healers checkbox switches back on", cfg.auto == true)
    boxes[3].__script_OnClick(boxes[3])
    check("ManaGo options the speech checkbox stores speakPull", cfg.speakPull == true)
    boxes[4].GetChecked = function() return false end
    boxes[4].__script_OnClick(boxes[4])
    check("ManaGo options the warning text checkbox stores pullText", cfg.pullText == false)
    boxes[4].GetChecked = function() return true end
    boxes[4].__script_OnClick(boxes[4])
    check("ManaGo options the warning text checkbox switches back on", cfg.pullText == true)
    cfg.speakPull = false
    local spoken = {}
    local undoVoice = mockGlobal("C_VoiceChat", { SpeakText = function(...) spoken[#spoken + 1] = { ... } end, GetTtsVoices = function() return {} end })
    buttons[4].__script_OnClick(buttons[4])
    check("ManaGo options the speech Test button speaks whatever the checkbox says", #spoken == 1)
    undoVoice()
    ns.MANAGO_WARNING.age = 99
    buttons[5].__script_OnClick(buttons[5])
    check("ManaGo options the text Test button shows the warning whatever the checkbox says", ns.MANAGO_WARNING.age == 0)
    byCaption["Reset ManaGo"].__script_OnClick(byCaption["Reset ManaGo"])
    check("ManaGo options Reset restores the defaults: no bubble, placeholder at the default position",
        #cfg.lights == 0 and cfg.pendingSelf == nil and cfg.placeholder.x == 0 and cfg.placeholder.y == 100 and cfg.placeholder.who == nil)
    refreshOptions()
    undoFrames()
    cfg.enabled, cfg.locked = false, false
    ns.RefreshManaGo()

    TrisThreatDB.manaGo = ns.NormalizeManaGo(nil)
    for _, undo in ipairs(restore) do undo() end
end

-- Arrows geometry, from the anchors the code really sets (y grows downwards here; WoW offsets are y-up).
-- The arrows frame and its regions record SetPoint/SetSize; rectOf() resolves them.
do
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
        local l, r, t, b, cy
        local w, h = frame.size and frame.size[1], frame.size and frame.size[2]
        for point, p in pairs(frame.pts) do
            local rel = rects[p[1]]
            if not rel then error("FAIL anchor to an unknown frame") end
            local x = (p[2]:find("LEFT") and rel.l or p[2]:find("RIGHT") and rel.r or (rel.l + rel.r) / 2) + p[3]
            local y = (p[2]:find("TOP") and rel.t or p[2]:find("BOTTOM") and rel.b or (rel.t + rel.b) / 2) - p[4]
            if point:find("LEFT") then l = x elseif point:find("RIGHT") then r = x end
            if point:find("TOP") then t = y elseif point:find("BOTTOM") then b = y else cy = cy or y end
        end
        if not t and not b and cy and h then t, b = cy - h / 2, cy + h / 2 end -- a LEFT/RIGHT anchor centers vertically
        if l and not r and w then r = l + w elseif r and not l and w then l = r - w end
        if t and not b and h then b = t + h elseif b and not t and h then t = b - h end
        if not (l and r and t and b) then error("FAIL frame is not fully anchored") end
        return { l = l, t = t, r = r, b = b }
    end
    local count = 0
    local function q(name, condition, detail) -- quiet check: many geometry assertions, one PASS line at the end
        if not condition then error("FAIL " .. name .. (detail and (" " .. detail) or "")) end
        count = count + 1
    end
    rects[bar] = BAR
    local parts = { uf = uf, bar = bar }

    -- Arrows: a chevron left and right of the bar, anchored to the bar only (no threat element involved).
    returns.SetTexCoord = function(self, ...) rawset(self, "__uv", { ... }) end
    local arrows = track(ns.CreateArrows())
    returns.SetTexCoord = nil
    track(arrows.left)
    track(arrows.right)
    arrows.SetParent = function(self, parent) self.parent = parent end
    arrows.SetFrameLevel = function(self, level) self.level = level end
    arrows.Hide = function(self) self.hidden = true end
    arrows.Show = function(self) self.hidden = false end
    for _, region in ipairs({ arrows.left, arrows.right }) do
        region.SetVertexColor = function(self, ...) self.tint = { ... } end
    end
    local oldLevel = bar.GetFrameLevel
    bar.GetFrameLevel = function() return 5 end
    local function arrowRects()
        ns.PlaceArrows(arrows, parts)
        rects[arrows] = rectOf(arrows)
        return rectOf(arrows.left), rectOf(arrows.right)
    end
    local al, ar = arrowRects()
    q("arrows frame covers exactly the health bar", rects[arrows].l == BAR.l and rects[arrows].r == BAR.r
        and rects[arrows].t == BAR.t and rects[arrows].b == BAR.b)
    q("default arrows are 20 px squares", al.r - al.l == 20 and al.b - al.t == 20 and ar.r - ar.l == 20 and ar.b - ar.t == 20)
    q("default gap 4: left arrow ends 4 px before the bar, right one starts 4 px after", al.r == BAR.l - 4 and ar.l == BAR.r + 4)
    q("default arrows are centered on the bar's height", al.t + 10 == (BAR.t + BAR.b) / 2 and ar.t == al.t)
    q("the right arrow is mirrored, the left one is not", arrows.right.__uv ~= nil and arrows.right.__uv[1] == 1
        and arrows.right.__uv[2] == 0 and rawget(arrows.left, "__uv") == nil)
    q("arrows take the saved color, fully opaque", arrows.left.tint[1] == 0.2 and arrows.left.tint[2] == 0.85
        and arrows.left.tint[3] == 1 and arrows.left.tint[4] == 1 and arrows.right.tint[2] == 0.85)
    TrisThreatDB.targetArrowGap = 9
    ns.PlaceArrows(arrows, parts, "target")
    q("the target's arrows use their own look: gold, own distance", arrows.left.tint[1] == 1 and arrows.left.tint[2] == 0.82
        and arrows.left.tint[3] == 0 and rectOf(arrows.left).r == BAR.l - 9)
    TrisThreatDB.targetArrowGap = 4
    ns.PlaceArrows(arrows, parts)
    q("arrows sit on the nameplate, one level above the health bar", arrows.parent == uf and arrows.level == 6)
    TrisThreatDB.arrowScale, TrisThreatDB.arrowGap, TrisThreatDB.arrowY = 2, 10, 5
    al, ar = arrowRects()
    q("Size 2.0 draws 40 px arrows", al.r - al.l == 40 and ar.r - ar.l == 40 and al.b - al.t == 40)
    q("Distance 10 moves them out symmetrically", al.r == BAR.l - 10 and ar.l == BAR.r + 10)
    q("Y offset +5 moves them up 5 px", al.t + 20 == (BAR.t + BAR.b) / 2 - 5 and ar.t == al.t)
    TrisThreatDB.arrowScale, TrisThreatDB.arrowGap, TrisThreatDB.arrowY = 0.5, -10, -20
    al, ar = arrowRects()
    q("Size 0.5 draws 10 px arrows", al.r - al.l == 10)
    q("Distance -10 puts them over the bar's ends", al.r == BAR.l + 10 and ar.l == BAR.r - 10)
    q("Y offset -20 moves them down", al.t + 5 == (BAR.t + BAR.b) / 2 + 20)
    TrisThreatDB.arrowScale, TrisThreatDB.arrowGap, TrisThreatDB.arrowY = 1, 4, 0
    TrisThreatDB.arrowLeftX, TrisThreatDB.arrowRightX = -12, 30
    al, ar = arrowRects()
    q("Left/Right arrow offsets move each arrow sideways on its own (negative = left)", al.r == BAR.l - 4 - 12 and ar.l == BAR.r + 4 + 30)
    TrisThreatDB.arrowLeftX, TrisThreatDB.arrowRightX = 0, 0
    TrisThreatDB.arrowColor = { 0.1, 0.2, 0.3 }
    arrowRects()
    q("a new arrow color is applied on the next placement", arrows.right.tint[1] == 0.1 and arrows.right.tint[3] == 0.3)
    BAR.r = 260
    TrisThreatDB.arrowGap = 4
    al, ar = arrowRects()
    q("a wider bar: the arrows follow its edges", al.r == BAR.l - 4 and ar.l == 264)
    BAR.r = 190
    -- no threat element or other input is needed, and a bar with no readable frame level still works
    bar.GetFrameLevel = function() return nil end
    arrowRects()
    q("an unreadable bar level falls back to the plate's level + 1", arrows.level == 2)
    bar.GetFrameLevel = oldLevel

    -- Neighbors beside the bar push the arrows outward (screen rects: GetRect = left, bottom, width, height).
    local function neighbor(l, b, w, h, shown)
        return { IsVisible = function() return shown ~= false end, GetRect = function() return l, b, w, h end,
            GetEffectiveScale = function() return 1 end }
    end
    local children = {}
    local saved = { bar.GetRect, bar.GetEffectiveScale, uf.GetChildren, arrows.GetEffectiveScale }
    bar.GetRect = function() return BAR.l, 0, BAR.r - BAR.l, 20 end -- real screen rects are bottom-up
    bar.GetEffectiveScale = function() return 1 end
    arrows.GetEffectiveScale = function() return 1 end
    uf.GetChildren = function() return table.unpack(children) end
    TrisThreatDB.arrowGap, TrisThreatDB.arrowScale, TrisThreatDB.arrowY = 4, 1, 0
    children = { neighbor(-20, 2, 16, 16), neighbor(194, 2, 24, 16), neighbor(194, 40, 24, 16), neighbor(-60, 2, 16, 16, false),
        neighbor(40, -30, 100, 14) }
    al, ar = arrowRects()
    q("a visible icon left of the bar pushes the left arrow past it", al.r == BAR.l - 20 - 4)
    q("a visible badge right of the bar pushes the right arrow past it", ar.l == BAR.r + 28 + 4)
    q("frames above the bar, hidden ones and ones under the bar are ignored (the right arrow only sees the badge)",
        ar.l == 222)
    children = {}
    al, ar = arrowRects()
    q("with no neighbors the arrows return to the bar's edges", al.r == BAR.l - 4 and ar.l == BAR.r + 4)
    bar.GetRect, bar.GetEffectiveScale, uf.GetChildren, arrows.GetEffectiveScale = table.unpack(saved, 1, 4)
    ns.DetachArrows(arrows)
    q("detaching hides the arrows, drops their anchors and parents them to UIParent", arrows.hidden == true
        and next(arrows.pts) == nil and arrows.parent == UIParent)
    TrisThreatDB = ns.NormalizeDB({})
    realPrint("PASS arrows geometry: " .. count .. " anchor and neighbor checks")
end

-- Strip number: shadowed, so it stays readable on the bar.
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
-- Record every frame the options window builds, with the text of its label, so the Threat list section can be driven.
local built = {}
local plainCreateFrame, plainCreateFontString = _G.CreateFrame, returns.CreateFontString
_G.CreateFrame = function(_, _, _, template)
    local f = Stub()
    rawset(f, "__template", template)
    f.SetText = function(self, text) rawset(self, "__text", text) end
    f.SetChecked = function(self, value) rawset(self, "__checked", value) end
    built[#built + 1] = f
    return f
end
returns.CreateFontString = function()
    local fs = Stub()
    fs.SetText = function(self, text) rawset(self, "__text", text) end
    fs.SetTextColor = function(self, r, g, b) rawset(self, "__rgb", { r, g, b }) end
    return fs
end
-- Hover help: every control records its OnEnter hook (the stub drops HookScript otherwise), so the tooltip test can enter it.
returns.HookScript = function(self, name, fn) rawset(self, "__hook_" .. name, fn) end
ns.ToggleOptions()
_G.CreateFrame, returns.CreateFontString = plainCreateFrame, plainCreateFontString
check("options window builds and opens", calls.Show ~= nil)

-- Tooltips: every control of the window (checkboxes, sliders, dropdowns, buttons) shows a title and one short tip, and
-- every tip line (also the ManaGo capsules) has a German text.
do
    local COUNTED = { UICheckButtonTemplate = true, OptionsSliderTemplate = true, UIDropDownMenuTemplate = true,
        UIPanelButtonTemplate = true }
    local function nameOf(f)
        local l = f.label or f.title or f.caption
        return (l and rawget(l, "__text")) or rawget(f, "__text") or rawget(f, "__template")
    end
    local seen, missing, bad, lines = 0, {}, {}, {}
    for _, f in ipairs(built) do
        if COUNTED[rawget(f, "__template")] then
            local enter = rawget(f, "__hook_OnEnter")
            if not enter then missing[#missing + 1] = tostring(nameOf(f))
            else
                seen = seen + 1
                tooltip.title, tooltip.lines = nil, {}
                enter(f)
                local line = tooltip.lines[1]
                local periods = type(line) == "string" and select(2, line:gsub("%.", "")) or 0
                if type(tooltip.title) ~= "string" or tooltip.title == "" or type(line) ~= "string" or line == ""
                    or #line > 120 or periods > 2 or #tooltip.lines > 2 then
                    bad[#bad + 1] = tostring(nameOf(f)) .. " (" .. tostring(line) .. ")"
                else
                    lines[#lines + 1] = line
                end
            end
        end
    end
    check("every control in the options window has a tooltip", #missing == 0 and seen >= 40, table.concat(missing, ", "))
    check("each tooltip is a title plus one short line (max 120 characters, two sentences)", #bad == 0, table.concat(bad, "; "))

    local de = { L = setmetatable({}, { __index = function(_, key) return key end }) }
    local realLocale = _G.GetLocale
    _G.GetLocale = function() return "deDE" end
    MODULES[2]("TrisThreat", de) -- Locales/deDE.lua (the second file in the .toc)
    _G.GetLocale = realLocale
    check("the German locale loads from the second module", rawget(de.L, "Click: open settings") ~= nil)
    local untranslated = {}
    for _, line in ipairs(lines) do
        if rawget(de.L, line) == nil then untranslated[#untranslated + 1] = line end
    end
    for _, text in ipairs(capsuleTips) do
        if rawget(de.L, text) == nil then untranslated[#untranslated + 1] = text end
    end
    check("every tooltip line has a German text", #untranslated == 0, table.concat(untranslated, " | "))
end
check("Threat Bar opens first; a saved openSection from an older version is dropped by NormalizeDB",
    ns.OpenSection() == "threatBar" and ns.NormalizeDB({ openSection = "manaGo" }).openSection == nil)

-- Section header toggles: Threat Bar, Threat list and ManaGo each switch on and off from their header.
do
    local frameOptions = built[1]
    local function secOf(key)
        for _, sec in ipairs(ns.optionSections) do if sec.key == key then return sec end end
        error("no section " .. key)
    end
    local function titleColorOf(sec) return rawget(sec.titleText, "__rgb") end
    local function clickToggle(sec, checked)
        sec.toggle.GetChecked = function() return checked end
        rawget(sec.toggle, "__script_OnClick")(sec.toggle)
    end
    local db = TrisThreatDB
    local features = {
        { key = "threatBar", get = function() return db.enabled end, set = function(v) db.enabled = v end },
        { key = "threatList", get = function() return db.threatList.enabled end, set = function(v) db.threatList.enabled = v end },
        { key = "manaGo", get = function() return db.manaGo.enabled end, set = function(v) db.manaGo.enabled = v end },
    }
    for _, f in ipairs(features) do
        local sec = secOf(f.key)
        check("header toggle exists for " .. f.key, sec.toggle ~= nil and rawget(sec.toggle, "__script_OnClick") ~= nil and sec.titleText ~= nil)
    end
    check("General has no header toggle", secOf("general").toggle == nil)

    -- Old duplicates are gone: no checkbox is labelled with them any more.
    local function labelled(text)
        for _, f in ipairs(built) do
            local l = rawget(f, "__template") == "UICheckButtonTemplate" and (f.label or f.title)
            if l and rawget(l, "__text") == text then return true end
        end
        return false
    end
    check("no 'Show threat bar', 'Show threat list' or 'Enable ManaGo' checkbox in the sections",
        not labelled("Show threat bar") and not labelled("Show threat list") and not labelled("Enable ManaGo"))

    -- Clicking a toggle writes its key, calls the refreshes, greys the title and leaves the open section alone.
    local refreshed = { list = 0, mana = 0, layout = 0 }
    local realList, realMana, realLayout = ns.RefreshThreatList, ns.RefreshManaGo, ns.ApplyLayout
    ns.RefreshThreatList = function(...) refreshed.list = refreshed.list + 1; return realList(...) end
    ns.RefreshManaGo = function(...) refreshed.mana = refreshed.mana + 1; return realMana(...) end
    ns.ApplyLayout = function(...) refreshed.layout = refreshed.layout + 1; return realLayout(...) end
    ns.RefreshOptions()
    check("window starts with Threat Bar expanded and the preview wanted", ns.OpenSection() == "threatBar" and ns.nameplatePreviewWanted())
    local original = {}
    for _, f in ipairs(features) do original[f.key] = f.get() end
    for _, f in ipairs(features) do
        local sec = secOf(f.key)
        f.set(true)
        ns.RefreshOptions()
        check(f.key .. " toggle shows on from outside", rawget(sec.toggle, "__checked") == true and titleColorOf(sec)[1] == 1)
        f.set(false)
        ns.RefreshOptions()
        check(f.key .. " toggle shows off from outside, title greyed", rawget(sec.toggle, "__checked") == false and titleColorOf(sec)[1] == 0.5)
        local before = { list = refreshed.list, mana = refreshed.mana, layout = refreshed.layout }
        clickToggle(sec, true)
        check(f.key .. " toggle writes on", f.get() == true)
        check(f.key .. " toggle on: refreshed and title back", titleColorOf(sec)[1] == 1 and rawget(sec.toggle, "__checked") == true)
        if f.key == "threatBar" then check("Threat Bar toggle re-applies the layout", refreshed.layout > before.layout) end
        if f.key == "threatList" then check("Threat list toggle refreshes the list", refreshed.list > before.list) end
        if f.key == "manaGo" then check("ManaGo toggle refreshes ManaGo", refreshed.mana > before.mana) end
        check(f.key .. " toggle does not change the open section", ns.OpenSection() == "threatBar" and ns.nameplatePreviewWanted())
        clickToggle(sec, false)
        check(f.key .. " toggle writes off", f.get() == false and titleColorOf(sec)[1] == 0.5)
        check(f.key .. " toggle off keeps the preview and the open section", ns.OpenSection() == "threatBar" and ns.nameplatePreviewWanted()
            and ns.ShowPreview() ~= nil)
    end
    ns.RefreshThreatList, ns.RefreshManaGo, ns.ApplyLayout = realList, realMana, realLayout

    -- A header click still opens and closes; opening another section closes Threat Bar (and the preview with it).
    local headerList, headerMana = secOf("threatList").header, secOf("manaGo").header
    rawget(headerList, "__script_OnClick")(headerList)
    check("clicking the Threat list header opens it and closes Threat Bar", ns.OpenSection() == "threatList" and not ns.nameplatePreviewWanted())
    rawget(headerList, "__script_OnClick")(headerList)
    check("clicking it again collapses everything", ns.OpenSection() == false)
    rawget(headerMana, "__script_OnClick")(headerMana)
    check("clicking the ManaGo header opens ManaGo", ns.OpenSection() == "manaGo")
    clickToggle(secOf("manaGo"), true)
    check("the ManaGo toggle leaves ManaGo open", ns.OpenSection() == "manaGo" and db.manaGo.enabled == true)
    clickToggle(secOf("manaGo"), false)
    -- Opening the window again starts on Threat Bar, whatever was open before.
    rawget(frameOptions, "__script_OnShow")()
    check("reopening the window starts with Threat Bar expanded", ns.OpenSection() == "threatBar" and ns.nameplatePreviewWanted()
        and secOf("threatBar").shown == secOf("threatBar").height and secOf("manaGo").shown == 0 and secOf("threatList").shown == 0)
    check("the open section is not saved", TrisThreatDB.openSection == nil)
    for _, f in ipairs(features) do f.set(original[f.key]) end
    ns.RefreshOptions()
end

-- Threat list section of the main window: where, mode, visibility, lock, test mode, appearance button.
do
    local tl = TrisThreatDB.threatList
    local function widget(template, text) -- the last one built with that label (the Threat list section comes last)
        for i = #built, 1, -1 do
            local f = built[i]
            local l = rawget(f, "__template") == template and (f.label or f.title)
            if l and rawget(l, "__text") == text then return f end
            if template == "UIPanelButtonTemplate" and rawget(f, "__template") == template and rawget(f, "__text") == text then return f end
        end
        error("no " .. template .. " " .. text)
    end
    local function chooseLast(text)
        for i = #menuInfos, 1, -1 do
            if menuInfos[i].text == text then menuInfos[i].func(); return true end
        end
        error("no menu entry " .. text)
    end
    local function click(box, checked)
        box.GetChecked = function() return checked end
        rawget(box, "__script_OnClick")(box)
    end
    local lock, test = widget("UICheckButtonTemplate", "Lock position"), widget("UICheckButtonTemplate", "Test mode")
    local showIn, mode, visibility = widget("UIDropDownMenuTemplate", "Show in"), widget("UIDropDownMenuTemplate", "Mode"),
        widget("UIDropDownMenuTemplate", "Visibility")
    local appearance = widget("UIPanelButtonTemplate", "Appearance…")
    check("Threat list section: Show in, Mode, Visibility, Lock position, Test mode, Appearance...",
        lock and test and showIn and mode and visibility and appearance and tl.zone == "everywhere")
    chooseLast("Group only")
    check("Show in > Group only writes threatList.zone", tl.zone == "group")
    chooseLast("Dungeons and raids")
    check("Show in > Dungeons and raids", tl.zone == "instance")
    chooseLast("Everywhere")
    check("Show in > Everywhere", tl.zone == "everywhere")
    chooseLast("In Combat")
    check("Visibility > In Combat writes threatList.visibility", tl.visibility == "combat")
    chooseLast("Hidden")
    check("Visibility > Hidden", tl.visibility == "hidden")
    chooseLast("Always")
    check("Visibility > Always", tl.visibility == "always")
    chooseLast("Interactive")
    check("Mode > Interactive writes threatList.mode", tl.mode == "interactive")
    chooseLast("Sorted")
    check("Mode > Sorted", tl.mode == "sorted")
    click(lock, true)
    check("Lock position writes threatList.locked", tl.locked == true)
    click(lock, false)
    check("Lock position off again", tl.locked == false)
    click(test, true)
    check("Test mode starts the demo list", ns.ThreatListTesting() == true)
    click(test, false)
    check("Test mode off again", ns.ThreatListTesting() == false)
    -- In combat the mode cannot change and the test mode cannot start.
    local setEnabled = function(self, value) rawset(self, "__enabled", value) end
    test.SetEnabled = setEnabled
    _G.InCombatLockdown = function() return true end
    ns.RefreshOptions()
    check("in combat: the Mode dropdown and the Test mode checkbox are disabled", rawget(mode, "__ddEnabled") == false
        and rawget(test, "__enabled") == false)
    chooseLast("Interactive")
    check("in combat: choosing a mode changes nothing", tl.mode == "sorted")
    click(test, true)
    check("in combat: test mode does not start", ns.ThreatListTesting() == false)
    _G.InCombatLockdown = function() return false end
    ns.RefreshOptions()
    check("out of combat: both are enabled again", rawget(mode, "__ddEnabled") == true and rawget(test, "__enabled") == true)
    rawget(appearance, "__script_OnClick")(appearance)
    check("Appearance... opens the list's options dialog", ns.threatListOptions ~= nil and ns.threatListOptions.controls.style ~= nil
        and ns.threatListOptions.controls.mode == nil)
    do -- the dialog's controls that need a word have a tooltip
        local dialog = ns.threatListOptions
        local hooked = rawget(dialog.spec, "__hook_OnEnter") and rawget(dialog.classColor, "__hook_OnEnter")
            and rawget(dialog.revert, "__hook_OnEnter")
            and rawget(dialog.controls.numbers.widget, "__hook_OnEnter") and rawget(dialog.controls.transparency.widget, "__hook_OnEnter")
            and rawget(dialog.controls.background.widget, "__hook_OnEnter")
        check("Appearance dialog: icon, color, revert, numbers, transparency and background have tooltips", hooked ~= nil and hooked)
        check("Appearance dialog no longer has a reset button", dialog.reset == nil)
    end
    do -- Reset position lives in the Threat list section and moves only the list window
        local reset = widget("UIPanelButtonTemplate", "Reset position")
        tooltip.title, tooltip.lines = nil, {}
        rawget(reset, "__hook_OnEnter")(reset)
        check("Reset position button has the list tooltip", tooltip.title == "Reset position"
            and tooltip.lines[1] == "Moves the list back to its default place.")
        tl.point, tl.x, tl.y, tl.width = "TOPLEFT", 10, -10, 333
        rawget(reset, "__script_OnClick")(reset)
        check("Reset position resets the list position only", tl.point == "CENTER" and tl.x == 350 and tl.y == -100
            and tl.width == 333)
    end
    tl.enabled = false
    ns.RefreshThreatList()
end

-- Indicators group of the Threat Bar section: nested accordions. Level 1: My target / Safe enemy (header + master
-- switch); level 2: their indicators (header + own switch, settings below when open). One open per level.
do
    local groups = ns.optionIndicators
    local function secOf(key)
        for _, sec in ipairs(ns.optionSections) do if sec.key == key then return sec end end
    end
    local function click(box, checked)
        box.GetChecked = function() return checked end
        rawget(box, "__script_OnClick")(box)
    end
    local function press(button) rawget(button, "__script_OnClick")(button) end
    -- first = the earliest slider of that name (the target's, built first), else the latest (the safe enemy's)
    local function slider(text, first)
        local from, to, step = #built, 1, -1
        if first then from, to, step = 1, #built, 1 end
        for i = from, to, step do
            local f = built[i]
            if rawget(f, "__template") == "OptionsSliderTemplate" and f.title and rawget(f.title, "__text") == text then return f end
        end
        error("no slider " .. text)
    end
    local function drag(text, value, first)
        local s = slider(text, first)
        rawget(s, "__script_OnValueChanged")(s, value)
    end
    local target, safe = groups.target, groups.safe
    local tArrows, tScale = target.leaves[1], target.leaves[2]
    local arrows = safe.leaves[1]
    local function caption(h) return rawget(h.caption, "__text") end
    local function shown(f) return rawget(f, "__shown") end
    check("Indicators: groups My target and Safe enemy with their indicators", groups[1] == "target" and groups[2] == "safe"
        and #target.leaves == 2 and #safe.leaves == 1 and caption(target.header) == "My target" and caption(safe.header) == "Safe enemy"
        and tArrows.key == "arrows" and tScale.key == "scale" and arrows.key == "arrows"
        and caption(arrows.header) == "Arrows" and caption(tScale.header) == "Scale")
    check("Safe enemy has a fixed color row (the safe color) instead of a Glow or Scale indicator", safe.row ~= nil
        and safe.row.rowHeight == 28 and target.row == nil)
    local sec = secOf("threatBar")
    local base = sec.height
    check("everything starts collapsed", ns.OpenIndicator() == nil and shown(arrows.header) == false and shown(tArrows.header) == false
        and shown(safe.row) == false and shown(arrows.sub) == false and rawget(safe.header.arrow, "__text") == "+")
    press(safe.header)
    check("opening Safe enemy shows the color row and its Arrows indicator, none open, the section grows by both",
        ns.OpenIndicator() == "safe" and shown(safe.row) == true and shown(arrows.header) == true and shown(tArrows.header) == false
        and shown(arrows.sub) == false and sec.height == base + 26 + safe.row.rowHeight and sec.shown == sec.height
        and rawget(safe.header.arrow, "__text") == "-")
    press(arrows.header)
    check("opening Arrows shows its settings and grows by their height", ns.OpenIndicator() == "safe/arrows"
        and shown(arrows.sub) == true and sec.height == base + 26 + safe.row.rowHeight + arrows.subHeight
        and rawget(arrows.header.arrow, "__text") == "-")
    press(target.header)
    check("opening My target closes Safe enemy and lists its two indicators", ns.OpenIndicator() == "target"
        and shown(arrows.header) == false and shown(safe.row) == false and shown(arrows.sub) == false and shown(tArrows.header) == true
        and shown(tScale.header) == true and sec.height == base + 2 * 26)
    press(tScale.header)
    check("the target's Scale shows its size setting", ns.OpenIndicator() == "target/scale" and shown(tScale.sub) == true
        and sec.height == base + 2 * 26 + tScale.subHeight)
    press(target.header)
    check("pressing the group again collapses everything: the section is back to its base height", ns.OpenIndicator() == nil
        and shown(tScale.header) == false and shown(tScale.sub) == false and sec.height == base)
    press(safe.header)
    check("reopening a group remembers its open indicator", ns.OpenIndicator() == "safe/arrows")
    press(safe.header)

    -- Header checkboxes write the keys (they work while collapsed).
    click(arrows.header.check, true)
    check("Safe enemy > Arrows checkbox writes arrows", TrisThreatDB.arrows == true)
    click(safe.header.check, false)
    check("Safe enemy master switch writes safeMark", TrisThreatDB.safeMark == false)
    click(safe.header.check, true)
    click(target.header.check, true)
    check("My target master switch writes targetMark", TrisThreatDB.targetMark == true)
    click(target.header.check, false)
    click(tArrows.header.check, false)
    click(tScale.header.check, false)
    check("My target > Arrows / Scale checkboxes write targetArrows / targetScaleUp", TrisThreatDB.targetArrows == false
        and TrisThreatDB.targetScaleUp == false)
    click(tArrows.header.check, true)
    click(tScale.header.check, true)
    check("target switches on again", TrisThreatDB.targetArrows == true and TrisThreatDB.targetScaleUp == true)

    drag("Target size", 1.7)
    check("My target > Scale > Target size slider writes targetScale", math.abs(TrisThreatDB.targetScale - 1.7) < 1e-9)
    TrisThreatDB.targetScale = 1.3
    -- The preview plate is drawn at the size of the open Scale indicator, and at normal size otherwise.
    do
        local mu, seen = ns.mock.uf, nil
        local realSetScale = rawget(mu, "SetScale")
        mu.SetScale = function(_, v) seen = v end
        local before = ns.OpenIndicator()
        if not (ns.OpenIndicator() or ""):find("^target") then press(target.header) end
        if ns.OpenIndicator() ~= "target/scale" then press(tScale.header) end
        check("opening My target > Scale draws the preview plate at the target size", ns.OpenIndicator() == "target/scale" and seen == 1.3, tostring(seen))
        drag("Target size", 1.7)
        check("the Target size slider resizes the preview", math.abs(seen - 1.7) < 1e-9, tostring(seen))
        TrisThreatDB.targetScale = 1.3
        press(tScale.header)
        check("closing the Scale indicator puts the preview back to normal size", seen == 1)
        mu.SetScale = realSetScale
        if not (before or ""):find("^target") then press(target.header) end -- close it again
        if (before or ""):find("^safe") then press(safe.header) end
    end
    -- Sliders write their keys (Arrows: size, distance, Y offset; the target has its own set).
    drag("Arrow size", 1.5)
    drag("Distance", 12)
    drag("Y offset", -3)
    drag("Left arrow", -5)
    drag("Right arrow", 25)
    check("Safe enemy arrow sliders write arrowScale / arrowGap / arrowY / arrowLeftX / arrowRightX",
        math.abs(TrisThreatDB.arrowScale - 1.5) < 1e-9 and TrisThreatDB.arrowGap == 12 and TrisThreatDB.arrowY == -3
        and TrisThreatDB.arrowLeftX == -5 and TrisThreatDB.arrowRightX == 25)
    drag("Arrow size", 1.2, true)
    drag("Distance", 7, true)
    drag("Y offset", 2, true)
    check("My target arrow sliders write targetArrowScale / targetArrowGap / targetArrowY, the safe ones stay",
        math.abs(TrisThreatDB.targetArrowScale - 1.2) < 1e-9 and TrisThreatDB.targetArrowGap == 7 and TrisThreatDB.targetArrowY == 2
        and TrisThreatDB.arrowGap == 12)
    -- Each arrow slider, dragged across its whole range, changes only its own key (both groups).
    do
        local keys = { "Scale", "Gap", "Y", "LeftX", "RightX" }
        local sliders = { { "Arrow size", "Scale", 0.5, 2, 1.5 }, { "Distance", "Gap", -10, 30, 7 }, { "Y offset", "Y", -20, 20, 3 },
            { "Left arrow", "LeftX", -80, 30, -20 }, { "Right arrow", "RightX", -30, 80, 20 } }
        local ok, bad = true, nil
        for _, first in ipairs({ false, true }) do
            local p = first and "targetArrow" or "arrow"
            for _, sl in ipairs(sliders) do
                for _, v in ipairs({ sl[3], sl[4], sl[5] }) do
                    local before = {}
                    for _, k in ipairs(keys) do before[k] = TrisThreatDB[p .. k] end
                    drag(sl[1], v, first)
                    for _, k in ipairs(keys) do
                        local want = k == sl[2] and v or before[k]
                        if math.abs(TrisThreatDB[p .. k] - want) > 1e-9 then ok, bad = false, p .. k .. " after " .. sl[1] .. "=" .. v end
                    end
                end
            end
        end
        check("dragging any arrow slider across its range moves no other slider's value" .. (bad and (" (" .. bad .. ")") or ""), ok)
    end
    -- Every slider shows its stored value after a refresh, and the saved values survive normalizing.
    TrisThreatDB.arrowScale, TrisThreatDB.arrowGap, TrisThreatDB.arrowY = 1, 4, 0
    TrisThreatDB.arrowLeftX, TrisThreatDB.arrowRightX = 0, 0
    TrisThreatDB.targetArrowLeftX, TrisThreatDB.targetArrowRightX = 0, 0
    TrisThreatDB.targetArrowScale, TrisThreatDB.targetArrowGap, TrisThreatDB.targetArrowY = 1, 4, 0
    ns.RefreshOptions()
    check("a refresh runs every indicator control without error", true)

    -- Color buttons open the color picker and store the pick.
    local function colorButton(caption, first)
        local from, to, step = #built, 1, -1
        if first then from, to, step = 1, #built, 1 end
        for i = from, to, step do
            local f = built[i]
            if rawget(f, "__template") == "UIPanelButtonTemplate" and f.caption and rawget(f.caption, "__text") == caption then return f end
        end
        error("no color button " .. caption)
    end
    local picked
    local realPicker = _G.ColorPickerFrame
    _G.ColorPickerFrame = { SetupColorPickerAndShow = function(_, info) picked = info end, GetColorRGB = function() return 0.1, 0.2, 0.3 end }
    press(colorButton("Arrow color"))
    check("Arrow color opens the picker on the current arrow color", picked.r == TrisThreatDB.arrowColor[1]
        and picked.g == TrisThreatDB.arrowColor[2] and picked.b == TrisThreatDB.arrowColor[3])
    picked.swatchFunc()
    check("picking an arrow color stores arrowColor", TrisThreatDB.arrowColor[1] == 0.1 and TrisThreatDB.arrowColor[3] == 0.3
        and ns.GetArrowColor()[2] == 0.2)
    picked.cancelFunc({ r = 0.2, g = 0.85, b = 1 })
    check("cancelling the picker restores the arrow color", TrisThreatDB.arrowColor[1] == 0.2 and TrisThreatDB.arrowColor[2] == 0.85)
    press(colorButton("Arrow color", true))
    check("the target's color button opens on the target's gold", picked.r == 1 and picked.g == 0.82 and picked.b == 0)
    picked.swatchFunc()
    check("picking stores targetArrowColor only", TrisThreatDB.targetArrowColor[1] == 0.1 and ns.GetArrowColor("target")[3] == 0.3
        and TrisThreatDB.arrowColor[1] == 0.2)
    picked.cancelFunc({ r = 1, g = 0.82, b = 0 })
    check("cancelling restores the target's color", TrisThreatDB.targetArrowColor[2] == 0.82)
    press(colorButton("Safe color"))
    check("Safe color opens the picker on the current safe color (blue-violet)", picked.r == 0.4 and picked.g == 0.32 and picked.b == 0.82)
    picked.swatchFunc()
    check("picking a safe color stores safeColor, not the arrow color", TrisThreatDB.safeColor[1] == 0.1
        and TrisThreatDB.safeColor[3] == 0.3 and TrisThreatDB.arrowColor[1] == 0.2)
    picked.cancelFunc({ 0.4, 0.32, 0.82 })
    check("cancelling restores the safe color", TrisThreatDB.safeColor[1] == 0.4 and TrisThreatDB.safeColor[3] == 0.82)
    _G.ColorPickerFrame = realPicker

    -- The preview in the options window shows the arrows exactly while Arrows is on, and the safe color on the mock bar
    -- while the Safe enemy switch is on (not while My target is open).
    TrisThreatDB.arrows = true
    ns.RefreshMock()
    local m = ns.mock
    local barSet
    m.bar.SetStatusBarColor = function(_, r, g, b) barSet = { r, g, b } end
    check("preview creates the arrows on the mock plate", m.safeArrows ~= nil and m.safeArrows.trisThreatArrows == true)
    m.safeArrows.Show = function(self) self.vis = true end
    m.safeArrows.Hide = function(self) self.vis = false end
    for _, region in ipairs({ m.safeArrows.left, m.safeArrows.right }) do
        region.SetVertexColor = function(self, r, g, b, a) self.tint = { r, g, b, a } end
    end
    if ns.OpenGroup() == "safe" then press(safe.header) end -- close it
    barSet = nil
    ns.RefreshMock()
    check("Safe enemy not open: the mock bar keeps the threat color, not purple", barSet == nil or barSet[1] ~= 0.4)
    if ns.OpenGroup() ~= "safe" then press(safe.header) end -- open Safe enemy (closes another open group)
    barSet = nil
    ns.RefreshMock()
    check("preview shows the arrows while Arrows is on, and the mock bar in the safe color", m.safeArrows.vis == true
        and barSet[1] == 0.4 and barSet[2] == 0.32 and barSet[3] == 0.82)
    TrisThreatDB.safeColor = { 0.1, 0.8, 0.2 }
    ns.RefreshMock()
    check("a changed safe color shows on the mock bar at once", barSet[1] == 0.1 and barSet[2] == 0.8 and barSet[3] == 0.2)
    TrisThreatDB.safeColor = { 0.4, 0.32, 0.82 }
    TrisThreatDB.arrows = false
    ns.RefreshMock()
    check("Arrows off: the preview hides the arrows", m.safeArrows.vis == false)
    TrisThreatDB.arrows, TrisThreatDB.safeMark = true, false
    ns.RefreshMock()
    check("Safe enemy off: the mock bar is not painted purple", barSet[1] ~= 0.4)
    TrisThreatDB.safeMark = true
    check("the safe enemy's preview arrows are cyan", m.safeArrows.left.tint[1] == 0.2 and m.safeArrows.left.tint[3] == 1)
    press(target.header)
    barSet = nil
    ns.RefreshMock()
    check("opening My target previews the target's gold arrows and no purple bar", m.safeArrows.vis == true
        and m.safeArrows.left.tint[1] == 1 and m.safeArrows.left.tint[3] == 0 and (barSet == nil or barSet[1] ~= 0.4))
    TrisThreatDB.targetArrows = false
    ns.RefreshMock()
    check("My target > Arrows off: the preview shows no arrows", m.safeArrows.vis == false)
    TrisThreatDB.targetArrows = true
    press(target.header)
    ns.RefreshMock()
    check("closing the group goes back to the safe arrows, but the bar is purple only while Safe enemy is open",
        m.safeArrows.vis == true and m.safeArrows.left.tint[1] == 0.2 and (barSet == nil or barSet[1] ~= 0.4))
    TrisThreatDB.arrows = false
    ns.RefreshMock()
end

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
    check("ShouldShow follows the Show choice", ns.ShouldShow(db, "elite", false) and ns.ShouldShow(db, "elite", true))
    choose("Group only")
    check("ShouldShow: Group only hides solo", not ns.ShouldShow(db, "elite", false) and ns.ShouldShow(db, "elite", true))
    choose("Solo only")
    check("ShouldShow: Solo only hides in group", ns.ShouldShow(db, "elite", false) and not ns.ShouldShow(db, "elite", true))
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
            local l, b, r, t = ns.MockZoneRect(zone)
            dragTo((l + r) / 2, (b + t) / 2)
            return
        end
    end
    error("missing snap zone " .. mode .. "/" .. side)
end
do -- closing the window mid-drag never delivers OnDragStop: the dragger must stop writing the settings
    _G.GetCursorPosition = function() return 10, 10 end
    mock.element.__script_OnDragStart()
    local running = mock.dragger.__script_OnUpdate ~= nil
    built[1].__script_OnHide()
    check("hiding the options window during a drag stops the dragger", running and mock.dragger.__script_OnUpdate == nil)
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
ns.FlashSafe(true)
check("flashing the preview runs and restores it", true)
local safeTestCalled, testSafe = false, ns.TestSafe
ns.TestSafe = function(...) safeTestCalled = true; return testSafe(...) end
ns.FlashSafe()
ns.TestSafe = testSafe
check("safe test button tests the target and cleans up", safeTestCalled and ns.safeTints.nameplate1 == nil)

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

-- Safe target: a TANK party member holds the mob, the player is not on its list -> purple health bar; off when it is.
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
    local currentTarget = nil -- the plate of your own target: none, so the safe pick is not exempt from the purple
    C_NamePlate.GetNamePlateForUnit = function(token)
        if token == "target" then return currentTarget end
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
    TrisThreatDB.role, TrisThreatDB.safeMark, TrisThreatDB.enabled = "damage", true, true
    TrisThreatDB.arrows = true -- the Arrows indicator rides along: it must make exactly the tint's decisions
    -- What the health bar's texture was last painted with (nil: Blizzard's own color, put back by its UpdateHealthColor).
    local barColor
    local barTexture = Stub()
    barTexture.SetVertexColor = function(_, r, g, b) barColor = { r, g, b } end
    local realBarTexture, realUpdateHealthColor = rawget(bar, "GetStatusBarTexture"), _G.CompactUnitFrame_UpdateHealthColor
    bar.GetStatusBarTexture = function() return barTexture end
    _G.CompactUnitFrame_UpdateHealthColor = function() barColor = nil end
    local function purple(c) return c ~= nil and c[1] == TrisThreatDB.safeColor[1] and c[2] == TrisThreatDB.safeColor[2] and c[3] == TrisThreatDB.safeColor[3] end
    local function safe(unit) return ns.safeTints[unit] ~= nil end -- RefreshSafe's decision: this plate is a safe pick shown purple
    local arrowsDiffer = {}
    -- Lets the aggro memory run out, then the warm-up: afterwards every enemy that qualifies is purple.
    local function settle()
        ns.RefreshSafe()
        clock = clock + ns.SAFE_AGGRO_MEMORY + 0.1; ns.RefreshSafe()
        clock = clock + ns.SAFE_WARMUP + 0.1; ns.RefreshSafe()
        if TrisThreatDB.arrows and not TrisThreatDB.targetMark and TrisThreatDB.safeMark then
            for _, unit in ipairs({ "nameplate1", "nameplate2" }) do
                if safe(unit) ~= (ns.safeArrows[unit] ~= nil) then arrowsDiffer[#arrowsDiffer + 1] = unit end
            end
        end
    end
    TrisThreatDB.debugLog = true
    ns.Log.Clear("safe")
    rawget(capsuleFrame, "__script_OnEvent")(capsuleFrame, "PLAYER_REGEN_ENABLED") -- earlier cases left aggro memory behind
    ns.RefreshSafe()
    check("a new candidate is not purple at once", not safe("nameplate1") and barColor == nil)
    clock = clock + ns.SAFE_WARMUP - 0.5
    ns.RefreshSafe()
    check("qualifying for less than the warm-up: still not purple", not safe("nameplate1") and barColor == nil)
    clock = clock + 0.6
    ns.RefreshSafe()
    check("tank targets it, clear lead, your threat low: the safe enemy's bar turns purple (colorBar is off)",
        safe("nameplate1") and purple(barColor) and TrisThreatDB.colorBar == false)
    settle()
    check("the same pick shows the arrows too, with their own frame", ns.safeArrows.nameplate1 ~= nil
        and ns.safeArrows.nameplate1.trisThreatArrows == true)
    local decisions = ns.Log.Lines("safe")
    check("automatic log: one context line and one decision line per plate",
        #decisions == 2 and decisions[1]:find("ctx role=damage", 1, true) and decisions[2]:find("nameplate1 status 0, holder party1", 1, true)
        and decisions[2]:find("-> SAFE", 1, true), #decisions)
    settle()
    settle()
    check("automatic log: unchanged decisions write nothing more", #ns.Log.Lines("safe") == 2, #ns.Log.Lines("safe"))
    playerStatus = 2
    ns.RefreshSafe()
    check("you pulled it: the purple goes, the bar gets Blizzard's own color back", not safe("nameplate1") and barColor == nil)
    check("you pulled it: the arrows go away with the purple", ns.safeArrows.nameplate1 == nil)
    check("automatic log: a changed decision (you pulled it) is written once",
        #ns.Log.Lines("safe") == 3 and ns.Log.Lines("safe")[3]:find("status 2", 1, true) ~= nil, #ns.Log.Lines("safe"))
    TrisThreatDB.debugLog = false
    playerStatus = 0
    settle()
    -- Warm-up and aggro memory of the safe pick.
    do
        local fire = rawget(capsuleFrame, "__script_OnEvent")
        local function after(seconds) clock = clock + seconds; ns.RefreshSafe() end
        lead = 100
        ns.RefreshSafe()
        check("not safe any more (lead too small): the purple goes", not safe("nameplate1"))
        lead = 160
        ns.RefreshSafe()
        after(ns.SAFE_WARMUP - 0.5)
        check("a break resets the warm-up: not purple before it has run again", not safe("nameplate1"))
        after(0.6)
        check("qualifying for the whole warm-up again: purple", safe("nameplate1"))
        playerStatus = 1
        ns.RefreshSafe()
        playerStatus = 0
        after(0.1)
        check("you got threat on it (status 1): not purple, although it qualifies again", not safe("nameplate1"))
        after(ns.SAFE_AGGRO_MEMORY - 1)
        check("aggro memory: still off shortly before it runs out", not safe("nameplate1"))
        after(2)
        check("memory over: the warm-up starts, not purple yet", not safe("nameplate1"))
        after(ns.SAFE_WARMUP + 0.1)
        check("memory and warm-up over: purple again", safe("nameplate1"))
        playerStatus = 3
        ns.RefreshSafe()
        playerStatus = 0
        fire(capsuleFrame, "PLAYER_REGEN_ENABLED")
        ns.RefreshSafe()
        after(ns.SAFE_WARMUP + 0.1)
        check("end of combat clears the aggro memory: only the warm-up is left", safe("nameplate1"))
        playerStatus = 2
        ns.RefreshSafe()
        playerStatus = 0
        fire(capsuleFrame, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
        ns.RefreshSafe()
        after(ns.SAFE_WARMUP + 0.1)
        check("a recycled token starts without the old enemy's memory", safe("nameplate1"))
        settle()
    end
    -- Colors: the purple wins over the threat color of "Color the health bar" and never gets lost by a threat update.
    do
        local db = TrisThreatDB
        db.colorBar = true
        playerStatus = 2
        ns.UpdateUnit("nameplate1")
        ns.RefreshSafe() -- the purple goes (an update alone keeps it until RefreshSafe has decided)
        local threatColor = barColor
        check("Color the health bar on, not safe: the threat color tints the bar", threatColor ~= nil and not purple(threatColor))
        playerStatus = 0
        ns.UpdateUnit("nameplate1")
        settle()
        check("safe again: the purple replaces the threat color", safe("nameplate1") and purple(barColor))
        ns.UpdateUnit("nameplate1")
        ns.RefreshAll()
        check("threat updates (UpdateUnit, RefreshAll) keep the purple", safe("nameplate1") and purple(barColor))
        db.safeColor = { 0.2, 0.9, 0.3 }
        ns.RefreshAll()
        check("a changed safe color shows at once", purple(barColor) and barColor[1] == 0.2)
        db.safeColor = { 0.4, 0.32, 0.82 }
        ns.RefreshAll()
        playerStatus = 2
        ns.UpdateUnit("nameplate1")
        ns.RefreshSafe()
        check("pulled again with Color the health bar on: back to the threat color, no purple left",
            not safe("nameplate1") and barColor ~= nil and not purple(barColor) and barColor[1] == threatColor[1] and barColor[2] == threatColor[2])
        db.colorBar = false
        ns.UpdateUnit("nameplate1")
        check("Color the health bar off again: Blizzard's own color", barColor == nil)
        playerStatus = 0
        settle()
    end
    -- The safe pick never changes the plate's size (the Scale indicator is for the target only).
    local appliedScale, realSetScale = 1, rawget(uf, "SetScale")
    uf.SetScale = function(_, value) appliedScale = value end
    uf.GetScale = function() return appliedScale end
    settle()
    check("the safe pick leaves the plate's size alone", safe("nameplate1") and appliedScale == 1)
    -- Plate recycled: the plate's removal takes the purple (and the token's memory of it) away; nothing is left for the next enemy.
    do
        ns.UpdateUnit("nameplate1")
        check("before the removal: purple on the plate", safe("nameplate1") and purple(barColor))
        rawget(capsuleFrame, "__script_OnEvent")(capsuleFrame, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
        check("plate removed: no purple state and the bar is back to Blizzard's color", not safe("nameplate1") and barColor == nil)
        settle()
        check("the same token is safe again when its next enemy qualifies, and only then", safe("nameplate1") and purple(barColor))
        local plates = C_NamePlate.GetNamePlates
        C_NamePlate.GetNamePlates = function() return {} end
        ns.RefreshSafe()
        check("plate gone from the list: purple state dropped", not safe("nameplate1"))
        C_NamePlate.GetNamePlates = plates
        settle()
    end
    -- Scaling the target's plate pins the plate-filling UnitFrame (SetAllPoints(plate)) to the plate's center with the plate's size, so the
    -- whole frame grows evenly (a frame stretched between the plate's corners would only get taller), and gives the
    -- anchors back afterwards.
    do
        local plate = platesByUnit.nameplate1
        local pts, sized, all = {}, nil, nil
        local saved = {}
        local ufKeys = { "ClearAllPoints", "SetPoint", "SetSize", "SetAllPoints" }
        for _, k in ipairs(ufKeys) do saved[k] = rawget(uf, k) end
        local realGetSize = rawget(plate, "GetSize")
        plate.GetSize = function() return 140, 22 end
        uf.ClearAllPoints = function() pts, all = {}, nil end
        uf.SetPoint = function(_, point, rel) pts[#pts + 1] = { point, rel } end
        uf.SetAllPoints = function(_, rel) all = rel end
        uf.SetSize = function(_, w, h) sized = { w, h } end
        TrisThreatDB.targetMark, currentTarget = true, plate
        settle()
        check("Scale pins the target's UnitFrame to the plate's center with the plate's size", #pts == 1 and pts[1][1] == "CENTER"
            and pts[1][2] == plate and sized and sized[1] == 140 and sized[2] == 22 and appliedScale == 1.3)
        ns.ResetPlateScale("nameplate1")
        check("ResetPlateScale gives SetAllPoints(plate) back", all == plate and #pts == 0 and appliedScale == 1)
        plate.GetSize = realGetSize
        for _, k in ipairs(ufKeys) do uf[k] = saved[k] end
        TrisThreatDB.targetMark, currentTarget = false, nil
        settle()
        check("My target off: its size is gone", appliedScale == 1)
    end
    -- My target group: its own arrows and size on the selected plate (the stub's "target" is this plate), any role.
    local db = TrisThreatDB
    check("My target off (default): no target marks", ns.targetArrows.nameplate1 == nil and appliedScale == 1)
    db.targetMark, currentTarget = true, plate
    settle()
    check("My target on (it is also the safe pick): its arrows (not the safe ones) and 1.3 size on the target plate",
        ns.targetArrows.nameplate1 ~= nil and ns.targetArrows.nameplate1.trisThreatArrows == true
        and ns.safeArrows.nameplate1 == nil and appliedScale == 1.3)
    check("the safe pick that is also your target gets the normal threat colors, no purple", not safe("nameplate1")
        and not purple(barColor))
    local tf = ns.targetArrows.nameplate1
    tf.left.SetVertexColor = function(self, r, g, b, a) self.tint = { r, g, b, a } end
    settle()
    check("the target's arrows take the target look (gold)", tf.left.tint[2] == 0.82)
    db.targetScale = 1.8
    settle()
    check("the target's size follows its setting", appliedScale == 1.8)
    db.targetScale = 1.3
    db.targetArrows = false
    settle()
    check("target arrows off: the safe arrows are back, the target size stays", ns.targetArrows.nameplate1 == nil
        and ns.safeArrows.nameplate1 ~= nil and appliedScale == 1.3)
    db.targetArrows = true
    db.role = "tank"
    settle()
    check("tanks get the target marks too, but no safe ones", ns.targetArrows.nameplate1 ~= nil and not safe("nameplate1")
        and ns.safeArrows.nameplate1 == nil and appliedScale == 1.3)
    db.role = "damage"
    db.safeMark = false
    settle()
    check("Safe enemy group off: no purple, the target marks stay", not safe("nameplate1") and ns.targetArrows.nameplate1 ~= nil)
    db.safeMark = true
    currentTarget = nil
    settle()
    check("no target: the marks go and the plate gets its size back", ns.targetArrows.nameplate1 == nil and appliedScale == 1)
    check("no target: the safe pick turns purple again", safe("nameplate1") and purple(barColor))
    currentTarget = plate
    settle()
    check("targeting the safe enemy takes the purple off, the threat colors rule", not safe("nameplate1") and not purple(barColor))
    currentTarget = nil
    db.targetMark = false
    settle()
    check("My target off again: arrows and size gone", ns.targetArrows.nameplate1 == nil and appliedScale == 1)
    uf.SetScale, uf.GetScale = realSetScale, nil
    tankTarget.party1 = "nameplate9"
    settle()
    check("tank targets another enemy: not safe (C)", not safe("nameplate1"))
    tankTarget.party1 = SECRET
    settle()
    check("tank target unreadable and no plate answer: not a veto, still safe (live log 2026-11-29)",
        safe("nameplate1"))
    platesByUnit.nameplate9 = Stub() -- a different, real plate for the lookup
    isUnitNil = true -- in combat UnitIsUnit(holder.."target", plateUnit) came back nil: the nameplate lookup decides
    tankTarget.party1 = "nameplate1"
    settle()
    check("UnitIsUnit nil, holder's target wears this plate: safe", safe("nameplate1"))
    tankTarget.party1 = "nameplate9"
    settle()
    check("UnitIsUnit nil, holder's target wears another plate: not safe", not safe("nameplate1"))
    isUnitNil = false
    tankTarget.party1 = "nameplate1"
    lead, leadSit, share = SECRET, 0, 85
    settle()
    check("status 0 but your raw share 85 %: not safe (B)", not safe("nameplate1"))
    share = SECRET
    settle()
    check("share secret, lead category 0: status and category decide, safe", safe("nameplate1"))
    leadSit = SECRET
    settle()
    check("lead number and category secret: not safe (A unknown)", not safe("nameplate1"))
    lead, leadSit = 140, nil
    settle()
    check("status 0 with lead 140 (near aggro): not safe", not safe("nameplate1"))
    lead, share = 160, 20
    -- Two tanks, each on its own enemy: both are safe.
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
    check("two tanks on two enemies: both safe", safe("nameplate1") and safe("nameplate2"))
    tankTarget.party2 = "nameplate1"
    settle()
    check("second tank looks elsewhere: only the first tank's enemy is safe",
        safe("nameplate1") and not safe("nameplate2"))
    C_NamePlate.GetNamePlates = real.Plates
    _G.GetNumSubgroupMembers = function() return 1 end
    _G.UnitThreatSituation = function(unit) if unit == "player" then return playerStatus end return 3 end
    ns.RefreshSafe()
    check("plate gone: its purple state is removed", not safe("nameplate2"))
    check("plate gone: its arrows are removed", ns.safeArrows.nameplate2 == nil)
    -- Settings Test button: purple on the target whatever its threat (and although it is the target), then it goes away.
    playerStatus = 2
    ns.RefreshSafe()
    currentTarget = plate
    local realAfter, later = C_Timer.After, nil
    C_Timer.After = function(_, fn) later = fn end
    ns.TestSafe()
    check("test button turns an unsafe target purple immediately", safe("nameplate1") and purple(barColor) and later ~= nil)
    later()
    C_Timer.After = realAfter
    check("test button purple ends with the timer: the target shows its threat colors again", not safe("nameplate1") and not purple(barColor))
    currentTarget = nil
    playerStatus = 0
    TrisThreatDB.role = "tank"
    ns.RefreshSafe()
    check("tanks get no safe purple", not safe("nameplate1"))
    check("tanks get no arrows either", ns.safeArrows.nameplate1 == nil)
    TrisThreatDB.role = "damage"
    settle()
    check("Safe enemy on, Arrows on: purple and arrows follow the safe pick", safe("nameplate1") and ns.safeArrows.nameplate1 ~= nil)
    TrisThreatDB.safeMark = false
    settle()
    check("Safe enemy off: no purple (the bar is back to Blizzard's color), no arrows", not safe("nameplate1") and barColor == nil
        and ns.safeArrows.nameplate1 == nil)
    TrisThreatDB.safeMark, TrisThreatDB.arrows = true, false
    settle()
    check("Arrows off: only the purple", safe("nameplate1") and purple(barColor) and ns.safeArrows.nameplate1 == nil)
    -- A plate's element lets go of its arrows when it is released; the next pick reuses the pooled frame.
    TrisThreatDB.arrows = true
    ns.UpdateUnit("nameplate1")
    settle()
    local arrowFrame = ns.safeArrows.nameplate1
    arrowFrame.SetParent = function(self, parent) self.parent = parent end
    arrowFrame.Hide = function(self) self.hidden = true end
    local before = playerStatus
    playerStatus = nil
    ns.UpdateUnit("nameplate1") -- not on the threat list any more: the element is released
    check("releasing the plate's element detaches and pools its arrows", ns.safeArrows.nameplate1 == nil
        and arrowFrame.hidden == true and arrowFrame.parent == UIParent)
    playerStatus = before
    settle()
    check("the next safe pick reuses the pooled arrows", ns.safeArrows.nameplate1 == arrowFrame)
    check("arrows and purple made the same decision at every settle (secret values included)", #arrowsDiffer == 0,
        table.concat(arrowsDiffer, ","))
    TrisThreatDB.arrows = false
    settle()
    check("Arrows switched off fades them out, the purple stays", ns.safeArrows.nameplate1 == nil and safe("nameplate1"))
    TrisThreatDB.arrows = true
    -- A failing threat API must never raise an error.
    local stubThreat = _G.UnitThreatSituation
    _G.UnitThreatSituation = function() error("threat API failed") end
    check("threat API error: safe refresh does not error", pcall(ns.RefreshSafe))
    check("threat API error: nameplate update does not error", pcall(ns.UpdateUnit, "nameplate1"))
    _G.UnitThreatSituation = stubThreat
    _G.IsInGroup, _G.GetNumSubgroupMembers, _G.UnitGroupRolesAssigned = real.IsInGroup, real.GetNum, real.Roles
    _G.UnitIsUnit, _G.UnitExists, _G.UnitThreatSituation = real.IsUnit, real.Exists, real.Threat
    C_NamePlate.GetNamePlateForUnit = realGetPlate
    _G.UnitThreatPercentageOfLead = real.Lead
    _G.UnitDetailedThreatSituation, _G.UnitThreatLeadSituation = real.Detailed, real.LeadSit
    TrisThreatDB.role, TrisThreatDB.arrows = "auto", false
    ns.RefreshSafe()
    check("indicator tests leave no arrows behind", ns.safeArrows.nameplate1 == nil)
    bar.GetStatusBarTexture, _G.CompactUnitFrame_UpdateHealthColor = realBarTexture, realUpdateHealthColor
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
    TrisThreatDB.safeMark, TrisThreatDB.colorBar, TrisThreatDB.debugLog = false, false, false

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
    local realRoles = _G.UnitGroupRolesAssigned
    _G.UnitGroupRolesAssigned = function(unit) return unit == "party1" and "HEALER" or "NONE" end
    scan()
    check("a healer holding the enemy is no off-tank: no teal", rendered.nameplate1.color ~= ns.COLORS.offtank)
    _G.UnitGroupRolesAssigned = function(unit) return unit == "party1" and "TANK" or "NONE" end
    scan()
    check("status 2 ownership cannot normalize off-tank row", rendered.nameplate1.color == ns.COLORS.offtank
        and rendered.nameplate1.low == 0 and rendered.nameplate1.high == 100
        and rendered.nameplate1.value ~= 100)
    -- Lost it (status 0): who has it decides the color.
    status.nameplate1 = 0
    _G.UnitGroupRolesAssigned = function(unit) return unit == "party1" and "HEALER" or "NONE" end
    scan()
    check("lost to a healer: deep dark red", rendered.nameplate1.color == ns.COLORS.healerHolds)
    _G.UnitGroupRolesAssigned = function(unit) return unit == "party1" and "DAMAGER" or "NONE" end
    scan()
    check("lost to a damage dealer: orange", rendered.nameplate1.color == ns.COLORS.warn)
    -- Forever: a Paladin's aura (Righteous Fury) is no tank signal, so a damage-dealer Paladin holding it is orange, not teal.
    local realAura, realClass = _G.UnitHasEffectivelyTankAura, _G.UnitClass
    _G.UnitHasEffectivelyTankAura = function(unit) return unit == "party1" end
    _G.UnitClass = function() return "Paladin", "PALADIN", 2 end
    scan()
    check("lost to a damage-dealer Paladin with an aura: orange, no off-tank", rendered.nameplate1.color == ns.COLORS.warn
        and not ns.IsGroupTank("party1"))
    _G.UnitClass = function() return "Druid", "DRUID", 11 end
    scan()
    check("lost to a DAMAGER-role Druid in Bear Form: the assigned role wins, orange, no off-tank",
        rendered.nameplate1.color == ns.COLORS.warn and not ns.IsGroupTank("party1"))
    _G.UnitGroupRolesAssigned = function(unit) return unit == "party1" and "HEALER" or "NONE" end
    scan()
    check("lost to a HEALER-role Druid in Bear Form: the assigned role wins, deep dark red, no off-tank",
        rendered.nameplate1.color == ns.COLORS.healerHolds and not ns.IsGroupTank("party1"))
    _G.UnitGroupRolesAssigned = function() return "NONE" end
    scan()
    check("lost to a Druid in Bear Form with no assigned role (aura): another tank, teal",
        rendered.nameplate1.color == ns.COLORS.offtank and ns.IsGroupTank("party1"))
    _G.UnitGroupRolesAssigned = function(unit) return unit == "party1" and "TANK" or "NONE" end
    scan()
    check("TANK-role Druid in Bear Form: tank, teal", rendered.nameplate1.color == ns.COLORS.offtank
        and ns.IsGroupTank("party1"))
    _G.UnitHasEffectivelyTankAura = function() return false end
    scan()
    check("TANK-role member without any aura is still a tank", ns.IsGroupTank("party1"))
    _G.UnitHasEffectivelyTankAura = function(unit) return unit == "party1" end
    _G.UnitHasEffectivelyTankAura, _G.UnitClass = realAura, realClass
    _G.UnitGroupRolesAssigned = function(unit) return unit == "party1" and "TANK" or "NONE" end
    scan()
    check("lost to another tank: still teal", rendered.nameplate1.color == ns.COLORS.offtank)
    _G.UnitThreatSituation = function(unit, mob)
        if unit == "player" then return status[mob] end
    end
    scan()
    check("lost, nobody else readable holds it: red", rendered.nameplate1.color == ns.COLORS.bad)
    _G.UnitGroupRolesAssigned = realRoles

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

    -- a foreign key in the saved table (edited SavedVariables) is dropped, never written to the game
    cvars.Sound_SFXVolume = "0.2"
    cvars.Some_OtherCVar = "7"
    TrisThreatDB.manaGoSaved = { Sound_SFXVolume = "0.5", Some_OtherCVar = "0" }
    ns.RestoreManaGoVolume()
    check("ManaGo restore writes only its own volume CVars back", cvars.Sound_SFXVolume == "0.5" and cvars.Some_OtherCVar == "7"
        and TrisThreatDB.manaGoSaved == nil)
    cvars.Some_OtherCVar = nil

    -- another addon changes the channel while ManaGo has it lowered: that value is theirs and stays
    timers = {}
    cvars.Sound_SFXVolume = "0.5"
    ns.PlayManaGoSound("alarm")
    cvars.Sound_SFXVolume = "0.35"
    timers[#timers]()
    check("ManaGo keeps a value that someone else set while it was lowered", cvars.Sound_SFXVolume == "0.35"
        and TrisThreatDB.manaGoSaved == nil and TrisThreatDB.manaGoApplied == nil)

    -- drift: 30 plays never leave the channel lower than it started
    cvars.Sound_SFXVolume = "0.5"
    for _ = 1, 30 do ns.PlayManaGoSound("alarm"); ns.RestoreManaGoVolume() end
    check("ManaGo 30 plays leave the volume exactly as it was", cvars.Sound_SFXVolume == "0.5")

    -- a channel that is already tiny is left alone, and nothing is lowered below the floor
    cvars.Sound_SFXVolume = "0.01"
    sets = {}
    ns.PlayManaGoSound("alarm")
    check("ManaGo leaves a channel below 2 % alone", #sets == 0 and TrisThreatDB.manaGoSaved == nil)
    cvars.Sound_SFXVolume = "0.04"
    cfg.warnVolume = 5
    ns.PlayManaGoSound("alarm")
    check("ManaGo never lowers a normal volume below the floor", math.abs(tonumber(cvars.Sound_SFXVolume) - 0.01) < 1e-9)
    ns.RestoreManaGoVolume()
    check("ManaGo restores the floored channel", cvars.Sound_SFXVolume == "0.04")
    cfg.warnVolume = 0
    ns.PlayManaGoSound("alarm")
    check("ManaGo volume 0 % stays silent on purpose", tonumber(cvars.Sound_SFXVolume) == 0)
    ns.RestoreManaGoVolume()
    check("ManaGo restores after a 0 % sound", cvars.Sound_SFXVolume == "0.04")
    cfg.warnVolume = 40

    -- the open options dialog: its sliders echo CVar changes, so nothing is lowered while it is open
    _G.SettingsPanel = { IsShown = function() return true end }
    cvars.Sound_SFXVolume = "0.5"
    sets = {}
    ns.PlayManaGoSound("alarm")
    check("ManaGo does not lower anything while the options dialog is open", #sets == 0 and cvars.Sound_SFXVolume == "0.5"
        and TrisThreatDB.manaGoSaved == nil)
    _G.SettingsPanel = nil

    local n = ns.NormalizeManaGo({ warnChannel = "Bogus", warnVolume = 250 })
    check("ManaGo normalization clamps channel and volume", n.warnChannel == "Master" and n.warnVolume == 100
        and ns.NormalizeManaGo({ warnVolume = -5 }).warnVolume == 0 and ns.NormalizeManaGo(nil).warnVolume == 100
        and ns.NormalizeManaGo({ warnChannel = "Dialog" }).warnChannel == "Dialog")

    _G.GetCVar, _G.SetCVar, _G.PlaySound, _G.C_Timer.After = oldGet, oldSet, oldPlay, oldAfter
    cfg.warnChannel, cfg.warnVolume = "Master", 100
end

-- Dungeon Mode: type colors on the health bars.
do
    local db = TrisThreatDB
    local names = { "UnitPowerType", "UnitPowerMax", "UnitClassification", "UnitIsPlayer", "UnitIsLieutenant", "UnitThreatSituation",
        "UnitCanAttack", "GetRaidTargetIndex", "IsInInstance", "C_NamePlate", "CompactUnitFrame_UpdateHealthColor",
        "UnitIsDead", "C_CurveUtil", "CreateFrame" }
    local old = {}
    for _, name in ipairs(names) do old[name] = _G[name] end
    local oldRole, oldSafe, oldTarget, oldScale, oldColorBar, oldGetTexture = db.role, db.safeMark, db.targetMark, db.threatScale, db.colorBar, rawget(bar, "GetStatusBarTexture")

    local place, power, maxMana, rank, status, marker = "party", 0, 500, "elite", nil, nil
    local painted, overlayAlpha
    local fill, overlay = Stub(), Stub()
    fill.SetVertexColor = function(_, r, g, b) painted = { r, g, b } end
    overlay.SetAlpha = function(_, a) overlayAlpha = a end
    bar.GetStatusBarTexture = function() return fill end
    bar.CreateTexture = function() return overlay end
    bar.trisThreatSkull = nil
    _G.CompactUnitFrame_UpdateHealthColor = function() painted = nil end
    _G.IsInInstance = function() return place ~= "none", place end
    _G.UnitPowerType = function() return power end
    _G.UnitPowerMax = function() return maxMana end
    _G.UnitClassification = function() return rank end
    _G.UnitIsPlayer = function() return false end
    _G.UnitIsLieutenant = function() return false end
    _G.UnitThreatSituation = function(unit) if unit == "player" then return status end end
    _G.UnitCanAttack = function() return true end
    _G.GetRaidTargetIndex = function() return marker end
    local soloPlate = Stub()
    soloPlate.UnitFrame, soloPlate.namePlateUnitToken = uf, "nameplate1"
    _G.C_NamePlate = { GetNamePlateForUnit = function(unit) if unit == "nameplate1" then return soloPlate end end,
        GetNamePlates = function() return { soloPlate } end }

    local cfg = ns.NormalizeDungeon({ where = "bogus", combat = "bogus", panelPos = { "TOP" },
        categories = { { key = "own1", name = " My|r  " }, { key = "priority", color = { 2, -1, "x" } }, { key = "own2" }, "junk", { key = "priority" } },
        mobs = { ["id:1"] = "own1", ["id:2"] = "gone", ["id:3"] = "none", [4] = "own1" } })
    check("Dungeon Mode: defaults and repair", cfg.enabled == false and cfg.skull and cfg.where == "dungeon" and cfg.combat == "warn"
        and cfg.panel and cfg.panelPos == nil)
    check("categories: own and changed ones stay, broken ones go, missing built-ins return", #cfg.categories == 1 + #ns.CATEGORIES
        and cfg.categories[1].name == "Myr" and cfg.categories[2].key == "priority" and cfg.categories[2].color[1] == 1
        and cfg.categories[2].color[2] == 0 and cfg.categories[2].color[3] == ns.CATEGORIES[1].color[3])
    check("mob database: only entries of existing categories stay", cfg.mobs["id:1"] == "own1" and cfg.mobs["id:2"] == nil
        and cfg.mobs["id:3"] == "none" and cfg.mobs[4] == nil)
    db.dungeon = ns.NormalizeDungeon({})
    db.enabled, db.role, db.safeMark, db.targetMark, db.threatScale, db.colorBar = true, "damage", false, false, "absolute", true
    local function is(color) return painted ~= nil and painted[1] == color[1] and painted[2] == color[2] and painted[3] == color[3] end
    local function event(...) rawget(capsuleFrame, "__script_OnEvent")(capsuleFrame, ...) end
    local function fresh() event("NAME_PLATE_UNIT_REMOVED", "nameplate1"); event("NAME_PLATE_UNIT_ADDED", "nameplate1") end
    local function colorOf(key) return ns.FindCategory(key).color end
    local blue, purple, mini = colorOf("caster"), colorOf("priority"), colorOf("miniboss")
    local oldGUID, oldInfo, oldLevel, oldExists, oldUnitName = _G.UnitGUID, _G.GetInstanceInfo, _G.UnitLevel, _G.UnitExists, _G.UnitName
    local guid, level = SECRET, 20
    _G.UnitGUID = function() return guid end
    _G.UnitLevel = function() return level end
    _G.UnitName = function() return SECRET end
    _G.UnitExists = function() return true end
    _G.GetInstanceInfo = function() return "Deadmines", place, 1, "", 5, 0, false, 36 end

    local watcher -- the frame that hears nameplate1's casts
    _G.CreateFrame = function(...)
        local f = old.CreateFrame(...)
        f.RegisterUnitEvent = function(self, name, unit) if name == "UNIT_SPELLCAST_START" and unit == "nameplate1" then watcher = self end end
        return f
    end
    painted = nil
    fresh(); check("Dungeon Mode off: no type color", painted == nil)
    db.dungeon.enabled = true
    fresh(); check("a caster is blue before the fight, without a threat element", is(blue))
    place = "none"; ns.RefreshAll(); check("leaving the dungeon gives the bar back", painted == nil)
    db.dungeon.where = "everywhere"; ns.RefreshAll(); check("Active in > Everywhere", is(blue))
    db.dungeon.where = "dungeon"; place = "raid"; ns.RefreshAll(); check("dungeons only: not in raids", painted == nil)
    db.dungeon.where = "instance"; ns.RefreshAll(); check("Dungeons and raids: also in raids", is(blue))
    place = "party"

    event("NAME_PLATE_UNIT_REMOVED", "nameplate1"); check("a removed nameplate gives its bar back", painted == nil)
    power = 1; fresh(); check("no mana: normal colors", painted == nil)
    rawget(watcher, "__script_OnEvent")(watcher, "UNIT_SPELLCAST_START", SECRET); check("seen casting: blue", is(blue))
    fresh(); check("a reused nameplate token forgets the cast", painted == nil)
    power, maxMana = 0, 0; fresh(); check("no power at all is not mana", painted == nil)
    maxMana, rank = 500, "rareelite"; fresh(); check("a rare is a mini-boss, also with mana", is(mini))
    rank = "elite"

    status = 0; fresh(); check("in a fight without a threat problem the type color stays", is(blue))
    status = 3; fresh(); check("threat problem: the threat color takes over", painted ~= nil and not is(blue))
    status = 0; event("UNIT_THREAT_LIST_UPDATE", "nameplate1"); check("problem solved: type color again", is(blue))
    db.dungeon.combat = "threat"; fresh(); check("rule Threat color: always the threat color in a fight", not is(blue))
    status = 3; db.dungeon.combat = "kind"; fresh(); check("rule Type color: never the threat color", is(blue))
    db.dungeon.combat, status = "warn", nil
    _G.UnitIsDead = function() return true end
    event("UNIT_THREAT_LIST_UPDATE", "nameplate1"); check("a dead enemy loses its type color", painted == nil)
    _G.UnitIsDead = old.UnitIsDead
    db.enabled = false; fresh(); check("threat bar off: Dungeon Mode still works", is(blue))
    db.enabled = true
    maxMana = SECRET; fresh(); check("mana type with a secret maximum is a caster", is(blue))
    fresh(); check("out of the threat list: type color", is(blue))

    marker = 8; ns.RefreshAll(); check("the skull shows the priority overlay", overlayAlpha == 1)
    marker = 7; ns.RefreshAll(); check("another marker does not", overlayAlpha == 0)
    marker = 8; ns.RefreshAll(); db.dungeon.skull = false; ns.RefreshAll(); check("Skull is priority off: no overlay", overlayAlpha == 0)
    db.dungeon.skull = true
    status = 3; ns.RefreshAll(); check("a threat problem also beats the skull", overlayAlpha == 0)
    status = nil
    marker = setmetatable({ n = 8 }, SECRET_NUMBER) -- the client's answer in dungeons
    local points, answer = {}, setmetatable({ n = 1 }, SECRET_NUMBER)
    _G.C_CurveUtil = { CreateCurve = function()
        return { SetType = function() end, AddPoint = function(_, x, y) points[#points + 1] = { x, y } end,
            Evaluate = function(_, x) if x == nil or x == SECRET then error("refused") end return answer end }
    end }
    ns.RefreshAll()
    check("a secret marker goes through the curve untouched", overlayAlpha == answer and #points == 3 and points[2][2] == 0 and points[3][1] == 8)
    marker = SECRET; ns.RefreshAll(); check("a marker the curve refuses stays invisible", overlayAlpha == 0)
    marker = nil
    power = 1; fresh(); rawget(watcher, "__script_OnEvent")(watcher, "UNIT_SPELLCAST_START", SECRET)
    local nothing = _G.C_NamePlate.GetNamePlateForUnit
    _G.C_NamePlate.GetNamePlateForUnit = function() return soloPlate end
    check("a cast seen on the nameplate also counts for the target", ns.MobKind("target") == "caster")
    _G.C_NamePlate.GetNamePlateForUnit = nothing
    power = 0
    -- The mob database, first with a hidden identity (dungeon), then with a readable one.
    local plateFor, oldPreview = _G.C_NamePlate.GetNamePlateForUnit, ns.ShowPreview
    ns.ShowPreview = function() end -- stub frames always count as shown: the settings preview would repaint the target
    _G.C_NamePlate.GetNamePlateForUnit = function(unit) if unit == "target" then return soloPlate end return plateFor(unit) end
    fresh(); check("before: automatic caster", is(blue))
    check("a hidden enemy is stored by its profile", ns.AssignMob("target", "frontal") and db.dungeon.mobs["like:36:20:elite:0"] == "frontal")
    ns.RefreshAll(); check("your choice wins over the automatic one", is(colorOf("frontal")))
    fresh(); check("the next enemy with this profile gets the color as well", is(colorOf("frontal")))
    level = 21; fresh(); check("another level is another profile", is(blue)); level = 20
    ns.AssignMob("target", "none"); fresh(); check("Normal color: never colored", painted == nil)
    ns.AssignMob("target", nil); fresh(); check("Automatic: the choice is forgotten", is(blue) and next(db.dungeon.mobs) == nil)
    place, db.dungeon.where = "none", "everywhere"
    check("outside a hidden enemy has no key", ns.MobKey("target") == nil and ns.AssignMob("target", "trash") == false)
    guid = "Creature-0-1-0-1-594-00001"
    fresh(); ns.AssignMob("target", "trash"); ns.RefreshAll()
    check("a readable enemy is stored by its id", db.dungeon.mobs["id:594"] == "trash" and is(colorOf("trash")))
    guid = SECRET; ns.RefreshAll(); check("the id turns secret in the fight: the color stays", is(colorOf("trash")))
    fresh(); check("the next enemy on that nameplate does not inherit it", is(blue))
    guid = "Creature-0-1-0-1-594-00001"

    -- Categories and the panel
    local own = ns.AddCategory("Healer|cff")
    check("a new category", own and own.name == "Healercff" and ns.FindCategory(own.key) == own)
    ns.AssignMob("target", own.key)
    ns.RenameCategory(own.key, "  "); check("an own category keeps its name when emptied", own.name == "Healercff")
    ns.RenameCategory("caster", "Mage"); check("a built-in category can be renamed", ns.CategoryName(ns.FindCategory("caster")) == "Mage")
    ns.RenameCategory("caster", ""); check("and gets its own name back", ns.CategoryName(ns.FindCategory("caster")) == "Caster")
    check("the panel shows where Dungeon Mode is active", ns.MobPanelWanted())
    ns.RefreshMobPanel()
    local line
    for _, f in ipairs(createdFrames) do if rawget(f, "category") == own then line = f end end
    check("the panel has a line for the new category", line ~= nil)
    rawget(line, "__script_OnClick")(line, "LeftButton")
    check("clicking a category assigns the target", db.dungeon.mobs["id:594"] == own.key)
    local oldPicker, picked = _G.ColorPickerFrame, nil
    _G.ColorPickerFrame = { SetupColorPickerAndShow = function(_, info) picked = info end, GetColorRGB = function() return 0.1, 0.2, 0.3 end }
    rawget(line.swatch, "__script_OnClick")(line.swatch)
    picked.swatchFunc(); check("a new color shows at once", own.color[2] == 0.2 and is(own.color))
    picked.cancelFunc(); check("cancel brings the old color back", own.color[2] == 1)
    _G.ColorPickerFrame = oldPicker
    check("deleting a category frees its enemies", ns.DeleteCategory(own.key) and db.dungeon.mobs["id:594"] == nil and not ns.DeleteCategory("caster"))
    ns.RefreshMobPanel()
    while ns.AddCategory("More") do end
    check("the number of categories is limited", #db.dungeon.categories == ns.MAX_CATEGORIES)
    ns.RefreshMobPanel()
    db.dungeon.panel = false; check("panel switched off", not ns.MobPanelWanted()); ns.RefreshMobPanel()
    db.dungeon = ns.NormalizeDungeon({ enabled = true })
    guid, place = SECRET, "party"
    fresh()
    _G.UnitGUID, _G.GetInstanceInfo, _G.UnitLevel, _G.UnitExists, _G.UnitName = oldGUID, oldInfo, oldLevel, oldExists, oldUnitName
    ns.ShowPreview, _G.C_NamePlate.GetNamePlateForUnit = oldPreview, plateFor
    -- The diagnostic log writes by itself, once per kind of enemy, and never touches a secret value.
    local oldLog, oldExists, oldInfo, oldGUID, oldName = db.debugLog, _G.UnitExists, _G.GetInstanceInfo, _G.UnitGUID, _G.UnitName
    _G.UnitExists = function() return true end
    _G.GetInstanceInfo = function() return "Deadmines", "party", 1, "", 5, 0, false, 36 end
    _G.UnitGUID = function() return SECRET end
    _G.UnitName = function() return SECRET end
    ns.Log.Clear("mobs"); db.debugLog = false
    ns.LogMob("target", "target"); check("log off: nothing about enemies", #ns.Log.List("mobs") == 0)
    db.debugLog = true
    ns.LogMob("target", "target"); ns.LogMob("target", "target")
    local lines = ns.Log.List("mobs")
    check("log on: one line per kind of enemy", #lines == 1)
    check("the line says what is secret", lines[1].s:find("place=party/36", 1, true) and lines[1].s:find("id=secret name=secret", 1, true) ~= nil, lines[1].s)
    _G.UnitGUID = function() return "Creature-0-1-36-1-594-00001" end
    _G.UnitName = function() return "Henchman" end
    ns.LogMob("mouseover", "mouseover")
    lines = ns.Log.List("mobs")
    check("a readable enemy is logged with its id", #lines == 2 and lines[2].s:find("id=594 name=Henchman", 1, true) ~= nil)
    ns.Log.Clear("mobs")
    db.debugLog, _G.UnitExists, _G.GetInstanceInfo, _G.UnitGUID, _G.UnitName = oldLog, oldExists, oldInfo, oldGUID, oldName

    db.dungeon.enabled = false; ns.RefreshAll()
    check("switching Dungeon Mode off clears color and overlay", painted == nil and overlayAlpha == 0)
    event("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    for _, name in ipairs(names) do _G[name] = old[name] end
    db.role, db.safeMark, db.targetMark, db.threatScale, db.colorBar = oldRole, oldSafe, oldTarget, oldScale, oldColorBar
    bar.GetStatusBarTexture, bar.CreateTexture = oldGetTexture, nil
end
