local _, ns = ...

local function amount(copper)
    return ns.FormatMoney(copper and math.floor(copper + 0.5))
end

local function paceDescription(model, estimate)
    if estimate.customPace then return "Your pace" end
    return model.paceBasis == "Scenario" and "Assumed pace" or model.paceBasis
end

local function showBreakdown(self)
    local target, estimate = self.target, self.estimate
    if not estimate then return end
    local model = target.yieldModel or target
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Hourly estimate")
    GameTooltip:AddLine(("%d kills/hour · %s"):format(estimate.pace, paceDescription(model, estimate)))
    for _, part in ipairs(estimate.parts) do
        local contribution = part.perHour and (amount(part.perHour) .. "/hr") or "Missing TSM price"
        GameTooltip:AddLine(part.name .. (part.skinning and " (Skinning)" or ""), 1, 0.84, 0.5)
        local rateFormat = part.rare and "%.3f/hr" or "%.1f/hr"
        local rate = part.unitsPerKill and rateFormat:format(part.unitsPerKill * estimate.pace) or "Unknown yield"
        GameTooltip:AddLine(("%s × %s each = %s"):format(rate, amount(part.unitPrice), contribution), 0.88, 0.90, 0.88)
        if part.rare and part.unitsPerKill then
            local chance = 1 - (1 - part.unitsPerKill)^20
            GameTooltip:AddLine(("Rare drop · %.3f%% per looted mob · %.1f%% chance in 20 loots"):format(100 * part.unitsPerKill, 100 * chance), 0.88, 0.90, 0.88)
            local sales = ns.GetFarmSaleSources(part.itemID)
            if sales.regionPrice then GameTooltip:AddLine("TSM regional sale average  ·  " .. amount(sales.regionPrice)) end
            if sales.regionRate then GameTooltip:AddLine(("TSM regional sale rate  ·  %.1f%%"):format(100 * sales.regionRate)) end
        end
    end
    if estimate.coinPerHour > 0 then GameTooltip:AddLine("Looted coin  ·  " .. amount(estimate.coinPerHour) .. "/hr") end
    if not estimate.perHour and estimate.knownPerHour > 0 then
        GameTooltip:AddLine("Priced portion  ·  " .. amount(estimate.knownPerHour) .. "/hr", 1, 0.84, 0.5)
    end
    GameTooltip:AddLine(model.sample, 0.75, 0.81, 0.78, true)
    if model.perLoot then GameTooltip:AddLine("Uses the recorded loot rate for every kill. Empty kills can lower your return.", 0.75, 0.81, 0.78, true) end
    if estimate.skinning then GameTooltip:AddLine("Assumes you skin every kill.", 0.75, 0.81, 0.78, true) end
    GameTooltip:AddLine(target.vendorCopper and "Sampled drops at your chosen kill pace. Uses vendor prices or the auction ask when Farm Watch recommends listing."
        or "Uses TSM DBMinBuyout and any recorded coin. Assumes the listed drops sell at that price. Fees and expenses are excluded.", 0.75, 0.81, 0.78, true)
    GameTooltip:Show()
end

