-- Damage meter highscore scan (Core/DamageMeter.lua) with a stubbed client:
-- C_DamageMeter, Enum, issecretvalue and friends are replaced per test.
-- The highscore sound is stubbed as PlayHighscoreSound.
local SECRET = setmetatable({}, { __tostring = function() return "secret" end })

local ns, printed, sounds, timers, sessions, amounts, inCombat, logged

local function setGlobal(name, value)
    _G[name] = value
end

local function loadAddon()
    ns = {
        -- Renders arguments like Core/Debug.lua: strings quoted, other
        -- non-numbers via tostring.
        Debug = { Log = function(tag, fmt, ...)
            local args = { ... }
            for i = 1, select("#", ...) do
                if type(args[i]) == "string" then
                    args[i] = string.format("%q", args[i])
                elseif type(args[i]) ~= "number" then
                    args[i] = tostring(args[i])
                end
            end
            table.insert(logged, tag.." "..string.format(fmt, unpack(args, 1, select("#", ...))))
        end },
        RefreshTitanPanelButton = function() end,
        PlayHighscoreSound = function() sounds = sounds + 1 end,
        version = "test",
    }
    for _, path in ipairs({ "Core/Constants.lua", "Core/Records.lua", "Core/DamageMeter.lua",
                            "Persistence/Database.lua" }) do
        assert(loadfile(path))("CritLogForever", ns)
    end
end

-- Adds one fight to the stubbed meter. `values` maps kind -> amount.
local function addSession(id, name, values)
    table.insert(sessions, { sessionID = id, name = name })
    amounts[id] = values
end

local function resetState()
    printed, sounds, timers, sessions, amounts, inCombat, logged = {}, 0, {}, {}, {}, false, {}
    setGlobal("CritLogForeverDB", { dmEpoch = 1, records = { damage = {}, bossDps = {}, heal = {} } })
    setGlobal("print", function(text) table.insert(printed, text) end)
    setGlobal("issecretvalue", function(value) return value == SECRET end)
    setGlobal("InCombatLockdown", function() return inCombat end)
    setGlobal("C_Timer", { After = function(_, fn) table.insert(timers, fn) end })
    setGlobal("Enum", { DamageMeterType = { DamageDone = 1, HealingDone = 2 } })
    setGlobal("C_DamageMeter", {
        GetAvailableCombatSessions = function() return sessions end,
        GetCombatSessionFromID = function(id, meterType)
            local values = amounts[id] or {}
            local value
            if meterType == 1 then
                value = values.damage
            else
                value = values.heal
            end
            local perSecond = values.dps
            return {
                combatSources = {
                    { isLocalPlayer = true, totalAmount = value, amountPerSecond = perSecond },
                },
            }
        end,
    })
    loadAddon()
    ns:SetDefaults()
    printed = {}
end

-- Runs the read that StartRead schedules, plus any retries it queues.
local function readAll()
    ns.DamageMeter.StartRead()
    while #timers > 0 do
        table.remove(timers, 1)()
    end
end

local function ids(kind)
    local result = {}
    for _, entry in ipairs(CritLogForeverDB.records[kind]) do
        table.insert(result, entry.session)
    end
    return result
end

