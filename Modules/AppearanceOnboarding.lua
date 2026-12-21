-- Modules/AppearanceOnboarding.lua
-- One-time Retail 12.1 interface-style and theme onboarding.
-- Decides when onboarding is due. The dialog template ships in BetterFriendlist_Tools.

local _, BFL = ...
local AppearanceOnboarding = BFL:RegisterModule("AppearanceOnboarding", {})

local ONBOARDING_VERSION = 3
local STYLE_MODERN = "modern"
local STYLE_LEGACY = "legacy"
BFL.APPEARANCE_ONBOARDING_VERSION = ONBOARDING_VERSION

local function IsValidStyle(style)
	return style == "table" or style == STYLE_MODERN or style == STYLE_LEGACY
end

function AppearanceOnboarding:IsValidStyle(style)
	return IsValidStyle(style)
end

function AppearanceOnboarding:EvaluateEligibility(context)
	context = context or {}
	if context.isRetail ~= true then
		return false, "client"
	end
	if (tonumber(context.completedVersion) or 0) >= (tonumber(context.requiredVersion) or ONBOARDING_VERSION) then
		return false, "complete"
	end
	if context.sessionDeferred == true then
		return false, "deferred"
	end
	if context.playerLoggedIn ~= true then
		return false, "login"
	end
	if context.frameShown ~= true then
		return false, "frame"
	end
	if context.socialUIAvailable ~= true and context.forceModern ~= true then
		return false, "social-ui"
	end
	if context.inCombat == true then
		return false, "combat"
	end
	return true
end

function AppearanceOnboarding:IsComplete()
	local DB = BFL:GetModule("DB")
	local completedVersion = DB and DB:Get("appearanceOnboardingVersion", 0)
		or (BetterFriendlistDB and BetterFriendlistDB.appearanceOnboardingVersion)
		or 0
	return (tonumber(completedVersion) or 0) >= ONBOARDING_VERSION
end

function AppearanceOnboarding:IsSocialUIAvailable()
	local FriendsUI = BFL:GetModule("FriendsUI")
	return FriendsUI and FriendsUI.IsSocialUIAvailable and FriendsUI:IsSocialUIAvailable() == true
end

function AppearanceOnboarding:IsModernForceEnabled()
	local FriendsUI = BFL:GetModule("FriendsUI")
	return FriendsUI and FriendsUI.IsModernForceEnabled and FriendsUI:IsModernForceEnabled() == true
end

function AppearanceOnboarding:IsModernStyleAvailable()
	return self:IsSocialUIAvailable() or self:IsModernForceEnabled()
end

function AppearanceOnboarding:IsInCombat()
	return InCombatLockdown and InCombatLockdown() == true
end

function AppearanceOnboarding:GetResumeState()
	local state = BetterFriendlistDB and BetterFriendlistDB.appearanceOnboardingResume
	if type(state) ~= "table" or tonumber(state.version) ~= ONBOARDING_VERSION then
		return nil
	end
	if
		type(state.snapshot) ~= "table"
		or not IsValidStyle(state.selectedStyle)
		or type(state.selectedTheme) ~= "string"
		or state.selectedTheme == ""
	then
		return nil
	end
	return state
end

function AppearanceOnboarding:ScheduleTryShow(reason)
	if self.tryShowScheduled then
		return
	end
	self.tryShowScheduled = true
	local function Run()
		self.tryShowScheduled = nil
		self:TryShow(reason)
	end
	if C_Timer and C_Timer.After then
		C_Timer.After(0, Run)
	else
		Run()
	end
end

