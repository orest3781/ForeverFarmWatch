# Forever Farm Watch

A World of Warcraft Forever addon for choosing a farm, recording what drops, and comparing the estimate with the gold the run actually earns. Farm Watch also tracks Tailoring shopping lists and records finished pinned crafts.

## Install

Place this repository in `_forever_/Interface/AddOns/ForeverFarmWatch/`. The file `ForeverFarmWatch.toc` should sit directly inside that folder. When using a GitHub source ZIP, rename the extracted folder to `ForeverFarmWatch`.

Enable **Forever Farm Watch** in the character-select addon list. In game, open the minimap button or type `/farmwatch`.

## In game

| Command | What you can do |
| --- | --- |
| `/farmwatch next` | Compare farm recommendations for your character. |
| `/farmwatch farms` | Browse farms, inspect a route, and track a target. |
| `/farmwatch runs` | Review kills, loot, opening estimates, and realized payouts. |
| `/farmwatch mail` | Follow farm loot sent to a bank alt and review attribution. |
| `/farmwatch craft` | Pin a learned Tailoring recipe and see which reagents are still missing as you shop. |

TradeSkillMaster supplies market prices and sales history. Auctionator can supply auction prices. OneForAll supplies the Tailoring catalog and learned recipes. Open your own Tailoring window to refresh the learned list.

In **Farm catalog**, try typing `Stonetalon spider` to find a drop by name and zone. Track the drop and click **Start on first kill**. Your first route kill starts the timer and counts toward the run. The minus button on the tracker collapses it and keeps recording. Switching between drops at the same camp also keeps the run going.

Click **All zones** in **Farm catalog** or **Farm next** to cycle through **Current zone**, **Current area**, and **All zones**. This choice follows your character as you travel and also applies to the Overview recommendation. In Stonetalon Mountains, the zone includes Spider’s Silk and Raw Sagefish. The area filter shows the spider route in Sishir Canyon and the fishing route at Mirkfallon Lake. Use Current zone for routes without a named area.

Open **My runs** to compare your estimate with recorded loot and payouts. **Awaiting sales** means no proceeds have been matched yet. **Cash so far** shows how much you have earned per hour of farming while the remaining loot sells.

In **Next craft**, search for a learned recipe or one of its reagents. Pin the recipe to carry its shopping list. Hover a reagent in your bags to see how many to keep for the craft and how many you can sell. **View pin** brings you back to that recipe.

WoW writes Farm Watch's character and account records on logout or UI reload. The separately installed SunderCore watcher reads those saves to publish character journals, photos, and farm payouts.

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
