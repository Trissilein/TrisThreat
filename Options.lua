local addonName, ns = ...
local L = ns.L

local frame
local controls = {}       -- refresh functions
local floatingOnly = {}   -- controls enabled only in floating mode

local WIDTH, HEIGHT = 660, 732
local COL1, COL2, COLW = 16, 342, 302

-- Same look as the WoWraVox window: dark marble panel, gold corners, thin brown rules.
local function stylePanel(panel, r, g, b)
    panel:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    panel:SetBackdropColor(r, g, b, 0.97)
    panel:SetBackdropBorderColor(0.52, 0.41, 0.2, 1)
    local surface = panel:CreateTexture(nil, "BACKGROUND", nil, -1)
    surface:SetPoint("TOPLEFT", 4, -4)
    surface:SetPoint("BOTTOMRIGHT", -4, 4)
    surface:SetColorTexture(r, g, b, 0.99)
    local marble = panel:CreateTexture(nil, "BACKGROUND", nil, 1)
    marble:SetAllPoints()
    marble:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble")
    marble:SetAlpha(0.12)
    for _, point in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
        local corner = panel:CreateTexture(nil, "BORDER")
        corner:SetSize(6, 6)
        corner:SetPoint(point, panel, point, 0, 0)
        corner:SetColorTexture(0.88, 0.68, 0.24, 0.95)
    end
end

local function label(parent, text, template)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
    fs:SetText(L[text] or text)
    -- Explanations and values in a muted, desaturated gold; labels stay white, headings gold.
    if template == "GameFontNormalSmall" then fs:SetTextColor(0.76, 0.72, 0.6) end
    return fs
end

-- Hover help for every control, keyed by the control's label. One short line each; a second only for a real caveat.
local TIPS = {
    ["Auto adjust elements"] = "Moves the name and icons aside so the element covers nothing. Blizzard nameplates only.",
    ["Color"] = "Chooses what takes the threat color: number, background, both or neither. A strip's fill is always colored.",
    ["Color the health bar"] = "Tints the filled part of the health bar. Blizzard nameplates only.",
    ["Number on the strip"] = "Shows the threat number at the strip's right end. Strip mode only.",
    ["Glow color"] = "Color of the glow.",
    ["Arrow color"] = "Color of the arrows.",
    ["Role"] = "Tanks want green, everyone else wants to avoid red. Automatic detects your role.",
    ["Bars"] = "How the strip scales: by each enemy's own lead, or compared across enemies. Strip mode only.",
    ["Size"] = "Scales the element. Free position only.",
    ["Reset position"] = "Free position only: back to the bar's top-left corner at normal size.",
    ["Show threat bar"] = "Turns the nameplate threat bar on or off.",
    ["Show"] = "Shows the bar always, only solo, or only in a group.",
    ["Hide on trivial mobs"] = "Hides the element on trivial and minor enemies.",
    ["Show minimap icon"] = "Shows the TrisThreat button on the minimap. Right-click it to hide it.",
    ["Preview threat"] = "Tries a threat value on the preview and your target, no combat needed.",
    ["Off-tank"] = "Previews blue: another tank or pet holds the enemy. Tanks only.",
    ["Reach"] = "How far the glow reaches above the bar.",
    ["Strength"] = "How bright the glow is.",
    ["Softness"] = "Low: bright almost to a hard edge. High: fades out over the whole reach.",
    ["Length"] = "Lengthens the glow at both ends; negative values shorten it.",
    ["X"] = "Moves the glow left or right.",
    ["Y"] = "Moves the glow down or up.",
    ["Glow"] = "Lights the bar of the enemy that is safe to attack.",
    ["Scale"] = "Makes the nameplate larger.",
    ["Font"] = "Typeface of the list's text. Fonts of installed SharedMedia addons appear here too.",
    ["Outline"] = "Outline around the list's text.",
    ["Text size"] = "Font size of the list's text in points.",
    ["Safe size"] = "How large the safe enemy's nameplate gets (1.0 is normal).",
    ["Target size"] = "How large your target's nameplate gets (1.0 is normal).",
    ["Arrows"] = "Two arrows beside the health bar, pointing at it.",
    ["My target"] = "Marks your current target with arrows and a larger nameplate. Works for every role.",
    ["Safe enemy"] = "Marks enemies a group tank holds safely: glow, arrows, larger nameplate. Not for tanks.",
    ["Arrow size"] = "Scales the arrows from half to double size.",
    ["Distance"] = "Gap between bar and arrows. Negative values overlap the bar.",
    ["Y offset"] = "Moves the arrows down or up.",
    ["Left arrow"] = "Moves the left arrow sideways. Use it when another addon's icon covers it.",
    ["Right arrow"] = "Moves the right arrow sideways. Use it when a level badge or icon covers it.",
    ["Show threat list"] = "Lists everyone's threat on your target. Drag the header to move it.",
    ["Enable ManaGo"] = "Shows mana bubbles for your group's healers.",
    ["Lock position"] = "Stops moving and resizing the list.",
    ["Show in"] = "Where the list appears. It always shows while this window is open.",
    ["Mode"] = "Sorted re-orders rows live. Interactive: click a row to target; the order freezes in combat.",
    ["Visibility"] = "Shows the list always, only in combat, or never.",
    ["Test mode"] = "Fills the list with demo rows. Ends when combat starts.",
    ["Appearance…"] = "Opens the list's look: style, size, colors and icons.",
}

-- Hover help for any control: a title and one tip line. note (optional): function returning an extra line while the
-- control is unavailable, else nil. Shared with ManaGoOptions.lua and ThreatList.lua.
function ns.AddTooltip(widget, title, tip, note)
    if not (widget and tip) then return end
    widget:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L[title] or title, 1, 0.82, 0.2)
        GameTooltip:AddLine(L[tip] or tip, 0.9, 0.9, 0.9, true)
        local extra = note and note()
        if extra then GameTooltip:AddLine(L[extra] or extra, 1, 0.5, 0.3, true) end
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function addTooltip(widget, text, note)
    ns.AddTooltip(widget, text, TIPS[text], note)
end

local function onLayoutChanged()
    ns.ApplyLayout()
    if ns.RefreshOptions then ns.RefreshOptions() end
end

-- key: a top-level setting, or { "subTable", "name" } for a nested one (threatList).
local function slot(key)
    if type(key) == "table" then return TrisThreatDB[key[1]], key[2] end
    return TrisThreatDB, key
end

-- key: a db key, { "subTable", "name" }, or { get = function(db), set = function(db, value) } for a value that is not
-- stored as one key.
local function read(key)
    if type(key) == "table" and key.get then return key.get(TrisThreatDB) end
    local t, k = slot(key)
    return t[k]
end
local function write(key, value)
    if type(key) == "table" and key.set then return key.set(TrisThreatDB, value) end
    local t, k = slot(key)
    t[k] = value
end

