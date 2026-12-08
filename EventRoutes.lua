local _, ns = ...
local routes = ns.routes

local function stop(x, y, label)
    return { x = x, y = y, label = label }
end

-- Polestar_QuestDB spawn clusters for Iron Deposit 1735, Shellfish Trap 176582 and Wastewander Thief/Bandit 5616/5618.
routes[2838] = {
    id = "southern-arathi-iron", mapID = 1417, name = "Southern Arathi iron deposits", loop = true,
    stops = {
        stop(51.7, 76.7, "Check the western iron outcrop"),
        stop(54.3, 79.4, "Mine along the southern ridge"),
        stop(57.9, 71.2, "Check the northeastern deposits"),
        stop(54.9, 71.5, "Follow the hillside back west"),
    },
}
routes[13545] = {
    id = "shadowprey-shellfish-traps", mapID = 1443, name = "Shadowprey shellfish traps", loop = true,
    stops = {
        stop(20.3, 74.3, "Dive for traps west of the dock"),
        stop(18.8, 76.5, "Check the western seabed"),
        stop(18.9, 81.8, "Open traps to the south"),
        stop(20.8, 80.4, "Sweep back toward the dock"),
    },
}
routes[8483] = {
    id = "tanaris-wastewander-camps", mapID = 1446, name = "Eastern Wastewander camps", loop = true,
    npcIDs = { 5616, 5618 },
    stops = {
        stop(63.9, 29.3, "Hunt Wastewander Thieves and Bandits"),
        stop(63.2, 30.8, "Sweep the central tents"),
        stop(63.4, 33.1, "Check the southern camp"),
        stop(65.2, 33.1, "Hunt the eastern group"),
    },
}

-- Both items come from the same trap. Share route progress and run attribution.
routes[6367] = routes[13545]

routes[6661] = {
    id = "ratchet-southsea-brigands", mapID = 1413, name = "Brigands south of Ratchet", loop = false,
    stops = {
        stop(64.1, 43.8, "Start at the northern brigands"),
        stop(63.6, 46.0, "Follow the camps south"),
        stop(63.8, 48.9, "Hunt the brigands along the shore"),
        stop(62.8, 49.9, "Finish at the southern camp"),
    },
}

-- Polestar_QuestDB/Npcs.lua, Hillsbrad and Swamp of Sorrows spawn clusters.
routes[4724] = {
    id = "dun-garok-riflemen", mapID = 1424, name = "Dun Garok riflemen", loop = true,
    stops = {
        stop(71.4, 74.7, "Check the northern riflemen"),
        stop(70.3, 78.0, "Hunt riflemen in the stronghold"),
        stop(72.0, 80.4, "Check the southern group"),
    },
}
routes[8498] = {
    id = "western-swamp-dreaming-whelps", mapID = 1435, name = "Western swamp whelps", loop = true,
    stops = {
        stop(12.2, 58.5, "Hunt Dreaming Whelps in the western marsh"),
        stop(13.6, 64.5, "Sweep the southern pool"),
        stop(16.7, 56.2, "Check the eastern spawns"),
    },
}
-- Multiple floors of one tower share a map pin. https://azeroth.wiki/forever/creatures/dark-strand-voidcaller
routes[5773] = {
    id = "tower-of-althalaxx-voidcallers", mapID = 1439, name = "Tower of Althalaxx", loop = false,
    stops = { stop(56.3, 25.9, "Hunt Dark Strand Voidcallers in the tower") },
}

-- Savannah Huntress spawns: https://www.foreverdb.app/en/forever/npcs/3415/savannah-huntress
routes[5134] = {
    id = "savannah-huntresses-near-the-crossroads", mapID = 1413, name = "Savannah Huntresses near the Crossroads", loop = true,
    stops = {
        stop(53.7, 30.9, "Hunt east of the Crossroads"),
        stop(53.5, 27.6, "Check the northern grassland"),
        stop(51.7, 20.8, "Hunt the northern spawns"),
        stop(49.7, 23.2, "Check the western spawns"),
    },
}

