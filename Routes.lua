local _, ns = ...
ns.routes = {}

function ns.GetFarmRouteID(target)
    if type(target) == "table" and target.routeID then return target.routeID end
    local itemID = type(target) == "table" and target.itemID or target
    local route = ns.routes[itemID]
    return route and route.id or ("legacy:" .. tostring(itemID))
end

function ns.GetCharacterSettings()
    if type(ForeverFarmWatchCharDB) ~= "table" then ForeverFarmWatchCharDB = {} end
    return ForeverFarmWatchCharDB
end

function ns.GetFarmRoute(target)
    local route = target and ns.routes[target.itemID]
    if route and route.mapID == target.mapID and #route.stops > 0 then return route end
end

function ns.GetFarmTargetNPCIDs(farm)
    if not farm then return end
    local route = ns.GetFarmRoute(farm)
    return (farm.yieldModel or farm).npcIDs or farm.npcIDs or (route and route.npcIDs)
end

function ns.GetFarmRouteStep(target)
    local route = ns.GetFarmRoute(target)
    if not route then return end
    local steps = ns.GetCharacterSettings().routeSteps
    if type(steps) == "table" then
        local index = steps[route.id]
        if route.stops[index] then return index end
        -- Older saves indexed the waypoint by the tracked drop.
        index = steps[target.itemID]
        if route.stops[index] then
            steps[route.id] = index
            return index
        end
    end
    return 1
end

function ns.SetFarmRouteStep(target, index)
    local route = ns.GetFarmRoute(target)
    if not route or not route.stops[index] or ns.GetFarmRouteStep(target) == index then return end
    local db = ns.GetCharacterSettings()
    if type(db.routeSteps) ~= "table" then db.routeSteps = {} end
    db.routeSteps[route.id] = index
    if ns.OnFarmRouteStepChanged then ns.OnFarmRouteStepChanged(target) end
    if ns.RefreshFarmMapRoute then ns.RefreshFarmMapRoute() end
end

function ns.AdjacentFarmRouteStep(target, offset)
    local route = ns.GetFarmRoute(target)
    if not route or #route.stops < 2 then return end
    local index = ns.GetFarmRouteStep(target) + offset
    if route.loop then return (index - 1) % #route.stops + 1 end
    if route.stops[index] then return index end
end

function ns.ShowFarmRouteTooltip(owner, target)
    local route = ns.GetFarmRoute(target)
    if not route then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText(route.name)
    GameTooltip:AddLine(target.zone, 0.76, 0.82, 0.78)
    local current = ns.GetFarmRouteStep(target)
    for i, stop in ipairs(route.stops) do
        local line = ("%d. %s  ·  %.1f, %.1f"):format(i, stop.label, stop.x, stop.y)
        if i == current then
            GameTooltip:AddLine(line, 1, 0.83, 0.48, true)
        else
            GameTooltip:AddLine(line, 0.86, 0.89, 0.87, true)
        end
    end
    if route.loop then GameTooltip:AddLine("After the last stop, return to stop 1.", 0.7, 0.81, 0.76) end
    GameTooltip:Show()
end
