-- Settings.lua
-- Settings panel and configuration management module

local _, BFL = ...
local L = BFL.L or BFL_L

-- Register the Settings module
local Settings = BFL:RegisterModule("Settings", {})

-- Helper to get Database module
local function GetDB()
	return BFL and BFL:GetModule("DB")
end

local function SafeResetVerticalScroll(scrollFrame)
	if not scrollFrame or not scrollFrame.SetVerticalScroll then
		return false
	end
	local ok = pcall(scrollFrame.SetVerticalScroll, scrollFrame, 0)
	return ok
end

local function HasSettingsScrollOverflow(scrollFrame)
	local height = scrollFrame.BFL_SettingsContentHeight
	if height then return height - scrollFrame:GetHeight() > 0.5 end
	return scrollFrame:GetVerticalScrollRange() > 0.5
end

local function UpdateLegacySettingsScrollbar(scrollFrame)
	if not scrollFrame then return end
	if not scrollFrame.BFL_SettingsScrollInitialized then
		scrollFrame.BFL_SettingsScrollInitialized = true
		scrollFrame:EnableMouseWheel(true)
		if ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
			local bar = CreateFrame("EventFrame", nil, scrollFrame:GetParent(), "MinimalScrollBar")
			bar:SetPoint("TOPLEFT", scrollFrame, "TOPRIGHT", 5, 0)
			bar:SetPoint("BOTTOMLEFT", scrollFrame, "BOTTOMRIGHT", 5, 0)
			bar:SetHideIfUnscrollable(true)
			scrollFrame.ScrollBar = bar
			local style = BFL:GetModule("ScrollbarStyle")
			if style then style:Register(bar, scrollFrame:GetParent()) end
			ScrollUtil.InitScrollFrameWithScrollBar(scrollFrame, bar)
			scrollFrame:GetScript("OnScrollRangeChanged")(scrollFrame, 0, scrollFrame:GetVerticalScrollRange())
			scrollFrame:HookScript("OnScrollRangeChanged", function(frame)
				bar:SetShown(HasSettingsScrollOverflow(frame))
			end)
			bar:HookScript("OnShow", function()
				if not HasSettingsScrollOverflow(scrollFrame) then bar:Hide() end
			end)
		else
			scrollFrame:SetScript("OnMouseWheel", function(frame, delta)
				frame:SetVerticalScroll(math.max(0, math.min(frame:GetVerticalScrollRange(), frame:GetVerticalScroll() - 30 * delta)))
			end)
		end
	end
	if scrollFrame.ScrollBar then
		scrollFrame.ScrollBar:SetShown(HasSettingsScrollOverflow(scrollFrame))
	end
	local scrolling = BFL:GetModule("SettingsScroll")
	if scrolling then scrolling:Register(scrollFrame) end
end

function Settings:UpdateLegacySettingsScrollbar(scrollFrame)
	UpdateLegacySettingsScrollbar(scrollFrame)
end

function Settings:CreateSettingsScrollFrame(parent)
	local scrollFrame = CreateFrame("ScrollFrame", nil, parent)
	UpdateLegacySettingsScrollbar(scrollFrame)
	return scrollFrame
end

-- PUBLIC API
--------------------------------------------------------------------------

-- Compatibility for older internal links and imported beta opt-ins.
function Settings:IsSettingsCenterEnabled()
	return false
end

function Settings:ShowSettingsCenter()
	self:ShowLegacy()
	return true
end

-- All entry points use the redesigned standard Settings.
function Settings:Show()
	self:ShowLegacy()
end

local redesignHintResetForReload = false

function Settings:ResetRedesignHintForReload()
	local db = GetDB()
	if not db then return end

	redesignHintResetForReload = true
	db:Set("settingsRedesignHintSeen", false)
	local hints = BFL:GetModule("FeatureHints")
	if hints then hints:Hide("settings.redesign") end
end

function Settings:ShowRedesignHint()
	local db = GetDB()
	local friendsFrame = _G.BetterFriendsFrame
	if redesignHintResetForReload or not db or not friendsFrame or not friendsFrame:IsVisible() then return false end
	local onboarding = BFL:GetModule("AppearanceOnboarding")
	if db:Get("settingsRedesignHintSeen", false) or (InCombatLockdown and InCombatLockdown())
		or (onboarding and onboarding.active) then return false end

	local hints = BFL:GetInteractionModule("FeatureHints")
	if not hints then return false end
	local shown = hints:Show({
		id = "settings.redesign",
		title = L.SETTINGS_REDESIGN_HINT_TITLE,
		anchor = friendsFrame,
		entries = {
			{
				text = L.SETTINGS_REDESIGN_HINT_BODY,
				actionText = L.BROKER_ACTION_SETTINGS,
				onClick = function() self:ShowLegacy() end,
			},
		},
	})
	if shown then db:Set("settingsRedesignHintSeen", true) end
	return shown
