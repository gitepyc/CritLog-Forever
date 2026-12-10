local _, CritLog = ...

-- Retail moved IsAddOnLoaded to C_AddOns.IsAddOnLoaded; fall back to the
-- older global for clients that don't have C_AddOns yet.
local isAddOnLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded

local frame = CreateFrame("Frame")

-- WoW Forever blocks the combat log for addons (registering
-- COMBAT_LOG_EVENT_UNFILTERED raises ADDON_ACTION_FORBIDDEN). Features
-- that only the combat log could drive (aura sounds, white-hit and
-- xtreme crits) have their option rows grayed out, see UI/Shared.lua's
-- needsCombatLog handling. The other combat-log-only commands just print
-- a notice.
CritLog.combatLogRestricted = true

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("READY_CHECK")
frame:RegisterEvent("CHAT_MSG_RAID_LEADER")
frame:RegisterEvent("CHAT_MSG_RAID")
frame:RegisterEvent("CHAT_MSG_PARTY")
frame:RegisterEvent("CHAT_MSG_GUILD")
frame:RegisterEvent("CHAT_MSG_SYSTEM")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("UNIT_COMBAT")
frame:RegisterEvent("UNIT_HEALTH")
frame:RegisterEvent("UNIT_FLAGS")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:RegisterEvent("PLAYER_DEAD")
frame:RegisterEvent("ENCOUNTER_START")
frame:RegisterEvent("ENCOUNTER_END")
-- Newer client event: registering an unknown event raises an error, so a
-- client without it just skips it.
pcall(frame.RegisterEvent, frame, "DAMAGE_METER_RESET")

-- Nothing runs before SavedVariables are loaded and SetDefaults ran: an
-- early UNIT_HEALTH would otherwise index a nil CritLogForeverDB.
local ready = false

frame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        ready = true
    end
    if ready then
        CritLog[event](CritLog, ...)
    end
end)

function CritLog:PLAYER_LOGIN()
    self:SetDefaults()
    self:PrintCritLogs()

    print("CritLog Forever: fight highscores come from the built-in damage meter; crit sounds and splash from hits on your target.")

    -- Optional TitanPanel status-bar button (UI/TitanButton.lua), gated
    -- here so it's completely inert when Titan isn't installed.
    if isAddOnLoaded("Titan") then
        self:InitTitanPanelButton()
    end
end

function CritLog:PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)
    if isInitialLogin then
        self.DamageMeter.NewEpoch()
    end
    self.Deaths.Baseline()
    self.Debug.Log("ENV", "entering world isInitialLogin=%s isReloadingUi=%s version=%s epoch=%d",
        isInitialLogin, isReloadingUi, self.version, CritLogForeverDB.dmEpoch or 0)
end

function CritLog:DAMAGE_METER_RESET()
    self.Debug.Log("ENV", "damage meter reset")
    self.DamageMeter.NewEpoch()
end

function CritLog:PLAYER_REGEN_DISABLED()
    self.DamageMeter.OnCombatStart()
    self.UnitCombat.OnCombatStart()
end

function CritLog:PLAYER_REGEN_ENABLED()
    self.DamageMeter.StartRead()
end

function CritLog:UNIT_HEALTH(unit)
    self.Deaths.OnUnitChanged(unit)
end

function CritLog:UNIT_FLAGS(unit)
    self.Deaths.OnUnitChanged(unit)
end

function CritLog:GROUP_ROSTER_UPDATE()
    self.Deaths.Baseline()
end

function CritLog:PLAYER_DEAD()
    self.Deaths.OnPlayerDead()
end

function CritLog:ENCOUNTER_START(encounterID, encounterName)
    self.Debug.Log("BOSS", "encounter start id=%s name=%s", encounterID, encounterName)
end

function CritLog:ENCOUNTER_END(encounterID, encounterName, _, _, success)
    self.Debug.Log("BOSS", "encounter end id=%s name=%s success=%s crits=%d",
        encounterID, encounterName, success, self.UnitCombat.fightCrits)
    self.Deaths.OnEncounterEnd(success)
    self.DamageMeter.OnEncounterEnd(encounterName, success, self.UnitCombat.fightCrits)
end

function CritLog:READY_CHECK()
    if CritLogForeverDB.ReadySoundFlag then
        self:PlaySound(self.Constants.sounds.readyCheck, "ready check")
    end
end
