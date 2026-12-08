local _, ns = ...
local active, startTick, armedFarm, armedPace
local cached = setmetatable({}, { __mode = "k" })
local events = CreateFrame("Frame")

local function positiveInteger(value)
    return type(value) == "number" and value > 0 and value < math.huge and value % 1 == 0
end

local function validRun(run)
    return type(run) == "table" and run.version == 1 and (positiveInteger(run.itemID)
        or (run.startMode == "camp" and type(run.routeID) == "string" and positiveInteger(run.npcID)))
        and type(run.loot) == "table" and type(run.model) == "table" and type(run.npcs) == "table"
        and type(run.elapsed) == "number" and run.elapsed >= 0 and run.elapsed < math.huge
        and positiveInteger(run.startedAt) and type(run.kills) == "number"
        and type(run.allKills) == "number" and type(run.coin) == "number"
end

local function archiveNotice()
    events:SetScript("OnUpdate", nil)
    if ns.OnRunArchived then ns.OnRunArchived() end
end

local function nextID(db)
    db.sequence = db.sequence + 1
    return db.sequence
end

local function newer(a, b)
    if a.finishedAt ~= b.finishedAt then return a.finishedAt > b.finishedAt end
    return a.runID > b.runID
end

local function archive(db, run)
    if run.runID and db.history[run.runID] then return false end
    run.runID = run.runID or nextID(db)
    db.sequence = math.max(db.sequence, run.runID)
    run.finishedAt = run.finishedAt or (run.startedAt + math.floor(run.elapsed))
    db.history[run.runID] = run
    db.historyRevision = db.historyRevision + 1
    local key = run.itemID or run.routeID
    local previous = db.history[db.last[key]]
    if not previous or newer(run, previous) then db.last[key] = run.runID end
    return true
end

