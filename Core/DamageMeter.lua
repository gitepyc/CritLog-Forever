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

local function topSpellName(sessionID, meterType)
    if not C_DamageMeter.GetCombatSessionSourceFromID then
        return nil
    end
    local source = C_DamageMeter.GetCombatSessionSourceFromID(sessionID, meterType, UnitGUID("player"))
    local spell = source and source.combatSpells and source.combatSpells[1]
    if not spell or isSecret(spell.spellID) or type(spell.spellID) ~= "number" then
        return nil
    end
    local name = C_Spell.GetSpellName(spell.spellID)
    if isSecret(name) then
        return nil
    end
    return name
end

-- The local player's value for one session and record kind, plus the name
-- of their top spell. Returns nil when there is nothing to record, SECRET
-- when the value can't be read yet.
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
            return math.floor(amount), topSpellName(sessionID, meterType)
        end
    end
    return nil
end

-- Newest-last list of {id, name, isBoss} for the sessions to read.
-- Second return: true if any session's ID or name was still secret.
local function recentSessions()
    local list = C_DamageMeter.GetAvailableCombatSessions() or {}
    local sessions, hadSecret = {}, false
    for i = math.max(1, #list - MAX_SESSIONS + 1), #list do
        local info = list[i]
        if isSecret(info.sessionID) or isSecret(info.name) then
            hadSecret = true
        elseif type(info.sessionID) == "number" then
            local name, isBoss = CritLog.Records.parseSessionName(info.name)
            table.insert(sessions, { id = info.sessionID, name = name or "?", isBoss = isBoss })
        end
    end
    return sessions, hadSecret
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
    local sessions, hadSecret = recentSessions()
    local kinds = CritLog.Constants.recordKinds
    local newTops = {}
    local seen = seenSet()

    for _, session in ipairs(sessions) do
        local key = sessionKey(session)
        seen[key] = true
        for _, kind in ipairs(CritLog.Constants.recordOrder) do
            local kindDef = kinds[kind]
            if not dismissedSet(kind)[key] and (session.isBoss or not kindDef.bossOnly) then
                local amount, spellName = readMine(session.id, kindDef)
                if amount == SECRET then
                    hadSecret = true
                elseif amount then
                    local isNewTop = CritLog.Records.upsertFightRecord(CritLogForeverDB.records[kind], {
                        amount = amount,
                        name = spellName or "-",
                        target = session.name,
                        session = key,
                    }, CritLog.Constants.maxTrackedEntries)
                    if isNewTop then
                        newTops[kind] = true
                    end
                end
            end
        end
    end

    local announced = false
    for _, kind in ipairs(CritLog.Constants.recordOrder) do
        if newTops[kind] then
            print("CritLog Forever: new highscore! "..CritLog.Records.formatRecordTextColored(kind, 1))
            announced = true
        end
    end
    if announced then
        CritLog:PlayCritSound()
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
        CritLog:Debug("summary: no boss session found for", summary.name)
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

    print(string.format(
        "CritLog Forever: %s - damage %s (%s DPS), healing %s, %d crits on your target",
        boss.name, value("damage"), value("bossDps"), value("heal"), summary.crits
    ))
end

local function readAfterCombat(token, attempt)
    if token ~= fightToken or InCombatLockdown() then
        CritLog:Debug("damage meter read skipped: next pull started")
        return
    end

    local hadSecret = scanSessions()
    if hadSecret and attempt < MAX_RETRIES then
        CritLog:Debug("damage meter still secret, retry", attempt)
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
    CritLogForeverDB.seenSessions = {}
    CritLogForeverDB.dismissedSessions = {}
end
