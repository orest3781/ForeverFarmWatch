local _, ns = ...

-- Run and transaction IDs are local to their original character. Keep the
-- accounts distinct while replaying their combined custody timeline.
local function scoped(owner, id)
    return #owner .. ":" .. owner .. ":" .. tostring(id)
end

local function copy(tableValue)
    local result = {}
    for field, value in pairs(tableValue) do result[field] = value end
    return result
end

local function otherPostings(source, settledIDs)
    local result = {}
    for id, post in pairs(source.postings or {}) do
        if not settledIDs[id] and post.itemID and post.itemString and not post.conflict then
            local start = post.postedAt or post.firstSeenAt
            local quantity = post.quantity or post.ownedQuantity
            if type(start) == "number" and type(quantity) == "number" and quantity > 0 then
                local hours = ({2, 8, 24})[post.duration] or 24
                local stop = post.outcomeAt or post.soldObservedAt or (quantity == 1 and post.soldAt)
                    or post.expectedEnd or (start + hours * 3600)
                if post.sawSale then stop = stop + 3600 + 300 end -- seller mail and TSM grouping
                local list = result[post.itemString] or {}
                list[#list + 1] = { start = start, stop = stop, count = quantity }
                result[post.itemString] = list
            end
        end
    end
    for _, list in pairs(result) do table.sort(list, function(a, b) return a.start < b.start end) end
    return result
end

function ns.BuildBankRunSettlements(requestedOwner, sources, mailEvents)
    local reports, refs, items, owners, byOwner, ledgers = {}, {}, {}, {}, {}, {}
    for owner in pairs(sources) do owners[#owners + 1] = owner end
    table.sort(owners)
    for _, owner in ipairs(owners) do
        local source = sources[owner]
        byOwner[owner] = {}
        ledgers[owner] = source.meta or {}
        local saved = {}
        for _, report in ipairs(source.reports or {}) do
            if not report.active and type(report.runID) == "number" and report.runID > 0 then saved[#saved + 1] = report end
        end
        table.sort(saved, function(a, b) return a.runID < b.runID end)
        for _, report in ipairs(saved) do
            if not byOwner[owner][report.runID] then
                local id = #reports + 1
                refs[id] = { owner = owner, id = report.runID }
                reports[id] = { owner = owner, runID = id, startedAt = report.startedAt, finishedAt = report.finishedAt,
                    items = report.items, coin = report.coin, startingStock = report.startingStock }
                byOwner[owner][report.runID] = id
                for _, item in ipairs(report.items or {}) do items[item.itemID] = true end
            end
        end
    end
    local events, costs, postings = {}, {}, {}
    for _, owner in ipairs(owners) do
        local source, settledIDs = sources[owner], {}
        for _, original in ipairs(source.events or {}) do
            if items[original.itemID] and type(original.key) == "string" then
                local e = copy(original)
                e.owner, e.key = owner, scoped(owner, original.key)
                events[#events + 1] = e
                local originalCost = source.postingCosts and source.postingCosts[original]
                if originalCost then
                    local cost = copy(originalCost)
                    if cost.auctionID then
                        if cost.postedAt then settledIDs[cost.auctionID] = true end
                        cost.auctionID = scoped(owner, cost.auctionID)
                    end
                    costs[e] = cost
                end
            end
        end
        postings[owner] = otherPostings(source, settledIDs)
    end
    local meta = copy(ledgers[requestedOwner] or {})
    meta.owners, meta.outstandingPostings = ledgers, postings
    local result = ns.BuildFarmRunSettlements(reports, events, meta, costs, mailEvents or {})
    for id, run in pairs(result.byRunID) do
        local ref = refs[id]
        run.runID = ref.id
        byOwner[ref.owner][ref.id] = run
    end
    result.byOwner, result.byRunID = byOwner, byOwner[requestedOwner] or {}
    return result
end
