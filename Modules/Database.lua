-- Modules/Database.lua
-- Database module for managing SavedVariables

local ADDON_NAME, BFL = ...
local DB = BFL:RegisterModule("DB", {})

-- Optimization: Cache CustomNames Lib usage
local CustomNamesLib = nil
local ThemePalette = BFL:GetModule("ThemePalette")

-- Built-in groups are derived from friend state and must never be persisted as
-- custom friend-group assignments. Keep this fallback local so the invariant
-- also holds while the Groups module is still initializing.
local NON_PERSISTED_FRIEND_GROUPS = {
	favorites = true,
	ingame = true,
	recentlyadded = true,
	nogroup = true,
	["ruleset:PVE"] = true,
	["ruleset:PVP"] = true,
	["ruleset:RP"] = true,
	["ruleset:RPPVP"] = true,
}

-- Default values
local defaults = {
	groupStates = {},
	customGroups = {},
	friendGroups = {},
	titleFriendNotes = { enabled = true, notes = {}, backups = {}, active = {}, originals = {} },
	showBlizzardOption = false, -- Show "Show Blizzard's Friendlist" in menu
	blizzardDiagnosticsMigrationVersion = 1, -- 3.1.4 resets legacy access once; later opt-ins remain untouched
	showWelcomeMessage = true, -- Show the welcome message on login
	enableSmoothScrolling = false, -- Mainline friends list animation is opt-in
	enableSettingsSmoothScrolling = false,
	groupOrder = nil, -- nil = use default group order
	highestGroupOnly = false,
	enableRulesetGroups = false,
	groupColors = {}, -- {groupId: {r, g, b}} - custom colors for group headers
	groupCountColors = {}, -- {groupId: {r, g, b}} - custom colors for group counts (overrides global)
	groupArrowColors = {}, -- {groupId: {r, g, b}} - custom colors for group arrows (overrides global)
	-- Raid Shortcuts
	raidShortcuts = {
		mainTank = { modifier = "SHIFT", button = "RightButton" },
		mainAssist = { modifier = "CTRL", button = "RightButton" },
		lead = { modifier = "ALT", button = "LeftButton" },
		promote = { modifier = "ALT", button = "RightButton" },
	},
	-- Individual Shortcut Toggles
	raidShortcutEnabled_mainTank = true,
	raidShortcutEnabled_mainAssist = true,
	raidShortcutEnabled_lead = true,
	raidShortcutEnabled_promote = true,
	-- Raid Tools Settings
	raidToolsSortMode = "tmrh", -- Sort mode: "tmrh" (Tanks>Melee>Ranged>Healers) or "thmr" (Tanks>Healers>Melee>Ranged)
	raidToolsPreserveGroups = {}, -- Table of preserved group numbers: {[1]=true, [3]=true} = groups 1 and 3 are preserved
	raidToolsResumeAfterCombat = true, -- Auto-resume sorting after leaving combat
	raidToolsBalanceDps = false, -- Balance DPS across groups during split
	enableReadyCheckButton = false, -- Show compact ready check button in the raid header

	nicknames = {}, -- {friendUID: "Nickname"} - custom nicknames for friends
	lastInvitedAccounts = {}, -- {friendUID: gameAccountID} - remembers last invited game account per friend
	preferredGameAccounts = {}, -- {friendUID: gameAccountID} - user-selected preferred game account per friend
	-- Visual Settings
	compactMode = false, -- Use compact button layout
	theme = "blizzard", -- Registered UI theme ID; built-ins and addon-backed themes are declared by ThemeManager
	themeManuallySelected = false,
	hideThemeAvatar = true,
	darkThemeSettings = ThemePalette and ThemePalette:GetDefaultDarkSettings() or {},
	customThemeSettings = ThemePalette and ThemePalette:GetDefaultCustomSettings() or {},
	customTheme = {},
	enableElvUISkin = false, -- Legacy ElvUI skin toggle shown outside beta theme settings
	fontSize = "normal", -- "small", "normal", "large"
	useThemedDialogs = true,
	settingsWindowSize = {},
	settingsWindowDetached = false,
	settingsWindowPosition = {},
	settingsPreviewWidth = 380,
	settingsPreviewHeight = 600,
	settingsPreviewCollapsed = false,
	settingsNewReadState = {},
	fontWindowTitle = "", -- Empty face and zero size preserve each native font.
	fontSizeWindowTitle = 0,
	fontActionButton = "",
	fontSizeActionButton = 0,
	-- Font Customization (LibSharedMedia)
	fontFriendName = "Friz Quadrata TT",
	fontSizeFriendName = 12,
	fontOutlineFriendName = "SLUG",
	fontShadowFriendName = false,
	fontColorFriendName = { r = 0.510, g = 0.773, b = 1.0, a = 1 }, -- Blizzard BNet Blue {r=0.51, g=0.773, b=1.0}
	fontFriendInfo = "Friz Quadrata TT",
	fontSizeFriendInfo = 10,
	fontOutlineFriendInfo = "SLUG",
	fontShadowFriendInfo = false,
	fontColorFriendInfo = { r = 0.510, g = 0.510, b = 0.510, a = 1 }, -- Blizzard Gray {r=0.51, g=0.51, b=0.51}
	-- Tab Font Customization
	fontTabText = "Friz Quadrata TT",
	fontSizeTabText = 12,
	fontOutlineTabText = "SLUG",
	fontShadowTabText = false,
	fontColorTabText = { r = 1.0, g = 0.82, b = 0.0, a = 1 }, -- Normal/Highlight yellow {r=1.0, g=0.82, b=0}
	-- Raid Name Font Customization
	fontRaidName = "Friz Quadrata TT",
	fontSizeRaidName = 12,
	fontOutlineRaidName = "SLUG",
	fontShadowRaidName = false,
	fontColorRaidName = { r = 1.0, g = 0.82, b = 0.0, a = 1 }, -- Class color override usually applies, but default valid
	-- Group Header Font Customization
	fontGroupHeader = "Friz Quadrata TT",
	fontSizeGroupHeader = 12,
	fontOutlineGroupHeader = "SLUG",
	fontShadowGroupHeader = false,
	colorGroupCount = nil, -- Default: nil (Inherit from Group Color)
	colorGroupArrow = nil, -- Default: nil (Inherit from Group Color)

	colorClassNames = true, -- Color character names by class (default: ON)
	showGameIcon = true, -- Show game icon next to friend name (default: ON)
	simpleMode = false, -- Use simple/compact mode (default: OFF)
	simpleModeShowSearch = true, -- Show search bar in simple mode (default: ON)
	hideEmptyGroups = false, -- Hide groups with no online friends (default: OFF)
	headerCountFormat = "visible", -- Group header count format: "visible", "online", "both" (default: visible)
	groupHeaderAlign = "LEFT", -- Alignment of group header text: "LEFT", "CENTER", "RIGHT" (default: LEFT)
	showGroupArrow = true, -- Show the collapse/expand arrow on group headers (default: ON)
	groupArrowAlign = "LEFT", -- Alignment of group header arrow: "LEFT", "CENTER", "RIGHT" (default: LEFT)
	showFactionIcons = false, -- Show faction icons next to character names (default: OFF)
	showRealmName = false, -- Show realm name for cross-realm friends (default: OFF)
	showTitleFriendAccountName = false,
	grayOtherFaction = false, -- Gray out friends from other faction (default: OFF)
	grayOtherRuleset = false,
	showMobileAsAFK = false, -- Show mobile friends with AFK status icon (default: OFF)
	treatMobileAsOffline = false, -- Treat mobile friends as offline (display in Offline group) (default: OFF)
	nameDisplayFormat = "%name%", -- LEGACY: Migrated to nameFormatPreset/nameFormatCustom
	nameFormatPreset = "default", -- Preset: "default", "battletag", "battletag_only", "nickname", "character", "name_only", "custom"
	nameFormatCustom = "%name%", -- Custom format string (used when nameFormatPreset == "custom")
	infoFormatPreset = "default", -- Preset: "default", "zone", "level", "class_zone", "level_class_zone", "game", "disabled", "custom"
	infoFormatCustom = "%level%, %zone%", -- Custom info format string (used when infoFormatPreset == "custom")
	friendFormatColors = {},
	showFriendLocalTime = false,
	useLegacyFriendTooltip = false,
	friendTimeOffsets = {},
	enableInGameGroup = false, -- Enable dynamic "In-Game" group (default: OFF)
	inGameGroupMode = "same_game", -- "same_game" (WoW matching project) or "any_game" (Any BNet game)
	windowScale = 1.0, -- Window scale factor: 0.5 = 50%, 1.0 = 100%, 2.0 = 200% (default: 100%)
	hideMaxLevel = false, -- Hide level display for max level characters (default: OFF)
	colorLevelByDifficulty = true, -- Color level text by difficulty (grey/green/yellow/orange/red) (default: ON)
	showNoteIcon = false, -- Deprecated compatibility value; no note icon is rendered
	accordionGroups = false, -- Only allow one group to be open at a time (default: OFF)
	showFavoritesGroup = true, -- Show the Favorites group (default: ON)
	enableFavoriteIcon = true, -- Show the Favorite icon on the friend button (default: ON)
	favoriteIconStyle = "bfl", -- Favorite icon style: "bfl", "blizzard", or "modern"
	showFactionBg = false, -- Show faction color as background (default: OFF)
	showMultiAccountBadge = true, -- Show badge on friends with multiple game accounts online (default: ON)
	showMultiAccountInfo = true, -- Append multi-account details to the info line (default: ON)
	-- Sort Settings
	primarySort = "status", -- Primary sort method: status, name, level, zone (default: status)
	secondarySort = "name", -- Secondary sort method: none, name, level, zone (default: name)
	enableTertiarySort = false,
	tertiarySort = "none",
	-- Filter Settings
	quickFilter = "all", -- Quick filter mode: all, online, offline, wowonline, wow, bnet, hideafk, retail, ingame (default: all)
	quickFilterTags = {}, -- Selected Friend Tag facets: { [tagId] = true }
	customQuickFilters = {}, -- User-created QuickFilter definitions (account-wide)
	quickFilterVisibility = {}, -- {filterId: boolean}; nil means visible
	quickFilterOrder = {}, -- Ordered list of built-in and custom QuickFilter IDs
	nextCustomQuickFilterId = 1,
	customSorters = {}, -- User-created sorter definitions (account-wide)
	sorterVisibility = {}, -- {sorterId: boolean}; nil means visible
	sorterOrder = {}, -- Ordered list of built-in and custom sorter IDs
	nextCustomSorterId = 1,
	-- Streamer Mode
	streamerModeActive = false, -- Enable Streamer Mode (default: OFF)
	showStreamerModeButton = true, -- Show Streamer Mode button (default: ON)
	streamerModeHeaderText = "Streamer Mode", -- Text to replace BattleTag with
	streamerModeNameFormat = "battletag", -- Name format in streamer mode: "battletag", "character", "custom" (default: battletag)
	-- Debug Settings
	debugPrintEnabled = false, -- Toggle debug prints with /bfl debug print
	-- Beta Features
	enableBetaFeatures = false, -- Enable experimental Beta features (default: OFF)
	-- Stable optional features
	externalMenuBridgeEnabled = true, -- Add supported addon actions to supported BFL context menus (default: ON)
	externalMenuBridgeDefaultMigrationVersion = 1, -- v2.9.1 one-time enablement; later user choices remain untouched
	contactMemory = {
		version = 1,
		enabled = false,
		contacts = {},
		tags = {},
		settings = {
			showTooltipSection = true,
			hideInStreamerMode = true,
			nextTagId = 1,
		},
	},
	knownCharacters = { enabled = false, observeBattleNet = false, maxTooltipCharacters = 3, contacts = {} },
	friendTagsSchemaVersion = 1,
	friendTagSettings = {
		sections = {},
		removedBlizzardTags = {},
		enabled = true,
		showRowChips = true,
		showTooltipChips = true,
		showBrokerChips = true,
		showMenuTagCounts = true,
		showTagsInStreamerMode = false,
		rowMode = "chip_line",
		compactRowMode = "icon_only",
		maxRowChips = 3,
		chipsPerLine = 3,
		fullWidthTagRows = false,
		hideDynamicGroupTagChip = false,
		chipIconSize = 11,
		chipFont = "Friz Quadrata TT",
		chipFontSize = 10,
		chipFontFlags = "SLUG",
		maxTooltipChips = 8,
		enableDynamicTagGroups = false,
		dynamicTagGroupFilter = "all",
		prioritizeDynamicTagGroups = false,
		dynamicTagGroupHeaderStyle = "standard",
		includeCustomTagsInSearch = true,
		includeBlizzardTagsInSearch = true,
	},
	friendTagProfiles = {},
	customFriendTags = {},
	friendCustomTags = {},
	friendBlizzardTags = {},
	friendTagsLegacyContactMemoryTagMap = {},
	friendTagsLegacyContactMemoryMigrated = false,
	nextCustomFriendTagID = 1,
	autoRaidAssist = {
		version = 1,
		enabled = false,
		targets = {},
	},
	-- Global Sync Settings
	enableGlobalSync = false, -- Enable Global Friend Sync (default: OFF)
	enableGlobalSyncDeletion = false, -- Enable deletion of friends during sync (default: OFF)

	-- Main Frame Edit Mode (Phase EditMode)
	friendsFrameStyle = BFL.IsRetail and "modern" or "legacy", -- Requested UI style; capability fallback never overwrites this value
	forceModernFriendsUI = false, -- Developer override for testing Modern when the client does not expose C_SocialUI
	appearanceOnboardingVersion = 0, -- One-time Retail style/theme onboarding schema; installation-local and not imported
	appearanceOnboardingResume = false, -- Temporary reload-resume state; installation-local and not imported
	tableLayouts = { version = 1 },
	tableClassIconStyle = "blizzard",
	showInterfaceStyleSwitch = false,
	modernFriendTabOrder = {}, -- Modern SocialUI side-tab order; missing IDs are appended in their default order
	modernSideTabPosition = "right",
	modernFriendTabVisibility = {}, -- Per-tab visibility; missing IDs remain visible
	modernFriendTabPopulatedOnly = { quick_join = false, friend_requests = false }, -- Optional empty-state hiding for count-driven tabs
	mainFrameSize = {}, -- {[layoutName] = {width, height}} - Main frame size per layout
	mainFramePosition = {}, -- {Shared = {point, x, y}}; legacy per-layout keys migrate on FrameSettings initialization
	settingsCenterWindow = { width = 1080, height = 700, locked = false, density = "compact" }, -- LibSettingsDesigner window state
	settingsCenterSeenNewTags = {}, -- Host-owned seen state for LibSettingsDesigner new badges
	mainFramePositionMigrated = false, -- Track if old position has been migrated (one-time)
	lockWindow = false, -- Lock the frame to prevent movement
	showWindowLockButton = true,
	defaultFrameWidth = 415, -- User-customizable default width (350-800)
	defaultFrameHeight = 570, -- User-customizable default height (400-1200)

	-- Data Broker Settings
	brokerEnabled = false, -- Enable Data Broker integration (default: OFF)
	brokerShowIcon = true, -- Show icon on display addons (default: ON)
	brokerShowLabel = true, -- Show label text (default: ON)
	brokerShowTotal = true, -- Show total count (default: ON)
	brokerShowGroups = false, -- Split counts by WoW/BNet (default: OFF, shows combined)
	brokerShowWoWIcon = true, -- Show the WoW count icon when counts are split (default: ON)
	brokerShowBNetIcon = true, -- Show the Battle.net count icon when counts are split (default: ON)
	brokerShowClassIcons = false, -- Show class icons in the broker tooltip (default: OFF)
	brokerTooltipMode = "advanced", -- Tooltip detail level: "basic" or "advanced" (default: advanced)
	brokerClickAction = "toggle", -- Left click action: "toggle", "friends", "settings" (default: toggle)
	brokerShowHints = true, -- Show hint text in LDB tooltip footer (default: ON)
	brokerFont = "Friz Quadrata TT", -- Broker tooltip font face
	brokerFontSize = 12, -- Broker tooltip font size
	brokerFontFlags = "SLUG", -- Broker tooltip font rendering flags
	brokerUseCustomFontForNonLatin = false, -- Use selected broker tooltip font for non-latin alphabets (default: OFF)
	brokerSeparatorColor = { r = 0.3, g = 0.3, b = 0.3, a = 0.5 }, -- Shared Friends/Guild Broker group and footer separator color
	brokerTooltipThemeSettings = {
		blizzard = {},
		dark = {},
		custom = {},
		elvui = {},
		ellesmereui = {},
	}, -- Per-theme broker tooltip background overrides; nil values inherit theme defaults
	brokerShowColStatus = false, -- Column: Status icon (default: OFF)
	brokerShowColTags = true,
	brokerGroupHeaderAlign = "LEFT", -- Friends Broker group header alignment: LEFT/CENTER/RIGHT
	-- Guild Data Broker Settings
	guildBrokerEnabled = false, -- Enable Guild Data Broker plugin (default: OFF)
	guildBrokerShowIcon = true, -- Show guild icon on display addons (default: ON)
	guildBrokerShowLabel = true, -- Show label text (default: ON)
	guildBrokerShowTotal = true, -- Show total member count (default: ON)
	guildBrokerTooltipMode = "advanced", -- Deprecated compatibility value; Guild Broker uses its single supported tooltip layout
	guildBrokerClickAction = "guild_tab", -- Left click action: "guild_tab", "settings" (default: guild_tab)
	guildBrokerShowHints = true, -- Show hint text in tooltip footer (default: ON)
	guildBrokerShowApplicants = true, -- Show pending Guild Finder applicant count when available
	guildBrokerGroupMode = "none", -- Group mode: "none", "by_rank", "by_class" (default: none)
	guildBrokerFilter = "online", -- Default filter: "all", "online" (default: online)
	guildBrokerMaxRows = 100, -- Max rows in tooltip (performance cap, default: 100)
	guildBrokerHideLevelAtMax = false, -- Hide level column for max-level characters (default: OFF)
	guildBrokerShowColNickname = false, -- Column: Nickname (default: OFF)
	guildBrokerShowColName = true, -- Column: Name (default: ON)
	guildBrokerShowColLevel = true, -- Column: Level (default: ON)
	guildBrokerShowColClass = true, -- Column: Class (default: ON)
	guildBrokerShowColProfessions = false, -- Column: Professions (default: OFF)
	guildBrokerShowColRank = true, -- Column: Rank (default: ON)
	guildBrokerShowColZone = true, -- Column: Zone (default: ON)
	guildBrokerShowColNote = false, -- Column: Public Note (default: OFF)
	guildBrokerShowColOfficerNote = false, -- Column: Officer Note (default: OFF, privacy-sensitive)
	guildBrokerShowColLastOnline = true, -- Column: Last Online (default: ON)
	guildBrokerColumnOrder = {}, -- Column order persistence
	guildBrokerCollapsedGroups = {}, -- Collapsed rank/class groups
	guildBrokerSortMode = "name", -- Sort mode: "name", "rank", "level", "class", "zone", "nickname" (default: name)
	guildBrokerExcludeSelf = false, -- Exclude the player from guild list and online count (default: OFF)
	guildBrokerShowClassIcons = false, -- Show class icons in tooltip name column (default: OFF)
	guildBrokerNicknameColor = nil, -- Custom nickname color {r, g, b} (nil = class color)
	guildBrokerRankColor = nil, -- Custom rank column color {r, g, b} (nil = default white)
	guildBrokerZoneColor = nil, -- Custom zone column color {r, g, b} (nil = default white)
	guildBrokerNoteColor = nil, -- Custom note column color {r, g, b} (nil = default white)
	guildBrokerOfficerNoteColor = nil, -- Custom officer note column color {r, g, b} (nil = default white)
	guildNicknames = {}, -- Guild member nicknames {"Name-Realm": "Nickname"}
	-- Guild Tab Settings
	enableGuildTab = false, -- Enable the Guild tab in BetterFriendlist (default: OFF, opt-in)
	guildTabFilterMode = "online", -- Default filter for Guild Tab (default: online)
	guildTabSortMode = "rank", -- Default sort for Guild Tab (default: rank)
	guildTabShowClassIcons = true, -- Display class icons in Guild Tab rows
	guildTabUseNicknames = true, -- Use BetterFriendlist-local guild nicknames in Guild Tab rows
	guildTabShowTabard = false, -- Deprecated/hidden: not part of the Retail-first Guild Tab beta
	guildTabShowILvlColumn = false, -- Deprecated/hidden: not part of the Retail-first Guild Tab beta
	-- Classic Guild Tab Settings (legacy, kept for compat)
	hideGuildTab = false, -- Hide the Guild tab completely (Classic only, default: OFF)
	-- UI Panel System
	useUIPanelSystem = false, -- Use ShowUIPanel/HideUIPanel for automatic repositioning (default: OFF)
	friendListClickWhisperEnabled = false, -- Allow friend row left-click actions to start whispers (default: OFF)
	friendListClickWhisperMode = "double", -- Friend row whisper trigger: "double" or "single" (default: double)
	-- Note Sync
	syncGroupsToNote = false, -- Sync group assignments to friend notes (default: OFF)

	-- Taint-Free Whisper

	-- Recently Added Group
	enableRecentlyAddedGroup = false, -- Enable "Recently Added" builtin group (default: OFF)
	recentlyAddedDurationUnit = "days", -- Duration unit: "days", "hours", "minutes" (default: days)
	recentlyAddedDurationValue = 7, -- Duration value (default: 7)
	recentlyAddedTimestamps = {}, -- {friendUID: unixTimestamp} - when each friend was first seen
	knownFriendUIDs = {}, -- {friendUID: true} - snapshot of all known friends for diffing

	-- WHO Frame Settings
	whoClassColorNames = true, -- Color WHO result names by class color (default: ON)
	whoShowClassIcons = true, -- Show class icon in WHO result rows (default: ON)
	whoLevelColors = true, -- Color level text by difficulty (default: ON)
	whoZebraStripes = true, -- Alternating row backgrounds in WHO (default: ON)
	whoZebraStripeStrength = 0.3, -- Opacity for alternating WHO row backgrounds
	whoSearchHistoryEnabled = true, -- Enable WHO search history (default: ON)
	whoSearchHistoryMax = 8, -- Maximum search history entries (default: 8)
	whoDoubleClickAction = "whisper", -- Double-click action: whisper or invite (default: whisper)
	whoOpenOnChatShiftClick = false,
	whoSearchHistory = {}, -- Stored search history entries
	whoSearchPresets = {}, -- Explicitly bookmarked text queries, capped by WhoSearches
	whoSearchBuilderDocked = false, -- Search Builder docked mode (default: OFF, flyout overlay)

	-- Migration tracking
	friendGroupsMigrated = false, -- Track if FriendGroups migration has been completed
	themeSettingsIndependentDefaultsVersion = 1, -- Tracks independent Theme tab default derivation
	lastChangelogVersion = "0.0.0", -- Last version the user saw the changelog for
	settingsRedesignHintSeen = false, -- Account-wide acknowledgement of the redesigned settings
	settingsSearchSelections = {},
	changelogReadState = { through = "", versions = {} },
	changelogWindowSize = { width = 600, height = 500 },
	version = BFL.Version,
}

