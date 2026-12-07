local _, ns = ...
local frame, selected, selectedOwner, showGross
local page, pageSize = 1, 5

function ns.FormatPayoutMoney(copper)
    if type(copper) ~= "number" then return "—" end
    local rounded = math.floor(math.abs(copper) + 0.5)
    return (copper < 0 and rounded > 0 and "-" or "") .. ns.FormatMoney(rounded)
end

local function label(parent, font, x, y, width, caption)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetPoint("TOPLEFT", x, -y)
    text:SetWidth(width)
    text:SetJustifyH("LEFT")
    if caption then text:SetText(caption) end
    return text
end

local function button(parent, x, y, width, caption, click)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 23)
    b:SetPoint("TOPLEFT", x, -y)
    b:SetText(caption)
    b:SetScript("OnClick", click)
    return b
end

local function hasGross(report)
    return report.estimatedPerHour ~= nil or (report.estimatedKnownPerHour or 0) > 0 or (report.estimatedPriced or 0) > 0
end

function ns.GetFarmOpeningEstimate(report, gross)
    local estimate = report.openingSales
    if not gross and estimate and estimate.knownPerHour ~= nil then
        return "Opening expected / hr", estimate.perHour, estimate.knownPerHour, estimate.basis
    end
    if hasGross(report) then
        return "Opening gross / hr", report.estimatedPerHour, report.estimatedKnownPerHour, report.estimateBasis or "Gross loot model"
    end
    return "Opening estimate / hr", nil, nil, "No saved opening estimate"
end

