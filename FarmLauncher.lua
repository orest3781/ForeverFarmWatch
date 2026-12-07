local _, ns = ...
local events = CreateFrame("Frame")
local button, angle, lastX, lastY
local dragged

local function onMinimap()
    if button:GetParent() ~= Minimap then return false end
    if not lastX then return true end
    -- Button collectors can either reparent the button or give it a new anchor.
    local point, parent, relative, x, y = button:GetPoint(1)
    return point == "CENTER" and parent == Minimap and relative == "CENTER"
        and math.abs(x - lastX) < 0.5 and math.abs(y - lastY) < 0.5
end

local function place()
    if not onMinimap() then return end
    local radians = math.rad(angle)
    local x, y = math.cos(radians), math.sin(radians)
    if GetMinimapShape and GetMinimapShape() == "SQUARE" then
        local edge = math.max(math.abs(x), math.abs(y))
        x, y = x / edge, y / edge
    end
    lastX = x * (Minimap:GetWidth() / 2 + 3)
    lastY = y * (Minimap:GetHeight() / 2 + 3)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", lastX, lastY)
end

local function moveToCursor()
    if not onMinimap() then return end
    local mapX, mapY = Minimap:GetCenter()
    if not mapX then return end
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    x = (x / scale - mapX) / (Minimap:GetWidth() / 2 + 3)
    y = (y / scale - mapY) / (Minimap:GetHeight() / 2 + 3)
    if x == 0 and y == 0 then return end
    angle = math.deg(math.atan2(y, x)) % 360
    place()
end

local function hideTooltip(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function stopDrag(self)
    if self:GetScript("OnUpdate") ~= moveToCursor then return end
    self:SetScript("OnUpdate", nil)
    ForeverFarmWatchDB.minimapAngle = angle
end

local function create()
    if button or not Minimap then return end
    events:UnregisterAllEvents()
    if type(ForeverFarmWatchDB) ~= "table" then ForeverFarmWatchDB = {} end
    local saved = ForeverFarmWatchDB.minimapAngle
    angle = type(saved) == "number" and saved >= 0 and saved < 360 and saved or 155

    button = CreateFrame("Button", "ForeverFarmWatchMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    button.border = button:CreateTexture(nil, "OVERLAY")
    button.border:SetSize(53, 53)
    button.border:SetPoint("TOPLEFT")
    button.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(20, 20)
    button.icon:SetPoint("TOPLEFT", 6, -5)
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button.icon:SetTexture("Interface\\Icons\\INV_Misc_Herb_07")
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnMouseDown", function() dragged = false end)
    button:SetScript("OnClick", function()
        if not dragged then ForeverFarmWatch_Toggle() end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Farm Watch")
        local run = ns.GetActiveRouteRun and ns.GetActiveRouteRun()
        if run then
            GameTooltip:AddLine(("Recording %s · %s"):format(run.name, ns.FormatRunTime(run.elapsed)), 0.70, 0.91, 0.84, true)
        end
        local db = ns.GetCharacterSettings and ns.GetCharacterSettings()
        if db and db.craftPin then
            GameTooltip:AddLine("Pinned craft: " .. db.craftPin.name, 1, 0.84, 0.55, true)
        end
        GameTooltip:AddLine("Click to open or close Farm Watch.", 1, 1, 1)
        if onMinimap() then GameTooltip:AddLine("Drag to move around the minimap.", 0.70, 0.88, 0.80) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", hideTooltip)
    button:SetScript("OnDragStart", function(self)
        if not onMinimap() then return end
        dragged = true
        hideTooltip(self)
        moveToCursor()
        self:SetScript("OnUpdate", moveToCursor)
    end)
    button:SetScript("OnDragStop", stopDrag)
    button:SetScript("OnHide", function(self)
        stopDrag(self)
        hideTooltip(self)
    end)
    place()
    Minimap:HookScript("OnSizeChanged", place)
    Minimap:HookScript("OnShow", place)
end

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", create)
