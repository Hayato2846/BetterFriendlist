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
	["ruleset:HARDCORE"] = true,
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
	groupHeaderBackgrounds = {},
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
	showSelfInFriendsList = false,
	toastOnline = "blizzard",
	toastOffline = "blizzard",
	toastQuickJoin = "blizzard",
	toastQuickJoinMigrationVersion = 2,
	toastStyle = "bfl",
	toastWidth = 340,
	toastHeight = 80,
	toastBorder = "theme",
	toastBackground = "theme",
	toastOpacity = 100,
	toastShowIcon = true,
	toastFontFlags1 = "SLUG",
	toastFontFlags2 = "SLUG",
	toastFontFlags3 = "SLUG",
	toastFontShadow = false,
	toastLine1 = "auto",
	toastLine2 = "auto",
	toastLine3 = "auto",
	toastQuickJoinLine1 = "auto",
	toastQuickJoinLine2 = "auto",
	toastQuickJoinLine3 = "auto",
	toastWrap1 = false,
	toastWrap2 = false,
	toastWrap3 = false,
	toastQuickJoinWrap1 = false,
	toastQuickJoinWrap2 = false,
	toastQuickJoinWrap3 = false,
	toastSize1 = 14,
	toastSize2 = 12,
	toastSize3 = 11,
	toastColors = {},
	toastPosition = "chat",
	toastX = 0.5,
	toastY = 0.75,
	toastScale = 100,
	toastDuration = 5,
	toastSoundOnline = "off",
	toastSoundOffline = "off",
	toastSoundQuickJoin = "off",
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
	friendTimeZones = {},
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
	quickFilter = "all",
	suggestSimilarNames = true,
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
		version = 2,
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

-- Both tabs start with the same frame defaults. Their line formats were
-- already independent before the split and must never be copied over.
local TOAST_FRAME_FIELDS = {
	"Style", "Width", "Height", "Border", "Background", "Opacity", "ShowIcon",
	"FontFlags1", "FontFlags2", "FontFlags3", "FontShadow", "Size1", "Size2", "Size3",
	"Colors", "Position", "X", "Y", "Scale", "Duration",
}
for _, field in ipairs(TOAST_FRAME_FIELDS) do
	defaults["toastQuickJoin" .. field] = field == "Colors" and {} or defaults["toast" .. field]
end

-- Keep migration markers materialized. They describe completed work even
-- when their numbers happen to match today's defaults.
local function ProfileScalarDefault(key)
	local value = defaults[key]
	if type(value) ~= "table" and key ~= "version" and not key:match("MigrationVersion$")
		and key ~= "themeSettingsIndependentDefaultsVersion" then
		return value
	end
end

local profileDefaults = { __index = function(_, key)
	if type(key) == "string" then return ProfileScalarDefault(key) end
end }

function DB:StoreProfileOverrides(target, values)
	for key, value in pairs(values) do
		if type(key) ~= "string" or value ~= ProfileScalarDefault(key) then
			target[key] = value
		end
	end
	return setmetatable(target, profileDefaults)
end

function DB:CopySharedProfileDefaults(target, excluded, flavorExcluded)
	for key in pairs(defaults) do
		if target[key] == nil and not excluded[key] and not (flavorExcluded and flavorExcluded[key]) then
			target[key] = ProfileScalarDefault(key)
		end
	end
end

function DB:MergeRecentFriendHistory(profile)
	local known = type(profile.knownFriendUIDs) == "table" and profile.knownFriendUIDs or {}
	if type(profile.recentlyAddedTimestamps) == "table" then
		for uid, stamp in pairs(profile.recentlyAddedTimestamps) do
			if type(uid) == "string" and type(stamp) == "number" then known[uid] = stamp end
		end
	end
	profile.knownFriendUIDs = known
	profile.recentlyAddedTimestamps = nil
end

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
function DB:PrepareImportedProfile(importData)
	if not self.PrepareProfileImport then BFL:LoadOnDemandAddOn(BFL.OPTIONS_ADDON) end
	if not self.PrepareProfileImport then return nil, "ERROR_MODULES_NOT_LOADED" end
	return self:PrepareProfileImport(importData, defaults, NON_PERSISTED_FRIEND_GROUPS)
end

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

