local _, ns = ...
local panel, viewed, currentFarm, ticker
local suggestedPace, settledRuns
local history, historyIndex, historyRevision = {}, nil, nil
local page, PAGE_SIZE = 1, 5

function ns.FormatRunTime(seconds)
    seconds = math.floor(seconds or 0)
    local minutes = math.floor(seconds / 60)
    if minutes >= 60 then return ("%d:%02d:%02d"):format(math.floor(minutes / 60), minutes % 60, seconds % 60) end
    return ("%d:%02d"):format(minutes, seconds % 60)
end

local function money(amount)
    return ns.FormatMoney(amount and math.floor(amount + 0.5))
end

local function text(parent, font, x, y, width, value)
    local label = parent:CreateFontString(nil, "OVERLAY", font)
    label:SetPoint("TOPLEFT", x, -y)
    label:SetJustifyH("LEFT")
    label:SetWidth(width)
    if value then label:SetText(value) end
    return label
end

local function button(parent, value, width, handler)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 23)
    b:SetText(value)
    b:SetScript("OnClick", handler)
    return b
end

local function estimateMoney(full, known, priced)
    if full ~= nil then return money(full) end
    if known and (known > 0 or (priced or 0) > 0) then return "≥ " .. money(known) end
    return "—"
end

local function comparison(report)
    if not report then return "Starting the run saves its opening forecast." end
    if report.estimateBasis then
        local runs = report.estimateRuns or 0
        return ("Opening forecast used %d prior %s · %s farmed."):format(
            runs, runs == 1 and "run" or "runs", ns.FormatRunTime(report.estimateElapsed))
    end
    if not report.hasModel then return "This run started without an hourly forecast." end
    if not report.estimatedPerHour then return "The opening estimate is missing one or more TSM prices." end
    if not report.modeledPerHour then return "The comparison needs elapsed time and prices for the modeled drops." end
    if report.estimatedPerHour == 0 then return "The opening estimate was zero." end
    return ("Modeled loot reached %.0f%% of the opening estimate."):format(100 * report.modeledPerHour / report.estimatedPerHour)
end

local function reprice()
    local e = ns.GetRouteHistoryForecast(viewed.itemID or viewed.routeID)
    local sale = e and e.sale
    if not e and currentFarm then
        e = ns.EstimateFarmYield(currentFarm, suggestedPace)
        sale = ns.GetProjectedSaleEstimate(e)
    end
    panel.forecast:SetText("Next run · gross loot / hr   " .. (e and estimateMoney(e.perHour, e.knownPerHour, e.priced) or "—"))
    if e and e.runs then
        local scope = e.basis == "Past runs at this level" and "at this level" or "across levels"
        panel.sample:SetText(("%d timed %s %s · %s farmed · current TSM and vendor prices"):format(
            e.runs, e.runs == 1 and "run" or "runs", scope, ns.FormatRunTime(e.elapsed)))
    else
        panel.sample:SetText(e and "Route model at your selected pace." or "Finish a timed run here to build a forecast.")
    end
    panel.sale:SetText(sale and ("Expected sales / hr   " .. estimateMoney(sale.perHour, sale.knownPerHour, sale.knownItems)
        .. (sale.partial and "   ·   missing sale data" or "")) or "")
end

local function availableFarm(itemID)
    for _, target in ipairs(ns.GetFarmCatalog()) do
        if target.itemID == itemID and ns.GetFarmRoute(target) then return target end
    end
end

local function loadHistory(runID)
    history = ns.GetRouteRunHistory(viewed.itemID or viewed.routeID)
    settledRuns = nil
    historyRevision = ns.GetRouteHistoryRevision()
    historyIndex = nil
    if not runID then return end
    for index, saved in ipairs(history) do
        if saved.runID == runID then historyIndex = index return end
    end
    if #history > 0 then historyIndex = 1 end
end

