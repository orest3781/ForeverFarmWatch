local _, ns = ...
local PAGE_SIZE = 7
local filters = {
    { key = "all", name = "All" },
    { key = "events", name = "Events" },
    { key = "anytime", name = "Anytime" },
    { key = "gray", name = "Gray loot" },
    { key = "yield", name = "Gold/hour" },
}
local window, ticker, selected
local entries, visible, buttons, tabs = {}, {}, {}, {}
local page = 1
local searchWords = {}
local levelOverride, levelUp
local location, locationOverride

local function playerLevel()
    -- PLAYER_LEVEL_UP can fire before UnitLevel reflects the new level.
    local level = tonumber(UnitLevel and UnitLevel("player"))
    if levelUp and (not level or level < levelUp) then return levelUp end
    levelUp = nil
    if level and level > 0 then return level end
end

local function activeLevelMode()
    return levelOverride or ns.GetFarmLevelMode()
end

local money = ns.FormatMoney

local function itemIcon(id)
    local getIcon = C_Item and C_Item.GetItemIconByID or GetItemIcon
    return (getIcon and getIcon(id)) or 134400
end

local function text(parent, font, x, y, width, value)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    fs:SetJustifyH("LEFT")
    if width then fs:SetWidth(width) end
    if value then fs:SetText(value) end
    return fs
end

local function block(parent, layer, r, g, b, alpha)
    local tex = parent:CreateTexture(nil, layer)
    tex:SetColorTexture(r, g, b, alpha)
    return tex
end

local function rule(parent, x, y, w, h)
    local line = block(parent, "ARTWORK", 0.60, 0.62, 0.52, 0.28)
    line:SetPoint("TOPLEFT", x, -y)
    line:SetSize(w, h)
end

