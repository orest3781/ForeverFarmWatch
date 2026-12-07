-- From ForeverFarmWatch: lua tests/ItemAdvice.lua
local ns = {}
for _, file in ipairs({"Prices.lua", "SalesSources.lua", "SaleEstimates.lua", "ItemAdvice.lua"}) do
    assert(loadfile(file))("ForeverFarmWatch", ns)
end

local function check(label, expected, actual, detail)
    assert(actual == expected, ("%s: expected %s, got %s (%s)"):format(
        label, expected, tostring(actual), tostring(detail)))
    assert(type(detail) == "string" and detail:find("%S"), label .. ": missing tooltip reason")
end

local function decide(label, expected, changes, unitPrice, saleRate, deposit)
    local facts = {vendorCopper = 100, quality = 1, equippable = false}
    for field, value in pairs(changes) do facts[field] = value end
    check(label, expected, ns.DecideItemSale(facts, {unitPrice = unitPrice, saleRate = saleRate}, deposit))
end

-- An expired listing still leaves the vendor fallback. Only the failed deposit is lost.
decide("positive gain even though chance times sale is below vendor", "Try AH", {}, 150, 0.25, 10)
decide("failed deposit consumes the gain", "Vendor", {}, 150, 0.25, 20)
decide("exact break-even", "Vendor", {}, 108, 0.5, 8)
decide("net seller proceeds are already after commission", "Try AH", {}, 101, 1, 100)
decide("a successful listing refunds the deposit", "Try AH", {}, 120, 1, 1000)
decide("vendor floor exceeds seller proceeds", "Vendor", {}, 90, nil, nil)
decide("known zero sale probability", "Vendor", {}, 5000, 0, 0)
decide("zero probability and zero vendor value", "Check AH", {vendorCopper = 0}, 5000, 0, nil)

-- A missing market quote or probability does not mean the item is worthless.
decide("unpriced material", "Check AH", {}, nil, nil, nil)
decide("unknown listing probability", "Check AH", {}, 300, nil, 10)
decide("unknown net sale price", "Check AH", {}, nil, 0.8, 10)
decide("strong estimate without deposit", "Try AH", {}, 301, 0.5, nil)
decide("uncertain gain without deposit", "Check AH", {}, 150, 0.25, nil)
decide("poor vendor loot without quotes", "Vendor", {quality = 0}, nil, nil, nil)
decide("poor equipment could have a market", "Check AH", {quality = 0, equippable = true}, nil, nil, nil)
decide("poor loot with real market evidence", "Try AH", {quality = 0}, 300, 0.75, 10)

-- A profitable lookalike must never override a restriction on the hovered copy.
decide("equipped gear", "Keep", {equipped = true, bound = true}, 10000, 1, 1)
decide("quest item", "Keep", {quest = true}, 10000, 1, 1)
decide("damaged gear", "Keep", {damaged = true}, 10000, 1, 1)
decide("soulbound item with a vendor price", "Vendor", {bound = true}, 10000, 1, 1)
decide("conjured item with a vendor price", "Vendor", {conjured = true}, 10000, 1, 1)
decide("soulbound item without sale value", "Keep", {bound = true, vendorCopper = 0}, 10000, 1, 1)
decide("unknown AH restriction may be temporary", "Keep", {auctionable = false}, 10000, 1, 1)

local link = "|cffffffff|Hitem:2589:0:0:0:0:0:0:0|h[Linen Cloth]|h|r"
local function getInfo()
    return "Linen Cloth", link, 1, 5, 1, "Trade Goods", "Cloth", 20, "", 132889, 100, 7, 5, 0
end
GetItemInfo = getInfo
C_Item = {GetItemInfo = getInfo}
local prices = {
    AvgSell = 310, DBMinBuyout = 300, DBMarket = 300,
    ["SaleRate * 1000 + 1"] = 751, ["DBRegionSaleRate * 1000 + 1"] = 501,
}
TSM_API = {
    ToItemString = function() return "i:2589" end,
    GetCustomPriceValue = function(source, itemString)
        assert(itemString == "i:2589", "Unexpected TSM item identity")
        return prices[source]
    end,
}
check("TSM seller data on the hovered copy", "Try AH", ns.GetItemSaleAdvice(link, {bound = false}))
check("another copy of the same item is bound", "Vendor", ns.GetItemSaleAdvice(link, {bound = true}))
check("the next tradable copy is evaluated again", "Try AH", ns.GetItemSaleAdvice(link, {bound = false}))