local function waitingForKill()
    local armed = ns.GetArmedRouteID()
    return armed ~= nil and armed == ns.GetFarmRouteID(viewed)
end

local function drawReport(active)
    if not (panel and panel:IsShown() and viewed) then return end
    if historyRevision ~= ns.GetRouteHistoryRevision() then
        loadHistory(historyIndex and history[historyIndex].runID)
        reprice()
    end
    local live = active and ns.IsSameFarmRoute(active, viewed.itemID or viewed.routeID) and active or nil
    local waiting = waitingForKill()
    local current = live ~= nil or waiting
    local index = historyIndex or (not current and #history > 0 and 1)
    local report = index and history[index] or live
    local isActive = report and report.active
    panel.payouts.report = index and report or nil
    panel.payouts:SetEnabled(panel.payouts.report ~= nil)
    local title = report and report.name or viewed.name
    panel.name:SetText(title)
    local status = isActive and "Recording" or index == 1 and "Last finished run" or report and "Finished run" or "Ready"
    if waiting and not report then status = "Waiting for first route kill" end
    if report and not isActive and report.finishedAt and date then
        status = status .. "  ·  " .. date("%b %d, %Y %H:%M", report.finishedAt)
    end
    if report and report.level then status = status .. "  ·  Level " .. report.level end
    local zone = report and report.zone or viewed.zone
    panel.map:SetDestination(ns.FarmRunMapLocation(report, viewed))
    panel.status:SetText(status .. (zone and ("  ·  " .. zone) or ""))
    panel.historyPosition:SetText(index and ("Saved %d of %d%s"):format(index, #history, waiting and " · Armed" or "")
        or current and ("%s  ·  %d saved"):format(waiting and "Armed" or "Live", #history) or "")
    panel.historyNav:SetShown(#history > 0)
    panel.newer:SetEnabled(index and (index > 1 or current) or false)
    panel.older:SetEnabled((index or 0) < #history)
    panel.latest:SetText(waiting and "Waiting" or live and "Live" or "Latest")
    panel.latest:SetEnabled(index and (current or index > 1) or false)
    local kills = report and report.allKills or 0
    local units = report and report.totalUnits or 0
    local killsText = report and report.killFilter and ("%d kills (%d target)"):format(kills, report.kills)
        or ("%d kills"):format(kills)
    local timing = report and (report.startMode == "camp" and "from first camp kill"
        or report.startMode == "firstKill" and "from first kill" or "from manual start") or "elapsed"
    panel.stats:SetText(("%s %s    ·    %s    ·    %d items"):format(ns.FormatRunTime(report and report.elapsed), timing, killsText, units))
    panel.drops:SetText(report and ns.FormatRunDrops(report) or "")
    local partial = report and report.unknownItems > 0
    local valued = report and (report.grossPerHour or report.grossKnownPerHour)
    panel.actual:SetText(money(valued) .. (partial and "*" or ""))
    local payout
    if index then
        settledRuns = settledRuns or ns.GetFarmRunSettlements().byRunID
        payout = settledRuns[report.runID]
    end
    if payout then
        local cashPerHour, state = ns.FarmPayoutRate(payout, report.elapsed)
        panel.cashRate:SetText(cashPerHour and ns.FormatPayoutMoney(cashPerHour) or state)
    else
        panel.cashRate:SetText(isActive and "After finish" or "—")
    end
    panel.expected:SetText(report and estimateMoney(report.estimatedPerHour, report.estimatedKnownPerHour, report.estimatedPriced) or "—")
    panel.compare:SetText(comparison(report))
    if payout then
        panel.cash:SetText(("Confirmed %s · %d/%d sold · %d awaiting sale match%s"):format(
            ns.FormatPayoutMoney(payout.knownNet), payout.attributedUnits, payout.totalUnits, payout.remainingUnits,
            payout.net == nil and " · settlement pending" or ""))
    else
        panel.cash:SetText(isActive and "Sale matching begins when this run finishes." or "")
    end
    local pace = ""
    if report and report.estimatedPace then
        local measured = report.killsPerHour and ("%.0f"):format(report.killsPerHour) or "—"
        local assumed = report.estimatedPace % 1 == 0 and tostring(report.estimatedPace) or ("%.1f"):format(report.estimatedPace)
        pace = ("Target kills / hour  %s measured  ·  %s assumed"):format(measured, assumed)
    end
    panel.pace:SetText(pace)
    if report then
        local total = report.grossValue or report.grossKnownValue
        local note = partial and ("  ·  *%d unpriced item types"):format(report.unknownItems) or ""
        panel.total:SetText(("Total %s (includes %s coin)%s"):format(money(total), money(report.coin), note))
    else
        panel.total:SetText(waiting and "Your first qualifying kill starts the clock and counts as kill one."
            or "All personal loot counts from Start to Finish, including travel.")
    end
    local items = report and report.items or {}
    local pages = math.max(1, math.ceil(#items / PAGE_SIZE))
    page = math.min(page, pages)
    for i, row in ipairs(panel.rows) do
        local item = items[(page - 1) * PAGE_SIZE + i]
        row:SetShown(item ~= nil)
        if item then
            row.item:SetText(item.name or ("Item %d"):format(item.itemID))
            row.qty:SetText(tostring(item.count))
            row.value:SetText(money(item.unitPrice and item.unitPrice * item.count))
            row.source:SetText(item.source == "Item info pending" and "Loading" or item.source or "Unpriced")
        end
    end
    panel.empty:SetShown(#items == 0)
    panel.empty:SetText(isActive and "Recording. Items appear here as you loot them." or report and "This run recorded no items."
        or waiting and "Loot recording begins with your first route kill." or "Start a run to record what you loot.")
    panel.pages:SetText(("%d / %d"):format(page, pages))
    panel.prev:SetEnabled(page > 1)
    panel.next:SetEnabled(page < pages)
    panel.action:SetText(isActive and "Finish run" or active and "View active run"
        or waiting and (index and "Back to waiting" or "Keep waiting")
        or viewed.startMode == "camp" and "Auto-detected camp"
        or not currentFarm and "Route unavailable" or historyIndex and "Start new run" or "Start run")
    panel.action:SetEnabled(active ~= nil or currentFarm ~= nil)
    panel.startNow:SetShown(waiting and currentFarm ~= nil)
    panel.priceNote:SetShown(not panel.startNow:IsShown())
end

function ns.IsRouteRunReportShown()
    return panel and panel:IsShown() and panel.payouts.report ~= nil
end

function ns.RefreshRouteRunPayoutIfShown()
    if not ns.IsRouteRunReportShown() then return end
    settledRuns = nil
    drawReport(ns.GetActiveRouteRun())
end

local function drawLive(active)
    drawReport(active)
    if ns.UpdateRunTracker then ns.UpdateRunTracker(active) end
    if ns.UpdateFarmSummaryRun then ns.UpdateFarmSummaryRun(active) end
end

local function refresh()
    drawLive(ns.GetActiveRouteRun())
end

function ns.OnRouteRunChanged()
    local active = ns.GetActiveRouteRun()
    if ns.RefreshCatalogRunAction then ns.RefreshCatalogRunAction(active) end
    if active and not ticker then
        ticker = C_Timer.NewTicker(1, refresh)
    elseif not active and ticker then
        ticker:Cancel()
        ticker = nil
    end
    drawLive(active)
end

local function toggleRun(overrideWait)
    local active = ns.GetActiveRouteRun()
    if active then
        if ns.IsSameFarmRoute(active, viewed.itemID or viewed.routeID) and not historyIndex then
            ns.StopRouteRun()
        else
            local tracked = ns.GetTrackedFarmTarget()
            ns.OpenRouteRun(tracked and ns.IsSameFarmRoute(active, tracked.itemID) and tracked or active)
        end
        return
    end
    if waitingForKill() and not overrideWait then
        if historyIndex then
            page, historyIndex = 1, nil
            drawReport(nil)
        else
            panel:Hide()
        end
        return
    end
    currentFarm = availableFarm(viewed.itemID)
    if not currentFarm then drawReport(nil) return end
    local farm = currentFarm
    local tracked = ns.GetTrackedFarmTarget()
    if overrideWait and tracked and ns.IsSameFarmRoute(tracked, farm.itemID) then farm = tracked end
    if ns.GetTrackedItemID() ~= farm.itemID then ns.ToggleTracking(farm, true) end
    if ns.GetTrackedItemID() == farm.itemID then
        page, historyIndex = 1, nil
        if ns.StartRouteRun(farm, suggestedPace) then suggestedPace = nil end
    end
end

local function moveHistory(offset)
    local active = ns.GetActiveRouteRun()
    local live = active and ns.IsSameFarmRoute(active, viewed.itemID or viewed.routeID)
    local index = (historyIndex or ((live or waitingForKill()) and 0 or 1)) + offset
    if index < 0 or index > #history then return end
    page, historyIndex = 1, index > 0 and index or nil
    drawReport(active)
end

local function createPanel()
    panel = CreateFrame("Frame", "ForeverFarmWatchRunFrame", UIParent, "BackdropTemplate")
    panel:Hide()
    panel:SetSize(464, 517)
    panel:SetPoint("CENTER", UIParent, "CENTER", 40, 0)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel:SetBackdrop({ bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize=12, insets={left=3,right=3,top=3,bottom=3} })
    panel:SetBackdropColor(0.042, 0.064, 0.068, 0.98)
    panel:SetBackdropBorderColor(0.54, 0.52, 0.39)
    table.insert(UISpecialFrames, panel:GetName())
    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() panel:Hide() end)
    text(panel, "GameFontNormalSmall", 17, 15, 75, "Route run")
    panel.historyPosition = text(panel, "GameFontHighlightSmall", 100, 15, 125)
    panel.historyNav = CreateFrame("Frame", nil, panel)
    panel.historyNav:SetSize(190, 23)
    panel.historyNav:SetPoint("TOPRIGHT", -43, -7)
    panel.newer = button(panel.historyNav, "Newer", 62, function() moveHistory(-1) end)
    panel.newer:SetPoint("LEFT")
    panel.older = button(panel.historyNav, "Older", 62, function() moveHistory(1) end)
    panel.older:SetPoint("LEFT", panel.newer, "RIGHT", 2, 0)
    panel.latest = button(panel.historyNav, "Latest", 62, function()
        page, historyIndex = 1, nil
        drawReport(ns.GetActiveRouteRun())
    end)
    panel.latest:SetPoint("LEFT", panel.older, "RIGHT", 2, 0)
    panel.name = text(panel, "GameFontNormalLarge", 17, 35, 328)
    panel.map = ns.CreateFarmMapButton(panel,359,32,88,function() panel:Hide() end)
    panel.status = text(panel, "GameFontHighlightSmall", 17, 61, 425)
    panel.forecast = text(panel, "GameFontNormal", 17, 85, 354)
    panel.sample = text(panel, "GameFontHighlightSmall", 17, 106, 430)
    panel.sale = text(panel, "GameFontHighlightSmall", 17, 122, 430)
    panel.reprice = button(panel, "Reprice", 72, reprice)
    panel.reprice:SetPoint("TOPRIGHT", -16, -78)
    panel.stats = text(panel, "GameFontHighlight", 17, 150, 430)
    local statsHelp = CreateFrame("Frame", nil, panel)
    statsHelp:SetAllPoints(panel.stats)
    statsHelp:EnableMouse(true)
    statsHelp:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Kills during this run")
        GameTooltip:AddLine("Counts killing blows by you or your active pet. Target kills match the farm's listed creatures when known.", 1, 1, 1, true)
        GameTooltip:AddLine("The client can hide combat identities, so some kills may be missed.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    statsHelp:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    local function metric(x, caption)
        text(panel, "GameFontNormalSmall", x, 177, 140, caption)
        return text(panel, "GameFontHighlight", x, 197, 143)
    end
    panel.actual = metric(17, "Recorded loot / hr")
    panel.expected = metric(166, "Opening gross / hr")
    panel.cashRate = metric(313, "Confirmed cash / hr")
    panel.compare = text(panel, "GameFontHighlightSmall", 17, 220, 430)
    panel.cash = text(panel, "GameFontHighlightSmall", 17, 239, 430)
    panel.pace = text(panel, "GameFontHighlightSmall", 17, 258, 430)
    panel.total = text(panel, "GameFontHighlightSmall", 17, 280, 430)
    panel.drops = text(panel, "GameFontHighlight", 17, 302, 430)
    text(panel, "GameFontNormalSmall", 17, 327, 195, "Item received")
    text(panel, "GameFontNormalSmall", 220, 327, 38, "Qty")
    text(panel, "GameFontNormalSmall", 266, 327, 92, "Total value")
    text(panel, "GameFontNormalSmall", 366, 327, 81, "Price source")
    panel.rows = {}
    for i = 1, PAGE_SIZE do
        local row = CreateFrame("Frame", nil, panel)
        row:SetSize(430, 20)
        row:SetPoint("TOPLEFT", 17, -349 - (i - 1) * 20)
        row.item = text(row, "GameFontHighlightSmall", 0, 0, 198)
        row.item:SetWordWrap(false)
        row.qty = text(row, "GameFontHighlightSmall", 203, 0, 42)
        row.value = text(row, "GameFontHighlightSmall", 249, 0, 94)
        row.source = text(row, "GameFontHighlightSmall", 349, 0, 82)
        panel.rows[i] = row
    end
    panel.empty = text(panel, "GameFontHighlightSmall", 17, 356, 420, "No items recorded.")
    panel.prev = button(panel, "Prev", 50, function() page = math.max(1, page - 1) refresh() end)
    panel.prev:SetPoint("BOTTOMLEFT", 15, 52)
    panel.pages = text(panel, "GameFontHighlightSmall", 77, 450, 52)
    panel.next = button(panel, "Next", 50, function() page = page + 1 refresh() end)
    panel.next:SetPoint("BOTTOMLEFT", 124, 52)
    panel.action = button(panel, "Start run", 132, function() toggleRun(false) end)
    panel.action:SetPoint("BOTTOMRIGHT", -15, 13)
    panel.payouts = button(panel, "Run payouts", 104, function(self)
        if self.report then ns.OpenRunPayouts(self.report) end
    end)
    panel.payouts:SetPoint("BOTTOMLEFT", 15, 13)
    panel.priceNote = text(panel, "GameFontHighlightSmall", 126, 488, 182, "Loot values use gross prices.")
    panel.startNow = button(panel, "Start now", 104, function()
        if waitingForKill() and not ns.GetActiveRouteRun() then toggleRun(true) end
    end)
    panel.startNow:SetPoint("BOTTOMLEFT", 126, 13)
end

local function openRun(target, saved, showHistory, samplePace)
    if not target then return end
    if not panel then createPanel() end
    if ns.FitFarmDetail then ns.FitFarmDetail(panel) end
    currentFarm = availableFarm(target.itemID)
    page, viewed, suggestedPace = 1, currentFarm or target, samplePace
    loadHistory(saved and saved.runID)
    if showHistory and not historyIndex and #history > 0 then historyIndex = 1 end
    reprice()
    panel:Show()
    drawReport(ns.GetActiveRouteRun())
end

function ns.OpenRouteRun(target, samplePace)
    openRun(target, nil, false, samplePace)
end

function ns.OpenRouteRunHistory(target, saved)
    openRun(target, saved, true)
end
