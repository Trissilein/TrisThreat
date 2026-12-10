local _, ns = ...
local unpack = unpack or table.unpack
local secret = issecretvalue or function() return false end
local docks = { left = true, right = true, top = true, bottom = true, inside = true }
local defaultColors = { { 1, 0.18, 0.15 }, { 1, 0.82, 0.1 }, { 0.2, 0.9, 0.35 } }

local function number(value, fallback, low, high)
    if secret(value) or type(value) ~= "number" or value ~= value then return fallback end
    return math.max(low, math.min(high, value))
end

function ns.NormalizeManaGo(cfg)
    cfg = type(cfg) == "table" and cfg or {}
    cfg.enabled = cfg.enabled == true
    cfg.auto = cfg.auto ~= false
    local source = type(cfg.thresholds) == "table" and cfg.thresholds or { 25, 75 }
    local thresholds = {}
    for _, value in ipairs(source) do
        if type(value) == "number" and not secret(value) and value == value and value > 0 and value < 100 then
            thresholds[#thresholds + 1] = value
        end
    end
    table.sort(thresholds)
    local unique = {}
    for _, value in ipairs(thresholds) do
        if unique[#unique] ~= value then unique[#unique + 1] = value end
    end
    cfg.thresholds = unique
    source = type(cfg.colors) == "table" and cfg.colors or {}
    local colors = {}
    for i = 1, #unique + 1 do
        local fallback = defaultColors[math.min(i, 3)]
        local c = type(source[i]) == "table" and source[i] or {}
        colors[i] = {}
        for j = 1, 3 do colors[i][j] = number(c[j], fallback[j], 0, 1) end
    end
    cfg.colors = colors
    for _, key in ipairs({ "hidden", "manual", "widgets" }) do
        if type(cfg[key]) ~= "table" then cfg[key] = {} end
    end
    for guid, widget in pairs(cfg.widgets) do
        if type(guid) ~= "string" or type(widget) ~= "table" then cfg.widgets[guid] = nil end
    end
    cfg.group = type(cfg.group) == "table" and cfg.group or {}
    cfg.group.x = number(cfg.group.x, 0, -10000, 10000)
    cfg.group.y = number(cfg.group.y, 100, -10000, 10000)
    cfg.group.perLine = math.floor(number(cfg.group.perLine, 4, 1, 40))
    cfg.group.direction = cfg.group.direction == "vertical" and "vertical" or "horizontal"
    return cfg
end

function ns.GetManaGoColor(percent, cfg)
    if secret(percent) or type(percent) ~= "number" or percent ~= percent then return 0.55, 0.55, 0.55 end
    local index = 1
    for i, threshold in ipairs(cfg.thresholds) do
        if percent < threshold or (i > 1 and percent == threshold) then break end
        index = index + 1
    end
    return unpack(cfg.colors[index])
end

function ns.GetManaGoGrid(count, group, width, height)
    local across = math.max(1, math.floor(width / 118))
    local down = math.max(1, math.floor(height / 34))
    count = math.max(count, 1)
    if group.direction == "vertical" then
        local perLine = math.min(down, math.max(group.perLine, math.ceil(count / across)))
        return perLine, math.ceil(count / perLine) * 118 - 6, math.min(count, perLine) * 34 - 6
    end
    local perLine = math.min(across, math.max(group.perLine, math.ceil(count / down)))
    return perLine, math.min(count, perLine) * 118 - 6, math.ceil(count / perLine) * 34 - 6
end

function ns.GetManaGoCell(index, perLine, direction)
    if direction == "vertical" then return math.floor(index / perLine) * 118, -(index % perLine) * 34 end
    return (index % perLine) * 118, -math.floor(index / perLine) * 34
end

function ns.ClampManaGoPosition(config, width, height, screenWidth, screenHeight)
    local xLimit = math.max(0, (screenWidth - width) / 2)
    local yLimit = math.max(0, (screenHeight - height) / 2)
    return number(config.x, 0, -xLimit, xLimit), number(config.y, 0, -yLimit, yLimit)
end

local function readable(value)
    return not secret(value) and value ~= nil
end
local function get(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and readable(value) then return value end
end

function ns.GetManaGoCandidates()
    local units, result, seen = {}, {}, {}
    local raid = get(IsInRaid)
    local grouped = raid or get(IsInGroup)
    if raid then
        local count = get(GetNumGroupMembers) or 0
        units[#units + 1] = "player"
        for i = 1, count do units[#units + 1] = "raid" .. i end
    elseif grouped then
        units[#units + 1] = "player"
        local count = get(GetNumSubgroupMembers) or 0
        for i = 1, count do units[#units + 1] = "party" .. i end
    else
        units[#units + 1] = "player"
    end
    units[#units + 1] = "focus"
    for _, unit in ipairs(units) do
        if get(UnitExists, unit) and get(UnitIsPlayer, unit) and get(UnitCanAssist, "player", unit) then
            local guid = get(UnitGUID, unit)
            if type(guid) == "string" and not seen[guid] then
                local name = get(UnitName, unit) or unit
                local role = get(UnitGroupRolesAssigned, unit)
                local entry = { key = guid, guid = guid, unit = unit, name = name, auto = grouped and role == "HEALER" and unit ~= "focus" or false }
                seen[guid] = entry
                result[#result + 1] = entry
            elseif type(guid) == "string" then
                if unit == "focus" then seen[guid].focus = true end
                if grouped and unit ~= "focus" and get(UnitGroupRolesAssigned, unit) == "HEALER" then seen[guid].auto = true end
            end
        end
    end
    return result
end

function ns.CreateManaGoWidget(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(112, 28)
    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.035, 0.045, 0.065, 0.9)
    local foreground = CreateFrame("Frame", nil, frame)
    foreground:SetAllPoints(frame)
    foreground:SetFrameLevel(frame:GetFrameLevel() + 2)
    frame.light = foreground:CreateTexture(nil, "OVERLAY")
    frame.light:SetSize(9, 9)
    frame.light:SetPoint("LEFT", frame, "LEFT", 5, 0)
    frame.light:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
    frame.bar = CreateFrame("StatusBar", nil, frame)
    frame.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    frame.bar:SetMinMaxValues(0, 1)
    local empty = frame.bar:CreateTexture(nil, "BACKGROUND")
    empty:SetAllPoints()
    empty:SetColorTexture(0.13, 0.15, 0.18, 0.8)
    frame.name = foreground:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    frame.name:SetPoint("CENTER", frame, "CENTER", 7, 2)
    frame.name:SetWidth(90)
    frame.name:SetWordWrap(false)
    frame.name:SetTextColor(1, 1, 1)
    frame.name:SetShadowColor(0, 0, 0, 1)
    frame.name:SetShadowOffset(1, -1)
    return frame
end

local function dockWidget(widget, dock)
    local bar = widget.bar
    bar:ClearAllPoints()
    if dock == "left" or dock == "right" then
        bar:SetOrientation("VERTICAL")
        bar:SetWidth(5)
        bar:SetPoint("TOP" .. string.upper(dock), widget, "TOP" .. string.upper(dock), 0, 0)
        bar:SetPoint("BOTTOM" .. string.upper(dock), widget, "BOTTOM" .. string.upper(dock), 0, 0)
    elseif dock == "inside" then
        bar:SetOrientation("HORIZONTAL")
        bar:SetAllPoints(widget)
    else
        bar:SetOrientation("HORIZONTAL")
        bar:SetHeight(5)
        local edge = dock == "top" and "TOP" or "BOTTOM"
        bar:SetPoint(edge .. "LEFT", widget, edge .. "LEFT", 0, 0)
        bar:SetPoint(edge .. "RIGHT", widget, edge .. "RIGHT", 0, 0)
    end
end

function ns.RenderManaGoWidget(widget, name, percent, dock, cfg)
    dockWidget(widget, docks[dock] and dock or "bottom")
    widget.name:SetText(name or "")
    if secret(percent) or type(percent) ~= "number" then
        widget.bar:SetValue(0)
        widget.bar:SetStatusBarColor(0.55, 0.55, 0.55)
        widget.light:SetVertexColor(0.55, 0.55, 0.55)
    else
        widget.bar:SetValue(number(percent, 0, 0, 100) / 100)
        local r, g, b = ns.GetManaGoColor(percent, cfg)
        widget.bar:SetStatusBarColor(r, g, b)
        widget.light:SetVertexColor(r, g, b)
    end
end

local root, driver, curve, activeConfig, dragging
local frames, shown = {}, {}
local function currentConfig()
    if not TrisThreatDB then return nil end
    return TrisThreatDB.manaGo
end
local function buildCurve(cfg)
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor and Enum and Enum.LuaCurveType) then return nil end
    local ok, result = pcall(function()
        local c = C_CurveUtil.CreateColorCurve()
        c:SetType(Enum.LuaCurveType.Step)
        c:AddPoint(0, CreateColor(unpack(cfg.colors[1])))
        for i, threshold in ipairs(cfg.thresholds) do
            c:AddPoint(math.min(1, threshold / 100 + (i == 1 and 0 or 0.000001)), CreateColor(unpack(cfg.colors[i + 1])))
        end
        return c
    end)
    if ok then return result end
end
local function updatePower(frame, unit)
    local max = get(UnitPowerMax, unit, 0)
    if max == 0 or not UnitPowerPercent then
        frame.bar:SetValue(0)
        frame.bar:SetStatusBarColor(0.55, 0.55, 0.55)
        frame.light:SetVertexColor(0.55, 0.55, 0.55)
        return
    end
    local ok, value = pcall(UnitPowerPercent, unit, 0, false, CurveConstants and CurveConstants.ZeroToOne)
    if not ok or (not secret(value) and type(value) ~= "number") then
        frame.bar:SetValue(0)
        frame.bar:SetStatusBarColor(0.55, 0.55, 0.55)
        frame.light:SetVertexColor(0.55, 0.55, 0.55)
        return
    end
    frame.bar:SetValue(value)
    if not secret(value) then
        local r, g, b = ns.GetManaGoColor(value * 100, activeConfig)
        frame.bar:SetStatusBarColor(r, g, b)
        frame.light:SetVertexColor(r, g, b)
        return
    end
    if curve then
        local colorOK, color = pcall(UnitPowerPercent, unit, 0, false, curve)
        if colorOK then
            local applied = pcall(function()
                local r, g, b = color:GetRGB()
                frame.bar:GetStatusBarTexture():SetVertexColor(r, g, b)
                frame.light:SetVertexColor(r, g, b)
            end)
            if applied then return end
        end
    end
    frame.bar:SetStatusBarColor(0.55, 0.55, 0.55)
    frame.light:SetVertexColor(0.55, 0.55, 0.55)
end
local function position(frame, config)
    local x, y = ns.ClampManaGoPosition(config, frame:GetWidth(), frame:GetHeight(), UIParent:GetWidth(), UIParent:GetHeight())
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
end
local function ensureRoot()
    if root then return end
    root = CreateFrame("Frame", nil, UIParent)
    root:SetSize(1, 1)
    root:SetMovable(true)
    root:SetClampedToScreen(true)
end
local function newFrame(guid)
    local frame = ns.CreateManaGoWidget(UIParent)
    frame.guid = guid
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        local cfg = currentConfig()
        dragging = true
        local settings = cfg.widgets[self.guid]
        if IsShiftKeyDown() or (settings and settings.detached) then
            settings = settings or {}; cfg.widgets[self.guid] = settings
            settings.detached = true
            self:StartMoving()
            self.dragSelf = true
        else
            root:StartMoving()
            self.dragSelf = false
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        local cfg = currentConfig()
        local moving = self.dragSelf and self or root
        moving:StopMovingOrSizing()
        dragging = false
        local x, y = moving:GetCenter()
        local px, py = UIParent:GetCenter()
        if x and y and px and py then
            local settings = self.dragSelf and cfg.widgets[self.guid] or cfg.group
            settings.x, settings.y = x - px, y - py
        end
        ns.RefreshManaGo()
        if ns.RefreshManaGoOptions then ns.RefreshManaGoOptions() end
    end)
    frame:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then
            local cfg = currentConfig()
            cfg.hidden[self.guid] = true
            ns.RefreshManaGo()
            if ns.RefreshManaGoOptions then ns.RefreshManaGoOptions() end
        end
    end)
    return frame
end

function ns.RefreshManaGo()
    if dragging then return end
    local cfg = currentConfig()
    if cfg then
        cfg = ns.NormalizeManaGo(cfg)
        TrisThreatDB.manaGo = cfg
        activeConfig = cfg
    end
    if not cfg or not cfg.enabled then
        for _, frame in pairs(shown) do frame:Hide() end
        shown = {}
        if driver then driver:UnregisterAllEvents() end
        return
    end
    ensureRoot()
    if driver then
        for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "PLAYER_FOCUS_CHANGED", "PLAYER_ENTERING_WORLD", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_CONNECTION", "PLAYER_REGEN_ENABLED", "DISPLAY_SIZE_CHANGED" }) do pcall(driver.RegisterEvent, driver, event) end
    end
    curve = buildCurve(cfg)
    local selected = {}
    local groupedCount = 0
    for _, candidate in ipairs(ns.GetManaGoCandidates()) do
        local settings = cfg.widgets[candidate.guid]
        local manual = cfg.manual[candidate.guid] or (candidate.unit == "player" and cfg.manual.player)
            or ((candidate.unit == "focus" or candidate.focus) and cfg.manual.focus)
        if (manual or (cfg.auto and candidate.auto)) and not cfg.hidden[candidate.guid] then
            selected[#selected + 1] = candidate
            if type(settings) ~= "table" or not settings.detached then groupedCount = groupedCount + 1 end
        end
    end
    local perLine, width, height = ns.GetManaGoGrid(groupedCount, cfg.group, UIParent:GetWidth(), UIParent:GetHeight())
    root:SetSize(width, height)
    position(root, cfg.group)
    local active, index = {}, 0
    for _, candidate in ipairs(selected) do
        local guid = candidate.guid
        local frame = frames[guid] or newFrame(guid)
        frames[guid], active[guid] = frame, frame
        local settings = type(cfg.widgets[guid]) == "table" and cfg.widgets[guid] or nil
        ns.RenderManaGoWidget(frame, candidate.name, nil, settings and settings.dock, cfg)
        if settings and settings.detached then
            position(frame, settings)
        else
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", root, "TOPLEFT", ns.GetManaGoCell(index, perLine, cfg.group.direction))
            index = index + 1
        end
        frame.unit = candidate.unit
        updatePower(frame, candidate.unit)
        frame:Show()
    end
    for guid, frame in pairs(shown) do if not active[guid] then frame:Hide() end end
    shown = active
end

driver = CreateFrame("Frame")
driver:RegisterEvent("ADDON_LOADED")
driver:SetScript("OnEvent", function(self, event, unit)
    if event == "ADDON_LOADED" then
        if unit ~= ns.name then return end
        self:UnregisterEvent("ADDON_LOADED")
        ns.RefreshManaGo()
    elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
        for _, frame in pairs(shown) do
            if frame.unit == unit or get(UnitIsUnit, frame.unit, unit) then updatePower(frame, frame.unit) end
        end
    else
        ns.RefreshManaGo()
        if (event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED" or event == "PLAYER_FOCUS_CHANGED") and ns.RefreshManaGoOptions then
            ns.RefreshManaGoOptions()
        end
    end
end)
