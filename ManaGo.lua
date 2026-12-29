local _, ns = ...
local unpack = unpack or table.unpack
local secret = issecretvalue or function() return false end

local ART = "Interface\\AddOns\\TrisThreat\\Assets\\"
local BUBBLE, BAR_WIDTH, BAR_HEIGHT, BAR_THICK, NAME_WIDTH = 48, 38, 72, 9, 110
local STEP, MAX_LIGHTS, MAX_VIEW = 64, 20, 40
local SIDES = { top = true, right = true, bottom = true, left = true }
local NEXT_SIDE = { top = "right", right = "bottom", bottom = "left", left = "top" }
local GRAY = 0.5
-- Low-mana alarm threshold in %: the alarm fires when a readable value drops below cfg.alarmBelow (the color ramp is separate)
-- and is armed again once the value is back at or above threshold + gap (hysteresis).
local ALARM = { default = 25, min = 5, max = 60, step = 5, gap = 2 }
ns.MANAGO_ALARM = ALARM
local CAP_W, CAP_H, GAP_Y = 36, 18, 1    -- hover capsule, constant on-screen size (the controls are counter-scaled)
local FLASH = BUBBLE * 1.5
local SOUND_GAP = 1.5                   -- s: one warning sound at most per this time, over all bubbles
local dismissed = {} -- session only: auto bubbles the user removed
local settling = false -- true for a few seconds after login / loading screens, see startGrace

-- Fixed ramp: { percent / 100, r, g, b }. The curve for protected values and GetManaGoColor share it.
ns.MANAGO_STOPS = {
    { 0, 0.95, 0.18, 0.15 },     -- red
    { 0.33, 1, 0.55, 0.08 },     -- orange
    { 0.5, 1, 0.88, 0.12 },      -- yellow
    { 0.66, 0.62, 0.92, 0.22 },  -- light green
    { 1, 0.15, 0.82, 0.30 },     -- green
}
ns.MANAGO_BAR_COLOR = { 0.16, 0.44, 1 } -- the bar is always mana blue

-- Warning sounds. Saved as a string key: "none", "kit:<SOUNDKIT name>" (built-in, below) or "lsm:<name>" (LibSharedMedia).
-- Built-in ids: SOUNDKIT in Blizzard_SharedXML/Mainline/SoundKitConstants.lua (Gethe/wow-ui-source, branch forever), checked there.
ns.MANAGO_SOUNDS = {
    { key = "none", label = "None" },
    { key = "kit:RAID_WARNING", label = "Raid warning", id = 8959 },
    { key = "kit:ALARM_CLOCK_WARNING_3", label = "Alarm", id = 12889 },
    { key = "kit:READY_CHECK", label = "Ready check", id = 8960 },
    { key = "kit:MAP_PING", label = "Ping", id = 3175 },
    { key = "kit:RAID_BOSS_EMOTE_WARNING", label = "Raid boss warning", id = 12197 },
    { key = "kit:UI_RAID_BOSS_WHISPER_WARNING", label = "Raid boss whisper", id = 37666 },
    { key = "kit:ALARM_CLOCK_WARNING_1", label = "Alarm clock 1", id = 18871 },
    { key = "kit:ALARM_CLOCK_WARNING_2", label = "Alarm clock 2", id = 12867 },
    { key = "kit:GM_CHAT_WARNING", label = "GM warning", id = 15273 },
    { key = "kit:TELL_MESSAGE", label = "Whisper", id = 3081 },
    { key = "kit:UI_BNET_TOAST", label = "Battle.net toast", id = 18019 },
    { key = "kit:PVP_THROUGH_QUEUE", label = "Queue ready", id = 8459 },
    { key = "kit:LFG_ROLE_CHECK", label = "Role check", id = 17317 },
    { key = "kit:UI_LOSS_OF_CONTROL_START", label = "Loss of control", id = 34468 },
    { key = "kit:UI_BATTLEGROUND_COUNTDOWN_FINISHED", label = "Countdown finished", id = 25478 },
    { key = "kit:IG_PLAYER_INVITE", label = "Group invite", id = 880 },
    { key = "kit:TUTORIAL_POPUP", label = "Tutorial popup", id = 7355 },
    { key = "kit:UI_POWER_AURA_GENERIC", label = "Power aura", id = 23287 },
}
local SOUND_BY_KEY = {}
for _, entry in ipairs(ns.MANAGO_SOUNDS) do SOUND_BY_KEY[entry.key] = entry end
local OLD_SOUND_KEYS = { raid = "kit:RAID_WARNING", alarm = "kit:ALARM_CLOCK_WARNING_3", ready = "kit:READY_CHECK", ping = "kit:MAP_PING" }

-- LibSharedMedia-3.0, media type "sound": optional, never embedded or required. Looked up on every call because the
-- addons that register sounds may load after this one.
local function sharedMedia()
    if not LibStub then return nil end
    local ok, lib = pcall(LibStub, "LibSharedMedia-3.0", true)
    if ok and type(lib) == "table" then return lib end
end

ns.SharedMedia = sharedMedia -- the threat list reads shared fonts through it

