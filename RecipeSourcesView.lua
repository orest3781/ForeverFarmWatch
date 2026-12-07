local _, ns = ...
local panel, catalog, missing, selected
local words, mode, page, sourcePage = {}, "All", 1, 1
local PAGE, SOURCES = 8, 5
local function label(parent,font,x,y,width,height)
    local f=parent:CreateFontString(nil,"OVERLAY",font)
    f:SetPoint("TOPLEFT",x,-y)
    f:SetSize(width,height)
    f:SetJustifyH("LEFT")
    f:SetJustifyV("TOP")
    return f
end
local function button(parent,text,x,y,w,click)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetSize(w,24)
    b:SetPoint("TOPLEFT",x,-y)
    b:SetText(text)
    b:SetScript("OnClick",click)
    return b
end

local function detail(entry,locations)
    local card=panel.detail
    card:SetShown(entry ~= nil)
    if not entry then return end
    local r=entry.recipe
    card.name:SetText(r.rn or r.n)
    local known=OneForAllCharDB and OneForAllCharDB.professions and OneForAllCharDB.professions[entry.profession]
    local info={entry.profession}
    if entry.side then info[#info+1]=entry.side end
    if r.req then info[#info+1]="Skill "..r.req end
    if known and known.known and known.known[r.s] then info[#info+1]="Learned" end
    card.info:SetText(table.concat(info,"  ·  "))
    card.notes:SetText(entry.notes)
    local pages=math.max(1,math.ceil(#locations/SOURCES))
    sourcePage=math.min(sourcePage,pages)
    for i,line in ipairs(card.lines) do
        local loc=locations[(sourcePage-1)*SOURCES+i]
        line:SetShown(loc ~= nil)
        if loc then
            line.title:SetText(loc.kind.." · "..(loc.name or "Unknown NPC")..(loc.side and "  ("..loc.side..")" or ""))
            local where=loc.zone and loc.zone ~= "" and loc.zone or "Location unknown"
            if loc.pin then
                if loc.entrance then where=where.." · Entrance in "..loc.pin.zone end
                where=where..("  (%.1f, %.1f)"):format(loc.pin.x,loc.pin.y)
            end
            line.where:SetText(where)
            line.map.pin=loc.pin
            line.map:SetShown(loc.pin ~= nil and type(OneForAll.ShowOnMap)=="function")
            line.map:SetText(loc.entrance and "Entrance" or "Map")
        end
    end
    card.prev:SetShown(pages>1)
    card.next:SetShown(pages>1)
    card.prev:SetEnabled(sourcePage>1)
    card.next:SetEnabled(sourcePage<pages)
    card.count:SetText(#locations>0 and ("%d locations  ·  %d / %d"):format(#locations,sourcePage,pages) or "")
end

local function draw()
    local matches={}
    for _,entry in ipairs(catalog or {}) do
        local locations=ns.MatchRecipeLocations(entry,mode,words)
        if locations then
            matches[#matches+1]={entry=entry,locations=locations}
            if entry==selected then page=math.ceil(#matches/PAGE) end
        end
    end
    local pages=math.max(1,math.ceil(#matches/PAGE))
    page=math.min(page,pages)
    local first=(page-1)*PAGE+1
    local pick=matches[first]
    for i,row in ipairs(panel.recipes) do
        local match=matches[first+i-1]
        local entry=match and match.entry
        row.entry=entry
        row:SetShown(entry ~= nil)
        if entry then
            if entry==selected then pick=match end
            row.name:SetText(entry.recipe.n)
            row.prof:SetText(entry.profession)
        end
    end
    for _,row in ipairs(panel.recipes) do row.mark:SetShown(pick~=nil and row.entry==pick.entry) end
    panel.prev:SetEnabled(page>1)
    panel.next:SetEnabled(page<pages)
    panel.count:SetText(("%d / %d · %d recipes"):format(page,pages,#matches))
    for key,b in pairs(panel.modes) do b:SetEnabled(mode~=key) end
    panel.empty:SetShown(not pick)
    panel.empty:SetText(missing or "No matching recipes. Try another source or search term.")
    detail(pick and pick.entry,pick and pick.locations)
end

local function changePage(delta)
    page,selected,sourcePage=page+delta,nil,1
    draw()
end
local function showMap(b)
    if not b.pin or not OneForAll or not OneForAll.ShowOnMap then return end
    if InCombatLockdown and InCombatLockdown() then
        print("Farm Watch · Open the recipe map after combat.")
        return
    end
    OneForAll:ShowOnMap(b.pin)
    if WorldMapFrame and WorldMapFrame:IsShown() then ns.HideFarmWorkspace() end
end
local function create()
    panel=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
    panel:Hide()
    panel:SetSize(684,510)
    label(panel,"GameFontNormalLarge",12,12,300,25):SetText("Recipe sources")
    panel.search=ns.CreateFarmSearch(panel,313,"Search recipe, profession, NPC or zone",function(query)
        words,selected,page,sourcePage=query,nil,1,1
        draw()
    end)
    panel.search:SetPoint("TOPLEFT",359,-12)
    panel.modes={}
    for i,key in ipairs({"All","Vendor","Drop"}) do
        panel.modes[key]=button(panel,({All="All recipe items",Vendor="Vendors",Drop="Drops"})[key],
            12+(i-1)*108,47,102,function()
                mode,selected,page,sourcePage=key,nil,1,1
                draw()
            end)
    end
    panel.recipes={}
    for i=1,PAGE do
        local row=CreateFrame("Button",nil,panel)
        row:SetPoint("TOPLEFT",12,-89-(i-1)*45)
        row:SetSize(225,43)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
        row.mark=row:CreateTexture(nil,"BACKGROUND")
        row.mark:SetAllPoints()
        row.mark:SetColorTexture(0.16,0.28,0.21)
        row.name=label(row,"GameFontHighlight",5,2,215,26)
        row.prof=label(row,"GameFontDisableSmall",5,29,215,14)
        row:SetScript("OnClick",function(b) selected,sourcePage=b.entry,1; draw() end)
        panel.recipes[i]=row
    end
    panel.prev=button(panel,"Prev",12,460,48,function() changePage(-1) end)
    panel.count=label(panel,"GameFontHighlightSmall",65,465,122,22)
    panel.next=button(panel,"Next",187,460,51,function() changePage(1) end)
    panel.empty=label(panel,"GameFontHighlight",254,91,412,60)
    local card=CreateFrame("Frame",nil,panel)
    panel.detail=card
    card:SetPoint("TOPLEFT",246,-87)
    card:SetSize(430,410)
    local bg=card:CreateTexture(nil,"BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.076,0.122,0.100)
    card.name=label(card,"GameFontNormalLarge",12,9,405,42)
    card.info=label(card,"GameFontHighlightSmall",12,56,405,20)
    card.notes=label(card,"GameFontHighlightSmall",12,79,405,49)
    card.lines={}
    for i=1,SOURCES do
        local line=CreateFrame("Frame",nil,card)
        line:SetPoint("TOPLEFT",12,-133-(i-1)*47)
        line:SetSize(407,46)
        line.title=label(line,"GameFontNormal",0,0,337,20)
        line.where=label(line,"GameFontHighlightSmall",0,20,337,26)
        line.map=button(line,"Map",341,3,64,showMap)
        card.lines[i]=line
    end
    card.count=label(card,"GameFontHighlightSmall",12,380,240,20)
    card.prev=button(card,"Prev",281,374,60,function() sourcePage=sourcePage-1; draw() end)
    card.next=button(card,"Next",352,374,62,function() sourcePage=sourcePage+1; draw() end)
    ns.DockFarmPanel("recipes",panel)
end

function ns.OpenFarmRecipeSources(profession,spell)
    if not panel then create() end
    if not catalog or #catalog==0 then catalog,missing=ns.GetFarmRecipeSourceCatalog() end
    if profession then
        mode="All"
        panel.search:SetText(profession)
        for _,entry in ipairs(catalog) do
            if entry.profession==profession and entry.recipe.s==spell then selected=entry; break end
        end
    end
    ns.ActivateFarmWorkspacePage("recipes")
    panel:Show()
    draw()
end
