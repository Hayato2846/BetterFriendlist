local _, BFL = ...
local FriendsUI = BFL:GetModule("FriendsUI")

local ApplyAtlasTexture, ApplySectionIcon, CUSTOM_TAB_ICON_ACTIVE_COLOR, CUSTOM_TAB_ICON_INACTIVE_COLOR,
		FRIENDS_RESTRICTED_SECTIONS, GetControlFontString, GetDB, GetL, LEGACY_HEADER_DROPDOWN_FIELDS,
		LEGACY_LAYOUT_KEY, MODERN_BLIZZARD_THEME_COLORS, MODERN_LAYOUT_KEY, MODERN_THEMED_PORTRAIT_OFFSET_X,
		MODERN_THEMED_PORTRAIT_OFFSET_Y, MODERN_THEMED_PORTRAIT_SIZE, MODERN_THEMED_SIDE_TAB_WIDTH, SECTION_BY_ID,
		SECTION_DEFINITIONS, STYLE_LEGACY, STYLE_MODERN = BFL.FriendsUIQASources()

function FriendsUI:RegisterTests()
	if self.testsRegistered then
		return
	end
	local TestSuite = BFL:GetModule("TestSuite")
	if not TestSuite or not TestSuite.RegisterTest then
		return
	end
	self.testsRegistered = true
	TestSuite:RegisterTest("ui", "FriendsUI_Defaults", {
		action = function(V)
			V:AssertEqual(self:GetDefaultRequestedStyle(true), STYLE_MODERN, "Retail defaults to Modern")
			V:AssertEqual(self:GetDefaultRequestedStyle(false), STYLE_LEGACY, "Classic defaults to Legacy")
			V:AssertEqual(
				self:ResolveRequestedStyle(nil, true, 0, 1),
				STYLE_LEGACY,
				"Retail stays on Legacy until the interface onboarding is confirmed"
			)
			V:AssertEqual(
				self:ResolveRequestedStyle(nil, true, 1, 1),
				STYLE_MODERN,
				"Completed Retail profiles retain the platform default fallback"
			)
			V:AssertEqual(
				self:ResolveRequestedStyle(STYLE_MODERN, true, 0, 1),
				STYLE_MODERN,
				"A stored Modern preference is preserved while onboarding is pending"
			)
			V:AssertEqual(
				self:ResolveRequestedStyle(STYLE_LEGACY, true, 1, 1),
				STYLE_LEGACY,
				"A stored Legacy preference is preserved after onboarding"
			)
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ModernThemePalette", {
		action = function(V)
			local palette = self:GetModernThemeColors(BFL.GetEffectiveTheme and BFL:GetEffectiveTheme() or "blizzard")
			for _, key in ipairs({
				"background",
				"surface",
				"inset",
				"control",
				"border",
				"accent",
				"text",
				"disabledText",
				"hover",
				"selected",
				"scrollThumb",
				"icon",
			}) do
				local color = palette and palette[key]
				V:Assert(type(color) == "table" and #color == 4, "Modern theme resolves the " .. key .. " color token")
			end
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ModernThemeSurfaceState", {
		condition = function()
			return self:IsModernActive() and self.root and self.root.ContentBackground
		end,
		action = function(V)
			self:ApplyTheme(BFL.GetEffectiveTheme and BFL:GetEffectiveTheme() or "blizzard")
			local flatTheme = BFL.UsesFlatTheme and BFL:UsesFlatTheme()
			V:Assert(self.root.ContentInsetTint ~= nil, "Modern theme owns a dedicated inset surface")
			V:AssertEqual(
				self.root.ContentInsetTint:IsShown(),
				flatTheme == true,
				"Modern inset tint is shown for flat themes"
			)
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ModernThemeChrome", {
		condition = function()
			return self:IsModernActive() and self.root and self.root.BottomActionBar
		end,
		action = function(V)
			local themed = BFL.UsesDarkSkinTheme and BFL:UsesDarkSkinTheme()
			if not themed then
				return
			end
			local addFriendButton = self.root.BottomActionBar.AddFriendButton
			local frame = BetterFriendsFrame
			V:Assert(
				frame and frame.BFL_DarkBackdrop and frame.BFL_DarkBackdrop:IsShown(),
				"Modern Dark/Custom replaces the complete main-window shell"
			)
			local frameEdge = frame and frame.NineSlice and (frame.NineSlice.TopEdge or frame.NineSlice.TopLeftCorner)
			V:Assert(
				not frameEdge or frameEdge:GetAlpha() == 0,
				"Modern Dark/Custom suppresses native ButtonFrame NineSlice artwork"
			)
			V:Assert(
				not self.root.BattleNetBar.BFL_DarkBackdrop or not self.root.BattleNetBar.BFL_DarkBackdrop:IsShown(),
				"Modern themed Battle.net bar leaves the overall header transparent"
			)
			V:Assert(
				not self.root.BattleNetBar.BFL_ModernThemeSurface
					or not self.root.BattleNetBar.BFL_ModernThemeSurface:IsShown(),
				"Modern themed Battle.net bar suppresses its owned surface"
			)
			V:Assert(
				not self.root.BattleNetBar.Background or not self.root.BattleNetBar.Background:IsShown(),
				"Modern themed Battle.net bar suppresses the native info background"
			)
			local battleNetDisplay = frame and frame.FriendsTabHeader and frame.FriendsTabHeader.BattlenetFrame
			V:Assert(
				battleNetDisplay
					and battleNetDisplay.BFL_ModernThemeSurface
					and battleNetDisplay.BFL_ModernThemeSurface:IsShown(),
				"Modern BattleTag display owns an opaque themed surface"
			)
			V:Assert(
				not battleNetDisplay.Background or not battleNetDisplay.Background:IsShown(),
				"Modern themed BattleTag display suppresses the native atlas"
			)
			V:AssertEqual(
				self.root.BattleNetBar.MenuButton:GetHeight(),
				battleNetDisplay:GetHeight(),
				"Modern themed menu and BattleTag display share one horizontal control line"
			)
			V:Assert(
				addFriendButton.BFL_DarkBackdrop and addFriendButton.BFL_DarkBackdrop:IsShown(),
				"Modern Add Friend uses the themed control backdrop"
			)
			V:Assert(
				not addFriendButton.Center or addFriendButton.Center:GetAlpha() == 0,
				"Modern ThreeSlice center artwork does not bleed through the themed button"
			)
			V:Assert(not self.root.TopFade:IsShown() and not self.root.BottomFade:IsShown(),
				"Flat themes do not turn the native gradients into fixed-width rectangles")
			local friendsTab = SECTION_BY_ID.friends and SECTION_BY_ID.friends.tab
			V:Assert(
				friendsTab and friendsTab.BFL_DarkBackdrop and friendsTab.BFL_DarkBackdrop:IsShown(),
				"Modern side tabs use the flat themed surface"
			)
			V:Assert(
				friendsTab and friendsTab.Background and friendsTab.Background:GetAlpha() == 0,
				"Modern side tabs suppress native common-sidetab artwork"
			)
			V:Assert(
				friendsTab and friendsTab.Icon and friendsTab.Icon:GetAlpha() > 0,
				"Modern side-tab icons remain visible after chrome replacement"
			)
			V:AssertEqual(
				friendsTab and friendsTab:GetWidth(),
				MODERN_THEMED_SIDE_TAB_WIDTH,
				"Modern themed side tabs use the compact width"
			)
			local firstTab
			for _, sectionID in ipairs(self:GetFriendTabOrder()) do
				local candidate = SECTION_BY_ID[sectionID] and SECTION_BY_ID[sectionID].tab
				if candidate and candidate:IsShown() then
					firstTab = candidate
					break
				end
			end
			local tabPoint, tabRelativeTo, tabRelativePoint, tabX
			if firstTab then tabPoint, tabRelativeTo, tabRelativePoint, tabX = firstTab:GetPoint(1) end
			local left = self:GetSideTabPosition() == "left"
			local tabOffset = self:GetNavigationTabOffsetX(true)
			V:Assert(
				firstTab
					and tabPoint == (left and "TOPRIGHT" or "TOPLEFT")
					and tabRelativeTo == frame
					and tabRelativePoint == (left and "TOPLEFT" or "TOPRIGHT")
					and tabX == (left and -tabOffset or tabOffset),
				"Modern side tabs use the active theme's offset from the main frame"
			)
			local iconPoint, iconRelativeTo, iconRelativePoint, iconX = friendsTab.Icon:GetPoint(1)
			V:Assert(
				iconPoint == "CENTER"
					and iconRelativeTo == friendsTab
					and iconRelativePoint == "CENTER"
					and iconX == 0,
				"Modern side-tab icons are centered in the compact surface"
			)
			local header = frame and frame.FriendsTabHeader
			V:AssertEqual(
				header and header.SearchBox and header.SearchBox:GetHeight(),
				self.root.FilterBar.FilterDropdown:GetHeight(),
				"Modern Friends search and filter controls share one height"
			)
			local searchIconPoint, searchIconRelativeTo, searchIconRelativePoint, searchIconX =
				header.SearchBox.searchIcon:GetPoint(1)
			local instructionPoint, instructionRelativeTo, instructionRelativePoint, instructionX =
				header.SearchBox.Instructions:GetPoint(1)
			V:Assert(
				searchIconPoint == "LEFT" and searchIconX == 3 and instructionPoint == "LEFT" and instructionX == 19,
				"Modern themed search glyph and placeholder use the corrected right-shifted inset"
			)
			local filterText = GetControlFontString(self.root.FilterBar.FilterDropdown)
			local filterLeftPoint, filterLeftRelativeTo, filterLeftRelativePoint, filterLeftX =
				filterText and filterText:GetPoint(1)
			local filterRightPoint, filterRightRelativeTo, filterRightRelativePoint, filterRightX =
				filterText and filterText:GetPoint(2)
			V:Assert(
				filterLeftPoint == "LEFT"
					and filterLeftX == 4
					and filterRightPoint == "RIGHT"
					and filterRightX == -24,
				"Modern themed dropdown content is centered inside the arrow-free area"
			)
			local copyButton = self.root.BattleNetBar.CopyBattleTagButton
			local palette = self:GetModernThemeColors()
			local copyR, copyG, copyB = copyButton.Icon:GetVertexColor()
			V:Assert(
				copyButton.Icon:IsDesaturated()
					and math.abs(copyR - 1) < 0.001
					and math.abs(copyG - 1) < 0.001
					and math.abs(copyB - 1) < 0.001,
				"Modern themed Copy BattleTag icon is white"
			)
			local tagR, tagG, tagB = battleNetDisplay.Tag:GetTextColor()
			V:Assert(
				math.abs(tagR - 1) < 0.001
					and math.abs(tagG - 1) < 0.001
					and math.abs(tagB - 1) < 0.001,
				"Modern themed BattleTag text is white"
			)
			local searchR, searchG, searchB = header.SearchBox.searchIcon:GetVertexColor()
			V:Assert(
				math.abs(searchR - palette.accent[1]) < 0.001
					and math.abs(searchG - palette.accent[2]) < 0.001
					and math.abs(searchB - palette.accent[3]) < 0.001,
				"Modern BFL search icon uses the accent color"
			)
			local streamerIcon = frame.StreamerModeButton and frame.StreamerModeButton.Icon
			local streamerR, streamerG, streamerB = streamerIcon and streamerIcon:GetVertexColor()
			V:Assert(
				streamerIcon
					and streamerIcon:IsDesaturated()
					and math.abs(streamerR - palette.accent[1]) < 0.001
					and math.abs(streamerG - palette.accent[2]) < 0.001
					and math.abs(streamerB - palette.accent[3]) < 0.001,
				"Modern themed Streamer Mode icon uses the accent color"
			)
			local scrollBar = frame.MinimalScrollBar
			local trackR, trackG, trackB = scrollBar.Track.Begin:GetVertexColor()
			local accentR, accentG, accentB = BFL:GetThemeAccentColor()
			V:Assert(
				scrollBar
					and not scrollBar.BFL_DarkScrollBarSkinned
					and scrollBar.BFL_NativeScrollbarStyle
					and scrollBar.Track
					and scrollBar.Track.Begin
					and scrollBar.Track.Begin:IsDesaturated()
					and math.abs(trackR - accentR) < 0.001
					and math.abs(trackG - accentG) < 0.001
					and math.abs(trackB - accentB) < 0.001,
				"Modern themed scrollbars retain native chrome in the theme accent"
			)
			for _, button in ipairs({ scrollBar.Back, scrollBar.Forward }) do
				local r, g, b = button.Texture:GetVertexColor()
				local enabled = button:IsEnabled()
				V:Assert(
					math.abs(r - (enabled and accentR or 1)) < 0.001
						and math.abs(g - (enabled and accentG or 1)) < 0.001
						and math.abs(b - (enabled and accentB or 1)) < 0.001
						and button.Texture:IsDesaturated(),
					"Modern scrollbar arrows use accent when enabled and gray when disabled"
				)
			end
			local friendRow
			local groupHeader
			local FriendsList = BFL:GetModule("FriendsList")
			if FriendsList and FriendsList.scrollBox and FriendsList.scrollBox.ForEachFrame then
				FriendsList.scrollBox:ForEachFrame(function(row)
					if row.travelPassButton then
						friendRow = friendRow or row
					elseif row.HeaderText then
						groupHeader = groupHeader or row
					end
				end)
			end
			if friendRow then
				V:Assert(
					friendRow.travelPassButton.BFL_DarkForceFlatButton
						and friendRow.travelPassButton.BFL_DarkBorderlessIconButton
						and friendRow.travelPassButton.BFL_DarkBackdrop
						and friendRow.travelPassButton.BFL_DarkBackdrop:IsShown()
						and friendRow.travelPassButton:GetNormalTexture():GetAlpha() == 0,
					"Modern themed Invite action uses the borderless icon skin"
				)
			end
			local recent = frame and frame.RecentAlliesFrame
			if recent and recent.ScrollBox and recent.ScrollBox.ForEachFrame then
				recent.ScrollBox:ForEachFrame(function(row)
					if row.PartyButton then
						V:Assert(
							row.PartyButton.BFL_DarkForceFlatButton
								and row.PartyButton.BFL_DarkBorderlessIconButton
								and row.PartyButton:GetNormalTexture():GetAlpha() == 0,
							"Modern Recent Allies Invite action uses the borderless icon skin"
						)
					end
				end)
			end
			if groupHeader then
				local groupNormal = groupHeader:GetNormalTexture()
				local groupR, groupG, groupB = groupNormal:GetVertexColor()
				V:Assert(
					groupNormal:GetAlpha() == 1
						and groupNormal:IsDesaturated()
						and groupR < 1
						and groupG < 1
						and groupB < 1
						and groupHeader:GetHighlightTexture():GetAlpha() == 0,
					"Modern themed group headers retain a visible darkened native texture without gold click corners"
				)
			end
			local raf = frame and frame.RecruitAFriendFrame
			local reward = raf and raf.RewardClaiming
			if raf and raf:IsShown() and reward then
				V:Assert(
					reward.BFL_DarkBackdrop and reward.BFL_DarkBackdrop:IsShown(),
					"Visible RAF reward panel uses the themed surface"
				)
				V:Assert(
					not reward.Background or reward.Background:GetAlpha() == 0,
					"Visible RAF reward panel suppresses native background artwork"
				)
				local recruitHeader = raf.RecruitList and raf.RecruitList.Header
				if recruitHeader then
					V:Assert(
						recruitHeader.BFL_DarkBackdrop and recruitHeader.BFL_DarkBackdrop:IsShown(),
						"Visible RAF list header uses the themed surface"
					)
					V:Assert(
						not recruitHeader.Background or recruitHeader.Background:GetAlpha() == 0,
						"Visible RAF list header suppresses its native stone divider"
					)
				end
			end
			local quickJoin = frame and frame.QuickJoinFrame
			local quickJoinContent = quickJoin and quickJoin.ContentInset
			if quickJoin and quickJoin:IsShown() and quickJoinContent then
				local listSurface = quickJoinContent.ScrollBoxContainer or quickJoinContent.ScrollBox
				V:Assert(
					(not quickJoinContent.BFL_DarkBackdrop or not quickJoinContent.BFL_DarkBackdrop:IsShown())
						and (not listSurface or not listSurface.BFL_DarkBackdrop or not listSurface.BFL_DarkBackdrop:IsShown()),
					"Modern themed Quick Join does not draw a private content border"
				)
			end
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ModernBlizzardSideTabState", {
		condition = function()
			local _, themed = self:GetModernThemeColors()
			return self:IsModernActive() and self.sideTabs and not themed
		end,
		action = function(V)
			self:ApplyTheme("blizzard")
			local frame = BetterFriendsFrame
			local raf = frame and frame.RecruitAFriendFrame
			local who = frame and frame.WhoFrame
			local raid = frame and frame.RaidFrame
			local quickJoin = frame and frame.QuickJoinFrame
			local WhoFrame = BFL:GetModule("WhoFrame")
			local builder = WhoFrame and WhoFrame.builder
			local actionButtons = {
				["shared bottom action"] = self.root.BottomActionBar and self.root.BottomActionBar.AddFriendButton,
				["Battle.net menu"] = self.root.BattleNetBar and self.root.BattleNetBar.MenuButton,
				["Real ID warning"] = self.root.RequestsFrame
					and self.root.RequestsFrame.RealIDWarning
					and self.root.RequestsFrame.RealIDWarning.ContinueButton,
				["RAF recruitment"] = frame and frame.RecruitmentButton,
				["RAF reward"] = raf and raf.RewardClaiming and raf.RewardClaiming.ClaimOrViewRewardButton,
				["RAF splash"] = raf and raf.SplashFrame and raf.SplashFrame.OKButton,
				["Who refresh"] = who and who.WhoButton,
				["Who add friend"] = who and who.AddFriendButton,
				["Who group invite"] = who and who.GroupInviteButton,
				["Raid info"] = raid and raid.ControlPanel and raid.ControlPanel.RaidInfoButton,
				["Raid ready check"] = raid and raid.ControlPanel and raid.ControlPanel.ReadyCheckButton,
				["Raid tools"] = raid and raid.RaidToolsButton,
				["Raid conversion"] = raid and raid.ConvertToRaidButton,
				["Quick Join action"] = quickJoin and quickJoin.ContentInset and quickJoin.ContentInset.JoinQueueButton,
				["Who builder search"] = builder and builder.searchBtn,
				["Who builder reset"] = builder and builder.resetBtn,
			}
			for label, button in pairs(actionButtons) do
				if label == "RAF recruitment" and frame and button == frame.bflModernRecruitmentButton then
					V:AssertEqual(button.baseWidth, 160, "Modern RAF recruitment keeps Blizzard's 160 px base width")
					V:AssertEqual(button.maxWidth, 400, "Modern RAF recruitment keeps Blizzard's 400 px maximum width")
					V:AssertEqual(
						button:GetParent(),
						self.root.BottomActionBar,
						"Modern RAF recruitment belongs to the visible Modern action footer"
					)
					V:Assert(
						button:GetFrameLevel() > self.root.BottomActionBar:GetFrameLevel(),
						"Modern RAF recruitment renders above the Modern action footer"
					)
					V:AssertEqual(
						button.buttonArtKit,
						"128-RedButton",
						"Blizzard theme keeps the native red SocialUI action-button art kit"
					)
					if button.GetScaledDesiredWidth then
						local expectedWidth = button:GetScaledDesiredWidth()
						V:Assert(
							math.abs(button:GetWidth() - expectedWidth) < 0.5,
							"Modern RAF recruitment keeps its scaled native width after preview text and disabled updates"
						)
					end
				end
				if button.Left and button.Center and button.Right and button.UpdateButton then
					V:Assert(
						not button.BFL_DarkBackdrop or not button.BFL_DarkBackdrop:IsShown(),
						"Blizzard " .. label .. " hides the Dark/Custom backdrop"
					)
					for sliceName, slice in pairs({ Left = button.Left, Center = button.Center, Right = button.Right }) do
						local r, g, b = slice:GetVertexColor()
						V:Assert(
							slice:GetAlpha() == 1
								and not slice:IsDesaturated()
								and math.abs(r - 1) < 0.001
								and math.abs(g - 1) < 0.001
								and math.abs(b - 1) < 0.001,
							"Blizzard " .. label .. " restores its native " .. sliceName .. " slice"
						)
					end
				end
			end
			for _, definition in ipairs(SECTION_DEFINITIONS) do
				local tab = definition.tab
				if tab and tab:IsShown() then
					local selected = self.selectedSection == definition.id
					V:AssertEqual(
						tab.SelectedTexture and tab.SelectedTexture:IsShown(),
						selected,
						"Blizzard side tabs expose the selected texture only for the active section"
					)
					V:AssertEqual(
						tab.HighlightTexture and tab.HighlightTexture:IsShown(),
						BFL:IsRegionMouseOver(tab),
						"Blizzard side-tab hover follows the actual mouse state"
					)
					if tab.BFL_RequestGlowActive ~= true then
						V:Assert(
							not tab.TabGlowAnimation:IsPlaying() and tab.TabGlow:GetAlpha() == 0,
							"Blizzard side tabs clear stale native glow animation state"
						)
					end
				end
			end
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_CapabilityFallback", {
		action = function(V)
			V:AssertEqual(
				self:IsModernStyleSelectable(),
				self:IsSocialUIAvailable(),
				"Modern selection follows SocialUI API presence, not Blizzard's runtime frame switch"
			)
			V:AssertEqual(self:ComputeEffectiveStyle(STYLE_MODERN, true, true), STYLE_MODERN, "Modern requires the Retail SocialUI API")
			V:AssertEqual(self:ComputeEffectiveStyle(STYLE_MODERN, true, false), STYLE_LEGACY, "Missing SocialUI API falls back")
			V:AssertEqual(
				self:ComputeEffectiveStyle(STYLE_MODERN, true, false, true),
				STYLE_MODERN,
				"Retail developer override can force Modern without the SocialUI API"
			)
			V:AssertEqual(self:ComputeEffectiveStyle(STYLE_MODERN, false, true), STYLE_LEGACY, "Classic remains Legacy")
			V:AssertEqual(
				self:ComputeEffectiveStyle(STYLE_MODERN, false, false, true),
				STYLE_LEGACY,
				"Developer override never enables Modern on Classic"
			)
			V:AssertEqual(
				self:ComputeEffectiveStyle(STYLE_LEGACY, true, true, true),
				STYLE_LEGACY,
				"Requested Legacy wins over the developer override"
			)
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_RecentAlliesLegacyGroups", {
		action = function(V)
			local RecentAllies = BFL:GetModule("RecentAllies")
			if not RecentAllies or not RecentAllies.PartitionByPinAndLegacyState then
				V:Skip("Recent Allies is unavailable")
				return
			end
			local legacy, pinned, other = RecentAllies:PartitionByPinAndLegacyState({
				{ id = "other", stateData = {} },
				{ id = "pinned", stateData = { pinExpirationDate = 1 } },
				{ id = "legacy", stateData = { pinExpirationDate = 1, isConvertedLegacyFriend = true } },
				{ id = "nil-state" },
			})
			V:AssertEqual(legacy[1].id, "legacy", "Converted Legacy friends own the first Recent Allies group")
			V:AssertEqual(pinned[1].id, "pinned", "Pinned allies own the second Recent Allies group")
			V:AssertEqual(other[1].id, "other", "Unpinned allies remain in the final Recent Allies group")
			V:AssertEqual(#other, 2, "Missing stateData safely behaves like a normal ally")
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_SectionOrder", {
		action = function(V)
			V:AssertEqual(
				table.concat(self:NormalizeFriendTabOrder({}), ","),
				"friends,recent_allies,quick_join,friend_requests,recruit_a_friend,raid,guild,who",
				"Default section order must match SocialUI"
			)
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_FriendTabPreferences", {
		action = function(V)
			local db = GetDB()
			if not db then
				V:Skip("Database is unavailable")
				return
			end
			local originalOrder = db.modernFriendTabOrder
			local originalVisibility = db.modernFriendTabVisibility
			local originalPopulatedOnly = db.modernFriendTabPopulatedOnly
			local originalStyle = self.appliedStyle
			local ok, err = pcall(function()
				self.appliedStyle = STYLE_MODERN
				db.modernFriendTabOrder = { "who", "friends", "who", "unknown" }
				db.modernFriendTabVisibility = { raid = false }
				db.modernFriendTabPopulatedOnly = { friend_requests = true, quick_join = true }
				local all = {}
				for _, definition in ipairs(SECTION_DEFINITIONS) do
					all[definition.id] = true
				end
				local sections = self:BuildAvailableSectionIDs(all, {
					friend_requests = 0,
					quick_join = 2,
				})
				V:AssertEqual(
					table.concat(sections, ","),
					"who,friends,recent_allies,quick_join,recruit_a_friend,guild",
					"Order, general visibility, and populated-only visibility compose without layout gaps"
				)
				V:AssertEqual(
					table.concat(self:NormalizeFriendTabOrder({ "raid", "raid", "invalid" }), ","),
					"raid,friends,recent_allies,quick_join,friend_requests,recruit_a_friend,guild,who",
					"Saved tab order is deduplicated and completed with new tabs"
				)
			end)
			db.modernFriendTabOrder = originalOrder
			db.modernFriendTabVisibility = originalVisibility
			db.modernFriendTabPopulatedOnly = originalPopulatedOnly
			self.appliedStyle = originalStyle
			if not ok then
				error(err)
			end
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_LegacyTabMapping", {
		action = function(V)
			V:AssertEqual(self:GetSectionForLegacyTabs(1, 2), "recent_allies", "Top tab 2 maps to Recent Allies")
			V:AssertEqual(self:GetSectionForLegacyTabs(4, 1), "quick_join", "Bottom tab 4 maps to Quick Join")
			V:AssertEqual(self:GetSectionForLegacyTabs(2, 1), "who", "Bottom tab 2 maps to Who")
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_SeparateInviteProvider", {
		action = function(V)
			V:Assert(self:ShouldShowInvitesInline(STYLE_LEGACY), "Legacy keeps invites inline")
			V:Assert(not self:ShouldShowInvitesInline(STYLE_MODERN), "Modern uses the request provider")
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_SeparateFrameGeometry", {
		action = function(V)
			V:AssertEqual(self:GetLayoutKeyForStyle(STYLE_LEGACY), LEGACY_LAYOUT_KEY, "Legacy uses the Default geometry")
			V:AssertEqual(self:GetLayoutKeyForStyle(STYLE_MODERN), MODERN_LAYOUT_KEY, "Modern uses separate Retail geometry")
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ModernScrollBarGrid", {
		action = function(V)
			V:AssertEqual(self:GetModernScrollBoxRightInset(), 18, "Modern section content leaves an 18 px scrollbar gutter")
			local expectedGap = self.currentTheme == "msuf" and 6 or 7
			V:AssertEqual(self:GetModernScrollBarGap(), expectedGap, "Modern scrollbars use the active theme gutter")
			V:AssertEqual(self:GetModernScrollBarLeftInset(), 18 - expectedGap, "Every Modern scrollbar shares the Friends X position")
			if self:IsModernActive() and BetterFriendsFrame and BetterFriendsFrame.RecentAlliesFrame then
				self:ApplyModernScrollBarGeometry()
				local friends = BetterFriendsFrame.ScrollFrame
				local recent = BetterFriendsFrame.RecentAlliesFrame.ScrollBox
				local anchoredScrollBars = {
					{ BetterFriendsFrame.MinimalScrollBar, friends, "Friends" },
					{ BetterFriendsFrame.RecentAlliesFrame.ScrollBar, recent, "Recent Allies" },
				}
				local recruitList = BetterFriendsFrame.RecruitAFriendFrame
					and BetterFriendsFrame.RecruitAFriendFrame.RecruitList
				if recruitList then
					anchoredScrollBars[#anchoredScrollBars + 1] = {
						recruitList.ScrollBar,
						recruitList.ScrollBox,
						"Recruit A Friend",
					}
				end
				local quickJoinInset = BetterFriendsFrame.QuickJoinFrame
					and BetterFriendsFrame.QuickJoinFrame.ContentInset
				if quickJoinInset then
					anchoredScrollBars[#anchoredScrollBars + 1] = {
						quickJoinInset.ScrollBar,
						quickJoinInset.ScrollBoxContainer,
						"Quick Join",
					}
				end
				if BetterFriendsFrame.WhoFrame then
					anchoredScrollBars[#anchoredScrollBars + 1] = {
						BetterFriendsFrame.WhoFrame.ScrollBar,
						BetterFriendsFrame.WhoFrame.ScrollBox,
						"Who",
					}
				end
				if BetterFriendsFrame.GuildFrame then
					anchoredScrollBars[#anchoredScrollBars + 1] = {
						BetterFriendsFrame.GuildFrame.ScrollBar,
						BetterFriendsFrame.GuildFrame.ScrollBox,
						"Guild",
					}
				end
				if self.root and self.root.RequestsFrame then
					anchoredScrollBars[#anchoredScrollBars + 1] = {
						self.root.RequestsFrame.ScrollBar,
						self.root.RequestsFrame.ScrollBox,
						"Friend Requests",
					}
				end
				for _, entry in ipairs(anchoredScrollBars) do
					local scrollBar, scrollBox, label = entry[1], entry[2], entry[3]
					if scrollBar and scrollBox then
						V:AssertEqual(
							scrollBar:GetWidth(),
							BetterFriendsFrame.MinimalScrollBar:GetWidth(),
							label .. " scrollbar uses the Friends rail width"
						)
						local topLeftAnchor
						for pointIndex = 1, scrollBar:GetNumPoints() do
							local point, relativeTo, relativePoint, xOffset = scrollBar:GetPoint(pointIndex)
							if point == "TOPLEFT" then
								topLeftAnchor = { relativeTo, relativePoint, xOffset }
								break
							end
						end
						V:Assert(topLeftAnchor ~= nil, label .. " scrollbar has a top-left anchor")
						if topLeftAnchor then
							V:Assert(
								topLeftAnchor[1] == scrollBox,
								label .. " scrollbar anchors to its content viewport"
							)
							V:AssertEqual(
								topLeftAnchor[2],
								"TOPRIGHT",
								label .. " scrollbar follows the viewport's right edge"
							)
							V:AssertEqual(
								topLeftAnchor[3],
								expectedGap,
								label .. " scrollbar uses the active theme gutter"
							)
						end
					end
				end
				V:Assert(
					friends and recent and math.abs(friends:GetHeight() - recent:GetHeight()) < 0.5,
					"Friends and Recent Allies scroll viewports use the same height"
				)
				if quickJoinInset and self.root and self.root.RequestsFrame then
					local requests = self.root.RequestsFrame
					self:ApplyModernQuickJoinGeometry("quick_join")
					self:LayoutRequestsFrame()
					V:Assert(
						math.abs(quickJoinInset.ScrollBoxContainer:GetHeight() - requests.ScrollBox:GetHeight()) < 0.5,
						"Quick Join and Friend Requests use the same full-height scroll viewport"
					)
					self:ApplyModernQuickJoinGeometry(self.selectedSection)
				end
			end
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ModernRAFFooterReservation", {
		action = function(V)
			V:Assert(
				self:ShouldReserveModernActionFooter("recruit_a_friend"),
				"Modern Recruit A Friend reserves the action footer for its Recruitment button"
			)
			V:Assert(
				not self:ShouldReserveModernActionFooter("raid"),
				"Modern sections without bottom actions keep the full content height"
			)
			local frame = BetterFriendsFrame
			local recruitmentButton = frame and frame.bflModernRecruitmentButton
			if self.root and recruitmentButton then
				V:AssertEqual(
					recruitmentButton:GetParent(),
					self.root.BottomActionBar,
					"Every Modern theme keeps RAF recruitment on the shared footer layer"
				)
			end
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ModernRequestLevels", {
		action = function(V)
			local levels = Enum and Enum.BattleNetFriendLevel
			if not levels then
				V:Skip("BattleNet friend levels are unavailable")
				return
			end
			V:AssertEqual(self:GetFriendLevelLabel(levels.BattleTag), GetL().FRIENDS_UI_REQUEST_BATTLETAG or "BattleTag", "BattleTag request label")
			V:AssertEqual(self:GetFriendLevelLabel(levels.RealID), GetL().FRIENDS_UI_REQUEST_REAL_ID or "Real ID", "Real ID request label")
			V:AssertEqual(self:GetFriendLevelLabel(levels.Title), GetL().FRIENDS_UI_REQUEST_TITLE or "World of Warcraft", "Title request label")
			V:Assert(self:IsTitleInvite(levels.Title), "Title requests use the WoW card surface")
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ModernAuxiliarySpacing", {
		condition = function()
			return BetterFriendsFrame ~= nil
		end,
		action = function(V)
			if not BFL.WindowGeometry:GetRect(BetterFriendsFrame) then
				V:Skip("The friends window geometry is not resolved")
				return
			end
			local right = self:GetSideTabPosition() == "right"
			local expectedOffset = (self:IsModernActive() or self:HasVisibleModernSideTabs()) and right and 68 or 5
			V:AssertEqual(self:GetAuxiliaryWindowOffset(), expectedOffset, "Auxiliary window spacing follows the active UI style")
			local originalSideTabs = self.sideTabs
			local originalIsModernActive = self.IsModernActive
			self.sideTabs = {
				{
					IsVisible = function()
						return true
					end,
				},
			}
			self.IsModernActive = function()
				return false
			end
			local transitionOffset = self:GetAuxiliaryWindowOffset()
			self.sideTabs = originalSideTabs
			self.IsModernActive = originalIsModernActive
			V:AssertEqual(transitionOffset, right and 68 or 5, "Visible Modern side tabs remain authoritative during style transitions")
			self.sideTabs = nil
			self.IsModernActive = function()
				return false
			end
			local customLegacyOffset = self:GetAuxiliaryWindowOffset(12)
			self.sideTabs = originalSideTabs
			self.IsModernActive = originalIsModernActive
			V:AssertEqual(customLegacyOffset, 12, "Auxiliary integrations preserve their Legacy spacing")
			local anchor
			local shown = false
			local active = true
			local moverState = { isApplying = false }
			local probe = {
				GetParent = function()
					return BetterFriendsFrame
				end,
				GetEffectiveScale = function() return BetterFriendsFrame:GetEffectiveScale() end,
				GetWidth = function() return 160 end,
				GetHeight = function() return 200 end,
				GetSize = function() return 160, 200 end,
				IsProtected = function() return false end,
				IsShown = function() return active and shown end,
				HookScript = function() end,
				Show = function()
					shown = true
					-- Reproduce Blizzard restoring RaidInfoFrame's native zero-gap point.
					anchor = { "TOPLEFT", BetterFriendsFrame, "TOPRIGHT", 0, -28 }
				end,
				ClearAllPoints = function()
					anchor = nil
				end,
				SetPoint = function(_, ...)
					if moverState.isApplying then
						anchor = { ... }
					else
						-- Reproduce a mover restoring its saved UIParent position.
						anchor = { "TOPLEFT", UIParent, "TOPLEFT", 395, -217 }
					end
				end,
			}
			local originalGetMoverState = self.GetRaidInfoMoverRuntimeState
			self.GetRaidInfoMoverRuntimeState = function()
				return moverState
			end
			local anchored = self:ShowAndAnchorRaidInfoFrame(probe)
			self.GetRaidInfoMoverRuntimeState = originalGetMoverState
			active = false
			if self.auxiliaryWindows then self.auxiliaryWindows[probe] = nil end
			V:Assert(anchored, "Raid Info uses the shared auxiliary-window anchor")
			V:Assert(shown, "Raid Info is shown before BFL finalizes its docked anchor")
			V:AssertEqual(moverState.isApplying, false, "Raid Info preserves the external mover's runtime state")
			V:AssertEqual(anchor[2], BetterFriendsFrame, "Raid Info anchors to BetterFriendlist")
			local leftSide = probe.BFL_DockSide == "left"
			V:AssertEqual(anchor[1], leftSide and "TOPRIGHT" or "TOPLEFT", "Raid Info uses its chosen dock side")
			V:AssertEqual(anchor[3], leftSide and "TOPLEFT" or "TOPRIGHT", "Raid Info retains its owner-relative anchor")
			local geometry = BFL.WindowGeometry
			local x, y, width, height = geometry:GetRect(BetterFriendsFrame)
			local ratio = geometry:GetRatio(probe)
			local dockLeft = x + (leftSide and 0 or width) + anchor[4] * ratio - (leftSide and 160 * ratio or 0)
			local dockTop = y + height + anchor[5] * ratio
			V:Assert(dockLeft >= -.01 and dockLeft + 160 * ratio <= UIParent:GetWidth() + .01, "Raid Info remains reachable horizontally")
			V:Assert(dockTop <= UIParent:GetHeight() + .01 and dockTop - 200 * ratio >= -.01, "Raid Info remains reachable vertically")
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ModernSimplePortraitReopen", {
		condition = function()
			return self:IsModernActive()
				and self.root
				and self.root.PortraitOverlay
				and BetterFriendsFrame
				and BetterFriendsFrame.NineSlice
				and BetterFriendsFrame.NineSlice.TopLeftCorner
		end,
		action = function(V)
			local db = GetDB()
			if not db then
				V:Skip("Database is unavailable")
				return
			end
			local frame = BetterFriendsFrame
			local topLeftCorner = frame.NineSlice.TopLeftCorner
			local originalSimpleMode = db.simpleMode
			local ok, err = pcall(function()
				db.simpleMode = true
				for pass = 1, 2 do
					-- Simulate PortraitFrame restoring its artwork while the panel opens.
					if frame.SetPortraitShown then
						frame:SetPortraitShown(true)
					end
					ApplyAtlasTexture(topLeftCorner, "UI-Frame-PortraitMetal-CornerTopLeft")
					self.root.PortraitOverlay:Show()
					self:ApplyModernPortrait()
					V:Assert(not self.root.PortraitOverlay:IsShown(), "Modern Simple Mode hides its portrait overlay on pass " .. pass)
					if frame.portrait then
						V:Assert(not frame.portrait:IsShown(), "Modern Simple Mode re-hides the native portrait on pass " .. pass)
					end
					if topLeftCorner.GetAtlas then
						V:AssertEqual(topLeftCorner:GetAtlas(), "UI-Frame-Metal-CornerTopLeft", "Modern Simple Mode restores the non-portrait corner on pass " .. pass)
					end
				end
				db.simpleMode = false
				self:ApplyModernPortrait()
				V:AssertEqual(self.root.PortraitOverlay:IsShown(), not (BFL.IsThemeAvatarHidden and BFL:IsThemeAvatarHidden()),
					"Standard Mode respects the theme avatar setting")
				V:Assert(not self.root.PortraitOverlay:IsMouseEnabled(), "Modern portrait is decorative")
				V:Assert(not self.root.PortraitOverlay.HitButton, "Modern portrait has no hit target")
				V:Assert(
					not frame.PortraitButton or not frame.PortraitButton:IsShown(),
					"Modern hides the legacy portrait"
				)
				if BFL.UsesFlatTheme and BFL:UsesFlatTheme() then
					local point, relativeTo, relativePoint, x, y = self.root.PortraitOverlay:GetPoint(1)
					V:AssertEqual(self.root.PortraitOverlay:GetWidth(), MODERN_THEMED_PORTRAIT_SIZE, "Modern flat-theme portrait uses the compact square width")
					V:AssertEqual(self.root.PortraitOverlay:GetHeight(), MODERN_THEMED_PORTRAIT_SIZE, "Modern flat-theme portrait uses the compact square height")
					V:Assert(
						point == "TOPLEFT"
							and relativeTo == frame
							and relativePoint == "TOPLEFT"
							and x == MODERN_THEMED_PORTRAIT_OFFSET_X
							and y == MODERN_THEMED_PORTRAIT_OFFSET_Y
							and not self.root.PortraitOverlay.Mask:IsShown(),
						"Modern flat-theme portrait is square and contained by the main frame"
					)
					V:Assert(
						frame._bflModernPortraitChromeShown == false
							and (not frame.PortraitContainer or not frame.PortraitContainer:IsShown()),
						"Modern flat themes keep Blizzard's native portrait ring suppressed"
					)
				end
			end)
			db.simpleMode = originalSimpleMode
			self:ApplyModernPortrait()
			if not ok then
				error(err)
			end
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ModernSimpleModeChrome", {
		condition = function()
			return self:IsModernActive() and self.root and BetterFriendsFrame and BetterFriendsFrame.FriendsTabHeader
		end,
		action = function(V)
			local db = GetDB()
			if not db then
				V:Skip("Database is unavailable")
				return
			end
			local previousSection = self.selectedSection or "friends"
			local originalSimpleMode = db.simpleMode
			local originalSimpleModeShowSearch = db.simpleModeShowSearch
			local ok, err = pcall(function()
				self.selectedSection = "friends"
				local Settings = BFL:GetModule("Settings")
				V:AssertNotNil(Settings, "Settings module should drive the real Simple Mode path")
				Settings:OnSimpleModeChanged(true)
				Settings:OnSimpleModeShowSearchChanged(false)
				local header = BetterFriendsFrame.FriendsTabHeader
				local insetPoint, insetRelativeTo, insetRelativePoint, insetX, insetY = BetterFriendsFrame.Inset:GetPoint(1)
				V:Assert(not self.root.FilterBar:IsShown(), "Modern Simple Mode hides the Contacts filter bar")
				V:Assert(not header.SearchBox:IsShown(), "Modern Simple Mode hides Contacts search")
				V:Assert(not self.root.FilterBar.FilterDropdown:IsShown(), "Modern Simple Mode hides Quick Filter")
				V:Assert(not self.root.FilterBar.SortButton:IsShown(), "Modern Simple Mode hides Sort")
				V:Assert(
					insetPoint == "TOPLEFT"
						and insetRelativeTo == self.root.TopDivider
						and insetRelativePoint == "BOTTOMLEFT"
						and insetX == 3
						and insetY == -7,
					"Modern Simple Mode expands the Contacts list into the hidden control row"
				)
				Settings:OnSimpleModeShowSearchChanged(true)
				local searchPoint, searchRelativeTo, searchRelativePoint, searchX = header.SearchBox:GetPoint(2)
				V:Assert(self.root.FilterBar:IsShown(), "Modern Simple Mode can retain its compact search row")
				V:Assert(header.SearchBox:IsShown(), "Modern Simple Mode search option shows Contacts search")
				V:Assert(not self.root.FilterBar.FilterDropdown:IsShown(), "Modern Simple Mode search keeps Quick Filter in the menu")
				V:Assert(not self.root.FilterBar.SortButton:IsShown(), "Modern Simple Mode search keeps Sort in the menu")
				V:Assert(
					searchPoint == "RIGHT"
						and searchRelativeTo == self.root.FilterBar
						and searchRelativePoint == "RIGHT"
						and searchX == -7,
					"Modern Simple Mode search expands across the hidden filter controls"
				)
				self.selectedSection = "who"
				self:RefreshModernConfigurationLayout("test-directory")
				V:Assert(self.root.FilterBar:IsShown(), "Modern Simple Mode preserves directory-specific controls")
			end)
			db.simpleMode = originalSimpleMode
			db.simpleModeShowSearch = originalSimpleModeShowSearch
			self.selectedSection = previousSection
			self:RefreshModernConfigurationLayout("test-restore")
			if not ok then
				error(err)
			end
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_StatusSelectionAlignment", {
		condition = function()
			local header = BetterFriendsFrame and BetterFriendsFrame.FriendsTabHeader
			local dropdown = header and header.StatusDropdown
			return BFL.IsRetail
				and BFL.FrameInitializer
				and BFL.FrameInitializer.AlignStatusDropdownSelection
				and dropdown
				and (dropdown.Text or dropdown.TextRegion or dropdown.SelectionText)
		end,
		action = function(V)
			local dropdown = BetterFriendsFrame.FriendsTabHeader.StatusDropdown
			local text = dropdown.Text or dropdown.TextRegion or dropdown.SelectionText
			V:Assert(BFL.FrameInitializer:AlignStatusDropdownSelection(dropdown), "Retail status selection exposes alignable text")
			local leftPoint, leftRelativeTo, leftRelativePoint, leftX, leftY = text:GetPoint(1)
			local rightPoint, rightRelativeTo, rightRelativePoint, rightX, rightY = text:GetPoint(2)
			V:Assert(
				leftPoint == "LEFT"
					and leftRelativeTo == dropdown
					and leftRelativePoint == "LEFT"
					and leftX == 4
					and leftY == 0
					and rightPoint == "RIGHT"
					and rightRelativeTo == dropdown
					and rightRelativePoint == "RIGHT"
					and rightX == -20
					and rightY == 0,
				"Retail status selection uses the centered Modern inset contract in both UI styles"
			)
			V:AssertEqual(text:GetJustifyH(), "CENTER", "Retail status selection is horizontally centered")
			V:AssertEqual(text:GetJustifyV(), "MIDDLE", "Retail status selection is vertically centered")
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ModernRaidChrome", {
		condition = function()
			local raid = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
			return self:IsModernActive() and raid and raid.ControlPanel and raid.GroupsInset
		end,
		action = function(V)
			local raid = BetterFriendsFrame.RaidFrame
			local control = raid.ControlPanel
			control.RaidInfoButton:SetText("")
			control.RaidInfoButton:Hide()
			self:ApplyModernRaidGeometry()
			V:Assert(control.RaidInfoButton:IsShown(), "Modern Raid Info restores its visible state during layout")
			V:AssertEqual(control.RaidInfoButton:GetText(), RAID_INFO, "Modern Raid Info restores its localized label")
			V:Assert(control.EveryoneAssistIcon:IsShown(), "Modern Raid shows Blizzard's separate assist icon")
			V:Assert(control.RoleSummary:IsShown(), "Modern Raid uses BFL's compact combined role summary")
			local PreviewMode = BFL:GetModule("PreviewMode")
			if PreviewMode and PreviewMode.IsComponentEnabled and PreviewMode:IsComponentEnabled("raid") then
				local roleSummary = control.RoleSummary
				for _, countRegion in ipairs({ roleSummary.TankCount, roleSummary.HealerCount, roleSummary.DamagerCount }) do
					if countRegion then
						V:Assert(#tostring(countRegion:GetText() or "") >= 2, "Raid preview role counts always use two digits")
					end
				end
			end
			V:Assert(not control.TankFrame:IsShown() and not control.HealerFrame:IsShown() and not control.DamagerFrame:IsShown(), "Modern Raid hides the expanded role counters")
			V:AssertEqual(control:GetHeight(), 32, "Modern Raid uses the compact control row")
			V:Assert(
				control.RaidInfoButton:GetWidth() >= 80 and control.RaidInfoButton:GetWidth() <= 88,
				"Modern Raid Info flexes only within its text-safe width range"
			)
			V:AssertEqual(control.RaidInfoButton:GetHeight(), 28, "Modern Raid Info uses the compact utility height")
			V:AssertEqual(control.ReadyCheckButton, control.BFL_ModernReadyCheckButton, "Modern Raid Ready Check uses its runtime SquareIcon button")
			V:AssertEqual(control.ReadyCheckButton.BFL_TemplateName, "SquareIconButtonTemplate", "Modern Raid Ready Check uses Blizzard's icon-button surface")
			V:AssertEqual(control.ReadyCheckButton:GetWidth(), 28, "Modern Raid Ready Check uses a compact square icon-button width")
			V:AssertEqual(control.ReadyCheckButton:GetHeight(), control.RaidInfoButton:GetHeight(), "Modern Raid Ready Check matches Raid Info height")
			local _, controlCenterY = control:GetCenter()
			for label, region in pairs({
				["Assist All"] = control.EveryoneAssistCheckbox,
				["Raid Help"] = BetterFriendsFrame.HelpButton,
				["role counts"] = control.RoleSummary,
				["member count"] = control.MemberCount,
				["Ready Check"] = control.ReadyCheckButton,
				["Raid Info"] = control.RaidInfoButton,
			}) do
				local _, regionCenterY = region:GetCenter()
				V:Assert(
					controlCenterY and regionCenterY and math.abs(regionCenterY - controlCenterY) < 0.5,
					"Modern Raid " .. label .. " shares the control-row centerline"
				)
			end
			V:Assert(control.ReadyCheckButton.Icon ~= nil, "Modern Raid Ready Check keeps its action icon")
			local readyR, readyG, readyB = control.ReadyCheckButton.Icon:GetVertexColor()
			local palette, themed = self:GetModernThemeColors()
			if themed then
				local expectedColor = palette.accent
				if not control.ReadyCheckButton:IsEnabled() then
					local disabledFont = control.ReadyCheckButton:GetDisabledFontObject()
					if disabledFont and disabledFont.GetTextColor then
						local r, g, b = disabledFont:GetTextColor()
						expectedColor = { r, g, b }
					else
						expectedColor = palette.disabledText
					end
				end
				V:Assert(
					math.abs(readyR - expectedColor[1]) < 0.001
						and math.abs(readyG - expectedColor[2]) < 0.001
						and math.abs(readyB - expectedColor[3]) < 0.001,
					"Modern BFL Ready Check icon follows its enabled or disabled text color"
				)
			end
			local readyPoint, readyRelativeTo, readyRelativePoint, readyX = control.ReadyCheckButton:GetPoint(1)
			V:Assert(
				readyPoint == "TOPRIGHT"
					and readyRelativeTo == control.RaidInfoButton
					and readyRelativePoint == "TOPLEFT"
					and (readyX == -2 or readyX == -4),
				"Modern Raid Ready Check owns a non-overlapping slot before Raid Info"
			)
			V:Assert(
				not tostring(control.MemberCount:GetText() or ""):find("|T", 1, true),
				"Modern Raid member count contains text only and no icon"
			)
			local countPoint, countRelativeTo, countRelativePoint, countX = control.MemberCount:GetPoint(1)
			V:Assert(
				countPoint == "LEFT"
					and countRelativeTo == control.RoleSummary.DamagerIcon
					and countRelativePoint == "RIGHT"
					and (countX == 2 or countX == 6),
				"Modern Raid member count follows the final visible role cell"
			)
			local helpRight = BetterFriendsFrame.HelpButton:GetRight()
			local roleLeft = control.RoleSummary:GetLeft()
			V:Assert(helpRight and roleLeft and (roleLeft - helpRight) >= 2, "Modern Raid role counts do not overlap Raid Help")
			if control.ReadyCheckButton:IsShown() then
				local memberRight = control.MemberCount:GetRight()
				local readyLeft = control.ReadyCheckButton:GetLeft()
				V:Assert(
					memberRight and readyLeft and (readyLeft - memberRight) >= 2,
					"Modern Raid leaves a visible gap between member count and Ready Check"
				)
			end
			local helpPoint, helpRelativeTo, helpRelativePoint = BetterFriendsFrame.HelpButton:GetPoint(1)
			V:AssertEqual(helpPoint, "LEFT", "Modern Raid help follows Assist All horizontally")
			V:AssertEqual(helpRelativeTo, control.EveryoneAssistLabel, "Modern Raid help sits directly after the Assist All label")
			V:AssertEqual(helpRelativePoint, "RIGHT", "Modern Raid help uses the Assist All label's right edge")
			V:Assert(not raid.GroupsInset.Bg or not raid.GroupsInset.Bg:IsShown(), "Modern Raid has no shared group inset background")
			V:AssertEqual(raid.RaidToolsButton:GetHeight(), raid.ConvertToRaidButton:GetHeight(), "Modern Raid footer buttons share one baseline and height")
			V:Assert(math.abs(raid.RaidToolsButton:GetBottom() - raid.ConvertToRaidButton:GetBottom()) < 0.5, "Modern Raid footer buttons share one baseline")
			local RaidFrame = BFL:GetModule("RaidFrame")
			RaidFrame._lastLayoutWidth = nil
			RaidFrame._lastLayoutHeight = nil
			RaidFrame:UpdateGroupLayout()
			local firstGroup = raid.GroupsInset.GroupsContainer.Group1
			local firstSlot = firstGroup.Slot1
			local lastSlot = firstGroup.Slot5
			RaidFrame:InitializeMemberButtons()
			V:Assert(firstSlot._bflRankTooltip ~= nil, "Raid rank icon owns a Blizzard-style hover tooltip hitbox")
			V:Assert(firstSlot._bflMainTankTooltip ~= nil, "Main Tank icon owns a Blizzard-style hover tooltip hitbox")
			V:Assert(firstSlot._bflMainAssistTooltip ~= nil, "Main Assist icon owns a Blizzard-style hover tooltip hitbox")
			V:Assert(not firstSlot.Background:IsShown(), "Modern Raid member rows do not restore the legacy black background")
			V:AssertEqual(firstSlot.ClassColorTint:IsShown(), firstSlot.memberData ~= nil, "Modern Raid only shows the background tint on occupied rows")
			if firstSlot.memberData and firstSlot.memberData._isMock then
				if firstSlot.memberData.rank == 2 and firstSlot.RankIcon.GetAtlas then
					V:AssertEqual(firstSlot.RankIcon:GetAtlas(), "friends-icon-raidLead", "Raid leader uses the 12.1 SocialUI atlas")
				elseif firstSlot.memberData.rank == 1 and firstSlot.RankIcon.GetAtlas then
					V:AssertEqual(firstSlot.RankIcon:GetAtlas(), "friends-icon-raidAssist", "Raid assistant uses the 12.1 SocialUI atlas")
				end
			end
			local _, groupLabelSize = firstGroup.GroupTitle:GetFont()
			local _, nativeLabelSize = GameFontHighlight:GetFont()
			V:Assert(groupLabelSize and nativeLabelSize and math.abs(groupLabelSize - nativeLabelSize) < 0.01, "Modern Raid group labels use the native GameFontHighlight size")
			local groupBottom = firstGroup:GetBottom()
			local slotBottom = lastSlot:GetBottom()
			V:Assert(groupBottom and slotBottom and slotBottom >= groupBottom + 3, "Modern Raid keeps the fifth member slot inside the group card")
			local groupTop = firstGroup:GetTop()
			local firstSlotTop = firstSlot:GetTop()
			V:Assert(
				groupTop and firstSlotTop and math.abs((groupTop - firstSlotTop) - 20) < 0.5,
				"Modern Raid starts members 20 px below the group top"
			)
			local previousSection = self.selectedSection or "friends"
			self:ApplyModernSectionTopChrome("raid")
			local _, themed = self:GetModernThemeColors()
			V:AssertEqual(self.root.TopFade:IsShown(), not themed, "Modern Raid uses the native top fade only with Blizzard's theme")
			V:Assert(not self.root.TopDivider:IsShown(), "Modern Raid hides the contact-list divider")
			self:ApplyModernSectionTopChrome(previousSection)
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_CustomTabIconColors", {
		condition = function()
			return self:IsModernActive() and SECTION_BY_ID.guild.tab and SECTION_BY_ID.who.tab
		end,
		action = function(V)
			for _, sectionID in ipairs({ "guild", "who" }) do
				local definition = SECTION_BY_ID[sectionID]
				local icon = definition.tab.Icon or definition.tab.icon
				ApplySectionIcon(icon, definition, true)
				local activeR, activeG, activeB = icon:GetVertexColor()
				V:Assert(not icon:IsDesaturated(), sectionID .. " icon preserves its source luminance")
				V:Assert(math.abs(activeR - CUSTOM_TAB_ICON_ACTIVE_COLOR[1]) < 0.01
					and math.abs(activeG - CUSTOM_TAB_ICON_ACTIVE_COLOR[2]) < 0.01
					and math.abs(activeB - CUSTOM_TAB_ICON_ACTIVE_COLOR[3]) < 0.01, sectionID .. " selected icon calibrates its source palette to Blizzard gold")
				ApplySectionIcon(icon, definition, false)
				local inactiveR, inactiveG, inactiveB = icon:GetVertexColor()
				V:Assert(math.abs(inactiveR - CUSTOM_TAB_ICON_INACTIVE_COLOR[1]) < 0.01
					and math.abs(inactiveG - CUSTOM_TAB_ICON_INACTIVE_COLOR[2]) < 0.01
					and math.abs(inactiveB - CUSTOM_TAB_ICON_INACTIVE_COLOR[3]) < 0.01, sectionID .. " inactive icon uses Blizzard's muted gold")
			end
			self:RefreshNavigation()
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ModernLegacyDropdownGuard", {
		condition = function()
			return self:IsModernActive() and BetterFriendsFrame and BetterFriendsFrame.FriendsTabHeader
		end,
		action = function(V)
			local header = BetterFriendsFrame.FriendsTabHeader
			self:HideModernLegacyHeaderDropdowns(header)
			for _, field in ipairs(LEGACY_HEADER_DROPDOWN_FIELDS) do
				local dropdown = header[field]
				if dropdown then
					dropdown:Show()
					V:Assert(not dropdown:IsShown(), "Modern guard keeps legacy " .. field .. " hidden")
				end
			end
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ContactChrome", {
		action = function(V)
			local friends = self:GetContactChrome("friends")
			local recent = self:GetContactChrome("recent_allies")
			local requests = self:GetContactChrome("friend_requests")
			local quickJoin = self:GetContactChrome("quick_join")
			V:Assert(friends.filterBar and friends.friendsFilter and friends.sort, "Friends keeps search, quick filters, and sorting")
			V:Assert(recent.filterBar and recent.recentFilter and not recent.sort, "Recent Allies gets its 12.1 search filters")
			V:AssertEqual(requests.action, "add_friend", "Friend Requests keeps the Add Friend action")
			V:AssertEqual(quickJoin.action, "quick_join", "Quick Join owns the shared action button")
			V:AssertEqual(self:GetContactChrome("guild").action, "guild_actions", "Guild uses the shared Modern action bar")
			V:AssertEqual(self:GetContactChrome("who").action, "who_actions", "Who uses the shared Modern action bar")
			V:Assert(self:GetContactChrome("raid").action == nil, "Raid does not inherit orphaned contact chrome")
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ModernDirectoryChrome", {
		condition = function()
			return self:IsModernActive()
				and BetterFriendsFrame
				and BetterFriendsFrame.GuildFrame
		end,
		action = function(V)
			local previousSection = self.selectedSection or "friends"
			self:ApplyModernContentLayout("guild", true)
			local guild = BetterFriendsFrame.GuildFrame
			V:Assert(guild.SearchBox:IsShown(), "Guild exposes search in the shared 12.1 header row")
			V:AssertEqual(guild.SearchBox.searchIcon:GetWidth(), 10, "Guild keeps Blizzard's 10 px search glyph")
			V:AssertEqual(guild.SearchBox.searchIcon:GetHeight(), 10, "Guild search glyph keeps its aspect ratio")
			V:Assert(
				not guild.SearchBox.Backdrop or not guild.SearchBox.Backdrop:IsShown(),
				"Guild removes its legacy character-select search overlay"
			)
			V:Assert(guild.FilterDropdown:IsShown() and guild.SortDropdown:IsShown(), "Guild exposes Modern filter and sort controls")
			V:AssertEqual(guild.SearchBox:GetHeight(), guild.FilterDropdown:GetHeight(), "Guild search and filter share one height")
			V:AssertEqual(guild.SearchBox:GetHeight(), guild.SortDropdown:GetHeight(), "Guild search and sort share one height")
			V:Assert(not guild.ActionsButton:IsShown(), "Guild replaces the embedded Legacy action button")
			V:Assert(not guild.ListInset.Bg or not guild.ListInset.Bg:IsShown(), "Guild removes the Legacy list inset background")

			BFL:ShowBetterFriendsWindow()
			self:SelectSection("who")
			local who = BetterFriendsFrame.WhoFrame
			V:Assert(who.EditBox:IsShown() and who.WhoButton:IsShown(), "Who moves search and refresh into the shared header row")
			V:AssertEqual(who.EditBox:GetHeight(), who.WhoButton:GetHeight(), "Who search and Refresh share one height")
			V:AssertEqual(who.EditBox.searchIcon:GetWidth(), 10, "Who keeps Blizzard's 10 px search glyph")
			V:AssertEqual(who.EditBox.searchIcon:GetHeight(), 10, "Who search glyph keeps its aspect ratio")
			V:Assert(
				not who.EditBox.Backdrop or not who.EditBox.Backdrop:IsShown(),
				"Who removes its legacy character-select search overlay"
			)
			V:AssertEqual(who.NameHeader:GetHeight(), 28, "Who preserves Blizzard's native column-header height")
			V:AssertEqual(who.ColumnDropdown:GetHeight(), who.NameHeader:GetHeight(), "Who dropdown matches the native column buttons")
			for _, headerButton in ipairs({ who.NameHeader, who.ColumnDropdown, who.LevelHeader, who.ClassHeader }) do
				V:Assert(
					headerButton.BFL_ModernHeaderBackground
						and headerButton.BFL_ModernHeaderBackground:IsShown()
						and (not headerButton.Left or not headerButton.Left:IsShown())
						and (not headerButton.Middle or not headerButton.Middle:IsShown())
						and (not headerButton.Right or not headerButton.Right:IsShown()),
					"Who column buttons retain the original Modern header surface"
				)
			end
			if BFL.UsesDarkSkinTheme and BFL:UsesDarkSkinTheme() then
				for _, headerButton in ipairs({ who.NameHeader, who.ColumnDropdown, who.LevelHeader, who.ClassHeader }) do
					local background = headerButton.BFL_ModernHeaderBackground
					local backgroundR, backgroundG, backgroundB = background:GetVertexColor()
					V:Assert(
						headerButton.BFL_ModernHeaderTone
							and background:IsShown()
							and background:IsDesaturated()
							and backgroundR < 1
							and backgroundG < 1
							and backgroundB < 1
							and (not headerButton.BFL_DarkBackdrop or not headerButton.BFL_DarkBackdrop:IsShown()),
						"Who themed column headers darken the original Modern surface"
					)
				end
				local listBackdrop = who.ListInset and who.ListInset.BFL_DarkBackdrop
				V:Assert(
					not listBackdrop or not listBackdrop:IsShown(),
					"Who results stay borderless in the Modern themed layout"
				)
				local WhoFrame = BFL:GetModule("WhoFrame")
				local toggleIcon = WhoFrame and WhoFrame.builderToggle and WhoFrame.builderToggle.icon
				if toggleIcon then
					local palette = self:GetModernThemeColors()
					local toggleR, toggleG, toggleB = toggleIcon:GetVertexColor()
					V:Assert(
						math.abs(toggleR - palette.accent[1]) < 0.001
							and math.abs(toggleG - palette.accent[2]) < 0.001
							and math.abs(toggleB - palette.accent[3]) < 0.001,
						"Who Search Builder BFL icon uses the accent color"
					)
				end
			end
			V:Assert(not who.ListInset.Bg or not who.ListInset.Bg:IsShown(), "Who removes the Legacy list inset background")
			V:AssertEqual(who.AddFriendButton:GetHeight(), 30, "Who uses the shared action-row button height")
			local WhoFrame = BFL:GetModule("WhoFrame")
			local flyout = WhoFrame and WhoFrame.builderFlyout
			if flyout and who.ListInset then
				local leftMargin = flyout:GetLeft() - who.ListInset:GetLeft()
				local rightMargin = who.ListInset:GetRight() - flyout:GetRight()
				V:Assert(
					math.abs(leftMargin - rightMargin) < 0.5,
					"Who Search Builder is centered across the full list width"
				)
				V:Assert(
					not flyout.BFL_ModernLeftLine:IsShown() and not flyout.BFL_ModernRightLine:IsShown(),
					"Embedded Who Search Builder does not draw a popup border"
				)
				if BFL.UsesDarkSkinTheme and BFL:UsesDarkSkinTheme() then
					local palette = self:GetModernThemeColors()
					local headerR, headerG, headerB = flyout.BFL_ModernHeader:GetColorTexture()
					V:Assert(
						math.abs(headerR - palette.control[1]) < 0.001
							and math.abs(headerG - palette.control[2]) < 0.001
							and math.abs(headerB - palette.control[3]) < 0.001,
						"Who Search Builder header follows the Dark/Custom control color"
					)
					for _, button in ipairs({ WhoFrame.builder.searchBtn, WhoFrame.builder.resetBtn }) do
						V:Assert(
							button.BFL_DarkBackdrop
								and button.BFL_DarkBackdrop:IsShown()
								and (not button.Center or button.Center:GetAlpha() == 0),
							"Who Search Builder action buttons use complete themed chrome"
						)
					end
					for _, input in ipairs({
						WhoFrame.builder.nameInput,
						WhoFrame.builder.guildInput,
						WhoFrame.builder.zoneInput,
						WhoFrame.builder.levelMin,
						WhoFrame.builder.levelMax,
					}) do
						V:Assert(input.BFL_DarkBackdrop and input.BFL_DarkBackdrop:IsShown(), "Who Search Builder fields use themed chrome")
					end
				end
				V:Assert(
					WhoFrame.builder.nameInput.searchIcon ~= nil
						and WhoFrame.builder.nameInput.Instructions:GetText()
							== (GetL().WHO_BUILDER_NAME_PLACEHOLDER or "Search for character name"),
					"Who Search Builder uses localized search fields"
				)
				local inputLeft = WhoFrame.builder.nameInput:GetLeft()
				local inputRight = WhoFrame.builder.nameInput:GetRight()
				local dropdownLeft = WhoFrame.builder.classDropdown:GetLeft()
				local dropdownRight = WhoFrame.builder.classDropdown:GetRight()
				V:Assert(
					inputLeft
						and dropdownLeft
						and math.abs((inputLeft - dropdownLeft) - 8) < 0.5
						and inputRight
						and dropdownRight
						and math.abs(inputRight - dropdownRight) < 0.5,
					"Who dropdown chrome compensates for SearchBoxTemplate's 8 px visual inset"
				)
			end
			self:ApplyModernContentLayout(previousSection, true)
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_RecentAlliesSearchContract", {
		condition = function()
			local RecentAllies = BFL:GetModule("RecentAllies")
			return RecentAllies and RecentAllies.BuildSearchInfo ~= nil
		end,
		action = function(V)
			local RecentAllies = BFL:GetModule("RecentAllies")
			local originalFilters = RecentAllies.selectedFilters
			local originalSearch = RecentAllies.searchText
			local ok, err = pcall(function()
				RecentAllies.selectedFilters = { online = true, roleplaying = true }
				RecentAllies.searchText = "ally"
				local info = RecentAllies:BuildSearchInfo()
				V:AssertEqual(info.searchText, "ally", "Recent Allies forwards the search text")
				V:Assert(info.isOnline and not info.isAFK and not info.isDND and not info.isOffline, "Recent Allies supplies every required status field")
				local schema = RecentAllies:GetSearchSchema()
				local rolePlaying = schema and schema.enum and schema.enum.RolePlaying
				local categoryValues = schema and info[schema.field] or {}
				V:AssertEqual(#categoryValues, rolePlaying ~= nil and 1 or 0, "Missing game-type enum values are not forwarded")
				if rolePlaying == nil then
					for _, option in ipairs(RecentAllies:GetAvailableInterestOptions()) do
						V:Assert(option.id ~= "roleplaying", "Missing PTR enum values are not offered in the menu")
					end
				end
			end)
			RecentAllies.selectedFilters = originalFilters
			RecentAllies.searchText = originalSearch
			if not ok then
				error(err)
			end
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_CapabilityGates", {
		action = function(V)
			local originalStyle = self.appliedStyle
			self.appliedStyle = STYLE_LEGACY
			local sections = self:BuildAvailableSectionIDs({
				friends = true,
				friend_requests = true,
				raid = true,
				who = true,
			})
			self.appliedStyle = originalStyle
			V:AssertEqual(table.concat(sections, ","), "friends,friend_requests,raid,who", "Unavailable systems must be omitted without changing order")
			V:AssertEqual(
				self:GetCapabilities().raid,
				BFL.IsMainline == true
					and not BFL:IsGameRuleActive("IngameFriendsListDisabled")
					and not self:AreRaidGroupsDisabled(),
				"Raid availability follows Mainline friends and raid game rules"
			)
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_StoryRaidTabRestriction", {
		action = function(V)
			local originalIsStoryRaidActive = self.IsStoryRaidActive
			local originalOverride = self.storyRaidTabOverrideEnabled
			local raidTab = SECTION_BY_ID.raid and SECTION_BY_ID.raid.tab
			local ok, err = pcall(function()
				self.IsStoryRaidActive = function()
					return true
				end
				self.storyRaidTabOverrideEnabled = nil
				V:Assert(self:IsStoryRaidTabRestricted(), "Story raids restrict the Raid tab by default")
				self.storyRaidTabOverrideEnabled = true
				V:Assert(not self:IsStoryRaidTabRestricted(), "The internal session override bypasses the Story raid restriction")
				self.IsStoryRaidActive = function()
					return false
				end
				self.storyRaidTabOverrideEnabled = nil
				V:Assert(not self:IsStoryRaidTabRestricted(), "Normal instances leave the Raid tab available")
				if raidTab and raidTab.GetMotionScriptsWhileDisabled then
					V:Assert(raidTab:GetMotionScriptsWhileDisabled(), "Disabled Modern tabs keep hover scripts for the restriction tooltip")
				end
			end)
			self.IsStoryRaidActive = originalIsStoryRaidActive
			self.storyRaidTabOverrideEnabled = originalOverride
			if not ok then
				error(err)
			end
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_SocialTabMapping", {
		condition = function()
			return _G.SocialUITabType ~= nil
		end,
		action = function(V)
			V:AssertEqual(self:GetSectionForSocialTab(SocialUITabType.Friends), "friends", "Social Friends maps to BFL Friends")
			V:AssertEqual(self:GetSectionForSocialTab(SocialUITabType.FriendRequests), "friend_requests", "Social requests map to BFL requests")
			V:AssertEqual(self:GetSectionForSocialTab(SocialUITabType.RaidList), "raid", "Social Raid maps to BFL Raid")
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_BlizzardSocialTabFallback", {
		condition = function()
			return _G.SocialUITabType ~= nil
		end,
		action = function(V)
			V:AssertEqual(self:GetBlizzardSocialTab("quick_join"), SocialUITabType.QuickJoin, "Mapped sections retain their Blizzard tab")
			V:AssertEqual(self:GetBlizzardSocialTab("guild"), SocialUITabType.Friends, "Guild falls back to Blizzard Friends")
			V:AssertEqual(self:GetBlizzardSocialTab("who"), SocialUITabType.Friends, "Who falls back to Blizzard Friends")
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_BlizzardSocialUIBypass", {
		action = function(V)
			local originalControl = self.originalSocialUIControl
			local toggleCalls = 0
			local deferredTab
			local selectedTab
			self.originalSocialUIControl = {
				Toggle = function()
					toggleCalls = toggleCalls + 1
				end,
				OpenToTab = function()
					error("The redirected OpenToTab path must not be used")
				end,
			}
			local hiddenFrame = {
				IsShown = function()
					return false
				end,
				SetDeferredOpenTab = function(_, tabType)
					deferredTab = tabType
				end,
			}
			local visibleFrame = {
				IsShown = function()
					return true
				end,
				SelectTab = function(_, tabType)
					selectedTab = tabType
				end,
			}
			local ok, err = pcall(function()
				V:Assert(self:OpenLoadedBlizzardSocialUI(hiddenFrame, 101), "Hidden Blizzard SocialUI opens")
				V:AssertEqual(deferredTab, 101, "Hidden Blizzard SocialUI receives the deferred tab")
				V:AssertEqual(toggleCalls, 1, "Hidden Blizzard SocialUI uses Blizzard's original Toggle")
				V:Assert(self:OpenLoadedBlizzardSocialUI(visibleFrame, 202), "Visible Blizzard SocialUI updates in place")
				V:AssertEqual(selectedTab, 202, "Visible Blizzard SocialUI selects the requested tab")
				V:AssertEqual(toggleCalls, 1, "Visible Blizzard SocialUI is not toggled closed")
			end)
			self.originalSocialUIControl = originalControl
			if not ok then
				error(err)
			end
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_CountersAndGlow", {
		action = function(V)
			V:AssertEqual(self:GetSectionCount("friend_requests", 4, 7), 4, "Requests use the invite counter")
			V:AssertEqual(self:GetSectionCount("quick_join", 4, 7), 7, "Quick Join uses the group counter")
			V:AssertEqual(self:GetSectionCount("friends", 4, 7), 0, "Uncounted sections stay empty")
			V:Assert(self:ShouldStartRequestGlow(true, "friends"), "A new request glows outside the requests section")
			V:Assert(not self:ShouldStartRequestGlow(true, "friend_requests"), "The selected requests section does not glow")
			V:Assert(not self:ShouldStartRequestGlow(false, "friends"), "Refreshes without a new request do not start a glow")
			V:Assert(FRIENDS_RESTRICTED_SECTIONS.quick_join, "Quick Join follows the native friends restriction")
			V:Assert(FRIENDS_RESTRICTED_SECTIONS.friend_requests, "Friend Requests follow the native friends restriction")
			for _, sectionID in ipairs({ "quick_join", "friend_requests" }) do
				local tab = SECTION_BY_ID[sectionID] and SECTION_BY_ID[sectionID].tab
				if tab and tab.Count then
					local drawLayer = tab.Count:GetDrawLayer()
					V:AssertEqual(drawLayer, "ARTWORK", sectionID .. " badge matches Blizzard's draw layer")
					V:AssertEqual(tab.Count:GetWidth(), 32, sectionID .. " badge matches Blizzard's width")
					V:AssertEqual(tab.Count:GetHeight(), 18, sectionID .. " badge matches Blizzard's height")
				end
			end
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_LegacyHeaderActionsLiveSwitch", {
		condition = function()
			return BetterFriendsFrame ~= nil
				and self:IsSocialUIAvailable()
				and not (InCombatLockdown and InCombatLockdown())
		end,
		setup = function()
			local db = GetDB()
			self.testHeaderActionsOriginalStyle = self:GetRequestedStyle()
			self.testHeaderActionsOriginalSection = self:GetSelectedSection()
			self.testHeaderActionsOriginalSimpleMode = db and db.simpleMode
			self.testHeaderActionsOriginalStreamerVisibility = db and db.showStreamerModeButton
		end,
		action = function(V)
			local db = GetDB()
			V:Assert(db ~= nil, "Legacy header action test requires the database")
			if not db then
				return
			end

			db.showStreamerModeButton = true
			for _, simpleMode in ipairs({ false, true }) do
				local modeLabel = simpleMode and "Simple Mode" or "standard mode"
				db.simpleMode = simpleMode
				V:Assert(self:SetStyle(STYLE_MODERN), "Modern setup should succeed in " .. modeLabel)
				self:SelectSection("raid")
				V:Assert(self:SetStyle(STYLE_LEGACY), "Legacy live switch should succeed in " .. modeLabel)

				local streamerButton = BetterFriendsFrame.StreamerModeButton
				local helpButton = BetterFriendsFrame.HelpButton
				V:Assert(streamerButton and streamerButton:IsShown(), "Legacy Streamer Mode is shown in " .. modeLabel)
				V:AssertEqual(streamerButton and streamerButton:GetParent(), BetterFriendsFrame, "Legacy Streamer Mode returns to the main frame in " .. modeLabel)
				V:AssertEqual(streamerButton and streamerButton:GetWidth(), 24, "Legacy Streamer Mode restores its XML width in " .. modeLabel)
				V:AssertEqual(streamerButton and streamerButton:GetHeight(), 24, "Legacy Streamer Mode restores its XML height in " .. modeLabel)
				V:AssertEqual(streamerButton and streamerButton:GetFrameStrata(), "HIGH", "Legacy Streamer Mode restores its XML strata in " .. modeLabel)
				V:Assert(helpButton and helpButton:IsShown(), "Legacy Raid Roster Help is shown in " .. modeLabel)
				V:AssertEqual(helpButton and helpButton:GetParent(), BetterFriendsFrame, "Legacy Raid Roster Help returns to the main frame in " .. modeLabel)
				V:AssertEqual(helpButton and helpButton:GetWidth(), 24, "Legacy Raid Roster Help restores its XML width in " .. modeLabel)
				V:AssertEqual(helpButton and helpButton:GetHeight(), 24, "Legacy Raid Roster Help restores its XML height in " .. modeLabel)
				V:AssertEqual(helpButton and helpButton:GetFrameStrata(), "HIGH", "Legacy Raid Roster Help restores its XML strata in " .. modeLabel)
				local helpPoint, helpRelativeTo, helpRelativePoint = helpButton and helpButton:GetPoint(1)
				V:Assert(
					helpPoint == "TOPRIGHT"
						and helpRelativeTo == streamerButton
						and helpRelativePoint == "TOPLEFT",
					"Legacy Raid Roster Help returns beside Streamer Mode in " .. modeLabel
				)

				if BetterFriendsFrame:IsShown() then
					V:Assert(streamerButton:IsVisible(), "Legacy Streamer Mode is effectively visible in " .. modeLabel)
					V:Assert(helpButton:IsVisible(), "Legacy Raid Roster Help is effectively visible in " .. modeLabel)
				end
			end
		end,
		teardown = function()
			local db = GetDB()
			if db then
				db.simpleMode = self.testHeaderActionsOriginalSimpleMode
				db.showStreamerModeButton = self.testHeaderActionsOriginalStreamerVisibility
			end
			self:SetStyle(self.testHeaderActionsOriginalStyle or self:GetDefaultRequestedStyle())
			self:SelectSection(self.testHeaderActionsOriginalSection or "friends")
			local StreamerMode = BFL:GetModule("StreamerMode")
			if StreamerMode and StreamerMode.UpdateState then
				StreamerMode:UpdateState()
			end
			self.testHeaderActionsOriginalStyle = nil
			self.testHeaderActionsOriginalSection = nil
			self.testHeaderActionsOriginalSimpleMode = nil
			self.testHeaderActionsOriginalStreamerVisibility = nil
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_LiveStyleSwitch", {
		condition = function()
			return BetterFriendsFrame ~= nil
				and self:IsSocialUIAvailable()
				and not (InCombatLockdown and InCombatLockdown())
		end,
		setup = function()
			self.testOriginalStyle = self:GetRequestedStyle()
			self.testOriginalSection = self:GetSelectedSection()
			self.testOriginalPositions = {}
			local control = BetterFriendsFrame.RaidFrame and BetterFriendsFrame.RaidFrame.ControlPanel
			self.testReadyCheckWasShown = control
				and control.ReadyCheckButton
				and control.ReadyCheckButton:IsShown()
			local db = GetDB()
			for _, key in ipairs({ LEGACY_LAYOUT_KEY, MODERN_LAYOUT_KEY, "Shared" }) do
				local position = db and db.mainFramePosition and db.mainFramePosition[key]
				self.testOriginalPositions[key] = position and {
					point = position.point,
					relativePoint = position.relativePoint,
					x = position.x,
					y = position.y,
				} or false
			end
		end,
		action = function(V)
			V:Assert(self:SetStyle(STYLE_MODERN), "Modern setup for the live style switch should succeed")
			V:AssertEqual(self:GetAppliedStyle(), STYLE_MODERN, "Live style switch test starts from Modern")
			self:SelectSection("raid")

			V:Assert(self:SetStyle(STYLE_LEGACY), "Legacy style switch should succeed")
			V:AssertEqual(self:GetAppliedStyle(), STYLE_LEGACY, "Legacy applies without reload")

			for index = 1, 4 do
				local tab = BetterFriendsFrame["BottomTab" .. index]
				V:Assert(tab and tab:IsShown(), "Legacy bottom tab " .. index .. " is restored after a live switch")
			end
			local header = BetterFriendsFrame.FriendsTabHeader
			local mainInset = BetterFriendsFrame.Inset
			if header and header.Tab1 and mainInset then
				local insetTopPoint, insetTopRelativeTo, insetTopRelativePoint, insetTopX, insetTopY = mainInset:GetPoint(1)
				local insetBottomPoint, insetBottomRelativeTo, insetBottomRelativePoint, insetBottomX, insetBottomY =
					mainInset:GetPoint(2)
				V:Assert(
					insetTopPoint == "TOPLEFT"
						and insetTopRelativeTo == header.Tab1
						and insetTopRelativePoint == "BOTTOMLEFT"
						and insetTopX == -4
						and insetTopY == 1
						and insetBottomPoint == "BOTTOMRIGHT"
						and insetBottomRelativeTo == BetterFriendsFrame
						and insetBottomRelativePoint == "BOTTOMRIGHT"
						and insetBottomX == -6
						and insetBottomY == 26,
					"Legacy restores the v2.7.0 shared inset below the top tabs"
				)
			end
			local legacyHeight = BetterFriendsFrame:GetHeight()
			V:Assert(
				legacyHeight and math.abs(legacyHeight - math.floor(legacyHeight + 0.5)) < 0.001,
				"Legacy frame height is normalized to a whole pixel"
			)

			local header = BetterFriendsFrame.FriendsTabHeader
			if header and header.Tab4 and header.Tab4:IsShown() then
				local previousVisible = header.Tab3 and header.Tab3:IsShown() and header.Tab3
					or (header.Tab2 and header.Tab2:IsShown() and header.Tab2)
					or header.Tab1
				local point, relativeTo, relativePoint, xOffset = header.Tab4:GetPoint(1)
				V:AssertEqual(relativeTo, previousVisible, "Guild top tab skips unavailable RAF without leaving a gap")
				V:Assert(
					point == "TOPLEFT" and relativePoint == "TOPRIGHT",
					"Guild top tab follows Blizzard's top-edge anchor chain"
				)
				V:AssertEqual(xOffset, 3, "Guild top tab uses Blizzard's standard horizontal spacing")
				V:Assert(header.Tab4:GetWidth() <= 160, "Guild top tab keeps its compact Legacy width")
			end

			self:SelectSection("friends")
			V:Assert(
				not BetterFriendsFrame.RecruitmentButton:IsShown(),
				"Legacy Recruitment stays hidden outside the RAF top tab"
			)
			if BetterFriendsFrame_ShowBottomTab then
				BetterFriendsFrame_ShowBottomTab(2)
				BetterFriendsFrame_ShowBottomTab(1)
				if self:GetCapabilities().guild then
					V:Assert(header and header.Tab4 and header.Tab4:IsShown(), "Guild top tab survives bottom-tab round trips")
				end
				V:Assert(
					not BetterFriendsFrame.RecruitmentButton:IsShown(),
					"Bottom-tab round trips do not leak the Recruitment button"
				)
			end

			local who = BetterFriendsFrame.WhoFrame
			if who then
				V:Assert(not self.root:IsShown(), "Legacy keeps the Modern root hidden")
				V:Assert(who.WhoButton ~= who.BFL_ModernWhoButton, "Legacy Who refresh restores the UIPanel button")
				V:Assert(who.AddFriendButton ~= who.BFL_ModernAddFriendButton, "Legacy Who Add Friend restores the UIPanel button")
				V:Assert(who.GroupInviteButton ~= who.BFL_ModernGroupInviteButton, "Legacy Who Group Invite restores the UIPanel button")
				V:AssertEqual(who.WhoButton:GetHeight(), 21, "Legacy Who refresh keeps the v2.7.0 height")
				V:AssertEqual(who.AddFriendButton:GetHeight(), 21, "Legacy Who Add Friend keeps the v2.7.0 height")
				V:AssertEqual(who.GroupInviteButton:GetHeight(), 21, "Legacy Who Group Invite keeps the v2.7.0 height")
				V:Assert(who.WhoButton:IsMouseEnabled(), "Legacy Who refresh accepts mouse input after a style switch")
				V:Assert(
					not who.BFL_ModernWhoButton or not who.BFL_ModernWhoButton:IsShown(),
					"Legacy hides the Modern Who refresh proxy"
				)
				if BetterFriendsFrame.NineSlice then
					local borderLevel = BetterFriendsFrame.NineSlice:GetFrameLevel()
					V:Assert(who.WhoButton:GetFrameLevel() > borderLevel, "Legacy Who refresh stays above the main frame border")
					V:Assert(who.AddFriendButton:GetFrameLevel() > borderLevel, "Legacy Who Add Friend stays above the main frame border")
					V:Assert(who.GroupInviteButton:GetFrameLevel() > borderLevel, "Legacy Who Group Invite stays above the main frame border")
				end
				V:Assert(who.WhoButton:GetScript("OnClick") ~= nil, "Legacy Who refresh retains its click handler")
				local insetPoint, insetRelativeTo, insetRelativePoint, insetX, insetY = who.ListInset:GetPoint(1)
				local listBottomPoint, listBottomRelativeTo, listBottomRelativePoint, listBottomX, listBottomY =
					who.ListInset:GetPoint(2)
				V:Assert(
					insetPoint == "TOPLEFT"
						and insetRelativeTo == BetterFriendsFrame.Inset
						and insetRelativePoint == "TOPLEFT"
						and insetX == 0
						and insetY == 40
						and listBottomPoint == "BOTTOMRIGHT"
						and listBottomRelativeTo == BetterFriendsFrame.Inset
						and listBottomRelativePoint == "BOTTOMRIGHT"
						and listBottomX == 0
						and listBottomY == 0,
					"Legacy Who restores the v2.7.0 list inset anchor"
				)
				if who.EditBox then
					local searchPoint, searchRelativeTo, searchRelativePoint, searchX, searchY = who.EditBox:GetPoint(1)
					local searchRightPoint, searchRightRelativeTo, searchRightRelativePoint, searchRightX, searchRightY =
						who.EditBox:GetPoint(2)
					V:Assert(
						searchPoint == "BOTTOMLEFT"
							and searchRelativeTo == who.ListInset
							and searchRelativePoint == "BOTTOMLEFT"
							and searchX == 35
							and searchY == 15
							and searchRightPoint == "BOTTOMRIGHT"
							and searchRightRelativeTo == who.ListInset
							and searchRightRelativePoint == "BOTTOMRIGHT"
							and searchRightX == -20
							and searchRightY == 15
							and who.EditBox:GetHeight() == 20,
						"Legacy Who restores the live 2.7.0 search extent"
					)
					for _, key in ipairs({ "Left", "Middle", "Right" }) do
						V:Assert(not who.EditBox[key] or not who.EditBox[key]:IsShown(), "Legacy Who hides Modern SearchBox chrome")
					end
					V:Assert(not who.EditBox.Backdrop or who.EditBox.Backdrop:IsShown(), "Legacy Who restores the v2.7.0 search backdrop")
					if who.EditBox.Instructions then
						V:AssertEqual(who.EditBox.Instructions:GetMaxLines(), 2, "Legacy Who restores the two-line search instructions")
						V:AssertEqual(
							who.EditBox.Instructions:GetText(),
							who.EditBox.instructionText
								or (BFL.L and BFL.L.WHO_LIST_SEARCH_INSTRUCTIONS)
								or SEARCH
								or "",
							"Legacy Who restores its original search placeholder"
						)
					end
				end
				if who.ScrollBox and who.ListInset and who.ListInset.Totals then
					local scrollTopPoint, scrollTopRelativeTo, scrollTopRelativePoint, scrollTopX, scrollTopY =
						who.ScrollBox:GetPoint(1)
					local scrollBottomPoint, scrollBottomRelativeTo, scrollBottomRelativePoint, scrollBottomX, scrollBottomY =
						who.ScrollBox:GetPoint(2)
					V:Assert(
						scrollTopPoint == "TOPLEFT"
							and scrollTopRelativeTo == who.ListInset
							and scrollTopRelativePoint == "TOPLEFT"
							and scrollTopX == 4
							and scrollTopY == -4
							and scrollBottomPoint == "BOTTOMRIGHT"
							and scrollBottomRelativeTo == who.ListInset.Totals
							and scrollBottomRelativePoint == "TOPRIGHT"
							and scrollBottomX == -4
							and scrollBottomY == 2,
						"Legacy Who list consumes the v2.7.0 vertical extent"
					)
				end
			end

			local raid = BetterFriendsFrame.RaidFrame
			local control = raid and raid.ControlPanel
			if raid and control then
				V:Assert(control.RaidInfoButton ~= control.BFL_ModernRaidInfoButton, "Legacy Raid Info restores the UIPanel button")
				V:Assert(control.ReadyCheckButton ~= control.BFL_ModernReadyCheckButton, "Legacy Ready Check restores the SquareIcon button")
				V:Assert(raid.RaidToolsButton ~= raid.BFL_ModernRaidToolsButton, "Legacy Raid Tools restores the UIPanel button")
				V:Assert(raid.ConvertToRaidButton ~= raid.BFL_ModernConvertToRaidButton, "Legacy Raid conversion restores the UIPanel button")
				V:AssertEqual(control.RaidInfoButton:GetHeight(), 22, "Legacy Raid Info keeps the v2.7.0 height")
				V:AssertEqual(control.ReadyCheckButton:GetHeight(), 22, "Legacy Ready Check keeps the v2.7.0 height")
				V:AssertEqual(raid.RaidToolsButton:GetHeight(), 21, "Legacy Raid Tools keeps the v2.7.0 height")
				V:AssertEqual(raid.ConvertToRaidButton:GetHeight(), 21, "Legacy Raid conversion keeps the v2.7.0 height")
				local streamerButton = BetterFriendsFrame.StreamerModeButton
				if streamerButton and BetterFriendlistDB and BetterFriendlistDB.showStreamerModeButton then
					V:Assert(streamerButton:IsShown(), "Legacy Streamer Mode is visible immediately after a live style switch")
					V:AssertEqual(streamerButton:GetParent(), BetterFriendsFrame, "Legacy Streamer Mode returns to the main frame header")
					V:AssertEqual(streamerButton:GetWidth(), 24, "Legacy Streamer Mode restores its header size")
				end
				local helpButton = BetterFriendsFrame.HelpButton
				V:Assert(helpButton and helpButton:IsShown(), "Legacy Raid Roster Help is visible immediately after a live style switch")
				V:AssertEqual(helpButton and helpButton:GetParent(), BetterFriendsFrame, "Legacy Raid Roster Help returns to the title bar")
				if control.ReadyCheckButton and control.EveryoneAssistLabel then
					control.ReadyCheckButton:Show()
					local RaidFrame = BFL:GetModule("RaidFrame")
					if RaidFrame and RaidFrame.UpdateControlPanelLayout then
						RaidFrame:UpdateControlPanelLayout()
					end
					V:Assert(control.EveryoneAssistLabel:IsShown(), "Retail Legacy keeps Assist All visible beside Ready Check")
					local assistPoint, assistRelativeTo, assistRelativePoint = control.EveryoneAssistCheckbox:GetPoint(1)
					local assistLeft = control.EveryoneAssistCheckbox:GetLeft()
					local insetLeft = raid.GroupsInset and raid.GroupsInset:GetLeft()
					V:Assert(
						assistPoint == "TOPLEFT"
							and assistRelativeTo == control
							and assistRelativePoint == "TOPLEFT"
							and assistLeft
							and insetLeft
							and assistLeft >= insetLeft - 0.5
							and (not BetterFriendsFrame.PortraitButton:IsShown()
								or assistLeft >= BetterFriendsFrame.PortraitButton:GetRight() + 3.5),
						"Retail Legacy keeps Assist All clear of the visible portrait"
					)
					local raidInfoRight = control.RaidInfoButton:GetRight()
					local insetRight = raid.GroupsInset and raid.GroupsInset:GetRight()
					V:Assert(
						raidInfoRight and insetRight and math.abs(raidInfoRight - insetRight) < 0.5,
						"Retail Legacy aligns Raid Info to the right inset edge"
					)
					local readyPoint, readyRelativeTo, readyRelativePoint, readyX = control.ReadyCheckButton:GetPoint(1)
					V:Assert(
						readyPoint == "RIGHT"
							and readyRelativeTo == control.RaidInfoButton
							and readyRelativePoint == "LEFT"
							and readyX == -5,
						"Retail Legacy keeps Ready Check in its dedicated slot before Raid Info"
					)
					if control.MemberCount and control.RoleSummary then
						local countPoint, countRelativeTo, countRelativePoint, countX = control.MemberCount:GetPoint(1)
						V:Assert(
							countPoint == "LEFT"
								and countRelativeTo == control.RoleSummary.DamagerIcon
								and countRelativePoint == "RIGHT"
								and countX == 2,
							"Retail Legacy packs the member count after the final visible role icon"
						)
						local assistRight = control.EveryoneAssistLabel:GetRight()
						local roleLeft = control.RoleSummary:GetLeft()
						V:Assert(
							assistRight and roleLeft and (roleLeft - assistRight) >= 5,
							"Retail Legacy leaves a visible gap between Assist All and the role counters"
						)
						local memberRight = control.MemberCount:GetRight()
						local readyLeft = control.ReadyCheckButton:GetLeft()
						V:Assert(
							memberRight and readyLeft and (readyLeft - memberRight) >= 4,
							"Retail Legacy role and member counters do not clip into Ready Check"
						)
					end
					control.ReadyCheckButton:SetShown(self.testReadyCheckWasShown == true)
				end
			end

			local guild = BetterFriendsFrame.GuildFrame
			if guild and guild.ScrollBox and guild.ScrollBar then
				V:AssertEqual(guild.ScrollBar:GetWidth(), 22, "Legacy Guild restores the v2.7.0 scrollbar width")
				local point, relativeTo, relativePoint, xOffset = guild.ScrollBar:GetPoint(1)
				V:Assert(
					point == "TOPLEFT" and relativeTo == guild.ScrollBox and relativePoint == "TOPRIGHT" and xOffset == 0,
					"Legacy Guild scrollbar restores the v2.7.0 rail anchor"
				)
			end

			local WhoFrame = BFL:GetModule("WhoFrame")
			if WhoFrame and WhoFrame.builderFlyout then
				V:AssertEqual(WhoFrame.builderStyle, "legacy", "Legacy rebuilds the Who Search Builder with Legacy controls")
				V:Assert(
					not (WhoFrame.builder and WhoFrame.builder.nameInput and WhoFrame.builder.nameInput.searchIcon),
					"Legacy Who Search Builder does not retain Modern SearchBox chrome"
				)
			end

			V:Assert(self:SetStyle(STYLE_MODERN), "Modern style switch should succeed")
			V:AssertEqual(self:GetAppliedStyle(), STYLE_MODERN, "Modern applies without reload")
			if self.legacyState then
				V:Assert(
					self.legacyState.frames["who.totals"] == nil,
					"Who totals FontString is captured as a region, never as a frame"
				)
			end
			if who then
				V:AssertEqual(who.WhoButton, who.BFL_ModernWhoButton, "Modern Who uses only its runtime Shared button")
				V:AssertEqual(who.AddFriendButton, who.BFL_ModernAddFriendButton, "Modern Who Add Friend uses only its runtime Shared button")
				V:AssertEqual(who.GroupInviteButton, who.BFL_ModernGroupInviteButton, "Modern Who Group Invite uses only its runtime Shared button")
				V:Assert(who.WhoButton:IsMouseEnabled(), "Modern Who refresh accepts mouse input after a style switch")
				V:Assert(
					not who.BFL_LegacyWhoButton:IsShown(),
					"Modern hides the Legacy Who refresh button"
				)
				V:AssertEqual(
					who.WhoButton:GetScript("OnEnter"),
					who.WhoButton.BFL_TemplateScripts and who.WhoButton.BFL_TemplateScripts.OnEnter,
					"Modern Who Refresh keeps the SharedButtonTemplate tooltip handler"
				)
				V:Assert(
					who.WhoButton:GetScript("OnShow") ~= who.BFL_LegacyWhoButton:GetScript("OnShow"),
					"Modern Who Refresh keeps the SharedButtonTemplate OnShow handler"
				)
				V:Assert(
					who.WhoButton:GetScript("OnMouseDown") ~= who.BFL_LegacyWhoButton:GetScript("OnMouseDown"),
					"Modern Who Refresh keeps the ThreeSlice mouse-state handler"
				)
				V:Assert(
					who.WhoButton.Center ~= nil and who.WhoButton.Middle == nil,
					"Modern Who Refresh uses the Retail 12.1 ThreeSlice region contract"
				)
				local rowPoint, rowRelativeTo, rowRelativePoint, rowX = who.ScrollBox:GetPoint(1)
				V:Assert(
					rowPoint == "TOPLEFT"
						and rowRelativeTo == who.NameHeader
						and rowRelativePoint == "BOTTOMLEFT"
						and rowX == 0,
					"Modern Who rows share the column header's horizontal origin"
				)
			end
			if raid and control then
				V:AssertEqual(control.RaidInfoButton, control.BFL_ModernRaidInfoButton, "Modern Raid Info keeps its runtime Shared button")
				V:AssertEqual(control.ReadyCheckButton, control.BFL_ModernReadyCheckButton, "Modern Raid Ready Check keeps its runtime SquareIcon button")
				V:AssertEqual(raid.RaidToolsButton, raid.BFL_ModernRaidToolsButton, "Modern Raid Tools keeps its runtime Shared button")
				V:AssertEqual(raid.ConvertToRaidButton, raid.BFL_ModernConvertToRaidButton, "Modern Raid conversion keeps its runtime Shared button")
			end
		end,
		teardown = function()
			local control = BetterFriendsFrame
				and BetterFriendsFrame.RaidFrame
				and BetterFriendsFrame.RaidFrame.ControlPanel
			if control and control.ReadyCheckButton then
				control.ReadyCheckButton:SetShown(self.testReadyCheckWasShown == true)
			end
			self:SetStyle(self.testOriginalStyle or self:GetDefaultRequestedStyle())
			self:SelectSection(self.testOriginalSection or "friends")
			local db = GetDB()
			if db and db.mainFramePosition then
				for key, position in pairs(self.testOriginalPositions or {}) do
					db.mainFramePosition[key] = position or nil
				end
			end
			self.testOriginalStyle = nil
			self.testOriginalSection = nil
			self.testOriginalPositions = nil
			self.testReadyCheckWasShown = nil
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_SocialRedirects", {
		condition = function()
			return self.redirectsInstalled and _G.SocialUIControl ~= nil
		end,
		action = function(V)
			local originalToggleSocialUI = self.originalToggleSocialUI
			local originalControl = self.originalSocialUIControl
			local redirects = {
				toggleSocialUI = _G.ToggleSocialUI ~= originalToggleSocialUI,
				toggle = SocialUIControl.Toggle ~= originalControl.Toggle,
				openToTab = SocialUIControl.OpenToTab ~= originalControl.OpenToTab,
				toggleToTab = SocialUIControl.ToggleToTab ~= originalControl.ToggleToTab,
				toggleToTabAndSideWindow = SocialUIControl.ToggleToTabAndSideWindow ~= originalControl.ToggleToTabAndSideWindow,
				hide = SocialUIControl.Hide ~= originalControl.Hide,
				ownsAvailableSocialUI = not self:IsSocialUIAvailable() or self.redirectsInstalled,
			}
			self:RestoreSocialUIRedirects()
			local restores = {
				toggleSocialUI = _G.ToggleSocialUI == originalToggleSocialUI,
			}
			for _, key in ipairs({ "Toggle", "OpenToTab", "ToggleToTab", "ToggleToTabAndSideWindow", "Hide" }) do
				restores[key] = SocialUIControl[key] == originalControl[key]
			end
			self:InstallSocialUIRedirects()
			local reinstalled = self.redirectsInstalled
			V:Assert(redirects.toggleSocialUI, "ToggleSocialUI is redirected")
			V:Assert(redirects.toggle, "SocialUI Toggle is redirected")
			V:Assert(redirects.openToTab, "SocialUI OpenToTab is redirected")
			V:Assert(redirects.toggleToTab, "SocialUI ToggleToTab is redirected")
			V:Assert(redirects.toggleToTabAndSideWindow, "SocialUI tab plus side-window routing is redirected")
			V:Assert(redirects.hide, "SocialUI Hide is redirected")
			V:Assert(redirects.ownsAvailableSocialUI, "SocialUI API presence keeps BFL as the entry point regardless of Blizzard's runtime switch")
			V:Assert(restores.toggleSocialUI, "ToggleSocialUI restores symmetrically")
			for _, key in ipairs({ "Toggle", "OpenToTab", "ToggleToTab", "ToggleToTabAndSideWindow", "Hide" }) do
				V:Assert(restores[key], "SocialUI " .. key .. " restores symmetrically")
			end
			V:Assert(reinstalled, "SocialUI redirects reinstall after a restore or addon reload")
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_ModernPreviewBattleTag", {
		condition = function()
			local PreviewMode = BFL:GetModule("PreviewMode")
			return self:IsModernActive()
				and self.root
				and BetterFriendsFrame
				and BetterFriendsFrame.FriendsTabHeader
				and BetterFriendsFrame.FriendsTabHeader.BattlenetFrame
				and PreviewMode
				and not PreviewMode.enabled
		end,
		action = function(V)
			local PreviewMode = BFL:GetModule("PreviewMode")
			local StreamerMode = BFL:GetModule("StreamerMode")
			if StreamerMode and StreamerMode.IsActive and StreamerMode:IsActive() then
				V:Skip("Streamer Mode intentionally owns the BattleTag header")
				return
			end

			local tag = BetterFriendsFrame.FriendsTabHeader.BattlenetFrame.Tag
			local originalText = tag:GetText()
			local originalBattleTag = self.battleTag
			local originalEnabled = PreviewMode.enabled
			local originalProfile = PreviewMode.activeProfile
			local originalComponents = PreviewMode.activeComponents
			local ok, err = pcall(function()
				PreviewMode.enabled = true
				PreviewMode.activeProfile = "battletag"
				PreviewMode.activeComponents = { battletag = true }
				self:RefreshBattleTag()
				V:AssertEqual(
					self.battleTag,
					PreviewMode.MOCK_BATTLETAG,
					"Modern preview stores the mock BattleTag as the active header value"
				)
				V:Assert(
					tostring(tag:GetText() or ""):find("YourName", 1, true) ~= nil,
					"Modern preview renders the masked BattleTag in the header"
				)
			end)
			PreviewMode.enabled = originalEnabled
			PreviewMode.activeProfile = originalProfile
			PreviewMode.activeComponents = originalComponents
			self.battleTag = originalBattleTag
			tag:SetText(originalText)
			if not ok then
				error(err, 0)
			end
		end,
	})
	TestSuite:RegisterTest("data", "FriendsUI_RealIDWarningThemeBackground", {
		action = function(V)
			local blizzard = self:GetRealIDWarningBackgroundColor(MODERN_BLIZZARD_THEME_COLORS, "blizzard")
			V:AssertEqual(blizzard[4], 0.85, "Blizzard Real ID warning should preserve the native overlay opacity")

			local themed = self:GetRealIDWarningBackgroundColor({
				background = { 0.1, 0.1, 0.1, 0.3 },
				panel = { 0.2, 0.2, 0.2, 0.4 },
			}, "ellesmereui")
			V:AssertEqual(themed[1], 0.2, "Themed Real ID warning should use the theme panel color")
			V:AssertEqual(themed[4], 0.94, "Themed Real ID warning should remain readable over request cards")
		end,
	})
	TestSuite:RegisterTest("ui", "FriendsUI_RealIDWarningOverlayLayer", {
		condition = function()
			return self:IsModernActive()
				and self.root
				and self.root.RequestsFrame
				and self.root.RequestsFrame.RealIDWarning
				and self.root.RequestsFrame.ScrollBox
		end,
			action = function(V)
				local requests = self.root.RequestsFrame
				local warning = requests.RealIDWarning
				self:LayoutRealIDWarning()
				V:AssertNotNil(warning.ScrollableWarningText, "Real ID warning should use Blizzard's scrolling text template")
				V:AssertNotNil(warning.ScrollBar, "Real ID warning should provide Blizzard's minimal overflow scrollbar")
				local warningText = warning.ScrollableWarningText:GetFontString()
				V:AssertEqual(warning.Text, warningText, "Theme text styling should target the scrolling warning text")
				V:AssertEqual(warningText:GetJustifyH(), "CENTER", "Real ID warning text should remain centered horizontally")
				V:AssertEqual(warningText:GetJustifyV(), "TOP", "Real ID warning text should begin below the icons")
				V:AssertEqual(warning:GetFrameStrata(), "DIALOG", "Real ID warning should use Blizzard's dialog strata")
			V:Assert(
				warning:GetFrameLevel() > requests.ScrollBox:GetFrameLevel(),
				"Real ID warning should render above recycled request cards"
			)
			local drawLayer = warning.Background:GetDrawLayer()
			V:AssertEqual(drawLayer, "BACKGROUND", "Real ID warning surface should remain behind its own content")
		end,
	})
end
