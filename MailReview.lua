local _, ns = ...

local function newest(a, b)
    if a.at ~= b.at then return a.at > b.at end
    return a.id > b.id
end

-- A parcel keeps its send identity when one stack is collected in several clicks.
-- Only pickup records move units between characters. Sightings are descriptive.
function ns.GetFarmMailLetters(attention)
    local account, owner = ns.GetFarmBankAccount()
    local rows, letters = {}, {}
    if not account or not account.mail then return rows end
    for _, m in ipairs(ns.GetBankMailTransfers()) do
        local p = account.mail.parcels[m.sentOrder]
        local from, to = account.characters[m.from], account.characters[m.to]
        local recipient = p and p.seenReturned and p.lastSeenBy or m.to
        if p and from and to and (not attention or recipient == owner) then
            local row = letters[p.id]
            if not row then
                row = {id=p.id, at=p.sentAt, sender=from.name, recipient=to.name, to=m.to,
                    lastSeenAt=p.lastSeenAt, seenReturned=p.seenReturned, visible=ns.IsFarmLetterVisible(p.id),
                    units=0, collected=0, returned=0, remaining=0, items={}, byKey={}}
                letters[p.id] = row
            end
            local item = row.byKey[m.itemString]
            if not item then
                item = {name=m.name or ("Item %d"):format(m.itemID), itemID=m.itemID, key=m.itemString,
                    units=0, collected=0, returned=0, remaining=0, transfers={}}
                row.byKey[m.itemString] = item
                row.items[#row.items+1] = item
            end
            item.transfers[#item.transfers+1] = m
            local state = not m.receivedAt and "remaining" or m.receiveOwner == m.from and "returned" or "collected"
            row[state], item[state] = row[state] + m.quantity, item[state] + m.quantity
            if m.receivedAt then
                row.lastPickup = math.max(row.lastPickup or 0, m.receivedAt)
                item.lastPickup = math.max(item.lastPickup or 0, m.receivedAt)
            end
            row.units, item.units = row.units+m.quantity, item.units+m.quantity
        end
    end
    for _, row in pairs(letters) do
        if not attention or row.remaining > 0 then
            table.sort(row.items, function(a,b)
                if a.name ~= b.name then return a.name < b.name end
                return a.key < b.key
            end)
            if row.remaining > 0 then
                row.status = row.visible and (row.seenReturned and "Return in inbox" or "Seen in inbox")
                    or "Pickup unverified"
            elseif row.returned == row.units then row.status = "Returned"
            elseif row.returned > 0 then row.status = "Collected / returned"
            else row.status = "Collected" end
            rows[#rows+1] = row
        end
    end
    table.sort(rows, newest)
    return rows
end

-- Reuse the settlement replay of the actual attachment variant and send-time inventory.
-- A receipt link requires the entire attachment to trace to one farm run.
function ns.GetFarmAttachmentReceipt(item, settlement, account)
    local units, source = 0, nil
    for _, m in ipairs(item.transfers) do
        for _, allocation in ipairs((settlement.mailSources or {})[m.key] or {}) do
            if allocation.uncertain or (source and source ~= allocation.run) then return nil, "Source uncertain" end
            source, units = allocation.run, units + allocation.count
        end
    end
    if not source then return nil, "No matched run" end
    if units ~= item.units then return nil, "Source uncertain" end
    local char = account.characters[source.owner]
    for _, report in ipairs(char and char.runs or {}) do
        if report.runID == source.runID then
            local sourceItem
            for _, row in ipairs(source.items) do if row.itemID == item.itemID then sourceItem = row break end end
            return report, "Open run payout", source.owner, sourceItem
        end
    end
    return nil, "Run unavailable"
end

local history, historyAt
function ns.GetFarmMailShortcut()
    local options = ns.GetBankDraftOptions()
    if options.self or not options.name then
        local n = #ns.GetFarmMailLetters(true)
        if options.self or n > 0 then
            return n == 1 and "1 letter needs review" or ("%d letters need review"):format(n), "attention"
        end
    end
    if not options.name then return "Choose a bank recipient", "draft" end
    if InCombatLockdown() then return "Check outgoing mail after combat", "draft" end
    local prepared = ns.GetPreparedFarmMailPreview and ns.GetPreparedFarmMailPreview()
    if prepared then return ("Letter prepared for %s"):format(prepared.to), "draft" end
    -- The card can refresh on every loot. Only the bag stacks need a fresh read.
    local t = GetServerTime()
    if not historyAt or t-historyAt >= 60 then history, historyAt = ns.ReadFarmSellHistory(t), t end
    local queue, why, pending, _, waiting = ns.PlanBankDraft(options.minimum,false,history)
    if why or (#queue == 0 and pending) then return "Review draft · data pending", "draft", waiting end
    return ("%d %s ready for %s"):format(#queue,#queue == 1 and "stack" or "stacks",options.name), "draft", waiting
end