-- Names of the registered shared sounds (sorted by the library); empty without the library. The library's own
-- silent "None" entry is left out, the built-in None covers it.
function ns.GetManaGoSharedSounds()
    local names, lib = {}, sharedMedia()
    if not (lib and lib.List) then return names end
    local ok, list = pcall(lib.List, lib, "sound")
    if ok and type(list) == "table" then
        for _, name in ipairs(list) do
            if type(name) == "string" and name ~= "" and name:lower() ~= "none" then names[#names + 1] = name end
        end
    end
    return names
end

local function sharedFile(name)
    local lib = sharedMedia()
    if not (lib and lib.Fetch) then return nil end
    local ok, file = pcall(lib.Fetch, lib, "sound", name, true)
    if ok and ((type(file) == "string" and file ~= "") or type(file) == "number") then return file end
end

-- Key -> playable entry { key, label, id | file }; nil when the key is unknown or its shared sound is gone.
function ns.ResolveManaGoSound(key)
    key = OLD_SOUND_KEYS[key] or key
    if SOUND_BY_KEY[key] then return SOUND_BY_KEY[key] end
    local name = type(key) == "string" and key:match("^lsm:(.+)$")
    local file = name and sharedFile(name)
    if file then return { key = key, label = name, file = file, shared = true } end
end

-- Output channels for the warning sound (PlaySound's second argument) and the CVar that sets each channel's volume.
ns.MANAGO_CHANNELS = {
    { key = "Master", label = "Master", cvar = "Sound_MasterVolume" },
    { key = "SFX", label = "Effects", cvar = "Sound_SFXVolume" },
    { key = "Music", label = "Music", cvar = "Sound_MusicVolume" },
    { key = "Ambience", label = "Ambience", cvar = "Sound_AmbienceVolume" },
    { key = "Dialog", label = "Dialog", cvar = "Sound_DialogVolume" },
}
local CHANNEL_BY_KEY = {}
local CVAR_CHANNEL = {}
for _, entry in ipairs(ns.MANAGO_CHANNELS) do CHANNEL_BY_KEY[entry.key], CVAR_CHANNEL[entry.cvar] = entry, entry end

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

-- Volume CVars are floats: equal within round-trip precision.
local function same(a, b)
    a, b = tonumber(a), tonumber(b)
    return a ~= nil and b ~= nil and math.abs(a - b) <= math.abs(b) * 1e-5 + 1e-9
end

-- Live report 2026-12-12 (WoWraVox TTSDuck): game sounds drifted to 0 because several addons lowered the same CVars and
-- each kept the other's lowered value as its "original". So: only restore a channel that still holds the value THIS
-- addon wrote (manaGoApplied); if someone else (the user, another addon) moved it meanwhile, it is theirs and stays.
-- Channels below MIN_ORIGINAL are not touched, nothing goes below FLOOR, and the open options dialog (whose sliders
-- write rounded values back while the CVars move) is never ducked.
local MIN_ORIGINAL, FLOOR = 0.02, 0.01

local function optionsOpen()
    local panel = _G.SettingsPanel
    if type(panel) ~= "table" or not panel.IsShown then return false end
    local ok, shown = pcall(panel.IsShown, panel)
    return ok and shown == true
end

function ns.RestoreManaGoVolume(retry)
    volumeToken = volumeToken + 1
    local saved = type(TrisThreatDB) == "table" and TrisThreatDB.manaGoSaved
    if type(saved) ~= "table" then return end
    local applied = type(TrisThreatDB.manaGoApplied) == "table" and TrisThreatDB.manaGoApplied or {}
    TrisThreatDB.manaGoApplied = applied
    local outstanding = false
    for name, value in pairs(saved) do
        local now = readVolume(name)
        if not CVAR_CHANNEL[name] then
            saved[name], applied[name] = nil, nil -- not one of ours (edited SavedVariables): never write it back
        elseif applied[name] ~= nil and now ~= nil and not same(now, applied[name]) and not same(now, value) then
            saved[name], applied[name] = nil, nil -- moved by someone else while lowered: keep their value
        else
            pcall(SetCVar, name, value)
            if same(readVolume(name), value) then
                saved[name], applied[name] = nil, nil
            else
                outstanding = true
            end
        end
    end
    if not outstanding then
        TrisThreatDB.manaGoSaved, TrisThreatDB.manaGoApplied = nil, nil
    elseif not retry and C_Timer and C_Timer.After then
        local mine = volumeToken
        C_Timer.After(0.5, function() if mine == volumeToken then ns.RestoreManaGoVolume(true) end end)
    end
end

-- Lowers the channel CVar to `fraction` of its original. Returns true when a CVar was changed.
local function lowerChannel(cvar, fraction)
    if type(SetCVar) ~= "function" or type(TrisThreatDB) ~= "table" or optionsOpen() then return false end
    local saved = type(TrisThreatDB.manaGoSaved) == "table" and TrisThreatDB.manaGoSaved or {}
    if saved[cvar] == nil then saved[cvar] = readVolume(cvar) end -- keep an original left by an interrupted restore
    local original = tonumber(saved[cvar])
    if not original or original < MIN_ORIGINAL then
        saved[cvar] = nil -- nothing audible to lower (and nothing to restore)
        return false
    end
    local applied = type(TrisThreatDB.manaGoApplied) == "table" and TrisThreatDB.manaGoApplied or {}
    -- warn volume 0 % means "silent" on purpose (restored after the sound); anything else stays at or above FLOOR
    local lowered = fraction <= 0 and 0 or math.min(original, math.max(original * fraction, FLOOR))
    TrisThreatDB.manaGoSaved, TrisThreatDB.manaGoApplied = saved, applied
    applied[cvar] = tostring(lowered)
    pcall(SetCVar, cvar, lowered)
    return true
end

-- Plays a warning sound by key on the configured channel and volume; "none", unknown keys and vanished shared sounds
-- stay silent. Built-ins go through PlaySound(id), shared sounds through PlaySoundFile(path or FileDataID).
function ns.PlayManaGoSound(key)
    local entry = ns.ResolveManaGoSound(key)
    local play = entry and (entry.id and PlaySound or entry.file and PlaySoundFile)
    if type(play) ~= "function" then return false end
    local cfg = type(TrisThreatDB) == "table" and TrisThreatDB.manaGo or {}
    local channel = CHANNEL_BY_KEY[cfg.warnChannel] or CHANNEL_BY_KEY.Master
    local volume = type(cfg.warnVolume) == "number" and math.max(0, math.min(100, cfg.warnVolume)) or 100
    local lowered = volume < 100 and lowerChannel(channel.cvar, volume / 100)
    local ok = pcall(play, entry.id or entry.file, channel.key)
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
-- Alarm threshold of a saved table, in % (5 to 60 in steps of 5, default 25).
local function alarmLevel(cfg)
    local level = number(type(cfg) == "table" and cfg.alarmBelow or nil, ALARM.default, ALARM.min, ALARM.max)
    return math.floor(level / ALARM.step + 0.5) * ALARM.step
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

-- Step curve for the pulse overlay: alpha 1 below the alarm threshold (percent, default: the saved one), 0 above. The
-- point just under it keeps the step on the right side of the threshold whether the client snaps to the previous or the next point.
function ns.BuildManaGoAlphaCurve(percent)
    if not (C_CurveUtil and C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step) then return nil end
    local below = percent or alarmLevel(TrisThreatDB and TrisThreatDB.manaGo)
    local ok, c = pcall(function()
        local c = C_CurveUtil.CreateCurve()
        c:SetType(Enum.LuaCurveType.Step)
        c:AddPoint(0, 1)
        c:AddPoint(below / 100 - 0.001, 1)
        c:AddPoint(below / 100, 0)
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

function ns.ResolveManaGo(who, candidates)
    if not who then return nil end
    for _, candidate in ipairs(candidates) do
        if candidate.key == who then return candidate end
    end
end

local function newLight(who, x, y)
    return { who = who, x = x, y = y, scale = 1, bar = "bottom", name = "top" }
end

-- No light is bound to the player by default: the group's healers come from Auto, and an empty view shows the
-- placeholder bubble (cfg.placeholder), which turns into the first saved light when a character is chosen.
function ns.ResetManaGo(cfg)
    for key in pairs(dismissed) do dismissed[key] = nil end
    cfg.lights, cfg.placeholder = {}, nil
    return ns.NormalizeManaGo(cfg)
end

local function normalizeLight(light)
    light.who = type(light.who) == "string" and light.who ~= "" and light.who or nil
    light.x = number(light.x, 0, -10000, 10000)
    light.y = number(light.y, 0, -10000, 10000)
    light.scale = number(light.scale, 1, 0.5, 2)
    light.bar = SIDES[light.bar] and light.bar or "bottom"
    light.name = SIDES[light.name] and light.name or "top"
    light.auto = light.auto == true or nil -- came from an auto bubble: removed when its character leaves the group
    return light
end

-- Repairs the saved table in place.
function ns.NormalizeManaGo(cfg)
    cfg = type(cfg) == "table" and cfg or {}
    cfg.enabled = cfg.enabled == true
    cfg.auto = cfg.auto ~= false
    cfg.locked = cfg.locked == true
    cfg.visibility = (cfg.visibility == "combat" or cfg.visibility == "idle") and cfg.visibility or "always"
    cfg.zone = cfg.zone == "everywhere" and "everywhere" or "instance" -- default: dungeons and raids only
    -- Old keys are migrated. A shared-media key stays even while the library is absent (it may load later); it then
    -- resolves to nothing and plays nothing, see ns.ResolveManaGoSound.
    local sound = OLD_SOUND_KEYS[cfg.warnSound] or cfg.warnSound
    local shared = type(sound) == "string" and #sound <= 200 and sound:find("^lsm:.") ~= nil
    cfg.warnSound = (SOUND_BY_KEY[sound] or shared) and sound or "none"
    cfg.alarmBelow = alarmLevel(cfg)
    cfg.speakPull = cfg.speakPull == true
    cfg.pullText = cfg.pullText ~= false
    cfg.callLang = cfg.callLang == "de" and "de" or "en" -- language of the line a bubble click sends to the group
    cfg.warnChannel = CHANNEL_BY_KEY[cfg.warnChannel] and cfg.warnChannel or "Master"
    cfg.warnVolume = math.floor(number(cfg.warnVolume, 100, 0, 100) + 0.5)
    cfg.pendingSelf = nil -- old start-bubble-on-the-player marker; saved lights stay as they are
    local lights = type(cfg.lights) == "table" and cfg.lights or {}
    local kept = {}
    for _, light in ipairs(lights) do
        if type(light) == "table" and (#kept < MAX_LIGHTS or (light.auto == true and #kept < MAX_VIEW)) then
            kept[#kept + 1] = normalizeLight(light)
        end
    end
    for i = #lights, 1, -1 do lights[i] = nil end
    for i, light in ipairs(kept) do lights[i] = light end
    cfg.lights = lights
    cfg.placeholder = normalizeLight(type(cfg.placeholder) == "table" and cfg.placeholder or { x = 0, y = 100 })
    cfg.placeholder.who = nil
    return cfg
end

function ns.ClampManaGoPosition(config, width, height, screenWidth, screenHeight)
    local xLimit = math.max(0, (screenWidth - width) / 2)
    local yLimit = math.max(0, (screenHeight - height) / 2)
    return number(config.x, 0, -xLimit, xLimit), number(config.y, 0, -yLimit, yLimit)
end

-- Friendly players of the group (the player always), with Name-Realm key, class and role.
-- The result's .unsure is true when the roster cannot be trusted yet (group but no members counted, a counted unit
-- missing, a name unreadable): nobody may be treated as "left" then.
function ns.GetManaGoCandidates()
    local units = { "player" }
    local unsure = false
    if get(IsInRaid) then
        for i = 1, get(GetNumGroupMembers) or 0 do units[#units + 1] = "raid" .. i end
    elseif get(IsInGroup) then
        for i = 1, get(GetNumSubgroupMembers) or 0 do units[#units + 1] = "party" .. i end
    end
    if get(IsInGroup) and (get(GetNumGroupMembers) or 0) == 0 then unsure = true end
    local result, seen = {}, {}
    for _, unit in ipairs(units) do
        if get(UnitExists, unit) and get(UnitIsPlayer, unit) then
            local ok, name, realm = pcall(UnitFullName, unit)
            local key = ok and ns.ManaGoKey(name, realm, homeRealm())
            if not key then unsure = true end
            if key and not seen[key] then
                local classOK, _, class = pcall(UnitClass, unit)
                seen[key] = true
                result[#result + 1] = {
                    key = key, unit = unit, name = name,
                    class = classOK and type(class) == "string" and not secret(class) and class or nil,
                    role = get(UnitGroupRolesAssigned, unit),
                }
            end
        elseif unit ~= "player" then
            unsure = true -- counted member whose unit is not there (yet)
        end
    end
    -- healers first (the main healer leads), then group order; the player gets no special place
    local ordered = { unsure = unsure }
    for _, healer in ipairs({ true, false }) do
        for _, candidate in ipairs(result) do
            if (candidate.role == "HEALER") == healer then ordered[#ordered + 1] = candidate end
        end
    end
    return ordered
end

-- One entry per bubble: the saved lights, then (Auto) one temporary bubble per healer that has none.
-- A temporary bubble becomes a saved one as soon as it is touched. An empty view gets the placeholder
-- (index 0, cfg.placeholder): it is edited in place and becomes lights[1] when a character is chosen.
-- A saved light whose character is not in the group is hidden (it stays saved), unless showAbsent (settings open)
-- or the roster is not trustworthy yet (candidates.unsure): then it is shown grey.
function ns.BuildManaGoView(cfg, candidates, dismissed, showAbsent, showPlaceholder)
    local view, assigned = {}, {}
    local keep = showAbsent or candidates.unsure
    for i, light in ipairs(cfg.lights) do
        local candidate = ns.ResolveManaGo(light.who, candidates)
        if candidate or keep or not light.who then
            view[#view + 1] = { light = light, index = i, candidate = candidate }
        end
        if light.who then assigned[light.who] = true end
    end
    if cfg.auto then
        local last = cfg.lights[#cfg.lights]
        local base, count = last or cfg.placeholder or newLight(nil, 0, 100), last and 0 or -1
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
    if #view == 0 and cfg.placeholder and showPlaceholder then
        view[1] = { light = cfg.placeholder, index = 0, placeholder = true }
    end
    return view
end

-- Which hover controls a bubble offers. index 0 = the placeholder (no + and no x). Any other bubble can be removed,
-- unless it is the only one shown (shown = number of bubbles on screen, default count).
function ns.ManaGoControls(index, count, locked, shown)
    local free = not locked
    local real = index >= 1
    return { plus = free and real and count < MAX_LIGHTS, close = free and real and (shown or count) >= 2, size = free, dock = free, lock = locked == true }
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
    box:SetSize(BAR_WIDTH, BAR_THICK)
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
    tip(f.nameButton, "Choose the character for this bubble")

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
    f.grip = capsule(c, CELL.grip, "Drag to resize")
    f.lockIcon = capsule(c, CELL.lock, "Locked. Click to unlock.")
    f.dockBar = capsule(c, CELL.bar, "Click to move the bar to the next side", { 0.45, 0.7, 1 })
    f.dockName = capsule(c, CELL.name, "Click to move the name to the next side", { 1, 0.86, 0.5 })
    return f
end

-- Horizontal bar above/below, vertical bar left/right: the artwork comes in both orientations.
local function orient(f, vertical)
    if f.vertical == vertical then return end
    f.vertical = vertical
    local suffix = vertical and "V" or ""
    f.barBox:SetSize(vertical and BAR_THICK or BAR_WIDTH, vertical and BAR_HEIGHT or BAR_THICK)
    f.track:SetTexture(ART .. "ManaGoBarTrack" .. suffix .. ".tga")
    f.sheen:SetTexture(ART .. "ManaGoBarGloss" .. suffix .. ".tga")
    f.bar:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
    f.bar:SetStatusBarTexture(ART .. "ManaGoBarFill" .. suffix .. ".tga")
    f.bar:SetStatusBarColor(unpack(ns.MANAGO_BAR_COLOR))
    local span = ((vertical and BAR_HEIGHT or BAR_WIDTH) - 2) / 3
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

local driver, curve, alphaCurve, alphaFor, dragging, view
local alarmed, lastSound, combatEnded, combatStarted = {}, nil, false, false -- alarmed[Name-Realm]: alarm already fired, not re-armed yet; combatEnded / combatStarted: set while that combat refresh runs
local pool, count, sinceHover = {}, 0, 0

local function currentConfig()
    return TrisThreatDB and TrisThreatDB.manaGo
end

local function classColor(class)
    local color = class and ((RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]) or (C_ClassColor and get(C_ClassColor.GetClassColor, class)))
    if color then return color.r, color.g, color.b end
    return 1, 1, 1
end

----------------------------------------------------------------------------------------------------
-- Pull announcement: readable low bubbles at the start of combat -> spoken line and/or warning text
----------------------------------------------------------------------------------------------------

local PULL = {}                              -- filled by updatePower while combatStarted: { name, class, value }
local WARN = { hold = 2.2, fade = 0.8 }      -- s: the warning text stays, then fades out (~3 s together); WARN.frame is made on first use
ns.MANAGO_WARNING = WARN

local function readableName(name)
    return type(name) == "string" and not secret(name) and name ~= ""
end

-- Voice selection and the SpeakText call follow WoWraVox (WoWraVox.lua: localeVoiceID, getDefaultVoiceID, playTTS):
-- the game language is matched against words in the voice name ("Microsoft Hedda - German (Germany)"), English prefers
-- Microsoft Mark, otherwise the system default voice when it fits the language, else the first voice. Rate 0 = normal speed.
local TTS = {}
TTS.words = {
    deDE = { "german", "deutsch" }, enUS = { "english", "englisch" }, enGB = { "english", "englisch" },
    frFR = { "french", "fran" }, esES = { "spanish", "espa" }, esMX = { "spanish", "espa" },
    itIT = { "italian", "italiano" }, ptBR = { "portuguese", "portugu" }, ruRU = { "russian", "русск" },
    koKR = { "korean", "한국" }, zhCN = { "chinese", "中文" }, zhTW = { "chinese", "中文" },
}

function TTS.voices()
    if C_VoiceChat and C_VoiceChat.GetTtsVoices then
        local ok, voices = pcall(C_VoiceChat.GetTtsVoices)
        if ok and type(voices) == "table" then return voices end
    end
    return {}
end

function TTS.fits(voice)
    local words = TTS.words[GetLocale and GetLocale() or "enUS"]
    local name = voice and type(voice.name) == "string" and voice.name:lower()
    if not (words and name) then return false end
    for _, word in ipairs(words) do
        if name:find(word, 1, true) then return true end
    end
    return false
end

function TTS.system()
    if C_TTSSettings and C_TTSSettings.GetVoiceOptionID and Enum and Enum.TtsVoiceType then
        local ok, voiceID = pcall(C_TTSSettings.GetVoiceOptionID, Enum.TtsVoiceType.Standard)
        if ok and type(voiceID) == "number" then return voiceID end
    end
end

function TTS.voiceID()
    local voices = TTS.voices()
    local locale = GetLocale and GetLocale() or "enUS"
    if locale == "enUS" or locale == "enGB" then
        for _, voice in ipairs(voices) do
            if type(voice.voiceID) == "number" and type(voice.name) == "string"
                and voice.name:lower():find("%f[%a]microsoft mark%f[%A]") then
                return voice.voiceID
            end
        end
    end
    local default = TTS.system()
    for _, voice in ipairs(voices) do
        if voice.voiceID == default and TTS.fits(voice) then return default end
    end
    for _, voice in ipairs(voices) do
        if TTS.fits(voice) then return voice.voiceID end
    end
    return default or (voices[1] and voices[1].voiceID) or 0
end

-- "<name> is low on mana" (without the name when it is unreadable). Returns true when SpeakText was called.
function ns.SpeakManaGo(name)
    if not (C_VoiceChat and C_VoiceChat.SpeakText) then return false end
    local message = readableName(name) and string.format(text("%s is low on mana"), name) or text("A healer is low on mana")
    local cfg = currentConfig()
    local volume = number(cfg and cfg.warnVolume, 100, 0, 100)
    return (pcall(C_VoiceChat.SpeakText, TTS.voiceID(), message, 0, volume, false))
end

local function colored(name, class)
    local r, g, b = classColor(class)
    return string.format("|cff%02x%02x%02x%s|r", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), name)
end

-- Big centered warning near the top of the screen: "Name OOM" (class-colored names, up to three; "HEALER OOM" when none is readable),
-- holds, fades out and hides itself. lows = list of { name, class }.
function ns.ShowManaGoWarning(lows)
    local f = WARN.frame
    if not f then
        f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(700, 50)
        f:SetPoint("TOP", UIParent, "TOP", 0, -160)
        f:SetFrameStrata("HIGH")
        f:EnableMouse(false)
        f.text = f:CreateFontString(nil, "OVERLAY")
        f.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 30, "OUTLINE")
        f.text:SetAllPoints()
        f.text:SetTextColor(1, 0.25, 0.2)
        f:Hide()
        WARN.frame = f
    end
    local names = {}
    for _, low in ipairs(lows) do
        if #names < 3 and readableName(low.name) then names[#names + 1] = colored(low.name, low.class) end
    end
    local line = #names > 0 and (table.concat(names, ", ") .. " " .. text("OOM")) or text("HEALER OOM")
    f.text:SetText(line)
    WARN.age = 0
    f:SetAlpha(1)
    f:SetScale(1)
    f:Show()
    f:SetScript("OnUpdate", function(self, elapsed)
        WARN.age = WARN.age + (elapsed or 0)
        if WARN.age >= WARN.hold + WARN.fade then
            self:SetScript("OnUpdate", nil)
            self:SetScale(1)
            self:Hide()
        elseif WARN.age > WARN.hold then
            self:SetScale(1)
            self:SetAlpha(1 - (WARN.age - WARN.hold) / WARN.fade)
        else
            -- A beat while it holds (the eye catches change, not text): the line swells and brightens ~2x a second.
            local beat = 0.5 - 0.5 * math.cos(WARN.age * 2 * math.pi * 2)
            self:SetScale(1 + 0.12 * beat)
            self.text:SetTextColor(1, 0.25 + 0.5 * beat, 0.2 + 0.4 * beat)
        end
    end)
end

-- Pull: spoken line and warning text for the readable bubbles that were below the threshold when combat started.
-- Both only fire here, not on every drop. The spoken line names the lowest one; the text lists up to three.
function ns.ManaGoPullAlert(lows)
    local cfg = currentConfig()
    if not (cfg and #lows > 0) then return end
    local lowest = lows[1]
    for _, low in ipairs(lows) do
        if low.value < lowest.value then lowest = low end
    end
    if cfg.pullText ~= false then pcall(ns.ShowManaGoWarning, lows) end
    if cfg.speakPull then ns.SpeakManaGo(lowest.name) end
end

-- Options test buttons: the player as the low healer, whatever the checkboxes say.
local function testLow()
    local ok, name, class = pcall(function() local n = UnitName("player"); local _, c = UnitClass("player"); return n, c end)
    return { { name = ok and name or nil, class = ok and class or nil, value = 0 } }
end
function ns.TestManaGoSpeech() return ns.SpeakManaGo(testLow()[1].name) end
function ns.TestManaGoWarning() ns.ShowManaGoWarning(testLow()) end

local function grayOut(f)
    f.bar:SetValue(0)
    f.light:SetVertexColor(GRAY, GRAY + 0.02, GRAY + 0.06)
    f.pulse:SetAlpha(0)
end

-- Low-mana warning (flash + sound) for one bubble. The sound is also limited over all bubbles (SOUND_GAP), so a wipe
-- that drops five bubbles under the threshold at once makes one sound, not five.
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
--  * Readable (own bubble, out of combat, most open-world cases): the value is compared with the threshold (cfg.alarmBelow, default 25 %) here, so Lua
--    knows when a bubble DROPS under it. That flashes three times and plays the sound once; it re-arms only when the
--    value is back at or above threshold + 2 (hysteresis). When combat starts (PLAYER_REGEN_DISABLED) and when it ends
--    (PLAYER_REGEN_ENABLED) every readable bubble that is below the threshold flashes and sounds once more.
--  * Protected (group units in combat or instances): there is no boolean to branch on. The value only goes into
--    SetValue, the color curve and the alpha curve. The alpha curve is a step (1 below the threshold, 0 above; rebuilt when the threshold changes): the
--    client evaluates it and updatePower hands the result to SetAlpha of a looping pulse overlay, so a low bubble
--    pulses without Lua ever knowing. No flash, no sound in that case.
-- A bubble just reached "low": flash + sound (debounced) once, and note it for the pull call. `value` is nil when only
-- low / not low is known (protected value whose step-curve result is readable).
local function lowReached(f, value)
    if combatEnded or combatStarted or not alarmed[f.key] then warn(f) end
    alarmed[f.key] = true
    if combatStarted then
        local who = f.entry and f.entry.candidate
        PULL[#PULL + 1] = { name = who and who.name, class = who and who.class, value = value or 0 }
    end
end

-- Silent, automatic probe (no command, nothing to do in combat): what a PROTECTED bubble lets Lua see. One line per
-- distinct outcome and session into the "manago" log stream (TrisLogs saves it): is the step-curve result / the curve
-- colour secret, does comparing it raise, and in which context. Never formats a value that might be secret.
local probed = {}
if ns.Log and ns.Log.SetCap then ns.Log.SetCap("manago", 50) end
local function probe(f, alphaResult, color)
    local Log = ns.Log
    if not (Log and Log.Add) then return end
    -- The key holds only the classes (type + secret/readable), so the log gets one line per outcome, never one per value.
    local function tag(v) return type(v) .. (secret(v) and " secret" or " readable") end
    local function number(v) -- the value itself, only when it is a readable number (the first line of an outcome)
        if type(v) == "number" and not secret(v) then return string.format("=%.3f", v) end
        return ""
    end
    local okRGB, r = pcall(function() return (color:GetRGB()) end)
    local okCmp = pcall(function() return alphaResult >= 0.5 end)
    local okPulse, pulseAlpha = pcall(f.pulse.GetAlpha, f.pulse)
    local okBar, barValue = pcall(f.bar.GetValue, f.bar)
    local key = table.concat({
        "alpha " .. tag(alphaResult),
        "red " .. (okRGB and tag(r) or "GetRGB failed"),
        "compare " .. (okCmp and "works" or "blocked"),
        "pulseAlpha " .. (okPulse and tag(pulseAlpha) or "err"),
        "barValue " .. (okBar and tag(barValue) or "err"),
    }, ", ")
    if probed[key] then return end
    probed[key] = true
    local okZone, inZone, zone = pcall(IsInInstance)
    local okFight, fighting = pcall(UnitAffectingCombat, "player")
    Log.Add("manago", "probe " .. key .. " | alpha" .. number(alphaResult) .. " red" .. (okRGB and number(r) or "") ..
        " | instance " .. tostring(okZone and zone or "?") .. ", combat "
        .. tostring(okFight and not secret(fighting) and fighting or "?") .. ", unit " .. tostring(f.unit))
end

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
        local below = alarmLevel(currentConfig())
        if value < below / 100 then
            lowReached(f, value)
        elseif value >= (below + ALARM.gap) / 100 then
            alarmed[f.key] = nil
        end
        f.light:SetVertexColor(ns.GetManaGoColor(value * 100))
        return
    end
    local pulsing, alphaResult, color = false, nil, nil
    if alphaCurve then
        local alphaOK
        alphaOK, alphaResult = pcall(UnitPowerPercent, unit, 0, false, alphaCurve)
        pulsing = alphaOK and pcall(f.pulse.SetAlpha, f.pulse, alphaResult)
        -- If this client hands the step result back readable (not secret), it IS the low / not-low answer: the same
        -- flash + sound as for a readable value. A secret result stays untouched (no compare, no sound).
        if alphaOK and type(alphaResult) == "number" and not secret(alphaResult) then
            if alphaResult >= 0.5 then lowReached(f, nil) else alarmed[f.key] = nil end
        end
    end
    if not pulsing then f.pulse:SetAlpha(0) end
    if curve then
        local colorOK
        colorOK, color = pcall(UnitPowerPercent, unit, 0, false, curve)
        if not colorOK then color = nil end
    end
    pcall(probe, f, alphaResult, color)
    if color and pcall(function() f.light:SetVertexColor(color:GetRGB()) end) then return end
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

-- Hover controls (capsules beside the bubble), only out of combat: x unless it is the only bubble, + / resize / bar and name position
-- unless locked, a lock capsule when locked. Locked also means no dragging (OnDragStart); picking the character stays allowed.
function ns.UpdateManaGoHover()
    local cfg = currentConfig()
    if not cfg then return end
    local combat = InCombatLockdown()
    for i = 1, count do
        local f = pool[i]
        local over = not combat and (f.sizing or f:IsMouseOver() or f.barBox:IsMouseOver() or f.nameButton:IsMouseOver()
            or (f.controls:IsShown() and f.zone:IsMouseOver()))
        local state = ns.ManaGoControls(f.entry.index, #cfg.lights, cfg.locked, count)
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
        entry.light.auto = true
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
    local cfg, entry = currentConfig(), f.entry
    if cfg and entry and entry.placeholder then -- the placeholder becomes the first saved light, same place and look
        local p = cfg.placeholder
        local light = newLight(candidate.key, p.x, p.y)
        light.scale, light.bar, light.name = p.scale, p.bar, p.name
        cfg.lights[#cfg.lights + 1] = light
        dismissed[candidate.key] = nil
        return ns.RefreshManaGo()
    end
    local light = adopt(f)
    if light then
        light.who, light.auto = candidate.key, nil -- picked by hand: kept when the character leaves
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

-- Click on a bubble: tell the group the healer's mana state (instance chat, raid or party; solo it only prints in your own chat window, as a test), with a line
-- that gets more dramatic the lower it is. At most one line per 5 s. percent = mana 0..1 when readable. A protected value
-- (group member in combat or an instance, the usual case) cannot go into a chat line: then the click says what you pick by
-- looking at the bubble: plain = "mana needs watching", Shift = "getting low", Ctrl = "OOM". All lines are for the group, not the healer.
local CALLS = { -- from this mana % up; { en, de }
    { 75, "%s has %d%% mana - all good.", "%s hat %d%% Mana - alles gut." },
    { 50, "%s has %d%% mana - still fine.", "%s hat %d%% Mana - noch in Ordnung." },
    { 35, "%s has %d%% mana - careful.", "%s hat %d%% Mana - Vorsicht." },
    { 20, "%s has %d%% mana - getting low!", "%s hat %d%% Mana - wird knapp!" },
    { 10, "%s has %d%% mana - running dry!!", "%s hat %d%% Mana - gleich leer!!" },
    { 1, "%s has only %d%% mana - almost OOM!!!", "%s hat nur noch %d%% Mana - gleich OOM!!!" },
}
-- The chat line goes to other players, so its language is its own setting (cfg.callLang, English by default), not the game's.
-- A protected value says what you picked by looking at the bubble, as a random line from a pool (never the same one twice in a row).
local PICKED = {
    watch = {
        { "Heads up, team: %s's mana deserves a look.", "Achtung, Team: Das Mana von %s verdient einen Blick." },
        { "Psst, group: somebody check on %s's mana.", "Psst, Gruppe: Wirft jemand mal einen Blick auf das Mana von %s?" },
        { "Mana watch! Keep an eye on %s's tank of magic.", "Mana-Wache! Haltet das Mana von %s im Auge." },
        { "%s's mana bar is doing something. Probably worth a look.", "Der Manabalken von %s tut was. Sollte man sich ansehen." },
        { "Friendly reminder from the bubble: %s has mana, but for how long?", "Freundliche Erinnerung der Bubble: %s hat Mana, aber wie lange noch?" },
        { "Team announcement: %s's mana is being watched. Be kind, don't pull yet.", "Durchsage ans Team: Das Mana von %s wird beobachtet. Bitte noch nicht pullen." },
        { "Hold the pull, folks - checking %s's mana.", "Pull halten, Leute - wir prüfen das Mana von %s." },
        { "Mana check on %s. Everyone stay calm and carry on.", "Mana-Check bei %s. Alle ruhig bleiben und weitermachen." },
        { "Breaking news: %s's mana is worth watching.", "Eilmeldung: Das Mana von %s ist beobachtenswert." },
        { "Dear group, please keep %s's mana in your thoughts.", "Liebe Gruppe, bitte denkt kurz an das Mana von %s." },
    },
    low = {
        { "%s is getting low on mana!", "%s hat bald kein Mana mehr!" },
        { "Careful, team: %s is running low on mana.", "Vorsicht, Team: %s wird das Mana knapp." },
        { "%s's mana is dropping - maybe slow down a bit.", "Das Mana von %s sinkt - vielleicht etwas langsamer machen." },
        { "Low mana alert: %s needs a breather soon.", "Mana-Alarm: %s braucht bald eine Verschnaufpause." },
        { "%s is sipping the last of the mana - ease off the pull!", "%s nippt am letzten Mana - nicht so viel auf einmal pullen!" },
        { "Mana is getting thin on %s, please don't pull the whole room.", "Bei %s wird das Mana dünn, bitte nicht den ganzen Raum pullen." },
    },
    oom = {
        { "%s is OOM!!!", "%s ist OOM!!!" },
        { "Out of mana: %s! Heals are on vacation.", "Kein Mana mehr: %s! Die Heilung ist im Urlaub." },
        { "%s is OOM - please do not stand in fire!", "%s ist OOM - bitte nicht ins Feuer stellen!" },
        { "No mana left on %s - time for a drink!", "Bei %s ist kein Mana mehr da - Zeit für einen Trank!" },
        { "%s ran dry. Everybody play very, very safe!", "%s ist leer. Alle bitte ganz, ganz vorsichtig spielen!" },
        { "OOM alert: %s is empty. Break time!", "OOM-Alarm: %s ist leer. Pause!" },
    },
}
ns.MANAGO_CALL_POOLS = PICKED
local lastPick = {}

-- Readable value: the tier line above. Protected value: a random line from the pool for `picked` ("low", "oom", else "watch");
-- index forces one (tests).
function ns.ManaGoCallLine(name, percent, lang, picked, index)
    local de = lang == "de"
    local who = readableName(name) and name or (de and "Heiler" or "Healer")
    if type(percent) ~= "number" or secret(percent) then
        local key = (picked == "low" or picked == "oom") and picked or "watch"
        local pool = PICKED[key]
        local n = index
        if not n then
            n = math.random(#pool)
            if n == lastPick[key] then n = n % #pool + 1 end
            lastPick[key] = n
        end
        return string.format(pool[n][de and 2 or 1], who)
    end
    local p = math.floor(percent * 100 + 0.5)
    for _, tier in ipairs(CALLS) do
        if p >= tier[1] then return string.format(de and tier[3] or tier[2], who, p) end
    end
    return string.format(de and "%s ist OOM!!!" or "%s is OOM!!!", who)
end

local lastCall
function ns.CallOOM(name, percent, picked)
    local channel = get(IsInGroup, LE_PARTY_CATEGORY_INSTANCE) and "INSTANCE_CHAT" or get(IsInRaid) and "RAID" or get(IsInGroup) and "PARTY"
    local now = get(GetTime) or 0
    if not channel then -- solo: a test, the line only shows in your own chat window
        local line = ns.ManaGoCallLine(name, percent, (currentConfig() or {}).callLang, picked)
        if type(print) == "function" then print("|cff40c7ebTrisThreat|r (" .. text("test, only you see this") .. "): " .. line) end
        return false
    end
    if (lastCall and now - lastCall < 5) or type(SendChatMessage) ~= "function" then return false end
    if not pcall(SendChatMessage, ns.ManaGoCallLine(name, percent, (currentConfig() or {}).callLang, picked), channel) then return false end
    lastCall = now
    return true
end

-- The guide follows the drop cell. The actual row stays attached to the cursor.
local guide
local function showGrid(x, y, w, h, width)
    if not guide then
        guide = CreateFrame("Frame", nil, UIParent)
        guide:EnableMouse(false)
        guide.lines = {}
        for i = 1, 8 do
            local line = guide:CreateTexture(nil, "BACKGROUND")
            line:SetColorTexture(1, 0.82, 0.35, (i == 1 or i == 4 or i == 5 or i == 8) and 0.22 or 0.75)
            guide.lines[i] = line
        end
    end
    if guide.x ~= x or guide.y ~= y or guide.w ~= w or guide.h ~= h or guide.width ~= width then
        guide.x, guide.y, guide.w, guide.h, guide.width = x, y, w, h, width
        guide:ClearAllPoints()
        guide:SetPoint("CENTER", UIParent, "CENTER", x + width / 2, y)
        guide:SetSize(3 * w + width, 3 * h)
        for i = 1, 4 do
            local v, horizontal = guide.lines[i], guide.lines[i + 4]
            v:SetSize(1, 3 * h)
            v:SetPoint("LEFT", guide, "LEFT", (i - 1) * w + (i > 2 and width or 0), 0)
            horizontal:SetSize(3 * w + width, 1)
            horizontal:SetPoint("BOTTOM", guide, "BOTTOM", 0, (i - 1) * h)
        end
    end
    guide:Show()
end

local function updateGrid(f)
    local x, y = offsetOf(f)
    if not x or IsAltKeyDown() then
        if guide then guide:Hide() end
        return x, y
    end
    local grid = f.grid
    local nearest, distance
    for _, p in ipairs(grid.fixed) do
        local d = (p.x - x)^2 + (p.y - y)^2
        if not distance or d < distance then nearest, distance = p, d end
    end
    local scale = math.max(grid.scale, nearest and nearest.scale or 0)
    local w, h = STEP * scale, 88 * scale
    local ox, oy = nearest and nearest.x or 0, nearest and nearest.y or 0
    local sx, sy = nearest and w or 8, nearest and h or 8
    local gx = ox + math.floor((x - ox) / sx + 0.5) * sx
    local gy = oy + math.floor((y - oy) / sy + 0.5) * sy
    local best, bx, by
    -- Check adjacent cells too, so dropping on a healer never hides it under the row.
    for col = -1, 1 do
        for row = -1, 1 do
            local cx, cy = gx + col * sx, gy + row * sy
            local d = (x - cx)^2 + (y - cy)^2
            if (not best or d < best) and cx >= grid.left and cx <= grid.right
                and cy >= grid.bottom and cy <= grid.top then
                local free = true
                for _, p in ipairs(grid.fixed) do
                    local gap = BUBBLE * (grid.scale + p.scale) / 2
                    if math.abs(p.y - cy) < gap and p.x > cx - gap and p.x < cx + grid.width + gap then
                        free = false
                        break
                    end
                end
                if free then best, bx, by = d, cx, cy end
            end
        end
    end
    if not best then
        if guide then guide:Hide() end
        return nil
    end
    showGrid(bx, by, w, h, grid.width)
    return bx, by
end

-- Snapshot the visible row once. WoW moves the anchored suffix without a Lua update loop.
local function startRowDrag(leader)
    local x, y = offsetOf(leader)
    if not x then return end
    local row, moving = {}, { [leader] = true }
    for i = 1, count do
        local other = pool[i]
        local light = other.entry.light
        local ox, oy = offsetOf(other)
        if light and ox and ox > x and math.abs(oy - y) <= 6 * leader.entry.light.scale then
            row[#row + 1] = { frame = other, dx = ox - x, dy = oy - y, scale = light.scale }
        end
    end
    table.sort(row, function(a, b) return a.dx < b.dx end)
    local scale = leader.entry.light.scale
    local last, original, previous, widest = 0, 0, scale, scale
    local radius = BUBBLE * scale / 2
    local right, top, bottom = radius, radius, radius
    leader.followers = {}
    for _, item in ipairs(row) do
        if item.dx - original > STEP * math.max(previous, item.scale) + 4 then break end
        original = item.dx
        local f, r = item.frame, BUBBLE * item.scale / 2
        moving[f] = true
        widest = math.max(widest, item.scale)
        item.dx, item.dy = last + STEP * math.max(previous, item.scale), 0
        f:ClearAllPoints()
        f:SetPoint("CENTER", leader, "CENTER", item.dx / item.scale, item.dy / item.scale)
        table.insert(leader.followers, item)
        right = math.max(right, item.dx + r)
        top, bottom = math.max(top, item.dy + r), math.max(bottom, r - item.dy)
        last, previous = item.dx, item.scale
    end
    leader:SetClampRectInsets(0, (right - radius) / scale, (top - radius) / scale, (radius - bottom) / scale)
    local hw, hh = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    local fixed = {}
    for i = 1, count do
        local f = pool[i]
        if not moving[f] then
            local ox, oy = offsetOf(f)
            if ox then fixed[#fixed + 1] = { x = ox, y = oy, scale = f.entry.light.scale } end
        end
    end
    leader.grid = { width = last, scale = widest, fixed = fixed,
        left = radius - hw, right = hw - right, bottom = bottom - hh, top = hh - top }
    leader:SetScript("OnUpdate", updateGrid)
end

local function finishRowDrag(leader, save)
    local x, y = offsetOf(leader)
    if leader.grid then
        if save then x, y = updateGrid(leader) end
        leader:SetScript("OnUpdate", nil)
        leader.grid = nil
        if guide then guide:Hide() end
    end
    leader:SetClampRectInsets(0, 0, 0, 0)
    if save and x then
        -- Freeze auto positions in roster order before changing their base. Otherwise
        -- dragging the rightmost healer also moves all temporary healers on its left.
        local cfg = currentConfig()
        local base = cfg.lights[#cfg.lights]
        local freeze = leader.entry.virtual or leader.entry.light == base
        for _, item in ipairs(leader.followers or {}) do
            local entry = item.frame.entry
            if entry.virtual or entry.light == base then freeze = true end
        end
        if freeze then
            for i = 1, count do adopt(pool[i]) end
        end
        leader.entry.light.x, leader.entry.light.y = x, y
    end
    for _, item in ipairs(leader.followers or {}) do
        local light = item.frame.entry.light
        if save and x then light.x, light.y = x + item.dx, y + item.dy end
        position(item.frame, light)
    end
    leader.followers = nil
    position(leader, leader.entry.light)
end

local function newFrame()
    local f = ns.CreateManaGoWidget(UIParent)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnMouseDown", function(self) self.moved = false end)
    f:SetScript("OnDragStart", function(self)
        self.moved = true -- a drag is no click
        local cfg = currentConfig()
        if InCombatLockdown() or not cfg or cfg.locked or dragging or not self.entry then return end
        dragging = self
        startRowDrag(self)
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        if dragging ~= self then return end
        self:StopMovingOrSizing()
        dragging = nil
        finishRowDrag(self, true)
        ns.RefreshManaGo()
    end)
    f:SetScript("OnHide", function(self)
        if dragging ~= self then return end
        self:StopMovingOrSizing() -- the drag never gets its OnDragStop
        if self.followers then finishRowDrag(self, false) end
        endDrag(self)
    end)
    f:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then toggleLock()
        elseif button == "LeftButton" and not self.moved and self.unit then
            local ok, percent = pcall(UnitPowerPercent, self.unit, 0, false, CurveConstants and CurveConstants.ZeroToOne)
            local picked = get(IsControlKeyDown) and "oom" or get(IsShiftKeyDown) and "low" or nil
            ns.CallOOM(self.entry and self.entry.candidate and self.entry.candidate.name, ok and percent or nil, picked)
        end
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
        if not ns.ManaGoControls(entry.index, #cfg.lights, false, count).close then return end
        if entry.virtual then
            dismissed[entry.light.who] = true -- until the next session or until Auto is switched off and on
        else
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
    local preview = (ns.previewWanted and ns.previewWanted()) and true or false
    local wrongZone = false
    if cfg and cfg.zone ~= "everywhere" then
        local ok, _, kind = pcall(IsInInstance)
        if not ok then kind = nil end
        wrongZone = not (kind == "party" or kind == "raid" or kind == "scenario")
    end
    local waiting = cfg and ((cfg.visibility == "combat" and not inCombat) or (cfg.visibility == "idle" and inCombat) or wrongZone)
        and not preview
    if not cfg or not cfg.enabled or waiting then
        for _, f in ipairs(pool) do f:Hide() end
        count, view = 0, nil
        if waiting and driver then
            -- keep only the combat triggers; no power updates or hover polling while hidden
            driver:UnregisterAllEvents()
            driver:SetScript("OnUpdate", nil)
            pcall(driver.RegisterEvent, driver, inCombat and "PLAYER_REGEN_ENABLED" or "PLAYER_REGEN_DISABLED")
            for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
                pcall(driver.RegisterEvent, driver, event)
            end
            return
        end
        if driver then
            driver:UnregisterAllEvents()
            driver:SetScript("OnUpdate", nil)
        end
        return
    end
    for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_CONNECTION", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "DISPLAY_SIZE_CHANGED" }) do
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
    local level = alarmLevel(cfg)
    if not alphaCurve or alphaFor ~= level then -- the step sits at the threshold: rebuilt when it changes
        alphaCurve, alphaFor = ns.BuildManaGoAlphaCurve(level), level
    end
    local candidates = ns.GetManaGoCandidates()
    if not preview and not settling and not candidates.unsure then
        -- adopted auto bubbles of characters who left the group are forgotten; hand-picked ones stay saved (hidden)
        for i = #cfg.lights, 1, -1 do
            local light = cfg.lights[i]
            if light.auto and light.who and not ns.ResolveManaGo(light.who, candidates) then table.remove(cfg.lights, i) end
        end
    end
    view = ns.BuildManaGoView(cfg, candidates, dismissed, preview or settling, preview)
    count = #view
    for i, entry in ipairs(view) do
        local f = pool[i] or newFrame()
        pool[i] = f
        applyEntry(f, entry)
        f:Show() -- before updatePower: an alarm flash must start on a shown bubble
        updatePower(f)
    end
    for i = count + 1, #pool do pool[i]:Hide() end
    ns.UpdateManaGoHover()
end

-- A failing refresh must not break the event handler, but it must be seen.
local function guarded(fn, ...) return xpcall(fn, geterrorhandler and geterrorhandler() or print, ...) end

-- Combat over: refresh, and let every bubble that is readable and still low flash (and sound) once more.
function ns.ManaGoCombatEnded()
    combatEnded = true
    guarded(ns.RefreshManaGo)
    combatEnded = false
end

-- Pull: refresh, and let every shown bubble that is readable and below the threshold flash (and sound) once. Bubbles
-- hidden by the visibility setting are not in the view then, so they stay quiet; with "In combat" they appear right now.
-- The same readable low bubbles also drive the spoken line and the warning text (ns.ManaGoPullAlert).
function ns.ManaGoCombatStarted()
    for i = #PULL, 1, -1 do PULL[i] = nil end
    combatStarted = true
    guarded(ns.RefreshManaGo)
    combatStarted = false
    if #PULL > 0 then guarded(ns.ManaGoPullAlert, PULL) end
end

-- Right after login or a loading screen group units can be briefly missing: for a few seconds nobody counts as "left".
local graceId = 0
function ns.StartManaGoGrace() -- also called by the smoke test, which cannot reach the driver frame
    graceId = graceId + 1
    local id = graceId
    settling = true
    C_Timer.After(3, function()
        if id ~= graceId then return end
        settling = false
        guarded(ns.RefreshManaGo)
    end)
end

driver = CreateFrame("Frame")
driver:RegisterEvent("ADDON_LOADED")
driver:SetScript("OnEvent", function(self, event, unit, powerType)
    if event == "ADDON_LOADED" then
        if unit ~= ns.name then return end
        self:UnregisterEvent("ADDON_LOADED")
        ns.StartManaGoGrace()
        ns.RefreshManaGo()
    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.StartManaGoGrace()
        ns.RefreshManaGo()
        C_Timer.After(1, function() guarded(ns.RefreshManaGo) end) -- IsInInstance can be stale right after a loading screen
    elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
        if event == "UNIT_POWER_UPDATE" and powerType ~= "MANA" then return end -- fires for every unit and resource
        for i = 1, count do
            local f = pool[i]
            if f.unit == unit then updatePower(f) end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.ManaGoCombatEnded()
    elseif event == "PLAYER_REGEN_DISABLED" then
        ns.ManaGoCombatStarted()
    else
        ns.RefreshManaGo()
    end
end)
