local _, ns = ...

-- Save the same calculation used in the payout window. Summaries are replaced by
-- original owner and run ID when the bank character collects a later receipt.
local fields = {
    "net", "knownNet", "coin", "auctionCopper", "vendorCopper", "lostDeposits",
    "bankAuctionCopper", "bankVendorCopper", "bankLostDeposits", "bankSoldUnits",
    "provisionalAuctionCopper", "provisionalVendorCopper", "provisionalLostDeposits",
    "bankProvisionalUnits", "bankProvisionalAuctionCopper", "bankProvisionalVendorCopper", "bankProvisionalLostDeposits",
    "provisionalUnits", "remainingUnits", "totalUnits", "unresolvedFeeEvents",
    "inTransitUnits", "bankHeldUnits", "ambiguous", "custodyUncertain", "uncertainSaleEvents",
    "unpricedSales", "bankLedgerIncomplete", "possibleLostDeposits",
}

function ns.ExportFarmRunPayouts()
    ns.ShareFarmRunHistory()
    local account, current = ns.GetFarmBankAccount()
    if not account then return end
    local hasRuns = false
    for _, char in pairs(account.characters) do
        if char.runs and #char.runs > 0 then hasRuns = true break end
    end
    if not hasRuns then return end
    local result = ns.GetFarmRunSettlements()
    local stamp = GetServerTime and GetServerTime() or time()
    for owner, rows in pairs(result.byOwner or { [current] = result.byRunID }) do
        local character = account.characters[owner]
        if character and character.runs then
            local ledger = result.meta.owners and result.meta.owners[owner] or result.meta
            local saved = {}
            for _, report in ipairs(character.runs) do
                local row = rows[report.runID]
                if row then
                    local item = { soldUnits = row.attributedUnits,
                        ledgerComplete = ledger.complete == true and not row.bankLedgerIncomplete }
                    for _, key in ipairs(fields) do item[key] = row[key] end
                    saved[report.runID] = item
                end
            end
            character.payouts = { version = 1, asOf = stamp, byRunID = saved }
        end
    end
end

local queued
function ns.QueueFarmPayoutExport()
    if queued then return end
    queued = true
    C_Timer.After(1, function()
        queued = nil
        ns.ExportFarmRunPayouts()
    end)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then ns.ExportFarmRunPayouts()
    else ns.QueueFarmPayoutExport() end
end)
