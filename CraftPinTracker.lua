local _, ns = ...
local tracker

local function create()
    local frame = CreateFrame("Button", "ForeverFarmWatchCraftPin", UIParent, "BackdropTemplate")
    frame:SetWidth(264)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    local db = ns.GetCharacterSettings()
    if db.craftPinX and db.craftPinY then
        frame:SetPoint("CENTER", UIParent, "CENTER", db.craftPinX, db.craftPinY)
    else
        frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 174)
    end
    frame:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=1})
    frame:SetBackdropColor(0.045, 0.075, 0.065, 0.94)
    frame:SetBackdropBorderColor(0.42, 0.36, 0.21, 0.9)
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local cx, cy = UIParent:GetCenter()
        db.craftPinX, db.craftPinY = x-cx, y-cy
    end)
    frame:SetScript("OnClick", function() ns.OpenNextCraft(true) end)
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("TOPLEFT", 10, -8)
    frame.title:SetWidth(244)
    frame.title:SetJustifyH("LEFT")
    frame.body = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.body:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -5)
    frame.body:SetWidth(244)
    frame.body:SetJustifyH("LEFT")
    frame.body:SetSpacing(3)
    return frame
end

function ns.RefreshCraftPinTracker()
    local pin = ns.GetCharacterSettings().craftPin
    if not pin then
        if tracker then tracker:Hide() end
        return
    end
    if not tracker then tracker = create() end
    tracker.title:SetText(pin.name)
    local plan, reason = ns.GetTailoringCraftPlan(pin.spellID)
    local lines = {}
    if plan then
        for _, row in ipairs(plan.rows) do
            if row.missing > 0 then
                lines[#lines+1] = ("%s  %d / %d"):format(row.name, row.have, row.need)
                lines[#lines+1] = "|cffdfc48c" .. row.action .. "|r"
            end
        end
        if #lines == 0 then lines[1] = "|cff9bdfa1Ready to craft|r" end
    else
        lines[1] = reason
    end
    tracker.body:SetText(table.concat(lines, "\n"))
    tracker:SetHeight(23 + tracker.title:GetStringHeight() + tracker.body:GetStringHeight())
    tracker:Show()
end
