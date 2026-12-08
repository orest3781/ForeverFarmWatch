local client = { combat = false, clock = 1000, units = {}, plates = {} }
local frames, methods = {}, {}
local function mutable(frame)
    assert(not (client.combat and frame.protected), "protected layout or action changed during combat")
end
function CreateFrame(_, name, parent, template)
    local f = setmetatable({ scripts = {}, events = {}, attrs = {}, children = {}, shown = true },
        { __index = methods })
    if parent then parent.children[#parent.children + 1] = f end
    if template == "SecureActionButtonTemplate" then
        assert(not client.combat)
        f.protected, parent.protected = true, true
    end
    frames[#frames + 1] = f
    if name then f.name = name; _G[name] = f end
    return f
end
function methods:CreateTexture() return CreateFrame() end
function methods:CreateFontString() return CreateFrame() end
function methods:SetAttribute(key, value) mutable(self); self.attrs[key] = value end
function methods:SetScript(key, fn) self.scripts[key] = fn end
function methods:RegisterEvent(e) self.events[e] = true end
function methods:UnregisterEvent(e) self.events[e] = nil end
function methods:UnregisterAllEvents() self.events = {} end
function methods:Show() mutable(self); self.shown = true end
function methods:Hide() mutable(self); self.shown = false end
function methods:SetShown(v) if v then self:Show() else self:Hide() end end
function methods:IsShown() return self.shown end
function methods:SetText(v) self.text = v end
function methods:GetText() return self.text end
function methods:GetName() return self.name end
function methods:GetStringHeight() return 12 end
function methods:SetPoint(...) mutable(self); self.point = {...} end
function methods:ClearAllPoints() mutable(self) end
function methods:SetSize(w, h) mutable(self); self.width, self.height = w, h end
function methods:SetWidth(w) mutable(self); self.width = w end
function methods:SetHeight(h) mutable(self); self.height = h end
function methods:GetWidth() return self.width end
function methods:GetLeft() return self.left or 30 end
function methods:GetRight() return self:GetLeft() + self.width end
function methods:GetTop() return 550 end
function methods:GetEffectiveScale() return 1 end
function methods:SetTexture(file) self.file, self.unit = file, nil end
for _, method in ipairs({ "SetFrameStrata", "SetClampedToScreen", "SetMovable", "SetBackdrop",
    "SetBackdropColor", "SetBackdropBorderColor", "RegisterForDrag", "RegisterForClicks",
    "SetTexCoord", "SetJustifyH", "SetWordWrap", "SetTextColor", "SetEnabled", "SetHighlightTexture",
    "EnableMouse", "SetAllPoints" }) do
    methods[method] = function() end
end
function client.fire(event, ...)
    for _, f in ipairs(frames) do
        if f.events[event] then f.scripts.OnEvent(f, event, ...) end
    end
end
local secret = {}
function GetTime() return client.clock end
function GetServerTime() return 1796000000 + math.floor(client.clock) end
function UnitLevel() return 36 end
function UnitGUID(token)
    local u = client.units[token]
    if type(u) == "string" then return u end
    if u then return u.secret and secret or "Creature-0-1-2-3-" .. u.id .. "-1234" end
end
function UnitIsDeadOrGhost(token) return client.units[token].dead end
function SetPortraitTexture(texture, token) texture.unit = token end
function issecretvalue(value) return value == secret end
function InCombatLockdown() return client.combat end
function wipe(t) for k in pairs(t) do t[k] = nil end end
C_NamePlate = { GetNamePlates = function() return client.plates end }
C_Timer = { NewTicker = function() return { Cancel = function() end } end }
UIParent = CreateFrame("Frame")
UIParent.width = 1000
local ns = {}
for _, f in ipairs({ "VendorFarms", "Opportunities", "Prices", "Routes", "EventRoutes", "FarmRoutes",
    "Yield", "YieldLeveling", "YieldHighLevel", "Runs", "SalesSources", "SaleEstimates",
    "FarmLocation", "CampDiscovery", "RunEvents", "MapLocations", "FarmTargets", "Darkmoon", "Tracker", "RunView" }) do
    assert(loadfile(f .. ".lua"))("ForeverFarmWatch", ns)
end
ns.CanShowFarmMap = function() return true end
local farms = {}
for _, farm in ipairs(ns.GetFarmCatalog()) do farms[farm.itemID] = farm end
client.ns, client.farms = ns, farms
return client
