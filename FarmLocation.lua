local _, ns = ...
-- Route areas are keyed by English name for legacy clients. Numeric values are
-- WoW AreaTable IDs (also listed in Questie's lookupZones), localized by the client.
-- A name-only tag is used for Forever areas without a verified ID.
local captions = {all = "All zones", zone = "Current zone", area = "Current area"}
local nextMode = {all = "zone", zone = "area", area = "all"}
local events = {ZONE_CHANGED = true, ZONE_CHANGED_INDOORS = true, ZONE_CHANGED_NEW_AREA = true, PLAYER_ENTERING_WORLD = true}

local function read(fn, ...)
    if not fn then return end
    local ok, value = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end

local function place(value)
    if type(value) == "string" and value:find("%S") then return value end
end

function ns.GetFarmLocationMode()
    local mode = ns.GetCharacterSettings().farmLocationMode
    return captions[mode] and mode or "all"
end

function ns.ReadFarmLocation(mode)
    local loc = {mode = mode or ns.GetFarmLocationMode()}
    if loc.mode == "all" then return loc end
    loc.zone = place(read(GetRealZoneText)) or place(read(GetZoneText))
    local id = read(C_Map and C_Map.GetBestMapForUnit, "player")
    local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    local microType = Enum and Enum.UIMapType and Enum.UIMapType.Micro or 5
    local seen = {}
    while type(id) == "number" and id > 0 and not seen[id] do
        seen[id] = true
        local info = read(C_Map and C_Map.GetMapInfo, id)
        if not info or info.mapType ~= microType then
            if not info or not info.mapType or info.mapType >= zoneType then
                loc.mapID = id
                loc.zone = loc.zone or (info and place(info.name))
            end
            break
        end
        id = info.parentMapID
    end
    if loc.mode == "area" then
        local area = place(read(GetSubZoneText))
        if area and area ~= loc.zone then loc.area = area end
    end
    return loc
end

function ns.MatchesFarmLocation(target, loc)
    if loc.mode == "all" then return true end
    if loc.mapID and target.mapID then
        if loc.mapID ~= target.mapID then return false end
    elseif not loc.zone or target.zone ~= loc.zone then
        local info = target.mapID and loc.zone and read(C_Map and C_Map.GetMapInfo, target.mapID)
        if not info or info.name ~= loc.zone then return false end
    end
    if loc.mode == "zone" then return true end
    if not loc.area then return false end
    local route = ns.GetFarmRoute(target)
    if not route or not route.areas then return false end
    for name, areaID in pairs(route.areas) do
        if loc.area == name then return true end
        if type(areaID) == "number" and loc.area == read(C_Map and C_Map.GetAreaInfo, areaID) then return true end
    end
    return false
end

function ns.FarmLocationEmpty(loc)
    if loc.mode == "zone" then
        if not loc.zone and not loc.mapID then return "Waiting for your zone. Choose All zones to browse anywhere." end
        return ("No matching farms in %s with these filters. Choose All zones to browse anywhere."):format(loc.zone or "this zone")
    elseif loc.mode == "area" then
        if not loc.area then return "WoW has no named area here. Choose Current zone to see farms across the zone." end
        return ("No routes match your filters in %s. Choose Current zone to see farms across the zone."):format(loc.area)
    end
end

function ns.RegisterFarmLocationEvents(frame)
    for event in pairs(events) do frame:RegisterEvent(event) end
end

function ns.IsFarmLocationEvent(event) return events[event] end

function ns.FarmLocationChanged(previous, current)
    return not previous or current.mode ~= previous.mode or current.mapID ~= previous.mapID
        or current.zone ~= previous.zone or current.area ~= previous.area
end

function ns.CreateFarmLocationButton(parent, width, onChange)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 23)
    function button:ShowLocation(loc, temporary)
        self.location, self.temporary = loc, temporary
        self:SetText(temporary and "All zones (view)" or captions[loc.mode])
    end
    local function tooltip(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Filter farms by location")
        local loc = self.location
        if loc and loc.mode ~= "all" then
            GameTooltip:AddLine(loc.area or loc.zone or "Location unavailable", 1, 1, 1)
        end
        local hint = self.temporary and "Click to return to your saved location filter."
            or ("Click for %s."):format(captions[nextMode[ns.GetFarmLocationMode()]])
        GameTooltip:AddLine(hint, 0.87, 0.91, 0.88, true)
        GameTooltip:AddLine("Current area shows routes tagged for your named subzone.", 0.87, 0.91, 0.88, true)
        GameTooltip:Show()
    end
    button:SetScript("OnEnter", tooltip)
    button:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    button:SetScript("OnClick", function(self)
        if not self.temporary then ns.GetCharacterSettings().farmLocationMode = nextMode[ns.GetFarmLocationMode()] end
        onChange()
        if GameTooltip:IsOwned(self) then tooltip(self) end
    end)
    return button
end
