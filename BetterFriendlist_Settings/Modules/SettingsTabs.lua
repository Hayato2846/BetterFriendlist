-- Settings window tab builders, loaded on demand with the window.

local _, BFL = ...
local L = BFL.L or BFL_L
local UI = BFL.UI.CONSTANTS
local Components = BFL.SettingsComponents
local Settings = BFL:GetModule("Settings")
local internals = Settings.internals
local ApplyThemeSettingsChanged = internals.ApplyThemeSettingsChanged
local GetAccentColor = internals.GetAccentColor
local HideComponentList = internals.HideComponentList
local IsDarkSkinThemeValue = internals.IsDarkSkinThemeValue
local IsTabAvailableForClient = internals.IsTabAvailableForClient
local SafeResetVerticalScroll = internals.SafeResetVerticalScroll
local TAB_DEFINITIONS = internals.TAB_DEFINITIONS

local function BuildFrame(role, frameType, name, parent, template, create)
	if Components.BuildFrame then return Components:BuildFrame(role, frameType, name, parent, template, create) end
	if create then return create() end
	return CreateFrame(frameType, name, parent, template)
end

local function BuildRegion(role, parent, kind, name, layer, template, subLevel)
	if Components.BuildRegion then return Components:BuildRegion(role, parent, kind, name, layer, template, subLevel) end
	if kind == "FontString" then return parent:CreateFontString(name, layer, template) end
	return parent:CreateTexture(name, layer, template, subLevel)
end

local function BindBuildScript(frame, event, callback)
	if Components.BindBuildScript then return Components:BindBuildScript(frame, event, callback) end
	frame:SetScript(event, callback)
end

local function BeginControlBuild(parent)
	if Components.BeginControlBuild then Components:BeginControlBuild(parent) end
end

local function FinishControlBuild(parent)
	if Components.FinishControlBuild then Components:FinishControlBuild(parent) end
end

local function GetDB()
	return BFL and BFL:GetModule("DB")
end

local function GetGroups()
	return BFL and BFL:GetModule("Groups")
end

local FONT_FLAG_VALUES = { "NONE", "OUTLINE", "THICKOUTLINE", "MONOCHROME", "SLUG" }
local FONT_SETTINGS_CONTROL_WIDTH = 220

local function GetFontFlagLabel(value)
	if value == "NONE" then
		return L.SETTINGS_FONT_OUTLINE_NONE or "None"
	elseif value == "OUTLINE" then
		return L.SETTINGS_FONT_OUTLINE_NORMAL or "Outline"
	elseif value == "THICKOUTLINE" then
		return L.SETTINGS_FONT_OUTLINE_THICK or "Thick Outline"
	elseif value == "MONOCHROME" then
		return L.SETTINGS_FONT_OUTLINE_MONOCHROME or "Monochrome"
	elseif value == "SLUG" then
		return L.SETTINGS_FONT_FLAG_SLUG or "Slug Rendering"
	end
	return tostring(value)
end

local function CreateFontFlagsDropdown(parent, db, dbKey, refreshCallback, controlWidth, defaultValue, allowDefault)
	local function GetFlagSet()
		if BFL.FontManager and BFL.FontManager.GetFontFlagSet then
			return BFL.FontManager:GetFontFlagSet(db:Get(dbKey, defaultValue or ""))
		end
		return {}
	end

	local function GetSelectionText()
		if allowDefault and db:Get(dbKey) == nil then return L.TABLE_COLUMN_FONT_DEFAULT end
		local flagSet = GetFlagSet()
		local parts = {}
		for _, value in ipairs(FONT_FLAG_VALUES) do
			if value ~= "NONE" and flagSet[value] then
				parts[#parts + 1] = GetFontFlagLabel(value)
			end
		end
		if #parts == 0 then
			return GetFontFlagLabel("NONE")
		end
		return table.concat(parts, ", ")
	end

	local flagOptions = {
		labels = {
			GetFontFlagLabel("NONE"),
			GetFontFlagLabel("OUTLINE"),
			GetFontFlagLabel("THICKOUTLINE"),
			GetFontFlagLabel("MONOCHROME"),
			GetFontFlagLabel("SLUG"),
		},
		values = FONT_FLAG_VALUES,
		useCheckboxes = true,
		getSelectionText = GetSelectionText,
	}

	if allowDefault then
		flagOptions.values = { "DEFAULT", unpack(FONT_FLAG_VALUES) }
		table.insert(flagOptions.labels, 1, L.TABLE_COLUMN_FONT_DEFAULT)
	end

	local holder
	holder = Components:CreateDropdown(
		parent,
		L.SETTINGS_FONT_FLAGS or "Font Flags:",
		flagOptions,
		function(value)
			if allowDefault and (value == "DEFAULT" or db:Get(dbKey) == nil) then
				return value == "DEFAULT" and db:Get(dbKey) == nil
			end
			local flagSet = GetFlagSet()
			if value == "NONE" then
				return next(flagSet) == nil
			end
			return flagSet[value] == true
		end,
		function(value)
			local flagSet = GetFlagSet()
			if value == "NONE" then
				flagSet = {}
			else
				flagSet[value] = not flagSet[value]
				if value == "OUTLINE" and flagSet.OUTLINE then
					flagSet.THICKOUTLINE = nil
				elseif value == "THICKOUTLINE" and flagSet.THICKOUTLINE then
					flagSet.OUTLINE = nil
				end
			end

			local flags = BFL.FontManager and BFL.FontManager.SerializeFontFlags
					and BFL.FontManager:SerializeFontFlags(flagSet)
				or ""
			if allowDefault then
				if value == "DEFAULT" then
					flags = nil
				elseif flags == "" then
					flags = "NONE"
				end
			end
			db:Set(dbKey, flags)

			if holder and holder.DropDown then
				BFL.SetDropdownText(holder.DropDown, GetSelectionText())
			end

			if refreshCallback then
				refreshCallback()
			end
		end,
		controlWidth
	)

	if holder.SetTooltip then
		holder:SetTooltip(
			L.SETTINGS_FONT_FLAGS or "Font Flags:",
			L.SETTINGS_FONT_FLAGS_TOOLTIP
				or "Choose one or more rendering flags for this font. Slug is applied only on clients that support it."
		)
	end

	if allowDefault then
		function holder:RefreshFontFlagSelection()
			BFL.SetDropdownText(self.DropDown, GetSelectionText())
		end
	end
	return holder
end

local function IsLegacyReviewActive()
	local review = BFL:GetModule("LegacySettingsReview")
	return review and review.active
end

local function DisableLegacyDropdown(row)
	row.BFL_SettingDisabled = true
	row:SetAlpha(0.5)
	local dropdown = row.DropDown
	if BFL.IsModernDropdown(dropdown) then
		dropdown:SetEnabled(false)
	elseif dropdown and dropdown.Button then
		dropdown.Button:SetEnabled(false)
	end
end

local function RegisterLegacySection(settings, section, anchor)
	settings.legacySectionAnchors = settings.legacySectionAnchors or {}
	settings.legacySectionAnchors[section] = anchor
	anchor.BFL_LegacyAnchor = section
end

-- Get all beta tab IDs (for auto-switching when disabling beta)
local function GetBetaTabIds()
	local betaTabIds = {}
	for _, tabDef in ipairs(TAB_DEFINITIONS) do
		if tabDef.beta and IsTabAvailableForClient(tabDef) then
			table.insert(betaTabIds, tabDef.id)
		end
	end
	return betaTabIds
end

local function FormatThemePercent(value)
	value = tonumber(value) or 0
	return string.format("%d%%", math.floor(value * 100 + 0.5))
end

function Settings:RefreshThemeTab()
	local settingsFrame = Settings:GetLegacyFrame()
	if not settingsFrame or not Components then
		return
	end

	local content = settingsFrame.ContentScrollFrame.Content
	if not content or not content.ThemeTab then
		return
	end

	local tab = content.ThemeTab
	local DB = GetDB()
	if not DB then
		return
	end
	local ThemePalette = BFL:GetModule("ThemePalette")
	local currentTheme = BFL.GetEffectiveTheme and BFL:GetEffectiveTheme() or DB:Get("theme", "blizzard")

	HideComponentList(tab)
	BeginControlBuild(tab)

	local allFrames = {}
	table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_THEME_HEADER or "Theme", "SETTINGS_THEME_HEADER"))

	local labels = {}
	local values = {}
	local ThemeManager = BFL:GetModule("ThemeManager")
	if ThemeManager and ThemeManager.GetThemeOptions then
		local options, order = ThemeManager:GetThemeOptions()
		for _, theme in ipairs(order or {}) do
			labels[#labels + 1] = options[theme]
			values[#values + 1] = theme
		end
	else
		labels = {
			L.SETTINGS_THEME_BLIZZARD or "Blizzard",
			L.SETTINGS_THEME_DARK or "Dark",
			L.SETTINGS_THEME_CUSTOM or "Custom",
		}
		values = { "blizzard", "dark", "custom" }
	end
	local themeDropdown = Components:CreateDropdown(
		tab,
		L.SETTINGS_THEME_DROPDOWN or "Theme",
		{
			labels = labels,
			values = values,
		},
		function(value)
			return currentTheme == value
		end,
		function(value)
			self:OnThemeChanged(value)
		end
	)
	local themeHelp = L.SETTINGS_THEME_DROPDOWN_DESC
		or "Choose the visual style for BetterFriendlist. ElvUI, EllesmereUI and MSUF require a UI reload."
	themeDropdown:SetTooltip(L.SETTINGS_THEME_DROPDOWN or "Theme", themeHelp)
	if IsLegacyReviewActive() then
		themeDropdown.BFL_Comparison = { { "theme", theme = true } }
	end
	table.insert(allFrames, themeDropdown)

	local AtrocitySkin = BFL:GetModule("AtrocitySkin")
	local noticeKey = AtrocitySkin and AtrocitySkin:GetThemeNoticeKey(currentTheme)
	if noticeKey then
		table.insert(allFrames, Components:CreateInstructionNotice(tab, L[noticeKey], L.SETTINGS_THEME_ATROCITY_STEPS))
	end

	local inputDialogs = Components:CreateCheckbox(tab, L.SETTINGS_BFL_INPUT_DIALOGS,
		DB:Get("useThemedDialogs", true), function(value) DB:Set("useThemedDialogs", value) end)
	inputDialogs:SetTooltip(L.SETTINGS_BFL_INPUT_DIALOGS, L.SETTINGS_BFL_INPUT_DIALOGS_DESC)
	table.insert(allFrames, inputDialogs)
	if IsDarkSkinThemeValue(currentTheme) or currentTheme == "elvui" or currentTheme == "ellesmereui" then
		local hideAvatar = Components:CreateCheckbox(tab, L.SETTINGS_THEME_HIDE_AVATAR,
			DB:Get("hideThemeAvatar", true), function(value) self:OnHideThemeAvatarChanged(value) end)
		hideAvatar:SetTooltip(L.SETTINGS_THEME_HIDE_AVATAR, L.SETTINGS_THEME_HIDE_AVATAR_DESC)
		table.insert(allFrames, hideAvatar)
	end

	local simpleMode = DB:Get("simpleMode", false)

	local function SetThemeSetting(theme, key, value)
		if ThemePalette and ThemePalette.SetThemeSetting then
			ThemePalette:SetThemeSetting(theme, key, value)
			ApplyThemeSettingsChanged(theme .. "-theme-setting")
		end
	end

	local function SetCustomColor(key, r, g, b, a)
		if ThemePalette and ThemePalette.SetCustomColor then
			ThemePalette:SetCustomColor(key, { r = r, g = g, b = b, a = a })
			ApplyThemeSettingsChanged("custom-theme-setting")
		end
	end

	local function ResetCustomColor(key)
		if ThemePalette and ThemePalette.SetCustomColor then
			ThemePalette:SetCustomColor(key, nil)
			ApplyThemeSettingsChanged("custom-theme-reset-color")
			self:RefreshThemeTab()
		end
	end

	local function RefreshBrokerTooltips()
		local Broker = BFL:GetModule("Broker")
		if Broker and Broker.RefreshTooltip then
			Broker:RefreshTooltip()
		end

		local GBroker = BFL:GetModule("GuildBroker")
		if GBroker and GBroker.RefreshTooltip then
			GBroker:RefreshTooltip()
		end
	end

	local function SetBrokerTooltipThemeSetting(theme, key, value)
		if ThemePalette and ThemePalette.SetBrokerTooltipThemeSetting then
			ThemePalette:SetBrokerTooltipThemeSetting(theme, key, value)
			RefreshBrokerTooltips()
		end
	end

	local function ResetBrokerTooltipThemeSettings(theme)
		if ThemePalette and ThemePalette.ResetBrokerTooltipThemeSettings then
			ThemePalette:ResetBrokerTooltipThemeSettings(theme)
			RefreshBrokerTooltips()
			self:RefreshThemeTab()
		end
	end

	local function GetThemeSettings(theme)
		if ThemePalette and ThemePalette.GetThemeSettings then
			return ThemePalette:GetThemeSettings(theme)
		end
		if theme == "custom" then
			return DB:Get("customThemeSettings", {})
		end
		return DB:Get("darkThemeSettings", {})
	end

	local function AddThemeSlider(theme, label, key, tooltip, minValue)
		local settings = GetThemeSettings(theme)
		local initialValue = settings[key]
		if initialValue == nil then
			initialValue = 0
		end
		local slider = Components:CreateSlider(tab, label, minValue or 0, 1, initialValue, FormatThemePercent, function(value)
			SetThemeSetting(theme, key, value)
		end)
		if slider.SetStep then
			slider:SetStep(0.01)
		end
		if slider.SetTooltip then
			slider:SetTooltip(label, tooltip)
		end
		if IsLegacyReviewActive() then
			slider.BFL_Comparison = { { key, theme = theme, paletteSettings = true } }
		end
		table.insert(allFrames, slider)
	end

	local function AddAvatarSlider(theme)
		if simpleMode or DB:Get("hideThemeAvatar", true) then
			return
		end
		AddThemeSlider(
			theme,
			L.SETTINGS_THEME_ARTWORK_VISIBILITY or "BetterFriendlist Avatar",
			"avatarVisibility",
			L.SETTINGS_THEME_ARTWORK_VISIBILITY_DESC,
			0
		)
	end

	local function AddCommonSkinSliders(theme)
		AddThemeSlider(theme, L.SETTINGS_THEME_WINDOW_OPACITY or "Window Opacity", "windowOpacity", L.SETTINGS_THEME_WINDOW_OPACITY_DESC, 0.15)
		AddThemeSlider(
			theme,
			L.SETTINGS_THEME_POPUP_OPACITY or "Popup & Tooltip Opacity",
			"popupOpacity",
			L.SETTINGS_THEME_POPUP_OPACITY_DESC,
			0.15
		)
		AddThemeSlider(
			theme,
			L.SETTINGS_THEME_LIST_OPACITY or "List & Inset Opacity",
			"listOpacity",
			L.SETTINGS_THEME_LIST_OPACITY_DESC,
			0.05
		)
		AddThemeSlider(
			theme,
			L.SETTINGS_THEME_CONTROL_OPACITY or "Control Opacity",
			"controlOpacity",
			L.SETTINGS_THEME_CONTROL_OPACITY_DESC,
			0.05
		)
		AddThemeSlider(theme, L.SETTINGS_THEME_HOVER_STRENGTH or "Hover Strength", "hoverStrength", L.SETTINGS_THEME_HOVER_STRENGTH_DESC)
		AddThemeSlider(
			theme,
			L.SETTINGS_THEME_SELECTION_STRENGTH or "Selection Strength",
			"selectionStrength",
			L.SETTINGS_THEME_SELECTION_STRENGTH_DESC
		)
		AddThemeSlider(theme, L.SETTINGS_THEME_BORDER_STRENGTH or "Border Strength", "borderStrength", L.SETTINGS_THEME_BORDER_STRENGTH_DESC)
		AddAvatarSlider(theme)
	end

	local function AddThemeColor(label, initialColor, callback, resetCallback, tooltip, key, custom)
		local picker = Components:CreateColorPicker(tab, label, initialColor, callback, {
			tooltipTitle = label,
			tooltipDesc = tooltip,
			resetCallback = resetCallback,
			resetTooltip = L.SETTINGS_THEME_RESET_COLOR_TOOLTIP or "Right-click to inherit this color from the Dark theme.",
		})
		if IsLegacyReviewActive() then
			picker.BFL_Comparison = { { key, theme = currentTheme, paletteSettings = not custom, paletteColors = custom } }
		end
		table.insert(allFrames, picker)
	end

	local function ToColor(array, fallback)
		local color = array or fallback
		if type(color) ~= "table" then
			return { r = 1, g = 1, b = 1, a = 1 }
		end
		return {
			r = color.r or color[1] or 1,
			g = color.g or color[2] or 1,
			b = color.b or color[3] or 1,
			a = color.a or color[4] or 1,
		}
	end

	local function AddBrokerTooltipSection(theme)
		if (theme ~= "dark" and theme ~= "custom") or not ThemePalette or not ThemePalette.GetBrokerTooltipThemeSettings then
			return
		end

		local settings = ThemePalette:GetBrokerTooltipThemeSettings(theme)
		local BrokerUtils = BFL.BrokerUtils
		local fallback = BrokerUtils and BrokerUtils.GetBrokerTooltipFallbackBackground
			and BrokerUtils.GetBrokerTooltipFallbackBackground(theme)
			or { r = 0, g = 0, b = 0, a = 0.85 }
		local initialColor = ToColor(settings.backgroundColor, fallback)
		local initialOpacity = settings.opacity
		if initialOpacity == nil then
			initialOpacity = initialColor.a or fallback.a or 1
		end
		initialColor.a = initialOpacity

		table.insert(allFrames, Components:CreateSpacer(tab))
		table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_THEME_BROKER_TOOLTIP_HEADER or "Broker Tooltips", "SETTINGS_THEME_BROKER_TOOLTIP_HEADER"))

		local brokerBackgroundPicker = Components:CreateColorPicker(
			tab,
			L.SETTINGS_THEME_BROKER_TOOLTIP_BACKGROUND or "Background Color",
			initialColor,
			function(r, g, b, a)
				SetBrokerTooltipThemeSetting(theme, "backgroundColor", { r = r, g = g, b = b, a = a })
			end,
			{
				tooltipTitle = L.SETTINGS_THEME_BROKER_TOOLTIP_BACKGROUND or "Background Color",
				tooltipDesc = L.SETTINGS_THEME_BROKER_TOOLTIP_BACKGROUND_DESC
					or "Overrides the background color for Friends and Guild Data Broker tooltips in the selected theme.",
			}
		)
		if IsLegacyReviewActive() then
			brokerBackgroundPicker.BFL_Comparison = { { "backgroundColor", theme = theme, brokerBackground = true } }
		end
		table.insert(allFrames, brokerBackgroundPicker)

		local brokerOpacitySlider = Components:CreateSlider(
			tab,
			L.SETTINGS_THEME_BROKER_TOOLTIP_OPACITY or "Broker Tooltip Opacity",
			0,
			1,
			initialOpacity,
			FormatThemePercent,
			function(value)
				SetBrokerTooltipThemeSetting(theme, "opacity", value)
			end
		)
		if brokerOpacitySlider.SetStep then
			brokerOpacitySlider:SetStep(0.01)
		end
		if brokerOpacitySlider.SetTooltip then
			brokerOpacitySlider:SetTooltip(
				L.SETTINGS_THEME_BROKER_TOOLTIP_OPACITY or "Broker Tooltip Opacity",
				L.SETTINGS_THEME_BROKER_TOOLTIP_OPACITY_DESC
					or "Overrides the background opacity for Friends and Guild Data Broker tooltips in the selected theme."
			)
		end
		if IsLegacyReviewActive() then
			brokerOpacitySlider.BFL_Comparison = { { "opacity", theme = theme, brokerBackground = true } }
		end
		table.insert(allFrames, brokerOpacitySlider)

		table.insert(
			allFrames,
			Components:CreateButtonRow(tab, L.SETTINGS_THEME_BROKER_TOOLTIP_RESET or "Reset Broker Tooltips", nil, function()
				ResetBrokerTooltipThemeSettings(theme)
			end)
		)
	end

	if currentTheme == "dark" then
		local darkSettings = GetThemeSettings("dark")
		table.insert(allFrames, Components:CreateSpacer(tab))
		table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_THEME_DARK_HEADER or "Dark Theme Settings", "SETTINGS_THEME_DARK_HEADER"))
		AddThemeColor(
			L.SETTINGS_THEME_ACCENT_COLOR or "Accent Color",
			darkSettings.accentColor,
			function(r, g, b, a)
				SetThemeSetting("dark", "accentColor", { r = r, g = g, b = b, a = a })
			end,
			nil,
			L.SETTINGS_THEME_ACCENT_COLOR_DESC or "Controls selected, hover, slider, and icon accents.",
			"accentColor"
		)
		AddCommonSkinSliders("dark")
		table.insert(
			allFrames,
			Components:CreateButtonRow(tab, L.SETTINGS_THEME_RESET_DARK or "Reset Dark Settings", nil, function()
				if ThemePalette and ThemePalette.ResetDarkSettings then
					ThemePalette:ResetDarkSettings()
					ApplyThemeSettingsChanged("reset-dark-theme")
					self:RefreshThemeTab()
				end
			end)
		)
	elseif currentTheme == "custom" then
		local defaults = BFL.DefaultSkinColors
		local resolvedColors = defaults or {}
		if ThemePalette and defaults then
			resolvedColors = {}
			ThemePalette:ApplyToColors(resolvedColors, defaults)
		end

		local customTheme = ThemePalette and ThemePalette:GetCustomTheme() or DB:Get("customTheme", {})
		local customMap = {
			{
				key = "backgroundColor",
				label = L.SETTINGS_THEME_CUSTOM_BACKGROUND or "Background",
				token = "panel",
				desc = L.SETTINGS_THEME_CUSTOM_BACKGROUND_DESC,
			},
			{
				key = "surfaceColor",
				label = L.SETTINGS_THEME_CUSTOM_SURFACE or "Surface",
				token = "panelSoft",
				desc = L.SETTINGS_THEME_CUSTOM_SURFACE_DESC,
			},
			{
				key = "insetColor",
				label = L.SETTINGS_THEME_CUSTOM_INSET or "Inset & List",
				token = "inset",
				desc = L.SETTINGS_THEME_CUSTOM_INSET_DESC,
			},
			{
				key = "controlColor",
				label = L.SETTINGS_THEME_CUSTOM_CONTROL or "Control",
				token = "control",
				desc = L.SETTINGS_THEME_CUSTOM_CONTROL_DESC,
			},
			{
				key = "borderColor",
				label = L.SETTINGS_THEME_CUSTOM_BORDER or "Border",
				token = "border",
				desc = L.SETTINGS_THEME_CUSTOM_BORDER_DESC,
			},
			{
				key = "accentColor",
				label = L.SETTINGS_THEME_CUSTOM_ACCENT or "Accent",
				token = "accent",
				desc = L.SETTINGS_THEME_CUSTOM_ACCENT_DESC,
			},
			{
				key = "textColor",
				label = L.SETTINGS_THEME_CUSTOM_TEXT or "Control Text",
				token = "text",
				desc = L.SETTINGS_THEME_CUSTOM_TEXT_DESC,
			},
			{
				key = "disabledTextColor",
				label = L.SETTINGS_THEME_CUSTOM_DISABLED_TEXT or "Disabled Text",
				token = "disabledText",
				desc = L.SETTINGS_THEME_CUSTOM_DISABLED_TEXT_DESC,
			},
			{
				key = "hoverColor",
				label = L.SETTINGS_THEME_CUSTOM_HOVER or "Hover",
				token = "rowHover",
				desc = L.SETTINGS_THEME_CUSTOM_HOVER_DESC,
			},
			{
				key = "selectedColor",
				label = L.SETTINGS_THEME_CUSTOM_SELECTED or "Selected & Pressed",
				token = "rowDown",
				desc = L.SETTINGS_THEME_CUSTOM_SELECTED_DESC,
			},
			{
				key = "scrollThumbColor",
				label = L.SETTINGS_THEME_CUSTOM_SCROLL_THUMB or "Scrollbar Thumb",
				token = "scrollThumb",
				desc = L.SETTINGS_THEME_CUSTOM_SCROLL_THUMB_DESC,
			},
			{
				key = "iconColor",
				label = L.SETTINGS_THEME_CUSTOM_ICON or "Icon Tint",
				token = "icon",
				desc = L.SETTINGS_THEME_CUSTOM_ICON_DESC,
			},
		}

		table.insert(allFrames, Components:CreateSpacer(tab))
		table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_THEME_CUSTOM_HEADER or "Custom Theme", "SETTINGS_THEME_CUSTOM_HEADER"))
		AddCommonSkinSliders("custom")
		for _, definition in ipairs(customMap) do
			local fallback = resolvedColors[definition.token] or (defaults and defaults[definition.token])
			local initialColor = customTheme[definition.key] or ToColor(fallback)
			AddThemeColor(definition.label, initialColor, function(r, g, b, a)
				SetCustomColor(definition.key, r, g, b, a)
			end, function()
				ResetCustomColor(definition.key)
			end, definition.desc, definition.key, true)
		end
		table.insert(
			allFrames,
			Components:CreateButtonRow(tab, L.SETTINGS_THEME_RESET_CUSTOM or "Reset Custom Theme", nil, function()
				if ThemePalette and ThemePalette.ResetCustomTheme then
					if ThemePalette.ResetCustomSettings then
						ThemePalette:ResetCustomSettings()
					end
					ThemePalette:ResetCustomTheme()
					ApplyThemeSettingsChanged("reset-custom-theme")
					self:RefreshThemeTab()
				end
			end)
		)
	end

	AddBrokerTooltipSection(currentTheme)

	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -5)
	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end

