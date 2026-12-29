-- Friends list display, formatting, behavior and window settings.
local _, BFL = ...
local L = BFL.L or BFL_L
local Components = BFL.SettingsComponents
local Settings = BFL:GetModule("Settings")
local internals = Settings.internals
local BeginControlBuild = internals.BeginControlBuild
local CenterNumericInput = internals.CenterNumericInput
local DisableLegacyDropdown = internals.DisableLegacyDropdown
local FinishControlBuild = internals.FinishControlBuild
local GetAccentColor = internals.GetAccentColor
local GetDB = internals.GetDB
local GetGroups = internals.GetGroups
local HideComponentList = internals.HideComponentList
local IsLegacyReviewActive = internals.IsLegacyReviewActive
local RegisterLegacySection = internals.RegisterLegacySection
local UsesThemeIconAccent = internals.UsesThemeIconAccent

local function AppendLegacyCheckboxPair(frames, tab, left, right)
	if IsLegacyReviewActive() then
		local leftRow = Components:CreateCheckbox(tab, left)
		local rightRow = Components:CreateCheckbox(tab, right)
		table.insert(frames, leftRow)
		table.insert(frames, rightRow)
		return leftRow, rightRow
	else
		table.insert(frames, Components:CreateDoubleCheckbox(tab, left, right))
	end
end

local function AppendLegacyCheckboxDropdown(frames, tab, check, dropdown)
	if not IsLegacyReviewActive() or not dropdown then
		local row = Components:CreateCheckboxDropdown(tab, check, dropdown)
		table.insert(frames, row)
		return row
	end

	local row = Components:CreateCheckbox(tab, check)
	table.insert(frames, row)
	local selectRow = Components:CreateDropdown(tab, dropdown.label, dropdown.entries, dropdown.isSelectedCallback, dropdown.onSelectionCallback)
	selectRow:SetTooltip(dropdown.tooltipTitle, dropdown.tooltipDesc)
	if not check.initialValue then
		DisableLegacyDropdown(selectRow)
		selectRow:SetTooltip(dropdown.tooltipTitle, dropdown.tooltipDesc .. "\n" .. check.label)
	end
	table.insert(frames, selectRow)
	return row, selectRow
end

local FAVORITE_ICON_TEXTURE = "Interface\\AddOns\\BetterFriendlist\\Icons\\star"

local function GetFavoriteIconMarkup(style, size)
	size = tonumber(size) or 17
	local themed = UsesThemeIconAccent()
	local FriendsList = BFL:GetModule("FriendsList")
	local atlas = FriendsList and FriendsList:GetFavoriteIconAtlas(style)
	if not themed then
		if atlas and BFL.GetAtlasOrTextureMarkup then
			return BFL.GetAtlasOrTextureMarkup(atlas, FAVORITE_ICON_TEXTURE, size, size)
		end
		return string.format("|T%s:%d:%d|t", FAVORITE_ICON_TEXTURE, size, size)
	end
	if not atlas and BFL.FormatIcon then
		-- The EUI-aware formatter swaps BFL's baked-gold star for a neutral mask
		-- before tinting, keeping the result at the exact theme accent.
		return BFL.FormatIcon(FAVORITE_ICON_TEXTURE, size)
	end

	local r, g, b = GetAccentColor(1, 0.82, 0)
	local function ToMarkupByte(value)
		return math.floor(math.max(0, math.min(1, tonumber(value) or 1)) * 255 + 0.5)
	end
	r, g, b = ToMarkupByte(r), ToMarkupByte(g), ToMarkupByte(b)
	if
		atlas
		and BFL.HasAtlas
		and BFL.HasAtlas(atlas)
		and BFL.GetAtlasMarkup
	then
		-- Atlas markup accepts RGB bytes after its offsets. Supplying them replaces
		-- the atlas' native gold with the active Dark/Custom accent.
		return BFL.GetAtlasMarkup(atlas, size, size, 0, 0, r, g, b)
	end
	-- The bundled star is 32x32. Full texture bounds are required before the RGB
	-- byte fields can be supplied in inline texture markup.
	return string.format(
		"|T%s:%d:%d:0:0:32:32:0:32:0:32:%d:%d:%d|t",
		FAVORITE_ICON_TEXTURE,
		size,
		size,
		r,
		g,
		b
	)
end

local function ShouldShowLegacyElvUISkinSetting()
	if BFL.ShouldShowLegacyElvUISkinSetting then
		return BFL:ShouldShowLegacyElvUISkinSetting()
	end
	if not (BFL.IsElvUIAvailable and BFL:IsElvUIAvailable()) then
		return false
	end
	if BFL.ShouldUseLegacyElvUISkinSetting then
		return BFL:ShouldUseLegacyElvUISkinSetting()
	end
	return false
end

local function IsLegacyElvUISkinSelected(DB)
	if not DB then
		return false
	end
	return DB:Get("theme", "blizzard") == "elvui" or DB:Get("enableElvUISkin", false) == true
end

function Settings:GetFormatFieldDescription(isInfo)
	local description = (isInfo and L.SETTINGS_INFO_FORMAT_DESC or L.SETTINGS_NAME_FORMAT_DESC)
		.. "\n" .. L.SETTINGS_FORMAT_GAME_TOKENS
	if isInfo then
		description = description .. "\n" .. L.SETTINGS_FORMAT_STATUSONLINE_TOKEN .. "\n" .. L.SETTINGS_FORMAT_MULTI_ACCOUNT_TOKENS
	end
	if BFL.IsForever then description = description .. "\n" .. L.SETTINGS_FORMAT_RULESET_TOKENS end
	return description
end

