-- Run from the ForeverFarmWatch directory with lua tests/BankRunSettlement.lua.
local ns = {}
assert(loadfile("RunSettlement.lua"))("ForeverFarmWatch", ns)
assert(loadfile("BankRunSettlement.lua"))("ForeverFarmWatch", ns)

local item = 123
local function run(id, at, quantity)
    return { runID = id, startingStock = {}, startedAt = at - 1, finishedAt = at + 1, coin = 0,
        items = {{ itemID = item, count = quantity, acquisitions = {{ at = at, count = quantity, itemString = "i:123" }} }} }
end

local function event(key, at, kind, quantity, amount, merchantStock)
    return { key = key, time = at + (kind == "auction" and 3600 or 0), kind = kind, itemID = item, itemString = "i:123",
        quantity = quantity, stackSize = quantity, netCopper = amount, merchantStock = merchantStock }
end

local function mail(key, from, to, sentAt, receivedAt, quantity, stockBefore)
    return { key = key, from = from, to = to, sentAt = sentAt, receivedAt = receivedAt,
        itemID = item, itemString = "i:123", quantity = quantity, stockBefore = stockBefore, sendStockBefore = quantity }
end

local function source(reports, events, costs)
    costs = costs or {}
    for _, e in ipairs(events or {}) do
        if e.merchantStock then costs[e] = {vendorAt = e.time, stockBefore = e.merchantStock} end
    end
    return { reports = reports, events = events or {}, postingCosts = costs,
        meta = { complete = true, available = true } }
end

-- Sender's and recipient's identical IDs, partial local sale, two origin
-- characters, older non-farmed bag stock, and a shared expired bank posting.
local bankSale = event("same-key", 232, "auction", 4, 40)
local failed = event("expire", 270, "expired", 3)
local owners = {
    A = source({run(1, 100, 4)}, {event("same-key", 212, "vendor", 3, 210)}),
    C = source({run(1, 110, 2)}),
    Bank = source({run(1, 120, 1)}, {
        event("local", 213, "vendor", 1, 20, 1), bankSale, failed, event("sale", 280, "auction", 2, 200) },
        {[failed] = { auctionID = 5, postedAt = 250, lostDeposit = 5 }}),
}
local transfers = {mail("a", "A", "Bank", 200, 215, 3, 2), mail("c", "C", "Bank", 230, 240, 2)}
transfers[1].sendStockBefore, transfers[2].stockBefore = 4, 1
local all = ns.BuildBankRunSettlements("A", owners, transfers)
local a, c, bank = all.byRunID[1], all.byOwner.C[1], all.byOwner.Bank[1]
assert(a.provisionalVendorCopper == 70 and a.bankProvisionalAuctionCopper == 120 and a.bankProvisionalLostDeposits == 1 and not a.net)
assert(a.mailedUnits == 3 and a.bankProvisionalUnits == 3 and a.bankHeldUnits == 0 and a.inTransitUnits == 0)
assert(c.bankSellers.Bank.provisionalLostDeposits == 4 and c.bankSellers.Bank.heldUnits == 1)
assert(c.knownNet == 0 and c.bankProvisionalUnits == 1 and c.remainingUnits == 2)
assert(bank.net == 20 and bank.bankSoldUnits == 0 and bank.runID == a.runID)
assert(bankSale.key == "same-key" and bankSale.owner == nil)
assert(owners.Bank.postingCosts[failed].auctionID == 5)

-- A native return to the farmer restores the same copies only at pickup.
local shipment = mail("return", "A", "Bank", 150, 230, 1, 0)
owners = {
    A = source({run(1, 100, 1)}, {event("too soon", 180, "vendor", 1, 1000), event("after return", 235, "vendor", 1, 10, 1)}),
    Bank = source({}, {event("never collected here", 225, "auction", 1, 9999)}),
}
shipment.receiveOwner = "A"
a = ns.BuildBankRunSettlements("A", owners, {shipment}).byRunID[1]
assert(a.net == 10 and a.bankSoldUnits == 0 and a.inTransitUnits == 0 and a.mailedUnits == 1)
shipment.receivedAt = nil
a = ns.BuildBankRunSettlements("A", owners, {shipment,shipment}).byRunID[1]
assert(a.net == 0 and a.bankSellers.Bank.inTransitUnits == 1 and a.inTransitUnits == 1)
shipment.receivedAt, shipment.receiveOwner = 199, nil
a = ns.BuildBankRunSettlements("A", {A=owners.A}, {shipment}).byRunID[1]
assert(a.bankSoldUnits == 0 and a.inTransitUnits == 1)

