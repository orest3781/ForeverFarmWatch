-- Run from ForeverFarmWatch with lua tests/BankMail.lua. No game functions are called.
local ns, account = {}, { characters = {} }
local farmer, bank = "Holly Harvest", "Copper Vault"
local character, clock = farmer, 2000000000
local driver, hooks, outbox, letters, bags = nil, {}, {}, {}, {}

function ns.GetFarmBankAccount()
    account.characters[character] = {name = character}
    return account, character
end
function ns.GetBankSellerIdentity() return character, character, "Normal", "Horde" end
function ns.FarmBankOwnerKey(name) return name end
function GetServerTime() return clock end
function GetRealmName() return "Normal" end
function CreateFrame()
    driver = {RegisterEvent = function() end, SetScript = function(self, _, fn) self.onEvent = fn end}
    return driver
end
function hooksecurefunc(name, fn) hooks[name] = fn end
for _, name in ipairs({"SendMail", "TakeInboxItem", "AutoLootMailItem", "ReturnInboxItem", "DeleteInboxItem"}) do
    _G[name] = function() end
end
local function fire(event) driver:onEvent(event) end
local function item(id, count, suffix)
    return { id = id, count = count, key = "i:" .. id .. (suffix or "") }
end
local function info(v) if v then return "Item " .. v.id, v.id, 1, v.count end end
local function link(v) return v and v.key end
TSM_API = {ToItemString = function(s) return s end}
function GetInboxNumItems() return #letters, #letters end
function GetInboxHeaderInfo(i)
    local letter, slots = letters[i], 0
    for _ in pairs(letter.items) do slots = slots + 1 end
    return nil, nil, letter.sender, letter.subject, 0, 0, (letter.ends - clock)/86400, slots, nil, letter.returned
end
function GetInboxItem(i, slot) return info(letters[i].items[slot]) end
function GetInboxItemLink(i, slot) return link(letters[i].items[slot]) end
function GetSendMailItem(slot) return info(outbox[slot]) end
function GetSendMailItemLink(slot) return link(outbox[slot]) end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 12 or 0 end,
    GetContainerItemID = function(_, slot) return bags[slot] and bags[slot].id end,
    GetContainerItemInfo = function(_, slot)
        local v = bags[slot]
        if v then return {hyperlink = link(v), stackCount = v.count} end
    end,
}
local function login(owner)
    character = owner
    assert(loadfile("BankMail.lua"))("ForeverFarmWatch", ns)
    assert(loadfile("MailReview.lua"))("ForeverFarmWatch", ns)
    fire("PLAYER_LOGIN")
    fire("MAIL_SHOW")
end
local function submit(subject, items)
    outbox = items
    hooks.SendMail(bank, subject, "")
end
local function send(subject, items)
    submit(subject, items)
    fire("MAIL_SEND_SUCCESS")
    fire("MAIL_SEND_SUCCESS")
end
local function letter(subject, items, sent, returned)
    return { subject = subject, items = items, ends = sent + 30*86400,
        sender = returned and bank or farmer .. "-Normal", returned = returned }
end
local function quantity(id, received, who)
    local n = 0
    for _, r in ipairs(ns.GetBankMailTransfers()) do
        if r.itemID == id and (r.receivedAt ~= nil) == received and (not who or r.receiveOwner == who) then
            n = n + r.quantity
        end
    end
    return n
end

