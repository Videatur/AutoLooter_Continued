--[[
    AutoLooter Locked Module
    Prevents looting items that are currently locked (still rolling or in use).
]]

local ADDON_NAME, PRIVATE_TABLE = ...

local L = LibStub("AceLocale-3.0"):GetLocale("AutoLooter")
local Color = PRIVATE_TABLE.Color

local AutoLooter = LibStub("AceAddon-3.0"):GetAddon("AutoLooter")
local module = AutoLooter:NewModule("Locked", "AceEvent-3.0")
module.priority = 100

local reason = Color.RED .. L["Locked"]

function module.CanLoot(slot)
    local link, icon, nQuantity, locked = slot.link, slot.icon, slot.quantity, slot.locked
    if locked then
        return false, reason, AutoLooter.FormatLoot(icon, link, nQuantity), true
    end
end
