local _, ns = ...
local MAIL_SLOP, GROUP_WINDOW = 2, 300

local function integer(n, minimum)
    return type(n) == "number" and n >= minimum and n < math.huge and n % 1 == 0
end

local function failure(kind)
    return kind == "expired" or kind == "cancelled"
end

local function witnessed(r)
    if not (r.verified == true and failure(r.outcome) and not r.conflict and not r.partial and not r.sawSale) then return false end
    if not (integer(r.auctionID, 1) and integer(r.postedAt, 1) and integer(r.outcomeAt, r.postedAt)
        and integer(r.itemID, 1) and integer(r.quantity, 1) and integer(r.deposit, 0)) then return false end
    local id = type(r.itemString) == "string" and (r.itemString:match("^i:(%d+)$") or r.itemString:match("^i:(%d+):"))
    return tonumber(id) == r.itemID
end

local function nativeEvent(r)
    return {
        key = "native-return:" .. r.auctionID, nativeReturn = true, auctionID = r.auctionID,
        kind = r.outcome, time = r.outcomeAt, itemID = r.itemID, itemString = r.itemString,
        quantity = r.quantity, stackSize = r.quantity,
    }
end

local function nativeCost(r)
    return { postedAt = r.postedAt, auctionID = r.auctionID, lostDeposit = r.deposit, stockBefore = r.stockBefore,
        match = "witnessed return" }
end

local function compatible(e, r, size)
    return (not r.itemID or r.itemID == e.itemID) and (not r.itemString or not e.itemString or r.itemString == e.itemString)
        and (not r.quantity or not size or r.quantity == size)
end

local function indexReceipts(receipts)
    local byID, buckets, verified = {}, { expired = {}, cancelled = {} }, {}
    for _, r in pairs(receipts) do
        if integer(r.auctionID, 1) and not byID[r.auctionID] then
            byID[r.auctionID] = r
            if witnessed(r) then verified[#verified + 1] = r end
            local at, kind = r.outcomeAt, r.outcome
            -- A scheduled end can make a TSM/native match ambiguous, but it
            -- cannot create a return by itself.
            if not kind and not r.sawSale then at, kind = r.expectedEnd, "expired" end
            if failure(kind) and integer(at, 1) then
                local key = math.floor(at / GROUP_WINDOW)
                local group = buckets[kind][key] or {}
                group[#group + 1] = { receipt = r, time = at }
                buckets[kind][key] = group
            end
        end
    end
    return byID, buckets, verified
end

local function ledgerMatches(e, byID, buckets)
    if e.auctionID then
        local r = byID[e.auctionID]
        return r and { r } or {}, true
    end
    if not integer(e.time, 1) or not integer(e.quantity, 1) then return {}, false end
    local size = e.stackSize or e.quantity
    local span = size == e.quantity and MAIL_SLOP or (GROUP_WINDOW + MAIL_SLOP)
    local matches, anchor = {}, false
    for bucket = math.floor((e.time - span) / GROUP_WINDOW), math.floor((e.time + span) / GROUP_WINDOW) do
        for _, candidate in ipairs(buckets[e.kind][bucket] or {}) do
            local distance = math.abs(candidate.time - e.time)
            if distance <= span and compatible(e, candidate.receipt, size) then
                matches[#matches + 1] = candidate.receipt
                if distance <= MAIL_SLOP then anchor = true end
            end
        end
    end
    return matches, anchor
end

local function fullyCovered(e, match, uses)
    if not match.anchor or not integer(e.quantity, 1) then return false end
    local size = e.stackSize or e.quantity
    if not integer(size, 1) or #match.list * size ~= e.quantity then return false end
    for _, r in ipairs(match.list) do
        if uses[r] ~= 1 or not witnessed(r) or r.outcome ~= e.kind or r.quantity ~= size
            or r.itemID ~= e.itemID or (not e.auctionID and r.itemString ~= e.itemString) then return false end
    end
    return true
end

-- A settlement view only. Original TSM events, posting evidence and saved
-- native receipts remain untouched. TSM groups matching returns within five
-- minutes around the first stored timestamp, using the original stack size.
function ns.GetFarmSettlementEvents(events, postingCosts, receipts)
    postingCosts = postingCosts or {}
    if not receipts then
        receipts = ns.GetRunPostingReceipts and ns.GetRunPostingReceipts() or ns.GetCharacterSettings().auctionPostings or {}
    end
    local byID, buckets, verified = indexReceipts(receipts)
    if #verified == 0 then return events, postingCosts end
    local matches, uses, previousNative = {}, {}, {}
    for _, e in ipairs(events) do
        if e.nativeReturn and byID[e.auctionID] and e.key == "native-return:" .. e.auctionID then
            previousNative[e] = true
        elseif failure(e.kind) then
            local list, anchor = ledgerMatches(e, byID, buckets)
            local prior = postingCosts[e]
            local linked = prior and byID[prior.auctionID]
            if linked then
                -- The caller may already have identified this listing. Never
                -- emit it as a second event, even with a different mail time.
                local present = false
                for _, member in ipairs(list) do if member == linked then present = true break end end
                if not present then list[#list + 1] = linked end
            end
            matches[e] = { list = list, anchor = anchor }
            for _, r in ipairs(list) do uses[r] = (uses[r] or 0) + 1 end
        end
    end

    local effective, costs = {}, {}
    local function include(e, cost)
        effective[#effective + 1] = e
        if cost then costs[e] = cost end
    end
    for _, e in ipairs(events) do
        local match = matches[e]
        if match and fullyCovered(e, match, uses) then
            local r = match.list[1]
            if #match.list == 1 and r.postedAt <= e.time then
                include(e, nativeCost(r))
            else
                -- Keep the individual posting intervals: two failed auctions
                -- may be the same stack posted, returned and posted again.
                for _, member in ipairs(match.list) do include(nativeEvent(member), nativeCost(member)) end
            end
        elseif not previousNative[e] then
            local cost = postingCosts[e]
            -- A number of one-item returns cannot corroborate a single
            -- two-item posting just because the ledger summed them to two.
            if match and not e.auctionID and e.stackSize and e.stackSize ~= e.quantity
                and cost and cost.auctionID then cost = nil end
            include(e, cost)
        end
    end
    for _, r in ipairs(verified) do
        -- A plausible but unresolved overlap leaves the TSM entry pending.
        if not uses[r] then include(nativeEvent(r), nativeCost(r)) end
    end
    table.sort(effective, function(a, b)
        if a.time ~= b.time then return a.time < b.time end
        return a.key < b.key
    end)
    return effective, costs
end
