-- Run with Lua 5.4: lua tools/BFL-ProfileImportSmoke.lua <repository root>
-- Loads production code. No game, user SavedVariables, or native bindings touched.
local root = assert(arg[1], "repository root required"):gsub("[\\/]$", "")
local assertions = 0
local function check(value, message)
	assertions = assertions + 1
	assert(value, message)
end
local BFL = { modules = {}, VERSION = "3.0.1", Version = "3.0.1", IsMainline = true, UI = { CONSTANTS = { MAX_RECURSION_DEPTH = 10 } } }
BFL.L = setmetatable({}, { __index = function(_, key) return key end })
function BFL:RegisterModule(name, module) self.modules[name] = module; return module end
function BFL:GetModule(name) return self.modules[name] end
BFL.DebugPrint = function() end
function BFL:ForceRefreshFriendsList() end
function BFL:RegisterEventCallback() end
function BFL.GetNumWoWFriends() return 0 end
function BFL:NormalizeWoWFriendName(name) return name end
local env = setmetatable({
	InCombatLockdown = function() return false end,
	loadstring = function() error("profile input must never execute") end,
	setfenv = function() error("profile input must never execute") end,
	BNGetNumFriends = function() return 0 end,
	GetNormalizedRealmName = function() return "SmokeRealm" end,
}, { __index = _G })
function env.wipe(target) for key in pairs(target) do target[key] = nil end; return target end
function env.CopyTable(value)
	if type(value) ~= "table" then return value end
	local result = {}; for key, child in pairs(value) do result[key] = env.CopyTable(child) end; return result
end
local function loadProduction(path)
	return assert(loadfile(root .. "/" .. path, "t", env))("BetterFriendlist", BFL)
end
function env.GetLocale() return "enUS" end
loadProduction("Utils/FontManager.lua")
loadProduction("Modules/Database.lua")
loadProduction("Modules/Groups.lua")
loadProduction("Modules/FilterSortRegistry.lua")
loadProduction("Modules/Settings.lua")
local registry, settings = BFL.modules.FilterSortRegistry, BFL.modules.Settings
env.BetterFriendlistDB = {
	enableBetaFeatures = true,
	quickFilter = "custom_filter_7",
	customQuickFilters = { custom_filter_7 = { name = "Saved", ast = {
		type = "group", op = "AND", children = { { type = "condition", field = "online", op = "is", value = true } },
	} } },
}
registry:Initialize()
check(not BFL.ProfileCodec and not registry.CreateCustomQuickFilter and not settings.ProfileTransfer,
	"profile transfer and the filter editor stay cold at startup")
check(registry:NormalizeQuickFilterId("custom_filter_7") == "custom_filter_7"
	and registry:EvaluateQuickFilter("custom_filter_7", { type = "wow", connected = true })
	and not registry:EvaluateQuickFilter("custom_filter_7", { type = "wow", connected = false }),
	"a saved custom filter evaluates online and offline contacts before Settings loads")
BFL.OPTIONS_ADDON = "BetterFriendlist_Settings"
local loads = 0
function BFL:LoadOnDemandAddOn(name)
	check(name == self.OPTIONS_ADDON, "profile transfer requests the Settings companion")
	loads = loads + 1
	for _, file in ipairs({ "Utils/Encoding.lua", "Utils/ProfileCodec.lua", "Modules/ProfileTransfer.lua", "Modules/FilterSortEditor.lua" }) do
		loadProduction(name .. "/" .. file)
	end
	return true
end
check(settings:ExportSettings() and loads == 1 and registry.CreateCustomQuickFilter,
	"the normal export entry installs the profile transfer and editor together")
local codec, DB, Groups, Registry, Settings = BFL.ProfileCodec, BFL.modules.DB, BFL.modules.Groups, BFL.modules.FilterSortRegistry, BFL.modules.Settings
local nativeEncode = BFL.Base64Encode
-- Hex is a supported production transport, independent of a host's native APIs.
BFL.Base64Encode = function() return nil end
local function hex(source) return "BFL1:" .. source:gsub(".", function(char) return string.format("%02x", char:byte()) end) end
local function importData(value)
	return Settings:ImportSettings(hex(assert(Settings:SerializeTable(value))))
end
local function reset()
	env.BetterFriendlistDB = {}
	DB:Initialize()
	local db = env.BetterFriendlistDB
	db.bnetUIDMigrationDone_v2, db.wowUIDMigrationDone_v1, db.wowUIDMigrationDone_v2, db.colorSnapshotMigrationDone = true, true, true, true
	db.enableBetaFeatures = true
	db.customGroups.old = { name = "Existing group", collapsed = true, order = 4 }
	db.friendGroups["bnet_Smoke#1234"] = { "old" }
	db.groupColors.old = { r = .1, g = .2, b = .3, a = .4 }
	db.groupCountColors.old = { r = .2, g = .3, b = .4, a = .5 }
	db.groupArrowColors.old = { r = .3, g = .4, b = .5, a = .6 }
	db.groupStates.old = true
	db.groupOrder = { "favorites", "old", "nogroup" }
	db.appearanceOnboardingVersion, db.appearanceOnboardingResume = 8, true
	db.knownCharacters = { contacts = { private = "local association" } }
	db.socialKeybindMigrationVersion, db.socialKeybindMigrated, db.socialKeybindMigratedKeys = "local-binding-version", true, { "P", "O" }
	db.lastInvitedAccounts, db.preferredGameAccounts = { ["bnet_Smoke#1234"] = 111 }, { ["bnet_Smoke#1234"] = 222 }
	db.noteSyncPendingWrites = { ["bnet_Smoke#1234"] = true }
	Groups:Initialize(); Registry:Initialize()
	BFL.modules.NoteSync, BFL.FriendsUI = nil, nil
	return db
end
local function exportedData()
	return assert(Settings:DeserializeTable(assert(Settings:DecodeString(assert(Settings:ExportSettings())))))
end
do
	env.BetterFriendlistDB = {
		toastFontFlags = "OUTLINE,SLUG", toastFontFlags2 = "", toastWidth = 480,
		toastSound = true, toastSoundFile = "lsm:Bell", toastSoundOffline = "off",
		toastShowIcon = false, toastQuickJoinShowIcon = true,
		toastColors = { online = { r = .1, g = .2, b = .3 } },
	}
	DB:Initialize()
	local source = env.BetterFriendlistDB
	check(source.toastFontFlags == nil and source.toastFontFlags1 == "OUTLINE,SLUG" and source.toastFontFlags2 == ""
		and source.toastFontFlags3 == "OUTLINE,SLUG" and source.toastQuickJoinFontFlags2 == ""
		and source.toastQuickJoinFontFlags3 == "OUTLINE,SLUG", "saved global flag migration before tab split")
	check(source.toastSoundFile == nil and source.toastSoundOnline == "lsm:Bell" and source.toastSoundOffline == "off"
		and source.toastSoundQuickJoin == "lsm:Bell" and source.toastQuickJoinSound == nil and source.toastSound == nil,
		"keep individual sound overrides and remove checkboxes")
	check(source.toastQuickJoinWidth == 480 and source.toastQuickJoinShowIcon and not source.toastShowIcon
		and source.toastQuickJoinColors.online.g == .2, "clone only missing Quick Join frame settings")
	source.toastQuickJoinColors.online.g = .9
	check(source.toastColors.online.g == .2, "migration separates nested color channels")
	source.toastFontFlags1 = "THICKOUTLINE"
	DB:Set("toastQuickJoinWidth", 340)
	DB:Set("toastQuickJoinFontFlags2", "SLUG")
	DB:Set("toastSoundQuickJoin", "default")
	DB:Set("toastQuickJoinColors", {})
	DB:Initialize()
	check(source.toastFontFlags1 == "THICKOUTLINE" and source.toastQuickJoinFontFlags2 == "SLUG"
		and source.toastQuickJoinWidth == 340 and source.toastSoundQuickJoin == "default"
		and not next(source.toastQuickJoinColors) and rawget(source, "toastQuickJoinWidth") == nil
		and rawget(source, "toastQuickJoinSound") == nil, "sparse defaults must not re-inherit on reload")
	local sparse = exportedData()
	check(sparse.toastQuickJoinMigrationVersion == 2 and sparse.toastQuickJoinWidth == 340
		and sparse.toastQuickJoinSound == nil and sparse.toastSound == nil, "full backup skips obsolete checkboxes")
	sparse.toastQuickJoinWidth, sparse.toastQuickJoinColors = nil, nil
	check(importData(sparse) and source.toastQuickJoinWidth == 340 and source.toastQuickJoinSound == nil
		and not next(source.toastQuickJoinColors) and source.toastSoundQuickJoin == "default",
		"reimport must not re-inherit missing defaults")
