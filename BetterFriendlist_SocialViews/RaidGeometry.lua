local _, namespace = ...
local BFL = namespace.BFL
local FriendsUI = BFL:GetModule("FriendsUI")

local function GetModernRaidTextWidth(region, fallback)
	if region and region.GetStringWidth then
		local width = region:GetStringWidth()
		if width and width > 0 then
			return width
		end
	end
	return fallback or 0
end

local function NormalizeModernRaidMemberCountText(memberCount)
	if not memberCount then
		return
	end
	local countText = tostring(memberCount:GetText() or ""):match("(%d+/%d+)$")
	if countText then
		memberCount:SetText(countText)
	end
end

local function SizeCompactModernRaidButton(button, minWidth, maxWidth)
	if not button then
		return
	end
	local fontString = button.GetFontString and button:GetFontString()
	local textWidth = GetModernRaidTextWidth(fontString, minWidth - 28)
	local width = math.max(minWidth, math.min(maxWidth, math.ceil(textWidth + 28)))
	button:SetSize(width, 24)
end

function FriendsUI:LayoutModernRaidTab(SafeShow, ApplyAtlasTexture, ConfigureModernRaidInfoButton)
	local raid = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	local control = raid and raid.ControlPanel
	if not control then
		return
	end

	control:ClearAllPoints()
	control:SetPoint("TOPLEFT", raid, "TOPLEFT", 0, 0)
	control:SetPoint("TOPRIGHT", raid, "TOPRIGHT", 0, 0)
	control:SetHeight(32)

	local helpButton = BetterFriendsFrame.HelpButton
	if helpButton then
		helpButton:SetParent(control)
		helpButton:ClearAllPoints()
		helpButton:SetSize(24, 24)
		helpButton:SetFrameLevel(control:GetFrameLevel() + 5)
		if helpButton.Icon then
			helpButton.Icon:SetSize(17, 17)
		end
	end

	local assist = control.EveryoneAssistCheckbox
	if assist then
		assist:ClearAllPoints()
		assist:SetPoint("TOPLEFT", control, "TOPLEFT", 8, -4)
		assist:SetSize(24, 24)
	end
	local assistIcon = control.EveryoneAssistIcon
	if assistIcon then
		ApplyAtlasTexture(assistIcon, "friends-icon-raidAssist")
		assistIcon:SetSize(17, 15)
		assistIcon:ClearAllPoints()
		assistIcon:SetPoint("LEFT", assist, "RIGHT", 2, 0)
		assistIcon:Show()
	end
	local assistLabel = control.EveryoneAssistLabel
	if assistLabel then
		assistLabel:ClearAllPoints()
		assistLabel:SetPoint("LEFT", assistIcon or assist, "RIGHT", 2, 0)
		assistLabel:SetJustifyH("LEFT")
		assistLabel:SetText(ALL_ASSIST_LABEL_SHORT or ALL or "All")
		if GameFontNormalMed1 then
			assistLabel:SetFontObject(GameFontNormalMed1)
		end
		assistLabel:Show()
	end
	if helpButton then
		helpButton:SetPoint("LEFT", assistLabel or assist, "RIGHT", 4, 0)
	end

	SafeShow(control.TankFrame, false)
	SafeShow(control.HealerFrame, false)
	SafeShow(control.DamagerFrame, false)
	SafeShow(control.RoleSummary, true)

	local readyCheckWidth = 28
	local utilityButtonHeight = 28
	local rightPadding = 4
	local panelWidth = control:GetWidth()
	if not panelWidth or panelWidth <= 0 then
		panelWidth = raid:GetWidth() or 400
	end
	local narrowLayout = panelWidth < 400
	local utilityGap = narrowLayout and 2 or 4
	local assistLabelWidth = GetModernRaidTextWidth(assistLabel, 20)
	local leftSectionEnd = 8 + 24 + 2 + 17 + 2 + assistLabelWidth + (helpButton and 28 or 0)
	local readyCheckVisible = control.ReadyCheckButton and control.ReadyCheckButton:IsShown()
	local combatIconVisible = control.CombatIcon and control.CombatIcon:IsShown()
	local utilityWidth = 0
	if readyCheckVisible then
		utilityWidth = readyCheckWidth + utilityGap
	elseif combatIconVisible then
		utilityWidth = 16 + utilityGap
	end
	NormalizeModernRaidMemberCountText(control.MemberCount)
	local memberWidth = GetModernRaidTextWidth(control.MemberCount, 32)
	local outerGap = narrowLayout and 2 or 6
	local roleToMemberCountGap = narrowLayout and 2 or 6
	-- RoleCountNoScriptsTemplate is 125 px wide, while its visible role cells end
	-- at DamagerIcon's right edge (114 px from the frame's left edge). Measure
	-- the visible block instead of its transparent trailing template padding.
	local roleVisibleWidth = 114
	local centerWidth = roleVisibleWidth
		+ roleToMemberCountGap
		+ memberWidth
	local centerStart = leftSectionEnd + outerGap
	-- Keep the complete left sequence stable. Only Raid Info flexes between its
	-- preferred and minimum text-safe width when the frame approaches 380 px.
	local raidInfoSpace = panelWidth
		- rightPadding
		- utilityWidth
		- (centerStart + centerWidth + outerGap)
	local raidInfoWidth = math.max(80, math.min(88, math.floor(raidInfoSpace + 0.5)))

	if control.RoleSummary then
		control.RoleSummary:ClearAllPoints()
		control.RoleSummary:SetPoint("LEFT", control, "LEFT", centerStart, 0)
		control.RoleSummary:Show()
	end
	if control.MemberCount then
		local damagerIcon = control.RoleSummary and control.RoleSummary.DamagerIcon
		control.MemberCount:ClearAllPoints()
		control.MemberCount:SetPoint("LEFT", damagerIcon or control.RoleSummary, "RIGHT", roleToMemberCountGap, 0)
		control.MemberCount:SetJustifyH("LEFT")
		control.MemberCount:Show()
	end

	if control.RaidInfoButton then
		ConfigureModernRaidInfoButton(control.RaidInfoButton, control.BFL_LegacyRaidInfoButton)
		control.RaidInfoButton:ClearAllPoints()
		control.RaidInfoButton:SetPoint("TOPRIGHT", control, "TOPRIGHT", -rightPadding, -2)
		control.RaidInfoButton:SetSize(raidInfoWidth, utilityButtonHeight)
	end
	if control.ReadyCheckButton then
		control.ReadyCheckButton:ClearAllPoints()
		control.ReadyCheckButton:SetPoint("TOPRIGHT", control.RaidInfoButton, "TOPLEFT", -utilityGap, 0)
		control.ReadyCheckButton:SetSize(readyCheckWidth, utilityButtonHeight)
		if not control.ReadyCheckButton.BFL_ModernRaidGeometryHooked then
			control.ReadyCheckButton:HookScript("OnShow", function()
				if FriendsUI:IsModernActive() then
					FriendsUI:ApplyModernRaidGeometry()
				end
			end)
			control.ReadyCheckButton.BFL_ModernRaidGeometryHooked = true
		end
	end
	if control.CombatIcon then
		control.CombatIcon:ClearAllPoints()
		control.CombatIcon:SetPoint("CENTER", control.RaidInfoButton, "LEFT", -(utilityGap + 8), -1)
	end

	local groupsInset = raid.GroupsInset
	if groupsInset then
		groupsInset:ClearAllPoints()
		groupsInset:SetPoint("TOPLEFT", control, "BOTTOMLEFT", 0, 0)
		groupsInset:SetPoint("BOTTOMRIGHT", raid, "BOTTOMRIGHT", 0, 31)
		SafeShow(groupsInset.Bg, false)
		SafeShow(groupsInset.NineSlice, false)
		SafeShow(groupsInset.backdrop, false)
		SafeShow(groupsInset.BFL_DarkBackdrop, false)
		if groupsInset.SetBackdrop then
			groupsInset:SetBackdrop(nil)
		end
		local container = groupsInset.GroupsContainer
		if container then
			container:ClearAllPoints()
			container:SetPoint("TOPLEFT", groupsInset, "TOPLEFT", 9, -7)
			container:SetPoint("BOTTOMRIGHT", groupsInset, "BOTTOMRIGHT", -9, 0)
		end
	end

	SizeCompactModernRaidButton(raid.RaidToolsButton, 72, 110)
	SizeCompactModernRaidButton(raid.ConvertToRaidButton, 120, 180)
	if raid.RaidToolsButton then
		raid.RaidToolsButton:ClearAllPoints()
		raid.RaidToolsButton:SetPoint("BOTTOMLEFT", raid, "BOTTOMLEFT", 8, 5)
	end
	if raid.ConvertToRaidButton then
		raid.ConvertToRaidButton:ClearAllPoints()
		raid.ConvertToRaidButton:SetPoint("BOTTOMRIGHT", raid, "BOTTOMRIGHT", -8, 5)
	end

	if not raid.BFL_ModernRaidResizeHooked then
		raid:HookScript("OnSizeChanged", function()
			if not FriendsUI:IsModernActive() or not raid:IsVisible() then
				return
			end
			FriendsUI:ApplyModernRaidGeometry()
			local RaidFrame = BFL:GetModule("RaidFrame")
			if RaidFrame and RaidFrame.UpdateGroupLayout then
				RaidFrame._lastLayoutWidth = nil
				RaidFrame._lastLayoutHeight = nil
				RaidFrame:UpdateGroupLayout()
			end
		end)
		raid.BFL_ModernRaidResizeHooked = true
	end
