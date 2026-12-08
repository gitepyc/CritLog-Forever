-- Pure record rules (Core/Records.lua), loaded outside the client with a
-- stub addon namespace.
local function loadAddon()
    local ns = {}
    assert(loadfile("Core/Constants.lua"))("CritLogForever", ns)
    assert(loadfile("Core/Records.lua"))("CritLogForever", ns)
    return ns
end

describe("Records.parseSessionName", function()
    local Records = loadAddon().Records

    it("strips the boss prefix", function()
        local name, isBoss = Records.parseSessionName("(!) Baron Silverlaine")
        assert.are.equal("Baron Silverlaine", name)
        assert.is_true(isBoss)
    end)

    it("keeps a normal fight name", function()
        local name, isBoss = Records.parseSessionName("Springvale")
        assert.are.equal("Springvale", name)
        assert.is_false(isBoss)
    end)

    it("handles a missing name", function()
        local name, isBoss = Records.parseSessionName(nil)
        assert.is_nil(name)
        assert.is_false(isBoss)
    end)
end)

describe("Records.upsertFightRecord", function()
    local Records = loadAddon().Records

    local function entry(session, amount)
        return { session = session, amount = amount, name = "Shadow Bolt", target = "Fight "..session }
    end

    it("reports the first fight as a new #1", function()
        local list = {}
        assert.is_true(Records.upsertFightRecord(list, entry("a", 100), 10))
        assert.are.equal(1, #list)
    end)

    it("does not duplicate a session that is read again", function()
        local list = {}
        Records.upsertFightRecord(list, entry("a", 100), 10)
        assert.is_false(Records.upsertFightRecord(list, entry("a", 100), 10))
        assert.are.equal(1, #list)
    end)

    it("raises a session that grew without a new-#1 signal", function()
        local list = {}
        Records.upsertFightRecord(list, entry("a", 100), 10)
        assert.is_false(Records.upsertFightRecord(list, entry("a", 150), 10))
        assert.are.equal(150, list[1].amount)
    end)

    it("never lowers a session", function()
        local list = {}
        Records.upsertFightRecord(list, entry("a", 100), 10)
        Records.upsertFightRecord(list, entry("a", 50), 10)
        assert.are.equal(100, list[1].amount)
    end)

    it("signals a different fight taking #1", function()
        local list = {}
        Records.upsertFightRecord(list, entry("a", 100), 10)
        assert.is_false(Records.upsertFightRecord(list, entry("b", 80), 10))
        assert.is_true(Records.upsertFightRecord(list, entry("c", 120), 10))
        assert.are.same({ "c", "a", "b" }, { list[1].session, list[2].session, list[3].session })
    end)

    it("signals a lower fight that grows past #1", function()
        local list = {}
        Records.upsertFightRecord(list, entry("a", 100), 10)
        Records.upsertFightRecord(list, entry("b", 80), 10)
        assert.is_true(Records.upsertFightRecord(list, entry("b", 130), 10))
    end)

    it("caps the list at maxEntries, dropping the lowest", function()
        local list = {}
        for i = 1, 5 do
            Records.upsertFightRecord(list, entry("s"..i, i * 10), 3)
        end
        assert.are.equal(3, #list)
        assert.are.equal(50, list[1].amount)
        assert.are.equal(30, list[3].amount)
    end)
end)

describe("Records.amountColor", function()
    local Records = loadAddon().Records

    it("scales the thresholds", function()
        assert.are.equal(Records.amountColor(9000), Records.amountColor(90000, 10))
        assert.are.equal(Records.amountColor(1500), Records.amountColor(150, 0.1))
        assert.is_true(Records.isExtremeAmount(900, 0.1))
        assert.is_false(Records.isExtremeAmount(899, 0.1))
    end)
end)
