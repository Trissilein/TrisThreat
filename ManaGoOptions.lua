local _, ns = ...
local L = ns.L
ns.ManaGoOptionsHeight = 322
local SOUND_MENU_HEIGHT = 360 -- px: the sound menu scrolls beyond this height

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

    local function button(caption, x, y, width, onClick)
        local b = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
        b:SetSize(width, 22)
        b:SetPoint("TOPLEFT", box, "TOPLEFT", x, y)
        b:SetText(caption)
        b:SetScript("OnClick", onClick)
        return b
    end

    -- Slider with a caption and a "value %" readout; the value is rounded to the step and stored in config()[field].
    local function slider(key, y, low, high, step, field, changed)
        local label = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("TOPLEFT", box, "TOPLEFT", 18, y)
        label:SetText(L[key])
        local readout = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        readout:SetPoint("LEFT", box, "TOPLEFT", 450, y - 4)
        local s = CreateFrame("Slider", nil, box, "OptionsSliderTemplate")
        s:SetPoint("TOPLEFT", box, "TOPLEFT", 200, y - 1)
        s:SetSize(240, 16)
        s:SetMinMaxValues(low, high)
        s:SetValueStep(step)
        s:SetObeyStepOnDrag(true)
        if s.Low then s.Low:SetText("") end
        if s.High then s.High:SetText("") end
        local loading = false
        s:SetScript("OnValueChanged", function(_, value)
            if loading then return end
            value = math.max(low, math.min(high, math.floor(value / step + 0.5) * step))
            config()[field] = value
            readout:SetText(value .. " %")
            if changed then changed(value) end
        end)
        return function(value) -- shows a stored value without writing it back
            loading = true
            s:SetValue(value)
            loading = false
            readout:SetText(value .. " %")
        end
    end

    -- The on/off switch of the feature is in the section header (Options.lua).
    local auto = checkBox("Automatically show group healers", 16, -12, "auto")
    local locked = checkBox("Lock ManaGo", 310, -12, "locked")
    button(L["Reset ManaGo"], 450, -10, 150, function()
        ns.ResetManaGo(config())
        apply()
    end)

    -- Show always, only in combat, or only out of combat (bubbles stay visible while the settings window is open).
    local visLabel = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    visLabel:SetPoint("TOPLEFT", box, "TOPLEFT", 18, -48)
    visLabel:SetText(L["Visibility"])
    local visibility = CreateFrame("Frame", nil, box, "UIDropDownMenuTemplate")
    visibility:SetPoint("TOPLEFT", box, "TOPLEFT", 190, -40)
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

    -- Where the bubbles show: only in dungeons and raids (default) or everywhere (open settings always show them).
    local zoneLabel = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    zoneLabel:SetPoint("TOPLEFT", box, "TOPLEFT", 18, -78)
    zoneLabel:SetText(L["Show in"])
    local zone = CreateFrame("Frame", nil, box, "UIDropDownMenuTemplate")
    zone:SetPoint("TOPLEFT", box, "TOPLEFT", 190, -70)
    UIDropDownMenu_SetWidth(zone, 150)
    local ZONES = { { key = "instance", label = "Dungeons and raids" }, { key = "everywhere", label = "Everywhere" } }
    local function zoneText(key)
        for _, entry in ipairs(ZONES) do
            if entry.key == key then return L[entry.label] end
        end
        return ""
    end
    UIDropDownMenu_Initialize(zone, function()
        for _, entry in ipairs(ZONES) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = L[entry.label]
            info.checked = config().zone == entry.key
            info.func = function()
                config().zone = entry.key
                UIDropDownMenu_SetText(zone, L[entry.label])
                apply()
            end
            UIDropDownMenu_AddButton(info)
        end
    end)

    -- Warning sound: a button that opens a scrolling menu (the list can hold hundreds of shared sounds). Picking one
    -- stores its key and plays it once. Groups: Built-in (SOUNDKIT) and SharedMedia (LibSharedMedia-3.0, if present).
    local soundLabel = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    soundLabel:SetPoint("TOPLEFT", box, "TOPLEFT", 18, -108)
    soundLabel:SetText(L["Low mana warning sound"])
    local function labelOf(key) -- a vanished shared sound reads as None (and plays nothing)
        local entry = ns.ResolveManaGoSound(key)
        if not entry then return L["None"] end
        return entry.shared and entry.label or L[entry.label]
    end
    local sound
    local function choose(key)
        config().warnSound = key
        sound:SetText(labelOf(key))
        ns.PlayManaGoSound(key)
    end
    local function choices()
        local list = { { title = L["Built-in"] } }
        for _, entry in ipairs(ns.MANAGO_SOUNDS) do list[#list + 1] = { text = L[entry.label], key = entry.key } end
        local shared = ns.GetManaGoSharedSounds()
        if #shared > 0 then
            list[#list + 1] = { title = L["SharedMedia"] }
            for _, name in ipairs(shared) do list[#list + 1] = { text = name, key = "lsm:" .. name } end
        end
        return list
    end
    local legacy
    sound = button("", 206, -104, 165, function(self)
        if MenuUtil and MenuUtil.CreateContextMenu then
            MenuUtil.CreateContextMenu(self, function(_, root)
                if root.SetScrollMode then pcall(root.SetScrollMode, root, SOUND_MENU_HEIGHT) end
                for _, item in ipairs(choices()) do
                    if item.title then
                        if root.CreateTitle then root:CreateTitle(item.title) end
                    elseif root.CreateRadio then
                        root:CreateRadio(item.text, function() return config().warnSound == item.key end, function() choose(item.key) end)
                    else
                        root:CreateButton(item.text, function() choose(item.key) end)
                    end
                end
            end)
        elseif ToggleDropDownMenu then -- no modern menu: the old dropdown, same entries, no scrolling
            legacy = legacy or CreateFrame("Frame", nil, box, "UIDropDownMenuTemplate")
            UIDropDownMenu_Initialize(legacy, function()
                for _, item in ipairs(choices()) do
                    local info = UIDropDownMenu_CreateInfo()
                    info.text = item.title or item.text
                    info.isTitle, info.notCheckable = item.title and true or nil, item.title and true or nil
                    info.checked = item.key and config().warnSound == item.key
                    info.func = item.key and function() choose(item.key) end or nil
                    UIDropDownMenu_AddButton(info)
                end
            end, "MENU")
            ToggleDropDownMenu(1, nil, legacy, self, 0, 0)
        end
    end)
    local soundText = sound.GetFontString and sound:GetFontString()
    if soundText then
        soundText:SetWidth(150)
        soundText:SetWordWrap(false)
    end
    button(L["Play"], 380, -104, 90, function() ns.PlayManaGoSound(config().warnSound) end)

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

    local showVolume = slider("Sound volume", -168, 0, 100, 5, "warnVolume")
    local alarm = ns.MANAGO_ALARM
    local showThreshold = slider("Alarm below", -198, alarm.min, alarm.max, alarm.step, "alarmBelow", function()
        if ns.RefreshManaGo then ns.RefreshManaGo() end -- the pulse curve moves with the threshold
    end)

    -- At the pull (start of combat), for readable bubbles below the threshold only. Test: the player as the low healer.
    local speak = checkBox("Speak when a healer is low at the pull", 16, -230, "speakPull")
    button(L["Test"], 440, -228, 90, function() ns.TestManaGoSpeech() end)
    local warning = checkBox("Show a warning text at the pull", 16, -260, "pullText")
    button(L["Test"], 440, -258, 90, function() ns.TestManaGoWarning() end)

    local hint = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", box, "TOPLEFT", 18, -292)
    hint:SetWidth(600)
    hint:SetJustifyH("LEFT")
    hint:SetText(L["Drag a bubble to move it. Out of combat, hover it for the buttons beside it: add, remove, resize, bar position and name position. Click the name to pick a character. Right-click locks."])

    refresh = function()
        local c = config()
        auto:SetChecked(c.auto == true)
        locked:SetChecked(c.locked == true)
        speak:SetChecked(c.speakPull == true)
        warning:SetChecked(c.pullText ~= false)
        UIDropDownMenu_SetText(visibility, visText(c.visibility))
        UIDropDownMenu_SetText(zone, zoneText(c.zone))
        sound:SetText(labelOf(c.warnSound))
        UIDropDownMenu_SetText(channel, channelText(c.warnChannel))
        showVolume(c.warnVolume or 100)
        showThreshold(c.alarmBelow or 25)
    end
    refresh()
    return refresh
end
