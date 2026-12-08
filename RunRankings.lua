local _, ns = ...

local function marketPrice(itemID, prices)
    if prices[itemID] == nil then
        prices[itemID] = ns.GetTSMBuyout(itemID) or false
    end
    return prices[itemID]
end

local function rankBefore(a, b)
    if a.partial ~= b.partial then return not a.partial end
    if a.knownPerHour ~= b.knownPerHour then return a.knownPerHour > b.knownPerHour end
    if a.elapsed ~= b.elapsed then return a.elapsed > b.elapsed end
    if a.name ~= b.name then return a.name < b.name end
    if a.itemID then return not b.itemID or a.itemID < b.itemID end
    if b.itemID then return false end
    return a.routeID < b.routeID
end

local function cashBefore(a, b)
    if a.cashSettled ~= b.cashSettled then return a.cashSettled end
    if a.cashPerHour ~= b.cashPerHour then return (a.cashPerHour or -math.huge) > (b.cashPerHour or -math.huge) end
    if a.elapsed ~= b.elapsed then return a.elapsed > b.elapsed end
    return a.routeID < b.routeID
end

function ns.IndexFarmSites(catalog, mode, level)
    local sites = {}
    for _, target in ipairs(catalog) do
        local site = ns.GetFarmRouteID(target)
        local previous = sites[site]
        -- An event reagent can point at an existing year-round yield model.
        if ns.MatchesFarmLevel(target, mode, level) and
                (not previous or (target.yieldModel or target.yieldFarm) and not (previous.yieldModel or previous.yieldFarm)) then
            sites[site] = target
        end
    end
    return sites
end

function ns.GetMeasuredRouteRanks(mode, level, sameLevelOnly, context)
    mode = mode or "mine"
    level = level or (UnitLevel and UnitLevel("player"))
    if sameLevelOnly and (type(level) ~= "number" or level <= 0 or level % 1 ~= 0) then return {} end
    context = context or { reports = ns.GetRouteRunHistory() }
    local targets = context.sites or ns.IndexFarmSites(context.catalog or ns.GetFarmCatalog(context.opportunities), mode, level)

    local ranks, byRoute = {}, {}
    local prices = context.prices or {}
    local reports = context.reports or ns.GetRouteRunHistory()
    local settlements = #reports > 0 and ns.GetFarmRunSettlements(context).byRunID or {}
    for _, run in ipairs(reports) do
        local site = ns.GetFarmRouteID(run)
        local target = targets[site]
        if run.startMode == "camp" and (mode == "all" or (mode == "mine" and run.level and level and run.level <= level)) then
            target = run
        end
        if target and not run.active and run.elapsed > 0 and (not sameLevelOnly or run.level == level) then
            local rank = byRoute[site]
            if not rank then
                rank = {
                    itemID = target.itemID, routeID = site, target = target, name = target.startMode == "camp" and target.name or ns.routes[target.itemID].name,
                    latestRun = run,
                    runs = 0, elapsed = 0, kills = 0, targetKills = 0, units = 0,
                    knownValue = 0, unknownItems = 0, pendingItemInfo = false, missing = {},
                    cash = 0, cashRuns = 0, closedRuns = 0, remainingUnits = 0,
                }
                byRoute[site] = rank
                ranks[#ranks + 1] = rank
            end
            rank.runs = rank.runs + 1
            rank.elapsed = rank.elapsed + run.elapsed
            rank.kills = rank.kills + run.allKills
            rank.targetKills = rank.targetKills + run.kills
            rank.knownValue = rank.knownValue + run.coin
            local payout = settlements[run.runID]
            if payout then
                local cashRate = ns.FarmPayoutRate(payout, run.elapsed)
                if cashRate ~= nil then rank.hasObservedCash = true end
                rank.cash = rank.cash + payout.knownNet
                rank.cashRuns = rank.cashRuns + 1
                rank.remainingUnits = rank.remainingUnits + payout.remainingUnits
                if payout.net ~= nil and payout.remainingUnits == 0 then rank.closedRuns = rank.closedRuns + 1 end
            end
            for _, item in ipairs(run.items) do
                local source, price = ns.GetRecordedLootSaleSource(item, context)
                if source == "Auction" then price = marketPrice(item.itemID, prices) end
                if source == "Item info pending" then rank.pendingItemInfo = true end
                rank.units = rank.units + item.count
                if price then
                    rank.knownValue = rank.knownValue + price * item.count
                elseif not rank.missing[item.itemID] then
                    rank.missing[item.itemID] = true
                    rank.unknownItems = rank.unknownItems + 1
                end
            end
        end
    end
    for _, rank in ipairs(ranks) do
        rank.partial = rank.unknownItems > 0
        rank.knownPerHour = 3600 * rank.knownValue / rank.elapsed
        rank.cashSettled = rank.closedRuns == rank.runs
        if rank.cashRuns == rank.runs then rank.cashPerHour = 3600 * rank.cash / rank.elapsed end
        rank.missing = nil
    end
    table.sort(ranks, context.rankBasis == "cash" and cashBefore or rankBefore)
    return ranks
end
