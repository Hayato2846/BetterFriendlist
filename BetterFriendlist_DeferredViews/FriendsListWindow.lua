local _, namespace = ...
local BFL = namespace.BFL
local FriendsList = BFL:GetModule("FriendsList")
local bindings = BFL.DeferredViewsSources.FriendsListWindow()
BFL.DeferredViewsSources.FriendsListWindow = nil

local BUTTON_TYPE_GROUP_HEADER = bindings.buttonTypeGroupHeader
local Button_OnDragStart = bindings.Button_OnDragStart
local Button_OnDragStop = bindings.Button_OnDragStop
local CLASSIC_BUTTON_HEIGHT = bindings.classicButtonHeight
local CLASSIC_COMPACT_BUTTON_HEIGHT = bindings.classicCompactButtonHeight
local CLASSIC_MAX_BUTTONS = bindings.classicMaxButtons
local GROUP_HEADER_TEXT_GAP = bindings.groupHeaderTextGap
local GetDB = bindings.GetDB
local GetGroupHeaderFontString = bindings.GetGroupHeaderFontString
local IsModernDropdown = bindings.IsModernDropdown

local function Timer_UpdateSearchBoxWidth()
	if BFL.FriendsList and BFL.FriendsList.UpdateSearchBoxWidth then
		BFL.FriendsList:UpdateSearchBoxWidth()
	end
	-- Also ensure extent is correct if frame wasn't ready
	if BFL.FriendsList and BFL.FriendsList.UpdateScrollBoxExtent then
		BFL.FriendsList:UpdateScrollBoxExtent()
	end
end

function FriendsList:GetCenteredGroupHeaderWidth(button)
	if button._bflTagHeaderWidth then
		return button._bflTagHeaderWidth
	end
	local fs = GetGroupHeaderFontString(button)
	local width = fs and fs:GetStringWidth() or 0
	if button.CountText and button.CountText:IsShown() then
		width = width + GROUP_HEADER_TEXT_GAP + (button.CountText:GetStringWidth() or 0)
	end
	return width
end

