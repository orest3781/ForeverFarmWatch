local _, ns = ...
local card, pendingItems, bagRefreshQueued

local function public(value)
    if not (issecretvalue and issecretvalue(value)) then return value end
end

-- Return copper for the whole stack. An unknown stack keeps the total partial.
local function grayStack(info)
    if canaccesstable and not canaccesstable(info) then return end
    local quality = public(info.quality)
    if (quality and quality > 0) or public(info.hasNoValue) then return 0 end
    if issecretvalue and issecretvalue(info.hasNoValue) then return end
    local id, count = public(info.itemID), public(info.stackCount)
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    if not id or not count or not getInfo then return end
    local _, _, cachedQuality, _, _, _, _, _, _, _, sell = getInfo(public(info.hyperlink) or id)
    if not quality or quality < 0 then quality = public(cachedQuality) end
    if quality and quality > 0 then return 0 end
    sell = public(sell)
    if quality == 0 and type(sell) == "number" and sell >= 0 then return sell * count end
    pendingItems[id] = true -- GetItemInfo requests missing item data.
end

local function refreshBags()
    pendingItems = {}
    local api = C_Container
    local inv = Constants and Constants.InventoryConstants or {}
    local last = (inv.NumBagSlots or NUM_BAG_SLOTS or 4) + (inv.NumReagentBagSlots or 0)
    local copper, free, capacity = 0, 0, 0
    local partial, spaceKnown = false, true
    if api and api.GetContainerNumSlots and api.GetContainerItemInfo then
        for bag = 0, last do
            local size = public(api.GetContainerNumSlots(bag))
            if not size or (bag == 0 and size == 0) then
                partial, spaceKnown = true, false
            elseif size > 0 then
                local empty = api.GetContainerNumFreeSlots and public(api.GetContainerNumFreeSlots(bag))
                local occupied = 0
                for slot = 1, size do
                    local info = api.GetContainerItemInfo(bag, slot)
                    if issecretvalue and issecretvalue(info) then
                        partial = true
                    elseif info then
                        occupied = occupied + 1
                        local value = grayStack(info)
                        if value then copper = copper + value else partial = true end
                    end
                end
                capacity = capacity + size
                if type(empty) == "number" and empty >= 0 and empty <= size then
                    free = free + empty
                    if occupied ~= size - empty then partial = true end
                else spaceKnown = false end
            end
        end
    else partial, spaceKnown = true, false end
    local value = ns.FormatMoney(copper)
    if partial then value = copper > 0 and ("≥ " .. value) or "Pending" end
    card.gray:SetText(value)
    card.space:SetText(spaceKnown and capacity > 0 and ("%d / %d free"):format(free, capacity) or "—")
end

local function refreshWallet()
    card.gold:SetText(ns.FormatMoney(public(GetMoney())))
end

function ns.UpdateFarmSummaryRun(run)
    if not card or not card:IsVisible() then return end
    card:SetHeight((run and 156 or 98) + (card.mailTab and 24 or 0))
    card.divider:SetShown(run ~= nil)
    card.runName:SetText(run and run.name or "")
    card.runStats:SetText(run and ("%s  ·  %d kills  ·  %d looted"):format(ns.FormatRunTime(run.elapsed), run.allKills, run.totalUnits) or "")
    local rate = run and run.grossKnownPerHour
    local value = rate and ns.FormatMoney(math.floor(rate + 0.5)) or "—"
    card.runRate:SetText(run and ("Loot value / hr   " .. (rate and run.unknownItems > 0 and "≥ " or "") .. value) or "")
end

function ns.RefreshFarmSummaryMail()
    if not card or not card:IsVisible() or not ns.GetFarmMailShortcut then return end
    local caption, tab, pending = ns.GetFarmMailShortcut()
    card.mailTab, card.mailPending = tab, pending
    card.mail:SetText(caption)
    card.mail:SetShown(tab ~= nil)
    ns.UpdateFarmSummaryRun(ns.GetActiveRouteRun())
end

local function label(frame, font, x, y, width, align)
    local f = frame:CreateFontString(nil, "OVERLAY", font)
    f:SetPoint("TOPLEFT", x, -y)
    f:SetWidth(width)
    f:SetJustifyH(align or "LEFT")
    f:SetWordWrap(false)
    return f
end

