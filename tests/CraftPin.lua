local ns, db, timers = {}, {trackedItemID=3182}, {}
local player, realm, rank = "Scathe Sundercore", "Normal", 153
local fire, refreshCount = nil, 0
time = function() return 1700000000 end
C_Timer = {After=function(_, fn) timers[#timers+1] = fn end}
local function flush()
    local waiting = timers
    timers = {}
    for _, fn in ipairs(waiting) do fn() end
end
CreateFrame = function()
    return {RegisterEvent=function() end, RegisterUnitEvent=function() end,
        SetScript=function(_, _, fn) fire = function(...) fn(nil, ...) end end}
end
ns.GetCharacterSettings = function() return db end
ns.GetBankSellerIdentity = function() return "key", player, realm, "Horde" end
ns.GetProfessionRank = function(name) assert(name=="Tailoring"); return rank end
ns.RefreshCraftPinTracker = function() refreshCount=refreshCount+1 end
local char = {sectionAsOf={}}
ForeverFarmWatchDB = {journalCaptures={Normal={[player]=char}}}
local function login()
    assert(loadfile("CraftPin.lua"))("ForeverFarmWatch", ns)
    fire("PLAYER_ENTERING_WORLD")
    flush()
end
local function cast(kind, guid, spell)
    fire("UNIT_SPELLCAST_" .. kind, "player", guid, spell or 8786)
end
login()
assert(db.craftPin.spellID==8786)
local n=refreshCount
fire("BAG_UPDATE_DELAYED")
flush()
assert(refreshCount>n and db.trackedItemID==3182)
n=refreshCount
fire("ZONE_CHANGED_NEW_AREA")
flush()
assert(refreshCount>n)
cast("START", "cancel")
cast("INTERRUPTED", "cancel")
cast("SUCCEEDED", "bolt", 3839)
fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "other", 8786)
assert(db.craftPin and not db.craftReceipts)
fire("PLAYER_LOGOUT")
login()
cast("START","cloak")
cast("SUCCEEDED","cloak")
cast("SUCCEEDED","cloak")
rank=154
fire("SKILL_LINES_CHANGED")
flush()
assert(not db.craftPin and #db.craftReceipts==1 and char.craftReceipts==db.craftReceipts)
local first = char.craftReceipts[1]
assert(first.name=="Azure Silk Cloak" and first.itemID==7053 and first.beforeRank==153 and first.afterRank==154)
login()
assert(not db.craftPin)
local recipe={s=8786,i=7053,n="Azure Silk Cloak"}
ns.SetCraftPin(recipe)
cast("SUCCEEDED","cloak")
assert(db.craftPin and #db.craftReceipts==1)
cast("START","noGain")
cast("SUCCEEDED","noGain")
flush()
assert(#db.craftReceipts==2 and db.craftReceipts[1].beforeRank==154 and db.craftReceipts[1].afterRank==154)
ns.SetCraftPin(recipe)
rank=nil
cast("SUCCEEDED","noReading")
flush()
assert(#db.craftReceipts==3 and not db.craftReceipts[1].afterRank and not db.craftReceipts[1].beforeRank)
rank=154
ns.SetCraftPin(recipe)
cast("START","bulk")
cast("SUCCEEDED","bulk")
cast("START","second")
rank=155
cast("SUCCEEDED","second")
flush()
assert(#db.craftReceipts==4 and not db.craftReceipts[1].afterRank)
ns.SetCraftPin(recipe)
ns.SetCraftPin(nil)
login()
assert(not db.craftPin and db.trackedItemID==3182)
db, realm = {}, "PvP"
login()
assert(not db.craftPin and not db.craftReceipts)
-- A spell-only enchant records the selected profession, including a later skill-up.
local enchantRank = 7
ns.GetProfessionRank = function(prof) assert(prof=="Enchanting"); return enchantRank end
ns.SetCraftPin({s=7418,n="Enchant Bracer - Inferior Stamina"}, "Enchanting")
cast("START","enchant",7418)
cast("SUCCEEDED","enchant",7418)
enchantRank=8
fire("SKILL_LINES_CHANGED")
cast("SUCCEEDED","enchant",7418)
flush()
local receipt=db.professionReceipts[1]
assert(#db.professionReceipts==1 and not db.craftReceipts and not receipt.itemID)
assert(receipt.profession=="Enchanting" and receipt.beforeRank==7 and receipt.afterRank==8 and not db.craftPin)
-- Exercise the displayed checklist while the planner is closed.
local widget, plan
local function noop() end
local methods = setmetatable({}, {__index=function(_,key) if key:match("^%u") then return noop end end})
function methods:CreateFontString() return setmetatable({}, {__index=methods}) end
function methods:SetText(value) self.text=value end
function methods:GetStringHeight() return 18 end
function methods:SetScript(key, fn) self.scripts[key]=fn end
function methods:Show() self.visible=true end
function methods:Hide() self.visible=false end
CreateFrame = function(_,name)
    local f=setmetatable({scripts={}}, {__index=methods})
    if name=="ForeverFarmWatchCraftPin" then widget=f end
    return f
end
assert(loadfile("MapLocations.lua"))("ForeverFarmWatch",ns)
ns.CanShowFarmMap = function() return true end
ns.GetProfessionCraftPlan = function() return plan, "Waiting for your carried bags." end
local openedPin
ns.OpenNextCraft = function(focus) openedPin = focus end
assert(loadfile("CraftPinTracker.lua"))("ForeverFarmWatch",ns)
ns.SetCraftPin(recipe)
assert(widget.visible and widget.body.text=="Waiting for your carried bags.")
plan={recipe=recipe,rows={{id=6260,name="Blue Dye",have=1,need=2,missing=1,action="Buy 1 Blue Dye"}}}
fire("BAG_UPDATE_DELAYED")
flush()
assert(widget.title.text==recipe.n and widget.body.text:find("Buy 1 Blue Dye",1,true))
assert(ns.GetPinnedCraftAction():find("Buy 1 Blue Dye",1,true))
local project, need, have = ns.PinnedReagent(6260)
assert(project=="Azure Silk Cloak" and need==2 and have==1 and not ns.PinnedReagent(100))
widget.scripts.OnClick()
assert(openedPin)
plan.rows[1].missing=0
fire("BAG_UPDATE_DELAYED")
flush()
assert(widget.body.text:find("Ready to craft",1,true))
assert(ns.GetPinnedCraftAction()=="Ready to craft")
ns.SetCraftPin(nil)
assert(not widget.visible and not ns.PinnedReagent(6260))
assert(not ns.GetPinnedCraftAction())
print("Cloak shopping refresh, interrupted casts, deduplication, skill gain, reload and character scope passed")
