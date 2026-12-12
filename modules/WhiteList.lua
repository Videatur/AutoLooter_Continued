--[[
    AutoLooter Whitelist Module
    Always loots items that match the user's whitelist.
]]

local ADDON_NAME, PRIVATE_TABLE = ...

-- Upvalue frequently-used globals
local type = type
local next = next

local L = LibStub("AceLocale-3.0"):GetLocale("AutoLooter")
local ListHelper = PRIVATE_TABLE.ListHelper
local Color = PRIVATE_TABLE.Color
local Util = PRIVATE_TABLE.Util

local AutoLooter = LibStub("AceAddon-3.0"):GetAddon("AutoLooter")
local module = AutoLooter:NewModule("WhiteList", PRIVATE_TABLE.ToggleableModulePrototype, "AceEvent-3.0")
module.priority = 400

local reason = Color.GREEN .. L["Listed"]

function module:CanEnable()
    return AutoLooter.db.profile.items and next(AutoLooter.db.profile.items)
end

function module:InitializeDb()
    self.db = AutoLooter.db
end

function module.CanLoot(slot)
    local link, icon, sTitle, nQuantity = slot.link, slot.icon, slot.title, slot.quantity
    local id = Util.GetCachedId(link)
    if AutoLooter.db.profile.items[id] or AutoLooter.db.profile.items[sTitle] then
        return true, reason, AutoLooter.FormatLoot(icon, link, nQuantity), nil
    end
end

function module:GetOptions()
    return {
        whitelist = {
            name = L["Whitelist"],
            type = "group",
            args = {
                info = {
                    type = "header",
                    name = L["You can drag & drop items here!"],
                    hidden = true,
                    dialogHidden = false,
                    order = 0,
                },
                add = {
                    type = "input",
                    name = L["Add item to white list"],
                    arg = { addButton = true },
                    set = function(info, val)
                        ListHelper.AddItem(val, AutoLooter.db.profile.items)
                        self:UpdateState()
                    end,
                    get = false,
                    width = "full",
                    usage = L["[link/id/name] or [mouse over]"],
                    order = 1,
                },
                keybind = {
                    type = "execute",
                    name = L["Add hovered item to whitelist"],
                    desc = L["Whitelist keybind help"],
                    arg = { keybind = true },
                    func = function()
                        AutoLooter:GetModule("WhiteListKeybind"):StartListening()
                    end,
                    order = 2,
                },
                remove = {
                    type = "select",
                    name = L["Remove item from white list"],
                    width = "full",
                    values = function()
                        local values = ListHelper.GetValues(AutoLooter.db.profile.items)
                        local fishItems = AutoLooter.db.global.fishItems
                        for key, link in pairs(values) do
                            local id = Util.getId(key) or Util.getId(link)
                            if id and fishItems[id] then values[key] = nil end
                        end
                        return values
                    end,
                    set = function(info, val)
                        ListHelper.RemoveItem(val, AutoLooter.db.profile.items)
                        self:UpdateState()
                    end,
                    get = function(info) end,
                    order = 3,
                },
            },
        },
    }
end