end

function Settings:OnPlayerLogin()
	local db = GetDB()
	local friendsFrame = _G.BetterFriendsFrame
	if not db or not friendsFrame or db:Get("settingsRedesignHintSeen", false) then return end

	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	local function TryShow()
		if db:Get("settingsRedesignHintSeen", false) or self:ShowRedesignHint() then
			events:UnregisterAllEvents()
		end
	end

	local function ScheduleTryShow()
		if friendsFrame:IsVisible() and not db:Get("settingsRedesignHintSeen", false) then
			-- Wait for the friends window to finish laying out.
			C_Timer.After(0, TryShow)
		end
	end
	friendsFrame:HookScript("OnShow", ScheduleTryShow)
	events:SetScript("OnEvent", ScheduleTryShow)
	ScheduleTryShow()
end

function Settings:ShowLegacy(categoryID, focusSection)
	local frameSettings = BFL:GetModule("FrameSettings")
	if not BetterFriendsFrame and BFL.EnsureFriendsWindow and frameSettings and not frameSettings:IsSettingsWindowDetached() then
		BFL:EnsureFriendsWindow()
	end
	local review = self:LoadReview()
	if self.ShowLoadedSettings then
		self:ShowLoadedSettings(review, categoryID, focusSection)
	end
end

function Settings:ShowLegacyReview(anchor)
	self:ShowLegacy(nil, anchor)
end

function Settings:Hide()
	self:HideLegacyWindow()
end

function Settings:RefreshGroupList()
	self:RefreshGroupsTab()
end

function Settings:ShowChangelog()
	self:ShowLegacy()
	local review = BFL:GetModule("LegacySettingsReview")
	if review and review.active then
		review:Focus(review.home.releaseTitle)
	end
end

-- EXPORT / IMPORT SYSTEM
--------------------------------------------------------------------------

-- The dialogs and the profile codec share the Settings companion.
function Settings:ExportSettings()
	if not self.ProfileTransfer then BFL:LoadOnDemandAddOn(BFL.OPTIONS_ADDON) end
	if not self.ProfileTransfer then return nil, L.ERROR_MODULES_NOT_LOADED end
	return self.ProfileTransfer.ExportSettings(self)
end

function Settings:ImportSettings(importString)
	if not self.ProfileTransfer then BFL:LoadOnDemandAddOn(BFL.OPTIONS_ADDON) end
	if not self.ProfileTransfer then return false, L.ERROR_MODULES_NOT_LOADED end
	return self.ProfileTransfer.ImportSettings(self, importString)
end

-- Show export dialog with scrollable text
function Settings:ShowExportDialog()
	local exportString, err = self:ExportSettings()

	if not exportString then
		BFL:DebugPrint("Export failed:", err or "Unknown error")
		return
	end

	-- Create or reuse export frame
	if not self.exportFrame then
		self:CreateExportFrame()
	end

	if not self.exportFrame then return end

	-- Set text and show
	self.exportFrame:Show()
	self.exportFrame.pasteBuffer:SetText(exportString)
	self.exportFrame.scrollFrame.editBox:HighlightText()
	self.exportFrame.scrollFrame.editBox:SetFocus()

	BFL:DebugPrint("Export complete! Copy the text from the dialog.")
end

-- Show import dialog
function Settings:ShowImportDialog()
	-- Create or reuse import frame
	if not self.importFrame then
		self:CreateImportFrame()
	end

	if not self.importFrame then return end

	self.importFrame:ResetPreview()
	self.importFrame:Show()
	self.importFrame.pasteBuffer:SetText("")
	self.importFrame.scrollFrame.editBox:SetFocus()
end

function Settings:CreateExportFrame()
	if not self.ProfileDialogFrames then BFL:LoadOnDemandAddOn(BFL.OPTIONS_ADDON) end
	if self.ProfileDialogFrames then self.ProfileDialogFrames.CreateExportFrame(self) end
end

function Settings:CreateImportFrame()
	if not self.ProfileDialogFrames then BFL:LoadOnDemandAddOn(BFL.OPTIONS_ADDON) end
	if self.ProfileDialogFrames then self.ProfileDialogFrames.CreateImportFrame(self) end
end

--------------------------------------------------------------------------
-- CALLBACK FUNCTIONS (Called from Settings.lua wrapper)
--------------------------------------------------------------------------

