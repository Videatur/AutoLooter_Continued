--[[
    AutoLooter Price Module
    Loots items whose vendor price (or Auctionator price) exceeds a threshold.
]]

local ADDON_NAME, PRIVATE_TABLE = ...

-- Upvalue frequently-used globals
local type = type
local pcall = pcall
local GetTime = GetTime
local select = select

local L = LibStub("AceLocale-3.0"):GetLocale("AutoLooter")
local Color = PRIVATE_TABLE.Color
local Util = PRIVATE_TABLE.Util
local AuctionPrice = PRIVATE_TABLE.AuctionPrice

local AutoLooter = LibStub("AceAddon-3.0"):GetAddon("AutoLooter")
local module = AutoLooter:NewModule("Price", PRIVATE_TABLE.ToggleableModulePrototype, "AceEvent-3.0")
module.priority = 1000

local reason = Color.GREEN .. L["Price"]

function module:CanEnable()
    return AutoLooter.db.profile.price > 0
end

function module:InitializeDb()
    self.db = AutoLooter.db
end

-- Auctionator prices are cached per item and refreshed on a short TTL so a
-- single corpse loot doesn't trigger a full price-table scan for every slot.
local AUCTION_PRICE_CACHE_TTL = 30
local auctionPriceCache = {}

-- Best known price for an item: the vendor price, or the Auctionator price
-- when that is higher. Returns nil while the item data has not loaded yet.
local function getItemPrice(link, quantity)
    local iPrice = (Util.GetItemData(link) or {}).sellPrice
    -- Auctionator integration
    local aPrice
    if AutoLooter.db.profile.auctionatorIntegration and AuctionPrice then
        local id = Util.GetCachedId(link)
        if id then
            local cached = auctionPriceCache[id]
            if cached and GetTime() - cached.time < AUCTION_PRICE_CACHE_TTL then
                aPrice = cached.price
            else
                local ok, result = pcall(AuctionPrice, link)
                if ok then
                    aPrice = result
                end
                auctionPriceCache[id] = { price = aPrice, time = GetTime() }
            end
        else
            local ok, result = pcall(AuctionPrice, link)
            if ok then
                aPrice = result
            end
        end
    end
    if aPrice and aPrice > (iPrice or 0) then
        iPrice = aPrice
    end
    -- End Auctionator
    -- Optionally compare the value of the whole stack instead of one item.
    if iPrice and AutoLooter.db.profile.pricePerStack then
        iPrice = iPrice * ((type(quantity) == "number" and quantity > 0) and quantity or 1)
    end
    return iPrice
end

-- Minimum price shared with the Rarity and Type rules when
-- "priceAppliesToAll" is on. Only a known price below the threshold blocks
-- the item; a price that is not available yet never does.
function module.MeetsPriceFloor(link, quantity)
    local profile = AutoLooter.db.profile
    if not profile.priceAppliesToAll or profile.price <= 0 then return true end

    local price = getItemPrice(link, quantity)
    return price == nil or price >= profile.price
end

function module.CanLoot(slot)
    local link, icon, nQuantity = slot.link, slot.icon, slot.quantity
    local iPrice = getItemPrice(link, nQuantity)
    if iPrice and AutoLooter.db.profile.price > 0 and iPrice >= AutoLooter.db.profile.price then
        return true, reason, AutoLooter.FormatLoot(icon, link, nQuantity), nil
    end
end

function module:GetOptions()
    return {
        general = {
            args = {
                priceGroup = {
                    name = L["Price"],
                    type = "group",
                    inline = true,
                    order = 1000,
                    args = {
                        price = {
                            type = "range",
                            name = function()
                                local formatedPrice = "[" .. Color.RED .. L["Off"] .. "|r]"
                                if AutoLooter.db.profile.price > 0 then
                                    formatedPrice = GetMoneyString(AutoLooter.db.profile.price)
                                end
                                return formatedPrice
                            end,
                            desc = function()
                                if AutoLooter.db.profile.price > 0 then
                                    return L["Loot everything with a price greater or equal to this value"]
                                end
                            end,
                            arg = { compactMoney = true, helpKey = "Price slider help", tooltipTitle = L["Price"] },
                            min = 0,
                            max = 200000, -- 20 gold
                            step = 1000, -- 10 silver per slider tick
                            width = "full",
                            set = function(info, value) module:SetProfileVar("price", value) end,
                            get = function(info) return AutoLooter.db.profile.price end,
                        },
                    },
                },
                pricePerStack = {
                    type = "toggle",
                    name = L["Value per stack"],
                    desc = L["Value per stack help"],
                    order = 1002,
                    arg = { helpKey = "Value per stack help" },
                    width = "full",
                    disabled = function() return AutoLooter.db.profile.price <= 0 end,
                    set = function(info, value) module:SetProfileVar("pricePerStack", Util.GetBoolean(value)) end,
                    get = function(info) return AutoLooter.db.profile.pricePerStack end,
                },
                priceAppliesToAll = {
                    type = "toggle",
                    name = L["Apply minimum price to Rarity and Type"],
                    desc = L["Apply minimum price help"],
                    order = 1001,
                    width = "full",
                    disabled = function() return AutoLooter.db.profile.price <= 0 end,
                    set = function(info, value) module:SetProfileVar("priceAppliesToAll", Util.GetBoolean(value)) end,
                    get = function(info) return AutoLooter.db.profile.priceAppliesToAll end,
                },
            },
        },
    }
end
