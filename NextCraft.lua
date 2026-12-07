local _, ns = ...

-- Only plain cloth-to-bolt recipes are intermediate steps. Mooncloth, for
-- example, has extra requirements and cannot be promised from bag counts.
local boltItems = { [2996]=true, [2997]=true, [4305]=true, [4339]=true, [14048]=true }

local function difficulty(recipe, rank)
    if recipe.gr and rank >= recipe.gr then return 0, "Gray" end
    if recipe.g and rank >= recipe.g then return 1, "Green" end
    if recipe.y and rank >= recipe.y then return 2, "Yellow" end
    if recipe.y then return 3, "Orange" end
    return -1, "Difficulty unknown"
end

local function sourceFor(id, data)
    if data.VENDOR_PRICES and data.VENDOR_PRICES[id] then
        local limited = data.VENDOR_LIMITED and data.VENDOR_LIMITED[id]
        return limited and "Limited-stock vendor" or "Vendor", data.VENDOR_PRICES[id]
    end
    local route = ns.routes[id]
    if route then return route.name, nil, id end
    local src = data.REAGENT_SOURCES and data.REAGENT_SOURCES[id]
    if src then
        local list = src.d or src.sk
        local mob = type(list) == "table" and data.REAGENT_MOBS and data.REAGENT_MOBS[list[1]]
        if mob then
            local zone = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mob[2])
            return (src.d and "Hunt " or "Skin ") .. mob[1] .. (zone and " · " .. zone.name or "")
        end
        if src.c then return "Craft or check the auction house" end
        if src.de then return "Disenchant or check the auction house" end
    end
    return "Check the auction house or reagent source"
end

local function describeShortage(plan, row, id, name, deficit, data)
    local where, price, routeID = sourceFor(id, data)
    row.routeID = routeID
    plan.missing = plan.missing + deficit
    if price then
        plan.vendorCost = plan.vendorCost + price * deficit
        return ("Buy %d %s · %s (%s)"):format(deficit, name, where, ns.FormatMoney(price * deficit))
    end
    plan.otherShortage = true
    if routeID then return ("Farm %d %s · %s"):format(deficit, name, where) end
    return ("Need %d %s · %s"):format(deficit, name, where)
end

local function makePlan(recipe, inventory, bolts, data)
    local tier, color = difficulty(recipe, inventory.rank)
    local plan = { recipe=recipe, tier=tier, difficulty=color, rows={}, missing=0, vendorCost=0, prep=false }
    local available = {}
    local directCrafts = math.huge
    -- Reserve direct ingredients before spending any of the same raw material on bolts.
    for _, reagent in ipairs(recipe.r) do
        local id, need, name = unpack(reagent)
        local have = inventory.counts[id] or 0
        local free = available[id] or have
        local used = math.min(need, free)
        directCrafts = math.min(directCrafts, math.floor(have / (have - free + need)))
        available[id] = free - used
        plan.rows[#plan.rows+1] = { id=id, name=name or ("Item " .. id), have=have, need=need, missing=need-used }
    end
    for _, row in ipairs(plan.rows) do
        if row.missing == 0 then
            row.action = "In bags"
        elseif bolts[row.id] then
            local raw = bolts[row.id].r[1]
            local id, perBolt, name = unpack(raw)
            name = name or ("Item " .. id)
            local need = row.missing * perBolt
            local have = available[id] or inventory.counts[id] or 0
            local used = math.min(need, have)
            available[id] = have - used
            plan.prep = true
            row.action = ("Make %d from %d %s (%d in bags)"):format(row.missing, need, name, inventory.counts[id] or 0)
            if used < need then
                row.action = row.action .. "\n" .. describeShortage(plan, row, id, name, need-used, data)
            end
        else
            row.action = describeShortage(plan, row, row.id, row.name, row.missing, data)
        end
    end
    if plan.missing == 0 then
        plan.priority = plan.prep and 2 or 1
        plan.status = plan.prep and "Make bolts from your cloth" or
            ("Bags cover %d %s"):format(directCrafts, directCrafts == 1 and "craft" or "crafts")
    else
        plan.priority = plan.otherShortage and 4 or 3
        plan.status = plan.otherShortage and "Materials needed" or ("Vendor supplies · %s base"):format(ns.FormatMoney(plan.vendorCost))
    end
    return plan
end

local function byReadiness(a, b)
    if a.priority ~= b.priority then return a.priority < b.priority end
    if a.tier ~= b.tier then return a.tier > b.tier end
    if a.vendorCost ~= b.vendorCost then return a.vendorCost < b.vendorCost end
    if a.prep ~= b.prep then return not a.prep end
    if a.recipe.n ~= b.recipe.n then return a.recipe.n < b.recipe.n end
    return a.recipe.s < b.recipe.s
end

local function tailoringPlans(onlySpell)
    local inventory, reason = ns.GetTailoringInventory()
    if not inventory then return nil, reason end
    local data = OneForAll
    local recipes = data and data.PROFESSION_RECIPES and data.PROFESSION_RECIPES.Tailoring
    if not recipes then return nil, "Enable OneForAll to load the Forever Tailoring catalog." end
    local state = OneForAllCharDB and OneForAllCharDB.professions and OneForAllCharDB.professions.Tailoring
    local learned = state and state.known
    if not learned or not next(learned) then return nil, "Open your own Tailoring window to read your learned recipes." end
    local bolts, eligible = {}, {}
    for _, recipe in ipairs(recipes) do
        if learned[recipe.s] and (not recipe.req or recipe.req <= inventory.rank) and recipe.r and #recipe.r > 0 then
            eligible[#eligible+1] = recipe
            if boltItems[recipe.i] and #recipe.r == 1 and (recipe.c or 1) == 1 then bolts[recipe.i] = recipe end
        end
    end
    if onlySpell then
        for _, recipe in ipairs(eligible) do
            if recipe.s == onlySpell then return makePlan(recipe, inventory, bolts, data) end
        end
        return nil, "Open your Tailoring window to check this recipe."
    end
    local result = { rank=inventory.rank, maximum=inventory.maximum, all={}, ready={}, skill={} }
    for _, recipe in ipairs(eligible) do
        result.all[#result.all+1] = makePlan(recipe, inventory, bolts, data)
    end
    table.sort(result.all, byReadiness)
    for _, plan in ipairs(result.all) do
        if plan.missing == 0 then result.ready[#result.ready+1] = plan end
        if plan.tier > 0 and inventory.rank < inventory.maximum then result.skill[#result.skill+1] = plan end
    end
    return result
end

function ns.GetTailoringCrafts() return tailoringPlans() end
function ns.GetTailoringCraftPlan(spellID) return tailoringPlans(spellID) end
