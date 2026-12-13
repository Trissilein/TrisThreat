local _, ns = ...
local L = ns.L
ns.ManaGoOptionsHeight = 352
local SOUND_MENU_HEIGHT = 360 -- px: the sound menu scrolls beyond this height

local function config()
    return TrisThreatDB.manaGo
end

-- Hover help, one short line each (shown by ns.AddTooltip from Options.lua; the title is the control's label).
local TIPS = {
    auto = "Adds a bubble for each healer in your group.",
    lock = "Stops dragging and hides the bubble buttons. Right-click a bubble to unlock.",
    reset = "Removes all bubbles and their positions. Other settings stay.",
    visibility = "Shows the bubbles always, only in combat, or only out of combat.",
    zone = "Where the bubbles appear. They always show while this window is open.",
    sound = "Sound played when a healer runs low on mana. Picking one plays it.",
    play = "Plays the chosen sound once.",
    channel = "Which game volume slider the warning follows.",
    volume = "Warning volume as a share of the channel's volume.",
    alarm = "Mana percent below which the warning sounds.",
    speak = "Speaks a warning at the pull when a healer is below the alarm level.",
    speakTest = "Speaks a test warning.",
    text = "Shows a large warning at the pull when a healer is below the alarm level.",
    textTest = "Shows a test warning.",
    callLang = "Language of the line you send to the group when you click a bubble.",
}
-- A dropdown's button takes the mouse, so both get the tip.
local function dropdownTip(dd, title, tip)
    ns.AddTooltip(dd, title, tip)
    if dd.Button then ns.AddTooltip(dd.Button, title, tip) end
end

-- Everything else is set on the bubble itself (drag, hover controls, name menu); see ManaGo.lua.
function ns.BuildManaGoOptions(box)
    local refresh
    local function apply()
        if ns.RefreshManaGo then ns.RefreshManaGo() end
        if refresh then refresh() end
    end

    local function checkBox(key, x, y, field, tip)
        local check = CreateFrame("CheckButton", nil, box, "UICheckButtonTemplate")
        check:SetSize(22, 22)
        check:SetPoint("TOPLEFT", box, "TOPLEFT", x - 2, y + 3)
        local caption = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        caption:SetPoint("TOPLEFT", box, "TOPLEFT", x + 23, y)
        caption:SetText(L[key])
        check:SetHitRectInsets(0, -(caption:GetStringWidth() + 4), 0, 0)
        ns.AddTooltip(check, key, tip)
        check:SetScript("OnClick", function(self)
            config()[field] = self:GetChecked() and true or false
            apply()
        end)
        return check
    end

    local function button(caption, x, y, width, onClick, title, tip)
        local b = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
        b:SetSize(width, 22)
        b:SetPoint("TOPLEFT", box, "TOPLEFT", x, y)
        b:SetText(caption)
        b:SetScript("OnClick", onClick)
        ns.AddTooltip(b, title or caption, tip)
        return b
    end

    -- Slider with a caption and a "value %" readout; the value is rounded to the step and stored in config()[field].
    local function slider(key, y, low, high, step, field, changed, tip)
        local label = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("TOPLEFT", box, "TOPLEFT", 18, y)
        label:SetText(L[key])
        local readout = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        readout:SetPoint("LEFT", box, "TOPLEFT", 450, y - 4)
        local s = CreateFrame("Slider", nil, box, "OptionsSliderTemplate")
        s:SetPoint("TOPLEFT", box, "TOPLEFT", 206, y - 1)
        s:SetSize(234, 16)
        s:SetMinMaxValues(low, high)
        s:SetValueStep(step)
        s:SetObeyStepOnDrag(true)
        if s.Low then s.Low:SetText("") end
        if s.High then s.High:SetText("") end
        ns.AddTooltip(s, key, tip)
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
    local auto = checkBox("Automatically show group healers", 16, -12, "auto", TIPS.auto)
    local locked = checkBox("Lock ManaGo", 310, -12, "locked", TIPS.lock)
    button(L["Reset ManaGo"], 450, -10, 110, function()
        ns.ResetManaGo(config())
        apply()
    end, "Reset ManaGo", TIPS.reset)

    -- Show always, only in combat, or only out of combat (bubbles stay visible while the settings window is open).
    local visLabel = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    visLabel:SetPoint("TOPLEFT", box, "TOPLEFT", 18, -48)
    visLabel:SetText(L["Visibility"])
    local visibility = CreateFrame("Frame", nil, box, "UIDropDownMenuTemplate")
    visibility:SetPoint("TOPLEFT", box, "TOPLEFT", 190, -40)
    UIDropDownMenu_SetWidth(visibility, 220)
    dropdownTip(visibility, "Visibility", TIPS.visibility)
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
    UIDropDownMenu_SetWidth(zone, 220)
    dropdownTip(zone, "Show in", TIPS.zone)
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
    -- stores its key and plays it once; the menu stays open until a click elsewhere, to try several. Groups: Built-in (SOUNDKIT) and SharedMedia (LibSharedMedia-3.0, if present).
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
    sound = button("", 206, -104, 235, function(self)
        if MenuUtil and MenuUtil.CreateContextMenu then
            MenuUtil.CreateContextMenu(self, function(_, root)
                if root.SetScrollMode then pcall(root.SetScrollMode, root, SOUND_MENU_HEIGHT) end
                for _, item in ipairs(choices()) do
                    if item.title then
                        if root.CreateTitle then root:CreateTitle(item.title) end
                    elseif root.CreateRadio then
                        root:CreateRadio(item.text, function() return config().warnSound == item.key end, function()
                            choose(item.key)
                            return MenuResponse and MenuResponse.Refresh -- stay open: try the next sound, a click elsewhere closes it
                        end)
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
                    info.keepShownOnClick = item.key and true or nil
                    UIDropDownMenu_AddButton(info)
                end
            end, "MENU")
            ToggleDropDownMenu(1, nil, legacy, self, 0, 0)
        end
    end, "Low mana warning sound", TIPS.sound)
    local soundText = sound.GetFontString and sound:GetFontString()
    if soundText then
        soundText:SetWidth(220)
        soundText:SetWordWrap(false)
    end
    button(L["Play"], 450, -104, 110, function() ns.PlayManaGoSound(config().warnSound) end, "Play", TIPS.play)

    -- Channel (PlaySound's second argument) and volume (% of that channel's own volume setting, see ManaGo.lua).
    local channelLabel = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    channelLabel:SetPoint("TOPLEFT", box, "TOPLEFT", 18, -138)
    channelLabel:SetText(L["Sound channel"])
    local channel = CreateFrame("Frame", nil, box, "UIDropDownMenuTemplate")
    channel:SetPoint("TOPLEFT", box, "TOPLEFT", 190, -130)
    UIDropDownMenu_SetWidth(channel, 220)
    dropdownTip(channel, "Sound channel", TIPS.channel)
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

    local showVolume = slider("Sound volume", -168, 0, 100, 5, "warnVolume", nil, TIPS.volume)
    local alarm = ns.MANAGO_ALARM
    local showThreshold = slider("Alarm below", -198, alarm.min, alarm.max, alarm.step, "alarmBelow", function()
        if ns.RefreshManaGo then ns.RefreshManaGo() end -- the pulse curve moves with the threshold
    end, TIPS.alarm)

    -- At the pull (start of combat), for readable bubbles below the threshold only. Test: the player as the low healer.
    local speak = checkBox("Speak when a healer is low at the pull", 16, -230, "speakPull", TIPS.speak)
    button(L["Test"], 450, -228, 110, function() ns.TestManaGoSpeech() end, "Test", TIPS.speakTest)
    local warning = checkBox("Show a warning text at the pull", 16, -260, "pullText", TIPS.text)
    button(L["Test"], 450, -258, 110, function() ns.TestManaGoWarning() end, "Test", TIPS.textTest)

    -- Language of the mana line a bubble click sends to the group (the group may not speak the game's language).
    local langLabel = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    langLabel:SetPoint("TOPLEFT", box, "TOPLEFT", 18, -298)
    langLabel:SetText(L["Chat language"])
    local lang = CreateFrame("Frame", nil, box, "UIDropDownMenuTemplate")
    lang:SetPoint("TOPLEFT", box, "TOPLEFT", 190, -290)
    UIDropDownMenu_SetWidth(lang, 220)
    dropdownTip(lang, "Chat language", TIPS.callLang)
    local LANGS = { { key = "en", label = "English" }, { key = "de", label = "Deutsch" } }
    local function langText(key)
        for _, entry in ipairs(LANGS) do
            if entry.key == key then return entry.label end
        end
        return ""
    end
    UIDropDownMenu_Initialize(lang, function()
        for _, entry in ipairs(LANGS) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = entry.label
            info.checked = config().callLang == entry.key
            info.func = function()
                config().callLang = entry.key
                UIDropDownMenu_SetText(lang, entry.label)
            end
            UIDropDownMenu_AddButton(info)
        end
    end)

    local hint = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", box, "TOPLEFT", 18, -326)
    hint:SetWidth(600)
    hint:SetJustifyH("LEFT")
    hint:SetText(L["Drag a bubble to move it; hover it out of combat for its buttons. Click the name to pick a character, right-click to lock."])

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
        UIDropDownMenu_SetText(lang, langText(c.callLang))
        showVolume(c.warnVolume or 100)
        showThreshold(c.alarmBelow or 25)
    end
    refresh()
    return refresh
end