function FriendsList:UpdateSearchBoxState()
	if BFL.NativeFriendsSearch then BFL.NativeFriendsSearch:QueueLayout() end
	local frame = BetterFriendsFrame
	if not frame or not frame.ScrollFrame then
		return
	end
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() then
		-- Modern section selection owns its geometry. RenderDisplay reaches this
		-- helper on every refresh, so applying the entire layout here caused a
		-- redundant theme/layout pass even when the section did not change.
		return
	end

	-- CRITICAL: Refresh cache before reading simpleMode to prevent stale state
	-- when called from OnSimpleModeChanged before ForceRefreshFriendsList has run
	self:UpdateSettingsCache()

	-- PERFY OPTIMIZATION: Direct cache access
	local simpleMode = self.settingsCache.simpleMode or false
	local showSearch = self.settingsCache.simpleModeShowSearch
	if showSearch == nil then
		showSearch = true
	end
	local titleContainer = frame.TitleContainer
	if titleContainer then
		-- ButtonFrameTemplate reserves a portrait-sized title inset. Simple mode
		-- hides that portrait, so use Blizzard's no-portrait title bounds instead.
		titleContainer:ClearAllPoints()
		titleContainer:SetPoint("TOPLEFT", frame, "TOPLEFT", simpleMode and 30 or 58, -1)
		titleContainer:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -24, -1)
	end
	local searchBox = frame.FriendsTabHeader and frame.FriendsTabHeader.SearchBox
	local scrollFrame = frame.ScrollFrame

	-- Check if we are on the Contacts bottom tab (which hosts Friends, Recent Allies, RAF)
	local isContactsTab = (PanelTemplates_GetSelectedTab(frame) or 1) == 1

	-- Relaxed check: If the scroll frame is shown, we are definitely on the contacts tab
	-- This fixes Scenario 3 where toggling simpleMode hides variable elements
	if scrollFrame and scrollFrame:IsShown() then
		isContactsTab = true
	end

	-- Check which top tab is active (1=Friends, 2=Recent Allies, 3=RAF)
	local activeTopTab = 1
	if frame.FriendsTabHeader then
		activeTopTab = PanelTemplates_GetSelectedTab(frame.FriendsTabHeader) or 1
	end
	local isFriendsTopTab = (activeTopTab == 1)

	if simpleMode then
		if showSearch and searchBox then
			-- Persistent SearchBox Mode (Simple Mode - SHOW)
			-- We reparent to the main frame to keep it visible even when TabHeader is hidden
			searchBox:SetParent(frame)
			searchBox:ClearAllPoints()

			-- Shifted 2px to the right to correct centering (Left: 8, Right: -4)
			-- Adjusted (Phase 29): Reduced top padding (-5 -> -2) to reduce "air" above
			-- Adjusted (Phase 30): Optimized Simple Mode spacing based on user feedback
			searchBox:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 8, -1)
			-- Adjusted (Phase 31): Extended width to right edge (was -4)
			searchBox:SetPoint("TOPRIGHT", frame.Inset, "TOPRIGHT", -1, -1)

			searchBox:SetWidth(0) -- Let anchors decide width
			-- Adjusted (Phase 30): Reduced height (28 -> 22) for tighter layout
			-- Note: SearchBoxTemplate textures might clip if too small, but 22 is usually safe for standard fonts.
			searchBox:SetHeight(22)
			searchBox:SetFrameLevel(frame:GetFrameLevel() + 20)

			-- Show SearchBox on any Contacts sub-tab (Friends, Recent Allies, RAF)
			if isContactsTab then
				searchBox:Show()
			else
				searchBox:Hide()
			end

			-- Push ScrollFrame down only on Friends top tab (scrollFrame is Friends-specific)
			if isFriendsTopTab then
				-- Adjusted (Phase 30): Maximum tightness (-25 -> -22)
				scrollFrame:ClearAllPoints()
				scrollFrame:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 4, -22)
				scrollFrame:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT", -22, 2)
			end

			-- Push content frames for tabs 2/3 down to make room for SearchBox
			if frame.RecentAlliesFrame then
				frame.RecentAlliesFrame:ClearAllPoints()
				frame.RecentAlliesFrame:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 3, -22)
				frame.RecentAlliesFrame:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT", -3, 2)
			end
			if frame.RecruitAFriendFrame then
				frame.RecruitAFriendFrame:ClearAllPoints()
				frame.RecruitAFriendFrame:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 0, -22)
				frame.RecruitAFriendFrame:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT", 0, 0)
			end
		elseif searchBox then
			-- Persistent SearchBox Mode (Simple Mode - HIDE)
			searchBox:Hide()

			-- Reset ScrollFrame to top
			scrollFrame:ClearAllPoints()
			scrollFrame:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 4, -4)
			scrollFrame:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT", -22, 2)

			-- Reset content frames for tabs 2/3 (no SearchBox = no offset)
			if frame.RecentAlliesFrame then
				frame.RecentAlliesFrame:ClearAllPoints()
				frame.RecentAlliesFrame:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 3, -4)
				frame.RecentAlliesFrame:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT", -3, 2)
			end
			if frame.RecruitAFriendFrame then
				frame.RecruitAFriendFrame:ClearAllPoints()
				frame.RecruitAFriendFrame:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 0, -4)
				frame.RecruitAFriendFrame:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT", 0, 0)
			end
		end
	else
		-- Normal Mode
		if searchBox and frame.FriendsTabHeader then
			searchBox:SetParent(frame.FriendsTabHeader)
			searchBox:ClearAllPoints()

			-- Reset FrameLevel (Simple Mode elevates it by +20 for overlay)
			searchBox:SetFrameLevel(frame.FriendsTabHeader:GetFrameLevel() + 2)

			-- Invalidate width cache: Simple Mode sets SetWidth(0), but BFL_LastWidth
			-- retains the previous Normal Mode value. Without clearing this,
			-- UpdateSearchBoxWidth() skips the SetWidth call (cache hit) and the
			-- SearchBox stays at width 0.
			searchBox.BFL_LastWidth = nil

			if BFL.IsClassic then
				-- Classic Normal Mode: Restore XML Defaults
				-- XML: <Anchor point="TOPLEFT" relativeKey="$parent.$parent.Inset" x="10" y="50"/>
				-- Adjusted (Phase 29): Shifted 0.5px left for pixel-perfect alignment
				searchBox:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 9.5, 50)
				searchBox:SetPoint("TOPRIGHT", frame.Inset, "TOPRIGHT", -10, 50)
				searchBox:SetWidth(0) -- Let anchors decide width
			else
				-- Restore XML exact layout (Retail)
				-- <Anchor point="TOPLEFT" relativeKey="$parent.$parent.Inset" x="10" y="60"/>
				-- Adjusted (Phase 29): Shifted 0.5px left for pixel-perfect alignment
				local flatThemeActive = BFL.UsesFlatTheme and BFL:UsesFlatTheme()
				local searchLeftOffset = flatThemeActive and 4 or 9.5
				searchBox.BFL_NormalModeRowLeftOffset = searchLeftOffset
				searchBox:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", searchLeftOffset, 60)

				-- Fixed: Do not hardcode width (220), use responsive width calculation (Phase 28)
				if self.UpdateSearchBoxWidth then
					self:UpdateSearchBoxWidth()
				else
					searchBox:SetWidth(220) -- Fallback
				end
			end

			local normalSearchHeight = (BFL.UsesFlatTheme and BFL:UsesFlatTheme()) and 24 or 28
			searchBox:SetHeight(normalSearchHeight)

			-- Re-anchor dropdowns after reparenting
			-- XML anchors ($parent.SearchBox) may be invalidated when SearchBox
			-- was reparented to BetterFriendsFrame during Simple Mode
			local header = frame.FriendsTabHeader
			if BFL.IsClassic then
				local isClassicElvUISkinActive = BFL.IsElvUISkinActive and BFL:IsElvUISkinActive()
				local useModernHeaderDropdowns = IsModernDropdown(header.QuickFilterDropdown)
					and IsModernDropdown(header.PrimarySortDropdown)
					and IsModernDropdown(header.SecondarySortDropdown)
				local classicSortSpacing = isClassicElvUISkinActive and 8 or (useModernHeaderDropdowns and 5 or -10)
				local classicSecondarySpacing = isClassicElvUISkinActive and 8 or (useModernHeaderDropdowns and 5 or -15)
				local classicDropdownXOffset = useModernHeaderDropdowns and 0 or -16

				-- Classic keeps a separate row above the SearchBox because the frame is
				-- narrower than Retail. Modern dropdowns use Retail-like compact spacing;
				-- UIDropDownMenu fallbacks keep their larger legacy offsets.
				if header.QuickFilterDropdown then
					header.QuickFilterDropdown:ClearAllPoints()
					header.QuickFilterDropdown:SetPoint("TOPLEFT", searchBox, "TOPLEFT", classicDropdownXOffset, 32)
					if useModernHeaderDropdowns and header.QuickFilterDropdown.SetWidth then
						header.QuickFilterDropdown:SetWidth(51)
					end
					header.QuickFilterDropdown:SetHeight(24)
				end
				if header.PrimarySortDropdown and header.QuickFilterDropdown then
					header.PrimarySortDropdown:ClearAllPoints()
					header.PrimarySortDropdown:SetPoint(
						"LEFT",
						header.QuickFilterDropdown,
						"RIGHT",
						classicSortSpacing,
						0
					)
					if useModernHeaderDropdowns and header.PrimarySortDropdown.SetWidth then
						header.PrimarySortDropdown:SetWidth(51)
					end
					header.PrimarySortDropdown:SetHeight(24)
				end
				if header.SecondarySortDropdown and header.PrimarySortDropdown then
					header.SecondarySortDropdown:ClearAllPoints()
					header.SecondarySortDropdown:SetPoint(
						"LEFT",
						header.PrimarySortDropdown,
						"RIGHT",
						classicSecondarySpacing,
						0
					)
					if useModernHeaderDropdowns and header.SecondarySortDropdown.SetWidth then
						header.SecondarySortDropdown:SetWidth(51)
					end
					header.SecondarySortDropdown:SetHeight(24)
				end
			else
				-- Retail: WowStyle1DropdownTemplate buttons are small (51px),
				-- so place them to the right of the SearchBox on the same row
				if header.QuickFilterDropdown then
					header.QuickFilterDropdown:ClearAllPoints()
					header.QuickFilterDropdown:SetPoint("LEFT", searchBox, "RIGHT", 5, 0)
					header.QuickFilterDropdown:SetHeight(24)
				end
				if header.PrimarySortDropdown and header.QuickFilterDropdown then
					header.PrimarySortDropdown:ClearAllPoints()
					header.PrimarySortDropdown:SetPoint("LEFT", header.QuickFilterDropdown, "RIGHT", 5, 0)
					header.PrimarySortDropdown:SetHeight(24)
				end
				if header.SecondarySortDropdown and header.PrimarySortDropdown then
					header.SecondarySortDropdown:ClearAllPoints()
					header.SecondarySortDropdown:SetPoint("LEFT", header.PrimarySortDropdown, "RIGHT", 5, 0)
					header.SecondarySortDropdown:SetHeight(24)
				end
			end

			-- CRITICAL FIX: Ensure SearchBox is visible in Normal Mode
			if not searchBox:IsShown() then
				searchBox:Show()
			end

			-- ALSO Ensure TabHeader is visible if on Friends Tab
			if isContactsTab and not frame.FriendsTabHeader:IsShown() then
				frame.FriendsTabHeader:Show()
			end
		end

		-- Restore ScrollFrame (Normal Mode usually has header space if not Simple)
		scrollFrame:ClearAllPoints()
		scrollFrame:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 4, -4)
		scrollFrame:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT", -22, 2)
	end