-- Expand the original shared settings before sparse defaults can hide missing keys.
function DB:MigrateToastSettings(profile)
	local flags = profile.toastFontFlags
	if type(flags) == "string" then
		for i = 1, 3 do
			local key = "toastFontFlags" .. i
			if rawget(profile, key) == nil then profile[key] = flags end
		end
	end
	profile.toastFontFlags = nil

	-- Once split, an absent override means the tab's own default, even if
	-- Online & Offline still uses a non-default value.
	local version = tonumber(profile.toastQuickJoinMigrationVersion) or 0
	if version < 1 then
		for _, field in ipairs(TOAST_FRAME_FIELDS) do
			local key = "toastQuickJoin" .. field
			local value = rawget(profile, "toast" .. field)
			if rawget(profile, key) == nil and type(value) == type(defaults[key]) then
				profile[key] = self:InternalDeepCopy(value)
			end
		end
	end

	-- Version 1 split the checkboxes. An absent checkbox then meant muted,
	-- while an absent choice on an enabled tab meant the Blizzard sound.
	if version < 2 then
		local presence = profile.toastSound == true
		local group = profile.toastQuickJoinSound == true
		if version < 1 and profile.toastQuickJoinSound == nil then group = presence end
		local function selected(key, enabled)
			if not enabled then return "off" end
			return rawget(profile, key) or profile.toastSoundFile or "default"
		end
		profile.toastSoundOnline = selected("toastSoundOnline", presence)
		profile.toastSoundOffline = selected("toastSoundOffline", presence)
		profile.toastSoundQuickJoin = selected("toastSoundQuickJoin", group)
		profile.toastQuickJoinMigrationVersion = defaults.toastQuickJoinMigrationVersion
	end
	profile.toastSound, profile.toastQuickJoinSound, profile.toastSoundFile = nil, nil, nil
end

function DB:ResetToastSettings()
	for key, value in pairs(defaults) do
		if key:match("^toast") and key ~= "toastQuickJoinMigrationVersion" and BetterFriendlistDB[key] ~= value then
			self:Set(key, self:InternalDeepCopy(value))
		end
	end
end

