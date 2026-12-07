local _, ns = ...

-- Data from Efficient Games (https://efficient.games), licensed under CC BY 4.0:
-- https://creativecommons.org/licenses/by/4.0/
-- Adaptation: total item quantities and skinning windows, pooling solo wowf builds
-- 70790-71309; exclude group and Bountiful Harvest records. Snapshot and field definitions:
-- https://github.com/JIVESCORP/eg-link-output-wowf/tree/0b2a341c4e28f2a8a1e1bced558f52327f9ed82c
-- Forever Drop Rate supplies the larger samples indicated below. The selected ordinary
-- drops in those samples were also observed as single units in the EG Link records.

-- https://foreverdroprate.com/mobs/3244 records 146 kills, 119 looted corpses and the route landmarks.
-- EG Link counted 23 Light Leather from 17 successful leather drops across 24 skins.
ns.AddYieldFarm({
    itemID = 17056, name = "Greater Plainstriders", event = "Open-world farm / level 11-12",
    npcIDs = { 3244 },
    zone = "The Barrens", mapID = 1413,
    where = "Hunt Greater Plainstriders between the Crossroads and Thorn Hill for Light Feathers and Strider Meat.",
    killsPerHour = 40, paceBasis = "Scenario",
    sample = "Forever Drop Rate: 146 kills (119 looted). EG Link: 24 skins.",
    sources = { "https://foreverdroprate.com/mobs/3244", "https://efficient.games/wowf/npcs/id3244" },
    loot = {
        { itemID = 17056, name = "Light Feather", units = 29, sampleSize = 146 },
        { itemID = 5469, name = "Strider Meat", units = 34, sampleSize = 146 },
        { itemID = 2318, name = "Light Leather", units = 23, sampleSize = 24, skinning = true },
        { itemID = 2934, name = "Ruined Leather Scraps", units = 7, sampleSize = 24, skinning = true },
    },
}, {
    id = "grassland-east-of-the-crossroads", name = "Grassland east of the Crossroads", loop = false,
    stops = {
        { x = 53.1, y = 32.3, label = "Hunt Greater Plainstriders east of town" },
        { x = 52.8, y = 28.9, label = "Check the northern grassland" },
        { x = 53.0, y = 26.7, label = "Hunt the Thorn Hill spawns" },
        { x = 52.8, y = 22.1, label = "Check the Gold Road spawns" },
    },
})

-- https://efficient.games/wowf/npcs/id157; https://foreverdroprate.com/mobs/157 (route).
-- EG Link: 38 solo kills, 36 loot windows. The 26 meat drops contained 35 units.
ns.AddYieldFarm({
    itemID = 723, name = "Westfall Goretusks", event = "Open-world farm / level 14-15",
    npcIDs = { 157 },
    zone = "Westfall", mapID = 1436,
    where = "Hunt Goretusks between Stendel's Pond and Alexston Farmstead for liver, snouts, ribs and boar meat.",
    killsPerHour = 40, paceBasis = "Scenario",
    sample = "EG Link: 38 solo kills (36 looted) and 42 skins.",
    sources = { "https://efficient.games/wowf/npcs/id157", "https://foreverdroprate.com/mobs/157" },
    loot = {
        { itemID = 723, name = "Goretusk Liver", units = 13, sampleSize = 38 },
        { itemID = 769, name = "Chunk of Boar Meat", units = 35, sampleSize = 38 },
        { itemID = 731, name = "Goretusk Snout", units = 16, sampleSize = 38 },
        { itemID = 2677, name = "Boar Ribs", units = 11, sampleSize = 38 },
        { itemID = 2318, name = "Light Leather", units = 31, sampleSize = 42, skinning = true },
        { itemID = 2934, name = "Ruined Leather Scraps", units = 14, sampleSize = 42, skinning = true },
        { itemID = 783, name = "Light Hide", units = 3, sampleSize = 42, skinning = true },
    },
}, {
    id = "stendels-pond-to-alexston-farmstead", name = "Stendel's Pond to Alexston Farmstead",
    areas = { ["Stendel's Pond"] = 919, ["Alexston Farmstead"] = 219 }, loop = false,
    stops = {
        { x = 45.5, y = 61.1, label = "Look for Goretusks at Stendel's Pond" },
        { x = 40.9, y = 65.2, label = "Check the edge of Moonbrook" },
        { x = 38.6, y = 60.2, label = "Hunt Goretusks at Alexston Farmstead" },
    },
})

-- https://www.wowhead.com/forever/npc=3924/thistlefur-shaman (single-page drops per looted shaman).
-- https://efficient.games/wowf/npcs/id3924 (cloth units); the pinned EG Link release data also saw Page 8.
-- https://foreverdroprate.com/mobs/3924 records 50 copper/kill from 26 kills and the village hotspot.
-- Additional shaman locations from EG Link's NPC 3924 loot positions on Ashenvale map 1440.
ns.AddYieldFarm({
    itemID = 16652, name = "Thistlefur Shamans", event = "Open-world farm / level 23-24",
    npcIDs = { 3924 },
    zone = "Ashenvale", mapID = 1440,
    where = "Hunt Thistlefur Shamans in Thistlefur Village for Shredder Manual pages and cloth. Count only shamans in your pace.",
    killsPerHour = 40, paceBasis = "Scenario", coinPerKill = 50,
    sample = "Wowhead: 13,834 looted shamans for pages (assumes one loot per kill). EG Link: 19 solo kills for cloth. Coin: 26 kills.",
    sources = { "https://www.wowhead.com/forever/npc=3924/thistlefur-shaman",
        "https://efficient.games/wowf/npcs/id3924", "https://foreverdroprate.com/mobs/3924" },
    loot = {
        { itemID = 16652, name = "Shredder Operating Manual - Page 8", units = 140, sampleSize = 13834 },
        { itemID = 16651, name = "Shredder Operating Manual - Page 7", units = 146, sampleSize = 13834 },
        { itemID = 2592, name = "Wool Cloth", units = 5, sampleSize = 19 },
        { itemID = 2589, name = "Linen Cloth", units = 1, sampleSize = 19 },
    },
}, {
    id = "thistlefur-village-shaman-camps", name = "Thistlefur Village shaman camps",
    areas = { ["Thistlefur Village"] = 2301 }, loop = false,
    stops = {
        { x = 35.6, y = 32.2, label = "Search the northern village for shamans" },
        { x = 37.6, y = 35.4, label = "Hunt the shamans southeast of the first camp" },
        { x = 39.0, y = 36.4, label = "Check the eastern shaman spawns" },
    },
})

-- https://foreverdroprate.com/mobs/2248 separates 202 kills from 125 skinned corpses.
-- Darrow Hill loot positions corroborated by Polestar_QuestDB/Npcs.lua, NPC 2248, map 1424.
ns.AddYieldFarm({
    itemID = 2319, name = "Darrow Hill Cave Yetis", event = "Open-world farm / level 30-31",
    npcIDs = { 2248 },
    zone = "Hillsbrad Foothills", mapID = 1424,
    where = "Hunt Cave Yetis at Darrow Hill. Skin them for Medium Leather, Heavy Leather and hides.",
    killsPerHour = 40, paceBasis = "Scenario", coinPerKill = 108,
    sample = "Forever Drop Rate: 202 kills and 125 skins from 6 contributors.",
    sources = { "https://foreverdroprate.com/mobs/2248", "https://efficient.games/wowf/npcs/id2248" },
    loot = {
        { itemID = 5637, name = "Large Fang", units = 7, sampleSize = 202 },
        { itemID = 3771, name = "Wild Hog Shank", units = 9, sampleSize = 202 },
        { itemID = 2319, name = "Medium Leather", units = 92, sampleSize = 125, skinning = true },
        { itemID = 4234, name = "Heavy Leather", units = 22, sampleSize = 125, skinning = true },
        { itemID = 4232, name = "Medium Hide", units = 8, sampleSize = 125, skinning = true },
        { itemID = 4235, name = "Heavy Hide", units = 2, sampleSize = 125, skinning = true },
    },
}, {
    id = "darrow-hill-yeti-hunting-grounds", name = "Darrow Hill yeti hunting grounds",
    areas = { ["Darrow Hill"] = 1056 }, loop = false,
    stops = {
        { x = 47.5, y = 31.0, label = "Hunt Cave Yetis at Darrow Hill" },
        { x = 46.4, y = 32.4, label = "Check the southern yeti spawns" },
        { x = 44.8, y = 30.0, label = "Look for yetis farther west" },
    },
})

-- https://foreverdroprate.com/mobs/255901; https://efficient.games/wowf/npcs/id255901
-- Polestar_QuestDB/Npcs.lua, NPC 255901, provides the adjacent Eastwind Shore spawn positions.
-- Sand Crawler Meat is a quest item. Tender Crab Meat is a tradeable cooking ingredient.
ns.AddYieldFarm({
    itemID = 12206, name = "Eastwind Sand Crawlers", event = "Open-world farm / level 36-37",
    npcIDs = { 255901 },
    zone = "Riverglades", mapID = 2548,
    where = "Follow Eastwind Shore for Sand Crawlers. Collect Tender Crab Meat and Shiny Fish Scales.",
    killsPerHour = 40, paceBasis = "Scenario",
    sample = "Forever Drop Rate: 33 kills. EG Link: 11 skins.",
    sources = { "https://foreverdroprate.com/mobs/255901", "https://efficient.games/wowf/npcs/id255901" },
    loot = {
        { itemID = 12206, name = "Tender Crab Meat", units = 12, sampleSize = 33 },
        { itemID = 17057, name = "Shiny Fish Scales", units = 10, sampleSize = 33 },
        { itemID = 4234, name = "Heavy Leather", units = 8, sampleSize = 11, skinning = true },
        { itemID = 4235, name = "Heavy Hide", units = 2, sampleSize = 11, skinning = true },
        { itemID = 4304, name = "Thick Leather", units = 1, sampleSize = 11, skinning = true },
    },
}, {
    id = "eastwind-shore-crab-spawns", name = "Eastwind Shore crab spawns",
    areas = { ["Eastwind Shore"] = 4212 }, loop = false,
    stops = {
        { x = 73.4, y = 61.0, label = "Hunt the northern Sand Crawlers" },
        { x = 71.8, y = 63.7, label = "Look for crawlers on Eastwind Shore" },
        { x = 71.5, y = 67.3, label = "Hunt farther south along the shore" },
        { x = 70.1, y = 69.7, label = "Check the southern crawler spawns" },
    },
})
