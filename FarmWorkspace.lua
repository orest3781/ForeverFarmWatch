local _, ns = ...
local window, activePage
local pages, nav = {}, {}
local WIDTH, HEIGHT = 879, 574
local sections = {
    { "home", "Overview", "INV_Misc_Note_06" },
    { "next", "Farm next", "INV_Misc_Spyglass_03" },
    { "craft", "Professions", "INV_Misc_Book_09" },
    { "recipes", "Recipe sources", "INV_Scroll_03" },
    { "farms", "Farm catalog", "INV_Misc_Map_01" },
    { "faire", "Darkmoon prizes", "INV_Misc_Ticket_Tarot_Stack_01" },
    { "sells", "What sells", "INV_Misc_Coin_01" },
    { "watch", "AH watchlist", "INV_Misc_Spyglass_03" },
    { "runs", "My runs", "INV_Misc_Book_09" },
    { "mail", "Bank mail", "INV_Letter_15" },
}

local function hideDetails()
    if ForeverFarmWatchPayoutFrame then ForeverFarmWatchPayoutFrame:Hide() end
    if ForeverFarmWatchRunFrame then ForeverFarmWatchRunFrame:Hide() end
end

local function block(parent, layer, r, g, b, a)
    local tex = parent:CreateTexture(nil, layer)
    tex:SetColorTexture(r, g, b, a or 1)
    return tex
end

local function icon(parent, name, size, x, y)
    local tex = parent:CreateTexture(nil, "ARTWORK")
    tex:SetSize(size, size)
    tex:SetPoint("TOPLEFT", x, -y)
    tex:SetTexture("Interface\\Icons\\" .. name)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return tex
end

local function settings()
    if type(ForeverFarmWatchDB) ~= "table" then ForeverFarmWatchDB = {} end
    return ForeverFarmWatchDB
end

local function screenScale(width, height)
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    if w and h and w > 0 and h > 0 then return math.min(1, w / (width + 12), h / (height + 12)) end
    return 1
end

function ns.FitFarmDetail(frame)
    frame:SetScale(screenScale(frame:GetWidth(), frame:GetHeight()))
end

local function position()
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    if not w or not h or w <= 0 or h <= 0 then return end
    local scale = screenScale(WIDTH, HEIGHT)
    window:SetScale(scale)
    local db = settings()
    local saved = db.workspacePosition or db
    local maxX, maxY = (w - WIDTH * scale) / 2, (h - HEIGHT * scale) / 2
    local dx = math.min(maxX, math.max(-maxX, tonumber(saved.x) or 0))
    local dy = math.min(maxY, math.max(-maxY, tonumber(saved.y) or 0))
    window:ClearAllPoints()
    window:SetPoint("CENTER", UIParent, "CENTER", dx / scale, dy / scale)
    if ForeverFarmWatchPayoutFrame and ForeverFarmWatchPayoutFrame:IsShown() then ns.FitFarmDetail(ForeverFarmWatchPayoutFrame) end
    if ForeverFarmWatchRunFrame and ForeverFarmWatchRunFrame:IsShown() then ns.FitFarmDetail(ForeverFarmWatchRunFrame) end
end

local function stopMoving(self)
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    local cx, cy = UIParent:GetCenter()
    if x and y and cx and cy then
        local scale = self:GetScale()
        settings().workspacePosition = { x = x * scale - cx, y = y * scale - cy }
        position()
    end
end

local function updateHeader(level)
    local _, name = ns.GetBankSellerIdentity()
    level = level or (UnitLevel and UnitLevel("player"))
    if issecretvalue and issecretvalue(level) then level = nil end
    local hasLevel = type(level) == "number" and level > 0
    window.identity:SetText((name or "") .. (name and hasLevel and "   ·   " or "") .. (hasLevel and ("Level " .. level) or ""))
    local hasTSM = TSM_API and type(TSM_API.GetCustomPriceValue) == "function"
    local auctionator = Auctionator and Auctionator.API and Auctionator.API.v1
    local hasAuctionator = auctionator and type(auctionator.GetAuctionPriceByItemID) == "function"
    window.source:SetText(hasTSM and "TSM loaded" or hasAuctionator and "Auctionator loaded" or "No auction source")
    if hasTSM or hasAuctionator then window.sourceDot:SetColorTexture(0.46, 0.79, 0.55)
    else window.sourceDot:SetColorTexture(0.83, 0.66, 0.39) end
end

local function createSection(parent, section, index)
    local key, title, texture = unpack(section)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(145, 39)
    b:SetPoint("TOPLEFT", 8, -65 - (index - 1) * 46)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b.fill = block(b, "BACKGROUND", 0.15, 0.30, 0.23)
    b.fill:SetAllPoints()
    b.marker = block(b, "ARTWORK", 0.87, 0.72, 0.40)
    b.marker:SetPoint("TOPLEFT")
    b.marker:SetPoint("BOTTOMLEFT")
    b.marker:SetWidth(3)
    icon(b, texture, 22, 11, 8)
    b.title = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.title:SetPoint("LEFT", 42, 0)
    b.title:SetText(title)
    b:SetScript("OnClick", function() ns.OpenFarmWorkspace(key) end)
    nav[key] = b
end

