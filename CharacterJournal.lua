local _, ns = ...
local events = CreateFrame("Frame")
local pending, inWorld

local function readable(value)
    return not (issecretvalue and issecretvalue(value))
end

local function integer(value, minimum)
    if readable(value) and type(value) == "number" and value >= minimum and value <= 9007199254740991
        and value == math.floor(value) then return value end
end

local function text(value)
    if readable(value) and type(value) == "string" and value:find("%S") then return value end
end

local function flag(value)
    if readable(value) and type(value) == "boolean" then return value end
end

local function call(fn, ...)
    if type(fn) == "function" then
        local ok, a, b, c, d, e = pcall(fn, ...)
        if ok then return a, b, c, d, e end
    end
end

local function player()
    if InCombatLockdown() or UnitExists("player") ~= true then return end
    local guid = text(UnitGUID("player"))
    local level = integer(UnitLevel("player"), 1)
    local backpack = C_Container and call(C_Container.GetContainerNumSlots, 0)
    -- A missing backpack during logout is a strong signal that teardown has begun.
    if not guid or not level or not integer(backpack, 1) then return end
    local key, name, realm, faction = ns.GetBankSellerIdentity()
    if key then return guid, name, realm, faction, level end
end

local function character(name, realm, faction, level)
    local class, token = call(UnitClass, "player")
    local _, powerType = call(UnitPowerType, "player")
    local row = {name=name, realm=realm, faction=faction, level=level, class=text(class), classToken=text(token),
        race=text(call(UnitRace, "player")), zone=text(call(GetRealZoneText)) or text(call(GetZoneText)),
        xp=integer(call(UnitXP, "player"), 0), xpForNextLevel=integer(call(UnitXPMax, "player"), 0),
        moneyCopper=integer(call(GetMoney), 0), maxHealth=integer(call(UnitHealthMax, "player"), 1),
        maxPower=integer(call(UnitPowerMax, "player"), 0), powerType=text(powerType)}
    if GetXPExhaustion then
        local ok, rested = pcall(GetXPExhaustion)
        -- WoW returns nil when the rested XP pool is empty.
        if ok and readable(rested) then row.restedXP = integer(rested or 0, 0) end
    end
    local stats = {}
    for i, field in ipairs({"strength", "agility", "stamina", "intellect", "spirit"}) do
        local _, total = call(UnitStat, "player", i)
        stats[field] = integer(total, 0)
        if not stats[field] then return row end
    end
    row.stats = stats
    return row
end

local function item(id, count, link)
    local name, _, quality, itemLevel, requiredLevel = call(C_Item and C_Item.GetItemInfo or GetItemInfo, id)
    return {itemID=id, count=count, name=text(name) or (text(link) and link:match("|h%[(.-)%]|h")),
        quality=integer(quality, 0), itemLevel=integer(itemLevel, 0), requiredLevel=integer(requiredLevel, 0)}
end

local slots = {"head", "neck", "shoulder", "shirt", "chest", "waist", "legs", "feet", "wrist",
    "hands", "finger1", "finger2", "trinket1", "trinket2", "back", "mainHand", "offHand", "ranged", "tabard"}