end
do
	-- Sparse profiles omitted false switches and the old built-in sound.
	for _, case in ipairs({
		{ { toastSoundFile = "lsm:Bell" }, "off", "off", "off" },
		{ { toastSound = true }, "default", "default", "default" },
		{ { toastQuickJoinMigrationVersion = 1, toastSound = true, toastSoundOffline = "off",
			toastSoundQuickJoin = "lsm:Bell" }, "default", "off", "off" },
		{ { toastQuickJoinMigrationVersion = 1, toastQuickJoinSound = true, toastSoundOnline = "lsm:Bell" },
			"off", "off", "default" },
		{ { toastQuickJoinMigrationVersion = 1, toastSound = false, toastQuickJoinSound = true,
			toastSoundOffline = "lsm:Bell", toastSoundQuickJoin = "lsm:Chime" }, "off", "off", "lsm:Chime" },
		{ { toastQuickJoinMigrationVersion = 1, toastSound = true, toastQuickJoinSound = false,
			toastSoundOnline = "lsm:Bell", toastSoundQuickJoin = "default" }, "lsm:Bell", "default", "off" },
	}) do
		local function migrated(profile)
			return profile.toastSoundOnline == case[2] and profile.toastSoundOffline == case[3]
				and profile.toastSoundQuickJoin == case[4] and profile.toastQuickJoinMigrationVersion == 2
				and profile.toastSound == nil and profile.toastQuickJoinSound == nil and profile.toastSoundFile == nil
		end
		env.BetterFriendlistDB = codec:Copy(case[1])
		DB:Initialize()
		check(migrated(env.BetterFriendlistDB), "sound state at login")
		DB:Initialize()
		check(migrated(env.BetterFriendlistDB), "sound migration reapplied on reload")
		local target = reset()
		local backup = exportedData()
		for key in pairs(backup) do if key:match("^toast") then backup[key] = nil end end
		for key, value in pairs(case[1]) do backup[key] = value end
		check(importData(backup) and migrated(target), "import legacy sound state")
		check(importData(exportedData()) and migrated(target), "round trip migrated sound state")
	end
end
do
	local source = reset()
	local old = exportedData()
	check(old.toastQuickJoin == "blizzard" and old.toastWidth == 340 and old.toastLine1 == "auto"
		and old.toastQuickJoinStyle == "bfl" and old.toastSoundQuickJoin == "off"
		and old.toastSoundOnline == "off" and old.toastSoundOffline == "off",
		"notifications export defaults with Blizzard in control")
	source.toastWidth, source.toastQuickJoin = 520, "bfl"
	source.toastHeight, source.toastLine1 = 24, "fmt:%name% (%game%)"
	source.toastBorder, source.toastBackground = "lsm:Thin", "lsm:Old Wood"
	source.toastLine2, source.toastFontFlags2 = "character", "OUTLINE,SLUG"
	source.toastWrap1, source.toastQuickJoinWrap2 = true, true
	source.toastQuickJoinLine1, source.toastQuickJoinLine3 = "fmt:%name% (%activity%)", "none"
	source.toastSoundOnline, source.toastSoundOffline, source.toastSoundQuickJoin = "lsm:Bell", "off", "lsm:Chime"
	source.toastQuickJoinWidth, source.toastQuickJoinStyle, source.toastQuickJoinSize1 = 250, "blizzard", 24
	source.toastQuickJoinFontFlags2, source.toastQuickJoinShowIcon = "", false
	source.toastQuickJoinColors.online = { r = .2, g = .5, b = .7 }
	source.toastColors.line2 = { r = .1, g = .6, b = 1 }
	local saved = exportedData()
	reset()
	check(importData(saved) and DB:Get("toastQuickJoin") == "bfl" and DB:Get("toastWidth") == 520
		and DB:Get("toastHeight") == 24 and DB:Get("toastLine1") == "fmt:%name% (%game%)"
		and DB:Get("toastBorder") == "lsm:Thin" and DB:Get("toastBackground") == "lsm:Old Wood"
		and DB:Get("toastFontFlags2") == "OUTLINE,SLUG" and DB:Get("toastColors").line2.g == .6
		and DB:Get("toastFontFlags1") == "SLUG" and DB:Get("toastFontFlags3") == "SLUG"
		and DB:Get("toastQuickJoinLine1") == "fmt:%name% (%activity%)" and DB:Get("toastQuickJoinLine3") == "none"
		and DB:Get("toastWrap1") and DB:Get("toastQuickJoinWrap2") and not DB:Get("toastWrap2")
		and not DB:Get("toastQuickJoinWrap1") and not DB:Get("toastQuickJoinWrap3") and not DB:Get("toastWrap3")
		and DB:Get("toastSoundOnline") == "lsm:Bell" and DB:Get("toastSoundOffline") == "off"
		and DB:Get("toastSoundQuickJoin") == "lsm:Chime"
		and DB:Get("toastQuickJoinWidth") == 250 and DB:Get("toastQuickJoinStyle") == "blizzard"
		and DB:Get("toastQuickJoinFontFlags2") == "" and DB:Get("toastQuickJoinSize1") == 24
		and DB:Get("toastQuickJoinShowIcon") == false and DB:Get("toastQuickJoinColors").online.g == .5
		and DB:Get("toastLine2") == "character", "custom notification profile round trip")
	for key, bad in pairs({ toastHeight = -5, toastQuickJoin = "wrong", toastSize1 = 0, toastLine2 = "privateNote",
		toastWrap2 = "on", toastQuickJoinWrap3 = 1,
		toastColors = { online = { r = 2, g = .2, b = .3 } }, toastBorder = "broken", toastFontFlags2 = "invalid",
		toastQuickJoinLine1 = "fmt:", toastQuickJoinLine2 = "private", toastSoundFile = "outside.ogg", toastFontFlags = "bad",
		toastQuickJoinWidth = 700, toastQuickJoinDuration = 1, toastQuickJoinSize3 = 29, toastQuickJoinY = 2,
		toastSound = 1, toastQuickJoinSound = "false", toastQuickJoinShowIcon = 1, toastQuickJoinFontFlags2 = "invalid",
		toastQuickJoinStyle = "bad", toastQuickJoinBorder = "lsm:", toastQuickJoinBackground = "bad",
		toastQuickJoinColors = { line1 = { r = .5, g = .6, b = .7, [1] = 2 } }, toastQuickJoinMigrationVersion = "1",
		toastSoundOnline = "lsm:", toastSoundOffline = "song.ogg", toastSoundQuickJoin = "lsm:bad\nname",
		toastBackground = "lsm:", toastLine3 = "fmt:bad\nline" }) do
		local original = saved[key]
		saved[key] = bad
		check(not importData(saved) and DB:Get("toastWidth") == 520 and DB:Get("toastQuickJoinWidth") == 250,
			"reject malformed notification option " .. key)
		saved[key] = original
	end
	saved.toastColors.background = { r = .1, g = .2, b = .3, [4] = "oops" }
	check(not importData(saved) and not DB:Get("toastColors").background, "reject mixed indexed and named toast colors")
	for key in pairs(old) do if key:match("^toast") then old[key] = nil end end
	local legacy = codec:Copy(old)
	legacy.toastFontFlags, legacy.toastFontFlags3, legacy.toastLine1 = "OUTLINE,SLUG", "", "fmt:%game%"
	legacy.toastSoundFile, legacy.toastSoundOnline = "lsm:Bell", "off"
	legacy.toastColors = { line1 = { r = .3, g = .4, b = .5 } }
	local shared = { Style = "blizzard", Width = 400, Height = 120, Border = "thin", Background = "solid", Opacity = 0,
		ShowIcon = false, FontShadow = true, Size1 = 16, Size2 = 17, Size3 = 18, Position = "custom",
		X = .2, Y = .4, Scale = 150, Duration = 15 }
	for suffix, value in pairs(shared) do legacy["toast" .. suffix] = value end
	check(importData(legacy) and DB:Get("toastFontFlags1") == "OUTLINE,SLUG" and DB:Get("toastFontFlags2") == "OUTLINE,SLUG"
		and DB:Get("toastFontFlags3") == "" and DB:Get("toastFontFlags") == nil and DB:Get("toastQuickJoinLine1") == "auto"
		and DB:Get("toastQuickJoinFontFlags1") == "OUTLINE,SLUG" and DB:Get("toastQuickJoinFontFlags3") == "",
		"migrate shared flags only to missing lines and start group formats independently")
	for suffix, value in pairs(shared) do
		check(DB:Get("toastQuickJoin" .. suffix) == value, "import shared toast " .. suffix)
	end
	check(DB:Get("toastSoundFile") == nil and DB:Get("toastSoundQuickJoin") == "off"
		and DB:Get("toastSoundOffline") == "off" and DB:Get("toastSoundOnline") == "off"
		and DB:Get("toastQuickJoinColors").line1 ~= DB:Get("toastColors").line1
		and DB:Get("toastQuickJoinColors").line1.r == .3, "import shared colors and disabled sound without aliasing")
	check(importData(old) and DB:Get("toastQuickJoin") == "blizzard" and DB:Get("toastWidth") == 340
		and DB:Get("toastSoundQuickJoin") == "off" and DB:Get("toastQuickJoinLine2") == "auto"
		and next(DB:Get("toastColors")) == nil and next(DB:Get("toastQuickJoinColors")) == nil,
		"pre-notifications profiles restore defaults")
end

