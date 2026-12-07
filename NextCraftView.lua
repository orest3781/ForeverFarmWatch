local _, ns = ...
local panel, result, unavailable, selected
local filter, listPage, materialPage = "skill", 1, 1
local listSize, materialSize = 8, 4
local words = {}
local profession, guideMode = "Tailoring", false
local chooseProfession, refresh
local filters = {{"skill", "Skill-ups"}, {"ready", "From my bags"}, {"all", "All learned"}}

local function label(parent, font, x, y, width, height)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetPoint("TOPLEFT", x, -y)
    text:SetSize(width, height)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    return text
end

local function button(parent, caption, x, y, width, action)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetPoint("TOPLEFT", x, -y)
    b:SetText(caption)
    b:SetScript("OnClick", action)
    return b
end

local function fill(parent, r, g, b)
    local tex = parent:CreateTexture(nil, "BACKGROUND")
    tex:SetAllPoints()
    tex:SetColorTexture(r, g, b, 1)
    return tex
end

local emptyLabels = {
    skill = "No confirmed skill-up recipes at this rank. Choose All learned to see your other crafts.",
    ready = "Every learned recipe needs more materials. Choose Skill-ups or All learned to see what is missing.",
    all = "Open your profession window to update your learned recipes.",
}

local function matchingRecipes(plans)
    if #words == 0 then return plans end
    local matches = {}
    for _, plan in ipairs(plans) do
        if not plan.searchText then
            local names = {plan.recipe.n}
            for _, row in ipairs(plan.rows) do names[#names + 1] = row.name end
            plan.searchText = table.concat(names, " "):lower()
        end
        if ns.MatchesFarmSearch(plan.searchText, words) then matches[#matches + 1] = plan end
    end
    return matches
end

function ns.FormatCraftReceipt(receipt)
    local profession = receipt.profession or "Tailoring"
    local skill = "Skill change unavailable"
    if receipt.beforeRank and receipt.afterRank then
        skill = receipt.beforeRank == receipt.afterRank and ("%s %d · No skill gain"):format(profession, receipt.afterRank)
            or ("%s %d → %d"):format(profession, receipt.beforeRank, receipt.afterRank)
    end
    return ("Last craft · %s  ·  %s"):format(receipt.name, skill)
end

local function draw()
    local recipes = matchingRecipes(result and result[filter] or {})
    if selected then
        for i, entry in ipairs(recipes) do
            if entry.recipe.s == selected then listPage = math.ceil(i / listSize); break end
        end
    end
    local pages = math.max(1, math.ceil(#recipes / listSize))
    listPage = math.min(listPage, pages)
    local first = (listPage - 1) * listSize + 1
    local pick = recipes[first]
    local pin = ns.GetCharacterSettings().craftPin
    local db = ns.GetCharacterSettings()
    local receipts = db.professionReceipts
    if profession == "Tailoring" then receipts = db.craftReceipts end
    local last
    for _, receipt in ipairs(receipts or {}) do
        if (receipt.profession or "Tailoring") == profession then last = receipt; break end
    end
    panel.receipt:SetShown(last ~= nil)
    if last then panel.receipt:SetText(ns.FormatCraftReceipt(last)) end
    local sameProfession = pin and (pin.profession or "Tailoring") == profession
    local missingPin = sameProfession and filter == "all" and selected == pin.spellID
    for index = first, math.min(first + listSize - 1, #recipes) do
        if recipes[index].recipe.s == selected then pick, missingPin = recipes[index], false end
    end
    if missingPin then pick = nil end
    for i, control in ipairs(panel.filters) do
        local key, caption = unpack(filters[i])
        control:SetText(result and ("%s (%d)"):format(caption, #matchingRecipes(result[key])) or caption)
        control:SetEnabled(result ~= nil and filter ~= key)
    end
    for i, row in ipairs(panel.recipes) do
        local plan = recipes[first + i - 1]
        row.plan = plan
        row:SetShown(plan ~= nil)
        if plan then
            row.active:SetShown(plan == pick)
            row.name:SetText(plan.recipe.n)
            row.state:SetText(plan.status)
        end
    end
    panel.pinJump:SetShown(pin ~= nil)
    panel.pinJump:SetEnabled(pin ~= nil)
    panel.clearPin:SetShown(sameProfession and (not pick or pick.recipe.s ~= pin.spellID) or false)
    panel.empty:SetText(unavailable or (missingPin and "Pinned recipe unavailable. Open your profession window to refresh it, or unpin the craft.")
        or (#words > 0 and "No matching recipes here. Try All learned or clear the search.") or emptyLabels[filter])
    panel.empty:SetShown(pick == nil)
    panel.detail:SetShown(pick ~= nil)
    panel.prev:SetEnabled(listPage > 1)
    panel.next:SetEnabled(listPage < pages)
    panel.page:SetText(("%d / %d"):format(listPage, pages))
    panel.guide:SetShown(guideMode)
    panel.search:SetShown(not guideMode)
    for _, control in ipairs(panel.filters) do control:SetShown(not guideMode) end
    panel.prev:SetShown(not guideMode)
    panel.next:SetShown(not guideMode)
    panel.page:SetShown(not guideMode)
    if guideMode then panel.empty:Hide(); panel.detail:Hide(); return end
    if not pick then return end
    local card = panel.detail
    card.pick = pick
    card.source:SetShown(pick.recipe.ri ~= nil or pick.recipe.src ~= nil)
    card.pin:SetText(pin and (pin.spellID == pick.recipe.s and "Unpin craft" or "Replace pin") or "Pin craft")
    local getIcon = C_Item and C_Item.GetItemIconByID or GetItemIcon
    card.icon:SetTexture(pick.recipe.ic or (pick.recipe.i and getIcon and getIcon(pick.recipe.i)) or "Interface\\Icons\\INV_Misc_Book_09")
    card.name:SetText(pick.recipe.n)
    local output = pick.recipe.c and pick.recipe.c > 1 and ("   ·   Makes %d"):format(pick.recipe.c) or ""
    card.status:SetText(pick.difficulty .. "   ·   " .. pick.status .. output)
    local materialPages = math.max(1, math.ceil(#pick.rows / materialSize))
    materialPage = math.min(materialPage, materialPages)
    for i, line in ipairs(card.rows) do
        local entry = pick.rows[(materialPage - 1) * materialSize + i]
        line:SetShown(entry ~= nil)
        if entry then
            line.name:SetText(entry.name)
            line.count:SetText(("%d / %d"):format(entry.have, entry.need))
            if entry.equipped then line.count:SetText("Equipped") end
            if entry.equipped or entry.have >= entry.need then line.count:SetTextColor(0.67, 0.88, 0.74)
            else line.count:SetTextColor(1, 0.81, 0.53) end
            line.action:SetWidth(entry.routeID and 237 or entry.destination and 308 or 390)
            line.action:SetText(entry.action)
            line.route.itemID = entry.routeID
            line.route:SetShown(entry.routeID ~= nil)
            line.map:SetDestination(entry.destination)
        end
    end
    card.prev:SetShown(materialPages > 1)
    card.next:SetShown(materialPages > 1)
    card.prev:SetEnabled(materialPage > 1)
    card.next:SetEnabled(materialPage < materialPages)
    card.page:SetText(materialPages > 1 and ("%d / %d"):format(materialPage, materialPages) or "")
end

local function showChooser()
    local ranks, observed, rogue = ns.ProfessionRanks()
    for _, b in ipairs(panel.chooser.options) do
        local r = ranks[b.profession]
        b:SetShown(b.profession ~= "Lockpicking" or rogue or r ~= nil)
        b:SetText(b.profession .. "   ·   " .. (r and ("%d / %d"):format(r[1],r[2]) or observed and "Not learned" or "Loading"))
    end
    panel.chooser:Show()
end

refresh = function()
    if panel.chooser:IsShown() then showChooser(); return end
    local rank, cap = ns.GetProfessionRank(profession)
    panel.rank:SetText(rank and ("%s %d / %d"):format(profession, rank, cap) or profession)
    guideMode = ns.IsGatheringProfession(profession) and (profession ~= "Mining" or not panel.smelting) or not rank
    panel.switch:SetShown(profession == "Mining" and rank ~= nil)
    panel.switch:SetText(guideMode and "Smelting recipes" or "Gathering guide")
    if guideMode then
        result, unavailable = nil, nil
        local guide = panel.guide
        guide.heading:SetText(rank and (profession .. " leveling") or cap)
        local body, locations
        if cap ~= "Waiting for profession information." then body, locations = ns.GetProfessionGuide(profession,rank,cap) end
        guide.body:SetText(body or "")
        locations = locations or {}
        local mapPages = math.max(1,math.ceil(#locations/#guide.maps))
        guide.mapPage = math.min(guide.mapPage or 1,mapPages)
        for i,b in ipairs(guide.maps) do
            local loc = locations[(guide.mapPage-1)*#guide.maps+i]
            b:SetDestination(loc, loc and loc.name)
        end
        guide.mapTitle:SetShown(#locations>0)
        guide.mapPrev:SetShown(mapPages>1)
        guide.mapNext:SetShown(mapPages>1)
        guide.mapPrev:SetEnabled(guide.mapPage>1)
        guide.mapNext:SetEnabled(guide.mapPage<mapPages)
        local routes = ns.ProfessionFarmRoutes(profession,rank)
        local pages = math.max(1, math.ceil(#routes / #guide.links))
        guide.page = math.max(1, math.min(guide.page or 1,pages))
        for i,b in ipairs(guide.links) do
            local route = routes[(guide.page-1)*#guide.links+i]
            b:SetShown(route ~= nil)
            if route then b.itemID=route.id; b:SetText(route.name); b.route=route end
            guide.routeMaps[i]:SetDestination(route and route.target,"Map")
        end
        guide.routes:SetShown(#routes > 0)
        guide.prev:SetShown(guide.page > 1)
        guide.next:SetShown(guide.page < pages)
    else
        result, unavailable = ns.GetProfessionCrafts(profession)
    end
    draw()
end

chooseProfession = function(name, smelting)
    profession, panel.smelting = name, smelting
    ns.GetCharacterSettings().plannerProfession = name
    panel.chooser:Hide()
    if #words > 0 then panel.search:SetText("") end
    filter, selected, listPage, materialPage, panel.guide.page, panel.guide.mapPage = smelting and "all" or "skill",nil,1,1,1,1
    refresh()
end

local function turnPage(delta)
    listPage, materialPage, selected = listPage + delta, 1, nil
    draw()
end

local function create()
    panel = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    panel:Hide()
    panel:SetSize(684, 510)
    panel.selector = button(panel, "Professions", 8, 9, 108, showChooser)
    panel.switch = button(panel, "Smelting recipes", 120, 9, 115, function()
        chooseProfession("Mining", not panel.smelting)
    end)
    panel.pinJump = button(panel, "View pin", 240, 9, 85, function() ns.OpenNextCraft(true) end)
    panel.clearPin = button(panel, "Unpin craft", 330, 9, 94, function() ns.SetCraftPin(nil) end)
    panel.rank = label(panel, "GameFontHighlight", 436, 17, 235, 22)
    panel.rank:SetJustifyH("RIGHT")
    panel.receipt = label(panel, "GameFontHighlightSmall", 12, 487, 651, 19)
    panel.filters = {}
    for i, f in ipairs(filters) do
        local key = f[1]
        panel.filters[i] = button(panel, f[2], 8 + (i-1)*149, 46, 145, function()
            filter, listPage, materialPage, selected = key, 1, 1, nil
            draw()
        end)
    end
    panel.empty = label(panel, "GameFontHighlight", 245, 111, 418, 66)
    panel.search = ns.CreateFarmSearch(panel, 213, "Find recipe or reagent", function(query)
        words, selected, listPage, materialPage = query, nil, 1, 1
        draw()
    end)
    panel.search:SetPoint("TOPLEFT", 458, -46)
    panel.recipes = {}
    for i = 1, listSize do
        local row = CreateFrame("Button", nil, panel)
        row:SetPoint("TOPLEFT", 8, -88 - (i-1)*44)
        row:SetSize(223, 42)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.active = fill(row, 0.16, 0.28, 0.21)
        row.name = label(row, "GameFontHighlight", 6, 4, 213, 18)
        row.name:SetWordWrap(false)
        row.state = label(row, "GameFontDisableSmall", 6, 23, 213, 17)
        row:SetScript("OnClick", function(self)
            selected, materialPage = self.plan.recipe.s, 1
            draw()
        end)
        panel.recipes[i] = row
    end
    panel.prev = button(panel, "Prev", 8, 449, 63, function() turnPage(-1) end)
    panel.page = label(panel, "GameFontHighlightSmall", 85, 455, 50, 19)
    panel.next = button(panel, "Next", 157, 449, 69, function() turnPage(1) end)

    local card = CreateFrame("Frame", nil, panel)
    panel.detail = card
    card:SetPoint("TOPLEFT", 240, -87)
    card:SetSize(436, 393)
    fill(card, 0.076, 0.122, 0.100)
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(36, 36)
    card.icon:SetPoint("TOPLEFT", 14, -13)
    card.name = label(card, "GameFontNormalLarge", 61, 12, 362, 42)
    card.status = label(card, "GameFontHighlight", 15, 57, 409, 22)
    label(card, "GameFontNormalSmall", 15, 86, 232, 18):SetText("Materials for one craft")
    label(card, "GameFontNormalSmall", 323, 86, 104, 18):SetText("In bags / need")
    card.rows = {}
    for i = 1, materialSize do
        local line = CreateFrame("Frame", nil, card)
        line:SetPoint("TOPLEFT", 15, -109-(i-1)*60)
        line:SetSize(407, 59)
        line.name = label(line, "GameFontHighlight", 0, 0, 298, 18)
        line.count = label(line, "GameFontHighlight", 309, 0, 95, 18)
        line.action = label(line, "GameFontNormalSmall", 0, 19, 390, 41)
        line.route = button(line, "Farm route", 240, 20, 84, function(self)
            if self.itemID then ns.OpenFarmWatchItem(self.itemID) end
        end)
        line.map = ns.CreateFarmMapButton(line,327,20,78)
        card.rows[i] = line
    end
    card.prev = button(card, "Prev", 15, 357, 60, function() materialPage = materialPage - 1; draw() end)
    card.page = label(card, "GameFontHighlightSmall", 87, 363, 46, 18)
    card.next = button(card, "Next", 141, 357, 62, function() materialPage = materialPage + 1; draw() end)
    card.source = button(card, "Find recipe", 206, 357, 97, function()
        ns.OpenFarmRecipeSources(profession,card.pick.recipe.s)
    end)
    card.pin = button(card, "Pin craft", 309, 357, 104, function()
        local recipe = card.pick.recipe
        local pin = ns.GetCharacterSettings().craftPin
        if pin and pin.spellID == recipe.s then ns.SetCraftPin(nil) else ns.SetCraftPin(recipe,profession) end
    end)
    local guide = CreateFrame("Frame", nil, panel)
    panel.guide = guide
    guide:SetPoint("TOPLEFT", 10, -60)
    guide:SetSize(660, 413)
    guide.heading = label(guide, "GameFontNormalLarge", 7, 12, 635, 28)
    guide.body = label(guide, "GameFontHighlight", 7, 48, 635, 204)
    guide.routes = label(guide, "GameFontNormal", 7, 262, 410, 20)
    guide.routes:SetText("Farm Watch routes")
    guide.links, guide.routeMaps = {}, {}
    for i=1,4 do
        local x,y = 5+((i-1)%2)*326, 290+math.floor((i-1)/2)*30
        local b = button(guide, "", x, y, 260, function(self) ns.OpenFarmWatchItem(self.itemID) end)
        guide.routeMaps[i] = ns.CreateFarmMapButton(guide,x+262,y,58)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText(self.route.name)
            GameTooltip:AddLine(self.route.zone .. " · " .. self.route.requirement, 0.87, 0.91, 0.88, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
        guide.links[i] = b
    end
    guide.prev = button(guide, "Prev", 5, 356, 63, function() guide.page=guide.page-1; refresh() end)
    guide.next = button(guide, "Next", 75, 356, 63, function() guide.page=guide.page+1; refresh() end)
    guide.maps = {}
    guide.mapTitle = label(guide,"GameFontNormalSmall",7,398,42,19)
    guide.mapTitle:SetText("Maps")
    for i=1,3 do guide.maps[i]=ns.CreateFarmMapButton(guide,49+(i-1)*174,390,171) end
    guide.mapPrev = button(guide,"<",573,390,35,function() guide.mapPage=guide.mapPage-1; refresh() end)
    guide.mapNext = button(guide,">",610,390,35,function() guide.mapPage=guide.mapPage+1; refresh() end)
    local chooser = CreateFrame("Frame", nil, panel)
    panel.chooser = chooser
    chooser:SetAllPoints(panel)
    chooser:SetFrameLevel(panel:GetFrameLevel()+12)
    chooser:EnableMouse(true)
    fill(chooser, 0.055, 0.085, 0.073)
    label(chooser, "GameFontNormalLarge", 13, 15, 350, 30):SetText("Professions")
    button(chooser, "Back", 590, 10, 72, function() chooser:Hide(); refresh() end)
    chooser.options = {}
    local function option(name,i)
        local b = button(chooser, name, 12+((i-1)%2)*331, 61+math.floor((i-1)/2)*48, 321, function() chooseProfession(name) end)
        b:SetHeight(36)
        b.profession=name
        chooser.options[i]=b
    end
    for i,name in ipairs(ns.FarmProfessions) do option(name,i) end
    option("Lockpicking",#ns.FarmProfessions+1)
    chooser:Hide()
    panel:SetScript("OnShow", function(self)
        for _, event in ipairs({"BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED", "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE",
                "TRADE_SKILL_LIST_UPDATE", "NEW_RECIPE_LEARNED", "TRADE_SKILL_CLOSE", "CRAFT_SHOW", "CRAFT_UPDATE",
                "CRAFT_CLOSE", "GET_ITEM_INFO_RECEIVED", "PLAYER_REGEN_ENABLED"}) do
            pcall(self.RegisterEvent, self, event)
        end
        ns.RegisterFarmLocationEvents(self)
        refresh()
    end)
    panel:SetScript("OnEvent", function(self, event, itemID, success)
        if ns.IsFarmLocationEvent(event) and not guideMode and event ~= "ZONE_CHANGED_NEW_AREA" then return end
        if event == "GET_ITEM_INFO_RECEIVED" and (not success or not ns.ProfessionItemLoaded(itemID)) then return end
        -- OneForAll merges learned recipes shortly after a tradeskill event.
        local bagEvent = event == "BAG_UPDATE_DELAYED"
        local key = bagEvent and "bagRefresh" or "recipeRefresh"
        if self[key] then return end
        self[key] = true
        C_Timer.After(bagEvent and 0 or 0.65, function()
            self[key] = nil
            if self:IsVisible() then refresh() end
        end)
    end)
    panel:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
    ns.DockFarmPanel("craft", panel)
end

function ns.RefreshCraftPinButton()
    if panel and panel:IsVisible() then draw() end
end

function ns.OpenNextCraft(focusPin)
    if not panel then create() end
    panel.chooser:Hide()
    local db = ns.GetCharacterSettings()
    local pin = db.craftPin
    if pin and (focusPin == true or not db.plannerProfession) then
        profession = pin.profession or "Tailoring"
        db.plannerProfession = profession
        panel.smelting = profession == "Mining"
        panel.chooser:Hide()
        if #words > 0 then panel.search:SetText("") end
        filter, selected, materialPage = "all", pin.spellID, 1
    elseif db.plannerProfession then
        profession = db.plannerProfession
    elseif not ns.GetProfessionRank(profession) then
        showChooser()
    end
    ns.ActivateFarmWorkspacePage("craft")
    if panel:IsShown() then refresh() else panel:Show() end
end

function ns.OpenProfessionList()
    if not panel then create() end
    showChooser()
    ns.ActivateFarmWorkspacePage("craft")
    panel:Show()
end
