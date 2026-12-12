-- Threat list: units, sorting, secret fallback, rows, settings, throttle and drag, against a recording WoW stub.
local realPrint = print
local function check(name, condition, detail)
    if not condition then error("FAIL " .. name .. (detail ~= nil and (" " .. tostring(detail)) or "")) end
    realPrint("PASS " .. name)
end
local function close(a, b) return math.abs(a - b) < 1e-9 end

-- Secret stand-in: any compare or arithmetic on it raises an error.
local function forbidden() error("compare or math on a secret value") end
local SECRET = setmetatable({}, { __tostring = function() return "<secret>" end, __lt = forbidden, __le = forbidden,
    __add = forbidden, __sub = forbidden, __mul = forbidden, __div = forbidden, __unm = forbidden, __mod = forbidden,
    __pow = forbidden, __concat = forbidden, __len = forbidden })
_G.issecretvalue = function(value) return value == SECRET end

-- Recording widgets: state lives in "_" fields, unknown capitalized methods are no-ops.
local Stub
local function noop() end
local methods = {
    CreateTexture = function() return Stub() end,
    CreateFontString = function() return Stub() end,
    GetStatusBarTexture = function(self)
        local t = rawget(self, "_bar") or Stub(); rawset(self, "_bar", t); return t
    end,
    SetText = function(self, v) rawset(self, "_text", v) end,
    SetValue = function(self, v)
        local changed = rawget(self, "_value") ~= v
        rawset(self, "_value", v)
        if changed and self._OnValueChanged then self._OnValueChanged(self, v) end
    end,
    SetSize = function(self, w, h)
        local changed = self._width ~= w or self._height ~= h
        self._width, self._height = w, h
        if changed and self._OnSizeChanged then self._OnSizeChanged(self, w, h) end
    end,
    GetWidth = function(self) return self._width or 1024 end,
    GetHeight = function(self) return self._height or 768 end,
    SetTextHeight = function(self, height) self._textHeight = height end,
    SetFont = function(self, path, size, flags) self._font, self._textHeight, self._flags = path, size, flags; return true end,
    SetChecked = function(self, checked) self._checked = checked end,
    GetChecked = function(self) return self._checked end,
    SetEnabled = function(self, enabled) self._enabled = enabled end,
    SetStatusBarColor = function(self, r, g, b) rawset(self, "_rgb", { r, g, b }) end,
    SetTextColor = function(self, r, g, b) rawset(self, "_rgb", { r, g, b }) end,
    SetAtlas = function(self, atlas) rawset(self, "_atlas", atlas); rawset(self, "_texture", nil) end,
    Show = function(self) rawset(self, "_shown", true) end,
    Hide = function(self)
        local was = rawget(self, "_shown")
        rawset(self, "_shown", false)
        if was and rawget(self, "_OnHide") then rawget(self, "_OnHide")(self) end
    end,
    SetShown = function(self, shown) if shown then self:Show() else self:Hide() end end,
    IsShown = function(self) return rawget(self, "_shown") == true end,
    SetScript = function(self, name, fn) rawset(self, "_" .. name, fn) end,
    RegisterEvent = function(self, event) rawget(self, "_events")[event] = true end,
    UnregisterEvent = function(self, event) rawget(self, "_events")[event] = nil end,
    UnregisterAllEvents = function(self) rawset(self, "_events", {}) end,
    SetAlpha = function(self, a) rawset(self, "_alpha", a) end,
    SetTexture = function(self, t) rawset(self, "_texture", t); rawset(self, "_atlas", nil) end,
    SetHeight = function(self, h) self._height = h end,
    SetupMenu = function(self, fn) rawset(self, "_menu", fn) end,
    Init = function(self, ...) rawset(self, "_init", { ... }) end,
    RegisterCallback = function(self, event, fn) rawset(self, "_callback", fn) end,
    SetScale = function(self, s) rawset(self, "_scale", s) end,
    GetScale = function(self) return rawget(self, "_scale") or 1 end,
    SetPoint = function(self, ...) rawset(self, "_point", { ... }) end,
    EnableMouse = function(self, on) rawset(self, "_mouse", on) end,
    StartMoving = function(self) rawset(self, "_moving", true) end,
    StartSizing = function(self) rawset(self, "_moving", true) end,
    StopMovingOrSizing = function(self) rawset(self, "_moving", false) end,
    GetLeft = function() return 100 end,
    GetTop = function() return 700 end,
    SetAttribute = function(self, k, v)
        local attrs = rawget(self, "_attrs") or {}
        rawset(self, "_attrs", attrs)
        attrs[k] = v
    end,
    GetAttribute = function(self, k) return (rawget(self, "_attrs") or {})[k] end,
    SetFrameLevel = function(self, level) rawset(self, "_level", level) end,
    GetFrameLevel = function(self) return rawget(self, "_level") or 1 end,
    RegisterUnitEvent = function(self, event) rawget(self, "_events")[event] = true end,
}
-- Protected-frame model (what the client enforces in combat): a frame is protected when it is secure (template
-- SecureUnitButtonTemplate), the parent of a protected frame, or an anchor target of a protected frame. In combat every
-- call below on a protected frame is recorded in `violations` (the real client raises ADDON_ACTION_BLOCKED).
local violations = {}
for _, name in ipairs({ "Show", "Hide", "SetShown", "SetPoint", "ClearAllPoints", "SetSize", "SetWidth", "SetHeight",
    "SetAttribute", "SetParent" }) do
    local fn = methods[name] or function(self, ...) rawset(self, "_" .. name, { ... }) end
    methods[name] = function(self, ...)
        if rawget(self, "_protected") and _G.InCombatLockdown and _G.InCombatLockdown() then
            violations[#violations + 1] = (rawget(self, "_label") or "frame") .. ":" .. name
        end
        if name == "SetPoint" and rawget(self, "_protected") then
            local relative = select(2, ...)
            if type(relative) == "table" and relative ~= _G.UIParent then rawset(relative, "_protected", true) end
        end
        return fn(self, ...)
    end
end
function Stub()
    return setmetatable({ _events = {} }, { __index = function(_, key)
        if methods[key] then return methods[key] end
        if type(key) == "string" and key:match("^%u") then return noop end
    end })
end
local frames = {}
local missingTemplates = {}
local secureCreated = 0
_G.CreateFrame = function(_, name, parent, template)
    if template and missingTemplates[template] then error("Couldn't find inherited node " .. template) end
    local f = Stub()
    rawset(f, "_label", name)
    if template and template:find("Secure") then
        secureCreated = secureCreated + 1
        rawset(f, "_protected", true)
        rawset(f, "_label", "secure-" .. secureCreated)
        local up = parent
        while type(up) == "table" and up ~= _G.UIParent do -- parents of a protected frame are restricted too
            rawset(up, "_protected", true)
            up = rawget(up, "_parent")
        end
    end
    rawset(f, "_parent", parent)
    if template == "OptionsSliderTemplate" then f.Low, f.High = Stub(), Stub() end
    frames[#frames + 1] = f
    return f
end
_G.UIParent = Stub()
_G.GetLocale = function() return "enUS" end
_G.GetServerTime = function() return 1700000000 end
local clock = 0
_G.GetTime = function() return clock end
local missing = { ["classicon-hunter"] = true, ["ui-damagemeters-bar-shadowedge"] = true }
_G.C_Texture = { GetAtlasInfo = function(name) if not missing[name] then return {} end end }
_G.C_StringUtil = { RoundToNearestString = function(v)
    if issecretvalue(v) then return "protected" end
    return tostring(math.floor(v + 0.5))
end }
_G.RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }, MAGE = { r = 0.25, g = 0.78, b = 0.92 },
    HUNTER = { r = 0.67, g = 0.83, b = 0.45 } }

