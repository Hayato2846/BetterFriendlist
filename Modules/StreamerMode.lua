local addonName, BFL = ...
local L = BFL.L

local StreamerMode = {}
BFL.StreamerMode = StreamerMode
BFL.Modules["StreamerMode"] = StreamerMode

local function RefreshRecentAlliesPrivacy()
	local recent = BFL:GetModule("RecentAllies")
	if recent and recent.OnStreamerModeChanged then recent:OnStreamerModeChanged() end
end

function StreamerMode:Initialize()
	self:UpdateState()

	-- Recover if a Battle.net update writes to the header while masking is active.
	BFL:RegisterEventCallback("FRIENDLIST_UPDATE", function()
		if not self:IsActive() then return end
		local frame = BetterFriendsFrame
		local header = frame and frame.FriendsTabHeader
		local bnetFrame = header and header.BattlenetFrame
		local initializer = BFL.FrameInitializer
		if initializer and bnetFrame and bnetFrame.Tag
			and bnetFrame.Tag:GetText() ~= initializer:GetBattleTagDisplay()
		then
			initializer:RefreshBattleTag(frame)
		end
	end, 100)
end

function StreamerMode:Toggle()
	local wasActive = self:IsActive()
	BetterFriendlistDB.streamerModeActive = not BetterFriendlistDB.streamerModeActive
	self:UpdateState()
	if self:IsActive() ~= wasActive then
		RefreshRecentAlliesPrivacy()
		local broker = BFL:GetModule("Broker")
		if broker and broker.OnPrivacyChanged then broker:OnPrivacyChanged() end
	end
	local review = BFL:GetModule("LegacySettingsReview")
	if review then
		review:QueueSample()
	end

	-- Refresh Friends List to update names
	if BFL.ForceRefreshFriendsList then
		BFL:ForceRefreshFriendsList()
	end

	-- Refresh QuickJoin List to update names (Streamer Mode Toggled)
	local QuickJoin = BFL:GetModule("QuickJoin")
	if QuickJoin then
		QuickJoin:Update(true)
	end

	-- Refresh tooltip if mouse is currently hovering over the button
	if self.toggleButton and BFL_Tooltip:GetOwner() == self.toggleButton then
		BFL_Tooltip:SetOwner(self.toggleButton, "ANCHOR_RIGHT")
		BFL_Tooltip:SetText(L.STREAMER_MODE_TITLE or "Streamer Mode", 1, 1, 1)
		local status = BetterFriendlistDB.streamerModeActive and (L.STATUS_ENABLED or "Enabled")
			or (L.STATUS_DISABLED or "Disabled")
		BFL_Tooltip:AddLine(L.STREAMER_MODE_BUTTON_DESC or "Click to toggle privacy mode.", 0.7, 0.7, 0.7, true)
		BFL_Tooltip:AddLine(status, 1, 1, 1)
		BFL_Tooltip:Show()
	end

	-- Print status
	if BetterFriendlistDB.streamerModeActive then
		-- BFL:DebugPrint(L.STREAMER_MODE_TITLE .. ": " .. (L.STATUS_ENABLED or "Enabled"))
	else
		-- BFL:DebugPrint(L.STREAMER_MODE_TITLE .. ": " .. (L.STATUS_DISABLED or "Disabled"))
	end
end

function StreamerMode:IsActive()
	return BetterFriendlistDB and BetterFriendlistDB.streamerModeActive
end

function StreamerMode:GetFriendMenuLabel(friend)
	if not self:IsActive() or not friend then return end
	local friends = BFL:GetModule("FriendsList")
	if not friends or friends:GetReadableInviteField(friend, "type") ~= "bnet" then return end
	return friends:GetDisplayName(friend, false, "%name%")
end