local function checkbox(parent, text, x, y, key, after)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", parent, "TOPLEFT", x - 2, y)
    check:SetSize(24, 24)
    check.label = label(parent, text)
    check.label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    check:SetHitRectInsets(0, -(check.label:GetStringWidth() + 4), 0, 0)
    addTooltip(check, text)
    check:SetScript("OnClick", function(self)
        write(key, self:GetChecked() and true or false)
        onLayoutChanged()
        if after then after() end
    end)
    controls[#controls + 1] = function() check:SetChecked(read(key) == true) end
    return check
end

-- One row: label left, slider right, value at the end. `after` runs on every change.
local function compactSlider(parent, text, x, y, key, low, high, step, suffix, after)
    local fs = label(parent, text, "GameFontHighlightSmall") -- white like the other labels
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 2, y)
    local valueText = label(parent, "", "GameFontNormalSmall")
    valueText:SetPoint("TOPRIGHT", parent, "TOPLEFT", x + COLW - 2, y)
    local s = CreateFrame("Slider", nil, parent, "OptionsSliderTemplate")
    s:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 74, y - 2)
    s:SetSize(COLW - 74 - 48, 16)
    s:SetMinMaxValues(low, high)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    if s.Low then s.Low:SetText("") end
    if s.High then s.High:SetText("") end
    local loading = false
    s:SetScript("OnValueChanged", function(_, value)
        if loading then return end
        value = math.floor(value / step + 0.5) * step
        local t, k = slot(key)
        t[k] = value
        valueText:SetText(("%g"):format(value) .. suffix)
        ns.ApplyLayout()
        if after then after() end
    end)
    controls[#controls + 1] = function()
        local t, k = slot(key)
        loading = true
        s:SetValue(t[k])
        valueText:SetText(("%g"):format(t[k]) .. suffix)
        loading = false
    end
    s.title = fs -- dimmed together with the slider when it is disabled
    addTooltip(s, text)
    addTooltip(fs, text)
    return s
end

-- Dropdowns that fold two stored flags into one choice (the saved keys stay the same).
-- Show: showSolo / showInGroup. "never" (both off, only from an old save) is displayed but not offered.
function ns.ShowChoice(db)
    if db.showSolo and db.showInGroup then return "always" end
    if db.showSolo then return "solo" end
    if db.showInGroup then return "group" end
    return "never"
end
function ns.SetShowChoice(db, value)
    db.showSolo = value == "always" or value == "solo"
    db.showInGroup = value == "always" or value == "group"
end
-- Color: colorText / colorBackground.
function ns.ColorChoice(db)
    if db.colorText and db.colorBackground then return "both" end
    if db.colorText then return "number" end
    if db.colorBackground then return "background" end
    return "off"
end
function ns.SetColorChoice(db, value)
    db.colorText = value == "number" or value == "both"
    db.colorBackground = value == "background" or value == "both"
end
local SHOW_KEY = { get = ns.ShowChoice, set = ns.SetShowChoice }
local COLOR_KEY = { get = ns.ColorChoice, set = ns.SetColorChoice }

-- key: as for checkbox (a db key, a nested { "subTable", "name" }, or { get, set } for a choice that spans several keys).
-- A choice with hidden = true is shown as the current text but not offered in the menu.
-- after: runs after every change. labelW: room for the label (default 64), for longer labels.
local function dropdown(parent, text, x, y, key, choices, note, after, labelW)
    labelW = labelW or 64
    local fs = label(parent, text)
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 2, y - 6)
    local dd = CreateFrame("Frame", nil, parent, "UIDropDownMenuTemplate")
    dd:SetPoint("TOPLEFT", parent, "TOPLEFT", x + labelW, y + 2)
    UIDropDownMenu_SetWidth(dd, COLW - 42 - labelW)
    local function get() return read(key) end
    local function set(value) write(key, value) end
    local function textOf(value)
        for _, choice in ipairs(choices) do if choice.value == value then return L[choice.text] or choice.text end end
        return ""
    end
    UIDropDownMenu_Initialize(dd, function()
        for _, choice in ipairs(choices) do
            if not choice.hidden then
                local info = UIDropDownMenu_CreateInfo()
                info.text = L[choice.text] or choice.text
                info.checked = get() == choice.value
                info.func = function()
                    set(choice.value)
                    UIDropDownMenu_SetText(dd, textOf(choice.value))
                    onLayoutChanged()
                    if after then after() end
                end
                UIDropDownMenu_AddButton(info)
            end
        end
    end)
    controls[#controls + 1] = function() UIDropDownMenu_SetText(dd, textOf(get())) end
    dd.title = fs -- dimmed together with the dropdown when it is disabled
    addTooltip(dd, text, note)
    if dd.Button then addTooltip(dd.Button, text, note) end
    return dd
end

----------------------------------------------------------------------------------------------------
-- Mock nameplate: built from the same atlases, fonts and anchors as Blizzard's Forever nameplate
-- (Blizzard_NamePlates: UpdateAnchors, Camelot level badge), and the threat element is placed on it by the
-- exact code that places it in the world.
----------------------------------------------------------------------------------------------------

local mock

local function mockIcon(parent, size, texture)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(size, size)
    t:SetTexture(texture)
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return t
end

-- Blizzard's layout pass for the mock (mirrors NamePlateUnitFrameMixin:UpdateAnchors for "name above bar").
local function layoutMock()
    local uf, bar = mock.uf, mock.bar
    bar:ClearAllPoints()
    bar:SetPoint("CENTER", uf, "CENTER", -16, -8)
    bar:SetSize(190, 20)
    uf.name:ClearAllPoints()
    uf.name:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 2)
    uf.name:SetPoint("RIGHT", uf.PlayerLevelDiffFrame, "RIGHT", 0, 0)
    uf.RaidTargetFrame:ClearAllPoints()
    uf.RaidTargetFrame:SetPoint("RIGHT", bar, "LEFT", 0, 0)
    uf.AurasFrame.CrowdControlListFrame:ClearAllPoints()
    uf.AurasFrame.CrowdControlListFrame:SetPoint("LEFT", uf.PlayerLevelDiffFrame, "RIGHT", 5, 0)
    uf.AurasFrame.LossOfControlFrame:ClearAllPoints()
    uf.AurasFrame.LossOfControlFrame:SetPoint("LEFT", uf.PlayerLevelDiffFrame, "RIGHT", 5, 0)
    bar.LeftText:ClearAllPoints()
    bar.LeftText:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    ns.RoomWasReset(uf)
end

