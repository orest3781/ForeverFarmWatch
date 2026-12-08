local client = dofile("tests/support/TrackerClient.lua")
local ns, fire = client.ns, client.fire
for _, file in ipairs({"RunRankings", "RunSettlement", "RunPayouts"}) do
    assert(loadfile(file .. ".lua"))("ForeverFarmWatch", ns)
end
local player, pet = "Player-1-A", "Pet-1-B"
client.units.player, client.units.pet = player, pet
local zone, area, map, x, y = "Alterac Mountains", "Old Dalaran Ruins", 1416, 0.19, 0.52
GetRealZoneText = function() return zone end
GetSubZoneText = function() return area end
C_Map = {
    GetBestMapForUnit = function() return map end,
    GetPlayerMapPosition = function() return x and {GetXY=function() return x, y end} end,
}
local timer
C_Timer.NewTicker = function(seconds, cb)
    local t = {Cancel=function(self) self.cancelled=true end, tick=cb}
    if seconds == 5 then timer = t end
    return t
end
local bags = 7
ns.GetFarmCarriedStock = function() return {["i:3712"]=bags} end
ns.GetRunItemInfo = function(id) return id == 3712 and "Turtle Meat" or "Shell", "Market" end
TSM_API = { GetCustomPriceValue = function(expression, itemString)
    if itemString == "i:3712" and expression == "DBMinBuyout" then return 450 end
end }
TSM_API.ToItemString = function(link) return "i:" .. link:match("item:(%d+)") end
local ledger, costs = {}, {}
ns.GetRunLedgerEvents = function() return ledger, {available=true, complete=true} end
ns.GetFarmPostingCosts = function() return costs end
UISpecialFrames, date = {}, os.date
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %s.", "You receive loot: %sx%d."
YOU_LOOT_MONEY, COPPER_AMOUNT = "You loot %s.", "%d Copper"
local function chat(event, message, line)
    local args = {[1]=message, [11]=line}
    fire(event, (table.unpack or unpack)(args, 1, 11))
end
local function meat(n, line)
    chat("CHAT_MSG_LOOT", ("You receive loot: |Hitem:3712|h[Turtle Meat]|hx%d."):format(n), line)
end
local function kill(spawn, owner, id)
    fire("PARTY_KILL", owner or player, "Creature-0-1-2-3-" .. (id or 2408) .. "-" .. spawn)
