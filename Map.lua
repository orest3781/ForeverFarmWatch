local _, ns = ...
local driver, layer, target, route, preview
local pins, lines = {}, {}
local hovered, pressed
local canvas, width, height, scale, level, selected
local ready, wasOpen, waiting = false, false, 0

local function hideArt()
    if hovered and GameTooltip and GameTooltip:IsOwned(hovered) then GameTooltip:Hide() end
    hovered, pressed, canvas, selected = nil, nil, nil, nil
    if layer and layer:IsShown() then layer:Hide() end
end

local function clear()
    hideArt()
    target, route, preview, ready, wasOpen, waiting = nil, nil, nil, false, false, 0
    if driver then
        driver:Hide()
        driver:UnregisterAllEvents()
    end
end

local function mapIDFor(targetFarm, farmRoute)
    if type(targetFarm) ~= "table" then return end
    return farmRoute and farmRoute.mapID or targetFarm.mapID
end

local function canOpen(id)
    if type(id) ~= "number" or id < 1 or id % 1 ~= 0 then return false end
    if not (C_Map and C_Map.OpenWorldMap) then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    return not C_Map.GetMapInfo or C_Map.GetMapInfo(id) ~= nil
end

function ns.CanShowFarmMap(targetFarm)
    local farmRoute = type(targetFarm) == "table" and ns.GetFarmRoute and ns.GetFarmRoute(targetFarm)
    return canOpen(mapIDFor(targetFarm, farmRoute))
end

local function enterPin(pin)
    hovered = pin
    if not GameTooltip or not route then return end
    local stop = route.stops[pin.index]
    if not stop then return end
    GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
    GameTooltip:SetText(route.location and stop.label or pin.index .. ". " .. stop.label, 1, 0.84, 0.45)
    GameTooltip:AddLine(string.format("%.1f, %.1f", stop.x, stop.y), 1, 1, 1)
    if not route.location then
        local current = ns.GetFarmRouteStep(target) == pin.index
        GameTooltip:AddLine(current and "Current route stop" or "Click to use this stop.", 0.82, 0.86, 0.78)
    end
    GameTooltip:Show()
end

local function leavePin(pin)
    if hovered == pin then hovered = nil end
    if GameTooltip and GameTooltip:IsOwned(pin) then GameTooltip:Hide() end
end

local function newPin(index)
    -- A scaled marker sits on an unscaled anchor so zoom never moves its centre.
    local anchor = CreateFrame("Frame")
    anchor:SetParent(layer)
    anchor:SetSize(1, 1)
    local pin = CreateFrame("Frame")
    pin:SetParent(anchor)
    pin:SetPoint("CENTER", anchor, "CENTER")
    pin:SetSize(22, 22)
    pin:EnableMouse(true)
    pin.index, pin.anchor = index, anchor
    pin.edge = pin:CreateTexture(nil, "BACKGROUND")
    pin.edge:SetAllPoints()
    pin.fill = pin:CreateTexture(nil, "BORDER")
    pin.fill:SetPoint("TOPLEFT", 2, -2)
    pin.fill:SetPoint("BOTTOMRIGHT", -2, 2)
    local label = pin:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("CENTER")
    label:SetTextColor(1, 1, 1)
    pin.label = label
    pin:SetScript("OnEnter", enterPin)
    pin:SetScript("OnLeave", leavePin)
    pins[index] = pin
    return pin
end

