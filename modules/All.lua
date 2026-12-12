--[[
    AutoLooter All Module
    Catch-all handler that loots everything when lootAll is enabled,
    or logs remaining items as ignored when disabled.
]]

local ADDON_NAME, PRIVATE_TABLE = ...

-- Upvalue frequently-used globals
local type = type

local L = LibStub("AceLocale-3.0"):GetLocale("AutoLooter")
local Color = PRIVATE_TABLE.Color
local Util = PRIVATE_TABLE.Util

local AutoLooter = LibStub("AceAddon-3.0"):GetAddon("AutoLooter")
local module = AutoLooter:NewModule("All", "AceEvent-3.0")
module.priority = 100000

local reason = Color.GREEN .. L["All"]
local reasonLog = Color.ORANGE .. L["Ignored"]

local CloseLoot = CloseLoot
local InCombatLockdown = InCombatLockdown
local CreateFrame = CreateFrame

function module.CanLoot(slot)
    local link, icon, nQuantity = slot.link, slot.icon, slot.quantity
    if AutoLooter.db.profile.lootAll then
        -- Loot everything left
        return true, reason, AutoLooter.FormatLoot(icon, link, nQuantity), nil
    else
        -- Logs everything left
        local item = Util.GetItemData(link) or {}
        local itemType, itemSubType = item.type, item.subType
        local typeSubtype = (AutoLooter.db.profile.printoutType and itemType and Color.YELLOW .. "(" .. itemType .. "/" .. tostring(itemSubType) .. ")|r") or ""

        return false, reasonLog, typeSubtype .. AutoLooter.FormatLoot(icon, link, nQuantity), true
    end
end

-- CloseLoot is a protected call and is silently blocked (or spams
-- ADDON_ACTION_BLOCKED) while in combat. Defer the close until combat ends.
local closeFrame
local function SafeCloseLoot()
    if InCombatLockdown() then
        -- One reusable frame; the loot window may be gone by the time combat
        -- ends, so only close if loot is still open.
        if not closeFrame then
            closeFrame = CreateFrame("Frame")
            closeFrame:SetScript("OnEvent", function(self)
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                if (GetNumLootItems() or 0) > 0 then CloseLoot() end
            end)
        end
        closeFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        CloseLoot()
    end
end

function module.Finish()
    if AutoLooter.db.profile.close then
        SafeCloseLoot()
    end
end

function module:GetOptions()
    return {
        general = {
            args = {
                lootAll = {
                    type = "toggle",
                    name = L["Loot everything"],
                    set = function(info, val) AutoLooter.db.profile.lootAll = Util.GetBoolean(val) end,
                    get = function(info) return AutoLooter.db.profile.lootAll end,
                },
            },
        },
    }
end
