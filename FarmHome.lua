local _, ns = ...

local gold, sage, ivory = {0.94, 0.80, 0.52}, {0.66, 0.80, 0.72}, {0.94, 0.94, 0.86}
local mapWidth, mapHeight = 234, 152

local function block(parent, x, y, w, h, r, g, b)
    local t = parent:CreateTexture(nil, "BACKGROUND")
    t:SetPoint("TOPLEFT", x, -y)
    t:SetSize(w, h)
    t:SetColorTexture(r, g, b, 1)
    return t
end

local function label(parent, font, x, y, w, h, color)
    local f = parent:CreateFontString(nil, "OVERLAY", font)
    f:SetPoint("TOPLEFT", x, -y)
    f:SetSize(w, h)
    f:SetJustifyH("LEFT")
    f:SetJustifyV("TOP")
    f:SetTextColor(unpack(color))
    return f
end

local function button(parent, x, y, width, value, click)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetPoint("TOPLEFT", x, -y)
    b:SetSize(width, 25)
    b:SetText(value)
    b:SetScript("OnClick", click)
    return b
end

local function icon(parent, x, y)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetPoint("TOPLEFT", x, -y)
    t:SetSize(35, 35)
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return t
end

local function setTitle(f, title, font, compact)
    if f.titleForSize == title then return end
    f.titleForSize = title
    f:SetFontObject(font)
    f:SetText(title)
    if f.IsTruncated and f:IsTruncated() then f:SetFontObject(compact) end
    f:SetTextColor(unpack(ivory))
end

local function itemIcon(id, fallback)
    local get = C_Item and C_Item.GetItemIconByID or GetItemIcon
    return id and get and get(id) or fallback
end

local function card(parent, x, y, w, h, hero)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", x, -y)
    f:SetSize(w, h)
    block(f, 0, 0, w, h, 0.26, 0.34, 0.28)
    block(f, 1, 1, w-2, h-2, hero and 0.075 or 0.058, hero and 0.135 or 0.098, hero and 0.112 or 0.087)
    return f
end

local function readMap(id)
    if not (id and C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayerTextures) then return end
    local ok, layers = pcall(C_Map.GetMapArtLayers, id)
    local layer = ok and layers and layers[1]
    if not (layer and layer.layerWidth and layer.layerHeight and layer.tileWidth and layer.tileHeight
        and layer.layerWidth > 0 and layer.layerHeight > 0 and layer.tileWidth > 0 and layer.tileHeight > 0) then return end
    local count = math.ceil(layer.layerWidth/layer.tileWidth) * math.ceil(layer.layerHeight/layer.tileHeight)
    local read, files = pcall(C_Map.GetMapArtLayerTextures, id, 1)
    if read and type(files) == "table" and #files >= count then return layer, files end
end

local function origin(middle, visible, size)
    if visible >= size then return (size-visible)/2 end
    return math.max(0, math.min(size-visible, middle-visible/2))
end

