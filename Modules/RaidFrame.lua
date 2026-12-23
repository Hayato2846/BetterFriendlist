-- RaidFrame.lua
-- Raid management system for BetterFriendlist
-- Provides raid roster display, control panel, and saved instances info
-- Version 0.14

local ADDON_NAME, BFL = ...
local L = BFL.L
local FontManager = BFL.FontManager
local RaidFrame = BFL:RegisterModule("RaidFrame", {})

local function IsPendingRaidRosterName(name)
	return BFL and BFL.IsPendingRaidRosterName and BFL:IsPendingRaidRosterName(name)
end

local function SafeSetFont(fontObject, fontPath, fontSize, flags)
	local manager = BFL.FontManager or FontManager
	if manager and manager.SafeSetFont then
		return manager:SafeSetFont(fontObject, fontPath, fontSize, flags)
	end
	if not fontObject or not fontObject.SetFont or not fontPath or not fontSize then
		return false
	end
	local ok, result = pcall(fontObject.SetFont, fontObject, fontPath, fontSize, flags)
	return ok and result ~= false
end

local function GetUnitRosterName(unit)
	local exists = UnitExists(unit)
	if BFL:IsSecret(exists) or not exists then
		return nil
	end

	local regionalNames = BFL.AreRegionalUniqueNamesEnabled()
	if regionalNames then
		local fullName = BFL.GetUnmodifiedUnitFullName(unit)
		if not IsPendingRaidRosterName(fullName) then return fullName end
	end

	local unitName, realm = UnitFullName(unit)
	if IsPendingRaidRosterName(unitName) then
		unitName, realm = UnitName(unit)
	end
	if IsPendingRaidRosterName(unitName) or BFL:IsSecret(realm) then return nil end
	if regionalNames then
		return BFL.NormalizePlayerIdentityName(unitName, realm)
	end
	if realm and realm ~= "" then
		return unitName .. "-" .. realm
	end
	return unitName
end

local function ResolveRaidRosterName(unit, rosterName)
	if not IsPendingRaidRosterName(rosterName) then return rosterName end
	return GetUnitRosterName(unit)
end

-- ========================================
-- CONSTANTS
-- ========================================

local RAID_MEMBERS_TO_DISPLAY = 40 -- Maximum raid size
local RAID_MEMBER_HEIGHT = 20 -- Height of each member button
local MODERN_RAID_GROUP_HEADER_HEIGHT = 20

local function ApplyModernRaidGroupTitleFont(fontString)
	if not fontString or not GameFontHighlight then
		return
	end

	fontString:SetFontObject(GameFontHighlight)
end

-- Sort modes
local SORT_MODE_GROUP = 1 -- By group then name
local SORT_MODE_NAME = 2 -- Alphabetically
local SORT_MODE_CLASS = 3 -- By class
local SORT_MODE_RANK = 4 -- By raid rank (leader, assist, member)

-- PERFY OPTIMIZATION: Static sort comparators (avoid anonymous closure creation per sort)
local function RaidSortByGroupThenName(a, b)
	local groupA, groupB = a.subgroup or 1, b.subgroup or 1
	if groupA ~= groupB then
		return groupA < groupB
	end
	return a.name < b.name
end

local function RaidSortByName(a, b)
	return a.name < b.name
end

local function RaidSortByClassThenName(a, b)
	local classA, classB = a.classFileName or "", b.classFileName or ""
	if classA ~= classB then
		return classA < classB
	end
	return a.name < b.name
end

local function RaidSortByRankThenName(a, b)
	local rankA, rankB = a.rank or 0, b.rank or 0
	if rankA ~= rankB then
		return rankA > rankB
	end
	return a.name < b.name
end

-- Tab modes
local TAB_MODE_ROSTER = 1 -- Raid roster view
local TAB_MODE_INFO = 2 -- Saved instances info
local RAID_REFRESH_SIGNAL_KEY = 1

-- ========================================
-- STATE
-- ========================================

RaidFrame.raidMembers = {} -- Array of raid member data
RaidFrame.displayList = {} -- Sorted/filtered display list
RaidFrame.selectedMember = nil -- Currently selected member name
RaidFrame.sortMode = SORT_MODE_GROUP
RaidFrame.currentTab = TAB_MODE_ROSTER
RaidFrame.savedInstances = {} -- Saved instance data
RaidFrame.pendingUpdate = false -- Throttle flag for roster updates

-- Dirty flag: Set when data changes while frame is hidden
local needsRenderOnShow = false
local isUpdatingRaid = false

local function IsRaidFrameVisible()
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	return BetterFriendsFrame and BetterFriendsFrame:IsShown() and frame and frame:IsShown()
end

function RaidFrame:ShouldDisplayMainTankAndAssist()
	local compat = BFL.Compat
	return not compat or not compat.ShouldDisplayMainTankAndAssist or compat.ShouldDisplayMainTankAndAssist()
end

function RaidFrame:GetRefreshDebouncer()
	if not self.refreshDebouncer and BFL.TimerCompat and BFL.TimerCompat.CreateKeyedDebouncer then
		self.refreshDebouncer = BFL.TimerCompat.CreateKeyedDebouncer(function()
			self:RunScheduledRosterRefresh()
		end)
	end
	return self.refreshDebouncer
end

-- Difficulty constants (from Blizzard)
RaidFrame.DIFFICULTY_PRIMARYRAID_NORMAL = 14
RaidFrame.DIFFICULTY_PRIMARYRAID_HEROIC = 15
RaidFrame.DIFFICULTY_PRIMARYRAID_MYTHIC = 16
RaidFrame.DIFFICULTY_PRIMARYRAID_LFR = 17

-- ========================================
-- HELPER FUNCTIONS
-- ========================================

--- Get role icon string (Retail/Classic compatible)

local function GetRoleIconUseAtlasSize()
	if TextureKitConstants and TextureKitConstants.IgnoreAtlasSize ~= nil then
		return TextureKitConstants.IgnoreAtlasSize
	end
	return false
end

local function IsModernRaidLayout()
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	return BFL.IsRetail and FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive()
end

local RAID_PVP_INDICATOR_SIZE = 14

local function FormatRoleCount(value, minimumDigits)
	value = tonumber(value) or 0
	if minimumDigits and minimumDigits > 1 then
		return string.format("%0" .. minimumDigits .. "d", value)
	end
	return value
end

local function SetModernRoleCountDisplay(controlPanel, tanks, healers, damagers, minimumDigits)
	if not controlPanel then
		return
	end
	tanks = FormatRoleCount(tanks, minimumDigits)
	healers = FormatRoleCount(healers, minimumDigits)
	damagers = FormatRoleCount(damagers, minimumDigits)
	if controlPanel.TankFrame and controlPanel.TankFrame.Count then
		controlPanel.TankFrame.Count:SetText(tanks or 0)
	end
	if controlPanel.HealerFrame and controlPanel.HealerFrame.Count then
		controlPanel.HealerFrame.Count:SetText(healers or 0)
	end
	if controlPanel.DamagerFrame and controlPanel.DamagerFrame.Count then
		controlPanel.DamagerFrame.Count:SetText(damagers or 0)
	end
end

--- Set role icon on a Texture object (Retail/Classic compatible)
local function SetRoleIconTexture(texture, role)
	if BFL.SetRoleIconTexture then
		BFL.SetRoleIconTexture(texture, role, GetRoleIconUseAtlasSize())
	end
end

