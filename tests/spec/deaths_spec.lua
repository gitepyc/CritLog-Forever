-- Group death detection (Core/Deaths.lua), loaded outside the client with
-- a stub addon namespace and stubbed unit API.
describe("Deaths", function()
    local ns, Deaths, played
    local dead, feign, secrets, guids

    local function loadAddon()
        ns = {}
        ns.Debug = { Log = function() end }
        ns.PlaySound = function(_, sound)
            played[#played + 1] = sound
        end
        assert(loadfile("Core/Constants.lua"))("CritLogForever", ns)
        assert(loadfile("Core/Filters.lua"))("CritLogForever", ns)
        assert(loadfile("Core/Deaths.lua"))("CritLogForever", ns)
        return ns.Deaths
    end

    before_each(function()
        played = {}
        dead = {}
        feign = {}
        secrets = {}
        guids = { player = "Player-1", party1 = "Player-2" }

        _G.CritLogForeverDB = {
            playerGroups = { dps = {}, tank = {}, heal = {} },
            DpsDetectionMode = "experimental",
            TankDetectionMode = "none",
            HealDetectionMode = "none",
            PlayerSoundFlag = true,
            BossSoundFlag = true,
        }
        _G.UnitIsDeadOrGhost = function(unit)
            if secrets.dead then
                return "secret"
            end
            return dead[unit] or false
        end
        _G.UnitIsFeignDeath = function(unit)
            return feign[unit] or false
        end
        _G.UnitGUID = function(unit)
            return guids[unit]
        end
        _G.UnitName = function(unit)
            return unit
        end
        _G.UnitGroupRolesAssigned = function()
            return "DAMAGER"
        end
        _G.IsInRaid = function()
            return false
        end
        _G.GetNumGroupMembers = function()
            return 2
        end
        _G.GetNumSubgroupMembers = function()
            return 1
        end
        _G.tContains = function(list, value)
            for _, v in ipairs(list) do
                if v == value then
                    return true
                end
            end
            return false
        end
        _G.issecretvalue = function(value)
            return value == "secret"
        end

        Deaths = loadAddon()
    end)

    it("plays once when a member goes from alive to dead", function()
        Deaths.Baseline()
        dead.party1 = true
        Deaths.OnUnitChanged("party1")
        Deaths.OnUnitChanged("party1")
        assert.are.same({ ns.Constants.sounds.dpsDeath }, played)
    end)

    it("never plays for an unknown baseline", function()
        dead.party1 = true
        Deaths.OnUnitChanged("party1")
        assert.are.same({}, played)
    end)

    it("does not play for a member already dead in the baseline", function()
        dead.party1 = true
        Deaths.Baseline()
        Deaths.OnUnitChanged("party1")
        assert.are.same({}, played)
    end)

    it("does not play for Feign Death", function()
        Deaths.Baseline()
        dead.party1 = true
        feign.party1 = true
        Deaths.OnUnitChanged("party1")
        assert.are.same({}, played)
    end)

    it("ignores a secret dead state", function()
        Deaths.Baseline()
        secrets.dead = true
        Deaths.OnUnitChanged("party1")
        assert.are.same({}, played)
    end)

    it("ignores a secret GUID", function()
        Deaths.Baseline()
        dead.party1 = true
        guids.party1 = "secret"
        Deaths.OnUnitChanged("party1")
        assert.are.same({}, played)
    end)

    it("ignores the player and non-group units", function()
        Deaths.Baseline()
        dead.player = true
        Deaths.OnUnitChanged("player")
        Deaths.OnUnitChanged("target")
        assert.are.same({}, played)
    end)

    it("plays the player death sound on PLAYER_DEAD when enabled", function()
        Deaths.OnPlayerDead()
        assert.are.same({ ns.Constants.sounds.playerDeath }, played)
        played = {}
        CritLogForeverDB.PlayerSoundFlag = false
        Deaths.OnPlayerDead()
        assert.are.same({}, played)
    end)

    it("plays the boss sound only on a successful ENCOUNTER_END", function()
        Deaths.OnEncounterEnd(0)
        assert.are.same({}, played)
        Deaths.OnEncounterEnd("secret")
        assert.are.same({}, played)
        Deaths.OnEncounterEnd(1)
        assert.are.same({ ns.Constants.sounds.bossDeath }, played)
        played = {}
        CritLogForeverDB.BossSoundFlag = false
        Deaths.OnEncounterEnd(1)
        assert.are.same({}, played)
    end)
end)
