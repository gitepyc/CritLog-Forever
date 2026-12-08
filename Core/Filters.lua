local _, CritLog = ...

-- Pure eligibility/matching rules: given already-resolved values (a role,
-- a roll result, ...), decide yes/no. No WoW API calls in this file -
-- resolving those values from a live unit token is Core/Deaths.lua's job.
-- That split keeps these rules testable outside the game (plain Lua, see
-- tests/spec).
CritLog.Filters = {}

-- DPS is not a class, it's the real in-game 3-role system's third bucket:
-- Tank, Healer, or everyone else - a Mage counts exactly like a Warrior
-- does, as long as neither is currently assigned Tank or Healer.
function CritLog.Filters.isAssignedDps(role)
    return role ~= "TANK" and role ~= "HEALER"
end

-- True only if the unit currently has the Tank role explicitly assigned
-- (raid-frame role icons, or equivalent). Assigned role only reflects a
-- role someone actually set - a real tank who was never manually flagged
-- reports "NONE". Known blind spot, accepted rather than solved: not
-- falling back to a class-based guess, since that would flag every
-- non-tanking Warrior/Paladin/Druid too. The playerGroups.tank
-- name-roster fallback in Core/Deaths.lua covers this gap.
function CritLog.Filters.isAssignedTank(role)
    return role == "TANK"
end

-- Same reasoning as isAssignedTank above, for Healer - a raid role, not a
-- class, deliberately not Priest-specific: a Holy Paladin's death counts
-- here exactly like a Priest's. Same known blind spot; the
-- playerGroups.heal name-roster fallback in Core/Deaths.lua covers it.
function CritLog.Filters.isAssignedHealer(role)
    return role == "HEALER"
end

-- Decides whether a dps/tank/heal death sound should play, given
-- the selected detection mode and the two already-computed match results
-- (live role check, and name-roster check). "none"
-- (or any unrecognized value) always returns false - deliberately fails
-- closed rather than falling back to some other mode if CritLogForeverDB ever
-- holds something unexpected.
function CritLog.Filters.matchesDetectionMode(mode, liveMatch, rosterMatch)
    if mode == "experimental" then
        return liveMatch
    end
    if mode == "roster" then
        return rosterMatch
    end
    if mode == "both" then
        return liveMatch or rosterMatch
    end
    return false
end

-- Classifies a /roll result into a Constants.sounds key, or nil for a roll
-- that doesn't hit any of the specific values/bands below. Requires
-- rollMin == 1 (a loot roll like /roll 1 5 starts elsewhere and is
-- ignored); any custom range starting at 1 (e.g. /roll 1-1000) is
-- classified too, not just 1-100.
--
-- roll1/roll100/roll69 are exact-value matches, checked first, so a
-- literal roll of 1 always plays roll1, never one of the percentage bands
-- below. roll5/roll10/roll95 are percentage bands (<8% / 8-12% / >=92% of
-- rollMax) - naturally unreachable for a small custom range, which just
-- falls silent instead of needing an explicit floor.
function CritLog.Filters.classifyRoll(rollResult, rollMin, rollMax)
    if rollMin ~= 1 then
        return nil
    end

    if rollResult == rollMax then
        return "roll100"
    elseif rollResult == 1 then
        return "roll1"
    elseif rollResult == 69 then
        return "roll69"
    elseif rollResult >= 92 * rollMax / 100 then
        return "roll95"
    elseif rollResult < 8 * rollMax / 100 then
        return "roll5"
    elseif rollResult <= 12 * rollMax / 100 then
        return "roll10"
    end

    return nil
end
