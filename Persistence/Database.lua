local _, CritLog = ...

-- Scalar defaults, back-filled into CritLogForeverDB on first load and
-- after every version change (see SetDefaults). Tables (roster, records,
-- dismissed/seen damage meter sessions) are seeded by MIGRATIONS below.
local DEFAULTS = {
    SoundFlag = true,
    AllCritFlag = false,
    CritSplashFlag = true,
    FightSummaryFlag = true,
    WhiteHitFlag = true,
    ReadySoundFlag = true,
    RollSoundFlag = true,
    GambleSoundFlag = true,
    AuraSoundFlag = true,
    BloodlustSoundFlag = true,
    InnervateSoundFlag = true,
    PowerInfusionSoundFlag = true,
    BlessingOfProtectionSoundFlag = true,
    DivineInterventionSoundFlag = true,
    ManaTideSoundFlag = true,
    SoulstoneSoundFlag = true,
    DrumsSoundFlag = true,
    PainSuppressionSoundFlag = true,
    HymnOfHopeSoundFlag = true,
    EvocationSoundFlag = true,
    MageTableSoundFlag = true,
    HealthstoneSoundFlag = true,
    PlayerSoundFlag = true,
    BossSoundFlag = false,
    BossKillFlag = true,
    XtremeSoundFlag = false,
    HighscoreSoundFlag = true,
    LevelFilterFlag = true,
    LevelDiffThreshold = 9,
    DebugFlag = false,
    MasterSoundFlag = true,
    -- Damage meter session IDs start over on every login/meter reset;
    -- this counter keeps record keys unique (Core/DamageMeter.lua).
    dmEpoch = 0,
    -- Highscore List popup's "Post" dropdown/target box (see
    -- UI/MainPanel.lua's postHighscores) - remembers the last-picked
    -- channel/whisper target between sessions, same as any other setting.
    -- FOR_ME (a local print, not a real chat channel) as the default
    -- rather than a real channel: a stray click on "Post" should never
    -- spam guild/raid chat by accident.
    PostChannel = "FOR_ME",
    PostWhisperTarget = "",
}

-- Seed for CritLogForeverDB.playerGroups on first install (migratePlayerGroups
-- below copies from this once; from then on only the CritLogForeverDB copy is
-- read or written). Editable per character via the options panel; serves
-- as the name-roster fallback when the live role detection in
-- Core/Deaths.lua finds no assigned role.
local PLAYER_GROUPS_DEFAULTS = {
    dps = {
        "Schnutz", "Synday", "Kamicaze", "Alcira", "Shocksx",
        "Dripperx", "Enry", "Feniara", "Lemonsoda", "Cindarr",
        "Truffi", "Gradba", "Zoiy",
    },
    tank = { "Truby", "Ketamartin", "Hïnatahÿuuga", "Kîtten" },
    heal = { "Ilenkov", "Epyç" },
}

-- One-time migration: copies PLAYER_GROUPS_DEFAULTS into CritLogForeverDB, so
-- they're editable per character. Guarded on CritLogForeverDB.playerGroups
-- itself, not the schema version, so it runs exactly once regardless of
-- which version a character upgrades from.
local function migratePlayerGroups()
    if CritLogForeverDB.playerGroups then
        return
    end

    CritLogForeverDB.playerGroups = {}
    for kind, names in pairs(PLAYER_GROUPS_DEFAULTS) do
        local copy = {}
        for _, name in ipairs(names) do
            table.insert(copy, name)
        end
        CritLogForeverDB.playerGroups[kind] = copy
    end
end

