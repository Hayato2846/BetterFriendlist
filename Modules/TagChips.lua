-- Modules/TagChips.lua
-- Lightweight row chip rendering for FriendTags.

local ADDON_NAME, BFL = ...

local TagChips = BFL:RegisterModule("TagChips", {})

local DEFAULT_CHIP_ICON_SIZE = 11
local DEFAULT_CHIP_FONT = "Friz Quadrata TT"
local DEFAULT_CHIP_FONT_SIZE = 10
local DEFAULT_CHIP_FONT_FLAGS = "SLUG"
local DEFAULT_CHIPS_PER_LINE = 3
local FULL_WIDTH_ROW_INSET = 8
local STANDALONE_CHIP_MAX_WIDTH = 180
local MAX_ROW_CHIPS = 20
local CHIP_BORDER_INSET = 1
local BLIZZARD_PICKER_ICON_ZOOM = 0.16
local EMPTY_TABLE = {}
local OVERFLOW_PROFILE = { color = { r = 0.45, g = 0.45, b = 0.45, a = 1 }, textColor = { r = 1, g = 1, b = 1, a = 1 } }
local DEFAULT_CHIP_COLOR = { r = 0.50, g = 0.78, b = 1.00, a = 1 }
local DEFAULT_TEXT_COLOR = { r = 1, g = 1, b = 1, a = 1 }

local function GetFriendTags()
	return BFL:GetModule("FriendTags")
end

local function ClampNumber(value, minimum, maximum, fallback)
	value = tonumber(value)
	if not value then
		value = fallback
	end
	return math.max(minimum, math.min(maximum, value))
end

local resolvedChipMetrics
local resolvedChipMetricsFriendTags
local resolvedChipMetricsDefinitionVersion

local function GetMetricSetting(settings, key, fallback)
	local value = settings and settings[key]
	if value == nil then
		return fallback
	end
	return value
end

local function ResolveChipMetrics(FriendTags, definitionVersion, sampleSettings)
	FriendTags = FriendTags or GetFriendTags()
	definitionVersion = definitionVersion
		or (FriendTags and FriendTags.GetDefinitionVersion and FriendTags:GetDefinitionVersion())
		or BFL.FriendTagsDefinitionVersion
		or BFL.FriendTagsVersion
		or 0
	if
		not sampleSettings
		and resolvedChipMetrics
		and resolvedChipMetricsFriendTags == FriendTags
		and resolvedChipMetricsDefinitionVersion == definitionVersion
	then
		return resolvedChipMetrics
	end

	-- Every visual Friend Tag setting bumps the definition version. Resolve the
	-- immutable metrics table once per version instead of once per rendered row.
	local settings = sampleSettings or FriendTags and FriendTags.GetSettings and FriendTags:GetSettings()
	local iconSize = ClampNumber(
		GetMetricSetting(settings, "chipIconSize", DEFAULT_CHIP_ICON_SIZE),
		8,
		24,
		DEFAULT_CHIP_ICON_SIZE
	)
	local fontSize = ClampNumber(
		GetMetricSetting(settings, "chipFontSize", DEFAULT_CHIP_FONT_SIZE),
		8,
		24,
		DEFAULT_CHIP_FONT_SIZE
	)
	local fontName = GetMetricSetting(settings, "chipFont", DEFAULT_CHIP_FONT)
	if type(fontName) ~= "string" or fontName == "" then
		fontName = DEFAULT_CHIP_FONT
	end
	local fontFlags = GetMetricSetting(settings, "chipFontFlags", DEFAULT_CHIP_FONT_FLAGS) or DEFAULT_CHIP_FONT_FLAGS
	local fontPath = STANDARD_TEXT_FONT
	if BFL.FontManager and BFL.FontManager.ResolveFontPath then
		fontPath = BFL.FontManager:ResolveFontPath(fontName)
	end
	if BFL.FontManager and BFL.FontManager.GetFontFlags then
		fontFlags = BFL.FontManager:GetFontFlags(fontFlags)
	end
	local height = math.max(iconSize + 3, fontSize + 4)
	local metrics = {
		iconSize = iconSize,
		fontName = fontName,
		fontPath = fontPath,
		fontSize = fontSize,
		fontFlags = fontFlags or "",
		height = height,
		chipGap = 4,
		rowGap = 2,
		iconLeft = 4,
		iconTextGap = 3,
		rightPadding = 5,
		textPadding = 6,
		minimumWidth = math.max(26, height),
		overflowWidth = math.max(30, height),
	}
	if not sampleSettings then
		resolvedChipMetrics = metrics
		resolvedChipMetricsFriendTags = FriendTags
		resolvedChipMetricsDefinitionVersion = FriendTags and FriendTags.GetDefinitionVersion and FriendTags:GetDefinitionVersion()
			or definitionVersion
	end
	return metrics
end

local function CopyColor(color, fallback)
	color = type(color) == "table" and color or fallback
	if type(color) ~= "table" then
		return 1, 1, 1, 1
	end
	return tonumber(color.r) or 1, tonumber(color.g) or 1, tonumber(color.b) or 1, color.a == nil and 1 or (tonumber(color.a) or 1)
end

local function ApplyPillGeometry(pill, chip, inset, height)
	if not pill then
		return
	end
	local diameter = height - (inset * 2)
	local radius = diameter / 2
	pill.left:ClearAllPoints()
	pill.left:SetSize(diameter, diameter)
	pill.left:SetPoint("LEFT", chip, "LEFT", inset, 0)
	pill.right:ClearAllPoints()
	pill.right:SetSize(diameter, diameter)
	pill.right:SetPoint("RIGHT", chip, "RIGHT", -inset, 0)
	pill.middle:ClearAllPoints()
	pill.middle:SetPoint("TOPLEFT", chip, "TOPLEFT", inset + radius, -inset)
	pill.middle:SetPoint("BOTTOMRIGHT", chip, "BOTTOMRIGHT", -(inset + radius), inset)
end

local function CreatePillLayer(chip, layer, inset, height)
	local pill = {}
	-- Use the neutral portrait alpha circle directly. The previous RaidBlips
	-- atlas contains artwork around the circle and produced jagged pill seams.
	pill.left = chip:CreateTexture(nil, layer)
	pill.left:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")

	pill.right = chip:CreateTexture(nil, layer)
	pill.right:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")

	pill.middle = chip:CreateTexture(nil, layer)
	pill.middle:SetColorTexture(1, 1, 1, 1)
	ApplyPillGeometry(pill, chip, inset, height)
	return pill
end

local function SetPillColor(pill, r, g, b, a)
	if not pill then
		return
	end
	pill.left:SetVertexColor(r, g, b, a)
	pill.right:SetVertexColor(r, g, b, a)
	pill.middle:SetColorTexture(r, g, b, a)
end

local function SetPillShown(pill, shown)
	if not pill then
		return
	end
	for _, region in pairs(pill) do
		if shown then
			region:Show()
		else
			region:Hide()
		end
	end
end

local function SetChipPillColors(border, fill, color)
	local r, g, b, a = CopyColor(color, DEFAULT_CHIP_COLOR)
	SetPillColor(border, 0, 0, 0, 1)
	-- Preserve the color while the one-pixel inset reveals the black outline.
	SetPillColor(fill, r, g, b, math.min(0.94, a))
end

