local addonName, ns = ...
local L = ns.L

local ICON = "Interface\\AddOns\\TrisThreat\\Assets\\TrisThreatIcon.tga"
local launcher
local MINIMAP_BUTTON = "LibDBIcon10_" .. addonName

local function openSettings()
    if ns.ToggleOptions then ns.ToggleOptions() end
end

-- Broker text: "Tank · Relative" (the bar scaling only counts for tanks), "Damage", "Healer", or "Off". A trailing "*"
-- marks a role set by hand; the tooltip spells out detected vs. set by hand.
local ROLE_NAME = { tank = "Tank", damage = "Damage", healer = "Healer" }
function ns.BrokerText()
    local db = TrisThreatDB
    if not (db and ns.RoleModeText) then return "" end
    if db.enabled == false then return L["Off"] end
    local _, manual, role = ns.RoleModeText()
    local text = L[ROLE_NAME[role] or "Damage"] .. (manual and "*" or "")
    if role == "tank" then
        text = text .. " · " .. L[db.threatScale == "relative" and "Relative" or "Absolute"]
    end
    return text
end

local function addTooltipLines(tooltip)
    tooltip:AddLine("TrisThreat", 1, 0.82, 0.2)
    if TrisThreatDB and ns.RoleModeText then
        local text, _, _, reason = ns.RoleModeText()
        tooltip:AddLine(L[text] .. " (" .. L[reason] .. ")", 1, 1, 1)
        tooltip:AddLine(L["Mode"] .. ": " .. ns.BrokerText(), 0.85, 0.88, 0.94)
    end
    tooltip:AddLine(L["Click: open settings"], 0.85, 0.88, 0.94)
end

-- AddonCompartment callbacks named in the TOCs. Arguments are optional and checked before use.
function TrisThreat_OnAddonCompartmentClick() openSettings() end

function TrisThreat_OnAddonCompartmentEnter(_, frame)
    if not GameTooltip then return end
    if type(frame) == "table" and frame.GetObjectType then
        GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
    else
        GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR")
    end
    addTooltipLines(GameTooltip)
    GameTooltip:Show()
end

function TrisThreat_OnAddonCompartmentLeave()
    if GameTooltip then GameTooltip:Hide() end
end

-- Shows the current mode on the broker (Titan Panel text) and in the options window title.
local shownMode, shownText
function ns.UpdateModeDisplay()
    if not (TrisThreatDB and ns.RoleModeText) then return end
    local text, manual = ns.RoleModeText()
    local label = L[text] .. (manual and "*" or "")
    local broker = ns.BrokerText()
    if broker ~= shownText then
        shownText = broker
        if launcher then launcher.text = broker end
    end
    if label == shownMode then return end
    shownMode = label
    if ns.OnModeChanged then ns.OnModeChanged(label) end
end

function ns.ApplyMinimap()
    local icon = LibStub and LibStub("LibDBIcon-1.0", true)
    if not (icon and launcher and TrisThreatDB) then return end
    if TrisThreatDB.minimap.hide then icon:Hide(addonName) else icon:Show(addonName) end
end

local function onClick(frame, button)
    -- Right-click on the minimap button hides it; Titan and other displays keep their own menus.
    if button == "RightButton" and type(frame) == "table" and frame.GetName and frame:GetName() == MINIMAP_BUTTON then
        TrisThreatDB.minimap.hide = true
        ns.ApplyMinimap()
        if ns.RefreshOptions then ns.RefreshOptions() end
        print("|cffe0ad3dTrisThreat|r: " .. L["Right-click the minimap icon to hide it. Bring it back under Show minimap icon in the settings."])
        return
    end
    openSettings()
end

-- Titan Panel: one menu category for all Tris addons, added by whichever of them comes first.
local function addTitanCategory()
    local keys = TITAN_PANEL_BUTTONS_PLUGIN_CATEGORY
    if not keys or tContains(keys, "Tris") then return end
    local titan = LibStub("AceLocale-3.0"):GetLocale("Titan", true)
    keys[#keys + 1] = "Tris"
    titan["TITAN_PANEL_MENU_CATEGORIES"][#keys] = "Tris"
end

local function register()
    if launcher or not LibStub or not TrisThreatDB then return end
    local broker = LibStub("LibDataBroker-1.1", true)
    if not broker then return end
    addTitanCategory()
    launcher = broker:NewDataObject(addonName, {
        -- A data source so Titan Panel and other displays show the current mode next to the icon.
        type = "data source",
        label = "TrisThreat",
        text = ns.BrokerText(),
        tocname = addonName,
        category = "Tris", -- Titan Panel menu
        icon = ICON,
        OnClick = onClick,
        OnTooltipShow = addTooltipLines,
    })
    shownText = nil -- the object is new: write the text even if it did not change
    ns.UpdateModeDisplay()
    local dbIcon = LibStub("LibDBIcon-1.0", true)
    if dbIcon then dbIcon:Register(addonName, launcher, TrisThreatDB.minimap) end
end

-- Titan Panel drops text changes made before its own PLAYER_ENTERING_WORLD setup (TitanLDB.lua TitanLDBTextUpdate),
-- and LDB only fires on a changed value: re-send the text once after the world is up.
local function resendText()
    if not launcher then return end
    local text = ns.BrokerText()
    launcher.text = ""
    launcher.text = text
    shownText = text
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then register(); return end
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    if C_Timer and C_Timer.After then C_Timer.After(1, resendText) else resendText() end
end)
