local _, ns = ...
local events = CreateFrame("Frame")
local card, target, ticker

local characterSettings = ns.GetCharacterSettings

local function tracksYield()
    return target and (target.yieldFarm or (target.yieldModel and characterSettings().trackedYieldView))
end

local function findTarget(itemID)
    if not itemID then return end
    for _, opportunity in ipairs(ns.GetFarmCatalog()) do
        if opportunity.itemID == itemID then return opportunity end
    end
end

function ns.GetTrackedItemID()
    return target and target.itemID
end

function ns.GetTrackedFarmTarget()
    return target
end

local function createCard()
    local frame = CreateFrame("Button", "ForeverFarmWatchTracker", UIParent, "BackdropTemplate")
    frame:Hide()
    frame:SetSize(254, 65)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 11,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    frame:SetBackdropColor(0.048, 0.068, 0.071, 0.95)
    frame:SetBackdropBorderColor(0.39, 0.50, 0.47)
    local db = characterSettings()
    if type(db.trackerX) == "number" and type(db.trackerY) == "number" then
        frame:SetPoint("CENTER", UIParent, "CENTER", db.trackerX, db.trackerY)
    else
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 30, -230)
    end
    frame:RegisterForDrag("LeftButton")
    frame:RegisterForClicks("LeftButtonUp")
    local dragged
    frame:SetScript("OnMouseDown", function() dragged = false end)
    frame:SetScript("OnDragStart", function(self)
        dragged = true
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local cx, cy = UIParent:GetCenter()
        if x and cx then
            db.trackerX, db.trackerY = x - cx, y - cy
            self:ClearAllPoints()
            self:SetPoint("CENTER", UIParent, "CENTER", db.trackerX, db.trackerY)
        end
        ns.PositionFarmTargets()
    end)
    frame:SetScript("OnSizeChanged", ns.PositionFarmTargets)
    frame:SetScript("OnClick", function()
        if not dragged and target and ns.OpenFarmWatchItem then ns.OpenFarmWatchItem(target.itemID, tracksYield()) end
    end)
    frame:SetScript("OnEnter", function(self)
        if not target then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(target.name)
        GameTooltip:AddLine(target.where, 0.87, 0.91, 0.88, true)
        GameTooltip:AddLine("Click to open Farm Watch. Drag to move.", 0.67, 0.82, 0.78)
        GameTooltip:Show()
    end)
    local function hideTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    frame:SetScript("OnLeave", hideTooltip)
    frame:SetScript("OnHide", hideTooltip)

    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetSize(32, 32)
    frame.icon:SetPoint("TOPLEFT", 9, -8)
    frame.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("TOPLEFT", frame.icon, "TOPRIGHT", 8, 0)
    frame.title:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -23, -8)
    frame.title:SetJustifyH("LEFT")
    frame.title:SetWordWrap(false)
    frame.title:SetTextColor(1, 0.83, 0.54)
    frame.progress = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.progress:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -4)
    frame.progress:SetTextColor(0.70, 0.91, 0.84)
    frame.compactStatus = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.compactStatus:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -4)
    frame.compactStatus:SetPoint("TOPRIGHT", frame.title, "BOTTOMRIGHT", 0, -4)
    frame.compactStatus:SetJustifyH("LEFT")
    frame.zone = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.zone:SetPoint("TOPLEFT", 10, -47)
    frame.zone:SetPoint("TOPRIGHT", -9, -47)
    frame.zone:SetJustifyH("LEFT")
    frame.zone:SetWordWrap(false)

    frame.targets = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.targets:SetSize(65, 20)
    frame.targets:SetPoint("TOPRIGHT", -7, -42)
    frame.targets:SetScript("OnClick", function()
        db.hideFarmTargets = not db.hideFarmTargets or nil
        ns.SyncFarmTargets(frame)
    end)
    frame.targets:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Farm targets")
        GameTooltip:AddLine("Show or hide the creature list for this character. Click a creature's name to target it.", 0.87, 0.91, 0.88, true)
        if InCombatLockdown() then GameTooltip:AddLine("List changes apply after combat.", 1, 0.83, 0.54) end
        GameTooltip:Show()
    end)
    frame.targets:SetScript("OnLeave", hideTooltip)
    frame.targets:SetScript("OnHide", hideTooltip)

    frame.routeControls = CreateFrame("Frame", nil, frame)
    frame.routeControls:SetPoint("TOPLEFT", 9, -64)
    frame.routeControls:SetPoint("TOPRIGHT", -9, -64)
    frame.routeControls:SetHeight(73)
    frame.stopLabel = frame.routeControls:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.stopLabel:SetPoint("TOPLEFT", 1, 0)
    frame.stopLabel:SetPoint("TOPRIGHT")
    frame.stopLabel:SetJustifyH("LEFT")
    frame.stopLabel:SetWordWrap(false)
    local function routeButton(title, width, offset, click, below)
        local button = CreateFrame("Button", nil, frame.routeControls, "UIPanelButtonTemplate")
        button:SetSize(width, 21)
        button:SetPoint("BOTTOMLEFT", offset, below and 0 or 25)
        button:SetText(title)
        button:SetScript("OnClick", click)
        return button
    end
    frame.prevStop = routeButton("Back", 54, 0, function()
        ns.SetFarmRouteStep(target, ns.AdjacentFarmRouteStep(target, -1))
    end)
    frame.nextStop = routeButton("Next stop", 84, 57, function()
        ns.SetFarmRouteStep(target, ns.AdjacentFarmRouteStep(target, 1))
    end)
    frame.map = routeButton("Map", 55, 144, function()
        if target then ns.ShowFarmMap(target) end
    end)
    frame.map:SetScript("OnEnter", function(self) ns.ShowFarmRouteTooltip(self, target) end)
    frame.map:SetScript("OnLeave", hideTooltip)
    frame.map:SetScript("OnHide", hideTooltip)
    frame.run = routeButton("Details", 52, 202, function()
        if target then ns.OpenRouteRun(target) end
    end)
    frame.startRun = routeButton("Start run now", 107, 0, function()
        if not target then return end
        if ns.IsSameFarmRoute(ns.GetActiveRouteRun(), target.itemID) then
            ns.StopRouteRun()
        else
            ns.StartRouteRun(target)
        end
    end, true)
    frame.firstKill = routeButton("Start on first kill", 143, 111, function()
        if not target then return end
        if ns.GetArmedRouteID() == ns.GetFarmRouteID(target) then
            ns.DisarmRouteRun()
        else
            ns.ArmRouteRun(target)
        end
    end, true)
    local function runLine(previous)
        local label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if previous then
            label:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -5)
            label:SetPoint("TOPRIGHT", previous, "BOTTOMRIGHT", 0, -5)
        else
            label:SetPoint("TOPLEFT", 10, -145)
            label:SetPoint("TOPRIGHT", -9, -145)
        end
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        label:Hide()
        return label
    end
    frame.runStats = runLine()
    frame.runLoot = runLine(frame.runStats)
    frame.runLoot:SetWordWrap(true)
    frame.runFocus = runLine(frame.runLoot)
    frame.runFocus:SetWordWrap(true)
    frame.runValue = runLine(frame.runFocus)
    frame.runComparison = runLine(frame.runValue)
    frame.runStats:SetTextColor(0.70, 0.91, 0.84)

    local fold = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.fold = fold
    fold:SetSize(20, 20)
    fold:SetPoint("TOPRIGHT", -3, -3)
    fold:SetScript("OnClick", function()
        db.trackerCompact = not db.trackerCompact or nil
        ns.RefreshTrackedRoute()
        ns.SyncFarmTargets(frame)
    end)
    fold:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(db.trackerCompact and "Expand tracker" or "Collapse tracker")
        GameTooltip:AddLine("The route and its recording stay active.", 0.87, 0.91, 0.88)
        GameTooltip:Show()
    end)
    fold:SetScript("OnLeave", hideTooltip)
    fold:SetScript("OnHide", hideTooltip)
    return frame
