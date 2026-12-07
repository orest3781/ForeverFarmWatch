local _, ns = ...
local ah, frame = C_AuctionHouse, CreateFrame("Frame")
local pending, blockedUntil, revision, noticeQueued = nil, 0, 0, false
local cancelRequests, installed = {}, {}
local stockChecks = {}
local CONFIRM_SECONDS, MAIL_SECONDS = 15, 2
local DURATION_HOURS = { 2, 8, 24 } -- Forever native duration indices
local SALE_MAIL_WINDOW = 60 * 60 + 5 * 60 + MAIL_SECONDS

-- Forever's native API documents the duration-specific deposit at submission, auction
-- IDs on creation and expiry, and the quantity in the owner's listing. Neither
-- the owned listing nor TSM's expired/cancelled mail ledger contains the deposit.
-- https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua
local function plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

local function integer(v, minimum)
    v = plain(v)
    if type(v) == "number" and v >= minimum and v < math.huge and v % 1 == 0 then return v end
end

local function read(f, ...)
    if type(f) == "function" then
        local ok, v = pcall(f, ...)
        if ok then return plain(v) end
    end
end

local function data()
    local shared = ns.GetCurrentFarmSellerArchive and ns.GetCurrentFarmSellerArchive()
    if shared then return shared.postings end
    local db = ns.GetCharacterSettings()
    if not db.auctionPostings then db.auctionPostings = {} end
    return db.auctionPostings
end

ns.GetRunPostingReceipts = data

local function change()
    revision = revision + 1
    if ns.OnFarmPostingCostsChanged and not noticeQueued then
        noticeQueued = true
        local function notify()
            noticeQueued = false
            ns.OnFarmPostingCostsChanged()
        end
        if C_Timer and C_Timer.After then C_Timer.After(0, notify) else notify() end
    end
end

function ns.GetFarmPostingCostRevision()
    return revision
end

local function serverNow()
    return integer(read(GetServerTime), 1) or integer(read(time), 1)
end

local function itemString(link)
    if type(link) == "string" then return read(TSM_API and TSM_API.ToItemString, link) end
end

local function record(id)
    local all = data()
    if not all[id] then all[id] = { auctionID = id } end
    return all[id]
end

local function observeInfo(r, info, owned)
    if type(info) ~= "table" then return end
    local key = plain(info.itemKey)
    local itemID = type(key) == "table" and integer(key.itemID, 1)
    local variant = itemString(plain(info.itemLink))
    if itemID and ((r.itemID and itemID ~= r.itemID) or (r.claimedItem and itemID ~= r.claimedItem)) then r.conflict = true end
    if variant and r.itemString and variant ~= r.itemString then r.conflict = true end
    if itemID then r.itemID = itemID end
    if variant then r.itemString = variant end
    if not owned then return end
    local quantity = integer(info.quantity, 1)
    if quantity and r.quantity and quantity ~= r.quantity then r.partial = true end
    -- An owned refresh can follow a partial sale. Only the actual submission
    -- establishes the original quantity; this field corroborates or rules it out.
    r.ownedQuantity = quantity or r.ownedQuantity
    if quantity then r.maxOwnedQuantity = math.max(r.maxOwnedQuantity or 0, quantity) end
    if Enum and Enum.AuctionStatus and plain(info.status) == Enum.AuctionStatus.Sold then
        r.sawSale = true
        r.soldObservedAt = r.soldObservedAt or serverNow()
    elseif Enum and Enum.AuctionStatus and plain(info.status) == Enum.AuctionStatus.Active then
        local left, now = integer(info.timeLeftSeconds, 0), serverNow()
        if left and now then r.expectedEnd = now + left end
    end
end

local function settle()
    local p = pending
    if not p or not p.quote or not p.startMoney or #p.receipts == 0 or p.invalid then return end
    local wallet = integer(read(GetMoney), 0)
    if not wallet then return end
    local debit = p.startMoney - wallet
    if debit < (p.previousDebit or 0) or debit > p.totalQuote or (p.quote > 0 and debit % p.quote ~= 0) then
        p.invalid = true
        return
    end
    p.previousDebit = debit
    if #p.receipts ~= p.listings or debit ~= p.totalQuote then return end
    for _, r in ipairs(p.receipts) do
        if not r.conflict and not r.partial and r.deposit == nil then
            r.deposit = p.quote
        end
    end
    pending = nil
    change()
end

local function current()
    if pending and GetTime() > pending.untilTime then pending = nil end
    return pending
end

