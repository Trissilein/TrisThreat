local _, ns = ...
local unpack = unpack or table.unpack
local secret = issecretvalue or function() return false end

local ART = "Interface\\AddOns\\TrisThreat\\Assets\\"
local BUBBLE, BAR_LONG, BAR_THICK, NAME_WIDTH = 48, 72, 9, 110
local STEP, MAX_LIGHTS, MAX_VIEW = 64, 20, 40
local SIDES = { top = true, right = true, bottom = true, left = true }
local NEXT_SIDE = { top = "right", right = "bottom", bottom = "left", left = "top" }
local OLD_KEYS = { "hidden", "manual", "widgets", "group", "dock", "thresholds", "colors" }
local GRAY = 0.5
local RED = 0.33                        -- below this the bubble is red (= ns.MANAGO_STOPS[2][1])
local CAP_W, CAP_H, GAP_Y = 36, 18, 1    -- hover capsule, constant on-screen size (the controls are counter-scaled)
local FLASH = BUBBLE * 1.5
local SOUND_GAP = 1.5                   -- s: one warning sound at most per this time, over all bubbles
local dismissed = {} -- session only: auto bubbles the user removed

-- Fixed ramp: { percent / 100, r, g, b }. The curve for protected values and GetManaGoColor share it.
ns.MANAGO_STOPS = {
    { 0, 0.95, 0.18, 0.15 },     -- red
    { 0.33, 1, 0.55, 0.08 },     -- orange
    { 0.5, 1, 0.88, 0.12 },      -- yellow
    { 0.66, 0.62, 0.92, 0.22 },  -- light green
    { 1, 0.15, 0.82, 0.30 },     -- green
}
ns.MANAGO_BAR_COLOR = { 0.16, 0.44, 1 } -- the bar is always mana blue

-- Warning sounds: ids from SOUNDKIT (Blizzard_SharedXML/Mainline/SoundKitConstants.lua, Gethe/wow-ui-source, branch forever).
ns.MANAGO_SOUNDS = {
    { key = "none", label = "None" },
    { key = "raid", label = "Raid warning", id = 8959 },   -- SOUNDKIT.RAID_WARNING
    { key = "alarm", label = "Alarm", id = 12889 },        -- SOUNDKIT.ALARM_CLOCK_WARNING_3
    { key = "ready", label = "Ready check", id = 8960 },   -- SOUNDKIT.READY_CHECK
    { key = "ping", label = "Ping", id = 3175 },           -- SOUNDKIT.MAP_PING
}
local SOUND_BY_KEY = {}
for _, entry in ipairs(ns.MANAGO_SOUNDS) do SOUND_BY_KEY[entry.key] = entry end

-- Output channels for the warning sound (PlaySound's second argument) and the CVar that sets each channel's volume.
ns.MANAGO_CHANNELS = {
    { key = "Master", label = "Master", cvar = "Sound_MasterVolume" },
    { key = "SFX", label = "Effects", cvar = "Sound_SFXVolume" },
    { key = "Music", label = "Music", cvar = "Sound_MusicVolume" },
    { key = "Ambience", label = "Ambience", cvar = "Sound_AmbienceVolume" },
    { key = "Dialog", label = "Dialog", cvar = "Sound_DialogVolume" },
}
local CHANNEL_BY_KEY = {}
for _, entry in ipairs(ns.MANAGO_CHANNELS) do CHANNEL_BY_KEY[entry.key] = entry end

-- Volume: PlaySound has no gain argument, so the chosen channel's volume CVar is scaled down (volume % of the user's
-- own setting) for the length of the sound and put back afterwards. Taken from WoWraVox TTSDuck.lua (Duck.Restore /
-- lower): originals are saved to the SavedVariables BEFORE anything is lowered, restored by timer, after a failed
-- PlaySound, on logout/reload (PLAYER_LOGOUT) and on the next login, so a crash never leaves the game quiet.
-- The channel argument of PlaySound is the same as in WoWraVox.lua (PlaySound(id, channel)).
local SOUND_HOLD = 3 -- s: the lowered volume stays this long; warning sounds are shorter
local volumeToken = 0

local function readVolume(name)
    if type(GetCVar) ~= "function" then return nil end
    local ok, value = pcall(GetCVar, name)
    if ok and tonumber(value) then return value end
end

function ns.RestoreManaGoVolume(retry)
    volumeToken = volumeToken + 1
    local saved = type(TrisThreatDB) == "table" and TrisThreatDB.manaGoSaved
    if type(saved) ~= "table" then return end
    local outstanding = false
    for name, value in pairs(saved) do
        pcall(SetCVar, name, value)
        local expected, current = tonumber(value), tonumber(readVolume(name))
        -- WoW stores volume CVars as floats: accept the round-trip precision.
        if expected and current and math.abs(current - expected) <= math.abs(expected) * 1e-6 + 1e-9 then
            saved[name] = nil
        else
            outstanding = true
        end
    end
    if not outstanding then
        TrisThreatDB.manaGoSaved = nil
    elseif not retry and C_Timer and C_Timer.After then
        local mine = volumeToken
        C_Timer.After(0.5, function() if mine == volumeToken then ns.RestoreManaGoVolume(true) end end)
    end
end

