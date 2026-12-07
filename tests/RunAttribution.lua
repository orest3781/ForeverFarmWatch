-- From ForeverFarmWatch: lua tests/RunAttribution.lua
local ns = {}
CreateFrame = function() return {RegisterEvent = function() end, SetScript = function() end} end
assert(loadfile("RunSettlement.lua"))("ForeverFarmWatch", ns)
assert(loadfile("BankRunSettlement.lua"))("ForeverFarmWatch", ns)
assert(loadfile("RunDeposits.lua"))("ForeverFarmWatch", ns)
assert(loadfile("RunNativeReturns.lua"))("ForeverFarmWatch", ns)
assert(loadfile("VendorReceipts.lua"))("ForeverFarmWatch", ns)
local item, key = 2589, "i:2589"
local function run(id, at, quantity, opening)
    return { runID = id, startedAt = at - 1, finishedAt = at + 1, coin = 10, startingStock = opening,
        items = {{ itemID = item, count = quantity, acquisitions = {{ itemString = key, at = at, count = quantity }} }} }
end
local function event(id, kind, at, quantity, cash)
    return { key = id, kind = kind, itemID = item, itemString = key, time = at, stackSize = quantity,
        quantity = quantity, netCopper = cash }
end
local function source(runs, events, postings)
    events, postings = events or {}, postings or {}
    local costs = ns.GetFarmPostingCosts(events, postings)
    events, costs = ns.GetFarmSettlementEvents(events, costs, postings)
    return { reports = runs, events = events, postingCosts = costs, postings = postings, meta = { complete = true, available = true } }
end

-- Actual-shaped TSM records carry no auction ID. One native expired listing
-- and one uniquely witnessed sale explain these two receipts from the bank alt.
local failed = event("tsm-expired", "expired", 450, 1)
local income = event("tsm-sale", "auction", 4200, 1, 1200)
local postings = {
    [800] = { auctionID = 800, postedAt = 360, outcome = "expired", outcomeAt = 450, verified = true,
        itemID = item, itemString = key, quantity = 1, stockBefore = 1, deposit = 17 },
    [801] = { auctionID = 801, postedAt = 500, sawSale = true, soldAt = 600,
        itemID = item, itemString = key, quantity = 1, stockBefore = 1, duration = 1 },
}
local shipment = { key = "parcel", from = "Farmer", to = "Bank", sentAt = 200, receivedAt = 300,
    itemID = item, itemString = key, quantity = 1, sendStockBefore = 1, stockBefore = 0 }
local first = run(1, 100, 1, {})
local function bank(p, saleEvents)
    local sources = { Farmer = source({first}), Bank = source({}, saleEvents or {failed, income}, p or postings) }
    return ns.BuildBankRunSettlements("Bank", sources, {shipment}).byOwner.Farmer[1]
end
local result = bank()
assert(result.net == 1193 and result.knownNet == 1193)
assert(result.bankAuctionCopper == 1200 and result.bankLostDeposits == 17 and result.remainingUnits == 0)
assert(result.bankSellers.Bank.lostDeposits == 17 and result.bankSellers.Bank.soldUnits == 1)
-- Observing the same receipt twice and re-running the entire replay must be idempotent.
assert(bank(nil, {failed, income, income}).net == result.net)

-- A complete stack can be identified from one witnessed native sold event
-- and one ungrouped, full-size TSM receipt. A partial sale cannot consume it.
local stackReceipt = event("stack", "auction", 4200, 5, 4500)
local stackPost = {[99] = { auctionID = 99, itemID = item, itemString = key, quantity = 5,
    postedAt = 500, soldAt = 600, sawSale = true, stockBefore = 5, duration = 1 }}
assert(ns.GetFarmPostingCosts({stackReceipt}, stackPost)[stackReceipt].auctionID == 99)
stackReceipt.stackSize = 1
assert(not ns.GetFarmPostingCosts({stackReceipt}, stackPost)[stackReceipt].auctionID)
stackReceipt.stackSize = 5
local competingReceipt = event("another", "auction", 4201, 5, 4650)
local competingCosts = ns.GetFarmPostingCosts({stackReceipt, competingReceipt}, stackPost)
assert(not competingCosts[stackReceipt].auctionID and not competingCosts[competingReceipt].auctionID)

-- Mixed stock discovered when posting invalidates that cash attribution even
-- if the listing-to-sale link is exact. A confirmed earlier fee stays confirmed.
postings[801].stockBefore = 2
result = bank()
assert(result.net == nil and result.bankAuctionCopper == 0 and result.bankLostDeposits == 17)
assert(result.provisionalAuctionCopper <= 1200 and result.knownNet == -7)
postings[801].stockBefore = 1
local competing = { auctionID = 802, itemID = item, itemString = key, firstSeenAt = 502, quantity = 1 }
postings[802] = competing
result = bank()
assert(not result.net and result.provisionalAuctionCopper == 1200 and result.auctionCopper == 0)
postings[802] = nil

-- Without a verified sender checkpoint, pickup checkpoint or opening baseline
-- there is no proof these fungible goods were farmed on this particular run.
for _, field in ipairs({"sendStockBefore", "stockBefore"}) do
    local saved = shipment[field]
    shipment[field] = nil
    result = bank()
    assert(not result.net and result.knownNet == 10 and result.provisionalLostDeposits == 17)
    shipment[field] = saved
end
first.startingStock = nil
assert(bank().provisionalAuctionCopper == 1200 and not bank().net)
first.startingStock = {[key] = 1}
shipment.sendStockBefore = 2
result = bank()
assert(not result.net and result.bankAuctionCopper == 0 and result.knownNet == 10)
first.startingStock, shipment.sendStockBefore = {}, 1