-- Crop only visible map tiles. Pins and tiles share the same zone coordinates.
local function drawMap(m, target, route)
    for _, pool in ipairs({m.tiles, m.lines, m.pins}) do
        for _, texture in ipairs(pool) do texture:Hide() end
    end
    local layer, files = readMap(route and route.mapID or target and target.mapID)
    local w, h = layer and layer.layerWidth or 1002, layer and layer.layerHeight or 668
    local stops = route and route.stops or {}
    local xMin, xMax, yMin, yMax = 1, 0, 1, 0
    for _, stop in ipairs(stops) do
        local x, y = stop.x/100, stop.y/100
        xMin, xMax = math.min(xMin, x), math.max(xMax, x)
        yMin, yMax = math.min(yMin, y), math.max(yMax, y)
    end
    if #stops == 0 then xMin, xMax, yMin, yMax = 0, 1, 0, 1 end
    local scale = math.min(mapWidth/(w*math.max(0.30,(xMax-xMin)*1.35)), mapHeight/(h*math.max(0.30,(yMax-yMin)*1.35)))
    local left = origin((xMin+xMax)*w/2, mapWidth/scale, w)
    local top = origin((yMin+yMax)*h/2, mapHeight/scale, h)
    if layer then
        local tw, th = layer.tileWidth, layer.tileHeight
        local columns, used = math.ceil(w/tw), 0
        for index, file in ipairs(files) do
            local tx, ty = ((index-1)%columns)*tw, math.floor((index-1)/columns)*th
            local x1, y1 = math.max(left, tx), math.max(top, ty)
            local x2, y2 = math.min(left+mapWidth/scale, tx+tw, w), math.min(top+mapHeight/scale, ty+th, h)
            if x2 > x1 and y2 > y1 then
                used = used+1
                local t = m.tiles[used] or m:CreateTexture(nil, "BACKGROUND", nil, 1)
                m.tiles[used] = t
                t:SetTexture(file)
                t:SetTexCoord((x1-tx)/tw, (x2-tx)/tw, (y1-ty)/th, (y2-ty)/th)
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", (x1-left)*scale, -(y1-top)*scale)
                t:SetSize((x2-x1)*scale, (y2-y1)*scale)
                t:SetVertexColor(0.80, 0.81, 0.69)
                t:Show()
            end
        end
    end
    local function point(stop)
        return (stop.x*w/100-left)*scale, -(stop.y*h/100-top)*scale
    end
    for i, stop in ipairs(stops) do
        local x, y = point(stop)
        if i < #stops or (#stops > 2 and route.loop) then
            local line = m.lines[i] or m:CreateLine(nil, "ARTWORK")
            m.lines[i] = line
            line:SetStartPoint("TOPLEFT", m, x, y)
            line:SetEndPoint("TOPLEFT", m, point(stops[i%#stops+1]))
            line:SetThickness(2)
            line:SetColorTexture(0.36, 0.91, 0.71, 1)
            line:Show()
        end
        local pin = m.pins[i] or m:CreateTexture(nil, "OVERLAY")
        m.pins[i] = pin
        pin:SetTexture("Interface\\COMMON\\Indicator-Yellow")
        local size = i == 1 and 15 or 9
        pin:SetSize(size, size)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", m, "TOPLEFT", x, y)
        pin:Show()
    end
    m.fallback:SetShown(not layer and #stops == 0)
    return layer ~= nil
end

local function rate(value)
    return ns.FormatPayoutMoney(value) .. " / hr"
end

local function evidence(row)
    if row.measured then
        local n = row.measured.runs
        return ("%d timed %s · %s"):format(n, n == 1 and "run" or "runs", row.levelMatched and "at this level" or "across levels")
    elseif row.estimate then
        return "Route model · " .. (row.paceBasis or "estimated pace")
    elseif row.eventSignal then
        return row.eventSignal.event .. " · " .. row.eventSignal.when
    end
    return "Time a run to measure this route’s yield."
end

local function drawPick(home, level)
    home.location = ns.ReadFarmLocation()
    local result = ns.GetFarmRecommendations("mine", level, "earnings", home.location)
    local row, hero = result.best, home.hero
    home.pick = row
    home.waitingForInfo = false
    for _, candidate in ipairs(result.rows) do
        if candidate.pendingItemInfo then home.waitingForInfo = true break end
    end
    local heading = level and ("Recommended for level %d"):format(level) or "Recommended farm"
    if home.location.mode ~= "all" then
        local place = home.location.mode == "area" and (home.location.area or "Current area") or (home.location.zone or "Current zone")
        heading = heading .. "  ·  " .. place
    end
    hero.heading:SetText(heading)
    setTitle(hero.title, row and row.name or (home.location.mode ~= "all" and "No matching local farm" or "Choose your first route"), "GameFontNormalHuge", "GameFontNormalLarge")
    local t = row and row.target
    local place = t and {t.zone or t.where} or {}
    local levelRange = t and ns.FarmLevelLabel(t)
    if levelRange then place[#place+1] = levelRange end
    hero.place:SetText(table.concat(place, "  ·  "))
    local amount = row and row.sortKnownPerHour
    hero.value:SetText(amount and ((row.sortPartial and "≥ " or "") .. rate(amount)) or (row and "Hourly estimate pending" or ""))
    hero.basis:SetText(row and (amount ~= nil and (row.usedCash and "Actual cash after confirmed costs" or "Expected proceeds after sale rates")
        or "Time a run to measure this farm.") or (home.location.mode ~= "all" and "Change the location filter in Farm catalog." or "Browse farms by level or profession."))
    hero.evidence:SetText(row and evidence(row) or "")
    hero.open:SetText(row and "View farm" or "Browse farms")
    local route = t and ns.GetFarmRoute(t)
    hero.run:SetText(route and "Run details" or "Compare farms")
    local painted = drawMap(hero.map, t, route)
    local n = route and #route.stops or 0
    hero.caption:SetText(n > 0 and ("%d %s  ·  %s"):format(n, n == 1 and "stop" or "stops",
        route.loop and "Loop" or (painted and "Zone map" or "Route sketch")) or (painted and "Zone map" or ""))
    hero.mapButton:SetShown(t ~= nil)
    hero.mapButton:SetEnabled(t and ns.CanShowFarmMap(t) or false)
end

local function drawRoute(home)
    local f = home.route
    local run, target = ns.GetActiveRouteRun(), ns.GetTrackedFarmTarget()
    if run and (not target or not ns.IsSameFarmRoute(run, target.itemID)) then target = run end
    home.tracked, home.activeRun = target, run
    local armed = target and ns.GetArmedRouteID() == ns.GetFarmRouteID(target)
    f.heading:SetText(run and "Recording now" or armed and "Waiting for first route kill" or "Tracked route")
    local route = target and ns.GetFarmRoute(target)
    local step = route and ns.GetFarmRouteStep(target)
    f.icon:SetTexture(itemIcon(target and target.itemID, "Interface\\Icons\\INV_Misc_Map_01"))
    setTitle(f.title, run and run.name or target and (target.yieldModel or target).name or "No tracked route", "GameFontHighlightLarge", "GameFontHighlight")
    f.place:SetText(target and target.zone or "")
    f.info:SetText(run and ("%s  ·  %d kills  ·  %d items"):format(ns.FormatRunTime(run.elapsed), run.allKills, run.totalUnits)
        or (step and ("Stop %d of %d"):format(step, #route.stops) or target and target.event or "Choose a farm and select Track to follow its route."))
    local stop = step and route.stops[step]
    f.detail:SetText(stop and ("%s  ·  %.1f, %.1f"):format(stop.label, stop.x, stop.y) or "")
    f.open:SetText(run and "View live run" or route and "Run details" or target and "View farm" or "Browse farms")
    f.mapButton:SetShown(target ~= nil)
    f.mapButton:SetEnabled(target and ns.CanShowFarmMap(target) or false)
end

local function drawLast(home)
    local f = home.last
    local history = ns.GetRouteRunHistory()
    local latest = history[1]
    home.latest = latest
    setTitle(f.title, latest and latest.name or "No finished runs", "GameFontHighlightLarge", "GameFontHighlight")
    f.icon:SetTexture(itemIcon(latest and latest.itemID, "Interface\\Icons\\INV_Misc_Book_09"))
    f.place:SetText(latest and (date("%b %d  %H:%M", latest.finishedAt) .. "  ·  " .. ns.FormatRunTime(latest.elapsed)) or "")
    f.open:SetText(latest and "View payout" or "Run journal")
    if not latest then
        f.info:SetText("Finish a timed run to compare its sales with the opening estimate.")
        f.detail:SetText("")
        return
    end
    local s = ns.GetFarmRunSettlements({reports=history}).byRunID[latest.runID]
    local cash, status = ns.FarmPayoutRate(s, latest.elapsed)
    f.info:SetText(cash and (status .. "  ·  " .. rate(cash)) or status)
    local e = latest.openingSales
    if e and e.knownPerHour ~= nil then
        f.detail:SetText("Opening expected  " .. (e.partial and "≥ " or "") .. rate(e.perHour or e.knownPerHour))
    elseif latest.estimatedPerHour ~= nil then
        f.detail:SetText("Opening gross  " .. rate(latest.estimatedPerHour))
    else
        f.detail:SetText("Opening estimate unavailable")
    end
end

local function summary(parent, x, click)
    local f = card(parent, x, 244, 321, 222)
    f.heading = label(f, "GameFontNormal", 16, 16, 290, 20, gold)
    f.icon = icon(f, 16, 48)
    f.title = label(f, "GameFontHighlightLarge", 63, 44, 245, 40, ivory)
    f.place = label(f, "GameFontHighlightSmall", 16, 91, 289, 19, sage)
    f.info = label(f, "GameFontHighlight", 16, 116, 288, 32, ivory)
    f.detail = label(f, "GameFontHighlightSmall", 16, 151, 290, 28, sage)
    f.open = button(f, 14, 182, 127, "", click)
    return f
end

function ns.CreateFarmHome(parent)
    local home = CreateFrame("Frame", nil, parent)
    home:Hide()
    home:SetPoint("TOPLEFT")
    home:SetSize(670, 499)
    local hero = card(home, 8, 8, 654, 221, true)
    home.hero = hero
    hero.heading = label(hero, "GameFontNormal", 18, 15, 375, 19, gold)
    hero.title = label(hero, "GameFontNormalHuge", 17, 37, 378, 50, ivory)
    hero.place = label(hero, "GameFontHighlight", 18, 91, 375, 20, sage)
    hero.value = label(hero, "GameFontNormalLarge", 17, 116, 384, 25, gold)
    hero.basis = label(hero, "GameFontHighlightSmall", 18, 142, 376, 16, ivory)
    hero.evidence = label(hero, "GameFontHighlightSmall", 18, 161, 377, 20, sage)
    hero.open = button(hero, 15, 184, 111, "View farm", function()
        local r = home.pick
        if r then ns.OpenFarmWatchItem(r.itemID, r.target.yieldModel or r.target.yieldFarm)
        else ns.OpenFarmWorkspace("farms") end
    end)
    hero.run = button(hero, 132, 184, 124, "Route run", function()
        local r = home.pick
        if r and ns.GetFarmRoute(r.target) then ns.OpenRouteRun(r.target, r.paceSample and r.pace or nil)
        else ns.OpenFarmWorkspace("next") end
    end)
    local m = CreateFrame("Frame", nil, hero)
    hero.map = m
    m:SetPoint("TOPLEFT", 406, -12)
    m:SetSize(mapWidth, mapHeight)
    m.tiles, m.lines, m.pins = {}, {}, {}
    block(m, 0, 0, mapWidth, mapHeight, 0.115, 0.165, 0.13)
    m.fallback = icon(m, math.floor((mapWidth-35)/2), math.floor((mapHeight-35)/2))
    m.fallback:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
    hero.caption = label(hero, "GameFontHighlightSmall", 406, 171, 234, 18, sage)
    local function openMap(target)
        if target and ns.CanShowFarmMap(target) then ns.ShowFarmMap(target) end
    end
    hero.mapButton = button(hero, 404, 185, 107, "Open map", function() openMap(home.pick and home.pick.target) end)

    home.route = summary(home, 8, function()
        local target = home.tracked
        if home.activeRun or ns.GetFarmRoute(target) then ns.OpenRouteRun(target)
        elseif target then ns.OpenFarmWatchItem(target.itemID, target.yieldModel or target.yieldFarm)
        else ns.OpenFarmWorkspace("farms") end
    end)
    home.route.mapButton = button(home.route, 149, 182, 101, "Open map", function() openMap(home.tracked) end)
    home.last = summary(home, 341, function()
        if home.latest then ns.OpenRunPayouts(home.latest) else ns.OpenFarmWorkspace("runs") end
    end)
    home.last.heading:SetText("Latest run")
    local pinned = button(home, 8, 472, 112, "View craft pin", function() ns.OpenNextCraft(true) end)
    local pinName = label(home, "GameFontHighlight", 129, 478, 519, 19, ivory)
    local function drawPin()
        local pin = ns.GetCharacterSettings().craftPin
        pinned:SetShown(pin ~= nil)
        pinName:SetText(pin and pin.name or "")
    end
    function home:RefreshPayout()
        if self:IsVisible() then
            drawPick(self, self.level)
            drawLast(self)
        end
    end
    function home:Refresh()
        if not self:IsVisible() then return end
        self.level, self.revision = UnitLevel("player"), ns.GetRouteHistoryRevision()
        drawPick(self, self.level)
        drawRoute(self)
        drawLast(self)
        drawPin()
    end
    home:SetScript("OnShow", function(self)
        ns.RegisterFarmLocationEvents(self)
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        self:Refresh()
    end)
    home:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        self.itemsReady = nil
    end)
    home:SetScript("OnEvent", function(self, event, _, success)
        if ns.IsFarmLocationEvent(event) then
            if ns.FarmLocationChanged(self.location, ns.ReadFarmLocation()) then drawPick(self, self.level) end
        elseif success and self.waitingForInfo then self.itemsReady = true end
    end)
    home:SetScript("OnUpdate", function(self, elapsed)
        -- Only the active session clock, stop and combat-safe map controls need
        -- frequent updates. Reprice recommendations when the underlying run changes.
        self.tick = (self.tick or 0) + elapsed
        if self.tick < 1 then return end
        self.tick = 0
        drawPin()
        if self.level ~= UnitLevel("player") or self.revision ~= ns.GetRouteHistoryRevision() then self:Refresh()
        elseif self.itemsReady then
            self.itemsReady = nil
            drawPick(self, self.level)
            drawRoute(self)
        else
            drawRoute(self)
            self.hero.mapButton:SetEnabled(self.pick and ns.CanShowFarmMap(self.pick.target) or false)
        end
    end)
    return home
end
