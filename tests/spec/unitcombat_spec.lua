-- Target crit detection (Core/UnitCombat.lua) with a stubbed unit API.
describe("UnitCombat", function()
    local ns, sounds, guids, secret

    before_each(function()
        sounds = 0
        secret = {}
        guids = { player = "Player-1", target = "Creature-1" }
        _G.issecretvalue = function(value) return secret[value] == true end
        _G.UnitGUID = function(unit) return guids[unit] end
        _G.CritLogForeverDB = { AllCritFlag = true, CritSplashFlag = false }
        ns = {
            Debug = { Log = function() end },
            PlayCritSound = function() sounds = sounds + 1 end,
        }
        assert(loadfile("Core/UnitCombat.lua"))("CritLogForever", ns)
        ns.UnitCombat.OnCombatStart()
    end)

    it("counts a crit on a readable enemy target", function()
        ns:UNIT_COMBAT("target", "WOUND", "CRITICAL", 100)
        assert.are.equal(1, ns.UnitCombat.fightCrits)
        assert.are.equal(1, sounds)
    end)

    it("counts a crit when the target GUID is secret (instances)", function()
        guids.target = "Secret-GUID"
        secret["Secret-GUID"] = true
        ns:UNIT_COMBAT("target", "WOUND", "CRITICAL", 100)
        assert.are.equal(1, ns.UnitCombat.fightCrits)
        assert.are.equal(1, sounds)
    end)

    it("ignores a crit when targeting yourself", function()
        guids.target = "Player-1"
        ns:UNIT_COMBAT("target", "HEAL", "CRITICAL", 100)
        assert.are.equal(0, ns.UnitCombat.fightCrits)
        assert.are.equal(0, sounds)
    end)

    it("ignores a crit when the player GUID is secret but the target's is not", function()
        guids.player = "Secret-Player"
        secret["Secret-Player"] = true
        ns:UNIT_COMBAT("target", "WOUND", "CRITICAL", 100)
        assert.are.equal(0, ns.UnitCombat.fightCrits)
    end)

    it("ignores non-crits and other units", function()
        ns:UNIT_COMBAT("target", "WOUND", "", 100)
        ns:UNIT_COMBAT("player", "WOUND", "CRITICAL", 100)
        assert.are.equal(0, ns.UnitCombat.fightCrits)
    end)
end)