local function LegacyOrderOptions(entries, key)
	local order = {}
	local positions = { labels = {}, values = {} }
	for index, entry in ipairs(entries) do
		order[index] = entry[key]
		positions.labels[index], positions.values[index] = tostring(index), index
	end
	return order, { BFL_ComparisonChoices = positions }
end

function Settings:RefreshFriendTabsTab()
	local settingsFrame = Settings:GetLegacyFrame()
	if not settingsFrame or not Components then
		return
	end
	local content = settingsFrame.ContentScrollFrame.Content
	local tab = content and content.FriendTabsTab
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if not (tab and FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive()) then
		return
	end

	HideComponentList(tab)
	BeginControlBuild(tab)
	if tab.FriendTabSettingsHost then
		tab.FriendTabSettingsHost:Hide()
	end

	local allFrames = {}
	local entries = FriendsUI:GetFriendTabSettingsEntries()
	local review = IsLegacyReviewActive()
	local order, positionControl
	if review then order, positionControl = LegacyOrderOptions(entries, "id") end
	table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_FRIEND_TABS_ORDER or "Tab Order & Visibility", "SETTINGS_FRIEND_TABS_ORDER"))
	local sideDropdown = Components:CreateDropdown(tab, L.SETTINGS_MODERN_TAB_POSITION,
		{ labels = { L.SETTINGS_MODERN_TAB_POSITION_RIGHT, L.SETTINGS_MODERN_TAB_POSITION_LEFT }, values = { "right", "left" } },
		function(value) return FriendsUI:GetSideTabPosition() == value end,
		function(value) FriendsUI:SetSideTabPosition(value) end)
	sideDropdown:SetTooltip(L.SETTINGS_MODERN_TAB_POSITION, L.SETTINGS_MODERN_TAB_POSITION_DESC)
	sideDropdown.BFL_Comparison = { { "modernSideTabPosition", social = "friendTabs" } }
	table.insert(allFrames, sideDropdown)

	local visibleColumnX = -176
	local conditionalColumnX = -73
	local columns = BuildFrame("friend-tabs.columns", "Frame", nil, tab)
	columns:SetHeight(24)
	columns:SetPoint("LEFT", 12, 0)
	columns:SetPoint("RIGHT", -12, 0)
	columns.Visible = BuildRegion("friend-tabs.columns.Visible", columns, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlightSmall")
	columns.Visible:SetPoint("CENTER", columns, "RIGHT", visibleColumnX, 0)
	columns.Visible:SetWidth(72)
	columns.Visible:SetJustifyH("CENTER")
	columns.Visible:SetText(SHOW or ENABLE or "Show")
	columns.Conditional = BuildRegion("friend-tabs.columns.Conditional", columns, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlightSmall")
	columns.Conditional:SetPoint("CENTER", columns, "RIGHT", conditionalColumnX, 0)
	columns.Conditional:SetWidth(130)
	columns.Conditional:SetMaxLines(2)
	columns.Conditional:SetJustifyH("CENTER")
	columns.Conditional:SetText(L.SETTINGS_FRIEND_TABS_CONDITIONAL or "Conditional Visibility")
	columns.Divider = BuildRegion("friend-tabs.columns.Divider", columns, "Texture", nil, "BACKGROUND")
	columns.Divider:SetPoint("BOTTOMLEFT", columns, "BOTTOMLEFT", 0, 0)
	columns.Divider:SetPoint("BOTTOMRIGHT", columns, "BOTTOMRIGHT", 0, 0)
	columns.Divider:SetHeight(1)
	columns.Divider:SetColorTexture(0.36, 0.36, 0.36, 0.45)
	table.insert(allFrames, columns)

	local listItems = {}
	local dragState = {}

	local function SetCheckButtonText(check)
		if check.Text then
			check.Text:SetText("")
		end
		if check.SetText then
			check:SetText("")
		end
	end

	local function SetTooltip(owner, title, description)
		BindBuildScript(owner, "OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(title or "", 1, 0.82, 0)
			local text = type(description) == "function" and description() or description
			if type(text) == "string" and text ~= "" then
				BFL_Tooltip:AddLine(text, 0.85, 0.85, 0.85, true)
			end
			BFL_Tooltip:Show()
		end)
		BindBuildScript(owner, "OnLeave", function()
			BFL_Tooltip:Hide()
		end)
	end

	local function HideDragGhost()
		local ghost = BFL.GetDragGhost and BFL:GetDragGhost()
		if not ghost then
			return
		end
		ghost:Hide()
		ghost:SetScript("OnUpdate", nil)
		ghost:ClearAllPoints()
		if ghost.BFLFriendTabIcon then
			ghost.BFLFriendTabIcon:Hide()
		end
		if ghost.text then
			ghost.text:ClearAllPoints()
			ghost.text:SetPoint("CENTER", 3, 0)
		end
	end

	local function ShowDragGhost(row)
		local ghost = BFL.GetDragGhost and BFL:GetDragGhost()
		if not ghost then
			return
		end
		if not ghost.BFLFriendTabIcon then
			ghost.BFLFriendTabIcon = ghost:CreateTexture(nil, "OVERLAY")
			ghost.BFLFriendTabIcon:SetSize(28, 28)
		end
		ghost.BFLFriendTabIcon:ClearAllPoints()
		ghost.BFLFriendTabIcon:SetPoint("LEFT", ghost, "LEFT", 12, 0)
		FriendsUI:ApplyFriendTabIcon(ghost.BFLFriendTabIcon, row.sectionID, true)
		ghost.BFLFriendTabIcon:Show()

		local r, g, b = GetAccentColor(1, 0.82, 0)
		ghost.text:ClearAllPoints()
		ghost.text:SetPoint("LEFT", ghost.BFLFriendTabIcon, "RIGHT", 10, 0)
		ghost.text:SetText(row.Label:GetText() or "")
		ghost.text:SetTextColor(r, g, b)
		ghost.stripe:SetColorTexture(r, g, b)
		ghost:SetSize(math.max(210, ghost.text:GetStringWidth() + 82), row:GetHeight())
		ghost:Show()
		ghost:SetScript("OnUpdate", function(activeGhost)
			local cursorX, cursorY = GetCursorPosition()
			local scale = UIParent:GetEffectiveScale()
			activeGhost:ClearAllPoints()
			activeGhost:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cursorX / scale, cursorY / scale)
		end)
	end

	local function RefreshDropHighlights()
		for index, row in ipairs(listItems) do
			local highlighted = dragState.dropIndex == index
			row.Highlight:SetShown(highlighted)
			row.Highlight:SetAlpha(highlighted and 0.52 or 0.28)
		end
	end

	local function FinishDrag(row)
		row:SetScript("OnUpdate", nil)
		row:SetAlpha(1)
		HideDragGhost()
		local fromIndex = dragState.fromIndex
		local toIndex = dragState.dropIndex
		dragState.fromIndex = nil
		dragState.dropIndex = nil
		RefreshDropHighlights()
		if fromIndex and toIndex and fromIndex ~= toIndex then
			FriendsUI:MoveFriendTab(fromIndex, toIndex)
			self:RefreshFriendTabsTab()
			self:AdjustContentHeight(15)
		end
	end

	for index, entry in ipairs(entries) do
		local row = BuildFrame("friend-tabs.row", "Button", nil, tab)
		row:SetHeight(42)
		row:SetPoint("LEFT", 12, 0)
		row:SetPoint("RIGHT", -12, 0)
		row:RegisterForDrag("LeftButton")
		row.sectionID = entry.id
		row.orderIndex = index
		row.BFL_SearchLabels = { entry.label }

		row.Highlight = BuildRegion("friend-tabs.row.Highlight", row, "Texture", nil, "BACKGROUND")
		row.Highlight:SetAllPoints()
		row.Highlight:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
		row.Highlight:SetBlendMode("ADD")
		row.Highlight:SetAlpha(0.28)
		row.Highlight:Hide()
		row.Divider = BuildRegion("friend-tabs.row.Divider", row, "Texture", nil, "BACKGROUND")
		row.Divider:SetPoint("BOTTOMLEFT", 0, 0)
		row.Divider:SetPoint("BOTTOMRIGHT", 0, 0)
		row.Divider:SetHeight(1)
		row.Divider:SetColorTexture(0.22, 0.22, 0.22, 0.45)

		row.DragHandle = BuildRegion("friend-tabs.row.DragHandle", row, "FontString", nil, "ARTWORK", "BetterFriendlistFontDisableSmall")
		row.DragHandle:SetPoint("LEFT", 4, 0)
		row.DragHandle:SetWidth(18)
		row.DragHandle:SetText(":::")
		row.DragHandle:SetTextColor(0.55, 0.55, 0.55, 1)
		row.Order = BuildRegion("friend-tabs.row.Order", row, "FontString", nil, "ARTWORK", "BetterFriendlistFontDisableSmall")
		row.Order:SetPoint("LEFT", row.DragHandle, "RIGHT", 2, 0)
		row.Order:SetWidth(22)
		row.Order:SetJustifyH("RIGHT")
		row.Order:SetText(index)

		row.Icon = BuildRegion("friend-tabs.row.Icon", row, "Texture", nil, "ARTWORK")
		row.Icon:SetSize(30, 30)
		row.Icon:SetPoint("LEFT", row.Order, "RIGHT", 10, 0)
		FriendsUI:ApplyFriendTabIcon(row.Icon, entry.id, true)

		row.Label = BuildRegion("friend-tabs.row.Label", row, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlight")
		row.Label:SetPoint("LEFT", row.Icon, "RIGHT", 10, 0)
		row.Label:SetPoint("RIGHT", row, "RIGHT", visibleColumnX - 22, 0)
		row.Label:SetJustifyH("LEFT")
		row.Label:SetMaxLines(2)
		row.Label:SetText(entry.label or entry.id)

		row.VisibleCheck = BuildFrame("friend-tabs.row.VisibleCheck", "CheckButton", nil, row, "SettingsCheckboxTemplate")
		row.VisibleCheck:SetPoint("CENTER", row, "RIGHT", visibleColumnX, 0)
		SetCheckButtonText(row.VisibleCheck)
		row.VisibleCheck:SetChecked(FriendsUI:IsFriendTabVisible(entry.id))
		BindBuildScript(row.VisibleCheck, "OnClick", function(check)
			FriendsUI:SetFriendTabVisible(row.sectionID, check:GetChecked() == true)
			self:RefreshFriendTabsTab()
			self:AdjustContentHeight(15)
		end)
		SetTooltip(
			row.VisibleCheck,
			entry.label or entry.id,
			function()
				return FriendsUI:GetFriendTabAvailabilityReason(entry.id)
					or L.SETTINGS_FRIEND_TABS_VISIBILITY_DESC
					or "Show or hide this tab in the Modern Friendlist."
			end
		)

		local conditional = entry.id == "friend_requests" or entry.id == "quick_join"
		row.ConditionalCheck = BuildFrame("friend-tabs.row.ConditionalCheck", "CheckButton", nil, row, "SettingsCheckboxTemplate")
		row.ConditionalCheck:SetPoint("CENTER", row, "RIGHT", conditionalColumnX, 0)
		SetCheckButtonText(row.ConditionalCheck)
		row.ConditionalCheck:SetShown(conditional)
		if review then
			row.BFL_SettingSlotCount = conditional and 3 or 2
			row.BFL_SettingSlotRects = { row.VisibleCheck, row.Label }
			row.BFL_SettingsExactSlots = true
			row.BFL_SettingDescriptions = { L.SETTINGS_FRIEND_TABS_VISIBILITY_DESC, L.SETTINGS_FRIEND_TABS_ORDER_DESC }
			row.BFL_SearchLabels[2] = L.SETTINGS_FRIEND_TABS_ORDER
			row.BFL_Comparison = {
				{ "visibility", tab = entry.id, binary = true, social = "friendTabs", identity = entry.id },
				{ "friendTabOrder", order = order, orderFrom = index, control = positionControl, social = "friendTabs", identity = entry.id },
			}
		end
		if conditional then
			local visible = FriendsUI:IsFriendTabVisible(entry.id)
			row.ConditionalCheck:SetChecked(FriendsUI:IsFriendTabPopulatedOnly(entry.id))
			row.ConditionalCheck:SetEnabled(visible)
			row.ConditionalCheck:SetAlpha(visible and 1 or 0.42)
			BindBuildScript(row.ConditionalCheck, "OnClick", function(check)
				FriendsUI:SetFriendTabPopulatedOnly(row.sectionID, check:GetChecked() == true)
			end)
			local key = entry.id == "friend_requests"
					and "SETTINGS_FRIEND_TABS_REQUESTS_POPULATED_ONLY"
				or "SETTINGS_FRIEND_TABS_QUICK_JOIN_POPULATED_ONLY"
			row.BFL_SearchLabels[#row.BFL_SearchLabels + 1] = L[key]
			if review then
				row.BFL_SettingDescriptions[3] = L[key .. "_DESC"]
				row.BFL_SettingSlotRects[3] = row.ConditionalCheck
				row.BFL_Comparison[3] = { "conditional", tab = entry.id, binary = true, social = "friendTabs", identity = entry.id }
			end
			SetTooltip(row.ConditionalCheck, L[key], L[key .. "_DESC"])
		end

		BindBuildScript(row, "OnDragStart", function()
			dragState.fromIndex = row.orderIndex
			dragState.dropIndex = row.orderIndex
			row:SetAlpha(0.18)
			ShowDragGhost(row)
			row:SetScript("OnUpdate", function()
				local dropIndex
				for targetIndex, target in ipairs(listItems) do
					if target:IsShown() and BFL:IsRegionMouseOver(target) then
						dropIndex = targetIndex
						break
					end
				end
				if dropIndex ~= dragState.dropIndex then
					dragState.dropIndex = dropIndex
					RefreshDropHighlights()
				end
			end)
			RefreshDropHighlights()
		end)
		BindBuildScript(row, "OnDragStop", function()
			FinishDrag(row)
		end)

		listItems[#listItems + 1] = row
		allFrames[#allFrames + 1] = row
	end

	if #entries == 0 then
		allFrames[#allFrames + 1] = Components:CreateLabel(
			tab,
			L.SETTINGS_FRIEND_TABS_ORDER_EMPTY or "No Friend tabs are available."
		)
	end

	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -5)
	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end

local function CenterNumericInput(editBox)
	editBox:SetTextInsets(6, 6, 0, 0)
	editBox:SetJustifyH("CENTER")
end

local function OpenLegacyFriendTagEditor(tagId)
	local Editor = BFL:GetWindow("FriendTagEditor")
	if Editor then
		Editor:Show(tagId)
		return true
	end
	return false
end

function Settings:RefreshContactMemoryTab()
	local settingsFrame = Settings:GetLegacyFrame()
	if not settingsFrame or not Components then
		return
	end

	local tab = self:GetContactMemoryTabHost()
	if not tab then
		return
	end

	HideComponentList(tab)
	BeginControlBuild(tab)

	local allFrames = {}
	local contactMemory = BFL:GetModule("ContactMemory")
	local contactMemoryDB = BetterFriendlistDB and BetterFriendlistDB.contactMemory
	local contactMemoryEnabled = false
	if contactMemory and contactMemory.GetEnabledSetting then
		contactMemoryEnabled = contactMemory:GetEnabledSetting() == true
	elseif type(contactMemoryDB) == "table" then
		contactMemoryEnabled = contactMemoryDB.enabled == true
	end

	local function RefreshContactMemorySettings()
		if BFL.ForceRefreshFriendsList then
			BFL:ForceRefreshFriendsList()
		end
		self:RefreshContactMemoryTab()
	end

	table.insert(allFrames, Components:CreateHeader(tab, L.CONTACT_MEMORY_TITLE or "Private Notes", "CONTACT_MEMORY_TITLE"))
	table.insert(
		allFrames,
		Components:CreateLabel(
			tab,
			L.CONTACT_MEMORY_SETTINGS_ENABLE_DESC or "Adds local private notes for friends and ignored players.",
			true,
			{ r = 0.75, g = 0.75, b = 0.75, a = 1 }
		)
	)

	local contactMemoryToggle = Components:CreateCheckbox(tab, {
		label = L.CONTACT_MEMORY_SETTINGS_ENABLE or "Private Notes",
		initialValue = contactMemoryEnabled,
		callback = function(checked)
			if contactMemory and contactMemory.SetEnabled then
				contactMemory:SetEnabled(checked == true)
			else
				if type(BetterFriendlistDB.contactMemory) ~= "table" then
					BetterFriendlistDB.contactMemory = {}
				end
				BetterFriendlistDB.contactMemory.enabled = checked == true
				BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
			end
			RefreshContactMemorySettings()
		end,
		tooltipTitle = L.CONTACT_MEMORY_SETTINGS_ENABLE or "Private Notes",
		tooltipDesc = L.CONTACT_MEMORY_SETTINGS_ENABLE_DESC or "Adds local private notes for friends and ignored players.",
	})
	table.insert(allFrames, contactMemoryToggle)

	local detailsDisabled = contactMemoryEnabled ~= true
	local function GetContactMemorySetting(key, defaultValue)
		if contactMemory and contactMemory.GetSetting then
			return contactMemory:GetSetting(key, defaultValue)
		end
		if type(contactMemoryDB) == "table" and type(contactMemoryDB.settings) == "table" then
			local value = contactMemoryDB.settings[key]
			if value ~= nil then
				return value
			end
		end
		return defaultValue
	end
	local function SetContactMemorySetting(key, value)
		if contactMemory and contactMemory.SetSetting then
			contactMemory:SetSetting(key, value == true)
			return
		end
		if type(BetterFriendlistDB.contactMemory) ~= "table" then
			BetterFriendlistDB.contactMemory = {}
		end
		if type(BetterFriendlistDB.contactMemory.settings) ~= "table" then
			BetterFriendlistDB.contactMemory.settings = {}
		end
		BetterFriendlistDB.contactMemory.settings[key] = value == true
		BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
		if BFL.ForceRefreshFriendsList then
			BFL:ForceRefreshFriendsList()
		end
	end

	table.insert(allFrames, Components:CreateSpacer(tab))

	local contactMemoryTooltipToggle = Components:CreateCheckbox(tab, {
		label = L.CONTACT_MEMORY_SETTINGS_TOOLTIPS or "Show in Tooltips",
		initialValue = GetContactMemorySetting("showTooltipSection", true) == true,
		disabled = detailsDisabled,
		callback = function(checked)
			SetContactMemorySetting("showTooltipSection", checked == true)
		end,
		tooltipTitle = L.CONTACT_MEMORY_SETTINGS_TOOLTIPS or "Show in Tooltips",
		tooltipDesc = L.CONTACT_MEMORY_SETTINGS_TOOLTIPS_DESC
			or "Show private notes in supported friend and ignore tooltips.",
	})
	table.insert(allFrames, contactMemoryTooltipToggle)
	RegisterLegacySection(self, "privateNotesTooltips", contactMemoryTooltipToggle)

	local contactMemoryStreamerToggle = Components:CreateCheckbox(tab, {
		label = L.CONTACT_MEMORY_SETTINGS_HIDE_STREAMER or "Hide in Streamer Mode",
		initialValue = GetContactMemorySetting("hideInStreamerMode", true) == true,
		disabled = detailsDisabled,
		callback = function(checked)
			SetContactMemorySetting("hideInStreamerMode", checked == true)
		end,
		tooltipTitle = L.CONTACT_MEMORY_SETTINGS_HIDE_STREAMER or "Hide in Streamer Mode",
		tooltipDesc = L.CONTACT_MEMORY_SETTINGS_HIDE_STREAMER_DESC
			or "Hide private notes while Streamer Mode is active.",
	})
	table.insert(allFrames, contactMemoryStreamerToggle)

	local KnownCharacters = BFL:GetModule("KnownCharacters")
	if KnownCharacters then
		KnownCharacters:RegisterLegacyControls(tab, Components, allFrames)
	end

	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -5)
	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end

local function GetLegacyFontOptions()
	local names = BFL.FontManager:GetFontNames()
	local paths = {}
	for index, name in ipairs(names) do
		paths[index] = BFL.FontManager:ResolveFontPath(name)
	end
	return { labels = names, values = names, fontPaths = paths, useCheckboxes = true }
end

function Settings:RefreshFriendTagsTab()
	local settingsFrame = Settings:GetLegacyFrame()
	if not settingsFrame or not Components then
		return
	end

	local tab = self:GetFriendTagsTabHost()
	if not tab then
		return
	end

	local DB = GetDB()
	local FriendTags = BFL:GetModule("FriendTags")
	if not DB or not FriendTags then
		return
	end

	HideComponentList(tab)
	BeginControlBuild(tab)

	local allFrames = {}
	local reviewingTags = IsLegacyReviewActive()
	local function RefreshFriendTagRuntime()
		if BFL.ScheduleFriendsListRefresh then
			BFL:ScheduleFriendsListRefresh("friend-tag-settings", 0.05)
		elseif BFL.ForceRefreshFriendsList then
			BFL:ForceRefreshFriendsList()
		end
	end
	local function RefreshFriendTagsSettings()
		RefreshFriendTagRuntime()
		self:RefreshFriendTagsTab()
	end
	local fontOptions = GetLegacyFontOptions()
	local friendTagSettingsAdapter = {
		Get = function(_, key, default)
			return FriendTags:GetSetting(key, default)
		end,
		Set = function(_, key, value)
			FriendTags:SetSetting(key, value)
		end,
	}

	table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_TAB_FRIEND_TAGS or "Friend Tags", "SETTINGS_TAB_FRIEND_TAGS"))
	table.insert(
		allFrames,
		Components:CreateLabel(
			tab,
			L.FRIEND_TAGS_SETTINGS_DESC
				or "Configure Blizzard-compatible friend tags, custom tags, and compact contact chips.",
			true,
			{ r = 0.75, g = 0.75, b = 0.75, a = 1 }
		)
	)

	if reviewingTags then
		table.insert(allFrames, Components:CreateSpacer(tab, 6))
	end
	local enableTags = Components:CreateCheckbox(tab, {
		label = L.FRIEND_TAGS_ENABLE or "Enable Friend Tags",
		initialValue = FriendTags:GetSetting("enabled", true) ~= false,
		callback = function(val)
			FriendTags:SetSetting("enabled", val == true, RefreshFriendTagsSettings)
		end,
		tooltipTitle = L.FRIEND_TAGS_ENABLE or "Enable Friend Tags",
		tooltipDesc = L.FRIEND_TAGS_ENABLE_DESC or "Adds Blizzard-compatible and custom tags for friends.",
	})
	table.insert(allFrames, enableTags)
	if reviewingTags then
		table.insert(allFrames, Components:CreateSpacer(tab, 6))
	end
	local editorButton = Components:CreateButton(tab, L.FRIEND_TAGS_EDITOR_OPEN or "Open Tag Editor", function()
		OpenLegacyFriendTagEditor()
	end, L.FRIEND_TAGS_EDITOR_DESC or "Customize labels, icons, colors, visibility, and custom tags.")
	editorButton:SetWidth(260)
	if reviewingTags then
		editorButton:SetHeight(30)
	end
	table.insert(allFrames, editorButton)

	table.insert(allFrames, Components:CreateSpacer(tab))
	local visibilityHeader = Components:CreateHeader(tab, L.FRIEND_TAGS_SETTINGS_VISIBILITY or "Visibility", "FRIEND_TAGS_SETTINGS_VISIBILITY")
	RegisterLegacySection(self, "friendTagsVisibility", visibilityHeader)
	table.insert(allFrames, visibilityHeader)

	table.insert(allFrames, Components:CreateDoubleCheckbox(tab, {
		label = L.FRIEND_TAGS_SHOW_ROW_CHIPS or "Show Row Chips",
		initialValue = FriendTags:GetSetting("showRowChips", true) ~= false,
		callback = function(val)
			FriendTags:SetSetting("showRowChips", val == true, RefreshFriendTagsSettings)
		end,
		tooltipTitle = L.FRIEND_TAGS_SHOW_ROW_CHIPS or "Show Row Chips",
		tooltipDesc = L.FRIEND_TAGS_SHOW_ROW_CHIPS_DESC or "Show compact tag chips below friend rows.",
	}, {
		label = L.FRIEND_TAGS_SHOW_TOOLTIP_CHIPS or "Show Tooltip Chips",
		initialValue = FriendTags:GetSetting("showTooltipChips", true) ~= false,
		callback = function(val)
			FriendTags:SetSetting("showTooltipChips", val == true, RefreshFriendTagsSettings)
		end,
		tooltipTitle = L.FRIEND_TAGS_SHOW_TOOLTIP_CHIPS or "Show Tooltip Chips",
		tooltipDesc = L.FRIEND_TAGS_SHOW_TOOLTIP_CHIPS_DESC or "Show tags in BetterFriendlist tooltips.",
	}))

	table.insert(allFrames, Components:CreateDoubleCheckbox(tab, {
		label = L.FRIEND_TAGS_SHOW_BROKER_CHIPS or "Show Broker Chips",
		initialValue = FriendTags:GetSetting("showBrokerChips", true) ~= false,
		callback = function(val)
			FriendTags:SetSetting("showBrokerChips", val == true, RefreshFriendTagsSettings)
		end,
		tooltipTitle = L.FRIEND_TAGS_SHOW_BROKER_CHIPS or "Show Broker Chips",
		tooltipDesc = L.FRIEND_TAGS_SHOW_BROKER_CHIPS_DESC or "Show tags in the Data Broker tooltip.",
	}, {
		label = L.FRIEND_TAGS_STREAMER_MODE or "Show in Streamer Mode",
		initialValue = FriendTags:GetSetting("showTagsInStreamerMode", false) == true,
		callback = function(val)
			FriendTags:SetSetting("showTagsInStreamerMode", val == true, RefreshFriendTagsSettings)
		end,
		tooltipTitle = L.FRIEND_TAGS_STREAMER_MODE or "Show in Streamer Mode",
		tooltipDesc = L.FRIEND_TAGS_STREAMER_MODE_DESC or "Allow friend tags while Streamer Mode is active.",
	}))

	table.insert(allFrames, Components:CreateDoubleCheckbox(tab, {
		label = L.FRIEND_TAGS_FULL_WIDTH_ROWS or "Full-width Tag Rows",
		initialValue = FriendTags:GetSetting("fullWidthTagRows", false) == true,
		callback = function(val)
			FriendTags:SetSetting("fullWidthTagRows", val == true, RefreshFriendTagRuntime)
		end,
		tooltipTitle = L.FRIEND_TAGS_FULL_WIDTH_ROWS or "Full-width Tag Rows",
		tooltipDesc = L.FRIEND_TAGS_FULL_WIDTH_ROWS_DESC
			or "Tags appear below the friend text. Use the full row width so more tag chips fit before wrapping.",
	}, nil))

	local compactOptions = {
		labels = {
			L.FRIEND_TAGS_COMPACT_HIDDEN or "Hidden",
			L.FRIEND_TAGS_COMPACT_ICON_ONLY or "Icons Only",
			L.FRIEND_TAGS_COMPACT_CHIP_LINE or "Chip Line",
		},
		values = { "hidden", "icon_only", "chip_line" },
	}
	local compactDropdown = Components:CreateDropdown(
		tab,
		L.FRIEND_TAGS_SETTINGS_COMPACT_MODE or "Compact Row Mode",
		compactOptions,
		function(value)
			return FriendTags:GetSetting("compactRowMode", "icon_only") == value
		end,
		function(value)
			FriendTags:SetSetting("compactRowMode", value, RefreshFriendTagsSettings)
		end
	)
	if compactDropdown.SetTooltip then
		compactDropdown:SetTooltip(
			L.FRIEND_TAGS_SETTINGS_COMPACT_MODE or "Compact Row Mode",
			L.FRIEND_TAGS_SETTINGS_COMPACT_MODE_DESC or "Choose how tags are shown when BetterFriendlist uses compact rows."
		)
	end
	table.insert(allFrames, compactDropdown)
	RegisterLegacySection(self, "friendTagsCompact", compactDropdown)

	table.insert(allFrames, Components:CreateSlider(tab, L.FRIEND_TAGS_MAX_ROW_CHIPS or "Max Row Chips", 1, 20,
		FriendTags:GetSetting("maxRowChips", 3), function(value)
			return tostring(math.floor((tonumber(value) or 0) + 0.5))
		end, function(value)
			FriendTags:SetSetting("maxRowChips", math.floor((tonumber(value) or 3) + 0.5), RefreshFriendTagRuntime)
		end))

	table.insert(allFrames, Components:CreateSlider(tab, L.FRIEND_TAGS_CHIPS_PER_LINE or "Chips per Line", 1, 20,
		FriendTags:GetSetting("chipsPerLine", 3), function(value)
			return tostring(math.floor((tonumber(value) or 0) + 0.5))
		end, function(value)
			FriendTags:SetSetting("chipsPerLine", math.floor((tonumber(value) or 3) + 0.5), RefreshFriendTagRuntime)
		end))

	table.insert(allFrames, Components:CreateSlider(tab, L.FRIEND_TAGS_CHIP_ICON_SIZE or "Chip / Icon Size", 8, 24,
		FriendTags:GetSetting("chipIconSize", 11), function(value)
			return tostring(math.floor((tonumber(value) or 0) + 0.5))
		end, function(value)
			FriendTags:SetSetting("chipIconSize", math.floor((tonumber(value) or 11) + 0.5), RefreshFriendTagRuntime)
		end))

	local currentChipFont = FriendTags:GetSetting("chipFont", "Friz Quadrata TT")
	local chipFontDropdown
	chipFontDropdown = Components:CreateDropdown(
		tab,
		L.SETTINGS_FONT or "Font:",
		fontOptions,
		function(value)
			return value == currentChipFont
		end,
		function(value)
			currentChipFont = value
			FriendTags:SetSetting("chipFont", value, RefreshFriendTagRuntime)
			if chipFontDropdown.DropDown then
				BFL.SetDropdownText(chipFontDropdown.DropDown, value)
			end
		end
	)
	if chipFontDropdown.SetTooltip then
		chipFontDropdown:SetTooltip(L.SETTINGS_FONT or "Font:", L.SETTINGS_FONT_TOOLTIP or "Choose a font.")
	end
	table.insert(allFrames, chipFontDropdown)

	table.insert(allFrames, Components:CreateSlider(tab, L.FRIEND_TAGS_CHIP_FONT_SIZE or "Chip Font Size", 8, 24,
		FriendTags:GetSetting("chipFontSize", 10), function(value)
			return tostring(math.floor((tonumber(value) or 0) + 0.5))
		end, function(value)
			FriendTags:SetSetting("chipFontSize", math.floor((tonumber(value) or 10) + 0.5), RefreshFriendTagRuntime)
		end))

	table.insert(allFrames, CreateFontFlagsDropdown(
		tab,
		friendTagSettingsAdapter,
		"chipFontFlags",
		nil,
		nil,
		"SLUG"
	))

	table.insert(allFrames, Components:CreateSlider(tab, L.FRIEND_TAGS_MAX_TOOLTIP_CHIPS or "Max Tooltip Chips", 1, 20,
		FriendTags:GetSetting("maxTooltipChips", 8), function(value)
			return tostring(math.floor((tonumber(value) or 0) + 0.5))
		end, function(value)
			FriendTags:SetSetting("maxTooltipChips", math.floor((tonumber(value) or 8) + 0.5), RefreshFriendTagRuntime)
		end))

	table.insert(allFrames, Components:CreateSpacer(tab))
	table.insert(allFrames, Components:CreateHeader(tab, L.FRIEND_TAGS_SETTINGS_SEARCH or "Search & Menus", "FRIEND_TAGS_SETTINGS_SEARCH"))
	table.insert(allFrames, Components:CreateDoubleCheckbox(tab, {
		label = L.FRIEND_TAGS_SEARCH_BLIZZARD or "Search Blizzard Tags",
		initialValue = FriendTags:GetSetting("includeBlizzardTagsInSearch", true) ~= false,
		callback = function(val)
			FriendTags:SetSetting("includeBlizzardTagsInSearch", val == true, RefreshFriendTagsSettings)
		end,
		tooltipTitle = L.FRIEND_TAGS_SEARCH_BLIZZARD or "Search Blizzard Tags",
		tooltipDesc = L.FRIEND_TAGS_SEARCH_BLIZZARD_DESC or "Include Blizzard-compatible tags in friend search.",
	}, {
		label = L.FRIEND_TAGS_SEARCH_CUSTOM or "Search Custom Tags",
		initialValue = FriendTags:GetSetting("includeCustomTagsInSearch", true) ~= false,
		callback = function(val)
			FriendTags:SetSetting("includeCustomTagsInSearch", val == true, RefreshFriendTagsSettings)
		end,
		tooltipTitle = L.FRIEND_TAGS_SEARCH_CUSTOM or "Search Custom Tags",
		tooltipDesc = L.FRIEND_TAGS_SEARCH_CUSTOM_DESC or "Include custom tags in friend search.",
	}))

	table.insert(allFrames, Components:CreateDoubleCheckbox(tab, {
		label = L.FRIEND_TAGS_SHOW_MENU_COUNTS or "Show Menu Counts",
		initialValue = FriendTags:GetSetting("showMenuTagCounts", true) ~= false,
		callback = function(val)
			FriendTags:SetSetting("showMenuTagCounts", val == true, RefreshFriendTagsSettings)
		end,
		tooltipTitle = L.FRIEND_TAGS_SHOW_MENU_COUNTS or "Show Menu Counts",
		tooltipDesc = L.FRIEND_TAGS_SHOW_MENU_COUNTS_DESC or "Show assigned tag counts in supported context menus.",
	}, nil))

	table.insert(allFrames, Components:CreateSpacer(tab))
	table.insert(allFrames, Components:CreateHeader(tab, L.FRIEND_TAGS_SETTINGS_GROUPS or "Dynamic Tag Groups", "FRIEND_TAGS_SETTINGS_GROUPS"))
	table.insert(allFrames, Components:CreateDoubleCheckbox(tab, {
		label = L.FRIEND_TAGS_SETTINGS_DYNAMIC_GROUPS or "Show Dynamic Tag Groups",
		initialValue = FriendTags:GetSetting("enableDynamicTagGroups", false) == true,
		callback = function(val)
			FriendTags:SetSetting("enableDynamicTagGroups", val == true, RefreshFriendTagsSettings)
		end,
		tooltipTitle = L.FRIEND_TAGS_SETTINGS_DYNAMIC_GROUPS or "Show Dynamic Tag Groups",
		tooltipDesc = L.FRIEND_TAGS_SETTINGS_DYNAMIC_GROUPS_DESC
			or "Add virtual groups for assigned tags without writing those groups to Blizzard notes.",
	}, {
		label = L.FRIEND_TAGS_HIDE_DYNAMIC_GROUP_TAG or "Hide Group Tag Chip",
		initialValue = FriendTags:GetSetting("hideDynamicGroupTagChip", false) == true,
		callback = function(val)
			FriendTags:SetSetting("hideDynamicGroupTagChip", val == true, RefreshFriendTagsSettings)
		end,
		tooltipTitle = L.FRIEND_TAGS_HIDE_DYNAMIC_GROUP_TAG or "Hide Group Tag Chip",
		tooltipDesc = L.FRIEND_TAGS_HIDE_DYNAMIC_GROUP_TAG_DESC
			or "Hide only the tag chip that forms the current dynamic tag group.",
	}))
	table.insert(allFrames, Components:CreateDoubleCheckbox(tab, {
		label = L.FRIEND_TAGS_HIDE_ALL_DYNAMIC_GROUP_TAGS or "Hide All Tags in Dynamic Groups",
		initialValue = FriendTags:GetSetting("hideAllDynamicGroupTagChips", false) == true,
		callback = function(val)
			FriendTags:SetSetting("hideAllDynamicGroupTagChips", val == true, RefreshFriendTagsSettings)
		end,
		tooltipTitle = L.FRIEND_TAGS_HIDE_ALL_DYNAMIC_GROUP_TAGS or "Hide All Tags in Dynamic Groups",
		tooltipDesc = L.FRIEND_TAGS_HIDE_ALL_DYNAMIC_GROUP_TAGS_DESC
			or "Hide every tag chip on rows inside dynamic tag groups.",
	}, nil))
	table.insert(allFrames, Components:CreateDoubleCheckbox(tab, {
		label = L.FRIEND_TAGS_PRIORITIZE_DYNAMIC_GROUPS,
		initialValue = FriendTags:GetSetting("prioritizeDynamicTagGroups", false) == true,
		disabled = DB:Get("highestGroupOnly", false),
		callback = function(val)
			FriendTags:SetSetting("prioritizeDynamicTagGroups", val == true, RefreshFriendTagsSettings)
		end,
		tooltipTitle = L.FRIEND_TAGS_PRIORITIZE_DYNAMIC_GROUPS,
		tooltipDesc = L.FRIEND_TAGS_PRIORITIZE_DYNAMIC_GROUPS_DESC,
	}, nil))

	local groupFilter = Components:CreateDropdown(tab, L.FRIEND_TAGS_DYNAMIC_GROUP_FILTER, {
		labels = { L.FRIEND_TAGS_DYNAMIC_GROUP_FILTER_ALL, L.FRIEND_TAGS_DYNAMIC_GROUP_FILTER_SAME_FLAVOR },
		values = { "all", "same_flavor_online" },
	}, function(value)
		return FriendTags:GetSetting("dynamicTagGroupFilter", "all") == value
	end, function(value)
		FriendTags:SetSetting("dynamicTagGroupFilter", value, RefreshFriendTagsSettings)
	end)
	if not FriendTags:GetSetting("enableDynamicTagGroups", false) then DisableLegacyDropdown(groupFilter) end
	groupFilter:SetTooltip(L.FRIEND_TAGS_DYNAMIC_GROUP_FILTER, L.FRIEND_TAGS_DYNAMIC_GROUP_FILTER_DESC)
	table.insert(allFrames, groupFilter)

	local headerStyleDropdown = Components:CreateDropdown(
		tab,
		L.FRIEND_TAGS_DYNAMIC_GROUP_HEADER_STYLE,
		{
			labels = {
				L.FRIEND_TAGS_DYNAMIC_GROUP_HEADER_STANDARD,
				L.FRIEND_TAGS_DYNAMIC_GROUP_HEADER_TEXT_COLOR,
				L.FRIEND_TAGS_DYNAMIC_GROUP_HEADER_CHIP,
			},
			values = { "standard", "text_color", "chip" },
		},
		function(value)
			return FriendTags:GetSetting("dynamicTagGroupHeaderStyle", "standard") == value
		end,
		function(value)
			FriendTags:SetSetting("dynamicTagGroupHeaderStyle", value, RefreshFriendTagsSettings)
		end
	)
	if headerStyleDropdown.SetTooltip then
		headerStyleDropdown:SetTooltip(
			L.FRIEND_TAGS_DYNAMIC_GROUP_HEADER_STYLE,
			L.FRIEND_TAGS_DYNAMIC_GROUP_HEADER_STYLE_DESC
		)
	end
	table.insert(allFrames, headerStyleDropdown)

	local pendingAssignments = FriendTags:GetLocalBlizzardTagAssignmentCount()
	if FriendTags:AreBlizzardTagsEnabled() and pendingAssignments > 0 then
		table.insert(allFrames, Components:CreateSpacer(tab))
		table.insert(
			allFrames,
			Components:CreateHeader(
				tab,
				string.format("%s (%d)", L.FRIEND_TAGS_SYNC_LOCAL_TITLE or "Sync Local Blizzard-compatible Tags", pendingAssignments)
			)
		)
		table.insert(
			allFrames,
			Components:CreateLabel(
				tab,
				L.FRIEND_TAGS_SYNC_LOCAL_DESC
					or "Moves locally stored Blizzard-compatible tag selections to Blizzard's native tag storage.",
				true,
				{ r = 0.75, g = 0.75, b = 0.75, a = 1 }
			)
		)
		local handoffButton = Components:CreateButton(
			tab,
			L.FRIEND_TAGS_SYNC_LOCAL_BUTTON or "Sync Known Friends",
			function()
				FriendTags:HandoffKnownLocalBlizzardTags(RefreshFriendTagsSettings)
			end,
			L.FRIEND_TAGS_SYNC_LOCAL_DESC
				or "Moves locally stored Blizzard-compatible tag selections to Blizzard's native tag storage."
		)
		handoffButton:SetWidth(260)
		table.insert(allFrames, handoffButton)
	end

	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -5)
	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end