-- The secure submission hook can run after a local bag count has changed.
-- Confirm the exact pre-post count against the later carried-stock decrease.
local function verifyPostingStock()
    if not next(stockChecks) then return end
    local bags = read(ns.GetFarmCarriedStock)
    local now = GetTime()
    for key, check in pairs(stockChecks) do
        if now > check.untilTime then
            stockChecks[key] = nil
        elseif bags then
            local remaining = bags[key] or 0
            if remaining == check.before - check.count then
                check.receipt.stockBefore = check.before
                stockChecks[key] = nil
                change()
            elseif remaining ~= check.before then
                -- Another change interleaved with the post.
                stockChecks[key] = nil
            end
        end
    end
end

local function post(commodity, location, duration, quantity)
    if not location then return end
    local previous = current()
    if previous then
        settle()
        if pending and #pending.receipts < pending.listings then
            -- Two unresolved submissions could share an item, duration and price.
            blockedUntil = GetTime() + CONFIRM_SECONDS
        end
    end
    pending = nil
    if GetTime() < blockedUntil then blockedUntil = GetTime() + CONFIRM_SECONDS return end
    quantity, duration = integer(quantity, 1), integer(duration, 1)
    local itemID = integer(read(C_Item and C_Item.GetItemID, location), 1)
    if not itemID or not quantity or not duration then return end
    local each = commodity and quantity or 1
    local quote, total
    if commodity then
        quote = integer(read(ah.CalculateCommodityDeposit, itemID, duration, quantity), 0)
        total = quote
    else
        quote = integer(read(ah.CalculateItemDeposit, location, duration, 1), 0)
        total = quantity == 1 and quote or integer(read(ah.CalculateItemDeposit, location, duration, quantity), 0)
        if not quote or total ~= quantity * quote then quote, total = nil, nil end
    end
    local link = read(C_Item and C_Item.GetItemLink, location)
    local key = commodity and ("i:" .. itemID) or itemString(link)
    if key then
        verifyPostingStock()
        stockChecks[key] = nil
    end
    pending = {
        itemID = itemID, itemString = key,
        stockBefore = (commodity or quantity == 1) and key and read(ns.GetFarmCarriedStockForPost, location, key) or nil,
        quantity = each, listings = commodity and 1 or quantity, duration = duration,
        quote = quote, totalQuote = total, startMoney = integer(read(GetMoney), 0),
        untilTime = GetTime() + CONFIRM_SECONDS, receipts = {},
    }
end

