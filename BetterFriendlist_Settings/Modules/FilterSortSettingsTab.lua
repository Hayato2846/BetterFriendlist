-- QuickFilter and sorter editor controls. FilterSortEditor owns the drafts and saved entries.
local _, BFL = ...
local L = BFL.L or BFL_L
local Components = BFL.SettingsComponents
local Settings = BFL:GetModule("Settings")
local Drafts = Settings.QuickFilterDrafts
local internals = Settings.internals
local BeginControlBuild = internals.BeginControlBuild
local BindBuildScript = internals.BindBuildScript
local BuildFrame = internals.BuildFrame
local BuildRegion = internals.BuildRegion
local FinishControlBuild = internals.FinishControlBuild
local GetAccentColor = internals.GetAccentColor
local GetDB = internals.GetDB
local HideComponentList = internals.HideComponentList
local IsLegacyReviewActive = internals.IsLegacyReviewActive
local LegacyOrderOptions = internals.LegacyOrderOptions
local SafeResetVerticalScroll = internals.SafeResetVerticalScroll

local EDITOR_WIDTH = 470
local EDITOR_CONTENT_WIDTH = 420
local EDITOR_SIDE_PADDING = 18
local EDITOR_FORM_LABEL_WIDTH = 86

local function ApplyBuilderButtonStyle(button, state)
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

local function ApplyBuilderPanelStyle(frame, bg, border)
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

local function ApplyBuilderRowStyle(row, state)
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
	ApplyBuilderPanelStyle(row, bg, border)
	if row.bg then
		row.bg:Hide()
	end
	return true
end

local function GetStackHeight(frames, startY)
	local height = math.abs(startY or 0) + 24
	for _, frame in ipairs(frames or {}) do
		if frame and frame.GetHeight then
			height = height + (frame:GetHeight() or 0) + 10
		end
	end
	return height
end

local function GetBuilderButtonTemplate(parent)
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

local function CreateSmallButton(parent, text, width, onClick)
	local template = GetBuilderButtonTemplate(parent)
	local useBuilderSkin = template == "BackdropTemplate"
	local button = BuildFrame("builder-button.button", "Button", nil, parent, template)
	button:SetSize(width or 64, 22)
	button.BFL_SettingsCenterBuilderSkin = useBuilderSkin
	if useBuilderSkin then
		button.Text = BuildRegion("builder-button.button.Text", button, "FontString", nil, "OVERLAY", "BetterFriendlistFontNormalSmall")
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
		ApplyBuilderButtonStyle(button)
	end
	if onClick then
		BindBuildScript(button, "OnClick", onClick)
	end
	if useBuilderSkin then
		BindBuildScript(button, "OnEnter", function(self)
			if self:IsEnabled() then
				ApplyBuilderButtonStyle(self, "hover")
			end
		end)
		BindBuildScript(button, "OnLeave", function(self)
			ApplyBuilderButtonStyle(self, self:IsEnabled() and (self.bflSelected and "selected" or nil) or "disabled")
		end)
		BindBuildScript(button, "OnEnable", function(self)
			ApplyBuilderButtonStyle(self, self.bflSelected and "selected" or nil)
		end)
		BindBuildScript(button, "OnDisable", function(self)
			ApplyBuilderButtonStyle(self, "disabled")
		end)
	end
	return button
end

local function CreateEditorRow(parent, role, height, leftOffset, rightOffset)
	local template = not parent.BFL_ModernReviewBuilder and not parent.BFL_FlatBuilder and BackdropTemplateMixin and "BackdropTemplate" or nil
	local row = BuildFrame(role, "Frame", nil, parent, template)
	row:SetHeight(height or 30)
	row:SetPoint("LEFT", leftOffset or EDITOR_SIDE_PADDING, 0)
	row:SetPoint("RIGHT", -(rightOffset or EDITOR_SIDE_PADDING), 0)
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

local function CreateEditorFormRow(parent, role, labelText, height)
	local row = CreateEditorRow(parent, role, height or 42)
	local label = BuildRegion("builder-row.label", row, "FontString", nil, "OVERLAY", "BetterFriendlistFontHighlightSmall")
	label:SetPoint("LEFT", 10, 0)
	label:SetWidth(EDITOR_FORM_LABEL_WIDTH)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false)
	label:SetText(labelText or "")
	return row, label
end

local bflFilterSortDropdownCounter = 0

local function GetOptionLabel(entries, value)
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

local function CreateInlineDropdown(parent, entries, selectedValue, onSelectionCallback, width)
	width = width or 120
	entries = entries or { labels = {}, values = {} }
	local labels = entries.labels or {}
	local values = entries.values or {}
	local dropdown

	local function UpdateText(value)
		local text = GetOptionLabel(entries, value)
		BFL.SetDropdownText(dropdown, text)
	end

	dropdown = Components and Components.CreateModernDropdown
		and Components:CreateModernDropdown(parent, width, "BetterFriendlistFontHighlightSmall")
		or nil
	if not dropdown then
		dropdown = BuildFrame("filter-legacy-dropdown", "Frame", nil, parent, nil, function()
			bflFilterSortDropdownCounter = bflFilterSortDropdownCounter + 1
			local name = "BFLFilterSortDropdown" .. bflFilterSortDropdownCounter
			if BFL.CreateDropdown then
				return BFL.CreateDropdown(parent, name, math.max(40, width - 30), { forceLegacy = true })
			end
			return CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate")
		end)
		if Components.TrackBuiltDropdown then Components:TrackBuiltDropdown(dropdown) end
		dropdown:SetSize(width + 24, 24)

		BFL.InitializeDropdown(dropdown, {
			labels = labels,
			values = values,
			getSelectionText = function(value)
				return GetOptionLabel(entries, value)
			end,
		}, function(value)
			return selectedValue == value
		end, function(value)
			selectedValue = value
			UpdateText(value)
			if onSelectionCallback then onSelectionCallback(value) end
		end)
		BFL.SetDropdownWidth(dropdown, math.max(40, width - 30))
		BFL.JustifyDropdownText(dropdown, "LEFT")
	else
		BFL.InitializeDropdown(dropdown, {
			labels = labels,
			values = values,
			getSelectionText = function(value)
				return GetOptionLabel(entries, value)
			end,
		}, function(value)
			return selectedValue == value
		end, function(value)
			selectedValue = value
			UpdateText(value)
			if onSelectionCallback then onSelectionCallback(value) end
		end, 300)
	end

	if IsLegacyReviewActive() then
		dropdown.BFL_ComparisonChoices = entries
		dropdown.BFL_ComparisonIsSelected = function(value) return value == selectedValue end
	end
	UpdateText(selectedValue)
	return dropdown
