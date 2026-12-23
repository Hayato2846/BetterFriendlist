local _, namespace = ...
local BFL = namespace.BFL
local WhoFrame = BFL:GetModule("WhoFrame")
local FontManager = BFL.FontManager
local bindings = BFL.DeferredViewsSources.WhoWindow()
BFL.DeferredViewsSources.WhoWindow = nil

local ApplyZebraStripe = bindings.ApplyZebraStripe
local GetClassicColumnDropdownVisualWidth = bindings.GetClassicColumnDropdownVisualWidth
local GetWhoResult = bindings.GetWhoResult
local GetWhoSearchInstructions = bindings.GetWhoSearchInstructions
local IsModernDropdown = bindings.IsModernDropdown
local ZEBRA_EVEN_COLOR = bindings.ZebraEvenColor
local viewState = bindings.viewState

local BUTTON_HEIGHT = 22
local NAME_OFFSET_WITH_ICON = 22 -- 4 (icon offset) + 14 (icon) + 4 (gap)
local NAME_OFFSET_WITHOUT_ICON = 6
local WHO_HEADER_INSET_X = 4
local WHO_HEADER_OVERLAP = -1
local WHO_CLASSIC_DROPDOWN_X_OFFSET = -12
local WHO_SCROLLBAR_RESERVE = 18
local LEGACY_SEARCH_BOTTOM_OFFSET = 15

local function ApplyStaticWhoFrameFonts(frame)
	if not frame then
		return
	end

	FontManager:ApplySmallButtonFonts(frame.NameHeader, "header")
	FontManager:ApplySmallButtonFonts(frame.LevelHeader, "header")
	FontManager:ApplySmallButtonFonts(frame.ClassHeader, "header")
	FontManager:ApplySmallButtonFonts(frame.WhoButton)
	FontManager:ApplySmallButtonFonts(frame.AddFriendButton)
	FontManager:ApplySmallButtonFonts(frame.GroupInviteButton)

	if frame.EditBox then
		FontManager:ApplyDefaultSlugToFontString(frame.EditBox)
	end
end

local function ApplyClassicColumnDropdownVisualWidth(dropdown, logicalWidth)
	if not (BFL.IsClassic and dropdown) then
		return
	end

	if logicalWidth then
		dropdown.BFL_ClassicColumnLogicalWidth = logicalWidth
	end

	if IsModernDropdown(dropdown) then
		if logicalWidth and dropdown.SetWidth then
			dropdown:SetWidth(logicalWidth)
		end
		return
	end

	if not BFL.SetDropdownWidth then
		return
	end

	BFL.SetDropdownWidth(dropdown, GetClassicColumnDropdownVisualWidth())
	if logicalWidth then
		dropdown:SetWidth(logicalWidth)
	end
end

function WhoFrame:RestoreLegacySearchBoxVisual()
	if not BFL.IsRetail then
		return
	end
	local whoFrame = BetterFriendsFrame and BetterFriendsFrame.WhoFrame
	local editBox = whoFrame and whoFrame.EditBox
	if not (whoFrame and whoFrame.ListInset and editBox) then
		return
	end

	editBox:ClearAllPoints()
	editBox:SetPoint("BOTTOMLEFT", whoFrame.ListInset, "BOTTOMLEFT", 35, LEGACY_SEARCH_BOTTOM_OFFSET)
	editBox:SetPoint("BOTTOMRIGHT", whoFrame.ListInset, "BOTTOMRIGHT", -20, LEGACY_SEARCH_BOTTOM_OFFSET)
	editBox:SetHeight(20)
	for _, key in ipairs({ "Left", "Middle", "Right" }) do
		if editBox[key] then
			editBox[key]:Hide()
		end
	end
	if editBox.Backdrop then
		editBox.Backdrop:Show()
	end
	if editBox.searchIcon then
		local useAtlasSize = true
		if TextureKitConstants and TextureKitConstants.IgnoreAtlasSize ~= nil then
			useAtlasSize = TextureKitConstants.IgnoreAtlasSize
		end
		BFL.SetTextureOrAtlas(
			editBox.searchIcon,
			"glues-characterSelect-icon-search",
			"Interface\\AddOns\\BetterFriendlist\\Icons\\search",
			useAtlasSize
		)
	end
	if editBox.Instructions then
		editBox.instructionText = GetWhoSearchInstructions()
		editBox.Instructions:SetText(editBox.instructionText)
		editBox.Instructions:SetMaxLines(2)
		editBox.Instructions:SetFontObject("BetterFriendlistFontDisableSmall")
	end
	if editBox.AdjustHeightToFitInstructions then
		editBox:AdjustHeightToFitInstructions()
	end
end

function WhoFrame:RestoreLegacyActionButtonLayout()
	if not BFL.IsRetail then
		return
	end
	local frame = BetterFriendsFrame
	local whoFrame = frame and frame.WhoFrame
	if not whoFrame then
		return
	end

	local buttonsStartX = math.floor((frame:GetWidth() - 327) / 2)
	-- Retail's PortraitFrame border intentionally lives at frame level 500.
	-- These Legacy controls overlap its bottom edge, so keep their interactive
	-- layer explicitly above that border after a runtime Modern -> Legacy swap.
	local interactionLevel = math.max(
		whoFrame:GetFrameLevel() + 1,
		frame.NineSlice and frame.NineSlice:GetFrameLevel() + 1 or 1
	)
	if whoFrame.WhoButton then
		whoFrame.WhoButton:ClearAllPoints()
		whoFrame.WhoButton:SetSize(85, 21)
		whoFrame.WhoButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", buttonsStartX, 4)
		whoFrame.WhoButton:SetFrameLevel(interactionLevel)
	end
	if whoFrame.AddFriendButton and whoFrame.WhoButton then
		whoFrame.AddFriendButton:ClearAllPoints()
		whoFrame.AddFriendButton:SetSize(120, 21)
		whoFrame.AddFriendButton:SetPoint("LEFT", whoFrame.WhoButton, "RIGHT", 1, 0)
		whoFrame.AddFriendButton:SetFrameLevel(interactionLevel)
	end
	if whoFrame.GroupInviteButton and whoFrame.AddFriendButton then
		whoFrame.GroupInviteButton:ClearAllPoints()
		whoFrame.GroupInviteButton:SetSize(120, 21)
		whoFrame.GroupInviteButton:SetPoint("LEFT", whoFrame.AddFriendButton, "RIGHT", 1, 0)
		whoFrame.GroupInviteButton:SetFrameLevel(interactionLevel)
	end
end

