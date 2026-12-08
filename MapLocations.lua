local _, ns = ...

-- Keep a known zone even when the source has no usable coordinates.
function ns.FarmMapLocation(name, id, x, y, zone)
    local ids = OneForAll and OneForAll.MAP_IDS
    if type(id) ~= "number" or id < 1 or id % 1 ~= 0 then id = ids and ids[zone] end
    if type(id) ~= "number" or id < 1 or id % 1 ~= 0 then return end
    local loc = {name=name, mapID=id, zone=zone}
    if type(x) == "number" and x > 0 and x < 100 and type(y) == "number" and y > 0 and y < 100 then
        loc.x, loc.y = x, y
    end
    return loc
end

function ns.FarmRunMapLocation(run, farm)
    if not run then return farm end
    if run.startMode == "camp" then return ns.FarmMapLocation(run.name, run.mapID, run.x, run.y, run.zone) end
    local route = ns.routes[run.itemID]
    local savedMap = run.mapID or (farm and farm.zone == run.zone and farm.mapID)
    local zone = ns.FarmMapLocation(run.zone, savedMap, nil, nil, run.zone)
    if route and (not zone or zone.mapID == route.mapID) and
        (run.routeID == route.id or not run.routeID and farm and farm.zone == run.zone) then
        return {itemID=run.itemID, mapID=route.mapID, name=run.name, zone=run.zone}
    end
    return zone
end

-- Include secondary drops as well as the item each catalog farm is named for.
local dropMaps
function ns.FarmDropMapLocation(itemID)
    if not itemID then return end
    if not dropMaps then
        dropMaps = {}
        for _, farm in ipairs(ns.GetFarmCatalog()) do
            if farm.mapID then
                for _, drop in ipairs((farm.yieldModel or farm).loot or {}) do
                    dropMaps[drop.itemID] = dropMaps[drop.itemID] or farm
                end
                if not farm.yieldFarm then dropMaps[farm.itemID] = farm end
            end
        end
    end
    return dropMaps[itemID]
end

function ns.CreateFarmMapButton(parent, x, y, width, afterOpen)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetPoint("TOPLEFT", x, -y)
    b:SetSize(width, 23)
    local function update(self)
        self:SetEnabled(self.destination ~= nil and ns.CanShowFarmMap(self.destination))
    end
    function b:SetDestination(loc, caption)
        self.destination = loc and loc.mapID and loc or nil
        self:SetShown(self.destination ~= nil)
        if self.destination then
            self:SetText(caption or (loc.entrance and "Entrance" or loc.x and "Map" or loc.itemID and ns.GetFarmRoute(loc) and "Route map" or "Zone map"))
            update(self)
        end
    end
    b:SetScript("OnShow", function(self)
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        update(self)
    end)
    local function hideTooltip(self)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    b:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        hideTooltip(self)
    end)
    b:SetScript("OnEvent", update)
    b:SetScript("OnClick", function(self)
        if self.destination and ns.ShowFarmMap(self.destination) and afterOpen then afterOpen() end
    end)
    b:SetScript("OnEnter", function(self)
        local loc = self.destination
        if not loc then return end
        local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(loc.mapID)
        local zone = loc.zone or (info and info.name)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(loc.name or zone or "World map")
        if loc.x then
            GameTooltip:AddLine(("%s  %.1f, %.1f"):format(zone or "",loc.x,loc.y))
        elseif loc.itemID and ns.GetFarmRoute(loc) then
            GameTooltip:AddLine(zone or "Open the route and its stops.")
        else
            GameTooltip:AddLine("Open the zone map. Exact position unknown.")
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave",hideTooltip)
    b:Hide()
    return b
end
