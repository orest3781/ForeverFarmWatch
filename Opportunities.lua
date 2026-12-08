local _, ns = ...
local PREPARATION_DAYS = 14

-- IDs and amounts are for the Forever client. Quantity is the requirement for
-- one named quest or recipe, not a suggestion to post that many auctions.
local faire = {
    -- https://www.wowhead.com/forever/quest=7890 and https://www.wowhead.com/forever/spell=3337
    { 2838, "Heavy Stone", 21, unit = "turn-in", "A blacksmith (100) turns 21 Heavy Stone into seven Heavy Grinding Stones. Give Kerri Hicks the finished stones for four Darkmoon tickets while this tier is open.",
        "Arathi Highlands. Mine Iron Deposits along the southern hills with Mining 125.", zone = "Arathi Highlands", mapID = 1417 },
    -- Level-one turn-in and Barrens drop: https://www.wowhead.com/forever/quest=7899
    -- https://www.foreverdb.app/en/forever/npcs/3415/savannah-huntress
    { 5134, "Small Furry Paw", 5, unit = "turn-in", "Yebb Neblegear takes five paws for a Darkmoon ticket at the first reputation tier.",
        "The Barrens. Hunt level 11-12 Savannah Huntresses north and east of the Crossroads.", zone = "The Barrens", mapID = 1413,
        yieldModel = {
            name = "Savannah Huntresses", event = "Level 11–12", npcIDs = { 3415 }, killsPerHour = 40, paceBasis = "Scenario",
            sample = "Paws only. Forever Drop Rate recorded 10 paw drops across 55 kills (46 corpses looted). Assumes one paw per drop.",
            sources = { "https://www.foreverdroprate.com/mobs/3415" },
            loot = { { itemID = 5134, name = "Small Furry Paw", units = 10, sampleSize = 55 } },
        } },
    { 11407, "Torn Bear Pelt", 5, unit = "turn-in", "Yebb trades five pelts for four tickets while this tier is available.",
        "Ashenvale. Hunt Ashenvale Bears south of Astranaar.", zone = "Ashenvale", mapID = 1440 },
    { 4582, "Soft Bushy Tail", 5, unit = "turn-in", "Yebb trades five tails for eight tickets while this tier is available.",
        "Desolace. Hunt Ley Hunters in the southeast.", zone = "Desolace", mapID = 1443 },
    { 11404, "Evil Bat Eye", 10, unit = "turn-in", "Yebb trades ten eyes for twenty tickets.",
        "Eastern Plaguelands. Hunt Monstrous Plaguebats on the northern sweep.", zone = "Eastern Plaguelands", mapID = 1423 },
    -- Kerri's weights: https://www.wowhead.com/forever/quest=7889 and https://www.wowhead.com/forever/spell=3116
    -- https://www.wowhead.com/forever/object=3764
    { 2836, "Coarse Stone", 10, unit = "turn-in", "Blacksmiths use one stone per Coarse Weightstone. Kerri Hicks takes ten finished weightstones per Faire turn-in.",
        "The Barrens. Mine Tin Veins with Mining 65 along the hills around Camp Taurajo.", zone = "The Barrens", mapID = 1413 },
    -- Kerri's grinding stones: https://www.wowhead.com/forever/quest=7893 and https://www.wowhead.com/forever/spell=16639
    -- https://foreverdroprate.com/node/811
    { 12365, "Dense Stone", 32, unit = "turn-in", "Four raw stones make one Dense Grinding Stone. Kerri Hicks takes eight finished stones per Faire turn-in.",
        "Un'Goro Crater. Mine Rich Thorium Veins with Mining 275 along the crater wall near 21, 43.", zone = "Un'Goro Crater", mapID = 1449 },
    { 5117, "Vibrant Plume", 5, unit = "turn-in", "Yebb Neblegear takes five plumes per Darkmoon Prize Ticket turn-in.",
        "Thousand Needles, Screeching Canyon. Kill level 28-29 Screeching Harpies.", zone = "Thousand Needles", mapID = 1441 },
    { 19933, "Glowing Scorpid Blood", 10, unit = "turn-in", "Yebb Neblegear takes ten blood per high-tier Darkmoon ticket turn-in.",
        "Silithus. Kill level 54-55 Stonelash Scorpids; Stonelash Pincers also drop the blood.", zone = "Silithus", mapID = 1451 },
}
local winter = {
    -- Horde Holly Preserver quest and Badlands drop: https://www.wowhead.com/forever/quest=8799 and https://www.wowhead.com/forever/item=8150
    { 8150, "Deeprock Salt", 1, unit = "turn-in", "The Hero of the Day calls for one salt and 5g at a Holly Preserver after Metzen's quest (Cooking 300).",
        "Badlands. Hunt level 37-39 Lesser Rock Elementals in the western part of the zone.", zone = "Badlands", mapID = 1418 },
    -- Holiday pattern and observed Hyjal drops: https://www.wowhead.com/forever/spell=44958 and https://foreverdroprate.com/items/14047
    { 14047, "Runecloth", 20, unit = "craft", "The Red Winter Clothes pattern uses four Bolts of Runecloth (20 cloth) per outfit. Tailoring 250.",
        "Mount Hyjal, Mourning's Rest. Kill level 57-58 Fleshflay Raveners.", zone = "Mount Hyjal", mapID = 2482 },
    { 6889, "Small Egg", 1, unit = "craft", "Each Gingerbread Cookie uses one egg and Holiday Spices. The traditional holiday quest asks for five cookies.",
        "Mulgore. Hunt level 5-7 Wiry Swoops on the plains around Bloodhoof Village.", zone = "Mulgore", mapID = 1412,
        yieldModel = {
            name = "Wiry Swoops", event = "Level 5–7", npcIDs = { 2969 }, killsPerHour = 40, paceBasis = "Scenario",
            sample = "Eggs only. Forever Drop Rate recorded six egg drops across 15 kills. Small sample, assuming one egg per drop.",
            sources = { "https://foreverdroprate.com/mobs/2969" },
            loot = { { itemID = 6889, name = "Small Egg", units = 6, sampleSize = 15 } },
        } },
}
local raid = {
    { 7068, "Elemental Fire", 1, unit = "craft", "Each Greater Fire Protection Potion uses one Elemental Fire, one Dreamfoil and a Crystal Vial.",
        "Arathi Highlands, Circle of West Binding. Kill Burning Exiles.", zone = "Arathi Highlands", mapID = 1417 },
    { 13463, "Dreamfoil", 1, unit = "craft", "Alchemists use one Dreamfoil per Greater Fire Protection Potion. Check potion and reagent prices together.",
        "Azshara. Gather Dreamfoil nodes on the high ground with Herbalism 270.", zone = "Azshara", mapID = 1447 },
    -- Forever recipes and effects: https://kfcguild.online/tools/forever/encyclopedia/recipes/17570
    -- https://theforeverera.com/en/items/13934/
    { 13422, "Stonescale Eel", 1, unit = "oil craft", "One eel and a Leaded Vial make two Stonescale Oil. Greater Stoneshield Potions use three oil for an armor buff.",
        "Tanaris coast. Fish Stonescale Eel Swarms near Steamwheedle Port. Aim for 300 Fishing with your lure.", zone = "Tanaris", mapID = 1446 },
    { 13893, "Large Raw Mightfish", 1, unit = "craft", "One fish makes Mightfish Steak with Hot Spices and Soothing Spices. Its well-fed buff grants 40 attack power for 15 minutes.",
        "Azshara, Bay of Storms. Fish the deep coastal water with at least 330 Fishing including your lure.", zone = "Azshara", mapID = 1447 },
    -- Observed whelp drops: https://everlookdb.com/item/4402/small-flame-sac
    -- Mana potion recipe: https://kfcguild.online/tools/forever/encyclopedia/recipes/17580
    { 4402, "Small Flame Sac", 1, unit = "craft", "Each Fire Protection Potion takes one sac, one Fire Oil and a Leaded Vial. Cooks also use one sac per Dragonbreath Chili.",
        "Eastern Badlands. Hunt level 41-43 Scalding Whelps in Lethlor Ravine.", zone = "Badlands", mapID = 1418 },
    { 13467, "Icecap", 2, unit = "craft", "Major Mana Potions use two Icecap, three Dreamfoil and a Crystal Vial per potion.",
        "Winterspring. Turn on Find Herbs and gather Icecap in the snowfields around Everlook with Herbalism 290.", zone = "Winterspring", mapID = 1452 },
}
-- https://www.wowhead.com/forever/spell=7828/rockscale-cod
local fishingContest = {
    { 6362, "Raw Rockscale Cod", 1, unit = "craft", "One raw cod cooks into food that grants 12 Fishing for 15 minutes. Vendors also sell the cooked fish.",
        "Stranglethorn Vale. Fish the open coastal water around Booty Bay before the Sunday contest.", zone = "Stranglethorn Vale", mapID = 1434 },
}
-- Wowhead Forever's NPC tables count positive loot windows. For stackable
-- materials this model values one unit per matching window.
local function rareHunt(camp, npcID, loots, drops)
    for _, drop in ipairs(drops) do drop.sampleSize = loots end
    return {
        name = camp, event = "Rare drops", npcIDs = { npcID }, loot = drops,
        killsPerHour = 40, paceBasis = "Scenario", perLoot = true,
        sample = ("Wowhead Forever: %d looted mobs. Counts one unit per positive loot. Only the listed items are valued."):format(loots),
        sources = { "https://www.wowhead.com/forever/npc=" .. npcID },
    }