-- Callback for CompactMode checkbox
function Settings:OnCompactModeChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("compactMode", checked)

	-- CRITICAL: Force full display refresh to recalculate button heights
	BFL:ForceRefreshFriendsList()
end

function Settings:OnSettingsSmoothScrollingChanged(checked)
	local DB = GetDB()
	if not DB then return end
	DB:Set("enableSettingsSmoothScrolling", checked == true)
	BFL:GetModule("SettingsScroll"):Refresh()
end

function Settings:OnSmoothScrollingChanged(checked)
	local DB = GetDB()
	if not DB or not BFL.IsMainline then return end
	DB:Set("enableSmoothScrolling", checked == true)
	local FriendsList = BFL:GetModule("FriendsList")
	if FriendsList and FriendsList.ApplyScrollInterpolation then FriendsList:ApplyScrollInterpolation() end
end

-- Callback for ShowBlizzardOption checkbox
function Settings:InvalidatePendingBlizzardOptionConfirmation()
	self.blizzardOptionConfirmationGeneration = (self.blizzardOptionConfirmationGeneration or 0) + 1
	if type(StaticPopup_Hide) == "function" then
		StaticPopup_Hide("BETTERFRIENDLIST_BLIZZARD_DIAGNOSTICS_CONFIRM")
	end
end

function Settings:OnShowBlizzardOptionChanged(checked, reportToChat)
	local DB = GetDB()
	if not DB then return false end
	self:InvalidatePendingBlizzardOptionConfirmation()
	local generation, profile = self.blizzardOptionConfirmationGeneration, BetterFriendlistDB
	local function RefreshControls()
		self:RefreshAdvancedTab()
	end
	local function Apply(enabled)
		DB:Set("showBlizzardOption", enabled)
		BFL:ForceRefreshFriendsList()
		RefreshControls()
		if reportToChat and DEFAULT_CHAT_FRAME then
			DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00BetterFriendlist:|r "
				.. (enabled and L.CORE_SHOW_BLIZZARD_ENABLED or L.CORE_SHOW_BLIZZARD_DISABLED))
		end
	end
	if checked ~= true then
		Apply(false)
		return true
	end
	if DB:Get("showBlizzardOption", false) == true then
		RefreshControls()
		return true
	end
	-- Rebuild the clicked checkbox from the still-disabled saved value. Only
	-- accepting the warning may commit activation, including slash entrypoints.
	RefreshControls()
	StaticPopupDialogs["BETTERFRIENDLIST_BLIZZARD_DIAGNOSTICS_CONFIRM"] = {
		text = L.DIALOG_SHOW_BLIZZARD_WARNING,
		button1 = L.DIALOG_SHOW_BLIZZARD_ACCEPT,
		button2 = CANCEL,
		OnAccept = function()
			if self.blizzardOptionConfirmationGeneration ~= generation or BetterFriendlistDB ~= profile then return end
			Apply(true)
		end,
		OnCancel = RefreshControls,
		timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
	}
	StaticPopup_Show("BETTERFRIENDLIST_BLIZZARD_DIAGNOSTICS_CONFIRM")
	return false
end

-- Callback for ColorClassNames checkbox
function Settings:OnColorClassNamesChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("colorClassNames", checked)

	-- Force full display refresh for immediate update
	BFL:ForceRefreshFriendsList()
end

-- Callback for HideEmptyGroups checkbox
function Settings:OnHideEmptyGroupsChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("hideEmptyGroups", checked)

	-- Affects which groups are shown - needs display list rebuild
	BFL:ForceRefreshFriendsList()
end

-- Show Faction Icons toggle
function Settings:OnShowFactionIconsChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("showFactionIcons", checked)

	-- Display-only change - re-render existing data
	BFL:ForceRefreshFriendsList()
end

-- Show Realm Name toggle
function Settings:OnShowRealmNameChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("showRealmName", checked)

	-- Display-only change - re-render existing data
	BFL:ForceRefreshFriendsList()
end

-- Show Favorites Group toggle
function Settings:OnShowFavoritesGroupChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("showFavoritesGroup", checked)

	-- Affects which groups are shown - needs display list rebuild
	BFL:ForceRefreshFriendsList()
end

-- Gray Other Faction toggle
function Settings:OnGrayOtherFactionChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("grayOtherFaction", checked)

	-- Display-only change - re-render existing data
	BFL:ForceRefreshFriendsList()
end

-- Show Mobile as AFK toggle
function Settings:OnShowMobileAsAFKChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("showMobileAsAFK", checked)

	-- Display-only change - re-render existing data
	BFL:ForceRefreshFriendsList()
