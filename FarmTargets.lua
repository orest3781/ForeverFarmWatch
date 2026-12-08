local _, ns = ...

-- English client names for /targetexact, from the Forever creature records.
-- Both Blackmaw Champion IDs share a name and therefore one targeting button.
local names = {
    [3381] = "Southsea Brigand",
    [741] = "Dreaming Whelp", [2337] = "Dark Strand Voidcaller", [2345] = "Dun Garok Rifleman",
    [5616] = "Wastewander Thief", [5618] = "Wastewander Bandit",
    [3809] = "Ashenvale Bear", [4685] = "Ley Hunter",
    [157] = "Goretusk", [690] = "Cold Eye Basilisk",
    [755] = "Lost One Mudlurker",
    [1044] = "Flamesnorting Whelp", [1069] = "Crimson Whelp",
    [1821] = "Carrion Lurker", [1941] = "Rot Hide Graverobber",
    [2248] = "Cave Yeti", [2408] = "Snapjaw",
    [2725] = "Scalding Whelp", [2735] = "Lesser Rock Elemental",
    [2760] = "Burning Exile", [2761] = "Cresting Exile", [2762] = "Thundering Exile",
    [2969] = "Wiry Swoop", [3244] = "Greater Plainstrider",
    [3374] = "Bael'dun Excavator", [3415] = "Savannah Huntress",
    [3424] = "Thunderhawk Cloudscraper", [3924] = "Thistlefur Shaman",
    [4005] = "Deepmoss Creeper", [4007] = "Deepmoss Venomspitter",
    [4100] = "Screeching Harpy", [4151] = "Saltstone Crystalhide",
    [5419] = "Glasshide Basilisk", [7132] = "Toxic Horror",
    [7443] = "Shardtooth Mauler", [8602] = "Monstrous Plaguebat",
    [11735] = "Stonelash Scorpid", [11736] = "Stonelash Pincer", [11744] = "Dust Stormer",
    [249228] = "Fleshflay Ravener", [255394] = "Blackmaw Champion",
    [255901] = "Sand Crawler", [280422] = "Blackmaw Champion",
}

function ns.GetFarmCreatureName(id) return names[id] end

local events = CreateFrame("Frame")
local panel, tracker, shownIDs
local rows, rowsByID, units = {}, {}, {}
local width, rowHeight = 222, 34
local plateEvents = { "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    "PLAYER_TARGET_CHANGED", "UNIT_HEALTH", "PLAYER_ENTERING_WORLD" }

local function paint()
    for _, row in ipairs(rows) do
        if row:IsShown() then
            local selected = units.target == row
            local unit = selected and "target" or nil
            if not unit then
                for token, seen in pairs(units) do
                    if seen == row then unit = token; break end
                end
            end
            if row.portraitUnit ~= unit then
                if unit then SetPortraitTexture(row.portrait, unit)
                else row.portrait:SetTexture(132212) end -- Hunter's Mark
                row.portraitUnit = unit
            end
            local status = selected and "Selected" or unit and "Nearby" or "Click to target"
            if row.status:GetText() ~= status then
                row.status:SetText(status)
                if selected then row.status:SetTextColor(1, 0.82, 0.36)
                elseif unit then row.status:SetTextColor(0.45, 0.93, 0.66)
                else row.status:SetTextColor(0.70, 0.76, 0.74) end
            end
        end
    end
end

local function observe(unit)
    local guid = UnitGUID(unit)
    local row
    if not (issecretvalue and issecretvalue(guid)) and type(guid) == "string" then
        local id = guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
        row = rowsByID[tonumber(id)]
        if row then
            local dead = UnitIsDeadOrGhost(unit)
            -- Keep observing this token so a resurrected creature becomes nearby again.
            if (issecretvalue and issecretvalue(dead)) or dead then row = false end
        end
    end
    if units[unit] == row then return false end
    units[unit] = row
    return true
end

local function scanVisible()
    wipe(units)
    observe("target")
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if type(unit) == "string" then observe(unit) end
    end
    paint()
end

-- Anchor to screen coordinates so a protected row never protects the movable tracker.
function ns.PositionFarmTargets()
    if not shownIDs or InCombatLockdown() then return end
    local left, right, top = tracker:GetLeft(), tracker:GetRight(), tracker:GetTop()
    if not (left and right and top) then return end
    local scale = tracker:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local x = right * scale + 5
    if x + width > UIParent:GetWidth() then x = left * scale - width - 5 end
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, top * scale)
end

