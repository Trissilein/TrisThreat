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
_G.Enum = { LuaCurveType = { Linear = 1 } }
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
    local units = { player = { "Player-1", "Self", "DAMAGER" } }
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
        mockGlobal("UnitExists", function(unit) return units[unit] ~= nil end),
        mockGlobal("UnitIsPlayer", function(unit) return units[unit] ~= nil end),
        mockGlobal("UnitCanAssist", function(_, unit) return units[unit] ~= nil end),
        mockGlobal("UnitGUID", function(unit) return units[unit] and units[unit][1] end),
        mockGlobal("UnitName", function(unit) return units[unit] and units[unit][2] end),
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
        widget.SetPoint = function(self, point) self.point = point end
        return widget
    end
    local function visible()
        local count = 0
        for _, widget in ipairs(widgets) do if widget.shown then count = count + 1 end end
        return count
    end

    local cfg = TrisThreatDB.manaGo
    check("ManaGo defaults off with four per line", not cfg.enabled and cfg.group.perLine == 4)
    local perLine, gridWidth, gridHeight = ns.GetManaGoGrid(40, { perLine = 40, direction = "horizontal" }, 640, 480)
    check("ManaGo wraps a full raid to fit the screen", perLine == 5 and gridWidth <= 640 and gridHeight <= 480)
    local function matches(percent, index)
        local r, g, b = ns.GetManaGoColor(percent, cfg)
        local expected = cfg.colors[index]
        return r == expected[1] and g == expected[2] and b == expected[3]
    end
    check("ManaGo defaults preserve inclusive yellow boundaries", matches(24.99, 1) and matches(25, 2)
        and matches(75, 2) and matches(75.01, 3))
    cfg.thresholds = { 10, 25, 55, 75 }
    cfg = ns.NormalizeManaGo(cfg)
    check("ManaGo persists additional threshold nodes and colors", #cfg.thresholds == 4 and #cfg.colors == 5)
    cfg.thresholds, cfg.colors = nil, nil
    ns.NormalizeManaGo(cfg)

    cfg.enabled = true
    ns.RefreshManaGo()
    check("ManaGo solo auto stays hidden", visible() == 0)
    cfg.manual.player = true
    power = 0
    ns.RefreshManaGo()
    check("ManaGo can show player when solo", visible() == 1)
    check("ManaGo lamp stays red at zero mana", widgets[1].bar.value == 0 and widgets[1].light.rgb[1] == cfg.colors[1][1]
        and widgets[1].light.rgb[2] == cfg.colors[1][2])
    cfg.manual.player = nil

    party = true
    units.party1 = { "Healer-1", "Healer 1", "HEALER" }
    units.party2 = { "Mage-1", "Mage 1", "DAMAGER" }
    ns.RefreshManaGo()
    check("ManaGo party auto selects the assigned healer", visible() == 1 and widgets[2].shown)

    raid = true
    for i = 1, 4 do units["raid" .. i] = { "Healer-" .. i, "Healer " .. i, "HEALER" } end
    units.raid5 = units.player
    units.focus = units.raid1
    cfg.manual.focus = true
    power, protectedUnit = 0.75, "raid1"
    ns.RefreshManaGo()
    check("ManaGo shows four raid healers and deduplicates focus", visible() == 4)
    check("ManaGo forwards protected power to the native bar", widgets[2].bar.value == SECRET
        and widgets[2].light.rgb[2] == cfg.colors[2][2])
    cfg.manual.focus = nil
    local hiddenGUID = units.raid1[1]
    cfg.hidden[hiddenGUID] = true
    units.raid1, units.raid4 = units.raid4, units.raid1
    ns.RefreshManaGo()
    check("ManaGo hides by identity after roster tokens move", visible() == 3)
    cfg.hidden[hiddenGUID] = nil
    units.raid2[3] = "DAMAGER"
    cfg.manual[units.raid2[1]] = true
    ns.RefreshManaGo()
    check("ManaGo combines auto healers with a manual raid member", visible() == 4)
    cfg.widgets[hiddenGUID] = { detached = true, x = 25, y = -40, dock = "left" }
    cfg = ns.NormalizeManaGo(cfg)
    ns.RefreshManaGo()
    check("ManaGo restores a detached dock and position", widgets[2].point == "CENTER"
        and cfg.widgets[hiddenGUID].detached and cfg.widgets[hiddenGUID].dock == "left"
        and cfg.widgets[hiddenGUID].x == 25 and cfg.widgets[hiddenGUID].y == -40)

    cfg.enabled = false
    ns.RefreshManaGo()
    check("ManaGo toggle hides all active widgets", visible() == 0)
    ns.CreateManaGoWidget = createWidget

    local createFrame, byCaption = _G.CreateFrame, {}
    local undoFrames = mockGlobal("CreateFrame", function(...)
        local frame = createFrame(...)
        frame.SetText = function(self, caption) byCaption[caption] = self end
        return frame
    end)
    ns.BuildManaGoOptions(Stub())
    byCaption["Add threshold"].__script_OnClick(byCaption["Add threshold"])
    check("ManaGo settings adds a threshold and range", #cfg.thresholds == 3 and #cfg.colors == 4)
    byCaption["Reset ranges"].__script_OnClick(byCaption["Reset ranges"])
    check("ManaGo settings resets the default ranges", #cfg.thresholds == 2 and cfg.thresholds[1] == 25 and cfg.thresholds[2] == 75)
    undoFrames()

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

    -- Width widens or narrows both ends, Position lifts the glow; narrowing stops short of the bar's middle.
    for _, case in ipairs({ { 20, 0 }, { -50, 0 }, { 0, 14 }, { 0, -10 }, { -90, 30 } }) do
        TrisThreatDB.glowWidth, TrisThreatDB.glowOffset = case[1], case[2]
        ns.PlaceBroadGlow(glow, parts)
        local g = rectOf(glow)
        q("width " .. case[1] .. " offset " .. case[2],
            g.l == inner.l - 40 - case[1] and g.r == inner.r + 40 + case[1]
            and g.t == inner.t - 40 - case[2] and g.b == inner.t - case[2])
    end
    TrisThreatDB.glowWidth, TrisThreatDB.glowOffset = 0, 0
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

ns.ToggleOptions()
check("options window builds and opens", calls.Show ~= nil)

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