-- One list per highscore category (Core/Constants.lua's recordKinds).
local function seedRecords()
    CritLogForeverDB.records = CritLogForeverDB.records or {}
    for _, kind in ipairs(CritLog.Constants.recordOrder) do
        CritLogForeverDB.records[kind] = CritLogForeverDB.records[kind] or {}
    end
end

-- dps/tank/heal death sounds are a 4-way mode ("none"/"experimental"/
-- "roster"/"both", see Core/Constants.lua's detectionModes), "both" by
-- default.
local function seedDetectionModes()
    for _, field in ipairs({ "DpsDetectionMode", "TankDetectionMode", "HealDetectionMode" }) do
        if CritLogForeverDB[field] == nil then
            CritLogForeverDB[field] = "both"
        end
    end
end

-- Damage meter sessions kept out of the highscores after a delete or reset
-- (dismissed, per category) and the sessions scanned in the current epoch
-- (seen); see Core/DamageMeter.lua.
local function seedSessionSets()
    CritLogForeverDB.seenSessions = CritLogForeverDB.seenSessions or {}
    CritLogForeverDB.dismissedSessions = CritLogForeverDB.dismissedSessions or {}
    for _, kind in ipairs(CritLog.Constants.recordOrder) do
        CritLogForeverDB.dismissedSessions[kind] = CritLogForeverDB.dismissedSessions[kind] or {}
    end
end

-- Migrations, in the order they run. CritLogForeverDB.SchemaVersion (see
-- SetDefaults below) is this table's index after a migration has run, so
-- each one runs at most once per character. Append new migrations; never
-- reorder or remove existing ones.
local MIGRATIONS = {
    migratePlayerGroups,
    seedRecords,
    seedDetectionModes,
    seedSessionSets,
}

function CritLog:SetDefaults()
    local initialized = not CritLogForeverDB
    local upgraded = not initialized and CritLogForeverDB.Version ~= self.version

    if initialized then
        CritLogForeverDB = {}
    end

    if initialized or upgraded then
        for key, value in pairs(DEFAULTS) do
            if CritLogForeverDB[key] == nil then
                CritLogForeverDB[key] = value
            end
        end
        CritLogForeverDB.Version = self.version
    end

    -- DEFAULTS above only back-fills scalar fields; the migrations below
    -- seed the roster, record lists, detection modes and session sets.
    CritLogForeverDB.SchemaVersion = CritLogForeverDB.SchemaVersion or 0
    for schemaVersion, migrate in ipairs(MIGRATIONS) do
        if CritLogForeverDB.SchemaVersion < schemaVersion then
            migrate()
            CritLogForeverDB.SchemaVersion = schemaVersion
        end
    end

    if initialized then
        print("CritLog Forever initialized")
        print("/clf help for list of commands")
    elseif upgraded then
        print("CritLog Forever updated to "..self.version.." (existing data kept)")
        print("/clf help for list of commands")
    end
end

-- Removes a single entry from a category's list by its position (1 =
-- highest) - for discarding one false positive without touching the rest.
function CritLog:RemoveRecordEntry(kind, index)
    local entry = table.remove(CritLogForeverDB.records[kind], index)
    if entry then
        CritLog.Debug.Log("REC", "deleted kind=%s index=%d amount=%s fight=%s",
            kind, index, entry.amount, entry.target)
    end
    if entry and CritLog.DamageMeter then
        CritLog.DamageMeter.Dismiss(kind, entry.session)
    end
    self:RefreshTitanPanelButton()
end

-- Clears an entire category's list - for `/clf reset damage|bossdps|heal`
-- and the main panel's per-category Reset button. Individual-entry
-- removal is RemoveRecordEntry above.
function CritLog:ResetRecord(kind)
    CritLog.Debug.Log("REC", "category reset kind=%s entries=%d", kind, #CritLogForeverDB.records[kind])
    CritLogForeverDB.records[kind] = {}
    if CritLog.DamageMeter then
        CritLog.DamageMeter.DismissAllSeen(kind)
    end
    self:RefreshTitanPanelButton()
end

function CritLog:ResetRecords()
    for kind in pairs(CritLogForeverDB.records) do
        self:ResetRecord(kind)
    end
end

-- Adds a name to a roster category (dps/tank/heal) if it's non-empty
-- and not already present. Returns true on success, false if rejected -
-- the options panel uses that to decide whether to clear the input box.
function CritLog:AddRosterName(kind, name)
    name = name:match("^%s*(.-)%s*$")
    if name == "" or tContains(CritLogForeverDB.playerGroups[kind], name) then
        return false
    end

    table.insert(CritLogForeverDB.playerGroups[kind], name)
    return true
end

-- Removes a single name from a roster category by its position - for
-- retiring one name (e.g. someone left the guild) without touching the
-- rest of that category's list.
function CritLog:RemoveRosterName(kind, index)
    table.remove(CritLogForeverDB.playerGroups[kind], index)
end

-- Renames the name at a given position in place, e.g. fixing a typo or a
-- character rename, without a remove-then-re-add round trip. Same
-- trim/empty/duplicate rules as AddRosterName, except a name matching
-- itself at its own position isn't treated as a duplicate. Returns true on
-- success, false if rejected - the options panel uses that to snap the
-- edit box back to the stored value instead of keeping the rejected text.
function CritLog:RenameRosterName(kind, index, name)
    name = name:match("^%s*(.-)%s*$")
    if name == "" then
        return false
    end

    local list = CritLogForeverDB.playerGroups[kind]
    for i, existing in ipairs(list) do
        if i ~= index and existing == name then
            return false
        end
    end

    list[index] = name
    return true
end
