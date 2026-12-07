-- Run from ForeverFarmWatch with lua tests/LevelScreenshots.lua.
local clock, level, combat, char, calls, cap = 0, 12, false, "Scathe Sundercore", 0, 60
local events, marker, cells
WorldFrame = {GetWidth = function() return 1920 end, GetHeight = function() return 1080 end}
UIParent = {alpha = 0.8, GetAlpha = function(f) return f.alpha end, SetAlpha = function(f,a) f.alpha = a end}
function CreateFrame(_, _, parent)
    if not parent then
        events = {scripts = {}, RegisterEvent = function() end, SetScript = function(f,k,v) f.scripts[k] = v end}
        return events
    end
    assert(parent == WorldFrame)
    cells = {}
    marker = {SetFrameStrata = function() end, SetSize = function() end, SetPoint = function() end,
        Show = function(f) f.visible = true end, Hide = function(f) f.visible = false end}
    function marker:CreateTexture()
        local cell = {SetPoint = function() end, SetSize = function() end,
            SetColorTexture = function(f,r,g,b,a) assert(r == g and g == b and a == 1); f.value = r end}
        table.insert(cells, cell)
        return cell
    end
    return marker
end
function GetTime() return clock end
function time() return 1780000000 + math.floor(clock) end
date = os.date
function InCombatLockdown() return combat end
function UnitLevel() return level end
function GetMaxPlayerLevel() return cap end
local money, health, zone, subZone = 0, 146, "Darkshore", "Auberdine"
local secret = {}
function issecretvalue(value) return value == secret end
function GetMoney() return money end
function UnitHealthMax(unit) assert(unit == "player"); return health end
function GetRealZoneText() return zone end
function GetSubZoneText() return subZone end
function Screenshot()
    assert(marker.visible and UIParent.alpha == 0)
    calls = calls + 1
end
local ns = {GetBankSellerIdentity = function() return "scope", char, "Normal", "Horde" end}
local function enter() events.scripts.OnEvent(nil,"PLAYER_ENTERING_WORLD") end
local function ding(n) events.scripts.OnEvent(nil,"PLAYER_LEVEL_UP",n) end
local function event(name) events.scripts.OnEvent(nil,name) end
local function tick(n)
    clock = clock + n
    if events.scripts.OnUpdate then events.scripts.OnUpdate() end
end
local function record(n)
    local db = ForeverFarmWatchDB
    return db and db.levelScreenshots.Normal[char] and db.levelScreenshots.Normal[char][n]
end
local function confirm(kind)
    local bits = 0
    for _,c in ipairs(cells) do bits = 2 * bits + c.value end
    assert(math.floor(bits / 16777216) == 0xD3)
    event("SCREENSHOT_SUCCEEDED")
    local row = assert(record(level))
    assert(row.level == level and row.kind == kind and row.tag == bits % 16777216)
    assert(row.requestedAt <= row.capturedAt and row.localStamp == date("%m%d%y_%H%M%S",row.requestedAt))
    assert(UIParent.alpha == 0.8 and not marker.visible)
    return row
end
assert(loadfile("LevelScreenshots.lua"))("ForeverFarmWatch",ns)
assert(loadfile("Prices.lua"))("ForeverFarmWatch",ns)
assert(ns.DescribeLevelPhoto():find("No level photos", 1, true))
enter()
event("SCREENSHOT_SUCCEEDED") -- A manual image before the addon requested one.
tick(2.01)
assert(calls == 0 and UIParent.alpha == 0)
tick(0.14)
assert(calls == 1 and not record(level))
money = 54321 -- The wallet can change before WoW confirms the photo.
local baseline = confirm("current-level")
assert(baseline.levelCap == 60 and baseline.stats.moneyCopper == 0)
assert(baseline.stats.maxHealth == 146 and baseline.stats.zone == zone and baseline.stats.subZone == subZone)
assert(ns.DescribeLevelPhoto():find("0c", 1, true))
ForeverFarmWatchDB.levelScreenshots.Normal[char][11] = {level = 11, tag = 5}
assert(ns.DescribeLevelPhoto(11):find("no recorded stats", 1, true))
assert(ns.DescribeLevelPhoto(10):find("No photo", 1, true))
enter()
tick(2.02)
assert(calls == 1 and not events.scripts.OnUpdate)

-- Get the new level from the event when UnitLevel still reports the previous level.
ding(13)
ding(13)
tick(0.51)
assert(calls == 1 and UIParent.alpha == 0.8)
level, combat = 13, true
tick(0.6)
assert(calls == 1)
combat = false
tick(0.6)
tick(0.13)
assert(calls == 2)
event("SCREENSHOT_FAILED")
assert(not record(13) and UIParent.alpha == 0.8)
money, health, zone, subZone = 12345, 160, nil, ""
function GetZoneText() return "Westfall" end
tick(1.1)
tick(0.13)
assert(calls == 3)
local retry = confirm("level-up").stats
assert(retry.moneyCopper == 12345 and retry.maxHealth == 160 and retry.zone == "Westfall" and retry.subZone == nil)
assert(ns.DescribeLevelPhoto():find("1g 23s 45c", 1, true))
assert(ns.DescribeLevelPhoto(12):find("Auberdine", 1, true))
ding(13)
tick(0.6)
assert(calls == 3)

-- A combat interruption before the shutter restores the screen. Superseded levels are not backfilled.
ding(14)
level = 14
tick(0.6)
assert(UIParent.alpha == 0)
combat = true
tick(0.2)
assert(UIParent.alpha == 0.8 and calls == 3)
level, combat = 15, false
ding(15)
cap = 1
money, health, zone = secret, 0, "   "
function GetZoneText() error("unavailable") end
GetSubZoneText = nil
tick(0.6)
tick(0.13)
tick(0.4)
assert(not marker.visible and UIParent.alpha == 0.8)
local unavailable = confirm("level-up")
assert(unavailable.levelCap == nil and unavailable.stats == nil and not record(14))

-- Loading boundaries and unrelated screenshots never associate another character's file.
level = 16
ding(16)
tick(0.6)
event("PLAYER_LEAVING_WORLD")
assert(UIParent.alpha == 0.8 and not marker.visible and not events.scripts.OnUpdate)
event("SCREENSHOT_SUCCEEDED")
assert(not record(16))
char = "Second Character"
enter()
tick(2.01)
tick(0.13)
confirm("current-level")
assert(ForeverFarmWatchDB.levelScreenshots.Normal["Scathe Sundercore"][16] == nil)

level = 17
ding(level)
local callsBeforeTimeout = calls
for _ = 1, 3 do
    tick(1.1)
    tick(0.13)
    tick(0.4)
    assert(UIParent.alpha == 0.8 and not marker.visible)
    tick(5)
end
assert(calls == callsBeforeTimeout + 3 and not record(17) and not events.scripts.OnUpdate)
event("SCREENSHOT_SUCCEEDED")
assert(not record(17))
print("Level screenshot capture tests passed")
