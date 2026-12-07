local _, ns = ...
local DAY = 86400
local session, atAH, craftRefresh
local function now() return GetServerTime() end

local function bookFor(account)
    account.auctionWatch = account.auctionWatch or {version=1, sequence=0, visits={}, attempted={}}
    return account.auctionWatch
end

function ns.GetAuctionWatchBook()
    local account = ns.GetFarmBankAccount()
    return account and account.auctionWatch
end

-- Remember the recipes on the character that knows them, so a bank alt can
-- scan those outputs. A book that has not loaded cannot erase a prior scan.
local function shareCrafts()
    local account, key = ns.GetFarmBankAccount()
    if not account or not OneForAll then return end
    local ranks, observed = ns.ProfessionRanks()
    if not observed or not next(ranks) then return end
    local char = account.characters[key]
    char.watchCrafts = char.watchCrafts or {}
    for _, profession in ipairs(ns.FarmProfessions) do
        if not ranks[profession] then
            char.watchCrafts[profession] = nil
        elseif profession == "Mining" or not ns.IsGatheringProfession(profession) then
            local recipes = ns.GetFarmLearnedRecipes(profession, ranks[profession][1])
            if recipes then
                local products = {}
                for _, recipe in ipairs(recipes) do
                    if type(recipe.i) == "number" and recipe.i > 0 then
                        products[recipe.i] = recipe.n or ("Item " .. recipe.i)
                    end
                end
                char.watchCrafts[profession] = products
            end
        end
    end
end