-- Lay out labels in screen units. Close stops separate as a group; each keeps a
-- leader back to its actual position. Zooming in restores an undisplaced label.
local gap = 24
local directions = {{1, 0}, {-1, 0}, {0, -1}, {0, 1}, {1, -1}, {-1, -1}, {1, 1}, {-1, 1}}
local function labelPosition(stops, index, w, h)
    local stop = stops[index]
    local x, y = w * stop.x / 100, h * stop.y / 100
    local dx, dy, neighbors = 0, 0, 0
    for i, other in ipairs(stops) do
        local across, down = w * (stop.x - other.x) / 100, h * (stop.y - other.y) / 100
        if i ~= index and math.abs(across) < gap and math.abs(down) < gap then
            dx, dy, neighbors = dx + across, dy + down, neighbors + 1
        end
    end
    local aimX, aimY = x, y
    if neighbors > 0 then
        local distance = math.max(math.abs(dx), math.abs(dy))
        if distance < 0.001 then dx, dy, distance = index % 2 == 1 and -1 or 1, 0, 1 end
        aimX, aimY = x + 18 * dx / distance, y + 18 * dy / distance
    end
    for candidate = 0, #directions * index do
        local dir = directions[(candidate - 1) % #directions + 1]
        local offset = math.ceil(candidate / #directions) * gap
        local px = math.max(11, math.min(w - 11, aimX + dir[1] * offset))
        local py = math.max(11, math.min(h - 11, aimY + dir[2] * offset))
        local free = true
        for i = 1, index - 1 do
            if math.abs(px - pins[i].px) < gap and math.abs(py - pins[i].py) < gap then
                free = false
                break
            end
        end
        if free then return px, py end
    end
    return aimX, aimY
end

local function draw(mapCanvas, w, h, zoom, frameLevel, step)
    if not layer then
        -- Forever's gamepad inspects Blizzard's pin and data provider registries.
        -- Own the graphics and their input without registering gamepad map controls.
        layer = CreateFrame("Frame")
        layer:EnableMouse(false)
    end
    if layer:GetParent() ~= mapCanvas then
        layer:SetParent(mapCanvas)
        layer:ClearAllPoints()
        layer:SetAllPoints(mapCanvas)
    end
    if layer:GetFrameLevel() ~= frameLevel then layer:SetFrameLevel(frameLevel) end
    local stops = route.stops
    for index, stop in ipairs(stops) do
        local pin = pins[index] or newPin(index)
        pin.label:SetText(route.location and "•" or tostring(index))
        pin.px, pin.py = labelPosition(stops, index, w * zoom, h * zoom)
        local ax, ay = stop.x * w / 100, stop.y * h / 100
        local px, py = pin.px / zoom, pin.py / zoom
        pin.anchor:ClearAllPoints()
        pin.anchor:SetPoint("CENTER", layer, "TOPLEFT", px, -py)
        pin:SetScale(1 / zoom)
        pin:SetFrameLevel(frameLevel + (index == step and 3 or 2))
        if index == step then
            pin.edge:SetColorTexture(1, 0.86, 0.45)
            pin.fill:SetColorTexture(0.45, 0.24, 0.03)
        else
            pin.edge:SetColorTexture(0.42, 0.84, 0.79)
            pin.fill:SetColorTexture(0.04, 0.18, 0.18)
        end
        if math.abs(px - ax) + math.abs(py - ay) > 0.01 then
            if not pin.leader then pin.leader = layer:CreateLine(nil, "OVERLAY") end
            pin.leader:SetColorTexture(1, 0.85, 0.52, 1)
            pin.leader:SetThickness(1.5 / zoom)
            pin.leader:SetStartPoint("TOPLEFT", layer, ax, -ay)
            pin.leader:SetEndPoint("TOPLEFT", layer, px, -py)
            pin.leader:Show()
        elseif pin.leader then
            pin.leader:Hide()
        end
        pin.anchor:Show()
    end
    for index = #stops + 1, #pins do
        pins[index].anchor:Hide()
        if pins[index].leader then pins[index].leader:Hide() end
    end
    local segments = math.max(0, #stops - 1)
    if route.loop and #stops > 2 then segments = segments + 1 end
    for index = 1, segments do
        local line = lines[index]
        if not line then
            line = layer:CreateLine(nil, "ARTWORK")
            line:SetColorTexture(0.46, 0.91, 0.82, 0.85)
            lines[index] = line
        end
        local a, b = stops[index], stops[index % #stops + 1]
        line:SetStartPoint("TOPLEFT", layer, a.x * w / 100, -a.y * h / 100)
        line:SetEndPoint("TOPLEFT", layer, b.x * w / 100, -b.y * h / 100)
        line:SetThickness(2 / zoom)
        line:Show()
    end
    for index = segments + 1, #lines do lines[index]:Hide() end
    layer:Show()
end

local function update(_, elapsed)
    if not route then return end
    if InCombatLockdown and InCombatLockdown() then clear() return end
    local map = WorldMapFrame
    local open = map and map:IsShown()
    if wasOpen and not open then clear() return end
    wasOpen = open
    local mapCanvas = open and map.GetCanvas and map.GetMapID
        and map:GetMapID() == mapIDFor(target, route) and map:GetCanvas()
    local w, h
    if mapCanvas then w, h = mapCanvas:GetSize() end
    if not w or not h or w <= 0 or h <= 0 then
        -- The first open can load Blizzard_WorldMap and lay out the canvas next frame.
        if canvas then hideArt() end
        if preview then
            waiting = waiting + elapsed
            if ready or waiting > 2 then
                clear()
                ns.RefreshFarmMapRoute()
            end
        end
        return
    end
    local zoom = map.GetCanvasScale and map:GetCanvasScale() or mapCanvas:GetScale()
    if not zoom or zoom <= 0 then return end
    local manager = map.GetPinFrameLevelsManager and map:GetPinFrameLevelsManager()
    local frameLevel = manager and manager:GetValidFrameLevel("PIN_FRAME_LEVEL_AREA_POI")
        or mapCanvas:GetFrameLevel() + 25
    -- OpenMap paints its stitched map on the native canvas above normal art levels.
    if OpenMapAPI and OpenMapAPI.ArtTopLevel and OpenMapAPI.IsStitched and OpenMapAPI.IsStitched() then
        frameLevel = math.max(frameLevel, (OpenMapAPI.ArtTopLevel() or 0) + 2)
    end
    local step = ns.GetFarmRouteStep and ns.GetFarmRouteStep(target) or 1
    if mapCanvas ~= canvas or w ~= width or h ~= height or zoom ~= scale or frameLevel ~= level or step ~= selected then
        draw(mapCanvas, w, h, zoom, frameLevel, step)
        canvas, width, height, scale, level, selected = mapCanvas, w, h, zoom, frameLevel, step
    end
    ready = true
end

local function mouseEvent(_, event, button)
    if (issecretvalue and issecretvalue(button)) or button ~= "LeftButton" then return end
    if event == "GLOBAL_MOUSE_DOWN" then
        pressed = hovered and hovered:IsVisible() and hovered:IsMouseOver() and hovered or nil
    else
        local pin = pressed
        pressed = nil
        if pin and pin == hovered and pin:IsVisible() and pin:IsMouseOver() and route and not route.location and ns.SetFarmRouteStep then
            ns.SetFarmRouteStep(target, pin.index)
            if hovered == pin and route and target then enterPin(pin) end
        end
    end
end

local function useRoute(farm, farmRoute)
    if not driver then
        driver = CreateFrame("Frame")
        driver:SetScript("OnUpdate", update)
        driver:SetScript("OnEvent", mouseEvent)
    end
    if route ~= farmRoute or not target or target.itemID ~= farm.itemID then hideArt() end
    target, route = farm, farmRoute
    if not driver:IsEventRegistered("GLOBAL_MOUSE_DOWN") then
        driver:RegisterEvent("GLOBAL_MOUSE_DOWN")
        driver:RegisterEvent("GLOBAL_MOUSE_UP")
    end
    driver:Show()
    update(nil, 0)
end

function ns.RefreshFarmMapRoute()
    if preview then update(nil, 0) return end
    if not WorldMapFrame or not WorldMapFrame:IsShown() then return end
    local tracked = ns.GetTrackedFarmTarget and ns.GetTrackedFarmTarget()
    local trackedRoute = tracked and ns.GetFarmRoute and ns.GetFarmRoute(tracked)
    if trackedRoute and trackedRoute.stops and #trackedRoute.stops > 0 then
        useRoute(tracked, trackedRoute)
    else
        clear()
    end
end

function ns.ShowFarmMap(targetFarm)
    local farmRoute = type(targetFarm) == "table" and ns.GetFarmRoute and ns.GetFarmRoute(targetFarm)
    local id = mapIDFor(targetFarm, farmRoute)
    if not canOpen(id) then return false end
    local opened, result = pcall(C_Map.OpenWorldMap, id)
    if not opened or result == false then return false end
    if ns.HideFarmWorkspace then ns.HideFarmWorkspace() end
    clear()
    if not farmRoute then
        local stops = {}
        if targetFarm.x and targetFarm.y then
            stops[1] = {x=targetFarm.x, y=targetFarm.y, label=targetFarm.name or targetFarm.zone}
        end
        farmRoute = {mapID=id, stops=stops, location=true}
    end
    preview = true
    useRoute(targetFarm, farmRoute)
    return true
end

-- Only wake on the map's first visible update. Panel-manager callbacks run after
-- the gamepad finishes closing a panel, outside its protected hide sequence.
local watcher = CreateFrame("Frame")
local function panelHidden(_, frame)
    if frame == WorldMapFrame then clear() end
end
local function onOpen()
    watcher:SetScript("OnUpdate", nil)
    ns.RefreshFarmMapRoute()
end
local function attach()
    if not WorldMapFrame then return end
    watcher:UnregisterAllEvents()
    watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
    watcher:SetScript("OnEvent", ns.RefreshFarmMapRoute)
    watcher:SetParent(WorldMapFrame)
    watcher:SetScript("OnShow", function() watcher:SetScript("OnUpdate", onOpen) end)
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("UIParentPanelManager.HideUIPanel", panelHidden, watcher)
        EventRegistry:RegisterCallback("UIParentPanelManager.ForcePanelHide", panelHidden, watcher)
    end
    if WorldMapFrame:IsShown() then ns.RefreshFarmMapRoute() end
end
watcher:RegisterEvent("ADDON_LOADED")
watcher:SetScript("OnEvent", function(_, _, addon)
    if addon == "Blizzard_WorldMap" then attach() end
end)
attach()
