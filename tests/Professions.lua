-- Pass the installed OneForAll directory as an optional argument to exercise its full catalogs.
local ns = {}
assert(loadfile("MapLocations.lua"))("ForeverFarmWatch",ns)
for _, file in ipairs({"Professions","NextCraft","Prices","Routes","VendorFarms","Opportunities","EventRoutes",
        "FarmRoutes","Yield","YieldLeveling","YieldHighLevel","Levels","FarmLocation"}) do
    assert(loadfile(file .. ".lua"))("ForeverFarmWatch", ns)
end
local name, rank = "Alchemy", 100
local counts, equipped = {}, {}
ns.GetProfessionInventory = function(key)
    assert(key==name)
    return {rank=rank,maximum=300,counts=counts,equipped=equipped}
end
OneForAll = {PROFESSION_RECIPES={}, GATHER_GUIDE={}, PROFESSION_TRAINERS={}}
OneForAllCharDB = {professions={}}
local crafting = {"Alchemy","Blacksmithing","Cooking","Enchanting","Engineering","First Aid","Leatherworking","Tailoring"}
local gathering = {"Herbalism","Mining","Skinning","Fishing"}
local data = arg and arg[1]
local function loadData(file) assert(loadfile(data.."/Data/"..file..".lua"))("OneForAll",OneForAll) end
for i, key in ipairs(crafting) do
    if data then
        loadData("Professions/"..key:gsub(" ",""))
    else
        OneForAll.PROFESSION_RECIPES[key] = {
            {s=i,n=key.." recipe",i=key ~= "Enchanting" and 100+i or nil,req=1,y=100,g=120,gr=140,r={{500,2,"Reagent"}}},
            {s=100+i,n="Unlearned", r={{500,1,"Reagent"}}},
        }
    end
end
if data then
    for _,file in ipairs({"Smelting","ProfessionTools","GatheringGuide","ProfessionTrainers","VendorReagents","ReagentSources"}) do loadData(file) end
else
    OneForAll.SMELTING={{s=2657,i=2840,n="Copper Bar",req=1,r={{2770,1,"Copper Ore"}}}}
    for _,key in ipairs(gathering) do OneForAll.GATHER_GUIDE[key]={steps={{1,75,A={"Elwynn"},H={"Durotar"},B={"Shared land"}}}} end
end