function AppearanceOnboarding:TryShow(reason)
	if self.active or not BetterFriendsFrame then
		return false
	end
	local DB = BFL:GetModule("DB")
	local eligible, blockedReason = self:EvaluateEligibility({
		isRetail = BFL.IsRetail == true,
		completedVersion = DB and DB:Get("appearanceOnboardingVersion", 0) or 0,
		requiredVersion = ONBOARDING_VERSION,
		sessionDeferred = self.sessionDeferred,
		playerLoggedIn = self.playerLoggedIn,
		frameShown = BetterFriendsFrame:IsShown() == true,
		socialUIAvailable = self:IsSocialUIAvailable(),
		forceModern = self:IsModernForceEnabled(),
		inCombat = self:IsInCombat(),
	})
	if not eligible then
		self.pendingShow = blockedReason == "combat" and true or nil
		return false
	end
	self.pendingShow = nil
	-- The editor or icon picker may have loaded the template before onboarding was due.
	if not BFL:GetWindow("AppearanceOnboarding") or not self.EnsureFrame or not self:EnsureFrame() then
		return false
	end
	return self:Begin(reason)
end

function AppearanceOnboarding:HookMainFrame()
	if self.mainFrameHooked or not BetterFriendsFrame then
		return
	end
	self.mainFrameHooked = true
	BetterFriendsFrame:HookScript("OnShow", function()
		self:ScheduleTryShow("friends-frame-show")
	end)
	BetterFriendsFrame:HookScript("OnHide", function()
		if self.active then
			self:Defer()
		end
	end)
end

function AppearanceOnboarding:OnModernAvailabilityChanged(reason)
	if self.active then
		self:RefreshStep()
	elseif self:IsModernStyleAvailable() then
		self:ScheduleTryShow(reason or "modern-availability")
	end
end

function AppearanceOnboarding:Initialize()
	if not BFL.IsRetail then
		return
	end
	local ThemeManager = BFL:GetModule("ThemeManager")
	-- Reload decisions describe which theme was persisted when this addon session
	-- started. Optional skin facades can become available later during module
	-- initialization, so the availability-filtered effective theme is only a
	-- fallback here.
	self.sessionLoadedTheme = ThemeManager and ThemeManager.GetStoredTheme and ThemeManager:GetStoredTheme()
		or BFL.GetEffectiveTheme and BFL:GetEffectiveTheme()
		or "blizzard"
	self:HookMainFrame()
	BFL:RegisterEventCallback("PLAYER_REGEN_ENABLED", function()
		if self.active then
			self:RefreshStep()
		end
		if self.pendingShow then
			self:ScheduleTryShow("combat-ended")
		end
	end, 90)
	BFL:RegisterEventCallback("PLAYER_REGEN_DISABLED", function()
		if self.active then
			self:RefreshStep()
		end
	end, 90)
	BFL:RegisterEventCallback("SOCIAL_UI_SYSTEM_STATUS_UPDATED", function()
		if self.active then
			self:RefreshStep()
		else
			self:ScheduleTryShow("social-ui-status")
		end
	end, 90)
	BFL:RegisterEventCallback("ADDONS_UNLOADING", function()
		if self.active and self.snapshot then
			self.active = false
			if not self.resumePending then
				self:RestoreSnapshot(true)
			end
			self.snapshot = nil
		end
	end, 5)
end

function AppearanceOnboarding:OnPlayerLogin()
	if not BFL.IsRetail then
		return
	end
	self.playerLoggedIn = true
	self:HookMainFrame()
	if self:GetResumeState() then
		local function ResumeAfterReload()
			if not BetterFriendsFrame or not BetterFriendsFrame:IsShown() then
				if _G.ShowBetterFriendsFrame then
					_G.ShowBetterFriendsFrame(1)
				elseif BetterFriendsFrame then
					BetterFriendsFrame:Show()
				end
			end
			self:ScheduleTryShow("reload-resume")
		end
		if C_Timer and C_Timer.After then
			C_Timer.After(0, ResumeAfterReload)
		else
			ResumeAfterReload()
		end
	elseif BetterFriendsFrame and BetterFriendsFrame:IsShown() then
		self:ScheduleTryShow("player-login")
	end
end

-- DevTools registers module tests when it loads; these cover the dialog, so load it.
function AppearanceOnboarding:RegisterTests()
	if BFL.IsRetail and BFL:GetWindow("AppearanceOnboarding") and self.RegisterDialogTests then
		self:RegisterDialogTests()
	end
end
