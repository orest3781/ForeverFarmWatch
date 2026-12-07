local _, ns = ...
local panel, result, selected, chosenID, eventIndex
local mode, basis, page, rows, levelUp = "mine", "earnings", 1, {}
local waiting, refreshQueued, ticker
local PAGE_SIZE = 5
local SALES_PAGE_SIZE = 3
local salesPage = 1
local location

local function label(parent, font, x, y, width, height)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", x, -y)
    fs:SetSize(width, height)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    return fs
end

local function button(parent, title, x, y, width, handler)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetPoint("TOPLEFT", x, -y)
    b:SetSize(width, 24)
    b:SetText(title)
    b:SetScript("OnClick", handler)
    return b
end

local function coloredBlock(parent, layer, x, y, width, height, r, g, b, alpha)
    local t = parent:CreateTexture(nil, layer)
    t:SetPoint("TOPLEFT", x, -y)
    t:SetSize(width, height)
    t:SetColorTexture(r, g, b, alpha)
    return t
end

local function money(copper)
    return ns.FormatMoney(copper and math.floor(copper + 0.5))
end

local function role(entry)
    if entry == result.best then return "Recommended" end
    if entry == result.untriedPick then return "Best untried" end
    if entry == result.eventPick then return "Event prep" end
end

local function hourly(value, known, partial, missing)
    if value ~= nil then return money(value) .. " / hr" end
    if known ~= nil then return (partial and "≥ " or "") .. money(known) .. " / hr" end
    return missing
end

local function saleRate(entry)
    local sale = entry.sale
    if not sale then return entry.kind == "watch" and "No hourly yield data" or "Sale data unavailable" end
    if sale.partial and sale.knownPerHour ~= nil then return money(sale.knownPerHour) .. " / hr (known part)" end
    return hourly(sale.perHour, sale.knownPerHour, false, "Sale data unavailable")
end

local function grossRate(entry)
    return hourly(entry.perHour, entry.knownPerHour, entry.partial, entry.partial and "Gross value unpriced" or "No hourly yield data")
end

local function rate(entry)
    if entry.usedCash then return ns.FormatPayoutMoney(entry.measured.cashPerHour) .. " / hr" end
    return basis == "gross" and grossRate(entry) or saleRate(entry)
end

local function basisLabel(entry)
    return entry.usedCash and "Settled cash" or basis == "gross" and "Gross" or "Expected"
end

local function percent(value)
    if value == nil then return "unavailable" end
    return ("%.1f%%"):format(value * 100):gsub("%.0%%$", "%%")
end

local function quantity(value)
    if value == 0 then return "0" end
    if value < 0.01 then return "<0.01" end
    local q = ("%.2f"):format(value):gsub("0+$", ""):gsub("%.$", "")
    return q
end

local function evidence(entry)
    local m = entry.measured
    if entry.kind == "measured" and m then
        local sample = ("%s  ·  %s recorded  ·  %s"):format(
            m.runs == 1 and "Only 1 run" or (m.runs .. " runs"), ns.FormatRunTime(m.elapsed),
            entry.levelMatched and "at your level" or "other or unknown levels")
        return sample, ("%.1f kills/hr from your timed runs."):format(entry.pace)
    elseif entry.kind == "projected" and entry.estimate then
        local pace = ("%.1f"):format(entry.pace or entry.estimate.pace):gsub("%.0$", "")
        local sample = ("%s kills/hr  ·  %s"):format(pace, entry.paceBasis)
        local transfer = entry.paceSample
        if transfer then
            sample = sample .. (" (%d %s, %s timed)"):format(transfer.runs, transfer.runs == 1 and "run" or "runs", ns.FormatRunTime(transfer.elapsed))
        end
        return sample, (entry.target.yieldModel or entry.target).sample
    end
    return "Time a run to measure the loot you get here.", nil
end

local function reason(entry)
    if entry ~= result.best then return end
    if result.bestBasis == "rate" then
        if basis == "earnings" then return "Ranks settled runs by actual cash and other routes by expected proceeds." end
        return basis == "sales" and "Highest expected proceeds per farming hour." or "Highest gross value per farming hour."
    end
    if result.bestBasis == "floor" then return "Its known returns alone lead this filter." end
    if result.bestBasis == "event" then return "Event demand gives this route a reason to farm now." end
    if result.bestBasis == "unit" then return basis ~= "gross" and "The target has expected proceeds per unit. Time a run to measure its yield."
        or "The target has a known unit price. A timed run can establish its yield." end
    return "Try a timed run to establish a return for this route."
