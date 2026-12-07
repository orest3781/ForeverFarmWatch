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
