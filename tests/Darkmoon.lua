local client=dofile("tests/support/TrackerClient.lua")
local ns=client.ns
local balance, rep, stock, lvl=0,0,0,37
C_CurrencyInfo={GetCurrencyInfo=function(id) assert(id==515); return {quantity=balance} end}
C_Reputation={GetFactionDataByID=function(id) assert(id==909); return {currentStanding=rep} end}
C_Item={GetItemCount=function(id,bank) assert(not bank); return id==5117 and stock or 0 end}
UnitLevel=function() return lvl end
local storage=ns.DarkmoonPrizes[4]
local plumes=ns.DarkmoonHunts[4]
for _,hunt in ipairs(ns.DarkmoonHunts) do
    local farm=assert(client.farms[hunt.itemID])
    assert(ns.GetFarmRoute(farm) and farm.quantity==hunt.batch)
    if not hunt.craft then assert(ns.GetFarmTargetNPCIDs(farm)) end
end
local function progress() return ns.GetDarkmoonProgress(plumes,storage,ns.GetDarkmoonCharacter()) end
assert(progress().goalBatches==5 and progress().toFarm==25)
balance,stock=5,3
assert(progress().toFarm==17 and progress().batches==0)
stock=20
assert(progress().toFarm==0 and progress().batches==4)
rep=2400
assert(progress().planBatches==1 and not progress().locked)
rep=2500
assert(progress().locked and progress().limit==0)
rep=nil
assert(progress().uncertain and not progress().limit)
rep,lvl=0,29
assert(progress().locked)
lvl,rep=60,15000
assert(not ns.GetDarkmoonProgress(ns.DarkmoonHunts[6],storage,ns.GetDarkmoonCharacter()).locked)
rep,balance,stock,lvl=0,nil,6,37
assert(not progress().gap and progress().batches==1)
balance=5
local db=ns.GetCharacterSettings()
db.darkmoonPrize,db.darkmoonHunt=storage.id,5117
ns.ToggleTracking(client.farms[5117])
assert(ForeverFarmWatchTracker.progress.text=="5/50 tickets · farm 14 more")
local originalCount=C_Item.GetItemCount
C_Item.GetItemCount=function(id,bank) return id==19338 and 1 or originalCount(id,bank) end
assert(ns.GetDarkmoonTrackerText(5117):find("voucher",1,true) and progress().gap==45)
C_Item.GetItemCount=originalCount
local name,need,have=ns.DarkmoonReserved(5117)
assert(name==storage.name and need==20 and have==6 and not ns.DarkmoonReserved(4582))
stock=20
client.fire("BAG_UPDATE_DELAYED")
assert(ForeverFarmWatchTracker.progress.text:find("Visit Yebb",1,true))
balance,stock=53,0
client.fire("CURRENCY_DISPLAY_UPDATE")
assert(ForeverFarmWatchTracker.progress.text:find("visit Gelvas",1,true) and not ns.DarkmoonReserved(5117))
client.fire("QUEST_TURNED_IN",7902)
assert(db.darkmoonHunt==5117)
client.fire("QUEST_TURNED_IN",storage.id)
assert(not db.darkmoonHunt and db.darkmoonClaim==storage.id and ns.GetTrackedItemID()==5117)
db.darkmoonHunt,db.darkmoonClaim=5117,nil
client.units.npc={id=14828}
local bags=0
C_Item.GetItemCount=function(id) return id==storage.itemID and bags or 0 end
client.fire("MERCHANT_SHOW")
balance=3
client.fire("CURRENCY_DISPLAY_UPDATE")
assert(db.darkmoonHunt==5117,"ticket spending alone cannot identify a prize")
bags=1
client.fire("BAG_UPDATE_DELAYED")
assert(not db.darkmoonHunt and db.darkmoonClaim==storage.id)
local function site(y,m,d,h)
    return ns.GetDarkmoonWindow({year=y,month=m,monthDay=d,hour=h,minute=0})
end
local place,when=site(2026,12,7,4)
assert(place=="Mulgore" and when=="Active now")
local yebb,gelvas=ns.GetDarkmoonFairMaps(place)
assert(yebb.mapID==1412 and yebb.y==46.2 and gelvas.mapID==1412 and gelvas.y==44.7)
assert(select(2,site(2026,12,7,3))~="Active now")
assert(site(2026,12,14,4)=="Elwynn Forest" and not site(2028,1,1,4))
assert(ns.GetDarkmoonFairMaps("Elwynn Forest").mapID==1429)
local stone=ns.DarkmoonHunts[7]
local raw,finished=12,3
C_Item.GetItemCount=function(id) return id==2838 and raw or id==3486 and finished or 0 end
balance,rep,lvl=46,0,37
db.darkmoonPrize,db.darkmoonHunt=storage.id,2838
ns.ToggleTracking(client.farms[2838])
local p=ns.GetDarkmoonTrackedProgress(2838)
assert(p.batches==0 and p.toFarm==0 and p.toCraft==4 and p.rawNeeded==12)
assert(ns.GetDarkmoonTrackerText(2838):find("Craft 4",1,true))
assert(select(2,ns.DarkmoonReserved(2838))==12 and select(2,ns.DarkmoonReserved(3486))==7)
raw,finished=0,7
assert(ns.GetDarkmoonTrackedProgress(2838).batches==1 and ns.GetDarkmoonTrackerText(2838):find("Visit Kerri",1,true))
assert(not ns.DarkmoonReserved(2838))
rep=1100
assert(ns.GetDarkmoonTrackedProgress(2838).locked and not ns.DarkmoonReserved(3486))
assert(ns.GetDarkmoonFairMaps("Elwynn Forest",stone).y==69.9)
print("Darkmoon farm routes, reputation limits, prize progress, currency, claims and fairground maps passed")
