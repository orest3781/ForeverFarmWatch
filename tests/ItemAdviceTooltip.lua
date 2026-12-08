-- Run from ForeverFarmWatch with lua tests/ItemAdviceTooltip.lua.
local function tooltip(name)
    local t = { name = name, scripts = {}, rows = {}, shown = true }
    function t:GetName() return self.name end
    function t:HasScript() return true end
    function t:HookScript(event, fn) self.scripts[event] = fn end
    function t:GetPrimaryTooltipData() return self.primary end
    function t:GetItem() return "Mock", self.link end
    function t:GetOwner() return self.owner end
    function t:NumLines() return #self.rows end
    function t:IsShown() return self.shown end
    function t:IsForbidden() return self.forbidden end
    function t:AddLine(text)
        table.insert(self.rows, text)
        local n = #self.rows
        _G[name .. "TextLeft" .. n] = {GetText = function() return self.rows[n] end}
    end
    function t:clear()
        if self.scripts.OnTooltipCleared then self.scripts.OnTooltipCleared(self) end
        self.rows = {}
        self:AddLine("Mock item")
    end
    t:clear()
    return t
end

local callback, reads, lastKey, lastContext, pendingLoad, missing = nil, 0
local function answer(key, context)
    reads, lastKey, lastContext = reads + 1, key, context
    if not missing then return "Try AH", "AH 1g each" end
end
GameTooltip, ItemRefTooltip = tooltip("MockGameTip"), tooltip("MockRefTip")
local tip = GameTooltip
Enum = { TooltipDataType = { Item = 0 }, TooltipDataLineType = { SellPrice = 11 } }
TooltipDataProcessor = {AddTooltipPostCall = function(kind, fn) assert(kind == 0); callback = fn end}
geterrorhandler = function() return error end
local secret = {}
issecretvalue = function(v) return v == secret end
ITEM_SOULBOUND, ITEM_CONJURED, ITEM_STARTS_QUEST = "Soulbound", "Conjured Item", "Starts a Quest"
local link, id = "|cff80ff80|Hitem:15250:0:0:0:0:0:-12:7|h[Variant]|h|r", 15250
local row = { itemID = id, hyperlink = link, stackCount = 1, isBound = false, hasNoValue = false }
local quest = {}
local location = {GetBagAndSlot = function() return 0, 4 end, IsBagAndSlot = function() return true end}
ItemLocation = { CreateFromBagAndSlot = function(_, b, s) assert(b == 0 and s == 4); return location end }
C_Container = {
    GetContainerItemInfo = function(b, s) assert(b == 0 and s == 4); return row end,
    GetContainerItemQuestInfo = function() return quest end,
    GetContainerItemDurability = function() return 20, 35 end,
}
C_Item = { GetItemLocation = function() return location end, IsItemDataCachedByID = function() return not missing end }
C_AuctionHouse = {IsSellItemValid = function(loc, post)
    assert(loc == location and post == false)
    callback(tip, tip.primary) -- The native auctionability lookup can trigger another callback.
    return false
end}
Item = {CreateFromItemID = function(_, value)
    assert(value == id)
    return {ContinueOnItemLoad = function(_, fn) pendingLoad = fn end}
end}
local stock
local function pinned(itemID)
    if stock and itemID == id then return "Azure Silk Cloak", 2, stock end
end
local prizeStock
local function reserved(itemID)
    if prizeStock and itemID==id then return "Lesser Darkmoon Prize",5,prizeStock end