local RAID_ASSIGNMENT_ICON_DATA = {
	leader = {
		atlas = "friends-icon-raidLead",
		fallback = "Interface\\GroupFrame\\UI-Group-LeaderIcon",
		tooltip = function()
			return RAID_LEADER
		end,
	},
	assistant = {
		atlas = "friends-icon-raidAssist",
		fallback = "Interface\\GroupFrame\\UI-Group-AssistantIcon",
		tooltip = function()
			return RAID_ASSISTANT
		end,
	},
	mainTank = {
		atlas = "RaidFrame-Icon-MainTank",
		fallback = "Interface\\GroupFrame\\UI-Group-MainTankIcon",
		tooltip = function()
			return MAIN_TANK
		end,
	},
	mainAssist = {
		atlas = "RaidFrame-Icon-MainAssist",
		fallback = "Interface\\GroupFrame\\UI-Group-MainAssistIcon",
		tooltip = function()
			return MAIN_ASSIST
		end,
	},
	masterLooter = {
		fallback = "Interface\\GroupFrame\\UI-Group-MasterLooter",
		tooltip = function()
			return MASTER_LOOTER or LOOT_MASTER_LOOTER
		end,
	},
}

local function SetRaidAssignmentTexture(texture, iconData)
	if not (texture and iconData) then
		return
	end
	if IsModernRaidLayout() and iconData.atlas and BFL.SetTextureOrAtlas then
		BFL.SetTextureOrAtlas(texture, iconData.atlas, iconData.fallback, false)
		return
	end
	texture:SetTexture(iconData.fallback)
end

local function PositionRaidAssignmentTooltipHitboxes(button)
	if not button then
		return
	end
	local roleWidth = button.RoleIcon and button.RoleIcon:GetWidth() or 16
	local rankWidth = button.RankIcon and button.RankIcon:GetWidth() or 16
	local rankHeight = button.RankIcon and button.RankIcon:GetHeight() or 16
	local mainTankWidth = button.MainTankIcon and button.MainTankIcon:GetWidth() or 12
	local mainTankHeight = button.MainTankIcon and button.MainTankIcon:GetHeight() or 12
	local mainAssistWidth = button.MainAssistIcon and button.MainAssistIcon:GetWidth() or 12
	local mainAssistHeight = button.MainAssistIcon and button.MainAssistIcon:GetHeight() or 12
	local masterLooterWidth = button.MasterLooterIcon and button.MasterLooterIcon:GetWidth() or 12
	local masterLooterHeight = button.MasterLooterIcon and button.MasterLooterIcon:GetHeight() or 12
	local rankRightOffset = -(2 + roleWidth + 5)
	local assignmentRightOffset = rankRightOffset - rankWidth - 2
	local masterLooterRightOffset = assignmentRightOffset - math.max(mainTankWidth, mainAssistWidth) - 2

	if button._bflRankTooltip then
		button._bflRankTooltip:ClearAllPoints()
		button._bflRankTooltip:SetSize(rankWidth, rankHeight)
		button._bflRankTooltip:SetPoint("RIGHT", button, "RIGHT", rankRightOffset, 1)
	end
	if button._bflMainTankTooltip then
		button._bflMainTankTooltip:ClearAllPoints()
		button._bflMainTankTooltip:SetSize(mainTankWidth, mainTankHeight)
		button._bflMainTankTooltip:SetPoint("RIGHT", button, "RIGHT", assignmentRightOffset, 0)
	end
	if button._bflMainAssistTooltip then
		button._bflMainAssistTooltip:ClearAllPoints()
		button._bflMainAssistTooltip:SetSize(mainAssistWidth, mainAssistHeight)
		button._bflMainAssistTooltip:SetPoint("RIGHT", button, "RIGHT", assignmentRightOffset, 0)
	end
	if button._bflMasterLooterTooltip then
		button._bflMasterLooterTooltip:ClearAllPoints()
		button._bflMasterLooterTooltip:SetSize(masterLooterWidth, masterLooterHeight)
		button._bflMasterLooterTooltip:SetPoint("RIGHT", button, "RIGHT", masterLooterRightOffset, 0)
	end
end

local function EnsureRaidAssignmentTooltip(button, texture, storageKey)
	if not (button and texture) then
		return nil
	end
	local hitBox = button[storageKey]
	if hitBox then
		return hitBox
	end
	hitBox = CreateFrame("Frame", nil, button)
	hitBox:EnableMouse(true); if hitBox.SetPassThroughButtons then hitBox:SetPassThroughButtons("LeftButton", "RightButton", "Button3", "Button4", "Button5") end
	hitBox:SetFrameLevel(button:GetFrameLevel() + 3)
	hitBox:SetScript("OnEnter", function(frame)
		RaidFrame:ShowSecureProxyForButton(button)
		if not frame.tooltipText then
			return
		end
		GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
		GameTooltip_AddNormalLine(GameTooltip, frame.tooltipText)
		GameTooltip:Show()
	end)
	hitBox:SetScript("OnLeave", function(frame)
		if GameTooltip:GetOwner() == frame then GameTooltip:Hide() end
		RaidFrame:QueueHoveredSecureProxyRefresh()
	end)
	hitBox:Hide()
	button[storageKey] = hitBox
	PositionRaidAssignmentTooltipHitboxes(button)
	return hitBox
end

local function UpdateRaidAssignmentIcons(
	button,
	rank,
	raidRole,
	everyoneIsAssistant,
	displayMainTankAndAssist,
	isMasterLooter
)
	if not button then
		return
	end
	local rankData
	if rank == 2 then
		rankData = RAID_ASSIGNMENT_ICON_DATA.leader
	elseif rank == 1 or (everyoneIsAssistant and rank ~= 2) then
		rankData = RAID_ASSIGNMENT_ICON_DATA.assistant
	end
	if button.RankIcon then
		if rankData then
			SetRaidAssignmentTexture(button.RankIcon, rankData)
			button.RankIcon:Show()
		else
			button.RankIcon:Hide()
		end
	end

	local showAssignments = displayMainTankAndAssist ~= false
	local mainTankData = showAssignments and raidRole == "MAINTANK" and RAID_ASSIGNMENT_ICON_DATA.mainTank or nil
	if button.MainTankIcon then
		if mainTankData then
			SetRaidAssignmentTexture(button.MainTankIcon, mainTankData)
			button.MainTankIcon:Show()
		else
			button.MainTankIcon:Hide()
		end
	end

	local mainAssistData = showAssignments and raidRole == "MAINASSIST" and RAID_ASSIGNMENT_ICON_DATA.mainAssist or nil
	if button.MainAssistIcon then
		if mainAssistData then
			SetRaidAssignmentTexture(button.MainAssistIcon, mainAssistData)
			button.MainAssistIcon:Show()
		else
			button.MainAssistIcon:Hide()
		end
	end

	local masterLooterData = isMasterLooter and RAID_ASSIGNMENT_ICON_DATA.masterLooter or nil
	if button.MasterLooterIcon then
		if masterLooterData then
			SetRaidAssignmentTexture(button.MasterLooterIcon, masterLooterData)
			button.MasterLooterIcon:Show()
		else
			button.MasterLooterIcon:Hide()
		end
	end

	local rankTooltip = EnsureRaidAssignmentTooltip(button, button.RankIcon, "_bflRankTooltip")
	local tankTooltip = EnsureRaidAssignmentTooltip(button, button.MainTankIcon, "_bflMainTankTooltip")
	local assistTooltip = EnsureRaidAssignmentTooltip(button, button.MainAssistIcon, "_bflMainAssistTooltip")
	local masterLooterTooltip =
		EnsureRaidAssignmentTooltip(button, button.MasterLooterIcon, "_bflMasterLooterTooltip")
	PositionRaidAssignmentTooltipHitboxes(button)
	for _, entry in ipairs({
		{ rankTooltip, rankData },
		{ tankTooltip, mainTankData },
		{ assistTooltip, mainAssistData },
		{ masterLooterTooltip, masterLooterData },
	}) do
		local hitBox, iconData = entry[1], entry[2]
		if hitBox then
			hitBox.tooltipText = iconData and iconData.tooltip() or nil
			hitBox:SetShown(iconData ~= nil)
		end
	end
