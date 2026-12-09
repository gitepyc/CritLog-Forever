local _, CritLog = ...

-- Shared building blocks for the options panels (MainPanel/SoundPanel/
-- RosterPanel): frame construction, the Escape-key stack, and the checkbox-
-- row layout helper. Deliberately plain: only built-in Blizzard templates
-- (BasicFrameTemplateWithInset, UICheckButtonTemplate, UIPanelButtonTemplate),
-- no custom textures or third-party UI libs.
CritLog.UI = {}

function CritLog.UI.anchorBelow(region, previous, yGap)
    region:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -(yGap or 6))
end

-- Plays a Constants.sounds entry directly via PlaySoundFile, bypassing
-- CritLogForeverDB flags entirely - including MasterSoundFlag - so a preview
-- works even while sound is muted or the specific toggle is off (the whole
-- point is deciding whether to turn it on) and bypassing the real trigger
-- logic in Core/ (so no highscore/state is touched).
-- Deliberately not routed through CritLog:PlaySound(): that function is the
-- mute switch's single choke point, which would otherwise make every
-- preview silently do nothing whenever MasterSoundFlag is off - exactly
-- backwards for a button whose purpose is letting you hear a sound before
-- enabling it.
function CritLog.UI.previewSound(soundKey)
    PlaySoundFile(CritLog.soundPath..CritLog.Constants.sounds[soundKey], "Master")
end

-- Thin wrapper around StaticPopup_Show that also bumps the resulting
-- dialog to FULLSCREEN_DIALOG strata - our own panels sit at FULLSCREEN
-- (see createPanelFrame below), which is ABOVE a StaticPopup's default
-- DIALOG strata, hiding confirmation dialogs behind whichever CritLog
-- panel opened them. Every StaticPopup_Show call in this addon should go
-- through here instead of calling it directly.
function CritLog.UI.showConfirmation(which, textArg1, textArg2, data)
    local dialog = StaticPopup_Show(which, textArg1, textArg2, data)
    if dialog then
        dialog:SetFrameStrata("FULLSCREEN_DIALOG")
    end
    return dialog
end