end

function FriendsList:UpdateScrollBoxExtent()
	local frame = BetterFriendsFrame
	if not frame or not frame.ScrollFrame then
		return
	end

	-- Update SearchBox state and anchors
	self:UpdateSearchBoxState()

	-- Retail: ScrollBox updates automatically with anchor changes
	-- We do NOT trigger FullUpdate here as it causes lag/delay (Regression Phase 21)
	-- Pass
end

function FriendsList:GetButtonWidth()
	local scrollBoxWidth = self.scrollBox and self.scrollBox.GetWidth and self.scrollBox:GetWidth()
	if scrollBoxWidth and scrollBoxWidth > 0 then
		return scrollBoxWidth
	end

	local frame = BetterFriendsFrame
	if not frame then
		return 398 -- Default width from XML
	end

	-- Frame width minus padding, scrollbar, and inset borders
	-- Frame width - left padding (8px) - right padding (6px) - scrollbar (22px) - inset borders (8px)
	local frameWidth = frame:GetWidth()
	local buttonWidth = frameWidth - 44

	-- Ensure minimum width
	if buttonWidth < 300 then
		buttonWidth = 300
	end

	return buttonWidth
end

function FriendsList:ApplyScrollInterpolation(scrollBox, scrollBar)
	if not BFL.IsMainline or not BFL.HasModernScrollBox then return false end
	local frame = BetterFriendsFrame
	scrollBox = scrollBox or (frame and frame.ScrollFrame and frame.ScrollFrame.ScrollBox) or self.scrollBox
	scrollBar = scrollBar or (frame and frame.MinimalScrollBar) or self.scrollBar
	if not (scrollBox and scrollBar and scrollBox.SetInterpolateScroll and scrollBar.SetInterpolateScroll) then return false end
	local DB = BFL:GetModule("DB")
	local enabled = DB and DB:Get("enableSmoothScrolling", false) == true or false
	scrollBox:SetInterpolateScroll(enabled)
	scrollBar:SetInterpolateScroll(enabled)
	if not enabled then
		local wasAnimating = false
		for _, control in ipairs({ scrollBox, scrollBar }) do
			-- GetScrollInterpolator creates one lazily. Inspect only an existing
			-- interpolator so the default immediate mode allocates no animation.
			local interpolator = control.interpolator
			if interpolator and interpolator.Cancel then
				wasAnimating = wasAnimating or (interpolator.GetInterpolateTo and interpolator:GetInterpolateTo() ~= nil)
				interpolator:Cancel()
			end
		end
		if wasAnimating and scrollBox.GetScrollPercentage and scrollBox.SetScrollPercentage and scrollBar.SetScrollPercentage then
			-- Native SetInterpolateScroll only changes a flag; it does not stop a
			-- running ticker. Freeze the visible content and align the thumb.
			local percentage = scrollBox:GetScrollPercentage()
			local immediate = true
			if ScrollBoxConstants and ScrollBoxConstants.NoScrollInterpolation ~= nil then
				immediate = ScrollBoxConstants.NoScrollInterpolation
			end
			scrollBox:SetScrollPercentage(percentage, immediate)
			scrollBar:SetScrollPercentage(percentage, immediate)
		end
	end
	return enabled
