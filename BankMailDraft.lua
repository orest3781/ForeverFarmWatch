local _, ns = ...
local thresholds = {50, 75, 90}

-- Use an unambiguous destination from the active TSM profile. Only names on
-- this region / ruleset / faction's own-character roster can become recipients.
local function tsmRecipient(roster)
    if not (TSM_API and TSM_API.GetActiveProfile and TradeSkillMasterDB) then return end
    local ok, profile = pcall(TSM_API.GetActiveProfile)
    if not ok or type(profile) ~= "string" then return end
    local ops = TradeSkillMasterDB["p@" .. profile .. "@userData@operations"]
    local mailing = ops and ops.Mailing or {}
    local name
    for _, op in pairs(mailing) do
        local linked = op.relationships and op.relationships.target
        if linked and not mailing[linked] then return end
        local source = linked and mailing[linked] or op
        local target = source and source.target
        if type(target) == "string" and target ~= "" then
            target = target:lower()
            if name and name ~= target then return end
            name = target
        end
    end
    if name then
        for key, char in pairs(roster) do
            if char.name and char.name:lower() == name then return key end
        end
    end
end

function ns.GetBankDraftOptions()
    local account, me = ns.GetFarmBankAccount()
    local roster = account and account.characters or {}
    local explicit = account and account.draftRecipient
    local key = explicit or tsmRecipient(roster)
    return {enabled=account ~= nil and account.autoBankDraft ~= false, minimum=account and account.draftMinimum or 75,
        name=roster[key] and roster[key].name, fromTSM=not explicit, self=me ~= nil and key == me}
end

function ns.ChangeBankDraftOption(which)
    local account = ns.GetFarmBankAccount()
    if not account then return end
    if which == "enabled" then
        account.autoBankDraft = account.autoBankDraft == false
    elseif which == "minimum" then
        local current = account.draftMinimum or 75
        for i, value in ipairs(thresholds) do
            if value == current then account.draftMinimum = thresholds[i % #thresholds + 1]; break end
        end
    elseif which == "bank" then
        local keys = {}
        for key in pairs(account.characters) do keys[#keys+1] = key end
        table.sort(keys)
        local nextKey = keys[1]
        for i, key in ipairs(keys) do
            if key == account.draftRecipient then nextKey = keys[i+1]; break end
        end
        account.draftRecipient = nextKey
    end
end

local function largerStack(a, b)
    if a.count ~= b.count then return a.count > b.count end
    if a.bag ~= b.bag then return a.bag < b.bag end
    return a.slot < b.slot
end

function ns.PlanBankDraft(minimum, explain, history)
    local pin = ns.GetCharacterSettings().craftPin
    local reserve = {}
    if pin then
        local craft = ns.GetProfessionCraftPlan(pin.profession or "Tailoring", pin.spellID)
        if not craft then return {}, "Open your profession window to check the materials reserved for " .. pin.name .. "." end
        reserve = craft.bagReserve
    end
    history = history or ns.ReadFarmSellHistory(GetServerTime())
    local stacks, queue = {}, {}
    local review = explain and {} or nil
    local ranked, pending = ns.GetFarmSellRanking("bags", history, {}, stacks, review)
    local limit = ATTACHMENTS_MAX_SEND or 12
    for _, row in ipairs(ranked) do
        local eligible = row.group == 1 and row.rate >= minimum / 100
        if eligible or review then
            local items = stacks[row.itemID] or {}
            table.sort(items, largerStack)
            local prize, forPrize
            if ns.DarkmoonReserved then prize, forPrize=ns.DarkmoonReserved(row.itemID) end
            local spare = -(reserve[row.itemID] or 0) - (forPrize or (prize and math.huge) or 0)
            for _, item in ipairs(items) do spare = spare + item.count end
            for _, item in ipairs(items) do
                local action, reason = "Keep", nil
                if item.count > spare and ((reserve[row.itemID] or 0) > 0 or prize) then
                    local craftName = (reserve[row.itemID] or 0) > 0 and pin and pin.name
                    reason = "Reserved for " .. (craftName and prize and (craftName .. " + " .. prize) or craftName or prize)
                elseif not eligible then
                    reason = row.group == 1 and ("Below %d%%"):format(minimum) or row.basis
                elseif #queue == limit then
                    action, reason = "Next letter", "Letter full"
                    spare = spare - item.count
                else
                    spare = spare - item.count
                    queue[#queue+1] = item
                    action, reason = "Send", "Meets minimum"
                    if not review and #queue == limit then return queue end
                end
                if review then
                    review[#review+1] = {itemID=row.itemID, name=row.name, count=item.count, action=action,
                        reason=reason, rate=row.rate, basis=row.basis}
                end
            end
        end
    end
    if review then
        local order = {Send=1, ["Next letter"]=2, Keep=3}
        table.sort(review, function(a,b)
            local x,y = order[a.action or "Keep"],order[b.action or "Keep"]
            if x ~= y then return x < y end
            if a.rate ~= b.rate then return (a.rate or -1) > (b.rate or -1) end
            local an,bn = a.name or "", b.name or ""
            if an ~= bn then return an < bn end
            if a.reason ~= b.reason then return (a.reason or "") < (b.reason or "") end
            return (a.count or 0) > (b.count or 0)
        end)
    end
    return queue, nil, #queue < limit and next(pending) ~= nil, review, pending
end
