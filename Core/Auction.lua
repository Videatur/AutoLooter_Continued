--[[
    AutoLooter Auctionator Integration
    Retrieves the lowest known auction price for an item link from Auctionator.
    Falls back gracefully when Auctionator is missing or not yet initialized.
]]

-- Returns lowest known auction price from Auctionator, or nil if unavailable.
---@param itemLink string
---@return number|nil
local ADDON_NAME, PRIVATE_TABLE = ...

function PRIVATE_TABLE.AuctionPrice(itemLink)
    if type(itemLink) ~= "string" or itemLink == "" then return nil end
    local A = rawget(_G, "Auctionator")
    if not A then return nil end

    local v1 = type(A.API) == "table" and A.API.v1
    if type(v1) == "table" then
        -- Preferred public API (synchronous): callerID string + item link.
        if type(v1.GetAuctionPriceByItemLink) == "function" then
            local ok, price = pcall(v1.GetAuctionPriceByItemLink, "AutoLooter", itemLink)
            if ok and type(price) == "number" and price > 0 then
                return price
            end
        end
        -- Same API by numeric item ID (raises on non-numbers, hence pcall).
        if type(v1.GetAuctionPriceByItemID) == "function" then
            local id = tonumber(itemLink:match("item:(%d+)"))
            if id then
                local ok, price = pcall(v1.GetAuctionPriceByItemID, "AutoLooter", id)
                if ok and type(price) == "number" and price > 0 then
                    return price
                end
            end
        end
    end

    -- No price available
    return nil
end
