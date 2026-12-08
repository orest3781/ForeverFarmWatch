local _, ns = ...
ns.yieldFarms = {}

-- The sampled grays on a shared mob are separate drops from the same kills.
local vendorModels = {}
for _, target in ipairs(ns.vendorFarms) do
    local site = ns.GetFarmRouteID(target)
    local model = vendorModels[site]
    if not model then
        model = { name = ns.routes[target.itemID].name, event = target.event, npcIDs = target.npcIDs,
            killsPerHour = 40, paceBasis = "Scenario", perLoot = true, loot = {},
            sample = "Sampled gray drops only. Uses one item per recorded positive loot. The vendor price is the fallback." }
        vendorModels[site] = model
    end
    model.loot[#model.loot + 1] = { itemID = target.itemID, name = target.name, units = target.drops,
        sampleSize = target.kills, vendorCopper = target.vendorCopper }
    target.yieldModel = model
end

function ns.AddYieldFarm(farm, route)
    farm.yieldFarm = true
    farm.when = "Anytime"
    farm.days = nil
    route.mapID = farm.mapID
    ns.routes[farm.itemID] = route
    ns.yieldFarms[#ns.yieldFarms + 1] = farm
    return farm
end

local function modelFor(farm)
    if type(farm) ~= "table" or type(farm.itemID) ~= "number" then return end
    local model = farm.yieldModel or farm
    if type(model) == "table" and type(model.loot) == "table" then return model end
end

local function validPace(value)
    return type(value) == "number" and value >= 1 and value <= 999 and value % 1 == 0
end

local function setPreference(farm, key, value)
    local db = ns.GetCharacterSettings()
    local values = db[key]
    if type(values) ~= "table" then
        if value == nil then return end
        values = {}
        db[key] = values
    end
    values[farm.itemID] = value
end

function ns.SetFarmPace(farm, killsPerHour)
    if not modelFor(farm) or (killsPerHour ~= nil and not validPace(killsPerHour)) then return false end
    setPreference(farm, "yieldPace", killsPerHour)
    return true
end

function ns.SetFarmSkinning(farm, enabled)
    if not modelFor(farm) or type(enabled) ~= "boolean" then return false end
    setPreference(farm, "yieldSkinning", enabled or nil)
    return true
end

local function nonnegative(value)
    return type(value) == "number" and value >= 0 and value < math.huge
end

local function sampledGrayValue(loot)
    if ns.GetRunItemInfo then
        local _, source, _, _, quote = ns.GetRunItemInfo(loot.itemID)
        if source == "Market" then
            local ask = quote and quote.evidence and quote.evidence.ask or ns.GetTSMBuyout(loot.itemID)
            return "Auction", ask
        end
    end
    return "Vendor", ns.GetVendorPrice(loot)
end

function ns.EstimateFarmYield(farm, samplePace)
    local model = modelFor(farm)
    if not model then return end
    local db = ns.GetCharacterSettings()
    local saved = type(db.yieldPace) == "table" and db.yieldPace[farm.itemID]
    local customPace = validPace(saved)
    local pace = customPace and saved or model.killsPerHour
    if not customPace and nonnegative(samplePace) and samplePace > 0 then
        pace = samplePace
    elseif not validPace(pace) then
        return
    end
    local skinning = type(db.yieldSkinning) == "table" and db.yieldSkinning[farm.itemID] == true
    local coinPerHour = nonnegative(model.coinPerKill) and model.coinPerKill * pace or 0
    local result = {
        pace = pace, customPace = customPace, skinning = skinning, parts = {},
        priced = 0, eligible = 0, coinPerHour = coinPerHour, knownPerHour = coinPerHour,
    }
    for _, loot in ipairs(model.loot) do
        if not loot.skinning or skinning then
            local part = { itemID = loot.itemID, name = loot.name, skinning = loot.skinning == true }
            part.rare = loot.rare
            result.parts[#result.parts + 1] = part
            if nonnegative(loot.units) and nonnegative(loot.sampleSize) and loot.sampleSize > 0 then
                part.unitsPerKill = loot.units / loot.sampleSize
            end
            if part.unitsPerKill == 0 then
                part.perHour = 0
            else
                -- Missing quantities and missing prices both leave the full estimate unknown.
                result.eligible = result.eligible + 1
                if part.unitsPerKill then
                    if loot.vendorCopper then
                        part.source, part.unitPrice = sampledGrayValue(loot)
                    else
                        part.unitPrice = ns.GetTSMBuyout(loot.itemID)
                    end
                end
                if part.unitPrice then
                    part.perHour = part.unitsPerKill * pace * part.unitPrice
                    result.knownPerHour = result.knownPerHour + part.perHour
                    result.priced = result.priced + 1
                end
            end
        end
    end
    if result.priced == result.eligible then result.perHour = result.knownPerHour end
    -- Keep the gross forecast intact for existing run comparisons. A missing
    -- rare-item price does not invalidate the ordinary drops (or vice versa).
    if farm.unit == "rare drop" then
        local ordinary, rare = coinPerHour, 0
        for _, part in ipairs(result.parts) do
            if part.rare then
                rare = rare and part.perHour and rare + part.perHour
            else
                ordinary = ordinary and part.perHour and ordinary + part.perHour
            end
        end
        result.ordinaryPerHour, result.rarePerHour = ordinary, rare
    end
    return result
end