local function help(button, title, description)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(title)
        GameTooltip:AddLine(description, 0.87, 0.88, 0.83, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function action(parent, title, w, handler)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(w, 23)
    button:SetText(title)
    button:SetScript("OnClick", handler)
    return button
end

local function targetGroup(target)
    if target.yieldFarm then return "yield" end
    if target.vendorCopper then return "gray" end
    return target.days and "events" or "anytime"
end

local function showWebGuide(target)
    local route = target and ns.GetFarmRoute(target)
    local url = "https://www.sundercore.com/economy/farms/" .. (route and ("?route=" .. route.id) or "")
    StaticPopupDialogs.FOREVER_FARM_WATCH_GUIDE = StaticPopupDialogs.FOREVER_FARM_WATCH_GUIDE or {
        text = "SunderCore farm guide\nPress Ctrl+C to copy the address.",
        button1 = CLOSE, hasEditBox = true, editBoxWidth = 300, maxLetters = 0,
        timeout = 0, whileDead = true, hideOnEscape = true,
        OnShow = function(dialog, address)
            local box = dialog.GetEditBox and dialog:GetEditBox() or dialog.editBox or dialog.EditBox
            box:SetText(address or dialog.data)
            box:SetFocus()
            box:HighlightText()
        end,
    }
    StaticPopup_Show("FOREVER_FARM_WATCH_GUIDE", nil, nil, url)
end

local function showYield(entry)
    return entry.estimate and (entry.target.yieldFarm or entry.target.unit == "rare drop" or ForeverFarmWatchDB.filter == "yield")
end

local function updateBags()
    if not selected or showYield(selected) then return end
    local t = selected.target
    local getCount = C_Item and C_Item.GetItemCount or GetItemCount
    local count = getCount and getCount(t.itemID)
    if t.vendorCopper then
        window.bagBar:Hide()
        window.bagCount:SetText(ns.VendorBagText(count, selected.price.current))
        return
    end
    local need = t.quantity
    if type(count) == "number" and need and need > 0 then
        window.bagCount:SetText(ns.FarmBagProgress(t, count))
        window.bagBar:Show()
        window.bagBar:SetMinMaxValues(0, need)
        window.bagBar:SetValue(math.min(count, need))
    else
        window.bagBar:Hide()
        window.bagCount:SetText(need and ("%d per %s"):format(need, t.unit or "use") or "")
    end
end

function ns.RefreshCatalogRunAction(live)
    if not window or not window:IsShown() or not selected then return end
    local sameItem = ns.GetTrackedItemID() == selected.target.itemID
    local caption = sameItem and "Stop tracking" or "Track farm"
    if live then
        if sameItem then caption = "Finish & untrack"
        elseif ns.IsSameFarmRoute(live, selected.target.itemID) then caption = "Track this drop"
        else caption = "Finish & switch" end
    end
    window.track:SetText(caption)
end

local function updateActions()
    if not window or not selected then return end
    ns.RefreshCatalogRunAction(ns.GetActiveRouteRun())
    window.map:SetEnabled(ns.CanShowFarmMap(selected.target))
end

local function drawRoute(target)
    local route = ns.GetFarmRoute(target)
    window.routeControls:SetShown(route ~= nil)
    window.reasonLabel:ClearAllPoints()
    window.reasonLabel:SetPoint("TOPLEFT", route and window.stopLabel or window.route, "BOTTOMLEFT", 0, -10)
    window.map:SetText(route and "Show route map" or "Open zone map")
    if not route then
        if GameTooltip:IsOwned(window.map) then GameTooltip:Hide() end
        return
    end
    local index = ns.GetFarmRouteStep(target)
    local stop = route.stops[index]
    window.stopHeading:SetText(("Stop %d/%d  ·  %.1f, %.1f"):format(index, #route.stops, stop.x, stop.y))
    window.stopLabel:SetText(stop.label)
    window.prevStop:SetShown(#route.stops > 1)
    window.nextStop:SetShown(#route.stops > 1)
    window.prevStop:SetEnabled(ns.AdjacentFarmRouteStep(target, -1) ~= nil)
    window.nextStop:SetEnabled(ns.AdjacentFarmRouteStep(target, 1) ~= nil)
    if GameTooltip:IsOwned(window.map) then ns.ShowFarmRouteTooltip(window.map, target) end
end

local function drawDetails()
    window.detail:SetShown(selected ~= nil)
    window.empty:SetShown(selected == nil)
    if not selected then
        local mode = activeLevelMode()
        if location.mode ~= "all" then
            window.empty:SetText(ns.FarmLocationEmpty(location))
        elseif #searchWords > 0 then
            window.empty:SetText("No matching farms in this view. Clear the search or change the level or category.")
        elseif mode == "mine" then
            window.empty:SetText("No combat farms in this tab at your level. Choose All levels or another tab.")
        elseif mode == "gathering" then
            window.empty:SetText("No gathering routes in this tab. Choose All levels or another tab.")
        elseif ForeverFarmWatchDB.filter == "events" then
            window.empty:SetText("No events in the next 14 days.\nChoose Anytime to browse other farms.")
        else
            window.empty:SetText("No farm targets in this view.")
        end
        return
    end
    local target, price = selected.target, selected.price
    window.detailIcon:SetTexture(itemIcon(target.itemID))
    window.detailTitle:SetText(target.name)
    window.detailEvent:SetText(target.event .. "  ·  " .. target.when)
    window.route:SetText(target.where)
    window.handin:SetDestination(target.handin, "Turn-in map")
    drawRoute(target)
    local hourly = not not showYield(selected)
    window.yieldControls:SetShown(hourly)
    window.breakdown:SetShown(hourly)
    window.marketLabel:SetShown(not hourly)
    window.marketValue:SetShown(not hourly)
    if hourly then
        ns.DrawYieldDetail(window, target, selected.estimate)
    elseif target.vendorCopper then
        window.reasonLabel:SetText("Observed drops")
        if selected.hasSample then
            window.reason:SetText(("Wowhead Forever reports this item on %d of %d looted mobs (%.1f%%). The estimate covers this item only, at one item per drop."):format(target.drops, target.kills, 100 * target.drops / target.kills))
        else
            window.reason:SetText("No recorded drop sample.")
        end
        window.priceLabel:SetText("Vendor per item")
        window.marketLabel:SetText("Est. per looted mob")
        window.priceValue:SetText(price.current and (money(price.current) .. "  (" .. price.source .. ")") or "Unavailable")
        window.marketValue:SetText(selected.perLoot and money(math.floor(selected.perLoot + 0.5)) or "Unavailable")
    else
        window.reasonLabel:SetText(target.unit == "rare drop" and "Drop source" or target.unit == "turn-in" and "Turn-in reward" or "Why it sells")
        window.reason:SetText(target.reason)
        window.priceLabel:SetText("Cached unit ask")
        window.marketLabel:SetText("TSM 14-day market")
        window.priceValue:SetText(price.current and (money(price.current) .. "  (" .. price.source .. ")") or "No cached ask")
        window.marketValue:SetText(price.baseline and money(price.baseline) or "Unavailable")
        if target.unit == "rare drop" then
            local sales = ns.GetFarmSaleSources(target.itemID)
            window.marketLabel:SetText("Regional sale avg / rate")
            local rate = sales.regionRate and ("%.1f%%"):format(100 * sales.regionRate) or "—"
            window.marketValue:SetText((sales.regionPrice and money(sales.regionPrice) or "—") .. "  /  " .. rate)
        end
    end
    updateBags()
    updateActions()
end

local function drawRows()
    local pages = math.max(1, math.ceil(#visible / PAGE_SIZE))
    page = math.min(math.max(1, page), pages)
    local hasGray, hasAuction, hasYield = false, false, false
    for i, row in ipairs(buttons) do
        local entry = visible[(page - 1) * PAGE_SIZE + i]
        row.entry = entry
        row:SetShown(entry ~= nil)
        if entry then
            local t = entry.target
            row.icon:SetTexture(itemIcon(t.itemID))
            local hourly = showYield(entry)
            if hourly then
                hasYield = true
                local model = t.yieldModel or t
                local value = entry.estimate.perHour
                row.title:SetText(t.unit == "rare drop" and t.name or model.name)
                row.ask:SetText(value and money(math.floor(value + 0.5)) or "Price missing")
                row.context:SetText(t.zone)
                row.delta:SetText(("%d kills/hr"):format(entry.estimate.pace))
                row.delta:SetTextColor(0.78, 0.84, 0.80)
            else
                row.title:SetText(t.name)
                row.ask:SetText(money(entry.price.current))
                if t.vendorCopper then
                    hasGray = true
                    row.context:SetText("Vendor  ·  " .. t.zone)
                    row.delta:SetText(entry.perLoot and (money(math.floor(entry.perLoot + 0.5)) .. " / mob") or "—")
                    row.delta:SetTextColor(0.78, 0.8, 0.78)
                else
                    hasAuction = true
                    local event = t.days and t.event:gsub(" %b()$", "")
                    row.context:SetText(event and (event .. "  ·  " .. t.when) or t.zone or t.event)
                    local delta = entry.ratio and math.floor((entry.ratio - 1) * 100 + 0.5)
                    row.delta:SetText(delta and ("%+d%%"):format(delta) or "—")
                    if delta and delta > 0 then row.delta:SetTextColor(0.63, 0.89, 0.74)
                    elseif delta and delta < 0 then row.delta:SetTextColor(0.95, 0.70, 0.53)
                    else row.delta:SetTextColor(0.77, 0.8, 0.78) end
                end
            end
            if activeLevelMode() ~= "all" then
                local label = ns.FarmLevelLabel(t)
                if label then row.context:SetText(label .. "  ·  " .. (t.days and t.when or t.zone)) end
            end
            row.selected:SetShown(entry == selected)
            row.stripe:SetShown(entry == selected)
        end
    end
    local heading = "Ask / vs. 14-day"
    if (hasGray and hasAuction) or (hasYield and (hasGray or hasAuction)) then heading = "Value / comparison"
    elseif hasYield then heading = "Est. gross per hour"
    elseif hasGray or ForeverFarmWatchDB.filter == "gray" then heading = "Vendor / est. per mob" end
    window.listValueLabel:SetText(heading)
    window.pageNumber:SetText(("%d / %d"):format(page, pages))
    window.previous:SetEnabled(page > 1)
    window.next:SetEnabled(page < pages)
    drawDetails()
end

local function selectEntry(entry)
    selected = entry
    if entry and #searchWords == 0 and location.mode == "all" and not locationOverride then
        ForeverFarmWatchDB.lastItem[ForeverFarmWatchDB.filter] = entry.target.itemID
    end
    drawRows()
end

local function higherYield(a, b)
    local av, bv = a.estimate.perHour or -1, b.estimate.perHour or -1
    if av ~= bv then return av > bv end
    return a.target.name < b.target.name
end

local function applyFilter(key, requestedID, currentLocation)
    local db = ForeverFarmWatchDB
    db.filter = key
    visible = {}
    local index
    location = currentLocation or ns.ReadFarmLocation(locationOverride)
    window.locationFilter:ShowLocation(location, locationOverride ~= nil)
    local narrowed = #searchWords > 0 or location.mode ~= "all"
    local wanted = requestedID or (narrowed and selected and selected.target.itemID) or db.lastItem[key]
    local mode, level = activeLevelMode(), playerLevel()
    local caption = mode == "gathering" and "Gathering" or "All levels"
    if mode == "mine" then caption = level and ("My level (%d)"):format(level) or "My level" end
    if levelOverride then caption = "All levels (view)" end
    window.levelFilter:SetText(caption)
    local counts = { all = 0, events = 0, anytime = 0, gray = 0, yield = 0 }
    for _, entry in ipairs(entries) do
        if ns.MatchesFarmLevel(entry.target, mode, level) and ns.MatchesFarmLocation(entry.target, location)
                and ns.MatchesFarmSearch(entry.searchText, searchWords) then
            local group = targetGroup(entry.target)
            counts.all = counts.all + 1
            counts[group] = counts[group] + 1
            if entry.target.yieldModel then counts.yield = counts.yield + 1 end
            if key == "all" or key == group or (key == "yield" and entry.estimate) then
                visible[#visible + 1] = entry
            end
        end
    end
    if key == "yield" then table.sort(visible, higherYield) end
    for i, entry in ipairs(visible) do
        if entry.target.itemID == wanted then index = i break end
    end
    for _, filter in ipairs(filters) do
        local tab = tabs[filter.key]
        local active = key == filter.key
        tab.caption:SetText(("%s  %d"):format(filter.name, counts[filter.key]))
        tab.caption:SetFontObject(active and "GameFontNormal" or "GameFontHighlight")
        tab.line:SetShown(active)
    end
    index = index or 1
    page = math.ceil(index / PAGE_SIZE)
    selectEntry(visible[index])
end

local function refresh()
    entries = {}
    for _, target in ipairs(ns.GetFarmCatalog()) do
        local entry = { target = target }
        local route = ns.GetFarmRoute(target)
        local model = target.yieldModel or target
        local terms = {target.name, target.zone or "", target.where or "", target.event or "", model.name or "", tostring(target.itemID)}
        if target.unit == "turn-in" then terms[#terms + 1] = target.reason end
        for _, part in ipairs(model.loot or {}) do terms[#terms + 1] = part.name end
        for _, stop in ipairs(route and route.stops or {}) do terms[#terms + 1] = stop.label end
        entry.searchText = table.concat(terms, " "):lower()
        if target.yieldFarm or target.yieldModel then entry.estimate = ns.EstimateFarmYield(target) end
        if target.vendorCopper then
            local value, source = ns.GetVendorPrice(target)
            entry.price = { current = value, source = source }
            entry.hasSample = type(target.drops) == "number" and type(target.kills) == "number"
                and target.kills > 0 and target.drops >= 0 and target.drops <= target.kills
            if value and entry.hasSample then entry.perLoot = value * target.drops / target.kills end
        elseif not target.yieldFarm then
            local price = ns.GetPrices(target.itemID)
            entry.price = price
            entry.ratio = price.current and price.baseline and price.current / price.baseline
        end
        entries[#entries + 1] = entry
    end
    table.sort(entries, function(a, b)
        if a.target.yieldFarm or b.target.yieldFarm then
            if not a.target.yieldFarm then return true end
            if not b.target.yieldFarm then return false end
            return higherYield(a, b)
        end
        if a.target.vendorCopper or b.target.vendorCopper then
            if not a.target.vendorCopper then return true end
            if not b.target.vendorCopper then return false end
            if a.perLoot ~= b.perLoot then return (a.perLoot or -1) > (b.perLoot or -1) end
            return a.target.name < b.target.name
        end
        local aDays, bDays = a.target.days or math.huge, b.target.days or math.huge
        if aDays ~= bDays then return aDays < bDays end
        if a.target.days and a.target.event ~= b.target.event then
            return a.target.event < b.target.event
        end
        if a.ratio ~= b.ratio then return (a.ratio or -1) > (b.ratio or -1) end
        return a.target.name < b.target.name
    end)
    applyFilter(ForeverFarmWatchDB.filter)
end

local function changePage(offset)
    local nextPage = page + offset
    local first = visible[(nextPage - 1) * PAGE_SIZE + 1]
    if first then
        page = nextPage
        selectEntry(first)
    end
end

local function makeRow(frame, i)
    local row = CreateFrame("Button", nil, frame)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * 46)
    row:SetSize(287, 45)
    if i % 2 == 1 then block(row, "BACKGROUND", 1, 1, 1, 0.032):SetAllPoints(row) end
    row.selected = block(row, "BORDER", 0.20, 0.43, 0.35, 0.46)
    row.selected:SetAllPoints(row)
    row.stripe = block(row, "ARTWORK", 0.64, 0.86, 0.70, 1)
    row.stripe:SetPoint("TOPLEFT")
    row.stripe:SetPoint("BOTTOMLEFT")
    row.stripe:SetWidth(3)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("LEFT", 8, 0)
    row.icon:SetSize(27, 27)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.title = text(row, "GameFontHighlight", 42, 6, 158)
    row.title:SetWordWrap(false)
    row.context = text(row, "GameFontHighlightSmall", 42, 24, 184)
    row.context:SetWordWrap(false)
    row.context:SetTextColor(0.77, 0.81, 0.78)
    row.ask = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.ask:SetPoint("TOPRIGHT", -6, -7)
    row.delta = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.delta:SetPoint("TOPRIGHT", -6, -24)
    row:SetScript("OnClick", function(self) selectEntry(self.entry) end)
    row:SetScript("OnEnter", function(self)
        local target = self.entry and self.entry.target
        local label = target and ns.FarmLevelLabel(target)
        if not target then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(target.name)
        if target.zone then GameTooltip:AddLine(target.zone, 0.87, 0.88, 0.83) end
        if label then GameTooltip:AddLine(label, 0.87, 0.88, 0.83) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function makeDetail(frame)
    local detail = CreateFrame("Frame", nil, frame)
    window.detail = detail
    detail:SetPoint("TOPLEFT", 317, -82)
    detail:SetPoint("BOTTOMRIGHT", -14, 13)
    local width = 301
    window.detailIcon = detail:CreateTexture(nil, "ARTWORK")
    window.detailIcon:SetPoint("TOPLEFT")
    window.detailIcon:SetSize(34, 34)
    window.detailIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    window.detailTitle = text(detail, "GameFontNormalLarge", 43, 0, width - 44)
    window.detailTitle:SetWordWrap(false)
    window.detailEvent = text(detail, "GameFontHighlightSmall", 43, 22, width - 42)
    window.detailEvent:SetTextColor(0.79, 0.83, 0.8)
    text(detail, "GameFontNormalSmall", 0, 49, nil, "Where to farm")
    local web = action(detail, "Web guide", 79, function()
        if selected then showWebGuide(selected.target) end
    end)
    web:SetPoint("TOPRIGHT", -2, -39)
    window.handin = ns.CreateFarmMapButton(detail, width - 175, 39, 89)
    help(web, "SunderCore route guide", "Copy the website address for this route and its recorded runs.")
    window.route = text(detail, "GameFontHighlight", 0, 66, width)
    local controls = CreateFrame("Frame", nil, detail)
    window.routeControls = controls
    controls:SetPoint("TOPLEFT", window.route, "BOTTOMLEFT", 0, -8)
    controls:SetSize(width, 23)
    window.stopHeading = text(controls, "GameFontNormalSmall", 0, 5, 162)
    window.stopLabel = text(controls, "GameFontHighlightSmall", 0, 25, width)
    window.prevStop = action(controls, "Back", 51, function()
        local t = selected and selected.target
        ns.SetFarmRouteStep(t, ns.AdjacentFarmRouteStep(t, -1))
    end)
    window.prevStop:SetPoint("RIGHT", controls, "RIGHT", -78, 0)
    window.nextStop = action(controls, "Next stop", 76, function()
        local t = selected and selected.target
        ns.SetFarmRouteStep(t, ns.AdjacentFarmRouteStep(t, 1))
    end)
    window.nextStop:SetPoint("RIGHT")
    local useLabel = detail:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    window.reasonLabel = useLabel
    useLabel:SetPoint("TOPLEFT", window.route, "BOTTOMLEFT", 0, -9)
    useLabel:SetText("Why it sells")
    window.reason = detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    window.reason:SetPoint("TOPLEFT", useLabel, "BOTTOMLEFT", 0, -4)
    window.reason:SetWidth(width)
    window.reason:SetJustifyH("LEFT")
    window.bagCount = detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    window.bagCount:SetPoint("TOPLEFT", window.reason, "BOTTOMLEFT", 0, -12)
    window.bagBar = CreateFrame("StatusBar", nil, detail)
    window.bagBar:SetPoint("TOPLEFT", window.bagCount, "BOTTOMLEFT", 0, -5)
    window.bagBar:SetSize(width, 4)
    window.bagBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    window.bagBar:SetStatusBarColor(0.56, 0.80, 0.66)
    block(window.bagBar, "BACKGROUND", 0.18, 0.24, 0.22, 1):SetAllPoints(window.bagBar)
    local askLabel = detail:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    window.priceLabel = askLabel
    askLabel:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 0, 48)
    askLabel:SetText("Cached unit ask")
    local marketLabel = detail:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    window.marketLabel = marketLabel
    marketLabel:SetPoint("BOTTOMLEFT", askLabel, "BOTTOMLEFT", 157, 0)
    marketLabel:SetText("TSM 14-day market")
    window.priceValue = detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    window.priceValue:SetPoint("TOPLEFT", askLabel, "BOTTOMLEFT", 0, -4)
    window.marketValue = detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    window.marketValue:SetPoint("TOPLEFT", marketLabel, "BOTTOMLEFT", 0, -4)
    window.track = action(detail, "Track farm", 116, function()
        if selected then ns.ToggleTracking(selected.target, showYield(selected)) end
    end)
    window.track:SetPoint("BOTTOMLEFT")
    help(window.track, "Track this farm", "Follow the route and choose when to start recording. You can switch drops at this camp during a run. Leaving the route or stopping tracking finishes the run.")
    window.map = action(detail, "Show route map", 111, function()
        if selected and ns.ShowFarmMap(selected.target) and not ns.HideFarmWorkspace then
            window:Hide()
        end
    end)
    window.map:SetPoint("LEFT", window.track, "RIGHT", 3, 0)
    window.map:SetScript("OnEnter", function(self)
        if selected then ns.ShowFarmRouteTooltip(self, selected.target) end
    end)
    window.map:SetScript("OnLeave", function() GameTooltip:Hide() end)
    window.map:SetScript("OnHide", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    local run = action(detail, "Run details", 78, function()
        if selected then ns.OpenRouteRun(selected.target) end
    end)
    run:SetPoint("LEFT", window.map, "RIGHT", 3, 0)
    help(run, "Time a route run", "Start or finish a run, review its loot, and compare your hourly value with the estimate.")
    ns.CreateYieldControls(window, detail, action, function(target)
        refresh()
        if ns.GetTrackedItemID() == target.itemID then ns.RefreshTrackedYield() end
    end)
end

local function createWindow()
    local frame = CreateFrame("Frame", "ForeverFarmWatchFrame", UIParent, "BackdropTemplate")
    window = frame
    frame:Hide()
    frame:SetSize(642, 478)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
        insets = {left = 3, right = 3, top = 3, bottom = 3},
    })
    frame:SetBackdropColor(0.042, 0.064, 0.068, 0.98)
    frame:SetBackdropBorderColor(0.54, 0.52, 0.39)
    local db = ForeverFarmWatchDB
    frame:SetPoint("CENTER", UIParent, "CENTER", tonumber(db.x) or 0, tonumber(db.y) or 0)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local cx, cy = UIParent:GetCenter()
        db.x, db.y = x - cx, y - cy
    end)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() frame:Hide() end)

    text(frame, "GameFontNormalLarge", 16, 14, nil, ns.DockFarmPanel and "Farm catalog" or "Farm Watch")
    frame.levelFilter = action(frame, "All levels", 124, function()
        if levelOverride then
            levelOverride = nil
        else
            local nextMode = { all = "mine", mine = "gathering", gathering = "all" }
            ns.GetCharacterSettings().levelFilter = nextMode[ns.GetFarmLevelMode()]
        end
        applyFilter(db.filter)
    end)
    frame.levelFilter:SetPoint("TOPLEFT", 147, -10)
    frame.levelFilter:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Filter by farm level")
        local hint = levelOverride and "Click to return to your saved level filter."
            or "Click to cycle through All levels, My level and Gathering."
        GameTooltip:AddLine(hint, 1, 1, 1, true)
        GameTooltip:AddLine("My level includes combat routes whose highest target is at or below your level.", 0.87, 0.88, 0.83, true)
        GameTooltip:AddLine("Gathering shows fishing, herbs, ore and clams at any character level. Check the route for skill and nearby hazards.", 0.87, 0.88, 0.83, true)
        GameTooltip:Show()
    end)
    frame.levelFilter:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.myRuns = action(frame, "My runs", 83, ns.OpenRunJournal)
    frame.myRuns:SetPoint("TOPLEFT", 16, -423)
    help(frame.myRuns, "My runs", "Compare the gold per hour you recorded on routes for your level, or review a past run.")
    frame.farmNext = action(frame, "Farm next", 109, ns.OpenNextFarm)
    frame.farmNext:SetPoint("LEFT", frame.myRuns, "RIGHT", 6, 0)
    help(frame.farmNext, "Choose your next farm", "Compare expected auction proceeds at your level using your TSM sales, sell-through rates, timed runs and upcoming events.")
    local refreshButton = action(frame, "Refresh prices", 106, refresh)
    refreshButton:SetPoint("TOPRIGHT", -38, -10)
    help(refreshButton, "Refresh prices", "Update vendor values and the latest auction prices saved by TSM or Auctionator.")
    frame.locationFilter = ns.CreateFarmLocationButton(frame, 137, function()
        locationOverride = nil
        applyFilter(db.filter)
    end)
    frame.locationFilter:SetPoint("TOPLEFT", 490, -43)
    for i, filter in ipairs(filters) do
        local key = filter.key
        local tab = CreateFrame("Button", nil, frame)
        tabs[key] = tab
        tab:SetSize(91, 28)
        tab:SetPoint("TOPLEFT", 11 + (i - 1) * 96, -41)
        tab:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        tab.caption = tab:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        tab.caption:SetPoint("CENTER")
        if key == "gray" then
            help(tab, "Gray loot", "Ranked by estimated vendor value per looted mob for each item.")
        elseif key == "yield" then
            help(tab, "Gold/hour", "Compare estimated gross loot value at your TSM prices and kills per hour.")
        end
        tab.line = block(tab, "ARTWORK", 0.82, 0.72, 0.45, 1)
        tab.line:SetPoint("BOTTOMLEFT", 7, 0)
        tab.line:SetPoint("BOTTOMRIGHT", -7, 0)
        tab.line:SetHeight(2)
        tab:SetScript("OnClick", function()
            if key ~= db.filter then
                levelOverride = nil
                locationOverride = nil
                applyFilter(key)
                if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then
                    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
                end
            end
        end)
    end
    rule(frame, 10, 69, 622, 1)
    rule(frame, 305, 81, 1, 383)
    text(frame, "GameFontNormalSmall", 17, 80, nil, "Farm target")
    local ask = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    frame.listValueLabel = ask
    ask:SetPoint("TOPRIGHT", frame, "TOPLEFT", 292, -80)
    ask:SetText("Ask / vs. 14-day")
    local list = CreateFrame("Frame", nil, frame)
    list:SetPoint("TOPLEFT", 11, -98)
    list:SetSize(287, PAGE_SIZE * 46)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) changePage(delta > 0 and -1 or 1) end)
    for i = 1, PAGE_SIZE do buttons[i] = makeRow(list, i) end

    frame.previous = action(frame, "Prev", 64, function() changePage(-1) end)
    frame.previous:SetPoint("BOTTOMLEFT", 15, 13)
    frame.pageNumber = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.pageNumber:SetPoint("LEFT", frame.previous, "RIGHT", 12, 0)
    frame.next = action(frame, "Next", 64, function() changePage(1) end)
    frame.next:SetPoint("LEFT", frame.previous, "RIGHT", 57, 0)
    frame.empty = text(frame, "GameFontHighlight", 322, 109, 295)
    makeDetail(frame)

    frame:SetScript("OnEvent", function(_, event, nextLevel)
        if event == "PLAYER_LEVEL_UP" then
            levelUp = tonumber(nextLevel)
            applyFilter(db.filter)
        elseif ns.IsFarmLocationEvent(event) then
            local current = ns.ReadFarmLocation()
            if ns.FarmLocationChanged(location, current) then
                locationOverride = nil
                applyFilter(db.filter, nil, current)
            end
        elseif event == "BAG_UPDATE_DELAYED" then updateBags() else updateActions() end
    end)
    frame:SetScript("OnShow", function()
        refresh()
        frame:RegisterEvent("PLAYER_LEVEL_UP")
        frame:RegisterEvent("BAG_UPDATE_DELAYED")
        frame:RegisterEvent("PLAYER_REGEN_DISABLED")
        frame:RegisterEvent("PLAYER_REGEN_ENABLED")
        ns.RegisterFarmLocationEvents(frame)
        ticker = C_Timer.NewTicker(60, refresh)
    end)
    frame:SetScript("OnHide", function()
        frame:UnregisterAllEvents()
        if not ns.DockFarmPanel then levelOverride = nil end
        locationOverride = nil
        levelUp = nil
        if ticker then
            ticker:Cancel()
            ticker = nil
        end
    end)
    if ns.DockFarmPanel then
        frame.myRuns:Hide()
        frame.farmNext:Hide()
        ns.DockFarmPanel("farms", frame, close)
    else table.insert(UISpecialFrames, frame:GetName()) end
    frame.search = ns.CreateFarmSearch(frame, 206, "Find farm, drop or zone", function(words)
        searchWords = words
        locationOverride = nil
        applyFilter(db.filter)
    end)
    frame.search:SetPoint("TOPLEFT", 281, -10)
end

local function ensureWindow()
    if type(ForeverFarmWatchDB) ~= "table" then ForeverFarmWatchDB = {} end
    local db = ForeverFarmWatchDB
    if db.filter ~= "events" and db.filter ~= "anytime" and db.filter ~= "gray" and db.filter ~= "yield" then db.filter = "all" end
    if type(db.lastItem) ~= "table" then db.lastItem = {} end
    if not window then createWindow() end
end

function ns.OnTrackingChanged()
    if window and window:IsShown() then updateActions() end
    if ns.RefreshFarmMapRoute then ns.RefreshFarmMapRoute() end
end

function ns.OnFarmRouteStepChanged(target)
    local routeID = ns.GetFarmRouteID(target)
    if selected and ns.GetFarmRouteID(selected.target) == routeID and window:IsShown() then drawRoute(selected.target) end
    if ns.GetFarmRouteID(ns.GetTrackedItemID()) == routeID then ns.RefreshTrackedRoute() end
end

function ns.OpenFarmBrowser()
    ensureWindow()
    if ns.ActivateFarmWorkspacePage then ns.ActivateFarmWorkspacePage("farms") end
    if not window:IsShown() then window:Show() end
end

function ns.OpenFarmWatchItem(itemID, preferYield)
    ns.OpenFarmBrowser()
    for _, entry in ipairs(entries) do
        if entry.target.itemID == itemID then
            if not ns.MatchesFarmSearch(entry.searchText, searchWords) then window.search:SetText("") end
            locationOverride = not ns.MatchesFarmLocation(entry.target, ns.ReadFarmLocation()) and "all" or nil
            -- Opening a tracker/map target must still work with a narrower saved level filter.
            if not ns.MatchesFarmLevel(entry.target, ns.GetFarmLevelMode(), playerLevel()) then
                levelOverride = "all"
            else
                levelOverride = nil
            end
            local key = ForeverFarmWatchDB.filter
            local keep = key == targetGroup(entry.target) or key == "all" or (key == "yield" and entry.estimate)
            if preferYield and entry.estimate then
                applyFilter("yield", itemID)
            else
                applyFilter(keep and key or (entry.target.yieldFarm and "yield" or "all"), itemID)
            end
            return
        end
    end
end

function ForeverFarmWatch_Toggle()
    if ns.ToggleFarmWorkspace then ns.ToggleFarmWorkspace() return end
    ensureWindow()
    window:SetShown(not window:IsShown())
end

SLASH_FOREVERFARMWATCH1 = "/farmwatch"
SlashCmdList.FOREVERFARMWATCH = function(message)
    local verb, argument = (message or ""):lower():match("^%s*(%a+)%s*(.-)%s*$")
    if verb == "camps" then
        if argument == "on" or argument == "off" then ns.SetCampDetectionEnabled(argument == "on") end
        print("Farm Watch: Automatic camps " .. (ns.GetCharacterSettings().discoverCamps ~= false and "on." or "off.")
            .. " Use /farmwatch camps on or /farmwatch camps off.")
        return
    elseif verb == "route" then
        local best
        local tracked = ns.GetTrackedItemID()
        for _, farm in ipairs(ns.GetFarmCatalog()) do
            local route = ns.GetFarmRoute(farm)
            if route and route.id == argument then
                if farm.itemID == tracked then best = farm; break end
                if not best or farm.itemID < best.itemID then best = farm end
            end
        end
        if best then ns.OpenFarmWatchItem(best.itemID) else print("Farm Watch: copy a route command from the SunderCore farm guide.") end
        return
    elseif verb == "web" and argument == "" then
        showWebGuide(window and window:IsShown() and selected and selected.target or ns.GetTrackedFarmTarget())
        return
    end
    local photoLevel = type(message) == "string" and message:lower():match("^%s*level%s+(%d+)%s*$")
    if photoLevel then
        print("Farm Watch: " .. ns.DescribeLevelPhoto(tonumber(photoLevel)))
        return
    end
    if type(message) == "string" and message:lower():match("^%s*camera%s+preview%s*$") then
        local ok, reason = ns.PreviewLevelCamera()
        if not ok then print("Farm Watch: " .. reason) end
        return
    end
    local command = type(message) == "string" and message:lower():match("^%s*(%a+)%s*$")
    if command == "level" then
        print("Farm Watch: " .. ns.DescribeLevelPhoto())
    elseif command == "home" then
        if ns.OpenFarmWorkspace then ns.OpenFarmWorkspace("home") else ns.OpenFarmBrowser() end
    elseif command == "farms" then
        ns.OpenFarmBrowser()
    elseif command == "faire" or command == "darkmoon" then
        ns.OpenFarmWorkspace("faire")
    elseif command == "runs" then
        ns.OpenRunJournal()
    elseif command == "mail" then
        ns.OpenFarmBankMail()
    elseif command == "mailfill" then
        ns.PrepareBankMailDraft()
    elseif command == "watchlist" then
        ns.OpenFarmWorkspace("watch")
    elseif command == "recipes" then
        ns.OpenFarmWorkspace("recipes")
    elseif command == "next" then
        ns.OpenNextFarm()
    elseif command == "sells" then
        ns.OpenFarmWorkspace("sells")
    elseif command == "craft" then
        ns.OpenNextCraft()
    elseif command == "professions" then
        ns.OpenFarmWorkspace("craft")
    else
        ForeverFarmWatch_Toggle()
    end
end
