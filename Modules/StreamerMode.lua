local addonName, BFL = ...
local L = BFL.L

local StreamerMode = {}
BFL.StreamerMode = StreamerMode
BFL.Modules["StreamerMode"] = StreamerMode

local function RefreshRecentAlliesPrivacy()
	local recent = BFL:GetModule("RecentAllies")
	if recent and recent.OnStreamerModeChanged then recent:OnStreamerModeChanged() end
end

-- Blizzard controls the player's tag independently of other names. Cache
-- only the two display policies, never the identity or a masked identifier.
local function MaskingEnabled(cvar)
	if not (NameMaskingUtil and NameMaskingUtil.IsMaskingEnabled) then return false end
	local ok, enabled = pcall(NameMaskingUtil.IsMaskingEnabled, cvar)
	return not ok or BFL:IsSecret(enabled) or enabled == true
end

function StreamerMode:IsOwnBattleTagMasked()
	return MaskingEnabled("playerBattleTagNameMasking")
end

function StreamerMode:IsBattleTagMasked()
	return self.maskBattleTag == true
end

function StreamerMode:IsAccountMasked(friendLevel)
	if not self.maskBattleTag and not self.maskRealID then return false end
	if BFL:IsSecret(friendLevel) then return true end
	local levels = Enum and Enum.BattleNetFriendLevel
	if levels and friendLevel ~= nil then
		if friendLevel == levels.Title then return false end
		if friendLevel == levels.RealID then return self.maskRealID end
	end
	-- A missing friend level represents a BattleTag in Blizzard's UI.
	return self.maskBattleTag
end

function StreamerMode:ShouldMaskFriend(friendLevel)
	return self:IsActive() or self:IsBattleTagMasked() or self:IsAccountMasked(friendLevel)
end

function StreamerMode:MaskAccountName(name, friendLevel)
	local unknown = L.UNKNOWN or UNKNOWN or "Unknown"
	if BFL:IsSecret(name) then return unknown end
	if not self:IsAccountMasked(friendLevel) or name == nil or name == "" then return name end
	if NameMaskingUtil and NameMaskingUtil.MaskName then
		local ok, label = pcall(NameMaskingUtil.MaskName, name)
		if ok and not BFL:IsSecret(label) and type(label) == "string" and label ~= "" then return label end
	end
	return unknown
end

function StreamerMode:GetDisplayAccountName(name, battleTag, friendLevel)
	-- The fallback is a BattleTag even for a Real ID friend.
	if BFL:IsSecret(name) or not name or name == "" then
		return self:MaskAccountName(battleTag) or L.UNKNOWN or UNKNOWN or "Unknown"
	end
	return self:MaskAccountName(name, friendLevel)
end

-- Settings editors need a display label separate from their full contact key.
function StreamerMode:GetDisplayBattleTag(tag)
	local label = self:MaskAccountName(tag) or ""
	if self:IsActive() then return label:match("^[^#]+") or "" end
	return label
end

function StreamerMode:GetRequestDisplayName(name, friendLevel)
	-- A Real ID request has no safe nickname or character to substitute.
	local levels = Enum and Enum.BattleNetFriendLevel
	if self:IsActive() and (BFL:IsSecret(friendLevel) or not levels
		or (friendLevel ~= levels.Title and friendLevel ~= levels.BattleTag)) then
		return L.UNKNOWN or UNKNOWN or "Unknown"
	end
	return self:MaskAccountName(name, friendLevel)
end

local function RefreshQuickJoin()
	local quickJoin = BFL:GetModule("QuickJoin")
	if quickJoin and quickJoin.OnNameMaskingChanged then
		quickJoin:OnNameMaskingChanged()
	elseif quickJoin then
		quickJoin:Update(true)
	end
end

local function RefreshOwnTag()
	if BFL.FrameInitializer then BFL.FrameInitializer:RefreshBattleTag(BetterFriendsFrame) end
end

