local _, ns = ...
local events = CreateFrame("Frame")
local marker, cells = nil, {}
local inWorld, wanted, active
local RETURN_VIEW, PHOTO_DISTANCE = 2, 4.5
local restoreAfter, restoreAttempts = nil, 0

local function readableLevel(value)
    if issecretvalue and issecretvalue(value) then return end
    if type(value) == "number" and value >= 1 and value < math.huge and value == math.floor(value) then return value end
end

local function readStat(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end

local function wholeStat(value, minimum)
    if type(value) == "number" and value >= minimum and value <= 9007199254740991
        and value == math.floor(value) then return value end
end

local function placeName(value)
    if type(value) == "string" and value:find("%S") then return value end
end

local function captureStats()
    local stats = {
        moneyCopper = wholeStat(readStat(GetMoney), 0),
        maxHealth = wholeStat(readStat(UnitHealthMax, "player"), 1),
        zone = placeName(readStat(GetRealZoneText)) or placeName(readStat(GetZoneText)),
        subZone = placeName(readStat(GetSubZoneText)),
    }
    if next(stats) then return stats end
end

local function levelRows(name, realm, create)
    if not ForeverFarmWatchDB then
        if not create then return end
        ForeverFarmWatchDB = {}
    end
    local db = ForeverFarmWatchDB
    if create then
        db.levelScreenshots = db.levelScreenshots or {}
        db.levelScreenshots[realm] = db.levelScreenshots[realm] or {}
        db.levelScreenshots[realm][name] = db.levelScreenshots[realm][name] or {}
    end
    local roster = db.levelScreenshots and db.levelScreenshots[realm]
    return roster and roster[name]
end

function ns.DescribeLevelPhoto(level)
    local key, name, realm = ns.GetBankSellerIdentity()
    local rows = key and levelRows(name, realm)
    if not rows or not next(rows) then return "No level photos recorded for this character yet." end
    if not level then
        for savedLevel in pairs(rows) do
            if readableLevel(savedLevel) and (not level or savedLevel > level) then level = savedLevel end
        end
    end
    local row = rows[level]
    if not row then return "No photo recorded for that level." end
    local stats = row.stats
    if not stats then return ("Level %d photo has no recorded stats."):format(level) end
    local parts = {("Level %d photo"):format(level)}
    if stats.moneyCopper ~= nil then parts[#parts + 1] = ns.FormatMoney(stats.moneyCopper) end
    if stats.maxHealth then parts[#parts + 1] = ("%d max health"):format(stats.maxHealth) end
    if stats.zone then parts[#parts + 1] = stats.zone end
    if stats.subZone and stats.subZone ~= stats.zone then parts[#parts + 1] = stats.subZone end
    return table.concat(parts, " · ")
end

-- The watcher verifies these cells in the actual pixels and crops them off. A
-- timestamp alone cannot distinguish an unrelated manual screenshot.
local function showMarker(tag)
    if not marker then
        marker = CreateFrame("Frame", nil, WorldFrame)
        marker:SetFrameStrata("TOOLTIP")
        for i = 1, 32 do cells[i] = marker:CreateTexture(nil, "OVERLAY") end
    end
    local width, height = WorldFrame:GetWidth(), WorldFrame:GetHeight()
    local cellWidth = width / 64
    marker:SetSize(width / 2, height / 40)
    marker:SetPoint("TOPLEFT", WorldFrame, "TOPLEFT", width / 4, 0)
    local bits = 0xD3 * 16777216 + tag
    for i, cell in ipairs(cells) do
        local value = math.floor(bits / 2 ^ (32 - i)) % 2
        cell:SetColorTexture(value, value, value, 1)
        cell:SetSize(cellWidth, height / 40)
        cell:SetPoint("TOPLEFT", marker, "TOPLEFT", (i - 1) * cellWidth, 0)
    end
    marker:Show()
end

local function cameraPending()
    return ForeverFarmWatchCharDB and ForeverFarmWatchCharDB.levelPhotoRestorePending
end

local function recallCamera()
    if not cameraPending() then return true end
    local ok, result = pcall(SetView, RETURN_VIEW)
    if ok and result ~= false then
        ForeverFarmWatchCharDB.levelPhotoRestorePending = nil
        restoreAfter, restoreAttempts = nil, 0
        return true
    end
    restoreAttempts = restoreAttempts + 1
    restoreAfter = restoreAttempts < 3 and GetTime() + 1 or nil
    return false
end

local function readZoom()
    local ok, zoom = pcall(GetCameraZoom)
    if ok and not (issecretvalue and issecretvalue(zoom)) and type(zoom) == "number"
        and zoom >= 0 and zoom < math.huge then return zoom end
end

local function frameCamera(shot, now)
    if cameraPending() or type(SaveView) ~= "function" or type(SetView) ~= "function"
        or type(CenterCamera) ~= "function" or type(CameraZoomIn) ~= "function"
        or type(CameraZoomOut) ~= "function" then return false end
    local zoom = readZoom()
    if not zoom then return false end
    local okSpeed, speed = pcall(GetCVar, "cameraZoomSpeed")
    speed = okSpeed and not (issecretvalue and issecretvalue(speed)) and tonumber(speed)
    if not speed or not (speed > 0 and speed < math.huge) then speed = 20 end
    local ok, saved = pcall(SaveView, RETURN_VIEW)
    if not ok or saved == false then return false end
    ForeverFarmWatchCharDB = ForeverFarmWatchCharDB or {}
    ForeverFarmWatchCharDB.levelPhotoRestorePending = true
    shot.camera = true
    restoreAttempts = 0
    -- Native centering gives a view toward the horizon, including from overhead.
    -- Let WoW set the pitch. Reversing a timed tilt would drift at terrain limits.
    local centered, result = pcall(CenterCamera)
    local target = zoom >= 2 and math.min(zoom, PHOTO_DISTANCE) or PHOTO_DISTANCE
    local delta = zoom - target
    if centered and result ~= false and math.abs(delta) > 0.05 then
        centered, result = pcall(delta > 0 and CameraZoomIn or CameraZoomOut, math.abs(delta))
    end
    if not centered or result == false then
        shot.camera = nil
        recallCamera()
        return false
    end
    -- GetCameraZoom can report the destination before the visible animation ends.
    shot.ready = now + math.max(0.45, math.min(2, math.abs(delta) / speed + 0.12))
    shot.cameraDeadline = now + 2.5
    shot.targetZoom = target
    return true
end

local function maskForScreenshot(shot, now)
    shot.alpha = UIParent:GetAlpha()
    UIParent:SetAlpha(0)
    showMarker(shot.tag)
    shot.ready = now + 0.12
end

local function restoreScene()
    if marker then marker:Hide() end
    if active and active.alpha then
        if UIParent:GetAlpha() == 0 then UIParent:SetAlpha(active.alpha) end
        active.alpha = nil
    end
    if active and active.camera then
        active.camera = nil
        recallCamera()
    end
end

local function stopIfIdle()
    if not wanted and not active and not restoreAfter then events:SetScript("OnUpdate", nil) end
end

local function finish(success, interrupted)
    local shot = active
    if not shot then return end
    restoreScene()
    active = nil
    if shot.kind == "preview" then
        stopIfIdle()
        return
    elseif success and shot.requestedAt then
        local rows = levelRows(shot.name, shot.realm, true)
        rows[shot.level] = rows[shot.level] or {
            level = shot.level, kind = shot.kind, tag = shot.tag,
            requestedAt = shot.requestedAt, capturedAt = time(),
            localStamp = shot.localStamp, levelCap = shot.levelCap, stats = shot.stats,
        }
    elseif wanted == nil and (interrupted or shot.attempt < 3) then
        if interrupted then shot.attempt = shot.attempt - 1 end
        shot.ready = GetTime() + 1
        wanted = shot
    end
    stopIfIdle()
end

local function tick()
    local now = GetTime()
    if restoreAfter and now >= restoreAfter and inWorld and not InCombatLockdown() then
        recallCamera()
        stopIfIdle()
    end
    if active then
        if active.requestedAt then
            if now >= active.expires then finish(false)
            elseif active.alpha and now >= active.restoreAt then restoreScene() end
        elseif InCombatLockdown() or not inWorld or readableLevel(UnitLevel("player")) ~= active.level then
            finish(false, true)
        elseif now >= active.ready and active.targetZoom then
            local zoom = readZoom()
            if zoom and math.abs(zoom - active.targetZoom) > 0.2 and now < active.cameraDeadline then return end
            active.targetZoom = nil
            if active.kind == "preview" then active.ready = now + 1
            else maskForScreenshot(active, now) end
        elseif now >= active.ready and active.kind == "preview" then
            finish(false)
        elseif now >= active.ready then
            active.requestedAt = time()
            active.localStamp = date("%m%d%y_%H%M%S", active.requestedAt)
            active.expires, active.restoreAt = now + 5, now + 0.35
            active.stats = captureStats()
            if not pcall(Screenshot) then finish(false) end
        end
        return
    end
    if not wanted or not inWorld or now < wanted.ready then return end
    if InCombatLockdown() then
        wanted.ready = now + 0.5
        return
    end
    local level = readableLevel(UnitLevel("player"))
    if not level or (wanted.level and level < wanted.level) then
        wanted.ready = now + 0.5
        return
    end
    if wanted.level and level > wanted.level then
        -- The character has already left this level. Never label a later scene as an earlier one.
        wanted = nil
        stopIfIdle()
        return
    end
    local key, name, realm = ns.GetBankSellerIdentity()
    if not key then
        wanted.ready = now + 1
        return
    end
    local rows = levelRows(name, realm)
    if rows and rows[level] then
        wanted = nil
        stopIfIdle()
        return
    end
    local shot = wanted
    wanted, active = nil, shot
    shot.name, shot.realm, shot.level = name, realm, level
    shot.attempt = (shot.attempt or 0) + 1
    shot.requestedAt, shot.targetZoom = nil, nil
    shot.tag = math.random(1, 4095) * 4096 + math.random(0, 4095)
    local cap = readableLevel(GetMaxPlayerLevel and GetMaxPlayerLevel())
    shot.levelCap = cap and cap >= level and cap or nil
    if shot.kind ~= "level-up" or not frameCamera(shot, now) then maskForScreenshot(shot, now) end
end

function ns.PreviewLevelCamera()
    if not inWorld or InCombatLockdown() or active or wanted or cameraPending() then
        return false, "Try the camera preview when out of combat and the current capture is finished."
    end
    local shot = {kind = "preview", level = readableLevel(UnitLevel("player"))}
    if not shot.level or not frameCamera(shot, GetTime()) then
        if restoreAfter then events:SetScript("OnUpdate", tick) end
        return false, "Camera framing is unavailable."
    end
    active = shot
    events:SetScript("OnUpdate", tick)
    return true
end

local function request(level, kind, delay)
    if active and active.kind ~= "preview" and (level == nil or active.level == level) then return end
    if wanted and (level == nil or (level == wanted.level and wanted.kind == "level-up")) then return end
    wanted = {level = level, kind = kind, ready = GetTime() + delay}
    events:SetScript("OnUpdate", tick)
end

events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_LEAVING_WORLD")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("SCREENSHOT_SUCCEEDED")
events:RegisterEvent("SCREENSHOT_FAILED")
events:SetScript("OnEvent", function(_, event, value)
    if event == "PLAYER_ENTERING_WORLD" then
        inWorld = true
        if not (active and active.camera) and cameraPending() then recallCamera() end
        request(nil, "current-level", 2)
    elseif event == "PLAYER_LEVEL_UP" then
        local level = readableLevel(value)
        if level then request(level, "level-up", 0.5) end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if active then
            if active.requestedAt then restoreScene() else finish(false, true) end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if cameraPending() and not (active and active.camera) then
            if not recallCamera() then events:SetScript("OnUpdate", tick) end
        end
    elseif event == "PLAYER_LOGOUT" or event == "PLAYER_LEAVING_WORLD" then
        inWorld = false
        restoreScene()
        active, wanted = nil, nil
        restoreAfter = nil -- a blocked recall remains in the character save for next entry
        stopIfIdle()
    elseif active and active.requestedAt then
        finish(event == "SCREENSHOT_SUCCEEDED")
    end
end)
