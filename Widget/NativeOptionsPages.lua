-- Native options: individual pages (general, type, fishing, chat, profiles).
local ADDON_NAME, PRIVATE_TABLE = ...
local addon = AutoLooter
local UI = addon.NativeOptions
local H = UI.H
local infoFor, read, childPath, ordered, keys = H.infoFor, H.read, H.childPath, H.ordered, H.keys
local unpack = unpack or table.unpack

local generalToggleOrder = {
    enable = 1, auctionatorIntegration = 2,
    autoConfirmRoll = 3, close = 4,
    lootEarly = 5, ignoreBop = 6,
    lootAll = 7, lootQuest = 8,
    showMinimap = 9,
}
function UI:RenderGeneral(info)
    local toggles, price, priceFloor, priceStack, rarity, remaining = {}, nil, nil, nil, nil, {}
    for _, child in ipairs(ordered(info.option.args, info)) do
        if child[#child] == "pricePerStack" and child.option.type == "toggle" then
            priceStack = child
        elseif child[#child] == "priceAppliesToAll" and child.option.type == "toggle" then
            -- Belongs under the price slider, not in the general switch grid.
            priceFloor = child
        elseif child.option.type == "toggle" then
            toggles[#toggles + 1] = child
        elseif child[#child] == "priceGroup" and child.option.args and child.option.args.price then
            price = infoFor(childPath(child, "price"))
        elseif child[#child] == "rarity" and child.option.type == "multiselect" then
            rarity = child
        else
            remaining[#remaining + 1] = child
        end
    end

    -- Fix column positions by option key, independent of translated labels.
    table.sort(toggles, function(a, b)
        local ak, bk = a[#a], b[#b]
        local ao, bo = generalToggleOrder[ak] or 100, generalToggleOrder[bk] or 100
        if ao ~= bo then return ao < bo end
        return ak < bk
    end)
    local toggleEntries = {}
    for _, child in ipairs(toggles) do toggleEntries[#toggleEntries + 1] = { info = child } end
    self:ToggleGrid(toggleEntries)
    if addon.db.profile.lootAll then
        self:Text(LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)["Loot all status"])
    end
    self.y = self.y + 14

    if price then
        self:Text(read(infoFor({ "general", "priceGroup" }), "name"), true)
        self:Render(price, true)
        if priceStack then self:Toggle(priceStack) end
        if priceFloor then self:Toggle(priceFloor) end
        self.y = self.y + 10
    end

    if rarity then
        self:Text(read(rarity, "name"), true)
        local entries, values = {}, read(rarity, "values") or {}
        for _, key in ipairs(keys(values)) do entries[#entries + 1] = { info = rarity, key = key, text = values[key] } end
        self:ToggleGrid(entries, 40)
        self.y = self.y + 8
    end

    -- Same purpose as the loot-all note: say up front that the minimum price
    -- does not limit the other collection rules unless it is applied to them.
    local profile = addon.db.profile
    if profile.price > 0 and not profile.priceAppliesToAll and not profile.lootAll then
        local rarityModule, typeModule = addon:GetModule("Rarity", true), addon:GetModule("Type", true)
        if (rarityModule and rarityModule:IsEnabled()) or (typeModule and typeModule:IsEnabled()) then
            self:Text(LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)["Price scope status"])
        end
    end

    self:RenderChildren(remaining)
end

function UI:Select(path)
    self.path = { unpack(path) }
    for i = 1, #path - 1 do self.expanded[table.concat(path, "\001", 1, i)] = true end
    self.content:SetVerticalScroll(0)
    self:Refresh()
end

function UI:RenderType(info)
    local categories = {}
    for _, child in ipairs(ordered(info.option.args, info)) do
        if child.option.type == "group" and not child.option.inline then categories[#categories + 1] = child end
    end
    local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)
    if info.option.args.ignoreGreys then self:Toggle(infoFor({ "type", "ignoreGreys" })) end
    self.y = self.y + 10
    local selected
    for _, category in ipairs(categories) do
        if category[#category] == self.selectedItemCategory then selected = category; break end
    end
    selected = selected or categories[1]
    if selected then
        self.selectedItemCategory = selected[#selected]
        local row = self:Acquire("select")
        row.Label:SetText(L["Item category"])
        row.Control:ClearAllPoints()
        row.Control:SetPoint("TOPLEFT", 0, -25)
        row.Control:SetEnabled(true)
        row.Control:SetDefaultText(L["Item category"])
        row.Control:SetScript("OnEnter", nil)
        row.Control:SetScript("OnLeave", nil)
        row.Control:SetupMenu(function(_, root)
            root:SetScrollMode(320)
            for _, category in ipairs(categories) do
                local key = category[#category]
                local name = tostring(read(category, "name")):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                root:CreateRadio(name, function() return self.selectedItemCategory == key end, function()
                    self.selectedItemCategory = key
                    self.content:SetVerticalScroll(0)
                    self:QueueRefresh()
                end)
            end
        end)
        row:SetHeight(64)
        self.y = self.y + 64
        local actions = {}
        for _, child in ipairs(ordered(selected.option.args, selected)) do
            if child.option.type == "execute" then actions[#actions + 1] = child else self:Render(child) end
        end
        self:ActionGrid(actions)
    end
    self.y = self.y + 16
    local maintenance = self:Acquire("execute")
    maintenance.Label:Hide()
    maintenance.Control:SetText((self.typeMaintenance and "- " or "+ ") .. L["Advanced options"])
    maintenance.Control:SetWidth(280)
    maintenance.Control:SetEnabled(true)
    maintenance.Control:SetScript("OnEnter", nil)
    maintenance.Control:SetScript("OnLeave", nil)
    maintenance.Control:SetScript("OnClick", function()
        self.typeMaintenance = not self.typeMaintenance
        self:QueueRefresh()
    end)
    maintenance:SetHeight(34)
    self.y = self.y + 34
    if self.typeMaintenance then
        local actions = {}
        for _, key in ipairs({ "removeAll", "removeOld" }) do
            if info.option.args[key] then actions[#actions + 1] = infoFor({ "type", key }) end
        end
        self:ActionGrid(actions)
        if info.option.args.oldEntries then self:RenderMulti(infoFor({ "type", "oldEntries" })) end
    end
end

function UI:RenderListPage(info)
    local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)
    self:Text(L["List add instructions"])
    for _, child in ipairs(ordered(info.option.args, self.path)) do
        if child[#child] ~= "info" and child[#child] ~= "remove" then self:Render(child) end
    end
end

function UI:RenderFishing()
    local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)
    local gate = addon:GetModule("FishingIgnore")
    local fishing = addon:GetModule("Fishing")
    local values = { general = L["Use general filters"], all = L["Loot everything while Fishing"],
        whitelist = L["Loot only whitelisted items while Fishing"], none = L["Don't loot anything while Fishing"] }
    local info = { "fishing", "mode", option = {
        type = "select", name = L["Fishing mode"], values = values,
        valueOrder = { "general", "all", "whitelist", "none" },
        get = function()
            if gate.db.profile.enableModule then return "none" end
            if gate.db.profile.lootWhitelistOnly then return "whitelist" end
            if fishing.db.profile.enableFishingLoot then return "all" end
            return "general"
        end,
        set = function(_, value)
            if value == "general" then
                gate:SetFishingMode("none", false)
                gate:SetFishingMode("whitelist", false)
                gate:SetFishingMode("all", false)
            else gate:SetFishingMode(value, true) end
        end,
        desc = L["Fishing mode help"],
    } }
    self:Render(info)
    self:Text(L["Fishing mode help"])
end

function UI:RenderChat(info)
    local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)
    local args = info.option.args
    if args.printoutChatFrame then
        local target = infoFor({ "chat", "printoutChatFrame" })
        local values = {}
        for key, name in pairs(read(target, "values") or {}) do
            local normalized = tostring(name):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
            if normalized ~= "voice" and normalized ~= "combat log"
                and name ~= VOICE_CHAT and name ~= COMBAT_LOG then values[key] = name end
        end
        self:RenderMulti(target, values, L["Destinations"])
    end
    self:Text(L["Messages"], true)
    local messages = {}
    for _, key in ipairs({ "printout", "printLoginCommands" }) do
        if args[key] then messages[#messages + 1] = { info = infoFor({ "chat", key }) } end
    end
    if args.chatLootGroup then
        for _, key in ipairs({ "printItemsYouReceive", "printItemsOthersReceive" }) do
            if args.chatLootGroup.args[key] then
                messages[#messages + 1] = { info = infoFor({ "chat", "chatLootGroup", key }) }
            end
        end
    end
    self:ToggleGrid(messages)
    if args.chatLootGroup and args.chatLootGroup.args.printItemsReceivedDelay then
        self:Render(infoFor({ "chat", "chatLootGroup", "printItemsReceivedDelay" }))
    end
    self:Text(L["Format"], true)
    local formats = {}
    for _, key in ipairs({ "printoutIconOnly", "printoutReason" }) do
        if args[key] then formats[#formats + 1] = { info = infoFor({ "chat", key }) } end
    end
    self:ToggleGrid(formats)
end

function UI:RenderProfiles(info)
    local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)
    local profileNames = { choose = "Existing profiles", new = "New profile", copyfrom = "Copy from profile",
        reset = "Reset profile", delete = "Delete profile" }
    local function renderProfileOption(key)
        local child = infoFor({ "profile", key })
        -- Keep AceDB callbacks intact while translating only this native view.
        child.option = setmetatable({ name = L[profileNames[key]], desc = false,
            confirm = key == "delete" and L["Delete profile confirmation"] or child.option.confirm }, { __index = child.option })
        self:Render(child)
    end
    self:Text(L["Profile"] .. ": |cffffd100" .. addon.db:GetCurrentProfile() .. "|r")
    local localization = PRIVATE_TABLE.Localization
    local languageValues = { client = L["Client Language"] }
    for code, name in pairs(localization.languages) do languageValues[code] = name end
    self:Render({ "profile", "language", option = {
        type = "select", name = L["Addon Language"], values = languageValues,
        valueOrder = localization.order, desc = L["Addon language help"],
        get = function()
            local value = addon.db.global.language
            return localization:IsSupportedPreference(value) and value or "client"
        end,
        set = function(_, value)
            if localization:IsSupportedPreference(value) then addon.db.global.language = value end
        end,
    } })
    self:Render({ "profile", "applyLanguage", option = {
        type = "execute", name = L["Apply language and reload UI"],
        disabled = function() return not localization:RequiresReload(addon.db.global.language) end,
        func = function() ReloadUI() end,
    } })
    for _, key in ipairs({ "choose", "new", "copyfrom" }) do
        if info.option.args[key] then renderProfileOption(key) end
    end
    self.y = self.y + 10
    local row = self:Acquire("execute")
    row.Label:Hide()
    row.Control:SetWidth(280)
    row.Control:SetText((self.profileMaintenance and "- " or "+ ") .. L["Profile maintenance"])
    row.Control:SetEnabled(true)
    row.Control:SetScript("OnEnter", nil)
    row.Control:SetScript("OnLeave", nil)
    row.Control:SetScript("OnClick", function()
        self.profileMaintenance = not self.profileMaintenance
        self:QueueRefresh()
    end)
    row:SetHeight(34)
    self.y = self.y + 34
    if self.profileMaintenance then
        self:Text(L["Profile maintenance help"])
        for _, key in ipairs({ "reset", "delete" }) do
            if info.option.args[key] then renderProfileOption(key) end
        end
    end
end

