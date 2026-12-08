local _, ns = ...

-- Forever currency 515, faction 909. Quest requirements from the Forever
-- quest records 7899–7903, 8222–8223, 7930–7936, 7940 and 7981.
-- https://www.wowhead.com/forever/guide/darkmoon-faire-event-overview-guide
ns.DarkmoonPrizes = {
    {id=7931, itemID=19298, name="Minor Darkmoon Prize", cost=5, level=15},
    {id=7932, itemID=19297, name="Lesser Darkmoon Prize", cost=12, level=30},
    {id=7933, itemID=19296, name="Greater Darkmoon Prize", cost=40, level=45},
    {id=7934, itemID=19291, name="Darkmoon Storage Box", cost=50, level=6},
    {id=7930, itemID=19295, name="Darkmoon Flower", cost=5, level=6},
    {id=7935, itemID=19292, name="Last Month's Mutton", cost=10, level=25},
    {id=7936, itemID=19293, name="Last Year's Mutton", cost=50, level=45},
    {id=7981, itemID=19491, name="Amulet of the Darkmoon", cost=1200, level=55},
    {id=7940, itemID=19426, name="Orb of the Darkmoon", cost=1200, level=55},
}

-- The high-tier follow-ups pay tickets even after reputation gains end.
ns.DarkmoonHunts = {
    {itemID=5134, name="Small Furry Paw", batch=5, tickets=1, level=1, cutoff=500},
    {itemID=11407, name="Torn Bear Pelt", batch=5, tickets=4, level=10, cutoff=1100},
    {itemID=4582, name="Soft Bushy Tail", batch=5, tickets=8, level=20, cutoff=1700},
    {itemID=5117, name="Vibrant Plume", batch=5, tickets=12, level=30, cutoff=2500},
    {itemID=19933, name="Glowing Scorpid Blood", batch=10, tickets=20, level=40},
    {itemID=11404, name="Evil Bat Eye", batch=10, tickets=20, level=40},
    {itemID=2838, name="Heavy Stone", batch=21, tickets=4, level=10, cutoff=1100,
        craft={itemID=3486, name="Heavy Grinding Stone", perItem=3, npc="Kerri", skill="Blacksmithing 100"}},
}

local function number(value)
    if not (issecretvalue and issecretvalue(value)) and type(value)=="number" then return value end
end

local function balance()
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        local info=C_CurrencyInfo.GetCurrencyInfo(515)
        if info and not (issecretvalue and issecretvalue(info)) then return number(info.quantity) end
    end
    if GetCurrencyInfo then
        local _, amount=GetCurrencyInfo(515)
        return number(amount)
    end
end

local function standing()
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local info=C_Reputation.GetFactionDataByID(909)
        if info and not (issecretvalue and issecretvalue(info)) then return number(info.currentStanding) end
    end
    if GetFactionInfoByID then
        local _,_,_,_,_,value=GetFactionInfoByID(909)
        return number(value)
    end
end

function ns.GetDarkmoonPrize()
    local id=ns.GetCharacterSettings().darkmoonPrize
    for i, prize in ipairs(ns.DarkmoonPrizes) do
        if prize.id==id then return prize,i end
    end
    return ns.DarkmoonPrizes[1],1
end

local function bagCount(id)
    local countItem=C_Item and C_Item.GetItemCount or GetItemCount
    return countItem and number(countItem(id,false))
end

function ns.GetDarkmoonCharacter()
    return {tickets=balance(), standing=standing(), level=number(UnitLevel("player")), voucher=(bagCount(19338) or 0)>0}
end

function ns.GetDarkmoonProgress(hunt, prize, player)
    local count=bagCount(hunt.itemID)
    local p={count=count}
    local craft=hunt.craft
    if craft then p.finished=bagCount(craft.itemID) end
    if player.level and player.level<hunt.level then
        p.locked="Turn-in requires level "..hunt.level
    elseif hunt.cutoff and player.standing and player.standing>=hunt.cutoff then
        p.locked="Reputation cutoff reached"
    end
    if hunt.cutoff and player.standing then
        -- Standard turn-ins give 100 rep. Bonuses can close a tier earlier.
        p.limit=math.max(0,math.ceil((hunt.cutoff-player.standing)/100))
    end
    p.uncertain=not player.level or (hunt.cutoff and not player.standing)
    if player.tickets then p.gap=math.max(0,prize.cost-player.tickets) end
    if craft then
        if p.finished then p.batches=math.floor(p.finished/(hunt.batch/craft.perItem)) end
    elseif count then
        p.batches=math.floor(count/hunt.batch)
    end
    if p.gap then
        p.goalBatches=math.ceil(p.gap/hunt.tickets)
        p.planBatches=math.min(p.goalBatches,p.limit or p.goalBatches)
        if craft then
            if p.finished then
                p.toCraft=math.max(0,p.planBatches*(hunt.batch/craft.perItem)-p.finished)
                p.rawNeeded=p.toCraft*craft.perItem
            end
        else
            p.rawNeeded=p.planBatches*hunt.batch
        end
        if count and p.rawNeeded then p.toFarm=math.max(0,p.rawNeeded-count) end
    end
    return p