end

-- NEW: Treat Mobile as Offline toggle (Feature Request)
function Settings:OnTreatMobileAsOfflineChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("treatMobileAsOffline", checked)

	-- IMPORTANT: This option affects data LOADING (not just display)
	-- Must force full data reload from API, not just display update
	-- UpdateFriendsList() re-reads all friends from C_BattleNet API
	-- where treatMobileAsOffline logic is applied during data processing
	local FriendsList = BFL and BFL:GetModule("FriendsList")
	if FriendsList and FriendsList.UpdateFriendsList then
		FriendsList:UpdateFriendsList()
	end
end

-- Hide Max Level toggle
function Settings:OnHideMaxLevelChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("hideMaxLevel", checked)

	-- Display-only change - re-render existing data
	BFL:ForceRefreshFriendsList()
end

-- Accordion Groups toggle
function Settings:OnAccordionGroupsChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("accordionGroups", checked)

	-- Collapse all groups to ensure clean state (Requested by User)
	local Groups = BFL:GetModule("Groups")
	if Groups then
		if Groups.SetSmartGroupsCollapsed then Groups:SetSmartGroupsCollapsed(true) end
		for groupId in pairs(Groups:GetAll()) do
			Groups:SetCollapsed(groupId, true, true)
		end
	end

	-- Display-only change - re-render existing data
	BFL:ForceRefreshFriendsList()
end

-- Use UI Panel System toggle
function Settings:OnUseUIPanelSystemChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	-- Save the pending state temporarily
	DB.pendingUIPanelSystemChange = checked

	-- Show confirmation dialog
	BFL.ShowInteractionPopup("BFL_CONFIRM_UI_PANEL_RELOAD")
end

-- Friend list whisper click toggle
function Settings:OnFriendListClickWhisperEnabledChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("friendListClickWhisperEnabled", checked and true or false)
	self:RefreshGeneralTab()
end

-- Friend list whisper click mode
function Settings:OnFriendListClickWhisperModeChanged(mode)
	local DB = GetDB()
	if not DB then
		return
	end

	if mode ~= "single" and mode ~= "double" then
		mode = "double"
	end

	DB:Set("friendListClickWhisperMode", mode)
end

-- Simple Mode Toggle
function Settings:OnSimpleModeChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("simpleMode", checked)
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() then
		if FriendsUI.RefreshModernConfigurationLayout then
			FriendsUI:RefreshModernConfigurationLayout("simple-mode")
		end
		if BFL.ForceRefreshFriendsList then
			BFL:ForceRefreshFriendsList()
		end
		self:RefreshThemeTab()
		return
	end

	-- Reset top tab to Friends when deactivating Simple Mode
	-- Without this, a stale activeTopTab (e.g. Recent Allies) causes ShowBottomTab
	-- to skip showing ScrollFrame, which breaks hook-driven layout updates
	if not checked and not BFL.IsClassic and BetterFriendsFrame_ShowTab then
		BetterFriendsFrame_ShowTab(1)
	end

	-- Update Main Frame Layout (Show/Hide Tabs) FIRST
	-- This ensures the Frame is on Tab 1 (Friends) and contexts like ScrollFrame visibility are established
	-- BEFORE we try to calculate SearchBox visibility/parenting.
	if BetterFriendsFrame_ShowBottomTab then
		BetterFriendsFrame_ShowBottomTab(1)
	end

	-- Refresh Friends List Layout immediately
	-- Force UpdateScrollBoxExtent explicitly for instant UI feedback (SearchBox position)
	local FriendsList = BFL:GetModule("FriendsList")
	if FriendsList and FriendsList.UpdateScrollBoxExtent then
		FriendsList:UpdateScrollBoxExtent()
		-- Double-tap: Update again on next frame to catch any layout resolution issues (SearchBox)
		C_Timer.After(0.01, function()
			if FriendsList and FriendsList.UpdateScrollBoxExtent then
				FriendsList:UpdateScrollBoxExtent()
			end
			if BFL.UpdatePortraitVisibility then
				BFL:UpdatePortraitVisibility("SettingsToggleDeferred")
			end
		end)
	end

	if BFL.ForceRefreshFriendsList then
		BFL:ForceRefreshFriendsList()
	end

	-- Update Portrait Visibility immediately
	if BFL.UpdatePortraitVisibility then
		BFL:UpdatePortraitVisibility("SettingsToggle")
	end
	self:RefreshThemeTab()
end

function Settings:OnSimpleModeShowSearchChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("simpleModeShowSearch", checked and true or false)
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if
		FriendsUI
		and FriendsUI.IsModernActive
		and FriendsUI:IsModernActive()
		and FriendsUI.RefreshModernConfigurationLayout
	then
		FriendsUI:RefreshModernConfigurationLayout("simple-mode-search")
	end
	if BFL.ForceRefreshFriendsList then
		BFL:ForceRefreshFriendsList()
	end
end

-- Legacy code (no longer used for Simple Mode)
--[[ function Settings:OnUseUIPanelSystemChanged_OLD(checked)
	local DB = GetDB()
	if not DB then return end
	
	DB:Set("useUIPanelSystem", checked)
	
	-- Apply immediately if frame is shown (only out of combat)
	if BetterFriendsFrame and BetterFriendsFrame:IsShown() and not InCombatLockdown() then
		if checked then
			-- Configure attributes and switch to ShowUIPanel
			if _G.ConfigureUIPanelAttributes then
				_G.ConfigureUIPanelAttributes(true)
			end
			BetterFriendsFrame:Hide()
			ShowUIPanel(BetterFriendsFrame)
			BFL:DebugPrint("Switched to UI Panel System")
		else
			-- Disable attributes and switch to direct Show/Hide
			-- CRITICAL: Use HideUIPanel first to properly unregister from UI Panel system
			if UIPanelWindows["BetterFriendsFrame"] then
				HideUIPanel(BetterFriendsFrame)
			else
				BetterFriendsFrame:Hide()
			end
			
			-- Now disable attributes (this removes from UIPanelWindows)
			if _G.ConfigureUIPanelAttributes then
				_G.ConfigureUIPanelAttributes(false)
			end
			
			-- Reopen with normal Show() (no longer a UIPanel)
			BetterFriendsFrame:Show()
			BFL:DebugPrint("Switched to direct Show/Hide")
		end
	elseif InCombatLockdown() then
		BFL:DebugPrint("Setting saved - will apply after combat ends")
	end
end
--]]

-- Enable Guild Tab toggle (all versions)
function Settings:OnGuildFilterModeChanged(mode)
	local DB = GetDB()
	if not DB then return end
	DB:Set("guildTabFilterMode", mode)
	local GuildFrame = BFL:GetModule("GuildFrame")
	if GuildFrame and GuildFrame.SetFilter then GuildFrame:SetFilter(mode) end
end

function Settings:OnGuildSortModeChanged(mode)
	local DB = GetDB()
	if not DB then return end
	DB:Set("guildTabSortMode", mode)
	local GuildFrame = BFL:GetModule("GuildFrame")
	if GuildFrame and GuildFrame.SetSort then GuildFrame:SetSort(mode, true) end
end

function Settings:OnShowStreamerModeButtonChanged(checked)
	local DB = GetDB()
	if not DB then return end
	DB:Set("showStreamerModeButton", checked == true)
	local StreamerMode = BFL:GetModule("StreamerMode")
	if StreamerMode then StreamerMode:UpdateState() end
end

function Settings:OnStreamerModeHeaderTextChanged(text)
	local DB = GetDB()
	if not DB then return end
	DB:Set("streamerModeHeaderText", text)
	local StreamerMode = BFL:GetModule("StreamerMode")
	if StreamerMode then StreamerMode:UpdateState() end
end

function Settings:OnEnableGuildTabChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("enableGuildTab", checked and true or false)
	self:RefreshGuildTabVisibility()
	self:RefreshGuildTab()
end

