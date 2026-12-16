--[[
	RaidFrameCallbacks.lua
	
	UI Glue Layer for Raid Frame
	XML Callbacks and thin wrappers for RaidFrame module
	
	This file contains ONLY the UI callback functions that are called from XML.
	All business logic is in Modules/RaidFrame.lua
]]

local addonName, BFL = ...

-- Import localized strings
local L = BFL.L

-- Import UI constants
local UI = BFL.UI.CONSTANTS

-- ========================================
-- STORY MODE DETECTION (Fix #43)
-- ========================================
-- Uses Blizzard's official DifficultyUtil.InStoryRaid() API
-- See Interface/AddOns/Blizzard_FrameXMLUtil/DifficultyUtil.lua
-- DifficultyUtil.ID.RaidStory = 220 is the official Story Raid difficulty ID

-- Check if player is in a Story Mode instance (not a real raid)
-- This is a fallback check for RaidFrame content display
-- Primary check is in BetterFriendlist.lua where the tab is disabled
local function IsInStoryModeRaid()
	-- Guard for Classic (no DifficultyUtil) and missing API
	if BFL.IsClassic then
		return false
	end
	if DifficultyUtil and DifficultyUtil.InStoryRaid then
		return DifficultyUtil.InStoryRaid()
	end
	-- Fallback: Manual check for Story Raid difficulty ID (220)
	local _, _, difficultyID = GetInstanceInfo()
	return difficultyID == 220
end

-- ========================================
-- MULTI-SELECT STATE (Phase 8.2)
-- ========================================

-- Global state for multi-selection
BetterRaidFrame_SelectedPlayers = {}

-- Helper: Get RaidFrame module
local function GetRaidFrame()
	return BFL:GetModule("RaidFrame")
end

local function IsPendingRaidRosterName(name)
	return BFL and BFL.IsPendingRaidRosterName and BFL:IsPendingRaidRosterName(name)
end

local function GetSafeRaidRosterName(raidIndex)
	local name = GetRaidRosterInfo(raidIndex)
	if IsPendingRaidRosterName(name) then
		return UNKNOWN or "Unknown"
	end
	return name
end

-- ========================================
-- MULTI-SELECT HELPER FUNCTIONS (Phase 8.2)
-- ========================================

local function IsPlayerSelected(raidIndex)
	for i, playerData in ipairs(BetterRaidFrame_SelectedPlayers) do
		if playerData.raidIndex == raidIndex then
			return true, i
		end
	end
	return false
end

local function ClearAllSelections()
	local RaidFrame = GetRaidFrame()
	if not RaidFrame then
		return
	end

	-- Clear visual highlights
	for _, playerData in ipairs(BetterRaidFrame_SelectedPlayers) do
		RaidFrame:SetButtonSelectionHighlight(playerData.raidIndex, false)
	end

	-- Clear state
	BetterRaidFrame_SelectedPlayers = {}
end

local function TogglePlayerSelection(button)
	if not button.unit or not button.name or not button.groupIndex then
		return
	end
	if button.pendingName or IsPendingRaidRosterName(button.name) then
		return
	end

	local raidIndex = tonumber(string.match(button.unit, "raid(%d+)"))
	if not raidIndex then
		return
	end

	local RaidFrame = GetRaidFrame()
	if not RaidFrame then
		return
	end

	local isSelected, index = IsPlayerSelected(raidIndex)

	if isSelected then
		-- Remove from selection
		table.remove(BetterRaidFrame_SelectedPlayers, index)
		RaidFrame:SetButtonSelectionHighlight(raidIndex, false)
	else
		-- Add to selection
		table.insert(BetterRaidFrame_SelectedPlayers, {
			raidIndex = raidIndex,
			groupIndex = button.groupIndex,
			unit = button.unit,
			name = button.name,
		})
		RaidFrame:SetButtonSelectionHighlight(raidIndex, true)
	end
end

local function CountPlayersInGroup(targetSubgroup)
	local count = 0
	for i = 1, GetNumGroupMembers() do
		local _, _, subgroup = GetRaidRosterInfo(i)
		if subgroup == targetSubgroup then
			count = count + 1
		end
	end
	return count
end

local function BulkMoveToGroup(targetSubgroup)
	local selectedCount = #BetterRaidFrame_SelectedPlayers
	if selectedCount == 0 then
		return
	end

	-- Count free slots in target group
	local targetGroupSize = CountPlayersInGroup(targetSubgroup)
	local freeSlots = 5 - targetGroupSize

	-- Validation: Enough space?
	if selectedCount > freeSlots then
		UIErrorsFrame:AddMessage(
			string.format(L.RAID_ERROR_NOT_ENOUGH_SPACE, selectedCount, freeSlots, targetSubgroup),
			1.0,
			0.1,
			0.1,
			1.0
		)
		return false
	end

	-- Check if all players already in target group (no-op)
	local allInTargetGroup = true
	for _, playerData in ipairs(BetterRaidFrame_SelectedPlayers) do
		if playerData.groupIndex ~= targetSubgroup then
			allInTargetGroup = false
			break
		end
	end

	if allInTargetGroup then
		-- Silent no-op, clear selections
		ClearAllSelections()
		return true
	end

	-- Execute bulk move
	local movedCount = 0
	local failedCount = 0

	for _, playerData in ipairs(BetterRaidFrame_SelectedPlayers) do
		local success = pcall(SetRaidSubgroup, playerData.raidIndex, targetSubgroup)
		if success then
			movedCount = movedCount + 1
		else
			failedCount = failedCount + 1
		end
	end

	-- Success feedback
	if movedCount > 0 then
		UIErrorsFrame:AddMessage(
			string.format(L.RAID_MSG_BULK_MOVE_SUCCESS, movedCount, targetSubgroup),
			0.0,
			1.0,
			0.0,
			1.0
		)
		-- Note: Update handled by GROUP_ROSTER_UPDATE event with throttling
	end

	-- Error feedback if any failed
	if failedCount > 0 then
		UIErrorsFrame:AddMessage(string.format(L.RAID_ERROR_BULK_MOVE_FAILED, failedCount), 1.0, 0.1, 0.1, 1.0)
	end

	return movedCount > 0
end

-- ========================================
-- RAID FRAME CALLBACKS
-- ========================================

-- OnShow: Initialize Raid Frame and update roster
function BetterRaidFrame_OnShow(self)
	local RaidFrame = GetRaidFrame()
	if not RaidFrame then
		return
	end

	-- Clear multi-selections on show (Phase 8.2)
	ClearAllSelections()

	-- Request raid info (for saved instances)
	RequestRaidInfo()

	-- Consume roster changes deferred while the Raid tab was hidden. Keep member
	-- and role counts in the same refresh as the roster rows in both UI layouts.
	RaidFrame:RefreshRosterView()

	-- Update Raid Info button state
	BetterRaidFrame_UpdateRaidInfoButton()

	-- Central Update Logic
	BetterRaidFrame_Update()
	RaidFrame:StartSecureProxyRecovery(self)
end

-- OnHide: Cleanup
function BetterRaidFrame_OnHide(self)
	local RaidFrame = GetRaidFrame()
	if RaidFrame then
		RaidFrame:StopSecureProxyRecovery()
		RaidFrame:HideSecureProxy()
		RaidFrame:HideNativeRaidMenuView()
	end

	-- Clear multi-selections on hide (Phase 8.2)
	ClearAllSelections()

	-- Close Raid Tools frame
	local RaidTools = BFL:GetModule("RaidTools")
	if RaidTools then
		RaidTools:Hide()
	end
end

function BetterRaidFrame_RaidToolsButton_OnClick(self)
	local RaidTools = BFL:GetWindow("RaidTools")
	if RaidTools then
		RaidTools:Toggle()
	end
end

-- Update: Render raid member list and control panel
function BetterRaidFrame_Update()
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not frame or not BetterFriendsFrame:IsShown() or not frame:IsShown() then
		return
	end
	local RaidFrame = GetRaidFrame()
	if not RaidFrame then
		return
	end

	-- Fix #43: Exclude Story Mode raids (player is technically "in raid" but solo)
	-- Fix: Also exclude "solo raids" (IsInRaid but only 1 member) - e.g. after leaving Story Mode
	local numMembers = GetNumGroupMembers()
	local isSoloRaid = IsInRaid() and numMembers <= 1
	local isRealRaid = IsInRaid() and not IsInStoryModeRaid() and not isSoloRaid
	local isPreviewRaid = RaidFrame.mockEnabled and RaidFrame.raidMembers and #RaidFrame.raidMembers > 0
	local showRaidRoster = isRealRaid or isPreviewRaid
	local controlPanel = frame.ControlPanel
	local modernRaidLayout = BFL.FriendsUI and BFL.FriendsUI:IsModernActive()

	-- Show/hide UI elements based on group type (Raid vs Party)
	if controlPanel then
		-- Control panel elements are always visible (checkbox disabled when not in raid/not leader)
		if controlPanel.EveryoneAssistCheckbox then
			controlPanel.EveryoneAssistCheckbox:Show()
		end
		if controlPanel.EveryoneAssistLabel then
			controlPanel.EveryoneAssistLabel:Show()
		end
		if controlPanel.EveryoneAssistIcon then
			controlPanel.EveryoneAssistIcon:SetShown(modernRaidLayout)
		end
		if controlPanel.MemberCount then
			controlPanel.MemberCount:Show()
		end
		if controlPanel.CombatIcon then
			controlPanel.CombatIcon:SetShown(isRealRaid and InCombatLockdown())
		end
		if controlPanel.RoleSummary then
			controlPanel.RoleSummary:Show()
		end
		for _, roleFrame in ipairs({ controlPanel.TankFrame, controlPanel.HealerFrame, controlPanel.DamagerFrame }) do
			if roleFrame then
				roleFrame:Hide()
			end
		end
		-- Raid Info Button always visible
	end

	-- Show/hide member buttons and groups container
	if frame.GroupsInset and frame.GroupsInset.GroupsContainer then
		frame.GroupsInset.GroupsContainer:SetShown(showRaidRoster)
	end

	-- Show/hide "Not in Raid" placeholder text
	if frame.NotInRaid then
		frame.NotInRaid:SetShown(not showRaidRoster)
	end

	-- Always update control panel buttons (enable/disable based on state)
	BetterRaidFrame_UpdateControlPanelButtons()

	-- Only update member buttons if in raid or internal preview mode has mock raid data
	if showRaidRoster then
		-- Update member buttons via module
		RaidFrame:UpdateAllMemberButtons()
		if isPreviewRaid and RaidFrame.UpdateMockControlPanel then
			RaidFrame:UpdateMockControlPanel()
		end
	end

	-- Always update control panel layout (adjusts for frame width changes)
	RaidFrame:UpdateControlPanelLayout()
end

-- Update Control Panel Buttons (Enable/Disable based on state)
function BetterRaidFrame_UpdateControlPanelButtons()
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not frame or not frame.ControlPanel then
		return
	end

	local controlPanel = frame.ControlPanel
	local isLeader = UnitIsGroupLeader("player")
	local isAssistant = UnitIsGroupAssistant("player")
	local isInGroup = IsInGroup()
	local inRaid = IsInRaid()
	local canControl = isLeader or (inRaid and isAssistant)
	local inCombat = BFL:IsActionRestricted()
	local readyCheckInCombat = InCombatLockdown and InCombatLockdown() or false
	local DB = BFL:GetModule("DB")
	local readyCheckEnabled = BetterFriendlistDB and DB and DB:Get("enableReadyCheckButton", false)
	local RaidFrame = BFL:GetModule("RaidFrame")

	-- Everyone is Assistant checkbox: Only Raid Leader can toggle
	-- Must be in a real raid AND be leader (Blizzard only checks leader because
	-- their UI is only visible in raid; we always show the checkbox, so we need both)
	-- 12.0.1: SetEveryoneIsAssistant is combat-restricted
	local canAssist = inRaid and isLeader and not inCombat
	if controlPanel.EveryoneAssistCheckbox then
		controlPanel.EveryoneAssistCheckbox:SetChecked(IsEveryoneAssistant())
		if canAssist then
			controlPanel.EveryoneAssistCheckbox:Enable()
		else
			controlPanel.EveryoneAssistCheckbox:Disable()
		end
	end
	if controlPanel.EveryoneAssistLabel then
		local modernRaidLayout = BFL.FriendsUI and BFL.FriendsUI:IsModernActive()
		if modernRaidLayout and GameFontNormalMed1 then
			controlPanel.EveryoneAssistLabel:SetFontObject(GameFontNormalMed1)
			local color = canAssist and NORMAL_FONT_COLOR or GRAY_FONT_COLOR
			controlPanel.EveryoneAssistLabel:SetTextColor(color:GetRGB())
		elseif canAssist then
			controlPanel.EveryoneAssistLabel:SetFontObject("BetterFriendlistFontNormal")
		else
			controlPanel.EveryoneAssistLabel:SetFontObject("BetterFriendlistFontDisable")
		end
	end

	-- Ready Check: Party leaders and raid leaders/assistants can start it.
	-- 12.0.1: DoReadyCheck is combat-restricted
	if controlPanel.ReadyCheckButton then
		local showReadyCheck, canReadyCheck = RaidFrame:ResolveReadyCheckButtonState(
			readyCheckEnabled,
			isInGroup,
			inRaid,
			isLeader,
			isAssistant,
			readyCheckInCombat
		)
		local button = controlPanel.ReadyCheckButton
		button.tooltip = nil
		if showReadyCheck and not canReadyCheck then
			if readyCheckInCombat then
				button.tooltip = ERR_AFFECTING_COMBAT
			elseif not isInGroup then
				button.tooltip = L.RAID_ERR_NOT_IN_GROUP or "You are not in a group"
			elseif not canControl then
				button.tooltip = L.RAID_ERROR_READY_CHECK_PERMISSION
					or "You must be the raid leader or assistant to initiate a ready check."
			end
		end
		RaidFrame:ApplyReadyCheckVisualState(button, showReadyCheck, canReadyCheck)
	end

	-- Convert to Raid: Only if in Party (not Raid) and is Leader
	-- 12.0.1: ConvertToRaid is combat-restricted
	if controlPanel.ConvertToRaidButton then
		if not inRaid and isInGroup and isLeader and not inCombat then
			controlPanel.ConvertToRaidButton:Enable()
		else
			controlPanel.ConvertToRaidButton:Disable()
		end
	end

	-- Raid Tools: Only enabled when in raid and can control
	if frame.RaidToolsButton then
		if inRaid and canControl then
			frame.RaidToolsButton:Enable()
			frame.RaidToolsButton.tooltip = nil
		else
			frame.RaidToolsButton:Disable()
			if not inRaid then
				frame.RaidToolsButton.tooltip = nil
			else
				frame.RaidToolsButton.tooltip = L.RAID_TOOLS_STATUS_ERROR_NOT_LEADER
					or "Requires raid leader or assistant"
			end
			-- Auto-hide Tools frame when button becomes disabled
			local RaidTools = BFL:GetModule("RaidTools")
			if RaidTools then
				RaidTools:Hide()
			end
		end
	end

	if RaidFrame and RaidFrame.UpdateControlPanelLayout then
		RaidFrame:UpdateControlPanelLayout()
	end
end

-- Update Combat Overlay (shows during combat to prevent taint)
function BetterRaidFrame_UpdateCombatOverlay(inCombat)
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	-- The normal Raid-tab OnShow update derives the current combat state again.
	-- Do not mutate hidden controls on every combat transition while BFL or the
	-- Raid tab is closed.
	if
		not frame
		or not BetterFriendsFrame:IsShown()
		or not frame:IsShown()
	then
		return
	end

	-- Fix #43: Only show combat overlay when in real raid (not Story Mode)
	-- Fix: Also exclude "solo raids" (IsInRaid but only 1 member)
	local numMembers = GetNumGroupMembers()
	local isSoloRaid = IsInRaid() and numMembers <= 1
	local isInRaid = IsInRaid() and not IsInStoryModeRaid() and not isSoloRaid

	-- BFL:DebugPrint("[BFL] UpdateCombatOverlay called: inCombat=" .. tostring(inCombat) .. ", isInRaid=" .. tostring(isInRaid))

	-- Update Combat Icon (shows between MemberCount and RaidInfo button)
	-- Only show if in raid AND in combat
	if frame.ControlPanel and frame.ControlPanel.CombatIcon then
		frame.ControlPanel.CombatIcon:SetShown(isInRaid and inCombat)
		-- BFL:DebugPrint("[BFL] Combat icon " .. (isInRaid and inCombat and "shown" or "hidden"))
	end

	-- Update member button overlays via RaidFrame module
	-- Only update if in raid
	if isInRaid then
		local raidFrameModule = BFL.Modules and BFL.Modules.RaidFrame
		if raidFrameModule then
			raidFrameModule:UpdateCombatOverlay(inCombat) -- Pass the parameter!
			-- BFL:DebugPrint("[BFL] Member button overlays updated")
		end
	end

	-- 12.0.1: Update control panel buttons for combat state
	BetterRaidFrame_UpdateControlPanelButtons()
end -- ========================================
-- CONTROL PANEL BUTTONS
-- ========================================

-- Ready Check Button
function BetterRaidFrame_DoReadyCheck()
	if InCombatLockdown and InCombatLockdown() then
		UIErrorsFrame:AddMessage(ERR_AFFECTING_COMBAT, 1.0, 0.1, 0.1, 1.0)
		return
	end
	if not IsInGroup() then
		UIErrorsFrame:AddMessage(L.RAID_ERR_NOT_IN_GROUP or "You are not in a group", 1.0, 0.1, 0.1, 1.0)
		return
	end
	if UnitIsGroupLeader("player") or (IsInRaid() and UnitIsGroupAssistant("player")) then
		BFL.DoReadyCheck()
	else
		UIErrorsFrame:AddMessage(L.RAID_ERROR_READY_CHECK_PERMISSION, 1.0, 0.1, 0.1, 1.0)
	end
end

-- Everyone Assist Checkbox
function BetterRaidFrame_EveryoneAssistCheckbox_OnLoad(self)
	self:RegisterEvent("GROUP_ROSTER_UPDATE")
	self:RegisterEvent("PARTY_LEADER_CHANGED")

	-- Enable OnEnter/OnLeave even when disabled (required for tooltip on disabled checkbox)
	self:SetMotionScriptsWhileDisabled(true)

	-- Label will be set by RaidFrame:Initialize() after frame is ready
	-- Don't try to set it here - BetterFriendsFrame.RaidFrame doesn't exist yet

	-- Initialize state
	BetterRaidFrame_EveryoneAssistCheckbox_OnEvent(self)
end

function BetterRaidFrame_EveryoneAssistCheckbox_OnEvent(self)
	-- OnShow refreshes the control panel with the current roster state.
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not frame or not BetterFriendsFrame:IsShown() or not frame:IsShown() then
		return
	end

	-- Guard: Skip update briefly after user click to prevent race condition
	-- (GROUP_ROSTER_UPDATE may fire before server confirms the new state)
	if self.clickCooldown and GetTime() - self.clickCooldown < 0.5 then
		return
	end

	-- Delegate to centralized update (handles checkbox + label state)
	BetterRaidFrame_UpdateControlPanelButtons()
end

function BetterRaidFrame_EveryoneAssistCheckbox_OnClick(self)
	if BFL:IsActionRestricted() then
		self:SetChecked(not self:GetChecked())
		UIErrorsFrame:AddMessage(ERR_AFFECTING_COMBAT, 1.0, 0.1, 0.1, 1.0)
		return
	end
	if UnitIsGroupLeader("player") then
		local checked = self:GetChecked()
		-- Set cooldown to prevent OnEvent from resetting state before server confirms
		self.clickCooldown = GetTime()
		BFL.SetEveryoneIsAssistant(checked)
	end
end

function BetterRaidFrame_EveryoneAssistCheckbox_OnEnter(self)
	-- Replicate Blizzard's RaidFrame.xml pattern: always show description, add error when disabled
	BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
	BFL_Tooltip:SetText(ALL_ASSIST_DESCRIPTION, nil, nil, nil, nil, true)
	if not self:IsEnabled() then
		BFL_Tooltip:AddLine(ALL_ASSIST_NOT_LEADER_ERROR, RED_FONT_COLOR.r, RED_FONT_COLOR.g, RED_FONT_COLOR.b, true)
	end
	BFL_Tooltip:Show()
end

function BetterRaidFrame_EveryoneAssistCheckbox_OnLeave(self)
	if BFL_Tooltip:GetOwner() == self then
		BFL_Tooltip:Hide()
	end
end

local function RestoreRaidInfoFrameLayering()
	if not RaidInfoFrame then
		return
	end

	local targetParent = RaidInfoFrame._originalParent or UIParent

	if RaidInfoFrame._originalFrameStrata then
		RaidInfoFrame:SetFrameStrata(RaidInfoFrame._originalFrameStrata)
	elseif targetParent and targetParent.GetFrameStrata then
		RaidInfoFrame:SetFrameStrata(targetParent:GetFrameStrata())
	end

	if RaidInfoFrame._originalFrameLevel then
		RaidInfoFrame:SetFrameLevel(RaidInfoFrame._originalFrameLevel)
	elseif targetParent and targetParent.GetFrameLevel then
		RaidInfoFrame:SetFrameLevel((targetParent:GetFrameLevel() or 0) + 1)
	end
end

local function GetHigherFrameStrata(baseStrata)
	local strataOrder = {
		"BACKGROUND",
		"LOW",
		"MEDIUM",
		"HIGH",
		"DIALOG",
		"FULLSCREEN",
		"FULLSCREEN_DIALOG",
		"TOOLTIP",
	}

	for i, strataName in ipairs(strataOrder) do
		if strataName == baseStrata then
			return strataOrder[math.min(i + 1, #strataOrder)]
		end
	end

	-- Fallback for unknown/empty strata values.
	return "DIALOG"
end

local function ApplyDockedRaidInfoFrameLayering()
	if not RaidInfoFrame or not BetterFriendsFrame then
		return
	end

	-- Keep RaidInfoFrame above the entire BetterFriendsFrame hierarchy so movable
	-- RaidInfo windows from other addons never end up under BFL borders.
	local higherStrata = GetHigherFrameStrata(BetterFriendsFrame:GetFrameStrata())
	RaidInfoFrame:SetFrameStrata(higherStrata)
	RaidInfoFrame:SetFrameLevel((BetterFriendsFrame:GetFrameLevel() or 0) + 100)
	RaidInfoFrame:Raise()
end

local function GetNumSavedRaidLockouts()
	local instances = GetNumSavedInstances and GetNumSavedInstances() or 0
	local worldBosses = GetNumSavedWorldBosses and GetNumSavedWorldBosses() or 0
	return instances + worldBosses
end

-- Raid Info Button
function BetterRaidFrame_RaidInfoButton_OnClick(self)
	-- Get number of saved instances to check if we have any
	local numSaved = GetNumSavedRaidLockouts()

	if numSaved == 0 then
		-- No saved instances, show message
		UIErrorsFrame:AddMessage(L.RAID_ERROR_NO_SAVED_INSTANCES, 1.0, 1.0, 1.0, 1.0)
		return
	end

	-- Check if RaidInfoFrame exists (provided by Blizzard_RaidUI, loaded automatically)
	if not RaidInfoFrame then
		UIErrorsFrame:AddMessage(L.RAID_ERROR_LOAD_RAID_INFO, 1.0, 0.1, 0.1, 1.0)
		return
	end

	-- If RaidInfoFrame is already shown in BetterFriendsFrame, close it
	if RaidInfoFrame:IsShown() and RaidInfoFrame:GetParent() == BetterFriendsFrame then
		-- Close and restore to default parent
		RaidInfoFrame:Hide()
		RaidInfoFrame:SetParent(RaidInfoFrame._originalParent or UIParent)
		RestoreRaidInfoFrameLayering()
		RaidInfoFrame:ClearAllPoints()
		if RaidFrame then
			RaidInfoFrame:SetPoint("TOPLEFT", RaidFrame, "TOPRIGHT", 0, -20)
		end
		return
	end

	-- Otherwise, hijack RaidInfoFrame and show it
	-- Save original parent and points
	if not RaidInfoFrame._originalParent then
		RaidInfoFrame._originalParent = RaidInfoFrame:GetParent()
	end
	if not RaidInfoFrame._originalFrameStrata then
		RaidInfoFrame._originalFrameStrata = RaidInfoFrame:GetFrameStrata()
	end
	if not RaidInfoFrame._originalFrameLevel then
		RaidInfoFrame._originalFrameLevel = RaidInfoFrame:GetFrameLevel()
	end

	-- Reparent to BetterFriendsFrame
	RaidInfoFrame:SetParent(BetterFriendsFrame)
	ApplyDockedRaidInfoFrameLayering()

	-- Hook the close button to restore original parent
	if RaidInfoFrame.CloseButton and not RaidInfoFrame.CloseButton._hooked then
		RaidInfoFrame.CloseButton:HookScript("OnClick", function(self)
			-- Restore original parent
			if RaidInfoFrame._originalParent then
				RaidInfoFrame:SetParent(RaidInfoFrame._originalParent)
				RestoreRaidInfoFrameLayering()
				RaidInfoFrame:ClearAllPoints()
				if RaidFrame then
					RaidInfoFrame:SetPoint("TOPLEFT", RaidFrame, "TOPRIGHT", 0, -20)
				end
			end
		end)
		RaidInfoFrame.CloseButton._hooked = true
	end

	-- Show first: Blizzard can restore RaidInfoFrame's native zero-gap anchor in
	-- its OnShow path. BFL therefore owns the final docked point afterwards.
	local FriendsUI = BFL:GetModule("FriendsUI")
	local anchored = BetterFriendsFrame:IsShown()
		and FriendsUI
		and FriendsUI.ShowAndAnchorRaidInfoFrame
		and FriendsUI:ShowAndAnchorRaidInfoFrame(RaidInfoFrame)
	if not anchored then
		RaidInfoFrame:Show()
		RaidInfoFrame:ClearAllPoints()
		-- Fallback if BetterFriendsFrame is hidden or the UI module is unavailable.
		RaidInfoFrame:SetPoint("CENTER", UIParent, "CENTER", UI.CENTER_OFFSET, 0)
	end
end

function BetterRaidFrame_RaidInfoButton_OnEnter(self)
	local raidFrame = GetRaidFrame()
	if raidFrame and raidFrame.ShowRaidInfoTooltip then
		raidFrame:ShowRaidInfoTooltip(self)
	end
end

function BetterRaidFrame_RaidInfoButton_OnLeave(self)
	local raidFrame = GetRaidFrame()
	if raidFrame and raidFrame.HideRaidInfoTooltip then
		raidFrame:HideRaidInfoTooltip()
	end
end

-- Update Raid Info Button (Enable/Disable based on saved instances)
function BetterRaidFrame_UpdateRaidInfoButton()
	local raidFrame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not raidFrame or not BetterFriendsFrame:IsShown() or not raidFrame:IsShown() then
		return
	end

	local button = raidFrame.ControlPanel and raidFrame.ControlPanel.RaidInfoButton
	if not button then
		return
	end

	-- Check for saved instances
	local numSaved = GetNumSavedRaidLockouts()

	if numSaved > 0 then
		button:Enable()
	else
		button:Disable()
	end
end

-- ========================================
-- RAID MEMBER BUTTON CALLBACKS
-- ========================================

function BetterRaidMemberButton_OnLoad(self)
	-- CRITICAL: Register for ALL clicks to allow Secure Attributes with modifiers
	-- "AnyUp" enables processing of Shift+Click, Alt+Click, etc. via attributes
	self:RegisterForClicks("AnyUp")
	self:RegisterForDrag("LeftButton")

	-- Override CVar "ActionButtonUseKeyDown" for our buttons.
	-- Without this, SecureActionButton_OnClick skips "AnyUp" clicks when the CVar is enabled,
	-- blocking togglemenu, maintank, and mainassist secure actions. (GitHub #74)
	self:SetAttribute("useOnKeyDown", false)

	-- Expand hit rect to cover the 2px gap between buttons
	-- Negative values expand the hit area BEYOND the button's visual bounds
	-- Top: +1px, Right: 0px, Bottom: +1px, Left: 0px
	-- This makes the drop zone 2px taller (1px above + 1px below) covering the gaps
	self:SetHitRectInsets(0, 0, -1, -1)
end

local function ClearRaidMemberGameTooltip(button)
	button.UpdateTooltip = nil
	if GameTooltip and GameTooltip:GetOwner() == button then
		GameTooltip:Hide()
	end
end

function BetterRaidMemberButton_OnEnter(self)
	-- Always show highlight
	if self.Highlight then
		self.Highlight:Show()
	end

	-- If dragging, skip tooltip (but keep highlight)
	if BetterRaidFrame_DraggedUnit then
		return
	end
	if self.pendingName or IsPendingRaidRosterName(self.name) then
		ClearRaidMemberGameTooltip(self)
		return
	end

	local RaidFrame = GetRaidFrame()
	if RaidFrame then
		RaidFrame:ShowSecureProxyForButton(self)
	end

	-- Show tooltip only while the raid token is still valid. Roster moves can
	-- briefly leave buttons with stale raidN tokens while Blizzard refreshes.
	if self.unit and UnitExists(self.unit) then
		UnitFrame_UpdateTooltip(self)
	else
		ClearRaidMemberGameTooltip(self)
	end
end

function BetterRaidMemberButton_OnLeave(self)
	ClearRaidMemberGameTooltip(self)
	BFL_Tooltip:Hide()
	local RaidFrame = GetRaidFrame()
	if RaidFrame then
		RaidFrame:QueueHoveredSecureProxyRefresh()
	end

	if self.Highlight then
		self.Highlight:Hide()
	end
end

function BetterRaidMemberButton_PostClick(self, button, routedByProxy)
	-- PostClick wird NACH Attribute-Verarbeitung aufgerufen
	-- Hier ist sicher, dass Secure Attributes bereits verarbeitet wurden

	if not self.unit or not self.name then
		return
	end
	if self.pendingName or IsPendingRaidRosterName(self.name) then
		return
	end

	-- Detect modifier combination
	local modifier = nil
	if IsShiftKeyDown() and IsControlKeyDown() then
		modifier = "SHIFT-CTRL"
	elseif IsShiftKeyDown() and IsAltKeyDown() then
		modifier = "SHIFT-ALT"
	elseif IsControlKeyDown() and IsAltKeyDown() then
		modifier = "CTRL-ALT"
	elseif IsShiftKeyDown() then
		modifier = "SHIFT"
	elseif IsControlKeyDown() then
		modifier = "CTRL"
	elseif IsAltKeyDown() then
		modifier = "ALT"
	end

	-- Try to handle as shortcut (Promote/Lead only, MainTank/MainAssist via attributes)
	if modifier or not IsModifierKeyDown() and button ~= "LeftButton" and button ~= "RightButton" then
		local RaidFrame = GetRaidFrame()
		if RaidFrame and RaidFrame:HandleShortcutClick(self, button, modifier or "NONE") then
			return -- Shortcut handled
		end
	end

	if button == "LeftButton" then
		-- Ctrl+Left-click: Toggle multi-selection
		if IsControlKeyDown() then
			TogglePlayerSelection(self)
		else
			-- Normal left-click: Clear all selections
			ClearAllSelections()
		end
	elseif button == "RightButton" then
		-- The proxy has already opened the menu. Keep the visual row fallback
		-- for pre-secret clients when the proxy could not be set up.
		if not routedByProxy and not IsModifierKeyDown() and self.unit then
			if BFL.HasSecretValues then
				return
			end
			if UnitExists(self.unit) then
				if BFL.Compat and BFL.Compat.OpenUnitPopupMenu then
					BFL.Compat.OpenUnitPopupMenu("RAID_PLAYER", {
						unit = self.unit,
						name = self.name,
					})
				end
			end
		end
	end
end

function BetterRaidMemberButton_OnDragUpdate(self)
	local ghost = BFL:GetDragGhost()
	if ghost and ghost:IsShown() then
		local x, y = GetCursorPosition()
		local scale = UIParent:GetEffectiveScale()
		ghost:ClearAllPoints()
		ghost:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (x / scale) + 10, (y / scale) - 10)
	end
end

function BetterRaidMemberButton_OnDragStart(self)
	if not self.unit or not self.name then
		return
	end
	if self.pendingName or IsPendingRaidRosterName(self.name) then
		return
	end

	-- CRITICAL: Block drag if ANY modifier is pressed (shortcuts have priority)
	if IsModifierKeyDown() then
		return
	end

	-- Check if player is raid leader or assistant
	local isLeader = UnitIsGroupLeader("player")
	local isAssistant = UnitIsGroupAssistant("player")

	if not isLeader and not isAssistant then
		return
	end

	ClearRaidMemberGameTooltip(self)

	-- Start ghost
	local ghost = BFL:GetDragGhost()
	if ghost then
		local raidIndex = tonumber(string.match(self.unit, "raid(%d+)"))
		local isMultiDrag = raidIndex and IsPlayerSelected(raidIndex) and #BetterRaidFrame_SelectedPlayers > 1

		if isMultiDrag then
			local accentR, accentG, accentB = 1, 0.82, 0
			if BFL.GetThemeAccentColor then
				accentR, accentG, accentB = BFL:GetThemeAccentColor(accentR, accentG, accentB, 1)
			end
			-- Multi-selection mode: Show list of names
			local names = {}
			for _, data in ipairs(BetterRaidFrame_SelectedPlayers) do
				local nameStr = data.name or "Unknown"
				-- Use UnitClass if valid unit, otherwise try to guess or white
				local _, cls = UnitClass(data.unit)
				if cls and RAID_CLASS_COLORS[cls] then
					local c = RAID_CLASS_COLORS[cls]
					nameStr = string.format("|c%s%s|r", c.colorStr, nameStr)
				end
				table.insert(names, nameStr)
			end

			ghost.text:SetText(table.concat(names, "\n"))
			ghost.text:SetTextColor(accentR, accentG, accentB) -- Reset base color to Gold

			if ghost.stripe then
				ghost.stripe:SetColorTexture(accentR, accentG, accentB, 1.0) -- Gold for group drag
			end

			-- Dynamic size
			local width = ghost.text:GetStringWidth() + 30
			local height = ghost.text:GetStringHeight() + 10
			ghost:SetSize(width, math.max(24, height))
		else
			-- Single mode: Standard class colored text
			ghost.text:SetText(self.name)

			local r, g, b = 1, 1, 1
			local classFileName = nil

			if self.memberData and self.memberData.classFileName then
				classFileName = self.memberData.classFileName
			elseif self.unit then
				local _, cls = UnitClass(self.unit)
				classFileName = cls
			end

			if classFileName then
				local classColor = RAID_CLASS_COLORS[classFileName]
				if classColor then
					r, g, b = classColor.r, classColor.g, classColor.b
				end
			end

			ghost.text:SetTextColor(r, g, b)
			if ghost.stripe then
				ghost.stripe:SetColorTexture(r, g, b, 1.0)
			end

			-- Set size based on text width (Fix for invisible ghost)
			local width = ghost.text:GetStringWidth() + 30
			ghost:SetSize(width, 24)
		end

		ghost:Show()
		local x, y = GetCursorPosition()
		local scale = UIParent:GetEffectiveScale()
		ghost:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (x / scale) + 10, (y / scale) - 10)
	end

	-- Enable update script
	self:SetScript("OnUpdate", BetterRaidMemberButton_OnDragUpdate)

	-- Phase 8.2: Clear selections if dragging non-selected player
	local raidIndex = tonumber(string.match(self.unit, "raid(%d+)"))
	if raidIndex and not IsPlayerSelected(raidIndex) then
		ClearAllSelections()
	end

	-- Show drag highlight on the dragged button
	local RaidFrame = GetRaidFrame()
	if RaidFrame and raidIndex then
		RaidFrame:SetButtonDragHighlight(raidIndex, true)
	end

	-- Phase 8.2: Show drag highlights on all selected players (if multi-select active)
	if #BetterRaidFrame_SelectedPlayers > 0 then
		for _, playerData in ipairs(BetterRaidFrame_SelectedPlayers) do
			if RaidFrame and playerData.raidIndex and playerData.raidIndex ~= raidIndex then
				RaidFrame:SetButtonDragHighlight(playerData.raidIndex, true)
			end
		end
	end

	-- Start drag (for moving to different groups)
	-- Store dragged unit info
	BetterRaidFrame_DraggedUnit = {
		unit = self.unit,
		name = self.name,
		groupIndex = self.groupIndex,
		raidIndex = raidIndex, -- Store for clearing highlight later
	}
end

function BetterRaidMemberButton_OnDragStop(self)
	-- Stop updates
	self:SetScript("OnUpdate", nil)

	-- Hide ghost
	local ghost = BFL:GetDragGhost()
	if ghost then
		ghost:Hide()
		ghost:ClearAllPoints()
	end

	if not BetterRaidFrame_DraggedUnit then
		return
	end

	-- Check if dropped on a valid target (raid member button - can be empty or occupied)
	-- GetMouseFoci() returns array in WoW 11.2+, GetMouseFocus() was deprecated
	local mouseFoci = GetMouseFoci and GetMouseFoci() or {}
	local targetFrame = nil
	local RaidFrame = GetRaidFrame()

	-- Search through all frames under mouse to find a raid member button
	for _, frame in ipairs(mouseFoci) do
		local memberButton = RaidFrame and RaidFrame:ResolveMemberButton(frame)
		if memberButton then
			targetFrame = memberButton
			break
		end
	end

	-- Fallback for older WoW versions
	if not targetFrame and GetMouseFocus then
		local frame = GetMouseFocus()
		targetFrame = RaidFrame and RaidFrame:ResolveMemberButton(frame)
	end

	if not targetFrame or not targetFrame.groupIndex then
		-- Clear drag highlights before returning
		if RaidFrame then
			if BetterRaidFrame_DraggedUnit and BetterRaidFrame_DraggedUnit.raidIndex then
				RaidFrame:SetButtonDragHighlight(BetterRaidFrame_DraggedUnit.raidIndex, false)
			end
			-- Phase 8.2: Clear drag highlights on all selected players
			for _, playerData in ipairs(BetterRaidFrame_SelectedPlayers) do
				if playerData.raidIndex then
					RaidFrame:SetButtonDragHighlight(playerData.raidIndex, false)
				end
			end
		end
		BetterRaidFrame_DraggedUnit = nil
		return
	end

	-- Don't allow dropping on self
	if targetFrame.unit == BetterRaidFrame_DraggedUnit.unit then
		-- Clear drag highlights before returning
		if RaidFrame then
			if BetterRaidFrame_DraggedUnit and BetterRaidFrame_DraggedUnit.raidIndex then
				RaidFrame:SetButtonDragHighlight(BetterRaidFrame_DraggedUnit.raidIndex, false)
			end
			-- Phase 8.2: Clear drag highlights on all selected players
			for _, playerData in ipairs(BetterRaidFrame_SelectedPlayers) do
				if playerData.raidIndex then
					RaidFrame:SetButtonDragHighlight(playerData.raidIndex, false)
				end
			end
		end
		BetterRaidFrame_DraggedUnit = nil
		return
	end

	-- Get source and target subgroups from groupIndex (always set on buttons)
	local sourceSubgroup = BetterRaidFrame_DraggedUnit.groupIndex
	local targetSubgroup = targetFrame.groupIndex

	-- Only move if different subgroup
	if targetSubgroup ~= sourceSubgroup then
		-- Calculate raidIndex from unit (raid1 = 1, raid2 = 2, etc.)
		local sourceRaidIndex = tonumber(string.match(BetterRaidFrame_DraggedUnit.unit, "raid(%d+)"))
		if not sourceRaidIndex then
			BetterRaidFrame_DraggedUnit = nil
			return
		end

		-- Phase 8.2: Check for multi-selection bulk move
		if #BetterRaidFrame_SelectedPlayers > 0 then
			-- BULK MOVE: Move all selected players to target group
			BulkMoveToGroup(targetSubgroup)

			-- Clear drag highlights BEFORE clearing selections (need the player list)
			local RaidFrame = GetRaidFrame()
			if RaidFrame then
				if BetterRaidFrame_DraggedUnit and BetterRaidFrame_DraggedUnit.raidIndex then
					RaidFrame:SetButtonDragHighlight(BetterRaidFrame_DraggedUnit.raidIndex, false)
				end
				for _, playerData in ipairs(BetterRaidFrame_SelectedPlayers) do
					if playerData.raidIndex then
						RaidFrame:SetButtonDragHighlight(playerData.raidIndex, false)
					end
				end
			end

			ClearAllSelections()
			BetterRaidFrame_DraggedUnit = nil
			return
		end

		-- Check if target slot is occupied
		if targetFrame.unit and targetFrame.unit ~= "" then
			-- SWAP: Both players exchange subgroups
			-- Use Blizzard's native SwapRaidSubgroup API (handles full groups automatically)
			local targetRaidIndex = tonumber(string.match(targetFrame.unit, "raid(%d+)"))

			if targetRaidIndex then
				local success, errorMsg = pcall(SwapRaidSubgroup, sourceRaidIndex, targetRaidIndex)

				if success then
					-- Success feedback (green toast)
					local sourceName = GetSafeRaidRosterName(sourceRaidIndex)
					local targetName = GetSafeRaidRosterName(targetRaidIndex)
					if sourceName and targetName then
						UIErrorsFrame:AddMessage(
							string.format(L.RAID_MSG_SWAP_SUCCESS, sourceName, targetName),
							0.0,
							1.0,
							0.0,
							1.0
						)
					end
					-- Note: Update handled by GROUP_ROSTER_UPDATE event with throttling
				else
					-- Error feedback (red toast)
					UIErrorsFrame:AddMessage(
						string.format(
							L.RAID_ERROR_SWAP_FAILED,
							tostring(errorMsg or (L.UNKNOWN_ERROR or "Unknown error"))
						),
						1.0,
						0.1,
						0.1,
						1.0
					)
				end
			end
		else
			-- MOVE: Target slot is empty (existing logic)
			local success, errorMsg = pcall(SetRaidSubgroup, sourceRaidIndex, targetSubgroup)

			if success then
				-- Success feedback (green toast)
				local playerName = GetSafeRaidRosterName(sourceRaidIndex)
				if playerName then
					UIErrorsFrame:AddMessage(
						string.format(L.RAID_MSG_MOVE_SUCCESS, playerName, targetSubgroup),
						0.0,
						1.0,
						0.0,
						1.0
					)
				end
				-- Note: Update handled by GROUP_ROSTER_UPDATE event with throttling
			else
				-- Error feedback (red toast)
				UIErrorsFrame:AddMessage(
					string.format(L.RAID_ERROR_MOVE_FAILED, tostring(errorMsg or (L.UNKNOWN_ERROR or "Unknown error"))),
					1.0,
					0.1,
					0.1,
					1.0
				)
			end
		end
	end

	-- Clear drag highlights on all buttons (primary dragged button + any selected players)
	local RaidFrame = GetRaidFrame()
	if RaidFrame then
		-- Clear drag highlight on primary dragged button
		if BetterRaidFrame_DraggedUnit and BetterRaidFrame_DraggedUnit.raidIndex then
			RaidFrame:SetButtonDragHighlight(BetterRaidFrame_DraggedUnit.raidIndex, false)
		end

		-- Phase 8.2: Clear drag highlights on all selected players (if multi-select was active)
		for _, playerData in ipairs(BetterRaidFrame_SelectedPlayers) do
			if playerData.raidIndex then
				RaidFrame:SetButtonDragHighlight(playerData.raidIndex, false)
			end
		end
	end

	-- Clear drag state
	BetterRaidFrame_DraggedUnit = nil
end
