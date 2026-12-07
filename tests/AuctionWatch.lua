local time, timers, driver, callback, activeID = 100, {}
function GetServerTime() return time end
C_Timer = {After=function(_, cb) timers[#timers+1]=cb end}
local function flush()
    while #timers > 0 do table.remove(timers,1)() end
end
function CreateFrame()
    driver = {RegisterEvent=function() end, SetScript=function(self, _, fn) self.fire=fn end}
    return driver
end
local search = {
    Item=function(id, cb, opt) assert(opt.pages==1); activeID, callback=id, cb; return true end,
    Cancel=function(id, cb) assert(id==activeID and cb==callback) end
}
local module={enabled=true, ns={Search=search}}
DaylightUI={AuctionPrices={}, GetModule=function(_, name) assert(name=="AuctionHouse"); return module end}
OneForAll={}
local account={characters={Farmer={runs={{items={{itemID=3182,name="Spider's Silk"}}}}}}}
local ledger={meta={complete=true},events={},postingCosts={}}
local ns={
    GetFarmBankAccount=function() return account,"Farmer" end,
    ShareFarmRunHistory=function() end,
    GetBankSellerIdentity=function() return "Farmer","Farmer","PvE","Horde" end,
    FarmBankOwnerKey=function(name, realm, faction) assert(realm=="PvE" and faction=="Horde"); return name end,
    GetBankDraftOptions=function() return {name="Seethe"} end,
    GetBankSellerLedger=function(key) assert(key=="Seethe"); return ledger end,
    ProfessionRanks=function() return {Tailoring={100}},true end,
    FarmProfessions={"Tailoring"}, IsGatheringProfession=function() return false end,
    GetFarmLearnedRecipes=function() return {{i=42,n="Cloak"}} end,
    GetAuctionWatchCandidates=function() return {[3182]="Silk",[14]="Cloth",[75]="Wool"} end,
    ReadFarmSellHistory=function() return {} end,
    SetAuctionWatchEvidence=function(e)
        e.group,e.rate,e.basis=1,e.itemID==3182 and .75 or .749,"TSM region"
    end
}
assert(loadfile("AuctionWatch.lua"))("ForeverFarmWatch",ns)
local function open()
    driver:fire("AUCTION_HOUSE_SHOW"); driver:fire("AUCTION_HOUSE_SHOW"); flush()
    local list=ns.GetAuctionWatchBook().visits
    return list[#list]
end
local function close() driver:fire("AUCTION_HOUSE_CLOSED") end
local v1=open()
assert(v1.id==1 and v1.total==4 and activeID==3182)
local auctions={{unit=110,qty=5},{unit=100,qty=3},{unit=100,qty=4},{unit=0,qty=25},
    {unit=700,qty=2},{unit=200,qty=1},capped=true}
callback({},nil,auctions); callback({},nil,auctions); flush()
local q1=v1.quotes[3182]
assert(v1.sampled==1 and q1.qualifies and q1.units==15 and q1.partial)
assert(#q1.levels==3 and q1.levels[1][1]==100 and q1.levels[1][2]==7 and q1.levels[3][1]==200)
assert(activeID==42)
local late=callback
close(); late({},nil,auctions); flush()
assert(v1.status=="Left AH" and not v1.quotes[42])
time=150
local v2=open()
assert(v2.id==2 and activeID==14)
callback({},nil,{}); flush()
assert(v2.quotes[14].units==0 and not v2.quotes[14].qualifies)
assert(activeID==75)
callback(nil,"timeout"); flush()
assert(activeID==3182)
callback({},nil,{{unit=140,qty=2}}); flush()
assert(activeID==42)
callback({},nil,{{unit=1000,qty=1}}); flush()
assert(v2.quotes[42].origin=="Learned craft" and v2.failed==1 and v2.sampled==3 and v2.status=="Finished")
close()
local function outcome(kind, when, qty, price, cost)
    local event={kind=kind,time=when,itemID=3182,quantity=qty,netCopper=price}
    table.insert(ledger.events,event)
    ledger.postingCosts[event]=cost
end
outcome("auction",400,2,340,{postedAt=120})
outcome("auction",150,1,165) -- identical second to second visit: only the first preceded it
outcome("expired",500,4,nil,{postedAt=200,lostDeposit=28})
outcome("cancelled",250,1)
outcome("vendor",290,25,50)
outcome("auction",75,10,200)
outcome("auction",151+86400,20,80)
time=90000
ns.CompareAuctionWatch(); ns.CompareAuctionWatch()
local a,b=q1.outcome,v2.quotes[3182].outcome
assert(a.sold==3 and a.proceeds==505 and a.postedUnits==2 and a.receiptUnits==1)
assert(b.sold==0 and b.expired==4 and b.cancelled==1 and b.loss==28 and b.unknownFees==1)
assert(b.postedUnits==4 and b.receiptUnits==1 and v2.quotes[14].outcome==nil)
ledger.meta.complete=false; ledger.events={}
ns.CompareAuctionWatch()
assert(q1.outcome==a)
module.enabled=false
assert(open().status=="DaylightUI AH scanner unavailable")
print("AH visits, partial coverage, tiers, frozen reference and seller comparisons passed")