describe("DamageMeter scan", function()
    before_each(resetState)

    it("records a fight once and keeps it idempotent", function()
        addSession(1, "Springvale", { damage = 1000 })
        readAll()
        readAll()
        assert.are.same({ "1:1:Springvale" }, ids("damage"))
    end)

    it("does not re-add a deleted session on the next scan", function()
        addSession(1, "Springvale", { damage = 1000 })
        readAll()
        ns:RemoveRecordEntry("damage", 1)
        assert.are.same({}, ids("damage"))
        readAll()
        assert.are.same({}, ids("damage"))
    end)

    it("keeps a deleted session out of one category only", function()
        addSession(1, "Springvale", { damage = 1000, heal = 500 })
        readAll()
        ns:RemoveRecordEntry("damage", 1)
        readAll()
        assert.are.same({}, ids("damage"))
        assert.are.same({ "1:1:Springvale" }, ids("heal"))
    end)

    it("does not re-import after a reset but records a newer session", function()
        addSession(1, "Springvale", { damage = 1000, heal = 500 })
        readAll()
        ns:ResetRecords()
        readAll()
        assert.are.same({}, ids("damage"))
        assert.are.same({}, ids("heal"))

        addSession(2, "Springvale", { damage = 300, heal = 100 })
        readAll()
        assert.are.same({ "1:2:Springvale" }, ids("damage"))
        assert.are.same({ "1:2:Springvale" }, ids("heal"))
    end)

    it("resets a single category without touching the others", function()
        addSession(1, "Springvale", { damage = 1000, heal = 500 })
        readAll()
        ns:ResetRecord("damage")
        readAll()
        assert.are.same({}, ids("damage"))
        assert.are.same({ "1:1:Springvale" }, ids("heal"))
    end)

    it("announces each kind once per scan, in record order", function()
        addSession(1, "(!) Baron", { damage = 1000, dps = 50, heal = 500 })
        addSession(2, "(!) Baron", { damage = 2000, dps = 90, heal = 700 })
        readAll()
        assert.are.equal(3, #printed)
        assert.is_truthy(printed[1]:find("Fight damage", 1, true))
        assert.is_truthy(printed[2]:find("Boss DPS", 1, true))
        assert.is_truthy(printed[3]:find("Fight healing", 1, true))
        assert.are.equal(1, sounds)
    end)

    it("stays silent when nothing is a new top", function()
        addSession(1, "Springvale", { damage = 1000 })
        readAll()
        printed, sounds = {}, 0
        readAll()
        assert.are.equal(0, #printed)
        assert.are.equal(0, sounds)
    end)

    it("retries while values are secret and records them once readable", function()
        addSession(1, "Springvale", { damage = SECRET })
        ns.DamageMeter.StartRead()
        table.remove(timers, 1)()
        assert.are.same({}, ids("damage"))
        assert.are.equal(1, #timers)

        amounts[1].damage = 1000
        table.remove(timers, 1)()
        assert.are.same({ "1:1:Springvale" }, ids("damage"))
        assert.are.equal(0, #timers)
    end)

    it("gives up after the retry limit", function()
        addSession(1, "Springvale", { damage = SECRET })
        readAll()
        assert.are.same({}, ids("damage"))
        assert.are.equal(0, #timers)
    end)

    it("skips the read when a new pull started", function()
        addSession(1, "Springvale", { damage = 1000 })
        ns.DamageMeter.StartRead()
        ns.DamageMeter.OnCombatStart()
        table.remove(timers, 1)()
        assert.are.same({}, ids("damage"))
    end)
end)

describe("DamageMeter REC log", function()
    before_each(resetState)

    local function recLines()
        local result = {}
        for _, line in ipairs(logged) do
            if line:sub(1, 4) == "REC " then
                table.insert(result, line)
            end
        end
        return result
    end

    it("logs a stored entry once and nothing on a rescan", function()
        addSession(1, "Ragnaros", { damage = 500 })
        readAll()
        assert.are.same({ 'REC inserted kind="damage" amount=500 fight="Ragnaros" rank=1 isNewTop=true' }, recLines())
        logged = {}
        readAll()
        assert.are.same({}, recLines())
    end)

    it("does not log a value that is too low to be kept", function()
        for id = 1, ns.Constants.maxTrackedEntries do
            addSession(id, "Mob", { damage = 1000 + id })
        end
        readAll()
        logged = {}
        addSession(99, "Weak mob", { damage = 5 })
        readAll()
        readAll()
        assert.are.same({}, recLines())
    end)
end)

describe("DamageMeter.NewEpoch", function()
    before_each(resetState)

    it("clears dismissed and seen sessions and bumps the epoch", function()
        addSession(1, "Springvale", { damage = 1000 })
        readAll()
        ns:RemoveRecordEntry("damage", 1)
        assert.is_true(CritLogForeverDB.seenSessions["1:1:Springvale"])
        assert.is_true(CritLogForeverDB.dismissedSessions.damage["1:1:Springvale"])

        ns.DamageMeter.NewEpoch()
        assert.are.equal(2, CritLogForeverDB.dmEpoch)
        assert.are.same({}, CritLogForeverDB.seenSessions)
        assert.are.same({}, CritLogForeverDB.dismissedSessions)

        -- The same meter session ID now belongs to a new epoch's key.
        readAll()
        assert.are.same({ "2:1:Springvale" }, ids("damage"))
    end)
end)

describe("Database session sets", function()
    before_each(resetState)

    it("seeds both session sets for existing characters", function()
        CritLogForeverDB.seenSessions = nil
        CritLogForeverDB.dismissedSessions = nil
        CritLogForeverDB.SchemaVersion = 3
        ns:SetDefaults()
        assert.are.same({}, CritLogForeverDB.seenSessions)
        assert.are.same({ damage = {}, bossDps = {}, heal = {} }, CritLogForeverDB.dismissedSessions)
    end)

    it("does not crash when the damage meter module is missing", function()
        ns.DamageMeter = nil
        addSession(1, "Springvale", { damage = 1000 })
        CritLogForeverDB.records.damage = { { session = "1:1:Springvale", amount = 1, target = "y" } }
        ns:RemoveRecordEntry("damage", 1)
        ns:ResetRecord("heal")
        assert.are.same({}, ids("damage"))
    end)
end)

describe("Highscore sound", function()
    before_each(resetState)

    it("plays the highscore sound, not the crit sound", function()
        local crit = 0
        ns.PlayCritSound = function() crit = crit + 1 end
        addSession(1, "Springvale", { damage = 1000 })
        readAll()
        assert.are.equal(1, sounds)
        assert.are.equal(0, crit)
    end)
end)

describe("Sounds", function()
    local played

    before_each(function()
        played = {}
        setGlobal("CritLogForeverDB", { MasterSoundFlag = true, HighscoreSoundFlag = true, SoundFlag = true })
        setGlobal("PlaySoundFile", function(path) table.insert(played, path) end)
        ns = { Debug = { Log = function() end } }
        assert(loadfile("Core/Constants.lua"))("CritLogForever", ns)
        assert(loadfile("Sounds.lua"))("CritLogForever", ns)
    end)

    it("plays Xtreme.mp3 as the highscore sound", function()
        ns:PlayHighscoreSound()
        assert.are.same({ ns.soundPath.."Xtreme.mp3" }, played)
    end)

    it("stays silent when HighscoreSoundFlag is off", function()
        CritLogForeverDB.HighscoreSoundFlag = false
        ns:PlayHighscoreSound()
        assert.are.same({}, played)
    end)

    it("stays silent when the master switch is off", function()
        CritLogForeverDB.MasterSoundFlag = false
        ns:PlayHighscoreSound()
        assert.are.same({}, played)
    end)
end)
