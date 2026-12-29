local _, namespace = ...
local BFL = namespace.BFL
local Settings = BFL:GetModule("Settings")
local L = BFL.L or BFL_L
local UI = BFL.UI.CONSTANTS
local Components = BFL.SettingsComponents
local SafeResetVerticalScroll = Settings.internals.SafeResetVerticalScroll

local function GetDB()
	return BFL:GetModule("DB")
end

local function GetGroups()
	return BFL:GetModule("Groups")
end

local function UpdateLegacySettingsScrollbar(frame)
	Settings:UpdateLegacySettingsScrollbar(frame)
end

local settingsFrame = nil
local currentTab = 1
local groupButtons = {}
local categoryButtons = {} -- Store vertical category buttons
local DELETE_ICON_FALLBACK = "Interface\\AddOns\\BetterFriendlist\\Icons\\trash-2"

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
	elseif BFL.IsClassic and BetterFriendsFrame and frameSettings.db then
		frameSettings:AnchorClassicSettings(settingsFrame, BetterFriendsFrame)
	elseif BetterFriendsFrame then
		settingsFrame:ClearAllPoints()
		settingsFrame:SetPoint("TOPLEFT", BetterFriendsFrame, "TOPRIGHT", 5, 0)
	end
end

-- Open the settings based on the legacy XML window, including old tab links.
function Settings:ShowLoadedSettings(review, categoryID, focusSection)
	if not review and not self.tabsLoaded then return end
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

function Settings:NotifyLegacyReviewTabBuilt(tab)
	local review = BFL:GetModule("LegacySettingsReview")
	if review and review.active then
		local page = tab.BFL_BuiltSettingsPage
		if not tab.BFL_ShowingTablePage and (not page or page.components ~= tab.components) then
			local friendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
			tab.BFL_BuiltSettingsPage = {
				components = tab.components,
				version = BFL.SettingsVersion,
				locale = BFL.ConfiguredLocale,
				theme = BFL.GetEffectiveTheme and BFL:GetEffectiveTheme(),
				style = friendsUI and friendsUI.GetEffectiveStyle and friendsUI:GetEffectiveStyle(),
				builderKind = tab.bflBuilderKind,
				builderCreate = tab.bflFilterSortCreate,
				mainFrameControls = tab.BFL_MainFrameControls,
			}
		end
		review:OnBuilt(tab)
	end
end

local SETTINGS_PAGES = {
	{ "GeneralTab", "RefreshGeneralTab" },
	{ "FontsTab", "RefreshFontsTab" },
	{ "GroupsTab", "RefreshGroupsTab" },
	{ "AdvancedTab", "RefreshAdvancedTab" },
	{ "BrokerTab", "RefreshBrokerTab" },
	{ "GlobalSyncTab", "RefreshGlobalSyncTab" },
	{ "StreamerTab", "RefreshStreamerTab" },
	{ "RaidTab", "RefreshRaidTab" },
	{ "WhoTab", "RefreshWhoTab" },
	{ "ThemeTab", "RefreshThemeTab" },
	{ "FilterSortTab", "RefreshFilterSortTab" },
	{ "GuildTab", "RefreshGuildTab" },
	{ "FriendTagsTab", "RefreshFriendTagsTab" },
	{ "ContactMemoryTab", "RefreshContactMemoryTab" },
	{ "FriendTabsTab", "RefreshFriendTabsTab" },
}

function Settings:ShowCategoryControls(tab, refresh)
	tab:Show()
	local review = BFL:GetModule("LegacySettingsReview")
	local page = tab.BFL_BuiltSettingsPage
	if review and review.active and review.route ~= "table" and page and page.components then
		local friendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
		local style = friendsUI and friendsUI.GetEffectiveStyle and friendsUI:GetEffectiveStyle()
		local theme = BFL.GetEffectiveTheme and BFL:GetEffectiveTheme()
		if page.version == BFL.SettingsVersion and page.locale == BFL.ConfiguredLocale
			and page.style == style and page.theme == theme
			and page.builderKind == tab.bflBuilderKind and page.builderCreate == tab.bflFilterSortCreate then
			if tab.BFL_ShowingTablePage then
				HideComponentList(tab)
				tab.BFL_ShowingTablePage = nil
				tab.components = page.components
				tab.BFL_MainFrameControls = page.mainFrameControls
			end
			if page.components == tab.components then
				if review.route == "layout" then self:RefreshMainFrameControls() end
				self:NotifyLegacyReviewTabBuilt(tab)
				return
			end
		end
	end
	if refresh then return refresh(self) end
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
		for _, page in ipairs(SETTINGS_PAGES) do
			local tab = content[page[1]]
			if tab then tab:Hide() end
		end

		local page = SETTINGS_PAGES[categoryID]
		local tab = page and content[page[1]]
		local tablePage = tab and self:ShowCategoryControls(tab, self[page[2]])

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
	DB:ResetToastSettings()
	BFL:GetModule("Notifications"):ApplySettings()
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
		local group = Groups and Groups:GetHeaderStyle(groupId)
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
		local group = Groups:GetHeaderStyle(groupId)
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
		local group = Groups:GetHeaderStyle(groupId)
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
		local group = Groups and Groups:GetHeaderStyle(groupId)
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
		local group = Groups:GetHeaderStyle(groupId)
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
		local group = Groups:GetHeaderStyle(groupId)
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
		local group = Groups:GetHeaderStyle(groupId)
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
		local group = Groups:GetHeaderStyle(groupId)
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
		button2 = L.DIALOG_MIGRATE_BTN3, -- Escape and dismissal always cancel.
		button3 = L.DIALOG_MIGRATE_BTN2,
		OnAccept = function()
			Settings:MigrateFriendGroups(false, true)
			local Wizard = BFL:GetWindow("NoteCleanupWizard")
			if Wizard then
				Wizard:Show()
			end
		end,
		OnAlt = function()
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

function Settings:GetLegacyFrame()
	return settingsFrame
end

function Settings:GetCurrentCategory()
	return currentTab
end

Settings.internals.GetAccentColor = GetAccentColor
Settings.internals.HideComponentList = HideComponentList
Settings.internals.IsTabAvailableForClient = IsTabAvailableForClient
Settings.internals.TAB_DEFINITIONS = TAB_DEFINITIONS
Settings.internals.UsesThemeIconAccent = UsesThemeIconAccent
