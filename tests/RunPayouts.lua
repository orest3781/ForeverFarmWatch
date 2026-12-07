-- Run from the ForeverFarmWatch directory with: lua tests/RunPayouts.lua
local ns = {}
assert(loadfile("RunNativeReturns.lua"))("ForeverFarmWatch", ns)
assert(loadfile("RunSettlement.lua"))("ForeverFarmWatch", ns)
local complete = { complete = true, available = true }

local function run(id, at, count, coin)
    return { runID = id, startingStock = {}, startedAt = at - 1, finishedAt = at + 1, coin = coin or 0, items = {
        { itemID = 123, count = count, acquisitions = { { at = at, count = count, itemString = "i:123" } } },
    } }
end

local function event(key, kind, at, count, copper)
    return { key = key, itemID = 123, itemString = "i:123", kind = kind,
        time = at + (kind == "auction" and 3600 or 0), stackSize = count, quantity = count, netCopper = copper }
end

local function settle(reports, events, costs, receipts)
    local effective, matched = ns.GetFarmSettlementEvents(events, costs, receipts or {})
    return ns.BuildFarmRunSettlements(reports, effective, complete, matched).byRunID
end

local first, second = run(1, 100, 2, 10), run(2, 300, 2)
second.startingStock["i:123"] = 2
local expired = event("first-post", "expired", 180, 2)
local cancelled = event("relist", "cancelled", 240, 2)
local sale = event("receipt", "auction", 400, 3, 100)
local fees = {
    [expired] = { postedAt = 120, stockBefore = 2, lostDeposit = 11 },
    [cancelled] = { postedAt = 200, stockBefore = 2, lostDeposit = 5 },
}
local runs = settle({second, first}, {sale, cancelled, expired, sale}, fees)
assert(runs[1].lostDeposits == 16 and runs[1].provisionalUnits == 2)
assert(runs[2].lostDeposits == 0 and runs[2].provisionalUnits == 1)
assert(not runs[1].net and not runs[2].net and runs[1].knownNet == -6 and runs[2].knownNet == 0)
assert(runs[1].provisionalAuctionCopper + runs[2].provisionalAuctionCopper == 100)
assert(settle({first}, {expired, cancelled}, fees)[1].net == -6)

-- Three units from two runs share one verified stack deposit, down to the last copper.
local shared = event("shared-post", "expired", 500, 3)
local sharedFees = { [shared] = { postedAt = 320, stockBefore = 4, lostDeposit = 11 } }
runs = settle({second, first}, {shared}, sharedFees)
assert(runs[1].provisionalLostDeposits == 7 and runs[2].provisionalLostDeposits == 4)
assert(runs[1].lostDeposits == 0 and runs[2].lostDeposits == 0)
assert(runs[1].remainingUnits == 2 and runs[2].remainingUnits == 2)

-- An older one-unit posting can explain only one unit of a later three-unit receipt.
runs = settle({run(1, 100, 3)}, {sale}, {[sale] = {earliestPossiblePostedAt = 50, possiblePostingUnits = 1}})
assert(runs[1].provisionalUnits == 2 and runs[1].net == nil and runs[1].uncertainSaleEvents == 1)

-- A missing deposit cannot silently become free, even if a vendor receipt is seen first.
local vendor = event("merchant", "vendor", 170, 2, 25)
runs = settle({first}, {vendor, expired}, {[vendor]={vendorAt=170, stockBefore=2}})
assert(runs[1].knownNet == 35 and runs[1].net == nil and runs[1].unresolvedFeeEvents == 1)

-- The same native failure must not charge again when TSM later serializes the mail.
local native = { [77] = {auctionID = 77, itemID = 123, itemString = "i:123", quantity = 2,
    postedAt = 120, stockBefore = 2, outcome = "expired", outcomeAt = 180, verified = true, deposit = 11} }
local before = settle({first}, {}, {}, native)[1]
local after = settle({first}, {expired}, {[expired] = {postedAt = 120, auctionID = 77, lostDeposit = 11}}, native)[1]
assert(before.lostDeposits == 11 and before.net == -1)
assert(after.net == before.net and after.matchedFeeEvents == 1)

-- A sale of a different suffix cannot consume this run's stock.
local variant = event("variant", "auction", 500, 1, 200)
variant.itemString = "i:123:42"
assert(settle({first}, {variant}, {})[1].auctionUnits == 0)
print("Run payouts passed")
