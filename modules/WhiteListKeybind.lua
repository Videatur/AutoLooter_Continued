--[[
    AutoLooter Whitelist Keybind Module
    Adds the item currently under the mouse cursor to the active whitelist.
    Uses a temporary override so permanent player bindings are never changed.
]]

local ADDON_NAME, PRIVATE_TABLE = ...

local L = LibStub("AceLocale-3.0"):GetLocale("AutoLooter")
local ListHelper = PRIVATE_TABLE.ListHelper

local AutoLooter = LibStub("AceAddon-3.0"):GetAddon("AutoLooter")
local module = AutoLooter:NewModule("WhiteListKeybind", "AceEvent-3.0")
local bindingEvents = {
    "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_LOGOUT",
}

function module:OnInitialize()
    AutoLooter.db.profile.whitelistKey = AutoLooter.db.profile.whitelistKey or ""
    for _, event in ipairs({ "OnProfileChanged", "OnProfileCopied", "OnProfileReset" }) do
        AutoLooter.db.RegisterCallback(self, event, self.Refresh, self)
    end
end

function module:OnEnable()
    if InCombatLockdown() then
        if not self.pending then
            self.pending = CreateFrame("Frame")
            self.pending:RegisterEvent("PLAYER_REGEN_ENABLED")
            self.pending:SetScript("OnEvent", function(frame)
                frame:UnregisterAllEvents()
                self.pending = nil
                self:InitializeBinding()
            end)
        end
        return
    end
    self:InitializeBinding()
end

function module:OnDisable()
    self:StopListening()
    if self.pending then
        self.pending:UnregisterAllEvents()
        self.pending = nil
    end
    if self.frame then
        self.frame:UnregisterAllEvents()
        if not InCombatLockdown() then ClearOverrideBindings(self.frame) end
    end
end

function module:InitializeBinding()
    if not self.frame then
        local frame = CreateFrame("Frame", ADDON_NAME .. "WhiteListKeybind", UIParent, "SecureHandlerStateTemplate")
        self.frame = frame
        -- Secure state removes the temporary override even if combat starts
        -- before an insecure handler can clear it.
        frame:SetAttribute(
            "_onstate-combat",
            [[
            if newstate == "combat" then
                self:ClearBindings()
            end
        ]]
        )
        RegisterStateDriver(frame, "combat", "[combat] combat; idle")
        frame:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_LOGOUT" then
                self:StopListening()
            else
                self:Refresh()
            end
        end)

        local buttonName = ADDON_NAME .. "WhiteListKeybindButton"
        local button = CreateFrame("Button", buttonName, frame)
        self.button = button
        button:RegisterForClicks("AnyDown")
        button:Hide()
        button:SetScript("OnClick", function() self:AddHoveredItem() end)
    end
    for _, event in ipairs(bindingEvents) do self.frame:RegisterEvent(event) end
    self:Refresh()
end

function module:Refresh()
    if not self.frame or not self:IsEnabled() or InCombatLockdown() or self.capturing then
        return
    end
    ClearOverrideBindings(self.frame)
    local key = AutoLooter.db.profile.whitelistKey
    if key and key ~= "" then
        SetOverrideBindingClick(self.frame, false, key, self.button:GetName(), "LeftButton")
    end
end

function module:SetKey(key)
    if type(key) ~= "string" or key == "ESCAPE" then return false end
    AutoLooter.db.profile.whitelistKey = key
    self:Refresh()
    self:RefreshOptions()
    return true
end

function module:GetKeyText()
    local key = AutoLooter.db.profile.whitelistKey
    if key and key ~= "" then
        return GetBindingText and GetBindingText(key) or key
    end
    return L["Not Bound"]
end

function module:RefreshOptions()
    if AutoLooter.NativeOptions then AutoLooter.NativeOptions:QueueRefresh() end
end

function module:AddHoveredItem()
    if InCombatLockdown() then return end
    local name, link = GameTooltip:GetItem()
    if not link and (not name or name == "") then
        UIErrorsFrame:AddMessage(L["Hover an item to add it to the whitelist"], 1, .82, 0)
        return
    end
    ListHelper.AddItem(link or name, AutoLooter.db.profile.items)
    local whitelist = AutoLooter:GetModule("WhiteList")
    if whitelist then whitelist:UpdateState() end
end

function module:StopListening()
    local wasListening = self.capturing == true
    self.capturing = false
    if self.listener then self.listener:Hide() end
    self:Refresh()
    if wasListening then self:RefreshOptions() end
end

function module:ProcessInput(input)
    if not self.capturing then return end
    if input == "ESCAPE" then
        self:StopListening()
        return
    end
    if GetBindingFromClick and GetBindingFromClick(input) == "SCREENSHOT" then
        RunBinding("SCREENSHOT")
        return
    end
    local key = GetConvertedKeyOrButton and GetConvertedKeyOrButton(input)
    if not key or (IsKeyPressIgnoredForBinding and IsKeyPressIgnoredForBinding(key)) then return end
    if CreateKeyChordStringUsingMetaKeyState then
        key = CreateKeyChordStringUsingMetaKeyState(key)
    end
    self:SetKey(key)
    self:StopListening()
end

function module:StartListening()
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage(L["Change the keybind after combat"], 1, .82, 0)
        return
    end
    if self.capturing then
        self:StopListening()
        return
    end
    if not self.listener then
        local listener = CreateFrame("Frame", nil, UIParent)
        self.listener = listener
        listener:SetAllPoints(UIParent)
        listener:SetFrameStrata("TOOLTIP")
        listener:EnableKeyboard(true)
        listener:SetPropagateKeyboardInput(false)
        listener:EnableMouse(true)
        listener:EnableMouseWheel(true)
        listener:SetScript("OnKeyDown", function(_, key) self:ProcessInput(key) end)
        listener:SetScript("OnMouseWheel", function(_, delta)
            self:ProcessInput(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
        end)
        listener:SetScript("OnMouseDown", function(_, button)
            if button == "LeftButton" then
                self:StopListening()
            elseif button == "RightButton" then
                self:SetKey("")
                self:StopListening()
            else
                self:ProcessInput(button)
            end
        end)
        listener:RegisterEvent("PLAYER_REGEN_DISABLED")
        listener:RegisterEvent("PLAYER_LOGOUT")
        listener:SetScript("OnEvent", function() self:StopListening() end)
    end
    self.capturing = true
    self:Refresh()
    if SettingsTooltip then SettingsTooltip:Hide() end
    self.listener:Show()
    self:RefreshOptions()
end
