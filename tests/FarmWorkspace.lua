-- Run from the ForeverFarmWatch directory with lua tests/FarmWorkspace.lua.
local methods = {}
for _, name in ipairs({"SetColorTexture", "SetTexture", "SetTexCoord", "SetTextColor", "SetAllPoints", "SetWidth",
    "SetHeight", "SetBackdropColor", "SetBackdropBorderColor", "SetClampedToScreen", "SetMovable", "EnableMouse",
    "RegisterForDrag", "SetHighlightTexture", "StartMoving", "StopMovingOrSizing", "RegisterEvent",
    "UnregisterAllEvents", "ClearAllPoints", "Raise", "SetJustifyH", "SetJustifyV", "SetWordWrap"}) do
    methods[name] = function() end
end

local strata = { BACKGROUND = true, LOW = true, MEDIUM = true, HIGH = true,
    DIALOG = true, FULLSCREEN = true, FULLSCREEN_DIALOG = true, TOOLTIP = true }
function methods:SetFrameStrata(value) assert(strata[value], "Invalid frame strata: " .. tostring(value)) end
function methods:SetScript(key, fn) self.scripts[key] = fn end
function methods:SetPoint(...) self.point = {...} end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:SetScale(scale) self.scale = scale end
function methods:SetParent(parent) self.parent = parent end
function methods:GetName() return self.name end
function methods:SetText(value) self.text = value end
function methods:SetEnabled(value) self.enabled = value end
function methods:SetBackdrop(value) self.backdrop = value end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:SetShown(shown)
    if self.shown == shown then return end
    self.shown = shown
    local fn = self.scripts[shown and "OnShow" or "OnHide"]
    if fn then fn(self) end
end
function methods:Show() self:SetShown(true) end
function methods:Hide() self:SetShown(false) end

function CreateFrame(_, name, parent)
    local f = setmetatable({ name = name, parent = parent, scripts = {}, shown = true }, { __index = methods })
    if name then _G[name] = f end
    return f
end
function methods:CreateTexture() return CreateFrame("Texture", nil, self) end
function methods:CreateFontString() return CreateFrame("FontString", nil, self) end

UIParent = CreateFrame("Frame")
UIParent:SetSize(480, 285)
UISpecialFrames = {"OtherAddon"}
ForeverFarmWatchDB = { workspacePosition = { x = 2500, y = -1400 } }
local ns = { GetBankSellerIdentity = function() return "owner", "Farmer" end }
assert(loadfile("FarmWorkspace.lua"))("ForeverFarmWatch", ns)

local pages = {}
ns.CreateFarmHome = function(parent)
    local home = CreateFrame("Frame", nil, parent)
    home.Refresh = function() end
    pages.home = home
    return home
end
local openers = { next = "OpenNextFarm", craft = "OpenNextCraft", farms = "OpenFarmBrowser", runs = "OpenRunJournal", mail = "OpenFarmBankMail" }
for key, method in pairs(openers) do
    ns[method] = function()
        if not pages[key] then
            local panel = CreateFrame("Frame", nil, UIParent)
            panel:Hide()
            local close = CreateFrame("Button", nil, panel)
            ns.DockFarmPanel(key, panel, close)
            assert(panel.parent == ForeverFarmWatchWorkspace.content and not close:IsShown())
            pages[key] = panel
        end
        ns.ActivateFarmWorkspacePage(key)
        pages[key]:Show()
    end
end

local function assertPage(key)
    assert(ForeverFarmWatchWorkspace:IsShown())
    for pageKey, frame in pairs(pages) do
        assert(frame:IsShown() == (pageKey == key), "Unexpected page visibility for " .. pageKey)
    end
    for navKey, button in pairs(ForeverFarmWatchWorkspace.nav) do
        assert(button.marker:IsShown() == (navKey == key))
    end
end

ns.ToggleFarmWorkspace()
local window = ForeverFarmWatchWorkspace
assertPage("home")
local function fitsScreen()
    local scale = window.scale
    local dx, dy = window.point[4] * scale, window.point[5] * scale
    assert(scale > 0 and scale <= 1)
    assert(math.abs(dx) + window.width * scale / 2 <= UIParent.width / 2 + 0.01)
    assert(math.abs(dy) + window.height * scale / 2 <= UIParent.height / 2 + 0.01)
