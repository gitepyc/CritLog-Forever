local _, CritLog = ...

-- Death sounds without the combat log: party/raid members' dead state is
-- still readable through the unit API, so a member switching from alive
-- to dead is a death. Feign Death is excluded via UnitIsFeignDeath. The
-- player's own death is PLAYER_DEAD, a boss kill is ENCOUNTER_END.
CritLog.Deaths = {}

-- Last known dead state per group member GUID. A member without a known
-- state (just joined, after a loading screen) only gets a baseline, never
-- a sound - otherwise joining a group with a dead member would play one.
local deadByGUID = {}

-- Members currently feigning death, so the debug log notes it once per
-- feign instead of on every UNIT_HEALTH.
local feigningByGUID = {}

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function isGroupUnit(unit)
    return type(unit) == "string" and (unit:match("^party%d+$") or unit:match("^raid%d+$")) ~= nil
end

-- true/false, or nil when the state can't be read. A Feign Death member is
-- not dead; the second return value is "feign" in that case.
local function isDead(unit)
    local dead = UnitIsDeadOrGhost(unit)
    if isSecret(dead) then
        return nil
    end
    if not dead then
        return false
    end
    if UnitIsFeignDeath then
        local feign = UnitIsFeignDeath(unit)
        if isSecret(feign) then
            return nil
        end
        if feign then
            return false, "feign"
        end
    end
    return true
end

local function unitGUID(unit)
    local guid = UnitGUID(unit)
    if guid == nil or isSecret(guid) then
        return nil
    end
    return guid
end

local function forEachGroupUnit(callback)
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            callback("raid"..i)
        end
    else
        for i = 1, GetNumSubgroupMembers() do
            callback("party"..i)
        end
    end
end

local function playMemberDeathSounds(unit)
    local name = UnitName(unit)
    if isSecret(name) then
        name = nil
    end
    local role = UnitGroupRolesAssigned(unit)
    if isSecret(role) then
        role = nil
    end

    local groups = CritLogForeverDB.playerGroups
    local matchesMode = CritLog.Filters.matchesDetectionMode
    local function inRoster(kind)
        return name ~= nil and tContains(groups[kind], name)
    end
    local hasRole = role ~= nil

    local roles = { dps = "dpsDeath", tank = "tankDeath", heal = "healDeath" }
    local modes = {
        dps = CritLogForeverDB.DpsDetectionMode,
        tank = CritLogForeverDB.TankDetectionMode,
        heal = CritLogForeverDB.HealDetectionMode,
    }
    local roleMatch = {
        dps = hasRole and CritLog.Filters.isAssignedDps(role),
        tank = hasRole and CritLog.Filters.isAssignedTank(role),
        heal = hasRole and CritLog.Filters.isAssignedHealer(role),
    }

    local chosen, details = {}, {}
    for _, kind in ipairs({ "dps", "tank", "heal" }) do
        local rosterMatch = inRoster(kind)
        table.insert(details, string.format("%s[mode=%s role=%s roster=%s]",
            kind, tostring(modes[kind]), tostring(roleMatch[kind]), tostring(rosterMatch)))
        if matchesMode(modes[kind], roleMatch[kind], rosterMatch) then
            table.insert(chosen, kind)
            CritLog:PlaySound(CritLog.Constants.sounds[roles[kind]], "group death "..kind)
        end
    end

    CritLog.Debug.Log("DEATH", "group death unit=%s name=%s role=%s %s sound=%s", unit, name, role,
        table.concat(details, " "),
        #chosen > 0 and table.concat(chosen, ",") or "none (no detection mode matched)")
end

-- Re-reads every member without playing anything (roster change, loading
-- screen). Members who left are dropped.
function CritLog.Deaths.Baseline()
    deadByGUID = {}
    feigningByGUID = {}
    forEachGroupUnit(function(unit)
        local guid = unitGUID(unit)
        local playerGUID = unitGUID("player")
        if not guid or not playerGUID or guid == playerGUID then
            return
        end
        deadByGUID[guid] = isDead(unit)
    end)
end

-- UNIT_HEALTH/UNIT_FLAGS for any unit; only party/raid tokens matter.
function CritLog.Deaths.OnUnitChanged(unit)
    if isSecret(unit) or not isGroupUnit(unit) then
        return
    end
    local guid = unitGUID(unit)
    local playerGUID = unitGUID("player")
    if not guid or not playerGUID or guid == playerGUID then
        return
    end
    local dead, reason = isDead(unit)
    if dead == nil then
        return
    end
    local previous = deadByGUID[guid]
    deadByGUID[guid] = dead
    local feigning = reason == "feign"
    if feigning and not feigningByGUID[guid] and previous == false then
        CritLog.Debug.Log("DEATH", "ignored unit=%s name=%s reason=%s", unit, UnitName(unit), "feign death")
    end
    feigningByGUID[guid] = feigning or nil
    if dead and previous == false then
        playMemberDeathSounds(unit)
    elseif dead and previous == nil then
        CritLog.Debug.Log("DEATH", "ignored unit=%s name=%s reason=%s", unit, UnitName(unit), "no alive baseline")
    end
end

function CritLog.Deaths.OnPlayerDead()
    CritLog.Debug.Log("DEATH", "player dead soundFlag=%s", CritLogForeverDB.PlayerSoundFlag)
    if CritLogForeverDB.PlayerSoundFlag then
        CritLog:PlaySound(CritLog.Constants.sounds.playerDeath, "player death")
    end
end

function CritLog.Deaths.OnEncounterEnd(success)
    if isSecret(success) then
        return
    end
    if success == 1 and CritLogForeverDB.BossSoundFlag then
        CritLog:PlaySound(CritLog.Constants.sounds.bossDeath, "boss kill")
    end
end