end
local function wait(n) client.clock = client.clock + n end
fire("PLAYER_LOGIN")
meat(100, 1)
kill("other", "Player-X")
kill("first")
kill("first", pet)
local firstAt = GetServerTime()
wait(3)
meat(2, 2)
meat(2, 2)
chat("CHAT_MSG_LOOT", "Elsewhere receives loot: |Hitem:3712|h[Turtle Meat]|h.", 3)
chat("CHAT_MSG_MONEY", "You loot 50 Copper.", 4)
bags = 9
wait(17)
kill("second", pet)
assert(not ns.GetActiveRouteRun() and #ns.GetRouteRunHistory() == 0)
wait(40)
kill("third")
local run = assert(ns.GetActiveRouteRun())
assert(run.startMode == "camp" and run.name == "Snapjaw · Old Dalaran Ruins")
assert(run.itemID == nil and run.npcID == 2408 and run.level == 36 and run.startedAt == firstAt)
assert(run.allKills == 3 and run.kills == 3 and run.coin == 50 and run.elapsed == 60)
assert(run.totalUnits == 2 and run.items[1].acquisitions[1].at == firstAt + 3 and run.startingStock["i:3712"] == 7)
assert(run.grossPerHour == (50 + 2 * 450) * 60)
assert(not ns.IsSameFarmRoute(run, 5500) and ns.IsSameFarmRoute(run, run.routeID))
local pin = ns.FarmRunMapLocation(run)
assert(pin.mapID == 1416 and pin.x == 19 and pin.y == 52)
ns.OpenRouteRun(run)
local view = ForeverFarmWatchRunFrame
assert(view.name.text == run.name and view.action.text == "Finish run" and view.rows[1].item.text == "Turtle Meat")
wait(15)
kill("add", player, 4005)
chat("CHAT_MSG_LOOT", "You receive loot: |Hitem:9999|h[Shell]|h.", 5)
assert(ns.GetActiveRouteRun().grossPerHour == nil)
wait(185)
timer.tick()
local saved = assert(ns.GetRouteRunHistory(run.routeID)[1])
assert(not ns.GetActiveRouteRun() and timer.cancelled and saved.finishedAt == firstAt+75 and saved.elapsed == 75)
assert(saved.kills == 3 and saved.allKills == 4 and saved.totalUnits == 3 and saved.unknownUnits == 1)
assert(saved.grossKnownPerHour == 45600 and #ns.GetRouteRunHistory(5500) == 0)
assert(view.drops.text == "3 looted · 2 item types" and view.payouts.report.runID == run.runID)
local receipt = {key="shell-sale",kind="vendor",time=GetServerTime(),itemID=9999,itemString="i:9999",
    stackSize=1,quantity=1,netCopper=25}
ledger[1], costs[receipt] = receipt, {vendorAt=receipt.time, stockBefore=1}
local payout = ns.GetFarmRunSettlements().byRunID[saved.runID]
assert(payout.attributedUnits == 1 and ns.FarmPayoutRate(payout, saved.elapsed) == (50+25)*3600/75)
local ranks = ns.GetMeasuredRouteRanks("mine",36,true,{sites={}})
assert(#ranks == 1 and ranks[1].routeID == saved.routeID and ranks[1].knownPerHour == saved.grossKnownPerHour)

-- A return visit shares the camp identity. Leaving even for an unmapped zone closes it.
x = 0.20
kill("return1"); wait(8); kill("return2"); wait(8); kill("return3")
local revisit = ns.GetActiveRouteRun()
assert(revisit.routeID == run.routeID and revisit.runID ~= run.runID)
assert(revisit.estimateRuns == 1 and revisit.estimatedKnownPerHour == saved.grossKnownPerHour)
zone, map, x, area = "Hillsbrad Foothills", 1424, nil, nil
wait(5); timer.tick()
assert(not ns.GetActiveRouteRun() and #ns.GetRouteRunHistory(run.routeID) == 2)
area, x = "The Foothill Caverns", 0.61
kill("hill1"); wait(5); kill("hill2"); wait(5); kill("hill3")
local hills = ns.GetActiveRouteRun()
assert(hills.routeID ~= run.routeID)
fire("PLAYER_LOGOUT")
assert(not ns.GetActiveRouteRun() and #ns.GetRouteRunHistory() == 3)

-- A timeout, disabled discovery, or an explicitly armed route discards the opening buffer.
fire("PLAYER_LOGIN")
kill("expire1"); meat(30, 10); wait(121); kill("expire2"); kill("next")
assert(not ns.GetActiveRouteRun())
ns.SetCampDetectionEnabled(false)
kill("off1"); kill("off2"); kill("off3")
assert(not ns.GetActiveRouteRun())
ns.SetCampDetectionEnabled(true)
kill("discard"); meat(10, 11)
assert(ns.ArmRouteRun(client.farms[3182]))
kill("t1"); kill("t2"); kill("t3")
assert(not ns.GetActiveRouteRun() and ns.GetArmedRouteID())
kill("spider", player, 4005)
local planned = ns.GetActiveRouteRun()
assert(planned.startMode == "firstKill" and planned.allKills == 1 and planned.totalUnits == 0)
ns.StopRouteRun()
kill("finish1"); wait(1); kill("finish2"); wait(1); kill("finish3")
ns.SetCampDetectionEnabled(false)
assert(not ns.GetActiveRouteRun() and #ns.GetRouteRunHistory() == 5)
ns.SetCampDetectionEnabled(true)
C_Map.GetPlayerMapPosition = function() error("Map position temporarily unavailable") end
kill("indoor1"); wait(4); kill("indoor2"); wait(4); kill("indoor3")
local fallback = assert(ns.GetActiveRouteRun())
assert(fallback.x == nil and fallback.area == area and ns.FarmRunMapLocation(fallback).mapID == map)
ns.StopRouteRun()
print("Camp detection, first-kill loot and coin, position, hourly value, repeat visits and automatic saves passed")