local function AppendFormatFields(fields, description)
	local seen = {}
	for line in description:gmatch("[^\n]+") do
		local plain = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		local _, last, token = plain:find("(%%[a-z]+%%)")
		if token and not seen[token] then
			seen[token] = true
			fields[#fields + 1] = { token = token, description = plain:sub(last + 1):gsub("^%s*%-%s*", "") }
		end
	end
	return fields
end

function Settings:GetFormatFields(isInfo)
	if isInfo == "toast" then
		if BFL.IsMainline and self.editingQuickJoinLines then
			return {
				{ token = "%default%", description = L.TABLE_COLUMN_FONT_DEFAULT },
				{ token = "%name%", description = L.BROKER_COLUMN_NAME },
				{ token = "%activity%", description = L.LFG_ACTIVITY },
				{ token = "%queue%", description = L.NOTIF_QUEUE },
				{ token = "%roles%", description = L.NOTIF_ROLES },
				{ token = "%status%", description = L.TAB_QUICK_JOIN },
			}
		end
		local fields = {
			{ token = "%default%", description = L.TABLE_COLUMN_FONT_DEFAULT },
			{ token = "%name%", description = L.BROKER_COLUMN_NAME },
			{ token = "%status%", description = L.BROKER_COLUMN_STATUS },
			{ token = "%character%", description = L.FILTER_BUILDER_FIELD_CHARACTER },
		}
		AppendFormatFields(fields, L.SETTINGS_FORMAT_GAME_TOKENS)
		fields[#fields + 1] = { token = "%summary%", description = L.NOTIF_SUMMARY }
		fields[#fields + 1] = { token = "%detail%", description = L.NOTIF_DETAIL }
		return fields
	end
	return AppendFormatFields({}, self:GetFormatFieldDescription(isInfo))
end

local function SetCustomFormatVisibility(rows, visible, refresh)
	if rows[1].BFL_LegacyAvailable == visible then return end
	for _, row in ipairs(rows) do
		row.BFL_LegacyAvailable = visible
		row:SetShown(visible)
	end
	if refresh then Settings:NotifyLegacyReviewTabBuilt(rows[1]:GetParent()) end
end

local function AddFormatColorControls(settings, tab, frames, db, input, isInfo, swatches)
	local entries = { labels = {}, values = {} }
	for _, field in ipairs(settings:GetFormatFields(isInfo)) do
		entries.labels[#entries.labels + 1] = field.token
		entries.values[#entries.values + 1] = field.token:sub(2, -2)
	end
	local selected = "name"
	local picker
	local function GetColor(token)
		return db:Get("friendFormatColors", {})[token]
	end
	local function SetColor(token, color)
		local updated = {}
		for key, value in pairs(db:Get("friendFormatColors", {})) do updated[key] = value end
		updated[token] = color
		db:Set("friendFormatColors", updated)
		for _, refresh in ipairs(swatches) do refresh() end
		BFL:ForceRefreshFriendsList()
		local review = BFL:GetModule("LegacySettingsReview")
		if review and review.active then review:QueueSample() end
	end
	local function RefreshSwatch()
		local color = GetColor(selected)
		picker:SetColor(color and color.r, color and color.g, color and color.b)
	end
	local field = Components:CreateDropdown(tab, L.SETTINGS_FORMAT_COLOR_FIELD, entries, function(token)
		return selected == token
	end, function(token)
		selected = token
		RefreshSwatch()
	end)
	field.BFL_SettingHelpKey = "SETTINGS_FORMAT_COLOR_FIELD"
	field.BFL_FriendRowSection = isInfo and "info" or "names"
	frames[#frames + 1] = field
	picker = Components:CreateColorPicker(tab, L.SETTINGS_FORMAT_FIELD_COLOR, GetColor(selected), nil, {
		opaque = true,
		tooltipTitle = L.SETTINGS_FORMAT_FIELD_COLOR,
		tooltipDesc = L.SETTINGS_FORMAT_FIELD_COLOR_DESC,
		automaticText = L.SETTINGS_FORMAT_FIELD_COLOR_AUTOMATIC,
		actionText = L.MENU_CHANGE_COLOR,
		resetText = L.FRIEND_TAGS_EDITOR_RESET,
		resetTooltip = L.SETTINGS_FORMAT_FIELD_COLOR_RESET,
		resetCallback = function()
			if GetColor(selected) then SetColor(selected, nil) end
		end,
		captureCallbacks = function(r, g, b)
			local token, previous = selected, GetColor(selected)
			local changed = false
			return function(newR, newG, newB)
				-- OK also reports the current color when the player made no changes.
				if newR == r and newG == g and newB == b then return end
				r, g, b = newR, newG, newB
				changed = true
				SetColor(token, { r = r, g = g, b = b })
			end, function()
				if changed then SetColor(token, previous) end
			end
		end,
	})
	picker.BFL_SettingHelpKey = "SETTINGS_FORMAT_FIELD_COLOR"
	picker.BFL_FriendRowSection = isInfo and "info" or "names"
	frames[#frames + 1] = picker
	swatches[#swatches + 1] = RefreshSwatch
	return { input, field, picker }
end

local function AppendDisplayOptions(self, tab, allFrames, DB, tableMode)
	-- Keep the Retail 12.1 / Legacy UI choice as the first General setting.
	if BFL.IsRetail then
		local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
		table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_FRIENDS_UI_STYLE_HEADER or "Friendlist UI", "SETTINGS_FRIENDS_UI_STYLE_HEADER"))
		local styleDropdown = Components:CreateDropdown(
			tab,
			L.SETTINGS_FRIENDS_UI_STYLE or "Interface Style",
			{
				labels = {
					L.SETTINGS_FRIENDS_UI_STYLE_MODERN or "Modern",
					L.TABLE_STYLE,
					L.SETTINGS_FRIENDS_UI_STYLE_LEGACY or "Legacy",
				},
				values = { "modern", "table", "legacy" },
				isOptionEnabled = function(value)
					if value == "table" then return FriendsUI and FriendsUI:IsTableStyleSelectable() end
			return value ~= "modern" or (FriendsUI and FriendsUI:IsModernStyleSelectable())
				end,
				getOptionTooltip = function(value)
					if value == "modern" and FriendsUI then
						return FriendsUI:GetModernUnavailableReason()
					end
				end,
			},
			function(value)
				return FriendsUI and FriendsUI:GetEffectiveStyle() == value
			end,
			function(value)
				if FriendsUI then
					FriendsUI:SetStyle(value)
					self:RefreshCategories()
					self:RefreshGeneralTab()
				end
			end
		)
		styleDropdown:SetTooltip(
			L.SETTINGS_FRIENDS_UI_STYLE or "Interface Style",
			L.SETTINGS_FRIENDS_UI_STYLE_DESC or "Choose the Modern layout or the previous BetterFriendlist layout."
		)
		table.insert(allFrames, styleDropdown)
		if FriendsUI and FriendsUI:IsTableStyleSelectable() then
			local styleSwitch = Components:CreateCheckbox(tab, L.TABLE_SHOW_STYLE_SWITCH,
				DB:Get("showInterfaceStyleSwitch", false), function(value)
					DB:Set("showInterfaceStyleSwitch", value == true)
					FriendsUI:RefreshModernConfigurationLayout("style-switch-setting")
				end)
			styleSwitch:SetTooltip(L.TABLE_SHOW_STYLE_SWITCH, L.TABLE_SHOW_STYLE_SWITCH_DESC)
			table.insert(allFrames, styleSwitch)
		end
		if BFL.IsMainline then
			local smoothScroll = Components:CreateCheckbox(tab, L.SETTINGS_SMOOTH_SCROLLING,
				DB:Get("enableSmoothScrolling", false), function(value) self:OnSmoothScrollingChanged(value) end)
			smoothScroll:SetTooltip(L.SETTINGS_SMOOTH_SCROLLING, L.SETTINGS_SMOOTH_SCROLLING_DESC)
			table.insert(allFrames, smoothScroll)
		end
		table.insert(allFrames, Components:CreateSpacer(tab))
	end

	-- Header: Display Options
	local displayHeader = Components:CreateHeader(tab, L.SETTINGS_DISPLAY_OPTIONS or "Display Options", "SETTINGS_DISPLAY_OPTIONS")
	table.insert(allFrames, displayHeader)

	-- Row 1: Class Colors & Faction Icons
	local row1 = Components:CreateDoubleCheckbox(tab, { -- Left
		label = L.SETTINGS_COLOR_CLASS_NAMES,
		initialValue = DB:Get("colorClassNames", true),
		callback = function(val)
			self:OnColorClassNamesChanged(val)
		end,
		tooltipTitle = L.SETTINGS_COLOR_CLASS_NAMES,
		tooltipDesc = L.SETTINGS_COLOR_CLASS_NAMES_DESC
			or "Colors character names using their class color for easier identification",
	}, { -- Right
		label = L.SETTINGS_SHOW_FACTION_ICONS,
		initialValue = DB:Get("showFactionIcons", false),
		callback = function(val)
			self:OnShowFactionIconsChanged(val)
		end,
		tooltipTitle = L.SETTINGS_SHOW_FACTION_ICONS,
		tooltipDesc = L.SETTINGS_SHOW_FACTION_ICONS_DESC or "Display Alliance/Horde icons next to character names",
	})
	row1.BFL_FriendRowSection = "identity"
	table.insert(allFrames, row1)

	-- Row 2: Faction BG & Gray Other Faction
	local row2 = Components:CreateDoubleCheckbox(tab, { -- Left
		label = L.SETTINGS_SHOW_FACTION_BG,
		initialValue = DB:Get("showFactionBg", false),
		callback = function(val)
			DB:Set("showFactionBg", val)
			BFL:ForceRefreshFriendsList()
		end,
		tooltipTitle = L.SETTINGS_SHOW_FACTION_BG,
		tooltipDesc = L.SETTINGS_SHOW_FACTION_BG_DESC or "Show faction color as background for friend buttons.",
	}, { -- Right
		label = L.SETTINGS_GRAY_OTHER_FACTION,
		initialValue = DB:Get("grayOtherFaction", false),
		callback = function(val)
			self:OnGrayOtherFactionChanged(val)
		end,
		tooltipTitle = L.SETTINGS_GRAY_OTHER_FACTION,
		tooltipDesc = L.SETTINGS_GRAY_OTHER_FACTION_DESC or "Make friends from the opposite faction appear grayed out",
	})
	row2.BFL_FriendRowSection = "identity"
	table.insert(allFrames, row2)

	local selfRow = Components:CreateCheckbox(tab, {
		label = L.SETTINGS_SHOW_SELF,
		initialValue = DB:Get("showSelfInFriendsList", false),
		callback = function(checked)
			DB:Set("showSelfInFriendsList", checked)
			local friends = BFL:GetModule("FriendsList")
			if friends then friends:RenderDisplay() end
		end,
		tooltipTitle = L.SETTINGS_SHOW_SELF,
		tooltipDesc = L.SETTINGS_SHOW_SELF_DESC,
	})
	selfRow.BFL_FriendRowSection = "identity"
	table.insert(allFrames, selfRow)

	if BFL.IsForever then
		local rulesetRow = Components:CreateCheckbox(tab, {
			label = L.SETTINGS_GRAY_OTHER_RULESETS,
			initialValue = DB:Get("grayOtherRuleset", false),
			callback = function(checked)
				DB:Set("grayOtherRuleset", checked)
				BFL:ForceRefreshFriendsList()
				local broker = BFL:GetModule("Broker")
				if broker then broker:ScheduleObservedTooltipRefresh() end
			end,
			tooltipTitle = L.SETTINGS_GRAY_OTHER_RULESETS,
			tooltipDesc = L.SETTINGS_GRAY_OTHER_RULESETS_DESC,
		})
		rulesetRow.BFL_FriendRowSection = "identity"
		table.insert(allFrames, rulesetRow)

		local titleNameRow = Components:CreateCheckbox(tab, {
			label = L.SETTINGS_SHOW_TITLE_FRIEND_ACCOUNT_NAME,
			initialValue = DB:Get("showTitleFriendAccountName", false),
			callback = function(checked)
				DB:Set("showTitleFriendAccountName", checked)
				BFL:ForceRefreshFriendsList()
				local broker = BFL:GetModule("Broker")
				if broker then broker:ScheduleObservedTooltipRefresh() end
			end,
			tooltipTitle = L.SETTINGS_SHOW_TITLE_FRIEND_ACCOUNT_NAME,
			tooltipDesc = L.SETTINGS_SHOW_TITLE_FRIEND_ACCOUNT_NAME_DESC,
		})
		titleNameRow.BFL_FriendRowSection = "identity"
		table.insert(allFrames, titleNameRow)
	end

	-- Row 2b: Multi-Account Badge
	local row2b = Components:CreateCheckbox(tab, {
		label = L.SETTINGS_SHOW_MULTI_ACCOUNT_BADGE,
		initialValue = DB:Get("showMultiAccountBadge", true),
		callback = function(val)
			DB:Set("showMultiAccountBadge", val)
			BFL:ForceRefreshFriendsList()
		end,
		tooltipTitle = L.SETTINGS_SHOW_MULTI_ACCOUNT_BADGE,
		tooltipDesc = L.SETTINGS_SHOW_MULTI_ACCOUNT_BADGE_DESC
			or "Display a badge on friends with multiple game accounts online.",
	})
	row2b.BFL_FriendRowSection = "status"
	table.insert(allFrames, row2b)

	-- Row 2c: Show Multi-Account Info
	local row2c = Components:CreateCheckbox(tab, {
		label = L.SETTINGS_SHOW_MULTI_ACCOUNT_INFO or "Show Multi-Account Info",
		disabled = tableMode,
		initialValue = DB:Get("showMultiAccountInfo", true),
		callback = function(val)
			DB:Set("showMultiAccountInfo", val)
			BFL:ForceRefreshFriendsList()
		end,
		tooltipTitle = L.SETTINGS_SHOW_MULTI_ACCOUNT_INFO or "Show Multi-Account Info",
		tooltipDesc = L.SETTINGS_SHOW_MULTI_ACCOUNT_INFO_DESC
			or "Add a dedicated line listing other online characters when a friend is logged into multiple accounts.",
	})
	row2c.BFL_FriendRowSection = "status"
	table.insert(allFrames, row2c)

	-- Row 3: Realm Name & Hide Max Level
	local realmRow, maxLevelRow = AppendLegacyCheckboxPair(allFrames, tab, { -- Left
		label = BFL.IsForever and L.SETTINGS_SHOW_RULESET_NAME or L.SETTINGS_SHOW_REALM_NAME,
		initialValue = DB:Get("showRealmName", false),
		callback = function(val)
			self:OnShowRealmNameChanged(val)
		end,
		tooltipTitle = BFL.IsForever and L.SETTINGS_SHOW_RULESET_NAME or L.SETTINGS_SHOW_REALM_NAME,
		tooltipDesc = BFL.IsForever and L.SETTINGS_SHOW_RULESET_NAME_DESC or L.SETTINGS_SHOW_REALM_NAME_DESC,
	}, { -- Right
		label = L.SETTINGS_HIDE_MAX_LEVEL,
		initialValue = DB:Get("hideMaxLevel", false),
		callback = function(val)
			self:OnHideMaxLevelChanged(val)
		end,
		tooltipTitle = L.SETTINGS_HIDE_MAX_LEVEL,
		tooltipDesc = L.SETTINGS_HIDE_MAX_LEVEL_DESC or "Don't display level number for characters at max level",
	})
	if realmRow then
		realmRow.BFL_FriendRowSection = "identity"
		maxLevelRow.BFL_FriendRowSection = "details"
	end

	-- Row 4: Mobile Settings
	local mobileAFK, mobileOffline = AppendLegacyCheckboxPair(allFrames, tab, { -- Left
		label = L.SETTINGS_SHOW_MOBILE_AS_AFK,
		initialValue = DB:Get("showMobileAsAFK", false),
		callback = function(val)
			self:OnShowMobileAsAFKChanged(val)
		end,
		tooltipTitle = L.SETTINGS_SHOW_MOBILE_AS_AFK,
		tooltipDesc = L.SETTINGS_SHOW_MOBILE_AS_AFK_DESC or "Display AFK status icon for friends on mobile (BSAp only)",
	}, { -- Right
		label = L.SETTINGS_TREAT_MOBILE_OFFLINE or "Treat Mobile users as Offline",
		initialValue = DB:Get("treatMobileAsOffline", false),
		callback = function(val)
			self:OnTreatMobileAsOfflineChanged(val)
		end,
		tooltipTitle = L.SETTINGS_TREAT_MOBILE_OFFLINE or "Treat Mobile as Offline",
		tooltipDesc = L.SETTINGS_TREAT_MOBILE_OFFLINE_DESC
			or "Display friends using the Mobile App in the Offline group",
	})

	if mobileAFK then
		mobileAFK.BFL_FriendRowSection = "status"
		mobileOffline.BFL_FriendRowSection = "status"
	end

	-- Row 5: Shared row visuals used by both the Modern and Legacy friend lists
	local gameIcon, difficultyColor = AppendLegacyCheckboxPair(allFrames, tab, {
		label = L.SETTINGS_SHOW_GAME_ICON or "Show Game Icon",
		initialValue = DB:Get("showGameIcon", true),
		callback = function(val)
			DB:Set("showGameIcon", val)
			BFL:ForceRefreshFriendsList()
		end,
		tooltipTitle = L.SETTINGS_SHOW_GAME_ICON or "Show Game Icon",
		tooltipDesc = L.SETTINGS_SHOW_GAME_ICON_DESC or "Display game icons next to Battle.net friends.",
	}, {
		label = L.SETTINGS_COLOR_LEVEL_BY_DIFFICULTY or "Color Levels by Difficulty",
		initialValue = DB:Get("colorLevelByDifficulty", true),
		callback = function(val)
			DB:Set("colorLevelByDifficulty", val)
			BFL:ForceRefreshFriendsList()
		end,
		tooltipTitle = L.SETTINGS_COLOR_LEVEL_BY_DIFFICULTY or "Color Levels by Difficulty",
		tooltipDesc = L.SETTINGS_COLOR_LEVEL_BY_DIFFICULTY_DESC
			or "Color level text by difficulty relative to your character.",
	})

	if gameIcon then
		gameIcon.BFL_FriendRowSection = "status"
		difficultyColor.BFL_FriendRowSection = "details"
	end
	local packs = BFL:GetModule("ClassIconPacks")
	if packs and packs:HasChoices() then
		local labels, values = packs:GetChoices()
		local entries = { labels = {}, values = values }
		for index, id in ipairs(values) do entries.labels[index] = labels[id] end
		local iconStyle = Components:CreateDropdown(tab, L.TABLE_CLASS_ICON_STYLE, entries,
			function(style) return packs:GetSelection() == style end,
			function(style)
				packs:SetSelection(style)
				local tableSettings = BFL:GetModule("TableSettings")
				if tableSettings then tableSettings:RequestRefresh() end
			end, 230)
		iconStyle:SetTooltip(L.TABLE_CLASS_ICON_STYLE, L.TABLE_CLASS_ICON_STYLE_DESC)
		iconStyle.BFL_FriendRowSection = "identity"
		iconStyle.BFL_SettingHelpKey = "TABLE_CLASS_ICON_STYLE"
		table.insert(allFrames, iconStyle)
	end

	if BFL.CanUseModernFriendTooltip and BFL:CanUseModernFriendTooltip() then
		local legacyTooltip = Components:CreateCheckbox(tab, {
			label = L.SETTINGS_LEGACY_FRIEND_TOOLTIP,
			initialValue = DB:Get("useLegacyFriendTooltip", false),
			callback = function(enabled)
				DB:Set("useLegacyFriendTooltip", enabled)
				if BetterFriendsList_Button_OnLeave then BetterFriendsList_Button_OnLeave() end
			end,
			tooltipTitle = L.SETTINGS_LEGACY_FRIEND_TOOLTIP,
			tooltipDesc = L.SETTINGS_LEGACY_FRIEND_TOOLTIP_DESC,
		})
		legacyTooltip.BFL_FriendRowSection = "status"
		table.insert(allFrames, legacyTooltip)
	end

	local friendLocalTime = Components:CreateCheckbox(tab, {
		label = L.SETTINGS_SHOW_FRIEND_LOCAL_TIME,
		initialValue = DB:Get("showFriendLocalTime", false),
		callback = function(enabled)
			BFL:GetModule("FriendLocalTime"):SetEnabled(enabled)
		end,
		tooltipTitle = L.SETTINGS_SHOW_FRIEND_LOCAL_TIME,
		tooltipDesc = L.SETTINGS_SHOW_FRIEND_LOCAL_TIME_DESC,
	})
	friendLocalTime.BFL_FriendRowSection = "status"
	table.insert(allFrames, friendLocalTime)

	-- Row 6: Welcome Message & Hide Empty
	local welcome = {
		label = L.SETTINGS_SHOW_WELCOME_MESSAGE,
		initialValue = DB:Get("showWelcomeMessage", true),
		callback = function(val)
			DB:Set("showWelcomeMessage", val)
		end,
		tooltipTitle = L.SETTINGS_SHOW_WELCOME_MESSAGE,
		tooltipDesc = L.SETTINGS_SHOW_WELCOME_MESSAGE_DESC
			or "Shows the 'BetterFriendlist loaded...' message in chat when you log in or reload.",
	}
	local hideEmpty = {
		label = L.SETTINGS_HIDE_EMPTY_GROUPS,
		initialValue = DB:Get("hideEmptyGroups", false),
		callback = function(val)
			self:OnHideEmptyGroupsChanged(val)
		end,
		tooltipTitle = L.SETTINGS_HIDE_EMPTY_GROUPS,
		tooltipDesc = L.SETTINGS_HIDE_EMPTY_GROUPS_DESC or "Automatically hides groups that have no online members",
	}
	local row6
	if IsLegacyReviewActive() then
		row6 = Components:CreateCheckbox(tab, hideEmpty)
		row6.BFL_LegacyRoute = "automatic"
	else
		row6 = Components:CreateDoubleCheckbox(tab, welcome, hideEmpty)
	end
	table.insert(allFrames, row6)
	RegisterLegacySection(self, "hideEmptyGroups", row6)

	-- Row 7: Favorite Icon + Favorite Icon Dropdown (conditional)
	local favoriteIconEnabled = DB:Get("enableFavoriteIcon", true)
	local hasBlizzardFavoriteIcon = BFL.HasAtlas and BFL.HasAtlas("friendslist-favorite")
	local hasModernFavoriteIcon = BFL.HasAtlas and BFL.HasAtlas("friends-icon-favorites")
	local blizzardIconTag = GetFavoriteIconMarkup("blizzard", 20)

	local favoriteEntries = {
		labels = {
			GetFavoriteIconMarkup("bfl", 17) .. " " .. (L.SETTINGS_FAVORITE_ICON_OPTION_BFL or "BetterFriendlist Icon"),
			blizzardIconTag .. " " .. (L.SETTINGS_FAVORITE_ICON_OPTION_BLIZZARD or "Blizzard Icon"),
			GetFavoriteIconMarkup("modern", 17) .. " " .. L.SETTINGS_FRIENDS_UI_STYLE_MODERN,
		},
		values = { "bfl", "blizzard", "modern" },
	}

	local favoriteDropdownData = nil
	if (hasBlizzardFavoriteIcon or hasModernFavoriteIcon) and (favoriteIconEnabled or IsLegacyReviewActive()) then
		favoriteDropdownData = {
			label = L.SETTINGS_FAVORITE_ICON_STYLE or "Favorite Icon",
			entries = favoriteEntries,
			isSelectedCallback = function(value)
				return DB:Get("favoriteIconStyle", "bfl") == value
			end,
			onSelectionCallback = function(value)
				DB:Set("favoriteIconStyle", value)
				BFL:ForceRefreshFriendsList()
			end,
			tooltipTitle = L.SETTINGS_FAVORITE_ICON_STYLE or "Favorite Icon",
			tooltipDesc = L.SETTINGS_FAVORITE_ICON_STYLE_DESC or "Choose which icon is used for favorites.",
		}
	end

	local row7, favoriteStyle = AppendLegacyCheckboxDropdown(allFrames, tab, {
		label = L.SETTINGS_ENABLE_FAVORITE_ICON,
		initialValue = favoriteIconEnabled,
		callback = function(val)
			DB:Set("enableFavoriteIcon", val)
			BFL:ForceRefreshFriendsList()
			self:RefreshGeneralTab()
		end,
		tooltipTitle = L.SETTINGS_ENABLE_FAVORITE_ICON,
		tooltipDesc = L.SETTINGS_ENABLE_FAVORITE_ICON_DESC or "Display a star icon on the friend button for favorites.",
	}, favoriteDropdownData)
	row7.BFL_FriendRowSection = "favorites"
	if favoriteStyle then
		favoriteStyle.BFL_FriendRowSection = "favorites"
	end
	RegisterLegacySection(self, "enableFavoriteIcon", row7)

	if ShouldShowLegacyElvUISkinSetting() then
		local elvUISkinToggle = Components:CreateCheckbox(tab, {
			label = L.SETTINGS_ENABLE_ELVUI_SKIN,
			initialValue = IsLegacyElvUISkinSelected(DB),
			callback = function(val)
				self:OnLegacyElvUISkinChanged(val)
			end,
			tooltipTitle = L.SETTINGS_ENABLE_ELVUI_SKIN,
			tooltipDesc = L.SETTINGS_ENABLE_ELVUI_SKIN_DESC
				or "Enables the ElvUI skin for BetterFriendlist. Requires ElvUI to be installed and enabled.",
		})
		elvUISkinToggle.BFL_LegacyRoute = "layout"
		table.insert(allFrames, elvUISkinToggle)
	end

	-- Spacer before next section
	table.insert(allFrames, Components:CreateSpacer(tab))
end

local function AppendFriendFormatting(self, tab, allFrames, DB, tableMode)
	local nameFormatHeader = Components:CreateHeader(tab, L.SETTINGS_NAME_FORMAT_HEADER or "Name Formatting", "SETTINGS_NAME_FORMAT_HEADER")
	table.insert(allFrames, nameFormatHeader)

	-- FriendListColors warning (if active)
	local friendListColorsActive = _G.FriendListColorsAPI ~= nil
	if friendListColorsActive then
		local flcWarning = Components:CreateLabel(
			tab,
			"|cffFF3333"
				.. (L.SETTINGS_NAME_FORMAT_DISABLED_FRIENDLISTCOLORS or "Name formatting is disabled because 'FriendListColors' is managing name colors/formats.")
				.. "|r",
			true
		)
		table.insert(allFrames, flcWarning)
	end

	-- Name Format Preset Dropdown
	local namePresetEntries = {
		labels = {
			L.NAME_PRESET_DEFAULT or "Name (Character)",
			L.NAME_PRESET_BATTLETAG or "BattleTag (Character)",
			L.NAME_PRESET_BATTLETAG_ONLY or "BattleTag Only",
			L.NAME_PRESET_NICKNAME or "Nickname (Character)",
			L.NAME_PRESET_CHARACTER or "Character Only",
			L.NAME_PRESET_NAME_ONLY or "Name Only",
			L.NAME_PRESET_CUSTOM or "Custom...",
		},
		values = {
			"default",
			"battletag",
			"battletag_only",
			"nickname",
			"character",
			"name_only",
			"custom",
		},
	}

	local nameCustomRows
	local formatColorSwatches = {}

	local namePresetDropdown = Components:CreateDropdown(
		tab,
		IsLegacyReviewActive() and L.SETTINGS_NAME_FORMAT_HEADER or L.SETTINGS_NAME_FORMAT_LABEL or "Preset:",
		namePresetEntries,
		function(val)
			return DB:Get("nameFormatPreset", "default") == val
		end,
		function(val)
			DB:Set("nameFormatPreset", val)
			BFL:ForceRefreshFriendsList()
			SetCustomFormatVisibility(nameCustomRows, val == "custom", true)
			self:RefreshCategories()
		end
	)
	namePresetDropdown.BFL_SettingHelpKey = "SETTINGS_NAME_FORMAT_HEADER"
	if friendListColorsActive and namePresetDropdown then
		-- Disable dropdown when FriendListColors is active
		if namePresetDropdown.Label then
			namePresetDropdown.Label:SetTextColor(0.5, 0.5, 0.5)
		end
	end
	table.insert(allFrames, namePresetDropdown)

	-- Custom Name Format Input (shown only when preset == "custom")
	local nameCustomInput = Components:CreateInput(
		tab,
		IsLegacyReviewActive() and L.SETTINGS_NAME_FORMAT_TOOLTIP or L.SETTINGS_NAME_FORMAT_CUSTOM_LABEL or "Custom Format:",
		DB:Get("nameFormatCustom", "%name%"),
		function(text)
			if text and text ~= "" then
				DB:Set("nameFormatCustom", text)
				BFL:ForceRefreshFriendsList()
			end
		end,
		IsLegacyReviewActive() and 246 or 350
	)
	nameCustomInput.BFL_SettingHelpKey = "SETTINGS_NAME_FORMAT_TOOLTIP"
	if nameCustomInput.SetTooltip then
		nameCustomInput:SetTooltip(
			L.SETTINGS_NAME_FORMAT_TOOLTIP or "Custom Name Format",
			self:GetFormatFieldDescription(false)
		)
	end
	if friendListColorsActive then
		if nameCustomInput.Label then
			nameCustomInput.Label:SetTextColor(0.5, 0.5, 0.5)
		end
		if nameCustomInput.Input then
			nameCustomInput.Input:Disable()
			nameCustomInput.Input:SetTextColor(0.5, 0.5, 0.5)
		end
	end
	table.insert(allFrames, nameCustomInput)
	nameCustomRows = AddFormatColorControls(self, tab, allFrames, DB, nameCustomInput, false, formatColorSwatches)
	SetCustomFormatVisibility(nameCustomRows, DB:Get("nameFormatPreset", "default") == "custom")

	-- Spacer before Info Formatting
	table.insert(allFrames, Components:CreateSpacer(tab))

	local infoFormatHeader = Components:CreateHeader(tab, L.SETTINGS_INFO_FORMAT_HEADER or "Friend Info Formatting", "SETTINGS_INFO_FORMAT_HEADER")
	RegisterLegacySection(self, "friendInfoFormatting", infoFormatHeader)
	table.insert(allFrames, infoFormatHeader)

	-- Info Format Preset Dropdown
	local infoPresetEntries = {
		labels = {
			BFL.IsForever and L.INFO_PRESET_DEFAULT_FOREVER or (L.INFO_PRESET_DEFAULT or "Default (Level, Zone)"),
			L.INFO_PRESET_ZONE or "Zone Only",
			L.INFO_PRESET_LEVEL or "Level Only",
			L.INFO_PRESET_CLASS_ZONE or "Class, Zone",
			L.INFO_PRESET_LEVEL_CLASS_ZONE or "Level Class, Zone",
			L.INFO_PRESET_GAME or "Game Name",
			L.INFO_PRESET_DISABLED or "Disabled (Hide Info)",
			L.INFO_PRESET_CUSTOM or "Custom...",
		},
		values = { "default", "zone", "level", "class_zone", "level_class_zone", "game", "disabled", "custom" },
	}

	local infoCustomRows

	local infoPresetDropdown = Components:CreateDropdown(
		tab,
		IsLegacyReviewActive() and L.SETTINGS_INFO_FORMAT_HEADER or L.SETTINGS_INFO_FORMAT_LABEL or "Preset:",
		infoPresetEntries,
		function(val)
			return DB:Get("infoFormatPreset", "default") == val
		end,
		function(val)
			DB:Set("infoFormatPreset", val)
			BFL:ForceRefreshFriendsList()
			SetCustomFormatVisibility(infoCustomRows, val == "custom", true)
			self:RefreshCategories()
		end
	)
	if tableMode then infoPresetDropdown.DropDown:SetEnabled(false) end
	table.insert(allFrames, infoPresetDropdown)

	-- Custom Info Format Input (shown only when preset == "custom")
	local infoCustomInput = Components:CreateInput(
		tab,
		IsLegacyReviewActive() and L.SETTINGS_INFO_FORMAT_TOOLTIP or L.SETTINGS_INFO_FORMAT_CUSTOM_LABEL or "Custom Format:",
		DB:Get("infoFormatCustom", "%level%, %zone%"),
		function(text)
			if text and text ~= "" then
				DB:Set("infoFormatCustom", text)
				BFL:ForceRefreshFriendsList()
			end
		end,
		IsLegacyReviewActive() and 246 or 350
	)
	infoCustomInput.BFL_SettingHelpKey = "SETTINGS_INFO_FORMAT_TOOLTIP"
	if infoCustomInput.SetTooltip then
		infoCustomInput:SetTooltip(
			L.SETTINGS_INFO_FORMAT_TOOLTIP or "Custom Info Format",
			self:GetFormatFieldDescription(true)
		)
	end
	if tableMode then infoCustomInput.Input:Disable() end
	table.insert(allFrames, infoCustomInput)
	infoCustomRows = AddFormatColorControls(self, tab, allFrames, DB, infoCustomInput, true, formatColorSwatches)
	SetCustomFormatVisibility(infoCustomRows, DB:Get("infoFormatPreset", "default") == "custom")

	-- Spacer before next section
	table.insert(allFrames, Components:CreateSpacer(tab))
end

local function AppendBehaviorOptions(self, tab, allFrames, DB, tableMode)
	-- Header: Behavior
	local behaviorHeader = Components:CreateHeader(tab, L.SETTINGS_BEHAVIOR_HEADER or "Behavior", "SETTINGS_BEHAVIOR_HEADER")
	table.insert(allFrames, behaviorHeader)

	-- Behavior Settings Row 1 (Accordion / Compact)
	local accordion = {
		label = L.SETTINGS_ACCORDION_GROUPS,
		initialValue = DB:Get("accordionGroups", false),
		callback = function(val)
			self:OnAccordionGroupsChanged(val)
		end,
		tooltipTitle = L.SETTINGS_ACCORDION_GROUPS,
		tooltipDesc = L.SETTINGS_ACCORDION_GROUPS_DESC
			or "Only allow one group to be expanded at a time, automatically collapsing others",
	}
	local compact = {
		disabled = tableMode,
		label = L.SETTINGS_COMPACT_MODE,
		initialValue = DB:Get("compactMode", false),
		callback = function(val)
			self:OnCompactModeChanged(val)
		end,
		tooltipTitle = L.SETTINGS_COMPACT_MODE,
		tooltipDesc = L.SETTINGS_COMPACT_MODE_DESC or "Reduces button height to fit more friends on screen",
	}
	if IsLegacyReviewActive() then
		local accordionRow = Components:CreateCheckbox(tab, accordion)
		accordionRow.BFL_LegacyRoute = "automatic"
		table.insert(allFrames, accordionRow)
		local compactRow = Components:CreateCheckbox(tab, compact)
		compactRow.BFL_LegacyRoute = "rows"
		compactRow.BFL_FriendRowSection = "details"
		table.insert(allFrames, compactRow)
	else
		table.insert(allFrames, Components:CreateDoubleCheckbox(tab, accordion, compact))
	end

	-- Modern owns a fixed compact Contacts layout. Legacy retains its broader
	-- compact frame behavior and optional search control.
	local behaviorRow2 = Components:CreateDoubleCheckbox(tab, {
		label = L.SETTINGS_USE_UI_PANEL_SYSTEM or "Use UI Panel System",
		initialValue = DB:Get("useUIPanelSystem", false),
		callback = function(val)
			self:OnUseUIPanelSystemChanged(val)
		end,
		tooltipTitle = L.SETTINGS_USE_UI_PANEL_SYSTEM or "Use UI Panel System",
		tooltipDesc = L.SETTINGS_USE_UI_PANEL_SYSTEM_DESC
			or "Use Blizzard's UI Panel system for automatic repositioning when other windows are open (Character, Spellbook, etc.)",
	}, {
		label = L.SETTINGS_SIMPLE_MODE or "Simple Mode",
		initialValue = DB:Get("simpleMode", false),
		callback = function(val)
			self:OnSimpleModeChanged(val)
			self:RefreshGeneralTab()
		end,
		tooltipTitle = L.SETTINGS_SIMPLE_MODE or "Simple Mode",
		tooltipDesc = L.SETTINGS_SIMPLE_MODE_DESC
			or "Hides the player portrait and adds a changelog option to the contacts menu.",
	})
	behaviorRow2.BFL_LegacyRoute = "layout"
	table.insert(allFrames, behaviorRow2)

	local simpleMode = DB:Get("simpleMode", false)
	if simpleMode or IsLegacyReviewActive() then
		local simpleSearchRow = Components:CreateCheckbox(tab, {
			label = L.SETTINGS_SIMPLE_MODE_SHOW_SEARCH or "Show Search in Simple Mode",
			initialValue = DB:Get("simpleModeShowSearch", true),
			disabled = not simpleMode,
			callback = function(val)
				self:OnSimpleModeShowSearchChanged(val)
			end,
			tooltipTitle = L.SETTINGS_SIMPLE_MODE_SHOW_SEARCH or "Show Search in Simple Mode",
			tooltipDesc = (L.SETTINGS_SIMPLE_MODE_SHOW_SEARCH_DESC
				or "Keep the search field visible while Simple Mode is enabled.")
				.. (simpleMode and "" or ("\n\n" .. L.SETTINGS_SIMPLE_MODE)),
		})
		simpleSearchRow.BFL_LegacyRoute = "layout"
		table.insert(allFrames, simpleSearchRow)
	end

	local whisperClickEnabled = DB:Get("friendListClickWhisperEnabled", false)
	local whisperClickDropdown = nil
	if whisperClickEnabled or IsLegacyReviewActive() then
		whisperClickDropdown = {
			label = L.SETTINGS_FRIENDLIST_CLICK_WHISPER_MODE or "Whisper Click",
			entries = {
				labels = {
					L.SETTINGS_FRIENDLIST_CLICK_WHISPER_MODE_DOUBLE or "Double-click",
					L.SETTINGS_FRIENDLIST_CLICK_WHISPER_MODE_SINGLE or "Single click",
				},
				values = { "double", "single" },
			},
			isSelectedCallback = function(val)
				return DB:Get("friendListClickWhisperMode", "double") == val
			end,
			onSelectionCallback = function(val)
				self:OnFriendListClickWhisperModeChanged(val)
			end,
			tooltipTitle = L.SETTINGS_FRIENDLIST_CLICK_WHISPER_MODE or "Whisper Click",
			tooltipDesc = L.SETTINGS_FRIENDLIST_CLICK_WHISPER_MODE_DESC
				or "Choose whether a single left-click or double left-click starts the whisper.",
		}
	end

	AppendLegacyCheckboxDropdown(allFrames, tab, {
		label = L.SETTINGS_FRIENDLIST_CLICK_WHISPER or "Whisper from Friend List",
		initialValue = whisperClickEnabled,
		callback = function(val)
			self:OnFriendListClickWhisperEnabledChanged(val)
		end,
		tooltipTitle = L.SETTINGS_FRIENDLIST_CLICK_WHISPER or "Whisper from Friend List",
		tooltipDesc = L.SETTINGS_FRIENDLIST_CLICK_WHISPER_DESC
			or "Start a whisper from the friend list with a left-click action.",
	}, whisperClickDropdown)

	-- Spacer before next section
	table.insert(allFrames, Components:CreateSpacer(tab))
end

-- A missing override follows the current theme. Keep that distinction on
-- cancel, including when a swatch was opened in its automatic state.
local function ToastColorPicker(tab, DB, colorsKey, key, label, fullLabel, quickJoin)
	local picker
	local function GetColor()
		return DB:Get(colorsKey, {})[key]
	end
	local function SetColor(color)
		local colors = {}
		for field, value in pairs(DB:Get(colorsKey, {})) do colors[field] = value end
		colors[key] = color
		DB:Set(colorsKey, colors)
		picker:SetColor(color and color.r, color and color.g, color and color.b)
		-- The picker can outlive its expanded section, including on Cancel.
		local review = BFL:GetModule("LegacySettingsReview")
		if review and review.route == "notifications" then
			local index = key:match("^line([123])$")
			if index then
				if not review.toastExpanded["NOTIF_LINE" .. index] then review:RefreshToastLines() end
			elseif not review.toastExpanded.NOTIF_COLORS then
				review:RefreshToastColors()
			end
		end
	end
	picker = Components:CreateColorPicker(tab, label, GetColor(), nil, {
		opaque = true,
		tooltipTitle = fullLabel or label,
		tooltipDesc = L.NOTIF_COLORS_HELP,
		automaticColor = function()
			return BFL:GetModule("Notifications"):GetToastSwatch(key, quickJoin)
		end,
		automaticText = L.SETTINGS_FORMAT_FIELD_COLOR_AUTOMATIC,
		resetText = L.FRIEND_TAGS_EDITOR_RESET,
		resetTooltip = L.SETTINGS_FORMAT_FIELD_COLOR_RESET,
		resetCallback = function() SetColor(nil) end,
		captureCallbacks = function(r, g, b)
			local original, changed = GetColor(), false
			return function(nr, ng, nb)
				if nr == r and ng == g and nb == b then return end
				r, g, b, changed = nr, ng, nb, true
				SetColor({ r = r, g = g, b = b })
			end, function()
				if changed then SetColor(original) end
			end
		end,
	})
	return picker
end

-- Use the same native top tabs as the QuickFilters and Sorters editor.
local function ToastTabs(parent, selectTab)
	local row = internals.BuildFrame("toast-formats.row", "Frame", nil, parent)
	row.BFL_SearchLabels = { L.NOTIF_FORMAT_SWITCH }
	row.tabPadding = 12
	row:SetHeight(38)
	row:SetPoint("LEFT", 20, 0)
	row:SetPoint("RIGHT", -20, 0)
	local tabs = {}
	row.tabs = tabs
	for index, label in ipairs({ L.NOTIF_PRESENCE, L.TAB_QUICK_JOIN }) do
		local button = internals.BuildFrame("toast-formats.tab", "Button", nil, row, "PanelTopTabButtonTemplate")
		button:SetText(label)
		PanelTemplates_TabResize(button, row.tabPadding, nil, 120)
		button:SetHeight(28)
		internals.BindBuildScript(button, "OnClick", function() selectTab(index == 2) end)
		tabs[index] = button
	end
	-- PanelTabButtonMixin sizes the tabs again on show, using their parent.
	row.minTabWidth = math.max(tabs[1]:GetWidth(), tabs[2]:GetWidth())
	for _, button in ipairs(tabs) do PanelTemplates_TabResize(button, row.tabPadding, row.minTabWidth) end
	tabs[1]:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 4)
	tabs[2]:SetPoint("BOTTOMLEFT", tabs[1], "BOTTOMRIGHT", 3, 0)
	local rule = internals.BuildRegion("toast-formats.rule", row, "Texture", nil, "ARTWORK")
	rule:SetHeight(1)
	rule:SetPoint("BOTTOMLEFT", 0, 3)
	rule:SetPoint("BOTTOMRIGHT", 0, 3)
	rule:SetColorTexture(1, 1, 1, 0.22)
	local selected = internals.BuildRegion("toast-formats.selected", row, "Texture", nil, "OVERLAY")
	selected:SetHeight(2)
	selected:SetColorTexture(GetAccentColor(1, 0.82, 0, 1))
	function row:SelectFormat(quickJoin)
		local active = quickJoin and 2 or 1
		for i, button in ipairs(tabs) do
			if i == active then PanelTemplates_SelectTab(button) else PanelTemplates_DeselectTab(button) end
			button.Text:SetPoint("CENTER", button, "CENTER", 0, -5)
		end
		-- External skins may replace the native active artwork.
		selected:ClearAllPoints()
		selected:SetPoint("TOPLEFT", tabs[active], "BOTTOMLEFT")
		selected:SetPoint("TOPRIGHT", tabs[active], "BOTTOMRIGHT")
		BFL:GetModule("LegacySettingsStyle"):SkinActions(tabs)
	end
	row:SelectFormat(Settings.editingQuickJoinLines)
	return row
end

local function AppendNotifications(tab, frames, DB)
	local notifications = BFL:GetModule("Notifications")
	-- Bind callbacks to this build, including delayed color picker and focus callbacks.
	local quickJoin = BFL.IsMainline and Settings.editingQuickJoinLines == true or false
	local prefix = quickJoin and "toastQuickJoin" or "toast"
	local inputs = {}
	local function Add(row, description, fullLabel)
		-- Line headings supply context visually. Keep the line number in
		-- search, help, previews and NEW badge identities.
		if fullLabel then row.BFL_SearchLabels = { fullLabel } end
		if description then row.BFL_SettingDescriptions = { description } end
		table.insert(frames, row)
	end
	local function Choice(key, label, labels, values, description, mediaKind)
		local presence = key == "toastOnline" or key == "toastOffline"
		local mode = presence or key == "toastQuickJoin"
		local entries = { labels = labels, values = values }
		-- All sound rows reuse one list of registered media for this page build.
		if mediaKind and mediaKind ~= "sound" then notifications:AppendToastMedia(mediaKind, labels, values) end
		if mode or mediaKind then
			entries.getSelectionText = function()
				local selected = DB:Get(key)
				for index, value in ipairs(values) do
					if selected == value then return labels[index] end
				end
				return labels[1]
			end
		end
		if presence then
			entries.isOptionEnabled = function(value)
				return value == "blizzard" or notifications:CanSelect(key)
			end
		end
		local row = Components:CreateDropdown(tab, label, entries, function(value)
			return DB:Get(key) == value
		end, function(value)
			if mediaKind == "sound" then
				-- Selecting the current entry replays it without invalidating the settings cache.
				if DB:Get(key) ~= value then DB:Set(key, value) end
				notifications:PlayToastSound(value)
				return
			end
			DB:Set(key, value)
			if key == prefix .. "Style" or mediaKind == "border" or mediaKind == "background" then
				local review = BFL:GetModule("LegacySettingsReview")
				if review and review.route == "notifications" then
					if key == prefix .. "Style" then review:RefreshToastLines() end
					review:RefreshToastColors()
				end
			end
			if mode then notifications:ApplySettings(key) else notifications:Clear() end
		end)
		if mediaKind == "border" or mediaKind == "background" then
			row.BFL_ToastMediaLabel = entries.getSelectionText
		end
		if presence and not notifications:CanSelect(key) then
			description = L.NOTIF_PAUSED
			if DB:Get(key) == "blizzard" then DisableLegacyDropdown(row) end
		end
		Add(row, description)
		return row
	end
	local function Slider(key, label, low, high, unit, description, fullLabel)
		Add(Components:CreateSlider(tab, label, low, high, DB:Get(key),
			function(value) return math.floor(value + 0.5) .. unit end, function(value)
				DB:Set(key, math.floor(value + 0.5))
				if notifications.editing then notifications:Clear() end
			end), description or L.NOTIF_DISPLAY, fullLabel)
	end
	local function Toggle(key, label, description, fullLabel)
		Add(Components:CreateCheckbox(tab, {
			label = label, initialValue = DB:Get(key),
			callback = function(enabled)
				DB:Set(key, enabled)
				if key == prefix .. "FontShadow" then
					local review = BFL:GetModule("LegacySettingsReview")
					if review and review.route == "notifications" then review:RefreshToastLines() end
				end
			end,
			tooltipTitle = fullLabel or label, tooltipDesc = description,
		}), nil, fullLabel)
	end
	local function Dimension(key, label, low, high)
		local row = Components:CreateInput(tab, ("%s (%d–%d)"):format(label, low, high), tostring(DB:Get(key)),
			function(text, box)
				local previous = DB:Get(key)
				local value = tonumber(text)
				value = value and math.max(low, math.min(high, math.floor(value + 0.5))) or previous
				box:SetText(tostring(value))
				if value ~= previous then
					DB:Set(key, value)
					if notifications.editing then notifications:Clear() end
				end
			end, 72)
		inputs[#inputs + 1] = row.Input
		CenterNumericInput(row.Input)
		row.Input:SetNumeric(true)
		table.insert(row.BFL_SearchLabels, label)
		Add(row, key == prefix .. "Height" and L.NOTIF_HEIGHT_HELP or L.NOTIF_FRAME_HELP)
	end
	Add(Components:CreateHeader(tab, L.NOTIF_TITLE, "NOTIF_TITLE"))
	if BFL.IsMainline then
		Add(ToastTabs(tab, function(showQuickJoin)
			if showQuickJoin == quickJoin then return end
			for _, input in ipairs(inputs) do input:ClearFocus() end
			BFL:GetModule("LegacySettingsReview"):Navigate("notifications", { toastQuickJoin = showQuickJoin })
		end), L.NOTIF_FORMAT_HELP)
	end
	local labels = { L.SETTINGS_THEME_BLIZZARD, "BetterFriendlist", L.NOTIF_OFF }
	local values = { "blizzard", "bfl", "off" }
	if quickJoin then
		local help = L.NOTIF_QUICK_JOIN_HELP
		if not notifications:CanSelect("toastQuickJoin") then
			help = help .. "\n\n" .. L.NOTIF_QUICK_JOIN_UNAVAILABLE
		end
		Choice("toastQuickJoin", L.TAB_QUICK_JOIN, labels, values, help)
	else
		Choice("toastOnline", L.NOTIF_ONLINE, labels, values, L.NOTIF_HELP)
		Choice("toastOffline", L.NOTIF_OFFLINE, labels, values, L.NOTIF_HELP)
	end
	Slider(prefix .. "Duration", L.NOTIF_DURATION, 2, 15, " s")
	Choice(prefix .. "Position", L.NOTIF_POSITION, { L.NOTIF_CHAT, L.SETTINGS_THEME_CUSTOM },
		{ "chat", "custom" }, L.NOTIF_MOVE)
	local edit = Components:CreateButton(tab, L.NOTIF_EDIT, function()
		local event = true
		if quickJoin then event = "quickJoin" end
		notifications:Preview(event, function()
			local review = BFL:GetModule("LegacySettingsReview")
			if review.active and review.route == "notifications" then review:Navigate("notifications") end
		end)
	end, L.NOTIF_MOVE)
	edit.BFL_SearchLabels = { L.NOTIF_EDIT }
	Add(edit)

	Add(Components:CreateHeader(tab, L.NOTIF_SOUNDS, "NOTIF_SOUNDS"))
	local soundLabels, soundValues = { L.SETTINGS_THEME_BLIZZARD, L.NOTIF_OFF }, { "default", "off" }
	notifications:AppendToastMedia("sound", soundLabels, soundValues)
	local function SoundChoice(key, label)
		Choice(key, label, soundLabels, soundValues, L.NOTIF_SOUND_FILE_HELP, "sound")
	end
	if quickJoin then
		SoundChoice("toastSoundQuickJoin", L.NOTIF_SOUND_QUICK_JOIN)
	else
		SoundChoice("toastSoundOnline", L.NOTIF_SOUND_ONLINE)
		SoundChoice("toastSoundOffline", L.NOTIF_SOUND_OFFLINE)
	end

	Add(Components:CreateHeader(tab, L.NOTIF_FRAME, "NOTIF_FRAME"))
	Choice(prefix .. "Style", L.NOTIF_STYLE, { "BetterFriendlist", L.SETTINGS_THEME_BLIZZARD },
		{ "bfl", "blizzard" }, L.NOTIF_DISPLAY)
	Slider(prefix .. "Scale", L.NOTIF_SCALE, 50, 150, "%")
	Dimension(prefix .. "Width", L.NOTIF_WIDTH, 220, 600)
	Dimension(prefix .. "Height", L.NOTIF_HEIGHT, 24, 180)
	Toggle(prefix .. "ShowIcon", L.BROKER_SETTINGS_SHOW_ICON, L.NOTIF_FRAME_HELP)
	Choice(prefix .. "Border", L.SETTINGS_THEME_CUSTOM_BORDER,
		{ L.SETTINGS_THEME_HEADER, L.NOTIF_THIN, L.NOTIF_THICK, L.SORT_NONE },
		{ "theme", "thin", "thick", "none" }, L.NOTIF_FRAME_HELP, "border")
	Choice(prefix .. "Background", L.SETTINGS_THEME_CUSTOM_BACKGROUND,
		{ L.SETTINGS_THEME_HEADER, L.NOTIF_SOLID, L.SORT_NONE },
		{ "theme", "solid", "none" }, L.NOTIF_FRAME_HELP, "background")
	Slider(prefix .. "Opacity", L.NOTIF_OPACITY, 0, 100, "%", L.NOTIF_FRAME_HELP)

	Add(Components:CreateHeader(tab, L.NOTIF_TEXT, "NOTIF_TEXT"))
	local standard = { "%summary%", "%detail%", L.SORT_NONE }
	local native = { "%name%", "%detail%", "%status%" }
	local group = { "%name%", "%activity%", "%queue% · %roles%" }
	local function LineHelp(index)
		if quickJoin then
			return L.NOTIF_GROUP_TEXT_HELP .. "\n\n%default%\n" .. L.TAB_QUICK_JOIN .. "   " .. group[index]
		end
		return L.NOTIF_TEXT_HELP .. "\n\n%default%\nBetterFriendlist   " .. standard[index]
			.. "\n" .. L.SETTINGS_THEME_BLIZZARD .. "   " .. native[index]
	end
	for index, label in ipairs({ L.NOTIF_LINE1, L.NOTIF_LINE2, L.NOTIF_LINE3 }) do
		local initial = notifications:GetToastLineFormat(index, quickJoin)
		local row = Components:CreateInput(tab, L.SETTINGS_CUSTOM_COLOR_textColor, initial, function(text, box)
			text = text:gsub("%c", " "):gsub("^%s+", ""):gsub("%s+$", "")
			if text ~= notifications:GetToastLineFormat(index, quickJoin) then
				local value = text == "" and "none" or text:lower() == "%default%" and "auto" or "fmt:" .. text
				DB:Set(prefix .. "Line" .. index, value)
			end
			box:SetText(notifications:GetToastLineFormat(index, quickJoin))
		end, 246)
		row.BFL_ToastDefault = function()
			if quickJoin then return group[index] end
			return DB:Get(prefix .. "Style") == "blizzard" and native[index] or standard[index]
		end
		inputs[#inputs + 1] = row.Input
		row.Input:SetNumeric(false)
		Add(row, LineHelp(index), label)
		Toggle(prefix .. "Wrap" .. index, L.TABLE_TEXT_WRAP, L.NOTIF_WRAP_HELP, L["NOTIF_WRAP" .. index])
	end

	Add(Components:CreateHeader(tab, L.NOTIF_FONTS, "NOTIF_FONTS"))
	Toggle(prefix .. "FontShadow", L.SETTINGS_FONT_SHADOW, L.SETTINGS_FONT_SHADOW_TOOLTIP)
	local flagsLabel = L.SETTINGS_FONT_FLAGS:gsub("%s*:$", ""):gsub("：$", "")
	for index = 1, 3 do
		Slider(prefix .. "Size" .. index, L.SETTINGS_FONT_SIZE, 8, 28, "", L.SETTINGS_FONT_SIZE_TOOLTIP, L["NOTIF_SIZE" .. index])
		Add(internals.CreateFontFlagsDropdown(tab, DB, prefix .. "FontFlags" .. index, nil, nil, "SLUG", nil, flagsLabel),
			L.SETTINGS_FONT_FLAGS_TOOLTIP, L["NOTIF_FLAGS" .. index])
	end

	Add(Components:CreateHeader(tab, L.NOTIF_COLORS, "NOTIF_COLORS"))
	local function Color(key, label, fullLabel)
		Add(ToastColorPicker(tab, DB, prefix .. "Colors", key, label, fullLabel, quickJoin), nil, fullLabel)
	end
	for index = 1, 3 do Color("line" .. index, L.SETTINGS_FONT_COLOR, L["NOTIF_COLOR" .. index]) end
	Color("border", L.NOTIF_BORDER_COLOR)
	Color("background", L.NOTIF_BG_COLOR)
	if quickJoin then
		Color("online", L.NOTIF_QUICK_JOIN_COLOR)
	else
		Color("online", L.NOTIF_ON_COLOR)
		Color("offline", L.NOTIF_OFF_COLOR)
	end
	Add(Components:CreateSpacer(tab))
end

local function AppendGroupOptions(self, tab, allFrames, DB)
	-- Header: Group Management
	local groupHeader = Components:CreateHeader(tab, L.SETTINGS_GROUP_MANAGEMENT or "Group options", "SETTINGS_GROUP_MANAGEMENT")
	table.insert(allFrames, groupHeader)
	table.insert(allFrames, Components:CreateButton(tab, L.MENU_CREATE_GROUP, function()
		BFL.ShowInputDialog("BETTER_FRIENDLIST_CREATE_GROUP")
	end))

	-- Group Management Row (Favorites / In-Game)
	local Groups = GetGroups()
	local showGroupFmt = L.SETTINGS_SHOW_GROUP_FMT or "Show %s Group"
	local showGroupDescFmt = L.SETTINGS_SHOW_GROUP_DESC_FMT or "Toggle visibility of the %s group in your friends list"
	local function BuildBuiltinDisplayName(groupId, fallbackName)
		local groupName = (Groups and Groups:Get(groupId) and Groups:Get(groupId).name) or fallbackName
		local defaultName = fallbackName
		if groupName and defaultName and groupName ~= defaultName then
			return string.format("%s (%s)", groupName, defaultName)
		end
		return groupName or defaultName
	end
	local favoritesDisplayName = BuildBuiltinDisplayName("favorites", L.GROUP_FAVORITES or "Favorites")
	local inGameDisplayName = BuildBuiltinDisplayName("ingame", L.GROUP_INGAME or "In-Game")
	local favoritesLabel = string.format(showGroupFmt, favoritesDisplayName)
	local inGameLabel = string.format(showGroupFmt, inGameDisplayName)

	local groupRow, inGameRow = AppendLegacyCheckboxPair(allFrames, tab, {
		label = favoritesLabel,
		initialValue = DB:Get("showFavoritesGroup", true),
		callback = function(val)
			self:OnShowFavoritesGroupChanged(val)
		end,
		tooltipTitle = favoritesLabel,
		tooltipDesc = string.format(showGroupDescFmt, favoritesDisplayName),
	}, {
		label = inGameLabel,
		initialValue = DB:Get("enableInGameGroup", false),
		callback = function(val)
			self:OnEnableInGameGroupChanged(val)
		end,
		tooltipTitle = inGameLabel,
		tooltipDesc = string.format(showGroupDescFmt, inGameDisplayName),
	})
	if groupRow then
		table.insert(groupRow.BFL_SearchLabels, L.GROUP_FAVORITES)
		table.insert(inGameRow.BFL_SearchLabels, L.GROUP_INGAME)
	end
	RegisterLegacySection(self, "showFavoritesGroup", groupRow or allFrames[#allFrames])

	if DB:Get("enableInGameGroup", false) then
		local modeOptions = {
			labels = { L.SETTINGS_INGAME_MODE_WOW or "WoW Only (Same Era)", L.SETTINGS_INGAME_MODE_ANY or "Any Game" },
			values = { "same_game", "any_game" },
		}
		local modeDropdown = Components:CreateDropdown(tab, L.SETTINGS_INGAME_MODE_LABEL or "   Mode:", modeOptions, function(val)
			return val == DB:Get("inGameGroupMode", "same_game")
		end, function(val)
			self:OnInGameGroupModeChanged(val)
		end)
		modeDropdown:SetTooltip(L.SETTINGS_INGAME_MODE_TOOLTIP, L.SETTINGS_INGAME_MODE_TOOLTIP_DESC)
		table.insert(allFrames, modeDropdown)
	end

	-- Recently Added Group checkbox
	local recentlyAddedDisplayName =
		BuildBuiltinDisplayName("recentlyadded", L.GROUP_RECENTLY_ADDED or "Recently Added")
	local recentlyAddedLabel = string.format(showGroupFmt, recentlyAddedDisplayName)
	local recentlyAddedEnabled = DB:Get("enableRecentlyAddedGroup", false)
	local recentlyAddedCheckbox = Components:CreateCheckbox(tab, {
		label = recentlyAddedLabel,
		initialValue = recentlyAddedEnabled,
		callback = function(val)
			self:OnEnableRecentlyAddedGroupChanged(val)
		end,
		tooltipTitle = recentlyAddedLabel,
		tooltipDesc = string.format(showGroupDescFmt, recentlyAddedDisplayName),
	})
	table.insert(recentlyAddedCheckbox.BFL_SearchLabels, L.GROUP_RECENTLY_ADDED)
	table.insert(allFrames, recentlyAddedCheckbox)

	if recentlyAddedEnabled then
		-- Duration Unit dropdown
		local unitOptions = {
			labels = {
				L.SETTINGS_DURATION_DAYS or "Days",
				L.SETTINGS_DURATION_HOURS or "Hours",
				L.SETTINGS_DURATION_MINUTES or "Minutes",
			},
			values = { "days", "hours", "minutes" },
		}
		local durationDropdown = Components:CreateDropdown(
			tab,
			L.SETTINGS_RECENTLY_ADDED_DURATION_UNIT or "   Duration Unit:",
			unitOptions,
			function(val)
				return val == DB:Get("recentlyAddedDurationUnit", "days")
			end,
			function(val)
				self:OnRecentlyAddedDurationUnitChanged(val)
			end
		)
		durationDropdown:SetTooltip(
			L.SETTINGS_RECENTLY_ADDED_DURATION_UNIT_TOOLTIP or "Duration Unit",
			L.SETTINGS_RECENTLY_ADDED_DURATION_UNIT_DESC
		)
		table.insert(allFrames, durationDropdown)

		-- Duration Value input
		local durationInput = Components:CreateInput(
			tab,
			L.SETTINGS_RECENTLY_ADDED_DURATION_VALUE or "   Duration Value:",
			tostring(DB:Get("recentlyAddedDurationValue", 7)),
			function(val, editBox)
				local num = tonumber(val)
				if not num or num < 1 then
					num = 1
				end
				num = math.floor(num)
				if editBox then
					editBox:SetText(tostring(num))
				end
				self:OnRecentlyAddedDurationValueChanged(num)
			end
		)
		CenterNumericInput(durationInput.Input)
		durationInput.Input:SetNumeric(true)
		durationInput:SetTooltip(
			L.SETTINGS_RECENTLY_ADDED_DURATION_VALUE_TOOLTIP or "Duration Value",
			L.SETTINGS_RECENTLY_ADDED_DURATION_VALUE_DESC
		)
		table.insert(allFrames, durationInput)
	end

	if IsLegacyReviewActive() then
		local FriendsList = BFL:GetModule("FriendsList")
		local Registry = BFL:GetModule("FilterSortRegistry")
		if FriendsList and Registry then
			table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_LIST_DEFAULTS))
			local function BuildSortChoices(includeNone, primaryId, secondaryId)
				local choices = { labels = {}, values = {} }
				if includeNone then
					choices.labels[1], choices.values[1] = L.SORT_NONE, "none"
				end
				for _, sorter in ipairs(Registry:GetVisibleSorters(primaryId, secondaryId)) do
					choices.labels[#choices.labels + 1] = sorter.name
					choices.values[#choices.values + 1] = sorter.id
				end
				return choices
			end
			local primary = BuildSortChoices(false)
			local secondary = BuildSortChoices(true, FriendsList.sortMode)
			local primarySort = Components:CreateDropdown(tab, L.SORT_PRIMARY_LABEL, primary, function(mode)
				return FriendsList.sortMode == mode
			end, function(mode)
				FriendsList:SetSortMode(mode)
				self:RefreshGeneralTab()
			end)
			primarySort:SetTooltip(L.SORT_PRIMARY_LABEL, L.SORT_PRIMARY_DESC)
			table.insert(allFrames, primarySort)

			local secondarySort = Components:CreateDropdown(tab, L.SORT_SECONDARY_LABEL, secondary, function(mode)
				return FriendsList.secondarySort == mode
			end, function(mode)
				FriendsList:SetSecondarySortMode(mode)
				self:RefreshGeneralTab()
			end)
			secondarySort:SetTooltip(L.SORT_SECONDARY_LABEL, L.SORT_SECONDARY_DESC)
			table.insert(allFrames, secondarySort)

			local tertiaryToggle = Components:CreateCheckbox(tab, {
				label = L.SETTINGS_ENABLE_TERTIARY_SORT,
				initialValue = FriendsList:IsTertiarySortEnabled(),
				callback = function(enabled)
					FriendsList:SetTertiarySortEnabled(enabled)
					self:RefreshGeneralTab()
					self:RefreshCategories()
				end,
				tooltipTitle = L.SETTINGS_ENABLE_TERTIARY_SORT,
				tooltipDesc = L.SETTINGS_ENABLE_TERTIARY_SORT_DESC,
			})
			table.insert(allFrames, tertiaryToggle)

			if FriendsList:IsTertiarySortEnabled() then
				local tertiary = BuildSortChoices(true, FriendsList.sortMode, FriendsList.secondarySort)
				local tertiarySort = Components:CreateDropdown(tab, L.SORT_TERTIARY_LABEL, tertiary, function(mode)
					return FriendsList:GetActiveTertiarySortMode() == mode
				end, function(mode)
					FriendsList:SetTertiarySortMode(mode)
					self:RefreshGeneralTab()
				end)
				tertiarySort:SetTooltip(L.SORT_TERTIARY_LABEL, L.SORT_TERTIARY_DESC)
				table.insert(allFrames, tertiarySort)
			end

			local quickFilters = { labels = {}, values = {} }
			for _, filter in ipairs(Registry:GetVisibleQuickFilters()) do
				quickFilters.labels[#quickFilters.labels + 1] = filter.name
				quickFilters.values[#quickFilters.values + 1] = filter.id
			end
			local filter = Components:CreateDropdown(tab, L.SETTINGS_QUICK_FILTER, quickFilters, function(mode)
				return FriendsList.filterMode == mode
			end, function(mode)
				local quickFilters = BFL:GetModule("QuickFilters")
				if quickFilters then quickFilters:SetFilter(mode) else FriendsList:SetFilterMode(mode) end
				self:RefreshGeneralTab()
			end)
			filter:SetTooltip(L.SETTINGS_QUICK_FILTER, L.SETTINGS_QUICK_FILTER_DESC)
			table.insert(allFrames, filter)
		end
	end

	-- Spacer before next section
	table.insert(allFrames, Components:CreateSpacer(tab))
end

local function AppendWindowOptions(self, tab, allFrames, DB)
	-- Header: Frame Dimensions
	local frameHeader = Components:CreateHeader(tab, L.SETTINGS_FRAME_DIMENSIONS_HEADER or "Frame Dimensions", "SETTINGS_FRAME_DIMENSIONS_HEADER")
	table.insert(allFrames, frameHeader)

	-- Helper for input validation
	local function ValidateAndApply(val, min, max, applyFunc, editBox, isFloat)
		local num = tonumber(val)
		if num then
			-- Clamp
			if num < min then
				num = min
			end
			if num > max then
				num = max
			end

			if not isFloat then
				num = math.floor(num + 0.5)
			end

			applyFunc(num)

			if editBox then
				editBox:SetText(tostring(num))
			end
		end
	end

	-- Frame Width Input
	local FrameSettings = BFL:GetModule("FrameSettings")
	local layoutKey = FrameSettings:GetLayoutKey()
	local minWidth, maxWidth, minHeight, maxHeight = FrameSettings:GetSizeLimits(layoutKey)
	local minScale, maxScale = FrameSettings:GetScaleLimits()
	local width, height = FrameSettings:GetDefaultSize(layoutKey)
	local dbSize = DB:Get("mainFrameSize")
	if dbSize and dbSize[layoutKey] and dbSize[layoutKey].width then
		width = dbSize[layoutKey].width
	end

	local widthInput = Components:CreateInput(
		tab,
		("%s (%s-%s)"):format(L.SETTINGS_FRAME_WIDTH, minWidth, maxWidth),
		tostring(width), -- Current Value
		function(val, editBox)
			local low, high = FrameSettings:GetSizeLimits()
			ValidateAndApply(val, low, high, function(v) FrameSettings:ApplySize(v, nil) end, editBox, false)
		end,
		72
	)
	CenterNumericInput(widthInput.Input)
	widthInput.BFL_GeometryInputRange = { minWidth, maxWidth }
	table.insert(widthInput.BFL_SearchLabels, L.SETTINGS_FRAME_WIDTH)
	table.insert(allFrames, widthInput)

	-- Frame Height Input
	if dbSize and dbSize[layoutKey] and dbSize[layoutKey].height then
		height = dbSize[layoutKey].height
	end

	local heightInput = Components:CreateInput(
		tab,
		("%s (%s-%s)"):format(L.SETTINGS_FRAME_HEIGHT, minHeight, maxHeight),
		tostring(height), -- Current Value
		function(val, editBox)
			local _, _, low, high = FrameSettings:GetSizeLimits()
			ValidateAndApply(val, low, high, function(v) FrameSettings:ApplySize(nil, v) end, editBox, false)
		end,
		72
	)
	CenterNumericInput(heightInput.Input)
	heightInput.BFL_GeometryInputRange = { minHeight, maxHeight }
	table.insert(heightInput.BFL_SearchLabels, L.SETTINGS_FRAME_HEIGHT)
	table.insert(allFrames, heightInput)

	-- Frame Scale Input
	local scaleInput = Components:CreateInput(
		tab,
		("%s (%s-%s)"):format(L.SETTINGS_FRAME_SCALE, minScale, maxScale),
		tostring(DB:Get("windowScale", 1.0)), -- Current Value
		function(val, editBox)
			ValidateAndApply(val, minScale, maxScale, function(v)
				local FrameSettings = BFL:GetModule("FrameSettings")
				if FrameSettings then
					FrameSettings:ApplyScale(v)
					-- Scale touches everything, might need layout update
					BFL:ForceRefreshFriendsList()
				end
			end, editBox, true)
		end,
		72
	)
	CenterNumericInput(scaleInput.Input)
	scaleInput.BFL_GeometryInputRange = { minScale, maxScale, true }
	table.insert(scaleInput.BFL_SearchLabels, L.SETTINGS_FRAME_SCALE)
	table.insert(allFrames, scaleInput)

	-- Lock Window Checkbox
	local lockCheckbox = Components:CreateCheckbox(
		tab,
		L.SETTINGS_LOCK_WINDOW or "Lock Window",
		DB:Get("lockWindow", false),
		function(checked)
			local FrameSettings = BFL:GetModule("FrameSettings")
			if FrameSettings then
				FrameSettings:ApplyLock(checked)
			end
		end
	)
	lockCheckbox:SetTooltip(
		L.SETTINGS_LOCK_WINDOW or "Lock Window",
		L.SETTINGS_LOCK_WINDOW_DESC
	)
	local showLockButton = Components:CreateCheckbox(tab, L.SETTINGS_SHOW_WINDOW_LOCK_BUTTON,
		DB:Get("showWindowLockButton", true), function(checked)
			DB:Set("showWindowLockButton", checked == true)
			BFL:GetModule("FrameSettings"):ApplyLock()
		end)
	showLockButton:SetTooltip(L.SETTINGS_SHOW_WINDOW_LOCK_BUTTON, L.SETTINGS_SHOW_WINDOW_LOCK_BUTTON_DESC)
	tab.BFL_MainFrameControls = {
		width = widthInput, height = heightInput, scale = scaleInput, lock = lockCheckbox, showLockButton = showLockButton,
	}
	table.insert(allFrames, lockCheckbox)
	table.insert(allFrames, showLockButton)
	table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_SETTINGS_WINDOW_SIZE, "SETTINGS_SETTINGS_WINDOW_SIZE"))
	local settingsScroll = Components:CreateCheckbox(tab, L.SETTINGS_WINDOW_SMOOTH_SCROLLING,
		DB:Get("enableSettingsSmoothScrolling", false), function(value) self:OnSettingsSmoothScrollingChanged(value) end)
	settingsScroll:SetTooltip(L.SETTINGS_WINDOW_SMOOTH_SCROLLING, L.SETTINGS_WINDOW_SMOOTH_SCROLLING_DESC)
	table.insert(allFrames, settingsScroll)
	table.insert(allFrames, Components:CreateButton(tab, RESET, function()
		BFL:GetModule("FrameSettings"):ResetSettingsWindowSize()
	end, L.SETTINGS_SETTINGS_WINDOW_SIZE_DESC))
end

function Settings:RefreshTablePage(tab, editor)
	if not tab.BFL_ShowingTablePage then
		for _, component in ipairs(tab.components or {}) do
			if component.Hide then component:Hide() end
		end
	end

	local rows = {}
	editor:Build(tab, rows, function() self:NotifyLegacyReviewTabBuilt(tab) end)
	tab.components = rows
	tab.BFL_ShowingTablePage = true
	self:NotifyLegacyReviewTabBuilt(tab)
end

function Settings:RefreshGeneralTab()
	local settingsFrame = Settings:GetLegacyFrame()
	if not settingsFrame or not Components then
		return
	end

	local content = settingsFrame.ContentScrollFrame.Content
	if not content or not content.GeneralTab then
		return
	end

	local tab = content.GeneralTab
	tab.BFL_MainFrameControls = nil
	local DB = GetDB()
	if not DB then
		return
	end

	local review = BFL:GetModule("LegacySettingsReview")
	local friendsUI = BFL:GetModule("FriendsUI")
	local tableMode = friendsUI and friendsUI:IsTableActive() or false
	local editor = tableMode and review and review.active and review.route == "table" and BFL:GetModule("TableSettings")
	if editor and BFL:LoadTableView() then
		self:RefreshTablePage(tab, editor)
		return true
	end

	-- Clear existing content (but keep the tab frame itself)
	HideComponentList(tab)
	BeginControlBuild(tab)
	tab.BFL_ShowingTablePage = nil

	local allFrames = {}

	AppendDisplayOptions(self, tab, allFrames, DB, tableMode)
	AppendFriendFormatting(self, tab, allFrames, DB, tableMode)
	AppendBehaviorOptions(self, tab, allFrames, DB, tableMode)
	-- GeneralTab is cached across routes. The review selects visible sections afterwards.
	AppendNotifications(tab, allFrames, DB)
	AppendGroupOptions(self, tab, allFrames, DB)
	AppendWindowOptions(self, tab, allFrames, DB)

	-- Anchor all frames vertically
	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -5)

	-- Store components for cleanup
	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end
