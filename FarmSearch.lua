local _, ns = ...

function ns.FarmSearchWords(value)
    local words = {}
    for word in value:lower():gmatch("%S+") do words[#words + 1] = word end
    return words
end

function ns.MatchesFarmSearch(lowercaseText, words)
    for _, word in ipairs(words) do
        if not lowercaseText:find(word, 1, true) then return false end
    end
    return true
end

function ns.CreateFarmSearch(parent, width, hint, changed)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 24)
    box:SetAutoFocus(false)
    box:SetMaxLetters(80)
    box:SetTextInsets(6, 26, 0, 0)
    local prompt = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    prompt:SetPoint("LEFT", 6, 0)
    prompt:SetText(hint)
    local clear = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
    clear:SetSize(22, 20)
    clear:SetPoint("RIGHT")
    clear:SetText("×")
    clear:Hide()
    clear:SetScript("OnClick", function() box:SetText(""); box:ClearFocus() end)
    box:SetScript("OnTextChanged", function(self)
        local value = self:GetText()
        prompt:SetShown(value == "")
        clear:SetShown(value ~= "")
        changed(ns.FarmSearchWords(value))
    end)
    box:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    local function releaseFocus(self) self:ClearFocus() end
    box:SetScript("OnEnterPressed", releaseFocus)
    box:SetScript("OnHide", releaseFocus)
    return box
end
