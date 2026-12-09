local _, ns = ...
local frame = CreateFrame("Frame")
local hooks, open, outgoing, inbox, requests, bagCounts = {}, false, nil, {}, {}, nil
local groups, inboxComplete = {}, false
local sendHoldUntil = 0
local requestSequence = 0
local visit, visibleParcels = nil, {}
local readBags, composeBaseline
local DAY, SLOP = 86400, 5

local function now()
    return GetServerTime and GetServerTime() or time()
end

local function public(v)
    if not (issecretvalue and issecretvalue(v)) then return v end
end

local function mailbook()
    local account = ns.GetFarmBankAccount()
    if not account then return end
    account.mail = account.mail or { parcels = {}, sequence = 0 }
    return account.mail, account.characters or {}
end

local function trim(s)
    if type(s) == "string" then return s:match("^%s*(.-)%s*$") end
end

local function fingerprint(s)
    local a, b = 1, 17
    for i = 1, #s do
        local byte = s:byte(i)
        a, b = (a * 257 + byte) % 2147483647, (b * 263 + byte) % 2147483629
    end
    return ("%d/%d/%d"):format(#s, a, b)
end

local function address(name, realm)
    name = trim(public(name))
    if not name or name == "" then return end
    local character, suffix = name:match("^(.+)%-([^-]+)$")
    if suffix then
        local function normalized(s) return (s or ""):lower():gsub("[%s%-']", "") end
        local r = normalized(suffix)
        if r == normalized(realm) or r == normalized(GetRealmName and GetRealmName())
            or r == normalized(GetNormalizedRealmName and GetNormalizedRealmName()) then return character end
    end
    return name
end

local function resolve(name, roster)
    local lookup, short = name:lower(), nil
    for key, char in pairs(roster) do
        local full = char.name and char.name:lower()
        if full == lookup then return key end
        if full and full:match("^([^%s]+)%s") == lookup then
            if short then short = false elseif short == nil then short = key end
        end
    end
    return short or nil
end

local function variant(link, id)
    if type(public(link)) ~= "string" then return end
    if TSM_API and TSM_API.ToItemString then
        local ok, key = pcall(TSM_API.ToItemString, link)
        if ok and type(public(key)) == "string" and tonumber(key:match("^i:(%d+)")) == id then return key end
    end
    -- Without TSM, only accept plain item payloads with zero/empty modifiers.
    local payload = link:match("|Hitem:([^|]+)|h")
    if payload and payload:match("^%d+([:0]*)$") and tonumber(payload:match("^%d+")) == id then return "i:" .. id end
end

local function slots(getItem, getLink, index, limit)
    local list, totals = {}, {}
    if not getItem or not getLink then return end
    for slot = 1, limit do
        local name, id, _, count, link
        if index then
            name, id, _, count = getItem(index, slot)
            link = getLink(index, slot)
        else
            name, id, _, count = getItem(slot)
            link = getLink(slot)
        end
        name, id, count, link = public(name), public(id), public(count), public(link)
        if name or id or link then
            id = id or (type(link) == "string" and tonumber(link:match("|Hitem:(%d+)")))
            local key = variant(link, id)
            if not key or type(count) ~= "number" or count <= 0 then return end
            list[slot] = { itemID = id, itemString = key, quantity = count, name = name }
            totals[key] = (totals[key] or 0) + count
        end
    end
    return list, totals
end

ns.GetFarmMailItemKey = variant

local function onSend(target, subject)
    -- The native and TSM interfaces both call SendMail. Syndicator also uses
    -- this secure post-hook while the submitted attachments are readable.
    local at = now()
    if at < sendHoldUntil or (outgoing and at <= outgoing.sentAt + 20) then
        outgoing, sendHoldUntil = nil, at + 20
        return
    end
    outgoing = { sentAt = at }
    local sender, full, realm, faction = ns.GetBankSellerIdentity()
    target = address(target, realm)
    subject = public(subject)
    if not sender or not target or type(subject) ~= "string" then return end
    local list, totals = slots(GetSendMailItem, GetSendMailItemLink, nil, ATTACHMENTS_MAX_SEND or 12)
    if not list or not next(list) then return end
    local items = {}
    local submittedBags = readBags()
    for _, part in pairs(list) do
        if not items[part.itemString] then
            part.quantity = totals[part.itemString]
            part.submittedStock = submittedBags and (submittedBags[part.itemString] or 0)
            part.takes = {}
            items[part.itemString] = part
        end
    end
    outgoing = { from = sender, senderName = full, target = target, realm = realm, faction = faction,
        sentAt = at, subjectKey = fingerprint(subject), subjectLength = #subject, items = items }
end

local function sent()
    local p = outgoing
    outgoing = nil
    if not p or not p.items or now() > p.sentAt + 20 then return end
    local db = mailbook()
    if not db then return end
    local after = readBags()
    for key, part in pairs(p.items) do
        local remaining = after and (after[key] or 0)
        if remaining and part.submittedStock then
            local before = remaining + part.quantity
            -- Depending on the mail UI, attachments leave carried stock either on
            -- attachment or on sending. Only accept an observed matching decrease.
            if part.submittedStock == before or (part.submittedStock == remaining
                and composeBaseline and (composeBaseline[key] or 0) == before) then
                part.sendStockBefore = before
            end
        end
        part.submittedStock = nil
    end
    composeBaseline = after
    db.sequence = db.sequence + 1
    p.id = db.sequence
    db.parcels[p.id] = p
    if ns.OnFarmMailReviewChanged then ns.OnFarmMailReviewChanged() end
    if ns.OnFarmBankMailChanged then ns.OnFarmBankMailChanged() end
end

local function left(part)
    local n = part.quantity
    for _, take in ipairs(part.takes) do n = n - take.quantity end
    return n
end

local function recordTake(part, quantity, owner, before, returned)
    local db = mailbook()
    db.takeSequence = (db.takeSequence or 0) + 1
    part.takes[#part.takes + 1] = { quantity = quantity, at = now(), owner = owner, stockBefore = before, seq = db.takeSequence }
    if visit then
        local field = returned and "returned" or "collected"
        visit[field] = visit[field] + quantity
    end
end

function ns.GetFarmMailVisit()
    if visit then return visit end
    local book = mailbook()
    local owner = ns.GetBankSellerIdentity()
    return book and book.lastVisits and book.lastVisits[owner]
end

local function observeVisit(current, owner)
    if not visit or not owner then return end
    local matches, visible = {}, {}
    local readable = true
    for _, letter in pairs(current) do
        if not letter.manifest then
            readable = false -- An unread attachment could be another copy of an apparent match.
        elseif letter.parcel then
            local id = letter.parcel.id
            matches[id] = (matches[id] or 0) + 1
        elseif letter.members then
            for _, p in ipairs(letter.members) do matches[p.id] = (matches[p.id] or 0) + 2 end
        end
    end
    local changed = false
    for _, letter in pairs(current) do
        local p = letter.parcel
        if readable and p and matches[p.id] == 1 then
            visible[p.id] = true
            if not visit.seen[p.id] then
                visit.seen[p.id], visit.matched = true, visit.matched + 1
                p.lastSeenAt, p.lastSeenBy, p.seenReturned = now(), owner, letter.returned
            end
            if not visibleParcels[p.id] then changed = true end
        end
    end
    for id in pairs(visibleParcels) do if not visible[id] then changed = true end end
    visibleParcels = visible
    return changed
end

function ns.IsFarmLetterVisible(id) return visibleParcels[id] == true end

function ns.GetBankMailTransfers()
    local result = {}
    local db, roster = mailbook()
    if not db then return result end
    for _, p in pairs(db.parcels) do
        local destination = p.confirmedTo or resolve(p.target, roster)
        local to = destination or ns.FarmBankOwnerKey(p.target, p.realm, p.faction)
        for key, part in pairs(p.items) do
            local function emit(n, index, take)
                result[#result + 1] = { key = ("mail:%010d:%s:%04d"):format(p.id, key, index), from = p.from, to = to,
                    recipientName = destination and roster[destination] and roster[destination].name or p.target,
                    ownedRecipient = destination ~= nil, itemID = part.itemID, itemString = key, name = part.name,
                    quantity = n, sentAt = p.sentAt, sentOrder = p.id, partOrder = index,
                    receivedAt = take and take.at, receivedOrder = take and take.seq, receiveOwner = take and take.owner,
                    stockBefore = take and take.stockBefore, sendStockBefore = index == 1 and part.sendStockBefore or nil }
            end
            for index, take in ipairs(part.takes) do emit(take.quantity, index, take) end
            local n = left(part)
            if n > 0 then emit(n, #part.takes + 1) end
        end
    end
    table.sort(result, function(a, b)
        if a.sentAt ~= b.sentAt then return a.sentAt < b.sentAt end
        return a.key < b.key
    end)
    return result
end

local function sameManifest(p, values)
    for k, part in pairs(p.items) do if (values[k] or 0) ~= left(part) then return false end end
    for k in pairs(values) do if not p.items[k] then return false end end
    return next(values) ~= nil
end

local function isParticipant(p, letter, owner, roster)
    if letter.returned then
        if p.from ~= owner or (p.target:lower() ~= letter.sender:lower() and
            (not resolve(p.target, roster) or resolve(p.target, roster) ~= resolve(letter.sender, roster))) then return false end
    elseif (p.confirmedTo or resolve(p.target, roster)) ~= owner or
        (p.senderName:lower() ~= letter.sender:lower() and resolve(letter.sender, roster) ~= p.from) then return false end
    -- A server-flagged return can acquire a localized subject prefix.
    if p.subjectKey ~= letter.subjectKey and not (letter.returned and p.subjectLength > 0
        and fingerprint(letter.subject:sub(-p.subjectLength)) == p.subjectKey) then return false end
    if p.sentAt > now() or now() - p.sentAt > (letter.returned and 61 or 31) * DAY then return false end
    -- Exclude a lookalike message that was already in the mailbox before sending.
    if not letter.returned and letter.ends and letter.ends < p.sentAt + 30 * DAY - SLOP then return false end
    return true
end

local function matchParcel(letter, candidates)
    local single, count, near, nearCount = nil, 0, nil, 0
    local matches = {}
    for _, p in ipairs(candidates) do
        if sameManifest(p, letter.totals) then
            single, count = p, count + 1
            matches[#matches + 1] = p
            if not letter.returned and letter.ends and math.abs(letter.ends - (p.sentAt + 30 * DAY)) <= SLOP then
                near, nearCount = p, nearCount + 1
            end
        end
    end
    if count == 1 then return single end
    if nearCount == 1 then return near end
    if count > 1 then
        table.sort(matches, function(a, b) return a.id < b.id end)
        local ids = {}
        for i, p in ipairs(matches) do ids[i] = tostring(p.id) end
        return nil, table.concat(ids, ","), matches
    end
end

local function sameLetter(a, b)
    return a.sender == b.sender and a.subject == b.subject and a.returned == b.returned and a.ends and b.ends
        and math.abs(a.ends - b.ends) <= SLOP
end

local function possibleContents(before, after, wanted)
    if not after then return true end
    for k, n in pairs(after) do if n > (before[k] or 0) then return false end end
    for k, n in pairs(before) do if n - (after[k] or 0) > (wanted[k] or 0) then return false end end
    return true
end

local function manifestKey(values)
    if not values then return end
    local fields = {}
    for k, n in pairs(values) do fields[#fields + 1] = k .. "=" .. n end
    table.sort(fields)
    return table.concat(fields, "|")
end

local function readInbox()
    local db, roster = mailbook()
    local owner, _, realm = ns.GetBankSellerIdentity()
    local result = {}
    if not db or not owner or not GetInboxNumItems or not GetInboxHeaderInfo then return result, false end
    local n, total = GetInboxNumItems()
    if type(public(n)) ~= "number" then return result, false end
    local complete = n == public(total)
    local pending = {}
    for _, p in pairs(db.parcels) do
        for _, part in pairs(p.items) do
            if left(part) > 0 then pending[#pending + 1] = p break end
        end
    end
    if #pending == 0 then return result, complete end
    for i = 1, n do
        local _, _, sender, subject, _, _, days, count, _, returned = GetInboxHeaderInfo(i)
        sender, subject, days = address(sender, realm), public(subject), public(days)
        if not sender or type(subject) ~= "string" then complete = false
        else
            local letter = { sender = sender, subject = subject, subjectKey = fingerprint(subject), returned = public(returned) and true or false,
                ends = type(days) == "number" and now() + days * DAY or nil }
            local candidates = {}
            for _, p in ipairs(pending) do
                if isParticipant(p, letter, owner, roster) then candidates[#candidates + 1] = p end
            end
            if #candidates > 0 then
                letter.slots, letter.totals = slots(GetInboxItem, GetInboxItemLink, i, ATTACHMENTS_MAX_RECEIVE or 16)
                if letter.totals and type(public(count)) == "number" and count > 0 and not next(letter.totals) then
                    letter.totals = nil
                elseif letter.totals then
                    letter.parcel, letter.groupKey, letter.members = matchParcel(letter, candidates)
                end
                letter.manifest = manifestKey(letter.totals)
                result[i] = letter
            end
        end
    end
    return result, complete
end

local function scanBags()
    local api = C_Container
    if not (api and api.GetContainerNumSlots and api.GetContainerItemInfo and api.GetContainerItemID) then return end
    local totals = {}
    local last = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag or NUM_BAG_SLOTS or 4
    for bag = 0, last do
        local size = public(api.GetContainerNumSlots(bag))
        if type(size) ~= "number" or size < 0 or size % 1 ~= 0 or (bag == 0 and size == 0) then return end
        for slot = 1, size do
            local info, id = api.GetContainerItemInfo(bag, slot), api.GetContainerItemID(bag, slot)
            if issecretvalue and (issecretvalue(info) or issecretvalue(id)) then return end
            if info and canaccesstable and not canaccesstable(info) then return end
            if info or id then
                if not info or not id then return end
                local key, count = variant(public(info.hyperlink), id), public(info.stackCount)
                if not key or type(count) ~= "number" or count <= 0 or count % 1 ~= 0 then return end
                totals[key] = (totals[key] or 0) + count
            end
        end
    end
    return totals
end

readBags = function()
    local ok, stock = pcall(scanBags)
    if ok then return stock end
end

-- Complete carried inventory at a point in time. A missing scan must never
-- imply an empty bag. Personal bank, equipped items and mail are separate.
ns.GetFarmCarriedStock = readBags

function ns.GetFarmCarriedStockForPost(location, key)
    if not key or not location or not location.IsBagAndSlot or not location:IsBagAndSlot() then return end
    local bag, slot = location:GetBagAndSlot()
    local info = public(C_Container.GetContainerItemInfo(bag, slot))
    if not info or (canaccesstable and not canaccesstable(info)) then return end
    local id = public(info.itemID) or public(C_Container.GetContainerItemID(bag, slot))
    if variant(public(info.hyperlink), id) ~= key then return end
    local stock = readBags()
    return stock and stock[key]
end

local function countGroup(letters, key)
    local n = 0
    for _, letter in pairs(letters) do if letter.groupKey == key then n = n + 1 end end
    return n
end

local function groupBags(group, bags, collected)
    if not bags then return false end
    for k, n in pairs(group.items) do
        if (bags[k] or 0) ~= group.before[k] + n * collected then return false end
    end
    return true
end

local function groupTake(letter, slot)
    local key = letter.groupKey
    if not (inboxComplete and key and bagCounts) then return end
    -- A group is resolved only for whole-letter collection of every original
    -- member in this session. No ordinal inbox index is ever saved as identity.
    if slot then
        for i in pairs(letter.slots) do if i ~= slot then groups[key] = nil return end end
    end
    local group = groups[key]
    if not group then
        if countGroup(inbox, key) ~= #letter.members then return end
        local before = {}
        for k in pairs(letter.totals) do before[k] = bagCounts[k] or 0 end
        group = { members = letter.members, items = letter.totals, before = before, collected = 0,
            owner = ns.GetBankSellerIdentity(), returned = letter.returned }
        groups[key] = group
    end
    if countGroup(inbox, key) ~= #group.members - group.collected or not groupBags(group, bagCounts, group.collected) then
        groups[key] = nil
        return
    end
    group.deadline = now() + 20
end

local function onTake(index, slot)
    local letter = inbox[index]
    if letter and letter.groupKey then groupTake(letter, slot) return end
    if not (letter and letter.parcel and letter.ends) then return end
    local picked = {}
    for i, item in pairs(letter.slots) do
        if not slot or i == slot then picked[item.itemString] = (picked[item.itemString] or 0) + item.quantity end
    end
    if not next(picked) then return end
    local request = requests[letter.parcel]
    if request and not sameLetter(request.letter, letter) then return end
    if not request then
        local neighbors = {}
        for i, other in pairs(inbox) do
            if i ~= index and sameLetter(letter, other) then
                if not other.manifest or letter.manifest == other.manifest then return end
                neighbors[other.manifest] = (neighbors[other.manifest] or 0) + 1
            end
        end
        requestSequence = requestSequence + 1
        request = { letter = letter, neighbors = neighbors, wanted = {}, seenSlots = {}, before = {}, taken = {},
            success = false, order = requestSequence }
        requests[letter.parcel] = request
    end
    request.deadline = now() + 20
    for i, item in pairs(letter.slots) do
        if (not slot or i == slot) and not request.seenSlots[i] then
            request.seenSlots[i] = true
            local k = item.itemString
            if not request.wanted[k] and bagCounts then request.before[k] = bagCounts[k] or 0 end
            for _, other in pairs(requests) do
                if other ~= request and other.wanted[k] then other.before[k], request.before[k] = nil, nil end
            end
            request.wanted[k] = (request.wanted[k] or 0) + item.quantity
        end
    end
end

local function settleGroups(current, complete, bags, owner)
    local changed = false
    for key, group in pairs(groups) do
        if not complete or owner ~= group.owner or (group.deadline and now() > group.deadline) then
            groups[key] = nil
        elseif group.deadline then
            local taken = group.collected + 1
            if countGroup(current, key) == #group.members - taken and groupBags(group, bags, taken) then
                group.collected, group.deadline = taken, nil
                if taken == #group.members then
                    -- Delayed attribution uses the last observed collection.
                    -- This excludes sales before the batch was corroborated.
                    for i, p in ipairs(group.members) do
                        if visit and not visit.seen[p.id] then
                            visit.seen[p.id], visit.matched = true, visit.matched + 1
                        end
                        if not group.returned then p.confirmedTo = owner end
                        for k, n in pairs(group.items) do
                            recordTake(p.items[k], n, owner, group.before[k] + n * (i - 1), group.returned)
                        end
                    end
                    changed, groups[key] = true, nil
                end
            end
        end
    end
    return changed
end

-- Same-subject TSM batches can share an expiry second. Account for the
-- other original envelopes before testing this one's remaining attachments.
local function afterPickup(req, current, complete)
    local seen, matching, count = {}, nil, 0
    for _, letter in pairs(current) do
        if sameLetter(req.letter, letter) then
            local key = letter.manifest
            if not key then return end
            if (seen[key] or 0) < (req.neighbors[key] or 0) then
                seen[key] = (seen[key] or 0) + 1
            elseif possibleContents(req.letter.totals, letter.totals, req.wanted) then
                matching, count = letter.totals, count + 1
            end
        end
    end
    for key, expected in pairs(req.neighbors) do if (seen[key] or 0) ~= expected then return end end
    if count == 1 then return matching end
    if count == 0 and complete then return {} end
end

local function refresh(success)
    if not open then return end
    local current, complete = readInbox()
    local owner = ns.GetBankSellerIdentity()
    local bags = (next(requests) or next(groups) or next(current)) and readBags() or nil
    local changed = settleGroups(current, complete, bags, owner)
    local ordered = {}
    for _, req in pairs(requests) do ordered[#ordered + 1] = req end
    table.sort(ordered, function(a, b) return a.order < b.order end)
    for _, req in ipairs(ordered) do
        local p = req.letter.parcel
        if success then req.success = true end
        -- Identity must survive index shifts. A missing letter can only be
        -- used after a complete inbox refresh and a matching pickup action.
        local after = afterPickup(req, current, complete)
        if now() > req.deadline then
            requests[p] = nil
        elseif after and owner then
            local done = true
            for k, wanted in pairs(req.wanted) do
                local already = req.taken[k] or 0
                local delta = math.min(wanted, (req.letter.totals[k] or 0) - (after[k] or 0))
                local baseline = req.before[k]
                local bagGain = bags and baseline and ((bags[k] or 0) - baseline)
                if delta > already and ((bagGain and bagGain >= delta) or (bagGain == nil and req.success)) then
                    local part = p.items[k]
                    local amount = math.min(left(part), delta - already)
                    if amount > 0 then
                        if not req.letter.returned then p.confirmedTo = owner end
                        recordTake(part, amount, owner, bagGain and bagGain == delta and baseline + already or nil, req.letter.returned)
                        changed = true
                    end
                    req.taken[k] = delta
                end
                if (req.taken[k] or 0) < wanted then done = false end
            end
            if done then requests[p] = nil end
        end
    end
    -- A partial claim changes the remaining manifest. Rebind before the next
    -- attachment click even when no additional MAIL_INBOX_UPDATE follows.
    if changed then current, complete = readInbox() end
    inbox, inboxComplete, bagCounts = current, complete, bags
    local sightingChanged = observeVisit(complete and current or {}, owner)
    if (changed or sightingChanged) and ns.OnFarmMailReviewChanged then ns.OnFarmMailReviewChanged() end
    if changed and ns.OnFarmBankMailChanged then ns.OnFarmBankMailChanged() end
end

local function hook(name, callback)
    if not hooks[name] and type(_G[name]) == "function" and hooksecurefunc then
        hooks[name] = pcall(hooksecurefunc, name, callback)
    end
end

local function install()
    hook("SendMail", onSend)
    hook("TakeInboxItem", onTake)
    hook("AutoLootMailItem", function(index) onTake(index) end)
    local function abandon(index)
        if inbox[index] and inbox[index].parcel then requests[inbox[index].parcel] = nil end
        if inbox[index] and inbox[index].groupKey then groups[inbox[index].groupKey] = nil end
    end
    hook("ReturnInboxItem", abandon)
    hook("DeleteInboxItem", abandon)
end

for _, event in ipairs({ "PLAYER_LOGIN", "MAIL_SHOW", "MAIL_CLOSED", "MAIL_SEND_SUCCESS", "MAIL_FAILED",
    "MAIL_INBOX_UPDATE", "MAIL_SUCCESS", "BAG_UPDATE_DELAYED" }) do frame:RegisterEvent(event) end
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then install()
    elseif event == "MAIL_SHOW" then
        if open then refresh() return end
        open = true
        visit, visibleParcels = {seen={}, matched=0, collected=0, returned=0, owner=ns.GetBankSellerIdentity()}, {}
        composeBaseline = readBags()
        install()
        refresh()
        if ns.OnFarmMailReviewChanged then ns.OnFarmMailReviewChanged() end
    elseif event == "MAIL_SEND_SUCCESS" then sent()
    elseif event == "MAIL_CLOSED" then
        composeBaseline = nil
        open, inbox, requests, groups, inboxComplete, bagCounts = false, {}, {}, {}, false, nil
        visibleParcels = {}
        if visit and not visit.closed then
            visit.closed = true
            local book = mailbook()
            if book and visit.owner then
                book.lastVisits = book.lastVisits or {}
                book.lastVisits[visit.owner] = {closed=true, matched=visit.matched, collected=visit.collected,
                    returned=visit.returned, at=now()}
            end
            if visit.collected + visit.returned + visit.matched > 0 or (ns.GetFarmMailLetters and #ns.GetFarmMailLetters(true)>0) then
                print(("Farm Watch · Mailbox visit · Letters matched: %d · Units collected: %d · Returned: %d"):format(
                    visit.matched, visit.collected, visit.returned))
            end
            if ns.OnFarmMailReviewChanged then ns.OnFarmMailReviewChanged() end
        end
    elseif event == "MAIL_FAILED" then
        outgoing, requests, groups = nil, {}, {}
    elseif event == "MAIL_SUCCESS" then refresh(true)
    elseif event == "MAIL_INBOX_UPDATE" or (event == "BAG_UPDATE_DELAYED" and (next(inbox) or next(requests) or next(groups))) then
        refresh()
    end
end)
