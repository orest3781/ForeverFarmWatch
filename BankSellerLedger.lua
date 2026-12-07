local _, ns = ...
local migrated = setmetatable({}, {__mode = "k"})

local function sellerArchive(account, key)
    account.sellerLedgers = account.sellerLedgers or {}
    local seller = account.sellerLedgers[key]
    if not seller then
        seller = { ledger = { quantities = {}, revision = 0 }, postings = {} }
        account.sellerLedgers[key] = seller
    end
    return seller
end

local function importPersonal(seller, ledger, postings)
    local prior = migrated[seller]
    local revision = ledger and ledger.revision
    if prior and prior.ledger == ledger and prior.revision == revision and prior.postings == postings then return end
    if ledger and (not prior or prior.ledger ~= ledger or prior.revision ~= revision) then
        local changed = false
        for key, quantity in pairs(ledger.quantities or {}) do
            if quantity > (seller.ledger.quantities[key] or 0) then
                seller.ledger.quantities[key] = quantity
                changed = true
            end
        end
        if changed then seller.ledger.revision = seller.ledger.revision + 1 end
    end
    if postings and (not prior or prior.postings ~= postings) then
        for id, old in pairs(postings) do
            -- The account record can already include a later return, sale or
            -- verified debit. Adopt missing facts from the personal archive.
            local receipt = seller.postings[id] or {}
            for field, value in pairs(old) do
                if receipt[field] == nil then receipt[field] = value end
            end
            seller.postings[id] = receipt
        end
    end
    migrated[seller] = { ledger = ledger, revision = revision, postings = postings }
end

-- Both native capture and TSM import write into the same seller archive on
-- the current character. Logout persists these facts for the farmer to read.
function ns.GetCurrentFarmSellerArchive()
    if not ns.GetFarmBankAccount then return end
    local account, key = ns.GetFarmBankAccount()
    if not account or not key then return end
    local seller = sellerArchive(account, key)
    local personal = ns.GetCharacterSettings()
    local oldPostings, oldLedger = personal.auctionPostings, personal.runSalesLedger and personal.runSalesLedger[key]
    if oldPostings or oldLedger then
        local region = GetCurrentRegion and GetCurrentRegion() or "local"
        -- The original personal posting table did not include its market.
        -- Pin it on first migration so a character transfer cannot replay it.
        if oldPostings then
            local scope = tostring(region) .. "|" .. key
            personal.bankLegacyPostingScope = personal.bankLegacyPostingScope or scope
            if personal.bankLegacyPostingScope ~= scope then oldPostings = nil end
        end
        if oldLedger then
            personal.bankLegacyLedgerRegion = personal.bankLegacyLedgerRegion or region
            if personal.bankLegacyLedgerRegion ~= region then oldLedger = nil end
        end
    end
    importPersonal(seller, oldLedger, oldPostings)
    return seller
end

function ns.GetFarmSellerAccounting(key)
    local current, owner, realm, faction = ns.GetBankSellerIdentity()
    local account = current and ns.GetFarmBankAccount and ns.GetFarmBankAccount()
    local seller
    if key and key == current then
        seller = ns.GetCurrentFarmSellerArchive()
    elseif key and account then
        local character = account.characters and account.characters[key]
        owner = character and character.name
        if owner and ns.FarmBankOwnerKey(owner, realm, faction) == key then seller = sellerArchive(account, key) end
    end
    if not seller then return {}, { complete = false, available = false } end
    -- TSM's persisted realm-level CSV includes the alt's latest accounting
    -- after it logs out. Filter by the exact owner before reconciling native
    -- auction IDs, which are also kept separate by seller.
    local events, meta = ns.ReadFarmSellerTSMArchive(seller.ledger, owner, realm, faction)
    return events, meta, seller
end

function ns.GetBankSellerLedger(key)
    local events, meta, seller = ns.GetFarmSellerAccounting(key)
    if not seller then return { events = events, postingCosts = {}, meta = meta } end
    local costs = ns.GetFarmPostingCosts(events, seller.postings, seller.vendorWitnesses)
    events, costs = ns.GetFarmSettlementEvents(events, costs, seller.postings)
    return { events = events, postingCosts = costs, meta = meta }
end