function Settings:RefreshGuildTab()
	local settingsFrame = Settings:GetLegacyFrame()
	if not settingsFrame or not Components then
		return
	end

	local content = settingsFrame.ContentScrollFrame.Content
	if not content or not content.GuildTab then
		return
	end

	local tab = content.GuildTab
	local DB = GetDB()
	if not DB then
		return
	end

	HideComponentList(tab)
	BeginControlBuild(tab)

	local allFrames = {}
	local capability = BFL.GetGuildTabCapability and BFL:GetGuildTabCapability() or {}
	local guildControlsDisabled = capability.canShowSetting == false

	local function RefreshGuildFrame()
		local GuildFrame = BFL:GetModule("GuildFrame")
		if GuildFrame then
			if GuildFrame.EnsureEnabled then
				GuildFrame:EnsureEnabled()
			end
			if GuildFrame.RefreshSettings then
				GuildFrame:RefreshSettings()
				return
			end
			if GuildFrame.RefreshHeaderControls then
				GuildFrame:RefreshHeaderControls()
			end
			if GuildFrame.Refresh then
				GuildFrame:Refresh()
			end
		end
	end

	table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_TAB_GUILD or GUILD or "Guild", "SETTINGS_TAB_GUILD"))
	table.insert(
		allFrames,
		Components:CreateLabel(
			tab,
			L.SETTINGS_GUILD_DESC
				or "Configure the beta Guild roster tab. The tab is only available while Beta Features are enabled.",
			true,
			{ r = 0.75, g = 0.75, b = 0.75, a = 1 }
		)
	)

	local enableGuildTab = Components:CreateCheckbox(tab, {
		label = L.SETTINGS_ENABLE_GUILD_TAB or "Enable Guild Tab",
		initialValue = DB:Get("enableGuildTab", false),
		callback = function(val)
			self:OnEnableGuildTabChanged(val)
		end,
		disabled = guildControlsDisabled,
		tooltipTitle = L.SETTINGS_ENABLE_GUILD_TAB or "Enable Guild Tab",
		tooltipDesc = L.SETTINGS_ENABLE_GUILD_TAB_DESC
			or "Shows the beta Guild roster tab with roster actions backed by the supported guild APIs.",
	})
	table.insert(allFrames, enableGuildTab)

	table.insert(allFrames, Components:CreateSpacer(tab))
	table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_GUILD_ROSTER_HEADER or "Roster Defaults", "SETTINGS_GUILD_ROSTER_HEADER"))

	local filterOptions = {
		labels = {
			L.GUILD_FILTER_ONLINE or "Online",
			L.GUILD_FILTER_ALL or "All",
			L.GUILD_FILTER_OFFLINE or "Offline",
		},
		values = { "online", "all", "offline" },
	}
	local filterDropdown = Components:CreateDropdown(
		tab,
		L.SETTINGS_GUILD_DEFAULT_FILTER or "Default Filter",
		filterOptions,
		function(val)
			return DB:Get("guildTabFilterMode", "online") == val
		end,
		function(val)
			self:OnGuildFilterModeChanged(val)
		end
	)
	if filterDropdown.SetTooltip then
		filterDropdown:SetTooltip(
			L.SETTINGS_GUILD_DEFAULT_FILTER or "Default Filter",
			L.SETTINGS_GUILD_DEFAULT_FILTER_DESC or "Initial status filter used by the Guild tab."
		)
	end
	table.insert(allFrames, filterDropdown)

	local sortOptions = {
		labels = {
			RANK or "Rank",
			NAME or "Name",
			LEVEL or "Level",
			CLASS or "Class",
			ZONE or "Zone",
			STATUS or "Status",
			LASTONLINE or "Last Online",
		},
		values = { "rank", "name", "level", "class", "zone", "status", "lastonline" },
	}
	local sortDropdown = Components:CreateDropdown(
		tab,
		L.SETTINGS_GUILD_DEFAULT_SORT or "Default Sort",
		sortOptions,
		function(val)
			return DB:Get("guildTabSortMode", "rank") == val
		end,
		function(val)
			self:OnGuildSortModeChanged(val)
		end
	)
	if sortDropdown.SetTooltip then
		sortDropdown:SetTooltip(
			L.SETTINGS_GUILD_DEFAULT_SORT or "Default Sort",
			L.SETTINGS_GUILD_DEFAULT_SORT_DESC or "Initial sort mode used by the Guild tab."
		)
	end
	table.insert(allFrames, sortDropdown)

	local visualRow = Components:CreateDoubleCheckbox(tab, {
		label = L.SETTINGS_GUILD_SHOW_CLASS_ICONS or "Show Class Icons",
		initialValue = DB:Get("guildTabShowClassIcons", true),
		callback = function(val)
			DB:Set("guildTabShowClassIcons", val and true or false)
			RefreshGuildFrame()
		end,
		tooltipTitle = L.SETTINGS_GUILD_SHOW_CLASS_ICONS or "Show Class Icons",
		tooltipDesc = L.SETTINGS_GUILD_SHOW_CLASS_ICONS_DESC
			or "Display class icons in Guild roster rows.",
	}, {
		label = L.SETTINGS_GUILD_USE_NICKNAMES or "Use BetterFriendlist Guild Nicknames",
		initialValue = DB:Get("guildTabUseNicknames", true),
		callback = function(val)
			DB:Set("guildTabUseNicknames", val and true or false)
			RefreshGuildFrame()
		end,
		tooltipTitle = L.SETTINGS_GUILD_USE_NICKNAMES or "Use BetterFriendlist Guild Nicknames",
		tooltipDesc = L.SETTINGS_GUILD_USE_NICKNAMES_DESC
			or "Use local BetterFriendlist guild nicknames in the Guild tab.",
	})
	table.insert(allFrames, visualRow)

	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -5)
	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end

