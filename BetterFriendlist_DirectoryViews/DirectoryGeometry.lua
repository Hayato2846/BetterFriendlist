local _, namespace = ...
local BFL = namespace.BFL
local FriendsUI = BFL:GetModule("FriendsUI")

function FriendsUI:LayoutModernDirectoryTab(sectionID, SafeShow, ApplyModernSearchBoxVisual, MODERN_TOP_CONTROL_HEIGHT, MODERN_SCROLL_BOX_RIGHT_INSET)
	local frame = BetterFriendsFrame
	local root = self.root
	if not (frame and root) then
		return
	end

	local guild = frame.GuildFrame
	local guildActive = sectionID == "guild"
	if guild then
		SafeShow(guild.SearchBox, guildActive)
		SafeShow(guild.FilterDropdown, guildActive)
		SafeShow(guild.SortDropdown, guildActive)
		SafeShow(guild.ActionsButton, false)
		if guildActive then
			if guild.SortDropdown then
				guild.SortDropdown:ClearAllPoints()
				guild.SortDropdown:SetPoint("RIGHT", root.FilterBar, "RIGHT", -7, 0)
				guild.SortDropdown:SetSize(92, MODERN_TOP_CONTROL_HEIGHT)
				self:ConstrainModernDropdownText(guild.SortDropdown, 1)
			end
			if guild.FilterDropdown then
				guild.FilterDropdown:ClearAllPoints()
				guild.FilterDropdown:SetPoint(
					"RIGHT",
					guild.SortDropdown or root.FilterBar,
					guild.SortDropdown and "LEFT" or "RIGHT",
					guild.SortDropdown and -7 or -7,
					0
				)
				guild.FilterDropdown:SetSize(92, MODERN_TOP_CONTROL_HEIGHT)
				self:ConstrainModernDropdownText(guild.FilterDropdown, 1)
			end
			if guild.SearchBox then
				guild.SearchBox:ClearAllPoints()
				guild.SearchBox:SetPoint("LEFT", root.FilterBar, "LEFT", 15, 0)
				guild.SearchBox:SetPoint(
					"RIGHT",
					guild.FilterDropdown or guild.SortDropdown or root.FilterBar,
					"LEFT",
					-7,
					0
				)
				guild.SearchBox:SetHeight(MODERN_TOP_CONTROL_HEIGHT)
				ApplyModernSearchBoxVisual(guild.SearchBox)
				if guild.SearchBox.Instructions then
					guild.SearchBox.Instructions:SetText(SOCIAL_UI_SEARCH_BOX_INSTRUCTIONS or SEARCH or "Search")
				end
			end
			if guild.ListInset then
				SafeShow(guild.ListInset.Bg, false)
				SafeShow(guild.ListInset.NineSlice, false)
			end
			SafeShow(guild.HeaderDivider, false)
			local GuildFrame = BFL:GetModule("GuildFrame")
			if GuildFrame and GuildFrame.UpdateLayout then
				GuildFrame:UpdateLayout()
			end
		end
	end

	local who = frame.WhoFrame
	local whoActive = sectionID == "who"
	if who then
		SafeShow(who.EditBox, whoActive)
		SafeShow(who.WhoButton, whoActive)
		SafeShow(who.AddFriendButton, whoActive)
		SafeShow(who.GroupInviteButton, whoActive)
		if whoActive then
			who.WhoButton:ClearAllPoints()
			who.WhoButton:SetPoint("RIGHT", root.FilterBar, "RIGHT", -7, 0)
			who.WhoButton:SetSize(92, MODERN_TOP_CONTROL_HEIGHT)
			who.EditBox:ClearAllPoints()
			who.EditBox:SetPoint("LEFT", root.FilterBar, "LEFT", 15, 0)
			who.EditBox:SetPoint("RIGHT", who.WhoButton, "LEFT", -7, 0)
			who.EditBox:SetHeight(MODERN_TOP_CONTROL_HEIGHT)
			ApplyModernSearchBoxVisual(who.EditBox)
			if who.EditBox.Instructions then
				who.EditBox.Instructions:SetText(SOCIAL_UI_SEARCH_BOX_INSTRUCTIONS or SEARCH or "Search")
			end

			who.ListInset:ClearAllPoints()
			who.ListInset:SetAllPoints(who)
			SafeShow(who.ListInset.Bg, false)
			SafeShow(who.ListInset.NineSlice, false)
			local WhoFrame = BFL:GetModule("WhoFrame")
			if WhoFrame and WhoFrame.ApplyModernSearchBuilderLayout then
				WhoFrame:ApplyModernSearchBuilderLayout()
			end
			local builderOffset = who.BFL_ModernBuilderHeight or 0
			who.NameHeader:ClearAllPoints()
			who.NameHeader:SetPoint("TOPLEFT", who.ListInset, "TOPLEFT", 4, -2 - builderOffset)
			self:StyleModernWhoHeader(who.NameHeader)
			who.ColumnDropdown:ClearAllPoints()
			who.ColumnDropdown:SetPoint("TOPLEFT", who.NameHeader, "TOPRIGHT", -1, 0)
			self:StyleModernWhoHeader(who.ColumnDropdown)
			who.LevelHeader:ClearAllPoints()
			who.LevelHeader:SetPoint("TOPLEFT", who.ColumnDropdown, "TOPRIGHT", -1, 0)
			self:StyleModernWhoHeader(who.LevelHeader)
			who.ClassHeader:ClearAllPoints()
			who.ClassHeader:SetPoint("TOPLEFT", who.LevelHeader, "TOPRIGHT", -1, 0)
			self:StyleModernWhoHeader(who.ClassHeader)

			who.ListInset.Totals:ClearAllPoints()
			who.ListInset.Totals:SetPoint("BOTTOMLEFT", who.ListInset, "BOTTOMLEFT", 8, 6)
			who.ListInset.Totals:SetPoint("BOTTOMRIGHT", who.ListInset, "BOTTOMRIGHT", -MODERN_SCROLL_BOX_RIGHT_INSET, 6)

			local buttonGap = 7
			who.AddFriendButton:ClearAllPoints()
			who.AddFriendButton:SetPoint("RIGHT", root.BottomActionBar, "CENTER", -buttonGap / 2, 0)
			who.AddFriendButton:SetSize(140, 30)
			who.GroupInviteButton:ClearAllPoints()
			who.GroupInviteButton:SetPoint("LEFT", root.BottomActionBar, "CENTER", buttonGap / 2, 0)
			who.GroupInviteButton:SetSize(140, 30)

			if WhoFrame and WhoFrame.UpdateResponsiveLayout then
				WhoFrame._lastLayoutWidth = nil
				WhoFrame:UpdateResponsiveLayout()
			end
		end
	end