login(farmer)
submit("failed", {item(7, 1)})
fire("MAIL_SUCCESS")
fire("MAIL_FAILED")
fire("MAIL_SEND_SUCCESS")
assert(#ns.GetBankMailTransfers() == 0)
send("route", {item(7, 4), item(7, 2), item(55, 1, ":84")})
assert(quantity(7, false) == 6 and not ns.GetBankMailTransfers()[1].ownedRecipient)
local sent = clock
clock = clock + 3
letters, bags = {letter("route", {item(7, 4), item(7, 2), item(55, 1, ":84")}, sent)}, {item(7, 3)}
login(bank)
local review = ns.GetFarmMailLetters(true)
assert(#review==1 and review[1].status=="Seen in inbox" and review[1].remaining==7 and #review[1].items==2)
assert(ns.GetFarmMailVisit().matched==1 and ns.GetFarmMailVisit().collected==0)
fire("MAIL_INBOX_UPDATE")
assert(ns.GetFarmMailVisit().matched==1)
hooks.TakeInboxItem(1, 1)
fire("MAIL_SUCCESS")
assert(quantity(7, true) == 0)
letters[1].items[1], bags[1].count = nil, 7
fire("BAG_UPDATE_DELAYED")
assert(quantity(7, true) == 4 and quantity(55, true) == 0)
review = ns.GetFarmMailLetters(true)
assert(#review==1 and review[1].collected==4 and review[1].remaining==3 and ns.GetFarmMailVisit().collected==4)
fire("MAIL_CLOSED")
assert(ns.GetFarmMailLetters(true)[1].status=="Pickup unverified" and ns.GetFarmMailLetters(true)[1].lastSeenAt)
assert(account.mail.lastVisits[bank].matched==1 and account.mail.lastVisits[bank].collected==4)
for _, row in ipairs(ns.GetBankMailTransfers()) do
    if row.receivedAt then assert(row.stockBefore == 3 and row.receiveOwner == bank) end
end
login(bank)
hooks.TakeInboxItem(1, 2)
fire("MAIL_FAILED")
assert(quantity(7, true) == 4)
hooks.AutoLootMailItem(1)
letters = {}
bags[1].count, bags[2] = 9, item(55, 1, ":84")
fire("MAIL_INBOX_UPDATE")
assert(quantity(7, true) == 6 and quantity(55, true) == 1)
assert(#ns.GetFarmMailLetters(true)==0 and ns.GetFarmMailLetters(false)[1].status=="Collected")
assert(ns.GetFarmMailVisit().collected==3)

-- A closed mailbox can still receive its outstanding send acknowledgement.
login(farmer)
submit("returned", {item(9, 8)})
fire("MAIL_CLOSED")
clock = clock + 1
fire("MAIL_SEND_SUCCESS")
assert(quantity(9, false) == 8)
letters, bags = {letter("Returned: returned", {item(9, 8)}, clock, true)}, {}
fire("MAIL_SHOW")
assert(ns.GetFarmMailLetters(true)[1].status=="Return in inbox")
hooks.AutoLootMailItem(1)
letters, bags = {}, {item(9, 8)}
fire("MAIL_INBOX_UPDATE")
assert(quantity(9, true, farmer) == 8)
assert(ns.GetFarmMailLetters(false)[1].status=="Returned" and ns.GetFarmMailVisit().returned==8)

-- Two letters share both header and expiry. The first can be identified
-- even though a partial pickup makes its remainder identical to its neighbor.
sent = clock
send("TSM", {item(107, 4), item(111, 2)})
send("TSM", {item(111, 2)})
clock = clock + 3
letters = {letter("TSM", {item(107, 4), item(111, 2)}, sent), letter("TSM", {item(111, 2)}, sent)}
bags = {}
login(bank)
hooks.TakeInboxItem(1, 1)
letters[1].items[1], bags[1] = nil, item(107, 4)
fire("MAIL_INBOX_UPDATE")
assert(quantity(107, true) == 4 and quantity(111, true) == 0)
hooks.AutoLootMailItem(1)
table.remove(letters, 1)
bags[2] = item(111, 2)
fire("MAIL_SUCCESS")
assert(quantity(111, true) == 0) -- one of two indistinguishable parcels

-- All three identical transfers resolve together after three whole-letter
-- pickup actions, matching inbox decrements, and exact bag increases.
letters, bags = {}, {}
login(farmer)
sent = clock
for i = 1, 3 do send("bulk", {item(301, 5)}) end
clock = clock + 2
bags = {item(301, 3)}
for i = 1, 3 do letters[i] = letter("bulk", {item(301, 5)}, sent) end
login(bank)
assert(ns.GetFarmMailVisit().matched==0)
for i = 1, 3 do
    hooks.AutoLootMailItem(1)
    table.remove(letters, 1)
    bags[1].count = bags[1].count + 5
    fire("MAIL_INBOX_UPDATE")
    if i < 3 then assert(quantity(301, true) == 0) end
end
assert(quantity(301, true) == 15 and quantity(301, false) == 0)
assert(ns.GetFarmMailVisit().matched==3 and ns.GetFarmMailVisit().collected==15)
local baselines, lastSend, lastPickup = {}, 0, 0
for _, row in ipairs(ns.GetBankMailTransfers()) do
    if row.itemID == 301 then
        assert(row.sentOrder > lastSend and row.receivedOrder > lastPickup and row.partOrder == 1)
        lastSend, lastPickup = row.sentOrder, row.receivedOrder
        baselines[#baselines + 1] = row.stockBefore
    end
end
assert(baselines[1] == 3 and baselines[2] == 8 and baselines[3] == 13)
for _, p in pairs(account.mail.parcels) do assert(p.subject == nil and p.body == nil and p.subjectKey) end
-- Capture only independently readable carried stock, preserving variants. Test
-- a composer that moves the attachments out of the bag before SendMail.
clock = clock + 60
letters, bags = {}, {item(2589, 8), item(25, 1, ":84")}
login(farmer)
local stock = ns.GetFarmCarriedStock()
assert(stock["i:2589"] == 8 and stock["i:25:84"] == 1)
local loc = {IsBagAndSlot = function() return true end, GetBagAndSlot = function() return 0, 1 end}
assert(ns.GetFarmCarriedStockForPost(loc, "i:2589") == 8)
assert(ns.GetFarmCarriedStockForPost(loc, "i:25:84") == nil)
bags[1] = item(2589, 3)
send("Verified stack", {item(2589, 5)})
local p = account.mail.parcels[account.mail.sequence]
assert(p.items["i:2589"].sendStockBefore == 8)
local slotCount = C_Container.GetContainerNumSlots
C_Container.GetContainerNumSlots = function() return 0 end
assert(ns.GetFarmCarriedStock() == nil)
C_Container.GetContainerNumSlots = slotCount
print("Bank mail capture passed")