end

function FriendsList:InitializeScrollBox()
	local scrollFrame = BetterFriendsFrame.ScrollFrame
	if not scrollFrame then
		return
	end

	-- Classic: Use FauxScrollFrame approach
	if not BFL.HasModernScrollBox then
		-- BFL:DebugPrint("|cff00ffffFriendsList:|r Using Classic FauxScrollFrame mode")
		self:InitializeClassicScrollFrame(scrollFrame)
		return
	end

	-- Retail: Use modern ScrollBox system
	-- BFL:DebugPrint("|cff00ffffFriendsList:|r Using Retail ScrollBox mode")

	-- Create ScrollBox if it doesn't exist
	if not scrollFrame.ScrollBox then
		-- Create ScrollBox container (replaces FauxScrollFrame)
		local scrollBox = CreateFrame("Frame", nil, scrollFrame, "WowScrollBoxList")
		scrollBox:SetPoint("TOPLEFT", scrollFrame, "TOPLEFT", 0, 0)
		scrollBox:SetPoint("BOTTOMRIGHT", scrollFrame, "BOTTOMRIGHT", 0, 0)
		scrollFrame.ScrollBox = scrollBox
	end

	-- Use existing MinimalScrollBar (already defined in XML)
	local scrollBar = BetterFriendsFrame.MinimalScrollBar
	if not scrollBar then
		return
	end

	local scrollBox = scrollFrame.ScrollBox
	if self.scrollBox == scrollBox and self.scrollBar == scrollBar
		and self.scrollView and scrollBox:GetView() == self.scrollView then return end

	local view = CreateScrollBoxListLinearView()
	view:SetElementFactory(self:CreateElementFactory())
	view:SetElementResetter(FriendsList.ReleaseRowData)
	view:SetElementExtentCalculator(self:CreateExtentCalculator())

	-- Blizzard requires both controls to opt in before their initial binding.
	self:ApplyScrollInterpolation(scrollBox, scrollBar)
	if not BFL.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view) then return end
	-- The compatibility helper keeps the existing callbacks for an already bound pair.
	if scrollBox:GetView() ~= view then scrollBox:SetView(view) end

	self.scrollBox, self.scrollBar, self.scrollView = scrollBox, scrollBar, view