function DB:InternalDeepCopy(orig)
	local orig_type = type(orig)
	local copy
	if orig_type == "table" then
		copy = {}
		for orig_key, orig_value in next, orig, nil do
			copy[self:InternalDeepCopy(orig_key)] = self:InternalDeepCopy(orig_value)
		end
		setmetatable(copy, self:InternalDeepCopy(getmetatable(orig)))
	else -- number, string, boolean, etc
		copy = orig
	end
	return copy
end

-- Import is prepared without rebinding or mutating the live SavedVariables table.
-- Module initialization is deliberately not used here: it can write to libraries,
-- register callbacks, or synchronize friend notes before an import has committed.
local LEGACY_V2_PROFILE_KEYS = {
	"compactMode", "theme", "darkThemeSettings", "customTheme", "enableElvUISkin", "fontSize", "windowScale",
	"hideMaxLevel", "accordionGroups", "showFavoritesGroup", "colorClassNames", "hideEmptyGroups", "headerCountFormat",
	"groupHeaderAlign", "showGroupArrow", "groupArrowAlign", "showFactionIcons", "showRealmName", "grayOtherFaction", "grayOtherRuleset",
	"showMobileAsAFK", "treatMobileAsOffline", "nameDisplayFormat", "enableInGameGroup", "inGameGroupMode",
	"fontFriendName", "fontSizeFriendName", "fontOutlineFriendName", "fontShadowFriendName", "fontColorFriendName",
	"fontFriendInfo", "fontSizeFriendInfo", "fontOutlineFriendInfo", "fontShadowFriendInfo", "fontColorFriendInfo",
	"fontTabText", "fontSizeTabText", "fontOutlineTabText", "fontShadowTabText", "fontRaidName", "fontSizeRaidName",
	"fontOutlineRaidName", "fontShadowRaidName", "fontGroupHeader", "fontSizeGroupHeader", "fontOutlineGroupHeader",
	"fontShadowGroupHeader", "colorGroupCount", "colorGroupArrow", "brokerFont", "brokerFontSize", "brokerFontFlags",
	"brokerUseCustomFontForNonLatin", "quickFilter", "primarySort", "secondarySort", "enableTertiarySort", "tertiarySort",
	"customQuickFilters",
	"quickFilterVisibility", "quickFilterOrder", "nextCustomQuickFilterId", "customSorters", "sorterVisibility",
	"sorterOrder", "nextCustomSorterId", "enableGuildTab", "guildTabFilterMode", "guildTabSortMode",
	"guildTabShowClassIcons", "guildTabUseNicknames", "brokerEnabled", "brokerShowIcon", "brokerShowLabel",
	"brokerShowTotal", "brokerShowGroups", "brokerTooltipMode", "brokerClickAction", "brokerShowHints",
	"enableGlobalSync", "enableGlobalSyncDeletion", "nicknames", "enableBetaFeatures",
}