function Settings:RefreshGuildTabVisibility()
	local showGuildTab = BFL.IsGuildTabEnabled and BFL:IsGuildTabEnabled()

	if not BetterFriendsFrame then return end

	if BFL.IsClassic then
		-- Classic: Tab 3 = Guild, Tab 4 = Raid
		if BetterFriendsFrame.BottomTab3 then
			if showGuildTab then
				BetterFriendsFrame.BottomTab3:Show()
				local L = BFL.L
				BetterFriendsFrame.BottomTab3:SetText(L and L.GUILD_TAB_TITLE or GUILD or "Guild")
				BetterFriendsFrame.BottomTab3:SetScript("OnClick", function(self)
					PanelTemplates_Tab_OnClick(self, BetterFriendsFrame)
					BetterFriendsFrame_ShowBottomTab(3)
					PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
				end)
			else
				BetterFriendsFrame.BottomTab3:Hide()
				-- If currently on guild tab, switch to Friends
				if (BetterFriendsFrame.selectedTab or 1) == 3 then
					PanelTemplates_SetTab(BetterFriendsFrame, 1)
					BetterFriendsFrame_ShowBottomTab(1)
				end
			end
		end
		-- Reposition Raid tab
		if BetterFriendsFrame.BottomTab4 then
			BetterFriendsFrame.BottomTab4:ClearAllPoints()
			if showGuildTab then
				BetterFriendsFrame.BottomTab4:SetPoint("LEFT", BetterFriendsFrame.BottomTab3, "RIGHT", -15, 0)
			else
				BetterFriendsFrame.BottomTab4:SetPoint("LEFT", BetterFriendsFrame.BottomTab2, "RIGHT", -15, 0)
			end
		end
	else
		-- Retail: Guild is Top Tab 4 in FriendsTabHeader
		local header = BetterFriendsFrame.FriendsTabHeader
		local tab4 = header and header.Tab4
		if tab4 then
			if showGuildTab then
				tab4:Show()
				PanelTemplates_SetNumTabs(header, 4)
				PanelTemplates_UpdateTabs(header)
			else
				tab4:Hide()
				PanelTemplates_SetNumTabs(header, 3)
				PanelTemplates_UpdateTabs(header)
				-- If currently on guild top tab, switch to Friends top tab
				local activeTopTab = PanelTemplates_GetSelectedTab(header) or 1
				if activeTopTab == 4 then
					PanelTemplates_SetTab(header, 1)
					BetterFriendsFrame_ShowTab(1)
				end
			end
		end
	end

	-- Recalculate tab layout after visibility change
	if BFL.ApplyTabFonts then
		BFL:ApplyTabFonts()
	end

	local GuildFrame = BFL:GetModule("GuildFrame")
	if GuildFrame and GuildFrame.OnGuildTabSettingChanged then
		GuildFrame:OnGuildTabSettingChanged()
	end
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI then
		if FriendsUI.IsModernActive and FriendsUI:IsModernActive() then
			if FriendsUI.RefreshNavigation then
				FriendsUI:RefreshNavigation()
			end
		elseif FriendsUI.RestoreLegacyTabs then
			FriendsUI:RestoreLegacyTabs(false)
		end
	end
end

-- Classic: Hide Guild Tab toggle
function Settings:OnHideGuildTabChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("hideGuildTab", checked)

	-- Toggle Guild Tab visibility and reposition Raid tab immediately
	if BetterFriendsFrame and BetterFriendsFrame.BottomTab3 then
		if checked then
			BetterFriendsFrame.BottomTab3:Hide()
			-- Reposition Raid tab (Tab 4) next to WHO tab (Tab 2)
			if BetterFriendsFrame.BottomTab4 then
				BetterFriendsFrame.BottomTab4:ClearAllPoints()
				BetterFriendsFrame.BottomTab4:SetPoint("LEFT", BetterFriendsFrame.BottomTab2, "RIGHT", -15, 0)
			end
		else
			BetterFriendsFrame.BottomTab3:Show()
			-- Restore Guild tab text and click handler
			local L = BFL.L
			BetterFriendsFrame.BottomTab3:SetText(L and L.GUILD_TAB_TITLE or GUILD or "Guild")
			BetterFriendsFrame.BottomTab3:SetScript("OnClick", function(self)
				PanelTemplates_Tab_OnClick(self, BetterFriendsFrame)
				BetterFriendsFrame_ShowBottomTab(3)
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			end)
			-- Reposition Raid tab (Tab 4) next to Guild tab (Tab 3)
			if BetterFriendsFrame.BottomTab4 then
				BetterFriendsFrame.BottomTab4:ClearAllPoints()
				BetterFriendsFrame.BottomTab4:SetPoint("LEFT", BetterFriendsFrame.BottomTab3, "RIGHT", -15, 0)
			end
		end
	end
end

-- NEW: Enable In-Game Group toggle (Feature Request)
function Settings:OnEnableInGameGroupChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("enableInGameGroup", checked)

	-- Affects group structure - needs full refresh
	BFL:ForceRefreshFriendsList()

	-- Refresh settings to show/hide sub-option
	self:RefreshGeneralTab()
end

-- NEW: In-Game Group Mode (Feature Request)
function Settings:OnInGameGroupModeChanged(value)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("inGameGroupMode", value)

	-- Affects group structure - needs full refresh
	BFL:ForceRefreshFriendsList()
end

-- Enable Recently Added Group toggle
function Settings:OnEnableRecentlyAddedGroupChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("enableRecentlyAddedGroup", checked)

	-- Notify the module about the state change
	local RecentlyAddedModule = BFL:GetModule("RecentlyAdded")
	if RecentlyAddedModule then
		RecentlyAddedModule:ResetTracking()
	end

	-- Affects group structure - needs full refresh
	BFL:ForceRefreshFriendsList()

	-- Refresh settings to show/hide sub-options
	self:RefreshGeneralTab()
