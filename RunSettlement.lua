local _, ns = ...

-- TSM LibTSMWoW/Source/API/AuctionHouse.lua sets Forever to 2/8/24 hours.
-- Accounting may coalesce matching transactions within another five minutes.
local maxListingSeconds = 24 * 3600 + 300

local function whole(n)
    return type(n) == "number" and n >= 0 and n < math.huge and n % 1 == 0
end

local function positive(n)
    return whole(n) and n > 0
end

local function account()
    return { totalUnits = 0, auctionUnits = 0, vendorUnits = 0, auctionCopper = 0, vendorCopper = 0,
        failedUnits = 0, lostDeposits = 0, matchedFeeEvents = 0, unresolvedFeeEvents = 0, unpricedSales = 0,
        possibleLostDeposits = 0, possibleFeeEvents = 0, partialFeeEvents = 0, postedAuctionUnits = 0, outcomeOnlyUnits = 0, uncertainSaleEvents = 0,
        mailedUnits = 0, bankHeldUnits = 0, inTransitUnits = 0, bankSoldUnits = 0, bankAuctionCopper = 0,
        bankVendorCopper = 0, bankLostDeposits = 0, custodyUnverifiedUnits = 0, bankSellers = {},
        provisionalUnits = 0, provisionalAuctionCopper = 0, provisionalVendorCopper = 0, provisionalLostDeposits = 0,
        bankProvisionalUnits = 0, bankProvisionalAuctionCopper = 0, bankProvisionalVendorCopper = 0, bankProvisionalLostDeposits = 0 }
end

local function add(row, key, amount)
    row[key] = row[key] + amount
    row.run[key] = row.run[key] + amount
end

local function flag(row, key)
    row[key], row.run[key] = true, true
end

local function lotOrder(a, b)
    if a.at ~= b.at then return a.at < b.at end
    local ar, br = a.row and a.row.run.runID or 0, b.row and b.row.run.runID or 0
    if ar ~= br then return ar < br end
    return a.order < b.order
end