end

local function CreateOptions(labels, values)
	return { labels = labels, values = values }
end

local function GetOperatorLabel(operator)
	local key = "FILTER_BUILDER_OP_" .. tostring(operator or ""):upper()
	return L[key] or tostring(operator or "")
end

local function BuildOperatorOptions(operators)
	local labels = {}
	local values = {}
	for _, operator in ipairs(operators or {}) do
		table.insert(labels, GetOperatorLabel(operator))
		table.insert(values, operator)
	end
	return CreateOptions(labels, values)
end

local function BuildCatalogOptions(catalog, getLabel)
	local labels = {}
	local values = {}
	for _, field in ipairs(catalog or {}) do
		table.insert(labels, getLabel(field))
		table.insert(values, field.id)
	end
	return CreateOptions(labels, values)
end

local function GetSorterFieldDefaultDirection(fieldDef)
	return (fieldDef and fieldDef.defaultDirection) or "asc"
end

function Settings:EnsureFilterSortEditorPanel(reviewTab)
	local settingsFrame = Settings:GetLegacyFrame()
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
			frame.Content:SetWidth(math.max(320, (parentFrame:GetWidth() or EDITOR_CONTENT_WIDTH) - 28))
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
			ApplyBuilderPanelStyle(frame, { 0.010, 0.010, 0.009, 0.58 }, { 0.50, 0.36, 0.10, 0.62 })
		end
		return frame
	end

	local frame = self.filterSortEditorFrame
	if not frame then
		frame = CreateFrame("Frame", "BetterFriendlistFilterSortEditorFrame", anchorFrame, "ButtonFrameTemplate")
		frame:SetWidth(EDITOR_WIDTH)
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
		frame.Content:SetSize(EDITOR_CONTENT_WIDTH, 500)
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
	frame:SetWidth(EDITOR_WIDTH)
	if frame.Content then
		frame.Content:SetWidth(EDITOR_CONTENT_WIDTH)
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
		local height = GetStackHeight(frames, -5)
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

local function OpenFilterDraft(settings, tab, templateId, existing)
	tab.bflBuilderKind, settings.filterSortBuilderKind = "filter", "filter"
	if existing then tab.bflSelectedFilterId = templateId end
	Drafts:Start(tab, templateId, existing)
	tab.bflFilterSortCreate = nil
	local review = IsLegacyReviewActive() and BFL:GetModule("LegacySettingsReview")
	if review and review.route == "filters" then review:ResetScroll() end
	settings:RefreshFilterSortTab()
	settings:RequestFilterSortLayout()
	if review and review.route == "filters" then review:QueueSample() end
end

function Settings:OpenSmartGroupFilter(id)
	if not BetterFriendlistDB or not BetterFriendlistDB.enableBetaFeatures or type(id) ~= "string"
		or not Drafts:IsSmartGroup(id) then return false end
	-- A group can remain visible when its QuickFilter is hidden from the menu.
	local entry = BFL:GetModule("FilterSortRegistry"):ResolveQuickFilter(id, false)
	if not entry or not entry.isCustom or entry.id ~= id then return false end
	self:ShowLegacy(BFL.LegacySettingsCatalog.pages.filters[1])
	local tab = self:GetFilterSortTabHost()
	if not tab then return false end
	OpenFilterDraft(self, tab, id, true)
	local draft = self:GetQuickFilterDraft()
	return draft ~= nil and draft.id == id
end

