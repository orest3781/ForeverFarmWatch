local _, ns = ...
local panel, result, unavailable, selected
local filter, listPage, materialPage = "skill", 1, 1
local listSize, materialSize = 8, 4
local words = {}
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
    skill = "No learned skill-up recipes at this rank. Choose All learned to see your other crafts.",
    ready = "Every learned recipe needs more materials. Choose Skill-ups or All learned to see what is missing.",
    all = "Open your own Tailoring window to update your learned recipes.",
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
    local receipts = ns.GetCharacterSettings().craftReceipts
    local last = receipts and receipts[1]
    panel.receipt:SetShown(last ~= nil)
    if last then
        local skill = "Skill change unavailable"
        if last.beforeRank and last.afterRank then
            skill = last.beforeRank == last.afterRank and ("Tailoring %d · No skill gain"):format(last.afterRank)
                or ("Tailoring %d → %d"):format(last.beforeRank, last.afterRank)
        end
        panel.receipt:SetText(("Last craft: %s  ·  %s"):format(last.name, skill))
    end
    local missingPin = pin and filter == "all" and selected == pin.spellID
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
    panel.rank:SetText(result and ("Tailoring %d / %d"):format(result.rank, result.maximum) or "Tailoring")
    panel.pinJump:SetShown(pin ~= nil)
    panel.pinJump:SetEnabled(result ~= nil)
    panel.clearPin:SetShown(pin ~= nil and (not pick or pick.recipe.s ~= pin.spellID))
    panel.empty:SetText(unavailable or (missingPin and "Pinned recipe unavailable. Open your Tailoring window to refresh it, or unpin the craft.")
        or (#words > 0 and "No matching recipes here. Try All learned or clear the search.") or emptyLabels[filter])
    panel.empty:SetShown(pick == nil)
    panel.detail:SetShown(pick ~= nil)
    panel.prev:SetEnabled(listPage > 1)
    panel.next:SetEnabled(listPage < pages)
    panel.page:SetText(("%d / %d"):format(listPage, pages))
    if not pick then return end
    local card = panel.detail
    card.pick = pick
    card.pin:SetText(pin and (pin.spellID == pick.recipe.s and "Unpin craft" or "Replace pin") or "Pin craft")
    local getIcon = C_Item and C_Item.GetItemIconByID or GetItemIcon
    card.icon:SetTexture(getIcon and getIcon(pick.recipe.i) or "Interface\\Icons\\INV_Fabric_Silk_01")
    card.name:SetText(pick.recipe.n)
    card.status:SetText(pick.difficulty .. "   ·   " .. pick.status)
    local materialPages = math.max(1, math.ceil(#pick.rows / materialSize))
    materialPage = math.min(materialPage, materialPages)
    for i, line in ipairs(card.rows) do
        local entry = pick.rows[(materialPage - 1) * materialSize + i]
        line:SetShown(entry ~= nil)
        if entry then
            line.name:SetText(entry.name)
            line.count:SetText(("%d / %d"):format(entry.have, entry.need))
            if entry.have >= entry.need then line.count:SetTextColor(0.67, 0.88, 0.74)
            else line.count:SetTextColor(1, 0.81, 0.53) end
            line.action:SetWidth(entry.routeID and 284 or 390)
            line.action:SetText(entry.action)
            line.route.itemID = entry.routeID
            line.route:SetShown(entry.routeID ~= nil)
        end
    end
    card.prev:SetShown(materialPages > 1)
    card.next:SetShown(materialPages > 1)
    card.prev:SetEnabled(materialPage > 1)
    card.next:SetEnabled(materialPage < materialPages)
    card.page:SetText(materialPages > 1 and ("%d / %d"):format(materialPage, materialPages) or "")
end

local function refresh()
    result, unavailable = ns.GetTailoringCrafts()
    draw()
end

local function turnPage(delta)
    listPage, materialPage, selected = listPage + delta, 1, nil
    draw()
end

local function create()
    panel = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    panel:Hide()
    panel:SetSize(684, 510)
    local heading = label(panel, "GameFontNormalLarge", 10, 12, 330, 27)
    heading:SetText("Next craft")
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
        line.route = button(line, "Farm route", 309, 19, 95, function(self)
            if self.itemID then ns.OpenFarmWatchItem(self.itemID) end
        end)
        card.rows[i] = line
    end
    card.prev = button(card, "Prev", 15, 357, 60, function() materialPage = materialPage - 1; draw() end)
    card.page = label(card, "GameFontHighlightSmall", 87, 363, 46, 18)
    card.next = button(card, "Next", 141, 357, 62, function() materialPage = materialPage + 1; draw() end)
    card.pin = button(card, "Pin craft", 309, 357, 104, function()
        local recipe = card.pick.recipe
        local pin = ns.GetCharacterSettings().craftPin
        if pin and pin.spellID == recipe.s then ns.SetCraftPin(nil) else ns.SetCraftPin(recipe) end
    end)
    panel:SetScript("OnShow", function(self)
        for _, event in ipairs({"BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED", "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE",
                "TRADE_SKILL_LIST_UPDATE", "NEW_RECIPE_LEARNED", "TRADE_SKILL_CLOSE", "PLAYER_REGEN_ENABLED"}) do
            pcall(self.RegisterEvent, self, event)
        end
        refresh()
    end)
    panel:SetScript("OnEvent", function(self, event)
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
    local pin = ns.GetCharacterSettings().craftPin
    if pin and (focusPin == true or not selected and #words == 0) then
        if #words > 0 then panel.search:SetText("") end
        filter, selected, materialPage = "all", pin.spellID, 1
    end
    ns.ActivateFarmWorkspacePage("craft")
    if panel:IsShown() then refresh() else panel:Show() end
end
