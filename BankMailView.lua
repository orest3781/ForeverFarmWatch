local _, ns = ...
local frame, rows, view, page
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

local function draw()
    local runs = view == "runs"
    local options = ns.GetBankDraftOptions()
    frame.auto:SetText(options.enabled and "Auto-fill on" or "Auto-fill off")
    frame.bank:SetText(options.name or (options.fromTSM and "Choose bank alt" or "Select recipient"))
    frame.minimum:SetText(("Min. %d%%"):format(options.minimum))
    frame.runs:SetEnabled(not runs)
    frame.mail:SetEnabled(runs)
    frame.description:SetText(runs and "Select a farm run to compare its matched cash with its opening estimate." or
        "Attachments sent between your characters. Each pickup makes those copies available to the recipient.")
    frame.first:SetText(runs and "Farm run" or "Attachment")
    frame.second:SetText(runs and "Where the loot is" or "Sender and recipient")
    frame.third:SetText(runs and "Run cash / hr" or "Mail status")
    local pages = math.max(1, math.ceil(#rows / pageSize))
    page = math.min(math.max(page, 1), pages)
    frame.pages:SetText(("%d / %d"):format(page, pages))
    frame.prev:SetEnabled(page > 1)
    frame.next:SetEnabled(page < pages)
    for i, widget in ipairs(frame.rows) do
        local row = rows[(page - 1) * pageSize + i]
        widget.entry = row
        widget:SetShown(row ~= nil)
        widget:EnableMouse(runs)
        if row then
            local destination = runs and ns.FarmRunMapLocation(row.report)
            widget.map:SetDestination(destination, "Map")
            widget.title:SetWidth(destination and 184 or 240)
            widget.detail:SetWidth(destination and 184 or 244)
            local stamp = date("%b %d  %H:%M", row.at)
            if runs then
                local report, settled = row.report, row.settled
                widget.title:SetText(report.name)
                widget.detail:SetText(row.farmer .. "  ·  " .. stamp)
                widget.middle:SetText(("%d in mail  ·  %d held by alts"):format(settled.inTransitUnits or 0, settled.bankHeldUnits or 0))
                widget.middleDetail:SetText(("%d sold by alts"):format(settled.bankSoldUnits or 0))
                local rate, status = ns.FarmPayoutRate(settled, report.elapsed)
                widget.right:SetText(ns.FormatPayoutMoney(rate))
                widget.rightDetail:SetText(status)
            else
                local m = row.transfer
                widget.title:SetText(m.name or ("Item %d"):format(m.itemID))
                widget.detail:SetText(("%d units  ·  %s"):format(m.quantity, stamp))
                widget.middle:SetText(row.sender)
                widget.middleDetail:SetText("To " .. row.recipient)
                local returned = m.receiveOwner == m.from
                widget.right:SetText(m.receivedAt and (returned and "Returned" or "Collected") or "Sent")
                widget.rightDetail:SetText(m.receivedAt and date("%b %d  %H:%M", m.receivedAt) or "Pickup unverified")
            end
        end
    end
    frame.empty:SetShown(#rows == 0)
    frame.empty:SetText(runs and "No mailed farm runs yet. Finish a run and mail some of its loot to your bank alt." or
        "No recorded transfers between known characters. Sign in on your bank alt, then collect a tracked attachment.")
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
    elseif account then
        for _, m in ipairs(ns.GetBankMailTransfers()) do
            local from, to = account.characters[m.from], account.characters[m.to]
            if from and to then
                rows[#rows + 1] = { transfer = m, at = m.sentAt, key = m.key, sender = from.name, recipient = to.name }
            end
        end
        table.sort(rows, moreRecent)
    end
    draw()
end

local function setView(value)
    view, page = value, 1
    refresh()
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
    frame.mail = button(frame, 132, 47, 116, "Attachments", function() setView("mail") end)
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
            if self.entry and self.entry.report then ns.OpenRunPayouts(self.entry.report, self.entry.owner) end
        end)
        frame.rows[i] = row
    end
    frame.empty = text(frame, "GameFontHighlight", 44, 200, 540)
    frame.empty:SetJustifyH("CENTER")
    frame.prev = button(frame, 15, 369, 55, "Prev", function() page = page - 1 draw() end)
    frame.pages = text(frame, "GameFontHighlightSmall", 81, 375, 43)
    frame.next = button(frame, 130, 369, 55, "Next", function() page = page + 1 draw() end)
    text(frame, "GameFontHighlightSmall", 207, 373, 401, "Check auction mail on the seller, then /reload or switch characters.")
    text(frame, "GameFontNormal", 16, 409, 592, "Auction stock drafts")
    local function change(which) ns.ChangeBankDraftOption(which); draw() end
    frame.auto = button(frame, 15, 432, 103, "Auto-fill", function() change("enabled") end)
    frame.bank = button(frame, 123, 432, 214, "Choose bank alt", function() change("bank") end)
    frame.minimum = button(frame, 342, 432, 94, "Min. 75%", function() change("minimum") end)
    button(frame, 441, 432, 160, "Prepare at mailbox", function() ns.PrepareBankMailDraft() end)
    text(frame, "GameFontHighlightSmall", 17, 463, 598, "Click the bank name or sale rate to change it. Hold Shift when opening mail to skip one visit.")
    if ns.DockFarmPanel then ns.DockFarmPanel("mail", frame, close)
    else table.insert(UISpecialFrames, frame:GetName()) end
end

function ns.OpenFarmBankMail(tab)
    if not frame then create() end
    view = view or "runs"
    if tab == "runs" then view, page = "runs", 1 end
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