local function RefreshFriendFonts()
	BFL:ForceRefreshFriendsList()
end

local function SetFriendFontSize(key, value)
	GetDB():Set(key, value)
	-- Size changes also change the height of cached friend rows.
	local friendsList = BFL:GetModule("FriendsList")
	if friendsList then
		friendsList:InvalidateSettingsCache()
	end
	C_Timer.After(0.01, RefreshFriendFonts)
end

local function SetFriendNameSize(value)
	return SetFriendFontSize("fontSizeFriendName", value)
end

local function SetFriendInfoSize(value)
	return SetFriendFontSize("fontSizeFriendInfo", value)
end

local function CreateFriendSizeSlider(tab, size, onSizeChanged)
	return Components:CreateSlider(
		tab,
		L.SETTINGS_FONT_SIZE_NUM or "Font Size:",
		8,
		24,
		size,
		tostring,
		onSizeChanged,
		FONT_SETTINGS_CONTROL_WIDTH
	)
end

local function CreateFriendColorPicker(tab, db, key, color)
	return Components:CreateColorPicker(tab, L.SETTINGS_FONT_COLOR, color, function(r, g, b, a)
		db:Set(key, { r = r, g = g, b = b, a = a })
		C_Timer.After(0.01, RefreshFriendFonts)
	end)
end

