-- From the addon directory: lua tests/RouteRecorder.lua
local client = dofile("tests/support/TrackerClient.lua")
local ns, farms, fire = client.ns, client.farms, client.fire
local unpackArgs = unpack or table.unpack
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
local owner, pet = "Player-1-00012345", "Pet-0-1-2-3-654-1234"
client.units.player, client.units.pet = owner, pet

local function kill(source, npcID, spawn)
    fire("PARTY_KILL", source, ("Creature-0-1-2-3-%d-%s"):format(npcID, spawn))
end
local function chatLoot(message, lineID)
    local args = { [1] = message, [11] = lineID }
    fire("CHAT_MSG_LOOT", unpackArgs(args, 1, 11))
end
local function click(button)
    assert(button:IsShown(), "expected a visible tracker action")
    button.scripts.OnClick(button)
end
local function track(itemID) ns.ToggleTracking(farms[itemID]) end

fire("PLAYER_LOGIN")
track(3182) -- Sishir Canyon: the route supplies the NPC filter, not a yield model.
local card = ForeverFarmWatchTracker
local silk = "|cffffffff|Hitem:3182::::::::36:::::::::|h[Spider's Silk]|h|r"
local cloth = "|cffffffff|Hitem:2589::::::::36:::::::::|h[Linen Cloth]|h|r"
local runHistory = ns.GetRouteRunHistory
click(card.firstKill)
assert(ns.GetArmedRouteID() == ns.GetFarmRouteID(3182))
assert(card.runStats:IsShown() and card.runStats:GetText():find("Waiting for first route kill", 1, true))
chatLoot(("You receive loot: %sx4."):format(silk), 30)
kill(owner, 3415, "OffTarget")
kill("Player-1-00098765", 4005, "PartyMember")
assert(not ns.GetActiveRouteRun() and #runHistory() == 0)

client.combat = true
client.clock = client.clock + 20
kill(pet, 4005, "Creeper1")
local first = assert(ns.GetActiveRouteRun(), "pet's qualifying kill should start the run")
client.combat = true
click(card.fold)
assert(card.compactStatus:IsShown() and card.compactStatus.text:find("Recording") and not card.routeControls:IsShown())
assert(card.title.text=="Spider's Silk" and card.compactStatus.text:find("0 looted",1,true))
assert(ns.GetActiveRouteRun().runID == first.runID and not ForeverFarmWatchCharDB.hideFarmTargets)
client.combat = false
fire("PLAYER_REGEN_ENABLED")
assert(not ForeverFarmWatchTargets:IsShown())
click(card.fold)
assert(card.routeControls:IsShown() and ForeverFarmWatchTargets:IsShown() and ns.GetActiveRouteRun().runID == first.runID)
assert(first.startMode == "firstKill" and first.killFilter and first.kills == 1 and first.allKills == 1)
assert(first.elapsed == 0 and first.totalUnits == 0 and not first.lastLoot)
assert(not ns.GetArmedRouteID())
kill(pet, 4005, "Creeper1")
kill(owner, 4005, "Creeper1")
kill("Player-1-00098765", 4007, "PartyMember2")
kill(owner, 3415, "OffTarget2")
kill(owner, 4007, "Venomspitter1")
local live = ns.GetActiveRouteRun()
assert(live.runID == first.runID and live.kills == 2 and live.allKills == 3)
assert(card.startRun:GetText() == "Finish run")

-- The item cache is cold. The chat link has the exact name. The most recent
-- stack keeps its own quantity even as the item history accumulates all drops.
local message = ("You receive loot: %sx4."):format(cloth)
chatLoot(message, 31)
chatLoot(message, 31)
chatLoot("Another player receives loot: " .. silk .. ".", 32)
fire("BAG_UPDATE_DELAYED")
local stack = ns.GetActiveRouteRun()
assert(stack.totalUnits == 4 and #stack.items == 1 and stack.items[1].count == 4)
assert(stack.focusItemID==3182 and stack.focusCount==0 and card.runFocus.text=="Spider's Silk ×0  ·  4 other items")
assert(stack.lastLoot.itemID == 2589 and stack.lastLoot.name == "Linen Cloth")
assert(stack.lastLoot.count == 4 and stack.lastLoot.link == cloth)
assert(card.runLoot:IsShown() and card.runLoot:GetText():find("Linen Cloth ×4", 1, true))
chatLoot(("You receive loot: %s."):format(cloth), 33)
local nextStack = ns.GetActiveRouteRun()
assert(nextStack.lastLoot.count == 1 and nextStack.items[1].count == 5)
assert(nextStack.items[1].name == "Linen Cloth")
assert(card.runLoot:GetText():find("Linen Cloth ×1", 1, true))
client.combat = false
client.clock = client.clock + 15
click(card.startRun)
local saved = runHistory()[1]
assert(not ns.GetActiveRouteRun() and saved.runID == first.runID and saved.elapsed == 15)
assert(saved.startMode == "firstKill" and saved.lastLoot.name == "Linen Cloth" and saved.lastLoot.count == 1)
kill(owner, 4005, "AfterFinish")
assert(not ns.GetActiveRouteRun() and #runHistory() == 1)

-- Both focuses share a physical camp. Keep arming, then keep the exact same
-- run, opening estimate, and loot when the focus changes again mid-recording.
ForeverFarmWatchCharDB.routeSteps = { [4093] = 2 }
ns.GetProjectedSaleEstimate = function(estimate)
    if estimate then return { perHour = 350, knownPerHour = 350, partial = false } end
end
track(4093)
click(card.firstKill)
track(4092)
assert(ns.GetArmedRouteID() == ns.GetFarmRouteID(4093))
assert(ns.GetFarmRouteStep(farms[4092]) == 2, "legacy per-drop waypoint should follow the camp")
ns.SetFarmRouteStep(farms[4092], 3)
kill(owner, 5419, "Basilisk1")
local campRun = assert(ns.GetActiveRouteRun())
chatLoot(("You receive loot: %sx2."):format(silk), 34)
client.clock = client.clock + 9
track(4093)
live = assert(ns.GetActiveRouteRun())
assert(live.focusItemID==4093 and live.focusName==farms[4093].name and live.focusCount==0)
ns.RecordRouteLoot(4093,3)
assert(ns.GetActiveRouteRun().focusCount==3)
track(4092)
assert(ns.GetActiveRouteRun().focusCount==0)
track(4093)
assert(ns.GetActiveRouteRun().focusCount==3 and ns.GetActiveRouteRun().totalUnits==5)
assert(live.runID == campRun.runID and live.itemID == campRun.itemID and live.startedAt == campRun.startedAt)
assert(live.openingSales.perHour == 350 and live.elapsed == 9 and live.lastLoot.count == 2)
assert(ns.GetFarmRouteStep(farms[4093]) == 3 and card.stopLabel:GetText():find("Stop 3/", 1, true))
assert(card.runStats:IsShown() and card.runLoot:IsShown())
assert(ns.GetRouteRunReport(4092).active and ns.GetRouteRunReport(4093).active)
assert(#runHistory() == 1)
track(6358) -- Fishing, a genuinely different site.
assert(not ns.GetActiveRouteRun() and #runHistory() == 2)
assert(#runHistory(4092) == 1 and runHistory(4092)[1].runID == campRun.runID)
assert(runHistory(4092)[1].focusItemID==4093 and runHistory(4092)[1].focusCount==3)
assert(not card.firstKill:IsShown())
ns.ArmRouteRun(farms[6358])
assert(not ns.GetArmedRouteID())
click(card.startRun)
local fishing = assert(ns.GetActiveRouteRun())
assert(fishing.startMode == "manual" and not fishing.killFilter)
chatLoot(("You receive loot: %sx2."):format(cloth), 35)
assert(ns.GetActiveRouteRun().lastLoot.count == 2)
fire("PLAYER_LOGOUT")
assert(not ns.GetActiveRouteRun() and #runHistory() == 3)

track(3182)
click(card.firstKill)
click(card.firstKill)
kill(owner, 4005, "AfterCancel")
assert(not ns.GetActiveRouteRun() and not ns.GetArmedRouteID())
click(card.firstKill)
track(4093)
assert(not ns.GetArmedRouteID())
click(card.firstKill)
fire("PLAYER_LOGOUT")
assert(not ns.GetArmedRouteID())
kill(owner, 5419, "AfterLogout")
assert(not ns.GetActiveRouteRun() and #runHistory() == 3)
-- Open the real details window with existing history and the timer armed.
UISpecialFrames, date = {}, os.date
ns.GetFarmRunSettlements = function() return {byRunID={}} end
track(3182)
click(card.firstKill)
click(card.run)
local view = ForeverFarmWatchRunFrame
local routeID = ns.GetFarmRouteID(3182)
assert(view.status.text:find("Waiting for first route kill",1,true) and view.action.text=="Keep waiting" and view.startNow:IsShown())
assert(view.empty.text:find("first route kill",1,true) and not view.payouts.report and ns.GetArmedRouteID()==routeID)
click(view.older)
assert(view.payouts.report.runID==first.runID and view.historyPosition.text:find("Armed",1,true))
assert(view.drops.text=="Spider's Silk ×0  ·  5 other items")
assert(view.action.text=="Back to waiting")
click(view.action)
assert(not view.payouts.report and ns.GetArmedRouteID()==routeID)
click(view.older)
click(view.newer)
assert(not view.payouts.report and view.latest.text=="Waiting")
ns.OpenRouteRun(farms[6358])
assert(not view.status.text:find("Waiting",1,true) and ns.GetArmedRouteID()==routeID)
click(card.run)
click(view.action)
assert(not view:IsShown() and ns.GetArmedRouteID()==routeID)
click(card.run)
kill(owner,3415,"Unrelated")
assert(ns.GetArmedRouteID()==routeID and not ns.GetActiveRouteRun())
kill(owner,4005,"FirstAfterDetails")
kill(owner,4005,"FirstAfterDetails")
assert(view.status.text:find("Recording") and view.action.text=="Finish run")
chatLoot(("You receive loot: %sx2."):format(silk), 48)
chatLoot(("You receive loot: %s."):format(cloth), 49)
assert(view.drops.text=="Spider's Silk ×2  ·  1 other item" and ns.GetActiveRouteRun().allKills==1)
click(view.action)
assert(view.payouts.report.startMode=="firstKill" and view.drops.text=="Spider's Silk ×2  ·  1 other item")
click(card.firstKill)
click(card.run)
click(view.startNow)
assert(ns.GetActiveRouteRun().startMode=="manual" and not ns.GetArmedRouteID())
ns.StopRouteRun()
track(4092)
click(card.firstKill)
click(card.run)
track(4093)
click(view.startNow)
assert(ns.GetActiveRouteRun().focusItemID==4093 and ns.GetTrackedItemID()==4093)
ns.StopRouteRun()
local namedCamp = farms[17056]
ns.StartRouteRun(namedCamp)
assert(ns.GetActiveRouteRun().focusName=="Light Feather")
ns.StopRouteRun()
track(13545)
ns.StartRouteRun(farms[13545])
local diveID=assert(ns.GetActiveRouteRun()).runID
ns.RecordRouteLoot(13545,2)
track(6367)
ns.RecordRouteLoot(6367,1)
local pole=assert(ns.GetActiveRouteRun())
assert(pole.runID==diveID and pole.focusItemID==6367 and pole.focusCount==1)
track(13545)
local shellfish=assert(ns.GetActiveRouteRun())
assert(shellfish.runID==diveID and shellfish.focusItemID==13545 and shellfish.focusCount==2 and shellfish.totalUnits==3)
ns.StopRouteRun()
print("First-kill, exact personal loot, and shared-camp recorder checks passed")