local function ApplyFont(fontString, metrics)
	if not fontString then
		return
	end
	if _G.BetterFriendlistFriendsFontSmall then
		fontString:SetFontObject(_G.BetterFriendlistFriendsFontSmall)
	elseif _G.GameFontHighlightSmall then
		fontString:SetFontObject(_G.GameFontHighlightSmall)
	end
	metrics = metrics or ResolveChipMetrics()
	local applied = false
	if BFL.FontManager and BFL.FontManager.SafeSetFont then
		applied = BFL.FontManager:SafeSetFont(fontString, metrics.fontPath, metrics.fontSize, metrics.fontFlags)
	elseif fontString.SetFont and metrics.fontPath then
		local ok, result = pcall(fontString.SetFont, fontString, metrics.fontPath, metrics.fontSize, metrics.fontFlags)
		applied = ok and result ~= false
	end
	if not applied and fontString.GetFont and fontString.SetFont then
		local path, _, flags = fontString:GetFont()
		if path then
			pcall(fontString.SetFont, fontString, path, metrics.fontSize, flags)
		end
	end
	if fontString.SetMaxLines then
		fontString:SetMaxLines(1)
	end
	fontString:SetWordWrap(false)
	fontString:SetJustifyH("LEFT")
end

local measureLabel
local measuredLabelWidths = {}
local measuredLabelVersion
local chipFontPath
local chipFontFlags
local chipConfiguredFontSize
local chipFontVersion = 0
local tableMeasureLabel, tableMeasureFont

local function GetChipFontVersion(metrics)
	metrics = metrics or ResolveChipMetrics()
	if metrics.tableFontKey then return metrics.tableFontKey end
	if
		metrics.fontPath ~= chipFontPath
		or metrics.fontFlags ~= chipFontFlags
		or metrics.fontSize ~= chipConfiguredFontSize
	then
		chipFontPath = metrics.fontPath
		chipFontFlags = metrics.fontFlags
		chipConfiguredFontSize = metrics.fontSize
		chipFontVersion = chipFontVersion + 1
		if measureLabel then
			ApplyFont(measureLabel, metrics)
		end
	end
	return chipFontVersion
end

local function MeasureLabelWidth(labelText, metrics)
	labelText = tostring(labelText or "")
	if metrics and metrics.tableFontKey then
		local widths = metrics.tableLabelWidths
		if widths[labelText] ~= nil then return widths[labelText] end
		if not tableMeasureLabel then tableMeasureLabel = UIParent:CreateFontString(nil, "ARTWORK") end
		if tableMeasureFont ~= metrics.tableFontKey then
			ApplyFont(tableMeasureLabel, metrics)
			tableMeasureFont = metrics.tableFontKey
		end
		tableMeasureLabel:SetText(labelText)
		local width = tableMeasureLabel:GetStringWidth() or 0
		widths[labelText] = width
		return width
	end
	local version = GetChipFontVersion(metrics)
	if measuredLabelVersion ~= version then
		measuredLabelWidths = {}
		measuredLabelVersion = version
	end
	if measuredLabelWidths[labelText] then
		return measuredLabelWidths[labelText]
	end
	if not measureLabel then
		measureLabel = UIParent:CreateFontString(nil, "ARTWORK")
		ApplyFont(measureLabel, metrics)
	end
	measureLabel:SetText(labelText)
	local width = measureLabel:GetStringWidth() or 0
	measuredLabelWidths[labelText] = width
	return width
end

local function GetDesiredChipWidth(labelText, hasIcon, overflow, metrics)
	metrics = metrics or ResolveChipMetrics()
	if overflow then
		return metrics.overflowWidth
	elseif labelText == "" and hasIcon then
		return metrics.height
	end
	local padding = hasIcon
		and (metrics.iconLeft + metrics.iconSize + metrics.iconTextGap + metrics.rightPadding)
		or (metrics.textPadding * 2)
	return math.max(metrics.minimumWidth, MeasureLabelWidth(labelText, metrics) + padding)
end

local function GetRowSetting(friendsList, tags, key, fallback)
	local sample = friendsList and friendsList.settingsSampleTagSettings
	if sample and sample[key] ~= nil then return sample[key] end
	if tags then return tags:GetSetting(key, fallback) end
	return fallback
end

local function GetRowInsets(friendsList, FriendTags, friend)
	FriendTags = FriendTags or GetFriendTags()
	if GetRowSetting(friendsList, FriendTags, "fullWidthTagRows", false) == true then
		return FULL_WIDTH_ROW_INSET, FULL_WIDTH_ROW_INSET
	end
	local FriendsUI = BFL:GetModule("FriendsUI")
	local modern = FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive()
	local textLeftInset = modern and 38 or 44
	local rightInset = 84
	if friendsList and friendsList.GetFriendTagRowRightInset then
		rightInset = tonumber(friendsList:GetFriendTagRowRightInset(friend)) or rightInset
	end
	return textLeftInset, math.max(0, rightInset)
end

local function GetAvailableRowWidth(friendsList, FriendTags, friend)
	local buttonWidth = friendsList and friendsList.GetButtonWidth and friendsList:GetButtonWidth() or 300
	local leftInset, rightInset = GetRowInsets(friendsList, FriendTags, friend)
	return math.max(36, math.floor(buttonWidth - leftInset - rightInset))
end

local function ClearChip(chip)
	chip._bflVisualProfile, chip._bflVisualLabel = nil, nil
	chip.label:SetText("")
	chip.icon:SetTexture(nil)
	chip:Hide()
end

