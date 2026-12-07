local _, ns = ...

local function read(getValue, expression, itemString)
    local ok, value = pcall(getValue, expression, itemString)
    if ok and type(value) == "number" and value >= 1 and value < math.huge then return value end
end

local function decimal(getValue, expression, itemString, maximum)
    -- The public API rounds its final result to whole copper and suppresses
    -- zero. Scale inside the TSM expression, reserving 1 for a reported zero.
    local encoded = read(getValue, expression, itemString)
    if not encoded then return end
    local value = (encoded - 1) / 1000
    if not maximum or value <= maximum then return value end
end

function ns.GetFarmRegionSaleRate(itemString)
    local getValue = TSM_API and TSM_API.GetCustomPriceValue
    if type(getValue) == "function" then
        return decimal(getValue, "DBRegionSaleRate * 1000 + 1", itemString, 1)
    end
end

-- The recommendation refresh owns the cache, so an old query cannot pin a run archive.
function ns.GetFarmSaleSources(itemID, context, exactItemString)
    if type(itemID) ~= "number" or itemID < 1 or itemID > 4294967295 or itemID % 1 ~= 0 then return {} end
    local key = exactItemString or itemID
    local cache
    if type(context) == "table" then
        context.saleSources = context.saleSources or {}
        cache = context.saleSources
        if cache[key] then return cache[key] end
    end
    local source = {}
    local getValue = TSM_API and TSM_API.GetCustomPriceValue
    if type(getValue) == "function" then
        local itemString = exactItemString or ("i:%d"):format(itemID)
        -- AvgSell excludes vendor transactions and can include player trades.
        -- TSM records auction mail per unit after the actual AH commission.
        source.personalPrice = read(getValue, "AvgSell", itemString)
        source.personalRate = decimal(getValue, "SaleRate * 1000 + 1", itemString, 1)
        -- The installed NumExpires sums units with type "expire" since the
        -- last non-vendor sale. An empty ledger also yields zero, so report
        -- zero only alongside evidence that TSM has a sale for this item.
        local expires = read(getValue, "NumExpires + 1", itemString)
        if expires and (expires > 1 or source.personalPrice) then source.personalExpiredSinceSale = expires - 1 end
        -- TSM's public API exposes the average and ratio, but not the underlying
        -- personal unit/attempt counts. DBRegionSoldPerDay is a different scope.
        source.regionPrice = read(getValue, "DBRegionSaleAvg", itemString)
        source.regionRate = ns.GetFarmRegionSaleRate(itemString)
        source.regionSoldPerDay = decimal(getValue, "DBRegionSoldPerDay * 1000 + 1", itemString)
        if cache and context.opportunities then
            local quote = ns.GetRecommendationMarketSignal(itemID, context.opportunities)
            source.ask, source.market = quote.ask, quote.market
        else
            source.ask = read(getValue, "DBMinBuyout", itemString)
            source.market = read(getValue, "DBMarket", itemString)
        end
    end
    if cache then cache[key] = source end
    return source
end