-- Lowers the channel CVar to `fraction` of its original. Returns true when a CVar was changed.
local function lowerChannel(cvar, fraction)
    if type(SetCVar) ~= "function" or type(TrisThreatDB) ~= "table" then return false end
    local saved = type(TrisThreatDB.manaGoSaved) == "table" and TrisThreatDB.manaGoSaved or {}
    if saved[cvar] == nil then saved[cvar] = readVolume(cvar) end -- keep an original left by an interrupted restore
    local original = tonumber(saved[cvar])
    if not original then return false end
    TrisThreatDB.manaGoSaved = saved
    pcall(SetCVar, cvar, original * fraction)
    return true
end

-- Plays a warning sound by key on the configured channel and volume; "none" and unknown keys stay silent.
function ns.PlayManaGoSound(key)
    local entry = SOUND_BY_KEY[key]
    if not (entry and entry.id and type(PlaySound) == "function") then return false end
    local cfg = type(TrisThreatDB) == "table" and TrisThreatDB.manaGo or {}
    local channel = CHANNEL_BY_KEY[cfg.warnChannel] or CHANNEL_BY_KEY.Master
    local volume = type(cfg.warnVolume) == "number" and math.max(0, math.min(100, cfg.warnVolume)) or 100
    local lowered = volume < 100 and lowerChannel(channel.cvar, volume / 100)
    local ok = pcall(PlaySound, entry.id, channel.key)
    if lowered then
        if ok and C_Timer and C_Timer.After then
            volumeToken = volumeToken + 1
            local mine = volumeToken
            C_Timer.After(SOUND_HOLD, function() if mine == volumeToken then ns.RestoreManaGoVolume() end end)
        else
            ns.RestoreManaGoVolume()
        end
    end
    return ok
end

local guard = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_LOGOUT" }) do pcall(guard.RegisterEvent, guard, event) end
guard:SetScript("OnEvent", function() ns.RestoreManaGoVolume() end)

local function number(value, fallback, low, high)
    if secret(value) or type(value) ~= "number" or value ~= value then return fallback end
    return math.max(low, math.min(high, value))
