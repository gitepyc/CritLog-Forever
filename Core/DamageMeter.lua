local _, CritLog = ...

-- Fight highscores from the client's built-in damage meter (C_DamageMeter).
-- WoW Forever blocks the combat log for addons, but the damage meter keeps
-- one session per fight with every participant's total, per-second value
-- and per-spell breakdown. Its values are secret while in combat, so all
-- reads happen after combat, retried while they are still secret.
--
-- Each read walks the newest MAX_SESSIONS sessions, not just the last
-- one: a session can still grow shortly after a kill, and a fight that
-- ended while values stayed secret is picked up on the next read.
-- Core/Records.lua's upsertFightRecord keeps that idempotent.
CritLog.DamageMeter = {}

local MAX_SESSIONS = 20
local MAX_RETRIES = 5
local RETRY_DELAY = 1

-- Marker for "the value exists but is still secret".
local SECRET = {}

-- Bumped on every pull; a pending (retrying) read whose token no longer
-- matches stops, so a read never runs into the next fight.
local fightToken = 0

-- Boss kill waiting for its chat summary, see OnEncounterEnd.
local pendingSummary

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function available()
    return C_DamageMeter ~= nil
        and C_DamageMeter.GetAvailableCombatSessions ~= nil
        and C_DamageMeter.GetCombatSessionFromID ~= nil
        and Enum ~= nil and Enum.DamageMeterType ~= nil
end

-- The local player's value for one session and record kind. Returns nil
-- when there is nothing to record, SECRET when the value can't be read yet.
local function readMine(sessionID, kindDef)
    local meterType = Enum.DamageMeterType[kindDef.meterType]
    if meterType == nil then
        return nil
    end
    local session = C_DamageMeter.GetCombatSessionFromID(sessionID, meterType)
    local sources = session and session.combatSources
    if not sources then
        return nil
    end
    for _, source in ipairs(sources) do
        if isSecret(source.isLocalPlayer) then
            return SECRET
        end
        if source.isLocalPlayer then
            local amount = source[kindDef.field]
            if isSecret(amount) then
                return SECRET
            end
            if type(amount) ~= "number" or amount < 1 then
                return nil
            end
            return math.floor(amount)
        end
    end
    return nil
end

-- Newest-last list of {id, name, isBoss} for the sessions to read.
-- Second return: true if any session's ID or name was still secret.
local function recentSessions()
    local list = C_DamageMeter.GetAvailableCombatSessions() or {}
    local sessions, hadSecret, secretCount = {}, false, 0
    for i = math.max(1, #list - MAX_SESSIONS + 1), #list do
        local info = list[i]
        if isSecret(info.sessionID) or isSecret(info.name) then
            hadSecret = true
            secretCount = secretCount + 1
        elseif type(info.sessionID) == "number" then
            local name, isBoss = CritLog.Records.parseSessionName(info.name)
            table.insert(sessions, { id = info.sessionID, name = name or "?", isBoss = isBoss })
        end
    end
    return sessions, hadSecret, secretCount
end

-- Index and entry of a session's record in a category's list, or nil.
local function findEntry(list, key)
    for index, entry in ipairs(list) do
        if entry.session == key then
            return index, entry
        end
    end
    return nil
end

local function describeRead(value)
    if value == SECRET then
        return "SECRET"
    end
    return tostring(value)
end

-- Session IDs restart with the client's damage meter (login, meter reset),
-- so the record key adds CritLogForeverDB.dmEpoch and the fight name.
local function sessionKey(session)
    return (CritLogForeverDB.dmEpoch or 0)..":"..session.id..":"..session.name
end

-- Sessions stay in the client's damage meter after their highscore entry
-- is deleted or reset, so a later scan would add them again. Two sets in
-- CritLogForeverDB, both keyed by sessionKey and cleared in NewEpoch:
--   seenSessions[key]          every session a scan in this epoch looked at
--   dismissedSessions[kind][key]  sessions a scan must not record for `kind`
local function seenSet()
    CritLogForeverDB.seenSessions = CritLogForeverDB.seenSessions or {}
    return CritLogForeverDB.seenSessions
end

local function dismissedSet(kind)
    CritLogForeverDB.dismissedSessions = CritLogForeverDB.dismissedSessions or {}
    CritLogForeverDB.dismissedSessions[kind] = CritLogForeverDB.dismissedSessions[kind] or {}
    return CritLogForeverDB.dismissedSessions[kind]
end

-- Keeps one session out of a category's highscores (a deleted entry).
function CritLog.DamageMeter.Dismiss(kind, key)
    if key then
        dismissedSet(kind)[key] = true
    end
end

-- Keeps every session seen so far out of a category's highscores (a
-- reset); only fights after this point are recorded again.
function CritLog.DamageMeter.DismissAllSeen(kind)
    local dismissed = dismissedSet(kind)
    for key in pairs(seenSet()) do
        dismissed[key] = true
    end
end

