# Forever Farm Watch

A World of Warcraft Forever addon for choosing a farm, recording what drops, and comparing the estimate with the gold the run actually earns. Its profession planner connects your learned recipes, shopping lists, gathering routes, and completed crafts.

## Install

Place this repository in `_forever_/Interface/AddOns/ForeverFarmWatch/`. The file `ForeverFarmWatch.toc` should sit directly inside that folder. When using a GitHub source ZIP, rename the extracted folder to `ForeverFarmWatch`.

Enable **Forever Farm Watch** in the character-select addon list. In game, open the minimap button or type `/farmwatch`.

## In game

Closing the dashboard with **X**, **Escape**, or the minimap toggle leaves a movable Farm Watch card. It shows the gold this character carries, the vendor value of gray items in carried bags, and free bag slots. During a run it also shows the camp or route, elapsed time, kills, items looted, and estimated loot value per hour. A **≥** marks a partial value while prices are missing. Drag the card to move it, choose **Open** to return to your last page, or use its **X** to dismiss it. Each character remembers the minimized card across reloads.

**Automatic camps** are on by default per character. Kill three of the same creature in a row near one spot within two minutes and Farm Watch opens a run dated to the first kill. It keeps the opening kills, personal loot and coin, and marks the spot on the zone map when coordinates are available. An armed or manually started route takes priority. Repeated visits to the same camp get separate run receipts.

Open **Home → View loot** while farming to see the item names, quantities and gross loot value per hour. **Finish run**, leaving the camp, logging out, reloading, or three minutes of inactivity saves the run. An idle timeout ends the clock at the last kill or loot. Under **My runs → Run history**, use **Show loot value** for the recorded prices and **Show payouts** for confirmed proceeds. Toggle **Auto camps** in My runs or type `/farmwatch camps off`.

**AH watchlist** starts when you open an auction house with DaylightUI Auction House enabled. Farm Watch looks up recorded loot, farm catalog drops and the item outputs of learned recipes shared by your characters in this market. Log in to each crafter once and open their profession window if the learned book is missing. Short visits keep completed searches. The next visit gives unsearched items first turn.

Each item shows up to three observed unit buyouts with quantities and the total buyout units seen. A plus marks a partial sample. Gear variants share a base item. Hover to see the sale-rate source and whether it qualified at 75% when observed. Choose **Check sales** after collecting auction mail on the bank alt. Farm Watch pairs each resolved auction with one earlier observation of that item for the selected seller, within 24 hours of its known posting time or, when unavailable, its receipt time. Receipt-time matches are approximate. The journal keeps the latest 60 visits within 30 days.

| Command | What you can do |
| --- | --- |
| `/farmwatch next` | Compare farm recommendations for your character. |
| `/farmwatch sells` | Rank items by sell-through. Open **Farm map** for a catalog source of a drop, also available beside AH watchlist prices. |
| `/farmwatch watchlist` | Review AH visits, visible supply, and the bank seller’s realized proceeds, expirations and cancellations. |
| `/farmwatch farms` | Browse farms, inspect a route, and track a target. |
| `/farmwatch faire` | Pick a Darkmoon prize, track a hunting or mining route, and map its turn-in and ticket redemption. |
| `/farmwatch runs` | Review kills, loot, opening estimates, and realized payouts. |
| `/farmwatch mail` | Follow farm loot sent to a bank alt and configure auction-stock drafts. |
| `/farmwatch mailfill` | Prepare a fresh bank draft at an open mailbox. |
| `/farmwatch professions` | See ranks for all 12 Forever professions. Choose a profession for recipes, gathering guidance, or a trainer. |
| `/farmwatch recipes` | Find a recipe by name, NPC or zone. Filter vendors, drops or quest rewards and open their maps. |
| `/farmwatch craft` | Return to the craft planner to check ingredients, compare skill-ups, and pin a shopping list. |

TradeSkillMaster supplies market prices and sales history. Auctionator can supply auction prices. The profession planner reads the installed OneForAll recipe, reagent, trainer, and gathering catalogs. Open your character’s own profession window to refresh learned recipes.

Open **Darkmoon prizes** and choose a reward. The bar shows tickets already in your Currency tab. Choose one of Yebb’s six animal parts or mine **Heavy Stone** in Arathi Highlands for Kerri Hicks. Each batch for Kerri takes seven Heavy Grinding Stones and pays four tickets. The planner counts the finished stones in your bags before calculating how much raw stone to mine and how many more stones a blacksmith needs to make. Early tiers have reputation cutoffs. When a single tier falls short, the planner shows how many tickets to earn from another source. **Track prize farm** reserves the goal’s materials and finished items in bag advice and bank-mail drafts. The turn-in and prize buttons open separate maps for the scheduled fairground.

For year-round rewards, search **Farm catalog** for **Shellfish** (Horde, level 25) or **Wastewander Water Pouch** (both factions, level 40). Each takes five items. The bag counter shows complete batches, **Show route map** opens the farm, and **Turn-in map** marks the NPC.

Search **rare drops** in the farm catalog. Choose **All levels** to include gathering. The Big Iron Fishing Pole shares the Desolace shellfish route, so changing the target preserves an active dive. The four combat farms show ordinary loot and the long-run contribution from rare items separately at TSM asking prices. **Drop odds & value** shows the chance per looted mob, the estimated chance across 20 loots, and available regional sale evidence. Actual payouts still come from recorded sales.

