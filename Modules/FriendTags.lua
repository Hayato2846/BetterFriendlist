-- Modules/FriendTags.lua
-- Unified friend tag layer with 12.0.x local Blizzard-compatible tags and 12.1 native handoff.

local ADDON_NAME, BFL = ...

local FriendTags = BFL:RegisterModule("FriendTags", {})

local SCHEMA_VERSION = 1
local SOURCE_BLIZZARD = "blizzard"
local SOURCE_CUSTOM = "custom"
local CUSTOM_PREFIX = "custom:"
local TAG_ICON = "Interface\\AddOns\\BetterFriendlist\\Icons\\tag"

local function GetRoleIconDefaults(role, legacyValues)
	local profile = BFL.GetRoleIconProfile and BFL.GetRoleIconProfile(role) or {}
	profile.legacyValues = legacyValues
	return profile
end

local ROLE_ICONS = {
	damager = GetRoleIconDefaults(
		"DAMAGER",
		{
			"roleicon-tiny-dps",
			"Interface\\AddOns\\BetterFriendlist\\Icons\\zap",
			"Interface\\AddOns\\BetterFriendlist\\Icons\\crosshair",
			"Interface\\AddOns\\BetterFriendlist\\Icons\\target",
		}
	),
	healer = GetRoleIconDefaults(
		"HEALER",
		{
			"roleicon-tiny-healer",
			"Interface\\AddOns\\BetterFriendlist\\Icons\\heart",
			"Interface\\AddOns\\BetterFriendlist\\Icons\\life-buoy",
		}
	),
	tank = GetRoleIconDefaults(
		"TANK",
		{
			"roleicon-tiny-tank",
			"Interface\\AddOns\\BetterFriendlist\\Icons\\shield",
		}
	),
}

local DEFAULT_SETTINGS = {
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
	hideAllDynamicGroupTagChips = false,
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
}

local CHIP_PROFILE_ICON_FIELDS = {
	"iconMode",
	"iconType",
	"iconValue",
	"icon",
	"atlas",
	"fallbackAtlas",
	"texture",
	"texCoord",
	"iconZoom",
}

local VALID_CHIP_ICON_MODES = {
	option = true,
	selected = true,
	custom = true,
	none = true,
}

local function NormalizeChipIconMode(value)
	value = type(value) == "string" and value or nil
	return value and VALID_CHIP_ICON_MODES[value] and value or nil
end

local ICON_OPTIONS = {
	{ id = "tag", labelKey = "FRIEND_TAGS_ICON_TAG", fallback = "Tag", texture = TAG_ICON },
	{ id = "professions", labelKey = "FRIEND_TAGS_ICON_PROFESSIONS", fallback = "Professions", atlas = "Professions-Icon-Crafter", texture = "Interface\\Icons\\INV_Misc_Gear_08" },
	{ id = "pvp", labelKey = "FRIEND_TAGS_ICON_PVP", fallback = "PvP", atlas = "honorsystem-icon-prestige-9", fallbackAtlas = "groupfinder-button-battlegrounds", texture = "Interface\\Icons\\Achievement_BG_winWSG", iconZoom = 0.15 },
	{ id = "raid", labelKey = "FRIEND_TAGS_ICON_RAID", fallback = "Raid", atlas = "Raid", fallbackAtlas = "groupfinder-button-raids", texture = "Interface\\EncounterJournal\\UI-EJ-PortraitIcon", iconZoom = 0.25 },
	{ id = "dungeon", labelKey = "FRIEND_TAGS_ICON_DUNGEON", fallback = "Dungeon", atlas = "Dungeon", fallbackAtlas = "groupfinder-button-dungeons", texture = "Interface\\Icons\\Achievement_Dungeon_Heroic_GloryoftheHero", iconZoom = 0.25 },
	{ id = "delves", labelKey = "FRIEND_TAGS_ICON_DELVES", fallback = "Delves", atlas = "delves-regular", fallbackAtlas = "groupfinder-button-delves", texture = "Interface\\Icons\\INV_Misc_Map_01", iconZoom = 0.20 },
	{ id = "questing", labelKey = "FRIEND_TAGS_ICON_QUESTING", fallback = "Questing", atlas = "Crosshair_Questturnin_32", fallbackAtlas = "FXAM-QuestBang", texture = "Interface\\GossipFrame\\AvailableQuestIcon", iconZoom = 0.10 },
	{ id = "roleplaying", labelKey = "FRIEND_TAGS_ICON_ROLEPLAYING", fallback = "Roleplaying", atlas = "plunderstorm-nameplates-icon-1", texture = "Interface\\Icons\\INV_Misc_Book_09", iconZoom = 0.30 },
	{ id = "damager", labelKey = "FRIEND_TAGS_ICON_DAMAGER", fallback = "Damage", atlas = ROLE_ICONS.damager.atlas, fallbackAtlas = ROLE_ICONS.damager.fallbackAtlas, texture = ROLE_ICONS.damager.texture, texCoord = ROLE_ICONS.damager.texCoord },
	{ id = "healer", labelKey = "FRIEND_TAGS_ICON_HEALER", fallback = "Healing", atlas = ROLE_ICONS.healer.atlas, fallbackAtlas = ROLE_ICONS.healer.fallbackAtlas, texture = ROLE_ICONS.healer.texture, texCoord = ROLE_ICONS.healer.texCoord },
	{ id = "tank", labelKey = "FRIEND_TAGS_ICON_TANK", fallback = "Tank", atlas = ROLE_ICONS.tank.atlas, fallbackAtlas = ROLE_ICONS.tank.fallbackAtlas, texture = ROLE_ICONS.tank.texture, texCoord = ROLE_ICONS.tank.texCoord },
}

local ICON_OPTION_BY_ID = {}
for _, icon in ipairs(ICON_OPTIONS) do
	ICON_OPTION_BY_ID[icon.id] = icon
end

local BLIZZARD_TAGS = {
	{
		id = "blizzard:professions",
		enumKey = "Professions",
		enumFallback = 0,
		labelKey = "FRIEND_TAGS_BLIZZARD_PROFESSIONS",
		fallback = "Professions",
		group = "interests",
		color = { r = 0.29, g = 0.63, b = 0.94, a = 1 },
		defaultIcon = "professions",
		order = 10,
	},
	{
		id = "blizzard:pvp",
		enumKey = "PvP",
		enumFallback = 1,
		labelKey = "FRIEND_TAGS_BLIZZARD_PVP",
		fallback = "PvP",
		group = "interests",
		color = { r = 0.86, g = 0.25, b = 0.25, a = 1 },
		defaultIcon = "pvp",
		order = 20,
	},
	{
		id = "blizzard:raiding",
		enumKey = "Raiding",
		enumFallback = 2,
		labelKey = "FRIEND_TAGS_BLIZZARD_RAIDING",
		fallback = "Raiding",
		group = "interests",
		color = { r = 0.80, g = 0.44, b = 0.95, a = 1 },
		defaultIcon = "raid",
		order = 30,
	},
	{
		id = "blizzard:dungeons",
		enumKey = "Dungeons",
		enumFallback = 3,
		labelKey = "FRIEND_TAGS_BLIZZARD_DUNGEONS",
		fallback = "Dungeons",
		group = "interests",
		color = { r = 0.45, g = 0.78, b = 0.45, a = 1 },
		defaultIcon = "dungeon",
		order = 40,
	},
	{
		id = "blizzard:delves",
		enumKey = "Delves",
		enumFallback = 4,
		labelKey = "FRIEND_TAGS_BLIZZARD_DELVES",
		fallback = "Delves",
		group = "interests",
		color = { r = 0.95, g = 0.70, b = 0.28, a = 1 },
		defaultIcon = "delves",
		order = 50,
	},
	{
		id = "blizzard:questing",
		enumKey = "Questing",
		enumFallback = 5,
		labelKey = "FRIEND_TAGS_BLIZZARD_QUESTING",
		fallback = "Questing",
		group = "interests",
		color = { r = 0.24, g = 0.72, b = 0.82, a = 1 },
		defaultIcon = "questing",
		order = 60,
	},
	{
		id = "blizzard:roleplaying",
		enumKey = "Roleplaying",
		enumFallback = 6,
		labelKey = "FRIEND_TAGS_BLIZZARD_ROLEPLAYING",
		fallback = "Roleplaying",
		group = "interests",
		color = { r = 0.96, g = 0.48, b = 0.67, a = 1 },
		defaultIcon = "roleplaying",
		order = 70,
	},
	{
		id = "blizzard:damager",
		enumKey = "DamagerRole",
		enumFallback = 7,
		labelKey = "FRIEND_TAGS_BLIZZARD_DAMAGER",
		fallback = "DPS",
		group = "roles",
		color = { r = 0.86, g = 0.34, b = 0.31, a = 1 },
		defaultIcon = "damager",
		order = 80,
	},
	{
		id = "blizzard:healer",
		enumKey = "HealerRole",
		enumFallback = 8,
		labelKey = "FRIEND_TAGS_BLIZZARD_HEALER",
		fallback = "Healer",
		group = "roles",
		color = { r = 0.32, g = 0.78, b = 0.40, a = 1 },
		defaultIcon = "healer",
		order = 90,
	},
	{
		id = "blizzard:tank",
		enumKey = "TankRole",
		enumFallback = 9,
		labelKey = "FRIEND_TAGS_BLIZZARD_TANK",
		fallback = "Tank",
		group = "roles",
		color = { r = 0.36, g = 0.56, b = 0.93, a = 1 },
		defaultIcon = "tank",
		order = 100,
	},
}

FriendTags.DEFAULT_SETTINGS = DEFAULT_SETTINGS
FriendTags.BLIZZARD_TAGS = BLIZZARD_TAGS
FriendTags.ICON_OPTIONS = ICON_OPTIONS

local BLIZZARD_TAG_BY_ID = {}
for _, tag in ipairs(BLIZZARD_TAGS) do
	BLIZZARD_TAG_BY_ID[tag.id] = tag
end

local ROLE_ICON_KEY_BY_TAG_ID = {
	["blizzard:damager"] = "damager",
	["blizzard:healer"] = "healer",
	["blizzard:tank"] = "tank",
}
local DEFAULT_ROLE_CHIP_ICON_OFFSET_X = 0.5

local function T(key, fallback)
	local L = BFL and BFL.L
	return (L and key and L[key]) or fallback
end

local function IsSecret(value)
	return BFL and BFL.IsSecret and BFL:IsSecret(value)
end

local function Trim(value)
	if type(value) ~= "string" then
		return nil
	end
	if strtrim then
		value = strtrim(value)
	else
		value = value:gsub("^%s+", ""):gsub("%s+$", "")
	end
	if value == "" then
		return nil
	end
	return value
end

local function CopyColor(color, fallback)
	color = type(color) == "table" and color or fallback
	if type(color) ~= "table" then
		return { r = 0.50, g = 0.78, b = 1.00, a = 1 }
	end
	return {
		r = tonumber(color.r) or 0.50,
		g = tonumber(color.g) or 0.78,
		b = tonumber(color.b) or 1.00,
		a = color.a == nil and 1 or (tonumber(color.a) or 1),
	}
end

local function CopyTexCoord(texCoord)
	if type(texCoord) ~= "table" then
		return nil
	end
	return {
		tonumber(texCoord[1]) or 0,
		tonumber(texCoord[2]) or 1,
		tonumber(texCoord[3]) or 0,
		tonumber(texCoord[4]) or 1,
	}
end

local function HasAny(set)
	if type(set) ~= "table" then
		return false
	end
	for _, enabled in pairs(set) do
		if enabled then
			return true
		end
	end
	return false
end

local function IsUsableFriendUID(uid)
	if type(uid) ~= "string" and type(uid) ~= "number" then
		return false
	end
	if IsSecret(uid) then
		return false
	end
	uid = tostring(uid)
	if uid == "" or uid == "bnet_unknown" or uid == "wow_unknown" then
		return false
	end
	return true
end

local function CopySet(set)
	local result = {}
	if type(set) == "table" then
		for key, value in pairs(set) do
			if value == true then
				result[key] = true
			elseif type(key) == "number" and type(value) == "string" then
				result[value] = true
			end
		end
	end
	return result
end

local function SameTagSet(left, right)
	for id, enabled in pairs(left) do
		if enabled == true and right[id] ~= true then return false end
	end
	for id, enabled in pairs(right) do
		if enabled == true and left[id] ~= true then return false end
	end
	return true
end

local function CountSet(set)
	local count = 0
	if type(set) == "table" then
		for _, enabled in pairs(set) do
			if enabled then
				count = count + 1
			end
		end
	end
	return count
end

