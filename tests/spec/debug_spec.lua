-- Debug log (Core/Debug.lua), loaded outside the client with stubbed
-- globals.
local LINE_PATTERN = "^%d%d%d%d%d%d+ %d+ %[%d%d:%d%d:%d%d%]%[[^%]]*%] [A-Z_]+ "

describe("Debug log", function()
    local ns, inCombat, instanceType

    before_each(function()
        inCombat, instanceType = false, "none"
        _G.CritLogForeverLog = nil
        _G.CritLogForeverDB = { DebugFlag = true }
        _G.time = os.time
        _G.date = os.date
        _G.issecretvalue = function(value) return value == "SECRET" end
        _G.InCombatLockdown = function() return inCombat end
        _G.IsInInstance = function() return instanceType ~= "none", instanceType end
        ns = {}
        assert(loadfile("Core/Debug.lua"))("CritLogForever", ns)
    end)

    it("writes lines in the contract format", function()
        ns.Debug.Log("DM", "scan sessions=%d", 3)
        local lines = CritLogForeverLog.lines
        assert.are.equal(1, #lines)
        assert.is_truthy(lines[1]:find(LINE_PATTERN))
        assert.is_truthy(lines[1]:find("[world] DM scan sessions=3", 1, true))
        assert.is_truthy(lines[1]:find("^000001 "))
    end)

    it("adds the instance type and the combat marker to the context", function()
        instanceType, inCombat = "party", true
        ns.Debug.Log("UC", "x")
        assert.is_truthy(CritLogForeverLog.lines[1]:find("[party,combat] UC x", 1, true))
    end)

    it("writes nothing and creates no storage when off", function()
        CritLogForeverDB.DebugFlag = false
        ns.Debug.Log("DM", "x")
        assert.is_nil(CritLogForeverLog)
    end)

    it("renders secret values as <secret> and quotes strings", function()
        ns.Debug.Log("DM", "a=%s b=%s c=%s d=%s", "SECRET", "text", true, nil)
        assert.is_truthy(CritLogForeverLog.lines[1]:find('a=<secret> b="text" c=true d=nil', 1, true))
    end)

    it("keeps a single line", function()
        ns.Debug.Log("DM", "one\ntwo %s", "three\nfour")
        local line = CritLogForeverLog.lines[1]
        assert.is_nil(line:find("[\r\n]"))
        assert.is_truthy(line:find("one two", 1, true))
    end)

    it("caps the log at 3000 lines, dropping the oldest", function()
        for i = 1, 3005 do
            ns.Debug.Log("DM", "n=%d", i)
        end
        local lines = CritLogForeverLog.lines
        assert.are.equal(3000, #lines)
        assert.is_truthy(lines[1]:find("n=6", 1, true))
        assert.is_truthy(lines[3000]:find("n=3005", 1, true))
        assert.is_truthy(lines[3000]:find("^003005 "))
    end)

    it("continues the sequence across sessions and after clear", function()
        _G.CritLogForeverLog = { seq = 41, lines = {} }
        ns.Debug.Log("DM", "x")
        assert.is_truthy(CritLogForeverLog.lines[1]:find("^000042 "))
        ns.Debug.Clear()
        assert.are.equal(0, #CritLogForeverLog.lines)
        ns.Debug.Log("DM", "y")
        assert.is_truthy(CritLogForeverLog.lines[1]:find("^000043 "))
    end)

    it("never raises on a bad format and logs an ERR line", function()
        assert.has_no.errors(function()
            ns.Debug.Log("DM", "n=%d", "SECRET")
        end)
        local line = CritLogForeverLog.lines[1]
        assert.is_truthy(line:find(LINE_PATTERN))
        assert.is_truthy(line:find("] ERR ", 1, true))
    end)

    it("never prints to chat", function()
        local originalPrint = _G.print
        local printed, messages = 0, 0
        _G.print = function() printed = printed + 1 end
        _G.DEFAULT_CHAT_FRAME = { AddMessage = function() messages = messages + 1 end }
        ns.Debug.Log("DM", "x=%s", "SECRET")
        ns.Debug.Log("DM", "n=%d", "SECRET")
        ns.Debug.Clear()
        _G.print = originalPrint
        _G.DEFAULT_CHAT_FRAME = nil
        assert.are.equal(0, printed)
        assert.are.equal(0, messages)
    end)

    it("sanitizes the tag", function()
        ns.Debug.Log("d m!", "x")
        assert.is_truthy(CritLogForeverLog.lines[1]:find("] LOG x", 1, true))
    end)
end)
