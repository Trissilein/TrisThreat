local _, ns = ...
local L = ns.L
ns.ManaGoOptionsHeight = 220

local function config()
    return TrisThreatDB.manaGo
end

-- Everything else is set on the bubble itself (drag, hover controls, name menu); see ManaGo.lua.
function ns.BuildManaGoOptions(box)
    local refresh
    local function apply()
        if ns.RefreshManaGo then ns.RefreshManaGo() end
        if refresh then refresh() end
    end

    local function checkBox(key, x, y, field)
        local check = CreateFrame("CheckButton", nil, box, "UICheckButtonTemplate")
        check:SetSize(22, 22)
        check:SetPoint("TOPLEFT", box, "TOPLEFT", x - 2, y + 3)
        local caption = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        caption:SetPoint("TOPLEFT", box, "TOPLEFT", x + 23, y)
        caption:SetText(L[key])
        check:SetHitRectInsets(0, -(caption:GetStringWidth() + 4), 0, 0)
        check:SetScript("OnClick", function(self)
            config()[field] = self:GetChecked() and true or false
            apply()
        end)
        return check
    end

    local enabled = checkBox("Enable ManaGo", 16, -12, "enabled")
    local auto = checkBox("Automatically show group healers", 220, -12, "auto")
    local locked = checkBox("Lock ManaGo", 16, -42, "locked")
    local reset = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
    reset:SetSize(150, 22)
    reset:SetPoint("TOPLEFT", box, "TOPLEFT", 220, -40)
    reset:SetText(L["Reset ManaGo"])
    reset:SetScript("OnClick", function()
        ns.ResetManaGo(config())
        apply()
    end)

    -- Show always, only in combat, or only out of combat (bubbles stay visible while the settings window is open).
    local visLabel = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    visLabel:SetPoint("TOPLEFT", box, "TOPLEFT", 18, -78)
    visLabel:SetText(L["Visibility"])
    local visibility = CreateFrame("Frame", nil, box, "UIDropDownMenuTemplate")
    visibility:SetPoint("TOPLEFT", box, "TOPLEFT", 190, -70)
    UIDropDownMenu_SetWidth(visibility, 150)
    local VIS = { { key = "always", label = "Always" }, { key = "combat", label = "In Combat" }, { key = "idle", label = "Out of Combat" } }
    local function visText(key)
        for _, entry in ipairs(VIS) do
            if entry.key == key then return L[entry.label] end
        end
        return ""
    end
    UIDropDownMenu_Initialize(visibility, function()
        for _, entry in ipairs(VIS) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = L[entry.label]
            info.checked = config().visibility == entry.key
            info.func = function()
                config().visibility = entry.key
                UIDropDownMenu_SetText(visibility, L[entry.label])
                apply()
            end
            UIDropDownMenu_AddButton(info)
        end
    end)

    -- Warning sound for a bubble that turns red (below 33 %). Picking one plays it once.
    local soundLabel = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    soundLabel:SetPoint("TOPLEFT", box, "TOPLEFT", 18, -108)
    soundLabel:SetText(L["Low mana warning sound"])
    local sound = CreateFrame("Frame", nil, box, "UIDropDownMenuTemplate")
    sound:SetPoint("TOPLEFT", box, "TOPLEFT", 190, -100)
    UIDropDownMenu_SetWidth(sound, 150)
    local function labelOf(key)
        for _, entry in ipairs(ns.MANAGO_SOUNDS) do
            if entry.key == key then return L[entry.label] end
        end
        return ""
    end
    UIDropDownMenu_Initialize(sound, function()
        for _, entry in ipairs(ns.MANAGO_SOUNDS) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = L[entry.label]
            info.checked = config().warnSound == entry.key
            info.func = function()
                config().warnSound = entry.key
                UIDropDownMenu_SetText(sound, L[entry.label])
                ns.PlayManaGoSound(entry.key)
            end
            UIDropDownMenu_AddButton(info)
        end
    end)

    local play = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
    play:SetSize(90, 22)
    play:SetPoint("LEFT", sound, "RIGHT", -6, 2)
    play:SetText(L["Play"])
    play:SetScript("OnClick", function() ns.PlayManaGoSound(config().warnSound) end)

    -- Channel (PlaySound's second argument) and volume (% of that channel's own volume setting, see ManaGo.lua).
    local channelLabel = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    channelLabel:SetPoint("TOPLEFT", box, "TOPLEFT", 18, -138)
    channelLabel:SetText(L["Sound channel"])
    local channel = CreateFrame("Frame", nil, box, "UIDropDownMenuTemplate")
    channel:SetPoint("TOPLEFT", box, "TOPLEFT", 190, -130)
    UIDropDownMenu_SetWidth(channel, 150)
    local function channelText(key)
        for _, entry in ipairs(ns.MANAGO_CHANNELS) do
            if entry.key == key then return L[entry.label] end
        end
        return ""
    end
    UIDropDownMenu_Initialize(channel, function()
        for _, entry in ipairs(ns.MANAGO_CHANNELS) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = L[entry.label]
            info.checked = config().warnChannel == entry.key
            info.func = function()
                config().warnChannel = entry.key
                UIDropDownMenu_SetText(channel, L[entry.label])
            end
            UIDropDownMenu_AddButton(info)
        end
    end)

    local volumeLabel = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    volumeLabel:SetPoint("TOPLEFT", box, "TOPLEFT", 18, -168)
    volumeLabel:SetText(L["Sound volume"])
    local volumeValue = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    volumeValue:SetPoint("LEFT", box, "TOPLEFT", 450, -172)
    local volume = CreateFrame("Slider", nil, box, "OptionsSliderTemplate")
    volume:SetPoint("TOPLEFT", box, "TOPLEFT", 200, -169)
    volume:SetSize(240, 16)
    volume:SetMinMaxValues(0, 100)
    volume:SetValueStep(5)
    volume:SetObeyStepOnDrag(true)
    if volume.Low then volume.Low:SetText("") end
    if volume.High then volume.High:SetText("") end
    local loading = false
    volume:SetScript("OnValueChanged", function(_, value)
        if loading then return end
        value = math.max(0, math.min(100, math.floor(value / 5 + 0.5) * 5))
        config().warnVolume = value
        volumeValue:SetText(value .. " %")
    end)

    local hint = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", box, "TOPLEFT", 18, -194)
    hint:SetWidth(600)
    hint:SetJustifyH("LEFT")
    hint:SetText(L["Drag a bubble to move it. Out of combat, hover it for the buttons beside it: add, remove (from bubble 2), resize, bar position and name position. Click the name to pick a character. Right-click locks."])

    refresh = function()
        local c = config()
        enabled:SetChecked(c.enabled == true)
        auto:SetChecked(c.auto == true)
        locked:SetChecked(c.locked == true)
        UIDropDownMenu_SetText(visibility, visText(c.visibility))
        UIDropDownMenu_SetText(sound, labelOf(c.warnSound))
        UIDropDownMenu_SetText(channel, channelText(c.warnChannel))
        loading = true
        volume:SetValue(c.warnVolume or 100)
        loading = false
        volumeValue:SetText((c.warnVolume or 100) .. " %")
    end
    refresh()
    return refresh
end
