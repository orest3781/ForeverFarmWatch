local ns, frame, timer = {}, nil, nil
local char = "Scathe Sundercore"
local clock, wallet, capacity, combat = 1000, 54321, 16, false
local secret, questCount = {}, 2
function CreateFrame()
    frame = {RegisterEvent=function() end, SetScript=function(self, _, callback) self.onEvent=callback end}
    return frame
end
C_Timer = {After=function(_, callback) timer=callback end}
function issecretvalue(v) return v == secret end
function time() return clock end
function UnitExists() return true end
function UnitGUID() return char .. "-guid" end
function UnitLevel() return 36 end
function InCombatLockdown() return combat end
function ns.GetBankSellerIdentity() return char, char, "Normal", "Horde" end
function UnitClass() return "Warlock", "WARLOCK" end
function UnitRace() return "Undead" end
function UnitXP() return 100 end
function UnitXPMax() return 400 end
function UnitHealthMax() return 900 end
function UnitStat(_, id) return id, id+10 end
function GetMoney() return wallet end
function GetXPExhaustion() return nil end
function GetInventoryItemID(_, slot) if slot == 16 then return 17 end end
function GetProfessions() return nil, nil, nil, nil, 12 end
function GetProfessionInfo(index) assert(index==12);return "Cooking",nil,61,150,nil,nil,185,0 end
C_Container = {
    GetContainerNumSlots=function(i) return i==0 and capacity or 0 end,
    GetContainerNumFreeSlots=function() return 14 end,
    GetContainerItemInfo=function(_, i)
        if i==1 or i==3 then return {itemID=2589,stackCount=i,hyperlink="|Hitem:2589|h[Linen Cloth]|h"} end
    end
}
C_QuestLog = {
    GetNumQuestLogEntries=function() return questCount, questCount>0 and 1 or 0 end,
    GetInfo=function(i)
        if i==1 then return {isHeader=true,title="Test zone"} end
        return {questID=4,title="Test quest",level=15}
    end,
    GetQuestObjectives=function() return {{text="Collect 3 pelts",finished=false,numRequired=3,numFulfilled=1}} end
}
assert(loadfile("CharacterJournal.lua"))("ForeverFarmWatch", ns)
local function event(name) frame:onEvent(name) end
event("PLAYER_ENTERING_WORLD")
assert(timer and not ForeverFarmWatchDB)
timer()
local roster = ForeverFarmWatchDB.journalCaptures.Normal
local row = roster[char]
assert(row.capturedAt == clock and row.character.name == char and row.character.realm == "Normal")
assert(row.character.stats.strength==11 and row.characterAsOf.stats==clock)
assert(row.character.moneyCopper==54321 and row.character.restedXP==0)
assert(row.equipment[1].slot==16 and row.equipment[1].itemID==17)
assert(row.bags.capacity==16 and row.bags.free==14 and #row.bags.items==1 and row.bags.items[1].count==4)
assert(row.bags.items[1].name=="Linen Cloth" and row.bags.items[1].hyperlink==nil)
assert(row.quests[1].objectives[1].have==1 and row.quests[1].zone=="Test zone")
assert(row.professions[1].skill==61 and not row.professions[1].isPrimary)

-- Reload records zeroes and known empty lists, retaining a timed last-good bag
-- observation if slots are inconsistent and a timed wallet if restricted.
clock, wallet, questCount = 1500, secret, 0
function GetProfessions() return nil end
C_Container.GetContainerNumFreeSlots=function() return 16 end
event("PLAYER_LEAVING_WORLD")
assert(row.capturedAt==1500 and #row.quests==0 and #row.professions==0)
assert(row.sectionAsOf.quests==1500 and row.sectionAsOf.bags==1000)
assert(row.characterAsOf.moneyCopper==1000 and row.character.moneyCopper==54321)
clock, wallet = 1600, 0
event("PLAYER_LOGOUT")
assert(row.capturedAt==1500)

-- A character switch creates an independent entry. Never stamp unavailable
-- sections, or copy a previous character's data through a loading boundary.
char="Snare Sundercore"
event("PLAYER_ENTERING_WORLD")
C_QuestLog.GetNumQuestLogEntries=function() error("quest information not ready") end
event("PLAYER_LOGOUT")
assert(roster[char].character.moneyCopper==0 and roster[char].capturedAt==1600)
assert(roster[char].quests==nil and roster[char].sectionAsOf.quests==nil)
assert(roster[char].bags==nil and roster["Scathe Sundercore"].capturedAt==1500)
char, capacity="Unloaded", 0
event("PLAYER_ENTERING_WORLD")
event("PLAYER_LOGOUT")
assert(roster[char]==nil)
print("Character journal automatic capture tests passed")
