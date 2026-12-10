local _, ns = ...
local L = ns.L
local SCALE = 0.6
ns.ManaGoOptionsHeight = 620

local function text(key)
    return L[key] or key
end

local function config()
    return TrisThreatDB.manaGo
end

local function label(parent, key, x, y, template)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetText(text(key))
    return fs
end

local function button(parent, key, x, y, w, h, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetText(text(key))
    b:SetScript("OnClick", onClick)
    return b
end

local function checkBox(parent, key, x, y, onClick)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(22, 22)
    check:SetPoint("TOPLEFT", parent, "TOPLEFT", x - 2, y + 3)
    local caption = label(parent, key, x + 23, y, "GameFontHighlight")
    check:SetHitRectInsets(0, -(caption:GetStringWidth() + 4), 0, 0)
    check:SetScript("OnClick", onClick)
    return check
end

local function makeScroll(parent, x, y, w, h)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    scroll:SetPoint("BOTTOMRIGHT", parent, "TOPLEFT", x + w, y - h)
    scroll:SetClipsChildren(true)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(w - 24, h)
    scroll:SetScrollChild(child)
    return scroll, child
end

local function makeNumberField(parent, key, x, y, w, min, max, read, write, after)
    label(parent, key, x, y)
    local edit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    edit:SetSize(w, 22)
    edit:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 48, y + 3)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(6)
    edit:SetText(tostring(math.floor((read() or 0) + 0.5)))
    local committing, canceling = false, false
    local function commit(self)
        if committing or canceling then return end
        committing = true
        local value = tonumber(self:GetText())
        self:ClearFocus()
        if value then
            value = math.floor(math.max(min, math.min(max, value)) + 0.5)
            write(value)
            if after then after() end
        end
        self:SetText(tostring(math.floor((read() or 0) + 0.5)))
        committing = false
    end
    edit:SetScript("OnEnterPressed", commit)
    edit:SetScript("OnEditFocusLost", commit)
    edit:SetScript("OnEscapePressed", function(self)
        canceling = true
        self:ClearFocus()
        self:SetText(tostring(math.floor((read() or 0) + 0.5)))
        canceling = false
    end)
    return edit, function()
        if not edit:HasFocus() then edit:SetText(tostring(math.floor((read() or 0) + 0.5))) end
    end
end

