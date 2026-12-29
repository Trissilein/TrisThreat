local _, ns = ...
local L = ns.L

-- The category panel: a small floating window that fills the mob database (Dungeon.lua) while playing. Click a category to put
-- your target into it; right-click it to rename, recolor or delete it.

local WIDTH, ROW, PAD, TOP = 190, 22, 10, 48
local panel
local rows = {}
local editing -- key of the category being renamed

local function config() return TrisThreatDB.dungeon end

local function changed()
    ns.RefreshAll()
    ns.RefreshMobPanel()
end

local function assign(kind)
    if ns.AssignMob("target", kind) then changed() end
end

local function setColor(category)
    ns.PickColor(category.color, function(r, g, b)
        category.color[1], category.color[2], category.color[3] = r, g, b
        changed()
    end)
end

local function startRename(key)
    for _, row in ipairs(rows) do -- another name still being typed is kept
        if editing and row.category.key == editing then ns.RenameCategory(editing, row.edit:GetText()) end
    end
    editing = key
    ns.RefreshMobPanel()
end

local function openMenu(row)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local category = row.category
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateButton(L["Rename"], function() startRename(category.key) end)
        root:CreateButton(L["Change color"], function() setColor(category) end)
        if not ns.CategoryIsBuiltIn(category.key) then
            root:CreateButton(L["Delete"], function() ns.DeleteCategory(category.key); changed() end)
        end
    end)
end

-- A flat line: highlight on hover, text at x. Its mark shows which choice your target has.
local function newLine(x)
    local line = CreateFrame("Button", nil, panel)
    line:SetSize(WIDTH - 2 * PAD, ROW)
    local hover = line:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 0.82, 0.35, 0.15)
    line.mark = line:CreateTexture(nil, "BACKGROUND")
    line.mark:SetAllPoints()
    line.mark:SetColorTexture(1, 0.82, 0.35, 0.28)
    line.text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line.text:SetPoint("LEFT", x, 0)
    line.text:SetPoint("RIGHT", -4, 0)
    line.text:SetJustifyH("LEFT")
    line.text:SetWordWrap(false)
    return line
end

local function newRow()
    local row = newLine(26)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        if button == "RightButton" then openMenu(self) else assign(self.category.key) end
    end)
    row.swatch = CreateFrame("Button", nil, row)
    row.swatch:SetSize(14, 14)
    row.swatch:SetPoint("LEFT", 5, 0)
    row.swatch.color = row.swatch:CreateTexture(nil, "ARTWORK")
    row.swatch.color:SetAllPoints()
    row.swatch.color:SetTexture("Interface\\Buttons\\WHITE8X8")
    row.swatch:SetScript("OnClick", function() setColor(row.category) end)
    ns.AddTooltip(row.swatch, "Change color", "Click to change the color.")

    local edit = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    edit:SetPoint("LEFT", 30, 0)
    edit:SetPoint("RIGHT", -4, 0)
    edit:SetHeight(18)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(ns.CATEGORY_NAME_MAX)
    edit:Hide()
    local function finish(save)
        if editing ~= row.category.key then return end
        editing = nil
        if save then ns.RenameCategory(row.category.key, edit:GetText()) end
        edit:ClearFocus()
        ns.RefreshMobPanel()
    end
    edit:SetScript("OnEnterPressed", function() finish(true) end)
    edit:SetScript("OnEditFocusLost", function() finish(true) end)
    edit:SetScript("OnEscapePressed", function() finish(false) end)
    row.edit = edit
    row:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(ns.CategoryName(self.category), 1, 0.82, 0.2)
        GameTooltip:AddLine(L["Click: put your target into this category. Right-click: rename, color, delete."], 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    row:HookScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function build()
    panel = CreateFrame("Frame", "TrisThreatMobPanel", UIParent, "BackdropTemplate")
    ns.StylePanel(panel, 0.035, 0.04, 0.05)
    panel:SetWidth(WIDTH)
    panel:SetFrameStrata("MEDIUM")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:SetDontSavePosition(true) -- the position is ours (panelPos), not the client's layout cache
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint(1)
        config().panelPos = { point, relative, x, y }
    end)
    local pos = config().panelPos
    if pos then panel:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else panel:SetPoint("RIGHT", UIParent, "RIGHT", -260, 0) end

    panel.name = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.name:SetPoint("TOPLEFT", PAD, -9)
    panel.name:SetPoint("TOPRIGHT", -28, -9)
    panel.name:SetJustifyH("LEFT")
    panel.name:SetWordWrap(false)
    panel.hint = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.hint:SetPoint("TOPLEFT", PAD, -27)
    panel.hint:SetPoint("TOPRIGHT", -PAD, -27)
    panel.hint:SetJustifyH("LEFT")
    panel.hint:SetWordWrap(false)

    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -4, -4)
    ns.AddTooltip(close, "Close", "Hides the panel. Bring it back under Dungeon Mode in the settings.")
    close:SetScript("OnClick", function()
        config().panel = false
        ns.RefreshMobPanel()
        ns.RefreshOptions()
    end)

    panel.normal = newLine(26)
    panel.normal.text:SetText(L["Normal color"])
    panel.normal:SetScript("OnClick", function() assign("none") end)
    ns.AddTooltip(panel.normal, "Normal color", "Never colors enemies like your target.")
    panel.auto = newLine(26)
    panel.auto.text:SetText(L["Automatic"])
    panel.auto:SetScript("OnClick", function() assign(nil) end)
    ns.AddTooltip(panel.auto, "Automatic", "Forgets your choice; the game's own hints decide.")
    panel.add = newLine(6)
    panel.add.text:SetText("+ " .. L["New category"])
    panel.add.mark:Hide()
    panel.add:SetScript("OnClick", function()
        local category = ns.AddCategory(L["New category"])
        if category then startRename(category.key) end
    end)
    ns.AddTooltip(panel.add, "New category", "Adds a category of your own.")