local function ReleaseSurplusChips(row, keep)
	local chips, viewport = row.chips, row.bflTagViewport
	local pool = viewport and viewport.bflFreeTagChips
	for index = #chips, keep + 1, -1 do
		local chip = chips[index]
		ClearChip(chip)
		if pool then
			chip:ClearAllPoints()
			chip:SetParent(viewport)
			pool[#pool + 1] = chip
			chips[index] = nil
		end
	end
end

function TagChips:ReleaseRenderedRow(row)
	row:Hide()
	row:ClearAllPoints()
	ReleaseSurplusChips(row, 0)
end

function TagChips:ReleaseWindowRowData()
	self.rowDataByFriend, self.scalarRowCache, self.transientRowDataByFriend = nil, nil, nil
	self.rowDataByFriendCount = 0
	if tableMeasureLabel then tableMeasureLabel:SetText("") end
end

local SECRET_FRIEND_IDENTITY_PART = {}

local function GetFriendIdentityPart(value)
	if value == nil then
		return nil
	end
	if BFL.IsSecret and BFL:IsSecret(value) then
		return SECRET_FRIEND_IDENTITY_PART
	end
	return value
end

local function FriendIdentityMatches(data, friend, persistentUID)
	local friendValueType = type(friend)
	if not data or data.cacheFriendValueType ~= friendValueType then
		return false
	end
	if friendValueType ~= "table" then
		return data.cacheFriendScalar == GetFriendIdentityPart(persistentUID or friend)
	end
	local gameAccountInfo = type(friend.gameAccountInfo) == "table" and friend.gameAccountInfo or nil
	return data.cacheFriendType == GetFriendIdentityPart(friend.type)
		and data.cacheFriendPersistentUID == GetFriendIdentityPart(persistentUID)
		and data.cacheFriendUID == GetFriendIdentityPart(friend.uid)
		and data.cacheFriendBattleTag == GetFriendIdentityPart(friend.battleTag)
		and data.cacheFriendBNetAccountID == GetFriendIdentityPart(friend.bnetAccountID)
		and data.cacheFriendName == GetFriendIdentityPart(friend.name)
		and data.cacheFriendCharacterName == GetFriendIdentityPart(friend.characterName)
		and data.cacheFriendRealmName == GetFriendIdentityPart(friend.realmName)
		and data.cacheFriendGameCharacterName == GetFriendIdentityPart(gameAccountInfo and gameAccountInfo.characterName)
		and data.cacheFriendGameRealmName == GetFriendIdentityPart(gameAccountInfo and gameAccountInfo.realmName)
end

local function StoreFriendIdentity(data, friend, persistentUID)
	local friendValueType = type(friend)
	data.cacheFriendValueType = friendValueType
	if friendValueType ~= "table" then
		data.cacheFriendScalar = GetFriendIdentityPart(persistentUID or friend)
		data.cacheFriendType = nil
		data.cacheFriendPersistentUID = nil
		data.cacheFriendUID = nil
		data.cacheFriendBattleTag = nil
		data.cacheFriendBNetAccountID = nil
		data.cacheFriendName = nil
		data.cacheFriendCharacterName = nil
		data.cacheFriendRealmName = nil
		data.cacheFriendGameCharacterName = nil
		data.cacheFriendGameRealmName = nil
		return
	end

	local gameAccountInfo = type(friend.gameAccountInfo) == "table" and friend.gameAccountInfo or nil
	data.cacheFriendScalar = nil
	data.cacheFriendType = GetFriendIdentityPart(friend.type)
	data.cacheFriendPersistentUID = GetFriendIdentityPart(persistentUID)
	data.cacheFriendUID = GetFriendIdentityPart(friend.uid)
	data.cacheFriendBattleTag = GetFriendIdentityPart(friend.battleTag)
	data.cacheFriendBNetAccountID = GetFriendIdentityPart(friend.bnetAccountID)
	data.cacheFriendName = GetFriendIdentityPart(friend.name)
	data.cacheFriendCharacterName = GetFriendIdentityPart(friend.characterName)
	data.cacheFriendRealmName = GetFriendIdentityPart(friend.realmName)
	data.cacheFriendGameCharacterName = GetFriendIdentityPart(gameAccountInfo and gameAccountInfo.characterName)
	data.cacheFriendGameRealmName = GetFriendIdentityPart(gameAccountInfo and gameAccountInfo.realmName)
end

local function GetRowCacheContext(friendsList, FriendTags, friend)
	local settingsCache = friendsList and friendsList.settingsCache
	FriendTags = FriendTags or GetFriendTags()
	local tagsDefinitionVersion = FriendTags and FriendTags.GetDefinitionVersion and FriendTags:GetDefinitionVersion()
		or BFL.FriendTagsVersion
		or 0
	local tagsGlobalAssignmentVersion = FriendTags and FriendTags.GetAssignmentVersion and FriendTags:GetAssignmentVersion()
		or BFL.FriendTagsVersion
		or 0
	-- Tag definitions carry every Friend Tag visual setting change. General BFL
	-- settings (filters, search, selected tab) must not invalidate all row chips.
	-- Streamer Mode is deliberately tracked separately from SettingsVersion: it
	-- changes tag visibility without changing definitions and must never reuse a
	-- previously visible row-chip result.
	local metrics = ResolveChipMetrics(FriendTags, tagsDefinitionVersion, friendsList and friendsList.settingsSampleTagSettings)
	local fontVersion = GetChipFontVersion(metrics)
	local streamerMode = (friendsList and friendsList.settingsSampleStreamerMode)
		or (BetterFriendlistDB and BetterFriendlistDB.streamerModeActive)
	local streamerModeFlag = streamerMode and 1 or 0
	local settingsVersion = (fontVersion * 2) + streamerModeFlag
	local compactModeFlag = settingsCache and settingsCache.compactMode and 1 or 0
	local infoDisabledFlag = settingsCache and settingsCache.infoDisabled and 1 or 0
	local availableWidth = GetAvailableRowWidth(friendsList, FriendTags, friend)

	return tagsDefinitionVersion,
		tagsGlobalAssignmentVersion,
		settingsVersion,
		compactModeFlag,
		infoDisabledFlag,
		availableWidth,
		metrics
end

local function NormalizeGroupCacheKey(groupId)
	return groupId == nil and "" or tostring(groupId)
end

local function RowDataInputsMatch(data, friend, persistentUID, tagsDefinitionVersion, settingsVersion, compactMode, infoDisabled, availableWidth, groupCacheKey)
	return data
		and FriendIdentityMatches(data, friend, persistentUID)
		and data.cacheTagsDefinitionVersion == tagsDefinitionVersion
		and data.cacheSettingsVersion == settingsVersion
		and data.cacheCompactMode == compactMode
		and data.cacheInfoDisabled == infoDisabled
		and data.availableWidth == availableWidth
		and data.cacheGroupId == groupCacheKey
end

local function GetFriendAssignmentVersion(friend, FriendTags, persistentUID)
	return FriendTags and FriendTags.GetFriendAssignmentVersion and FriendTags:GetFriendAssignmentVersion(friend, persistentUID)
		or BFL.FriendTagsVersion
		or 0
end

local function RowDataMatches(
	data,
	tagsDefinitionVersion,
	tagsGlobalAssignmentVersion,
	settingsVersion,
	compactMode,
	infoDisabled,
	availableWidth,
	groupCacheKey,
	friend,
	FriendTags,
	persistentUID
)
	if not RowDataInputsMatch(
		data,
		friend,
		persistentUID,
		tagsDefinitionVersion,
		settingsVersion,
		compactMode,
		infoDisabled,
		availableWidth,
		groupCacheKey
	) then
		return false
	end
	if data.cacheTagsGlobalAssignmentVersion == tagsGlobalAssignmentVersion then
		return true, data.cacheTagsAssignmentVersion
	end

	local tagsAssignmentVersion = GetFriendAssignmentVersion(friend, FriendTags, persistentUID)
	if data.cacheTagsAssignmentVersion == tagsAssignmentVersion then
		data.cacheTagsGlobalAssignmentVersion = tagsGlobalAssignmentVersion
		return true, tagsAssignmentVersion
	end
	return false, tagsAssignmentVersion
end

local function CreateRowData(friend, persistentUID, tagsDefinitionVersion, tagsGlobalAssignmentVersion, tagsAssignmentVersion, settingsVersion, compactMode, infoDisabled, availableWidth, groupCacheKey)
	local data = {
		cacheTagsDefinitionVersion = tagsDefinitionVersion,
		cacheTagsGlobalAssignmentVersion = tagsGlobalAssignmentVersion,
		cacheTagsAssignmentVersion = tagsAssignmentVersion,
		cacheSettingsVersion = settingsVersion,
		cacheCompactMode = compactMode,
		cacheInfoDisabled = infoDisabled,
		cacheGroupId = groupCacheKey,
		availableWidth = availableWidth,
		canRender = false,
		height = 0,
		compactMode = nil,
		iconOnly = false,
		maxChips = 0,
		chipsPerLine = DEFAULT_CHIPS_PER_LINE,
		fullWidthTagRows = false,
		lineCount = 0,
		renderableTags = EMPTY_TABLE,
	}
	StoreFriendIdentity(data, friend, persistentUID)
	return data
end

local function ReleaseRenderableTags(data)
	local renderableTags = data and data.renderableTags
	if type(renderableTags) ~= "table" or renderableTags == EMPTY_TABLE then
		return
	end
	local pool = data._renderableTagPool
	if type(pool) ~= "table" then
		pool = {}
		data._renderableTagPool = pool
	end
	for index = #renderableTags, 1, -1 do
		local entry = renderableTags[index]
		renderableTags[index] = nil
		if type(entry) == "table" then
			entry.tag = nil
			entry.labelText = nil
			entry.profile = nil
			pool[#pool + 1] = entry
		end
	end
end

local function ResetRowData(data, friend, persistentUID, tagsDefinitionVersion, tagsGlobalAssignmentVersion, tagsAssignmentVersion, settingsVersion, compactMode, infoDisabled, availableWidth, groupCacheKey)
	if data then
		ReleaseRenderableTags(data)
		StoreFriendIdentity(data, friend, persistentUID)
	else
		data = CreateRowData(friend, persistentUID, tagsDefinitionVersion, tagsGlobalAssignmentVersion, tagsAssignmentVersion, settingsVersion, compactMode, infoDisabled, availableWidth, groupCacheKey)
	end
	data.cacheTagsDefinitionVersion = tagsDefinitionVersion
	data.cacheTagsGlobalAssignmentVersion = tagsGlobalAssignmentVersion
	data.cacheTagsAssignmentVersion = tagsAssignmentVersion
	data.cacheSettingsVersion = settingsVersion
	data.cacheCompactMode = compactMode
	data.cacheInfoDisabled = infoDisabled
	data.cacheGroupId = groupCacheKey
	data.availableWidth = availableWidth
	data.canRender = false
	data.height = 0
	data.compactMode = nil
	data.iconOnly = false
	data.maxChips = 0
	data.chipsPerLine = DEFAULT_CHIPS_PER_LINE
	data.fullWidthTagRows = false
	data.lineCount = 0
	data.metrics = nil
	data.renderableTags = EMPTY_TABLE
	return data
end

local function AcquireRenderableTagEntry(data)
	local pool = data and data._renderableTagPool
	local entry
	if type(pool) == "table" and #pool > 0 then
		entry = pool[#pool]
		pool[#pool] = nil
	else
		entry = {}
	end
	return entry
end

local function GetCompactRowMode(friendsList, FriendTags)
	FriendTags = FriendTags or GetFriendTags()
	if not (friendsList and friendsList.settingsCache and friendsList.settingsCache.compactMode) then
		return nil
	end
	return GetRowSetting(friendsList, FriendTags, "compactRowMode", "icon_only")
end

local function CanRenderRow(friend, friendsList, FriendTags)
	if not friend or not friendsList or not friendsList.settingsCache then
		return false
	end
	if friendsList.settingsCache.infoDisabled then
		return false
	end
	FriendTags = FriendTags or GetFriendTags()
	if not (
		FriendTags and FriendTags.CanDisplayTags and FriendTags:CanDisplayTags("row", nil, friendsList.settingsSampleStreamerMode, friendsList.settingsSampleTagSettings)
	) then
		return false
	end
	local compactMode = GetCompactRowMode(friendsList, FriendTags)
	return compactMode ~= "hidden"
end

local function GetIconZoom(profile)
	if type(profile) ~= "table" or profile.iconZoom == nil or profile.iconZoom == false then
		return nil
	end
	if profile.iconZoom == true then
		return BLIZZARD_PICKER_ICON_ZOOM
	end
	local zoom = tonumber(profile.iconZoom)
	return zoom and math.max(0, math.min(0.45, zoom)) or nil
end

local function ApplyZoomedTexCoord(texture, texCoord, zoom)
	local left = type(texCoord) == "table" and (tonumber(texCoord[1]) or 0) or 0
	local right = type(texCoord) == "table" and (tonumber(texCoord[2]) or 1) or 1
	local top = type(texCoord) == "table" and (tonumber(texCoord[3]) or 0) or 0
	local bottom = type(texCoord) == "table" and (tonumber(texCoord[4]) or 1) or 1
	zoom = tonumber(zoom) or BLIZZARD_PICKER_ICON_ZOOM
	local width = right - left
	local height = bottom - top
	texture:SetTexCoord(left + (width * zoom), right - (width * zoom), top + (height * zoom), bottom - (height * zoom))
end

local function ApplyZoomedAtlasName(texture, atlasName, zoom)
	if type(atlasName) ~= "string" or atlasName == "" then
		return false
	end
	local info = BFL.GetAtlasInfo(atlasName)
	local textureFile = info and (info.file or info.filename)
	if textureFile then
		texture:SetTexture(textureFile)
		local left = tonumber(info.leftTexCoord) or 0
		local right = tonumber(info.rightTexCoord) or 1
		local top = tonumber(info.topTexCoord) or 0
		local bottom = tonumber(info.bottomTexCoord) or 1
		local width = right - left
		local height = bottom - top
		texture:SetTexCoord(left + (width * zoom), right - (width * zoom), top + (height * zoom), bottom - (height * zoom))
		texture:Show()
		return true
	end
	return false
end

local function GetPersistentRowCacheKey(friend, FriendTags)
	local friendType = type(friend)
	if friendType == "string" or friendType == "number" then
		return friendType .. "|" .. tostring(friend), tostring(friend)
	end
	if friendType ~= "table" or not (FriendTags and FriendTags.GetFriendUID) then
		return nil
	end
	local uid = FriendTags:GetFriendUID(friend)
	if not uid then
		return nil
	end
	return tostring(friend.type or "friend") .. "|" .. tostring(uid), uid
end

local function ApplyZoomedAtlas(texture, profile, zoom)
	if not (texture and type(profile) == "table" and profile.iconType == "atlas" and BFL.GetAtlasInfo) then
		return false
	end
	local primary = profile.iconValue
	local atlas = profile.atlas
	local fallback = profile.fallbackAtlas
	if ApplyZoomedAtlasName(texture, primary, zoom) then
		return true
	end
	if atlas ~= primary and ApplyZoomedAtlasName(texture, atlas, zoom) then
		return true
	end
	if fallback ~= primary and fallback ~= atlas then
		if ApplyZoomedAtlasName(texture, fallback, zoom) then
			return true
		end
	end
	return false
end

local function ApplyIcon(texture, profile)
	if not (texture and type(profile) == "table") then
		return false
	end
	local iconZoom = GetIconZoom(profile)
	-- Zoom is opt-in profile metadata: picker Blizzard icons use the shared
	-- default, while selected map-legend defaults can provide an exact crop.
	if iconZoom and ApplyZoomedAtlas(texture, profile, iconZoom) then
		BFL.Compat.ApplyIconTint(texture, profile.iconColor)
		return true
	end
	local applied = BFL.ApplyIconProfile and BFL.ApplyIconProfile(texture, profile) or false
	if applied and iconZoom and profile.iconType ~= "atlas" then
		ApplyZoomedTexCoord(texture, profile.texCoord, iconZoom)
	end
	return applied
end

function TagChips:ShowGroupHeaderIcon(button, profile, maxWidth)
	if not profile or profile.iconType == "none" or not (profile.iconValue or profile.icon or profile.texture or profile.atlas) then
		return 0
	end
	local size = math.min(ResolveChipMetrics().iconSize, math.max(1, button:GetHeight() - 4))
	if size > maxWidth then return 0 end

	local icon = button.TagHeaderIcon
	if not icon then
		-- Keep the icon outside the button's chrome so it survives texture stripping.
		local layer = CreateFrame("Frame", nil, button)
		layer:SetAllPoints(button)
		icon = layer:CreateTexture(nil, "ARTWORK")
		button.TagHeaderIcon = icon
	end
	-- Chip profiles are replaced when definitions change. Reuse the atlas and
	-- zoom coordinates while the same profile is bound during group toggles.
	if icon._bflHeaderIconProfile ~= profile then
		icon._bflHeaderIconProfile = nil
		if not ApplyIcon(icon, profile) then return 0 end
		icon._bflHeaderIconProfile = profile
	end
	icon:SetSize(size, size)
	icon:Show()
	return size
end

local function ApplyChipGeometry(chip, metrics)
	metrics = metrics or ResolveChipMetrics()
	local geometryKey = table.concat({ metrics.iconSize, metrics.fontSize, metrics.height }, ":")
	if chip._bflGeometryKey == geometryKey then
		return
	end
	chip:SetHeight(metrics.height)
	if chip.pillBorder then
		ApplyPillGeometry(chip.pillBorder, chip, 0, metrics.height)
		ApplyPillGeometry(chip.pillBackground, chip, CHIP_BORDER_INSET, metrics.height)
	end
	ApplyFont(chip.label, metrics)
	chip._bflGeometryKey = geometryKey
end

local function CreateChip(parent)
	local metrics = ResolveChipMetrics()
	local chip = CreateFrame("Frame", nil, parent)
	chip:SetHeight(metrics.height)
	chip:EnableMouse(false)

	chip.icon = chip:CreateTexture(nil, "ARTWORK")
	chip.icon:SetSize(metrics.iconSize, metrics.iconSize)
	chip.icon:SetPoint("LEFT", chip, "LEFT", metrics.iconLeft, 0)

	chip.label = chip:CreateFontString(nil, "OVERLAY")
	ApplyFont(chip.label, metrics)
	chip.label:SetPoint("LEFT", chip.icon, "RIGHT", metrics.iconTextGap, 0)
	chip.label:SetPoint("RIGHT", chip, "RIGHT", -metrics.rightPadding, 0)
	chip._bflGeometryKey = table.concat({ metrics.iconSize, metrics.fontSize, metrics.height }, ":")
	chip:Hide()
	return chip
end

local function UpdateChipVisual(chip, profile, labelText, allowIcon, overflow, maxWidth, forceRefresh, metrics)
	if not chip then
		return 0, false
	end
	metrics = metrics or ResolveChipMetrics()
	ApplyChipGeometry(chip, metrics)
	profile = type(profile) == "table" and profile or {}
	labelText = tostring(labelText or "")
	allowIcon = allowIcon ~= false
	overflow = overflow == true
	local fontVersion = GetChipFontVersion(metrics)
	if chip._bflAppliedFontVersion ~= fontVersion then
		ApplyFont(chip.label, metrics)
		chip._bflAppliedFontVersion = fontVersion
	end
	if
		not forceRefresh
		and chip._bflVisualProfile == profile
		and chip._bflVisualLabel == labelText
		and chip._bflVisualAllowIcon == allowIcon
		and chip._bflVisualOverflow == overflow
		and chip._bflVisualMaxWidth == maxWidth
		and chip._bflVisualFontVersion == fontVersion
		and chip._bflVisualGeometryKey == chip._bflGeometryKey
	then
		chip:Show()
		return chip._bflVisualWidth or 0, chip._bflVisualHasIcon == true
	end

	local tr, tg, tb, ta = CopyColor(profile.textColor, DEFAULT_TEXT_COLOR)
	chip.label:SetTextColor(tr, tg, tb, ta)
	chip.label:SetText(labelText)

	local hasIcon = allowIcon and (profile.iconValue or profile.icon or profile.texture or profile.atlas)
	if hasIcon then
		hasIcon = ApplyIcon(chip.icon, profile)
	end
	local iconOnly = labelText == "" and hasIcon == true and not overflow
	local bareIcon = iconOnly and profile.iconOnlyChip ~= true
	local iconOnlyOffsetX = iconOnly and not bareIcon and (tonumber(profile.chipIconOffsetX) or 0) or 0
	chip.bareIcon = bareIcon
	if not bareIcon then
		if not chip.pillBorder then
			chip.pillBorder = CreatePillLayer(chip, "BACKGROUND", 0, metrics.height)
			chip.pillBackground = CreatePillLayer(chip, "BORDER", CHIP_BORDER_INSET, metrics.height)
		end
		SetChipPillColors(chip.pillBorder, chip.pillBackground, profile.color)
	end
	SetPillShown(chip.pillBorder, not bareIcon)
	SetPillShown(chip.pillBackground, not bareIcon)
	chip.label:SetShown(not iconOnly)
	chip.icon:ClearAllPoints()
	chip.label:ClearAllPoints()
	if iconOnly then
		chip.icon:SetSize(metrics.iconSize, metrics.iconSize)
		chip.icon:SetPoint("CENTER", chip, "CENTER", iconOnlyOffsetX, 0)
	elseif hasIcon then
		chip.icon:SetSize(metrics.iconSize, metrics.iconSize)
		chip.icon:SetPoint("LEFT", chip, "LEFT", metrics.iconLeft, 0)
		chip.label:SetPoint("LEFT", chip.icon, "RIGHT", metrics.iconTextGap, 0)
		chip.label:SetPoint("RIGHT", chip, "RIGHT", -metrics.rightPadding, 0)
	else
		chip.icon:Hide()
		chip.icon:SetSize(metrics.iconSize, metrics.iconSize)
		chip.icon:SetPoint("LEFT", chip, "LEFT", metrics.iconLeft, 0)
		chip.label:SetPoint("LEFT", chip, "LEFT", metrics.textPadding, 0)
		chip.label:SetPoint("RIGHT", chip, "RIGHT", -metrics.textPadding, 0)
	end

	local desiredWidth = GetDesiredChipWidth(labelText, hasIcon == true, overflow, metrics)
	if maxWidth then
		desiredWidth = math.min(desiredWidth, maxWidth)
	end
	chip:SetWidth(desiredWidth)
	chip:Show()
	chip._bflVisualProfile = profile
	chip._bflVisualLabel = labelText
	chip._bflVisualAllowIcon = allowIcon
	chip._bflVisualOverflow = overflow
	chip._bflVisualMaxWidth = maxWidth
	chip._bflVisualFontVersion = fontVersion
	chip._bflVisualGeometryKey = chip._bflGeometryKey
	chip._bflVisualWidth = desiredWidth
	chip._bflVisualHasIcon = hasIcon == true
	return desiredWidth, hasIcon == true
end

function TagChips:EnsureRow(button, viewport)
	if not button then
		return nil
	end
	if button.friendTagRow then
		return button.friendTagRow
	end

	local row = CreateFrame("Frame", nil, button)
	row:SetHeight(ResolveChipMetrics().height)
	row:EnableMouse(false)
	row:Hide()
	row.chips = {}
	row.bflTagViewport = viewport
	if viewport then viewport.bflFreeTagChips = viewport.bflFreeTagChips or {} end

	button.friendTagRow = row
	return row
end

local function AcquireRowChip(row, index)
	local chip = row.chips[index]
	if chip then return chip end

	local viewport = row.bflTagViewport
	local pool = viewport and viewport.bflFreeTagChips
	chip = pool and table.remove(pool)
	if chip then
		chip:SetParent(row)
		chip:SetFrameLevel(row:GetFrameLevel() + 1)
	else
		chip = CreateChip(row)
	end
	row.chips[index] = chip
	return chip
end

function TagChips:GetVisibleRowTags(friend, friendsList, groupId, surface)
	local friendTags = GetFriendTags()
	if surface == "broker" then
		if not friendTags or not friendTags:CanDisplayTags(surface, nil, friendsList.settingsSampleStreamerMode, friendsList.settingsSampleTagSettings) then
			return EMPTY_TABLE
		end
	elseif not CanRenderRow(friend, friendsList, friendTags) then
		return EMPTY_TABLE
	end
	local groupTagId = type(groupId) == "string" and groupId:match("^tag:(.+)$") or nil
	if groupTagId and GetRowSetting(friendsList, friendTags, "hideAllDynamicGroupTagChips", false) then
		return EMPTY_TABLE
	end

	local tags
	if friendsList.settingsSample then
		tags = friend.settingsTagDefinitions or {}
		if not friend.settingsTagDefinitions and friend.sampleTags then
			for _, tag in ipairs(friendTags:GetAllTagDefinitions()) do
				if friendTags:ShouldIncludeTagOnSurface(tag, surface or "row") then
					tags[#tags + 1] = tag
					if #tags == (friend.sampleTagLimit or MAX_ROW_CHIPS) then break end
				end
			end
		end
	else
		tags = friendTags:GetTagsForFriend(friend, surface or "row")
	end
	if not groupTagId or not GetRowSetting(friendsList, friendTags, "hideDynamicGroupTagChip", false) then
		return tags
	end
	local visible = {}
	for _, tag in ipairs(tags) do
		if tostring(tag.id or "") ~= groupTagId then visible[#visible + 1] = tag end
	end
	return visible
end

function TagChips:GetRowData(friend, friendsList, groupId)
	local FriendTags = GetFriendTags()
	local persistentCacheKey, persistentUID
	if not (friendsList and friendsList.settingsSample) then
		persistentCacheKey, persistentUID = GetPersistentRowCacheKey(friend, FriendTags)
	end
	local groupCacheKey = NormalizeGroupCacheKey(groupId)
	if persistentCacheKey then
		persistentCacheKey = persistentCacheKey .. "|group:" .. groupCacheKey
	end
	local tagsDefinitionVersion, tagsGlobalAssignmentVersion, settingsVersion, compactModeFlag, infoDisabledFlag, availableWidth, metrics =
		GetRowCacheContext(friendsList, FriendTags, friend)
	if self.rowDataCacheDefinitionVersion ~= tagsDefinitionVersion then
		self.rowDataCacheDefinitionVersion = tagsDefinitionVersion
		self.rowDataByFriend = {}
		self.rowDataByFriendCount = 0
		self.scalarRowCache = {}
	end
	local data
	local tagsAssignmentVersion
	local useFriendCache = type(friend) == "table" and persistentCacheKey == nil
	local transientGroupCache

	if persistentCacheKey then
		if not self.rowDataByFriend then
			self.rowDataByFriend = {}
		end
		data = self.rowDataByFriend[persistentCacheKey]
		local matches
		matches, tagsAssignmentVersion = RowDataMatches(
			data,
			tagsDefinitionVersion,
			tagsGlobalAssignmentVersion,
			settingsVersion,
			compactModeFlag,
			infoDisabledFlag,
			availableWidth,
			groupCacheKey,
			friend,
			FriendTags,
			persistentUID
		)
		if matches then
			return data
		end
	elseif useFriendCache then
		self.transientRowDataByFriend = self.transientRowDataByFriend or setmetatable({}, { __mode = "k" })
		transientGroupCache = self.transientRowDataByFriend[friend]
		if not transientGroupCache then
			transientGroupCache = {}
			self.transientRowDataByFriend[friend] = transientGroupCache
		end
		data = transientGroupCache[groupCacheKey]
		local matches
		matches, tagsAssignmentVersion = RowDataMatches(
			data,
			tagsDefinitionVersion,
			tagsGlobalAssignmentVersion,
			settingsVersion,
			compactModeFlag,
			infoDisabledFlag,
			availableWidth,
			groupCacheKey,
			friend,
			FriendTags,
			persistentUID
		)
		if matches then
			return data
		end
	else
		if not self.scalarRowCache then
			self.scalarRowCache = {}
		end
		local cacheKey = friend
		if type(cacheKey) ~= "string" and type(cacheKey) ~= "number" then
			cacheKey = tostring(cacheKey or "")
		end
		cacheKey = tostring(cacheKey) .. "|group:" .. groupCacheKey
		data = self.scalarRowCache[cacheKey]
		local matches
		matches, tagsAssignmentVersion = RowDataMatches(
			data,
			tagsDefinitionVersion,
			tagsGlobalAssignmentVersion,
			settingsVersion,
			compactModeFlag,
			infoDisabledFlag,
			availableWidth,
			groupCacheKey,
			friend,
			FriendTags,
			persistentUID
		)
		if matches then
			return data
		end
	end

	tagsAssignmentVersion = tagsAssignmentVersion or GetFriendAssignmentVersion(friend, FriendTags, persistentUID)
	data = ResetRowData(
		data,
		friend,
		persistentUID,
		tagsDefinitionVersion,
		tagsGlobalAssignmentVersion,
		tagsAssignmentVersion,
		settingsVersion,
		compactModeFlag,
		infoDisabledFlag,
		availableWidth,
		groupCacheKey
	)
	data.fullWidthTagRows = GetRowSetting(friendsList, FriendTags, "fullWidthTagRows", false) == true
	if persistentCacheKey then
		if not self.rowDataByFriend[persistentCacheKey] then
			self.rowDataByFriendCount = (self.rowDataByFriendCount or 0) + 1
			if self.rowDataByFriendCount > 2048 then
				self.rowDataByFriend = {}
				self.rowDataByFriendCount = 1
			end
		end
		self.rowDataByFriend[persistentCacheKey] = data
	elseif transientGroupCache then
		transientGroupCache[groupCacheKey] = data
	else
		local cacheKey = friend
		if type(cacheKey) ~= "string" and type(cacheKey) ~= "number" then
			cacheKey = tostring(cacheKey or "")
		end
		cacheKey = tostring(cacheKey) .. "|group:" .. groupCacheKey
		self.scalarRowCache[cacheKey] = data
	end

	local tags = self:GetVisibleRowTags(friend, friendsList, groupId)
	if #tags == 0 then
		return data
	end

	local compactMode = GetCompactRowMode(friendsList, FriendTags)
	local iconOnly = compactMode == "icon_only"
	local maxChips = tonumber(GetRowSetting(friendsList, FriendTags, "maxRowChips", 3)) or 3
	maxChips = math.max(1, math.min(maxChips, MAX_ROW_CHIPS))
	local chipsPerLine = ClampNumber(GetRowSetting(friendsList, FriendTags, "chipsPerLine", DEFAULT_CHIPS_PER_LINE), 1, MAX_ROW_CHIPS, DEFAULT_CHIPS_PER_LINE)
	metrics = metrics or ResolveChipMetrics(FriendTags, tagsDefinitionVersion)
	local renderableTags = data.renderableTags
	if renderableTags == EMPTY_TABLE then
		renderableTags = data._renderableTags
		if type(renderableTags) ~= "table" then
			renderableTags = {}
			data._renderableTags = renderableTags
		end
	end
	for _, tag in ipairs(tags) do
		local profile = tag.chipProfile or {}
		local labelText = FriendTags.GetChipLabel and FriendTags:GetChipLabel(tag) or tag.name or ""
		if iconOnly then
			labelText = ""
		end
		local iconValue = profile.iconValue or profile.icon
		local hasIcon = iconValue and iconValue ~= ""
		if labelText ~= "" or hasIcon then
			local entry = AcquireRenderableTagEntry(data)
			entry.tag = tag
			entry.labelText = labelText
			entry.profile = profile
			renderableTags[#renderableTags + 1] = entry
		end
	end

	if #renderableTags == 0 then
		return data
	end

	data.canRender = true
	local visibleCount = math.min(#renderableTags, maxChips)
	local renderCount = visibleCount + (#renderableTags > visibleCount and 1 or 0)
	local cursorX = 0
	local chipsOnLine = 0
	local lineCount = 1
	for index = 1, renderCount do
		local overflow = index > visibleCount
		local entry = renderableTags[index]
		local profile = not overflow and entry and entry.profile or nil
		local labelText = overflow and string.format("+%d", #renderableTags - visibleCount) or (entry and entry.labelText or "")
		local hasIcon = not overflow and profile and (profile.iconValue or profile.icon or profile.texture or profile.atlas) ~= nil
		local desiredWidth = math.min(GetDesiredChipWidth(labelText, hasIcon == true, overflow, metrics), availableWidth)
		if chipsOnLine >= chipsPerLine or (chipsOnLine > 0 and cursorX + desiredWidth > availableWidth) then
			lineCount = lineCount + 1
			cursorX = 0
			chipsOnLine = 0
		end
		cursorX = cursorX + desiredWidth + metrics.chipGap
		chipsOnLine = chipsOnLine + 1
	end
	data.lineCount = lineCount
	data.height = (data.lineCount * metrics.height) + (data.lineCount * metrics.rowGap)
	data.compactMode = compactMode
	data.iconOnly = iconOnly
	data.maxChips = maxChips
	data.chipsPerLine = chipsPerLine
	data.metrics = metrics
	data.renderableTags = renderableTags
	return data
end

function TagChips:GetRowExtraHeight(friend, friendsList, groupId)
	return self:GetRowData(friend, friendsList, groupId).height
end

function TagChips:GetAvailableRowWidth(friendsList)
	return GetAvailableRowWidth(friendsList, GetFriendTags())
end

function TagChips:GetRowAnchor(button)
	if not button then
		return nil
	end
	local multiAccountRow = button.multiAccountRow
	if
		multiAccountRow
		and multiAccountRow.IsShown
		and multiAccountRow:IsShown()
	then
		return multiAccountRow
	end
	local info = button.Info
	if info and (not info.IsShown or info:IsShown()) then
		return info
	end
	return button.Name or button
end

function TagChips:UpdateRowChips(button, friend, friendsList, groupId, rowData)
	-- The provider can survive an in-place smart refresh while assignments or
	-- layout inputs change. Validate explicit data before rendering it; the
	-- version lookup itself is cached on the current friend record.
	if rowData then
		local FriendTags = GetFriendTags()
		local _, persistentUID = GetPersistentRowCacheKey(friend, FriendTags)
		local definitionVersion, globalAssignmentVersion, settingsVersion, compactMode, infoDisabled, availableWidth =
			GetRowCacheContext(friendsList, FriendTags, friend)
		if not RowDataMatches(
			rowData,
			definitionVersion,
			globalAssignmentVersion,
			settingsVersion,
			compactMode,
			infoDisabled,
			availableWidth,
			NormalizeGroupCacheKey(groupId),
			friend,
			FriendTags,
			persistentUID
		) then
			rowData = nil
		end
	end
	rowData = rowData or self:GetRowData(friend, friendsList, groupId)
	if not rowData.canRender then
		if button and button.friendTagRow then self:ReleaseRenderedRow(button.friendTagRow) end
		return false
	end
	local viewport = friendsList and not friendsList.settingsSample and friendsList.scrollBox or nil
	local row = self:EnsureRow(button, viewport)
	if not row then
		return false
	end

	local renderableTags = rowData.renderableTags
	local metrics = rowData.metrics or ResolveChipMetrics()
	local visibleCount = math.min(#renderableTags, rowData.maxChips)
	local overflow = #renderableTags - visibleCount
	local renderCount = visibleCount + (overflow > 0 and 1 or 0)

	row:ClearAllPoints()
	if rowData.fullWidthTagRows then
		-- Separate tag rows start below the complete friend-card content block and
		-- use the same inset for measurement and rendering. This keeps them clear
		-- of the status, game, and social-action controls on both UI styles.
		local buttonHeight = button.GetHeight and button:GetHeight() or rowData.height
		local baseRowHeight = math.max(0, buttonHeight - rowData.height)
		row:SetPoint(
			"TOPLEFT",
			button,
			"TOPLEFT",
			FULL_WIDTH_ROW_INSET,
			-(baseRowHeight + metrics.rowGap)
		)
		row:SetPoint("RIGHT", button, "RIGHT", -FULL_WIDTH_ROW_INSET, 0)
	else
		-- Multi-account details are a real third text line. Anchor chips below it
		-- instead of stacking both surfaces below Info. The right edge uses the
		-- same live control inset as measurement, so Compact rows do not wrap while
		-- usable space still exists before the game and Invite controls.
		local anchor = self:GetRowAnchor(button)
		local _, rightInset = GetRowInsets(friendsList, GetFriendTags(), friend)
		row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -metrics.rowGap)
		row:SetPoint("RIGHT", button, "RIGHT", -rightInset, 0)
	end
	row:SetHeight(rowData.height - metrics.rowGap)

	local availableWidth = rowData.availableWidth or GetAvailableRowWidth(friendsList, GetFriendTags(), friend)
	local cursorX = 0
	local lineIndex = 0
	local chipsOnLine = 0

	ReleaseSurplusChips(row, renderCount)
	for index = 1, renderCount do
		local chip = AcquireRowChip(row, index)
		local entry = renderableTags[index]
		local tag = entry and entry.tag
		local isOverflow = index > visibleCount
		local labelText = isOverflow and string.format("+%d", overflow) or entry.labelText or ""
		local profile = isOverflow and OVERFLOW_PROFILE or entry.profile or tag and tag.chipProfile or EMPTY_TABLE

		local desiredWidth = UpdateChipVisual(
			chip,
			profile,
			labelText,
			not isOverflow,
			isOverflow,
			availableWidth,
			nil,
			metrics
		)
		if chipsOnLine >= rowData.chipsPerLine or (chipsOnLine > 0 and cursorX + desiredWidth > availableWidth) then
			lineIndex = lineIndex + 1
			cursorX = 0
			chipsOnLine = 0
		end
		chip:ClearAllPoints()
		chip:SetPoint("TOPLEFT", row, "TOPLEFT", cursorX, -(lineIndex * (metrics.height + metrics.rowGap)))
		cursorX = cursorX + desiredWidth + metrics.chipGap
		chipsOnLine = chipsOnLine + 1
	end

	row:Show()
	return true
end

function TagChips:CreateStandaloneChip(parent)
	return parent and CreateChip(parent) or nil
end

function TagChips:UpdateStandaloneChip(chip, profile, labelText, maxWidth, maxHeight)
	local metrics = ResolveChipMetrics()
	local scale = maxHeight and math.min(1, maxHeight / metrics.height) or 1
	if maxHeight then
		chip:SetScale(scale)
	end
	local width, hasIcon = UpdateChipVisual(
		chip, profile, labelText, true, false, (maxWidth or STANDALONE_CHIP_MAX_WIDTH) / scale, true, metrics
	)
	return width * scale, hasIcon
end

local function AlignTagLine(cell, first, last, spare, offset, top, scale, alignment)
	if not cell or not alignment or alignment == "LEFT" then return end
	local x = offset + math.max(0, spare) / (alignment == "CENTER" and 2 or 1)
	for index = first, last do
		local chip = cell.tagChips[index]
		chip:SetPoint("TOPLEFT", cell, "TOPLEFT", x / scale, -top / scale)
		x = x + chip.tableTagAdvance
	end
end

local function LayoutTags(owner, tags, width, wrap, cell, offset, top, metrics, scale, limit, perLine, alignment, color)
	local lineHeight = metrics.height * scale
	local x, y, count, onLine = 0, 0, 0, 0
	for index = 1, math.min(#tags, limit + 1) do
		local overflow = index > limit
		local tag = tags[index]
		local profile = overflow and OVERFLOW_PROFILE or tag.chipProfile or EMPTY_TABLE
		local label = overflow and ("+" .. (#tags - limit)) or owner:GetChipLabel(tag) or ""
		local hasIcon = profile.iconValue or profile.icon or profile.texture or profile.atlas
		if label ~= "" or hasIcon then
			local chipWidth = math.min(width, GetDesiredChipWidth(label, hasIcon and hasIcon ~= "", overflow, metrics) * scale)
			if onLine >= perLine or x > 0 and x + chipWidth > width then
				if not wrap then break end
				-- The row height can be measured before there is a cell to align.
				if cell then
					AlignTagLine(cell, count - onLine + 1, count, width - x + metrics.chipGap, offset, top + y, scale, alignment)
				end
				x, y, onLine = 0, y + lineHeight + metrics.chipGap, 0
			end
			count, onLine = count + 1, onLine + 1
			if cell then
				cell.tagChips = cell.tagChips or {}
				local chip = cell.tagChips[count] or CreateChip(cell)
				cell.tagChips[count] = chip
				chip:SetScale(scale)
				-- The table can override label color without changing the saved tag or its other surfaces.
				UpdateChipVisual(chip, profile, label, true, overflow, chipWidth / scale,
					chip.tableTextColorOverride and color == nil, metrics)
				chip.tableTextColorOverride = color ~= nil
				if color then chip.label:SetTextColor(color.r or color[1], color.g or color[2],
					color.b or color[3], color.a or color[4] or 1) end
				chip:ClearAllPoints()
				chip:SetPoint("TOPLEFT", cell, "TOPLEFT", (offset + x) / scale, -(top + y) / scale)
				chip.tableTagAdvance = chipWidth + metrics.chipGap
			end
			x = x + chipWidth + metrics.chipGap
		end
	end
	if cell then
		AlignTagLine(cell, count - onLine + 1, count, width - x + metrics.chipGap, offset, top + y, scale, alignment)
		for index = count + 1, #(cell.tagChips or EMPTY_TABLE) do cell.tagChips[index]:Hide() end
	end
	return count > 0 and y + lineHeight or 0
end

local function GetTableChipMetrics(owner, settings, style)
	local base = ResolveChipMetrics(owner, nil, settings)
	if not style or not (style.font or style.size or style.flags) then return base end
	if style.base ~= base then
		local metrics = {}
		for key, value in pairs(base) do metrics[key] = value end
		local manager = BFL.FontManager
		if style.font and manager then metrics.fontPath = manager:ResolveFontPath(style.font, base.fontPath) end
		if style.flags then
			metrics.fontFlags = manager and manager:GetFontFlags(style.flags) or style.flags
		end
		if style.size then
			metrics.fontSize = style.size
			metrics.height = math.max(metrics.iconSize + 3, style.size + 4)
			metrics.minimumWidth = math.max(26, metrics.height)
			metrics.overflowWidth = math.max(30, metrics.height)
		end
		metrics.tableFontKey = table.concat({ tostring(metrics.fontPath), metrics.fontSize, metrics.fontFlags }, "\001")
		metrics.tableLabelWidths = {}
		style.base, style.metrics = base, metrics
	end
	return style.metrics
end

function TagChips:GetTableChipGeometry(style)
	local metrics = GetTableChipMetrics(GetFriendTags(), nil, style)
	local signature = metrics.tableFontKey
		or table.concat({ tostring(metrics.fontPath), metrics.fontSize, metrics.fontFlags }, "\001")
	return style and style.size and metrics.height or 16, signature
end

function TagChips:LayoutCellTags(tags, width, wrap, cell, offset, top, settings, alignment, style, offlineColor)
	if not tags or #tags == 0 or width <= 0 then
		if cell then for _, chip in ipairs(cell.tagChips or EMPTY_TABLE) do chip:Hide() end end
		return 0
	end
	local owner = GetFriendTags()
	local metrics = GetTableChipMetrics(owner, settings, style)
	local scale = style and style.size and 1 or math.min(1, 16 / metrics.height)
	local limit = ClampNumber(GetMetricSetting(settings, "maxRowChips", GetRowSetting(nil, owner, "maxRowChips", 3)), 1, MAX_ROW_CHIPS, 3)
	local perLine = wrap and ClampNumber(GetMetricSetting(settings, "chipsPerLine", GetRowSetting(nil, owner, "chipsPerLine", DEFAULT_CHIPS_PER_LINE)), 1, MAX_ROW_CHIPS, DEFAULT_CHIPS_PER_LINE)
		or MAX_ROW_CHIPS + 1
	return LayoutTags(owner, tags, width, wrap, cell, offset, top, metrics, scale, limit, perLine, alignment,
		style and (offlineColor or style.color))
end

function TagChips:CanEmbedTooltipChips(tooltip)
	return GameTooltip_InsertFrame and tooltip.GetLeftLine and tooltip.GetCustomLineSpacing and tooltip.GetMinimumWidth
end

function TagChips:AddFriendTooltipChips(tooltip, tags, width)
	local owner = GetFriendTags()
	local metrics = ResolveChipMetrics(owner)
	local limit = math.floor(ClampNumber(owner:GetSetting("maxTooltipChips", 8), 1, MAX_ROW_CHIPS, 8))
	local perLine = ClampNumber(owner:GetSetting("chipsPerLine", DEFAULT_CHIPS_PER_LINE), 1, MAX_ROW_CHIPS, DEFAULT_CHIPS_PER_LINE)
	-- Leave room for notes, account details and history even with tall chips.
	local screenHeight = UIParent and UIParent:GetHeight() or 0
	local maxHeight = screenHeight > 0 and screenHeight / 3 or math.huge
	while limit > 1 and LayoutTags(owner, tags, width, true, nil, 0, 0, metrics, 1, limit, perLine) > maxHeight do
		limit = limit - 1
	end
	local holder = tooltip.bflFriendTagContainer
	if not holder then
		holder = CreateFrame("Frame", nil, tooltip)
		holder:EnableMouse(false)
		tooltip.bflFriendTagContainer = holder
	end
	local height = LayoutTags(owner, tags, width, true, holder, 0, 0, metrics, 1, limit, perLine)
	if height > 0 then
		holder:SetSize(width, height)
		GameTooltip_InsertFrame(tooltip, holder, 2)
	end
end

return TagChips
