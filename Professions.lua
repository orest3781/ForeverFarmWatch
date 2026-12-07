local _, ns = ...

-- SkillLine IDs from the Forever client. Smelting recipes advance Mining.
ns.FarmProfessions = {
    "Alchemy", "Blacksmithing", "Enchanting", "Engineering", "Herbalism", "Leatherworking",
    "Mining", "Skinning", "Tailoring", "Cooking", "First Aid", "Fishing",
}
local skillNames = {
    [171]="Alchemy", [164]="Blacksmithing", [333]="Enchanting", [202]="Engineering",
    [182]="Herbalism", [165]="Leatherworking", [186]="Mining", [393]="Skinning",
    [197]="Tailoring", [185]="Cooking", [129]="First Aid", [356]="Fishing", [633]="Lockpicking",
}
local gathering = {Herbalism=true, Mining=true, Skinning=true, Fishing=true, Lockpicking=true}
function ns.IsGatheringProfession(name) return gathering[name] == true end

function ns.ProfessionRanks()
    local rows = ns.ReadCharacterProfessions()
    local ranks = {}
    for _, row in ipairs(rows or {}) do
        local key = skillNames[row.skillLineID] or row.name
        ranks[key] = {row.skill, row.maxSkill}
    end
    -- Lockpicking is a rogue skill and can live outside the profession slots.
    local _, class
    if UnitClass then _, class = UnitClass("player") end
    if (not rows or #rows == 0 or class == "ROGUE") and GetNumSkillLines and GetSkillLineInfo then
        local supported = {Lockpicking = class == "ROGUE"}
        for _, name in ipairs(ns.FarmProfessions) do supported[name] = true end
        for i = 1, GetNumSkillLines() or 0 do
            local name, header, _, rank, _, _, cap = GetSkillLineInfo(i)
            local key = OneForAll and OneForAll.SkillKey and OneForAll.SkillKey(name) or name
            if not header and supported[key] and not ranks[key] and type(rank) == "number" and type(cap) == "number" and cap > 0 then
                ranks[key] = {rank, cap}
            end
        end
    end
    return ranks, rows ~= nil or next(ranks) ~= nil, class == "ROGUE"
end

function ns.GetProfessionRank(name)
    local ranks, observed = ns.ProfessionRanks()
    if ranks[name] then return unpack(ranks[name]) end
    if not observed then return nil, "Waiting for profession information." end
    return nil, "This character has not learned " .. name .. "."
end

local requested = {}
function ns.ProfessionItemLoaded(id)
    if not requested[id] then return false end
    requested[id] = nil
    return true
end
function ns.ProfessionItemName(id)
    local get = C_Item and C_Item.GetItemNameByID or GetItemInfo
    local name = get and get(id)
    if name then requested[id] = nil; return name end
    if not requested[id] and C_Item and C_Item.RequestLoadItemDataByID then
        requested[id] = true
        C_Item.RequestLoadItemDataByID(id)
    end
    return "Item " .. id
end

local function trainer(name, faction)
    local list = OneForAll and OneForAll.PROFESSION_TRAINERS and OneForAll.PROFESSION_TRAINERS[name]
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pick
    for _, npc in ipairs(list or {}) do
        if npc[4] == "AH" or npc[4] == faction then
            pick = pick or npc
            if npc[5] == map then pick = npc; break end
        end
    end
    return pick
end

function ns.GetProfessionGuide(name, rank, cap)
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local side = faction == "Horde" and "H" or faction == "Alliance" and "A"
    local guide = OneForAll and OneForAll.GATHER_GUIDE and OneForAll.GATHER_GUIDE[name]
    local lines, maps = {}, {}
    local function addNPC(npc)
        if not npc or not (npc[4] == "AH" or npc[4] == side) then return end
        local loc = ns.FarmMapLocation(npc[2], npc[5], npc[6], npc[7], npc[8])
        if loc then maps[#maps+1] = loc end
        return loc
    end
    if not rank then
        local who = trainer(name, side)
        local loc = addNPC(who)
        lines[1] = who and ("Profession trainer\n" .. who[2] .. (who[8] and " · "..who[8] or "")
            .. (loc and loc.x and (" (%.1f, %.1f)"):format(loc.x,loc.y) or "")) or "Visit a profession trainer to learn this skill."
    elseif not guide then
        lines[1] = "Enable OneForAll to load the gathering guide."
    else
        if rank >= cap then lines[#lines+1] = ("Current skill cap reached · %d / %d"):format(rank, cap) end
        local step
        for _, band in ipairs(guide.steps or {}) do
            if math.max(1,rank) >= band[1] and rank < band[2] then step = band; break end
        end
        if step then
            lines[#lines+1] = ("Skill %d–%d"):format(step[1],step[2])
            local zones = {}
            for _, key in ipairs({side or "", "B"}) do
                for _, zone in ipairs(step[key] or {}) do
                    zones[#zones+1] = zone
                    local loc = ns.FarmMapLocation(zone,nil,nil,nil,zone)
                    if loc then maps[#maps+1] = loc end
                end
            end
            for _, id in ipairs(step.npcs or {}) do addNPC((OneForAll.PROFESSION_RANK_NPCS or {})[id]) end
            if #zones > 0 then lines[#lines+1] = table.concat(zones, " · ") end
            local targets = {}
            for _, id in ipairs(step.items or {}) do targets[#targets+1] = ns.ProfessionItemName(id) end
            for _, mob in ipairs(step.mobs or step.objs or {}) do targets[#targets+1] = mob end
            if #targets > 0 then lines[#lines+1] = table.concat(targets, ", ") end
            if step.note then lines[#lines+1] = step.note end
        else
            lines[#lines+1] = "You have reached the end of this leveling guide."
        end
        if guide.tool then lines[#lines+1] = "Tool · " .. ns.ProfessionItemName(guide.tool) end
        if guide.rule then lines[#lines+1] = guide.rule end
    end
    return table.concat(lines, "\n\n"), maps
end

-- Reuse mapped Farm Watch routes, their skill requirements and the character's location filter.
function ns.ProfessionFarmRoutes(name, rank)
    local options, seen = {}, {}
    if not rank or name == "Lockpicking" then return options end
    local loc = ns.ReadFarmLocation()
    for _, farm in ipairs(ns.GetFarmCatalog()) do
        local label = ns.FarmLevelLabel(farm) or ""
        local eligible = label:match("^([%a]+)") == name and rank >= (tonumber(label:match("^%a+ (%d+)")) or 0)
        if name == "Skinning" then
            local _, high = ns.GetFarmMobLevelRange(farm)
            for _, part in ipairs((farm.yieldModel or farm).loot or {}) do
                if part.skinning and high and high <= math.max(10, math.floor(rank / 10) + 10, math.floor(rank / 5)) then eligible = true end
            end
            if farm.itemID == 7287 and high and rank >= high * 5 then eligible = true end
        end
        local route = eligible and ns.GetFarmRoute(farm)
        if route and not seen[route.id] and ns.MatchesFarmLocation(farm, loc) then
            seen[route.id] = true
            options[#options+1] = {id=farm.itemID, name=route.name, zone=farm.zone, requirement=label, target=farm}
        end
    end
    table.sort(options, function(a,b) return a.name < b.name end)
    return options
end
