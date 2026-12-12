--[[
    AutoLooter Utilities
    Shared helpers: color constants, table operations, item ID parsing, and rarity formatting.
]]

local ADDON_NAME, PRIVATE_TABLE = ...

-- Upvalue frequently-used globals
local type = type
local pairs = pairs
local tonumber = tonumber
local string_match = string.match
local string_gsub = string.gsub
local select = select
local table_insert = table.insert
local table_sort = table.sort
local unpack = unpack or table.unpack

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local issecretvalue = _G.issecretvalue

local L = LibStub("AceLocale-3.0"):GetLocale("AutoLooter")

---@class Util
local Util = PRIVATE_TABLE.Util

-- Normalize GetItemQualityColor across versions (Retail/TWW returns a Color object via C_Item)
local function GetQualityHexColor(rarity)
    local qualityColors0 = _G.ITEM_QUALITY_COLORS
    local c0 = qualityColors0 and qualityColors0[rarity]
    if c0 and c0.hex then return c0.hex end
    -- Legacy API: returns r,g,b,hex.  It is not exposed by every Classic client.
    local getItemQualityColor = _G.GetItemQualityColor
    if getItemQualityColor then
        local _, _, _, hex = getItemQualityColor(rarity)
        return hex
    end

    -- Classic clients still provide the static color table when the function is absent.
    local qualityColors = _G.ITEM_QUALITY_COLORS
    local color = qualityColors and qualityColors[rarity]
    if color and color.hex then
        return color.hex
    end

    -- Keep callers (notably the options UI) functional on clients without any color API.
    return nil
end

---@class Color
local Color = PRIVATE_TABLE.Color
Color.BLUE = "|cFF29E0E7"
Color.DARK_BLUE = "|cFF7878ff"
Color.PURPLE = "|cFFB737E7"
Color.WHITE = "|cFFFFFFFF"
Color.RED = "|cFFDC2924"
Color.YELLOW = "|cFFFFF244"
Color.GREEN = "|cFF3DDC53"
Color.PINK = "|cFFDC5272"
Color.ORANGE = "|cFFE77324"

Color.GOLD = "|cFFFFFF00"
Color.SILVER = "|cFFCCCCCC"
Color.COPPER = "|cFFFF6600"

function Util.orderedPairs(t, sortFunction, filter, resetMessage)
    local sortTable = {}

    local iNext, iTable
    if type(t) == "function" then
        iNext, iTable = t()
    else
        iNext, iTable = pairs(t)
    end

    for key, value in iNext, iTable do
        if not filter or filter(key, value) then
            table_insert(sortTable, key)
        end
    end
    table_sort(sortTable, sortFunction)

    local i = 0
    local iterator = function(k)
        if resetMessage and k == resetMessage then
            i = 0
            return
        end
        i = i + 1
        if sortTable[i] == nil then
            return nil
        else
            return sortTable[i], iTable[sortTable[i]]
        end
    end

    return iterator
end

function Util.CountTable(t)
    if not t then return 0 end

    local count = 0
    for _ in pairs(t) do count = count + 1 end
    return count
end

function Util.CountChecked(t)
    local n = 0
    for k, v in pairs(t) do
        if v then n = n + 1 end
    end

    return n
end

function Util.GetColorForRarity(rarity)
    local hex = GetQualityHexColor(rarity)
    if hex then
        -- ITEM_QUALITY_COLORS.hex includes |c on some Classic clients, while
        -- GetItemQualityColor returns only the eight hexadecimal characters.
        if hex:sub(1, 2) == "|c" then
            return hex
        end
        return "|c" .. hex
    end

    return ""
end

Util.OnOff = function(bToggle)
    if bToggle then
        return Color.GREEN .. L["On"] .. "|r"
    end
    return Color.RED .. L["Off"] .. "|r"
end

function Util.GetItemText(icon, link, quantity, iconOnly)
    quantity = quantity or 1
    icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark"
    link = link or ""
    local texture = "|T" .. icon .. ":0|t"
    local text = texture .. link

    if iconOnly then
        local newText, count = link:gsub("|h%[.+%]|h", "|h[" .. texture .. "]|h")
        if count == 0 then
            newText = link:gsub("|h.+|h", "|h" .. texture .. "|h")
        end
        text = newText
    end

    return Color.WHITE .. quantity .. "x|r" .. text
end

function Util.GetBoolean(bool, def)
    if bool == "on" or bool == true then
        return true
    elseif bool == "off" or bool == false then
        return false
    end

    if not def then return false end

    return def
end

function Util.mergeTable(t1, t2)
    for k, v in pairs(t2) do
        if type(v) == "table" and type(t1[k] or false) == "table" then
            Util.mergeTable(t1[k], t2[k])
        else
            t1[k] = v
        end
    end
    return t1
end

