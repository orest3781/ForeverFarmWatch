-- Run from the addon directory with lua tests/FarmTargets.lua.
local client = dofile("tests/support/TrackerClient.lua")
local ns, farms, units, fire = client.ns, client.farms, client.units, client.fire
-- Enter the real login path with a saved tracker and mobs that already have nameplates.
ForeverFarmWatchCharDB = { trackedItemID = 3182 }
units.nameplate1, units.nameplate2 = {id=4005}, {id=4005}
client.plates = { {namePlateUnitToken="nameplate1"}, {UnitFrame={unit="nameplate2"}} }
fire("PLAYER_LOGIN")
local panel, card = ForeverFarmWatchTargets, ForeverFarmWatchTracker
local first, second = panel.children[1], panel.children[2]
assert(panel.shown and card.targets.shown and first.nameLabel.text == "Deepmoss Creeper")
assert(first.attrs.type1 == "macro" and first.attrs.macrotext1 == "/targetexact Deepmoss Creeper")
assert(second.attrs.macrotext1 == "/targetexact Deepmoss Venomspitter")
assert(first.status.text == "Nearby" and first.portrait.unit:match("^nameplate"))
assert(second.status.text == "Click to target")
fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
assert(first.status.text == "Nearby")
units.target = {id=4005}
fire("PLAYER_TARGET_CHANGED")
assert(first.status.text == "Selected" and first.portrait.unit == "target")
units.target.dead, units.nameplate2.dead = true, true
fire("UNIT_HEALTH", "target")
fire("UNIT_HEALTH", "nameplate2")
assert(first.status.text == "Click to target" and not first.portrait.unit and first.portrait.file)
units.nameplate2.dead = false
fire("UNIT_HEALTH", "nameplate2")
assert(first.status.text == "Nearby")
units.nameplate2.secret = true
fire("UNIT_HEALTH", "nameplate2")
assert(first.status.text == "Click to target")
units.nameplate3 = {id=4007}
fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
assert(second.status.text == "Nearby")

local function track(id) ns.ToggleTracking(farms[id]) end
local function toggle() card.targets.scripts.OnClick(card.targets) end
client.combat = true
track(5500)
track(7287)
assert(first.attrs.macrotext1 == "/targetexact Deepmoss Creeper" and panel.title.text == "Updates after combat")
client.combat = false
fire("PLAYER_REGEN_ENABLED")
assert(first.attrs.macrotext1 == "/targetexact Crimson Whelp" and second.attrs.macrotext1 == "/targetexact Flamesnorting Whelp")
assert(panel.title.text == "Farm targets")
toggle()
assert(ForeverFarmWatchCharDB.hideFarmTargets and not panel.shown)
track(13819)
assert(not panel.shown and card.targets.shown)
toggle()
assert(panel.shown and first.attrs.macrotext1 == "/targetexact Blackmaw Champion" and not second.shown)
for _, id in ipairs({255394, 280422}) do
    units.target = {id=id}
    fire("PLAYER_TARGET_CHANGED")
    assert(first.status.text == "Selected")
end
card.left = 700
ns.PositionFarmTargets()
assert(panel.point[4] < card.left, "target panel must switch sides near right edge")
client.combat = true
ns.ToggleTracking(nil)
assert(not card.shown and panel.shown)
client.combat = false
fire("PLAYER_REGEN_ENABLED")
assert(not panel.shown)
track(6358)
client.combat = true
track(3182)
assert(not panel.shown and card.targets.shown)
toggle()
client.combat = false
fire("PLAYER_REGEN_ENABLED")
assert(not panel.shown and ForeverFarmWatchCharDB.hideFarmTargets)
toggle()
assert(panel.shown and first.attrs.macrotext1 == "/targetexact Deepmoss Creeper")
ns.ToggleTracking(nil)

local gathering = { [6367]=true, [2838]=true, [13545]=true, [2836]=true, [12365]=true, [13463]=true, [13422]=true, [13893]=true,
    [13467]=true, [6362]=true, [4611]=true, [21071]=true, [6358]=true, [8365]=true }
local hunts, gathers = 0, 0
for id, farm in pairs(farms) do
    track(id)
    if gathering[id] then
        assert(not panel.shown and not card.targets.shown, farm.name)
        gathers = gathers + 1
    else
        assert(panel.shown and card.targets.shown and first.shown and first.nameLabel.text ~= "", farm.name)
        local route = ns.GetFarmRoute(farm)
        for _, npcID in ipairs((farm.yieldModel or farm).npcIDs or route.npcIDs) do
            units.target = {id=npcID}
            fire("PLAYER_TARGET_CHANGED")
            local selected = 0
            for _, row in ipairs(panel.children) do
                if row.shown and row.status.text == "Selected" then
                    assert(row.attrs.macrotext1 == "/targetexact " .. row.nameLabel.text)
                    selected = selected + 1
                end
            end
            assert(selected == 1, "missing or duplicate NPC " .. npcID)
        end
        hunts = hunts + 1
    end
end
assert(hunts > 0 and gathers == 14)
print(("Farm targets passed for %d hunting and %d gathering entries"):format(hunts, gathers))
