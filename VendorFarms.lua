local _, ns = ...

-- Each numerator counts loots containing the item. All rows use one item
-- per positive loot for the value estimate. vendorCopper is per item.
local glasshideRoute = "Tanaris. Hunt Glasshide Basilisks on the sand southwest of Gadgetzan around 48, 36."
local plaguebatRoute = "Eastern Plaguelands. Look for Monstrous Plaguebats around 42, 28 in the north of the zone."

ns.vendorFarms = {
    -- https://www.wowhead.com/forever/item=6444/forked-tongue
    {
        itemID = 6444, name = "Forked Tongue", vendorCopper = 228, drops = 584, kills = 1535,
        event = "Thunderhawk Cloudscraper", when = "Level 20-22", zone = "The Barrens", mapID = 1413,
        npcIDs = { 3424 },
        where = "The Barrens. Ride south from Camp Taurajo to around 45, 63 and hunt Thunderhawk Cloudscrapers.",
    },
    -- https://www.wowhead.com/forever/npc=4151/saltstone-crystalhide
    {
        itemID = 1701, name = "Curved Basilisk Claw", vendorCopper = 376, drops = 5103, kills = 13045,
        event = "Saltstone Crystalhide", when = "Level 32-33", zone = "Thousand Needles", mapID = 1441,
        npcIDs = { 4151 },
        where = "Thousand Needles. Hunt Saltstone Crystalhides in the Shimmering Flats around 80, 70.",
    },
    -- https://www.wowhead.com/forever/npc=690/cold-eye-basilisk
    {
        itemID = 11386, name = "Squishy Basilisk Eye", vendorCopper = 676, drops = 988, kills = 4651,
        event = "Cold Eye Basilisk", when = "Level 39-40", zone = "Stranglethorn Vale", mapID = 1434,
        npcIDs = { 690 },
        where = "Stranglethorn Vale. Start around 36, 42 and hunt Cold Eye Basilisks among the surrounding rocks.",
    },
    -- Same mob and sample: https://www.wowhead.com/forever/npc=5419/glasshide-basilisk
    {
        itemID = 4093, name = "Large Basilisk Tail", vendorCopper = 713, drops = 1467, kills = 5106,
        event = "Glasshide Basilisk", when = "Level 42-43", zone = "Tanaris", mapID = 1446, where = glasshideRoute,
        npcIDs = { 5419 },
    },
    {
        itemID = 4092, name = "Prismatic Basilisk Scale", vendorCopper = 1296, drops = 304, kills = 5106,
        event = "Glasshide Basilisk", when = "Level 42-43", zone = "Tanaris", mapID = 1446, where = glasshideRoute,
        npcIDs = { 5419 },
    },
    -- https://www.wowhead.com/forever/item=11403/large-bat-fang
    -- https://www.wowhead.com/forever/item=11402/sleek-bat-pelt
    {
        itemID = 11403, name = "Large Bat Fang", vendorCopper = 1592, drops = 222, kills = 1056,
        event = "Monstrous Plaguebat", when = "Level 56-58", zone = "Eastern Plaguelands", mapID = 1423, where = plaguebatRoute,
        npcIDs = { 8602 },
    },
    {
        itemID = 11402, name = "Sleek Bat Pelt", vendorCopper = 1205, drops = 237, kills = 1056,
        event = "Monstrous Plaguebat", when = "Level 56-58", zone = "Eastern Plaguelands", mapID = 1423, where = plaguebatRoute,
        npcIDs = { 8602 },
    },
    -- https://www.wowhead.com/forever/item=13819/balanced-war-axe
    -- https://foreverdb.net/item/13819-balanced-war-axe
    {
        itemID = 13819, name = "Balanced War Axe", vendorCopper = 19880, drops = 7, kills = 1033,
        event = "Blackmaw Champion", when = "Level 57 elite", zone = "Azshara", mapID = 1447,
        npcIDs = { 255394, 280422 },
        where = "Azshara. Enter Blackmaw Hold around 39, 33 with a dungeon group. Blackmaw Champions inside can drop this axe.",
    },
}