end

local evergreen = {
    { 6661, "Recipe: Savory Deviate Delight", 1, unit = "rare drop", "The cooking recipe is a rare bonus while farming linen.",
        "The Barrens. Hunt level 12–13 Southsea Brigands along the coast south of Ratchet.",
        "Rare drops", zone = "The Barrens", mapID = 1413,
        yieldModel = rareHunt("Southsea Brigands", 3381, 42280, {
            { itemID = 2589, name = "Linen Cloth", units = 14685 },
            { itemID = 6661, name = "Recipe: Savory Deviate Delight", units = 16, rare = true },
        }) },
    -- https://www.wowhead.com/forever/object=176582/shellfish-trap
    { 6367, "Big Iron Fishing Pole", 1, unit = "rare drop", "Wowhead Forever lists the pole in about 1.6% of opened Shellfish Traps. Both factions can open them.",
        "Desolace. Dive for Shellfish Traps off Shadowprey Village. Start a timed run manually before opening your first trap.",
        "Rare drops", zone = "Desolace", mapID = 1443 },
    { 4724, "Humbert's Helm", 1, unit = "rare drop", "The riflemen can drop Humbert's Helm and the tailoring pattern for Boots of the Enchanter.",
        "Hillsbrad Foothills. Hunt level 29–30 elite Dun Garok Riflemen inside the dwarven stronghold.",
        "Rare drops", zone = "Hillsbrad Foothills", mapID = 1424, faction = "Horde",
        yieldModel = rareHunt("Dun Garok Riflemen", 2345, 7020, {
            { itemID = 4306, name = "Silk Cloth", units = 1452 }, { itemID = 2592, name = "Wool Cloth", units = 542 },
            { itemID = 4724, name = "Humbert's Helm", units = 265, rare = true },
            { itemID = 4352, name = "Pattern: Boots of the Enchanter", units = 2, rare = true },
        }) },
    { 5773, "Pattern: Robes of Arcana", 1, unit = "rare drop", "The pattern requires Tailoring 125. Each robe uses two Spider's Silk.",
        "Darkshore. Hunt level 28–29 Dark Strand Voidcallers in the Tower of Althalaxx.",
        "Rare drops", zone = "Darkshore", mapID = 1439,
        yieldModel = rareHunt("Dark Strand Voidcallers", 2337, 2258, {
            { itemID = 4306, name = "Silk Cloth", units = 572 },
            { itemID = 5773, name = "Pattern: Robes of Arcana", units = 39, rare = true },
        }) },
    { 8498, "Tiny Emerald Whelpling", 1, unit = "rare drop", "Dreaming Whelps can drop the companion and Small Flame Sacs.",
        "Swamp of Sorrows. Hunt level 35–36 Dreaming Whelps in the western swamp.",
        "Rare drops", zone = "Swamp of Sorrows", mapID = 1435,
        yieldModel = rareHunt("Dreaming Whelps", 741, 5799, {
            { itemID = 4402, name = "Small Flame Sac", units = 547 },
            { itemID = 8498, name = "Tiny Emerald Whelpling", units = 3, rare = true },
        }) },
    -- https://www.wowhead.com/forever/quest=5421. Forever reports only confirm the fish reward.
    { 13545, "Shellfish", 5, unit = "turn-in", "At level 25, give Jinar'Zillen five Shellfish for one Bloodbelly Fish. Repeat at the Shadowprey Village dock.",
        "Desolace. Dive for Shellfish Traps off Shadowprey Village. Open the traps on the seabed.",
        "Fish in a Bucket", zone = "Desolace", mapID = 1443, faction = "Horde",
        handin = { name = "Jinar'Zillen", level = 25, mapID = 1443, zone = "Desolace", x = 22.4, y = 73.1 } },
    -- https://www.wowhead.com/forever/quest=1707 and https://www.wowhead.com/forever/quest=1878
    { 8483, "Wastewander Water Pouch", 5, unit = "turn-in", "At level 40, give five pouches to Spigot Operator Luglunket in Gadgetzan for a Gadgetzan Water Co. Care Package. The first bounty unlocks repeat deliveries.",
        "Tanaris. Hunt Wastewander Bandits and Thieves at the camps east of Gadgetzan.",
        "Water Pouch Bounty", zone = "Tanaris", mapID = 1446,
        handin = { name = "Spigot Operator Luglunket", level = 40, mapID = 1446, zone = "Tanaris", x = 52.4, y = 28.4 } },
    -- The Whirlwind weapon chain needs eight of each: https://www.wowhead.com/forever/quest=1714
    { 4479, "Burning Charm", 8, unit = "turn-in", "Warriors need eight of each of the three Arathi charms for Essence of the Exile.",
        "Arathi Highlands. Hunt Burning Exiles around 25, 30 at the Circle of West Binding. They also drop Elemental Fire.",
        "Essence of the Exile", zone = "Arathi Highlands", mapID = 1417,
        yieldModel = {
            name = "Burning Exiles", event = "Level 38–39", killsPerHour = 47, paceBasis = "GoldScout observed pace", perLoot = true,
            npcIDs = { 2760 },
            sample = "Wowhead Forever recorded 4,301 loots. Count one item per positive loot.",
            sources = { "https://www.wowhead.com/forever/npc=2760/burning-exile", "https://wowgoldscout.com/mob/2760" },
            loot = {
                { itemID = 4479, name = "Burning Charm", units = 2010, sampleSize = 4301 },
                { itemID = 7068, name = "Elemental Fire", units = 616, sampleSize = 4301 },
            },
        } },
    { 4480, "Thundering Charm", 8, unit = "turn-in", "Warriors need eight of each of the three Arathi charms for Essence of the Exile.",
        "Arathi Highlands. Hunt Thundering Exiles around 52, 51 at the Circle of Outer Binding.",
        "Essence of the Exile", zone = "Arathi Highlands", mapID = 1417 },
    { 4481, "Cresting Charm", 8, unit = "turn-in", "Warriors need eight of each of the three Arathi charms for Essence of the Exile.",
        "Arathi Highlands. Hunt Cresting Exiles around 67, 30 at the Circle of East Binding.",
        "Essence of the Exile", zone = "Arathi Highlands", mapID = 1417 },
    { 5500, "Iridescent Pearl", 1, unit = "craft", "The Phoenix Pants writ needs crafted pants. Tailors use one pearl per pair (Tailoring 100).",
        "Eastern Hillsbrad Foothills. Hunt Snapjaw turtles and open their Thick-shelled Clams for a chance at a pearl.", "Phoenix Pants writ",
        zone = "Hillsbrad Foothills", mapID = 1424 },
    { 4611, "Blue Pearl", 9, unit = "turn-in", "Rigglefuzz in the Badlands asks for nine Blue Pearls for Pearl Diving (minimum level 30).",
        "Stranglethorn Vale. Open underwater Giant Clams around 26, 26 off the northwest coast.", "Pearl Diving",
        zone = "Stranglethorn Vale", mapID = 1434 },
    { 4306, "Silk Cloth", 4, unit = "bolt", "Four Silk Cloth make one Bolt of Silk Cloth.",
        "Hunt Lost One Mudlurkers in the Shifting Mire.", "Tailoring supplies", zone = "Swamp of Sorrows", mapID = 1435 },
    { 3182, "Spider's Silk", 4, unit = "craft", "Tailors use four Spider's Silk per pair of Spidersilk Boots (Tailoring 100).",
        "Stonetalon Mountains. Hunt Deepmoss spiders around Sishir Canyon.", "Spidersilk Boots", zone = "Stonetalon Mountains", mapID = 1442 },
    { 21071, "Raw Sagefish", 1, unit = "craft", "One fish and one Mild Spices make Smoked Sagefish (Cooking 80). Compare the raw and cooked prices.",
        "Stonetalon Mountains, Mirkfallon Lake. Fish Sagefish Schools.", "Smoked Sagefish", zone = "Stonetalon Mountains", mapID = 1442 },
    { 6358, "Oily Blackmouth", 2, unit = "craft", "Two fish and one Empty Vial make Blackmouth Oil (Alchemy 80).",
        "The Barrens coast near Ratchet. Fish Oily Blackmouth Schools.", "Blackmouth Oil", zone = "The Barrens", mapID = 1413 },
    -- Crate options: https://www.wowhead.com/forever/item=248688
    { 2592, "Wool Cloth", 20, unit = "crate", "Twenty Wool Cloth fill a Journeyman Textiles crate. The other options are 40 Silk Cloth or 20 Medium Leather.",
        "Southern Barrens, Bael Modan. Farm Bael'dun Excavators around 47, 85.", "Journeyman Textiles crate",
        zone = "The Barrens", mapID = 1413 },
    -- https://www.wowhead.com/forever/item=248685 and https://www.wowhead.com/forever/item=6238
    { 10940, "Strange Dust", 20, unit = "crate", "Twenty Strange Dust fill an Apprentice Curiosities crate. The crate also accepts bundles of essences or shards.",
        "Tirisfal Glades, Garren's Haunt. Farm linen from Rot Hide Graverobbers, tailor Brown Linen Robes and disenchant them for a chance at dust.",
        "Apprentice Curiosities crate", zone = "Tirisfal Glades", mapID = 1420 },
    -- Fishing Rack recipe: https://www.wowhead.com/forever/spell=1262990
    { 8365, "Raw Mithril Head Trout", 2, unit = "craft", "A Fishing Rack uses two raw trout, two Simple Wood and one Crystal Vial. The blueprint requires Fishing 140.",
        "Northern Stranglethorn Vale. Fish the river beside Nesingwary's Expedition around 36, 11.", "Fishing Rack",
        zone = "Stranglethorn Vale", mapID = 1434 },
    -- https://www.wowhead.com/forever/quest=94246 and https://www.wowhead.com/forever/spell=9072
    { 7287, "Red Whelp Scale", 6, unit = "craft", "The Red Whelp Gloves writ asks for one pair. Leatherworkers use six scales, four Medium Leather and one Fine Thread.",
        "Eastern Wetlands. Skin Crimson and Flamesnorting Whelps around 64, 42.", "Red Whelp Gloves writ",
        zone = "Wetlands", mapID = 1437 },
}

