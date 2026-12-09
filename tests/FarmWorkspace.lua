-- Run from the ForeverFarmWatch directory with lua tests/FarmWorkspace.lua.
local methods = {}
for _, name in ipairs({"SetColorTexture", "SetTexture", "SetTexCoord", "SetTextColor", "SetAllPoints", "SetWidth",
    "SetHeight", "SetBackdropColor", "SetBackdropBorderColor", "SetClampedToScreen", "SetMovable", "EnableMouse",
    "RegisterForDrag", "SetHighlightTexture", "StartMoving", "StopMovingOrSizing", "RegisterEvent",
    "UnregisterAllEvents", "ClearAllPoints", "Raise", "SetJustifyH", "SetJustifyV", "SetWordWrap",
    "SetAutoFocus","SetTextInsets","SetMaxLetters","ClearFocus","EnableMouseWheel","SetFontObject",
    "SetNumeric","SetStatusBarTexture","SetStatusBarColor","SetMinMaxValues","SetValue","SetFrameLevel",
    "SetStartPoint","SetEndPoint","SetThickness","SetVertexColor","UnregisterEvent"}) do
    methods[name] = function() end
end

local strata = { BACKGROUND = true, LOW = true, MEDIUM = true, HIGH = true,
    DIALOG = true, FULLSCREEN = true, FULLSCREEN_DIALOG = true, TOOLTIP = true }