function WhoFrame:RestoreLegacyLayout()
	if not BFL.IsRetail then
		return
	end
	local frame = BetterFriendsFrame
	local whoFrame = frame and frame.WhoFrame
	local inset = frame and frame.Inset
	if not (frame and whoFrame and inset and whoFrame.ListInset) then
		return
	end

	whoFrame:ClearAllPoints()
	whoFrame:SetAllPoints(frame)

	whoFrame.ListInset:ClearAllPoints()
	whoFrame.ListInset:SetPoint("TOPLEFT", inset, "TOPLEFT", 0, 40)
	whoFrame.ListInset:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", 0, 0)
	whoFrame.ListInset:SetAlpha(1)

	self:RestoreLegacySearchBoxVisual()

	local headers = {
		{ whoFrame.NameHeader, "TOPLEFT", whoFrame.ListInset, "TOPLEFT", 4, 25, 116, 35 },
		{ whoFrame.ColumnDropdown, "LEFT", whoFrame.NameHeader, "RIGHT", -2, 3, 105, 31 },
		{ whoFrame.LevelHeader, "LEFT", whoFrame.ColumnDropdown, "RIGHT", -2, -3, 54, 35 },
		{ whoFrame.ClassHeader, "LEFT", whoFrame.LevelHeader, "RIGHT", -2, 0, 86, 35 },
	}
	for _, layout in ipairs(headers) do
		local header = layout[1]
		if header then
			header:ClearAllPoints()
			header:SetPoint(layout[2], layout[3], layout[4], layout[5], layout[6])
			header:SetSize(layout[7], layout[8])
			for _, key in ipairs({ "Left", "Middle", "Right" }) do
				local texture = header[key]
				if texture then
					texture:SetHeight(35)
					local left, right = key == "Left" and 0 or key == "Middle" and 0.078125 or 0.90625,
						key == "Left" and 0.078125 or key == "Middle" and 0.90625 or 1
					texture:SetTexCoord(left, right, 0, 1)
					texture:SetDesaturated(false)
					texture:SetVertexColor(1, 1, 1, 1)
					texture:Show()
				end
			end
			header.BFL_ModernHeaderTone = nil
			if header.BFL_ModernHeaderBackground then
				header.BFL_ModernHeaderBackground:SetDesaturated(false)
				header.BFL_ModernHeaderBackground:SetVertexColor(1, 1, 1, 1)
				header.BFL_ModernHeaderBackground:Hide()
			end
		end
	end

	local totals = whoFrame.ListInset.Totals
	if totals and whoFrame.EditBox then
		totals:ClearAllPoints()
		totals:SetPoint("BOTTOMLEFT", whoFrame.EditBox, "TOPLEFT", 0, 7)
		totals:SetPoint("BOTTOMRIGHT", whoFrame.EditBox, "TOPRIGHT", 0, 7)
	end

	if whoFrame.ScrollBox and totals then
		whoFrame.ScrollBox:ClearAllPoints()
		whoFrame.ScrollBox:SetPoint("TOPLEFT", whoFrame.ListInset, "TOPLEFT", 4, -4)
		whoFrame.ScrollBox:SetPoint("BOTTOMRIGHT", totals, "TOPRIGHT", -4, 2)
	end
	if whoFrame.ScrollBar and whoFrame.ScrollBox then
		whoFrame.ScrollBar:ClearAllPoints()
		whoFrame.ScrollBar:SetPoint("TOPLEFT", whoFrame.ScrollBox, "TOPRIGHT", 0, 0)
		whoFrame.ScrollBar:SetPoint("BOTTOMLEFT", whoFrame.ScrollBox, "BOTTOMRIGHT", 0, 0)
	end

	whoFrame.BFL_ModernBuilderHeight = nil
	self:RestoreLegacyActionButtonLayout()
	self._lastLayoutWidth = nil
	self:UpdateResponsiveLayout()
end

local searchBuilderFields = {
	"builder", "builderFlyout", "builderToggle", "builderTitle", "builderCloseBtn",
	"builderDockBtn", "builderWhoFrame", "builderStyle", "builderDocked",
}

function WhoFrame:EnsureSearchBuilderForCurrentStyle()
	local expectedStyle = self:IsModernSearchBuilderEmbedded() and "modern" or "legacy"
	local whoFrame = self.builderWhoFrame or (BetterFriendsFrame and BetterFriendsFrame.WhoFrame)
	if not whoFrame then
		return false
	end
	if self.builderFlyout and self.builderStyle == expectedStyle then
		return true
	end

	local previous = self.builder
	local previousValues = previous and {
		name = previous.nameInput and previous.nameInput:GetText() or "",
		guild = previous.guildInput and previous.guildInput:GetText() or "",
		zone = previous.zoneInput and previous.zoneInput:GetText() or "",
		levelMin = previous.levelMin and previous.levelMin:GetText() or "",
		levelMax = previous.levelMax and previous.levelMax:GetText() or "",
		selectedClass = previous.selectedClass or "",
		selectedRace = previous.selectedRace or "",
		selectedClasses = previous.selectedClasses,
		selectedRaces = previous.selectedRaces,
		selectedMapIDs = previous.selectedMapIDs,
		extraQuery = previous.extraQuery or "",
	} or nil
	local wasShown = self.builderFlyout and self.builderFlyout:IsShown() or false
	if self.builderFlyout then
		self.builderFlyout:Hide()
	end
	if self.builderToggle then
		self.builderToggle:Hide()
	end
	if self.builderDockedContainer then
		self.builderDockedContainer:Hide()
	end

	local builders = whoFrame.BFL_SearchBuilders or {}
	whoFrame.BFL_SearchBuilders = builders
	if self.builderFlyout and self.builderStyle then
		local previousStyle = self.builderStyle
		local controls = builders[previousStyle] or {}
		for _, field in ipairs(searchBuilderFields) do controls[field] = self[field] end
		builders[previousStyle] = controls
	end

	local controls = builders[expectedStyle]
	if controls then
		for _, field in ipairs(searchBuilderFields) do self[field] = controls[field] end
		self.builderToggle:Show()
		local searches = BFL:GetModule("WhoSearches")
		if searches then searches:AttachButton(whoFrame.EditBox, self.builderToggle) end
	else
		for _, field in ipairs(searchBuilderFields) do self[field] = nil end
		self.builderDocked = false
		self:CreateSearchBuilder(whoFrame)
		if not self.builderFlyout then return false end
	end

	if previousValues and self.builder then
		if self.builder.nameInput then self.builder.nameInput:SetText(previousValues.name) end
		if self.builder.guildInput then self.builder.guildInput:SetText(previousValues.guild) end
		if self.builder.zoneInput then self.builder.zoneInput:SetText(previousValues.zone) end
		if self.builder.levelMin then self.builder.levelMin:SetText(previousValues.levelMin) end
		if self.builder.levelMax then self.builder.levelMax:SetText(previousValues.levelMax) end
		self.builder.selectedClass = previousValues.selectedClass
		self.builder.selectedRace = previousValues.selectedRace
		self.builder.selectedClasses = previousValues.selectedClasses or {}
		self.builder.selectedRaces = previousValues.selectedRaces or {}
		self.builder.selectedMapIDs = previousValues.selectedMapIDs or {}
		self.builder.extraQuery = previousValues.extraQuery
		if self.builder.RebuildClassDropdown then self.builder.RebuildClassDropdown() end
		if self.builder.RebuildRaceDropdown then self.builder.RebuildRaceDropdown() end
	end
	if expectedStyle == "legacy" then
		local DB = BFL:GetModule("DB")
		local docked = DB and DB:Get("whoSearchBuilderDocked", false) == true
		if docked ~= self.builderDocked then self:SetBuilderDocked(docked) end
	end
	if wasShown then
		self.builderFlyout:Show()
		if self.builderDocked and self.builderDockedContainer then
			self.builderDockedContainer:Show()
		end
	end
	return true
end

local function EnsureModernBuilderLine(frame, key, point)
	if frame[key] then
		return frame[key]
	end
	local line = frame:CreateTexture(nil, "BORDER", nil, 2)
	line:SetColorTexture(0.34, 0.28, 0.22, 1)
	if point == "TOP" or point == "BOTTOM" then
		line:SetHeight(1)
		line:SetPoint(point .. "LEFT", frame, point .. "LEFT")
		line:SetPoint(point .. "RIGHT", frame, point .. "RIGHT")
	else
		line:SetWidth(1)
		line:SetPoint("TOP" .. point, frame, "TOP" .. point)
		line:SetPoint("BOTTOM" .. point, frame, "BOTTOM" .. point)
	end
	frame[key] = line
	return line
end