do
	local profile = reset()
	profile.raidShortcuts, profile.quickFilterVisibility = 7, false
	profile.themeSettingsIndependentDefaultsVersion = "1"
	profile.toastColors, profile.toastQuickJoinColors = 8, false
	profile.toastWidth, profile.toastQuickJoinMigrationVersion = 460, "1"
	profile.customGroups.bad = false
	profile.friendGroups["bnet_Smoke#1234"] = { "old", "bad" }
	profile.syncGroupsToNote = true
	DB:Initialize()
	Groups:Initialize()
	Registry:Initialize()
	profile = env.BetterFriendlistDB
	local damaged = profile.startupRecovery
	check(damaged and damaged.raidShortcuts == 7 and damaged.quickFilterVisibility == false,
		"retain malformed local values")
	check(type(profile.raidShortcuts) == "table" and type(profile.quickFilterVisibility) == "table"
		and profile.themeSettingsIndependentDefaultsVersion == 1, "repair before migration and filter startup")
	check(damaged.toastColors == 8 and damaged.toastQuickJoinColors == false and damaged.toastQuickJoinMigrationVersion == "1"
		and not next(profile.toastColors) and not next(profile.toastQuickJoinColors) and profile.toastQuickJoinWidth == 340,
		"repair local toast tables without copying over a reset Quick Join tab")
	check(Groups.groups.old and not Groups.groups.bad and not profile.syncGroupsToNote,
		"keep valid groups and suppress note writes during repair")
	check(damaged.friendGroups["bnet_Smoke#1234"][2] == "bad" and #profile.friendGroups["bnet_Smoke#1234"] == 1,
		"orphan cleanup cannot destroy the original mapping")
	local data = exportedData()
	check(not data.startupRecovery and importData(data) and env.BetterFriendlistDB.startupRecovery == damaged,
		"private recovery data never leaves or changes on import")
	DB:Initialize()
	check(env.BetterFriendlistDB.startupRecovery == damaged, "no repeat repair")
	env.BetterFriendlistDB = { customGroups = 11 }
	DB:Initialize()
	Groups:Initialize()
	check(env.BetterFriendlistDB.startupRecovery.customGroups == 11 and not next(env.BetterFriendlistDB.customGroups),
		"invalid group container cannot stop startup")
	loadProduction("Modules/FriendTags.lua")
	for _, field in ipairs({ "friendGroups", "groupStates", "groupOrder", "builtinGroupOverrides", "defaultFrameWidth",
		"raidToolsGroupOffset", "customQuickFilters", "customSorters", "sorterVisibility", "customFriendTags",
		"friendTagSettings", "friendTagProfiles", "friendCustomTags", "friendBlizzardTags" }) do
		local localProfile = reset()
		localProfile[field] = field == "defaultFrameWidth" and "wide" or 17
		localProfile.syncGroupsToNote = true
		local invalid = localProfile[field]
		local ok = pcall(function()
			DB:Initialize()
			Groups:Initialize()
			Registry:Initialize()
			Groups:GetDisplayOrder(Groups.groups)
			BFL.modules.FriendTags:GetAllTagDefinitions()
			BFL.modules.FriendTags:GetTagIdsForFriend({ type = "bnet", battleTag = "Smoke#1234" }, "row")
		end)
		check(ok and Groups.groups.old and localProfile.startupRecovery and localProfile.startupRecovery[field] == invalid,
			"damaged " .. field .. " broke startup or lost the recovery value")
		if field == "friendGroups" then
			check(not localProfile.syncGroupsToNote and localProfile.startupRecovery.syncGroupsToNote
				and not next(localProfile.friendGroups), "an invalid assignment map allowed note writes after repair")
		else
			check(localProfile.syncGroupsToNote and localProfile.friendGroups["bnet_Smoke#1234"][1] == "old",
				"an unrelated repair changed the valid group assignments")
		end
		check(not exportedData().startupRecovery, "startup repair leaked local data to backups")
	end
	BFL.modules.FriendTags = nil
	env.BetterFriendlistDB = 17
	check(pcall(DB.Initialize, DB) and env.BetterFriendlistDB.startupRecovery.root == 17,
		"an invalid SavedVariables root broke startup or was discarded")
	env.LibStub = function() return { Get = function(n) return n end } end
	DB:Initialize()
	DB:SetNickname("bnet_Sample#1234", "Local")
	check(DB:GetNickname("bnet_Sample#1234") == "Local", "incomplete CustomNames uses local storage")
	env.LibStub = nil
	reset()
end