local function buildMock(parent, y)
    local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    panel:SetPoint("TOPLEFT", parent, "TOPLEFT", COL1, y)
    panel:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -COL1, y)
    panel:SetHeight(150)
    panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    panel:SetBackdropColor(0.16, 0.17, 0.13, 1)
    panel:SetBackdropBorderColor(0.35, 0.29, 0.18, 0.9)
    panel:SetClipsChildren(true)

    local uf = CreateFrame("Frame", nil, panel)
    uf:SetAllPoints()
    local bar = CreateFrame("StatusBar", nil, uf)
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(100)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    ns.SetArt(bar:GetStatusBarTexture(), "UI-HUD-CoolDownManager-Bar", "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill", 1, 1, 1, 1)
    bar.bgTexture = bar:CreateTexture(nil, "BACKGROUND")
    ns.SetArt(bar.bgTexture, "UI-HUD-CoolDownManager-Bar-BG", "Interface\\Buttons\\WHITE8X8", 0, 0, 0, 0.85)
    bar.bgTexture:SetPoint("TOPLEFT", bar, "TOPLEFT", -2, 3)
    bar.bgTexture:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 6, -6)
    bar.LeftText = bar:CreateFontString(nil, "OVERLAY")
    ns.SetNameplateFont(bar.LeftText, "SystemFont_NamePlate_Outlined", 9)
    bar.LeftText:SetText("100%")
    bar.RightText = bar:CreateFontString(nil, "OVERLAY")
    ns.SetNameplateFont(bar.RightText, "SystemFont_NamePlate_Outlined", 9)
    bar.RightText:SetText("1,092")
    bar.RightText:SetPoint("RIGHT", bar.LeftText, "LEFT", -2, 0)
    pcall(bar.LeftText.SetTextHeight, bar.LeftText, 14)
    pcall(bar.RightText.SetTextHeight, bar.RightText, 14)
    uf.HealthBarsContainer = { healthBar = bar }

    uf.name = uf:CreateFontString(nil, "OVERLAY")
    ns.SetNameplateFont(uf.name, "SystemFont_NamePlate_Outlined", 9)
    pcall(uf.name.SetTextHeight, uf.name, 14)
    uf.name:SetJustifyH("CENTER")
    uf.name:SetText("Blackrock Outrunner")

    local level = CreateFrame("Frame", nil, uf)
    level:SetPoint("TOPLEFT", bar, "TOPRIGHT", 5, 3)
    level:SetPoint("BOTTOMLEFT", bar, "BOTTOMRIGHT", 5, -2)
    level:SetWidth(28)
    level.icon = level:CreateTexture(nil, "BACKGROUND")
    level.icon:SetAllPoints()
    ns.SetArt(level.icon, "ui-hud-nameplates-levelindicator", "Interface\\AddOns\\TrisThreat\\Assets\\Tab_Fill.tga")
    level.text = level:CreateFontString(nil, "OVERLAY")
    ns.SetNameplateFont(level.text, "SystemFont_NamePlateLevel", 10)
    level.text:SetPoint("CENTER", 0, 0.5)
    level.text:SetText("22")
    level.text:SetTextColor(1, 0.82, 0)
    uf.PlayerLevelDiffFrame = level

    uf.RaidTargetFrame = CreateFrame("Frame", nil, uf)
    uf.RaidTargetFrame:SetSize(22, 22)
    local elite = uf.RaidTargetFrame:CreateTexture(nil, "ARTWORK")
    elite:SetSize(20, 20)
    elite:SetPoint("RIGHT", uf.RaidTargetFrame, "LEFT", 0, 0)
    ns.SetArt(elite, "nameplates-icon-elite-gold", "Interface\\Buttons\\WHITE8X8", 0, 0, 0, 0)

    uf.AurasFrame = { CrowdControlListFrame = CreateFrame("Frame", nil, uf), LossOfControlFrame = CreateFrame("Frame", nil, uf) }
    uf.AurasFrame.CrowdControlListFrame:SetSize(20, 20)
    mockIcon(uf.AurasFrame.CrowdControlListFrame, 20, "Interface\\Icons\\Spell_Nature_Polymorph"):SetPoint("LEFT")
    uf.AurasFrame.LossOfControlFrame:SetSize(1, 1)
    local debuffs = CreateFrame("Frame", nil, uf)
    debuffs:SetSize(44, 20)
    debuffs:SetPoint("BOTTOM", uf.name, "TOP", 0, 4)
    mockIcon(debuffs, 20, "Interface\\Icons\\Spell_Holy_SealOfMight"):SetPoint("LEFT")
    mockIcon(debuffs, 20, "Interface\\Icons\\Spell_Fire_Immolation"):SetPoint("RIGHT")

    mock = { panel = panel, uf = uf, bar = bar, element = ns.CreateElement() }
    mock.parts = { uf = uf, bar = bar, level = level, mock = true }
    mock.element.parts = mock.parts -- the aggro glow of the mock element wraps the mock plate

    -- Drag the element anywhere in the preview. While the mouse is down, every snap spot is outlined; dropping on
    -- one picks that mode and side, dropping anywhere else places the element freely (what you see is what you get).
    local dragger = CreateFrame("Frame")
    local el = mock.element
    el:EnableMouse(true)
    el:RegisterForDrag("LeftButton")
    mock.caption = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    mock.caption:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -6)
    mock.caption:Hide()
    mock.zones = {}
    -- Every snap spot is one small dot (no overlapping areas); only the spot under the cursor shows its result as
    -- an outline. At the start of a drag the dots flash once so they read as places to drop on.
    for i, z in ipairs(ns.MOCK_ZONES) do
        local f = CreateFrame("Frame", nil, panel)
        f:SetFrameLevel(panel:GetFrameLevel() + 20)
        f.tex = f:CreateTexture(nil, "OVERLAY")
        f.tex:SetAllPoints()
        f.tex:SetTexture("Interface\\Buttons\\WHITE8X8")
        local mask = f:CreateMaskTexture()
        mask:SetAllPoints(f.tex)
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        f.tex:AddMaskTexture(mask)
        f.zone = z
        f:Hide()
        mock.zones[i] = f
    end
    mock.ghost = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    mock.ghost:SetFrameLevel(panel:GetFrameLevel() + 19)
    mock.ghost:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    mock.ghost:SetBackdropColor(1, 0.82, 0.2, 0.18)
    mock.ghost:SetBackdropBorderColor(1, 0.82, 0.2, 1)
    mock.ghost:Hide()

    local function paintZones(active)
        mock.activeZone = active
        for _, f in ipairs(mock.zones) do
            f:SetSize(9, 9)
            f.tex:SetVertexColor(0.6, 0.85, 1, 0.75)
            if mock.flashing then
                f:SetSize(17, 17)
                f.tex:SetVertexColor(1, 0.95, 0.6, 1)
            elseif f == active then
                f:SetSize(13, 13)
                f.tex:SetVertexColor(1, 0.82, 0.2, 1)
            end
        end
        if active and not mock.flashing then
            local l, b, r, t = active.rect[1], active.rect[2], active.rect[3], active.rect[4]
            mock.ghost:ClearAllPoints()
            mock.ghost:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", l, b)
            mock.ghost:SetSize(r - l, t - b)
            mock.ghost:Show()
        else
            mock.ghost:Hide()
        end
    end
    local function showZones()
        local fresh = not mock.zonesShown
        mock.zonesShown = true
        for _, f in ipairs(mock.zones) do
            local l, b, r, t = ns.MockZoneRect(f.zone)
            f.rect = { l, b, r, t }
            local sl, sb, sr, st = ns.MockZoneSnapRect(f.zone)
            f.snapRect = { sl, sb, sr, st }
            f:ClearAllPoints()
            f:SetPoint("CENTER", panel, "BOTTOMLEFT", (sl + sr) / 2, (sb + st) / 2)
            f:Show()
        end
        if fresh then
            mock.flashing = true
            C_Timer.After(0.35, function()
                mock.flashing = false
                if mock.zonesShown then paintZones(mock.activeZone) end
            end)
        end
        paintZones(nil)
    end
    local function hideZones()
        mock.zonesShown, mock.flashing = false, false
        for _, f in ipairs(mock.zones) do f:Hide() end
        mock.ghost:Hide()
        mock.caption:Hide()
    end
    el:SetScript("OnMouseDown", showZones)
    el:SetScript("OnMouseUp", hideZones)

    el:SetScript("OnDragStart", function()
        local db = TrisThreatDB
        showZones()
        dragger:SetScript("OnUpdate", function()
            local cx, cy = GetCursorPosition()
            local es = panel:GetEffectiveScale()
            local px, py = cx / es - (panel:GetLeft() or 0), cy / es - (panel:GetBottom() or 0)
            local rects = {}
            for i, f in ipairs(mock.zones) do rects[i] = f.snapRect end
            local index = ns.PickMockZone(px, py, rects)
            local active = index and mock.zones[index]
            paintZones(active)
            local mode, side, nx, ny, scale = "floating", db.side, db.offsetX, db.offsetY, db.scale
            if active then
                local z = active.zone
                mode, side = z.mode, z.side or db.side
                mock.caption:SetText(L[z.text] or z.text)
            else
                nx, ny = ns.MockFreeOffsets(px, py, db.scale)
                mock.caption:SetText(L["Free position"])
            end
            mock.caption:Show()
            if mode ~= db.mode or side ~= db.side or nx ~= db.offsetX or ny ~= db.offsetY or scale ~= db.scale then
                db.mode, db.side, db.offsetX, db.offsetY, db.scale = mode, side, nx, ny, scale
                ns.ApplyLayout()
                ns.RefreshMock()
            end
        end)
    end)
    el:SetScript("OnDragStop", function()
        dragger:SetScript("OnUpdate", nil)
        hideZones()
        if ns.RefreshOptions then ns.RefreshOptions() end -- the Mode dropdown follows the drop
    end)
    mock.dragger = dragger -- the smoke test drives the drag through these
    ns.mock = mock
end

-- Shows the safe-target halo in the preview and briefly on the real target.
-- The preview shows each indicator for as long as its checkbox is on (RefreshMock); toggling one also flashes the real target.
ns.glowKind = "safe"
function ns.FlashGlow(_, mockOnly)
    if not mock then return end
    ns.RefreshMock()
    if ns.TestSafeGlow and not mockOnly and (TrisThreatDB.safeGlow or TrisThreatDB.arrows or TrisThreatDB.scaleUp) then ns.TestSafeGlow() end
end

function ns.RefreshMock()
    if not mock then return end
    local db = TrisThreatDB
    layoutMock()
    local color = ns.ColorForPercent(ns.previewPercent, ns.GetRole(), ns.previewOffTank)
    local barColor = db.colorBar and color or { 0.78, 0.12, 0.12 }
    mock.bar:SetStatusBarColor(barColor[1], barColor[2], barColor[3])
    ns.Arrange(mock.element, mock.parts)
    ns.PaintElement(mock.element, color, ns.previewPercent .. "%", ns.previewPercent, true, 0, 100)
    if mock.percentText then mock.percentText:SetText(ns.previewPercent .. "%") end
    -- The preview shows the open group's marks: your target's arrows, or the safe enemy's glow and arrows.
    local kind = ns.PreviewGroup and ns.PreviewGroup() or "safe"
    -- With a Scale indicator open, the preview plate is drawn at that size (the whole plate grows around its center).
    local open = ns.OpenIndicator and ns.OpenIndicator()
    local size = open == "target/scale" and db.targetScale or open == "safe/scale" and db.scaleMax or 1
    mock.uf:SetScale(type(size) == "number" and size or 1)
    if kind ~= "target" and db.safeGlow then
        ns.ShowBroadGlow(mock, "safeGlow", ns.GetSafeGlowColor(), mock.parts)
    else
        ns.HideBroadGlow(mock, "safeGlow")
    end
    if (kind == "target" and db.targetArrows) or (kind ~= "target" and db.arrows) then
        ns.ShowArrows(mock, "safeArrows", mock.parts, kind)
    else
        ns.HideArrows(mock, "safeArrows")
    end
end

local ROLE_TEXT = { tank = "Tank", damage = "Damage dealer", healer = "Healer" }

