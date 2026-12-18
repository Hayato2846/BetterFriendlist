-- Settings.lua
-- Settings panel and configuration management module

local ADDON_NAME, BFL = ...
local L = BFL.L

-- Import UI constants
local UI = BFL.UI.CONSTANTS

-- Import Settings Components Library
local Components = BFL.SettingsComponents

-- Localization
local L = BFL.L or BFL_L

-- Register the Settings module
local Settings = BFL:RegisterModule("Settings", {})

-- Local references
local settingsFrame = nil
local currentTab = 1
local draggedGroupButton = nil
local groupButtons = {}
local categoryButtons = {} -- Store vertical category buttons
local DELETE_ICON_FALLBACK = "Interface\\AddOns\\BetterFriendlist\\Icons\\trash-2"

-- Helper to get Database module
local function GetDB()
	return BFL and BFL:GetModule("DB")
end

-- Helper to get Groups module
local function GetGroups()
	return BFL and BFL:GetModule("Groups")
end

local function SafeResetVerticalScroll(scrollFrame)
	if not scrollFrame or not scrollFrame.SetVerticalScroll then
		return false
	end
	local ok = pcall(scrollFrame.SetVerticalScroll, scrollFrame, 0)
	return ok
end

local function HasSettingsScrollOverflow(scrollFrame)
	local height = scrollFrame.BFL_SettingsContentHeight
	if height then return height - scrollFrame:GetHeight() > 0.5 end
	return scrollFrame:GetVerticalScrollRange() > 0.5
end

local function UpdateLegacySettingsScrollbar(scrollFrame)
	if not scrollFrame then return end
	if not scrollFrame.BFL_SettingsScrollInitialized then
		scrollFrame.BFL_SettingsScrollInitialized = true
		scrollFrame:EnableMouseWheel(true)
		if ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
			local bar = CreateFrame("EventFrame", nil, scrollFrame:GetParent(), "MinimalScrollBar")
			bar:SetPoint("TOPLEFT", scrollFrame, "TOPRIGHT", 5, 0)
			bar:SetPoint("BOTTOMLEFT", scrollFrame, "BOTTOMRIGHT", 5, 0)
			bar:SetHideIfUnscrollable(true)
			scrollFrame.ScrollBar = bar
			local style = BFL:GetModule("ScrollbarStyle")
			if style then style:Register(bar, scrollFrame:GetParent()) end
			ScrollUtil.InitScrollFrameWithScrollBar(scrollFrame, bar)
			scrollFrame:GetScript("OnScrollRangeChanged")(scrollFrame, 0, scrollFrame:GetVerticalScrollRange())
			scrollFrame:HookScript("OnScrollRangeChanged", function(frame)
				bar:SetShown(HasSettingsScrollOverflow(frame))
			end)
			bar:HookScript("OnShow", function()
				if not HasSettingsScrollOverflow(scrollFrame) then bar:Hide() end
			end)
		else
			scrollFrame:SetScript("OnMouseWheel", function(frame, delta)
				frame:SetVerticalScroll(math.max(0, math.min(frame:GetVerticalScrollRange(), frame:GetVerticalScroll() - 30 * delta)))
			end)
		end
	end
	if scrollFrame.ScrollBar then
		scrollFrame.ScrollBar:SetShown(HasSettingsScrollOverflow(scrollFrame))
	end
	local scrolling = BFL:GetModule("SettingsScroll")
	if scrolling then scrolling:Register(scrollFrame) end
end

function Settings:UpdateLegacySettingsScrollbar(scrollFrame)
	UpdateLegacySettingsScrollbar(scrollFrame)
end

function Settings:CreateSettingsScrollFrame(parent)
	local scrollFrame = CreateFrame("ScrollFrame", nil, parent)
	UpdateLegacySettingsScrollbar(scrollFrame)
	return scrollFrame
end

local function SetDeleteIconTexture(texture)
	if not texture then
		return
	end
	if BFL.SetTextureOrAtlas then
		BFL.SetTextureOrAtlas(texture, "transmog-icon-remove", DELETE_ICON_FALLBACK, true)
	else
		texture:SetTexture(DELETE_ICON_FALLBACK)
	end
end

local function HideComponentList(container)
	if not container or not container.components then
		return
	end
	for _, component in ipairs(container.components) do
		if component and component.Hide then
			component:Hide()
		end
	end
	container.components = {}
end

function Settings:GetFilterSortTabHost()
	if self.filterSortCustomHost and self.filterSortCustomHost.tab then
		return self.filterSortCustomHost.tab
	end
	local content = settingsFrame and settingsFrame.ContentScrollFrame and settingsFrame.ContentScrollFrame.Content
	return content and content.FilterSortTab or nil
end

function Settings:GetFriendTagsTabHost()
	local content = settingsFrame and settingsFrame.ContentScrollFrame and settingsFrame.ContentScrollFrame.Content
	return content and content.FriendTagsTab or nil
end

function Settings:GetContactMemoryTabHost()
	local content = settingsFrame and settingsFrame.ContentScrollFrame and settingsFrame.ContentScrollFrame.Content
	return content and content.ContactMemoryTab or nil
end

function Settings:RequestFilterSortLayout()
	local host = self.filterSortCustomHost
	if host and host.requestLayout then
		host.requestLayout()
		return
	end
	self:AdjustContentHeight(11)
end

function Settings:RenderFilterSortEditor(parent, opts)
	if not parent then
		return nil
	end
	opts = opts or {}
	parent.BFL_SettingsCenterBuilderSkin = opts.settingsCenter == true and opts.inlineEditor == true
	parent.components = parent.components or {}
	parent.bflBuilderKind = parent.bflBuilderKind or self.filterSortBuilderKind or "filter"
	local focusID = tostring(opts.focusID or "")
	local createKind, createTemplate = focusID:match("^create%-([%a]+):?(.*)$")
	local entryKind, entryID = focusID:match("^(filter):(.+)$")
	if not entryKind then
		entryKind, entryID = focusID:match("^(sorter):(.+)$")
	end

	if createKind then
		createKind = createKind == "sorter" and "sorter" or "filter"
		parent.bflBuilderKind = createKind
		parent.bflFilterSortCreate = {
			kind = createKind,
			templateId = createTemplate ~= "" and createTemplate or "__blank",
		}
	elseif entryKind and entryID and entryID ~= "" then
		parent.bflBuilderKind = entryKind
		parent.bflFilterSortCreate = nil
		if entryKind == "filter" then
			parent.bflSelectedFilterId = entryID
		else
			parent.bflSelectedSorterId = entryID
		end
	elseif opts.focusID == "sorter" or opts.focusID == "create-sorter" then
		parent.bflBuilderKind = "sorter"
	elseif opts.focusID == "filter" or opts.focusID == "create-filter" or opts.focusID == "builder" then
		parent.bflBuilderKind = "filter"
	end
	if (not createKind) and (opts.focusID == "create-sorter" or opts.focusID == "create-filter") then
		parent.bflFilterSortCreate = {
			kind = opts.focusID == "create-sorter" and "sorter" or "filter",
			templateId = "__blank",
		}
	end
	self.filterSortBuilderKind = parent.bflBuilderKind

	self.filterSortCustomHost = {
		tab = parent,
		anchor = opts.anchorFrame or parent,
		inlineEditor = opts.inlineEditor == true,
		settingsCenter = opts.settingsCenter == true,
		viewMode = opts.viewMode or "legacy",
		openEditorPage = opts.openEditorPage,
		openManagerPage = opts.openManagerPage,
		requestLayout = opts.requestLayout,
	}
	self:RefreshFilterSortTab()
	return {
		Release = function()
			HideComponentList(parent)
			parent.BFL_SettingsCenterBuilderSkin = nil
			if self.filterSortCustomHost and self.filterSortCustomHost.tab == parent then
				self.filterSortCustomHost = nil
			end
			self:HideFilterSortEditorPanel()
		end,
		Refresh = function()
			self:RefreshFilterSortTab()
		end,
	}
end

function Settings:GetFilterSortEditorPageHeight()
	return math.max(560, self.filterSortInlinePageHeight or 840)
end

function Settings:GetGlobalSyncTabHost()
	if self.globalSyncCustomHost and self.globalSyncCustomHost.tab then
		return self.globalSyncCustomHost.tab
	end
	local content = settingsFrame and settingsFrame.ContentScrollFrame and settingsFrame.ContentScrollFrame.Content
	return content and content.GlobalSyncTab or nil
end

function Settings:RenderGlobalSyncEditor(parent, opts)
	if not parent or not BFL.GlobalSync:IsAvailable() then
		return nil
	end
	opts = opts or {}
	if opts.focusID == "restore" then
		self.showDeletedFriends = true
	end
	parent.components = parent.components or {}
	self.globalSyncCustomHost = {
		tab = parent,
		requestLayout = opts.requestLayout,
	}
	self:RefreshGlobalSyncTab()
	return {
		Release = function()
			HideComponentList(parent)
			if self.globalSyncCustomHost and self.globalSyncCustomHost.tab == parent then
				self.globalSyncCustomHost = nil
			end
		end,
		Refresh = function()
			self:RefreshGlobalSyncTab()
		end,
	}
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

local function CreateFontFlagsDropdown(parent, db, dbKey, refreshCallback, controlWidth, defaultValue)
	local function GetFlagSet()
		if BFL.FontManager and BFL.FontManager.GetFontFlagSet then
			return BFL.FontManager:GetFontFlagSet(db:Get(dbKey, defaultValue or ""))
		end
		return {}
	end

	local function GetSelectionText()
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

	local holder
	holder = Components:CreateDropdown(
		parent,
		L.SETTINGS_FONT_FLAGS or "Font Flags:",
		flagOptions,
		function(value)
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

	return holder
end

--------------------------------------------------------------------------
-- PRIVATE HELPER FUNCTIONS
--------------------------------------------------------------------------

-- Create a single group button for the Groups tab
local function CreateGroupButton(parent, groupId, groupName, orderIndex)
	local button = CreateFrame("Button", nil, parent)
	button.groupId = groupId
	button.orderIndex = orderIndex

	button:SetSize(310, 32)
	button:SetNormalTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
	button:GetNormalTexture():SetAlpha(UI.ALPHA_DIMMED)
	button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
	button:GetHighlightTexture():SetAlpha(0.7)

	-- Background
	button.bg = button:CreateTexture(nil, "BACKGROUND")
	button.bg:SetAllPoints()
	button.bg:SetColorTexture(unpack(UI.BG_COLOR_DARK))

	-- Drag Handle (:::)
	button.dragHandle = button:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
	button.dragHandle:SetPoint("LEFT", UI.SPACING_SMALL, 0)
	button.dragHandle:SetText(":::")
	button.dragHandle:SetTextColor(unpack(UI.TEXT_COLOR_GRAY))

	-- Order Number
	button.orderText = button:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
	button.orderText:SetPoint("LEFT", button.dragHandle, "RIGHT", UI.SPACING_MEDIUM, 0)
	button.orderText:SetText(orderIndex)
	button.orderText:SetTextColor(0.7, 0.7, 0.7)

	-- Group Name
	button.nameText = button:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
	button.nameText:SetPoint("LEFT", button.orderText, "RIGHT", UI.SPACING_LARGE, 0)
	button.nameText:SetText(groupName)
	button.nameText:SetTextColor(1, 1, 1)

	-- Edit/Rename Button (only for custom groups)
	local isBuiltIn = (groupId == "favorites" or groupId == "nogroup")

	if not isBuiltIn then
		button.editButton = CreateFrame("Button", nil, button)
		button.editButton:SetSize(24, 24)
		button.editButton:SetPoint("RIGHT", -70, 0)

		local bg = button.editButton:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(0, 0, 0, 1)

		local texture = button.editButton:CreateTexture(nil, "ARTWORK")
		texture:SetPoint("TOPLEFT", button.editButton, "TOPLEFT", UI.SPACING_TINY, -UI.SPACING_TINY)
		texture:SetPoint("BOTTOMRIGHT", button.editButton, "BOTTOMRIGHT", -UI.SPACING_TINY, UI.SPACING_TINY)
		texture:SetTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
		button.editButton.texture = texture

		button.editButton:SetHighlightTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
		local highlightTex = button.editButton:GetHighlightTexture()
		if highlightTex then
			highlightTex:ClearAllPoints()
			highlightTex:SetPoint("TOPLEFT", button.editButton, "TOPLEFT", UI.SPACING_TINY, -UI.SPACING_TINY)
			highlightTex:SetPoint("BOTTOMRIGHT", button.editButton, "BOTTOMRIGHT", -UI.SPACING_TINY, UI.SPACING_TINY)
		end

		button.editButton:SetScript("OnClick", function(self)
			Settings:RenameGroup(groupId, groupName)
		end)

		button.editButton:SetScript("OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(L.TOOLTIP_RENAME_GROUP, 1, 1, 1)
			BFL_Tooltip:AddLine(L.TOOLTIP_RENAME_DESC, 0.8, 0.8, 0.8, true)
			BFL_Tooltip:Show()
		end)

		button.editButton:SetScript("OnLeave", function(self)
			BFL_Tooltip:Hide()
		end)
	end

	-- Color Picker Button
	button.colorButton = CreateFrame("Button", nil, button)
	button.colorButton:SetSize(24, 24)
	button.colorButton:SetPoint("RIGHT", -40, 0)

	button.colorBorder = button.colorButton:CreateTexture(nil, "BACKGROUND")
	button.colorBorder:SetAllPoints(button.colorButton)
	button.colorBorder:SetColorTexture(0, 0, 0, 0)

	button.colorSwatch = button.colorButton:CreateTexture(nil, "ARTWORK")
	button.colorSwatch:SetPoint("TOPLEFT", button.colorButton, "TOPLEFT", UI.SPACING_TINY, -UI.SPACING_TINY)
	button.colorSwatch:SetPoint("BOTTOMRIGHT", button.colorButton, "BOTTOMRIGHT", -UI.SPACING_TINY, UI.SPACING_TINY)
	button.colorSwatch:SetColorTexture(1, 1, 1)

	-- Load current color from Groups module
	local Groups = GetGroups()
	if Groups then
		local group = Groups:Get(groupId)
		if group and group.color then
			local alpha = group.color.a
			if alpha == nil then
				alpha = 1
			end
			button.colorSwatch:SetColorTexture(group.color.r, group.color.g, group.color.b, alpha)
		else
			button.colorSwatch:SetColorTexture(1, 0.82, 0, 1)
		end
	end

	-- Highlight removed by user request
	-- button.colorButton:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")

	button.colorButton:SetScript("OnClick", function(self)
		Settings:ShowColorPicker(groupId, groupName, button.colorSwatch)
	end)

	button.colorButton:SetScript("OnEnter", function(self)
		BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
		BFL_Tooltip:SetText(L.TOOLTIP_GROUP_COLOR, GetAccentColor(1, 0.82, 0, 1))
		BFL_Tooltip:AddLine(L.TOOLTIP_GROUP_COLOR_DESC, 0.8, 0.8, 0.8, true)
		BFL_Tooltip:Show()
	end)

	button.colorButton:SetScript("OnLeave", function(self)
		BFL_Tooltip:Hide()
	end)

	-- Delete Button (only for custom groups)
	if not isBuiltIn then
		button.deleteButton = CreateFrame("Button", nil, button)
		button.deleteButton:SetSize(24, 24)
		button.deleteButton:SetPoint("RIGHT", -UI.SPACING_MEDIUM, 0)

		local bg = button.deleteButton:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(0, 0, 0, 1)

		local texture = button.deleteButton:CreateTexture(nil, "ARTWORK")
		texture:SetPoint("TOPLEFT", button.deleteButton, "TOPLEFT", UI.SPACING_TINY, -UI.SPACING_TINY)
		texture:SetPoint("BOTTOMRIGHT", button.deleteButton, "BOTTOMRIGHT", -UI.SPACING_TINY, UI.SPACING_TINY)
		SetDeleteIconTexture(texture)
		texture:SetVertexColor(0.9, 0.2, 0.2)
		button.deleteButton.texture = texture

		local highlight = button.deleteButton:CreateTexture(nil, "HIGHLIGHT")
		highlight:SetPoint("TOPLEFT", button.deleteButton, "TOPLEFT", UI.SPACING_TINY, -UI.SPACING_TINY)
		highlight:SetPoint("BOTTOMRIGHT", button.deleteButton, "BOTTOMRIGHT", -UI.SPACING_TINY, UI.SPACING_TINY)
		SetDeleteIconTexture(highlight)
		highlight:SetVertexColor(1, 0.4, 0.4)
		highlight:SetAlpha(0.8)

		button.deleteButton:SetScript("OnClick", function(self)
			Settings:DeleteGroup(groupId, groupName)
		end)

		button.deleteButton:SetScript("OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(L.TOOLTIP_DELETE_GROUP, 1, 0.2, 0.2)
			BFL_Tooltip:AddLine(L.TOOLTIP_DELETE_DESC, 0.8, 0.8, 0.8, true)
			BFL_Tooltip:Show()
		end)

		button.deleteButton:SetScript("OnLeave", function(self)
			BFL_Tooltip:Hide()
		end)
	end

	-- Drag functionality
	button:RegisterForDrag("LeftButton")
	button:SetScript("OnDragStart", function(self)
		draggedGroupButton = self
		self:SetAlpha(UI.ALPHA_DIMMED)

		self:SetScript("OnUpdate", function(updateSelf)
			local cursorX, cursorY = GetCursorPosition()
			local scale = UIParent:GetEffectiveScale()
			cursorX = cursorX / scale
			cursorY = cursorY / scale

			for _, btn in ipairs(groupButtons) do
				if btn ~= updateSelf then
					btn.bg:SetColorTexture(unpack(UI.BG_COLOR_DARK))
				end
			end

			for _, btn in ipairs(groupButtons) do
				if btn ~= updateSelf and btn:IsVisible() then
					local left, bottom, width, height = btn:GetRect()
					if
						left
						and cursorX >= left
						and cursorX <= left + width
						and cursorY >= bottom
						and cursorY <= bottom + height
					then
						btn.bg:SetColorTexture(0.3, 0.3, 0.3, 0.7)
						break
					end
				end
			end
		end)
	end)

	button:SetScript("OnDragStop", function(self)
		self:SetAlpha(1.0)
		self:SetScript("OnUpdate", nil)

		if not draggedGroupButton then
			return
		end

		local cursorX, cursorY = GetCursorPosition()
		local scale = UIParent:GetEffectiveScale()
		cursorX = cursorX / scale
		cursorY = cursorY / scale

		local targetButton = nil
		for _, btn in ipairs(groupButtons) do
			if btn ~= draggedGroupButton and btn:IsVisible() then
				local left, bottom, width, height = btn:GetRect()
				if
					left
					and cursorX >= left
					and cursorX <= left + width
					and cursorY >= bottom
					and cursorY <= bottom + height
				then
					targetButton = btn
					break
				end
			end
		end

		if targetButton then
			local draggedIndex = draggedGroupButton.orderIndex
			local targetIndex = targetButton.orderIndex

			draggedGroupButton.orderIndex = targetIndex
			targetButton.orderIndex = draggedIndex
		end

		for _, btn in ipairs(groupButtons) do
			btn.bg:SetColorTexture(unpack(UI.BG_COLOR_DARK))
		end

		draggedGroupButton = nil
		Settings:SaveGroupOrder()
	end)

	button:SetScript("OnEnter", function(self)
		if draggedGroupButton and draggedGroupButton ~= self then
			self.bg:SetColorTexture(0.3, 0.3, 0.3, 0.7)
		end
	end)

	button:SetScript("OnLeave", function(self)
		if not draggedGroupButton or draggedGroupButton == self then
			self.bg:SetColorTexture(unpack(UI.BG_COLOR_DARK))
		end
	end)

	return button
end

-- Parse FriendGroups note format: "ActualNote#Group1#Group2#Group3"
local function ParseFriendGroupsNote(noteText)
	if not noteText or noteText == "" then
		return "", {}
	end

	BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r     Parsing note:", noteText)

	local parts = { strsplit("#", noteText) }
	local actualNote = parts[1] or ""
	local groups = {}

	BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r     Split into", #parts, "parts")

	for i = 2, #parts do
		local groupName = strtrim(parts[i])
		if groupName ~= "" then
			table.insert(groups, groupName)
			BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r     Found group:", groupName)
		end
	end

	BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r     Actual note:", actualNote)
	BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r     Total groups found:", #groups)

	return actualNote, groups
end

--------------------------------------------------------------------------
-- PUBLIC API
--------------------------------------------------------------------------

-- Initialize the settings frame
function Settings:OnLoad(frame)
	settingsFrame = frame
	if not settingsFrame then
		return
	end

	-- Setup close button
	if settingsFrame.CloseButton then
		settingsFrame.CloseButton:SetScript("OnClick", function()
			self:HideLegacyWindow()
		end)
	end

	settingsFrame:HookScript("OnHide", function(owner)
		if owner:IsShown() then return end
		self:ClearFilterSortPreview(true)
		self:HideFilterSortEditorPanel()
	end)
	BFL:InstallLocalEscapeHandler(settingsFrame)
end

-- Compatibility for older internal links and imported beta opt-ins.
function Settings:IsSettingsCenterEnabled()
	return false
end

function Settings:ShowSettingsCenter()
	self:ShowLegacy()
	return true
end

function Settings:HideLegacyWindow()
	self:ClearFilterSortPreview(true)
	self:HideFilterSortEditorPanel()
	if settingsFrame then
		settingsFrame:Hide()
	end
	local review = BFL:GetModule("LegacySettingsReview")
	if review then review:Deactivate() end
end

-- Keep an already-open settings window adjacent to the active Friends UI.
-- Opening the window establishes the same anchor, but a live Legacy/Modern
-- style switch changes the required side-tab clearance without reopening it.
function Settings:RefreshVisibleWindowAnchor()
	if not (settingsFrame and settingsFrame:IsShown()) then return end
	local frameSettings = BFL:GetModule("FrameSettings")
	if frameSettings:ApplySettingsWindowAttachment(settingsFrame) then return end
	local FriendsUI = BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.AnchorAuxiliaryWindow then
		FriendsUI:AnchorAuxiliaryWindow(settingsFrame, 0, true)
	elseif BFL.IsClassic and BetterFriendsFrame and frameSettings.db then
		frameSettings:AnchorClassicSettings(settingsFrame, BetterFriendsFrame)
	elseif BetterFriendsFrame then
		settingsFrame:ClearAllPoints()
		settingsFrame:SetPoint("TOPLEFT", BetterFriendsFrame, "TOPRIGHT", 5, 0)
	end
end

-- All entry points use the redesigned standard Settings.
function Settings:Show()
	self:ShowLegacy()
end

local redesignHintResetForReload = false

function Settings:ResetRedesignHintForReload()
	local db = GetDB()
	if not db then return end

	redesignHintResetForReload = true
	db:Set("settingsRedesignHintSeen", false)
	local hints = BFL:GetModule("FeatureHints")
	if hints then hints:Hide("settings.redesign") end
end

function Settings:ShowRedesignHint()
	local hints = BFL:GetModule("FeatureHints")
	local db = GetDB()
	local friendsFrame = _G.BetterFriendsFrame
	if redesignHintResetForReload or not hints or not db or not friendsFrame or not friendsFrame:IsVisible() then return false end
	local onboarding = BFL:GetModule("AppearanceOnboarding")
	if db:Get("settingsRedesignHintSeen", false) or (InCombatLockdown and InCombatLockdown())
		or (onboarding and onboarding.active) then return false end

	local shown = hints:Show({
		id = "settings.redesign",
		title = L.SETTINGS_REDESIGN_HINT_TITLE,
		anchor = friendsFrame,
		entries = {
			{
				text = L.SETTINGS_REDESIGN_HINT_BODY,
				actionText = L.BROKER_ACTION_SETTINGS,
				onClick = function() self:ShowLegacy() end,
			},
		},
	})
	if shown then db:Set("settingsRedesignHintSeen", true) end
	return shown
end

function Settings:OnPlayerLogin()
	local db = GetDB()
	local friendsFrame = _G.BetterFriendsFrame
	if not db or not friendsFrame or db:Get("settingsRedesignHintSeen", false) then return end

	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	local function TryShow()
		if db:Get("settingsRedesignHintSeen", false) or self:ShowRedesignHint() then
			events:UnregisterAllEvents()
		end
	end

	local function ScheduleTryShow()
		if friendsFrame:IsVisible() and not db:Get("settingsRedesignHintSeen", false) then
			-- Wait for the friends window to finish laying out.
			C_Timer.After(0, TryShow)
		end
	end
	friendsFrame:HookScript("OnShow", ScheduleTryShow)
	events:SetScript("OnEvent", ScheduleTryShow)
	ScheduleTryShow()
end

function Settings:ShowChangelog()
	self:ShowLegacy()
	local review = BFL:GetModule("LegacySettingsReview")
	if review and review.active then
		review:Focus(review.home.releaseTitle)
	end
end

-- Open the settings based on the legacy XML window, including old tab links.
function Settings:ShowLegacy(categoryID, focusSection)
	if not settingsFrame then
		settingsFrame = BetterFriendlistSettingsFrame
	end

	if settingsFrame then
		local frameSettings = BFL:GetModule("FrameSettings")
		local detached = frameSettings:IsSettingsWindowDetached()
		if not detached and _G.BetterFriendsFrame and not _G.BetterFriendsFrame:IsShown() then
			if _G.ToggleBetterFriendsFrame then
				_G.ToggleBetterFriendsFrame()
			end
		end
		self:LoadSettings()
		frameSettings:InitializeSettingsWindow(settingsFrame)
		frameSettings:ApplySettingsWindowAttachment(settingsFrame)
		settingsFrame:Show()
		local review = BFL:GetModule("LegacySettingsReview")
		if review then
			review:Open(settingsFrame, self, categoryID, focusSection)
			return
		end

		self:RefreshCategories()
		self:RefreshVisibleWindowAnchor()
		self:SelectCategory(categoryID or currentTab or 1) -- Restore or show first category
		self:ScrollToLegacySection(focusSection)
	else
		-- BFL:DebugPrint("|cffff0000BetterFriendlist Settings:|r Frame not initialized!")
	end
end

function Settings:ScrollToLegacySection(section)
	local scrollFrame = settingsFrame and settingsFrame.ContentScrollFrame
	local content = scrollFrame and scrollFrame.Content
	local anchor = self.legacySectionAnchors and self.legacySectionAnchors[section]
	if not (scrollFrame and content and anchor and anchor.GetTop and scrollFrame.SetVerticalScroll) then
		return
	end

	if scrollFrame.UpdateScrollChildRect then
		pcall(scrollFrame.UpdateScrollChildRect, scrollFrame)
	end

	local contentTop = content:GetTop()
	local anchorTop = anchor:GetTop()
	if not (contentTop and anchorTop) then
		return
	end

	local offset = math.max(0, contentTop - anchorTop - 8)
	pcall(scrollFrame.SetVerticalScroll, scrollFrame, offset)
end

local function NotifyLegacyReviewTabBuilt(tab)
	local review = BFL:GetModule("LegacySettingsReview")
	if review and review.active then
		review:OnBuilt(tab)
	end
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

local function RegisterLegacySection(settings, section, anchor)
	settings.legacySectionAnchors = settings.legacySectionAnchors or {}
	settings.legacySectionAnchors[section] = anchor
	anchor.BFL_LegacyAnchor = section
end

-- ===========================================
-- TAB SYSTEM: Central Definition
-- ===========================================
local TAB_DEFINITIONS = {
	-- Stable Tabs (always visible)
	{
		id = 1,
		name = L.SETTINGS_TAB_GENERAL,
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\settings.blp",
		beta = false,
	},
	{
		id = 15,
		name = L.SETTINGS_CENTER_PAGE_FRIEND_TABS or "Friend Tabs",
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\layout.blp",
		beta = false,
		retailOnly = true,
		modernOnly = true,
	},
	{
		id = 13,
		name = L.SETTINGS_TAB_FRIEND_TAGS or "Friend Tags",
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\tag.blp",
		beta = false,
	},
	{
		id = 10,
		name = L.SETTINGS_TAB_THEME or "Theme",
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\sliders.blp",
		beta = false,
		-- Theme is a standard Retail and Classic settings tab.
	},
	{
		id = 2,
		name = L.SETTINGS_TAB_FONTS,
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\type.blp",
		beta = false,
	},
	{
		id = 3,
		name = L.SETTINGS_TAB_GROUPS,
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\users.blp",
		beta = false,
	},
	{
		id = 8,
		name = L.SETTINGS_TAB_RAID,
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\shield.blp",
		beta = false,
	},
	{
		id = 9,
		name = L.SETTINGS_TAB_WHO or "Who",
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\search.blp",
		beta = false,
	},
	{
		id = 4,
		name = L.SETTINGS_TAB_ADVANCED,
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\sliders.blp",
		beta = false,
	},
	{
		id = 11,
		name = L.SETTINGS_TAB_FILTER_SORT or "QuickFilter & Sorter",
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\filter.blp",
		beta = true,
	},
	{
		id = 14,
		name = L.CONTACT_MEMORY_TITLE or "Private Notes",
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\file-text.blp",
		beta = false,
	},
	{
		id = 12,
		name = L.SETTINGS_TAB_GUILD or GUILD or "Guild",
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\guild.blp",
		beta = true,
		retailOnly = true,
	},

	-- Data Broker & Global Sync (Stable)
	{
		id = 5,
		name = L.SETTINGS_TAB_DATABROKER,
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\activity.blp",
		beta = false,
	},
	{
		id = 6,
		name = L.SETTINGS_TAB_GLOBAL_SYNC,
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\globe.blp",
		beta = false,
	},

	-- Special Tabs (Force to new line)
	{
		id = 7,
		name = L.STREAMER_MODE_TITLE,
		icon = "Interface\\AddOns\\BetterFriendlist\\Icons\\twitch.blp",
		beta = false,
	},
	-- Future beta tabs go here...
}

-- Color scheme
local COLOR_STABLE = "|cffffff00" -- Gold
local COLOR_BETA = "|cffff8800" -- Orange

local function GetAccentColor(fallbackR, fallbackG, fallbackB, fallbackA)
	if BFL.GetThemeAccentColor then
		return BFL:GetThemeAccentColor(fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1)
	end
	return fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1
end

local function UsesThemeIconAccent()
	return (BFL.UsesDarkSkinTheme and BFL:UsesDarkSkinTheme())
		or (BFL.IsEllesmereUISkinActive and BFL:IsEllesmereUISkinActive())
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

local function IsTabAvailableForClient(tabDef)
	if tabDef.id == 6 then
		return BFL.GlobalSync:IsAvailable()
	end
	if tabDef.retailOnly and BFL.IsRetail ~= true then
		return false
	end
	if tabDef.modernOnly then
		local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
		return FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive()
	end
	return true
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

-- Get all tabs that should be visible based on current settings
local function GetVisibleTabs()
	local betaEnabled = BetterFriendlistDB and BetterFriendlistDB.enableBetaFeatures or false
	local visibleTabs = {}

	for _, tabDef in ipairs(TAB_DEFINITIONS) do
		-- Show tab if: it's stable OR (it's beta AND beta features are enabled)
		if IsTabAvailableForClient(tabDef) and (not tabDef.beta or betaEnabled) then
			table.insert(visibleTabs, tabDef)
		end
	end

	return visibleTabs