function Settings:RefreshFontsTab()
	local settingsFrame = Settings:GetLegacyFrame()
	if not settingsFrame or not Components then
		return
	end

	local content = settingsFrame.ContentScrollFrame.Content
	if not content or not content.FontsTab then
		return
	end

	local tab = content.FontsTab
	local DB = GetDB()

	-- Clear existing content (but keep the tab frame itself)
	HideComponentList(tab)
	BeginControlBuild(tab)

	local allFrames = {}

	-- Font Library
	local fontOptions = GetLegacyFontOptions()

	local function RefreshAllConfiguredFonts()
		local FriendsList = BFL:GetModule("FriendsList")
		if FriendsList and FriendsList.InvalidateSettingsCache then
			FriendsList:InvalidateSettingsCache()
		end
		C_Timer.After(0.01, function()
			if BFL.ApplyTabFonts then
				BFL:ApplyTabFonts()
			end
			local RaidFrame = BFL:GetModule("RaidFrame")
			if RaidFrame and RaidFrame.UpdateAllMemberButtons then
				RaidFrame:UpdateAllMemberButtons()
			end
			local Broker = BFL:GetModule("Broker")
			if Broker and Broker.RefreshTooltip then
				Broker:RefreshTooltip()
			end
			local GBroker = BFL:GetModule("GuildBroker")
			if GBroker and GBroker.RefreshTooltip then
				GBroker:RefreshTooltip()
			end
			BFL:ForceRefreshFriendsList()
		end)
	end

	-- -------------------------------------------------------------------------
	-- Friend Name Settings
	local nameFontHeader = Components:CreateHeader(tab, L.SETTINGS_FRIEND_NAME_SETTINGS or "Friend Name Settings", "SETTINGS_FRIEND_NAME_SETTINGS")
	table.insert(allFrames, nameFontHeader)

	-- Name Font Face
	local currentNameFont = DB:Get("fontFriendName", "Friz Quadrata TT")
	local currentNameSize = DB:Get("fontSizeFriendName", 12)
	local currentNameColor = DB:Get("fontColorFriendName", { r = 1, g = 1, b = 1, a = 1 })
	local nameFontDropdown
	nameFontDropdown = Components:CreateDropdown(
		tab,
		L.SETTINGS_FONT,
		fontOptions,
		function(val)
			return val == currentNameFont
		end,
		function(val)
			DB:Set("fontFriendName", val)
			currentNameFont = val
			if nameFontDropdown.DropDown then
				BFL.SetDropdownText(nameFontDropdown.DropDown, val)
			end
			-- Defer update to next frame to ensure resource availability
			C_Timer.After(0.01, function()
				BFL:ForceRefreshFriendsList()
			end)
		end,
		FONT_SETTINGS_CONTROL_WIDTH
	)
	table.insert(allFrames, nameFontDropdown)

	table.insert(allFrames, CreateFriendSizeSlider(tab, currentNameSize, SetFriendNameSize))

	local nameFlagsDropdown = CreateFontFlagsDropdown(
		tab,
		DB,
		"fontOutlineFriendName",
		RefreshAllConfiguredFonts,
		FONT_SETTINGS_CONTROL_WIDTH
	)
	table.insert(allFrames, nameFlagsDropdown)

	table.insert(allFrames, CreateFriendColorPicker(tab, DB, "fontColorFriendName", currentNameColor))

	-- -------------------------------------------------------------------------
	-- Friend Info Settings
	-- -------------------------------------------------------------------------
	table.insert(allFrames, Components:CreateSpacer(tab))
	local infoFontHeader = Components:CreateHeader(tab, L.SETTINGS_FRIEND_INFO_SETTINGS or "Friend Info Settings", "SETTINGS_FRIEND_INFO_SETTINGS")
	table.insert(allFrames, infoFontHeader)

	-- Info Font Face
	local currentInfoFont = DB:Get("fontFriendInfo", "Friz Quadrata TT")
	local currentInfoSize = DB:Get("fontSizeFriendInfo", 12)
	local currentInfoColor = DB:Get("fontColorFriendInfo", { r = 0.82, g = 0.82, b = 0.82, a = 1 })
	local infoFontDropdown
	infoFontDropdown = Components:CreateDropdown(
		tab,
		L.SETTINGS_FONT,
		fontOptions,
		function(val)
			return val == currentInfoFont
		end,
		function(val)
			DB:Set("fontFriendInfo", val)
			currentInfoFont = val
			if infoFontDropdown.DropDown then
				BFL.SetDropdownText(infoFontDropdown.DropDown, val)
			end
			-- Defer update to next frame
			C_Timer.After(0.01, function()
				BFL:ForceRefreshFriendsList()
			end)
		end,
		FONT_SETTINGS_CONTROL_WIDTH
	)
	table.insert(allFrames, infoFontDropdown)

	table.insert(allFrames, CreateFriendSizeSlider(tab, currentInfoSize, SetFriendInfoSize))

	local infoFlagsDropdown = CreateFontFlagsDropdown(
		tab,
		DB,
		"fontOutlineFriendInfo",
		RefreshAllConfiguredFonts,
		FONT_SETTINGS_CONTROL_WIDTH
	)
	table.insert(allFrames, infoFlagsDropdown)

	table.insert(allFrames, CreateFriendColorPicker(tab, DB, "fontColorFriendInfo", currentInfoColor))

	-- -------------------------------------------------------------------------
	-- Tabs Text Settings
	-- -------------------------------------------------------------------------
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	local modernFriendsUI = FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive()
	if not modernFriendsUI then
		table.insert(allFrames, Components:CreateSpacer(tab))
		local tabsFontHeader = Components:CreateHeader(tab, L.SETTINGS_FONT_TABS_TITLE or "Tabs Text", "SETTINGS_FONT_TABS_TITLE")
		table.insert(allFrames, tabsFontHeader)

		-- Determine defaults
		local _, defaultTabSize = _G.GameFontNormalSmall:GetFont()

	-- Tabs Font Face
		local currentTabFont = DB:Get("fontTabText", "Friz Quadrata TT")
		local currentTabSize = DB:Get("fontSizeTabText", defaultTabSize)
		local tabFontDropdown
		tabFontDropdown = Components:CreateDropdown(tab, L.SETTINGS_FONT, fontOptions, function(val)
		return val == currentTabFont
	end, function(val)
		DB:Set("fontTabText", val)
		currentTabFont = val
		if tabFontDropdown.DropDown then
			BFL.SetDropdownText(tabFontDropdown.DropDown, val)
		end
		C_Timer.After(0.01, function()
			BFL:ApplyTabFonts() -- Immediate Apply
			BFL:ForceRefreshFriendsList()
		end)
		end, FONT_SETTINGS_CONTROL_WIDTH)
		table.insert(allFrames, tabFontDropdown)

	-- Tabs Font Size
		local tabSizeSlider = Components:CreateSlider(
		tab,
		L.SETTINGS_FONT_SIZE_NUM or "Font Size:",
		8,
		24, -- Fix #40: Proportional tab scaling handles overflow
		currentTabSize,
		function(val)
			return tostring(val)
		end,
		function(val)
			DB:Set("fontSizeTabText", val)
			C_Timer.After(0.01, function()
				BFL:ApplyTabFonts() -- Immediate Apply
				BFL:ForceRefreshFriendsList()
			end)
		end,
		FONT_SETTINGS_CONTROL_WIDTH
		)
		table.insert(allFrames, tabSizeSlider)

		local tabFlagsDropdown = CreateFontFlagsDropdown(tab, DB, "fontOutlineTabText", function()
		C_Timer.After(0.01, function()
			BFL:ApplyTabFonts()
			BFL:ForceRefreshFriendsList()
		end)
		end, FONT_SETTINGS_CONTROL_WIDTH)
		table.insert(allFrames, tabFlagsDropdown)
	end

	-- -------------------------------------------------------------------------
	-- Raid Name Settings
	-- -------------------------------------------------------------------------
	table.insert(allFrames, Components:CreateSpacer(tab))
	local raidFontHeader = Components:CreateHeader(tab, L.SETTINGS_FONT_RAID_TITLE or "Raid Name Text", "SETTINGS_FONT_RAID_TITLE")
	table.insert(allFrames, raidFontHeader)

	-- Determine defaults for Raid (consistent with Tabs)
	local _, raidSizeDefault = _G.GameFontNormalSmall:GetFont()
	local defaultRaidSize = raidSizeDefault or 10

	-- Raid Font Face
	local currentRaidFont = DB:Get("fontRaidName", "Friz Quadrata TT")
	local currentRaidSize = DB:Get("fontSizeRaidName", defaultRaidSize)
	local raidFontDropdown
	raidFontDropdown = Components:CreateDropdown(tab, L.SETTINGS_FONT, fontOptions, function(val)
		return val == currentRaidFont
	end, function(val)
		DB:Set("fontRaidName", val)
		currentRaidFont = val
		if raidFontDropdown.DropDown then
			BFL.SetDropdownText(raidFontDropdown.DropDown, val)
		end
		C_Timer.After(0.01, function()
			local RaidFrame = BFL:GetModule("RaidFrame")
			if RaidFrame and RaidFrame.UpdateAllMemberButtons then
				RaidFrame:UpdateAllMemberButtons()
			end
			BFL:ForceRefreshFriendsList()
		end)
	end, FONT_SETTINGS_CONTROL_WIDTH)
	table.insert(allFrames, raidFontDropdown)

	-- Raid Font Size
	local raidSizeSlider = Components:CreateSlider(
		tab,
		L.SETTINGS_FONT_SIZE_NUM or "Font Size:",
		8,
		24,
		currentRaidSize,
		function(val)
			return tostring(val)
		end,
		function(val)
			DB:Set("fontSizeRaidName", val)
			C_Timer.After(0.01, function()
				local RaidFrame = BFL:GetModule("RaidFrame")
				if RaidFrame and RaidFrame.UpdateAllMemberButtons then
					RaidFrame:UpdateAllMemberButtons()
				end
				BFL:ForceRefreshFriendsList()
			end)
		end,
		FONT_SETTINGS_CONTROL_WIDTH
	)
	table.insert(allFrames, raidSizeSlider)

	local raidFlagsDropdown = CreateFontFlagsDropdown(tab, DB, "fontOutlineRaidName", function()
		C_Timer.After(0.01, function()
			local RaidFrame = BFL:GetModule("RaidFrame")
			if RaidFrame and RaidFrame.UpdateAllMemberButtons then
				RaidFrame:UpdateAllMemberButtons()
			end
			BFL:ForceRefreshFriendsList()
		end)
	end, FONT_SETTINGS_CONTROL_WIDTH)
	table.insert(allFrames, raidFlagsDropdown)

	local windowFontOptions = { labels = { DEFAULT }, values = { "" } }
	for index, value in ipairs(fontOptions.values) do
		windowFontOptions.values[#windowFontOptions.values + 1] = value
		windowFontOptions.labels[#windowFontOptions.labels + 1] = fontOptions.labels[index]
	end
	for _, entry in ipairs({
		{ "WindowTitle", "SETTINGS_WINDOW_TITLE_FONT", "SETTINGS_WINDOW_TITLE_FONT_DESC" },
		{ "ActionButton", "SETTINGS_ACTION_BUTTON_FONT", "SETTINGS_ACTION_BUTTON_FONT_DESC" },
	}) do
		local role, key, description = entry[1], entry[2], entry[3]
		table.insert(allFrames, Components:CreateHeader(tab, L[key], key))
		local function Refresh() BFL.FontManager:RefreshWindowFonts() end
		local face = Components:CreateDropdown(tab, L.SETTINGS_FONT, windowFontOptions,
			function(value) return value == DB:Get("font" .. role, "") end,
			function(value) DB:Set("font" .. role, value); Refresh() end, FONT_SETTINGS_CONTROL_WIDTH)
		face:SetTooltip(L[key], L[description])
		table.insert(allFrames, face)
		local current = DB:Get("fontSize" .. role, 0)
		local size = Components:CreateSlider(tab, L.SETTINGS_FONT_SIZE_NUM, 8, 24, current > 0 and current or 12,
			tostring, function(value) DB:Set("fontSize" .. role, value); Refresh() end, FONT_SETTINGS_CONTROL_WIDTH)
		size.BFL_SettingDescriptions = { L[description] }
		table.insert(allFrames, size)
		local reset = Components:CreateButton(tab, RESET, function()
			BFL.FontManager:ResetWindowFont(role)
			self:RefreshFontsTab()
		end, L[description])
		table.insert(allFrames, reset)
	end

	-- Anchor all frames vertically
	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -5)

	-- Store components for cleanup
	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end

-- Refresh Groups Tab with new component library
function Settings:RefreshGroupsTab()
	local settingsFrame = Settings:GetLegacyFrame()
	if not settingsFrame or not Components then
		return
	end

	local content = settingsFrame.ContentScrollFrame.Content
	if not content or not content.GroupsTab then
		return
	end

	local tab = content.GroupsTab
	local DB = GetDB()
	if not DB then
		return
	end

	local Groups = BFL:GetModule("Groups")
	if not Groups then return end

	HideComponentList(tab)
	BeginControlBuild(tab)

	local allFrames = {}

	-- Common Font Options
	local fontOptions = GetLegacyFontOptions()

	-- ===========================================
	-- MOVED SETTINGS (From General)
	-- ===========================================
	local headerSettingsHeader =
		Components:CreateHeader(tab, L.SETTINGS_GROUP_HEADER_SETTINGS or "Group Header Settings", "SETTINGS_GROUP_HEADER_SETTINGS")
	table.insert(allFrames, headerSettingsHeader)
	local reviewControlWidth = IsLegacyReviewActive() and 220 or nil

	local headerCountFormatOptions = {
		labels = { L.SETTINGS_HEADER_COUNT_VISIBLE, L.SETTINGS_HEADER_COUNT_ONLINE, L.SETTINGS_HEADER_COUNT_BOTH },
		values = { "visible", "online", "both" },
	}

	local headerCountDropdown = Components:CreateDropdown(
		tab,
		L.SETTINGS_HEADER_COUNT_FORMAT,
		headerCountFormatOptions,
		function(val)
			return val == DB:Get("headerCountFormat", "visible")
		end,
		function(val)
			DB:Set("headerCountFormat", val)
			BFL:ForceRefreshFriendsList()
			self:RefreshGroupsTab() -- Self refresh to update visible state if needed
		end,
		reviewControlWidth
	)
	-- Shift dropdown to prevent clipping
	if not reviewControlWidth and headerCountDropdown.DropDown then
		local point, relativeTo, relativePoint, xOfs, yOfs = headerCountDropdown.DropDown:GetPoint(1)
		if point then
			headerCountDropdown.DropDown:SetPoint(point, relativeTo, relativePoint, (xOfs or 0) + 10, yOfs or 0)
		end
	end
	table.insert(allFrames, headerCountDropdown)

	-- Group Header Alignment
	local groupHeaderAlignOptions = {
		labels = { L.SETTINGS_ALIGN_LEFT, L.SETTINGS_ALIGN_CENTER, L.SETTINGS_ALIGN_RIGHT },
		values = { "LEFT", "CENTER", "RIGHT" },
	}
	local groupHeaderAlignDropdown = Components:CreateDropdown(
		tab,
		L.SETTINGS_GROUP_HEADER_ALIGN,
		groupHeaderAlignOptions,
		function(val)
			return val == DB:Get("groupHeaderAlign", "LEFT")
		end,
		function(val)
			DB:Set("groupHeaderAlign", val)
			BFL:ForceRefreshFriendsList()
			self:RefreshGroupsTab()
		end,
		reviewControlWidth
	)
	-- Shift dropdown to prevent clipping
	if not reviewControlWidth and groupHeaderAlignDropdown.DropDown then
		local point, relativeTo, relativePoint, xOfs, yOfs = groupHeaderAlignDropdown.DropDown:GetPoint(1)
		if point then
			groupHeaderAlignDropdown.DropDown:SetPoint(point, relativeTo, relativePoint, (xOfs or 0) + 10, yOfs or 0)
		end
	end
	table.insert(allFrames, groupHeaderAlignDropdown)

	-- Group Arrow Alignment
	local groupArrowAlignOptions = {
		labels = { L.SETTINGS_ALIGN_LEFT, L.SETTINGS_ALIGN_CENTER, L.SETTINGS_ALIGN_RIGHT },
		values = { "LEFT", "CENTER", "RIGHT" },
	}
	local groupArrowAlignDropdown = Components:CreateDropdown(
		tab,
		L.SETTINGS_GROUP_ARROW_ALIGN,
		groupArrowAlignOptions,
		function(val)
			return val == DB:Get("groupArrowAlign", "LEFT")
		end,
		function(val)
			DB:Set("groupArrowAlign", val)
			BFL:ForceRefreshFriendsList()
			self:RefreshGroupsTab()
		end,
		reviewControlWidth
	)
	-- Shift dropdown to prevent clipping
	if not reviewControlWidth and groupArrowAlignDropdown.DropDown then
		local point, relativeTo, relativePoint, xOfs, yOfs = groupArrowAlignDropdown.DropDown:GetPoint(1)
		if point then
			groupArrowAlignDropdown.DropDown:SetPoint(point, relativeTo, relativePoint, (xOfs or 0) + 10, yOfs or 0)
		end
	end
	table.insert(allFrames, groupArrowAlignDropdown)

	-- Show Arrow Checkbox
	local showArrowCheckbox = Components:CreateCheckbox(
		tab,
		L.SETTINGS_SHOW_GROUP_ARROW,
		DB:Get("showGroupArrow", true),
		function(val)
			DB:Set("showGroupArrow", val)
			-- Force full rebuild of display list to ensure arrows update
			local FriendsList = BFL:GetModule("FriendsList")
			if FriendsList then
				FriendsList:InvalidateSettingsCache()
			end
			BFL:ForceRefreshFriendsList()
			self:RefreshGroupsTab()
		end
	)
	if reviewControlWidth and Components:IsModernDropdown(groupArrowAlignDropdown.DropDown) then
		showArrowCheckbox.checkBox:SetPoint("RIGHT", showArrowCheckbox, "RIGHT", 0, 0)
	end
	table.insert(allFrames, showArrowCheckbox)

	-- Spacer
	table.insert(allFrames, Components:CreateSpacer(tab))

	-- ===========================================
	-- NEW FONT SETTINGS
	-- ===========================================
	local fontHeader = Components:CreateHeader(tab, L.SETTINGS_GROUP_FONT_HEADER or "Group Header Font", "SETTINGS_GROUP_FONT_HEADER")
	table.insert(allFrames, fontHeader)

	-- Group Font Dropdown
	local currentGroupFont = DB:Get("fontGroupHeader", "Friz Quadrata TT")
	local groupFontDropdown
	groupFontDropdown = Components:CreateDropdown(tab, L.SETTINGS_FONT, fontOptions, function(val)
		return val == currentGroupFont
	end, function(val)
		DB:Set("fontGroupHeader", val)
		currentGroupFont = val
		if groupFontDropdown.DropDown then
			BFL.SetDropdownText(groupFontDropdown.DropDown, val)
		end
		-- Defer update
		C_Timer.After(0.01, function()
			BFL:ForceRefreshFriendsList()
		end)
	end)
	if groupFontDropdown.DropDown then
		local point, relativeTo, relativePoint, xOfs, yOfs = groupFontDropdown.DropDown:GetPoint(1)
		if point then
			groupFontDropdown.DropDown:SetPoint(point, relativeTo, relativePoint, (xOfs or 0) + 10, yOfs or 0)
		end
	end
	table.insert(allFrames, groupFontDropdown)

	-- Group Font Size
	local currentGroupSize = DB:Get("fontSizeGroupHeader", 12)
	local GroupSizeSlider = Components:CreateSlider(
		tab,
		L.SETTINGS_FONT_SIZE_NUM or "Font Size:",
		8,
		24,
		currentGroupSize,
		tostring,
		function(value)
			DB:Set("fontSizeGroupHeader", value)
			C_Timer.After(0.01, RefreshFriendFonts)
		end
	)
	table.insert(allFrames, GroupSizeSlider)

	local groupFlagsDropdown = CreateFontFlagsDropdown(tab, DB, "fontOutlineGroupHeader", function()
		C_Timer.After(0.01, function()
			BFL:ForceRefreshFriendsList()
		end)
	end)
	table.insert(allFrames, groupFlagsDropdown)

	-- Spacer
	table.insert(allFrames, Components:CreateSpacer(tab))

	local headerFrames = allFrames
	allFrames = {}

	-- Header: Group Order
	local orderHeader = Components:CreateHeader(tab, L.SETTINGS_GROUP_ORDER or "Group Order", "SETTINGS_GROUP_ORDER")
	table.insert(allFrames, orderHeader)
	table.insert(allFrames, Components:CreateButton(tab, L.MENU_CREATE_GROUP, function()
		BFL.ShowInputDialog("BETTER_FRIENDLIST_CREATE_GROUP")
	end))

	local function AddGroupToggle(key, label, description, refreshPage)
		local row = Components:CreateCheckbox(tab, label, DB:Get(key, false), function(value)
			DB:Set(key, value == true)
			BFL:ForceRefreshFriendsList()
			if refreshPage then self:RefreshGroupsTab() end
		end)
		row:SetTooltip(label, description)
		table.insert(allFrames, row)
	end

	AddGroupToggle("highestGroupOnly", L.SETTINGS_HIGHEST_GROUP_ONLY, L.SETTINGS_HIGHEST_GROUP_ONLY_DESC)
	if BFL.IsMainline then
		AddGroupToggle("enableRulesetGroups", L.SETTINGS_RULESET_GROUPS, L.SETTINGS_RULESET_GROUPS_DESC, true)
	end

	local orderedGroups, _, orderRows = Groups:GetDisplayOrder(Groups:GetDisplayGroups())
	local positions, groupNames, groupIndices = { labels = {}, values = {} }, {}, {}
	for index, group in ipairs(orderedGroups) do
		positions.labels[index], positions.values[index] = tostring(index), index
		groupNames[index] = group.name
		groupIndices[group.id] = index
	end
	local review = BFL:GetModule("LegacySettingsReview")
	-- A drag or rebuild can give the same button to a different group while the picker is open.
	tab.BFL_BackgroundButtons = {}
	local function BackgroundPicker(group)
		local groupID = group.id
		local function ApplyColor(color)
			if group.virtualSmartGroup and not Groups:GetDisplayGroups()[groupID] or not group.builtin and not Groups:Get(groupID) then return end
			Groups:SetHeaderBackground(groupID, color)
			local button = tab.BFL_BackgroundButtons[groupID]
			if button then
				if color then button:SetColor(color.r, color.g, color.b, color.a) else button:SetColor() end
			end
			if review then review:PreviewGroup(groupID) end
		end
		return {
			tooltipTitle = L.SETTINGS_GROUP_HEADER_BACKGROUND,
			tooltipDesc = L.SETTINGS_GROUP_HEADER_BACKGROUND_DESC,
			automaticText = L.SETTINGS_FORMAT_FIELD_COLOR_AUTOMATIC,
			resetCallback = function() ApplyColor(nil) end,
			captureCallbacks = function(r, g, b)
				if review then review:PreviewGroup(groupID) end
				local previous = Groups:GetHeaderBackground(groupID)
				local a = previous and previous.a or 1
				local changed = false
				return function(newR, newG, newB, newA)
					newA = newA or 1
					if newR == r and newG == g and newB == b and newA == a then return end
					r, g, b, a = newR, newG, newB, newA
					changed = true
					ApplyColor({ r = r, g = g, b = b, a = a })
				end, function()
					if changed then ApplyColor(previous) end
				end
			end,
		}
	end

	local scroll = review and review.active and review.scroll or settingsFrame.ScrollFrame
	-- Use a frame above the row buttons so the indicator cannot disappear under
	-- an adjacent row's art, while the scroll child still clips it.
	local marker = tab.BFL_GroupOrderMarker
	if not marker then
		marker = CreateFrame("Frame", nil, tab)
		marker:SetFrameLevel(tab:GetFrameLevel() + 8)
		marker:SetHeight(2)
		marker.line = marker:CreateTexture(nil, "OVERLAY")
		marker.line:SetAllPoints()
		tab.BFL_GroupOrderMarker = marker
	end
	marker:Hide()

	local spans, displayRows = {}, {}
	for _, node in ipairs(orderRows) do
		displayRows[#displayRows + 1] = { node = node, siblings = orderRows }
		for _, member in ipairs(node.members or {}) do
			displayRows[#displayRows + 1] = { node = member, siblings = node.members, parent = node }
		end
	end

	local function FindDropTarget(source, elapsed)
		if not (scroll and BFL:IsRegionMouseOver(scroll)) then return end
		local _, y = GetCursorPosition()
		y = y / scroll:GetEffectiveScale()
		local scrollTop, scrollBottom = scroll:GetTop(), scroll:GetBottom()
		if not (scrollTop and scrollBottom) then return end
		local direction = y > scrollTop - 22 and -1 or (y < scrollBottom + 22 and 1 or 0)
		if elapsed and direction ~= 0 then
			scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange(),
				scroll:GetVerticalScroll() + direction * elapsed * 270)))
		end
		local first, last = spans[source.siblings[1]], spans[source.siblings[#source.siblings]]
		if not (first and last) or y > first.first:GetTop() + 5 or y < last.last:GetBottom() - 5 then return end
		for index, node in ipairs(source.siblings) do
			local span = spans[node]
			local top, bottom = span.first:GetTop(), span.last:GetBottom()
			local nextSpan = spans[source.siblings[index + 1]]
			local boundary = nextSpan and (bottom + nextSpan.first:GetTop()) / 2 or bottom - 5
			if y >= boundary then
				local after = y < (top + bottom) / 2
				if source.node.members and node.members and node.tagSection.id == "" then after = false end
				if source.node ~= node then return node, span, after end
				return
			end
		end
	end

	local function CancelDrag(row)
		row:SetScript("OnUpdate", nil)
		marker:Hide()
	end

	local function DragHandlers(source)
		local function Start(row)
			marker.line:SetColorTexture(GetAccentColor(1, 0.82, 0, 1))
			BFL_Tooltip:Hide()
			row:SetScript("OnUpdate", function(_, elapsed)
				local _, span, after = FindDropTarget(source, elapsed)
				marker:Hide()
				if not span then return end
				local target, edge = after and span.last or span.first, after and "BOTTOM" or "TOP"
				local offset = after and -2 or 2
				marker:ClearAllPoints()
				marker:SetPoint("LEFT", target, edge .. "LEFT", 0, offset)
				marker:SetPoint("RIGHT", target, edge .. "RIGHT", 0, offset)
				marker:Show()
			end)
		end
		local function Stop(row)
			CancelDrag(row)
			local target, _, after = FindDropTarget(source)
			if not target or not Groups:MoveOrderEntry(source.siblings, source.node, target, after) then return end
			local offset = scroll:GetVerticalScroll()
			Groups:SaveOrderRows(orderRows)
			self:RefreshGroupsTab()
			scroll:SetVerticalScroll(math.min(offset, scroll:GetVerticalScrollRange()))
			BFL:ScheduleFriendsListRefresh("group-order")
		end
		return Start, Stop
	end

	for _, record in ipairs(displayRows) do
		local groupData = record.node
		if groupData.members then
			local onDragStart, onDragStop
			if groupData.tagSection.id ~= "" then onDragStart, onDragStop = DragHandlers(record) end
			local sectionRow = Components:CreateListItem(tab, groupData.tagSection.name, nil,
				onDragStart, onDragStop, nil, nil, nil, nil, nil, nil, { section = true, cancel = CancelDrag })
			spans[groupData] = { first = sectionRow, last = sectionRow }
			table.insert(allFrames, sectionRow)
		else
			local i = groupIndices[groupData.id]
			local isBuiltin = groupData.builtin
			local displayName = groupData.name
			local defaultName = isBuiltin and Groups:GetBuiltinDefaultName(groupData.id)
			if defaultName and displayName ~= defaultName then
				displayName = string.format("%s (%s)", displayName, defaultName)
			end
			local onDragStart, onDragStop = DragHandlers(record)
			local isTag, smartID = groupData.virtualTagGroup, groupData.smartFilterId
			local function EditGroup()
				if smartID then Groups:OpenSmartGroupFilter(smartID)
				elseif isTag then
					BFL:GetModule("FriendTags"):OpenSettings(groupData.tagId)
				else
					self:RenameGroup(groupData.id, groupData.name)
				end
			end
			local listItem = Components:CreateListItem(
				tab,
				displayName,
				i,
				onDragStart,
				onDragStop,
				EditGroup,
				not isTag and not smartID and function(colorSwatch)
					self:ShowColorPicker(groupData.id, groupData.name, colorSwatch)
				end or nil,
				not isBuiltin and function()
						self:DeleteGroup(groupData.id, groupData.name)
					end or nil,
				not isTag and not smartID and function(colorSwatch, isReset)
					self:ShowGroupCountColorPicker(groupData.id, groupData.name, colorSwatch, isReset)
				end or nil,
				not isTag and not smartID and function(colorSwatch, isReset)
					self:ShowGroupArrowColorPicker(groupData.id, groupData.name, colorSwatch, isReset)
				end or nil,
				{
					background = Groups:GetHeaderBackground(groupData.id),
					count = Groups:Get(groupData.id) and Groups:Get(groupData.id).countColor,
					arrow = Groups:Get(groupData.id) and Groups:Get(groupData.id).arrowColor,
					countSet = Groups:Get(groupData.id) and Groups:Get(groupData.id).countColor,
					arrowSet = Groups:Get(groupData.id) and Groups:Get(groupData.id).arrowColor,
					fallback = { r = 1, g = 1, b = 1 },
				},
				{
					backgroundPicker = BackgroundPicker(groupData),
					cancel = CancelDrag, tagProfile = groupData.tagProfile, ruleset = groupData.ruleset,
					typeLabel = smartID and L.QF_SMART_GROUP or isTag and L.SETTINGS_GROUP_TYPE_TAG or groupData.ruleset and L.BROKER_COLUMN_RULESET
						or isBuiltin and L.SETTINGS_GROUP_TYPE_BUILTIN or L.SETTINGS_GROUP_TYPE_CUSTOM,
				}
			)

			tab.BFL_BackgroundButtons[groupData.id] = listItem.backgroundColorButton

			-- Set initial color for all groups
			if listItem.colorSwatch then
				local group = Groups:Get(groupData.id)
				if group and group.color then
					local alpha = group.color.a
					if alpha == nil then
						alpha = 1
					end
					listItem.colorSwatch:SetColorTexture(group.color.r, group.color.g, group.color.b, alpha)
				else
					listItem.colorSwatch:SetColorTexture(1, 0.82, 0, 1)
				end
			end

			local editLabel = smartID and L.QF_SMART_EDIT or isTag and L.FRIEND_TAGS_EDITOR_EDIT or L.SETTINGS_RENAME_GROUP
			local editDescription = smartID and L.QF_SMART_HELP or isTag and L.FRIEND_TAGS_DYNAMIC_GROUP_TOOLTIP or L.TOOLTIP_RENAME_DESC
			if listItem.renameButton then
				BindBuildScript(listItem.renameButton, "OnEnter", function(self)
					BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
					BFL_Tooltip:SetText(editLabel, 1, 1, 1)
					BFL_Tooltip:AddLine(editDescription, 1, 1, 1, true)
					BFL_Tooltip:Show()
				end)
			end

			if listItem.colorButton then
				BindBuildScript(listItem.colorButton, "OnEnter", function(self)
					BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
					BFL_Tooltip:SetText(L.SETTINGS_GROUP_COLOR, GetAccentColor(1, 0.82, 0, 1))
					BFL_Tooltip:AddLine(L.TOOLTIP_GROUP_COLOR_DESC, 1, 1, 1, true)
					BFL_Tooltip:Show()
				end)
			end

			if listItem.deleteButton then
				BindBuildScript(listItem.deleteButton, "OnEnter", function(self)
					BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
					BFL_Tooltip:SetText(L.SETTINGS_DELETE_GROUP, 1, 1, 1)
					BFL_Tooltip:AddLine(L.TOOLTIP_DELETE_DESC, 1, 1, 1, true)
					BFL_Tooltip:Show()
				end)
			end

			if IsLegacyReviewActive() then
				local groupID = groupData.id
				local labels, rects, descriptions, comparisons = {}, {}, {}, {}
				local function AddSlot(label, rect, description, guide)
					if not rect then return end
					local slot = #labels + 1
					labels[slot], rects[slot], descriptions[slot], comparisons[slot] = label, rect, description, guide
				end
				local live = Groups:Get(groupID) or groupData
				local groupColor = live.color or { r = 1, g = 0.82, b = 0, a = 1 }
				AddSlot(displayName, listItem.nameText, L.SETTINGS_GUIDE_GROUP_ORDER, {
					"groupOrder", identity = groupID .. "/order", groupOrder = groupNames, read = function() return i end,
					control = { BFL_ComparisonChoices = positions },
				})
				local function AddColor(label, button, key, color, description)
					AddSlot(label, button, description, {
						key, identity = groupID .. "/" .. key, groupEditorName = displayName,
						groupEditorColors = { color = groupColor, countColor = live.countColor or groupColor,
							arrowColor = live.arrowColor or groupColor },
						control = { colorButton = button, currentColor = color or groupColor },
					})
				end
				AddColor(L.SETTINGS_GROUP_COLOR, listItem.colorButton, "color", groupColor, L.TOOLTIP_GROUP_COLOR_DESC)
				AddColor(L.SETTINGS_GROUP_COUNT_COLOR, listItem.countColorButton, "countColor", live.countColor, L.SETTINGS_GROUP_COUNT_COLOR_DESC)
				AddColor(L.SETTINGS_GROUP_ARROW_COLOR, listItem.arrowColorButton, "arrowColor", live.arrowColor, L.SETTINGS_GROUP_ARROW_COLOR_DESC)
				AddSlot(L.SETTINGS_GROUP_HEADER_BACKGROUND, listItem.backgroundColorButton,
					L.SETTINGS_GROUP_HEADER_BACKGROUND_DESC, { "backgroundColor", identity = groupID .. "/backgroundColor" })
				AddSlot(editLabel, listItem.renameButton, editDescription)
				AddSlot(L.SETTINGS_DELETE_GROUP, listItem.deleteButton, L.TOOLTIP_DELETE_DESC)
				listItem.BFL_SearchLabels = labels
				listItem.BFL_SettingDescriptions = descriptions
				listItem.BFL_SettingSlotRects = rects
				listItem.BFL_SettingSlotCount = #labels
				listItem.BFL_SettingsExactSlots = true
				listItem.BFL_SettingIdentity = groupID
				listItem.BFL_Comparison = comparisons
			end

			spans[groupData] = { first = listItem, last = listItem }
			if record.parent then spans[record.parent].last = listItem end
			table.insert(allFrames, listItem)
		end
	end

	table.insert(allFrames, Components:CreateSpacer(tab))
	for _, component in ipairs(headerFrames) do table.insert(allFrames, component) end

	-- Anchor all frames vertically
	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -5)

	-- Store components for cleanup
	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end

-- Refresh Advanced Tab
function Settings:RefreshAdvancedTab()
	local settingsFrame = Settings:GetLegacyFrame()
	if not settingsFrame or not Components then
		return
	end

	local content = settingsFrame.ContentScrollFrame.Content
	if not content or not content.AdvancedTab then
		return
	end

	local tab = content.AdvancedTab

	-- Clear existing content (but keep the tab frame itself)
	HideComponentList(tab)
	BeginControlBuild(tab)

	local allFrames = {}

	-- Title
	local title = Components:CreateHeader(tab, L.SETTINGS_TAB_ADVANCED or "Advanced Settings", "SETTINGS_TAB_ADVANCED")
	table.insert(allFrames, title)

	-- Description
	table.insert(allFrames, Components:CreateLabel(tab, L.SETTINGS_ADVANCED_DESC or "Advanced options and tools"))

	-- Spacer
	table.insert(allFrames, Components:CreateSpacer(tab))

	-- ===========================================
	-- FriendGroups Migration Section
	-- ===========================================
	table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_MIGRATION_HEADER or "FriendGroups Migration", "SETTINGS_MIGRATION_HEADER"))

	-- Migration description
	table.insert(
		allFrames,
		Components:CreateLabel(
			tab,
			L.SETTINGS_MIGRATION_DESC
				or "Migrate groups and friend assignments from FriendGroups addon. This will parse group information from BattleNet notes and create corresponding groups in BetterFriendlist.",
			true
		)
	)

	-- Migration button
	local migrateButton = Components:CreateButton(tab, L.SETTINGS_MIGRATE_BTN or "Migrate from FriendGroups", function()
		self:ShowMigrationDialog()
	end, L.SETTINGS_MIGRATE_TOOLTIP or "Import groups from the FriendGroups addon")
	migrateButton:SetSize(200, 24)
	-- Center the migrate button
	migrateButton:ClearAllPoints()
	migrateButton:SetPoint("CENTER", tab, "CENTER", 0, 0) -- This point will be overridden by AnchorChain? No, AnchorChain sets TOP. We need a container if we want horizontal centering?
	-- Wait, Components:CreateButton returns a button. AnchorChain sets its TOP point. It usually lacks LEFT/RIGHT.
	-- If we want it centered, we need to wrap it or set a point that conflicts less?
	-- AnchorChain sets "TOP". If we set "CENTER" x-offset it might work if we set relative to parent center?
	-- But AnchorChain uses "TOP" relative to previous element.
	-- Ideally we put it in a container like btnRow.

	local migrateBtnRow = BuildFrame("advanced.migrateBtnRow", "Frame", nil, tab)
	migrateBtnRow:SetHeight(30)
	migrateBtnRow:SetPoint("LEFT", 20, 0)
	migrateBtnRow:SetPoint("RIGHT", -20, 0)

	migrateButton:SetParent(migrateBtnRow)
	migrateButton:ClearAllPoints()
	migrateButton:SetPoint("CENTER", migrateBtnRow, "CENTER", 0, 0)

	table.insert(allFrames, migrateBtnRow)

	-- Spacer
	table.insert(allFrames, Components:CreateSpacer(tab))

	-- ===========================================
	-- Export / Import Section
	-- ===========================================
	table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_EXPORT_HEADER or "Export / Import Settings", "SETTINGS_EXPORT_HEADER"))

	-- Export/Import description
	table.insert(
		allFrames,
		Components:CreateLabel(
			tab,
			L.SETTINGS_EXPORT_DESC
				or "Export your groups and friend assignments to share between characters or accounts. Perfect for players with multiple accounts who share Battle.net friends.",
			true
		)
	)

	-- Export Warning
	local exportWarning = Components:CreateLabel(
		tab,
		L.SETTINGS_EXPORT_WARNING or "|cffff0000Warning: Importing will replace ALL your groups and assignments!|r",
		true
	)
	table.insert(allFrames, exportWarning)
	if BFL.GlobalSync:IsAvailable() then
		table.insert(allFrames, Components:CreateLabel(tab, L.SETTINGS_IMPORT_GLOBAL_SYNC_INFO, true))
	end

	-- Export/Import Buttons Row
	local btnRow = BuildFrame("advanced.btnRow", "Frame", nil, tab)
	btnRow.BFL_SearchLabels = { L.BUTTON_EXPORT, L.SETTINGS_IMPORT_BTN }
	btnRow.BFL_SettingSlotCount = 2
	btnRow:SetHeight(30)
	btnRow:SetPoint("LEFT", 20, 0)
	btnRow:SetPoint("RIGHT", -20, 0)

	-- Export button
	local exportButton = Components:CreateButton(btnRow, L.BUTTON_EXPORT, function()
		self:ShowExportDialog()
	end, L.SETTINGS_EXPORT_TOOLTIP or "Export your groups and friend assignments")
	exportButton:SetSize(140, 24)
	exportButton:SetPoint("RIGHT", btnRow, "CENTER", -5, 0)

	-- Import button
	local importButton = Components:CreateButton(btnRow, L.SETTINGS_IMPORT_BTN, function()
		self:ShowImportDialog()
	end, L.SETTINGS_IMPORT_TOOLTIP or "Import groups and friend assignments")
	importButton:SetSize(140, 24)
	importButton:SetPoint("LEFT", btnRow, "CENTER", 5, 0)

	table.insert(allFrames, btnRow)

	-- Spacer
	table.insert(allFrames, Components:CreateSpacer(tab))

	-- ===========================================
	-- Group Note Sync Section
	-- ===========================================
	table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_SYNC_GROUPS_NOTE_HEADER or "Group Note Sync", "SETTINGS_SYNC_GROUPS_NOTE_HEADER"))

	-- Description
	table.insert(
		allFrames,
		Components:CreateLabel(
			tab,
			L.SETTINGS_SYNC_GROUPS_NOTE_DESC
				or "Write group assignments into friend notes using the FriendGroups format (Note#Group1#Group2).",
			true
		)
	)

	-- Sync Groups to Note Toggle
	local syncNoteToggle = Components:CreateCheckbox(
		tab,
		L.SETTINGS_SYNC_GROUPS_NOTE or "Sync Groups to Friend Note",
		BetterFriendlistDB.syncGroupsToNote or false,
		function(checked)
			Settings:OnSyncGroupsToNoteChanged(checked)
		end
	)
	syncNoteToggle:SetTooltip(
		L.SETTINGS_SYNC_GROUPS_NOTE or "Sync Groups to Friend Note",
		L.SETTINGS_SYNC_GROUPS_NOTE_DESC or "Write group assignments into friend notes using the FriendGroups format."
	)
	table.insert(allFrames, syncNoteToggle)

	-- Spacer
	table.insert(allFrames, Components:CreateSpacer(tab))

	-- ===========================================
	-- Note Cleanup Section
	-- ===========================================
	table.insert(allFrames, Components:CreateHeader(tab, L.WIZARD_HEADER or "Note Cleanup", "WIZARD_HEADER"))

	-- Note Cleanup description
	table.insert(
		allFrames,
		Components:CreateLabel(
			tab,
			L.WIZARD_HEADER_DESC
				or "Remove FriendGroups suffixes from friend notes. Back up your notes first, then review and apply changes.",
			true
		)
	)

	-- Note Cleanup Wizard button
	local cleanupButton = Components:CreateButton(tab, L.WIZARD_BTN or "Note Cleanup Wizard", function()
		local NoteCleanupWizard = BFL:GetWindow("NoteCleanupWizard")
		if NoteCleanupWizard then
			NoteCleanupWizard:Show()
		end
	end, L.WIZARD_BTN_TOOLTIP or "Open the wizard to clean up FriendGroups data from friend notes")
	cleanupButton:SetSize(200, 24)

	-- View Backup button
	local viewBackupButton = Components:CreateButton(tab, L.WIZARD_VIEW_BACKUP_BTN or "View Backup", function()
		local NoteCleanupWizard = BFL:GetWindow("NoteCleanupWizard")
		if NoteCleanupWizard then
			NoteCleanupWizard:ShowBackupViewer()
		end
	end, L.WIZARD_VIEW_BACKUP_TOOLTIP or "Open the backup viewer to see all backed-up notes")
	viewBackupButton:SetSize(200, 24)

	local cleanupBtnRow = BuildFrame("advanced.cleanupBtnRow", "Frame", nil, tab)
	cleanupBtnRow.BFL_SearchLabels = { L.WIZARD_BTN, L.WIZARD_VIEW_BACKUP_BTN }
	cleanupBtnRow.BFL_SettingSlotCount = 2
	cleanupBtnRow:SetHeight(30)
	cleanupBtnRow:SetPoint("LEFT", 20, 0)
	cleanupBtnRow:SetPoint("RIGHT", -20, 0)

	cleanupButton:SetParent(cleanupBtnRow)
	cleanupButton:ClearAllPoints()
	cleanupButton:SetPoint("CENTER", cleanupBtnRow, "CENTER", -110, 0)

	viewBackupButton:SetParent(cleanupBtnRow)
	viewBackupButton:ClearAllPoints()
	viewBackupButton:SetPoint("CENTER", cleanupBtnRow, "CENTER", 110, 0)

	table.insert(allFrames, cleanupBtnRow)

	-- Spacer
	table.insert(allFrames, Components:CreateSpacer(tab))

	-- ===========================================
	-- External AddOn Menu Bridge Section
	-- ===========================================
	if BFL.HasSecretValues then
		local MenuBridge = BFL:GetModule("MenuBridge")
		local companionLoaded = MenuBridge
			and MenuBridge.IsCompanionAddOnLoaded
			and MenuBridge:IsCompanionAddOnLoaded() == true

		table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_EXTERNAL_MENU_BRIDGE or "External AddOn Menu Bridge", "SETTINGS_EXTERNAL_MENU_BRIDGE"))
		table.insert(
			allFrames,
			Components:CreateLabel(
				tab,
				L.SETTINGS_EXTERNAL_MENU_BRIDGE_DESC
					or "Adds compatible AddOn actions to supported BetterFriendlist context menus.",
				true
			)
		)

		local bridgeToggle = Components:CreateCheckbox(tab, {
			label = L.SETTINGS_EXTERNAL_MENU_BRIDGE or "External AddOn Menu Bridge",
			initialValue = BetterFriendlistDB.externalMenuBridgeEnabled ~= false,
			disabled = not companionLoaded,
			callback = function(checked)
				local DB = GetDB()
				if not DB then
					return
				end
				DB:Set("externalMenuBridgeEnabled", checked == true)
				if MenuBridge and MenuBridge.RefreshEnabledState then
					MenuBridge:RefreshEnabledState()
				end
			end,
			tooltipTitle = L.SETTINGS_EXTERNAL_MENU_BRIDGE or "External AddOn Menu Bridge",
			tooltipDesc = companionLoaded
				and (L.SETTINGS_EXTERNAL_MENU_BRIDGE_DESC
					or "Adds compatible AddOn actions to supported BetterFriendlist context menus.")
				or (L.SETTINGS_EXTERNAL_MENU_BRIDGE_REQUIRES_ADDON
					or "This setting can only be used when the BetterFriendlist Menu Bridge addon is also enabled."),
		})
		table.insert(allFrames, bridgeToggle)

		if not companionLoaded then
			table.insert(
				allFrames,
				Components:CreateLabel(
					tab,
					L.SETTINGS_EXTERNAL_MENU_BRIDGE_REQUIRES_ADDON
						or "This setting can only be used when the BetterFriendlist Menu Bridge addon is also enabled.",
					true,
					{ r = 1, g = 0.2, b = 0.2, a = 1 }
				)
			)
		end

		table.insert(allFrames, Components:CreateSpacer(tab))
	end

	-- ===========================================
	-- Beta Features Section
	-- ===========================================
	local betaFeaturesHeader = Components:CreateHeader(tab, "|cffff8800" .. L.SETTINGS_BETA_FEATURES_TITLE .. "|r", "SETTINGS_BETA_FEATURES_TITLE")
	RegisterLegacySection(self, "betaFeatures", betaFeaturesHeader)
	table.insert(allFrames, betaFeaturesHeader)

	-- Beta features description
	table.insert(allFrames, Components:CreateLabel(tab, L.SETTINGS_BETA_FEATURES_DESC, true))

	-- Warning icon + text container
	local warningFrame = BuildFrame("advanced.warningFrame", "Frame", nil, tab)
	warningFrame:SetHeight(45)
	warningFrame:SetPoint("LEFT", 20, 0)
	warningFrame:SetPoint("RIGHT", -20, 0)

	local warningIcon = BuildRegion("advanced.warningIcon", warningFrame, "Texture", nil, "ARTWORK")
	warningIcon:SetSize(16, 16)
	warningIcon:SetPoint("TOPLEFT", 0, -2)
	warningIcon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\alert-triangle")
	warningIcon:SetVertexColor(1, 0.65, 0)

	local warningText = BuildRegion("advanced.warningText", warningFrame, "FontString", nil, "ARTWORK", "BetterFriendlistFontNormalSmall")
	warningText:SetPoint("LEFT", warningIcon, "RIGHT", 6, 0)
	warningText:SetPoint("RIGHT", warningFrame, "RIGHT", 0, 0)
	warningText:SetJustifyH("LEFT")
	warningText:SetWordWrap(true)
	warningText:SetText(L.SETTINGS_BETA_FEATURES_WARNING)
	warningText:SetTextColor(1, 0.53, 0) -- Orange

	table.insert(allFrames, warningFrame)

	-- Enable Beta Features Toggle
	local betaToggle = Components:CreateCheckbox(
		tab,
		L.SETTINGS_BETA_FEATURES_ENABLE,
		BetterFriendlistDB.enableBetaFeatures or false,
		function(checked)
			local DB = GetDB()
			if not DB then
				return
			end

			local ThemeManager = BFL:GetModule("ThemeManager")
			local oldStoredTheme = DB:Get("theme", "blizzard")
			local oldEffectiveTheme = BFL.GetEffectiveTheme and BFL:GetEffectiveTheme() or oldStoredTheme
			DB:Set("enableBetaFeatures", checked)
			if not checked then
				local filters = Settings:GetFilterSortTabHost()
				if filters then filters.bflQuickSession = nil end
				-- Keep stable themes when returning from a disabled beta tab to General.
				-- ElvUI compatibility remains synced through the theme setting.
				-- Keep oldStoredTheme/oldEffectiveTheme so legacy ElvUI survives the toggle.
				-- Dark and Custom are refreshed through ApplyCurrentTheme below.
				-- ThemeManager:SetTheme("blizzard") is intentionally not called here.
				-- Beta Features now only gates the remaining experimental tabs and toggles.
				if oldStoredTheme == "elvui" or oldEffectiveTheme == "elvui" or DB:Get("enableElvUISkin", false) == true then
					DB:Set("enableElvUISkin", true)
					DB:Set("theme", "elvui")
					if ThemeManager and ThemeManager.ApplyCurrentTheme then
						ThemeManager:ApplyCurrentTheme("beta-disabled-elvui-legacy")
					end
				elseif ThemeManager and ThemeManager.ApplyCurrentTheme then
					ThemeManager:ApplyCurrentTheme("beta-disabled")
				end

				local betaTabIds = GetBetaTabIds()
				for _, betaTabId in ipairs(betaTabIds) do
					if Settings:GetCurrentCategory() == betaTabId then
						self:SelectCategory(1)
						break
					end
				end
			else
				if DB:Get("enableElvUISkin", false) == true and DB:Get("theme", "blizzard") == "blizzard" then
					DB:Set("theme", "elvui")
				end
				if ThemeManager and ThemeManager.ApplyCurrentTheme then
					ThemeManager:ApplyCurrentTheme("beta-enabled")
				end
			end

			local Registry = BFL:GetModule("FilterSortRegistry")
			if Registry and Registry.NormalizeCurrentSelections then
				Registry:NormalizeCurrentSelections()
			end
			if BFL.ForceRefreshFriendsList then
				BFL:ForceRefreshFriendsList()
			end

			-- Refresh Settings UI (show/hide Beta tabs)
			if BetterFriendlistSettings_RefreshTabs then
				BetterFriendlistSettings_RefreshTabs()
			end
			if Settings:GetCurrentCategory() == 1 then
				self:RefreshGeneralTab()
			elseif Settings:GetCurrentCategory() == 12 then
				self:RefreshGuildTab()
			end

			self:RefreshGuildTabVisibility()

			-- User feedback
			if checked then
				BFL:DebugPrint(L.SETTINGS_BETA_FEATURES_ENABLED)
				BFL:DebugPrint(L.SETTINGS_BETA_TABS_VISIBLE)
			else
				BFL:DebugPrint(L.SETTINGS_BETA_FEATURES_DISABLED)
				BFL:DebugPrint(L.SETTINGS_BETA_TABS_HIDDEN)
			end

			-- Data Broker is stable now; only ElvUI theme fallback may request a reload above.
			if Settings:GetCurrentCategory() == 4 then
				self:RefreshAdvancedTab()
			end
		end
	)
	betaToggle:SetTooltip(L.SETTINGS_BETA_FEATURES_TITLE, L.SETTINGS_BETA_FEATURES_TOOLTIP)
	table.insert(allFrames, betaToggle)

	-- Beta feature list (informational)
	-- Only show if there are actual beta features
	local hasBetaFeatures = false
	for _, tabDef in ipairs(TAB_DEFINITIONS) do
		if tabDef.beta and IsTabAvailableForClient(tabDef) then
			hasBetaFeatures = true
			break
		end
	end

	if hasBetaFeatures then
		local listContainer = BuildFrame("advanced.listContainer", "Frame", nil, tab)
		listContainer:SetPoint("LEFT", 20, 0)
		listContainer:SetPoint("RIGHT", -20, 0)

		local featureListTitle = BuildRegion("advanced.featureListTitle", listContainer, "FontString", nil, "ARTWORK", "BetterFriendlistFontNormal")
		featureListTitle:SetPoint("TOPLEFT", 0, 0)
		featureListTitle:SetText(L.SETTINGS_BETA_FEATURES_LIST)
		featureListTitle:SetTextColor(1, 0.53, 0) -- Orange

		-- Dynamic list from TAB_DEFINITIONS
		local listY = -20

		for _, tabDef in ipairs(TAB_DEFINITIONS) do
			if tabDef.beta and IsTabAvailableForClient(tabDef) then
				local icon = BuildRegion("advanced.icon", listContainer, "Texture", nil, "ARTWORK")
				icon:SetSize(14, 14)
				icon:SetPoint("TOPLEFT", 5, listY)
				icon:SetTexture(tabDef.icon)
				icon:SetVertexColor(1, 0.53, 0) -- Orange

				local text = BuildRegion("advanced.text", listContainer, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlightSmall")
				text:SetPoint("LEFT", icon, "RIGHT", 6, 0)
				text:SetPoint("TOP", icon, "TOP", 0, -1)
				text:SetText(tabDef.name)

				listY = listY - 18
			end
		end
		listContainer:SetHeight(math.abs(listY) + 10)
		table.insert(allFrames, listContainer)
	end

	if IsLegacyReviewActive() then
		local DB = GetDB()
		table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_LEGACY_DIAGNOSTICS, "SETTINGS_LEGACY_DIAGNOSTICS"))
		table.insert(allFrames, Components:CreateCheckbox(tab, {
			label = L.SETTINGS_SHOW_BLIZZARD,
			initialValue = DB:Get("showBlizzardOption", false),
			callback = function(val) self:OnShowBlizzardOptionChanged(val) end,
			tooltipTitle = L.SETTINGS_SHOW_BLIZZARD,
			tooltipDesc = L.SETTINGS_SHOW_BLIZZARD_DESC,
		}))
		table.insert(allFrames, Components:CreateCheckbox(tab, {
			label = L.SETTINGS_SHOW_WELCOME_MESSAGE,
			initialValue = DB:Get("showWelcomeMessage", true),
			callback = function(val)
				DB:Set("showWelcomeMessage", val)
			end,
			tooltipTitle = L.SETTINGS_SHOW_WELCOME_MESSAGE,
			tooltipDesc = L.SETTINGS_SHOW_WELCOME_MESSAGE_DESC
				or "Shows the 'BetterFriendlist loaded...' message in chat when you log in or reload.",
		}))
		table.insert(allFrames, Components:CreateCheckbox(tab, {
			label = L.SETTINGS_DEBUG_PRINT,
			initialValue = BFL.debugPrintEnabled,
			callback = function(enabled)
				if enabled ~= (BFL.debugPrintEnabled == true) then
					BFL:ToggleDebugPrint()
				end
			end,
			tooltipTitle = L.SETTINGS_DEBUG_PRINT,
			tooltipDesc = L.SETTINGS_DEBUG_PRINT_DESC,
		}))
	end

	-- Anchor all frames vertically
	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -15)

	-- Store components for cleanup
	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end

