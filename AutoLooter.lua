--[[
    AutoLooter Main
    Core addon logic: loot filtering, module iteration, event handling, and slash commands.
    Maintained by Videatur; original author Eliote.
]]

local ADDON_NAME, PRIVATE_TABLE = ...

-- Upvalue frequently-used globals
local type = type
local pairs = pairs
local ipairs = ipairs
local tostring = tostring
local select = select
local table_insert = table.insert
local table_concat = table.concat
local pcall = pcall

local GetAddOnMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
local MOD_VERSION = GetAddOnMetadata(ADDON_NAME, "Version")

---@class AutoLooter
AutoLooter = LibStub("AceAddon-3.0"):NewAddon("AutoLooter", "AceEvent-3.0")
local events = LibStub("CallbackHandler-1.0"):New(AutoLooter)

local L = LibStub("AceLocale-3.0"):GetLocale("AutoLooter")

---@type Util
local Util = PRIVATE_TABLE.Util
local Color = PRIVATE_TABLE.Color

AutoLooter.GetNumLootItems = GetNumLootItems
AutoLooter.GetLootSlotType = GetLootSlotType
-- Normalised to the Retail signature:
--   icon, name, quantity, currencyID, rarity, locked, isQuestItem, questId, isActive
-- Older Classic clients return 8 values (no currencyID); detect and shift.
local rawGetLootSlotInfo = GetLootSlotInfo or (C_Loot and C_Loot.GetLootSlotInfo)
local function normalizeSlot(n, icon, name, qty, a, b, c, d, e, f)
    if n <= 8 then
        -- icon, name, qty, rarity, locked, isQuest, questId, isActive
        return icon, name, qty, nil, a, b, c, d, e
    end
    return icon, name, qty, a, b, c, d, e, f
end
function AutoLooter.GetLootSlotInfo(index)
    if not rawGetLootSlotInfo then return end
    local function pack(...) return normalizeSlot(select("#", ...), ...) end
    return pack(rawGetLootSlotInfo(index))
end
AutoLooter.GetLootSlotLink = GetLootSlotLink
AutoLooter.LootSlot = LootSlot
AutoLooter.ConfirmLootSlot = ConfirmLootSlot

-- ============================================================================
-- CHAT OUTPUT
-- ============================================================================

local chatCache = {}
local function findChatFrame(name)
    if name == -1 then return DEFAULT_CHAT_FRAME end

    local chat = chatCache[name]
    if chat then return chat end

    local found
    for i = 1, NUM_CHAT_WINDOWS do
        local chatName = GetChatWindowInfo(i)
        if chatName then
            local chatFrame = _G["ChatFrame" .. i]
            chatCache[chatName] = chatFrame

            if chatName == name then
                found = chatFrame
            end
        end
    end

    return found
end

local function filterChatFrame(namesMap)
    local frames = {}
    for k, selected in pairs(namesMap) do
        if selected then
            local frame = findChatFrame(k)
            if frame then
                table_insert(frames, frame)
            end
        end
    end
    return frames
end

function AutoLooter.print(...)
    local chatFrames = filterChatFrame(AutoLooter.db.char.chatFrameNames)
    if #chatFrames == 0 then return end

    local args = {}
    for i = 1, select("#", ...) do
        args[i] = tostring(select(i, ...))
    end
    local out = table_concat(args)

    for i, chatFrame in ipairs(chatFrames) do
        chatFrame:AddMessage(Color.WHITE .. "[" .. Color.BLUE .. "AL" .. Color.WHITE .. "]|r|r|r " .. out)
    end
end

-- ============================================================================
-- ADDON STATE MANAGEMENT
-- ============================================================================

local function LoadState()
    if AutoLooter.db.profile.enable then
        AutoLooter:Enable()
    else
        AutoLooter:Disable()
    end
end

function AutoLooter.Toggle(bool)
    AutoLooter.db.profile.enable = Util.GetBoolean(bool, not AutoLooter.db.profile.enable)
    LoadState()
end

function AutoLooter:ReloadOptions(onInit)
    if onInit == "OnInitialization" then
        self:SetEnabledState(self.db.profile.enable)
    else
        LoadState()
        -- A new profile may use a different "Fast loot" value; Enable() is a
        -- no-op when already enabled, so refresh the loot events here.
        if self:IsEnabled() then self:RegisterLootEvents() end
    end
end

-- ============================================================================
-- OPTIONS / PROFILE SETUP
-- ============================================================================

