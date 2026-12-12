local _, ns = ...
local L = ns.L
local secret = issecretvalue or function() return false end

-- Threat list on the current target, in the look of Blizzard's damage meter (Blizzard_DamageMeter:
-- DamageMeterSessionWindow.xml, DamageMeterEntry.xml/.lua): header bar, class icon left of a class-colored bar,
-- name left and value right in NumberFontNormal, 25 px rows 4 px apart. Atlases fall back to plain colors.
local WHITE = "Interface\\Buttons\\WHITE8X8"
local ATLAS_BAR, ATLAS_TANK = "UI-HUD-CoolDownManager-Bar", "roleicon-tiny-tank"
local WIDTH, ROW_H, ROW_GAP, DEFAULT_HEIGHT, DEFAULT_TEXT = 240, 25, 4, 181, 14
-- Wider than Blizzard's damage meter Edit Mode ranges; the same table clamps the saved values and drives the sliders.
-- textSize: font size in points; listScale: the whole list in percent (frame scale).
local RANGE = { width = { 150, 800 }, height = { 60, 800 }, barHeight = { 10, 80 }, padding = { 0, 20 },
    transparency = { 30, 100 }, background = { 0, 100 }, textSize = { 8, 40 }, listScale = { 50, 200 } }
local STYLES = { default = { header = 32 }, bordered = { header = 32, border = true }, thin = { header = 22 } }
local NUMBERS = { compact = true, complete = true }
local VISIBILITY = { always = true, combat = true, hidden = true }
local MODES = { sorted = true, interactive = true }
local OUTLINES = { none = "", outline = "OUTLINE", thick = "THICKOUTLINE" }
-- Fonts every client ships; "default" keeps the look of the game's number font. LibSharedMedia fonts join the list.
ns.THREATLIST_FONTS = {
    { key = "default", text = "Default" },
    { key = "game:Fonts\\FRIZQT__.TTF", text = "Friz Quadrata" },
    { key = "game:Fonts\\ARIALN.TTF", text = "Arial Narrow" },
    { key = "game:Fonts\\skurri.ttf", text = "Skurri" },
    { key = "game:Fonts\\MORPHEUS.ttf", text = "Morpheus" },
}
local ZONES = { everywhere = true, group = true, instance = true }
local INSTANCE_KINDS = { party = true, raid = true, scenario = true }
local POINTS = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
    BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }
local INTERACTIVE_EVENTS = { "UNIT_TARGET", "PLAYER_FOCUS_CHANGED" }
local EVENTS = { "PLAYER_TARGET_CHANGED", "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE", "GROUP_ROSTER_UPDATE",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }

local function number(value, fallback, low, high)
    if secret(value) or type(value) ~= "number" or value ~= value then return fallback end
    return math.max(low, math.min(high, value))
end

local function round(value) return math.floor(value + 0.5) end

local function choice(value, allowed, fallback)
    if not secret(value) and type(value) == "string" and allowed[value] then return value end
    return fallback
end

local function ranged(cfg, key, fallback)
    cfg[key] = round(number(cfg[key], fallback, RANGE[key][1], RANGE[key][2]))
end

-- Default off. Position: point of the window on the same point of UIParent, x/y in UIParent units.
function ns.NormalizeThreatList(cfg)
    cfg = type(cfg) == "table" and cfg or {}
    cfg.enabled = cfg.enabled == true
    cfg.locked = cfg.locked == true
    ranged(cfg, "width", WIDTH)
    ranged(cfg, "height", DEFAULT_HEIGHT)
    ranged(cfg, "barHeight", ROW_H)
    ranged(cfg, "padding", ROW_GAP)
    ranged(cfg, "transparency", 100)
    ranged(cfg, "background", 100)
    ranged(cfg, "textSize", DEFAULT_TEXT)
    ranged(cfg, "listScale", 100)
    cfg.listScale = round(cfg.listScale / 10) * 10
    cfg.rows, cfg.scale, cfg.textPct = nil, nil, nil -- retired settings
    cfg.fontOutline = choice(cfg.fontOutline, OUTLINES, "outline")
    if secret(cfg.font) or type(cfg.font) ~= "string" or cfg.font == "" or #cfg.font > 200 then cfg.font = "default" end
    cfg.style = choice(cfg.style, STYLES, "default")
    cfg.numbers = choice(cfg.numbers, NUMBERS, "compact")
    cfg.visibility = choice(cfg.visibility, VISIBILITY, "always")
    cfg.mode = choice(cfg.mode, MODES, "sorted")
    cfg.zone = choice(cfg.zone, ZONES, "everywhere")
    cfg.specIcon = cfg.specIcon == true
    cfg.classColor = cfg.classColor ~= false
    cfg.point = POINTS[cfg.point] and cfg.point or "CENTER"
    cfg.x = number(cfg.x, 350, -10000, 10000)
    cfg.y = number(cfg.y, -100, -10000, 10000)
    return cfg
end

-- "Show in" setting: everywhere, only while grouped (a raid counts), or only inside a dungeon, raid or scenario.
function ns.ThreatListInZone(zone, grouped, instanceKind)
    if zone == "group" then return grouped == true end
    if zone == "instance" then return INSTANCE_KINDS[instanceKind] == true end
    return true
end

-- Visibility setting and zone (inZone == false hides); the window is always shown while it is being tested, adjusted
-- or moved.
function ns.ThreatListVisible(mode, inCombat, forced, inZone)
    if forced then return true end
    if inZone == false then return false end
    if mode == "hidden" then return false end
    if mode == "combat" then return inCombat == true end
    return true
end

-- Spec icon when asked for and known, otherwise the class icon (nil: no icon at all).
function ns.ThreatListIcon(useSpec, specIcon, classAtlas)
    if useSpec and specIcon ~= nil then return "spec", specIcon end
    if classAtlas then return "class", classAtlas end
end

local function decimal(value)
    local text = ("%.1f"):format(value)
    if GetLocale and GetLocale() == "deDE" then text = (text:gsub("%.", ",")) end
    return text
end

