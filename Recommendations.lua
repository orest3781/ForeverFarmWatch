local _, ns = ...

local function groupRuns(history, level)
    local groups, hasCurrent, hasOther = {}, false, false
    for _, run in ipairs(history) do
        if not run.active and run.elapsed > 0 then
            local site = ns.GetFarmRouteID(run)
            local group = groups[site]
            if not group then
                group = { all = {}, current = {}, elapsed = 0, kills = 0, runs = 0 }
                groups[site] = group
            end
            group.all[#group.all + 1] = run
            if level and run.level == level then
                hasCurrent = true
                group.current[#group.current + 1] = run
                if run.killFilter then
                    group.elapsed = group.elapsed + run.elapsed
                    group.kills = group.kills + run.kills
                    group.runs = group.runs + 1
                end
            else
                hasOther = true
            end
        end
    end
    return groups, hasCurrent, hasOther
end

local function indexRanks(mode, level, sameLevel, context)
    local byID = {}
    for _, rank in ipairs(ns.GetMeasuredRouteRanks(mode, level, sameLevel, context)) do byID[rank.routeID] = rank end
    return byID
end

local function sameMobs(a, b)
    if not a or not b or #a == 0 or #a ~= #b then return false end
    for _, id in ipairs(a) do
        local found = false
        for _, other in ipairs(b) do
            if id == other then found = true break end
        end
        if not found then return false end
    end
    return true
end

local function comparablePace(target, groups, catalog)
    if not ns.GetFarmMobLevelRange then return end
    local low, high, elite = ns.GetFarmMobLevelRange(target)
    if not low then return end
    local npcs = ns.GetFarmTargetNPCIDs(target)
    local same = { match = "same", kills = 0, elapsed = 0, runs = 0 }
    local similar = { match = "similar", kills = 0, elapsed = 0, runs = 0 }
    for id, group in pairs(groups) do
        if group.runs > 0 and id ~= ns.GetFarmRouteID(target) and catalog[id] then
            local source = catalog[id]
            local min, max, isElite = ns.GetFarmMobLevelRange(source)
            if min and isElite == elite and low <= max and min <= high then
                local sample = sameMobs(npcs, ns.GetFarmTargetNPCIDs(source)) and same or similar
                sample.kills = sample.kills + group.kills
                sample.elapsed = sample.elapsed + group.elapsed
                sample.runs = sample.runs + group.runs
            end
        end
    end
    local sample = same.runs > 0 and same or similar
    if sample.kills > 0 then return sample end
end

local function describeMeasured(row, rank, levelMatched)
    row.kind, row.measured, row.levelMatched = "measured", rank, levelMatched
    row.partial, row.unknownItems = rank.partial, rank.unknownItems
    row.pendingItemInfo = rank.pendingItemInfo
    if not rank.partial then row.perHour = rank.knownPerHour end
    if not rank.partial or rank.knownPerHour > 0 then row.knownPerHour = rank.knownPerHour end
    row.pace = rank.kills * 3600 / rank.elapsed
    row.paceBasis = levelMatched and "This level" or "Other or unknown levels"
end

local function describeProjection(row, groups, catalog)
    local target = row.target
    local model = target.yieldModel or target
    local sample = comparablePace(target, groups, catalog)
    local samplePace = sample and sample.kills * 3600 / sample.elapsed
    local estimate = ns.EstimateFarmYield(target, samplePace)
    if not estimate then return end
    row.kind, row.estimate = "projected", estimate
    if not estimate.customPace and sample and estimate.pace == samplePace then row.paceSample = sample end
    if row.paceSample then
        row.paceBasis = row.paceSample.match == "same" and "Your same-mob pace" or "Your similar-route pace"
    elseif estimate.customPace then
        row.paceBasis = "Your pace"
    else
        row.paceBasis = model.paceBasis == "Scenario" and "Assumed pace" or model.paceBasis
    end
    row.pace, row.perHour = estimate.pace, estimate.perHour
    row.partial, row.unknownItems = estimate.perHour == nil, estimate.eligible - estimate.priced
    if not row.partial or estimate.knownPerHour > 0 then row.knownPerHour = estimate.knownPerHour end
end

local function eventSignals(row, context)
    local target, estimate = row.target, row.estimate
    if ns.GetRecommendationEventSignals then
        return ns.GetRecommendationEventSignals(target, context.opportunities, context.reports, estimate and estimate.skinning, context)
    end
    if target.days then
        return { { event = target.event, when = target.when, days = target.days,
            itemID = target.itemID, name = target.name, match = "focus", ask = row.unitPrice,
            quantity = target.quantity, unit = target.unit, reason = target.reason } }
    end
    return {}
end

local function rateTier(row)
    if row.sortPerHour ~= nil then return 2 end
    if row.sortKnownPerHour and row.sortKnownPerHour > 0 then return 1 end
    return 0
end

local function skinningOnlyFocus(target)
    local found = false
    for _, component in ipairs((target.yieldModel or target).loot or {}) do
        if component.itemID == target.itemID then
            if not component.skinning then return false end
            found = true
        end
    end
    return found
end

local function before(a, b)
    local at, bt = rateTier(a), rateTier(b)
    if at > 0 and bt > 0 and a.sortKnownPerHour ~= b.sortKnownPerHour then return a.sortKnownPerHour > b.sortKnownPerHour end
    if at ~= bt then return at > bt end
    local ad = a.eventSignal and a.eventSignal.days or math.huge
    local bd = b.eventSignal and b.eventSignal.days or math.huge
    if ad ~= bd then return ad < bd end
    if at == 0 and (a.sortUnit or 0) ~= (b.sortUnit or 0) then return (a.sortUnit or 0) > (b.sortUnit or 0) end
    if (a.kind == "measured") ~= (b.kind == "measured") then return a.kind == "measured" end
    if a.measured and b.measured then
        if a.levelMatched ~= b.levelMatched then return a.levelMatched end
        if a.measured.elapsed ~= b.measured.elapsed then return a.measured.elapsed > b.measured.elapsed end
    end
    if a.name ~= b.name then return a.name < b.name end
    return a.itemID < b.itemID
end

local function applySaleEstimate(row, group, basis, context)
    if row.measured then
        local reports = row.levelMatched and group.current or group.all
        row.sale = ns.GetMeasuredSaleEstimate(reports, context)
    elseif row.estimate then
        row.sale = ns.GetProjectedSaleEstimate(row.estimate, context)
    elseif not row.focusBlockedBySkinning then
        local source = row.target.vendorCopper and "Vendor" or "Market"
        row.focusSale = ns.GetUnitSaleEstimate(row.itemID, row.target.name, source, row.unitPrice, context)
    end
    if row.sale and row.sale.pendingItemInfo then row.pendingItemInfo = true end
    if basis == "earnings" and row.measured and row.measured.cashSettled then
        row.usedCash = true
        row.sortPerHour = row.measured.cashPerHour
        row.sortKnownPerHour = row.sortPerHour
    elseif basis == "gross" then
        row.sortPerHour, row.sortKnownPerHour, row.sortPartial = row.perHour, row.knownPerHour, row.partial
        row.sortUnit = row.unitPrice
    else
        if row.sale then
            row.sortPerHour, row.sortKnownPerHour, row.sortPartial = row.sale.perHour, row.sale.knownPerHour, row.sale.partial
        end
        row.sortUnit = row.focusSale and row.focusSale.perHour
    end
end

function ns.GetFarmRecommendations(mode, level, basis, location)
    mode = mode or "mine"
    level = level or (UnitLevel and UnitLevel("player"))
    if basis ~= "gross" and basis ~= "sales" then basis = "earnings" end
    local result = { mode = mode, level = level, basis = basis, rows = {} }
    local opportunities = ns.GetOpportunities()
    local context = { opportunities = opportunities, catalog = ns.GetFarmCatalog(opportunities),
        reports = ns.GetRouteRunHistory(), prices = {} }
    local catalog = ns.IndexFarmSites(context.catalog, mode, level)
    context.sites = catalog
    -- Other zones still contribute comparable kill rates and historical sales.
    local candidates = catalog
    if location and location.mode ~= "all" then
        candidates = {}
        for site, target in pairs(catalog) do
            if ns.MatchesFarmLocation(target, location) then candidates[site] = target end
        end
    end
    local skinning = ns.GetCharacterSettings().yieldSkinning
    for site, target in pairs(candidates) do
        local id = target.itemID
        local row = { target = target, itemID = id, routeID = site, name = (target.yieldModel or target).name,
            kind = "watch", partial = false, unknownItems = 0 }
        row.focusBlockedBySkinning = skinningOnlyFocus(target) and not (type(skinning) == "table" and skinning[id] == true)
        if target.vendorCopper then
            row.unitPrice = ns.GetVendorPrice(target)
            if row.unitPrice then row.priceSource = "Vendor" end
        elseif not row.focusBlockedBySkinning then
            if ns.GetRecommendationMarketSignal then
                local quote = ns.GetRecommendationMarketSignal(id, opportunities)
                row.unitPrice, row.market = quote.ask, quote.market
            else
                row.unitPrice = ns.GetTSMBuyout(id)
            end
            context.prices[id] = row.unitPrice or false
            if row.unitPrice then row.priceSource = "TSM" end
        end
        result.rows[#result.rows + 1] = row
    end
    local groups, hasCurrent, hasOther = groupRuns(context.reports, level)
    local current = hasCurrent and indexRanks(mode, level, true, context) or {}
    local all = hasOther and indexRanks(mode, level, false, context) or current
    for _, row in ipairs(result.rows) do
        local rank = current[row.routeID] or all[row.routeID]
        if rank then
            describeMeasured(row, rank, current[row.routeID] ~= nil)
        elseif row.target.yieldModel or row.target.yieldFarm then
            describeProjection(row, groups, catalog)
        end
        applySaleEstimate(row, groups[row.routeID], basis, context)
        row.signals = eventSignals(row, context)
        row.eventSignal = row.signals[1]
    end
    table.sort(result.rows, before)
    local pricedLead
    for _, row in ipairs(result.rows) do
        if not result.untriedPick and not row.measured then result.untriedPick = row end
        if not pricedLead and row.sortUnit and row.sortUnit > 0 then pricedLead = row end
        if row.eventSignal then
            local signal, old = row.eventSignal, result.eventPick and result.eventPick.eventSignal
            if not old or (signal.marketSupport and not old.marketSupport)
                    or (signal.marketSupport == old.marketSupport and signal.days < old.days) then
                result.eventPick = row
            end
        end
    end
    local first = result.rows[1]
    if first and (first.sortKnownPerHour or 0) > 0 then
        result.best = first
        result.bestBasis = first.sortPartial and "floor" or "rate"
    else
        result.best = result.eventPick or pricedLead or result.untriedPick or first
        if result.best then result.bestBasis = result.eventPick and "event" or pricedLead and "unit" or "route" end
    end
    return result
end