local function append(rows, items, event, when, days)
    if not when then return end
    for _, item in ipairs(items) do
        if not item.faction or not UnitFactionGroup or item.faction == UnitFactionGroup("player") then
            rows[#rows + 1] = {
                itemID = item[1], name = item[2], quantity = item[3], reason = item[4],
                where = item[5], event = event or item[6], when = when, days = days,
                zone = item.zone, mapID = item.mapID, unit = item.unit, yieldModel = item.yieldModel, handin = item.handin,
            }
        end
    end
end

function ns.FarmBagProgress(target, count)
    if target.unit == "rare drop" then return ("%s in bags"):format(count or "?") end
    if target.handin and type(count) == "number" then
        local level = UnitLevel and UnitLevel("player")
        if level and level > 0 and level < target.handin.level then
            return ("%d in bags  ·  turn-in at level %d"):format(count, target.handin.level)
        end
        local batches = math.floor(count / target.quantity)
        if batches > 0 then
            return ("%d in bags  ·  %d turn-in%s ready"):format(count, batches, batches == 1 and "" or "s")
        end
        return ("%d / %d for a turn-in"):format(count, target.quantity)
    end
    return ("%s in bags  ·  %d per %s"):format(count or "?", target.quantity, target.unit or "use")
end

-- Realm holidays use civil dates. This clock never crosses through the
-- computer's time zone or its daylight saving boundaries.
local beforeMonth = { 0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334 }
local function realmMinute(year, month, day, hour, minute)
    local prev = year - 1
    local days = prev * 365 + math.floor(prev / 4) - math.floor(prev / 100)
        + math.floor(prev / 400) + beforeMonth[month] + day - 1
    if month > 2 and year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0) then
        days = days + 1
    end
    return (days * 24 + hour) * 60 + (minute or 0)
