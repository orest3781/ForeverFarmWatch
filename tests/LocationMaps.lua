-- Exercise native map previews, including an exact source on a tracked route's map.
local frames, methods = {}, {}
function CreateFrame(_,_,parent)
    local f=setmetatable({parent=parent,shown=true,events={},scripts={},level=2},{__index=methods})
    frames[#frames+1]=f
    return f
end
function methods:SetScript(k,v) self.scripts[k]=v end
function methods:RegisterEvent(k) self.events[k]=true end
function methods:UnregisterAllEvents() self.events={} end
function methods:IsEventRegistered(k) return self.events[k] end
function methods:Show() self.shown=true end
function methods:Hide() self.shown=false end
function methods:IsShown() return self.shown end
function methods:SetShown(v) self.shown=v end
function methods:SetEnabled(v) self.enabled=v end
function methods:SetText(v) self.text=v end
function methods:GetSize() return 1000,600 end
function methods:SetPoint(...) self.point={...} end
function methods:GetFrameLevel() return self.level end
function methods:SetFrameLevel(v) self.level=v end
function methods:SetParent(v) self.parent=v end
function methods:GetParent() return self.parent end
function methods:CreateTexture() return CreateFrame() end
methods.CreateLine,methods.CreateFontString=methods.CreateTexture,methods.CreateTexture
for _,k in ipairs({"SetSize","EnableMouse","SetAllPoints","ClearAllPoints","SetColorTexture","SetTextColor",
    "SetScale","SetThickness","SetStartPoint","SetEndPoint"}) do methods[k]=function() end end
local map, canvas=CreateFrame(),CreateFrame()
WorldMapFrame=map
map:Hide()
function map:GetCanvas() return canvas end
function map:GetMapID() return self.id end
function map:GetCanvasScale() return 1 end
local combat, opens, hides=false,0,0
InCombatLockdown=function() return combat end
C_Map={GetMapInfo=function(id) if id==1442 then return {name="Stonetalon Mountains"} end end,
    OpenWorldMap=function(id) opens=opens+1; map.id=id; map:Show() end}
local ns={}
for _,f in ipairs({"Routes","MapLocations","Map"}) do assert(loadfile(f..".lua"))("ForeverFarmWatch",ns) end
local farm={itemID=3182,mapID=1442,zone="Stonetalon Mountains",name="Spider's Silk"}
local secondary={itemID=1,mapID=1442,name="Camp",yieldFarm=true,loot={{itemID=3182},{itemID=2}}}
ns.GetFarmCatalog=function() return {secondary,farm} end
assert(ns.FarmDropMapLocation(3182)==farm and ns.FarmDropMapLocation(2)==secondary and not ns.FarmDropMapLocation(3))
ns.routes[3182]={id="spiders",mapID=1442,stops={{x=20,y=30,label="North"},{x=35,y=40,label="South"}}}
ns.GetTrackedFarmTarget=function() return farm end
ns.HideFarmWorkspace=function() hides=hides+1 end
OneForAll={MAP_IDS={["Stonetalon Mountains"]=1442}}
local exact=ns.FarmMapLocation("Merchant",1442,42,60)
local zone=ns.FarmMapLocation("Merchant",nil,0,0,"Stonetalon Mountains")
assert(zone.mapID==1442 and not zone.x and not ns.FarmMapLocation("Unknown",nil,10,20))
assert(ns.ShowFarmMap(farm))
local pins={}
for _,f in ipairs(frames) do if f.index then pins[f.index]=f end end
assert(pins[1].label.text=="1" and pins[2].anchor:IsShown())
assert(ns.ShowFarmMap(exact) and pins[1].label.text=="•" and not pins[2].anchor:IsShown())
assert(pins[1].anchor.point[4]==420 and pins[1].anchor.point[5]==-360)
assert(ns.ShowFarmMap(zone) and not pins[1].anchor:IsShown())
ns.RefreshFarmMapRoute()
assert(not pins[1].anchor:IsShown(),"an explicit zone preview must not pick up the tracked route")
local b=ns.CreateFarmMapButton(map,0,0,80)
b:SetDestination(zone)
assert(b:IsShown() and b.text=="Zone map" and b.enabled)
combat=true
b.scripts.OnEvent(b)
b.scripts.OnClick(b)
assert(not b.enabled and opens==3 and hides==3)
combat=false
b:SetDestination(nil)
assert(not b:IsShown() and not b.destination)
assert(not ns.ShowFarmMap({mapID=999}) and opens==3)
assert(ns.FarmRunMapLocation({itemID=3182,routeID="spiders",zone=farm.zone}).itemID==3182)
local moved=ns.FarmRunMapLocation({itemID=3182,routeID="old-site",mapID=10,zone="Old zone"},farm)
assert(moved.mapID==10 and not moved.itemID)
print("Native farm routes, source pins, zone previews, historical maps and combat guards passed")
