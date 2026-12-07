-- From the addon directory: lua tests/RouteEarnings.lua
local ns = {}
for _, file in ipairs({"VendorFarms", "Opportunities", "Prices", "Routes", "EventRoutes", "FarmRoutes",
        "Yield", "YieldLeveling", "YieldHighLevel", "Levels", "FarmLocation", "RunRankings", "RecommendationSignals",
        "SalesSources", "SaleEstimates", "Recommendations"}) do
    assert(loadfile(file .. ".lua"))("ForeverFarmWatch", ns)
end

local date = { year=2027, month=3, monthDay=18, weekday=5, hour=12 }
C_DateAndTime = {GetCurrentCalendarTime = function() return date end}
local reports, payouts = {}, {}
ns.GetRouteRunHistory = function() return reports end
ns.GetFarmRunSettlements = function() return {byRunID = payouts} end
local function run(id, focus, copper, seconds)
    return { runID=id, itemID=focus, elapsed=seconds, level=43, coin=copper, items={},
        kills=1, allKills=1, killFilter=true }
end
reports = {run(1,4093,0,1200), run(2,4092,0,2400), run(3,6889,5,3600)}
payouts = {
    [1]={knownNet=420,net=420,remainingUnits=0}, [2]={knownNet=580,net=580,remainingUnits=0},
    [3]={knownNet=5,net=5,remainingUnits=0},
}
assert(ns.GetFarmRouteID(4092) == ns.GetFarmRouteID(4093))
assert(ns.GetFarmRouteID(11402) == ns.GetFarmRouteID(11403))
assert(ns.GetFarmRouteID(4479) == ns.GetFarmRouteID(7068))
assert(ns.GetFarmRouteID(4479) ~= ns.GetFarmRouteID(4480))
local ranks = ns.GetMeasuredRouteRanks("mine",43,true,{rankBasis="cash"})
assert(#ranks == 2 and ranks[1].cash == 1000 and ranks[1].cashPerHour == 1000)
assert(ranks[1].runs == 2 and ranks[1].elapsed == 3600 and ranks[1].cashSettled)
assert(ranks[2].routeID == ns.GetFarmRouteID(6889))
local function findSite(result,itemID)
    local match
    for _, row in ipairs(result.rows) do
        if row.routeID == ns.GetFarmRouteID(itemID) then assert(not match); match = row end
    end
    return assert(match)
end
local gains = ns.GetFarmRecommendations("mine",43,"earnings")
assert(findSite(gains,4092).usedCash and findSite(gains,4092).sortPerHour == 1000)
assert(findSite(gains,6889).eventSignal == nil)
date = {year=2026,month=12,monthDay=5,weekday=7,hour=12}
assert(findSite(ns.GetFarmRecommendations("mine",43,"earnings"),6889).eventSignal)
-- The raid's prep entry and the warrior turn-in share a site; preserve the richer model
-- and carry the demand for its second loot item into the event card.
GetCurrentRegion = function() return 1 end
GetServerTime = function() return 1796817200 end
ns.GetTSMBuyout = function(id) if id == 7068 then return 800 end end
ns.GetTSMMarketValue = function(id) if id == 7068 then return 500 end end
local sources = ns.GetFarmSaleSources
ns.GetFarmSaleSources = function(id, ...)
    if id == 7068 then return {ask=800, market=500, regionRate=0.5} end
    return sources(id, ...)
end
local seasonal = ns.GetFarmRecommendations("mine",43,"earnings")
local circle = findSite(seasonal,4479)
assert(circle.estimate and circle.eventSignal and circle.eventSignal.itemID == 7068)
assert(circle.eventSignal.marketSupport and seasonal.eventPick == circle)
local canyon = {mode="area",mapID=1442,area="Sishir Canyon"}
local localPick = ns.GetFarmRecommendations("mine",43,"earnings",canyon)
assert(#localPick.rows==1 and localPick.best.itemID==3182 and localPick.untriedPick==localPick.best)
assert(not localPick.eventPick and not ns.GetFarmRecommendations("gathering",43,"sales",canyon).best)
local lake = {mode="area",mapID=1442,area="Mirkfallon Lake"}
assert(ns.GetFarmRecommendations("gathering",43,"gross",lake).best.itemID==21071)
-- Outstanding stock and ambiguous fees must retain the forecast and display actual cash separately.
payouts[2].remainingUnits = 2
local pending = findSite(ns.GetFarmRecommendations("mine",43,"earnings"),4092)
assert(not pending.usedCash and pending.measured.remainingUnits == 2 and pending.measured.closedRuns == 1)
payouts[2].remainingUnits = 0
payouts[2].net = nil
assert(not findSite(ns.GetFarmRecommendations("mine",43,"earnings"),4092).usedCash)
payouts[2].net = -1080; payouts[2].knownNet = -1080
assert(findSite(ns.GetFarmRecommendations("mine",43,"earnings"),4092).sortPerHour == -660)
assert(not findSite(ns.GetFarmRecommendations("mine",43,"sales"),4092).usedCash)
reports = {}
local projected = findSite(ns.GetFarmRecommendations("mine",43,"earnings"),4092)
assert(projected.kind == "projected" and projected.paceBasis == "Assumed pace")
assert(#projected.estimate.parts == 2)
local expected = (713 * 1467 + 1296 * 304) / 5106 * 40
assert(math.abs(projected.sale.perHour - expected) < 0.0001)
ns.GetRunItemInfo = function(id)
    if id == 4092 then return "Prismatic Basilisk Scale", "Market", nil, 0, {evidence={ask=10000}} end
end
local newMarket = findSite(ns.GetFarmRecommendations("mine",43,"earnings"),4092)
local sawAuction
for _, part in ipairs(newMarket.sale.parts) do
    if part.itemID == 4092 then sawAuction = part.source == "Auction" end
end
assert(sawAuction, "profitable gray uses the same auction disposition as the tooltip")
print("Stable route IDs, off-season history, cash/forecast ranking and gray vendor floors passed")