-- Known earlier cloth is a competing origin. The second snapshot already
-- includes the first run's cloth; it must not be added a second time as external stock.
local later = run(2, 125, 1, {[key] = 1})
local merchant = event("merchant", "vendor", 150, 1, 300)
local function localSales(events, witnesses)
    local costs = {}
    ns.MatchFarmVendorReceipts(events, costs, witnesses)
    return ns.BuildFarmRunSettlements({ first, later }, events, { complete = true, available = true }, costs).byRunID
end
local function witness(at, quantity, cash, before)
    return { at = at, itemString = key, quantity = quantity, copper = cash, stockBefore = before }
end
local rows = localSales({merchant, event("merchant2", "vendor", 155, 1, 600)}, {witness(150, 1, 300, 2), witness(155, 1, 600, 1)})
assert(rows[1].vendorCopper == 0 and rows[2].vendorCopper == 0)
assert(rows[1].provisionalVendorCopper + rows[2].provisionalVendorCopper == 900)
assert(not rows[1].net and not rows[2].net)
rows = localSales({event("all", "vendor", 150, 2, 600)}, {witness(150, 2, 600, 2)})
assert(rows[1].net == 310 and rows[2].net == 310)
rows = localSales({event("all", "vendor", 150, 2, 600)})
assert(rows[1].vendorCopper == 0 and rows[2].vendorCopper == 0)
assert(rows[1].provisionalVendorCopper + rows[2].provisionalVendorCopper == 600)
rows = localSales({event("all", "vendor", 150, 2, 600)}, {witness(151, 2, 600, 4)})
assert(not rows[1].net and not rows[2].net) -- two more cloth were brought to the merchant

-- A posted lot and newly looted item in the same second cannot be ordered.
rows = localSales({event("same", "vendor", 125, 1, 600)})
assert(not rows[1].net and not rows[2].net and rows[1].vendorCopper == 0)
-- A bank receipt whose delivered timestamp precedes the one-hour payment delay
-- for this posting cannot confirm it, even if a sale status was later observed.
postings[801].soldAt, postings[801].soldObservedAt = nil, 605
result = bank(nil, {failed, event("tooEarly", "auction", 700, 1, 1200)})
assert(result.provisionalAuctionCopper == 0 and result.bankAuctionCopper == 0 and result.bankHeldUnits == 1)

-- Secure post capture can observe already-updated bags. Only retain an opening
-- stock checkpoint after the subsequent bag state corroborates the posted count.
local onEvent, hooks, balance, bags, owned = nil, {}, 2000, 3, {}
CreateFrame = function()
    return {RegisterEvent = function() end, SetScript = function(_, _, cb) onEvent = cb end}
end
GetTime = function() return 500 end
GetServerTime = GetTime
GetMoney = function() return balance end
C_Item = { GetItemID = function() return item end }
C_AuctionHouse = {
    PostCommodity = function() end, CalculateCommodityDeposit = function() return 10 end,
    GetAuctionInfoByID = function() return {itemKey = {itemID=item}} end,
}
hooksecurefunc = function(_, method, callback) hooks[method] = callback end
local capture = {
    GetCurrentFarmSellerArchive = function() return {postings=owned} end,
    GetFarmCarriedStockForPost = function() return bags end,
    GetFarmCarriedStock = function() return {[key]=bags} end,
}
assert(loadfile("RunDeposits.lua"))("ForeverFarmWatch", capture)
onEvent(nil, "PLAYER_LOGIN")
hooks.PostCommodity({}, 1, 2)
onEvent(nil, "AUCTION_HOUSE_AUCTION_CREATED", 101)
assert(owned[101].stockBefore == nil)
bags = 1
onEvent(nil, "BAG_UPDATE_DELAYED")
assert(owned[101].stockBefore == 3)
balance = balance - 10
onEvent(nil, "PLAYER_MONEY")
assert(owned[101].deposit == 10)
bags = 4
hooks.PostCommodity({}, 1, 1)
onEvent(nil, "AUCTION_HOUSE_AUCTION_CREATED", 102)
bags = 2 -- expected 3, so a later unrelated +1 cannot verify the checkpoint
onEvent(nil, "BAG_UPDATE_DELAYED")
bags = 3
onEvent(nil, "BAG_UPDATE_DELAYED")
assert(owned[102].stockBefore == nil)

local seller, timer = {}, nil
capture.GetCurrentFarmSellerArchive = function() return seller end
capture.GetFarmCarriedStock = function() return {[key]=bags} end
C_Timer = {After=function(_, cb) timer = cb end}
assert(loadfile("VendorReceipts.lua"))("ForeverFarmWatch", capture)
bags, balance = 6, 1000
onEvent(nil, "MERCHANT_SHOW")
bags = 4
onEvent(nil, "BAG_UPDATE_DELAYED")
balance = 1100
onEvent(nil, "PLAYER_MONEY")
timer()
assert(#seller.vendorWitnesses == 1 and seller.vendorWitnesses[1].stockBefore == 6)
local vendor = event("vendor", "vendor", GetServerTime(), 2, 100)
local matched = {}
capture.MatchFarmVendorReceipts({vendor}, matched, seller.vendorWitnesses)
assert(matched[vendor].vendorAt == GetServerTime() and matched[vendor].stockBefore == 6)
-- Identical observations during the same time window cannot identify this TSM row uniquely.
seller.vendorWitnesses[2] = seller.vendorWitnesses[1]
matched = {}
capture.MatchFarmVendorReceipts({vendor}, matched, seller.vendorWitnesses)
assert(not matched[vendor])
onEvent(nil, "MERCHANT_CLOSED")
print("Run attribution, linked bank income and deposit confidence passed")
