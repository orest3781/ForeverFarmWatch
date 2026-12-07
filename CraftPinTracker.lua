local _, ns = ...
local tracker, pinnedPlan
local pinnedAction, pinnedLocation

function ns.GetPinnedCraftAction()
    return pinnedAction, pinnedLocation
end

-- Tooltips can reuse the carried-bag observation that drew the shopping list.
function ns.PinnedReagent(itemID)
    if not pinnedPlan then return end
    local need, have = 0, nil
    for _, row in ipairs(pinnedPlan.rows) do
        if row.id == itemID and not row.equipped then need, have = need + row.need, row.have end
    end
    if have then return pinnedPlan.recipe.n, need, have end
end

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
    local dragged
    frame:SetScript("OnMouseDown", function() dragged = false end)
    frame:SetScript("OnDragStart", function(self)
        dragged = true
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local cx, cy = UIParent:GetCenter()
        if x and y and cx and cy then db.craftPinX, db.craftPinY = x-cx, y-cy end
    end)
    frame:SetScript("OnClick", function() if not dragged then ns.OpenNextCraft(true) end end)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Pinned craft")
        GameTooltip:AddLine("Click to view the recipe. Drag to move the shopping list.", 0.87, 0.91, 0.88, true)
        GameTooltip:Show()
    end)
    local function hideTip(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end
    frame:SetScript("OnLeave", hideTip)
    frame:SetScript("OnHide", hideTip)
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("TOPLEFT", 10, -8)
    frame.title:SetWidth(244)
    frame.title:SetJustifyH("LEFT")
    frame.body = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.body:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -5)
    frame.body:SetWidth(244)
    frame.body:SetJustifyH("LEFT")
    frame.body:SetSpacing(3)
    frame.map = ns.CreateFarmMapButton(frame,0,0,90)
    frame.map:ClearAllPoints()
    frame.map:SetPoint("TOPLEFT",frame.body,"BOTTOMLEFT",0,-4)
    return frame
end

function ns.RefreshCraftPinTracker()
    local pin = ns.GetCharacterSettings().craftPin
    if not pin then
        pinnedPlan, pinnedAction, pinnedLocation = nil, nil, nil
        if tracker then tracker:Hide() end
        return
    end
    if not tracker then tracker = create() end
    tracker.title:SetText(pin.name)
    local plan, reason = ns.GetProfessionCraftPlan(pin.profession or "Tailoring", pin.spellID)
    pinnedPlan, pinnedAction, pinnedLocation = plan, nil, nil
    local lines = {}
    if plan then
        for _, row in ipairs(plan.rows) do
            if row.missing > 0 then
                if not pinnedAction then
                    pinnedAction = ("Need %d %s  ·  %s"):format(row.missing, row.name, row.action)
                    pinnedLocation = row.destination
                end
                lines[#lines+1] = ("%s  %d / %d"):format(row.name, row.have, row.need)
                lines[#lines+1] = "|cffdfc48c" .. row.action .. "|r"
            end
        end
        if #lines == 0 then
            pinnedAction = "Ready to craft"
            lines[1] = "|cff9bdfa1Ready to craft|r"
        end
    else
        pinnedAction = reason
        lines[1] = reason
    end
    tracker.body:SetText(table.concat(lines, "\n"))
    tracker.map:SetDestination(pinnedLocation)
    tracker:SetHeight(23 + tracker.title:GetStringHeight() + tracker.body:GetStringHeight() + (pinnedLocation and 27 or 0))
    tracker:Show()
end