function AutoLooter:CreateProfile()
    self.options = {
        type = "group",
        name = "AutoLooter",
        args = {
            config = {
                type = "execute",
                name = L["Show/Hide UI"],
                func = function() AutoLooter:ToggleOptions() end,
                hidden = true,
            },
            general = {
                order = 0,
                name = L["General"],
                type = "group",
                args = {},
            },
        },
    }

    self.options.args.profile = LibStub("AceDBOptions-3.0"):GetOptionsTable(self.db)
    self.options.args.profile.name = L["Profiles"]
    self.options.args.profile.order = -1
    -- Hints for the native view (it cannot rely on option names).
    local profileArgs = self.options.args.profile.args or {}
    if profileArgs.reset then profileArgs.reset.arg = { profileReset = true } end
    if profileArgs.new then profileArgs.new.arg = { createButton = true } end

    for _, module in AutoLooter:IterateModules() do
        if module.GetOptions then
            Util.mergeTable(self.options.args, module:GetOptions())
        end
    end

    local AceConfig = LibStub("AceConfig-3.0")
    AceConfig:RegisterOptionsTable("AutoLooter", self.options, { "al", "autolooter", "atl" })

    self:RegisterOptionsPanel()

    -- Preserve AceConfig text commands, but open the native view for bare aliases.
    for _, alias in ipairs({ "al", "autolooter", "atl" }) do
        local command = "ACECONSOLE_" .. alias:upper()
        local handler = SlashCmdList[command]
        SlashCmdList[command] = function(input, editBox)
            if not input or input:match("^%s*$") then self:ToggleOptions()
            elseif handler then handler(input, editBox) end
        end
    end
end

local function registerResetCacheOn(module, func)
    local original = module[func]
    module[func] = function(...)
        AutoLooter:ResetModulesCache()
        if original then return original(...) end
    end
end

-- ============================================================================
-- INITIALIZATION
-- ============================================================================

function AutoLooter:OnInitialize()
    -- On some Classic branches LE_EXPANSION_LEVEL_CURRENT can be nil; guard it.
    local isDragonFlight = Util.IsDragonflight()
    local defaults = {
        profile = {
            items = {},
            whitelistKey = "",
            ignore = {},
            alert = {},
            enable = true,
            printout = true,
            printoutIgnored = false,
            printoutType = false,
            lootAll = false,
            lootQuest = true,
            close = false,
            rarity = 2,
            price = 40000,
            priceAppliesToAll = false,
            pricePerStack = false,
            auctionatorIntegration = false,
            alertSound = "Sound/creature/Murloc/mMurlocAggroOld.ogg",
            typeTable = {},
            ignoreGreys = false,
            autoConfirmRoll = false,
            minimap = { hide = false },
            ignoreBop = false,
            printoutReason = true,
            lootEarly = not isDragonFlight,
            printCommandsAtLogin = false,
        },
        global = {
            fishItems = {},
            language = "client",
        },
        char = {
            chatFrameNames = { [-1] = true },
        },
    }
    self.db = LibStub("AceDB-3.0"):New("AutoLooterDB", defaults, "Default")
    PRIVATE_TABLE.Localization:Apply(self.db.global.language)
    self.db.RegisterCallback(self, "OnProfileChanged", "ReloadOptions")
    self.db.RegisterCallback(self, "OnProfileCopied", "ReloadOptions")
    self.db.RegisterCallback(self, "OnProfileReset", "ReloadOptions")

    for _, module in self:IterateModules() do
        registerResetCacheOn(module, "OnEnable")
        registerResetCacheOn(module, "OnDisable")
    end

    AutoLooter:ReloadOptions("OnInitialization")
    AutoLooter:CreateProfile()

    if self.db.profile.printCommandsAtLogin then
        DEFAULT_CHAT_FRAME:AddMessage(Color.BLUE .. "AutoLooter" .. Color.WHITE .. " || " .. tostring(MOD_VERSION):gsub("^v", "v") .. " || " .. Color.YELLOW .. "/autolooter /al /atl|r")
    end
end

function AutoLooter:OnEnable()
    self:RegisterLootEvents()
    events:Fire("OnEnable")
end

function AutoLooter:OnDisable()
    events:Fire("OnDisable")
end

-- Only the loot event actually used by the current lootEarly setting needs to
-- be active; keeps the event handler from firing an empty pass on every loot.
function AutoLooter:RegisterLootEvents()
    if self.db.profile.lootEarly then
        self:RegisterEvent("LOOT_READY")
        self:UnregisterEvent("LOOT_OPENED")
    else
        self:RegisterEvent("LOOT_OPENED")
        self:UnregisterEvent("LOOT_READY")
    end
    self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
end

-- ============================================================================
-- LOOT LOGIC
-- ============================================================================

local function Loot(index, itemName, itemLink)
    AutoLooter.LootSlot(index)
    pcall(AutoLooter.ConfirmLootSlot, index) -- In case it's a Bind on Pickup
    events:Fire("OnLoot", index)