end

function FriendsList:InitializeClassicScrollFrame(scrollFrame) -- Store reference to scrollFrame for Classic mode
	if self.classicScrollFrame == scrollFrame and self.classicButtonPool then return end
	-- A different scroll frame owns different rows. Hide rows from the old host.
	if self.classicButtonPool then
		for _, button in ipairs(self.classicButtonPool) do
			button:Hide()
			button:SetParent(nil)
		end
	end
	if self.classicHeaderPool then
		for _, header in ipairs(self.classicHeaderPool) do
			header:Hide()
			header:SetParent(nil)
		end
	end
	if self.classicInviteHeaderPool then
		for _, b in ipairs(self.classicInviteHeaderPool) do
			b:Hide()
			b:SetParent(nil)
		end
	end
	if self.classicInviteButtonPool then
		for _, b in ipairs(self.classicInviteButtonPool) do
			b:Hide()
			b:SetParent(nil)
		end
	end
	if self.classicDividerPool then
		for _, b in ipairs(self.classicDividerPool) do
			b:Hide()
			b:SetParent(nil)
		end
	end

	self.classicScrollFrame = scrollFrame
	self.classicButtonPool = {}
	self.classicDisplayList = {}

	-- Create FauxScrollFrame if needed
	if not scrollFrame.FauxScrollFrame then
		-- Create the scroll frame
		local fauxScroll =
			CreateFrame("ScrollFrame", "BetterFriendsClassicScrollFrame", scrollFrame, "FauxScrollFrameTemplate")
		fauxScroll:SetPoint("TOPLEFT", scrollFrame, "TOPLEFT", 0, 0)
		-- Fix Phase 27: Remove double padding (ScrollFrame is already -22, so we don't need another -22 here)
		fauxScroll:SetPoint("BOTTOMRIGHT", scrollFrame, "BOTTOMRIGHT", 0, 0)
		scrollFrame.FauxScrollFrame = fauxScroll

		-- Z-Order Fix: Ensure ScrollBar (child of fauxScroll) is above content
		fauxScroll:SetFrameLevel(scrollFrame:GetFrameLevel() + 10)

		-- Fix ScrollBar Anchor: Re-anchor to be outside the list (in the reserved 22px space)
		-- Note: We removed SetClipsChildren(true) from the XML to allow this
		local scrollBar = _G[fauxScroll:GetName() .. "ScrollBar"] or _G["BetterFriendsClassicScrollFrameScrollBar"]
		if scrollBar then
			scrollBar:ClearAllPoints()
			scrollBar:SetPoint("TOPLEFT", fauxScroll, "TOPRIGHT", 0, -16)
			scrollBar:SetPoint("BOTTOMLEFT", fauxScroll, "BOTTOMRIGHT", 0, 16)
		end

		-- Explicitly disable clipping on the container to ensure ScrollBar (outside) is visible
		scrollFrame:SetClipsChildren(false)

		-- Set OnVerticalScroll handler
		fauxScroll:SetScript("OnVerticalScroll", function(self, offset)
			local compact = BFL.FriendsList.settingsCache.compactMode
			FauxScrollFrame_OnVerticalScroll(self, offset, compact and CLASSIC_COMPACT_BUTTON_HEIGHT or CLASSIC_BUTTON_HEIGHT, function()
				BFL.FriendsList:RenderClassicButtons()
			end)
		end)
	end

	-- Create content frame for buttons (same size as FauxScrollFrame)
	if not scrollFrame.ContentFrame then
		local content = CreateFrame("Frame", nil, scrollFrame)
		content:SetPoint("TOPLEFT", scrollFrame.FauxScrollFrame, "TOPLEFT", 0, 0)
		content:SetPoint("BOTTOMRIGHT", scrollFrame.FauxScrollFrame, "BOTTOMRIGHT", 0, 0)
		scrollFrame.ContentFrame = content

		-- Ensure content frame clips its children (buttons) so they don't overflow the viewport
		-- This prevents the "too long" list overlapping bottom buttons
		content:SetClipsChildren(true)

		-- Z-Order Fix: Ensure content is below ScrollBar
		content:SetFrameLevel(scrollFrame:GetFrameLevel() + 1)
	end

	-- Calculate how many buttons we need
	local frameHeight = scrollFrame:GetHeight() or 400
	local numButtons = math.ceil(frameHeight / CLASSIC_COMPACT_BUTTON_HEIGHT) + 5 -- +5 extra for variable heights (headers are smaller)
	numButtons = math.min(numButtons, CLASSIC_MAX_BUTTONS)

	-- Create button pool using friend button template
	for i = 1, numButtons do
		local button = CreateFrame(
			"Button",
			"BetterFriendsListButton" .. i,
			scrollFrame.ContentFrame,
			"BetterFriendsListButtonTemplate"
		)
		button:SetPoint("TOPLEFT", scrollFrame.ContentFrame, "TOPLEFT", 2, -((i - 1) * CLASSIC_BUTTON_HEIGHT)) -- 2px left padding
		button:SetPoint("RIGHT", scrollFrame.ContentFrame, "RIGHT", 5, 0) -- 12px - 2px right padding = 10px
		button:SetHeight(CLASSIC_BUTTON_HEIGHT)
		button.classicIndex = i
		button:Hide()

		-- Create selection highlight (Fix for Classic missing selection state)
		if not button.selectionHighlight then
			local selectionHighlight = button:CreateTexture(nil, "BACKGROUND")
			selectionHighlight:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
			selectionHighlight:SetBlendMode("ADD")
			selectionHighlight:SetAllPoints()
			selectionHighlight:SetVertexColor(0.510, 0.773, 1.0, 0.5)
			selectionHighlight:Hide()
			button.selectionHighlight = selectionHighlight
		end

		-- Create drag overlay (Fix for Classic missing drag visual)
		if not button.dragOverlay then
			local dragOverlay = button:CreateTexture(nil, "OVERLAY")
			dragOverlay:SetAllPoints()
			dragOverlay:SetColorTexture(1.0, 0.843, 0.0, 0.5) -- Gold with 50% alpha
			dragOverlay:SetBlendMode("ADD")
			dragOverlay:Hide()
			button.dragOverlay = dragOverlay
		end

		-- Create favorite icon (Fix for Classic)
		if not button.favoriteIcon then
			button.favoriteIcon = button:CreateTexture(nil, "OVERLAY")
			button.favoriteIcon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\star")
			button.favoriteIcon:Hide()
		end

		-- Enable drag handlers
		button:RegisterForDrag("LeftButton")
		button:SetScript("OnDragStart", Button_OnDragStart)
		button:SetScript("OnDragStop", Button_OnDragStop)
		button:HookScript("OnHide", FriendsList.CancelFriendDrag)

		-- FIX: Responsive Layout (Phase 28) - Classic Implementation
		-- Ensure text width updates when button width changes (e.g. resizing frame)
		if not button.resizeHooked then
			button:SetScript("OnSizeChanged", function(self, width, height)
				local padding = self.textRightPadding or 80 -- Default fallback
				local nameWidth = width - 44 - padding
				if nameWidth < 10 then
					nameWidth = 10
				end
				if self.Name then
					self.Name:SetWidth(nameWidth)
				end
				if self.Info then
					self.Info:SetWidth(nameWidth)
				end
			end)
			button.resizeHooked = true
		end

		self.classicButtonPool[i] = button
	end

	-- Also create group header buttons
	self.classicHeaderPool = {}
	for i = 1, numButtons do -- Dynamic pool size matching friend buttons (Fix for >10 groups)
		local header = CreateFrame(
			"Button",
			"BetterFriendsGroupHeader" .. i,
			scrollFrame.ContentFrame,
			"BetterFriendsGroupHeaderTemplate"
		)
		header:SetPoint("LEFT", scrollFrame.ContentFrame, "LEFT", 2, 0) -- 2px left padding
		header:SetPoint("RIGHT", scrollFrame.ContentFrame, "RIGHT", 3, 0) -- Match friend buttons
		header:SetHeight(22)
		header:Hide()
		self.classicHeaderPool[i] = header
	end

	-- Create invite header buttons (Phase 6 Fix)
	self.classicInviteHeaderPool = {}
	for i = 1, 5 do -- Max 5 invite headers (usually only 1)
		local header = CreateFrame(
			"Button",
			"BetterFriendsInviteHeader" .. i,
			scrollFrame.ContentFrame,
			"BFL_FriendInviteHeaderTemplate"
		)
		header:SetPoint("LEFT", scrollFrame.ContentFrame, "LEFT", 2, 0)
		header:SetPoint("RIGHT", scrollFrame.ContentFrame, "RIGHT", 3, 0)
		header:SetHeight(22)
		header:Hide()
		self.classicInviteHeaderPool[i] = header
	end

	-- Create invite buttons (Phase 6 Fix)
	self.classicInviteButtonPool = {}
	for i = 1, numButtons do -- Dynamic pool size (Fix for >10 invites)
		local button = CreateFrame(
			"Button",
			"BetterFriendsInviteButton" .. i,
			scrollFrame.ContentFrame,
			"BFL_FriendInviteButtonTemplate"
		)
		button:SetPoint("LEFT", scrollFrame.ContentFrame, "LEFT", 2, 0)
		button:SetPoint("RIGHT", scrollFrame.ContentFrame, "RIGHT", 3, 0)
		button:SetHeight(34)
		button:Hide()
		self.classicInviteButtonPool[i] = button
	end

	-- Create divider buttons (Phase 6 Fix)
	self.classicDividerPool = {}
	for i = 1, 5 do -- Max 5 dividers
		local divider =
			CreateFrame("Frame", "BetterFriendsDivider" .. i, scrollFrame.ContentFrame, "BetterFriendsDividerTemplate")
		divider:SetPoint("LEFT", scrollFrame.ContentFrame, "LEFT", 2, 0)
		divider:SetPoint("RIGHT", scrollFrame.ContentFrame, "RIGHT", 3, 0)
		divider:SetHeight(8)
		divider:Hide()
		self.classicDividerPool[i] = divider
	end

	-- BFL:DebugPrint(string.format("|cff00ffffFriendsList:|r Created Classic button pool with %d buttons", numButtons))
end

function FriendsList:InitializeFriendsWindowLayout()
	self:InitializeScrollBox()
	self:UpdateScrollBoxExtent()
	C_Timer.After(0.1, Timer_UpdateSearchBoxWidth)
end

function FriendsList:RefreshGroupHeadersAfterDisplayChange()
	if InCombatLockdown() or not (BetterFriendsFrame and BetterFriendsFrame:IsShown()) then return 0 end
	local count = 0
	local function Refresh(button, data)
		data = data or button.elementData
		if data and data.buttonType == BUTTON_TYPE_GROUP_HEADER and button:IsVisible() then
			self:UpdateGroupHeaderButton(button, data)
			count = count + 1
		end
	end
	if BFL.HasModernScrollBox and self.scrollBox and self.scrollBox.ForEachFrame then
		self.scrollBox:ForEachFrame(Refresh)
	else
		for _, button in ipairs(self.classicHeaderPool or {}) do Refresh(button) end
	end
	return count
end

function FriendsList:OnFriendsUIStyleChanged()
	if not BFL.HasModernScrollBox then return end
	local ignoreVisibility = self.styleRefreshIgnoreVisibility
	self.styleRefreshIgnoreVisibility = nil
	-- Modern card styling deliberately replaces several legacy compatibility
	-- regions after UpdateFriendButton records their values. Clear only those
	-- visual markers at a style boundary so the first row pass in the other
	-- style restores its real textures/colors instead of trusting stale metadata.
	if self.scrollBox and self.scrollBox.ForEachFrame then
		self.scrollBox:ForEachFrame(function(button)
			button.lastBgR = nil
			button.lastBgG = nil
			button.lastBgB = nil
			button.lastBgA = nil
			button.lastStatusVisual = nil
			button.lastInviteAtlas = nil
			button.lastClientProgram = nil
			button.lastGameIconAlpha = nil
			button.lastFontVersion = nil
			button.lastFavoriteIconStyle = nil
		end)
	end
	self.lastBuildSignature = nil
	self.lastBuildInputs = nil
	self.cachedDisplayList = nil
	self.cachedGroupedFriends = nil
	self.inactiveDisplayBuildList = nil
	self.activeProviderDisplayList = nil
	-- A new provider releases old row templates and rebuilds extents in the existing view.
	self.forceLayoutRebuild = true
	self:RenderDisplay(ignoreVisibility)
end

function FriendsList:UpdateSearchBoxWidth()
	local frame = BetterFriendsFrame
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() then
		return
	end
	-- Fix: Simple Mode and Classic checks
	local DB = GetDB()
	local simpleMode = DB and DB:Get("simpleMode", false)

	if simpleMode then
		return
	end
	if BFL.IsClassic then
		return
	end

	if not frame then
		-- BFL:DebugPrint("|cffff0000UpdateSearchBoxWidth: No frame|r")
		return
	end

	if not frame.FriendsTabHeader then
		-- BFL:DebugPrint("|cffff0000UpdateSearchBoxWidth: No FriendsTabHeader|r")
		return
	end

	local header = frame.FriendsTabHeader
	if not header.SearchBox then
		-- BFL:DebugPrint("|cffff0000UpdateSearchBoxWidth: No SearchBox|r")
		return
	end

	local frameWidth = frame:GetWidth()
	if not frameWidth or frameWidth <= 0 then
		return
	end

	-- Classic Mode: Fixed width to fit dropdowns
	if BFL.IsClassic then
		-- Let XML anchors handle width (Full Width)
		return
	end

	-- Fixed elements on the right side of the header:
	-- - QuickFilter dropdown (~125px)
	-- - Sort dropdown (~80px)
	-- Total reserved space: ~205px (with padding)
	local isFlatThemeActive = BFL.UsesFlatTheme and BFL:UsesFlatTheme()
	local dropdownWidth = 51
	local dropdownSpacing = 5
	local rowLeftOffset = (header.SearchBox and header.SearchBox.BFL_NormalModeRowLeftOffset)
		or (isFlatThemeActive and 4 or 9.5)
	local rowRightPadding = isFlatThemeActive and 4 or 27
	local fixedElementsWidth = (dropdownWidth * 3) + (dropdownSpacing * 3) + rowLeftOffset + rowRightPadding
	local availableWidth = frameWidth - fixedElementsWidth
	if frame.Inset and frame.Inset.GetWidth then
		local insetWidth = frame.Inset:GetWidth()
		if insetWidth and insetWidth > 0 then
			availableWidth = insetWidth - rowLeftOffset - rowRightPadding - (dropdownWidth * 3) - (dropdownSpacing * 3)
		end
	end

	-- Clamp SearchBox to functional minimum (175px)
	-- NO MAXIMUM: Scale up to max frame width (800px - 205px = 595px)
	-- This allows SearchBox to grow with frame width for better UX
	local minSearchBoxWidth = 175

	if availableWidth < minSearchBoxWidth then
		availableWidth = minSearchBoxWidth
	end

	local lastWidth = header.SearchBox.BFL_LastWidth
	if lastWidth and math.abs(lastWidth - availableWidth) < 0.5 then
		return
	end

	-- Apply new width
	header.SearchBox:SetWidth(availableWidth)
	header.SearchBox.BFL_LastWidth = availableWidth

	-- BFL:DebugPrint(string.format("|cff00ffffFriendsList:|r SearchBox width updated: %.1fpx (frame width: %.1fpx)",
	-- 	availableWidth, frameWidth))
end