local function created(id)
    id = integer(id, 1)
    if not id then return end
    local r = record(id)
    if r.postedAt then return end
    r.postedAt = serverNow()
    observeInfo(r, read(ah.GetAuctionInfoByID, id))
    local p = current()
    if p and #p.receipts < p.listings then
        if (r.itemID and r.itemID ~= p.itemID) or (r.itemString and p.itemString and r.itemString ~= p.itemString) then
            p.invalid = true
            r.conflict = true
        else
            -- A client can publish the ID before caching its item. The secure
            -- hook's claim remains unusable until the API confirms the item ID.
            r.claimedItem, r.quantity, r.duration = p.itemID, p.quantity, p.duration
            r.itemString = r.itemString or p.itemString
            if p.itemString and p.stockBefore and p.stockBefore >= p.quantity then
                stockChecks[p.itemString] = { before = p.stockBefore, count = p.quantity, receipt = r,
                    untilTime = GetTime() + CONFIRM_SECONDS }
                verifyPostingStock()
            end
        end
        p.receipts[#p.receipts + 1] = r
        p.untilTime = GetTime() + CONFIRM_SECONDS
        settle()
    end
    change()
end

local function owned()
    local all = data()
    local n = integer(read(ah.GetNumOwnedAuctions), 0)
    for i = 1, n or 0 do
        local info = read(ah.GetOwnedAuctionInfo, i)
        local id = type(info) == "table" and integer(info.auctionID, 1)
        if id then
            local r = all[id] or record(id)
            r.firstSeenAt = r.firstSeenAt or serverNow()
            local itemID, variant, remaining, sale, partial, conflict, ends = r.itemID, r.itemString, r.ownedQuantity, r.sawSale, r.partial, r.conflict, r.expectedEnd
            observeInfo(r, info, true)
            if itemID ~= r.itemID or variant ~= r.itemString or remaining ~= r.ownedQuantity or sale ~= r.sawSale
                or partial ~= r.partial or conflict ~= r.conflict or ends ~= r.expectedEnd then change() end
        end
    end
end

local function outcome(id, kind, verified)
    id = integer(id, 1)
    if not id then return end
    local r = record(id)
    if kind == "sold" then
        r.sawSale, r.soldAt = true, serverNow()
        change()
        return
    end
    if r.outcome and r.outcome ~= kind then r.conflict = true change() return end
    if r.outcome and (r.verified or not verified) then return end
    r.outcome, r.outcomeAt, r.verified = kind, r.outcomeAt or serverNow(), verified
    change()
end

local function hook(name, fn)
    if not installed[name] and type(ah[name]) == "function" and hooksecurefunc then
        installed[name] = pcall(hooksecurefunc, ah, name, fn)
    end
end

local function install()
    ah = C_AuctionHouse
    if not ah then return end
    for _, method in ipairs({"PostCommodity", "ConfirmPostCommodity"}) do
        hook(method, function(...) post(true, ...) end)
    end
    for _, method in ipairs({"PostItem", "ConfirmPostItem"}) do
        hook(method, function(...) post(false, ...) end)
    end
    hook("CancelAuction", function(id)
        id = integer(id, 1)
        if id then cancelRequests[id] = GetTime() + CONFIRM_SECONDS end
    end)
end

for _, name in ipairs({"PLAYER_LOGIN", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "PLAYER_MONEY", "BAG_UPDATE_DELAYED",
    "AUCTION_HOUSE_AUCTION_CREATED", "OWNED_AUCTIONS_UPDATED", "AUCTION_CANCELED", "AUCTION_HOUSE_AUCTIONS_EXPIRED",
    "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", "AUCTION_HOUSE_POST_WARNING", "AUCTION_HOUSE_POST_ERROR",
    "AUCTION_HOUSE_SHOW_ERROR", "AUCTION_MULTISELL_FAILURE"}) do
    pcall(frame.RegisterEvent, frame, name)
end
frame:SetScript("OnEvent", function(_, event, a, _, c)
    if event == "PLAYER_LOGIN" or event == "AUCTION_HOUSE_SHOW" then install()
    elseif event == "BAG_UPDATE_DELAYED" then verifyPostingStock()
    elseif event == "PLAYER_MONEY" then verifyPostingStock(); if current() then settle() end
    elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then created(a)
    elseif event == "OWNED_AUCTIONS_UPDATED" then owned()
    elseif event == "AUCTION_HOUSE_AUCTIONS_EXPIRED" then outcome(a, "expired", true)
    elseif event == "AUCTION_CANCELED" then
        local id = integer(a, 1)
        if id then
            outcome(id, "cancelled", cancelRequests[id] ~= nil and GetTime() <= cancelRequests[id])
            cancelRequests[id] = nil
        end
    elseif event == "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION" then
        local types = Enum and Enum.AuctionHouseNotification
        if types and plain(a) == types.AuctionSold then outcome(c, "sold", true)
        elseif types and plain(a) == types.AuctionExpired then outcome(c, "expired", true) end
    else
        if current() then settle() end
        pending = nil
        if event ~= "AUCTION_HOUSE_POST_WARNING" then cancelRequests = {} end
    end
end)

local function sameIdentity(r, e)
    if r.itemID and r.itemID ~= e.itemID then return false end
    if r.quantity and r.quantity ~= e.quantity then return false end
    if r.itemString and e.itemString and r.itemString ~= e.itemString then return false end
    return true
end

-- TSM reconstructs returned-mail time from days left and saves whole seconds.
-- Match both directions within the rounding window. Never choose the nearest of
-- several listings. An owned-list expiry without a native outcome is a
-- separate, explicitly probable match, never a verified loss.
function ns.GetFarmPostingCosts(events, receipts, vendorWitnesses)
    if not receipts and ns.GetCurrentFarmSellerArchive then
        local seller = ns.GetCurrentFarmSellerArchive()
        vendorWitnesses = seller and seller.vendorWitnesses
        receipts = seller and seller.postings
    end
    local all, byTime = receipts or data(), {}
    for _, r in pairs(all) do
        local hours = DURATION_HOURS[r.duration]
        local scheduled = r.expectedEnd or (r.postedAt and hours and r.postedAt + hours * 3600)
        local at = r.outcomeAt or (not r.sawSale and scheduled)
        if at then
            local index = byTime[at] or {}
            byTime[at] = index
            index[#index + 1] = r
        end
    end
    local map, candidates, uses = {}, {}, {}
    for _, e in ipairs(events) do
        local candidate, count = nil, 0
        if e.auctionID then
            local r = all[e.auctionID]
            if r and sameIdentity(r, e) then candidate, count = r, 1 end
        elseif (e.kind == "expired" or e.kind == "cancelled") and integer(e.time, 1) and
            (not e.stackSize or e.quantity == e.stackSize) then
            for t = e.time - MAIL_SECONDS, e.time + MAIL_SECONDS do
                for _, r in ipairs(byTime[t] or {}) do
                    if (r.outcome or "expired") == e.kind and sameIdentity(r, e) then
                        candidate, count = r, count + 1
                        uses[r] = (uses[r] or 0) + 1
                    end
                end
            end
        end
        if e.auctionID and candidate then uses[candidate] = (uses[candidate] or 0) + 1 end
        if count == 1 then candidates[e] = candidate end
    end
    for e, r in pairs(candidates) do
        local direct = e.auctionID == r.auctionID
        local failed = e.kind == "expired" or e.kind == "cancelled"
        if uses[r] == 1 and r.postedAt and r.itemID == e.itemID and r.quantity == e.quantity and not r.conflict
            and (direct or (r.itemString and r.itemString == e.itemString))
            and (e.kind == "auction" and direct or (failed and (not r.outcome or r.outcome == e.kind))) then
            local loss
            if failed and not r.sawSale and not r.partial then loss = r.deposit end
            if direct or r.verified then
                map[e] = { postedAt = r.postedAt, auctionID = r.auctionID, lostDeposit = loss, stockBefore = r.stockBefore,
                    match = direct and "auction ID" or "observed outcome" }
            elseif not r.outcome and not r.sawSale and not r.partial then
                map[e] = { probablePostedAt = r.postedAt, auctionID = r.auctionID, probableLostDeposit = loss, match = "scheduled expiry" }
            end
        end
    end
    -- TSM seller mail has no listing ID, can aggregate smaller postings and
    -- dates the letter. Plausible old listings bound the eligible stock; only
    -- a unique, corroborated sale can positively identify the actual posting.
    -- Forever seller delivery is 60 minutes; TSM combines sales within another
    -- five minutes. Time in the inbox is already removed by TSM's reconstruction.
    -- https://worldofwarcraft.blizzard.com/en-us/news/24315281
    local returned, byItem = {}, {}
    for e, match in pairs(map) do
        local r = all[match.auctionID]
        if (e.kind == "expired" or e.kind == "cancelled") and match.postedAt and not r.partial and not r.sawSale then
            returned[match.auctionID] = true
        end
    end
    for id, r in pairs(all) do
        if r.itemID and (r.postedAt or r.firstSeenAt) and not returned[id] then
            local group = byItem[r.itemID] or {}
            byItem[r.itemID] = group
            group[#group + 1] = r
        end
    end
    local sole, saleUses = {}, {}
    for _, e in ipairs(events) do
        if e.kind == "auction" and integer(e.time, 1) and not map[e] then
            local earliest, possibleUnits, unknownQuantity, matches, only = nil, 0, false, 0, nil
            for _, r in ipairs(byItem[e.itemID] or {}) do
                local start = r.postedAt or r.firstSeenAt
                local quantity = r.quantity or r.maxOwnedQuantity or r.ownedQuantity
                local last = r.outcomeAt or r.soldObservedAt or (quantity == 1 and r.soldAt)
                    or r.expectedEnd or (start + (DURATION_HOURS[r.duration] or 24) * 3600)
                if start <= e.time and last + SALE_MAIL_WINDOW >= e.time and
                    (not e.itemString or not r.itemString or r.itemString == e.itemString) then
                    matches, only = matches + 1, r
                    saleUses[r] = (saleUses[r] or 0) + 1
                    earliest = earliest and math.min(earliest, start) or start
                    if quantity then possibleUnits = possibleUnits + quantity else unknownQuantity = true end
                end
            end
            if earliest then
                map[e] = { earliestPossiblePostedAt = earliest, postingBoundOnly = true,
                    possiblePostingUnits = not unknownQuantity and math.min(possibleUnits, e.quantity) or nil }
            end
            local saleTime = e.time - 3600
            if matches == 1 and only.sawSale and not only.conflict and not only.partial and not only.outcome
                and only.postedAt and only.quantity == e.quantity and e.stackSize == e.quantity
                and only.itemString and only.itemString == e.itemString
                and (only.soldObservedAt or only.soldAt)
                and saleTime >= only.postedAt - MAIL_SECONDS
                and saleTime <= only.postedAt + (DURATION_HOURS[only.duration] or 24) * 3600 + MAIL_SECONDS
                and (not only.soldObservedAt or saleTime <= only.soldObservedAt + MAIL_SECONDS)
                and (not only.soldAt or math.abs(saleTime - only.soldAt) <= MAIL_SECONDS) then
                sole[e] = only
            end
        end
    end
    -- TSM seller mail lacks an auction ID. Only one witnessed full sale can
    -- explain this one receipt, and that posting must not fit any other receipt.
    for e, r in pairs(sole) do
        if saleUses[r] == 1 and not uses[r] then
            map[e] = { postedAt = r.postedAt, auctionID = r.auctionID, stockBefore = r.stockBefore,
                match = "unique witnessed sale" }
        end
    end
    if ns.MatchFarmVendorReceipts then ns.MatchFarmVendorReceipts(events, map, vendorWitnesses) end
    return map
end