end

local DAY = 1440
local function window(now, start, stop)
    if now >= stop or start - now > PREPARATION_DAYS * DAY then return end
    if now >= start then return "Active now", 0 end
    local days = math.max(1, math.floor(start / DAY) - math.floor(now / DAY))
    local minutes = start - now
    if minutes < 60 then return "Opens in " .. math.ceil(minutes) .. "m", days end
    if minutes < DAY then return "Opens in " .. math.ceil(minutes / 60) .. "h", days end
    return "Opens in " .. days .. "d", days
end

-- Observed dates, not a first-Monday approximation. The client lists dates
-- per location. https://wowfdb.com/events/darkmoon-faire/
-- Opening hours: https://foreverdb.net/events/darkmoon-faire
local faireDates = {
    { 2026, 11, 9 }, { 2026, 12, 7 }, { 2027, 1, 4 }, { 2027, 2, 8 },
    { 2027, 3, 8 }, { 2027, 4, 5 }, { 2027, 5, 3 }, { 2027, 6, 7 },
    { 2027, 7, 5 }, { 2027, 8, 9 }, { 2027, 9, 6 }, { 2027, 10, 4 },
    { 2027, 11, 8 }, { 2027, 12, 6 },
}

function ns.GetDarkmoonWindow(today)
    today = today or (C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime())
    if not (today and today.year and beforeMonth[today.month] and today.monthDay and today.hour) then return end
    local now = realmMinute(today.year,today.month,today.monthDay,today.hour,today.minute)
    for _, date in ipairs(faireDates) do
        local starts = realmMinute(date[1],date[2],date[3],4)
        if now < starts + 7 * DAY then
            local when, days = window(now,starts,starts+7*DAY)
            return date[2] % 2 == 0 and "Mulgore" or "Elwynn Forest", when, days, date
        end
    end
