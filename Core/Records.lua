local _, CritLog = ...

-- Pure highscore-record rules: no WoW API calls, no CritLogForeverDB writes - just
-- reading/comparing already-known values. Same reasoning as Filters.lua.
CritLog.Records = {}

-- One line of "<label> (<top spell>): <amount> (<fight>)" for the entry at
-- `index` (1 = highest) in a category's list, or without the spell part
-- for a category without one. Reads CritLogForeverDB
-- directly, but makes no WoW API calls and writes nothing - used by both
-- Commands.lua's chat printout and the options panel so both describe a
-- record the same way.
--
-- A slot with no entry yet (e.g. index 3 before a character has 3 crits of
-- that kind recorded) gets a placeholder line instead of erroring on a nil
-- table index.
function CritLog.Records.formatRecordText(kind, index)
    local fields = CritLog.Constants.recordKinds[kind]
    local entry = CritLogForeverDB.records[kind][index]

    if not entry then
        return fields.label..": no record yet"
    end

    if fields.hasName then
        return fields.label.." ("..entry.name.."): "..entry.amount.." ("..entry.target..")"
    end
    return fields.label..": "..entry.amount.." ("..entry.target..")"
end

-- Colored variant, shared between the main options panel's highscore
-- display (UI/MainPanel.lua) and the TitanPanel tooltip
-- (UI/TitanButton.lua). Kept as a second function (not a parameter on
-- formatRecordText) so chat's plain /clf output and the Help panel stay
-- unstyled.
CritLog.Records.NORMAL_COLOR = "|cffcc9900"
CritLog.Records.SPELL_COLOR = "|cff3399ff"
CritLog.Records.TARGET_COLOR = "|cff339933"

local function colored(color, text)
    return color..text.."|r"
end
CritLog.Records.colored = colored

-- Amount colored by a "hotter = bigger" heat scale (green -> yellow ->
-- amber -> orange -> orange-red -> red -> dark red). The thresholds are
-- tuned for a single big hit; `scale` (a category's colorScale from
-- Core/Constants.lua's recordKinds) stretches them to that category's
-- range, e.g. 10 for fight totals or 0.1 for DPS.
--
-- Exposed separately so UI code can bold just the amount text - bold is
-- a FontString-level font property, not an inline escape code like
-- |cAARRGGBB...|r, so it can't be embedded in the colored string itself.
function CritLog.Records.isExtremeAmount(amount, scale)
    return amount >= 9000 * (scale or 1)
end

function CritLog.Records.amountColor(amount, scale)
    local value = amount / (scale or 1)
    if value >= 9000 then
        return "|cffcc0000" -- dark red
    elseif value >= 7000 then
        return "|cffff4040" -- red
    elseif value >= 6000 then
        return "|cffff5020" -- orange-red
    elseif value >= 4500 then
        return "|cffff8000" -- orange
    elseif value >= 3000 then
        return "|cffffbf00" -- amber
    elseif value >= 1500 then
        return "|cffffff00" -- yellow
    end
    return "|cff40ff40" -- green
end

-- Color scale for a category, see amountColor above.
function CritLog.Records.scaleFor(kind)
    return CritLog.Constants.recordKinds[kind].colorScale or 1
end

-- The damage meter marks boss encounter sessions with a "(!) " name
-- prefix. Returns the display name without it, and whether it was there.
-- nil (or any non-string) yields nil, false.
function CritLog.Records.parseSessionName(name)
    if type(name) ~= "string" then
        return nil, false
    end
    local stripped = name:match("^%(!%) (.*)$")
    if stripped then
        return stripped, true
    end
    return name, false
end

-- Inserts or updates one fight in a category's list. `entry.session` is a
-- stable key for the damage meter session: the same session is read again
-- after every later fight (and its values can still grow shortly after a
-- kill), so an existing entry is only raised, never duplicated. The list
-- stays sorted highest-first and capped at `maxEntries`.
--
-- Returns true when this fight just became the new #1 and a different
-- fight (or nothing) was #1 before - the caller's cue for the highscore
-- sound. A fight that was already #1 and only grew returns false.
function CritLog.Records.upsertFightRecord(list, entry, maxEntries)
    local previousTop = list[1] and list[1].session

    local existing
    for _, candidate in ipairs(list) do
        if candidate.session == entry.session then
            existing = candidate
            break
        end
    end

    if existing then
        if entry.amount <= existing.amount then
            return false
        end
        existing.amount = entry.amount
        existing.name = entry.name
        existing.target = entry.target
    else
        table.insert(list, {
            amount = entry.amount,
            name = entry.name,
            target = entry.target,
            session = entry.session,
        })
    end

    table.sort(list, function(a, b) return a.amount > b.amount end)
    while #list > maxEntries do
        table.remove(list)
    end

    local top = list[1]
    return top ~= nil and top.session == entry.session and previousTop ~= entry.session
end

function CritLog.Records.formatRecordTextColored(kind, index)
    local fields = CritLog.Constants.recordKinds[kind]
    local entry = CritLogForeverDB.records[kind][index]

    if not entry then
        return colored(CritLog.Records.NORMAL_COLOR, fields.label..": no record yet")
    end

    local amountText = colored(CritLog.Records.amountColor(entry.amount, CritLog.Records.scaleFor(kind)), tostring(entry.amount))
    local targetText = colored(CritLog.Records.TARGET_COLOR, entry.target)

    if fields.hasName then
        local spellText = colored(CritLog.Records.SPELL_COLOR, entry.name)
        return colored(CritLog.Records.NORMAL_COLOR, fields.label.." (")..spellText
            ..colored(CritLog.Records.NORMAL_COLOR, "): ")..amountText
            ..colored(CritLog.Records.NORMAL_COLOR, " (")..targetText
            ..colored(CritLog.Records.NORMAL_COLOR, ")")
    end
    return colored(CritLog.Records.NORMAL_COLOR, fields.label..": ")..amountText
        ..colored(CritLog.Records.NORMAL_COLOR, " (")..targetText
        ..colored(CritLog.Records.NORMAL_COLOR, ")")
end