function Settings:ShowFilterSortCreateDialog(kind, templateId)
	kind = kind == "sorter" and "sorter" or "filter"
	local tab = self:GetFilterSortTabHost()
	if not tab then
		return
	end

	if kind == "filter" then
		if not BetterFriendlistDB or not BetterFriendlistDB.enableBetaFeatures then return end
		return OpenFilterDraft(self, tab, templateId, false)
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
	local tab = self:GetFilterSortTabHost()
	if tab then tab.BFL_BuiltSettingsPage = nil end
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
	Registry:EnsureDB()

	HideComponentList(tab)
	tab.bflBuilderKind = tab.bflBuilderKind or self.filterSortBuilderKind or "filter"

	local selectedKind = tab.bflBuilderKind
	local session = selectedKind == "filter" and BetterFriendlistDB and BetterFriendlistDB.enableBetaFeatures and Drafts:Session(tab)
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
	local sortFieldById = {}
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
	local draft, draftContext
	if session and editorContent and tab.bflFilterSortCreate and tab.bflFilterSortCreate.kind == "filter" then
		Drafts:Start(tab, tab.bflFilterSortCreate.templateId)
		tab.bflFilterSortCreate = nil
	elseif session and isSettingsCenterEditor and not session.active and db.customQuickFilters[selectedId] then
		Drafts:Start(tab, selectedId, true)
	end
	if session and session.active and editorContent then
		draft, draftContext = Drafts:Build(tab, filterFields, allEntries)
	end
	if isSettingsCenterOverview then
		self:HideFilterSortEditorPanel()
	end
	if editorPanel then
		self:ClearFilterSortEditorPanel(editorPanel)
		editorPanel:Show()
	end
	BeginControlBuild(tab)
	if editorContent then BeginControlBuild(editorContent) end

	local function Refresh(revealID)
		self:RefreshFilterSortTab()
		self:RequestFilterSortLayout()
		if not inlineReview then return end
		review:QueueSample()
		-- A new filter follows all presets. Keep the saved row or its
		-- confirmation in view even when Settings has a short viewport.
		if type(revealID) == "string" then
			for _, frame in ipairs(tab.components) do
				if frame.entryId == revealID then
					review:Focus(frame.bflDeleteWarning or frame)
					break
				end
			end
		end
	end

	local function ConfirmSorterRemoval(entry)
		local id = entry.id
		local original = db.customSorters and db.customSorters[id]
		if not original then return end
		StaticPopupDialogs.BFL_REMOVE_SORTER = StaticPopupDialogs.BFL_REMOVE_SORTER or {
			text = L.QF_SORTER_DELETE, button1 = L.FILTER_BUILDER_DELETE, button2 = L.BUTTON_CANCEL,
			timeout = 0, whileDead = true, hideOnEscape = true,
			OnAccept = function(_, remove) remove() end,
		}
		local name = original.name
		StaticPopup_Show("BFL_REMOVE_SORTER", name, nil, function()
			if not BetterFriendlistDB.enableBetaFeatures or BetterFriendlistDB.customSorters[id] ~= original or original.name ~= name then return end
			Registry:DeleteCustomSorter(id)
			if tab.bflSelectedSorterId == id then tab.bflSelectedSorterId = nil end
			if tab:IsShown() then Refresh() end
		end)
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
			if session and db.customQuickFilters[id] then
				Drafts:Start(tab, id, true)
				if inlineReview then review:ResetScroll() end
			elseif session then
				Drafts:Close(tab)
			end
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

	local sortFieldOptions = BuildCatalogOptions(sortFields, GetFieldLabel)
	local directionOptions = CreateOptions({
		L.FILTER_BUILDER_DIRECTION_ASC or "ASC",
		L.FILTER_BUILDER_DIRECTION_DESC or "DESC",
	}, { "asc", "desc" })
	local emptyOptions = CreateOptions({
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
	local rowPools = listParent.BFL_FilterSortEntryRows
	if not rowPools then
		rowPools = {}
		listParent.BFL_FilterSortEntryRows = rowPools
	end
	local rowStyle = isSettingsCenterInline and "inline" or modernReview and "modern" or inlineReview and "review" or "default"
	local entryRows = rowPools[rowStyle]
	if not entryRows then
		entryRows = {}
		rowPools[rowStyle] = entryRows
	end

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
		if isSettingsCenterInline and ApplyBuilderRowStyle(row, isHover and "hover" or (row.entryId == selectedId and "selected" or nil)) then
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
		local row = BuildFrame("filter-mode.row", "Frame", nil, listParent, isSettingsCenterInline and "BackdropTemplate" or nil)
		row:SetHeight(isSettingsCenterInline and 44 or (inlineReview and 39 or 28))
		row:SetPoint("LEFT", isSettingsCenterInline and 14 or 20, 0)
		row:SetPoint("RIGHT", isSettingsCenterInline and -14 or -20, 0)
		if isSettingsCenterInline then
			ApplyBuilderPanelStyle(row, { 0.014, 0.012, 0.010, 0.58 }, { 0.32, 0.24, 0.08, 0.52 })
		end

		local function CreateModeButton(text, width, active, onClick)
			if not inlineReview then
				return CreateSmallButton(row, text, width, onClick)
			end
			local button = BuildFrame("filter-mode.button", "Button", nil, row, "PanelTopTabButtonTemplate")
			button:SetText(text)
			PanelTemplates_TabResize(button, 24, nil, width)
			button:SetHeight(28)
			BindBuildScript(button, "OnClick", onClick)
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
			ApplyBuilderButtonStyle(filterButton, filterButton.bflSelected and "selected" or nil)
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
			ApplyBuilderButtonStyle(sorterButton, sorterButton.bflSelected and "selected" or nil)
		elseif not inlineReview then
			sorterButton:SetEnabled(selectedKind ~= "sorter")
		end

		local createButton = CreateSmallButton(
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
			local flags = selectedKind == "filter" and BFL:GetModule("SettingsNewFlags")
			local reserve = flags and flags:IsUnread("quickFilterEditor") and 42 or 0
			createButton:SetPoint("BOTTOMRIGHT", -reserve, 1)
			GuideSlot(row, filterButton, filterButton:GetText(), "show-filters", "SETTINGS_GUIDE_FILTER_MODES")
			GuideSlot(row, sorterButton, sorterButton:GetText(), "show-sorters", "SETTINGS_GUIDE_FILTER_MODES")
			GuideSlot(row, createButton, createButton:GetText(), "new-" .. selectedKind, selectedKind == "filter" and "QF_SMART_HELP" or "SETTINGS_COMPARE_EDITOR_NEW")
		else
			createButton:SetPoint("RIGHT", isSettingsCenterInline and -12 or 0, 0)
		end
		table.insert(listFrames, row)
	end

	local function CreateEntryRow()
		local row = CreateFrame("Button", nil, listParent, isSettingsCenterInline and "BackdropTemplate" or nil)
		row.BFL_DarkNoButtonChrome = inlineReview or nil
		row:SetHeight(isSettingsCenterInline and 38 or 34)
		row:EnableMouse(true)
		row:RegisterForClicks("LeftButtonUp")
		row:RegisterForDrag("LeftButton")
		if not isSettingsCenterInline then
			row.bg = row:CreateTexture(nil, "BACKGROUND")
			row.bg:SetAllPoints()
		end
		row.dragHandle = row:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
		row.dragHandle:SetPoint("LEFT", isSettingsCenterInline and 10 or 5, 0)
		row.dragHandle:SetText(":::")
		row.dragHandle:SetTextColor(isSettingsCenterInline and 1 or 0.5, isSettingsCenterInline and 0.82 or 0.5, isSettingsCenterInline and 0 or 0.5, isSettingsCenterInline and 0.72 or 1)

		row.orderText = row:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
		row.orderText:SetPoint("LEFT", row.dragHandle, "RIGHT", 5, 0)
		row.orderText:SetWidth(24)
		row.orderText:SetJustifyH("RIGHT")
		row.orderText:SetTextColor(0.7, 0.7, 0.7)

		local check = CreateFrame("CheckButton", nil, row, BFL.IsClassic and "InterfaceOptionsCheckButtonTemplate" or "SettingsCheckboxTemplate")
		check:SetSize(24, 24)
		check:SetPoint("LEFT", row.orderText, "RIGHT", 8, 0)

		local iconButton = CreateFrame("Button", nil, row)
		iconButton.BFL_DarkNoButtonChrome = inlineReview or nil
		iconButton:SetSize(24, 24)
		iconButton:SetPoint("LEFT", check, "RIGHT", 4, 0)
		-- Registry icons can be native atlases, file IDs or user texture paths.
		-- Share menu markup so branding, fallbacks and theme tints stay identical.
		iconButton.icon = iconButton:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontNormal")
		iconButton.icon:SetPoint("CENTER")
		iconButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")

		local name = row:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlightSmall")
		name:SetPoint("LEFT", iconButton, "RIGHT", 8, 0)
		name:SetPoint("RIGHT", row, "RIGHT", -130, 0)
		name:SetJustifyH("LEFT")
		name:SetWordWrap(true)

		local copy = CreateSmallButton(row, "", 48)
		local delete = CreateSmallButton(row, "", 58)
		delete:SetPoint("RIGHT", row, "RIGHT", -8, 0)
		copy:SetPoint("RIGHT", delete, "LEFT", -4, 0)
		name:SetPoint("RIGHT", copy, "LEFT", -8, 0)
		row.bflCheck, row.bflIconButton, row.bflName = check, iconButton, name
		row.bflCopy, row.bflDelete = copy, delete
		return row
	end

	local function AddEntryRow(entry, orderIndex)
		local row = entryRows[orderIndex]
		if not row then
			row = CreateEntryRow()
			entryRows[orderIndex] = row
		end
		row:ClearAllPoints()
		row:SetPoint("LEFT", isSettingsCenterInline and 14 or 20, 0)
		row:SetPoint("RIGHT", isSettingsCenterInline and -14 or -20, 0)
		row.entryId, row.orderIndex = entry.id, orderIndex
		local check, iconButton, name = row.bflCheck, row.bflIconButton, row.bflName
		local copy, delete = row.bflCopy, row.bflDelete
		row.orderText:SetText(orderIndex)
		check:SetChecked(entry.visible ~= false)
		iconButton.icon:SetText(Registry:FormatIcon(entry.icon, 24))
		local confirming = session and session.confirmDelete == entry.id
		local smart = session and entry.isCustom and Drafts:IsSmartGroup(entry.id)
		-- The status uses its own line so the filter name keeps its full width.
		if smart and not row.bflSmartGroup then
			local status = row:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormalSmall")
			status:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
			status:SetPoint("TOPRIGHT", name, "BOTTOMRIGHT", 0, -2)
			status:SetJustifyH("LEFT")
			status:SetWordWrap(false)
			row.bflSmartGroup = status
		end
		if row.bflSmartGroup then
			row:SetHeight(smart and 44 or isSettingsCenterInline and 38 or 34)
			name:SetPoint("LEFT", iconButton, "RIGHT", 8, smart and 8 or 0)
			name:SetPoint("RIGHT", copy, "LEFT", -8, smart and 8 or 0)
			if smart then
				row.bflSmartGroup:SetText(L.QF_SMART_GROUP)
				row.bflSmartGroup:Show()
			else
				row.bflSmartGroup:Hide()
			end
		end
		copy:SetText(confirming and L.BUTTON_CANCEL or L.FILTER_BUILDER_DUPLICATE or "Copy")
		delete:SetText(confirming and L.QF_CONFIRM or entry.isCustom and (L.FILTER_BUILDER_DELETE or "Delete") or (L.FILTER_BUILDER_RESET or "Reset"))
		SetEntryRowBackground(row, false)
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

		check:SetScript("OnClick", function(self)
			if selectedKind == "filter" then
				Registry:SetQuickFilterVisibility(entry.id, self:GetChecked())
				if session and session.drafts[entry.id] then session.drafts[entry.id].visible = self:GetChecked() == true end
			else
				Registry:SetSorterVisibility(entry.id, self:GetChecked())
			end
			Refresh()
		end)
		iconButton:SetScript("OnClick", function()
			SelectEntry(selectedKind, entry.id)
		end)
		local pending = session and session.drafts[entry.id]
		local displayName = (pending and pending.dirty and "* " or "") .. entry.name
		if confirming then
			displayName = "|cffffaa66" .. entry.name .. "?|r"
		elseif not entry.isCustom then
			local separator = inlineReview and "\n" or " "
			displayName = displayName .. separator .. "|cffaaaaaa(" .. (L.QF_BUILTIN or "Built-in") .. ")|r"
		end
		name:SetWordWrap(not smart)
		name:SetMaxLines(smart and 1 or 2)
		name:SetHeight(smart and 14 or 28)
		name:SetText((selectedId == entry.id and "|cffffffff" or "") .. displayName)

		copy:SetScript("OnClick", function()
			if confirming then session.confirmDelete = nil; Refresh(); return end
			if not OpenEntryEditor(selectedKind, nil, entry.id) then
				self:ShowFilterSortCreateDialog(selectedKind, entry.id)
			end
		end)
		delete:SetScript("OnClick", function()
			if entry.isCustom then
				if selectedKind == "filter" then
					if not session or not BetterFriendlistDB.enableBetaFeatures or session.source ~= BetterFriendlistDB.customQuickFilters then return end
					if not confirming or session.confirmDelete ~= entry.id or smart ~= Drafts:IsSmartGroup(entry.id) then
						session.confirmDelete = entry.id
						Refresh(entry.id)
						return
					end
					session.drafts[entry.id], session.confirmDelete = nil, nil
					Registry:DeleteCustomQuickFilter(entry.id)
					tab.bflSelectedFilterId = nil
				else
					return ConfirmSorterRemoval(entry)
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
		if inlineReview then
			local identity = selectedKind .. "/" .. entry.id
			row.BFL_SettingIdentity = identity
			row.BFL_SearchLabels = { entry.name, entry.name, copy:GetText(), delete:GetText() }
			row.BFL_SettingSlotCount = 4
			row.BFL_SettingSlotRects = { check, name, copy, delete }
			row.BFL_SettingsExactSlots = true
			row.BFL_SettingDescriptions = { false, entry.description, confirming and L.SETTINGS_COMPARE_EDITOR_CANCEL or L.SETTINGS_COMPARE_FILTER_COPY,
				smart and L.QF_SMART_REMOVE or confirming and L.QF_REMOVE or entry.isCustom and L.SETTINGS_COMPARE_FILTER_REMOVE or L.SETTINGS_COMPARE_FILTER_RESET }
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
							ApplyBuilderRowStyle(otherItem, "target")
						else
							SetEntryRowBackground(otherItem, BFL:IsRegionMouseOver(otherItem))
						end
					end
				end
			end)
		end)

		local function StopDrag(selfRow)
			if draggingEntryRow ~= selfRow then return end
			local ghost = BFL:GetDragGhost()
			ghost:Hide()
			ghost:SetScript("OnUpdate", nil)
			ghost:ClearAllPoints()
			draggingEntryRow = nil
			selfRow:SetAlpha(1.0)
			selfRow:SetScript("OnUpdate", nil)
			selfRow.bflLastDragStop = GetTime()
		end
		row:SetScript("OnHide", StopDrag)
		row:SetScript("OnDragStop", function(selfRow)
			if draggingEntryRow ~= selfRow then return end
			StopDrag(selfRow)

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

		row:Show()
		table.insert(entryListItems, row)
		table.insert(listFrames, row)
		row.bflDeleteWarning = nil
		if confirming and smart then
			local warning = Components:CreateLabel(listParent, "|cffffaa66" .. L.QF_SMART_REMOVE .. "|r", true)
			warning:SetHeight(math.max(38, warning:GetStringHeight() + 6))
			row.bflDeleteWarning = warning
			table.insert(listFrames, warning)
		end
	end

	local function AddEditorNavigationRow()
		local row = BuildFrame("filter-editor.row", "Frame", nil, tab, "BackdropTemplate")
		row:SetHeight(44)
		row:SetPoint("LEFT", 14, 0)
		row:SetPoint("RIGHT", -14, 0)
		ApplyBuilderPanelStyle(row, { 0.014, 0.012, 0.010, 0.58 }, { 0.32, 0.24, 0.08, 0.52 })

		local backButton = CreateSmallButton(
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

		local hint = BuildRegion("filter-editor.hint", row, "FontString", nil, "OVERLAY", "BetterFriendlistFontDisableSmall")
		hint:SetPoint("LEFT", backButton, "RIGHT", 12, 0)
		hint:SetPoint("RIGHT", row, "RIGHT", -12, 0)
		hint:SetJustifyH("LEFT")
		hint:SetWordWrap(false)
		hint:SetText(L.SETTINGS_CENTER_QUICKFILTER_MANAGER_HINT or "Return to the list to choose another entry.")

		table.insert(allFrames, row)
	end

	local function AddNameAndIconEditor(entry)
		local customTable = entry and entry.isCustom and db.customSorters and db.customSorters[entry.id]
		if not customTable then
			local row = CreateEditorRow(editorContent, "builtin-hint", 54)
			local label = BuildRegion("filter-editor.label", row, "FontString", nil, "OVERLAY", "BetterFriendlistFontHighlightSmall")
			label:SetPoint("LEFT", 12, 0)
			label:SetPoint("RIGHT", row, "RIGHT", -12, 0)
			label:SetJustifyH("LEFT")
			label:SetWordWrap(true)
			local guidance = L.FILTER_BUILDER_BUILTIN_LOCKED
				or "Built-ins can be shown, hidden, reordered, or duplicated. Duplicate one to edit its rules."
			label:SetText(entry.description and (entry.description .. "\n\n" .. guidance) or guidance)
			label:SetWidth(math.max(160, editorContent:GetWidth() - 2 * EDITOR_SIDE_PADDING - 24))
			row:SetHeight(math.max(54, label:GetStringHeight() + 16))
			table.insert(editorFrames, row)
			return nil
		end

		local nameRow, nameLabel = CreateEditorFormRow(editorContent, "editor-name", L.FILTER_BUILDER_NAME or "Name")
		local nameBox = BuildFrame("filter-editor.nameBox", "EditBox", nil, nameRow, "InputBoxTemplate")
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
			Registry:UpdateCustomSorter(entry.id, { name = value })
			Refresh()
		end
		BindBuildScript(nameBox, "OnEnterPressed", function(selfBox)
			selfBox:ClearFocus()
		end)
		BindBuildScript(nameBox, "OnEditFocusLost", SaveName)
		if inlineReview then
			nameRow.Input = nameBox
			nameRow.BFL_SearchLabels = { L.FILTER_BUILDER_NAME }
			nameRow.BFL_Comparison = { {
				"name", outcome = "filterMenu", entry = entry, identity = entry.id .. "/name",
				help = "SETTINGS_COMPARE_FILTER_NAME", examples = { L.SETTINGS_LEGACY_SAMPLE_ZONE, L.FILTER_BUILDER_FILTERS },
			} }
		end
		table.insert(editorFrames, nameRow)

		local iconRow = CreateEditorFormRow(editorContent, "editor-icon", L.FILTER_BUILDER_ICON or "Icon")
		local iconButton = CreateSmallButton(iconRow, BFL.FormatIcon(customTable.icon, 18) .. " " .. (L.ICON_SELECTOR_TITLE or "Select Icon"), 170, function(selfButton)
			if BFL.ShowIconSelector then
				BFL.ShowIconSelector(selfButton, customTable.icon, function(iconRef)
					Registry:UpdateCustomSorter(entry.id, { icon = iconRef })
					Refresh()
				end)
			end
		end)
		iconButton:SetPoint("RIGHT", iconRow, "RIGHT", -12, 0)
		if inlineReview then
			iconRow.BFL_SearchLabels = { L.FILTER_BUILDER_ICON }
			iconRow.BFL_Comparison = { {
				"icon", outcome = "filterMenu", entry = entry, identity = entry.id .. "/icon", icon = true,
				help = "SETTINGS_COMPARE_FILTER_ICON", read = function() return customTable.icon or entry.icon end,
				examples = { "Interface\\AddOns\\BetterFriendlist\\Icons\\filter-all",
					"Interface\\AddOns\\BetterFriendlist\\Icons\\sliders" },
			} }
		end
		table.insert(editorFrames, iconRow)
		return customTable
	end

	local function AddPreviewRow(entry)
		local row = CreateEditorRow(editorContent, "preview-row", 58)
		local isActive = self:IsFilterSortPreviewActive(selectedKind, entry.id)

		local label = BuildRegion("filter-editor.label", row, "FontString", nil, "OVERLAY", "BetterFriendlistFontHighlightSmall")
		label:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -11)
		label:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -11)
		label:SetJustifyH("LEFT")
		label:SetWordWrap(false)
		label:SetText(L.FILTER_BUILDER_PREVIEW_SORTER or "Preview selected sorter")

		local previewButton = CreateSmallButton(row, L.FILTER_BUILDER_PREVIEW_APPLY or "Preview", 92, function()
			self:ApplyFilterSortPreview(selectedKind, entry.id)
		end)

		if isActive then
			local stopButton = CreateSmallButton(row, L.FILTER_BUILDER_PREVIEW_STOP or "Stop Preview", 90, function()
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
		local row = CreateEditorRow(editorContent, "entry-actions", 42)
		local duplicateButton = CreateSmallButton(row, L.FILTER_BUILDER_DUPLICATE or "Copy", 90, function()
			self:ShowFilterSortCreateDialog(selectedKind, entry.id)
		end)
		duplicateButton:SetPoint("RIGHT", row, "RIGHT", -12, 0)

		local resetOrDeleteButton = CreateSmallButton(
			row,
			entry.isCustom and (L.FILTER_BUILDER_DELETE or "Delete") or (L.FILTER_BUILDER_RESET or "Reset"),
			90,
			function()
				if entry.isCustom then
					return ConfirmSorterRemoval(entry)
				else
					Registry:SetSorterVisibility(entry.id, true)
				end
				Refresh()
			end
		)
		resetOrDeleteButton:SetPoint("RIGHT", duplicateButton, "LEFT", -8, 0)
		table.insert(editorFrames, row)
	end

	local function AddCreateSorterEditor(templateId)
		local kind = "sorter"
		local entries = Registry:GetSorters(true)
		local selectedTemplate = templateId or "__blank"
		local templateEntry = selectedTemplate ~= "__blank"
			and Registry:ResolveSorter(selectedTemplate, false, Registry.FALLBACK_PRIMARY_SORT) or nil
		local iconRef = templateEntry and templateEntry.icon or "Interface\\AddOns\\BetterFriendlist\\Icons\\sliders"
		local defaultName = L.FILTER_BUILDER_NEW_SORTER or "Custom Sorter"
		local fallbackName = defaultName
		if templateEntry then
			defaultName = templateEntry.name .. " " .. (L.FILTER_BUILDER_COPY_SUFFIX or "Copy")
		end

		local nameRow, nameLabel = CreateEditorFormRow(editorContent, "create-name", L.FILTER_BUILDER_NAME or "Name")
		local nameBox = BuildFrame("filter-editor.nameBox", "EditBox", nil, nameRow, "InputBoxTemplate")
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

		local templateRow, templateLabel = CreateEditorFormRow(editorContent, "editor-template", L.FILTER_BUILDER_TEMPLATE or "Template")
		local templateDropdown =
			CreateInlineDropdown(templateRow, CreateOptions(templateLabels, templateValues), selectedTemplate, function(value)
				selectedTemplate = value
				local selectedEntry = value ~= "__blank"
					and Registry:ResolveSorter(value, false, Registry.FALLBACK_PRIMARY_SORT)
					or nil
				if selectedEntry then
					iconRef = selectedEntry.icon or iconRef
					nameBox:SetText(selectedEntry.name .. " " .. (L.FILTER_BUILDER_COPY_SUFFIX or "Copy"))
				else
					iconRef = "Interface\\AddOns\\BetterFriendlist\\Icons\\sliders"
					nameBox:SetText(fallbackName)
				end
				if editorPanel and editorPanel.iconButton then
					editorPanel.iconButton:SetText(BFL.FormatIcon(iconRef, 18) .. " " .. (L.ICON_SELECTOR_TITLE or "Select Icon"))
				end
			end, 230)
		templateDropdown:SetPoint("LEFT", templateLabel, "RIGHT", 12, 0)
		GuideSlot(templateRow, templateDropdown, L.FILTER_BUILDER_TEMPLATE, "draft/" .. kind .. "/template",
			"SETTINGS_COMPARE_EDITOR_TEMPLATE", {
				"template", control = templateDropdown, filterEditor = kind,
				read = function() return selectedTemplate end,
				patch = function(value)
					return Registry:GetSettingsTemplateRules(kind, value ~= "__blank" and value or nil)
				end,
			})
		table.insert(editorFrames, templateRow)

		local iconRow = CreateEditorFormRow(editorContent, "create-icon", L.FILTER_BUILDER_ICON or "Icon")
		local iconButton = CreateSmallButton(iconRow, BFL.FormatIcon(iconRef, 18) .. " " .. (L.ICON_SELECTOR_TITLE or "Select Icon"), 190, function(selfButton)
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
			readEntry = function() return { name = nameBox:GetText(), icon = iconRef } end,
			fallbackName = fallbackName,
			examples = { "Interface\\AddOns\\BetterFriendlist\\Icons\\filter-all", "Interface\\AddOns\\BetterFriendlist\\Icons\\sliders" },
		})
		if editorPanel then
			editorPanel.iconButton = iconButton
		end
		table.insert(editorFrames, iconRow)

		local actions = CreateEditorRow(editorContent, "create-actions", 42)
		local createButton = CreateSmallButton(actions, L.FILTER_BUILDER_CREATE or "Create", 100, function()
			local sourceId = selectedTemplate ~= "__blank" and selectedTemplate or nil
			local id = Registry:CreateCustomSorter(sourceId)
			if id then
				Registry:UpdateCustomSorter(id, { name = nameBox:GetText(), icon = iconRef })
				tab.bflSelectedSorterId = id
				tab.bflBuilderKind = kind
				self.filterSortBuilderKind = kind
				tab.bflFilterSortCreate = nil
				Refresh()
			end
		end)
		createButton:SetPoint("RIGHT", actions, "RIGHT", -12, 0)
		local cancelButton = CreateSmallButton(actions, L.BUTTON_CANCEL or "Cancel", 90, function()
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
			local row = CreateEditorRow(editorContent, "sort-step", 64)
			local fieldDef = sortFieldById[step.field] or sortFields[1]
			step.field = fieldDef.id
			local label = BuildRegion("filter-editor.label", row, "FontString", nil, "OVERLAY", "BetterFriendlistFontHighlightSmall")
			label:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -14)
			label:SetWidth(24)
			label:SetText(tostring(index) .. ".")
			local fieldDropdown = CreateInlineDropdown(row, sortFieldOptions, step.field, function(value)
				local nextField = sortFieldById[value] or sortFields[1]
				step.field = nextField.id
				step.direction = GetSorterFieldDefaultDirection(nextField)
				SaveSorter(sorter)
				Refresh()
			end, 126)
			fieldDropdown:SetPoint("LEFT", label, "RIGHT", 4, 0)
			local directionDropdown = CreateInlineDropdown(row, directionOptions, step.direction == "desc" and "desc" or "asc", function(value)
				step.direction = value == "desc" and "desc" or "asc"
				SaveSorter(sorter)
				Refresh()
			end, 64)
			directionDropdown:SetPoint("LEFT", fieldDropdown, "RIGHT", 6, 0)
			local emptyDropdown = CreateInlineDropdown(row, emptyOptions, step.empty == "first" and "first" or "last", function(value)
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
								chain[index].direction = GetSorterFieldDefaultDirection(sortFieldById[value] or sortFields[1])
							end
							return nil, chain
						end,
					})
				end
				SortSlot(fieldDropdown, "field", "SETTINGS_COMPARE_SORT_FIELD")
				SortSlot(directionDropdown, "direction", "SETTINGS_COMPARE_SORT_DIRECTION")
				SortSlot(emptyDropdown, "empty", "SETTINGS_COMPARE_SORT_EMPTY")
			end
			local up = CreateSmallButton(row, L.FILTER_BUILDER_UP or "Up", 36, function()
				if index > 1 then
					sorter.chain[index], sorter.chain[index - 1] = sorter.chain[index - 1], sorter.chain[index]
					SaveSorter(sorter, true)
					Refresh()
				end
			end)
			up:SetEnabled(index > 1)
			local down = CreateSmallButton(row, L.FILTER_BUILDER_DOWN or "Down", 48, function()
				if index < #sorter.chain then
					sorter.chain[index], sorter.chain[index + 1] = sorter.chain[index + 1], sorter.chain[index]
					SaveSorter(sorter, true)
					Refresh()
				end
			end)
			down:SetEnabled(index < #sorter.chain)
			local delete = CreateSmallButton(row, "X", 28, function()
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

	if not draft then
		if not isSettingsCenterInline then
			table.insert(allFrames, Components:CreateHeader(tab, L.SETTINGS_TAB_FILTER_SORT or "QuickFilter & Sorter", "SETTINGS_TAB_FILTER_SORT"))
			local hint = selectedKind == "sorter" and L.QF_SORTER_SAVE or tab.bflSmartHelp and L.SETTINGS_SMART_START or L.QF_MENU_HELP
			local intro = Components:CreateLabel(tab, hint, true)
			intro:SetHeight(math.max(38, intro:GetStringHeight()))
			table.insert(allFrames, intro)
		end
		if not isSettingsCenterEditor then
			AddModeRow()
			if session then
				for i = 1, session.serial do
					local id = "new:" .. i
					local pending = session.drafts[id]
					if pending then
						local row = CreateEditorRow(listParent, "qf-resume", 32)
						local text = L.QF_DRAFT .. " · " .. (pending.name ~= "" and pending.name or L.FILTER_BUILDER_NEW_FILTER)
						local resume = CreateSmallButton(row, text, 240, function()
							session.active, session.template, session.confirmDelete = id, pending.template, nil
							if inlineReview then review:ResetScroll() end
							Refresh()
						end)
						resume:SetPoint("LEFT", 4, 0)
						resume:SetPoint("RIGHT", -4, 0)
						GuideSlot(row, resume, text, "resume/" .. id, "QF_NEW_HELP")
						table.insert(allFrames, row)
					end
				end
			end
			if not isSettingsCenterInline then
				table.insert(allFrames, Components:CreateHeader(tab, selectedKind == "filter" and (L.FILTER_BUILDER_FILTERS or "QuickFilters") or (L.FILTER_BUILDER_SORTERS or "Sorters")))
			end
			for i, entry in ipairs(allEntries) do
				AddEntryRow(entry, i)
			end
		else
			AddEditorNavigationRow()
		end
	end

	for _, rows in pairs(rowPools) do
		local firstUnused = rows == entryRows and #entryListItems + 1 or 1
		for i = firstUnused, #rows do
			local row = rows[i]
			if row.entryId then
				row:Hide()
				row:SetAlpha(1)
				row.entryId, row.orderIndex = nil, nil
				row:SetScript("OnUpdate", nil)
				row:SetScript("OnClick", nil)
				row:SetScript("OnMouseUp", nil)
				row:SetScript("OnDragStart", nil)
				row:SetScript("OnDragStop", nil)
				row:SetScript("OnHide", nil)
				row:SetScript("OnEnter", nil)
				row:SetScript("OnLeave", nil)
				row.bflCheck:SetScript("OnClick", nil)
				row.bflIconButton:SetScript("OnClick", nil)
				row.bflCopy:SetScript("OnClick", nil)
				row.bflDelete:SetScript("OnClick", nil)
				row.bflIconButton.icon:SetText("")
				row.bflName:SetText("")
				row.BFL_SettingIdentity = nil
				row.BFL_SearchLabels, row.BFL_SettingDescriptions = nil, nil
				row.BFL_Comparison = nil
			end
		end
	end

	local entry = GetEntry(selectedKind, selectedId)
	local createState = tab.bflFilterSortCreate
	if editorPanel and editorContent then
		if draft then
			editorPanel.title:SetText(L.FILTER_BUILDER_FILTERS .. " · " .. L.QF_DRAFT)
			self:BuildQuickFilterForm({
				session = session, tab = tab, review = inlineReview and review, row = CreateEditorRow,
				button = CreateSmallButton, content = editorContent, frames = editorFrames, guide = GuideSlot,
				refresh = Refresh, dropdown = CreateInlineDropdown, operators = BuildOperatorOptions, entries = allEntries,
			}, draft, draftContext)
		elseif selectedKind == "filter" then
			editorPanel:Hide()
		elseif createState then
			editorPanel.title:SetText(L.FILTER_BUILDER_CREATE_SORTER_TITLE or "Create Sorter")
			AddCreateSorterEditor(createState.templateId)
		elseif entry and inlineReview and not entry.isCustom then
			editorPanel:Hide()
		elseif entry then
			editorPanel.title:SetText((L.FILTER_BUILDER_EDITOR or "Editor") .. ": " .. entry.name)
			if not inlineReview then AddPreviewRow(entry) end
			if isSettingsCenterEditor then
				AddEntryActionsRow(entry)
			end

			local customTable = AddNameAndIconEditor(entry)
			if customTable then AddSorterRows(customTable) end
		else
			editorPanel:Hide()
		end

		FinishControlBuild(editorContent)
		if editorPanel:IsShown() then
			Components:AnchorChain(editorFrames, -5)
			editorPanel.components = editorFrames
			self:UpdateFilterSortEditorHeight(editorFrames, editorPanel)
			if inlineReview then
				editorPanel.BFL_ReviewChildren = editorFrames
				local insertIndex = draft and (#allFrames + 1) or 4
				if not draft and not createState then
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

	FinishControlBuild(tab)
	Components:AnchorChain(allFrames, -5)
	if isSettingsCenterInline then
		self.filterSortInlinePageHeight = math.max(560, GetStackHeight(allFrames, -5) + 30)
		if tab.SetHeight then
			tab:SetHeight(self.filterSortInlinePageHeight)
		end
	end
	tab.components = allFrames
	self:NotifyLegacyReviewTabBuilt(tab)
end

Settings.tabsLoaded = true
