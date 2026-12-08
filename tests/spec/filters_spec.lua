-- Pure eligibility rules (Core/Filters.lua).
local function loadAddon()
    _G.tContains = function(list, value)
        for _, item in ipairs(list) do
            if item == value then
                return true
            end
        end
        return false
    end
    local ns = {}
    assert(loadfile("Core/Constants.lua"))("CritLogForever", ns)
    assert(loadfile("Core/Filters.lua"))("CritLogForever", ns)
    return ns
end

describe("Filters", function()
    local Filters = loadAddon().Filters

    it("maps roles to the three death-sound buckets", function()
        assert.is_true(Filters.isAssignedTank("TANK"))
        assert.is_true(Filters.isAssignedHealer("HEALER"))
        assert.is_true(Filters.isAssignedDps("DAMAGER"))
        assert.is_true(Filters.isAssignedDps("NONE"))
        assert.is_false(Filters.isAssignedDps("TANK"))
    end)

    it("applies the detection modes", function()
        assert.is_true(Filters.matchesDetectionMode("experimental", true, false))
        assert.is_false(Filters.matchesDetectionMode("experimental", false, true))
        assert.is_true(Filters.matchesDetectionMode("roster", false, true))
        assert.is_true(Filters.matchesDetectionMode("both", false, true))
        assert.is_false(Filters.matchesDetectionMode("none", true, true))
        assert.is_false(Filters.matchesDetectionMode("bogus", true, true))
    end)

    it("classifies rolls", function()
        assert.are.equal("roll100", Filters.classifyRoll(100, 1, 100))
        assert.are.equal("roll1", Filters.classifyRoll(1, 1, 100))
        assert.are.equal("roll69", Filters.classifyRoll(69, 1, 100))
        assert.are.equal("roll95", Filters.classifyRoll(95, 1, 100))
        assert.are.equal("roll5", Filters.classifyRoll(5, 1, 100))
        assert.are.equal("roll10", Filters.classifyRoll(10, 1, 100))
        assert.is_nil(Filters.classifyRoll(50, 1, 100))
        assert.is_nil(Filters.classifyRoll(3, 2, 5))
    end)
end)