end

function FriendsUI:ApplyDirectoryControlTheme(who, guild, theme, palette, themed)
	local WhoFrame = BFL:GetModule("WhoFrame")
	local builder = who and WhoFrame and WhoFrame.builder
	if who then
		theme.Controls(palette, themed, who.EditBox, who.ColumnDropdown, who.WhoButton, who.AddFriendButton, who.GroupInviteButton)
		theme.Search(who.EditBox, palette, themed)
	end
	if guild then
		theme.Controls(palette, themed,
			guild.SearchBox, guild.FilterDropdown, guild.SortDropdown, guild.NameHeader, guild.RankHeader,
			guild.LevelHeader, guild.ZoneHeader, guild.ILvlHeader, guild.FilterAll, guild.FilterOnline,
			guild.FilterOffline, guild.ActionsButton, guild.InvitePlayerButton
		)
		theme.Search(guild.SearchBox, palette, themed)
	end
	if builder then
		theme.Controls(palette, themed,
			builder.nameInput, builder.guildInput, builder.zoneInput, builder.levelMin, builder.levelMax,
			builder.classDropdown, builder.raceDropdown, builder.searchBtn, builder.resetBtn
		)
		theme.Search(builder.nameInput, palette, themed)
		theme.Search(builder.guildInput, palette, themed)
		theme.Search(builder.zoneInput, palette, themed)
	end
	if builder then
		for _, fontString in ipairs({
			builder.levelLabel,
			builder.levelToLabel,
			builder.previewLabel,
			builder.previewText,
		}) do
			theme.Font(WhoFrame.builderFlyout, fontString, palette.text, themed)
		end
		for _, row in ipairs(builder.fieldRows or {}) do
			theme.Font(WhoFrame.builderFlyout, row.label, palette.text, themed)
		end
		for _, dropdown in ipairs(builder.dropdowns or {}) do
			theme.Font(WhoFrame.builderFlyout, dropdown.BFL_ModernBuilderLabel, palette.text, themed)
		end
	end

end
