local _, ns = ...
local journal
local view, mode, page = "rank", "mine", 1
local sameLevelOnly, levelUp, waitingForInfo, queued
local payouts, settlements, payoutRefreshQueued = true
local entries, targets = {}, {}
local PAGE_SIZE = 6

local function playerLevel()
    local level = tonumber(UnitLevel("player"))
    if levelUp and (not level or level < levelUp) then return levelUp end
    levelUp = nil
    if level and level > 0 then return level end
end

local function label(parent, font, x, y, width, value)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", x, -y)
    fs:SetWidth(width)
    fs:SetJustifyH("LEFT")
    if value then fs:SetText(value) end
    return fs
end

local function button(parent, caption, x, y, width, handler)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 23)
    b:SetPoint("TOPLEFT", x, -y)
    b:SetText(caption)
    b:SetScript("OnClick", handler)
    return b
end

local function closeTooltip(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function showHelp(owner, title, message)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText(title)
    GameTooltip:AddLine(message, 0.87, 0.91, 0.88, true)
    GameTooltip:Show()
end

local function help(b, title, message)
    b:SetScript("OnEnter", function(self) showHelp(self, title, message) end)
    b:SetScript("OnLeave", closeTooltip)
    b:SetScript("OnHide", closeTooltip)
end

local function draw()
    local ranked = view == "rank"
    local level = playerLevel()
    journal.ranked:SetEnabled(not ranked)
    journal.history:SetEnabled(ranked)
    journal.camps:SetText(ns.GetCharacterSettings().discoverCamps ~= false and "Auto camps: on" or "Auto camps: off")
    journal.mode:SetShown(ranked)
    journal.scope:SetShown(ranked)
    journal.reprice:SetShown(ranked and not payouts)
    journal.togglePayouts:SetText(payouts and "Show loot value" or "Show payouts")
    journal.mode:SetText(mode == "mine" and ("My level (%s)"):format(level or "?") or mode == "gathering" and "Gathering" or "All routes")
    journal.scope:SetText(sameLevelOnly and ("Runs at level %s"):format(level or "?") or "All run levels")
    journal.description:SetText(ranked and payouts and "Settled routes rank first. Cash per hour uses confirmed amounts and the full timed sample." or
        ranked and "Hourly value uses your recorded loot and coin at current prices, divided by total time." or
        payouts and "Cash earned so far, after confirmed deposit losses. Click a run to compare it with its opening estimate." or
        "This character’s finished runs, newest first. Each report keeps its original prices.")
    journal.countHeader:SetText(ranked and "Runs" or "Level")
    journal.rateHeader:SetText(payouts and "Cash so far/hr" or ranked and "Current value/hr" or "Saved value/hr")
    local pages = math.max(1, math.ceil(#entries / PAGE_SIZE))
    page = math.min(math.max(1, page), pages)
    journal.pages:SetText(("%d / %d"):format(page, pages))
    journal.prev:SetEnabled(page > 1)
    journal.next:SetEnabled(page < pages)
    local anyPartial = false
    for i, row in ipairs(journal.rows) do
        local entry = entries[(page - 1) * PAGE_SIZE + i]
        closeTooltip(row)
        row.entry = entry
        row:SetShown(entry ~= nil)
        if entry then
            local target = ranked and entry.target or targets[entry.itemID]
            row.target = target or entry
            row.name:SetText(entry.name)
            if ranked then
                local routeLevel = ns.FarmLevelLabel(row.target)
                row.sub:SetText((row.target.zone or "") .. (payouts and ("  ·  %d/%d settled"):format(entry.closedRuns, entry.runs)
                    or (routeLevel and ("  ·  " .. routeLevel) or "")))
            else
                row.sub:SetText(entry.finishedAt and date("%b %d, %Y  %H:%M", entry.finishedAt) or "Saved run")
            end
            row.count:SetText(tostring(ranked and entry.runs or entry.level or "—"))
            row.time:SetText(ns.FormatRunTime(entry.elapsed))
            row.kills:SetText(tostring(ranked and entry.kills or entry.allKills))
            local amount = ranked and entry.knownPerHour or entry.grossKnownPerHour
            local partial = ranked and entry.partial or (entry.unknownItems or 0) > 0
            if ranked and payouts then
                partial = not entry.cashSettled
                row.rate:SetText(entry.hasObservedCash and entry.cashPerHour and (ns.FormatPayoutMoney(entry.cashPerHour) .. (partial and "*" or "")) or "Pending")
            elseif payouts then
                local settled = settlements.byRunID[entry.runID]
                local cash, status = ns.FarmPayoutRate(settled, entry.elapsed)
                partial = status ~= "Settled"
                row.rate:SetText(cash and (ns.FormatPayoutMoney(cash) .. (partial and "*" or "")) or status)
            else
                row.rate:SetText((partial and amount and "≥ " or "") .. ns.FormatMoney(amount and math.floor(amount + 0.5)))
            end
            anyPartial = anyPartial or partial
            row.rate:SetTextColor(1, partial and 0.75 or 0.89, partial and 0.48 or 0.68)
            row.route:SetShown(target ~= nil and target.startMode ~= "camp")
            row.map:SetDestination(ranked and target or ns.FarmRunMapLocation(entry, target), "Map")
        end
    end
    journal.empty:SetShown(#entries == 0)
    local emptyText = "Choose a farm and open Run details to start recording. Your finished runs will appear here."
    if ranked and sameLevelOnly then
        emptyText = "No timed runs here at your current level. Choose All run levels to include earlier runs."
    elseif ranked then
        emptyText = "No measured routes match this view. Finish a timed run or change the route filter."
    end
    journal.empty:SetText(emptyText)
    journal.browse:SetShown(#entries == 0)
    journal.hint:SetText(payouts and (anyPartial and "* Cash to date. Some stock or attribution is still open." or "Click a run to review its payouts.") or
        anyPartial and (ranked and "Partly priced routes rank last. ≥ shows their known value." or "≥ shows the known value. Some loot has no price.") or
        (#entries > 0 and "Click a row to review its loot." or ""))
end

local function refresh()
    if not journal or not journal:IsShown() then return end
    waitingForInfo = false
    if view == "rank" then
        entries = ns.GetMeasuredRouteRanks(mode, playerLevel(), sameLevelOnly, {rankBasis = payouts and "cash" or "gross"})
        for _, row in ipairs(entries) do
            if row.pendingItemInfo then waitingForInfo = true break end
        end
    else
        entries, targets = ns.GetRouteRunHistory(), {}
        settlements = payouts and ns.GetFarmRunSettlements({ reports = entries }) or nil
        for _, target in ipairs(ns.GetFarmCatalog()) do targets[target.itemID] = target end
    end
    draw()
end

local function setView(nextView)
    view, page = nextView, 1
    refresh()
end

local function createJournal()
    journal = CreateFrame("Frame", "ForeverFarmWatchJournalFrame", UIParent, "BackdropTemplate")
    journal:Hide()
    journal:SetSize(642, 422)
    journal:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    journal:SetFrameStrata("DIALOG")
    journal:SetClampedToScreen(true)
    journal:SetMovable(true)
    journal:EnableMouse(true)
    journal:RegisterForDrag("LeftButton")
    journal:SetScript("OnDragStart", journal.StartMoving)
    journal:SetScript("OnDragStop", journal.StopMovingOrSizing)
    journal:SetBackdrop({ bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize=12, insets={left=3, right=3, top=3, bottom=3} })
    journal:SetBackdropColor(0.042, 0.064, 0.068, 0.99)
    journal:SetBackdropBorderColor(0.54, 0.52, 0.39)
    local close = CreateFrame("Button", nil, journal, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() journal:Hide() end)
    label(journal, "GameFontNormalLarge", 16, 16, 275, "My runs")
    local mail = button(journal, "Bank mail", 361, 11, 101, function() ns.OpenFarmBankMail() end)
    journal.reprice = button(journal, "Refresh prices", 248, 11, 104, refresh)
    journal.togglePayouts = button(journal, "Show payouts", 477, 11, 129, function()
        payouts = not payouts
        refresh()
    end)
    journal.ranked = button(journal, "Ranked routes", 15, 48, 112, function() setView("rank") end)
    journal.history = button(journal, "Run history", 130, 48, 103, function() setView("history") end)
    journal.camps = button(journal, "", 236, 48, 111, function()
        ns.SetCampDetectionEnabled(ns.GetCharacterSettings().discoverCamps == false)
        refresh()
    end)
    help(journal.camps, "Automatic camp recording", "Three consecutive kills of the same creature near one spot within two minutes start a run from the first kill. Leaving the camp or three idle minutes saves it. Turning this off saves an open automatic run.")
    journal.mode = button(journal, "", 351, 48, 126, function()
        mode = mode == "mine" and "gathering" or mode == "gathering" and "all" or "mine"
        setView("rank")
    end)
    help(journal.mode, "Routes to compare", "My level includes routes whose highest target is at or below your level and camps you recorded at this level or earlier. Click to switch to Gathering or All routes.")
    journal.scope = button(journal, "", 481, 48, 145, function()
        sameLevelOnly = not sameLevelOnly
        setView("rank")
    end)
    help(journal.scope, "Level when you farmed", "Click to include only runs you started at your current level. All run levels includes older records with an unknown level.")
    journal.description = label(journal, "GameFontHighlightSmall", 17, 84, 606)
    label(journal, "GameFontNormalSmall", 18, 113, 214, "Route")
    journal.countHeader = label(journal, "GameFontNormalSmall", 247, 113, 51)
    label(journal, "GameFontNormalSmall", 304, 113, 69, "Time")
    label(journal, "GameFontNormalSmall", 380, 113, 46, "Kills")
    journal.rateHeader = label(journal, "GameFontNormalSmall", 431, 113, 123)
    journal.rows = {}
    for i = 1, PAGE_SIZE do
        local row = CreateFrame("Button", nil, journal)
        row:SetSize(612, 39)
        row:SetPoint("TOPLEFT", 15, -133 - (i - 1) * 41)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.name = label(row, "GameFontHighlight", 3, 2, 220)
        row.sub = label(row, "GameFontHighlightSmall", 3, 21, 220)
        row.name:SetWordWrap(false)
        row.sub:SetWordWrap(false)
        row.sub:SetTextColor(0.65, 0.79, 0.76)
        row.count = label(row, "GameFontHighlightSmall", 232, 10, 51)
        row.time = label(row, "GameFontHighlightSmall", 289, 10, 72)
        row.kills = label(row, "GameFontHighlightSmall", 365, 10, 49)
        row.rate = label(row, "GameFontHighlight", 416, 9, 94)
        row:SetScript("OnClick", function(self)
            if not self.entry then return end
            if payouts then ns.OpenRunPayouts(self.entry.latestRun or self.entry)
            else ns.OpenRouteRunHistory(self.target, self.entry.latestRun or self.entry) end
        end)
        row:SetScript("OnEnter", function(self)
            if not self.entry then return end
            local entry = self.entry
            local summary = view == "rank" and ("%d looted items across %d timed runs."):format(entry.units, entry.runs)
                or ns.FormatRunDrops(entry) .. "."
            if entry.elapsed > 0 then
                local kills = view == "rank" and entry.kills or entry.allKills
                summary = summary .. (" %.1f kills per hour."):format(kills * 3600 / entry.elapsed)
            end
            if (entry.unknownItems or 0) > 0 then
                summary = summary .. (" Missing prices for %d item types."):format(entry.unknownItems)
            end
            showHelp(self, entry.name, summary)
        end)
        row:SetScript("OnLeave", closeTooltip)
        row:SetScript("OnHide", closeTooltip)
        row.route = button(row, "Route", 551, 6, 59, function()
            if row.target then
                if not ns.ActivateFarmWorkspacePage then journal:Hide() end
                ns.OpenFarmWatchItem(row.target.itemID, row.target.yieldModel or row.target.yieldFarm)
            end
        end)
        row.map = ns.CreateFarmMapButton(row,508,6,42)
        journal.rows[i] = row
    end
    journal.empty = label(journal, "GameFontHighlight", 32, 185, 574)
    journal.empty:SetJustifyH("CENTER")
    journal.browse = button(journal, "Browse farms", 263, 222, 116, function() ns.OpenFarmBrowser() end)
    journal.prev = button(journal, "Prev", 15, 385, 56, function() page = page - 1 draw() end)
    journal.pages = label(journal, "GameFontHighlightSmall", 81, 391, 60)
    journal.next = button(journal, "Next", 143, 385, 56, function() page = page + 1 draw() end)
    journal.hint = label(journal, "GameFontHighlightSmall", 213, 391, 418)
    journal:SetScript("OnShow", function(self)
        self:RegisterEvent("PLAYER_LEVEL_UP")
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        refresh()
    end)
    journal:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        waitingForInfo = false
    end)
    journal:SetScript("OnEvent", function(_, event, value, success)
        if event == "PLAYER_LEVEL_UP" then
            levelUp = tonumber(value)
            refresh()
        elseif success and waitingForInfo and not queued then
            queued = true
            C_Timer.After(0, function()
                queued = nil
                if waitingForInfo then refresh() end
            end)
        end
    end)
    if ns.DockFarmPanel then
        mail:Hide()
        ns.DockFarmPanel("runs", journal, close)
    else table.insert(UISpecialFrames, journal:GetName()) end
end

function ns.OnRunArchived()
    if ns.QueueFarmPayoutExport then ns.QueueFarmPayoutExport() end
    ns.ShareFarmRunHistory()
    refresh()
    if ns.RefreshRunPayoutsIfShown then ns.RefreshRunPayoutsIfShown() end
    ns.RefreshFarmBankMailIfShown()
    if ns.RefreshNextFarmIfShown then ns.RefreshNextFarmIfShown() end
end

function ns.OnFarmPostingCostsChanged()
    if ns.QueueFarmPayoutExport then ns.QueueFarmPayoutExport() end
    local listShown = journal and journal:IsShown() and payouts
    local homeShown = ns.IsFarmHomeShown and ns.IsFarmHomeShown()
    local pickShown = ns.IsNextFarmShown and ns.IsNextFarmShown()
    local reportShown = ns.IsRouteRunReportShown()
    if payoutRefreshQueued or not (listShown or reportShown or ns.AreRunPayoutsShown() or ns.IsFarmBankMailShown() or homeShown or pickShown) then return end
    payoutRefreshQueued = true
    C_Timer.After(0, function()
        payoutRefreshQueued = nil
        if payouts then refresh() end
        if pickShown then ns.RefreshNextFarmIfShown() end
        ns.RefreshRunPayoutsIfShown()
        ns.RefreshRouteRunPayoutIfShown()
        ns.RefreshFarmBankMailIfShown()
        if ns.RefreshFarmHomePayout then ns.RefreshFarmHomePayout() end
    end)
end

ns.OnFarmBankMailChanged = ns.OnFarmPostingCostsChanged

function ns.OpenRunJournal()
    if not journal then createJournal() end
    if ns.ActivateFarmWorkspacePage then ns.ActivateFarmWorkspacePage("runs") end
    journal:Show()
    if not ns.ActivateFarmWorkspacePage then journal:Raise() end
end
