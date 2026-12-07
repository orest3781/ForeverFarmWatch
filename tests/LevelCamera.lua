-- Run from ForeverFarmWatch: lua tests/LevelCamera.lua
local name = "Writhe Sundercore"
local s, events, marker, ns

local function copyView(view)
    return {zoom = view.zoom, yaw = view.yaw, pitch = view.pitch}
end

local function sameView(a, b)
    return a.zoom == b.zoom and a.yaw == b.yaw and a.pitch == b.pitch
end

WorldFrame = {GetWidth = function() return 5120 end, GetHeight = function() return 1440 end}
UIParent = {GetAlpha = function() return s.alpha end}
function UIParent:SetAlpha(alpha)
    s.alpha = alpha
    if alpha == 0 then s.hiddenAt = s.now end
end

function CreateFrame(_, _, parent)
    if not parent then
        events = {scripts = {}, registered = {}}
        function events:RegisterEvent(key) self.registered[key] = true end
        function events:SetScript(key, fn) self.scripts[key] = fn end
        return events
    end
    assert(parent == WorldFrame)
    local function noop() end
    marker = {SetFrameStrata = noop, SetSize = noop, SetPoint = noop}
    function marker:Show() self.visible = true end
    function marker:Hide() self.visible = false end
    function marker:CreateTexture() return {SetSize = noop, SetPoint = noop, SetColorTexture = noop} end
    return marker
end

function GetTime() return s.now end
function time() return 1780000000 + math.floor(s.now) end
date = os.date
function UnitLevel() return s.level end
function GetMaxPlayerLevel() return 60 end
function InCombatLockdown() return s.combat end
function GetCameraZoom() return s.view.zoom end
function GetCVar(key) return ({cameraZoomSpeed = "40", cameraView = "1"})[key] end

local function saveView(slot)
    assert(slot == 2, "only preset 2 is dedicated to Farm Watch")
    if s.saveError then error("simulated native save failure") end
    s.saves = s.saves + 1
    s.saved = copyView(s.view)
end

function SetView(slot)
    assert(slot == 2 and s.saved, "restoration requires a completed save in preset 2")
    if s.restoreError then error("simulated native restore failure") end
    s.restores = s.restores + 1
    s.view = copyView(s.saved)
    s.destination = nil
end

function CenterCamera()
    assert(s.saved and s.alpha == 0.8, "save the original and keep the HUD visible while framing")
    s.view.pitch, s.view.yaw = 8, 0
    if s.centerError then error("simulated partial camera adjustment") end
end
function CameraZoomIn(amount) s.destination = s.view.zoom - amount end
function CameraZoomOut(amount) s.destination = s.view.zoom + amount end
function Screenshot()
    assert(s.alpha == 0 and marker.visible)
    assert(s.now - s.hiddenAt <= 0.21, "the HUD was hidden during camera travel")
    table.insert(s.shots, copyView(s.view))
end

local function loadAddon()
    ns = {GetBankSellerIdentity = function() return "scope", name, "Normal", "Horde" end}
    assert(loadfile("LevelScreenshots.lua"))("ForeverFarmWatch", ns)
end
local function event(key, value)
    if events.registered[key] then events.scripts.OnEvent(events, key, value) end
end
local function step()
    local dt = 1 / 60
    s.now = s.now + dt
    if s.destination then
        local delta = s.destination - s.view.zoom
        s.view.zoom = s.view.zoom + math.max(-40*dt, math.min(40*dt, delta))
    end
    if events.scripts.OnUpdate then events.scripts.OnUpdate(events, dt) end
end
local function untilTrue(test, message, seconds)
    local deadline = s.now + (seconds or 4)
    while not test() and s.now < deadline do step() end
    assert(test(), message)