local function targets(account, book)
    local items, queue = {}, {}
    local function add(id, name, origin, priority)
        if type(id) ~= "number" or id <= 0 then return end
        local item = items[id]
        if not item then
            item = {id=id, name=name or ("Item " .. id), origin=origin, priority=priority}
            items[id], queue[#queue+1] = item, item
        elseif priority < item.priority then
            item.name, item.origin, item.priority = name or item.name, origin, priority
        end
    end
    for id, name in pairs(ns.GetAuctionWatchCandidates("farms", {})) do add(id, name, "Farm catalog", 3) end
    for _, char in pairs(account.characters) do
        for _, run in ipairs(char.runs or {}) do
            for _, drop in ipairs(run.items or {}) do add(drop.itemID, drop.name, "Recorded loot", 1) end
        end
        for _, products in pairs(char.watchCrafts or {}) do
            for id, name in pairs(products) do add(id, name, "Learned craft", 2) end
        end
    end
    table.sort(queue, function(a, b)
        local first, second = book.attempted[a.id] or 0, book.attempted[b.id] or 0
        if first ~= second then return first < second end
        if a.priority ~= b.priority then return a.priority < b.priority end
        return a.id < b.id
    end)
    return queue
end

local function summarize(auctions)
    local amounts, prices, units = {}, {}, 0
    for _, row in ipairs(auctions) do
        local price, qty = row.unit, row.qty
        if type(price) == "number" and price > 0 and type(qty) == "number" and qty > 0 then
            if not amounts[price] then prices[#prices+1] = price end
            amounts[price] = (amounts[price] or 0) + qty
            units = units + qty
        end
    end
    table.sort(prices)
    local levels = {}
    for i = 1, math.min(3, #prices) do levels[i] = {prices[i], amounts[prices[i]]} end
    return levels, units
end

-- Replay from the seller ledger. Each resolved outcome belongs to at most
-- one preceding observation, even when multiple characters visit that day.
function ns.CompareAuctionWatch()
    local book = ns.GetAuctionWatchBook()
    if not book then return end
    local sellers = {}
    for _, visit in ipairs(book.visits) do
        if visit.sellerKey and next(visit.quotes) then
            local index = sellers[visit.sellerKey] or {}
            sellers[visit.sellerKey] = index
            for id, quote in pairs(visit.quotes) do
                index[id] = index[id] or {}
                table.insert(index[id], quote)
            end
        end
    end
    for key, index in pairs(sellers) do
        local ledger = ns.GetBankSellerLedger(key)
        if ledger.meta.complete then
            for _, list in pairs(index) do
                for _, quote in ipairs(list) do
                    quote.checkedAt, quote.outcome = now(), nil
                end
            end
            for _, event in ipairs(ledger.events) do
                local list, kind = index[event.itemID], event.kind
                if list and (kind == "auction" or kind == "expired" or kind == "cancelled") then
                    local cost = ledger.postingCosts[event] or {}
                    local stamp = cost.postedAt or event.time
                    for i = #list, 1, -1 do
                        local q = list[i]
                        if q.at < stamp then
                            if stamp - q.at <= DAY then
                                local o = q.outcome or {sold=0, expired=0, cancelled=0, proceeds=0,
                                    loss=0, unknownFees=0, postedUnits=0, receiptUnits=0}
                                q.outcome = o
                                local field = cost.postedAt and "postedUnits" or "receiptUnits"
                                o[field] = o[field] + event.quantity
                                if kind == "auction" then
                                    o.sold = o.sold + event.quantity
                                    o.proceeds = o.proceeds + event.netCopper
                                else
                                    o[kind] = o[kind] + event.quantity
                                    if cost.lostDeposit ~= nil then o.loss = o.loss + cost.lostDeposit
                                    else o.unknownFees = o.unknownFees + 1 end
                                end
                            end
                            break
                        end
                    end
                end
            end
        end
    end
end

local function changed()
    if ns.RefreshAuctionWatchView then ns.RefreshAuctionWatchView() end
end

local function finish(s, state)
    if session ~= s then return end
    session = nil
    s.visit.status = state
    if s.callback and s.search and s.search.Cancel then s.search.Cancel(s.item, s.callback) end
    changed()
end

local function nextItem(s)
    if session ~= s then return end
    local item = s.queue[s.index]
    if not item then return finish(s, "Finished") end
    s.index = s.index + 1
    s.book.attempted[item.id] = s.visit.id
    local function done(rows, reason, auctions)
        if session ~= s or s.item ~= item.id then return end
        s.item, s.callback = nil, nil
        if reason == "closed" then return finish(s, "Left AH") end
        if not reason and type(rows) == "table" and type(auctions) == "table" then
            local levels, units = summarize(auctions)
            local evidence = {itemID=item.id}
            ns.SetAuctionWatchEvidence(evidence, s.history[item.id], s.regions)
            s.visit.quotes[item.id] = {name=item.name, origin=item.origin, at=now(), levels=levels,
                units=units, partial=auctions.capped == true, rate=evidence.rate, basis=evidence.basis,
                qualifies=evidence.group == 1 and evidence.rate >= 0.75}
            s.visit.sampled = s.visit.sampled+1
        else
            s.visit.failed = s.visit.failed+1
        end
        changed()
        C_Timer.After(0.25, function() nextItem(s) end)
    end
    s.item, s.callback = item.id, done
    local ok, started, reason = pcall(s.search.Item, item.id, done, {pages=1})
    if not ok or started == false then done(nil, reason or "unavailable") end
end

local function start()
    local account = ns.GetFarmBankAccount()
    if not account then return end
    ns.ShareFarmRunHistory()
    shareCrafts()
    local book = bookFor(account)
    local stamp = now()
    local previous = book.visits[#book.visits]
    if previous and previous.status == "Scanning" then previous.status = "Interrupted" end
    while #book.visits > 0 and (#book.visits >= 60 or book.visits[1].opened < stamp-30*DAY) do
        table.remove(book.visits, 1)
    end
    ns.CompareAuctionWatch()
    local bank = ns.GetBankDraftOptions().name
    local _, _, realm, faction = ns.GetBankSellerIdentity()
    local queue = targets(account, book)
    book.sequence = book.sequence+1
    local visit = {id=book.sequence, opened=stamp, seller=bank, sellerKey=ns.FarmBankOwnerKey(bank, realm, faction),
        total=#queue, sampled=0, failed=0, quotes={}, status="Scanning"}
    book.visits[#book.visits+1] = visit
    local module = DaylightUI and DaylightUI.GetModule and DaylightUI:GetModule("AuctionHouse")
    local provider = module and module.ns
    local search = provider and module.enabled and not provider.mogul and provider.Search
    if not search or type(search.Item) ~= "function" or not DaylightUI.AuctionPrices then
        visit.status = "DaylightUI AH scanner unavailable"
        return changed()
    end
    session = {visit=visit, book=book, queue=queue, index=1, search=search,
        history=ns.ReadFarmSellHistory(stamp), regions={}}
    changed()
    nextItem(session)
end

local driver = CreateFrame("Frame")
for _, event in ipairs({"AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","PLAYER_ENTERING_WORLD",
    "PLAYER_LOGOUT","TRADE_SKILL_CLOSE","CRAFT_CLOSE","SKILL_LINES_CHANGED"}) do
    pcall(driver.RegisterEvent, driver, event)
end
driver:SetScript("OnEvent", function(_, event)
    if event == "AUCTION_HOUSE_SHOW" then
        if atAH then return end
        local token = {}
        atAH = token
        C_Timer.After(0, function() if atAH == token then start() end end)
    elseif event == "AUCTION_HOUSE_CLOSED" or event == "PLAYER_LOGOUT" then
        atAH = nil
        if session then finish(session, "Left AH") end
        if event == "PLAYER_LOGOUT" then shareCrafts(); ns.CompareAuctionWatch() end
    else
        if event == "PLAYER_ENTERING_WORLD" then C_Timer.After(2, ns.CompareAuctionWatch) end
        if not craftRefresh then
            craftRefresh = true
            C_Timer.After(1, function() craftRefresh = nil; shareCrafts() end)
        end
    end
end)