-- ===========================================
-- GLOBAL SYNC TAB (Tab ID 6)
-- ===========================================
function Settings:ShowGlobalSyncDeleteAllConfirmation()
	local GlobalSync = BFL:GetModule("GlobalSync")
	if not GlobalSync:IsAvailable() or GlobalSync:GetStoredEntryCount() == 0 then return end
	local database = BetterFriendlistDB and BetterFriendlistDB.GlobalFriends
	StaticPopupDialogs["BFL_GLOBAL_SYNC_DELETE_ALL"] = {
		text = L.GLOBAL_SYNC_DELETE_ALL_CONFIRM,
		button1 = L.BUTTON_DELETE_ALL,
		button2 = L.BUTTON_CANCEL,
		OnAccept = function()
			-- A profile imported while confirmation was open is a different database.
			if not BetterFriendlistDB or BetterFriendlistDB.GlobalFriends ~= database then return end
			GlobalSync:ClearStoredEntries()
			self:RefreshGlobalSyncTab()
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}
	StaticPopup_Show("BFL_GLOBAL_SYNC_DELETE_ALL")
end

function Settings:RefreshGlobalSyncTab()
	local DB = GetDB()
	local GlobalSync = BFL:GetModule("GlobalSync")
	local tab = self:GetGlobalSyncTabHost()
	if not tab or not DB then
		return
	end

	-- Clear existing content
	HideComponentList(tab)
	BeginControlBuild(tab)
	if not GlobalSync:IsAvailable() then return end

	local allFrames = {}

	-- Header: Global Friend Sync
	local header = Components:CreateHeader(tab, L.SETTINGS_TAB_GLOBAL_SYNC or "Global Friend Sync", "SETTINGS_TAB_GLOBAL_SYNC")
	table.insert(allFrames, header)

	-- Description
	local desc = Components:CreateLabel(
		tab,
		L.SETTINGS_GLOBAL_SYNC_DESC,
		true
	)
	desc:SetHeight(math.max(26, desc:GetStringHeight() + 4))
	table.insert(allFrames, desc)

	local deleteAll = Components:CreateButton(tab, L.BUTTON_DELETE_ALL,
		function() self:ShowGlobalSyncDeleteAllConfirmation() end, L.GLOBAL_SYNC_DELETE_ALL_DESC)
	deleteAll:SetEnabled(GlobalSync:GetStoredEntryCount() > 0)
	table.insert(allFrames, deleteAll)

	-- Enable Global Sync
	local enableSync = Components:CreateCheckbox(
		tab,
		L.SETTINGS_GLOBAL_SYNC_ENABLE or "Enable Global Friend Sync",
		DB:Get("enableGlobalSync", false),
		function(val)
			DB:Set("enableGlobalSync", val)
			GlobalSync:CancelSync()
			if val then GlobalSync:OnFriendListUpdate() end
			-- Refresh to update table state if needed
			self:RefreshGlobalSyncTab()
		end
	)
	enableSync:SetTooltip(
		L.SETTINGS_GLOBAL_SYNC_ENABLE or "Enable Global Sync",
		L.SETTINGS_GLOBAL_SYNC_ENABLE_TOOLTIP
	)
	table.insert(allFrames, enableSync)

	local enabled = DB:Get("enableGlobalSync", false)
	local enableDeletion = Components:CreateCheckbox(tab, {
		label = L.SETTINGS_GLOBAL_SYNC_DELETION,
		initialValue = DB:Get("enableGlobalSyncDeletion", false),
		disabled = not enabled,
		callback = function(val)
			if not GlobalSync:IsEnabled() then return end
			DB:Set("enableGlobalSyncDeletion", val)
			GlobalSync:CancelSync()
			GlobalSync:OnFriendListUpdate()
		end,
		tooltipTitle = L.SETTINGS_GLOBAL_SYNC_DELETION,
		tooltipDesc = L.SETTINGS_GLOBAL_SYNC_DELETION_DESC,
	})
	enableDeletion:SetAlpha(enabled and 1 or 0.55)
	table.insert(allFrames, enableDeletion)

	if enabled then
		-- Show Deleted Friends
		local showDeleted = Components:CreateCheckbox(
			tab,
			L.SETTINGS_GLOBAL_SYNC_SHOW_DELETED or "Show Deleted Friends",
			self.showDeletedFriends or false,
			function(val)
				self.showDeletedFriends = val
				self:RefreshGlobalSyncTab()
			end
		)
		showDeleted:SetTooltip(
			L.SETTINGS_GLOBAL_SYNC_SHOW_DELETED_TITLE or "Show Deleted Friends",
			L.SETTINGS_GLOBAL_SYNC_SHOW_DELETED_TOOLTIP
				or "Show friends that have been deleted from the database but are kept for history."
		)
		table.insert(allFrames, showDeleted)

		-- Spacer
		table.insert(allFrames, Components:CreateSpacer(tab))

		-- Header: Synced Friends
		local listHeader = Components:CreateHeader(tab, L.SETTINGS_GLOBAL_SYNC_HEADER or "Synced Friends Database", "SETTINGS_GLOBAL_SYNC_HEADER")
		table.insert(allFrames, listHeader)

		-- Populate Table
		local count = 0
		local rowHeight = 24

		if BetterFriendlistDB.GlobalFriends then
			for faction, friends in pairs(BetterFriendlistDB.GlobalFriends) do
				for key, value in pairs(friends) do
					if GlobalSync:IsLegacyRecord(value) and (value.guid or value.notes or value.lastSeen or value.deleted) then
						-- Check if we should show this friend
						if not value.deleted or self.showDeletedFriends then
							local friendUID = key
							local data = value
							count = count + 1

							local row = BuildFrame(value.deleted and "global-sync-deleted" or "global-sync-friend", "Frame", nil, tab)
							row:SetHeight(rowHeight)
							row:SetPoint("LEFT", 5, 0) -- Maximized width (was 20)
							row:SetPoint("RIGHT", -5, 0) -- Maximized width (was -20)

							-- Background (alternating)
							if count % 2 == 0 then
								local bg = BuildRegion("global-sync.bg", row, "Texture", nil, "BACKGROUND")
								bg:SetAllPoints()
								bg:SetColorTexture(1, 1, 1, 0.05)
							end

							local name, realm = GlobalSync:GetFriendNameAndRealm(friendUID)
							name = name or friendUID
							realm = realm or ""

							-- Name
							local nameText = BuildRegion("global-sync.nameText", row, "FontString", nil, "ARTWORK", "BetterFriendlistFontNormal")
							nameText:SetPoint("LEFT", 5, 0)
							nameText:SetWidth(130) -- Optimized to prevent clipping (was 155)
							nameText:SetJustifyH("LEFT")
							nameText:SetWordWrap(false)
							nameText:SetText(name)

							-- Realm
							local realmText = BuildRegion("global-sync.realmText", row, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlightSmall")
							realmText:SetPoint("LEFT", nameText, "RIGHT", 5, 0)
							realmText:SetWidth(120) -- Optimized to prevent clipping (was 135)
							realmText:SetJustifyH("LEFT")
							realmText:SetWordWrap(false)
							realmText:SetText(realm)

							-- Faction Icon
							local factionIcon = BuildRegion("global-sync.factionIcon", row, "Texture", nil, "ARTWORK")
							factionIcon:SetSize(16, 16)
							factionIcon:SetPoint("LEFT", realmText, "RIGHT", 5, 0)
							if faction == "Alliance" then
								factionIcon:SetTexture("Interface\\FriendsFrame\\PlusManz-Alliance")
							elseif faction == "Horde" then
								factionIcon:SetTexture("Interface\\FriendsFrame\\PlusManz-Horde")
							else
								factionIcon:SetTexture(nil)
							end

							-- Visuals for deleted friends
							if value.deleted then
								nameText:SetTextColor(0.5, 0.5, 0.5)
								realmText:SetTextColor(0.5, 0.5, 0.5)
							end

							-- Action Button (Delete or Restore)
							local restore = value.deleted
							local actionBtn = BuildFrame("global-sync.actionBtn", "Button", nil, row, "CommonSquareIconButtonTemplate")
							actionBtn:SetHitRectInsets(0, 0, 0, 0)
							actionBtn:SetSize(20, 20)
							actionBtn:SetPoint("RIGHT", -5, 0)
							local iconPath = "Interface\\AddOns\\BetterFriendlist\\Icons\\" .. (restore and "rotate-ccw.blp" or "x.blp")
							actionBtn:SetIcon(iconPath)
							actionBtn.Icon:SetSize(14, 14)
							actionBtn.Icon:SetVertexColor(1, 0.82, 0)
							actionBtn:SetHighlightTexture(iconPath, "ADD")
							local actionHighlight = actionBtn:GetHighlightTexture()
							actionHighlight:ClearAllPoints()
							actionHighlight:SetAllPoints(actionBtn.Icon)
							actionHighlight:SetAlpha(0.25)
							-- Keep the base icon button's centered resting position on mouse release.
							actionBtn:SetScript("OnMouseDown", IconButtonMixin.OnMouseDown)
							BindBuildScript(actionBtn, "OnMouseUp", IconButtonMixin.OnMouseUp)
							local function RemovalLabel()
								return GlobalSync:CanPropagateRemoval() and L.GLOBAL_SYNC_REMOVE_ALL or L.GLOBAL_SYNC_REMOVE_STORED
							end
							BindBuildScript(actionBtn, "OnClick", function()
								if restore then
									GlobalSync:RestoreStoredFriend(faction, friendUID)
								else
									local plan = GlobalSync:PlanRemoval(faction, friendUID)
									if not plan or plan.entry ~= data then return end
									if plan.propagate then
										local private = BFL.StreamerMode and BFL.StreamerMode:IsActive()
										local label = private and L.STREAMER_MODE_TITLE or (plan.name or friendUID)
										StaticPopupDialogs["BFL_GLOBAL_SYNC_REMOVE"] = {
											text = L.GLOBAL_SYNC_REMOVE_CONFIRM,
											button1 = L.TOOLTIP_DELETE_FRIEND,
											button2 = L.BUTTON_CANCEL,
											OnAccept = function()
												GlobalSync:DeleteStoredFriend(faction, friendUID, plan)
												self:RefreshGlobalSyncTab()
											end,
											timeout = 0, whileDead = true, hideOnEscape = true,
										}
										StaticPopup_Show("BFL_GLOBAL_SYNC_REMOVE", label)
										return
									end
									GlobalSync:DeleteStoredFriend(faction, friendUID, plan)
								end
								self:RefreshGlobalSyncTab()
							end)
							BindBuildScript(actionBtn, "OnEnter", function(owner)
								BFL_Tooltip:SetOwner(owner, "ANCHOR_RIGHT")
								BFL_Tooltip:SetText(restore and L.TOOLTIP_RESTORE_FRIEND or RemovalLabel())
								BFL_Tooltip:Show()
							end)
							BindBuildScript(actionBtn, "OnLeave", function()
								BFL_Tooltip:Hide()
							end)

							-- Edit Button (Note)
							local editBtn = BuildFrame("global-sync.editBtn", "Button", nil, row)
							editBtn:SetSize(16, 16)
							editBtn:SetPoint("RIGHT", actionBtn, "LEFT", -5, 0)
							editBtn:SetNormalTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
							BindBuildScript(editBtn, "OnClick", function()
								StaticPopupDialogs["BFL_EDIT_GLOBAL_NOTE"] = {
									text = string.format(L.POPUP_EDIT_NOTE_TITLE or "Edit Note for %s", name),
									button1 = L.BUTTON_SAVE or "Save",
									button2 = L.BUTTON_CANCEL or "Cancel",
									hasEditBox = true,
									OnShow = function(self)
										self.EditBox:SetText(data.notes or "")
									end,
									OnAccept = function(self)
										local text = self.EditBox:GetText()
										GlobalSync:SetStoredFriendNote(faction, friendUID, text)
										GlobalSync:OnFriendListUpdate()
									end,
									timeout = 0,
									whileDead = true,
									hideOnEscape = true,
								}
								StaticPopup_Show("BFL_EDIT_GLOBAL_NOTE")
							end)

							BindBuildScript(editBtn, "OnEnter", function(self)
								BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
								BFL_Tooltip:SetText(L.TOOLTIP_EDIT_NOTE or "Edit Note")
								BFL_Tooltip:Show()
							end)
							BindBuildScript(editBtn, "OnLeave", function()
								BFL_Tooltip:Hide()
							end)

							if IsLegacyReviewActive() then
								row.BFL_SearchLabels = { L.TOOLTIP_EDIT_NOTE, restore and L.TOOLTIP_RESTORE_FRIEND or L.TOOLTIP_DELETE_FRIEND }
								row.BFL_SettingDescriptions = {
									L.SETTINGS_GUIDE_SYNC_NOTE,
									restore and L.SETTINGS_GUIDE_SYNC_RESTORE or L.SETTINGS_GUIDE_SYNC_REMOVE,
								}
								row.BFL_SettingSlotCount = 2
								row.BFL_SettingSlotRects = { editBtn, actionBtn }
								row.BFL_SettingsExactSlots = true
								row.BFL_SettingIdentity = faction .. "/" .. friendUID
							end
							table.insert(allFrames, row)
						end
					end
				end
			end
		end
	end

	-- Anchor all frames vertically
	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -5)

	-- Store components for cleanup
	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end

