-- From the addon directory: lua tests/RouteForecast.lua
local client = dofile("tests/support/TrackerClient.lua")
local ns, farm = client.ns, client.farms[3182]
for _, file in ipairs({ "RunSettlement", "RunPayouts", "RunJournal" }) do
    assert(loadfile(file .. ".lua"))("ForeverFarmWatch", ns)
end
local receipts, costs = {}, {}
ns.GetFarmCarriedStock = function() return {} end
ns.GetRunLedgerEvents = function() return receipts, { available = true, complete = true } end
ns.GetFarmPostingCosts = function() return costs end
ns.RefreshFarmBankMailIfShown = function() end
ns.ShareFarmRunHistory = function() end
C_Timer.After = function(_, callback) callback() end
UISpecialFrames = {}
local level = 37
UnitLevel = function() return level end
local loot = {
    [1081] = { "Crisp Spider Meat", 12, 50 },
    [3174] = { "Spider Ichor", 10, 18 },
    [1475] = { "Small Venom Sac", 4, 113 },
    [3931] = { "Poisoned Spider Fang", 4, 185, true },
    [14559] = { "Prospector's Sash", 2, 299 },
    [5601] = { "Hatched Egg Sac", 1, 22, true },
    [248685] = { "Waylaid Crate: Apprentice Curiosities", 1, 274 },
}
local asks, rate = {}, 0.5
for id, row in pairs(loot) do if not row[4] then asks[id] = row[3] end end
C_Item = { GetItemInfo = function(id)
    if type(id) == "string" then id = tonumber(id:match("item:(%d+)")) end
    local row = loot[id]
    if row then
        return row[1], nil, row[4] and 0 or 1, nil, nil, nil, nil, nil, nil, nil, row[3], nil, nil, 0
    end
end }
TSM_API = { GetCustomPriceValue = function(expression, itemString)
    local id = tonumber(itemString:match("^i:(%d+)$"))
    if expression == "DBMinBuyout" then return asks[id] end
    if expression == "DBRegionSaleRate * 1000 + 1" and rate then return rate * 1000 + 1 end
end }
TSM_API.ToItemString = function(link) return "i:" .. link:match("item:(%d+)") end
local function near(actual, expected)
    assert(actual and math.abs(actual - expected) < 0.0001, tostring(actual) .. " vs " .. tostring(expected))
end
local duration = 1203.065
local first = ns.StartRouteRun(farm)
assert(not first.estimatedPerHour and not first.openingSales)
for id, row in pairs(loot) do
    ns.RecordRouteLoot(id, row[2], ("|Hitem:%d|h[%s]|h"):format(id, row[1]))