end

-- Polestar_QuestDB/Npcs.lua lists these coordinates on the Forever zone maps.
local fairgrounds={
    Mulgore={1412,38.4,46.2,38.2,44.7},
    ["Elwynn Forest"]={1429,40.2,69.5,41.5,68.9},
}
local kerriSites={Mulgore={38.6,46.4}, ["Elwynn Forest"]={40.4,69.9}}
function ns.GetDarkmoonFairMaps(place, hunt)
    local site=fairgrounds[place]
    if site then
        local kerri=hunt and hunt.craft and kerriSites[place]
        return ns.FarmMapLocation(kerri and "Kerri Hicks" or "Yebb Neblegear",site[1],kerri and kerri[1] or site[2],kerri and kerri[2] or site[3],place),
            ns.FarmMapLocation("Gelvas Grimegate",site[1],site[4],site[5],place)
    end
end

function ns.GetDarkmoonTrackedProgress(id, includeFinished)
    local tracked=ns.GetCharacterSettings().darkmoonHunt
    if not id or not tracked or (id~=tracked and not includeFinished) or ns.GetTrackedItemID()~=tracked then return end
    for _, hunt in ipairs(ns.DarkmoonHunts) do
        if hunt.itemID==tracked and (id==tracked or hunt.craft and id==hunt.craft.itemID) then
            local prize=ns.GetDarkmoonPrize()
            local player=ns.GetDarkmoonCharacter()
            return ns.GetDarkmoonProgress(hunt,prize,player),hunt,prize,player
        end
    end
end

function ns.GetDarkmoonTrackerText(id)
    local p,hunt,prize,player=ns.GetDarkmoonTrackedProgress(id)
    if not p then return end
    if p.gap==0 then
        return player.level and player.level<prize.level and ("Tickets ready · prize level "..prize.level) or "Tickets ready · visit Gelvas"
    end
    if player.voucher then return "Visit Gelvas · voucher pays 5 tickets" end
    if p.locked then return p.locked end
    local npc=hunt.craft and hunt.craft.npc or "Yebb"
    if p.uncertain then return "Check turn-in eligibility at "..npc end
    if not p.toFarm then return "Waiting for bags or ticket balance" end
    if p.toFarm==0 then
        if hunt.craft and p.toCraft>0 then return ("Craft %d × %s"):format(p.toCraft,hunt.craft.name) end
        return ("Visit %s · %d turn-in%s"):format(npc,p.planBatches,p.planBatches==1 and "" or "s")
    end
    return ("%d/%d tickets · farm %d more"):format(player.tickets,prize.cost,p.toFarm)
end

function ns.DarkmoonReserved(id)
    local p,hunt,prize=ns.GetDarkmoonTrackedProgress(id,true)
    if not p or p.locked or p.gap==0 then return end
    if id==hunt.itemID then
        if p.rawNeeded==0 then return end
        return prize.name,p.rawNeeded or p.count,p.count
    elseif hunt.craft and hunt.craft.itemID==id then
        return prize.name,p.planBatches and p.planBatches*hunt.batch/hunt.craft.perItem or p.finished,p.finished
    end
end

local claims=CreateFrame("Frame")
local visit
local function closeVisit()
    visit=nil
    claims:UnregisterEvent("BAG_UPDATE_DELAYED")
    claims:UnregisterEvent("CURRENCY_DISPLAY_UPDATE")
end
local function finishGoal(db,prize)
    closeVisit()
    db.darkmoonHunt=nil
    db.darkmoonClaim=prize.id
    if ns.RefreshDarkmoonTracker then ns.RefreshDarkmoonTracker() end
    if ns.RefreshDarkmoonView then ns.RefreshDarkmoonView() end
end
for _,event in ipairs({"QUEST_TURNED_IN","MERCHANT_SHOW","MERCHANT_CLOSED"}) do claims:RegisterEvent(event) end
claims:SetScript("OnEvent",function(_,event,questID)
    local db=ns.GetCharacterSettings()
    if not db.darkmoonHunt then
        if visit then closeVisit() end
        return
    end
    local prize=ns.GetDarkmoonPrize()
    if event=="QUEST_TURNED_IN" and number(questID)==prize.id then
        finishGoal(db,prize)
    elseif event=="MERCHANT_SHOW" then
        closeVisit()
        local guid=UnitGUID("npc")
        if (issecretvalue and issecretvalue(guid)) or type(guid)~="string"
            or guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")~="14828" then return end
        local wallet,count=balance(),bagCount(prize.itemID)
        if wallet and count then
            visit={id=prize.id,wallet=wallet,count=count}
            claims:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
            claims:RegisterEvent("BAG_UPDATE_DELAYED")
        end
    elseif visit then
        local wallet,count=balance(),bagCount(prize.itemID)
        if prize.id==visit.id and wallet and count and visit.wallet-wallet>=prize.cost and count>visit.count then
            finishGoal(db,prize)
        elseif event=="MERCHANT_CLOSED" or visit.id~=prize.id then closeVisit() end
    end
end)