-- One pass over the recent sessions. Returns true if anything was still
-- secret (the caller retries).
local function scanSessions()
    local sessions, hadSecret, secretCount = recentSessions()
    local kinds = CritLog.Constants.recordKinds
    local newTops = {}
    local seen = seenSet()

    CritLog.Debug.Log("DM", "scan sessions=%d secretSkipped=%d", #sessions, secretCount)

    for _, session in ipairs(sessions) do
        local key = sessionKey(session)
        seen[key] = true
        local reads = {}
        for _, kind in ipairs(CritLog.Constants.recordOrder) do
            local kindDef = kinds[kind]
            if dismissedSet(kind)[key] then
                table.insert(reads, kind.."=dismissed")
            elseif session.isBoss or not kindDef.bossOnly then
                local amount = readMine(session.id, kindDef)
                table.insert(reads, kind.."="..describeRead(amount))
                if amount == SECRET then
                    hadSecret = true
                elseif amount then
                    local list = CritLogForeverDB.records[kind]
                    local _, before = findEntry(list, key)
                    local previousAmount = before and before.amount
                    local isNewTop = CritLog.Records.upsertFightRecord(list, {
                        amount = amount,
                        target = session.name,
                        session = key,
                    }, CritLog.Constants.maxTrackedEntries)
                    -- Only log what was stored: a value below the kept entries is
                    -- rejected (rank nil) and already shows in the DM session line.
                    local rank = findEntry(list, key)
                    if rank and (previousAmount == nil or amount > previousAmount) then
                        CritLog.Debug.Log("REC", (previousAmount == nil and "inserted" or "updated")
                            .." kind=%s amount=%d fight=%s rank=%d isNewTop=%s",
                            kind, amount, session.name, rank, isNewTop)
                    end
                    if isNewTop then
                        newTops[kind] = true
                    end
                end
            end
        end
        CritLog.Debug.Log("DM", "session id=%d name=%s isBoss=%s %s",
            session.id, session.name, session.isBoss, table.concat(reads, " "))
    end

    local announced = false
    for _, kind in ipairs(CritLog.Constants.recordOrder) do
        if newTops[kind] then
            print("CritLog Forever: new highscore! "..CritLog.Records.formatRecordTextColored(kind, 1))
            announced = true
        end
    end
    if announced then
        CritLog:PlayHighscoreSound()
    end
    CritLog:RefreshTitanPanelButton()

    return hadSecret
end

-- Chat summary for the newest boss session, see OnEncounterEnd.
local function printSummary(summary)
    local sessions = recentSessions()
    local boss
    for i = #sessions, 1, -1 do
        if sessions[i].isBoss then
            boss = sessions[i]
            break
        end
    end
    if not boss then
        CritLog.Debug.Log("BOSS", "summary skipped: no boss session found for %s", summary.name)
        return
    end

    local kinds = CritLog.Constants.recordKinds
    local function value(kind)
        local amount = readMine(boss.id, kinds[kind])
        if amount == nil or amount == SECRET then
            return "-"
        end
        return tostring(amount)
    end

    local damage, bossDps, heal = value("damage"), value("bossDps"), value("heal")
    CritLog.Debug.Log("BOSS", "summary printed boss=%s damage=%s bossDps=%s heal=%s crits=%d",
        boss.name, damage, bossDps, heal, summary.crits)
    print(string.format(
        "CritLog Forever: %s - damage %s (%s DPS), healing %s, %d crits on your target",
        boss.name, damage, bossDps, heal, summary.crits
    ))
end

local function readAfterCombat(token, attempt)
    if token ~= fightToken or InCombatLockdown() then
        CritLog.Debug.Log("DM", "read dropped attempt=%d: new pull started", attempt)
        return
    end

    local hadSecret = scanSessions()
    if hadSecret and attempt >= MAX_RETRIES then
        CritLog.Debug.Log("DM", "gave up attempt=%d: values still secret", attempt)
    end
    if hadSecret and attempt < MAX_RETRIES then
        CritLog.Debug.Log("DM", "still secret attempt=%d, retry in %d s", attempt, RETRY_DELAY)
        C_Timer.After(RETRY_DELAY, function()
            readAfterCombat(token, attempt + 1)
        end)
        return
    end

    if pendingSummary then
        local summary = pendingSummary
        pendingSummary = nil
        if CritLogForeverDB.FightSummaryFlag then
            printSummary(summary)
        end
    end
end

function CritLog.DamageMeter.StartRead()
    if not available() then
        return
    end
    local token = fightToken
    C_Timer.After(0, function()
        readAfterCombat(token, 1)
    end)
end

function CritLog.DamageMeter.OnCombatStart()
    fightToken = fightToken + 1
end

-- ENCOUNTER_END usually arrives while still in combat; the read started
-- by PLAYER_REGEN_ENABLED prints the summary. If combat already ended,
-- start a read here.
function CritLog.DamageMeter.OnEncounterEnd(encounterName, success, crits)
    if isSecret(success) or success ~= 1 then
        return
    end
    pendingSummary = { name = encounterName, crits = crits }
    if not InCombatLockdown() then
        CritLog.DamageMeter.StartRead()
    end
end

-- Session IDs start over: new login or a damage meter reset.
function CritLog.DamageMeter.NewEpoch()
    CritLogForeverDB.dmEpoch = (CritLogForeverDB.dmEpoch or 0) + 1
    CritLog.Debug.Log("ENV", "new epoch epoch=%d", CritLogForeverDB.dmEpoch)
    CritLogForeverDB.seenSessions = {}
    CritLogForeverDB.dismissedSessions = {}
end