local function IsProfileArray(value, itemType)
	if type(value) ~= "table" then return false end
	local count = 0
	for key, item in pairs(value) do
		if type(key) ~= "number" or key < 1 or key % 1 ~= 0 or (itemType and type(item) ~= itemType) then return false end
		count = count + 1
	end
	return count == #value
end

local function IsProfileColor(color, indexed)
	if type(color) ~= "table" then return false end
	for index, component in ipairs({ "r", "g", "b" }) do
		local value = color[indexed and index or component]
		if type(value) ~= "number" or value < 0 or value > 1 then return false end
	end
	local alpha = color[indexed and 4 or "a"]
	return alpha == nil or (type(alpha) == "number" and alpha >= 0 and alpha <= 1)
end

local function FillProfileDefaults(profile, template, codec)
	for key, value in pairs(template) do
		local current = profile[key]
		if current == nil then profile[key] = codec:Copy(value)
		elseif type(current) ~= type(value) then return false
		elseif type(value) == "table" and not FillProfileDefaults(current, value, codec) then return false end
	end
	return true
end

local function ValidateProfileGroups(profile)
	for groupId, info in pairs(profile.customGroups) do
		if type(groupId) ~= "string" or groupId == "" or NON_PERSISTED_FRIEND_GROUPS[groupId]
			or type(info) ~= "table" or type(info.name) ~= "string" or not info.name:find("%S")
			or (info.order ~= nil and type(info.order) ~= "number")
			or (info.collapsed ~= nil and type(info.collapsed) ~= "boolean")
			or (info.color ~= nil and not IsProfileColor(info.color)) then return false end
	end
	for uid, assignments in pairs(profile.friendGroups) do
		if type(uid) ~= "string" or not uid:match("^bnet_.+") and not uid:match("^wow_.+")
			or not IsProfileArray(assignments, "string") then return false end
		local clean, seen = {}, {}
		for _, id in ipairs(assignments) do
			if profile.customGroups[id] and not seen[id] then clean[#clean + 1] = id; seen[id] = true end
		end
		profile.friendGroups[uid] = #clean > 0 and clean or nil
	end
	if profile.groupOrder ~= nil then
		if not IsProfileArray(profile.groupOrder, "string") then return false end
		local clean, seen = {}, {}
		for _, id in ipairs(profile.groupOrder) do
			if (profile.customGroups[id] or NON_PERSISTED_FRIEND_GROUPS[id] or id:match("^tag:.+")) and not seen[id] then
				clean[#clean + 1] = id; seen[id] = true
			end
		end
		profile.groupOrder = clean
	end
	for id, state in pairs(profile.groupStates) do
		if type(id) ~= "string" or type(state) ~= "boolean" then return false end
	end
	for _, key in ipairs({ "groupColors", "groupCountColors", "groupArrowColors" }) do
		for id, color in pairs(profile[key]) do
			if type(id) ~= "string" or not IsProfileColor(color) then return false end
		end
	end
	if profile.builtinGroupOverrides ~= nil then
		if type(profile.builtinGroupOverrides) ~= "table" then return false end
		for id, override in pairs(profile.builtinGroupOverrides) do
			if not NON_PERSISTED_FRIEND_GROUPS[id] or type(override) ~= "table"
				or (override.name ~= nil and type(override.name) ~= "string") then return false end
		end
	end
	return true
end

local function ValidateProfileCollections(profile)
	local function stringMap(value, itemType)
		if type(value) ~= "table" then return false end
		for key, item in pairs(value) do if type(key) ~= "string" or type(item) ~= itemType then return false end end
		return true
	end
	for _, key in ipairs({ "nicknames", "guildNicknames" }) do if not stringMap(profile[key], "string") then return false end end
	if not stringMap(profile.friendFormatColors, "table") or not stringMap(profile.friendTimeOffsets, "number") then return false end
	for token, color in pairs(profile.friendFormatColors) do
		if not token:match("^[a-z]+$") or not IsProfileColor(color, false) then return false end
	end
	for _, minutes in pairs(profile.friendTimeOffsets) do
		if minutes < -720 or minutes > 840 or minutes % 1 ~= 0 then return false end
	end
	for _, key in ipairs({ "groupCountColors", "groupArrowColors" }) do
		if not stringMap(profile[key], "table") then return false end
	end
	for _, key in ipairs({ "customQuickFilters", "customSorters", "customFriendTags", "friendCustomTags", "friendBlizzardTags", "friendTagProfiles" }) do
		if not stringMap(profile[key], "table") then return false end
	end
	for _, key in ipairs({ "quickFilterVisibility", "sorterVisibility", "knownFriendUIDs", "quickFilterTags", "modernFriendTabVisibility" }) do
		if not stringMap(profile[key], "boolean") then return false end
	end
	local changelogReadState = profile.changelogReadState
	if type(changelogReadState) ~= "table" or type(changelogReadState.through) ~= "string"
		or not stringMap(changelogReadState.versions, "boolean") then return false end
	for _, key in ipairs({ "quickFilterOrder", "sorterOrder", "modernFriendTabOrder", "guildBrokerColumnOrder" }) do
		if not IsProfileArray(profile[key], "string") then return false end
	end
	for uid, timestamp in pairs(profile.recentlyAddedTimestamps) do
		if type(uid) ~= "string" or type(timestamp) ~= "number" then return false end
	end
	local function filterNode(node, depth)
		if depth > 6 or type(node) ~= "table" or (node.negate ~= nil and type(node.negate) ~= "boolean") then return false end
		if node.type == "condition" then
			return type(node.field) == "string" and type(node.op) == "string"
		elseif node.type ~= "group" or (node.op ~= "AND" and node.op ~= "OR") or not IsProfileArray(node.children, "table") then return false end
		for _, child in ipairs(node.children) do if not filterNode(child, depth + 1) then return false end end
		return true
	end
	for id, filter in pairs(profile.customQuickFilters) do
		if type(filter.name) ~= "string" or not filterNode(filter.ast, 1) then return false end
		filter.id = id
	end
	for id, sorter in pairs(profile.customSorters) do
		if type(sorter.name) ~= "string" or not IsProfileArray(sorter.chain, "table") then return false end
		for _, step in ipairs(sorter.chain) do
			if type(step.field) ~= "string" or (step.direction ~= nil and type(step.direction) ~= "string")
				or (step.empty ~= nil and type(step.empty) ~= "string") then return false end
		end
		sorter.id = id
	end
	for _, shortcut in pairs(profile.raidShortcuts) do
		if type(shortcut) ~= "table" or type(shortcut.modifier) ~= "string" or type(shortcut.button) ~= "string" then return false end
	end
	for key, contact in pairs(profile.contactMemory.contacts) do
		if type(key) ~= "string" or type(contact) ~= "table"
			or (contact.privateNote ~= nil and type(contact.privateNote) ~= "string")
			or (contact.tags ~= nil and type(contact.tags) ~= "table") then return false end
	end
	if profile.noteBackup ~= nil then
		if type(profile.noteBackup) ~= "table" then return false end
		for key, entry in pairs(profile.noteBackup) do
			if type(key) ~= "string" or type(entry) ~= "table" then return false end
			for _, field in ipairs({ "originalNote", "accountName", "battleTag" }) do
				if entry[field] ~= nil and type(entry[field]) ~= "string" then return false end
			end
			if entry.isBNet ~= nil and type(entry.isBNet) ~= "boolean" then return false end
			if entry.timestamp ~= nil and type(entry.timestamp) ~= "number" then return false end
		end
	end
	if profile.GlobalFriends ~= nil then
		if type(profile.GlobalFriends) ~= "table" then return false end
		for faction, friends in pairs(profile.GlobalFriends) do
			if type(faction) ~= "string" or type(friends) ~= "table" then return false end
			for name, entry in pairs(friends) do
				if type(name) ~= "string" or type(entry) ~= "table" then return false end
				for _, field in ipairs({ "notes", "guid" }) do if entry[field] ~= nil and type(entry[field]) ~= "string" then return false end end
				for _, field in ipairs({ "deleted", "restoring" }) do if entry[field] ~= nil and type(entry[field]) ~= "boolean" then return false end end
				for _, field in ipairs({ "lastSeen", "deletedTime" }) do if entry[field] ~= nil and type(entry[field]) ~= "number" then return false end end
			end
		end
	end
	return true
end

local function ValidateProfileGeometry(profile)
	local anchors = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }
	local function size(value)
		return type(value) == "table" and type(value.width) == "number" and type(value.height) == "number"
			and value.width > 0 and value.height > 0 and value.width <= 10000 and value.height <= 10000
	end
	for layout, dimensions in pairs(profile.mainFrameSize) do
		if type(layout) ~= "string" or not size(dimensions) then return false end
	end
	for layout, position in pairs(profile.mainFramePosition) do
		if type(layout) ~= "string" or type(position) ~= "table" then return false end
		for _, key in ipairs({ "point", "relativePoint" }) do
			if position[key] ~= nil and (type(position[key]) ~= "string" or not anchors[position[key]]) then return false end
		end
		for _, key in ipairs({ "x", "y" }) do
			if position[key] ~= nil and type(position[key]) ~= "number" then return false end
		end
	end
	if not size(profile.settingsCenterWindow) or not size(profile.changelogWindowSize) then return false end
	for _, key in ipairs({ "x", "y" }) do
		if profile.changelogWindowSize[key] ~= nil and type(profile.changelogWindowSize[key]) ~= "number" then return false end
	end
	-- FrameSettings migrates old per-layout positions at initialization. Imports
	-- must perform the same migration now, before ApplyPosition reads Shared.
	local positions = profile.mainFramePosition
	local requestedLayout = profile.friendsFrameStyle == "table" and "RetailTable" or profile.friendsFrameStyle == "modern" and "RetailModern" or "Default"
	if not positions.Shared then positions.Shared = positions[requestedLayout] or positions.Default or positions.RetailModern end
	positions.Default, positions.RetailModern, positions.RetailTable = nil, nil, nil
	return true
end

function DB:PrepareImportedProfile(importData)
	local codec = BFL.ProfileCodec
	if not codec or type(importData) ~= "table" or not codec:ValidateData(importData) then return nil, "ERROR_EXPORT_STRUCTURE" end
	local full = importData.exportVersion ~= nil
	if full and importData.exportVersion ~= 3 then return nil, "ERROR_IMPORT_VERSION" end
	if not full and importData.version ~= nil and importData.version ~= 1 and importData.version ~= 2 then return nil, "ERROR_IMPORT_VERSION" end
	if full and importData.version ~= nil and type(importData.version) ~= "string" then return nil, "ERROR_EXPORT_STRUCTURE" end
	if importData.exportFlavor ~= nil and type(importData.exportFlavor) ~= "string" then return nil, "ERROR_EXPORT_STRUCTURE" end
	local currentFlavor = codec:GetCurrentFlavor()
	local restoreFlavorState = full and currentFlavor ~= nil and importData.exportFlavor == currentFlavor
	if restoreFlavorState and importData.globalFriendsMigrated ~= nil and type(importData.globalFriendsMigrated) ~= "boolean" then
		return nil, "ERROR_EXPORT_STRUCTURE"
	end
	if type(importData.customGroups) ~= "table" or type(importData.friendGroups) ~= "table" then return nil, "ERROR_EXPORT_STRUCTURE" end
	for key in pairs(importData) do if type(key) ~= "string" then return nil, "ERROR_EXPORT_STRUCTURE" end end
	local source, staged = full and importData or BetterFriendlistDB, {}
	if type(source) ~= "table" then return nil, "ERROR_DB_NOT_AVAILABLE" end
	-- Exclude local private graphs before validation/copy, just as export does.
	local publicSource = {}
	for key, value in pairs(source) do
		if not codec.LOCAL_KEYS[key] and (restoreFlavorState or not codec.FLAVOR_KEYS[key]) then publicSource[key] = value end
	end
	if not codec:ValidateData(publicSource) then return nil, "ERROR_EXPORT_STRUCTURE" end
	staged = codec:Copy(publicSource)
	staged.exportVersion = nil
	staged.exportFlavor = nil
	staged.taintFreeWhisper = nil
	for key, expected in pairs(defaults) do
		if staged[key] ~= nil and type(staged[key]) ~= type(expected) then return nil, "ERROR_EXPORT_STRUCTURE" end
	end
	if not full then
		if type(staged.groupCountColors) ~= "table" or type(staged.groupArrowColors) ~= "table" then return nil, "ERROR_EXPORT_STRUCTURE" end
		if importData.version == 2 then
			for _, key in ipairs(LEGACY_V2_PROFILE_KEYS) do
				if importData[key] ~= nil and not codec.FLAVOR_KEYS[key] then staged[key] = codec:Copy(importData[key]) end
			end
			-- Presets did not exist in V2; derive the imported legacy format again.
			if importData.nameDisplayFormat ~= nil then staged.nameFormatPreset = nil; staged.nameFormatCustom = nil end
			if importData.theme == nil and importData.enableElvUISkin ~= nil then
				staged.theme = importData.enableElvUISkin == true and "elvui" or "blizzard"
			end
		end
		for _, key in ipairs({ "customGroups", "friendGroups", "groupOrder", "groupStates", "groupColors" }) do
			staged[key] = codec:Copy(importData[key] ~= nil and importData[key] or {})
			if importData[key] ~= nil and type(importData[key]) ~= "table" then return nil, "ERROR_EXPORT_STRUCTURE" end
		end
		if type(staged.groupColors) ~= "table" then return nil, "ERROR_EXPORT_STRUCTURE" end
		for id, info in pairs(staged.customGroups) do
			if type(info) ~= "table" then return nil, "ERROR_EXPORT_STRUCTURE" end
			if info.order == nil then info.order = 2 end
			if info.collapsed == nil then info.collapsed = false end
			if staged.groupColors[id] == nil and info.color ~= nil then staged.groupColors[id] = codec:Copy(info.color) end
			-- Old backups had a single color per group, also used for count/arrows.
			if staged.groupColors[id] then
				staged.groupCountColors[id] = codec:Copy(staged.groupColors[id])
				staged.groupArrowColors[id] = codec:Copy(staged.groupColors[id])
			end
		end
	end
	-- Run supported pre-default migrations on the detached profile only.
	self:ApplyExternalMenuBridgeDefaultMigration(staged)
	self:ApplyBlizzardDiagnosticsMigration(staged)
	if staged.theme == nil and staged.enableElvUISkin ~= nil then staged.theme = staged.enableElvUISkin == true and "elvui" or "blizzard" end
	if staged.showNotesAsName ~= nil or staged.showNicknameAsName ~= nil or staged.showNicknameInName ~= nil then
		for _, key in ipairs({ "showNotesAsName", "showNicknameAsName", "showNicknameInName" }) do
			if staged[key] ~= nil and type(staged[key]) ~= "boolean" then return nil, "ERROR_EXPORT_STRUCTURE" end
		end
		local format = staged.showNicknameAsName and "%nickname%" or (staged.showNotesAsName and "%note%" or "%name%")
		if staged.showNicknameInName and format ~= "%nickname%" then format = format .. " (%nickname%)" end
		staged.nameDisplayFormat, staged.nameFormatPreset = format, nil
		staged.showNotesAsName, staged.showNicknameAsName, staged.showNicknameInName = nil, nil, nil
	end
	if staged.nameFormatPreset == nil and type(staged.nameDisplayFormat) == "string" then
		local old = staged.nameDisplayFormat
		local presets = { ["%name%"] = "default", ["%name% (%character%)"] = "default", ["%battletag%"] = "battletag", ["%nickname%"] = "nickname", ["%character%"] = "character" }
		staged.nameFormatPreset = presets[old:lower()] or "custom"
		staged.nameFormatCustom = presets[old:lower()] and old or (old .. " (%character%)")
	end
	local removedPresets = { name_nickname = "%name% (%nickname%)", name_note = "%name% (%note%)", name_battletag = "%name% (%battletag%)" }
	if removedPresets[staged.nameFormatPreset] then staged.nameFormatCustom = removedPresets[staged.nameFormatPreset]; staged.nameFormatPreset = "custom" end
	if staged.nameFormatPreset == "name_character" then staged.nameFormatPreset = "default" end
	if not staged.fontFlagsMigratedToPerFont then
		if staged.fontUseSlugRendering ~= nil and type(staged.fontUseSlugRendering) ~= "boolean" then return nil, "ERROR_EXPORT_STRUCTURE" end
		for _, key in ipairs({ "fontOutlineFriendName", "fontOutlineFriendInfo", "fontOutlineTabText", "fontOutlineRaidName", "fontOutlineGroupHeader", "brokerFontFlags" }) do
			local flags = staged[key] or ""
			if type(flags) ~= "string" then return nil, "ERROR_EXPORT_STRUCTURE" end
			if staged.fontUseSlugRendering ~= false then
				if BFL.FontManager and BFL.FontManager.AddFontFlag then flags = BFL.FontManager:AddFontFlag(flags, "SLUG")
				elseif not flags:find("SLUG", 1, true) then flags = flags ~= "" and (flags .. ",SLUG") or "SLUG" end
			elseif BFL.FontManager and BFL.FontManager.RemoveFontFlag then flags = BFL.FontManager:RemoveFontFlag(flags, "SLUG")
			else flags = flags:gsub("SLUG,?", ""):gsub(",$", "") end
			staged[key] = flags
		end
		staged.fontUseSlugRendering, staged.fontFlagsMigratedToPerFont = nil, true
	end
	if staged.primarySort == "activity" then staged.primarySort = "status" end
	if staged.secondarySort == "activity" then staged.secondarySort = "name" end
	staged.friendActivity = nil
	if staged.brokerClickAction == "appear_offline" then staged.brokerClickAction = "toggle" end
	if staged.raidToolsSortMode == "meter" then staged.raidToolsSortMode = "tmrh"; staged.raidToolsBalanceDps = true end
	if staged.raidToolsGroupOffset ~= nil then
		local offset = staged.raidToolsGroupOffset
		if type(offset) ~= "number" or offset < 0 or offset > 8 or offset % 1 ~= 0 then return nil, "ERROR_EXPORT_STRUCTURE" end
		staged.raidToolsPreserveGroups = {}
		for index = 1, offset do staged.raidToolsPreserveGroups[index] = true end
		staged.raidToolsGroupOffset = nil
	end
	if restoreFlavorState and staged.GlobalFriends == nil then
		staged.GlobalFriends = { Alliance = {}, Horde = {} }
		staged.globalFriendsMigrated = true
	elseif restoreFlavorState and type(staged.GlobalFriends) == "table" and not staged.globalFriendsMigrated then
		-- Older full backups used [faction][realm - character][friend]. Flatten
		-- those records before live sync can mistake a storage key for a friend.
		local flattened = {}
		for faction, records in pairs(staged.GlobalFriends) do
			if type(faction) ~= "string" or type(records) ~= "table" then return nil, "ERROR_EXPORT_STRUCTURE" end
			flattened[faction] = {}
			for key, record in pairs(records) do
				if type(key) ~= "string" or type(record) ~= "table" then return nil, "ERROR_EXPORT_STRUCTURE" end
				local nested = false
				for _, child in pairs(record) do if type(child) == "table" then nested = true; break end end
				if nested then
					local realm = key:match("^(.+) %- .+$") or key
					for name, data in pairs(record) do
						if type(name) ~= "string" or type(data) ~= "table" then return nil, "ERROR_EXPORT_STRUCTURE" end
						local uid = name:find("-", 1, true) and name or (name .. "-" .. realm)
						flattened[faction][uid] = codec:Copy(data)
					end
				else flattened[faction][key] = record end
			end
		end
		staged.GlobalFriends, staged.globalFriendsMigrated = flattened, true
	end
	if not FillProfileDefaults(staged, defaults, codec) then return nil, "ERROR_EXPORT_STRUCTURE" end
	if not ValidateProfileGroups(staged) or not ValidateProfileCollections(staged) or not ValidateProfileGeometry(staged) then
		return nil, "ERROR_EXPORT_STRUCTURE"
	end
	for _, field in ipairs({ "notes", "backups", "originals" }) do
		for key, value in pairs(staged.titleFriendNotes[field]) do
			if type(key) ~= "string" or type(value) ~= "string" then return nil, "ERROR_EXPORT_STRUCTURE" end
		end
	end
	for _, key in ipairs({ "colorGroupCount", "colorGroupArrow" }) do
		if staged[key] ~= nil and not IsProfileColor(staged[key]) then return nil, "ERROR_EXPORT_STRUCTURE" end
	end
	-- Guild Broker and both settings UIs store RGB arrays, unlike named group colors.
	for _, key in ipairs({ "guildBrokerNicknameColor", "guildBrokerRankColor", "guildBrokerZoneColor", "guildBrokerNoteColor", "guildBrokerOfficerNoteColor" }) do
		if staged[key] ~= nil and not IsProfileColor(staged[key], true) then return nil, "ERROR_EXPORT_STRUCTURE" end
	end
	if staged.defaultFrameWidth < 380 then staged.defaultFrameWidth = 380 end
	if staged.windowScale <= 0 or staged.windowScale > 5 or staged.defaultFrameWidth > 10000 or staged.defaultFrameHeight <= 0
		or staged.defaultFrameHeight > 10000 then return nil, "ERROR_EXPORT_STRUCTURE" end
	for key in pairs(codec.LOCAL_KEYS) do staged[key] = BetterFriendlistDB[key] end
	if not restoreFlavorState then
		-- Keep the current graph and its migration/options together. This also
		-- protects imports from older backups whose source flavor is unknown.
		for key in pairs(codec.FLAVOR_KEYS) do staged[key] = BetterFriendlistDB[key] end
	elseif full then
		-- Merge note recovery data from matching-flavor backups. Import must
		-- never remove a note whose marker is still held by Battle.net.
		local live = BetterFriendlistDB.titleFriendNotes
		if live then
			for _, field in ipairs({ "notes", "backups", "originals" }) do
				local imported = staged.titleFriendNotes[field]
				for key, value in pairs(live[field]) do imported[key] = value end
			end
			staged.titleFriendNotes.enabled = live.enabled
			staged.titleFriendNotes.returning = live.returning
			staged.titleFriendNotes.active = codec:Copy(live.active)
		end
	end
	-- Keep the imported addon version until a future version migration can see it.
	staged.version = full and importData.version or BetterFriendlistDB.version
	return staged
end

-- ========================================
-- Name/Info Format Preset System (Phase 22)
-- ========================================
local NAME_PRESET_FORMATS = {
	["default"] = "%name% (%character%)",
	["battletag"] = "%battletag% (%character%)",
	["battletag_only"] = "%battletag%",
	["nickname"] = "%nickname% (%character%)",
	["character"] = "%character%",
	["name_only"] = "%name%",
}

local INFO_PRESET_FORMATS = {
	-- "default" is handled specially (hardcoded level/zone logic in FriendsList)
	["zone"] = "%zone%",
	["level"] = "%level%",
	["class_zone"] = "%class%, %zone%",
	["level_class_zone"] = "%level% %class%, %zone%",
	["game"] = "%game%",
	-- "disabled" = no info line
	-- "custom" = user-defined
}

local VALID_THEMES = {
	blizzard = true,
	dark = true,
	custom = true,
	elvui = true,
	ellesmereui = true,
	atrocity = true,
	msuf = true,
}

local THEME_SETTINGS_INDEPENDENT_DEFAULTS_VERSION = 1
local EXTERNAL_MENU_BRIDGE_DEFAULT_MIGRATION_VERSION = 1
local BLIZZARD_DIAGNOSTICS_MIGRATION_VERSION = 1

function DB:ApplyBlizzardDiagnosticsMigration(database)
	database = database or BetterFriendlistDB
	if type(database) ~= "table" then return false end
	if (tonumber(database.blizzardDiagnosticsMigrationVersion) or 0) >= BLIZZARD_DIAGNOSTICS_MIGRATION_VERSION then
		return false
	end
	-- 3.1.4 moves native-list access to Diagnostics and requires a fresh opt-in.
	-- Run before defaults on login and old imports, preserving later user choices.
	database.showBlizzardOption = false
	database.blizzardDiagnosticsMigrationVersion = BLIZZARD_DIAGNOSTICS_MIGRATION_VERSION
	return true
end

function DB:ApplyExternalMenuBridgeDefaultMigration(database)
	database = database or BetterFriendlistDB
	if type(database) ~= "table" then
		return false
	end

	local migrationVersion = tonumber(database.externalMenuBridgeDefaultMigrationVersion) or 0
	if migrationVersion >= EXTERNAL_MENU_BRIDGE_DEFAULT_MIGRATION_VERSION then
		return false
	end

	-- v2.9.1 deliberately enables the stable bridge once for every existing
	-- profile, including profiles that explicitly disabled its former beta
	-- setting. The version marker ensures a later user opt-out is preserved.
	database.externalMenuBridgeEnabled = true
	database.externalMenuBridgeDefaultMigrationVersion = EXTERNAL_MENU_BRIDGE_DEFAULT_MIGRATION_VERSION
	return true
end

local function GetColorComponent(color, namedKey, indexedKey)
	if type(color) ~= "table" then
		return nil
	end
	return tonumber(color[namedKey] ~= nil and color[namedKey] or color[indexedKey])
end

local function ColorsEqual(left, right)
	local leftR = GetColorComponent(left, "r", 1)
	local leftG = GetColorComponent(left, "g", 2)
	local leftB = GetColorComponent(left, "b", 3)
	local rightR = GetColorComponent(right, "r", 1)
	local rightG = GetColorComponent(right, "g", 2)
	local rightB = GetColorComponent(right, "b", 3)

	return leftR ~= nil
		and leftG ~= nil
		and leftB ~= nil
		and rightR ~= nil
		and rightG ~= nil
		and rightB ~= nil
		and math.abs(leftR - rightR) < 0.0001
		and math.abs(leftG - rightG) < 0.0001
		and math.abs(leftB - rightB) < 0.0001
end

-- Resolve the name format preset to a format string
function DB:GetNameFormatString()
	local preset = self:Get("nameFormatPreset", "default")
	if preset == "custom" then
		return self:Get("nameFormatCustom", "%name%")
	end
	return NAME_PRESET_FORMATS[preset] or "%name%"
end

-- Resolve the info format preset to a format string (or nil for "default"/"disabled")
-- Returns: formatString, isDisabled, isDefault
function DB:GetInfoFormatString()
	local preset = self:Get("infoFormatPreset", "default")
	if preset == "disabled" then
		return nil, true, false
	end
	if preset == "default" then
		return nil, false, true
	end
	if preset == "custom" then
		return self:Get("infoFormatCustom", "%level%, %zone%"), false, false
	end
	return INFO_PRESET_FORMATS[preset] or nil, false, (INFO_PRESET_FORMATS[preset] == nil)
end

-- Check if info line is disabled
function DB:IsInfoDisabled()
	return self:Get("infoFormatPreset", "default") == "disabled"
end

function DB:NormalizeThemeSetting()
	if not BetterFriendlistDB then
		return
	end

	if BetterFriendlistDB.theme == nil or (BetterFriendlistDB.theme == "blizzard" and BetterFriendlistDB.enableElvUISkin == true) then
		BetterFriendlistDB.theme = BetterFriendlistDB.enableElvUISkin == true and "elvui" or "blizzard"
	end

	local ThemeManager = BFL:GetModule("ThemeManager")
	local validTheme = ThemeManager and ThemeManager.IsValidTheme
		and ThemeManager:IsValidTheme(BetterFriendlistDB.theme)
		or VALID_THEMES[BetterFriendlistDB.theme] == true
	if not validTheme then
		BetterFriendlistDB.theme = "blizzard"
	end

	-- Dark and Custom themes are standard features now.
	-- Keep stored selections intact regardless of enableBetaFeatures.
	-- Legacy ElvUI preference migration is handled above.
	-- Do not normalize non-ElvUI themes based on Beta Features.
	-- Runtime fallback still handles unavailable addon-backed themes.
	-- Per-theme palette data is normalized separately below.
	if BetterFriendlistDB.theme == "elvui" then
		BetterFriendlistDB.enableElvUISkin = true
	elseif
		BetterFriendlistDB.theme == "dark"
		or BetterFriendlistDB.theme == "custom"
		or BetterFriendlistDB.theme == "ellesmereui"
		or BetterFriendlistDB.theme == "atrocity"
		or BetterFriendlistDB.theme == "msuf"
	then
		BetterFriendlistDB.enableElvUISkin = false
	elseif BetterFriendlistDB.enableElvUISkin == nil then
		BetterFriendlistDB.enableElvUISkin = false
	end
end

function DB:NormalizeThemeSettings()
	local Palette = BFL:GetModule("ThemePalette")
	if Palette and Palette.NormalizeSavedSettings then
		Palette:NormalizeSavedSettings(BetterFriendlistDB)
		return
	end

	if type(BetterFriendlistDB.darkThemeSettings) ~= "table" then
		BetterFriendlistDB.darkThemeSettings = {}
	end
	if type(BetterFriendlistDB.customThemeSettings) ~= "table" then
		BetterFriendlistDB.customThemeSettings = {}
	end
	BetterFriendlistDB.blizzardThemeSettings = nil
	if type(BetterFriendlistDB.customTheme) ~= "table" then
		BetterFriendlistDB.customTheme = {}
	end
	if type(BetterFriendlistDB.brokerSeparatorColor) ~= "table" then
		BetterFriendlistDB.brokerSeparatorColor = self:InternalDeepCopy(defaults.brokerSeparatorColor)
	end
	if type(BetterFriendlistDB.brokerTooltipThemeSettings) ~= "table" then
		BetterFriendlistDB.brokerTooltipThemeSettings = self:InternalDeepCopy(defaults.brokerTooltipThemeSettings)
	else
		for _, theme in ipairs({ "blizzard", "dark", "custom", "elvui", "ellesmereui" }) do
			if type(BetterFriendlistDB.brokerTooltipThemeSettings[theme]) ~= "table" then
				BetterFriendlistDB.brokerTooltipThemeSettings[theme] = {}
			end
		end
		for theme in pairs(BetterFriendlistDB.brokerTooltipThemeSettings) do
			if
				theme ~= "blizzard"
				and theme ~= "dark"
				and theme ~= "custom"
				and theme ~= "elvui"
				and theme ~= "ellesmereui"
			then
				BetterFriendlistDB.brokerTooltipThemeSettings[theme] = nil
			end
		end
	end
end

function DB:ShouldPushNicknameToCustomNames(lib, libKey)
	if not lib or not libKey or type(lib.Get) ~= "function" then
		return false
	end

	if lib.Get(libKey) ~= libKey then
		return false
	end

	-- Some CustomNames versions fail to read BattleTags containing digits in
	-- the account-name portion, although Set accepts them. Its BNet lookup
	-- still reports the stored entry, so do not rewrite it on every login.
	if libKey:match("#") and type(lib.IsInBnetDatabase) == "function" and lib.IsInBnetDatabase(libKey) then
		return false
	end

	return true
end

function DB:Initialize()
	-- Initialize Settings Version Counter (Optimization)
	if not BFL.SettingsVersion then
		BFL.SettingsVersion = 1
	end

	-- Initialize Nickname Cache Version (Phase 6 Optimization)
	if not BFL.NicknameCacheVersion then
		BFL.NicknameCacheVersion = 1
	end

	-- Initialize SavedVariables
	if not BetterFriendlistDB then
		BetterFriendlistDB = {}
	end

	BetterFriendlistDB.taintFreeWhisper = nil
	self:ApplyExternalMenuBridgeDefaultMigration(BetterFriendlistDB)
	self:ApplyBlizzardDiagnosticsMigration(BetterFriendlistDB)

	-- The short-lived Appear Offline Broker action moved into the existing
	-- Battle.net status dropdown. Keep old profiles from retaining a dead click action.
	if BetterFriendlistDB.brokerClickAction == "appear_offline" then
		BetterFriendlistDB.brokerClickAction = "toggle"
	end

	self:NormalizeThemeSetting()

	-- MIGRATION: Move the temporary global Slug toggle into per-font flag settings.
	-- Also enables Slug by default for existing profiles while preserving any outline flags.
	if not BetterFriendlistDB.fontFlagsMigratedToPerFont then
		local fontFlagKeys = {
			"fontOutlineFriendName",
			"fontOutlineFriendInfo",
			"fontOutlineTabText",
			"fontOutlineRaidName",
			"fontOutlineGroupHeader",
			"brokerFontFlags",
		}
		local useSlug = BetterFriendlistDB.fontUseSlugRendering
		if useSlug == nil then
			useSlug = true
		end

		for _, key in ipairs(fontFlagKeys) do
			local flags = BetterFriendlistDB[key]
			if useSlug then
				flags = BFL.FontManager and BFL.FontManager.AddFontFlag and BFL.FontManager:AddFontFlag(flags, "SLUG")
					or "SLUG"
			elseif BFL.FontManager and BFL.FontManager.RemoveFontFlag then
				flags = BFL.FontManager:RemoveFontFlag(flags, "SLUG")
			end
			if flags ~= nil then
				BetterFriendlistDB[key] = flags
			end
		end

		BetterFriendlistDB.fontUseSlugRendering = nil
		BetterFriendlistDB.fontFlagsMigratedToPerFont = true
	end

	-- MIGRATION (BEFORE defaults): Migrate nameDisplayFormat to preset system
	-- Runs whenever nameFormatPreset is missing but old nameDisplayFormat exists.
	-- NOT a one-time flag - if the user somehow loses nameFormatPreset, it re-derives from the old value.
	if not BetterFriendlistDB.nameFormatPreset and BetterFriendlistDB.nameDisplayFormat then
		local oldFormat = BetterFriendlistDB.nameDisplayFormat
		local oldLower = oldFormat:lower()

		-- Map known format strings to presets (case-insensitive)
		local presetMap = {
			["%name%"] = "default",
			["%battletag%"] = "battletag",
			["%nickname%"] = "nickname",
			["%name% (%character%)"] = "default",
			["%character%"] = "character",
		}

		local matchedPreset = presetMap[oldLower]
		if matchedPreset then
			BetterFriendlistDB.nameFormatPreset = matchedPreset
			BetterFriendlistDB.nameFormatCustom = oldFormat
		else
			-- Non-standard format -> Custom preset preserving user's input
			-- Append " (%character%)" because pre-2.3.6 the character name was always appended automatically
			BetterFriendlistDB.nameFormatPreset = "custom"
			BetterFriendlistDB.nameFormatCustom = oldFormat .. " (%character%)"
		end
	end

	-- MIGRATION: Fix removed preset keys from earlier versions -> map to "custom" or "default"
	local currentPreset = BetterFriendlistDB.nameFormatPreset
	if currentPreset == "name_nickname" then
		BetterFriendlistDB.nameFormatPreset = "custom"
		BetterFriendlistDB.nameFormatCustom = "%name% (%nickname%)"
	elseif currentPreset == "name_note" then
		BetterFriendlistDB.nameFormatPreset = "custom"
		BetterFriendlistDB.nameFormatCustom = "%name% (%note%)"
	elseif currentPreset == "name_battletag" then
		BetterFriendlistDB.nameFormatPreset = "custom"
		BetterFriendlistDB.nameFormatCustom = "%name% (%battletag%)"
	elseif currentPreset == "name_character" then
		BetterFriendlistDB.nameFormatPreset = "default"
	end

	-- MIGRATION: Custom theme controls are independent, but inspired by Dark.
	-- If a pre-release build copied Dark accent 1:1, replace only that copied accent.
	local themeDefaultMigrationVersion = BetterFriendlistDB.themeSettingsIndependentDefaultsVersion or 0
	local darkSettings = type(BetterFriendlistDB.darkThemeSettings) == "table" and BetterFriendlistDB.darkThemeSettings or nil
	local Palette = BFL:GetModule("ThemePalette") or ThemePalette
	local inspiredCustom = Palette
		and Palette.GetCustomSettingsInspiredByDark
		and Palette:GetCustomSettingsInspiredByDark(darkSettings)

	if darkSettings and inspiredCustom then
		if BetterFriendlistDB.customThemeSettings == nil then
			BetterFriendlistDB.customThemeSettings = self:InternalDeepCopy(inspiredCustom)
		elseif
			themeDefaultMigrationVersion < THEME_SETTINGS_INDEPENDENT_DEFAULTS_VERSION
			and ColorsEqual(BetterFriendlistDB.customThemeSettings.accentColor, darkSettings.accentColor)
		then
			BetterFriendlistDB.customThemeSettings.accentColor = self:InternalDeepCopy(inspiredCustom.accentColor)
		end
	end
	BetterFriendlistDB.blizzardThemeSettings = nil
	if themeDefaultMigrationVersion < THEME_SETTINGS_INDEPENDENT_DEFAULTS_VERSION then
		BetterFriendlistDB.themeSettingsIndependentDefaultsVersion = THEME_SETTINGS_INDEPENDENT_DEFAULTS_VERSION
	end

	-- Apply defaults
	for key, value in pairs(defaults) do
		if BetterFriendlistDB[key] == nil then
			if type(value) == "table" then
				BetterFriendlistDB[key] = self:InternalDeepCopy(value)
			else
				BetterFriendlistDB[key] = value
			end
		end
	end
	self:NormalizeThemeSettings()
	self:NormalizeThemeSetting()

	-- MIGRATION: Merge defaults for raidShortcuts (Fix for missing keys in existing DB)
	if BetterFriendlistDB.raidShortcuts then
		for key, val in pairs(defaults.raidShortcuts) do
			if not BetterFriendlistDB.raidShortcuts[key] then
				BetterFriendlistDB.raidShortcuts[key] = self:InternalDeepCopy(val)
			end
		end
	end

	-- MIGRATION: Fix Color Tables initialized as empty tables (Bug fix Phase 20)
	-- Check if color settings are empty tables and reset to defaults
	local colorKeys = { "fontColorFriendName", "fontColorFriendInfo" }
	for _, key in ipairs(colorKeys) do
		local dbVal = BetterFriendlistDB[key]
		if type(dbVal) == "table" and (dbVal.r == nil or dbVal.g == nil or dbVal.b == nil) then
			-- Reset to default if any color component is missing
			if defaults[key] then
				BetterFriendlistDB[key] = self:InternalDeepCopy(defaults[key])
				-- BFL:DebugPrint("Database: Fixed corrupted color table for " .. key)
			end
		end
	end

	-- MIGRATION: Fix Aliased Color Tables (Phase 21)
	-- Ensure color tables are not the same table reference (fixes inheritance bug)
	if
		BetterFriendlistDB.groupCountColors
		and BetterFriendlistDB.groupArrowColors
		and BetterFriendlistDB.groupCountColors == BetterFriendlistDB.groupArrowColors
	then
		BetterFriendlistDB.groupArrowColors = self:InternalDeepCopy(BetterFriendlistDB.groupCountColors)
	end

	-- MIGRATION: Name Display Format (Phase 15 -> Phase 22 Preset System)
	-- Step 1: Convert ancient boolean flags to nameDisplayFormat string (legacy path)
	if
		BetterFriendlistDB.showNotesAsName ~= nil
		or BetterFriendlistDB.showNicknameAsName ~= nil
		or BetterFriendlistDB.showNicknameInName ~= nil
	then
		local showNotes = BetterFriendlistDB.showNotesAsName
		local showNick = BetterFriendlistDB.showNicknameAsName
		local showNickInName = BetterFriendlistDB.showNicknameInName

		local format = "%name%"

		if showNick then
			format = "%nickname%"
		elseif showNotes then
			format = "%note%"
		end

		if showNickInName then
			if format ~= "%nickname%" then
				format = format .. " (%nickname%)"
			end
		end

		BetterFriendlistDB.nameDisplayFormat = format

		-- Remove old keys
		BetterFriendlistDB.showNotesAsName = nil
		BetterFriendlistDB.showNicknameAsName = nil
		BetterFriendlistDB.showNicknameInName = nil
	end

	-- Step 2: nameDisplayFormat migration moved to pre-defaults block above

	-- Migration: Ensure defaultFrameWidth meets new minimum (380px)
	if BetterFriendlistDB.defaultFrameWidth and BetterFriendlistDB.defaultFrameWidth < 380 then
		BetterFriendlistDB.defaultFrameWidth = 380
	end

	-- Migration: Remove deprecated "activity" sort mode (ActivityTracker removed)
	if BetterFriendlistDB.primarySort == "activity" then
		BetterFriendlistDB.primarySort = "status"
	end
	if BetterFriendlistDB.secondarySort == "activity" then
		BetterFriendlistDB.secondarySort = "name"
	end
	-- Clean up orphaned friendActivity data
	BetterFriendlistDB.friendActivity = nil

	-- Migration: raidToolsSortMode "meter" -> raidToolsBalanceDps
	if BetterFriendlistDB.raidToolsSortMode == "meter" then
		BetterFriendlistDB.raidToolsSortMode = "tmrh"
		BetterFriendlistDB.raidToolsBalanceDps = true
	end

	-- Migration: raidToolsGroupOffset (number) -> raidToolsPreserveGroups (table)
	if BetterFriendlistDB.raidToolsGroupOffset ~= nil then
		local offset = BetterFriendlistDB.raidToolsGroupOffset
		local preserved = {}
		for i = 1, offset do
			preserved[i] = true
		end
		BetterFriendlistDB.raidToolsPreserveGroups = preserved
		BetterFriendlistDB.raidToolsGroupOffset = nil
	end

	-- Version migration if needed
	if BetterFriendlistDB.version ~= BFL.VERSION then
		self:MigrateData(BetterFriendlistDB.version, BFL.VERSION)
		BetterFriendlistDB.version = BFL.VERSION
	end

	-- Initialize CustomNames Sync if available
	CustomNamesLib = LibStub and LibStub("CustomNames", true)
	local lib = CustomNamesLib

	if lib then
		-- BFL:DebugPrint("Database: CustomNames Library DETECTED and Sync enabled.")

		-- Push existing BFL nicknames to Library (One-way sync on load)
		if BetterFriendlistDB.nicknames then
			for uid, nickname in pairs(BetterFriendlistDB.nicknames) do
				local libKey = self:GetLibKey(uid)
				-- Only push if we have a valid lib key (not a raw bnet_ID that failed to resolve)
				if libKey and nickname and not libKey:match("^bnet_") then
					-- Only push if Lib doesn't have a custom name yet (returns original name)
					if self:ShouldPushNicknameToCustomNames(lib, libKey) then
						lib.Set(libKey, nickname)
						-- BFL:DebugPrint("Database: Synced " .. libKey .. " to CustomNames Lib")
					end
				end
			end
		end

		-- Push existing guild nicknames to Library (One-way sync on load)
		if BetterFriendlistDB.guildNicknames then
			for fullName, nickname in pairs(BetterFriendlistDB.guildNicknames) do
				if fullName and nickname then
					local libName = lib.Get(fullName)
					if libName == fullName then
						lib.Set(fullName, nickname)
					end
				end
			end
		end

		-- Register callbacks to keep internal DB in sync
		lib.RegisterCallback(self, "Name_Added", function(_, name, customName)
			self:SetNicknameInternal(name, customName)
		end)
		lib.RegisterCallback(self, "Name_Update", function(_, name, customName)
			self:SetNicknameInternal(name, customName)
		end)
		lib.RegisterCallback(self, "Name_Removed", function(_, name)
			self:SetNicknameInternal(name, nil)
		end)

		-- BattleTag writes can succeed without an Add/Update callback when no characters are linked.
		if type(hooksecurefunc) == "function" and self.customNamesHooked ~= lib then
			hooksecurefunc(lib, "Set", function(name, nickname)
				if CustomNamesLib ~= lib or (BFL.IsSecret and (BFL:IsSecret(name) or BFL:IsSecret(nickname))) then
					return
				end
				-- BattleTag removals already emit Name_Removed, even without linked characters.
				if type(name) ~= "string" or not name:match("^[^#%s]+#%d+$") or type(nickname) ~= "string" or nickname == "" then
					return
				end
				local ok, stored = pcall(lib.Get, name)
				if ok and not (BFL.IsSecret and BFL:IsSecret(stored)) and stored == nickname and stored ~= name then
					self:SetNicknameInternal(name, stored)
				end
			end)
			self.customNamesHooked = lib
		end
	else
		-- BFL:DebugPrint("Database: CustomNames Library NOT detected.")
	end
end

function DB:GetLibKey(friendUID)
	if (BFL.IsSecret and BFL:IsSecret(friendUID)) or type(friendUID) ~= "string" or friendUID == "" then return end
	local tag = friendUID:match("^bnet_(.*)$")
	if tag then
		-- Numeric account IDs belong to the current session and can be reassigned.
		return tag:match("^[^#%s]+#%d+$")
	end
	return (friendUID:gsub("^wow_", ""))
end

-- Internal setter for DB only (used by Sync and SetNickname)
function DB:SetNicknameInternalDB(key, nickname)
	if not key then
		return
	end
	if not BetterFriendlistDB.nicknames then
		BetterFriendlistDB.nicknames = {}
	end

	if nickname and nickname ~= "" then
		BetterFriendlistDB.nicknames[key] = nickname
	else
		BetterFriendlistDB.nicknames[key] = nil
	end

	-- Invalidate Nickname Cache on change (Phase 6)
	if BFL.NicknameCacheVersion then
		BFL.NicknameCacheVersion = BFL.NicknameCacheVersion + 1
	end
end

-- Callback handler for CustomNames Sync
function DB:SetNicknameInternal(name, nickname)
	if (BFL.IsSecret and (BFL:IsSecret(name) or BFL:IsSecret(nickname))) or type(name) ~= "string" or name == "" then
		return
	end
	-- BFL:DebugPrint("DB:SetNicknameInternal (Sync) for " .. tostring(name) .. " to " .. tostring(nickname))

	-- Convert Lib Name back to DB Key
	local dbKey = name
	if not name:match("#") then
		-- It's a WoW Name (Name-Realm) -> Prepend "wow_" for BFL DB
		dbKey = "wow_" .. name
	else
		-- It's a BattleTag -> Use as is (matches our BNet storage strategy)
		dbKey = name
		if BetterFriendlistDB.nicknames then BetterFriendlistDB.nicknames["bnet_" .. name] = nil end
	end

	self:SetNicknameInternalDB(dbKey, nickname)

	-- Also update guild nicknames if this is a WoW character name (Name-Realm)
	if not name:match("#") and name:match("%-") then
		if not BetterFriendlistDB.guildNicknames then
			BetterFriendlistDB.guildNicknames = {}
		end
		if nickname and nickname ~= "" then
			BetterFriendlistDB.guildNicknames[name] = nickname
		else
			BetterFriendlistDB.guildNicknames[name] = nil
		end
	end

	if BFL.ScheduleFriendsListRefresh then
		BFL:ScheduleFriendsListRefresh("customnames")
	elseif BFL.ForceRefreshFriendsList then
		BFL:ForceRefreshFriendsList()
	end
	local broker = BFL:GetModule("Broker")
	if broker and broker.ScheduleObservedTooltipRefresh then
		broker:ScheduleObservedTooltipRefresh()
	end
end

function DB:MigrateData(oldVersion, newVersion)
	-- Future: Add data migration logic here
	-- print("Migrating data from", oldVersion or "unknown", "to", newVersion)
end

-- Get a value from the database
function DB:ResetFontColors()
	-- Reset font colors to Blizzard defaults
	if defaults.fontColorFriendName then
		BetterFriendlistDB.fontColorFriendName = self:InternalDeepCopy(defaults.fontColorFriendName)
	end
	if defaults.fontColorFriendInfo then
		BetterFriendlistDB.fontColorFriendInfo = self:InternalDeepCopy(defaults.fontColorFriendInfo)
	end

	-- Force full display refresh
	if BFL and BFL.ForceRefreshFriendsList then
		BFL:ForceRefreshFriendsList()
	end

	BFL:DebugPrint("Database: Font colors reset to Blizzard defaults.")
end

function DB:Get(key, default)
	-- If no key provided, return entire database
	if key == nil then
		return BetterFriendlistDB
	end

	if type(BetterFriendlistDB) ~= "table" then
		return default
	end

	if BetterFriendlistDB[key] ~= nil then
		return BetterFriendlistDB[key]
	end
	return default
end

-- Comparisons only need immutable defaults for choosing a second value.
function DB:GetScalarDefault(key)
	local value = defaults[key]
	if type(value) == "string" or type(value) == "number" or type(value) == "boolean" then return value end
end

-- Set a value in the database
function DB:Set(key, value)
	-- Optimization: Increment version counter to invalidate render caches
	if BFL.SettingsVersion then
		BFL.SettingsVersion = BFL.SettingsVersion + 1
	end
	BetterFriendlistDB[key] = value

	-- PERFY FIX: Immediately update FriendsList settings cache to prevent stale data
	-- This ensures UI responds instantly to setting changes without delay/flicker
	local FriendsList = BFL and BFL:GetModule("FriendsList")
	if FriendsList and FriendsList.InvalidateSettingsCache then
		FriendsList:InvalidateSettingsCache()
	end

	if key == "friendListClickWhisperEnabled" or key == "friendListClickWhisperMode" or key == "whoDoubleClickAction" then
		local friendMenu = BFL:GetModule("NativeFriendMenu")
		if friendMenu then friendMenu:RefreshClickRouting() end
	end

	-- NoteSync: Re-sync all friend notes when group order changes
	if key == "groupOrder" then
		local NoteSync = BFL:GetModule("NoteSync")
		if NoteSync then
			NoteSync:OnGroupOrderChanged()
		end
	end

	if key == "groupOrder" or key == "highestGroupOnly" or key == "enableRulesetGroups" then
		local broker = BFL:GetModule("Broker")
		if broker and broker.ScheduleObservedTooltipRefresh then broker:ScheduleObservedTooltipRefresh() end
	end

	-- Keep every active Preview surface in sync with Settings Center and legacy
	-- controls. PreviewMode coalesces a whole change burst into one bounded
	-- refresh, so sliders and color pickers cannot create refresh storms.
	local review = BFL and BFL:GetModule("LegacySettingsReview")
	if review then
		review:QueueSample()
	end
	local PreviewMode = BFL and BFL:GetModule("PreviewMode")
	if PreviewMode and PreviewMode.OnSettingChanged then
		PreviewMode:OnSettingChanged(key)
	end
end

function DB:GetLastInvitedAccount(friendUID)
	if not friendUID then
		return nil
	end

	local map = BetterFriendlistDB.lastInvitedAccounts
	if not map then
		return nil
	end

	return map[friendUID]
end

function DB:SetLastInvitedAccount(friendUID, gameAccountID)
	if not friendUID or not gameAccountID then
		return
	end

	if not BetterFriendlistDB.lastInvitedAccounts then
		BetterFriendlistDB.lastInvitedAccounts = {}
	end

	BetterFriendlistDB.lastInvitedAccounts[friendUID] = gameAccountID
end

-- Preferred Game Account: user-selected account override for multi-account BNet friends
function DB:GetPreferredGameAccount(friendUID)
	if not friendUID then
		return nil
	end
	local map = BetterFriendlistDB.preferredGameAccounts
	if not map then
		return nil
	end
	return map[friendUID]
end

function DB:SetPreferredGameAccount(friendUID, gameAccountID)
	if not friendUID then
		return
	end
	if not BetterFriendlistDB.preferredGameAccounts then
		BetterFriendlistDB.preferredGameAccounts = {}
	end
	BetterFriendlistDB.preferredGameAccounts[friendUID] = gameAccountID
	-- Bump settings version so display refreshes
	if BFL.SettingsVersion then
		BFL.SettingsVersion = BFL.SettingsVersion + 1
	end
end

function DB:ClearPreferredGameAccount(friendUID)
	if not friendUID then
		return
	end
	local map = BetterFriendlistDB.preferredGameAccounts
	if not map then
		return
	end
	map[friendUID] = nil
	if BFL.SettingsVersion then
		BFL.SettingsVersion = BFL.SettingsVersion + 1
	end
end

-- Get group state (collapsed/expanded)
function DB:GetGroupState(groupId)
	return BetterFriendlistDB.groupStates[groupId]
end

-- Set group state
function DB:SetGroupState(groupId, collapsed)
	BetterFriendlistDB.groupStates[groupId] = collapsed
end

-- Get custom groups
function DB:GetCustomGroups()
	return BetterFriendlistDB.customGroups
end

-- Get custom group info
function DB:GetCustomGroup(groupId)
	return BetterFriendlistDB.customGroups[groupId]
end

-- Save custom group
function DB:SaveCustomGroup(groupId, groupInfo)
	BetterFriendlistDB.customGroups[groupId] = groupInfo
end

-- Delete custom group
function DB:DeleteCustomGroup(groupId)
	BetterFriendlistDB.customGroups[groupId] = nil
end

-- Numeric IDs only address the live roster. Persistent groups use the marker
-- carried by the Title Friend's Blizzard note.
local titleTokens = {}
local titleGroupKeysReady = false
local TITLE_GROUP_PREFIX = "bnet_title_"

local function IsTitleFriendGroupUID(uid)
	return BFL.IsForever and type(uid) == "string" and (uid:match("^bnet_%d+$") or uid == "bnet_unknown")
end

function DB:ClearTitleFriendGroupKeys()
	titleGroupKeysReady = false
	if next(titleTokens) then
		BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
		BFL.NicknameCacheVersion = (BFL.NicknameCacheVersion or 0) + 1
	end
	titleTokens = {}
end

function DB:InvalidateTitleFriendGroupKeys()
	titleGroupKeysReady = false
end

function DB:RefreshTitleFriendGroupKeys(accounts)
	local notes = BFL.TitleFriendNotes
	if not notes or not notes:IsEnabled() then
		self:ClearTitleFriendGroupKeys()
		return
	end
	local rows, tokens, uids = notes:Inspect(accounts)
	if not rows then
		self:ClearTitleFriendGroupKeys()
		return
	end
	local keys = {}
	for _, row in ipairs(rows) do
		if uids[row.uid] == row and row.token and tokens[row.token] == row then keys[row.uid] = row end
	end
	local changed = false
	for uid, row in pairs(keys) do
		if not titleTokens[uid] or titleTokens[uid].token ~= row.token then changed = true; break end
	end
	if not changed then
		for uid in pairs(titleTokens) do
			if not keys[uid] then changed = true; break end
		end
	end
	titleTokens = keys
	titleGroupKeysReady = true
	if changed then
		BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
		BFL.NicknameCacheVersion = (BFL.NicknameCacheVersion or 0) + 1
	end
end

function DB:GetVerifiedTitleFriendToken(uid, fresh, cachedOnly)
	local notes = BFL.TitleFriendNotes
	if not notes or not notes:IsEnabled() then return end
	if cachedOnly and not titleGroupKeysReady then return end
	if fresh or not titleGroupKeysReady then
		local accounts = notes:ReadRoster()
		if accounts then self:RefreshTitleFriendGroupKeys(accounts)
		else self:ClearTitleFriendGroupKeys() end
	end
	local row = titleTokens[uid]
	if row then return row.token, row.text end
end

function DB:FindVerifiedTitleFriendUID(token)
	local notes = BFL.TitleFriendNotes
	if not titleGroupKeysReady or not notes or not notes:IsEnabled() then return end
	for uid, row in pairs(titleTokens) do
		if row.token == token then return uid end
	end
end

function DB:GetStoredGroupNoteUID(key)
	if type(key) == "string" and key:sub(1, #TITLE_GROUP_PREFIX) == TITLE_GROUP_PREFIX then return end
	if not IsTitleFriendGroupUID(key) then return key end
end

function DB:HasVerifiedFriendGroupKey(uid, fresh)
	return not IsTitleFriendGroupUID(uid) or self:GetVerifiedTitleFriendToken(uid, fresh) ~= nil
end

local function GetFriendGroupKey(uid, fresh)
	if not IsTitleFriendGroupUID(uid) then return uid end
	local token = DB:GetVerifiedTitleFriendToken(uid, fresh)
	if token then return TITLE_GROUP_PREFIX .. token end
end

local function ReportUnavailableTitleGroupKey()
	local message = BFL.L and BFL.L.TITLE_FRIEND_GROUP_ID_UNAVAILABLE
	if DEFAULT_CHAT_FRAME and message then DEFAULT_CHAT_FRAME:AddMessage(message) end
	if BFL.TitleFriendNotes then BFL.TitleFriendNotes:Schedule() end
end

local function GetGroupMutationKey(uid, showError, expectedKey)
	local key = GetFriendGroupKey(uid, true)
	if not key and uid and showError then ReportUnavailableTitleGroupKey() end
	if expectedKey == nil or key == expectedKey then return key end
end

function DB:GetTitleFriendGroupActionKey(uid, note)
	if not IsTitleFriendGroupUID(uid) then return end
	local notes = BFL.FriendNotes
	local text, token = notes.SplitTitleGroupNote(note)
	if token and note == notes.AppendTitleGroupToken(text, token) then return TITLE_GROUP_PREFIX .. token end
	return false
end

function DB:RequireFriendGroupKey(uid, expectedKey)
	return GetGroupMutationKey(uid, true, expectedKey) ~= nil
end

function DB:MatchesTitleFriendGroupActionKey(uid, key, fresh)
	return key ~= nil and GetFriendGroupKey(uid, fresh) == key
end

local function OnFriendGroupsChanged(uid)
	if BFL.SettingsVersion then BFL.SettingsVersion = BFL.SettingsVersion + 1 end
	local friends = BFL:GetModule("FriendsList")
	if friends and friends.InvalidateSettingsCache then friends:InvalidateSettingsCache() end
	local noteSync = BFL:GetModule("NoteSync")
	if noteSync and uid then noteSync:OnGroupChanged(uid) end
end

-- Get friend's groups. With no UID, return the backing store for maintenance.
function DB:GetFriendGroups(friendUID, expectedKey)
	-- If friendUID is provided, return groups for that specific friend
	if friendUID then
		local key = GetFriendGroupKey(friendUID)
		if expectedKey ~= nil and key ~= expectedKey then return {} end
		return BetterFriendlistDB.friendGroups[key] or {}
	end
	-- If no friendUID provided, return ALL friendGroups mappings
	return BetterFriendlistDB.friendGroups or {}
end

-- Set friend's groups
function DB:SetFriendGroups(friendUID, groups, showError, expectedKey)
	local sanitizedGroups = {}
	local seenGroups = {}
	for _, groupId in ipairs(groups or {}) do
		if
			type(groupId) == "string"
			and not NON_PERSISTED_FRIEND_GROUPS[groupId]
			and not seenGroups[groupId]
		then
			table.insert(sanitizedGroups, groupId)
			seenGroups[groupId] = true
		end
	end

	local key = GetGroupMutationKey(friendUID, showError, expectedKey)
	if not key then return false end

	if #sanitizedGroups == 0 then
		BetterFriendlistDB.friendGroups[key] = nil
	else
		BetterFriendlistDB.friendGroups[key] = sanitizedGroups
	end

	OnFriendGroupsChanged(friendUID)
	return true
end

local function UpdateFriendGroup(friendUID, groupId, showError, toggle, expectedKey)
	if not friendUID or type(groupId) ~= "string" or NON_PERSISTED_FRIEND_GROUPS[groupId] then
		return false
	end
	local key = GetGroupMutationKey(friendUID, showError, expectedKey)
	if not key then return false end

	local groups = BetterFriendlistDB.friendGroups[key] or {}
	for index, gid in ipairs(groups) do
		if gid == groupId then
			if not toggle then return false end
			table.remove(groups, index)
			if #groups == 0 then BetterFriendlistDB.friendGroups[key] = nil end
			OnFriendGroupsChanged(friendUID)
			return true
		end
	end

	table.insert(groups, groupId)
	BetterFriendlistDB.friendGroups[key] = groups
	OnFriendGroupsChanged(friendUID)
	return true
end

function DB:AddFriendToGroup(friendUID, groupId, showError, expectedKey)
	return UpdateFriendGroup(friendUID, groupId, showError, false, expectedKey)
end

function DB:ToggleFriendInGroup(friendUID, groupId, expectedKey)
	return UpdateFriendGroup(friendUID, groupId, true, true, expectedKey)
end

-- Remove friend from group
function DB:RemoveFriendFromGroup(friendUID, groupId, storedKey, expectedKey)
	local key = friendUID
	if not storedKey then key = GetGroupMutationKey(friendUID, true, expectedKey) end
	local groups = BetterFriendlistDB.friendGroups[key]
	if not groups then
		return false
	end

	for i = #groups, 1, -1 do
		if groups[i] == groupId then
			table.remove(groups, i)

			-- Clean up if no groups left
			if #groups == 0 then
				BetterFriendlistDB.friendGroups[key] = nil
			end

			local noteUID = friendUID
			if storedKey then noteUID = self:GetStoredGroupNoteUID(key) end
			OnFriendGroupsChanged(noteUID)

			return true
		end
	end

	return false
end

-- Check if friend is in group
function DB:IsFriendInGroup(friendUID, groupId, expectedKey)
	if not friendUID then return false end
	for _, gid in ipairs(self:GetFriendGroups(friendUID, expectedKey)) do
		if gid == groupId then
			return true
		end
	end

	return false
end

-- Get all friends in database
function DB:GetAllFriendUIDs()
	local uids = {}
	for uid in pairs(BetterFriendlistDB.friendGroups) do
		table.insert(uids, uid)
	end
	return uids
end

function DB:GetNicknameKey(friendUID, fresh)
	local libKey = self:GetLibKey(friendUID)
	if libKey and libKey ~= "" then
		local key = friendUID:match("^bnet_") and libKey or friendUID
		return key, libKey
	end
	if not (BFL.IsSecret and BFL:IsSecret(friendUID)) and type(friendUID) == "string"
		and BFL.IsForever and friendUID:match("^bnet_%d+$")
	then
		return GetFriendGroupKey(friendUID, fresh)
	end
end

-- Get nickname
function DB:GetNickname(friendUID)
	if (BFL.IsSecret and BFL:IsSecret(friendUID)) or type(friendUID) ~= "string" then
		return nil
	end
	local PreviewMode = BFL and BFL:GetModule("PreviewMode")
	if PreviewMode and PreviewMode.GetMockFriendNickname then
		local previewNickname = PreviewMode:GetMockFriendNickname(friendUID)
		if previewNickname then
			return previewNickname
		end
	end

	local dbKey, libKey = self:GetNicknameKey(friendUID)

	-- 1. Try CustomNames Lib (Optimized Cache)
	if CustomNamesLib and libKey then
		local customName = CustomNamesLib.Get(libKey)
		if not (BFL.IsSecret and BFL:IsSecret(customName)) and type(customName) == "string"
			and customName ~= "" and customName ~= libKey
		then
			return customName
		end
	end

	local nicknames = BetterFriendlistDB.nicknames
	if dbKey and nicknames then
		-- A historical UID with the full BattleTag is safe to read.
		return nicknames[dbKey] or (libKey and nicknames[friendUID]) or nil
	end
end

-- Set nickname
function DB:SetNickname(friendUID, nickname, expectedKey)
	local dbKey, libKey = self:GetNicknameKey(friendUID, true)
	if not dbKey or (expectedKey and dbKey ~= expectedKey) then return false end

	-- 1. Update CustomNames Lib
	if CustomNamesLib and libKey then
		if nickname and nickname ~= "" then
			CustomNamesLib.Set(libKey, nickname)
		else
			CustomNamesLib.Set(libKey, nil)
		end
	end

	if libKey and dbKey ~= friendUID and BetterFriendlistDB.nicknames then
		BetterFriendlistDB.nicknames[friendUID] = nil
	end

	self:SetNicknameInternalDB(dbKey, nickname)
	local broker = BFL:GetModule("Broker")
	if broker and broker.ScheduleObservedTooltipRefresh then broker:ScheduleObservedTooltipRefresh() end
	return true
end

-- Get guild member nickname (keyed by "Name-Realm")
function DB:GetGuildNickname(fullName)
	if not fullName then
		return nil
	end
	local PreviewMode = BFL and BFL:GetModule("PreviewMode")
	if PreviewMode and PreviewMode.GetMockGuildNickname then
		local previewNickname = PreviewMode:GetMockGuildNickname(fullName)
		if previewNickname then
			return previewNickname
		end
	end

	-- 1. Try CustomNames Lib first
	if CustomNamesLib then
		local customName = CustomNamesLib.Get(fullName)
		if customName and customName ~= fullName then
			return customName
		end
	end

	-- 2. Fallback to internal DB
	return BetterFriendlistDB.guildNicknames and BetterFriendlistDB.guildNicknames[fullName]
end

-- Set guild member nickname (keyed by "Name-Realm")
function DB:SetGuildNickname(fullName, nickname)
	if not fullName then
		return
	end

	-- 1. Update CustomNames Lib
	if CustomNamesLib then
		if nickname and nickname ~= "" then
			CustomNamesLib.Set(fullName, nickname)
		else
			CustomNamesLib.Set(fullName, nil)
		end
	end

	-- 2. Update internal DB
	if not BetterFriendlistDB.guildNicknames then
		BetterFriendlistDB.guildNicknames = {}
	end
	if nickname and nickname ~= "" then
		BetterFriendlistDB.guildNicknames[fullName] = nickname
	else
		BetterFriendlistDB.guildNicknames[fullName] = nil
	end
end