end

function ns.UpdateRunTracker(report)
    if not card or not target then return end
    local recording = report and ns.IsSameFarmRoute(report, target.itemID) or false
    local compare = recording and report.hasModel or false
    local armed = ns.GetArmedRouteID() == ns.GetFarmRouteID(target)
    local compact = characterSettings().trackerCompact
    card.title:SetText(compact and recording and report.focusName or tracksYield() and (target.yieldModel or target).name or target.name)
    card.compactStatus:SetShown(compact and (recording or armed) or false)
    card.progress:SetShown(not compact or not (recording or armed))
    local npcs = ns.GetFarmTargetNPCIDs(target)
    card.startRun:SetText(recording and "Finish run" or "Start run now")
    card.firstKill:SetShown(not recording and npcs ~= nil and #npcs > 0)
    card.firstKill:SetText(armed and "Cancel first-kill start" or "Start on first kill")
    card.runStats:SetShown(not compact and (recording or armed))
    card.runLoot:SetShown(not compact and recording)
    card.runFocus:SetShown(not compact and recording)
    card.runValue:SetShown(not compact and recording)
    card.runComparison:SetShown(not compact and compare)
    local runID = compare and report.runID or nil
    if card.estimateRunID ~= runID then
        card.estimateRunID = runID
        ns.RefreshTrackedYield()
    end
    if compact then
        card.compactStatus:SetText(recording and ("Recording %s · %d kills · %d looted"):format(ns.FormatRunTime(report.elapsed), report.allKills, report.focusCount)
            or armed and "Waiting for first route kill" or "")
        card:SetHeight(47)
        return
    end
    if not recording then
        if armed then card.runStats:SetText("Waiting for first route kill") end
        card:SetHeight(armed and 166 or card.routeControls:IsShown() and 145 or 65)
        return
    end
    local kills = report.killFilter and ("Target kills %d  ·  All kills %d"):format(report.kills, report.allKills)
        or ("Kills %d"):format(report.allKills)
    card.runStats:SetText(("Recording %s  ·  %s"):format(ns.FormatRunTime(report.elapsed), kills))
    local loot = report.lastLoot
    card.runLoot:SetText(loot and ("Last loot: %s ×%d"):format(loot.name, loot.count) or "Waiting for loot")
    card.runFocus:SetText(ns.FormatRunDrops(report))
    local amount = report.grossPerHour or report.grossKnownPerHour
    local value = ns.FormatMoney(amount and math.floor(amount + 0.5))
    card.runValue:SetText(("Loot value %s/hr%s  ·  Items %d"):format(value, report.unknownItems > 0 and " (partial)" or "", report.totalUnits))
    if compare then
        local pace = report.modeledPerHour and report.estimatedPerHour and report.estimatedPerHour > 0
            and math.floor(100 * report.modeledPerHour / report.estimatedPerHour + 0.5)
        card.runComparison:SetText(pace and ("Modeled loot  %d%% of estimate"):format(pace) or "Modeled comparison pending")
    end
    local height = 145 + card.runStats:GetStringHeight() + card.runLoot:GetStringHeight() + card.runFocus:GetStringHeight() + card.runValue:GetStringHeight() + 25
    if compare then height = height + card.runComparison:GetStringHeight() + 5 end
    card:SetHeight(math.ceil(height))
end

function ns.RefreshTrackedRoute()
    if not target or not card then return end
    local route = ns.GetFarmRoute(target)
    local compact = characterSettings().trackerCompact
    card.fold:SetText(compact and "+" or "−")
    card.zone:SetShown(not compact)
    card.routeControls:SetShown(route ~= nil and not compact)
    card:SetWidth(route and 272 or 254)
    ns.UpdateRunTracker(ns.GetActiveRouteRun())
    if not route then
        card.zone:SetText(target.zone or target.where)
        return
    end
    local index = ns.GetFarmRouteStep(target)
    local stop = route.stops[index]
    card.zone:SetText(("%s  ·  %.1f, %.1f"):format(target.zone, stop.x, stop.y))
    card.stopLabel:SetText(("Stop %d/%d  ·  %s"):format(index, #route.stops, stop.label))
    local multiple = #route.stops > 1
    card.prevStop:SetShown(multiple)
    card.nextStop:SetShown(multiple)
    card.map:ClearAllPoints()
    card.map:SetPoint("BOTTOMLEFT", card.routeControls, "BOTTOMLEFT", multiple and 144 or 0, 25)
    card.run:ClearAllPoints()
    card.run:SetPoint("BOTTOMLEFT", card.routeControls, "BOTTOMLEFT", multiple and 202 or 58, 25)
    card.prevStop:SetEnabled(ns.AdjacentFarmRouteStep(target, -1) ~= nil)
    card.nextStop:SetEnabled(ns.AdjacentFarmRouteStep(target, 1) ~= nil)
    card.map:SetEnabled(ns.CanShowFarmMap(target))
end

function ns.RefreshTrackedYield()
    if not card or not tracksYield() then return end
    if characterSettings().darkmoonHunt==target.itemID then return end
    local run = ns.GetActiveRouteRun()
    local perHour, pace
    if run and ns.IsSameFarmRoute(run, target.itemID) and run.hasModel then
        perHour, pace = run.estimatedPerHour, run.estimatedPace
    else
        local estimate = ns.EstimateFarmYield(target)
        perHour, pace = estimate.perHour, estimate.pace
    end
    local value = perHour and ns.FormatMoney(math.floor(perHour + 0.5))
    local paceText = pace % 1 == 0 and tostring(pace) or ("%.1f"):format(pace)
    card.progress:SetText(value and (value .. "/hr  ·  " .. paceText .. " kills/hr") or "Hourly value needs TSM prices")
end

local function drawCard()
    local getIcon = C_Item and C_Item.GetItemIconByID or GetItemIcon
    card.icon:SetTexture(getIcon and getIcon(target.itemID) or 134400)
    local hourly = tracksYield()
    local prize=ns.GetDarkmoonTrackerText and ns.GetDarkmoonTrackerText(target.itemID)
    if prize then
        card.progress:SetText(prize)
    elseif hourly then
        ns.RefreshTrackedYield()
    else
        local getCount = C_Item and C_Item.GetItemCount or GetItemCount
        local count = getCount and getCount(target.itemID)
        if target.vendorCopper ~= nil or target.kind == "vendor" then
            card.progress:SetText(ns.VendorBagText(count, ns.GetVendorPrice(target)))
        else
            card.progress:SetText(("%s in bags  ·  %d per %s"):format(count or "?", target.quantity, target.unit or "use"))
        end
    end
    ns.RefreshTrackedRoute()
end

function ns.RefreshDarkmoonTracker()
    if target and card then drawCard() end
end

local function setTarget(nextTarget)
    local previousID = ns.GetTrackedItemID()
    target = nextTarget
    local id = ns.GetTrackedItemID()
    if previousID ~= id then
        local run = ns.GetActiveRouteRun()
        if run then
            if target and ns.IsSameFarmRoute(run, id) then ns.FocusTrackedRun(target)
            else ns.StopRouteRun() end
        end
        local armed = ns.GetArmedRouteID()
        if armed and (not target or armed ~= ns.GetFarmRouteID(target)) then ns.DisarmRouteRun() end
    end
    characterSettings().trackedItemID = id
    if characterSettings().darkmoonHunt~=id then characterSettings().darkmoonHunt=nil end
    if target then
        if not card then card = createCard() end
        drawCard()
        card:Show()
        if not ticker then
            events:RegisterEvent("BAG_UPDATE_DELAYED")
            events:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
            events:RegisterEvent("UPDATE_FACTION")
            events:RegisterEvent("PLAYER_LEVEL_UP")
            events:RegisterEvent("PLAYER_REGEN_DISABLED")
            events:RegisterEvent("PLAYER_REGEN_ENABLED")
            ticker = C_Timer.NewTicker(30, function() setTarget(findTarget(ns.GetTrackedItemID())) end)
        end
    else
        characterSettings().trackedYieldView = nil
        if card then card:Hide() end
        if ticker then
            ticker:Cancel()
            ticker = nil
        end
        events:UnregisterEvent("BAG_UPDATE_DELAYED")
        events:UnregisterEvent("CURRENCY_DISPLAY_UPDATE")
        events:UnregisterEvent("UPDATE_FACTION")
        events:UnregisterEvent("PLAYER_LEVEL_UP")
        events:UnregisterEvent("PLAYER_REGEN_DISABLED")
        events:UnregisterEvent("PLAYER_REGEN_ENABLED")
    end
    ns.SyncFarmTargets(card)
    if id ~= previousID and ns.OnTrackingChanged then ns.OnTrackingChanged() end
    return id
end

function ns.ToggleTracking(opportunity, hourly)
    local id = opportunity and opportunity.itemID
    if not id or id == ns.GetTrackedItemID() then return setTarget(nil) end
    characterSettings().trackedYieldView = (opportunity.yieldModel and hourly) or nil
    return setTarget(findTarget(id))
end

events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        setTarget(findTarget(characterSettings().trackedItemID))
    elseif event == "BAG_UPDATE_DELAYED" and target then
        drawCard()
    elseif event=="CURRENCY_DISPLAY_UPDATE" or event=="UPDATE_FACTION" or event=="PLAYER_LEVEL_UP" then
        if target and characterSettings().darkmoonHunt==target.itemID then drawCard() end
    elseif target then
        ns.RefreshTrackedRoute()
    end
end)
