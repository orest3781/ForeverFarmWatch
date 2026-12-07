local _, ns = ...
local salesHeader = "itemString,stackSize,quantity,price,otherPlayer,player,time,source"
local returnsHeader = "itemString,stackSize,quantity,player,time"
local feeds = {
    { key = "csvSales", header = salesHeader, field = "salesAvailable" },
    { key = "csvExpired", header = returnsHeader, field = "expiredAvailable", kind = "expired" },
    { key = "csvCancelled", header = returnsHeader, field = "cancelledAvailable", kind = "cancelled" },
}
local caches = setmetatable({}, {__mode = "k"})

local function ruleset()
    -- TSM LibTSMWoW/Util/SessionInfo uses the Forever ruleset as its ledger realm.
    local rule = Enum and Enum.GameRule
    local check = C_GameRules and C_GameRules.IsGameRuleActive
    if rule and check and rule.HardcoreRuleset and rule.RPRuleset and rule.PvPRuleset then
        if check(rule.HardcoreRuleset) then return "Hardcore" end
        local rp, pvp = check(rule.RPRuleset), check(rule.PvPRuleset)
        if rp and pvp then return "Roleplay PvP" end
        if rp then return "Roleplay" end
        if pvp then return "PvP" end
        return "Normal"
    end
    return GetRealmName and GetRealmName()
end

local function character()
    if not UnitName then return end
    local first, surname = UnitName("player")
    if issecretvalue and (issecretvalue(first) or issecretvalue(surname)) then return end
    if not first or first == "" then return end
    if surname and surname ~= "" then
        local names = Constants and Constants.CharacterNameSeparatorConsts
        return first .. (names and names.CHARACTERNAME_SURNAME_SEPARATOR or " ") .. surname
    end
    return first
end

function ns.FarmBankOwnerKey(owner, realm, faction)
    if issecretvalue and (issecretvalue(owner) or issecretvalue(realm) or issecretvalue(faction)) then return end
    if type(owner) ~= "string" or owner == "" or owner:find("|", 1, true) or type(realm) ~= "string"
        or realm == "" or realm:find("|", 1, true) or type(faction) ~= "string" or faction == "" or faction:find("|", 1, true) then return end
    return table.concat({realm, faction, owner}, "|")
end

function ns.GetBankSellerIdentity()
    local owner, realm = character(), ruleset()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    return ns.FarmBankOwnerKey(owner, realm, faction), owner, realm, faction
end

local function integer(text, minimum)
    local value = tonumber(text)
    if value and value >= minimum and value < math.huge and value % 1 == 0 then return value end
end

local function parse(feed, line, owner, totals)
    local item, stack, units, price, buyer, player, time, source
    local kind = feed.kind
    if kind then
        item, stack, units, player, time = line:match("^([^,]+),([^,]+),([^,]+),([^,]+),([^,]+)$")
    else
        item, stack, units, price, buyer, player, time, source = line:match("^([^,]+),([^,]+),([^,]+),([^,]+),([^,]*),([^,]+),([^,]+),([^,]+)$")
    end
    if not item then return false end
    if player ~= owner then return true end
    if not kind then
        if source == "Auction" then kind = "auction"
        elseif source == "Vendor" then kind = "vendor"
        else return true end
        price = integer(price, 0)
        if not price then return false end
    end
    -- Preserve specific gear variants; pet strings have no corresponding loot item ID.
    if not item:match("^i:%d+$") and not item:match("^i:%d+:") then return true end
    stack, units, time = integer(stack, 1), integer(units, 1), integer(time, 1)
    if not stack or not units or not time then return false end
    -- TSM's CSV format uses literal comma-separated fields. Quantity is excluded
    -- from identity because it can grow when TSM combines matching records.
    local key = table.concat({kind, item, time, stack, price or "", buyer or ""}, ",")
    totals[key] = (totals[key] or 0) + units
    return true
end