end
local function get(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and not secret(value) and value ~= nil then return value end
end
local function text(key)
    return ns.L and ns.L[key] or key
end

----------------------------------------------------------------------------------------------------
-- Pure logic: color, identity, data model
----------------------------------------------------------------------------------------------------

function ns.GetManaGoColor(percent)
    if secret(percent) or type(percent) ~= "number" or percent ~= percent then return GRAY, GRAY, GRAY end
    local p = math.max(0, math.min(1, percent / 100))
    local stops = ns.MANAGO_STOPS
    for i = 2, #stops do
        local a, b = stops[i - 1], stops[i]
        if p <= b[1] then
            local t = (p - a[1]) / (b[1] - a[1])
            return a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, a[4] + (b[4] - a[4]) * t
        end
    end
    local last = stops[#stops]
    return last[2], last[3], last[4]
end

-- Linear curve over the same stops: Evaluate / UnitPowerPercent(unit, 0, false, curve) work on secret values.
function ns.BuildManaGoCurve()
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor and Enum and Enum.LuaCurveType) then return nil end
    local ok, curve = pcall(function()
        local c = C_CurveUtil.CreateColorCurve()
        c:SetType(Enum.LuaCurveType.Linear)
        for _, s in ipairs(ns.MANAGO_STOPS) do c:AddPoint(s[1], CreateColor(s[2], s[3], s[4])) end
        return c
    end)
    if ok then return curve end
end

-- Step curve for the pulse overlay: alpha 1 below the red threshold, 0 above. The 0.329 point keeps the step on the
-- right side of 0.33 whether the client snaps to the previous or the next point.
function ns.BuildManaGoAlphaCurve()
    if not (C_CurveUtil and C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step) then return nil end
    local ok, c = pcall(function()
        local c = C_CurveUtil.CreateCurve()
        c:SetType(Enum.LuaCurveType.Step)
        c:AddPoint(0, 1)
        c:AddPoint(RED - 0.001, 1)
        c:AddPoint(RED, 0)
        c:AddPoint(1, 0)
        return c
    end)
    if ok then return c end
end

-- "Name-Realm": GUIDs can be protected, the name stays stable over sessions.
function ns.ManaGoKey(name, realm, home)
    if type(name) ~= "string" or secret(name) or name == "" then return nil end
    if type(realm) ~= "string" or secret(realm) or realm == "" then realm = home end
    if type(realm) ~= "string" or secret(realm) or realm == "" then return name end
    return name .. "-" .. (realm:gsub("%s", ""))
end

local function homeRealm()
    return get(GetNormalizedRealmName) or get(GetRealmName)
end
local function unitKey(unit)
    if type(UnitFullName) ~= "function" then return nil end
    local ok, name, realm = pcall(UnitFullName, unit)
    if not ok then return nil end
    return ns.ManaGoKey(name, realm, homeRealm())
end

function ns.ResolveManaGo(who, candidates)
    if not who then return nil end
    for _, candidate in ipairs(candidates) do
        if candidate.key == who then return candidate end
    end
end

local function newLight(who, x, y)
    return { who = who, x = x, y = y, scale = 1, bar = "bottom", name = "top" }
end

local function seed(cfg)
    local key = unitKey("player")
    cfg.lights = { newLight(key, 0, 100) }
    cfg.pendingSelf = key == nil or nil -- the player's name is not known yet: Refresh fills it in
end

function ns.ResetManaGo(cfg)
    for key in pairs(dismissed) do dismissed[key] = nil end
    seed(cfg)
    return ns.NormalizeManaGo(cfg)
end

-- Repairs the saved table in place; old fields (hidden/manual/widgets/group/dock/thresholds/colors) are dropped.
function ns.NormalizeManaGo(cfg)
    cfg = type(cfg) == "table" and cfg or {}
    for _, key in ipairs(OLD_KEYS) do cfg[key] = nil end
    cfg.enabled = cfg.enabled == true
    cfg.auto = cfg.auto ~= false
    cfg.locked = cfg.locked == true
    cfg.visibility = (cfg.visibility == "combat" or cfg.visibility == "idle") and cfg.visibility or "always"
    cfg.warnSound = SOUND_BY_KEY[cfg.warnSound] and cfg.warnSound or "none"
    cfg.warnChannel = CHANNEL_BY_KEY[cfg.warnChannel] and cfg.warnChannel or "Master"
    cfg.warnVolume = math.floor(number(cfg.warnVolume, 100, 0, 100) + 0.5)
    cfg.pendingSelf = cfg.pendingSelf == true or nil
    local lights = type(cfg.lights) == "table" and cfg.lights or {}
    local kept = {}
    for _, light in ipairs(lights) do
        if type(light) == "table" and #kept < MAX_LIGHTS then
            light.who = type(light.who) == "string" and light.who ~= "" and light.who or nil
            light.x = number(light.x, 0, -10000, 10000)
            light.y = number(light.y, 0, -10000, 10000)
            light.scale = number(light.scale, 1, 0.5, 2)
            light.bar = SIDES[light.bar] and light.bar or "bottom"
            light.name = SIDES[light.name] and light.name or "top"
            kept[#kept + 1] = light
        end
    end
    for i = #lights, 1, -1 do lights[i] = nil end
    for i, light in ipairs(kept) do lights[i] = light end
    cfg.lights = lights
    if #lights == 0 then seed(cfg) end
    return cfg
end

function ns.ClampManaGoPosition(config, width, height, screenWidth, screenHeight)
    local xLimit = math.max(0, (screenWidth - width) / 2)
    local yLimit = math.max(0, (screenHeight - height) / 2)
    return number(config.x, 0, -xLimit, xLimit), number(config.y, 0, -yLimit, yLimit)
end

-- Friendly players of the group (the player always), with Name-Realm key, class and role.
function ns.GetManaGoCandidates()
    local units = { "player" }
    if get(IsInRaid) then
        for i = 1, get(GetNumGroupMembers) or 0 do units[#units + 1] = "raid" .. i end
    elseif get(IsInGroup) then
        for i = 1, get(GetNumSubgroupMembers) or 0 do units[#units + 1] = "party" .. i end
    end
    local result, seen = {}, {}
    for _, unit in ipairs(units) do
        if get(UnitExists, unit) and get(UnitIsPlayer, unit) then
            local ok, name, realm = pcall(UnitFullName, unit)
            local key = ok and ns.ManaGoKey(name, realm, homeRealm())
            if key and not seen[key] then
                local classOK, _, class = pcall(UnitClass, unit)
                seen[key] = true
                result[#result + 1] = {
                    key = key, unit = unit, name = name,
                    class = classOK and type(class) == "string" and not secret(class) and class or nil,
                    role = get(UnitGroupRolesAssigned, unit),
                }
            end
        end
    end
    return result
end

-- One entry per bubble: the saved lights, then (Auto) one temporary bubble per healer that has none.
-- A temporary bubble becomes a saved one as soon as it is touched.
function ns.BuildManaGoView(cfg, candidates, dismissed)
    local view, assigned = {}, {}
    for i, light in ipairs(cfg.lights) do
        view[i] = { light = light, index = i, candidate = ns.ResolveManaGo(light.who, candidates) }
        if light.who then assigned[light.who] = true end
    end
    if cfg.auto then
        local base, count = cfg.lights[#cfg.lights], 0
        for _, candidate in ipairs(candidates) do
            if #view >= MAX_VIEW then break end
            if candidate.role == "HEALER" and not assigned[candidate.key] and not (dismissed and dismissed[candidate.key]) then
                count = count + 1
                local light = newLight(candidate.key, base.x + count * STEP * base.scale, base.y)
                light.scale, light.bar, light.name = base.scale, base.bar, base.name
                view[#view + 1] = { light = light, index = #view + 1, candidate = candidate, virtual = true }
            end
        end
    end
    return view
end

-- Which hover controls a bubble offers. The first bubble has no x: only the Enable option removes it.
function ns.ManaGoControls(index, count, locked)
    local free = not locked
    return { plus = free and count < MAX_LIGHTS, close = free and index >= 2, size = free, dock = free, lock = locked == true }
end

-- Anchor of the bar or name on one side of the bubble. The side vocabulary and the gaps come from the
-- nameplate badge layout (ns.Layout); its corner anchors become centered edges here.
local function center(point)
    return (point == "BOTTOMLEFT" and "BOTTOM") or (point == "TOPLEFT" and "TOP") or point
end
function ns.ManaGoDock(side)
    local spec = ns.Layout("badge", SIDES[side] and side or "bottom", { barW = BUBBLE, barH = BUBBLE })
    local p = spec.points[1]
    return center(p[1]), center(p[3]), p[4], p[5]
end

-- Fixed capsule layout, independent of where the bar and name are docked. Units: on-screen px at the bubble's scale 1
-- (the controls frame is counter-scaled, so a unit is one UIParent unit), offsets from the bubble center, y up.
-- Left column: + (or the lock), bar position, name position. Right column: x, resize. The columns sit outside the
-- bubble and a vertical bar docked left/right; the middle row stays free for a name docked left/right.
-- Returns { slots = { key = { x, y } }, w, h } (w, h = hover zone, centered on the bubble, covers bubble and capsules).
function ns.ManaGoControlLayout(scale)
    local radius = BUBBLE * scale / 2
    local inner = radius + (BAR_THICK + ns.BADGE_GAP) * scale + 3    -- column edge nearest the bubble
    local band = 7 * scale + 1                                       -- half height of a name docked left/right
    local x = inner + CAP_W / 2
    local top = band + CAP_H / 2
    local third = top + CAP_H + GAP_Y                                -- center of the lowest row
    return {
        slots = {
            plus = { -x, top }, lockIcon = { -x, top }, dockBar = { -x, -top }, dockName = { -x, -third },
            close = { x, top }, grip = { x, -top },
        },
        w = 2 * (inner + CAP_W),
        h = 2 * math.max(radius, third + CAP_H / 2),
    }
end

----------------------------------------------------------------------------------------------------
-- Widget: bubble (well, lens, shade, gloss, ring), segmented bar, name, hover controls
----------------------------------------------------------------------------------------------------

-- ManaGoControls.tga: 4 x 4 cells of 128 x 64, one capsule each (see tools/Generate-ManaGoArt.py)
local CELL = { capsule = 0, glow = 1, plus = 2, close = 3, grip = 4, lock = 5, bar = 6, name = 7, dot = 8 }
local ORBIT_X, ORBIT_R = -14 * CAP_W / 64, 10.4 * CAP_W / 64   -- where the orbit icon sits in a capsule, in px from its center
local DOT = { top = { 0, 1 }, right = { 1, 0 }, bottom = { 0, -1 }, left = { -1, 0 } }

local function setCell(texture, cell)
    local col, row = cell % 4, math.floor(cell / 4)
    texture:SetTexCoord(col / 4, (col + 1) / 4, row / 4, (row + 1) / 4)
end

local function tip(frame, key)
    frame:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(text(key))
            GameTooltip:Show()
        end
    end)
    frame:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
end

-- Capsule button: glass pill, glyph on top, soft glow on hover. The orbit buttons also carry a marker dot.
local function capsule(parent, cell, tipKey, dotTint)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(CAP_W, CAP_H)
    local function layer(where, glyphCell, mode)
        local t = b:CreateTexture(nil, where)
        t:SetAllPoints()
        t:SetTexture(ART .. "ManaGoControls.tga")
        setCell(t, glyphCell)
        if mode then t:SetBlendMode(mode) end
        return t
    end
    layer("BACKGROUND", CELL.capsule)
    b.glyph = layer("ARTWORK", cell)
    layer("HIGHLIGHT", CELL.glow, "ADD")
    if dotTint then
        local dot = b:CreateTexture(nil, "OVERLAY")
        dot:SetSize(5.2, 5.2)
        dot:SetTexture(ART .. "ManaGoControls.tga")
        local col, row = CELL.dot % 4, math.floor(CELL.dot / 4)   -- the marker dot is the centered half of its cell
        dot:SetTexCoord((col + 0.25) / 4, (col + 0.75) / 4, row / 4, (row + 1) / 4)
        dot:SetVertexColor(unpack(dotTint))
        b.dot = dot
    end
    tip(b, tipKey)
    return b
end

-- Low-mana overlay (white-hot core, red halo), ADD, bigger than the bubble. Alpha is driven by an animation group.
local function flashTexture(parent)
    local t = parent:CreateTexture(nil, "OVERLAY", nil, 7)
    t:SetTexture(ART .. "ManaGoFlash.tga")
    t:SetBlendMode("ADD")
    t:SetSize(FLASH, FLASH)
    t:SetPoint("CENTER", parent, "CENTER", 0, 0)
    return t
end

function ns.CreateManaGoWidget(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(BUBBLE, BUBBLE)
    local function layer(file, where, sub)
        local t = f:CreateTexture(nil, where, nil, sub)
        t:SetAllPoints()
        t:SetTexture(ART .. file)
        return t
    end
    layer("ManaGoWell.tga", "BACKGROUND", 0)
    f.light = layer("ManaGoLens.tga", "ARTWORK", 0)      -- tinted with the mana color
    layer("ManaGoShade.tga", "ARTWORK", 1)
    layer("ManaGoGloss.tga", "ARTWORK", 2):SetBlendMode("ADD")
    layer("ManaGoRing.tga", "OVERLAY", 0)

    local box = CreateFrame("Frame", nil, f)
    box:SetSize(BAR_LONG, BAR_THICK)
    f.barBox = box
    f.track = box:CreateTexture(nil, "BACKGROUND")
    f.track:SetAllPoints()
    f.bar = CreateFrame("StatusBar", nil, box)
    f.bar:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
    f.bar:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
    f.bar:SetMinMaxValues(0, 1)
    f.bar:SetValue(0)
    f.sheen = f.bar:CreateTexture(nil, "OVERLAY")
    f.sheen:SetAllPoints()
    f.cuts = {}
    for i = 1, 4 do -- two dividers (33 / 66 %), each a dark line with a light line beside it
        local t = f.bar:CreateTexture(nil, "OVERLAY", nil, 1)
        if i % 2 == 1 then t:SetColorTexture(0, 0, 0, 0.85) else t:SetColorTexture(1, 1, 1, 0.16) end
        f.cuts[i] = t
    end

    f.nameButton = CreateFrame("Button", nil, f)
    f.nameButton:SetSize(NAME_WIDTH, 14)
    f.name = f.nameButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.name:SetAllPoints()
    f.name:SetWordWrap(false)
    f.name:SetShadowColor(0, 0, 0, 1)
    f.name:SetShadowOffset(1, -1)
    tip(f.nameButton, "Choose character")

    -- Low-mana warning. flash: three quick pulses, played by Lua when it can read the value (see updatePower).
    -- pulse: looping pulse inside a frame whose alpha updatePower sets from the step curve when the value is protected.
    f.flash = flashTexture(f)
    f.flash:Hide()
    f.flashGroup = f.flash:CreateAnimationGroup()
    for i = 1, 3 do
        local up = f.flashGroup:CreateAnimation("Alpha")
        up:SetFromAlpha(0)
        up:SetToAlpha(1)
        up:SetDuration(0.10)
        up:SetSmoothing("IN")
        up:SetOrder(2 * i - 1)
        local down = f.flashGroup:CreateAnimation("Alpha")
        down:SetFromAlpha(1)
        down:SetToAlpha(0)
        down:SetDuration(0.24)
        down:SetSmoothing("OUT")
        down:SetOrder(2 * i)
    end
    f.flashGroup:SetScript("OnPlay", function() f.flash:Show() end)
    f.flashGroup:SetScript("OnFinished", function() f.flash:Hide() end)
    f.flashGroup:SetScript("OnStop", function() f.flash:Hide() end)
    f.pulse = CreateFrame("Frame", nil, f)
    f.pulse:SetAllPoints(f)
    f.pulse:SetFrameLevel(f:GetFrameLevel() + 5)
    f.pulse:SetAlpha(0)
    local glow = flashTexture(f.pulse)
    f.pulseGroup = glow:CreateAnimationGroup()
    f.pulseGroup:SetLooping("BOUNCE")
    local beat = f.pulseGroup:CreateAnimation("Alpha")
    beat:SetFromAlpha(0.35)
    beat:SetToAlpha(1)
    beat:SetDuration(0.5)
    beat:SetSmoothing("IN_OUT")
    f.pulseGroup:Play()

    -- Hover controls: f.zone is the always-present hover rectangle (bubble plus both capsule columns, so the mouse can
    -- travel between them) and is counter-scaled (1 / bubble scale), so the capsules keep one on-screen size and stay
    -- sharp; f.controls holds the capsules and is shown on hover. See ns.ManaGoControlLayout.
    f.zone = CreateFrame("Frame", nil, f)
    local c = CreateFrame("Frame", nil, f.zone)
    c:SetAllPoints(f.zone)
    c:SetFrameLevel(f:GetFrameLevel() + 10)
    c:Hide()
    f.controls = c
    f.plus = capsule(c, CELL.plus, "Add bubble")
    f.close = capsule(c, CELL.close, "Remove bubble")
    f.grip = capsule(c, CELL.grip, "Resize")
    f.lockIcon = capsule(c, CELL.lock, "Locked: right-click to unlock")
    f.dockBar = capsule(c, CELL.bar, "Bar position", { 0.45, 0.7, 1 })
    f.dockName = capsule(c, CELL.name, "Name position", { 1, 0.86, 0.5 })
    return f
end

-- Horizontal bar above/below, vertical bar left/right: the artwork comes in both orientations.
local function orient(f, vertical)
    if f.vertical == vertical then return end
    f.vertical = vertical
    local suffix = vertical and "V" or ""
    f.barBox:SetSize(vertical and BAR_THICK or BAR_LONG, vertical and BAR_LONG or BAR_THICK)
    f.track:SetTexture(ART .. "ManaGoBarTrack" .. suffix .. ".tga")
    f.sheen:SetTexture(ART .. "ManaGoBarGloss" .. suffix .. ".tga")
    f.bar:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
    f.bar:SetStatusBarTexture(ART .. "ManaGoBarFill" .. suffix .. ".tga")
    f.bar:SetStatusBarColor(unpack(ns.MANAGO_BAR_COLOR))
    local span = (BAR_LONG - 2) / 3
    for i = 1, 4 do
        local t = f.cuts[i]
        local at = span * math.ceil(i / 2) + (i % 2 == 0 and 1 or 0) - 0.5
        t:ClearAllPoints()
        if vertical then
            t:SetSize(BAR_THICK - 2, 1)
            t:SetPoint("BOTTOMLEFT", f.bar, "BOTTOMLEFT", 0, at)
        else
            t:SetSize(1, BAR_THICK - 2)
            t:SetPoint("TOPLEFT", f.bar, "TOPLEFT", at, 0)
        end
    end
end

local function place(region, anchor, side)
    local point, relPoint, x, y = ns.ManaGoDock(side)
    region:ClearAllPoints()
    region:SetPoint(point, anchor, relPoint, x, y)
end

-- Capsules at their fixed spots; offsets are in the zone's own (counter-scaled) space, so only the bubble scale matters.
local function placeControls(f, scale)
    local layout, z = ns.ManaGoControlLayout(scale), f.zone
    z:SetScale(1 / scale)
    z:ClearAllPoints()
    z:SetPoint("CENTER", f, "CENTER", 0, 0)
    z:SetSize(layout.w, layout.h)
    for key, at in pairs(layout.slots) do
        local b = f[key]
        b:ClearAllPoints()
        b:SetPoint("CENTER", z, "CENTER", at[1], at[2])
    end
end

local function placeDot(button, side)
    local d = DOT[side]
    button.dot:ClearAllPoints()
    button.dot:SetPoint("CENTER", button, "CENTER", ORBIT_X + d[1] * ORBIT_R, d[2] * ORBIT_R)
end

local function dockWidget(f, light)
    orient(f, light.bar == "left" or light.bar == "right")
    place(f.barBox, f, light.bar)
    place(f.nameButton, light.name == light.bar and f.barBox or f, light.name)
    f.name:SetJustifyH(light.name == "left" and "RIGHT" or light.name == "right" and "LEFT" or "CENTER")
    placeDot(f.dockBar, light.bar)
    placeDot(f.dockName, light.name)
    placeControls(f, light.scale)
end

----------------------------------------------------------------------------------------------------
-- Runtime
----------------------------------------------------------------------------------------------------

local driver, curve, alphaCurve, dragging, view
local wasRed, lastSound, combatEnded = {}, nil, false -- wasRed[Name-Realm]: last readable state; combatEnded: set while the combat-end refresh runs
local pool, count, sinceHover = {}, 0, 0

local function currentConfig()
    return TrisThreatDB and TrisThreatDB.manaGo
end

local function classColor(class)
    local color = class and ((RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]) or (C_ClassColor and get(C_ClassColor.GetClassColor, class)))
    if color then return color.r, color.g, color.b end
    return 1, 1, 1
end

local function grayOut(f)
    f.bar:SetValue(0)
    f.light:SetVertexColor(GRAY, GRAY + 0.02, GRAY + 0.06)
    f.pulse:SetAlpha(0)
end

-- Low-mana warning (flash + sound) for one bubble. The sound is also limited over all bubbles (SOUND_GAP), so a wipe
-- that turns five bubbles red at once makes one sound, not five.
local function warn(f)
    f.flashGroup:Stop()
    f.flashGroup:Play()
    local cfg = currentConfig()
    local now = get(GetTime) or 0
    if cfg and cfg.warnSound ~= "none" and not (lastSound and now - lastSound < SOUND_GAP) then
        lastSound = now
        ns.PlayManaGoSound(cfg.warnSound)
    end
end

-- Readable vs protected power (the hard rule: a protected value is never compared and never used in arithmetic).
--  * Readable (own bubble, out of combat, most open-world cases): the value is compared with RED here, so Lua knows
--    when a bubble ENTERS red. Green -> red flashes three times and plays the sound once; red -> red does nothing.
--    When combat ends (PLAYER_REGEN_ENABLED) every bubble that is still red flashes and sounds once more.
--  * Protected (group units in combat or instances): there is no boolean to branch on. The value only goes into
--    SetValue, the color curve and the alpha curve. The alpha curve is a step (1 below RED, 0 above): the client
--    evaluates it and updatePower hands the result to SetAlpha of a looping pulse overlay, so a red bubble pulses
--    without Lua ever knowing. No flash, no sound in that case.
local function updatePower(f)
    local unit = f.unit
    if not unit then return grayOut(f) end
    local max = get(UnitPowerMax, unit, 0)
    if max == 0 or not UnitPowerPercent then return grayOut(f) end
    local ok, value = pcall(UnitPowerPercent, unit, 0, false, CurveConstants and CurveConstants.ZeroToOne)
    if not ok or (not secret(value) and type(value) ~= "number") then return grayOut(f) end
    f.bar:SetValue(value)
    if not secret(value) then
        f.pulse:SetAlpha(0)
        local red = value < RED
        if red and (combatEnded or not wasRed[f.key]) then warn(f) end
        wasRed[f.key] = red
        f.light:SetVertexColor(ns.GetManaGoColor(value * 100))
        return
    end
    local pulsing = false
    if alphaCurve then
        local alphaOK, result = pcall(UnitPowerPercent, unit, 0, false, alphaCurve)
        pulsing = alphaOK and pcall(f.pulse.SetAlpha, f.pulse, result)
    end
    if not pulsing then f.pulse:SetAlpha(0) end
    if curve then
        local colorOK, color = pcall(UnitPowerPercent, unit, 0, false, curve)
        if colorOK and pcall(function() f.light:SetVertexColor(color:GetRGB()) end) then return end
    end
    f.light:SetVertexColor(GRAY, GRAY + 0.02, GRAY + 0.06)
end

-- Bubble center as an offset from the screen center, in UIParent units (what the saved x/y mean).
local function offsetOf(f)
    local x, y = f:GetCenter()
    local px, py = UIParent:GetCenter()
    local fs, ps = f:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not (x and y and px and py and fs and ps and ps ~= 0) then return nil end
    return (x * fs - px * ps) / ps, (y * fs - py * ps) / ps
end

local function position(f, light)
    local size = BUBBLE * light.scale
    local x, y = ns.ClampManaGoPosition(light, size, size, UIParent:GetWidth(), UIParent:GetHeight())
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", x / light.scale, y / light.scale) -- offsets live in the frame's own scale
end

local function applyEntry(f, entry)
    local light, candidate = entry.light, entry.candidate
    f.entry, f.unit, f.key = entry, candidate and candidate.unit, candidate and candidate.key
    f:SetScale(light.scale)
    position(f, light)
    dockWidget(f, light)
    if candidate then
        f.name:SetText(candidate.name or "")
        f.name:SetTextColor(classColor(candidate.class))
    elseif light.who then
        f.name:SetText(light.who:match("^(.-)%-") or light.who)
        f.name:SetTextColor(0.6, 0.6, 0.6)
    else
        f.name:SetText(text("Select character"))
        f.name:SetTextColor(0.6, 0.6, 0.6)
    end
    f:SetAlpha(candidate and 1 or 0.55)
end

-- Hover controls (capsules beside the bubble), only out of combat: x on bubbles 2+, + / resize / bar and name position
-- unless locked, a lock capsule when locked.
function ns.UpdateManaGoHover()
    local cfg = currentConfig()
    if not cfg then return end
    local combat = InCombatLockdown()
    for i = 1, count do
        local f = pool[i]
        local over = not combat and (f.sizing or f:IsMouseOver() or f.barBox:IsMouseOver() or f.nameButton:IsMouseOver()
            or (f.controls:IsShown() and f.zone:IsMouseOver()))
        local state = ns.ManaGoControls(f.entry.index, #cfg.lights, cfg.locked)
        f.controls:SetShown(over and true or false)
        f.plus:SetShown(state.plus)
        f.close:SetShown(state.close)
        f.grip:SetShown(state.size)
        f.dockBar:SetShown(state.dock)
        f.dockName:SetShown(state.dock)
        f.lockIcon:SetShown(state.lock)
    end
end

-- A temporary (auto) bubble is saved as soon as the user changes it.
local function adopt(f)
    local entry, cfg = f.entry, currentConfig()
    if not (entry and cfg) then return nil end
    if entry.virtual then
        cfg.lights[#cfg.lights + 1] = entry.light
        entry.virtual, entry.index = nil, #cfg.lights
    end
    return entry.light
end

local function change(f, fn)
    local cfg = currentConfig()
    if not cfg or InCombatLockdown() or cfg.locked then return end
    local light = adopt(f)
    if light then fn(light, cfg) end
    ns.RefreshManaGo()
end

local function assign(f, candidate)
    local light = adopt(f)
    if light then
        light.who = candidate.key
        dismissed[candidate.key] = nil
    end
    ns.RefreshManaGo()
end

local function openMenu(f)
    if InCombatLockdown() then return end
    local used, free = {}, {}
    for _, entry in ipairs(view or {}) do
        if entry ~= f.entry and entry.light.who then used[entry.light.who] = true end
    end
    for _, candidate in ipairs(ns.GetManaGoCandidates()) do
        if not used[candidate.key] then free[#free + 1] = candidate end
    end
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(f.nameButton, function(_, root)
            if #free == 0 and root.CreateTitle then root:CreateTitle(text("No free group member")) end
            for _, candidate in ipairs(free) do
                local r, g, b = classColor(candidate.class)
                local label = string.format("|cff%02x%02x%02x%s|r", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), candidate.name or candidate.key)
                root:CreateButton(label, function() assign(f, candidate) end)
            end
        end)
    elseif #free > 0 then -- no menu API: step through the free members
        local who, nextIndex = f.entry.light.who, 1
        for i, candidate in ipairs(free) do
            if candidate.key == who then nextIndex = i % #free + 1 end
        end
        assign(f, free[nextIndex])
    end
end

local function toggleLock()
    local cfg = currentConfig()
    if not cfg or InCombatLockdown() then return end
    cfg.locked = not cfg.locked
    ns.RefreshManaGo()
    if ns.RefreshManaGoOptions then ns.RefreshManaGoOptions() end
end

local function endDrag(f)
    if f.sizing then
        f.sizing = nil
        f:SetScript("OnUpdate", nil)
    end
    dragging = nil
end

local function beginSize(f)
    local cfg = currentConfig()
    if not cfg or InCombatLockdown() or cfg.locked then return end
    local light, x, y = adopt(f), f:GetCenter()
    if not (light and x and y) then return end
    local scale = f:GetEffectiveScale()
    local mx, my = GetCursorPosition()
    f.sizing = { d0 = math.max(8, math.sqrt((mx - x * scale) ^ 2 + (my - y * scale) ^ 2)), s0 = light.scale, light = light }
    dragging = f
    f:SetScript("OnUpdate", function(self)
        local s = self.sizing
        local cx, cy = self:GetCenter()
        if not (s and cx and cy) then return end
        local es, px, py = self:GetEffectiveScale(), GetCursorPosition()
        local d = math.sqrt((px - cx * es) ^ 2 + (py - cy * es) ^ 2)
        local value = math.floor(math.max(0.5, math.min(2, s.s0 * d / s.d0)) * 20 + 0.5) / 20
        if value ~= s.light.scale then
            s.light.scale = value
            self:SetScale(value)
            position(self, s.light)
            placeControls(self, value)
        end
    end)
end

local function newFrame()
    local f = ns.CreateManaGoWidget(UIParent)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if InCombatLockdown() or not adopt(self) then return end
        dragging = self
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        if dragging ~= self then return end
        self:StopMovingOrSizing()
        dragging = nil
        local x, y = offsetOf(self)
        if x and self.entry then self.entry.light.x, self.entry.light.y = x, y end
        ns.RefreshManaGo()
    end)
    f:SetScript("OnHide", function(self)
        if dragging ~= self then return end
        self:StopMovingOrSizing() -- the drag never gets its OnDragStop
        endDrag(self)
    end)
    f:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then toggleLock() end
    end)
    -- Mouse-enabled children swallow the click, so the parent's OnMouseUp never sees it: they unlock themselves.
    f.nameButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f.nameButton:SetScript("OnClick", function(_, button)
        if button == "RightButton" then toggleLock() else openMenu(f) end
    end)
    f.lockIcon:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f.lockIcon:SetScript("OnClick", function() toggleLock() end)
    f.plus:SetScript("OnClick", function()
        change(f, function(light, cfg)
            if #cfg.lights >= MAX_LIGHTS then return end
            local added = newLight(nil, light.x + STEP * light.scale, light.y)
            added.scale, added.bar, added.name = light.scale, light.bar, light.name
            cfg.lights[#cfg.lights + 1] = added
        end)
    end)
    f.close:SetScript("OnClick", function()
        local cfg, entry = currentConfig(), f.entry
        if not cfg or InCombatLockdown() or cfg.locked or not entry then return end
        if entry.virtual then
            dismissed[entry.light.who] = true -- until the next session or until Auto is switched off and on
        elseif ns.ManaGoControls(entry.index, #cfg.lights, false).close then
            table.remove(cfg.lights, entry.index)
        end
        ns.RefreshManaGo()
    end)
    f.dockBar:SetScript("OnClick", function() change(f, function(light) light.bar = NEXT_SIDE[light.bar] end) end)
    f.dockName:SetScript("OnClick", function() change(f, function(light) light.name = NEXT_SIDE[light.name] end) end)
    f.grip:SetScript("OnMouseDown", function() beginSize(f) end)
    f.grip:SetScript("OnMouseUp", function()
        endDrag(f)
        ns.RefreshManaGo()
    end)
    return f
end

function ns.RefreshManaGo()
    if dragging then return end
    local cfg = currentConfig()
    if cfg then
        cfg = ns.NormalizeManaGo(cfg)
        TrisThreatDB.manaGo = cfg
    end
    -- "In combat" hides the bubbles out of combat, "Out of combat" hides them in combat; the open settings window
    -- always shows them so they can still be edited.
    local inCombat = InCombatLockdown()
    local waiting = cfg and ((cfg.visibility == "combat" and not inCombat) or (cfg.visibility == "idle" and inCombat))
        and not (ns.previewWanted and ns.previewWanted())
    if not cfg or not cfg.enabled or waiting then
        for _, f in ipairs(pool) do f:Hide() end
        count, view = 0, nil
        if waiting and driver then
            -- keep only the combat triggers; no power updates or hover polling while hidden
            driver:UnregisterAllEvents()
            driver:SetScript("OnUpdate", nil)
            pcall(driver.RegisterEvent, driver, inCombat and "PLAYER_REGEN_ENABLED" or "PLAYER_REGEN_DISABLED")
            return
        end
        if driver then
            driver:UnregisterAllEvents()
            driver:SetScript("OnUpdate", nil)
        end
        return
    end
    for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "PLAYER_ENTERING_WORLD", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_CONNECTION", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "DISPLAY_SIZE_CHANGED" }) do
        pcall(driver.RegisterEvent, driver, event)
    end
    driver:SetScript("OnUpdate", function(_, elapsed)
        sinceHover = sinceHover + elapsed
        if sinceHover >= 0.1 then
            sinceHover = 0
            ns.UpdateManaGoHover()
        end
    end)
    curve = curve or ns.BuildManaGoCurve()
    alphaCurve = alphaCurve or ns.BuildManaGoAlphaCurve()
    if cfg.pendingSelf then
        local key = unitKey("player")
        if key then
            if not cfg.lights[1].who then cfg.lights[1].who = key end
            cfg.pendingSelf = nil
        end
    end
    view = ns.BuildManaGoView(cfg, ns.GetManaGoCandidates(), dismissed)
    count = #view
    for i, entry in ipairs(view) do
        local f = pool[i] or newFrame()
        pool[i] = f
        applyEntry(f, entry)
        updatePower(f)
        f:Show()
    end
    for i = count + 1, #pool do pool[i]:Hide() end
    ns.UpdateManaGoHover()
end

-- Combat over: refresh, and let every bubble that is readable and still red flash (and sound) once more.
function ns.ManaGoCombatEnded()
    combatEnded = true
    pcall(ns.RefreshManaGo)
    combatEnded = false
end

driver = CreateFrame("Frame")
driver:RegisterEvent("ADDON_LOADED")
driver:SetScript("OnEvent", function(self, event, unit)
    if event == "ADDON_LOADED" then
        if unit ~= ns.name then return end
        self:UnregisterEvent("ADDON_LOADED")
        ns.RefreshManaGo()
    elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
        for i = 1, count do
            local f = pool[i]
            if f.unit and (f.unit == unit or get(UnitIsUnit, f.unit, unit)) then updatePower(f) end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.ManaGoCombatEnded()
    else
        ns.RefreshManaGo()
    end
end)