end
local function loadHooks() assert(loadfile("ItemAdviceTooltip.lua"))("ForeverFarmWatch", {GetItemSaleAdvice = answer, PinnedReagent=pinned, DarkmoonReserved=reserved}) end
loadHooks()
local data = {id = id, hyperlink = link, lines = {{type = 11, price = 157}}}
tip.primary, tip.link = data, link
-- Native bag buttons and Baganator's live container both call SetBagItem.
tip.processingInfo = {getterName="GetBagItem", getterArgs={0, 4}}
callback(tip, data)
assert(reads == 1 and lastKey == link and #tip.rows == 2)
assert(lastContext.bag == 0 and lastContext.slot == 4 and lastContext.location == location)
assert(lastContext.bound == false and lastContext.damaged and lastContext.auctionable == false)
assert(lastContext.vendorCopper == 157 and tip.rows[2]:find("Try AH", 1, true))
callback(tip, data)
assert(reads == 1 and #tip.rows == 2)
tip:clear()
callback(tip, data)
assert(reads == 2 and #tip.rows == 2)
-- A rebuild can reuse the data object and the same number of native lines.
tip.rows = {}
tip:AddLine("Item name"); tip:AddLine("Changed native row")
callback(tip, data)
assert(reads == 3 and #tip.rows == 3)
-- Rich panels may also append foreign rows after this one.
tip:AddLine("Foreign addon note"); callback(tip, data)
assert(reads == 3 and #tip.rows == 4)
stock = 2
tip:clear(); callback(tip, data)
assert(tip.rows[2]:find("Keep") and tip.rows[2]:find("Azure Silk Cloak") and not tip.rows[2]:find("Try AH"))
stock = 5
tip:clear(); callback(tip, data)
assert(tip.rows[2]:find("Try AH (spare)",1,true) and tip.rows[2]:find("3 spare"))
tip:clear(); tip.processingInfo = {getterName="GetHyperlink", getterArgs={link}}
callback(tip, data)
assert(not tip.rows[2]:find("Azure Silk Cloak"))
stock = nil
tip.processingInfo = {getterName="GetBagItem",getterArgs={0,4}}
prizeStock=3
tip:clear(); callback(tip,data)
assert(tip.rows[2]:find("Keep",1,true) and tip.rows[2]:find("Lesser Darkmoon Prize",1,true))
prizeStock=nil

tip:clear()
quest.questID, row.isBound, row.hasNoValue, row.stackCount = 99, true, true, 8
data.lines[2] = {leftText = ITEM_CONJURED}
callback(tip, data)
assert(lastContext.bound and lastContext.quest and lastContext.noValue and lastContext.conjured)
assert(lastContext.vendorCopper == nil)
-- A changed slot is no longer proof of the displayed item.
tip:clear(); row.itemID = 123; callback(tip, data); assert(#tip.rows == 1); row.itemID = id

tip:clear(); tip.processingInfo = {getterName="GetInventoryItem", getterArgs={"player", 16}}
callback(tip, data); assert(lastContext.equipped)
-- Baganator cached-alt links and chat links have no evidence of local bag state.
tip:clear(); tip.processingInfo = {getterName="GetHyperlink", getterArgs={link}}
callback(tip, data)
assert(lastKey == link and lastContext.bag == nil and lastContext.bound == nil)
ITEM_ACCOUNTBOUND_UNTIL_EQUIP = "Warbound until equipped"
data.lines[2] = {leftText = ITEM_ACCOUNTBOUND_UNTIL_EQUIP}
tip:clear(); callback(tip, data)
assert(lastContext.accountBound and lastContext.bound)
tip:clear(); tip.processingInfo = nil; data.guid = "Item-guid"; callback(tip, data)
assert(lastContext.location == location)
local ref = ItemRefTooltip
ref.primary = {id=id}; ref.link = "item:111"
callback(ref, ref.primary)
assert(lastKey == id and #ref.rows == 2)
local before = reads
callback(tip, {id=123}) -- Suppress appended/embedded item payloads.
callback(tooltip("UnusedScanner"), data); callback(tooltip("ShoppingTooltip1"), data)
tip.forbidden = true; callback(tip, data); tip.forbidden = false
callback(tip, secret)
assert(reads == before)

tip:clear(); missing = true
tip.processingInfo = {getterName="GetHyperlink", getterArgs={link}}
tip.RefreshData = function(self) self:clear(); callback(self, self.primary) end
callback(tip, data); assert(pendingLoad and #tip.rows == 1)
tip.primary, tip.link = {id=123}, "item:123"
missing = false; pendingLoad(); assert(#tip.rows == 1)
tip:clear(); tip.primary, tip.link = data, link
missing = true; callback(tip, data); missing = false; pendingLoad()
assert(#tip.rows == 2 and lastKey == link)

-- On older clients, use only public item-tooltip scripts and bound text.
TooltipDataProcessor = nil
GameTooltip, ItemRefTooltip = tooltip("LegacyTip"), tooltip("LegacyRef")
tip = GameTooltip
tip.link, tip.owner = link, {GetBagID=function() return 0 end, GetID=function() return 4 end}
C_AuctionHouse = nil
row.isBound, row.hasNoValue, quest.questID = nil, nil, nil
loadHooks()
tip:AddLine(ITEM_SOULBOUND)
tip.scripts.OnTooltipSetItem(tip)
assert(#tip.rows == 3 and lastContext.bound and lastContext.slot == 4)
tip.scripts.OnTooltipSetItem(tip)
assert(#tip.rows == 3)
print("ItemAdviceTooltip: modern, legacy, bag, DaylightUI-style foreign lines, and cached link paths passed")
