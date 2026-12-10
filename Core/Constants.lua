local _, CritLog = ...

CritLog.soundPath = "Interface/AddOns/CritLogForever/media/sounds/"

CritLog.Constants = {
    -- Options for the dps/tank/heal death-sound detection mode dropdowns
    -- in the Death Sounds panel: choose whether the live assigned-role
    -- check, the roster/name-list fallback, both, or neither decides
    -- whether the sound plays. See Core/Filters.lua's matchesDetectionMode.
    detectionModes = {
        { value = "none", label = "None" },
        { value = "experimental", label = "Role" },
        { value = "roster", label = "Roster" },
        { value = "both", label = "Both" },
    },
    -- One entry per highscore category (see CritLogForeverDB.records in
    -- Persistence/Database.lua for the per-character lists). Every entry is
    -- one fight read from the client's damage meter (Core/DamageMeter.lua):
    -- `meterType` is the Enum.DamageMeterType name, `field` the value read
    -- from the player's combat source, `bossOnly` limits the category to
    -- boss encounter sessions. `colorScale` stretches the amount color
    -- thresholds (Core/Records.lua's amountColor) to the category's range.
    recordKinds = {
        damage = { label = "Fight damage", meterType = "DamageDone",
                   field = "totalAmount", colorScale = 10 },
        bossDps = { label = "Boss DPS", meterType = "DamageDone",
                    field = "amountPerSecond", bossOnly = true, colorScale = 0.1 },
        heal = { label = "Fight healing", meterType = "HealingDone",
                 field = "totalAmount", colorScale = 10 },
    },
    -- Fixed display order for the categories above - recordKinds and
    -- CritLogForeverDB.records are keyed by name, not ordered.
    recordOrder = { "damage", "bossDps", "heal" },
    -- Highscore List popup's "Post" dropdown (see UI/MainPanel.lua's
    -- postHighscores) - `value` doubles as the literal SendChatMessage
    -- channel argument for every entry except FOR_ME (a local print, not
    -- a real chat channel) and WHISPER (needs the extra target-name box).
    postChannels = {
        { label = "For me", value = "FOR_ME" },
        { label = "Guild", value = "GUILD" },
        { label = "Party", value = "PARTY" },
        { label = "Raid", value = "RAID" },
        { label = "Whisper", value = "WHISPER" },
    },
    -- Top-N per record category (fight damage, boss DPS, fight healing)
    -- instead of a single value, so records are a real list (each entry
    -- individually deletable in the options panel) rather than just the
    -- current best. Tracked and displayed counts differ: tracking more
    -- than is shown means deleting a couple of bad entries (e.g. false
    -- positives) doesn't need brand new fights to refill the visible
    -- list - the next-best already-tracked entries just shift into view
    -- immediately.
    maxTrackedEntries = 10,
    maxDisplayEntries = 5,
    sounds = {
        crit = "at_bam_babam.mp3",
        highscore = "Xtreme.mp3",
        dpsDeath = "wilhelm.ogg",
        playerDeath = "Toni.mp3",
        bossDeath = "FFX.mp3",
        tankDeath = "Tank.mp3",
        healDeath = "Angels.mp3",
        innervate = "Innervate.mp3",
        manaTide = "Manatide.mp3",
        bloodlust = "Bloodlust.mp3",
        powerInfusion = "Surprise.mp3",
        blessingOfProtection = "Bubble.mp3",
        divineIntervention = "divineInt.mp3",
        soulstone = "soulstone.mp3",
        readyCheck = "Ready.mp3",
        raidEnd = "raidend.mp3",
        wipe = "wipe.mp3",
        lottery = "lottery.mp3",
        -- roll1/69/100 hit exact values; roll5/roll10/roll95 are percentage
        -- bands - see Filters.classifyRoll for the exact thresholds.
        roll1 = "roll1.mp3",
        roll5 = "roll5.mp3",
        roll10 = "roll10.mp3",
        roll69 = "roll69.mp3",
        roll95 = "roll95.mp3",
        roll100 = "roll100.mp3",
        drums = "dkRapL.mp3",
        painSuppression = "Painsup.mp3",
        hymnOfHope = "HymnOfHope.mp3",
        evocation = "evo.mp3",
        mageTable = "Table.mp3",
        healthstoneRitual = "healthstone.mp3",
    },
    -- Display labels for the three roster categories - Persistence's
    -- migration and UI/RosterPanel.lua both need a consistent name/order
    -- for them.
    -- Keys `dps` and `heal` reflect the real role-based live check
    -- (isAssignedDps/isAssignedHealer), not a class guess.
    rosterKinds = {
        dps = { label = "Damage Dealer" },
        tank = { label = "Tank" },
        heal = { label = "Healer" },
    },
    chatTriggers = {
        raidEnd = { "raid ende", "raid end" },
        wipe = { "shit show", "wipe" },
        gamble = "CrossGambling: A new game has been started! Type 1 to join!",
    },
    -- Every slash command, shared by Commands.lua's `/clf help` and
    -- UI/HelpPanel.lua's Help panel - a single source of truth so the two
    -- can't drift apart. Split into named lists so the panel can lay
    -- General/Sounds out as two columns.
    --
    -- `cmd` must not contain a literal "|" - WoW FontStrings/chat treat it
    -- as the start of a color/texture escape sequence and can garble the
    -- rest of the line. Use "/" instead when a command lists sub-options.
    helpGeneral = {
        { cmd = "/clf", desc = "prints highscores (fight damage, boss DPS, fight healing)" },
        { cmd = "/clf reset", desc = "clears every highscore list" },
        { cmd = "/clf reset damage/bossdps/heal", desc = "clears one category's list" },
        { cmd = "/clf options -> Highscore List...", desc = "delete a single entry" },
        { cmd = "/clf splash", desc = "big \"CRIT\" text on screen for crits on your target (on by default)" },
        { cmd = "/clf summary", desc = "chat summary after a boss kill: damage, DPS, healing, crits on your target (on by default)" },
        { cmd = "/clf options (or /clf opt)", desc = "opens/closes the options panel" },
        { cmd = "/clf config", desc = "prints current settings" },
        { cmd = "/clf help", desc = "lists this" },
        { cmd = "/clf debug", desc = "writes a debug log to the CritLogForeverLog SavedVariable (off by default)" },
        { cmd = "/clf debug clear", desc = "empties the debug log" },
    },
    -- Order matches UI/SoundPanel.lua's row order. /clf mute stays first:
    -- it's the master switch for everything below, even though its own
    -- checkbox lives on the main options panel, not here.
    helpSounds = {
        { cmd = "/clf mute", desc = "master sound switch, overrides everything below (on by default)" },
        { cmd = "/clf sound", desc = "enables the \"BAM\" crit sound, which plays on crits when /clf allcrits is on (on by default)" },
        { cmd = "/clf hssound", desc = "sound on a new fight highscore (on by default)" },
        { cmd = "/clf allcrits", desc = "plays the BAM sound on every crit on your target, not just new highscores (off by default)" },
        { cmd = "/clf ready", desc = "sound when a ready check starts (on by default)" },
        { cmd = "/clf gamble", desc = "lottery sound (CrossGambling raid/party/guild chat trigger) (on by default)" },
        { cmd = "/clf roll", desc = "master switch for the 6 roll-result sounds (1, 69, 100, and three percentage bands) - see the Roll Sounds panel for each one individually (on by default)" },
    },
    -- Order matches UI/DeathSoundPanel.lua's actual row order (player,
    -- boss, then dps/tank/healer).
    helpDeathSounds = {
        { cmd = "/clf player", desc = "player death sound (on by default)" },
        { cmd = "/clf boss", desc = "boss death sound when a boss encounter ends with a kill (off by default)" },
        { cmd = "/clf dps/tank/healer", desc = "toggles that role's death sound for party/raid members off/on (\"None\"/\"Both\"); the options panel dropdown adds Role-only (live assigned role) or Roster-only (saved name list) - see the Death Sounds panel (Both by default)" },
    },
    -- Split into a title and a smaller two-line subtitle - UI/HelpPanel.lua
    -- renders these as two separate FontStrings so the subtitle can use a
    -- smaller font; Commands.lua's `/clf help` just joins them with a
    -- blank line.
    helpAboutTitle = "CritLog Forever",
    helpAboutSubtitle = "© by Epyc, 2026\n(original addon by Kîtten aka Chabo)",
}