-- Forever uses duration 3 for 24h. Request one unit for both APIs even when
-- the hovered stack contains 20 items. Re-read the fee for each instance.
local bagLocation, status, args = {}, 2, nil
Enum = {ItemCommodityStatus = {Item = 1, Commodity = 2}}
C_AuctionHouse = {
    GetItemCommodityStatus = function(location)
        assert(location == bagLocation)
        return status
    end,
    CalculateCommodityDeposit = function(id, duration, count)
        args = {"commodity", id, duration, count}
        return 600
    end,
    CalculateItemDeposit = function(location, duration, count)
        args = {"item", location, duration, count}
        return 10
    end,
}
local bagCopy = {location = bagLocation, stackCount = 20}
check("expensive commodity deposit tips the decision", "Vendor", ns.GetItemSaleAdvice(link, bagCopy))
assert(args and args[1] == "commodity" and args[2] == 2589 and args[3] == 3 and args[4] == 1)
status, args = 1, nil
check("item deposit uses the actual location", "Try AH", ns.GetItemSaleAdvice(link, bagCopy))
assert(args and args[1] == "item" and args[2] == bagLocation and args[3] == 3 and args[4] == 1)
TSM_API.GetActiveProfile = function() return "Farmer" end
TSM_API.GetGroupPathByItem = function() return "Materials`Cloth" end
TradeSkillMasterDB = {
    ["p@Farmer@userData@groups"] = {Materials = {Auctioning = {"Sell cloth", override = true}}},
    ["p@Farmer@userData@operations"] = {Auctioning = {["Sell cloth"] = {duration = 2}}},
}
local durationVerdict, durationDetail = ns.GetItemSaleAdvice(link, bagCopy)
assert(durationVerdict == "Try AH" and args[3] == 2 and durationDetail:find("8h deposit", 1, true))
TradeSkillMasterDB = nil
status, args = 0, nil
local verdict, detail = ns.GetItemSaleAdvice(link, bagCopy)
check("no commodity classification gives no fee quote", "Try AH", verdict, detail)
assert(args == nil and detail:lower():find("before deposit", 1, true))
status = 1
C_AuctionHouse.CalculateItemDeposit = function() error("AH unavailable") end
verdict, detail = ns.GetItemSaleAdvice(link, bagCopy)
check("fee query unavailable away from the AH", "Try AH", verdict, detail)
assert(detail:lower():find("before deposit", 1, true))

-- Different random suffixes of the same base item have different TSM quotes.
-- Keep time fixed to exercise the hover cache, then advance beyond its lifetime.
local expensive = "|cff1eff00|Hitem:15213:0:0:0:0:0:1200:0|h[Mercenary Blade of the Bear]|h|r"
local cheap = "|cff1eff00|Hitem:15213:0:0:0:0:0:1201:0|h[Mercenary Blade of the Boar]|h|r"
local keys = {[expensive] = "i:15213:1200", [cheap] = "i:15213:1201"}
local seen, asks, now = {}, {["i:15213:1200"] = 10000, ["i:15213:1201"] = 50}, 100
GetTime = function() return now end
TSM_API.ToItemString = function(hoverLink) return keys[hoverLink] end
TSM_API.GetCustomPriceValue = function(source, itemString)
    if source == "DBMinBuyout" then
        seen[itemString] = (seen[itemString] or 0) + 1
        return asks[itemString]
    elseif source == "DBRegionSaleRate * 1000 + 1" then
        return 501
    end
end
check("valuable suffix", "Try AH", ns.GetItemSaleAdvice(expensive, {}))
check("cheap suffix shares a base ID only", "Vendor", ns.GetItemSaleAdvice(cheap, {}))
check("same suffix can reuse just its market evidence", "Try AH", ns.GetItemSaleAdvice(expensive, {}))
assert(seen[keys[expensive]] == 1 and seen[keys[cheap]] == 1)
asks[keys[expensive]], now = 50, now + 60
check("expired price cache sees the new ask", "Vendor", ns.GetItemSaleAdvice(expensive, {}))
assert(seen[keys[expensive]] == 2)

print("Farm Watch item sale advice passed")