-- Compact: whole percent. Complete: one decimal, plus the gap to the holder when it is readable (gap = number).
-- A secret value only goes through the game's own rounding (whole percent, no decimals there).
function ns.FormatThreatValue(value, complete, gap)
    if secret(value) then
        if C_StringUtil and C_StringUtil.RoundToNearestString then return C_StringUtil.RoundToNearestString(value) .. "%" end
        return ""
    end
    if type(value) ~= "number" then return "" end
    if not complete then return round(value) .. "%" end
    local text = decimal(value) .. "%"
    if type(gap) == "number" and gap > 0 then text = text .. " (-" .. decimal(gap) .. ")" end
    return text
end

-- Who can be on the threat list, in group order; each pet follows its owner. In a raid the player is one of the
-- raid tokens, so "player" is not added again.
function ns.ThreatListUnits(raid, count)
    local units = {}
    local function add(unit, pet)
        units[#units + 1] = { unit = unit }
        units[#units + 1] = { unit = pet, owner = unit }
    end
    if raid then
        for i = 1, count do add("raid" .. i, "raidpet" .. i) end
    else
        add("player", "pet")
        for i = 1, count do add("party" .. i, "partypet" .. i) end
    end
    return units
end

local function get(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and not secret(value) then return value end
end

-- Readable: by threat % (holder = 100), ties in group order. Any secret value: no comparison on the values at all,
-- the holder (readable status 3 or isTanking) first, then group order.
function ns.SortThreatList(entries, readable)
    if readable then
        for _, e in ipairs(entries) do e.percent = e.holder and 100 or (type(e.scaled) == "number" and e.scaled or 0) end
        table.sort(entries, function(a, b)
            if a.percent ~= b.percent then return a.percent > b.percent end
            return a.order < b.order
        end)
    else
        table.sort(entries, function(a, b)
            if a.holder ~= b.holder then return a.holder end
            return a.order < b.order
        end)
    end
end

-- entries = sorted { unit, owner (pets), order, holder, status, scaled, percent (readable only) }; readable = no
-- secret value among them. all = interactive mode: every group member gets a row (no threat = 0), also without a mob,
-- because each row is a click target that has to exist before combat.
function ns.CollectThreatList(mob, all)
    local entries, readable = {}, true
    if not all and not get(UnitExists, mob) then return entries, readable end
    local raid = get(IsInRaid)
    local count = raid and get(GetNumGroupMembers) or (get(IsInGroup) and get(GetNumSubgroupMembers)) or 0
    for order, u in ipairs(ns.ThreatListUnits(raid, count)) do
        if get(UnitExists, u.unit) then
            local ok, tanking, status, scaled = pcall(UnitDetailedThreatSituation, u.unit, mob)
            if ok and (all or secret(status) or status ~= nil) then
                if secret(tanking) or secret(status) or secret(scaled) then readable = false end
                entries[#entries + 1] = { unit = u.unit, owner = u.owner, order = order, status = status, scaled = scaled,
                    holder = (not secret(tanking) and tanking == true) or (not secret(status) and status == 3) }
            end
        end
    end
    ns.SortThreatList(entries, readable)
    return entries, readable
end

-- MODES. "sorted" (default): rows are plain frames in `frame`, re-sorted live, no secure frame is ever created.
-- "interactive": for healers who click players in combat. Each row is a SecureUnitButtonTemplate button
-- (type1 = "target", attribute "unit" = the player's token; the client's mouseover/click-cast resolution reads that
-- "unit" attribute, see SecureButton_GetModifiedUnit in Blizzard_FrameXML/SecureTemplates.lua).
-- Secure frames cannot get attributes, be shown, hidden, moved or resized in combat, and a frame becomes restricted
-- too when it is the parent of a protected frame or an anchor target of one. So:
--  * Rows live in their own container `host` (parent UIParent), anchored to UIParent only (never to `frame`), created
--    and positioned out of combat. `frame` (header, background, gear, grip) stays unprotected: it may show, hide, move
--    in combat as before, except that moving and resizing are refused in interactive mode while locked down.
--  * The binding row -> unit, the row order, the row count and the layout are written out of combat only (every
--    UpdateThreatList that runs before lockdown re-sorts, so the state at PLAYER_REGEN_DISABLED is the frozen one).
--  * In combat only unprotected things change: StatusBar values, texts (percent, live rank), colors, regions, alpha.
--    New players appear after combat (PLAYER_REGEN_ENABLED re-renders). No secure frame is created in combat.
--  * Visibility "In Combat": host is driven by a "[combat] show; hide" state driver (the secure state driver shows and
--    hides it in combat). Otherwise host is shown/hidden out of combat only, and in combat only its alpha is set.
local frame, driver, popup, host
local hostDriven = false
local syncControls
local testMode = false
local renderedEntries, renderedReadable
local render
local nextUpdate, lastClass = 0, nil
local zoneOK = true -- "Show in" met (or bypassed) at the last update; keeps the state driver off outside the zone

local function config() return TrisThreatDB and TrisThreatDB.threatList end

-- Exact guard for everything protected: the client's own lockdown flag.
local function lockdown() return get(InCombatLockdown) == true end

local function place()
    local c = config()
    local locked = lockdown()
    if host and locked and c.mode == "interactive" then return end -- applied by the refresh after combat
    local scale = c.listScale / 100
    local x, y = c.x / scale, c.y / scale -- saved in UIParent units, anchors count in the frame's own
    frame:SetScale(scale)
    frame:SetSize(c.width, c.height)
    frame:ClearAllPoints()
    frame:SetPoint(c.point, UIParent, c.point, x, y)
    if host and not locked then
        host:SetScale(scale)
        host:SetSize(c.width, c.height)
        host:ClearAllPoints()
        host:SetPoint(c.point, UIParent, c.point, x, y)
    end
end

-- "Reset position" in the main window: only the window's place goes back to the default; every other setting stays.
function ns.ResetThreatListPosition()
    local c = config()
    if not c then return end
    local defaults = ns.NormalizeThreatList(nil)
    c.point, c.x, c.y = defaults.point, defaults.x, defaults.y
    if frame then place() end
end

-- Container visibility. Out of combat: shown/hidden directly, or by the state driver for visibility "In Combat".
-- In combat: alpha only (the one thing a protected frame still allows).
local function setHost(show, forced)
    if not host then return end
    local c = config()
    local alpha = c.transparency / 100
    if lockdown() then
        if c.mode == "interactive" then host:SetAlpha(show and alpha or 0) end
        return
    end
    local interactive = c.mode == "interactive"
    local useDriver = interactive and c.visibility == "combat" and not forced and zoneOK
        and type(RegisterStateDriver) == "function"
    if useDriver then
        if not hostDriven then
            hostDriven = true
            RegisterStateDriver(host, "visibility", "[combat] show; hide")
        end
    else
        if hostDriven then
            hostDriven = false
            if type(UnregisterStateDriver) == "function" then UnregisterStateDriver(host, "visibility") end
        end
        host:SetShown(interactive and show and not (frame.moving or frame.resizing))
    end
    host:SetAlpha(interactive and alpha or 1)
end

-- Out of combat only: the container exists as soon as interactive mode is on (sorted mode never creates it).
local function ensureHost()
    if host or lockdown() then return end
    host = CreateFrame("Frame", "TrisThreatThreatListRows", UIParent)
    host:SetFrameLevel(frame:GetFrameLevel() + 1) -- above the window background, below the grip
    frame.grip:SetFrameLevel(host:GetFrameLevel() + 5)
    frame.secureRows = {}
    place()
end

local function stopInteraction()
    if not (frame.moving or frame.resizing) then return end
    local resizing = frame.resizing
    frame.moving, frame.resizing = false, false
    frame:StopMovingOrSizing()
    local c = config()
    if resizing then
        c.width = math.floor(frame:GetWidth() + 0.5)
        c.height = math.floor(frame:GetHeight() + 0.5)
    end
    local left, top = frame:GetLeft(), frame:GetTop()
    if left and top then
        local scale = c.listScale / 100
        c.point, c.x, c.y = "TOPLEFT", left * scale, top * scale - UIParent:GetHeight()
    end
    place()
    if resizing then syncControls() end
    if host and not lockdown() then ns.UpdateThreatList() end -- the rows rejoin the window (hidden while it moved)
end

local function build()
    frame = CreateFrame("Frame", "TrisThreatThreatList", UIParent)
    frame:SetSize(WIDTH, DEFAULT_HEIGHT)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetResizeBounds(RANGE.width[1], RANGE.height[1], RANGE.width[2], RANGE.height[2])
    frame:Hide()
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    ns.SetArt(bg, "damagemeters-background", WHITE, 0, 0, 0, 0.55)
    frame.bg = bg
    frame.border = CreateFrame("Frame", nil, frame, "BackdropTemplate") -- Style "Bordered"
    frame.border:SetAllPoints()
    if frame.border.SetBackdrop then
        frame.border:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 })
        frame.border:SetBackdropBorderColor(0.45, 0.4, 0.28, 1)
    end
    frame.border:Hide()
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(STYLES.default.header)
    local headerArt = header:CreateTexture(nil, "BACKGROUND")
    headerArt:SetAllPoints()
    ns.SetArt(headerArt, "ui-damagemeters-header-bar", WHITE, 0.08, 0.08, 0.1, 0.95)
    frame.title = header:CreateFontString(nil, "OVERLAY", _G.GameFontNormalMed1 and "GameFontNormalMed1" or "GameFontNormal")
    frame.title:SetPoint("LEFT", header, "LEFT", 8, 0)
    frame.title:SetPoint("RIGHT", header, "RIGHT", -32, 0)
    frame.title:SetJustifyH("LEFT")
    frame.title:SetWordWrap(false)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if config().locked or (config().mode == "interactive" and lockdown()) then return end
        frame.moving = true
        frame:StartMoving()
        if host then setHost(false) end -- the rows cannot follow a drag (anchored to UIParent); back on drop
    end)
    header:SetScript("OnDragStop", stopInteraction)
    local gear = CreateFrame("Button", nil, header)
    gear:SetSize(22, 22)
    gear:SetPoint("RIGHT", header, "RIGHT", -5, 0)
    gear:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
    gear:SetScript("OnClick", function()
        if popup and popup:IsShown() then popup:Hide() else ns.OpenThreatListOptions() end
    end)
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(17, 17)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetAlpha(0)
    grip:SetScript("OnEnter", function(self) self:SetAlpha(1) end)
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or config().locked or (config().mode == "interactive" and lockdown()) then return end
        frame.resizing = true
        frame:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function(self, button)
        if button ~= "LeftButton" or not frame.resizing then return end
        stopInteraction()
        self:SetAlpha(frame:IsMouseOver() and 1 or 0)
    end)
    local function enterFrame()
        if not config().locked then grip:SetAlpha(1) end
    end
    local function leaveFrame()
        if not frame.resizing and not frame:IsMouseOver() then grip:SetAlpha(0) end
    end
    frame:SetScript("OnEnter", enterFrame)
    frame:SetScript("OnLeave", leaveFrame)
    header:SetScript("OnEnter", enterFrame)
    header:SetScript("OnLeave", leaveFrame)
    grip:SetScript("OnLeave", leaveFrame)
    frame:SetScript("OnSizeChanged", function()
        if config().mode == "interactive" and lockdown() then return end -- rows and container stay as they are
        if host and not lockdown() then host:SetSize(frame:GetWidth(), frame:GetHeight()) end
        if renderedEntries and frame:IsShown() then render(renderedEntries, renderedReadable) end
    end)
    frame:SetScript("OnHide", function()
        stopInteraction()
        grip:SetAlpha(0)
    end)
    frame.gear, frame.grip = gear, grip
    frame.header, frame.rows = header, {}
    ns.threatList = frame