-- Forwarding a stack between two visited alts preserves its original run.
owners.Second = source({}, {event("arrived later", 225, "vendor", 1, 100, 1)})
owners.Bank.meta.complete = false
a = ns.BuildBankRunSettlements("A", owners, {shipment, mail("forward", "Bank", "Second", 210, 220, 1, 0)}).byRunID[1]
assert(a.mailedUnits == 1 and a.bankSellers.Bank.heldUnits == 0)
assert(a.bankSellers.Second.soldUnits == 1 and a.bankVendorCopper == 100 and a.knownNet == 100)
assert(a.net == nil and a.bankLedgerIncomplete)

-- A posting already present before receipt cannot spend the new arrival.
owners.Bank = source({}, {bankSale}, {[bankSale] = {earliestPossiblePostedAt=140, possiblePostingUnits=4}})
a = ns.BuildBankRunSettlements("A", owners, {shipment}).byRunID[1]
assert(a.bankSoldUnits == 0 and a.bankHeldUnits == 1 and a.uncertainSaleEvents == 1)

-- A later exact bag count can expose unobserved dispositions. Missing
-- older copies stop collecting receipts until TSM or custody evidence explains them.
owners = {
    A=source({run(1, 100, 2)}), C=source({run(1, 110, 1)}),
    Bank=source({}, {event("sale", 300, "auction", 2, 40)}),
}
transfers = {mail("a", "A", "Bank", 150, 160, 2, 0), mail("c", "C", "Bank", 190, 200, 1, 0)}
all = ns.BuildBankRunSettlements("A", owners, transfers)
a, c = all.byRunID[1], all.byOwner.C[1]
assert(a.net == nil and a.custodyUnverifiedUnits == 2 and a.custodyUncertain and a.bankHeldUnits == 0)
assert(a.bankSoldUnits == 0 and c.bankProvisionalAuctionCopper == 20)
owners.Bank.postings = {[15]={itemID=item,itemString="i:123",postedAt=180,quantity=2,expectedEnd=290}}
a = ns.BuildBankRunSettlements("A", owners, transfers).byRunID[1]
assert(not a.custodyUncertain and a.bankProvisionalAuctionCopper == 40 and a.net == nil)

-- Several similar letters can be collected within one server second. Their
-- bag checkpoints are chronological even when parcel IDs have different lengths.
transfers = {}
for id = 9, 11 do
    local m = mail("mail:" .. id, "A", "Bank", 200, 240, 5, 3 + (id - 9) * 5)
    m.sentOrder, m.receivedOrder, m.sendStockBefore = id, id, 15 - (id - 9) * 5
    table.insert(transfers, 1, m)
end
owners = { A = source({run(1, 100, 15)}), Bank = source({}, {event("sale", 300, "auction", 18, 180)}) }
a = ns.BuildBankRunSettlements("A", owners, transfers).byRunID[1]
assert(not a.net and a.bankProvisionalAuctionCopper == 150 and a.bankProvisionalUnits == 15 and not a.custodyUncertain)

-- A link follows the actual send allocation, including owner-local run IDs.
assert(loadfile("MailReview.lua"))("ForeverFarmWatch",ns)
local origin, collision = run(1,100,4), run(1,400,4)
local cases = {A=source({origin}),Bank=source({collision})}
local account = {characters={A={runs={origin}},Bank={runs={collision}}}}
local letter = mail("tested", "A", "Bank", 200, 300, 4, 0)
local attachment = {units=4,transfers={letter}}
local result = ns.BuildBankRunSettlements("Bank",cases,{letter})
local report,label,owner = ns.GetFarmAttachmentReceipt(attachment,result,account)
assert(report==origin and owner=="A" and label=="Open run payout")
letter.quantity, letter.sendStockBefore, attachment.units = 2, nil, 2
result = ns.BuildBankRunSettlements("Bank",cases,{letter})
report,label = ns.GetFarmAttachmentReceipt(attachment,result,account)
assert(not report and label=="Source uncertain")
report,label = ns.GetFarmAttachmentReceipt({units=1,transfers={{key="unknown"}}},result,account)
assert(not report and label=="No matched run")
local sibling=run(2,130,2)
sibling.startingStock["i:123"]=4
cases.A=source({origin,sibling})
letter.sendStockBefore=6
result=ns.BuildBankRunSettlements("Bank",cases,{letter})
report,label=ns.GetFarmAttachmentReceipt(attachment,result,account)
assert(not report and label=="Source uncertain", "A partial send from two runs cannot identify the farm")
print("Bank run settlement passed")
