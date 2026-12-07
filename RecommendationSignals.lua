local _, ns = ...
local indexedOpportunities, indexedReports
local demand, quotes, recorded

local function indexOpportunities(opportunities)
    if indexedOpportunities == opportunities then return end
    indexedOpportunities, indexedReports = opportunities, nil
    demand, quotes, recorded = {}, {}, {}
    for _, entry in ipairs(opportunities) do
        if type(entry.days) == "number" and entry.days >= 0 and entry.event and entry.itemID and not entry.vendorCopper then
            local events = demand[entry.itemID] or {}
            events[#events + 1] = entry
            demand[entry.itemID] = events
        end
    end
end

local function quote(itemID)
    if quotes[itemID] then return quotes[itemID] end
    local prices = { ask = ns.GetTSMBuyout(itemID), market = ns.GetTSMMarketValue(itemID) }
    quotes[itemID] = prices
    return prices
end

function ns.GetRecommendationMarketSignal(itemID, opportunities)
    if type(itemID) ~= "number" or itemID < 1 or itemID > 4294967295 or itemID % 1 ~= 0 then return {} end
    indexOpportunities(opportunities or ns.GetOpportunities())
    return quote(itemID)
end

local function indexReport(run)
    if not run.itemID or not run.items then return end
    local site = ns.GetFarmRouteID(run)
    local seen = recorded[site] or {}
    recorded[site] = seen
    local skinned = {}
    for _, row in ipairs(run.modelRows or {}) do
        if row.skinning then skinned[row.itemID] = true end
    end
    for _, row in ipairs(run.items) do
        local id = row.itemID
        if demand[id] and row.count and row.count > 0 and row.source ~= "Vendor" and row.source ~= "No sale value" then
            local method = (row.skinning or skinned[id]) and "skinning" or "ordinary"
            if seen[id] ~= "ordinary" then seen[id] = method end
        end
    end
end

local function indexReports(reports)
    if indexedReports == reports then return end
    indexedReports, recorded = reports, {}
    if type(reports) ~= "table" then return end
    if reports.items then
        indexReport(reports)
    else
        for _, run in ipairs(reports) do indexReport(run) end
    end
end

local function savedSkinning(target)
    local settings = ns.GetCharacterSettings().yieldSkinning
    return type(settings) == "table" and settings[target.itemID] == true
end

local priority = { focus = 1, modeled = 2, recorded = 3 }
local function order(a, b)
    if a.marketSupport ~= b.marketSupport then return a.marketSupport end
    if a.days ~= b.days then return a.days < b.days end
    if a.match ~= b.match then return priority[a.match] < priority[b.match] end
    if a.event ~= b.event then return a.event < b.event end
    if a.name ~= b.name then return a.name < b.name end
    return a.itemID < b.itemID
end

function ns.GetRecommendationEventSignals(target, opportunities, reports, skinning, context)
    local signals = {}
    if not target or not target.itemID then return signals end
    indexOpportunities(opportunities or ns.GetOpportunities())
    if not next(demand) then return signals end
    indexReports(reports)
    if skinning == nil then skinning = savedSkinning(target) end
    local matched, skinOnly = {}, {}
    local model = target.yieldModel or target
    for _, row in ipairs(model.loot or {}) do
        local id = row.itemID
        if demand[id] and row.units and row.units > 0 then
            if not row.skinning or skinning then
                matched[id] = "modeled"
            else
                skinOnly[id] = true
            end
        end
    end
    if demand[target.itemID] and not target.vendorCopper and (not skinOnly[target.itemID] or matched[target.itemID]) then
        matched[target.itemID] = "focus"
    end
    for id, method in pairs(recorded[ns.GetFarmRouteID(target)] or {}) do
        if not matched[id] and (skinning or (method == "ordinary" and not skinOnly[id])) then matched[id] = "recorded" end
    end
    for id, match in pairs(matched) do
        local prices = quote(id)
        local evidence = ns.GetFarmSaleSources(id, context)
        local saleRate = evidence.personalRate
        if saleRate == nil or saleRate == 1 then saleRate = evidence.regionRate or saleRate end
        local supported = prices.ask and prices.market and prices.ask > prices.market and saleRate and saleRate > 0
        for _, entry in ipairs(demand[id]) do
            signals[#signals + 1] = {
                event = entry.event, when = entry.when, days = entry.days, itemID = id, name = entry.name,
                quantity = entry.quantity, unit = entry.unit, reason = entry.reason, match = match,
                ask = prices.ask, market = prices.market, marketSupport = supported == true, saleRate = saleRate,
            }
        end
    end
    table.sort(signals, order)
    return signals
end