end
client.clock = client.clock + duration
first = ns.StopRouteRun()
assert(first.totalUnits == 34 and #first.items == 7 and first.grossValue == 2866)
assert(not ns.GetRouteHistoryForecast(6889))
local forecast = ns.GetRouteHistoryForecast(3182)
near(forecast.perHour, 2866 * 3600 / duration)
near(forecast.sale.perHour, (762 + (2866 - 762) * 0.95 * 0.5) * 3600 / duration)
assert(forecast.priced == 7 and forecast.eligible == 7 and forecast.runs == 1)
assert(forecast.basis == "Past runs at this level")
-- The normal route details window reprices the preview separately from cash.
ns.OpenRouteRun(farm)
local panel = ForeverFarmWatchRunFrame
assert(panel.forecast:GetText():find("85s 76c", 1, true))
assert(panel.cash:GetText():find("0/34 sold", 1, true))
local saleAt = first.finishedAt + 1
local receipt = { key = "vendor-fangs", kind = "vendor", time = saleAt,
    itemID = 3931, itemString = "i:3931", stackSize = 4, quantity = 4, netCopper = 740 }
receipts[1] = receipt
costs[receipt] = { vendorAt = saleAt, stockBefore = 4 }
ns.OnFarmPostingCostsChanged()
assert(panel.cash:GetText():find("Confirmed 7s 40c · 4/34 sold · 30 awaiting sale match", 1, true), panel.cash:GetText())
assert(panel.cashRate:GetText() == ns.FormatPayoutMoney(740 * 3600 / duration))
-- A changed ask moves the gross forecast, without repricing the saved haul.
asks[1081] = 100
rate = nil
panel.reprice.scripts.OnClick(panel.reprice)
assert(panel.forecast:GetText():find(ns.FormatPayoutMoney(3466 * 3600 / duration), 1, true))
assert(panel.cashRate:GetText() == ns.FormatPayoutMoney(740 * 3600 / duration))
assert(panel.expected:GetText() == "—")
panel:Hide()
local nextRun = ns.StartRouteRun(farm)
near(nextRun.estimatedPerHour, 3466 * 3600 / duration)
assert(nextRun.estimateRuns == 1 and nextRun.estimateBasis == forecast.basis)
near(nextRun.estimateElapsed, duration)
assert(nextRun.openingSales.partial and not nextRun.openingSales.perHour)
near(nextRun.openingSales.knownPerHour, 762 * 3600 / duration)
asks[1081] = nil
local partial = ns.GetRouteHistoryForecast(3182)
assert(partial.partial and not partial.perHour and partial.priced == 6)
near(partial.knownPerHour, 2266 * 3600 / duration)
assert(ns.GetActiveRouteRun().estimatedPerHour == nextRun.estimatedPerHour)
-- Even a dry run contributes its time. Prefer the current level's sample if available.
client.clock = client.clock + 600
local second = ns.StopRouteRun()
near(second.estimatedPerHour, nextRun.estimatedPerHour)
asks[1081] = 50
local combined = ns.GetRouteHistoryForecast(3182)
near(combined.perHour, 2866 * 3600 / (duration + 600))
level = 38
assert(ns.GetRouteHistoryForecast(3182).basis == "Past runs at all levels")
ns.StartRouteRun(farm)
ns.RecordRouteCoin(9)
client.clock = client.clock + 30
ns.StopRouteRun()
local newLevel = ns.GetRouteHistoryForecast(3182)
assert(newLevel.runs == 1 and newLevel.perHour == 1080 and newLevel.sale.perHour == 1080)
-- A later auction and confirmed relisting fee settle the repeat run at its
-- actual farming duration. An updated quote must only change the next preview.
level, rate = 37, 0.5
local repeatRun = ns.StartRouteRun(farm)
local openingGross, openingSales = repeatRun.estimatedPerHour, repeatRun.openingSales.perHour
client.clock = client.clock + 2
ns.RecordRouteLoot(3931, 1, "|Hitem:3931|h[Poisoned Spider Fang]|h")
client.clock = client.clock + 598
repeatRun = ns.StopRouteRun()
ns.OpenRouteRun(farm)
assert(panel.expected:GetText() == ns.FormatPayoutMoney(openingGross))
assert(panel.cash:GetText():find("0/1 sold", 1, true))
local t = repeatRun.finishedAt
local expired = { key = "fang-expiry", kind = "expired", time = t + 7201,
    itemID = 3931, itemString = "i:3931", quantity = 1, stackSize = 1 }
local auction = { key = "fang-sale", kind = "auction", time = t + 11200,
    itemID = 3931, itemString = "i:3931", quantity = 1, stackSize = 1, netCopper = 200 }
receipts[2], receipts[3] = expired, auction
costs[expired] = { postedAt = t + 1, lostDeposit = 5, stockBefore = 1 }
costs[auction] = { postedAt = t + 7250, stockBefore = 1 }
asks[1081] = 150
panel.reprice.scripts.OnClick(panel.reprice)
ns.OnFarmPostingCostsChanged()
local paid = ns.GetFarmRunSettlements().byRunID
assert(paid[repeatRun.runID].net == 195 and paid[repeatRun.runID].remainingUnits == 0)
assert(paid[first.runID].net == 740 and paid[first.runID].remainingUnits == 30)
assert(panel.cashRate:GetText() == "11s 70c" and panel.cash:GetText():find("1/1 sold", 1, true))
assert(panel.expected:GetText() == ns.FormatPayoutMoney(openingGross))
near(ns.GetRouteRunReport(3182).openingSales.perHour, openingSales)
for _, saved in ipairs(ns.GetRouteRunHistory(3182)) do
    if saved.runID == first.runID then assert(not saved.estimatedPerHour and saved.grossValue == 2866) end
end
print("Stonetalon forecast, fresh and missing prices, frozen openings, and timed level samples passed")