local function metric(frame, caption, y)
    label(frame, "GameFontHighlightSmall", 13, y, 96):SetText(caption)
    return label(frame, "GameFontHighlight", 110, y, 146, "RIGHT")
end

local function create()
    local f = CreateFrame("Frame", "ForeverFarmWatchSummaryCard", UIParent, "BackdropTemplate")
    f:Hide()
    f:SetSize(270, 98)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    local db = ns.GetCharacterSettings()
    if type(db.summaryX) == "number" and type(db.summaryY) == "number" then
        f:SetPoint("TOP", UIParent, "CENTER", db.summaryX, db.summaryY)
    else
        f:SetPoint("TOPRIGHT", UIParent, "RIGHT", -24, -20)
    end
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, top = self:GetCenter(), self:GetTop()
        local cx, cy = UIParent:GetCenter()
        if x and top and cx and cy then
            db.summaryX, db.summaryY = x - cx, top - cy
            self:ClearAllPoints()
            self:SetPoint("TOP", UIParent, "CENTER", db.summaryX, db.summaryY)
        end
    end)
    f:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Tooltips\\UI-Tooltip-Border", edgeSize=12,
        insets={left=3,right=3,top=3,bottom=3}})
    f:SetBackdropColor(0.045, 0.075, 0.065, 0.95)
    f:SetBackdropBorderColor(0.55, 0.50, 0.32)
    label(f, "GameFontNormal", 13, 12, 125):SetText("Farm Watch")
    f.open = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.open:SetPoint("TOPRIGHT", -28, -7)
    f.open:SetSize(58, 21)
    f.open:SetText("Open")
    f.open:SetScript("OnClick", function() ns.OpenFarmWorkspace(db.minimizedFarmPage or "home") end)
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetSize(23, 23)
    f.close:SetPoint("TOPRIGHT", -4, -6)
    f.close:SetScript("OnClick", function() ns.SetFarmSummaryPage(nil) end)
    f.gold = metric(f, "Gold on hand", 36)
    f.gold:SetTextColor(1, 0.84, 0.55)
    f.gray = metric(f, "Gray vendor value", 56)
    f.space = metric(f, "Bag slots", 76)
    f.divider = f:CreateTexture(nil, "ARTWORK")
    f.divider:SetColorTexture(0.43, 0.41, 0.26)
    f.divider:SetPoint("TOPLEFT", 13, -96)
    f.divider:SetSize(243, 1)
    f.runName = label(f, "GameFontNormal", 13, 102, 243)
    f.runStats = label(f, "GameFontHighlightSmall", 13, 121, 243)
    f.runRate = label(f, "GameFontHighlightSmall", 13, 137, 243)
    f.mail = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.mail:SetPoint("BOTTOMLEFT", 11, 7)
    f.mail:SetSize(247,20)
    f.mail:Hide()
    f.mail:SetScript("OnClick", function() if f.mailTab then ns.OpenFarmBankMail(f.mailTab) end end)
    f:SetScript("OnShow", function(self)
        for _, event in ipairs({"PLAYER_MONEY","BAG_UPDATE_DELAYED","GET_ITEM_INFO_RECEIVED","PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED"}) do
            self:RegisterEvent(event)
        end
        refreshWallet()
        refreshBags()
        ns.RefreshFarmSummaryMail()
        ns.UpdateFarmSummaryRun(ns.GetActiveRouteRun())
    end)
    f:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
    f:SetScript("OnEvent", function(_, event, id, success)
        if event == "PLAYER_MONEY" then refreshWallet() return end
        if event == "GET_ITEM_INFO_RECEIVED" and not (public(success) and (pendingItems[public(id)] or (f.mailPending and f.mailPending[public(id)]))) then return end
        if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then refreshWallet() end
        if bagRefreshQueued then return end
        bagRefreshQueued = true
        C_Timer.After(0, function()
            bagRefreshQueued = nil
            if f:IsVisible() then refreshBags(); ns.RefreshFarmSummaryMail() end
        end)
    end)
    return f
end

function ns.SetFarmSummaryPage(page)
    ns.GetCharacterSettings().minimizedFarmPage = page
    if page then
        card = card or create()
        card:Show()
    elseif card then card:Hide() end
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    local page = ns.GetCharacterSettings().minimizedFarmPage
    if page then ns.SetFarmSummaryPage(page) end
end)
