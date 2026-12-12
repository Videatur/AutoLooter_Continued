--[[
    AutoLooter Token Module
    Loots items with no vendor price (tokens, quest starters, etc.).
    Items whose data has not loaded yet are unknown, not price-less, and are skipped.
]]

local ADDON_NAME, PRIVATE_TABLE = ...

local L = LibStub("AceLocale-3.0"):GetLocale("AutoLooter")
local Color = PRIVATE_TABLE.Color
local Util = PRIVATE_TABLE.Util

local AutoLooter = LibStub("AceAddon-3.0"):GetAddon("AutoLooter")
local module = AutoLooter:NewModule("Token", "AceEvent-3.0")
module.priority = 900

local reason = Color.GREEN .. L["Token"]

function module.CanLoot(slot)
    local link, icon, nQuantity = slot.link, slot.icon, slot.quantity
    local item = Util.GetItemData(link) or {}
    local itemName, iPrice = item.name, item.sellPrice

    -- Without a name the item data has not loaded yet; that is not a token.
    if itemName and (iPrice == nil or iPrice == 0) then
        return true, reason, AutoLooter.FormatLoot(icon, link, nQuantity), nil
    end
end
