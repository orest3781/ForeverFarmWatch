local _, ns = ...
local panel

local function label(parent,font,x,y,w,h)
    local f=parent:CreateFontString(nil,"OVERLAY",font)
    f:SetPoint("TOPLEFT",x,-y)
    f:SetSize(w,h)
    f:SetJustifyH("LEFT")
    f:SetJustifyV("TOP")
    return f
end
local function button(parent,title,x,y,w,click)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetPoint("TOPLEFT",x,-y)
    b:SetSize(w,24)
    b:SetText(title)
    b:SetScript("OnClick",click)
    return b
end

local function nextStep(p,hunt,prize,player)
    if p.gap==0 then
        if player.level and player.level<prize.level then return "Tickets ready. Redeem at level "..prize.level.."." end
        return "Tickets ready. Visit Gelvas while the Faire is open to claim your prize."
    end
    if player.voucher then
        return "Give your Free Ticket Voucher to Gelvas for 5 tickets. Your farm target updates when the tickets arrive."
    end
    if p.locked then return p.locked..". Choose another farm or plan ahead." end
    local craft=hunt.craft
    local npc=craft and craft.npc or "Yebb"
    if p.uncertain then return "Check eligibility with "..npc..". Your level or Faire reputation is unavailable." end
    if not p.gap then return "Waiting for your ticket balance. Open the Currency tab to check your tickets." end
    if not p.toFarm then return "Waiting for your carried bag counts." end
    local remaining=p.gap-p.planBatches*hunt.tickets
    local steps={}
    if p.toFarm>0 then steps[#steps+1]=("Collect %d more %s."):format(p.toFarm,hunt.name) end
    if craft and p.toCraft>0 then
        steps[#steps+1]=("Have a blacksmith make %d × %s."):format(p.toCraft,craft.name)
    end
    local amount=p.planBatches*hunt.batch/(craft and craft.perItem or 1)
    steps[#steps+1]=("Give %s %d × %s in %d turn-in%s."):format(npc,amount,craft and craft.name or hunt.name,p.planBatches,p.planBatches==1 and "" or "s")
    local plan=table.concat(steps," ")
    if remaining>0 then plan=plan..(" Plan another source for at least %d more tickets."):format(remaining) end
    return plan
end

local function refresh()
    local db=ns.GetCharacterSettings()
    local player=ns.GetDarkmoonCharacter()
    local prize=ns.GetDarkmoonPrize()
    local place,when,_,date=ns.GetDarkmoonWindow()
    panel.when:SetText(place and (place.." · "..(when or ("Opens %04d-%02d-%02d"):format(date[1],date[2],date[3]))) or "Faire dates unavailable")
    panel.prize:SetText(prize.name)
    panel.balance:SetText(("%s / %d tickets  ·  Prize level %d"):format(player.tickets or "?",prize.cost,prize.level))
    panel.bar:SetMinMaxValues(0,prize.cost)
    panel.bar:SetValue(math.min(player.tickets or 0,prize.cost))
    local preferred, best, bestScore
    for i,hunt in ipairs(ns.DarkmoonHunts) do
        local row=panel.hunts[i]
        local progress=ns.GetDarkmoonProgress(hunt,prize,player)
        row.progress=progress
        local route=ns.routes[hunt.itemID]
        local low,high=ns.GetFarmMobLevelRange(hunt)
        row.name:SetText(hunt.name)
        local status=progress.locked and (player.level and player.level<hunt.level and (" · turn-in Lv "..hunt.level) or " · tier closed") or ""
        if hunt.craft then
            row.rule:SetText(("%d crafted for %d tickets  ·  %s raw / %s crafted%s"):format(hunt.batch/hunt.craft.perItem,hunt.tickets,progress.count or "?",progress.finished or "?",status))
        else
            row.rule:SetText(("%d for %d tickets  ·  %s in bags%s"):format(hunt.batch,hunt.tickets,progress.count or "?",status))
        end
        row.map:SetDestination(route and {itemID=hunt.itemID,mapID=route.mapID,name=route.name},"Map")
        row.camp:SetText((low and ("Lv %d–%d  ·  "):format(low,high) or (ns.FarmLevelLabel(hunt) or "").."  ·  ")..(route and route.name or ""))
        if db.darkmoonChoice==hunt.itemID then preferred=i end
        -- Prefer an eligible, already-carried batch, then a hunt within the player's level.
        local score=hunt.tickets
        if high and player.level and high<=player.level then score=score+100 end
        if high and player.level and high>player.level then score=score-high end
        if progress.batches and progress.batches>0 then score=score+200 end
        if progress.locked then score=score-1000 end
        if not bestScore or score>bestScore then best,bestScore=i,score end
    end
    local index=preferred or best
    local hunt=ns.DarkmoonHunts[index]
    local p=panel.hunts[index].progress
    panel.hunt=hunt
    for i,row in ipairs(panel.hunts) do row.mark:SetShown(i==index) end
    panel.selected:SetText(hunt.name.."  ·  "..hunt.tickets.." tickets per turn-in")
    panel.step:SetText(nextStep(p,hunt,prize,player))
    if db.darkmoonClaim==prize.id then panel.step:SetText("Prize claimed. Choose another prize or track this one again.") end
    local rule=hunt.cutoff and ("Available below %d Neutral reputation. Batch limits assume 100 reputation per turn-in."):format(hunt.cutoff)
        or "The high-tier repeat quest continues to award tickets after reputation gains end."
    panel.limit:SetText(("%sTurn-in level %d. %s"):format(hunt.craft and hunt.craft.skill..". " or "",hunt.level,rule))
    local tracked=ns.GetTrackedItemID()==hunt.itemID and db.darkmoonHunt==hunt.itemID
    panel.track:SetText(tracked and "Stop prize tracking" or "Track prize farm")
    panel.track:SetEnabled(tracked or (not p.locked and p.gap~=0))
    local handin,redeem=ns.GetDarkmoonFairMaps(place,hunt)
    panel.handin:SetDestination(handin,(hunt.craft and hunt.craft.npc or "Yebb").." · turn in")
    panel.redeem:SetDestination(redeem,"Gelvas · prizes")
end

local function changePrize(delta)
    local _,index=ns.GetDarkmoonPrize()
    local prizes=ns.DarkmoonPrizes
    ns.GetCharacterSettings().darkmoonPrize=prizes[(index-1+delta)%#prizes+1].id
    ns.GetCharacterSettings().darkmoonClaim=nil
    if ns.RefreshDarkmoonTracker then ns.RefreshDarkmoonTracker() end
    refresh()
end

local function track()
    local db=ns.GetCharacterSettings()
    local hunt=panel.hunt
    local tracked=ns.GetTrackedItemID()
    if tracked==hunt.itemID and db.darkmoonHunt==tracked then
        db.darkmoonHunt=nil
        ns.RefreshDarkmoonTracker()
    else
        local active=ns.GetActiveRouteRun()
        if active and not ns.IsSameFarmRoute(active,hunt.itemID) then
            panel.step:SetText("Finish your current run before tracking a different camp. You can still preview this farm on the map.")
            return
        end
        local armed=ns.GetArmedRouteID()
        if armed and armed~=ns.GetFarmRouteID(hunt) then
            panel.step:SetText("Another camp is waiting for its first kill. Cancel that start before switching the tracked farm.")
            return
        end
        db.darkmoonHunt=hunt.itemID
        db.darkmoonClaim=nil
        if tracked~=hunt.itemID then ns.ToggleTracking(hunt) else ns.RefreshDarkmoonTracker() end
    end
    refresh()
end

local function create()
    panel=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
    panel:Hide()
    panel:SetSize(684,505)
    label(panel,"GameFontNormalLarge",12,10,300,25):SetText("Darkmoon prizes")
    panel.when=label(panel,"GameFontHighlight",348,13,325,24)
    panel.prize=label(panel,"GameFontNormalLarge",13,51,452,27)
    panel.previousPrize=button(panel,"Previous prize",448,45,108,function() changePrize(-1) end)
    panel.nextPrize=button(panel,"Next prize",561,45,108,function() changePrize(1) end)
    panel.balance=label(panel,"GameFontHighlight",13,80,655,20)
    local bar=CreateFrame("StatusBar",nil,panel)
    bar:SetPoint("TOPLEFT",13,-103)
    bar:SetSize(653,8)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(0.85,0.68,0.31)
    local back=bar:CreateTexture(nil,"BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.20,0.21,0.17)
    panel.bar=bar
    label(panel,"GameFontNormal",13,118,310,20):SetText("Choose a farm")
    label(panel,"GameFontNormal",346,118,312,20):SetText("Farming route")
    panel.hunts={}
    for i,hunt in ipairs(ns.DarkmoonHunts) do
        local row=CreateFrame("Button",nil,panel)
        row:SetPoint("TOPLEFT",12,-139-(i-1)*33)
        row:SetSize(655,32)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
        row.mark=row:CreateTexture(nil,"BACKGROUND")
        row.mark:SetAllPoints()
        row.mark:SetColorTexture(0.16,0.28,0.22)
        row.name=label(row,"GameFontHighlight",6,1,318,17)
        row.rule=label(row,"GameFontHighlightSmall",6,16,326,16)
        row.camp=label(row,"GameFontHighlightSmall",334,6,245,28)
        row.map=ns.CreateFarmMapButton(row,592,6,60)
        row:SetScript("OnClick",function()
            ns.GetCharacterSettings().darkmoonChoice=hunt.itemID
            refresh()
        end)
        panel.hunts[i]=row
    end
    panel.selected=label(panel,"GameFontNormal",13,374,650,22)
    panel.step=label(panel,"GameFontHighlight",13,400,650,40)
    panel.limit=label(panel,"GameFontHighlightSmall",13,443,655,29)
    panel.track=button(panel,"Track prize farm",12,477,154,track)
    panel.handin=ns.CreateFarmMapButton(panel,350,477,154)
    panel.redeem=ns.CreateFarmMapButton(panel,510,477,156)
    panel:SetScript("OnShow",function(self)
        for _,event in ipairs({"BAG_UPDATE_DELAYED","CURRENCY_DISPLAY_UPDATE","UPDATE_FACTION","PLAYER_LEVEL_UP","PLAYER_ENTERING_WORLD","QUEST_TURNED_IN"}) do
            self:RegisterEvent(event)
        end
        refresh()
    end)
    panel:SetScript("OnEvent",refresh)
    panel:SetScript("OnHide",function(self) self:UnregisterAllEvents() end)
    ns.DockFarmPanel("faire",panel)
end

function ns.OpenDarkmoonPrizes()
    if not panel then create() end
    ns.ActivateFarmWorkspacePage("faire")
    if panel:IsShown() then refresh() else panel:Show() end
end

function ns.RefreshDarkmoonView()
    if panel and panel:IsVisible() then refresh() end
end
