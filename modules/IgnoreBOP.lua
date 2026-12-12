--[[
    AutoLooter Ignore BoP Module
    Prevents looting bind-on-pickup items when enabled.
]]

local ADDON_NAME, PRIVATE_TABLE = ...

-- Upvalue frequently-used globals
local select = select

local L = LibStub("AceLocale-3.0"):GetLocale("AutoLooter")
local Color = PRIVATE_TABLE.Color
local Util = PRIVATE_TABLE.Util

local AutoLooter = LibStub("AceAddon-3.0"):GetAddon("AutoLooter")
local module = AutoLooter:NewModule("IgnoreBOP", PRIVATE_TABLE.ToggleableModulePrototype, "AceEvent-3.0")
module.priority = 600

local reason = Color.ORANGE .. L["Ignored"]

function module:CanEnable()
    return AutoLooter.db.profile.ignoreBop
end

function module:InitializeDb()
    self.db = AutoLooter.db
end

function module.CanLoot(slot)
    local link, icon, nQuantity = slot.link, slot.icon, slot.quantity
    if AutoLooter.db.profile.ignoreBop and link and (Util.GetItemData(link) or {}).bindType == 1 then
        return false, reason, "(BoP)" .. AutoLooter.FormatLoot(icon, link, nQuantity), true
    end
end

function module:GetOptions()
    return {
        general = {
            args = {
                ignoreBop = {
                    type = "toggle",
                    name = L["Ignore BoP"],
                    arg = { helpKey = "Ignore BoP option help" },
                    set = function(info, value) self:SetProfileVar("ignoreBop", Util.GetBoolean(value)) end,
                    get = function(info) return AutoLooter.db.profile.ignoreBop end,
                },
            },
        },
    }
end
