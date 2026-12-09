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

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function isGroupUnit(unit)
    return type(unit) == "string" and (unit:match("^party%d+$") or unit:match("^raid%d+$")) ~= nil
end

-- true/false, or nil when the state can't be read.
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
            return false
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

    CritLog:Debug("group death", name or "?", "role:", role or "n/a")

    local groups = CritLogForeverDB.playerGroups
    local matchesMode = CritLog.Filters.matchesDetectionMode
    local function inRoster(kind)
        return name ~= nil and tContains(groups[kind], name)
    end
    local hasRole = role ~= nil

    if matchesMode(CritLogForeverDB.DpsDetectionMode,
        hasRole and CritLog.Filters.isAssignedDps(role), inRoster("dps")) then
        CritLog:PlaySound(CritLog.Constants.sounds.dpsDeath)
    end
    if matchesMode(CritLogForeverDB.TankDetectionMode,
        hasRole and CritLog.Filters.isAssignedTank(role), inRoster("tank")) then
        CritLog:PlaySound(CritLog.Constants.sounds.tankDeath)
    end
    if matchesMode(CritLogForeverDB.HealDetectionMode,
        hasRole and CritLog.Filters.isAssignedHealer(role), inRoster("heal")) then
        CritLog:PlaySound(CritLog.Constants.sounds.healDeath)
    end
end

-- Re-reads every member without playing anything (roster change, loading
-- screen). Members who left are dropped.
function CritLog.Deaths.Baseline()
    deadByGUID = {}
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
    local dead = isDead(unit)
    if dead == nil then
        return
    end
    local previous = deadByGUID[guid]
    deadByGUID[guid] = dead
    if dead and previous == false then
        playMemberDeathSounds(unit)
    end
end

function CritLog.Deaths.OnPlayerDead()
    if CritLogForeverDB.PlayerSoundFlag then
        CritLog:PlaySound(CritLog.Constants.sounds.playerDeath)
    end
end

function CritLog.Deaths.OnEncounterEnd(success)
    if isSecret(success) then
        return
    end
    if success == 1 and CritLogForeverDB.BossSoundFlag then
        CritLog:PlaySound(CritLog.Constants.sounds.bossDeath)
    end
end