end

-- ========================================
-- RESPONSIVE LAYOUT (PHASE 4)
-- ========================================

-- Update group layout with proportional scaling (Phase 4)
-- Icons remain 28x28 fixed (user decision: no icon scaling)
function RaidFrame:LayoutGroupVisuals(...)
	if self.layoutRenderer then return self.layoutRenderer.LayoutGroupVisuals(self, ...) end
end

function RaidFrame:UpdateGroupLayout(...)
	if self.layoutRenderer then return self.layoutRenderer.UpdateGroupLayout(self, ...) end
end

function RaidFrame:UpdateControlPanelLayout(...)
	if self.layoutRenderer then return self.layoutRenderer.UpdateControlPanelLayout(self, ...) end
end

-- ========================================
-- SECURE ATTRIBUTES SYSTEM
-- ========================================
-- A secure UIParent proxy forwards right clicks to Blizzard's raid roster
-- button when available. Secure "togglemenu" remains the fallback.

local RAID_SHORTCUT_MODIFIERS = {
	["SHIFT"] = "shift-",
	["CTRL"] = "ctrl-",
	["ALT"] = "alt-",
	["SHIFT-CTRL"] = "shift-ctrl-",
	["SHIFT-ALT"] = "shift-alt-",
	["CTRL-ALT"] = "ctrl-alt-",
}

local RAID_SHORTCUT_BUTTON_IDS = {
	LeftButton = 1,
	RightButton = 2,
	Button3 = 3,
	MiddleButton = 3,
	Button4 = 4,
	Button5 = 5,
}

--- Apply configured shortcuts directly to a raid member button
-- ONLY MainTank/MainAssist via Secure Attributes (native types exist)
-- Promote/Lead handled via OnClick callbacks (no native secure types)

--- Handle Promote/Lead shortcuts via direct function calls
-- Called from OnClick when modifier+button detected
-- Must be called from hardware event to avoid ADDON_ACTION_FORBIDDEN

--- Legacy monolithic proxy attribute updater (disabled)
function RaidFrame:UpdateSecureAttributes_OLD_DISABLED()
	local proxy = self.SecureProxy
	if not proxy then
		return
	end
	if InCombatLockdown() then
		return
	end -- Cannot update in combat

	local DB = BFL and BFL:GetModule("DB")
	local enabled = true -- Global toggle removed, always check individually
	local shortcuts = DB and DB:Get("raidShortcuts") or {}

	-- ALWAYS clear attributes first to ensure clean state
	for _, mod in ipairs({ "", "shift-", "ctrl-", "alt-", "shift-ctrl-", "shift-alt-", "ctrl-alt-" }) do
		for i = 1, 5 do
			proxy:SetAttribute(mod .. "type" .. i, nil)
			proxy:SetAttribute(mod .. "action" .. i, nil)
			proxy:SetAttribute(mod .. "bfl-action" .. i, nil)
			proxy:SetAttribute(mod .. "macrotext" .. i, nil)
		end
	end
	proxy:SetAttribute("*type1", nil)
	proxy:SetAttribute("*type2", "togglemenu") -- Default Right Click Menu
	proxy:SetAttribute("type2", "togglemenu")
	proxy:SetAttribute("*type3", nil)

	-- Track secure buttons to manage PassThrough
	local secureButtons = {}

	-- Apply shortcuts
	for actionKey, data in pairs(shortcuts) do
		-- Check if this specific shortcut is enabled
		if DB:Get("raidShortcutEnabled_" .. actionKey, true) then
			local modifier = data.modifier
			local button = data.button

			if button then
				-- Map to prefix
				local modPrefix = ""
				if modifier == "SHIFT" then
					modPrefix = "shift-"
				elseif modifier == "CTRL" then
					modPrefix = "ctrl-"
				elseif modifier == "ALT" then
					modPrefix = "alt-"
				elseif modifier == "SHIFT-CTRL" then
					modPrefix = "shift-ctrl-"
				elseif modifier == "SHIFT-ALT" then
					modPrefix = "shift-alt-"
				elseif modifier == "CTRL-ALT" then
					modPrefix = "ctrl-alt-"
				end

				-- Map to suffix
				local btnID = 1
				if button == "RightButton" then
					btnID = 2
				elseif button == "Button3" then
					btnID = 3
				elseif button == "Button4" then
					btnID = 4
				elseif button == "Button5" then
					btnID = 5
				end

				-- Apply
				if actionKey == "mainTank" then
					proxy:SetAttribute(modPrefix .. "type" .. btnID, "maintank")
					proxy:SetAttribute(modPrefix .. "action" .. btnID, "toggle")
					secureButtons[button] = true
				elseif actionKey == "mainAssist" then
					proxy:SetAttribute(modPrefix .. "type" .. btnID, "mainassist")
					proxy:SetAttribute(modPrefix .. "action" .. btnID, "toggle")
					secureButtons[button] = true
				elseif actionKey == "lead" then
					proxy:SetAttribute(modPrefix .. "type" .. btnID, "macro")
					-- Use BFL_RaidFrame_SecureProxy global to get the unit from the proxy itself
					proxy:SetAttribute(
						modPrefix .. "macrotext" .. btnID,
						"/run BFL:GetModule('RaidFrame'):PerformCustomAction('lead', BFL_RaidFrame_SecureProxy:GetAttribute('unit'))"
					)
					secureButtons[button] = true
				elseif actionKey == "promote" then
					proxy:SetAttribute(modPrefix .. "type" .. btnID, "macro")
					proxy:SetAttribute(
						modPrefix .. "macrotext" .. btnID,
						"/run BFL:GetModule('RaidFrame'):PerformCustomAction('promote', BFL_RaidFrame_SecureProxy:GetAttribute('unit'))"
					)
					secureButtons[button] = true
				end
			end
		end
	end

	-- Manage PassThroughButtons
	-- CRITICAL DOCUMENTATION (DO NOT CHANGE):
	-- We MUST NOT add "LeftButton" to PassThrough buttons.
	-- 1. The Proxy must Intercept LeftButton to handle Drag & Drop via OnDragStart (Delegation).
	-- 2. If we PassThrough, the Proxy hides immediately on mouse move (drag), causing Drag Stop.
	-- 3. We use a "Locking" strategy: Proxy sets self.isDragging=true to prevent hiding during drag.
	-- 4. Left Click must be "Free" (No Attribute Action) to ensure Drag works reliably. Targeting is handled via PostClick (Out of Combat).
	local pass = {}
	-- if not secureButtons["LeftButton"] then table.insert(pass, "LeftButton") end -- NEVER PASS THROUGH LEFTBUTTON.

	-- Ensure "Free" Left Click (No Attribute)
	-- User Request: "Linksklick hat keine feste Aktion" (Left click has no fixed action)
	if not proxy:GetAttribute("type1") then
		proxy:SetAttribute("type1", nil) -- Explicitly nil to confirm no action
	end

	if proxy.SetPassThroughButtons then
		proxy:SetPassThroughButtons(unpack(pass))
	end
end

--- Execute custom non-secure actions
function RaidFrame:PerformCustomAction(action, unit)
	if BFL:IsActionRestricted() then
		return
	end
	if not unit or not UnitExists(unit) then
		return
	end
	local name = UnitName(unit)
	if IsPendingRaidRosterName(name) then
		return
	end

	if action == "lead" then
		BFL:DebugPrint("Calls PromoteToLeader for unit: " .. tostring(unit) .. " (" .. tostring(name) .. ")")
		BFL.PromoteToLeader(unit)
	elseif action == "promote" then
		if UnitIsGroupAssistant(unit) then
			BFL.DemoteAssistant(unit)
		else
			BFL.PromoteToAssistant(unit)
		end
	end
