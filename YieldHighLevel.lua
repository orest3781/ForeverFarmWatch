local _, ns = ...

-- Wowhead's Forever NPC tables report the number of loots that contained an
-- item. The rows below have no stack range and count one unit per positive
-- loot. Route stops use Polestar_QuestDB/Npcs.lua spawn clusters for each NPC.

ns.AddYieldFarm({
    itemID = 7080, name = "Toxic Horror", event = "Level 53-54 elemental",
    npcIDs = { 7132 },
    zone = "Felwood", mapID = 1448,
    where = "Circle the pools in Irontree Woods and loot Toxic Horrors for three water reagents.",
    killsPerHour = 40, paceBasis = "Scenario",
    perLoot = true, sample = "Wowhead Forever recorded 4,023 loots. Counts one of each water reagent when it dropped.",
    sources = { "https://www.wowhead.com/forever/npc=7132/toxic-horror" },
    loot = {
        { itemID = 7080, name = "Essence of Water", units = 592, sampleSize = 4023 },
        { itemID = 7079, name = "Globe of Water", units = 730, sampleSize = 4023 },
        { itemID = 7070, name = "Elemental Water", units = 533, sampleSize = 4023 },
    },
}, { id = "irontree-pools", name = "Irontree pools",
    areas = { ["Irontree Woods"] = 1767 }, loop = true, stops = {
    { x = 50.0, y = 26.9, label = "Clear the southern pool" },
    { x = 48.4, y = 24.3, label = "Check the western bank" },
    { x = 50.4, y = 23.2, label = "Hunt the northern pool" },
} })

ns.AddYieldFarm({
    itemID = 7082, name = "Dust Stormer", event = "Level 55-57 elemental",
    npcIDs = { 11744 },
    zone = "Silithus", mapID = 1451,
    where = "Loop through the wind elementals in northwest Silithus. Count Dust Stormers only.",
    killsPerHour = 40, paceBasis = "Scenario",
    perLoot = true, sample = "Wowhead Forever recorded 282 loots. Counts one of each air reagent when it dropped.",
    sources = { "https://www.wowhead.com/forever/npc=11744/dust-stormer" },
    loot = {
        { itemID = 7082, name = "Essence of Air", units = 66, sampleSize = 282 },
        { itemID = 7069, name = "Elemental Air", units = 117, sampleSize = 282 },
        { itemID = 7081, name = "Breath of Wind", units = 93, sampleSize = 282 },
    },
}, { id = "northwest-wind-fields", name = "Northwest wind fields", loop = true, stops = {
    { x = 19.2, y = 31.2, label = "Start at the southern edge" },
    { x = 17.8, y = 26.1, label = "Hunt the western group" },
    { x = 20.1, y = 18.8, label = "Follow the field north" },
    { x = 29.1, y = 18.5, label = "Sweep the eastern group" },
    { x = 23.2, y = 27.1, label = "Return through the open sand" },
} })

ns.AddYieldFarm({
    itemID = 3730, name = "Shardtooth Mauler", event = "Level 55-56 beast",
    npcIDs = { 7443 },
    zone = "Winterspring", mapID = 1452,
    where = "Hunt Shardtooth Maulers in the snow south of Everlook. Meat and claws drop from the corpse.",
    killsPerHour = 40, paceBasis = "Scenario",
    perLoot = true, sample = "Wowhead Forever recorded 5,495 loots. The estimate covers the meat and claws.",
    sources = { "https://www.wowhead.com/forever/npc=7443/shardtooth-mauler" },
    loot = {
        { itemID = 3730, name = "Big Bear Meat", units = 1817, sampleSize = 5495 },
        { itemID = 8146, name = "Wicked Claw", units = 330, sampleSize = 5495 },
    },
}, { id = "everlook-southern-snowfields", name = "Everlook southern snowfields", loop = true, stops = {
    { x = 59.9, y = 41.9, label = "Start south of Everlook" },
    { x = 62.0, y = 44.4, label = "Hunt the eastern bears" },
    { x = 62.4, y = 48.0, label = "Clear the southern group" },
    { x = 58.2, y = 46.0, label = "Circle back on the west" },
} })

ns.AddYieldFarm({
    itemID = 10285, name = "Carrion Lurker", event = "Level 52-53 beast",
    npcIDs = { 1821 },
    zone = "Western Plaguelands", mapID = 1422,
    where = "Hunt Carrion Lurkers in the woods north of Andorhal for meat, silks and venom sacs.",
    killsPerHour = 40, paceBasis = "Scenario",
    perLoot = true, sample = "Wowhead Forever recorded 3,069 loots. Ironweb Spider Silk has an unknown average stack size and is excluded.",
    sources = { "https://www.wowhead.com/forever/npc=1821/carrion-lurker" },
    loot = {
        { itemID = 10285, name = "Shadow Silk", units = 606, sampleSize = 3069 },
        { itemID = 4337, name = "Thick Spider's Silk", units = 449, sampleSize = 3069 },
        { itemID = 12205, name = "White Spider Meat", units = 1467, sampleSize = 3069 },
        { itemID = 19441, name = "Huge Venom Sac", units = 38, sampleSize = 3069 },
    },
}, { id = "northern-andorhal-woods", name = "Northern Andorhal woods", loop = true, stops = {
    { x = 44.6, y = 46.1, label = "Start on the southwest side" },
    { x = 45.7, y = 42.6, label = "Work north through the trees" },
    { x = 47.3, y = 40.2, label = "Clear the northern spiders" },
    { x = 47.3, y = 47.2, label = "Hunt back down the east side" },
} })
