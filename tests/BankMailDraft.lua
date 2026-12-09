-- Exercise the mailbox-open event, both real composer adapters, the ranking,
-- and the existing custody ledger without sending mail in a game client.
local ns, frames, hooks, timers = {}, {}, {}, {}
local account = {characters={farmer={name="Farmer Oak"},bank={name="Bank Oak"}}}
local owner, db = "farmer", {}
function ns.GetFarmBankAccount() return account, owner end
function ns.GetBankSellerIdentity() return owner, account.characters[owner].name, "Normal", "Horde" end
function ns.GetCharacterSettings() return db end
function ns.HideFarmWorkspace() end
function CreateFrame()
    local f = {events={}, RegisterEvent=function(self,k) self.events[k]=true end,
        SetScript=function(self,_,fn) self.fire=fn end}
    frames[#frames+1]=f
    return f
end
local function fire(event)
    for _,f in ipairs(frames) do if f.events[event] then f:fire(event) end end
end
function hooksecurefunc(name,fn)
    local prior=hooks[name]
    hooks[name]=function(...) if prior then prior(...) end; fn(...) end
end
function SendMail() error("Farm Watch must only compose the letter") end
function GetRealmName() return "Normal" end
function GetInboxNumItems() return 0,0 end
function GetInboxHeaderInfo() end
function GetServerTime() return 2000000000 end
local clock=0
function GetTime() return clock end
C_Timer={After=function(delay,fn) timers[#timers+1]={delay,fn} end}
local function tick()
    local t=table.remove(timers,1)
    if t then clock=clock+math.max(0.01,t[1]); t[2]() end
end
local function flush() for i=1,55 do if not timers[1] then return end; tick() end; error("Runaway draft") end
local shifted, money, cod, forceDelay, tsmUI, tabPreset = false,0,0,false,false
function IsShiftKeyDown() return shifted end
function InCombatLockdown() return false end
function GetSendMailMoney() return money end
function GetSendMailCOD() return cod end
local function widget()
    return {shown=true,text="",IsVisible=function(self) return self.shown end,
        GetText=function(self) return self.text end,SetText=function(self,v) self.text=v end}
end
MailFrame,SendMailFrame=widget(),widget()
SendMailNameEditBox,SendMailSubjectEditBox,SendMailBodyEditBox=widget(),widget(),widget()
function MailFrameTab_OnClick(_,i)
    assert(i==2)
    SendMailFrame.shown=true
    if tabPreset then SendMailNameEditBox:SetText(tabPreset) end
end
local bags, outbox, held, inFlight
local function stack(id,n) return {itemID=id,stackCount=n,isLocked=false,hyperlink=("|Hitem:%d|h[Item %d]|h"):format(id,id)} end
C_Container={GetContainerNumSlots=function(b) return b==0 and 15 or 0 end,
    GetContainerItemInfo=function(b,s) if b==0 then return bags[s] end end,
    GetContainerItemID=function(b,s) if b==0 and bags[s] then return bags[s].itemID end end,
    PickupContainerItem=function(b,s) assert(b==0 and not held); held=bags[s]; bags[s]=nil end}
ns.ReadFarmBagSaleContext=function(ctx,_,b,s) ctx.bound=false; return bags[s]~=nil end
function GetCursorInfo() if held then return "item",held.itemID,held.hyperlink end end
function GetSendMailItem(i) local v=outbox[i]; if v then return "Item",v.itemID,0,v.stackCount end end
function GetSendMailItemLink(i) return outbox[i] and outbox[i].hyperlink end
function ClickSendMailItemButton(i)
    assert(held and not outbox[i] and not inFlight)
    if forceDelay then inFlight={i,held} else outbox[i]=held end
    held=nil
end
C_Item={GetItemInfo=function(id) return "Item "..id end}
TSM_API={GetActiveProfile=function() return "current" end,IsUIVisible=function() return tsmUI end,
    ToItemString=function(link) return "i:"..link:match("item:(%d+)") end}
local ops={base={target=""},auction={target="Bank Oak"}}
TradeSkillMasterDB={["p@current@userData@operations"]={Mailing=ops}}
function ns.GetFarmRegionSaleRate(key) return ({["i:1"]=0.95,["i:2"]=0.75,["i:3"]=0.74})[key] end
function ns.GetFarmSellerAccounting(key)
    local e={itemID=4,kind="auction",quantity=100,time=GetServerTime()}
    return key=="bank" and {e} or {}, {complete=true}
end
for _,name in ipairs({"BankMail","WhatSells","BankMailDraft","BankMailComposer","MailReview"}) do
    assert(loadfile(name..".lua"))("ForeverFarmWatch",ns)
end
local function reset()
    fire("MAIL_CLOSED"); flush()
    bags={stack(1,4),stack(1,8),stack(2,2),stack(3,2),stack(4,50)}
    outbox,held,inFlight={},nil,nil
    SendMailFrame.shown=false
    SendMailNameEditBox.text,SendMailSubjectEditBox.text,SendMailBodyEditBox.text="","",""
    DaylightUI=nil
end
fire("PLAYER_LOGIN")
assert(ns.GetBankDraftOptions().name=="Bank Oak")
ops.other={target="Outsider"}
assert(not ns.GetBankDraftOptions().name)
ns.ChangeBankDraftOption("bank")
assert(ns.GetBankDraftOptions().name=="Bank Oak" and not ns.GetBankDraftOptions().fromTSM)
ns.ChangeBankDraftOption("bank"); ns.ChangeBankDraftOption("bank")
assert(ns.GetBankDraftOptions().fromTSM and not ns.GetBankDraftOptions().name)
ops.other=nil
db.craftPin={name="Cloak",spellID=7}
ns.GetProfessionCraftPlan=function() return {bagReserve={[1]=4}} end
reset()
tabPreset="Someone Recent"
fire("MAIL_SHOW"); fire("MAIL_SHOW"); flush()
assert(#outbox==2 and outbox[1].stackCount==8 and outbox[2].itemID==2)
assert(bags[1].stackCount==4 and bags[4] and bags[5] and SendMailNameEditBox.text=="Bank Oak")
assert(#ns.GetBankMailTransfers()==0)
local prepared=assert(ns.GetPreparedFarmMailPreview())
assert(prepared.minimum==75 and #prepared.review==5 and prepared.review[1].basis=="TSM region")
local reasons={}
for _,r in ipairs(prepared.review) do reasons[r.itemID..":"..r.count]=r end
assert(reasons["1:4"].reason:find("Reserved for",1,true))
assert(reasons["2:2"].action=="Send" and reasons["2:2"].rate==0.75)
assert(reasons["3:2"].reason=="Below 75%" and reasons["4:50"].reason=="Early history")
assert(ns.GetFarmMailShortcut()=="Letter prepared for Bank Oak")
outbox[1].stackCount=7
assert(not ns.GetPreparedFarmMailPreview())
outbox[1].stackCount=8
hooks.SendMail("Bank Oak",SendMailSubjectEditBox.text,"") -- simulate the user's own Send click
outbox={}
fire("MAIL_SEND_SUCCESS"); flush()
assert(#ns.GetBankMailTransfers()==2 and account.mail.parcels[1].items["i:1"].sendStockBefore==12)
assert(#outbox==0) -- Sending one letter never starts another.
tabPreset=nil

for _,reason in ipairs({"self","existing","subject","body","cash","cod","item","cursor","shift","off","tsm"}) do
    reset()
    if reason=="self" then owner="bank"
    elseif reason=="existing" then SendMailNameEditBox.text="Different Oak"
    elseif reason=="subject" then SendMailSubjectEditBox.text="My letter"
    elseif reason=="body" then SendMailBodyEditBox.text="Hi"
    elseif reason=="cash" then money=1
    elseif reason=="cod" then cod=1
    elseif reason=="item" then outbox[2]=stack(9,1)
    elseif reason=="cursor" then held=stack(9,1)
    elseif reason=="shift" then shifted=true
    elseif reason=="off" then ns.ChangeBankDraftOption("enabled")
    elseif reason=="tsm" then tsmUI=true end
    fire("MAIL_SHOW"); flush()
    assert(not SendMailFrame.shown and not outbox[1] and bags[2],reason)
    if reason=="off" then ns.PrepareBankMailDraft(); flush(); assert(#outbox==2); ns.ChangeBankDraftOption("enabled") end
    owner,money,cod,shifted,tsmUI="farmer",0,0,false,false
end
reset(); fire("MAIL_SHOW"); fire("MAIL_CLOSED"); flush()
assert(not outbox[1])
reset(); forceDelay=true; fire("MAIL_SHOW"); tick()
assert(inFlight and not outbox[1] and not bags[2])
tick()
assert(not outbox[2] and bags[3])
outbox[1],inFlight=inFlight[2],nil
SendMailNameEditBox.text="Different Oak"
flush()
assert(bags[3] and not outbox[2])
reset(); forceDelay=false
local page=widget(); page.shown=false
page.to,page.subject,page.body=widget(),widget(),widget()
page.coins={Copper=function() return 0 end}
local win={frame=widget(),page="inbox"}
win.ShowTab=function(id) win.page=id; page.shown=true end
DaylightUI={mailOwnWindow=true,Mail={Window=win,Send={state={},page=page},Inbox={state={}}}}
fire("MAIL_SHOW"); flush()
assert(page.to.text=="Bank Oak" and win.page=="send" and #outbox==2 and not SendMailFrame.shown)
reset(); fire("MAIL_SHOW"); tick(); hooks.SendMail("Bank Oak",SendMailSubjectEditBox.text,""); flush()
assert(outbox[1] and not outbox[2] and bags[3])
reset(); db.craftPin=nil; bags={}
for i=1,15 do bags[i]=stack(1,i) end
local list=ns.PlanBankDraft(90)
assert(#list==12 and list[1].count==15 and list[12].count==4)
local q,_,_,rows=ns.PlanBankDraft(90,true)
assert(#q==12 and #rows==15 and rows[13].action=="Next letter")
ns.DarkmoonReserved=function(id) if id==1 then return "Lesser Darkmoon Prize", 110, 120 end end
list=ns.PlanBankDraft(90)
assert(#list==1 and list[1].count==10)
q,_,_,rows=ns.PlanBankDraft(90,true)
assert(#q==1 and rows[1].action=="Send" and rows[2].reason=="Reserved for Lesser Darkmoon Prize")
ns.DarkmoonReserved=function() return "Unknown ticket balance" end
assert(#ns.PlanBankDraft(90)==0)
print("Bank drafts, sale filters, two mailbox composers and manual-send attribution passed")
