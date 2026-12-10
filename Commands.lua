local _, CritLog = ...

local function toggle(field, enabledMessage, disabledMessage)
    CritLogForeverDB[field] = not CritLogForeverDB[field]
    if CritLogForeverDB[field] then
        print(enabledMessage.." ("..tostring(CritLogForeverDB[field])..")")
    else
        print(disabledMessage.." ("..tostring(CritLogForeverDB[field])..")")
    end
end

-- DPS/tank/heal death sounds are a 4-way mode (Core/Constants.lua's
-- detectionModes), not a plain flag - this command only flips between
-- off ("none") and the default ("both"). For "experimental"/"roster"
-- only, use `/clf options` -> Sound Settings -> Death Sounds.
local function toggleDetectionMode(field, label)
    if CritLogForeverDB[field] == "none" then
        CritLogForeverDB[field] = "both"
        print("CritLog "..label.." On (both) - see /clf options for Role/Roster only")
    else
        CritLogForeverDB[field] = "none"
        print("CritLog "..label.." Off (none)")
    end
end

local function printHelpSection(title, entries)
    print("-- "..title.." --")
    for _, entry in ipairs(entries) do
        print(entry.cmd..": "..entry.desc)
    end
end

-- Shared with the Help panel (UI/HelpPanel.lua's CritLog:ShowHelp) so chat
-- and the in-game panel can't drift out of sync with each other. The panel
-- lays General/Sounds out as two side-by-side columns; chat is inherently
-- linear, so this just prints each named list in sequence instead.
local function printHelp()
    printHelpSection("General", CritLog.Constants.helpGeneral)
    printHelpSection("Sounds", CritLog.Constants.helpSounds)
    printHelpSection("Death Sounds", CritLog.Constants.helpDeathSounds)
    print(CritLog.Constants.helpAboutTitle.."\n"..CritLog.Constants.helpAboutSubtitle)
end

local function printConfig()
    print("/clf mute: "..tostring(CritLogForeverDB.MasterSoundFlag))
    print("/clf sound: "..tostring(CritLogForeverDB.SoundFlag))
    print("/clf hssound: "..tostring(CritLogForeverDB.HighscoreSoundFlag))
    print("/clf allcrits: "..tostring(CritLogForeverDB.AllCritFlag))
    print("/clf splash: "..tostring(CritLogForeverDB.CritSplashFlag))
    print("/clf summary: "..tostring(CritLogForeverDB.FightSummaryFlag))
    print("/clf debug: "..tostring(CritLogForeverDB.DebugFlag))
    print("/clf ready: "..tostring(CritLogForeverDB.ReadySoundFlag))
    print("/clf roll: "..tostring(CritLogForeverDB.RollSoundFlag))
    print("/clf gamble: "..tostring(CritLogForeverDB.GambleSoundFlag))
    print("------------")
    print("/clf healer: "..CritLogForeverDB.HealDetectionMode)
    print("/clf dps: "..CritLogForeverDB.DpsDetectionMode)
    print("/clf tank: "..CritLogForeverDB.TankDetectionMode)
    print("/clf boss: "..tostring(CritLogForeverDB.BossSoundFlag))
    print("/clf player: "..tostring(CritLogForeverDB.PlayerSoundFlag))
end

-- Prints only the current best (#1) per category - the same summary the
-- main options panel shows inline. The full top-N list with individual
-- delete buttons is `/clf options` -> "Highscore List...".
local function printHighscores()
    for _, kind in ipairs(CritLog.Constants.recordOrder) do
        print(CritLog.Records.formatRecordTextColored(kind, 1))
    end
    print("/clf help for list of commands")
end

-- Commands of the original addon whose feature needs the combat log,
-- which WoW Forever blocks for addons - they only print a notice.
local COMBAT_LOG_COMMANDS = {
    level = true, whitehit = true, xtreme = true, aura = true, bosskill = true,
}

-- `/clf reset <word>` -> record kind.
local RESET_KINDS = { damage = "damage", bossdps = "bossDps", heal = "heal" }

function CritLog:PrintCritLogs(message)
    local command = (message or ""):lower():match("^%s*(.-)%s*$")

    if COMBAT_LOG_COMMANDS[command] then
        print("CritLog Forever: /clf "..command.." is not available - WoW Forever blocks combat log access for addons.")
        return
    end

    -- Same confirmation dialogs the options panel's reset buttons use
    -- (CRITLOGFOREVER_RESET_ALL_HIGHSCORES/CRITLOGFOREVER_RESET_CATEGORY, registered in
    -- UI/MainPanel.lua/UI/Shared.lua, loaded before this file per
    -- CritLogForever.toc).
    if command == "reset" then
        CritLog.UI.showConfirmation("CRITLOGFOREVER_RESET_ALL_HIGHSCORES")
    elseif command:match("^reset ") and RESET_KINDS[command:sub(7)] then
        local kind = RESET_KINDS[command:sub(7)]
        CritLog.UI.showConfirmation("CRITLOGFOREVER_RESET_CATEGORY", CritLog.Constants.recordKinds[kind].label, nil, { kind = kind })
    elseif command == "mute" then
        toggle(
            "MasterSoundFlag",
            "CritLog: all sounds enabled",
            "CritLog: all sounds muted"
        )
    elseif command == "sound" then
        CritLogForeverDB.SoundFlag = not CritLogForeverDB.SoundFlag
        if CritLogForeverDB.SoundFlag then
            print("CritLog Sounds On")
        else
            print("CritLog Sounds Off")
        end
    elseif command == "hssound" then
        toggle(
            "HighscoreSoundFlag",
            "CritLog highscore sound On",
            "CritLog highscore sound Off"
        )
    elseif command == "allcrits" then
        CritLogForeverDB.AllCritFlag = not CritLogForeverDB.AllCritFlag
        if CritLogForeverDB.AllCritFlag then
            print("Sound for all crits On("..tostring(CritLogForeverDB.AllCritFlag)..")")
        else
            print("Sound for all crits Off ("..tostring(CritLogForeverDB.AllCritFlag)..")")
        end
    elseif command == "splash" then
        toggle(
            "CritSplashFlag",
            "CritLog crit splash On",
            "CritLog crit splash Off"
        )
    elseif command == "summary" then
        toggle(
            "FightSummaryFlag",
            "CritLog boss fight summary On",
            "CritLog boss fight summary Off"
        )
    elseif command == "ready" then
        toggle(
            "ReadySoundFlag",
            "CritLog ReadyCheckSound On",
            "CritLog ReadyCheckSound Off"
        )
    elseif command == "roll" then
        toggle(
            "RollSoundFlag",
            "CritLog RollSound On",
            "CritLog RollSound Off"
        )
    elseif command == "gamble" then
        toggle(
            "GambleSoundFlag",
            "CritLog GambleSound On",
            "CritLog GambleSound Off"
        )
    elseif command == "healer" then
        toggleDetectionMode("HealDetectionMode", "HealerSound")
    elseif command == "dps" then
        toggleDetectionMode("DpsDetectionMode", "Damage Dealer Sound")
    elseif command == "player" then
        toggle(
            "PlayerSoundFlag",
            "CritLog PlayerDeathSound On",
            "CritLog PlayerDeathSound Off"
        )
    elseif command == "tank" then
        toggleDetectionMode("TankDetectionMode", "TankSound")
    elseif command == "boss" then
        toggle(
            "BossSoundFlag",
            "CritLog BossSound On",
            "CritLog BossSound Off"
        )
    elseif command == "debug" then
        toggle(
            "DebugFlag",
            "CritLog debug log On",
            "CritLog debug log Off"
        )
    elseif command == "debug clear" then
        CritLog.Debug.Clear()
        print("CritLog debug log cleared")
    elseif command == "options" or command == "opt" then
        self:ShowOptions()
    elseif command == "help" then
        printHelp()
    elseif command == "config" then
        printConfig()
    else
        printHighscores()
    end
end

SLASH_CRITLOGFOREVER1, SLASH_CRITLOGFOREVER2 = "/clf", "/critlogforever"
SlashCmdList["CRITLOGFOREVER"] = function(message)
    CritLog:PrintCritLogs(message)
end