-- Refresh Streamer Mode Tab
function Settings:RefreshStreamerStatus()
	local control = self.streamerProtection
	if not control then return end
	local active = BFL:GetModule("StreamerMode"):IsActive() == true
	control:SetValue(active)
	control.Label:SetText(L.SETTINGS_LEGACY_TASK_STREAM .. "  " .. (active and L.STATUS_ENABLED or L.STATUS_DISABLED))
end

function Settings:RefreshStreamerTab()
	local settingsFrame = Settings:GetLegacyFrame()
	if not settingsFrame or not Components then
		return
	end

	local content = settingsFrame.ContentScrollFrame.Content
	if not content or not content.StreamerTab then
		return
	end

	local tab = content.StreamerTab
	local DB = GetDB()

	-- Clear existing content
	HideComponentList(tab)
	BeginControlBuild(tab)

	local allFrames = {}
	local activeToggle

	-- Title
	local title = Components:CreateHeader(tab, L.STREAMER_MODE_TITLE or "Streamer Mode", "STREAMER_MODE_TITLE")
	table.insert(allFrames, title)

	-- Enable Streamer Mode Toggle
	local enableToggle = Components:CreateCheckbox(
		tab,
		L.SETTINGS_ENABLE_STREAMER_MODE or "Show Streamer Mode Button",
		DB:Get("showStreamerModeButton", true),
		function(checked)
			self:OnShowStreamerModeButtonChanged(checked)
		end
	)
	enableToggle:SetTooltip(L.STREAMER_MODE_TITLE, L.STREAMER_MODE_ENABLE_DESC)
	table.insert(allFrames, enableToggle)

	-- Header: Privacy Options
	table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_PRIVACY_OPTIONS or "Privacy Options", "SETTINGS_PRIVACY_OPTIONS"))

	if IsLegacyReviewActive() then
		local StreamerMode = BFL:GetModule("StreamerMode")
		if StreamerMode then
			activeToggle = Components:CreateCheckbox(tab, {
				label = L.SETTINGS_LEGACY_TASK_STREAM,
				initialValue = StreamerMode:IsActive(),
				callback = function(checked)
					if checked ~= (StreamerMode:IsActive() == true) then
						StreamerMode:Toggle()
					end
				end,
				tooltipTitle = L.STREAMER_MODE_TITLE,
				tooltipDesc = L.SETTINGS_STREAMER_NAME_FORMAT_DESC,
			})
			self.streamerProtection = activeToggle
			self:RefreshStreamerStatus()
			table.insert(allFrames, activeToggle)
		end
	end

	-- 1. Custom Header Text Input
	local headerBox = Components:CreateInput(
		tab,
		L.STREAMER_MODE_HEADER_TEXT or "Custom Header Text",
		DB:Get("streamerModeHeaderText", "Streamer Mode"),
		function(val)
			self:OnStreamerModeHeaderTextChanged(val)
		end
	)
	table.insert(allFrames, headerBox)

	-- 3. Name Formatting Dropdown
	local formatOptions = {
		labels = {
			L.SETTINGS_STREAMER_NAME_FORMAT_BATTLENET or "Force BattleTag",
			L.SETTINGS_STREAMER_NAME_FORMAT_NICKNAME or "Force Nickname",
			L.SETTINGS_STREAMER_NAME_FORMAT_NOTE or "Force Note",
		},
		values = { "battletag", "nickname", "note" },
	}

	local formatDropdown = Components:CreateDropdown(
		tab,
		L.SETTINGS_STREAMER_NAME_FORMAT or "Name Formatting",
		formatOptions,
		function(val)
			return val == DB:Get("streamerModeNameFormat", "battletag")
		end,
		function(val)
			DB:Set("streamerModeNameFormat", val)
			-- Refresh Friends List to update names if active
			local StreamerMode = BFL:GetModule("StreamerMode")
			if StreamerMode and StreamerMode:IsActive() then
				if BFL.ForceRefreshFriendsList then
					BFL:ForceRefreshFriendsList()
				end
			end
		end
	)
	if IsLegacyReviewActive() and Components:IsModernDropdown(formatDropdown.DropDown) then
		enableToggle.checkBox:SetPoint("RIGHT", enableToggle, "RIGHT", 0, 0)
		if activeToggle then activeToggle.checkBox:SetPoint("RIGHT", activeToggle, "RIGHT", 0, 0) end
	end
	-- Add tooltip
	if formatDropdown.SetTooltip then
		formatDropdown:SetTooltip(L.SETTINGS_STREAMER_NAME_FORMAT, L.SETTINGS_STREAMER_NAME_FORMAT_DESC)
	end
	table.insert(allFrames, formatDropdown)

	-- Anchor all frames vertically
	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -5)

	-- Store components for cleanup
	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end