local function setEnabled(control, enabled)
    if control.SetEnabled then control:SetEnabled(enabled) end
    control:SetAlpha(enabled and 1 or 0.4)
    if control.title then control.title:SetAlpha(enabled and 1 or 0.4) end
end

local function build()
    frame = CreateFrame("Frame", "TrisThreatOptions", UIParent, "BackdropTemplate")
    stylePanel(frame, 0.035, 0.04, 0.05)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetScale(math.min(1, (UIParent:GetHeight() - 40) / HEIGHT, (UIParent:GetWidth() - 40) / WIDTH))
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    -- Raises above other addon windows (WoWraVox ...) when clicked, and drops behind them when they are.
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:Hide()
    table.insert(UISpecialFrames, "TrisThreatOptions")

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(40)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() frame:StartMoving() end)
    header:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
    local icon = header:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("LEFT", 12, 0)
    icon:SetTexture("Interface\\AddOns\\TrisThreat\\Assets\\TrisThreatIcon.tga")
    local title = label(header, "TrisThreat", "GameFontNormalLarge")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    -- Current mode right next to the title, so every review screenshot shows it.
    local modeText = label(header, "", "GameFontHighlightLarge")
    modeText:SetPoint("LEFT", title, "RIGHT", 12, 0)
    modeText:SetTextColor(0.55, 0.85, 1)
    ns.OnModeChanged = function(text) modeText:SetText("· " .. text) end
    local close = CreateFrame("Button", nil, header, "UIPanelCloseButton")
    close:SetPoint("RIGHT", -2, 0)
    close:SetScript("OnClick", function() frame:Hide() end)

    buildMock(frame, -44)

    -- Preview row (own row, below the mock)
    local y = -202
    local previewLabel = label(frame, "Preview threat")
    previewLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", COL1 + 2, y)
    local previewSlider = CreateFrame("Slider", nil, frame, "OptionsSliderTemplate")
    previewSlider:SetPoint("TOPLEFT", frame, "TOPLEFT", COL1 + 130, y + 1)
    previewSlider:SetSize(300, 16)
    previewSlider:SetMinMaxValues(0, 100)
    previewSlider:SetValueStep(1)
    previewSlider:SetObeyStepOnDrag(true)
    previewSlider:SetValue(ns.previewPercent)
    if previewSlider.Low then previewSlider.Low:SetText("") end
    if previewSlider.High then previewSlider.High:SetText("") end
    addTooltip(previewSlider, "Preview threat")
    previewSlider:SetScript("OnValueChanged", function(_, value)
        ns.previewPercent = math.floor(value + 0.5)
        ns.RefreshMock()
        ns.ShowPreview()
    end)
    mock.percentText = label(frame, "", "GameFontNormal")
    mock.percentText:SetPoint("LEFT", previewSlider, "RIGHT", 10, 0)
    local off = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    off:SetSize(24, 24)
    off:SetPoint("TOPLEFT", frame, "TOPLEFT", COL2 + 176, y + 5)
    local offLabel = label(frame, "Off-tank")
    offLabel:SetPoint("LEFT", off, "RIGHT", 2, 0)
    addTooltip(off, "Off-tank")
    off:SetScript("OnClick", function(self)
        ns.previewOffTank = self:GetChecked() and true or false
        ns.RefreshMock()
        ns.ShowPreview()
    end)

    -- Accordion under the preview: a header bar with +/-, the content below it. One section is open at a time (or none);
    -- opening one closes the other, and the content slides open and shut. Every time the window opens, Threat Bar is open.
    local sections, SLIDE = {}, 14 -- SLIDE: how fast the height catches up (1/s)
    local openKey = "threatBar"
    TrisThreatDB.openSection = nil -- no longer saved
    ns.OpenSection = function() return openKey end
    ns.optionSections = sections
    -- The nameplate preview belongs to the Threat Bar section and shows only while it is open.
    local function hasNameplatePreview()
        return openKey == "threatBar"
    end
    ns.nameplatePreviewWanted = function() return frame:IsShown() and hasNameplatePreview() end
    local previewParts = { mock.panel, previewLabel, previewSlider, mock.percentText }
    -- The off-tank color exists for tanks only, so its checkbox shows only while the effective role is tank.
    ns.offTankCheck = off
    ns.UpdateOffTankCheck = function()
        local shown = hasNameplatePreview() and ns.GetRole() == "tank"
        off:SetShown(shown)
        offLabel:SetShown(shown)
    end
    local driver = CreateFrame("Frame", nil, frame)
    local function relayout()
        local showPreview = hasNameplatePreview()
        local y, rest = -46, 56
        if showPreview then y, rest = -236, 246 end
        for _, part in ipairs(previewParts) do part:SetShown(showPreview) end
        ns.UpdateOffTankCheck()
        for _, sec in ipairs(sections) do
            sec.header:ClearAllPoints()
            sec.header:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, y)
            y = y - 26
            local visible = sec.shown > 0.5
            sec.box:SetShown(visible)
            if visible then
                sec.box:SetHeight(sec.shown)
                sec.box:ClearAllPoints()
                sec.box:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, y)
                y = y - sec.shown
            end
            sec.arrow:SetText(sec.key == openKey and "-" or "+")
            y = y - 4
            rest = rest + 30 + (sec.key == openKey and sec.height or 0)
        end
        frame:SetHeight(10 - y)
        -- The scale follows the final height, so it does not wobble while a section slides.
        frame:SetScale(math.min(1, (UIParent:GetHeight() - 40) / rest, (UIParent:GetWidth() - 40) / WIDTH))
    end
    local function slide(elapsed)
        local moving = false
        for _, sec in ipairs(sections) do
            local target = sec.key == openKey and sec.height or 0
            local diff = target - sec.shown
            if math.abs(diff) < 0.5 then sec.shown = target
            else sec.shown = sec.shown + diff * math.min(1, elapsed * SLIDE); moving = true end
        end
        relayout()
        if not moving then driver:SetScript("OnUpdate", nil) end
    end
    -- toggle (optional): { key = <db key as for checkbox>, tip = <TIPS key>, after = function } puts the feature's on/off
    -- checkbox at the right end of the header, usable while the section is collapsed. A feature that is off greys the title.
    local function section(key, title, height, toggle)
        local header = CreateFrame("Button", nil, frame)
        header:SetSize(WIDTH - 24, 24)
        local bg = header:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.35, 0.29, 0.18, 0.25)
        header:SetScript("OnEnter", function() bg:SetColorTexture(0.35, 0.29, 0.18, 0.5) end)
        header:SetScript("OnLeave", function() bg:SetColorTexture(0.35, 0.29, 0.18, 0.25) end)
        local arrow = label(header, "", "GameFontNormal")
        arrow:SetPoint("LEFT", 9, 0)
        local titleText = label(header, title, "GameFontNormal")
        titleText:SetPoint("LEFT", 26, 0)
        local box = CreateFrame("Frame", nil, frame)
        box:SetSize(WIDTH, height)
        box:SetClipsChildren(true) -- the content is cut off at the sliding edge
        local sec = { key = key, header = header, box = box, arrow = arrow, height = height,
            shown = key == openKey and height or 0 }
        -- Content is built after the box exists, so its height is whatever the content needs.
        sec.setHeight = function(h)
            sec.height = h
            box:SetHeight(h)
            if key == openKey then sec.shown = h end
        end
        if toggle then
            -- A child button takes its own clicks, so using it does not open or close the section.
            local check = CreateFrame("CheckButton", nil, header, "UICheckButtonTemplate")
            check:SetSize(22, 22)
            check:SetPoint("RIGHT", header, "RIGHT", -8, 0)
            addTooltip(check, toggle.tip)
            check:SetScript("OnClick", function(self)
                write(toggle.key, self:GetChecked() and true or false)
                toggle.after()
            end)
            controls[#controls + 1] = function()
                local on = read(toggle.key) == true
                check:SetChecked(on)
                if on then titleText:SetTextColor(1, 0.82, 0) else titleText:SetTextColor(0.5, 0.5, 0.5) end
            end
            sec.toggle, sec.titleText = check, titleText
        end
        header:SetScript("OnClick", function()
            openKey = openKey ~= key and key or false
            if hasNameplatePreview() then ns.ShowPreview() else ns.HidePreview() end
            driver:SetScript("OnUpdate", function(_, elapsed) slide(elapsed) end)
        end)
        sections[#sections + 1] = sec
        return box, sec
    end

    -- Threat Bar: everything about the bar on the nameplates, in four groups. y runs down from the box top.
    local bar, barSection = section("threatBar", "Threat Bar", 0, { key = "enabled", tip = "Show threat bar", after = onLayoutChanged })
    local function heading(text, y)
        local fs = label(bar, text, "GameFontNormalSmall")
        fs:SetTextColor(1, 0.82, 0.2)
        fs:SetPoint("TOPLEFT", bar, "TOPLEFT", COL1 + 2, y)
        local rule = bar:CreateTexture(nil, "ARTWORK")
        rule:SetColorTexture(0.35, 0.29, 0.18, 0.7)
        rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", bar, "TOPLEFT", COL1, y - 14)
        rule:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -COL1, y - 14)
        return y - 20
    end
    local drag = label(bar, "Drag the element in the preview. Dots mark snap spots; anywhere else places it freely.", "GameFontNormalSmall")
    drag:SetPoint("TOPLEFT", bar, "TOPLEFT", COL1 + 2, -4)
    drag:SetWidth(WIDTH - 2 * COL1)
    drag:SetJustifyH("LEFT")

    local y = heading("Visibility", -36)
    dropdown(bar, "Show", COL1, y, SHOW_KEY, {
        { value = "always", text = "Always" }, { value = "solo", text = "Solo only" },
        { value = "group", text = "Group only" }, { value = "never", text = "Never", hidden = true },
    })
    checkbox(bar, "Hide on trivial mobs", COL2, y - 1, "hideTrivial")
    y = heading("Look", y - 38)
    local lookTop = y
    checkbox(bar, "Auto adjust elements", COL1, y, "makeRoom")
    y = y - 26
    dropdown(bar, "Color", COL1, y, COLOR_KEY, {
        { value = "number", text = "Number" }, { value = "background", text = "Background" },
        { value = "both", text = "Both" }, { value = "off", text = "Off" },
    })
    y = y - 32
    checkbox(bar, "Color the health bar", COL1, y, "colorBar")
    y = y - 26
    checkbox(bar, "Number on the strip", COL1, y, "stripText")
    y = y - 26
    local legend = label(bar, "Green at 0 % threat, red at 100 %. A tank holding the enemy sees its lead: green when large, red when small.", "GameFontNormalSmall")
    legend:SetPoint("TOPLEFT", bar, "TOPLEFT", COL2 + 2, lookTop)
    legend:SetWidth(COLW)
    legend:SetJustifyH("LEFT")
    local size = compactSlider(bar, "Size", COL2, lookTop - 62, "scale", 0.5, 2, 0.1, "", ns.RefreshMock)
    floatingOnly[#floatingOnly + 1] = size
    local reset = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    reset:SetSize(140, 22)
    reset:SetPoint("TOPLEFT", bar, "TOPLEFT", COL2, lookTop - 88)
    reset:SetText(L["Reset position"])
    addTooltip(reset, "Reset position")
    reset:SetScript("OnClick", function()
        TrisThreatDB.offsetX, TrisThreatDB.offsetY, TrisThreatDB.scale = 0, 0, 1
        onLayoutChanged()
    end)
    floatingOnly[#floatingOnly + 1] = reset

    y = heading("Role", y - 6)
    dropdown(bar, "Role", COL1, y, "role", {
        { value = "auto", text = "Automatic" }, { value = "tank", text = "Tank" },
        { value = "damage", text = "Damage dealer" }, { value = "healer", text = "Healer" },
    })
    ns.barsDropdown = dropdown(bar, "Bars", COL2, y, "threatScale", {
        { value = "absolute", text = "Absolute" }, { value = "relative", text = "Relative" },
    }, function() if ns.GetRole() ~= "tank" then return "Only used while your role is Tank." end end)
    y = y - 34
    ns.detectedText = label(bar, "", "GameFontNormalSmall")
    ns.detectedText:SetPoint("TOPLEFT", bar, "TOPLEFT", COL1 + 2, y)
    ns.detectedText:SetWidth(WIDTH - 2 * COL1)
    ns.detectedText:SetJustifyH("LEFT")

    -- Indicators: two groups ("My target", "Safe enemy"), nested accordions. A group is a header bar with +/- and its
    -- on/off switch; open, it lists its indicators the same way (Glow, Arrows, Scale), and an open indicator shows its
    -- settings. One group is open at a time, and one indicator per group; the section's height follows.
    y = heading("Indicators", y - 24)
    local indicatorsTop, ROW, INDENT = y, 26, 16
    local groups, openGroup, indicatorsReady = {}, nil, false
    ns.optionIndicators = groups
    ns.OpenIndicator = function()
        local g = openGroup and groups[openGroup]
        return g and (g.openLeaf and openGroup .. "/" .. g.openLeaf or openGroup) or nil
    end
    -- The preview nameplate shows the open group's marks (the safe enemy's while none is open).
    ns.PreviewGroup = function() return openGroup or "safe" end
    local function layoutIndicators()
        local at = indicatorsTop
        for _, key in ipairs(groups) do
            local g = groups[key]
            local open = openGroup == key
            g.header:ClearAllPoints()
            g.header:SetPoint("TOPLEFT", bar, "TOPLEFT", COL1, at)
            g.header.arrow:SetText(open and "-" or "+")
            at = at - ROW
            for _, leaf in ipairs(g.leaves) do
                local leafOpen = open and g.openLeaf == leaf.key
                leaf.header:SetShown(open)
                leaf.sub:SetShown(leafOpen)
                if open then
                    leaf.header:ClearAllPoints()
                    leaf.header:SetPoint("TOPLEFT", bar, "TOPLEFT", COL1 + INDENT, at)
                    leaf.header.arrow:SetText(leafOpen and "-" or "+")
                    at = at - ROW
                    if leafOpen then
                        leaf.sub:ClearAllPoints()
                        leaf.sub:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, at)
                        at = at - leaf.subHeight
                    end
                end
            end
        end
        barSection.setHeight(-at + 12)
        if indicatorsReady then relayout() end
    end
    -- One accordion header: +/- and title left, the db key's checkbox right (usable while collapsed). A switched-off
    -- entry greys its title. after runs when the checkbox changes; onClick opens or closes the entry.
    local function accHeader(title, indent, dbKey, after, onClick)
        local h = CreateFrame("Button", nil, bar)
        h:SetSize(WIDTH - 2 * COL1 - indent, ROW - 2)
        local bg = h:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.35, 0.29, 0.18, 0.25)
        h:SetScript("OnEnter", function() bg:SetColorTexture(0.35, 0.29, 0.18, 0.5) end)
        h:SetScript("OnLeave", function() bg:SetColorTexture(0.35, 0.29, 0.18, 0.25) end)
        h.arrow = label(h, "+", "GameFontNormal")
        h.arrow:SetPoint("LEFT", 9, 0)
        h.caption = label(h, title, "GameFontNormal")
        h.caption:SetPoint("LEFT", 26, 0)
        h.check = CreateFrame("CheckButton", nil, h, "UICheckButtonTemplate")
        h.check:SetSize(22, 22)
        h.check:SetPoint("RIGHT", h, "RIGHT", -8, 0)
        addTooltip(h.check, title)
        h.check:SetScript("OnClick", function(self)
            write(dbKey, self:GetChecked() and true or false)
            onLayoutChanged()
            if after then after() end
        end)
        controls[#controls + 1] = function()
            local on = read(dbKey) == true
            h.check:SetChecked(on)
            if on then h.caption:SetTextColor(1, 0.82, 0) else h.caption:SetTextColor(0.5, 0.5, 0.5) end
        end
        h:SetScript("OnClick", onClick)
        return h
    end
    -- Level 1: a group with its master switch (db key). Level 2: an indicator of that group with its own switch;
    -- build(sub) fills its settings, subHeight is their height.
    local function group(key, title, dbKey, after)
        local g = { key = key, leaves = {} }
        g.header = accHeader(title, 0, dbKey, after, function()
            openGroup = openGroup ~= key and key or nil
            ns.RefreshMock()
            layoutIndicators()
        end)
        groups[key] = g
        groups[#groups + 1] = key
        return g
    end
    local function indicator(g, key, title, dbKey, subHeight, after, build)
        local leaf = { key = key, subHeight = subHeight }
        leaf.header = accHeader(title, INDENT, dbKey, after, function()
            g.openLeaf = g.openLeaf ~= key and key or nil
            ns.RefreshMock() -- the preview shows the open Scale indicator's size
            layoutIndicators()
        end)
        leaf.sub = CreateFrame("Frame", nil, bar)
        leaf.sub:SetSize(WIDTH, subHeight)
        build(leaf.sub)
        g.leaves[#g.leaves + 1] = leaf
        return leaf
    end
    -- A color swatch button that opens the color picker; get() returns { r, g, b }, set(r, g, b) stores it.
    local function colorButton(parent, caption, x, y, tip, get, set)
        local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        button:SetSize(104, 22)
        button:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 2, y - 1)
        button:SetText("")
        button.caption = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        button.caption:SetPoint("CENTER", button, "CENTER", 4, 0)
        button.caption:SetText(L[caption])
        button.swatch = button:CreateTexture(nil, "OVERLAY")
        button.swatch:SetTexture("Interface\\Buttons\\WHITE8X8")
        button.swatch:SetSize(12, 12)
        button.swatch:SetPoint("LEFT", button, "LEFT", 5, 0)
        addTooltip(button, tip)
        button:SetScript("OnClick", function()
            local picker = ColorPickerFrame
            if not picker then return end
            local color = get()
            local previous = { color[1], color[2], color[3] }
            local function apply(r, g, b)
                set(r, g, b)
                button.swatch:SetVertexColor(r, g, b, 1)
                ns.RefreshAll()
                ns.RefreshMock()
            end
            local function restore(old)
                if old then apply(old.r or old[1], old.g or old[2], old.b or old[3]) end
            end
            if picker.SetupColorPickerAndShow then
                picker:SetupColorPickerAndShow({
                    r = previous[1], g = previous[2], b = previous[3], hasOpacity = false,
                    swatchFunc = function() local r, g, b = picker:GetColorRGB(); apply(r, g, b) end,
                    cancelFunc = restore,
                })
            else
                picker.func = function() apply(picker:GetColorRGB()) end
                picker.cancelFunc = restore
                picker.previousValues = { previous[1], previous[2], previous[3] }
                picker:SetColorRGB(previous[1], previous[2], previous[3])
                picker:Show()
            end
        end)
        controls[#controls + 1] = function()
            local color = get()
            button.swatch:SetVertexColor(color[1], color[2], color[3], 1)
        end
        return button
    end
    local function previewAfter() ns.FlashGlow(ns.glowKind, true) end

    -- Arrow settings of one group: kind "target" uses the targetArrow* keys, anything else the arrow* keys.
    local function arrowSettings(sub, kind, after)
        local p = kind == "target" and "targetArrow" or "arrow"
        colorButton(sub, "Arrow color", COL1, -2, "Arrow color", function() return ns.GetArrowColor(kind) end,
            function(r, g, b) TrisThreatDB[p .. "Color"] = { r, g, b } end)
        compactSlider(sub, "Arrow size", COL2, -4, p .. "Scale", 0.5, 2, 0.1, "", after)
        compactSlider(sub, "Distance", COL1, -32, p .. "Gap", -10, 30, 1, " px", after)
        compactSlider(sub, "Y offset", COL2, -32, p .. "Y", -20, 20, 1, " px", after)
        compactSlider(sub, "Left arrow", COL1, -56, p .. "LeftX", -80, 30, 1, " px", after)
        compactSlider(sub, "Right arrow", COL2, -56, p .. "RightX", -30, 80, 1, " px", after)
    end
    -- Live on the real target: its own marks follow every change.
    local function targetAfter() ns.RefreshMock(); ns.RefreshSafe() end
    local function safeAfter() ns.FlashGlow("safe") end

    -- My target: arrows and a larger nameplate on whatever you have selected, for every role.
    local target = group("target", "My target", "targetMark", targetAfter)
    indicator(target, "arrows", "Arrows", "targetArrows", 82, targetAfter, function(sub)
        arrowSettings(sub, "target", function() previewAfter(); ns.RefreshSafe() end)
    end)
    indicator(target, "scale", "Scale", "targetScaleUp", 34, targetAfter, function(sub)
        compactSlider(sub, "Target size", COL1, -4, "targetScale", 1, 2, 0.1, "", targetAfter)
    end)

    -- Safe enemy: what marks the enemy a group tank holds safely (not for tanks).
    local safe = group("safe", "Safe enemy", "safeMark", safeAfter)
    -- Glow: a light on the bar's top edge, behind the bar. Reach and Length are px; X and Y move it.
    indicator(safe, "glow", "Glow", "safeGlow", 104, safeAfter, function(sub)
        colorButton(sub, "Glow color", COL1, -2, "Glow color", ns.GetSafeGlowColor,
            function(r, g, b) TrisThreatDB.safeGlowColor = { r, g, b } end)
        compactSlider(sub, "Strength", COL2, -4, "glowStrength", 10, 100, 5, " %", previewAfter)
        compactSlider(sub, "Reach", COL1, -32, "glowReach", 10, 80, 2, " px", previewAfter)
        compactSlider(sub, "Length", COL2, -32, "glowLength", -40, 40, 1, " px", previewAfter)
        compactSlider(sub, "X", COL1, -56, "glowX", -40, 40, 1, " px", previewAfter)
        compactSlider(sub, "Y", COL2, -56, "glowY", -40, 40, 1, " px", previewAfter)
        compactSlider(sub, "Softness", COL1, -80, "glowFeather", 5, 100, 5, " %", previewAfter)
    end)
    indicator(safe, "arrows", "Arrows", "arrows", 82, safeAfter, function(sub) arrowSettings(sub, "safe", previewAfter) end)
    -- Scale: the safe enemy's whole nameplate grows; the target flashes it while you drag.
    indicator(safe, "scale", "Scale", "scaleUp", 34, safeAfter, function(sub)
        compactSlider(sub, "Safe size", COL1, -4, "scaleMax", 1, 2, 0.1, "",
            function() ns.RefreshMock(); ns.RefreshSafe(); if ns.TestSafeGlow then ns.TestSafeGlow() end end)
    end)
    layoutIndicators()

    local general = section("general", "General", 34)
    -- The minimap flag lives in a sub-table and is stored inverted (hide), so this box is built by hand.
    local mini = CreateFrame("CheckButton", nil, general, "UICheckButtonTemplate")
    mini:SetPoint("TOPLEFT", general, "TOPLEFT", COL1 - 2, -6)
    mini:SetSize(24, 24)
    label(general, "Show minimap icon"):SetPoint("LEFT", mini, "RIGHT", 2, 0)
    addTooltip(mini, "Show minimap icon")
    mini:SetScript("OnClick", function(self)
        TrisThreatDB.minimap.hide = not self:GetChecked()
        if ns.ApplyMinimap then ns.ApplyMinimap() end
    end)
    frame.minimapShow = mini

    local manaBox = section("manaGo", "ManaGo", ns.ManaGoOptionsHeight, { key = { "manaGo", "enabled" }, tip = "Enable ManaGo",
        after = function() if ns.RefreshManaGo then ns.RefreshManaGo() end; if ns.RefreshOptions then ns.RefreshOptions() end end })
    local refreshManaGo = ns.BuildManaGoOptions(manaBox)
    manaBox:SetScript("OnShow", refreshManaGo)
    ns.RefreshManaGoOptions = function()
        if manaBox:IsVisible() then refreshManaGo() end
    end
    controls[#controls + 1] = ns.RefreshManaGoOptions

    -- Threat list: what decides when and how it appears. The look (style, size, colors ...) is in its own dialog.
    local listBox, listSection = section("threatList", "Threat list", 0, { key = { "threatList", "enabled" }, tip = "Show threat list",
        after = function() onLayoutChanged(); ns.RefreshThreatList() end })
    local ly = -6
    dropdown(listBox, "Show in", COL1, ly, { "threatList", "zone" }, {
        { value = "everywhere", text = "Everywhere" }, { value = "group", text = "Group only" },
        { value = "instance", text = "Dungeons and raids" },
    }, nil, ns.RefreshThreatList, 84)
    -- Mode and test mode live in ThreatList.lua (mode is refused in combat, test mode never starts there).
    local combatNote = function() if InCombatLockdown and InCombatLockdown() then return "Cannot be changed in combat." end end
    local listMode = dropdown(listBox, "Mode", COL2, ly, { get = function(db) return db.threatList.mode end,
        set = function(_, value) ns.ChangeThreatList("mode", value) end }, {
        { value = "sorted", text = "Sorted" }, { value = "interactive", text = "Interactive" },
    }, combatNote, nil, 84)
    ly = ly - 32
    dropdown(listBox, "Visibility", COL1, ly, { "threatList", "visibility" }, {
        { value = "always", text = "Always" }, { value = "combat", text = "In Combat" }, { value = "hidden", text = "Hidden" },
    }, nil, ns.RefreshThreatList, 84)
    checkbox(listBox, "Lock position", COL2, ly - 1, { "threatList", "locked" }, ns.RefreshThreatList)
    ly = ly - 32
    local listTest = checkbox(listBox, "Test mode", COL1, ly - 1, { get = function() return ns.ThreatListTesting() end,
        set = function(_, value) ns.SetThreatListTest(value) end })
    listTest.title = listTest.label -- dimmed with the checkbox
    local listSettings = CreateFrame("Button", nil, listBox, "UIPanelButtonTemplate")
    listSettings:SetSize(174, 24)
    listSettings:SetPoint("TOPLEFT", listBox, "TOPLEFT", COL2, ly + 1)
    listSettings:SetText(L["Appearance…"])
    addTooltip(listSettings, "Appearance…")
    listSettings:SetScript("OnClick", function() ns.OpenThreatListOptions() end)
    ly = ly - 32
    -- Text of the list: face (scrolling menu, the SharedMedia list can be long), outline and size in points.
    local fontLabel = label(listBox, L["Font"])
    fontLabel:SetPoint("TOPLEFT", listBox, "TOPLEFT", COL1 + 2, ly - 5)
    local function fontText()
        local key = TrisThreatDB.threatList.font
        for _, f in ipairs(ns.THREATLIST_FONTS) do if f.key == key then return L[f.text] end end
        local name = key:match("^lsm:(.+)$")
        return name and ns.ThreatListFontPath(key) and name or L["Default"]
    end
    local fontButton = CreateFrame("Button", nil, listBox, "UIPanelButtonTemplate")
    fontButton:SetSize(COLW - 64 - 8, 24)
    fontButton:SetPoint("TOPLEFT", listBox, "TOPLEFT", COL1 + 64, ly + 1)
    addTooltip(fontButton, "Font")
    fontButton:SetScript("OnClick", function(self)
        if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
        MenuUtil.CreateContextMenu(self, function(_, root)
            if root.SetScrollMode then pcall(root.SetScrollMode, root, 320) end
            local function item(text, key)
                root:CreateRadio(text, function() return TrisThreatDB.threatList.font == key end, function()
                    ns.ChangeThreatList("font", key)
                    fontButton:SetText(fontText())
                    return MenuResponse and MenuResponse.Refresh -- stay open: try the next one
                end)
            end
            for _, f in ipairs(ns.THREATLIST_FONTS) do item(L[f.text], f.key) end
            local shared = ns.ThreatListSharedFonts()
            if #shared > 0 and root.CreateTitle then
                root:CreateTitle(L["SharedMedia"])
                for _, name in ipairs(shared) do item(name, "lsm:" .. name) end
            end
        end)
    end)
    controls[#controls + 1] = function() fontButton:SetText(fontText()) end
    dropdown(listBox, "Outline", COL2, ly, { get = function(db) return db.threatList.fontOutline end,
        set = function(_, value) ns.ChangeThreatList("fontOutline", value) end }, {
        { value = "none", text = "None" }, { value = "outline", text = "Outline" }, { value = "thick", text = "Thick Outline" },
    }, nil, nil, 64)
    ly = ly - 32
    compactSlider(listBox, "Text size", COL1, ly, { "threatList", "textSize" }, 8, 40, 1, " pt", ns.RefreshThreatList)
    ly = ly - 32
    local listReset = CreateFrame("Button", nil, listBox, "UIPanelButtonTemplate")
    listReset:SetSize(140, 24)
    listReset:SetPoint("TOPLEFT", listBox, "TOPLEFT", COL1, ly + 1)
    listReset:SetText(L["Reset position"])
    ns.AddTooltip(listReset, "Reset position", "Moves the list back to its default place.")
    listReset:SetScript("OnClick", function() ns.ResetThreatListPosition() end)
    listSection.setHeight(-ly + 28)
    controls[#controls + 1] = function() -- no mode change and no new test mode in combat
        local free = not (InCombatLockdown and InCombatLockdown())
        local toggle = free and UIDropDownMenu_EnableDropDown or UIDropDownMenu_DisableDropDown
        if toggle then toggle(listMode) end
        setEnabled(listMode, free)
        setEnabled(listTest, free)
    end

    local order = { threatBar = 1, threatList = 2, manaGo = 3, general = 4 }
    table.sort(sections, function(a, b) return order[a.key] < order[b.key] end)
    relayout()
    indicatorsReady = true

    frame:SetScript("OnHide", function()
        ns.HidePreview()
        ns.RefreshThreatList()
        if ns.RefreshManaGo then ns.RefreshManaGo() end -- "In combat" bubbles hide again
    end)
    frame:SetScript("OnShow", function()
        openKey = "threatBar" -- every opening starts on the first section, without sliding
        for _, sec in ipairs(sections) do sec.shown = sec.key == openKey and sec.height or 0 end
        driver:SetScript("OnUpdate", nil)
        relayout()
        ns.RefreshMock()
        if hasNameplatePreview() then ns.ShowPreview() end
        ns.RefreshThreatList()
        if ns.RefreshManaGo then ns.RefreshManaGo() end -- "In combat" bubbles show while the settings are open
    end)
end

local function refresh()
    if not frame then return end
    for _, fn in ipairs(controls) do fn() end
    if ns.detectedText then
        local role, key = ns.DetectRole()
        local reason = ns.ROLE_REASONS[key] or key
        ns.detectedText:SetText(string.format(L["Detected: %s"], (L[ROLE_TEXT[role]] or role) .. " (" .. L[reason] .. ")"))
    end
    if ns.OnModeChanged and ns.RoleModeText then
        local text, manual = ns.RoleModeText()
        ns.OnModeChanged(L[text] .. (manual and "*" or ""))
    end
    local floating = TrisThreatDB.mode == "floating"
    for _, control in ipairs(floatingOnly) do setEnabled(control, floating) end
    if ns.barsDropdown then -- relative bars only exist for tanks
        local tank = ns.GetRole() == "tank"
        local toggle = tank and UIDropDownMenu_EnableDropDown or UIDropDownMenu_DisableDropDown
        if toggle then toggle(ns.barsDropdown) end
        setEnabled(ns.barsDropdown, tank)
    end
    ns.RefreshMock()
    if ns.UpdateOffTankCheck then ns.UpdateOffTankCheck() end
    if frame.minimapShow then frame.minimapShow:SetChecked(not TrisThreatDB.minimap.hide) end
end
ns.RefreshOptions = refresh
function ns.SyncThreatListSection() -- the list resets its test mode when combat starts
    if frame and frame:IsShown() then refresh() end
end

function ns.previewWanted() return frame ~= nil and frame:IsShown() end

function ns.ToggleOptions()
    if not frame then build(); refresh() end
    if frame:IsShown() then frame:Hide() else refresh(); frame:Show() end
end

SLASH_TRISTHREAT1 = "/tristhreat"
SLASH_TRISTHREAT2 = "/trist" -- /tt is taken by the game (whisper target)
SLASH_TRISTHREAT3 = "/tt"
-- /trist dump: writes the structure of the target's nameplate (frames, regions, anchors, textures) to the
-- "dump" log stream (ns.Log, saved on /reload) so the skin integration can be built against what the client really has.
if ns.Log then ns.Log.SetCap("dump", 400) end
local function dumpNameplate()
    local plate = C_NamePlate.GetNamePlateForUnit("target") or (C_NamePlate.GetNamePlates()[1])
    if not plate then print("|cffe0ad3dTrisThreat|r: " .. L["Target an enemy first."]); return end
    local out = {}
    local function safe(fn, ...)
        local ok, a, b, c, d, e = pcall(fn, ...)
        if not ok then return "?" end
        if issecretvalue and issecretvalue(a) then return "<secret>" end
        return a, b, c, d, e
    end
    local function keyOf(parent, child)
        for k, v in pairs(parent) do
            if v == child and type(k) == "string" then return k end
        end
        return "-"
    end
    local function describe(obj, key, depth)
        local indent = string.rep("  ", depth)
        local kind = safe(obj.GetObjectType, obj)
        local name = obj.GetName and safe(obj.GetName, obj) or nil
        local parts = { indent .. tostring(key) .. " [" .. tostring(kind) .. "]" .. (name and (" name=" .. tostring(name)) or "") }
        if obj.GetWidth then
            parts[#parts + 1] = string.format("size=%sx%s", tostring(safe(obj.GetWidth, obj)), tostring(safe(obj.GetHeight, obj)))
        end
        if obj.IsShown then parts[#parts + 1] = "shown=" .. tostring(safe(obj.IsShown, obj)) end
        if obj.GetAlpha then parts[#parts + 1] = "alpha=" .. tostring(safe(obj.GetAlpha, obj)) end
        if obj.GetNumPoints then
            for i = 1, (safe(obj.GetNumPoints, obj) or 0) do
                local point, rel, relPoint, x, y = safe(obj.GetPoint, obj, i)
                local relName = "?"
                if type(rel) == "table" then
                    relName = (rel.GetName and safe(rel.GetName, rel)) or (rel.GetObjectType and safe(rel.GetObjectType, rel)) or "?"
                end
                parts[#parts + 1] = string.format("pt%d=%s>%s:%s(%s,%s)", i, tostring(point), tostring(relName), tostring(relPoint), tostring(x), tostring(y))
            end
        end
        if kind == "Texture" then
            parts[#parts + 1] = "atlas=" .. tostring(safe(obj.GetAtlas, obj)) .. " tex=" .. tostring(safe(obj.GetTexture, obj))
            local r, g, b, a = safe(obj.GetVertexColor, obj)
            parts[#parts + 1] = string.format("vc=%s,%s,%s,%s layer=%s", tostring(r), tostring(g), tostring(b), tostring(a), tostring(safe(obj.GetDrawLayer, obj)))
        elseif kind == "FontString" then
            local font, size, flags = safe(obj.GetFont, obj)
            parts[#parts + 1] = string.format("font=%s,%s,%s text=%s", tostring(font), tostring(size), tostring(flags), tostring(safe(obj.GetText, obj)))
        elseif kind == "StatusBar" then
            local tex = safe(obj.GetStatusBarTexture, obj)
            if type(tex) == "table" then
                parts[#parts + 1] = "barTex=" .. tostring(safe(tex.GetTexture, tex)) .. " atlas=" .. tostring(safe(tex.GetAtlas, tex))
            end
        end
        out[#out + 1] = table.concat(parts, " ")
        if depth >= 5 then return end
        if obj.GetRegions then
            for _, region in ipairs({ obj:GetRegions() }) do describe(region, keyOf(obj, region), depth + 1) end
        end
        if obj.GetChildren then
            for _, child in ipairs({ obj:GetChildren() }) do describe(child, keyOf(obj, child), depth + 1) end
        end
    end
    describe(plate, "plate", 0)
    ns.DebugLog("dump", "build " .. tostring((select(4, GetBuildInfo()))) .. ", " .. #out .. " elements")
    for _, line in ipairs(out) do ns.DebugLog("dump", line) end
    print("|cffe0ad3dTrisThreat|r: dumped " .. #out .. " nameplate elements. "
        .. (TrisThreatDB.debugLog and "/reload to save them." or L["Not saved: turn logging on with /trist log first."]))
end

-- /trist log: toggles the diagnostic log (safe-glow decisions, /trist safe, /trist dump -> TrisLogs file, last 72 hours).
local function toggleLog()
    TrisThreatDB.debugLog = TrisThreatDB.debugLog ~= true
    print("|cffe0ad3dTrisThreat|r: " .. (TrisThreatDB.debugLog and L["Diagnostic log on."] or L["Diagnostic log off."]))
end

-- /trist scale <n>: probe for a possible "grow the nameplate" indicator. Sets the target's nameplate UnitFrame scale to
-- n (0.5..2), reports what the client says before/after and again 1 s later (does something rewrite it?), and puts it
-- back to its old scale after 10 s. Try it out of combat, after re-targeting, and in combat.
local function scaleProbe(arg)
    local tag = "|cffe0ad3dTrisThreat|r scale: "
    local n = tonumber(arg)
    if not n then print(tag .. "usage: /trist scale 1.5  (target an enemy first; 1 = normal)"); return end
    n = math.max(0.5, math.min(2, n))
    local plate = C_NamePlate.GetNamePlateForUnit("target")
    local uf = plate and plate.UnitFrame
    if not uf then print(tag .. "no nameplate on your target - target an enemy whose plate is visible"); return end
    local function state()
        local okScale, scale = pcall(uf.GetScale, uf)
        local okEff, eff = pcall(uf.GetEffectiveScale, uf)
        local okP, protected = pcall(uf.IsProtected, uf)
        local okF, forbidden = pcall(uf.IsForbidden, uf)
        local function v(ok, x) return not ok and "error" or (issecretvalue and issecretvalue(x)) and "secret" or tostring(x) end
        return "scale " .. v(okScale, scale) .. ", effective " .. v(okEff, eff) .. ", protected " .. v(okP, protected)
            .. ", forbidden " .. v(okF, forbidden) .. ", combat " .. tostring(InCombatLockdown and InCombatLockdown())
    end
    local okOld, old = pcall(uf.GetScale, uf)
    print(tag .. "before: " .. state())
    local ok, err = pcall(uf.SetScale, uf, n)
    print(tag .. "SetScale(" .. n .. ") " .. (ok and "ok" or ("FAILED: " .. tostring(err))) .. " -> " .. state())
    C_Timer.After(1, function() print(tag .. "1 s later: " .. state()) end)
    C_Timer.After(10, function()
        if uf:GetScale() == n then pcall(uf.SetScale, uf, okOld and type(old) == "number" and old or 1) end
        print(tag .. "10 s: back to " .. state())
    end)
end

SlashCmdList["TRISTHREAT"] = function(message)
    if (message or ""):lower():match("^%s*log") then toggleLog(); return end
    if (message or ""):lower():match("^%s*dump") then dumpNameplate(); return end
    if (message or ""):lower():match("^%s*safe") then ns.SafeReport(); return end
    local scaleArg = (message or ""):lower():match("^%s*scale%s*(.*)")
    if scaleArg then scaleProbe(scaleArg); return end
    if (message or ""):lower():match("^%s*probe") then
        local ok = ns.ProbeCurve(70)
        print("|cffe0ad3dTrisThreat|r probe: color curve " .. (ok and "works for plain numbers" or "NOT available"))
        if UnitExists("target") then
            local _, _, scaled = UnitDetailedThreatSituation("player", "target")
            local okTarget, color = ns.ProbeCurve(scaled)
            print("|cffe0ad3dTrisThreat|r probe: target threat " .. (scaled == nil and "none" or "read")
                .. ", curve " .. (okTarget and "OK" or "FAILED") .. (color and "" or ""))
            local lead = UnitThreatPercentageOfLead and UnitThreatPercentageOfLead("player", "target")
            local okLead = ns.ProbeCurve(lead)
            print("|cffe0ad3dTrisThreat|r probe: lead " .. (lead == nil and "none" or (issecretvalue and issecretvalue(lead)) and "secret" or tostring(lead))
                .. ", curve " .. (okLead and "OK" or "FAILED"))
        end
        if UnitExists("target") then
            -- Show the same target, holder-role, status, and lead inputs used by the safe-target selection.
            local seen = {}
            local tokens = { "pet" }
            if IsInRaid and IsInRaid() then
                for index = 1, GetNumGroupMembers() do tokens[#tokens + 1] = "raid" .. index end
            elseif IsInGroup and IsInGroup() then
                for index = 1, GetNumSubgroupMembers() do tokens[#tokens + 1] = "party" .. index end
            end
            local function probeValue(value)
                if value == nil then return "none" end
                if issecretvalue and issecretvalue(value) then return "secret" end
                return tostring(value)
            end
            for _, token in ipairs(tokens) do
                if UnitExists(token) then
                    local same = UnitIsUnit(token .. "target", "target")
                    local status = UnitThreatSituation(token, "target")
                    local role = token == "pet" and "pet" or UnitGroupRolesAssigned(token)
                    local leadStatus, leadAvailable = nil, type(UnitThreatLeadSituation) == "function"
                    if leadAvailable then
                        local ok, value = pcall(UnitThreatLeadSituation, token, "target")
                        if ok then leadStatus = value else leadStatus = "error" end
                    end
                    seen[#seen + 1] = token .. " role: " .. probeValue(role)
                        .. ", targets: " .. probeValue(same)
                        .. ", threat status: " .. probeValue(status)
                        .. ", lead state: " .. (leadAvailable and probeValue(leadStatus) or "API unavailable")
                end
            end
            print("|cffe0ad3dTrisThreat|r probe: safe target - " .. (#seen > 0 and table.concat(seen, "; ") or "no group member or pet"))
        end
        if not UnitExists("target") then
            print("|cffe0ad3dTrisThreat|r probe: no target - target an enemy in combat and run /trist probe again")
        end
        return
    end
    ns.ToggleOptions()
end
