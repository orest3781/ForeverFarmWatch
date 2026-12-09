local _, ns = ...
local frame, rows, view, page
local selectedID, parentView, parentPage, letter, draftText
local pageSize = 5

local function text(parent, font, x, y, width, value)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", x, -y)
    fs:SetWidth(width)
    fs:SetJustifyH("LEFT")
    if value then fs:SetText(value) end
    return fs
end

local function button(parent, x, y, width, caption, handler)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 23)
    b:SetPoint("TOPLEFT", x, -y)
    b:SetText(caption)
    b:SetScript("OnClick", handler)
    return b
end

local function dateText(at) return date("%b %d  %H:%M", at) end

local function visitText()
    local v = ns.GetFarmMailVisit and ns.GetFarmMailVisit()
    if v then
        return ("%s visit · %d letters matched · %d units collected · %d returned"):format(
            v.closed and "Last" or "This", v.matched, v.collected, v.returned)
    end
    return "Open the recipient’s mailbox to match letters and verify pickups."
end

local function draw()
    local runs = view == "runs"
    local draft, contents = view == "draft", view == "letter"
    local options = ns.GetBankDraftOptions()
    frame.auto:SetText(options.enabled and "Auto-fill on" or "Auto-fill off")
    frame.bank:SetText(options.name or (options.fromTSM and "Choose bank alt" or "Select recipient"))
    frame.minimum:SetText(("Min. %d%%"):format(options.minimum))
    frame.runs:SetEnabled(not runs)
    frame.mail:SetEnabled(view ~= "letters")
    frame.attention:SetEnabled(view ~= "attention")
    frame.draft:SetEnabled(not draft)
    frame.back:SetShown(contents)
    frame.description:SetText(runs and "Select a farm run to compare its matched cash with its opening estimate."
        or draft and draftText or contents and letter and (letter.sender .. " → " .. letter.recipient .. "  ·  " .. dateText(letter.at))
        or visitText())
    frame.first:SetText(runs and "Farm run" or draft and "Bag stack" or contents and "Attachment" or "Letter")
    frame.second:SetText(runs and "Where the loot is" or draft and "Draft decision" or contents and "Confirmed movement" or "Contents")
    frame.third:SetText(runs and "Run cash / hr" or draft and "Sale rate" or contents and "Farm receipt" or "Last confirmed step")
    frame.hint:SetText(runs and "Select a run to see its cash and deposit losses."
        or draft and "Whole stacks only. Review the letter and click Send."
        or contents and "A matched attachment opens its farm’s payout."
        or "Select a letter to review its attachments.")
    local pages = math.max(1, math.ceil(#rows / pageSize))
    page = math.min(math.max(page, 1), pages)
    frame.pages:SetText(("%d / %d"):format(page, pages))
    frame.prev:SetEnabled(page > 1)
    frame.next:SetEnabled(page < pages)
    for i, widget in ipairs(frame.rows) do
        local row = rows[(page - 1) * pageSize + i]
        widget.entry = row
        widget:SetShown(row ~= nil)
        widget:EnableMouse(true)
        if row then
            local destination = runs and ns.FarmRunMapLocation(row.report)
            widget.map:SetDestination(destination, "Map")
            widget.title:SetWidth(destination and 184 or 240)
            widget.detail:SetWidth(destination and 184 or 244)
            if runs then
                local report, settled = row.report, row.settled
                widget.title:SetText(report.name)
                widget.detail:SetText(row.farmer .. "  ·  " .. dateText(row.at))
                widget.middle:SetText(("%d in mail  ·  %d held by alts"):format(settled.inTransitUnits or 0, settled.bankHeldUnits or 0))
                widget.middleDetail:SetText(("%d sold by alts"):format(settled.bankSoldUnits or 0))
                local rate, status = ns.FarmPayoutRate(settled, report.elapsed)
                widget.right:SetText(ns.FormatPayoutMoney(rate))
                widget.rightDetail:SetText(status)
            elseif draft then
                widget.title:SetText(row.name or ("Item %d"):format(row.itemID))
                widget.detail:SetText(row.count and ("%d units"):format(row.count) or "Quantity pending")
                widget.middle:SetText(row.action or "Keep")
                widget.middleDetail:SetText(row.reason)
                widget.right:SetText(row.rate and ("%g%%"):format(math.floor(row.rate * 1000 + 0.5) / 10) or "—")
                widget.rightDetail:SetText(row.basis or "")
            elseif contents then
                widget.title:SetText(row.name)
                widget.detail:SetText(("%d sent  ·  %d uncollected or unverified"):format(row.units, row.remaining))
                widget.middle:SetText(("%d collected  ·  %d returned"):format(row.collected,row.returned))
                widget.middleDetail:SetText(row.seller and ("%d sold by %s across this run"):format(row.seller.soldUnits,letter.recipient) or "")
                widget.right:SetText(row.source)
                widget.rightDetail:SetText(row.report and row.report.name or "")
            else
                local first = row.items[1]
                widget.title:SetText(row.sender .. " → " .. row.recipient)
                widget.detail:SetText(("Letter #%d  ·  %s"):format(row.id, dateText(row.at)))
                widget.middle:SetText(("%s ×%d"):format(first.name,first.units))
                widget.middleDetail:SetText(("%d item types  ·  %d units"):format(#row.items,row.units))
                widget.right:SetText(row.status)
                widget.rightDetail:SetText(row.remaining==0 and row.lastPickup and dateText(row.lastPickup)
                    or row.lastSeenAt and ("Seen " .. dateText(row.lastSeenAt)) or ("%d collected"):format(row.collected))
            end
        end
    end
    frame.empty:SetShown(#rows == 0)
    frame.empty:SetText(runs and "No mailed farm runs yet. Finish a run and mail some of its loot to your bank alt."
        or draft and "No bag stacks to preview." or view == "attention" and "No tracked letters awaiting pickup confirmation for this character."
        or "No recorded letters here yet.")
end

local function moreRecent(a, b)
    if a.at ~= b.at then return a.at > b.at end
    return a.key < b.key
end

function ns.GetMailedFarmRuns(account, settled, seller)
    local entries = {}
    for owner, byRun in pairs(settled.byOwner or {}) do
        local char = account.characters[owner]
        for _, report in ipairs(char and char.runs or {}) do
            local run = byRun[report.runID]
            if run and (run.mailedUnits or 0) > 0 and (not seller or (run.bankSellers and run.bankSellers[seller])) then
                entries[#entries + 1] = { owner=owner, farmer=char.name, report=report, settled=run,
                    at=report.finishedAt, key=owner .. ":" .. report.runID }
            end
        end
    end
    table.sort(entries, moreRecent)
    return entries
end

local function refresh()
    if not frame or not frame:IsShown() then return end
    local account = ns.GetFarmBankAccount()
    rows = {}
    if account and view == "runs" then
        rows = ns.GetMailedFarmRuns(account, ns.GetFarmRunSettlements())
    elseif view == "draft" then
        frame.draftPending = nil
        local options = ns.GetBankDraftOptions()
        local prepared = ns.GetPreparedFarmMailPreview and ns.GetPreparedFarmMailPreview()
        if prepared then
            rows = prepared.review
            draftText = ("Prepared for %s · %d stacks attached · %d%% minimum"):format(prepared.to,#prepared.queue,prepared.minimum)
        elseif not options.name then draftText = "Choose a bank recipient below to preview a letter."
        elseif options.self then draftText = "This is the bank recipient. Open Needs attention to review incoming mail."
        elseif InCombatLockdown() then draftText = "Bag decisions refresh when combat ends."
        else
            local queue, why, pending, review, waiting = ns.PlanBankDraft(options.minimum,true)
            rows = review or {}
            frame.draftPending = waiting
            draftText = why or ("Bag preview for %s · %d stacks ready · %d%% minimum%s"):format(
                options.name,#queue,options.minimum,pending and " · item data pending" or "")
        end
    elseif account and view == "letter" then
        letter = nil
        for _, candidate in ipairs(ns.GetFarmMailLetters(false)) do
            if candidate.id == selectedID then letter = candidate break end
        end
        if letter then
            rows = letter.items
            local result = ns.GetFarmRunSettlements()
            for _, item in ipairs(rows) do
                local sourceItem
                item.report,item.source,item.owner,sourceItem = ns.GetFarmAttachmentReceipt(item,result,account)
                item.seller = sourceItem and sourceItem.bankSellers[letter.to]
            end
        end
    elseif account then
        rows = ns.GetFarmMailLetters(view == "attention")
    end
    draw()
end

local function setView(value)
    view, page = value, 1
    refresh()
end

local queued
function ns.OnFarmMailReviewChanged()
    if queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = nil
        if frame and frame:IsVisible() and view ~= "runs" then refresh() end
        if ns.RefreshFarmSummaryMail then ns.RefreshFarmSummaryMail() end
    end)
end

local function create()
    frame = CreateFrame("Frame", "ForeverFarmWatchBankMailFrame", UIParent, "BackdropTemplate")
    frame:Hide()
    frame:SetSize(634, 486)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 8)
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
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() frame:Hide() end)
    text(frame, "GameFontNormalLarge", 17, 16, 330, "Bank mail")
    button(frame, 498, 12, 90, "Refresh", refresh)
    frame.runs = button(frame, 15, 47, 111, "Mailed runs", function() setView("runs") end)
    frame.attention = button(frame, 132, 47, 133, "Needs attention", function() setView("attention") end)
    frame.mail = button(frame, 271, 47, 100, "All letters", function() setView("letters") end)
    frame.draft = button(frame, 377, 47, 123, "Draft preview", function() setView("draft") end)
    frame.back = button(frame, 506, 47, 96, "Back to list", function()
        view, page = parentView or "letters", parentPage or 1
        refresh()
    end)
    frame.description = text(frame, "GameFontHighlightSmall", 18, 84, 592)
    frame.first = text(frame, "GameFontNormalSmall", 18, 117, 213)
    frame.second = text(frame, "GameFontNormalSmall", 269, 117, 204)
    frame.third = text(frame, "GameFontNormalSmall", 489, 117, 127)
    frame.rows = {}
    for i = 1, pageSize do
        local row = CreateFrame("Button", nil, frame)
        row:SetSize(601, 40)
        row:SetPoint("TOPLEFT", 16, -141 - (i-1)*43)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.title = text(row, "GameFontHighlight", 2, 0, 240)
        row.detail = text(row, "GameFontHighlightSmall", 2, 19, 244)
        row.middle = text(row, "GameFontHighlightSmall", 253, 0, 207)
        row.middleDetail = text(row, "GameFontHighlightSmall", 253, 19, 207)
        row.map = ns.CreateFarmMapButton(row,190,6,52)
        row.right = text(row, "GameFontHighlight", 473, 0, 127)
        row.rightDetail = text(row, "GameFontHighlightSmall", 473, 19, 127)
        for _, fs in ipairs({row.title,row.detail,row.middle,row.middleDetail,row.right,row.rightDetail}) do fs:SetWordWrap(false) end
        row.detail:SetTextColor(0.67, 0.80, 0.77)
        row.middleDetail:SetTextColor(0.67, 0.80, 0.77)
        row.rightDetail:SetTextColor(0.67, 0.80, 0.77)
        row:SetScript("OnClick", function(self)
            if not self.entry then return end
            if self.entry.report then ns.OpenRunPayouts(self.entry.report, self.entry.owner)
            elseif view == "attention" or view == "letters" then
                selectedID, parentView, parentPage = self.entry.id, view, page
                setView("letter")
            end
        end)
        row:SetScript("OnEnter", function(self)
            if not self.entry then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.title:GetText())
            for _, fs in ipairs({self.detail,self.middle,self.middleDetail,self.right,self.rightDetail}) do
                if fs:GetText() and fs:GetText() ~= "" then GameTooltip:AddLine(fs:GetText(),0.85,0.90,0.83,true) end
            end
            if view == "letter" and self.entry.seller then
                local s = self.entry.seller
                GameTooltip:AddLine(("This item across the run: %s in confirmed receipts, %s in lost deposits."):format(
                    ns.FormatPayoutMoney(s.auctionCopper+s.vendorCopper), ns.FormatPayoutMoney(s.lostDeposits)),1,0.84,0.55,true)
            end
            if view == "letter" and self.entry.lastPickup then
                GameTooltip:AddLine("Last confirmed pickup · " .. dateText(self.entry.lastPickup),0.85,0.90,0.83)
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
        frame.rows[i] = row
    end
    frame.empty = text(frame, "GameFontHighlight", 44, 200, 540)
    frame.empty:SetJustifyH("CENTER")
    frame.prev = button(frame, 15, 369, 55, "Prev", function() page = page - 1 draw() end)
    frame.pages = text(frame, "GameFontHighlightSmall", 81, 375, 43)
    frame.next = button(frame, 130, 369, 55, "Next", function() page = page + 1 draw() end)
    frame.hint = text(frame, "GameFontHighlightSmall", 207, 373, 401)
    text(frame, "GameFontNormal", 16, 409, 592, "Auction stock drafts")
    local function change(which)
        ns.ChangeBankDraftOption(which)
        refresh()
    end
    frame.auto = button(frame, 15, 432, 103, "Auto-fill", function() change("enabled") end)
    frame.bank = button(frame, 123, 432, 214, "Choose bank alt", function() change("bank") end)
    frame.minimum = button(frame, 342, 432, 94, "Min. 75%", function() change("minimum") end)
    button(frame, 441, 432, 160, "Prepare at mailbox", function() ns.PrepareBankMailDraft() end)
    text(frame, "GameFontHighlightSmall", 17, 463, 598, "Click the bank name or sale rate to change it. Hold Shift when opening mail to skip one visit.")
    frame:SetScript("OnShow", function(self)
        for _, event in ipairs({"BAG_UPDATE_DELAYED","PLAYER_REGEN_ENABLED","GET_ITEM_INFO_RECEIVED","MAIL_SEND_INFO_UPDATE"}) do
            self:RegisterEvent(event)
        end
    end)
    frame:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
    frame:SetScript("OnEvent", function(_, event, id, success)
        if event == "GET_ITEM_INFO_RECEIVED" and issecretvalue and (issecretvalue(id) or issecretvalue(success)) then return end
        if view == "draft" and (event ~= "GET_ITEM_INFO_RECEIVED" or (success and frame.draftPending and frame.draftPending[id])) then
            ns.OnFarmMailReviewChanged()
        end
    end)
    if ns.DockFarmPanel then ns.DockFarmPanel("mail", frame, close)
    else table.insert(UISpecialFrames, frame:GetName()) end
end

function ns.OpenFarmBankMail(tab)
    if not frame then create() end
    local options = ns.GetBankDraftOptions()
    if not view then
        view = (options.self or (not options.name and #ns.GetFarmMailLetters(true) > 0)) and "attention"
            or options.name and "draft" or "runs"
    end
    if tab == "runs" or tab == "draft" or tab == "attention" or tab == "letters" then view, page = tab, 1 end
    if not page or not ns.ActivateFarmWorkspacePage then page = 1 end
    if ns.ActivateFarmWorkspacePage then ns.ActivateFarmWorkspacePage("mail") end
    frame:Show()
    if not ns.ActivateFarmWorkspacePage then frame:Raise() end
    refresh()
end

function ns.IsFarmBankMailShown()
    return frame and frame:IsShown()
end

ns.RefreshFarmBankMailIfShown = refresh
