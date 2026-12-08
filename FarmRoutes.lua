local _, ns = ...
local routes = ns.routes

-- Silk Cloth is recorded on NPC 755 in QuestieDB's classicItemDrops and
-- https://www.wowhead.com/forever/npc=755/lost-one-mudlurker. Stops are the
-- three largest local spawn clusters in Polestar_QuestDB/Npcs.lua.
routes[4306] = { id = "shifting-mire-mudlurkers", mapID = 1435, name = "Shifting Mire mudlurkers",
    areas = { ["The Shifting Mire"] = 1798 }, loop = true,
    npcIDs = { 755 }, stops = {
    { x = 50.3, y = 33.2, label = "Hunt Lost One Mudlurkers" },
    { x = 46.0, y = 29.4, label = "Sweep the western cluster" },
    { x = 50.7, y = 28.1, label = "Return through the northern cluster" },
} }

-- Arathi elemental circles: Polestar_QuestDB/Npcs.lua, NPCs 2760–2762.
routes[4479] = routes[7068]
routes[4480] = { id = "circle-of-outer-binding", mapID = 1417, name = "Circle of Outer Binding",
    areas = { ["Circle of Outer Binding"] = 336 }, loop = false,
    npcIDs = { 2762 }, stops = {
    { x = 51.5, y = 51.3, label = "Hunt Thundering Exiles" },
    { x = 52.7, y = 49.3, label = "Check the north side" },
} }
routes[4481] = { id = "circle-of-east-binding", mapID = 1417, name = "Circle of East Binding",
    areas = { ["Circle of East Binding"] = 333 }, loop = false,
    npcIDs = { 2761 }, stops = {
    { x = 66.7, y = 29.8, label = "Hunt Cresting Exiles" },
} }

-- Snapjaw observations: https://www.foreverdb.app/en/forever/npcs/2408/snapjaw
routes[5500] = { id = "eastern-hillsbrad-river", mapID = 1424, name = "Eastern Hillsbrad river", loop = false,
    npcIDs = { 2408 }, stops = {
    { x = 63.7, y = 40.3, label = "Check the river bend" },
    { x = 66.2, y = 37.3, label = "Hunt Snapjaws upriver" },
    { x = 67.2, y = 33.2, label = "Follow the riverbank" },
    { x = 68.5, y = 22.8, label = "Check the northern stretch" },
} }

-- Giant Clam beds: Polestar_QuestDB/Objects.lua, object 2744.
routes[4611] = { id = "northwest-giant-clam-beds", mapID = 1434, name = "Northwest Giant Clam beds", loop = true, stops = {
    { x = 25.8, y = 23.5, label = "Dive for Giant Clams" },
    { x = 27.3, y = 25.2, label = "Search the eastern bed" },
    { x = 25.9, y = 29.2, label = "Open clams on the seabed" },
    { x = 24.5, y = 27.2, label = "Search the western bed" },
} }

-- Deepmoss Creepers and Venomspitters: Polestar_QuestDB/Npcs.lua, 4005 and 4007.
routes[3182] = { id = "sishir-canyon-spiders", mapID = 1442, name = "Sishir Canyon spiders",
    areas = { ["Sishir Canyon"] = 2541 }, loop = true,
    npcIDs = { 4005, 4007 }, stops = {
    { x = 54.2, y = 75.6, label = "Hunt Deepmoss Creepers" },
    { x = 52.9, y = 74.8, label = "Check the western spiders" },
    { x = 53.1, y = 72.9, label = "Hunt Venomspitters" },
    { x = 54.5, y = 73.4, label = "Sweep the eastern side" },
} }

-- Local ForeverFishing catches confirm both waters. Pins mark places to look for active schools.
-- https://foreverfishing.co/fishing/stonetalon-mountains/ and https://foreverfishing.co/fishing/the-barrens/
routes[21071] = { id = "mirkfallon-lake", mapID = 1442, name = "Mirkfallon Lake",
    areas = { ["Mirkfallon Lake"] = 464 }, loop = false, stops = {
    { x = 47.7, y = 40.8, label = "Look for Sagefish Schools" },
} }
routes[6358] = { id = "ratchet-and-the-merchant-coast", mapID = 1413, name = "Ratchet and the Merchant Coast",
    areas = { ["Ratchet"] = 392, ["The Merchant Coast"] = 391 }, loop = false, stops = {
    { x = 62.7, y = 38.7, label = "Check the Ratchet coast" },
    { x = 64.4, y = 45.5, label = "Follow the coast south" },
    -- https://foreverbase.org/en/db/object/180582/
    { x = 63.0, y = 52.4, label = "Check for Blackmouth schools" },
} }