function WhoFrame:ApplyModernSearchBuilderStyle()
	if not self:IsModernSearchBuilderEmbedded() then
		return false
	end
	self:EnsureSearchBuilderForCurrentStyle()
	local flyout = self.builderFlyout
	if not flyout then
		return false
	end
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	local palette, themed
	if FriendsUI and FriendsUI.GetModernThemeColors then
		palette, themed = FriendsUI:GetModernThemeColors()
	end
	local backgroundColor = themed and palette.background or { 0.025, 0.022, 0.020, 0.97 }
	local headerColor = themed and palette.control or { 0.15, 0.12, 0.095, 1 }
	local dividerColor = themed and palette.border or { 0.34, 0.28, 0.22, 1 }
	local accentColor = themed and palette.accent or { 1, 0.82, 0, 1 }
	local function SetSolidColor(texture, color)
		if texture and color then
			texture:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
		end
	end

	flyout.BFL_ModernEmbedded = true
	if flyout.SetBackdrop then
		flyout:SetBackdrop(nil)
	end
	if flyout.BFL_DarkBackdrop then
		flyout.BFL_DarkBackdrop:Hide()
	end
	if not flyout.BFL_ModernBackground then
		local background = flyout:CreateTexture(nil, "BACKGROUND", nil, -2)
		background:SetAllPoints()
		flyout.BFL_ModernBackground = background

		local header = flyout:CreateTexture(nil, "BACKGROUND", nil, -1)
		header:SetPoint("TOPLEFT", flyout, "TOPLEFT", 1, -1)
		header:SetPoint("TOPRIGHT", flyout, "TOPRIGHT", -1, -1)
		header:SetHeight(24)
		flyout.BFL_ModernHeader = header
	end
	SetSolidColor(flyout.BFL_ModernBackground, backgroundColor)
	SetSolidColor(flyout.BFL_ModernHeader, headerColor)
	flyout.BFL_ModernBackground:Show()
	flyout.BFL_ModernHeader:Show()
	-- This is embedded content, not another popup window. A single lower
	-- divider separates it from the result list without boxing it twice.
	local topLine = EnsureModernBuilderLine(flyout, "BFL_ModernTopLine", "TOP")
	local bottomLine = EnsureModernBuilderLine(flyout, "BFL_ModernBottomLine", "BOTTOM")
	local leftLine = EnsureModernBuilderLine(flyout, "BFL_ModernLeftLine", "LEFT")
	local rightLine = EnsureModernBuilderLine(flyout, "BFL_ModernRightLine", "RIGHT")
	for _, line in ipairs({ topLine, bottomLine, leftLine, rightLine }) do
		SetSolidColor(line, dividerColor)
	end
	topLine:Hide()
	bottomLine:Show()
	leftLine:Hide()
	rightLine:Hide()

	if self.builderTitle then
		self.builderTitle:ClearAllPoints()
		self.builderTitle:SetPoint("TOPLEFT", flyout, "TOPLEFT", 10, -5)
		self.builderTitle:SetFontObject(_G.UserScaledFontSystem15Shadow or _G.GameFontNormal)
		self.builderTitle:SetTextColor(accentColor[1], accentColor[2], accentColor[3], accentColor[4] or 1)
		self.builderTitle:Show()
	end
	if self.builderCloseBtn then
		self.builderCloseBtn:ClearAllPoints()
		self.builderCloseBtn:SetPoint("TOPRIGHT", flyout, "TOPRIGHT", -2, -2)
		self.builderCloseBtn:SetSize(22, 22)
		self.builderCloseBtn:Show()
	end

	local builder = self.builder
	if builder then
		SetSolidColor(builder.separator, dividerColor)
		local padding = 12
		local labelWidth = 62
		local fieldGap = 7
		local fieldLeft = padding + labelWidth + fieldGap
		local dropdownFieldLeft = fieldLeft - 8

		for _, row in ipairs(builder.fieldRows or {}) do
			if row.label then
				row.label:ClearAllPoints()
				row.label:SetPoint("TOPLEFT", flyout, "TOPLEFT", padding, row.y)
				row.label:SetWidth(labelWidth)
			end
			if row.input then
				row.input:ClearAllPoints()
				row.input:SetPoint("TOPLEFT", flyout, "TOPLEFT", fieldLeft, row.y + 4)
				row.input:SetPoint("TOPRIGHT", flyout, "TOPRIGHT", -padding, row.y + 4)
				row.input:SetHeight(24)
			end
		end
		for _, input in ipairs({
			builder.nameInput,
			builder.guildInput,
			builder.zoneInput,
			builder.levelMin,
			builder.levelMax,
		}) do
			if input then
				input:SetFontObject(_G.UserScaledFontBody or _G.GameFontHighlight)
			end
		end
		for _, dropdown in ipairs(builder.dropdowns or {}) do
			if dropdown.BFL_ModernBuilderLabel then
				dropdown.BFL_ModernBuilderLabel:ClearAllPoints()
				dropdown.BFL_ModernBuilderLabel:SetPoint(
					"TOPLEFT",
					flyout,
					"TOPLEFT",
					padding,
					dropdown.BFL_ModernBuilderY
				)
				dropdown.BFL_ModernBuilderLabel:SetWidth(labelWidth)
			end
			dropdown:ClearAllPoints()
			dropdown:SetPoint(
				"TOPLEFT",
				flyout,
				"TOPLEFT",
				dropdownFieldLeft,
				dropdown.BFL_ModernBuilderY + 3
			)
			dropdown:SetPoint(
				"TOPRIGHT",
				flyout,
				"TOPRIGHT",
				-padding,
				dropdown.BFL_ModernBuilderY + 3
			)
			dropdown:SetHeight(26)
		end
		if builder.levelLabel and builder.levelMin and builder.levelMax then
			builder.levelLabel:ClearAllPoints()
			builder.levelLabel:SetPoint("TOPLEFT", flyout, "TOPLEFT", padding, builder.levelRowY)
			builder.levelLabel:SetWidth(labelWidth)
			builder.levelMin:ClearAllPoints()
			builder.levelMin:SetPoint("TOPLEFT", flyout, "TOPLEFT", fieldLeft, builder.levelRowY + 4)
			builder.levelMin:SetSize(58, 24)
			builder.levelMax:ClearAllPoints()
			builder.levelMax:SetPoint("LEFT", builder.levelMin, "RIGHT", 46, 0)
			builder.levelMax:SetSize(58, 24)
			if builder.levelToLabel then
				builder.levelToLabel:ClearAllPoints()
				builder.levelToLabel:SetPoint("LEFT", builder.levelMin, "RIGHT", 0, 0)
				builder.levelToLabel:SetPoint("RIGHT", builder.levelMax, "LEFT", 0, 0)
			end
		end
		if builder.searchBtn then
			builder.searchBtn:SetSize(90, 28)
			builder.searchBtn:ClearAllPoints()
			builder.searchBtn:SetPoint("BOTTOMRIGHT", flyout, "BOTTOM", -4, 7)
		end
		if builder.resetBtn then
			builder.resetBtn:SetSize(90, 28)
			builder.resetBtn:ClearAllPoints()
			builder.resetBtn:SetPoint("BOTTOMLEFT", flyout, "BOTTOM", 4, 7)
		end
	end
	return true
end

function WhoFrame:ApplyModernSearchBuilderLayout()
	if not self:IsModernSearchBuilderEmbedded() then
		return false
	end
	self:EnsureSearchBuilderForCurrentStyle()
	local flyout = self.builderFlyout
	local whoFrame = self.builderWhoFrame
	if not (flyout and whoFrame) then
		return false
	end

	if self.builderDocked then
		self:SetBuilderDocked(false)
	end
	self.builderDocked = false
	if self.builderDockedContainer then
		self.builderDockedContainer:Hide()
	end
	if self.builderDockBtn then
		self.builderDockBtn:Hide()
	end

	flyout:SetParent(whoFrame)
	flyout:ClearAllPoints()
	flyout:SetPoint("TOPLEFT", whoFrame.ListInset or whoFrame, "TOPLEFT", 4, -2)
	flyout:SetPoint("TOPRIGHT", whoFrame.ListInset or whoFrame, "TOPRIGHT", -4, -2)
	flyout:SetHeight(242)
	flyout:SetFrameStrata(BFL.GetSafeFrameStrata(whoFrame))
	flyout:SetFrameLevel(whoFrame:GetFrameLevel() + 3)
	self:ApplyModernSearchBuilderStyle()
	whoFrame.BFL_ModernBuilderHeight = flyout:IsShown() and 246 or 0
	return true