end

local function addHolidays(rows, today)
    local now = realmMinute(today.year, today.month, today.monthDay, today.hour, today.minute)
    -- Realm fishing hours: https://foreverdb.net/events/stranglethorn-fishing-extravaganza
    if today.weekday then
        local untilSunday = (8 - today.weekday) % 7
        local starts = realmMinute(today.year, today.month, today.monthDay, 14) + untilSunday * DAY
        if starts - now <= 2 * DAY then
            local when, days = window(now, starts, starts + 120)
            append(rows, fishingContest, "Stranglethorn fishing contest", when, days)
        end
    end
    local place, when, days = ns.GetDarkmoonWindow(today)
    if when then append(rows, faire, "Darkmoon Faire (" .. place .. ")", when, days) end
    -- Annual realm calendar entry, including the January tail of December's
    -- holiday: https://foreverdb.net/events/feast-of-winter-veil
    local year = today.month == 1 and today.year - 1 or today.year
    local starts = realmMinute(year, 12, 15, 6)
    if now >= starts + 18 * DAY then starts = realmMinute(year + 1, 12, 15, 6) end
    local when, days = window(now, starts, starts + 18 * DAY)
    append(rows, winter, "Winter Veil", when, days)
end

-- Global launch Dec 9 23:00 UTC, first North American reset Dec 15 15:00 UTC.
-- https://worldofwarcraft.blizzard.com/en-gb/news/24320506
local RAID_LAUNCH = 1796857200
local FIRST_US_RESET = 1797346800
local function addRaids(rows)
    if not (GetServerTime and GetCurrentRegion and GetCurrentRegion() == 1) then return end
    local now = GetServerTime()
    if not now or now <= 0 then return end
    if now < FIRST_US_RESET then
        local when, days = window(now / 60, RAID_LAUNCH / 60, FIRST_US_RESET / 60)
        append(rows, raid, "US raid opening week", when, days)
        return
    end
    -- A reset is a point in time. Show its first 24 hours as raid reset day.
    -- Use the client's next reset to follow regional maintenance and DST.
    local seconds = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset
        and C_DateAndTime.GetSecondsUntilWeeklyReset()
    if type(seconds) ~= "number" or seconds < 0 or seconds > 7 * 86400 then return end
    local start = (now + seconds) / 60
    if seconds > 6 * 86400 then start = start - 7 * DAY end
    local when, days = window(now / 60, start, start + DAY)
    append(rows, raid, "US raid reset day", when, days)
