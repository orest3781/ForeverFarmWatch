local _, ns = ...

local events, enabled, loggedIn
local itemFormats, moneyFormats, coinFormats
local recent, nextSweep = {}, 0

local function plain(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function escape(literal)
    return (literal:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

-- Keep argument positions for locales that put the quantity or guild share first.
local function compile(format, anchored)
    local parts, order = {}, {}
    local pos = 1
    while true do
        local first, last, index, kind = format:find("%%(%d*)%$?([sd%%])", pos)
        if not first then break end
        parts[#parts + 1] = escape(format:sub(pos, first - 1))
        if kind == "%" then
            parts[#parts + 1] = "%%"
        else
            order[#order + 1] = tonumber(index) or #order + 1
            parts[#parts + 1] = kind == "d" and "(%d+)" or "(.-)"
        end
        pos = last + 1
    end
    if #order == 0 then return end
    parts[#parts + 1] = escape(format:sub(pos))
    local pattern = table.concat(parts)
    return { pattern = anchored and ("^" .. pattern .. "$") or pattern, first = order[1] }
end

local function addFormat(list, format, anchored)
    if type(format) ~= "string" then return end
    local entry = compile(format, anchored)
    if entry then list[#list + 1] = entry end
    -- Some currencies use a different inflection for 1, 2 and 5, for example in Russian.
    local a, b, forms = format:find("|[47]([^;]+);")
    if a then
        for form in (forms .. ":"):gmatch("(.-):") do
            addFormat(list, format:sub(1, a - 1) .. form .. format:sub(b + 1), anchored)
        end
    end
end

local function initFormats()
    itemFormats, moneyFormats, coinFormats = {}, {}, {}
    addFormat(itemFormats, LOOT_ITEM_SELF_MULTIPLE, true)
    addFormat(itemFormats, LOOT_ITEM_SELF, true)
    addFormat(moneyFormats, YOU_LOOT_MONEY_GUILD, true)
    addFormat(moneyFormats, LOOT_MONEY_SPLIT_GUILD, true)
    addFormat(moneyFormats, YOU_LOOT_MONEY, true)
    addFormat(moneyFormats, LOOT_MONEY_SPLIT, true)
    for _, coin in ipairs({ {GOLD_AMOUNT, 10000}, {SILVER_AMOUNT, 100}, {COPPER_AMOUNT, 1} }) do
        local formats = {}
        addFormat(formats, coin[1], false)
        coinFormats[#coinFormats + 1] = { multiplier = coin[2], formats = formats }
    end
end

local function matchFormats(text, formats)
    for _, format in ipairs(formats) do
        local first, second = text:match(format.pattern)
        if first then
            if format.first == 2 then return second, first end
            return first, second
        end
    end
end

local iconValues = { gold = 10000, silver = 100, copper = 1 }
local function copperAmount(amount)
    amount = amount:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local total = 0
    for _, coin in ipairs(coinFormats) do
        local units = matchFormats(amount, coin.formats)
        local count = units and tonumber(units)
        if count then total = total + count * coin.multiplier end
    end
    if total > 0 then return total end
    for digits, texture in amount:gmatch("(%d+)%s*|T([^|]+)|t") do
        local color = texture:lower():match("ui%-(%a+)icon[:%.]")
        total = total + tonumber(digits) * (iconValues[color] or 0)
    end
    return total
end

local function duplicate(key)
    -- Chat lines have unique IDs. Deaths can repeat a spawn GUID after a respawn.
    local now = GetTime()
    if now >= nextSweep then
        for id, expiry in pairs(recent) do
            if expiry <= now then recent[id] = nil end
        end
        nextSweep = now + 15
    end
    if recent[key] and recent[key] > now then return true end
    recent[key] = now + (type(key) == "number" and 60 or 3)
end

local function recordKill(attacker, victim)
    attacker, victim = plain(attacker), plain(victim)
    if type(attacker) ~= "string" or type(victim) ~= "string" then return end
    if attacker ~= plain(UnitGUID("player")) and attacker ~= plain(UnitGUID("pet")) then return end
    local kind, npc = victim:match("^([A-Za-z]+)%-[^%-]+%-[^%-]+%-[^%-]+%-[^%-]+%-(%d+)%-")
    if (kind == "Creature" or kind == "Vehicle") and not duplicate(victim) then
        if enabled == "discover" or enabled == "camp" then
            ns.ObserveCampEvent("kill", tonumber(npc), victim)
        else ns.RecordRouteKill(tonumber(npc)) end
    end
end

local function onEvent(_, event, first, second, ...)
    if event == "PARTY_KILL" then
        recordKill(first, second)
        return
    end
    local message = plain(first)
    if type(message) ~= "string" then return end
    local lineID = plain(select(9, ...)) -- CHAT_MSG_* argument 11.
    if type(lineID) == "number" and lineID > 0 and duplicate(lineID) then return end
    if event == "CHAT_MSG_LOOT" then
        local link, count = matchFormats(message, itemFormats)
        local id = link and tonumber(link:match("|Hitem:(%d+)[^|]*|h"))
        local units = count and tonumber(count) or 1
        if id and id > 0 and units > 0 then
            if enabled == "discover" or enabled == "camp" then ns.ObserveCampEvent("loot", id, units, link)
            else ns.RecordRouteLoot(id, units, link) end
        end
    elseif event == "CHAT_MSG_MONEY" then
        local amount = matchFormats(message, moneyFormats)
        local copper = amount and copperAmount(amount)
        if copper and copper > 0 then
            if enabled == "discover" or enabled == "camp" then ns.ObserveCampEvent("coin", copper)
            else ns.RecordRouteCoin(copper) end
        end
    end
end

function ns.SetRunEventCapture(mode)
    if not mode and loggedIn and ns.GetCharacterSettings().discoverCamps ~= false then mode = "discover" end
    if mode == enabled then return end
    if mode ~= "camp" then ns.ResetCampDetection() end
    enabled = mode
    if not mode then
        if events then events:UnregisterAllEvents() end
        return
    end
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", onEvent)
        initFormats()
    end
    events:RegisterEvent("PARTY_KILL")
    -- Keep the triggering death in the same deduplication window when the run starts.
    if mode == "armed" then
        events:UnregisterEvent("CHAT_MSG_LOOT")
        events:UnregisterEvent("CHAT_MSG_MONEY")
    else
        events:RegisterEvent("CHAT_MSG_LOOT")
        events:RegisterEvent("CHAT_MSG_MONEY")
    end
end

function ns.SetCampDetectionEnabled(value)
    ns.GetCharacterSettings().discoverCamps = value
    if enabled == "camp" and not value then ns.StopRouteRun()
    elseif enabled == "discover" or not enabled then ns.SetRunEventCapture(false) end
end

local lifecycle = CreateFrame("Frame")
lifecycle:RegisterEvent("PLAYER_LOGIN")
lifecycle:RegisterEvent("PLAYER_LOGOUT")
lifecycle:SetScript("OnEvent", function(_, event)
    loggedIn = event == "PLAYER_LOGIN"
    if not loggedIn or not enabled then ns.SetRunEventCapture(false) end
end)