end

-- secure: an interactive-mode row (click target, child of `host`); only ever called out of combat.
local function newRow(i, secure)
    local row
    if secure then
        row = CreateFrame("Button", nil, host, "SecureUnitButtonTemplate")
        row:RegisterForClicks("AnyUp")
        row:SetAttribute("type1", "target")
    else
        row = CreateFrame("Frame", nil, frame)
    end
    row.mark = row:CreateTexture(nil, "BACKGROUND") -- the player's own row
    row.mark:SetPoint("TOPLEFT", -3, 2)
    row.mark:SetPoint("BOTTOMRIGHT", 1, -2)
    row.mark:SetColorTexture(1, 0.82, 0, 0.25)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_H, ROW_H)
    row.icon:SetPoint("LEFT")
    row.bar = CreateFrame("StatusBar", nil, row)
    row.bar:SetPoint("LEFT", row.icon, "RIGHT", 0, 0)
    row.bar:SetPoint("TOP", row, "TOP", 0, 0) -- the bar fills the row: the gap between bars is exactly the padding
    row.bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 0)
    row.bar:SetMinMaxValues(0, 100)
    row.bar:SetStatusBarTexture(WHITE)
    if ns.HasAtlas(ATLAS_BAR) then row.bar:GetStatusBarTexture():SetAtlas(ATLAS_BAR, false) end
    local shadow = row.bar:CreateTexture(nil, "BACKGROUND")
    ns.SetArt(shadow, "ui-damagemeters-bar-shadowbg", WHITE, 0, 0, 0, 0.5)
    row.halo = { shadow }
    if ns.HasAtlas("ui-damagemeters-bar-shadowedge") then
        local edge = row.bar:CreateTexture(nil, "OVERLAY")
        edge:SetAtlas("ui-damagemeters-bar-shadowedge", false)
        row.halo[2] = edge
    end
    row.value = row.bar:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    row.value:SetPoint("RIGHT", -3, 0)
    row.tank = row.bar:CreateTexture(nil, "OVERLAY")
    row.tank:SetSize(14, 14)
    row.tank:SetPoint("RIGHT", row.value, "LEFT", -3, 0)
    if ns.HasAtlas(ATLAS_TANK) then row.tank:SetAtlas(ATLAS_TANK, false) end
    row.name = row.bar:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    if secure then
        row.rank = row.bar:CreateFontString(nil, "OVERLAY", "NumberFontNormal") -- "1." live rank, interactive only
        row.rank:SetPoint("LEFT", 2, 0)
        row.rank:SetJustifyH("LEFT")
        row.name:SetPoint("LEFT", row.rank, "RIGHT", 2, 0)
    else
        row.name:SetPoint("LEFT", 2, 0)
    end
    row.name:SetPoint("RIGHT", row.tank, "LEFT", -3, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    local pool = secure and frame.secureRows or frame.rows
    pool[i] = row
    return row
end

local function classOf(unit)
    local ok, _, class = pcall(UnitClass, unit)
    if ok and not secret(class) and type(class) == "string" then return class end
end

local function nameOf(unit)
    local ok, name = pcall(UnitName, unit)
    if ok then return name end -- may be secret: SetText takes it as is
end

local NEUTRAL = { 0.55, 0.55, 0.6 }

-- Spec icon of a unit, nil when the client has no spec info for it (not inspected): the class icon takes over.
local function specIconOf(unit)
    if get(UnitIsUnit, unit, "player") == true then
        local index = get(GetSpecialization)
        if type(index) ~= "number" or type(GetSpecializationInfo) ~= "function" then return nil end
        local ok, _, _, _, icon = pcall(GetSpecializationInfo, index)
        if ok and not secret(icon) and icon then return icon end
        return nil
    end
    local specID = get(GetInspectSpecialization, unit)
    if type(specID) ~= "number" or specID <= 0 or type(GetSpecializationInfoByID) ~= "function" then return nil end
    local ok, _, _, _, icon = pcall(GetSpecializationInfoByID, specID)
    if ok and not secret(icon) and icon then return icon end
end

-- Everything about a row that is not geometry or visibility (safe in combat, also on a protected row): colors, icon,
-- name, bar, texts. rank = number for the rank text (interactive rows only).
local function fillRow(row, e, readable, rank)
    local c = config()
    local colors = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or {}
    local class = e.class or classOf(e.owner or e.unit)
    local color, dim = class and colors[class], e.owner and 0.6 or 1 -- pets: owner's color, dimmed
    local r, g, b = NEUTRAL[1], NEUTRAL[2], NEUTRAL[3]
    if c.classColor and color then r, g, b = color.r, color.g, color.b end
    row.bar:SetStatusBarColor(r * dim, g * dim, b * dim)
    local atlas = class and (GetClassAtlas and GetClassAtlas(class) or ("classicon-" .. class:lower()))
    if atlas and not ns.HasAtlas(atlas) then atlas = nil end
    local specIcon
    if c.specIcon then specIcon = e.specIcon or (not e.name and specIconOf(e.owner or e.unit)) or nil end
    local kind, art = ns.ThreatListIcon(c.specIcon, specIcon, atlas)
    row.icon:SetShown(kind ~= nil)
    if kind == "spec" then
        row.icon:SetTexture(art)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    elseif kind == "class" then
        row.icon:SetAtlas(art, false)
    end
    row.icon:SetAlpha(dim)
    row.name:SetText(e.name or nameOf(e.unit))
    -- Secret values go to the native widgets untouched (StatusBar:SetValue, the game's own rounding).
    local value = e.holder and 100 or (readable and e.percent or e.scaled)
    if not secret(value) and type(value) ~= "number" then value = 0 end
    row.bar:SetValue(value)
    local gapToHolder = readable and not e.holder and type(e.percent) == "number" and 100 - e.percent or nil
    row.value:SetText(ns.FormatThreatValue(value, c.numbers == "complete", gapToHolder))
    if e.holder then row.value:SetTextColor(1, 0.82, 0) else row.value:SetTextColor(1, 1, 1) end
    row.tank:SetShown(e.holder and ns.HasAtlas(ATLAS_TANK))
    row.mark:SetShown(not e.name and (e.unit == "player" or (not e.owner and get(UnitIsUnit, e.unit, "player") == true)))
    if row.rank then row.rank:SetText(rank and (rank .. ".") or "") end
end

-- Re-render the glyphs at the new size; SetTextHeight only stretches the 100 % bitmap and turns blurry.
-- Font file of a saved font key; nil = the game's number font. A shared font that vanished reads as the default.
function ns.ThreatListFontPath(key)
    local path = type(key) == "string" and key:match("^game:(.+)$")
    if path then return path end
    local name = type(key) == "string" and key:match("^lsm:(.+)$")
    local lib = name and ns.SharedMedia and ns.SharedMedia()
    if lib and lib.Fetch then
        local ok, file = pcall(lib.Fetch, lib, "font", name, true)
        if ok and type(file) == "string" and file ~= "" then return file end
    end
end

-- Names of the registered shared fonts, sorted by the library; empty without it.
function ns.ThreatListSharedFonts()
    local names, lib = {}, ns.SharedMedia and ns.SharedMedia()
    if not (lib and lib.List) then return names end
    local ok, list = pcall(lib.List, lib, "font")
    if ok and type(list) == "table" then
        for _, name in ipairs(list) do if type(name) == "string" and name ~= "" then names[#names + 1] = name end end
    end
    return names
end

local function baseFont()
    local font = _G.NumberFontNormal and NumberFontNormal:GetFont()
    return font or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
end

-- Re-render the glyphs with the chosen face, outline and size; SetTextHeight only stretches the bitmap.
local function applyFont(fs, c)
    local flags = OUTLINES[c.fontOutline] or ""
    local path = ns.ThreatListFontPath(c.font)
    if path and fs:SetFont(path, c.textSize, flags) ~= false then return end
    if fs:SetFont(baseFont(), c.textSize, flags) == false then fs:SetTextHeight(c.textSize) end
end

-- Out of combat (or sorted mode): lay the rows out and fill them in the order of `entries`. Interactive rows are also
-- (re)bound to their unit here, which is the only place the "unit" attribute is ever written.
render = function(entries, readable)
    local c = config()
    local secure = c.mode == "interactive" and host ~= nil
    if secure and lockdown() then return end
    local pool, parent = secure and frame.secureRows or frame.rows, secure and host or frame
    local header = STYLES[c.style].header
    local textPx = c.textSize
    local rowHeight, gap = c.barHeight, c.padding
    local layoutKey = rowHeight .. ":" .. gap .. ":" .. header .. ":" .. textPx .. ":" .. c.font .. ":" .. c.fontOutline
    local capacity = math.max(0, math.floor((frame:GetHeight() - header - 4) / (rowHeight + gap)))
    local shown = math.min(#entries, capacity)
    for i = 1, shown do
        local e, row = entries[i], pool[i] or newRow(i, secure)
        if row.layoutKey ~= layoutKey then
            row.layoutKey = layoutKey
            row:SetHeight(rowHeight)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", parent, "TOPLEFT", 5, -(header + 2 + (i - 1) * (rowHeight + gap)))
            row:SetPoint("RIGHT", parent, "RIGHT", -1, 0)
            row.icon:SetSize(rowHeight, rowHeight)
            local halo = math.min(2, gap / 2) -- shadow and edge stay inside the gap, so bars can touch
            for _, t in ipairs(row.halo) do
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", -halo, halo)
                t:SetPoint("BOTTOMRIGHT", halo, -halo)
            end
            applyFont(row.name, c)
            applyFont(row.value, c)
            if row.rank then
                applyFont(row.rank, c)
                row.rank:SetWidth(round(textPx * 1.6))
            end
        end
        if secure then
            if row.boundUnit ~= e.unit then
                row.boundUnit = e.unit
                row:SetAttribute("unit", e.unit)
            end
            row.boundOwner, row.pos, row.active = e.owner, i, true
            row:SetAlpha(1)
        end
        fillRow(row, e, readable, i)
        row:Show()
    end
    for i = shown + 1, #pool do
        pool[i]:Hide()
        pool[i].active = false
    end
end

-- Interactive mode in combat: nothing but values and texts. Rows keep their unit and position (frozen at lockdown);
-- the live order of `entries` only feeds the rank text. With a secret value anywhere the live order is unknown, so
-- the rank is the frozen position.
local function renderFrozen(entries, readable)
    local rank, byUnit = {}, {}
    for i, e in ipairs(entries) do rank[e.unit], byUnit[e.unit] = i, e end
    for _, row in ipairs(frame.secureRows) do
        if row.active then
            local e = byUnit[row.boundUnit]
            fillRow(row, e or { unit = row.boundUnit, owner = row.boundOwner }, readable,
                e and (readable and rank[row.boundUnit] or row.pos) or nil)
            row:SetAlpha(e and 1 or 0.4) -- gone from the group: dimmed, still the same button
        end
    end
end

-- Demo rows; some carry a spec icon, the rest show the class-icon fallback.
local samples = {
    { name = "Ironward", class = "WARRIOR", holder = true, percent = 100, specIcon = "Interface\\Icons\\Ability_Warrior_DefensiveStance" },
    { name = "Vesperglow", class = "PALADIN", percent = 94, specIcon = "Interface\\Icons\\Spell_Holy_HolyBolt" },
    { name = "Emberweaver of Silvermoon", class = "MAGE", percent = 87.4, specIcon = "Interface\\Icons\\Spell_Fire_FlameBolt" },
    { name = "Nettle", class = "DRUID", percent = 68 },
    { name = "Peregrine", class = "HUNTER", percent = 60, specIcon = "Interface\\Icons\\Ability_Hunter_BeastTaming" },
    { name = "Dawnmantle", class = "PRIEST", percent = 48 },
    { name = "Stonewhisper", class = "SHAMAN", percent = 36 },
    { name = "Lockwood", class = "WARLOCK", percent = 25 },
    { name = "Shade", class = "ROGUE", percent = 13 },
    { name = "Thistle", class = "HUNTER", percent = 12 },
    { name = "Greywake", class = "WARRIOR", percent = 11 },
    { name = "Silverleaf", class = "DRUID", percent = 10 },
    { name = "Frostwell", class = "MAGE", percent = 9 },
    { name = "Oakheart", class = "PALADIN", percent = 8 },
    { name = "Stormwatch", class = "SHAMAN", percent = 7 },
    { name = "Brightwick", class = "PRIEST", percent = 6 },
    { name = "Moth", class = "ROGUE", percent = 5 },
}

-- Style, transparency and background; rows read the rest in render.
local function applyLook()
    local c = config()
    local style = STYLES[c.style]
    frame.header:SetHeight(style.header)
    frame.gear:SetSize(style.header - 10, style.header - 10)
    frame.border:SetShown(style.border == true)
    frame.bg:SetAlpha(c.background / 100)
    frame:SetAlpha(c.transparency / 100)
end

local function inCombat()
    return get(InCombatLockdown) == true or get(UnitAffectingCombat, "player") == true
end

-- The hostile unit whose threat list is shown. Sorted: the target. Interactive: clicking a player moves the target
-- onto that player, so the first attackable one of target, focus and the target's target (the tank's boss).
local MOB_CANDIDATES = { "target", "focus", "targettarget" }
local function mobUnit(interactive)
    if interactive then
        for _, unit in ipairs(MOB_CANDIDATES) do
            if get(UnitExists, unit) == true and get(UnitCanAttack, "player", unit) == true then return unit, true end
        end
        return "target", false
    end
    return "target", true
end

-- IsInGroup is true in a raid as well. IsInInstance can be stale right after a loading screen (see the timer below).
local function inZone(zone)
    if zone == "everywhere" then return true end
    local kind
    if zone == "instance" then
        local ok, _, value = pcall(IsInInstance)
        if ok and not secret(value) then kind = value end
    end
    return ns.ThreatListInZone(zone, get(IsInGroup) == true, kind)
end

function ns.UpdateThreatList()
    local c = config()
    if not (frame and c) then return end
    local interactive = c.mode == "interactive"
    local frozen = interactive and lockdown()
    local adjusting = popup and popup:IsShown()
    local settingsOpen = c.enabled and ns.previewWanted and ns.previewWanted()
    local forced = testMode or adjusting or settingsOpen or frame.resizing or frame.moving
    if interactive then ensureHost() end
    zoneOK = forced or inZone(c.zone)
    local visible = ns.ThreatListVisible(c.visibility, inCombat(), forced, zoneOK)
    -- "In Combat" with interactive rows: bind them out of combat even though nothing is shown yet (the state driver
    -- shows the container when combat starts); that is the frozen state.
    local prepare = interactive and host ~= nil and not frozen and c.visibility == "combat"
    if not visible and not prepare then
        frame:Hide()
        setHost(false, forced)
        return
    end
    local mob, hasMob = mobUnit(interactive)
    local entries, readable = {}, true
    if testMode then entries = samples
    elseif c.enabled then entries, readable = ns.CollectThreatList(mob, interactive) end
    if visible and not testMode and #entries > 0 and TrisThreatDB.debugLog == true then
        local class = readable and "readable" or "secret"
        if class ~= lastClass then
            lastClass = class
            ns.DebugLog("safe", "threat list target " .. class)
        end
    end
    local noRows = #entries == 0 or (frozen and not (frame.secureRows and frame.secureRows[1] and frame.secureRows[1].active))
    -- Visibility "Always": an empty list keeps the last values (or an empty window), so the window can be moved.
    if noRows and not forced and visible and c.enabled and c.visibility == "always" then
        if renderedEntries and #renderedEntries > 0 and renderedEntries ~= samples then
            frame:Show()
            setHost(true, forced)
            return
        end
        entries, noRows = {}, false
    end
    if (noRows and not forced) or not visible then
        if prepare and #entries > 0 then render(entries, readable) end
        frame:Hide()
        setHost(false, forced)
        return
    end
    if testMode then frame.title:SetText(L["Threat list demo"])
    elseif #entries > 0 and hasMob then frame.title:SetText(nameOf(mob))
    else frame.title:SetText(L["Threat list"]) end
    renderedEntries, renderedReadable = entries, readable
    applyLook()
    if frozen then
        if frame.secureRows then renderFrozen(entries, readable) end
    else
        render(entries, readable)
    end
    frame:Show()
    setHost(true, forced)
end

-- Options dialog in the look of Blizzard's Edit Mode dialog (EditModeSystemSettingsDialog, EditModeTemplates.xml):
-- title, yellow close x, label + control rows, red/plain buttons. Built from the client's own templates (dropdown,
-- stepper slider, dialog border); each one has a plain fallback when a template is missing. It does not register with
-- Edit Mode itself (taint).
local DM = "HUD_EDIT_MODE_SETTING_DAMAGE_METER_"
local function text(globalName, key)
    local g = globalName and _G[globalName]
    if type(g) == "string" and g ~= "" then return g end
    return L[key]
end

local DIALOG_W, LABEL_W, CONTROL_W, STEP = 380, 100, 225, 34
-- Mode, visibility, lock and test mode live in the main settings window (Options.lua, Threat list section).
local SETTINGS = {
    { key = "style", menu = true, name = { DM .. "STYLE", "Style" }, options = {
        { "default", DM .. "STYLE_DEFAULT", "Default" }, { "bordered", DM .. "STYLE_BORDERED", "Bordered" },
        { "thin", DM .. "STYLE_THIN", "Thin" } } },
    { key = "numbers", menu = true, name = { DM .. "NUMBERS", "Numbers" }, options = {
        { "compact", DM .. "NUMBERS_COMPACT", "Compact" }, { "complete", DM .. "NUMBERS_COMPLETE", "Complete" } } },
    -- width and height: the window's grip resizes the list, no sliders
    { key = "barHeight", name = { DM .. "BAR_HEIGHT", "Bar Height" } },
    { key = "padding", name = { DM .. "PADDING", "Padding" } },
    { key = "transparency", percent = true, name = { DM .. "TRANSPARENCY", "Transparency" } },
    { key = "background", percent = true, name = { DM .. "BACKGROUND", "Background" } },
    { key = "listScale", percent = true, step = 10, name = { nil, "Scale" } },
}
local SNAPSHOT = { "style", "numbers", "width", "height", "barHeight", "padding", "transparency", "background", "listScale",
    "specIcon", "classColor", "point", "x", "y" }
local snapshot, syncing

-- Hover help for the dialog's controls that need a word (the plain sliders and menus are self-explanatory). The helper
-- lives in Options.lua; the list itself works without it.
local TIPS = {
    numbers = "Compact shows whole percents. Complete adds a decimal and the gap to the holder.",
    transparency = "Fades the whole list, text included.",
    test = "Shows demo rows so you can set up the list without a target.",
    listScale = "Makes the whole list larger or smaller, text included.",
    background = "Fades only the list's background.",
    specIcon = "Shows each player's specialization icon instead of the class icon.",
    classColor = "Colors the bars by class.",
    revert = "Undoes the changes made since this dialog opened.",
}
local function tip(widget, title, line)
    if ns.AddTooltip and widget and line then ns.AddTooltip(widget, title, line) end
end

-- Every change lands here (dialog, and the mode dropdown of the main window): save, then one refresh applies it to the
-- live list (demo rows included).
local function change(key, value)
    local c = config()
    if syncing or not c or c[key] == value then return end
    if key == "mode" and lockdown() then -- secure rows cannot be created or hidden in combat
        syncControls()
        return
    end
    c[key] = value
    ns.RefreshThreatList()
end

local function makeLabel(row, label)
    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightMedium")
    fs:SetSize(LABEL_W, 32)
    fs:SetPoint("LEFT")
    fs:SetJustifyH("LEFT")
    fs:SetText(label)
    return fs
end

-- Stepper slider (MinimalSliderWithSteppersTemplate, as Edit Mode); plain OptionsSliderTemplate when missing.
local function makeSlider(row, def, label)
    local range = RANGE[def.key]
    local lo, hi, step = range[1], range[2], def.step or 1
    local function format(value) return round(value) .. (def.percent and "%" or "") end
    local ctl = { change = function(value) change(def.key, round(value)) end }
    local ok, s = pcall(CreateFrame, "Frame", nil, row, "MinimalSliderWithSteppersTemplate")
    if ok and s and s.Init and MinimalSliderWithSteppersMixin and CreateMinimalSliderFormatter and s.RegisterCallback then
        local right = MinimalSliderWithSteppersMixin.Label.Right
        s:SetSize(200, 32)
        s:SetPoint("LEFT", label, "RIGHT", 5, 0)
        s:Init(config()[def.key], lo, hi, (hi - lo) / step, { [right] = CreateMinimalSliderFormatter(right, format) })
        s:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value) ctl.change(value) end, row)
        ctl.sync = function(value) s:SetValue(value) end
        ctl.widget = s
        return ctl
    end
    if ok and s and s.Hide then s:Hide() end
    local slider = CreateFrame("Slider", nil, row, "OptionsSliderTemplate")
    slider:SetSize(165, 16)
    slider:SetPoint("LEFT", label, "RIGHT", 10, 0)
    slider:SetMinMaxValues(lo, hi)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    if slider.Low then slider.Low:SetText("") end
    if slider.High then slider.High:SetText("") end
    local value = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    value:SetPoint("LEFT", slider, "RIGHT", 8, 0)
    slider:SetScript("OnValueChanged", function(_, v)
        value:SetText(format(v))
        ctl.change(v)
    end)
    ctl.sync = function(v)
        slider:SetValue(v)
        value:SetText(format(v))
    end
    ctl.widget = slider
    return ctl
