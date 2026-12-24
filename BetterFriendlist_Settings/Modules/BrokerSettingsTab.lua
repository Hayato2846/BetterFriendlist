-- Friend and guild data broker settings.
local _, BFL = ...
local L = BFL.L or BFL_L
local Components = BFL.SettingsComponents
local Settings = BFL:GetModule("Settings")
local internals = Settings.internals
local BeginControlBuild = internals.BeginControlBuild
local BindBuildScript = internals.BindBuildScript
local BuildFrame = internals.BuildFrame
local CreateFontFlagsDropdown = internals.CreateFontFlagsDropdown
local FinishControlBuild = internals.FinishControlBuild
local GetDB = internals.GetDB
local GetLegacyFontOptions = internals.GetLegacyFontOptions
local HideComponentList = internals.HideComponentList
local IsLegacyReviewActive = internals.IsLegacyReviewActive
local LegacyOrderOptions = internals.LegacyOrderOptions

local function AppendEnableHint(allFrames, tab, review, enabled)
	if review and not enabled then
		table.insert(allFrames, Components:CreateLabel(tab, L.SETTINGS_LEGACY_BROKER_ENABLE_HINT, true))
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

local function ShowBrokerReloadPrompt(dialog, enabled)
	local statusText = enabled and "|cff00ff00" .. (L.STATUS_ENABLED or "ENABLED") .. "|r"
		or "|cffff0000" .. (L.STATUS_DISABLED or "DISABLED") .. "|r"
	StaticPopupDialogs[dialog] = {
		text = string.format(
			L.BROKER_SETTINGS_RELOAD_TEXT
				or "Data Broker has been %s.\n\nA UI reload is required for this change to take effect.\n\nReload now?",
			statusText
		),
		button1 = L.BROKER_SETTINGS_RELOAD_BTN or "Reload Now",
		button2 = L.BROKER_SETTINGS_RELOAD_CANCEL or "Later",
		OnAccept = function()
			ReloadUI()
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}
	StaticPopup_Show(dialog)
end