end

function WhoFrame:RestoreLegacySearchBuilderLayout()
	if self:IsModernSearchBuilderEmbedded() then
		return false
	end
	if not self:EnsureSearchBuilderForCurrentStyle() then
		return false
	end
	local flyout = self.builderFlyout
	local whoFrame = self.builderWhoFrame
	if not (flyout and whoFrame) then
		return false
	end

	if not self.builderDocked then
		flyout:SetParent(whoFrame)
		flyout:ClearAllPoints()
		flyout:SetPoint("BOTTOMLEFT", whoFrame.ListInset, "BOTTOMLEFT", 0, 60)
		flyout:SetPoint("BOTTOMRIGHT", whoFrame.ListInset, "BOTTOMRIGHT", 0, 60)
		flyout:SetHeight(235)
		flyout:SetFrameStrata(BFL.GetSafeFrameStrata(whoFrame))
		local editBox = whoFrame.EditBox
		if editBox then
			flyout:SetFrameLevel(editBox:GetFrameLevel() + 10)
		end
		flyout:SetBackdrop({
			bgFile = "Interface\\BUTTONS\\WHITE8X8",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 16,
			edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 },
		})
		flyout:SetBackdropColor(0.08, 0.08, 0.08, 1)
		flyout:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)
	end
	flyout.BFL_ModernEmbedded = nil
	for _, key in ipairs({
		"BFL_ModernBackground",
		"BFL_ModernHeader",
		"BFL_ModernTopLine",
		"BFL_ModernBottomLine",
		"BFL_ModernLeftLine",
		"BFL_ModernRightLine",
	}) do
		local region = flyout[key]
		if region then region:Hide() end
	end
	if self.builderTitle then
		self.builderTitle:ClearAllPoints()
		self.builderTitle:SetPoint("TOPLEFT", flyout, "TOPLEFT", 10, -8)
		self.builderTitle:SetFontObject(_G.GameFontNormal)
		self.builderTitle:Show()
	end
	if self.builderCloseBtn then
		self.builderCloseBtn:ClearAllPoints()
		self.builderCloseBtn:SetPoint("TOPRIGHT", flyout, "TOPRIGHT", -4, -4)
		self.builderCloseBtn:SetSize(20, 20)
		self.builderCloseBtn:Show()
	end
	if self.builderDockBtn then
		self.builderDockBtn:Show()
	end
	whoFrame.BFL_ModernBuilderHeight = nil
	return true
end

function WhoFrame:GetResultColumnWidths(availableWidth, minColumnWidth)
	-- Adjacent headers overlap by one pixel so their 1px borders collapse into
	-- a single table divider instead of rendering gaps or double-width lines.
	local headerOverlap = WHO_HEADER_OVERLAP
	local numOverlaps = 3 -- ColumnDropdown, LevelHeader, ClassHeader each overlap
	local totalOverlapGain = numOverlaps * math.abs(headerOverlap)

	-- Adjust available width to account for overlaps
	local effectiveWidth = availableWidth + totalOverlapGain

	-- Distribute widths proportionally:
	-- Name: 34%, Column Dropdown: 26%, Level: 10%, Class: 30%
	-- Level only needs ~30px for 2-3 digits; freed space goes to Name and Class
	local nameWidth = math.floor(effectiveWidth * 0.34)
	local columnWidth = math.floor(effectiveWidth * 0.26)
	local levelWidth = math.floor(effectiveWidth * 0.10)
	local classWidth = effectiveWidth - nameWidth - columnWidth - levelWidth -- Remaining space

	-- Apply minimum widths
	nameWidth = math.max(nameWidth, 80)
	columnWidth = math.max(columnWidth, minColumnWidth)
	levelWidth = math.max(levelWidth, 28)
	classWidth = math.max(classWidth, 70)

	return { name = nameWidth, variable = columnWidth, level = levelWidth, class = classWidth }
end