local function addLot(lots, row, at, count, key, holder, mailed, itemID, uncertain, checkpoint)
    if not positive(at) or count == 0 then return end
    itemID = itemID or row.itemID
    local group = lots[itemID] or {}
    lots[itemID] = group
    local lot = { row = row, at = at, initial = count, left = count, key = key, order = #group + 1,
        holder = holder, mailed = mailed, changes = {}, uncertain = uncertain, checkpoint = checkpoint }
    -- Collected mail enters during replay, between already indexed farm drops.
    if mailed then
        local index = #group + 1
        while index > 1 and lotOrder(lot, group[index - 1]) do index = index - 1 end
        table.insert(group, index, lot)
    else
        group[#group + 1] = lot
    end
end

local function inventory(reports)
    local runs, lots, checkpoints = {}, {}, {}
    for _, report in ipairs(reports) do
        if not report.active and positive(report.runID) and not runs[report.runID] then
            local run = account()
            run.runID, run.coin, run.items, run.owner = report.runID, report.coin or 0, {}, report.owner
            runs[report.runID] = run
            for _, item in ipairs(report.items or {}) do
                if positive(item.itemID) and positive(item.count) then
                    local row = account()
                    row.itemID, row.name, row.run = item.itemID, item.name, run
                    run.items[#run.items + 1] = row
                    add(row, "totalUnits", item.count)
                    local remainder, keys = item.count, {}
                    for _, batch in ipairs(item.acquisitions or {}) do
                        if positive(batch.at) and positive(batch.count)
                            and (not report.startedAt or batch.at >= report.startedAt)
                            and (not report.finishedAt or batch.at <= report.finishedAt) then
                            local count = math.min(remainder, batch.count)
                            if batch.itemString then keys[batch.itemString] = true end
                            addLot(lots, row, batch.at, count, batch.itemString, report.owner, nil, nil,
                                not batch.itemString or type(report.startingStock) ~= "table")
                            remainder = remainder - count
                        end
                    end
                    if remainder > 0 then
                        flag(row, "legacy")
                        addLot(lots, row, report.finishedAt, remainder, nil, report.owner, nil, nil, true)
                    end
                    if type(report.startingStock) == "table" and positive(report.startedAt) then
                        for key in pairs(keys) do
                            checkpoints[#checkpoints + 1] = { at = report.startedAt, opening = true, holder = report.owner,
                                itemID = item.itemID, itemString = key, stockBefore = report.startingStock[key] or 0,
                                runID = report.runID }
                        end
                    end
                end
            end
        end
    end
    for _, group in pairs(lots) do
        table.sort(group, lotOrder)
    end
    return runs, lots, checkpoints
end

-- Split the actual transaction copper, including rounding remainders. Shares
-- telescope to the original amount, even when a stack spans several runs.
local function share(copper, first, count, quantity)
    local remainder = copper % quantity
    return math.floor(copper / quantity) * count + math.floor(remainder * (first + count) / quantity)
        - math.floor(remainder * first / quantity)
end

local function candidates(group, key, base, at, holder)
    local owners, ownerCount, units = {}, 0, 0
    local available, simultaneous = {}, {}
    for _, lot in ipairs(group) do
        if lot.at > at then break end
        if lot.left > 0 and lot.holder == holder and (lot.key == key or (not lot.key and key == base)) then
            if lot.at < at or lot.checkpoint then
                available[#available + 1] = lot
                units = units + lot.left
                if lot.row and not owners[lot.row] then
                    owners[lot.row] = true
                    ownerCount = ownerCount + 1
                end
            else
                simultaneous[#simultaneous + 1] = lot
            end
        end
    end
    -- Ordering a drop or mailbox pickup against a sale in the very same second
    -- is not possible from saved server timestamps. Keep that receipt unresolved.
    if #simultaneous > 0 then
        for _, list in ipairs({ available, simultaneous }) do
            for _, lot in ipairs(list) do
                lot.uncertain = true
                if lot.row then flag(lot.row, "ambiguous") end
            end
        end
    end
    return available, owners, ownerCount, units
end

local function bankAccount(row, holder)
    local ledger = row.bankSellers[holder]
    if not ledger then
        ledger = { soldUnits = 0, auctionCopper = 0, vendorCopper = 0, lostDeposits = 0, heldUnits = 0, inTransitUnits = 0,
            provisionalUnits = 0, provisionalAuctionCopper = 0, provisionalVendorCopper = 0, provisionalLostDeposits = 0 }
        row.bankSellers[holder] = ledger
    end
    return ledger
end

local function addBank(row, holder, summaryKey, sellerKey, amount)
    add(row, summaryKey, amount)
    local item, run = bankAccount(row, holder), bankAccount(row.run, holder)
    item[sellerKey], run[sellerKey] = item[sellerKey] + amount, run[sellerKey] + amount
end

local function changeStock(lot, at, change)
    lot.left = lot.left + change
    lot.changes[#lot.changes + 1] = { at = at, left = lot.left }
end

-- A complete stack sold for a uniform unit price can be apportioned exactly.
-- A partial selection among fungible origins cannot: FIFO remains a projection
-- and both the selected lot and possible alternatives retain that uncertainty.
local function allocationUncertain(available, owners, ownerCount, units, quantity, uniform)
    local outside = false
    for _, lot in ipairs(available) do
        if not lot.row then outside = true break end
    end
    local mixed = ownerCount + (outside and 1 or 0) > 1
    if quantity > units or (mixed and (quantity ~= units or not uniform)) then
        for row in pairs(owners) do flag(row, "ambiguous") end
        for _, lot in ipairs(available) do lot.uncertain = true end
        return true
    end
    return false
end

-- A successful send removes stock immediately. Only a confirmed pickup
-- makes those copies eligible on the receiving character.
local function sendMail(action, lots)
    local mail = action.mail
    local base, left = "i:" .. mail.itemID, mail.quantity
    local available, owners, count, units = candidates(lots[mail.itemID], mail.itemString, base, action.at, mail.from)
    allocationUncertain(available, owners, count, units, left, true)
    for _, lot in ipairs(available) do
        local take = math.min(left, lot.left)
        if take == 0 then break end
        changeStock(lot, action.at, -take)
        local row = lot.row
        if row then
            if lot.uncertain then flag(row, "ambiguous") end
            if not lot.mailed then add(row, "mailedUnits", take) end
            if lot.holder ~= row.run.owner then addBank(row, lot.holder, "bankHeldUnits", "heldUnits", -take) end
            local endpoint = mail.to ~= row.run.owner and mail.to or mail.from
            addBank(row, endpoint, "inTransitUnits", "inTransitUnits", take)
        end
        action.cargo[#action.cargo + 1] = { row = row, count = take,
            uncertain = lot.uncertain or not action.senderChecked }
        left = left - take
    end
    if left > 0 then action.cargo[#action.cargo + 1] = { count = left } end
end

local function observePriorBags(mail, holder, at, lots, meta)
    if not whole(mail.stockBefore) or not lots[mail.itemID] then return end
    local tracked, external, older, prior, outside = 0, 0, 0, {}, {}
    local origin, mixed = nil, false
    for _, lot in ipairs(lots[mail.itemID]) do
        if lot.at > at or (mail.opening and lot.at == at) then break end
        if lot.holder == holder and lot.left > 0 and (lot.key == mail.itemString
            or (not lot.key and mail.itemString == "i:" .. mail.itemID)) then
            if lot.row then
                tracked = tracked + lot.left
                if lot.at < at then
                    prior[#prior + 1] = lot
                    older = older + lot.left
                    if origin and origin ~= lot.row then mixed = true end
                    origin = lot.row
                end
            else
                external = external + lot.left
                outside[#outside + 1] = lot
            end
        end
    end
    if older > mail.stockBefore then
        -- Verified failed listings are already reserved in their posting
        -- interval. Other observed auctions can also explain absent bagged units.
        local eligible, inAuctions, index = 0, 0, 1
        local listings = meta.outstandingPostings and meta.outstandingPostings[holder]
        for _, p in ipairs(listings and listings[mail.itemString] or {}) do
            if p.start <= at and at <= p.stop then
                while prior[index] and prior[index].at < p.start do
                    eligible = eligible + prior[index].left
                    index = index + 1
                end
                inAuctions = inAuctions + math.min(p.count, eligible - inAuctions)
            end
        end
        local covered = mail.stockBefore + inAuctions
        if older > covered then
            local missing = mixed and older or older - covered
            for i = #prior, 1, -1 do
                if missing == 0 then break end
                local lot = prior[i]
                local n = math.min(lot.left, missing)
                flag(lot.row, "custodyUncertain")
                add(lot.row, "custodyUnverifiedUnits", n)
                if holder ~= lot.row.run.owner then addBank(lot.row, holder, "bankHeldUnits", "heldUnits", -n) end
                changeStock(lot, at, -n)
                tracked, missing = tracked - n, missing - n
            end
            -- Mixed older runs cannot prove which copies remained. The
            -- observed bag count below becomes untracked inventory.
        end
    end
    local delta = math.max(0, mail.stockBefore - tracked) - external
    if delta > 0 then
        addLot(lots, nil, at, delta, mail.itemString, holder, true, mail.itemID, nil, true)
    elseif delta < 0 then
        for _, lot in ipairs(outside) do
            local take = math.min(lot.left, -delta)
            changeStock(lot, at, -take)
            delta = delta + take
            if delta == 0 then break end
        end
    end
end

local function receiveMail(action, lots, meta)
    local mail = action.mail
    local holder = mail.receiveOwner or mail.to
    observePriorBags(mail, holder, action.at, lots, meta)
    for _, part in ipairs(action.cargo) do
        local row = part.row
        if row then
            local endpoint = mail.to ~= row.run.owner and mail.to or mail.from
            addBank(row, endpoint, "inTransitUnits", "inTransitUnits", -part.count)
            if holder ~= row.run.owner then
                addBank(row, holder, "bankHeldUnits", "heldUnits", part.count)
                if not meta.owners[holder].complete then flag(row, "bankLedgerIncomplete") end
            end
        end
        addLot(lots, row, action.at, part.count, mail.itemString, holder, true, mail.itemID,
            part.uncertain or not whole(mail.stockBefore))
    end
end

local function creditSale(action, lot, take, offset, isAuction)
    local row, event = lot.row, action.event
    if not row then return end -- Earlier untracked bag stock consumes its share.
    local witnessed = (isAuction and action.posted) or (not isAuction and action.vendorAt)
    local provisional = lot.uncertain or not witnessed or not whole(action.cost.stockBefore)
    if provisional then
        lot.uncertain = true
        flag(row, "ambiguous")
    end
    add(row, provisional and "provisionalUnits" or (isAuction and "auctionUnits" or "vendorUnits"), take)
    local bank = lot.holder ~= row.run.owner
    if bank then
        addBank(row, lot.holder, "bankHeldUnits", "heldUnits", -take)
        if provisional then addBank(row, lot.holder, "bankProvisionalUnits", "provisionalUnits", take)
        else addBank(row, lot.holder, "bankSoldUnits", "soldUnits", take) end
    end
    if whole(event.netCopper) then
        local copper = share(event.netCopper, offset, take, event.quantity)
        local key, bankKey
        if provisional then
            key = isAuction and "provisionalAuctionCopper" or "provisionalVendorCopper"
            bankKey = isAuction and "bankProvisionalAuctionCopper" or "bankProvisionalVendorCopper"
        else
            key = isAuction and "auctionCopper" or "vendorCopper"
            bankKey = isAuction and "bankAuctionCopper" or "bankVendorCopper"
        end
        add(row, key, copper)
        if bank then addBank(row, lot.holder, bankKey, key, copper) end
    elseif not action.credited[row] then
        add(row, "unpricedSales", 1)
    end
    action.credited[row] = true
    if isAuction then
        add(row, action.posted and "postedAuctionUnits" or "outcomeOnlyUnits", take)
        if not action.posted then flag(row, "outcomeOnly") end
    end
    if not action.posted then lot.lastUnlinkedSale = math.max(lot.lastUnlinkedSale or 0, event.time) end
end

local function settleSale(action, available, owners, ownerCount, units, quantity, offset)
    local event = action.event
    local uniform = whole(event.netCopper) and event.netCopper % event.quantity == 0
    allocationUncertain(available, owners, ownerCount, units, quantity, uniform)
    local sold, isAuction = 0, event.kind == "auction"
    action.credited = action.credited or {}
    for _, lot in ipairs(available) do
        local take = math.min(lot.left, quantity - sold)
        if take == 0 then break end
        changeStock(lot, action.at, -take)
        creditSale(action, lot, take, offset + sold, isAuction)
        sold = sold + take
    end
end

local function settleFailure(action, available, owners, ownerCount, units)
    local event = action.event
    if #available == 0 then return end
    local uniform = action.posted and whole(action.cost.lostDeposit) and action.cost.lostDeposit % event.quantity == 0
    local mixed = allocationUncertain(available, owners, ownerCount, units, event.quantity, uniform)
    local exclusive = action.posted and ownerCount == 1 and not mixed and units >= event.quantity
    local confirmed = action.posted and whole(action.cost.lostDeposit)
    local custodyPost = false
    if action.posted and not confirmed then
        for _, lot in ipairs(available) do
            if lot.mailed then custodyPost = true break end
        end
    end
    action.unresolved = action.unresolved or {}
    for row in pairs(owners) do
        if not confirmed and not custodyPost then
            if exclusive then add(row, "failedUnits", event.quantity) end
            add(row, "unresolvedFeeEvents", 1)
            action.unresolved[row] = true
        end
    end
    if action.posted then
        -- The deposit can be verified even when the run that paid it cannot.
        -- Keep those FIFO shares provisional and release the stock on return.
        local left, charged = event.quantity, {}
        for _, lot in ipairs(available) do
            local take = math.min(lot.left, left)
            if take == 0 then break end
            if lot.row and (confirmed or custodyPost) then
                local row = lot.row
                add(row, "failedUnits", take)
                if confirmed then
                    local copper = share(action.cost.lostDeposit, event.quantity - left, take, event.quantity)
                    local provisional = lot.uncertain or not whole(action.cost.stockBefore)
                    local key = provisional and "provisionalLostDeposits" or "lostDeposits"
                    add(row, key, copper)
                    if provisional then flag(row, "ambiguous") end
                    if lot.holder ~= row.run.owner then
                        local bankKey = provisional and "bankProvisionalLostDeposits" or "bankLostDeposits"
                        addBank(row, lot.holder, bankKey, key, copper)
                    end
                end
                if not charged[row] then
                    if confirmed then
                        if not lot.uncertain and whole(action.cost.stockBefore) then add(row, "matchedFeeEvents", 1) end
                        if units < event.quantity then add(row, "partialFeeEvents", 1) end
                    else
                        add(row, "unresolvedFeeEvents", 1)
                        action.unresolved[row] = true
                    end
                    charged[row] = true
                end
            end
            changeStock(lot, action.at, -take)
            left = left - take
            action.held[#action.held + 1] = { lot = lot, count = take }
        end
    end
end

-- Some owned auctions disappear while offline. A matching scheduled expiry
-- supplies a possible debit only if that much stock was available throughout
-- the listing. Traced payouts and verified fees always take precedence.
local function possibleFees(steps, lots)
    local probes = {}
    for _, step in ipairs(steps) do
        local cost = step.cost
        if not step.sale and not step.posted and cost and positive(cost.probablePostedAt)
            and cost.probablePostedAt <= step.event.time and whole(cost.probableLostDeposit) then
            probes[#probes + 1] = step
        end
    end
    table.sort(probes, function(a, b)
        if a.cost.probablePostedAt ~= b.cost.probablePostedAt then return a.cost.probablePostedAt < b.cost.probablePostedAt end
        return a.event.key < b.event.key
    end)
    for _, step in ipairs(probes) do
        local cost, event = step.cost, step.event
        local start, stop = cost.probablePostedAt, event.time
        local base, row, mixed, units, eligible = "i:" .. event.itemID, nil, false, 0, {}
        for _, lot in ipairs(lots[event.itemID]) do
            if lot.at >= start then break end
            if lot.holder == event.owner and (lot.key == event.itemString or (not lot.key and event.itemString == base)) then
                local before, minimum = lot.initial, nil
                for _, change in ipairs(lot.changes) do
                    if change.at > stop then break end
                    if change.at < start then before = change.left
                    else minimum = math.min(minimum or before, change.left) end
                end
                if before > 0 then
                    if not lot.row or (row and row ~= lot.row) then mixed = true end
                    row = lot.row or row
                    local capacity = minimum or before
                    for _, hold in ipairs(lot.possible or {}) do
                        if hold.stop >= start then capacity = capacity - hold.count end
                    end
                    if capacity > 0 then
                        eligible[#eligible + 1] = { lot = lot, count = capacity }
                        units = units + capacity
                    end
                end
            end
        end
        if row and not mixed and units >= event.quantity then
            add(row, "possibleLostDeposits", cost.probableLostDeposit)
            add(row, "possibleFeeEvents", 1)
            if not (step.unresolved and step.unresolved[row]) then add(row, "unresolvedFeeEvents", 1) end
            local left = event.quantity
            for _, segment in ipairs(eligible) do
                local take = math.min(left, segment.count)
                if take == 0 then break end
                local lot = segment.lot
                lot.possible = lot.possible or {}
                lot.possible[#lot.possible + 1] = { stop = stop, count = take }
                left = left - take
            end
        end
    end
end

local function timeline(events, lots, costs, mailEvents, owners, checkpoints)
    local steps, seen = checkpoints, {}
    local earliest = {}
    for id, group in pairs(lots) do earliest[id] = group[1].at end
    for _, check in ipairs(checkpoints) do
        local first = earliest[check.itemID]
        if first and check.at < first then earliest[check.itemID] = check.at end
    end
    -- An auction ID represents one listing. Conflicting return candidates
    -- cannot debit it twice, including one verified and one offline candidate.
    local links = {}
    for event, cost in pairs(costs) do
        if cost.auctionID and (cost.postedAt or cost.probablePostedAt) then
            local id = tostring(cost.auctionID)
            local link = links[id] or {}
            links[id] = link
            local field = cost.postedAt and "confirmed" or "possible"
            if link[field] and link[field] ~= event.key then link[field] = true else link[field] = event.key end
        end
    end
    for _, event in ipairs(events) do
        local group = lots[event.itemID]
        local sale = event.kind == "auction" or event.kind == "vendor"
        local failure = event.kind == "expired" or event.kind == "cancelled"
        if (sale or failure) and group and positive(event.quantity) and positive(event.time) and event.time >= earliest[event.itemID]
            and type(event.key) == "string" and not seen[event.key] then
            seen[event.key] = true
            local cost = costs[event]
            if cost and cost.auctionID then
                local link = links[tostring(cost.auctionID)]
                if link and (link.confirmed or link.possible) ~= event.key then cost = nil end
            end
            local posted = cost and positive(cost.postedAt) and cost.postedAt <= event.time and event.kind ~= "vendor"
            local vendorAt = cost and event.kind == "vendor" and cost.vendorAt
            local at = posted and cost.postedAt or vendorAt or event.time
            if event.kind == "auction" and not posted then
                -- TSM reconstructs delivery time from the letter's remaining
                -- days. Cloth looted during the subsequent one-hour payment
                -- delay cannot explain even a provisional share of that sale.
                at = at - 3600 + 2
            end
            if not posted and positive(event.stackSize) and event.quantity > event.stackSize then
                -- Accounting can coalesce identical entries within five minutes.
                at = at - 300
            end
            local step = { at = at, event = event, posted = posted, vendorAt = vendorAt, cost = cost, sale = sale }
            steps[#steps + 1] = step
            if posted and failure then
                step.held = {}
                steps[#steps + 1] = { at = event.time, event = event, release = step.held }
            end
        end
    end
    local included, parcels = {}, {}
    for _, mail in ipairs(mailEvents or {}) do
        local holder = mail.receiveOwner or mail.to
        if lots[mail.itemID] and type(mail.key) == "string" and not included[mail.key]
            and owners[mail.from] and type(mail.to) == "string" and mail.from ~= mail.to
            and positive(mail.quantity) and positive(mail.sentAt) and type(mail.itemString) == "string" then
            included[mail.key] = true
            local cargo = {}
            local parcelKey = mail.sentOrder and table.concat({mail.from, mail.sentOrder, mail.sentAt, mail.itemString}, "|") or mail.key
            local checkpoint = parcels[parcelKey] or {}
            parcels[parcelKey] = checkpoint
            if whole(mail.sendStockBefore) then checkpoint.stockBefore = mail.sendStockBefore end
            steps[#steps + 1] = { at = mail.sentAt, mail = mail, cargo = cargo, order = mail.sentOrder or 0, sender = checkpoint }
            if positive(mail.receivedAt) and mail.receivedAt >= mail.sentAt and owners[holder]
                and (holder == mail.to or holder == mail.from) then
                steps[#steps + 1] = { at = mail.receivedAt, mail = mail, cargo = cargo, collect = true, order = mail.receivedOrder or 0 }
            end
        end
    end
    table.sort(steps, function(a, b)
        if a.at ~= b.at then return a.at < b.at end
        if a.opening or b.opening then
            if not (a.opening and b.opening) then return a.opening == true end
            if a.runID ~= b.runID then return a.runID < b.runID end
            return a.itemString < b.itemString
        end
        -- Use a release only after other events in the same uncertain second.
        if (a.release ~= nil) ~= (b.release ~= nil) then return b.release ~= nil end
        if a.mail or b.mail then
            -- Sends precede outcomes and pickups follow them within a server
            -- second. Replay same-second bag checkpoints in observation order.
            if not a.mail then return b.collect == true end
            if not b.mail then return not a.collect end
            if a.collect ~= b.collect then return not a.collect end
            if a.order ~= b.order then return a.order < b.order end
            local ai, bi = a.mail.partOrder or 0, b.mail.partOrder or 0
            if ai ~= bi then return ai < bi end
            return a.mail.key < b.mail.key
        end
        return a.event.key < b.event.key
    end)
    return steps
end

local function finish(row, complete)
    row.attributedUnits = row.auctionUnits + row.vendorUnits
    row.remainingUnits = row.totalUnits - row.attributedUnits
    row.knownNet = (row.coin or 0) + row.auctionCopper + row.vendorCopper - row.lostDeposits
    if (complete or row.totalUnits == 0) and not row.bankLedgerIncomplete and not row.custodyUncertain and not row.ambiguous
        and row.unresolvedFeeEvents == 0 and row.unpricedSales == 0 and row.uncertainSaleEvents == 0 then
        row.net = row.knownNet
    end
end

function ns.BuildFarmRunSettlements(reports, events, meta, postingCosts, mailEvents)
    local runs, lots, checkpoints = inventory(reports)
    local mailSources = {}
    local steps = timeline(events, lots, postingCosts or {}, mailEvents, meta.owners, checkpoints)
    for _, action in ipairs(steps) do
        local event = action.event
        if action.opening then
            observePriorBags(action, action.holder, action.at, lots, meta)
        elseif action.mail then
            if action.collect then
                receiveMail(action, lots, meta)
            else
                local sender, mail = action.sender, action.mail
                action.senderChecked = whole(sender.stockBefore)
                if action.senderChecked and not sender.applied then
                    observePriorBags({ itemID = mail.itemID, itemString = mail.itemString, stockBefore = sender.stockBefore },
                        mail.from, action.at, lots, meta)
                    sender.applied = true
                end
                sendMail(action, lots)
                local sources = {}
                for _, part in ipairs(action.cargo) do
                    if part.row then
                        sources[#sources+1] = {run=part.row.run, count=part.count, uncertain=part.uncertain}
                    end
                end
                mailSources[mail.key] = sources
            end
        elseif action.release then
            for _, held in ipairs(action.release) do changeStock(held.lot, action.at, held.count) end
        else
            local base = "i:" .. event.itemID
            local key, stock = event.itemString or base, lots[event.itemID]
            local cutoff = action.at
            if (action.posted or action.vendorAt) and whole(action.cost.stockBefore) then
                observePriorBags({ itemID = event.itemID, itemString = key, stockBefore = action.cost.stockBefore },
                    event.owner, action.at, lots, meta)
            end
            local bound = action.cost and action.cost.earliestPossiblePostedAt
            if event.kind == "auction" and not action.posted and positive(bound) then cutoff = math.min(cutoff, bound) end
            local available, owners, count, units = candidates(stock, key, base, cutoff, event.owner)
            if action.sale then
                local constrained = event.quantity
                if cutoff < action.at and whole(action.cost.possiblePostingUnits) then
                    constrained = math.min(constrained, action.cost.possiblePostingUnits)
                end
                if constrained > 0 then settleSale(action, available, owners, count, units, constrained, 0) end
                if constrained < event.quantity then
                    local later, other, n, left = candidates(stock, key, base, action.at, event.owner)
                    settleSale(action, later, other, n, left, event.quantity - constrained, constrained)
                end
                if cutoff < action.at and units < constrained then
                    local uncertain = {}
                    for _, lot in ipairs(stock) do
                        if lot.at >= action.at then break end
                        if lot.row and lot.holder == event.owner and lot.at >= cutoff and lot.left > 0
                            and (lot.key == key or (not lot.key and key == base)) and not uncertain[lot.row] then
                            uncertain[lot.row] = true
                            flag(lot.row, "ambiguous")
                            add(lot.row, "uncertainSaleEvents", 1)
                        end
                    end
                end
            else
                settleFailure(action, available, owners, count, units)
                if not action.posted then
                    -- An outcome-only sale or vendor receipt can have used
                    -- other bag stock while the farmed copy was on the AH.
                    local earliest = event.time - maxListingSeconds
                    local possible = action.cost and action.cost.probablePostedAt
                    if positive(possible) and possible <= event.time then earliest = possible end
                    local eligibleAt = positive(possible) and math.min(possible, cutoff) or cutoff
                    for _, lot in ipairs(stock) do
                        if lot.at >= eligibleAt then break end
                        if lot.row and lot.holder == event.owner and not owners[lot.row] and (lot.key == key or (not lot.key and key == base))
                            and lot.lastUnlinkedSale and lot.lastUnlinkedSale >= earliest and lot.lastUnlinkedSale <= event.time then
                            owners[lot.row] = true
                            flag(lot.row, "ambiguous")
                            add(lot.row, "unresolvedFeeEvents", 1)
                            action.unresolved = action.unresolved or {}
                            action.unresolved[lot.row] = true
                        end
                    end
                end
            end
        end
    end
    possibleFees(steps, lots)
    for _, run in pairs(runs) do
        local ledger = meta.owners and meta.owners[run.owner] or meta
        finish(run, ledger.complete)
        for _, row in ipairs(run.items) do
            finish(row, ledger.complete)
            row.run = nil
        end
        table.sort(run.items, function(a, b) return a.itemID < b.itemID end)
    end
    return { byRunID = runs, mailSources = mailSources, meta = meta, ledgerAvailable = meta.available, ledgerComplete = meta.complete }
end

function ns.GetFarmRunSettlements(context)
    context = context or {}
    if context.settlements then return context.settlements end
    local reports = context.reports or ns.GetRouteRunHistory()
    local events, meta = context.events, context.meta
    if not events then events, meta = ns.GetRunLedgerEvents() end
    local costs = context.postingCosts or (ns.GetFarmPostingCosts and ns.GetFarmPostingCosts(events))
    if ns.GetFarmSettlementEvents then events, costs = ns.GetFarmSettlementEvents(events, costs or {}, context.receipts) end
    if ns.GetFarmBankSources and not (context.events or context.meta or context.postingCosts or context.receipts) then
        local owner, sources, transfers = ns.GetFarmBankSources(reports, events, meta, costs)
        if owner then
            context.settlements = ns.BuildBankRunSettlements(owner, sources, transfers)
            return context.settlements
        end
    end
    context.settlements = ns.BuildFarmRunSettlements(reports, events, meta, costs)
    return context.settlements
end