end

-- ========================================
-- INITIALIZATION
-- ========================================

function RaidFrame:Initialize()
	-- Initialize state
	self.raidMembers = {}
	self.displayList = {}
	self.selectedMember = nil
	self.sortMode = SORT_MODE_GROUP
	self.currentTab = TAB_MODE_ROSTER
	self.savedInstances = {}
	self.displayMainTankAndAssist = true
	self.refreshDebouncer = nil
	self:GetRefreshDebouncer()

	-- Button pool for 8 groups × 5 members
	self.memberButtons = {}
	self.buttonPool = {}

	-- Register events for roster updates
	self:RegisterEvents()

	-- Visual rows own pass-through interactions; SecretValues right-clicks use
	-- the SecureActionButton proxy prepared by UpdateSecureAttributesForButton().

	-- Localize Static UI Elements
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if frame and BFL:LoadSocialView("RaidFrame") then
		self:InitializeMemberButtons()
		-- Localize empty state text
		if frame.NotInRaid then
			frame.NotInRaid:SetText(RAID_DESCRIPTION or L.RAID_NOT_IN_RAID_DETAILS)
		end

		-- Localize control panel buttons
		if frame.ControlPanel and frame.ControlPanel.ConvertToRaidButton then
			frame.ControlPanel.ConvertToRaidButton:SetText(L.RAID_CREATE_BUTTON)
		end
		self:UpdateControlPanel()
		self:UpdateGroupLayout()
		self:UpdateConvertButton()
	end

	-- Hook OnShow to re-render if data changed while hidden
	if BetterFriendsFrame then
		BetterFriendsFrame:HookScript("OnShow", function()
			-- Always update if we have no data, or if dirty flag is set
			if needsRenderOnShow or #self.raidMembers == 0 then
				-- BFL:DebugPrint("|cff00ffffRaidFrame:|r Frame shown - triggering refresh")
				self:OnRaidRosterUpdate()
				-- RefreshRosterView clears the dirty flag only after the Raid tab is visible.
			end
		end)
	end

	-- BFL:DebugPrint("[BFL] RaidFrame initialized")
end

-- ========================================
-- CONVERT BUTTON LOGIC
-- ========================================

--- Update the Convert to Raid/Party button state