local function MigrateStoredProfile(self, profile)
	profile.taintFreeWhisper = nil
	self:MigrateToastSettings(profile)
	self:ApplyExternalMenuBridgeDefaultMigration(profile)
	self:ApplyBlizzardDiagnosticsMigration(profile)
	self:ApplyGroupHeaderBackgroundMigration(profile)
	self:ApplyFriendTimeMigration(profile)
	-- The Battle.net status dropdown replaces the Appear Offline broker action.
	if profile.brokerClickAction == "appear_offline" then
		profile.brokerClickAction = "toggle"
	end

	self:NormalizeThemeSetting()

	-- MIGRATION: Move the temporary global Slug toggle into per-font flag settings.
	-- Also enables Slug by default for existing profiles while preserving any outline flags.
	if not profile.fontFlagsMigratedToPerFont then
		local fontFlagKeys = {
			"fontOutlineFriendName",
			"fontOutlineFriendInfo",
			"fontOutlineTabText",
			"fontOutlineRaidName",
			"fontOutlineGroupHeader",
			"brokerFontFlags",
		}
		local useSlug = profile.fontUseSlugRendering
		if useSlug == nil then
			useSlug = true
		end

		for _, key in ipairs(fontFlagKeys) do
			local flags = profile[key]
			if useSlug then
				flags = BFL.FontManager and BFL.FontManager.AddFontFlag and BFL.FontManager:AddFontFlag(flags, "SLUG")
					or "SLUG"
			elseif BFL.FontManager and BFL.FontManager.RemoveFontFlag then
				flags = BFL.FontManager:RemoveFontFlag(flags, "SLUG")
			end
			if flags ~= nil then
				profile[key] = flags
			end
		end

		profile.fontUseSlugRendering = nil
		profile.fontFlagsMigratedToPerFont = true
	end

	-- MIGRATION: Name Display Format (Phase 15 -> Phase 22 Preset System)
	-- Step 1: Convert ancient boolean flags to nameDisplayFormat string (legacy path)
	if
		profile.showNotesAsName ~= nil
		or profile.showNicknameAsName ~= nil
		or profile.showNicknameInName ~= nil
	then
		local showNotes = profile.showNotesAsName
		local showNick = profile.showNicknameAsName
		local showNickInName = profile.showNicknameInName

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

		profile.nameDisplayFormat = format

		-- Remove old keys
		profile.showNotesAsName = nil
		profile.showNicknameAsName = nil
		profile.showNicknameInName = nil
	end

	-- Derive a missing preset from legacy nameDisplayFormat before defaults supply one.
	if not profile.nameFormatPreset and profile.nameDisplayFormat then
		local oldFormat = profile.nameDisplayFormat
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
			profile.nameFormatPreset = matchedPreset
			profile.nameFormatCustom = oldFormat
		else
			-- Non-standard format -> Custom preset preserving user's input
			-- Append " (%character%)" because pre-2.3.6 the character name was always appended automatically
			profile.nameFormatPreset = "custom"
			profile.nameFormatCustom = oldFormat .. " (%character%)"
		end
	end

	-- Sparse defaults can remove the preset on save. Never migrate the old value twice.
	profile.nameDisplayFormat = nil

	-- MIGRATION: Fix removed preset keys from earlier versions -> map to "custom" or "default"
	local currentPreset = profile.nameFormatPreset
	if currentPreset == "name_nickname" then
		profile.nameFormatPreset = "custom"
		profile.nameFormatCustom = "%name% (%nickname%)"
	elseif currentPreset == "name_note" then
		profile.nameFormatPreset = "custom"
		profile.nameFormatCustom = "%name% (%note%)"
	elseif currentPreset == "name_battletag" then
		profile.nameFormatPreset = "custom"
		profile.nameFormatCustom = "%name% (%battletag%)"
	elseif currentPreset == "name_character" then
		profile.nameFormatPreset = "default"
	end

	-- MIGRATION: Custom theme controls are independent, but inspired by Dark.
	-- If a pre-release build copied Dark accent 1:1, replace only that copied accent.
	local themeDefaultMigrationVersion = profile.themeSettingsIndependentDefaultsVersion or 0
	local darkSettings = type(profile.darkThemeSettings) == "table" and profile.darkThemeSettings or nil
	local Palette = BFL:GetModule("ThemePalette") or ThemePalette
	local inspiredCustom = Palette
		and Palette.GetCustomSettingsInspiredByDark
		and Palette:GetCustomSettingsInspiredByDark(darkSettings)

	if darkSettings and inspiredCustom then
		if profile.customThemeSettings == nil then
			profile.customThemeSettings = self:InternalDeepCopy(inspiredCustom)
		elseif
			themeDefaultMigrationVersion < THEME_SETTINGS_INDEPENDENT_DEFAULTS_VERSION
			and ColorsEqual(profile.customThemeSettings.accentColor, darkSettings.accentColor)
		then
			profile.customThemeSettings.accentColor = self:InternalDeepCopy(inspiredCustom.accentColor)
		end
	end
	profile.blizzardThemeSettings = nil
	if themeDefaultMigrationVersion < THEME_SETTINGS_INDEPENDENT_DEFAULTS_VERSION then
		profile.themeSettingsIndependentDefaultsVersion = THEME_SETTINGS_INDEPENDENT_DEFAULTS_VERSION
	end
end

local function PopulateProfileDefaults(self, profile)
	-- Mutable subtrees belong to the profile. Scalar defaults are shared.
	for key, value in pairs(defaults) do
		if profile[key] == nil and ProfileScalarDefault(key) == nil then
			profile[key] = type(value) == "table" and self:InternalDeepCopy(value) or value
		end
	end
end

