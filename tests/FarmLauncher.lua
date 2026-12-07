-- Run from the ForeverFarmWatch directory with lua tests/FarmLauncher.lua.
local frames, cursorX, cursorY, toggles = {}, 0, 0, 0
local shape = "ROUND"
local noop = function() end
local methods = {}
for _, key in ipairs({"SetSize", "SetFrameLevel", "SetHighlightTexture", "SetTexture", "SetTexCoord",
        "RegisterForClicks", "RegisterForDrag", "ClearAllPoints", "RegisterEvent", "UnregisterAllEvents"}) do methods[key] = noop end
function methods:SetScript(key, fn) self.scripts[key] = fn end
methods.HookScript = methods.SetScript
function methods:GetScript(key) return self.scripts[key] end
function methods:SetPoint(...) self.point = {...} end
function methods:GetPoint() return (unpack or table.unpack)(self.point) end
function methods:GetParent() return self.parent end
function methods:CreateTexture() return setmetatable({}, {__index = methods}) end
function CreateFrame(_, name, parent)
    local frame = setmetatable({scripts = {}, parent = parent}, {__index = methods})
    frames[name or "events"] = frame
    return frame
end
GameTooltip = {SetOwner = noop, SetText = noop, AddLine = noop, Show = noop, Hide = noop, IsOwned = function() return false end}
function GetCursorPosition() return cursorX, cursorY end
function GetMinimapShape() return shape end
function ForeverFarmWatch_Toggle() toggles = toggles + 1 end
math.atan2 = math.atan2 or math.atan
local function fire(frame, key, ...) return frame.scripts[key](frame, ...) end
local function close(a, b) return math.abs(a - b) < 0.00001 end
local function loadLauncher()
    assert(loadfile("FarmLauncher.lua"))("ForeverFarmWatch", {})
    fire(frames.events, "OnEvent", "PLAYER_LOGIN")
end

loadLauncher()
assert(not frames.ForeverFarmWatchMinimapButton)
Minimap = CreateFrame("Frame", "Map")
Minimap.GetFrameLevel = function() return 2 end
Minimap.GetCenter = function() return 500, 400 end
Minimap.GetWidth = function() return 120 end
Minimap.GetHeight = function() return 80 end
Minimap.GetEffectiveScale = function() return 0.5 end
fire(frames.events, "OnEvent", "PLAYER_ENTERING_WORLD")
local b = assert(frames.ForeverFarmWatchMinimapButton)
fire(b, "OnMouseDown")
fire(b, "OnClick")
assert(toggles == 1 and not b:GetScript("OnUpdate"))
cursorX, cursorY = 250, 250
fire(b, "OnDragStart")
assert(b:GetScript("OnUpdate") and close(b.point[4], 0) and close(b.point[5], 43))
fire(b, "OnDragStop")
fire(b, "OnClick")
assert(toggles == 1 and not b:GetScript("OnUpdate") and close(ForeverFarmWatchDB.minimapAngle, 90))
loadLauncher()
b = frames.ForeverFarmWatchMinimapButton
assert(close(b.point[4], 0) and close(b.point[5], 43))
Minimap.GetHeight = function() return 150 end
fire(Minimap, "OnSizeChanged")
assert(close(b.point[5], 78))
shape = "SQUARE"
cursorX, cursorY = (500 + 63) / 2, (400 + 78) / 2
fire(b, "OnDragStart")
assert(close(b.point[4], 63) and close(b.point[5], 78))
fire(b, "OnHide")
assert(not b:GetScript("OnUpdate") and close(ForeverFarmWatchDB.minimapAngle, 45))
b.parent = CreateFrame("Frame", "Drawer")
b:SetPoint("CENTER", b.parent, "CENTER", 0, 5)
fire(Minimap, "OnSizeChanged")
assert(b.point[2] == b.parent and b.point[5] == 5)
fire(b, "OnMouseDown")
fire(b, "OnClick")
assert(toggles == 2)
print("Farm Watch minimap launcher passed")
