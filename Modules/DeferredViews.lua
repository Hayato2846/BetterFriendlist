local _, BFL = ...
local addon = "BetterFriendlist_DeferredViews"
local tableAddon = "BetterFriendlist_TableView"
local directoryAddon = "BetterFriendlist_DirectoryViews"
local socialViews = {
	RecruitAFriendFrame = true,
	RaidFrame = true,
	QuickJoinFrame = true,
}
BFL.SocialViewsReady = {}

if BFL.IsRAFSystemSupported then
	BFL.HasRAF = BFL.IsRAFSystemSupported()
else
	BFL.HasRAF = BFL.IsRetail and C_RecruitAFriend ~= nil
end

function BFL:LoadSocialView(key, notify)
	if not socialViews[key] then return false end
	if not self.IsMainline and key ~= "RaidFrame" then return false end
	local loaded, reason = self:LoadOnDemandAddOn("BetterFriendlist_SocialViews", notify)
	if not loaded then return false, reason end
	if not self.SocialViewsReady[key] then return false, "DEFERRED_VIEW_INCOMPLETE" end
	return true
end

function BFL:LoadDeferredViews(notify)
	local loaded, reason = self:LoadOnDemandAddOn(addon, notify)
	if not loaded then return false, reason end
	if not self.DeferredViewsReady then return false, "DEFERRED_VIEWS_INCOMPLETE" end
	return true
end

function BFL:LoadDirectoryViews(notify)
	if self.DirectoryViewsReady then return true end
	local loaded, reason = self:LoadDeferredViews(notify)
	if not loaded then return false, reason end
	loaded, reason = self:LoadOnDemandAddOn(directoryAddon, notify)
	if not loaded then return false, reason end
	if not self.DirectoryViewsReady then return false, "DIRECTORY_VIEWS_INCOMPLETE" end
	return true
end

function BFL:LoadTableView(notify)
	if not (self.IsMainline and self.HasModernScrollBox) then return end
	if not self.TableViewReady then
		local loaded, reason = self:LoadOnDemandAddOn(tableAddon, notify)
		if not loaded then return nil, reason end
		if not self.TableViewReady then return nil, "TABLE_VIEW_INCOMPLETE" end
	end
	return self:GetModule("TableView")
end

local function AttachFriendsWindowIntegrations(self, frame)
	local onboarding = self:GetModule("AppearanceOnboarding")
	if onboarding then onboarding:HookMainFrame() end
	for _, name in ipairs({ "Compat_GlobalIgnoreList", "Compat_EnhanceQoL" }) do
		local integration = self:GetModule(name)
		if integration and integration.setupDone then integration:InitializeFriendsWindow(frame) end
	end
	local elvUI = self:GetModule("ElvUISkin")
	if elvUI and elvUI:IsSkinEnabled() then elvUI:RegisterSkin() end
	local ellesmereUI = self:GetModule("EllesmereUISkin")
	if ellesmereUI and ellesmereUI.InitializeFriendsWindow then ellesmereUI:InitializeFriendsWindow(frame) end
end

local function CreateFriendsWindow(self)
	if not self:LoadDeferredViews(true) then return end
	local friendsUI = self:GetModule("FriendsUI")
	if friendsUI:IsTableActive() then self:LoadTableView(true) end
	local frame = CreateFrame("Frame", "BetterFriendsFrame", UIParent, "BFLFriendsWindowTemplate")
	self.MainFrame = frame
	if not friendsUI:IsModernActive() then
		friendsUI:EnsureLegacyHeaderControls(frame)
		friendsUI:ApplyLegacyWindowChrome(frame)
	end
	self:GetModule("FrameSettings"):InitializeFriendsWindow(frame)
	self:GetModule("FriendsList"):InitializeFriendsWindow(frame)
	friendsUI:InitializeFriendsWindow(frame)
	self:GetModule("WhoFrame"):InitializeFriendsWindow(frame)
	self:InitializeFriendsWindowControls(frame)
	self:InstallBetterFriendsFrameEscapeHandler()
	frame:HookScript("OnShow", function() self:UpdatePortraitVisibility("OnShow") end)

	AttachFriendsWindowIntegrations(self, frame)
	return frame