local function RepairInitializedProfile(self, profile)
	-- MIGRATION: Merge defaults for raidShortcuts (Fix for missing keys in existing DB)
	if profile.raidShortcuts then
		for key, val in pairs(defaults.raidShortcuts) do
			if not profile.raidShortcuts[key] then
				profile.raidShortcuts[key] = self:InternalDeepCopy(val)
			end
		end
	end

	-- MIGRATION: Fix Color Tables initialized as empty tables (Bug fix Phase 20)
	-- Check if color settings are empty tables and reset to defaults
	local colorKeys = { "fontColorFriendName", "fontColorFriendInfo" }
	for _, key in ipairs(colorKeys) do
		local dbVal = profile[key]
		if type(dbVal) == "table" and (dbVal.r == nil or dbVal.g == nil or dbVal.b == nil) then
			-- Reset to default if any color component is missing
			if defaults[key] then
				profile[key] = self:InternalDeepCopy(defaults[key])
			end
		end
	end

	-- MIGRATION: Fix Aliased Color Tables (Phase 21)
	-- Ensure color tables are not the same table reference (fixes inheritance bug)
	if
		profile.groupCountColors
		and profile.groupArrowColors
		and profile.groupCountColors == profile.groupArrowColors
	then
		profile.groupArrowColors = self:InternalDeepCopy(profile.groupCountColors)
	end

	-- Migration: Ensure defaultFrameWidth meets new minimum (380px)
	if profile.defaultFrameWidth and profile.defaultFrameWidth < 380 then
		profile.defaultFrameWidth = 380
	end

	-- Migration: Remove deprecated "activity" sort mode (ActivityTracker removed)
	if profile.primarySort == "activity" then
		profile.primarySort = "status"
	end
	if profile.secondarySort == "activity" then
		profile.secondarySort = "name"
	end
	-- Clean up orphaned friendActivity data
	profile.friendActivity = nil

	-- Migration: raidToolsSortMode "meter" -> raidToolsBalanceDps
	if profile.raidToolsSortMode == "meter" then
		profile.raidToolsSortMode = "tmrh"
		profile.raidToolsBalanceDps = true
	end

	-- Migration: raidToolsGroupOffset (number) -> raidToolsPreserveGroups (table)
	if profile.raidToolsGroupOffset ~= nil then
		local offset = profile.raidToolsGroupOffset
		local preserved = {}
		for i = 1, offset do
			preserved[i] = true
		end
		profile.raidToolsPreserveGroups = preserved
		profile.raidToolsGroupOffset = nil
	end
end

local function InitializeCustomNames(self, profile)
	local lib = LibStub and LibStub("CustomNames", true)
	CustomNamesLib = nil
	if type(lib) ~= "table" or type(lib.Get) ~= "function" or type(lib.Set) ~= "function"
		or type(lib.RegisterCallback) ~= "function" then return end
	CustomNamesLib = lib

	-- Push existing BFL nicknames to Library (One-way sync on load)
	if profile.nicknames then
		for uid, nickname in pairs(profile.nicknames) do
			local libKey = self:GetLibKey(uid)
			-- Only push if we have a valid lib key (not a raw bnet_ID that failed to resolve)
			if libKey and nickname and not libKey:match("^bnet_") then
				-- Only push if Lib doesn't have a custom name yet (returns original name)
				if self:ShouldPushNicknameToCustomNames(lib, libKey) then
					lib.Set(libKey, nickname)
				end
			end
		end
	end

	-- Push existing guild nicknames to Library (One-way sync on load)
	if profile.guildNicknames then
		for fullName, nickname in pairs(profile.guildNicknames) do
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
end

-- Only the local login path repairs damaged data. Imports must still pass
-- the strict, detached profile validator. Keep the first bad value locally.
local function RetainDamagedField(profile, key)
	local saved = profile.startupRecovery
	if type(saved) ~= "table" then
		saved = {}
		profile.startupRecovery = saved
	end
	if saved[key] == nil then saved[key] = profile[key] end
end