function RaidFrame:UpdateConvertButton()
	if not IsRaidFrameVisible() then return end
	local button = BetterFriendsFrame.RaidFrame.ConvertToRaidButton
	if not button then
		return
	end
	if BFL.IsSocialActionRestricted() or not BFL.IsRaidListEnabled() then
		button:Disable()
		button.tooltip = L.GUILD_ACTION_RESTRICTED
		return
	end
	local canControl = self:CanControlRaid() or (not IsInGroup()) -- Can create if solo
	local inRaid = IsInRaid()
	local inGroup = IsInGroup()
	local numMembers = GetNumGroupMembers()

	-- Update Text
	if inRaid then
		button:SetText(L.RAID_CONVERT_TO_PARTY or "Convert to Party")
	else
		button:SetText(L.RAID_CONVERT_TO_RAID or "Convert to Raid")
	end

	-- Update Enabled State
	if inRaid then
		-- Can only convert to party if <= 5 members and is leader
		if canControl and numMembers <= 5 then
			button:Enable()
			button.tooltip = nil
		else
			button:Disable()
			if not canControl then
				button.tooltip = L.RAID_MUST_BE_LEADER or "You must be the leader to do that"
			else
				button.tooltip = L.RAID_CONVERT_TOO_MANY or "Group creates too many players for a party"
			end
		end
	elseif inGroup then
		-- Can convert to raid if leader
		if canControl then
			button:Enable()
			button.tooltip = nil
		else
			button:Disable()
			button.tooltip = L.RAID_MUST_BE_LEADER or "You must be the leader to do that"
		end
	else
		-- Solo - can convert to raid (creates raid of 1) - wait, standard UI allows this?
		-- Yes, "Convert to Raid" is usually available to start a raid group.
		-- Actually, standard UI shows "Convert to Raid" only when in a party.
		-- But let's check standard behavior. Usually needs to be in a group.
		-- If solo, button should probably be disabled or act as "Form Group" (but that's different).

		-- Disable if solo
		button:Disable()
		button.tooltip = L.RAID_ERR_NOT_IN_GROUP or "You are not in a group"
	end
end

--- Handle Convert Button Click
function RaidFrame:ConvertToRaidOrParty()
	if IsInRaid() then
		-- Try to convert to Party
		if not self:ConvertToParty() then
			-- Error handling usually in ConvertToParty return or standard UI error
		end
	else
		-- Try to convert to Raid
		if not self:ConvertToRaid() then
			-- Error handling
		end
	end

	-- Force immediate update
	self:UpdateConvertButton()
end

-- Global Click Handler
function BetterRaidFrame_ConvertToRaidButton_OnClick(self)
	-- Use BFL.RaidFrame reference
	local RaidFrame = BFL:GetModule("RaidFrame")
	if RaidFrame then
		RaidFrame:ConvertToRaidOrParty()
	end
end

function RaidFrame:RegisterEvents()
	local function OnRosterIdentityChanged()
		RaidFrame.secureProxyRosterDirty = true
		RaidFrame:HideSecureProxy()
		RaidFrame:OnRaidRosterUpdate()
	end
	BFL:RegisterEventCallback("RAID_ROSTER_UPDATE", OnRosterIdentityChanged, 50)
	BFL:RegisterEventCallback("GROUP_ROSTER_UPDATE", OnRosterIdentityChanged, 50)

	-- Unit identity can arrive without another roster update.
	BFL:RegisterEventCallback("UNIT_NAME_UPDATE", function(unit)
		if BFL:IsSecret(unit) or type(unit) ~= "string" or RaidFrame.mockEnabled or not IsInGroup() then return end
		if unit == "player" or unit:match("^raid%d+$") or unit:match("^party%d+$") then
			OnRosterIdentityChanged()
		end
	end, 50)

	-- Group events
	BFL:RegisterEventCallback("GROUP_JOINED", function(...)
		RaidFrame:OnGroupJoined(...)
	end, 50)

	BFL:RegisterEventCallback("GROUP_LEFT", function(...)
		RaidFrame:OnGroupLeft(...)
	end, 50)

	-- LFG context controls automatic raid-assignment visibility. The core event
	-- path safely rejects an unknown event on clients that do not expose it and
	-- leaves the older-client assignment behavior unchanged.
	BFL:RegisterEventCallback("LFG_UPDATE", function(...)
		RaidFrame:OnLFGContextUpdate(...)
	end, 50)

	BFL:RegisterEventCallback("PLAYER_ENTERING_WORLD", function(...)
		RaidFrame:OnLFGContextUpdate(...)
	end, 50)

	-- Role assignment events
	BFL:RegisterEventCallback("PLAYER_ROLES_ASSIGNED", function(...)
		RaidFrame:OnRaidRosterUpdate(...)
	end, 50)

	-- Retail 12.1's extracted Blizzard_RaidFrame refreshes the complete roster
	-- for leadership/LFG restrictions and per-unit connection, PvP, or level changes.
	-- These events also exist on supported Classic clients, so the shared
	-- coalesced refresh remains capability-safe without flavor branching.
	for _, event in ipairs({
		"PARTY_LEADER_CHANGED",
		"PARTY_LFG_RESTRICTED",
		"PLAYER_FLAGS_CHANGED",
		"UNIT_CONNECTION",
		"UNIT_FACTION",
		"UNIT_LEVEL",
	}) do
		BFL:RegisterEventCallback(event, function(...)
			RaidFrame:OnRaidRosterUpdate(...)
		end, 50)
	end

	-- Blizzard refreshes group leadership visuals when the loot method changes.
	-- This keeps the Master Looter marker current without waiting for a roster event.
	BFL:RegisterEventCallback("PARTY_LOOT_METHOD_CHANGED", function(...)
		RaidFrame:OnRaidRosterUpdate(...)
	end, 50)

	-- Instance info events
	BFL:RegisterEventCallback("UPDATE_INSTANCE_INFO", function(...)
		RaidFrame:OnInstanceInfoUpdate(...)
	end, 50)

	BFL:RegisterEventCallback("PLAYER_DIFFICULTY_CHANGED", function(...)
		RaidFrame:OnDifficultyChanged(...)
	end, 50)

	-- Ready Check events
	BFL:RegisterEventCallback("READY_CHECK", function(...)
		RaidFrame:OnReadyCheck(...)
	end, 50)

	BFL:RegisterEventCallback("READY_CHECK_CONFIRM", function(...)
		RaidFrame:OnReadyCheckConfirm(...)
	end, 50)

	BFL:RegisterEventCallback("READY_CHECK_FINISHED", function(...)
		RaidFrame:OnReadyCheckFinished(...)
	end, 50)

	-- Phase 8.2: Combat event to clear multi-selections
	BFL:RegisterEventCallback("PLAYER_REGEN_DISABLED", function(...)
		RaidFrame:OnCombatStart(...)
		RaidFrame:UpdateConvertButton()
	end, 50)
	BFL:RegisterEventCallback("PLAYER_REGEN_ENABLED", function()
		RaidFrame:UpdateConvertButton()
		if RaidFrame.PrepareNativeRaidMenuView then
			if IsRaidFrameVisible() then
				RaidFrame:PrepareNativeRaidMenuView()
			else
				RaidFrame:HideNativeRaidMenuView()
			end
			RaidFrame:RefreshHoveredSecureProxy()
		end
	end, 50)

	BFL:RegisterEventCallback("MODIFIER_STATE_CHANGED", function()
		if RaidFrame.SecureProxy and RaidFrame.SecureProxy.visualButton and not InCombatLockdown() then
			RaidFrame:UpdateSecureProxyMouseButtons(RaidFrame.SecureProxy)
		end
	end, 50)
end

-- ========================================
-- ROSTER MANAGER
-- ========================================

--- Update raid member list from WoW API
function RaidFrame:UpdateRaidMembers()
	wipe(self.raidMembers)

	-- Check if we're in a raid
	if not IsInRaid() then
		-- Not in raid - check if in party
		if IsInGroup() then
			-- In party - show party members
			self:UpdatePartyMembers()
		end
		return
	end

	-- Get raid members
	local numMembers = GetNumGroupMembers()

	for i = 1, numMembers do
		local name, rank, subgroup, level, class, fileName, zone, online, isDead, role, isML = GetRaidRosterInfo(i)
		local unit = "raid" .. i
		local hasRosterName = BFL:IsSecret(name) or name ~= nil
		name = ResolveRaidRosterName(unit, name)

		if hasRosterName or name ~= nil then

			local member = {
				index = i,
				name = name or UNKNOWN or "Unknown",
				pendingName = name == nil,
				rank = rank, -- 0 = member, 1 = assistant, 2 = leader
				subgroup = subgroup,
				level = level,
				class = class,
				classFileName = fileName,
				zone = zone,
				online = online,
				isDead = isDead,
				role = role, -- "MAINTANK", "MAINASSIST" or nil (raid assignment)
				isML = isML, -- Is master looter
				unit = unit,
				readyStatus = GetReadyCheckStatus and GetReadyCheckStatus(unit) or nil,
			}

			table.insert(self.raidMembers, member)
		end
	end
end

local function GetPartyMasterLooterID(getLootMethod)
	getLootMethod = getLootMethod or (C_PartyInfo and C_PartyInfo.GetLootMethod)
	if type(getLootMethod) ~= "function" then
		return nil
	end

	local ok, lootMethod, masterLooterPartyID = pcall(getLootMethod)
	local masterLooterMethod = Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter
	local isMasterLoot = lootMethod == "master"
		or (masterLooterMethod ~= nil and lootMethod == masterLooterMethod)
	if not ok or not isMasterLoot then
		return nil
	end
	return masterLooterPartyID
end

--- Update party members (when in party, not raid)
function RaidFrame:UpdatePartyMembers()
	local masterLooterPartyID = GetPartyMasterLooterID()

	-- Player
	local playerName = ResolveRaidRosterName("player", UnitName("player"))
	local playerLevel = UnitLevel("player")
	local playerClass, playerFileName = UnitClass("player")
	local playerRole = UnitGroupRolesAssigned("player")

	table.insert(self.raidMembers, {
		index = 0,
		name = playerName or UNKNOWN or "Unknown",
		pendingName = playerName == nil,
		rank = UnitIsGroupLeader("player") and 2 or 0,
		subgroup = 1,
		level = playerLevel,
		class = playerClass,
		classFileName = playerFileName,
		zone = GetRealZoneText(),
		online = true,
		isDead = UnitIsDead("player"),
		role = playerRole,
		isML = masterLooterPartyID == 0,
		unit = "player",
		readyStatus = GetReadyCheckStatus and GetReadyCheckStatus("player") or nil,
	})

	-- Party members
	for i = 1, GetNumSubgroupMembers() do
		local unit = "party" .. i
		if UnitExists(unit) then
			local name = ResolveRaidRosterName(unit, UnitName(unit))
			local level = UnitLevel(unit)
			local class, fileName = UnitClass(unit)
			local role = UnitGroupRolesAssigned(unit)

			table.insert(self.raidMembers, {
				index = i,
				name = name or UNKNOWN or "Unknown",
				pendingName = name == nil,
				rank = 0,
				subgroup = 1,
				level = level,
				class = class,
				classFileName = fileName,
				zone = GetRealZoneText(),
				online = UnitIsConnected(unit),
				isDead = UnitIsDead(unit),
				role = role,
				isML = masterLooterPartyID == i,
				unit = unit,
				readyStatus = GetReadyCheckStatus and GetReadyCheckStatus(unit) or nil,
			})
		end
	end
end

--- Build sorted display list
function RaidFrame:BuildDisplayList()
	wipe(self.displayList)

	-- Copy members to display list
	for _, member in ipairs(self.raidMembers) do
		table.insert(self.displayList, member)
	end

	-- Sort based on current sort mode
	self:SortDisplayList()
end

--- Sort display list
function RaidFrame:SortDisplayList()
	if self.sortMode == SORT_MODE_GROUP then
		table.sort(self.displayList, RaidSortByGroupThenName)
	elseif self.sortMode == SORT_MODE_NAME then
		table.sort(self.displayList, RaidSortByName)
	elseif self.sortMode == SORT_MODE_CLASS then
		table.sort(self.displayList, RaidSortByClassThenName)
	elseif self.sortMode == SORT_MODE_RANK then
		table.sort(self.displayList, RaidSortByRankThenName)
	end
end

-- ========================================
-- MEMBER BUTTON MANAGEMENT
-- ========================================

--- Cache font settings from DB to avoid repetitive lookups

--- Update all member buttons in the UI

--- Initialize member buttons in all 8 groups

--- Update all member buttons based on current raid roster

--- Update Member Count display
function RaidFrame:UpdateMemberCount()
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not frame or not frame.ControlPanel or not frame.ControlPanel.MemberCount then
		-- BFL:DebugPrint("[BFL] UpdateMemberCount: Frame check failed - frame=" .. tostring(frame) .. ", ControlPanel=" .. tostring(frame and frame.ControlPanel) .. ", MemberCount=" .. tostring(frame and frame.ControlPanel and frame.ControlPanel.MemberCount))
		return
	end

	local numMembers = 0
	if IsInRaid() then
		numMembers = GetNumGroupMembers()
	elseif IsInGroup() then
		numMembers = GetNumSubgroupMembers() + 1 -- +1 for player
	end

	-- Modern intentionally renders a compact text-only count. Keep Legacy's
	-- established inline texture unchanged.
	local FRIEND_ICON = "|TInterface\\FriendsFrame\\UI-Toast-FriendOnlineIcon:16:16|t"
	local modernLayout = IsModernRaidLayout()
	local textToSet = modernLayout and (numMembers .. "/40") or (FRIEND_ICON .. " " .. numMembers .. "/40")
	-- BFL:DebugPrint("[BFL] UpdateMemberCount: Setting text to '" .. textToSet .. "' (numMembers=" .. numMembers .. ")")
	frame.ControlPanel.MemberCount:SetText(textToSet)
	local actualText = frame.ControlPanel.MemberCount:GetText()
	-- BFL:DebugPrint("[BFL] UpdateMemberCount: Actual text after SetText: '" .. tostring(actualText) .. "'")

	-- Trigger layout update to recalculate centering with new string width
	self:UpdateControlPanelLayout()
end

--- Update Control Panel (role summary, member count, assist label)

--- Update a single member button with raid member data
local function UpdateRaidClassIcon(button, memberData)
	if button.ClassIcon then
		local shown = memberData and BFL.ClassUtils:ApplyClassIcon(
			button.ClassIcon, memberData.classFileName, nil, false, "Interface\\WorldStateFrame\\Icons-Classes"
		)
		button.ClassIcon:SetShown(not not shown)
	end
end

-- @param button: The button frame to update
-- @param memberData: Table with member info (name, class, level, rank, role, etc.) - can be nil for empty slot

--- Update combat overlay on all buttons
--- @param inCombat boolean|nil Optional combat state (defaults to InCombatLockdown())

-- ========================================
-- MULTI-SELECT VISUAL HIGHLIGHTS (Phase 8.2)
-- ========================================

--- Set drag highlight on a specific raid member button
--- @param raidIndex number The raid index (raid1 = 1, raid2 = 2, etc.)
--- @param isDragging boolean Whether to show or hide drag highlight

--- Set selection highlight on a specific raid member button
--- @param raidIndex number The raid index (raid1 = 1, raid2 = 2, etc.)
--- @param isSelected boolean Whether to show or hide highlight

--- Get number of raid members
function RaidFrame:GetNumMembers()
	return #self.raidMembers
end

--- Get selected member data
function RaidFrame:GetSelectedMember()
	if not self.selectedMember then
		return nil
	end

	for _, member in ipairs(self.raidMembers) do
		if member.name == self.selectedMember then
			return member
		end
	end

	return nil
end

--- Set selected member
function RaidFrame:SetSelectedMember(name)
	self.selectedMember = name
end

-- ========================================
-- CONTROL PANEL
-- ========================================

--- Check if player can control raid
function RaidFrame:CanControlRaid()
	return UnitIsGroupLeader("player") or (IsInRaid() and UnitIsGroupAssistant("player"))
end

--- Check if player is raid leader
function RaidFrame:IsRaidLeader()
	return UnitIsGroupLeader("player")
end

--- Convert to raid
function RaidFrame:ConvertToRaid()
	if BFL:IsActionRestricted() then
		return false
	end
	if not IsInGroup() then
		return false
	end

	if IsInRaid() then
		return false -- Already in raid
	end

	return BFL.ConvertToRaid()
end

--- Convert to party
function RaidFrame:ConvertToParty()
	if BFL:IsActionRestricted() then
		return false
	end
	if not IsInRaid() then
		return false
	end

	if GetNumGroupMembers() > 5 then
		return false -- Too many members for party
	end

	return BFL.ConvertToParty()
end

--- Initiate ready check
function RaidFrame:DoReadyCheck()
	if BFL:IsActionRestricted() then
		return false
	end
	if not IsInGroup() or not self:CanControlRaid() then
		return false
	end

	local started = BFL.DoReadyCheck()
	return started == true
end

--- Initiate role poll
function RaidFrame:DoRolePoll()
	if not self:CanControlRaid() then
		return false
	end

	InitiateRolePoll()
	return true
end

--- Set raid difficulty
function RaidFrame:SetRaidDifficulty(difficultyID)
	if not self:IsRaidLeader() then
		return false
	end

	SetRaidDifficultyID(difficultyID)
	return true
end

--- Toggle everyone is assistant
function RaidFrame:SetEveryoneIsAssistant(enabled)
	if BFL:IsActionRestricted() then
		return false
	end
	if not self:IsRaidLeader() then
		return false
	end

	return BFL.SetEveryoneIsAssistant(enabled)
end

--- Check if everyone is assistant
function RaidFrame:GetEveryoneIsAssistant()
	return IsEveryoneAssistant()
end

-- ========================================
-- INFO PANEL (SAVED INSTANCES)
-- ========================================

--- Request saved instance info
function RaidFrame:RequestInstanceInfo()
	RequestRaidInfo()
end

--- Update saved instances
function RaidFrame:UpdateSavedInstances()
	wipe(self.savedInstances)

	local numSaved = GetNumSavedInstances()

	for i = 1, numSaved do
		local name, id, reset, difficulty, locked, extended, instanceIDMostSig, isRaid, maxPlayers, difficultyName, numEncounters, encounterProgress =
			GetSavedInstanceInfo(i)

		if name and locked then
			table.insert(self.savedInstances, {
				index = i,
				name = name,
				id = id,
				reset = reset,
				difficulty = difficulty,
				difficultyName = difficultyName,
				locked = locked,
				extended = extended,
				isRaid = isRaid,
				maxPlayers = maxPlayers,
				numEncounters = numEncounters,
				encounterProgress = encounterProgress,
			})
		end
	end

	local numWorldBosses = GetNumSavedWorldBosses and GetNumSavedWorldBosses() or 0
	for i = 1, numWorldBosses do
		local name, worldBossID, reset = GetSavedWorldBossInfo(i)
		if name then
			table.insert(self.savedInstances, {
				index = i,
				name = name,
				id = worldBossID,
				reset = reset,
				locked = true,
				isRaid = true,
				isWorldBoss = true,
			})
		end
	end
end

--- Extend raid lock
function RaidFrame:ExtendRaidLock(instanceIndex)
	if not instanceIndex then
		return false
	end

	SetSavedInstanceExtend(instanceIndex, true)
	return true
end

-- ========================================
-- TAB MANAGEMENT
-- ========================================

--- Switch tabs (Roster / Info)
function RaidFrame:SetTab(tabIndex)
	if tabIndex < TAB_MODE_ROSTER or tabIndex > TAB_MODE_INFO then
		return false
	end

	self.currentTab = tabIndex

	-- Request instance info when switching to info tab
	if tabIndex == TAB_MODE_INFO then
		self:RequestInstanceInfo()
	end

	return true
end

--- Get current tab
function RaidFrame:GetCurrentTab()
	return self.currentTab
end

-- ========================================
-- EVENT HANDLERS
-- ========================================

function RaidFrame:OnRaidRosterUpdate(...)
	-- Visibility Optimization:
	-- If the frame is hidden, we don't need to fetch data or rebuild the list.
	-- Just mark it as dirty so it updates when shown.
	if not IsRaidFrameVisible() then
		needsRenderOnShow = true
		return
	end
	needsRenderOnShow = false

	-- The 12.1.5 TimedSignalMap path reschedules one keyed callback across event
	-- bursts. Classic and older Retail clients use the generation-based fallback.
	local debouncer = self:GetRefreshDebouncer()
	if debouncer then
		debouncer:Schedule(RAID_REFRESH_SIGNAL_KEY, 0.1)
	else
		self:RunScheduledRosterRefresh()
	end
end

RaidFrame.UpdateRaidAssignmentIcons = UpdateRaidAssignmentIcons
RaidFrame.GetPartyMasterLooterID = GetPartyMasterLooterID

function RaidFrame:RunScheduledRosterRefresh()
	if not IsRaidFrameVisible() then
		needsRenderOnShow = true
		return
	end

	self:RefreshRosterView()
	if BetterRaidFrame_Update then
		BetterRaidFrame_Update()
	end
	local gamepad = BFL.IsForever and BFL:GetModule("ForeverGamepad")
	if gamepad then gamepad:OnRaidRowsUpdated() end
end

function RaidFrame:OnGroupJoined(...)
	-- Use the throttled update to ensure data consistency
	self:OnRaidRosterUpdate(...)
end

function RaidFrame:OnGroupLeft(...)
	-- Clear member list
	self:HideSecureProxy()
	if self.HideNativeRaidMenuView then self:HideNativeRaidMenuView() end
	wipe(self.raidMembers)
	wipe(self.displayList)
	self.selectedMember = nil
	if not IsRaidFrameVisible() then
		needsRenderOnShow = true
		return
	end

	-- Update UI to clear buttons
	self:UpdateAllMemberButtons()
	self:UpdateControlPanel()
	self:UpdateGroupLayout()
	self:UpdateConvertButton()

	if BetterRaidFrame_Update then
		BetterRaidFrame_Update()
	end
end

function RaidFrame:OnLFGContextUpdate(...)
	self:OnRaidRosterUpdate(...)
end

function RaidFrame:OnInstanceInfoUpdate(...)
	if not IsRaidFrameVisible() then
		needsRenderOnShow = true
		return
	end
	-- Update saved instances
	self:UpdateSavedInstances()
end

function RaidFrame:OnDifficultyChanged(...)
	-- Difficulty changed - update control panel state
	-- UI will refresh on next render
end

--- Handle Ready Check start
function RaidFrame:OnReadyCheck(initiator, timeLeft)
	if not IsRaidFrameVisible() then
		needsRenderOnShow = true
		return
	end
	-- Mark all members with their current ready check status
	for _, member in ipairs(self.raidMembers) do
		if member.unit then
			local status = GetReadyCheckStatus(member.unit)
			-- Only set status if we don't already have one (CONFIRM event might have fired first)
			if not member.readyStatus then
				-- For offline players, status might be nil initially
				if not member.online and not status then
					member.readyStatus = "waiting"
				else
					member.readyStatus = status or "waiting"
				end
			end
		end
	end

	-- Update all visible buttons
	self:RefreshMemberButtons()
end

--- Handle Ready Check confirmation
function RaidFrame:OnReadyCheckConfirm(unitTarget, isReady)
	if not IsRaidFrameVisible() then
		needsRenderOnShow = true
		return
	end
	-- Find member by unit and update status
	for _, member in ipairs(self.raidMembers) do
		if member.unit == unitTarget then
			-- Get actual status from API (more reliable than event param)
			local status = GetReadyCheckStatus(member.unit)
			member.readyStatus = status or (isReady and "ready" or "notready")
			break
		end
	end

	-- Update all visible buttons
	self:RefreshMemberButtons()
end

--- Handle Ready Check finished
function RaidFrame:OnReadyCheckFinished(preempted)
	if not IsRaidFrameVisible() then
		needsRenderOnShow = true
		return
	end
	-- Clear ready check status after a delay (like Blizzard does)
	C_Timer.After(5, function()
		for _, member in ipairs(self.raidMembers) do
			member.readyStatus = nil
		end

		if IsRaidFrameVisible() then
			self:RefreshMemberButtons()
		else
			needsRenderOnShow = true
		end
	end)
end

function RaidFrame:RefreshClassIcons()
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	local groups = frame and frame.GroupsInset and frame.GroupsInset.GroupsContainer
	if not groups then return end
	for groupIndex = 1, 8 do
		local group = groups["Group" .. groupIndex]
		for slotIndex = 1, 5 do
			local button = group and group["Slot" .. slotIndex]
			if button and button.memberData then UpdateRaidClassIcon(button, button.memberData) end
		end
	end
end

--- Refresh all visible member buttons (for Ready Check updates)
function RaidFrame:RefreshMemberButtons()
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not frame then
		return
	end

	local groupsContainer = frame.GroupsInset and frame.GroupsInset.GroupsContainer
	if not groupsContainer then
		return
	end

	-- Update each group's buttons
	for groupIndex = 1, 8 do
		local groupFrame = groupsContainer["Group" .. groupIndex]
		if groupFrame then
			for slotIndex = 1, 5 do
				local button = groupFrame["Slot" .. slotIndex]
				if button and button.memberData then
					-- Find updated member data from raidMembers
					local memberName = button.memberData.name
					for _, member in ipairs(self.raidMembers) do
						if member.name == memberName then
							-- Update button with fresh member data (including readyStatus)
							button.memberData = member
							self:UpdateMemberButton(button, member)
							break
						end
					end
				end
			end
		end
	end
end

-- ========================================
-- PHASE 8.2: MULTI-SELECT EVENT HANDLERS
-- ========================================

function RaidFrame:MoveSelectedPlayersToGroup(players, targetSubgroup)
	-- Membership can change between Ctrl-click and drop. Use the same roster for capacity and moves.
	local count = GetNumGroupMembers()
	if BFL:IsSecret(count) or not count then
		return
	end
	local groups, names = {}, {}
	local freeSlots = 5
	for i = 1, count do
		local name, _, subgroup = GetRaidRosterInfo(i)
		if BFL:IsSecret(subgroup) or not subgroup then
			return
		end
		groups[i], names[i] = subgroup, name
		if subgroup == targetSubgroup then
			freeSlots = freeSlots - 1
		end
	end

	local movers = {}
	for _, player in ipairs(players) do
		local index = player.raidIndex
		if not groups[index] or ResolveRaidRosterName(player.unit, names[index]) ~= player.name then
			return
		end
		if groups[index] ~= targetSubgroup then
			table.insert(movers, player)
		end
	end
	if #movers == 0 then
		return
	end
	if #movers > freeSlots then
		UIErrorsFrame:AddMessage(
			string.format(L.RAID_ERROR_NOT_ENOUGH_SPACE, #movers, freeSlots, targetSubgroup),
			1.0,
			0.1,
			0.1,
			1.0
		)
		return
	end

	local movedCount = 0
	local failedCount = 0
	for position, player in ipairs(movers) do
		local index = player.raidIndex
		-- An earlier move may have reassigned the remaining raid tokens.
		if position > 1 and not self:GetRaidMenuUnit(player, groups[index]) then
			failedCount = failedCount + #movers - position + 1
			break
		end
		local success = pcall(SetRaidSubgroup, index, targetSubgroup)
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
end

-- Release only the active raid drag. A delayed mouse-up may arrive after combat or a tab change.
function RaidFrame:CancelMemberDrag(owner)
	local drag = BetterRaidFrame_DraggedUnit
	if not drag or (owner and drag.owner ~= owner) then
		return
	end
	BetterRaidFrame_DraggedUnit = nil
	drag.owner:SetScript("OnUpdate", nil)
	if drag.ghost then
		drag.ghost:Hide()
		drag.ghost:ClearAllPoints()
	end
	-- Rows can have changed units since the drag began. Only touch existing textures.
	for _, group in pairs(self.memberButtons or {}) do
		for _, button in pairs(group) do
			if button.DragHighlight then
				button.DragHighlight:Hide()
			end
		end
	end
	return drag
end

function RaidFrame:OnCombatStart()
	self:CancelMemberDrag()
	if BetterRaidFrame_SelectedPlayers and #BetterRaidFrame_SelectedPlayers > 0 then
		-- Clear visual highlights
		for _, playerData in ipairs(BetterRaidFrame_SelectedPlayers) do
			self:SetButtonSelectionHighlight(playerData.raidIndex, false)
		end

		-- Clear state
		BetterRaidFrame_SelectedPlayers = {}

		-- Yellow warning toast
		UIErrorsFrame:AddMessage(L.MSG_MULTI_SELECTION_CLEARED, 1.0, 0.8, 0.0, 1.0)
	end
end

-- Load the internal commands only when invoked in a QA installation.
local function RunMockCommand(msg)
	if BFL:LoadOnDemandAddOn(BFL.DEVTOOLS_ADDON) and RaidFrame.RunMockCommand then
		RaidFrame:RunMockCommand(msg)
	end
end

SLASH_BFLMOCKRAID1 = "/bflmock"
SLASH_BFLRAIDFRAME1 = "/bflraid"
SlashCmdList.BFLMOCKRAID = RunMockCommand
SlashCmdList.BFLRAIDFRAME = RunMockCommand

--- Rebuild the visible raid roster and every UI value derived from it.
--- The caller is responsible for ensuring the Raid frame is visible.
function RaidFrame:RefreshRosterView()
	self.displayMainTankAndAssist = self:ShouldDisplayMainTankAndAssist()
	self:UpdateRaidMembers()
	self:PrepareNativeRaidMenuView()
	self:BuildDisplayList()
	self:UpdateControlPanel()
	self:UpdateGroupLayout()
	self:UpdateConvertButton()
	self.secureProxyRosterDirty = nil
	needsRenderOnShow = false
	return true
end

function RaidFrame:HideSecureProxy()
	if self.secureProxyRefreshTimer then
		self.secureProxyRefreshTimer:Cancel()
		self.secureProxyRefreshTimer = nil
	end
	local proxy = self.SecureProxy
	if not proxy or not proxy.visualButton then return end
	proxy.visualButton = nil
	proxy.unit = nil
	proxy.rosterName = nil
	proxy.groupIndex = nil
	proxy.slotIndex = nil
	if not InCombatLockdown() then
		proxy:Hide()
		proxy:ClearAllPoints()
		proxy:SetAttribute("unit", nil)
		proxy:SetAttribute("type2", nil)
		proxy:SetAttribute("clickbutton2", nil)
	end
end

local function IsBlizzardRaidButtonRestricted(target, method, ...)
	local check = target[method]
	if not check then return false end
	local ok, result = pcall(check, target, ...)
	return not ok or BFL:IsSecret(result) or result == true
end

function RaidFrame:GetRaidMenuUnit(button, expectedSubgroup)
	if not button or BFL:IsSecret(button.pendingName) or button.pendingName or IsPendingRaidRosterName(button.name) then return end
	local member = button.memberData
	if BFL:IsSecret(member) or (member and (type(member) ~= "table" or (issecrettable and issecrettable(member))
		or BFL:IsSecret(member._isMock) or member._isMock))
	then return end
	local unit = button.unit
	local index = not BFL:IsSecret(unit) and type(unit) == "string" and tonumber(unit:match("^raid(%d+)$"))
	if not index or index < 1 or index > RAID_MEMBERS_TO_DISPLAY then return end
	local exists = UnitExists(unit)
	if BFL:IsSecret(exists) or not exists then return end
	local name, _, subgroup = GetRaidRosterInfo(index)
	if expectedSubgroup and (BFL:IsSecret(subgroup) or subgroup ~= expectedSubgroup) then return end
	local rosterName = ResolveRaidRosterName(unit, name)
	if BFL:IsSecret(rosterName) or rosterName ~= button.name then return end
	return unit, index, rosterName
end

function RaidFrame:FindGamepadRaidMember(name)
	for _, group in pairs(self.memberButtons or {}) do
		for _, button in pairs(group) do
			if not BFL:IsSecret(button.name) and button.name == name and button:IsVisible()
				and self:GetRaidMenuUnit(button)
			then return button end
		end
	end
	-- The roster can arrive before the rows have been rebound after a move.
	-- Wait for that refresh while the player is still in the live roster.
	for index = 1, RAID_MEMBERS_TO_DISPLAY do
		local unit = "raid" .. index
		local exists = UnitExists(unit)
		if not BFL:IsSecret(exists) and exists then
			local rosterName = ResolveRaidRosterName(unit, GetRaidRosterInfo(index))
			if not BFL:IsSecret(rosterName) and rosterName == name then return nil, true end
		end
	end
end

-- ========================================
-- PUBLIC API SUMMARY
-- ========================================
--[[
    Initialization:
    - RaidFrame:Initialize()

    Roster Management:
    - RaidFrame:UpdateRaidMembers()
    - RaidFrame:BuildDisplayList()
    - RaidFrame:GetNumMembers()
    - RaidFrame:GetSelectedMember()
    - RaidFrame:SetSelectedMember(name)

    Control Panel:
    - RaidFrame:CanControlRaid()
    - RaidFrame:IsRaidLeader()
    - RaidFrame:ConvertToRaid()
    - RaidFrame:ConvertToParty()
    - RaidFrame:DoReadyCheck()
    - RaidFrame:DoRolePoll()
    - RaidFrame:SetRaidDifficulty(difficultyID)
    - RaidFrame:SetEveryoneIsAssistant(enabled)
    - RaidFrame:GetEveryoneIsAssistant()

    Info Panel:
    - RaidFrame:RequestInstanceInfo()
    - RaidFrame:UpdateSavedInstances()
    - RaidFrame:ExtendRaidLock(instanceIndex)

    Tab Management:
    - RaidFrame:SetTab(tabIndex)
    - RaidFrame:GetCurrentTab()

    Testing:
    - RaidFrame:CreateMockRaidData()
    - /bflmock mock - Slash command
]]

function RaidFrame:ResolveReadyCheckButtonState(enabled, inGroup, inRaid, isLeader, isAssistant, inCombat)
	local shown = enabled == true
	local canControl = isLeader == true or (inRaid == true and isAssistant == true)
	local available = shown and inGroup == true and canControl and inCombat ~= true
	return shown, available
end

BFL.DeferredViewsSources = BFL.DeferredViewsSources or {}
BFL.DeferredViewsSources.RaidFrame = function()
	return FontManager, L, SafeSetFont, SetRoleIconTexture, UpdateRaidAssignmentIcons, UpdateRaidClassIcon
end

BFL.DeferredViewsSources.RaidLayout = function()
	return ApplyModernRaidGroupTitleFont, IsModernRaidLayout, MODERN_RAID_GROUP_HEADER_HEIGHT, PositionRaidAssignmentTooltipHitboxes
end

BFL.DeferredViewsSources = BFL.DeferredViewsSources or {}
BFL.DeferredViewsSources.RaidWindow = function()
	return EnsureRaidAssignmentTooltip, FormatRoleCount, GetRoleIconUseAtlasSize,
		IsBlizzardRaidButtonRestricted, IsModernRaidLayout, IsPendingRaidRosterName, IsRaidFrameVisible, L,
		RAID_PVP_INDICATOR_SIZE, RAID_SHORTCUT_BUTTON_IDS, RAID_SHORTCUT_MODIFIERS, SetModernRoleCountDisplay
end

BFL.DeferredViewsSources.RaidFrameMocks = function()
	return IsModernRaidLayout, SetModernRoleCountDisplay
end

return RaidFrame
