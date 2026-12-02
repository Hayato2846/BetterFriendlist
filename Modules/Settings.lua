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
	if not (settingsFrame and settingsFrame:IsShown()) then
		return
	end
	local frameSettings = BFL:GetModule("FrameSettings")
	if frameSettings:ApplySettingsWindowAttachment(settingsFrame) then return end
	local FriendsUI = BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.AnchorAuxiliaryWindow then
		FriendsUI:AnchorAuxiliaryWindow(settingsFrame, 0, true)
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
	BFL:LoadOnDemandAddOn(BFL.OPTIONS_ADDON)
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
			local Wizard = BFL:GetWindow("NoteCleanupWizard")
			if Wizard then
				Wizard:Show()
			end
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
				local Wizard = BFL:GetWindow("NoteCleanupWizard")
				if Wizard then Wizard:Show() end
			end,
			timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		}
		StaticPopup_Show("BETTERFRIENDLIST_SYNC_GROUPS_DISABLE")
	end
end

function Settings:GetLegacyFrame()
	return settingsFrame
end

function Settings:GetCurrentCategory()
	return currentTab
end

-- The tab builders live in BetterFriendlist_Options. Until it loads no tab or
-- filter editor exists, so refreshing or clearing them has nothing to do.
local function NoOp() end
for _, method in ipairs({
	"ClearFilterSortPreview",
	"HideFilterSortEditorPanel",
	"RefreshAdvancedTab",
	"RefreshFriendTagsTab",
	"RefreshGeneralTab",
	"RefreshGlobalSyncTab",
	"RefreshGroupsTab",
	"RefreshGuildTab",
	"RefreshThemeTab",
}) do
	Settings[method] = NoOp
end

-- File locals shared with the tab builders in BetterFriendlist_Options.
Settings.internals = {
	ApplyThemeSettingsChanged = ApplyThemeSettingsChanged,
	GetAccentColor = GetAccentColor,
	HideComponentList = HideComponentList,
	IsDarkSkinThemeValue = IsDarkSkinThemeValue,
	IsTabAvailableForClient = IsTabAvailableForClient,
	SafeResetVerticalScroll = SafeResetVerticalScroll,
	TAB_DEFINITIONS = TAB_DEFINITIONS,
	UsesThemeIconAccent = UsesThemeIconAccent,
}

return Settings
