local _, ns = ...
local sides = {A="Alliance", H="Horde", AH="Both factions", Alliance="Alliance", Horde="Horde"}

local function position(id, x, y, zone, name)
    if type(id) == "number" and id > 0 and type(x) == "number" and x > 0 and x < 100
        and type(y) == "number" and y > 0 and y < 100 then
        return {mapID=id, x=x, y=y, zone=zone, name=name}
    end
end

-- OneForAll's boss table is keyed by NPC then by recipe *item*, whereas
-- profession knowledge is keyed by the crafting spell. Outputs can be shared.
local function dungeonSources(data)
    local items, places = {}, {}
    for _, dungeon in ipairs(data.DUNGEONS or {}) do
        local entrance = not dungeon.coordsUnverified and position((data.MAP_IDS or {})[dungeon.mapZone],
            dungeon.mapX, dungeon.mapY, dungeon.mapZone, dungeon.name .. " entrance") or nil
        local place = {zone=dungeon.name, pin=entrance}
        local function remember(id)
            if not id or id <= 0 then return end
            if places[id] == nil then places[id] = place
            elseif places[id] ~= place then places[id] = false end -- Multiple possible instances.
        end
        for _, npc in ipairs((data.DUNGEON_MAP_NPCS or {})[dungeon.name] or {}) do remember(npc[1]) end
        for _, boss in ipairs(dungeon.bosses or {}) do
            remember(boss.npcID)
            local drops = (data.RECIPE_BOSS_DROPS or {})[boss.npcID]
            if drops and boss.name then
                local row = {kind="Drop", id=boss.npcID, name=boss.name, zone=dungeon.name,
                    side=sides[boss.factionOnly], pin=entrance, entrance=entrance ~= nil}
                for _, item in ipairs(drops) do
                    items[item] = items[item] or {}
                    table.insert(items[item], row)
                end
            end
        end
    end
    return items, places
end

-- Use a spawn for an already identified source. Selling a reagent does not
-- establish that the same vendor sells the recipe.
local function fillLocation(row, places, mapNames)
    local place = places[row.id]
    local knownZone = row.zone and row.zone ~= ""
    if place and (not knownZone or row.zone == place.zone) then
        row.zone, row.pin, row.entrance = place.zone, place.pin, place.pin ~= nil
        return
    end
    local spawn
    if row.kind == "Vendor" then spawn = (OneForAll.REAGENT_VENDORS or {})[row.id]
    else spawn = (OneForAll.REAGENT_MOBS or {})[row.id] end
    if not spawn then return end
    local zone = mapNames[spawn[2]]
    if not zone and C_Map and C_Map.GetMapInfo and spawn[2] then
        local info = C_Map.GetMapInfo(spawn[2])
        zone = info and info.name
    end
    local instance = row.kind == "Drop" and spawn[6] or nil
    if not zone or knownZone and row.zone ~= (instance or zone) then return end
    row.zone = instance or zone
    row.pin = position(spawn[2],spawn[3],spawn[4],zone,instance and (instance.." entrance") or row.name)
    row.entrance = instance ~= nil and row.pin ~= nil
end

local function catalogEntry(profession, recipe, bosses, faction, places, mapNames)
    local src = recipe.src or {}
    local rows, notes = {}, {}
    local function add(kind, npc)
        local row = {kind=kind, id=npc[1], name=npc[2], zone=npc[3],
            side=sides[npc.fac], pin=position(npc[4],npc[5],npc[6],npc[3],npc[2])}
        if not row.pin then fillLocation(row, places, mapNames) end
        rows[#rows+1] = row
    end
    for _, npc in ipairs(src.v or {}) do add("Vendor", npc) end
    for _, npc in ipairs(src.d or {}) do add("Drop", npc) end
    for _, boss in ipairs(bosses or {}) do
        local existing
        for _, r in ipairs(rows) do
            if r.kind == "Drop" and r.id == boss.id and (not r.zone or r.zone == "" or r.zone == boss.zone) then
                existing = r
                break
            end
        end
        if existing then
            existing.zone = boss.zone
            existing.side = existing.side or boss.side
            if not existing.pin then existing.pin, existing.entrance = boss.pin, boss.entrance end
        else
            rows[#rows+1] = boss
        end
    end
    local vendor, drop = false, false
    for _, r in ipairs(rows) do
        vendor = vendor or r.kind == "Vendor"
        drop = drop or r.kind == "Drop"
    end
    if src.dn and src.dn > #(src.d or {}) then
        notes[#notes+1] = ("The catalog names %d of %d possible drop mobs."):format(#(src.d or {}),src.dn)
    end
    if recipe.fav then notes[#notes+1] = "Merchant's Favor recipe." end
    for _, quest in ipairs(src.qs or {}) do notes[#notes+1] = "Quest reward · " .. quest[2] end
    if #rows == 0 and not src.qs then notes[#notes+1] = "No vendor or drop location recorded." end
    local function opposing(r)
        return faction and r.side and r.side ~= "Both factions" and r.side ~= faction or false
    end
    table.sort(rows, function(a,b)
        if a.kind ~= b.kind then return a.kind == "Vendor" end
        if opposing(a) ~= opposing(b) then return not opposing(a) end
        if a.zone ~= b.zone then return (a.zone or "") < (b.zone or "") end
        return (a.name or "") < (b.name or "")
    end)
    return {profession=profession, recipe=recipe, rows=rows, notes=table.concat(notes, "  "),
        side=sides[recipe.side], vendor=vendor, drop=drop,
        search=table.concat({profession,recipe.n,recipe.rn or "",sides[recipe.side] or ""}, " "):lower()}
end

-- Match the remaining words against one location so a vendor in a different
-- zone cannot satisfy a search for a drop in the requested zone.
function ns.MatchRecipeLocations(entry, mode, words)
    if mode=="All" and #words==0 then return entry.rows end
    if mode=="Vendor" and not entry.vendor or mode=="Drop" and not entry.drop then return end
    local remaining={}
    for _,word in ipairs(words) do
        if not entry.search:find(word,1,true) then remaining[#remaining+1]=word end
    end
    local rows={}
    for _,r in ipairs(entry.rows) do
        if mode=="All" or mode==r.kind then
            if not r.search then
                r.search=table.concat({r.kind,r.name or "",r.zone or "",r.side or ""}," "):lower()
            end
            if ns.MatchesFarmSearch(r.search,remaining) then rows[#rows+1]=r end
        end
    end
    if #rows>0 or mode=="All" and #remaining==0 then return rows end
end

function ns.GetFarmRecipeSourceCatalog()
    local data = OneForAll
    if not data or not data.PROFESSION_RECIPES then return {}, "Enable OneForAll to load recipe locations." end
    local bosses, places = dungeonSources(data)
    local mapNames = {}
    for name,id in pairs(data.MAP_IDS or {}) do mapNames[id] = name end
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local catalog = {}
    for profession, list in pairs(data.PROFESSION_RECIPES) do
        for _, recipe in ipairs(list) do
            if recipe.ri or recipe.src then
                catalog[#catalog+1] = catalogEntry(profession, recipe, bosses[recipe.ri], faction, places, mapNames)
            end
        end
    end
    table.sort(catalog, function(a,b)
        if a.recipe.n ~= b.recipe.n then return a.recipe.n < b.recipe.n end
        if a.profession ~= b.profession then return a.profession < b.profession end
        return a.recipe.s < b.recipe.s
    end)
    return catalog
end