-- Real serializer output, including Lua 5.1 escaped LF/CR/NUL and all byte values.
local bytes = {}; for index = 0, 255 do bytes[#bytes + 1] = string.char(index) end
local strings = { "Ümlaut 中文 한국어", "quote\" slash\\\n\r\0", table.concat(bytes) }
for _, value in ipairs(strings) do
	local parsed = assert(Settings:DeserializeTable(assert(Settings:SerializeTable({ [17] = value, ["name"] = value, [false] = true }))))
	check(parsed[17] == value and parsed.name == value and parsed[false] == true, "serializer strings must roundtrip losslessly")
end
local literal = assert(Settings:DeserializeTable([[{ legacy="a\000b\255\n\r\"\\", number=-1.25e+3, [2]=0xFF, flag=false, empty=nil }]]))
check(literal.legacy == "a\0b\255\n\r\"\\" and literal.number == -1250 and literal[2] == 255 and literal.flag == false, "historical Lua literals remain readable")
for _, source in ipairs({
	"(function() while true do end end)()", "{x=(function() _G.profileOwned=true return 1 end)()}",
	"{x=error('must not execute')}", "{x=1+2}", "{x=1,x=2}", "{[{}]=1}", "{[nil]=1}",
	"{x=1e999}", "{x='unterminated}", "{x='bad\\999'}", "{};while true do end", "false",
}) do check(Settings:DeserializeTable(source) == nil, "reject executable/malformed input: " .. source) end
check(env.profileOwned == nil and _G.profileOwned == nil, "input has no executable side effect")
local maxBytes, maxNodes = codec.MAX_BYTES, codec.MAX_NODES
codec.MAX_BYTES = 64
check(Settings:DeserializeTable("{" .. string.rep(" ", 64) .. "}") == nil, "reject oversized decoded text")
codec.MAX_BYTES = maxBytes
codec.MAX_NODES = 10
check(Settings:DeserializeTable("{1,2,3,4,5,6,7,8,9,10,11}") == nil, "bound pathological field counts")
codec.MAX_NODES = maxNodes
check(Settings:DeserializeTable(string.rep("{x=", 42) .. "0" .. string.rep("}", 42)) == nil, "bound input nesting")

local sparse = { knownFriendUIDs = { ["wow_Old-Realm"] = true },
	recentlyAddedTimestamps = { ["wow_Recent-Realm"] = 123456 },
	showWelcomeMessage = false, enableSmoothScrolling = false }
env.BetterFriendlistDB = sparse
DB:Initialize()
local migrated = env.BetterFriendlistDB
check(rawget(migrated, "enableSmoothScrolling") == nil and migrated.enableSmoothScrolling == false,
	"the live profile resolves omitted scalar defaults")
check(rawget(migrated, "showWelcomeMessage") == false and DB:Get("showWelcomeMessage") == false,
	"an explicit false override survives the sparse migration")
check(migrated.knownFriendUIDs["wow_Old-Realm"] == true and migrated.knownFriendUIDs["wow_Recent-Realm"] == 123456
	and migrated.recentlyAddedTimestamps == nil, "old and recent contact history share a single index")
local historyBackup = exportedData()
check(historyBackup.knownFriendUIDs["wow_Recent-Realm"] == true
	and historyBackup.recentlyAddedTimestamps["wow_Recent-Realm"] == 123456,
	"version-3 exports retain the two backwards-compatible fields")
check(importData(historyBackup) and migrated.knownFriendUIDs["wow_Recent-Realm"] == 123456
	and migrated.recentlyAddedTimestamps == nil, "import restores the shared history index")
DB:Set("showWelcomeMessage", true)
check(rawget(migrated, "showWelcomeMessage") == nil and migrated.showWelcomeMessage,
	"reverting a setting removes its physical override")
local db = reset()
check(DB:Get("foreverGamepadEnabled") == nil, "A new database does not add the internal Gamepad preference")
for _, enabled in ipairs({ true, false }) do
	DB:Set("foreverGamepadEnabled", enabled)
	DB:Initialize()
	check(DB:Get("foreverGamepadEnabled") == enabled, "Database initialization preserves an existing Gamepad preference")
end
db = reset()
check(db.enableSmoothScrolling == false, "upgrading a profile defaults to immediate scrolling")
local scrollDefaults = exportedData()
scrollDefaults.enableSmoothScrolling = nil
db.enableSmoothScrolling = true
check(importData(scrollDefaults) and db.enableSmoothScrolling == false, "older full backups restore the immediate-scroll default")
scrollDefaults.enableSmoothScrolling = true
local scrollApplications = 0
BFL.modules.FriendsList = { ApplyScrollInterpolation = function() scrollApplications = scrollApplications + 1 end }
check(importData(scrollDefaults) and db.enableSmoothScrolling == true and scrollApplications == 1,
	"explicit opt-in in a full backup is applied to the running friend list")
BFL.modules.FriendsList = nil
local exported = exportedData()
for key in pairs(codec.LOCAL_KEYS) do check(exported[key] == nil, "exclude installation-local " .. key) end
db.contactMemory.contacts["bnet:Smoke#1234"] = { privateNote = "private note" }
db.noteBackup = { ["Smoke#1234"] = { originalNote = "old note", accountName = "Real Name", battleTag = "Smoke#1234", isBNet = true } }
db.GlobalFriends = { Alliance = { ["Friend-SmokeRealm"] = { notes = "global note" } }, Horde = {} }
exported = exportedData()
check(exported.contactMemory.contacts["bnet:Smoke#1234"].privateNote == "private note", "full backup retains private notes")
check(exported.noteBackup["Smoke#1234"].accountName == "Real Name", "full backup retains note backup identities")
check(exported.GlobalFriends.Alliance["Friend-SmokeRealm"].notes == "global note", "full backup retains global friend notes")
local locals = {}; for key in pairs(codec.LOCAL_KEYS) do locals[key] = db[key]; exported[key] = "foreign local state" end
exported.unknownFutureSetting = { value = "preserve future settings" }
exported.groupOrder = { "favorites", "old", "ruleset:INVALID", "tag:custom:empty", "ruleset:PVP", "ruleset:PVP", "nogroup", "missing" }
exported.builtinGroupOverrides = { ["ruleset:PVP"] = { name = "My PvP group" } }
exported.highestGroupOnly, exported.enableRulesetGroups = true, true
exported.friendTimeOffsets = { ["bnet:Legacy#1234"] = 345, ["bnet:Berlin#1234"] = 60 }
exported.friendTimeZones = { ["bnet:Berlin#1234"] = { kind = "zone", id = "Europe/Berlin" },
	["bnet:Difference#1234"] = { kind = "offset", minutes = 330, mode = "difference" } }
check(importData(exported), "valid full backup imports")
local imported = env.BetterFriendlistDB
check(imported.friendTimeOffsets == nil and imported.friendTimeZones["bnet:Legacy#1234"].minutes == 345,
	"old clock offsets migrate under the same contact key")
check(imported.friendTimeZones["bnet:Berlin#1234"].id == "Europe/Berlin"
	and imported.friendTimeZones["bnet:Difference#1234"].mode == "difference",
	"clock zones win over old offsets and preserve the chosen input mode")
check(table.concat(imported.groupOrder, ",") == "favorites,old,tag:custom:empty,ruleset:PVP,nogroup",
	"ranked dynamic groups round-trip without requiring a currently enabled group")
check(imported.highestGroupOnly and imported.enableRulesetGroups
	and imported.builtinGroupOverrides["ruleset:PVP"].name == "My PvP group", "group toggles and names round-trip")
for key in pairs(codec.LOCAL_KEYS) do check(db[key] == locals[key], "preserve destination local reference " .. key) end
check(db.unknownFutureSetting.value == "preserve future settings", "preserve unknown future data-only settings")
check(Groups.groups.old.color.r == .1 and Groups.groups.old.color.a == .4 and Groups.groups.old.countColor.r == .2 and Groups.groups.old.arrowColor.r == .3, "preserve independent colors and alpha")
check(Groups.groups.old.collapsed and Groups.groups.old.order == 2, "preserve collapse and explicit order")

-- The same backup format preserves both verified Title Friend group keys and
-- old numeric assignments whose owner can no longer be proven.
db.friendGroups.bnet_title_0123456789abcdef = { "old" }
db.friendGroups.bnet_150 = { "old" }
check(Settings:ImportSettings(assert(Settings:ExportSettings())), "Title Friend group keys survive backup import")
check(env.BetterFriendlistDB.friendGroups.bnet_title_0123456789abcdef[1] == "old", "preserve confirmed note-based assignment")
check(env.BetterFriendlistDB.friendGroups.bnet_150[1] == "old", "preserve unmatched numeric assignment")

-- Real editor/registry APIs create a supported depth-five filter; export/import
-- must preserve both its AST and visible filtering behavior.
reset()
local id = Registry:CreateCustomQuickFilter()
local ast = { type = "condition", field = "online", op = "is", value = true }
for _ = 1, 4 do ast = { type = "group", op = "AND", children = { ast } } end
check(Registry:UpdateCustomQuickFilter(id, { name = "Nested online only", ast = ast }), "save supported nested filter")
check(not Registry:EvaluateQuickFilter(id, { type = "wow", connected = false }), "nested filter excludes offline before export")
local recentResets = 0
BFL.modules.RecentlyAdded = { ResetTracking = function() recentResets = recentResets + 1 end }
local nicknameVersion = BFL.NicknameCacheVersion or 0
check(Settings:ImportSettings(assert(Settings:ExportSettings())), "normal exported profile imports")
check(recentResets == 1, "profile import must clear pending friend confirmations")
BFL.modules.RecentlyAdded = nil
check((BFL.NicknameCacheVersion or 0) > nicknameVersion, "import must invalidate cached nicknames")
check(not Registry:EvaluateQuickFilter(id, { type = "wow", connected = false }), "nested filter still excludes offline after import")
check(Registry:EvaluateQuickFilter(id, { type = "wow", connected = true }), "nested filter retains online matches")

-- Invalid shapes, versions, references and transports cannot touch live state.
db = reset()
local dbRef, groupsRef, assignmentsRef = db, db.customGroups, db.friendGroups
local function rejected(source, expected)
	local ok, err = Settings:ImportSettings(hex(source))
	check(not ok and (expected == nil or err == expected), "invalid profile returns a useful error")
	check(env.BetterFriendlistDB == dbRef and db.customGroups == groupsRef and db.friendGroups == assignmentsRef and db.customGroups.old.name == "Existing group", "failed import preserves original DB references")
end
rejected("{exportVersion=3}", "ERROR_EXPORT_STRUCTURE")
rejected("{exportVersion=3,customGroups=false,friendGroups={}}", "ERROR_EXPORT_STRUCTURE")
rejected("{exportVersion=3,customGroups={},friendGroups={},friendTimeZones={bad={kind='zone',id='../Invalid'}}}", "ERROR_EXPORT_STRUCTURE")
rejected("{exportVersion=3,customGroups={},friendGroups={},friendTimeOffsets={bad=999}}", "ERROR_EXPORT_STRUCTURE")
rejected("{customGroups={broken=false},friendGroups={}}", "ERROR_EXPORT_STRUCTURE")
rejected("{version='2',customGroups={},friendGroups={}}", "ERROR_IMPORT_VERSION")
rejected("{exportVersion=4,customGroups={},friendGroups={}}", "ERROR_IMPORT_VERSION")
rejected("{exportVersion='3',customGroups={},friendGroups={}}", "ERROR_IMPORT_VERSION")
rejected("{customGroups={favorites={name='reserved'}},friendGroups={}}", "ERROR_EXPORT_STRUCTURE")
local corrupt = exportedData(); corrupt.groupStates = false
check(not importData(corrupt), "reject corrupt group state type")
corrupt = exportedData(); corrupt.friendGroups["bnet_Smoke#1234"] = { false }
check(not importData(corrupt), "reject corrupt group assignment element")
corrupt = exportedData(); corrupt.groupColors.old.r = "red"
check(not importData(corrupt), "reject corrupt color component")
for _, transport in ipairs({ "BFL1:7", "BFL1:zz", "BFL7:e30=", "BFL3:e=30", "BFL3:abcd=", "BFL3:***=" }) do
	check(not Settings:ImportSettings(transport), "reject invalid transport " .. transport)
end

-- Older full profiles receive new defaults and the existing supported migration.
local old = exportedData()
old.customQuickFilters, old.customSorters, old.groupStates, old.friendTagSettings, old.nameFormatPreset = nil, nil, nil, nil, nil
old.nameDisplayFormat, old.primarySort, old.secondarySort = "%nickname%", "activity", "activity"
old.raidToolsSortMode, old.raidToolsGroupOffset, old.version = "meter", 2, "2.3.0"
old.GlobalFriends = { Alliance = { ["OldRealm - Owner"] = { OldFriend = { notes = "legacy global note", guid = "old-guid" } } } }
old.globalFriendsMigrated, old.fontFlagsMigratedToPerFont, old.fontUseSlugRendering = nil, nil, false
old.fontOutlineFriendName = "OUTLINE,SLUG"
check(importData(old), "legitimate older full profile imports with defaults")
check(type(db.customQuickFilters) == "table" and type(db.groupStates) == "table" and db.friendTagSettings.enabled, "fill newer defaults before refresh")
check(db.nameFormatPreset == "nickname" and db.primarySort == "status" and db.secondarySort == "name", "migrate older naming and removed sort modes")
check(db.raidToolsSortMode == "tmrh" and db.raidToolsBalanceDps and db.raidToolsPreserveGroups[2], "migrate older raid settings")
check(db.version == "2.3.0", "retain source version for future version migrations")
check(db.GlobalFriends.Alliance["OldFriend-OldRealm"].notes == "legacy global note" and db.globalFriendsMigrated, "flatten legacy global friend storage before synchronization")
check(db.fontOutlineFriendName == "OUTLINE" and db.fontFlagsMigratedToPerFont and db.fontUseSlugRendering == nil, "migrate old per-font rendering flags before refresh")

reset()
local legacy = { customGroups = { raid = { name = "Raid", color = { r = .1, g = .2, b = .3, a = .5 } } }, friendGroups = { ["bnet_Smoke#1234"] = { "raid", "missing", "favorites", "raid" } } }
check(importData(legacy), "V1 backup imports")
check(Groups.groups.raid.color.r == .1 and Groups.groups.raid.color.a == .5 and Groups.groups.raid.countColor.r == .1, "V1 stored custom color becomes effective")
check(#env.BetterFriendlistDB.friendGroups["bnet_Smoke#1234"] == 1, "remove ghost, built-in and duplicate assignments")
legacy.version, legacy.nameDisplayFormat, legacy.windowScale = 2, "%battletag%", 1.25
legacy.enableElvUISkin = true
check(importData(legacy), "V2 backup imports")
check(env.BetterFriendlistDB.nameFormatPreset == "battletag" and env.BetterFriendlistDB.windowScale == 1.25, "V2 settings and name migration apply")
check(env.BetterFriendlistDB.theme == "elvui", "V2 legacy ElvUI preference overrides destination theme")

DB:Set("nameFormatPreset", "default")
DB:Initialize()
check(DB:Get("nameFormatPreset") == "default", "reload resurrected an imported legacy format")

-- Geometry is consumed later when the main window opens, not necessarily by
-- the import refresh. Exercise those real deferred consumers after rejection.
reset()
loadProduction("Modules/FrameSettings.lua")
local frameSettings, measured, anchored = BFL.modules.FrameSettings, nil, nil
frameSettings.db = env.BetterFriendlistDB
BFL.MainFrame = {
	GetWidth = function() return measured and measured[1] or 0 end,
	GetHeight = function() return measured and measured[2] or 0 end,
	SetSize = function(_, width, height) measured = { width, height } end,
	ClearAllPoints = function() end,
	SetPoint = function(_, point, _, relativePoint, x, y) anchored = { point, relativePoint, x, y } end,
}
local originalSizes, originalPositions = frameSettings.db.mainFrameSize, frameSettings.db.mainFramePosition
for _, malformed in ipairs({
	{ mainFrameSize = { Default = 1 } },
	{ mainFrameSize = { RetailModern = { width = "410", height = 675 } } },
	{ mainFrameSize = { Default = { width = 410 } } },
	{ mainFramePosition = { Shared = 1 } },
	{ mainFramePosition = { Shared = { point = "TOP", x = {} } } },
	{ mainFramePosition = { Default = { point = "INVALID" } } },
	{ mainFramePosition = { Shared = { point = "CENTER", relativePoint = false } } },
	{ settingsCenterWindow = { width = 0, height = 700 } },
	{ changelogWindowSize = { width = 600, height = 500, x = {} } },
}) do
	local geometry = exportedData()
	for key, value in pairs(malformed) do geometry[key] = value end
	check(not importData(geometry), "reject malformed geometry before deferred frame use")
	check(frameSettings.db.mainFrameSize == originalSizes and frameSettings.db.mainFramePosition == originalPositions, "rejected geometry preserves live map references")
end
frameSettings:ApplySize(); frameSettings:ApplyPosition()
check(measured[1] == 415 and measured[2] == 570 and anchored[1] == "CENTER", "real FrameSettings remains usable after rejected geometry")
local geometry = exportedData()
geometry.friendsFrameStyle = "legacy"
geometry.mainFrameSize = { Default = { width = 501.2, height = 601.4 }, RetailModern = { width = 410.25, height = 675.75 } }
geometry.mainFramePosition = { Default = { point = "TOPLEFT", relativePoint = "BOTTOMRIGHT", x = 12.5, y = -3 }, RetailModern = { point = "CENTER", x = 7, y = 8 } }
check(importData(geometry), "valid old per-layout positions and current sizes import")
frameSettings:ApplySize(); frameSettings:ApplyPosition()
check(measured[1] == 501 and measured[2] == 601, "real Legacy sizing consumes imported dimensions safely")
check(anchored[1] == "TOPLEFT" and anchored[2] == "BOTTOMRIGHT" and anchored[3] == 12.5 and anchored[4] == -3, "real position consumer uses migrated imported anchors")
check(frameSettings.db.mainFrameSize.RetailModern.width == 410.25 and frameSettings.db.mainFramePosition.Default == nil, "preserve Modern fractional sizes and finish shared-position migration")
BFL.MainFrame = nil

-- A late consumer failure restores original nested references, loaded groups,
-- filters and pending note work; successful imports invoke the commit hook once.
db = reset()
local localJournal, oldGroup = db.noteSyncPendingWrites, Groups.groups.old
local hookCalls, failureCalls = 0, 0
local canceledConfirmations, originalCancel = 0, Settings.InvalidatePendingNoteSyncConfirmation
Settings.InvalidatePendingNoteSyncConfirmation = function() canceledConfirmations = canceledConfirmations + 1 end
BFL.modules.NoteSync = { isImporting = false, OnDatabaseImported = function()
	check(canceledConfirmations == 1, "invalidate stale enable confirmation before scheduling imported sync")
	hookCalls = hookCalls + 1
end }
BFL.FriendsUI = { RefreshModernConfigurationLayout = function()
	check(BFL.modules.NoteSync.isImporting, "note writes suspended during refresh/rollback")
	failureCalls = failureCalls + 1; if failureCalls == 1 then error("late UI refresh failure") end
end }
local incoming = exportedData(); incoming.customGroups = { new = { name = "New group" } }; incoming.friendGroups = {}
local oldCustom, oldAssignments = db.customGroups, db.friendGroups
local success, err = importData(incoming)
check(not success and err == "ERROR_IMPORT_APPLY", "late consumer failure returns rollback error")
check(db.customGroups == oldCustom and db.friendGroups == oldAssignments and Groups.groups.old == oldGroup and Groups.groups.new == nil, "rollback restores original DB and group references")
check(db.noteSyncPendingWrites == localJournal and hookCalls == 0 and not BFL.modules.NoteSync.isImporting, "rollback preserves pending local work and import guard")
check(canceledConfirmations == 0, "failed imports preserve the prior valid enable confirmation")
do
	local applied = 0
	BFL.modules.Notifications = { ApplySettings = function()
		applied = applied + 1
		if applied == 1 then error("notification observer failed") end
		check(db.customGroups == oldCustom, "notification rollback saw the wrong profile")
	end }
	local handled, result, failure = pcall(importData, incoming)
	check(handled and not result and failure == "ERROR_IMPORT_APPLY", "notification failure escaped profile rollback")
	check(applied == 2 and db.customGroups == oldCustom and db.friendGroups == oldAssignments and Groups.groups.old == oldGroup,
		"notification failure did not restore the old settings and observers")
	check(db.noteSyncPendingWrites == localJournal and not BFL.modules.NoteSync.isImporting and hookCalls == 0
		and canceledConfirmations == 0, "notification failure stranded note sync or committed pending work")
	BFL.modules.Notifications = nil
end
check(importData(incoming) and hookCalls == 1, "only a successful transaction calls note-sync import hook")
check(canceledConfirmations == 1, "successful imports invalidate stale enable intent once")
Settings.InvalidatePendingNoteSyncConfirmation = originalCancel

reset()
db = env.BetterFriendlistDB
db.unknownCycle = {}; db.unknownCycle.self = db.unknownCycle
check(Settings:ExportSettings() == nil, "cyclic nonlocal graph fails export without recursive copy")
db.unknownCycle = nil; db.knownCharacters.self = db.knownCharacters
check(Settings:ExportSettings() ~= nil, "excluded local graph is never copied or serialized")
BFL.Base64Encode = nativeEncode
reset()
check(Settings:ImportSettings(assert(Settings:ExportSettings())), "production Base64 fallback transport roundtrips a complete profile")

-- Both Guild Broker color pickers save positional RGB values. Those settings
-- must survive a full Retail/Forever backup without changing their shape.
local guildColorKeys = { "guildBrokerNicknameColor", "guildBrokerRankColor", "guildBrokerZoneColor", "guildBrokerNoteColor", "guildBrokerOfficerNoteColor" }
db = reset()
for _, key in ipairs(guildColorKeys) do db[key] = { .25, .5, .75 } end
local guildBackup = assert(Settings:ExportSettings())
db = reset()
check(Settings:ImportSettings(guildBackup), "full backup with all custom Guild Broker colors imports")
for _, key in ipairs(guildColorKeys) do
	check(db[key][1] == .25 and db[key][2] == .5 and db[key][3] == .75 and db[key].r == nil, "preserve positional " .. key)
end
for _, key in ipairs(guildColorKeys) do
	for _, color in ipairs({ { .2, .3 }, { "red", .3, .4 }, { -.1, .3, .4 }, { .2, 1.1, .4 }, { .2, .3, .4, false }, { r = .2, g = .3, b = .4 } }) do
		local invalid = exportedData(); invalid[key] = color
		local original = db[key]
		check(not importData(invalid) and db[key] == original, "reject malformed " .. key .. " without replacing live data")
	end
end

-- Global Sync is game-local. Full restore is allowed only when a new backup
-- positively identifies the same running flavor; old strings remain importable.
local flavorFlags = { "IsForever", "IsMainline", "IsRetail", "IsClassic", "IsClassicEra", "IsTBCClassic", "IsWrathClassic", "IsCataClassic", "IsMoPClassic" }
local function flavor(name, channel)
	for _, key in ipairs(flavorFlags) do BFL[key] = false end
	if name == "retail" or name == "forever" then BFL.IsMainline, BFL.IsRetail = true, true end
	if name == "forever" then BFL.IsForever = true end
	local classic = { ["classic-era"] = "IsClassicEra", ["classic-tbc"] = "IsTBCClassic", ["classic-wrath"] = "IsWrathClassic", ["classic-cata"] = "IsCataClassic", ["classic-mists"] = "IsMoPClassic" }
	if classic[name] then BFL.IsClassic, BFL[classic[name]] = true, true end
	env.IsBetaBuild = function() return channel == "beta" end
	env.IsPublicTestClient = function() return channel == "beta" or channel == "test" end
end
local flavorNames = { "retail", "forever", "classic-era", "classic-tbc", "classic-wrath", "classic-cata", "classic-mists" }
local backups = {}
BFL.L.IMPORT_KEEP, BFL.L.IMPORT_OVERWRITE = "%s keep %d", "%s replace %d -> %d"
do
	local transfer = Settings.ProfileTransfer
	flavor("retail"); db = reset()
	check(not transfer.PreviewImport(Settings, "invalid"), "Bad transport is rejected before confirmation")
	local original = db.customGroups
	local legacy = hex(assert(Settings:SerializeTable({ customGroups = {}, friendGroups = {}, version = 1 })))
	local review = assert(transfer.PreviewImport(Settings, legacy))
	check(review.replace[1] and not review.replace[2] and not review.replace[3] and not review.replace[5], "Legacy preview limits scope to groups")
	local full = assert(Settings:ExportSettings())
	local contacts = db.contactMemory.contacts
	contacts.test = { privateNote = "hidden-text" }
	local preview = assert(transfer.PreviewImport(Settings, full))
	check(preview.before[3] == 1 and preview.after[3] == 0 and not preview.text:find("hidden-text", 1, true), "Preview only exposes private note counts")
	check(db.customGroups == original and contacts.test.privateNote == "hidden-text", "Dropping the preview leaves the profile untouched")
	contacts.other = { privateNote = "new note" }
	local ok, _, changed = transfer.ImportSettings(Settings, full, preview)
	check(not ok and changed.before[3] == 2 and db.customGroups == original, "Stale counts require review again")
	check(transfer.ImportSettings(Settings, full, changed) and not db.contactMemory.contacts.other, "Confirm the current scope")
end
do
	flavor("retail"); db = reset()
	local backup = assert(Settings:ExportSettings())
	local preview = assert(Settings.ProfileTransfer.PreviewImport(Settings, backup))
	local busy, pending = true, 0
	BFL.NoteCleanupWizard = { IsBusy = function() return busy, pending end }
	local ok, err = Settings.ProfileTransfer.ImportSettings(Settings, backup, preview)
	check(not ok and err == "ERROR_IMPORT_NOTE_OPERATION", "cleanup started after preview but the import still committed")
	local notes = { ["Friend-Realm"] = { isBNet = false, originalNote = "original" } }
	db.noteBackup, pending = notes, 1
	ok, err = Settings:ImportSettings(backup)
	check(not ok and err == "ERROR_IMPORT_NOTE_OPERATION" and db.noteBackup == notes,
		"profile import removed a recovery copy while a native note write was unconfirmed")
	busy, pending = false, 0
	check(Settings:ImportSettings(backup) and not db.noteBackup, "import stayed blocked after the note operation finished")
	BFL.NoteCleanupWizard = nil
end
do
	flavor("retail"); db = reset()
	local unmasked = assert(Settings:ExportSettings())
	db.streamerModeActive = true
	local masked = assert(Settings:ExportSettings())
	db.streamerModeActive = false
	local refresh, hasQuickJoin = BFL.ForceRefreshFriendsList, BFL.HasQuickJoin
	BFL.Modules, env.SlashCmdList = BFL.modules, {}
	loadProduction("Modules/StreamerMode.lua")
	loadProduction("Modules/QuickJoin.lua")
	local quick = BFL.modules.QuickJoin
	local hovers, allies, renders = {}, 0, 0
	BFL.HideMaskedFriendTooltip = function() hovers[#hovers + 1] = tostring(db.streamerModeActive) end
	BFL.modules.RecentAllies = { OnStreamerModeChanged = function() allies = allies + 1 end }
	BFL.ForceRefreshFriendsList = function() renders = renders + 1 end
	quick.entriesCache, quick.relationshipCache.member = { "Private name" }, "Private name"
	check(Settings:ImportSettings(masked) and db.streamerModeActive, "profile enables Streamer Mode")
	check(hovers[1] == "true" and allies == 1 and not quick.entriesCache and not next(quick.relationshipCache),
		"profile activation left an old tooltip, Recent Allies or Quick Join names visible")
	check(Settings:ImportSettings(masked) and #hovers == 1 and renders == 2,
		"an unchanged mode should refresh the roster once without dismissing another hover")
	BFL.modules.ContactMemory = { OnProfileChanged = function()
		quick.entriesCache = { "Private during import" }
		error("late observer failure")
	end }
	check(not Settings:ImportSettings(unmasked) and db.streamerModeActive, "rollback restores Streamer Mode")
	check(table.concat(hovers, ",") == "true,false,true" and allies == 3 and not quick.entriesCache and renders == 4,
		"rollback left unmasked names or skipped the restored roster")
	BFL.modules.ContactMemory = nil
	check(Settings:ImportSettings(unmasked) and not db.streamerModeActive and hovers[4] == "false" and renders == 5,
		"restoring the default also refreshes privacy once")
	BFL.modules.StreamerMode, BFL.modules.QuickJoin, BFL.modules.RecentAllies = nil, nil, nil
	BFL.Modules, BFL.StreamerMode, BFL.HideMaskedFriendTooltip = nil, nil, nil
	env.SlashCmdList = nil
	BFL.ForceRefreshFriendsList, BFL.HasQuickJoin = refresh, hasQuickJoin
end
for _, name in ipairs(flavorNames) do
	flavor(name); db = reset()
	db.GlobalFriends = { Alliance = { [name] = { notes = "source note", deleted = true, deletedTime = 42 } }, Horde = {} }
	db.globalFriendsMigrated, db.enableGlobalSync, db.enableGlobalSyncDeletion = true, true, true
	db.exportFlavor = "spoofedSavedVariable"
	backups[name] = assert(Settings:ExportSettings())
	check(exportedData().exportFlavor == name, "export derives " .. name .. " from runtime instead of SavedVariables")
end
for _, destination in ipairs(flavorNames) do
	for _, source in ipairs(flavorNames) do
		flavor(destination); db = reset()
		db.GlobalFriends = { Alliance = {}, Horde = { destination = { notes = "keep destination", deleted = false } } }
		db.globalFriendsMigrated, db.enableGlobalSync, db.enableGlobalSyncDeletion = true, false, false
		local localFriends = db.GlobalFriends
		local impact = assert(Settings.ProfileTransfer.PreviewImport(Settings, backups[source]))
		check(impact.replace[5] == (source == destination) and impact.before[5] == 1 and impact.after[5] == 1
			and db.GlobalFriends == localFriends, "Sync preview matches flavor without applying")
		check(Settings:ImportSettings(backups[source]), source .. " profile imports in " .. destination)
		if source == destination then
			check(db.GlobalFriends ~= localFriends and db.GlobalFriends.Alliance[source].notes == "source note"
				and db.GlobalFriends.Alliance[source].deletedTime == 42 and db.enableGlobalSync and db.enableGlobalSyncDeletion,
				"same-flavor full restore retains friend records/tombstones/options")
		else
			check(db.GlobalFriends == localFriends and db.GlobalFriends.Horde.destination.notes == "keep destination"
				and db.globalFriendsMigrated and not db.enableGlobalSync and not db.enableGlobalSyncDeletion,
				"cross-flavor import preserves the exact destination graph and options")
		end
		check(db.exportFlavor == nil, "transport flavor metadata is never installed as a setting")
	end
end

do
	flavor("retail"); db = reset()
	local function timer(_, callback)
		return { callback = callback, Cancel = function(self) self.cancelled = true end }
	end
	BFL.Modules = BFL.modules
	BFL.CanUseWoWFriendList = function() return true end
	local adds = 0
	BFL.AddFriend = function() adds = adds + 1; return true end
	env.C_Timer = { NewTicker = timer, NewTimer = timer }
	env.time = function() return 100 end
	loadProduction("Modules/GlobalSync.lua")
	local sync = BFL.modules.GlobalSync
	local key = "Same-Realm"
	db.GlobalFriends = { Alliance = { [key] = { notes = "new" } } }
	db.globalFriendsMigrated, db.enableGlobalSync = true, true
	local backup = assert(Settings:ExportSettings())
	local old = { notes = "old" }
	db.GlobalFriends = { Alliance = { [key] = old } }
	sync.pendingRestores, sync.attemptedAdds = { [old] = true }, { ["Old-Realm"] = {} }
	sync:OnFriendListUpdate()
	sync:ProcessAddQueue({ { key = key, name = "Same", faction = "Alliance" } })
	local update, ticker = assert(sync.updateTimer), assert(sync.addQueueTicker)
	check(Settings:ImportSettings(backups.forever) and sync.updateTimer == update and sync.addQueueTicker == ticker,
		"cross-flavor restore cancelled work for an unchanged Global Sync database")
	BFL.FriendsUI = { RefreshModernConfigurationLayout = function() error("refresh failed") end }
	check(not Settings:ImportSettings(backup) and not update.cancelled and not ticker.cancelled,
		"failed restore cancelled the original Global Sync queue")
	BFL.FriendsUI = nil
	local cancel = sync.CancelSync
	sync.CancelSync = function() error("timer cancellation failed") end
	BFL.modules.NoteSync = { isImporting = false }
	local handled, result = pcall(Settings.ImportSettings, Settings, backup)
	check(handled and not result and db.GlobalFriends.Alliance[key] == old and not BFL.modules.NoteSync.isImporting,
		"Global Sync cancellation failure stranded note sync or committed the replacement profile")
	sync.CancelSync, BFL.modules.NoteSync = cancel, nil
	check(Settings:ImportSettings(backup) and db.GlobalFriends.Alliance[key].notes == "new", "replace the same-flavor database")
	ticker.callback(ticker)
	check(adds == 0 and update.cancelled and ticker.cancelled and not sync.processingQueue,
		"a pre-import Global Sync queue acted on the replacement database")
	check(not next(sync.pendingRestores) and not next(sync.attemptedAdds), "old sync retries survived a same-flavor restore")
	sync:CancelSync()
	BFL.modules.GlobalSync, BFL.GlobalSync, BFL.Modules, BFL.CanUseWoWFriendList, BFL.AddFriend = nil, nil, nil, nil, nil
	env.C_Timer, env.time = nil, nil
end

flavor("retail"); db = reset()
db.contactMemory.contacts["bnet:Cross#1234"] = { privateNote = "portable private note" }
db.noteBackup = { ["Cross#1234"] = { isBNet = true, battleTag = "Cross#1234", originalNote = "portable recovery note" } }
db.windowScale = 1.25
local crossPrivate = assert(Settings:ExportSettings())
flavor("forever"); db = reset()
db.GlobalFriends = { Alliance = {}, Horde = {} }; local destinationGlobal = db.GlobalFriends
check(Settings:ImportSettings(crossPrivate) and db.windowScale == 1.25 and db.GlobalFriends == destinationGlobal,
	"Retail-to-Forever still transfers normal settings while preserving Global Sync")
check(db.contactMemory.contacts["bnet:Cross#1234"].privateNote == "portable private note"
	and db.noteBackup["Cross#1234"].originalNote == "portable recovery note", "cross-flavor full backup still includes the requested private notes/recovery data")

flavor("retail"); db = reset()
local unmarked = exportedData()
unmarked.exportFlavor = nil
unmarked.GlobalFriends = { Alliance = { foreign = { notes = "must not transfer" } } }
unmarked.globalFriendsMigrated, unmarked.enableGlobalSync, unmarked.enableGlobalSyncDeletion = true, true, true
db.GlobalFriends = { Horde = { localFriend = { notes = "local recovery" } } }
db.globalFriendsMigrated, db.enableGlobalSync, db.enableGlobalSyncDeletion = false, false, false
local localFriends = db.GlobalFriends
check(importData(unmarked), "old unmarked V3 backup remains importable")
check(db.GlobalFriends == localFriends and db.globalFriendsMigrated == false and not db.enableGlobalSync
	and not db.enableGlobalSyncDeletion, "unmarked backup cannot overwrite or migrate destination Global Sync")
unmarked.exportFlavor, unmarked.GlobalFriends = "forever", "foreign shape is ignored"
check(importData(unmarked) and db.GlobalFriends == localFriends, "foreign Global Sync shape is never consumed by the destination")
unmarked.exportFlavor = "retail"
check(not importData(unmarked) and db.GlobalFriends == localFriends, "matching flavor still validates its Global Sync schema atomically")
unmarked.GlobalFriends, unmarked.globalFriendsMigrated = {}, "invalid marker"
check(not importData(unmarked), "matching flavor validates migration marker before mutation")
unmarked.exportFlavor = true
check(not importData(unmarked), "reject invalid flavor metadata type")
unmarked.exportFlavor, unmarked.globalFriendsMigrated = nil, true
check(importData({ version = 2, customGroups = {}, friendGroups = {}, enableGlobalSync = true, enableGlobalSyncDeletion = true }), "legacy V2 backup remains importable")
check(db.GlobalFriends == localFriends and not db.enableGlobalSync and not db.enableGlobalSyncDeletion, "legacy V2 preserves local Global Sync options")
db.GlobalFriends, db.globalFriendsMigrated = nil, nil
check(importData(unmarked) and db.GlobalFriends == nil and db.globalFriendsMigrated == nil, "unmarked backup preserves a destination with no stored Global Sync graph")

for _, channel in ipairs({ "beta", "test" }) do
	flavor("retail", channel); db = reset()
	local testBackup = assert(Settings:ExportSettings())
	check(exportedData().exportFlavor == "retail:" .. channel, "test/beta exports identify their channel")
	flavor("retail"); db = reset(); db.GlobalFriends = { Horde = {} }; localFriends = db.GlobalFriends
	check(Settings:ImportSettings(testBackup) and db.GlobalFriends == localFriends, "test/beta state never replaces production Global Sync")
end
flavor("retail"); db = reset()
env.IsBetaBuild = function() error("build state unavailable") end
check(codec:GetCurrentFlavor() == nil, "unknown build state never grants flavor restore authority")
localFriends = db.GlobalFriends
unmarked.exportFlavor = "retail"
check(importData(unmarked) and db.GlobalFriends == localFriends, "unavailable build state keeps the destination Global Sync graph")
env.IsBetaBuild, env.IsPublicTestClient = nil, nil
flavor("unknown")
check(codec:GetCurrentFlavor() == nil, "unknown client family never guesses Retail")
flavor("retail")
-- Numeric account IDs are not durable private-note identities. Only the
-- archive crosses a full backup boundary, never a lookup against the next ID.
do
	local function oldNotes(version)
		return { version = version, enabled = false, contacts = {
			["bnet:17"] = { privateNote = "old private text", displayName = "Old name", firstSeen = 123, tags = { sale = true } },
			["bnet:21"] = { privateNote = "second text" },
			["bnet:Stable#1234"] = { privateNote = "stable note" },
			["player:Stable-Realm"] = { privateNote = "character note" },
		} }
	end
	local function verify(store)
		check(store.version == 2 and #store.archivedNotes == 2, "both numeric notes archived")
		check(not store.contacts["bnet:21"] and store.contacts["bnet:17"].tags.sale
			and not store.contacts["bnet:17"].privateNote, "leave tags available for their own migration")
		check(store.contacts["bnet:Stable#1234"].privateNote == "stable note"
			and store.contacts["player:Stable-Realm"].privateNote == "character note", "stable keys untouched")
		local found = {}
		for _, record in ipairs(store.archivedNotes) do found[record.key] = record.contact end
		check(found["bnet:17"].privateNote == "old private text" and found["bnet:17"].firstSeen == 123
			and found["bnet:17"].displayName == "Old name" and found["bnet:21"].privateNote == "second text",
			"archive retains keys, text and metadata")
	end
	for _, version in ipairs({ 1, false }) do
		env.BetterFriendlistDB = { contactMemory = oldNotes(version or nil) }
		DB:Initialize()
		local store = env.BetterFriendlistDB.contactMemory
		verify(store)
		local archive = store.archivedNotes
		DB:Initialize()
		check(store.archivedNotes == archive and #archive == 2, "repeated login must not duplicate records")
	end
	db = reset()
	local freshExport = assert(Settings:ExportSettings())
	local incoming = exportedData()
	incoming.contactMemory = oldNotes(2) -- never trust the version of an imported graph
	local transfer = Settings.ProfileTransfer
	local encoded = assert(Settings:EncodeString(assert(Settings:SerializeTable(incoming))))
	local impact = assert(transfer.PreviewImport(Settings, encoded))
	check(impact.after[3] == 2 and impact.after[6] == 2 and impact.text:find("IMPORT_ARCHIVED_NOTES", 1, true)
		and not impact.text:find("old private text", 1, true), "preview shows separate counts only")
	check(not db.contactMemory.archivedNotes and not db.contactMemory.contacts["bnet:17"], "preview mutated live data")
	check(transfer.ImportSettings(Settings, encoded, impact), "import old notes with a forged version")
	verify(db.contactMemory)
	local backup = assert(Settings:ExportSettings())
	db = reset()
	check(Settings:ImportSettings(backup), "new archive roundtrip")
	verify(db.contactMemory)
	check(importData({version = 1, customGroups = {}, friendGroups = {}}), "partial import with local archive")
	verify(db.contactMemory)
	local withoutNotes = exportedData()
	withoutNotes.contactMemory = nil
	check(importData(withoutNotes), "older profile without private data")
	verify(db.contactMemory)
	local existing = db.contactMemory
	local deep = exportedData()
	local metadata = {privateNote="near limit"}
	deep.contactMemory.contacts["bnet:99"] = metadata
	for _ = 1, 36 do metadata.extra = {}; metadata = metadata.extra end
	metadata.leaf = true
	check(not importData(deep) and db.contactMemory == existing, "migration produced a non-exportable profile")
	local invalid = exportedData()
	invalid.contactMemory.archivedNotes[1].contact.privateNote = {}
	check(not importData(invalid) and db.contactMemory == existing, "invalid archive accepted")
	local sparse = exportedData()
	local valid = sparse.contactMemory.archivedNotes[1]
	sparse.contactMemory.archivedNotes = { [2]=valid, [3]=valid, [4]=valid, [10000]={} }
	check(not importData(sparse) and db.contactMemory == existing, "sparse archive bypassed field validation")
	local collision = exportedData()
	collision.contactMemory.contacts["bnet:17"] = {privateNote = "another record"}
	check(importData(collision) and #db.contactMemory.archivedNotes == 3, "archive key collision overwrote an older note")
	local original = db.contactMemory
	BFL.FriendsUI = { RefreshModernConfigurationLayout = function() error("simulate a late import failure") end }
	check(not Settings:ImportSettings(backup) and db.contactMemory == original and #original.archivedNotes == 3,
		"rollback failed to restore archived notes")
	BFL.FriendsUI = nil
	local cleanImpact = assert(transfer.PreviewImport(Settings, freshExport))
	check(not cleanImpact.replace[6] and cleanImpact.before[6] == 3 and cleanImpact.after[6] == 3,
		"fresh export proposed deleting archived notes")
	check(transfer.ImportSettings(Settings, freshExport, cleanImpact) and #db.contactMemory.archivedNotes == 3,
		"empty privacy section removed the local archive")
	local oversized = exportedData()
	oversized.contactMemory.archivedNotes = nil
	oversized.contactMemory.contacts["bnet:Other#1234"] = {privateNote = ("a"):rep(30000)}
	db.contactMemory.archivedNotes[1].contact.privateNote = ("b"):rep(30000)
	local limit = codec.MAX_BYTES
	codec.MAX_BYTES = math.max(#assert(codec:Serialize(oversized)), #assert(codec:Serialize(exportedData()))) + 100
	check(not DB:PrepareImportedProfile(oversized), "merged archive exceeded the full backup limit")
	codec.MAX_BYTES = limit
end

-- Read and write through production identity, marker, menu and tooltip code.
do
	db = reset()
	local secret = {}
	function BFL:IsSecret(value) return rawequal(value, secret) end
	env.StaticPopupDialogs = {}
	env.Enum = { BattleNetFriendLevel = {Title = 3} }
	BFL.IsForever = true
	BFL.AreTitleFriendsEnabled = function() return true end
	BFL.IsTitleFriend = function(account) return account.friendLevel == 3 end
	env.WOW_PROJECT_ID, env.GetCurrentRegion = 1, function() return 3 end
	loadProduction("Utils/FriendNotes.lua")
	loadProduction("Modules/TitleFriendNotes.lua")
	loadProduction("Modules/KnownCharacters.lua")
	loadProduction("Modules/ContactIdentity.lua")
	loadProduction("Modules/ContactMemory.lua")
	local memory = BFL.modules.ContactMemory
	memory:Initialize()
	memory:SetEnabled(true)
	local contacts = db.contactMemory.contacts
	contacts["bnet:17"] = { privateNote = "untrusted" }
	local other = {type = "bnet", bnetAccountID = 17, battleTag = "Other#1234"}
	check(not memory:GetTooltipSummaryForFriend(other, false), "numeric fallback used for a different BattleTag")
	check(not memory:GetTooltipSummary("bnet:17") and not memory:SetPrivateNote("bnet:17", "wrong")
		and not memory:SetPrivateNote("bnet:17", nil) and contacts["bnet:17"].privateNote == "untrusted",
		"numeric keys exposed, replaced or deleted private data")
	check(not memory:ResolveContactKeyFromFriend("bnet_17")
		and not memory:ResolveContactKeyFromContext({bnetIDAccount=17})
		and not memory:ResolveContactKeyFromFriend({type="bnet",name="Other",bnetAccountID=secret}),
		"unreadable BNet friend became a character note")
	check(#memory:GetMenuItems("bnet:17","Other")==0, "menu opened for old ID")
	check(memory:SetPrivateNote("bnet:Other#1234", "stable") and
		memory:GetTooltipSummaryForFriend(other, false).note == "stable", "BattleTag note unavailable")
	local reads, roster = 0, {}
	env.BNConnected = function() return true end
	env.BNGetNumFriends = function() return #roster end
	BFL.GetBNetFriendInfo = function(index) reads = reads + 1; return roster[index] end
	local function title(id, token)
		local note = token and BFL.FriendNotes.AppendTitleGroupToken("",token) or ""
		return {type="bnet",name="Synthetic",friendLevel=3,bnetAccountID=id,isFriend=true,note=note,rawNote=note}
	end
	local first, second = title(17, "12345678"), title(18, "12345678")
	local function loadRoster(...)
		roster = { ... }
		DB:RefreshTitleFriendGroupKeys(roster)
	end
	loadRoster(first)
	local key = memory:ResolveContactKeyFromFriend(first)
	check(key and not key:find("17",1,true), "verified owner key contains the session ID")
	check(memory:SetPrivateNote(key,"title", "bnet_17"), "verified title save")
	check(not memory:ResolveContactKeyFromFriend(first, false)
		and not memory:ResolveContactKeyFromFriend(first, "bnet_title_23456789")
		and memory:ResolveContactKeyFromFriend(first, "bnet_title_12345678") == key, "menu marker conflicts were ignored")
	local before = reads
	for _ = 1, 10 do check(memory:GetTooltipSummaryForFriend(first, false).note == "title", "lost title note") end
	check(reads == before, "tooltip scanned the native roster")
	local missing = title(17)
	check(not memory:ResolveContactKeyFromFriend(missing), "unmarked row used a cached ID")
	local masked = title(17)
	masked.rawNote = secret
	check(not memory:ResolveContactKeyFromFriend(masked), "protected marker fell back to the ID")
	local restricted = setmetatable({}, { __index = function() error("read protected account data") end })
	env.canaccesstable = function(value) return not rawequal(value,restricted) end
	for _, field in ipairs({"accountInfo","gameAccountInfo"}) do
		for _, bad in ipairs({secret,restricted}) do
			local guarded = title(17, "12345678")
			guarded[field] = bad
			check(not memory:ResolveContactKeyFromFriend(guarded), "protected account fell back to cached marker")
		end
	end
	check(not memory:SetPrivateNote("t:forever:1:4:12345678","wrong scope","bnet_17"), "foreign region accepted")
	local stale = title(17, "23456789")
	check(not memory:ResolveContactKeyFromFriend(stale), "changed marker used stale cache")
	local menu = memory:GetMenuItems(key, "Initial")
	check(#menu == 2, "verified title menu has edit and clear actions")
	roster = {stale}
	check(not memory:SetPrivateNote(key,"wrong","bnet_17") and contacts[key].privateNote == "title",
		"write did not recheck the native roster")
	loadRoster(first, second)
	check(not memory:GetTooltipSummaryForFriend(first,false) and not memory:SetPrivateNote(key,nil,"bnet_17"),
		"duplicate marker authorized private data")
	loadRoster(second)
	check(memory:GetTooltipSummaryForFriend(second,false).note == "title" and not memory:GetTooltipSummaryForFriend(first,false),
		"new ID did not follow the verified marker")
	check(not memory:SetPrivateNote(key,nil,"bnet_17") and contacts[key].privateNote == "title",
		"old ID allowed deletion")
	memory.EnsureNoteDialog = function() error("stale menu opened editor") end
	menu[1].func()
	menu[2].func()
	BFL.StreamerMode = { IsActive = function() return true end }
	check(not memory:GetTooltipSummaryForFriend(second,false), "streamer mode exposed a title note")
	BFL.StreamerMode = nil
	db.titleFriendNotes.enabled = false
	check(not memory:GetTooltipSummaryForFriend(second,false), "disabled marker support exposed a title note")
	db.titleFriendNotes.enabled = true
	loadRoster(second)
	check(memory:SetPrivateNote(key,nil,"bnet_18") and contacts[key] == nil, "verified removal failed")
	local beforeImport = db.contactMemory
	BFL.modules.NoteSync = {isImporting=false}
	memory.noteDialog = {Hide=function() error("injected editor failure") end}
	local ok, err = Settings:ImportSettings(assert(Settings:ExportSettings()))
	check(not ok and err=="ERROR_IMPORT_APPLY" and not BFL.modules.NoteSync.isImporting
		and db.contactMemory==beforeImport, "failed editor invalidation leaked the imported profile")
	memory.noteDialog = nil
	local old = memory:GetMenuItems("bnet:Other#1234", "Prior profile")
	local stalePopup = { contactKey = "bnet:Other#1234", note = "stable" }
	local popup = env.StaticPopupDialogs.BFL_CONTACT_MEMORY_SET_NOTE
	local box = {SetText=function() end,SetFocus=function() end,HighlightText=function() end,GetText=function() return "ghost" end}
	popup.OnShow({EditBox=box}, stalePopup)
	check(Settings:ImportSettings(assert(Settings:ExportSettings())), "profile change while editing")
	popup.OnAccept({EditBox=box}, stalePopup)
	check(db.contactMemory.contacts["bnet:Other#1234"].privateNote=="stable", "stale popup overwrote new profile")
	old[1].func()
end

do
	local profile = reset()
	profile.toastSoundOnline, profile.toastSoundOffline, profile.toastSoundQuickJoin = "lsm:Bell", "default", "lsm:Chime"
	profile.toastWidth, profile.toastQuickJoinWidth, profile.toastQuickJoinLine1 = 460, 300, "none"
	profile.toastWrap3, profile.toastQuickJoinWrap1 = true, true
	profile.toastColors.line1, profile.toastQuickJoinColors.line1 = {}, {}
	local applied = 0
	BFL.modules.Notifications = { ApplySettings = function() applied = applied + 1 end }
	assert(loadfile(root .. "/BetterFriendlist_Settings/Modules/SettingsPanel.lua", "t", env))(
		"BetterFriendlist_Settings", { BFL = BFL })
	Settings.DoReset({ InvalidatePendingBlizzardOptionConfirmation = function() end,
		OnThemeChanged = function() end, LoadSettings = function() end })
	check(applied == 1 and profile.toastSound == nil and profile.toastQuickJoinSound == nil
		and profile.toastSoundOnline == "off" and profile.toastSoundOffline == "off"
		and profile.toastSoundQuickJoin == "off" and profile.toastWidth == 340 and profile.toastQuickJoinWidth == 340
		and profile.toastQuickJoinLine1 == "auto" and not next(profile.toastColors) and not next(profile.toastQuickJoinColors)
		and not profile.toastWrap3 and not profile.toastQuickJoinWrap1
		and profile.toastColors ~= profile.toastQuickJoinColors, "Settings reset both notification tabs and reapply once")
end

io.write("PASS: " .. assertions .. " profile import/export assertions\n")