function Util.getId(itemLinkOrId)
    if not itemLinkOrId then return end
    if tonumber(itemLinkOrId) then return tonumber(itemLinkOrId) end

    if type(itemLinkOrId) ~= "string" then return nil end
    -- Links of other kinds (currency, spell, ...) are not item IDs.
    local linkType = itemLinkOrId:match("|H(%a+):")
    if linkType and linkType ~= "item" then return nil end

    -- 0) Robust native API when available
    local GetItemInfoInstantFunc = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
    if GetItemInfoInstantFunc then
        local iid = select(1, GetItemInfoInstantFunc(itemLinkOrId))
        if iid and tonumber(iid) then return tonumber(iid) end
    end

    -- 1) Fast path: parse plain item:id anywhere in the string
    local id = itemLinkOrId:match("item:(%d+)")
    if id then return tonumber(id) end

    return nil
end

function Util.trim(s)
    return (string_gsub(s, "^%s*(.-)%s*$", "%1"))
end

-- ============================================================================
-- SHARED CACHING (hot loot path)
-- ============================================================================

local cachedIsDragonflight
function Util.IsDragonflight()
    if cachedIsDragonflight == nil then
        local currentExpansion = _G.LE_EXPANSION_LEVEL_CURRENT or (_G.GetExpansionLevel and _G.GetExpansionLevel()) or 0
        cachedIsDragonflight = (tonumber(currentExpansion) or 0) >= 9 -- DRAGONFLIGHT = 9
    end
    return cachedIsDragonflight
end

function Util.IsSecretValue(value)
    return issecretvalue and issecretvalue(value) or false
end

-- Memoized item ID parsing. `Util.getId` runs regexes and C_Item calls; item
-- links are stable strings, so a bounded cache avoids re-parsing the same link
-- for every loot slot on every loot.
local idCache = {}
local idCacheCount = 0
local MAX_ID_CACHE = 600

function Util.GetCachedId(link)
    if not link or link == "" then return nil end

    local cached = idCache[link]
    if cached ~= nil then return cached end

    local id = Util.getId(link)
    if id then
        idCache[link] = id
        idCacheCount = idCacheCount + 1
        if idCacheCount > MAX_ID_CACHE then
            idCache = {}
            idCacheCount = 0
        end
    end
    return id
end

-- Per-loot session cache for item info. Several modules (Price, Quest, Token,
-- IgnoreBOP, Type, All, list modules) fetch the same item data for the same
-- loot slot; this collapses those duplicate calls into one per item per loot.
-- The cache is cleared at the start of every AutoLooter:Loot() so stale or
-- partially-resolved async data never leaks across loot windows.
local lootInfoCache = {}

function Util.ResetLootCache()
    lootInfoCache = {}
end

local missingItemInfo = false
function Util.HasMissingItemInfo() return missingItemInfo end
function Util.ClearMissingItemInfo() missingItemInfo = false end

function Util.GetCachedItemInfo(link)
    if not link or link == "" then return end

    local id = Util.GetCachedId(link)
    if not id then
        return GetItemInfo(link)
    end

    local entry = lootInfoCache[id]
    if entry and entry.info then
        return unpack(entry.info, 1, 17)
    end

    local info = { GetItemInfo(link) }
    -- Item data not loaded yet: do not cache the empty answer.
    if info[1] == nil then missingItemInfo = true; return end
    entry = entry or {}
    entry.info = info
    lootInfoCache[id] = entry
    return unpack(info, 1, 17)
end

function Util.GetCachedItemInfoInstant(link)
    if not link or link == "" then return end

    local id = Util.GetCachedId(link)
    if not id then
        return GetItemInfoInstant(link)
    end

    local entry = lootInfoCache[id]
    if entry and entry.instant then
        return unpack(entry.instant, 1, 7)
    end

    local instant = { GetItemInfoInstant(link) }
    if instant[1] == nil then return end
    entry = entry or {}
    entry.instant = instant
    lootInfoCache[id] = entry
    return unpack(instant, 1, 7)
end

-- Item data with named fields, so rules never depend on return positions.
--   name, sellPrice, classID, subClassID, bindType   (full item info; nil until cached)
--   type, subType, instantClassID                    (available even when uncached)
-- Always returns a table for a non-empty link. Cached per loot window only
-- once the full item info has loaded.
function Util.GetItemData(link)
    if not link or link == "" then return nil end
    local id = Util.GetCachedId(link)
    local entry = id and lootInfoCache[id]
    if entry and entry.data then return entry.data end

    local data = {}
    local name, _, quality, itemLevel, _, _, _, _, _, _, sellPrice, classID, subClassID, bindType = Util.GetCachedItemInfo(link)
    data.name, data.quality, data.itemLevel = name, quality, itemLevel
    data.sellPrice, data.classID, data.subClassID, data.bindType = sellPrice, classID, subClassID, bindType
    local _, itemType, itemSubType, _, _, instantClassID = Util.GetCachedItemInfoInstant(link)
    data.type, data.subType, data.instantClassID = itemType, itemSubType, instantClassID

    if name and id then
        entry = lootInfoCache[id] or {}
        entry.data = data
        lootInfoCache[id] = entry
    end
    return data
end