end

-- Recently Added Duration Unit changed
function Settings:OnRecentlyAddedDurationUnitChanged(value)
	local DB = GetDB()
	if not DB then
		return
	end

	DB:Set("recentlyAddedDurationUnit", value)

	-- Duration change affects membership - needs full refresh
	BFL:ForceRefreshFriendsList()
end

-- Recently Added Duration Value changed
function Settings:OnRecentlyAddedDurationValueChanged(value)
	local DB = GetDB()
	if not DB then
		return
	end

	local num = tonumber(value)
	if not num or num < 1 then
		num = 1
	end
	num = math.floor(num)

	DB:Set("recentlyAddedDurationValue", num)

	-- Duration change affects membership - needs full refresh
	BFL:ForceRefreshFriendsList()
end

--------------------------------------------------------------------------
-- NEW: TAB REFRESH FUNCTIONS
--------------------------------------------------------------------------

-- Theme setting callbacks
local function IsDarkSkinThemeValue(theme)
	return theme == "dark" or theme == "custom" or theme == "atrocity" or theme == "msuf"
end

local function ApplyThemeSettingsChanged(reason)
	local ThemeManager = BFL:GetModule("ThemeManager")
	if ThemeManager and ThemeManager.ApplyCurrentTheme then
		ThemeManager:ApplyCurrentTheme(reason or "theme-settings")
	end
end

function Settings:OnHideThemeAvatarChanged(checked)
	local DB = GetDB()
	if not DB then return end
	DB:Set("hideThemeAvatar", checked == true)
	ApplyThemeSettingsChanged("theme-avatar")
	self:RefreshThemeTab()
end

function Settings:OnThemeChanged(theme)
	local DB = GetDB()
	if not DB then
		return
	end

	local ThemeManager = BFL:GetModule("ThemeManager")
	local validTheme = ThemeManager and ThemeManager.IsValidTheme and ThemeManager:IsValidTheme(theme)
	if not validTheme then
		theme = "blizzard"
	end
	-- Dark and Custom are standard theme values.
	-- They remain selectable even when Beta Features are disabled.
	-- Only unavailable addon-backed themes fall back to Blizzard.
	if ThemeManager and ThemeManager.IsThemeAvailable and not ThemeManager:IsThemeAvailable(theme) then
		if theme == "msuf" then return end
		theme = "blizzard"
	end
	if
		theme == "ellesmereui"
		and (not BFL.IsEllesmereUIAvailable or not BFL:IsEllesmereUIAvailable())
	then
		theme = "blizzard"
	end

	local oldPreferredTheme = ThemeManager and ThemeManager:GetPreferredTheme() or DB:Get("theme", "blizzard")
	local oldEffectiveTheme = BFL.GetEffectiveTheme and BFL:GetEffectiveTheme() or oldPreferredTheme
	if ThemeManager and (theme == "msuf" or oldPreferredTheme == "msuf") then
		if theme ~= oldPreferredTheme then
			ThemeManager:ShowReloadDialog({
				onReloadAccepted = function() ThemeManager:StoreTheme(theme) end,
			})
		end
		return
	end
	if ThemeManager then
		ThemeManager:StoreTheme(theme)
	else
		DB:Set("theme", theme)
		DB:Set("enableElvUISkin", theme == "elvui")
		DB:Set("themeManuallySelected", true)
	end

	local requiresReload = ThemeManager
		and ThemeManager.ThemeSelectionRequiresReload
		and ThemeManager:ThemeSelectionRequiresReload(oldEffectiveTheme, theme)
	if requiresReload then
		if IsDarkSkinThemeValue(oldEffectiveTheme) then
			local DarkTheme = BFL:GetModule("DarkTheme")
			if DarkTheme and DarkTheme.Remove then
				DarkTheme:Remove("settings-external-theme")
			end
		end
		if ThemeManager and ThemeManager.ShowReloadDialog then
			ThemeManager:ShowReloadDialog()
		end
		return
	end

	if ThemeManager and ThemeManager.ApplyCurrentTheme then
		ThemeManager:ApplyCurrentTheme("settings")
	end
	self:RefreshThemeTab()
end