function WhoFrame:UpdateResponsiveLayout()
	local frame = BetterFriendsFrame
	if not frame or not frame.WhoFrame then
		return
	end

	local whoFrame = frame.WhoFrame
	local frameWidth = frame:GetWidth()

	-- PERFY OPTIMIZATION: Skip if frame width and settings haven't changed
	local roundedWidth = math.floor(frameWidth + 0.5)
	if self._lastLayoutWidth == roundedWidth and self._lastLayoutSettingsVersion == BFL.SettingsVersion then
		return
	end
	self._lastLayoutWidth = roundedWidth
	self._lastLayoutSettingsVersion = BFL.SettingsVersion

	-- Calculate available width for column headers. The header row is a true table
	-- header for the ScrollBox, so its outer width must match the ScrollBox width.
	local showClassIcons = self:GetSetting("whoShowClassIcons", true)
	local listInsetWidth = (whoFrame.ListInset and whoFrame.ListInset.GetWidth and whoFrame.ListInset:GetWidth()) or frameWidth
	if not listInsetWidth or listInsetWidth <= 1 then
		listInsetWidth = frameWidth
	end
	local availableWidth = listInsetWidth - WHO_HEADER_INSET_X - WHO_SCROLLBAR_RESERVE

	local headerOverlap = WHO_HEADER_OVERLAP
	local isClassicElvUISkinActive = BFL.IsClassic and BFL.IsElvUISkinActive and BFL:IsElvUISkinActive()
	local widths = self:GetResultColumnWidths(availableWidth, isClassicElvUISkinActive and 110 or 70)
	self.columnWidths = widths
	local nameWidth, columnWidth, levelWidth, classWidth = widths.name, widths.variable, widths.level, widths.class

	-- Update column header widths
	if whoFrame.NameHeader then
		whoFrame.NameHeader:SetWidth(nameWidth)
		-- Update middle texture width (total - left(5) - right(4) = total - 9)
		if whoFrame.NameHeader.Middle then
			whoFrame.NameHeader.Middle:SetWidth(nameWidth - 9)
		end
	end

	if whoFrame.ColumnDropdown then
		whoFrame.ColumnDropdown:SetWidth(columnWidth)
		ApplyClassicColumnDropdownVisualWidth(whoFrame.ColumnDropdown, columnWidth)
	end

	if whoFrame.LevelHeader then
		whoFrame.LevelHeader:SetWidth(levelWidth)
		if whoFrame.LevelHeader.Middle then
			whoFrame.LevelHeader.Middle:SetWidth(levelWidth - 9)
		end
	end

	if whoFrame.ClassHeader then
		whoFrame.ClassHeader:SetWidth(classWidth)
		if whoFrame.ClassHeader.Middle then
			whoFrame.ClassHeader.Middle:SetWidth(classWidth - 9)
		end
	end

	-- Classic: Reposition headers dynamically (XML uses fixed positions, won't adapt to responsive widths)
	if BFL.IsClassic then
		local headerOverlapX = WHO_HEADER_OVERLAP
		local isModernColumnDropdown = IsModernDropdown(whoFrame.ColumnDropdown)
		local dropdownOffsetX = isModernColumnDropdown and 0 or WHO_CLASSIC_DROPDOWN_X_OFFSET
		if whoFrame.ColumnDropdown and whoFrame.NameHeader then
			whoFrame.ColumnDropdown:ClearAllPoints()
			whoFrame.ColumnDropdown:SetPoint(
				"TOPLEFT",
				whoFrame.NameHeader,
				"TOPRIGHT",
				headerOverlapX + dropdownOffsetX,
				0
			)
		end
		-- Anchor Level and Class relative to NameHeader using accumulated widths
		-- (UIDropDownMenu frame edges are unreliable due to internal padding)
		local levelX = nameWidth + columnWidth + headerOverlapX
		if whoFrame.LevelHeader and whoFrame.NameHeader then
			whoFrame.LevelHeader:ClearAllPoints()
			whoFrame.LevelHeader:SetPoint("TOPLEFT", whoFrame.NameHeader, "TOPLEFT", levelX, 0)
		end
		if whoFrame.ClassHeader and whoFrame.LevelHeader then
			whoFrame.ClassHeader:ClearAllPoints()
			whoFrame.ClassHeader:SetPoint("LEFT", whoFrame.LevelHeader, "RIGHT", headerOverlapX, 0)
		end
	end

	-- Update bottom button positions to be centered
	-- Restored centering logic to fix "too far right" issue in Retail
	-- CRITICAL: Do NOT apply this to Classic, as it breaks the XML anchor chain
	-- In Classic, buttons are right-aligned and anchored to each other
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	local modernDirectory = BFL.IsRetail
		and FriendsUI
		and FriendsUI.IsModernActive
		and FriendsUI:IsModernActive()
	if not BFL.IsClassic and not modernDirectory then
		local buttonsTotalWidth = 327 -- 85 (Refresh) + 1 + 120 (Add) + 1 + 120 (Invite) = 327
		local buttonsStartX = math.floor((frameWidth - buttonsTotalWidth) / 2)

		-- REMOVED: Lua override of XML coordinates
		-- The XML now handles the positioning correctly (y=4 relative to main frame)
		if whoFrame.WhoButton then
			whoFrame.WhoButton:ClearAllPoints()
			-- User requested only X change, Y should remain 4 relative to frame bottom
			whoFrame.WhoButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", buttonsStartX, 4)
		end
	end

	-- REFRESH BUTTONS: Trigger re-layout of all visible buttons
	-- This ensures row content repositions immediately when frame resizes
	-- CRITICAL: Update ALL visible buttons, even if they have no data yet
	if whoFrame.ScrollBox then
		-- Classic: Use classicWhoButtonPool instead of ForEachFrame (modern API)
		if BFL.IsClassic and self.classicWhoButtonPool then
			for i = 1, #self.classicWhoButtonPool do
				local button = self.classicWhoButtonPool[i]
				if button and button:IsShown() then
					-- Check if button has valid element data
					local elementData = button.elementData
					if elementData and elementData.info then
						-- Re-apply layout with new column widths
						self:InitButton(button, elementData)
					elseif button.Name then
						-- Button exists but has no data - still apply column widths for consistency
						-- This ensures proper layout even before first Who results load
						if self.columnWidths then
							local widths = self.columnWidths
							local nameStart = NAME_OFFSET_WITHOUT_ICON -- No data = no icon
							local headerGap = WHO_HEADER_OVERLAP

							-- Direct header-aligned positioning (same as InitButton)
							button.Name:SetJustifyH("LEFT")
							button.Name:ClearAllPoints()
							button.Name:SetPoint("LEFT", button, "LEFT", nameStart, 0)
							button.Name:SetPoint("RIGHT", button, "LEFT", widths.name, 0)

							local variableStart = widths.name + headerGap + 8
							button.Variable:SetJustifyH("LEFT")
							button.Variable:ClearAllPoints()
							button.Variable:SetPoint("LEFT", button, "LEFT", variableStart, 0)
							button.Variable:SetPoint(
								"RIGHT",
								button,
								"LEFT",
								widths.name + headerGap + widths.variable,
								0
							)

							local levelStart = widths.name + headerGap + widths.variable + headerGap
							button.Level:SetJustifyH("CENTER")
							button.Level:ClearAllPoints()
							button.Level:SetPoint("LEFT", button, "LEFT", levelStart, 0)
							button.Level:SetPoint("RIGHT", button, "LEFT", levelStart + widths.level, 0)

							local classStart = levelStart + widths.level + headerGap
							button.Class:SetJustifyH("LEFT")
							button.Class:ClearAllPoints()
							button.Class:SetPoint("LEFT", button, "LEFT", classStart, 0)
							button.Class:SetPoint("RIGHT", button, "LEFT", classStart + widths.class, 0)
						end
					end
				end
			end
		end
	end
end

function WhoFrame:OnLoad(frame)
	if frame.NameHeader then
		frame.NameHeader:SetText(NAME)
	end
	if frame.LevelHeader then
		frame.LevelHeader:SetText(LEVEL_ABBR)
	end
	if frame.ClassHeader then
		frame.ClassHeader:SetText(CLASS)
	end
	if frame.WhoButton then
		frame.WhoButton:SetText(REFRESH)
	end
	if frame.AddFriendButton then
		frame.AddFriendButton:SetText(ADD_FRIEND)
	end
	if frame.GroupInviteButton then
		frame.GroupInviteButton:SetText(GROUP_INVITE)
	end
	ApplyStaticWhoFrameFonts(frame)
	self:WatchCooldownButton(frame.WhoButton)

	-- Classic: Use FauxScrollFrame approach
	if not BFL.HasModernScrollBox then
		self:InitializeClassicWhoFrame(frame)
		return
	end

	-- Retail: Initialize ScrollBox with DataProvider
	local view = CreateScrollBoxListLinearView()
	view:SetElementInitializer("BetterWhoListButtonTemplate", function(button, elementData)
		self:InitButton(button, elementData)
	end)

	-- PERFORMANCE: Cache font height calculation (all buttons use same font)
	view:SetElementExtentCalculator(function(dataIndex, elementData)
		if not viewState.extent then
			viewState.extent = BUTTON_HEIGHT
		end
		return viewState.extent
	end)

	BFL.InitScrollBoxListWithScrollBar(frame.ScrollBox, frame.ScrollBar, view)

	-- Anchor ScrollBox flush inside ListInset for a clean, crisp layout
	frame.ScrollBox:ClearAllPoints()
	frame.ScrollBox:SetPoint("TOPLEFT", frame.ListInset, "TOPLEFT", 4, -4)
	frame.ScrollBox:SetPoint("BOTTOMRIGHT", frame.ListInset.Totals, "TOPRIGHT", -4, 2)

	-- Create DataProvider
	viewState.dataProvider = CreateDataProvider()
	frame.ScrollBox:SetDataProvider(viewState.dataProvider)

	-- Initialize selected who
	frame.selectedWho = nil
	frame.selectedName = nil

	-- Create empty state message
	self:CreateEmptyState(frame)

	-- Create search builder
	self:CreateSearchBuilder(frame)

	-- Apply initial responsive layout
	C_Timer.After(0.1, function()
		self:UpdateResponsiveLayout()
	end)

	-- Register for font scale updates
	if EventRegistry then
		EventRegistry:RegisterCallback("TextSizeManager.OnTextScaleUpdated", function()
			self:InvalidateFontCache()
			self:Update(true) -- Force rebuild to re-measure
		end, self)
	end
end

function WhoFrame:InitializeClassicWhoFrame(frame)
	self.classicWhoFrame = frame
	self.classicWhoButtonPool = {}
	self.classicWhoDataList = {}

	local NUM_BUTTONS = 18 -- Adjusted for taller rows (22px)

	-- Create buttons for Classic mode
	local parentFrame = frame.ScrollBox or frame
	for i = 1, NUM_BUTTONS do
		local button = CreateFrame("Button", "BetterWhoListButton" .. i, parentFrame, "BetterWhoListButtonTemplate")
		button:SetPoint("TOPLEFT", parentFrame, "TOPLEFT", 0, -((i - 1) * BUTTON_HEIGHT))
		button:SetPoint("RIGHT", parentFrame, "RIGHT", 0, 0)
		button:SetHeight(BUTTON_HEIGHT)
		button.classicIndex = i
		button:Hide()
		self.classicWhoButtonPool[i] = button
	end

	-- Create scroll bar if needed (use simple Slider, NOT UIPanelScrollBarTemplate which requires ScrollFrame parent)
	if not frame.ClassicScrollBar then
		-- CRITICAL: Remove old named scrollbar if it exists (from previous version)
		-- The old code created "BetterWhoScrollBar" which triggers SecureScrollTemplates hooks
		-- We must completely remove it before creating a new one
		local oldScrollBar = _G["BetterWhoScrollBar"]
		if oldScrollBar then
			-- Unregister all events and scripts to prevent hooks from firing
			oldScrollBar:UnregisterAllEvents()
			oldScrollBar:SetScript("OnValueChanged", nil)
			oldScrollBar:SetScript("OnMouseWheel", nil)
			oldScrollBar:Hide()
			oldScrollBar:SetParent(nil)
			oldScrollBar:ClearAllPoints()
			-- Remove from global namespace
			_G["BetterWhoScrollBar"] = nil
		end

		-- IMPORTANT: Do NOT use BackdropTemplate - it triggers Secure template chain that expects SetVerticalScroll
		-- IMPORTANT: Create completely anonymous frame (no name) to avoid ANY template hooks
		local scrollBar = CreateFrame("Slider", nil, frame) -- Anonymous frame to avoid Secure template hooks

		-- Anchor to ListInset if available to ensure correct positioning
		local inset = frame.ListInset or (frame:GetParent() and frame:GetParent().ListInset)
		if inset then
			-- Adjust for Up/Down buttons (20px) + padding (2px) = 22px
			-- UpButton is attached to TOP of scrollBar, so scrollBar TOP must be lower
			-- DownButton is attached to BOTTOM of scrollBar, so scrollBar BOTTOM must be higher
			-- Move x by -2 to sit inside the inset border
			-- Fix: Increase bottom offset to 38 to clear the EditBox (height 20 + padding)
			scrollBar:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -2, -22)
			scrollBar:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -2, 38)
		else
			scrollBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -16)
			scrollBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 16)
		end

		scrollBar:SetWidth(20)
		scrollBar:SetOrientation("VERTICAL")
		scrollBar:SetMinMaxValues(0, 0)
		scrollBar:SetValueStep(1)
		scrollBar:SetObeyStepOnDrag(true)
		scrollBar:EnableMouseWheel(true)

		-- Add a subtle background track
		local bg = scrollBar:CreateTexture(nil, "BACKGROUND")
		bg:SetColorTexture(0, 0, 0, 0.2)
		bg:SetAllPoints()

		-- Create thumb texture
		local thumb = scrollBar:CreateTexture(nil, "OVERLAY")
		thumb:SetTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
		thumb:SetSize(18, 24)
		scrollBar:SetThumbTexture(thumb)

		-- Create up/down button backgrounds
		local upButton = CreateFrame("Button", nil, scrollBar)
		upButton:SetSize(20, 20) -- Larger buttons (20x20)
		upButton:SetPoint("BOTTOM", scrollBar, "TOP", 0, 0)
		upButton:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up")
		upButton:SetPushedTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Down")
		upButton:SetHighlightTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Highlight")
		upButton:SetScript("OnClick", function()
			scrollBar:SetValue(scrollBar:GetValue() - 1)
		end)

		local downButton = CreateFrame("Button", nil, scrollBar)
		downButton:SetSize(20, 20) -- Larger buttons (20x20)
		downButton:SetPoint("TOP", scrollBar, "BOTTOM", 0, 0)
		downButton:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
		downButton:SetPushedTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Down")
		downButton:SetHighlightTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Highlight")
		downButton:SetScript("OnClick", function()
			scrollBar:SetValue(scrollBar:GetValue() + 1)
		end)

		scrollBar.ScrollUpButton = upButton
		scrollBar.ScrollDownButton = downButton

		-- Mouse wheel support function
		local function OnMouseWheel(self, delta)
			if scrollBar:IsShown() then
				scrollBar:SetValue(scrollBar:GetValue() - delta)
			end
		end

		-- Apply mousewheel to scrollbar, scrollbox, and buttons
		scrollBar:SetScript("OnMouseWheel", OnMouseWheel)
		if frame.ScrollBox then
			frame.ScrollBox:SetScript("OnMouseWheel", OnMouseWheel)
		end

		-- Apply to existing buttons in pool
		for _, button in ipairs(self.classicWhoButtonPool) do
			button:SetScript("OnMouseWheel", OnMouseWheel)
		end

		scrollBar:SetScript("OnValueChanged", function(self, value)
			WhoFrame:RenderClassicWhoButtons()
		end)

		-- Set initial value AFTER scripts are registered (prevents SecureScrollTemplates error)
		scrollBar:SetValue(0)

		frame.ClassicScrollBar = scrollBar
	end

	-- Initialize selected who
	frame.selectedWho = nil
	frame.selectedName = nil

	-- Create empty state message
	self:CreateEmptyState(frame)

	-- Create search builder
	self:CreateSearchBuilder(frame)

	-- Click outside to clear focus
	frame:SetScript("OnMouseDown", function()
		if frame.EditBox then
			frame.EditBox:ClearFocus()
		end
	end)

	-- Apply initial responsive layout
	C_Timer.After(0.1, function()
		self:UpdateResponsiveLayout()
	end)