local function OrderBrokerColumns(available, savedOrder)
	if not savedOrder or #savedOrder == 0 then return available end
	local ordered = {}
	for _, key in ipairs(savedOrder) do
		for _, column in ipairs(available) do
			if column.key == key then
				ordered[#ordered + 1] = column
				break
			end
		end
	end
	for _, column in ipairs(available) do
		local exists = false
		for _, entry in ipairs(ordered) do
			if entry.key == column.key then
				exists = true
				break
			end
		end
		if not exists then ordered[#ordered + 1] = column end
	end
	return ordered
end

local function IgnoreCheckboxHover() end

local function AppendBrokerColumnControls(self, tab, allFrames, DB, available, orderKey, visibilityPrefix)
	local columns = OrderBrokerColumns(available, DB:Get(orderKey))
	local items = {}
	local order, positionControl
	if IsLegacyReviewActive() then order, positionControl = LegacyOrderOptions(columns, "key") end

	local function HighlightDropTarget(draggedItem)
		for _, other in ipairs(items) do
			if other ~= draggedItem and other:IsVisible() then
				if BFL:IsRegionMouseOver(other) then
					other.bg:SetColorTexture(0.3, 0.3, 0.3, 0.7)
				else
					other.bg:SetColorTexture(0.1, 0.1, 0.1, 0.5)
				end
			end
		end
	end

	local function StartDrag(item)
		item:SetScript("OnUpdate", HighlightDropTarget)
	end

	local function FinishDrag(item)
		item:SetScript("OnUpdate", nil)
		local targetIndex
		for _, other in ipairs(items) do
			other.bg:SetColorTexture(0.1, 0.1, 0.1, 0.5)
			if other ~= item and other:IsVisible() and BFL:IsRegionMouseOver(other) then
				targetIndex = other.orderIndex
			end
		end
		if not targetIndex or targetIndex == item.orderIndex then return end
		local column = table.remove(columns, item.orderIndex)
		table.insert(columns, targetIndex, column)
		local newOrder = {}
		for index, entry in ipairs(columns) do newOrder[index] = entry.key end
		DB:Set(orderKey, newOrder)
		self:RefreshBrokerTab()
	end

	local checkboxTemplate = BFL.IsClassic and "InterfaceOptionsCheckButtonTemplate" or "SettingsCheckboxTemplate"
	for index, column in ipairs(columns) do
		local item = Components:CreateListItem(tab, column.label, index, StartDrag, FinishDrag, nil, nil, nil)
		if item.colorButton then item.colorButton:Hide() end
		if item.orderText then item.orderText:Hide() end

		local columnSetting = visibilityPrefix .. column.key
		local checked = DB:Get(columnSetting, column.default ~= false)
		local checkbox = BuildFrame("broker.checkbox", "CheckButton", nil, item, checkboxTemplate)
		checkbox:SetPoint("LEFT", item, "LEFT", 4, 0)
		checkbox:SetSize(20, 20)
		checkbox:SetChecked(checked)
		BindBuildScript(checkbox, "OnClick", function(button)
			DB:Set(columnSetting, button:GetChecked())
		end)
		if order then
			item.BFL_SearchLabels = { column.label, L.BROKER_SETTINGS_COLUMN_ORDER }
			item.BFL_SettingDescriptions = {
				L.SETTINGS_CENTER_BROKER_COLUMN_ORDER_VISIBILITY_DESC, L.SETTINGS_CENTER_BROKER_COLUMN_ORDER_DESC,
			}
			item.BFL_SettingSlotCount = 2
			item.BFL_SettingSlotRects = { checkbox, item.nameText }
			item.BFL_SettingsExactSlots = true
			item.BFL_Comparison = {
				{ columnSetting, binary = true, brokerTooltip = true, identity = column.key },
				{ orderKey, order = order, orderFrom = index, control = positionControl, brokerTooltip = true,
					columnSetting = columnSetting, identity = column.key },
			}
		end

		BindBuildScript(checkbox, "OnEnter", IgnoreCheckboxHover)
		BindBuildScript(checkbox, "OnLeave", IgnoreCheckboxHover)
		if item.nameText then
			item.nameText:ClearAllPoints()
			item.nameText:SetPoint("LEFT", checkbox, "RIGHT", 10, 0)
		end

		items[#items + 1] = item
		allFrames[#allFrames + 1] = item
	end
end

local function AppendFriendsBrokerControls(self, tab, allFrames, DB, review, brokerEnabled, fontOptions)
	-- Header: Data Broker Integration
	local header = Components:CreateHeader(tab, L.BROKER_SETTINGS_HEADER_INTEGRATION, "BROKER_SETTINGS_HEADER_INTEGRATION")
	table.insert(allFrames, header)

	-- Info Text
	local infoText = Components:CreateLabel(tab, L.BROKER_SETTINGS_INFO, true)
	table.insert(allFrames, infoText)

	-- Enable Data Broker
	local enableBroker = Components:CreateCheckbox(
		tab,
		L.BROKER_SETTINGS_ENABLE or "Enable Data Broker",
		brokerEnabled,
		function(val)
			DB:Set("brokerEnabled", val)
			local editor = BFL:GetModule("FriendTagEditor")
			if editor and editor.RefreshVisiblePreview then editor:RefreshVisiblePreview() end

			-- Refresh to update sub-options visibility
			self:RefreshBrokerTab()

			-- Show confirmation dialog for reload
			ShowBrokerReloadPrompt("BFL_BROKER_RELOAD_CONFIRM", val)
		end
	)
	enableBroker:SetTooltip(
		L.BROKER_SETTINGS_ENABLE or "Enable Data Broker",
		L.BROKER_SETTINGS_ENABLE_TOOLTIP
			or "Show BetterFriendlist in Data Broker display addons. Requires UI reload to take effect."
	)
	table.insert(allFrames, enableBroker)
	AppendEnableHint(allFrames, tab, review, brokerEnabled)

	if review then
		local tooltipMode = Components:CreateDropdown(tab, L.BROKER_SETTINGS_TOOLTIP_MODE, {
			labels = { L.BROKER_TOOLTIP_BASIC, L.BROKER_TOOLTIP_ADVANCED },
			values = { "basic", "advanced" },
		}, function(value)
			return value == DB:Get("brokerTooltipMode", "advanced")
		end, function(value)
			DB:Set("brokerTooltipMode", value)
			RefreshBrokerTooltips()
		end)
		table.insert(allFrames, tooltipMode)

		local clickAction = Components:CreateDropdown(tab, L.BROKER_SETTINGS_CLICK_ACTION, {
			labels = { L.BROKER_CLICK_TOGGLE, L.BROKER_CLICK_FRIENDS, L.BROKER_CLICK_SETTINGS },
			values = { "toggle", "friends", "settings" },
		}, function(value)
			return value == DB:Get("brokerClickAction", "toggle")
		end, function(value)
			DB:Set("brokerClickAction", value)
		end)
		table.insert(allFrames, clickAction)
	end

	table.insert(allFrames, Components:CreateSpacer(tab))
	table.insert(allFrames, Components:CreateHeader(tab, L.BROKER_SETTINGS_FONT_HEADER or "Broker Tooltip Font", "BROKER_SETTINGS_FONT_HEADER"))

	local currentBrokerFont = DB:Get("brokerFont", "Friz Quadrata TT")
	local brokerFontDropdown
	brokerFontDropdown = Components:CreateDropdown(
		tab,
		L.BROKER_SETTINGS_FONT or "Font:",
		fontOptions,
		function(val)
			return val == currentBrokerFont
		end,
		function(val)
			DB:Set("brokerFont", val)
			currentBrokerFont = val
			if brokerFontDropdown.DropDown then
				BFL.SetDropdownText(brokerFontDropdown.DropDown, val)
			end
			RefreshBrokerTooltips()
		end
	)
	if brokerFontDropdown.SetTooltip then
		brokerFontDropdown:SetTooltip(
			L.BROKER_SETTINGS_FONT or "Font:",
			L.BROKER_SETTINGS_FONT_TOOLTIP or "Choose the font used in broker tooltips"
		)
	end
	if brokerFontDropdown.DropDown then
		local point, relativeTo, relativePoint, xOfs, yOfs = brokerFontDropdown.DropDown:GetPoint(1)
		if point then
			brokerFontDropdown.DropDown:SetPoint(point, relativeTo, relativePoint, (xOfs or 0) + 10, yOfs or 0)
		end
	end
	table.insert(allFrames, brokerFontDropdown)

	local brokerFontSize = Components:CreateSlider(
		tab,
		L.BROKER_SETTINGS_FONT_SIZE or "Font Size:",
		8,
		24,
		DB:Get("brokerFontSize", 12),
		function(val)
			return tostring(val)
		end,
		function(val)
			DB:Set("brokerFontSize", val)
			RefreshBrokerTooltips()
		end
	)
	if brokerFontSize.SetStep then
		brokerFontSize:SetStep(1)
	end
	if brokerFontSize.SetTooltip then
		brokerFontSize:SetTooltip(
			L.BROKER_SETTINGS_FONT_SIZE or "Font Size:",
			L.BROKER_SETTINGS_FONT_SIZE_TOOLTIP or "Set the font size used in broker tooltips"
		)
	end
	table.insert(allFrames, brokerFontSize)

	local brokerFlagsDropdown = CreateFontFlagsDropdown(tab, DB, "brokerFontFlags", RefreshBrokerTooltips)
	table.insert(allFrames, brokerFlagsDropdown)

	local brokerNonLatinFont = Components:CreateCheckbox(
		tab,
		L.BROKER_SETTINGS_FONT_NON_LATIN or "Enable Font for non-latin Alphabets",
		DB:Get("brokerUseCustomFontForNonLatin", false),
		function(val)
			DB:Set("brokerUseCustomFontForNonLatin", val)
			RefreshBrokerTooltips()
		end
	)
	if brokerNonLatinFont.SetTooltip then
		brokerNonLatinFont:SetTooltip(
			L.BROKER_SETTINGS_FONT_NON_LATIN or "Enable Font for non-latin Alphabets",
			L.BROKER_SETTINGS_FONT_NON_LATIN_TOOLTIP
				or "Use the selected broker tooltip font for Korean, Chinese, and Russian text instead of WoW's default alphabet fallback."
		)
	end
	table.insert(allFrames, brokerNonLatinFont)

	local brokerNonLatinWarning = Components:CreateLabel(
		tab,
		L.BROKER_SETTINGS_FONT_NON_LATIN_WARNING
			or "Fonts do not always support every alphabet. If text appears as boxes, choose another font or disable this option.",
		true,
		{ r = 1, g = 0.82, b = 0, a = 1 }
	)
	table.insert(allFrames, brokerNonLatinWarning)

	table.insert(allFrames, Components:CreateSpacer(tab))
	table.insert(allFrames, Components:CreateHeader(tab, L.BROKER_SETTINGS_APPEARANCE_HEADER or "Broker Tooltip Appearance", "BROKER_SETTINGS_APPEARANCE_HEADER"))

	local BrokerUtils = BFL.BrokerUtils
	local separatorColor = BrokerUtils and BrokerUtils.GetBrokerSeparatorColor and BrokerUtils.GetBrokerSeparatorColor()
		or DB:Get("brokerSeparatorColor", { r = 0.3, g = 0.3, b = 0.3, a = 0.5 })
	separatorColor = {
		r = separatorColor.r or separatorColor[1] or 0.3,
		g = separatorColor.g or separatorColor[2] or 0.3,
		b = separatorColor.b or separatorColor[3] or 0.3,
		a = separatorColor.a or separatorColor[4] or 0.5,
	}
	local separatorPicker = Components:CreateColorPicker(
		tab,
		L.BROKER_SETTINGS_SEPARATOR_COLOR or "Separator Color",
		separatorColor,
		function(r, g, b, a)
			DB:Set("brokerSeparatorColor", { r = r, g = g, b = b, a = a })
			RefreshBrokerTooltips()
		end,
		{
			tooltipTitle = L.BROKER_SETTINGS_SEPARATOR_COLOR or "Separator Color",
			tooltipDesc = L.BROKER_SETTINGS_SEPARATOR_COLOR_TOOLTIP
				or "Sets the shared color for Friends and Guild Broker group separators and footer dividers.",
			resetCallback = function(holder)
				local color = BrokerUtils and BrokerUtils.GetDefaultBrokerSeparatorColor
					and BrokerUtils.GetDefaultBrokerSeparatorColor()
					or { r = 0.3, g = 0.3, b = 0.3, a = 0.5 }
				DB:Set("brokerSeparatorColor", color)
				if holder and holder.SetColor then
					holder:SetColor(color.r, color.g, color.b, color.a)
				end
				RefreshBrokerTooltips()
			end,
			resetTooltip = L.BROKER_SETTINGS_SEPARATOR_RESET_TOOLTIP or "Right-click to reset the separator color.",
		}
	)
	table.insert(allFrames, separatorPicker)

	if brokerEnabled or review then
		-- Show Icon
		local showIcon = Components:CreateCheckbox(
			tab,
			L.BROKER_SETTINGS_SHOW_ICON or "Show Icon on Display Addon",
			DB:Get("brokerShowIcon", true),
			function(val)
				DB:Set("brokerShowIcon", val)
				local Broker = BFL:GetModule("Broker")
				if Broker and Broker.UpdateBrokerText then
					Broker:UpdateBrokerText(true)
				end
			end
		)
		showIcon:SetTooltip(
			L.BROKER_SETTINGS_SHOW_ICON_TITLE or "Show Icon",
			L.BROKER_SETTINGS_SHOW_ICON_TOOLTIP or "Display the BetterFriendlist icon on your display addon"
		)
		table.insert(allFrames, showIcon)

		-- Show Label
		local showLabel = Components:CreateCheckbox(
			tab,
			L.BROKER_SETTINGS_SHOW_LABEL or "Show Label",
			DB:Get("brokerShowLabel", true),
			function(val)
				DB:Set("brokerShowLabel", val)
				local Broker = BFL:GetModule("Broker")
				if Broker and Broker.UpdateBrokerText then
					Broker:UpdateBrokerText(true)
				end
			end
		)
		showLabel:SetTooltip(
			L.BROKER_SETTINGS_SHOW_LABEL_TITLE or "Show Label",
			L.BROKER_SETTINGS_SHOW_LABEL_TOOLTIP or "Display 'Friends:' text before the count"
		)
		table.insert(allFrames, showLabel)

		-- Show Total Count
		local showTotal = Components:CreateCheckbox(
			tab,
			L.BROKER_SETTINGS_SHOW_TOTAL or "Show Total Count",
			DB:Get("brokerShowTotal", true),
			function(val)
				DB:Set("brokerShowTotal", val)
				local Broker = BFL:GetModule("Broker")
				if Broker and Broker.UpdateBrokerText then
					Broker:UpdateBrokerText(true)
				end
			end
		)
		showTotal:SetTooltip(
			L.BROKER_SETTINGS_SHOW_TOTAL_TITLE or "Show Total Count",
			L.BROKER_SETTINGS_SHOW_TOTAL_TOOLTIP
				or "Display total friends count (e.g. '5/10') instead of just online count"
		)
		table.insert(allFrames, showTotal)

		-- Split WoW/BNet Counts
		local showGroups = Components:CreateCheckbox(
			tab,
			L.BROKER_SETTINGS_SHOW_GROUPS,
			DB:Get("brokerShowGroups", false),
			function(val)
				DB:Set("brokerShowGroups", val)
				-- Refresh tab to show/hide sub-options
				self:RefreshBrokerTab()
				-- Update broker text immediately
				local Broker = BFL:GetModule("Broker")
				if Broker and Broker.UpdateBrokerText then
					Broker:UpdateBrokerText(true)
				end
			end
		)
		showGroups:SetTooltip(
			L.BROKER_SETTINGS_SHOW_GROUPS_TITLE or "Split Counts",
			L.BROKER_SETTINGS_SHOW_GROUPS_TOOLTIP or "Show separate counts for WoW and Battle.net friends"
		)
		table.insert(allFrames, showGroups)

		local splitCounts = DB:Get("brokerShowGroups", false)
		if splitCounts or review then
			local prerequisite = splitCounts and "" or ("\n\n" .. L.BROKER_SETTINGS_SHOW_GROUPS)
			-- Show WoW Icon
			local showWoWIcon = Components:CreateCheckbox(
				tab,
				L.BROKER_SETTINGS_SHOW_WOW_ICON or "Show WoW Icon",
				DB:Get("brokerShowWoWIcon", true),
				function(val)
					DB:Set("brokerShowWoWIcon", val)
					local Broker = BFL:GetModule("Broker")
					if Broker and Broker.UpdateBrokerText then
						Broker:UpdateBrokerText(true)
					end
				end
			)
			showWoWIcon:SetTooltip(
				L.BROKER_SETTINGS_SHOW_WOW_ICON_TITLE or "Show WoW Icon",
				(L.BROKER_SETTINGS_SHOW_WOW_ICON_TOOLTIP
					or "Display the World of Warcraft icon next to the WoW friend count") .. prerequisite
			)
			if not splitCounts then showWoWIcon.checkBox:Disable() end

			table.insert(allFrames, showWoWIcon)

			-- Show Battle.net Icon
			local showBNetIcon = Components:CreateCheckbox(
				tab,
				L.BROKER_SETTINGS_SHOW_BNET_ICON or "Show Battle.net Icon",
				DB:Get("brokerShowBNetIcon", true),
				function(val)
					DB:Set("brokerShowBNetIcon", val)
					local Broker = BFL:GetModule("Broker")
					if Broker and Broker.UpdateBrokerText then
						Broker:UpdateBrokerText(true)
					end
				end
			)
			showBNetIcon:SetTooltip(
				L.BROKER_SETTINGS_SHOW_BNET_ICON_TITLE or "Show Battle.net Icon",
				(L.BROKER_SETTINGS_SHOW_BNET_ICON_TOOLTIP
					or "Display the Battle.net icon next to the Battle.net friend count") .. prerequisite
			)
			if not splitCounts then showBNetIcon.checkBox:Disable() end

			table.insert(allFrames, showBNetIcon)
		end

		-- Spacer
		table.insert(allFrames, Components:CreateSpacer(tab))

		-- Show Tooltip Hints
		local showHints = Components:CreateCheckbox(
			tab,
			L.BROKER_SETTINGS_SHOW_HINTS or "Show Tooltip Hints",
			DB:Get("brokerShowHints", true),
			function(val)
				DB:Set("brokerShowHints", val)
			end
		)
		showHints:SetTooltip(
			L.BROKER_SETTINGS_SHOW_HINTS_TITLE or "Show Tooltip Hints",
			L.BROKER_SETTINGS_SHOW_HINTS_TOOLTIP
				or "Display clickable action hints at the bottom of the broker tooltip"
		)
		table.insert(allFrames, showHints)

		-- Spacer
		table.insert(allFrames, Components:CreateSpacer(tab))

		-- Show Class Icons
		local brokerShowClassIcons = Components:CreateCheckbox(
			tab,
			L.BROKER_SETTINGS_SHOW_CLASS_ICONS or "Show Class Icons",
			DB:Get("brokerShowClassIcons", false),
			function(val)
				DB:Set("brokerShowClassIcons", val)
			end
		)
		if brokerShowClassIcons.SetTooltip then
			brokerShowClassIcons:SetTooltip(
				L.BROKER_SETTINGS_SHOW_CLASS_ICONS or "Show Class Icons",
				L.BROKER_SETTINGS_SHOW_CLASS_ICONS_TOOLTIP or "Display class icons next to friend names in the broker tooltip"
			)
		end
		table.insert(allFrames, brokerShowClassIcons)

		local brokerGroupHeaderAlignOptions = {
			labels = {
				L.SETTINGS_ALIGN_LEFT or "Left",
				L.SETTINGS_ALIGN_CENTER or "Center",
				L.SETTINGS_ALIGN_RIGHT or "Right",
			},
			values = { "LEFT", "CENTER", "RIGHT" },
		}
		local currentGroupHeaderAlign = DB:Get("brokerGroupHeaderAlign", "LEFT")
		local brokerGroupHeaderAlignDropdown = Components:CreateDropdown(
			tab,
			L.BROKER_SETTINGS_GROUP_HEADER_ALIGN or "Group Name Alignment",
			brokerGroupHeaderAlignOptions,
			function(val)
				return val == currentGroupHeaderAlign
			end,
			function(val)
				DB:Set("brokerGroupHeaderAlign", val)
				currentGroupHeaderAlign = val
				local Broker = BFL:GetModule("Broker")
				if Broker and Broker.RefreshTooltip then
					Broker:RefreshTooltip()
				end
			end
		)
		if brokerGroupHeaderAlignDropdown.SetTooltip then
			brokerGroupHeaderAlignDropdown:SetTooltip(
				L.BROKER_SETTINGS_GROUP_HEADER_ALIGN or "Group Name Alignment",
				L.BROKER_SETTINGS_GROUP_HEADER_ALIGN_TOOLTIP
					or "Set the alignment of group names in the friends broker tooltip"
			)
		end
		table.insert(allFrames, brokerGroupHeaderAlignDropdown)

		-- Spacer
		table.insert(allFrames, Components:CreateSpacer(tab))

		-- Header: Column Colors
		local brokerColumnColorsHeader = Components:CreateHeader(
			tab,
			L.BROKER_SETTINGS_COLUMN_COLORS or "Column Colors",
			"BROKER_SETTINGS_COLUMN_COLORS"
		)
		table.insert(allFrames, brokerColumnColorsHeader)

		local function CreateBrokerColumnColor(label, settingKey)
			local currentColor = DB:Get(settingKey)
			local picker = Components:CreateColorPicker(
				tab,
				label,
				currentColor and { r = currentColor[1] or currentColor.r, g = currentColor[2] or currentColor.g, b = currentColor[3] or currentColor.b } or
				{ r = 1, g = 1, b = 1 },
				function(r, g, b)
					if math.abs(r - 1) < 0.01 and math.abs(g - 1) < 0.01 and math.abs(b - 1) < 0.01 then
						DB:Set(settingKey, nil)
					else
						DB:Set(settingKey, { r, g, b })
					end
				end
			)
			table.insert(allFrames, picker)
		end

		CreateBrokerColumnColor(L.BROKER_SETTINGS_NICKNAME_COLOR or "Nickname Color", "brokerNicknameColor")
		CreateBrokerColumnColor(L.BROKER_SETTINGS_CHARACTER_COLOR or "Character Color", "brokerCharacterColor")
		CreateBrokerColumnColor(L.BROKER_SETTINGS_ZONE_COLOR or "Zone Color", "brokerZoneColor")
		CreateBrokerColumnColor(BFL.IsForever and L.BROKER_SETTINGS_RULESET_COLOR or L.BROKER_SETTINGS_REALM_COLOR, "brokerRealmColor")
		CreateBrokerColumnColor(L.BROKER_SETTINGS_NOTES_COLOR or "Notes Color", "brokerNotesColor")

		-- Spacer
		table.insert(allFrames, Components:CreateSpacer(tab))

		-- Header: Tooltip Columns
		local columnsHeader = Components:CreateHeader(tab, L.BROKER_SETTINGS_COLUMNS_HEADER, "BROKER_SETTINGS_COLUMNS_HEADER")
		table.insert(allFrames, columnsHeader)

		-- Column Reordering Logic
		local availableColumns = {
			{ key = "Nickname", label = L.BROKER_COLUMN_NICKNAME or "Nickname", default = false },
			{ key = "Name", label = L.BROKER_COLUMN_NAME, default = true },
			{ key = "Status", label = L.BROKER_COLUMN_STATUS or "Status", default = false },
			{ key = "Level", label = L.BROKER_COLUMN_LEVEL, default = true },
			{ key = "Character", label = L.BROKER_COLUMN_CHARACTER, default = true },
			{ key = "Game", label = L.BROKER_COLUMN_GAME, default = true },
			{ key = "Zone", label = L.BROKER_COLUMN_ZONE, default = true },
			{ key = "Realm", label = BFL.IsForever and L.BROKER_COLUMN_RULESET or L.BROKER_COLUMN_REALM, default = true },
			{ key = "Notes", label = L.BROKER_COLUMN_NOTES, default = true },
			{ key = "Tags", label = L.FRIEND_TAGS_SETTINGS_TAG_LIST, default = true },
		}

		AppendBrokerColumnControls(self, tab, allFrames, DB, availableColumns, "brokerColumnOrder", "brokerShowCol")
	end
end

local function CreateGuildColumnColor(tab, DB, key, label)
	local stored = DB:Get(key)
	local color = stored and { r = stored[1], g = stored[2], b = stored[3] } or { r = 1, g = 1, b = 1 }
	return Components:CreateColorPicker(tab, label, color, function(r, g, b)
		-- White is the default color. Clear the override when the picker returns to it.
		if math.abs(r - 1) < 0.01 and math.abs(g - 1) < 0.01 and math.abs(b - 1) < 0.01 then
			DB:Set(key, nil)
		else
			DB:Set(key, { r, g, b })
		end
	end)
end

local function AppendGuildBrokerControls(self, tab, allFrames, DB, review, guildBrokerEnabled)
	table.insert(allFrames, Components:CreateSpacer(tab))
	table.insert(allFrames, Components:CreateSpacer(tab))

	local guildHeader = Components:CreateHeader(tab, L.GUILD_BROKER_SETTINGS_HEADER or "Guild Plugin", "GUILD_BROKER_SETTINGS_HEADER")
	table.insert(allFrames, guildHeader)

	-- Enable Guild Broker
	local enableGuildBroker = Components:CreateCheckbox(
		tab,
		L.GUILD_BROKER_SETTINGS_ENABLE or "Enable Guild Broker",
		guildBrokerEnabled,
		function(val)
			DB:Set("guildBrokerEnabled", val)
			self:RefreshBrokerTab()

			ShowBrokerReloadPrompt("BFL_GUILD_BROKER_RELOAD_CONFIRM", val)
		end
	)
	enableGuildBroker:SetTooltip(
		L.GUILD_BROKER_SETTINGS_ENABLE or "Enable Guild Broker",
		L.GUILD_BROKER_SETTINGS_ENABLE_DESC or "Show guild member data in your Data Broker display addon"
	)
	table.insert(allFrames, enableGuildBroker)
	AppendEnableHint(allFrames, tab, review, guildBrokerEnabled)

	if guildBrokerEnabled or review then
		-- Show Icon
		local guildShowIcon = Components:CreateCheckbox(
			tab,
			L.GUILD_BROKER_SETTINGS_SHOW_ICON or "Show Icon",
			DB:Get("guildBrokerShowIcon", true),
			function(val)
				DB:Set("guildBrokerShowIcon", val)
				local GBroker = BFL:GetModule("GuildBroker")
				if GBroker and GBroker.UpdateBrokerText then
					GBroker:UpdateBrokerText(true)
				end
			end
		)
		table.insert(allFrames, guildShowIcon)

		-- Show Label
		local guildShowLabel = Components:CreateCheckbox(
			tab,
			L.GUILD_BROKER_SETTINGS_SHOW_LABEL or "Show Label",
			DB:Get("guildBrokerShowLabel", true),
			function(val)
				DB:Set("guildBrokerShowLabel", val)
				local GBroker = BFL:GetModule("GuildBroker")
				if GBroker and GBroker.UpdateBrokerText then
					GBroker:UpdateBrokerText(true)
				end
			end
		)
		table.insert(allFrames, guildShowLabel)

		-- Show Total Count
		local guildShowTotal = Components:CreateCheckbox(
			tab,
			L.GUILD_BROKER_SETTINGS_SHOW_TOTAL or "Show Total Count",
			DB:Get("guildBrokerShowTotal", true),
			function(val)
				DB:Set("guildBrokerShowTotal", val)
				local GBroker = BFL:GetModule("GuildBroker")
				if GBroker and GBroker.UpdateBrokerText then
					GBroker:UpdateBrokerText(true)
				end
			end
		)
		table.insert(allFrames, guildShowTotal)

		-- Show Applicant Count
		local guildShowApplicants = Components:CreateCheckbox(
			tab,
			L.GUILD_BROKER_SETTINGS_SHOW_APPLICANTS or "Show Applicant Count",
			DB:Get("guildBrokerShowApplicants", true),
			function(val)
				DB:Set("guildBrokerShowApplicants", val)
				local GBroker = BFL:GetModule("GuildBroker")
				if GBroker and GBroker.RefreshApplicantCount then
					GBroker:RefreshApplicantCount(false)
				end
				if GBroker and GBroker.UpdateBrokerText then
					GBroker:UpdateBrokerText(true)
				end
			end
		)
		if guildShowApplicants.SetTooltip then
			guildShowApplicants:SetTooltip(
				L.GUILD_BROKER_SETTINGS_SHOW_APPLICANTS or "Show Applicant Count",
				L.GUILD_BROKER_SETTINGS_SHOW_APPLICANTS_DESC
					or "Show pending guild applicant count in the broker label when available"
			)
		end
		table.insert(allFrames, guildShowApplicants)

		-- Show Hints
		local guildShowHints = Components:CreateCheckbox(
			tab,
			L.GUILD_BROKER_SETTINGS_SHOW_HINTS or "Show Hints",
			DB:Get("guildBrokerShowHints", true),
			function(val)
				DB:Set("guildBrokerShowHints", val)
			end
		)
		table.insert(allFrames, guildShowHints)

		table.insert(allFrames, Components:CreateSpacer(tab))

		-- Left Click Action
		local clickActionOptions = {
			labels = {
				L.GUILD_BROKER_ACTION_GUILD_FRAME or "Open Guild Tab",
				L.GUILD_BROKER_ACTION_SETTINGS or "Open Settings",
			},
			values = { "guild_tab", "settings" },
		}
		local guildClickAction = Components:CreateDropdown(
			tab,
			L.GUILD_BROKER_SETTINGS_CLICK_ACTION or "Left Click Action",
			clickActionOptions,
			function(val)
				local current = DB:Get("guildBrokerClickAction", "guild_tab")
				if current == "guild_frame" then
					current = "guild_tab"
				end
				return val == current
			end,
			function(val)
				DB:Set("guildBrokerClickAction", val)
			end
		)
		table.insert(allFrames, guildClickAction)

		-- Group Mode
		local groupModeOptions = {
			labels = {
				L.GUILD_BROKER_GROUP_NONE or "No Grouping",
				L.GUILD_BROKER_GROUP_BY_RANK or "Group by Rank",
				L.GUILD_BROKER_GROUP_BY_CLASS or "Group by Class",
			},
			values = { "none", "by_rank", "by_class" },
		}
		local guildGroupMode = Components:CreateDropdown(
			tab,
			L.GUILD_BROKER_SETTINGS_GROUP_MODE or "Group Mode",
			groupModeOptions,
			function(val)
				return val == DB:Get("guildBrokerGroupMode", "none")
			end,
			function(val)
				DB:Set("guildBrokerGroupMode", val)
			end
		)
		table.insert(allFrames, guildGroupMode)

		-- Default Filter
		local filterOptions = {
			labels = {
				L.GUILD_BROKER_FILTER_ONLINE or "Online Only",
				L.GUILD_BROKER_FILTER_ALL or "All Members",
			},
			values = { "online", "all" },
		}
		local guildFilter = Components:CreateDropdown(
			tab,
			L.GUILD_BROKER_SETTINGS_FILTER or "Default Filter",
			filterOptions,
			function(val)
				return val == DB:Get("guildBrokerFilter", "online")
			end,
			function(val)
				DB:Set("guildBrokerFilter", val)
			end
		)
		table.insert(allFrames, guildFilter)

		-- Max Rows Slider
		local guildMaxRows = Components:CreateSlider(
			tab,
			L.GUILD_BROKER_SETTINGS_MAX_ROWS or "Maximum Rows",
			25, 200,
			DB:Get("guildBrokerMaxRows", 100),
			function(val)
				return tostring(val)
			end,
			function(val)
				DB:Set("guildBrokerMaxRows", val)
			end
		)
		if guildMaxRows.SetTooltip then
			guildMaxRows:SetTooltip(
				L.GUILD_BROKER_SETTINGS_MAX_ROWS or "Maximum Rows",
				L.GUILD_BROKER_SETTINGS_MAX_ROWS_DESC
			)
		end
		table.insert(allFrames, guildMaxRows)

		table.insert(allFrames, Components:CreateSpacer(tab))

		-- Hide Level at Max
		local guildHideLevelAtMax = Components:CreateCheckbox(
			tab,
			L.GUILD_BROKER_SETTINGS_HIDE_LEVEL_AT_MAX or "Hide Level at Max",
			DB:Get("guildBrokerHideLevelAtMax", false),
			function(val)
				DB:Set("guildBrokerHideLevelAtMax", val)
			end
		)
		if guildHideLevelAtMax.SetTooltip then
			guildHideLevelAtMax:SetTooltip(
				L.GUILD_BROKER_SETTINGS_HIDE_LEVEL_AT_MAX or "Hide Level at Max",
				L.GUILD_BROKER_SETTINGS_HIDE_LEVEL_AT_MAX_DESC or "Hide the level display for characters at maximum level"
			)
		end
		table.insert(allFrames, guildHideLevelAtMax)

		-- Show Class Icons
		local guildShowClassIcons = Components:CreateCheckbox(
			tab,
			L.GUILD_BROKER_SETTINGS_SHOW_CLASS_ICONS or "Show Class Icons",
			DB:Get("guildBrokerShowClassIcons", false),
			function(val)
				DB:Set("guildBrokerShowClassIcons", val)
			end
		)
		if guildShowClassIcons.SetTooltip then
			guildShowClassIcons:SetTooltip(
				L.GUILD_BROKER_SETTINGS_SHOW_CLASS_ICONS or "Show Class Icons",
				L.GUILD_BROKER_SETTINGS_SHOW_CLASS_ICONS_DESC or "Display class icons next to character names in the tooltip"
			)
		end
		table.insert(allFrames, guildShowClassIcons)

		-- Exclude Self
		local guildExcludeSelf = Components:CreateCheckbox(
			tab,
			L.GUILD_BROKER_SETTINGS_EXCLUDE_SELF or "Exclude Yourself",
			DB:Get("guildBrokerExcludeSelf", false),
			function(val)
				DB:Set("guildBrokerExcludeSelf", val)
				local GBroker = BFL:GetModule("GuildBroker")
				if GBroker and GBroker.UpdateBrokerText then
					GBroker:UpdateBrokerText(true)
				end
			end
		)
		if guildExcludeSelf.SetTooltip then
			guildExcludeSelf:SetTooltip(
				L.GUILD_BROKER_SETTINGS_EXCLUDE_SELF or "Exclude Yourself",
				L.GUILD_BROKER_SETTINGS_EXCLUDE_SELF_DESC or "Hide your own character from the guild list and subtract from online count"
			)
		end
		table.insert(allFrames, guildExcludeSelf)

		table.insert(allFrames, Components:CreateSpacer(tab))

		-- Sort Mode
		local sortModeOptions = {
			labels = {
				L.GUILD_BROKER_SORT_NAME or "Name",
				L.GUILD_BROKER_SORT_RANK or "Rank",
				L.GUILD_BROKER_SORT_LEVEL or "Level",
				L.GUILD_BROKER_SORT_CLASS or "Class",
				L.GUILD_BROKER_SORT_ZONE or "Zone",
				L.GUILD_BROKER_SORT_NICKNAME or "Nickname",
			},
			values = { "name", "rank", "level", "class", "zone", "nickname" },
		}
		local guildSortMode = Components:CreateDropdown(
			tab,
			L.GUILD_BROKER_SETTINGS_SORT_MODE or "Sort Mode",
			sortModeOptions,
			function(val)
				return val == DB:Get("guildBrokerSortMode", "name")
			end,
			function(val)
				DB:Set("guildBrokerSortMode", val)
			end
		)
		table.insert(allFrames, guildSortMode)

		-- Column Colors Header
		local colColorsHeader = Components:CreateHeader(tab, L.GUILD_BROKER_SETTINGS_COLUMN_COLORS or "Column Colors", "GUILD_BROKER_SETTINGS_COLUMN_COLORS")
		table.insert(allFrames, colColorsHeader)

		-- Nickname Color: Checkbox "Use Class Color" + conditional color picker
		local nickUseClassColor = BetterFriendlistDB.guildBrokerNicknameColor == nil
		local nickColorPicker
		local nickClassColorCheckbox = Components:CreateCheckbox(
			tab,
			L.GUILD_BROKER_NICKNAME_USE_CLASS_COLOR or "Nickname: Use Class Color",
			nickUseClassColor,
			function(checked)
				if checked then
					DB:Set("guildBrokerNicknameColor", nil)
				else
					-- Set a default custom color (white) when unchecking
					local currentColor = { 1, 1, 1 }
					DB:Set("guildBrokerNicknameColor", currentColor)
				end
				-- Toggle color picker visibility
				if review then
					self:RefreshBrokerTab()
				elseif nickColorPicker then
					if checked then
						nickColorPicker:Hide()
						nickColorPicker.isHidden = true
					else
						nickColorPicker:Show()
						nickColorPicker.isHidden = false
					end
				end
			end
		)
		if review and nickUseClassColor then
			table.insert(nickClassColorCheckbox.BFL_SearchLabels, L.GUILD_BROKER_SETTINGS_NICKNAME_COLOR)
		end
		table.insert(allFrames, nickClassColorCheckbox)

		local currentNickColor = DB:Get("guildBrokerNicknameColor")
		nickColorPicker = Components:CreateColorPicker(
			tab,
			L.GUILD_BROKER_SETTINGS_NICKNAME_COLOR or "Nickname Color",
			currentNickColor and { r = currentNickColor[1], g = currentNickColor[2], b = currentNickColor[3] } or
			{ r = 1, g = 1, b = 1 },
			function(r, g, b)
				DB:Set("guildBrokerNicknameColor", { r, g, b })
			end
		)
		if nickUseClassColor then
			nickColorPicker:Hide()
			nickColorPicker.isHidden = true
		end
		table.insert(allFrames, nickColorPicker)

		table.insert(allFrames, CreateGuildColumnColor(tab, DB, "guildBrokerRankColor", L.GUILD_BROKER_SETTINGS_RANK_COLOR or "Rank Color"))
		table.insert(allFrames, CreateGuildColumnColor(tab, DB, "guildBrokerZoneColor", L.GUILD_BROKER_SETTINGS_ZONE_COLOR or "Zone Color"))
		table.insert(allFrames, CreateGuildColumnColor(tab, DB, "guildBrokerNoteColor", L.GUILD_BROKER_SETTINGS_NOTE_COLOR or "Note Color"))
		table.insert(allFrames, CreateGuildColumnColor(tab, DB, "guildBrokerOfficerNoteColor", L.GUILD_BROKER_SETTINGS_OFFICER_NOTE_COLOR or "Officer Note Color"))

		table.insert(allFrames, Components:CreateSpacer(tab))

		-- Guild Tooltip Columns Header
		local guildColumnsHeader = Components:CreateHeader(tab, L.GUILD_BROKER_SETTINGS_COLUMNS or "Tooltip Columns", "GUILD_BROKER_SETTINGS_COLUMNS")
		table.insert(allFrames, guildColumnsHeader)

		-- Guild Column Reordering (same pattern as Friends Broker)
		local guildAvailableColumns = {
			{ key = "Nickname",    label = L.GUILD_BROKER_COL_NICKNAME or "Nickname",         default = false },
			{ key = "Name",        label = L.GUILD_BROKER_COL_NAME or "Name",                 default = true },
			{ key = "Level",       label = L.GUILD_BROKER_COL_LEVEL or "Level",               default = true },
			{ key = "Class",       label = L.GUILD_BROKER_COL_CLASS or "Class",               default = true },
			{ key = "Professions", label = L.GUILD_BROKER_COL_PROFESSIONS or "Professions",   default = false },
			{ key = "Rank",        label = L.GUILD_BROKER_COL_RANK or "Rank",                 default = true },
			{ key = "Zone",        label = L.GUILD_BROKER_COL_ZONE or "Zone",                 default = true },
			{ key = "Note",        label = L.GUILD_BROKER_COL_NOTE or "Note",                 default = false },
			{ key = "OfficerNote", label = L.GUILD_BROKER_COL_OFFICER_NOTE or "Officer Note", default = false },
			{ key = "LastOnline",  label = L.GUILD_BROKER_COL_LAST_ONLINE or "Last Online",   default = true },
		}

		AppendBrokerColumnControls(self, tab, allFrames, DB, guildAvailableColumns, "guildBrokerColumnOrder", "guildBrokerShowCol")
	end
end

function Settings:RefreshBrokerTab()
	local settingsFrame = Settings:GetLegacyFrame()
	if not settingsFrame then
		return
	end

	local content = settingsFrame.ContentScrollFrame.Content
	if not content or not content.BrokerTab then
		return
	end

	local tab = content.BrokerTab
	local DB = GetDB()
	if not DB then
		return
	end

	HideComponentList(tab)
	BeginControlBuild(tab)

	local allFrames = {}
	local review = IsLegacyReviewActive()
	local brokerEnabled = DB:Get("brokerEnabled", false)
	local guildBrokerEnabled = DB:Get("guildBrokerEnabled", false)
	local fontOptions = GetLegacyFontOptions()
	AppendFriendsBrokerControls(self, tab, allFrames, DB, review, brokerEnabled, fontOptions)
	AppendGuildBrokerControls(self, tab, allFrames, DB, review, guildBrokerEnabled)

	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -5)

	-- Store components for cleanup
	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end
