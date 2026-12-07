local _, ns = ...

-- Only plain cloth-to-bolt recipes are intermediate steps. Mooncloth, for
-- example, has extra requirements and cannot be promised from bag counts.
local boltItems = { [2996]=true, [2997]=true, [4305]=true, [4339]=true, [14048]=true }
local tierNames = {[0]="Gray", "Green", "Yellow", "Orange"}
local nativeTiers = {Trivial=0, Easy=1, Medium=2, Optimal=3}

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
        if type(src.o) == "string" then
            local zone = src.oz and src.oz[1] and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(src.oz[1][1])
            return src.o .. (zone and " · " .. zone.name or "")
        end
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

local function requiredTool(spell, inventory, data)
    local direct = data.RECIPE_TOOL_ITEMS and data.RECIPE_TOOL_ITEMS[spell]
    if direct then return direct end
    local cat = data.RECIPE_TOOLS and data.RECIPE_TOOLS[spell]
    if not cat then return end
    local exact
    for item, group in pairs(data.TOOL_ITEMS or {}) do
        local fits = group == cat or (data.SkillUp and data.SkillUp.ToolFits and data.SkillUp.ToolFits(item, cat))
        if fits and ((inventory.counts[item] or 0) > 0 or inventory.equipped[item]) then return item end
        if group == cat and (not exact or item < exact) then exact = item end
    end
    return exact
end

local function makePlan(recipe, inventory, bolts, data, liveTier)
    local tier, color = difficulty(recipe, inventory.rank)
    if liveTier then tier, color = liveTier, tierNames[liveTier] end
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
    local tool = requiredTool(recipe.s,inventory,data)
    plan.bagReserve = {}
    for id, remaining in pairs(available) do
        plan.bagReserve[id] = (inventory.counts[id] or 0) - remaining
    end
    if tool then
        local have = inventory.counts[tool] or 0
        local equipped = inventory.equipped[tool]
        if not equipped then plan.bagReserve[tool] = (plan.bagReserve[tool] or 0) + 1 end
        local row = {id=tool, name=ns.ProfessionItemName(tool), have=have, need=1, missing=(have == 0 and not equipped) and 1 or 0, tool=true, equipped=equipped}
        row.action = equipped and "Reusable tool · equipped" or "Reusable tool · in bags"
        if row.missing > 0 then row.action = "Reusable tool · " .. describeShortage(plan, row, tool, row.name, 1, data) end
        plan.rows[#plan.rows+1] = row
    end
    if plan.missing == 0 then
        plan.priority = plan.prep and 2 or 1
        plan.status = plan.prep and "Make bolts from your cloth" or directCrafts == math.huge and "No consumed reagents" or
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

local function personalTradeBook()
    local api = C_TradeSkillUI
    for _, check in ipairs({"IsTradeSkillLinked","IsTradeSkillGuild","IsTradeSkillGuildMember","IsNPCCrafting"}) do
        if api and api[check] and api[check]() then return false end
    end
    if (IsTradeSkillLinked and IsTradeSkillLinked()) or (IsTradeSkillGuild and IsTradeSkillGuild()) then return false end
    return true
end

local legacySmelts = {}
local tierByKind = {trivial=0, easy=1, medium=2, optimal=3}
function ns.ObserveSmeltingBook(event)
    if not OneForAll or not OneForAll.SMELTING then return end
    if event == "SKILL_LINES_CHANGED" then
        local rank = ns.GetProfessionRank("Mining")
        if not rank or (legacySmelts.rank and rank < legacySmelts.rank) then legacySmelts = {} end
        return
    end
    if not GetTradeSkillLine or not GetTradeSkillRecipeLink or not GetNumTradeSkills or not GetTradeSkillInfo or not personalTradeBook() then return end
    local name, rank = GetTradeSkillLine()
    local getName = C_Spell and C_Spell.GetSpellName or GetSpellInfo
    if not name or (name ~= "Smelting" and name ~= "Mining" and name ~= (getName and getName(2656))) then return end
    legacySmelts.rank = rank
    for i=1,GetNumTradeSkills() or 0 do
        local link = GetTradeSkillRecipeLink(i)
        local id = link and tonumber(link:match("enchant:(%d+)") or link:match("spell:(%d+)"))
        if id then
            local _, kind = GetTradeSkillInfo(i)
            legacySmelts[id] = {rank=rank, tier=tierByKind[kind]}
        end
    end
end

local function smeltKnowledge(id, rank, personal)
    local known = (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id))
    local cached = legacySmelts[id]
    local api = personal and C_TradeSkillUI
    if api and api.GetRecipeInfo then
        local ok, info = pcall(api.GetRecipeInfo, id)
        if ok and info and info.learned then
            local levels = Enum and Enum.TradeskillRelativeDifficulty
            if levels and info.relativeDifficulty ~= nil then
                for key, tier in pairs(nativeTiers) do
                    if levels[key] == info.relativeDifficulty then return true, tier end
                end
            end
            known = true
        end
    end
    return known or cached ~= nil, cached and cached.rank == rank and cached.tier
