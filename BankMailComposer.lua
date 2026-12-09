local _, ns = ...
local frame = CreateFrame("Frame")
local open, visit, draft, sendHooked = false, 0, nil, false
local subject = "Farm Watch auction stock"
local prepared
local function say(message) print("|cffd6b675Farm Watch|r · " .. message) end
local function visible(f) return f and f:IsVisible() end

local function busy()
    return InCombatLockdown() or GetCursorInfo() ~= nil or
        (C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending()) or
        (GameLimitedMode_IsActive and GameLimitedMode_IsActive())
end

-- Only use the composer the player can see. TSM's replacement keeps the
-- Blizzard frame shown offscreen and manages its own unsent item list.
local function composer()
    if TSM_API and TSM_API.IsUIVisible and TSM_API.IsUIVisible("MAILING") then
        return nil, "Switch TSM to the default mailbox to prepare a Farm Watch draft."
    end
    local ui = DaylightUI
    if ui and ui.mailMogul then return nil, "Select the default mailbox to prepare a Farm Watch draft." end
    if ui and ui.mailOwnWindow then
        local mail = ui.Mail
        local window, send = mail and mail.Window, mail and mail.Send
        if not (window and visible(window.frame) and send and send.page) then return end
        local inbox = mail.Inbox and mail.Inbox.state
        if window.replyTo or send.state.reply or send.state.sending or send.state.waiting or
            (inbox and inbox.collecting) then return nil, "Mailbox in use." end
        if window.page ~= "send" and (window.page ~= "inbox" or (inbox and inbox.picked)) then
            return nil, "Mailbox in use."
        end
        local p = send.page
        return {frame=p, to=p.to, title=p.subject, body=p.body, coins=p.coins, cod=send.state.cod,
            activate=function() window.ShowTab("send") end}
    end
    if visible(OpenMailFrame) then return nil, "Close the open letter to prepare a draft." end
    if visible(MailFrame) and SendMailFrame and SendMailNameEditBox and SendMailSubjectEditBox and SendMailBodyEditBox
        and MailFrameTab_OnClick then
        return {frame=SendMailFrame, to=SendMailNameEditBox, title=SendMailSubjectEditBox, body=SendMailBodyEditBox,
            cod=SendMailCODButton and SendMailCODButton:GetChecked(),
            activate=function() MailFrameTab_OnClick(nil, 2) end}
    end
end

local function clean(form, recipient, title)
    local name = form.to:GetText()
    local money = form.coins and form.coins.Copper() or
        (SendMailMoney and MoneyInputFrame_GetCopper and MoneyInputFrame_GetCopper(SendMailMoney)) or 0
    return (name == recipient or (not recipient and name == "")) and form.title:GetText() == (title or "")
        and form.body:GetText() == "" and not form.cod and money == 0 and GetSendMailMoney() == 0 and GetSendMailCOD() == 0
end

local function sameLink(a, b, id)
    if a == b then return true end
    local item = a and a:match("|H(item:[^|]+)")
    if item and b and item == b:match("|H(item:[^|]+)") then return true end
    local key = ns.GetFarmMailItemKey(a, id)
    return key and key == ns.GetFarmMailItemKey(b, id)
end

-- Blizzard can acknowledge an attachment after the cursor has cleared.
-- Never retry a pickup while that first move is unconfirmed.
local function attachments(queue, attached, waiting)
    local pending
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        local name, id, _, count = GetSendMailItem(i)
        local link = GetSendMailItemLink(i)
        if i <= attached then
            local wanted = queue[i]
            if id ~= wanted.id or count ~= wanted.count or not sameLink(wanted.link, link, id) then
                if waiting and i == attached and (not id or not link or not count) then pending = true
                else return "changed" end
            end
        elseif name or id or link then return "changed" end
    end
    return pending and "waiting" or "ready"
end

local function stop(message)
    draft = nil
    if message then say(message) end
end

