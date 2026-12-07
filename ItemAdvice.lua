local addonName, ns = ...

local function amount(value)
    if type(value) == "number" and value >= 0 and value < math.huge then return value end
end

local function safeCall(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end

local function restricted(facts)
    if facts.equipped then return "Keep", "Currently equipped" end
    if facts.quest then return "Keep", "Quest item" end
    if facts.accountBound then return "Keep", "Account-bound item" end
    if facts.damaged then return "Keep", "Repair before comparing sale options" end
    if facts.bound or facts.conjured then
        local reason = facts.conjured and "Conjured" or "Soulbound"
        if amount(facts.vendorCopper) and facts.vendorCopper > 0 then
            return "Vendor", reason .. " · " .. ns.FormatMoney(facts.vendorCopper) .. " each if unwanted"
        end
        return "Keep", reason .. " · cannot auction"
    end
    if facts.auctionable == false then return "Keep", "This copy cannot currently be auctioned" end
end

-- Post one unit once, then vendor it if it expires. The AH returns the deposit on a sale.
function ns.DecideItemSale(facts, estimate, depositCopper)
    local action, reason = restricted(facts)
    if action then return action, reason end
    local vendor = amount(facts.vendorCopper)
    if not vendor then return "Check AH", "Vendor price unavailable" end
    local text = "Vendor " .. ns.FormatMoney(vendor)
    local net = estimate and amount(estimate.unitPrice)
    local rate = estimate and amount(estimate.saleRate)
    if rate and rate > 1 then rate = nil end
    if net then net = math.floor(net) end
    if vendor > 0 and rate == 0 then return "Vendor", text .. " each · 0% recorded sale rate" end
    if not net then
        if facts.quality == 0 and facts.equippable == false and vendor > 0 and rate == nil then
            return "Vendor", text .. " each · ordinary gray, no AH quote"
        end
        return "Check AH", text .. " each · AH price unknown"
    end
    local ahLabel = estimate.priceBasis == "Regional transaction proxy" and "regional AH ~" or "AH ~"
    text = text .. " · " .. ahLabel .. ns.FormatMoney(net) .. " each"
    if net <= vendor and vendor > 0 then return "Vendor", text end
    if not rate then return "Check AH", text .. " · sale chance unknown" end
    if rate == 0 then return "Check AH", text .. " · no recorded demand" end

    -- TSM rates are read to three decimals. Integer weights keep break-even ties stable.
    local weight = math.floor(rate * 1000 + 0.5)
    local rateLabel = estimate.rateBasis == "Personal posting history" and "your sale rate" or "sale rate"
    local percent = ("%g%% %s"):format(weight / 10, rateLabel)
    text = text .. " · " .. percent
    if amount(depositCopper) then
        local gain = weight * (net - vendor) - (1000 - weight) * depositCopper
        text = text .. " · " .. (facts.durationHours or 24) .. "h deposit " .. ns.FormatMoney(depositCopper)
        if facts.exampleDuration then text = text .. " (example)" end
        if gain > 0 then return "Try AH", text end
        return vendor > 0 and "Vendor" or "Check AH", text
    end
    -- No fee quote away from some auction houses. Screen on proceeds from a
    -- successful listing alone and expose the missing cost beside the recommendation.
    text = text .. " · before deposit"
    if weight * net > 1000 * vendor then return "Try AH", text end
    return "Check AH", text
end

local durationHours = {2, 8, 24}

-- TSM exposes active profile and exact item group using its public API. Its
-- saved profile supplies operation settings. A group may inherit from its parent.
local function groupDuration(id, link)
    local api = TSM_API
    if not (api and api.GetGroupPathByItem and type(TradeSkillMasterDB) == "table") then return end
    local profile = safeCall(api.GetActiveProfile)
    if type(profile) ~= "string" then return end
    local prefix = "p@" .. profile .. "@userData@"
    local groups = TradeSkillMasterDB[prefix .. "groups"]
    local operations = TradeSkillMasterDB[prefix .. "operations"]
    operations = operations and operations.Auctioning
    if type(groups) ~= "table" or type(operations) ~= "table" then return end
    local key = link and safeCall(api.ToItemString, link) or "i:" .. id
    local path = safeCall(api.GetGroupPathByItem, key) or ""
    while type(path) == "string" do
        local group = groups[path]
        local assigned = group and group.Auctioning
        if assigned and (assigned.override or path == "") then
            local chosen
            for _, name in ipairs(assigned) do
                local op = operations[name]
                if not op then return end
                local linked = op.relationships and op.relationships.duration
                local setting = linked and operations[linked] or op
                local duration = setting and setting.duration
                if not durationHours[duration] or (chosen and chosen ~= duration) then return end
                chosen = duration
            end
            return chosen
        end
        if path == "" then break end
        path = path:match("^(.*)`[^`]+$") or ""
    end
end

local function unitDeposit(itemID, location, duration)
    local ah = C_AuctionHouse
    local types = Enum and Enum.ItemCommodityStatus
    if not (location and ah and types) then return end
    local status = safeCall(ah.GetItemCommodityStatus, location)
    if status == nil then return end
    if status == types.Commodity then return amount(safeCall(ah.CalculateCommodityDeposit, itemID, duration, 1)) end
    if status == types.Item then return amount(safeCall(ah.CalculateItemDeposit, location, duration, 1)) end
end

local quotes, resetAt = {}, 0
local function auctionQuote(id, link)
    -- Only market evidence is shared across hovers. Binding, vendor value and fees
    -- belong to the exact copy and are checked each time the tooltip is populated.
    local now = GetTime and GetTime()
    if now and now >= resetAt then quotes, resetAt = {}, now + 5 end
    local key = link or id
    if now and quotes[key] then return quotes[key] end
    local exact = link and safeCall(TSM_API and TSM_API.ToItemString, link)
    local source = ns.GetFarmSaleSources(id, nil, exact)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    local fallback
    if not source.ask and api then
        if link then fallback = safeCall(api.GetAuctionPriceByItemLink, addonName, link)
        else fallback = safeCall(api.GetAuctionPriceByItemID, addonName, id) end
        if not amount(fallback) or fallback == 0 then fallback = nil end
    end
    if fallback then source.ask, source.askSource = fallback, "Auctionator" end
    local quote = ns.GetFarmAuctionUnitQuote(source)
    if now then quotes[key] = quote end
    return quote
end

function ns.GetItemSaleAdvice(linkOrID, context)
    if issecretvalue and issecretvalue(linkOrID) then return end
    local id = type(linkOrID) == "string" and tonumber(linkOrID:match("item:(%d+)")) or linkOrID
    if not amount(id) or id < 1 or id > 4294967295 or id % 1 ~= 0 then return end
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    if not info then return end
    local ok, name, link, quality, _, _, _, _, _, equip, _, sell, _, _, bind = pcall(info, linkOrID)
    if not ok or (issecretvalue and issecretvalue(name)) or not name then return end
    if issecretvalue and (issecretvalue(quality) or issecretvalue(equip) or issecretvalue(sell)
            or issecretvalue(bind) or issecretvalue(link)) then return end
    local copy = context or {}
    local facts = {
        quality = quality, equippable = equip ~= nil and equip ~= "",
        vendorCopper = copy.noValue and 0 or (copy.vendorCopper or sell),
        equipped = copy.equipped, damaged = copy.damaged, conjured = copy.conjured,
        quest = copy.quest or bind == 4, bound = copy.bound or bind == 1,
        accountBound = copy.accountBound or (type(bind) == "number" and bind > 4) or quality == 7,
        auctionable = copy.auctionable,
    }
    local action, reason = restricted(facts)
    if action then return action, reason end
    local preciseLink = type(linkOrID) == "string" and linkOrID or link
    local duration = copy.location and groupDuration(id, preciseLink)
    facts.durationHours, facts.exampleDuration = durationHours[duration or 3], duration == nil
    local quote = auctionQuote(id, preciseLink)
    local verdict, detail = ns.DecideItemSale(facts, quote, unitDeposit(id, copy.location, duration or 3))
    return verdict, detail, quote
end