-- Polestar_QuestDB/Npcs.lua: Bael'dun Excavator (3374) and Rot Hide Graverobber (1941).
routes[2592] = { id = "bael-modan-excavation", mapID = 1413, name = "Bael Modan excavation",
    areas = { ["Bael Modan"] = 359 }, loop = true,
    npcIDs = { 3374 }, stops = {
    { x = 47.3, y = 84.3, label = "Hunt Bael'dun Excavators" },
    { x = 48.1, y = 86.1, label = "Clear the southeast dig" },
    { x = 47.2, y = 85.6, label = "Check the western dig" },
} }
routes[10940] = { id = "garrens-haunt-linen-farm", mapID = 1420, name = "Garren's Haunt linen farm",
    areas = { ["Garren's Haunt"] = 164 }, loop = true,
    npcIDs = { 1941 }, stops = {
    { x = 55.3, y = 42.3, label = "Loot linen from Graverobbers" },
    { x = 56.3, y = 40.2, label = "Check the northern graves" },
    { x = 58.0, y = 42.4, label = "Clear the eastern group" },
    { x = 56.6, y = 44.7, label = "Return through the south" },
} }

-- Scathe caught trout at Nesingwary's Expedition. NPC 715 marks the camp in Polestar_QuestDB.
routes[8365] = { id = "nesingwarys-expedition", mapID = 1434, name = "Nesingwary's Expedition",
    areas = { ["Nesingwary's Expedition"] = 100 }, loop = false, stops = {
    { x = 35.6, y = 10.9, label = "Fish the river beside camp" },
} }

-- Crimson and Flamesnorting Whelps: Polestar_QuestDB/Npcs.lua, NPCs 1069 and 1044.
routes[7287] = { id = "eastern-wetlands-whelps", mapID = 1437, name = "Eastern Wetlands whelps", loop = true,
    npcIDs = { 1069, 1044 }, stops = {
    { x = 63.8, y = 41.7, label = "Skin Crimson Whelps" },
    { x = 63.8, y = 37.2, label = "Skin Flamesnorting Whelps" },
    { x = 66.9, y = 42.5, label = "Clear the eastern whelps" },
    { x = 65.7, y = 44.5, label = "Skin the southern group" },
} }

-- Vendor farms below use Polestar_QuestDB/Npcs.lua spawn clusters unless otherwise noted.
-- Thunderhawk Cloudscraper 3424, Saltstone Crystalhide 4151, Cold Eye Basilisk 690.
routes[6444] = { id = "cloudscrapers-south-of-taurajo", mapID = 1413, name = "Cloudscrapers south of Taurajo", loop = true, stops = {
    { x = 44.8, y = 63.1, label = "Hunt Cloudscrapers" },
    { x = 46.7, y = 61.5, label = "Sweep northeast" },
    { x = 48.8, y = 62.3, label = "Check the eastern group" },
    { x = 45.5, y = 67.0, label = "Check the southern group" },
} }
routes[1701] = { id = "shimmering-flats-basilisks", mapID = 1441, name = "Shimmering Flats basilisks",
    areas = { ["The Shimmering Flats"] = 439 }, loop = true, stops = {
    { x = 79.5, y = 70.3, label = "Hunt Saltstone Crystalhides" },
    { x = 78.6, y = 67.4, label = "Sweep the flats northwest" },
    { x = 83.2, y = 63.8, label = "Check the northeast group" },
    { x = 83.7, y = 69.4, label = "Sweep the eastern flats" },
} }
routes[11386] = { id = "cold-eye-basilisk-rocks", mapID = 1434, name = "Cold Eye Basilisk rocks", loop = true, stops = {
    { x = 36.2, y = 42.7, label = "Hunt Cold Eye Basilisks" },
    { x = 36.9, y = 41.0, label = "Search the rocks northeast" },
    { x = 35.5, y = 39.4, label = "Check the northern group" },
} }

-- Glasshide Basilisk 5419: https://foreverquestlog.com/npcs/5419/
routes[4093] = { id = "glasshide-flats-near-gadgetzan", mapID = 1446, name = "Glasshide flats near Gadgetzan", loop = true, stops = {
    { x = 48.5, y = 35.5, label = "Hunt Glasshide Basilisks" },
    { x = 46.5, y = 35.0, label = "Sweep west across the sand" },
    { x = 44.5, y = 36.2, label = "Check the western group" },
    { x = 47.7, y = 38.6, label = "Sweep the southern flats" },
} }
routes[4092] = routes[4093]

-- Monstrous Plaguebat 8602: northern spawn clusters in Polestar_QuestDB/Npcs.lua.
routes[11403] = { id = "northern-plaguebat-sweep", mapID = 1423, name = "Northern plaguebat sweep", npcIDs = {8602}, loop = true, stops = {
    { x = 41.8, y = 28.2, label = "Hunt Monstrous Plaguebats" },
    { x = 43.8, y = 19.8, label = "Check the northern bats" },
    { x = 48.4, y = 25.8, label = "Sweep the eastern group" },
    { x = 44.4, y = 30.1, label = "Hunt the southern bats" },
} }
routes[11402] = routes[11403]
routes[11404] = routes[11403]

-- QuestieDB/support/Forever/Zones/dungeons.lua entry 16554. The pin is the exterior tunnel mouth.
routes[13819] = { id = "blackmaw-hold-approach", mapID = 1447, name = "Blackmaw Hold approach", loop = false, stops = {
    { x = 38.6, y = 33.2, label = "Enter the tunnel with a group" },
} }