local function createWindow()
    if window then return end
    window = CreateFrame("Frame", "ForeverFarmWatchWorkspace", UIParent, "BackdropTemplate")
    window:Hide()
    window:SetSize(WIDTH, HEIGHT)
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", stopMoving)
    window:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12, insets = { left=3, right=3, top=3, bottom=3 } })
    window:SetBackdropColor(0.046, 0.072, 0.066, 0.99)
    window:SetBackdropBorderColor(0.55, 0.50, 0.32)
    local rail = block(window, "BACKGROUND", 0.064, 0.106, 0.088)
    rail:SetPoint("TOPLEFT", 4, -51)
    rail:SetPoint("BOTTOMLEFT", 4, 4)
    rail:SetWidth(153)
    local divider = block(window, "BORDER", 0.36, 0.38, 0.27)
    divider:SetPoint("TOPLEFT", 157, -50)
    divider:SetPoint("BOTTOMLEFT", 157, 5)
    divider:SetWidth(1)
    local header = block(window, "BACKGROUND", 0.087, 0.134, 0.109)
    header:SetPoint("TOPLEFT", 4, -4)
    header:SetPoint("TOPRIGHT", -4, -4)
    header:SetHeight(46)
    local rule = block(window, "BORDER", 0.51, 0.46, 0.29)
    rule:SetPoint("TOPLEFT", 4, -50)
    rule:SetPoint("TOPRIGHT", -4, -50)
    rule:SetHeight(1)
    icon(window, "INV_Misc_Herb_07", 29, 17, 12)
    local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", window, "TOPLEFT", 58, -26)
    title:SetText("Farm Watch")
    title:SetTextColor(0.98, 0.86, 0.59)
    window.identity = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    window.identity:SetPoint("RIGHT", window, "TOPRIGHT", -52, -26)
    window.identity:SetTextColor(0.79, 0.86, 0.77)
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -7, -9)
    close:SetScript("OnClick", function() window:Hide() end)
    for index, section in ipairs(sections) do createSection(window, section, index) end
    window.sourceDot = block(window, "ARTWORK", 0.46, 0.79, 0.55)
    window.sourceDot:SetSize(6, 6)
    window.sourceDot:SetPoint("BOTTOMLEFT", 19, 25)
    window.source = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    window.source:SetPoint("LEFT", window.sourceDot, "RIGHT", 7, 0)
    window.source:SetTextColor(0.73, 0.79, 0.68)

    window.content = CreateFrame("Frame", nil, window)
    window.content:SetPoint("TOPLEFT", 164, -54)
    window.content:SetPoint("BOTTOMRIGHT", -9, 7)
    window.nav = nav
    table.insert(UISpecialFrames, window:GetName())
    window:SetScript("OnShow", function(self)
        ns.SetFarmSummaryPage(nil)
        position()
        updateHeader()
        self:RegisterEvent("PLAYER_LEVEL_UP")
        self:RegisterEvent("DISPLAY_SIZE_CHANGED")
        self:RegisterEvent("UI_SCALE_CHANGED")
    end)
    window:SetScript("OnEvent", function(_, event, value)
        if event == "PLAYER_LEVEL_UP" then updateHeader(value) else position() end
    end)
    window:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        if self:IsShown() then return end -- UIParent can temporarily hide the entire interface.
        for _, page in pairs(pages) do page:Hide() end
        hideDetails()
        ns.SetFarmSummaryPage(activePage or "home")
    end)
end

function ns.DockFarmPanel(key, panel, close)
    createWindow()
    pages[key] = panel
    panel:SetParent(window.content)
    panel:ClearAllPoints()
    panel:SetPoint("TOP", window.content, "TOP", 0, -1)
    panel:SetFrameStrata("DIALOG")
    panel:SetMovable(false)
    panel:SetClampedToScreen(false)
    panel:SetScript("OnDragStart", nil)
    panel:SetScript("OnDragStop", nil)
    panel:RegisterForDrag()
    panel:SetBackdrop(nil)
    if close then close:Hide() end
end

function ns.ActivateFarmWorkspacePage(key)
    createWindow()
    hideDetails()
    for pageKey, page in pairs(pages) do
        if pageKey ~= key and page:IsShown() then page:Hide() end
    end
    activePage = key
    for navKey, b in pairs(nav) do
        local active = navKey == key
        b.fill:SetShown(active)
        b.marker:SetShown(active)
        if active then b.title:SetTextColor(1, 0.85, 0.56)
        else b.title:SetTextColor(0.82, 0.87, 0.80) end
    end
    window:Show()
    window:Raise()
end

function ns.OpenFarmWorkspace(key)
    key = key or "home"
    if key == "home" then
        createWindow()
        if not pages.home then
            pages.home = ns.CreateFarmHome(window.content)
            pages.home:ClearAllPoints()
            pages.home:SetPoint("TOP", window.content, "TOP", 0, -8)
        end
        ns.ActivateFarmWorkspacePage(key)
        local home = pages.home
        if home:IsShown() then home:Refresh() else home:Show() end
    elseif key == "farms" then ns.OpenFarmBrowser()
    elseif key == "faire" then ns.OpenDarkmoonPrizes()
    elseif key == "next" then ns.OpenNextFarm()
    elseif key == "sells" then ns.OpenWhatSells()
    elseif key == "watch" then ns.OpenAuctionWatch()
    elseif key == "craft" then ns.OpenProfessionList()
    elseif key == "recipes" then ns.OpenFarmRecipeSources()
    elseif key == "runs" then ns.OpenRunJournal()
    elseif key == "mail" then ns.OpenFarmBankMail() end
end

function ns.HideFarmWorkspace()
    if window then window:Hide() end
end

function ns.IsFarmHomeShown()
    return pages.home and pages.home:IsVisible()
end

function ns.RefreshFarmHomePayout()
    if ns.IsFarmHomeShown() then pages.home:RefreshPayout() end
end

function ns.ToggleFarmWorkspace()
    if window and window:IsShown() then window:Hide()
    else ns.OpenFarmWorkspace(activePage or ns.GetCharacterSettings().minimizedFarmPage or "home") end
end