local function RefreshAccountSurfaces()
	local friends = BFL:GetModule("FriendsList")
	if friends then
		friends.displayNameCache, friends.formattedButtonText = nil, nil
		-- An unchanged Table roster can still have different search results.
		friends.lastBuildSignature = nil
	end
	local notifications = BFL:GetModule("Notifications")
	if notifications then notifications:Clear() end
	local contacts = BFL:GetModule("ContactMemory")
	if contacts and contacts.noteDialog then contacts.noteDialog:Hide() end
	local dialogs = BFL:GetModule("Dialogs")
	if dialogs and dialogs.HideFriendLocalTime then dialogs:HideFriendLocalTime() end
	if BFL.HideMaskedFriendTooltip then BFL:HideMaskedFriendTooltip() end
	local broker = BFL:GetModule("Broker")
	if broker and broker.OnPrivacyChanged then broker:OnPrivacyChanged() end
	local ui = BFL:GetModule("FriendsUI")
	if ui and ui.ScheduleRequestsRefresh then ui:ScheduleRequestsRefresh() end
	local raf = BFL:GetModule("RAF")
	if raf and raf.RefreshRecruitList then raf:RefreshRecruitList() end
	-- Never load Settings just to refresh privacy labels.
	local ignore = BFL:GetModule("IgnoreList")
	if ignore and BetterFriendsFrame and BetterFriendsFrame.IgnoreListWindow and BetterFriendsFrame.IgnoreListWindow:IsShown() then
		ignore:Update()
		if StaticPopup_Hide then StaticPopup_Hide("BFL_CONFIRM_UNIGNORE") end
	end
	local wizard = BFL.NoteCleanupWizard
	if wizard and wizard.OnPrivacyChanged then wizard:OnPrivacyChanged() end
	local assist = BFL:GetModule("AutoRaidAssist")
	if assist and assist.OnPrivacyChanged then assist:OnPrivacyChanged() end
	RefreshQuickJoin()
end

local function RefreshFriendNames()
	BFL:ForceRefreshFriendsList()
	-- An incomplete or chunked scan keeps the previous rows on screen.
	-- Mask them now if the refresh has not already rebuilt the display.
	local friends = BFL:GetModule("FriendsList")
	if friends and friends.cachedDisplayList and not friends.lastBuildSignature
		and BetterFriendsFrame and BetterFriendsFrame:IsShown() then
		friends:RenderDisplay()
	end
end

local function RefreshNativeNames(self)
	local tag, real = MaskingEnabled("battleTagNameMasking"), MaskingEnabled("realIDNameMasking")
	if tag == self.maskBattleTag and real == self.maskRealID then return end
	self.maskBattleTag, self.maskRealID = tag, real
	local known = BFL:GetModule("KnownCharacters")
	if known and known.HideSurfaces then known:HideSurfaces() end
	local friends = BFL:GetModule("FriendsList")
	if friends then friends:InvalidateReopenRoster() end
	RefreshAccountSurfaces()
	if BetterFriendsFrame and BetterFriendsFrame:IsShown() then
		RefreshFriendNames()
	elseif friends then
		friends:MarkNeedsRenderOnShow()
	end
end

function StreamerMode:Initialize()
	if NameMaskingUtil and CVarCallbackRegistry and CVarCallbackRegistry.RegisterCallback then
		self.maskBattleTag = MaskingEnabled("battleTagNameMasking")
		self.maskRealID = MaskingEnabled("realIDNameMasking")
		for _, name in ipairs({ "streamerMode", "streamerNameMasking", "realIDNameMasking", "battleTagNameMasking" }) do
			CVarCallbackRegistry:RegisterCallback(name, RefreshNativeNames, self)
		end
		CVarCallbackRegistry:RegisterCallback("playerBattleTagNameMasking", RefreshOwnTag, self)
	end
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

-- Both the toggle and a profile replacement can change the active policy.
function StreamerMode:RefreshPrivacy()
	self:UpdateState()
	RefreshRecentAlliesPrivacy()
	RefreshAccountSurfaces()
	local settings = BFL:GetModule("Settings")
	if settings and settings.RefreshStreamerStatus then settings:RefreshStreamerStatus() end
	local editor = BFL:GetModule("FriendTagEditor")
	if editor and editor.RefreshVisiblePreview then editor:RefreshVisiblePreview() end
	local review = BFL:GetModule("LegacySettingsReview")
	if review then
		review:QueueSample()
	end

	if BFL.ForceRefreshFriendsList then RefreshFriendNames() end
end

function StreamerMode:Toggle()
	BetterFriendlistDB.streamerModeActive = not BetterFriendlistDB.streamerModeActive
	self:RefreshPrivacy()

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
	if not friend or not (self:IsActive() or self.maskBattleTag or self.maskRealID) then return end
	local friends = BFL:GetModule("FriendsList")
	if not friends or friends:GetReadableInviteField(friend, "type") ~= "bnet" then return end
	if not self:IsActive() and not self:ShouldMaskFriend(friends:GetReadableInviteField(friend, "friendLevel")) then return end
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

	-- The header shortcut never owns the user's privacy preference.
	if BetterFriendlistDB.showStreamerModeButton == false then
		self.toggleButton:Hide()
	else
		self.toggleButton:Show()
	end

	self:UpdateAdjacentButtonAnchors()
	self:ApplyToggleButtonVisualState()
	if BFL.FrameInitializer then BFL.FrameInitializer:RefreshBattleTag(BetterFriendsFrame) end
end