function ns.BuildManaGoOptions(box)
    local updating = false
    local refresh
    local candidates, selectedGuid
    local previewMode, examplePercent = "group", 55
    local draggingPreview
    local previewWidgets, thresholdRows, rosterRows = {}, {}, {}

    local enabled = checkBox(box, "Enable ManaGo", 16, -12, function(self)
        config().enabled = self:GetChecked() and true or false
        if ns.RefreshManaGo then ns.RefreshManaGo() end
        if refresh then refresh() end
    end)
    local auto = checkBox(box, "Automatically show group healers", 220, -12, function(self)
        config().auto = self:GetChecked() and true or false
        if ns.RefreshManaGo then ns.RefreshManaGo() end
        if refresh then refresh() end
    end)

    local modeButtons = {}
    local modeNames = { { "Party", "group" }, { "Raid", "raid" }, { "Detached", "detached" } }
    for i, item in ipairs(modeNames) do
        local mode = item[2]
        modeButtons[i] = button(box, item[1], 16 + (i - 1) * 92, -42, 86, 22, function()
            previewMode = mode
            if refresh then refresh() end
        end)
    end

    label(box, "Drag to move. Shift-drag detaches a live light.", 302, -46)
    local preview = CreateFrame("Frame", nil, box, "BackdropTemplate")
    preview:SetPoint("TOPLEFT", box, "TOPLEFT", 16, -68)
    preview:SetSize(628, 150)
    preview:SetClipsChildren(true)
    preview:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    preview:SetBackdropColor(0.055, 0.065, 0.08, 0.95)
    preview:SetBackdropBorderColor(0.35, 0.29, 0.18, 0.9)
    local previewContent = CreateFrame("Frame", nil, preview)
    previewContent:SetSize(preview:GetWidth() / SCALE, preview:GetHeight() / SCALE)
    previewContent:SetPoint("CENTER", preview, "CENTER")
    previewContent:SetScale(SCALE)
    local previewGroup = CreateFrame("Frame", nil, previewContent)
    previewGroup:SetMovable(true)
    local center = preview:CreateTexture(nil, "BACKGROUND", nil, 1)
    center:SetSize(5, 5)
    center:SetPoint("CENTER")
    center:SetColorTexture(1, 0.82, 0.2, 0.8)

    label(box, "Example power", 16, -228)
    local percentValue = label(box, "55%", 590, -228)
    local percentSlider = CreateFrame("Slider", nil, box, "OptionsSliderTemplate")
    percentSlider:SetPoint("TOPLEFT", box, "TOPLEFT", 130, -230)
    percentSlider:SetSize(440, 16)
    percentSlider:SetMinMaxValues(0, 100)
    percentSlider:SetValueStep(1)
    percentSlider:SetObeyStepOnDrag(true)
    if percentSlider.Low then percentSlider.Low:SetText("") end
    if percentSlider.High then percentSlider.High:SetText("") end
    percentSlider:SetScript("OnValueChanged", function(_, value)
        if updating then return end
        examplePercent = math.floor(value + 0.5)
        percentValue:SetText(examplePercent .. "%")
        if refresh then refresh() end
    end)

    local function refreshAfterNumber()
        if ns.RefreshManaGo then ns.RefreshManaGo() end
        if refresh then refresh() end
    end
    local _, setGroupX = makeNumberField(box, "Group X", 16, -264, 46, -10000, 10000,
        function() return config().group.x end, function(v) config().group.x = v end, refreshAfterNumber)
    local _, setGroupY = makeNumberField(box, "Group Y", 120, -264, 46, -10000, 10000,
        function() return config().group.y end, function(v) config().group.y = v end, refreshAfterNumber)
    local _, setPerLine = makeNumberField(box, "Per row", 224, -264, 42, 1, 40,
        function() return config().group.perLine end, function(v) config().group.perLine = v end, refreshAfterNumber)
    label(box, "Direction", 16, -296)
    local directionButtons = {}
    for i, value in ipairs({ "horizontal", "vertical" }) do
        local direction = value
        local key = value == "horizontal" and "Horizontal" or "Vertical"
        directionButtons[value] = button(box, key, 88 + (i - 1) * 96, -298, 90, 22, function()
            config().group.direction = direction
            if ns.RefreshManaGo then ns.RefreshManaGo() end
            if refresh then refresh() end
        end)
    end

    label(box, "Preview member", 342, -264)
    local memberDrop = CreateFrame("Frame", nil, box, "UIDropDownMenuTemplate")
    memberDrop:SetPoint("TOPLEFT", box, "TOPLEFT", 428, -256)
    UIDropDownMenu_SetWidth(memberDrop, 190)

    local detached = checkBox(box, "Detached", 342, -296, function(self)
        if selectedGuid then
            local c = config()
            c.widgets[selectedGuid] = c.widgets[selectedGuid] or {}
            c.widgets[selectedGuid].detached = self:GetChecked() and true or false
            if ns.RefreshManaGo then ns.RefreshManaGo() end
            if refresh then refresh() end
        end
    end)
    local reattach = button(box, "Reattach", 456, -298, 82, 22, function()
        if selectedGuid then
            local c = config()
            c.widgets[selectedGuid] = c.widgets[selectedGuid] or {}
            c.widgets[selectedGuid].detached = false
            if ns.RefreshManaGo then ns.RefreshManaGo() end
            if refresh then refresh() end
        end
    end)
    local memberX, setMemberX = makeNumberField(box, "Member X", 342, -326, 46, -10000, 10000,
        function()
            local c = config()
            local w = selectedGuid and c.widgets[selectedGuid]
            return w and w.x or 0
        end,
        function(v)
            local c = config()
            if selectedGuid then c.widgets[selectedGuid] = c.widgets[selectedGuid] or {}; c.widgets[selectedGuid].x = v end
        end, refreshAfterNumber)
    local memberY, setMemberY = makeNumberField(box, "Member Y", 450, -326, 46, -10000, 10000,
        function()
            local c = config()
            local w = selectedGuid and c.widgets[selectedGuid]
            return w and w.y or 0
        end,
        function(v)
            local c = config()
            if selectedGuid then c.widgets[selectedGuid] = c.widgets[selectedGuid] or {}; c.widgets[selectedGuid].y = v end
        end, refreshAfterNumber)

    label(box, "Bar anchor", 342, -354)
    local docks = { { "Left", "left" }, { "Right", "right" }, { "Top", "top" }, { "Bottom", "bottom" }, { "Inside", "inside" } }
    local dockButtons = {}
    for i, item in ipairs(docks) do
        local dock = item[2]
        dockButtons[dock] = button(box, item[1], 412 + (i - 1) * 46, -356, 44, 22, function()
            if selectedGuid then
                local c = config()
                c.widgets[selectedGuid] = c.widgets[selectedGuid] or {}
                c.widgets[selectedGuid].dock = dock
                if ns.RefreshManaGo then ns.RefreshManaGo() end
                if refresh then refresh() end
            end
        end)
    end

    label(box, "Thresholds and colors", 16, -384, "GameFontNormal")
    local addThreshold = button(box, "Add threshold", 154, -380, 94, 22, function()
        local c = config()
        local previous, bestGap, bestIndex, bestStart, bestEnd = 0, 0, nil, nil, nil
        for i = 1, #c.thresholds + 1 do
            local nextValue = c.thresholds[i] or 100
            if nextValue - previous > bestGap then
                bestGap, bestIndex, bestStart, bestEnd = nextValue - previous, i, previous, nextValue
            end
            previous = nextValue
        end
        if not bestIndex or bestGap < 2 then return end
        local value = math.floor((bestStart + bestEnd) / 2)
        local before = c.colors[bestIndex] or { 0.5, 0.5, 0.5 }
        local after = c.colors[bestIndex + 1] or before
        local blend = {}
        for channel = 1, 3 do blend[channel] = (before[channel] + after[channel]) / 2 end
        table.insert(c.thresholds, bestIndex, value)
        table.insert(c.colors, bestIndex + 1, blend)
        if ns.RefreshManaGo then ns.RefreshManaGo() end
        if refresh then refresh() end
    end)
    local resetRanges = button(box, "Reset ranges", 248, -380, 68, 22, function()
        local c = config()
        local defaults = ns.NormalizeManaGo(nil)
        c.thresholds, c.colors = defaults.thresholds, defaults.colors
        if ns.RefreshManaGo then ns.RefreshManaGo() end
        if refresh then refresh() end
    end)
    local _, thresholdContent = makeScroll(box, 16, -410, 300, 188)

    local function applyConfig()
        if ns.RefreshManaGo then ns.RefreshManaGo() end
        if refresh then refresh() end
    end
    local function openColorPicker(row)
        local picker = ColorPickerFrame
        if not picker then return end
        local c = config()
        local color = c.colors[row.index] or { 1, 1, 1 }
        local previous = { color[1], color[2], color[3] }
        local function apply(r, g, b)
            local current = config()
            current.colors[row.index] = { r, g, b }
            if row.swatch.texture then row.swatch.texture:SetVertexColor(r, g, b, 1) end
            applyConfig()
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
    end

    local function createThresholdRow()
        local row = CreateFrame("Frame", nil, thresholdContent)
        row:SetHeight(26)
        row.swatch = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.swatch:SetSize(22, 18)
        row.swatch:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -3)
        row.swatch.texture = row.swatch:CreateTexture(nil, "OVERLAY")
        row.swatch.texture:SetTexture("Interface\\Buttons\\WHITE8X8")
        row.swatch.texture:SetAllPoints()
        row.swatch:SetScript("OnClick", function() openColorPicker(row) end)
        row.range = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.range:SetPoint("LEFT", row, "LEFT", 26, 0)
        row.range:SetWidth(52)
        row.range:SetJustifyH("LEFT")
        row.slider = CreateFrame("Slider", nil, row, "OptionsSliderTemplate")
        row.slider:SetPoint("TOPLEFT", row, "TOPLEFT", 78, -4)
        row.slider:SetSize(122, 16)
        row.slider:SetValueStep(1)
        row.slider:SetObeyStepOnDrag(true)
        if row.slider.Low then row.slider.Low:SetText("") end
        if row.slider.High then row.slider.High:SetText("") end
        row.input = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
        row.input:SetSize(38, 20)
        row.input:SetPoint("TOPLEFT", row, "TOPLEFT", 204, -2)
        row.input:SetAutoFocus(false)
        row.input:SetNumeric(true)
        row.input:SetMaxLetters(3)
        row.delete = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.delete:SetSize(24, 20)
        row.delete:SetPoint("TOPLEFT", row, "TOPLEFT", 250, -2)
        row.delete:SetText("×")
        row.slider:SetScript("OnValueChanged", function(_, value)
            if updating then return end
            local c = config()
            local i = row.index
            if not i or not c.thresholds[i] then return end
            local low = i == 1 and 1 or c.thresholds[i - 1] + 1
            local high = c.thresholds[i + 1] and c.thresholds[i + 1] - 1 or 99
            if low > high then return end
            c.thresholds[i] = math.max(low, math.min(high, math.floor(value + 0.5)))
            applyConfig()
        end)
        local canceling = false
        local function commitInput(self)
            if updating or canceling then return end
            local c = config()
            local i = row.index
            if i and c.thresholds[i] then
                local low = i == 1 and 1 or c.thresholds[i - 1] + 1
                local high = c.thresholds[i + 1] and c.thresholds[i + 1] - 1 or 99
                local value = tonumber(self:GetText())
                if value and low <= high then c.thresholds[i] = math.max(low, math.min(high, math.floor(value + 0.5))) end
            end
            self:ClearFocus()
            applyConfig()
        end
        row.input:SetScript("OnEnterPressed", commitInput)
        row.input:SetScript("OnEditFocusLost", commitInput)
        row.input:SetScript("OnEscapePressed", function(self)
            canceling = true
            self:ClearFocus()
            if refresh then refresh() end
            canceling = false
        end)
        row.delete:SetScript("OnClick", function()
            local c = config()
            local i = row.index
            if not i then return end
            table.remove(c.thresholds, i)
            table.remove(c.colors, i + 1)
            applyConfig()
        end)
        return row
    end

    local function drawThresholds(c)
        local n = #c.thresholds
        while #thresholdRows < n + 1 do thresholdRows[#thresholdRows + 1] = createThresholdRow() end
        thresholdContent:SetHeight(math.max(1, (n + 1) * 26))
        updating = true
        for i, row in ipairs(thresholdRows) do
            row.index = i
            row:SetPoint("TOPLEFT", thresholdContent, "TOPLEFT", 0, -(i - 1) * 26)
            if i <= n + 1 then
                row:Show()
                local low = i == 1 and 0 or c.thresholds[i - 1]
                local high = i <= n and c.thresholds[i] or 100
                row.range:SetText(string.format(text("%d–%d%%"), low, high))
                local color = c.colors[i] or { 1, 1, 1 }
                row.swatch.texture:SetVertexColor(color[1], color[2], color[3], 1)
                if i <= n then
                    local sliderLow = i == 1 and 1 or c.thresholds[i - 1] + 1
                    local sliderHigh = c.thresholds[i + 1] and c.thresholds[i + 1] - 1 or 99
                    row.slider:Show(); row.input:Show(); row.delete:Show()
                    row.slider:SetMinMaxValues(sliderLow, math.max(sliderLow, sliderHigh))
                    row.slider:SetEnabled(sliderHigh >= sliderLow)
                    row.slider:SetValue(c.thresholds[i])
                    row.input:SetText(tostring(c.thresholds[i]))
                else
                    row.slider:Hide(); row.input:Hide(); row.delete:Hide()
                end
            else
                row:Hide()
            end
        end
        updating = false
        local previous, canAdd = 0, false
        for i = 1, n + 1 do
            local nextValue = c.thresholds[i] or 100
            if nextValue - previous >= 2 then canAdd = true; break end
            previous = nextValue
        end
        addThreshold:SetEnabled(canAdd)
    end

    local function clearHiddenForUnit(unit)
        local c = config()
        for _, candidate in ipairs(ns.GetManaGoCandidates and ns.GetManaGoCandidates() or {}) do
            if candidate.guid and (candidate.unit == unit or (unit == "focus" and candidate.focus)) then c.hidden[candidate.guid] = nil end
        end
    end
    local includeSelf = checkBox(box, "Include self", 342, -410, function(self)
        local c = config()
        c.manual.player = self:GetChecked() and true or nil
        if c.manual.player then clearHiddenForUnit("player") end
        if ns.RefreshManaGo then ns.RefreshManaGo() end
        if refresh then refresh() end
    end)
    local includeFocus = checkBox(box, "Include focus", 448, -410, function(self)
        local c = config()
        c.manual.focus = self:GetChecked() and true or nil
        if c.manual.focus then clearHiddenForUnit("focus") end
        if ns.RefreshManaGo then ns.RefreshManaGo() end
        if refresh then refresh() end
    end)
    local _, rosterContent = makeScroll(box, 342, -436, 302, 162)
    local emptyRoster = rosterContent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    emptyRoster:SetPoint("TOPLEFT", rosterContent, "TOPLEFT", 6, -5)
    emptyRoster:SetText(text("No other friendly members"))
    emptyRoster:Hide()

    local function createRosterRow()
        local row = CreateFrame("Frame", nil, rosterContent)
        row:SetHeight(25)
        row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        row.check:SetSize(20, 20)
        row.check:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 1)
        row.caption = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.caption:SetPoint("LEFT", row.check, "RIGHT", 1, 0)
        row.caption:SetWidth(130)
        row.caption:SetJustifyH("LEFT")
        row.caption:SetWordWrap(false)
        row.manualCheck = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        row.manualCheck:SetSize(20, 20)
        row.manualCheck:SetPoint("TOPLEFT", row, "TOPLEFT", 154, 1)
        row.manualCaption = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.manualCaption:SetPoint("LEFT", row.manualCheck, "RIGHT", 0, 0)
        row.manualCaption:SetText(text("Manual"))
        row.manualCheck:SetScript("OnClick", function(self)
            if updating or not row.guid then return end
            local c = config()
            c.manual[row.guid] = self:GetChecked() and true or nil
            if c.manual[row.guid] then c.hidden[row.guid] = nil end
            if ns.RefreshManaGo then ns.RefreshManaGo() end
            if refresh then refresh() end
        end)
        row.select = button(row, ">", 248, -1, 28, 20, function()
            if row.guid then selectedGuid = row.guid; if refresh then refresh() end end
        end)
        row:EnableMouse(true)
        row.check:SetScript("OnClick", function(self)
            if updating or not row.guid then return end
            local c = config()
            local selected = self:GetChecked() and true or nil
            if row.kind == "hidden" then c.hidden[row.guid] = selected
            else
                c.manual[row.guid] = selected
                if selected then c.hidden[row.guid] = nil end
            end
            if ns.RefreshManaGo then ns.RefreshManaGo() end
            if refresh then refresh() end
        end)
        return row
    end

    local function drawRoster(c)
        candidates = ns.GetManaGoCandidates and ns.GetManaGoCandidates() or {}
        local available = {}
        for _, candidate in ipairs(candidates) do
            if candidate.guid and candidate.unit ~= "focus" and (candidate.unit ~= "player" or candidate.auto) then
                available[#available + 1] = candidate
            end
        end
        table.sort(available, function(a, b) return tostring(a.name or a.guid) < tostring(b.name or b.guid) end)
        if not selectedGuid or not (function()
            for _, candidate in ipairs(candidates) do if candidate.guid == selectedGuid then return true end end
        end)() then selectedGuid = candidates[1] and candidates[1].guid end

        while #rosterRows < #available do rosterRows[#rosterRows + 1] = createRosterRow() end
        rosterContent:SetHeight(math.max(1, #available * 25))
        updating = true
        for i, row in ipairs(rosterRows) do
            local candidate = available[i]
            if candidate then
                row.guid = candidate.guid
                row.kind = candidate.auto and "hidden" or "manual"
                row:SetPoint("TOPLEFT", rosterContent, "TOPLEFT", 0, -(i - 1) * 25)
                row.caption:SetWidth(row.kind == "hidden" and 126 or 226)
                row.caption:SetText(string.format(text(row.kind == "hidden" and "Hide: %s" or "Add manually: %s"), candidate.name or candidate.unit or candidate.guid))
                row.check:SetChecked(row.kind == "hidden" and c.hidden[row.guid] == true or row.kind == "manual" and c.manual[row.guid] == true)
                row.manualCheck:SetShown(row.kind == "hidden")
                row.manualCheck:SetChecked(c.manual[row.guid] == true)
                row.manualCaption:SetShown(row.kind == "hidden")
                row:Show()
            else
                row.guid = nil
                row:Hide()
            end
        end
        emptyRoster:SetShown(#available == 0)
        updating = false
        includeSelf:SetChecked(c.manual.player == true)
        includeFocus:SetChecked(c.manual.focus == true)
        local selectedName
        for _, candidate in ipairs(candidates) do
            if candidate.guid == selectedGuid then selectedName = candidate.name or candidate.unit end
        end
        UIDropDownMenu_SetText(memberDrop, selectedName or text("No friendly members available"))
    end

    UIDropDownMenu_Initialize(memberDrop, function()
        for _, candidate in ipairs(candidates or {}) do
            local guid, name = candidate.guid, candidate.name or candidate.unit or candidate.guid
            local info = UIDropDownMenu_CreateInfo()
            info.text = name
            info.checked = guid == selectedGuid
            info.func = function()
                selectedGuid = guid
                if refresh then refresh() end
            end
            UIDropDownMenu_AddButton(info)
        end
    end)

    refresh = function()
        if draggingPreview then return end
        local c = config()
        enabled:SetChecked(c.enabled == true)
        auto:SetChecked(c.auto == true)
        drawRoster(c)
        setGroupX(); setGroupY(); setPerLine(); setMemberX(); setMemberY()
        detached:SetChecked(selectedGuid and c.widgets[selectedGuid] and c.widgets[selectedGuid].detached == true or false)
        for value, b in pairs(directionButtons) do
            local font = b:GetFontString()
            if font then font:SetTextColor(c.group.direction == value and 1 or 0.82, c.group.direction == value and 0.82 or 0.76, c.group.direction == value and 0.2 or 0.58) end
        end
        for i, item in ipairs(modeNames) do
            local font = modeButtons[i]:GetFontString()
            if font then font:SetTextColor(previewMode == item[2] and 1 or 0.82, previewMode == item[2] and 0.82 or 0.76, previewMode == item[2] and 0.2 or 0.58) end
        end
        for _, item in ipairs(docks) do
            local font = dockButtons[item[2]]:GetFontString()
            local active = selectedGuid and c.widgets[selectedGuid] and c.widgets[selectedGuid].dock == item[2]
            if font then font:SetTextColor(active and 1 or 0.82, active and 0.82 or 0.76, active and 0.2 or 0.58) end
        end
        updating = true
        percentSlider:SetValue(examplePercent)
        percentValue:SetText(examplePercent .. "%")
        updating = false
        drawThresholds(c)

        local count = previewMode == "group" and 5 or previewMode == "raid" and 20 or 1
        while #previewWidgets < count do
            local widget = ns.CreateManaGoWidget(previewContent)
            widget:EnableMouse(true)
            widget:SetMovable(true)
            widget:RegisterForDrag("LeftButton")
            widget:SetScript("OnDragStart", function(self)
                if previewMode == "detached" and not selectedGuid then return end
                self.dragMode, self.dragGuid = previewMode, selectedGuid
                self.dragX, self.dragY = GetCursorPosition()
                draggingPreview = previewMode == "detached" and self or previewGroup
                draggingPreview:StartMoving()
            end)
            widget:SetScript("OnDragStop", function(self)
                if not draggingPreview then return end
                draggingPreview:StopMovingOrSizing()
                draggingPreview = nil
                local x, y = GetCursorPosition()
                local scale = previewContent:GetEffectiveScale()
                local dx, dy = (x - self.dragX) / scale, (y - self.dragY) / scale
                local current = config()
                if self.dragMode == "detached" and self.dragGuid then
                    current.widgets[self.dragGuid] = current.widgets[self.dragGuid] or {}
                    local member = current.widgets[self.dragGuid]
                    member.x, member.y = (member.x or 0) + dx, (member.y or 0) + dy
                else
                    current.group.x, current.group.y = current.group.x + dx, current.group.y + dy
                end
                self.dragX, self.dragY = nil, nil
                applyConfig()
            end)
            previewWidgets[#previewWidgets + 1] = widget
        end
        local selectedName
        for _, candidate in ipairs(candidates or {}) do
            if candidate.guid == selectedGuid then selectedName = candidate.name end
        end
        local width, height = previewContent:GetWidth(), previewContent:GetHeight()
        local perLine, gridWidth, gridHeight = ns.GetManaGoGrid(count, c.group, width, height)
        local previewGroupX, previewGroupY = ns.ClampManaGoPosition(c.group, gridWidth, gridHeight, width, height)
        previewGroup:SetSize(gridWidth, gridHeight)
        previewGroup:ClearAllPoints()
        previewGroup:SetPoint("CENTER", previewContent, "CENTER", previewGroupX, previewGroupY)
        for i, widget in ipairs(previewWidgets) do
            if i <= count then
                local isSelected = i == 1 and selectedGuid ~= nil
                local dock = isSelected and c.widgets[selectedGuid] and c.widgets[selectedGuid].dock or nil
                local name = previewMode == "detached" and selectedName or (isSelected and selectedName or string.format(text("Member %d"), i))
                ns.RenderManaGoWidget(widget, name or text("Detached member"), examplePercent, dock, c)
                widget:ClearAllPoints()
                if previewMode == "detached" then
                    local member = selectedGuid and c.widgets[selectedGuid] or {}
                    local x, y = ns.ClampManaGoPosition(member, 112, 28, width, height)
                    widget:SetPoint("CENTER", previewContent, "CENTER", x, y)
                else
                    local cellX, cellY = ns.GetManaGoCell(i - 1, perLine, c.group.direction)
                    widget:SetPoint("TOPLEFT", previewGroup, "TOPLEFT", cellX, cellY)
                end
                widget:Show()
            else
                widget:Hide()
            end
        end
        local selectedDock = selectedGuid and c.widgets[selectedGuid] and c.widgets[selectedGuid].dock
        local activeDock = selectedDock or "bottom"
        local font = dockButtons[activeDock] and dockButtons[activeDock]:GetFontString()
        if font then font:SetTextColor(1, 0.82, 0.2) end
        reattach:SetEnabled(selectedGuid ~= nil)
        detached:SetEnabled(selectedGuid ~= nil)
        memberDrop:SetAlpha(#candidates > 0 and 1 or 0.6)
        memberX:SetAlpha(selectedGuid and 1 or 0.6)
        memberY:SetAlpha(selectedGuid and 1 or 0.6)
        memberX:SetEnabled(selectedGuid ~= nil)
        memberY:SetEnabled(selectedGuid ~= nil)
    end

    refresh()
    return refresh
end