local function RepairLoginFields(profile)
	if profile.nameDisplayFormat ~= nil and type(profile.nameDisplayFormat) ~= "string" then
		RetainDamagedField(profile, "nameDisplayFormat")
		profile.nameDisplayFormat = nil
	end
	for _, key in ipairs({
		"raidShortcuts", "toastColors", "toastQuickJoinColors", "groupStates", "groupOrder", "builtinGroupOverrides",
		"quickFilterVisibility", "customQuickFilters", "customSorters", "sorterVisibility",
		"friendTagSettings", "friendTagProfiles", "customFriendTags", "friendCustomTags", "friendBlizzardTags",
	}) do
		if profile[key] ~= nil and type(profile[key]) ~= "table" then
			RetainDamagedField(profile, key)
			profile[key] = nil
		end
	end
	for _, key in ipairs({ "themeSettingsIndependentDefaultsVersion", "toastQuickJoinMigrationVersion" }) do
		local version = profile[key]
		if version ~= nil and type(version) ~= "number" then
			RetainDamagedField(profile, key)
			profile[key] = tonumber(version)
		end
	end

	if profile.defaultFrameWidth ~= nil and type(profile.defaultFrameWidth) ~= "number" then
		RetainDamagedField(profile, "defaultFrameWidth")
		profile.defaultFrameWidth = nil
	end
	-- The legacy offset becomes a loop bound during migration.
	local offset = profile.raidToolsGroupOffset
	if offset ~= nil and (type(offset) ~= "number" or offset < 0 or offset > 8 or offset % 1 ~= 0) then
		RetainDamagedField(profile, "raidToolsGroupOffset")
		profile.raidToolsGroupOffset = nil
	end
	if profile.friendGroups ~= nil and type(profile.friendGroups) ~= "table" then
		RetainDamagedField(profile, "friendGroups")
		RetainDamagedField(profile, "syncGroupsToNote")
		profile.friendGroups, profile.syncGroupsToNote = {}, false
	end

	local groups = profile.customGroups
	local damaged = groups ~= nil and type(groups) ~= "table"
	if type(groups) == "table" then
		for _, group in pairs(groups) do
			if type(group) ~= "table" then damaged = true; break end
		end
	end
	if not damaged then return end

	-- Groups removes orphan assignments during initialization. Protect the
	-- original mapping before cleanup and never propagate a repair to notes.
	RetainDamagedField(profile, "customGroups")
	RetainDamagedField(profile, "friendGroups")
	RetainDamagedField(profile, "syncGroupsToNote")
	profile.syncGroupsToNote = false
	profile.customGroups = {}
	if type(groups) == "table" then
		for id, group in pairs(groups) do
			if type(group) == "table" then profile.customGroups[id] = group end
		end
	end
	if type(profile.friendGroups) == "table" then
		profile.friendGroups = DB:InternalDeepCopy(profile.friendGroups)
	else
		profile.friendGroups = {}
	end
end

