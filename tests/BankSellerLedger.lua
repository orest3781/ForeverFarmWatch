-- Run from ForeverFarmWatch with lua tests/BankSellerLedger.lua.
local ns, character, personal, region = {}, "Farmer", {}, 1
function UnitName() return character, "Oak" end
function UnitFactionGroup() return "Horde" end
function GetRealmName() return "Normal" end
function GetCurrentRegion() return region end
function CreateFrame() return {RegisterEvent = function() end, SetScript = function() end} end
function ns.GetCharacterSettings()
    personal[character] = personal[character] or {}
    return personal[character]
end
local function loadAddonFile(name) assert(loadfile(name .. ".lua"))("ForeverFarmWatch", ns) end
for _, file in ipairs({"RunSalesLedger", "RunDeposits", "RunNativeReturns", "BankSellerLedger", "BankAccount"}) do
    loadAddonFile(file)
end
local prefix = "r@Normal@internalData@"
local saleHeader = "itemString,stackSize,quantity,price,otherPlayer,player,time,source"
local returnHeader = "itemString,stackSize,quantity,player,time"
TradeSkillMasterDB = {
    [prefix .. "csvSales"] = saleHeader, [prefix .. "csvExpired"] = returnHeader, [prefix .. "csvCancelled"] = returnHeader,
}
local function addLostDeposit(copper)
    ns.GetRunPostingReceipts()[7] = { auctionID = 7, itemID = 9, itemString = "i:9", quantity = 1, postedAt = 20,
        outcomeAt = 50, outcome = "expired", verified = true, deposit = copper }
end
local function check(key, sale, fee)
    local bundle = ns.GetBankSellerLedger(key)
    local revenue, losses, returns = 0, 0, 0
    for _, event in ipairs(bundle.events) do
        if event.kind == "auction" then revenue = revenue + event.netCopper end
        if event.kind == "expired" then
            losses = losses + assert(bundle.postingCosts[event].lostDeposit)
            returns = returns + 1
        end
    end
    assert(revenue == sale and losses == fee and returns == 1)
end

local farmer = ns.GetBankSellerIdentity()
addLostDeposit(7)
character = "Bank"
local bank = ns.GetBankSellerIdentity()
addLostDeposit(11) -- Same native auction ID, different seller and fee.
character = "Farmer"
TradeSkillMasterDB[prefix .. "csvSales"] = saleHeader .. "\ni:9,1,1,31,Buyer,Farmer Oak,100,Auction"
    .. "\ni:9,1,2,31,Buyer,Bank Oak,100,Auction"
TradeSkillMasterDB[prefix .. "csvExpired"] = returnHeader .. "\ni:9,1,1,Bank Oak,50"
check(bank, 62, 11)
check(farmer, 31, 7)

TradeSkillMasterDB[prefix .. "csvSales"] = saleHeader
loadAddonFile("RunSalesLedger")
loadAddonFile("BankSellerLedger")
check(bank, 62, 11) -- TSM trimmed a row previously viewed on the farmer.
assert(#ns.GetBankSellerLedger("Normal|Horde|Unknown Oak").events == 0)
region = 2
assert(#ns.GetBankSellerLedger(bank).events == 0)
print("Bank seller ledger passed")
