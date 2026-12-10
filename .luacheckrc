-- Luacheck config for CritLog Forever.
--
-- WoW's client runs Lua 5.1 with a sandboxed standard library plus its own
-- large C API. Rather than importing a generic multi-thousand-entry globals
-- list, `stds.wow` below only lists the API surface CritLog actually calls.
-- Extend it when new API calls are added.

stds.wow = {
    read_globals = {
        -- WoW client API used by the addon modules
        "CreateFrame",
        "PlaySoundFile",
        "UnitGUID",
        "UnitName",
        "UnitGroupRolesAssigned", -- role-based death-sound matching
        "UnitIsDeadOrGhost", -- Core/Deaths.lua
        "UnitIsFeignDeath",
        "IsInRaid",
        "GetNumGroupMembers",
        "GetNumSubgroupMembers",
        "InCombatLockdown",
        "IsInInstance", -- Core/Debug.lua: log line context
        "time", -- Core/Debug.lua: log line timestamps
        "date",
        "tContains",
        -- Core/DamageMeter.lua: fight highscores from the damage meter
        "C_DamageMeter",
        "C_Spell",
        "C_Timer",
        "Enum",
        -- Core/UnitCombat.lua: crit splash font
        "STANDARD_TEXT_FONT",
        -- UI/MainPanel.lua: whisper-target autocomplete for the Highscore
        -- List's "Whisper to" box - online friends, Battle.net friends
        -- currently playing WoW, and online guild members
        "C_FriendList",
        "BNGetNumFriends",
        "C_BattleNet",
        "IsInGuild",
        "GetNumGuildMembers",
        "GetGuildRosterInfo",
        "C_AddOns",
        -- UI/Shared.lua: parent frame for the standalone options panels
        "UIParent",
        -- UI/Shared.lua: registers panels so Escape closes them
        "UISpecialFrames",
        "tinsert",
        -- UI/Shared.lua: the dps/tank/heal/boss detection-mode dropdowns
        "UIDropDownMenu_SetWidth",
        "UIDropDownMenu_Initialize",
        "UIDropDownMenu_CreateInfo",
        "UIDropDownMenu_AddButton",
        "UIDropDownMenu_SetText",
        "CloseDropDownMenus",
        "DropDownList1",
        "DropDownList2",
        -- UI/MainPanel.lua: confirmation dialog before Reset All
        "StaticPopup_Show",
        -- UI/Shared.lua: hover tooltip for each toggle row
        "GameTooltip",
        -- Events.lua/UI/TitanButton.lua: gate + build the optional
        -- TitanPanel status-bar button
        "IsAddOnLoaded",
        -- UI/Shared.lua: grays out combat-log-only dropdown rows
        "UIDropDownMenu_DisableDropDown",
        -- Midnight API: values the client keeps secret from addons
        "issecretvalue",
        "TitanPanelButton_OnClick",
        "TitanPanelButton_UpdateButton",
        "Titan_Menu",
        -- UI/MainPanel.lua: Highscore List popup's Post button
        "SendChatMessage",
        "C_ChatInfo",
    },
    globals = {
        -- Blizzard slash-command convention: SlashCmdList is a client-owned
        -- global table that addons register new keys into.
        "SlashCmdList",
        -- Same convention: StaticPopupDialogs is a client-owned global
        -- table that addons register new dialog definitions into.
        "StaticPopupDialogs",
    },
}

std = "lua51+wow"

-- Long hard-coded name lists are one-liners by nature; wrapping them
-- would hurt readability more than it helps.
max_line_length = false

-- CritLog uses Lua's colon-method OOP idiom throughout (function
-- CritLog:Foo()); most handlers don't need self, and that's expected for
-- event-dispatch-style methods, not a defect to fix line by line.
self = false

globals = {
    "SlashCmdList",
    -- SavedVariables, written by every module. The addon namespace itself
    -- is the private `...` table, not a global.
    "CritLogForeverDB",
    -- Account-wide SavedVariables: the debug log (Core/Debug.lua).
    "CritLogForeverLog",
    -- UI/TitanButton.lua: registry.buttonTextFunction/tooltipTextFunction
    -- must be global function name strings (Titan calls _G[name]()), not
    -- local functions or CritLog.* table fields - see the reference
    -- implementation this is modeled on (TitanCritLine.lua's tcl_* globals).
    "CritLogForeverTitan_GetButtonText",
    "CritLogForeverTitan_GetTooltipText",
    "CritLogForeverTitan_MenuGenerator",
}

files["Commands.lua"] = {
    -- Slash-command names are required globals under Blizzard's convention.
    globals = {
        "SLASH_CRITLOGFOREVER1",
        "SLASH_CRITLOGFOREVER2",
    },
}

-- busted specs run outside the client and load the addon files with a
-- stub namespace.
files["tests/spec/**"] = {
    std = "+busted",
    globals = { "CritLogForeverDB", "CritLogForeverLog" },
}

exclude_files = {
    "tests/lint/*",
    -- Nested agent worktrees can end up inside the repo directory during
    -- development; never part of the project itself.
    ".claude/*",
}