local function storage()
    local settings = ns.GetCharacterSettings()
    if type(settings.routeRuns) ~= "table" then settings.routeRuns = {} end
    local db = settings.routeRuns
    if type(db.history) ~= "table" then
        local legacy = {}
        for _, run in pairs(type(db.last) == "table" and db.last or {}) do
            if validRun(run) then legacy[#legacy + 1] = run end
        end
        -- Older saves have no sequence. For their simultaneous completions
        -- use item ID to give the migrated rows deterministic identifiers.
        table.sort(legacy, function(a, b)
            local at = a.finishedAt or (a.startedAt + math.floor(a.elapsed))
            local bt = b.finishedAt or (b.startedAt + math.floor(b.elapsed))
            if at ~= bt then return at < bt end
            return a.itemID < b.itemID
        end)
        db.history, db.last, db.historyRevision, db.sequence = {}, {}, 0, 0
        for _, run in ipairs(legacy) do archive(db, run) end
        -- Migration can first occur inside the journal's own read. Publish
        -- after returning to the client so it cannot re-enter that request.
        if #legacy > 0 then events:SetScript("OnUpdate", archiveNotice) end
    end
    return db
end

local function changed()
    if ns.OnRouteRunChanged then ns.OnRouteRunChanged() end
end

local function now()
    return GetServerTime and GetServerTime() or time()
end

local function elapsed(run)
    if run == active then return math.max(0, GetTime() - startTick) end
    return run.elapsed
end

function ns.GetRunItemInfo(itemID, link)
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    if not getInfo then return nil, "Item info pending" end
    local name, _, quality, _, _, _, _, _, _, _, sellPrice, _, _, bindType = getInfo(link or itemID)
    if not name or quality == nil then return name, "Item info pending" end
    -- 0 = unbound, 2 = bind on equip, 3 = bind on use. A quest-class
    -- item can still be traded (for example Shredder Operating Manual pages).
    if quality == 0 and ns.GetItemSaleAdvice and (bindType == 0 or bindType == 2 or bindType == 3) then
        local verdict, _, quote = ns.GetItemSaleAdvice(link or itemID)
        if verdict == "Try AH" then return name, "Market", nil, quality, quote end
    end
    if quality == 0 or (bindType ~= nil and bindType ~= 0 and bindType ~= 2 and bindType ~= 3) then
        if type(sellPrice) == "number" and sellPrice >= 0 then
            return name, sellPrice > 0 and "Vendor" or "No sale value", sellPrice, quality
        end
    elseif bindType ~= nil then
        return name, "Market", nil, quality
    end
    return name, "Item info pending"
end

local function classify(run, row)
    local name, source, vendorPrice, quality, quote = ns.GetRunItemInfo(row.itemID, row.link)
    row.quality = quality
    row.name, row.source, row.unitPrice = name or row.name, source, vendorPrice
    if source == "Market" then
        local component = run.model[row.itemID]
        if quality == 0 and quote then
            row.unitPrice = quote.evidence.ask or quote.evidence.market or ns.GetTSMBuyout(row.itemID)
        elseif component then row.unitPrice = component.unitPrice else row.unitPrice = ns.GetTSMBuyout(row.itemID) end
        row.source = row.unitPrice and (quote and quote.evidence.askSource and "Market" or "TSM") or "No TSM price"
    end
end

local function breakdown(run)
    if cached[run] then return cached[run] end
    local gross, modeled = run.coin, run.includesCoin and run.coin or 0
    local items, modelRows = {}, {}
    local totalUnits, unknownItems, unknownUnits, modeledUnknown = 0, 0, 0, 0
    for id, row in pairs(run.loot) do
        totalUnits = totalUnits + row.count
        if row.unitPrice ~= nil then
            gross = gross + row.count * row.unitPrice
        else
            unknownItems = unknownItems + 1
            unknownUnits = unknownUnits + row.count
        end
        items[#items + 1] = {
            itemID = id, name = row.name, count = row.count, modeled = run.model[id] ~= nil,
            unitPrice = row.unitPrice, source = row.source, quality = row.quality, link = row.link, acquisitions = row.acquisitions,
        }
    end
    for id, part in pairs(run.model) do
        local count = run.loot[id] and run.loot[id].count or 0
        if part.unitPrice then modeled = modeled + count * part.unitPrice
        elseif count > 0 then modeledUnknown = modeledUnknown + 1 end
        modelRows[#modelRows + 1] = {
            itemID = id, name = part.name, count = count, unitPrice = part.unitPrice,
            unitsPerKill = part.unitsPerKill, skinning = part.skinning,
        }
    end
    local function order(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.itemID < b.itemID
    end
    table.sort(items, order)
    table.sort(modelRows, order)
    local totals = {
        items = items, modelRows = modelRows, totalUnits = totalUnits,
        unknownItems = unknownItems, unknownUnits = unknownUnits, modeledUnknownItems = modeledUnknown,
        grossKnownValue = gross, grossValue = unknownItems == 0 and gross or nil,
        modeledKnownValue = run.hasModel and modeled or nil,
        modeledValue = run.hasModel and modeledUnknown == 0 and modeled or nil,
    }
    cached[run] = totals
    return totals
end

local function report(run)
    if not validRun(run) then return end
    local seconds = elapsed(run)
    local result = {
        itemID = run.itemID, name = run.name, zone = run.zone, runID = run.runID, level = run.level, active = run == active, elapsed = seconds,
        routeID = run.routeID or (ns.GetFarmRouteID and ns.GetFarmRouteID(run)), mapID = run.mapID, startingStock = run.startingStock,
        startMode = run.startMode or "manual", npcID = run.npcID, area = run.area, x = run.x, y = run.y,
        startedAt = run.startedAt, finishedAt = run.finishedAt, estimatedPace = run.pace, openingSales = run.openingSales,
        estimatedPerHour = run.estimatedPerHour, expectedValue = run.estimatedPerHour and run.estimatedPerHour * seconds / 3600,
        estimatedKnownPerHour = run.estimatedKnownPerHour, estimatedPriced = run.estimatedPriced, estimatedEligible = run.estimatedEligible,
        estimateBasis = run.estimateBasis, estimateRuns = run.estimateRuns, estimateElapsed = run.estimateElapsed,
        skinning = run.skinning, hasModel = run.hasModel, includesCoin = run.includesCoin,
        kills = run.kills, allKills = run.allKills, killFilter = next(run.npcs) ~= nil, coin = run.coin,
    }
    if run.lastLoot then
        local last = run.lastLoot
        local row = run.loot[last.itemID]
        result.lastLoot = { itemID = last.itemID, count = last.count, link = last.link,
            name = last.name or (row and row.name) }
    end
    for key, value in pairs(breakdown(run)) do result[key] = value end
    local focusID = run.focusItemID or run.itemID
    local drop, part = run.loot[focusID], run.model[focusID]
    result.focusItemID = focusID
    result.focusName = run.focusName or (drop and drop.name) or (part and part.name) or run.name or ("Item %d"):format(focusID)
    result.focusCount = drop and drop.count or 0
    if seconds > 0 then
        local factor = 3600 / seconds
        result.killsPerHour = run.kills * factor
        result.grossPerHour = result.grossValue and result.grossValue * factor
        result.grossKnownPerHour = result.grossKnownValue * factor
        result.modeledPerHour = result.modeledValue and result.modeledValue * factor
        result.modeledKnownPerHour = result.modeledKnownValue and result.modeledKnownValue * factor
    end
    return result
end

function ns.GetActiveRouteRun()
    if active then return report(active) end
end

function ns.IsSameFarmRoute(run, itemID)
    if not run or itemID == nil then return false end
    if run.startMode == "camp" then return run.routeID == itemID end
    if run.itemID == itemID then return true end
    if not ns.GetFarmRouteID then return false end
    local requested = ns.GetFarmRouteID(itemID)
    return requested ~= nil and requested == (run.routeID or ns.GetFarmRouteID(run))
end

local function setFocus(run, farm)
    run.focusItemID = farm.itemID
    run.focusName = farm.name
    if farm.yieldFarm then
        for _, source in ipairs(farm.loot or {}) do
            if source.itemID == farm.itemID then run.focusName = source.name break end
        end
    end
end

function ns.FocusTrackedRun(farm)
    if active and farm and ns.IsSameFarmRoute(active, farm.itemID) and active.focusItemID ~= farm.itemID then
        setFocus(active, farm)
        changed()
    end
end

function ns.FormatRunDrops(report)
    if report.startMode == "camp" then
        return ("%d looted · %d item types"):format(report.totalUnits, #report.items)
    end
    local other = report.totalUnits - report.focusCount
    return ("%s ×%d  ·  %d other %s"):format(report.focusName, report.focusCount, other, other == 1 and "item" or "items")
end

function ns.GetRouteRunReport(itemID)
    if not positiveInteger(itemID) then return end
    if ns.IsSameFarmRoute(active, itemID) then return report(active) end
    local db = storage()
    local latest = db.history[db.last[itemID]]
    for _, id in pairs(db.last) do
        local candidate = db.history[id]
        if ns.IsSameFarmRoute(candidate, itemID) and (not latest or newer(candidate, latest)) then latest = candidate end
    end
    return report(latest)
end

function ns.GetRouteHistoryRevision()
    return storage().historyRevision
end

function ns.GetRouteRunHistory(itemID)
    local reports = {}
    if itemID ~= nil and not positiveInteger(itemID) and type(itemID) ~= "string" then return reports end
    for _, run in pairs(storage().history) do
        if itemID == nil or ns.IsSameFarmRoute(run, itemID) then reports[#reports + 1] = report(run) end
    end
    table.sort(reports, newer)
    return reports
end

local function finish(endTick)
    if not active then return end
    local run, db = active, storage()
    endTick = endTick or (run.startMode == "camp" and ns.CampIdleEndTick())
    for _, row in pairs(run.loot) do
        if row.source == "Item info pending" then classify(run, row) end
    end
    cached[run] = nil
    run.elapsed = endTick and math.max(0, endTick - startTick) or elapsed(run)
    run.finishedAt = endTick and run.startedAt + math.floor(run.elapsed) or now()
    active, startTick, db.active = nil, nil, nil
    local archived = archive(db, run)
    events:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
    if ns.SetRunEventCapture then ns.SetRunEventCapture(false) end
    if archived then archiveNotice() end
    return run
end

function ns.StopRouteRun(endTick)
    local run = finish(endTick)
    if run then changed() return report(run) end
    ns.DisarmRouteRun()
end

function ns.GetArmedRouteID()
    return armedFarm and ns.GetFarmRouteID(armedFarm)
end

function ns.ArmRouteRun(farm, samplePace)
    if active or type(farm) ~= "table" or not ns.GetFarmRoute(farm) then return false end
    local ids = ns.GetFarmTargetNPCIDs(farm)
    if not ids or #ids == 0 then return false end
    armedFarm, armedPace = farm, samplePace
    ns.SetRunEventCapture("armed")
    changed()
    return true
end

function ns.DisarmRouteRun()
    if not armedFarm then return end
    armedFarm, armedPace = nil, nil
    ns.SetRunEventCapture(false)
    changed()
end

local function activate(run, tick, capture)
    local db = storage()
    run.runID = nextID(db)
    armedFarm, armedPace = nil, nil
    active, startTick = run, tick
    db.active = run
    events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    if ns.SetRunEventCapture then ns.SetRunEventCapture(capture) end
end

local function saveOpeningEstimate(run, estimate)
    local forecast = ns.GetRouteHistoryForecast(run.itemID or run.routeID, run.level)
    if forecast then
        run.estimateBasis, run.estimateRuns, run.estimateElapsed = forecast.basis, forecast.runs, forecast.elapsed
        run.estimatedPerHour, run.estimatedKnownPerHour = forecast.perHour, forecast.knownPerHour
        run.estimatedPriced, run.estimatedEligible = forecast.priced, forecast.eligible
    end
    local sales = forecast and forecast.sale or ns.GetProjectedSaleEstimate(estimate)
    if sales then
        run.openingSales = { basis = run.estimateBasis or "Route model", perHour = sales.perHour,
            knownPerHour = sales.knownPerHour, partial = sales.partial }
    end
end

function ns.StartDiscoveredCamp(camp, sameSpot)
    if active or armedFarm then return end
    local db, loc = storage(), camp.location
    local site, nearest, anchor
    for key, id in pairs(db.last) do
        -- The first visit anchors the site even if subsequent starts move along a shore.
        local saved = type(key) == "string" and db.history[id]
        if saved and saved.npcID == camp.npcID then
            local origin = saved.campAnchor or saved
            local distance = sameSpot(origin, loc)
            if distance and (not nearest or distance < nearest or (distance == nearest and key < site)) then
                site, nearest, anchor = key, distance, origin
            end
        end
    end
    local place = loc.area or loc.zone
    if not site then
        local pin = loc.x and ("%.2f,%.2f"):format(loc.x, loc.y) or place
        site = ("camp:%s:%d:%s"):format(tostring(loc.mapID or loc.zone), camp.npcID, pin)
    end
    local origin = anchor or loc
    local run = {
        version = 1, startMode = "camp", routeID = site, npcID = camp.npcID,
        campAnchor = {zone=origin.zone, mapID=origin.mapID, area=origin.area, x=origin.x, y=origin.y},
        name = (camp.name or "Creature camp") .. " · " .. place, zone = loc.zone, area = loc.area,
        mapID = loc.mapID, x = loc.x, y = loc.y, level = camp.level,
        startedAt = camp.startedAt, startingStock = camp.stock, elapsed = GetTime() - camp.firstTick,
        npcs = { [camp.npcID] = true }, kills = camp.kills, allKills = camp.kills,
        loot = {}, model = {}, coin = camp.coin, hasModel = false,
    }
    if anchor then saveOpeningEstimate(run) end
    activate(run, camp.firstTick, "camp")
    for _, drop in ipairs(camp.loot) do
        ns.RecordRouteLoot(drop.id, drop.count, drop.link, drop.at, true)
    end
    changed()
    return true
end

local function startRun(farm, samplePace, firstKill)
    if type(farm) ~= "table" or not positiveInteger(farm.itemID) or not ns.GetFarmRoute(farm) then return end
    local routeID = ns.GetFarmRouteID and ns.GetFarmRouteID(farm)
    if active and (active.itemID == farm.itemID or (routeID and active.routeID == routeID)) then return report(active) end
    local model, estimate = farm.yieldModel or farm, ns.EstimateFarmYield(farm, samplePace)
    local run = {
        version = 1, itemID = farm.itemID, name = model.name or farm.name, zone = farm.zone, startedAt = now(), elapsed = 0,
        loot = {}, model = {}, npcs = {}, coin = 0, allKills = firstKill and 1 or 0, kills = firstKill and 1 or 0,
        startMode = firstKill and "firstKill" or "manual", hasModel = estimate ~= nil,
        includesCoin = estimate ~= nil and type(model.coinPerKill) == "number",
    }
    for _, npcID in ipairs(ns.GetFarmTargetNPCIDs(farm) or {}) do
        if positiveInteger(npcID) then run.npcs[npcID] = true end
    end
    if estimate then
        run.estimatedPerHour, run.pace, run.skinning = estimate.perHour, estimate.pace, estimate.skinning
        run.estimatedKnownPerHour, run.estimatedPriced, run.estimatedEligible = estimate.knownPerHour, estimate.priced, estimate.eligible
        for _, part in ipairs(estimate.parts) do
            local component = run.model[part.itemID]
            if component then
                component.unitsPerKill = component.unitsPerKill and part.unitsPerKill and component.unitsPerKill + part.unitsPerKill
                component.skinning = component.skinning and part.skinning
            else
                run.model[part.itemID] = {
                    name = part.name, unitPrice = part.unitPrice, unitsPerKill = part.unitsPerKill, skinning = part.skinning,
                }
            end
        end
    end
    setFocus(run, farm)
    finish()
    run.routeID, run.mapID = routeID, farm.mapID
    run.startingStock = ns.GetFarmCarriedStock and ns.GetFarmCarriedStock()
    local level = UnitLevel and UnitLevel("player")
    if not (issecretvalue and issecretvalue(level)) and positiveInteger(level) then run.level = level end
    saveOpeningEstimate(run, estimate)
    activate(run, GetTime(), true)
    changed()
    return report(run)
end

function ns.StartRouteRun(farm, samplePace)
    return startRun(farm, samplePace, false)
end

function ns.RecordRouteKill(npcID)
    if not positiveInteger(npcID) then return end
    if not active then
        if not armedFarm then return end
        local tracked = ns.GetTrackedFarmTarget and ns.GetTrackedFarmTarget()
        if tracked and not ns.IsSameFarmRoute(armedFarm, tracked.itemID) then return end
        local farm = tracked or armedFarm
        for _, id in ipairs(ns.GetFarmTargetNPCIDs(farm) or {}) do
            if id == npcID then
                startRun(farm, armedPace, true)
                break
            end
        end
        return
    end
    active.allKills = active.allKills + 1
    if not next(active.npcs) or active.npcs[npcID] then active.kills = active.kills + 1 end
    active.elapsed = elapsed(active)
    changed()
end

function ns.RecordRouteLoot(itemID, count, link, acquiredAt, deferRefresh)
    if not active or not positiveInteger(itemID) or itemID > 4294967295 or not positiveInteger(count) then return end
    local linkName = type(link) == "string" and link:match("|h%[(.-)%]|h") or nil
    local row = active.loot[itemID]
    if not row then
        row = { itemID = itemID, count = 0, link = link,
            name = linkName or (active.model[itemID] and active.model[itemID].name) or ("Item %d"):format(itemID) }
        active.loot[itemID] = row
        classify(active, row)
        if row.source == "Item info pending" and C_Item and C_Item.RequestLoadItemDataByID then
            C_Item.RequestLoadItemDataByID(itemID)
        end
    end
    local variant
    if type(link) == "string" and TSM_API and TSM_API.ToItemString then
        local ok, key = pcall(TSM_API.ToItemString, link)
        if ok and type(key) == "string" and tonumber(key:match("^i:(%d+)")) == itemID then variant = key end
    end
    local at = acquiredAt or now()
    row.acquisitions = row.acquisitions or {}
    local last = row.acquisitions[#row.acquisitions]
    if last and last.at == at and last.itemString == variant then
        last.count = last.count + count
    else
        row.acquisitions[#row.acquisitions + 1] = { at = at, count = count, itemString = variant }
    end
    row.count = row.count + count
    active.lastLoot = { itemID = itemID, name = linkName, count = count, link = link }
    active.elapsed = elapsed(active)
    cached[active] = nil
    if not deferRefresh then changed() end
end

function ns.RecordRouteCoin(copper)
    if not active or not positiveInteger(copper) then return end
    active.coin = active.coin + copper
    active.elapsed = elapsed(active)
    cached[active] = nil
    changed()
end

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(_, event, id, success)
    if event == "GET_ITEM_INFO_RECEIVED" then
        local row = active and active.loot[id]
        if row and success and row.source == "Item info pending" then
            classify(active, row)
            cached[active] = nil
            changed()
        end
    elseif event == "PLAYER_LOGOUT" then
        finish()
        ns.DisarmRouteRun()
    else
        local db = storage()
        -- An interrupted save can contain an open run. Keep its last recorded
        -- in-client duration and never add the intervening offline time.
        if not active and validRun(db.active) then
            local run = db.active
            db.active = nil
            if archive(db, run) then archiveNotice() end
        end
        if not active then db.active = nil end
    end
end)
