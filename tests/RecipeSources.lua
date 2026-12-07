local ns={}
assert(loadfile("FarmSearch.lua"))("ForeverFarmWatch",ns)
assert(loadfile("RecipeSources.lua"))("ForeverFarmWatch",ns)
UnitFactionGroup=function() return "Horde" end
local empty,reason=ns.GetFarmRecipeSourceCatalog()
assert(#empty==0 and reason:find("OneForAll"))
local function dungeon(name,unverified)
    return {name=name,mapZone="Coast",mapX=50.2,mapY=10.5,coordsUnverified=unverified,
        bosses={{npcID=12,name="Archivist"},{npcID=14,name="Warden"}}}
end
OneForAll={
    MAP_IDS={Coast=28}, DUNGEONS={dungeon("Keep"),dungeon("Vault",true)},
    RECIPE_BOSS_DROPS={[12]={7089},[14]={100}},
    DUNGEON_MAP_NPCS={Keep={{31,"Storekeeper","q"}}},
    REAGENT_VENDORS={[32]={"Wandering Merchant",28,60,41},[55]={"Reagent only",28,60,41}},
    REAGENT_MOBS={[33]={"Guard",28,3,7,nil,"Fort"}},
    PROFESSION_RECIPES={Tailoring={
        {s=1,i=7089,n="Bolt of Cloth"}, -- product of the same ID is not a recipe item
        {s=2,i=5,ri=7089,n="Azure Silk Cloak",rn="Pattern: Azure Silk Cloak",
            src={v={{9,"Ally","Woods",44,6,7,fac="A"},{7,"Jun'ha","Arathi",13,72.7,36.5,fac="H"},
                {1,"Quartermaster","Bay",2,0,0,fac="AH"}},
                d={{12,"Archivist","Keep"},{22,"Spider","Forest",25,22.4,31.2}},dn=200}},
        {s=3,i=5,ri=100,n="Blue Cloak",src={d={{33,"Guard",""}}}},
        {s=4,ri=101,n="Festival Coat",src={qs={{500,"Festival Gifts"}}}},
        {s=5,ri=201,n="Unknown Source"},
        {s=6,ri=202,n="Vendor Thread",src={v={{31,"Storekeeper",""},{32,"Wandering Merchant",""}}}},
    }}
}
local catalog=ns.GetFarmRecipeSourceCatalog()
assert(#catalog==5)
local azure,blue,quest,unknown,thread=unpack(catalog)
assert(azure.vendor and azure.drop and not blue.vendor and blue.drop)
assert(azure.rows[1].kind=="Vendor" and azure.rows[3].side=="Alliance")
local function find(entry,mode,query)
    return ns.MatchRecipeLocations(entry,mode,ns.FarmSearchWords(query))
end
local vendor=find(azure,"Vendor","silk jun'ha")[1]
assert(vendor.name=="Jun'ha" and vendor.pin.mapID==13 and vendor.pin.x==72.7)
assert(not find(azure,"Vendor","forest") and not find(azure,"All","jun'ha woods"))
assert(not find(azure,"Drop","jun'ha") and not find(azure,"All","[%") and not find(blue,"Vendor",""))
assert(not find(azure,"Vendor","bay")[1].pin)
local keep=find(azure,"Drop","keep")
assert(#keep==1 and keep[1].entrance and keep[1].pin.zone=="Coast" and keep[1].pin.name=="Keep entrance")
assert(not find(blue,"Drop","vault")[1].pin and azure.notes:find("2 of 200"))
assert(find(azure,"Drop","spider")[1].pin.name=="Spider")
assert(#find(quest,"All","festival")==0 and quest.notes:find("Festival Gifts"))
assert(#unknown.rows==0 and unknown.notes:find("No vendor or drop location"))
assert(find(thread,"Vendor","storekeeper")[1].pin.name=="Keep entrance")
assert(find(thread,"Vendor","wandering")[1].pin.zone=="Coast" and not find(thread,"Vendor","reagent only"))
assert(find(blue,"Drop","guard")[1].pin.name=="Fort entrance")
print("Recipe acquisition items, faction vendors, drop locations, bosses and map pins passed")