end

local function saleComponent(row, part, focus)
    row.name:SetText(part.name or ("Item %d"):format(part.itemID))
    local total = part.perHour ~= nil and money(part.perHour) or "Unknown"
    row.total:SetText(total .. (focus and " / unit" or " / hr"))
    local units = focus and "One item" or part.unitsPerHour and (quantity(part.unitsPerHour) ..
        (part.unitsPerHour == 1 and " item / farming hr" or " items / farming hr")) or "Yield unknown"
    if part.count then units = units .. (" (%d looted)"):format(part.count) end
    if part.source == "Auction" then
        local signal = part.evidence or {}
        row.calc:SetText(units .. "  ·  " .. (part.unitPrice ~= nil and (money(part.unitPrice) .. " net per sale") or "Net price unknown") ..
            "  ·  " .. (part.saleRate ~= nil and (percent(part.saleRate) .. " chance per listing") or "Sale chance unknown"))
        local used = {}
        if part.priceBasis then used[#used + 1] = part.priceBasis .. (part.cappedByAsk and ", capped at 95% of the ask" or "") end
        if part.rateBasis then
            used[#used + 1] = part.rateBasis == "Regional rate; personal rate is 100%" and "Regional rate (even one sale can give 100%)" or part.rateBasis
        end
        if part.missing then used[#used + 1] = part.missing end
        row.used:SetText(table.concat(used, "  ·  "))
        local mine = signal.personalPrice and (money(signal.personalPrice) .. " avg") or "No average price"
        local myRate = signal.personalRate ~= nil and (percent(signal.personalRate) .. " sold per posting") or "sale rate unavailable"
        local count = ""
        if signal.personalUnits ~= nil then count = ("  ·  %s units sold"):format(quantity(signal.personalUnits)) end
        if signal.personalExpiredSinceSale and signal.personalExpiredSinceSale > 0 then
            local ex = signal.personalExpiredSinceSale
            count = count .. ("  ·  %s expired %s since last sale"):format(quantity(ex), ex == 1 and "unit" or "units")
        end
        row.personal:SetText("Your TSM history     " .. mine .. "  ·  " .. myRate .. count)
        local region = signal.regionPrice and (money(signal.regionPrice) .. " avg") or "No average price"
        local regRate = signal.regionRate ~= nil and (percent(signal.regionRate) .. " sale rate") or "sale rate unavailable"
        local volume = signal.regionSoldPerDay and (quantity(signal.regionSoldPerDay) .. " units/AH/day") or ""
        if part.exceedsDailyVolume then
            local expected, daily = quantity(part.expectedUnitsPerHour), quantity(signal.regionSoldPerDay)
            volume = expected ~= daily and ("%s expected / farm hr exceeds %s sold / AH / day"):format(expected, daily)
                or ("Farm hour just exceeds %s sold / AH / day"):format(daily)
        end
        row.region:SetText("TSM region     " .. region .. "  ·  " .. regRate .. (volume ~= "" and ("  ·  " .. volume) or ""))
        if part.exceedsDailyVolume then row.region:SetTextColor(1, 0.77, 0.46) else row.region:SetTextColor(1, 1, 1) end
    else
        row.calc:SetText(units .. "  ·  " .. (part.source == "Vendor" and (money(part.unitPrice) .. " vendor each")
            or part.source == "No sale value" and "No sale value" or "Waiting for item information"))
        row.used:SetText(part.source == "Vendor" and "Vendor proceeds count in full. An auction sale is unnecessary." or part.missing or "")
        row.personal:SetText("")
        row.region:SetText("")
    end
end

local function drawSales()
    local w, e = panel.sales, selected
    if not w:IsShown() then return end
    if not e then w:Hide() return end
    local sale = e.sale
    local parts = sale and sale.parts or {}
    local focus = #parts == 0 and not sale and e.focusSale ~= nil
    if focus then parts = {e.focusSale} end
    local pages = math.max(1, math.ceil(#parts / SALES_PAGE_SIZE))
    salesPage = math.min(salesPage, pages)
    w.name:SetText(e.name)
    w.summary:SetText("Expected   " .. saleRate(e) .. "      Gross   " .. grossRate(e))
    if sale then
        w.sub:SetText(("Known per farming hour     Coin %s   ·   Vendor %s   ·   Auctions %s"):format(
            money(sale.coinPerHour), money(sale.vendorPerHour), money(sale.auctionPerHour)))
    else
        w.sub:SetText(focus and "The focus item has a per-unit estimate. This route has no hourly yield data." or
            "Time a route run to record the loot and coin earned per farming hour.")
    end
    for i, row in ipairs(w.rows) do
        local part = parts[(salesPage - 1) * SALES_PAGE_SIZE + i]
        row:SetShown(part ~= nil)
        if part then saleComponent(row, part, focus) end
    end
    w.empty:SetShown(#parts == 0)
    w.empty:SetText(sale and "There are no item entries in this sample." or "There is no sale estimate for this route yet.")
    w.pages:SetText(("%d / %d"):format(salesPage, pages))
    w.prev:SetEnabled(salesPage > 1)
    w.next:SetEnabled(salesPage < pages)
end

local function drawDetail()
    local d, e = panel.detail, selected
    d:SetShown(e ~= nil)
    if not e then drawSales() return end
    local target, route = e.target, ns.GetFarmRoute(e.target)
    d.run:SetEnabled(route ~= nil)
    local labels = { role(e) or "Eligible route" }
    if e == result.untriedPick and e == result.best then labels[#labels + 1] = "Best untried" end
    if e == result.eventPick and role(e) ~= "Event prep" then labels[#labels + 1] = "Event prep" end
    labels[#labels + 1] = e.kind == "measured" and "Measured loot" or e.kind == "projected" and "Projected loot" or "Watch"
    d.role:SetText(table.concat(labels, "  ·  "))
    d.name:SetText(e.name)
    local level = ns.FarmLevelLabel(target)
    local place = target.zone and level and (target.zone .. "  ·  " .. level) or target.zone or level
    d.place:SetText(place or "")
    d.map:SetDestination(target)
    d.route:SetText(route and route.name or "")
    d.rate:SetText(basisLabel(e) .. "   " .. rate(e))
    if e.kind == "watch" and e.focusSale then
        local focus = e.focusSale
        local name = focus.name or e.target.name
        d.compare:SetText(name .. " each     Expected " .. money(focus.perHour) .. "   ·   Gross " .. money(e.unitPrice))
    elseif e.measured and e.measured.hasObservedCash and e.measured.cashPerHour ~= nil then
        local m = e.measured
        d.compare:SetText(e.usedCash and ("Expected   " .. saleRate(e)) or
            ("Cash so far   %s / hr  ·  %d/%d runs settled"):format(ns.FormatPayoutMoney(m.cashPerHour), m.closedRuns, m.runs))
    else
        d.compare:SetText(basis ~= "gross" and ("Gross   " .. grossRate(e)) or ("Expected   " .. saleRate(e)))
    end
    local thin = e.sale and e.sale.thinMarketItems or 0
    if e.usedCash then
        d.definition:SetText("Confirmed receipts and looted coin minus confirmed costs, divided by total farming time.")
        d.definition:SetTextColor(1, 1, 1)
    elseif e.measured and not e.measured.cashSettled then
        d.definition:SetText(("%d units without a confirmed sale. Estimates remain in use until all runs settle."):format(e.measured.remainingUnits))
        d.definition:SetTextColor(1, 0.77, 0.46)
    elseif thin > 0 then
        d.definition:SetText(("One listing per auction item. Expected sales from one farm hour exceed average daily AH volume for %d %s."):format(
            thin, thin == 1 and "item" or "items"))
        d.definition:SetTextColor(1, 0.77, 0.46)
    else
        d.definition:SetText("Expected proceeds use one listing per auction item from one hour of farming.")
        d.definition:SetTextColor(1, 1, 1)
    end
    local why = reason(e)
    local sample, sampleNote = evidence(e)
    d.evidence:SetText(sample)
    local notes = {}
    if why then notes[#notes + 1] = why end
    if sampleNote then notes[#notes + 1] = sampleNote end
    if e.sortPartial then
        local n = basis ~= "gross" and e.sale and e.sale.unknownItems or e.unknownItems or 0
        if basis ~= "gross" and e.sale then
            local missing
            for _, part in ipairs(e.sale.parts) do
                if part.missing then
                    if missing and missing ~= part.missing then missing = "Incomplete sale price, rate or yield data" break end
                    missing = part.missing
                end
            end
            notes[#notes + 1] = ("%s for %d %s."):format(missing or "Missing sale data", n, n == 1 and "item type" or "item types")
        else
            notes[#notes + 1] = ("%d unpriced item %s."):format(n, n == 1 and "type" or "types")
        end
    end
    d.note:SetText(table.concat(notes, " "))

    local signals = e.signals or {}
    local sig = signals[eventIndex or 1]
    d.cycle:SetShown(#signals > 1)
    if #signals > 1 then d.cycle:SetText(("Event %d / %d"):format(eventIndex, #signals)) end
    d.marketTitle:SetText(sig and "Event demand" or target.vendorCopper and "Vendor value" or "Auction listing")
    if sig then
        d.marketName:SetText(sig.event .. "  ·  " .. sig.when)
        local match = sig.match == "recorded" and "in your loot" or sig.match == "modeled" and "modeled drop" or "farm target"
        d.item:SetText(sig.name .. "  ·  " .. match)
        d.prices:SetText((sig.ask and (money(sig.ask) .. " TSM ask") or "No TSM ask") ..
            (sig.market and ("  ·  " .. money(sig.market) .. " market") or "") .. "  ·  per item")
        d.demand:SetText(sig.marketSupport and
            ("Ask is above TSM market with %s sale rate. %s"):format(percent(sig.saleRate), sig.reason or "") or sig.reason or "")
    else
        local item = target.name
        if target.yieldFarm then
            for _, part in ipairs(target.loot or {}) do
                if part.itemID == e.itemID then item = part.name break end
            end
        end
        d.marketName:SetText(item)
        local vendor = e.priceSource == "Vendor" or target.vendorCopper ~= nil
        d.item:SetText(e.focusBlockedBySkinning and "Skinning is off for this route."
            or e.unitPrice and (money(e.unitPrice) .. (vendor and " vendor each" or " TSM ask each"))
            or (vendor and "Vendor price unavailable" or "No TSM ask for this item"))
        d.prices:SetText(e.focusBlockedBySkinning and "Enable Skinning in Route details to include this item in the projection."
            or e.market and (money(e.market) .. " TSM market each") or "")
        d.demand:SetText("")
    end
    drawSales()
end

local function draw()
    local pages = math.max(1, math.ceil(#rows / PAGE_SIZE))
    local level = result.level and result.level > 0 and result.level
    panel.pages:SetText(("%d / %d"):format(page, pages))
    panel.prev:SetEnabled(page > 1)
    panel.next:SetEnabled(page < pages)
    panel.mine:SetText(level and ("My level (%d)"):format(level) or "My level")
    panel.mine:SetEnabled(mode ~= "mine")
    panel.gather:SetEnabled(mode ~= "gathering")
    panel.earningsBasis:SetEnabled(basis ~= "earnings")
    panel.expectedBasis:SetEnabled(basis ~= "sales")
    panel.grossBasis:SetEnabled(basis ~= "gross")
    panel.count:SetText(("%d routes  ·  %s"):format(#rows, basis == "earnings" and "Settled or expected" or basis == "sales" and "Expected proceeds" or "Gross value"))
    for i, row in ipairs(panel.rows) do
        local entry = rows[(page - 1) * PAGE_SIZE + i]
        row.entry = entry
        row:SetShown(entry ~= nil)
        if entry then
            row.mark:SetShown(entry == selected)
            row.name:SetText(entry.name)
            local prefix = role(entry)
            row.sub:SetText((prefix and (prefix .. "  ·  ") or "") ..
                (entry.usedCash and "Settled cash" or entry.kind == "measured" and "Measured loot" or entry.kind == "projected" and "Projected loot" or "Watch"))
            row.rate:SetText(rate(entry))
        end
    end
    panel.empty:SetShown(#rows == 0)
    panel.empty:SetText(ns.FarmLocationEmpty(location) or mode == "gathering" and "No gathering routes are available right now. Try My level for combat routes."
        or not level and "Your character level is unavailable. Try Gathering or refresh once your level appears."
        or "No mapped combat route fits your level yet. Choose Gathering to see gathering routes.")
    drawDetail()
end

local function selectRow(entry, index)
    chosenID, selected, eventIndex = entry and entry.itemID, entry, 1
    page = math.floor((index - 1) / PAGE_SIZE) + 1
    draw()
end

local function refresh()
    if not panel or not panel:IsShown() then return end
    local level = UnitLevel("player")
    if levelUp and (not level or level < levelUp) then level = levelUp else levelUp = nil end
    location = ns.ReadFarmLocation()
    panel.locationFilter:ShowLocation(location)
    result = ns.GetFarmRecommendations(mode, level, basis, location)
    local oldID = selected and selected.itemID
    local seen, index = {}, nil
    rows, waiting = {}, false
    local function add(entry)
        if not entry or seen[entry.itemID] then return end
        seen[entry.itemID] = true
        rows[#rows + 1] = entry
        if entry.itemID == chosenID then index = #rows end
        if entry.pendingItemInfo then waiting = true end
    end
    add(result.best)
    add(result.untriedPick)
    add(result.eventPick)
    for _, entry in ipairs(result.rows) do add(entry) end
    if not index then chosenID = nil end
    selected = rows[index or 1]
    page = math.floor(((index or 1) - 1) / PAGE_SIZE) + 1
    if not selected or selected.itemID ~= oldID or not (selected.signals or {})[eventIndex or 1] then eventIndex = 1 end
    draw()
end

local function switchMode(nextMode)
    mode, selected, chosenID, eventIndex = nextMode, nil, nil, 1
    refresh()
end

local function switchBasis(nextBasis)
    basis = nextBasis
    ns.GetCharacterSettings().recommendationBasis = basis
    selected, chosenID, eventIndex = nil, nil, 1
    refresh()
end

local function createSalesPanel()
    local w = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    w:Hide()
    w:SetAllPoints(panel)
    w:SetFrameLevel(panel:GetFrameLevel() + 10)
    w:EnableMouse(true)
    w:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize=12, insets={left=3,right=3,top=3,bottom=3}})
    w:SetBackdropColor(0.042, 0.064, 0.068, 1)
    w:SetBackdropBorderColor(0.54, 0.52, 0.39)
    label(w, "GameFontNormalSmall", 18, 15, 500, 16):SetText("Sales evidence")
    w.name = label(w, "GameFontNormalLarge", 18, 34, 505, 24)
    w.back = button(w, "Back to routes", 548, 15, 128, function() w:Hide() end)
    w.summary = label(w, "GameFontHighlight", 18, 67, 654, 18)
    w.sub = label(w, "GameFontHighlightSmall", 18, 88, 654, 18)
    label(w, "GameFontHighlightSmall", 18, 109, 654, 32):SetText(
        "Proceeds use net value × chance on one listing. Coin and vendor items count in full. Deposits, relisting and unsold stock are excluded. " ..
        "Low regional volume can make the estimate optimistic. Your own sales can differ.")
    w.rows = {}
    for i = 1, SALES_PAGE_SIZE do
        local row = CreateFrame("Frame", nil, w)
        row:SetSize(660, 93)
        row:SetPoint("TOPLEFT", 18, -148 - (i - 1) * 97)
        coloredBlock(row, "ARTWORK", 0, 0, 660, 1, 0.54, 0.52, 0.39, 0.45)
        row.name = label(row, "GameFontNormal", 0, 6, 443, 18)
        row.total = label(row, "GameFontHighlight", 443, 6, 216, 18)
        row.total:SetJustifyH("RIGHT")
        row.calc = label(row, "GameFontHighlightSmall", 0, 26, 660, 16)
        row.used = label(row, "GameFontHighlightSmall", 0, 43, 660, 16)
        row.personal = label(row, "GameFontHighlightSmall", 0, 60, 660, 16)
        row.region = label(row, "GameFontHighlightSmall", 0, 77, 660, 16)
        w.rows[i] = row
    end
    w.empty = label(w, "GameFontHighlight", 18, 190, 655, 40)
    w.prev = button(w, "Prev", 18, 465, 59, function() salesPage = salesPage - 1 drawSales() end)
    w.pages = label(w, "GameFontHighlightSmall", 90, 471, 63, 16)
    w.next = button(w, "Next", 154, 465, 59, function() salesPage = salesPage + 1 drawSales() end)
    label(w, "GameFontHighlightSmall", 235, 453, 442, 52):SetText(
        "Personal history can include trades. Regional averages include both purchases and sales. Ask-based estimates assume a 5% faction AH cut.")
    return w
end

local function createPanel()
    panel = CreateFrame("Frame", "ForeverFarmWatchNextFrame", UIParent, "BackdropTemplate")
    panel:Hide()
    panel:SetSize(698, 512)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize=12, insets={left=3,right=3,top=3,bottom=3}})
    panel:SetBackdropColor(0.042, 0.064, 0.068, 0.99)
    panel:SetBackdropBorderColor(0.54, 0.52, 0.39)
    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() panel:Hide() end)
    label(panel, "GameFontNormalLarge", 18, 18, 132, 24):SetText("Next farm")
    panel.earningsBasis = button(panel, "Earnings", 110, 14, 75, function() switchBasis("earnings") end)
    panel.expectedBasis = button(panel, "Expected", 187, 14, 75, function() switchBasis("sales") end)
    panel.grossBasis = button(panel, "Gross", 264, 14, 55, function() switchBasis("gross") end)
    panel.mine = button(panel, "My level", 327, 14, 106, function() switchMode("mine") end)
    panel.gather = button(panel, "Gathering", 435, 14, 92, function() switchMode("gathering") end)
    panel.refresh = button(panel, "Refresh prices", 540, 14, 114, refresh)
    coloredBlock(panel, "ARTWORK", 16, 51, 665, 1, 0.54, 0.52, 0.39, 0.65)
    coloredBlock(panel, "ARTWORK", 260, 66, 1, 424, 0.54, 0.52, 0.39, 0.45)
    panel.locationFilter = ns.CreateFarmLocationButton(panel, 234, refresh)
    panel.locationFilter:SetPoint("TOPLEFT", 16, -61)
    panel.count = label(panel, "GameFontNormalSmall", 18, 95, 230, 15)
    panel.rows = {}
    for i = 1, PAGE_SIZE do
        local row = CreateFrame("Button", nil, panel)
        row:SetSize(234, 59)
        row:SetPoint("TOPLEFT", 16, -115 - (i - 1) * 63)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.mark = coloredBlock(row, "BACKGROUND", 0, 0, 234, 59, 0.24, 0.41, 0.39, 0.57)
        row.name = label(row, "GameFontHighlight", 8, 4, 221, 17)
        row.name:SetWordWrap(false)
        row.sub = label(row, "GameFontNormalSmall", 8, 24, 221, 15)
        row.rate = label(row, "GameFontHighlightSmall", 8, 40, 221, 15)
        row:SetScript("OnClick", function(self) selectRow(self.entry, (page - 1) * PAGE_SIZE + i) end)
        panel.rows[i] = row
    end
    panel.prev = button(panel, "Prev", 16, 465, 59, function()
        local index = (page - 2) * PAGE_SIZE + 1
        selectRow(rows[index], index)
    end)
    panel.pages = label(panel, "GameFontHighlightSmall", 85, 471, 62, 16)
    panel.next = button(panel, "Next", 151, 465, 59, function()
        local index = page * PAGE_SIZE + 1
        selectRow(rows[index], index)
    end)
    panel.empty = label(panel, "GameFontHighlight", 285, 120, 365, 80)
    local d = CreateFrame("Frame", nil, panel)
    panel.detail = d
    d:SetPoint("TOPLEFT", 278, -65)
    d:SetSize(400, 431)
    d.role = label(d, "GameFontNormalSmall", 0, 0, 400, 17)
    d.name = label(d, "GameFontNormalLarge", 0, 20, 400, 24)
    d.place = label(d, "GameFontHighlight", 0, 48, 308, 19)
    d.map = ns.CreateFarmMapButton(d,312,42,86)
    d.route = label(d, "GameFontHighlightSmall", 0, 68, 400, 16)
    d.rate = label(d, "GameFontNormalLarge", 0, 94, 400, 24)
    d.compare = label(d, "GameFontHighlight", 0, 120, 400, 32)
    d.definition = label(d, "GameFontHighlightSmall", 0, 153, 400, 32)
    d.evidence = label(d, "GameFontHighlight", 0, 188, 400, 32)
    d.note = label(d, "GameFontHighlightSmall", 0, 222, 400, 55)
    coloredBlock(d, "ARTWORK", 0, 279, 400, 1, 0.54, 0.52, 0.39, 0.45)
    d.marketTitle = label(d, "GameFontNormalSmall", 0, 290, 278, 17)
    d.cycle = button(d, "Next event", 290, 285, 110, function()
        eventIndex = eventIndex % #selected.signals + 1
        drawDetail()
    end)
    d.marketName = label(d, "GameFontHighlight", 0, 312, 400, 19)
    d.item = label(d, "GameFontHighlightSmall", 0, 333, 400, 16)
    d.prices = label(d, "GameFontHighlightSmall", 0, 350, 400, 16)
    d.demand = label(d, "GameFontHighlightSmall", 0, 371, 400, 33)
    d.details = button(d, "Route details", 0, 406, 124, function()
        local target = selected.target
        if not ns.ActivateFarmWorkspacePage then panel:Hide() end
        ns.OpenFarmWatchItem(target.itemID, target.yieldModel or target.yieldFarm)
        if not ns.ActivateFarmWorkspacePage and ForeverFarmWatchFrame then ForeverFarmWatchFrame:Raise() end
    end)
    d.run = button(d, "Run details", 129, 406, 100, function()
        if not ns.ActivateFarmWorkspacePage then panel:Hide() end
        ns.OpenRouteRun(selected.target, selected.paceSample and selected.pace or nil)
    end)
    panel.sales = createSalesPanel()
    d.sales = button(d, "Sales evidence", 235, 406, 136, function()
        chosenID, salesPage = selected.itemID, 1
        panel.sales:Show()
        drawSales()
    end)
    panel:SetScript("OnShow", function(self)
        ns.RegisterFarmLocationEvents(self)
        self:RegisterEvent("PLAYER_LEVEL_UP")
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        ticker = C_Timer.NewTicker(60, refresh)
        refresh()
    end)
    panel:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        panel.sales:Hide()
        if ticker then ticker:Cancel() ticker = nil end
        waiting = false
    end)
    panel:SetScript("OnEvent", function(_, event, value, success)
        if event == "PLAYER_LEVEL_UP" then
            levelUp = tonumber(value)
            refresh()
        elseif ns.IsFarmLocationEvent(event) then
            if ns.FarmLocationChanged(location, ns.ReadFarmLocation()) then refresh() end
        elseif success and waiting and not refreshQueued then
            refreshQueued = true
            C_Timer.After(0, function()
                refreshQueued = nil
                if waiting then refresh() end
            end)
        end
    end)
    if ns.DockFarmPanel then ns.DockFarmPanel("next", panel, close)
    else table.insert(UISpecialFrames, panel:GetName()) end
end

function ns.OpenNextFarm()
    if not panel then createPanel() end
    if not ns.ActivateFarmWorkspacePage then mode, selected, chosenID, eventIndex = "mine", nil, nil, 1 end
    local saved = ns.GetCharacterSettings().recommendationBasis
    basis = (saved == "gross" or saved == "sales") and saved or "earnings"
    panel.sales:Hide()
    if ns.ActivateFarmWorkspacePage then ns.ActivateFarmWorkspacePage("next") end
    if panel:IsShown() then refresh() else panel:Show() end
    if not ns.ActivateFarmWorkspacePage then panel:Raise() end
end

function ns.RefreshNextFarmIfShown()
    refresh()
end

function ns.IsNextFarmShown()
    return panel and panel:IsShown()
end