-- Refresh Raid Tab
function Settings:RefreshRaidTab()
	local settingsFrame = Settings:GetLegacyFrame()
	if not settingsFrame or not Components then
		return
	end

	local content = settingsFrame.ContentScrollFrame.Content
	if not content or not content.RaidTab then
		return
	end

	local tab = content.RaidTab
	local DB = GetDB()
	if not DB then
		return
	end

	-- Clear existing content
	HideComponentList(tab)
	BeginControlBuild(tab)

	local allFrames = {}

	-- Header
	local header = Components:CreateHeader(tab, L.SETTINGS_TAB_RAID or "Raid & Group", "SETTINGS_TAB_RAID")
	table.insert(allFrames, header)

	-- Description
	local desc = Components:CreateLabel(
		tab,
		L.SETTINGS_RAID_DESC or "Configure shortcuts for raid and group management actions on the Raid Frame.",
		true
	)
	table.insert(allFrames, desc)

	-- Spacer
	table.insert(allFrames, Components:CreateSpacer(tab))

	local readyCheckToggle = Components:CreateCheckbox(tab, {
		label = L.SETTINGS_RAID_ENABLE_READY_CHECK_BUTTON or "Enable Ready Check Button",
		initialValue = DB:Get("enableReadyCheckButton", false),
		callback = function(val)
			DB:Set("enableReadyCheckButton", val)
			if BetterRaidFrame_UpdateControlPanelButtons then
				BetterRaidFrame_UpdateControlPanelButtons()
			end
			local RaidFrame = BFL:GetModule("RaidFrame")
			if RaidFrame and RaidFrame.UpdateControlPanelLayout then
				RaidFrame:UpdateControlPanelLayout()
			end
		end,
		tooltipTitle = L.SETTINGS_RAID_ENABLE_READY_CHECK_BUTTON or "Enable Ready Check Button",
		tooltipDesc = L.SETTINGS_RAID_ENABLE_READY_CHECK_BUTTON_DESC
			or "Show a compact ready check button next to Raid Info in the Raid tab.",
	})
	table.insert(allFrames, readyCheckToggle)

	table.insert(allFrames, Components:CreateSpacer(tab))
	table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_RAID_SHORTCUTS_TITLE or "Raid Shortcuts", "SETTINGS_RAID_SHORTCUTS_TITLE"))

	-- Shortcuts Configuration
	local shortcuts = DB:Get("raidShortcuts") or {}

	-- Helper Options
	local modifierOptions = {
		labels = {
			L.SETTINGS_RAID_MODIFIER_NONE or "None",
			"Shift",
			"Ctrl",
			"Alt",
			"Shift+Ctrl",
			"Shift+Alt",
			"Ctrl+Alt",
		},
		values = { "NONE", "SHIFT", "CTRL", "ALT", "SHIFT-CTRL", "SHIFT-ALT", "CTRL-ALT" },
	}

	local buttonOptions = {
		labels = {
			L.SETTINGS_RAID_MOUSE_LEFT or "Left Click",
			L.SETTINGS_RAID_MOUSE_RIGHT or "Right Click",
			L.SETTINGS_RAID_MOUSE_MIDDLE or "Middle Click",
			"Button 4",
			"Button 5",
		},
		values = { "LeftButton", "RightButton", "Button3", "Button4", "Button5" },
	}

	-- Helper function to create rows
	local function CreateShortcutRow(actionName, actionKey)
		local isEnabled = DB:Get("raidShortcutEnabled_" .. actionKey, true)

		local currentMod = "NONE"
		local currentBtn = "LeftButton"
		if shortcuts[actionKey] then
			currentMod = shortcuts[actionKey].modifier or "NONE"
			currentBtn = shortcuts[actionKey].button or "LeftButton"
		end

		-- Row container
		local row = BuildFrame("raid.row", "Frame", nil, tab)
		row.BFL_SearchLabels = { actionName }
		local reviewActive = IsLegacyReviewActive()
		local sample = { raid = actionKey, social = "raidActions", mod = currentMod, button = currentBtn,
			modifiers = modifierOptions, buttons = buttonOptions }
		if reviewActive then
			row.BFL_Comparison = { setmetatable({ "raidShortcutEnabled_" .. actionKey, binary = true, identity = actionKey }, { __index = sample }) }
		end
		row:SetHeight(40)
		row:SetPoint("LEFT", 0, 0)
		row:SetPoint("RIGHT", 0, 0)

		-- Checkbox (Manual creation for Left-Alignment)
		local template = "SettingsCheckboxTemplate"
		if BFL.IsClassic then
			template = "InterfaceOptionsCheckButtonTemplate"
		end

		local checkbox = BuildFrame("raid.checkbox", "CheckButton", nil, row, template)
		checkbox:SetSize(26, 26)
		checkbox:SetPoint("LEFT", 0, 0)
		checkbox:SetChecked(isEnabled)

		-- Fix text regions in template
		if checkbox.Text then
			checkbox.Text:SetText("")
		end
		if checkbox.SetText then
			checkbox:SetText("")
		end
		local regions = { checkbox:GetRegions() }
		for _, region in ipairs(regions) do
			if region:GetObjectType() == "FontString" then
				region:SetText("")
			end
		end

		-- Disable highlighting when hovering (no tooltip)
		BindBuildScript(checkbox, "OnEnter", function() end)

		BindBuildScript(checkbox, "OnClick", function(self)
			local val = self:GetChecked()
			DB:Set("raidShortcutEnabled_" .. actionKey, val)

			-- Live refresh: Update all raid buttons
			local RaidFrame = BFL:GetModule("RaidFrame")
			if RaidFrame then
				RaidFrame:UpdateAllMemberButtons()
			end

			-- Refresh tab to show/hide shortcut options
			C_Timer.After(0.05, function()
				Settings:RefreshRaidTab()
			end)
		end)

		-- Label
		local label = BuildRegion("raid.label", row, "FontString", nil, "ARTWORK", "BetterFriendlistFontHighlight")
		label:SetPoint("LEFT", checkbox, "RIGHT", 5, 0)
		label:SetJustifyH("LEFT")
		label:SetText(actionName)
		label:SetWordWrap(true)
		-- Reserve two dropdowns and their spacing even with the preview docked.
		local function FitShortcut(holder, width)
			if width < 1 then return end
			label:SetWidth(math.max(1, width - (isEnabled and 278 or 42)))
			local height = math.max(40, label:GetStringHeight() + 8)
			if holder:GetHeight() ~= height then holder:SetHeight(height) end
		end
		BindBuildScript(row, "OnSizeChanged", FitShortcut)
		FitShortcut(row, row:GetWidth())

		-- Validation Function
		local function IsReservedCombination(mod, btn)
			-- Reserved: LeftClick (Drag&Drop), RightClick (Menu), Ctrl+LeftClick (Multi-Select)
			if mod == "NONE" and btn == "LeftButton" then
				return true
			end
			if mod == "NONE" and btn == "RightButton" then
				return true
			end
			if mod == "CTRL" and btn == "LeftButton" then
				return true
			end
			return false
		end

		-- Get valid modifiers for a button
		local function GetValidModifiersForButton(btn)
			local validLabels = {}
			local validValues = {}
			for i = 1, #modifierOptions.values do
				if not IsReservedCombination(modifierOptions.values[i], btn) then
					table.insert(validLabels, modifierOptions.labels[i])
					table.insert(validValues, modifierOptions.values[i])
				end
			end
			return { labels = validLabels, values = validValues }
		end

		-- Get valid buttons for a modifier
		local function GetValidButtonsForModifier(mod)
			local validLabels = {}
			local validValues = {}
			for i = 1, #buttonOptions.values do
				if not IsReservedCombination(mod, buttonOptions.values[i]) then
					table.insert(validLabels, buttonOptions.labels[i])
					table.insert(validValues, buttonOptions.values[i])
				end
			end
			return { labels = validLabels, values = validValues }
		end

		local function ValidateShortcut(mod, btn)
			return not IsReservedCombination(mod, btn)
		end

		-- Only show dropdowns if enabled
		if isEnabled then
			-- Get current shortcuts
			local s = DB:Get("raidShortcuts") or {}

			-- Modifier Dropdown (dynamically filtered)
			local currentBtn = s[actionKey] and s[actionKey].button or "LeftButton"
			local validModifiers = GetValidModifiersForButton(currentBtn)

			local modDropdown = Components:CreateDropdown(
				row,
				"",
				validModifiers, -- Use filtered list
				function(val)
					local s = DB:Get("raidShortcuts") or {}
					local m = "NONE"
					if s[actionKey] then
						m = s[actionKey].modifier or "NONE"
					end
					return val == m
				end,
				function(val)
					-- Snapshot update
					local s = DB:Get("raidShortcuts") or {}
					if not s[actionKey] then
						s[actionKey] = {}
					end

					local currentBtnVal = s[actionKey].button or "LeftButton"
					if not ValidateShortcut(val, currentBtnVal) then
						Settings:RefreshRaidTab() -- Reset UI
						return
					end

					s[actionKey].modifier = val
					DB:Set("raidShortcuts", s)

					-- Live refresh: Update all raid buttons
					local RaidFrame = BFL:GetModule("RaidFrame")
					if RaidFrame then
						RaidFrame:UpdateAllMemberButtons()
					end

					-- Refresh button dropdown (modifier changed, button options may change)
					C_Timer.After(0.05, function()
						Settings:RefreshRaidTab()
					end)
				end
			)
			-- MANUAL LAYOUT FIX: Disable auto-layout to prevent 170px width enforcement
			BindBuildScript(modDropdown, "OnSizeChanged", nil)
			modDropdown:ClearAllPoints()
			modDropdown:SetPoint("LEFT", label, "RIGHT", 5, 0)
			modDropdown:SetWidth(115)
			modDropdown:SetScale(1)
			modDropdown.Label:Hide()

			local ddMod = modDropdown.DropDown
			ddMod:ClearAllPoints()
			local ddModIsModern = BFL.IsModernDropdown(ddMod)
			if not ddModIsModern then
				BFL.SetDropdownWidth(ddMod, 95)
				ddMod:SetPoint("TOPLEFT", modDropdown, "TOPLEFT", -15, -2)
			else
				ddMod:SetPoint("LEFT", modDropdown, "LEFT", 0, 0)
				ddMod:SetWidth(115)
			end

			-- Button Dropdown (dynamically filtered)
			local currentMod = s[actionKey] and s[actionKey].modifier or "NONE"
			local validButtons = GetValidButtonsForModifier(currentMod)

			local btnDropdown = Components:CreateDropdown(
				row,
				"",
				validButtons, -- Use filtered list
				function(val)
					local s = DB:Get("raidShortcuts") or {}
					local b = "LeftButton"
					if s[actionKey] then
						b = s[actionKey].button or "LeftButton"
					end
					return val == b
				end,
				function(val)
					local s = DB:Get("raidShortcuts") or {}
					if not s[actionKey] then
						s[actionKey] = {}
					end

					local currentModVal = s[actionKey].modifier or "NONE"
					if not ValidateShortcut(currentModVal, val) then
						Settings:RefreshRaidTab() -- Reset UI
						return
					end

					s[actionKey].button = val
					DB:Set("raidShortcuts", s)

					-- Live refresh: Update all raid buttons
					local RaidFrame = BFL:GetModule("RaidFrame")
					if RaidFrame then
						RaidFrame:UpdateAllMemberButtons()
					end

					-- Refresh modifier dropdown (button changed, modifier options may change)
					C_Timer.After(0.05, function()
						Settings:RefreshRaidTab()
					end)
				end
			)
			-- MANUAL LAYOUT FIX: Disable auto-layout
			BindBuildScript(btnDropdown, "OnSizeChanged", nil)
			btnDropdown:ClearAllPoints()
			btnDropdown:SetPoint("LEFT", modDropdown, "RIGHT", 5, 0)
			btnDropdown:SetWidth(115)
			btnDropdown:SetScale(1)
			btnDropdown.Label:Hide()

			local ddBtn = btnDropdown.DropDown
			ddBtn:ClearAllPoints()
			local ddBtnIsModern = BFL.IsModernDropdown(ddBtn)
			if not ddBtnIsModern then
				BFL.SetDropdownWidth(ddBtn, 95)
				ddBtn:SetPoint("TOPLEFT", btnDropdown, "TOPLEFT", -15, -2)
			else
				ddBtn:SetPoint("LEFT", btnDropdown, "LEFT", 0, 0)
				ddBtn:SetWidth(115)
			end

			if reviewActive then
				row.BFL_SettingSlotCount = 3
				row.BFL_SettingSlotControls = { label, modDropdown, btnDropdown }
				row.BFL_SearchLabels[2] = actionName .. " · " .. L.SETTINGS_RAID_MODIFIER_LABEL
				row.BFL_SearchLabels[3] = actionName .. " · " .. L.SETTINGS_RAID_BUTTON_LABEL
				row.BFL_Comparison[2] = setmetatable({ "modifier", control = modDropdown, identity = actionKey }, { __index = sample })
				row.BFL_Comparison[3] = setmetatable({ "button", control = btnDropdown, identity = actionKey }, { __index = sample })
			end
		end

		table.insert(allFrames, row)
	end

	-- Create rows
	CreateShortcutRow(L.SETTINGS_RAID_ACTION_MAIN_TANK or "Set Main Tank", "mainTank")
	CreateShortcutRow(L.SETTINGS_RAID_ACTION_MAIN_ASSIST or "Set Main Assist", "mainAssist")
	CreateShortcutRow(L.SETTINGS_RAID_ACTION_RAID_LEAD or "Set Raid Leader", "lead")
	CreateShortcutRow(L.SETTINGS_RAID_ACTION_PROMOTE or "Promo/Demote Assistant", "promote")

	-- Warning about reloading/combat
	table.insert(allFrames, Components:CreateSpacer(tab))
	local warning = Components:CreateLabel(
		tab,
		L.SETTINGS_RAID_WARNING or "Note: Shortcuts are secure actions and update immediately (when out of combat).",
		true
	)
	warning:SetTextColor(0.7, 0.7, 0.7)
	table.insert(allFrames, warning)

	local AutoRaidAssist = BFL:GetModule("AutoRaidAssist")
	if AutoRaidAssist and AutoRaidAssist.RenderSettingsPage then
		table.insert(allFrames, Components:CreateSpacer(tab))
		table.insert(allFrames, Components:CreateHeader(tab, L.AUTO_RAID_ASSIST_TITLE or "Auto Raid Assist", "AUTO_RAID_ASSIST_TITLE"))
		table.insert(
			allFrames,
			Components:CreateLabel(
				tab,
				L.AUTO_RAID_ASSIST_DESC
					or "Automatically promote selected friends and characters to raid assistant when they join your raid.",
				true
			)
		)

		local autoRaidAssistContainer = BuildFrame("raid.autoRaidAssistContainer", "Frame", nil, tab)
		autoRaidAssistContainer:SetPoint("LEFT", 0, 0)
		autoRaidAssistContainer:SetPoint("RIGHT", 0, 0)
		autoRaidAssistContainer:SetHeight(AutoRaidAssist:GetSettingsPageHeight())
		local handle = autoRaidAssistContainer.BFL_AutoAssistEditor
		if handle then
			handle:Refresh()
		else
			handle = AutoRaidAssist:RenderSettingsPage(autoRaidAssistContainer, { variant = "legacy" })
			autoRaidAssistContainer.BFL_AutoAssistEditor = handle
		end
		if IsLegacyReviewActive() and handle then
			autoRaidAssistContainer.BFL_ReviewChildren = handle.guideRows
		end
		table.insert(allFrames, autoRaidAssistContainer)
	end

	-- Anchor
	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -5)

	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end

-- ========================================
-- WHO Tab
-- ========================================
function Settings:RefreshWhoTab()
	local settingsFrame = Settings:GetLegacyFrame()
	if not settingsFrame or not Components then
		return
	end

	local content = settingsFrame.ContentScrollFrame.Content
	if not content or not content.WhoTab then
		return
	end

	local tab = content.WhoTab
	local DB = GetDB()
	if not DB then
		return
	end

	-- Clear existing content
	HideComponentList(tab)
	BeginControlBuild(tab)

	local allFrames = {}
	local L = BFL.L

	-- Header
	local header = Components:CreateHeader(tab, L.SETTINGS_TAB_WHO or "Who", "SETTINGS_TAB_WHO")
	table.insert(allFrames, header)

	-- Description
	local desc = Components:CreateLabel(
		tab,
		L.WHO_SETTINGS_DESC or "Configure the appearance and behavior of the Who search results.",
		true
	)
	table.insert(allFrames, desc)

	table.insert(allFrames, Components:CreateSpacer(tab))

	-- Visual Options
	local visualHeader = Components:CreateHeader(tab, L.WHO_SETTINGS_VISUAL_HEADER or "Visual", "WHO_SETTINGS_VISUAL_HEADER")
	table.insert(allFrames, visualHeader)

	-- Show Class Icons
	local classIconsCb = Components:CreateCheckbox(
		tab,
		L.WHO_SETTINGS_CLASS_ICONS or "Show Class Icons",
		DB:Get("whoShowClassIcons", true),
		function(val)
			DB:Set("whoShowClassIcons", val)
			local WhoFrameModule = BFL:GetModule("WhoFrame")
			if WhoFrameModule then
				if WhoFrameModule.UpdateResponsiveLayout then WhoFrameModule:UpdateResponsiveLayout() end
				WhoFrameModule:Update(true)
			end
		end
	)
	classIconsCb:SetTooltip(
		L.WHO_SETTINGS_CLASS_ICONS or "Show Class Icons",
		L.WHO_SETTINGS_CLASS_ICONS_DESC or "Display class icons next to player names."
	)
	table.insert(allFrames, classIconsCb)

	-- Class-Colored Names
	local classColorsCb = Components:CreateCheckbox(
		tab,
		L.WHO_SETTINGS_CLASS_COLORS or "Class-Colored Names",
		DB:Get("whoClassColorNames", true),
		function(val)
			DB:Set("whoClassColorNames", val)
			local WhoFrameModule = BFL:GetModule("WhoFrame")
			if WhoFrameModule then
				WhoFrameModule:Update(true)
			end
		end
	)
	classColorsCb:SetTooltip(
		L.WHO_SETTINGS_CLASS_COLORS or "Class-Colored Names",
		L.WHO_SETTINGS_CLASS_COLORS_DESC or "Color player names by their class."
	)
	table.insert(allFrames, classColorsCb)

	-- Level Difficulty Colors
	local levelColorsCb = Components:CreateCheckbox(
		tab,
		L.WHO_SETTINGS_LEVEL_COLORS or "Level Difficulty Colors",
		DB:Get("whoLevelColors", true),
		function(val)
			DB:Set("whoLevelColors", val)
			local WhoFrameModule = BFL:GetModule("WhoFrame")
			if WhoFrameModule then
				WhoFrameModule:Update(true)
			end
		end
	)
	levelColorsCb:SetTooltip(
		L.WHO_SETTINGS_LEVEL_COLORS or "Level Difficulty Colors",
		L.WHO_SETTINGS_LEVEL_COLORS_DESC or "Color levels by difficulty relative to your level."
	)
	table.insert(allFrames, levelColorsCb)

	-- Zebra Stripes
	local zebraCb = Components:CreateCheckbox(
		tab,
		L.WHO_SETTINGS_ZEBRA or "Alternating Row Background",
		DB:Get("whoZebraStripes", true),
		function(val)
			DB:Set("whoZebraStripes", val)
			local WhoFrameModule = BFL:GetModule("WhoFrame")
			if WhoFrameModule then
				WhoFrameModule:Update(true)
			end
		end
	)
	zebraCb:SetTooltip(
		L.WHO_SETTINGS_ZEBRA or "Alternating Row Background",
		L.WHO_SETTINGS_ZEBRA_DESC or "Show subtle alternating row backgrounds for readability."
	)
	table.insert(allFrames, zebraCb)

	local zebraStrengthSlider = Components:CreateSlider(tab, L.SETTINGS_WHO_ZEBRA_STRIPE_STRENGTH or "Alternating Row Strength", 0, 1,
		DB:Get("whoZebraStripeStrength", 0.3), function(value)
			return string.format("%d%%", math.floor((tonumber(value) or 0) * 100 + 0.5))
		end, function(value)
			DB:Set("whoZebraStripeStrength", value)
			local WhoFrameModule = BFL:GetModule("WhoFrame")
			if WhoFrameModule then
				WhoFrameModule:Update(true)
			end
		end)
	zebraStrengthSlider:SetStep(0.01)
	table.insert(allFrames, zebraStrengthSlider)

	table.insert(allFrames, Components:CreateSpacer(tab))

	-- Behavior Options
	local behaviorHeader = Components:CreateHeader(tab, L.WHO_SETTINGS_BEHAVIOR_HEADER or "Behavior", "WHO_SETTINGS_BEHAVIOR_HEADER")
	table.insert(allFrames, behaviorHeader)

	-- Double-Click Action
	table.insert(
		allFrames,
		Components:CreateDropdown(tab, L.WHO_SETTINGS_DOUBLE_CLICK or "Double-Click Action", {
			labels = {
				L.WHO_DOUBLE_CLICK_WHISPER or "Whisper",
				L.WHO_DOUBLE_CLICK_INVITE or "Invite to Group",
			},
			values = { "whisper", "invite" },
		}, function(val)
			return val == (DB:Get("whoDoubleClickAction", "whisper") == "invite" and "invite" or "whisper")
		end, function(val)
			DB:Set("whoDoubleClickAction", val)
		end)
	)

	if BFL.IsForever then
		table.insert(allFrames, Components:CreateCheckbox(tab, {
			label = L.WHO_SETTINGS_OPEN_ON_CHAT_SHIFT_CLICK,
			initialValue = DB:Get("whoOpenOnChatShiftClick", false) == true,
			callback = function(enabled) DB:Set("whoOpenOnChatShiftClick", enabled == true) end,
			tooltipTitle = L.WHO_SETTINGS_OPEN_ON_CHAT_SHIFT_CLICK,
			tooltipDesc = L.WHO_SETTINGS_OPEN_ON_CHAT_SHIFT_CLICK_DESC,
		}))
	end

	local WhoSearches = IsLegacyReviewActive() and BFL:GetModule("WhoSearches")
	if WhoSearches then
		local history = Components:CreateCheckbox(tab, {
			label = L.WHO_HISTORY_ENABLED,
			initialValue = DB:Get("whoSearchHistoryEnabled", true),
			callback = function(enabled) WhoSearches:SetHistoryEnabled(enabled) end,
			tooltipTitle = L.WHO_HISTORY_ENABLED,
			tooltipDesc = L.SETTINGS_LEGACY_WHO_HISTORY_DESC,
		})
		table.insert(allFrames, history)

		local historyLimit = Components:CreateSlider(
			tab,
			L.SETTINGS_LEGACY_WHO_HISTORY_LIMIT,
			1,
			WhoSearches:GetHistoryLimitCap(),
			DB:Get("whoSearchHistoryMax", 8),
			function(value) return tostring(math.floor(value)) end,
			function(value) DB:Set("whoSearchHistoryMax", math.floor(value)) end
		)
		historyLimit:SetStep(1)
		table.insert(allFrames, historyLimit)
		table.insert(allFrames, Components:CreateLabel(tab, L.SETTINGS_LEGACY_WHO_HISTORY_LIMIT_DESC, true))
	end

	-- Anchor
	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -5)

	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end

-- Shared control builders for the companion Settings pages.
internals.BeginControlBuild = BeginControlBuild
internals.BindBuildScript = BindBuildScript
internals.BuildFrame = BuildFrame
internals.CreateFontFlagsDropdown = CreateFontFlagsDropdown
internals.FinishControlBuild = FinishControlBuild
internals.GetDB = GetDB
internals.GetLegacyFontOptions = GetLegacyFontOptions
internals.IsLegacyReviewActive = IsLegacyReviewActive
internals.LegacyOrderOptions = LegacyOrderOptions
internals.CenterNumericInput = CenterNumericInput
internals.DisableLegacyDropdown = DisableLegacyDropdown
internals.GetGroups = GetGroups
internals.RegisterLegacySection = RegisterLegacySection
internals.BuildRegion = BuildRegion
