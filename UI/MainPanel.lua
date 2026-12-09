local _, CritLog = ...

-- Main options panel (/clf options): crit-tracking behavior that isn't about
-- sound at all, plus buttons into the Sound Settings/Help panels and the
-- Highscore List popup.
--
local FIGHT_CHECKBOXES = {
    { field = "CritSplashFlag", label = "Crit splash on screen",
      hint = "Big \"CRIT\" text for every crit on your target. In a group this includes other players' crits on it." },
    { field = "FightSummaryFlag", label = "Boss fight summary in chat",
      hint = "After a boss kill: your damage, DPS, healing and the crits on your target." },
}

-- On the main panel directly rather than in Sound Settings, since muting
-- everything is common enough to not require opening a submenu.
local MASTER_SOUND_CHECKBOX = {
    { field = "MasterSoundFlag", label = "Sounds enabled",
      hint = "Mutes every CritLog sound without changing individual sound settings." },
}

-- Separate from FIGHT_CHECKBOXES and rendered smaller (`indent = true`,
-- see UI/Shared.lua's buildToggleRows), since this is only useful for
-- troubleshooting and shouldn't sit at the same visual weight as the
-- options above.
local DEBUG_CHECKBOX = {
    { field = "DebugFlag", label = "Debug mode (diagnostic chat output)", indent = true,
      hint = "Prints diagnostic chat messages for troubleshooting." },
}

-- Fixed display order for the highscore categories, shared with
-- Commands.lua's chat printout.
local RECORD_ORDER = CritLog.Constants.recordOrder

-- Created lazily, not at load time - nothing needs either frame to exist
-- before the player asks for it.
local frame
local highscoreListFrame

-- Every highscore-deleting action needs a confirmation dialog, so a
-- single misclick can't lose a category's highscores instantly. Registered
-- once at file scope, the standard StaticPopupDialogs convention.
StaticPopupDialogs["CRITLOGFOREVER_RESET_ALL_HIGHSCORES"] = {
    text = "Delete ALL highscore entries in every category? This cannot be undone.",
    button1 = "DELETE ALL",
    button2 = "Cancel",
    OnAccept = function()
        CritLog:ResetRecords()
        CritLog:RefreshOptionsPanel()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

-- Same confirmation pattern as CRITLOGFOREVER_RESET_ALL_HIGHSCORES above and
-- UI/Shared.lua's CRITLOGFOREVER_RESET_CATEGORY. text_arg1 is the formatted
-- record line, computed at click time in createDeleteEntryButton below,
-- so the dialog shows exactly which entry is about to go even if the
-- list shifted since the button was created.
StaticPopupDialogs["CRITLOGFOREVER_DELETE_ENTRY"] = {
    text = "Delete this highscore entry?\n%s",
    button1 = "Delete",
    button2 = "Cancel",
    OnAccept = function(_, data)
        CritLog:RemoveRecordEntry(data.kind, data.index)
        CritLog:RefreshOptionsPanel()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

-- Deletes just entry `index` (1 = current best) from a category's list.
-- `index` is captured once at row-creation time in getOrCreateHighscoreRow
-- below, not recomputed per click - valid forever because a given pool
-- slot always displays that same position in the sorted list, whatever
-- entry currently happens to occupy it.
local function createDeleteEntryButton(parent, kind, index)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(50, 18)
    button:SetText("Delete")
    button:SetNormalFontObject("GameFontNormalSmall")
    button:SetHighlightFontObject("GameFontHighlightSmall")
    button:SetScript("OnClick", function()
        CritLog.UI.showConfirmation("CRITLOGFOREVER_DELETE_ENTRY", CritLog.Records.formatRecordText(kind, index), nil, { kind = kind, index = index })
    end)
    return button
end

-- Posts every category's current #1 (skipping a category with no record
-- yet) as its own SendChatMessage call - chat doesn't render embedded
-- newlines, so multiple lines need multiple calls either way. FOR_ME
-- prints the colored variant locally; real chat channels get the plain
-- variant, since WoW's server silently drops |c color escapes on
-- Party/Raid/Guild/Whisper.
local function postHighscores(channel, whisperTarget)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if channel == "WHISPER" and (not whisperTarget or whisperTarget == "") then
        print("CritLog: enter a whisper target first.")
        return
    end
    for _, kind in ipairs(RECORD_ORDER) do
        if CritLogForeverDB.records[kind][1] then
            if channel == "FOR_ME" then
                print(CritLog.Records.formatRecordTextColored(kind, 1))
            elseif channel == "WHISPER" then
                send(CritLog.Records.formatRecordText(kind, 1), "WHISPER", nil, whisperTarget)
            else
                send(CritLog.Records.formatRecordText(kind, 1), channel)
            end
        end
    end
end

-- Finds the best whisper-target autocomplete suggestion for `typed`, a
-- non-empty prefix. GetAutoCompleteResults (Blizzard's own account-wide
-- autocomplete behind the default UI's whisper/mail "To:" boxes) turned out
-- not to actually widen the results on live testing, so this queries each
-- source directly instead: online regular friends, then online Battle.net
-- friends currently playing WoW (any realm/faction), then online guild
-- members. There's no clean addon-facing API for "the account's other
-- characters" (Blizzard's own autocomplete gets that server-side, not
-- through anything exposed to addons), so that part of the original ask
-- isn't covered here.
local function findWhisperAutocompleteMatch(typed)
    local typedLower = typed:lower()
    local function prefixMatches(name)
        return name ~= nil and name:sub(1, #typed):lower() == typedLower
    end

    for i = 1, C_FriendList.GetNumFriends() do
        local info = C_FriendList.GetFriendInfoByIndex(i)
        if info and info.connected and prefixMatches(info.name) then
            return info.name
        end
    end

    if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendNumGameAccounts then
        for friendIndex = 1, BNGetNumFriends() do
            for accountIndex = 1, C_BattleNet.GetFriendNumGameAccounts(friendIndex) do
                local accountInfo = C_BattleNet.GetFriendGameAccountInfo(friendIndex, accountIndex)
                if accountInfo and accountInfo.isOnline and prefixMatches(accountInfo.characterName) then
                    return accountInfo.characterName
                end
            end
        end
    end

    if IsInGuild and IsInGuild() then
        for i = 1, GetNumGuildMembers() do
            local name, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
            if online and prefixMatches(name) then
                return name
            end
        end
    end

    return nil
end

-- Post row: a channel dropdown + Post button on one line, plus a target
-- name box that only shows up for Whisper. Anchored below `anchor` -
-- buildHighscoreListFrame passes the bottom of the whole highscore list,
-- so this sits between the list and the Close button.
local function createPostRow(f, anchor)
    local label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -28)
    label:SetText("Post to:")

    -- Same "-16 nudge" reasoning as UI/Shared.lua's createDropdownRow -
    -- UIDropDownMenuTemplate's clickable texture extends left of the
    -- frame's own edge.
    local dropdown = CreateFrame("Frame", "CritLogForeverPostChannelDropdown", f, "UIDropDownMenuTemplate")
    dropdown:SetPoint("LEFT", label, "RIGHT", 8, 0)
    UIDropDownMenu_SetWidth(dropdown, 90)

    local postButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    postButton:SetSize(60, 20)
    postButton:SetText("Send")
    postButton:SetNormalFontObject("GameFontNormalSmall")
    postButton:SetHighlightFontObject("GameFontHighlightSmall")
    postButton:SetPoint("LEFT", dropdown, "RIGHT", 8, 2)

    local whisperLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    whisperLabel:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -10)
    whisperLabel:SetText("Whisper to:")

    local whisperBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    whisperBox:SetSize(150, 20)
    whisperBox:SetAutoFocus(false)
    whisperBox:SetMaxLetters(30)
    whisperBox:SetPoint("LEFT", whisperLabel, "RIGHT", 8, 0)
    whisperBox:SetText(CritLogForeverDB.PostWhisperTarget or "")
    whisperBox:SetScript("OnEnterPressed", whisperBox.ClearFocus)
    whisperBox:SetScript("OnEditFocusLost", function(self)
        CritLogForeverDB.PostWhisperTarget = self:GetText()
    end)

    -- Inline autocomplete, browser-address-bar style: the best whisper
    -- target match for what's typed so far (see findWhisperAutocompleteMatch
    -- above - friends, Battle.net friends, guildmates, own alts) gets
    -- appended and pre-selected, so continued typing just overwrites the
    -- suggested part.
    --
    -- Hooked on OnChar, not OnTextChanged: OnChar only fires when the user
    -- actually inserts a character, never for Backspace/Delete, so there's
    -- no need to guess direction from a length comparison. That length-based
    -- approach was tried first and broke on the very case it needed to
    -- handle - typing the correct next letter replaces the selected
    -- suggestion tail with that one character, which *shrinks* the total
    -- text even though the user typed forward, so it looked identical to a
    -- Backspace and got suppressed - only for the suggestion to reappear on
    -- the next keystroke, flickering on/off every character.
    whisperBox:SetScript("OnChar", function(self)
        local typed = self:GetText()
        if typed == "" then
            return
        end

        local match = findWhisperAutocompleteMatch(typed)
        if match and match:lower() ~= typed:lower() then
            self:SetText(match)
            -- No separate SetCursorPosition here - it would collapse the
            -- selection HighlightText just set.
            self:HighlightText(#typed, #match)
        end
    end)

    local function updateWhisperRowVisibility()
        if CritLogForeverDB.PostChannel == "WHISPER" then
            whisperLabel:Show()
            whisperBox:Show()
        else
            whisperLabel:Hide()
            whisperBox:Hide()
        end
    end

    -- Same strata bump as UI/Shared.lua's createDropdownRow - our panels
    -- sit on FULLSCREEN, above Blizzard's shared dropdown-list frames'
    -- default strata, so the menu would otherwise open invisibly behind
    -- this one.
    local dropdownButton = _G[dropdown:GetName().."Button"]
    if dropdownButton then
        dropdownButton:HookScript("OnClick", function()
            if DropDownList1 then
                DropDownList1:SetFrameStrata("TOOLTIP")
            end
            if DropDownList2 then
                DropDownList2:SetFrameStrata("TOOLTIP")
            end
        end)
    end

    UIDropDownMenu_Initialize(dropdown, function(_, level)
        for _, option in ipairs(CritLog.Constants.postChannels) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = option.label
            info.value = option.value
            info.checked = (CritLogForeverDB.PostChannel == option.value)
            info.func = function()
                CritLogForeverDB.PostChannel = option.value
                UIDropDownMenu_SetText(dropdown, option.label)
                updateWhisperRowVisibility()
                CloseDropDownMenus()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)

    for _, option in ipairs(CritLog.Constants.postChannels) do
        if option.value == CritLogForeverDB.PostChannel then
            UIDropDownMenu_SetText(dropdown, option.label)
        end
    end
    updateWhisperRowVisibility()

    postButton:SetScript("OnClick", function()
        postHighscores(CritLogForeverDB.PostChannel, CritLogForeverDB.PostWhisperTarget)
    end)

    return whisperLabel
end

-- Fixed x-offsets (from the panel's left edge) for the table columns,
-- shared by both the column header row and every data row so values line
-- up underneath their header regardless of text length.
local COLUMN_X = { rank = 14, amount = 50, ability = 110, target = 250 }

local function createColumnHeaderRow(f)
    local labels = {}
    for column, text in pairs({ rank = "#", amount = "Amount", ability = "Top spell", target = "Fight" }) do
        local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetText(text)
        labels[column] = label
    end
    return labels
end

-- Row widgets are pooled and reused rather than created/destroyed on every
-- refresh, same pattern as the roster panel's row pool. Pool slot i for a
-- given category always displays that category's list position i when
-- shown - its Delete button's index was fixed at creation time.
--
-- Attaches a hover tooltip to `fontString` that shows whatever plain text
-- is currently in `row[fullTextField]` at hover time - not a fixed string
-- like CritLog.UI.attachTooltip's other callers use, since this same
-- pooled row/FontString gets reused for a different entry on every
-- refresh (see the row-pool comment below). A plain Frame overlay is used
-- since FontString itself has no EnableMouse/OnEnter support.
local function attachCellTooltip(parent, fontString, row, fullTextField)
    local hitbox = CreateFrame("Frame", nil, parent)
    hitbox:SetAllPoints(fontString)
    hitbox:EnableMouse(true)
    hitbox:HookScript("OnEnter", function(self)
        local text = row[fullTextField]
        if not text then
            return
        end
        GameTooltip:Hide()
        GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
        GameTooltip:SetPoint("TOPLEFT", self, "BOTTOMLEFT", -10, -4)
        GameTooltip:SetText(text, nil, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    hitbox:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

-- One FontString per column instead of a single pre-formatted line, so
-- values line up in a table under the header row created by
-- createColumnHeaderRow above.
local function getOrCreateHighscoreRow(f, kind, index)
    f.rowPool[kind] = f.rowPool[kind] or {}
    local row = f.rowPool[kind][index]
    if not row then
        row = {
            rankText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight"),
            amountText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight"),
            abilityText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight"),
            targetText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight"),
            deleteButton = createDeleteEntryButton(f, kind, index),
        }
        attachCellTooltip(f, row.abilityText, row, "abilityFullText")
        attachCellTooltip(f, row.targetText, row, "targetFullText")
        f.rowPool[kind][index] = row
    end
    return row
end

-- Lays out every row fresh on each call (cheap: at most 3 categories *
-- Constants.maxDisplayEntries rows) rather than incrementally patching
-- anchors when the row count changes between refreshes.
--
-- Always lays out all Constants.maxDisplayEntries rows per category,
-- regardless of how many entries actually exist yet - missing ones get a
-- "No record yet" placeholder instead of being skipped, so the popup's
-- layout is stable from the first time it's opened rather than each
-- category growing into its final position as entries accumulate.
--
-- Only the top Constants.maxDisplayEntries are ever shown, even though up
-- to Constants.maxTrackedEntries can be stored (see Core/
-- Records.lua's upsertFightRecord) - deleting a visible entry doesn't need a
-- brand new fight to refill it, the next-best tracked entry shifts into
-- view on the next refresh.
local function layoutHighscoreList(f)
    local previous = f.heading

    for _, kind in ipairs(RECORD_ORDER) do
        f.categoryHeadings[kind]:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -14)
        previous = f.categoryHeadings[kind]

        local headers = f.columnHeaders[kind]
        for column, x in pairs(COLUMN_X) do
            headers[column]:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", x - 14, -6)
        end
        previous = headers.rank

        local list = CritLogForeverDB.records[kind]

        for index = 1, CritLog.Constants.maxDisplayEntries do
            local row = getOrCreateHighscoreRow(f, kind, index)
            local entry = list[index]

            row.rankText:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -4)
            row.rankText:Show()
            previous = row.rankText

            -- Colored the same way as the main panel's top-3 summary and
            -- the TitanPanel tooltip (Core/Records.lua's shared palette).
            -- Each column here is its own FontString, so `colored()` just
            -- wraps that cell's whole text in one color.
            local Records = CritLog.Records
            if not entry then
                row.rankText:SetText(Records.colored(Records.NORMAL_COLOR, "No record yet"))
                row.amountText:Hide()
                row.abilityText:Hide()
                row.targetText:Hide()
                row.deleteButton:Hide()
                row.abilityFullText = nil
                row.targetFullText = nil
            else
                row.rankText:SetText(Records.colored(Records.NORMAL_COLOR, index.."."))

                row.amountText:SetPoint("TOPLEFT", row.rankText, "TOPLEFT", COLUMN_X.amount - COLUMN_X.rank, 0)
                row.amountText:SetText(Records.colored(Records.amountColor(entry.amount, Records.scaleFor(kind)), tostring(entry.amount)))
                -- Bold via an outline flag (no inline bold escape code
                -- exists) only works here, not on the combined summary
                -- lines elsewhere, since this column is its own dedicated
                -- FontString containing only the amount.
                local path, size = row.amountText:GetFont()
                row.amountText:SetFont(path, size, Records.isExtremeAmount(entry.amount, Records.scaleFor(kind)) and "THICKOUTLINE" or "")
                row.amountText:Show()

                row.abilityText:SetPoint("TOPLEFT", row.rankText, "TOPLEFT", COLUMN_X.ability - COLUMN_X.rank, 0)
                row.abilityText:SetText(Records.colored(Records.SPELL_COLOR, entry.name or "-"))
                row.abilityFullText = entry.name or "-"
                row.abilityText:Show()

                row.targetText:SetPoint("TOPLEFT", row.rankText, "TOPLEFT", COLUMN_X.target - COLUMN_X.rank, 0)
                row.targetText:SetText(Records.colored(Records.TARGET_COLOR, entry.target))
                row.targetFullText = entry.target
                row.targetText:Show()

                row.deleteButton:SetPoint("TOP", row.rankText, "TOP", 0, 0)
                row.deleteButton:SetPoint("RIGHT", f, "RIGHT", -14, 0)
                row.deleteButton:Show()
            end
        end
    end

    return previous
end

-- Sized for the worst case (Constants.maxDisplayEntries rows in every
-- category at once) so it never overflows.
local function buildHighscoreListFrame()
    local f = CritLog.UI.createPanelFrame("CritLogForeverHighscoreListFrame", "CritLog Highscore List", 460, 540)
    -- Opens to the left of center, mirroring the sound panel opening to the
    -- right, so both can be open next to the main panel at once.
    f:SetPoint("CENTER", UIParent, "CENTER", -260, 0)

    f.heading = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.heading:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -30)
    f.heading:SetText("Highscores")

    local resetAllButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    resetAllButton:SetSize(110, 20)
    resetAllButton:SetText("Reset Everything")
    resetAllButton:SetNormalFontObject("GameFontNormalSmall")
    resetAllButton:SetHighlightFontObject("GameFontHighlightSmall")
    resetAllButton:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -28)
    resetAllButton:SetScript("OnClick", function()
        CritLog.UI.showConfirmation("CRITLOGFOREVER_RESET_ALL_HIGHSCORES")
    end)

    CritLog.UI.createCloseButton(f)

    f.categoryHeadings = {}
    f.columnHeaders = {}
    f.rowPool = {}
    for _, kind in ipairs(RECORD_ORDER) do
        local categoryHeading = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        categoryHeading:SetText(CritLog.Constants.recordKinds[kind].label)
        f.categoryHeadings[kind] = categoryHeading

        f.columnHeaders[kind] = createColumnHeaderRow(f)
    end

    -- Post row goes below the whole list, not below the heading. The
    -- list's per-category height is fixed regardless of actual entry
    -- count, so this anchor point never shifts between refreshes - built
    -- once here, not redone on every layoutHighscoreList call below.
    local lastRow = layoutHighscoreList(f)
    f.postRow = createPostRow(f, lastRow)

    return f
end

local function buildFrame()
    local f = CritLog.UI.createPanelFrame("CritLogForeverOptionsFrame", "CritLog Forever Options", 470, 530)
    f:SetPoint("CENTER")
    -- Closing this panel closes its own sub-windows too - direct children
    -- are Sound Settings, Help, and the Highscore List popup; Sound
    -- Settings/Death Sounds close their own children the same way (see
    -- UI/SoundPanel.lua, UI/DeathSoundPanel.lua), which transitively
    -- closes a still-open Death Sounds/Roster Settings etc. too.
    -- HookScript, not SetScript, so createPanelFrame's own OnHide (the
    -- Escape-stack bookkeeping) still runs, not replaced.
    f:HookScript("OnHide", function()
        CritLog.UI.closeChildPanels({
            "CritLogForeverSoundOptionsFrame",
            "CritLogForeverHelpFrame",
            "CritLogForeverHighscoreListFrame",
        })
    end)

    local highscoresHeading = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    -- Anchored directly to the frame rather than f.Inset: that child
    -- region isn't guaranteed to exist on every BasicFrameTemplateWithInset
    -- variant. -30 clears the title bar.
    highscoresHeading:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -30)
    highscoresHeading:SetText("Highscores")

    f.dacText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    CritLog.UI.anchorBelow(f.dacText, highscoresHeading, 8)
    local dacReset = CritLog.UI.createResetButton(f, "damage", "Reset all")
    dacReset:SetPoint("TOP", f.dacText, "TOP", 0, 0)
    dacReset:SetPoint("RIGHT", f, "RIGHT", -14, 0)

    f.bossDpsText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    CritLog.UI.anchorBelow(f.bossDpsText, f.dacText)
    local bossDpsReset = CritLog.UI.createResetButton(f, "bossDps", "Reset all")
    bossDpsReset:SetPoint("TOP", f.bossDpsText, "TOP", 0, 0)
    bossDpsReset:SetPoint("RIGHT", f, "RIGHT", -14, 0)

    f.hacText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    CritLog.UI.anchorBelow(f.hacText, f.bossDpsText)
    local hacReset = CritLog.UI.createResetButton(f, "heal", "Reset all")
    hacReset:SetPoint("TOP", f.hacText, "TOP", 0, 0)
    hacReset:SetPoint("RIGHT", f, "RIGHT", -14, 0)

    local listButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    listButton:SetSize(140, 24)
    listButton:SetText("Highscore List...")
    listButton:SetNormalFontObject("GameFontNormalSmall")
    listButton:SetHighlightFontObject("GameFontHighlightSmall")
    listButton:SetPoint("TOPLEFT", f.hacText, "BOTTOMLEFT", 0, -12)
    listButton:SetScript("OnClick", function()
        CritLog:ShowHighscoreList()
    end)

    local infoHeading = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    CritLog.UI.anchorBelow(infoHeading, listButton, 16)
    infoHeading:SetText("Info")

    f.versionText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    CritLog.UI.anchorBelow(f.versionText, infoHeading, 8)
    f.versionText:SetText("CritLog Forever version: "..CritLog.version)

    local infoAnchor = f.versionText

    local togglesHeading = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    CritLog.UI.anchorBelow(togglesHeading, infoAnchor, 16)
    togglesHeading:SetText("Options")

    local lastAnchor = CritLog.UI.buildToggleRows(f, FIGHT_CHECKBOXES, togglesHeading)
    lastAnchor = CritLog.UI.buildToggleRows(f, MASTER_SOUND_CHECKBOX, lastAnchor)

    local soundButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    soundButton:SetSize(140, 24)
    soundButton:SetText("Sound Settings...")
    soundButton:SetNormalFontObject("GameFontNormalSmall")
    soundButton:SetHighlightFontObject("GameFontHighlightSmall")
    soundButton:SetPoint("TOPLEFT", lastAnchor, "BOTTOMLEFT", 0, -16)
    soundButton:SetScript("OnClick", function()
        CritLog:ShowSoundOptions()
    end)

    -- Roster Settings lives on the Death Sounds panel instead - just
    -- Sound Settings and Help remain here, side by side on one row.
    local helpButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    helpButton:SetSize(140, 24)
    helpButton:SetText("Help...")
    helpButton:SetNormalFontObject("GameFontNormalSmall")
    helpButton:SetHighlightFontObject("GameFontHighlightSmall")
    helpButton:SetPoint("LEFT", soundButton, "RIGHT", 8, 0)
    helpButton:SetScript("OnClick", function()
        CritLog:ShowHelp()
    end)

    CritLog.UI.buildToggleRows(f, DEBUG_CHECKBOX, soundButton)

    CritLog.UI.createCloseButton(f)

    return f
end

CritLog.UI.registerRefresh(function()
    if frame then
        frame.dacText:SetText(CritLog.Records.formatRecordTextColored("damage", 1))
        frame.bossDpsText:SetText(CritLog.Records.formatRecordTextColored("bossDps", 1))
        frame.hacText:SetText(CritLog.Records.formatRecordTextColored("heal", 1))
    end

    if highscoreListFrame then
        layoutHighscoreList(highscoreListFrame)
    end
end)

function CritLog:ShowOptions()
    if not frame then
        frame = buildFrame()
    end

    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
    end
end

function CritLog:ShowHighscoreList()
    if not highscoreListFrame then
        highscoreListFrame = buildHighscoreListFrame()
    end

    if highscoreListFrame:IsShown() then
        highscoreListFrame:Hide()
    else
        highscoreListFrame:Show()
    end
end
