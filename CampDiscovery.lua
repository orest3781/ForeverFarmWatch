local _, ns = ...

local REQUIRED_KILLS, CONFIRM_SECONDS, IDLE_SECONDS = 3, 120, 180
local RADIUS = 5 -- percentage points on the zone map
local camp, ticker

local function public(value)
    if not (issecretvalue and issecretvalue(value)) then return value end
end

local function mapCoordinates(mapID)
    local point = public(C_Map.GetPlayerMapPosition(mapID, "player"))
    if point then return point:GetXY() end
end

local function position()
    local loc = ns.ReadFarmLocation("area")
    if not loc.zone then return end
    if loc.mapID and C_Map and C_Map.GetPlayerMapPosition then
        local ok, x, y = pcall(mapCoordinates, loc.mapID)
        x, y = public(x), public(y)
        if ok and type(x) == "number" and type(y) == "number" and x > 0 and x < 1 and y > 0 and y < 1 then
            loc.x, loc.y = x * 100, y * 100
        end
    end
    return loc
end

-- Zero is a valid distance. Without coordinates, require a named subzone.
local function distance(a, b)
    if a.zone ~= b.zone or (a.mapID and b.mapID and a.mapID ~= b.mapID) then return end
    if a.x and b.x then
        local d = (a.x - b.x)^2 + (a.y - b.y)^2
        if d <= RADIUS^2 then return d end
    elseif a.area and a.area == b.area then
        return RADIUS^2
    end
end

function ns.ResetCampDetection()
    camp = nil
    if ticker then ticker:Cancel() ticker = nil end
end

function ns.CampIdleEndTick()
    if camp and camp.recording and GetTime() - camp.lastTick >= IDLE_SECONDS then return camp.lastTick end
end

local function close()
    if camp.recording then
        local report = ns.StopRouteRun(camp.lastTick)
        if report then print("Farm Watch: Saved " .. report.name .. " in My runs.") end
    else
        ns.ResetCampDetection()
    end
end

local function check(loc)
    if not camp then return end
    local moved = loc and (loc.zone ~= camp.location.zone or
        (loc.mapID and camp.location.mapID and loc.mapID ~= camp.location.mapID) or
        ((loc.x or loc.area) and not distance(camp.location, loc)))
    if ns.CampIdleEndTick() or (not camp.recording and GetTime() - camp.firstTick > CONFIRM_SECONDS)
        or moved then close() end
end

local function victimName(npcID, guid)
    for _, unit in ipairs({"target", "mouseover", "pettarget"}) do
        if UnitName and public(UnitGUID(unit)) == guid then
            local name = public(UnitName(unit))
            if name and name ~= "" then return name end
        end
    end
    return ns.GetFarmCreatureName(npcID)
end

local function newCamp(loc, npcID, guid)
    local tick = GetTime()
    camp = { location = loc, npcID = npcID, name = victimName(npcID, guid), kills = 0, coin = 0, loot = {},
        firstTick = tick, lastTick = tick, startedAt = GetServerTime and GetServerTime() or time(),
        level = public(UnitLevel("player")), stock = ns.GetFarmCarriedStock and ns.GetFarmCarriedStock() }
    if not ticker then ticker = C_Timer.NewTicker(5, function() check(position()) end) end
end

-- RunEvents has already checked ownership, chat format and duplicate event IDs.
-- A confirmed camp uses the same recorder and settlement path as a planned run.
function ns.ObserveCampEvent(kind, id, count, link)
    if not camp and kind ~= "kill" then return end
    local loc = position()
    check(loc)
    if not loc or not (loc.x or loc.area) then return end
    if camp and camp.recording then
        camp.lastTick = GetTime()
        if kind == "kill" then ns.RecordRouteKill(id)
        elseif kind == "loot" then ns.RecordRouteLoot(id, count, link)
        else ns.RecordRouteCoin(id) end
        return
    end
    if kind == "kill" then
        local guid = count
        if not camp or camp.npcID ~= id then newCamp(loc, id, guid) end
        camp.name = camp.name or victimName(id, guid)
        camp.kills, camp.lastTick = camp.kills + 1, GetTime()
        if camp.kills == REQUIRED_KILLS then
            camp.recording = true
            if ns.StartDiscoveredCamp(camp, distance) then
                camp.loot, camp.stock = nil, nil
                print(("Farm Watch: Recording %s from your first kill. Open Farm Watch for the live run."):format(
                    ns.GetActiveRouteRun().name))
            else ns.ResetCampDetection() end
        end
    elseif camp then
        if kind == "loot" then
            camp.loot[#camp.loot + 1] = {id=id, count=count, link=link, at=GetServerTime and GetServerTime() or time()}
        else camp.coin = camp.coin + id end
    end
end