function ns.GetPreparedFarmMailPreview()
    if not prepared or not open then return end
    local form = composer()
    if form and visible(form.frame) and form.to:GetText() == prepared.to and form.title:GetText() == subject
        and attachments(prepared.queue, #prepared.queue) == "ready" then return prepared end
end

local function step(d)
    if draft ~= d then return end
    if d.waiting and C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending() and GetTime() < d.deadline then
        C_Timer.After(0.05, function() step(d) end)
        return
    end
    local form = composer()
    if busy() or not form or form.frame ~= d.frame or not visible(form.frame)
        or not clean(form, d.to, subject) then return stop() end
    local state = attachments(d.queue, d.attached, d.waiting)
    if state == "waiting" and GetTime() < d.deadline then
        C_Timer.After(0.05, function() step(d) end)
        return
    elseif state ~= "ready" then
        return stop("Draft paused. Review the attachments in the letter.")
    end
    d.waiting = false
    local item = d.queue[d.attached+1]
    if not item then
        prepared = d
        if ns.OnFarmMailReviewChanged then ns.OnFarmMailReviewChanged() end
        return stop(("%d %s prepared for %s. See Bank mail → Draft preview for reasons. Review the letter and click Send."):format(
            d.attached, d.attached == 1 and "stack" or "stacks", d.to))
    end
    local id, link, count, locked = ns.ReadFarmSellBagSlot(item.bag, item.slot)
    if locked ~= false or id ~= item.id or link ~= item.link or count ~= item.count then
        return stop("A bag stack changed. Review the draft before sending.")
    end
    local ok = pcall(C_Container.PickupContainerItem, item.bag, item.slot)
    local kind, heldID = GetCursorInfo()
    if not ok or kind ~= "item" or heldID ~= id then return stop("The game could not pick up the next stack.") end
    ok = pcall(ClickSendMailItemButton, d.attached+1)
    kind, heldID = GetCursorInfo()
    if not ok or kind then
        if kind == "item" and heldID == id then ClearCursor() end
        return stop("The game could not attach the next stack. Review the draft.")
    end
    d.attached, d.waiting, d.deadline = d.attached+1, true, GetTime()+2
    C_Timer.After(0, function() step(d) end)
end

local function prepare(token, manual, attempt)
    if not open or token ~= visit or draft then return end
    if busy() then
        if manual then say("Finish the current mailbox or cursor action, then prepare the draft again.") end
        return
    end
    local options = ns.GetBankDraftOptions()
    if not manual and not options.enabled then return end
    if options.self then
        if manual then say("You’re already on the selected bank character.") end
        return
    end
    if not options.name then
        if manual then say("Choose your bank character in Farm Watch → Bank mail.") end
        return
    end
    local form, reason = composer()
    if reason then say(reason); return end
    local function retry()
        if attempt < 5 then C_Timer.After(0.2, function() prepare(token, manual, attempt+1) end) end
    end
    if not form then retry(); return end
    if not clean(form) or attachments({}, 0) ~= "ready" then
        if manual then say("Start with an empty letter to prepare a bank draft.") end
        return
    end
    local queue, why, pending, review = ns.PlanBankDraft(options.minimum, true)
    if pending and attempt < 5 then retry(); return end
    if #queue == 0 then
        if manual or why then say(why or ("No available stacks meet the %d%% sale-rate minimum."):format(options.minimum)) end
        return
    end
    local switched = not visible(form.frame)
    if switched then form.activate() end
    form = composer()
    if not form or not visible(form.frame) or attachments({}, 0) ~= "ready" then return end
    -- Posty can supply a recent recipient synchronously inside activate().
    -- The entire form was empty immediately before our own tab switch.
    local filledName = switched and form.to:GetText() or nil
    if not clean(form, filledName) then
        say("The Send Mail form already has a draft. Clear it and use /farmwatch mailfill to prepare bank stock.")
        return
    end
    form.to:SetText(options.name)
    form.title:SetText(subject)
    if manual then ns.HideFarmWorkspace() end
    draft = {to=options.name, frame=form.frame, queue=queue, review=review, minimum=options.minimum, attached=0}
    step(draft)
end

function ns.PrepareBankMailDraft()
    if not open then say("Open a mailbox to prepare a bank draft."); return end
    if draft then return end
    visit = visit+1
    prepare(visit, true, 1)
end

frame:RegisterEvent("MAIL_SHOW")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("MAIL_CLOSED")
frame:RegisterEvent("MAIL_SEND_SUCCESS")
frame:RegisterEvent("MAIL_FAILED")
frame:SetScript("OnEvent", function(_, event)
    if not sendHooked and (event == "PLAYER_LOGIN" or event == "MAIL_SHOW") and type(SendMail) == "function" then
        hooksecurefunc("SendMail", function() visit, draft, prepared = visit+1, nil, nil end)
        sendHooked = true
    end
    if event == "PLAYER_LOGIN" then return end
    if event == "MAIL_SHOW" and open then return end
    visit, draft, prepared = visit+1, nil, nil
    if event == "MAIL_SHOW" then
        open = true
        local token = visit
        if not IsShiftKeyDown() then C_Timer.After(0.15, function() prepare(token, false, 1) end) end
    elseif event == "MAIL_CLOSED" then open = false end
end)