-- Same confirmation pattern as MainPanel.lua's "Reset All" dialog
-- (CRITLOGFOREVER_RESET_ALL_HIGHSCORES) - parameterized on the category label via
-- StaticPopup's text_arg1 substitution instead of one dialog per kind.
StaticPopupDialogs["CRITLOGFOREVER_RESET_CATEGORY"] = {
    text = "Delete every %s highscore entry? This cannot be undone.",
    button1 = "Delete",
    button2 = "Cancel",
    OnAccept = function(_, data)
        CritLog:ResetRecord(data.kind)
        CritLog:RefreshOptionsPanel()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

-- Clears a single highscore record (e.g. a false-positive value from some
-- other addon's damage numbers) without touching the other two. `label`
-- defaults to "Reset"; the main panel's three rows all use "Reset all"
-- instead - wording only, each one still just clears its own `kind`, not
-- the other two.
function CritLog.UI.createResetButton(parent, kind, label)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(60, 18)
    button:SetText(label or "Reset")
    button:SetNormalFontObject("GameFontNormalSmall")
    button:SetHighlightFontObject("GameFontHighlightSmall")
    button:SetScript("OnClick", function()
        CritLog.UI.showConfirmation("CRITLOGFOREVER_RESET_CATEGORY", CritLog.Constants.recordKinds[kind].label, nil, { kind = kind })
    end)
    return button
end

-- Bottom-center "Close" button - the built-in corner X and Escape (via
-- createPanelFrame's escape-stack registration) already close every
-- panel, but a corner X alone isn't always obvious enough.
function CritLog.UI.createCloseButton(parent)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(90, 22)
    button:SetText("Close")
    button:SetNormalFontObject("GameFontNormalSmall")
    button:SetHighlightFontObject("GameFontHighlightSmall")
    button:SetPoint("BOTTOM", parent, "BOTTOM", 0, 14)
    button:SetScript("OnClick", function()
        parent:Hide()
    end)
    return button
end

function CritLog.UI.createPreviewButton(parent, soundKey, width)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width or 70, 20)
    button:SetText("Preview")
    -- SetNormalFontObject/SetHighlightFontObject (not a direct
    -- GetFontString():SetFontObject() call) so the button's own built-in
    -- mouseover handling still switches between them correctly. Calling
    -- SetFontObject() directly on the shared FontString bypassed that
    -- state machine and left the text stuck yellow (the hover color)
    -- after the mouse left the button.
    button:SetNormalFontObject("GameFontNormalSmall")
    button:SetHighlightFontObject("GameFontHighlightSmall")
    button:SetScript("OnClick", function()
        CritLog.UI.previewSound(soundKey)
    end)
    return button
end

-- Fixed x-offset (from a checkbox/dropdown row's own left edge) for the
-- shared Preview-button column used throughout buildToggleRows below, and
-- by SoundPanel.lua's own "Roll Sounds..." button which lines up with it.
-- Exposed here (not a private local) so panels needing extra width for
-- that column can compute their own minimum safe width from it instead
-- of duplicating the number. Comfortably past every row label, including
-- Aura Sounds' "Warlock Healthstone Ritual", the longest one.
CritLog.UI.PREVIEW_COLUMN_X = 260

-- Every checkbox created by buildToggleRows across all panels, keyed by
-- CritLogForeverDB field name - RefreshOptionsPanel below re-syncs all of them on
-- every panel OnShow, regardless of which panel actually owns a given row.
local checkboxesByField = {}

-- Same idea as checkboxesByField, for buildToggleRows' dropdown rows
-- (entries with `options` instead of a plain boolean flag).
local dropdownsByField = {}

-- Same idea again, for buildToggleRows' slider rows (entries with
-- `slider` instead of a plain boolean flag or `options`) - each value is
-- `{ slider = <Slider frame>, updateValueText = <function(value)> }` so
-- RefreshOptionsPanel below can both move the thumb and refresh the
-- number/"Off" label without duplicating that logic.
local slidersByField = {}

-- Shows `text` in GameTooltip while the mouse is over `control` - shared
-- by checkbox and dropdown rows below. The checkbox's own hit area is
-- tiny, so the SetHitRectInsets calls at each call site grow it to cover
-- the row's label too, so hovering the text works, not just the control
-- itself.
--
-- This relies on createPanelFrame below using FULLSCREEN strata, not
-- TOOLTIP - GameTooltip itself defaults to TOOLTIP strata, so a panel
-- using that same strata would put the tooltip in direct competition
-- with the panel and lose.
-- Exported as CritLog.UI.attachTooltip since UI/MainPanel.lua also uses it,
-- for the Highscore List's table cells (e.g. a truncated target name).
function CritLog.UI.attachTooltip(control, text)
    if not text then
        return
    end

    control:HookScript("OnEnter", function(self)
        -- Hide before re-showing: GameTooltip is a single shared frame
        -- used by every addon, and doesn't always shrink back down to a
        -- new SetText's actual size if it's still showing when SetText
        -- is called again. Hiding first forces a clean reset every time.
        GameTooltip:Hide()
        GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
        GameTooltip:SetPoint("TOPLEFT", self, "BOTTOMLEFT", -10, -4)
        GameTooltip:SetText(text, nil, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    control:HookScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

-- Tooltip line appended to every control that needs the combat log, on
-- clients that block it for addons (CritLog.combatLogRestricted, see
-- Events.lua).
CritLog.UI.UNAVAILABLE_TEXT = "|cffff4040Not available on this client: it blocks combat log access for addons.|r"

-- True if `entry` (a buildToggleRows entry) needs the combat log and this
-- client blocks it.
local function isUnavailable(entry)
    return entry.needsCombatLog and CritLog.combatLogRestricted
end

-- Hint text for a row, with the unavailable notice appended when needed.
local function rowHint(entry)
    if isUnavailable(entry) then
        return entry.hint and (entry.hint.."\n\n"..CritLog.UI.UNAVAILABLE_TEXT) or CritLog.UI.UNAVAILABLE_TEXT
    end
    return entry.hint
end

local function grayOut(fontString)
    fontString:SetTextColor(0.5, 0.5, 0.5)
end

-- Disables a panel button that opens a combat-log-only sub-panel and
-- explains why on hover. Disabled buttons do not fire OnEnter/OnLeave by
-- default, so motion scripts are explicitly enabled while disabled.
function CritLog.UI.markButtonUnavailable(button)
    if not CritLog.combatLogRestricted then
        return
    end
    button:Disable()
    button:SetMotionScriptsWhileDisabled(true)
    CritLog.UI.attachTooltip(button, CritLog.UI.UNAVAILABLE_TEXT)
end

local function createDropdownRow(parent, entry, previous, previousXOffset)
    -- UIDropDownMenuTemplate's clickable texture extends ~16px left of the
    -- frame's own left edge, so this is nudged left to keep the control
    -- itself visually lined up with the checkboxes in the rows above/below it.
    local dropdown = CreateFrame("Frame", "CritLogForeverOptions"..entry.field, parent, "UIDropDownMenuTemplate")
    dropdown:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", previousXOffset - 16, -8)
    UIDropDownMenu_SetWidth(dropdown, 110)

    -- The options panels sit on "FULLSCREEN" strata (see createPanelFrame
    -- below), but Blizzard's shared dropdown-list frames (DropDownList1/2)
    -- are created at a lower fixed strata by default, so the menu opens
    -- behind our own panel unless bumped to "TOOLTIP" here.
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
        for _, option in ipairs(entry.options) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = option.label
            info.value = option.value
            info.checked = (CritLogForeverDB[entry.field] == option.value)
            info.func = function()
                CritLogForeverDB[entry.field] = option.value
                UIDropDownMenu_SetText(dropdown, option.label)
                CloseDropDownMenus()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    dropdownsByField[entry.field] = dropdown

    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", dropdown, "RIGHT", -8, 2)
    label:SetText(entry.label)

    if entry.sound then
        -- +16 cancels the -16 nudge above, landing back in the same
        -- Preview-button column the checkbox rows use.
        local previewButton = CritLog.UI.createPreviewButton(parent, entry.sound)
        previewButton:SetPoint("LEFT", dropdown, "LEFT", CritLog.UI.PREVIEW_COLUMN_X + 16, 0)
        -- Raised above the dropdown explicitly - the dropdown's own
        -- expanded hit rect (SetHitRectInsets below) reaches far enough
        -- right to cover this button, and both are siblings at the same
        -- default frame level, which would otherwise make the button
        -- unclickable.
        previewButton:SetFrameLevel(dropdown:GetFrameLevel() + 1)
    end

    if isUnavailable(entry) then
        UIDropDownMenu_DisableDropDown(dropdown)
        grayOut(label)
    end

    CritLog.UI.attachTooltip(dropdown, rowHint(entry))
    -- SetHitRectInsets(left, right, top, bottom) - a negative value grows
    -- the hit area outward, extending the dropdown's hit rect rightward
    -- to cover its own label too. A fixed value, not
    -- label:GetStringWidth() - these rows are built while the panel is
    -- still hidden, and an undrawn FontString reliably reports a width of
    -- 0.
    dropdown:SetHitRectInsets(0, -CritLog.UI.PREVIEW_COLUMN_X, 0, 0)

    return dropdown
end

-- `entry.slider` is `{ min, max, step }` (OptionsSliderTemplate). No
-- option in UI/MainPanel.lua currently uses a slider row; the builder is
-- kept for future numeric settings.
--
-- -40 (not the usual -10 checkbox/dropdown gap) leaves room for
-- OptionsSliderTemplate's own "Text" label, which renders *above* the
-- slider's own top edge, not inside its bounds.
local function createSliderRow(parent, entry, previous, previousXOffset)
    local slider = CreateFrame("Slider", "CritLogForeverOptions"..entry.field, parent, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", previousXOffset, -40)
    slider:SetWidth(180)
    slider:SetMinMaxValues(entry.slider.min, entry.slider.max)
    slider:SetValueStep(entry.slider.step)
    slider:SetObeyStepOnDrag(true)

    -- OptionsSliderTemplate's own Low/High/Text sub-widgets, same ones
    -- TitanCritLine's slider template relies on.
    _G[slider:GetName().."Low"]:SetText(tostring(entry.slider.min))
    _G[slider:GetName().."High"]:SetText(tostring(entry.slider.max))
    _G[slider:GetName().."Text"]:SetText(entry.label)

    -- Centered under the slider (TOP/BOTTOM, not TOPLEFT/BOTTOMLEFT) so
    -- the current value doesn't overlap the slider's own "Low" label.
    -- Purely visual - not used for row-chaining below, see rowAnchor.
    local valueText = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valueText:SetPoint("TOP", slider, "BOTTOM", 0, -2)

    local function updateValueText(value)
        valueText:SetText(tostring(value))
    end

    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        CritLogForeverDB[entry.field] = value
        updateValueText(value)
    end)

    slidersByField[entry.field] = { slider = slider, updateValueText = updateValueText }

    if isUnavailable(entry) then
        slider:Disable()
        grayOut(_G[slider:GetName().."Text"])
        grayOut(valueText)
    end

    CritLog.UI.attachTooltip(slider, rowHint(entry))

    -- A separate invisible anchor for buildToggleRows to chain the next
    -- row from, decoupled from the centered valueText: valueText's own
    -- BOTTOMLEFT would drift toward the slider's middle and shift every
    -- row after it.
    local rowAnchor = CreateFrame("Frame", nil, parent)
    rowAnchor:SetSize(1, 1)
    rowAnchor:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, -18)

    return rowAnchor
end

-- Shared row-building loop for every panel: a checkbox (or, for an entry
-- with `options`, a dropdown - see createDropdownRow above - or with
-- `slider`, a slider - see createSliderRow above), its label, an optional
-- preview button, and `entry.hint` shown as a hover tooltip via
-- attachTooltip above. Returns the last anchor region and its x-offset
-- so the caller can keep chaining further content below.
--
-- `sound` on an entry is a key into CritLog.Constants.sounds and gets a
-- "Preview" button on that row; flags with no sound of their own get none.
-- `indent = true` renders a smaller, indented sub-row instead of a
-- full-size one - for a set of toggles that belong under one master
-- switch (e.g. the 7 aura sounds under AuraSoundFlag) and should visually
-- read as a subordinate category, not as 7 more peers of the master row.
-- `note` renders a plain text row instead of a checkbox/dropdown - see
-- createDropdownRow's sibling branch below. `previewOnly` renders just a
-- label + Preview button with no checkbox/field at all, for entries that
-- share one master toggle elsewhere instead of each having their own
-- independent flag. `needsCombatLog = true` marks a row whose feature
-- relies on the combat log: on clients that block it for addons the
-- control is disabled, its label grayed out and the tooltip says why.
function CritLog.UI.buildToggleRows(parent, checkboxes, startAnchor)
    local previous = startAnchor
    -- 0 for the first row: startAnchor (a section heading) has no x-indent
    -- quirk to cancel. Every row after that anchors directly to the
    -- PREVIOUS row's own control (checkbox/dropdown), not to a hint line
    -- underneath it anymore - so there's no fixed per-row drift to cancel
    -- out here. `indent` rows add a further, one-time +20 on top of that
    -- for themselves, then subtract the same +20 back out of what they
    -- hand to the next row - so indentation doesn't compound across
    -- consecutive indented rows, and a normal row right after an indented
    -- block lands back at the same column as if the indent never happened.
    local previousXOffset = 0

    for _, entry in ipairs(checkboxes) do
        if entry.note then
            -- A plain text row, no checkbox/dropdown control - for
            -- explaining something that applies to several rows below it
            -- (e.g. the detection-mode meanings, which apply to all four
            -- mode dropdowns, not just the first one) without tying it to
            -- one specific toggle's hint line.
            local note = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            note:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", previousXOffset, -8)
            note:SetJustifyH("LEFT")
            note:SetText(entry.note)
            previous = note
            previousXOffset = 0
        elseif entry.options then
            previous = createDropdownRow(parent, entry, previous, previousXOffset)
            -- Cancels the -16 nudge createDropdownRow applies to the
            -- dropdown itself, so a row anchored below it lands back in the
            -- normal checkbox column instead of drifting 16px left.
            previousXOffset = 16
        elseif entry.slider then
            previous = createSliderRow(parent, entry, previous, previousXOffset)
            -- No indent quirk to cancel - createSliderRow doesn't add one
            -- (see its own comment above), so the next row lands back at
            -- the normal column just like after a plain checkbox row.
            previousXOffset = 0
        elseif entry.previewOnly then
            -- A plain label + Preview button, no checkbox and no
            -- CritLogForeverDB field at all - for a set of sounds that share one
            -- master toggle elsewhere (e.g. the 6 roll-result sounds
            -- under RollSoundFlag on the Sound Settings panel) rather than
            -- each having its own independent flag like Aura Sounds' 13
            -- entries do.
            local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            label:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", previousXOffset, -10)
            label:SetText(entry.label)

            local previewButton = CritLog.UI.createPreviewButton(parent, entry.sound)
            previewButton:SetPoint("LEFT", label, "LEFT", CritLog.UI.PREVIEW_COLUMN_X, 0)

            previous = label
            previousXOffset = 0
        else
            local indent = entry.indent and 20 or 0
            local checkSize = entry.indent and 20 or 26
            local labelFont = entry.indent and "GameFontHighlightSmall" or "GameFontHighlight"

            local check = CreateFrame("CheckButton", "CritLogForeverOptions"..entry.field, parent, "UICheckButtonTemplate")
            check:SetSize(checkSize, checkSize)
            check:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", previousXOffset + indent, -10)
            -- Hook rather than replace OnClick, so the template's default
            -- click sound still plays; GetChecked() returns 1/nil on some
            -- clients, so normalize to a real boolean before writing it
            -- back to the DB. RefreshOptionsPanel() afterward so a toggle
            -- with a visible effect elsewhere applies immediately instead
            -- of only the next time a panel is opened - harmless for
            -- every other checkbox, since the registered refresh
            -- callbacks just re-read CritLogForeverDB and re-apply the same
            -- state.
            check:HookScript("OnClick", function(self)
                CritLogForeverDB[entry.field] = self:GetChecked() and true or false
                CritLog:RefreshOptionsPanel()
            end)
            checkboxesByField[entry.field] = check

            local label = parent:CreateFontString(nil, "OVERLAY", labelFont)
            label:SetPoint("LEFT", check, "RIGHT", 2, 1)
            label:SetText(entry.label)

            if entry.sound then
                -- Anchored to a fixed offset from the checkbox itself
                -- rather than to the label, so button position doesn't
                -- depend on label length.
                local previewButton = CritLog.UI.createPreviewButton(parent, entry.sound)
                previewButton:SetPoint("LEFT", check, "LEFT", CritLog.UI.PREVIEW_COLUMN_X - indent, 0)
                -- Raised above the checkbox explicitly - same reason as
                -- createDropdownRow above: the checkbox's own expanded
                -- hit rect (SetHitRectInsets below) overlaps this
                -- button's left edge, and both are siblings at the same
                -- default frame level, which would otherwise make the
                -- button unclickable.
                previewButton:SetFrameLevel(check:GetFrameLevel() + 1)
            end

            if isUnavailable(entry) then
                check:Disable()
                -- Disabled buttons skip OnEnter/OnLeave unless told
                -- otherwise; the tooltip explains why it is unavailable.
                check:SetMotionScriptsWhileDisabled(true)
                grayOut(label)
            end

            CritLog.UI.attachTooltip(check, rowHint(entry))
            -- SetHitRectInsets(left, right, top, bottom) - a negative
            -- value grows the hit area outward, extending the checkbox's
            -- hit rect rightward to cover its own label too. A fixed
            -- value, not label:GetStringWidth() - checkboxes are built
            -- while the panel is still hidden, so the label's width
            -- reads as 0 at this point.
            check:SetHitRectInsets(0, -CritLog.UI.PREVIEW_COLUMN_X, 0, 0)

            previous = check
            previousXOffset = -indent
        end
    end

    return previous, previousXOffset
end

-- UISpecialFrames's native Escape behavior hides every registered frame
-- that's currently shown, all at once - fine for a single frame, wrong for
-- us with up to 3 panels open simultaneously (one Escape press would close
-- all of them instead of just the topmost). Only the most-recently-shown
-- panel's name is ever actually present in UISpecialFrames; on hide, the
-- next-most-recent one (if any) is re-registered - so Escape closes them
-- one at a time, in the order they were opened, like a normal window stack.
local escapeFrameStack = {}

-- The one name we've actually put in UISpecialFrames right now, or nil.
-- Tracked explicitly instead of inferred from the stack, since panels
-- aren't always closed in reverse-open order (e.g. panel A opened, then
-- B, then A closed directly via its own close button while B is still
-- open) - explicitly removing whatever `registeredFrame` currently is
-- keeps UISpecialFrames correct regardless of close order.
local registeredFrame

local function removeFromTable(t, value)
    for i, existing in ipairs(t) do
        if existing == value then
            table.remove(t, i)
            return
        end
    end
end

local function setRegisteredFrame(name)
    if registeredFrame then
        removeFromTable(UISpecialFrames, registeredFrame)
    end
    registeredFrame = name
    if registeredFrame then
        tinsert(UISpecialFrames, registeredFrame)
    end
end

local function pushEscapeFrame(name)
    removeFromTable(escapeFrameStack, name)
    table.insert(escapeFrameStack, name)
    setRegisteredFrame(name)
end

local function popEscapeFrame(name)
    removeFromTable(escapeFrameStack, name)
    setRegisteredFrame(escapeFrameStack[#escapeFrameStack])
end

-- Closes a panel's own direct children (by frame name) when it closes.
-- Each panel hooks this with its own literal list of the frame names it
-- opens (see each UI/*.lua file's own buildXFrame) - no dynamic parent-
-- tracking needed, the tree is small and fixed. Cascades naturally:
-- hiding a child here triggers that child's own OnHide, which closes its
-- own children the same way, all the way down.
function CritLog.UI.closeChildPanels(childNames)
    for _, name in ipairs(childNames) do
        local child = _G[name]
        if child then
            child:Hide()
        end
    end
end

-- Every panel needs to stay above other addon UI and share the same
-- drag/close behavior, so this sets up everything but the content.
function CritLog.UI.createPanelFrame(name, title, width, height)
    local f = CreateFrame("Frame", name, UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(width, height)
    -- FULLSCREEN, not TOOLTIP: other addons commonly sit at
    -- MEDIUM/HIGH/DIALOG, so FULLSCREEN keeps the options panels on top
    -- of them - and unlike TOOLTIP, it stays below GameTooltip's own
    -- default strata, so toggle-row hover tooltips (see attachTooltip in
    -- this file) still render on top. SetToplevel raises it above
    -- same-strata siblings whenever it's clicked, same as other dialogs.
    f:SetFrameStrata("FULLSCREEN")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f.TitleText:SetText(title)
    f:SetScript("OnShow", function()
        CritLog:RefreshOptionsPanel()
        pushEscapeFrame(name)
    end)
    f:SetScript("OnHide", function()
        popEscapeFrame(name)
    end)
    f:Hide()
    return f
end

-- Panels register a refresh callback here instead of RefreshOptionsPanel
-- reaching into each panel file's own frame locals directly - keeps every
-- panel file self-contained (MainPanel.lua doesn't need to know
-- RosterPanel.lua's internals or vice versa).
local refreshCallbacks = {}

function CritLog.UI.registerRefresh(callback)
    table.insert(refreshCallbacks, callback)
end

-- CritLogForeverDB can change while a panel is closed (new highscores, /clf toggles
-- from chat), so re-read everything on every OnShow rather than only when
-- a frame is first built. Every panel's OnShow calls this via
-- createPanelFrame above; a callback only touches what exists (its own
-- frame local may still be nil if that panel was never opened).
function CritLog:RefreshOptionsPanel()
    for _, callback in ipairs(refreshCallbacks) do
        callback()
    end

    for field, check in pairs(checkboxesByField) do
        check:SetChecked(CritLogForeverDB[field])
    end

    -- All current dropdown rows share the same detectionModes option set
    -- (see Core/Constants.lua) - fine to assume here since it's the only
    -- one in use; would need a per-field option list if that changes.
    for field, dropdown in pairs(dropdownsByField) do
        for _, option in ipairs(CritLog.Constants.detectionModes) do
            if option.value == CritLogForeverDB[field] then
                UIDropDownMenu_SetText(dropdown, option.label)
                break
            end
        end
    end

    for field, entry in pairs(slidersByField) do
        entry.slider:SetValue(CritLogForeverDB[field])
        entry.updateValueText(CritLogForeverDB[field])
    end
end
