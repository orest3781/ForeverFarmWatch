local _, ns = ...
local DAY = 86400
local HISTORY_DAYS, MIN_DAYS = 30, 3

-- The accounting ledger records quantities. Counting distinct
-- dates separately prevents one large stack from qualifying as repeated evidence.
function ns.ReadFarmSellHistory(now)
    local items, covered = {}, false
    local account = ns.GetFarmBankAccount()
    local cutoff = now - HISTORY_DAYS * DAY
    for key in pairs(account and account.characters or {}) do
        local events, meta = ns.GetFarmSellerAccounting(key)
        if meta.complete then
            covered = true
            for _, event in ipairs(events) do
                local kind, stamp = event.kind, event.time
                if (kind == "auction" or kind == "expired" or kind == "cancelled") and stamp >= cutoff and stamp <= now then
                    local id = event.itemID
                    local item = items[id] or {sold=0, expired=0, cancelled=0, total=0, days=0, dates={}}
                    items[id] = item
                    if kind == "auction" then kind = "sold" end
                    item[kind] = item[kind] + event.quantity
                    item.total = item.total + event.quantity
                    local date = math.floor(stamp / DAY)
                    if not item.dates[date] then
                        item.days = item.days + 1
                        item.dates[date] = true
                    end
                end
            end
        end
    end
    return items, covered
end

local function public(value)
    if issecretvalue and issecretvalue(value) then return end
    if type(value) == "table" and canaccesstable and not canaccesstable(value) then return end
    return value
end

function ns.ReadFarmSellBagSlot(bag, slot, skipped)
    local info = public(C_Container.GetContainerItemInfo(bag, slot))
    local id = info and public(info.itemID)
    if not id then return end
    local ctx = {}
    if ns.ReadFarmBagSaleContext(ctx, id, bag, slot) and ctx.bound == false and not ctx.quest
        and not ctx.damaged and ctx.auctionable ~= false then
        return id, public(info.hyperlink), public(info.stackCount), public(info.isLocked)
    end
    if skipped then
        local link = public(info.hyperlink)
        skipped[#skipped+1] = {itemID=id, name=link and link:match("%[(.-)%]"), count=public(info.stackCount),
            reason=ctx.quest and "Quest item" or ctx.bound and "Bound item" or ctx.damaged and "Damaged item"
                or ctx.auctionable == false and "Cannot auction" or "Eligibility unverified"}
    end
end

local function bagCandidates(add, stacks, skipped)
    local bags = C_Container
    if not (bags and bags.GetContainerNumSlots and bags.GetContainerItemInfo) then return end
    local last = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag or NUM_BAG_SLOTS or 4
    for bag = 0, last do
        for slot = 1, public(bags.GetContainerNumSlots(bag)) or 0 do
            local id, link, count, locked = ns.ReadFarmSellBagSlot(bag, slot, skipped)
            if id then
                add(id, link and link:match("%[(.-)%]"))
                if stacks and locked == false and link and type(count) == "number" and count > 0 then
                    stacks[id] = stacks[id] or {}
                    table.insert(stacks[id], {id=id, link=link, bag=bag, slot=slot, count=count})
                elseif skipped then
                    skipped[#skipped+1] = {itemID=id, name=link and link:match("%[(.-)%]"), count=count,
                        reason=locked and "Stack locked" or "Stack data pending"}
                end
            end
        end
    end
end

local function candidates(scope, history, stacks, skipped)
    local names = {}
    local function add(id, name)
        if type(id) == "number" and id > 0 then names[id] = names[id] or name or false end
    end
    if scope == "history" then
        for id in pairs(history) do add(id) end
    elseif scope == "bags" then
        bagCandidates(add, stacks, skipped)
    elseif scope == "farms" then
        for _, target in ipairs(ns.GetFarmCatalog()) do
            if not target.yieldFarm then add(target.itemID, target.name) end
            for _, drop in ipairs((target.yieldModel or target).loot or {}) do add(drop.itemID, drop.name) end
        end
    elseif scope == "crafts" then
        local ranks = ns.ProfessionRanks()
        for _, profession in ipairs(ns.FarmProfessions) do
            if ranks[profession] and (profession == "Mining" or not ns.IsGatheringProfession(profession)) then
                for _, recipe in ipairs(ns.GetFarmLearnedRecipes(profession, ranks[profession][1]) or {}) do
                    add(recipe.i, recipe.n)
                end
            end
        end
    end
    return names
end

local function saleEvidence(row, personal, regions)
    if personal and personal.days >= MIN_DAYS then
        row.group, row.basis, row.rate = 1, "Your auctions", personal.sold / personal.total
        return
    end
    local id = row.itemID
    if regions[id] == nil then regions[id] = ns.GetFarmRegionSaleRate("i:" .. id) or false end
    if regions[id] then
        row.group, row.basis, row.rate = 1, "TSM region", regions[id]
    elseif personal then
        row.group, row.basis, row.rate = 2, "Early history", personal.sold / personal.total
    else
        row.group, row.basis = 3, "No sale data"
    end
end

-- Watchlist snapshots freeze the same evidence used by What sells at scan time.
ns.GetAuctionWatchCandidates = candidates
ns.SetAuctionWatchEvidence = saleEvidence

local function compare(a, b)
    if a.group ~= b.group then return a.group < b.group end
    if a.rate ~= b.rate then return a.rate > b.rate end
    local daysA, daysB = a.personal and a.personal.days or 0, b.personal and b.personal.days or 0
    if daysA ~= daysB then return daysA > daysB end
    local unitsA, unitsB = a.personal and a.personal.total or 0, b.personal and b.personal.total or 0
    if unitsA ~= unitsB then return unitsA > unitsB end
    if a.name ~= b.name then return a.name < b.name end
    return a.itemID < b.itemID
end

function ns.GetFarmSellRanking(scope, history, regions, stacks, skipped)
    local rows, pending = {}, {}
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    for id, fallback in pairs(candidates(scope, history, stacks, skipped)) do
        local name, bind, quality
        if info then
            local itemName, _, q, _, _, _, _, _, _, _, _, _, _, binding = info(id)
            name, bind, quality = public(itemName), public(binding), public(q)
        end
        if not name then pending[id] = true end
        -- Previously auctioned items have demonstrated eligibility. For other
        -- candidates wait for item data before offering potentially bound output.
        if (name or history[id]) and quality ~= 7 and bind ~= 1 and (not bind or bind < 4) then
            local row = {itemID=id, name=name or fallback or "Loading item name…", personal=history[id]}
            saleEvidence(row, row.personal, regions)
            rows[#rows+1] = row
        elseif skipped then
            for _, stack in ipairs(stacks[id] or {}) do
                skipped[#skipped+1] = {itemID=id, name=name or fallback, count=stack.count,
                    reason=not name and "Item data pending" or "Cannot auction"}
            end
        end
    end
    table.sort(rows, compare)
    return rows, pending
end
