local _, ns = ...
local panel
local scope, page, words = "history", 1, {}
local history, coverage, regions, rows, pending
local PAGE_SIZE = 8
local scopes = {{"history", "My auctions"}, {"bags", "In my bags"}, {"farms", "Farm drops"}, {"crafts", "My crafts"}}
local emptyText = {
    history = "No completed auctions from your recorded characters in the last 30 days. Try Farm drops for regional rates.",
    bags = "No eligible auction items found in your carried bags.",
    farms = "No auctionable farm drops found.",
    crafts = "No auctionable learned outputs found. Enable OneForAll and open your character’s profession window.",
}

local function label(parent, font, x, y, width, height)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetPoint("TOPLEFT", x, -y)
    text:SetSize(width, height)
    text:SetJustifyH("LEFT")
    return text
end

local function button(parent, title, x, y, width, click)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetPoint("TOPLEFT", x, -y)
    b:SetSize(width, 24)
    b:SetText(title)
    b:SetScript("OnClick", click)
    return b
end

local function percent(rate)
    return ("%g%%"):format(math.floor(rate * 1000 + 0.5) / 10)
end

local function draw()
    local visible = {}
    for _, row in ipairs(rows or {}) do
        if ns.MatchesFarmSearch(row.name:lower(), words) then visible[#visible+1] = row end
    end
    local pages = math.max(1, math.ceil(#visible / PAGE_SIZE))
    page = math.max(1, math.min(pages, page))
    for i, line in ipairs(panel.lines) do
        local row = visible[(page-1) * PAGE_SIZE + i]
        line:SetShown(row ~= nil)
        if row then
            line.name:SetText(row.name)
            line.rate:SetText(row.rate and percent(row.rate) or "—")
            line.basis:SetText(row.basis)
            local h = row.personal
            local farm = ns.FarmDropMapLocation(row.itemID)
            line.map:SetDestination(farm, "Farm map")
            line.sample:SetWidth(farm and 157 or 234)
            line.sample:SetText(h and ("%d sold / %d units · %dd"):format(h.sold, h.total, h.days) or "—")
            line.item = row
        end
    end
    panel.pager:SetText(("%d / %d   ·   %d items"):format(page, pages, #visible))
    panel.prev:SetEnabled(page > 1)
    panel.next:SetEnabled(page < pages)
    local message
    if #visible == 0 then
        if #words > 0 then message = "No items match your search."
        elseif pending and next(pending) then message = "Waiting for item information."
        elseif scope == "history" and not coverage then message = "TSM auction history is unavailable. Try Farm drops for regional rates."
        else message = emptyText[scope] end
    end
    panel.empty:SetText(message or "")
    panel.empty:SetShown(message ~= nil)
    for key, b in pairs(panel.tabs) do b:SetEnabled(key ~= scope) end
end

local function refresh(reloadHistory)
    if reloadHistory then
        history, coverage = ns.ReadFarmSellHistory(GetServerTime())
        regions = {}
    end
    rows, pending = ns.GetFarmSellRanking(scope, history, regions)
    draw()
end

local function tooltip(line)
    local row = line.item
    if not row then return end
    GameTooltip:SetOwner(line, "ANCHOR_RIGHT")
    GameTooltip:SetText(row.name)
    if row.rate then GameTooltip:AddLine(row.basis .. " · " .. percent(row.rate), 1, 0.83, 0.40) end
    local h = row.personal
    if h then
        GameTooltip:AddLine(("%d units sold, %d expired, %d cancelled."):format(h.sold, h.expired, h.cancelled), 1, 1, 1, true)
        GameTooltip:AddLine(("Recorded on %d %s in the last 30 days (UTC)."):format(h.days, h.days == 1 and "day" or "days"), 0.8, 0.85, 0.8, true)
    end
    if row.basis == "TSM region" then GameTooltip:AddLine("Average posting sale rate across auction houses in your region.", 0.8, 0.85, 0.8, true)
    elseif row.basis == "Early history" then GameTooltip:AddLine("Limited personal history. A regional rate is unavailable.", 0.8, 0.85, 0.8, true)
    elseif not row.rate then GameTooltip:AddLine("No personal or regional sale rate is available.", 0.8, 0.85, 0.8, true) end
    GameTooltip:Show()
end

local function create()
    panel = CreateFrame("Frame", "ForeverFarmWatchSellsFrame", UIParent, "BackdropTemplate")
    panel:Hide()
    panel:SetSize(698, 505)
    label(panel, "GameFontNormalLarge", 15, 12, 295, 25):SetText("What sells")
    button(panel, "Refresh", 592, 12, 90, function() refresh(true) end)
    label(panel, "GameFontHighlight", 15, 43, 655, 22):SetText("Auction sell-through by item. Your last 30 days include sales made by your recorded bank alts.")
    panel.tabs = {}
    for i, entry in ipairs(scopes) do
        local key = entry[1]
        panel.tabs[key] = button(panel, entry[2], 15 + (i-1)*103, 79, 100, function()
            scope, page = key, 1
            refresh(false)
        end)
    end
    panel.search = ns.CreateFarmSearch(panel, 236, "Find an item", function(query)
        words, page = query, 1
        draw()
    end)
    panel.search:SetPoint("TOPLEFT", 444, -79)
    label(panel, "GameFontNormalSmall", 16, 117, 225, 18):SetText("Item")
    label(panel, "GameFontNormalSmall", 257, 117, 62, 18):SetText("Rate")
    label(panel, "GameFontNormalSmall", 327, 117, 107, 18):SetText("Based on")
    label(panel, "GameFontNormalSmall", 447, 117, 234, 18):SetText("Your 30-day history")
    panel.lines = {}
    for i = 1, PAGE_SIZE do
        local line = CreateFrame("Frame", nil, panel)
        line:SetPoint("TOPLEFT", 14, -138-(i-1)*34)
        line:SetSize(670, 33)
        line:EnableMouse(true)
        local divider = line:CreateTexture(nil, "BACKGROUND")
        divider:SetColorTexture(0.40, 0.39, 0.28, 0.55)
        divider:SetPoint("BOTTOMLEFT")
        divider:SetSize(668, 1)
        line.name = label(line, "GameFontHighlight", 2, 0, 232, 32)
        line.rate = label(line, "GameFontNormal", 243, 0, 65, 32)
        line.basis = label(line, "GameFontHighlightSmall", 313, 0, 115, 32)
        line.sample = label(line, "GameFontHighlightSmall", 433, 0, 234, 32)
        line.map = ns.CreateFarmMapButton(line,593,5,73)
        line:SetScript("OnEnter", tooltip)
        line:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
        panel.lines[i] = line
    end
    panel.empty = label(panel, "GameFontHighlight", 16, 161, 657, 48)
    panel.prev = button(panel, "Prev", 15, 416, 65, function() page = page-1; draw() end)
    panel.next = button(panel, "Next", 86, 416, 65, function() page = page+1; draw() end)
    panel.pager = label(panel, "GameFontHighlightSmall", 166, 416, 280, 24)
    label(panel, "GameFontHighlightSmall", 15, 449, 665, 46):SetText(
        "Your rate uses units sold, expired and cancelled across item variants. It takes priority after outcomes on 3 distinct days. With less history, the list uses a TSM regional rate or shows early history below the ranked items.")
    panel:SetScript("OnShow", function(self)
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        refresh(true)
    end)
    panel:SetScript("OnEvent", function(self, event, id, success)
        if event == "BAG_UPDATE_DELAYED" and scope ~= "bags" then return end
        if event == "GET_ITEM_INFO_RECEIVED" and (not success or not pending or not pending[id]) then return end
        if self.queued then return end
        self.queued = true
        C_Timer.After(0.15, function()
            self.queued = nil
            if self:IsVisible() then refresh(false) end
        end)
    end)
    panel:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        for _, line in ipairs(self.lines) do if GameTooltip:IsOwned(line) then GameTooltip:Hide(); break end end
    end)
    ns.DockFarmPanel("sells", panel)
end

function ns.OpenWhatSells()
    if not panel then create() end
    ns.ActivateFarmWorkspacePage("sells")
    if panel:IsShown() then refresh(true) else panel:Show() end
end