-- Forever drop tables (11407, 4582) and Polestar_QuestDB/Npcs.lua spawn clusters.
routes[11407] = {
    npcIDs={3809}, id="astranaar-ashenvale-bears", mapID=1440, name="Bears south of Astranaar", loop=true,
    stops={stop(40.7,66.7,"Hunt Ashenvale Bears"),stop(44.0,63.1,"Sweep the eastern spawns"),
        stop(41.9,61.5,"Check the northern group"),stop(39.4,64.2,"Return through the western group")},
}
routes[4582] = {
    npcIDs={4685}, id="southeast-desolace-ley-hunters", mapID=1443, name="Southeastern Ley Hunters", loop=true,
    stops={stop(79.3,81.1,"Hunt the southern Ley Hunters"),stop(79.8,77.0,"Sweep north"),
        stop(81.7,76.1,"Check the eastern group")},
}

-- Tin Vein, Polestar_QuestDB Objects.lua; https://www.foreverdb.app/en/forever/objects/3764/tin-vein
routes[2836] = {
    id = "tin-northwest-of-camp-taurajo", mapID = 1413, name = "Tin northwest of Camp Taurajo", loop = false,
    stops = {
        stop(43.1, 54.8, "Look for tin northwest of camp"),
        stop(43.1, 52.5, "Check the next outcrop north"),
        stop(44.7, 51.2, "Check the eastern tin site"),
    },
}

-- Rich Thorium Vein: https://foreverdroprate.com/node/811 and https://wowfdb.com/zones/un-goro-crater/map/
routes[12365] = {
    id = "western-crater-wall-thorium", mapID = 1449, name = "Western crater-wall thorium", loop = false,
    stops = {
        stop(25.5, 39.8, "Check the northwestern outcrop"),
        stop(20.8, 42.5, "Look for thorium on the western wall"),
        stop(21.9, 60.9, "Check the southwestern thorium site"),
    },
}

-- Screeching Harpy spawns: https://www.foreverdb.app/en/forever/npcs/4100/screeching-harpy
routes[5117] = {
    npcIDs = { 4100 },
    id = "screeching-canyon-harpies", mapID = 1441, name = "Screeching Canyon harpies",
    areas = { ["The Screeching Canyon"] = 483 }, loop = false,
    stops = {
        stop(27.6, 47.5, "Hunt the northern harpies"),
        stop(28.1, 50.5, "Check the eastern flock"),
        stop(26.3, 52.8, "Hunt the next canyon flock"),
        stop(26.7, 55.7, "Check the southern spawns"),
    },
}

-- Stonelash Scorpid, Polestar_QuestDB Npcs.lua; https://everlookdb.com/npc/11735/stonelash-scorpid
routes[19933] = {
    npcIDs = { 11735, 11736 },
    id = "northern-silithus-scorpids", mapID = 1451, name = "Northern Silithus scorpids", loop = true,
    stops = {
        stop(55.2, 31.4, "Hunt Stonelash Scorpids"),
        stop(53.0, 29.1, "Check the western spawns"),
        stop(54.5, 24.5, "Sweep the northern spawns"),
        stop(59.5, 26.5, "Hunt the eastern scorpids"),
    },
}

-- Lesser Rock Elemental spawns: https://www.foreverdb.app/en/forever/npcs/2735/lesser-rock-elemental
routes[8150] = {
    npcIDs = { 2735 },
    id = "western-badlands-rock-elementals", mapID = 1418, name = "Western Badlands rock elementals", loop = false,
    stops = {
        stop(23.1, 47.7, "Hunt Lesser Rock Elementals"),
        stop(21.2, 45.9, "Check the northwestern spawns"),
        stop(18.8, 43.0, "Continue west along the spawns"),
        stop(14.7, 41.8, "Hunt the westernmost group"),
    },
}

-- Fleshflay Ravener, Polestar_QuestDB Npcs.lua; https://wowfah.com/npc/fleshflay-ravener-249228
routes[14047] = {
    npcIDs = { 249228 },
    id = "fleshflay-raveners-at-mournings-rest", mapID = 2482, name = "Fleshflay Raveners at Mourning's Rest",
    areas = { ["Mourning's Rest"] = true }, loop = true,
    stops = {
        stop(24.3, 53.7, "Hunt Fleshflay Raveners"),
        stop(22.8, 54.4, "Check the western spawns"),
        stop(22.7, 56.9, "Hunt the southwestern group"),
        stop(26.9, 56.5, "Check the eastern spawns"),
    },
}

