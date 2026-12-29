local _, BFL = ...
local DB = BFL:GetModule("DB")
local Settings = BFL:GetModule("Settings")
local L = BFL.L or BFL_L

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
	local count, lastIndex = 0, 0
	for key, item in pairs(value) do
		if type(key) ~= "number" or key < 1 or key % 1 ~= 0 or (itemType and type(item) ~= itemType) then return false end
		count = count + 1
		if key > lastIndex then lastIndex = key end
	end
	return count == lastIndex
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

local function ValidateProfileGroups(profile, NON_PERSISTED_FRIEND_GROUPS)
	for groupId, info in pairs(profile.customGroups) do
		if type(groupId) ~= "string" or groupId == "" or groupId:match("^smart:") or NON_PERSISTED_FRIEND_GROUPS[groupId]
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
			local filterID = id:match("^smart:(.+)$")
			local linked = filterID and profile.customQuickFilters[filterID]
			if (profile.customGroups[id] or NON_PERSISTED_FRIEND_GROUPS[id] or id:match("^tag:.+") or linked) and not seen[id] then
				clean[#clean + 1] = id; seen[id] = true
			end
		end
		profile.groupOrder = clean
	end
	for id, state in pairs(profile.groupStates) do
		if type(id) ~= "string" or type(state) ~= "boolean" then return false end
	end
	for _, key in ipairs({ "groupColors", "groupCountColors", "groupArrowColors", "groupHeaderBackgrounds" }) do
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
	if not stringMap(profile.friendFormatColors, "table") or not stringMap(profile.friendTimeZones, "table") then return false end
	if profile.friendTimeOffsets ~= nil and not stringMap(profile.friendTimeOffsets, "number") then return false end
	for key, entry in pairs(profile.friendTimeZones) do
		if key == "" or not DB:IsValidFriendTimeEntry(entry) then return false end
	end
	for token, color in pairs(profile.friendFormatColors) do
		if not token:match("^[a-z]+$") or not IsProfileColor(color, false) then return false end
	end
	for _, minutes in pairs(profile.friendTimeOffsets or {}) do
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
	local registry = BFL:GetModule("FilterSortRegistry")
	for id, filter in pairs(profile.customQuickFilters) do
		if type(filter.name) ~= "string" or not filterNode(filter.ast, 1) then return false end
		if filter.smartGroup ~= nil and type(filter.smartGroup) ~= "boolean" then return false end
		if filter.smartGroup and (not registry or not registry:IsValidSmartGroupFilter(id, filter)) then return false end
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
	local archive = profile.contactMemory.archivedNotes
	if archive ~= nil then
		if not IsProfileArray(archive, "table") then return false end
		for _, record in ipairs(archive) do
			if type(record.key) ~= "string" or not record.key:match("^bnet:%d+$")
				or type(record.contact) ~= "table" or type(record.contact.privateNote) ~= "string"
				or (record.contact.tags ~= nil and type(record.contact.tags) ~= "table") then return false end
		end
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
				for _, field in ipairs({ "deleted", "restoring", "storedOnly" }) do if entry[field] ~= nil and type(entry[field]) ~= "boolean" then return false end end
				for _, field in ipairs({ "lastSeen", "deletedTime" }) do if entry[field] ~= nil and type(entry[field]) ~= "number" then return false end end
			end
		end
	end
	return true
end

local function IsToastNamedValue(value, prefix)
	return type(value) == "string" and value:sub(1, 4) == prefix and #value > 4 and not value:find("%c")
end

local function IsToastSound(value)
	return value == "default" or value == "off" or IsToastNamedValue(value, "lsm:")
end

local function IsToastFontFlags(flags, key)
	local fonts = BFL.FontManager
	return flags == DB:GetScalarDefault(key) or (type(flags) == "string" and #flags <= 32
		and fonts and fonts.NormalizeFontFlags and fonts:NormalizeFontFlags(flags) == flags)
end

local function ValidateNotifications(profile)
	local modes = { blizzard = true, bfl = true, off = true }
	local lines = { auto = true, summary = true, name = true, status = true, detail = true,
		character = true, game = true, none = true }
	local groupLines = { auto = true, none = true }
	local borders = { theme = true, thin = true, thick = true, none = true }
	local backgrounds = { theme = true, solid = true, none = true }
	local colors = { line1 = true, line2 = true, line3 = true, border = true, background = true,
		online = true, offline = true }
	if not modes[profile.toastOnline] or not modes[profile.toastOffline] or not modes[profile.toastQuickJoin]
		or not IsToastSound(profile.toastSoundOnline) or not IsToastSound(profile.toastSoundOffline)
		or not IsToastSound(profile.toastSoundQuickJoin) then return false end
	local function inRange(value, low, high)
		return value >= low and value <= high
	end
	for _, prefix in ipairs({ "toast", "toastQuickJoin" }) do
		local style, position = profile[prefix .. "Style"], profile[prefix .. "Position"]
		local border, background = profile[prefix .. "Border"], profile[prefix .. "Background"]
		if (style ~= "blizzard" and style ~= "bfl") or (position ~= "chat" and position ~= "custom")
			or not (borders[border] or IsToastNamedValue(border, "lsm:"))
			or not (backgrounds[background] or IsToastNamedValue(background, "lsm:")) then return false end
		if not inRange(profile[prefix .. "Width"], 220, 600) or not inRange(profile[prefix .. "Height"], 24, 180)
			or not inRange(profile[prefix .. "Opacity"], 0, 100) or not inRange(profile[prefix .. "Scale"], 50, 150)
			or not inRange(profile[prefix .. "Duration"], 2, 15) or not inRange(profile[prefix .. "X"], 0, 1)
			or not inRange(profile[prefix .. "Y"], 0, 1) then return false end
		local choices = prefix == "toast" and lines or groupLines
		for i = 1, 3 do
			local line, key = profile[prefix .. "Line" .. i], prefix .. "FontFlags" .. i
			if not (choices[line] or IsToastNamedValue(line, "fmt:")) or not inRange(profile[prefix .. "Size" .. i], 8, 28)
				or not IsToastFontFlags(profile[key], key) then return false end
		end
		for key, color in pairs(profile[prefix .. "Colors"]) do
			if not colors[key] or not IsProfileColor(color) then return false end
			-- Never let numeric entries shadow validated named channels.
			for channel in pairs(color) do
				if channel ~= "r" and channel ~= "g" and channel ~= "b" and channel ~= "a" then return false end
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

local function ApplyLegacyGroupBackup(staged, importData, codec)
	if type(staged.groupCountColors) ~= "table" or type(staged.groupArrowColors) ~= "table" then return false end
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
		if importData[key] ~= nil and type(importData[key]) ~= "table" then return false end
	end
	if type(staged.groupColors) ~= "table" then return false end
	for id, info in pairs(staged.customGroups) do
		if type(info) ~= "table" then return false end
		if info.order == nil then info.order = 2 end
		if info.collapsed == nil then info.collapsed = false end
		if staged.groupColors[id] == nil and info.color ~= nil then staged.groupColors[id] = codec:Copy(info.color) end
		-- Old backups had a single color per group, also used for count/arrows.
		if staged.groupColors[id] then
			staged.groupCountColors[id] = codec:Copy(staged.groupColors[id])
			staged.groupArrowColors[id] = codec:Copy(staged.groupColors[id])
		end
	end
	return true
end

local function MigrateDetachedProfile(self, staged, restoreFlavorState, codec)
	-- Run supported pre-default migrations on the detached profile only.
	if staged.toastFontFlags ~= nil and not IsToastFontFlags(staged.toastFontFlags, "toastFontFlags1") then return false end
	-- Reject malformed inputs before the migration can discard muted selections.
	if staged.toastSound ~= nil and type(staged.toastSound) ~= "boolean" then return false end
	if staged.toastQuickJoinSound ~= nil and type(staged.toastQuickJoinSound) ~= "boolean" then return false end
	for _, key in ipairs({ "toastSoundFile", "toastSoundOnline", "toastSoundOffline", "toastSoundQuickJoin" }) do
		if staged[key] ~= nil and not IsToastSound(staged[key]) then return false end
	end
	local version = staged.toastQuickJoinMigrationVersion
	if version ~= nil and (version < 0 or version % 1 ~= 0) then return false end
	self:MigrateToastSettings(staged)
	self:ApplyExternalMenuBridgeDefaultMigration(staged)
	self:ApplyBlizzardDiagnosticsMigration(staged)
	if staged.theme == nil and staged.enableElvUISkin ~= nil then staged.theme = staged.enableElvUISkin == true and "elvui" or "blizzard" end
	if staged.showNotesAsName ~= nil or staged.showNicknameAsName ~= nil or staged.showNicknameInName ~= nil then
		for _, key in ipairs({ "showNotesAsName", "showNicknameAsName", "showNicknameInName" }) do
			if staged[key] ~= nil and type(staged[key]) ~= "boolean" then return false end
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
	if type(staged.nameDisplayFormat) == "string" then staged.nameDisplayFormat = nil end
	local removedPresets = { name_nickname = "%name% (%nickname%)", name_note = "%name% (%note%)", name_battletag = "%name% (%battletag%)" }
	if removedPresets[staged.nameFormatPreset] then staged.nameFormatCustom = removedPresets[staged.nameFormatPreset]; staged.nameFormatPreset = "custom" end
	if staged.nameFormatPreset == "name_character" then staged.nameFormatPreset = "default" end
	if not staged.fontFlagsMigratedToPerFont then
		if staged.fontUseSlugRendering ~= nil and type(staged.fontUseSlugRendering) ~= "boolean" then return false end
		for _, key in ipairs({ "fontOutlineFriendName", "fontOutlineFriendInfo", "fontOutlineTabText", "fontOutlineRaidName", "fontOutlineGroupHeader", "brokerFontFlags" }) do
			local flags = staged[key] or ""
			if type(flags) ~= "string" then return false end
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
		if type(offset) ~= "number" or offset < 0 or offset > 8 or offset % 1 ~= 0 then return false end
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
			if type(faction) ~= "string" or type(records) ~= "table" then return false end
			flattened[faction] = {}
			for key, record in pairs(records) do
				if type(key) ~= "string" or type(record) ~= "table" then return false end
				local nested = false
				for _, child in pairs(record) do if type(child) == "table" then nested = true; break end end
				if nested then
					local realm = key:match("^(.+) %- .+$") or key
					for name, data in pairs(record) do
						if type(name) ~= "string" or type(data) ~= "table" then return false end
						local uid = name:find("-", 1, true) and name or (name .. "-" .. realm)
						flattened[faction][uid] = codec:Copy(data)
					end
				else flattened[faction][key] = record end
			end
		end
		staged.GlobalFriends, staged.globalFriendsMigrated = flattened, true
	end
	return true
end

local function BuildExportData(database, codec, profile)
	local exportData = {}
	for key, value in pairs(profile) do
		if not codec.LOCAL_KEYS[key] then exportData[key] = value end
	end
	database:CopySharedProfileDefaults(exportData, codec.LOCAL_KEYS)
	database:CopyRecentFriendHistoryForTransfer(exportData)
	exportData.exportVersion = 3
	-- Derived from this running client, never from imported SavedVariables.
	exportData.exportFlavor = codec:GetCurrentFlavor()
	return exportData
end

function DB:PrepareProfileImport(importData, defaults, NON_PERSISTED_FRIEND_GROUPS)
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
	local replaceNotes = full and importData.contactMemory ~= nil
	if not replaceNotes then publicSource.contactMemory = BetterFriendlistDB.contactMemory end
	if not full then
		self:CopySharedProfileDefaults(publicSource, codec.LOCAL_KEYS, codec.FLAVOR_KEYS)
		-- Legacy partial imports inherit the current history. Validate a
		-- detached version-3 representation before restoring the live schema.
		self:CopyRecentFriendHistoryForTransfer(publicSource)
	end
	if not codec:ValidateData(publicSource) then return nil, "ERROR_EXPORT_STRUCTURE" end
	staged = codec:Copy(publicSource)
	staged.exportVersion = nil
	staged.exportFlavor = nil
	staged.taintFreeWhisper = nil
	for key, expected in pairs(defaults) do
		if staged[key] ~= nil and type(staged[key]) ~= type(expected) then return nil, "ERROR_EXPORT_STRUCTURE" end
	end
	if not full and not ApplyLegacyGroupBackup(staged, importData, codec) then return nil, "ERROR_EXPORT_STRUCTURE" end
	if not MigrateDetachedProfile(self, staged, restoreFlavorState, codec) then return nil, "ERROR_EXPORT_STRUCTURE" end
	if not FillProfileDefaults(staged, defaults, codec) then return nil, "ERROR_EXPORT_STRUCTURE" end
	self:ApplyGroupHeaderBackgroundMigration(staged)
	if not ValidateProfileGroups(staged, NON_PERSISTED_FRIEND_GROUPS) or not ValidateProfileCollections(staged)
		or not ValidateProfileGeometry(staged) or not ValidateNotifications(staged) then
		return nil, "ERROR_EXPORT_STRUCTURE"
	end
	-- Work only on the detached copy, even for an already versioned backup.
	self:MigratePrivateNotes(staged.contactMemory, replaceNotes)
	-- A fresh export contains an empty contact store. It cannot supply an
	-- archive, so keep local recovery data even when settings are replaced.
	local archive = staged.contactMemory.archivedNotes
	local replaceArchive = replaceNotes and archive ~= nil and #archive > 0
	if replaceNotes and not replaceArchive then
		local live = BetterFriendlistDB.contactMemory
		staged.contactMemory.archivedNotes = live and live.archivedNotes
	end
	self:ApplyFriendTimeMigration(staged)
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
	self:MergeRecentFriendHistory(staged)
	-- New nesting and retained local archives can push a valid input over
	-- the backup limits. Test the final export shape before committing it.
	if staged.contactMemory.archivedNotes and not codec:Serialize(BuildExportData(self, codec, staged)) then
		return nil, "ERROR_EXPORT_STRUCTURE"
	end
	return staged, nil, {
		full = full, notes = replaceNotes, archive = replaceArchive, sync = restoreFlavorState,
		filters = full or (importData.version == 2 and importData.customQuickFilters ~= nil),
	}
end

local function GetDB()
	return BFL:GetModule("DB")
end

local function GetGroups()
	return BFL:GetModule("Groups")
end

function DB:CopyRecentFriendHistoryForTransfer(profile)
	local known, timestamps = {}, {}
	for uid, value in pairs(profile.knownFriendUIDs or {}) do
		if type(value) == "number" then
			known[uid], timestamps[uid] = true, value
		else
			known[uid] = value
		end
	end
	-- Profiles exported before the normal login lifecycle can still have
	-- the legacy timestamp table, including local test fixtures.
	for uid, value in pairs(profile.recentlyAddedTimestamps or {}) do timestamps[uid] = value end
	profile.knownFriendUIDs, profile.recentlyAddedTimestamps = known, timestamps
end

local transfer = {}
-- Full backups include private notes and note backups. Global Sync carries a
-- flavor scope; installation identity and delivery journals stay local.
function transfer.ExportSettings(self)
	local codec, DB = BFL.ProfileCodec, GetDB()
	if type(BetterFriendlistDB) ~= "table" then return nil, L.ERROR_DB_NOT_AVAILABLE end
	if not codec or not DB then return nil, L.ERROR_MODULES_NOT_LOADED end
	local exportData = BuildExportData(DB, codec, BetterFriendlistDB)
	-- Serialize validates the graph before traversing it; do not deep-copy an
	-- untrusted/cyclic graph first or silently truncate supported filter trees.
	local serialized = self:SerializeTable(exportData)
	if not serialized then return nil, L.ERROR_EXPORT_SERIALIZE end
	local encoded = self:EncodeString(serialized)
	if not encoded then return nil, L.ERROR_EXPORT_SERIALIZE end
	return encoded, nil
end

local function RefreshImportedProfile(reason, privacyChanged)
	local recent = BFL:GetModule("RecentlyAdded")
	if recent and recent.ResetTracking then recent:ResetTracking() end
	BFL.NicknameCacheVersion = (BFL.NicknameCacheVersion or 0) + 1
	local DB, Groups = GetDB(), GetGroups()
	if DB.NormalizeThemeSetting then DB:NormalizeThemeSetting() end
	if DB.NormalizeThemeSettings then DB:NormalizeThemeSettings() end
	local Registry = BFL:GetModule("FilterSortRegistry")
	if Registry and Registry.NormalizeDB then
		Registry:NormalizeDB()
		Registry:NormalizeCurrentSelections()
	end
	local FriendTags = BFL:GetModule("FriendTags")
	if FriendTags and FriendTags.OnDatabaseImported then FriendTags:OnDatabaseImported() end
	local FriendTagEditor = BFL:GetModule("FriendTagEditor")
	if FriendTagEditor and FriendTagEditor.OnDatabaseImported then FriendTagEditor:OnDatabaseImported() end
	local QuickFilters = BFL:GetModule("QuickFilters")
	if QuickFilters and QuickFilters.InvalidateTagFilterCache then QuickFilters:InvalidateTagFilterCache() end
	local ThemeManager = BFL:GetModule("ThemeManager")
	if ThemeManager and ThemeManager.InvalidateEffectiveTheme then ThemeManager:InvalidateEffectiveTheme() end
	Groups:Initialize()
	local FriendsList = BFL:GetModule("FriendsList")
	if FriendsList then
		if FriendsList.InvalidateSettingsCache then FriendsList:InvalidateSettingsCache() end
		if FriendsList.ApplyScrollInterpolation then FriendsList:ApplyScrollInterpolation() end
		FriendsList.lastBuildInputs = nil
	end
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.RefreshModernConfigurationLayout then FriendsUI:RefreshModernConfigurationLayout(reason) end
	local StreamerMode = BFL:GetModule("StreamerMode")
	if StreamerMode and privacyChanged then
		StreamerMode:RefreshPrivacy()
	else
		if StreamerMode then StreamerMode:UpdateState() end
		BFL:ForceRefreshFriendsList()
	end
	local broker = BFL:GetModule("Broker")
	if broker and broker.ScheduleObservedTooltipRefresh then broker:ScheduleObservedTooltipRefresh() end
	local PreviewMode = BFL:GetModule("PreviewMode")
	if PreviewMode and PreviewMode.OnSettingChanged then PreviewMode:OnSettingChanged("settingsImport") end
end

local function SnapshotTableReferences(source)
	local snapshot = {}
	for key, value in pairs(source) do snapshot[key] = value end
	return snapshot
end

local function ReplaceTableContents(target, values)
	wipe(target)
	for key, value in pairs(values) do target[key] = value end
end

local function PrepareImport(self, importString)
	if type(importString) ~= "string" or importString == "" then return false, L.ERROR_IMPORT_EMPTY end
	local codec, DB, Groups = BFL.ProfileCodec, GetDB(), GetGroups()
	if not codec or not DB or not Groups or not DB.PrepareImportedProfile or type(BetterFriendlistDB) ~= "table" then
		return false, L.ERROR_MODULES_NOT_LOADED
	end
	if #importString > codec.MAX_BYTES * 2 + 64 then return false, L.ERROR_IMPORT_DECODE end
	local decoded = self:DecodeString(importString)
	if not decoded then return false, L.ERROR_IMPORT_DECODE end
	local importData = self:DeserializeTable(decoded)
	if not importData then return false, L.ERROR_IMPORT_DESERIALIZE end
	local prepared, staged, errorKey, scope = pcall(DB.PrepareImportedProfile, DB, importData)
	if not prepared or not staged then return false, L[errorKey or "ERROR_EXPORT_STRUCTURE"] end
	return staged, nil, scope
end

local function CountRecords(records)
	local count = 0
	for _ in pairs(records or {}) do count = count + 1 end
	return count
end

local function ProfileCounts(profile)
	local notes, sync = 0, 0
	for _, contact in pairs(profile.contactMemory and profile.contactMemory.contacts or {}) do
		if contact.privateNote and contact.privateNote ~= "" then notes = notes + 1 end
	end
	for _, records in pairs(profile.GlobalFriends or {}) do
		if type(records) == "table" then sync = sync + CountRecords(records) end
	end
	return { CountRecords(profile.customGroups), CountRecords(profile.customQuickFilters), notes, CountRecords(profile.noteBackup), sync,
		CountRecords(profile.contactMemory and profile.contactMemory.archivedNotes) }
end

-- Only retain the localized impact, never a second live profile or a list of names.
local function DescribeImport(staged, scope)
	local before, after = ProfileCounts(BetterFriendlistDB), ProfileCounts(staged)
	local labels = { L.SETTINGS_TAB_GROUPS, L.FILTER_BUILDER_FILTERS, L.IMPORT_NOTES, L.IMPORT_NOTE_BACKUPS, L.SETTINGS_TAB_GLOBAL_SYNC }
	local replace = { true, scope.filters, scope.notes, scope.full, scope.sync, scope.archive }
	if before[6] > 0 or after[6] > 0 then labels[6] = L.IMPORT_ARCHIVED_NOTES end
	local lines = {}
	for i, label in ipairs(labels) do
		lines[i] = string.format(replace[i] and L.IMPORT_OVERWRITE or L.IMPORT_KEEP, label, before[i], after[i])
	end
	local summary = table.concat(lines, "\n")
	local intro = scope.full and L.IMPORT_FULL or L.IMPORT_LEGACY
	local detail = scope.sync and L.SETTINGS_IMPORT_GLOBAL_SYNC_INFO or L.IMPORT_KEEP_SYNC
	return { text = intro .. "\n\n" .. summary .. "\n\n" .. detail, summary = summary, replace = replace, before = before, after = after }
end

function transfer.PreviewImport(self, importString)
	local staged, err, scope = PrepareImport(self, importString)
	if not staged then return nil, err end
	return DescribeImport(staged, scope)
end

function transfer.ImportSettings(self, importString, preview)
	-- The wizard can start after preview. Its queued and unconfirmed writes
	-- still need the exact backup entries that were checked before dispatch.
	local wizard = BFL.NoteCleanupWizard
	if wizard and wizard:IsBusy() then return false, L.ERROR_IMPORT_NOTE_OPERATION end
	local staged, err, scope = PrepareImport(self, importString)
	if not staged then return false, err end
	local DB, Groups = GetDB(), GetGroups()
	if preview then
		local current = DescribeImport(staged, scope)
		if current.text ~= preview.text then return false, nil, current end
	end
	self:InvalidatePendingBlizzardOptionConfirmation()

	-- Save original references, not another deep copy: modules retain references
	-- to the DB and some nested settings tables. Failed imports restore both.
	local live = BetterFriendlistDB
	local previousStreamerMode = live.streamerModeActive
	local previousDefaults = getmetatable(live)
	local previous = SnapshotTableReferences(live)
	local oldGroups = SnapshotTableReferences(Groups.groups or {})
	local NoteSync = BFL:GetModule("NoteSync")
	local wasImporting = NoteSync and NoteSync.isImporting
	if NoteSync then NoteSync.isImporting = true end
	local previousVersion = BFL.SettingsVersion
	wipe(live)
	DB:StoreProfileOverrides(live, staged)
	local privacyChanged = previousStreamerMode ~= live.streamerModeActive
	BFL.SettingsVersion = (previousVersion or 0) + 1
	local notifications
	local applied = pcall(function()
		RefreshImportedProfile("settings-import", privacyChanged)
		notifications = BFL:GetModule("Notifications")
		if notifications then notifications:ApplySettings() end
		local memory = BFL:GetModule("ContactMemory")
		if memory and memory.OnProfileChanged then memory:OnProfileChanged() end
		if scope.sync then
			-- Cancel last. Queued actions belong to the replaced roster, even
			-- when the imported profile has a character with the same name.
			local sync = BFL:GetModule("GlobalSync")
			if sync then sync:CancelSync() end
		end
	end)
	if not applied then
		ReplaceTableContents(live, previous)
		setmetatable(live, previousDefaults)
		-- Keep the version monotonic so every consumer discards imported caches.
		BFL.SettingsVersion = BFL.SettingsVersion + 1
		pcall(RefreshImportedProfile, "settings-import-rollback", privacyChanged)
		if notifications then pcall(notifications.ApplySettings, notifications) end
		if Groups.groups then ReplaceTableContents(Groups.groups, oldGroups) end
		if NoteSync then NoteSync.isImporting = wasImporting end
		return false, L.ERROR_IMPORT_APPLY
	end
	if self.InvalidatePendingNoteSyncConfirmation then
		pcall(self.InvalidatePendingNoteSyncConfirmation, self)
	end
	if NoteSync then
		NoteSync.isImporting = wasImporting
		-- This hook resets installation-local pending writes and schedules the
		-- committed DB as the source of truth, without importing old note tags.
		if NoteSync.OnDatabaseImported then
			pcall(NoteSync.OnDatabaseImported, NoteSync)
		end
	end
	return true, nil
end

function Settings:SerializeTable(tbl)
	return BFL.ProfileCodec and BFL.ProfileCodec:Serialize(tbl) or nil
end

function Settings:DeserializeTable(str)
	return BFL.ProfileCodec and BFL.ProfileCodec:Deserialize(str) or nil
end

-- Encode string to base64 or hex format
function Settings:EncodeString(str)
	-- V3: Use Base64 (C_EncodingUtil or fallback)
	-- This is much more efficient than hex string
	-- and fulfills the requirement to use C_EncodingUtil
	local encoded = BFL:Base64Encode(str)
	if encoded then
		return "BFL3:" .. encoded
	end

	-- Fallback to Hex (Legacy V1/V2 style) if Base64 fails
	return "BFL1:" .. str:gsub(".", function(char) return string.format("%02x", char:byte()) end)
end

-- Decode format back to string
function Settings:DecodeString(encoded)
	local codec = BFL.ProfileCodec
	if not codec or type(encoded) ~= "string" or #encoded > codec.MAX_BYTES * 2 + 64 then return nil end
	encoded = encoded:match("^%s*(.-)%s*$")
	if encoded:sub(1, 5) == "BFL1:" then
		local hex = encoded:sub(6)
		if #hex == 0 or #hex % 2 ~= 0 or #hex > codec.MAX_BYTES * 2 or hex:find("[^%x]") then return nil end
		local decoded = hex:gsub("%x%x", function(pair) return string.char(tonumber(pair, 16)) end)
		return decoded, 1
	end
	if encoded:sub(1, 5) == "BFL3:" then encoded = encoded:sub(6)
	elseif encoded:match("^BFL%d+:") then return nil end
	local base64 = encoded:gsub("%s", "")
	if #base64 == 0 or #base64 % 4 ~= 0 or #base64 > math.ceil(codec.MAX_BYTES / 3) * 4
		or not base64:match("^[A-Za-z0-9+/]*=?=?$") then return nil end
	local decoded = BFL:Base64Decode(base64)
	if type(decoded) ~= "string" or #decoded > codec.MAX_BYTES then return nil end
	return decoded, 3
end

Settings.ProfileTransfer = transfer
