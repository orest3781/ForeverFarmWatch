local _, ns = ...
local events = CreateFrame("Frame")
local start, settling, inWorld, refreshQueued

local function notify()
    if ns.RefreshCraftPinTracker then ns.RefreshCraftPinTracker() end
    if ns.RefreshCraftPinButton then ns.RefreshCraftPinButton() end
end

function ns.SetCraftPin(recipe, profession)
    local db = ns.GetCharacterSettings()
    db.craftPinInitialized = true
    db.craftPin = recipe and {spellID=recipe.s, itemID=recipe.i, name=recipe.n, profession=profession or "Tailoring"} or nil
    start = nil
    notify()
end

local function initialize()
    local db = ns.GetCharacterSettings()
    if db.craftPinInitialized then return end
    local key, name, realm, faction = ns.GetBankSellerIdentity()
    if key and name == "Scathe Sundercore" and (realm == "Normal" or realm == "PvE") and faction == "Horde" then
        ns.SetCraftPin({s=8786, i=7053, n="Azure Silk Cloak"})
    end
end

local function refreshSoon()
    if refreshQueued then return end
    refreshQueued = true
    C_Timer.After(0.15, function()
        refreshQueued = nil
        if inWorld then initialize(); notify() end
    end)
end

-- Mirror into the same character observation the watcher already publishes.
-- This also handles a reload before the Journal's next scheduled capture.
local function publish(db, section)
    local key, name, realm = ns.GetBankSellerIdentity()
    if not key then return end
    local roster = ForeverFarmWatchDB and ForeverFarmWatchDB.journalCaptures
    local row = roster and roster[realm] and roster[realm][name]
    if row then
        row[section] = db[section]
        row.sectionAsOf[section] = time()
        row.capturedAt = math.max(row.capturedAt or 0, row.sectionAsOf[section])
    end
end

local function sampleAfter(acceptUnchanged)
    if not settling then return end
    local rank = ns.GetProfessionRank(settling.profession or "Tailoring")
    if rank and (not settling.beforeRank or rank > settling.beforeRank or
        (acceptUnchanged and rank == settling.beforeRank)) then
        settling.afterRank = rank
    end
end

local function finishWindow(acceptUnchanged)
    sampleAfter(acceptUnchanged)
    settling = nil
    if ns.RefreshCraftPinButton then ns.RefreshCraftPinButton() end
end

local function complete(db, pin, guid)
    local profession = pin.profession or "Tailoring"
    -- The deployed journal reads craftReceipts as Tailoring and requires an output item.
    local section = profession == "Tailoring" and "craftReceipts" or "professionReceipts"
    db[section] = db[section] or {}
    local receipts = db[section]
    local receipt = {spellID=pin.spellID, itemID=pin.itemID, name=pin.name, craftedAt=time(), profession=profession}
    if start and start.guid == guid and start.spellID == pin.spellID then receipt.beforeRank = start.rank end
    db.lastCraftCast = guid
    table.insert(receipts, 1, receipt)
    if #receipts > 100 then table.remove(receipts) end
    db.craftPin, start = nil, nil
    settling = receipt
    sampleAfter()
    publish(db, section)
    notify()
    print("|cffd6b675Farm Watch|r · Crafted " .. pin.name .. ". Receipt saved.")
    C_Timer.After(1.5, function()
        if settling == receipt then finishWindow(true) end
    end)
end

local function onEvent(_, event, unit, guid, spellID)
    if ns.ObserveSmeltingBook and (event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE" or event == "SKILL_LINES_CHANGED") then
        ns.ObserveSmeltingBook(event)
    end
    if event == "PLAYER_ENTERING_WORLD" then
        inWorld = true
        initialize()
        refreshSoon()
    elseif event == "PLAYER_LOGOUT" or event == "PLAYER_LEAVING_WORLD" then
        if settling then finishWindow() end
        start, inWorld = nil, nil
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        if inWorld and ns.GetCharacterSettings().craftPin then refreshSoon() end
    elseif event == "SKILL_LINES_CHANGED" or event == "BAG_UPDATE_DELAYED" or event == "TRADE_SKILL_SHOW"
        or event == "TRADE_SKILL_CLOSE" or event == "PLAYER_REGEN_ENABLED" then
        if event == "SKILL_LINES_CHANGED" then sampleAfter() end
        if inWorld then refreshSoon() end
    elseif inWorld and not (issecretvalue and (issecretvalue(unit) or issecretvalue(guid) or issecretvalue(spellID)))
        and unit == "player" and type(guid) == "string" and guid ~= "" then
        local db = ns.GetCharacterSettings()
        local pin = db.craftPin
        if event == "UNIT_SPELLCAST_START" then
            if settling then finishWindow() end
            start = pin and spellID == pin.spellID and {guid=guid, spellID=spellID, rank=ns.GetProfessionRank(pin.profession or "Tailoring")} or nil
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            if guid == db.lastCraftCast then return end
            -- An instant subsequent cast has no START to delimit its skill change.
            settling = nil
            if pin and pin.spellID == spellID then complete(db, pin, guid) end
        elseif start and start.guid == guid then
            start = nil
        end
    end
end
for _, event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_LEAVING_WORLD","PLAYER_LOGOUT","BAG_UPDATE_DELAYED","ZONE_CHANGED_NEW_AREA",
    "SKILL_LINES_CHANGED","TRADE_SKILL_SHOW","TRADE_SKILL_UPDATE","TRADE_SKILL_CLOSE","PLAYER_REGEN_ENABLED"}) do
    pcall(events.RegisterEvent, events, event)
end
for _, event in ipairs({"UNIT_SPELLCAST_START","UNIT_SPELLCAST_SUCCEEDED","UNIT_SPELLCAST_FAILED","UNIT_SPELLCAST_INTERRUPTED"}) do
    events:RegisterUnitEvent(event, "player")
end
events:SetScript("OnEvent", onEvent)