local function importFeed(archive, feed, csv, owner)
    local state = { available = false, malformed = 0 }
    if type(csv) ~= "string" then return state, false end
    local lines = csv:gmatch("[^\r\n]+")
    if lines() ~= feed.header then return state, false end
    state.available = true
    local totals = {}
    for line in lines do
        if not parse(feed, line, owner, totals) then state.malformed = state.malformed + 1 end
    end
    local changed = false
    for key, quantity in pairs(totals) do
        -- Summing within one snapshot preserves identical rows. Taking the
        -- maximum across snapshots survives replay, reordering and TSM trimming.
        if quantity > (archive.quantities[key] or 0) then
            archive.quantities[key] = quantity
            changed = true
        end
    end
    return state, changed
end

local function eventList(quantities)
    local list = {}
    for key, quantity in pairs(quantities) do
        local kind, item, time, stack, price = key:match("^([^,]+),([^,]+),(%d+),(%d+),(%d*),")
        if kind then
            price = tonumber(price)
            list[#list + 1] = {
                key = key, kind = kind, itemID = tonumber(item:match("^i:(%d+)")), itemString = item,
                time = tonumber(time), stackSize = tonumber(stack), quantity = quantity,
                unitPrice = price, netCopper = price and price * quantity,
            }
        end
    end
    table.sort(list, function(a, b)
        if a.time ~= b.time then return a.time < b.time end
        return a.key < b.key
    end)
    return list
end

function ns.ReadFarmSellerTSMArchive(archive, owner, realm, faction)
    local meta = {
        character = owner, realm = realm, faction = faction, revision = 0, available = false, complete = false,
        salesAvailable = false, expiredAvailable = false, cancelledAvailable = false, malformedRows = 0,
    }
    if not archive then return {}, meta end
    local cache = caches[archive]
    if not cache then
        cache = { snapshots = {}, statuses = {} }
        caches[archive] = cache
    end

    local prefix = "r@" .. realm .. "@internalData@"
    local altered, coverage = false, {}
    for i, feed in ipairs(feeds) do
        local csv = type(TradeSkillMasterDB) == "table" and TradeSkillMasterDB[prefix .. feed.key] or nil
        if not cache.statuses[i] or csv ~= cache.snapshots[i] then
            local state, changed = importFeed(archive, feed, csv, owner)
            cache.snapshots[i], cache.statuses[i] = csv, state
            if changed then altered = true end
        end
        local state = cache.statuses[i]
        meta[feed.field] = state.available
        meta.available = meta.available or state.available
        meta.malformedRows = meta.malformedRows + state.malformed
        coverage[i] = state.available and tostring(state.malformed) or "-"
    end
    meta.complete = meta.salesAvailable and meta.expiredAvailable and meta.cancelledAvailable and meta.malformedRows == 0
    local signature = table.concat(coverage, ",")
    if altered or archive.coverage ~= signature then
        archive.revision = archive.revision + 1
        archive.coverage = signature
    end
    meta.revision = archive.revision
    if cache.revision ~= archive.revision then
        cache.result, cache.revision = eventList(archive.quantities), archive.revision
    end
    return cache.result, meta
end

function ns.GetRunLedgerEvents()
    local scope, owner, realm, faction = ns.GetBankSellerIdentity()
    local shared = scope and ns.GetCurrentFarmSellerArchive and ns.GetCurrentFarmSellerArchive()
    local archive = shared and shared.ledger
    if scope and not archive then
        local db = ns.GetCharacterSettings()
        if type(db.runSalesLedger) ~= "table" then db.runSalesLedger = {} end
        archive = db.runSalesLedger[scope]
        if not archive then
            archive = { quantities = {}, revision = 0 }
            db.runSalesLedger[scope] = archive
        end
    end
    return ns.ReadFarmSellerTSMArchive(archive, owner, realm, faction)
end

-- Accounting serializes its internal tables on logout. Read the latest saved
-- snapshot after login; never flush or edit TSM's live database.
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_LOGIN")
watcher:RegisterEvent("PLAYER_LOGOUT")
watcher:SetScript("OnEvent", function() ns.GetRunLedgerEvents() end)