-- Wiry Swoop spawns: https://www.foreverdb.app/en/forever/npcs/2969/wiry-swoop
routes[6889] = {
    id = "wiry-swoops-by-bloodhoof-village", mapID = 1412, name = "Wiry Swoops by Bloodhoof Village", loop = true,
    stops = {
        stop(39.5, 56.9, "Hunt swoops west of the village"),
        stop(41.4, 62.6, "Check the southern grassland"),
        stop(41.5, 65.3, "Hunt the southeastern swoops"),
        stop(39.2, 65.8, "Check the southwestern spawns"),
    },
}

-- Burning Exile spawns: https://www.foreverdb.app/en/forever/npcs/2760/burning-exile
routes[7068] = {
    npcIDs = { 2760 },
    id = "circle-of-west-binding", mapID = 1417, name = "Circle of West Binding",
    areas = { ["Circle of West Binding"] = 334 }, loop = true,
    stops = {
        stop(25.4, 28.5, "Hunt Burning Exiles on the north side"),
        stop(27.1, 29.0, "Check the northeastern spawns"),
        stop(27.4, 31.3, "Hunt exiles on the east side"),
        stop(26.3, 32.8, "Check the southern spawns"),
        stop(24.4, 30.7, "Sweep the west side"),
    },
}

-- Dreamfoil, Polestar_QuestDB Objects.lua; https://wowfdb.com/zones/azshara/map/?herb=dreamfoil
routes[13463] = {
    id = "northeastern-azshara-dreamfoil", mapID = 1447, name = "Northeastern Azshara Dreamfoil", loop = false,
    stops = {
        stop(75.5, 17.4, "Search the western herb site"),
        stop(80.6, 19.4, "Check for Dreamfoil farther east"),
        stop(81.4, 18.4, "Check the northeastern herb site"),
        stop(79.8, 23.3, "Check the southern herb site"),
    },
}

-- Stonescale Eel Swarm, Polestar_QuestDB object 180712; https://www.foreverdb.app/en/forever/items/13422/stonescale-eel
routes[13422] = {
    id = "steamwheedle-port-eel-swarms", mapID = 1446, name = "Steamwheedle Port eel swarms",
    areas = { ["Steamwheedle Port"] = 977 }, loop = false,
    stops = {
        stop(66.6, 18.2, "Look for swarms north of the port"),
        stop(67.7, 21.0, "Scan the port waterfront"),
        stop(68.1, 23.0, "Check the coast south of the port"),
        stop(67.5, 25.3, "Fish any swarms along the beach"),
        stop(68.0, 27.8, "Check the southern swarm site"),
    },
}

-- GoldScout's Azshara catch-grid center, approximate: https://wowgoldscout.com/item/13893
routes[13893] = {
    id = "bay-of-storms-open-water", mapID = 1447, name = "Bay of Storms open water",
    areas = { ["Bay of Storms"] = 1227 }, loop = false,
    stops = { stop(52.5, 67.5, "Cast in open water near this area") },
}

-- Scalding Whelp spawns: https://www.foreverdb.app/en/forever/npcs/2725/scalding-whelp
routes[4402] = {
    npcIDs = { 2725 },
    id = "lethlor-ravine-whelps", mapID = 1418, name = "Lethlor Ravine whelps",
    areas = { ["Lethlor Ravine"] = 339 }, loop = false,
    stops = {
        stop(73.4, 56.8, "Hunt the northern Scalding Whelps"),
        stop(75.1, 61.6, "Check the eastern spawns"),
        stop(74.9, 65.0, "Hunt the southern whelps"),
        stop(72.2, 65.4, "Check the southwestern spawns"),
    },
}

-- Icecap nodes: https://foreverbase.org/en/db/object/176588/
routes[13467] = {
    id = "icecap-snowfields-west-of-everlook", mapID = 1452, name = "Icecap snowfields west of Everlook", loop = false,
    stops = {
        stop(54.4, 30.4, "Search the northwestern Icecap site"),
        stop(56.0, 33.6, "Check the snowfields to the southeast"),
        stop(53.7, 42.0, "Search the southwestern site"),
        stop(56.1, 43.6, "Check for Icecap farther east"),
    },
}

-- ForeverFishing GuideData.lua (Myizz Luckycatch); https://www.foreverdb.app/en/forever/items/6362/raw-rockscale-cod
routes[6362] = {
    id = "booty-bay-waterfront", mapID = 1434, name = "Booty Bay waterfront",
    areas = { ["Booty Bay"] = 35 }, loop = false,
    stops = {
        stop(27.6, 77.0, "Start near the fishing trainer"),
        stop(26.9, 73.4, "Cast into Booty Bay from the waterfront"),
    },
}