end

local function IsTabVisible(tabID)
	for _, tabDef in ipairs(GetVisibleTabs()) do
		if tabDef.id == tabID then
			return true
		end
	end
	return false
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

-- Refresh category visibility (Beta features toggle)
function Settings:GetLegacyTabAvailability(tabID)
	for _, def in ipairs(TAB_DEFINITIONS) do
		if def.id == tabID and (not def.retailOnly or BFL.IsRetail == true) then
			if tabID == 6 and not IsTabAvailableForClient(def) then return false, "client" end
			if IsTabVisible(tabID) then
				return true
			end
			return false, def.beta and "beta" or "modern"
		end
	end
	return false, "client"
end

function Settings:ShowLegacyReview(anchor)
	self:ShowLegacy(nil, anchor)
end

function Settings:RefreshCategories()
	local review = BFL:GetModule("LegacySettingsReview")
	if review and review.active then
		review:UpdateAvailability()
		return
	end

	if not settingsFrame then
		settingsFrame = BetterFriendlistSettingsFrame
	end
	if not settingsFrame then
		return
	end

	-- Ensure CategoryList exists
	local listFrame = settingsFrame.CategoryList
	if not listFrame then
		return
	end

	local visibleCategories = GetVisibleTabs()

	-- Layout constants
	local BUTTON_HEIGHT = 32
	local SPACING = 2
	local MAX_TEXT_WIDTH = 0

	-- Update category buttons
	for i, catDef in ipairs(visibleCategories) do
		local button = categoryButtons[i]
		if not button then
			button = CreateFrame("Button", nil, listFrame)
			button:SetHeight(BUTTON_HEIGHT)

			-- Background/Highlight
			button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
			button:GetHighlightTexture():SetAlpha(UI.ALPHA_DIMMED or 0.3)
			button:GetHighlightTexture():SetBlendMode("ADD")

			-- Selected State Indicator
			button.selectedTex = button:CreateTexture(nil, "BACKGROUND")
			button.selectedTex:SetAllPoints()
			button.selectedTex:SetColorTexture(1, 1, 1, 0.1)
			button.selectedTex:Hide()

			-- Icon
			button.icon = button:CreateTexture(nil, "ARTWORK")
			button.icon:SetSize(18, 18)
			button.icon:SetPoint("LEFT", 10, 0)

			-- Text
			button.text = button:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
			button.text:SetPoint("LEFT", button.icon, "RIGHT", 10, 0)
			button.text:SetJustifyH("LEFT")

			-- Click Handler
			button:SetScript("OnClick", function(self)
				Settings:SelectCategory(self.id)
			end)

			categoryButtons[i] = button
		end

		-- Update Button Data
		button.id = catDef.id
		button:Show()
		button:ClearAllPoints()
		button:SetPoint("TOPLEFT", listFrame, "TOPLEFT", 0, -((i - 1) * (BUTTON_HEIGHT + SPACING)))
		button:SetPoint("TOPRIGHT", listFrame, "TOPRIGHT", 0, -((i - 1) * (BUTTON_HEIGHT + SPACING)))

		-- Styling
		local r, g, b = GetAccentColor(1, 0.82, 0) -- Default Gold
		if catDef.beta then
			r, g, b = 1, 0.53, 0 -- Orange
		end

		button.text:SetText(catDef.name)
		button.text:SetTextColor(r, g, b)

		if catDef.icon then
			button.icon:SetTexture(catDef.icon)
			if button.icon.SetDesaturated then
				button.icon:SetDesaturated(UsesThemeIconAccent())
			end
			button.icon:SetVertexColor(r, g, b) -- Match text color exactly
			button.icon:Show()
		else
			button.icon:Hide()
		end

		-- Measure width
		local width = button.text:GetStringWidth()
		if width > MAX_TEXT_WIDTH then
			MAX_TEXT_WIDTH = width
		end
	end

	-- Hide unused buttons
	for i = #visibleCategories + 1, #categoryButtons do
		categoryButtons[i]:Hide()
	end

	-- Dynamic Width Calculation (Icon + Gap + Text + Padding)
	local requiredWidth = 10 + 18 + 10 + MAX_TEXT_WIDTH + 20
	local sidebarWidth = math.max(requiredWidth, 150)
	listFrame:SetWidth(sidebarWidth)

	-- Update Content ScrollChild width to match visible area
	-- SettingsFrame (800) - Sidebar (sidebarWidth) - Margins
	-- MainInset Width = 790 - (sidebarWidth + 20) = 770 - sidebarWidth
	-- ScrollChild Width = MainInset Width - 33 (8 left + 25 right anchors)
	local contentWidth = (770 - sidebarWidth) - 33

	if settingsFrame.ContentScrollFrame and settingsFrame.ContentScrollFrame.Content then
		settingsFrame.ContentScrollFrame.Content:SetWidth(contentWidth)

		-- Force layout update for active tab components if needed
		local content = settingsFrame.ContentScrollFrame.Content
		if content.GeneralTab and content.GeneralTab:IsVisible() then
			-- Re-trigger logic if strictly needed, but OnSizeChanged usually fires automatically if width changed
		end
	end
end

function Settings:RefreshGlobalSyncAvailability()
	if not settingsFrame or not settingsFrame:IsShown() then return end
	self:RefreshCategories()
	local review = BFL:GetModule("LegacySettingsReview")
	if currentTab == 6 and not (review and review.active) and not IsTabVisible(6) then
		self:SelectCategory(1)
	end
end

-- Hide the settings window
function Settings:Hide()
	self:HideLegacyWindow()
end

function Settings:RefreshCategoryVisualState()
	for _, button in pairs(categoryButtons) do
		-- Determine if beta category for color restoration
		local isBeta = false
		for _, def in ipairs(TAB_DEFINITIONS) do
			if def.id == button.id and def.beta then
				isBeta = true
				break
			end
		end

		if button.id == currentTab then
			-- SELECTED STATE
			if button.selectedTex then
				button.selectedTex:Show()
			end
			button.text:SetTextColor(1, 1, 1) -- White Text
			if button.icon then
				local themed = UsesThemeIconAccent()
				if button.icon.SetDesaturated then
					button.icon:SetDesaturated(themed == true)
				end
				if themed then
					button.icon:SetVertexColor(GetAccentColor(1, 0.82, 0))
				else
					button.icon:SetVertexColor(1, 1, 1)
				end
			end
		else
			-- UNSELECTED STATE
			if button.selectedTex then
				button.selectedTex:Hide()
			end

			local r, g, b
			if isBeta then
				r, g, b = 1, 0.53, 0 -- Beta Orange
			else
				r, g, b = GetAccentColor(1, 0.82, 0) -- Normal Gold
			end

			button.text:SetTextColor(r, g, b)
			if button.icon then
				if button.icon.SetDesaturated then
					button.icon:SetDesaturated(UsesThemeIconAccent())
				end
				button.icon:SetVertexColor(r, g, b)
			end
		end
	end
end

-- Select a settings category
function Settings:SelectCategory(categoryID)
	if not settingsFrame then
		return
	end

	if not IsTabVisible(categoryID) then
		categoryID = 1
	end

	currentTab = categoryID
	if categoryID ~= 11 then
		self:ClearFilterSortPreview(true)
		self:HideFilterSortEditorPanel()
	end

	self:RefreshCategoryVisualState()

	local content = settingsFrame.ContentScrollFrame.Content
	if content then
		if content.GeneralTab then
			content.GeneralTab:Hide()
		end
		if content.FriendTabsTab then
			content.FriendTabsTab:Hide()
		end
		if content.ThemeTab then
			content.ThemeTab:Hide()
		end
		if content.FontsTab then
			content.FontsTab:Hide()
		end
		if content.GroupsTab then
			content.GroupsTab:Hide()
		end
		if content.AdvancedTab then
			content.AdvancedTab:Hide()
		end
		if content.FilterSortTab then
			content.FilterSortTab:Hide()
		end
		if content.ContactMemoryTab then
			content.ContactMemoryTab:Hide()
		end
		if content.FriendTagsTab then
			content.FriendTagsTab:Hide()
		end
		if content.GuildTab then
			content.GuildTab:Hide()
		end
		if content.StreamerTab then
			content.StreamerTab:Hide()
		end
		if content.BrokerTab then
			content.BrokerTab:Hide()
		end
		if content.GlobalSyncTab then
			content.GlobalSyncTab:Hide()
		end
		if content.RaidTab then
			content.RaidTab:Hide()
		end
		if content.WhoTab then
			content.WhoTab:Hide()
		end

		local tablePage
		if categoryID == 1 and content.GeneralTab then
			content.GeneralTab:Show()
			tablePage = self:RefreshGeneralTab()
		elseif categoryID == 15 and content.FriendTabsTab then
			content.FriendTabsTab:Show()
			self:RefreshFriendTabsTab()
		elseif categoryID == 10 and content.ThemeTab then
			content.ThemeTab:Show()
			self:RefreshThemeTab()
		elseif categoryID == 2 and content.FontsTab then
			content.FontsTab:Show()
			self:RefreshFontsTab()
		elseif categoryID == 3 and content.GroupsTab then
			content.GroupsTab:Show()
			self:RefreshGroupsTab()
		elseif categoryID == 4 and content.AdvancedTab then
			content.AdvancedTab:Show()
			self:RefreshAdvancedTab()
		elseif categoryID == 11 and content.FilterSortTab then
			content.FilterSortTab:Show()
			self:RefreshFilterSortTab()
		elseif categoryID == 14 and content.ContactMemoryTab then
			content.ContactMemoryTab:Show()
			self:RefreshContactMemoryTab()
		elseif categoryID == 13 and content.FriendTagsTab then
			content.FriendTagsTab:Show()
			self:RefreshFriendTagsTab()
		elseif categoryID == 12 and content.GuildTab then
			content.GuildTab:Show()
			self:RefreshGuildTab()
		elseif categoryID == 5 and content.BrokerTab then
			content.BrokerTab:Show()
			self:RefreshBrokerTab()
		elseif categoryID == 6 and content.GlobalSyncTab then
			content.GlobalSyncTab:Show()
			self:RefreshGlobalSyncTab()
		elseif categoryID == 7 and content.StreamerTab then
			content.StreamerTab:Show()
			self:RefreshStreamerTab()
		elseif categoryID == 8 and content.RaidTab then
			content.RaidTab:Show()
			self:RefreshRaidTab()
		elseif categoryID == 9 and content.WhoTab then
			content.WhoTab:Show()
			self:RefreshWhoTab()
		end

		-- Review:OnBuilt already lays out the Table page and measures its current rows.
		if not tablePage then self:AdjustContentHeight(categoryID) end

		-- Reset scroll position to top (User Request: Fix scroll staying down when switching tabs)
		if settingsFrame.ContentScrollFrame then
			SafeResetVerticalScroll(settingsFrame.ContentScrollFrame)
			UpdateLegacySettingsScrollbar(settingsFrame.ContentScrollFrame)
		end
	end
end

-- Adjust the Content frame height based on the active tab's content
function Settings:AdjustContentHeight(tabID)
	if not settingsFrame then
		return
	end

	local content = settingsFrame.ContentScrollFrame.Content
	if not content then
		return
	end

	local activeTab = nil
	if tabID == 1 then
		activeTab = content.GeneralTab
	elseif tabID == 15 then
		activeTab = content.FriendTabsTab
	elseif tabID == 10 then
		activeTab = content.ThemeTab
	elseif tabID == 2 then
		activeTab = content.FontsTab
	elseif tabID == 3 then
		activeTab = content.GroupsTab
	elseif tabID == 4 then
		activeTab = content.AdvancedTab
	elseif tabID == 11 then
		activeTab = content.FilterSortTab
	elseif tabID == 14 then
		activeTab = content.ContactMemoryTab
	elseif tabID == 13 then
		activeTab = content.FriendTagsTab
	elseif tabID == 12 then
		activeTab = content.GuildTab
	elseif tabID == 5 then
		activeTab = content.BrokerTab
	elseif tabID == 6 then
		activeTab = content.GlobalSyncTab
	elseif tabID == 7 then
		activeTab = content.StreamerTab
	elseif tabID == 8 then
		activeTab = content.RaidTab
	elseif tabID == 9 then
		activeTab = content.WhoTab
	end

	if not activeTab then
		return
	end

	-- Calculate required height by measuring all visible children
	local maxHeight = self:CalculateTabContentHeight(activeTab)

	-- Get available scroll frame height
	local scrollFrame = settingsFrame.ContentScrollFrame
	local availableHeight = scrollFrame:GetHeight()

	-- Set content height to maximum of calculated height or available height
	-- This ensures no unnecessary scrolling for small content
	local newHeight = math.max(maxHeight, availableHeight)
	content:SetHeight(newHeight)
	UpdateLegacySettingsScrollbar(scrollFrame)
	if C_Timer and C_Timer.After then
		C_Timer.After(0, function()
			if settingsFrame and settingsFrame.ContentScrollFrame == scrollFrame then
				UpdateLegacySettingsScrollbar(scrollFrame)
			end
		end)
	end
end

-- Calculate the actual content height of a tab
function Settings:CalculateTabContentHeight(tab)
	if not tab then
		return 600
	end -- fallback

	local maxY = 0
	local minY = 0

	-- Iterate through all regions (textures, fontstrings, frames, etc.)
	local regions = { tab:GetRegions() }
	for _, region in ipairs(regions) do
		if region:IsShown() then
			local bottom = region:GetBottom()
			local top = region:GetTop()
			if bottom and top then
				local tabTop = tab:GetTop()
				if tabTop then
					minY = math.min(minY, bottom - tabTop)
					maxY = math.max(maxY, top - tabTop)
				end
			end
		end
	end

	-- Check all child frames
	local children = { tab:GetChildren() }
	for _, child in ipairs(children) do
		if child:IsShown() then
			local bottom = child:GetBottom()
			local top = child:GetTop()
			if bottom and top then
				local tabTop = tab:GetTop()
				if tabTop then
					minY = math.min(minY, bottom - tabTop)
					maxY = math.max(maxY, top - tabTop)
				end
			end
		end
	end

	-- Calculate total height needed (absolute value of minY gives depth below anchor)
	local totalHeight = math.abs(minY) + 20 -- Add 20px padding at bottom

	return math.max(totalHeight, 200) -- Minimum 200px height
end

-- Load settings from database into UI
function Settings:LoadSettings()
	local DB = GetDB()
	if not DB then
		return
	end

	if not settingsFrame or not settingsFrame.ContentScrollFrame then
		return
	end
	local content = settingsFrame.ContentScrollFrame.Content

	-- General tab is now populated via RefreshGeneralTab() which reads DB directly
	-- No need to manually set values here anymore

	if content and content.GroupsTab then
		local groupsTab = content.GroupsTab

		if groupsTab.ShowFavoritesGroup then
			local value = DB:Get("showFavoritesGroup", true)
			groupsTab.ShowFavoritesGroup:SetChecked(value)
		end
	end

	if content and content.AppearanceTab then
		local appearanceTab = content.AppearanceTab

		if appearanceTab.ColorClassNames then
			local value = DB:Get("colorClassNames", true)
			appearanceTab.ColorClassNames:SetChecked(value)
		end

		if appearanceTab.HideEmptyGroups then
			local value = DB:Get("hideEmptyGroups", false)
			appearanceTab.HideEmptyGroups:SetChecked(value)
		end

		if appearanceTab.ShowFactionIcons then
			local value = DB:Get("showFactionIcons", false)
			appearanceTab.ShowFactionIcons:SetChecked(value)
		end

		if appearanceTab.ShowRealmName then
			local value = DB:Get("showRealmName", false)
			appearanceTab.ShowRealmName:SetChecked(value)
		end

		if appearanceTab.GrayOtherFaction then
			local value = DB:Get("grayOtherFaction", false)
			appearanceTab.GrayOtherFaction:SetChecked(value)
		end

		if appearanceTab.ShowMobileAsAFK then
			local value = DB:Get("showMobileAsAFK", false)
			appearanceTab.ShowMobileAsAFK:SetChecked(value)
		end

		if appearanceTab.ShowMobileText then
			local value = DB:Get("showMobileText", false)
			appearanceTab.ShowMobileText:SetChecked(value)
		end

		if appearanceTab.HideMaxLevel then
			local value = DB:Get("hideMaxLevel", false)
			appearanceTab.HideMaxLevel:SetChecked(value)
		end
		if appearanceTab.AccordionGroups then
			local value = DB:Get("accordionGroups", false)
			appearanceTab.AccordionGroups:SetChecked(value)
		end

		if appearanceTab.CompactMode then
			local value = DB:Get("compactMode", false)
			appearanceTab.CompactMode:SetChecked(value)
		end
	end
end

-- Set font size and save immediately
function Settings:SetFontSize(size)
	-- REMOVED: Global font scaling disabled (User Request 2026-01-20)
	-- Do nothing
end

-- Reset to defaults
function Settings:ResetToDefaults()
	StaticPopup_Show("BETTER_FRIENDLIST_RESET_SETTINGS")
end

-- Perform the actual reset
function Settings:DoReset()
	local DB = GetDB()
	if not DB then
		-- BFL:DebugPrint("|cffff0000BetterFriendlist Settings:|r Database not available!")
		return
	end

	self:InvalidatePendingBlizzardOptionConfirmation()
	self:OnThemeChanged("blizzard")
	DB:Set("showBlizzardOption", false)
	DB:Set("compactMode", false)
	-- DB:Set("fontSize", "normal") -- REMOVED
	DB:Set("colorClassNames", true)
	DB:Set("hideEmptyGroups", false)
	DB:Set("showFactionIcons", false)
	DB:Set("showFactionBg", false)
	DB:Set("showRealmName", false)
	DB:Set("grayOtherFaction", false)
	DB:Set("grayOtherRuleset", false)
	DB:Set("showMobileAsAFK", false)
	DB:Set("treatMobileAsOffline", false) -- NEW: Feature Request
	DB:Set("showNotesAsName", false) -- NEW: Feature Request
	DB:Set("showNicknameAsName", false) -- NEW: Feature Request
	DB:Set("showNicknameInName", false) -- NEW: Feature Request
	DB:Set("windowScale", 1.0) -- NEW: Feature Request
	DB:Set("hideMaxLevel", false)
	DB:Set("accordionGroups", false)
	DB:Set("favoriteIconStyle", "bfl")
	DB:Set("friendListClickWhisperEnabled", false)
	DB:Set("friendListClickWhisperMode", "double")

	self:LoadSettings()

	-- Reset window scale to 100%
	local FrameSettings = BFL:GetModule("FrameSettings")
	if FrameSettings then
		FrameSettings:ApplyScale()
	elseif BetterFriendsFrame then
		BetterFriendsFrame:SetScale(1.0)
	end

	-- Force full display refresh - reset affects all display settings
	BFL:ForceRefreshFriendsList()

	BFL:DebugPrint("|cff20ff20BetterFriendlist:|r " .. L.SETTINGS_RESET_SUCCESS)
end

-- Refresh the group list in the Groups tab (Legacy wrapper)
function Settings:RefreshGroupList()
	-- Now uses RefreshGroupsTab which generates everything dynamically
	self:RefreshGroupsTab()
	return
end

