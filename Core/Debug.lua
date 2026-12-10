local _, CritLog = ...

-- Debug log: one line per event in the account-wide SavedVariables
-- CritLogForeverLog, written only while the per-character setting
-- DebugFlag is on (/clf debug). An external log shipper reads the file, so
-- the line format below is a contract:
--
--   <seq> <epoch> [<HH:MM:SS>][<context>] <TAG> <message>
--
-- seq is zero-padded to six digits and keeps counting across sessions.
-- context is the instance type ("world" outside instances, "?" when
-- unknown) plus ",combat" while in combat lockdown. TAG is uppercase
-- letters and underscores. The message is a single line.
CritLog.Debug = {}

local MAX_LINES = 3000

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

-- Renders any value for a log message: "<secret>" for secret values, %q
-- for strings, tostring for everything else.
local function describe(value)
    if isSecret(value) then
        return "<secret>"
    end
    if type(value) == "string" then
        return string.format("%q", value)
    end
    return tostring(value)
end
CritLog.Debug.Describe = describe

function CritLog.Debug.IsEnabled()
    return CritLogForeverDB ~= nil and CritLogForeverDB.DebugFlag == true
end

local function store()
    if type(CritLogForeverLog) ~= "table" then
        CritLogForeverLog = {}
    end
    if type(CritLogForeverLog.seq) ~= "number" then
        CritLogForeverLog.seq = 0
    end
    if type(CritLogForeverLog.lines) ~= "table" then
        CritLogForeverLog.lines = {}
    end
    return CritLogForeverLog
end

local function context()
    local ok, _, instanceType = pcall(IsInInstance)
    local result = "?"
    if ok and not isSecret(instanceType) and type(instanceType) == "string" then
        result = instanceType == "none" and "world" or instanceType
    end
    local okCombat, inCombat = pcall(InCombatLockdown)
    if okCombat and not isSecret(inCombat) and inCombat then
        result = result..",combat"
    end
    return result
end

local function write(tag, message)
    local log = store()
    log.seq = log.seq + 1
    message = tostring(message):gsub("[\r\n]", " ")
    tag = tostring(tag):gsub("[^A-Z_]", "")
    if tag == "" then
        tag = "LOG"
    end
    local line = string.format("%06d %d [%s][%s] %s %s",
        log.seq, time(), date("%H:%M:%S"), context(), tag, message)
    table.insert(log.lines, line)
    while #log.lines > MAX_LINES do
        table.remove(log.lines, 1)
    end
end

-- Appends one line when debug logging is on, otherwise does nothing. `fmt`
-- is a string.format pattern. Every argument that is not a number is
-- rendered by describe() first (secret values become <secret>, strings are
-- quoted), so use %s for those and %d only for numbers known to be
-- readable. Never raises: a failing format is logged as an ERR line.
function CritLog.Debug.Log(tag, fmt, ...)
    if not CritLog.Debug.IsEnabled() then
        return
    end
    pcall(function(...)
        local args = { ... }
        for i = 1, select("#", ...) do
            local value = args[i]
            if type(value) ~= "number" or isSecret(value) then
                args[i] = describe(value)
            end
        end
        local ok, message = pcall(string.format, fmt, unpack(args, 1, select("#", ...)))
        if ok then
            write(tag, message)
        else
            write("ERR", "log format failed for "..tostring(tag)..": "..tostring(message))
        end
    end, ...)
end

-- Empties the log but keeps the sequence counter.
function CritLog.Debug.Clear()
    store().lines = {}
end

function CritLog.Debug.Count()
    return #store().lines
end