local function SetToOrderedList(set, definitions)
	local list = {}
	if type(set) ~= "table" then
		return list
	end
	for _, def in ipairs(definitions or {}) do
		if set[def.id] then
			list[#list + 1] = def.id
		end
	end
	for id, enabled in pairs(set) do
		if enabled and not BLIZZARD_TAG_BY_ID[id] then
			list[#list + 1] = id
		end
	end
	return list
end

local function CopyProfile(profile)
	local copy = {}
	if type(profile) ~= "table" then
		return copy
	end
	for key, value in pairs(profile) do
		if key == "color" or key == "textColor" then
			copy[key] = CopyColor(value)
		elseif key == "iconColor" then
			copy[key] = type(value) == "table" and CopyColor(value) or nil
		elseif key == "texCoord" then
			copy[key] = CopyTexCoord(value)
		else
			copy[key] = value
		end
	end
	return copy
end

local function SameColor(a, b)
	a = type(a) == "table" and a or {}
	b = type(b) == "table" and b or {}
	return (tonumber(a.r) or 0) == (tonumber(b.r) or 0)
		and (tonumber(a.g) or 0) == (tonumber(b.g) or 0)
		and (tonumber(a.b) or 0) == (tonumber(b.b) or 0)
		and (a.a == nil and 1 or tonumber(a.a) or 1) == (b.a == nil and 1 or tonumber(b.a) or 1)
end

local function SameTexCoord(a, b)
	a = CopyTexCoord(a)
	b = CopyTexCoord(b)
	if not a and not b then
		return true
	elseif not a or not b then
		return false
	end
	return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end

local function NormalizeIconValue(value)
	if type(value) ~= "string" then
		return nil
	end
	value = value:gsub("/", "\\")
	value = value:lower()
	value = value:gsub("%.blp$", ""):gsub("%.tga$", "")
	return value
end

local function IsLegacyRoleIconValue(value, roleIcon)
	local normalized = NormalizeIconValue(value)
	if not normalized or type(roleIcon) ~= "table" then
		return false
	end
	for _, legacyValue in ipairs(roleIcon.legacyValues or {}) do
		if normalized == NormalizeIconValue(legacyValue) then
			return true
		end
	end
	return normalized == NormalizeIconValue(roleIcon.fallbackAtlas)
end

local function HasLegacyRoleIconOverride(profile, roleIcon)
	if type(profile) ~= "table" or type(roleIcon) ~= "table" then
		return false
	end
	if IsLegacyRoleIconValue(profile.iconValue, roleIcon)
		or IsLegacyRoleIconValue(profile.icon, roleIcon)
		or IsLegacyRoleIconValue(profile.atlas, roleIcon)
		or IsLegacyRoleIconValue(profile.fallbackAtlas, roleIcon) then
		return true
	end
	return NormalizeIconValue(profile.texture) == NormalizeIconValue(roleIcon.texture)
		and (profile.texCoord == nil or SameTexCoord(profile.texCoord, roleIcon.texCoord))
end

local function NormalizeRoleTagIconOverrides(db)
	if type(db) ~= "table" or type(db.friendTagProfiles) ~= "table" then
		return
	end
	for tagId, roleKey in pairs(ROLE_ICON_KEY_BY_TAG_ID) do
		local profile = db.friendTagProfiles[tagId]
		local roleIcon = ROLE_ICONS[roleKey]
		-- Current editor choices carry an explicit mode. Migrate only old implicit
		-- defaults, never a user's deliberate selection of a former default icon.
		if type(profile) == "table" and not NormalizeChipIconMode(profile.iconMode)
			and HasLegacyRoleIconOverride(profile, roleIcon) then
			profile.iconType = nil
			profile.iconValue = nil
			profile.icon = nil
			profile.atlas = nil
			profile.fallbackAtlas = nil
			profile.texture = nil
			profile.texCoord = nil
			if not next(profile) then
				db.friendTagProfiles[tagId] = nil
			end
		end
	end
end

local function NormalizeIconZoom(value)
	if value == true then
		return true
	elseif value == nil or value == false then
		return false
	end
	local zoom = tonumber(value)
	if not zoom or zoom <= 0 then
		return false
	end
	return math.max(0, math.min(0.45, zoom))
end

local function CopyIconInfo(source, fallback)
	source = type(source) == "table" and source or {}
	fallback = type(fallback) == "table" and fallback or {}

	local atlas = source.atlas ~= nil and source.atlas or fallback.atlas
	local fallbackAtlas = source.fallbackAtlas ~= nil and source.fallbackAtlas or fallback.fallbackAtlas
	local texture = source.texture ~= nil and source.texture or fallback.texture
	local sourceHasAtlas = type(source.atlas) == "string" and source.atlas ~= ""
	local iconType = source.iconType
	if not iconType then
		iconType = sourceHasAtlas and "atlas" or fallback.iconType
	end
	local iconValue = source.iconValue
	if iconValue == nil then
		if iconType == "atlas" then
			iconValue = source.atlas or fallback.atlas
		else
			iconValue = source.texture or source.icon or fallback.iconValue
		end
	end
	local icon = source.icon

	if not iconType then
		iconType = atlas and "atlas" or "texture"
	end
	if not iconValue then
		iconValue = iconType == "atlas" and atlas or texture or icon
	end
	if not texture and iconType == "texture" then
		texture = iconValue
	end
	if not icon then
		icon = iconType == "atlas" and iconValue or texture or iconValue or fallback.icon
	end
	local iconZoomValue = fallback.iconZoom
	if source.iconZoom ~= nil then
		iconZoomValue = source.iconZoom
	end
	local iconZoom = NormalizeIconZoom(iconZoomValue)

	return {
		iconType = iconType,
		iconValue = iconValue,
		icon = icon,
		atlas = atlas,
		fallbackAtlas = fallbackAtlas,
		texture = texture,
		texCoord = CopyTexCoord(source.texCoord) or CopyTexCoord(fallback.texCoord),
		iconZoom = iconZoom,
	}
end

local function GetIconInfo(iconID)
	if type(iconID) == "table" then
		return CopyIconInfo(iconID, { iconType = "texture", iconValue = TAG_ICON, icon = TAG_ICON, texture = TAG_ICON })
	end
	local option = iconID and ICON_OPTION_BY_ID[iconID]
	if option then
		return CopyIconInfo(option, { iconType = "texture", iconValue = TAG_ICON, icon = TAG_ICON, texture = TAG_ICON })
	end
	local texture = iconID or TAG_ICON
	return {
		iconType = "texture",
		iconValue = texture,
		icon = texture,
		texture = texture,
	}
end

local function GetIconTexture(iconID)
	local icon = GetIconInfo(iconID)
	return icon and (icon.texture or icon.icon or icon.iconValue) or TAG_ICON
end

local function NormalizeBoolean(value, defaultValue)
	if value == nil then
		return defaultValue
	end
	return value == true
end

local function NormalizeIconReference(value)
	if value == nil or value == false then
		return value
	end
	if type(value) == "number" then
		return value
	end
	return tostring(value)
end

local function CalculateTagSortOrder(tag)
	if type(tag) ~= "table" then
		return 0
	end
	local profile = tag.chipProfile
	if type(profile) == "table" and tonumber(profile.order) then
		return tonumber(profile.order)
	end
	return tonumber(tag.order) or 0
end

local function GetTagSortOrder(tag)
	if type(tag) ~= "table" then
		return 0
	end
	if tag._bflSortOrder ~= nil then
		return tag._bflSortOrder
	end
	return CalculateTagSortOrder(tag)
end

local function RefreshTagSortMetadata(tag)
	if type(tag) ~= "table" then
		return tag
	end
	tag._bflSortOrder = CalculateTagSortOrder(tag)
	tag._bflSortName = tag.name or tag.id or ""
	return tag
end

local function CompareTagDefinitions(a, b)
	local aOrder = GetTagSortOrder(a)
	local bOrder = GetTagSortOrder(b)
	if aOrder ~= bOrder then
		return aOrder < bOrder
	end
	local aName = type(a) == "table" and (a._bflSortName or a.name or a.id or "") or ""
	local bName = type(b) == "table" and (b._bflSortName or b.name or b.id or "") or ""
	if aName ~= bName then
		return aName < bName
	end
	local aId = type(a) == "table" and a.id or ""
	local bId = type(b) == "table" and b.id or ""
	return aId < bId
end

local EMPTY_TABLE = {}
if table.freeze then
	table.freeze(EMPTY_TABLE)
end

local function GetPopupEditBox(dialog)
	if not dialog then
		return nil
	end
	return dialog.editBox or dialog.EditBox or (_G[dialog:GetName() and (dialog:GetName() .. "EditBox") or ""])
end

local runtimeFriendCachesDirty = false

local function ClearRuntimeCaches()
	FriendTags.runtimeCache = nil
	runtimeFriendCachesDirty = false
end

local FRIEND_CACHE_ENTRY_LIMIT = 8192
local FRIEND_ASSIGNMENT_VERSION_LIMIT = 2048
local FRIEND_CACHE_TAG_SURFACES = { "default", "row", "search", "tooltip", "broker", "group", "menu", "filter" }

local function GetDefinitionVersion()
	return BFL.FriendTagsDefinitionVersion or BFL.FriendTagsVersion or 0
end

local function BumpDefinitionVersion()
	BFL.FriendTagsDefinitionVersion = (BFL.FriendTagsDefinitionVersion or BFL.FriendTagsVersion or 0) + 1
	BFL.FriendTagsVersion = (BFL.FriendTagsVersion or 0) + 1
	return BFL.FriendTagsDefinitionVersion
end

local function BumpAssignmentVersion()
	BFL.FriendTagsAssignmentVersion = (BFL.FriendTagsAssignmentVersion or 0) + 1
	BFL.FriendTagsVersion = (BFL.FriendTagsVersion or 0) + 1
	return BFL.FriendTagsAssignmentVersion
end

local function UpdateAssignmentVersionFromUID(versions, version, uid)
	if IsUsableFriendUID(uid) then
		local uidVersion = versions[tostring(uid)]
		if uidVersion and uidVersion > version then
			return uidVersion
		end
	end
	return version
end

local function MarkAssignmentUID(self, version, uid)
	if not IsUsableFriendUID(uid) then return end
	local key = tostring(uid)
	local versions = self.friendAssignmentVersions
	if versions[key] == nil then
		local count = (self.friendAssignmentVersionCount or 0) + 1
		if count > FRIEND_ASSIGNMENT_VERSION_LIMIT then
			wipe(versions)
			self.allFriendAssignmentsVersion = version
			count = 1
		end
		self.friendAssignmentVersionCount = count
	end
	versions[key] = version
end

local function RefreshRuntimeCacheMetadata(self)
	local cache = self and self.runtimeCache
	if not cache then
		return
	end
	cache.definitionVersion = GetDefinitionVersion()
	cache.streamerModeActive = BetterFriendlistDB and BetterFriendlistDB.streamerModeActive == true or false
end

local function ClearRuntimeFriendCaches(cache)
	if not cache then
		return
	end
	if type(cache.blizzardTagSets) == "table" then wipe(cache.blizzardTagSets) else cache.blizzardTagSets = {} end
	if type(cache.customTagSets) == "table" then wipe(cache.customTagSets) else cache.customTagSets = {} end
	if type(cache.tagsByFriendSurface) == "table" then wipe(cache.tagsByFriendSurface) else cache.tagsByFriendSurface = {} end
	if type(cache.searchTextByFriend) == "table" then wipe(cache.searchTextByFriend) else cache.searchTextByFriend = {} end
	if type(cache.tooltipTextByFriend) == "table" then wipe(cache.tooltipTextByFriend) else cache.tooltipTextByFriend = {} end
	if type(cache.brokerTextByFriend) == "table" then wipe(cache.brokerTextByFriend) else cache.brokerTextByFriend = {} end
	cache.friendCacheEntries = 0
end

local IDLE_PRESENTATION_SURFACES = { row = true, group = true, tooltip = true, menu = true }

function FriendTags:ReleaseIdlePresentationCaches(roster)
	local cache = self.runtimeCache
	if not cache then return end

	local retained, removed = {}, 0
	for key, value in pairs(cache.tagsByFriendSurface) do
		if IDLE_PRESENTATION_SURFACES[key:match("^[^|]+")] then
			removed = removed + 1
		else
			retained[key] = value
		end
	end
	if removed > 0 then cache.tagsByFriendSurface = retained end
	for _ in pairs(cache.tooltipTextByFriend) do removed = removed + 1 end
	if next(cache.tooltipTextByFriend) then cache.tooltipTextByFriend = {} end
	cache.menuTagLayouts = nil
	cache.friendCacheEntries = math.max(0, (cache.friendCacheEntries or 0) - removed)

	for _, friend in ipairs(roster or {}) do
		local keys = friend._bflFriendTagsCacheKeys
		if keys and (keys.row or keys.group or keys.tooltip or keys.menu or keys.tooltipText or keys.tooltipTextNoLegacy) then
			local retainedKeys = {}
			for surface, key in pairs(keys) do
				if not IDLE_PRESENTATION_SURFACES[surface] and surface ~= "tooltipText" and surface ~= "tooltipTextNoLegacy" then
					retainedKeys[surface] = key
				end
			end
			friend._bflFriendTagsCacheKeys = retainedKeys
		end
	end
end

local function StoreFriendCacheValue(cache, map, key, value)
	if map[key] == nil then
		if (cache.friendCacheEntries or 0) >= FRIEND_CACHE_ENTRY_LIMIT then
			ClearRuntimeFriendCaches(cache)
		end
		cache.friendCacheEntries = (cache.friendCacheEntries or 0) + 1
	end
	map[key] = value
end

local function RefreshSurfaces(refreshCallback, options)
	options = options or {}
	if options.definitionVersion ~= false then
		BumpDefinitionVersion()
	end
	if options.settingsVersion ~= false then
		BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
	end
	if options.clearCaches == false then
		RefreshRuntimeCacheMetadata(FriendTags)
	else
		ClearRuntimeCaches()
	end
	local PreviewMode = BFL:GetModule("PreviewMode")
	if PreviewMode and PreviewMode.OnSettingChanged then
		PreviewMode:OnSettingChanged("friendTags")
	end
	local editor = BFL:GetModule("FriendTagEditor")
	if editor and editor.RefreshVisiblePreview then editor:RefreshVisiblePreview() end
	local broker = BFL:GetModule("Broker")
	if broker and broker.ScheduleObservedTooltipRefresh then broker:ScheduleObservedTooltipRefresh() end
	if broker and broker.ScheduleBrokerTextUpdate then broker:ScheduleBrokerTextUpdate() end
	if type(refreshCallback) == "function" then
		refreshCallback()
	elseif BFL.ScheduleFriendsListRefresh then
		BFL:ScheduleFriendsListRefresh("friend-tags", 0.05)
	elseif BFL.ForceRefreshFriendsList then
		BFL:ForceRefreshFriendsList()
	end
end

local function NormalizeTagName(name)
	name = Trim(name)
	if not name then
		return nil
	end
	-- EditBox:SetMaxLetters counts characters. Cut before the 33rd UTF-8 lead byte.
	if #name > 32 then
		local letters = 0
		for index in name:gmatch("()[^\128-\191]") do
			letters = letters + 1
			if letters > 32 then return name:sub(1, index - 1) end
		end
	end
	return name
end

-- The prefix keeps localized built-in names separate from saved custom names.
local BUILTIN_SECTIONS = {
	{ id = "|interests", labelKey = "FRIEND_TAGS_INTERESTS_SECTION", fallback = "Interests" },
	{ id = "|roles", labelKey = "FRIEND_TAGS_ROLES_SECTION", fallback = "Roles" },
	{ id = "|custom", labelKey = "FRIEND_TAGS_CUSTOM_SECTION", fallback = "Custom Tags" },
}
local BUILTIN_SECTION_BY_ID = {}
for index, section in ipairs(BUILTIN_SECTIONS) do
	section.order = index
	BUILTIN_SECTION_BY_ID[section.id] = section
end

local function NormalizeSectionName(name)
	return type(name) == "string" and Trim((name:gsub("[|%c]", " "))) or nil
end

local function NormalizeSectionOverride(value)
	if value == false or BUILTIN_SECTION_BY_ID[value] then return value end
	return NormalizeSectionName(value)
end

local function HasTagSection(sections, id)
	local record = sections[id]
	if BUILTIN_SECTION_BY_ID[id] then
		return type(record) ~= "table" or record.deleted ~= true
	end
	return type(record) == "table" and NormalizeSectionName(id) == id
end

local function ResolveTagSection(tag, override, sections)
	local section = NormalizeSectionOverride(override)
	if section == nil then
		section = tag.group and ("|" .. tag.group) or "|custom"
	end
	if section and HasTagSection(sections, section) then return section end
end

local function AddUniqueUID(target, seen, uid)
	if not IsUsableFriendUID(uid) then
		return
	end
	uid = tostring(uid)
	if seen[uid] then
		return
	end
	seen[uid] = true
	target[#target + 1] = uid
end

local function GetWoWFriendUID(name, realm)
	name = Trim(name)
	if not name then
		return nil
	end
	local fullName = BFL.NormalizePlayerIdentityName and BFL.NormalizePlayerIdentityName(name, realm)
		or (realm and realm ~= "" and (name .. "-" .. realm) or name)
	if BFL.NormalizeWoWFriendName then
		fullName = BFL:NormalizeWoWFriendName(fullName) or fullName
	end
	return fullName and ("wow_" .. fullName) or nil
end

local function GetFriendUIDsFromLegacyContactKey(contactKey)
	local uids = {}
	local seen = {}
	if type(contactKey) ~= "string" or contactKey == "" then
		return uids
	end

	local bnetValue = contactKey:match("^bnet:(.+)$")
	if bnetValue then
		AddUniqueUID(uids, seen, "bnet_" .. bnetValue)
		return uids
	end

	local playerValue = contactKey:match("^player:(.+)$")
	if playerValue then
		AddUniqueUID(uids, seen, GetWoWFriendUID(playerValue))
		return uids
	end

	if contactKey:match("^bnet_") or contactKey:match("^wow_") then
		AddUniqueUID(uids, seen, contactKey)
	end
	return uids
end

local function FindCustomTagIdByName(db, name)
	local normalizedName = name and name:lower()
	if not normalizedName then
		return nil
	end
	for id, def in pairs(db.customFriendTags or {}) do
		if type(def) == "table" and type(def.name) == "string" and def.name:lower() == normalizedName then
			return id
		end
	end
	return nil
end

local function EnsureMigratedCustomTag(db, legacyTagId, legacyTag)
	if type(db) ~= "table" or type(legacyTagId) ~= "string" or type(legacyTag) ~= "table" then
		return nil
	end
	local name = NormalizeTagName(legacyTag.name or legacyTagId)
	if not name then
		return nil
	end

	db.friendTagsLegacyContactMemoryTagMap = db.friendTagsLegacyContactMemoryTagMap or {}
	local mappedId = db.friendTagsLegacyContactMemoryTagMap[legacyTagId]
	if mappedId and db.customFriendTags[mappedId] then
		return mappedId
	end

	local existingId = FindCustomTagIdByName(db, name)
	if existingId then
		db.friendTagsLegacyContactMemoryTagMap[legacyTagId] = existingId
		return existingId
	end

	local id = CUSTOM_PREFIX .. tostring(db.nextCustomFriendTagID)
	db.nextCustomFriendTagID = db.nextCustomFriendTagID + 1
	local now = time and time() or 0
	db.customFriendTags[id] = {
		id = id,
		name = name,
		source = SOURCE_CUSTOM,
		enabled = true,
		order = tonumber(legacyTag.order) or (1000 + db.nextCustomFriendTagID),
		createdAt = now,
		updatedAt = now,
		color = CopyColor(legacyTag.color, { r = 0.64, g = 0.86, b = 0.56, a = 1 }),
		iconType = "texture",
		iconValue = TAG_ICON,
		icon = TAG_ICON,
	}
	db.friendTagsLegacyContactMemoryTagMap[legacyTagId] = id
	return id
end

local function GetEnumValue(def)
	if Enum and Enum.BattleNetFriendTag and Enum.BattleNetFriendTag[def.enumKey] ~= nil then
		return Enum.BattleNetFriendTag[def.enumKey]
	end
	return def.enumFallback
end

function FriendTags:IsBlizzardTagSupported(tagOrDefinition, battleNetAPI)
	local def = type(tagOrDefinition) == "table" and tagOrDefinition or BLIZZARD_TAG_BY_ID[tagOrDefinition]
	if not def then
		return false
	end
	battleNetAPI = battleNetAPI or C_BattleNet
	local evaluator = battleNetAPI and battleNetAPI.IsFriendTagSupportedForCurrentGameType
	if type(evaluator) ~= "function" then
		return true
	end
	local ok, supported = pcall(evaluator, GetEnumValue(def))
	return ok and not IsSecret(supported) and supported == true
end

function FriendTags:BuildSupportedBlizzardTagPayload(tagIds, battleNetAPI)
	local desired = CopySet(tagIds)
	local enumTags = {}
	for tagId in pairs(desired) do
		if not self:IsBlizzardTagSupported(tagId, battleNetAPI) then
			desired[tagId] = nil
		end
	end
	for _, def in ipairs(BLIZZARD_TAGS) do
		if desired[def.id] and self:IsBlizzardTagSupported(def, battleNetAPI) then
			enumTags[#enumTags + 1] = GetEnumValue(def)
		end
	end
	return desired, enumTags
end

local function FilterSupportedBlizzardTagSet(set)
	local filtered = {}
	for tagId, enabled in pairs(type(set) == "table" and set or {}) do
		if enabled and FriendTags:IsBlizzardTagSupported(tagId) then
			filtered[tagId] = true
		end
	end
	return filtered
end

local function GetEnumToTagIdMap()
	if FriendTags.enumToTagIdMap then
		return FriendTags.enumToTagIdMap
	end
	local map = {}
	for _, def in ipairs(BLIZZARD_TAGS) do
		if FriendTags:IsBlizzardTagSupported(def) then
			map[GetEnumValue(def)] = def.id
		end
	end
	FriendTags.enumToTagIdMap = map
	return map
end

local function GetLocalizedTagName(def)
	if not def then
		return nil
	end
	if def.enumKey and SocialUIUtil and SocialUIUtil.GetLabelForBattleNetFriendTag then
		local ok, label = pcall(SocialUIUtil.GetLabelForBattleNetFriendTag, GetEnumValue(def))
		if ok and type(label) == "string" and label ~= "" then
			return label
		end
	end
	return T(def.labelKey, def.name or def.fallback or def.id)
end

local function FindConflictingTagName(self, name, ignoredTagId, pendingNames)
	name = NormalizeTagName(name)
	if not name then
		return nil
	end
	local normalizedName = name:lower()
	local function Matches(value)
		value = NormalizeTagName(value)
		return value and value:lower() == normalizedName
	end

	for _, def in ipairs(BLIZZARD_TAGS) do
		if FriendTags:IsBlizzardTagSupported(def)
			and def.id ~= ignoredTagId
			and (Matches(GetLocalizedTagName(def)) or Matches(def.fallback))
		then
			return def.id, SOURCE_BLIZZARD
		end
	end

	local db = self:NormalizeDB()
	for id, def in pairs(db.customFriendTags or {}) do
		if id ~= ignoredTagId and type(def) == "table" and Matches(pendingNames and pendingNames[id] or def.name) then
			return id, SOURCE_CUSTOM
		end
	end
	return nil
end

local function ValidateCustomTagRename(self, db, tagId, name, pendingNames)
	name = NormalizeTagName(name)
	local def = type(tagId) == "string" and db.customFriendTags[tagId]
	if type(def) ~= "table" or not name then return nil, "invalidTag" end
	local conflictingId, source = FindConflictingTagName(self, name, tagId, pendingNames)
	if conflictingId then return nil, source == SOURCE_BLIZZARD and "reservedName" or "exists" end
	return def, name
end

local function SetCustomTagName(def, name)
	def.name = name
	def.updatedAt = time and time() or def.updatedAt
end

local function GetRuntimeCache(self)
	local db = BetterFriendlistDB
	local cache = self.runtimeCache
	local definitionVersion = GetDefinitionVersion()
	local streamerModeActive = db and db.streamerModeActive == true or false
	local settings = db and db.friendTagSettings
	local profiles = db and db.friendTagProfiles
	local customDefinitions = db and db.customFriendTags
	local customAssignments = db and db.friendCustomTags
	local blizzardAssignments = db and db.friendBlizzardTags

	if
		cache
		and cache.db == db
		and cache.definitionVersion == definitionVersion
		and cache.streamerModeActive == streamerModeActive
		and cache.settings == settings
		and cache.profiles == profiles
		and cache.customDefinitions == customDefinitions
		and cache.customAssignments == customAssignments
		and cache.blizzardAssignments == blizzardAssignments
	then
		if runtimeFriendCachesDirty then
			ClearRuntimeFriendCaches(cache)
			runtimeFriendCachesDirty = false
		end
		return cache
	end

	cache = {
		db = db,
		definitionVersion = definitionVersion,
		streamerModeActive = streamerModeActive,
		settings = settings,
		profiles = profiles,
		customDefinitions = customDefinitions,
		customAssignments = customAssignments,
		blizzardAssignments = blizzardAssignments,
		blizzardTagDefinitions = nil,
		customTagDefinitions = nil,
		allTagDefinitions = nil,
		tagDefinitionById = nil,
		defaultChipProfiles = {},
		chipProfiles = {},
		displayBySurface = {},
		tagSurfaceVisibility = {},
		blizzardTagSets = {},
		customTagSets = {},
		tagsByFriendSurface = {},
		searchTextByFriend = {},
		tooltipTextByFriend = {},
		brokerTextByFriend = {},
	}
	self.runtimeCache = cache
	runtimeFriendCachesDirty = false
	return cache
end

local function GetFriendCacheKey(self, friend, surface, explicitUID)
	local surfaceKey = tostring(surface or "")
	if type(friend) == "table" and explicitUID == nil then
		local friendsVersion = BFL.FriendsListVersion or 0
		local cacheKeys = friend._bflFriendTagsCacheKeys
		if friend._bflFriendTagsCacheKeyVersion ~= friendsVersion then
			cacheKeys = {}
			friend._bflFriendTagsCacheKeys = cacheKeys
			friend._bflFriendTagsCacheKeyVersion = friendsVersion
		end
		local cached = cacheKeys[surfaceKey]
		if cached then
			return cached
		end

		local uid = self:GetFriendUID(friend)
		uid = uid or friend.uid or friend.battleTag or friend.bnetAccountID or friend.name or friend.characterName
		local cacheKey = surfaceKey .. "|" .. tostring(friend.type or "") .. "|" .. tostring(uid or "")
		cacheKeys[surfaceKey] = cacheKey
		return cacheKey
	end

	local uid = self:GetFriendUID(friend, explicitUID)
	local friendType
	if type(friend) == "table" then
		uid = uid or friend.uid or friend.battleTag or friend.bnetAccountID or friend.name or friend.characterName
		friendType = friend.type
	else
		uid = uid or friend
	end
	return surfaceKey .. "|" .. tostring(friendType or "") .. "|" .. tostring(uid or "")
end

local function ClearFriendRuntimeCaches(self, friend, explicitUID)
	local cache = self and self.runtimeCache
	if not cache then
		return
	end

	local function clearForUID(uid)
		if not IsUsableFriendUID(uid) then
			return
		end
		uid = tostring(uid)
		local function clearKey(map, surface)
			if type(map) ~= "table" then
				return
			end
			map[tostring(surface or "") .. "||" .. uid] = nil
			map[tostring(surface or "") .. "|bnet|" .. uid] = nil
			map[tostring(surface or "") .. "|wow|" .. uid] = nil
			if type(friend) == "table" and friend.type and friend.type ~= "bnet" and friend.type ~= "wow" then
				map[tostring(surface or "") .. "|" .. tostring(friend.type) .. "|" .. uid] = nil
			end
		end
		for _, surface in ipairs(FRIEND_CACHE_TAG_SURFACES) do
			clearKey(cache.tagsByFriendSurface, surface)
		end
		clearKey(cache.blizzardTagSets, "blizzardSet")
		clearKey(cache.customTagSets, "customSet")
		clearKey(cache.searchTextByFriend, "searchText")
		clearKey(cache.tooltipTextByFriend, "tooltipText")
		clearKey(cache.tooltipTextByFriend, "tooltipTextNoLegacy")
		clearKey(cache.brokerTextByFriend, "brokerText")
	end

	clearForUID(explicitUID)
	clearForUID(self:GetFriendUID(friend, explicitUID))
	if type(friend) == "table" then
		clearForUID(friend.uid)
		if friend.battleTag and not IsSecret(friend.battleTag) then
			clearForUID("bnet_" .. tostring(friend.battleTag))
		end
		if friend.bnetAccountID and not IsSecret(friend.bnetAccountID) then
			clearForUID("bnet_" .. tostring(friend.bnetAccountID))
		end
		clearForUID(GetWoWFriendUID(friend.name or friend.characterName, friend.realmName))
		friend._bflFriendTagsCacheKeys = nil
		friend._bflFriendTagsCacheKeyVersion = nil
		friend._bflFriendTagsRelatedUIDs = nil
		friend._bflFriendTagsRelatedUIDVersion = nil
	elseif type(friend) == "string" then
		clearForUID(friend)
	end
end

local function MarkFriendAssignmentVersion(self, friend, explicitUID)
	local version = BumpAssignmentVersion()
	self.friendAssignmentVersions = self.friendAssignmentVersions or {}

	MarkAssignmentUID(self, version, explicitUID)
	for _, uid in ipairs(self:GetRelatedFriendUIDs(friend, explicitUID)) do
		MarkAssignmentUID(self, version, uid)
	end
	if type(friend) == "table" then
		MarkAssignmentUID(self, version, friend.uid)
		if friend.battleTag and not IsSecret(friend.battleTag) then
			MarkAssignmentUID(self, version, "bnet_" .. tostring(friend.battleTag))
		end
		if friend.bnetAccountID and not IsSecret(friend.bnetAccountID) then
			MarkAssignmentUID(self, version, "bnet_" .. tostring(friend.bnetAccountID))
		end
		MarkAssignmentUID(self, version, GetWoWFriendUID(friend.name or friend.characterName, friend.realmName))
	elseif type(friend) == "string" then
		MarkAssignmentUID(self, version, friend)
	end

	return version
end

local function RefreshFriendAssignment(refreshCallback, friend, explicitUID, suppressRefresh)
	if friend ~= nil or explicitUID ~= nil then
		MarkFriendAssignmentVersion(FriendTags, friend, explicitUID)
	else
		BumpAssignmentVersion()
		FriendTags.allFriendAssignmentsVersion = BFL.FriendTagsAssignmentVersion or 0
	end
	RefreshRuntimeCacheMetadata(FriendTags)
	if friend ~= nil or explicitUID ~= nil then
		ClearFriendRuntimeCaches(FriendTags, friend, explicitUID)
	else
		ClearRuntimeFriendCaches(FriendTags.runtimeCache)
	end
	if suppressRefresh then
		return
	end
	local editor = BFL:GetModule("FriendTagEditor")
	if editor and editor.RefreshVisiblePreview then editor:RefreshVisiblePreview() end
	local broker = BFL:GetModule("Broker")
	if broker and broker.ScheduleObservedTooltipRefresh then broker:ScheduleObservedTooltipRefresh() end
	if broker and broker.ScheduleBrokerTextUpdate then broker:ScheduleBrokerTextUpdate() end
	if type(refreshCallback) == "function" then
		refreshCallback()
	elseif BFL.ScheduleFriendsListRefresh then
		BFL:ScheduleFriendsListRefresh("friend-tags-assignment", 0.05)
	elseif BFL.ForceRefreshFriendsList then
		BFL:ForceRefreshFriendsList()
	end
end

function FriendTags:InvalidateFriendAssignment(friend, explicitUID)
	RefreshFriendAssignment(nil, friend, explicitUID, true)
end

local function DeferAllFriendAssignmentRefresh()
	if runtimeFriendCachesDirty then
		return
	end
	BumpAssignmentVersion()
	FriendTags.allFriendAssignmentsVersion = BFL.FriendTagsAssignmentVersion or 0
	RefreshRuntimeCacheMetadata(FriendTags)
	runtimeFriendCachesDirty = true
end

function FriendTags:GetDefinitionVersion()
	return GetDefinitionVersion()
end

function FriendTags:GetAssignmentVersion()
	return BFL.FriendTagsAssignmentVersion or 0
end

function FriendTags:GetFriendAssignmentVersion(friend, explicitUID)
	local version = self.allFriendAssignmentsVersion or 0
	local versions = self.friendAssignmentVersions
	if not versions then
		return version
	end
	local persistentCacheKey = self:GetFriendUID(friend, explicitUID)
	local globalVersion = BFL.FriendTagsAssignmentVersion or 0
	local friendsVersion = BFL.FriendsListVersion or 0
	if type(friend) == "table" and explicitUID == nil then
		if
			friend._bflFriendTagsAssignmentFriendsVersion == friendsVersion
			and friend._bflFriendTagsAssignmentGlobalVersion == globalVersion
		then
			return friend._bflFriendTagsAssignmentVersion or version
		end
	end

	-- A friend can move between the Battle.net account, BattleTag, and WoW
	-- character aliases without its row being rebuilt. Check those scalar aliases
	-- directly here: GetRelatedFriendUIDs is useful to callers that need a list,
	-- but allocating that list and its deduplication table on this row hotpath is
	-- unnecessary. Duplicate lookups are harmless and keep the exact alias set.
	version = UpdateAssignmentVersionFromUID(versions, version, persistentCacheKey)
	version = UpdateAssignmentVersionFromUID(versions, version, explicitUID)
	if type(friend) == "table" then
		version = UpdateAssignmentVersionFromUID(versions, version, friend.uid)
		if friend.battleTag and not IsSecret(friend.battleTag) then
			version = UpdateAssignmentVersionFromUID(versions, version, "bnet_" .. tostring(friend.battleTag))
		end
		if friend.bnetAccountID and not IsSecret(friend.bnetAccountID) then
			version = UpdateAssignmentVersionFromUID(versions, version, "bnet_" .. tostring(friend.bnetAccountID))
		end
		version = UpdateAssignmentVersionFromUID(versions, version, GetWoWFriendUID(friend.name or friend.characterName, friend.realmName))
		if friend.type == "bnet" then
			local gameAccountInfo = type(friend.gameAccountInfo) == "table" and friend.gameAccountInfo or nil
			version = UpdateAssignmentVersionFromUID(
				versions,
				version,
				GetWoWFriendUID(
					friend.characterName or (gameAccountInfo and gameAccountInfo.characterName),
					friend.realmName or (gameAccountInfo and gameAccountInfo.realmName)
				)
			)
		end
		if explicitUID == nil then
			friend._bflFriendTagsAssignmentFriendsVersion = friendsVersion
			friend._bflFriendTagsAssignmentGlobalVersion = globalVersion
			friend._bflFriendTagsAssignmentVersion = version
		end
	elseif type(friend) == "string" then
		version = UpdateAssignmentVersionFromUID(versions, version, friend)
	end
	return version
end

function FriendTags:NormalizeDB()
	if not BetterFriendlistDB then
		BetterFriendlistDB = {}
	end
	if self.normalizedDB ~= BetterFriendlistDB then
		self.normalizedDB = BetterFriendlistDB
		self.normalizedDBReady = false
		self.roleIconNormalizedDB = nil
		self.friendAssignmentVersions = {}
		self.friendAssignmentVersionCount = 0
		self.allFriendAssignmentsVersion = BFL.FriendTagsAssignmentVersion or 0
		ClearRuntimeCaches()
	end
	if self.normalizedDBReady then
		local definitionsChanged = self.normalizedSettings ~= BetterFriendlistDB.friendTagSettings
			or self.normalizedProfiles ~= BetterFriendlistDB.friendTagProfiles
			or self.normalizedCustomDefinitions ~= BetterFriendlistDB.customFriendTags
		local assignmentsChanged = self.normalizedCustomAssignments ~= BetterFriendlistDB.friendCustomTags
			or self.normalizedBlizzardAssignments ~= BetterFriendlistDB.friendBlizzardTags
		local migrationStateChanged = self.normalizedLegacyMap
			~= BetterFriendlistDB.friendTagsLegacyContactMemoryTagMap
		local schemaChanged = BetterFriendlistDB.friendTagsSchemaVersion ~= SCHEMA_VERSION
		if definitionsChanged or assignmentsChanged or migrationStateChanged or schemaChanged then
			self.normalizedDBReady = false
			self.roleIconNormalizedDB = nil
			self.friendAssignmentVersions = {}
			self.friendAssignmentVersionCount = 0
			if definitionsChanged or migrationStateChanged or schemaChanged then
				BumpDefinitionVersion()
			end
			if assignmentsChanged or migrationStateChanged then
				self.allFriendAssignmentsVersion = BumpAssignmentVersion()
			end
			ClearRuntimeCaches()
		end
	end
	if self.normalizedDBReady then
		return BetterFriendlistDB
	end

	BetterFriendlistDB.friendTagSettings = BetterFriendlistDB.friendTagSettings or {}
	for key, value in pairs(DEFAULT_SETTINGS) do
		if BetterFriendlistDB.friendTagSettings[key] == nil then
			BetterFriendlistDB.friendTagSettings[key] = value
		end
	end

	BetterFriendlistDB.friendTagProfiles = BetterFriendlistDB.friendTagProfiles or {}
	local sections = BetterFriendlistDB.friendTagSettings.sections
	if type(sections) ~= "table" then sections = {} end
	BetterFriendlistDB.friendTagSettings.sections = sections
	-- Development profiles originally stored section names only on the tags.
	for _, profile in pairs(BetterFriendlistDB.friendTagProfiles) do
		local section = type(profile) == "table" and NormalizeSectionOverride(profile.section)
		if section and not BUILTIN_SECTION_BY_ID[section] and type(sections[section]) ~= "table" then
			sections[section] = {}
		end
	end
	BetterFriendlistDB.customFriendTags = BetterFriendlistDB.customFriendTags or {}
	BetterFriendlistDB.friendCustomTags = BetterFriendlistDB.friendCustomTags or {}
	BetterFriendlistDB.friendBlizzardTags = BetterFriendlistDB.friendBlizzardTags or {}
	BetterFriendlistDB.friendTagsLegacyContactMemoryTagMap =
		BetterFriendlistDB.friendTagsLegacyContactMemoryTagMap or {}
	if BetterFriendlistDB.friendTagsLegacyContactMemoryMigrated == nil then
		BetterFriendlistDB.friendTagsLegacyContactMemoryMigrated = false
	end
	BetterFriendlistDB.nextCustomFriendTagID = tonumber(BetterFriendlistDB.nextCustomFriendTagID) or 1
	if self.roleIconNormalizedDB ~= BetterFriendlistDB then
		NormalizeRoleTagIconOverrides(BetterFriendlistDB)
		self.roleIconNormalizedDB = BetterFriendlistDB
	end
	if BetterFriendlistDB.friendTagsLegacyContactMemoryMigrated ~= true then
		self:MigrateLegacyContactMemoryTags(BetterFriendlistDB)
	end
	BetterFriendlistDB.friendTagsSchemaVersion = SCHEMA_VERSION
	BFL.FriendTagsVersion = BFL.FriendTagsVersion or 1
	BFL.FriendTagsDefinitionVersion = BFL.FriendTagsDefinitionVersion or BFL.FriendTagsVersion or 1
	BFL.FriendTagsAssignmentVersion = BFL.FriendTagsAssignmentVersion or 0
	self.normalizedSettings = BetterFriendlistDB.friendTagSettings
	self.normalizedProfiles = BetterFriendlistDB.friendTagProfiles
	self.normalizedCustomDefinitions = BetterFriendlistDB.customFriendTags
	self.normalizedCustomAssignments = BetterFriendlistDB.friendCustomTags
	self.normalizedBlizzardAssignments = BetterFriendlistDB.friendBlizzardTags
	self.normalizedLegacyMap = BetterFriendlistDB.friendTagsLegacyContactMemoryTagMap
	self.normalizedDBReady = true

	return BetterFriendlistDB
end

function FriendTags:MigrateLegacyContactMemoryTags(db)
	db = db or BetterFriendlistDB
	if type(db) ~= "table" or db.friendTagsLegacyContactMemoryMigrated == true then
		return 0, 0
	end

	local contactMemory = db.contactMemory
	if type(contactMemory) ~= "table" then
		db.friendTagsLegacyContactMemoryMigrated = true
		return 0, 0
	end

	if type(contactMemory.tags) ~= "table" or type(contactMemory.contacts) ~= "table" then
		db.friendTagsLegacyContactMemoryMigrated = true
		return 0, 0
	end

	local tagMap = db.friendTagsLegacyContactMemoryTagMap or {}
	local migratedTags = 0
	for legacyTagId, legacyTag in pairs(contactMemory.tags) do
		if type(legacyTag) == "table" then
			local customTagId = EnsureMigratedCustomTag(db, legacyTagId, legacyTag)
			if customTagId then
				tagMap[legacyTagId] = customTagId
				migratedTags = migratedTags + 1
			end
		end
	end
	db.friendTagsLegacyContactMemoryTagMap = tagMap

	local migratedAssignments = 0
	local contactsToRemove = {}
	for contactKey, contact in pairs(contactMemory.contacts) do
		if type(contact) == "table" and type(contact.tags) == "table" then
			local uids = GetFriendUIDsFromLegacyContactKey(contactKey)
			if #uids > 0 then
				for legacyTagId, enabled in pairs(contact.tags) do
					local customTagId = enabled and tagMap[legacyTagId]
					if customTagId then
						for _, uid in ipairs(uids) do
							local set = db.friendCustomTags[uid]
							if type(set) ~= "table" then
								set = {}
								db.friendCustomTags[uid] = set
							end
							if set[customTagId] ~= true then
								set[customTagId] = true
								migratedAssignments = migratedAssignments + 1
							end
						end
						contact.tags[legacyTagId] = nil
					end
				end
				if not HasAny(contact.tags) then
					contact.tags = nil
					if not contact.privateNote then
						contactsToRemove[#contactsToRemove + 1] = contactKey
					end
				end
			end
		end
	end
	for _, contactKey in ipairs(contactsToRemove) do
		contactMemory.contacts[contactKey] = nil
	end

	db.friendTagsLegacyContactMemoryMigrated = true
	if migratedAssignments > 0 or migratedTags > 0 then
		BumpDefinitionVersion()
		if migratedAssignments > 0 then
			BumpAssignmentVersion()
			self.allFriendAssignmentsVersion = BFL.FriendTagsAssignmentVersion or 0
		end
	end
	return migratedAssignments, migratedTags
end

function FriendTags:NormalizeFriendContext(friend, explicitUID)
	local normalized
	if type(friend) == "table" then
		local roster = BFL:GetModule("FriendsList")
		if roster and roster.CopyFriendRecord then
			normalized = roster:CopyFriendRecord(friend)
		else
			normalized = {}
			for key, value in pairs(friend) do normalized[key] = value end
		end
	elseif type(friend) == "string" then
		normalized = {
			uid = friend,
			type = friend:match("^bnet_") and "bnet" or "wow",
		}
	else
		normalized = {}
	end

	local uid = self:GetFriendUID(normalized, explicitUID)
	if uid then
		normalized.uid = uid
	elseif normalized.uid and not IsUsableFriendUID(normalized.uid) then
		normalized.uid = nil
	end

	if not normalized.type and normalized.uid then
		normalized.type = normalized.uid:match("^bnet_") and "bnet" or "wow"
	end
	return normalized
end

function FriendTags:GetSettings()
	local db = self:NormalizeDB()
	return db.friendTagSettings
end

local function NormalizeDynamicTagGroupHeaderStyle(style)
	if style == "text_color" or style == "chip" then return style end
	return "standard"
end

function FriendTags:GetSetting(key, fallback)
	local settings = self:GetSettings()
	local value = settings and settings[key]
	if key == "dynamicTagGroupFilter" then
		return value == "same_flavor_online" and value or "all"
	end
	if key == "dynamicTagGroupHeaderStyle" then
		return NormalizeDynamicTagGroupHeaderStyle(value)
	end
	if value == nil then
		if fallback ~= nil then
			return fallback
		end
		return DEFAULT_SETTINGS[key]
	end
	return value
end

function FriendTags:SetSetting(key, value, refreshCallback)
	if not key then
		return false
	end
	local settings = self:GetSettings()
	if key == "dynamicTagGroupFilter" then
		value = value == "same_flavor_online" and value or "all"
	end
	if key == "dynamicTagGroupHeaderStyle" then
		value = NormalizeDynamicTagGroupHeaderStyle(value)
	end
	if settings[key] == value then
		return false
	end
	settings[key] = value
	-- Dynamic groups only change display-list grouping. They do not alter tag
	-- definitions, assignments, row chips, search text, or tooltip contents.
	-- Keep those caches warm while still rebuilding the visible friend list.
	if key == "enableDynamicTagGroups" or key == "prioritizeDynamicTagGroups" or key == "dynamicTagGroupHeaderStyle"
		or key == "dynamicTagGroupFilter" then
		RefreshSurfaces(refreshCallback, {
			definitionVersion = false,
			clearCaches = false,
		})
	else
		RefreshSurfaces(refreshCallback)
	end
	return true
end

function FriendTags:ClearCaches()
	ClearRuntimeCaches()
end

function FriendTags:OnDatabaseImported()
	self.normalizedDBReady = false
	self.roleIconNormalizedDB = nil
	self.friendAssignmentVersions = {}
	self.friendAssignmentVersionCount = 0
	self.pendingBlizzardTagSets = {}
	self.pendingBlizzardTagWrites = {}
	BumpDefinitionVersion()
	self.allFriendAssignmentsVersion = BumpAssignmentVersion()
	ClearRuntimeCaches()
	self:NormalizeDB()
end

function FriendTags:Invalidate(reason, refreshCallback)
	RefreshSurfaces(refreshCallback)
end

function FriendTags:IsEnabled(runtimeCache)
	local cache = runtimeCache or GetRuntimeCache(self)
	if cache.isEnabled ~= nil then
		return cache.isEnabled
	end
	if not BetterFriendlistDB then
		cache.isEnabled = false
		return false
	end
	local settings = BetterFriendlistDB.friendTagSettings
	local enabled = (settings and settings.enabled) ~= false
	cache.isEnabled = enabled
	return enabled
end

function FriendTags:CanDisplayTags(surface, runtimeCache, previewStreamerMode, sampleSettings)
	if sampleSettings then
		if previewStreamerMode and sampleSettings.showTagsInStreamerMode ~= true then return false end
		if sampleSettings.enabled == false then return false end
		if surface == "row" then return sampleSettings.showRowChips ~= false end
		if surface == "tooltip" then return sampleSettings.showTooltipChips ~= false end
		if surface == "broker" then return sampleSettings.showBrokerChips ~= false end
		return true
	end
	if previewStreamerMode and self:GetSetting("showTagsInStreamerMode", false) ~= true then
		return false
	end
	surface = surface or "default"
	local cache = runtimeCache or GetRuntimeCache(self)
	if cache.displayBySurface[surface] ~= nil then
		return cache.displayBySurface[surface]
	end
	local featureEnabled = self:IsEnabled(cache)
	local canDisplay = featureEnabled
	local settings = BetterFriendlistDB and BetterFriendlistDB.friendTagSettings or EMPTY_TABLE
	if
		BetterFriendlistDB
		and BetterFriendlistDB.streamerModeActive
		and settings.showTagsInStreamerMode ~= true
	then
		canDisplay = false
	elseif not featureEnabled then
		canDisplay = (surface == "search" or surface == "menu" or surface == "filter")
			and self:AreBlizzardTagsEnabled(cache)
	elseif surface == "row" and settings.showRowChips == false then
		canDisplay = false
	elseif surface == "tooltip" and settings.showTooltipChips == false then
		canDisplay = false
	elseif surface == "broker" and settings.showBrokerChips == false then
		canDisplay = false
	end
	cache.displayBySurface[surface] = canDisplay
	return canDisplay
end

function FriendTags:IsBlizzardTagAPIAvailable()
	if BFL.IsRetail ~= true then
		return false
	end
	return C_BattleNet
		and type(C_BattleNet.AreFriendTagsEnabled) == "function"
		and type(C_BattleNet.SetFriendTags) == "function"
		and Enum
		and Enum.BattleNetFriendTag
end

function FriendTags:AreBlizzardTagsEnabled(runtimeCache)
	local cache = runtimeCache or GetRuntimeCache(self)
	if cache.blizzardTagsEnabled ~= nil then
		return cache.blizzardTagsEnabled
	end
	if not self:IsBlizzardTagAPIAvailable() then
		cache.blizzardTagsEnabled = false
		return false
	end
	if BFL.AreBattleNetFriendTagsEnabled then
		local ok, enabled = pcall(BFL.AreBattleNetFriendTagsEnabled)
		if ok then
			cache.blizzardTagsEnabled = enabled == true
			return cache.blizzardTagsEnabled
		end
	end
	local ok, enabled = pcall(C_BattleNet.AreFriendTagsEnabled)
	cache.blizzardTagsEnabled = ok and enabled == true
	return cache.blizzardTagsEnabled
end

function FriendTags:GetFriendUID(friend, explicitUID)
	if IsUsableFriendUID(explicitUID) then
		return tostring(explicitUID)
	end
	local friendType = type(friend)
	if friendType == "string" or friendType == "number" then
		return IsUsableFriendUID(friend) and tostring(friend) or nil
	end
	if friendType ~= "table" then
		return nil
	end

	local friendsVersion = BFL.FriendsListVersion or 0
	if friend._bflFriendTagsUIDVersion == friendsVersion then
		return friend._bflFriendTagsUID or nil
	end

	local uid
	if IsUsableFriendUID(friend.uid) then
		uid = tostring(friend.uid)
	elseif friend.type == "bnet" then
		local battleTag = friend.battleTag
		if battleTag and not IsSecret(battleTag) then
			uid = "bnet_" .. tostring(battleTag)
		end
		if not uid then
			local accountID = friend.bnetAccountID
			if accountID and not IsSecret(accountID) then
				uid = "bnet_" .. tostring(accountID)
			end
		end
	end

	if not uid then
		local name = friend.name or friend.characterName
		local realm = friend.realmName
		if name and BFL.NormalizeWoWFriendName then
			local normalized = BFL:NormalizeWoWFriendName(realm and (name .. "-" .. realm) or name)
			uid = normalized and ("wow_" .. normalized) or nil
		elseif name then
			uid = "wow_" .. tostring(name)
		end
	end

	friend._bflFriendTagsUIDVersion = friendsVersion
	friend._bflFriendTagsUID = uid or false
	return uid
end

function FriendTags:GetRelatedFriendUIDs(friend, explicitUID)
	local useFriendCache = type(friend) == "table" and explicitUID == nil
	if useFriendCache then
		local friendsVersion = BFL.FriendsListVersion or 0
		if
			friend._bflFriendTagsRelatedUIDVersion == friendsVersion
			and type(friend._bflFriendTagsRelatedUIDs) == "table"
		then
			return friend._bflFriendTagsRelatedUIDs
		end
	end

	local uids = {}
	local seen = {}
	AddUniqueUID(uids, seen, self:GetFriendUID(friend, explicitUID))

	if type(friend) ~= "table" then
		return uids
	end

	if friend.type == "bnet" then
		if friend.battleTag and not IsSecret(friend.battleTag) then
			AddUniqueUID(uids, seen, "bnet_" .. tostring(friend.battleTag))
		end
		if friend.bnetAccountID and not IsSecret(friend.bnetAccountID) then
			AddUniqueUID(uids, seen, "bnet_" .. tostring(friend.bnetAccountID))
		end

		local gameAccountInfo = type(friend.gameAccountInfo) == "table" and friend.gameAccountInfo or nil
		AddUniqueUID(
			uids,
			seen,
			GetWoWFriendUID(
				friend.characterName or (gameAccountInfo and gameAccountInfo.characterName),
				friend.realmName or (gameAccountInfo and gameAccountInfo.realmName)
			)
		)
	else
		AddUniqueUID(uids, seen, GetWoWFriendUID(friend.name or friend.characterName, friend.realmName))
	end

	if useFriendCache then
		friend._bflFriendTagsRelatedUIDs = uids
		friend._bflFriendTagsRelatedUIDVersion = BFL.FriendsListVersion or 0
	end
	return uids
end

local function GetRemovedBlizzardTagSet(settings)
	local removed = settings and settings.removedBlizzardTags
	return type(removed) == "table" and removed or EMPTY_TABLE
end

function FriendTags:GetRemovedBlizzardTags()
	local removed = GetRemovedBlizzardTagSet(self:GetSettings())
	local tags = {}
	for _, def in ipairs(BLIZZARD_TAGS) do
		if removed[def.id] == true then
			tags[#tags + 1] = { id = def.id, name = GetLocalizedTagName(def) }
		end
	end
	return tags
end

function FriendTags:SetBlizzardTagRemoved(tagId, removed, refreshCallback)
	if not BLIZZARD_TAG_BY_ID[tagId] then return false end
	local settings = self:GetSettings()
	local removedTags = GetRemovedBlizzardTagSet(settings)
	removed = removed == true
	if (removedTags[tagId] == true) == removed then return false end
	if removedTags == EMPTY_TABLE then
		removedTags = {}
		settings.removedBlizzardTags = removedTags
	end
	removedTags[tagId] = removed and true or nil
	RefreshSurfaces(refreshCallback)
	return true
end

function FriendTags:GetTagSections()
	local sections = self:GetSettings().sections
	local result = {}
	for _, section in ipairs(BUILTIN_SECTIONS) do
		local record = sections[section.id]
		if type(record) ~= "table" then record = EMPTY_TABLE end
		if record.deleted ~= true then
			result[#result + 1] = {
				id = section.id,
				name = T(section.labelKey, section.fallback),
				order = tonumber(record.order) or section.order,
				hidden = record.hidden == true,
			}
		end
	end
	for id, record in pairs(sections) do
		if not BUILTIN_SECTION_BY_ID[id] and HasTagSection(sections, id) then
			result[#result + 1] = { id = id, name = id, order = tonumber(record.order), hidden = record.hidden == true }
		end
	end
	table.sort(result, function(a, b)
		local aOrder, bOrder = a.order or math.huge, b.order or math.huge
		if aOrder ~= bOrder then return aOrder < bOrder end
		return a.id < b.id
	end)
	return result
end

function FriendTags:CreateTagSection(name, refreshCallback)
	name = NormalizeSectionName(name)
	if not name then return nil, "invalidName" end
	for _, section in ipairs(self:GetTagSections()) do
		if section.name == name then return nil, "exists" end
	end
	self:GetSettings().sections[name] = {}
	RefreshSurfaces(refreshCallback)
	return name
end

local function WriteTagSectionOrder(sections, ids)
	for order, id in ipairs(ids) do
		local record = type(sections[id]) == "table" and sections[id] or {}
		record.order = order
		sections[id] = record
	end
end

function FriendTags:SetTagSectionOrder(ids, refreshCallback)
	if type(ids) ~= "table" then return false end
	local sections = self:GetSettings().sections
	local available = {}
	local current = self:GetTagSections()
	if #ids ~= #current then return false end
	for _, section in ipairs(current) do available[section.id] = true end
	for index = 1, #current do
		local id = ids[index]
		if not available[id] then return false end
		available[id] = nil
	end
	WriteTagSectionOrder(sections, ids)
	RefreshSurfaces(refreshCallback)
	return true
end

function FriendTags:SetTagSectionHidden(id, hidden, refreshCallback)
	local sections = self:GetSettings().sections
	if not HasTagSection(sections, id) then return false end
	local record = type(sections[id]) == "table" and sections[id] or {}
	record.hidden = hidden and true or nil
	sections[id] = record
	RefreshSurfaces(refreshCallback)
	return true
end

function FriendTags:GetBlizzardTagDefinitions()
	local cache = GetRuntimeCache(self)
	if cache.blizzardTagDefinitions then
		return cache.blizzardTagDefinitions
	end

	local definitions = {}
	local removed = GetRemovedBlizzardTagSet(cache.settings)
	for _, def in ipairs(BLIZZARD_TAGS) do
		if removed[def.id] ~= true and self:IsBlizzardTagSupported(def) then
			local icon = GetIconInfo(def.defaultIcon)
			local tag = {
				id = def.id,
				source = SOURCE_BLIZZARD,
				enumKey = def.enumKey,
				enumFallback = def.enumFallback,
				labelKey = def.labelKey,
				fallback = def.fallback,
				name = GetLocalizedTagName(def),
				group = def.group,
				color = CopyColor(def.color),
				defaultIcon = def.defaultIcon,
				iconType = icon.iconType,
				iconValue = icon.iconValue,
				icon = icon.icon,
				atlas = icon.atlas,
				fallbackAtlas = icon.fallbackAtlas,
				texture = icon.texture,
				texCoord = CopyTexCoord(icon.texCoord),
				iconZoom = NormalizeIconZoom(icon.iconZoom),
				order = tonumber(def.order) or 0,
			}
			tag.chipProfile = self:GetChipProfile(tag)
			definitions[#definitions + 1] = RefreshTagSortMetadata(tag)
		end
	end
	cache.blizzardTagDefinitions = definitions
	return definitions
end

function FriendTags:GetBlizzardTagLabel(tagId)
	local def = self:GetTagDefinition(tagId)
	return (def and def.name) or GetLocalizedTagName(BLIZZARD_TAG_BY_ID[tagId])
end

function FriendTags:GetIconOptions()
	local cache = GetRuntimeCache(self)
	if cache.iconOptions then
		return cache.iconOptions
	end

	local options = {}
	for _, icon in ipairs(ICON_OPTIONS) do
		local iconInfo = GetIconInfo(icon)
		options[#options + 1] = {
			id = icon.id,
			label = T(icon.labelKey, icon.fallback),
			iconType = iconInfo.iconType,
			iconValue = iconInfo.iconValue,
			icon = iconInfo.icon,
			atlas = iconInfo.atlas,
			fallbackAtlas = iconInfo.fallbackAtlas,
			texture = iconInfo.texture,
			texCoord = CopyTexCoord(iconInfo.texCoord),
			iconZoom = NormalizeIconZoom(iconInfo.iconZoom),
		}
	end
	cache.iconOptions = options
	return options
end

function FriendTags:GetIconInfo(iconID)
	local icon = GetIconInfo(iconID)
	return {
		iconType = icon.iconType,
		iconValue = icon.iconValue,
		icon = icon.icon,
		atlas = icon.atlas,
		fallbackAtlas = icon.fallbackAtlas,
		texture = icon.texture,
		texCoord = CopyTexCoord(icon.texCoord),
		iconZoom = NormalizeIconZoom(icon.iconZoom),
	}
end

function FriendTags:GetCustomTagDefinitions()
	local cache = GetRuntimeCache(self)
	if cache.customTagDefinitions then
		return cache.customTagDefinitions
	end

	local db = self:NormalizeDB()
	local definitions = {}
	for id, def in pairs(db.customFriendTags) do
		if type(def) == "table" and def.enabled ~= false then
			local name = NormalizeTagName(def.name)
			if name then
				local icon = CopyIconInfo(def, GetIconInfo("tag"))
				local tag = {
					id = id,
					source = SOURCE_CUSTOM,
					name = name,
					order = tonumber(def.order) or 0,
					color = CopyColor(def.color, { r = 0.50, g = 0.78, b = 1.00, a = 1 }),
					iconType = icon.iconType,
					iconValue = icon.iconValue,
					icon = icon.icon,
					atlas = icon.atlas,
					fallbackAtlas = icon.fallbackAtlas,
					texture = icon.texture,
					texCoord = CopyTexCoord(icon.texCoord),
					iconZoom = NormalizeIconZoom(icon.iconZoom),
					createdAt = def.createdAt,
					updatedAt = def.updatedAt,
				}
				tag.chipProfile = self:GetChipProfile(tag)
				definitions[#definitions + 1] = RefreshTagSortMetadata(tag)
			end
		end
	end
	table.sort(definitions, CompareTagDefinitions)
	cache.customTagDefinitions = definitions
	return definitions
end

function FriendTags:GetAllTagDefinitions()
	local cache = GetRuntimeCache(self)
	if cache.allTagDefinitions then
		return cache.allTagDefinitions
	end

	local definitions = {}
	local byId = {}
	for _, def in ipairs(self:GetBlizzardTagDefinitions()) do
		definitions[#definitions + 1] = def
		byId[def.id] = def
	end
	for _, def in ipairs(self:GetCustomTagDefinitions()) do
		definitions[#definitions + 1] = def
		byId[def.id] = def
	end
	table.sort(definitions, CompareTagDefinitions)
	cache.allTagDefinitions = definitions
	cache.tagDefinitionById = byId
	return definitions
end

function FriendTags:GroupTagDefinitions(definitions)
	local groups, byId = {}, {}
	for _, section in ipairs(self:GetTagSections()) do
		section.tags = {}
		byId[section.id] = section
		groups[#groups + 1] = section
	end
	local unassigned = { id = "", name = "", tags = {} }
	for _, def in ipairs(definitions) do
		local profile = def.chipProfile or self:GetChipProfile(def)
		local group = byId[profile and profile.section] or unassigned
		group.tags[#group.tags + 1] = def
	end
	if #unassigned.tags > 0 then groups[#groups + 1] = unassigned end
	return groups
end

function FriendTags:GetTagDefinition(tagId)
	if type(tagId) ~= "string" then
		return nil
	end
	local cache = GetRuntimeCache(self)
	if not cache.tagDefinitionById then
		self:GetAllTagDefinitions()
	end
	return cache.tagDefinitionById and cache.tagDefinitionById[tagId] or nil
end

function FriendTags:GetDefaultChipProfile(tag)
	if type(tag) == "string" then
		tag = self:GetTagDefinition(tag)
	end
	if type(tag) ~= "table" then
		return nil
	end
	local cache = GetRuntimeCache(self)
	if cache.defaultChipProfiles[tag.id] then
		return cache.defaultChipProfiles[tag.id]
	end

	local defaultIcon = tag.defaultIcon and GetIconInfo(tag.defaultIcon) or GetIconInfo("tag")
	defaultIcon = CopyIconInfo(tag, defaultIcon)
	local defaultOrder = tonumber(tag.order) or (tag.source == SOURCE_CUSTOM and 1000 or 0)
	local profile = {
		chipLabel = nil,
		iconMode = nil,
		iconType = defaultIcon.iconType,
		iconValue = defaultIcon.iconValue,
		icon = defaultIcon.icon,
		atlas = defaultIcon.atlas,
		fallbackAtlas = defaultIcon.fallbackAtlas,
		texture = defaultIcon.texture,
		texCoord = CopyTexCoord(defaultIcon.texCoord),
		iconZoom = NormalizeIconZoom(defaultIcon.iconZoom),
		chipIconOffsetX = ROLE_ICON_KEY_BY_TAG_ID[tag.id] and DEFAULT_ROLE_CHIP_ICON_OFFSET_X or nil,
		iconOnlyChip = false,
		color = CopyColor(tag.color, tag.source == SOURCE_BLIZZARD and { r = 0.50, g = 0.78, b = 1.00, a = 1 } or { r = 0.64, g = 0.86, b = 0.56, a = 1 }),
		textColor = { r = 1, g = 1, b = 1, a = 1 },
		visible = true,
		rowVisible = true,
		tooltipVisible = true,
		brokerVisible = true,
		order = defaultOrder,
	}
	cache.defaultChipProfiles[tag.id] = profile
	return profile
end

function FriendTags:PruneChipProfileOverride(tagId, profile)
	local defaultProfile = self:GetDefaultChipProfile(tagId)
	if type(defaultProfile) ~= "table" or type(profile) ~= "table" then
		return nil
	end

	local pruned = {}
	if profile.chipLabel ~= nil then
		pruned.chipLabel = tostring(profile.chipLabel)
	end
	if type(profile.customChipLabel) == "string" and profile.customChipLabel ~= "" then
		pruned.customChipLabel = profile.customChipLabel
	end
	local iconMode = NormalizeChipIconMode(profile.iconMode)
	if iconMode then
		pruned.iconMode = iconMode
	end
	if profile.iconType ~= nil and profile.iconType ~= defaultProfile.iconType then
		pruned.iconType = profile.iconType
	end
	if profile.iconValue ~= nil and profile.iconValue ~= defaultProfile.iconValue then
		pruned.iconValue = profile.iconValue
	end
	if profile.icon ~= nil and profile.icon ~= defaultProfile.icon then
		pruned.icon = profile.icon
	end
	if profile.atlas ~= nil and profile.atlas ~= defaultProfile.atlas then
		pruned.atlas = profile.atlas
	end
	if profile.fallbackAtlas ~= nil and profile.fallbackAtlas ~= defaultProfile.fallbackAtlas then
		pruned.fallbackAtlas = profile.fallbackAtlas
	end
	if profile.texture ~= nil and profile.texture ~= defaultProfile.texture then
		pruned.texture = profile.texture
	end
	if type(profile.texCoord) == "table" and not SameTexCoord(profile.texCoord, defaultProfile.texCoord) then
		pruned.texCoord = CopyTexCoord(profile.texCoord)
	end
	if pruned.iconType ~= nil or pruned.iconValue ~= nil or pruned.icon ~= nil
		or pruned.atlas ~= nil or pruned.texture ~= nil then
		-- An icon is one bundle. Keeping only individual differences can blend a
		-- selected icon with the default texture, crop or atlas on the next read.
		for _, field in ipairs(CHIP_PROFILE_ICON_FIELDS) do
			if field ~= "iconMode" then
				if field == "texCoord" then pruned[field] = CopyTexCoord(profile[field])
				else pruned[field] = profile[field] end
			end
		end
	end
	if profile.iconZoom ~= nil then
		local profileIconZoom = NormalizeIconZoom(profile.iconZoom)
		local defaultIconZoom = NormalizeIconZoom(defaultProfile.iconZoom)
		if profileIconZoom ~= defaultIconZoom then
			pruned.iconZoom = profileIconZoom
		end
	end
	if profile.iconOnlyChip == true then
		pruned.iconOnlyChip = true
	end
	if profile.visible == false then
		pruned.visible = false
	end
	if profile.rowVisible == false then
		pruned.rowVisible = false
	end
	if profile.tooltipVisible == false then
		pruned.tooltipVisible = false
	end
	if profile.brokerVisible == false then
		pruned.brokerVisible = false
	end
	if tonumber(profile.order) and tonumber(profile.order) ~= tonumber(defaultProfile.order) then
		pruned.order = tonumber(profile.order)
	end
	if type(profile.color) == "table" and not SameColor(profile.color, defaultProfile.color) then
		pruned.color = CopyColor(profile.color)
	end
	if type(profile.textColor) == "table" and not SameColor(profile.textColor, defaultProfile.textColor) then
		pruned.textColor = CopyColor(profile.textColor)
	end
	if type(profile.iconColor) == "table" then
		pruned.iconColor = CopyColor(profile.iconColor)
	end
	pruned.section = NormalizeSectionOverride(profile.section)

	return next(pruned) and pruned or nil
end

function FriendTags:GetChipProfile(tag)
	if type(tag) == "string" then
		tag = self:GetTagDefinition(tag)
	end
	if type(tag) ~= "table" then
		return nil
	end
	local cache = GetRuntimeCache(self)
	if cache.chipProfiles[tag.id] then
		return cache.chipProfiles[tag.id]
	end

	local db = self:NormalizeDB()
	local defaultProfile = self:GetDefaultChipProfile(tag)
	if type(defaultProfile) ~= "table" then
		return nil
	end
	local override = CopyProfile(db.friendTagProfiles[tag.id])
	local ownIcon = override.iconType ~= nil or override.iconValue ~= nil or override.icon ~= nil
		or override.atlas ~= nil or override.texture ~= nil
	local source = ownIcon and override or defaultProfile
	local iconType = source.iconType or (source.atlas and "atlas") or defaultProfile.iconType
	local iconValue = source.iconValue
	if iconValue == nil then
		if iconType == "atlas" then iconValue = source.atlas or source.icon
		else iconValue = source.texture or source.icon end
	end
	if iconValue == nil then iconValue = defaultProfile.iconValue end
	local legacyIcon = source.icon or iconValue
	local atlas = iconType == "atlas" and (source.atlas or iconValue) or nil
	local fallbackAtlas = override.fallbackAtlas or source.fallbackAtlas
	local texture = source.texture
	if iconType == "texture" and texture == nil then texture = iconValue end
	local texCoord = override.texCoord ~= nil and CopyTexCoord(override.texCoord) or CopyTexCoord(defaultProfile.texCoord)
	if ownIcon then texCoord = CopyTexCoord(override.texCoord) end
	local iconZoom = NormalizeIconZoom(source.iconZoom)
	if override.iconZoom ~= nil then
		iconZoom = NormalizeIconZoom(override.iconZoom)
	end
	if iconType == "none" or iconType == false or iconValue == false or legacyIcon == false then
		iconValue = nil
		legacyIcon = nil
		atlas = nil
		fallbackAtlas = nil
		texture = nil
		texCoord = nil
	end
	local usesDefaultIcon = iconType == defaultProfile.iconType
		and iconValue == defaultProfile.iconValue
		and legacyIcon == defaultProfile.icon
		and atlas == defaultProfile.atlas
		and fallbackAtlas == defaultProfile.fallbackAtlas
		and texture == defaultProfile.texture
		and SameTexCoord(texCoord, defaultProfile.texCoord)

	local profile = {
		chipLabel = override.chipLabel,
		iconMode = NormalizeChipIconMode(override.iconMode),
		iconType = iconType,
		iconValue = iconValue,
		icon = iconType == "atlas" and (iconValue or atlas or fallbackAtlas) or texture or legacyIcon or iconValue,
		atlas = atlas,
		fallbackAtlas = fallbackAtlas,
		texture = texture,
		texCoord = texCoord,
		iconZoom = iconZoom,
		chipIconOffsetX = usesDefaultIcon and defaultProfile.chipIconOffsetX or nil,
		iconOnlyChip = override.iconOnlyChip == true,
		visible = NormalizeBoolean(override.visible, defaultProfile.visible),
		rowVisible = NormalizeBoolean(override.rowVisible, defaultProfile.rowVisible),
		tooltipVisible = NormalizeBoolean(override.tooltipVisible, defaultProfile.tooltipVisible),
		brokerVisible = NormalizeBoolean(override.brokerVisible, defaultProfile.brokerVisible),
		order = tonumber(override.order) or defaultProfile.order,
		color = CopyColor(override.color, defaultProfile.color),
		textColor = CopyColor(override.textColor, defaultProfile.textColor),
		iconColor = override.iconColor,
		section = ResolveTagSection(tag, override.section, db.friendTagSettings.sections),
	}
	cache.chipProfiles[tag.id] = profile
	return profile
end

local function BuildChipProfileOverride(self, db, tagId, profilePatch)
	local profile = CopyProfile(db.friendTagProfiles[tagId])
	local clearFields = type(profilePatch.clearFields) == "table" and profilePatch.clearFields or {}
	if profilePatch.replaceIcon == true then
		for _, field in ipairs(CHIP_PROFILE_ICON_FIELDS) do
			profile[field] = nil
		end
	end
	for field, shouldClear in pairs(clearFields) do
		if shouldClear then
			profile[field] = nil
		end
	end

	if profilePatch.chipLabel ~= nil then
		profile.chipLabel = nil
		if profilePatch.chipLabel ~= false then profile.chipLabel = tostring(profilePatch.chipLabel) end
	end
	if profilePatch.customChipLabel ~= nil then
		profile.customChipLabel = Trim(profilePatch.customChipLabel)
	end
	if profilePatch.iconMode ~= nil then
		profile.iconMode = profilePatch.iconMode == false and nil or NormalizeChipIconMode(profilePatch.iconMode)
	end
	if profilePatch.iconType ~= nil then
		profile.iconType = profilePatch.iconType == false and "none" or tostring(profilePatch.iconType)
	end
	if profilePatch.iconValue ~= nil then
		profile.iconValue = NormalizeIconReference(profilePatch.iconValue)
		profile.icon = profile.iconValue
	end
	if profilePatch.icon ~= nil then
		profile.icon = NormalizeIconReference(profilePatch.icon)
		if profilePatch.icon ~= false and profilePatch.iconValue == nil then
			profile.iconValue = profile.icon
			profile.iconType = profile.iconType or "texture"
		end
	end
	if profilePatch.atlas ~= nil then
		profile.atlas = nil
		if profilePatch.atlas ~= false then profile.atlas = tostring(profilePatch.atlas) end
	end
	if profilePatch.fallbackAtlas ~= nil then
		profile.fallbackAtlas = nil
		if profilePatch.fallbackAtlas ~= false then profile.fallbackAtlas = tostring(profilePatch.fallbackAtlas) end
	end
	if profilePatch.texture ~= nil then
		profile.texture = nil
		if profilePatch.texture ~= false then profile.texture = NormalizeIconReference(profilePatch.texture) end
	end
	if profilePatch.texCoord ~= nil then
		profile.texCoord = profilePatch.texCoord == false and nil or CopyTexCoord(profilePatch.texCoord)
	end
	if profilePatch.iconZoom ~= nil then
		profile.iconZoom = NormalizeIconZoom(profilePatch.iconZoom)
	end
	if profilePatch.iconOnlyChip ~= nil then
		profile.iconOnlyChip = profilePatch.iconOnlyChip == true
	end
	if profilePatch.visible ~= nil then
		profile.visible = profilePatch.visible == true
	end
	if profilePatch.rowVisible ~= nil then
		profile.rowVisible = profilePatch.rowVisible == true
	end
	if profilePatch.tooltipVisible ~= nil then
		profile.tooltipVisible = profilePatch.tooltipVisible == true
	end
	if profilePatch.brokerVisible ~= nil then
		profile.brokerVisible = profilePatch.brokerVisible == true
	end
	if profilePatch.order ~= nil then
		profile.order = tonumber(profilePatch.order) or profile.order
	end
	if type(profilePatch.color) == "table" then
		profile.color = CopyColor(profilePatch.color)
	end
	if type(profilePatch.textColor) == "table" then
		profile.textColor = CopyColor(profilePatch.textColor)
	end
	if profilePatch.iconColor ~= nil then
		profile.iconColor = type(profilePatch.iconColor) == "table" and CopyColor(profilePatch.iconColor) or nil
	end
	if profilePatch.section ~= nil then
		profile.section = NormalizeSectionOverride(profilePatch.section)
	end

	return self:PruneChipProfileOverride(tagId, profile)
end

function FriendTags:SetChipProfile(tagId, profilePatch, refreshCallback)
	if type(tagId) ~= "string" or type(profilePatch) ~= "table" or not self:GetTagDefinition(tagId) then
		return false
	end
	local saved, reason = self:SetChipProfiles({ [tagId] = profilePatch }, refreshCallback)
	return saved, reason
end

function FriendTags:SetChipProfiles(patches, refreshCallback)
	if type(patches) ~= "table" or not next(patches) then return false end
	local db = self:NormalizeDB()
	local pendingNames = {}
	for tagId, patch in pairs(patches) do
		if type(patch) ~= "table" or not self:GetTagDefinition(tagId) then return false, "invalidTag", tagId end
		if patch.reset ~= true and patch.tagName ~= nil then
			local name = NormalizeTagName(patch.tagName)
			if not name then return false, "invalidTag", tagId end
			pendingNames[tagId] = name
		end
	end

	-- Validate against the final names so a rename can reuse a name freed in the same save.
	local overrides = {}
	for tagId, patch in pairs(patches) do
		if pendingNames[tagId] then
			local def, reason = ValidateCustomTagRename(self, db, tagId, pendingNames[tagId], pendingNames)
			if not def then return false, reason, tagId end
		end
		if patch.reset ~= true then
			overrides[tagId] = BuildChipProfileOverride(self, db, tagId, patch)
		end
	end

	local sections = db.friendTagSettings.sections
	for tagId in pairs(patches) do
		db.friendTagProfiles[tagId] = overrides[tagId]
		local section = overrides[tagId] and overrides[tagId].section
		if section and not BUILTIN_SECTION_BY_ID[section] and type(sections[section]) ~= "table" then
			sections[section] = {}
		end
		if pendingNames[tagId] then SetCustomTagName(db.customFriendTags[tagId], pendingNames[tagId]) end
	end
	RefreshSurfaces(refreshCallback)
	return true
end

local function WriteTagOrder(tags, db, tagIds)
	for index, tagId in ipairs(tagIds) do
		local profile = CopyProfile(db.friendTagProfiles[tagId])
		profile.order = index * 10
		db.friendTagProfiles[tagId] = tags:PruneChipProfileOverride(tagId, profile)
	end
end

function FriendTags:SetTagOrder(tagIds, refreshCallback)
	if type(tagIds) ~= "table" or #tagIds == 0 then
		return false
	end

	local seen = {}
	for _, tagId in ipairs(tagIds) do
		if type(tagId) ~= "string" or seen[tagId] or not self:GetTagDefinition(tagId) then
			return false
		end
		seen[tagId] = true
	end

	WriteTagOrder(self, self:NormalizeDB(), tagIds)
	RefreshSurfaces(refreshCallback)
	return true
end

-- Merge a reorder of visible groups into the editor's complete order. Hidden
-- sections and tags keep their slots, and moving a section never changes membership.
function FriendTags:SaveDynamicGroupOrder(rows)
	local sectionOrder, usedSections, memberBlocks = {}, {}, {}
	for _, row in ipairs(rows) do
		local section = row.tagSection
		if section then
			if section.id ~= "" then
				sectionOrder[#sectionOrder + 1] = section.id
				usedSections[section.id] = true
			end
			local block = { index = 0, members = row.members }
			for _, group in ipairs(row.members) do memberBlocks[group.tagId] = block end
		end
	end
	if not next(memberBlocks) then return end

	local sections, sectionIndex, sectionsChanged = {}, 0, false
	for _, section in ipairs(self:GetTagSections()) do
		local id = section.id
		if usedSections[id] then
			sectionIndex = sectionIndex + 1
			id = sectionOrder[sectionIndex]
		end
		sections[#sections + 1] = id
		sectionsChanged = sectionsChanged or id ~= section.id
	end

	local tagIds, tagsChanged = {}, false
	for _, tag in ipairs(self:GetAllTagDefinitions()) do
		local id = tag.id
		local block = memberBlocks[id]
		if block then
			block.index = block.index + 1
			id = block.members[block.index].tagId
		end
		tagIds[#tagIds + 1] = id
		tagsChanged = tagsChanged or id ~= tag.id
	end
	if not sectionsChanged and not tagsChanged then return end

	local db = self:NormalizeDB()
	if sectionsChanged then WriteTagSectionOrder(db.friendTagSettings.sections, sections) end
	if tagsChanged then WriteTagOrder(self, db, tagIds) end
	local previousVersion = BFL.SettingsVersion
	RefreshSurfaces()
	local list = BFL:GetModule("FriendsList")
	if list and list.PreserveRosterForDisplaySettings then
		list:PreserveRosterForDisplaySettings(previousVersion)
	end
	local editor = BFL:GetModule("FriendTagEditor")
	if editor and editor.frame and editor.frame:IsShown() then editor:RefreshList() end
end

function FriendTags:ResetChipProfile(tagId, refreshCallback)
	return self:SetChipProfile(tagId, { reset = true }, refreshCallback)
end

local function HasPreviewBlizzardTagFixture(friend)
	return type(friend) == "table"
		and friend._isMock == true
		and friend.type == "bnet"
		and type(friend.friendTags) == "table"
end

local function ReadNativeTagSet(values)
	local result = {}
	if IsSecret(values) or type(values) ~= "table" or (issecrettable and issecrettable(values)) then
		return result, false
	end
	local byEnum = GetEnumToTagIdMap()
	local n, last, complete = 0, 0, true
	for index, value in pairs(values) do
		if IsSecret(index) or type(index) ~= "number" or index < 1 or index % 1 ~= 0
			or IsSecret(value) or type(value) ~= "number" or not byEnum[value] then
			complete = false
		else
			result[byEnum[value]] = true
			n, last = n + 1, math.max(last, index)
		end
	end
	return result, complete and last == n
end

function FriendTags:GetNativeBlizzardTagIdSet(friend)
	if IsSecret(friend) or type(friend) ~= "table" or (issecrettable and issecrettable(friend))
		or friend.type ~= "bnet" then return {}, false end
	local preview = HasPreviewBlizzardTagFixture(friend)
	if not preview and not self:AreBlizzardTagsEnabled() then return {}, false end
	local values = friend.friendTags
	if not preview and not IsSecret(values) and values == nil
		and not IsSecret(friend.bnetAccountID) and friend.bnetAccountID
		and C_BattleNet and C_BattleNet.GetAccountInfoByID then
		local ok, account = pcall(C_BattleNet.GetAccountInfoByID, friend.bnetAccountID)
		if ok and not IsSecret(account) and type(account) == "table" and not (issecrettable and issecrettable(account)) then
			values = account.friendTags
		end
	end
	return ReadNativeTagSet(values)
end

-- Permanent assignments for Forever Title Friends belong to the verified
-- note token. A numeric account ID can refer to someone else next session.
local function LocalTagOwner(self, friend, explicitUID, fresh)
	local uid = self:GetFriendUID(friend, explicitUID)
	if not BFL.IsForever or not uid or not uid:match("^bnet_%d+$") then return uid end
	local identity = BFL.FriendActions and BFL.FriendActions.Capture(friend)
	local key = identity and identity.groupKey
	local db = BFL:GetModule("DB")
	if key and db and db:MatchesTitleFriendGroupActionKey(uid, key, fresh) then return key end
end

local function GetStoredBlizzardTagIdSet(self, friend, explicitUID)
	local db = self:NormalizeDB()
	local uid = LocalTagOwner(self, friend, explicitUID, false)
	if not uid then
		return EMPTY_TABLE
	end
	return db.friendBlizzardTags[uid] or EMPTY_TABLE
end

function FriendTags:GetStoredBlizzardTagIdSet(friend, explicitUID)
	return FilterSupportedBlizzardTagSet(GetStoredBlizzardTagIdSet(self, friend, explicitUID))
end

-- Battle.net replaces the entire list. An unavailable or partially understood
-- snapshot must never become an empty assignment in either menu.
local function CurrentNativeBlizzardSet(self, identity, owner, stored, fresh)
	local account = BFL.FriendActions.Resolve(identity, fresh)
	if not account then return end
	local current, complete = ReadNativeTagSet(account.friendTags)
	if not complete then return end

	local pending = self.pendingBlizzardTagSets and self.pendingBlizzardTagSets[owner]
	if pending then
		local write = self.pendingBlizzardTagWrites and self.pendingBlizzardTagWrites[owner]
		if not write or write.accountID ~= identity.id
			or (write.identity and not BFL.FriendActions.Same(write.identity, identity)) then return end
		-- Two clicks may arrive before the first acknowledgement. Trust only
		-- our writes and the snapshot we actually saw, never an unrelated edit.
		if not SameTagSet(current, pending)
			and not (write.previous and SameTagSet(current, write.previous))
			and not (write.superseded and SameTagSet(current, write.superseded)) then return end
		return pending, current
	end
	local merged = CopySet(current)
	for id, enabled in pairs(stored) do
		if enabled then merged[id] = true end
	end
	return merged, current
end

local function MenuBlizzardSet(self, friend, explicitUID, native)
	if not native then return GetStoredBlizzardTagIdSet(self, friend, explicitUID) end
	local uid = self:GetFriendUID(friend, explicitUID)
	local identity = BFL.FriendActions and BFL.FriendActions.Capture(friend)
	if not identity or identity.kind ~= "bnet" or IsSecret(friend.bnetAccountID)
		or friend.bnetAccountID ~= identity.id or uid ~= "bnet_" .. (identity.tag or identity.id) then return end
	local owner = identity.groupKey or uid
	local stored = not identity.title and self:NormalizeDB().friendBlizzardTags[owner] or EMPTY_TABLE
	return CurrentNativeBlizzardSet(self, identity, owner, stored, true)
end

function FriendTags:TryHandoffLocalBlizzardTags(friend, nativeSet)
	if type(friend) ~= "table" or friend.type ~= "bnet" or not friend.bnetAccountID then
		return false, nativeSet
	end
	if not self:AreBlizzardTagsEnabled() then
		return false, nativeSet
	end

	local uid = self:GetFriendUID(friend)
	if not uid or (self.migrationFailures and self.migrationFailures[uid]) then
		return false, nativeSet
	end

	local storedSet = GetStoredBlizzardTagIdSet(self, friend, uid)
	if not HasAny(storedSet) then
		return false, nativeSet
	end

	local merged, previous = MenuBlizzardSet(self, friend, uid, true)
	if not merged then return false, nativeSet end
	local ok = self:SetBlizzardTagsForFriend(friend, merged, {
		suppressRefresh = true, userInitiated = true, selectionSnapshot = previous,
	})
	if ok then
		return true, merged
	end

	self.migrationFailures = self.migrationFailures or {}
	self.migrationFailures[uid] = true
	return false, nativeSet
end

function FriendTags:TrackPendingBlizzardTags(uid, accountID, desired, previous, identity)
	self.pendingBlizzardTagSets = self.pendingBlizzardTagSets or {}
	self.pendingBlizzardTagWrites = self.pendingBlizzardTagWrites or {}
	-- Each write owns its expiry, so a late callback cannot undo a newer edit.
	local write = { accountID = accountID, previous = previous, identity = identity }
	local prior, sent = self.pendingBlizzardTagWrites[uid], self.pendingBlizzardTagSets[uid]
	if previous and prior and sent and prior.accountID == accountID
		and (not prior.identity or BFL.FriendActions.Same(prior.identity, identity))
		and not SameTagSet(sent, previous) then
		write.superseded = sent
	end
	self.pendingBlizzardTagSets[uid] = CopySet(desired)
	self.pendingBlizzardTagWrites[uid] = write
	if C_Timer and C_Timer.After then
		C_Timer.After(10, function()
			if not self.pendingBlizzardTagWrites or self.pendingBlizzardTagWrites[uid] ~= write then return end
			self.pendingBlizzardTagWrites[uid] = nil
			self.pendingBlizzardTagSets[uid] = nil
			-- Re-read authoritative state if the server never acknowledged the edit.
			-- Capture identity, not a pooled friend row that may have been reused.
			RefreshFriendAssignment(nil, { type = "bnet", uid = uid, bnetAccountID = accountID }, uid)
		end)
	end
end

function FriendTags:GetBlizzardTagIdSetForFriend(friend, explicitUID, runtimeCache)
	local cache = runtimeCache or GetRuntimeCache(self)
	local uid = self:GetFriendUID(friend, explicitUID)
	local transient = BFL.IsForever and uid and uid:match("^bnet_%d+$")
	local cacheKey = GetFriendCacheKey(self, friend, "blizzardSet", explicitUID)
	if not transient and cache.blizzardTagSets[cacheKey] then
		return cache.blizzardTagSets[cacheKey]
	end

	local result
	if type(friend) ~= "table" or friend.type ~= "bnet" then
		result = EMPTY_TABLE
	elseif HasPreviewBlizzardTagFixture(friend) then
		-- Preview fixtures are local, deterministic data. They must remain visible
		-- even when the live Retail tag rollout is unavailable, and must never fall
		-- through to an account lookup for their synthetic Battle.net IDs.
		result = self:GetNativeBlizzardTagIdSet(friend)
	elseif self:AreBlizzardTagsEnabled(cache) then
		local nativeSet, complete = self:GetNativeBlizzardTagIdSet(friend)
		if transient then uid = LocalTagOwner(self, friend, explicitUID, false) or uid end
		local pendingSet = uid and self.pendingBlizzardTagSets and self.pendingBlizzardTagSets[uid]
		local write = pendingSet and self.pendingBlizzardTagWrites and self.pendingBlizzardTagWrites[uid]
		if pendingSet and transient then
			if not write or not BFL.FriendActions.Same(write.identity, BFL.FriendActions.Capture(friend)) then
				pendingSet = nil
			end
		end
		if pendingSet ~= nil then
			-- A rapid undo can match the pre-click snapshot before either
			-- write arrived. Wait for the intermediate update or expiry.
			if complete and write and write.superseded and SameTagSet(nativeSet, write.superseded) then
				write.previous, write.superseded = write.superseded, nil
			end
			local stale = write and write.superseded and SameTagSet(pendingSet, write.previous)
			if complete and not stale and SameTagSet(pendingSet, nativeSet) then
				self.pendingBlizzardTagSets[uid] = nil
				if self.pendingBlizzardTagWrites then self.pendingBlizzardTagWrites[uid] = nil end
				result = nativeSet
			else
				result = CopySet(pendingSet)
			end
		else
			local storedSet = GetStoredBlizzardTagIdSet(self, friend, explicitUID)
			for tagId, enabled in pairs(storedSet) do
				if enabled and self:IsBlizzardTagSupported(tagId) then
					nativeSet[tagId] = true
				end
			end
			result = nativeSet
		end
	else
		result = FilterSupportedBlizzardTagSet(GetStoredBlizzardTagIdSet(self, friend, explicitUID))
	end
	if not transient then StoreFriendCacheValue(cache, cache.blizzardTagSets, cacheKey, result) end
	return result
end

function FriendTags:SetBlizzardTagsForFriend(friend, tagIds, options)
	options = options or {}
	if IsSecret(friend) or type(friend) ~= "table" or friend.type ~= "bnet" then
		return false, "notBNet"
	end
	local accountID = friend.bnetAccountID
	if IsSecret(accountID) then return false, "restricted" end
	local uid = self:GetFriendUID(friend)
	local owner = uid
	if BFL.IsForever then owner = LocalTagOwner(self, friend, nil, true) end
	if not uid then
		return false, "missingUID"
	end

	local desired, enumTags = self:BuildSupportedBlizzardTagPayload(tagIds)
	if options.selectionSnapshot and (not SameTagSet(desired, tagIds) or #enumTags ~= CountSet(tagIds)) then
		return false, "unsupported"
	end

	local db = self:NormalizeDB()
	if self:AreBlizzardTagsEnabled() and accountID then
		if options.userInitiated ~= true then
			return false, "notUserInitiated"
		end
		if type(accountID) ~= "number" then
			return false, "restricted"
		end
		local ok = pcall(C_BattleNet.SetFriendTags, accountID, enumTags)
		if ok then
			if owner then db.friendBlizzardTags[owner] = nil end
			local identity = BFL.IsForever and BFL.FriendActions.Capture(friend)
			if owner or identity then
				self:TrackPendingBlizzardTags(owner or uid, accountID, desired, options.selectionSnapshot, identity)
			end
			if not options.suppressRefresh then
				RefreshFriendAssignment(options.refreshCallback, friend, uid)
			else
				RefreshFriendAssignment(nil, friend, uid, true)
			end
			return true
		end
	end

	-- Do not mask a failed native edit as a successful local write.
	if options.selectionSnapshot or not owner then return false, "unavailable" end
	-- A shared profile may contain local assignments from another game type.
	-- An edit on this client cannot remove tags it cannot offer.
	for id, enabled in pairs(db.friendBlizzardTags[owner] or EMPTY_TABLE) do
		if enabled and not self:IsBlizzardTagSupported(id) then desired[id] = true end
	end
	db.friendBlizzardTags[owner] = HasAny(desired) and desired or nil
	if self.pendingBlizzardTagSets then
		self.pendingBlizzardTagSets[owner] = nil
	end
	if self.pendingBlizzardTagWrites then self.pendingBlizzardTagWrites[owner] = nil end
	if not options.suppressRefresh then
		RefreshFriendAssignment(options.refreshCallback, friend, uid)
	else
		RefreshFriendAssignment(nil, friend, uid, true)
	end
	return true
end

function FriendTags:GetLocalBlizzardHandoffInfo(friend, explicitUID)
	if type(friend) ~= "table" or friend.type ~= "bnet" then
		return { available = false, count = 0, reason = "notBNet" }
	end
	if not self:AreBlizzardTagsEnabled() then
		return { available = false, count = 0, reason = "apiUnavailable" }
	end
	if not friend.bnetAccountID then
		return { available = false, count = 0, reason = "missingAccountID" }
	end
	local storedSet = self:GetStoredBlizzardTagIdSet(friend, explicitUID)
	return {
		available = HasAny(storedSet),
		count = CountSet(storedSet),
		tags = storedSet,
	}
end

function FriendTags:HandoffLocalBlizzardTagsForFriend(friend, refreshCallback, explicitUID)
	friend = self:NormalizeFriendContext(friend, explicitUID)
	local info = self:GetLocalBlizzardHandoffInfo(friend, explicitUID)
	if not info.available then
		return false, info.reason or "nothingToSync"
	end

	local merged, previous = MenuBlizzardSet(self, friend, explicitUID, true)
	if not merged then return false, "unavailable" end

	return self:SetBlizzardTagsForFriend(friend, merged, {
		refreshCallback = refreshCallback,
		userInitiated = true,
		selectionSnapshot = previous,
	})
end

function FriendTags:GetLocalBlizzardTagAssignmentCount()
	local db = self:NormalizeDB()
	local friendCount = 0
	local tagCount = 0
	for _, set in pairs(db.friendBlizzardTags or {}) do
		local count = CountSet(set)
		if count > 0 then
			friendCount = friendCount + 1
			tagCount = tagCount + count
		end
	end
	return friendCount, tagCount
end

function FriendTags:HandoffKnownLocalBlizzardTags(refreshCallback)
	if not self:AreBlizzardTagsEnabled() then
		return 0, "apiUnavailable"
	end

	local FriendsList = BFL:GetModule("FriendsList")
	local friends = FriendsList and FriendsList:GetFriendsForBackground()
	if type(friends) ~= "table" then
		return 0, "missingFriendsList"
	end

	local synced = 0
	local failed = 0
	for _, friend in ipairs(friends) do
		if type(friend) == "table" and friend.type == "bnet" then
			local ok = self:HandoffLocalBlizzardTagsForFriend(friend, nil, friend.uid)
			if ok then
				synced = synced + 1
			elseif self:GetLocalBlizzardHandoffInfo(friend, friend.uid).available then
				failed = failed + 1
			end
		end
	end

	if synced > 0 then
		RefreshSurfaces(refreshCallback)
	end
	return synced, failed > 0 and "partial" or nil
end

function FriendTags:GetCustomTagIdSetForFriend(friend, explicitUID, runtimeCache)
	local primary = BFL.IsForever and self:GetFriendUID(friend, explicitUID)
	local transient = primary and primary:match("^bnet_%d+$")
	local cache = runtimeCache or GetRuntimeCache(self)
	local cacheKey = GetFriendCacheKey(self, friend, "customSet", explicitUID)
	if not transient and cache.customTagSets[cacheKey] then
		return cache.customTagSets[cacheKey]
	end

	local db = self:NormalizeDB()
	local result
	for _, uid in ipairs(self:GetRelatedFriendUIDs(friend, explicitUID)) do
		-- Keep existing character and BattleTag assignments, but never trust a
		-- numeric alias or cache a verified assignment under a temporary ID.
		local owner = uid
		if BFL.IsForever and uid:match("^bnet_%d+$") then
			owner = uid == primary and LocalTagOwner(self, friend, uid, false) or nil
		end
		local set = db.friendCustomTags[owner]
		if type(set) == "table" then
			for tagId, enabled in pairs(set) do
				if enabled == true then
					result = result or {}
					result[tagId] = true
				end
			end
		end
	end
	result = result or EMPTY_TABLE
	if not transient then StoreFriendCacheValue(cache, cache.customTagSets, cacheKey, result) end
	return result
end

function FriendTags:IsCustomTag(tagId)
	return type(tagId) == "string" and tagId:match("^" .. CUSTOM_PREFIX) ~= nil and self:GetTagDefinition(tagId) ~= nil
end

function FriendTags:SetCustomTagsForFriend(friend, tagIds, refreshCallback, explicitUID)
	local db = self:NormalizeDB()
	local uid = LocalTagOwner(self, friend, explicitUID, true)
	if not uid then
		return false, "missingUID"
	end

	local desired = CopySet(tagIds)
	local filtered = {}
	for tagId, enabled in pairs(desired) do
		if enabled and self:IsCustomTag(tagId) then
			filtered[tagId] = true
		end
	end

	db.friendCustomTags[uid] = HasAny(filtered) and filtered or nil
	RefreshFriendAssignment(refreshCallback, friend, uid)
	return true
end

function FriendTags:SetCustomTagForFriend(friend, tagId, enabled, refreshCallback)
	local db = self:NormalizeDB()
	local uid = LocalTagOwner(self, friend, nil, true)
	if not uid or type(tagId) ~= "string" then
		return false
	end
	if not db.customFriendTags[tagId] then
		return false, "unknownTag"
	end
	local set = CopySet(db.friendCustomTags[uid])
	set[tagId] = enabled == true or nil
	db.friendCustomTags[uid] = HasAny(set) and set or nil
	RefreshFriendAssignment(refreshCallback, friend, uid)
	return true
end

function FriendTags:CreateCustomTag(name, refreshCallback)
	name = NormalizeTagName(name)
	if not name then
		return nil, "invalidName"
	end

	local conflictingId, source = FindConflictingTagName(self, name)
	if conflictingId then
		if source == SOURCE_CUSTOM then
			return conflictingId, "exists"
		end
		return nil, "reservedName"
	end

	local db = self:NormalizeDB()

	local id = CUSTOM_PREFIX .. tostring(db.nextCustomFriendTagID)
	db.nextCustomFriendTagID = db.nextCustomFriendTagID + 1
	local now = time and time() or 0
	db.customFriendTags[id] = {
		id = id,
		name = name,
		source = SOURCE_CUSTOM,
		enabled = true,
		order = db.nextCustomFriendTagID,
		createdAt = now,
		updatedAt = now,
		color = { r = 0.64, g = 0.86, b = 0.56, a = 1 },
		iconType = "texture",
		iconValue = TAG_ICON,
		icon = TAG_ICON,
	}
	RefreshSurfaces(refreshCallback)
	return id
end

function FriendTags:ShowTagNameError(reason)
	if reason ~= "reservedName" then
		return false
	end
	local message = T("FRIEND_TAGS_NAME_RESERVED_ERROR", "That name is already used by a built-in tag.")
	if UIErrorsFrame and UIErrorsFrame.AddMessage then
		UIErrorsFrame:AddMessage(message, 1, 0.2, 0.2, 1)
	elseif DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		DEFAULT_CHAT_FRAME:AddMessage(message)
	end
	return true
end

function FriendTags:AddCustomTag(name, refreshCallback)
	return self:CreateCustomTag(name, refreshCallback)
end

function FriendTags:RenameCustomTag(tagId, name, refreshCallback)
	local def, result = ValidateCustomTagRename(self, self:NormalizeDB(), tagId, name)
	if not def then return false, result end
	SetCustomTagName(def, result)
	RefreshSurfaces(refreshCallback)
	return true
end

function FriendTags:GetCustomTagAssignmentCount(tagId)
	local db = self:NormalizeDB()
	local count = 0
	for _, set in pairs(db.friendCustomTags) do
		if type(set) == "table" and set[tagId] then
			count = count + 1
		end
	end
	return count
end

local function RemoveCustomTags(db, tagIds)
	if not next(tagIds) then return end
	for tagId in pairs(tagIds) do
		db.customFriendTags[tagId] = nil
		db.friendTagProfiles[tagId] = nil
	end
	for uid, set in pairs(db.friendCustomTags) do
		if type(set) == "table" then
			for tagId in pairs(tagIds) do set[tagId] = nil end
			if not HasAny(set) then
				db.friendCustomTags[uid] = nil
			end
		end
	end
end

function FriendTags:DeleteCustomTag(tagId, refreshCallback)
	local db = self:NormalizeDB()
	if type(tagId) ~= "string" or type(db.customFriendTags[tagId]) ~= "table" then
		return false, "invalidTag"
	end
	RemoveCustomTags(db, { [tagId] = true })
	RefreshSurfaces(refreshCallback)
	return true
end

function FriendTags:DeleteTagSection(id, deleteTags, refreshCallback)
	local db = self:NormalizeDB()
	local sections = db.friendTagSettings.sections
	if not HasTagSection(sections, id) then return false end

	local members = {}
	local function Collect(tag)
		local profile = db.friendTagProfiles[tag.id]
		if type(profile) ~= "table" then profile = EMPTY_TABLE end
		if ResolveTagSection(tag, profile.section, sections) == id then
			members[tag.id] = true
		end
	end
	for _, tag in ipairs(BLIZZARD_TAGS) do Collect(tag) end
	for tagId, tag in pairs(db.customFriendTags) do
		if type(tag) == "table" then Collect({ id = tagId }) end
	end

	local removedBlizzard = GetRemovedBlizzardTagSet(db.friendTagSettings)
	local removedCustom = {}
	for tagId in pairs(members) do
		if deleteTags and db.customFriendTags[tagId] then
			removedCustom[tagId] = true
		else
			local profile = CopyProfile(db.friendTagProfiles[tagId])
			profile.section = false
			db.friendTagProfiles[tagId] = profile
			if deleteTags then
				if removedBlizzard == EMPTY_TABLE then
					removedBlizzard = {}
					db.friendTagSettings.removedBlizzardTags = removedBlizzard
				end
				removedBlizzard[tagId] = true
			end
		end
	end
	RemoveCustomTags(db, removedCustom)
	-- A tombstone prevents a deleted built-in section from returning on reload.
	sections[id] = BUILTIN_SECTION_BY_ID[id] and { deleted = true } or nil
	RefreshSurfaces(refreshCallback)
	return true
end

function FriendTags:GetChipLabel(tag)
	if type(tag) ~= "table" then
		return nil
	end
	local profile = tag.chipProfile or self:GetChipProfile(tag)
	if type(profile) == "table" and profile.chipLabel ~= nil then
		return profile.chipLabel
	end
	return tag.name
end

local function IsTagSourceSearchable(source, settings)
	if source == SOURCE_BLIZZARD then return settings.includeBlizzardTagsInSearch ~= false end
	if source == SOURCE_CUSTOM then return settings.includeCustomTagsInSearch ~= false end
	return true
end

function FriendTags:ShouldIncludeTagOnSurface(tag, surface, runtimeCache)
	if type(tag) ~= "table" then
		return false
	end
	surface = surface or "default"
	local cache = runtimeCache or GetRuntimeCache(self)
	local visibilityKey = tag.id or tag
	local visibility = cache.tagSurfaceVisibility[surface]
	if not visibility then
		visibility = {}
		cache.tagSurfaceVisibility[surface] = visibility
	elseif visibility[visibilityKey] ~= nil then
		return visibility[visibilityKey]
	end

	local include = true
	local friendTagsEnabled = cache.isEnabled
	if friendTagsEnabled == nil then
		friendTagsEnabled = self:IsEnabled(cache)
	end
	if not friendTagsEnabled and tag.source ~= SOURCE_BLIZZARD then
		include = false
	end
	local profile = tag.chipProfile or self:GetChipProfile(tag)
	local section = type(profile) == "table" and cache.settings.sections and cache.settings.sections[profile.section]
	if type(section) == "table" and section.hidden == true then
		include = false
	end
	if type(profile) ~= "table" or profile.visible == false then
		include = false
	elseif surface == "row" and profile.rowVisible == false then
		include = false
	elseif surface == "tooltip" and profile.tooltipVisible == false then
		include = false
	elseif surface == "broker" and profile.brokerVisible == false then
		include = false
	end
	if include and surface == "search" then
		local settings = BetterFriendlistDB and BetterFriendlistDB.friendTagSettings or EMPTY_TABLE
		include = IsTagSourceSearchable(tag.source, settings)
	end
	visibility[visibilityKey] = include
	return include
end

function FriendTags:GetTagsForFriend(friend, surface)
	local cache = GetRuntimeCache(self)
	if not self:CanDisplayTags(surface, cache) then
		return EMPTY_TABLE
	end

	local cacheKey = GetFriendCacheKey(self, friend, surface or "default")
	if cache.tagsByFriendSurface[cacheKey] then
		return cache.tagsByFriendSurface[cacheKey]
	end

	local tags
	if not cache.allTagDefinitions then
		self:GetAllTagDefinitions()
	end

	local blizzardSet = type(friend) == "table" and friend.type == "bnet" and self:GetBlizzardTagIdSetForFriend(friend, nil, cache)
		or nil
	local customSet = self:IsEnabled(cache) and self:GetCustomTagIdSetForFriend(friend, nil, cache) or nil
	-- Definitions are already globally sorted. Walking that stable list avoids a
	-- per-friend sort and its comparator calls while preserving the exact order.
	for _, tag in ipairs(cache.allTagDefinitions or EMPTY_TABLE) do
		local tagId = tag.id
		if
			((blizzardSet and blizzardSet[tagId] == true) or (customSet and customSet[tagId] == true))
			and self:ShouldIncludeTagOnSurface(tag, surface, cache)
		then
			tags = tags or {}
			tags[#tags + 1] = tag
		end
	end

	tags = tags or EMPTY_TABLE
	StoreFriendCacheValue(cache, cache.tagsByFriendSurface, cacheKey, tags)
	return tags
end

function FriendTags:GetDynamicGroups(surface)
	local groups, byTagId = {}, {}
	if not self:CanDisplayTags(surface or "group") or not self:GetSetting("enableDynamicTagGroups", false) then
		return groups, byTagId
	end
	local states = BetterFriendlistDB and BetterFriendlistDB.groupStates or EMPTY_TABLE
	local onlineOnly = self:GetSetting("dynamicTagGroupFilter") == "same_flavor_online"
	local sections = {}
	for index, section in ipairs(self:GetTagSections()) do
		sections[section.id] = { id = section.id, name = section.name, rank = index }
	end
	local unassigned = { id = "", name = T("FRIEND_TAGS_EDITOR_NO_SECTION", "No Section"), rank = math.huge }
	for _, tag in ipairs(self:GetAllTagDefinitions()) do
		if self:ShouldIncludeTagOnSurface(tag, "group") and (not surface or self:ShouldIncludeTagOnSurface(tag, surface)) then
			local groupId = "tag:" .. tag.id
			local profile = tag.chipProfile or self:GetChipProfile(tag)
			local label = self:GetChipLabel(tag)
			groups[#groups + 1] = {
				id = groupId, tagId = tag.id, tagProfile = profile, tagRank = #groups + 1,
				tagSection = sections[profile.section] or unassigned,
				name = label and label ~= "" and label or tag.name or tag.id,
				builtin = true, virtualTagGroup = true, onlineOnly = onlineOnly, collapsed = states[groupId] == true,
				order = 900 + ((tonumber(profile.order) or tonumber(tag.order) or 0) / 1000),
			}
			byTagId[tag.id] = groupId
		end
	end
	return groups, byTagId
end

function FriendTags:GetTagIdsForFriend(friend, surface)
	local tagIds = {}
	for _, tag in ipairs(self:GetTagsForFriend(friend, surface)) do
		tagIds[#tagIds + 1] = tag.id
	end
	return tagIds
end

function FriendTags:GetSearchText(friend)
	if not self:CanDisplayTags("search") then
		return ""
	end
	local cache = GetRuntimeCache(self)
	local cacheKey = GetFriendCacheKey(self, friend, "searchText")
	if cache.searchTextByFriend[cacheKey] ~= nil then
		return cache.searchTextByFriend[cacheKey]
	end

	local tags = self:GetTagsForFriend(friend, "search")
	if #tags == 0 then
		StoreFriendCacheValue(cache, cache.searchTextByFriend, cacheKey, "")
		return ""
	end
	local parts = {}
	for _, tag in ipairs(tags) do
		parts[#parts + 1] = tag.name
		local chipLabel = self:GetChipLabel(tag)
		if chipLabel and chipLabel ~= "" and chipLabel ~= tag.name then
			parts[#parts + 1] = chipLabel
		end
	end
	local text = table.concat(parts, " ")
	StoreFriendCacheValue(cache, cache.searchTextByFriend, cacheKey, text)
	return text
end

local function FormatTagNames(tags, maxTags, includeLegacy)
	local names = {}
	for _, tag in ipairs(tags) do
		if includeLegacy ~= false or not tag.legacy then names[#names + 1] = tag.name end
	end
	if #names == 0 then return nil end
	local visibleNames = {}
	for index, name in ipairs(names) do
		if index > maxTags then
			visibleNames[#visibleNames + 1] = string.format("+%d", #names - maxTags)
			break
		end
		visibleNames[#visibleNames + 1] = name
	end
	return table.concat(visibleNames, ", ")
end

function FriendTags:CreateSettingsTagExamples(customName, includeMany)
	local examples = {}
	for _, def in ipairs(BLIZZARD_TAGS) do
		local tag = { id = def.id, name = GetLocalizedTagName(def), source = SOURCE_BLIZZARD,
			defaultIcon = def.defaultIcon, color = def.color, order = def.order }
		tag.chipProfile = self:GetDefaultChipProfile(tag)
		examples[#examples + 1] = tag
	end
	if customName then
		local tag = { id = "custom:bfl_settings_example", name = customName, source = SOURCE_CUSTOM, order = 1000 }
		tag.chipProfile = self:GetDefaultChipProfile(tag)
		examples[#examples + 1] = tag
		if includeMany then
			for index = #examples + 1, 21 do
				examples[index] = { id = tag.id .. index, name = customName .. " " .. index,
					source = tag.source, chipProfile = tag.chipProfile }
			end
		end
	end
	return examples
end

function FriendTags:GetTooltipTextForFriend(friend, includeLegacy)
	if not self:CanDisplayTags("tooltip") then
		return nil
	end
	local cache = GetRuntimeCache(self)
	local cacheKey = GetFriendCacheKey(self, friend, includeLegacy == false and "tooltipTextNoLegacy" or "tooltipText")
	local cached = cache.tooltipTextByFriend[cacheKey]
	if cached ~= nil then
		return cached or nil
	end

	local tags = self:GetTagsForFriend(friend, "tooltip")
	if #tags == 0 then
		StoreFriendCacheValue(cache, cache.tooltipTextByFriend, cacheKey, false)
		return nil
	end
	local maxTags = tonumber(self:GetSetting("maxTooltipChips", 8)) or 8
	local text = FormatTagNames(tags, maxTags, includeLegacy)
	StoreFriendCacheValue(cache, cache.tooltipTextByFriend, cacheKey, text or false)
	return text
end

function FriendTags:GetBrokerTextForFriend(friend)
	if not self:CanDisplayTags("broker") then
		return nil
	end
	local cache = GetRuntimeCache(self)
	local cacheKey = GetFriendCacheKey(self, friend, "brokerText")
	local cached = cache.brokerTextByFriend[cacheKey]
	if cached ~= nil then
		return cached or nil
	end

	local tags = self:GetTagsForFriend(friend, "broker")
	if #tags == 0 then
		StoreFriendCacheValue(cache, cache.brokerTextByFriend, cacheKey, false)
		return nil
	end
	local maxTags = tonumber(self:GetSetting("maxTooltipChips", 8)) or 8
	local text = FormatTagNames(tags, maxTags)
	StoreFriendCacheValue(cache, cache.brokerTextByFriend, cacheKey, text or false)
	return text
end

function FriendTags:FriendHasTag(friend, query, surface)
	query = Trim(query)
	if not query then
		return false
	end
	local normalized = query:lower()
	for _, tag in ipairs(self:GetTagsForFriend(friend, surface or "group")) do
		if tag.id == query or (tag.name and tag.name:lower() == normalized) then
			return true
		end
		local chipLabel = self:GetChipLabel(tag)
		if chipLabel and chipLabel ~= "" and chipLabel:lower() == normalized then
			return true
		end
	end
	return false
end

function FriendTags:GetTagSourceText(friend)
	local hasBlizzard = false
	local hasCustom = false
	for _, tag in ipairs(self:GetTagsForFriend(friend, "search")) do
		if tag.source == SOURCE_BLIZZARD then
			hasBlizzard = true
		elseif tag.source == SOURCE_CUSTOM then
			hasCustom = true
		end
	end
	if hasBlizzard and hasCustom then
		return "blizzard custom"
	elseif hasBlizzard then
		return "blizzard"
	elseif hasCustom then
		return "custom"
	end
	return ""
end

function FriendTags:GetTagCount(friend)
	return #self:GetTagsForFriend(friend, "search")
end

function FriendTags:ShowCustomTagDialog(friend, displayName, refreshCallback)
	BFL.ShowInputDialog("BFL_FRIEND_TAGS_CREATE_CUSTOM_TAG", displayName or T("FRIEND_TAGS_CUSTOM_SECTION", "Custom Tags"), nil, {
		friend = friend,
		refreshCallback = refreshCallback,
	})
end

function FriendTags:OpenSettings(tagId)
	local Settings = BFL:GetModule("Settings")
	if Settings and Settings.ShowLegacy then
		Settings:ShowLegacy(13, tagId)
		return true
	elseif Settings and Settings.Show then
		Settings:Show("groups.friendtags", tagId)
		return true
	end
	return false
end

local function NotifyTagAssignment(friend, tagIds)
	local hints = BFL:GetInteractionModule("FriendTagHints")
	if hints and #tagIds > 0 then
		hints:OnAssigned(friend, tagIds)
	end
end

local function GetMenuTagLayout(self, hasBlizzardTags, hasCustomTags)
	local cache = GetRuntimeCache(self)
	local sourceKey = (hasBlizzardTags and 1 or 0) + (hasCustomTags and 2 or 0)
	cache.menuTagLayouts = cache.menuTagLayouts or {}
	local layout = cache.menuTagLayouts[sourceKey]
	if layout then return layout end

	local definitions = {}
	local blizzard = hasBlizzardTags and self:GetBlizzardTagDefinitions() or EMPTY_TABLE
	local custom = hasCustomTags and self:GetCustomTagDefinitions() or EMPTY_TABLE
	for _, def in ipairs(blizzard) do definitions[#definitions + 1] = def end
	for _, def in ipairs(custom) do definitions[#definitions + 1] = def end
	table.sort(definitions, CompareTagDefinitions)

	layout = { groups = self:GroupTagDefinitions(definitions), blizzard = {}, custom = {}, emptyCustom = #custom == 0 }
	for _, group in ipairs(layout.groups) do
		if not group.hidden then
			for _, def in ipairs(group.tags) do
				local target = def.source == SOURCE_BLIZZARD and layout.blizzard or layout.custom
				target[#target + 1] = def
			end
		end
	end
	cache.menuTagLayouts[sourceKey] = layout
	return layout
end

local function SelectionBlizzardSet(self, member, native, db)
	local identity = member.identity
	if identity.kind ~= "bnet" then return end
	local owner = member.groupKey or member.uid
	local stored = not identity.title and db.friendBlizzardTags[owner] or EMPTY_TABLE
	if not native then
		if not identity.title then return stored end
		return
	end
	return CurrentNativeBlizzardSet(self, identity, owner, stored, false)
end

-- Use the same definitions, section order and per-section order as the
-- individual menu. Count assignments only among contacts eligible for each source.
function FriendTags:GetSelectionTagOptions(members)
	local options, counts = {}, {}
	if #members == 0 then return options end
	local db, custom, native = self:NormalizeDB(), self:IsEnabled(), self:AreBlizzardTagsEnabled()
	local eligible, localCount = 0, 0
	local customPreview, blizzardPreview = { sets = {}, direct = {} }, { sets = {}, native = native }
	local linked = {}
	local function Count(preview, member, set)
		-- Share a single snapshot per contact across all its menu options.
		preview.sets[member.uid] = next(set) and CopySet(set) or EMPTY_TABLE
		for id, enabled in pairs(set) do
			if enabled then counts[id] = (counts[id] or 0) + 1 end
		end
	end
	for _, member in ipairs(members) do
		if custom and not member.identity.title then
			-- Match the tags visible on the row, but only mutate this contact's own assignments.
			local direct = db.friendCustomTags[member.groupKey or member.uid] or EMPTY_TABLE
			local visible = self:GetCustomTagIdSetForFriend(member.friend, member.uid)
			customPreview.direct[member.uid] = next(direct) and CopySet(direct) or EMPTY_TABLE
			for id in pairs(visible) do
				if not direct[id] then linked[id] = true end
			end
			Count(customPreview, member, visible)
			localCount = localCount + 1
		end
		local assigned = SelectionBlizzardSet(self, member, native, db)
		if assigned then
			eligible = eligible + 1
			Count(blizzardPreview, member, assigned)
		end
	end
	local layout = GetMenuTagLayout(self, eligible > 0, localCount > 0)
	for _, group in ipairs(layout.groups) do
		if not group.hidden then
			for _, def in ipairs(group.tags) do
				local blizzard = def.source == SOURCE_BLIZZARD
				options[#options + 1] = {
					id = def.id, text = def.name, count = counts[def.id] or 0, iconProfile = def.chipProfile,
					total = blizzard and eligible or localCount, preview = blizzard and blizzardPreview or customPreview,
					linked = linked[def.id], sectionId = group.id, section = group.name ~= "" and group.name or T("FRIEND_TAGS_EDITOR_NO_SECTION", "No Section"),
				}
			end
		end
	end
	return options, {
		custom = localCount > 0, emptyCustom = layout.emptyCustom and localCount > 0,
		showCount = self:GetSetting("showMenuTagCounts", true),
	}
end

-- Build one change per contact and source. Battle.net replaces the entire tag
-- list, so even Select All must issue at most one write per account.
local function CanChangeTag(preview, uid, id, enabled)
	if not preview then return true end
	local set = (not enabled and preview.direct or preview.sets)[uid]
	return set and (set[id] == true) ~= enabled
end

function FriendTags:GetSelectionTagPlan(options, enabled)
	local affected, count = {}, 0
	for _, option in ipairs(options) do
		for uid in pairs(option.preview.sets) do
			if not affected[uid]
				and CanChangeTag(option.preview, uid, option.id, enabled) then
				affected[uid] = true
				count = count + 1
			end
		end
	end
	return { options = options, enabled = enabled, count = count }
end

local function ApplySelectionSource(self, db, member, blizzard, native, definitions, enabled)
	local uid, owner = member.uid, member.groupKey or member.uid
	local current, previous, visible
	if blizzard then
		current, previous = SelectionBlizzardSet(self, member, native, db)
	elseif not member.identity.title then
		current = db.friendCustomTags[owner] or EMPTY_TABLE
		if enabled then visible = self:GetCustomTagIdSetForFriend(member.friend, uid) end
	end
	if not current then return end
	local desired, added
	for _, option in ipairs(definitions) do
		local id = option.id
		if CanChangeTag(option.preview, uid, id, enabled) and ((visible or current)[id] == true) ~= enabled then
			desired = desired or CopySet(current)
			desired[id] = enabled or nil
			if enabled then
				added = added or {}
				added[#added + 1] = id
			end
		end
	end
	if not desired then return end
	if blizzard and native then
		local target = { type = "bnet", uid = uid, bnetAccountID = member.identity.id, bflFriendAction = member.identity }
		if not self:SetBlizzardTagsForFriend(target, desired, {
			userInitiated = true, suppressRefresh = true, selectionSnapshot = previous,
		}) then return end
	else
		local assignments = blizzard and db.friendBlizzardTags or db.friendCustomTags
		assignments[owner] = HasAny(desired) and desired or nil
	end
	return true, added
end

function FriendTags:AssignSelectionTags(members, options, enabled, refresh)
	local custom, native = self:IsEnabled(), self:AreBlizzardTagsEnabled()
	local layout = GetMenuTagLayout(self, custom or native, custom)
	local requested, localTags, blizzardTags = {}, {}, {}
	for _, option in ipairs(options) do requested[option.id] = option end
	for _, def in ipairs(layout.custom) do
		local option = requested[def.id]
		if option then localTags[#localTags + 1] = option end
	end
	for _, def in ipairs(layout.blizzard) do
		local option = requested[def.id]
		if option and (not option.preview or option.preview.native == native) and self:IsBlizzardTagSupported(def.id) then
			blizzardTags[#blizzardTags + 1] = option
		end
	end

	local db, changed = self:NormalizeDB(), 0
	local hintFriend, hintTags
	for _, member in ipairs(members) do
		local touched
		local function Apply(blizzard, defs)
			if #defs == 0 then return end
			local saved, added = ApplySelectionSource(self, db, member, blizzard, native, defs, enabled)
			if not saved then return end
			touched = true
			if added then
				hintFriend = hintFriend or member.friend
				hintTags = hintTags or {}
				for _, id in ipairs(added) do hintTags[id] = true end
			end
		end
		Apply(false, localTags)
		Apply(true, blizzardTags)
		if touched then changed = changed + 1 end
	end
	if changed > 0 then
		RefreshFriendAssignment(refresh)
		if hintFriend then
			local ids = {}
			for _, option in ipairs(options) do
				if hintTags[option.id] then ids[#ids + 1] = option.id end
			end
			NotifyTagAssignment(hintFriend, ids)
		end
	end
	return changed
end

function FriendTags:AssignSelectionTag(members, tagId, enabled, refresh, preview)
	return self:AssignSelectionTags(members, { { id = tagId, preview = preview } }, enabled, refresh)
end

function FriendTags:CreateTagForMembers(name, members, refresh)
	-- The definition and its initial assignments share one list refresh.
	local id, reason = self:CreateCustomTag(name, function() end)
	if not id then return self:ShowTagNameError(reason) end
	local db, first = self:NormalizeDB()
	for _, member in ipairs(members) do
		if ApplySelectionSource(self, db, member, false, false, { { id = id } }, true) then
			first = first or member.friend
		end
	end
	if first then
		RefreshFriendAssignment(refresh)
		NotifyTagAssignment(first, { id })
	elseif not reason then
		refresh()
	end
end

function FriendTags:OpenTagManager()
	local editor = BFL:GetWindow("FriendTagEditor")
	if editor and editor.Show then editor:Show() else self:OpenSettings() end
end

local function CanShowTagMenu(self)
	local streamer = BFL.StreamerMode
	return self:CanDisplayTags("menu", nil, streamer and streamer:IsActive())
end

function FriendTags:GetMenuItems(friend, explicitUID, displayName, refreshCallback, options)
	if not CanShowTagMenu(self) then return {} end
	options = options or {}
	friend = self:NormalizeFriendContext(friend, explicitUID)
	local featureEnabled = self:IsEnabled()
	local nativeBlizzardTagsEnabled = friend.type == "bnet" and self:AreBlizzardTagsEnabled()
	if not featureEnabled and not nativeBlizzardTagsEnabled then
		return {}
	end
	local items = {}
	local hasBlizzardTags = friend.type == "bnet" and (featureEnabled or nativeBlizzardTagsEnabled)
	local layout = GetMenuTagLayout(self, hasBlizzardTags, featureEnabled)
	local visibleBlizzardTags, visibleCustomTags = layout.blizzard, layout.custom
	local workingBlizzardSet = hasBlizzardTags
		and CopySet(self:GetBlizzardTagIdSetForFriend(friend, explicitUID))
		or {}
	local workingCustomSet = featureEnabled
		and CopySet(self:GetCustomTagIdSetForFriend(friend, explicitUID))
		or {}

	local function ReplaceWorkingSet(target, definitions, selected)
		local added = {}
		for _, def in ipairs(definitions) do
			if selected and not target[def.id] then added[#added + 1] = def.id end
			target[def.id] = selected and true or nil
		end
		return added
	end

	if options.showHeader then
		items[#items + 1] = {
			type = "title",
			text = T("FRIEND_TAGS_MENU_TITLE", "Friend Tags"),
		}
	end

	-- A native write replaces every tag. Apply only the requested change to
	-- the latest verified account snapshot, then update the open checkboxes.
	local function ApplyBlizzardChanges(definitions, selected, suppressRefresh)
		if nativeBlizzardTagsEnabled ~= self:AreBlizzardTagsEnabled() then return end
		local current, previous = MenuBlizzardSet(self, friend, explicitUID, nativeBlizzardTagsEnabled)
		if not current then return end
		local desired = CopySet(current)
		local added = ReplaceWorkingSet(desired, definitions, selected)
		if not SameTagSet(desired, current) and not self:SetBlizzardTagsForFriend(friend, desired, {
			refreshCallback = refreshCallback,
			userInitiated = true,
			suppressRefresh = suppressRefresh,
			selectionSnapshot = previous,
		}) then return end
		for id in pairs(workingBlizzardSet) do workingBlizzardSet[id] = nil end
		for id in pairs(desired) do workingBlizzardSet[id] = true end
		return added
	end

	local function DirectTags()
		local owner = LocalTagOwner(self, friend, explicitUID, false)
		return self:NormalizeDB().friendCustomTags[owner] or EMPTY_TABLE
	end

	local function ApplyCustomChanges(definitions, selected)
		-- Related characters contribute to the displayed check, never to the
		-- account's stored set. Refresh from the same source as the row.
		local direct, added = CopySet(DirectTags()), {}
		local visible = self:GetCustomTagIdSetForFriend(friend, explicitUID)
		for _, def in ipairs(definitions) do
			if not selected then
				direct[def.id] = nil
			elseif not visible[def.id] then
				direct[def.id] = true
				added[#added + 1] = def.id
			end
		end
		if not self:SetCustomTagsForFriend(friend, direct, refreshCallback, explicitUID) then return {} end
		local updated = self:GetCustomTagIdSetForFriend(friend, explicitUID)
		for id in pairs(workingCustomSet) do workingCustomSet[id] = nil end
		for id in pairs(updated) do workingCustomSet[id] = true end
		return added
	end

	local function ApplyBulkSelection(selected)
		local refreshViaCustomTags = featureEnabled == true
		local added = {}
		if #visibleBlizzardTags > 0 then
			added = ApplyBlizzardChanges(visibleBlizzardTags, selected, refreshViaCustomTags) or {}
		end
		if featureEnabled then
			for _, id in ipairs(ApplyCustomChanges(visibleCustomTags, selected)) do added[#added + 1] = id end
		end
		NotifyTagAssignment(friend, added)
		return MenuResponse and MenuResponse.Refresh
	end

	items[#items + 1] = {
		text = T("FRIEND_TAGS_SELECT_ALL", "Select All"),
		func = function()
			return ApplyBulkSelection(true)
		end,
	}
	items[#items + 1] = {
		text = T("FRIEND_TAGS_CLEAR_ALL", "Clear All"),
		func = function()
			return ApplyBulkSelection(false)
		end,
	}
	items[#items + 1] = { type = "divider" }

	local function AppendHeading(text)
		if items[#items].type ~= "divider" then
			items[#items + 1] = { type = "divider" }
		end
		items[#items + 1] = { type = "title", text = text }
	end

	local function AppendTag(def)
		local tagId = def.id
		local isBlizzard = def.source == SOURCE_BLIZZARD
		local workingSet = isBlizzard and workingBlizzardSet or workingCustomSet
		local iconVersion, iconLocale = GetDefinitionVersion(), BFL.ConfiguredLocale
		local iconProfile = def.chipProfile
		items[#items + 1] = {
			type = "checkbox",
			text = def.name,
			iconProfile = def.chipProfile,
			getIconProfile = function()
				local version, locale = GetDefinitionVersion(), BFL.ConfiguredLocale
				if iconVersion ~= version or iconLocale ~= locale then
					iconProfile = self:GetChipProfile(tagId)
					iconVersion, iconLocale = version, locale
				end
				return iconProfile
			end,
			checked = function() return workingSet[tagId] == true end,
			tooltip = not isBlizzard and workingSet[tagId] and not DirectTags()[tagId]
				and BFL.L.FRIEND_SELECTION_LINKED_TAG_HINT or nil,
			tooltipIsWarning = false,
			func = function()
				if isBlizzard then
					local added = ApplyBlizzardChanges({ def }, not workingSet[tagId])
					if added then NotifyTagAssignment(friend, added) end
					return MenuResponse and MenuResponse.Refresh
				end
				NotifyTagAssignment(friend, ApplyCustomChanges({ def }, not workingSet[tagId]))
				return MenuResponse and MenuResponse.Refresh
			end,
		}
	end

	if hasBlizzardTags then
		local handoffInfo = self:GetLocalBlizzardHandoffInfo(friend, explicitUID)
		if handoffInfo.available then
			items[#items + 1] = {
				text = string.format(
					T("FRIEND_TAGS_SYNC_TO_BLIZZARD", "Sync %d local tags to Blizzard"),
					handoffInfo.count or 0
				),
				func = function()
					self:HandoffLocalBlizzardTagsForFriend(friend, refreshCallback, explicitUID)
				end,
			}
			items[#items + 1] = { type = "divider" }
		end

	end

	for _, group in ipairs(layout.groups) do
		local emptyCustom = featureEnabled and group.id == "|custom" and layout.emptyCustom
		if not group.hidden and (#group.tags > 0 or emptyCustom) then
			AppendHeading(group.name ~= "" and group.name or T("FRIEND_TAGS_EDITOR_NO_SECTION", "No Section"))
			for _, def in ipairs(group.tags) do AppendTag(def) end
			if emptyCustom then
				items[#items + 1] = {
					type = "title",
					text = T("FRIEND_TAGS_NO_CUSTOM_TAGS", "No custom tags yet"),
				}
			end
		end
	end

	if featureEnabled then
		items[#items + 1] = { type = "divider" }
		items[#items + 1] = {
			text = T("FRIEND_TAGS_CREATE_CUSTOM", "Create Custom Tag"),
			func = function()
				self:ShowCustomTagDialog(friend, displayName, refreshCallback)
			end,
		}
		items[#items + 1] = {
			text = T("FRIEND_TAGS_MANAGE", "Manage Tags"),
			func = function()
				self:OpenTagManager()
			end,
		}
	end

	return items
end

function FriendTags:PopulateMenuContent(submenu, friend, explicitUID, displayName, refreshCallback, options)
	if not submenu or not submenu.CreateTitle then
		return false
	end
	options = options or {}
	friend = self:NormalizeFriendContext(friend, explicitUID)
	local items = self:GetMenuItems(friend, explicitUID, displayName, refreshCallback, options)
	if #items == 0 then
		return false
	end

	if BFL.PopulateSimpleMenu then
		BFL.PopulateSimpleMenu(submenu, items)
	end

	return true
end

local function FormatTagMenuTitle(showCount, count)
	if showCount and count > 0 then
		return string.format(T("FRIEND_TAGS_MENU_TITLE_COUNT", "Friend Tags (%d)"), count)
	end
	return T("FRIEND_TAGS_MENU_TITLE", "Friend Tags")
end

function FriendTags:GetMenuTitle(friend, explicitUID)
	friend = self:NormalizeFriendContext(friend, explicitUID)
	local tags = self:GetTagsForFriend(friend, "menu")
	return FormatTagMenuTitle(self:GetSetting("showMenuTagCounts", true), #tags)
end

function FriendTags:GetSettingsSampleTagText(surface, settings, tags)
	if not self:CanDisplayTags(surface, nil, false, settings) then return nil end
	if surface == "menu" then return FormatTagMenuTitle(settings.showMenuTagCounts ~= false, #tags) end
	if surface == "search" then
		local searchable = {}
		for _, tag in ipairs(tags) do
			if IsTagSourceSearchable(tag.source, settings) then searchable[#searchable + 1] = tag end
		end
		return FormatTagNames(searchable, #searchable)
	end
	return FormatTagNames(tags, settings.maxTooltipChips or 8, false)
end

function FriendTags:PopulateMenu(rootDescription, friend, explicitUID, displayName, refreshCallback, options)
	if not rootDescription or not rootDescription.CreateButton or not CanShowTagMenu(self) then
		return false
	end
	options = options or {}
	friend = self:NormalizeFriendContext(friend, explicitUID)
	local featureEnabled = self:IsEnabled()
	if not featureEnabled and not (friend.type == "bnet" and self:AreBlizzardTagsEnabled()) then
		return false
	end

	local title = self:GetMenuTitle(friend, explicitUID)
	local titleVersion, titleLocale = BFL.FriendTagsVersion, BFL.ConfiguredLocale
	local submenu = rootDescription:CreateButton(title)
	if submenu.AddInitializer then
		submenu:AddInitializer(function(button)
			local version, locale = BFL.FriendTagsVersion, BFL.ConfiguredLocale
			if titleVersion ~= version or titleLocale ~= locale then
				title = self:GetMenuTitle(friend, explicitUID)
				titleVersion, titleLocale = version, locale
			end
			if button.fontString and button.fontString.SetTextToFit then
				button.fontString:SetTextToFit(title)
			elseif button.Text and button.Text.SetText then
				button.Text:SetText(title)
			end
		end)
	end

	local populated = self:PopulateMenuContent(submenu, friend, explicitUID, displayName, refreshCallback, options)
	if populated then
		BFL.Compat.SetScrollableMenu(rootDescription, submenu, 320)
	end
	return populated
end

local function CreateAndAssignCustomTag(editBox, data)
	if data and data.create then return data.create(editBox and editBox:GetText()) end
	local tagId, reason = FriendTags:CreateCustomTag(editBox and editBox:GetText())
	if not tagId then
		FriendTags:ShowTagNameError(reason)
	elseif data and data.friend
		and FriendTags:SetCustomTagForFriend(data.friend, tagId, true, data.refreshCallback) then
		NotifyTagAssignment(data.friend, { tagId })
	end
end

function FriendTags:Initialize()
	self:NormalizeDB()
	self.migrationFailures = {}
	self.pendingBlizzardTagSets = {}
	self.pendingBlizzardTagWrites = {}

	StaticPopupDialogs["BFL_FRIEND_TAGS_CREATE_CUSTOM_TAG"] = {
		text = T("FRIEND_TAGS_CUSTOM_PROMPT", "Create custom friend tag for %s:"),
		button1 = ACCEPT,
		button2 = CANCEL,
		hasEditBox = true,
		editBoxWidth = 220,
		OnShow = function(dialog)
			local editBox = GetPopupEditBox(dialog)
			if editBox then
				editBox:SetText("")
				editBox:SetFocus()
			end
		end,
		OnAccept = function(dialog, data)
			CreateAndAssignCustomTag(GetPopupEditBox(dialog), data)
		end,
		EditBoxOnEnterPressed = function(editBox, data)
			local dialog = editBox:GetParent()
			local popupData = data or (dialog and dialog.data)
			CreateAndAssignCustomTag(editBox, popupData)
			if dialog then
				dialog:Hide()
			end
		end,
		EditBoxOnEscapePressed = function(editBox)
			editBox:GetParent():Hide()
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}

	local selection = {}
	for key, value in pairs(StaticPopupDialogs.BFL_FRIEND_TAGS_CREATE_CUSTOM_TAG) do selection[key] = value end
	selection.text = BFL.L.FRIEND_SELECTION_CUSTOM_TAG_PROMPT
	StaticPopupDialogs.BFL_FRIEND_TAGS_CREATE_SELECTION = selection

	if BFL.RegisterEventCallback then
		if self:IsBlizzardTagAPIAvailable() then
			BFL:RegisterEventCallback("BATTLE_NET_FRIEND_TAG_ENABLED_STATUS_UPDATED", function()
				self.migrationFailures = {}
				RefreshSurfaces()
			end, 35)
		end
		BFL:RegisterEventCallback("BN_FRIEND_INFO_CHANGED", function(friendIndex)
			local FriendsList = BFL:GetModule("FriendsList")
			local tagsChanged, friend, canReconcileUnknownEvent
			if FriendsList and FriendsList.GetLastBNetFriendInfoEventTagsChanged then
				tagsChanged, friend, canReconcileUnknownEvent =
					FriendsList:GetLastBNetFriendInfoEventTagsChanged(friendIndex)
			end
			if tagsChanged == false then
				return
			end
			if tagsChanged == true and friend then
				-- FriendsList already scheduled the authoritative list rebuild. Only
				-- invalidate this account's aliases and runtime tag surfaces; using the
				-- global fallback here would discard every persistent row-chip cache.
				RefreshFriendAssignment(nil, friend, nil, true)
				return
			end
			if canReconcileUnknownEvent then
				-- A nil Retail payload still requires the authoritative list rebuild,
				-- but that rebuild compares compact per-account tag masks and targets
				-- only changed friends. Do not discard every persistent row cache here.
				return
			end
			-- This synchronous event often arrives once per Battle.net friend. Mark
			-- the aggregate cache dirty only for an unknown event payload, then clear
			-- it lazily when a tag surface is next observed.
			DeferAllFriendAssignmentRefresh()
		end, 85)
	end
end

return FriendTags
