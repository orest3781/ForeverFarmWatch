local _, ns = ...
local panel, selected, page, words = nil, nil, 1, {}
local PAGE_SIZE = 7

local function label(parent, font, x, y, width, height)
    local f = parent:CreateFontString(nil, "OVERLAY", font)
    f:SetPoint("TOPLEFT", x, -y)
    f:SetSize(width, height)
    f:SetJustifyH("LEFT")
    return f
end

local function button(parent, name, x, y, width, action)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetPoint("TOPLEFT", x, -y)
    b:SetSize(width, 24)
    b:SetText(name)
    b:SetScript("OnClick", action)
    return b
end

local function draw()
    local book = ns.GetAuctionWatchBook()
    local visits = book and book.visits or {}
    local index = #visits
    if selected then
        for i, visit in ipairs(visits) do if visit.id == selected then index = i; break end end
    end
    local visit = visits[index]
    panel.older:SetEnabled(index > 1)
    panel.newer:SetEnabled(index < #visits)
    panel.previousID = visits[index-1] and visits[index-1].id
    panel.nextID = visits[index+1] and visits[index+1].id
    panel.stamp:SetText(visit and date("%b %d  %H:%M", visit.opened) or "No visits yet")
    panel.progress:SetText(visit and ("%s  ·  %d / %d observed  ·  %d failed"):format(
        visit.status, visit.sampled, visit.total, visit.failed) or "Visit an auction house to start collecting prices.")
    panel.bank:SetText(visit and ("Bank seller · " .. (visit.seller or "Choose a character in Bank mail")) or "")
    local rows = {}
    for id, q in pairs(visit and visit.quotes or {}) do
        if ns.MatchesFarmSearch(q.name:lower(), words) then rows[#rows+1] = {id=id, q=q} end
    end
    table.sort(rows, function(a,b)
        if a.q.name ~= b.q.name then return a.q.name < b.q.name end
        return a.id < b.id
    end)
    local pages = math.max(1, math.ceil(#rows/PAGE_SIZE))
    page = math.max(1, math.min(page, pages))
    for i, line in ipairs(panel.rows) do
        local r = rows[(page-1)*PAGE_SIZE+i]
        line:SetShown(r ~= nil)
        line.quote = r and r.q
        if r then
            local q, o = r.q, r.q.outcome
            local low = q.levels[1]
            line.name:SetText(q.name)
            line.origin:SetText(q.origin)
            local farm = ns.FarmDropMapLocation(r.id)
            line.map:SetDestination(farm,"Farm map")
            line.qty:SetWidth(farm and 132 or 195)
            line.price:SetWidth(farm and 132 or 195)
            line.price:SetText(low and ns.FormatMoney(low[1]) or "No buyouts seen")
            line.qty:SetText(low and ("%d at low · %d seen%s"):format(low[2], q.units, q.partial and "+" or "") or "—")
            line.sale:SetText(o and o.sold > 0 and ("%d sold · %s each"):format(o.sold, ns.FormatMoney(math.floor(o.proceeds/o.sold)))
                or o and "0 sold" or q.checkedAt and "No matched outcomes" or "Awaiting ledger")
            line.returns:SetText(o and ("%d expired · %d cancelled"):format(o.expired, o.cancelled) or "")
        end
    end
    panel.empty:SetShown(#rows == 0)
    panel.empty:SetText(#words > 0 and "No matching items in this visit." or "Prices appear as each item search finishes.")
    panel.prev:SetEnabled(page > 1)
    panel.next:SetEnabled(page < pages)
    panel.count:SetText(("%d / %d   ·   %d items"):format(page, pages, #rows))
end

function ns.RefreshAuctionWatchView()
    if panel and panel:IsVisible() then draw() end
end

local function tooltip(line)
    local q = line.quote
    if not q then return end
    GameTooltip:SetOwner(line, "ANCHOR_RIGHT")
    GameTooltip:SetText(q.name)
    GameTooltip:AddLine("Observed " .. date("%b %d %H:%M:%S", q.at))
    for _, level in ipairs(q.levels) do
        GameTooltip:AddLine(("%s each · %d units"):format(ns.FormatMoney(level[1]), level[2]), 1, 1, 1)
    end
    if q.partial then GameTooltip:AddLine("More listings may exist beyond the sampled page.") end
    GameTooltip:AddLine(q.rate and ("%g%% · %s"):format(math.floor(q.rate*1000+0.5)/10, q.basis) or "No sale-rate data")
    GameTooltip:AddLine(q.qualifies and "Met the 75% reference rule" or "Did not meet the 75% reference rule")
    local o = q.outcome
    if o then
        GameTooltip:AddLine(("Confirmed lost deposits · %s (%d returns with unknown fee)"):format(ns.FormatMoney(o.loss), o.unknownFees),1,1,1,true)
        GameTooltip:AddLine(("%d units matched by posting time · %d by receipt time only"):format(o.postedUnits,o.receiptUnits),1,1,1,true)
    end
    if q.checkedAt then GameTooltip:AddLine("Ledger checked " .. date("%b %d %H:%M",q.checkedAt)) end
    GameTooltip:Show()
end

local function create()
    panel = CreateFrame("Frame", "ForeverFarmWatchAuctionWatch", UIParent, "BackdropTemplate")
    panel:Hide()
    panel:SetSize(698, 505)
    label(panel,"GameFontNormalLarge",15,12,270,26):SetText("AH watchlist")
    panel.older = button(panel,"Earlier",319,12,68,function() selected=panel.previousID; page=1; draw() end)
    panel.stamp = label(panel,"GameFontHighlight",398,12,125,24)
    panel.newer = button(panel,"Later",520,12,60,function() selected=panel.nextID; page=1; draw() end)
    button(panel,"Check sales",586,12,97,function() ns.CompareAuctionWatch(); draw() end)
    panel.progress = label(panel,"GameFontHighlight",15,48,665,21)
    panel.bank = label(panel,"GameFontHighlightSmall",15,76,340,24)
    panel.search = ns.CreateFarmSearch(panel,255,"Find an observed item",function(query) words=query; page=1; draw() end)
    panel.search:SetPoint("TOPLEFT",425,-76)
    for _, col in ipairs({{15,"Item"},{255,"Unit ask / quantity"},{465,"Bank outcomes"}}) do
        label(panel,"GameFontNormalSmall",col[1],112,220,18):SetText(col[2])
    end
    panel.rows = {}
    for i=1,PAGE_SIZE do
        local line = CreateFrame("Frame",nil,panel)
        line:SetPoint("TOPLEFT",15,-135-(i-1)*38)
        line:SetSize(667,37)
        line:EnableMouse(true)
        line.name = label(line,"GameFontHighlight",0,0,225,19)
        line.origin = label(line,"GameFontHighlightSmall",0,19,225,16)
        line.price = label(line,"GameFontNormal",240,0,195,19)
        line.qty = label(line,"GameFontHighlightSmall",240,19,195,16)
        line.map = ns.CreateFarmMapButton(line,374,7,72)
        line.sale = label(line,"GameFontHighlight",450,0,215,19)
        line.returns = label(line,"GameFontHighlightSmall",450,19,215,16)
        line:SetScript("OnEnter",tooltip)
        line:SetScript("OnLeave",function(f) if GameTooltip:IsOwned(f) then GameTooltip:Hide() end end)
        panel.rows[i]=line
    end
    panel.empty=label(panel,"GameFontHighlight",15,155,665,40)
    panel.prev=button(panel,"Prev",15,407,65,function() page=page-1; draw() end)
    panel.next=button(panel,"Next",86,407,65,function() page=page+1; draw() end)
    panel.count=label(panel,"GameFontHighlightSmall",165,407,265,24)
    label(panel,"GameFontHighlightSmall",15,443,660,51):SetText(
        "Hover an item for price levels and its 75% reference result. Each bank outcome uses the nearest earlier observation within 24 hours of posting, or receipt when posting time is unknown.")
    panel:SetScript("OnShow",function() ns.CompareAuctionWatch(); draw() end)
    ns.DockFarmPanel("watch",panel)
end

function ns.OpenAuctionWatch()
    if not panel then create() end
    ns.ActivateFarmWorkspacePage("watch")
    if panel:IsShown() then ns.CompareAuctionWatch(); draw() else panel:Show() end
end