function ns.CreateYieldControls(window, detail, action, changed)
    local controls = CreateFrame("Frame", nil, detail)
    window.yieldControls = controls
    controls:SetPoint("BOTTOMLEFT", 0, 78)
    controls:SetSize(301, 23)
    local label = controls:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT")
    label:SetText("Kills/hour")
    local pace = CreateFrame("EditBox", nil, controls, "InputBoxTemplate")
    controls.pace = pace
    pace:SetSize(39, 21)
    pace:SetPoint("LEFT", controls, "LEFT", 62, 0)
    pace:SetAutoFocus(false)
    pace:SetNumeric(true)
    pace:SetMaxLetters(3)
    pace:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Your kills per hour")
        GameTooltip:AddLine("Time a lap including travel and respawns. Multiply your kills by 60 and divide by the minutes elapsed. Press Enter to save.", 0.87, 0.88, 0.83, true)
        GameTooltip:Show()
    end)
    pace:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local function apply()
        if not ns.SetFarmPace(controls.target, tonumber(pace:GetText()) or 0) then
            if UIErrorsFrame then UIErrorsFrame:AddMessage("Enter 1 to 999 kills per hour.", 1, 0.72, 0.4) end
            return
        end
        pace:ClearFocus()
        changed(controls.target)
    end
    pace:SetScript("OnEnterPressed", apply)
    pace:SetScript("OnEscapePressed", function()
        pace:ClearFocus()
        pace:SetText(tostring(controls.estimate.pace))
    end)
    local set = action(controls, "Set", 36, apply)
    set:SetPoint("LEFT", controls, "LEFT", 105, 0)
    local reset = action(controls, "Reset", 51, function()
        ns.SetFarmPace(controls.target, nil)
        pace:ClearFocus()
        changed(controls.target)
    end)
    reset:SetPoint("LEFT", set, "RIGHT", 2, 0)
    controls.reset = reset
    local skin = action(controls, "Skinning off", 99, function()
        ns.SetFarmSkinning(controls.target, not controls.estimate.skinning)
        changed(controls.target)
    end)
    skin:SetPoint("LEFT", reset, "RIGHT", 3, 0)
    controls.skin = skin
    controls:SetScript("OnHide", function()
        pace:ClearFocus()
        if GameTooltip:IsOwned(pace) then GameTooltip:Hide() end
    end)
    local breakdown = action(detail, "Loot breakdown", 140, showBreakdown)
    breakdown:SetPoint("BOTTOMLEFT", 157, 33)
    breakdown:SetScript("OnEnter", showBreakdown)
    breakdown:SetScript("OnLeave", function() GameTooltip:Hide() end)
    breakdown:SetScript("OnHide", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    window.breakdown = breakdown
end

function ns.DrawYieldDetail(window, target, estimate)
    local model = target.yieldModel or target
    window.detailTitle:SetText(target.unit == "rare drop" and target.name or model.name)
    window.detailEvent:SetText(model.event .. "  ·  " .. target.zone)
    window.reasonLabel:SetText("Valued loot")
    local names, hasSkins = {}, false
    for _, part in ipairs(model.loot) do
        if part.skinning then hasSkins = true end
        if not part.skinning or estimate.skinning then names[#names + 1] = part.name end
    end
    if estimate.coinPerHour > 0 then names[#names + 1] = "Looted coin" end
    window.reason:SetText(table.concat(names, ", "))
    window.bagBar:Hide()
    local basis = paceDescription(model, estimate)
    window.bagCount:SetText(("%s  ·  %d/%d %s prices"):format(basis, estimate.priced, estimate.eligible,
        target.vendorCopper and "loot" or "TSM"))
    window.priceLabel:SetText(target.vendorCopper and "Est. gray loot / hr" or "Est. gross per hour")
    window.priceValue:SetText(estimate.perHour and amount(estimate.perHour) or "Price unavailable")
    if target.unit == "rare drop" then
        local function hourly(value)
            return value and (amount(value) .. "/hr") or "Missing price"
        end
        window.reasonLabel:SetText("Sampled loot at TSM asks")
        window.reason:SetText(("Ordinary drops  ·  %s\nRare drops (long-run average)  ·  %s"):format(
            hourly(estimate.ordinaryPerHour), hourly(estimate.rarePerHour)))
        window.priceLabel:SetText("Long-run gross per hour")
        window.breakdown:SetText("Drop odds & value")
    else
        window.breakdown:SetText("Loot breakdown")
    end
    local controls = window.yieldControls
    if controls.target and controls.target.itemID ~= target.itemID then controls.pace:ClearFocus() end
    if not controls.pace:HasFocus() then controls.pace:SetText(tostring(estimate.pace)) end
    controls.target, controls.estimate = target, estimate
    controls.reset:SetEnabled(estimate.customPace)
    controls.skin:SetShown(hasSkins)
    controls.skin:SetText(estimate.skinning and "Skinning on" or "Skinning off")
    window.breakdown.target, window.breakdown.estimate = target, estimate
    if GameTooltip:IsOwned(window.breakdown) then showBreakdown(window.breakdown) end
end