end

function BFL:EnsureFriendsWindow()
	if self.creatingFriendsWindow then return end
	if BetterFriendsFrame then return BetterFriendsFrame end
	if not self.IsMainline then return end

	self.creatingFriendsWindow = true
	local ok, frame = pcall(CreateFriendsWindow, self)
	self.creatingFriendsWindow = nil
	if not ok then error(frame, 0) end
	return frame
end

function BFL:EnsureBroadcastFrame()
	if not self.CanEditBattleNetBroadcast() then return end
	local frame = BetterFriendsFrame
	local header = frame and frame.FriendsTabHeader
	local account = header and header.BattlenetFrame
	if not account then return end
	if account.BroadcastFrame or not self.IsMainline then return account.BroadcastFrame end
	local broadcast = CreateFrame("Frame", nil, account, "BFLDeferredBroadcastFrameTemplate")
	account.BroadcastFrame = broadcast
	self.FrameInitializer:SetupBroadcastFrame(frame)
	if broadcast.EditBox and broadcast.EditBox.PromptText then
		broadcast.EditBox.PromptText:SetText(self.L.FRIENDS_LIST_ENTER_TEXT)
	end
	self:GetModule("FriendsUI"):OnBroadcastFrameCreated(broadcast)
	local darkTheme = self:GetModule("DarkTheme")
	local skin = self:GetModule("SkinEngine")
	if darkTheme and skin and skin.IsActive and skin:IsActive() then
		darkTheme:SkinCreatedFrame(broadcast)
	end
	local elvUI = self:GetModule("ElvUISkin")
	if elvUI and elvUI:IsSkinEnabled() then elvUI:RegisterSkin() end
	return broadcast
end

local function LoadViewCompanion(self, key)
	if socialViews[key] then
		return self:LoadSocialView(key, true)
	elseif key == "GuildFrame" then
		return self:LoadDirectoryViews(true)
	end
	return self:LoadDeferredViews(true)
end

function BFL:EnsureDeferredView(owner, key)
	if owner[key] then
		return owner[key]
	end
	if not owner:IsVisible() then
		return
	end
	if key == "RaidFrame" and InCombatLockdown and InCombatLockdown() then
		owner.BFL_RetryRaidViewAfterCombat = true
		return
	end
	local loaded, reason = LoadViewCompanion(self, key)
	if not loaded then return nil, reason end
	local view = CreateFrame("Frame", nil, owner, "BFLDeferred" .. key .. "Template")
	if key == "RaidFrame" then
		local raid = self:GetModule("RaidFrame")
		raid:InitializeMemberButtons()
		if view.NotInRaid then
			view.NotInRaid:SetText(RAID_DESCRIPTION or self.L.RAID_NOT_IN_RAID_DETAILS)
		end
	elseif key == "QuickJoinFrame" then
		self:GetModule("QuickJoin"):ApplyFriendsUIStyle()
	elseif key == "RecentAlliesFrame" then
		owner.RecentAlliesFrame = view
	elseif key == "IgnoreListWindow" then
		owner.IgnoreListWindow = view
		for _, name in ipairs({ "Compat_GlobalIgnoreList", "Compat_EnhanceQoL" }) do
			local integration = self:GetModule(name)
			if integration and integration.setupDone then integration:HookIgnoreListFrame() end
		end
	end
	local ui = self:GetModule("FriendsUI")
	if ui then
		ui:OnDeferredViewCreated(key, view)
	end
	if key == "RecruitAFriendFrame" then
		BetterRAF_OnLoad(view)
	end
	local elvUI = self:GetModule("ElvUISkin")
	if elvUI and elvUI:IsSkinEnabled() then
		elvUI:RegisterSkin()
	end
	return view
end