end

-- Dropdown (WowStyle1DropdownTemplate + radio menu, as Edit Mode); a button cycling the options when missing.
local function makeMenu(row, def, label)
    local options = {}
    for i, o in ipairs(def.options) do options[i] = { value = o[1], text = text(o[2], o[3]) } end
    local ctl = { change = function(value) change(def.key, value) end }
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, row, "WowStyle1DropdownTemplate")
    if ok and dd and dd.SetupMenu then
        dd:SetWidth(CONTROL_W)
        dd:SetPoint("LEFT", label, "RIGHT", 5, 0)
        dd:SetupMenu(function(_, root)
            for _, o in ipairs(options) do
                root:CreateRadio(o.text, function(value) return config()[def.key] == value end, ctl.change, o.value)
            end
        end)
        ctl.sync = function() if dd.GenerateMenu then dd:GenerateMenu() end end
        ctl.widget = dd
        return ctl
    end
    if ok and dd and dd.Hide then dd:Hide() end
    local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    button:SetSize(CONTROL_W, 24)
    button:SetPoint("LEFT", label, "RIGHT", 5, 0)
    button:SetScript("OnClick", function()
        local current = 1
        for i, o in ipairs(options) do if o.value == config()[def.key] then current = i end end
        ctl.change(options[current % #options + 1].value)
    end)
    ctl.sync = function()
        for _, o in ipairs(options) do if o.value == config()[def.key] then button:SetText(o.text) end end
    end
    ctl.widget = button
    return ctl
end

ns.ChangeThreatList = change

-- The test mode of the main window: demo rows, never started in combat (it ends when combat starts).
function ns.ThreatListTesting() return testMode end
function ns.SetThreatListTest(on)
    testMode = on == true and not lockdown()
    if popup then syncControls() end
    ns.RefreshThreatList()
end

local function makeCheck(parent, caption, x, y, onClick)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(28, 28)
    check:SetPoint("TOPLEFT", x, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightMedium")
    fs:SetPoint("LEFT", check, "RIGHT", 2, 0)
    fs:SetText(caption)
    check:SetHitRectInsets(0, -120, 0, 0)
    check:SetScript("OnClick", onClick)
    return check
end

syncControls = function()
    if not popup then return end
    local c = config()
    syncing = true
    popup.spec:SetChecked(c.specIcon)
    popup.classColor:SetChecked(c.classColor)
    popup.test:SetChecked(testMode)
    for _, def in ipairs(SETTINGS) do popup.controls[def.key].sync(c[def.key]) end
    syncing = false
end

local function buildPopup()
    popup = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    popup:SetSize(DIALOG_W, 456)
    popup:SetClampedToScreen(true)
    popup:SetFrameStrata("DIALOG")
    popup:EnableMouse(true)
    popup:SetMovable(true)
    popup:RegisterForDrag("LeftButton")
    popup:SetScript("OnDragStart", function(self) self:StartMoving() end)
    popup:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    local okBorder = pcall(CreateFrame, "Frame", nil, popup, "DialogBorderTranslucentTemplate")
    if not okBorder then
        popup:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 14 })
        popup:SetBackdropColor(0.035, 0.045, 0.06, 0.98)
    end
    local heading = popup:CreateFontString(nil, "OVERLAY", _G.GameFontHighlightLarge and "GameFontHighlightLarge" or "GameFontNormal")
    heading:SetPoint("TOP", 0, -15)
    heading:SetText(L["Threat list appearance"])
    local close = CreateFrame("Button", nil, popup, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function() popup:Hide() end)
    popup.controls = {}
    local y = -50
    for _, def in ipairs(SETTINGS) do
        local row = CreateFrame("Frame", nil, popup)
        row:SetSize(DIALOG_W - 50, 32)
        row:SetPoint("TOPLEFT", 25, y)
        local label = makeLabel(row, text(def.name[1], def.name[2]))
        popup.controls[def.key] = def.menu and makeMenu(row, def, label) or makeSlider(row, def, label)
        tip(popup.controls[def.key].widget, text(def.name[1], def.name[2]), TIPS[def.key])
        y = y - STEP
    end
    popup.spec = makeCheck(popup, text(DM .. "SHOW_SPEC_ICON", "Show Spec Icon"), 20, y, function(self)
        change("specIcon", not not self:GetChecked())
    end)
    tip(popup.spec, text(DM .. "SHOW_SPEC_ICON", "Show Spec Icon"), TIPS.specIcon)
    popup.classColor = makeCheck(popup, text(DM .. "SHOW_CLASS_COLOR", "Show Class Color"), 190, y, function(self)
        change("classColor", not not self:GetChecked())
    end)
    tip(popup.classColor, text(DM .. "SHOW_CLASS_COLOR", "Show Class Color"), TIPS.classColor)
    y = y - STEP + 4
    popup.test = makeCheck(popup, L["Test mode"], 20, y, function(self) ns.SetThreatListTest(not not self:GetChecked()) end)
    tip(popup.test, L["Test mode"], TIPS.test)
    y = y - STEP - 4
    popup.revert = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
    popup.revert:SetSize(220, 28)
    popup.revert:SetPoint("TOP", 0, y)
    popup.revert:SetText(text("HUD_EDIT_MODE_REVERT_CHANGES", "Revert Changes"))
    tip(popup.revert, text("HUD_EDIT_MODE_REVERT_CHANGES", "Revert Changes"), TIPS.revert)
    popup.revert:SetScript("OnClick", function()
        local c = config()
        for key, value in pairs(snapshot or {}) do c[key] = value end
        ns.RefreshThreatList()
    end)
    popup:SetScript("OnHide", function() ns.RefreshThreatList() end)
    ns.threatListOptions = popup
end

function ns.OpenThreatListOptions()
    local c = config()
    if not c then return end
    if not frame then build() end
    if not popup then buildPopup() end
    if not popup:IsShown() then
        snapshot = {} -- what Revert Changes returns to
        for _, key in ipairs(SNAPSHOT) do snapshot[key] = c[key] end
    end
    popup:ClearAllPoints()
    popup:SetPoint("TOPLEFT", frame, "TOPRIGHT", 6, 0)
    popup:Show()
    ns.RefreshThreatList()
end

-- Off without a test or configuration dialog leaves no list events registered.
function ns.RefreshThreatList()
    if not TrisThreatDB then return end
    local c = ns.NormalizeThreatList(TrisThreatDB.threatList)
    TrisThreatDB.threatList = c
    -- The open settings window keeps the events too, so its mode dropdown and test checkbox follow combat.
    if not (c.enabled or testMode or (popup and popup:IsShown()) or (ns.previewWanted and ns.previewWanted())) then
        driver:UnregisterAllEvents()
        driver:SetScript("OnUpdate", nil)
        if frame then frame:Hide() end
        if host then
            setHost(false, true) -- forced: no state driver, or the rows would still appear in combat
            -- Turned off in combat: the rows can only be hidden after it (alpha 0 until then).
            if lockdown() then pcall(driver.RegisterEvent, driver, "PLAYER_REGEN_ENABLED") end
        end
        return
    end
    if not frame then build() end
    for _, event in ipairs(EVENTS) do pcall(driver.RegisterEvent, driver, event) end
    -- Interactive mode: the mob may be the focus or the target's target (the target itself is the clicked player).
    for _, event in ipairs(INTERACTIVE_EVENTS) do
        if c.mode == "interactive" then
            if event == "UNIT_TARGET" then
                pcall(driver.RegisterUnitEvent, driver, event, "target")
            else
                pcall(driver.RegisterEvent, driver, event)
            end
        else
            driver:UnregisterEvent(event)
        end
    end
    if c.locked then stopInteraction() end
    frame:EnableMouse(not c.locked)
    frame.header:EnableMouse(not c.locked)
    frame.grip:SetShown(not c.locked)
    if not (frame.moving or frame.resizing) then place() end
    syncControls()
    ns.UpdateThreatList()
end

-- The OnUpdate script is the dirty flag: an event sets it, the next allowed frame (max 5 per second) rebuilds the
-- list once and removes it again.
local function onUpdate(self)
    local now = GetTime()
    if now < nextUpdate then return end
    nextUpdate = now + 0.2
    self:SetScript("OnUpdate", nil)
    ns.UpdateThreatList()
end

driver = CreateFrame("Frame")
driver:RegisterEvent("PLAYER_LOGIN")
driver:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        ns.RefreshThreatList()
        return
    end
    if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        if event == "PLAYER_REGEN_DISABLED" then testMode = false end
        ns.RefreshThreatList()
        if ns.SyncThreatListSection then ns.SyncThreatListSection() end -- test checkbox, mode dropdown
        return
    end
    if event == "PLAYER_ENTERING_WORLD" and C_Timer and C_Timer.After then
        -- IsInInstance can be stale right after a loading screen: look again.
        C_Timer.After(1, function() pcall(ns.UpdateThreatList) end)
    end
    self:SetScript("OnUpdate", onUpdate)
end)