local function draw()
    if not frame or not selected or not frame:IsShown() then return end
    local result = ns.GetFarmRunSettlements()
    local byRun = result.byRunID
    if selectedOwner then
        byRun = result.byOwner and result.byOwner[selectedOwner]
        if not byRun and ns.GetBankSellerIdentity() == selectedOwner then byRun = result.byRunID end
    end
    local run = byRun and byRun[selected.runID]
    if not run then frame:Hide() return end
    local money = ns.FormatPayoutMoney
    frame.title:SetText(selected.name)
    frame.map:SetDestination(ns.FarmRunMapLocation(selected))
    frame.subtitle:SetText(("%s   ·   %s farmed   ·   %d of %d units matched to sales"):format(
        date("%b %d, %Y  %H:%M", selected.finishedAt), ns.FormatRunTime(selected.elapsed), run.attributedUnits, run.totalUnits))
    local factor = selected.elapsed > 0 and 3600 / selected.elapsed
    local hasBoth = selected.openingSales and selected.openingSales.knownPerHour ~= nil and hasGross(selected)
    frame.switchEstimate:SetShown(hasBoth and true or false)
    frame.switchEstimate:SetText(showGross and "Use expected sales" or "Use gross estimate")
    local title, expected, known, basis = ns.GetFarmOpeningEstimate(selected, showGross)
    local cashRate, status = ns.FarmPayoutRate(run, selected.elapsed)
    frame.actualTitle:SetText(run.net ~= nil and "Actual cash so far / hr" or "Confirmed cash / hr")
    frame.actual:SetText(cashRate and money(cashRate) or status)
    frame.estimateTitle:SetText(title)
    frame.estimate:SetText((expected == nil and known ~= nil and "≥ " or "") .. money(expected or known))
    local hasOutcome = run.attributedUnits > 0 or run.matchedFeeEvents > 0 or run.totalUnits == 0
    local gap = hasOutcome and factor and run.net and expected and run.net * factor - expected
    frame.gap:SetText((gap and gap >= 0.5 and "+" or "") .. money(gap))
    frame.gap:SetTextColor(gap and gap < 0 and 1 or 0.68, gap and gap < 0 and 0.73 or 0.90, 0.65)
    frame.basis:SetText(basis .. (expected == nil and known ~= nil and " (partial estimate)" or ""))
    frame.cash:SetText(("Looted coin  %s      Auction proceeds  %s      Vendor sales  %s"):format(
        money(run.coin), money(run.auctionCopper), money(run.vendorCopper)))
    local unknown = run.unresolvedFeeEvents > 0 and (" + unknown (%d)"):format(run.unresolvedFeeEvents) or ""
    frame.fees:SetText(("Lost deposits  %s%s      Confirmed cash  %s      Confirmed / hr  %s"):format(
        money(run.lostDeposits), unknown, money(run.knownNet), money(cashRate)))
    local notes = {}
    if run.ambiguous or (run.provisionalUnits or 0) > 0 or (run.provisionalLostDeposits or 0) > 0 then
        notes[#notes + 1] = ("Unconfirmed allocation: %s receipts, %s lost deposits."):format(
            money((run.provisionalAuctionCopper or 0) + (run.provisionalVendorCopper or 0)), money(run.provisionalLostDeposits or 0))
    end
    if run.remainingUnits > 0 then notes[#notes + 1] = ("%d units have no matched sale."):format(run.remainingUnits) end
    if run.custodyUncertain then
        notes[#notes + 1] = ("%d previously tracked units could not be located."):format(run.custodyUnverifiedUnits or 0)
    end
    local ledger = result.meta.owners and result.meta.owners[run.owner] or result.meta
    if run.bankLedgerIncomplete or (not ledger.complete and run.totalUnits > 0) then notes[#notes + 1] = "TSM history is incomplete." end
    if run.unresolvedFeeEvents > 0 then notes[#notes + 1] = "Unverified fees are excluded." end
    if (run.possibleFeeEvents or 0) > 0 then
        notes[#notes + 1] = "Possible expiry fees total " .. money(run.possibleLostDeposits) .. "."
    end
    if (run.uncertainSaleEvents or 0) > 0 then notes[#notes + 1] = "Earlier listings could account for sales." end
    if (run.partialFeeEvents or 0) > 0 then notes[#notes + 1] = "Mixed stacks include only this run’s fee share." end
    if run.unpricedSales > 0 then notes[#notes + 1] = "Some receipts lack a price." end
    if #notes == 0 then notes[1] = run.totalUnits > 0 and "All recorded units have matched sales." or "Only looted coin was recorded." end
    frame.statusNotes = notes
    frame.status:SetText(table.concat(notes, " ", 1, math.min(#notes, 2)) .. (#notes > 2 and " See How matched." or ""))

    local pages = math.max(1, math.ceil(#run.items / pageSize))
    page = math.min(math.max(page, 1), pages)
    frame.prev:SetEnabled(page > 1)
    frame.next:SetEnabled(page < pages)
    frame.pages:SetText(("%d / %d"):format(page, pages))
    for i, row in ipairs(frame.rows) do
        local item = run.items[(page - 1) * pageSize + i]
        row:SetShown(item ~= nil)
        if item then
            row.name:SetText(item.name or ("Item %d"):format(item.itemID))
            row.sold:SetText(("%d / %d"):format(item.attributedUnits, item.totalUnits))
            row.revenue:SetText(money(item.auctionCopper + item.vendorCopper))
            row.fees:SetText(money(item.lostDeposits) .. (item.unresolvedFeeEvents > 0 and " + ?" or ""))
        end
    end
    frame.empty:SetShown(#run.items == 0)
    local timing = run.legacy and "Older loot uses the run’s finish time." or run.outcomeOnly and "Some matches use the sale time." or ""
    if run.ambiguous then timing = "Several sources could match." end
    local hasMail = (run.mailedUnits or 0) > 0
    frame:SetHeight(hasMail and 519 or 458)
    if ns.FitFarmDetail then ns.FitFarmDetail(frame) end
    frame.bankTotals:SetShown(hasMail)
    frame.bankLocation:SetShown(hasMail)
    frame.bankDetails:SetShown(hasMail)
    if hasMail then
        frame.bankTotals:SetText(("Bank-alt sales  %s     Confirmed bank-alt fees  %s     Sold on alts  %d"):format(
            money((run.bankAuctionCopper or 0) + (run.bankVendorCopper or 0)), money(run.bankLostDeposits or 0), run.bankSoldUnits or 0))
        local account = ns.GetFarmBankAccount()
        local names = {}
        for owner in pairs(run.bankSellers or {}) do
            if account and account.characters[owner] then names[#names + 1] = account.characters[owner].name end
        end
        table.sort(names)
        frame.bankDetails.sellers = run.bankSellers
        local source = selectedOwner or ns.GetBankSellerIdentity()
        local farmer = account and account.characters[source]
        frame.bankLocation:SetText(("%s   ·   %d in transit   ·   %d held by alts%s"):format(
            farmer and farmer.name or "Farmer", run.inTransitUnits or 0, run.bankHeldUnits or 0,
            #names > 0 and ("   ·   " .. table.concat(names, ", ")) or "   ·   Recipient unconfirmed"))
    end
    frame.method:SetText("Cash follows verified sales and deposit losses. Unsold loot earns no cash yet. " .. timing)
end

local function create()
    frame = CreateFrame("Frame", "ForeverFarmWatchPayoutFrame", UIParent, "BackdropTemplate")
    frame:Hide()
    frame:SetSize(622, 458)
    frame:SetPoint("CENTER", UIParent, "CENTER", 48, 8)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetBackdrop({ bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize=12, insets={left=3,right=3,top=3,bottom=3} })
    frame:SetBackdropColor(0.042, 0.064, 0.068, 0.99)
    frame:SetBackdropBorderColor(0.54, 0.52, 0.39)
    table.insert(UISpecialFrames, frame:GetName())
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() frame:Hide() end)
    label(frame, "GameFontNormalSmall", 18, 15, 210, "Run payouts")
    frame.switchEstimate = button(frame, 421, 9, 153, "Use gross estimate", function()
        showGross = not showGross
        draw()
    end)
    frame.map = ns.CreateFarmMapButton(frame,317,9,95,function() frame:Hide() end)
    frame.title = label(frame, "GameFontNormalLarge", 18, 34, 568)
    frame.title:SetWordWrap(false)
    frame.subtitle = label(frame, "GameFontHighlightSmall", 18, 61, 585)
    frame.actualTitle = label(frame, "GameFontNormalSmall", 18, 91, 182)
    frame.estimateTitle = label(frame, "GameFontNormalSmall", 225, 91, 185)
    label(frame, "GameFontNormalSmall", 439, 91, 160, "Gap so far / hr")
    frame.actual = label(frame, "GameFontHighlightLarge", 18, 111, 202)
    frame.estimate = label(frame, "GameFontHighlightLarge", 225, 111, 207)
    frame.gap = label(frame, "GameFontHighlightLarge", 439, 111, 177)
    frame.basis = label(frame, "GameFontHighlightSmall", 225, 138, 385)
    frame.cash = label(frame, "GameFontHighlightSmall", 18, 168, 590)
    frame.fees = label(frame, "GameFontHighlightSmall", 18, 188, 590)
    frame.status = label(frame, "GameFontNormalSmall", 18, 211, 587)
    label(frame, "GameFontNormalSmall", 18, 247, 205, "Farmed item")
    label(frame, "GameFontNormalSmall", 252, 247, 87, "Sold / farmed")
    label(frame, "GameFontNormalSmall", 351, 247, 116, "Receipts")
    label(frame, "GameFontNormalSmall", 484, 247, 122, "Lost deposits")
    frame.rows = {}
    for i = 1, pageSize do
        local row = CreateFrame("Frame", nil, frame)
        row:SetSize(593, 18)
        row:SetPoint("TOPLEFT", 18, -269 - (i-1)*20)
        row.name = label(row, "GameFontHighlightSmall", 0, 0, 226)
        row.name:SetWordWrap(false)
        row.sold = label(row, "GameFontHighlightSmall", 234, 0, 93)
        row.revenue = label(row, "GameFontHighlightSmall", 333, 0, 128)
        row.fees = label(row, "GameFontHighlightSmall", 466, 0, 130)
        frame.rows[i] = row
    end
    frame.empty = label(frame, "GameFontHighlightSmall", 18, 269, 550, "No items recorded.")
    frame.prev = button(frame, 15, 370, 54, "Prev", function() page = page - 1 draw() end)
    frame.pages = label(frame, "GameFontHighlightSmall", 82, 376, 47)
    frame.next = button(frame, 129, 370, 54, "Next", function() page = page + 1 draw() end)
    button(frame, 200, 370, 99, "Bank mail", function() ns.OpenFarmBankMail() end)
    local function showMethod(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("How run payouts are matched")
        for _, note in ipairs(frame.statusNotes or {}) do GameTooltip:AddLine(note, 1, 0.84, 0.5, true) end
        GameTooltip:AddLine("Collect the mailed stack on your bank alt. When identical stock has several possible origins, oldest-first amounts are shown as unconfirmed and excluded from actual cash.", 1, 1, 1, true)
        GameTooltip:AddLine("TSM records seller proceeds after the auction cut and excludes the returned deposit. Its rounded unit prices can slightly change stack totals.", 1, 1, 1, true)
        GameTooltip:AddLine("Cash includes looted coin and matched auction or vendor receipts less confirmed lost deposits. Postage and repair costs are excluded. Missing evidence keeps actual gold per hour pending.", 1, 1, 1, true)
        GameTooltip:AddLine("The gap compares cash in the saved records with the estimate captured at Start. Later sales can change it.", 1, 1, 1, true)
        GameTooltip:Show()
    end
    local help = button(frame, 384, 370, 114, "How matched", showMethod)
    help:SetScript("OnEnter", showMethod)
    help:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    help:SetScript("OnHide", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    button(frame, 504, 370, 101, "Refresh", draw)
    frame.method = label(frame, "GameFontHighlightSmall", 18, 403, 588)
    label(frame, "GameFontDisableSmall", 18, 435, 590, "Check auction mail on the seller, then /reload or switch characters to refresh TSM.")
    frame.bankTotals = label(frame, "GameFontNormalSmall", 18, 464, 588)
    frame.bankLocation = label(frame, "GameFontHighlightSmall", 18, 486, 470)
    frame.bankLocation:SetWordWrap(false)
    local function showSellers(self)
        local account = ns.GetFarmBankAccount()
        local names = {}
        for owner in pairs(self.sellers or {}) do
            if account and account.characters[owner] then names[#names + 1] = owner end
        end
        table.sort(names)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Bank-alt payouts")
        for _, owner in ipairs(names) do
            local seller = self.sellers[owner]
            GameTooltip:AddLine(account.characters[owner].name, 1, 0.84, 0.5)
            GameTooltip:AddLine(("%d sold  ·  %s received  ·  %s lost in deposits"):format(
                seller.soldUnits, ns.FormatPayoutMoney(seller.auctionCopper + seller.vendorCopper),
                ns.FormatPayoutMoney(seller.lostDeposits)), 1, 1, 1, true)
        end
        if #names == 0 then GameTooltip:AddLine("Awaiting a recognized recipient.", 1, 1, 1) end
        GameTooltip:Show()
    end
    frame.bankDetails = button(frame, 491, 479, 114, "By character", showSellers)
    frame.bankDetails:SetScript("OnEnter", showSellers)
    frame.bankDetails:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    frame.bankDetails:SetScript("OnHide", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
end

function ns.OpenRunPayouts(report, owner)
    if not report or report.active or not report.runID then return end
    if not frame then create() end
    selected, selectedOwner, page, showGross = report, owner, 1, false
    frame:Show()
    frame:Raise()
    draw()
end

ns.RefreshRunPayoutsIfShown = draw

function ns.AreRunPayoutsShown()
    return frame and frame:IsShown()
end