-- The group and the target's threat list.
local world = { raid = false, party = false, count = 0, units = {}, threat = {}, target = true, targetName = "Hogger" }
_G.InCombatLockdown = function() return world.combat == true end
_G.UnitAffectingCombat = function() return world.combat == true end
_G.UnitCanAttack = function(_, unit) return world.hostile ~= nil and world.hostile[unit] == true end
local stateDrivers = {}
_G.RegisterStateDriver = function(f, state, values) stateDrivers[f] = state .. "=" .. values end
_G.UnregisterStateDriver = function(f) stateDrivers[f] = nil end
_G.GetSpecialization = function() return world.spec end
_G.GetSpecializationInfo = function(i) return 66, "Protection", "", "Interface\\Icons\\SpecMine" end
_G.GetInspectSpecialization = function(unit) return world.inspect and world.inspect[unit] or 0 end
_G.GetSpecializationInfoByID = function(id) return id, "Spec" .. id, "", "Interface\\Icons\\Spec" .. id end
-- The client's stepper slider and its mixin (the Blizzard path); the fallback is tested with a second load below.
_G.MinimalSliderWithSteppersMixin = { Label = { Right = 5 }, Event = { OnValueChanged = "OnValueChanged" } }
_G.CreateMinimalSliderFormatter = function(_, fn) return fn end
_G.IsInRaid = function() return world.raid end
_G.IsInGroup = function() return world.raid or world.party end
_G.IsInInstance = function() return world.instance ~= nil, world.instance end
local timers = {}
_G.C_Timer = { After = function(seconds, fn) timers[#timers + 1] = { seconds = seconds, fn = fn } end }
_G.GetNumGroupMembers = function() return world.count end
_G.GetNumSubgroupMembers = function() return world.count end
_G.UnitExists = function(unit) if unit == "target" then return world.target end return world.units[unit] ~= nil end
_G.UnitName = function(unit)
    if unit == "target" then return world.targetName end
    return world.units[unit] and world.units[unit].name
end
_G.UnitClass = function(unit) local u = world.units[unit]; if u then return u.class, u.class end end
_G.UnitIsUnit = function(a, b) return world.units[a] ~= nil and world.units[a] == world.units[b] end
_G.UnitDetailedThreatSituation = function(unit)
    local t = world.threat[unit]
    if t then return t[1], t[2], t[3], t[3], 1000 end
end

for _, chunk in ipairs(MODULES) do chunk("TrisThreat", ns) end
local driver = frames[1]
TrisThreatDB = ns.NormalizeDB({})

-- Settings
local cfg = TrisThreatDB.threatList
check("threat list is off by default with room for 5 rows", cfg.enabled == false and cfg.width == 240 and cfg.height == 181
    and cfg.locked == false)
check("defaults of the new settings", cfg.style == "default" and cfg.numbers == "compact" and cfg.barHeight == 25
    and cfg.padding == 4 and cfg.transparency == 100 and cfg.background == 100 and cfg.textSize == 14
    and cfg.listScale == 100 and cfg.visibility == "always" and cfg.specIcon == false and cfg.classColor == true and cfg.textPct == nil)
check("zone defaults to everywhere", cfg.zone == "everywhere")
local clamped = ns.NormalizeThreatList({ rows = 50, scale = 9, textPct = 150, point = "nowhere", x = SECRET })
check("retired rows, scale and text percent are dropped, defaults apply", clamped.rows == nil and clamped.scale == nil
    and clamped.textPct == nil and clamped.width == 240 and clamped.height == 181 and clamped.textSize == 14 and clamped.listScale == 100
    and clamped.point == "CENTER" and clamped.x == 350)

-- Clamps and enums of every new setting
local low = ns.NormalizeThreatList({ width = 1, height = 1, barHeight = 1, padding = -5, transparency = 0, background = -3,
    textSize = 1, listScale = 1, style = "x", numbers = 7, visibility = "never", specIcon = "yes", classColor = false })
check("minimums: width 150, height 60, bar 10, padding 0, transparency 30, background 0, text 8, scale 50", low.width == 150
    and low.height == 60 and low.barHeight == 10 and low.padding == 0 and low.transparency == 30 and low.background == 0
    and low.textSize == 8 and low.listScale == 50)
check("unknown enums fall back, booleans are strict", low.style == "default" and low.numbers == "compact"
    and low.visibility == "always" and low.specIcon == false and low.classColor == false)
local high = ns.NormalizeThreatList({ width = 9999, height = 9999, barHeight = 99, padding = 99, transparency = 500,
    background = 500, textSize = 999, listScale = 999, style = "thin", numbers = "complete", visibility = "hidden", specIcon = true })
check("maximums: width 800, height 800, bar 80, padding 20, transparency 100, background 100, text 40, scale 200", high.width == 800
    and high.height == 800 and high.barHeight == 80 and high.padding == 20 and high.transparency == 100
    and high.background == 100 and high.textSize == 40 and high.listScale == 200)
check("mode: sorted by default, interactive kept, unknown or secret fall back", cfg.mode == "sorted"
    and ns.NormalizeThreatList({ mode = "interactive" }).mode == "interactive"
    and ns.NormalizeThreatList({ mode = "x" }).mode == "sorted" and ns.NormalizeThreatList({ mode = SECRET }).mode == "sorted")
check("zone: everywhere, group and instance are kept, unknown or secret fall back to everywhere",
    ns.NormalizeThreatList({ zone = "group" }).zone == "group" and ns.NormalizeThreatList({ zone = "instance" }).zone == "instance"
    and ns.NormalizeThreatList({ zone = "everywhere" }).zone == "everywhere" and ns.NormalizeThreatList({ zone = "raid" }).zone == "everywhere"
    and ns.NormalizeThreatList({ zone = 3 }).zone == "everywhere" and ns.NormalizeThreatList({ zone = SECRET }).zone == "everywhere")
check("valid enums are kept", high.style == "thin" and high.numbers == "complete" and high.visibility == "hidden"
    and high.specIcon == true and high.classColor == true)
local odd = ns.NormalizeThreatList({ textSize = 15.6, listScale = 84, barHeight = 20.6, style = SECRET, padding = SECRET, background = "5" })
check("scale snaps to steps of 10, others round, secret and non-numbers use defaults", odd.listScale == 80 and odd.textSize == 16
    and odd.barHeight == 21 and odd.style == "default" and odd.padding == 4 and odd.background == 100)

-- Visibility logic
check("visibility always: shown in and out of combat", ns.ThreatListVisible("always", false, false)
    and ns.ThreatListVisible("always", true, false))
check("visibility in combat: only in combat", not ns.ThreatListVisible("combat", false, false)
    and ns.ThreatListVisible("combat", true, false))
check("visibility hidden: never", not ns.ThreatListVisible("hidden", true, false) and not ns.ThreatListVisible("hidden", false, false))
check("test, dialog or dragging override every mode", ns.ThreatListVisible("hidden", false, true)
    and ns.ThreatListVisible("combat", false, true))

-- Zone logic ("Show in"): everywhere, groups (a raid counts), dungeons and raids (party, raid, scenario)
check("zone everywhere: always", ns.ThreatListInZone("everywhere", false, nil) and ns.ThreatListInZone("everywhere", true, "party"))
check("zone group: only while grouped", ns.ThreatListInZone("group", true, nil) and not ns.ThreatListInZone("group", false, "party"))
check("zone instance: party, raid and scenario only", ns.ThreatListInZone("instance", false, "party")
    and ns.ThreatListInZone("instance", false, "raid") and ns.ThreatListInZone("instance", false, "scenario")
    and not ns.ThreatListInZone("instance", true, "none") and not ns.ThreatListInZone("instance", true, "pvp")
    and not ns.ThreatListInZone("instance", true, nil))
check("outside the zone: hidden in every visibility mode unless forced", not ns.ThreatListVisible("always", true, false, false)
    and not ns.ThreatListVisible("combat", true, false, false) and ns.ThreatListVisible("always", false, false, true)
    and ns.ThreatListVisible("always", false, false, nil) and ns.ThreatListVisible("hidden", false, true, false)
    and not ns.ThreatListVisible("hidden", false, false, true))

-- Numbers formatting (readable values; the game rounds secret ones)
check("compact: whole percent", ns.FormatThreatValue(87.4, false) == "87%" and ns.FormatThreatValue(87.5, false) == "88%"
    and ns.FormatThreatValue(100, false, 0) == "100%")
check("complete: one decimal", ns.FormatThreatValue(87.4, true) == "87.4%" and ns.FormatThreatValue(100, true) == "100.0%"
    and ns.FormatThreatValue(5, true, 0) == "5.0%")
check("complete with a gap to the holder", ns.FormatThreatValue(87.4, true, 12.6) == "87.4% (-12.6)"
    and ns.FormatThreatValue(87.4, false, 12.6) == "87%")
_G.GetLocale = function() return "deDE" end
check("complete in German: decimal comma", ns.FormatThreatValue(87.4, true, 12.6) == "87,4% (-12,6)")
_G.GetLocale = function() return "enUS" end
check("secret values: game rounding only, also in complete mode", ns.FormatThreatValue(SECRET, false) == "protected%"
    and ns.FormatThreatValue(SECRET, true, 5) == "protected%" and ns.FormatThreatValue(nil, true) == "")

-- Icon choice: spec when asked for and known, else class, else none
local kind, art = ns.ThreatListIcon(true, "spec.tga", "classicon-mage")
check("spec icon preferred when on and known", kind == "spec" and art == "spec.tga")
kind, art = ns.ThreatListIcon(true, nil, "classicon-mage")
check("spec icon unknown: class icon fallback", kind == "class" and art == "classicon-mage")
kind, art = ns.ThreatListIcon(false, "spec.tga", "classicon-mage")
check("spec icon off: class icon", kind == "class" and art == "classicon-mage")
check("no spec and no class atlas: no icon", ns.ThreatListIcon(true, nil, nil) == nil)
driver._OnEvent(driver, "PLAYER_LOGIN")
check("off: no events, no OnUpdate, no window", next(driver._events) == nil and driver._OnUpdate == nil
    and ns.threatList == nil)

-- Unit lists
local function tokens(list)
    local out = {}
    for i, u in ipairs(list) do out[i] = u.unit .. (u.owner and ("<" .. u.owner) or "") end
    return table.concat(out, ",")
end
check("party: player and pet first, every pet after its owner",
    tokens(ns.ThreatListUnits(false, 2)) == "player,pet<player,party1,partypet1<party1,party2,partypet2<party2")
check("raid: raid tokens and raid pets only, no extra player",
    tokens(ns.ThreatListUnits(true, 2)) == "raid1,raidpet1<raid1,raid2,raidpet2<raid2")

-- Readable values: sorted by threat %
local function partyWorld()
    world.raid, world.party, world.count = false, true, 2
    world.units = { player = { name = "Me", class = "MAGE" }, pet = { name = "Pet", class = "WARLOCK" },
        party1 = { name = "Tank", class = "WARRIOR" }, party2 = { name = "Hunter", class = "HUNTER" },
        partypet2 = { name = "Wolf", class = "WARRIOR" } }
    world.threat = { player = { false, 1, 40 }, pet = { false, 0, 10 }, party1 = { true, 3, 100 },
        party2 = { false, 1, 75 }, partypet2 = { false, 0, 5 } }
end
partyWorld()
cfg.enabled = true
ns.RefreshThreatList()
local list = ns.threatList
local function row(i) return list.rows[i] end
local function shownNames()
    local out = {}
    for _, r in ipairs(list.rows) do if r._shown then out[#out + 1] = tostring(r.name._text) end end
    return table.concat(out, ",")
end
check("on: the four update events are registered", driver._events.PLAYER_TARGET_CHANGED and driver._events.GROUP_ROSTER_UPDATE
    and driver._events.UNIT_THREAT_LIST_UPDATE and driver._events.UNIT_THREAT_SITUATION_UPDATE)
check("readable: sorted descending by threat, holder first", shownNames() == "Tank,Hunter,Me,Pet,Wolf", shownNames())
check("readable: bars and texts carry the percent, holder = 100", row(1).bar._value == 100 and row(2).bar._value == 75
    and row(3).bar._value == 40 and row(1).value._text == "100%" and row(3).value._text == "40%")
check("holder is marked: gold value and tank icon", row(1).value._rgb[2] == 0.82 and row(1).tank._shown
    and row(2).value._rgb[2] == 1 and not row(2).tank._shown)
check("the player's row is highlighted, no other", row(3).mark._shown and not row(1).mark._shown
    and not row(4).mark._shown and not row(2).mark._shown)
check("header shows the target, window shown", list.title._text == "Hogger" and list._shown)
check("class-colored bars; a pet takes its owner's color, dimmed", row(1).bar._rgb[1] == 0.78
    and close(row(4).bar._rgb[1], 0.25 * 0.6) and close(row(5).bar._rgb[2], 0.83 * 0.6))
check("class icon from the atlas; missing atlas hides the icon", row(1).icon._atlas == "classicon-warrior"
    and row(1).icon._shown and not row(2).icon._shown)

-- Spec icons: own spec, inspected spec, otherwise the class icon
cfg.specIcon = true
world.spec, world.inspect = 1, { party1 = 73 }
ns.RefreshThreatList()
check("spec icon: own spec, inspected spec, pet of the player", row(1).icon._texture == "Interface\\Icons\\Spec73"
    and row(3).icon._texture == "Interface\\Icons\\SpecMine" and row(4).icon._texture == "Interface\\Icons\\SpecMine")
check("spec icon: missing spec info falls back to the class icon (none when the atlas is missing)",
    not row(2).icon._shown and not row(5).icon._shown)
world.inspect = {}
world.units.party2.class = "WARRIOR"
ns.RefreshThreatList()
check("spec icon: not inspected, class icon from the atlas", row(2).icon._atlas == "classicon-warrior" and row(2).icon._shown)
world.units.party2.class = "HUNTER"
cfg.specIcon = false
ns.RefreshThreatList()

-- Height limits visible rows.
cfg.height = 123
ns.RefreshThreatList()
check("height limits the list", shownNames() == "Tank,Hunter,Me" and not row(4)._shown and not row(5)._shown)
cfg.height = 181
ns.RefreshThreatList()

-- Raid: the player appears once, through its raid token
local me = { name = "Me", class = "MAGE" }
world.raid, world.party, world.count = true, false, 3
world.units = { player = me, raid1 = { name = "Tank", class = "WARRIOR" }, raid2 = me,
    raid3 = { name = "Hunter", class = "HUNTER" }, raidpet3 = { name = "Wolf" } }
world.threat = { player = { false, 1, 40 }, raid1 = { true, 3, 100 }, raid2 = { false, 1, 40 },
    raid3 = { false, 1, 75 }, raidpet3 = { false, 0, 5 } }
ns.UpdateThreatList()
local entries = ns.CollectThreatList("target")
local playerTokens = 0
for _, e in ipairs(entries) do if e.unit == "player" then playerTokens = playerTokens + 1 end end
check("raid: the player is listed once", shownNames() == "Tank,Hunter,Me,Wolf" and #entries == 4 and playerTokens == 0,
    shownNames())
check("raid: the player's raid row is highlighted", row(3).mark._shown and not row(4).mark._shown)

-- Secret values: no compare, unsorted (holder first, then group order), native bar + game rounding, one log line.
TrisThreatDB.debugLog = true
ns.Log.Clear("safe")
partyWorld()
world.threat.party2 = { false, 1, SECRET }
ns.UpdateThreatList()
check("secret: holder first, then group order", shownNames() == "Tank,Me,Pet,Hunter,Wolf", shownNames())
check("secret: the bar gets the secret value, the text the game's rounding", row(4).bar._value == SECRET
    and row(4).value._text == "protected%" and row(2).value._text == "40%")
ns.UpdateThreatList()
local lines = ns.Log.Lines("safe")
check("secret: logged once", #lines == 1 and lines[1]:find("threat list target secret", 1, true) ~= nil, #lines)
world.threat.party1 = { SECRET, SECRET, 100 }
ns.UpdateThreatList()
check("secret status and tanking: plain group order", shownNames() == "Me,Pet,Tank,Hunter,Wolf", shownNames())
partyWorld()
ns.UpdateThreatList()
lines = ns.Log.Lines("safe")
check("back to readable: one more line", #lines == 2 and lines[2]:find("threat list target readable", 1, true) ~= nil)
TrisThreatDB.debugLog = false

-- Header name may be secret: passed through unchanged
world.targetName = SECRET
ns.UpdateThreatList()
check("secret target name goes to SetText as is", list.title._text == SECRET)
world.targetName = "Hogger"

-- Visibility
world.target = false
ns.UpdateThreatList()
check("always, no target: stays shown with the last values", list._shown and shownNames() ~= "")
world.target, world.threat = true, {}
ns.UpdateThreatList()
check("always, target without a threat list: still the last values", list._shown and shownNames() ~= "")
ns.previewWanted = function() return true end
ns.UpdateThreatList()
check("settings open: header only, to drag it into place", list._shown and list.title._text == "Threat list"
    and shownNames() == "")
ns.previewWanted = nil

cfg.enabled = false
ns.RefreshThreatList()
ns.OpenThreatListOptions()
local menu = ns.threatListOptions
check("main settings opens the list menu without a target when the list is off", menu._shown and list._shown
    and not cfg.enabled)
TrisThreatDB.debugLog = true
ns.Log.Clear("safe")
ns.SetThreatListTest(true)
check("test mode uses labeled sample rows without a target", list.title._text == "Threat list demo"
    and row(1).name._text == "Ironward" and #ns.Log.Lines("safe") == 0)
local ctl = menu.controls
check("dialog keeps the look settings plus spec icon, class color and the buttons", ctl.style and ctl.numbers and ctl.width == nil
    and ctl.height == nil and ctl.barHeight and ctl.padding and ctl.transparency and ctl.background and ctl.textSize == nil and ctl.listScale
    and menu.spec and menu.classColor and menu.test and menu.revert)
check("dialog has no mode, visibility, lock position or reset (main window), but a test mode checkbox", ctl.mode == nil
    and ctl.visibility == nil and menu.lock == nil and menu.reset == nil and menu._height == 456)
local rowsOfDialog = 0
for _ in pairs(ctl) do rowsOfDialog = rowsOfDialog + 1 end
check("dialog rows: style, numbers, bar height, padding, transparency, background and scale", rowsOfDialog == 7, rowsOfDialog)
check("sliders use the client's stepper template: range, steps and a formatted value",
    ctl.barHeight.widget._init[2] == 10 and ctl.barHeight.widget._init[3] == 80 and ctl.barHeight.widget._init[4] == 70
    and ctl.listScale.widget._init[4] == 15 and ctl.listScale.widget._init[5][5](80) == "80%"
    and ctl.padding.widget._init[5][5](4) == "4")
ns.ChangeThreatList("textSize", 21)
check("text size in points changes names and values live in the demo", cfg.textSize == 21 and row(1).name._textHeight == 21
    and row(1).value._textHeight == 21 and row(1).name._flags == "OUTLINE")
ns.ChangeThreatList("fontOutline", "thick")
check("outline thick, none and outline reach the glyphs", row(1).name._flags == "THICKOUTLINE")
ns.ChangeThreatList("fontOutline", "none")
check("outline none", row(1).name._flags == "")
ns.ChangeThreatList("fontOutline", "outline")
ns.ChangeThreatList("font", "game:Fonts\\ARIALN.TTF")
check("a built-in font changes the face", row(1).name._font == "Fonts\\ARIALN.TTF" and row(1).value._font == "Fonts\\ARIALN.TTF")
ns.ChangeThreatList("font", "lsm:Gone")
check("a vanished shared font falls back to the default face", row(1).name._font ~= "lsm:Gone" and row(1).name._font ~= "Fonts\\ARIALN.TTF")
ns.ChangeThreatList("font", "default")
check("bad font keys normalize to default", ns.NormalizeThreatList({ font = 5 }).font == "default"
    and ns.NormalizeThreatList({ font = SECRET }).font == "default" and ns.NormalizeThreatList({ fontOutline = "x" }).fontOutline == "outline")
ns.ChangeThreatList("textSize", 14)
ctl.listScale.widget._callback(nil, 150)
check("scale scales the window and keeps its screen position", cfg.listScale == 150 and list._scale == 1.5
    and math.abs(list._point[4] * 1.5 - cfg.x) < 1e-9)
ctl.listScale.change(100)
ctl.barHeight.widget._callback(nil, 40)
ctl.padding.widget._callback(nil, 10)
check("bar height and padding change row height and capacity live", cfg.barHeight == 40 and cfg.padding == 10
    and row(1)._height == 40 and row(2)._shown and not row(3)._shown)
ctl.padding.change(4)
ctl.barHeight.change(25)
check("controls restore the default rows", row(5)._shown and row(1)._height == 25)
ctl.transparency.change(70)
ctl.background.change(30)
check("transparency is the window alpha, background the backdrop alpha", close(list._alpha, 0.7) and close(list.bg._alpha, 0.3))
ctl.transparency.change(100)
ctl.background.change(100)
ctl.style.change("bordered")
check("style bordered: border shown, header 32", list.border._shown and list.header._height == 32)
ctl.style.change("thin")
check("style thin: no border, low header", not list.border._shown and list.header._height == 22)
ctl.style.change("default")
ctl.numbers.change("complete")
check("numbers complete: one decimal and the gap, demo included", row(3).value._text == "87.4% (-12.6)"
    and row(1).value._text == "100.0%", row(3).value._text)
ctl.numbers.change("compact")
check("numbers compact: whole percent", row(3).value._text == "87%" and row(1).value._text == "100%")
menu.classColor:SetChecked(false)
menu.classColor._OnClick(menu.classColor)
check("class color off: neutral bars", row(1).bar._rgb[1] == 0.55 and row(1).bar._rgb[3] == 0.6 and cfg.classColor == false)
menu.classColor:SetChecked(true)
menu.classColor._OnClick(menu.classColor)
check("class color on: class colors again", row(1).bar._rgb[1] == 0.78)
check("spec icon off: class icon", row(1).icon._atlas == "classicon-warrior" and row(1).icon._texture == nil)
menu.spec:SetChecked(true)
menu.spec._OnClick(menu.spec)
check("spec icon on: spec texture where known, class icon fallback where not", cfg.specIcon == true
    and row(1).icon._texture == "Interface\\Icons\\Ability_Warrior_DefensiveStance" and row(1).icon._shown
    and row(4).icon._atlas == "classicon-druid" and row(4).icon._shown)
menu.spec:SetChecked(false)
menu.spec._OnClick(menu.spec)
local radios, root = {}, nil
root = { CreateRadio = function(_, label, isSelected, setSelected, value)
    radios[#radios + 1] = { label = label, isSelected = isSelected, setSelected = setSelected, value = value }
end }
ctl.style.widget._menu(nil, root)
check("dropdown menu: one radio per option, selection read from and written to the settings", #radios == 3
    and radios[1].label == "Default" and radios[2].label == "Bordered" and radios[3].label == "Thin"
    and radios[1].isSelected("default") and radios[1].isSelected(radios[1].value) and not radios[2].isSelected(radios[2].value))
radios[2].setSelected(radios[2].value)
check("choosing a radio saves the option", cfg.style == "bordered")
cfg.style = "default"
-- Visibility is set in the main window; the open dialog and test mode keep the list visible so changes can be seen.
cfg.visibility = "hidden"
ns.RefreshThreatList()
check("visibility hidden: open dialog still shows the list", list._shown and cfg.visibility == "hidden")
-- Revert Changes: back to what the dialog opened with; mode, visibility and lock are not part of it
cfg.zone, cfg.locked = "group", true
ctl.barHeight.change(33)
ctl.style.change("thin")
menu.revert._OnClick(menu.revert)
check("revert changes leaves visibility, lock and zone alone", cfg.visibility == "hidden" and cfg.zone == "group"
    and cfg.locked == true)
cfg.visibility, cfg.zone, cfg.locked = "always", "everywhere", false
ns.RefreshThreatList()
check("revert changes restores the values from opening", cfg.width == 240
    and cfg.style == "default" and cfg.textSize == 14 and cfg.listScale == 100 and cfg.numbers == "compact" and cfg.barHeight == 25
    and cfg.classColor == true and cfg.specIcon == false)
-- Reset position (main window button -> ns.ResetThreatListPosition) keeps all other settings
ctl.style.change("bordered")
cfg.point, cfg.x, cfg.y = "TOPLEFT", 10, -10
ns.ResetThreatListPosition()
check("reset position moves only the window", cfg.point == "CENTER" and cfg.x == 350 and cfg.y == -100
    and cfg.style == "bordered")
ctl.style.change("default")
ns.ChangeThreatList("textSize", 21)
check("larger text raises text height for the demo rows", row(1).name._textHeight == 21)
ns.ChangeThreatList("textSize", 14)
local synced = 0
ns.SyncThreatListSection = function() synced = synced + 1 end
world.combat = true
driver._OnEvent(driver, "PLAYER_REGEN_DISABLED")
check("combat stops the test and tells the main window", ns.ThreatListTesting() == false and shownNames() == "" and synced == 1)
ns.SetThreatListTest(true)
check("test mode cannot start in combat", ns.ThreatListTesting() == false and shownNames() == "")
world.combat = false
driver._OnEvent(driver, "PLAYER_REGEN_ENABLED")
ns.SetThreatListTest(true)
check("leaving combat: test mode can start again", ns.ThreatListTesting() == true and list.title._text == "Threat list demo"
    and synced == 2)
ns.SetThreatListTest(false)
check("test mode off again", ns.ThreatListTesting() == false)
ns.SyncThreatListSection = nil
menu:Hide()
TrisThreatDB.debugLog = false
partyWorld()
cfg.enabled = true
ns.RefreshThreatList()

-- Visibility modes on the real list (dialog closed, no test mode)
cfg.visibility = "combat"
ns.RefreshThreatList()
check("in combat only: hidden out of combat", not list._shown)
world.combat = true
driver._OnEvent(driver, "PLAYER_REGEN_DISABLED")
check("in combat only: shown after entering combat", list._shown and shownNames() == "Tank,Hunter,Me,Pet,Wolf", shownNames())
world.combat = false
driver._OnEvent(driver, "PLAYER_REGEN_ENABLED")
check("in combat only: hidden again after combat", not list._shown)
cfg.visibility = "hidden"
world.combat = true
ns.RefreshThreatList()
check("hidden: not shown even in combat", not list._shown)
cfg.visibility = "always"
world.combat = false
ns.RefreshThreatList()
check("always: shown out of combat", list._shown)

-- Zone ("Show in"): everywhere (default), groups, dungeons and raids; it combines with the visibility mode.
check("zone events: entering the world and changing the zone are registered", driver._events.PLAYER_ENTERING_WORLD
    and driver._events.ZONE_CHANGED_NEW_AREA and driver._events.GROUP_ROSTER_UPDATE)
local function fire(event) -- an event, then the next allowed frame
    clock = clock + 0.3
    driver._OnEvent(driver, event)
    if driver._OnUpdate then driver._OnUpdate(driver, 0.016) end
end
world.raid, world.party, world.instance = false, false, nil
ns.RefreshThreatList()
check("zone everywhere: shown solo in the open world", cfg.zone == "everywhere" and list._shown)
cfg.zone = "group"
ns.RefreshThreatList()
check("zone group: hidden while solo", not list._shown)
world.party = true
fire("GROUP_ROSTER_UPDATE")
check("zone group: shown when a party forms", list._shown and shownNames() == "Tank,Hunter,Me,Pet,Wolf", shownNames())
world.party = false
fire("GROUP_ROSTER_UPDATE")
check("zone group: hidden again when the group ends", not list._shown)
world.party, world.raid, world.count = false, true, 1
world.units.raid1, world.threat.raid1 = { name = "Raider", class = "MAGE" }, { false, 1, 50 }
fire("GROUP_ROSTER_UPDATE")
check("zone group: a raid counts as a group", list._shown and shownNames() == "Raider", shownNames())
partyWorld()
world.party = false
cfg.zone = "instance"
ns.RefreshThreatList()
check("zone instance: hidden in the open world, also in a group", not list._shown)
world.party = true
fire("GROUP_ROSTER_UPDATE")
check("zone instance: a group alone is not enough", not list._shown)
for _, kind in ipairs({ "party", "raid", "scenario" }) do
    world.instance = kind
    fire("ZONE_CHANGED_NEW_AREA")
    check("zone instance: shown in " .. kind, list._shown)
end
for _, kind in ipairs({ "pvp", "arena", "none" }) do
    world.instance = kind
    fire("ZONE_CHANGED_NEW_AREA")
    check("zone instance: hidden in " .. kind, not list._shown)
end
world.instance = nil
fire("PLAYER_ENTERING_WORLD")
check("entering the world asks again after a second (IsInInstance can be stale)", #timers == 1 and timers[1].seconds == 1)
world.instance = "party"
timers[1].fn()
check("the timer refresh shows the list once the instance is known", list._shown)
timers = {}
_G.IsInInstance = function() error("not available") end
cfg.zone = "instance"
ns.UpdateThreatList()
check("IsInInstance failing (pcall): treated as outside, no error", not list._shown)
_G.IsInInstance = function() return world.instance ~= nil, world.instance end
cfg.visibility = "combat"
world.instance, world.combat = "raid", false
ns.RefreshThreatList()
check("zone and visibility combine: right zone, out of combat: hidden", not list._shown)
world.combat = true
fire("PLAYER_REGEN_DISABLED")
check("zone and visibility combine: right zone, in combat: shown", list._shown)
world.instance = nil
fire("ZONE_CHANGED_NEW_AREA")
check("zone and visibility combine: wrong zone, in combat: hidden", not list._shown)
world.combat = false
cfg.visibility = "always"
ns.RefreshThreatList()
check("wrong zone, always: hidden", not list._shown)
-- Bypass: settings window, options dialog, test mode, moving or resizing show the list in any zone.
ns.previewWanted = function() return true end
ns.UpdateThreatList()
check("zone bypass: the open settings window shows the list", list._shown)
ns.previewWanted = nil
ns.UpdateThreatList()
check("zone bypass ends with the settings window", not list._shown)
ns.OpenThreatListOptions()
check("zone bypass: the open options dialog shows the list", list._shown)
ns.threatListOptions:Hide()
check("zone bypass ends with the dialog", not list._shown)
ns.SetThreatListTest(true)
check("zone bypass: test mode shows the list", list._shown and list.title._text == "Threat list demo")
ns.SetThreatListTest(false)
check("zone bypass ends with test mode", not list._shown)
ns.SetThreatListTest(true)
list.header._OnDragStart(list.header)
ns.SetThreatListTest(false)
check("zone bypass: moving the list keeps it shown", list._shown and list._moving == true)
list.header._OnDragStop(list.header)
ns.UpdateThreatList()
check("zone bypass ends after the move", not list._shown)
cfg.zone = "everywhere"
ns.RefreshThreatList()
check("zone everywhere again: shown", list._shown)

-- Throttle: events set the dirty flag (OnUpdate), at most one rebuild per 0.2 s
local updates, realUpdate = 0, ns.UpdateThreatList
ns.UpdateThreatList = function() updates = updates + 1 end
clock = 10
driver._OnEvent(driver, "UNIT_THREAT_LIST_UPDATE", "target")
check("an event only sets the dirty flag", updates == 0 and driver._OnUpdate ~= nil)
driver._OnUpdate(driver, 0.016)
check("next frame rebuilds once and stops the OnUpdate", updates == 1 and driver._OnUpdate == nil)
clock = 10.05
driver._OnEvent(driver, "UNIT_THREAT_SITUATION_UPDATE", "party1")
driver._OnEvent(driver, "PLAYER_TARGET_CHANGED")
driver._OnUpdate(driver, 0.016)
check("within 0.2 s: no rebuild yet", updates == 1 and driver._OnUpdate ~= nil)
clock = 10.2
driver._OnUpdate(driver, 0.016)
check("after 0.2 s: one rebuild for both events", updates == 2 and driver._OnUpdate == nil)
ns.UpdateThreatList = realUpdate

-- Drag and resize save UIParent units; locking leaves the settings link available.
ns.UpdateThreatList()
ns.RefreshThreatList()
list.header._OnDragStart(list.header)
check("unlocked header starts moving", list._moving == true)
list.header._OnDragStop(list.header)
check("drag stop saves the position", cfg.point == "TOPLEFT" and cfg.x == 100 and cfg.y == 700 - 768
    and list._point[1] == "TOPLEFT" and list._point[4] == 100 and list._point[5] == 700 - 768)
list.grip._OnMouseDown(list.grip, "LeftButton")
list:SetSize(320, 123)
list.grip._OnMouseUp(list.grip, "LeftButton")
check("resize grip persists dimensions and updates visible rows", cfg.width == 320 and cfg.height == 123
    and shownNames() == "Tank,Hunter,Me")
list.header._OnDragStart(list.header)
list:Hide()
check("hidden mid-drag: the move stops", list._moving == false)
cfg.locked = true
ns.RefreshThreatList()
list.header._OnDragStart(list.header)
check("locked: no drag or resize grip", list._moving == false and list.header._mouse == false and not list.grip._shown)
list.gear._OnClick(list.gear)
check("locked: gear still opens settings", menu._shown)
menu:Hide()

-- Off again
driver._OnEvent(driver, "UNIT_THREAT_LIST_UPDATE", "target")
cfg.enabled = false
ns.RefreshThreatList()
check("off again: events and OnUpdate removed, window hidden", next(driver._events) == nil and driver._OnUpdate == nil
    and not list._shown)

-- Interactive mode: secure click rows, frozen in combat. `violations` records every protected call made in combat.
check("sorted mode created no secure frame and no row container", secureCreated == 0 and list.secureRows == nil
    and #violations == 0)
local function clearViolations() for i = #violations, 1, -1 do violations[i] = nil end end
partyWorld()
world.combat, world.hostile = false, { target = true }
cfg.locked, cfg.enabled, cfg.mode, cfg.visibility, cfg.width, cfg.height = false, true, "interactive", "always", 240, 300
ns.RefreshThreatList()
local srows = list.secureRows
local hostFrame = srows[1]._parent
local function units() -- bound unit of every active row, in row order
    local out = {}
    for _, r in ipairs(srows) do if r.active then out[#out + 1] = tostring(r:GetAttribute("unit")) end end
    return table.concat(out, ",")
end
local function texts(field)
    local out = {}
    for _, r in ipairs(srows) do if r.active then out[#out + 1] = tostring(r[field]._text) end end
    return table.concat(out, ",")
end
check("interactive: secure click rows bound to their unit, sorted like the plain list",
    secureCreated == 5 and units() == "party1,party2,player,pet,partypet2" and srows[1]:GetAttribute("type1") == "target"
    and texts("name") == "Tank,Hunter,Me,Pet,Wolf", units())
check("interactive: rank numbers and percent texts", texts("rank") == "1.,2.,3.,4.,5." and texts("value") == "100%,75%,40%,10%,5%",
    texts("rank"))
check("protected design: rows live in their own container anchored to UIParent, the window stays unprotected",
    hostFrame._protected and not list._protected and hostFrame._point[2] == UIParent and srows[1]._point[2] == hostFrame
    and hostFrame._shown and #violations == 0)
check("interactive registers the focus and target-of-target events", driver._events.UNIT_TARGET and driver._events.PLAYER_FOCUS_CHANGED)

-- Combat: freeze at PLAYER_REGEN_DISABLED, values and rank only.
world.combat = true
driver._OnEvent(driver, "PLAYER_REGEN_DISABLED")
clearViolations()
local shownBefore = secureCreated
world.threat.player = { true, 3, 100 }
world.threat.party1 = { false, 1, 60 }
ns.UpdateThreatList()
check("combat: the row order and unit binding stay frozen while the values change",
    units() == "party1,party2,player,pet,partypet2" and texts("name") == "Tank,Hunter,Me,Pet,Wolf", units())
check("combat: bars and percent texts update", srows[1].bar._value == 60 and srows[3].bar._value == 100
    and texts("value") == "60%,75%,100%,10%,5%", texts("value"))
check("combat: the rank text is the live rank from readable values", texts("rank") == "3.,2.,1.,4.,5.", texts("rank"))
check("combat: no SetAttribute, SetPoint, Show, Hide or SetSize on a protected frame", #violations == 0,
    table.concat(violations, ","))
world.threat.party2 = { false, 1, SECRET }
ns.UpdateThreatList()
check("combat with a secret value: rank is the frozen position, the bar takes the secret value untouched",
    texts("rank") == "1.,2.,3.,4.,5." and srows[2].bar._value == SECRET and units() == "party1,party2,player,pet,partypet2")
world.threat.party2 = { false, 1, 75 }
world.units.party3, world.threat.party3, world.count = { name = "Newbie", class = "MAGE" }, { false, 1, 50 }, 3
ns.UpdateThreatList()
driver._OnEvent(driver, "UNIT_THREAT_LIST_UPDATE", "target")
driver._OnUpdate(driver, 0.016)
check("combat: a player joining mid-combat gets no row and no secure frame is created",
    units() == "party1,party2,player,pet,partypet2" and secureCreated == shownBefore and #violations == 0)
list.header._OnDragStart(list.header)
list.grip._OnMouseDown(list.grip, "LeftButton")
check("combat: moving and resizing are refused", not list._moving and not list.resizing and #violations == 0)
local savedPoint = list._point
ns.RefreshThreatList()
check("combat: refresh leaves position and size of window and container alone", list._point == savedPoint and #violations == 0)
ns.ChangeThreatList("mode", "sorted")
check("combat: the mode cannot be changed (main window dropdown)", cfg.mode == "interactive" and #violations == 0)
ns.ChangeThreatList("specIcon", true)
check("combat: other settings still go through", cfg.specIcon == true and #violations == 0)
ns.ChangeThreatList("specIcon", false)
cfg.enabled = false
ns.RefreshThreatList()
check("combat: switching the list off only dims the container (alpha 0) and waits for the end of combat",
    hostFrame._alpha == 0 and hostFrame._shown and driver._events.PLAYER_REGEN_ENABLED and #violations == 0)
world.combat = false
driver._OnEvent(driver, "PLAYER_REGEN_ENABLED")
check("after combat the container is hidden", not hostFrame._shown and next(driver._events) == nil)
cfg.enabled = true
world.threat.player = { false, 1, 40 }
world.threat.party1 = { true, 3, 100 }
ns.RefreshThreatList()
check("out of combat the rows re-sort, the newcomer is bound and ranks follow",
    units() == "party1,party2,party3,player,pet,partypet2" and texts("rank") == "1.,2.,3.,4.,5.,6.", units())
cfg.visibility = "combat"
ns.RefreshThreatList()
check("visibility In Combat: container driven by a state driver, rows stay bound, window hidden",
    stateDrivers[hostFrame] == "visibility=[combat] show; hide" and units() == "party1,party2,party3,player,pet,partypet2"
    and not list._shown)
cfg.zone, world.instance = "instance", nil
ns.RefreshThreatList()
check("zone wrong + In Combat: no state driver (the rows would show in combat), container hidden, rows still bound",
    stateDrivers[hostFrame] == nil and not hostFrame._shown and units() == "party1,party2,party3,player,pet,partypet2")
world.instance = "party"
ns.RefreshThreatList()
check("zone right + In Combat: state driver again", stateDrivers[hostFrame] == "visibility=[combat] show; hide")
world.instance = nil
world.combat = true
clearViolations()
driver._OnEvent(driver, "PLAYER_REGEN_DISABLED")
ns.UpdateThreatList()
check("zone wrong in combat: window hidden, container only dimmed, nothing protected touched", not list._shown
    and hostFrame._alpha == 0 and #violations == 0)
world.combat = false
driver._OnEvent(driver, "PLAYER_REGEN_ENABLED")
cfg.zone, world.instance = "everywhere", nil
cfg.enabled = false
ns.RefreshThreatList()
check("list off with In Combat: no state driver stays on the container", stateDrivers[hostFrame] == nil and not hostFrame._shown)
cfg.enabled = true
ns.RefreshThreatList()
world.combat = true
clearViolations()
driver._OnEvent(driver, "PLAYER_REGEN_DISABLED")
check("visibility In Combat: window appears in combat, nothing protected is touched", list._shown and #violations == 0
    and units() == "party1,party2,party3,player,pet,partypet2")
world.hostile, world.units.focus = { focus = true }, { name = "Boss" }
ns.UpdateThreatList()
check("interactive mob: the focus when the target is a friend", list.title._text == "Boss" and #violations == 0)
world.combat = false
driver._OnEvent(driver, "PLAYER_REGEN_ENABLED")
cfg.visibility = "always"
world.hostile, world.units.focus = {}, nil
ns.RefreshThreatList()
check("without any hostile unit the rows still exist, header says Threat list", list.title._text == "Threat list"
    and units() == "party1,party2,party3,player,pet,partypet2" and stateDrivers[hostFrame] == nil)

-- Back to sorted: out of combat cleans up, in combat nothing protected is touched.
cfg.mode = "sorted"
ns.RefreshThreatList()
check("sorted again: container hidden, state driver removed, plain rows shown, no extra secure frame",
    not hostFrame._shown and stateDrivers[hostFrame] == nil and shownNames() == "Tank,Hunter,Newbie,Me,Pet,Wolf" and secureCreated == 6
    and not driver._events.UNIT_TARGET, shownNames())
world.combat, world.target = true, false
clearViolations()
ns.UpdateThreatList()
check("sorted in combat with a leftover container: no target keeps the last values, container untouched",
    list._shown and #violations == 0)
world.combat, world.target = false, true
ns.RefreshThreatList()
cfg.enabled, cfg.mode = false, "sorted"
ns.RefreshThreatList()

-- Without the client's templates the dialog still builds and works: plain slider, cycling button, backdrop.
missingTemplates.MinimalSliderWithSteppersTemplate = true
missingTemplates.WowStyle1DropdownTemplate = true
missingTemplates.DialogBorderTranslucentTemplate = true
local ns2 = {}
for _, chunk in ipairs(MODULES) do chunk("TrisThreat", ns2) end
TrisThreatDB = ns2.NormalizeDB({})
local cfg2 = TrisThreatDB.threatList
ns2.OpenThreatListOptions()
local p2 = ns2.threatListOptions
check("fallback dialog opens", p2._shown and p2.controls.padding.widget._OnValueChanged and p2.controls.style.widget._OnClick)
p2.controls.padding.widget._OnValueChanged(p2.controls.padding.widget, 6)
check("fallback slider changes the setting", cfg2.padding == 6)
check("fallback button shows the option", p2.controls.style.widget._text == "Default")
p2.controls.style.widget._OnClick()
check("fallback button cycles the option", cfg2.style == "bordered" and p2.controls.style.widget._text == "Bordered")
p2.controls.style.widget._OnClick()
p2.controls.style.widget._OnClick()
check("fallback button wraps around", cfg2.style == "default")