-- A numeric Battle.net ID alone cannot identify the original note owner.
-- Keep an append-only list: distinct old contacts can have the same number.
function DB:MigratePrivateNotes(store, importing)
	if type(store) ~= "table" then return end
	local version = defaults.contactMemory.version
	if not importing and store.version == version then return end
	if store.archivedNotes ~= nil and type(store.archivedNotes) ~= "table" then return end
	if type(store.contacts) == "table" then
		for key, contact in pairs(store.contacts) do
			if type(key) == "string" and key:match("^bnet:%d+$") and type(contact) == "table"
				and type(contact.privateNote) == "string" then
				local archive = store.archivedNotes or {}
				store.archivedNotes = archive
				archive[#archive + 1] = { key = key, contact = contact }
				-- FriendTags migrates legacy assignments independently.
				local tags = contact.tags
				store.contacts[key] = type(tags) == "table" and next(tags)
					and { tags = self:InternalDeepCopy(tags) } or nil
			end
		end
	end
	store.version = version
end

function DB:Initialize()
	BFL.SettingsVersion = BFL.SettingsVersion or 1
	BFL.NicknameCacheVersion = BFL.NicknameCacheVersion or 1

	if BetterFriendlistDB == nil then
		BetterFriendlistDB = {}
	elseif type(BetterFriendlistDB) ~= "table" then
		BetterFriendlistDB = { startupRecovery = { root = BetterFriendlistDB } }
	end

	-- Migrations that depend on a missing saved value run before defaults are applied.
	-- Imports and reinitialization can pass a live profile back here. Let the
	-- pre-default migrations see which values actually exist on disk.
	local wasSparse = getmetatable(BetterFriendlistDB) == profileDefaults
	setmetatable(BetterFriendlistDB, nil)
	RepairLoginFields(BetterFriendlistDB)
	MigrateStoredProfile(self, BetterFriendlistDB)
	PopulateProfileDefaults(self, BetterFriendlistDB)
	self:MigratePrivateNotes(BetterFriendlistDB.contactMemory)
	self:MergeRecentFriendHistory(BetterFriendlistDB)
	if wasSparse then
		for key, value in pairs(BetterFriendlistDB) do
			if type(key) == "string" and value == ProfileScalarDefault(key) then BetterFriendlistDB[key] = nil end
		end
		setmetatable(BetterFriendlistDB, profileDefaults)
	else
		BetterFriendlistDB = self:StoreProfileOverrides({}, BetterFriendlistDB)
	end
	self:NormalizeThemeSettings()
	self:NormalizeThemeSetting()

	RepairInitializedProfile(self, BetterFriendlistDB)

	-- Version migration if needed
	if BetterFriendlistDB.version ~= BFL.VERSION then
		self:MigrateData(BetterFriendlistDB.version, BFL.VERSION)
		BetterFriendlistDB.version = BFL.VERSION
	end

	InitializeCustomNames(self, BetterFriendlistDB)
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
	if getmetatable(BetterFriendlistDB) == profileDefaults and type(key) == "string" and ProfileScalarDefault(key) == value then
		value = nil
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
	BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
end

-- Delete custom group
function DB:DeleteCustomGroup(groupId)
	BetterFriendlistDB.customGroups[groupId] = nil
	local order = BetterFriendlistDB.groupOrder
	if type(order) == "table" then
		for i = #order, 1, -1 do
			if order[i] == groupId then table.remove(order, i) end
		end
	end
	for _, key in ipairs({ "groupHeaderBackgrounds", "groupStates", "groupColors", "groupCountColors", "groupArrowColors" }) do
		local overrides = BetterFriendlistDB[key]
		if type(overrides) == "table" then overrides[groupId] = nil end
	end
	BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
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
			and not NON_PERSISTED_FRIEND_GROUPS[groupId] and not groupId:match("^smart:")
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
	if not friendUID or type(groupId) ~= "string" or NON_PERSISTED_FRIEND_GROUPS[groupId] or groupId:match("^smart:") then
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

-- Carry backgrounds forward from QA builds that stored them with Table layouts.
function DB:ApplyGroupHeaderBackgroundMigration(profile)
	local layouts = profile.tableLayouts
	local previous = type(layouts) == "table" and layouts.groupHeaderColors
	if type(previous) ~= "table" then return end
	local backgrounds = type(profile.groupHeaderBackgrounds) == "table" and profile.groupHeaderBackgrounds or {}
	local function IsColorChannel(value)
		return type(value) == "number" and value >= 0 and value <= 1
	end
	for groupId, color in pairs(previous) do
		if type(groupId) == "string" and backgrounds[groupId] == nil and type(color) == "table"
			and IsColorChannel(color[1]) and IsColorChannel(color[2])
			and IsColorChannel(color[3]) and IsColorChannel(color[4]) then
			backgrounds[groupId] = { r = color[1], g = color[2], b = color[3], a = color[4] }
		end
	end
	profile.groupHeaderBackgrounds = backgrounds
	layouts.groupHeaderColors = nil
end

function DB:IsValidFriendTimeEntry(entry)
	if type(entry) ~= "table" then return false end
	if entry.kind == "offset" then
		local minutes = entry.minutes
		return type(minutes) == "number" and minutes >= -720 and minutes <= 840 and minutes % 1 == 0
			and (entry.mode == nil or entry.mode == "difference")
	end
	if entry.kind ~= "zone" or type(entry.id) ~= "string" or #entry.id > 128 then return false end
	local id = entry.id
	if not id:match("^[%a_.][%w_./+%-]*$") or id:find("//", 1, true) or id:sub(-1) == "/" then return false end
	for part in id:gmatch("[^/]+") do
		if part == "." or part == ".." or not part:match("^[%a_.]") then return false end
	end
	return true
end

function DB:ApplyFriendTimeMigration(profile)
	local old = profile.friendTimeOffsets
	profile.friendTimeOffsets = nil
	if type(old) ~= "table" then return end
	local zones = type(profile.friendTimeZones) == "table" and profile.friendTimeZones or {}
	for key, minutes in pairs(old) do
		local entry = { kind = "offset", minutes = minutes }
		if type(key) == "string" and key ~= "" and self:IsValidFriendTimeEntry(entry)
			and not self:IsValidFriendTimeEntry(zones[key]) then
			zones[key] = entry
		end
	end
	profile.friendTimeZones = zones
end
