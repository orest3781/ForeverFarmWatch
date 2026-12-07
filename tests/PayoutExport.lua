-- Exercise the same account-wide replay and export used after switching to a bank alt.
local ns, events = {}, {}
CreateFrame = function()
    return { RegisterEvent = function() end, SetScript = function(_, _, callback) events[#events+1] = callback end }
end
GetServerTime = function() return 7000 end
for _, file in ipairs({"RunSalesLedger.lua", "RunSettlement.lua", "BankRunSettlement.lua", "RunDeposits.lua", "RunNativeReturns.lua", "PayoutExport.lua"}) do
    assert(loadfile(file))("ForeverFarmWatch", ns)
end
local farmer, bank, key = "Normal|Horde|Farmer", "Normal|Horde|Bank", "i:2589"
local run = {runID = 7, routeID = "cloth-circuit", itemID = 2589, name = "Cloth circuit", startedAt = 1,
    finishedAt = 1801, elapsed = 1800, coin = 10, estimatedPerHour = 10000, startingStock = {},
    openingSales = {perHour = 3000, knownPerHour = 3000, basis = "Route model"},
    items = {{itemID = 2589, count = 1, acquisitions = {{itemString = key, at = 100, count = 1}}}}}
local bankRun = {runID = 7, itemID = 1, name = "Bank's own route", elapsed = 300, startedAt = 2, finishedAt = 302,
    coin = 1, startingStock = {}, items = {}}
local ledger = {complete = true, available = true}
local account = {characters = {[farmer] = {name = "Farmer", runs = {run}}, [bank] = {name = "Bank", runs = {bankRun}}}}
ns.GetFarmBankAccount = function() return account, bank end
ns.ShareFarmRunHistory = function() end
local mail = {{key = "parcel", from = farmer, to = bank, sentAt = 1900, receivedAt = 1950,
    itemID = 2589, itemString = key, quantity = 1, sendStockBefore = 1, stockBefore = 0}}
local salesKey = "r@Normal@internalData@csvSales"
TradeSkillMasterDB = {
    [salesKey] = "itemString,stackSize,quantity,price,otherPlayer,player,time,source",
    ["r@Normal@internalData@csvCancelled"] = "itemString,stackSize,quantity,player,time",
    ["r@Normal@internalData@csvExpired"] = "itemString,stackSize,quantity,player,time\ni:2589,1,1,Bank,2200",
}
local archive = {quantities = {}, revision = 0}
local market = {[33] = {auctionID = 33, postedAt = 2000, outcome = "expired", outcomeAt = 2200, verified = true,
    itemID = 2589, itemString = key, quantity = 1, stockBefore = 1, deposit = 17},
    [34] = {auctionID = 34, postedAt = 2300, soldAt = 2500, sawSale = true, duration = 1,
    itemID = 2589, itemString = key, quantity = 1, stockBefore = 1}}
ns.GetFarmRunSettlements = function()
    local receipts, bankLedger = ns.ReadFarmSellerTSMArchive(archive, "Bank", "Normal", "Horde")
    local costs = ns.GetFarmPostingCosts(receipts, market)
    local effective, reconciled = ns.GetFarmSettlementEvents(receipts, costs, market)
    return ns.BuildBankRunSettlements(bank, {
        [bank] = {reports = {bankRun}, events = effective, meta = bankLedger, postingCosts = reconciled, postings = market},
        [farmer] = {reports = {run}, events = {}, meta = ledger},
    }, mail)
end
ns.ExportFarmRunPayouts()
local function payout(owner) return account.characters[owner].payouts.byRunID[7] end
assert(payout(farmer).knownNet == -7 and payout(farmer).bankLostDeposits == 17)
TradeSkillMasterDB[salesKey] = TradeSkillMasterDB[salesKey] .. "\ni:2589,1,1,1200,Buyer,Bank,6100,Auction"
for _ = 1, 2 do
    ns.ExportFarmRunPayouts()
    assert(payout(farmer).net == 1193 and payout(farmer).bankAuctionCopper == 1200)
    assert(payout(farmer).soldUnits == 1 and payout(farmer).remainingUnits == 0)
    assert(payout(bank).net == 1 and not payout(farmer).items)
end
market[34].stockBefore = 2
ns.ExportFarmRunPayouts()
assert(payout(farmer).net == nil and payout(farmer).knownNet == -7 and payout(farmer).soldUnits == 0)
market[34].stockBefore = 1
ns.ExportFarmRunPayouts()
if arg and arg[1] == "--emit-save" then
    local function write(v)
        if type(v) == "table" then
            io.write("{")
            for k, value in pairs(v) do io.write("["); write(k); io.write("]="); write(value); io.write(",") end
            io.write("}")
        elseif type(v) == "string" then io.write(("%q"):format(v))
        else io.write(tostring(v)) end
    end
    io.write("ForeverFarmWatchDB = "); write({bankAccounts = {["1|Normal|Horde"] = account}}); io.write("\n")
else
    print("Bank-alt payout export, revised receipts, owner-local IDs and provisional cash passed")
end
