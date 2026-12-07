-- Verify both directions against the installed route catalog through the real slash handler.
local ns = {}
SlashCmdList, StaticPopupDialogs = {}, {}
for _, name in ipairs({"VendorFarms", "Opportunities", "Routes", "EventRoutes", "FarmRoutes",
                       "Yield", "YieldLeveling", "YieldHighLevel", "FarmWatch"}) do
    assert(loadfile(name .. ".lua"))("ForeverFarmWatch", ns)
end
local tracked, opened, url
local box = {
    SetText = function(_, value) url = value end,
    SetFocus = function() end, HighlightText = function() end,
}
function StaticPopup_Show(key, _, _, address)
    StaticPopupDialogs[key].OnShow({data=address, GetEditBox=function() return box end})
end
ns.GetTrackedFarmTarget = function() return tracked end
ns.GetTrackedItemID = function() return tracked and tracked.itemID end
ns.OpenFarmWatchItem = function(id) opened = id end
local slash = SlashCmdList.FOREVERFARMWATCH
local base = "https://www.sundercore.com/economy/farms/"
slash("web")
assert(url == base)
for _, farm in ipairs(ns.GetFarmCatalog()) do
    tracked = farm
    local id = ns.GetFarmRoute(farm).id
    slash("web")
    assert(url == base .. "?route=" .. id)
    opened = nil
    slash(" ROUTE " .. id .. " ")
    assert(opened == farm.itemID, id)
end
tracked, opened = nil, nil
slash("route missing-farm")
assert(opened == nil)
slash("route wiry-swoops-by-bloodhoof-village")
assert(opened == 6889 and not tracked)
print("Farm Watch web guide passed")
