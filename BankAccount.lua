local _, ns = ...

-- WoW loads account SavedVariables on every character. A ruleset, faction
-- and region keep unrelated rosters and same-named characters separate.
function ns.GetFarmBankAccount()
    local key, name, realm, faction = ns.GetBankSellerIdentity()
    if not (key and name and realm and faction) then return end
    local region = GetCurrentRegion and GetCurrentRegion() or "local"
    local scope = table.concat({region, realm, faction}, "|")
    if type(ForeverFarmWatchDB) ~= "table" then ForeverFarmWatchDB = {} end
    local db = ForeverFarmWatchDB
    db.bankAccounts = db.bankAccounts or {}
    local account = db.bankAccounts[scope]
    if not account then
        account = { characters = {} }
        db.bankAccounts[scope] = account
    end
    if not account.characters[key] then account.characters[key] = { name = name } end
    return account, key
end

-- The original character retains its full run journal. Share the immutable
-- inputs for custody and the opening estimates needed to view payouts on an alt.
function ns.ShareFarmRunHistory()
    local account, owner = ns.GetFarmBankAccount()
    if not account then return end
    local char = account.characters[owner]
    local revision = ns.GetRouteHistoryRevision()
    if char.runs and char.runsRevision == revision and char.runMirrorVersion == 4 then return end
    local runs = {}
    for _, run in ipairs(ns.GetRouteRunHistory()) do
        local items = {}
        for _, item in ipairs(run.items) do
            items[#items + 1] = { itemID = item.itemID, name = item.name, count = item.count, acquisitions = item.acquisitions }
        end
        runs[#runs + 1] = { runID = run.runID, routeID = run.routeID, itemID = run.itemID, name = run.name, zone = run.zone, level = run.level,
            startingStock = run.startingStock, mapID = run.mapID,
            startMode = run.startMode, npcID = run.npcID, area = run.area, x = run.x, y = run.y,
            kills = run.kills, allKills = run.allKills,
            elapsed = run.elapsed, startedAt = run.startedAt, finishedAt = run.finishedAt, coin = run.coin, items = items,
            estimatedPerHour = run.estimatedPerHour, estimatedKnownPerHour = run.estimatedKnownPerHour,
            estimatedPriced = run.estimatedPriced, estimatedEligible = run.estimatedEligible,
            estimateBasis = run.estimateBasis, estimateRuns = run.estimateRuns, estimateElapsed = run.estimateElapsed,
            openingSales = run.openingSales }
    end
    char.runs, char.runsRevision, char.runMirrorVersion = runs, revision, 4
end

function ns.GetFarmBankSources(reports, events, meta, costs)
    local account, owner = ns.GetFarmBankAccount()
    if not account then return end
    local mail = ns.GetBankMailTransfers()
    if not mail or #mail == 0 then return end
    local function postings(key)
        local seller = account.sellerLedgers and account.sellerLedgers[key]
        return seller and seller.postings
    end
    local sources = { [owner] = { reports = reports, events = events, meta = meta, postingCosts = costs, postings = postings(owner) } }
    local function include(key)
        local char = account.characters[key]
        if not char or sources[key] then return end
        local ledger = ns.GetBankSellerLedger(key)
        sources[key] = { reports = char.runs or {}, events = ledger and ledger.events or {},
            meta = ledger and ledger.meta or { complete = false, available = false },
            postingCosts = ledger and ledger.postingCosts or {}, postings = postings(key) }
    end
    for _, transfer in ipairs(mail) do
        include(transfer.from)
        include(transfer.to)
        if transfer.receiveOwner then include(transfer.receiveOwner) end
    end
    return owner, sources, mail
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function() ns.ShareFarmRunHistory() end)