end

function WhoFrame:InitializeClassicDropdown(dropdown)
	if not dropdown then
		return
	end

	local function NormalizeClassicColumnDropdown()
		ApplyClassicColumnDropdownVisualWidth(dropdown, dropdown.BFL_ClassicColumnLogicalWidth)
		dropdown:SetHeight(24)
		local name = dropdown:GetName()
		if name then
			local button = _G[name .. "Button"]
			if button then
				button:ClearAllPoints()
				button:SetAllPoints(dropdown)
				button:SetHitRectInsets(0, 0, 0, 0)
				button:SetHeight(24)
			end
		end
	end

	local options = {
		labels = { ZONE or "Zone", GUILD or "Guild", RACE or "Race" },
		values = { 1, 2, 3 },
	}
	local function IsSelected(value)
		return WhoFrame:GetSortValue() == value
	end
	local function SelectValue(value)
		WhoFrame:SetSortValue(value)
		if WhoFrame and WhoFrame.Update then
			WhoFrame:Update(true)
		end
	end

	if BFL.InitializeDropdown then
		BFL.InitializeDropdown(dropdown, options, IsSelected, SelectValue)
	end

	ApplyClassicColumnDropdownVisualWidth(dropdown, dropdown.BFL_ClassicColumnLogicalWidth)
	if BFL.SetDropdownSelectedValue then
		BFL.SetDropdownSelectedValue(dropdown, WhoFrame:GetSortValue())
	end
	local isClassicElvUISkinActive = BFL.IsClassic and BFL.IsElvUISkinActive and BFL:IsElvUISkinActive()
	if not isClassicElvUISkinActive then
		return
	end

	NormalizeClassicColumnDropdown()

	if not dropdown.BFL_ClassicNormalizeHookInstalled then
		dropdown.BFL_ClassicNormalizeHookInstalled = true
		dropdown:HookScript("OnShow", function()
			C_Timer.After(0, NormalizeClassicColumnDropdown)
		end)
		local name = dropdown:GetName()
		if name then
			local button = _G[name .. "Button"]
			if button and button.HookScript then
				button:HookScript("OnClick", function()
					C_Timer.After(0, NormalizeClassicColumnDropdown)
				end)
			end
		end
	end
end

function WhoFrame:RenderClassicWhoButtons()
	if not self.classicWhoFrame or not self.classicWhoButtonPool then
		return
	end

	local dataList = self.classicWhoDataList or {}
	local numItems = #dataList
	local numButtons = #self.classicWhoButtonPool

	-- Calculate visible buttons based on ScrollBox height
	local scrollBox = self.classicWhoFrame.ScrollBox
	local visibleButtons = numButtons -- Default to pool size
	if scrollBox then
		local height = scrollBox:GetHeight()
		if height and height > 0 then
			visibleButtons = math.floor(height / BUTTON_HEIGHT)
		end
	end

	local offset = 0
	if self.classicWhoFrame.ClassicScrollBar then
		offset = math.floor(self.classicWhoFrame.ClassicScrollBar:GetValue() or 0)
	end

	-- Update scroll bar range
	if self.classicWhoFrame.ClassicScrollBar then
		local maxValue = math.max(0, numItems - visibleButtons)
		self.classicWhoFrame.ClassicScrollBar:SetMinMaxValues(0, maxValue)

		-- Visibility logic: Only show if there is something to scroll
		if maxValue > 0 then
			self.classicWhoFrame.ClassicScrollBar:Show()
		else
			self.classicWhoFrame.ClassicScrollBar:Hide()
		end
	end

	-- Render buttons
	for i, button in ipairs(self.classicWhoButtonPool) do
		-- Only show buttons that fit in the visible area
		if i <= visibleButtons then
			local dataIndex = offset + i
			if dataIndex <= numItems then
				local elementData = dataList[dataIndex]
				self:InitButton(button, elementData)
				button:Show()
			else
				button:Hide()
			end
		else
			button:Hide()
		end
	end