function StreamerMode:ApplyToggleButtonVisualState(button, active)
	button = button or self.toggleButton
	local icon = button and button.Icon
	if not button or not icon then
		return
	end

	if active == nil then
		active = self:IsActive()
	end
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	local palette, themed
	if FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() and FriendsUI.GetModernThemeColors then
		palette, themed = FriendsUI:GetModernThemeColors()
	end
	if themed and palette and palette.accent then
		local accent = palette.accent
		button.BFL_DarkIconColor = { accent[1], accent[2], accent[3], active and 1 or 0.82 }
		button.BFL_DarkIconHoverColor = { accent[1], accent[2], accent[3], 1 }
		button.BFL_DarkIconDownColor = { accent[1], accent[2], accent[3], 0.88 }
	else
		button.BFL_DarkIconColor = active and { 0.64, 0.33, 1.0, 1 } or { 0.62, 0.62, 0.64, 0.82 }
		button.BFL_DarkIconHoverColor = active and { 0.78, 0.52, 1.0, 1 } or { 0.86, 0.86, 0.88, 1 }
		button.BFL_DarkIconDownColor = active and { 0.54, 0.24, 0.88, 1 } or { 0.48, 0.48, 0.50, 1 }
	end
	button.BFL_DarkButtonStateKey = nil

	icon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\twitch")
	icon:SetDesaturated(true)
	if themed and palette and palette.accent then
		icon:SetVertexColor(palette.accent[1], palette.accent[2], palette.accent[3])
		icon:SetAlpha(active and 1 or 0.82)
	elseif active then
		icon:SetVertexColor(0.64, 0.33, 1.0)
		icon:SetAlpha(1.0)
	else
		icon:SetVertexColor(1, 1, 1)
		icon:SetAlpha(0.7)
	end

	local SkinEngine = BFL:GetModule("SkinEngine")
	if SkinEngine and SkinEngine.IsActive and SkinEngine:IsActive() and SkinEngine.ApplyButtonState then
		SkinEngine:ApplyButtonState(button)
	end
end

function StreamerMode:UpdateAdjacentButtonAnchors()
	-- Re-anchor HelpButton when StreamerModeButton is hidden/shown
	if not BetterFriendsFrame then
		return
	end
	local FriendsUI = BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() then
		-- Modern places Streamer Mode at the right edge of the Battle.net bar
		-- and Raid Help in the raid control row. FriendsUI owns both anchors.
		FriendsUI:LayoutBattleTagActions()
		FriendsUI:ApplyModernRaidGeometry()
		return
	end

	local helpButton = BetterFriendsFrame.HelpButton
	if helpButton then
		helpButton:ClearAllPoints()
		if BetterFriendlistDB.showStreamerModeButton == false then
			helpButton:SetPoint("RIGHT", BetterFriendsFrame.WindowLockButton or BetterFriendsFrame.CloseButton, "LEFT", -1, 0)
		else
			-- StreamerModeButton visible: anchor to StreamerModeButton (default)
			if BFL.IsClassic then
				helpButton:SetPoint("RIGHT", self.toggleButton, "LEFT", -1, 0)
			else
				helpButton:SetPoint("TOPRIGHT", self.toggleButton, "TOPLEFT", 0, 0)
			end
		end
	end

	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() and FriendsUI.LayoutBattleTagActions then
		FriendsUI:LayoutBattleTagActions()
	end
end

function StreamerMode:UpdateState()
	local KnownCharacters = BFL:GetModule("KnownCharacters")
	local friendMenu = BFL:GetModule("NativeFriendMenu")
	if self:IsActive() then
		if KnownCharacters then KnownCharacters:HideSurfaces() end
		if BFL.HideFriendClockTooltip then BFL:HideFriendClockTooltip() end
	end
	if friendMenu then
		friendMenu:RefreshClickRouting()
	end
	if not self.toggleButton then
		-- Try to find it again (if loaded late)
		if BetterFriendsFrame and BetterFriendsFrame.StreamerModeButton then
			self.toggleButton = BetterFriendsFrame.StreamerModeButton
		else
			return
		end
	end

	-- Check Visibility Setting
	if not BetterFriendlistDB.showStreamerModeButton then
		-- Auto-disable Streamer Mode if button is hidden
		if BetterFriendlistDB.streamerModeActive then
			BetterFriendlistDB.streamerModeActive = false
			RefreshRecentAlliesPrivacy()
			local broker = BFL:GetModule("Broker")
			if broker and broker.OnPrivacyChanged then broker:OnPrivacyChanged() end
			if friendMenu then friendMenu:RefreshClickRouting() end
			-- Refresh every surface that may still contain the privacy-filtered
			-- display list or tag-chip cache. FriendsList has no generic Update()
			-- entry point, so the old call silently left stale rows behind.
			if BFL.ForceRefreshFriendsList then
				BFL:ForceRefreshFriendsList()
			else
				local FriendsList = BFL:GetModule("FriendsList")
				if FriendsList and FriendsList.UpdateFriendsList then
					FriendsList:UpdateFriendsList()
				end
			end
		end
		self.toggleButton:Hide()
	else
		self.toggleButton:Show()
	end

	self:UpdateAdjacentButtonAnchors()
	self:ApplyToggleButtonVisualState()
	if BFL.FrameInitializer then BFL.FrameInitializer:RefreshBattleTag(BetterFriendsFrame) end
end