local function createPanel()
    panel = CreateFrame("Frame", "ForeverFarmWatchTargets", UIParent, "BackdropTemplate")
    panel:SetFrameStrata("MEDIUM")
    panel:SetClampedToScreen(true)
    panel:SetPoint("CENTER")
    panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 11,
        insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    panel:SetBackdropColor(0.048, 0.068, 0.071, 0.95)
    panel:SetBackdropBorderColor(0.39, 0.50, 0.47)
    panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.title:SetPoint("TOPLEFT", 10, -8)
end

local function createRow(index)
    local row = CreateFrame("Button", nil, panel, "SecureActionButtonTemplate")
    row:SetPoint("TOPLEFT", 5, -24 - (index - 1) * rowHeight)
    row:SetSize(width - 10, rowHeight)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    row:SetAttribute("type1", "macro")
    row.portrait = row:CreateTexture(nil, "ARTWORK")
    row.portrait:SetSize(25, 25)
    row.portrait:SetPoint("LEFT", 4, 0)
    row.nameLabel = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.nameLabel:SetPoint("TOPLEFT", 35, -2)
    row.status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.status:SetPoint("TOPLEFT", row.nameLabel, "BOTTOMLEFT", 0, -2)
    rows[index] = row
    return row
end

local function bindRows(ids)
    wipe(rowsByID)
    local byName, count = {}, 0
    for _, id in ipairs(ids) do
        local name = names[id]
        if name then
            if not byName[name] then
                count = count + 1
                local row = rows[count] or createRow(count)
                row.portraitUnit = false
                row:SetAttribute("macrotext1", "/targetexact " .. name)
                row.nameLabel:SetText(name)
                row:Show()
                byName[name] = row
            end
            rowsByID[id] = byName[name]
        end
    end
    for i = count + 1, #rows do rows[i]:Hide() end
    panel:SetSize(width, 29 + count * rowHeight)
    panel:Show()
    scanVisible()
end

function ns.SyncFarmTargets(card)
    tracker = card
    local ids = ns.GetFarmTargetNPCIDs(ns.GetTrackedFarmTarget())
    local settings = ns.GetCharacterSettings()
    local hidden = settings.hideFarmTargets
    if tracker then
        tracker.targets:SetShown(ids ~= nil and not settings.trackerCompact)
        tracker.targets:SetText(hidden and "Targets +" or "Targets −")
        tracker.zone:SetPoint("TOPRIGHT", tracker, "TOPRIGHT", ids and -75 or -9, -47)
    end
    local wanted = not hidden and not settings.trackerCompact and ids or nil
    if InCombatLockdown() then
        if shownIDs then
            panel.title:SetText(wanted == shownIDs and "Farm targets" or "Updates after combat")
        end
        return
    end
    if wanted ~= shownIDs then
        shownIDs = wanted
        for _, event in ipairs(plateEvents) do
            if wanted then events:RegisterEvent(event) else events:UnregisterEvent(event) end
        end
        if wanted then
            if not panel then createPanel() end
            bindRows(wanted)
        else
            panel:Hide()
            wipe(units)
        end
    end
    if shownIDs then
        panel.title:SetText("Farm targets")
        ns.PositionFarmTargets()
    end
end

events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("UI_SCALE_CHANGED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
events:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_REGEN_ENABLED" then
        ns.SyncFarmTargets(tracker)
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        ns.PositionFarmTargets()
    elseif shownIDs then
        if issecretvalue and issecretvalue(unit) then return end
        if event == "PLAYER_ENTERING_WORLD" then
            scanVisible()
        elseif event == "NAME_PLATE_UNIT_REMOVED" then
            if units[unit] ~= nil then units[unit] = nil; paint() end
        elseif event == "UNIT_HEALTH" then
            if (unit == "target" or units[unit] ~= nil) and observe(unit) then paint() end
        elseif observe(event == "PLAYER_TARGET_CHANGED" and "target" or unit) then
            paint()
        end
    end
end)