end
local function untilShot(count)
    untilTrue(function() return #s.shots >= count end, "expected native screenshot " .. count)
end
local function reset()
    s = {view = {zoom = 28, pitch = 77, yaw = -21}, alpha = 0.8, now = 0, level = 15,
        combat = false, saves = 0, restores = 0, shots = {}}
    s.original = copyView(s.view)
    SaveView = saveView
    ForeverFarmWatchDB, ForeverFarmWatchCharDB = {}, {}
    loadAddon()
    event("PLAYER_ENTERING_WORLD")
    untilShot(1)
    assert(s.saves == 0 and sameView(s.shots[1], s.original), "current-level baseline moved the camera")
    event("SCREENSHOT_SUCCEEDED")
end
local function ding()
    s.level = s.level + 1
    event("PLAYER_LEVEL_UP", s.level)
end
local function record()
    return ForeverFarmWatchDB.levelScreenshots.Normal[name][s.level]
end
local function restored()
    return sameView(s.view, s.original) and s.alpha == 0.8
end

reset()
ding()
untilShot(2)
assert(s.shots[2].pitch < s.original.pitch and math.abs(s.shots[2].zoom - 4.5) < 0.25)
event("SCREENSHOT_SUCCEEDED")
untilTrue(restored, "success did not restore exact old zoom, pitch, yaw and HUD")
assert(s.saves == 1 and s.restores == 1 and record().kind == "level-up")
event("PLAYER_LEVEL_UP", s.level)
for _ = 1, 200 do step() end
assert(s.saves == 1 and #s.shots == 2, "duplicate ding moved the camera")

for _, startZoom in ipairs({0, 3}) do
    reset()
    s.view.zoom = startZoom
    s.original = copyView(s.view)
    ding()
    untilShot(2)
    local expectedZoom = startZoom == 0 and 4.5 or startZoom
    assert(math.abs(s.shots[2].zoom - expectedZoom) < 0.25, "incorrect framing for close or first-person view")
    event("SCREENSHOT_SUCCEEDED")
    untilTrue(restored, "close or first-person view was not restored")
end

reset()
ding()
untilShot(2)
event("SCREENSHOT_FAILED")
untilTrue(restored, "failed screenshot left a temporary pose")
assert(not record())
untilShot(3)
event("SCREENSHOT_SUCCEEDED")
assert(sameView(s.saved, s.original), "retry saved the photographic pose as the original view")
untilTrue(restored, "retry did not restore")

for _, afterShutter in ipairs({false, true}) do
    reset()
    ding()
    if afterShutter then untilShot(2)
    else untilTrue(function() return not sameView(s.view, s.original) end, "expected camera to start") end
    s.combat = true
    event("PLAYER_REGEN_DISABLED")
    untilTrue(restored, "combat interruption left camera or HUD changed", 0.5)
    if not afterShutter then assert(#s.shots == 1, "shutter fired in combat") end
end

reset()
ding()
untilShot(2)
untilTrue(restored, "missing native callback left camera in photo pose", 1)
assert(not record())
untilTrue(function() return #s.shots == 3 end, "timed-out screenshot was not retried", 10)
event("SCREENSHOT_SUCCEEDED")
untilTrue(restored, "timeout retry did not restore")
assert(sameView(s.saved, s.original) and record().kind == "level-up")

reset()
ding()
untilTrue(function() return not sameView(s.view, s.original) end, "expected camera to start")
event("PLAYER_LOGOUT")
assert(restored(), "logout failed to restore the original camera")

reset()
ding()
untilShot(2)
s.restoreError = true
event("SCREENSHOT_SUCCEEDED")
event("PLAYER_LOGOUT")
assert(not sameView(s.view, s.original))
s.restoreError = false
loadAddon()
event("PLAYER_ENTERING_WORLD")
untilTrue(restored, "reload discarded a pending native restore")
assert(s.saves == 1, "recovery overwrote the original preset")

for _, failure in ipairs({"missingSave", "saveError", "centerError"}) do
    reset()
    if failure == "missingSave" then SaveView = nil else s[failure] = true end
    ding()
    untilShot(2)
    assert(sameView(s.shots[2], s.original), "unavailable framing changed fallback shot: " .. failure)
    event("SCREENSHOT_SUCCEEDED")
    assert(restored() and record().kind == "level-up")
end

reset()
ns.PreviewLevelCamera()
untilTrue(function() return not sameView(s.view, s.original) end, "preview did not frame")
untilTrue(restored, "preview did not restore")
assert(#s.shots == 1 and record().kind == "current-level", "preview took or published a screenshot")
s.combat = true
local saves = s.saves
ns.PreviewLevelCamera()
for _ = 1, 110 do step() end
assert(s.saves == saves and #s.shots == 1, "preview started during combat")
print("Level-up camera and restoration tests passed")