function methods:SetFrameStrata(value) assert(strata[value], "Invalid frame strata: " .. tostring(value)) end
function methods:SetScript(key, fn) self.scripts[key] = fn end
function methods:SetPoint(...) self.point = {...} end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:SetScale(scale) self.scale = scale end
function methods:SetParent(parent) self.parent = parent end
function methods:GetName() return self.name end
function methods:HasFocus() return false end
function methods:GetFrameLevel() return 10 end
function methods:CreateLine() return CreateFrame("Line", nil, self) end
function methods:SetText(value)
    self.text = value
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return self.text or "" end
function methods:SetEnabled(value) self.enabled = value end
local loginFrames = {}
function methods:RegisterEvent(event)
    if event == "PLAYER_LOGIN" then loginFrames[#loginFrames+1] = self end
end
function methods:SetBackdrop(value) self.backdrop = value end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:SetShown(shown)
    if self.shown == shown then return end
    self.shown = shown
    local fn = self.scripts[shown and "OnShow" or "OnHide"]
    if fn then fn(self) end
end
function methods:Show() self:SetShown(true) end
function methods:Hide() self:SetShown(false) end

function CreateFrame(_, name, parent)
    local f = setmetatable({ name = name, parent = parent, scripts = {}, shown = true }, { __index = methods })
    if name then _G[name] = f end
    return f
end
function methods:CreateTexture() return CreateFrame("Texture", nil, self) end
function methods:CreateFontString() return CreateFrame("FontString", nil, self) end

UIParent = CreateFrame("Frame")
UIParent:SetSize(480, 285)
UISpecialFrames = {"OtherAddon"}
ForeverFarmWatchDB = { workspacePosition = { x = 2500, y = -1400 } }
local ns = { GetBankSellerIdentity = function() return "owner", "Farmer" end }
assert(loadfile("Prices.lua"))("ForeverFarmWatch", ns)
assert(loadfile("Routes.lua"))("ForeverFarmWatch", ns)
assert(loadfile("FarmWorkspace.lua"))("ForeverFarmWatch", ns)
ns.GetActiveRouteRun = function() end
GetMoney = function() return 123456 end
assert(loadfile("FarmSummary.lua"))("ForeverFarmWatch", ns)

local pages = {}
ns.CreateFarmHome = function(parent)
    local home = CreateFrame("Frame", nil, parent)
    home.Refresh = function() end
    pages.home = home
    return home
end
local openers = { next = "OpenNextFarm", craft = "OpenProfessionList", farms = "OpenFarmBrowser", sells = "OpenWhatSells", watch = "OpenAuctionWatch", runs = "OpenRunJournal", mail = "OpenFarmBankMail" }
for key, method in pairs(openers) do
    ns[method] = function()
        if not pages[key] then
            local panel = CreateFrame("Frame", nil, UIParent)
            panel:Hide()
            local close = CreateFrame("Button", nil, panel)
            ns.DockFarmPanel(key, panel, close)
            assert(panel.parent == ForeverFarmWatchWorkspace.content and not close:IsShown())
            pages[key] = panel
        end
        ns.ActivateFarmWorkspacePage(key)
        pages[key]:Show()
    end
end

local function assertPage(key)
    assert(ForeverFarmWatchWorkspace:IsShown())
    for pageKey, frame in pairs(pages) do
        assert(frame:IsShown() == (pageKey == key), "Unexpected page visibility for " .. pageKey)
    end
    for navKey, button in pairs(ForeverFarmWatchWorkspace.nav) do
        assert(button.marker:IsShown() == (navKey == key))
    end
end

local prefs = ns.GetCharacterSettings()
prefs.minimizedFarmPage, prefs.summaryX, prefs.summaryY = "home", 22, 65
local loginFrame = assert(loginFrames[#loginFrames])
loginFrame.scripts.OnEvent(loginFrame, "PLAYER_LOGIN")
assert(ForeverFarmWatchSummaryCard:IsShown() and ForeverFarmWatchSummaryCard.point[1]=="TOP")
assert(ForeverFarmWatchSummaryCard.point[4]==22 and ForeverFarmWatchSummaryCard.point[5]==65)
ns.ToggleFarmWorkspace()
local window = ForeverFarmWatchWorkspace
assertPage("home")
assert(not ForeverFarmWatchSummaryCard:IsShown())
assert(window.source:GetText() == "No auction source")
Auctionator = {API = {v1 = {GetAuctionPriceByItemID = function() end}}}
window.scripts.OnEvent(window, "PLAYER_LEVEL_UP", 20)
assert(window.source:GetText() == "Auctionator loaded")
TSM_API = {GetCustomPriceValue = function() end}
window.scripts.OnEvent(window, "PLAYER_LEVEL_UP", 20)
assert(window.source:GetText() == "TSM loaded")
TSM_API, Auctionator = nil, nil
local function fitsScreen()
    local scale = window.scale
    local dx, dy = window.point[4] * scale, window.point[5] * scale
    assert(scale > 0 and scale <= 1)
    assert(math.abs(dx) + window.width * scale / 2 <= UIParent.width / 2 + 0.01)
    assert(math.abs(dy) + window.height * scale / 2 <= UIParent.height / 2 + 0.01)
end
fitsScreen()
UIParent:SetSize(320, 210)
window.scripts.OnEvent(window, "DISPLAY_SIZE_CHANGED")
fitsScreen()

for _, key in ipairs({"next", "craft", "farms", "sells", "watch", "runs", "mail", "runs"}) do
    window.nav[key].scripts.OnClick(window.nav[key])
    assertPage(key)
end
assert(#UISpecialFrames == 2 and UISpecialFrames[1] == "OtherAddon" and UISpecialFrames[2] == window:GetName())

ForeverFarmWatchPayoutFrame = CreateFrame("Frame", nil, UIParent)
ForeverFarmWatchRunFrame = CreateFrame("Frame", nil, UIParent)
ns.OpenFarmBankMail() -- Bank mail button on the payout detail.
assertPage("mail")
assert(not ForeverFarmWatchPayoutFrame:IsShown() and not ForeverFarmWatchRunFrame:IsShown())
ForeverFarmWatchPayoutFrame:Show()
ForeverFarmWatchRunFrame:Show()
_G[UISpecialFrames[2]]:Hide() -- Escape targets the shell.
assert(not window:IsShown() and not ForeverFarmWatchPayoutFrame:IsShown() and not ForeverFarmWatchRunFrame:IsShown())
for _, frame in pairs(pages) do assert(not frame:IsShown()) end
local summary = assert(ForeverFarmWatchSummaryCard)
assert(summary:IsShown() and summary.gold.text == "12g 34s 56c" and summary.gray.text == "Pending")
assert(ns.GetCharacterSettings().minimizedFarmPage == "mail")
ns.ToggleFarmWorkspace()
assertPage("mail")
assert(not summary:IsShown() and not ns.GetCharacterSettings().minimizedFarmPage)

-- A carried gray stack, a temporarily uncached drop, a no-value gray and a green.
-- Bank bag 5 and the keyring are deliberately outside the range of this character's bags.
do
    local scanCount, price, wallet = 0, nil, 123456
    local rows = {{itemID=1001, quality=0, stackCount=3}, {itemID=1002, quality=0, stackCount=2},
        {itemID=1003, quality=0, stackCount=7, hasNoValue=true}, {itemID=1004, quality=2, stackCount=10}}
    local run = {name="Cave Yeti", elapsed=60, allKills=4, totalUnits=3, grossKnownPerHour=45000, unknownItems=1}
    ns.GetActiveRouteRun = function() return run end
    ns.FormatRunTime = function() return "1:00" end
    GetMoney = function() return wallet end
    C_Item = {GetItemInfo=function(id)
        assert(id==1001 or id==1002, "Only potentially valuable gray stacks need item info")
        local value = id==1001 and 426 or price
        return "Gray drop", nil, 0, nil, nil, nil, nil, nil, nil, nil, value
    end}
    C_Container = {
        GetContainerNumSlots=function(bag) assert(bag>=0 and bag<=4); return bag==0 and 16 or 0 end,
        GetContainerNumFreeSlots=function() return 16-#rows end,
        GetContainerItemInfo=function(_,slot) scanCount=scanCount+1; return rows[slot] end,
    }
    local callbacks={}
    C_Timer = {After=function(_, cb) callbacks[#callbacks+1]=cb end}
    ns.ToggleFarmWorkspace()
    assert(summary.gray.text=="≥ 12s 78c" and summary.space.text=="12 / 16 free")
    summary.GetCenter = function() return 105, 48 end
    summary.GetTop = function() return 126 end
    UIParent.GetCenter = function() return 160, 105 end
    summary.scripts.OnDragStop(summary)
    assert(prefs.summaryX==-55 and prefs.summaryY==21 and ns.GetCharacterSettings().minimizedFarmPage=="mail")
    assert(summary.runName.text=="Cave Yeti" and summary.runStats.text=="1:00  ·  4 kills  ·  3 looted")
    assert(summary.runRate.text=="Loot value / hr   ≥ 4g 50s 00c")
    local scans = scanCount
    wallet = 140000
    summary.scripts.OnEvent(summary,"PLAYER_MONEY")
    ns.UpdateFarmSummaryRun(run)
    assert(summary.gold.text=="14g 00s 00c" and scanCount==scans)
    summary.scripts.OnEvent(summary,"GET_ITEM_INFO_RECEIVED",9999,true)
    assert(#callbacks==0)
    price=61
    summary.scripts.OnEvent(summary,"GET_ITEM_INFO_RECEIVED",1002,true)
    summary.scripts.OnEvent(summary,"BAG_UPDATE_DELAYED")
    assert(#callbacks==1)
    table.remove(callbacks,1)()
    assert(summary.gray.text=="14s 00c")
    rows = {}
    summary.scripts.OnEvent(summary,"BAG_UPDATE_DELAYED")
    table.remove(callbacks,1)()
    assert(summary.gray.text=="0c" and summary.space.text=="16 / 16 free")
    run=nil
    ns.UpdateFarmSummaryRun(run)
    assert(summary.runName.text=="" and not summary.divider:IsShown() and summary.height==98)
    summary.scripts.OnEvent(summary,"BAG_UPDATE_DELAYED")
    summary.open.scripts.OnClick()
    assertPage("mail")
    scans=scanCount
    table.remove(callbacks,1)()
    assert(scanCount==scans and not summary:IsShown())
    ns.HideFarmWorkspace()
    summary.close.scripts.OnClick()
    assert(not summary:IsShown() and not ns.GetCharacterSettings().minimizedFarmPage)
    ns.ToggleFarmWorkspace()
    assertPage("mail")
    C_Item, C_Container = nil, nil
end

-- Exercise the real Next craft page through the sidebar, including bag updates and opening a material route.
local dock = ns.DockFarmPanel
ns.DockFarmPanel = function(key, frame, close)
    dock(key, frame, close)
    pages[key] = frame
end
assert(loadfile("FarmSearch.lua"))("ForeverFarmWatch", ns)
assert(loadfile("MapLocations.lua"))("ForeverFarmWatch", ns)
ns.CanShowFarmMap = function() return true end
assert(loadfile("FarmLocation.lua"))("ForeverFarmWatch", ns)
assert(loadfile("Professions.lua"))("ForeverFarmWatch", ns)
assert(loadfile("NextCraftView.lua"))("ForeverFarmWatch", ns)
assert(loadfile("RecipeSources.lua"))("ForeverFarmWatch", ns)
assert(loadfile("RecipeSourcesView.lua"))("ForeverFarmWatch", ns)
ns.SetCraftPin = function(recipe)
    ns.GetCharacterSettings().craftPin = recipe and {spellID=recipe.s}
    ns.RefreshCraftPinButton()
end
local craft = { recipe={s=8791, i=7058, n="Crimson Silk Vest"}, difficulty="Orange", status="Materials needed", rows={
    {name="Bolt of Silk Cloth", have=3, need=4, action="Farm 4 Silk Cloth", routeID=4306},
} }
local bagRecipe = { recipe={s=3839, i=4305, n="Bolt of Silk Cloth"}, difficulty="Gray", status="Bags cover 19 crafts", rows={
    {name="Silk Cloth", have=77, need=4, action="In bags"},
} }
local result = { rank=153, maximum=225, all={craft,bagRecipe}, ready={bagRecipe}, skill={craft} }
ns.ReadCharacterProfessions = function() return {{name="Tailoring",skillLineID=197,skill=153,maxSkill=225}} end
ns.GetProfessionCrafts = function(name) assert(name=="Tailoring"); return result end
C_Timer = { After=function(_, fn) fn() end }
window.nav.craft.scripts.OnClick()
assertPage("craft")
local card = pages.craft
assert(card.chooser:IsShown() and #card.chooser.options==13)
card.chooser.options[9].scripts.OnClick()
assert(not card.chooser:IsShown() and card.rank.text=="Tailoring 153 / 225")
assert(card.detail.name.text=="Crimson Silk Vest" and card.detail.rows[1].count.text=="3 / 4")
card.detail.pin.scripts.OnClick()
assert(card.detail.pin.text=="Unpin craft" and ns.GetCharacterSettings().craftPin.spellID==8791)
card.detail.pin.scripts.OnClick()
assert(card.detail.pin.text=="Pin craft" and not ns.GetCharacterSettings().craftPin)
local route = card.detail.rows[1].route
local opened
ns.OpenFarmWatchItem = function(id) opened=id end
assert(route:IsShown())
route.scripts.OnClick(route)
assert(opened==4306)
craft.rows[1] = {name="Bolt of Silk Cloth", have=4, need=4, action="In bags"}
card.scripts.OnEvent(card, "BAG_UPDATE_DELAYED")
assert(card.detail.rows[1].count.text=="4 / 4" and not route:IsShown())
card.filters[2].scripts.OnClick()
assert(card.detail.name.text=="Bolt of Silk Cloth")
card.detail.pin.scripts.OnClick()
card.filters[3].scripts.OnClick()
card.search:SetText("vEsT")
assert(card.detail.name.text=="Crimson Silk Vest" and card.detail.pin.text=="Replace pin")
card.search:SetText("%[")
assert(not card.detail:IsShown() and card.empty.text:find("No matching recipes"))
card.pinJump.scripts.OnClick()
assert(card.search:GetText()=="" and card.detail.name.text=="Bolt of Silk Cloth")
card.search:SetText("Cloth silk")
assert(card.recipes[1]:IsShown() and card.recipes[2]:IsShown())
card.search.scripts.OnEscapePressed(card.search)
ns.GetProfessionCrafts = function() return nil, "Waiting for your carried bags." end
card.scripts.OnEvent(card, "BAG_UPDATE_DELAYED")
assert(card.empty.text=="Waiting for your carried bags." and not card.detail:IsShown())
assert(card.clearPin:IsShown())
card.clearPin.scripts.OnClick()
assert(not ns.GetCharacterSettings().craftPin)
ns.GetCharacterSettings().craftReceipts = {{name="Azure Silk Cloak",beforeRank=153,afterRank=154}}
ns.RefreshCraftPinButton()
assert(card.receipt:IsShown() and card.receipt.text:find("153 → 154",1,true))

-- Switch from a gathering guide to a different profession's pin, then back to smelting.
local oldRoster, oldRoutes, oldPlans = ns.ReadCharacterProfessions, ns.ProfessionFarmRoutes, ns.GetProfessionCrafts
ns.ReadCharacterProfessions = function()
    return {{name="Mining",skillLineID=186,skill=85,maxSkill=150},{name="Tailoring",skillLineID=197,skill=153,maxSkill=225}}
end
OneForAll = {GATHER_GUIDE={Mining={steps={{65,125,B={"The Barrens"},items={2771}}}}}}
ns.ProfessionFarmRoutes = function() return {{id=2836,name="Tin by Camp Taurajo",zone="The Barrens",requirement="Mining 65"}} end
ns.OpenProfessionList()
card.chooser.options[7].scripts.OnClick()
assert(card.guide:IsShown() and card.guide.body.text:find("The Barrens",1,true) and not card.search:IsShown())
card.guide.links[1].scripts.OnClick(card.guide.links[1])
assert(opened==2836)
local bar = { recipe={s=2659,i=2841,n="Bronze Bar",c=2}, status="Materials needed", difficulty="Yellow", rows={} }
ns.GetProfessionCrafts = function(key)
    if key=="Mining" then return {all={bar},ready={},skill={bar}} end
    return result
end
card.switch.scripts.OnClick()
assert(card.search:IsShown() and not card.guide:IsShown() and card.detail.name.text=="Bronze Bar")
assert(card.detail.status.text:find("Makes 2",1,true))
ns.GetCharacterSettings().craftPin={spellID=8791,name="Crimson Silk Vest"} -- pre-profession pin
card.pinJump.scripts.OnClick()
assert(card.detail.name.text=="Crimson Silk Vest" and card.rank.text=="Tailoring 153 / 225")
ns.GetCharacterSettings().craftPin=nil
ns.ReadCharacterProfessions, ns.ProfessionFarmRoutes, ns.GetProfessionCrafts = oldRoster, oldRoutes, oldPlans
OneForAll=nil

-- Navigate the actual catalog, run and mail pages with no market data.
GameTooltip = {IsOwned=function() return false end, Hide=function() end}
UnitLevel = function() return 36 end
C_Timer.NewTicker = function() return {Cancel=function() end} end
SlashCmdList = {}
for _, name in ipairs({"Prices","SalesSources","VendorFarms","Opportunities","EventRoutes","FarmRoutes","FarmLocation","Yield","YieldLeveling",
    "YieldHighLevel","Levels","YieldDetail","RunPayouts","FarmWatch","BankMailDraft","MailReview","BankMailView","RunJournal","NextFarmView","FarmHome"}) do
    assert(loadfile(name..".lua"))("ForeverFarmWatch",ns)
end
local recorded, tracked
ns.GetActiveRouteRun = function() return recorded end
ns.GetTrackedItemID = function() return tracked end
ns.GetTrackedFarmTarget = function() return nil end
ns.GetArmedRouteID = function() return nil end
ns.CanShowFarmMap = function() return false end
ns.IsSameFarmRoute = function(run,id) return run and run.itemID==id end
ns.GetMeasuredRouteRanks = function() return {} end
ns.GetFarmBankAccount = function() return nil end
ns.GetRouteRunHistory = function() return {} end
ns.GetRouteHistoryRevision = function() return 0 end
ns.GetFarmRecommendations = function() return {rows={},level=36} end
ns.FormatRunTime = function() return "20:00" end
ns.OpenFarmBrowser()
local catalog = pages.farms
local mapID, zone, area = 1442, "Stonetalon Mountains", "Sishir Canyon"
C_Map = {GetBestMapForUnit=function(unit) assert(unit=="player"); return mapID end}
GetRealZoneText = function() return zone end
GetSubZoneText = function() return area end
local spider = {itemID=3182,mapID=1442,zone="Stonetalon Mountains"}
local lake = {itemID=21071,mapID=1442,zone="Stonetalon Mountains"}
local maps = {
    [8999]={mapType=5,parentMapID=1442}, [1442]={mapType=3,name="Les Serres-Rocheuses"},
    [9000]={mapType=4,parentMapID=1442}, [1414]={mapType=2,name="Kalimdor"},
}
C_Map.GetMapInfo = function(id) return maps[id] end
C_Map.GetAreaInfo = function(id) if id==2541 then return "Canyon de Sishir" end end
mapID, zone, area = 8999, "Les Serres-Rocheuses", "Canyon de Sishir"
local indoors = ns.ReadFarmLocation("area")
assert(indoors.mapID==1442 and ns.MatchesFarmLocation(spider,indoors) and not ns.MatchesFarmLocation(lake,indoors))
-- Dungeon maps stay separate, even when the zone text is stale during a transition.
mapID = 9000
assert(not ns.MatchesFarmLocation(spider,ns.ReadFarmLocation("zone")))
-- Continent-only maps can still identify a zone through its localized name.
mapID = 1414
assert(ns.MatchesFarmLocation(lake,ns.ReadFarmLocation("zone")))
mapID,zone,area = nil,"",""
assert(not ns.MatchesFarmLocation(spider,ns.ReadFarmLocation("zone")))
mapID,zone,area = 1442,"Stonetalon Mountains","Sishir Canyon"
assert(catalog.locationFilter:GetText()=="All zones")
catalog.locationFilter.scripts.OnClick(catalog.locationFilter)
assert(catalog.locationFilter:GetText()=="Current zone" and ns.GetCharacterSettings().farmLocationMode=="zone")
catalog.search:SetText("sagefish")
assert(catalog.detailTitle.text=="Raw Sagefish")
catalog.locationFilter.scripts.OnClick(catalog.locationFilter)
assert(catalog.empty:IsShown() and catalog.empty.text:find("Sishir Canyon",1,true))
catalog.search:SetText("")
assert(catalog.detailTitle.text=="Spider's Silk")
area = "Mirkfallon Lake"
catalog.scripts.OnEvent(catalog, "ZONE_CHANGED")
assert(catalog.detailTitle.text=="Raw Sagefish")
ns.OpenFarmWatchItem(4306)
assert(catalog.detailTitle.text=="Silk Cloth" and catalog.locationFilter:GetText()=="All zones (view)")
assert(ns.GetCharacterSettings().farmLocationMode=="area")
catalog.locationFilter.scripts.OnClick(catalog.locationFilter)
assert(catalog.detailTitle.text=="Raw Sagefish" and catalog.locationFilter:GetText()=="Current area")
ns.OpenNextFarm()
assert(pages.next.locationFilter:GetText()=="Current area")
area = ""
pages.next.scripts.OnEvent(pages.next,"ZONE_CHANGED_INDOORS")
assert(pages.next.empty.text:find("no named area",1,true))
local scopedHome = ns.CreateFarmHome(window.content)
scopedHome:Show()
assert(scopedHome.hero.title.text=="No matching local farm")
area = "Sishir Canyon"
scopedHome.scripts.OnEvent(scopedHome,"ZONE_CHANGED")
assert(scopedHome.hero.heading.text:find("Sishir Canyon",1,true))
scopedHome:Hide()
pages.next.locationFilter.scripts.OnClick(pages.next.locationFilter)
ns.OpenFarmBrowser()
assert(catalog.locationFilter:GetText()=="All zones")
catalog.search:SetText("sToNeTaLon SpiDer")
assert(catalog.detail:IsShown() and not catalog.empty:IsShown())
catalog.search:SetText("[absent]")
assert(catalog.empty:IsShown() and not catalog.detail:IsShown())
ns.OpenFarmWatchItem(3182)
assert(catalog.detail:IsShown() and catalog.search:GetText()=="")
tracked, recorded = 3182, {itemID=3182}
ns.RefreshCatalogRunAction(recorded)
assert(catalog.track.text=="Finish & untrack")
ns.OpenFarmWatchItem(4306)
assert(catalog.track.text=="Finish & switch")
tracked, recorded = nil, nil
ns.OpenRunJournal()
assert(pages.runs.empty:IsShown() and pages.runs.browse:IsShown())
pages.runs.browse.scripts.OnClick()
assertPage("farms")
ns.OpenFarmBankMail()
assert(pages.mail.empty:IsShown())
assert(pages.mail.minimum.text=="Min. 75%" and pages.mail.bank.text=="Choose bank alt")
ns.OpenNextFarm()
assert(pages.next.empty:IsShown() and not pages.next.detail:IsShown())
local overview = ns.CreateFarmHome(window.content)
overview:Show()
assert(overview.hero.open.text=="Browse farms" and overview.route.open.text=="Professions")
do
    local db = ns.GetCharacterSettings()
    local oldAction = ns.GetPinnedCraftAction
    ns.GetPinnedCraftAction = function() return "Buy 1 Blue Dye" end
    db.craftPin = {name="Azure Silk Cloak"}
    overview.scripts.OnUpdate(overview,1)
    assert(overview.pinAction.text=="Buy 1 Blue Dye" and overview.receipt.text=="")
    db.craftPin = nil
    local previous = db.craftReceipts
    db.craftReceipts = {{name="Azure Silk Cloak",beforeRank=153,afterRank=154,craftedAt=9999999999}}
    overview.scripts.OnUpdate(overview,1)
    assert(overview.receipt.text:find("Tailoring 153 → 154",1,true) and overview.pinAction.text=="")
    db.craftReceipts,ns.GetPinnedCraftAction = previous,oldAction
end
do
    local focus = {itemID=3182, name="Spider's Silk", mapID=1442, zone="Stonetalon Mountains"}
    local pick = {itemID=6358, name="Oily Blackmouth", target={itemID=6358, name="Oily Blackmouth", zone="The Barrens"}}
    local reads, maps, step = 0, 0, 1
    local oldRecs, oldTracked, oldMap, oldRun = ns.GetFarmRecommendations, ns.GetTrackedFarmTarget, ns.ShowFarmMap, ns.OpenRouteRun
    ns.GetFarmRecommendations = function() reads=reads+1; return {best=pick,rows={pick},bestBasis="route"} end
    ns.GetTrackedFarmTarget = function() return focus end
    ns.CanShowFarmMap = function() return true end
    ns.ShowFarmMap = function(t) assert(t==focus); maps=maps+1 end
    ns.OpenRouteRun = function(t) assert(t==focus); step=step+1 end
    overview:Refresh()
    assert(overview.hero.heading.text=="Tracked farm" and overview.hero.title.text==focus.name and overview.mapID==1442)
    assert(overview.route.title.text==pick.name)
    overview.hero.mapButton.scripts.OnClick()
    overview.hero.run.scripts.OnClick()
    assert(maps==1 and step==2)
    ns.GetArmedRouteID = function() return ns.GetFarmRouteID(focus) end
    overview.scripts.OnUpdate(overview,1)
    assert(overview.hero.heading.text=="Waiting for first route kill" and overview.hero.arm.text=="Cancel first-kill start")
    recorded = {itemID=3182,focusName=focus.name,focusCount=0,totalUnits=34,elapsed=1203,allKills=30}
    overview.scripts.OnUpdate(overview,1)
    assert(overview.hero.heading.text=="Recording now" and overview.hero.value.text=="0 looted")
    assert(overview.hero.basis.text:find("34 other items",1,true) and not overview.hero.arm:IsShown() and reads==1)
    recorded = nil
    ns.GetArmedRouteID = function() return nil end
    ns.GetFarmRecommendations, ns.GetTrackedFarmTarget, ns.ShowFarmMap, ns.OpenRouteRun = oldRecs, oldTracked, oldMap, oldRun
    ns.CanShowFarmMap = function() return false end
end
-- A discovered camp has no catalog item. The home actions still open the right loot or finish the run.
do
    local oldOpen, oldStop = ns.OpenRouteRun, ns.StopRouteRun
    recorded = {runID=20,routeID="camp:20",startMode="camp",name="Snapjaw · Old Dalaran Ruins",zone="Alterac Mountains",
        mapID=1416,x=19,y=52,allKills=3,totalUnits=2,elapsed=60,unknownItems=0,grossKnownPerHour=57000,
        lastLoot={name="Turtle Meat",count=2}}
    local opened
    ns.OpenRouteRun = function(t) opened = t end
    ns.StopRouteRun = function() recorded = nil end
    overview:Refresh()
    assert(overview.hero.title.text == recorded.name and overview.hero.value.text:find("5g 70s",1,true))
    assert(overview.hero.caption.text:find("19.0, 52.0",1,true) and overview.hero.basis.text:find("3 kills",1,true))
    assert(overview.hero.evidence.text == "Last loot: Turtle Meat ×2")
    overview.hero.open.scripts.OnClick()
    assert(opened == recorded and overview.hero.run.text == "Finish run")
    overview.hero.run.scripts.OnClick()
    assert(not recorded)
    ns.OpenRouteRun, ns.StopRouteRun = oldOpen, oldStop
end
-- The same saved run goes from unsold to a partial payment to a genuine zero after fees.
date = os.date
local saved = {runID=1, itemID=3182, name="Spider's Silk", elapsed=1200, finishedAt=1700000030,
    coin=0, level=36, allKills=30, items={{itemID=3182,name="Spider's Silk",count=2}}, totalUnits=2}
local cash = {knownNet=0,net=0,totalUnits=2,remainingUnits=2,attributedUnits=0,matchedFeeEvents=0,
    auctionCopper=0,vendorCopper=0,lostDeposits=0,unresolvedFeeEvents=0,unpricedSales=0,items={},mailedUnits=2}
ns.GetRouteRunHistory = function() return {saved} end
ns.GetFarmRunSettlements = function() return {byRunID={[1]=cash},byOwner={owner={[1]=cash}},meta={complete=true}} end
ns.GetFarmBankAccount = function() return {characters={owner={name="Farmer",runs={saved}}}} end
saved.estimatedKnownPerHour,saved.estimatedPriced = 1200,1
overview:Refresh()
assert(overview.last.detail.text:find("≥ 12s",1,true) and overview.last.info.text:find("2 awaiting match",1,true))
do
    local oldAccount, oldDraft, oldPayout = ns.GetFarmBankAccount, ns.GetBankDraftOptions, ns.OpenRunPayouts
    ns.GetFarmBankAccount = function() return oldAccount(),"bank" end
    ns.GetBankDraftOptions = function() return {self=true} end
    cash.bankSellers = {bank={soldUnits=1,inTransitUnits=0,heldUnits=1}}
    overview:Refresh()
    assert(overview.last.heading.text=="Latest mailed run" and overview.last.place.text:find("Farmer",1,true))
    assert(overview.last.detail.text:find("1 sold here",1,true))
    ns.OpenRunPayouts = function(report,owner) assert(report==saved and owner=="owner") end
    overview.last.open.scripts.OnClick()
    cash.bankSellers = {other=cash.bankSellers.bank}
    overview:Refresh()
    assert(overview.last.heading.text=="Latest run" and overview.latestOwner==nil)
    ns.GetFarmBankAccount, ns.GetBankDraftOptions, ns.OpenRunPayouts = oldAccount, oldDraft, oldPayout
end
ns.OpenRunJournal()
pages.runs.history.scripts.OnClick()
assert(pages.runs.rows[1].rate.text=="Awaiting sales" and not pages.runs.browse:IsShown())
ns.OpenFarmBankMail()
assert(pages.mail.rows[1].rightDetail.text=="Awaiting sales")
pages.mail.rows[1].scripts.OnClick(pages.mail.rows[1])
assert(ForeverFarmWatchPayoutFrame.actual.text=="Awaiting sales")
cash.knownNet,cash.net,cash.attributedUnits,cash.remainingUnits = 300,300,1,1
ns.RefreshRunPayoutsIfShown()
assert(ForeverFarmWatchPayoutFrame.actual.text=="9s 00c")
cash.knownNet,cash.net,cash.remainingUnits,cash.attributedUnits=0,0,0,2
ns.RefreshRunPayoutsIfShown()
assert(ForeverFarmWatchPayoutFrame.actual.text=="0c")
cash.net,cash.knownNet = nil,-40
local rate, state = ns.FarmPayoutRate(cash,1200)
assert(rate==-120 and state=="Confirmed portion")

-- Navigate a real grouped letter from the compact card, then drill into a
-- receipt owned by another character and return to the original letter list.
do
    local oldAccount,oldOptions,oldSettle = ns.GetFarmBankAccount,ns.GetBankDraftOptions,ns.GetFarmRunSettlements
    local oldTransfers,oldVisible,oldOpen = ns.GetBankMailTransfers,ns.IsFarmLetterVisible,ns.OpenRunPayouts
    local account = {characters={farmer={name="Scathe",runs={saved}},bank={name="Seethe",runs={}}},
        mail={parcels={{id=1,sentAt=1700000040}}}}
    local seller = {soldUnits=1,auctionCopper=300,vendorCopper=0,lostDeposits=5}
    local run = {owner="farmer",runID=1,items={{itemID=3182,bankSellers={bank=seller}}}}
    ns.GetFarmBankAccount=function() return account,"bank" end
    ns.GetBankDraftOptions=function() return {self=true,name="Seethe",minimum=75} end
    ns.IsFarmLetterVisible=function() return false end
    ns.GetBankMailTransfers=function() return {
        {sentOrder=1,itemID=3182,itemString="i:3182",name="Spider's Silk",quantity=2,key="a",from="farmer",to="bank"}} end
    ns.GetFarmRunSettlements=function() return {mailSources={a={{run=run,count=2}}}} end
    ns.HideFarmWorkspace()
    assert(summary.mail:IsShown() and summary.mail.text=="1 letter needs review" and summary.mailTab=="attention")
    summary.mail.scripts.OnClick()
    local mail = pages.mail
    assert(mail.rows[1].title.text=="Scathe → Seethe" and mail.rows[1].right.text=="Pickup unverified")
    mail.rows[1].scripts.OnClick(mail.rows[1])
    assert(mail.back:IsShown() and mail.rows[1].right.text=="Open run payout")
    assert(mail.rows[1].middleDetail.text:find("1 sold by Seethe",1,true))
    local opened
    ns.OpenRunPayouts=function(report,owner) assert(report==saved and owner=="farmer"); opened=true end
    mail.rows[1].scripts.OnClick(mail.rows[1])
    assert(opened)
    mail.back.scripts.OnClick()
    assert(not mail.back:IsShown() and mail.rows[1].right.text=="Pickup unverified")
    local oldPrepared=ns.GetPreparedFarmMailPreview
    ns.GetPreparedFarmMailPreview=function() return {to="Seethe",queue={{}},minimum=75,review={
        {name="Heavy Stone",itemID=2838,count=5,action="Keep",reason="Reserved for Darkmoon",basis="TSM region",rate=0.8}}} end
    ns.OpenFarmBankMail("draft")
    assert(mail.description.text:find("Prepared for Seethe",1,true) and mail.rows[1].middleDetail.text=="Reserved for Darkmoon")
    assert(mail.rows[1].right.text=="80%" and mail.rows[1].rightDetail.text=="TSM region")
    ns.GetPreparedFarmMailPreview=oldPrepared
    ns.GetFarmBankAccount,ns.GetBankDraftOptions,ns.GetFarmRunSettlements=oldAccount,oldOptions,oldSettle
    ns.GetBankMailTransfers,ns.IsFarmLetterVisible,ns.OpenRunPayouts=oldTransfers,oldVisible,oldOpen
    ns.OpenFarmBankMail("runs")
end

-- Open the real selling page from the sidebar, exercise paging and refresh the data.
assert(loadfile("WhatSellsView.lua"))("ForeverFarmWatch", ns)
GetServerTime = function() return 10000 end
local loads = 0
ns.ReadFarmSellHistory = function() loads=loads+1; return {},true end
ns.GetFarmSellRanking = function(scope)
    local list = {}
    if scope=="history" then
        for i=1,9 do list[i]={name="Item "..i, rate=0.82, basis="Your auctions", personal={sold=82,total=100,days=3}} end
    end
    return list, {}
end
window.nav.sells.scripts.OnClick()
assertPage("sells")
local sales = pages.sells
assert(sales.lines[1].rate.text=="82%" and sales.lines[1].sample.text:find("82 sold / 100",1,true))
sales.next.scripts.OnClick()
assert(sales.lines[1].name.text=="Item 9" and not sales.lines[2]:IsShown())
sales.search:SetText("ITEM 4")
assert(sales.lines[1].name.text=="Item 4" and not sales.next.enabled)
sales.search:SetText("")
sales.tabs.bags.scripts.OnClick()
assert(sales.empty:IsShown() and sales.empty.text:find("bags") and loads==1)
sales.scripts.OnEvent(sales,"BAG_UPDATE_DELAYED")
window.nav.runs.scripts.OnClick()
window.nav.sells.scripts.OnClick()
assert(loads==2)
assert(loadfile("AuctionWatchView.lua"))("ForeverFarmWatch", ns)
local book
ns.GetAuctionWatchBook = function() return book end
ns.CompareAuctionWatch = function() end
window.nav.watch.scripts.OnClick()
assertPage("watch")
local watch = pages.watch
assert(watch.stamp.text=="No visits yet" and watch.empty:IsShown())
book = { visits={{id=1,opened=9000,total=3,sampled=1,failed=0,status="Left AH",seller="Seethe",
    quotes={[3182]={name="Spider's Silk",origin="Recorded loot",levels={{135,4}},units=6,partial=true}}}} }
ns.RefreshAuctionWatchView()
assert(watch.rows[1].name.text=="Spider's Silk" and watch.rows[1].qty.text=="4 at low · 6 seen+")
assert(watch.rows[1].sale.text=="Awaiting ledger")
assert(watch.rows[1].map.destination.itemID==3182 and watch.rows[1].map.text=="Farm map")
watch.search:SetText("cloth")
assert(watch.empty:IsShown())
window.nav.recipes.scripts.OnClick()
assertPage("recipes")
local sources=pages.recipes
assert(sources.empty:IsShown() and sources.empty.text:find("OneForAll"))
local chosen
local vest=craft.recipe
vest.ri,vest.rn,vest.src=999,"Pattern: Crimson Silk Vest",{v={{41,"Merchant","Feralas",1444,75.5,43.8,fac="AH"}}}
local shawl={s=50,n="Unlearned Shawl",ri=60,src={d={{10,"Sentinel","Duskwood"}}}}
OneForAll={PROFESSION_RECIPES={Tailoring={vest,shawl}},MAP_IDS={Duskwood=1431}}
ns.CanShowFarmMap = function() return true end
ns.ShowFarmMap = function(pin) chosen=pin; return true end
ns.GetProfessionCrafts=function() return result end
window.nav.craft.scripts.OnClick()
card.chooser.options[9].scripts.OnClick()
assert(card.detail.source:IsShown())
card.detail.source.scripts.OnClick()
assertPage("recipes")
assert(sources.detail.name.text=="Pattern: Crimson Silk Vest" and sources.detail.lines[1].where.text:find("75.5, 43.8",1,true))
sources.detail.lines[1].map.scripts.OnClick(sources.detail.lines[1].map)
assert(chosen.mapID==1444 and chosen.x==75.5 and chosen.y==43.8)
sources.modes.Drop.scripts.OnClick()
sources.search:SetText("duskwood")
assert(sources.recipes[1].name.text=="Unlearned Shawl" and sources.detail.lines[1].map.text=="Zone map")
sources.detail.lines[1].map.scripts.OnClick(sources.detail.lines[1].map)
assert(chosen.mapID==1431 and not chosen.x and not chosen.y)
sources.modes.Vendor.scripts.OnClick()
assert(sources.empty:IsShown() and not sources.detail:IsShown())
-- Open the prize planner by slash command, browse a farm, and track it only on request.
assert(loadfile("Darkmoon.lua"))("ForeverFarmWatch", ns)
assert(loadfile("DarkmoonView.lua"))("ForeverFarmWatch", ns)
C_DateAndTime={GetCurrentCalendarTime=function() return {year=2026,month=12,monthDay=7,hour=12} end}
C_CurrencyInfo={GetCurrencyInfo=function() return {quantity=0} end}
C_Reputation={GetFactionDataByID=function() return {currentStanding=0} end}
C_Item={GetItemCount=function() return 0 end}
ns.GetTrackedItemID=function() return tracked end
ns.ToggleTracking=function(hunt) tracked=hunt.itemID end
SlashCmdList.FOREVERFARMWATCH("faire")
assertPage("faire")
local faire=pages.faire
assert(faire.hunt.itemID==5117 and faire.when.text:find("Mulgore",1,true))
faire.nextPrize.scripts.OnClick()
assert(faire.prize.text=="Lesser Darkmoon Prize" and faire.step.text:find("Collect 5",1,true))
faire.hunts[2].scripts.OnClick()
assert(faire.hunt.itemID==11407 and not ns.GetCharacterSettings().darkmoonHunt)
recorded={itemID=3182}
faire.track.scripts.OnClick()
assert(faire.step.text:find("Finish your current run",1,true) and not ns.GetCharacterSettings().darkmoonHunt)
recorded=nil
faire.track.scripts.OnClick()
assert(tracked==11407 and ns.GetCharacterSettings().darkmoonHunt==11407)
assert(faire.handin.destination.name=="Yebb Neblegear" and faire.redeem.destination.name=="Gelvas Grimegate")
faire.hunts[7].scripts.OnClick()
assert(faire.handin.destination.name=="Kerri Hicks" and faire.handin.destination.x==38.6)
assert(faire.step.text:find("63 more Heavy Stone",1,true) and faire.step.text:find("21 × Heavy Grinding Stone",1,true))
UnitFactionGroup=function() return "Horde" end
C_Item.GetItemCount=function(id) return id==13545 and 12 or 0 end
ns.OpenFarmWatchItem(13545)
assert(catalog.handin.destination.name=="Jinar'Zillen" and catalog.bagCount.text:find("2 turn-ins ready",1,true))
ns.OpenFarmWatchItem(8483)
assert(catalog.handin.destination.x==52.4 and catalog.reason.text:find("Care Package",1,true))
assert(catalog.bagCount.text:find("turn-in at level 40",1,true))
ns.OpenFarmWatchItem(3182)
assert(not catalog.handin:IsShown())
UnitFactionGroup=function() return "Alliance" end
for _,farm in ipairs(ns.GetFarmCatalog()) do assert(farm.itemID~=13545 and farm.itemID~=4724) end
local quotes = {[4402]=1000,[8498]=500000}
ns.GetTSMBuyout = function(id) return quotes[id] end
ns.GetFarmSaleSources=function() return {regionPrice=69900,regionRate=0.649} end
ns.OpenFarmWatchItem(6367)
assert(catalog.detailTitle.text=="Big Iron Fishing Pole" and catalog.marketValue.text:find("64.9%",1,true))
assert(catalog.reason.text:find("1.6%",1,true) and not catalog.yieldControls:IsShown())
ns.OpenFarmWatchItem(8498)
assert(catalog.detailTitle.text=="Tiny Emerald Whelpling" and catalog.reason.text:find("Rare drops",1,true))
assert(catalog.breakdown.text=="Drop odds & value")
local target=catalog.breakdown.target
local function near(a,b) return math.abs(a-b)<0.000001 end
local estimate=ns.EstimateFarmYield(target,20)
assert(near(estimate.ordinaryPerHour,20*547/5799*1000) and near(estimate.rarePerHour,20*3/5799*500000))
assert(near(estimate.perHour,estimate.ordinaryPerHour+estimate.rarePerHour))
quotes[8498]=nil
estimate=ns.EstimateFarmYield(target,20)
assert(estimate.ordinaryPerHour and not estimate.rarePerHour and not estimate.perHour)
quotes[4402], quotes[8498]=nil,500000
estimate=ns.EstimateFarmYield(target,20)
assert(not estimate.ordinaryPerHour and estimate.rarePerHour and not estimate.perHour)
local lines={}
GameTooltip.SetOwner=function() end
GameTooltip.SetText=function() end
GameTooltip.AddLine=function(_,s) lines[#lines+1]=s end
GameTooltip.Show=function() end
catalog.breakdown.scripts.OnEnter(catalog.breakdown)
local tooltip=table.concat(lines,"\n")
assert(tooltip:find("0.052% per looted mob",1,true) and tooltip:find("1.0% chance in 20 loots",1,true) and tooltip:find("64.9%",1,true))
print("Farm workspace passed")
