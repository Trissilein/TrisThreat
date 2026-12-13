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

    -- Label + dropdown for config()[field]; entries are { key, label }. Returns a function that shows the stored value.
    -- localize: labels are game-UI keys for L[] (false: shown as written); after: runs after a pick.
    local function menu(key, y, field, entries, localize, tip, after)
        local label = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("TOPLEFT", box, "TOPLEFT", 18, y)
        label:SetText(L[key])
        local dd = CreateFrame("Frame", nil, box, "UIDropDownMenuTemplate")
        dd:SetPoint("TOPLEFT", box, "TOPLEFT", 190, y + 8)
        UIDropDownMenu_SetWidth(dd, 220)
        dropdownTip(dd, key, tip)
        local function textOf(entry) return localize and L[entry.label] or entry.label end
        UIDropDownMenu_Initialize(dd, function()
            for _, entry in ipairs(entries) do
                local info = UIDropDownMenu_CreateInfo()
                info.text = textOf(entry)
                info.checked = config()[field] == entry.key
                info.func = function()
                    config()[field] = entry.key
                    UIDropDownMenu_SetText(dd, textOf(entry))
                    if after then after() end
                end
                UIDropDownMenu_AddButton(info)
            end
        end)
        return function()
            local shown = ""
            for _, entry in ipairs(entries) do
                if entry.key == config()[field] then shown = textOf(entry) end
            end
            UIDropDownMenu_SetText(dd, shown)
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
    local showVisibility = menu("Visibility", -48, "visibility", { { key = "always", label = "Always" },
        { key = "combat", label = "In Combat" }, { key = "idle", label = "Out of Combat" } }, true, TIPS.visibility, apply)

    -- Where the bubbles show: only in dungeons and raids (default) or everywhere (open settings always show them).
    local showZone = menu("Show in", -78, "zone", { { key = "instance", label = "Dungeons and raids" },
        { key = "everywhere", label = "Everywhere" } }, true, TIPS.zone, apply)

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
    local showChannel = menu("Sound channel", -138, "warnChannel", ns.MANAGO_CHANNELS, true, TIPS.channel)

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
    local showLang = menu("Chat language", -298, "callLang", { { key = "en", label = "English" },
        { key = "de", label = "Deutsch" } }, false, TIPS.callLang)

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
        showVisibility()
        showZone()
        sound:SetText(labelOf(c.warnSound))
        showChannel()
        showLang()
        showVolume(c.warnVolume or 100)
        showThreshold(c.alarmBelow or 25)
    end
    refresh()
    return refresh
end
