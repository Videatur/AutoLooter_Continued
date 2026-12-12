--[[
    AutoLooter Money Module
    Automatically loots money from corpses.
]]

local ADDON_NAME, PRIVATE_TABLE = ...

-- Upvalue frequently-used globals
local string_gsub = string.gsub
local string_gmatch = string.gmatch
local table_insert = table.insert
local unpack = unpack

local L = LibStub("AceLocale-3.0"):GetLocale("AutoLooter")
local Color = PRIVATE_TABLE.Color

local AutoLooter = LibStub("AceAddon-3.0"):GetAddon("AutoLooter")
local module = AutoLooter:NewModule("Money", "AceEvent-3.0")
module.priority = 200

local reason = Color.GREEN .. L["Coin"]

local GetMoneyString = GetMoneyString
local GetCoinText = (C_CurrencyInfo and C_CurrencyInfo.GetCoinText) or GetCoinText

-- ============================================================================
-- MONEY PARSING
-- ============================================================================

local function split(inputstr, sep)
    if sep == nil then
        sep = "%s"
    end
    local t = {}
    for str in string_gmatch(inputstr, "([^" .. sep .. "]+)") do
        table_insert(t, str)
    end
    return unpack(t)
end

local wordsValue = {}
wordsValue[GetCoinText(10000):gsub("[0-9]", "")] = 10000 -- gold
wordsValue[GetCoinText(20000):gsub("[0-9]", "")] = 10000 -- gold
wordsValue[GetCoinText(100):gsub("[0-9]", "")] = 100 -- silver
wordsValue[GetCoinText(200):gsub("[0-9]", "")] = 100 -- silver
wordsValue[GetCoinText(1):gsub("[0-9]", "")] = 1 -- copper
wordsValue[GetCoinText(2):gsub("[0-9]", "")] = 1 -- copper

-- Totally not a bodge
local function getMoneyValue(moneyText)
    if not moneyText then return 0 end

    local textOnly = moneyText:gsub("[0-9]", "")
    local moneyValue = moneyText:gsub("[^0-9]", "")

    return (wordsValue[textOnly] or 0) * (tonumber(moneyValue) or 0)
end

local function extractMoneyValue(moneyString)
    -- Here be dragons!!!
    local a, b, c = split(moneyString, "\n")
    local total = getMoneyValue(a) + getMoneyValue(b) + getMoneyValue(c)

    return total
end

local function formatMoney(moneyString)
    if AutoLooter.db.profile.printoutIconOnly then
        return GetMoneyString(extractMoneyValue(moneyString))
    end

    return string_gsub(moneyString, "\n", " ")
end

function module.CanLoot(slot)
    local sTitle = slot.title
    if slot.slotType == 2 or (slot.slotType == nil and slot.quantity == 0) then
        return true, reason, formatMoney(sTitle), nil
    end
end