end

function ns.GetOpportunities()
    local rows = {}
    local today = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime
        and C_DateAndTime.GetCurrentCalendarTime()
    if today and today.year and beforeMonth[today.month] and today.monthDay and today.hour then
        addHolidays(rows, today)
    end
    addRaids(rows)
    append(rows, evergreen, nil, "Anytime", nil)
    for _, farm in ipairs(ns.vendorFarms) do rows[#rows + 1] = farm end
    for _, farm in ipairs(ns.yieldFarms) do rows[#rows + 1] = farm end
    return rows
end

-- Keep physical sites available when their associated holiday or reset is outside its window.
function ns.GetFarmCatalog(active)
    local rows, seen = {}, {}
    for _, target in ipairs(active or ns.GetOpportunities()) do
        rows[#rows + 1] = target
        seen[target.itemID] = true
    end
    local seasonal = {}
    append(seasonal, faire, "Darkmoon Faire", "Outside event window")
    append(seasonal, winter, "Winter Veil", "Outside event window")
    append(seasonal, fishingContest, "Stranglethorn fishing contest", "Outside event window")
    append(seasonal, raid, "Raid supplies", "Outside event window")
    for _, target in ipairs(seasonal) do
        if not seen[target.itemID] then rows[#rows + 1] = target end
    end
    return rows
end
