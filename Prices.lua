local addonName, ns = ...

local function positiveCopper(value)
    if type(value) == "number" and value >= 1 and value < math.huge then
        return math.floor(value)
    end
end

local function readCopper(getPrice, ...)
    if type(getPrice) ~= "function" then return nil end
    local ok, value = pcall(getPrice, ...)
    if ok then return positiveCopper(value) end
end

local function validItemID(itemID)
    return type(itemID) == "number" and itemID >= 1 and itemID <= 4294967295 and itemID % 1 == 0
end

local function tsmPrice(itemID, source)
    if not validItemID(itemID) then return end
    return readCopper(TSM_API and TSM_API.GetCustomPriceValue, source, ("i:%d"):format(itemID))
end

function ns.GetTSMBuyout(itemID)
    return tsmPrice(itemID, "DBMinBuyout")
end

function ns.GetTSMMarketValue(itemID)
    return tsmPrice(itemID, "DBMarket")
end

function ns.FormatMoney(copper)
    if type(copper) ~= "number" or not (copper >= 0 and copper < math.huge) then return "—" end
    copper = math.floor(copper)
    local gold = math.floor(copper / 10000)
    local silver = math.floor(copper / 100) % 100
    if gold > 0 then return ("%dg %02ds %02dc"):format(gold, silver, copper % 100) end
    if silver > 0 then return ("%ds %02dc"):format(silver, copper % 100) end
    return ("%dc"):format(copper)
end

-- Return an hourly figure only after there is a cash outcome to display.
function ns.FarmPayoutRate(payout, elapsed)
    if not payout or type(payout.knownNet) ~= "number" then return nil, "Matching pending" end
    if not elapsed or elapsed <= 0 then return nil, "No timed duration" end
    local open = (payout.remainingUnits or 0) > 0
    local observed = payout.knownNet ~= 0 or (payout.attributedUnits or 0) > 0 or (payout.matchedFeeEvents or 0) > 0
    if not observed and (open or payout.net == nil) then
        return nil, payout.net == nil and "Matching pending" or "Awaiting sales"
    end
    local status = payout.net == nil and "Confirmed portion" or open and "Cash so far" or "Settled"
    return payout.knownNet * 3600 / elapsed, status
end

function ns.GetVendorPrice(target)
    if type(target) ~= "table" or type(target.itemID) ~= "number" then return nil end
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    if getInfo then
        local name, _, quality, _, _, _, _, _, _, _, sellPrice = getInfo(target.itemID)
        if name or quality ~= nil then
            local price = quality == 0 and positiveCopper(sellPrice)
            if price then return price, "client" end
            return nil
        end
    end
    local price = positiveCopper(target.vendorCopper)
    if price then return price, "database" end
end

function ns.VendorBagText(count, price)
    local value = count and price and count * price
    return ("%s in bags  ·  %s vendor"):format(count or "?", ns.FormatMoney(value))
end

function ns.GetPrices(itemID)
    local prices = {}
    itemID = tonumber(itemID)
    if not validItemID(itemID) then return prices end

    if TSM_API and TSM_API.GetCustomPriceValue then
        prices.current = ns.GetTSMBuyout(itemID)
        prices.baseline = ns.GetTSMMarketValue(itemID)
        if prices.current then
            prices.source = "TSM"
            return prices
        end
    end

    local auctionator = Auctionator and Auctionator.API and Auctionator.API.v1
    if auctionator then
        prices.current = readCopper(auctionator.GetAuctionPriceByItemID, addonName, itemID)
        if prices.current then prices.source = "Auctionator" end
    end

    -- Neither public price API returns an exact per-item observation timestamp.
    return prices
end
