-- Run from the ForeverFarmWatch addon directory.
local ns = {}
CreateFrame = function() return {RegisterEvent=function() end, SetScript=function() end} end
assert(loadfile("CharacterJournal.lua"))("ForeverFarmWatch", ns)
assert(loadfile("Professions.lua"))("ForeverFarmWatch", ns)
assert(loadfile("MapLocations.lua"))("ForeverFarmWatch", ns)
assert(loadfile("Prices.lua"))("ForeverFarmWatch", ns)
assert(loadfile("NextCraft.lua"))("ForeverFarmWatch", ns)
ns.routes = { [3182]={name="Sishir Canyon spiders",mapID=1442}, [4306]={name="Shifting Mire mudlurkers",mapID=1435} }
local tailoring = 153
GetProfessions = function() return nil, 2 end
GetProfessionInfo = function() return "Tailoring", nil, tailoring, 225, nil, nil, 197 end
local bag = {}
local function stock(items)
    bag = {}
    for id, count in pairs(items) do bag[#bag+1] = { itemID=id, stackCount=count } end
end
C_Container = {
    GetContainerNumSlots=function(id) return id==0 and 32 or 0 end,
    GetContainerNumFreeSlots=function() return 32-#bag end,
    GetContainerItemInfo=function(_, slot) return bag[slot] end,
}
OneForAll = { VENDOR_PRICES={ [2604]=50, [2321]=100 } }
-- Pass a catalog path to exercise the installed OneForAll data as an integration check.
if arg and arg[1] then
    assert(loadfile(arg[1]))("OneForAll", OneForAll)
else
    OneForAll.PROFESSION_RECIPES = {Tailoring={
        {s=3839, i=4305, n="Bolt of Silk Cloth", req=100, y=110, g=115, gr=120,
            r={{4306,4,"Silk Cloth"}}},
        {s=3855, i=4320, n="Spidersilk Boots", req=100, y=125, g=142, gr=160,
            r={{4305,2,"Bolt of Silk Cloth"}, {2319,4,"Medium Leather"}, {3182,4,"Spider's Silk"}, {5500,1,"Iridescent Pearl"}}},
        {s=8791, i=7058, n="Crimson Silk Vest", req=150, y=170, g=180, gr=190,
            r={{4305,4,"Bolt of Silk Cloth"}, {2604,2,"Red Dye"}, {2321,2,"Fine Thread"}}},
        {s=8786, i=7053, n="Azure Silk Cloak", req=140, y=160, g=175, gr=190,
            r={{4305,3,"Bolt of Silk Cloth"}, {6260,2,"Blue Dye"}, {2321,2,"Fine Thread"}}},
    }}
end
local known = { [3839]=true, [8791]=true, [3855]=true }
OneForAllCharDB = { professions={ Tailoring={ known=known } } }
local function lookup(rows, spell)
    for _, plan in ipairs(rows) do if plan.recipe.s == spell then return plan end end
end
stock({[4306]=61, [4305]=3})
local list = assert(ns.GetTailoringCrafts())
local vest = list.skill[1]
assert(vest.recipe.s==8791 and vest.vendorCost==300 and vest.missing==4 and not vest.otherShortage)
assert(vest.rows[1].action=="Make 1 from 4 Silk Cloth (61 in bags)" and not vest.rows[1].routeID)
assert(vest.bagReserve[4305]==3 and vest.bagReserve[4306]==4 and vest.bagReserve[2604]==0)
assert(vest.rows[2].action:find("Buy 2 Red Dye",1,true) and vest.rows[3].action:find("Buy 2 Fine Thread",1,true))
assert(not lookup(list.ready,8791) and lookup(list.ready,3839) and not lookup(list.skill,3839))
assert(not lookup(list.all,8772) and lookup(list.all,3855).rows[3].routeID==3182)
stock({[4306]=2,[4305]=3,[2604]=2,[2321]=2})
vest = lookup(ns.GetTailoringCrafts().skill,8791)
assert(vest.rows[1].routeID==4306 and vest.rows[1].action:find("Farm 2 Silk Cloth",1,true) and vest.vendorCost==0)
assert(vest.rows[1].destination.itemID==4306 and vest.rows[1].destination.mapID==1435)
stock({[4306]=4,[4305]=3,[2604]=2,[2321]=2})
vest = lookup(ns.GetTailoringCrafts().ready,8791)
assert(vest and vest.prep and not vest.rows[1].routeID)
known[3839] = nil
assert(not lookup(ns.GetTailoringCrafts().ready,8791))
stock({[4305]=4,[2604]=2,[2321]=2})
assert(not lookup(ns.GetTailoringCrafts().ready,8791).prep)
assert(lookup(ns.GetTailoringCrafts().ready,8791).rows[1].action=="In bags")
tailoring = 190
assert(not lookup(ns.GetTailoringCrafts().skill,8791) and lookup(ns.GetTailoringCrafts().all,8791))
tailoring = 149
assert(not lookup(ns.GetTailoringCrafts().all,8791))
local getInfo = C_Container.GetContainerItemInfo
C_Container.GetContainerItemInfo = function() return nil end
local unavailable, reason = ns.GetTailoringCrafts()
assert(not unavailable and reason:find("bags"))
C_Container.GetContainerItemInfo = getInfo
OneForAllCharDB = nil
unavailable, reason = ns.GetTailoringCrafts()
assert(not unavailable and reason:find("learned recipes"))
GetProfessionInfo = function() return "Enchanting", nil, 181, 225, nil, nil, 333 end
unavailable, reason = ns.GetTailoringCrafts()
assert(not unavailable and reason:find("not learned Tailoring"))
print("Tailoring inventory, learned crafts, bag readiness, vendor costs and exact farm shortages passed")
GetProfessionInfo = function() return "Tailoring", nil, 153, 225, nil, nil, 197 end
OneForAllCharDB = {professions={Tailoring={known={[3839]=true,[8786]=true}}}}
OneForAll.VENDOR_PRICES[6260] = 50
OneForAll.REAGENT_SOURCES = {[6260]={v={1,2,3}}}
OneForAll.REAGENT_VENDORS = {[1]={"Alliance merchant",12,10,20,"A"},[2]={"Neutral merchant",4,30,40},[3]={"Horde merchant",12,50,60,"H"}}
UnitFactionGroup=function() return "Horde" end
C_Map={GetBestMapForUnit=function() return 12 end}
stock({[4305]=3})
local cloak = ns.GetTailoringCraftPlan(8786)
assert(cloak.missing == 4 and cloak.rows[2].missing == 2 and cloak.rows[3].missing == 2)
assert(cloak.rows[2].destination.name=="Horde merchant" and cloak.rows[2].destination.x==50 and cloak.vendorCost==300)
C_Map.GetBestMapForUnit=function() return 4 end
assert(ns.GetTailoringCraftPlan(8786).rows[2].destination.name=="Neutral merchant")
stock({[4305]=3,[6260]=2,[2321]=1})
assert(ns.GetTailoringCraftPlan(8786).missing == 1)
stock({[4305]=3,[6260]=2,[2321]=2})
assert(ns.GetTailoringCraftPlan(8786).priority == 1)