end

local trim = Util.trim
local function PrintReason(reason, contents)
    local items = ""
    for _, content in pairs(contents) do
        items = items .. content .. " "
    end

    if not reason or reason == "" then
        AutoLooter.print(trim(items))
    else
        AutoLooter.print(reason, "|r: ", trim(items))
    end
end

local modulesCache = {}
-- Enabled modules ordered by priority (then name, for a stable order).
-- With lootOnly, only modules that can decide about a loot slot.
---@return AutoLooterModule[]
function AutoLooter:SortedModules(lootOnly)
    local cacheKey = lootOnly and "lootOnlyTrue" or "lootOnlyFalse"
    local cached = modulesCache[cacheKey]
    if cached then return cached end

    local list = {}
    for name, module in self:IterateModules() do
        if module:IsEnabled() and (not lootOnly or module.CanLoot) then
            list[#list + 1] = { name = name, module = module, priority = module.priority or 99999999 }
        end
    end
    table.sort(list, function(a, b)
        if a.priority == b.priority then return a.name < b.name end
        return a.priority < b.priority
    end)
    for i, entry in ipairs(list) do list[i] = entry.module end

    modulesCache[cacheKey] = list
    return list
end

function AutoLooter:ResetModulesCache()
    modulesCache = {}
end

-- ============================================================================
-- EVENT HANDLERS
-- ============================================================================

function AutoLooter:LOOT_OPENED(...)
    if not self.db.profile.lootEarly then
        self:Loot(...)
    end
end

function AutoLooter:LOOT_READY(...)
    if self.db.profile.lootEarly then
        self:Loot(...)
    end
end

-- Items whose data is not cached yet cannot be judged by price/bind rules.
-- Util sets a flag when that happens; we re-run the pass (still-open slots
-- only) once GET_ITEM_INFO_RECEIVED fires, at most a few times per window.
local MAX_INFO_RETRIES = 3
local infoRetries, retryScheduled = 0, false

function AutoLooter:GET_ITEM_INFO_RECEIVED()
    if retryScheduled or infoRetries >= MAX_INFO_RETRIES then return end
    if not Util.HasMissingItemInfo() then return end
    retryScheduled = true
    C_Timer.After(0.1, function()
        retryScheduled = false
        if (self.GetNumLootItems() or 0) > 0 and Util.HasMissingItemInfo() then
            infoRetries = infoRetries + 1
            self:Loot(nil, false, true)
        end
    end)
end

function AutoLooter:Loot(_, autoloot, isRetry)
    if autoloot then return end
    if not isRetry then infoRetries = 0 end
    Util.ClearMissingItemInfo()

    events:Fire("OnLootReadyStart")

    -- New loot window: drop item-info session cache from the previous loot.
    Util.ResetLootCache()

    local reasonMap = {}
    local printReason = self.db.profile.printout
    local lootModules = self:SortedModules(true)

    for nIndex = 1, self.GetNumLootItems() do
        local slotType = self.GetLootSlotType(nIndex) or 0
        if slotType > 0 then
            -- If the item is gone, there's nothing we can do.
            local icon, title, quantity, currencyID, rarity, locked, isQuestItem, questId, isActive = self.GetLootSlotInfo(nIndex)
            -- Money slots report quantity 0; items default to a stack of 1.
            if slotType == 2 then quantity = 0 else quantity = quantity or 1 end
            local itemLink = self.GetLootSlotLink(nIndex)

            local slot = {
                index = nIndex, slotType = slotType, link = itemLink, icon = icon, title = title,
                quantity = quantity, currencyID = currencyID, rarity = rarity, locked = locked,
                isQuestItem = isQuestItem, questId = questId, isActive = isActive,
            }
            for _, module in ipairs(lootModules) do
                local loot, reason, reasonContent, forceBreak = module.CanLoot(slot)

                if printReason and reason and reasonContent and reasonContent ~= "" then
                    -- Ignored items will still print the reason
                    if loot and not self.db.profile.printoutReason and quantity > 0 then
                        reason = ""
                    end

                    if loot or self.db.profile.printoutIgnored then
                        reasonMap[reason] = reasonMap[reason] or {}
                        table_insert(reasonMap[reason], reasonContent)
                    end
                end

                if loot then
                    Loot(nIndex, title, itemLink)
                    break
                end

                if forceBreak then break end -- Ignore other modules and go to the next item
            end
        end
    end

    for _, module in ipairs(self:SortedModules()) do
        if module.Finish then module.Finish() end
    end

    for reason, contents in pairs(reasonMap) do
        PrintReason(reason, contents)
    end

    events:Fire("OnLootReadyFinish")
end