end

local RAID_MEMBER_COUNT_ICON_TEXTURE = "Interface\\FriendsFrame\\UI-Toast-FriendOnlineIcon"

local function NormalizeLegacyRaidMemberCountText(memberCount)
	if not memberCount then
		return
	end
	local text = tostring(memberCount:GetText() or "")
	if text ~= "" and not text:find("|T", 1, true) then
		memberCount:SetText("|T" .. RAID_MEMBER_COUNT_ICON_TEXTURE .. ":16:16|t " .. text)
	end
end

function FriendsUI:RestoreLegacyRaidGeometry(SafeShow)
	local raid = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	local control = raid and raid.ControlPanel
	if not control then
		return
	end
	control:ClearAllPoints()
	control:SetPoint("TOPLEFT", raid, "TOPLEFT", 14, -8)
	control:SetPoint("TOPRIGHT", raid, "TOPRIGHT", -14, -8)
	control:SetHeight(48)
	local helpButton = BetterFriendsFrame.HelpButton
	if helpButton then
		helpButton:SetParent(BetterFriendsFrame)
		helpButton:SetSize(24, 24)
		if helpButton.Icon then
			helpButton.Icon:SetSize(18, 18)
		end
	end
	SafeShow(control.EveryoneAssistIcon, false)
	SafeShow(control.TankFrame, false)
	SafeShow(control.HealerFrame, false)
	SafeShow(control.DamagerFrame, false)
	SafeShow(control.RoleSummary, true)
	NormalizeLegacyRaidMemberCountText(control.MemberCount)
	if control.RaidInfoButton then
		control.RaidInfoButton:SetSize(90, 22)
	end
	local groupsInset = raid.GroupsInset
	if groupsInset then
		groupsInset:ClearAllPoints()
		groupsInset:SetPoint("TOPLEFT", control, "BOTTOMLEFT", -4, 10)
		groupsInset:SetPoint("BOTTOMRIGHT", raid, "BOTTOMRIGHT", -2, 21)
		SafeShow(groupsInset.Bg, true)
		SafeShow(groupsInset.NineSlice, true)
		local container = groupsInset.GroupsContainer
		if container then
			container:ClearAllPoints()
			container:SetPoint("TOPLEFT", groupsInset, "TOPLEFT", 10, -2)
			container:SetPoint("BOTTOMRIGHT", groupsInset, "BOTTOMRIGHT", -10, 2)
		end
	end
	if raid.ConvertToRaidButton then
		raid.ConvertToRaidButton:ClearAllPoints()
		raid.ConvertToRaidButton:SetPoint("BOTTOMRIGHT", raid, "BOTTOMRIGHT", -2, -1)
		raid.ConvertToRaidButton:SetSize(150, 21)
	end
	if raid.RaidToolsButton then
		raid.RaidToolsButton:ClearAllPoints()
		raid.RaidToolsButton:SetPoint("TOPLEFT", raid.GroupsInset, "BOTTOMLEFT", -2, -1)
		raid.RaidToolsButton:SetSize(150, 21)
	end