local total = 0
for _, key in ipairs(crafting) do
    name = key
    local rows = OneForAll.PROFESSION_RECIPES[key]
    local first = rows[1]
    local known = {[first.s]=true}
    OneForAllCharDB.professions[key]={known=known}
    rank = 300
    local list = assert(ns.GetProfessionCrafts(key))
    assert(#list.all==1 and list.all[1].recipe.s==first.s,key)
    for _, recipe in ipairs(rows) do known[recipe.s]=true end
    list=assert(ns.GetProfessionCrafts(key))
    for _, plan in ipairs(list.all) do
        assert(plan.recipe.s and plan.recipe.n and plan.status and plan.rows)
        if plan.recipe.c and plan.recipe.c>1 then assert(plan.rows[1].need==plan.recipe.r[1][2]) end
    end
    total = total + #list.all
end
assert(#ns.FarmProfessions==12 and total>=#crafting)
-- Equipped substitutes for reusable tools count without consuming them. Spell effects have no output item.
name,rank="Enchanting",50
local testSpell=999999
OneForAll.PROFESSION_RECIPES.Enchanting={{s=testSpell,ic=135913,n="Test enchant",r={{500,2,"Dust"}},y=70}}
OneForAllCharDB.professions.Enchanting.known={[testSpell]=true}
OneForAll.RECIPE_TOOLS={[testSpell]=373}
OneForAll.TOOL_ITEMS={[6218]=373,[6339]=374}
OneForAll.SkillUp={ToolFits=function(item,cat) return item==6339 and cat==373 end}
counts[500]=2
local toolPlan=ns.GetProfessionCraftPlan(name,testSpell)
assert(toolPlan.rows[2].tool and toolPlan.rows[2].missing==1 and toolPlan.missing==1)
equipped[6339]=true
toolPlan=ns.GetProfessionCrafts(name).ready[1]
assert(toolPlan.rows[2].equipped and toolPlan.rows[2].missing==0 and not toolPlan.recipe.i)
name,rank="Mining",65
IsPlayerSpell=function(id) return id==2657 end
assert(#ns.GetProfessionCrafts(name).all==1)
counts[2770]=1
assert(ns.GetProfessionCrafts(name).ready[1].recipe.s==2657)
IsPlayerSpell=nil
C_TradeSkillUI={IsTradeSkillLinked=function() return true end,GetRecipeInfo=function() return {learned=true,relativeDifficulty=2} end}
assert(not ns.GetProfessionCrafts(name),"a foreign smelting book cannot teach recipes")
Enum={TradeskillRelativeDifficulty={Medium=2}}
C_TradeSkillUI.IsTradeSkillLinked=function() return false end
C_TradeSkillUI.GetRecipeInfo=function(id) return {learned=id==2657,relativeDifficulty=2} end
assert(ns.GetProfessionCrafts(name).skill[1].tier==2)
C_TradeSkillUI=nil
GetTradeSkillLine=function() return "Smelting",65 end
GetNumTradeSkills=function() return 1 end
GetTradeSkillRecipeLink=function() return "|Henchant:2657|h[Copper Bar]|h" end
GetTradeSkillInfo=function() return "Copper Bar","easy" end
ns.ObserveSmeltingBook()
GetTradeSkillLine=nil
assert(ns.GetProfessionCrafts(name).skill[1].tier==1)
ns.ReadCharacterProfessions=function() return {} end
ns.ObserveSmeltingBook("SKILL_LINES_CHANGED")
assert(not ns.GetProfessionCrafts(name))

UnitFactionGroup=function() return "Horde" end
local zone = "Stonetalon Mountains"
GetRealZoneText=function() return zone end
ns.GetCharacterSettings().farmLocationMode="zone"
for _,key in ipairs(gathering) do
    local guide = ns.GetProfessionGuide(key,1,75)
    assert(guide:find("Skill 1",1,true) and #guide>15,key)
end
local routes=ns.ProfessionFarmRoutes("Fishing",150)
assert(#routes==1 and routes[1].id==21071)
zone="The Barrens"
assert(#ns.ProfessionFarmRoutes("Mining",64)==0 and ns.ProfessionFarmRoutes("Mining",65)[1].id==2836)
ns.ReadCharacterProfessions=function() return {{name="Secourisme",skillLineID=129,skill=73,maxSkill=150}} end
assert(ns.GetProfessionRank("First Aid")==73 and not ns.GetProfessionRank("Engineering"))
OneForAll.MAP_IDS={Durotar=1411,["The Barrens"]=1413}
local friendly={2,"Local trainer","Trainer","H",1411,50,60,"Durotar"}
local hostile={1,"Hostile trainer","Trainer","A",1411,10,20,"Durotar"}
OneForAll.PROFESSION_TRAINERS.Mining={hostile,friendly}
OneForAll.PROFESSION_RANK_NPCS={[1]=hostile,[2]=friendly}
OneForAll.GATHER_GUIDE.Mining={steps={{1,75,A={"Elwynn Forest"},H={"Durotar"},B={"The Barrens"},npcs={1,2}}}}
local _,places=ns.GetProfessionGuide("Mining",1,75)
assert(#places==3 and places[1].mapID==1411 and not places[1].x and places[2].mapID==1413 and places[3].x==50)
local _,trainers=ns.GetProfessionGuide("Mining",nil)
assert(#trainers==1 and trainers[1].name=="Local trainer" and trainers[1].y==60)
if data then assert(total>1000) end
print(("%d modeled recipes checked across eight crafts, plus smelting and four gathering guides"):format(total))