end

function ns.GetFarmLearnedRecipes(profession, rank)
    local data = OneForAll
    local recipes = data and (profession == "Mining" and data.SMELTING or data.PROFESSION_RECIPES and data.PROFESSION_RECIPES[profession])
    if not recipes then return nil, "Enable OneForAll to load the " .. profession .. " catalog." end
    local state = OneForAllCharDB and OneForAllCharDB.professions and OneForAllCharDB.professions[profession]
    local learned = state and state.known or {}
    local window = profession == "Mining" and "Smelting" or profession
    if profession ~= "Mining" and not next(learned) then return nil, "Open your own " .. window .. " window to read your learned recipes." end
    local eligible, tiers = {}, {}
    local smelting = profession == "Mining"
    local personal = smelting and personalTradeBook()
    if smelting then ns.ObserveSmeltingBook() end
    for _, recipe in ipairs(recipes) do
        local known = learned[recipe.s]
        if smelting then
            local confirmed, tier = smeltKnowledge(recipe.s, rank, personal)
            known, tiers[recipe.s] = known or confirmed, tier
        end
        if known and (not recipe.req or recipe.req <= rank) and recipe.r then
            eligible[#eligible+1] = recipe
        end
    end
    if #eligible == 0 then return nil, "Open your own " .. window .. " window to check your learned recipes." end
    return eligible, tiers
end

local function professionPlans(profession, onlySpell)
    local inventory, reason = ns.GetProfessionInventory(profession)
    if not inventory then return nil, reason end
    local eligible, tiers = ns.GetFarmLearnedRecipes(profession, inventory.rank)
    if not eligible then return nil, tiers end
    local bolts, data = {}, OneForAll
    if profession == "Tailoring" then
        for _, recipe in ipairs(eligible) do
            if boltItems[recipe.i] and #recipe.r == 1 and (recipe.c or 1) == 1 then bolts[recipe.i] = recipe end
        end
    end
    if onlySpell then
        for _, recipe in ipairs(eligible) do
            if recipe.s == onlySpell then return makePlan(recipe, inventory, bolts, data, tiers[recipe.s]) end
        end
        return nil, "Open your own " .. (profession == "Mining" and "Smelting" or profession) .. " window to check this recipe."
    end
    local result = { rank=inventory.rank, maximum=inventory.maximum, all={}, ready={}, skill={} }
    for _, recipe in ipairs(eligible) do
        result.all[#result.all+1] = makePlan(recipe, inventory, bolts, data, tiers[recipe.s])
    end
    table.sort(result.all, byReadiness)
    for _, plan in ipairs(result.all) do
        if plan.missing == 0 then result.ready[#result.ready+1] = plan end
        if plan.tier > 0 and inventory.rank < inventory.maximum then result.skill[#result.skill+1] = plan end
    end
    return result
end

function ns.GetProfessionCrafts(profession) return professionPlans(profession) end
function ns.GetProfessionCraftPlan(profession, spellID) return professionPlans(profession, spellID) end
function ns.GetTailoringCrafts() return professionPlans("Tailoring") end
function ns.GetTailoringCraftPlan(spellID) return professionPlans("Tailoring", spellID) end