end

function FriendsUI:ApplyRaidControlTheme(raid, theme, palette, themed)
	theme.Controls(palette, themed,
		raid.ControlPanel and raid.ControlPanel.RaidInfoButton,
		raid.ControlPanel and raid.ControlPanel.ReadyCheckButton,
		raid.ConvertToRaidButton, raid.RaidToolsButton
	)
	local groups = raid and raid.GroupsInset and raid.GroupsInset.GroupsContainer
	if groups then
		for index = 1, 8 do
			local group = groups["Group" .. index]
			if group then
				theme.Atlas(group.Background, palette.surface, themed)
				theme.Font(group, group.GroupTitle, palette.text, themed)
			end
		end
	end
	if raid then
		theme.Font(raid, raid.NotInRaid, palette.text, themed)
		local control = raid.ControlPanel
		if control then
			theme.Font(control, control.EveryoneAssistLabel, palette.text, themed)
			theme.Font(control, control.MemberCount, palette.text, themed)
			for _, roleFrame in pairs({ control.TankFrame, control.HealerFrame, control.DamagerFrame }) do
				theme.Font(roleFrame, roleFrame and roleFrame.Count, palette.text, themed)
			end
			self:RefreshModernReadyCheckIconColor(control.ReadyCheckButton)
		end
	end
end
