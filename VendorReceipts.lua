local _, ns = ...

-- TSM records the real vendor income, but its CSV has no originating bag or
-- slot. Corroborate a simple sale with one variant leaving the bags and the
-- exact sale proceeds arriving in the wallet during the same merchant visit.
local frame = CreateFrame("Frame")
local visit

local function whole(n)
    return type(n) == "number" and n >= 0 and n < math.huge and n % 1 == 0
end

local function snapshot()
    local bags = ns.GetFarmCarriedStock and ns.GetFarmCarriedStock()
    local money = GetMoney and GetMoney()
    if issecretvalue and issecretvalue(money) then return end
    if bags and whole(money) then return { bags = bags, money = money } end
end

local function singleDecrease(before, after)
    local item, quantity
    for key, count in pairs(before) do
        local change = count - (after[key] or 0)
        if change ~= 0 then
            if change < 0 or item then return end
            item, quantity = key, change
        end
    end
    for key in pairs(after) do if before[key] == nil then return end end
    return item, quantity
end

local function inspect(session)
    if session ~= visit then return end
    session.scheduled = nil
    local after = snapshot()
    local before = session.before
    session.before = after
    if not before or not after or after.money <= before.money then return end
    local item, quantity = singleDecrease(before.bags, after.bags)
    if not item then return end
    local seller = ns.GetCurrentFarmSellerArchive and ns.GetCurrentFarmSellerArchive()
    if not seller then return end
    seller.vendorWitnesses = seller.vendorWitnesses or {}
    local receipts = seller.vendorWitnesses
    receipts[#receipts + 1] = { at = GetServerTime(), itemString = item, quantity = quantity,
        copper = after.money - before.money, stockBefore = before.bags[item] }
    if ns.OnFarmPostingCostsChanged then ns.OnFarmPostingCostsChanged() end
end

frame:RegisterEvent("MERCHANT_SHOW")
frame:RegisterEvent("MERCHANT_CLOSED")
frame:RegisterEvent("BAG_UPDATE_DELAYED")
frame:RegisterEvent("PLAYER_MONEY")
frame:SetScript("OnEvent", function(_, event)
    if event == "MERCHANT_SHOW" then
        visit = { before = snapshot() }
    elseif event == "MERCHANT_CLOSED" then
        if visit then inspect(visit) end
        visit = nil
    elseif visit and not visit.scheduled then
        local session = visit
        session.scheduled = true
        -- WoW delivers the bag and wallet notifications independently. If two
        -- sales are batched before both observations they stay provisional.
        if C_Timer and C_Timer.After then C_Timer.After(0.3, function() inspect(session) end)
        else inspect(session) end
    end
end)

function ns.MatchFarmVendorReceipts(events, costs, witnesses)
    if not witnesses or #witnesses == 0 then return end
    local byTime, candidates, uses = {}, {}, {}
    for _, w in ipairs(witnesses) do
        if whole(w.at) and whole(w.quantity) and w.quantity > 0 and whole(w.stockBefore)
            and w.stockBefore >= w.quantity and whole(w.copper) and w.copper > 0 and type(w.itemString) == "string" then
            byTime[w.at] = byTime[w.at] or {}
            table.insert(byTime[w.at], w)
        end
    end
    for _, e in ipairs(events) do
        if e.kind == "vendor" and whole(e.time) and whole(e.quantity) and e.quantity > 0 and whole(e.netCopper) then
            local count, only = 0
            for at = e.time - 2, e.time + 2 do
                for _, w in ipairs(byTime[at] or {}) do
                    if w.itemString == e.itemString and w.quantity == e.quantity and w.copper == e.netCopper then
                        count, only = count + 1, w
                        uses[w] = (uses[w] or 0) + 1
                    end
                end
            end
            if count == 1 and e.stackSize == e.quantity then candidates[e] = only end
        end
    end
    for e, w in pairs(candidates) do
        if uses[w] == 1 then
            costs[e] = { vendorAt = math.min(e.time, w.at), stockBefore = w.stockBefore, match = "merchant stock and wallet" }
        end
    end
end
