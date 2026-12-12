local _, namespace = ...
local BFL = namespace.BFL
local FriendsUI = BFL:GetModule("FriendsUI")
local ApplyAtlasTexture, ApplyBattleNetActionTheme, ApplySectionIcon, ApplySolidTextureColor,
	ApplyThemedFontColor, GetDB, GetL, GetSideTabIcon, SECTION_BY_ID, SECTION_DEFINITIONS, STYLE_MODERN,
	STYLE_TABLE, SafeShow = BFL.DeferredViewsSources.FriendsUIWindow()
BFL.DeferredViewsSources.FriendsUIWindow = nil

function FriendsUI:CreateNavigationTabs()
	if self.sideTabs or not self.root then
		return
	end
	self.sideTabs = {}
	for index, definition in ipairs(SECTION_DEFINITIONS) do
		local tab = CreateFrame("Button", nil, self.root, "BFLModernSideTabTemplate")
		tab.BFL_DarkManagedSubtree = true
		tab.BFL_SideTabInnerEdge = self:GetSideTabPosition() == "left" and "RightEdge" or "LeftEdge"
		tab.sectionID = definition.id
		tab.activeAtlas = definition.activeAtlas
		tab.inactiveAtlas = definition.inactiveAtlas
		tab.fallbackTexture = definition.fallback
		-- Native mouse handlers reset icon anchors to the right-hand artwork.
		-- These hooks affect only BFL-owned tabs and preserve readable icons/counts.
		tab:HookScript("OnMouseDown", function(button, mouseButton)
			if mouseButton == "LeftButton" then self:AnchorSideTabContents(button, definition, true) end
		end)
		tab:HookScript("OnMouseUp", function(button, mouseButton)
			if mouseButton == "LeftButton" then self:AnchorSideTabContents(button, definition) end
		end)
		local onClick = function(button)
			self:SelectSection(button.sectionID)
		end
		if tab.SetCustomOnMouseUpHandler then
			tab:SetCustomOnMouseUpHandler(function(button, mouseButton, upInside)
				if mouseButton == "LeftButton" and upInside then
					onClick(button)
				end
			end)
		else
			tab:SetScript("OnClick", onClick)
		end
		tab:SetScript("OnEnter", function(button)
			local _, themed = self:GetModernThemeColors()
			if button:IsEnabled() and not themed and button.HighlightTexture then
				button.HighlightTexture:Show()
			end
			GameTooltip:SetOwner(button, self:GetSideTabPosition() == "left" and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
			GameTooltip:SetText(button.tooltipText or button.sectionID)
			if button.disabledReason then
				if GameTooltip_AddErrorLine then
					GameTooltip_AddErrorLine(GameTooltip, button.disabledReason)
				else
					GameTooltip:AddLine(button.disabledReason, 1, 0.1, 0.1, true)
				end
			end
			GameTooltip:Show()
		end)
		tab:SetScript("OnLeave", function(button)
			local _, themed = self:GetModernThemeColors()
			if not themed and button.HighlightTexture then
				button.HighlightTexture:Hide()
			end
			GameTooltip_Hide()
		end)
		self.sideTabs[index] = tab
		definition.tab = tab
		if definition.id == "recent_allies" then
			local recentAllies = BFL:GetModule("RecentAllies")
			if recentAllies and recentAllies.BindNativeLoadTab then
				recentAllies:BindNativeLoadTab(tab)
			end
		end
	end
end

function FriendsUI:ApplySideTabDirection(tab)
	local left = self:GetSideTabPosition() == "left"
	-- Mirror decorative chrome only. Forever's MaskTexture clips the readable
	-- icon; converting its atlas into raw sprite-sheet UVs can hide that icon.
	for _, key in ipairs({ "Background", "SelectedTexture", "HighlightTexture", "TabGlow" }) do
		local texture = tab[key]
		if texture and texture.GetTexCoord and texture.SetTexCoord then
			local state = texture.BFL_SideTabCoordinates
			local atlas = texture.GetAtlas and texture:GetAtlas()
			local info = atlas and BFL.GetAtlasInfo and BFL.GetAtlasInfo(atlas)
			if info and (info.file or info.filename) then
				state = { atlas = atlas, file = info.file or info.filename,
					normal = { info.leftTexCoord, info.topTexCoord, info.leftTexCoord, info.bottomTexCoord,
						info.rightTexCoord, info.topTexCoord, info.rightTexCoord, info.bottomTexCoord } }
				texture.BFL_SideTabCoordinates = state
			end
			local fileID = texture.GetTextureFileID and texture:GetTextureFileID()
			local filePath = texture.GetTextureFilePath and texture:GetTextureFilePath()
			-- Use the atlas's own file and exact rectangle for the mirrored art.
			-- Returning right restores SetAtlas, including its native sampling state.
			-- A skin's replacement color/texture must never resurrect native chrome.
			if state and (atlas == state.atlas or fileID == state.file or filePath == state.file) then
				if left then
					local c = state.normal
					texture:SetTexture(state.file)
					texture:SetTexCoord(c[5], c[1], c[2], c[4])
				elseif not atlas then
					local restored = BFL.SetTextureOrAtlas(texture, state.atlas, state.file, false, {
						resetTexCoords = true,
					})
					if not restored then
						local c = state.normal
						texture:SetTexCoord(c[1], c[5], c[2], c[4])
					end
				end
			end
		end
	end
end

function FriendsUI:LayoutNavigationTabs(sectionIDs, themed)
	if not self.sideTabs then
		return
	end
	if themed == nil then
		local palette
		palette, themed = self:GetModernThemeColors()
		themed = themed and not palette.preserveNativeSideTabs
	end
	local orderedSections = sectionIDs
	if not orderedSections then
		orderedSections = {}
		for _, sectionID in ipairs(self:GetFriendTabOrder()) do
			local definition = SECTION_BY_ID[sectionID]
			local tab = definition and definition.tab
			if tab and tab.IsShown and tab:IsShown() then
				orderedSections[#orderedSections + 1] = sectionID
			end
		end
	end
	local left = self:GetSideTabPosition() == "left"
	local elvui = self.currentTheme == "elvui"
	local point, relativePoint = left and "TOPRIGHT" or "TOPLEFT", left and "TOPLEFT" or "TOPRIGHT"
	local offset = self:GetNavigationTabOffsetX(themed)
	local previous
	for _, sectionID in ipairs(orderedSections) do
		local definition = SECTION_BY_ID[sectionID]
		local tab = definition and definition.tab
		if tab then
			tab.BFL_SideTabInnerEdge = left and "RightEdge" or "LeftEdge"
			self:ApplySideTabDirection(tab)
			self:AnchorSideTabContents(tab, definition)
			tab:ClearAllPoints()
			if previous then
				tab:SetPoint(point, previous, left and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, elvui and -1 or -3)
			else
				tab:SetPoint(
					point,
					BetterFriendsFrame,
					relativePoint,
					left and -offset or offset,
					elvui and -1 or -122
				)
			end
			previous = tab
		end
	end
	local frameSettings = BFL:GetModule("FrameSettings")
	if frameSettings and frameSettings.db then frameSettings:ApplyClamping() end
end

function FriendsUI:UpdateSideTabContents(tab, definition, count, selected, skinSideTabs)
	if tab.SelectedTexture then
		tab.SelectedTexture:SetShown(selected)
	end
	local icon = GetSideTabIcon(tab)
	ApplySectionIcon(icon, definition, selected)
	if icon then
		icon:SetAlpha(tab:IsEnabled() and 1 or 0.5)
	end
	if tab.Count then
		tab.Count:SetDrawLayer("OVERLAY", 5)
		tab.Count:SetShown(count > 0)
		tab.Count:SetText(count > 0 and count or "")
		if icon then
			local offsetX, offsetY = 0, count > 0 and 5 or 0
			if not skinSideTabs then
				offsetX, offsetY = self:GetSideTabIconAnchorOffsets(tab, definition, count > 0)
			end
			icon:ClearAllPoints()
			icon:SetPoint("CENTER", tab, "CENTER", offsetX, offsetY)
		end
	end
end

function FriendsUI:UpdateStyleSwitchButton(bar)
	bar = bar or self.root and self.root.BattleNetBar
	local button = bar and bar.StyleSwitchButton
	if not button then return end
	local db = GetDB()
	if not (self:IsModernActive() and self:IsTableStyleSelectable() and db and db.showInterfaceStyleSwitch == true) then
		button:Hide()
		return
	end
	if not button.bflStyleSwitchInitialized then
		button:SetScript("OnClick", function()
			if self:SetStyle(self:IsTableActive() and STYLE_MODERN or STYLE_TABLE) then
				local settings = BFL:GetModule("Settings")
				if settings and settings.RefreshGeneralTab then settings:RefreshGeneralTab() end
			end
		end)
		button:SetScript("OnEnter", function(owner)
			GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
			GameTooltip:SetText(owner.tooltipText)
			GameTooltip:Show()
		end)
		button:SetScript("OnLeave", GameTooltip_Hide)
		button.bflStyleSwitchInitialized = true
	end
	local target = self:IsTableActive() and STYLE_MODERN or STYLE_TABLE
	local label = target == STYLE_TABLE and GetL().TABLE_STYLE or GetL().SETTINGS_FRIENDS_UI_STYLE_MODERN
	button.tooltipText = string.format(GetL().TABLE_SWITCH_TO, label)
	button.Icon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\" .. (target == STYLE_TABLE and "table.blp" or "layout.blp"))
	button:SetSize(bar.MenuButton:GetSize())
	button:ClearAllPoints()
	button:SetPoint("RIGHT", bar.MenuButton, "LEFT", -5, 0)
	ApplyBattleNetActionTheme(button, self:GetModernThemeColors())
	button:Show()
	return button
end

function FriendsUI:InitializeRequestHeader(button, elementData)
	if button and button.ButtonText then
		button.ButtonText:SetText(elementData.headerText or "")
	end
end

function FriendsUI:InitializeRequestCard(button, elementData)
	button.inviteIndex = elementData.inviteIndex
	button.inviteID = elementData.inviteID
	button.accountName = elementData.accountName
	button.Name:SetText(elementData.accountName or UNKNOWN)
	button.FriendType:SetText(self:GetFriendLevelLabel(elementData.friendLevel))
	local age
	if elementData.creationTimestamp and SecondsToTime then
		age = SecondsToTime(math.max(0, time() - elementData.creationTimestamp))
	end
	button.RequestTimestamp:SetText(age and string.format(GetL().FRIENDS_UI_REQUEST_RECEIVED or "%s ago", age) or "")
	button.AcceptButton:SetText(ACCEPT or GetL().ACCEPT or "Accept")
	button.AcceptButton:SetScript("OnClick", function()
		if self:RemoveMockInvite(button.inviteID, true) then
			-- The deterministic preview fixture is local and must never call the live API.
			self:RefreshRequests()
		elseif BNAcceptFriendInvite and button.inviteID then
			BNAcceptFriendInvite(button.inviteID)
			-- Event delivery normally schedules this first; keep a coalesced fallback
			-- for clients that do not emit BN_FRIEND_INVITE_REMOVED immediately.
			self:ScheduleRequestsRefresh(false)
		end
	end)
	button.DeclineButton.inviteIndex = button.inviteIndex
	button.DeclineButton.inviteID = button.inviteID
	button.DeclineButton.accountName = button.accountName
	button.DeclineButton.friendLevel = elementData.friendLevel
	self:SetupRequestDeclineButton(button.DeclineButton)
	ApplyAtlasTexture(button.Background, self:IsTitleInvite(elementData.friendLevel) and "friends-card-default" or "friends-card-battleNet")
	self:StyleRequestCard(button)
end

function FriendsUI:InitializeRequestsScrollBox()
	if self.requestsInitialized or not (self.root and BFL.HasModernScrollBox) then
		return
	end
	local root = self.root
	local requests = root.RequestsFrame
	if not requests then
		requests = CreateFrame("Frame", nil, root, "BFLModernFriendRequestsTemplate")
		root.RequestsFrame = requests
	end
	local view = CreateScrollBoxListLinearView()
	view:SetElementFactory(function(factory, elementData)
		if elementData and elementData.headerText then
			factory("BFLModernFriendRequestHeaderTemplate", function(button, data)
				self:InitializeRequestHeader(button, data)
			end)
		elseif elementData and elementData.isSpacer then
			factory("BFLModernFriendRequestSpacerTemplate")
		else
			factory("BFLModernFriendRequestCardTemplate", function(button, data)
				self:InitializeRequestCard(button, data)
			end)
		end
	end)
	view:SetElementExtentCalculator(function(_, elementData)
		local function Scale(value)
			if TextSizeManager and TextSizeManager.GetScaledValue then
				return TextSizeManager:GetScaledValue(value)
			end
			return value
		end
		if elementData and elementData.headerText then
			return Scale(24)
		elseif elementData and elementData.isSpacer then
			return Scale(2)
		end
		return Scale(70)
	end)
	BFL.InitScrollBoxListWithScrollBar(requests.ScrollBox, requests.ScrollBar, view)
	self.requestsView = view
	self.requestsInitialized = true
	requests.EmptyLabel:SetText(GetL().FRIENDS_UI_REQUESTS_EMPTY or "No pending friend requests")
	local warning = requests.RealIDWarning
	local scrollableWarningText = warning.ScrollableWarningText
	local warningScrollBox = scrollableWarningText and scrollableWarningText.GetScrollBox and scrollableWarningText:GetScrollBox()
	if
		warningScrollBox
		and warning.ScrollBar
		and ScrollUtil
		and ScrollUtil.RegisterScrollBoxWithScrollBar
		and not warning.BFL_ScrollBoxRegistered
	then
		ScrollUtil.RegisterScrollBoxWithScrollBar(warningScrollBox, warning.ScrollBar)
		warning.BFL_ScrollBoxRegistered = true
	end
	if warningScrollBox and warningScrollBox.SetEdgeFadeLength then
		warningScrollBox:SetEdgeFadeLength(10)
	end
	local warningText = scrollableWarningText and scrollableWarningText.GetFontString and scrollableWarningText:GetFontString()
	warning.Text = warningText
	if warningText and warningText.SetJustifyH then
		warningText:SetJustifyH("CENTER")
	end
	if scrollableWarningText and scrollableWarningText.SetText then
		scrollableWarningText:SetText(
		SOCIAL_UI_FRIEND_REQUESTS_REAL_ID_WARNING
			or GetL().FRIENDS_UI_REAL_ID_WARNING
			or "Real ID requests reveal your real name."
		)
	end
	if warningText and warningText.SetTextColor then
		warningText:SetTextColor(1, 1, 1, 1)
	end
	ApplyAtlasTexture(warning.PlayerIcon, "friends-icon-addFriend", "Interface\\AddOns\\BetterFriendlist\\Icons\\user-plus.blp")
	ApplyAtlasTexture(warning.BattleNetIcon, "friends-icon-addFriend-logo-battleNet", "Interface\\AddOns\\BetterFriendlist\\Icons\\star.blp")
	warning.ContinueButton:SetText(CONTINUE or GetL().CONTINUE or "Continue")
	warning:EnableMouse(true)
	if warning.EnableMouseWheel then
		warning:EnableMouseWheel(true)
	end
	if not warning.BFL_OverlayLayoutHooked then
		warning.BFL_OverlayLayoutHooked = true
		warning:HookScript("OnShow", function()
			self:LayoutRealIDWarning()
		end)
	end
	warning.ContinueButton:SetScript("OnClick", function()
		if SetCVar then
			SetCVar("pendingInviteInfoShown", "1")
		end
		warning:Hide()
		self:LayoutRequestsFrame()
	end)
	local palette, themed = self:GetModernThemeColors()
	self:ApplyRealIDWarningTheme(palette, self.currentTheme)
	ApplyThemedFontColor(requests, requests.EmptyLabel, palette.disabledText, themed)
	ApplyThemedFontColor(warning, warning.Text, palette.text, themed)
	local elvUI = BFL:GetModule("ElvUISkin")
	if elvUI and elvUI.RefreshModernSkin then elvUI:RefreshModernSkin() end
	local eui = BFL:GetModule("EllesmereUISkin")
	if eui and eui.RefreshMainFrame then eui:RefreshMainFrame("friend-requests") end
end

function FriendsUI:ApplyModernDirectoryGeometry(sectionID)
	if not BetterFriendsFrame then return end
	local renderer = self.windowRenderer
	if not renderer then
		if not BFL:LoadDeferredViews() then return end
		renderer = self.windowRenderer
	end
	return renderer.ApplyModernDirectoryGeometry(self, sectionID)
end

function FriendsUI:ApplyModernRaidGeometry()
	if not BetterFriendsFrame then return end
	local renderer = self.windowRenderer
	if not renderer then
		if not BFL:LoadDeferredViews() then return end
		renderer = self.windowRenderer
	end
	return renderer.ApplyModernRaidGeometry(self)
end

function FriendsUI:ApplyRealIDWarningTheme(palette, theme)
	local warning = self.root and self.root.RequestsFrame and self.root.RequestsFrame.RealIDWarning
	if not (warning and warning.Background) then
		return
	end
	self:LayoutRealIDWarning()
	local color = self:GetRealIDWarningBackgroundColor(palette, theme)
	ApplySolidTextureColor(warning.Background, color)
	warning.BFL_RealIDWarningBackgroundColor = color
end

function FriendsUI:ApplyModernScrollBarGeometry(sectionID)
	if not BetterFriendsFrame then return end
	local renderer = self.windowRenderer
	if not renderer then
		if not BFL:LoadDeferredViews() then return end
		renderer = self.windowRenderer
	end
	return renderer.ApplyModernScrollBarGeometry(self, sectionID)
end

function FriendsUI:UpdateLegacyRecruitmentButtonVisibility()
	if self:IsModernActive() or not BetterFriendsFrame then
		return
	end
	local frame = BetterFriendsFrame
	local header = frame.FriendsTabHeader
	local bottomSelection = PanelTemplates_GetSelectedTab and PanelTemplates_GetSelectedTab(frame) or frame.selectedTab or 1
	local topSelection = header and PanelTemplates_GetSelectedTab and PanelTemplates_GetSelectedTab(header)
		or (header and header.selectedTab)
		or 1
	local capabilities = self:GetCapabilities()
	local shouldShow = bottomSelection == 1
		and topSelection == 3
		and capabilities.recruit_a_friend == true
		and frame.RecruitAFriendFrame
		and frame.RecruitAFriendFrame:IsShown()

	-- RAF swaps the action button object for Modern. Its proxy state must never
	-- leak back into Legacy when another top tab is active.
	SafeShow(frame.bflModernRecruitmentButton, false)
	SafeShow(frame.RecruitmentButton, shouldShow == true)
end

function FriendsUI:ApplyModernContentLayout(sectionID, skipNavigationRefresh)
	if not BetterFriendsFrame then return end
	local renderer = self.windowRenderer
	if not renderer then
		if not BFL:LoadDeferredViews() then return end
		renderer = self.windowRenderer
	end
	return renderer.ApplyModernContentLayout(self, sectionID, skipNavigationRefresh)
end

function FriendsUI:ApplyModernLayout()
	if not BetterFriendsFrame then return end
	local renderer = self.windowRenderer
	if not renderer then
		if not BFL:LoadDeferredViews() then return end
		renderer = self.windowRenderer
	end
	return renderer.ApplyModernLayout(self)
end

function FriendsUI:RestoreLegacyLayout()
	if not BetterFriendsFrame then return end
	local renderer = self.windowRenderer
	if not renderer then
		if not BFL:LoadDeferredViews() then return end
		renderer = self.windowRenderer
	end
	return renderer.RestoreLegacyLayout(self)
end

function FriendsUI:InitializeFriendsWindow(frame)
	if self.windowInitialized then return end
	self.windowInitialized = true
	frame:HookScript("OnShow", function()
		self.effectiveStyleDirty = nil
		self:RefreshEffectiveStyleOnShow()
		if self.battleTagDirty then
			self:RefreshBattleTag()
		end
		if self.textScaleDirty then
			self:OnTextScaleUpdated()
		end
		if self.navigationDirty then
			self:RefreshNavigation()
		end
		if self.requestsRefreshDirty then
			local showNewInvite = self.pendingRequestsRefreshNewInvite == true
			self.pendingRequestsRefreshNewInvite = nil
			self:RefreshRequests(showNewInvite)
		end
	end)
end