-- Old implementation (kept for reference, but not used)
function Settings:RefreshGroupList_OLD()
	local frame = BetterFriendlistSettingsFrame
	if
		not frame
		or not frame.ContentScrollFrame
		or not frame.ContentScrollFrame.Content
		or not frame.ContentScrollFrame.Content.GroupsTab
	then
		return
	end

	local container = frame.ContentScrollFrame.Content.GroupsTab.GroupOrderSection.Container

	-- Clear existing buttons
	for _, button in ipairs(groupButtons) do
		button:Hide()
		button:SetParent(nil)
	end
	groupButtons = {}

	local DB = GetDB()
	local groupOrder = DB and DB:Get("groupOrder") or nil

	local Groups = GetGroups()
	if not Groups then
		-- BFL:DebugPrint("|cffff0000BetterFriendlist Settings:|r Groups module not available!")
		return
	end

	local allGroups = Groups:GetAll()
	local orderedGroups = {}

	if groupOrder and #groupOrder > 0 then
		for i, groupId in ipairs(groupOrder) do
			local group = allGroups[groupId]
			if group then
				table.insert(orderedGroups, { id = groupId, name = group.name, order = i })
			end
		end
		for groupId, group in pairs(allGroups) do
			local found = false
			for _, ordered in ipairs(orderedGroups) do
				if ordered.id == groupId then
					found = true
					break
				end
			end
			if not found then
				table.insert(orderedGroups, { id = groupId, name = group.name, order = #orderedGroups + 1 })
			end
		end
	else
		table.insert(orderedGroups, { id = "favorites", name = L.GROUP_FAVORITES, order = 1 })

		local customGroups = {}
		for groupId, group in pairs(allGroups) do
			if groupId ~= "favorites" and groupId ~= "nogroup" then
				table.insert(customGroups, { id = groupId, name = group.name })
			end
		end
		table.sort(customGroups, function(a, b)
			return a.name < b.name
		end)
		for _, group in ipairs(customGroups) do
			table.insert(orderedGroups, { id = group.id, name = group.name, order = #orderedGroups + 1 })
		end

		if allGroups["nogroup"] then
			table.insert(orderedGroups, { id = "nogroup", name = L.GROUP_NO_GROUP, order = #orderedGroups + 1 })
		end
	end

	local yOffset = UI.TOP_OFFSET
	for i, groupData in ipairs(orderedGroups) do
		local button = CreateGroupButton(container, groupData.id, groupData.name, i)
		button:SetPoint("TOPLEFT", UI.SPACING_SMALL, yOffset)
		button:Show()
		table.insert(groupButtons, button)
		yOffset = yOffset - UI.BUTTON_HEIGHT_STANDARD
	end

	container:SetHeight(math.max(1, #orderedGroups * UI.BUTTON_HEIGHT_STANDARD + UI.SPACING_MEDIUM))
end

-- Save group order after drag/drop
function Settings:SaveGroupOrder()
	local newOrder = {}

	local sortedButtons = {}
	for _, button in ipairs(groupButtons) do
		table.insert(sortedButtons, button)
	end
	table.sort(sortedButtons, function(a, b)
		return a.orderIndex < b.orderIndex
	end)

	for _, button in ipairs(sortedButtons) do
		table.insert(newOrder, button.groupId)
	end

	local DB = GetDB()
	if DB then
		DB:Set("groupOrder", newOrder)
		BFL:DebugPrint("|cff20ff20BetterFriendlist:|r " .. L.SETTINGS_GROUP_ORDER_SAVED)

		local Groups = GetGroups()
		if Groups and Groups.Initialize then
			Groups:Initialize()
		end

		if BetterFriendsFrame_UpdateFriendsList then
			BetterFriendsFrame_UpdateFriendsList()
		end
	end

	self:RefreshGroupList()
end

-- Show color picker for a group
local function PreviewEditedGroup(groupId)
	local review = BFL:GetModule("LegacySettingsReview")
	if review then
		review:PreviewGroup(groupId)
	end
end

function Settings:ShowGroupCountColorPicker(groupId, groupName, colorSwatch, isReset)
	PreviewEditedGroup(groupId)
	local DB = GetDB()
	if not DB then
		return
	end

	-- Handle Reset (Right Click) - Snapshot Group Color (Fix #34: includes alpha)
	if isReset then
		local Groups = GetGroups()
		local group = Groups and Groups:Get(groupId)
		local r, g, b, a = 1, 1, 1, 1
		if group and group.color then
			r, g, b = group.color.r, group.color.g, group.color.b
			a = group.color.a or 1
		end

		local groupCountColors = DB:Get("groupCountColors") or {}
		groupCountColors[groupId] = { r = r, g = g, b = b, a = a }
		DB:Set("groupCountColors", groupCountColors)

		if group then
			group.countColor = { r = r, g = g, b = b, a = a }
		end
		if colorSwatch and colorSwatch.SetColorTexture then
			colorSwatch:SetColorTexture(r, g, b, a)
		end

		BFL:ForceRefreshFriendsList()
		return
	end

	local Groups = GetGroups()
	local r, g, b = 1, 1, 1

	if Groups then
		local group = Groups:Get(groupId)
		if group then
			-- Start with current count color, or fallback to group color (or default white)
			if group.countColor then
				r, g, b = group.countColor.r, group.countColor.g, group.countColor.b
			elseif group.color then
				r, g, b = group.color.r, group.color.g, group.color.b
			end
		end
	end

	-- Robust Cleanup: Ensure no stale callbacks or state exist
	ColorPickerFrame:Hide()
	ColorPickerFrame.func = nil
	ColorPickerFrame.opacityFunc = nil
	ColorPickerFrame.cancelFunc = nil

	-- Fix #34: Get existing alpha value for count color
	local a = 1.0
	if Groups then
		local group = Groups:Get(groupId)
		if group and group.countColor and group.countColor.a then
			a = group.countColor.a
		elseif group and group.color and group.color.a then
			a = group.color.a -- Inherit from group color
		end
	end

	local info = {}
	info.r = r
	info.g = g
	info.b = b
	info.opacity = a
	info.hasOpacity = true -- Fix #34: Enable alpha slider
	info.swatchFunc = function()
		local newR, newG, newB = ColorPickerFrame:GetColorRGB()
		local newA = ColorPickerFrame:GetColorAlpha() or 1

		colorSwatch:SetColorTexture(newR, newG, newB, newA)

		local groupCountColors = DB:Get("groupCountColors") or {}
		groupCountColors[groupId] = { r = newR, g = newG, b = newB, a = newA }
		DB:Set("groupCountColors", groupCountColors)

		local Groups = GetGroups()
		if Groups then
			local group = Groups:Get(groupId)
			if group then
				group.countColor = { r = newR, g = newG, b = newB, a = newA }
			end
		end

		BFL:ForceRefreshFriendsList()
	end
	info.opacityFunc = info.swatchFunc -- Fix #34: Update on alpha slider change
	info.cancelFunc = function(previousValues)
		local prevA = previousValues.a or 1
		colorSwatch:SetColorTexture(previousValues.r, previousValues.g, previousValues.b, prevA)

		local groupCountColors = DB:Get("groupCountColors") or {}
		groupCountColors[groupId] = { r = previousValues.r, g = previousValues.g, b = previousValues.b, a = prevA }
		DB:Set("groupCountColors", groupCountColors)

		local Groups = GetGroups()
		if Groups then
			local group = Groups:Get(groupId)
			if group then
				group.countColor = { r = previousValues.r, g = previousValues.g, b = previousValues.b, a = prevA }
			end
		end

		BFL:ForceRefreshFriendsList()
	end

	if ColorPickerFrame.SetupColorPickerAndShow then
		ColorPickerFrame:SetupColorPickerAndShow(info)
		-- Force update the color RGB again to ensure internal wheel state is synced
		-- This fixes an issue in some WoW versions where the picker remembers previous drag position
		if ColorPickerFrame.SetColorRGB then
			ColorPickerFrame:SetColorRGB(info.r, info.g, info.b)
		end
	else
		ColorPickerFrame.func = info.swatchFunc
		ColorPickerFrame.cancelFunc = info.cancelFunc
		ColorPickerFrame.opacityFunc = nil
		ColorPickerFrame.hasOpacity = info.hasOpacity
		ColorPickerFrame.opacity = info.opacity
		ColorPickerFrame:SetColorRGB(info.r, info.g, info.b)
		ColorPickerFrame:Show()
	end
end

function Settings:ShowGroupArrowColorPicker(groupId, groupName, colorSwatch, isReset)
	PreviewEditedGroup(groupId)
	local DB = GetDB()
	if not DB then
		return
	end

	-- Handle Reset (Right Click) - Snapshot Group Color (Fix #34: includes alpha)
	if isReset then
		local Groups = GetGroups()
		local group = Groups and Groups:Get(groupId)
		local r, g, b, a = 1, 1, 1, 1
		if group and group.color then
			r, g, b = group.color.r, group.color.g, group.color.b
			a = group.color.a or 1
		end

		local groupArrowColors = DB:Get("groupArrowColors") or {}
		groupArrowColors[groupId] = { r = r, g = g, b = b, a = a }
		DB:Set("groupArrowColors", groupArrowColors)

		if group then
			group.arrowColor = { r = r, g = g, b = b, a = a }
		end
		if colorSwatch and colorSwatch.SetColorTexture then
			colorSwatch:SetColorTexture(r, g, b, a)
		end

		BFL:ForceRefreshFriendsList()
		return
	end

	local Groups = GetGroups()
	local r, g, b = 1, 1, 1

	if Groups then
		local group = Groups:Get(groupId)
		if group then
			if group.arrowColor then
				r, g, b = group.arrowColor.r, group.arrowColor.g, group.arrowColor.b
			elseif group.color then
				r, g, b = group.color.r, group.color.g, group.color.b
			end
		end
	end

	-- Robust Cleanup
	ColorPickerFrame:Hide()
	ColorPickerFrame.func = nil
	ColorPickerFrame.opacityFunc = nil
	ColorPickerFrame.cancelFunc = nil

	-- Fix #34: Get existing alpha value for arrow color
	local a = 1.0
	if Groups then
		local group = Groups:Get(groupId)
		if group and group.arrowColor and group.arrowColor.a then
			a = group.arrowColor.a
		elseif group and group.color and group.color.a then
			a = group.color.a -- Inherit from group color
		end
	end

	local info = {}
	info.r = r
	info.g = g
	info.b = b
	info.opacity = a
	info.hasOpacity = true -- Fix #34: Enable alpha slider
	info.swatchFunc = function()
		local newR, newG, newB = ColorPickerFrame:GetColorRGB()
		local newA = ColorPickerFrame:GetColorAlpha() or 1

		colorSwatch:SetColorTexture(newR, newG, newB, newA)

		local groupArrowColors = DB:Get("groupArrowColors") or {}
		groupArrowColors[groupId] = { r = newR, g = newG, b = newB, a = newA }
		DB:Set("groupArrowColors", groupArrowColors)

		local Groups = GetGroups()
		if Groups then
			local group = Groups:Get(groupId)
			if group then
				group.arrowColor = { r = newR, g = newG, b = newB, a = newA }
			end
		end

		BFL:ForceRefreshFriendsList()
	end
	info.opacityFunc = info.swatchFunc -- Fix #34: Update on alpha slider change
	info.cancelFunc = function(previousValues)
		local prevA = previousValues.a or 1
		colorSwatch:SetColorTexture(previousValues.r, previousValues.g, previousValues.b, prevA)

		local groupArrowColors = DB:Get("groupArrowColors") or {}
		groupArrowColors[groupId] = { r = previousValues.r, g = previousValues.g, b = previousValues.b, a = prevA }
		DB:Set("groupArrowColors", groupArrowColors)

		local Groups = GetGroups()
		if Groups then
			local group = Groups:Get(groupId)
			if group then
				group.arrowColor = { r = previousValues.r, g = previousValues.g, b = previousValues.b, a = prevA }
			end
		end

		BFL:ForceRefreshFriendsList()
	end

	if ColorPickerFrame.SetupColorPickerAndShow then
		ColorPickerFrame:SetupColorPickerAndShow(info)
		-- Fix for sticky color wheel state
		if ColorPickerFrame.SetColorRGB then
			ColorPickerFrame:SetColorRGB(info.r, info.g, info.b)
		end
	else
		ColorPickerFrame.func = info.swatchFunc
		ColorPickerFrame.cancelFunc = info.cancelFunc
		ColorPickerFrame.opacityFunc = nil
		ColorPickerFrame.hasOpacity = info.hasOpacity
		ColorPickerFrame.opacity = info.opacity
		ColorPickerFrame:SetColorRGB(info.r, info.g, info.b)
		ColorPickerFrame:Show()
	end
end

function Settings:ShowColorPicker(groupId, groupName, colorSwatch)
	PreviewEditedGroup(groupId)
	local DB = GetDB()
	if not DB then
		return
	end

	local Groups = GetGroups()
	local r, g, b = 1, 1, 1

	if Groups then
		local group = Groups:Get(groupId)
		if group and group.color then
			r, g, b = group.color.r, group.color.g, group.color.b
		else
			r, g, b = 1, 0.82, 0
		end
	end

	-- Robust Cleanup
	ColorPickerFrame:Hide()
	ColorPickerFrame.func = nil
	ColorPickerFrame.opacityFunc = nil
	ColorPickerFrame.cancelFunc = nil

	-- Fix #34: Get existing alpha value
	local a = 1.0
	if Groups then
		local group = Groups:Get(groupId)
		if group and group.color and group.color.a then
			a = group.color.a
		end
	end

	local info = {}
	info.r = r
	info.g = g
	info.b = b
	info.opacity = a
	info.hasOpacity = true -- Fix #34: Enable alpha slider
	info.swatchFunc = function()
		local newR, newG, newB = ColorPickerFrame:GetColorRGB()
		local newA = ColorPickerFrame:GetColorAlpha() or 1

		colorSwatch:SetColorTexture(newR, newG, newB, newA)

		local groupColors = DB:Get("groupColors") or {}
		groupColors[groupId] = { r = newR, g = newG, b = newB, a = newA }
		DB:Set("groupColors", groupColors)

		local Groups = GetGroups()
		if Groups then
			local group = Groups:Get(groupId)
			if group then
				group.color = { r = newR, g = newG, b = newB, a = newA }
			end
		end

		-- Force full display refresh for immediate color update
		BFL:ForceRefreshFriendsList()
	end
	info.opacityFunc = info.swatchFunc -- Fix #34: Update on alpha slider change
	info.cancelFunc = function(previousValues)
		local prevA = previousValues.a or 1
		colorSwatch:SetColorTexture(previousValues.r, previousValues.g, previousValues.b, prevA)

		local groupColors = DB:Get("groupColors") or {}
		groupColors[groupId] = { r = previousValues.r, g = previousValues.g, b = previousValues.b, a = prevA }
		DB:Set("groupColors", groupColors)

		local Groups = GetGroups()
		if Groups then
			local group = Groups:Get(groupId)
			if group then
				group.color = { r = previousValues.r, g = previousValues.g, b = previousValues.b, a = prevA }
			end
		end

		-- Force full display refresh for immediate color update
		BFL:ForceRefreshFriendsList()
	end

	if ColorPickerFrame.SetupColorPickerAndShow then
		ColorPickerFrame:SetupColorPickerAndShow(info)
		-- Fix for sticky color wheel state
		if ColorPickerFrame.SetColorRGB then
			ColorPickerFrame:SetColorRGB(info.r, info.g, info.b)
		end
	else
		ColorPickerFrame.func = info.swatchFunc
		ColorPickerFrame.cancelFunc = info.cancelFunc
		ColorPickerFrame.opacityFunc = nil
		ColorPickerFrame.hasOpacity = info.hasOpacity
		ColorPickerFrame.opacity = info.opacity
		ColorPickerFrame:SetColorRGB(info.r, info.g, info.b)
		ColorPickerFrame:Show()
	end
end

-- Delete a custom group
function Settings:DeleteGroup(groupId, groupName)
	StaticPopupDialogs["BETTERFRIENDLIST_DELETE_GROUP"] = {
		text = string.format(L.DIALOG_DELETE_GROUP_SETTINGS, groupName),
		button1 = L.DIALOG_DELETE_GROUP_BTN1,
		button2 = L.DIALOG_DELETE_GROUP_BTN2,
		OnAccept = function()
			local Groups = GetGroups()
			local DB = GetDB()

			if not Groups or not DB then
				BFL:DebugPrint("|cffff0000BetterFriendlist:|r " .. L.ERROR_FAILED_DELETE_GROUP)
				return
			end

			local success, err = Groups:Delete(groupId)
			if success then
				BFL:DebugPrint("|cff00ff00BetterFriendlist:|r " .. string.format(L.MSG_GROUP_DELETED, groupName))

				Settings:RefreshGroupList()

				-- Force full display refresh - groups affect display list structure
				BFL:ForceRefreshFriendsList()
			else
				BFL:DebugPrint(
					"|cffff0000BetterFriendlist:|r " .. string.format(L.ERROR_FAILED_DELETE, (err or L.UNKNOWN_ERROR))
				)
			end
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}
	StaticPopup_Show("BETTERFRIENDLIST_DELETE_GROUP")
end

-- Rename a custom group
function Settings:RenameGroup(groupId, currentName)
	-- Use the centralized rename dialog from Dialogs.lua which has full validation support.
	-- Pass groupId as data (4th arg) so OnShow/OnAccept can use it.
	BFL.ShowInputDialog("BETTER_FRIENDLIST_RENAME_GROUP", nil, nil, groupId)
end

-- Migrate from FriendGroups addon
function Settings:MigrateFriendGroups(cleanupNotes, force)
	local DB = GetDB()
	local Groups = GetGroups()

	if not DB or not Groups then
		-- BFL:DebugPrint("|cffff0000BetterFriendlist:|r Migration failed - modules not loaded!")
		return
	end

	-- Check if migration has already been completed
	if not force and DB:Get("friendGroupsMigrated") then
		BFL:DebugPrint("|cff00ffffBetterFriendlist:|r " .. L.MSG_MIGRATION_ALREADY_DONE)
		return
	end

	BFL:DebugPrint("|cff00ffffBetterFriendlist:|r " .. L.MSG_MIGRATION_STARTING)
	BFL:DebugPrint("|cff00ffffBetterFriendlist:|r DB module:", DB and "OK" or "MISSING")
	BFL:DebugPrint("|cff00ffffBetterFriendlist:|r Groups module:", Groups and "OK" or "MISSING")

	local migratedFriends = 0
	local migratedGroups = {}
	local groupNameMap = {}
	local assignmentCount = 0
	local allGroupNames = {}
	local friendGroupAssignments = {}

	-- PHASE 1: Collect all group names from all friends
	BFL:DebugPrint("|cff00ffffBetterFriendlist:|r Phase 1 - Collecting group names...")

	local numBNetFriends = BNGetNumFriends()
	BFL:DebugPrint("|cff00ffffBetterFriendlist:|r Scanning", numBNetFriends, "BattleNet friends...")

	for i = 1, numBNetFriends do
		local accountInfo = C_BattleNet.GetFriendAccountInfo(i)
		-- This legacy importer matches and cleans notes by BattleTag.
		if accountInfo and (not BFL.IsTitleFriend or not BFL.IsTitleFriend(accountInfo)) then
			local battleTag = accountInfo.battleTag
			local noteText = accountInfo.note

			if noteText and noteText ~= "" then
				local actualNote, friendGroups = ParseFriendGroupsNote(noteText)

				if #friendGroups > 0 then
					-- Use battleTag as persistent identifier (bnetAccountID is temporary per session)
					local friendUID = "bnet_" .. (battleTag or tostring(accountInfo.bnetAccountID))
					friendGroupAssignments[friendUID] = {
						groups = friendGroups,
						actualNote = actualNote,
						isBNet = true,
						battleTag = battleTag,
					}

					for _, groupName in ipairs(friendGroups) do
						if groupName ~= "[Favorites]" and groupName ~= "[No Group]" and groupName ~= "" then
							allGroupNames[groupName] = true
						end
					end
				end
			end
		end
	end

	local numWoWFriends = (BFL.GetNumWoWFriends and BFL.GetNumWoWFriends() or 0)
	-- BFL:DebugPrint("|cff00ffffBetterFriendlist:|r Scanning", numWoWFriends, "WoW friends...")

	for i = 1, numWoWFriends do
		local info = BFL.GetWoWFriendInfoByIndex(i)
		if info then
			-- Normalize name to always include realm
			local name = BFL:NormalizeWoWFriendName(info.name)

			-- Debug Logs for WoW Friend Migration
			if name then
				BFL:DebugPrint("  Found WoW friend:", name, "Note:", info.notes)
				local noteText = info.notes

				if noteText and noteText ~= "" then
					local actualNote, friendGroups = ParseFriendGroupsNote(noteText)

					BFL:DebugPrint("    Parsed Note:", actualNote, "Groups Found:", #friendGroups)

					if #friendGroups > 0 then
						local friendUID = "wow_" .. name
						BFL:DebugPrint("    Assigning to Groups. UID:", friendUID)

						friendGroupAssignments[friendUID] = {
							groups = friendGroups,
							actualNote = actualNote,
							isBNet = false,
							characterName = name,
						}

						for _, groupName in ipairs(friendGroups) do
							BFL:DebugPrint("      Group:", groupName)
							if groupName ~= "[Favorites]" and groupName ~= "[No Group]" and groupName ~= "" then
								allGroupNames[groupName] = true
							end
						end
					end
				else
					BFL:DebugPrint("    No note found or empty.")
				end
			else
				BFL:DebugPrint("  Name normalization failed for:", info.name)
			end
		end
	end

	-- PHASE 2: Create groups in alphabetical order
	BFL:DebugPrint("|cff00ffffBetterFriendlist:|r Phase 2 - Creating groups in alphabetical order...")

	local sortedGroupNames = {}
	for groupName in pairs(allGroupNames) do
		table.insert(sortedGroupNames, groupName)
	end
	table.sort(sortedGroupNames)

	BFL:DebugPrint("|cff00ffffBetterFriendlist:|r Creating", #sortedGroupNames, "groups...")

	local currentOrder = 2
	local groupOrderArray = { "favorites" }

	for _, groupName in ipairs(sortedGroupNames) do
		-- First: Check if a group with this name already exists (handles renamed groups too)
		local existingGroupId = Groups:GetGroupIdByName(groupName)
		if existingGroupId then
			groupNameMap[groupName] = existingGroupId
			migratedGroups[groupName] = true
			table.insert(groupOrderArray, existingGroupId)
			BFL:DebugPrint("|cffffff00BetterFriendlist:|r   [!] Existing:", groupName, "(using existing group)")
			currentOrder = currentOrder + 1
		else
			-- Group doesn't exist by name - create it
			local success, groupId = Groups:CreateWithOrder(groupName, currentOrder)
			if success and groupId then
				groupNameMap[groupName] = groupId
				migratedGroups[groupName] = true
				table.insert(groupOrderArray, groupId)
				BFL:DebugPrint("|cff00ff00BetterFriendlist:|r   Created:", groupName, "(order:", currentOrder, ")")
				currentOrder = currentOrder + 1
			else
				BFL:DebugPrint("|cffff0000BetterFriendlist:|r   FAILED:", groupName, "-", tostring(groupId))
			end
		end
	end

	table.insert(groupOrderArray, "nogroup")

	DB:Set("groupOrder", groupOrderArray)
	BFL:DebugPrint("|cff00ffffBetterFriendlist:|r Group order saved:", table.concat(groupOrderArray, ", "))

	-- PHASE 3: Assign friends to groups
	BFL:DebugPrint("|cff00ffffBetterFriendlist:|r Phase 3 - Assigning friends to groups...")

	for friendUID, data in pairs(friendGroupAssignments) do
		migratedFriends = migratedFriends + 1

		for _, groupName in ipairs(data.groups) do
			if groupName ~= "[Favorites]" and groupName ~= "[No Group]" and groupName ~= "" then
				local groupId = groupNameMap[groupName]
				if groupId then
					local success = DB:AddFriendToGroup(friendUID, groupId)
					if success then
						assignmentCount = assignmentCount + 1
					end
				end
			end
		end
	end

	-- PHASE 4: Clean up notes if requested
	if cleanupNotes then
		-- BFL:DebugPrint("|cff00ffffBetterFriendlist:|r Phase 4 - Cleaning up notes...")

		for friendUID, data in pairs(friendGroupAssignments) do
			if data.isBNet then
				-- Find bnetAccountID by battleTag (needed for BNSetFriendNote)
				local bnetAccountID = nil
				for i = 1, BNGetNumFriends() do
					local accountInfo = C_BattleNet.GetFriendAccountInfo(i)
					if accountInfo and accountInfo.battleTag == data.battleTag then
						bnetAccountID = accountInfo.bnetAccountID
						break
					end
				end

				if bnetAccountID then
					if data.actualNote ~= "" then
						BNSetFriendNote(bnetAccountID, data.actualNote)
					else
						BNSetFriendNote(bnetAccountID, "")
					end
				end
			else
				if data.actualNote ~= "" then
					BFL.SetFriendNotes(data.characterName, data.actualNote)
				else
					BFL.SetFriendNotes(data.characterName, "")
				end
			end
		end
	end

	local numGroups = 0
	for _ in pairs(migratedGroups) do
		numGroups = numGroups + 1
	end

	local cleanupMsg = cleanupNotes and ("\n|cff00ff00" .. L.SETTINGS_NOTES_CLEANED .. "|r")
		or ("\n|cffffff00" .. L.SETTINGS_NOTES_PRESERVED .. "|r")

	-- Mark migration as completed
	DB:Set("friendGroupsMigrated", true)

	BFL:DebugPrint(
		"|cff00ff00â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•"
	)
	BFL:DebugPrint("|cff00ff00BetterFriendlist: " .. L.SETTINGS_MIGRATION_COMPLETE)
	BFL:DebugPrint(
		"|cff00ff00â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•"
	)
	BFL:DebugPrint(
		string.format(
			"|cff00ffff%s|r %d\n" .. "|cff00ffff%s|r %d\n" .. "|cff00ffff%s|r %d%s",
			L.SETTINGS_MIGRATION_FRIENDS,
			migratedFriends,
			L.SETTINGS_MIGRATION_GROUPS,
			numGroups,
			L.SETTINGS_MIGRATION_ASSIGNMENTS,
			assignmentCount,
			cleanupMsg
		)
	)

	BFL:DebugPrint("|cff00ffffBetterFriendlist:|r Refreshing friends list...")
	-- Force full refresh - migration creates new groups which affect display list structure
	BFL:ForceRefreshFriendsList()
	BFL:DebugPrint("|cff00ff00BetterFriendlist:|r Friends list refreshed!")
end

-- Show migration dialog
function Settings:ShowMigrationDialog()
	StaticPopupDialogs["BETTERFRIENDLIST_MIGRATE_FRIENDGROUPS"] = {
		text = L.DIALOG_MIGRATE_TEXT,
		button1 = L.DIALOG_MIGRATE_BTN1,
		button2 = L.DIALOG_MIGRATE_BTN2,
		button3 = L.DIALOG_MIGRATE_BTN3,
		OnAccept = function()
			Settings:MigrateFriendGroups(false, true)
			BFL.NoteCleanupWizard:Show()
		end,
		OnCancel = function()
			Settings:MigrateFriendGroups(false, true)
		end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}

	StaticPopup_Show("BETTERFRIENDLIST_MIGRATE_FRIENDGROUPS")
end

-- Debug: Print database contents
function Settings:DebugDatabase()
	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r =================================")
	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r DATABASE STATE")
	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r =================================")

	if not BetterFriendlistDB then
		-- BFL:DebugPrint("|cffff0000BetterFriendlist Debug:|r BetterFriendlistDB is NIL!")
		return
	end

	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r")
	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r CUSTOM GROUPS:")
	if BetterFriendlistDB.customGroups then
		local groupCount = 0
		for groupId, groupInfo in pairs(BetterFriendlistDB.customGroups) do
			groupCount = groupCount + 1
			-- BFL:DebugPrint(string.format("|cff00ffffBetterFriendlist Debug:|r   [%s] = %s", groupId, groupInfo.name or "UNNAMED"))
		end
		-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r Total groups:", groupCount)
	else
		-- BFL:DebugPrint("|cffff0000BetterFriendlist Debug:|r customGroups table MISSING!")
	end

	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r")
	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r FRIEND ASSIGNMENTS:")
	if BetterFriendlistDB.friendGroups then
		local friendCount = 0
		local totalAssignments = 0
		local assignedFriends = {}

		for friendUID, groups in pairs(BetterFriendlistDB.friendGroups) do
			-- Filter out non-string keys before concat
			local stringKeys = {}
			for _, v in ipairs(groups) do
				if type(v) == "string" then
					table.insert(stringKeys, v)
				end
			end

			-- Only show friends that have actual group assignments
			if #stringKeys > 0 then
				friendCount = friendCount + 1
				totalAssignments = totalAssignments + #stringKeys
				table.insert(
					assignedFriends,
					string.format(
						"|cff00ffffBetterFriendlist Debug:|r   %s -> [%s]",
						friendUID,
						table.concat(stringKeys, ", ")
					)
				)
			end
		end

		-- Sort and display
		table.sort(assignedFriends)
		for _, line in ipairs(assignedFriends) do
			-- BFL:DebugPrint(line)
		end

		if friendCount == 0 then
			-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r   (No friends assigned to custom groups)")
		end
		-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r Total friends with assignments:", friendCount)
		-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r Total assignments:", totalAssignments)
	else
		-- BFL:DebugPrint("|cffff0000BetterFriendlist Debug:|r friendGroups table MISSING!")
	end

	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r")
	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r GROUP ORDER:")
	if BetterFriendlistDB.groupOrder then
		-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r", table.concat(BetterFriendlistDB.groupOrder, ", "))
	else
		-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r Using default order (nil)")
	end

	-- Show current friends list
	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r")
	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r CURRENT FRIENDS:")

	-- Battle.net friends
	local numBNetTotal, numBNetOnline = BNGetNumFriends()
	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r Battle.net Friends:", numBNetTotal, string.format("(%d online)", numBNetOnline))
	if numBNetTotal > 0 then
		for i = 1, math.min(numBNetTotal, 10) do
			local accountInfo = C_BattleNet.GetFriendAccountInfo(i)
			if accountInfo then
				local status = accountInfo.gameAccountInfo
						and accountInfo.gameAccountInfo.isOnline
						and "|cff00ff00ONLINE|r"
					or "|cffaaaaaaOFFLINE|r"
				local name = BFL:GetSafeAccountName(accountInfo.accountName, accountInfo.battleTag)
				-- BFL:DebugPrint(string.format("|cff00ffffBetterFriendlist Debug:|r   [%d] %s - %s", i, name, status))
			end
		end
		if numBNetTotal > 10 then
			-- BFL:DebugPrint(string.format("|cff00ffffBetterFriendlist Debug:|r   ... and %d more", numBNetTotal - 10))
		end
	end

	-- WoW friends
	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r")
	local numWoWFriends = (BFL.GetNumWoWFriends and BFL.GetNumWoWFriends() or 0)
	local numWoWOnline = (BFL.GetNumOnlineWoWFriends and BFL.GetNumOnlineWoWFriends() or 0)
	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r WoW Friends:", numWoWFriends, string.format("(%d online)", numWoWOnline))
	if numWoWFriends > 0 then
		for i = 1, math.min(numWoWFriends, 10) do
			local friendInfo = BFL.GetWoWFriendInfoByIndex(i)
			if friendInfo then
				local status = friendInfo.connected and "|cff00ff00ONLINE|r" or "|cffaaaaaaOFFLINE|r"
				local level = friendInfo.level and friendInfo.level > 0 and string.format(" (Lvl %d)", friendInfo.level)
					or ""
				-- BFL:DebugPrint(string.format("|cff00ffffBetterFriendlist Debug:|r   [%d] %s%s - %s", i, friendInfo.name, level, status))
			end
		end
		if numWoWFriends > 10 then
			-- BFL:DebugPrint(string.format("|cff00ffffBetterFriendlist Debug:|r   ... and %d more", numWoWFriends - 10))
		end
	end

	-- BFL:DebugPrint("|cff00ffffBetterFriendlist Debug:|r =================================")
end

--------------------------------------------------------------------------
-- EXPORT / IMPORT SYSTEM
--------------------------------------------------------------------------

-- Full backups include private notes and note backups. Global Sync carries a
-- flavor scope; installation identity and delivery journals stay local.
function Settings:ExportSettings()
	local codec = BFL.ProfileCodec
	if type(BetterFriendlistDB) ~= "table" then return nil, L.ERROR_DB_NOT_AVAILABLE end
	if not codec then return nil, L.ERROR_MODULES_NOT_LOADED end
	local exportData = {}
	for key, value in pairs(BetterFriendlistDB) do
		if not codec.LOCAL_KEYS[key] then exportData[key] = value end
	end
	exportData.exportVersion = 3
	-- Derived from this running client, never from imported SavedVariables.
	exportData.exportFlavor = codec:GetCurrentFlavor()
	-- Serialize validates the graph before traversing it; do not deep-copy an
	-- untrusted/cyclic graph first or silently truncate supported filter trees.
	local serialized = self:SerializeTable(exportData)
	if not serialized then return nil, L.ERROR_EXPORT_SERIALIZE end
	local encoded = self:EncodeString(serialized)
	if not encoded then return nil, L.ERROR_EXPORT_SERIALIZE end
	return encoded, nil
end

local function RefreshImportedProfile(reason)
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
	if StreamerMode then StreamerMode:UpdateState() end
	BFL:ForceRefreshFriendsList()
	local PreviewMode = BFL:GetModule("PreviewMode")
	if PreviewMode and PreviewMode.OnSettingChanged then PreviewMode:OnSettingChanged("settingsImport") end
end

function Settings:ImportSettings(importString)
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
	local prepared, staged, errorKey = pcall(DB.PrepareImportedProfile, DB, importData)
	if not prepared or not staged then return false, L[errorKey or "ERROR_EXPORT_STRUCTURE"] end
	self:InvalidatePendingBlizzardOptionConfirmation()

	-- Save original references, not another deep copy: modules retain references
	-- to the DB and some nested settings tables. Failed imports restore both.
	local live, previous, oldGroups = BetterFriendlistDB, {}, {}
	for key, value in pairs(live) do previous[key] = value end
	for key, value in pairs(Groups.groups or {}) do oldGroups[key] = value end
	local NoteSync = BFL:GetModule("NoteSync")
	local wasImporting = NoteSync and NoteSync.isImporting
	if NoteSync then NoteSync.isImporting = true end
	local previousVersion = BFL.SettingsVersion
	local function replace(values)
		wipe(live)
		for key, value in pairs(values) do live[key] = value end
	end
	replace(staged)
	BFL.SettingsVersion = (previousVersion or 0) + 1
	local applied = pcall(RefreshImportedProfile, "settings-import")
	if not applied then
		replace(previous)
		-- Keep the version monotonic so every consumer discards imported caches.
		BFL.SettingsVersion = BFL.SettingsVersion + 1
		pcall(RefreshImportedProfile, "settings-import-rollback")
		if Groups.groups then
			wipe(Groups.groups)
			for key, value in pairs(oldGroups) do Groups.groups[key] = value end
		end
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
			local ok = pcall(NoteSync.OnDatabaseImported, NoteSync)
			if not ok then BFL:DebugPrint("Note synchronization could not resume after profile import.") end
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

-- Show export dialog with scrollable text
function Settings:ShowExportDialog()
	local exportString, err = self:ExportSettings()

	if not exportString then
		BFL:DebugPrint("Export failed:", err or "Unknown error")
		return
	end

	-- Create or reuse export frame
	if not self.exportFrame then
		self:CreateExportFrame()
	end

	-- Set text and show
	self.exportFrame:Show()
	self.exportFrame.pasteBuffer:SetText(exportString)
	self.exportFrame.scrollFrame.editBox:HighlightText()
	self.exportFrame.scrollFrame.editBox:SetFocus()

	BFL:DebugPrint("Export complete! Copy the text from the dialog.")
end

-- Show import dialog
function Settings:ShowImportDialog()
	-- Create or reuse import frame
	if not self.importFrame then
		self:CreateImportFrame()
	end

	-- Clear and show
	self.importFrame:Show()
	self.importFrame.pasteBuffer:SetText("")
	self.importFrame.scrollFrame.editBox:SetFocus()
end

-- Create export frame
function Settings:CreateExportFrame()
	local frame = CreateFrame("Frame", "BetterFriendlistExportFrame", UIParent, "BasicFrameTemplateWithInset")
	frame:SetSize(500, 400)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:Hide()

	-- Title
	frame.title = frame:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlight")
	frame.title:SetPoint("TOP", 0, -5)
	frame.title:SetText(L.SETTINGS_EXPORT_TITLE)

	-- Info text
	frame.info = frame:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
	frame.info:SetPoint("TOPLEFT", 15, -30)
	frame.info:SetPoint("TOPRIGHT", -15, -30)
	frame.info:SetJustifyH("LEFT")
	frame.info:SetText(L.SETTINGS_EXPORT_INFO)

	-- Scroll frame with edit box
	local scrollFrame = self:CreateSettingsScrollFrame(frame)
	scrollFrame:SetPoint("TOPLEFT", UI.SPACING_MEDIUM, -60)
	scrollFrame:SetPoint("BOTTOMRIGHT", -30, 50)
	frame.scrollFrame = scrollFrame

	local editBox = CreateFrame("EditBox", nil, scrollFrame)
	editBox:SetMultiLine(true)
	editBox:SetMaxLetters(0)
	editBox:SetMaxBytes(0)
	editBox:SetFontObject(BetterFriendlistFontHighlight)
	editBox:SetWidth(460)
	editBox:SetAutoFocus(false)
	editBox:SetScript("OnEscapePressed", function(self)
		frame:Hide()
	end)
	editBox:SetScript("OnKeyUp", function(self, key)
		if IsControlKeyDown() and key == "C" then
			frame:Hide()
		end
	end)
	frame.pasteBuffer = BFL.BufferedEditBox.Attach(editBox)
	scrollFrame:SetScrollChild(editBox)
	scrollFrame.editBox = editBox

	-- Copy All button
	local copyButton = CreateFrame("Button", nil, frame, Components:GetActionButtonTemplate("GameMenuButtonTemplate"))
	copyButton:SetPoint("BOTTOM", 0, 15)
	copyButton:SetSize(120, 25)
	copyButton:SetText(L.SETTINGS_EXPORT_BTN)
	copyButton:SetNormalFontObject("BetterFriendlistFontNormal")
	copyButton:SetHighlightFontObject("BetterFriendlistFontHighlight")
	copyButton:SetScript("OnClick", function()
		frame.pasteBuffer:Finish()
		editBox:HighlightText()
		editBox:SetFocus()
	end)

	self.exportFrame = frame
end

-- Create import frame
function Settings:CreateImportFrame()
	local frame = CreateFrame("Frame", "BetterFriendlistImportFrame", UIParent, "BasicFrameTemplateWithInset")
	frame:SetSize(500, 400)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:Hide()

	-- Title
	frame.title = frame:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlight")
	frame.title:SetPoint("TOP", 0, -5)
	frame.title:SetText(L.SETTINGS_IMPORT_TITLE)

	-- Info text
	frame.info = frame:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
	frame.info:SetPoint("TOPLEFT", 15, -30)
	frame.info:SetPoint("TOPRIGHT", -15, -30)
	frame.info:SetJustifyH("LEFT")
	frame.info:SetText(L.SETTINGS_IMPORT_INFO)

	-- Scroll frame with edit box
	local scrollFrame = self:CreateSettingsScrollFrame(frame)
	scrollFrame:SetPoint("TOPLEFT", UI.SPACING_MEDIUM, -80)
	scrollFrame:SetPoint("BOTTOMRIGHT", -30, 50)
	frame.scrollFrame = scrollFrame

	local editBox = CreateFrame("EditBox", nil, scrollFrame)
	editBox:SetMultiLine(true)
	editBox:SetMaxLetters(0)
	editBox:SetMaxBytes(0)
	editBox:SetFontObject(BetterFriendlistFontHighlight)
	editBox:SetWidth(460)
	editBox:SetAutoFocus(true)
	editBox:SetScript("OnEscapePressed", function(self)
		frame:Hide()
	end)
	frame.pasteBuffer = BFL.BufferedEditBox.Attach(editBox)
	scrollFrame:SetScrollChild(editBox)
	scrollFrame.editBox = editBox

	-- Import button
	local importButton = CreateFrame("Button", nil, frame, Components:GetActionButtonTemplate("GameMenuButtonTemplate"))
	importButton:SetPoint("BOTTOM", -65, 15)
	importButton:SetSize(120, 25)
	importButton:SetText(L.SETTINGS_IMPORT_BTN)
	importButton:SetNormalFontObject("BetterFriendlistFontNormal")
	importButton:SetHighlightFontObject("BetterFriendlistFontHighlight")
	importButton:SetScript("OnClick", function()
		local importString = frame.pasteBuffer:GetText()
		local success, err = Settings:ImportSettings(importString)

		if success then
			BFL:DebugPrint(L.SETTINGS_IMPORT_SUCCESS)
			frame:Hide()
		else
			BFL:DebugPrint(L.SETTINGS_IMPORT_FAILED .. (err or "Unknown error"))
			-- Show error in UI
			StaticPopupDialogs["BETTERFRIENDLIST_IMPORT_ERROR"] = {
				text = L.SETTINGS_IMPORT_FAILED .. (err or "Unknown error"),
				button1 = "OK",
				timeout = 0,
				whileDead = true,
				hideOnEscape = true,
				preferredIndex = 3,
			}
			StaticPopup_Show("BETTERFRIENDLIST_IMPORT_ERROR")
		end
	end)

	-- Cancel button
	local cancelButton = CreateFrame("Button", nil, frame, Components:GetActionButtonTemplate("GameMenuButtonTemplate"))
	cancelButton:SetPoint("BOTTOM", 65, 15)
	cancelButton:SetSize(120, 25)
	cancelButton:SetText(L.SETTINGS_IMPORT_CANCEL)
	cancelButton:SetNormalFontObject("BetterFriendlistFontNormal")
	cancelButton:SetHighlightFontObject("BetterFriendlistFontHighlight")
	cancelButton:SetScript("OnClick", function()
		frame:Hide()
	end)

	self.importFrame = frame
end

--------------------------------------------------------------------------
-- CALLBACK FUNCTIONS (Called from Settings.lua wrapper)
--------------------------------------------------------------------------

-- Callback for CompactMode checkbox
function Settings:OnCompactModeChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("compactMode", checked)

	-- CRITICAL: Force full display refresh to recalculate button heights
	BFL:ForceRefreshFriendsList()
end

function Settings:OnSettingsSmoothScrollingChanged(checked)
	local DB = GetDB()
	if not DB then return end
	DB:Set("enableSettingsSmoothScrolling", checked == true)
	BFL:GetModule("SettingsScroll"):Refresh()
end

function Settings:OnSmoothScrollingChanged(checked)
	local DB = GetDB()
	if not DB or not BFL.IsMainline then return end
	DB:Set("enableSmoothScrolling", checked == true)
	local FriendsList = BFL:GetModule("FriendsList")
	if FriendsList and FriendsList.ApplyScrollInterpolation then FriendsList:ApplyScrollInterpolation() end
end

-- Callback for ShowBlizzardOption checkbox
function Settings:InvalidatePendingBlizzardOptionConfirmation()
	self.blizzardOptionConfirmationGeneration = (self.blizzardOptionConfirmationGeneration or 0) + 1
	if type(StaticPopup_Hide) == "function" then
		StaticPopup_Hide("BETTERFRIENDLIST_BLIZZARD_DIAGNOSTICS_CONFIRM")
	end
end

function Settings:OnShowBlizzardOptionChanged(checked, reportToChat)
	local DB = GetDB()
	if not DB then return false end
	self:InvalidatePendingBlizzardOptionConfirmation()
	local generation, profile = self.blizzardOptionConfirmationGeneration, BetterFriendlistDB
	local function RefreshControls()
		self:RefreshAdvancedTab()
	end
	local function Apply(enabled)
		DB:Set("showBlizzardOption", enabled)
		BFL:ForceRefreshFriendsList()
		RefreshControls()
		if reportToChat and DEFAULT_CHAT_FRAME then
			DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00BetterFriendlist:|r "
				.. (enabled and L.CORE_SHOW_BLIZZARD_ENABLED or L.CORE_SHOW_BLIZZARD_DISABLED))
		end
	end
	if checked ~= true then
		Apply(false)
		return true
	end
	if DB:Get("showBlizzardOption", false) == true then
		RefreshControls()
		return true
	end
	-- Rebuild the clicked checkbox from the still-disabled saved value. Only
	-- accepting the warning may commit activation, including slash entrypoints.
	RefreshControls()
	StaticPopupDialogs["BETTERFRIENDLIST_BLIZZARD_DIAGNOSTICS_CONFIRM"] = {
		text = L.DIALOG_SHOW_BLIZZARD_WARNING,
		button1 = L.DIALOG_SHOW_BLIZZARD_ACCEPT,
		button2 = CANCEL,
		OnAccept = function()
			if self.blizzardOptionConfirmationGeneration ~= generation or BetterFriendlistDB ~= profile then return end
			Apply(true)
		end,
		OnCancel = RefreshControls,
		timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
	}
	StaticPopup_Show("BETTERFRIENDLIST_BLIZZARD_DIAGNOSTICS_CONFIRM")
	return false
end

-- Callback for ColorClassNames checkbox
function Settings:OnColorClassNamesChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("colorClassNames", checked)

	-- Force full display refresh for immediate update
	BFL:ForceRefreshFriendsList()
end

-- Callback for HideEmptyGroups checkbox
function Settings:OnHideEmptyGroupsChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("hideEmptyGroups", checked)

	-- Affects which groups are shown - needs display list rebuild
	BFL:ForceRefreshFriendsList()
end

-- Show Faction Icons toggle
function Settings:OnShowFactionIconsChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("showFactionIcons", checked)

	-- Display-only change - re-render existing data
	BFL:ForceRefreshFriendsList()
end

-- Show Realm Name toggle
function Settings:OnShowRealmNameChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("showRealmName", checked)

	-- Display-only change - re-render existing data
	BFL:ForceRefreshFriendsList()
end

-- Show Favorites Group toggle
function Settings:OnShowFavoritesGroupChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("showFavoritesGroup", checked)

	-- Affects which groups are shown - needs display list rebuild
	BFL:ForceRefreshFriendsList()
end

-- Gray Other Faction toggle
function Settings:OnGrayOtherFactionChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("grayOtherFaction", checked)

	-- Display-only change - re-render existing data
	BFL:ForceRefreshFriendsList()
end

-- Show Mobile as AFK toggle
function Settings:OnShowMobileAsAFKChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("showMobileAsAFK", checked)

	-- Display-only change - re-render existing data
	BFL:ForceRefreshFriendsList()
end

-- NEW: Treat Mobile as Offline toggle (Feature Request)
function Settings:OnTreatMobileAsOfflineChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("treatMobileAsOffline", checked)

	-- IMPORTANT: This option affects data LOADING (not just display)
	-- Must force full data reload from API, not just display update
	-- UpdateFriendsList() re-reads all friends from C_BattleNet API
	-- where treatMobileAsOffline logic is applied during data processing
	local FriendsList = BFL and BFL:GetModule("FriendsList")
	if FriendsList and FriendsList.UpdateFriendsList then
		FriendsList:UpdateFriendsList()
	end
end

-- Hide Max Level toggle
function Settings:OnHideMaxLevelChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("hideMaxLevel", checked)

	-- Display-only change - re-render existing data
	BFL:ForceRefreshFriendsList()
end

-- Accordion Groups toggle
function Settings:OnAccordionGroupsChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("accordionGroups", checked)

	-- Collapse all groups to ensure clean state (Requested by User)
	local Groups = BFL:GetModule("Groups")
	if Groups then
		local allGroups = Groups:GetAll()
		for groupId, _ in pairs(allGroups) do
			Groups:SetCollapsed(groupId, true, true)
		end
	end

	-- Display-only change - re-render existing data
	BFL:ForceRefreshFriendsList()
end

-- Use UI Panel System toggle
function Settings:OnUseUIPanelSystemChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	-- Save the pending state temporarily
	DB.pendingUIPanelSystemChange = checked

	-- Show confirmation dialog
	StaticPopup_Show("BFL_CONFIRM_UI_PANEL_RELOAD")
end

-- Friend list whisper click toggle
function Settings:OnFriendListClickWhisperEnabledChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("friendListClickWhisperEnabled", checked and true or false)
	self:RefreshGeneralTab()
end

-- Friend list whisper click mode
function Settings:OnFriendListClickWhisperModeChanged(mode)
	local DB = GetDB()
	if not DB then
		return
	end

	if mode ~= "single" and mode ~= "double" then
		mode = "double"
	end

	DB:Set("friendListClickWhisperMode", mode)
end

-- Simple Mode Toggle
function Settings:OnSimpleModeChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("simpleMode", checked)
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() then
		if FriendsUI.RefreshModernConfigurationLayout then
			FriendsUI:RefreshModernConfigurationLayout("simple-mode")
		end
		if BFL.ForceRefreshFriendsList then
			BFL:ForceRefreshFriendsList()
		end
		self:RefreshThemeTab()
		return
	end

	-- Reset top tab to Friends when deactivating Simple Mode
	-- Without this, a stale activeTopTab (e.g. Recent Allies) causes ShowBottomTab
	-- to skip showing ScrollFrame, which breaks hook-driven layout updates
	if not checked and not BFL.IsClassic and BetterFriendsFrame_ShowTab then
		BetterFriendsFrame_ShowTab(1)
	end

	-- Update Main Frame Layout (Show/Hide Tabs) FIRST
	-- This ensures the Frame is on Tab 1 (Friends) and contexts like ScrollFrame visibility are established
	-- BEFORE we try to calculate SearchBox visibility/parenting.
	if BetterFriendsFrame_ShowBottomTab then
		BetterFriendsFrame_ShowBottomTab(1)
	end

	-- Refresh Friends List Layout immediately
	-- Force UpdateScrollBoxExtent explicitly for instant UI feedback (SearchBox position)
	local FriendsList = BFL:GetModule("FriendsList")
	if FriendsList and FriendsList.UpdateScrollBoxExtent then
		FriendsList:UpdateScrollBoxExtent()
		-- Double-tap: Update again on next frame to catch any layout resolution issues (SearchBox)
		C_Timer.After(0.01, function()
			if FriendsList and FriendsList.UpdateScrollBoxExtent then
				FriendsList:UpdateScrollBoxExtent()
			end
			if BFL.UpdatePortraitVisibility then
				BFL:UpdatePortraitVisibility("SettingsToggleDeferred")
			end
		end)
	end

	if BFL.ForceRefreshFriendsList then
		BFL:ForceRefreshFriendsList()
	end

	-- Update Portrait Visibility immediately
	if BFL.UpdatePortraitVisibility then
		BFL:UpdatePortraitVisibility("SettingsToggle")
	end
	self:RefreshThemeTab()
end

function Settings:OnSimpleModeShowSearchChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("simpleModeShowSearch", checked and true or false)
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if
		FriendsUI
		and FriendsUI.IsModernActive
		and FriendsUI:IsModernActive()
		and FriendsUI.RefreshModernConfigurationLayout
	then
		FriendsUI:RefreshModernConfigurationLayout("simple-mode-search")
	end
	if BFL.ForceRefreshFriendsList then
		BFL:ForceRefreshFriendsList()
	end
end

-- Legacy code (no longer used for Simple Mode)
--[[ function Settings:OnUseUIPanelSystemChanged_OLD(checked)
	local DB = GetDB()
	if not DB then return end
	
	DB:Set("useUIPanelSystem", checked)
	
	-- Apply immediately if frame is shown (only out of combat)
	if BetterFriendsFrame and BetterFriendsFrame:IsShown() and not InCombatLockdown() then
		if checked then
			-- Configure attributes and switch to ShowUIPanel
			if _G.ConfigureUIPanelAttributes then
				_G.ConfigureUIPanelAttributes(true)
			end
			BetterFriendsFrame:Hide()
			ShowUIPanel(BetterFriendsFrame)
			BFL:DebugPrint("Switched to UI Panel System")
		else
			-- Disable attributes and switch to direct Show/Hide
			-- CRITICAL: Use HideUIPanel first to properly unregister from UI Panel system
			if UIPanelWindows["BetterFriendsFrame"] then
				HideUIPanel(BetterFriendsFrame)
			else
				BetterFriendsFrame:Hide()
			end
			
			-- Now disable attributes (this removes from UIPanelWindows)
			if _G.ConfigureUIPanelAttributes then
				_G.ConfigureUIPanelAttributes(false)
			end
			
			-- Reopen with normal Show() (no longer a UIPanel)
			BetterFriendsFrame:Show()
			BFL:DebugPrint("Switched to direct Show/Hide")
		end
	elseif InCombatLockdown() then
		BFL:DebugPrint("Setting saved - will apply after combat ends")
	end
end
--]]

-- Enable Guild Tab toggle (all versions)
function Settings:OnGuildFilterModeChanged(mode)
	local DB = GetDB()
	if not DB then return end
	DB:Set("guildTabFilterMode", mode)
	local GuildFrame = BFL:GetModule("GuildFrame")
	if GuildFrame and GuildFrame.SetFilter then GuildFrame:SetFilter(mode) end
end

function Settings:OnGuildSortModeChanged(mode)
	local DB = GetDB()
	if not DB then return end
	DB:Set("guildTabSortMode", mode)
	local GuildFrame = BFL:GetModule("GuildFrame")
	if GuildFrame and GuildFrame.SetSort then GuildFrame:SetSort(mode, true) end
end

function Settings:OnShowStreamerModeButtonChanged(checked)
	local DB = GetDB()
	if not DB then return end
	DB:Set("showStreamerModeButton", checked == true)
	local StreamerMode = BFL:GetModule("StreamerMode")
	if StreamerMode then StreamerMode:UpdateState() end
end

function Settings:OnStreamerModeHeaderTextChanged(text)
	local DB = GetDB()
	if not DB then return end
	DB:Set("streamerModeHeaderText", text)
	local StreamerMode = BFL:GetModule("StreamerMode")
	if StreamerMode then StreamerMode:UpdateState() end
end

function Settings:OnEnableGuildTabChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("enableGuildTab", checked and true or false)
	self:RefreshGuildTabVisibility()
	self:RefreshGuildTab()
end

function Settings:RefreshGuildTabVisibility()
	local showGuildTab = BFL.IsGuildTabEnabled and BFL:IsGuildTabEnabled()

	if not BetterFriendsFrame then return end

	if BFL.IsClassic then
		-- Classic: Tab 3 = Guild, Tab 4 = Raid
		if BetterFriendsFrame.BottomTab3 then
			if showGuildTab then
				BetterFriendsFrame.BottomTab3:Show()
				local L = BFL.L
				BetterFriendsFrame.BottomTab3:SetText(L and L.GUILD_TAB_TITLE or GUILD or "Guild")
				BetterFriendsFrame.BottomTab3:SetScript("OnClick", function(self)
					PanelTemplates_Tab_OnClick(self, BetterFriendsFrame)
					BetterFriendsFrame_ShowBottomTab(3)
					PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
				end)
			else
				BetterFriendsFrame.BottomTab3:Hide()
				-- If currently on guild tab, switch to Friends
				if (BetterFriendsFrame.selectedTab or 1) == 3 then
					PanelTemplates_SetTab(BetterFriendsFrame, 1)
					BetterFriendsFrame_ShowBottomTab(1)
				end
			end
		end
		-- Reposition Raid tab
		if BetterFriendsFrame.BottomTab4 then
			BetterFriendsFrame.BottomTab4:ClearAllPoints()
			if showGuildTab then
				BetterFriendsFrame.BottomTab4:SetPoint("LEFT", BetterFriendsFrame.BottomTab3, "RIGHT", -15, 0)
			else
				BetterFriendsFrame.BottomTab4:SetPoint("LEFT", BetterFriendsFrame.BottomTab2, "RIGHT", -15, 0)
			end
		end
	else
		-- Retail: Guild is Top Tab 4 in FriendsTabHeader
		local header = BetterFriendsFrame.FriendsTabHeader
		local tab4 = header and header.Tab4
		if tab4 then
			if showGuildTab then
				tab4:Show()
				PanelTemplates_SetNumTabs(header, 4)
				PanelTemplates_UpdateTabs(header)
			else
				tab4:Hide()
				PanelTemplates_SetNumTabs(header, 3)
				PanelTemplates_UpdateTabs(header)
				-- If currently on guild top tab, switch to Friends top tab
				local activeTopTab = PanelTemplates_GetSelectedTab(header) or 1
				if activeTopTab == 4 then
					PanelTemplates_SetTab(header, 1)
					BetterFriendsFrame_ShowTab(1)
				end
			end
		end
	end

	-- Recalculate tab layout after visibility change
	if BFL.ApplyTabFonts then
		BFL:ApplyTabFonts()
	end

	local GuildFrame = BFL:GetModule("GuildFrame")
	if GuildFrame and GuildFrame.OnGuildTabSettingChanged then
		GuildFrame:OnGuildTabSettingChanged()
	end
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI then
		if FriendsUI.IsModernActive and FriendsUI:IsModernActive() then
			if FriendsUI.RefreshNavigation then
				FriendsUI:RefreshNavigation()
			end
		elseif FriendsUI.RestoreLegacyTabs then
			FriendsUI:RestoreLegacyTabs(false)
		end
	end
end

-- Classic: Hide Guild Tab toggle
function Settings:OnHideGuildTabChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("hideGuildTab", checked)

	-- Toggle Guild Tab visibility and reposition Raid tab immediately
	if BetterFriendsFrame and BetterFriendsFrame.BottomTab3 then
		if checked then
			BetterFriendsFrame.BottomTab3:Hide()
			-- Reposition Raid tab (Tab 4) next to WHO tab (Tab 2)
			if BetterFriendsFrame.BottomTab4 then
				BetterFriendsFrame.BottomTab4:ClearAllPoints()
				BetterFriendsFrame.BottomTab4:SetPoint("LEFT", BetterFriendsFrame.BottomTab2, "RIGHT", -15, 0)
			end
		else
			BetterFriendsFrame.BottomTab3:Show()
			-- Restore Guild tab text and click handler
			local L = BFL.L
			BetterFriendsFrame.BottomTab3:SetText(L and L.GUILD_TAB_TITLE or GUILD or "Guild")
			BetterFriendsFrame.BottomTab3:SetScript("OnClick", function(self)
				PanelTemplates_Tab_OnClick(self, BetterFriendsFrame)
				BetterFriendsFrame_ShowBottomTab(3)
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			end)
			-- Reposition Raid tab (Tab 4) next to Guild tab (Tab 3)
			if BetterFriendsFrame.BottomTab4 then
				BetterFriendsFrame.BottomTab4:ClearAllPoints()
				BetterFriendsFrame.BottomTab4:SetPoint("LEFT", BetterFriendsFrame.BottomTab3, "RIGHT", -15, 0)
			end
		end
	end
end

-- NEW: Enable In-Game Group toggle (Feature Request)
function Settings:OnEnableInGameGroupChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("enableInGameGroup", checked)

	-- Affects group structure - needs full refresh
	BFL:ForceRefreshFriendsList()

	-- Refresh settings to show/hide sub-option
	self:RefreshGeneralTab()
end

-- NEW: In-Game Group Mode (Feature Request)
function Settings:OnInGameGroupModeChanged(value)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("inGameGroupMode", value)

	-- Affects group structure - needs full refresh
	BFL:ForceRefreshFriendsList()
end

-- Enable Recently Added Group toggle
function Settings:OnEnableRecentlyAddedGroupChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("enableRecentlyAddedGroup", checked)

	-- Notify the module about the state change
	local RecentlyAddedModule = BFL:GetModule("RecentlyAdded")
	if RecentlyAddedModule and checked then
		RecentlyAddedModule:OnFeatureEnabled()
	end

	-- Affects group structure - needs full refresh
	BFL:ForceRefreshFriendsList()

	-- Refresh settings to show/hide sub-options
	self:RefreshGeneralTab()
end

-- Recently Added Duration Unit changed
function Settings:OnRecentlyAddedDurationUnitChanged(value)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("recentlyAddedDurationUnit", value)

	-- Duration change affects membership - needs full refresh
	BFL:ForceRefreshFriendsList()
end

-- Recently Added Duration Value changed
function Settings:OnRecentlyAddedDurationValueChanged(value)
	local DB = GetDB()
	if not DB then
		return
	end

	local num = tonumber(value)
	if not num or num < 1 then
		num = 1
	end
	num = math.floor(num)

	DB:Set("recentlyAddedDurationValue", num)

	-- Duration change affects membership - needs full refresh
	BFL:ForceRefreshFriendsList()
end

--------------------------------------------------------------------------
-- NEW: TAB REFRESH FUNCTIONS
--------------------------------------------------------------------------

-- Theme setting callbacks
local function IsDarkSkinThemeValue(theme)
	return theme == "dark" or theme == "custom" or theme == "atrocity" or theme == "msuf"
end

local function ApplyThemeSettingsChanged(reason)
	local ThemeManager = BFL:GetModule("ThemeManager")
	if ThemeManager and ThemeManager.ApplyCurrentTheme then
		ThemeManager:ApplyCurrentTheme(reason or "theme-settings")
	end
end

function Settings:OnHideThemeAvatarChanged(checked)
	local DB = GetDB()
	if not DB then return end
	DB:Set("hideThemeAvatar", checked == true)
	ApplyThemeSettingsChanged("theme-avatar")
	self:RefreshThemeTab()
end

local function FormatThemePercent(value)
	value = tonumber(value) or 0
	return string.format("%d%%", math.floor(value * 100 + 0.5))
end

function Settings:OnThemeChanged(theme)
	local DB = GetDB()
	if not DB then
		return
	end

	local ThemeManager = BFL:GetModule("ThemeManager")
	local validTheme = ThemeManager and ThemeManager.IsValidTheme and ThemeManager:IsValidTheme(theme)
	if not validTheme then
		theme = "blizzard"
	end
	-- Dark and Custom are standard theme values.
	-- They remain selectable even when Beta Features are disabled.
	-- Only unavailable addon-backed themes fall back to Blizzard.
	if ThemeManager and ThemeManager.IsThemeAvailable and not ThemeManager:IsThemeAvailable(theme) then
		if theme == "msuf" then return end
		theme = "blizzard"
	end
	if
		theme == "ellesmereui"
		and (not BFL.IsEllesmereUIAvailable or not BFL:IsEllesmereUIAvailable())
	then
		theme = "blizzard"
	end

	local oldPreferredTheme = ThemeManager and ThemeManager:GetPreferredTheme() or DB:Get("theme", "blizzard")
	local oldEffectiveTheme = BFL.GetEffectiveTheme and BFL:GetEffectiveTheme() or oldPreferredTheme
	if ThemeManager and (theme == "msuf" or oldPreferredTheme == "msuf") then
		if theme ~= oldPreferredTheme then
			ThemeManager:ShowReloadDialog({
				onReloadAccepted = function() ThemeManager:StoreTheme(theme) end,
			})
		end
		return
	end
	if ThemeManager then
		ThemeManager:StoreTheme(theme)
	else
		DB:Set("theme", theme)
		DB:Set("enableElvUISkin", theme == "elvui")
		DB:Set("themeManuallySelected", true)
	end

	local requiresReload = ThemeManager
		and ThemeManager.ThemeSelectionRequiresReload
		and ThemeManager:ThemeSelectionRequiresReload(oldEffectiveTheme, theme)
	if requiresReload then
		if IsDarkSkinThemeValue(oldEffectiveTheme) then
			local DarkTheme = BFL:GetModule("DarkTheme")
			if DarkTheme and DarkTheme.Remove then
				DarkTheme:Remove("settings-external-theme")
			end
		end
		if ThemeManager and ThemeManager.ShowReloadDialog then
			ThemeManager:ShowReloadDialog()
		end
		return
	end

	if ThemeManager and ThemeManager.ApplyCurrentTheme then
		ThemeManager:ApplyCurrentTheme("settings")
	end
	self:RefreshThemeTab()
end

function Settings:OnLegacyElvUISkinChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	local oldStoredTheme = DB:Get("theme", "blizzard")
	local oldEffectiveTheme = BFL.GetEffectiveTheme and BFL:GetEffectiveTheme() or oldStoredTheme
	local enabled = checked == true
	DB:Set("enableElvUISkin", enabled)
	DB:Set("theme", enabled and "elvui" or "blizzard")
	DB:Set("themeManuallySelected", true)

	local ThemeManager = BFL:GetModule("ThemeManager")
	if oldEffectiveTheme == "elvui" or enabled then
		if ThemeManager and ThemeManager.ShowReloadDialog then
			ThemeManager:ShowReloadDialog()
		end
	elseif ThemeManager and ThemeManager.ApplyCurrentTheme then
		ThemeManager:ApplyCurrentTheme("legacy-elvui-setting")
	end
end

function Settings:RefreshThemeTab()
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
	local SkinEngine = BFL:GetModule("SkinEngine")
	local currentTheme = BFL.GetEffectiveTheme and BFL:GetEffectiveTheme() or DB:Get("theme", "blizzard")

	if tab.components then
		for _, component in ipairs(tab.components) do
			if component.Hide then
				component:Hide()
			end
		end
	end
	tab.components = {}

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
		local resolvedColors = SkinEngine and SkinEngine.defaultColors or {}
		if ThemePalette and SkinEngine and SkinEngine.defaultColors then
			resolvedColors = {}
			ThemePalette:ApplyToColors(resolvedColors, SkinEngine.defaultColors)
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
			local fallback = resolvedColors[definition.token] or (SkinEngine and SkinEngine.defaultColors and SkinEngine.defaultColors[definition.token])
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

	Components:AnchorChain(allFrames, -5)
	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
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
	local columns = CreateFrame("Frame", nil, tab)
	columns:SetHeight(24)
	columns:SetPoint("LEFT", 12, 0)
	columns:SetPoint("RIGHT", -12, 0)
	columns.Visible = columns:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlightSmall")
	columns.Visible:SetPoint("CENTER", columns, "RIGHT", visibleColumnX, 0)
	columns.Visible:SetWidth(72)
	columns.Visible:SetJustifyH("CENTER")
	columns.Visible:SetText(SHOW or ENABLE or "Show")
	columns.Conditional = columns:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlightSmall")
	columns.Conditional:SetPoint("CENTER", columns, "RIGHT", conditionalColumnX, 0)
	columns.Conditional:SetWidth(130)
	columns.Conditional:SetMaxLines(2)
	columns.Conditional:SetJustifyH("CENTER")
	columns.Conditional:SetText(L.SETTINGS_FRIEND_TABS_CONDITIONAL or "Conditional Visibility")
	columns.Divider = columns:CreateTexture(nil, "BACKGROUND")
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
		owner:SetScript("OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(title or "", 1, 0.82, 0)
			local text = type(description) == "function" and description() or description
			if type(text) == "string" and text ~= "" then
				BFL_Tooltip:AddLine(text, 0.85, 0.85, 0.85, true)
			end
			BFL_Tooltip:Show()
		end)
		owner:SetScript("OnLeave", function()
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
		local row = CreateFrame("Button", nil, tab)
		row:SetHeight(42)
		row:SetPoint("LEFT", 12, 0)
		row:SetPoint("RIGHT", -12, 0)
		row:RegisterForDrag("LeftButton")
		row.sectionID = entry.id
		row.orderIndex = index
		row.BFL_SearchLabels = { entry.label }

		row.Highlight = row:CreateTexture(nil, "BACKGROUND")
		row.Highlight:SetAllPoints()
		row.Highlight:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
		row.Highlight:SetBlendMode("ADD")
		row.Highlight:SetAlpha(0.28)
		row.Highlight:Hide()
		row.Divider = row:CreateTexture(nil, "BACKGROUND")
		row.Divider:SetPoint("BOTTOMLEFT", 0, 0)
		row.Divider:SetPoint("BOTTOMRIGHT", 0, 0)
		row.Divider:SetHeight(1)
		row.Divider:SetColorTexture(0.22, 0.22, 0.22, 0.45)

		row.DragHandle = row:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontDisableSmall")
		row.DragHandle:SetPoint("LEFT", 4, 0)
		row.DragHandle:SetWidth(18)
		row.DragHandle:SetText(":::")
		row.DragHandle:SetTextColor(0.55, 0.55, 0.55, 1)
		row.Order = row:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontDisableSmall")
		row.Order:SetPoint("LEFT", row.DragHandle, "RIGHT", 2, 0)
		row.Order:SetWidth(22)
		row.Order:SetJustifyH("RIGHT")
		row.Order:SetText(index)

		row.Icon = row:CreateTexture(nil, "ARTWORK")
		row.Icon:SetSize(30, 30)
		row.Icon:SetPoint("LEFT", row.Order, "RIGHT", 10, 0)
		FriendsUI:ApplyFriendTabIcon(row.Icon, entry.id, true)

		row.Label = row:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlight")
		row.Label:SetPoint("LEFT", row.Icon, "RIGHT", 10, 0)
		row.Label:SetPoint("RIGHT", row, "RIGHT", visibleColumnX - 22, 0)
		row.Label:SetJustifyH("LEFT")
		row.Label:SetMaxLines(2)
		row.Label:SetText(entry.label or entry.id)

		row.VisibleCheck = CreateFrame("CheckButton", nil, row, "SettingsCheckboxTemplate")
		row.VisibleCheck:SetPoint("CENTER", row, "RIGHT", visibleColumnX, 0)
		SetCheckButtonText(row.VisibleCheck)
		row.VisibleCheck:SetChecked(FriendsUI:IsFriendTabVisible(entry.id))
		row.VisibleCheck:SetScript("OnClick", function(check)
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
		row.ConditionalCheck = CreateFrame("CheckButton", nil, row, "SettingsCheckboxTemplate")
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
			row.ConditionalCheck:SetScript("OnClick", function(check)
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

		row:SetScript("OnDragStart", function()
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
		row:SetScript("OnDragStop", function()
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

	Components:AnchorChain(allFrames, -5)
	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
end

-- Refresh General Tab with new component library
local function CenterNumericInput(editBox)
	editBox:SetTextInsets(6, 6, 0, 0)
	editBox:SetJustifyH("CENTER")
end

local function GetFormatFieldDescription(isInfo)
	local description = isInfo and L.SETTINGS_INFO_FORMAT_DESC or L.SETTINGS_NAME_FORMAT_DESC
	if isInfo then
		description = description .. "\n" .. L.SETTINGS_FORMAT_STATUSONLINE_TOKEN .. "\n" .. L.SETTINGS_FORMAT_MULTI_ACCOUNT_TOKENS
	end
	if BFL.IsForever then description = description .. "\n" .. L.SETTINGS_FORMAT_RULESET_TOKENS end
	return description
end

function Settings:GetFormatFields(isInfo)
	local fields, seen = {}, {}
	for line in GetFormatFieldDescription(isInfo):gmatch("[^\n]+") do
		local plain = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		local _, last, token = plain:find("(%%[a-z]+%%)")
		if token and not seen[token] then
			seen[token] = true
			fields[#fields + 1] = { token = token, description = plain:sub(last + 1):gsub("^%s*%-%s*", "") }
		end
	end
	return fields
end

local function SetCustomFormatVisibility(rows, visible, refresh)
	if rows[1].BFL_LegacyAvailable == visible then return end
	for _, row in ipairs(rows) do
		row.BFL_LegacyAvailable = visible
		row:SetShown(visible)
	end
	if refresh then NotifyLegacyReviewTabBuilt(rows[1]:GetParent()) end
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

function Settings:RefreshTablePage(tab, editor)
	if not tab.BFL_ShowingTablePage then
		for _, component in ipairs(tab.components or {}) do
			if component.Hide then component:Hide() end
		end
	end

	local rows = {}
	editor:Build(tab, rows, function() NotifyLegacyReviewTabBuilt(tab) end)
	tab.components = rows
	tab.BFL_ShowingTablePage = true
	NotifyLegacyReviewTabBuilt(tab)
end

function Settings:RefreshMainFrameControls()
	if not (settingsFrame and settingsFrame:IsShown()) then return end
	local content = settingsFrame.ContentScrollFrame and settingsFrame.ContentScrollFrame.Content
	local tab = content and content.GeneralTab
	local controls = tab and tab.BFL_MainFrameControls
	local frameSettings = BFL:GetModule("FrameSettings")
	if not (controls and frameSettings and frameSettings.db) then return end
	local layoutKey = frameSettings:GetLayoutKey()
	frameSettings:EnsureLayout(layoutKey)
	local size = frameSettings.db.mainFrameSize[layoutKey]
	local minWidth, maxWidth, minHeight, maxHeight = frameSettings:GetSizeLimits(layoutKey)
	local minScale, maxScale = frameSettings:GetScaleLimits()
	local function UpdateInput(control, label, value, low, high, isFloat)
		control.Label:SetText(("%s (%s-%s)"):format(label, low, high))
		control.BFL_GeometryInputRange = { low, high, isFloat }
		if not control.Input:HasFocus() then control:SetValue(tostring(value)) end
	end
	UpdateInput(controls.width, L.SETTINGS_FRAME_WIDTH, size.width, minWidth, maxWidth)
	UpdateInput(controls.height, L.SETTINGS_FRAME_HEIGHT, size.height, minHeight, maxHeight)
	UpdateInput(controls.scale, L.SETTINGS_FRAME_SCALE, frameSettings.db.windowScale, minScale, maxScale, true)
	controls.lock:SetValue(frameSettings.db.lockWindow == true)
	controls.showLockButton:SetValue(frameSettings.db.showWindowLockButton ~= false)
end

function Settings:RefreshGeneralTab()
	local tableView = BFL:GetModule("TableView")
	local tableMode = tableView and tableView:IsActive() or false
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
	local editor = tableMode and review and review.active and review.route == "table" and BFL:GetModule("TableSettings")
	if editor then
		self:RefreshTablePage(tab, editor)
		return true
	end

	-- Clear existing content (but keep the tab frame itself)
	if tab.components then
		for _, component in ipairs(tab.components) do
			if component.Hide then
				component:Hide()
			end
		end
	end
	tab.components = {}
	tab.BFL_ShowingTablePage = nil

	local allFrames = {}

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

	-- ========================================
	-- Header: Name Formatting (Phase 22 - Preset System)
	-- ========================================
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
			GetFormatFieldDescription(false)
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

	-- ========================================
	-- Header: Friend Info Formatting (Phase 22)
	-- ========================================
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
			GetFormatFieldDescription(true)
		)
	end
	if tableMode then infoCustomInput.Input:Disable() end
	table.insert(allFrames, infoCustomInput)
	infoCustomRows = AddFormatColorControls(self, tab, allFrames, DB, infoCustomInput, true, formatColorSwatches)
	SetCustomFormatVisibility(infoCustomRows, DB:Get("infoFormatPreset", "default") == "custom")

	-- Spacer before next section
	table.insert(allFrames, Components:CreateSpacer(tab))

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

	-- Header: Group Management
	local groupHeader = Components:CreateHeader(tab, L.SETTINGS_GROUP_MANAGEMENT or "Group Management", "SETTINGS_GROUP_MANAGEMENT")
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

	if IsLegacyReviewActive() then
		local FriendsList = BFL:GetModule("FriendsList")
		local Registry = BFL:GetModule("FilterSortRegistry")
		if FriendsList and Registry then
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

	-- Spacer before next section
	table.insert(allFrames, Components:CreateSpacer(tab))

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

	-- Anchor all frames vertically
	Components:AnchorChain(allFrames, -5)

	-- Store components for cleanup
	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
end

local function OpenLegacyFriendTagEditor(tagId)
	local Editor = BFL:GetModule("FriendTagEditor")
	if Editor and Editor.Show then
		Editor:Show(tagId)
		return true
	end
	return false
end

function Settings:RefreshContactMemoryTab()
	if not settingsFrame or not Components then
		return
	end

	local tab = self:GetContactMemoryTabHost()
	if not tab then
		return
	end

	if tab.components then
		for _, component in ipairs(tab.components) do
			if component.Hide then
				component:Hide()
			end
		end
	end
	tab.components = {}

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

	Components:AnchorChain(allFrames, -5)
	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
end

local function GetLegacyFontOptions()
	local media = LibStub and LibStub("LibSharedMedia-3.0", true)
	local names = media and media:List("font") or { "Friz Quadrata TT", "Arial Narrow" }
	local paths = {}
	for index, name in ipairs(names) do
		paths[index] = BFL.FontManager:ResolveFontPath(name)
	end
	return { labels = names, values = names, fontPaths = paths, useCheckboxes = true }
end

function Settings:RefreshFriendTagsTab()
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

	if tab.components then
		for _, component in ipairs(tab.components) do
			if component.Hide then
				component:Hide()
			end
		end
	end
	tab.components = {}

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

	Components:AnchorChain(allFrames, -5)
	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
end

function Settings:RefreshGuildTab()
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

	if tab.components then
		for _, component in ipairs(tab.components) do
			if component.Hide then
				component:Hide()
			end
		end
	end
	tab.components = {}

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

	Components:AnchorChain(allFrames, -5)
	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
end

function Settings:RefreshFontsTab()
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
	if tab.components then
		for _, component in ipairs(tab.components) do
			if component.Hide then
				component:Hide()
			end
		end
	end
	tab.components = {}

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

	-- Name Font Size
	local nameSizeSlider = Components:CreateSlider(
		tab,
		L.SETTINGS_FONT_SIZE_NUM or "Font Size:",
		8,
		24, -- Min/Max
		currentNameSize, -- Current Value
		function(val)
			return tostring(val)
		end, -- Label formatter
		function(val)
			DB:Set("fontSizeFriendName", val)
			-- Fix #35/#40: Invalidate settings cache to update dynamic row heights
			local FriendsList = BFL:GetModule("FriendsList")
			if FriendsList then
				FriendsList:InvalidateSettingsCache()
			end
			C_Timer.After(0.01, function()
				BFL:ForceRefreshFriendsList()
			end)
		end,
		FONT_SETTINGS_CONTROL_WIDTH
	)
	table.insert(allFrames, nameSizeSlider)

	local nameFlagsDropdown = CreateFontFlagsDropdown(
		tab,
		DB,
		"fontOutlineFriendName",
		RefreshAllConfiguredFonts,
		FONT_SETTINGS_CONTROL_WIDTH
	)
	table.insert(allFrames, nameFlagsDropdown)

	-- Name Font Color
	local nameColorPicker = Components:CreateColorPicker(
		tab,
		L.SETTINGS_FONT_COLOR,
		currentNameColor,
		function(r, g, b, a)
			DB:Set("fontColorFriendName", { r = r, g = g, b = b, a = a })
			C_Timer.After(0.01, function()
				BFL:ForceRefreshFriendsList()
			end)
		end
	)
	table.insert(allFrames, nameColorPicker)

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

	-- Info Font Size
	local infoSizeSlider = Components:CreateSlider(
		tab,
		L.SETTINGS_FONT_SIZE_NUM or "Font Size:",
		8,
		24, -- Min/Max
		currentInfoSize, -- Current Value
		function(val)
			return tostring(val)
		end, -- Label formatter
		function(val)
			DB:Set("fontSizeFriendInfo", val)
			-- Fix #35/#40: Invalidate settings cache to update dynamic row heights
			local FriendsList = BFL:GetModule("FriendsList")
			if FriendsList then
				FriendsList:InvalidateSettingsCache()
			end
			-- Defer update to next frame
			C_Timer.After(0.01, function()
				BFL:ForceRefreshFriendsList()
			end)
		end,
		FONT_SETTINGS_CONTROL_WIDTH
	)
	table.insert(allFrames, infoSizeSlider)

	local infoFlagsDropdown = CreateFontFlagsDropdown(
		tab,
		DB,
		"fontOutlineFriendInfo",
		RefreshAllConfiguredFonts,
		FONT_SETTINGS_CONTROL_WIDTH
	)
	table.insert(allFrames, infoFlagsDropdown)

	-- Info Font Color
	local infoColorPicker = Components:CreateColorPicker(
		tab,
		L.SETTINGS_FONT_COLOR,
		currentInfoColor,
		function(r, g, b, a)
			DB:Set("fontColorFriendInfo", { r = r, g = g, b = b, a = a })
			-- Defer update to next frame
			C_Timer.After(0.01, function()
				BFL:ForceRefreshFriendsList()
			end)
		end
	)
	table.insert(allFrames, infoColorPicker)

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
	Components:AnchorChain(allFrames, -5)

	-- Store components for cleanup
	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
end

-- Refresh Groups Tab with new component library
function Settings:RefreshGroupsTab()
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

	-- Clear existing content using GetChildren for robustness against reference leaks
	local children = { tab:GetChildren() }
	for _, child in ipairs(children) do
		if child.Hide then
			child:Hide()
		end
	end
	-- Legacy compatibility (keep table clear)
	tab.components = {}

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
		24, -- Min/Max
		currentGroupSize, -- Current Value
		function(val)
			return tostring(val)
		end, -- Label formatter
		function(val)
			DB:Set("fontSizeGroupHeader", val)
			C_Timer.After(0.01, function()
				BFL:ForceRefreshFriendsList()
			end)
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

	-- Get ordered groups
	local Groups = BFL:GetModule("Groups")
	if not Groups then
		return
	end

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
			BFL:ForceRefreshFriendsList()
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
			local isTag = groupData.virtualTagGroup
			local function EditGroup()
				if isTag then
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
				not isTag and function(colorSwatch)
					self:ShowColorPicker(groupData.id, groupData.name, colorSwatch)
				end or nil,
					-- Delete callback (only for non-builtin groups)
				not isBuiltin and function()
						self:DeleteGroup(groupData.id, groupData.name)
					end or nil,
				not isTag and function(colorSwatch, isReset)
					self:ShowGroupCountColorPicker(groupData.id, groupData.name, colorSwatch, isReset)
				end or nil,
				not isTag and function(colorSwatch, isReset)
					self:ShowGroupArrowColorPicker(groupData.id, groupData.name, colorSwatch, isReset)
				end or nil,
				-- Initial Colors (New)
				{
					count = Groups:Get(groupData.id) and Groups:Get(groupData.id).countColor,
					arrow = Groups:Get(groupData.id) and Groups:Get(groupData.id).arrowColor,
					countSet = Groups:Get(groupData.id) and Groups:Get(groupData.id).countColor,
					arrowSet = Groups:Get(groupData.id) and Groups:Get(groupData.id).arrowColor,
					fallback = { r = 1, g = 1, b = 1 },
				},
				{
					cancel = CancelDrag, tagProfile = groupData.tagProfile, ruleset = groupData.ruleset,
					typeLabel = isTag and L.SETTINGS_GROUP_TYPE_TAG or groupData.ruleset and L.BROKER_COLUMN_RULESET
						or isBuiltin and L.SETTINGS_GROUP_TYPE_BUILTIN or L.SETTINGS_GROUP_TYPE_CUSTOM,
				}
			)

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

			local editLabel = isTag and L.FRIEND_TAGS_EDITOR_EDIT or L.SETTINGS_RENAME_GROUP
			local editDescription = isTag and L.FRIEND_TAGS_DYNAMIC_GROUP_TOOLTIP or L.TOOLTIP_RENAME_DESC
			if listItem.renameButton then
				listItem.renameButton:SetScript("OnEnter", function(self)
					BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
					BFL_Tooltip:SetText(editLabel, 1, 1, 1)
					BFL_Tooltip:AddLine(editDescription, 1, 1, 1, true)
					BFL_Tooltip:Show()
				end)
			end

			if listItem.colorButton then
				listItem.colorButton:SetScript("OnEnter", function(self)
					BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
					BFL_Tooltip:SetText(L.SETTINGS_GROUP_COLOR, GetAccentColor(1, 0.82, 0, 1))
					BFL_Tooltip:AddLine(L.TOOLTIP_GROUP_COLOR_DESC, 1, 1, 1, true)
					BFL_Tooltip:Show()
				end)
			end

			if listItem.deleteButton then
				listItem.deleteButton:SetScript("OnEnter", function(self)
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
	Components:AnchorChain(allFrames, -5)

	-- Store components for cleanup
	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
end

-- Both settings surfaces use the same import-before-write activation flow.
function Settings:InvalidatePendingNoteSyncConfirmation()
	self.noteSyncSettingGeneration = (self.noteSyncSettingGeneration or 0) + 1
	if type(StaticPopup_Hide) == "function" then
		StaticPopup_Hide("BETTERFRIENDLIST_SYNC_GROUPS_CONFIRM")
		StaticPopup_Hide("BETTERFRIENDLIST_SYNC_GROUPS_DISABLE")
	end
end

function Settings:OnSyncGroupsToNoteChanged(enabled)
	local NoteSync = BFL:GetModule("NoteSync")
	if not (NoteSync and NoteSync.SetEnabled) then return end
	self:InvalidatePendingNoteSyncConfirmation()
	local generation, workVersion = self.noteSyncSettingGeneration, NoteSync.workVersion
	local function IsCurrentRequest()
		return Settings.noteSyncSettingGeneration == generation and NoteSync.workVersion == workVersion
	end
	local function RefreshControls()
		Settings:RefreshAdvancedTab()
		local SettingsDesigner = BFL:GetModule("SettingsDesigner")
		if SettingsDesigner and SettingsDesigner.RefreshNoteSyncState then
			SettingsDesigner:RefreshNoteSyncState()
		end
	end
	if enabled == true then
		StaticPopupDialogs["BETTERFRIENDLIST_SYNC_GROUPS_CONFIRM"] = {
			text = L.DIALOG_SYNC_GROUPS_CONFIRM_TEXT,
			button1 = L.DIALOG_SYNC_GROUPS_CONFIRM_BTN1,
			button2 = L.DIALOG_SYNC_GROUPS_CONFIRM_BTN2,
			OnAccept = function()
				if not IsCurrentRequest() then return end
				NoteSync:SetEnabled(true)
				RefreshControls()
			end,
			OnCancel = RefreshControls,
			timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		}
		StaticPopup_Show("BETTERFRIENDLIST_SYNC_GROUPS_CONFIRM")
	else
		NoteSync:SetEnabled(false)
		workVersion = NoteSync.workVersion
		RefreshControls()
		StaticPopupDialogs["BETTERFRIENDLIST_SYNC_GROUPS_DISABLE"] = {
			text = L.DIALOG_SYNC_GROUPS_DISABLE_TEXT,
			button1 = L.DIALOG_SYNC_GROUPS_DISABLE_BTN1,
			button2 = L.DIALOG_SYNC_GROUPS_DISABLE_BTN2,
			OnAccept = function()
				if not IsCurrentRequest() then return end
				local Wizard = BFL.NoteCleanupWizard
				if Wizard and Wizard.Show then Wizard:Show() end
			end,
			timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		}
		StaticPopup_Show("BETTERFRIENDLIST_SYNC_GROUPS_DISABLE")
	end
end

-- Refresh Advanced Tab
function Settings:RefreshAdvancedTab()
	if not settingsFrame or not Components then
		return
	end

	local content = settingsFrame.ContentScrollFrame.Content
	if not content or not content.AdvancedTab then
		return
	end

	local tab = content.AdvancedTab

	-- Clear existing content (but keep the tab frame itself)
	if tab.components then
		for _, component in ipairs(tab.components) do
			if component.Hide then
				component:Hide()
			end
		end
	end
	tab.components = {}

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

	local migrateBtnRow = CreateFrame("Frame", nil, tab)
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
	local btnRow = CreateFrame("Frame", nil, tab)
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
		local NoteCleanupWizard = BFL.NoteCleanupWizard
		if NoteCleanupWizard then
			NoteCleanupWizard:Show()
		end
	end, L.WIZARD_BTN_TOOLTIP or "Open the wizard to clean up FriendGroups data from friend notes")
	cleanupButton:SetSize(200, 24)

	-- View Backup button
	local viewBackupButton = Components:CreateButton(tab, L.WIZARD_VIEW_BACKUP_BTN or "View Backup", function()
		local NoteCleanupWizard = BFL.NoteCleanupWizard
		if NoteCleanupWizard then
			NoteCleanupWizard:ShowBackupViewer()
		end
	end, L.WIZARD_VIEW_BACKUP_TOOLTIP or "Open the backup viewer to see all backed-up notes")
	viewBackupButton:SetSize(200, 24)

	local cleanupBtnRow = CreateFrame("Frame", nil, tab)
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
	local warningFrame = CreateFrame("Frame", nil, tab)
	warningFrame:SetHeight(45)
	warningFrame:SetPoint("LEFT", 20, 0)
	warningFrame:SetPoint("RIGHT", -20, 0)

	local warningIcon = warningFrame:CreateTexture(nil, "ARTWORK")
	warningIcon:SetSize(16, 16)
	warningIcon:SetPoint("TOPLEFT", 0, -2)
	warningIcon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\alert-triangle")
	warningIcon:SetVertexColor(1, 0.65, 0)

	local warningText = warningFrame:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontNormalSmall")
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
			-- If disabling Beta and currently on ANY Beta tab, switch to General
			if not checked then
				-- Theme is stable, so disabling Beta must not force Dark/Custom to Blizzard.
				-- Other beta tabs still switch back to General below.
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
					if currentTab == betaTabId then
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
			if currentTab == 1 then
				self:RefreshGeneralTab()
			elseif currentTab == 12 then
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
			if currentTab == 4 then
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
		local listContainer = CreateFrame("Frame", nil, tab)
		listContainer:SetPoint("LEFT", 20, 0)
		listContainer:SetPoint("RIGHT", -20, 0)

		local featureListTitle = listContainer:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontNormal")
		featureListTitle:SetPoint("TOPLEFT", 0, 0)
		featureListTitle:SetText(L.SETTINGS_BETA_FEATURES_LIST)
		featureListTitle:SetTextColor(1, 0.53, 0) -- Orange

		-- Dynamic list from TAB_DEFINITIONS
		local listY = -20

		for _, tabDef in ipairs(TAB_DEFINITIONS) do
			if tabDef.beta and IsTabAvailableForClient(tabDef) then
				local icon = listContainer:CreateTexture(nil, "ARTWORK")
				icon:SetSize(14, 14)
				icon:SetPoint("TOPLEFT", 5, listY)
				icon:SetTexture(tabDef.icon)
				icon:SetVertexColor(1, 0.53, 0) -- Orange

				local text = listContainer:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlightSmall")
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
	Components:AnchorChain(allFrames, -15)

	-- Store components for cleanup
	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
end

-- ===========================================
-- QUICKFILTER & SORTER BUILDER TAB (Tab ID 11, Beta)
-- ===========================================
local BFL_FILTER_SORT_EDITOR_WIDTH = 470
local BFL_FILTER_SORT_EDITOR_CONTENT_WIDTH = 420
local BFL_FILTER_SORT_EDITOR_SIDE_PADDING = 18
local BFL_FILTER_SORT_EDITOR_MAX_DEPTH = 2
local BFL_FILTER_SORT_EDITOR_FORM_LABEL_WIDTH = 86

local function BFL_Settings_ApplyBuilderButtonStyle(button, state)
	if not (button and button.SetBackdrop) then
		return
	end
	local bg = { 0.030, 0.026, 0.018, 0.90 }
	local border = { 0.48, 0.34, 0.10, 0.72 }
	local textColor = { 1, 0.82, 0, 1 }
	if state == "hover" then
		bg = { 0.085, 0.070, 0.035, 0.95 }
		border = { 0.92, 0.72, 0.20, 0.95 }
		textColor = { 1, 0.92, 0.45, 1 }
	elseif state == "selected" then
		bg = { 0.070, 0.054, 0.020, 0.94 }
		border = { 0.90, 0.68, 0.18, 0.95 }
		textColor = { 1, 0.86, 0.12, 1 }
	elseif state == "disabled" then
		bg = { 0.018, 0.016, 0.012, 0.72 }
		border = { 0.20, 0.16, 0.08, 0.46 }
		textColor = { 0.45, 0.43, 0.36, 1 }
	end
	BFL.SetOwnedBackdrop(button, {
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Buttons\\WHITE8x8",
		tile = false,
		edgeSize = 1,
		insets = { left = 1, right = 1, top = 1, bottom = 1 },
	})
	button:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
	button:SetBackdropBorderColor(border[1], border[2], border[3], border[4])
	if button.Text then
		button.Text:SetTextColor(textColor[1], textColor[2], textColor[3], textColor[4])
	end
end

local function BFL_Settings_ApplyBuilderPanelStyle(frame, bg, border)
	if not (frame and frame.SetBackdrop) then
		return
	end
	BFL.SetOwnedBackdrop(frame, {
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Buttons\\WHITE8x8",
		tile = false,
		edgeSize = 1,
		insets = { left = 1, right = 1, top = 1, bottom = 1 },
	})
	bg = bg or { 0.012, 0.011, 0.009, 0.62 }
	border = border or { 0.42, 0.31, 0.10, 0.56 }
	frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
	frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4])
end

local function BFL_Settings_ApplyBuilderRowStyle(row, state)
	if not (row and row.SetBackdrop) then
		return false
	end
	local bg = { 0.020, 0.018, 0.014, 0.64 }
	local border = { 0.18, 0.14, 0.08, 0.52 }
	if state == "selected" then
		bg = { 0.070, 0.054, 0.020, 0.88 }
		border = { 0.80, 0.60, 0.16, 0.78 }
	elseif state == "hover" then
		bg = { 0.055, 0.045, 0.022, 0.78 }
		border = { 0.62, 0.46, 0.14, 0.72 }
	elseif state == "target" then
		bg = { 0.095, 0.074, 0.025, 0.92 }
		border = { 0.96, 0.74, 0.16, 0.96 }
	end
	BFL_Settings_ApplyBuilderPanelStyle(row, bg, border)
	if row.bg then
		row.bg:Hide()
	end
	return true
end

local function BFL_Settings_GetStackHeight(frames, startY)
	local height = math.abs(startY or 0) + 24
	for _, frame in ipairs(frames or {}) do
		if frame and frame.GetHeight then
			height = height + (frame:GetHeight() or 0) + 10
		end
	end
	return height
end

local function BFL_Settings_GetBuilderButtonTemplate(parent)
	local frame = parent
	while frame do
		if frame.BFL_SettingsCenterBuilderSkin then
			return "BackdropTemplate"
		end
		if frame.BFL_ModernReviewBuilder then
			return "SharedButtonTemplate"
		end
		frame = frame.GetParent and frame:GetParent() or nil
	end
	return Components:GetActionButtonTemplate()
end

local function BFL_Settings_CreateSmallButton(parent, text, width, onClick)
	local template = BFL_Settings_GetBuilderButtonTemplate(parent)
	local useBuilderSkin = template == "BackdropTemplate"
	local button = CreateFrame("Button", nil, parent, template)
	button:SetSize(width or 64, 22)
	button.BFL_SettingsCenterBuilderSkin = useBuilderSkin
	if useBuilderSkin then
		button.Text = button:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormalSmall")
		button.Text:SetPoint("LEFT", button, "LEFT", 7, 0)
		button.Text:SetPoint("RIGHT", button, "RIGHT", -7, 0)
		button.Text:SetJustifyH("CENTER")
		button.Text:SetWordWrap(false)
		button.SetText = function(self, value)
			self.Text:SetText(value or "")
		end
		button.GetText = function(self)
			return self.Text:GetText()
		end
	elseif button.SetNormalFontObject then
		button:SetNormalFontObject("BetterFriendlistFontNormalSmall")
		button:SetHighlightFontObject("BetterFriendlistFontHighlightSmall")
		button:SetDisabledFontObject("BetterFriendlistFontDisableSmall")
	end
	button:SetText(text)
	if useBuilderSkin then
		BFL_Settings_ApplyBuilderButtonStyle(button)
	end
	if onClick then
		button:SetScript("OnClick", onClick)
	end
	if useBuilderSkin then
		button:SetScript("OnEnter", function(self)
			if self:IsEnabled() then
				BFL_Settings_ApplyBuilderButtonStyle(self, "hover")
			end
		end)
		button:SetScript("OnLeave", function(self)
			BFL_Settings_ApplyBuilderButtonStyle(self, self:IsEnabled() and (self.bflSelected and "selected" or nil) or "disabled")
		end)
		button:SetScript("OnEnable", function(self)
			BFL_Settings_ApplyBuilderButtonStyle(self, self.bflSelected and "selected" or nil)
		end)
		button:SetScript("OnDisable", function(self)
			BFL_Settings_ApplyBuilderButtonStyle(self, "disabled")
		end)
	end
	return button
end

local function BFL_Settings_GetEditorIndent(depth)
	return BFL_FILTER_SORT_EDITOR_SIDE_PADDING + math.min(depth or 0, BFL_FILTER_SORT_EDITOR_MAX_DEPTH) * 12
end

local function BFL_Settings_CreateEditorRow(parent, height, leftOffset, rightOffset)
	local template = not parent.BFL_ModernReviewBuilder and not parent.BFL_FlatBuilder and BackdropTemplateMixin and "BackdropTemplate" or nil
	local row = CreateFrame("Frame", nil, parent, template)
	row:SetHeight(height or 30)
	row:SetPoint("LEFT", leftOffset or BFL_FILTER_SORT_EDITOR_SIDE_PADDING, 0)
	row:SetPoint("RIGHT", -(rightOffset or BFL_FILTER_SORT_EDITOR_SIDE_PADDING), 0)
	if row.SetBackdrop and not parent.BFL_FlatBuilder then
		BFL.SetOwnedBackdrop(row, {
			bgFile = "Interface\\Buttons\\WHITE8x8",
			edgeFile = "Interface\\Buttons\\WHITE8x8",
			edgeSize = 1,
			insets = { left = 1, right = 1, top = 1, bottom = 1 },
		})
		row:SetBackdropColor(0.02, 0.02, 0.02, 0.28)
		row:SetBackdropBorderColor(0.55, 0.55, 0.55, 0.16)
	end
	return row
end

local function BFL_Settings_CreateEditorFormRow(parent, labelText, height)
	local row = BFL_Settings_CreateEditorRow(parent, height or 42)
	local label = row:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlightSmall")
	label:SetPoint("LEFT", 10, 0)
	label:SetWidth(BFL_FILTER_SORT_EDITOR_FORM_LABEL_WIDTH)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false)
	label:SetText(labelText or "")
	return row, label
end

local function BFL_Settings_ValueToText(value)
	if type(value) == "table" then
		local parts = {}
		for _, item in ipairs(value) do
			table.insert(parts, tostring(item))
		end
		return table.concat(parts, ",")
	elseif value == true then
		return "true"
	elseif value == false then
		return "false"
	end
	return tostring(value or "")
end

local function BFL_Settings_ParseFilterValue(fieldDef, op, text)
	text = text or ""
	if op == "empty" or op == "notempty" then
		return nil
	end
	if op == "between" then
		local left, right = strsplit(",", text)
		return { tonumber(left) or 0, tonumber(right) or tonumber(left) or 0 }
	end
	if op == "in" or op == "notin" then
		local values = {}
		for value in string.gmatch(text, "([^,]+)") do
			value = strtrim(value)
			if value ~= "" then
				table.insert(values, value)
			end
		end
		return values
	end
	if fieldDef and fieldDef.type == "boolean" then
		local lower = text:lower()
		return lower == "true" or lower == "1" or lower == "yes" or lower == "on"
	elseif fieldDef and fieldDef.type == "number" then
		return tonumber(text) or 0
	end
	return text
end

local bflFilterSortDropdownCounter = 0

local function BFL_Settings_GetOptionLabel(entries, value)
	if not entries then
		return tostring(value or "")
	end
	for i, optionValue in ipairs(entries.values or {}) do
		if optionValue == value then
			return entries.labels and entries.labels[i] or tostring(value or "")
		end
	end
	return entries.labels and entries.labels[1] or tostring(value or "")
end

local function BFL_Settings_CreateInlineDropdown(parent, entries, selectedValue, onSelectionCallback, width)
	width = width or 120
	entries = entries or { labels = {}, values = {} }
	local labels = entries.labels or {}
	local values = entries.values or {}
	local dropdown

	local function UpdateText(value)
		local text = BFL_Settings_GetOptionLabel(entries, value)
		BFL.SetDropdownText(dropdown, text)
	end

	dropdown = Components and Components.CreateModernDropdown
		and Components:CreateModernDropdown(parent, width, "BetterFriendlistFontHighlightSmall")
		or nil
	if not dropdown then
		bflFilterSortDropdownCounter = bflFilterSortDropdownCounter + 1
		local dropdownName = "BFLFilterSortDropdown" .. tostring(bflFilterSortDropdownCounter)
		if BFL.CreateDropdown then
			dropdown = BFL.CreateDropdown(parent, dropdownName, math.max(40, width - 30), { forceLegacy = true })
		else
			dropdown = CreateFrame("Frame", dropdownName, parent, "UIDropDownMenuTemplate")
		end
		dropdown:SetSize(width + 24, 24)

		BFL.InitializeDropdown(dropdown, {
			labels = labels,
			values = values,
			getSelectionText = function(value)
				return BFL_Settings_GetOptionLabel(entries, value)
			end,
		}, function(value)
			return selectedValue == value
		end, function(value)
			selectedValue = value
			if onSelectionCallback then
				onSelectionCallback(value)
			end
			UpdateText(value)
		end)
		BFL.SetDropdownWidth(dropdown, math.max(40, width - 30))
		BFL.JustifyDropdownText(dropdown, "LEFT")
	else
		BFL.InitializeDropdown(dropdown, {
			labels = labels,
			values = values,
			getSelectionText = function(value)
				return BFL_Settings_GetOptionLabel(entries, value)
			end,
		}, function(value)
			return selectedValue == value
		end, function(value)
			selectedValue = value
			if onSelectionCallback then
				onSelectionCallback(value)
			end
			UpdateText(value)
		end, 300)
	end

	if IsLegacyReviewActive() then
		dropdown.BFL_ComparisonChoices = entries
		dropdown.BFL_ComparisonIsSelected = function(value) return value == selectedValue end
	end
	UpdateText(selectedValue)
	return dropdown
end

local function BFL_Settings_CreateOptions(labels, values)
	return { labels = labels, values = values }
end

local function BFL_Settings_GetOperatorLabel(operator)
	local key = "FILTER_BUILDER_OP_" .. tostring(operator or ""):upper()
	return L[key] or tostring(operator or "")
end

local function BFL_Settings_BuildOperatorOptions(operators)
	local labels = {}
	local values = {}
	for _, operator in ipairs(operators or {}) do
		table.insert(labels, BFL_Settings_GetOperatorLabel(operator))
		table.insert(values, operator)
	end
	return BFL_Settings_CreateOptions(labels, values)
end

local function BFL_Settings_BuildCatalogOptions(catalog, getLabel)
	local labels = {}
	local values = {}
	for _, field in ipairs(catalog or {}) do
		table.insert(labels, getLabel(field))
		table.insert(values, field.id)
	end
	return BFL_Settings_CreateOptions(labels, values)
end

local function BFL_Settings_BuildValueOptions(fieldDef)
	if not fieldDef then
		return nil
	end
	if fieldDef.type == "boolean" then
		return BFL_Settings_CreateOptions({
			L.FILTER_BUILDER_VALUE_TRUE or "True",
			L.FILTER_BUILDER_VALUE_FALSE or "False",
		}, { true, false })
	elseif fieldDef.values then
		local labels = {}
		local values = {}
		for _, value in ipairs(fieldDef.values) do
			table.insert(labels, tostring(value))
			table.insert(values, value)
		end
		return BFL_Settings_CreateOptions(labels, values)
	end
	return nil
end

local function BFL_Settings_GetDefaultValueForField(fieldDef)
	if fieldDef and fieldDef.type == "boolean" then
		return true
	elseif fieldDef and fieldDef.values and fieldDef.values[1] ~= nil then
		return fieldDef.values[1]
	end
	return ""
end

local function BFL_Settings_GetSorterFieldDefaultDirection(fieldDef)
	return (fieldDef and fieldDef.defaultDirection) or "asc"
end

function Settings:EnsureFilterSortEditorPanel(reviewTab)
	local customHost = self.filterSortCustomHost
	local anchorFrame = customHost and customHost.anchor
	if not settingsFrame and not anchorFrame then
		settingsFrame = BetterFriendlistSettingsFrame
	end
	anchorFrame = anchorFrame or settingsFrame
	if not anchorFrame then
		return nil
	end

	if reviewTab or (customHost and customHost.inlineEditor) then
		local parentFrame = reviewTab or customHost.editorParent or customHost.tab or anchorFrame
		local frame = self.filterSortInlineEditorFrame
		if not frame then
			frame = CreateFrame("Frame", nil, parentFrame, "BackdropTemplate")
			frame:SetHeight(220)
			frame.components = {}
			frame.title = frame:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlight")
			frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -12)
			frame.title:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
			frame.title:SetHeight(20)
			frame.title:SetJustifyH("LEFT")

			frame.Content = CreateFrame("Frame", nil, frame)
			frame.Content:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -42)
			frame.Content:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -42)
			frame.Content:SetHeight(1)

			self.filterSortInlineEditorFrame = frame
		end

		frame.BFL_SettingsCenterBuilderSkin = customHost and customHost.settingsCenter == true or nil
		frame.BFL_ModernReviewBuilder = reviewTab and reviewTab.BFL_ModernReviewBuilder
		frame.BFL_FlatBuilder = reviewTab ~= nil
		frame.Content.BFL_ModernReviewBuilder = frame.BFL_ModernReviewBuilder
		frame.Content.BFL_FlatBuilder = frame.BFL_FlatBuilder
		frame:SetParent(parentFrame)
		local layoutParent = reviewTab or anchorFrame
		frame:SetFrameStrata(BFL.GetSafeFrameStrata(layoutParent))
		frame:SetFrameLevel(((layoutParent.GetFrameLevel and layoutParent:GetFrameLevel()) or 1) + 4)
		frame:ClearAllPoints()
		frame:SetPoint("LEFT", parentFrame, "LEFT", 14, 0)
		frame:SetPoint("RIGHT", parentFrame, "RIGHT", -14, 0)
		frame:SetHeight(frame:GetHeight() > 0 and frame:GetHeight() or 220)
		if frame.Content then
			frame.Content:SetWidth(math.max(320, (parentFrame:GetWidth() or BFL_FILTER_SORT_EDITOR_CONTENT_WIDTH) - 28))
		end
		if frame.BFL_FlatBuilder then
			frame:ClearBackdrop()
			if not frame.BFL_ReviewDivider then
				local rule = BFL:GetModule("LegacySettingsStyle"):CreateRule(frame)
				rule:SetPoint("TOPLEFT")
				rule:SetPoint("TOPRIGHT")
				frame.BFL_ReviewDivider = rule
			end
			frame.BFL_ReviewDivider:Show()
		else
			if frame.BFL_ReviewDivider then frame.BFL_ReviewDivider:Hide() end
			BFL_Settings_ApplyBuilderPanelStyle(frame, { 0.010, 0.010, 0.009, 0.58 }, { 0.50, 0.36, 0.10, 0.62 })
		end
		return frame
	end

	local frame = self.filterSortEditorFrame
	if not frame then
		frame = CreateFrame("Frame", "BetterFriendlistFilterSortEditorFrame", anchorFrame, "ButtonFrameTemplate")
		frame:SetWidth(BFL_FILTER_SORT_EDITOR_WIDTH)
		frame:SetClampedToScreen(true)
		frame:EnableMouse(true)
		frame.components = {}

		if frame.portrait then
			frame.portrait:Hide()
		end
		if frame.PortraitContainer then
			frame.PortraitContainer:Hide()
		end
		if ButtonFrameTemplate_HidePortrait then
			ButtonFrameTemplate_HidePortrait(frame)
		end
		if ButtonFrameTemplate_HideAttic then
			ButtonFrameTemplate_HideAttic(frame)
		end

		if frame.CloseButton then
			frame.CloseButton:SetScript("OnClick", function()
				frame:Hide()
			end)
		end

		if frame.TitleContainer and frame.TitleContainer.TitleText then
			frame.title = frame.TitleContainer.TitleText
			frame.title:SetFontObject("BetterFriendlistFontNormal")
		elseif frame.TitleText then
			frame.title = frame.TitleText
			frame.title:SetFontObject("BetterFriendlistFontNormal")
		else
			frame.title = frame:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlight")
			frame.title:SetPoint("TOP", 0, -5)
		end

		frame.ScrollFrame = self:CreateSettingsScrollFrame(frame)
		frame.ScrollFrame:SetPoint("TOPLEFT", 12, -45)
		frame.ScrollFrame:SetPoint("BOTTOMRIGHT", -30, 8)

		frame.Content = CreateFrame("Frame", nil, frame.ScrollFrame)
		frame.Content:SetSize(BFL_FILTER_SORT_EDITOR_CONTENT_WIDTH, 500)
		frame.ScrollFrame:SetScrollChild(frame.Content)

		frame:SetScript("OnHide", function()
			if frame.ScrollFrame then
				SafeResetVerticalScroll(frame.ScrollFrame)
			end
		end)

		self.filterSortEditorFrame = frame
	end

	frame.BFL_SettingsCenterBuilderSkin = nil
	frame:SetParent(anchorFrame)
	frame:SetFrameStrata(BFL.GetSafeFrameStrata(anchorFrame))
	frame:SetFrameLevel((anchorFrame:GetFrameLevel() or 1) + 10)
	frame:ClearAllPoints()
	if customHost then
		frame:SetPoint("TOPRIGHT", anchorFrame, "TOPRIGHT", -38, -104)
		frame:SetPoint("BOTTOMRIGHT", anchorFrame, "BOTTOMRIGHT", -38, 36)
	else
		frame:SetPoint("TOPLEFT", settingsFrame, "TOPRIGHT", 5, 0)
		frame:SetPoint("BOTTOMLEFT", settingsFrame, "BOTTOMRIGHT", 5, 0)
	end
	frame:SetWidth(BFL_FILTER_SORT_EDITOR_WIDTH)
	if frame.Content then
		frame.Content:SetWidth(BFL_FILTER_SORT_EDITOR_CONTENT_WIDTH)
	end

	return frame
end

function Settings:HideFilterSortEditorPanel()
	if self.filterSortEditorFrame then
		self.filterSortEditorFrame:Hide()
	end
	if self.filterSortInlineEditorFrame then
		self.filterSortInlineEditorFrame:Hide()
	end
end

function Settings:ClearFilterSortEditorPanel(frame)
	if not frame then
		return
	end
	for _, component in ipairs(frame.components or {}) do
		if component.Hide then
			component:Hide()
		end
	end
	frame.components = {}
	if frame.ScrollFrame then
		SafeResetVerticalScroll(frame.ScrollFrame)
	end
end

function Settings:UpdateFilterSortEditorHeight(frames, frame)
	if not frame or not frame.Content then
		return
	end
	if frame == self.filterSortInlineEditorFrame then
		local height = BFL_Settings_GetStackHeight(frames, -5)
		height = math.max(frame.BFL_FlatBuilder and 32 or 96, height)
		frame.Content:SetHeight(height)
		frame:SetHeight(height + 54)
		self.filterSortInlineEditorHeight = height + 54
		return
	end

	local height = 80
	for _, child in ipairs(frames or {}) do
		height = height + (child:GetHeight() or 28) + 10
	end
	frame.Content:SetHeight(math.max(500, height))
end

function Settings:ShowFilterSortCreateDialog(kind, templateId)
	kind = kind == "sorter" and "sorter" or "filter"
	local tab = self:GetFilterSortTabHost()
	if not tab then
		return
	end

	tab.bflBuilderKind = kind
	self.filterSortBuilderKind = kind
	tab.bflFilterSortCreate = {
		kind = kind,
		templateId = templateId or "__blank",
	}
	self:RefreshFilterSortTab()
	self:RequestFilterSortLayout()
end

function Settings:IsFilterSortPreviewActive(kind, id)
	local state = self.filterSortPreview
	return state and state.active and state.kind == kind and state.id == id
end

function Settings:ApplyFilterSortPreview(kind, id)
	local Registry = BFL:GetModule("FilterSortRegistry")
	local FriendsList = BFL:GetModule("FriendsList")
	if not Registry or not FriendsList then
		return
	end

	local state = self.filterSortPreview
	if not state or not state.active then
		state = {
			active = true,
			previousFilter = FriendsList.filterMode or Registry.FALLBACK_FILTER,
			previousPrimary = FriendsList.sortMode or Registry.FALLBACK_PRIMARY_SORT,
			previousSecondary = FriendsList.secondarySort or Registry.FALLBACK_SECONDARY_SORT,
		}
		self.filterSortPreview = state
	end

	local filterMode = FriendsList.filterMode or state.previousFilter or Registry.FALLBACK_FILTER
	local primarySort = FriendsList.sortMode or state.previousPrimary or Registry.FALLBACK_PRIMARY_SORT
	local secondarySort = FriendsList.secondarySort or state.previousSecondary or Registry.FALLBACK_SECONDARY_SORT

	if kind == "filter" then
		filterMode = Registry:NormalizeQuickFilterId(id)
	else
		primarySort = Registry:NormalizePrimarySorterId(id)
		secondarySort = Registry:NormalizeSecondarySorterId(secondarySort, primarySort)
	end

	state.kind = kind
	state.id = id
	FriendsList.filterMode = filterMode
	FriendsList.sortMode = primarySort
	FriendsList.secondarySort = secondarySort
	BFL:ForceRefreshFriendsList()
	self:RefreshFilterSortTab()
	self:RequestFilterSortLayout()
end

function Settings:ClearFilterSortPreview(skipRefresh)
	local state = self.filterSortPreview
	if not state or not state.active then
		return
	end

	local FriendsList = BFL:GetModule("FriendsList")
	if FriendsList then
		FriendsList.filterMode = state.previousFilter or "all"
		FriendsList.sortMode = state.previousPrimary or "status"
		FriendsList.secondarySort = state.previousSecondary or "name"
		BFL:ForceRefreshFriendsList()
	end
	self.filterSortPreview = nil
	if not skipRefresh then
		self:RefreshFilterSortTab()
		self:RequestFilterSortLayout()
	end
end

function Settings:RefreshFilterSortTab()
	if not Components then
		return
	end

	local tab = self:GetFilterSortTabHost()

	local Registry = BFL:GetModule("FilterSortRegistry")
	if not tab or not Registry then
		return
	end
	Registry:NormalizeDB()

	HideComponentList(tab)
	tab.bflBuilderKind = tab.bflBuilderKind or self.filterSortBuilderKind or "filter"

	local selectedKind = tab.bflBuilderKind
	self.filterSortBuilderKind = selectedKind
	local selectedId = selectedKind == "filter" and tab.bflSelectedFilterId or tab.bflSelectedSorterId
	local allEntries = selectedKind == "filter" and Registry:GetQuickFilters(true) or Registry:GetSorters(true)
	if not selectedId and allEntries[1] then
		selectedId = allEntries[1].id
		if selectedKind == "filter" then
			tab.bflSelectedFilterId = selectedId
		else
			tab.bflSelectedSorterId = selectedId
		end
	end

	local DB = GetDB()
	local db = DB and DB:Get() or BetterFriendlistDB or {}
	local allFrames = {}
	local isSettingsCenterInline = self.filterSortCustomHost
		and self.filterSortCustomHost.inlineEditor
		and self.filterSortCustomHost.settingsCenter
	local filterSortViewMode = self.filterSortCustomHost and self.filterSortCustomHost.viewMode or "legacy"
	local isSettingsCenterOverview = isSettingsCenterInline and filterSortViewMode == "overview"
	local isSettingsCenterEditor = isSettingsCenterInline and filterSortViewMode == "editor"
	local review = IsLegacyReviewActive() and not self.filterSortCustomHost and BFL:GetModule("LegacySettingsReview")
	local inlineReview = review and review.route == "filters"
	local menuOrder, menuPositionControl
	if inlineReview then menuOrder, menuPositionControl = LegacyOrderOptions(allEntries, "id") end
	local friendsUI = inlineReview and BFL.IsMainline and BFL:GetModule("FriendsUI")
	local modernReview = friendsUI and friendsUI:IsModernActive()
	tab.BFL_ModernReviewBuilder = modernReview
	local filterFields = Registry:GetFilterFieldCatalog()
	local sortFields = Registry:GetSortFieldCatalog()
	local fieldById = {}
	local sortFieldById = {}
	for _, field in ipairs(filterFields) do
		fieldById[field.id] = field
	end
	for _, field in ipairs(sortFields) do
		sortFieldById[field.id] = field
	end
	local listParent = tab
	local listFrames = allFrames
	if self.filterSortCustomHost then
		self.filterSortCustomHost.editorParent = nil
	end
	if inlineReview and self.filterSortEditorFrame then
		self.filterSortEditorFrame:Hide()
	end
	local editorPanel = not isSettingsCenterOverview and self:EnsureFilterSortEditorPanel(inlineReview and tab) or nil
	local editorContent = editorPanel and editorPanel.Content
	local editorFrames = {}
	if isSettingsCenterOverview then
		self:HideFilterSortEditorPanel()
	end
	if editorPanel then
		self:ClearFilterSortEditorPanel(editorPanel)
		editorPanel:Show()
	end

	local function Refresh()
		self:RefreshFilterSortTab()
		self:RequestFilterSortLayout()
	end

	local function OpenEntryEditor(kind, entryID, templateID)
		local host = self.filterSortCustomHost
		if host and host.openEditorPage then
			host.openEditorPage(kind, entryID, templateID)
			return true
		end
		return false
	end

	local function OpenManagerPage(kind)
		local host = self.filterSortCustomHost
		if host and host.openManagerPage then
			host.openManagerPage(kind)
			return true
		end
		return false
	end

	local function SelectEntry(kind, id)
		if isSettingsCenterOverview and OpenEntryEditor(kind, id) then
			return
		end
		tab.bflBuilderKind = kind
		self.filterSortBuilderKind = kind
		tab.bflFilterSortCreate = nil
		if kind == "filter" then
			tab.bflSelectedFilterId = id
		else
			tab.bflSelectedSorterId = id
		end
		Refresh()
		if inlineReview then
			for _, row in ipairs(review.controlRows) do
				if row.BFL_SettingIdentity == kind .. "/" .. id then review:ShowSettingHelp(row, 2); break end
			end
		end
	end

	local function GetFieldLabel(field)
		return (field and (L[field.labelKey] or field.id)) or "?"
	end

	local filterFieldOptions = BFL_Settings_BuildCatalogOptions(filterFields, GetFieldLabel)
	local sortFieldOptions = BFL_Settings_BuildCatalogOptions(sortFields, GetFieldLabel)
	local groupOperatorOptions = BFL_Settings_CreateOptions({ "AND", "OR" }, { "AND", "OR" })
	local directionOptions = BFL_Settings_CreateOptions({
		L.FILTER_BUILDER_DIRECTION_ASC or "ASC",
		L.FILTER_BUILDER_DIRECTION_DESC or "DESC",
	}, { "asc", "desc" })
	local emptyOptions = BFL_Settings_CreateOptions({
		L.FILTER_BUILDER_EMPTY_FIRST or "Empty first",
		L.FILTER_BUILDER_EMPTY_LAST or "Empty last",
	}, { "first", "last" })

	local function GetEntry(kind, id)
		if kind == "filter" then
			return Registry:ResolveQuickFilter(id, false)
		end
		return Registry:ResolveSorter(id, false, Registry.FALLBACK_PRIMARY_SORT)
	end

	local entryListItems = {}
	local draggingEntryRow = nil

	local function GuideSlot(row, rect, label, identity, help, comparison)
		if not inlineReview then return end
		local slot = (row.BFL_SettingSlotCount or 0) + 1
		row.BFL_SettingSlotCount = slot
		row.BFL_SettingsExactSlots = true
		row.BFL_SearchLabels = row.BFL_SearchLabels or {}
		row.BFL_SettingSlotRects = row.BFL_SettingSlotRects or {}
		row.BFL_SettingDescriptions = row.BFL_SettingDescriptions or {}
		row.BFL_SettingIdentities = row.BFL_SettingIdentities or {}
		row.BFL_Comparison = row.BFL_Comparison or {}
		row.BFL_SearchLabels[slot] = label
		row.BFL_SettingSlotRects[slot] = rect
		row.BFL_SettingDescriptions[slot] = help and L[help]
		row.BFL_SettingIdentities[slot] = identity
		row.BFL_Comparison[slot] = comparison
		return comparison
	end

	local function SetEntryRowBackground(row, isHover)
		if not row then
			return
		end
		if isSettingsCenterInline and BFL_Settings_ApplyBuilderRowStyle(row, isHover and "hover" or (row.entryId == selectedId and "selected" or nil)) then
			return
		end
		if not row.bg then
			return
		end
		if inlineReview then
			local selected = row.entryId == selectedId
			local r, g, b = GetAccentColor(1, 0.82, 0)
			row.bg:SetColorTexture(r, g, b, isHover and 0.10 or (selected and 0.07 or 0))
		elseif isHover then
			row.bg:SetColorTexture(0.3, 0.3, 0.3, 0.7)
		elseif row.entryId == selectedId then
			row.bg:SetColorTexture(0.22, 0.18, 0.08, 0.75)
		else
			row.bg:SetColorTexture(0.1, 0.1, 0.1, 0.5)
		end
	end

	local function MoveEntryToIndex(fromIndex, targetIndex)
		if not fromIndex or not targetIndex or fromIndex == targetIndex then
			return false
		end
		local movedEntry = table.remove(allEntries, fromIndex)
		if not movedEntry then
			return false
		end
		table.insert(allEntries, targetIndex, movedEntry)
		local orderedIds = {}
		for _, entry in ipairs(allEntries) do
			table.insert(orderedIds, entry.id)
		end
		if selectedKind == "filter" then
			DB:Set("quickFilterOrder", orderedIds)
		else
			DB:Set("sorterOrder", orderedIds)
		end
		return true
	end

	local function AddModeRow()
		local row = CreateFrame("Frame", nil, listParent, isSettingsCenterInline and "BackdropTemplate" or nil)
		row:SetHeight(isSettingsCenterInline and 44 or (inlineReview and 39 or 28))
		row:SetPoint("LEFT", isSettingsCenterInline and 14 or 20, 0)
		row:SetPoint("RIGHT", isSettingsCenterInline and -14 or -20, 0)
		if isSettingsCenterInline then
			BFL_Settings_ApplyBuilderPanelStyle(row, { 0.014, 0.012, 0.010, 0.58 }, { 0.32, 0.24, 0.08, 0.52 })
		end

		local function CreateModeButton(text, width, active, onClick)
			if not inlineReview then
				return BFL_Settings_CreateSmallButton(row, text, width, onClick)
			end
			local button = CreateFrame("Button", nil, row, "PanelTopTabButtonTemplate")
			button:SetText(text)
			PanelTemplates_TabResize(button, 24, nil, width)
			button:SetHeight(28)
			button:SetScript("OnClick", onClick)
			if active then
				PanelTemplates_SelectTab(button)
			else
				PanelTemplates_DeselectTab(button)
			end
			button.Text:SetPoint("CENTER", button, "CENTER", 0, button.isTopTab and -5 or 0)
			return button
		end
		local filterButton = CreateModeButton(L.FILTER_BUILDER_FILTERS or "QuickFilters", 110, selectedKind == "filter", function()
			tab.bflBuilderKind = "filter"
			self.filterSortBuilderKind = "filter"
			tab.bflFilterSortCreate = nil
			Refresh()
		end)
		if inlineReview then
			filterButton:SetPoint("BOTTOMLEFT", 4, -5)
		else
			filterButton:SetPoint("LEFT", isSettingsCenterInline and 12 or 0, 0)
		end
		if isSettingsCenterInline then
			filterButton.bflSelected = selectedKind == "filter"
			BFL_Settings_ApplyBuilderButtonStyle(filterButton, filterButton.bflSelected and "selected" or nil)
		elseif not inlineReview then
			filterButton:SetEnabled(selectedKind ~= "filter")
		end

		local sorterButton = CreateModeButton(L.FILTER_BUILDER_SORTERS or "Sorters", 90, selectedKind == "sorter", function()
			tab.bflBuilderKind = "sorter"
			self.filterSortBuilderKind = "sorter"
			tab.bflFilterSortCreate = nil
			Refresh()
		end)
		sorterButton:SetPoint("BOTTOMLEFT", filterButton, "BOTTOMRIGHT", inlineReview and 3 or 8, 0)
		if inlineReview then
			local tabWidth = math.max(filterButton:GetWidth(), sorterButton:GetWidth())
			PanelTemplates_TabResize(filterButton, 24, tabWidth)
			PanelTemplates_TabResize(sorterButton, 24, tabWidth)
			BFL:GetModule("LegacySettingsStyle"):SkinActions({ filterButton, sorterButton })
		end
		if isSettingsCenterInline then
			sorterButton.bflSelected = selectedKind == "sorter"
			BFL_Settings_ApplyBuilderButtonStyle(sorterButton, sorterButton.bflSelected and "selected" or nil)
		elseif not inlineReview then
			sorterButton:SetEnabled(selectedKind ~= "sorter")
		end

		local createButton = BFL_Settings_CreateSmallButton(
			row,
			selectedKind == "filter" and (L.FILTER_BUILDER_ADD_FILTER or "New Filter")
				or (L.FILTER_BUILDER_ADD_SORTER or "New Sorter"),
			120,
			function()
				if not OpenEntryEditor(selectedKind) then
					self:ShowFilterSortCreateDialog(selectedKind)
				end
			end
		)
		if inlineReview then
			createButton:SetPoint("BOTTOMRIGHT", 0, 1)
			GuideSlot(row, filterButton, filterButton:GetText(), "show-filters", "SETTINGS_GUIDE_FILTER_MODES")
			GuideSlot(row, sorterButton, sorterButton:GetText(), "show-sorters", "SETTINGS_GUIDE_FILTER_MODES")
			GuideSlot(row, createButton, createButton:GetText(), "new-" .. selectedKind, "SETTINGS_COMPARE_EDITOR_NEW")
		else
			createButton:SetPoint("RIGHT", isSettingsCenterInline and -12 or 0, 0)
		end
		table.insert(listFrames, row)
	end

	local function AddEntryRow(entry, orderIndex)
		local row = CreateFrame("Button", nil, listParent, isSettingsCenterInline and "BackdropTemplate" or nil)
		row.BFL_DarkNoButtonChrome = inlineReview or nil
		row.entryId = entry.id
		row.orderIndex = orderIndex
		row:SetHeight(isSettingsCenterInline and 38 or 34)
		row:SetPoint("LEFT", isSettingsCenterInline and 14 or 20, 0)
		row:SetPoint("RIGHT", isSettingsCenterInline and -14 or -20, 0)
		row:EnableMouse(true)
		row:RegisterForClicks("LeftButtonUp")
		row:RegisterForDrag("LeftButton")
		row:SetScript("OnClick", function(selfRow)
			if selfRow.bflHandledMouseUp and GetTime() - selfRow.bflHandledMouseUp < 0.15 then
				return
			end
			if selfRow.bflLastDragStop and GetTime() - selfRow.bflLastDragStop < 0.15 then
				return
			end
			SelectEntry(selectedKind, entry.id)
		end)
		row:SetScript("OnMouseUp", function(selfRow, button)
			if button ~= "LeftButton" or not BFL:IsRegionMouseOver(selfRow) then
				return
			end
			if selfRow.bflLastDragStop and GetTime() - selfRow.bflLastDragStop < 0.15 then
				return
			end
			selfRow.bflHandledMouseUp = GetTime()
			SelectEntry(selectedKind, entry.id)
		end)

		if not isSettingsCenterInline then
			row.bg = row:CreateTexture(nil, "BACKGROUND")
			row.bg:SetAllPoints()
		end
		SetEntryRowBackground(row, false)

		row.dragHandle = row:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
		row.dragHandle:SetPoint("LEFT", isSettingsCenterInline and 10 or 5, 0)
		row.dragHandle:SetText(":::")
		row.dragHandle:SetTextColor(isSettingsCenterInline and 1 or 0.5, isSettingsCenterInline and 0.82 or 0.5, isSettingsCenterInline and 0 or 0.5, isSettingsCenterInline and 0.72 or 1)

		row.orderText = row:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
		row.orderText:SetPoint("LEFT", row.dragHandle, "RIGHT", 5, 0)
		row.orderText:SetWidth(24)
		row.orderText:SetJustifyH("RIGHT")
		row.orderText:SetText(orderIndex)
		row.orderText:SetTextColor(0.7, 0.7, 0.7)

		local check = CreateFrame("CheckButton", nil, row, BFL.IsClassic and "InterfaceOptionsCheckButtonTemplate" or "SettingsCheckboxTemplate")
		check:SetSize(24, 24)
		check:SetPoint("LEFT", row.orderText, "RIGHT", 8, 0)
		check:SetChecked(entry.visible ~= false)
		check:SetScript("OnClick", function(self)
			if selectedKind == "filter" then
				Registry:SetQuickFilterVisibility(entry.id, self:GetChecked())
			else
				Registry:SetSorterVisibility(entry.id, self:GetChecked())
			end
			Refresh()
		end)

		local iconButton = CreateFrame("Button", nil, row)
		iconButton.BFL_DarkNoButtonChrome = inlineReview or nil
		iconButton:SetSize(24, 24)
		iconButton:SetPoint("LEFT", check, "RIGHT", 4, 0)
		-- Registry icons can be native atlases, file IDs or user texture paths.
		-- Share menu markup so branding, fallbacks and theme tints stay identical.
		iconButton.icon = iconButton:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontNormal")
		iconButton.icon:SetPoint("CENTER")
		iconButton.icon:SetText(Registry:FormatIcon(entry.icon, 24))
		iconButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
		iconButton:SetScript("OnClick", function()
			SelectEntry(selectedKind, entry.id)
		end)

		local name = row:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlightSmall")
		name:SetPoint("LEFT", iconButton, "RIGHT", 8, 0)
		name:SetPoint("RIGHT", row, "RIGHT", -130, 0)
		name:SetJustifyH("LEFT")
		name:SetWordWrap(false)
		local displayName = entry.name
		if not entry.isCustom then
			displayName = displayName .. " |cff888888(Built-in)|r"
		end
		name:SetText((selectedId == entry.id and "|cffffffff" or "") .. displayName)

		local copy = BFL_Settings_CreateSmallButton(row, L.FILTER_BUILDER_DUPLICATE or "Copy", 48, function()
			if not OpenEntryEditor(selectedKind, nil, entry.id) then
				self:ShowFilterSortCreateDialog(selectedKind, entry.id)
			end
		end)
		copy:SetPoint("RIGHT", row, "RIGHT", -66, 0)

		local delete = BFL_Settings_CreateSmallButton(row, entry.isCustom and (L.FILTER_BUILDER_DELETE or "Delete") or (L.FILTER_BUILDER_RESET or "Reset"), 58, function()
			if entry.isCustom then
				if selectedKind == "filter" then
					Registry:DeleteCustomQuickFilter(entry.id)
					tab.bflSelectedFilterId = nil
				else
					Registry:DeleteCustomSorter(entry.id)
					tab.bflSelectedSorterId = nil
				end
			else
				if selectedKind == "filter" then
					Registry:SetQuickFilterVisibility(entry.id, true)
				else
					Registry:SetSorterVisibility(entry.id, true)
				end
			end
			Refresh()
		end)
		delete:SetWidth(math.max(58, (delete:GetFontString() or delete.Text):GetStringWidth() + 16))
		copy:SetWidth(math.max(48, (copy:GetFontString() or copy.Text):GetStringWidth() + 16))
		delete:SetPoint("RIGHT", row, "RIGHT", -8, 0)
		copy:ClearAllPoints()
		copy:SetPoint("RIGHT", delete, "LEFT", -4, 0)
		name:SetPoint("RIGHT", copy, "LEFT", -8, 0)
		if inlineReview then
			local identity = selectedKind .. "/" .. entry.id
			row.BFL_SettingIdentity = identity
			row.BFL_SearchLabels = { entry.name, entry.name, copy:GetText(), delete:GetText() }
			row.BFL_SettingSlotCount = 4
			row.BFL_SettingSlotRects = { check, name, copy, delete }
			row.BFL_SettingsExactSlots = true
			row.BFL_SettingDescriptions = { false, entry.description, L.SETTINGS_COMPARE_FILTER_COPY,
				entry.isCustom and L.SETTINGS_COMPARE_FILTER_REMOVE or L.SETTINGS_COMPARE_FILTER_RESET }
			local helpOnly = entry.isCustom and selectedKind == "filter"
			row.BFL_Comparison = {
				{ "visible", binary = true, filterEditor = selectedKind, entryID = entry.id,
					identity = identity .. "/visibility", help = "SETTINGS_COMPARE_RULE_VISIBILITY", entry = entry,
					helpOnly = helpOnly },
				{ "menuOrder", order = menuOrder, orderFrom = orderIndex, control = menuPositionControl, menuEntries = allEntries,
					identity = identity .. "/order", help = "SETTINGS_COMPARE_FILTER_ORDER", outcome = "filterOrder",
					purpose = entry.description,
					helpOnly = helpOnly },
			}
			if entry.description then
				row.BFL_Comparison[2] = { "visible", binary = true, filterEditor = selectedKind, entryID = entry.id,
					entry = entry, identity = identity .. "/purpose", help = "FILTER_BUILDER_BUILTIN_LOCKED", purpose = entry.description }
			end
		end
		row:SetScript("OnDragStart", function(selfRow)
			draggingEntryRow = selfRow
			local ghost = BFL:GetDragGhost()
			local accentR, accentG, accentB = GetAccentColor(1, 0.82, 0)
			ghost.text:SetText(entry.name)
			ghost.text:SetTextColor(accentR, accentG, accentB)
			ghost.stripe:SetColorTexture(accentR, accentG, accentB)
			ghost:SetSize(math.max(160, ghost.text:GetStringWidth() + 55), selfRow:GetHeight())
			ghost:Show()

			local function PositionGhost(g)
				local cursorX, cursorY = GetCursorPosition()
				local scale = UIParent:GetEffectiveScale()
				local x = cursorX / scale
				local left, right = selfRow:GetLeft(), selfRow:GetRight()
				if left and right then
					local rowScale = selfRow:GetEffectiveScale() / scale
					local halfWidth = g:GetWidth() / 2
					local minX, maxX = left * rowScale + halfWidth, right * rowScale - halfWidth
					x = math.max(minX, math.min(x, maxX))
				end
				g:ClearAllPoints()
				g:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, cursorY / scale)
			end
			PositionGhost(ghost)
			ghost:SetScript("OnUpdate", PositionGhost)
			selfRow:SetAlpha(0.0)

			selfRow:SetScript("OnUpdate", function(updateSelf)
				for _, otherItem in ipairs(entryListItems) do
					if otherItem ~= updateSelf and otherItem:IsVisible() then
						if isSettingsCenterInline and BFL:IsRegionMouseOver(otherItem) then
							BFL_Settings_ApplyBuilderRowStyle(otherItem, "target")
						else
							SetEntryRowBackground(otherItem, BFL:IsRegionMouseOver(otherItem))
						end
					end
				end
			end)
		end)

		row:SetScript("OnDragStop", function(selfRow)
			local ghost = BFL:GetDragGhost()
			ghost:Hide()
			ghost:SetScript("OnUpdate", nil)
			ghost:ClearAllPoints()
			draggingEntryRow = nil
			selfRow:SetAlpha(1.0)
			selfRow:SetScript("OnUpdate", nil)
			selfRow.bflLastDragStop = GetTime()

			local targetIndex = nil
			for _, otherItem in ipairs(entryListItems) do
				if otherItem ~= selfRow and otherItem:IsVisible() and BFL:IsRegionMouseOver(otherItem) then
					targetIndex = otherItem.orderIndex
				end
				SetEntryRowBackground(otherItem, false)
			end

			if MoveEntryToIndex(selfRow.orderIndex, targetIndex) then
				Refresh()
			else
				SetEntryRowBackground(selfRow, false)
			end
		end)

		row:SetScript("OnEnter", function(selfRow)
			if not draggingEntryRow then
				SetEntryRowBackground(selfRow, true)
			end
		end)
		row:SetScript("OnLeave", function(selfRow)
			if not draggingEntryRow then
				SetEntryRowBackground(selfRow, false)
			end
		end)

		table.insert(entryListItems, row)
		table.insert(listFrames, row)
	end

	local function AddEditorNavigationRow()
		local row = CreateFrame("Frame", nil, tab, "BackdropTemplate")
		row:SetHeight(44)
		row:SetPoint("LEFT", 14, 0)
		row:SetPoint("RIGHT", -14, 0)
		BFL_Settings_ApplyBuilderPanelStyle(row, { 0.014, 0.012, 0.010, 0.58 }, { 0.32, 0.24, 0.08, 0.52 })

		local backButton = BFL_Settings_CreateSmallButton(
			row,
			L.SETTINGS_CENTER_BACK_TO_QUICKFILTER_MANAGER or "Back to QuickFilter & Sorter",
			220,
			function()
				if not OpenManagerPage(selectedKind) then
					Refresh()
				end
			end
		)
		backButton:SetPoint("LEFT", 12, 0)

		local hint = row:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontDisableSmall")
		hint:SetPoint("LEFT", backButton, "RIGHT", 12, 0)
		hint:SetPoint("RIGHT", row, "RIGHT", -12, 0)
		hint:SetJustifyH("LEFT")
		hint:SetWordWrap(false)
		hint:SetText(L.SETTINGS_CENTER_QUICKFILTER_MANAGER_HINT or "Return to the list to choose another entry.")

		table.insert(allFrames, row)
	end

	local function AddNameAndIconEditor(entry)
		local customTable = entry and entry.isCustom and (
			selectedKind == "filter" and db.customQuickFilters and db.customQuickFilters[entry.id]
				or db.customSorters and db.customSorters[entry.id]
		)
		if not customTable then
			local row = BFL_Settings_CreateEditorRow(editorContent, 54)
			local label = row:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlightSmall")
			label:SetPoint("LEFT", 12, 0)
			label:SetPoint("RIGHT", row, "RIGHT", -12, 0)
			label:SetJustifyH("LEFT")
			label:SetWordWrap(true)
			local guidance = L.FILTER_BUILDER_BUILTIN_LOCKED
				or "Built-ins can be shown, hidden, reordered, or duplicated. Duplicate one to edit its rules."
			label:SetText(entry.description and (entry.description .. "\n\n" .. guidance) or guidance)
			label:SetWidth(math.max(160, editorContent:GetWidth() - 2 * BFL_FILTER_SORT_EDITOR_SIDE_PADDING - 24))
			row:SetHeight(math.max(54, label:GetStringHeight() + 16))
			table.insert(editorFrames, row)
			return nil
		end

		local nameRow, nameLabel = BFL_Settings_CreateEditorFormRow(editorContent, L.FILTER_BUILDER_NAME or "Name")
		local nameBox = CreateFrame("EditBox", nil, nameRow, "InputBoxTemplate")
		nameBox:SetHeight(20)
		nameBox:SetAutoFocus(false)
		nameBox:SetFontObject("BetterFriendlistFontHighlight")
		nameBox:SetText(customTable.name or "")
		nameBox:SetPoint("LEFT", nameLabel, "RIGHT", 12, 0)
		nameBox:SetPoint("RIGHT", nameRow, "RIGHT", -12, 0)
		local savedName = customTable.name or ""
		local function SaveName()
			local value = nameBox:GetText()
			if value == savedName then
				return
			end
			savedName = value
			if selectedKind == "filter" then
				Registry:UpdateCustomQuickFilter(entry.id, { name = value })
			else
				Registry:UpdateCustomSorter(entry.id, { name = value })
			end
			Refresh()
		end
		nameBox:SetScript("OnEnterPressed", function(selfBox)
			selfBox:ClearFocus()
		end)
		nameBox:SetScript("OnEditFocusLost", SaveName)
		if inlineReview then
			nameRow.Input = nameBox
			nameRow.BFL_SearchLabels = { L.FILTER_BUILDER_NAME }
			nameRow.BFL_Comparison = { {
				"name", outcome = "filterMenu", entry = entry, identity = entry.id .. "/name",
				helpOnly = selectedKind == "filter",
				help = "SETTINGS_COMPARE_FILTER_NAME", examples = { L.SETTINGS_LEGACY_SAMPLE_ZONE, L.FILTER_BUILDER_FILTERS },
			} }
		end
		table.insert(editorFrames, nameRow)

		local iconRow = BFL_Settings_CreateEditorFormRow(editorContent, L.FILTER_BUILDER_ICON or "Icon")
		local iconButton = BFL_Settings_CreateSmallButton(iconRow, BFL.FormatIcon(customTable.icon, 18) .. " " .. (L.ICON_SELECTOR_TITLE or "Select Icon"), 170, function(selfButton)
			if BFL.ShowIconSelector then
				BFL.ShowIconSelector(selfButton, customTable.icon, function(iconRef)
					if selectedKind == "filter" then
						Registry:UpdateCustomQuickFilter(entry.id, { icon = iconRef })
					else
						Registry:UpdateCustomSorter(entry.id, { icon = iconRef })
					end
					Refresh()
				end)
			end
		end)
		iconButton:SetPoint("RIGHT", iconRow, "RIGHT", -12, 0)
		if inlineReview then
			iconRow.BFL_SearchLabels = { L.FILTER_BUILDER_ICON }
			iconRow.BFL_Comparison = { {
				"icon", outcome = "filterMenu", entry = entry, identity = entry.id .. "/icon", icon = true,
				helpOnly = selectedKind == "filter",
				help = "SETTINGS_COMPARE_FILTER_ICON", read = function() return customTable.icon or entry.icon end,
				examples = { "Interface\\AddOns\\BetterFriendlist\\Icons\\filter-all",
					"Interface\\AddOns\\BetterFriendlist\\Icons\\sliders" },
			} }
		end
		table.insert(editorFrames, iconRow)
		return customTable
	end

	local function AddPreviewRow(entry, matches, total)
		local row = BFL_Settings_CreateEditorRow(editorContent, 58)
		local isActive = self:IsFilterSortPreviewActive(selectedKind, entry.id)

		local label = row:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlightSmall")
		label:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -11)
		label:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -11)
		label:SetJustifyH("LEFT")
		label:SetWordWrap(false)
		if selectedKind == "filter" then
			label:SetText(string.format(L.FILTER_BUILDER_PREVIEW_COUNT or "Preview: %d / %d friends match", matches or 0, total or 0))
		else
			label:SetText(L.FILTER_BUILDER_PREVIEW_SORTER or "Preview selected sorter")
		end

		local previewButton = BFL_Settings_CreateSmallButton(row, L.FILTER_BUILDER_PREVIEW_APPLY or "Preview", 92, function()
			self:ApplyFilterSortPreview(selectedKind, entry.id)
		end)

		if isActive then
			local stopButton = BFL_Settings_CreateSmallButton(row, L.FILTER_BUILDER_PREVIEW_STOP or "Stop Preview", 90, function()
				self:ClearFilterSortPreview()
			end)
			stopButton:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -10, 8)
			previewButton:SetPoint("RIGHT", stopButton, "LEFT", -8, 0)
		else
			previewButton:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -10, 8)
		end

		table.insert(editorFrames, row)
	end

	local function AddEntryActionsRow(entry)
		local row = BFL_Settings_CreateEditorRow(editorContent, 42)
		local duplicateButton = BFL_Settings_CreateSmallButton(row, L.FILTER_BUILDER_DUPLICATE or "Copy", 90, function()
			self:ShowFilterSortCreateDialog(selectedKind, entry.id)
		end)
		duplicateButton:SetPoint("RIGHT", row, "RIGHT", -12, 0)

		local resetOrDeleteButton = BFL_Settings_CreateSmallButton(
			row,
			entry.isCustom and (L.FILTER_BUILDER_DELETE or "Delete") or (L.FILTER_BUILDER_RESET or "Reset"),
			90,
			function()
				if entry.isCustom then
					if selectedKind == "filter" then
						Registry:DeleteCustomQuickFilter(entry.id)
						tab.bflSelectedFilterId = nil
					else
						Registry:DeleteCustomSorter(entry.id)
						tab.bflSelectedSorterId = nil
					end
				elseif selectedKind == "filter" then
					Registry:SetQuickFilterVisibility(entry.id, true)
				else
					Registry:SetSorterVisibility(entry.id, true)
				end
				Refresh()
			end
		)
		resetOrDeleteButton:SetPoint("RIGHT", duplicateButton, "LEFT", -8, 0)
		table.insert(editorFrames, row)
	end

	local function AddCreateEditor(kind, templateId)
		kind = kind == "sorter" and "sorter" or "filter"
		local entries = kind == "filter" and Registry:GetQuickFilters(true) or Registry:GetSorters(true)
		local selectedTemplate = templateId or "__blank"
		local templateEntry = selectedTemplate ~= "__blank"
			and (kind == "filter" and Registry:ResolveQuickFilter(selectedTemplate, false)
				or Registry:ResolveSorter(selectedTemplate, false, Registry.FALLBACK_PRIMARY_SORT))
			or nil
		local iconRef = templateEntry and templateEntry.icon
			or (kind == "filter" and "Interface\\AddOns\\BetterFriendlist\\Icons\\filter-all"
				or "Interface\\AddOns\\BetterFriendlist\\Icons\\sliders")
		local defaultName = kind == "filter" and (L.FILTER_BUILDER_NEW_FILTER or "Custom Filter")
			or (L.FILTER_BUILDER_NEW_SORTER or "Custom Sorter")
		local fallbackName = defaultName
		if templateEntry then
			defaultName = templateEntry.name .. " " .. (L.FILTER_BUILDER_COPY_SUFFIX or "Copy")
		end

		local nameRow, nameLabel = BFL_Settings_CreateEditorFormRow(editorContent, L.FILTER_BUILDER_NAME or "Name")
		local nameBox = CreateFrame("EditBox", nil, nameRow, "InputBoxTemplate")
		nameBox:SetHeight(20)
		nameBox:SetAutoFocus(false)
		nameBox:SetFontObject("BetterFriendlistFontHighlight")
		nameBox:SetText(defaultName)
		nameBox:SetPoint("LEFT", nameLabel, "RIGHT", 12, 0)
		nameBox:SetPoint("RIGHT", nameRow, "RIGHT", -12, 0)
		if inlineReview then
			nameRow.Input = nameBox
			local function ReadDraftEntry() return { name = nameBox:GetText(), icon = iconRef } end
			local draft = "draft/" .. kind
			GuideSlot(nameRow, nameBox, L.FILTER_BUILDER_NAME, draft .. "/name", "SETTINGS_COMPARE_FILTER_NAME", {
				"name", outcome = "filterMenu", readEntry = ReadDraftEntry, help = "SETTINGS_COMPARE_FILTER_NAME",
				helpOnly = kind == "filter",
				fallbackName = fallbackName, examples = { L.SETTINGS_LEGACY_SAMPLE_ZONE, fallbackName },
			})
		end
		table.insert(editorFrames, nameRow)

		local templateLabels = { L.FILTER_BUILDER_TEMPLATE_BLANK or "Blank" }
		local templateValues = { "__blank" }
		for _, entry in ipairs(entries) do
			table.insert(templateLabels, (entry.isCustom and "" or "|cff888888") .. entry.name .. (entry.isCustom and "" or "|r"))
			table.insert(templateValues, entry.id)
		end

		local templateRow, templateLabel = BFL_Settings_CreateEditorFormRow(editorContent, L.FILTER_BUILDER_TEMPLATE or "Template")
		local templateDropdown =
			BFL_Settings_CreateInlineDropdown(templateRow, BFL_Settings_CreateOptions(templateLabels, templateValues), selectedTemplate, function(value)
				selectedTemplate = value
				local selectedEntry = value ~= "__blank"
					and (kind == "filter" and Registry:ResolveQuickFilter(value, false)
						or Registry:ResolveSorter(value, false, Registry.FALLBACK_PRIMARY_SORT))
					or nil
				if selectedEntry then
					iconRef = selectedEntry.icon or iconRef
					nameBox:SetText(selectedEntry.name .. " " .. (L.FILTER_BUILDER_COPY_SUFFIX or "Copy"))
				else
					iconRef = kind == "filter" and "Interface\\AddOns\\BetterFriendlist\\Icons\\filter-all"
						or "Interface\\AddOns\\BetterFriendlist\\Icons\\sliders"
					nameBox:SetText(kind == "filter" and (L.FILTER_BUILDER_NEW_FILTER or "Custom Filter") or (L.FILTER_BUILDER_NEW_SORTER or "Custom Sorter"))
				end
				if editorPanel and editorPanel.iconButton then
					editorPanel.iconButton:SetText(BFL.FormatIcon(iconRef, 18) .. " " .. (L.ICON_SELECTOR_TITLE or "Select Icon"))
				end
			end, 230)
		templateDropdown:SetPoint("LEFT", templateLabel, "RIGHT", 12, 0)
		GuideSlot(templateRow, templateDropdown, L.FILTER_BUILDER_TEMPLATE, "draft/" .. kind .. "/template",
			"SETTINGS_COMPARE_EDITOR_TEMPLATE", {
				"template", control = templateDropdown, filterEditor = kind,
				helpOnly = kind == "filter",
				read = function() return selectedTemplate end,
				patch = function(value)
					return Registry:GetSettingsTemplateRules(kind, value ~= "__blank" and value or nil)
				end,
			})
		table.insert(editorFrames, templateRow)

		local iconRow = BFL_Settings_CreateEditorFormRow(editorContent, L.FILTER_BUILDER_ICON or "Icon")
		local iconButton = BFL_Settings_CreateSmallButton(iconRow, BFL.FormatIcon(iconRef, 18) .. " " .. (L.ICON_SELECTOR_TITLE or "Select Icon"), 190, function(selfButton)
			if BFL.ShowIconSelector then
				BFL.ShowIconSelector(selfButton, iconRef, function(selectedIcon)
					iconRef = selectedIcon
					selfButton:SetText(BFL.FormatIcon(iconRef, 18) .. " " .. (L.ICON_SELECTOR_TITLE or "Select Icon"))
				end)
			end
		end)
		iconButton:SetPoint("RIGHT", iconRow, "RIGHT", -12, 0)
		GuideSlot(iconRow, iconButton, L.FILTER_BUILDER_ICON, "draft/" .. kind .. "/icon", "SETTINGS_COMPARE_FILTER_ICON", {
			"icon", outcome = "filterMenu", icon = true, read = function() return iconRef end,
			helpOnly = kind == "filter",
			readEntry = function() return { name = nameBox:GetText(), icon = iconRef } end,
			fallbackName = fallbackName,
			examples = { "Interface\\AddOns\\BetterFriendlist\\Icons\\filter-all", "Interface\\AddOns\\BetterFriendlist\\Icons\\sliders" },
		})
		if editorPanel then
			editorPanel.iconButton = iconButton
		end
		table.insert(editorFrames, iconRow)

		local actions = BFL_Settings_CreateEditorRow(editorContent, 42)
		local createButton = BFL_Settings_CreateSmallButton(actions, L.FILTER_BUILDER_CREATE or "Create", 100, function()
			local sourceId = selectedTemplate ~= "__blank" and selectedTemplate or nil
			local id
			if kind == "filter" then
				id = Registry:CreateCustomQuickFilter(sourceId)
				if id then
					Registry:UpdateCustomQuickFilter(id, { name = nameBox:GetText(), icon = iconRef })
					tab.bflSelectedFilterId = id
				end
			else
				id = Registry:CreateCustomSorter(sourceId)
				if id then
					Registry:UpdateCustomSorter(id, { name = nameBox:GetText(), icon = iconRef })
					tab.bflSelectedSorterId = id
				end
			end
			if id then
				tab.bflBuilderKind = kind
				self.filterSortBuilderKind = kind
				tab.bflFilterSortCreate = nil
				Refresh()
			end
		end)
		createButton:SetPoint("RIGHT", actions, "RIGHT", -12, 0)
		local cancelButton = BFL_Settings_CreateSmallButton(actions, L.BUTTON_CANCEL or "Cancel", 90, function()
			tab.bflFilterSortCreate = nil
			Refresh()
		end)
		cancelButton:SetPoint("RIGHT", createButton, "LEFT", -8, 0)
		GuideSlot(actions, createButton, createButton:GetText(), "draft/" .. kind .. "/save", "SETTINGS_COMPARE_EDITOR_CREATE")
		GuideSlot(actions, cancelButton, cancelButton:GetText(), "draft/" .. kind .. "/cancel", "SETTINGS_COMPARE_EDITOR_CANCEL")
		table.insert(editorFrames, actions)

		nameBox:SetFocus()
		nameBox:HighlightText()
	end

	local function FilterSlot(row, rect, control, label, filter, path, key, help, binary, change)
		if not inlineReview then return end
		local identity = selectedId .. "/rule/" .. table.concat(path, ".") .. "/" .. key
		return GuideSlot(row, rect, label, identity, help, {
			key, control = control, binary = binary, help = help, filterEditor = "filter",
			helpOnly = true,
			identity = identity,
			patch = function(value)
				local ast = CopyTable(filter.ast)
				local node = ast
				for _, index in ipairs(path) do node = node.children[index] end
				if change then change(node, value) else node[key] = value end
				return ast
			end,
		})
	end

	local function SaveFilterAST(filter, structureChanged)
		if inlineReview and structureChanged then review:InvalidateEditorRuleComparison() end
		Registry:UpdateCustomQuickFilter(selectedId, { ast = filter.ast })
		BFL:ForceRefreshFriendsList()
	end

	local function AddFilterNodeRows(filter, parentNode, depth, ownerChildren, ownerIndex, path)
		depth, path = depth or 0, path or {}
		parentNode.children = parentNode.children or {}
		local canDeleteGroup = ownerChildren and ownerIndex

		local groupRow = BFL_Settings_CreateEditorRow(editorContent, 58, BFL_Settings_GetEditorIndent(depth), BFL_FILTER_SORT_EDITOR_SIDE_PADDING)
		local title = groupRow:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlightSmall")
		title:SetPoint("TOPLEFT", groupRow, "TOPLEFT", 10, -12)
		title:SetWidth(46)
		title:SetJustifyH("LEFT")
		title:SetText((L.FILTER_BUILDER_GROUP or "Group") .. ":")
		local opDropdown = BFL_Settings_CreateInlineDropdown(groupRow, groupOperatorOptions, parentNode.op == "OR" and "OR" or "AND", function(value)
			parentNode.op = value == "OR" and "OR" or "AND"
			SaveFilterAST(filter)
			Refresh()
		end, 66)
		opDropdown:SetPoint("LEFT", title, "RIGHT", 8, 0)
		local notButton = BFL_Settings_CreateSmallButton(groupRow, parentNode.negate and "NOT" or "not", 44, function()
			parentNode.negate = not parentNode.negate
			SaveFilterAST(filter)
			Refresh()
		end)
		notButton:SetPoint("TOPRIGHT", groupRow, "TOPRIGHT", -10, -7)
		FilterSlot(groupRow, opDropdown, opDropdown, L.FILTER_BUILDER_GROUP, filter, path, "op", "SETTINGS_COMPARE_RULE_GROUP")
		FilterSlot(groupRow, notButton, notButton, NOT or "NOT", filter, path, "negate", "SETTINGS_COMPARE_RULE_NEGATE", true)
		local addCondition = BFL_Settings_CreateSmallButton(groupRow, L.FILTER_BUILDER_ADD_CONDITION or "Add Condition", 112, function()
			table.insert(parentNode.children, { type = "condition", field = "online", op = "is", value = true })
			SaveFilterAST(filter, true)
			Refresh()
		end)
		local addGroup = BFL_Settings_CreateSmallButton(groupRow, L.FILTER_BUILDER_ADD_GROUP or "Add Group", 82, function()
			table.insert(parentNode.children, { type = "group", op = "AND", children = {} })
			SaveFilterAST(filter, true)
			Refresh()
		end)
		addGroup:SetPoint("BOTTOMRIGHT", groupRow, "BOTTOMRIGHT", -10, 7)
		addCondition:SetPoint("RIGHT", addGroup, "LEFT", -8, 0)
		local groupIdentity = selectedId .. "/rule/" .. table.concat(path, ".")
		GuideSlot(groupRow, addCondition, addCondition:GetText(), groupIdentity .. "/add-condition", "SETTINGS_COMPARE_RULE_ADD_CONDITION")
		GuideSlot(groupRow, addGroup, addGroup:GetText(), groupIdentity .. "/add-group", "SETTINGS_COMPARE_RULE_ADD_GROUP")
		if canDeleteGroup then
			local deleteGroup = BFL_Settings_CreateSmallButton(groupRow, L.FILTER_BUILDER_DELETE or "Delete", 58, function()
				table.remove(ownerChildren, ownerIndex)
				SaveFilterAST(filter, true)
				Refresh()
			end)
			deleteGroup:SetPoint("RIGHT", addCondition, "LEFT", -8, 0)
			GuideSlot(groupRow, deleteGroup, deleteGroup:GetText(), groupIdentity .. "/delete-group", "SETTINGS_COMPARE_RULE_DELETE_GROUP")
		end
		table.insert(editorFrames, groupRow)

		for index, node in ipairs(parentNode.children) do
			local nodePath = { unpack(path) }
			nodePath[#nodePath + 1] = index
			if node.type == "group" then
				AddFilterNodeRows(filter, node, depth + 1, parentNode.children, index, nodePath)
			else
				local row = BFL_Settings_CreateEditorRow(editorContent, 64, BFL_Settings_GetEditorIndent(depth) + 14, BFL_FILTER_SORT_EDITOR_SIDE_PADDING)
				local fieldDef = fieldById[node.field] or filterFields[1]
				node.field = fieldDef.id
				local fieldDropdown = BFL_Settings_CreateInlineDropdown(row, filterFieldOptions, node.field, function(value)
					local nextField = fieldById[value] or filterFields[1]
					node.field = nextField.id
					node.op = Registry:GetOperatorsForField(node.field)[1]
					node.value = BFL_Settings_GetDefaultValueForField(nextField)
					SaveFilterAST(filter)
					Refresh()
				end, 112)
				fieldDropdown:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -10)
				FilterSlot(row, fieldDropdown, fieldDropdown, fieldDef.label or L.FILTER_BUILDER_GROUP, filter, nodePath, "field",
					"SETTINGS_COMPARE_RULE_FIELD", false, function(sample, value)
						local nextField = fieldById[value] or filterFields[1]
						sample.field = nextField.id
						sample.op = Registry:GetOperatorsForField(sample.field)[1]
						sample.value = BFL_Settings_GetDefaultValueForField(nextField)
					end)
				local operatorOptions = BFL_Settings_BuildOperatorOptions(Registry:GetOperatorsForField(node.field))
				local opDropdown = BFL_Settings_CreateInlineDropdown(row, operatorOptions, node.op or "is", function(value)
					node.op = value
					SaveFilterAST(filter)
					Refresh()
				end, 88)
				opDropdown:SetPoint("LEFT", fieldDropdown, "RIGHT", 6, 0)
				FilterSlot(row, opDropdown, opDropdown, fieldDef.label or L.FILTER_BUILDER_GROUP, filter, nodePath, "op", "SETTINGS_COMPARE_RULE_OPERATOR")

				local valueHolder = CreateFrame("Frame", nil, row)
				valueHolder:SetSize(106, 24)
				valueHolder:SetPoint("LEFT", opDropdown, "RIGHT", 6, 0)
				if node.op == "empty" or node.op == "notempty" then
					local emptyText = valueHolder:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontDisableSmall")
					emptyText:SetPoint("CENTER")
					emptyText:SetText("-")
				else
					local valueOptions = BFL_Settings_BuildValueOptions(fieldDef)
					if valueOptions then
						if fieldDef.type == "boolean" and type(node.value) ~= "boolean" then
							node.value = BFL_Settings_GetDefaultValueForField(fieldDef)
						end
						local valueDropdown = BFL_Settings_CreateInlineDropdown(valueHolder, valueOptions, node.value, function(value)
							node.value = value
							SaveFilterAST(filter)
							Refresh()
						end, 106)
						valueDropdown:SetPoint("LEFT", 0, 0)
						FilterSlot(row, valueDropdown, valueDropdown, fieldDef.label or L.FILTER_BUILDER_GROUP, filter, nodePath, "value", "SETTINGS_COMPARE_RULE_VALUE")
					else
						local valueBox = CreateFrame("EditBox", nil, valueHolder, "InputBoxTemplate")
						valueBox:SetSize(106, 20)
						valueBox:SetAutoFocus(false)
						if fieldDef.type == "number" then
							CenterNumericInput(valueBox)
						end
						valueBox:SetText(BFL_Settings_ValueToText(node.value))
						valueBox:SetPoint("LEFT", 0, 0)
						local guide = FilterSlot(row, valueBox, { Input = valueBox }, fieldDef.label or L.FILTER_BUILDER_GROUP,
							filter, nodePath, "value", "SETTINGS_COMPARE_RULE_VALUE")
						if guide then
							guide.read = function() return node.value end
							guide.examples = fieldDef.type == "number" and { 20, 60 } or { L.SETTINGS_LEGACY_SAMPLE_ONLINE, L.SETTINGS_LEGACY_SAMPLE_ZONE }
							guide.parse = function(value) return BFL_Settings_ParseFilterValue(fieldDef, node.op, value) end
						end
						valueBox:SetScript("OnEnterPressed", function(selfBox)
							node.value = BFL_Settings_ParseFilterValue(fieldDef, node.op, selfBox:GetText())
							selfBox:ClearFocus()
							SaveFilterAST(filter)
						end)
						valueBox:SetScript("OnEditFocusLost", function(selfBox)
							node.value = BFL_Settings_ParseFilterValue(fieldDef, node.op, selfBox:GetText())
							SaveFilterAST(filter)
						end)
					end
				end
				local notButton = BFL_Settings_CreateSmallButton(row, node.negate and "NOT" or "not", 46, function()
					node.negate = not node.negate
					SaveFilterAST(filter)
					Refresh()
				end)
				notButton:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 10, 8)
				FilterSlot(row, notButton, notButton, NOT or "NOT", filter, nodePath, "negate", "SETTINGS_COMPARE_RULE_NEGATE", true)
				local up = BFL_Settings_CreateSmallButton(row, L.FILTER_BUILDER_UP or "Up", 36, function()
					if index > 1 then
						parentNode.children[index], parentNode.children[index - 1] =
							parentNode.children[index - 1], parentNode.children[index]
						SaveFilterAST(filter, true)
						Refresh()
					end
				end)
				up:SetEnabled(index > 1)
				local down = BFL_Settings_CreateSmallButton(row, L.FILTER_BUILDER_DOWN or "Down", 48, function()
					if index < #parentNode.children then
						parentNode.children[index], parentNode.children[index + 1] =
							parentNode.children[index + 1], parentNode.children[index]
						SaveFilterAST(filter, true)
						Refresh()
					end
				end)
				down:SetEnabled(index < #parentNode.children)
				local delete = BFL_Settings_CreateSmallButton(row, "X", 28, function()
					table.remove(parentNode.children, index)
					SaveFilterAST(filter, true)
					Refresh()
				end)
				delete:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -10, 8)
				down:SetPoint("RIGHT", delete, "LEFT", -4, 0)
				up:SetPoint("RIGHT", down, "LEFT", -4, 0)
				local identity = selectedId .. "/rule/" .. table.concat(nodePath, ".")
				GuideSlot(row, up, up:GetText(), identity .. "/up", "SETTINGS_COMPARE_RULE_MOVE")
				GuideSlot(row, down, down:GetText(), identity .. "/down", "SETTINGS_COMPARE_RULE_MOVE")
				GuideSlot(row, delete, L.FILTER_BUILDER_DELETE, identity .. "/delete", "SETTINGS_COMPARE_RULE_DELETE_CONDITION")
				table.insert(editorFrames, row)
			end
		end
	end

	local function SaveSorter(sorter, structureChanged)
		if inlineReview and structureChanged then review:InvalidateEditorRuleComparison() end
		Registry:UpdateCustomSorter(selectedId, { chain = sorter.chain })
		BFL:ForceRefreshFriendsList()
	end

	local function AddSorterRows(sorter)
		sorter.chain = sorter.chain or {}
		local _, positionControl
		if inlineReview then _, positionControl = LegacyOrderOptions(sorter.chain, "field") end
		for index, step in ipairs(sorter.chain) do
			local row = BFL_Settings_CreateEditorRow(editorContent, 64)
			local fieldDef = sortFieldById[step.field] or sortFields[1]
			step.field = fieldDef.id
			local label = row:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlightSmall")
			label:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -14)
			label:SetWidth(24)
			label:SetText(tostring(index) .. ".")
			local fieldDropdown = BFL_Settings_CreateInlineDropdown(row, sortFieldOptions, step.field, function(value)
				local nextField = sortFieldById[value] or sortFields[1]
				step.field = nextField.id
				step.direction = BFL_Settings_GetSorterFieldDefaultDirection(nextField)
				SaveSorter(sorter)
				Refresh()
			end, 126)
			fieldDropdown:SetPoint("LEFT", label, "RIGHT", 4, 0)
			local directionDropdown = BFL_Settings_CreateInlineDropdown(row, directionOptions, step.direction == "desc" and "desc" or "asc", function(value)
				step.direction = value == "desc" and "desc" or "asc"
				SaveSorter(sorter)
				Refresh()
			end, 64)
			directionDropdown:SetPoint("LEFT", fieldDropdown, "RIGHT", 6, 0)
			local emptyDropdown = BFL_Settings_CreateInlineDropdown(row, emptyOptions, step.empty == "first" and "first" or "last", function(value)
				step.empty = value == "first" and "first" or "last"
				SaveSorter(sorter)
				Refresh()
			end, 104)
			emptyDropdown:SetPoint("LEFT", directionDropdown, "RIGHT", 6, 0)
			if inlineReview then
				local function SortSlot(control, key, help)
					local identity = selectedId .. "/step/" .. index .. "/" .. key
					GuideSlot(row, control, fieldDef.label or L.FILTER_BUILDER_SORTERS, identity, help, {
						key, control = control, filterEditor = "sorter", help = help,
						identity = identity,
						patch = function(value)
							local chain = CopyTable(sorter.chain)
							chain[index][key] = value
							if key == "field" then
								chain[index].direction = BFL_Settings_GetSorterFieldDefaultDirection(sortFieldById[value] or sortFields[1])
							end
							return nil, chain
						end,
					})
				end
				SortSlot(fieldDropdown, "field", "SETTINGS_COMPARE_SORT_FIELD")
				SortSlot(directionDropdown, "direction", "SETTINGS_COMPARE_SORT_DIRECTION")
				SortSlot(emptyDropdown, "empty", "SETTINGS_COMPARE_SORT_EMPTY")
			end
			local up = BFL_Settings_CreateSmallButton(row, L.FILTER_BUILDER_UP or "Up", 36, function()
				if index > 1 then
					sorter.chain[index], sorter.chain[index - 1] = sorter.chain[index - 1], sorter.chain[index]
					SaveSorter(sorter, true)
					Refresh()
				end
			end)
			up:SetEnabled(index > 1)
			local down = BFL_Settings_CreateSmallButton(row, L.FILTER_BUILDER_DOWN or "Down", 48, function()
				if index < #sorter.chain then
					sorter.chain[index], sorter.chain[index + 1] = sorter.chain[index + 1], sorter.chain[index]
					SaveSorter(sorter, true)
					Refresh()
				end
			end)
			down:SetEnabled(index < #sorter.chain)
			local delete = BFL_Settings_CreateSmallButton(row, "X", 28, function()
				table.remove(sorter.chain, index)
				SaveSorter(sorter, true)
				Refresh()
			end)
			delete:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -10, 8)
			down:SetPoint("RIGHT", delete, "LEFT", -4, 0)
			up:SetPoint("RIGHT", down, "LEFT", -4, 0)
			if inlineReview then
				local identity = selectedId .. "/step/" .. index
				local function PreviewMove(button, direction)
					local key = identity .. "/" .. direction
					local comparison
					if #sorter.chain > 1 then
						comparison = {
							"position", orderFrom = index, control = positionControl, filterEditor = "sorter",
							identity = key, help = "SETTINGS_COMPARE_SORT_MOVE",
							patch = function(value)
								local chain = CopyTable(sorter.chain)
								table.insert(chain, value, table.remove(chain, index))
								return nil, chain
							end,
						}
					end
					GuideSlot(row, button, button:GetText(), key, "SETTINGS_COMPARE_SORT_MOVE", comparison)
				end
				PreviewMove(up, "up")
				PreviewMove(down, "down")
				GuideSlot(row, delete, L.FILTER_BUILDER_DELETE, identity .. "/delete", "SETTINGS_COMPARE_SORT_DELETE_STEP")
			end
			table.insert(editorFrames, row)
		end

		local addStep = Components:CreateButton(editorContent, L.FILTER_BUILDER_ADD_SORT_STEP or "Add Sort Step", function()
			if #sorter.chain < Registry.MAX_SORT_STEPS then
				table.insert(sorter.chain, { field = "name", direction = "asc", empty = "last" })
				SaveSorter(sorter, true)
				Refresh()
			end
		end, inlineReview and L.SETTINGS_COMPARE_SORT_ADD_STEP or nil)
		table.insert(editorFrames, addStep)
	end

	if not isSettingsCenterInline then
		table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_TAB_FILTER_SORT or "QuickFilter & Sorter", "SETTINGS_TAB_FILTER_SORT"))
		table.insert(
			allFrames,
			Components:CreateLabel(
				tab,
				L.FILTER_BUILDER_DESC
					or "Choose which entries appear in menus, change their order, and create custom filters or sorter chains.",
				true
			)
		)
		local intro = allFrames[#allFrames]
		intro:SetHeight(math.max(32, intro:GetStringHeight()))
	end
	if not isSettingsCenterEditor then
		AddModeRow()

		if not isSettingsCenterInline then
			table.insert(allFrames, Components:CreateHeader(tab, selectedKind == "filter" and (L.FILTER_BUILDER_FILTERS or "QuickFilters") or (L.FILTER_BUILDER_SORTERS or "Sorters")))
		end
		for i, entry in ipairs(allEntries) do
			AddEntryRow(entry, i)
		end
	else
		AddEditorNavigationRow()
	end

	local entry = GetEntry(selectedKind, selectedId)
	local createState = tab.bflFilterSortCreate
	if editorPanel and editorContent then
		if createState then
			editorPanel.title:SetText(
				createState.kind == "filter" and (L.FILTER_BUILDER_CREATE_FILTER_TITLE or "Create QuickFilter")
					or (L.FILTER_BUILDER_CREATE_SORTER_TITLE or "Create Sorter")
			)
			AddCreateEditor(createState.kind, createState.templateId)
		elseif entry and inlineReview and not entry.isCustom then
			editorPanel:Hide()
		elseif entry then
			editorPanel.title:SetText((L.FILTER_BUILDER_EDITOR or "Editor") .. ": " .. entry.name)
			if not inlineReview then
				if selectedKind == "filter" then
					local matches, total = Registry:CountQuickFilterMatches(entry.id)
					AddPreviewRow(entry, matches, total)
				else
					AddPreviewRow(entry)
				end
			end
			if isSettingsCenterEditor then
				AddEntryActionsRow(entry)
			end

			local customTable = AddNameAndIconEditor(entry)
			if selectedKind == "filter" then
				if customTable then
					AddFilterNodeRows(customTable, customTable.ast, 0)
				end
			elseif customTable then
				AddSorterRows(customTable)
			end
		else
			editorPanel:Hide()
		end

		if editorPanel:IsShown() then
			Components:AnchorChain(editorFrames, -5)
			editorPanel.components = editorFrames
			self:UpdateFilterSortEditorHeight(editorFrames, editorPanel)
			if inlineReview then
				editorPanel.BFL_ReviewChildren = editorFrames
				local insertIndex = 4
				if not createState then
					for index, row in ipairs(allFrames) do
						if row.entryId == selectedId then
							insertIndex = index + 1
							break
						end
					end
				end
				table.insert(allFrames, insertIndex, editorPanel)
			elseif self.filterSortCustomHost and self.filterSortCustomHost.inlineEditor then
				table.insert(allFrames, editorPanel)
			end
		end
	end

	Components:AnchorChain(allFrames, -5)
	if isSettingsCenterInline then
		self.filterSortInlinePageHeight = math.max(560, BFL_Settings_GetStackHeight(allFrames, -5) + 30)
		if tab.SetHeight then
			tab:SetHeight(self.filterSortInlinePageHeight)
		end
	end
	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
end

-- ===========================================
-- DATA BROKER TAB (Tab ID 5)
-- ===========================================
function Settings:RefreshBrokerTab()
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

	-- Clear existing content using GetChildren for robustness against reference leaks
	HideComponentList(tab)
	local children = { tab:GetChildren() }
	for _, child in ipairs(children) do
		if child.Hide then
			child:Hide()
		end
	end
	-- Legacy compatibility (keep table clear)
	tab.components = {}

	local allFrames = {}
	local review = IsLegacyReviewActive() and BFL:GetModule("LegacySettingsReview")
	local brokerEnabled = DB:Get("brokerEnabled", false)
	local guildBrokerEnabled = DB:Get("guildBrokerEnabled", false)

	local function AddEnableHint(enabled)
		if review and not enabled then
			table.insert(allFrames, Components:CreateLabel(tab, L.SETTINGS_LEGACY_BROKER_ENABLE_HINT, true))
		end
	end

	-- Shared Broker Font Library
	local fontOptions = GetLegacyFontOptions()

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

			-- Refresh to update sub-options visibility
			self:RefreshBrokerTab()

			-- Show confirmation dialog for reload
			local statusText = val and "|cff00ff00" .. (L.STATUS_ENABLED or "ENABLED") .. "|r"
				or "|cffff0000" .. (L.STATUS_DISABLED or "DISABLED") .. "|r"
			StaticPopupDialogs["BFL_BROKER_RELOAD_CONFIRM"] = {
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
			StaticPopup_Show("BFL_BROKER_RELOAD_CONFIRM")
		end
	)
	enableBroker:SetTooltip(
		L.BROKER_SETTINGS_ENABLE or "Enable Data Broker",
		L.BROKER_SETTINGS_ENABLE_TOOLTIP
			or "Show BetterFriendlist in Data Broker display addons. Requires UI reload to take effect."
	)
	table.insert(allFrames, enableBroker)
	AddEnableHint(brokerEnabled)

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

	if brokerEnabled or (review and review.route == "broker") then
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

		local currentOrder = DB:Get("brokerColumnOrder")
		local orderedColumns = {}

		if currentOrder and #currentOrder > 0 then
			for _, key in ipairs(currentOrder) do
				for _, col in ipairs(availableColumns) do
					if col.key == key then
						table.insert(orderedColumns, col)
						break
					end
				end
			end
			-- Add missing columns
			for _, col in ipairs(availableColumns) do
				local found = false
				for _, ordered in ipairs(orderedColumns) do
					if ordered.key == col.key then
						found = true
						break
					end
				end
				if not found then
					table.insert(orderedColumns, col)
				end
			end
		else
			-- Default order
			orderedColumns = availableColumns
		end

		-- Create reorderable list items
		local listItems = {}
		local order, positionControl
		if IsLegacyReviewActive() then order, positionControl = LegacyOrderOptions(orderedColumns, "key") end

		for i, col in ipairs(orderedColumns) do
			local onDragStart = function(btn)
				btn:SetScript("OnUpdate", function(self)
					for _, otherItem in ipairs(listItems) do
						if otherItem ~= self and otherItem:IsVisible() then
							if BFL:IsRegionMouseOver(otherItem) then
								otherItem.bg:SetColorTexture(0.3, 0.3, 0.3, 0.7)
							else
								otherItem.bg:SetColorTexture(0.1, 0.1, 0.1, 0.5)
							end
						end
					end
				end)
			end

			local onDragStop = function(btn)
				btn:SetScript("OnUpdate", nil)

				local targetIndex = nil
				-- Reset all backgrounds
				for _, otherItem in ipairs(listItems) do
					otherItem.bg:SetColorTexture(0.1, 0.1, 0.1, 0.5)
					if otherItem ~= btn and otherItem:IsVisible() then
						if BFL:IsRegionMouseOver(otherItem) then
							targetIndex = otherItem.orderIndex
						end
					end
				end

				if targetIndex then
					if targetIndex ~= btn.orderIndex then
						-- Move
						local itemToMove = table.remove(orderedColumns, btn.orderIndex)
						table.insert(orderedColumns, targetIndex, itemToMove)

						-- Save
						local newOrder = {}
						for _, c in ipairs(orderedColumns) do
							table.insert(newOrder, c.key)
						end
						DB:Set("brokerColumnOrder", newOrder)
						self:RefreshBrokerTab()
					end
				end
			end

			-- Create a custom list item that includes a checkbox for visibility
			local listItem = Components:CreateListItem(
				tab,
				col.label,
				i,
				onDragStart,
				onDragStop,
				nil, -- No rename
				nil, -- No color
				nil -- No delete
			)

			-- Hide unused buttons
			if listItem.colorButton then
				listItem.colorButton:Hide()
			end
			if listItem.orderText then
				listItem.orderText:Hide()
			end

			-- Add Checkbox to the list item (Classic-compatible template selection)
			local isChecked = DB:Get("brokerShowCol" .. col.key, col.default ~= false)
			local checkboxTemplate = BFL.IsClassic and "InterfaceOptionsCheckButtonTemplate"
				or "SettingsCheckboxTemplate"
			local checkbox = CreateFrame("CheckButton", nil, listItem, checkboxTemplate)
			checkbox:SetPoint("LEFT", listItem, "LEFT", 4, 0)
			checkbox:SetSize(20, 20)
			checkbox:SetChecked(isChecked)
			checkbox:SetScript("OnClick", function(self)
				local checked = self:GetChecked()
				DB:Set("brokerShowCol" .. col.key, checked)
			end)
			if order then
				local columnSetting = "brokerShowCol" .. col.key
				listItem.BFL_SearchLabels = { col.label, L.BROKER_SETTINGS_COLUMN_ORDER }
				listItem.BFL_SettingDescriptions = {
					L.SETTINGS_CENTER_BROKER_COLUMN_ORDER_VISIBILITY_DESC, L.SETTINGS_CENTER_BROKER_COLUMN_ORDER_DESC,
				}
				listItem.BFL_SettingSlotCount = 2
				listItem.BFL_SettingSlotRects = { checkbox, listItem.nameText }
				listItem.BFL_SettingsExactSlots = true
				listItem.BFL_Comparison = {
					{ columnSetting, binary = true, brokerTooltip = true, identity = col.key },
					{ "brokerColumnOrder", order = order, orderFrom = i, control = positionControl, brokerTooltip = true,
						columnSetting = columnSetting, identity = col.key },
				}
			end

			-- Fix for ugly hover effect
			checkbox:SetScript("OnEnter", function() end)
			checkbox:SetScript("OnLeave", function() end)

			-- Adjust label position to make room for checkbox
			if listItem.nameText then
				listItem.nameText:ClearAllPoints()
				listItem.nameText:SetPoint("LEFT", checkbox, "RIGHT", 10, 0)
			end

			table.insert(listItems, listItem)
			table.insert(allFrames, listItem)
		end
	end

	-- ===========================================
	-- GUILD PLUGIN SUB-SECTION
	-- ===========================================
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

			local statusText = val and "|cff00ff00" .. (L.STATUS_ENABLED or "ENABLED") .. "|r"
				or "|cffff0000" .. (L.STATUS_DISABLED or "DISABLED") .. "|r"
			StaticPopupDialogs["BFL_GUILD_BROKER_RELOAD_CONFIRM"] = {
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
			StaticPopup_Show("BFL_GUILD_BROKER_RELOAD_CONFIRM")
		end
	)
	enableGuildBroker:SetTooltip(
		L.GUILD_BROKER_SETTINGS_ENABLE or "Enable Guild Broker",
		L.GUILD_BROKER_SETTINGS_ENABLE_DESC or "Show guild member data in your Data Broker display addon"
	)
	table.insert(allFrames, enableGuildBroker)
	AddEnableHint(guildBrokerEnabled)

	if guildBrokerEnabled or (review and review.route == "guildBroker") then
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

		-- Rank Color
		local currentRankColor = DB:Get("guildBrokerRankColor")
		local rankColorPicker = Components:CreateColorPicker(
			tab,
			L.GUILD_BROKER_SETTINGS_RANK_COLOR or "Rank Color",
			currentRankColor and { r = currentRankColor[1], g = currentRankColor[2], b = currentRankColor[3] } or
			{ r = 1, g = 1, b = 1 },
			function(r, g, b)
				if math.abs(r - 1) < 0.01 and math.abs(g - 1) < 0.01 and math.abs(b - 1) < 0.01 then
					DB:Set("guildBrokerRankColor", nil)
				else
					DB:Set("guildBrokerRankColor", { r, g, b })
				end
			end
		)
		table.insert(allFrames, rankColorPicker)

		-- Zone Color
		local currentZoneColor = DB:Get("guildBrokerZoneColor")
		local zoneColorPicker = Components:CreateColorPicker(
			tab,
			L.GUILD_BROKER_SETTINGS_ZONE_COLOR or "Zone Color",
			currentZoneColor and { r = currentZoneColor[1], g = currentZoneColor[2], b = currentZoneColor[3] } or
			{ r = 1, g = 1, b = 1 },
			function(r, g, b)
				if math.abs(r - 1) < 0.01 and math.abs(g - 1) < 0.01 and math.abs(b - 1) < 0.01 then
					DB:Set("guildBrokerZoneColor", nil)
				else
					DB:Set("guildBrokerZoneColor", { r, g, b })
				end
			end
		)
		table.insert(allFrames, zoneColorPicker)

		-- Note Color
		local currentNoteColor = DB:Get("guildBrokerNoteColor")
		local noteColorPicker = Components:CreateColorPicker(
			tab,
			L.GUILD_BROKER_SETTINGS_NOTE_COLOR or "Note Color",
			currentNoteColor and { r = currentNoteColor[1], g = currentNoteColor[2], b = currentNoteColor[3] } or
			{ r = 1, g = 1, b = 1 },
			function(r, g, b)
				if math.abs(r - 1) < 0.01 and math.abs(g - 1) < 0.01 and math.abs(b - 1) < 0.01 then
					DB:Set("guildBrokerNoteColor", nil)
				else
					DB:Set("guildBrokerNoteColor", { r, g, b })
				end
			end
		)
		table.insert(allFrames, noteColorPicker)

		-- Officer Note Color
		local currentOfficerNoteColor = DB:Get("guildBrokerOfficerNoteColor")
		local officerNoteColorPicker = Components:CreateColorPicker(
			tab,
			L.GUILD_BROKER_SETTINGS_OFFICER_NOTE_COLOR or "Officer Note Color",
			currentOfficerNoteColor and
			{ r = currentOfficerNoteColor[1], g = currentOfficerNoteColor[2], b = currentOfficerNoteColor[3] } or
			{ r = 1, g = 1, b = 1 },
			function(r, g, b)
				if math.abs(r - 1) < 0.01 and math.abs(g - 1) < 0.01 and math.abs(b - 1) < 0.01 then
					DB:Set("guildBrokerOfficerNoteColor", nil)
				else
					DB:Set("guildBrokerOfficerNoteColor", { r, g, b })
				end
			end
		)
		table.insert(allFrames, officerNoteColorPicker)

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

		local guildCurrentOrder = DB:Get("guildBrokerColumnOrder")
		local guildOrderedColumns = {}

		if guildCurrentOrder and #guildCurrentOrder > 0 then
			for _, key in ipairs(guildCurrentOrder) do
				for _, col in ipairs(guildAvailableColumns) do
					if col.key == key then
						table.insert(guildOrderedColumns, col)
						break
					end
				end
			end
			-- Add missing columns (new columns added in updates)
			for _, col in ipairs(guildAvailableColumns) do
				local found = false
				for _, ordered in ipairs(guildOrderedColumns) do
					if ordered.key == col.key then
						found = true
						break
					end
				end
				if not found then
					table.insert(guildOrderedColumns, col)
				end
			end
		else
			guildOrderedColumns = guildAvailableColumns
		end

		-- Create reorderable list items
		local guildListItems = {}
		local order, positionControl
		if IsLegacyReviewActive() then order, positionControl = LegacyOrderOptions(guildOrderedColumns, "key") end

		for i, col in ipairs(guildOrderedColumns) do
			local onDragStart = function(btn)
				btn:SetScript("OnUpdate", function(self)
					for _, otherItem in ipairs(guildListItems) do
						if otherItem ~= self and otherItem:IsVisible() then
							if BFL:IsRegionMouseOver(otherItem) then
								otherItem.bg:SetColorTexture(0.3, 0.3, 0.3, 0.7)
							else
								otherItem.bg:SetColorTexture(0.1, 0.1, 0.1, 0.5)
							end
						end
					end
				end)
			end

			local onDragStop = function(btn)
				btn:SetScript("OnUpdate", nil)

				local targetIndex = nil
				for _, otherItem in ipairs(guildListItems) do
					otherItem.bg:SetColorTexture(0.1, 0.1, 0.1, 0.5)
					if otherItem ~= btn and otherItem:IsVisible() then
						if BFL:IsRegionMouseOver(otherItem) then
							targetIndex = otherItem.orderIndex
						end
					end
				end

				if targetIndex then
					if targetIndex ~= btn.orderIndex then
						local itemToMove = table.remove(guildOrderedColumns, btn.orderIndex)
						table.insert(guildOrderedColumns, targetIndex, itemToMove)

						local newOrder = {}
						for _, c in ipairs(guildOrderedColumns) do
							table.insert(newOrder, c.key)
						end
						DB:Set("guildBrokerColumnOrder", newOrder)
						self:RefreshBrokerTab()
					end
				end
			end

			local listItem = Components:CreateListItem(
				tab,
				col.label,
				i,
				onDragStart,
				onDragStop,
				nil, nil, nil
			)

			if listItem.colorButton then
				listItem.colorButton:Hide()
			end
			if listItem.orderText then
				listItem.orderText:Hide()
			end

			-- Add visibility checkbox
			local guildColSettingKey = "guildBrokerShowCol" .. col.key
			local isChecked = DB:Get(guildColSettingKey, col.default ~= false)
			local checkboxTemplate = BFL.IsClassic and "InterfaceOptionsCheckButtonTemplate"
				or "SettingsCheckboxTemplate"
			local checkbox = CreateFrame("CheckButton", nil, listItem, checkboxTemplate)
			checkbox:SetPoint("LEFT", listItem, "LEFT", 4, 0)
			checkbox:SetSize(20, 20)
			checkbox:SetChecked(isChecked)
			checkbox:SetScript("OnClick", function(self)
				local checked = self:GetChecked()
				DB:Set(guildColSettingKey, checked)
			end)
			if order then
				local columnSetting = guildColSettingKey
				listItem.BFL_SearchLabels = { col.label, L.BROKER_SETTINGS_COLUMN_ORDER }
				listItem.BFL_SettingDescriptions = {
					L.SETTINGS_CENTER_BROKER_COLUMN_ORDER_VISIBILITY_DESC, L.SETTINGS_CENTER_BROKER_COLUMN_ORDER_DESC,
				}
				listItem.BFL_SettingSlotCount = 2
				listItem.BFL_SettingSlotRects = { checkbox, listItem.nameText }
				listItem.BFL_SettingsExactSlots = true
				listItem.BFL_Comparison = {
					{ columnSetting, binary = true, brokerTooltip = true, identity = col.key },
					{ "guildBrokerColumnOrder", order = order, orderFrom = i, control = positionControl, brokerTooltip = true,
						columnSetting = columnSetting, identity = col.key },
				}
			end

			checkbox:SetScript("OnEnter", function() end)
			checkbox:SetScript("OnLeave", function() end)

			if listItem.nameText then
				listItem.nameText:ClearAllPoints()
				listItem.nameText:SetPoint("LEFT", checkbox, "RIGHT", 10, 0)
			end

			table.insert(guildListItems, listItem)
			table.insert(allFrames, listItem)
		end
	end

	-- Anchor all frames vertically
	Components:AnchorChain(allFrames, -5)

	-- Store components for cleanup
	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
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
			if val then
				BFL:DebugPrint("Global Sync |cff00ff00" .. (L.STATUS_ENABLED or "ENABLED") .. "|r")
				-- Trigger sync
				local GlobalSync = BFL:GetModule("GlobalSync")
				if GlobalSync then
					GlobalSync:OnFriendListUpdate()
				end
			else
				BFL:DebugPrint("Global Sync |cffff0000" .. (L.STATUS_DISABLED or "DISABLED") .. "|r")
			end
			-- Refresh to update table state if needed
			self:RefreshGlobalSyncTab()
		end
	)
	enableSync:SetTooltip(
		L.SETTINGS_GLOBAL_SYNC_ENABLE or "Enable Global Sync",
		L.SETTINGS_GLOBAL_SYNC_ENABLE_TOOLTIP
	)
	table.insert(allFrames, enableSync)

	if DB:Get("enableGlobalSync", false) then
		-- Enable Deletion
		local enableDeletion = Components:CreateCheckbox(
			tab,
			L.SETTINGS_GLOBAL_SYNC_DELETION or "Enable Deletion",
			DB:Get("enableGlobalSyncDeletion", false),
			function(val)
				DB:Set("enableGlobalSyncDeletion", val)
				if val then
					BFL:DebugPrint("Global Sync Deletion |cff00ff00" .. (L.STATUS_ENABLED or "ENABLED") .. "|r")
				else
					BFL:DebugPrint("Global Sync Deletion |cffff0000" .. (L.STATUS_DISABLED or "DISABLED") .. "|r")
				end
			end
		)
		enableDeletion:SetTooltip(
			L.SETTINGS_GLOBAL_SYNC_DELETION or "Enable Deletion",
			L.SETTINGS_GLOBAL_SYNC_DELETION_DESC
				or "Allow the sync process to remove friends from your list if they are removed from the database."
		)
		table.insert(allFrames, enableDeletion)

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

							local row = CreateFrame("Frame", nil, tab)
							row:SetHeight(rowHeight)
							row:SetPoint("LEFT", 5, 0) -- Maximized width (was 20)
							row:SetPoint("RIGHT", -5, 0) -- Maximized width (was -20)

							-- Background (alternating)
							if count % 2 == 0 then
								local bg = row:CreateTexture(nil, "BACKGROUND")
								bg:SetAllPoints()
								bg:SetColorTexture(1, 1, 1, 0.05)
							end

							local name, realm = GlobalSync:GetFriendNameAndRealm(friendUID)
							name = name or friendUID
							realm = realm or ""

							-- Name
							local nameText = row:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontNormal")
							nameText:SetPoint("LEFT", 5, 0)
							nameText:SetWidth(130) -- Optimized to prevent clipping (was 155)
							nameText:SetJustifyH("LEFT")
							nameText:SetWordWrap(false)
							nameText:SetText(name)

							-- Realm
							local realmText = row:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlightSmall")
							realmText:SetPoint("LEFT", nameText, "RIGHT", 5, 0)
							realmText:SetWidth(120) -- Optimized to prevent clipping (was 135)
							realmText:SetJustifyH("LEFT")
							realmText:SetWordWrap(false)
							realmText:SetText(realm)

							-- Faction Icon
							local factionIcon = row:CreateTexture(nil, "ARTWORK")
							factionIcon:SetSize(16, 16)
							factionIcon:SetPoint("LEFT", realmText, "RIGHT", 5, 0)
							if faction == "Alliance" then
								factionIcon:SetTexture("Interface\\FriendsFrame\\PlusManz-Alliance")
							elseif faction == "Horde" then
								factionIcon:SetTexture("Interface\\FriendsFrame\\PlusManz-Horde")
							end

							-- Visuals for deleted friends
							if value.deleted then
								nameText:SetTextColor(0.5, 0.5, 0.5)
								realmText:SetTextColor(0.5, 0.5, 0.5)
							end

							-- Action Button (Delete or Restore)
							local restore = value.deleted
							local actionBtn = CreateFrame("Button", nil, row, "CommonSquareIconButtonTemplate")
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
							actionBtn:SetScript("OnMouseUp", IconButtonMixin.OnMouseUp)
							actionBtn:SetScript("OnClick", function()
								if restore then
									GlobalSync:RestoreStoredFriend(faction, friendUID)
								else
									GlobalSync:DeleteStoredFriend(faction, friendUID)
								end
								self:RefreshGlobalSyncTab()
							end)
							actionBtn:SetScript("OnEnter", function(owner)
								BFL_Tooltip:SetOwner(owner, "ANCHOR_RIGHT")
								BFL_Tooltip:SetText(restore and L.TOOLTIP_RESTORE_FRIEND or L.TOOLTIP_DELETE_FRIEND)
								BFL_Tooltip:Show()
							end)
							actionBtn:SetScript("OnLeave", function()
								BFL_Tooltip:Hide()
							end)

							-- Edit Button (Note)
							local editBtn = CreateFrame("Button", nil, row)
							editBtn:SetSize(16, 16)
							editBtn:SetPoint("RIGHT", actionBtn, "LEFT", -5, 0)
							editBtn:SetNormalTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
							editBtn:SetScript("OnClick", function()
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

							editBtn:SetScript("OnEnter", function(self)
								BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
								BFL_Tooltip:SetText(L.TOOLTIP_EDIT_NOTE or "Edit Note")
								BFL_Tooltip:Show()
							end)
							editBtn:SetScript("OnLeave", function()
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
	Components:AnchorChain(allFrames, -5)

	-- Store components for cleanup
	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
end

-- Refresh Streamer Mode Tab
function Settings:RefreshStreamerTab()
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
	if tab.components then
		for _, component in ipairs(tab.components) do
			if component.Hide then
				component:Hide()
			end
		end
	end
	tab.components = {}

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
	Components:AnchorChain(allFrames, -5)

	-- Store components for cleanup
	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
end

-- Refresh Raid Tab
function Settings:RefreshRaidTab()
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
	if tab.components then
		for _, component in ipairs(tab.components) do
			if component.Hide then
				component:Hide()
			end
		end
	end
	tab.components = {}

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
		local row = CreateFrame("Frame", nil, tab)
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

		local checkbox = CreateFrame("CheckButton", nil, row, template)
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
		checkbox:SetScript("OnEnter", function() end)

		checkbox:SetScript("OnClick", function(self)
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
		local label = row:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontHighlight")
		label:SetPoint("LEFT", checkbox, "RIGHT", 5, 0)
		label:SetWidth(200) -- Increased width for German text
		label:SetJustifyH("LEFT")
		label:SetText(actionName)
		label:SetWordWrap(false)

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
			modDropdown:SetScript("OnSizeChanged", nil)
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
			btnDropdown:SetScript("OnSizeChanged", nil)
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

		local autoRaidAssistContainer = CreateFrame("Frame", nil, tab)
		autoRaidAssistContainer:SetPoint("LEFT", 0, 0)
		autoRaidAssistContainer:SetPoint("RIGHT", 0, 0)
		autoRaidAssistContainer:SetHeight(AutoRaidAssist:GetSettingsPageHeight())
		local handle = AutoRaidAssist:RenderSettingsPage(autoRaidAssistContainer, { variant = "legacy" })
		if IsLegacyReviewActive() and handle then
			autoRaidAssistContainer.BFL_ReviewChildren = handle.guideRows
		end
		table.insert(allFrames, autoRaidAssistContainer)
	end

	-- Anchor
	Components:AnchorChain(allFrames, -5)

	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
end

-- ========================================
-- WHO Tab
-- ========================================
function Settings:RefreshWhoTab()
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
	if tab.components then
		for _, component in ipairs(tab.components) do
			if component.Hide then
				component:Hide()
			end
		end
	end
	tab.components = {}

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
				WhoFrameModule:UpdateResponsiveLayout()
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
	Components:AnchorChain(allFrames, -5)

	tab.components = allFrames
	NotifyLegacyReviewTabBuilt(tab)
end

return Settings
