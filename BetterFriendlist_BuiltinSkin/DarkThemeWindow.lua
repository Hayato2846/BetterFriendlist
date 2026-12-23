local _, namespace = ...
local BFL = namespace.BFL

local function InstallWindowSkin(DarkTheme)
	local GetArtworkAlpha, GetEngine, GetScrollFrameScrollBar, HideClassicPortraitTexture, HideFieldChrome,
			HideFrameChrome, IsModernFriendsUIActive, RefreshScrollBarSteppers, RestoreClassicRaidRoleIcons,
			ScheduleClassicPortraitHide, SetObjectShown, SkinButtonField, SkinColumnHeaderField, SkinDropdownField,
			SkinEditBoxField, SkinField, SkinFrameByName, SkinModernButton, SkinModernButtonField, SkinTabListScrollBar = BFL.DeferredViewsSources.DarkTheme()
	BFL.DeferredViewsSources.DarkTheme = nil

	local WHO_COLUMN_HEADER_HEIGHT = 28

	local WHO_COLUMN_HEADER_OVERLAP = -1

	local WHO_CLASSIC_DROPDOWN_X_OFFSET = -12

	local WHO_CLASSIC_COLUMN_HEADER_OFFSET_Y = 30

	local WHO_CLASSIC_COLUMN_HEADER_TEXT_OFFSET_Y = 0

	local WHO_CLASSIC_DROPDOWN_TEXT_OFFSET_X = -7

	local WHO_LIST_INSET_PADDING = 4

	local WHO_SCROLLBAR_RESERVE = 24

	local WHO_SCROLLBAR_OFFSET_X = 1

	local CLASSIC_SEARCH_OFFSET_Y = 4

	local CLASSIC_SEARCH_SIMPLE_TOP_Y = -1

	local CLASSIC_SEARCH_NORMAL_TOP_Y = 50 + CLASSIC_SEARCH_OFFSET_Y

	local CLASSIC_SEARCH_SIMPLE_LEFT_OFFSET_X = 8

	local CLASSIC_SEARCH_NORMAL_LEFT_OFFSET_X = 9.5

	local CLASSIC_SEARCH_RIGHT_OFFSET_X = -24

	local CLASSIC_BOTTOM_TAB_GAP = 0

	local CLASSIC_BOTTOM_TAB_OFFSET_Y = -28

	local QUICK_JOIN_CONTENT_OFFSET_Y = -6

	local QUICK_JOIN_REQUEST_BUTTON_OFFSET_X = 1

	local QUICK_JOIN_REQUEST_BUTTON_OFFSET_Y = 1

	local function GetAvatarAlpha(defaultAlpha)
		local ThemePalette = BFL:GetModule("ThemePalette")
		if ThemePalette and ThemePalette.GetAvatarAlpha then
			return ThemePalette:GetAvatarAlpha(defaultAlpha or 1)
		end
		return defaultAlpha or 1
	end

	local function IsShown(frame)
		if not frame then
			return false
		end
		if frame.IsShown then
			return frame:IsShown() == true
		end
		return true
	end

	local IsModernDropdown = BFL.IsModernDropdown

	local function GetSelectedPanelTab(frame)
		if not frame then
			return nil
		end
		return (PanelTemplates_GetSelectedTab and PanelTemplates_GetSelectedTab(frame)) or frame.selectedTab
	end

	local function BuildSkinKey(...)
		local key = ""
		for i = 1, select("#", ...) do
			key = key .. ":" .. tostring(select(i, ...))
		end
		return key
	end

	local function LayoutClassicScrollBarTrack(engine, scrollBar)
		if not (BFL.IsClassic and engine and scrollBar) then
			return
		end
		local style = BFL:GetModule("ScrollbarStyle")
		if style and style:IsModern(scrollBar) then return end

		local topStepper = scrollBar.Back or scrollBar.ScrollUpButton
		local bottomStepper = scrollBar.Forward or scrollBar.ScrollDownButton
		local track = scrollBar.Track
		if engine.DampenFrameTextures then
			engine:DampenFrameTextures(scrollBar.Background, 0, 3)
			engine:DampenFrameTextures(scrollBar.ScrollBarBackground, 0, 3)
		end
		if engine.SetTextureAlpha then
			engine:SetTextureAlpha(scrollBar, scrollBar.trackBG, 0)
			if track and not track.GetChildren then
				engine:SetTextureAlpha(scrollBar, track, 0)
			end
		end
		if topStepper then
			engine:SetFrameSize(topStepper, 22, 16)
			engine:SetFramePoints(topStepper, {
				{ "TOP", scrollBar, "TOP", 0, 0 },
			})
		end
		if bottomStepper then
			engine:SetFrameSize(bottomStepper, 22, 16)
			engine:SetFramePoints(bottomStepper, {
				{ "BOTTOM", scrollBar, "BOTTOM", 0, 0 },
			})
		end
		if track and topStepper and bottomStepper and track.GetChildren then
			engine:DampenFrameTextures(track, 0, 1)
			engine:SkinFrame(track, "scrollbar", { stripTextures = true, textureAlpha = 0 })
			engine:SetFramePoints(track, {
				{ "TOP", topStepper, "BOTTOM", 0, 0 },
				{ "BOTTOM", bottomStepper, "TOP", 0, 0 },
			})
			if track.BFL_DarkBackdrop then
				engine:SetFramePoints(track.BFL_DarkBackdrop, {
					{ "TOPLEFT", track, "TOPLEFT", 0, 0 },
					{ "BOTTOMRIGHT", track, "BOTTOMRIGHT", 0, 0 },
				})
			end
		end
		if scrollBar.BFL_DarkBackdrop and topStepper and bottomStepper then
			engine:SetFramePoints(scrollBar.BFL_DarkBackdrop, {
				{ "TOPLEFT", topStepper, "BOTTOMLEFT", 0, 0 },
				{ "BOTTOMRIGHT", bottomStepper, "TOPRIGHT", 0, 0 },
			})
		end
		RefreshScrollBarSteppers(engine, scrollBar)
	end

	local function SkinWhoListScrollBar(engine, who, scrollBar, opts)
		if not engine or not who or not who.ScrollBox or not scrollBar then
			return
		end

		opts = opts or {}
		local topFrame = who.ClassHeader or who.ScrollBox
		scrollBar.BFL_DarkWideScrollbar = true
		engine:SetFramePoints(scrollBar, {
			{ "TOPLEFT", topFrame, "TOPRIGHT", opts.scrollTopX or WHO_SCROLLBAR_OFFSET_X, opts.scrollTopY or 0 },
			{ "BOTTOMLEFT", who.ScrollBox, "BOTTOMRIGHT", opts.scrollBottomX or WHO_SCROLLBAR_OFFSET_X, opts.scrollBottomY or 0 },
		})
		engine:SkinScrollBar(scrollBar)
	end

	local function SkinTabListSurface(engine, container, scrollBox, scrollBar, opts)
		if not engine or not container or not scrollBox then
			return
		end

		HideFrameChrome(engine, container)
		engine:SkinFrame(scrollBox, "inset", { stripTextures = true, textureAlpha = 0 })
		SkinTabListScrollBar(engine, scrollBox, scrollBar, opts)
	end

	local function SkinNativeTextureButtonField(engine, parent, key)
		if parent and parent[key] and engine.SkinNativeTextureButton then
			engine:SkinNativeTextureButton(parent[key])
		end
	end

	local function SkinRaidAssistCheckButtonField(engine, parent, key)
		if parent and parent[key] then
			local checkButton = parent[key]
			checkButton.BFL_DarkNoCheckChrome = nil
			checkButton.BFL_DarkCompactCheckButton = nil
			checkButton.BFL_DarkCheckButtonInsets = { left = 1, right = 1, top = -1, bottom = -1 }
			checkButton.BFL_DarkCheckButtonNormalAlpha = 0
			checkButton.BFL_DarkCheckButtonPushedAlpha = 0
			checkButton.BFL_DarkCheckButtonDisabledAlpha = 0
			checkButton.BFL_DarkCheckButtonHighlightAlpha = 0.10
			engine:SetFrameSize(checkButton, 24, 24)
			engine:SkinCheckButton(checkButton)
		end
	end

	local function SkinTabField(engine, parent, key)
		if parent and parent[key] then
			engine:SkinTab(parent[key])
		end
	end

	local function SkinIconButtonField(engine, parent, key, opts)
		if parent and parent[key] then
			engine:SkinIconButton(parent[key], nil, opts)
		end
	end

	local function LayoutClassicBottomTabs(engine, frame)
		if not BFL.IsClassic or not engine or not frame then
			return
		end

		local previousTab
		for i = 1, 4 do
			local tab = frame["BottomTab" .. i] or _G["BetterFriendsFrameBottomTab" .. i]
			if tab and tab.IsShown and tab:IsShown() then
				if previousTab then
					engine:SetFramePoints(tab, {
						{ "LEFT", previousTab, "RIGHT", CLASSIC_BOTTOM_TAB_GAP, 0 },
					})
				else
					engine:SetFramePoints(tab, {
						{ "BOTTOMLEFT", frame, "BOTTOMLEFT", 5, CLASSIC_BOTTOM_TAB_OFFSET_Y },
					})
				end
				previousTab = tab
			end
		end
	end

	local function GetControlText(control)
		if not control then
			return nil
		end
		if control.Text then
			return control.Text
		end
		if control.GetFontString then
			local fontString = control:GetFontString()
			if fontString then
				return fontString
			end
		end
		local name = control.GetName and control:GetName()
		return name and _G[name .. "Text"] or nil
	end

	local function OffsetControlText(engine, control, xOffset, yOffset)
		local text = GetControlText(control)
		if text and engine and engine.OffsetRegionPoints then
			engine:OffsetRegionPoints(control, text, xOffset or 0, yOffset or 0)
		end
	end

	local function AdjustClassicWhoColumnHeaderText(engine, who)
		if not (BFL.IsClassic and engine and who) then
			return
		end
		OffsetControlText(engine, who.NameHeader, 0, WHO_CLASSIC_COLUMN_HEADER_TEXT_OFFSET_Y)
		OffsetControlText(engine, who.ColumnDropdown, WHO_CLASSIC_DROPDOWN_TEXT_OFFSET_X, WHO_CLASSIC_COLUMN_HEADER_TEXT_OFFSET_Y)
		OffsetControlText(engine, who.LevelHeader, 0, WHO_CLASSIC_COLUMN_HEADER_TEXT_OFFSET_Y)
		OffsetControlText(engine, who.ClassHeader, 0, WHO_CLASSIC_COLUMN_HEADER_TEXT_OFFSET_Y)
	end

	local function IsSimpleModeEnabled()
		local DB = BFL and BFL.GetModule and BFL:GetModule("DB")
		if DB and DB.Get then
			return DB:Get("simpleMode", false) == true
		end
		return BetterFriendlistDB and BetterFriendlistDB.simpleMode == true
	end

	local DARK_PORTRAIT_SIZE = 42

	local DARK_PORTRAIT_OFFSET_X = 8

	local DARK_PORTRAIT_OFFSET_Y = -6

	local function RestorePortraitArtwork(engine, frame)
		if not frame then
			return
		end
		local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
		local modern = FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive()
		if modern then
			local avatarAlpha = GetAvatarAlpha(1)
			SetObjectShown(engine, frame, frame.PortraitIcon, false)
			SetObjectShown(engine, frame, frame.PortraitMask, false)
			SetObjectShown(engine, frame, frame.PortraitButton, false)
			local modernPortrait = FriendsUI.root and FriendsUI.root.PortraitOverlay
			if modernPortrait then
				modernPortrait:SetAlpha(avatarAlpha)
				SetObjectShown(engine, modernPortrait, modernPortrait, not IsSimpleModeEnabled() and avatarAlpha > 0)
			end
			return
		end

		local portraitButton = frame.PortraitButton
		local avatarAlpha = GetAvatarAlpha(1)
		local showPortrait = not IsSimpleModeEnabled() and avatarAlpha > 0
		if portraitButton then
			portraitButton.BFL_DarkInvisibleOverlayButton = true
			if engine then
				engine:RestoreFrame(portraitButton)
			end
			if portraitButton.SetAlpha then
				portraitButton:SetAlpha(avatarAlpha)
			end

			if BFL.IsClassic then
				HideClassicPortraitTexture(engine, frame, portraitButton)
			end

			if showPortrait then
				if engine then
					engine:SetFrameSize(portraitButton, DARK_PORTRAIT_SIZE, DARK_PORTRAIT_SIZE)
					engine:SetFramePoints(portraitButton, {
						{ "TOPLEFT", frame, "TOPLEFT", DARK_PORTRAIT_OFFSET_X, DARK_PORTRAIT_OFFSET_Y },
					})
				else
					portraitButton:ClearAllPoints()
					portraitButton:SetPoint("TOPLEFT", frame, "TOPLEFT", DARK_PORTRAIT_OFFSET_X, DARK_PORTRAIT_OFFSET_Y)
					portraitButton:SetSize(DARK_PORTRAIT_SIZE, DARK_PORTRAIT_SIZE)
				end
				if portraitButton.SetFrameLevel and frame.GetFrameLevel then
					portraitButton:SetFrameLevel((frame:GetFrameLevel() or 0) + 5)
				end
				SetObjectShown(engine, portraitButton, portraitButton, true)
				if portraitButton.Icon and portraitButton.Icon ~= portraitButton.BFL_DarkPortraitIcon then
					SetObjectShown(engine, portraitButton, portraitButton.Icon, false)
				end

				local icon = portraitButton.BFL_DarkPortraitIcon
				if not icon and portraitButton.CreateTexture then
					icon = portraitButton:CreateTexture(nil, "ARTWORK")
					portraitButton.BFL_DarkPortraitIcon = icon
					if engine and engine.RegisterOverlay then
						engine:RegisterOverlay(portraitButton, icon)
					end
				end

				if icon then
					icon:ClearAllPoints()
					icon:SetPoint("CENTER", portraitButton, "CENTER", 0, 0)
					icon:SetSize(DARK_PORTRAIT_SIZE, DARK_PORTRAIT_SIZE)
					if icon.SetTexture then
						icon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Textures\\PortraitIcon.blp")
					end
					if icon.SetTexCoord then
						icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
					end
					if icon.SetVertexColor then
						icon:SetVertexColor(1, 1, 1, 1)
					end
					if icon.SetAlpha then
						icon:SetAlpha(avatarAlpha)
					end
					if icon.SetDrawLayer then
						icon:SetDrawLayer("ARTWORK", 0)
					end
					if portraitButton.BFL_DarkPortraitMask and icon.RemoveMaskTexture then
						icon:RemoveMaskTexture(portraitButton.BFL_DarkPortraitMask)
					end
					portraitButton.BFL_DarkPortraitMaskApplied = nil
					icon:Show()
				end
			else
				if portraitButton.Icon and portraitButton.Icon ~= portraitButton.BFL_DarkPortraitIcon then
					SetObjectShown(engine, portraitButton, portraitButton.Icon, false)
				end
				if portraitButton.BFL_DarkPortraitIcon then
					portraitButton.BFL_DarkPortraitIcon:Hide()
				end
				if portraitButton.BFL_DarkPortraitMask then
					portraitButton.BFL_DarkPortraitMask:Hide()
				end
				SetObjectShown(engine, portraitButton, portraitButton, false)
			end
		end

		if frame.PortraitIcon then
			if portraitButton and frame.PortraitIcon ~= portraitButton.BFL_DarkPortraitIcon then
				SetObjectShown(engine, frame, frame.PortraitIcon, false)
			elseif showPortrait and engine then
				engine:SetTextureAlpha(frame, frame.PortraitIcon, avatarAlpha)
			elseif showPortrait then
				frame.PortraitIcon:SetAlpha(avatarAlpha)
			else
				SetObjectShown(engine, frame, frame.PortraitIcon, false)
			end
		end
		if frame.PortraitMask and frame.PortraitMask.Show then
			if portraitButton and frame.PortraitMask ~= portraitButton.BFL_DarkPortraitMask then
				SetObjectShown(engine, frame, frame.PortraitMask, false)
			elseif showPortrait then
				if frame.PortraitMask.SetAlpha then
					frame.PortraitMask:SetAlpha(avatarAlpha)
				end
				frame.PortraitMask:Show()
			else
				SetObjectShown(engine, frame, frame.PortraitMask, false)
			end
		end
	end

	function DarkTheme:RefreshPortraitArtwork(engine, frame)
		RestorePortraitArtwork(engine or GetEngine(), frame or _G.BetterFriendsFrame)
	end

	local function SetWhoColumnDropdownArrowChrome(engine, dropdown, showChrome)
		if not (engine and dropdown) then
			return
		end

		local name = dropdown.GetName and dropdown:GetName()
		local arrowButton = dropdown.Button
			or dropdown.MenuArrowButton
			or dropdown.ArrowButton
			or (name and _G[name .. "Button"])
		if arrowButton then
			if not showChrome then
				if not arrowButton.BFL_DarkWhoArrowChromeHidden then
					arrowButton.BFL_DarkWhoArrowChromeHidden = true
					arrowButton.BFL_DarkWhoArrowHadNoButtonChrome = arrowButton.BFL_DarkNoButtonChrome == true
				end
				arrowButton.BFL_DarkNoButtonChrome = true
				if arrowButton.BFL_DarkBackdrop then
					arrowButton.BFL_DarkBackdrop:Hide()
				end
			elseif arrowButton.BFL_DarkWhoArrowChromeHidden then
				arrowButton.BFL_DarkWhoArrowChromeHidden = nil
				arrowButton.BFL_DarkNoButtonChrome = arrowButton.BFL_DarkWhoArrowHadNoButtonChrome and true or nil
				arrowButton.BFL_DarkWhoArrowHadNoButtonChrome = nil
				arrowButton.BFL_DarkButtonStateKey = nil
				if arrowButton.BFL_DarkBackdrop and not arrowButton.BFL_DarkNoButtonChrome then
					arrowButton.BFL_DarkBackdrop:Show()
				end
				engine:ApplyButtonState(arrowButton)
			end
		end

		local indicator = dropdown.BFL_DarkDropdownIndicator
		if not indicator then
			return
		end
		if showChrome then
			engine:SkinDropdownIndicator(dropdown)
		elseif indicator.SetBackdrop then
			indicator:SetBackdrop(nil)
		end
		if indicator.Icon then
			indicator.Icon:Show()
		end
	end

	local function SkinScrollBarField(engine, parent, key)
		if parent and parent[key] then
			parent[key].BFL_DarkWideScrollbar = true
			engine:SkinScrollBar(parent[key])
		end
	end

	local function RefreshFriendListRow(row)
		local engine = DarkTheme.refreshFriendsListRowsEngine
		if not engine or not row then
			return
		end
		engine:RefreshRow(row)
	end

	function DarkTheme:SkinMainTabs(engine)
		engine = engine or GetEngine()
		if not engine or not engine:IsActive() then
			return
		end

		local frame = _G.BetterFriendsFrame
		if not frame then
			return
		end

		for i = 1, 4 do
			SkinTabField(engine, frame, "BottomTab" .. i)
		end

		local header = frame.FriendsTabHeader
		if header then
			for i = 1, 4 do
				SkinTabField(engine, header, "Tab" .. i)
			end
		end

		LayoutClassicBottomTabs(engine, frame)
	end

	function DarkTheme:SkinMainTabsDeferred()
		local engine = GetEngine()
		if not engine or not engine:IsActive() then
			self.mainTabsSkinPending = nil
			return
		end

		if self.mainTabsSkinPending then
			return
		end
		self.mainTabsSkinPending = true

		local function FlushMainTabs()
			self.mainTabsSkinPending = nil
			local delayedEngine = GetEngine()
			if delayedEngine and delayedEngine:IsActive() then
				self:SkinMainTabs(delayedEngine)
			end
		end

		if C_Timer and C_Timer.After then
			C_Timer.After(0, FlushMainTabs)
		else
			FlushMainTabs()
		end
	end

	local function GetMainFrameStaticSkinKey(frame)
		local header = frame and frame.FriendsTabHeader
		local bnetFrame = header and header.BattlenetFrame
		local broadcast = bnetFrame and bnetFrame.BroadcastFrame
		return BuildSkinKey(
			frame,
			frame and frame.Inset,
			frame and frame.ScrollFrame,
			frame and frame.MinimalScrollBar,
			frame and frame.AddFriendButton,
			frame and frame.SendMessageButton,
			frame and frame.RecruitmentButton,
			frame and frame.PortraitButton,
			frame and frame.StreamerModeButton,
			frame and frame.HelpButton,
			header,
			bnetFrame,
			broadcast,
			broadcast and broadcast.EditBox,
			broadcast and broadcast.UpdateButton,
			broadcast and broadcast.CancelButton,
			header and header.StatusDropdown,
			header and header.SearchBox,
			header and header.QuickFilterDropdown,
			header and header.PrimarySortDropdown,
			header and header.SecondarySortDropdown,
			bnetFrame and bnetFrame.ContactsMenuButton,
			bnetFrame and bnetFrame.SettingsButton
		)
	end

	function DarkTheme:ClearMainFrameSkinKeys()
		local frame = _G.BetterFriendsFrame
		if not frame then
			return
		end

		frame.BFL_DarkMainFrameStaticSkinKey = nil
		local who = frame.WhoFrame
		if who then
			who.BFL_DarkWhoStaticSkinKey = nil
			who.BFL_DarkWhoBuilderSkinKey = nil
		end
		if frame.QuickJoinFrame then
			frame.QuickJoinFrame.BFL_DarkQuickJoinSkinKey = nil
		end
		if frame.RecentAlliesFrame then
			frame.RecentAlliesFrame.BFL_DarkRecentAlliesSkinKey = nil
		end
		if frame.RecruitAFriendFrame then
			frame.RecruitAFriendFrame.BFL_DarkRAFSkinKey = nil
		end
		if frame.RaidFrame then
			frame.RaidFrame.BFL_DarkRaidSkinKey = nil
		end
		if frame.IgnoreListWindow then
			frame.IgnoreListWindow.BFL_DarkIgnoreListSkinKey = nil
		end
		if frame.GuildFrame then
			frame.GuildFrame.BFL_DarkGuildSkinKey = nil
		end
	end

	function DarkTheme:RefreshMainFrameControls(engine, frame)
		if not engine or not frame then
			return
		end

		self:LayoutMainListChrome(engine, frame)
		self:LayoutMainTitleButtons(engine, frame)
		self:SkinMainTabs(engine)

		for _, key in ipairs({
			"AddFriendButton",
			"SendMessageButton",
			"RecruitmentButton",
		}) do
			if frame[key] then
				engine:ApplyButtonState(frame[key])
			end
		end

		local header = frame.FriendsTabHeader
		if header then
			self:LayoutHeaderButtons(engine, header)
			local bnetFrame = header.BattlenetFrame
			if bnetFrame then
				if bnetFrame.ContactsMenuButton then
					engine:ApplyButtonState(bnetFrame.ContactsMenuButton)
				end
				if bnetFrame.SettingsButton then
					engine:ApplyButtonState(bnetFrame.SettingsButton)
				end
			end
		end

		if BFL.IsClassic then
			HideClassicPortraitTexture(engine, frame, frame.PortraitButton)
			ScheduleClassicPortraitHide(engine, frame)
		end
	end

	function DarkTheme:SkinVisibleMainContent(engine, frame)
		frame = frame or _G.BetterFriendsFrame
		if not engine or not engine:IsActive() or not frame then
			return
		end
		if IsModernFriendsUIActive() then
			self:SkinModernVisibleMainContent(engine, frame)
			return
		end

		if IsShown(frame.ScrollFrame) or IsShown(frame.MinimalScrollBar) then
			self:SkinFriendsListRows(engine)
		end
		if IsShown(frame.RecentAlliesFrame) then
			self:SkinRecentAlliesFrame(engine)
		end
		if IsShown(frame.RecruitAFriendFrame) then
			self:SkinRAFFrame(engine)
		end
		if IsShown(frame.WhoFrame) then
			self:SkinWhoFrame(engine)
		end
		if IsShown(frame.RaidFrame) then
			self:SkinRaidFrame(engine)
		end
		if IsShown(frame.QuickJoinFrame) then
			self:SkinQuickJoin(engine)
		end
		if IsShown(frame.IgnoreListWindow) then
			self:SkinIgnoreList(engine)
		end
		if IsShown(frame.GuildFrame) then
			self:SkinGuildFrame(engine)
		end
	end

	function DarkTheme:SkinMainContentForTabs(engine, frame, bottomTabIndex, topTabIndex)
		frame = frame or _G.BetterFriendsFrame
		if not engine or not engine:IsActive() or not frame then
			return
		end
		if IsModernFriendsUIActive() then
			self:SkinModernVisibleMainContent(engine, frame)
			return
		end

		bottomTabIndex = bottomTabIndex or GetSelectedPanelTab(frame) or 1

		if bottomTabIndex == 1 then
			topTabIndex = topTabIndex or GetSelectedPanelTab(frame.FriendsTabHeader) or 1
			if BFL.IsClassic and topTabIndex == 2 then
				self:SkinWhoFrame(engine)
			elseif BFL.IsClassic and topTabIndex == 4 then
				self:SkinRaidFrame(engine)
			elseif BFL.IsClassic or topTabIndex == 1 then
				self:SkinFriendsListRows(engine)
			elseif topTabIndex == 2 then
				self:SkinRecentAlliesFrame(engine)
			elseif topTabIndex == 3 then
				self:SkinRAFFrame(engine)
			elseif topTabIndex == 4 then
				self:SkinGuildFrame(engine)
			else
				self:SkinVisibleMainContent(engine, frame)
			end
		elseif bottomTabIndex == 2 then
			self:SkinWhoFrame(engine)
		elseif bottomTabIndex == 3 then
			if BFL.IsClassic then
				self:SkinGuildFrame(engine)
			else
				self:SkinRaidFrame(engine)
			end
		elseif bottomTabIndex == 4 then
			if BFL.IsClassic then
				self:SkinRaidFrame(engine)
			else
				self:SkinQuickJoin(engine)
			end
		else
			self:SkinVisibleMainContent(engine, frame)
		end
	end

	function DarkTheme:RefreshVisibleMainContentDeferred(bottomTabIndex, topTabIndex)
		-- Modern layout performs one final visible-content skin pass after native tab
		-- setup. The legacy tab functions are still called for data selection, but
		-- must not enqueue a second full-frame skin pass for the same section change.
		if IsModernFriendsUIActive() then
			self.visibleMainContentRefreshPending = nil
			self.visibleMainContentRefreshBottomTab = nil
			self.visibleMainContentRefreshTopTab = nil
			return
		end
		local engine = GetEngine()
		if not engine or not engine:IsActive() then
			self.visibleMainContentRefreshPending = nil
			self.visibleMainContentRefreshBottomTab = nil
			self.visibleMainContentRefreshTopTab = nil
			return
		end

		if bottomTabIndex then
			self.visibleMainContentRefreshBottomTab = bottomTabIndex
		end
		if topTabIndex then
			self.visibleMainContentRefreshTopTab = topTabIndex
		end

		if self.visibleMainContentRefreshPending then
			return
		end
		self.visibleMainContentRefreshPending = true

		local function FlushVisibleMainContent()
			self.visibleMainContentRefreshPending = nil
			local pendingBottomTab = self.visibleMainContentRefreshBottomTab
			local pendingTopTab = self.visibleMainContentRefreshTopTab
			self.visibleMainContentRefreshBottomTab = nil
			self.visibleMainContentRefreshTopTab = nil
			if IsModernFriendsUIActive() then
				return
			end
			local delayedEngine = GetEngine()
			local frame = _G.BetterFriendsFrame
			if delayedEngine and delayedEngine:IsActive() and frame then
				self:SkinMainContentForTabs(delayedEngine, frame, pendingBottomTab, pendingTopTab)
			end
		end

		if C_Timer and C_Timer.After then
			C_Timer.After(0, FlushVisibleMainContent)
		else
			FlushVisibleMainContent()
		end
	end

	function DarkTheme:LayoutMainListChrome(engine, frame)
		if not engine or not frame or not frame.ScrollFrame then
			return
		end

		local function LayoutFriendsScrollBar(scrollBar, anchorToScrollFrame)
			if not scrollBar then
				return
			end
			scrollBar.BFL_DarkWideScrollbar = true
			if anchorToScrollFrame then
				local style = BFL:GetModule("ScrollbarStyle")
				if not (style and style:IsModern(scrollBar)) then engine:SetFrameSize(scrollBar, 22) end
				engine:SetFramePoints(scrollBar, {
					{ "TOPLEFT", frame.ScrollFrame, "TOPRIGHT", 0, 0 },
					{ "BOTTOMLEFT", frame.ScrollFrame, "BOTTOMRIGHT", 0, 0 },
				})
			end
			engine:SkinScrollBar(scrollBar)
			LayoutClassicScrollBarTrack(engine, scrollBar)
		end

		LayoutFriendsScrollBar(frame.MinimalScrollBar, true)

		local fauxScrollFrame = frame.ScrollFrame.FauxScrollFrame
		if fauxScrollFrame then
			local fauxName = fauxScrollFrame.GetName and fauxScrollFrame:GetName()
			local fauxScrollBar = GetScrollFrameScrollBar(fauxScrollFrame) or (fauxName and _G[fauxName .. "ScrollBar"])
			if fauxScrollBar and fauxScrollBar ~= frame.MinimalScrollBar then
				LayoutFriendsScrollBar(fauxScrollBar, false)
			end
		end

		if frame.AddFriendButton then
			engine:SetFramePoints(frame.AddFriendButton, {
				{ "TOPLEFT", frame.ScrollFrame, "BOTTOMLEFT", 0, 0 },
			})
		end

		if frame.SendMessageButton then
			engine:SetFramePoints(frame.SendMessageButton, {
				{ "TOPRIGHT", frame.ScrollFrame, "BOTTOMRIGHT", 0, 0 },
			})
		end
	end

	function DarkTheme:LayoutWhoListChrome(engine, who)
		if not engine or not who then
			return
		end

		HideFrameChrome(engine, who)
		HideFrameChrome(engine, who.ScrollBox)

		if who.ScrollBox and who.NameHeader and who.ListInset and who.ListInset.Totals then
			engine:SetFramePoints(who.ScrollBox, {
				{ "TOPLEFT", who.NameHeader, "BOTTOMLEFT", 0, -1 },
				{ "BOTTOMRIGHT", who.ListInset.Totals, "TOPRIGHT", -WHO_SCROLLBAR_RESERVE, 2 },
			})
		end

		SkinWhoListScrollBar(engine, who, who.ScrollBar)
		SkinWhoListScrollBar(engine, who, who.ClassicScrollBar, {
			scrollTopY = -18,
			scrollBottomY = 18,
		})
	end

	function DarkTheme:LayoutQuickJoinListChrome(engine, quickJoin)
		if not engine or not quickJoin or not quickJoin.ContentInset then
			return
		end

		local content = quickJoin.ContentInset
		local listSurface = content.ScrollBoxContainer or content.ScrollBox

		HideFrameChrome(engine, quickJoin)
		HideFrameChrome(engine, content)
		engine:SetFramePoints(content, {
			{ "TOPLEFT", quickJoin, "TOPLEFT", 0, 80 + QUICK_JOIN_CONTENT_OFFSET_Y },
			{ "BOTTOMRIGHT", quickJoin, "BOTTOMRIGHT", 0, QUICK_JOIN_CONTENT_OFFSET_Y },
		})
		if content.JoinQueueButton then
			local buttonAnchor = listSurface or content
			engine:SetFramePoints(content.JoinQueueButton, {
				{ "TOPRIGHT", buttonAnchor, "BOTTOMRIGHT", QUICK_JOIN_REQUEST_BUTTON_OFFSET_X, QUICK_JOIN_REQUEST_BUTTON_OFFSET_Y },
			})
		end

		if listSurface then
			engine:SkinFrame(listSurface, "inset", { stripTextures = true, textureAlpha = 0 })
		end
		HideFrameChrome(engine, content.ScrollBox)

		SkinTabListScrollBar(engine, listSurface or content, content.ScrollBar, {
			scrollTopY = 2,
			scrollBottomY = 2,
		})
		SkinTabListScrollBar(engine, listSurface or content, content.ClassicScrollBar, {
			scrollTopY = 2,
			scrollBottomY = 2,
		})
	end

	function DarkTheme:LayoutWhoColumnHeaders(engine, who)
		if not engine or not who then
			return
		end

		local useClassicDropdownOffset = BFL.IsClassic and who.ColumnDropdown and not IsModernDropdown(who.ColumnDropdown)
		local dropdownOffset = useClassicDropdownOffset and WHO_CLASSIC_DROPDOWN_X_OFFSET or 0
		local levelHeaderOffset = WHO_COLUMN_HEADER_OVERLAP - dropdownOffset
		local headerYOffset = BFL.IsClassic and WHO_CLASSIC_COLUMN_HEADER_OFFSET_Y or 0

		if who.NameHeader and who.ListInset then
			engine:SetFrameSize(who.NameHeader, nil, WHO_COLUMN_HEADER_HEIGHT)
			engine:SetFramePoints(who.NameHeader, {
				{ "TOPLEFT", who.ListInset, "TOPLEFT", WHO_LIST_INSET_PADDING, -WHO_LIST_INSET_PADDING + headerYOffset },
			})
		end

		if who.ColumnDropdown and who.NameHeader then
			engine:SetFrameSize(who.ColumnDropdown, nil, WHO_COLUMN_HEADER_HEIGHT)
			engine:SetFramePoints(who.ColumnDropdown, {
				{ "TOPLEFT", who.NameHeader, "TOPRIGHT", WHO_COLUMN_HEADER_OVERLAP + dropdownOffset, 0 },
			})
		end

		if who.LevelHeader and who.ColumnDropdown then
			engine:SetFrameSize(who.LevelHeader, nil, WHO_COLUMN_HEADER_HEIGHT)
			engine:SetFramePoints(who.LevelHeader, {
				{ "TOPLEFT", who.ColumnDropdown, "TOPRIGHT", levelHeaderOffset, 0 },
			})
		end

		if who.ClassHeader and who.LevelHeader then
			engine:SetFrameSize(who.ClassHeader, nil, WHO_COLUMN_HEADER_HEIGHT)
			engine:SetFramePoints(who.ClassHeader, {
				{ "TOPLEFT", who.LevelHeader, "TOPRIGHT", WHO_COLUMN_HEADER_OVERLAP, 0 },
			})
		end
	end

	function DarkTheme:LayoutMainTitleButtons(engine, frame)
		if not engine or not frame then
			return
		end

		local closeButton = frame.CloseButton
		local frameName = frame.GetName and frame:GetName()
		if not closeButton and frameName then
			closeButton = _G[frameName .. "CloseButton"]
		end

		local streamerButton = frame.StreamerModeButton
		if closeButton then
			local msuf = engine.activeTheme == "msuf" and BFL:GetModule("MSUFSkin")
			local size = msuf and msuf.GetCaptionButtonSize and msuf:GetCaptionButtonSize() or 24
			engine:SetFrameSize(closeButton, size, size)
			engine:SetFramePoints(closeButton, {
				{ "TOPRIGHT", frame, "TOPRIGHT", -3, -2 },
			})
		end
		if streamerButton then
			engine:SetFrameSize(streamerButton, 24, 24)
			if closeButton then
				engine:SetFramePoints(streamerButton, {
					{ "RIGHT", closeButton, "LEFT", 0, 0 },
				})
			end
		end
	end

	local function LayoutClassicFriendsSearchBox(engine, searchBox)
		if not (BFL.IsClassic and engine and searchBox) then
			return
		end

		local frame = _G.BetterFriendsFrame
		if not (frame and frame.Inset) then
			return
		end

		local simpleMode = IsSimpleModeEnabled()
		local leftOffset = simpleMode and CLASSIC_SEARCH_SIMPLE_LEFT_OFFSET_X or CLASSIC_SEARCH_NORMAL_LEFT_OFFSET_X
		local topOffset = simpleMode and CLASSIC_SEARCH_SIMPLE_TOP_Y or CLASSIC_SEARCH_NORMAL_TOP_Y
		engine:SetFramePoints(searchBox, {
			{ "TOPLEFT", frame.Inset, "TOPLEFT", leftOffset, topOffset },
			{ "TOPRIGHT", frame.Inset, "TOPRIGHT", CLASSIC_SEARCH_RIGHT_OFFSET_X, topOffset },
		})
		engine:SetFrameSize(searchBox, nil, simpleMode and 22 or 24)
		if searchBox.SetWidth then
			searchBox:SetWidth(0)
		end
	end

	function DarkTheme:LayoutHeaderButtons(engine, header)
		local bnetFrame = header and header.BattlenetFrame
		if not engine or not bnetFrame then
			return
		end

		local contactsButton = bnetFrame.ContactsMenuButton
		if contactsButton then
			engine:SetFrameSize(contactsButton, 28, 28)
			engine:SetFramePoints(contactsButton, {
				{ "LEFT", bnetFrame, "RIGHT", 4, 0 },
			})
		end

		local settingsButton = bnetFrame.SettingsButton
		if settingsButton then
			engine:SetFrameSize(settingsButton, 28, 28)
			if contactsButton then
				engine:SetFramePoints(settingsButton, {
					{ "LEFT", contactsButton, "RIGHT", 4, 0 },
				})
			end
		end

		LayoutClassicFriendsSearchBox(engine, header.SearchBox)
	end

	function DarkTheme:SkinMainFrame(engine)
		local frame = _G.BetterFriendsFrame
		if not frame then
			return
		end
		if IsModernFriendsUIActive() then
			self:SkinModernMainFrame(engine, frame)
			return
		end

		local staticSkinKey = GetMainFrameStaticSkinKey(frame)
		if frame.BFL_DarkMainFrameStaticSkinKey ~= staticSkinKey or not frame.BFL_DarkBackdrop then
			frame.BFL_DarkMainFrameStaticSkinKey = staticSkinKey
			RestorePortraitArtwork(engine, frame)
			engine:SkinFrame(frame, "main", { stripTextures = true, textureAlpha = GetArtworkAlpha(0.10) })
			engine:SkinTree(frame, 6)
			engine:StripButtonFrameArtwork(frame)
			RestorePortraitArtwork(engine, frame)

			HideFieldChrome(engine, frame, "Inset")
			SkinField(engine, frame, "ScrollFrame", "inset")
			SkinScrollBarField(engine, frame, "MinimalScrollBar")
			SkinButtonField(engine, frame, "AddFriendButton")
			SkinButtonField(engine, frame, "SendMessageButton")
			SkinButtonField(engine, frame, "RecruitmentButton")
			local streamerActive = BFL.StreamerMode and BFL.StreamerMode.IsActive and BFL.StreamerMode:IsActive()
			SkinIconButtonField(engine, frame, "StreamerModeButton", {
				texture = frame.StreamerModeButton and frame.StreamerModeButton.Icon,
				size = 18,
				color = streamerActive and { 0.64, 0.33, 1.0, 1 } or { 0.62, 0.62, 0.64, 0.82 },
				hoverColor = streamerActive and { 0.78, 0.52, 1.0, 1 } or { 0.86, 0.86, 0.88, 1 },
				downColor = streamerActive and { 0.54, 0.24, 0.88, 1 } or { 0.48, 0.48, 0.50, 1 },
			})
			SkinIconButtonField(engine, frame, "HelpButton", { texture = frame.HelpButton and frame.HelpButton.Icon, size = 18 })

			local header = frame.FriendsTabHeader
			if header then
				local bnetFrame = header.BattlenetFrame
				engine:SkinFrame(header, "panel")
				SkinField(engine, header, "BattlenetFrame", "panel")
				SkinField(engine, bnetFrame, "BroadcastFrame", "popup")
				if bnetFrame and bnetFrame.BroadcastFrame then
					SkinEditBoxField(engine, bnetFrame.BroadcastFrame, "EditBox")
					SkinButtonField(engine, bnetFrame.BroadcastFrame, "UpdateButton")
					SkinButtonField(engine, bnetFrame.BroadcastFrame, "CancelButton")
				end
				SkinDropdownField(engine, header, "StatusDropdown")
				SkinEditBoxField(engine, header, "SearchBox")
				SkinDropdownField(engine, header, "QuickFilterDropdown")
				SkinDropdownField(engine, header, "PrimarySortDropdown")
				SkinDropdownField(engine, header, "SecondarySortDropdown")
				SkinButtonField(engine, bnetFrame, "ContactsMenuButton")
				SkinButtonField(engine, bnetFrame, "SettingsButton")
			end
		end

		RestorePortraitArtwork(engine, frame)
		self:RefreshMainFrameControls(engine, frame)
		self:SkinVisibleMainContent(engine, frame)
		RestorePortraitArtwork(engine, frame)
		ScheduleClassicPortraitHide(engine, frame)
	end

	local function SkinModernScrollBar(engine, scrollBar)
		if engine and scrollBar then engine:SkinScrollBar(scrollBar) end
	end

	local function SkinModernScrollBoxRows(engine, scrollBox)
		if not (engine and scrollBox and scrollBox.ForEachFrame and scrollBox.GetView and scrollBox:GetView()) then
			return
		end
		scrollBox:ForEachFrame(function(row)
			if row.BFL_ModernQuickJoinCard then
				-- Quick Join now keeps Retail's native card silhouette, tinted by
				-- FriendsUI. A generic opaque row backdrop would cover that artwork.
				if row.BFL_DarkBackdrop then
					row.BFL_DarkBackdrop:Hide()
				end
			elseif not row.CardBackground and not row.HeaderText then
				engine:SkinRow(row)
			end
		end)
	end

	local function SkinModernWhoListInset(engine, FriendsUI, who)
		if not (engine and FriendsUI and who and who.ListInset) then
			return
		end
		local backdrop = who.ListInset.BFL_DarkBackdrop
		if backdrop then
			backdrop:Hide()
		end
	end

	local function SkinModernWhoSearchBuilder(engine)
		if not engine then
			return
		end
		local WhoFrame = BFL:GetModule("WhoFrame")
		local flyout = WhoFrame and WhoFrame.builderFlyout
		local builder = WhoFrame and WhoFrame.builder
		if not (flyout and builder and WhoFrame:IsModernSearchBuilderEmbedded()) then
			return
		end
		if WhoFrame.ApplyModernSearchBuilderStyle then
			WhoFrame:ApplyModernSearchBuilderStyle()
		end
		if flyout.BFL_DarkBackdrop then
			flyout.BFL_DarkBackdrop:Hide()
		end
		for _, input in ipairs({
			builder.nameInput,
			builder.guildInput,
			builder.zoneInput,
			builder.levelMin,
			builder.levelMax,
		}) do
			if input then
				engine:SkinEditBox(input)
			end
		end
		for _, dropdown in ipairs(builder.dropdowns or {}) do
			engine:SkinDropdown(dropdown)
		end
		SkinModernButton(engine, builder.searchBtn)
		SkinModernButton(engine, builder.resetBtn)
		if WhoFrame.builderCloseBtn then
			engine:SkinCloseButton(WhoFrame.builderCloseBtn)
		end
	end

	function DarkTheme:SkinModernVisibleMainContent(engine, frame)
		local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
		local palette, themed
		if FriendsUI and FriendsUI.GetModernThemeColors then
			palette, themed = FriendsUI:GetModernThemeColors()
		end
		if FriendsUI and FriendsUI.RefreshModernThemeRows then
			FriendsUI:RefreshModernThemeRows()
		end

		if IsShown(frame.ScrollFrame) or IsShown(frame.MinimalScrollBar) then
			self:RefreshFriendsListRows(engine)
			SkinModernScrollBar(engine, frame.MinimalScrollBar)
		end

		local root = FriendsUI and FriendsUI.root
		local requests = root and root.RequestsFrame
		if requests then
			SkinModernScrollBar(engine, requests.ScrollBar)
			SkinModernScrollBar(engine, requests.RealIDWarning and requests.RealIDWarning.ScrollBar)
		end

		local recent = frame.RecentAlliesFrame
		if IsShown(recent) then
			SkinModernScrollBar(engine, recent.ScrollBar or recent.ClassicScrollBar)
			SkinModernScrollBoxRows(engine, recent.ScrollBox)
		end

		local raf = frame.RecruitAFriendFrame
		if IsShown(raf) then
			local reward = raf.RewardClaiming
			local recruitList = raf.RecruitList
			if reward then
				engine:SkinFrame(reward, "panel", { stripTextures = true, textureAlpha = 0, decorAlpha = 0 })
				-- RewardClaimingMixin can restore the native parchment/corner textures
				-- when its reward state changes without rebuilding the frame. Reassert
				-- the Modern flat-surface contract on every visible-theme pass.
				engine:DampenRegions(reward, 0)
				engine:DampenKnownArtwork(reward, 0)
			end
			if recruitList and recruitList.Header then
				engine:SkinFrame(recruitList.Header, "control", { stripTextures = true, textureAlpha = 0, decorAlpha = 0 })
				engine:DampenRegions(recruitList.Header, 0)
			end
			SkinModernButtonField(engine, reward, "ClaimOrViewRewardButton")
			SkinModernButtonField(engine, raf.SplashFrame, "OKButton")
			-- Recruitment is owned by the main frame rather than the RAF child. Keep
			-- it on the same reversible ThreeSlice skin path as every other Modern
			-- action button so switching back to Blizzard restores all three slices.
			SkinModernButtonField(engine, frame, "RecruitmentButton")
			SkinModernScrollBar(engine, recruitList and (recruitList.ScrollBar or recruitList.ClassicScrollBar))
			SkinModernScrollBoxRows(engine, recruitList and recruitList.ScrollBox)
		end

		local who = frame.WhoFrame
		if IsShown(who) then
			SkinEditBoxField(engine, who, "EditBox")
			SkinDropdownField(engine, who, "ColumnDropdown")
			SetWhoColumnDropdownArrowChrome(engine, who.ColumnDropdown, false)
			if FriendsUI and FriendsUI.ApplyModernDirectoryGeometry then
				FriendsUI:ApplyModernDirectoryGeometry("who")
			end
			SkinModernWhoListInset(engine, FriendsUI, who)
			SkinModernWhoSearchBuilder(engine)
			for _, key in ipairs({ "WhoButton", "AddFriendButton", "GroupInviteButton" }) do
				SkinModernButtonField(engine, who, key)
			end
			SkinModernScrollBar(engine, who.ScrollBar or who.ClassicScrollBar)
			SkinModernScrollBoxRows(engine, who.ScrollBox)
		end

		local raid = frame.RaidFrame
		if IsShown(raid) then
			local control = raid.ControlPanel
			if raid.GroupsInset then
				engine:SkinFrame(raid.GroupsInset, "inset", { stripTextures = true, textureAlpha = 0 })
			end
			SkinModernButtonField(engine, control, "RaidInfoButton")
			SkinModernButtonField(engine, control, "ReadyCheckButton")
			SkinRaidAssistCheckButtonField(engine, control, "EveryoneAssistCheckbox")
			SkinModernButtonField(engine, raid, "ConvertToRaidButton")
			SkinModernButtonField(engine, raid, "RaidToolsButton")
			if raid.NotInRaid then
				-- Alpha also softens the inline colors in Blizzard's localized raid description.
				engine:SetTextureAlpha(raid, raid.NotInRaid, 0.78)
			end
		end

		local quickJoin = frame.QuickJoinFrame
		if IsShown(quickJoin) then
			local content = quickJoin.ContentInset
			local listSurface = content and (content.ScrollBoxContainer or content.ScrollBox)
			for _, surface in ipairs({ content, listSurface }) do
				if surface and surface.BFL_DarkBackdrop then
					surface.BFL_DarkBackdrop:Hide()
				end
			end
			SkinModernButtonField(engine, content, "JoinQueueButton")
			SkinModernScrollBar(engine, content and (content.ScrollBar or content.ClassicScrollBar))
			SkinModernScrollBoxRows(engine, content and content.ScrollBox)
		end

		local guild = frame.GuildFrame
		if IsShown(guild) then
			SkinEditBoxField(engine, guild, "SearchBox")
			SkinDropdownField(engine, guild, "FilterDropdown")
			SkinDropdownField(engine, guild, "SortDropdown")
			for _, key in ipairs({
				"NameHeader",
				"RankHeader",
				"LevelHeader",
				"ZoneHeader",
				"ILvlHeader",
				"FilterAll",
				"FilterOnline",
				"FilterOffline",
				"ActionsButton",
				"InvitePlayerButton",
			}) do
				SkinModernButtonField(engine, guild, key)
			end
			SkinModernScrollBar(engine, guild.ScrollBar)
			SkinModernScrollBoxRows(engine, guild.ScrollBox)
		end

		-- A tab can create or replace its Modern controls after the global theme
		-- pass. Apply the palette once more after those controls have received their
		-- reversible SkinEngine backdrops so Custom text/control colors are current
		-- immediately on the first tab visit.
		if FriendsUI and FriendsUI.GetModernThemeColors and FriendsUI.ApplyModernVisibleControlTheme then
			FriendsUI:ApplyModernVisibleControlTheme(palette, themed)
		end
	end

	function DarkTheme:SkinModernMainFrame(engine, frame)
		local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
		local root = FriendsUI and FriendsUI.root
		if not root then
			return
		end

		local header = frame.FriendsTabHeader
		local staticSkinKey = BuildSkinKey(
			"modern",
			frame,
			root,
			header and header.BattlenetFrame,
			header and header.StatusDropdown,
			header and header.SearchBox,
			root.FilterBar and root.FilterBar.FilterDropdown,
			root.FilterBar and root.FilterBar.RecentFilterDropdown,
			root.FilterBar and root.FilterBar.SortButton,
			root.BottomActionBar and root.BottomActionBar.AddFriendButton,
			root.BattleNetBar and root.BattleNetBar.MenuButton,
			root.BattleNetBar and root.BattleNetBar.StyleSwitchButton,
			root.RequestsFrame and root.RequestsFrame.ScrollBar
		)
		if frame.BFL_DarkMainFrameStaticSkinKey ~= staticSkinKey or not frame.BFL_DarkBackdrop then
			frame.BFL_DarkMainFrameStaticSkinKey = staticSkinKey
			self:SkinModernFrameShell(engine, frame)
			-- Dark/Custom deliberately leaves the overall Battle.net bar transparent;
			-- only the status, BattleTag display, and menu control own surfaces.
			engine:SetTextureAlpha(root.BattleNetBar, root.BattleNetBar.Background, 0)
			if root.BattleNetBar.BFL_DarkBackdrop then
				root.BattleNetBar.BFL_DarkBackdrop:Hide()
			end
			if header and header.BattlenetFrame then
				engine:SkinFrame(header.BattlenetFrame, "control", { stripTextures = true, textureAlpha = 0, decorAlpha = 0 })
			end
			SkinDropdownField(engine, header, "StatusDropdown")
			SkinEditBoxField(engine, header, "SearchBox")
			SkinDropdownField(engine, root.FilterBar, "FilterDropdown")
			SkinDropdownField(engine, root.FilterBar, "RecentFilterDropdown")
			SkinDropdownField(engine, root.FilterBar, "SortButton")
			SkinModernButtonField(engine, root.BottomActionBar, "AddFriendButton", true)
			SkinModernButtonField(engine, root.BattleNetBar, "MenuButton")
			SkinModernButtonField(engine, root.BattleNetBar, "StyleSwitchButton")
			SkinModernButtonField(engine, root.RequestsFrame and root.RequestsFrame.RealIDWarning, "ContinueButton")
		end

		self:SkinModernVisibleMainContent(engine, frame)
	end

	function DarkTheme:SkinFriendsListRows(engine)
		local FriendsList = BFL:GetModule("FriendsList")
		if not FriendsList then
			return
		end

		if FriendsList.scrollBox and FriendsList.scrollBox.ForEachFrame then
			FriendsList.scrollBox:ForEachFrame(function(row)
				engine:SkinRow(row)
			end)
		end

		local pool = FriendsList.classicButtonPool
		if pool then
			for _, row in ipairs(pool) do
				engine:SkinRow(row)
			end
		end
		if FriendsList.classicSelfRow then engine:SkinRow(FriendsList.classicSelfRow) end
		pool = FriendsList.classicHeaderPool
		if pool then
			for _, row in ipairs(pool) do
				engine:SkinRow(row)
			end
		end
		pool = FriendsList.classicInviteHeaderPool
		if pool then
			for _, row in ipairs(pool) do
				engine:SkinRow(row)
			end
		end
		pool = FriendsList.classicInviteButtonPool
		if pool then
			for _, row in ipairs(pool) do
				engine:SkinRow(row)
			end
		end
		pool = FriendsList.classicDividerPool
		if pool then
			for _, row in ipairs(pool) do
				engine:SkinRow(row)
			end
		end
	end

	function DarkTheme:RefreshFriendsListRows(engine)
		local FriendsList = BFL:GetModule("FriendsList")
		if not FriendsList then
			return
		end

		self.refreshFriendsListRowsEngine = engine
		if FriendsList.scrollBox and FriendsList.scrollBox.ForEachFrame then
			FriendsList.scrollBox:ForEachFrame(RefreshFriendListRow)
		end

		local pool = FriendsList.classicButtonPool
		if pool then
			for _, row in ipairs(pool) do
				RefreshFriendListRow(row)
			end
		end
		RefreshFriendListRow(FriendsList.classicSelfRow)
		pool = FriendsList.classicHeaderPool
		if pool then
			for _, row in ipairs(pool) do
				RefreshFriendListRow(row)
			end
		end
		pool = FriendsList.classicInviteHeaderPool
		if pool then
			for _, row in ipairs(pool) do
				RefreshFriendListRow(row)
			end
		end
		pool = FriendsList.classicInviteButtonPool
		if pool then
			for _, row in ipairs(pool) do
				RefreshFriendListRow(row)
			end
		end
		pool = FriendsList.classicDividerPool
		if pool then
			for _, row in ipairs(pool) do
				RefreshFriendListRow(row)
			end
		end
		self.refreshFriendsListRowsEngine = nil
	end

	function DarkTheme:SkinRecentAlliesFrame(engine)
		local frame = _G.BetterFriendsFrame
		local recent = frame and frame.RecentAlliesFrame
		if not recent then
			return
		end

		local staticSkinKey = BuildSkinKey(recent, recent.ScrollBox, recent.ScrollBar, recent.ClassicScrollBar)
		if recent.BFL_DarkRecentAlliesSkinKey == staticSkinKey then
			return
		end
		recent.BFL_DarkRecentAlliesSkinKey = staticSkinKey

		SkinTabListSurface(engine, recent, recent.ScrollBox, recent.ScrollBar)
		-- Modern Recent Allies owns the row actions and shares Table's headers.
		-- The legacy scan treats their compact buttons as generic controls.
		if not IsModernFriendsUIActive() then engine:SkinTree(recent, 5) end
	end

	function DarkTheme:SkinRAFFrame(engine)
		local frame = _G.BetterFriendsFrame
		local raf = frame and frame.RecruitAFriendFrame
		if not raf then
			return
		end

		local reward = raf.RewardClaiming
		local recruitList = raf.RecruitList
		local splash = raf.SplashFrame
		local staticSkinKey = BuildSkinKey(
			raf,
			reward,
			reward and reward.NextRewardInfoButton,
			reward and reward.NextRewardButton,
			reward and reward.ClaimOrViewRewardButton,
			recruitList,
			recruitList and recruitList.Header,
			recruitList and recruitList.ScrollBox,
			recruitList and recruitList.ScrollBar,
			recruitList and recruitList.ClassicScrollBar,
			splash,
			splash and splash.OKButton
		)
		if raf.BFL_DarkRAFSkinKey == staticSkinKey then
			if reward and reward.ClaimOrViewRewardButton then
				engine:ApplyButtonState(reward.ClaimOrViewRewardButton)
			end
			if splash and splash.OKButton then
				engine:ApplyButtonState(splash.OKButton)
			end
			return
		end
		raf.BFL_DarkRAFSkinKey = staticSkinKey

		HideFrameChrome(engine, raf)

		if reward then
			engine:SkinFrame(reward, "panel", { stripTextures = true, textureAlpha = 0 })
			SkinNativeTextureButtonField(engine, reward, "NextRewardInfoButton")
			SkinNativeTextureButtonField(engine, reward, "NextRewardButton")
			SkinButtonField(engine, reward, "ClaimOrViewRewardButton")
			engine:SkinTree(reward, 4)
		end

		if recruitList then
			HideFieldChrome(engine, recruitList, "Header")
			SkinTabListSurface(engine, recruitList, recruitList.ScrollBox, recruitList.ScrollBar)
			SkinTabListScrollBar(engine, recruitList.ScrollBox, recruitList.ClassicScrollBar)
			engine:SkinTree(recruitList, 5)
		end

		if splash then
			engine:SkinFrame(splash, "popup", { stripTextures = true, textureAlpha = 0 })
			SkinButtonField(engine, splash, "OKButton")
			engine:SkinTree(splash, 4)
		end
	end

	function DarkTheme:SkinWhoFrame(engine)
		local frame = _G.BetterFriendsFrame
		local who = frame and frame.WhoFrame
		if not who then
			return
		end
		if IsModernFriendsUIActive() then
			-- WhoFrame update/layout hooks can fire while the Modern renderer is
			-- already refreshing its rows. Never delegate back into the complete
			-- Modern content pass here or UpdateResponsiveLayout recurses indefinitely.
			local listBackdrop = who.ListInset and who.ListInset.BFL_DarkBackdrop
			if listBackdrop then
				listBackdrop:Hide()
			end
			return
		end
		SetWhoColumnDropdownArrowChrome(engine, who.ColumnDropdown, true)

		local staticSkinKey = tostring(who.ScrollBox)
			.. ":"
			.. tostring(who.ScrollBar)
			.. ":"
			.. tostring(who.ClassicScrollBar)
			.. ":"
			.. tostring(who.ListInset)
			.. ":"
			.. tostring(who.EditBox)
			.. ":"
			.. tostring(who.ColumnDropdown)
			.. ":"
			.. tostring(who.NameHeader)
			.. ":"
			.. tostring(who.LevelHeader)
			.. ":"
			.. tostring(who.ClassHeader)
			.. ":"
			.. tostring(who.WhoButton)
			.. ":"
			.. tostring(who.AddFriendButton)
			.. ":"
			.. tostring(who.GroupInviteButton)
		if who.BFL_DarkWhoStaticSkinKey ~= staticSkinKey then
			who.BFL_DarkWhoStaticSkinKey = staticSkinKey
			self:LayoutWhoColumnHeaders(engine, who)
			self:LayoutWhoListChrome(engine, who)
			SkinField(engine, who, "ListInset", "inset")
			SkinEditBoxField(engine, who, "EditBox")
			SkinDropdownField(engine, who, "ColumnDropdown")
			SkinColumnHeaderField(engine, who, "NameHeader")
			SkinColumnHeaderField(engine, who, "LevelHeader")
			SkinColumnHeaderField(engine, who, "ClassHeader")
			SkinButtonField(engine, who, "WhoButton")
			SkinButtonField(engine, who, "AddFriendButton")
			SkinButtonField(engine, who, "GroupInviteButton")
		else
			if who.WhoButton then
				engine:ApplyButtonState(who.WhoButton)
			end
			if who.AddFriendButton then
				engine:ApplyButtonState(who.AddFriendButton)
			end
			if who.GroupInviteButton then
				engine:ApplyButtonState(who.GroupInviteButton)
			end
		end

		if BFL.IsClassic then
			self:LayoutWhoColumnHeaders(engine, who)
			AdjustClassicWhoColumnHeaderText(engine, who)
		end

		local WhoFrame = BFL:GetModule("WhoFrame")
		if WhoFrame then
			local builderContainer = WhoFrame.builderDockedContainer or WhoFrame.builderContainer or _G.BetterFriendlistSearchBuilderFrame
			local modernBuilderEmbedded = WhoFrame.IsModernSearchBuilderEmbedded
				and WhoFrame:IsModernSearchBuilderEmbedded()
				or false
			local builderSkinKey = tostring(WhoFrame.builderToggle)
				.. ":"
				.. tostring(WhoFrame.builderDockBtn)
				.. ":"
				.. tostring(WhoFrame.builderFlyout)
				.. ":"
				.. tostring(WhoFrame.builderDocked)
				.. ":"
				.. tostring(builderContainer)
				.. ":"
				.. tostring(WhoFrame.builderCloseBtn)
				.. ":"
				.. tostring(modernBuilderEmbedded)
				.. ":"
				.. tostring(_G.BetterFriendlistSearchBuilderFrame)
			if who.BFL_DarkWhoBuilderSkinKey ~= builderSkinKey then
				who.BFL_DarkWhoBuilderSkinKey = builderSkinKey
				if WhoFrame.builderToggle then
					WhoFrame.builderToggle.BFL_DarkNoButtonChrome = true
					engine:RestoreFrame(WhoFrame.builderToggle)
				end
				if WhoFrame.builderDockBtn then
					WhoFrame.builderDockBtn.BFL_DarkNoButtonChrome = true
					engine:RestoreFrame(WhoFrame.builderDockBtn)
				end
				if WhoFrame.builderFlyout then
					if modernBuilderEmbedded then
						engine:RestoreFrame(WhoFrame.builderFlyout)
					elseif WhoFrame.builderDocked then
						HideFrameChrome(engine, WhoFrame.builderFlyout)
					else
						engine:SkinFrame(WhoFrame.builderFlyout, "popup", { stripTextures = true, textureAlpha = 0 })
					end
					engine:SkinTree(WhoFrame.builderFlyout, 6)
					if WhoFrame.builderCloseBtn then
						WhoFrame.builderCloseBtn.BFL_DarkNoButtonChrome = nil
						engine:SkinCloseButton(WhoFrame.builderCloseBtn)
					end
					if modernBuilderEmbedded and WhoFrame.ApplyModernSearchBuilderStyle then
						WhoFrame:ApplyModernSearchBuilderStyle()
					end
				end

				if builderContainer then
					engine:SkinFrame(builderContainer, "popup", { stripTextures = true, textureAlpha = 0 })
					HideFieldChrome(engine, builderContainer, "Inset")
					HideFieldChrome(engine, builderContainer, "InsetRight")
					engine:SkinTree(builderContainer, 6)
					if builderContainer.CloseButton then
						builderContainer.CloseButton.BFL_DarkNoButtonChrome = true
						engine:RestoreFrame(builderContainer.CloseButton)
					end
				end
				if WhoFrame.builderDocked and WhoFrame.builderFlyout then
					HideFrameChrome(engine, WhoFrame.builderFlyout)
				end

				local searchBuilderFrame = _G.BetterFriendlistSearchBuilderFrame
				if searchBuilderFrame then
					engine:SkinFrame(searchBuilderFrame, "popup", { stripTextures = true, textureAlpha = 0 })
				end
			end

			if WhoFrame.classicWhoButtonPool then
				for _, row in ipairs(WhoFrame.classicWhoButtonPool) do
					engine:SkinRow(row)
				end
			end
		end
	end

	function DarkTheme:SkinRaidFrame(engine)
		local frame = _G.BetterFriendsFrame
		local raid = frame and frame.RaidFrame
		if not raid then
			return
		end

		local control = raid.ControlPanel
		local modernRaidLayout = BFL.FriendsUI and BFL.FriendsUI:IsModernActive()
		local staticSkinKey = BuildSkinKey(
			raid,
			control,
			control and control.RaidInfoButton,
			control and control.ReadyCheckButton,
			control and control.EveryoneAssistCheckbox,
			raid.GroupsInset,
			raid.ConvertToRaidButton,
			raid.RaidToolsButton,
			control and control.CombatIcon,
			modernRaidLayout
		)
		if raid.BFL_DarkRaidSkinKey == staticSkinKey then
			for _, button in ipairs({
				control and control.RaidInfoButton,
				control and control.ReadyCheckButton,
				raid.ConvertToRaidButton,
				raid.RaidToolsButton,
				control and control.CombatIcon,
			}) do
				if button then
					engine:ApplyButtonState(button)
				end
			end
			RestoreClassicRaidRoleIcons(engine, raid)
			return
		end
		raid.BFL_DarkRaidSkinKey = staticSkinKey

		HideFrameChrome(engine, raid)
		HideFieldChrome(engine, raid, "ControlPanel")
		SkinButtonField(engine, raid.ControlPanel, "RaidInfoButton")
		if modernRaidLayout then
			-- Modern uses the same ThreeSlice/regular-button surface as Raid Info;
			-- the centered action glyph remains an overlay inside that surface.
			SkinButtonField(engine, control, "ReadyCheckButton")
		else
			SkinIconButtonField(engine, control, "ReadyCheckButton", {
				texture = control and control.ReadyCheckButton and control.ReadyCheckButton.Icon,
				size = 14,
			})
		end
		if modernRaidLayout then
			HideFieldChrome(engine, raid, "GroupsInset")
		else
			SkinField(engine, raid, "GroupsInset", "inset")
		end
		SkinButtonField(engine, raid, "ConvertToRaidButton")
		SkinButtonField(engine, raid, "RaidToolsButton")
		SkinButtonField(engine, raid.ControlPanel, "CombatIcon")
		engine:SkinTree(raid, 5)
		HideFrameChrome(engine, raid)
		HideFieldChrome(engine, raid, "ControlPanel")
		if modernRaidLayout then
			HideFieldChrome(engine, raid, "GroupsInset")
		else
			SkinField(engine, raid, "GroupsInset", "inset")
		end
		SkinRaidAssistCheckButtonField(engine, raid.ControlPanel, "EveryoneAssistCheckbox")
		RestoreClassicRaidRoleIcons(engine, raid)
	end

	function DarkTheme:SkinQuickJoin(engine)
		local frame = _G.BetterFriendsFrame
		local quickJoin = frame and frame.QuickJoinFrame
		if not quickJoin then
			return
		end

		local content = quickJoin.ContentInset
		if content then
			local listSurface = content.ScrollBoxContainer or content.ScrollBox
			local skinKey = tostring(content)
				.. ":"
				.. tostring(listSurface)
				.. ":"
				.. tostring(content.ScrollBar)
				.. ":"
				.. tostring(content.ClassicScrollBar)
				.. ":"
				.. tostring(content.JoinQueueButton)
			if quickJoin.BFL_DarkQuickJoinSkinKey ~= skinKey then
				quickJoin.BFL_DarkQuickJoinSkinKey = skinKey
				HideFrameChrome(engine, quickJoin)
				self:LayoutQuickJoinListChrome(engine, quickJoin)
				SkinButtonField(engine, content, "JoinQueueButton")
			elseif content.JoinQueueButton then
				engine:ApplyButtonState(content.JoinQueueButton)
			end
		else
			HideFrameChrome(engine, quickJoin)
		end
	end

	function DarkTheme:SkinIgnoreList(engine)
		local frame = _G.BetterFriendsFrame
		local ignore = frame and frame.IgnoreListWindow
		if not ignore then
			return
		end

		local staticSkinKey = BuildSkinKey(
			ignore,
			ignore.UnignorePlayerButton,
			ignore.GlobalIgnoreListButton,
			ignore.EnhanceQoLIgnoreButton,
			ignore.ScrollBox,
			ignore.ScrollBar,
			ignore.ClassicScrollBar,
			ignore.Inset and ignore.Inset.ClassicScrollBar
		)
		if ignore.BFL_DarkIgnoreListSkinKey == staticSkinKey then
			for _, button in ipairs({
				ignore.UnignorePlayerButton,
				ignore.GlobalIgnoreListButton,
				ignore.EnhanceQoLIgnoreButton,
			}) do
				if button then
					engine:ApplyButtonState(button)
				end
			end
			return
		end
		ignore.BFL_DarkIgnoreListSkinKey = staticSkinKey

		engine:SkinFrame(ignore, "popup", { stripTextures = true, textureAlpha = GetArtworkAlpha(0.08) })
		SkinButtonField(engine, ignore, "UnignorePlayerButton")
		SkinButtonField(engine, ignore, "GlobalIgnoreListButton")
		SkinButtonField(engine, ignore, "EnhanceQoLIgnoreButton")
		SkinField(engine, ignore, "ScrollBox", "inset")
		SkinScrollBarField(engine, ignore, "ScrollBar")
		SkinScrollBarField(engine, ignore, "ClassicScrollBar")
		SkinScrollBarField(engine, ignore.Inset, "ClassicScrollBar")
		engine:SkinTree(ignore, 5)
	end

	function DarkTheme:SkinGuildFrame(engine)
		local frame = _G.BetterFriendsFrame
		local guild = frame and frame.GuildFrame
		if not guild then
			return
		end

		local staticSkinKey = BuildSkinKey(
			guild,
			guild.SearchBox,
			guild.ListInset,
			guild.ScrollBox,
			guild.ScrollBar,
			guild.NameHeader,
			guild.RankHeader,
			guild.LevelHeader,
			guild.ZoneHeader,
			guild.ILvlHeader,
			guild.FilterAll,
			guild.FilterOnline,
			guild.FilterOffline,
			guild.ActionsButton,
			guild.InvitePlayerButton
		)
		if guild.BFL_DarkGuildSkinKey == staticSkinKey then
			for _, key in ipairs({
				"NameHeader",
				"RankHeader",
				"LevelHeader",
				"ZoneHeader",
				"ILvlHeader",
				"FilterAll",
				"FilterOnline",
				"FilterOffline",
				"ActionsButton",
				"InvitePlayerButton",
			}) do
				if guild[key] then
					engine:ApplyButtonState(guild[key])
				end
			end
			return
		end
		guild.BFL_DarkGuildSkinKey = staticSkinKey

		engine:SkinFrame(guild, "panel")
		SkinEditBoxField(engine, guild, "SearchBox")
		SkinField(engine, guild, "ListInset", "inset")
		SkinField(engine, guild, "ScrollBox", "inset")
		SkinScrollBarField(engine, guild, "ScrollBar")
		for _, key in ipairs({
			"NameHeader",
			"RankHeader",
			"LevelHeader",
			"ZoneHeader",
			"ILvlHeader",
			"FilterAll",
			"FilterOnline",
			"FilterOffline",
			"ActionsButton",
			"InvitePlayerButton",
		}) do
			SkinButtonField(engine, guild, key)
		end
		engine:SkinTree(guild, 5)

		SkinFrameByName(engine, "BFL_GuildMemberInfoPanel", "popup")
	end
end

if BFL.DeferredViewsReady then
	local DarkTheme = BFL:GetModule("DarkTheme")
	InstallWindowSkin(DarkTheme)
else
	BFL.InstallDarkThemeWindow = InstallWindowSkin
end