end

function ns.MobPanelWanted()
    local db = TrisThreatDB
    local cfg = db and db.dungeon
    return cfg ~= nil and cfg.enabled and cfg.panel and (ns.DungeonActive() or ns.previewWanted()) or false
end

function ns.RefreshMobPanel()
    if not ns.MobPanelWanted() then
        if panel then editing = nil; panel:Hide() end
        return
    end
    if not panel then build() end
    local isMob = ns.IsMob("target")
    local key, exact = nil, nil
    if isMob then key, exact = ns.MobKey("target") end
    local stored = key and config().mobs[key]
    -- The name may be secret: the font string shows it all the same.
    if isMob then panel.name:SetText((UnitName("target"))) else panel.name:SetText(L["No enemy targeted"]) end
    panel.hint:SetText(isMob and (not key and L["This enemy cannot be identified here."]
        or not exact and L["Saved for all enemies like this one."]) or "")

    local list, y = config().categories, -TOP
    for i, category in ipairs(list) do
        local row = rows[i] or newRow()
        rows[i] = row
        row.category = category
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", PAD, y)
        row.swatch.color:SetVertexColor(category.color[1], category.color[2], category.color[3], 1)
        row.text:SetText(ns.CategoryName(category))
        row.mark:SetShown(stored == category.key)
        row:SetAlpha((key or editing == category.key) and 1 or 0.6)
        local edit = editing == category.key
        row.text:SetShown(not edit)
        row:Show() -- before the focus: a hidden edit box cannot take it
        if edit and not row.edit:IsShown() then
            row.edit:SetText(ns.CategoryName(category))
            row.edit:Show()
            row.edit:SetFocus()
            row.edit:HighlightText()
        elseif not edit then
            row.edit:Hide()
        end
        y = y - ROW
    end
    for i = #list + 1, #rows do rows[i].edit:Hide(); rows[i]:Hide() end
    y = y - 4
    for _, line in ipairs({ panel.normal, panel.auto }) do
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", PAD, y)
        line:SetAlpha(key and 1 or 0.6)
        y = y - ROW
    end
    panel.normal.mark:SetShown(stored == "none")
    panel.auto.mark:SetShown(key ~= nil and stored == nil)
    panel.add:ClearAllPoints()
    panel.add:SetPoint("TOPLEFT", PAD, y - 4)
    panel.add:SetShown(#list < ns.MAX_CATEGORIES)
    panel:SetHeight(-y + 4 + ROW + PAD)
    panel:Show()
end

local driver = CreateFrame("Frame")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:RegisterEvent("PLAYER_TARGET_CHANGED")
driver:SetScript("OnEvent", function() ns.RefreshMobPanel() end)
