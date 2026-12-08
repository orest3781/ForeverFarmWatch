local _, ns = ...

-- Estimated seller proceeds from one faction-AH posting. The 5% cut applies
-- to listing prices. Personal realized prices already include the applicable
-- transaction terms. Regional transaction prices mix purchases and sales.
local sellerShare = 0.95

local function amount(value)
    if type(value) == "number" and value >= 0 and value < math.huge then return value end
end

local function probability(value)
    if amount(value) and value <= 1 then return value end
end

local function choosePrice(part, sources, suppliedAsk)
    local ask = amount(sources.ask)
    if amount(suppliedAsk) then ask = ask and math.min(ask, suppliedAsk) or suppliedAsk end
    local market = amount(sources.market)
    local cap = ask and ask * sellerShare
    if amount(sources.personalPrice) then
        part.unitPrice, part.priceBasis = sources.personalPrice, "Personal realized price"
    elseif amount(sources.regionPrice) then
        part.unitPrice, part.priceBasis = sources.regionPrice, "Regional transaction proxy"
    elseif market and ask then
        part.unitPrice, part.priceBasis = math.min(market, ask) * sellerShare, "Local ask / market proxy"
    elseif ask then
        part.unitPrice, part.priceBasis = cap, "Local ask proxy"
    elseif market then
        part.unitPrice, part.priceBasis = market * sellerShare, "Local market proxy"
    end
    if cap and part.unitPrice and part.unitPrice > cap then
        part.unitPrice, part.cappedByAsk = cap, true
    end
end

local function chooseRate(part, sources)
    local personal, region = probability(sources.personalRate), probability(sources.regionRate)
    if personal == 1 and region and region < 1 then
        part.saleRate, part.rateBasis = region, "Regional rate; personal rate is 100%"
    elseif personal then
        part.saleRate, part.rateBasis = personal, "Personal posting history"
    elseif region then
        part.saleRate, part.rateBasis = region, "Regional posting history"
    end
end

function ns.GetFarmAuctionUnitQuote(sources, suppliedAsk)
    local quote = { evidence = sources }
    choosePrice(quote, sources, suppliedAsk)
    chooseRate(quote, sources)
    return quote
end

local function valuePart(id, name, source, unitPrice, unitsPerHour, context)
    local part = {}
    if source == "Vendor" then
        part.unitPrice, part.priceBasis = amount(unitPrice), "Vendor value"
        part.saleRate, part.rateBasis = 1, "Vendor"
    elseif source == "No sale value" then
        part.unitPrice, part.priceBasis = 0, "No sale value"
        part.saleRate, part.rateBasis = 0, "No sale value"
    elseif source == "Auction" then
        part = ns.GetFarmAuctionUnitQuote(ns.GetFarmSaleSources(id, context), unitPrice)
    end
    part.itemID, part.name, part.source, part.unitsPerHour = id, name, source, unitsPerHour
    if unitsPerHour == 0 or part.saleRate == 0 or part.unitPrice == 0 then
        part.perHour = 0
    elseif source == "Item info pending" then
        part.missing = "Item info pending"
    elseif not unitsPerHour then
        part.missing = "Missing loot quantity"
    elseif not part.unitPrice and not part.saleRate then
        part.missing = "No sale price or rate"
    elseif not part.unitPrice then
        part.missing = "No sale price"
    elseif not part.saleRate then
        part.missing = "No sale rate"
    else
        part.perHour = unitsPerHour * part.unitPrice * part.saleRate
    end
    return part
end

function ns.GetUnitSaleEstimate(itemID, name, source, unitPrice, context)
    return valuePart(itemID, name, source == "Market" and "Auction" or source, unitPrice, 1, context or {})
end

local function total(parts, coin)
    local result = { parts = parts, coinPerHour = coin, vendorPerHour = 0, auctionPerHour = 0,
        partial = false, unknownItems = 0, knownItems = 0, thinMarketItems = 0, pendingItemInfo = false }
    local missing, seen, thin, anyKnown = {}, {}, {}, false
    for _, part in ipairs(parts) do
        seen[part.itemID] = true
        if part.source == "Auction" and part.unitsPerHour and part.saleRate then
            part.expectedUnitsPerHour = part.unitsPerHour * part.saleRate
            local daily = amount(part.evidence.regionSoldPerDay)
            if daily and daily > 0 and part.expectedUnitsPerHour > daily then
                part.exceedsDailyVolume = true
                thin[part.itemID] = true
            end
        end
        if part.perHour ~= nil then
            anyKnown = true
            if part.source == "Vendor" then result.vendorPerHour = result.vendorPerHour + part.perHour
            elseif part.source == "Auction" then result.auctionPerHour = result.auctionPerHour + part.perHour end
        else
            missing[part.itemID] = true
            if part.source == "Item info pending" then result.pendingItemInfo = true end
        end
    end
    for id in pairs(seen) do
        if missing[id] then result.unknownItems = result.unknownItems + 1
        else result.knownItems = result.knownItems + 1 end
        if thin[id] then result.thinMarketItems = result.thinMarketItems + 1 end
    end
    result.partial = result.unknownItems > 0
    if not result.partial or anyKnown or coin > 0 then
        result.knownPerHour = coin + result.vendorPerHour + result.auctionPerHour
        if not result.partial then result.perHour = result.knownPerHour end
    end
    table.sort(parts, function(a, b)
        if a.perHour ~= b.perHour then return (a.perHour or -1) > (b.perHour or -1) end
        if a.itemID ~= b.itemID then return a.itemID < b.itemID end
        return a.source < b.source
    end)
    return result