end
fitsScreen()
UIParent:SetSize(320, 210)
window.scripts.OnEvent(window, "DISPLAY_SIZE_CHANGED")
fitsScreen()

for _, key in ipairs({"next", "craft", "farms", "runs", "mail", "runs"}) do
    window.nav[key].scripts.OnClick(window.nav[key])
    assertPage(key)
end
assert(#UISpecialFrames == 2 and UISpecialFrames[1] == "OtherAddon" and UISpecialFrames[2] == window:GetName())

ForeverFarmWatchPayoutFrame = CreateFrame("Frame", nil, UIParent)
ForeverFarmWatchRunFrame = CreateFrame("Frame", nil, UIParent)
ns.OpenFarmBankMail() -- Bank mail button on the payout detail.
assertPage("mail")
assert(not ForeverFarmWatchPayoutFrame:IsShown() and not ForeverFarmWatchRunFrame:IsShown())
ForeverFarmWatchPayoutFrame:Show()
ForeverFarmWatchRunFrame:Show()
_G[UISpecialFrames[2]]:Hide() -- Escape targets the shell.
assert(not window:IsShown() and not ForeverFarmWatchPayoutFrame:IsShown() and not ForeverFarmWatchRunFrame:IsShown())
for _, frame in pairs(pages) do assert(not frame:IsShown()) end
ns.ToggleFarmWorkspace()
assertPage("mail")

-- Exercise the real Next craft page through the sidebar, including bag updates and opening a material route.
local dock = ns.DockFarmPanel
ns.DockFarmPanel = function(key, frame, close)
    dock(key, frame, close)
    pages[key] = frame
end
assert(loadfile("NextCraftView.lua"))("ForeverFarmWatch", ns)
assert(loadfile("Routes.lua"))("ForeverFarmWatch", ns)
ns.SetCraftPin = function(recipe)
    ns.GetCharacterSettings().craftPin = recipe and {spellID=recipe.s}
    ns.RefreshCraftPinButton()
end
local craft = { recipe={s=8791, i=7058, n="Crimson Silk Vest"}, difficulty="Orange", status="Materials needed", rows={
    {name="Bolt of Silk Cloth", have=3, need=4, action="Farm 4 Silk Cloth", routeID=4306},
} }
local bagRecipe = { recipe={s=3839, i=4305, n="Bolt of Silk Cloth"}, difficulty="Gray", status="Bags cover 19 crafts", rows={
    {name="Silk Cloth", have=77, need=4, action="In bags"},
} }
local result = { rank=153, maximum=225, all={craft,bagRecipe}, ready={bagRecipe}, skill={craft} }
ns.GetTailoringCrafts = function() return result end
C_Timer = { After=function(_, fn) fn() end }
window.nav.craft.scripts.OnClick()
assertPage("craft")
local card = pages.craft
assert(card.detail.name.text=="Crimson Silk Vest" and card.detail.rows[1].count.text=="3 / 4")
card.detail.pin.scripts.OnClick()
assert(card.detail.pin.text=="Unpin craft" and ns.GetCharacterSettings().craftPin.spellID==8791)
card.detail.pin.scripts.OnClick()
assert(card.detail.pin.text=="Pin craft" and not ns.GetCharacterSettings().craftPin)
local route = card.detail.rows[1].route
local opened
ns.OpenFarmWatchItem = function(id) opened=id end
assert(route:IsShown())
route.scripts.OnClick(route)
assert(opened==4306)
craft.rows[1] = {name="Bolt of Silk Cloth", have=4, need=4, action="In bags"}
card.scripts.OnEvent(card, "BAG_UPDATE_DELAYED")
assert(card.detail.rows[1].count.text=="4 / 4" and not route:IsShown())
card.filters[2].scripts.OnClick()
assert(card.detail.name.text=="Bolt of Silk Cloth")
ns.GetTailoringCrafts = function() return nil, "Waiting for your carried bags." end
card.scripts.OnEvent(card, "BAG_UPDATE_DELAYED")
assert(card.empty.text=="Waiting for your carried bags." and not card.detail:IsShown())
print("Farm workspace passed")