end

function WhoFrame:InitButton(button, elementData, sampleWidths)
	local index = elementData.index
	local info = elementData.info
	local dataIndex = elementData.dataIndex or index
	button.index = index
	button.info = info
	button.elementData = elementData

	-- Get settings
	local showClassIcons = self:GetSetting("whoShowClassIcons", true)
	local classColorNames = self:GetSetting("whoClassColorNames", true)
	local levelColors = self:GetSetting("whoLevelColors", true)
	local zebraStripes = self:GetSetting("whoZebraStripes", true)
	local zebraStripeStrength = self:GetSetting("whoZebraStripeStrength", ZEBRA_EVEN_COLOR.a)

	-- PERFORMANCE: Cache class color lookup
	local classTextColor = info.filename and RAID_CLASS_COLORS[info.filename] or HIGHLIGHT_FONT_COLOR

	-- Class Icon
	if button.classIcon then
		local ui = BFL:GetModule("FriendsUI")
		local modern = ui and ui:IsModernActive()
		local shown = showClassIcons and BFL.ClassUtils:ApplyClassIcon(button.classIcon, info.filename, nil, modern)
		button.classIcon:SetShown(not not shown)
	end

	-- Zebra stripe background
	ApplyZebraStripe(button, dataIndex, zebraStripes, zebraStripeStrength)

	-- Selection highlight (create once per button)
	if not button.selectionHighlight then
		local sel = button:CreateTexture(nil, "BACKGROUND", nil, 1)
		sel:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
		sel:SetBlendMode("ADD")
		sel:SetVertexColor(0.510, 0.773, 1.0, 0.5)
		sel:SetPoint("TOPLEFT", 0, -1)
		sel:SetPoint("BOTTOMRIGHT", 0, 1)
		sel:Hide()
		button.selectionHighlight = sel
	end

	-- Process Timerunning icon for name display
	local name = info.fullName
	if info.timerunningSeasonID then
		if TimerunningUtil and TimerunningUtil.AddTinyIcon then
			name = TimerunningUtil.AddTinyIcon(name)
		end
	end

	-- RESPONSIVE LAYOUT: Position row elements to align directly with column headers
	-- With ScrollBox x=0 fix, button LEFT = NameHeader LEFT, so header widths map directly
	local widths = sampleWidths or self.columnWidths
	if widths then
		local nameStart = showClassIcons and NAME_OFFSET_WITH_ICON or NAME_OFFSET_WITHOUT_ICON
		local headerGap = WHO_HEADER_OVERLAP

		-- Name column: aligned with NameHeader, text offset for class icon
		button.Name:SetJustifyH("LEFT")
		button.Name:ClearAllPoints()
		button.Name:SetPoint("LEFT", button, "LEFT", nameStart, 0)
		button.Name:SetPoint("RIGHT", button, "LEFT", widths.name, 0)

		-- Variable column: aligned with ColumnDropdown text (offset for dropdown padding)
		local dropdownTextPad = 8 -- Match the BFL Who column mixin's Text LEFT offset
		local variableStart = widths.name + headerGap + dropdownTextPad
		button.Variable:SetJustifyH("LEFT")
		button.Variable:ClearAllPoints()
		button.Variable:SetPoint("LEFT", button, "LEFT", variableStart, 0)
		button.Variable:SetPoint("RIGHT", button, "LEFT", widths.name + headerGap + widths.variable, 0)

		-- Level column: aligned with LevelHeader
		local levelStart = widths.name + headerGap + widths.variable + headerGap
		button.Level:SetJustifyH("CENTER")
		button.Level:ClearAllPoints()
		button.Level:SetPoint("LEFT", button, "LEFT", levelStart, 0)
		button.Level:SetPoint("RIGHT", button, "LEFT", levelStart + widths.level, 0)

		-- Class column: aligned with ClassHeader
		local classStart = levelStart + widths.level + headerGap
		button.Class:SetJustifyH("LEFT")
		button.Class:ClearAllPoints()
		button.Class:SetPoint("LEFT", button, "LEFT", classStart, 0)
		button.Class:SetPoint("RIGHT", button, "LEFT", classStart + widths.class, 0)
	end

	-- Set button text
	button.Name:SetText(name)
	button.Level:SetText(info.level)
	button.Class:SetText(info.classStr or "")

	-- Class-colored name
	if classColorNames and classTextColor then
		button.Name:SetTextColor(classTextColor.r, classTextColor.g, classTextColor.b)
	else
		button.Name:SetTextColor(NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b)
	end

	-- Class-colored class column
	if classTextColor then
		button.Class:SetTextColor(classTextColor.r, classTextColor.g, classTextColor.b)
	end

	-- Level difficulty coloring
	if levelColors and info.level then
		local diffColor = GetQuestDifficultyColor(info.level)
		if diffColor then
			button.Level:SetTextColor(diffColor.r, diffColor.g, diffColor.b)
		end
	else
		button.Level:SetTextColor(HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b)
	end

	-- Apply font scaling
	if FontManager then
		FontManager:ApplyFontSize(button.Name)
		FontManager:ApplyFontSize(button.Level)
		FontManager:ApplyFontSize(button.Class)
		FontManager:ApplyFontSize(button.Variable)
	end

	-- Variable column based on sort
	local variableText
	if sampleWidths then
		variableText = info.area
	elseif viewState.sortValue == 2 then
		variableText = info.fullGuildName
	elseif viewState.sortValue == 3 then
		variableText = info.raceStr
	else
		variableText = info.area
	end
	button.Variable:SetText(variableText or "")

	if sampleWidths then
		return
	end

	-- Store full data for tooltip and interactions
	button.tooltipInfo = {
		fullName = info.fullName,
		level = info.level,
		classStr = info.classStr,
		raceStr = info.raceStr,
		area = info.area,
		guild = info.fullGuildName or info.guild,
		filename = info.filename,
		variableText = variableText,
	}

	-- A sorted or scrolled result may now be painted by another pooled button.
	local frame = BetterFriendsFrame.WhoFrame
	local selected = frame.selectedWho == index and frame.selectedName == info.fullName
	if selected then
		viewState.selectedButton = button
	elseif viewState.selectedButton == button then
		viewState.selectedButton = nil
	end
	self:SetButtonSelected(button, selected)
	local friendMenu = BFL:GetModule("NativeFriendMenu")
	local friends = BFL:GetModule("FriendsList")
	if friendMenu and friends then friendMenu:UpdateRow(friends, button, info, true) end
end

function WhoFrame:SetSelectedButton(button)
	if viewState.selectedButton then
		self:SetButtonSelected(viewState.selectedButton, false)
	end

	-- The displayed label may include a Timerunning icon.
	if button and not (button.index and button.info and button.info.fullName) then button = nil end
	viewState.selectedButton = button
	BetterFriendsFrame.WhoFrame.selectedWho = button and button.index or nil
	BetterFriendsFrame.WhoFrame.selectedName = button and button.info.fullName or nil

	if button then
		self:SetButtonSelected(button, true)
	end

	-- Enable/disable buttons based on selection
	if BetterFriendsFrame.WhoFrame.selectedWho then
		BetterFriendsFrame.WhoFrame.GroupInviteButton:Enable()
		BetterFriendsFrame.WhoFrame.AddFriendButton:Enable()
	else
		BetterFriendsFrame.WhoFrame.GroupInviteButton:Disable()
		BetterFriendsFrame.WhoFrame.AddFriendButton:Disable()
	end
