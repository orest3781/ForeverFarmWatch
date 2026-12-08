local _, ns = ...

local painted, pending, busy = {}, {}, {}
local colors = { ["Try AH"] = "|cff88daad", Vendor = "|cffffcf79", ["Check AH"] = "|cffa7cbff", Keep = "|cffc9bbef" }
local function public(v)
    if issecretvalue and issecretvalue(v) then return nil end
    if type(v) == "table" and canaccesstable and not canaccesstable(v) then return nil end
    return v
end

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return public(a), public(b) end
end

local function itemID(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local function displayed(tip, data)
    local id = data and public(data.id)
    local link = data and public(data.hyperlink)
    if not itemID(link) then
        local _, shown = call(tip.GetItem, tip)
        link = shown
    end
    local linkID = itemID(link)
    -- A recipe tooltip can return the crafted item from GetItem().
    if type(id) == "number" and id ~= linkID then return id, id end
    return link, linkID
end

local function inspectLine(ctx, text)
    if not text then return end
    if text == ITEM_SOULBOUND then
        ctx.bound = true
    elseif text == ITEM_ACCOUNTBOUND or text == ITEM_BNETACCOUNTBOUND
        or text == ITEM_BIND_TO_ACCOUNT or text == ITEM_BIND_TO_BNETACCOUNT
        or text == ITEM_BIND_TO_ACCOUNT_UNTIL_EQUIP or text == ITEM_ACCOUNTBOUND_UNTIL_EQUIP then
        ctx.bound, ctx.accountBound = true, true
    elseif text == ITEM_CONJURED then
        ctx.conjured = true
    elseif text == ITEM_BIND_QUEST or text == ITEM_STARTS_QUEST then
        ctx.quest = true
    end
end

local function bagContext(ctx, id, bag, slot, location)
    if type(bag) ~= "number" or type(slot) ~= "number" or slot < 1 then return end
    local row = call(C_Container and C_Container.GetContainerItemInfo, bag, slot)
    local found = row and (public(row.itemID) or itemID(public(row.hyperlink)))
    if not found then
        found = itemID(call(C_Container and C_Container.GetContainerItemLink or GetContainerItemLink, bag, slot))
    end
    if found ~= id then return false end
    ctx.bag, ctx.slot = bag, slot
    if row then
        ctx.bound, ctx.noValue = public(row.isBound), public(row.hasNoValue)
        ctx.stackCount = public(row.stackCount)
    end
    ctx.location = location or call(ItemLocation and ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
    if ctx.location and ctx.bound == nil then ctx.bound = call(C_Item and C_Item.IsBound, ctx.location) end
    local quest = call(C_Container and C_Container.GetContainerItemQuestInfo, bag, slot)
    if quest then
        ctx.quest = public(quest.isQuestItem) == true or (public(quest.questID) or 0) > 0
    elseif GetContainerItemQuestInfo then
        local isQuest, questID = call(GetContainerItemQuestInfo, bag, slot)
        ctx.quest = isQuest == true or (tonumber(questID) or 0) > 0
    end
    local hp, maxHP = call(C_Container and C_Container.GetContainerItemDurability or GetContainerItemDurability, bag, slot)
    ctx.damaged = type(hp) == "number" and type(maxHP) == "number" and hp < maxHP
    if ctx.location and not ctx.bound and not ctx.quest then
        ctx.auctionable = call(C_AuctionHouse and C_AuctionHouse.IsSellItemValid, ctx.location, false)
    end
    return true
end

-- The selling list and item tooltip must agree about the actual copy in this slot.
ns.ReadFarmBagSaleContext = bagContext

local function context(tip, data, id)
    local ctx = {}
    local info = public(tip.processingInfo) or public(tip.info) or call(tip.GetPrimaryTooltipInfo, tip)
    local getter, args = info and public(info.getterName), info and public(info.getterArgs)
    if getter == "GetBagItem" and args then
        if bagContext(ctx, id, public(args[1]), public(args[2])) == false then return end
    elseif getter == "GetInventoryItem" and args and public(args[1]) == "player" then
        -- Inventory getters also address bank slots above the equipped range.
        local slot = public(args[2])
        ctx.equipped = type(slot) == "number" and slot >= 1 and slot <= (INVSLOT_BAG4 or 23)
    elseif data and (not getter or getter == "GetItemByGUID") then
        local guid = public(data.guid)
        local location = guid and call(C_Item and C_Item.GetItemLocation, guid)
        if location and call(location.IsBagAndSlot, location) then
            local bag, slot = call(location.GetBagAndSlot, location)
            if bagContext(ctx, id, bag, slot, location) == false then return end
        elseif location and call(location.IsEquipmentSlot, location) then
            local slot = call(location.GetEquipmentSlot, location)
            ctx.equipped = type(slot) == "number" and slot >= 1 and slot <= (INVSLOT_BAG4 or 23)
        end
    elseif not data and tip == GameTooltip then
        local owner = call(tip.GetOwner, tip)
        if owner and owner.GetBagID and owner.GetID then
            if bagContext(ctx, id, call(owner.GetBagID, owner), call(owner.GetID, owner)) == false then return end
        end
    end
    if data and public(data.lines) then
        local sellLine = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.SellPrice
        for _, entry in ipairs(data.lines) do
            local line = public(entry)
            if line then
                inspectLine(ctx, public(line.leftText))
                if sellLine and public(line.type) == sellLine and ctx.stackCount == 1 then
                    local price, ceiling = public(line.price), public(line.maxPrice)
                    if type(price) == "number" and price >= 0 and (not ceiling or ceiling == 0) then
                        ctx.vendorCopper = price
                    end
                end
            end
        end
    else
        local name, count = call(tip.GetName, tip), call(tip.NumLines, tip)
        if name and count then
            for i = 2, math.min(12, count) do
                local line = _G[name .. "TextLeft" .. i]
                if line then inspectLine(ctx, call(line.GetText, line)) end
            end
        end
    end
    return ctx
end

local decorate
local function waitForItem(tip, id)
    if pending[tip] == id or not Item or not Item.CreateFromItemID then return end
    if call(C_Item and C_Item.IsItemDataCachedByID, id) == true then return end
    local item = call(Item.CreateFromItemID, Item, id)
    if not item or not item.ContinueOnItemLoad then return end
    pending[tip] = id
    item:ContinueOnItemLoad(function()
        if pending[tip] ~= id then return end
        pending[tip] = nil
        if not call(tip.IsShown, tip) or call(tip.IsForbidden, tip) then return end
        local data = call(tip.GetPrimaryTooltipData, tip)
        local _, currentID = displayed(tip, data)
        if currentID ~= id then return end
        if tip.RefreshData then tip:RefreshData() else decorate(tip, data) end
    end)
end

local function append(tip, data)
    local info = public(tip.processingInfo)
    if info and public(info.excludeLines) then return end
    local primary = data and call(tip.GetPrimaryTooltipData, tip)
    if primary and primary ~= data then return end
    local key, id = displayed(tip, data)
    if not id then return end
    local last = painted[tip]
    if last and last.key == key then
        local name = call(tip.GetName, tip)
        local line = last.index and name and _G[name .. "TextLeft" .. last.index]
        if line and call(line.GetText, line) == last.text then return end
        if not line and last.index and (call(tip.NumLines, tip) or 0) >= last.index then return end
    end
    local ctx = context(tip, data, id)
    if not ctx then return end
    local verdict, detail = ns.GetItemSaleAdvice(key, ctx)
    local suffix = ""
    local bagIDs = Enum and Enum.BagIndex or {}
    if ns.PinnedReagent and ctx.bag and (ctx.bag >= 0 and ctx.bag <= 4 or ctx.bag == bagIDs.ReagentBag or ctx.bag == bagIDs.Keyring) then
        local craft, need, have = ns.PinnedReagent(id)
        if ns.DarkmoonReserved then
            local prize, forPrize, carried=ns.DarkmoonReserved(id)
            if prize and carried then
                craft=craft and (craft.." + "..prize) or prize
                need,have=(need or 0)+(forPrize or carried),carried
            end
        end
        if craft then
            if have <= need then
                verdict, detail = "Keep", ("%s · %d / %d in bags"):format(craft, have, need)
            else
                local reserve = ("Keep %d for %s · %d spare in bags"):format(need, craft, have - need)
                if verdict then
                    detail = reserve .. (detail and detail ~= "" and ("\n" .. detail) or "")
                    if verdict ~= "Keep" then suffix = " (spare)" end
                else
                    verdict, detail = "Keep", reserve
                end
            end
        end
    end
    if not verdict then waitForItem(tip, id); return end
    pending[tip] = nil
    local text = "Farm Watch  " .. (colors[verdict] or "|cffffdc96") .. verdict .. suffix .. "|r"
    if detail and detail ~= "" then text = text .. "  ·  " .. detail end
    tip:AddLine(text, 0.82, 0.82, 0.76, true)
    painted[tip] = { key = key, index = call(tip.NumLines, tip), text = text }
end

decorate = function(tip, data)
    if not tip or (tip ~= GameTooltip and tip ~= ItemRefTooltip) or busy[tip] then return end
    if call(tip.IsForbidden, tip) or (issecretvalue and issecretvalue(data)) then return end
    if data and not public(data) then return end
    -- The native auctionability query can itself populate a tooltip.
    busy[tip] = true
    local ok, err = pcall(append, tip, data)
    busy[tip] = nil
    if not ok then geterrorhandler()(err) end
end

local modern = TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
    and Enum.TooltipDataType.Item ~= nil
local function hook(tip, event, fn)
    if tip and tip.HookScript and (not tip.HasScript or tip:HasScript(event)) then tip:HookScript(event, fn) end
end
local function install(tip)
    hook(tip, "OnTooltipCleared", function(self) painted[self], pending[self] = nil, nil end)
    if not modern then hook(tip, "OnTooltipSetItem", decorate) end
end
install(GameTooltip)
install(ItemRefTooltip)
if modern then TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, decorate) end
