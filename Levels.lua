local _, ns = ...

-- Levels describe the mobs at the mapped stops. Item and quest level requirements
-- describe different activities. The gray and gold/hour sources are in their catalogs.
local combat = {
    [6661] = { 12, 13 },
    [4724] = { 29, 30, elite = true }, [5773] = { 28, 29 }, [8498] = { 35, 36 },
    [8483] = { 40, 42 }, -- Wastewander Thief and Bandit, NPCs 5616 and 5618
    [4306] = { 34, 35 }, -- Lost One Mudlurker, NPC 755
    -- Savannah Huntress 3415, Screeching Harpy 4100, Stonelash Scorpid 11735:
    -- https://www.foreverdb.app/en/forever/npcs/3415/savannah-huntress
    [5134] = { 11, 12 }, [5117] = { 28, 29 }, [19933] = { 54, 55 },
    [11407] = {21, 22}, [4582] = {39, 40}, [11404] = {56, 58},
    -- Lesser Rock Elemental 2735, Fleshflay Ravener 249228, Wiry Swoop 2969:
    -- https://wowfah.com/npc/fleshflay-ravener-249228 and https://foreverbeasts.com/en/beasts/wiry-swoop-2969/
    [8150] = { 37, 39 }, [14047] = { 57, 58 }, [6889] = { 5, 7 },
    -- Arathi elemental exiles (2760–2762) and Scalding Whelps (2725):
    -- https://www.wowhead.com/forever/npc=2760 and https://everlookdb.com/npc/2725/scalding-whelp
    [7068] = { 38, 39 }, [4479] = { 38, 39 }, [4480] = { 38, 39 }, [4481] = { 38, 39 },
    [4402] = { 41, 43 },
    -- Snapjaw 2408; Deepmoss Creepers 4005 and Venomspitters 4007:
    -- https://foreverdroprate.com/mobs/2408 and https://www.wowhead.com/forever/npc=4007
    [5500] = { 30, 31 }, [3182] = { 16, 18 },
    -- https://foreverdroprate.com/mobs/3374 and https://foreverdroprate.com/mobs/1941
    [2592] = { 21, 22 }, [10940] = { 6, 7 },
    -- Crimson and Flamesnorting Whelps: https://www.wowhead.com/forever/npc=1069 and /npc=1044
    [7287] = { 25, 27 },
    -- VendorFarms.lua: Cloudscraper, Crystalhide, Cold Eye, Glasshide, plaguebat, Blackmaw Champion.
    [6444] = { 20, 22 }, [1701] = { 32, 33 }, [11386] = { 39, 40 },
    [4093] = { 42, 43 }, [4092] = { 42, 43 }, [11403] = { 56, 58 }, [11402] = { 56, 58 },
    [13819] = { 57, 57, elite = true },
    -- Species-specific samples and levels in YieldLeveling.lua and YieldHighLevel.lua.
    [17056] = { 11, 12 }, [723] = { 14, 15 }, [16652] = { 23, 24 },
    [2319] = { 30, 31 }, [12206] = { 36, 37 }, [7080] = { 53, 54 },
    [7082] = { 55, 57 }, [3730] = { 55, 56 }, [10285] = { 52, 53 },
}

-- The skill-specific numbers come from the routes in Opportunities.lua. A profession
-- check, equipment bonus or the difficulty of reaching a zone is independent of mob level.
local gathering = {
    [6367] = "Shellfish traps",
    [13545] = "Shellfish traps", [2838] = "Mining 125",
    [2836] = "Mining 65", [12365] = "Mining 275", [13463] = "Herbalism 270", [13467] = "Herbalism 290",
    [13422] = "Fishing (300 suggested)", [13893] = "Fishing (330 with lure)",
    [6362] = "Fishing", [21071] = "Fishing", [6358] = "Fishing", [8365] = "Fishing",
    [4611] = "Clam diving",
}

function ns.GetFarmLevelMode()
    local mode = ns.GetCharacterSettings().levelFilter
    if mode == "mine" or mode == "gathering" then return mode end
    return "all"
end

function ns.MatchesFarmLevel(target, mode, level)
    if mode == "all" then return true end
    local itemID = target.itemID
    if mode == "gathering" then return gathering[itemID] ~= nil end
    local range = combat[itemID]
    return range ~= nil and type(level) == "number" and range[2] <= level
end

function ns.GetFarmMobLevelRange(target)
    local range = combat[target.itemID]
    if range then return range[1], range[2], range.elite == true end
end

function ns.FarmLevelLabel(target)
    local range = combat[target.itemID]
    if not range then return gathering[target.itemID] end
    local label = range[1] == range[2] and tostring(range[1]) or ("%d-%d"):format(range[1], range[2])
    return "Lv " .. label .. (range.elite and " elite" or "")
end