local function equipment()
    if not GetInventoryItemID then return end
    local result = {}
    for slot, slotName in ipairs(slots) do
        local id = GetInventoryItemID("player", slot)
        if not readable(id) then return end
        if id then
            if not integer(id, 1) then return end
            local entry = item(id, 1, call(GetInventoryItemLink, "player", slot))
            entry.slot, entry.slotName = slot, slotName
            result[#result + 1] = entry
        end
    end
    return result
end

local function bags()
    local api = C_Container
    if not api or not api.GetContainerItemInfo or not api.GetContainerNumFreeSlots then return end
    local indices = {0, 1, 2, 3, 4}
    local extra = Enum and Enum.BagIndex or {}
    if extra.ReagentBag then indices[#indices + 1] = extra.ReagentBag end
    if extra.Keyring then indices[#indices + 1] = extra.Keyring end
    local result, byID = {free=0, capacity=0, items={}}, {}
    for _, bag in ipairs(indices) do
        local size = integer(api.GetContainerNumSlots(bag), 0)
        if not size and bag >= 0 and bag <= 4 then return end
        if size and size > 0 then
            local free = integer(api.GetContainerNumFreeSlots(bag), 0)
            if not free or free > size then return end
            local occupied = 0
            for slot = 1, size do
                local info = api.GetContainerItemInfo(bag, slot)
                if not readable(info) then return end
                if info then
                    local id, count = integer(info.itemID, 1), integer(info.stackCount, 1)
                    if not id or not count then return end
                    if not byID[id] then
                        byID[id] = item(id, 0, info.hyperlink)
                        result.items[#result.items + 1] = byID[id]
                    end
                    byID[id].count = byID[id].count + count
                    occupied = occupied + 1
                end
            end
            if occupied ~= size - free then return end
            result.free, result.capacity = result.free + free, result.capacity + size
        end
    end
    if result.capacity > 0 then return result end
end

local function quests()
    local api = C_QuestLog
    if not api or not api.GetNumQuestLogEntries or not api.GetInfo then return end
    local count, total = api.GetNumQuestLogEntries()
    if not integer(count, 0) then return end
    local result, zone, observed, collapsed = {}, nil, 0, false
    for index = 1, count do
        local info = api.GetInfo(index)
        if not info then return end
        if info.isHeader then
            if info.isCollapsed then collapsed = true end
            zone = text(info.title)
        else
            observed = observed + 1
            if not info.isHidden then
                local id = integer(info.questID, 1)
                if not id or not text(info.title) then return end
                local entry = {questID=id, name=info.title, level=integer(info.level, 0), zone=zone,
                    complete=flag(call(api.IsComplete, id)), failed=flag(call(api.IsFailed, id)),
                    group=flag(call(api.IsEliteQuest, id))}
                if integer(info.suggestedGroup, 2) then entry.group = true end
                local objectives = call(api.GetQuestObjectives, id)
                if type(objectives) == "table" and readable(objectives) then
                    entry.objectives = {}
                    for _, obj in ipairs(objectives) do
                        local label = text(obj.text)
                        if label then
                            entry.objectives[#entry.objectives + 1] = {text=label, finished=flag(obj.finished),
                                have=integer(obj.numFulfilled, 0), need=integer(obj.numRequired, 0)}
                        end
                    end
                end
                result[#result + 1] = entry
            end
        end
    end
    if integer(total, 0) then
        if observed < total then return end
    elseif collapsed then
        return
    end
    return result
end

local function professions()
    if not GetProfessions or not GetProfessionInfo then return end
    local positions, result = {GetProfessions()}, {}
    for slot = 1, 6 do
        local index = positions[slot]
        if index then
            local name, _, skill, maxSkill, _, _, line, bonus = GetProfessionInfo(index)
            if not text(name) or not integer(skill, 0) or not integer(maxSkill, 1) then return end
            result[#result + 1] = {name=name, skill=skill, maxSkill=maxSkill, skillLineID=integer(line, 1),
                bonusSkill=integer(bonus, 0), isPrimary=slot <= 2}
        end
    end
    return result
end

local sections = {equipment=equipment, bags=bags, quests=quests, professions=professions}

function ns.ReadCharacterProfessions()
    return call(professions)
end

function ns.GetProfessionInventory(profession)
    local rank, maximum = ns.GetProfessionRank(profession)
    if not rank then return nil, maximum end
    local inventory = call(bags)
    if not inventory then return nil, "Waiting for your carried bags." end
    local counts = {}
    for _, row in ipairs(inventory.items) do counts[row.itemID] = row.count end
    local equipped = {}
    for slot = 1, 19 do
        local id = integer(call(GetInventoryItemID, "player", slot), 1)
        if id then equipped[id] = true end
    end
    return { rank = rank, maximum = maximum, counts = counts, equipped = equipped }
end
function ns.GetTailoringRank() return ns.GetProfessionRank("Tailoring") end
function ns.GetTailoringInventory() return ns.GetProfessionInventory("Tailoring") end
local function capture()
    local guid, name, realm, faction, level = call(player)
    if not guid then return end
    local sample = {}
    for key, collect in pairs(sections) do
        -- One unloaded API cannot discard the other observed sections.
        sample[key] = call(collect)
    end
    local observed = character(name, realm, faction, level)
    local finalGuid, finalName, finalRealm, _, finalLevel = call(player)
    if finalGuid ~= guid or finalName ~= name or finalRealm ~= realm or finalLevel ~= level then return end
    local db = ForeverFarmWatchDB
    if type(db) ~= "table" then
        db = {}
        ForeverFarmWatchDB = db
    end
    db.journalCaptures = db.journalCaptures or {}
    local roster = db.journalCaptures[realm] or {}
    db.journalCaptures[realm] = roster
    local row = roster[name] or {character={}, characterAsOf={}, sectionAsOf={}}
    local stamp = time()
    if ns.GetCharacterSettings then
        local receipts = ns.GetCharacterSettings().craftReceipts
        if receipts and #receipts > 0 then sample.craftReceipts = receipts end
        local other = ns.GetCharacterSettings().professionReceipts
        if other and #other > 0 then sample.professionReceipts = other end
    end
    for key, value in pairs(observed) do row.character[key], row.characterAsOf[key] = value, stamp end
    for key, value in pairs(sample) do row[key], row.sectionAsOf[key] = value, stamp end
    row.capturedAt = stamp
    roster[name] = row
end

local function schedule(delay)
    if pending or not inWorld then return end
    pending = true
    C_Timer.After(delay, function()
        pending = nil
        if inWorld then capture() end
    end)
end
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT",
    "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_MONEY", "PLAYER_LEVEL_UP",
    "QUEST_LOG_UPDATE", "SKILL_LINES_CHANGED", "PLAYER_REGEN_ENABLED"}) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" or event == "PLAYER_LEAVING_WORLD" then
        if inWorld then capture() end
        inWorld = false
    elseif event == "PLAYER_ENTERING_WORLD" then
        inWorld = true
        schedule(3)
    else
        schedule(30)
    end
end)