function Settings:OnLegacyElvUISkinChanged(checked)
	local DB = GetDB()
	if not DB then
		return
	end

	local oldStoredTheme = DB:Get("theme", "blizzard")
	local oldEffectiveTheme = BFL.GetEffectiveTheme and BFL:GetEffectiveTheme() or oldStoredTheme
	local enabled = checked == true
	DB:Set("enableElvUISkin", enabled)
	DB:Set("theme", enabled and "elvui" or "blizzard")
	DB:Set("themeManuallySelected", true)

	local ThemeManager = BFL:GetModule("ThemeManager")
	if oldEffectiveTheme == "elvui" or enabled then
		if ThemeManager and ThemeManager.ShowReloadDialog then
			ThemeManager:ShowReloadDialog()
		end
	elseif ThemeManager and ThemeManager.ApplyCurrentTheme then
		ThemeManager:ApplyCurrentTheme("legacy-elvui-setting")
	end
end

function Settings:InvalidatePendingNoteSyncConfirmation()
	self.noteSyncSettingGeneration = (self.noteSyncSettingGeneration or 0) + 1
	if type(StaticPopup_Hide) == "function" then
		StaticPopup_Hide("BETTERFRIENDLIST_SYNC_GROUPS_CONFIRM")
		StaticPopup_Hide("BETTERFRIENDLIST_SYNC_GROUPS_DISABLE")
	end
end

function Settings:OnSyncGroupsToNoteChanged(enabled)
	local NoteSync = BFL:GetModule("NoteSync")
	if not (NoteSync and NoteSync.SetEnabled) then return end
	self:InvalidatePendingNoteSyncConfirmation()
	local generation, workVersion = self.noteSyncSettingGeneration, NoteSync.workVersion
	local function IsCurrentRequest()
		return Settings.noteSyncSettingGeneration == generation and NoteSync.workVersion == workVersion
	end
	local function RefreshControls()
		Settings:RefreshAdvancedTab()
	end
	if enabled == true then
		StaticPopupDialogs["BETTERFRIENDLIST_SYNC_GROUPS_CONFIRM"] = {
			text = L.DIALOG_SYNC_GROUPS_CONFIRM_TEXT,
			button1 = L.DIALOG_SYNC_GROUPS_CONFIRM_BTN1,
			button2 = L.DIALOG_SYNC_GROUPS_CONFIRM_BTN2,
			OnAccept = function()
				if not IsCurrentRequest() then return end
				NoteSync:SetEnabled(true)
				RefreshControls()
			end,
			OnCancel = RefreshControls,
			timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		}
		StaticPopup_Show("BETTERFRIENDLIST_SYNC_GROUPS_CONFIRM")
	else
		NoteSync:SetEnabled(false)
		workVersion = NoteSync.workVersion
		RefreshControls()
		StaticPopupDialogs["BETTERFRIENDLIST_SYNC_GROUPS_DISABLE"] = {
			text = L.DIALOG_SYNC_GROUPS_DISABLE_TEXT,
			button1 = L.DIALOG_SYNC_GROUPS_DISABLE_BTN1,
			button2 = L.DIALOG_SYNC_GROUPS_DISABLE_BTN2,
			OnAccept = function()
				if not IsCurrentRequest() then return end
				local Wizard = BFL:GetWindow("NoteCleanupWizard")
				if Wizard then Wizard:Show() end
			end,
			timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		}
		StaticPopup_Show("BETTERFRIENDLIST_SYNC_GROUPS_DISABLE")
	end
end

-- The tab builders live in BetterFriendlist_Settings. Until it loads no tab or
-- filter editor exists, so refreshing or clearing them has nothing to do.
local function NoOp() end
for _, method in ipairs({
	"ClearFilterSortPreview",
	"HideLegacyWindow",
	"RefreshCategoryVisualState",
	"RefreshGlobalSyncAvailability",
	"RefreshVisibleWindowAnchor",
	"HideFilterSortEditorPanel",
	"RefreshAdvancedTab",
	"RefreshFriendTagsTab",
	"RefreshGeneralTab",
	"RefreshGlobalSyncTab",
	"RefreshGroupsTab",
	"RefreshGuildTab",
	"RefreshThemeTab",
}) do
	Settings[method] = NoOp
end

-- File locals shared with the tab builders in BetterFriendlist_Settings.
Settings.internals = {
	ApplyThemeSettingsChanged = ApplyThemeSettingsChanged,
	IsDarkSkinThemeValue = IsDarkSkinThemeValue,
	SafeResetVerticalScroll = SafeResetVerticalScroll,
}

function Settings:LoadReview()
	local review = BFL:GetModule("LegacySettingsReview")
	if not (review and review.Open) then
		local loaded, reason = BFL:LoadOnDemandAddOn(BFL.OPTIONS_ADDON, true)
		if not loaded then return nil, reason end
		review = BFL:GetModule("LegacySettingsReview")
	end
	if review and review.Open then return review end
end

return Settings
