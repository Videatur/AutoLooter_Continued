--[[
    AutoLooter Rarity Module
    Loots items whose quality (rarity) matches the configured thresholds.
]]

local ADDON_NAME, PRIVATE_TABLE = ...

-- Upvalue frequently-used globals
local type = type
local pairs = pairs

local L = LibStub("AceLocale-3.0"):GetLocale("AutoLooter")
local Color = PRIVATE_TABLE.Color
---@type Util
local Util = PRIVATE_TABLE.Util

local AutoLooter = LibStub("AceAddon-3.0"):GetAddon("AutoLooter")
local module = AutoLooter:NewModule("Rarity", PRIVATE_TABLE.ToggleableModulePrototype, "AceEvent-3.0")
module.priority = 700

-- Price is created before this module; it owns the shared minimum price.
local Price = AutoLooter:GetModule("Price", true)

local reason = Color.GREEN .. L["Rarity"]

local MAX_RARITY = 6
local _, _, _, interfaceVersion = GetBuildInfo()
local hideSpecialQualities = (tonumber(interfaceVersion) or 0) < 120100
local specialQualities = { [6] = true, [7] = true, [8] = true } -- Artifact, Heirloom, WoW Token

local function qualityAvailable(quality)
    return not (hideSpecialQualities and specialQualities[quality])
end

local function qualityIterator()
    if Enum and Enum.ItemQuality then
        local qualityTable = Enum.ItemQuality
        local lastQuality, qualityNumber
        local function iterator()
            lastQuality, qualityNumber = next(qualityTable, lastQuality)
            return qualityNumber, lastQuality
        end
        return iterator
    end

    return function(_, k)
        if (k or 0) < MAX_RARITY then
            return k and (k + 1) or 0
        end
    end
end

function module:CanEnable()
    for i in qualityIterator() do
        if qualityAvailable(i) and self.db.profile.rarity[i] then return true end
    end
end

function module:InitializeDb()
    local defaults = { profile = { rarity = {} } }
    for i in qualityIterator() do
        defaults.profile.rarity[i] = (i >= 2) and qualityAvailable(i)
    end
    self.db = AutoLooter.db:RegisterNamespace("RarityModule", defaults)
end

function module.CanLoot(slot)
    local link, icon, nQuantity, nRarity = slot.link, slot.icon, slot.quantity, slot.rarity
    if nRarity and qualityAvailable(nRarity) and module.db.profile.rarity[nRarity]
        and Price and Price.MeetsPriceFloor(link, nQuantity) then
        return true, reason, AutoLooter.FormatLoot(icon, link, nQuantity), nil
    end
end

function module:GetOptions()
    return {
        general = {
            args = {
                rarity = {
                    type = "multiselect",
                    name = L["Rarity"],
                    order = 1001,
                    values = function()
                        local values = {}
                        for i in qualityIterator() do
                            if qualityAvailable(i) then
                                local name = _G["ITEM_QUALITY" .. i .. "_DESC"]
                                if name then values[i] = Util.GetColorForRarity(i) .. name end
                            end
                        end
                        return values
                    end,
                    set = function(info, key, value) self:SetProfileVarKey("rarity", key, value) end,
                    get = function(info, key) return self.db.profile.rarity[key] end,
                },
            },
        },
    }
end