end

function ns.GetProjectedSaleEstimate(estimate, context)
    if not estimate then return end
    context = context or {}
    local parts = {}
    for _, loot in ipairs(estimate.parts) do
        local units = amount(loot.unitsPerKill) and loot.unitsPerKill * estimate.pace
        local source = loot.source == "Vendor" and "Vendor" or "Auction"
        if loot.source == "No sale value" then source = loot.source end
        parts[#parts + 1] = valuePart(loot.itemID, loot.name, source, loot.unitPrice, units, context)
    end
    return total(parts, estimate.coinPerHour or 0)
end

function ns.GetRecordedLootSaleSource(item, context)
    -- Older archives classified all gray loot as vendor-only. Use the current
    -- disposition for forecasts while keeping the run's original loot valuation.
    if item.quality == 0 or (item.quality == nil and item.source == "Vendor") then
        context.grayDispositions = context.grayDispositions or {}
        local key = item.link or item.itemID
        local info = context.grayDispositions[key]
        if not info then
            local _, source, price, quality = ns.GetRunItemInfo(item.itemID, item.link)
            info = { source = source, price = price, quality = quality }
            context.grayDispositions[key] = info
        end
        if info.quality == 0 then
            if info.source == "Market" then return "Auction" end
            if info.source == "Vendor" then return "Vendor", info.price end
        end
    end
    if item.source == "TSM" or item.source == "No TSM price" or item.source == "Market" then return "Auction" end
    if item.source == "Vendor" and amount(item.unitPrice) then return "Vendor", item.unitPrice end
    if item.source == "No sale value" then return "No sale value", 0 end
    context.saleItemInfo = context.saleItemInfo or {}
    local info = context.saleItemInfo[item.itemID]
    if not info then
        local _, source, price = ns.GetRunItemInfo(item.itemID)
        info = { source = source == "Market" and "Auction" or source, price = price }
        context.saleItemInfo[item.itemID] = info
    end
    return info.source or "Item info pending", info.price
end

function ns.GetMeasuredSaleEstimate(reports, context)
    context = context or {}
    local groups, parts, elapsed, coin, runs = {}, {}, 0, 0, 0
    for _, run in ipairs(reports) do
        if not run.active and amount(run.elapsed) and run.elapsed > 0 then
            elapsed, coin, runs = elapsed + run.elapsed, coin + run.coin, runs + 1
            for _, item in ipairs(run.items) do
                local source, price = ns.GetRecordedLootSaleSource(item, context)
                -- The same item can have different recorded vendor values or move
                -- between vendor and market channels. Keep the actual receipts.
                local groupsForItem = groups[item.itemID] or {}
                groups[item.itemID] = groupsForItem
                local group = groupsForItem[source]
                if not group then
                    group = { itemID = item.itemID, name = item.name, source = source, count = 0, vendorValue = 0 }
                    groupsForItem[source] = group
                end
                group.count = group.count + item.count
                if source == "Vendor" then group.vendorValue = group.vendorValue + price * item.count end
            end
        end
    end
    if elapsed == 0 then return end
    local factor = 3600 / elapsed
    for _, groupsForItem in pairs(groups) do
        for _, group in pairs(groupsForItem) do
            local vendorUnit
            if group.source == "Vendor" and group.count > 0 then vendorUnit = group.vendorValue / group.count end
            local part = valuePart(group.itemID, group.name, group.source, vendorUnit, group.count * factor, context)
            part.count = group.count
            parts[#parts + 1] = part
        end
    end
    local result = total(parts, coin * factor)
    result.elapsed, result.runs = elapsed, runs
    return result
end

-- The same timed sample drives gross loot value and expected sale proceeds.
-- Gross uses current asks, before any commission or probability of selling.
function ns.GetRouteHistoryForecast(routeKey, level)
    if type(routeKey) ~= "number" and not (type(routeKey) == "string" and routeKey:match("^camp:")) then return end
    local history = ns.GetRouteRunHistory(routeKey)
    if #history == 0 then return end
    level = level or (UnitLevel and UnitLevel("player"))
    local atLevel = {}
    if not (issecretvalue and issecretvalue(level)) and type(level) == "number" and level > 0 then
        for _, run in ipairs(history) do
            if not run.active and run.elapsed > 0 and run.level == level then atLevel[#atLevel + 1] = run end
        end
    end
    local matched = #atLevel > 0
    local sale = ns.GetMeasuredSaleEstimate(matched and atLevel or history)
    if not sale then return end
    local value = sale.coinPerHour
    local covered, eligible = {}, 0
    for _, part in ipairs(sale.parts) do
        local id = part.itemID
        if covered[id] == nil then covered[id], eligible = true, eligible + 1 end
        local price = part.unitPrice
        if part.source == "Auction" then price = part.evidence.ask end
        if price ~= nil then
            value = value + price * part.unitsPerHour
        else
            covered[id] = false
        end
    end
    local priced = 0
    for _, complete in pairs(covered) do
        if complete then priced = priced + 1 end
    end
    local partial = priced < eligible
    return { basis = matched and "Past runs at this level" or "Past runs at all levels",
        runs = sale.runs, elapsed = sale.elapsed, sale = sale, eligible = eligible, priced = priced,
        partial = partial, knownPerHour = (not partial or value > 0 or priced > 0) and value or nil,
        perHour = not partial and value or nil }
end