end

function WhoFrame:SetButtonSelected(button, selected)
	if selected then
		button:LockHighlight()
		if button.selectionHighlight then
			button.selectionHighlight:Show()
		end
	else
		button:UnlockHighlight()
		if button.selectionHighlight then
			button.selectionHighlight:Hide()
		end
	end
end

function WhoFrame:OnButtonClick(button, mouseButton)
	if mouseButton == "LeftButton" then
		-- Alt+Click: Add value to Search Builder
		if IsAltKeyDown() and button.info then
			self:HandleAltClick(button)
			return
		end

		-- Ctrl+Click: Interactive column search
		if IsControlKeyDown() and button.info then
			self:HandleCtrlClick(button)
			return
		end

		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		self:SetSelectedButton(button)
	elseif mouseButton == "RightButton" then
		-- Open context menu for WHO player
		-- Fix for data mismatch: Use stored info if available to ensure correct context menu
		local info = button.info

		-- Fallback for legacy/error cases: Fetch by index
		if not info and button.index then
			info = GetWhoResult(button.index)
		end

		if info then
			-- Use MenuSystem module if available
			local MenuSystem = BFL and BFL:GetModule("MenuSystem")
			if MenuSystem and MenuSystem.OpenWhoPlayerMenu then
				MenuSystem:OpenWhoPlayerMenu(button, info)
			else
				-- Fallback: Use basic UnitPopup (with Classic compatibility)
				local contextData = {
					name = info.fullName,
					server = nil,
					guid = info.guid,
					bflWhoPlayerMenu = true,
				}
				BFL.OpenContextMenu(button, "FRIEND", contextData, info.fullName)
			end
		end
	end
end

function WhoFrame:CreateEmptyState(frame)
	local parent = frame.ScrollBox or frame
	local emptyText = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
	FontManager:ApplyDefaultSlugToFontString(emptyText)
	emptyText:SetPoint("CENTER", parent, "CENTER", 0, 20)
	emptyText:SetText(BFL.L and BFL.L.WHO_NO_RESULTS or "No players found")
	emptyText:SetTextColor(0.5, 0.5, 0.5)
	emptyText:Hide()
	self.emptyStateText = emptyText
end

function WhoFrame:UpdateEmptyState(numWhos)
	if not self.emptyStateText then
		return
	end
	if self.whoPending then
		self.emptyStateText:Hide()
		return
	end
	if numWhos == 0 then
		self.emptyStateText:Show()
	else
		self.emptyStateText:Hide()
	end
end

function WhoFrame:GetHoveredColumn(button)
	if not button or not self.columnWidths then
		return nil
	end

	local cursorX = GetCursorPosition()
	local scale = button:GetEffectiveScale()
	cursorX = cursorX / scale

	local buttonLeft = button:GetLeft()
	if not buttonLeft then
		return nil
	end

	local relativeX = cursorX - buttonLeft
	local widths = self.columnWidths
	local headerGap = WHO_HEADER_OVERLAP

	-- Column boundaries (accumulated from left)
	local nameEnd = widths.name
	local variableEnd = nameEnd + headerGap + widths.variable
	local levelEnd = variableEnd + headerGap + widths.level

	if relativeX <= nameEnd then
		return "name"
	elseif relativeX <= variableEnd then
		return "variable"
	elseif relativeX <= levelEnd then
		return "level"
	else
		return "class"
	end
end

function WhoFrame:HandleAltClick(button)
	if not button or not button.info then
		return
	end

	local info = button.info
	local column = self:GetHoveredColumn(button)

	-- Ensure builder exists
	if not self.builder then
		return
	end

	-- Auto-open the Search Builder if not visible
	if not self.builderFlyout or not self.builderFlyout:IsShown() then
		self:ToggleSearchBuilder(true)
	end

	if column == "name" then
		if info.fullName and info.fullName ~= "" then
			local name = BFL.GetPlayerNameWithoutRealm and BFL.GetPlayerNameWithoutRealm(info.fullName)
				or info.fullName:match("^([^%-]+)")
				or info.fullName
			self.builder.nameInput:SetText(name)
		end
	elseif column == "variable" then
		if viewState.sortValue == 2 and info.fullGuildName and info.fullGuildName ~= "" then
			self.builder.guildInput:SetText(info.fullGuildName)
		elseif viewState.sortValue == 3 and info.raceStr and info.raceStr ~= "" then
			self.builder.selectedRace = info.raceStr
			self.builder.selectedRaces = { [info.raceStr] = true }
			self.builder.RebuildRaceDropdown()
			self.builder.RebuildClassDropdown()
		else
			if info.area and info.area ~= "" then
				self.builder.zoneInput:SetText(info.area)
			end
		end
	elseif column == "level" then
		if info.level then
			local levelStr = tostring(info.level)
			self.builder.levelMin:SetText(levelStr)
			self.builder.levelMax:SetText(levelStr)
		end
	elseif column == "class" then
		if info.classStr and info.classStr ~= "" then
			self.builder.selectedClass = info.classStr
			self.builder.selectedClasses = { [info.classStr] = true }
			self.builder.RebuildClassDropdown()
			self.builder.RebuildRaceDropdown()
		end
	else
		-- Fallback: use zone
		if info.area and info.area ~= "" then
			self.builder.zoneInput:SetText(info.area)
		end
	end

	self:UpdateBuilderPreview()
end

function WhoFrame:HandleCtrlClick(button)
	if not button or not button.info then
		return
	end

	local info = button.info
	local searchText
	local column = self:GetHoveredColumn(button)

	if column == "name" then
		if info.fullName and info.fullName ~= "" then
			-- Strip only a realm suffix. Forever surnames are part of the unique
			-- identity and must stay in the exact search value.
			local name = BFL.GetPlayerNameWithoutRealm and BFL.GetPlayerNameWithoutRealm(info.fullName)
				or info.fullName:match("^([^%-]+)")
				or info.fullName
			if BFL.ReplaceSurnameSeparatorWithLinkSeparator then
				name = BFL.ReplaceSurnameSeparatorWithLinkSeparator(name) or name
			end
			searchText = 'n-"' .. name .. '"'
		end
	elseif column == "variable" then
		-- Variable column depends on dropdown selection (Zone/Guild/Race)
		if viewState.sortValue == 2 and info.fullGuildName and info.fullGuildName ~= "" then
			searchText = 'g-"' .. info.fullGuildName .. '"'
		elseif viewState.sortValue == 3 and info.raceStr and info.raceStr ~= "" then
			searchText = 'r-"' .. info.raceStr .. '"'
		elseif info.area and info.area ~= "" then
			searchText = 'z-"' .. info.area .. '"'
		end
	elseif column == "level" then
		if info.level then
			searchText = info.level .. "-" .. info.level
		end
	elseif column == "class" then
		if info.classStr and info.classStr ~= "" then
			searchText = 'c-"' .. info.classStr .. '"'
		end
	else
		-- Fallback: search by zone (mirrors original behavior)
		if info.area and info.area ~= "" then
			searchText = 'z-"' .. info.area .. '"'
		end
	end

	if not searchText then
		return
	end

	-- Set search text in edit box and send query
	local editBox = BetterFriendsFrame and BetterFriendsFrame.WhoFrame and BetterFriendsFrame.WhoFrame.EditBox
	if editBox then
		editBox:SetText(searchText)
	end

	-- Use the same widget-sourced text path as the builder/Refresh on Forever.
	searchText = self:ResolveBuilderDispatchRequest(editBox, searchText)
	self:SendWhoRequest(searchText)
	if editBox then editBox:ClearFocus() end
end