In **Farm catalog**, try typing `Stonetalon spider` to find a drop by name and zone. Track Spider's Silk and open **Overview** to see the farm, current stop, and map at the top. Click **Start on first kill**. You can open **Run details**, browse earlier runs, and choose **Keep waiting**. Your first qualifying kill starts the timer and counts as kill one. Map buttons on recommendations, saved runs and payouts let you revisit a camp while keeping your current farm tracked.

The expanded tracker and **Run details** show the number of your selected drop and the number of other items looted. Switching drops at the same camp keeps the timer and all loot, and shows how many of the newly selected drop you have collected since the run began. The finished report remembers the last drop you chose. Use the minus button on the floating tracker to collapse it during play.

Click **All zones** in **Farm catalog** or **Farm next** to cycle through **Current zone**, **Current area**, and **All zones**. This choice follows your character as you travel and also applies to the Overview recommendation. In Stonetalon Mountains, the zone includes Spider’s Silk and Raw Sagefish. The area filter shows the spider route in Sishir Canyon and the fishing route at Mirkfallon Lake. Use Current zone for routes without a named area.

Open **My runs** to compare your estimate with recorded loot and payouts. **Awaiting sales** means no proceeds have been matched yet. **Cash so far** shows how much you have earned per hour of farming while the remaining loot sells.

In **What sells**, **Your auctions** divides units sold by all units sold, expired, or cancelled over the last 30 days. Relisting a unit creates another chance to sell. The list combines item variants and includes recorded characters and bank alts in the same region, ruleset, and faction. Hover an item for its outcome counts. After three distinct UTC dates with outcomes, your rate takes precedence. For shorter histories the list uses TSM’s regional sale rate when available. **Early history** follows the ranked items, and items without a rate appear last. Use **Refresh** to reread available TSM data.

Opening a mailbox prepares one **auction stock draft** when your bags contain eligible whole stacks with at least **75% sell-through** backed by your auction history or a regional rate. The highest-ranked items fill the available letter first. Materials and tools needed for your pinned craft stay in your bags, including cloth needed to make missing bolts. Review the attachments and click **Send** in DaylightUI or Blizzard’s mailbox. With TSM’s replacement mailbox, use its switch to the default UI and type `/farmwatch mailfill`.

**Bank mail → Draft preview** lists the stacks for the next letter, their sale rates and sources, and why other stacks stay behind. A prepared letter keeps its decision list while its recipient and attachments still match. **Next letter** marks eligible stacks beyond the current letter’s attachment limit. The compact card opens this preview on the sending character.

On the bank character, the card opens **Needs attention**. Select a letter to see how many of each attachment were sent, collected, or returned. **Seen in inbox** means Farm Watch matched the letter in the open mailbox. **Pickup unverified** means some units lack a collection record, including older sends. Mailbox visits report newly confirmed pickups and returns. **All letters** also includes completed transfers. A fully traced attachment opens its owner’s run payout with sales and deposit losses. Mixed or incomplete evidence shows **Source uncertain** or **No matched run**.

Farm Watch recognizes a single TSM mailing destination when it matches a character in your Farm Watch roster. In **Bank mail**, click the recipient to cycle through recorded characters and TSM detection, select a minimum of **50%, 75%, or 90%**, or toggle auto-fill. These choices apply across that region, ruleset and faction. Hold **Shift** as you open mail to skip a visit. On your bank character the inbox opens normally. After sending one letter, use `/farmwatch mailfill` for another batch.

In **Professions**, choose Alchemy, Blacksmithing, Cooking, Enchanting, Engineering, First Aid, Leatherworking, or Tailoring to search learned recipes by name or reagent. **From my bags** checks ingredients and known tool requirements for one craft. Pin a recipe, then hover a reagent in your bags to see how many to keep and how many you can sell. **View pin** opens the recipe from any profession. Finishing it records the craft and any observed change in that profession’s rank.

Herbalism, Mining, Skinning, and Fishing show leveling targets and zones for your current skill. Open a named zone or trainer from the guide, or preview a numbered farm route. Mapped Farm Watch routes respect your location filter. Miners can select **Smelting recipes** for learned bars. Rogues can also choose **Lockpicking** for its skill guide. On a craft or its pinned shopping list, use the map beside a missing material to find its vendor, gathering area or drop source. When several vendors sell a material, a friendly vendor in your current zone takes priority.

In **Recipe sources**, look up a pattern before learning it or choose **Find recipe** on a learned craft. Vendor rows identify the faction when recorded. Drop rows show the named mob or dungeon boss. Quest rewards can have separate start and turn-in locations. **Map** marks a catalog position, **Entrance** marks a dungeon entrance, and **Zone map** opens the known zone without placing a pin. For a dungeon with an unverified entrance, the row identifies the outside zone when available. Broad world drops can list a sample of possible mobs. Locations come from the installed OneForAll Forever catalogs.

WoW writes Farm Watch’s records on logout or UI reload. The separate SunderCore watcher publishes character journals, photos, farm payouts, and Tailoring receipts. Other professions’ craft receipts are available in the addon.

## Development

The TOC lists the runtime Lua files in load order. The test suites under `tests/` run in separate Lua processes with mocked game APIs. From PowerShell, run them with a Lua executable on your path or pass its full path.

```powershell
./tests/run.ps1 -Lua lua
```

To build an installable ZIP from a commit, run the following at the repository root.

```sh
git archive --format=zip --prefix=ForeverFarmWatch/ --output=ForeverFarmWatch.zip HEAD
```

Route and drop-rate sources, including attribution for adapted data, are recorded alongside the corresponding Lua entries.
