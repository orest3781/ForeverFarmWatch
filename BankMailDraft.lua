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

function ns.PlanBankDraft(minimum)
    local pin = ns.GetCharacterSettings().craftPin
    local reserve = {}
    if pin then
        local craft = ns.GetProfessionCraftPlan(pin.profession or "Tailoring", pin.spellID)
        if not craft then return {}, "Open your profession window to check the materials reserved for " .. pin.name .. "." end
        reserve = craft.bagReserve
    end
    local history = ns.ReadFarmSellHistory(GetServerTime())
    local stacks, queue = {}, {}
    local ranked, pending = ns.GetFarmSellRanking("bags", history, {}, stacks)
    for _, row in ipairs(ranked) do
        if row.group == 1 and row.rate >= minimum / 100 then
            local items = stacks[row.itemID] or {}
            table.sort(items, largerStack)
            local prize, forPrize
            if ns.DarkmoonReserved then prize, forPrize=ns.DarkmoonReserved(row.itemID) end
            local spare = -(reserve[row.itemID] or 0) - (forPrize or (prize and math.huge) or 0)
            for _, item in ipairs(items) do spare = spare + item.count end
            for _, item in ipairs(items) do
                if item.count <= spare then
                    spare = spare - item.count
                    queue[#queue+1] = item
                    if #queue == (ATTACHMENTS_MAX_SEND or 12) then return queue end
                end
            end
        end
    end
    return queue, nil, next(pending) ~= nil
end
