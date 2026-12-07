local ns = {}
assert(loadfile("WhatSells.lua"))("ForeverFarmWatch", ns)
assert(loadfile("SalesSources.lua"))("ForeverFarmWatch", ns)
local day, now = 86400, 100 * 86400
local function e(id, kind, n, age)
    return {itemID=id, kind=kind, quantity=n, time=now-age*day}
end
local mine = {e(1,"auction",10,0), e(1,"cancelled",4,1), e(1,"vendor",400,0),
    e(1,"auction",500,31), e(1,"auction",500,-1), e(2,"auction",200,1), e(3,"expired",4,0),
    e(4,"auction",1,1), e(6,"expired",2,30), e(6,"cancelled",1,1), e(6,"expired",3,0)}
local bank = {e(1,"auction",3,0), e(1,"expired",3,2)}
local ledgers = { Farmer=mine, Bank=bank, Incomplete={e(1,"auction",999,0)} }
ns.GetFarmBankAccount = function() return {characters=ledgers} end
ns.GetFarmSellerAccounting = function(key) return ledgers[key], {complete=key~="Incomplete"} end
local history, covered = ns.ReadFarmSellHistory(now)
assert(covered and history[1].sold==13 and history[1].total==20 and history[1].days==3)
assert(history[6].days==3 and history[6].total==6)
local rates = { [1]=900, [2]=800, [3]=0, [5]=500 }
local calls = {}
TSM_API = {GetCustomPriceValue=function(source, item)
    assert(source=="DBRegionSaleRate * 1000 + 1")
    local id=tonumber(item:match("^i:(%d+)$"))
    calls[id]=(calls[id] or 0)+1
    if rates[id] then return rates[id]+1 end
end}
local function info(id)
    if id==11 then return end
    local binding = ({[8]=1,[9]=4,[10]=8})[id] or 0
    return "Name "..id,nil,1,nil,nil,nil,nil,nil,nil,nil,nil,12,nil,binding
end
C_Item = {GetItemInfo=info}
ns.GetFarmCatalog = function()
    local drops={}
    for id=1,11 do drops[id]={itemID=id,name="Drop "..id} end
    return {{itemID=1,name="Mob",yieldFarm=true,loot=drops},{itemID=1,name="Name 1"}}
end
local cache = {}
local rows,pending = ns.GetFarmSellRanking("farms",history,cache)
local expected={2,1,5,6,3,4,7}
assert(#rows==#expected and pending[11] and not calls[1])
for i,id in ipairs(expected) do assert(rows[i].itemID==id and rows[i].name=="Name "..id) end
assert(rows[1].basis=="TSM region" and rows[1].personal.sold==200)
assert(rows[2].basis=="Your auctions" and rows[2].rate==0.65)
assert(rows[4].rate==0 and rows[5].rate==0 and rows[6].group==2 and rows[7].rate==nil)
assert(#ns.GetFarmSellRanking("history",history,cache)==5 and calls[4]==1)

ns.FarmProfessions={"Tailoring","Fishing","Mining"}
ns.ProfessionRanks=function() return {Tailoring={101},Fishing={8},Mining={80}} end
ns.IsGatheringProfession=function(p) return p~="Tailoring" end
ns.GetFarmLearnedRecipes=function(p,rank)
    if p=="Mining" then assert(rank==80); return {{i=5}} end
    assert(p=="Tailoring" and rank==101)
    return {{i=1},{i=1},{i=8},{s=999}}
end
assert(#ns.GetFarmSellRanking("crafts",history,cache)==2)
C_Container={GetContainerNumSlots=function(bag) return bag==0 and 5 or 0 end,
    GetContainerItemInfo=function(_,slot) return {itemID=slot} end}
ns.ReadFarmBagSaleContext=function(ctx,id)
    ctx.bound=id==2
    ctx.quest=id==3
    ctx.damaged=id==4
    ctx.auctionable=id~=5
    return true
end
rows=ns.GetFarmSellRanking("bags",history,cache)
assert(#rows==1 and rows[1].itemID==1)
ns.GetFarmBankAccount=function() return nil end
TSM_API=nil
history,covered=ns.ReadFarmSellHistory(now)
assert(not covered and not next(history))
rows=ns.GetFarmSellRanking("farms",history,{})
for _,row in ipairs(rows) do assert(row.rate==nil and row.basis=="No sale data") end
print("What sells ranking passed")
