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

function RaidFrame:ShowRaidInfoTooltip(owner)
	if not (owner and BFL_Tooltip) then
		return false
	end
	if not (owner.IsEnabled and not owner:IsEnabled()) then
		return false
	end
	BFL_Tooltip:SetOwner(owner, "ANCHOR_RIGHT")
	BFL_Tooltip:SetText(RAID_INFO or L.RAID_INFO or "Raid Info", 1, 0.82, 0)
	if L.RAID_ERROR_NO_SAVED_INSTANCES then
		BFL_Tooltip:AddLine(L.RAID_ERROR_NO_SAVED_INSTANCES, 0.7, 0.7, 0.7, true)
	end
	BFL_Tooltip:Show()
	return true
end

function RaidFrame:HideRaidInfoTooltip()
	if BFL_Tooltip then
		BFL_Tooltip:Hide()
	end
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
local function GetRoleIconString(role, size)
	size = size or 16
	if BFL.GetRoleIconMarkup then
		return BFL.GetRoleIconMarkup(role, size)
	end
	return ""
end

local function GetRoleIconUseAtlasSize()
	if TextureKitConstants and TextureKitConstants.IgnoreAtlasSize ~= nil then
		return TextureKitConstants.IgnoreAtlasSize
	end
	return false
end

local function SetRoleCountIcon(texture, role)
	if BFL.SetRoleIconTexture then
		BFL.SetRoleIconTexture(texture, role, GetRoleIconUseAtlasSize())
	end
end

local function IsModernRaidLayout()
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	return BFL.IsRetail and FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive()
end

local RAID_PVP_INDICATOR_SIZE = 14

local function GetRaidUnitFrameUtil()
	if RaidFrame._testUnitFrameUtil ~= nil then
		return RaidFrame._testUnitFrameUtil or nil
	end
	return UnitFrameUtil
end

local function HideRaidPvPIndicator(button)
	for _, key in ipairs({ "PvPIcon", "PrestigePortrait", "PrestigeBadge" }) do
		local texture = button and button[key]
		if texture and texture.Hide then
			texture:Hide()
		end
	end
end

function RaidFrame:UpdatePvPIndicator(button, unit)
	if not button or not (button.PvPIcon or button.PrestigePortrait or button.PrestigeBadge) then
		return false
	end

	local api = GetRaidUnitFrameUtil()
	if not unit or not api or type(api.UpdateUnitPvPIndicator) ~= "function" then
		HideRaidPvPIndicator(button)
		return false
	end

	local ok = pcall(api.UpdateUnitPvPIndicator, {
		pvpIcon = button.PvPIcon,
		prestigePortrait = button.PrestigePortrait,
		prestigeBadge = button.PrestigeBadge,
	}, unit, true)
	if not ok then
		HideRaidPvPIndicator(button)
		return false
	end

	-- The secure delegate uses native atlas dimensions for the faction icon.
	-- Restore the compact raid-row dimensions without inspecting secret state.
	for _, key in ipairs({ "PvPIcon", "PrestigePortrait", "PrestigeBadge" }) do
		local texture = button[key]
		if texture and texture.SetSize then
			texture:SetSize(RAID_PVP_INDICATOR_SIZE, RAID_PVP_INDICATOR_SIZE)
		end
	end
	return true
end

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

function RaidFrame:ApplyRoleCountDisplay(roleCount, tanks, healers, damagers, minimumDigits)
	if not roleCount then
		return
	end
	tanks = FormatRoleCount(tanks, minimumDigits)
	healers = FormatRoleCount(healers, minimumDigits)
	damagers = FormatRoleCount(damagers, minimumDigits)

	SetRoleCountIcon(roleCount.TankIcon, "TANK")
	SetRoleCountIcon(roleCount.HealerIcon, "HEALER")
	SetRoleCountIcon(roleCount.DamagerIcon, "DAMAGER")

	if roleCount.TankCount and roleCount.HealerCount and roleCount.DamagerCount then
		roleCount.TankCount:SetText(tanks or 0)
		roleCount.HealerCount:SetText(healers or 0)
		roleCount.DamagerCount:SetText(damagers or 0)
		return
	end

	if roleCount.SetText then
		local iconSize = 14
		local tankIcon = GetRoleIconString("TANK", iconSize)
		local healIcon = GetRoleIconString("HEALER", iconSize)
		local dpsIcon = GetRoleIconString("DAMAGER", iconSize)
		roleCount:SetText(string.format("%s %s  %s %s  %s %s", tankIcon, tanks, healIcon, healers, dpsIcon, damagers))
	end
end

local function GetControlElementWidth(element, fallback)
	if not element then
		return fallback or 0
	end
	if element.GetStringWidth then
		local width = element:GetStringWidth()
		if width and width > 0 then
			return width
		end
	end
	if element.GetWidth then
		local width = element:GetWidth()
		if width and width > 0 then
			return width
		end
	end
	return fallback or 0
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
function RaidFrame:LayoutGroupVisuals(group, width, newButtonHeight, groupHeaderHeight, newButtonGap, modernLayout, sample)
	if group.Background then
		if modernLayout then
			BFL.SetTextureOrAtlas(group.Background, "friends-card-raidBG")
			group.Background:SetVertexColor(1, 1, 1, 1)
			group.Background:Show()
		else
			group.Background:SetTexture(nil)
			group.Background:SetColorTexture(0, 0, 0, 0)
		end
	end

	-- Resize GroupTitle (stays at top)
	if group.GroupTitle then
		group.GroupTitle:ClearAllPoints()
		if modernLayout then
			group.GroupTitle:SetPoint("TOPLEFT", group, "TOPLEFT", 6, -4)
			group.GroupTitle:SetWidth(width - 12)
			group.GroupTitle:SetJustifyH("LEFT")
			ApplyModernRaidGroupTitleFont(group.GroupTitle)
		else
			group.GroupTitle:SetPoint("TOP", group, "TOP", 0, -7)
			group.GroupTitle:SetWidth(width)
			group.GroupTitle:SetJustifyH("CENTER")
			if BetterFriendlistFontNormalSmall then
				group.GroupTitle:SetFontObject(BetterFriendlistFontNormalSmall)
			end
		end
	end

	-- Resize and reposition all 5 member button slots
	for slotNum = 1, 5 do
		local slot = group["Slot" .. slotNum]
		if slot then
			slot:ClearAllPoints()
			slot:SetSize(width - (modernLayout and 8 or 0), newButtonHeight)

			-- Position: first slot below header, others stacked with gaps
			if slotNum == 1 then
				slot:SetPoint("TOP", group, "TOP", 0, -groupHeaderHeight)
			else
				local prevSlot = group["Slot" .. (slotNum - 1)]
				slot:SetPoint("TOP", prevSlot, "BOTTOM", 0, -newButtonGap)
			end

			-- Resize internal button elements (Background, ClassColorTint, etc.)
			if slot.Background then
				slot.Background:ClearAllPoints()
				slot.Background:SetPoint("TOPLEFT", slot, "TOPLEFT", -3, 0)
				slot.Background:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 3, 0)
				slot.Background:SetShown(not modernLayout)
			end

			if slot.ClassColorTint then
				slot.ClassColorTint:ClearAllPoints()
				slot.ClassColorTint:SetPoint("TOPLEFT", slot, "TOPLEFT", 1, -1)
				slot.ClassColorTint:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -1, 1)
			end

			if slot.CombatOverlay then
				slot.CombatOverlay:ClearAllPoints()
				slot.CombatOverlay:SetPoint("TOPLEFT", slot, "TOPLEFT", 1, -1)
				slot.CombatOverlay:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -1, 1)
			end

			-- Scale icons proportionally to button height
			local iconSize = math.max(12, math.min(16, newButtonHeight * 0.8))
			if slot.ClassIcon then
				slot.ClassIcon:SetSize(iconSize, iconSize)
			end
			if slot.RankIcon then
				slot.RankIcon:SetSize(iconSize, iconSize)
			end
			if slot.RoleIcon then
				slot.RoleIcon:SetSize(iconSize, iconSize)
			end
			if not sample then PositionRaidAssignmentTooltipHitboxes(slot) end
		end
	end

end

function RaidFrame:UpdateGroupLayout()
	local frame = BetterFriendsFrame
	if not frame or not frame.RaidFrame then
		return
	end
	local raidFrame = frame.RaidFrame
	self:UpdateEmptyStateLayout()
	local groupsContainer = raidFrame.GroupsInset and raidFrame.GroupsInset.GroupsContainer
	if not groupsContainer then
		return
	end

	-- Get ACTUAL available space from GroupsInset
	local inset = raidFrame.GroupsInset
	if not inset then
		return
	end

	local insetWidth = inset:GetWidth()
	local insetHeight = inset:GetHeight()
	local modernLayout = IsModernRaidLayout()
	local containerWidth = groupsContainer:GetWidth()
	local containerHeight = groupsContainer:GetHeight()
	local layoutWidth = modernLayout and containerWidth > 0 and containerWidth or insetWidth
	local layoutHeight = modernLayout and containerHeight > 0 and containerHeight or insetHeight

	-- PERFY OPTIMIZATION: Modern geometry is driven by the inner container,
	-- whose padding may change independently from the outer inset.
	local roundedWidth = math.floor(layoutWidth + 0.5)
	local roundedHeight = math.floor(layoutHeight + 0.5)
	if self._lastLayoutWidth == roundedWidth
		and self._lastLayoutHeight == roundedHeight
		and self._lastLayoutModern == modernLayout
	then
		-- Dimensions unchanged: skip grid recalculation but still refresh member buttons
		-- (roster data may have changed even if frame size didn't)
		self:UpdateAllMemberButtons()
		return
	end
	self._lastLayoutWidth = roundedWidth
	self._lastLayoutHeight = roundedHeight
	self._lastLayoutModern = modernLayout

	-- GroupsContainer padding (from XML)
	local containerPaddingX = modernLayout and 18 or 20
	local containerPaddingY = modernLayout and 14 or 4

	local availableWidth = modernLayout and containerWidth > 0 and containerWidth or (insetWidth - containerPaddingX)
	local availableHeight = modernLayout and containerHeight > 0 and containerHeight or (insetHeight - containerPaddingY)

	-- BFL:DebugPrint("|cff00ff00=== RaidFrame Layout Debug ===|r")
	-- BFL:DebugPrint(string.format("Frame size: %.1f x %.1f", frame:GetWidth(), frame:GetHeight()))
	-- BFL:DebugPrint(string.format("Inset size: %.1f x %.1f", insetWidth, insetHeight))
	-- BFL:DebugPrint(string.format("Available space: %.1f x %.1f", availableWidth, availableHeight))

	-- Group spacing and structure (from XML)
	local groupGapX = modernLayout and 5 or 4
	local groupGapY = modernLayout and 6 or -5
	local groupHeaderHeight = modernLayout and MODERN_RAID_GROUP_HEADER_HEIGHT or 20
	local buttonHeight = 20 -- Each member button (from XML)
	local buttonGap = modernLayout and 1 or 2
	local groupBottomPadding = modernLayout and 4 or 0
	local numButtons = 5 -- 5 slots per group

	-- DYNAMIC GRID CALCULATION: Find optimal columns/rows for 8 groups
	local totalGroups = 8
	local bestCols = 2
	local bestRows = 4
	local bestGroupWidth = 0
	local bestGroupHeight = 0
	local bestArea = 0 -- Maximize total group area

	-- BFL:DebugPrint("|cffff8800Testing grid configurations:|r")

	-- Try ONLY valid grid configurations that use all 8 groups
	-- Valid layouts: 1×8, 2×4, 4×2, 8×1
	local validLayouts = modernLayout and {
		{ cols = 2, rows = 4 },
	} or {
		{ cols = 1, rows = 8 },
		{ cols = 2, rows = 4 },
		{ cols = 4, rows = 2 },
		{ cols = 8, rows = 1 },
	}

	for _, layout in ipairs(validLayouts) do
		local cols = layout.cols
		local rows = layout.rows

		-- Calculate max group size for this configuration
		local totalGapX = (cols - 1) * groupGapX
		local totalGapY = (rows - 1) * groupGapY

		local maxGroupWidth = (availableWidth - totalGapX) / cols
		local maxGroupHeight = (availableHeight - totalGapY) / rows

		-- Each group needs: header + (5 buttons × buttonHeight) + (4 gaps × buttonGap)
		-- Minimum height: 20 + (5×20) + (4×2) = 128px at scale 1.0
		local minButtonAreaHeight = numButtons * buttonHeight + (numButtons - 1) * buttonGap
		local minGroupHeight = groupHeaderHeight + minButtonAreaHeight -- 20 + 108 = 128px

		-- Check if this configuration provides enough height
		local groupArea = maxGroupWidth * maxGroupHeight

		-- Calculate aspect ratio (width/height) - prefer more vertical layouts
		local aspectRatio = maxGroupWidth / maxGroupHeight

		-- BFL:DebugPrint(string.format("  %dx%d: width=%.1f, height=%.1f (min=%.0f), area=%.0f, ratio=%.2f",
		--     cols, rows, maxGroupWidth, maxGroupHeight, minGroupHeight, groupArea, aspectRatio))

		-- Scoring system for layout selection
		-- Prefer configurations that:
		-- 1. Have the largest area (primary factor)
		-- 2. Meet minimum height requirements (80% of ideal = 102px)
		-- 3. Have reasonable aspect ratios (0.5 to 5.0 for extreme flexibility)
		local minHeightThreshold = minGroupHeight * 0.6 -- Very lenient: 76px minimum
		local isValidHeight = maxGroupHeight >= minHeightThreshold
		local isReasonableRatio = aspectRatio >= 0.5 and aspectRatio <= 5.0

		-- Calculate score: area is primary, but penalize extreme ratios
		local score = groupArea
		if not isValidHeight then
			score = score * 0.5 -- 50% penalty for insufficient height
		end
		if not isReasonableRatio then
			score = score * 0.7 -- 30% penalty for extreme aspect ratio
		end

		-- ALWAYS track the best option, even if not perfect
		if score > bestArea or bestArea == 0 then
			bestArea = score
			bestGroupWidth = maxGroupWidth
			bestGroupHeight = maxGroupHeight
			bestCols = cols
			bestRows = rows
		end
	end

	-- Fallback: If somehow no layout was selected, force 2×4 (most common)
	if bestGroupWidth == 0 or bestGroupHeight == 0 then
		-- BFL:DebugPrint("|cffff0000WARNING: No valid layout found, forcing 2x4 grid|r")
		bestCols = 2
		bestRows = 4
		local totalGapX = (bestCols - 1) * groupGapX
		local totalGapY = (bestRows - 1) * groupGapY
		bestGroupWidth = (availableWidth - totalGapX) / bestCols
		bestGroupHeight = (availableHeight - totalGapY) / bestRows
		bestArea = bestGroupWidth * bestGroupHeight
	end

	-- BFL:DebugPrint(string.format("|cff00ff00Best config: %dx%d grid, groups: %.1fx%.1f (area=%.0f)|r",
	-- 		bestCols, bestRows, bestGroupWidth, bestGroupHeight, bestArea))

	-- Calculate proportional button dimensions
	local newButtonHeight = (bestGroupHeight - groupHeaderHeight - groupBottomPadding - (numButtons - 1) * buttonGap) / numButtons
	local newButtonGap = buttonGap

	-- BFL:DebugPrint(string.format("Button dimensions: %.1fpx height, %.1fpx gap", newButtonHeight, newButtonGap))

	groupsContainer:SetScale(1.0)

	-- Reposition and resize all 8 groups
	for i = 1, totalGroups do
		local group = groupsContainer["Group" .. i]
		if group then
			group:ClearAllPoints()
			group:SetScale(1.0) -- No scaling!

			-- Calculate column and row (0-indexed)
			local col = (i - 1) % bestCols
			local row = math.floor((i - 1) / bestCols)

			local xPos = col * (bestGroupWidth + groupGapX)
			local yPos = -row * (bestGroupHeight + groupGapY)

			group:SetPoint("TOPLEFT", groupsContainer, "TOPLEFT", xPos, yPos)
			group:SetSize(bestGroupWidth, bestGroupHeight)

			self:LayoutGroupVisuals(group, bestGroupWidth, newButtonHeight, groupHeaderHeight, newButtonGap, modernLayout)

			if i == 1 then
				-- BFL:DebugPrint(string.format("Group 1: pos=(%.1f, %.1f), size=%.1fx%.1f, buttonHeight=%.1f",
				-- 	xPos, yPos, bestGroupWidth, bestGroupHeight, newButtonHeight))
			end
		end
	end

	self:UpdateControlPanelLayout()

	-- Refresh all visible member buttons to reflect new sizes
	-- This ensures Name, Level, Icons are repositioned correctly
	self:UpdateAllMemberButtons()
end

function RaidFrame:UpdateControlPanelLayout()
	local frame = BetterFriendsFrame
	if not frame or not frame.RaidFrame then
		-- BFL:DebugPrint("|cffff0000[ControlPanel] BetterFriendsFrame or RaidFrame not found|r")
		return
	end

	local raidFrame = frame.RaidFrame
	local controlPanel = raidFrame.ControlPanel
	if not controlPanel then
		-- BFL:DebugPrint("|cffff0000[ControlPanel] ControlPanel not found|r")
		return
	end
	if IsModernRaidLayout() then
		local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
		if FriendsUI and FriendsUI.ApplyModernRaidGeometry then
			FriendsUI:ApplyModernRaidGeometry()
		end
		return
	end

	-- BFL:DebugPrint(string.format("|cff00ffffBFL:RaidFrame:|r === ControlPanel Layout Calculation ==="))

	-- Get available width from ControlPanel
	local panelWidth = controlPanel:GetWidth()
	local panelHeight = controlPanel:GetHeight()

	-- BFL:DebugPrint(string.format("  ControlPanel size: %.1f x %.1f", panelWidth, panelHeight))

	-- Define layout constants
	-- Keep the Legacy row clear of the portrait when it is visible.
	local checkboxStartX = BFL.IsRetail and -4 or 35
	local portrait = frame.PortraitButton
	local portraitRight = portrait and portrait:IsShown() and portrait:GetRight()
	local panelLeft = portraitRight and controlPanel:GetLeft()
	if panelLeft then
		checkboxStartX = math.max(checkboxStartX, portraitRight - panelLeft + 4)
	end
	local checkboxLabelGap = BFL.IsRetail and 0 or 2
	local buttonRightInset = BFL.IsRetail and -12 or 3
	local centerElementGap = 5 -- Gap between RoleSummary and MemberCount
	local memberCountGap = BFL.IsRetail and 2 or centerElementGap
	local utilityButtonGap = 5
	local utilitySlotWidth = 22

	-- Calculate dynamic Y-offset for vertical centering
	local checkboxHeight = controlPanel.EveryoneAssistCheckbox and controlPanel.EveryoneAssistCheckbox:GetHeight() or 24
	local checkboxYOffset = -((panelHeight - checkboxHeight) / 2) -- Center vertically

	-- Measure actual element sizes
	local checkboxWidth = controlPanel.EveryoneAssistCheckbox and controlPanel.EveryoneAssistCheckbox:GetWidth() or 24
	local assistLabel = controlPanel.EveryoneAssistLabel
	local labelTextWidth = assistLabel and (assistLabel.GetUnboundedStringWidth
		and assistLabel:GetUnboundedStringWidth() or assistLabel:GetStringWidth()) or 100

	-- Reduce button width if needed
	local optimizedButtonWidth = 75
	local hasUtilitySlot = (controlPanel.ReadyCheckButton and controlPanel.ReadyCheckButton:IsShown())
		or (controlPanel.CombatIcon and controlPanel.CombatIcon:IsShown())
	local rightReservedWidth = optimizedButtonWidth
	if hasUtilitySlot then
		rightReservedWidth = rightReservedWidth + utilityButtonGap + utilitySlotWidth
	end

	-- Get actual text widths for center elements
	local roleSummaryWidth = GetControlElementWidth(controlPanel.RoleSummary, 125)
	local memberCountWidth = GetControlElementWidth(controlPanel.MemberCount, 50)
	local centerSectionWidth = roleSummaryWidth + centerElementGap + memberCountWidth

	-- BFL:DebugPrint(string.format("  Measured widths: Checkbox=%.1f, LabelText=%.1f, RightReserved=%.1f",
	--     checkboxWidth, labelTextWidth, rightReservedWidth))
	-- BFL:DebugPrint(string.format("  Center section: RoleSummary=%.1f + gap=%.1f + MemberCount=%.1f = %.1f total",
	--     roleSummaryWidth, centerElementGap, memberCountWidth, centerSectionWidth))

	-- Calculate section boundaries with actual positions
	local rightSectionStart = panelWidth - rightReservedWidth - buttonRightInset
	if BFL.IsRetail and assistLabel then
		local roleSummary = controlPanel.RoleSummary
		local iconRight = roleSummary and roleSummary.DamagerIcon and roleSummary.DamagerIcon:GetRight()
		local roleLeft = iconRight and roleSummary:GetLeft()
		local visibleRoles = roleLeft and iconRight - roleLeft or roleSummaryWidth
		local labelSpace = rightSectionStart - checkboxStartX - checkboxWidth - checkboxLabelGap
			- visibleRoles - memberCountGap - memberCountWidth - 9
		labelTextWidth = math.min(labelTextWidth, math.max(1, labelSpace))
		assistLabel:SetWordWrap(false)
		assistLabel:SetWidth(labelTextWidth)
	end
	local leftSectionEnd = checkboxStartX + checkboxWidth + checkboxLabelGap + labelTextWidth
	local availableCenter = rightSectionStart - leftSectionEnd

	-- Auto-hide Assist Label if space is too tight (Classic fix)
	if not BFL.IsRetail and availableCenter < centerSectionWidth and controlPanel.EveryoneAssistLabel then
		controlPanel.EveryoneAssistLabel:Hide()
		leftSectionEnd = checkboxStartX + checkboxWidth + checkboxLabelGap -- Recalculate boundary
		availableCenter = rightSectionStart - leftSectionEnd
	elseif controlPanel.EveryoneAssistLabel then
		controlPanel.EveryoneAssistLabel:Show()
	end

	-- BFL:DebugPrint(string.format("  Layout boundaries:"))
	-- BFL:DebugPrint(string.format("    Left section: %.1f to %.1f", checkboxStartX, leftSectionEnd))
	-- BFL:DebugPrint(string.format("    Right section: %.1f to %.1f (reserved width=%.1f)", rightSectionStart, panelWidth - buttonRightInset, rightReservedWidth))
	-- BFL:DebugPrint(string.format("    Available center: %.1f (need %.1f) - %s",
	--     availableCenter, centerSectionWidth,
	--     availableCenter >= centerSectionWidth and "|cff00ff00OK|r" or "|cffff0000TIGHT|r"))

	-- Calculate center position (true center of available space)
	local centerStart = leftSectionEnd + math.max(5, (availableCenter - centerSectionWidth) / 2)

	-- Retail packs the visible role cells after Assist All; centering the template's
	-- transparent trailing space pushed both counters toward Ready Check.
	if BFL.IsRetail then
		centerStart = leftSectionEnd + 5
	else
		centerStart = centerStart - 5
	end

	-- BFL:DebugPrint(string.format("  Center section target: x=%.1f to %.1f", centerStart, centerStart + centerSectionWidth))

	-- Reposition EveryoneAssistCheckbox (left side, vertically centered, avoid avatar clipping)
	if controlPanel.EveryoneAssistCheckbox then
		controlPanel.EveryoneAssistCheckbox:ClearAllPoints()
		controlPanel.EveryoneAssistCheckbox:SetPoint(
			"TOPLEFT",
			controlPanel,
			"TOPLEFT",
			checkboxStartX,
			checkboxYOffset
		)
		local actualX, actualY = controlPanel.EveryoneAssistCheckbox:GetCenter()
		-- BFL:DebugPrint(string.format("  ✓ EveryoneAssistCheckbox: Anchored at x=%d, y=%.1f (centered), Center=(%.1f, %.1f)",
		--     checkboxStartX, checkboxYOffset, actualX or -1, actualY or -1))
	end

	-- Reposition EveryoneAssistLabel (right of checkbox)
	if controlPanel.EveryoneAssistLabel then
		controlPanel.EveryoneAssistLabel:ClearAllPoints()
		controlPanel.EveryoneAssistLabel:SetPoint(
			"LEFT",
			controlPanel.EveryoneAssistCheckbox,
			"RIGHT",
			checkboxLabelGap,
			0
		)
		controlPanel.EveryoneAssistLabel:SetJustifyH("LEFT")
		local actualText = controlPanel.EveryoneAssistLabel:GetText()
		-- BFL:DebugPrint(string.format("  ✓ EveryoneAssistLabel: Anchored to checkbox, Text='%s'",
		--     actualText or "nil"))
	end

	-- Reposition RaidInfoButton (right side with reduced width)
	if controlPanel.RaidInfoButton then
		controlPanel.RaidInfoButton:ClearAllPoints()
		controlPanel.RaidInfoButton:SetPoint("TOPRIGHT", controlPanel, "TOPRIGHT", -buttonRightInset, -13)
		if not BFL.IsRetail then
			controlPanel.RaidInfoButton:SetPoint("TOPRIGHT", controlPanel, "TOPRIGHT", 2, -13)
		end
		controlPanel.RaidInfoButton:SetWidth(optimizedButtonWidth) -- Resize button
		local actualX = controlPanel.RaidInfoButton:GetLeft()
		local actualWidth = controlPanel.RaidInfoButton:GetWidth()
		-- BFL:DebugPrint(string.format("  ✓ RaidInfoButton: Width=%.1f (optimized), x=-%.1f from right, Left edge=%.1f",
		--     actualWidth or -1, buttonRightInset, actualX or -1))
	end

	if controlPanel.ReadyCheckButton then
		controlPanel.ReadyCheckButton:ClearAllPoints()
		controlPanel.ReadyCheckButton:SetSize(utilitySlotWidth, utilitySlotWidth)
		controlPanel.ReadyCheckButton:SetPoint("RIGHT", controlPanel.RaidInfoButton, "LEFT", -utilityButtonGap, 0)
	end

	-- Reposition RoleSummary (centered in available space)
	local roleSummary = controlPanel.RoleSummary
	if roleSummary then
		roleSummary:ClearAllPoints()
		-- Anchor to LEFT of panel, then offset to center position
		roleSummary:SetPoint("LEFT", controlPanel, "LEFT", centerStart, 0)
		if roleSummary.SetJustifyH then
			roleSummary:SetJustifyH("LEFT")
		end
	end

	-- Reposition MemberCount (right of RoleSummary with reduced gap)
	if controlPanel.MemberCount then
		local roleAnchor = roleSummary and (BFL.IsRetail and roleSummary.DamagerIcon or roleSummary)
		controlPanel.MemberCount:ClearAllPoints()
		if roleAnchor then
			controlPanel.MemberCount:SetPoint("LEFT", roleAnchor, "RIGHT", memberCountGap, 0)
		else
			-- XML OnLoad may lay out the panel before all child keys are available.
			controlPanel.MemberCount:SetPoint("LEFT", controlPanel, "LEFT", centerStart, 0)
		end
		controlPanel.MemberCount:SetJustifyH("LEFT")

		local actualX = controlPanel.MemberCount:GetLeft()
		local actualText = controlPanel.MemberCount:GetText()
		local actualStringWidth = controlPanel.MemberCount:GetStringWidth()
		-- BFL:DebugPrint(string.format("  ✓ MemberCount: Gap=%.1f, Actual x=%.1f, StringWidth=%.1f, Text='%s'",
		--     centerElementGap, actualX or -1, actualStringWidth, actualText or "nil"))
	end

	-- Reposition CombatIcon (if visible, between counts and button)
	if controlPanel.CombatIcon then
		controlPanel.CombatIcon:ClearAllPoints()
		local utilityCenterOffset = -(utilityButtonGap + (utilitySlotWidth / 2))
		controlPanel.CombatIcon:SetPoint("CENTER", controlPanel.RaidInfoButton, "LEFT", utilityCenterOffset, -1)
		-- BFL:DebugPrint(string.format("  CombatIcon: Anchored to shared utility slot"))
	end

	-- BFL:DebugPrint("|cff00ff00ControlPanel layout completed|r")
end

-- ========================================
-- SECURE ATTRIBUTES SYSTEM
-- ========================================
-- A secure UIParent proxy handles the native raid menu and assignment shortcuts.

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

local function ClearRaidButtonAttributes(button)
	if not button then
		return
	end
	for _, mod in ipairs({ "", "shift-", "ctrl-", "alt-", "shift-ctrl-", "shift-alt-", "ctrl-alt-" }) do
		for i = 1, 5 do
			button:SetAttribute(mod .. "type" .. i, nil)
			button:SetAttribute(mod .. "action" .. i, nil)
			button:SetAttribute(mod .. "macrotext" .. i, nil)
		end
	end
	for i = 1, 5 do
		button:SetAttribute("*type" .. i, nil)
		button:SetAttribute("*action" .. i, nil)
		button:SetAttribute("*macrotext" .. i, nil)
	end
	button:SetAttribute("clickbutton2", nil)
	button:SetAttribute("menu-function", nil)
end

local function ApplyRaidShortcutAttributes(button, shortcuts)
	if not button then
		return
	end

	local DB = BFL and BFL:GetModule("DB")
	if not DB then
		return
	end

	for actionKey, data in pairs(shortcuts or {}) do
		if DB:Get("raidShortcutEnabled_" .. actionKey, true) then
			local btnID = RAID_SHORTCUT_BUTTON_IDS[data.button]
			if btnID and (actionKey == "mainTank" or actionKey == "mainAssist") then
				local modPrefix = RAID_SHORTCUT_MODIFIERS[data.modifier] or ""
				-- Keep the menu, drag-and-drop, and multi-selection bindings reserved.
				if (btnID > 2 or modPrefix ~= "") and (btnID ~= 1 or modPrefix ~= "ctrl-") then
					local action = actionKey == "mainTank" and "maintank" or "mainassist"
					button:SetAttribute(modPrefix .. "type" .. btnID, action)
					button:SetAttribute(modPrefix .. "action" .. btnID, "toggle")
				end
			end
		end
	end
end

--- Apply configured shortcuts directly to a raid member button
-- ONLY MainTank/MainAssist via Secure Attributes (native types exist)
-- Promote/Lead handled via OnClick callbacks (no native secure types)
function RaidFrame:UpdateSecureAttributesForButton(button)
	if not button then
		return
	end
	if InCombatLockdown() then
		return
	end

	-- ClearMockData() removes any prior live attributes before a preview preset
	-- is installed. Do not touch the secure attribute system again while
	-- painting synthetic rows; even nil writes are queued for next-frame secure
	-- processing on Retail 12.1.
	if button.memberData and button.memberData._isMock then
		return
	end

	ClearRaidButtonAttributes(button)

	if not button.unit or button.pendingName or IsPendingRaidRosterName(button.name) then
		button:SetAttribute("unit", nil)
		button:SetAttribute("type2", nil)
		return
	end

	local DB = BFL and BFL:GetModule("DB")
	local shortcuts = DB and DB:Get("raidShortcuts") or {}

	-- Set unit attribute
	button:SetAttribute("unit", button.unit)

	-- CRITICAL: Left Click (type1) MUST be nil for Drag & Drop
	button:SetAttribute("*type1", nil)
	button:SetAttribute("type1", nil)

	-- SecretValues clients use the UIParent proxy for unmodified right-click.
	-- Pre-secret clients keep the visual button's secure togglemenu fallback.
	self:ApplyMemberContextMenuAttributes(button)

	-- Keep the legacy visual fallback on clients without Secret Values.
	if not BFL.HasSecretValues then
		ApplyRaidShortcutAttributes(button, shortcuts)
	end
end

--- Handle Promote/Lead shortcuts via direct function calls
-- Called from OnClick when modifier+button detected
-- Must be called from hardware event to avoid ADDON_ACTION_FORBIDDEN
function RaidFrame:HandleShortcutClick(button, clickedButton, modifier)
	if BFL.IsSocialActionRestricted() then
		return false
	end

	local unit = button.unit
	if BFL:IsSecret(unit) or type(unit) ~= "string" then
		return false
	end
	if button.pendingName or IsPendingRaidRosterName(button.name) then
		return false
	end
	if unit:match("^raid%d+$") and not self:GetRaidMenuUnit(button) then return false end

	local DB = BFL and BFL:GetModule("DB")
	local shortcuts = DB and DB:Get("raidShortcuts") or {}
	local buttonID = RAID_SHORTCUT_BUTTON_IDS[clickedButton]
	if not buttonID then return false end

	-- Check if this modifier+button combination matches a shortcut
	for actionKey, data in pairs(shortcuts) do
		if DB:Get("raidShortcutEnabled_" .. actionKey, true) then
			if data.modifier == modifier and RAID_SHORTCUT_BUTTON_IDS[data.button] == buttonID then
				-- Execute action (ONLY Promote/Lead, MainTank/MainAssist handled via attributes)
				if actionKey == "lead" then
					return BFL.PromoteToLeader(unit)
				elseif actionKey == "promote" then
					local isAssistant = UnitIsGroupAssistant(unit)
					if BFL:IsSecret(isAssistant) then return false end
					if isAssistant then
						return BFL.DemoteAssistant(unit)
					else
						return BFL.PromoteToAssistant(unit)
					end
				end
			end
		end
	end

	return false
end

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

	-- Initialize member buttons (XML templates)
	self:InitializeMemberButtons()

	-- Visual rows own pass-through interactions; SecretValues right-clicks use
	-- the SecureActionButton proxy prepared by UpdateSecureAttributesForButton().

	-- Localize Static UI Elements
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if frame then
		-- Localize empty state text
		if frame.NotInRaid then
			frame.NotInRaid:SetText(RAID_DESCRIPTION or L.RAID_NOT_IN_RAID_DETAILS)
		end

		-- Localize control panel buttons
		if frame.ControlPanel and frame.ControlPanel.ConvertToRaidButton then
			frame.ControlPanel.ConvertToRaidButton:SetText(L.RAID_CREATE_BUTTON)
		end
	end

	-- Initial update of control panel (this will set label too)
	self:UpdateControlPanel()
	self:UpdateGroupLayout() -- Ensure layout matches Mock (responsive sizing)
	self:UpdateConvertButton() -- Initial update of convert button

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
		if IsRaidFrameVisible() then
			RaidFrame:PrepareNativeRaidMenuView()
		else
			RaidFrame:HideNativeRaidMenuView()
		end
		RaidFrame:RefreshHoveredSecureProxy()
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
function RaidFrame:CacheFontSettings(settings)
	-- PERFY OPTIMIZATION: Skip if settings haven't changed
	if self.fontCacheVersion == BFL.SettingsVersion then
		return
	end
	self.fontCacheVersion = BFL.SettingsVersion

	local function Value(key, default)
		if settings then return settings:Get(key, default) end
		local value = BetterFriendlistDB and BetterFriendlistDB[key]
		if value ~= nil then return value end
		return default
	end

	-- Determine default font props
	local defaultFontName, defaultFontSize, defaultFontOutline = _G.GameFontNormal:GetFont()

	-- Raid Name Text Settings
	local fontName = Value("fontRaidName", defaultFontName)
	local fontSize = Value("fontSizeRaidName", defaultFontSize or 10)
	local fontOutline = Value("fontOutlineRaidName", "NORMAL")
	local fontShadow = Value("fontShadowRaidName", false)

	local outlineValue = fontOutline
	if BFL.FontManager and BFL.FontManager.GetFontFlags then
		outlineValue = BFL.FontManager:GetFontFlags(outlineValue)
	end

	-- Resolve path (locale-aware fallback)
	local fontPath = BFL.FontManager:ResolveFontPath(fontName)

	self.fontCache = {
		name = { path = fontPath, size = fontSize, outline = outlineValue, shadow = fontShadow },
	}
end

function RaidFrame:PrepareMemberButtonUpdate()
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not frame then
		return false
	end

	self:CacheFontSettings()
	-- Preview data is not a real roster and must not consult the native raid
	-- assignment state while its synthetic rows are being built.
	self.everyoneIsAssistant = self.mockEnabled and false or IsEveryoneAssistant()

	-- GroupsContainer is inside GroupsInset
	local groupsContainer = frame.GroupsInset and frame.GroupsInset.GroupsContainer
	if not groupsContainer then
		return false
	end

	if not self._membersByGroup then
		self._membersByGroup = {}
		for i = 1, 8 do
			self._membersByGroup[i] = {}
		end
	end
	local membersByGroup = self._membersByGroup
	for i = 1, 8 do
		wipe(membersByGroup[i])
	end

	for _, member in ipairs(self.raidMembers) do
		local subgroup = member.subgroup or 1
		if subgroup >= 1 and subgroup <= 8 then
			-- Get combat role for this member
			if member.unit and not member._isMock then
				member.combatRole = UnitGroupRolesAssigned(member.unit)
			end

			table.insert(membersByGroup[subgroup], member)
		end
	end
	return true
end

function RaidFrame:PrepareMemberButtonGroup(groupIndex)
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	local groupsContainer = frame and frame.GroupsInset and frame.GroupsInset.GroupsContainer
	local members = self._membersByGroup and self._membersByGroup[groupIndex]
	if not groupsContainer or not members then
		return false
	end

	local groupFrame = groupsContainer["Group" .. groupIndex]
	if groupFrame and groupFrame.GroupTitle then
		groupFrame.GroupTitle:SetText(string.format(L.RAID_GROUP_NAME, groupIndex))
	end
	if groupFrame then
		groupFrame:Show()
	end
	return true
end

function RaidFrame:UpdateMemberButtonSlot(groupIndex, slotIndex)
	local members = self._membersByGroup and self._membersByGroup[groupIndex]
	local button = self.memberButtons
		and self.memberButtons[groupIndex]
		and self.memberButtons[groupIndex][slotIndex]
	if not members or not button then
		return false
	end
	self:UpdateMemberButton(button, members[slotIndex])
	return true
end

function RaidFrame:UpdateMemberButtonGroup(groupIndex)
	if not self:PrepareMemberButtonGroup(groupIndex) then
		return false
	end
	for slotIndex = 1, 5 do
		self:UpdateMemberButtonSlot(groupIndex, slotIndex)
	end
	return true
end

--- Update all member buttons in the UI
function RaidFrame:UpdateAllMemberButtons()
	if not self:PrepareMemberButtonUpdate() then
		return
	end
	for groupIndex = 1, 8 do
		self:UpdateMemberButtonGroup(groupIndex)
	end
	self:UpdateCombatOverlay()
	self:QueueHoveredSecureProxyRefresh()
end

--- Initialize member buttons in all 8 groups
function RaidFrame:InitializeMemberButtons()
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not frame then
		return
	end

	local groupsContainer = frame.GroupsContainer or (frame.GroupsInset and frame.GroupsInset.GroupsContainer)
	if not groupsContainer then
		return
	end

	-- Use existing XML template buttons (Slot1-Slot5)
	for groupIndex = 1, 8 do
		local groupFrame = groupsContainer["Group" .. groupIndex]
		if groupFrame then
			-- Set group title
			if groupFrame.GroupTitle then
				groupFrame.GroupTitle:SetText(string.format(L.RAID_GROUP_NAME, groupIndex))
			end

			-- Reference XML template buttons (already created)
			if not self.memberButtons[groupIndex] then
				self.memberButtons[groupIndex] = {}
			end

			for slotIndex = 1, 5 do
				-- Use the XML-defined buttons (Slot1, Slot2, etc.)
				local button = groupFrame["Slot" .. slotIndex]

				-- Store button reference
				if button then
					button.groupIndex = groupIndex
					button.slotIndex = slotIndex
					self.memberButtons[groupIndex][slotIndex] = button
					EnsureRaidAssignmentTooltip(button, button.RankIcon, "_bflRankTooltip")
					EnsureRaidAssignmentTooltip(button, button.MainTankIcon, "_bflMainTankTooltip")
					EnsureRaidAssignmentTooltip(button, button.MainAssistIcon, "_bflMainAssistTooltip")
					EnsureRaidAssignmentTooltip(button, button.MasterLooterIcon, "_bflMasterLooterTooltip")

					-- Note: Secure Proxy Link is handled by BetterRaidMemberButton_OnEnter in RaidFrameCallbacks.lua
					-- We don't need to hook it here anymore.
				end
			end
		end
	end
end

--- Update all member buttons based on current raid roster
function RaidFrame:UpdateMemberButtons()
	return self:UpdateAllMemberButtons()
end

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
function RaidFrame:UpdateControlPanel()
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not frame or not frame.ControlPanel then
		return
	end

	-- BFL:DebugPrint("[BFL] UpdateControlPanel called")

	-- Modern mirrors Blizzard's separate assist icon + short label. Legacy keeps
	-- the established inline icon text.
	if frame.ControlPanel.EveryoneAssistLabel then
		if IsModernRaidLayout() then
			frame.ControlPanel.EveryoneAssistLabel:SetText(ALL_ASSIST_LABEL_SHORT or L.ALL or "All")
		else
			local ASSIST_ICON = "|TInterface\\GroupFrame\\UI-Group-AssistantIcon:14:14|t"
			frame.ControlPanel.EveryoneAssistLabel:SetText(L.ALL .. " " .. ASSIST_ICON)
		end
	end

	-- Update Role Summary
	self:UpdateRoleSummary()

	-- Update Member Count
	self:UpdateMemberCount()
end

function RaidFrame:UpdateRoleSummary()
	local frame = BetterFriendsFrame.RaidFrame
	if not frame or not frame.ControlPanel or not frame.ControlPanel.RoleSummary then
		return
	end

	local tanks = 0
	local healers = 0
	local dps = 0

	-- Count roles from raid members
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local unit = "raid" .. i
			if UnitExists(unit) then
				local role = UnitGroupRolesAssigned(unit)
				if role == "TANK" then
					tanks = tanks + 1
				elseif role == "HEALER" then
					healers = healers + 1
				elseif role == "DAMAGER" then
					dps = dps + 1
				end
			end
		end
	else
		-- Party mode (player + party members)
		local playerRole = UnitGroupRolesAssigned("player")
		if playerRole == "TANK" then
			tanks = tanks + 1
		elseif playerRole == "HEALER" then
			healers = healers + 1
		elseif playerRole == "DAMAGER" then
			dps = dps + 1
		end

		for i = 1, GetNumSubgroupMembers() do
			local unit = "party" .. i
			if UnitExists(unit) then
				local role = UnitGroupRolesAssigned(unit)
				if role == "TANK" then
					tanks = tanks + 1
				elseif role == "HEALER" then
					healers = healers + 1
				elseif role == "DAMAGER" then
					dps = dps + 1
				end
			end
		end
	end

	self:ApplyRoleCountDisplay(frame.ControlPanel.RoleSummary, tanks, healers, dps)
	SetModernRoleCountDisplay(frame.ControlPanel, tanks, healers, dps)

	-- Trigger layout update to recalculate centering with new string width
	self:UpdateControlPanelLayout()
end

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
function RaidFrame:UpdateMemberButton(button, memberData, settingsSample)
	if not button then
		return
	end

	-- Always show button frame (User Request: NEVER hide buttons)
	button:Show()

	-- If no member data, clear content and return
	if not memberData then
		button.memberData = nil

		-- CRITICAL: Clear button properties for callbacks (prevent stale data)
		button.unit = nil
		button.name = nil
		button.raidSlot = nil
		button.pendingName = nil

		-- Fix #53: Clear secure attributes to prevent interaction with Blizzard raid frame
		-- Stale "unit" attributes on empty buttons cause the game's secure action system
		-- to route actions through these buttons, interfering with Blizzard's raid frame
		if not settingsSample and not self.mockEnabled and not InCombatLockdown() then
			button:SetAttribute("unit", nil)
			button:SetAttribute("type2", nil)
		end

		-- Clear visuals
		if button.Name then
			button.Name:SetText("")
		end
		if button.Level then
			button.Level:SetText("")
			button.Level:Hide()
		end
		if button.ClassIcon then
			button.ClassIcon:Hide()
		end
		if button.RankIcon then
			button.RankIcon:Hide()
		end
		if button.RoleIcon then
			button.RoleIcon:Hide()
		end
		if button.MainTankIcon then
			button.MainTankIcon:Hide()
		end
		if button.MainAssistIcon then
			button.MainAssistIcon:Hide()
		end
		if button.MasterLooterIcon then
			button.MasterLooterIcon:Hide()
		end
		if button.ReadyCheckIcon then
			button.ReadyCheckIcon:Hide()
		end
		self:UpdatePvPIndicator(button, nil)
		if button.ClassColorTint then
			button.ClassColorTint:SetColorTexture(0.1, 0.1, 0.1, 0.5)
			button.ClassColorTint:SetShown(false)
		end
		UpdateRaidAssignmentIcons(button, nil, nil, false)

		-- Show "Empty" text
		if button.EmptyText then
			button.EmptyText:SetText(L.EMPTY_TEXT)
			button.EmptyText:Show()
		end

		return
	end

	-- Show button when occupied
	button:Show()

	-- Hide "Empty" text when slot is occupied
	if button.EmptyText then
		button.EmptyText:Hide()
	end

	-- CRITICAL FIX: Reset all visual elements FIRST to prevent stale data display
	-- This fixes issues where old values remain visible after member swap
	if button.Name then
		button.Name:SetText("")
	end
	if button.Level then
		button.Level:SetText("")
		button.Level:Hide()
	end
	if button.ClassIcon then
		button.ClassIcon:Hide()
	end
	if button.RankIcon then
		button.RankIcon:Hide()
	end
	if button.RoleIcon then
		button.RoleIcon:Hide()
	end
	if button.MainTankIcon then
		button.MainTankIcon:Hide()
	end
	if button.MainAssistIcon then
		button.MainAssistIcon:Hide()
	end
	if button.MasterLooterIcon then
		button.MasterLooterIcon:Hide()
	end
	if button.ReadyCheckIcon then
		button.ReadyCheckIcon:Hide()
	end

	-- Store member data in button
	button.memberData = memberData

	-- CRITICAL: Set button properties for callbacks (tooltip, context menu, drag&drop)
	button.unit = memberData.unit
	button.name = memberData.name
	button.raidSlot = memberData.raidIndex
	button.pendingName = memberData.pendingName

	UpdateRaidClassIcon(button, memberData)
	self:UpdatePvPIndicator(button, memberData._isMock and nil or memberData.unit)

	-- Update level
	if button.Level and memberData.level and memberData.level > 0 then
		button.Level:SetText(memberData.level)
		button.Level:Show()
		if FontManager then
			FontManager:ApplyFontSize(button.Level)
		end
	elseif button.Level then
		button.Level:Hide()
	end

	-- Update name with class color
	local classColor = RAID_CLASS_COLORS[memberData.classFileName]
	if classColor then
		if memberData.online then
			if memberData.isDead then
				-- Dead: Red
				button.Name:SetTextColor(RED_FONT_COLOR.r, RED_FONT_COLOR.g, RED_FONT_COLOR.b)
			else
				-- Alive: Class Color
				button.Name:SetTextColor(classColor.r, classColor.g, classColor.b)
			end
		else
			-- Offline: Gray
			button.Name:SetTextColor(GRAY_FONT_COLOR.r, GRAY_FONT_COLOR.g, GRAY_FONT_COLOR.b)
		end
	end
	if button.Name then
		local displayName = memberData.name or ""
		if not BFL.AreRegionalUniqueNamesEnabled() and displayName:find("-") then
			displayName = strsplit("-", displayName)
		end
		button.Name:SetText(displayName)

		-- Apply cached raid font with FontFamily fallback for non-roman alphabets
		if self.fontCache and self.fontCache.name then
			local fc = self.fontCache.name
			if BFL.FontManager and BFL.FontManager.ApplyFont then
				BFL.FontManager:ApplyFont(button.Name, fc.path, fc.size, fc.outline, fc.shadow)
			else
				SafeSetFont(button.Name, fc.path, fc.size, fc.outline)
				if fc.shadow then
					button.Name:SetShadowOffset(1, -1)
				else
					button.Name:SetShadowOffset(0, 0)
				end
			end
		elseif FontManager then
			-- Fallback
			FontManager:ApplyFontSize(button.Name)
		end
	end

	-- Update class color tint overlay (subtle tint over textured background)
	if button.ClassColorTint then
		if classColor and memberData.online then
			button.ClassColorTint:SetColorTexture(classColor.r, classColor.g, classColor.b, 0.3)
		else
			button.ClassColorTint:SetColorTexture(0.1, 0.1, 0.1, 0.5)
		end
		button.ClassColorTint:Show()
	end

	local isEveryoneAssist = self.everyoneIsAssistant
	UpdateRaidAssignmentIcons(
		button,
		memberData.rank,
		memberData.role,
		isEveryoneAssist,
		self.displayMainTankAndAssist ~= false,
		memberData.isML == true
	)

	-- Update Role Icon (Tank/Healer/DPS)
	-- FIX: Always fetch fresh from API if unit available, but keep stored roles for mock preview data
	-- This fixes the combatRole vs role field mismatch after group swaps
	local combatRole
	if memberData._isMock then
		combatRole = memberData.combatRole or memberData.role
	else
		combatRole = memberData.unit and UnitGroupRolesAssigned(memberData.unit) or memberData.combatRole or memberData.role
	end
	if
		combatRole
		and combatRole ~= "NONE"
		and (combatRole == "TANK" or combatRole == "HEALER" or combatRole == "DAMAGER")
	then
		SetRoleIconTexture(button.RoleIcon, combatRole)
		button.RoleIcon:Show()
	else
		button.RoleIcon:Hide()
	end

	-- Update Ready Check Icon (if active)
	if memberData.readyStatus then
		if memberData.readyStatus == "ready" then
			button.ReadyCheckIcon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
			button.ReadyCheckIcon:Show()
		elseif memberData.readyStatus == "notready" then
			button.ReadyCheckIcon:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
			button.ReadyCheckIcon:Show()
		elseif memberData.readyStatus == "waiting" then
			button.ReadyCheckIcon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Waiting")
			button.ReadyCheckIcon:Show()
		end
	else
		button.ReadyCheckIcon:Hide()
	end

	if settingsSample then
		return
	end

	-- Update Combat Overlay (always check, even for filled buttons)
	if button.CombatOverlay then
		local inCombat = InCombatLockdown()
		if inCombat then
			button.CombatOverlay:Show()
		else
			button.CombatOverlay:Hide()
		end
	end

	-- Update visual-row attributes and the data consumed by the secure hover proxy.
	self:UpdateSecureAttributesForButton(button)
end

--- Update combat overlay on all buttons
--- @param inCombat boolean|nil Optional combat state (defaults to InCombatLockdown())
function RaidFrame:UpdateCombatOverlay(inCombat)
	if not self.memberButtons then
		-- BFL:DebugPrint("[BFL] UpdateCombatOverlay: No member buttons")
		return
	end

	-- Use passed parameter or query current state
	local combatState = inCombat
	if combatState == nil then
		combatState = InCombatLockdown()
	end
	local buttonsUpdated = 0

	-- BFL:DebugPrint("[BFL] RaidFrame:UpdateCombatOverlay START - combatState: " .. tostring(combatState) .. " (param was: " .. tostring(inCombat) .. ")")
	-- BFL:DebugPrint("[BFL] memberButtons structure: " .. tostring(self.memberButtons) .. ", type: " .. type(self.memberButtons))

	for groupIndex = 1, 8 do
		if self.memberButtons[groupIndex] then
			-- BFL:DebugPrint("[BFL] Processing group " .. groupIndex)
			for slotIndex = 1, 5 do
				local button = self.memberButtons[groupIndex][slotIndex]
				if button then
					local isShown = button:IsShown()
					-- BFL:DebugPrint("[BFL] Button [" .. groupIndex .. "][" .. slotIndex .. "] - IsShown: " .. tostring(isShown) .. ", HasOverlay: " .. tostring(button.CombatOverlay ~= nil))

					-- Ensure CombatOverlay exists
					if not button.CombatOverlay then
						-- BFL:DebugPrint("[BFL] Button [" .. groupIndex .. "][" .. slotIndex .. "] missing CombatOverlay!")
					else
						if combatState and isShown then
							button.CombatOverlay:Show()
							buttonsUpdated = buttonsUpdated + 1
							-- BFL:DebugPrint("[BFL] Showed overlay on button [" .. groupIndex .. "][" .. slotIndex .. "]")
						else
							button.CombatOverlay:Hide()
							-- BFL:DebugPrint("[BFL] Hid overlay on button [" .. groupIndex .. "][" .. slotIndex .. "] (combatState=" .. tostring(combatState) .. ", isShown=" .. tostring(isShown) .. ")")
						end
					end
				end
			end
		end
	end

	-- BFL:DebugPrint("[BFL] Combat overlay updated on " .. buttonsUpdated .. " buttons (out of 40 possible)")
end

-- ========================================
-- MULTI-SELECT VISUAL HIGHLIGHTS (Phase 8.2)
-- ========================================

--- Set drag highlight on a specific raid member button
--- @param raidIndex number The raid index (raid1 = 1, raid2 = 2, etc.)
--- @param isDragging boolean Whether to show or hide drag highlight
function RaidFrame:SetButtonDragHighlight(raidIndex, isDragging)
	if not self.memberButtons then
		return
	end

	-- Find the button with this raidIndex
	for groupIndex = 1, 8 do
		if self.memberButtons[groupIndex] then
			for slotIndex = 1, 5 do
				local button = self.memberButtons[groupIndex][slotIndex]
				if button and button.unit then
					local buttonRaidIndex = tonumber(string.match(button.unit, "raid(%d+)"))
					if buttonRaidIndex == raidIndex then
						-- Found the button, update highlight
						if not button.DragHighlight then
							-- Create drag highlight texture (same as selection but more visible)
							button.DragHighlight = button:CreateTexture(nil, "OVERLAY")
							button.DragHighlight:SetAllPoints()
							button.DragHighlight:SetColorTexture(1.0, 0.843, 0.0, 0.5) -- Gold with 50% alpha (brighter than selection)
							button.DragHighlight:SetBlendMode("ADD")
						end

						if isDragging then
							button.DragHighlight:Show()
						else
							button.DragHighlight:Hide()
						end
						return
					end
				end
			end
		end
	end
end

--- Set selection highlight on a specific raid member button
--- @param raidIndex number The raid index (raid1 = 1, raid2 = 2, etc.)
--- @param isSelected boolean Whether to show or hide highlight
function RaidFrame:SetButtonSelectionHighlight(raidIndex, isSelected)
	if not self.memberButtons then
		return
	end

	-- Find the button with this raidIndex
	for groupIndex = 1, 8 do
		if self.memberButtons[groupIndex] then
			for slotIndex = 1, 5 do
				local button = self.memberButtons[groupIndex][slotIndex]
				if button and button.unit then
					local buttonRaidIndex = tonumber(string.match(button.unit, "raid(%d+)"))
					if buttonRaidIndex == raidIndex then
						-- Found the button, update highlight
						if button.SelectionHighlight then
							if isSelected then
								button.SelectionHighlight:Show()
							else
								button.SelectionHighlight:Hide()
							end
						else
							-- Create highlight texture if it doesn't exist
							if not button.SelectionHighlight then
								button.SelectionHighlight = button:CreateTexture(nil, "OVERLAY")
								button.SelectionHighlight:SetAllPoints()
								button.SelectionHighlight:SetColorTexture(1.0, 0.843, 0.0, 0.4) -- Gold with 40% alpha
								button.SelectionHighlight:SetBlendMode("ADD")
							end

							if isSelected then
								button.SelectionHighlight:Show()
							else
								button.SelectionHighlight:Hide()
							end
						end
						return
					end
				end
			end
		end
	end
end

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
	self:HideNativeRaidMenuView()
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

-- ========================================
-- PROFESSIONAL MOCK SYSTEM (Debug/Testing)
-- ========================================
--[[
	Purpose: Simulate raid groups for testing RaidFrame functionality
	without requiring actual raid members.
	
	Design Principles:
	1. Mock data follows EXACT WoW raid structure
	2. Realistic player names, classes, and roles
	3. Dynamic updates simulate real raid activity
	4. Event simulation for testing event handlers
	5. Comprehensive presets for different scenarios
	
	Commands:
	- /bflraid mock           - Create 25-player raid (5 groups)
	- /bflraid mock full      - Create full 40-player raid (8 groups)
	- /bflraid mock small     - Create 10-player raid (2 groups)
	- /bflraid mock mythic    - Create 20-player mythic raid (4 groups)
	- /bflraid mock stress    - Create 40 players with rapid changes
	- /bflraid event readycheck - Simulate ready check
	- /bflraid event rolechange - Simulate role changes
	- /bflraid event move      - Simulate player group moves
	- /bflraid config         - Show/set mock configuration
	- /bflraid clear          - Remove mock data
]]

-- ============================================
-- MOCK SYSTEM CONSTANTS
-- ============================================

-- Realistic player names (lore characters + common MMO names)
local MOCK_PLAYER_NAMES = {
	-- Alliance Heroes
	"Anduin",
	"Jaina",
	"Genn",
	"Alleria",
	"Turalyon",
	"Velen",
	"Tyrande",
	"Malfurion",
	"Muradin",
	"Mekkatorque",
	"Aysa",
	"Tess",
	"Shaw",
	"Magni",
	"Khadgar",
	"Valeera",
	-- Horde Heroes
	"Thrall",
	"Baine",
	"Lor'themar",
	"Thalyssra",
	"Gazlowe",
	"Ji",
	"Rokhan",
	"Geya'rah",
	"Calia",
	"Eitrigg",
	"Rexxar",
	"Zekhan",
	"Lilian",
	-- Neutral/Other
	"Chromie",
	"Wrathion",
	"Alexstrasza",
	"Ysera",
	"Nozdormu",
	"Kalecgos",
	"Ebonhorn",
	-- Common MMO-style Names
	"Shadowblade",
	"Lightforge",
	"Stormwind",
	"Ironhammer",
	"Darkflame",
	"Frostweaver",
	"Sunfire",
	"Moonshade",
	"Earthshaker",
	"Windwalker",
	"Bloodfang",
	"Steelclaw",
	"VeryLongNamePleaseTruncateMeCorrectlyOrResizeMeIfYouCanDoThatWithoutBreakingLayout",
	-- Korean
	"달빛기사",
	"불꽃마법사",
	-- Simplified Chinese
	"暴风城勇士",
	"艾泽拉斯",
	-- Traditional Chinese
	"暴風城勇士",
	"艾澤拉斯",
	-- Russian
	"Штормград",
	"Паладин",
}

-- Class data with role assignments
local MOCK_CLASSES = {
	{ name = "Warrior", file = "WARRIOR", roles = { "TANK", "DAMAGER" } },
	{ name = "Paladin", file = "PALADIN", roles = { "TANK", "HEALER", "DAMAGER" } },
	{ name = "Hunter", file = "HUNTER", roles = { "DAMAGER" } },
	{ name = "Rogue", file = "ROGUE", roles = { "DAMAGER" } },
	{ name = "Priest", file = "PRIEST", roles = { "HEALER", "DAMAGER" } },
	{ name = "Shaman", file = "SHAMAN", roles = { "HEALER", "DAMAGER" } },
	{ name = "Mage", file = "MAGE", roles = { "DAMAGER" } },
	{ name = "Warlock", file = "WARLOCK", roles = { "DAMAGER" } },
	{ name = "Monk", file = "MONK", roles = { "TANK", "HEALER", "DAMAGER" } },
	{ name = "Druid", file = "DRUID", roles = { "TANK", "HEALER", "DAMAGER" } },
	{ name = "Demon Hunter", file = "DEMONHUNTER", roles = { "TANK", "DAMAGER" } },
	{ name = "Death Knight", file = "DEATHKNIGHT", roles = { "TANK", "DAMAGER" } },
	{ name = "Evoker", file = "EVOKER", roles = { "HEALER", "DAMAGER" } },
}

-- Zone names for variety
local MOCK_ZONES = {
	"Dornogal",
	"The Ringing Deeps",
	"Hallowfall",
	"Azj-Kahet",
	"Isle of Dorn",
	"City of Threads",
	"Priory of the Sacred Flame",
	"Cinderbrew Meadery",
	"The Stonevault",
	"The Dawnbreaker",
	"Ara-Kara, City of Echoes",
	"Nerub-ar Palace",
	"Grim Batol",
	"Siege of Boralus",
}

-- ============================================
-- MOCK SYSTEM STATE
-- ============================================

RaidFrame.mockEnabled = false -- Is mock mode active?
RaidFrame.mockUpdateTimer = nil -- Timer for dynamic updates
RaidFrame.mockConfig = {
	dynamicUpdates = true, -- Enable/disable dynamic changes
	updateInterval = 5.0, -- Seconds between dynamic updates
	readyCheckDuration = 35, -- Ready check duration (seconds)
}

-- ============================================
-- MOCK MEMBER CREATION
-- ============================================

--[[
	Create a single mock raid member
	@param index: Raid index (1-40)
	@param name: Player name
	@param classInfo: Class data table
	@param subgroup: Group number (1-8)
	@param role: Combat role (TANK, HEALER, DAMAGER, NONE)
	@param rank: Raid rank (0=member, 1=assistant, 2=leader)
	@param options: Additional options (online, isDead, zone, raidRole)
	@return: Member data table
]]
local function CreateMockMember(index, name, classInfo, subgroup, role, rank, options)
	options = options or {}

	return {
		index = index,
		name = name,
		rank = rank or 0,
		subgroup = subgroup,
		level = options.level or 80,
		class = classInfo.name,
		classFileName = classInfo.file,
		zone = options.zone or MOCK_ZONES[math.random(#MOCK_ZONES)],
		online = options.online ~= false, -- Default true
		isDead = options.isDead or false,
		role = options.raidRole or nil, -- MAINTANK, MAINASSIST or nil (from GetRaidRosterInfo)
		combatRole = role, -- TANK, HEALER, DAMAGER, NONE (from UnitGroupRolesAssigned)
		isML = options.isML or false,
		unit = "raid" .. index,
		raidIndex = index,
		-- Mock metadata
		_isMock = true,
		_created = GetTime(),
	}
end

--[[
	Generate a realistic raid composition
	@param numMembers: Total members (10, 20, 25, or 40)
	@return: Array of member data
]]
local function GenerateRaidComposition(numMembers)
	local members = {}
	local usedNames = {}

	-- Determine role counts based on raid size
	local numTanks, numHealers, numDPS
	if numMembers <= 10 then
		numTanks = 2
		numHealers = 2
		numDPS = numMembers - 4
	elseif numMembers <= 20 then
		numTanks = 2
		numHealers = 4
		numDPS = numMembers - 6
	elseif numMembers <= 25 then
		numTanks = 2
		numHealers = 5
		numDPS = numMembers - 7
	else
		numTanks = 2
		numHealers = 8
		numDPS = numMembers - 10
	end

	-- Helper: Get unique name
	local function getUniqueName()
		local name
		local attempts = 0
		repeat
			name = MOCK_PLAYER_NAMES[math.random(#MOCK_PLAYER_NAMES)]
			attempts = attempts + 1
			if attempts > 50 then
				-- Generate numbered name as fallback
				name = "Player" .. math.random(1000, 9999)
				break
			end
		until not usedNames[name]
		usedNames[name] = true
		return name
	end

	-- Helper: Get class for role
	local function getClassForRole(role)
		local validClasses = {}
		for _, classInfo in ipairs(MOCK_CLASSES) do
			for _, classRole in ipairs(classInfo.roles) do
				if classRole == role then
					table.insert(validClasses, classInfo)
					break
				end
			end
		end
		return validClasses[math.random(#validClasses)]
	end

	local index = 1
	local numGroups = math.ceil(numMembers / 5)

	-- Create tanks (Group 1)
	for i = 1, numTanks do
		local name = getUniqueName()
		local classInfo = getClassForRole("TANK")
		local rank = (i == 1) and 2 or 0 -- First tank is leader

		members[index] = CreateMockMember(index, name, classInfo, 1, "TANK", rank, {
			isML = (i == 1), -- Preview the Master Looter marker on the raid leader
			raidRole = (i == 1) and "MAINTANK" or ((i == 2) and "MAINASSIST" or nil), -- First tank = MT, second = MA
		})
		index = index + 1
	end

	-- Create healers (Group 2)
	for i = 1, numHealers do
		local name = getUniqueName()
		local classInfo = getClassForRole("HEALER")
		local rank = (i == 1) and 1 or 0 -- First healer is assistant
		local subgroup = math.min(2, numGroups)

		members[index] = CreateMockMember(index, name, classInfo, subgroup, "HEALER", rank)
		index = index + 1
	end

	-- Forced international names to guarantee non-roman alphabet coverage in previews
	local forcedDPSNames = {
		[1] = "VeryLongNamePleaseTruncateMeCorrectlyOrResizeMeIfYouCanDoThatWithoutBreakingLayout",
		[2] = "달빛기사", -- Korean
		[3] = "暴风城勇士", -- Simplified Chinese
		[4] = "暴風城勇士", -- Traditional Chinese
		[5] = "Штормград", -- Russian
	}

	-- Create DPS (Groups 3-8)
	local currentGroup = 3
	local membersInGroup = 0
	for i = 1, numDPS do
		local name
		if forcedDPSNames[i] then
			-- Force specific names for testing truncation and non-roman alphabets
			name = forcedDPSNames[i]
			usedNames[name] = true
		else
			name = getUniqueName()
		end

		local classInfo = getClassForRole("DAMAGER")
		local rank = (i == 1) and 1 or 0 -- First DPS is assistant

		-- Distribute across groups
		local subgroup = math.min(currentGroup, numGroups)
		members[index] = CreateMockMember(index, name, classInfo, subgroup, "DAMAGER", rank)

		membersInGroup = membersInGroup + 1
		if membersInGroup >= 5 then
			currentGroup = currentGroup + 1
			membersInGroup = 0
		end

		index = index + 1
	end

	-- Add some variety: offline players, dead players
	if numMembers >= 10 then
		-- Make 1-2 players offline
		local offlineCount = math.max(1, math.floor(numMembers / 15))
		for i = 1, offlineCount do
			local randomIndex = math.random(numTanks + numHealers + 1, numMembers) -- Only DPS
			if members[randomIndex] then
				members[randomIndex].online = false
			end
		end

		-- Make 1 player dead (if online)
		local deadIndex = math.random(numTanks + 1, numMembers)
		if members[deadIndex] and members[deadIndex].online then
			members[deadIndex].isDead = true
		end
	end

	return members
end

-- ============================================
-- MOCK PRESET FUNCTIONS
-- ============================================

--[[
	Create standard 25-player raid (Heroic/Normal)
]]
function RaidFrame:CreateMockPreset_Standard(options)
	options = options or {}
	self:ClearMockData()
	self.mockEnabled = true

	self.raidMembers = GenerateRaidComposition(25)

	if not options.deferApply then
		self:ApplyMockData()
	end
	if not options.deferDynamicUpdates then
		self:StartMockDynamicUpdates()
	end

	BFL:DebugPrint("BetterFriendlist Raid: " .. BFL.L.RAID_MOCK_CREATED_25)
	BFL:DebugPrint("  Tanks: 2, Healers: 5, DPS: 18")
	BFL:DebugPrint("  Leader + 2 Assistants assigned")
end

--[[
	Create full 40-player raid (Classic/Large events)
]]
function RaidFrame:CreateMockPreset_Full()
	self:ClearMockData()
	self.mockEnabled = true

	self.raidMembers = GenerateRaidComposition(40)

	self:ApplyMockData()
	self:StartMockDynamicUpdates()

	BFL:DebugPrint("BetterFriendlist Raid: " .. BFL.L.RAID_MOCK_CREATED_40)
	BFL:DebugPrint("  Tanks: 2, Healers: 8, DPS: 30")
	BFL:DebugPrint("  Full scrollbar test!")
end

--[[
	Create small 10-player raid (Flex minimum)
]]
function RaidFrame:CreateMockPreset_Small()
	self:ClearMockData()
	self.mockEnabled = true

	self.raidMembers = GenerateRaidComposition(10)

	self:ApplyMockData()
	self:StartMockDynamicUpdates()

	BFL:DebugPrint("BetterFriendlist Raid: " .. BFL.L.RAID_MOCK_CREATED_10)
	BFL:DebugPrint("  Tanks: 2, Healers: 2, DPS: 6")
end

--[[
	Create 20-player mythic raid
]]
function RaidFrame:CreateMockPreset_Mythic()
	self:ClearMockData()
	self.mockEnabled = true

	self.raidMembers = GenerateRaidComposition(20)

	self:ApplyMockData()
	self:StartMockDynamicUpdates()

	BFL:DebugPrint("BetterFriendlist Raid: " .. BFL.L.RAID_MOCK_CREATED_MYTHIC)
	BFL:DebugPrint("  Tanks: 2, Healers: 4, DPS: 14")
	BFL:DebugPrint("  Mythic composition!")
end

--[[
	Create stress test with rapid changes
]]
function RaidFrame:CreateMockPreset_Stress()
	self:ClearMockData()
	self.mockEnabled = true

	self.raidMembers = GenerateRaidComposition(40)

	-- Override config for stress test
	self.mockConfig.updateInterval = 1.0 -- Very fast updates

	self:ApplyMockData()
	self:StartMockDynamicUpdates()

	BFL:DebugPrint("BetterFriendlist Raid: " .. BFL.L.RAID_MOCK_STRESS)
	BFL:DebugPrint(BFL.L.RAID_WARN_CPU)
end

-- ============================================
-- MOCK DATA APPLICATION
-- ============================================

--[[
	Apply mock data to the UI
]]
local MOCK_DATA_APPLY_PHASES = {
	"build_display",
	"member_buttons",
	"visibility",
	"control_panel",
	"button_visuals",
	"layout",
}

function RaidFrame:GetMockDataApplyPhases()
	return MOCK_DATA_APPLY_PHASES
end

function RaidFrame:ApplyMockDataPhase(phase)
	if phase == "build_display" then
		self:BuildDisplayList()
		return
	elseif phase == "member_buttons" then
		self:UpdateAllMemberButtons()
		return
	end

	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not frame then
		return
	end

	if phase == "visibility" then
		if frame.NotInRaid then
			frame.NotInRaid:Hide()
		end
		if frame.GroupsInset and frame.GroupsInset.GroupsContainer then
			frame.GroupsInset.GroupsContainer:Show()
		end
	elseif phase == "control_panel" then
		self:UpdateMockControlPanel()
	elseif phase == "button_visuals" then
		self:FixMockButtonVisuals()
	elseif phase == "layout" then
		self:UpdateGroupLayout()
	end
end

function RaidFrame:ApplyMockData()
	for _, phase in ipairs(MOCK_DATA_APPLY_PHASES) do
		self:ApplyMockDataPhase(phase)
	end
end

--[[
	Update control panel for mock data
]]
function RaidFrame:UpdateMockControlPanel()
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not frame or not frame.ControlPanel then
		return
	end

	local controlPanel = frame.ControlPanel

	-- Show all control panel elements
	if controlPanel.EveryoneAssistCheckbox then
		controlPanel.EveryoneAssistCheckbox:Show()
	end
	if controlPanel.EveryoneAssistLabel then
		controlPanel.EveryoneAssistLabel:Show()
		if IsModernRaidLayout() then
			controlPanel.EveryoneAssistLabel:SetText(ALL_ASSIST_LABEL_SHORT or ALL or "All")
		else
			local ASSIST_ICON = "|TInterface\\GroupFrame\\UI-Group-AssistantIcon:14:14|t"
			controlPanel.EveryoneAssistLabel:SetText("All " .. ASSIST_ICON)
		end
	end

	-- Update member count
	if controlPanel.MemberCount then
		controlPanel.MemberCount:Show()
		local FRIEND_ICON = "|TInterface\\FriendsFrame\\UI-Toast-FriendOnlineIcon:16:16|t"
		local modernLayout = IsModernRaidLayout()
		controlPanel.MemberCount:SetText(
			modernLayout and (#self.raidMembers .. "/40") or (FRIEND_ICON .. " " .. #self.raidMembers .. "/40")
		)
	end

	-- Update role summary
	if controlPanel.RoleSummary then
		controlPanel.RoleSummary:Show()

		local tanks, healers, dps = 0, 0, 0
		for _, member in ipairs(self.raidMembers) do
			if member.combatRole == "TANK" then
				tanks = tanks + 1
			elseif member.combatRole == "HEALER" then
				healers = healers + 1
			elseif member.combatRole == "DAMAGER" then
				dps = dps + 1
			end
		end

		local minimumDigits
		local PreviewMode = BFL:GetModule("PreviewMode")
		if PreviewMode and PreviewMode.IsComponentEnabled and PreviewMode:IsComponentEnabled("raid") then
			minimumDigits = 2
		end

		self:ApplyRoleCountDisplay(controlPanel.RoleSummary, tanks, healers, dps, minimumDigits)
		SetModernRoleCountDisplay(controlPanel, tanks, healers, dps, minimumDigits)
	end

	-- Trigger layout update
	self:UpdateControlPanelLayout()
end

--[[
	Fix button visuals for mock data
]]
function RaidFrame:FixMockButtonVisuals()
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not frame then
		return
	end

	local groupsContainer = frame.GroupsInset and frame.GroupsInset.GroupsContainer
	if not groupsContainer then
		return
	end

	for groupIndex = 1, 8 do
		local groupFrame = groupsContainer["Group" .. groupIndex]
		if groupFrame then
			for slotIndex = 1, 5 do
				local button = groupFrame["Slot" .. slotIndex]
				if button then
					-- Show ALL slots
					button:Show()

					if button.memberData then
						-- Occupied slot
						if button.EmptyText then
							button.EmptyText:Hide()
						end

						-- Background alpha
						if button.Background then
							button.Background:SetAlpha(button.memberData.online and 0.5 or 0.3)
						end

						-- Class color tint
						if button.ClassColorTint then
							local classColor = RAID_CLASS_COLORS[button.memberData.classFileName]
							if classColor and button.memberData.online then
								button.ClassColorTint:SetColorTexture(classColor.r, classColor.g, classColor.b, 0.3)
							else
								button.ClassColorTint:SetColorTexture(0.1, 0.1, 0.1, 0.5)
							end
						end
					else
						-- Empty slot
						if button.EmptyText then
							button.EmptyText:Show()
						end
						if button.Name then
							button.Name:SetText("")
						end
						if button.Level then
							button.Level:SetText("")
						end
						if button.ClassIcon then
							button.ClassIcon:Hide()
						end
						if button.RankIcon then
							button.RankIcon:Hide()
						end
						if button.RoleIcon then
							button.RoleIcon:Hide()
						end
						if button.MainTankIcon then
							button.MainTankIcon:Hide()
						end
						if button.MainAssistIcon then
							button.MainAssistIcon:Hide()
						end
						if button.MasterLooterIcon then
							button.MasterLooterIcon:Hide()
						end
						if button.ClassColorTint then
							button.ClassColorTint:SetColorTexture(0.1, 0.1, 0.1, 0.3)
						end
					end
				end
			end
		end
	end
end

-- ============================================
-- DYNAMIC UPDATE SYSTEM
-- ============================================

--[[
	Start timer for dynamic mock updates
]]
function RaidFrame:StartMockDynamicUpdates()
	if self.mockUpdateTimer then
		self.mockUpdateTimer:Cancel()
	end

	if not self.mockConfig.dynamicUpdates then
		return
	end

	self.mockUpdateTimer = C_Timer.NewTicker(self.mockConfig.updateInterval, function()
		self:ProcessMockDynamicUpdate()
	end)

	-- BFL:DebugPrint("|cff00ff00RaidFrame Mock:|r Dynamic updates started (interval: " .. self.mockConfig.updateInterval .. "s)")
end

--[[
	Process one cycle of dynamic updates
]]
function RaidFrame:ProcessMockDynamicUpdate()
	if not self.mockEnabled or not self.mockConfig.dynamicUpdates then
		return
	end

	-- Safety check: Need at least 3 members for meaningful updates
	local memberCount = #self.raidMembers
	if memberCount < 3 then
		return
	end

	local updated = false
	local updateType = math.random(1, 100)

	if updateType <= 20 then
		-- 20% chance: Player goes offline/online
		local memberIndex = math.random(3, memberCount) -- Skip tanks
		local member = self.raidMembers[memberIndex]
		if member then
			member.online = not member.online
			member.isDead = false -- Coming online = alive
			updated = true
			-- BFL:DebugPrint(string.format("|cff00ff00Mock Update:|r %s is now %s",
			-- 	member.name, member.online and "online" or "offline"))
		end
	elseif updateType <= 35 then
		-- 15% chance: Player dies/revives
		local memberIndex = math.random(3, memberCount)
		local member = self.raidMembers[memberIndex]
		if member and member.online then
			member.isDead = not member.isDead
			updated = true
			-- BFL:DebugPrint(string.format("|cff00ff00Mock Update:|r %s %s",
			-- 	member.name, member.isDead and "died" or "revived"))
		end
	elseif updateType <= 50 then
		-- 15% chance: Player changes zone
		local memberIndex = math.random(1, memberCount)
		local member = self.raidMembers[memberIndex]
		if member and member.online then
			member.zone = MOCK_ZONES[math.random(#MOCK_ZONES)]
			updated = true
			-- BFL:DebugPrint(string.format("|cff00ff00Mock Update:|r %s moved to %s",
			-- 	member.name, member.zone))
		end
	elseif updateType <= 60 then
		-- 10% chance: Player swaps groups
		if memberCount >= 10 then
			local memberIndex = math.random(3, memberCount)
			local member = self.raidMembers[memberIndex]
			if member then
				local numGroups = math.ceil(memberCount / 5)
				local newGroup = math.random(1, numGroups)
				if newGroup ~= member.subgroup then
					member.subgroup = newGroup
					updated = true
					-- BFL:DebugPrint(string.format("|cff00ff00Mock Update:|r %s moved to Group %d",
					-- 	member.name, newGroup))
				end
			end
		end
	end
	-- 40% chance: Nothing happens (realistic idle time)

	if updated then
		self:BuildDisplayList()
		self:UpdateMemberButtons()
		self:FixMockButtonVisuals()
		self:UpdateMockControlPanel()
	end
end

-- ============================================
-- EVENT SIMULATION
-- ============================================

--[[
	Simulate a ready check
]]
function RaidFrame:SimulateReadyCheck()
	if not self.mockEnabled or #self.raidMembers == 0 then
		BFL:DebugPrint(BFL.L.RAID_NO_MOCK_DATA)
		return
	end

	BFL:DebugPrint("BetterFriendlist Raid: " .. BFL.L.RAID_SIM_READY_CHECK)

	-- Set all online members to "waiting"
	for _, member in ipairs(self.raidMembers) do
		if member.online then
			member.readyStatus = "waiting"
		end
	end
	self:RefreshMemberButtons()

	-- Gradually confirm players
	local confirmedCount = 0
	local totalOnline = 0
	for _, member in ipairs(self.raidMembers) do
		if member.online then
			totalOnline = totalOnline + 1
		end
	end

	-- Confirm players over 8 seconds
	for i, member in ipairs(self.raidMembers) do
		if member.online then
			local delay = math.random(1, 80) / 10 -- 0.1 to 8.0 seconds
			C_Timer.After(delay, function()
				if not self.mockEnabled then
					return
				end

				-- 90% ready, 10% not ready
				if math.random(1, 100) <= 90 then
					member.readyStatus = "ready"
				else
					member.readyStatus = "notready"
				end
				self:RefreshMemberButtons()
			end)
		end
	end

	-- Clear ready check after duration
	C_Timer.After(self.mockConfig.readyCheckDuration, function()
		if not self.mockEnabled then
			return
		end

		local ready, notReady = 0, 0
		for _, member in ipairs(self.raidMembers) do
			if member.readyStatus == "ready" then
				ready = ready + 1
			elseif member.readyStatus == "notready" then
				notReady = notReady + 1
			end
			member.readyStatus = nil
		end
		self:RefreshMemberButtons()

		BFL:DebugPrint(string.format("BetterFriendlist Raid: Ready Check finished: %d ready, %d not ready", ready, notReady))
	end)
end

--[[
	Simulate role changes
]]
function RaidFrame:SimulateRoleChanges()
	if not self.mockEnabled or #self.raidMembers == 0 then
		BFL:DebugPrint(BFL.L.RAID_NO_MOCK_DATA)
		return
	end

	local changed = 0
	for _, member in ipairs(self.raidMembers) do
		-- 30% chance to change role (if class supports multiple)
		if math.random(1, 100) <= 30 then
			local classInfo
			for _, c in ipairs(MOCK_CLASSES) do
				if c.file == member.classFileName then
					classInfo = c
					break
				end
			end

			if classInfo and #classInfo.roles > 1 then
				local newRole = classInfo.roles[math.random(#classInfo.roles)]
				if newRole ~= member.combatRole then
					member.role = newRole
					member.combatRole = newRole
					changed = changed + 1
				end
			end
		end
	end

	self:BuildDisplayList()
	self:UpdateMemberButtons()
	self:FixMockButtonVisuals()
	self:UpdateMockControlPanel()

	BFL:DebugPrint(string.format("BetterFriendlist Raid: Simulated %d role changes", changed))
end

--[[
	Simulate group moves (shuffle players)
]]
function RaidFrame:SimulateGroupMoves()
	if not self.mockEnabled or #self.raidMembers == 0 then
		BFL:DebugPrint(BFL.L.RAID_NO_MOCK_DATA)
		return
	end

	local numGroups = math.ceil(#self.raidMembers / 5)
	local moved = 0

	for _, member in ipairs(self.raidMembers) do
		-- 40% chance to move (skip leader)
		if member.rank ~= 2 and math.random(1, 100) <= 40 then
			local newGroup = math.random(1, numGroups)
			if newGroup ~= member.subgroup then
				member.subgroup = newGroup
				moved = moved + 1
			end
		end
	end

	self:BuildDisplayList()
	self:UpdateMemberButtons()
	self:FixMockButtonVisuals()

	BFL:DebugPrint(string.format("BetterFriendlist Raid: Moved %d players to different groups", moved))
end

-- ============================================
-- MOCK DATA MANAGEMENT
-- ============================================

--[[
	Clear all mock data and stop timers
]]
function RaidFrame:ClearMockData()
	-- Stop dynamic update timer
	if self.mockUpdateTimer then
		self.mockUpdateTimer:Cancel()
		self.mockUpdateTimer = nil
	end

	-- Reset config to defaults
	self.mockConfig.updateInterval = 5.0

	-- Clear state
	self.mockEnabled = false
	wipe(self.raidMembers)
	wipe(self.displayList)
	self.selectedMember = nil

	-- Reset all buttons
	if self.memberButtons then
		for groupIndex = 1, 8 do
			if self.memberButtons[groupIndex] then
				for slotIndex = 1, 5 do
					local button = self.memberButtons[groupIndex][slotIndex]
					if button then
						button.memberData = nil
						button.unit = nil
						button.name = nil
						button.raidSlot = nil
						button.pendingName = nil
						self:UpdateSecureAttributesForButton(button)
					end
				end
			end
		end
	end

	-- Update UI to show "Not in Raid" if applicable
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if frame then
		if not IsInRaid() and not IsInGroup() then
			if frame.NotInRaid then
				frame.NotInRaid:Show()
			end
			if frame.GroupsInset and frame.GroupsInset.GroupsContainer then
				frame.GroupsInset.GroupsContainer:Hide()
			end
		end
	end

	-- BFL:DebugPrint("|cff00ff00RaidFrame Mock:|r Cleared all mock data")
	BFL:DebugPrint("BetterFriendlist Raid: " .. BFL.L.RAID_MOCK_CLEARED)
end

-- ============================================
-- SLASH COMMAND HANDLER
-- ============================================

-- /bflmock is an alias for /bflraid.
SLASH_BFLMOCKRAID1 = "/bflmock"
SLASH_BFLRAIDFRAME1 = "/bflraid"
SlashCmdList["BFLMOCKRAID"] = function(msg)
	SlashCmdList["BFLRAIDFRAME"](msg)
end

SlashCmdList["BFLRAIDFRAME"] = function(msg)
	local args = {}
	for word in msg:gmatch("%S+") do
		table.insert(args, word)
	end

	local cmd = args[1] and args[1]:lower() or "help"

	if cmd == "storyoverride" then
		local FriendsUI = BFL:GetModule("FriendsUI")
		if not (FriendsUI and FriendsUI.SetStoryRaidTabOverrideEnabled) then
			if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
				DEFAULT_CHAT_FRAME:AddMessage("|cffff0000[BetterFriendlist Internal]|r Story raid override is unavailable on this client.")
			end
			return
		end
		local enabled = not FriendsUI:IsStoryRaidTabOverrideEnabled()
		FriendsUI:SetStoryRaidTabOverrideEnabled(enabled)
		if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
			DEFAULT_CHAT_FRAME:AddMessage(
				"|cff00ccff[BetterFriendlist Internal]|r Story raid tab override "
					.. (enabled and "|cff00ff00enabled|r" or "|cffff0000disabled|r")
					.. " for this session."
			)
		end
	elseif cmd == "mock" then
		local subCmd = args[2] and args[2]:lower() or "standard"

		if subCmd == "full" or subCmd == "40" then
			RaidFrame:CreateMockPreset_Full()
		elseif subCmd == "small" or subCmd == "10" then
			RaidFrame:CreateMockPreset_Small()
		elseif subCmd == "mythic" or subCmd == "20" then
			RaidFrame:CreateMockPreset_Mythic()
		elseif subCmd == "stress" then
			RaidFrame:CreateMockPreset_Stress()
		else
			RaidFrame:CreateMockPreset_Standard()
		end
	elseif cmd == "event" then
		local eventType = args[2] and args[2]:lower() or "help"

		if eventType == "readycheck" or eventType == "ready" then
			RaidFrame:SimulateReadyCheck()
		elseif eventType == "rolechange" or eventType == "role" or eventType == "roles" then
			RaidFrame:SimulateRoleChanges()
		elseif eventType == "move" or eventType == "shuffle" then
			RaidFrame:SimulateGroupMoves()
		else
			BFL:DebugPrint(BFL.L.RAID_EVENT_COMMANDS)
			BFL:DebugPrint("  |cffffcc00/bflraid event readycheck|r - Simulate ready check")
			BFL:DebugPrint("  |cffffcc00/bflraid event rolechange|r - Simulate role changes")
			BFL:DebugPrint("  |cffffcc00/bflraid event move|r - Shuffle players between groups")
		end
	elseif cmd == "config" then
		local setting = args[2] and args[2]:lower()
		local value = args[3]

		if setting == "dynamic" then
			RaidFrame.mockConfig.dynamicUpdates = (value == "on" or value == "true" or value == "1")
			BFL:DebugPrint(
				"|cff00ff00BetterFriendlist Raid:|r "
					.. string.format(BFL.L.RAID_DYN_UPDATES, RaidFrame.mockConfig.dynamicUpdates and "ON" or "OFF")
			)
		elseif setting == "interval" then
			local interval = tonumber(value) or 5.0
			RaidFrame.mockConfig.updateInterval = math.max(1.0, interval)
			BFL:DebugPrint(
				"|cff00ff00BetterFriendlist Raid:|r "
					.. string.format(BFL.L.RAID_UPDATE_INTERVAL, RaidFrame.mockConfig.updateInterval)
			)
		else
			BFL:DebugPrint(BFL.L.RAID_CONFIG_HEADER)
			BFL:DebugPrint(string.format(BFL.L.RAID_MOCK_ENABLED_STATUS, RaidFrame.mockEnabled and "YES" or "NO"))
			BFL:DebugPrint(
				string.format(BFL.L.RAID_DYN_UPDATES_STATUS, RaidFrame.mockConfig.dynamicUpdates and "ON" or "OFF")
			)
			BFL:DebugPrint(string.format(BFL.L.RAID_UPDATE_INTERVAL_STATUS, RaidFrame.mockConfig.updateInterval))
			BFL:DebugPrint(string.format(BFL.L.RAID_MEMBERS_STATUS, #RaidFrame.raidMembers))
			BFL:DebugPrint("")
			BFL:DebugPrint("  |cffffcc00/bflraid config dynamic <on/off>|r")
			BFL:DebugPrint("  |cffffcc00/bflraid config interval <seconds>|r")
		end
	elseif cmd == "clear" then
		RaidFrame:ClearMockData()
	elseif cmd == "list" or cmd == "info" then
		if RaidFrame.mockEnabled and #RaidFrame.raidMembers > 0 then
			BFL:DebugPrint(BFL.L.RAID_INFO_HEADER)
			BFL:DebugPrint(string.format(BFL.L.RAID_TOTAL_MEMBERS, #RaidFrame.raidMembers))

			local tanks, healers, dps, offline, dead = 0, 0, 0, 0, 0
			for _, member in ipairs(RaidFrame.raidMembers) do
				if member.combatRole == "TANK" then
					tanks = tanks + 1
				elseif member.combatRole == "HEALER" then
					healers = healers + 1
				elseif member.combatRole == "DAMAGER" then
					dps = dps + 1
				end
				if not member.online then
					offline = offline + 1
				end
				if member.isDead then
					dead = dead + 1
				end
			end

			BFL:DebugPrint(string.format(BFL.L.RAID_COMPOSITION, tanks, healers, dps))
			BFL:DebugPrint(string.format(BFL.L.RAID_STATUS, offline, dead))
			BFL:DebugPrint(
				string.format(BFL.L.RAID_DYN_UPDATES_STATUS, RaidFrame.mockConfig.dynamicUpdates and "ON" or "OFF")
			)
		else
			BFL:DebugPrint(BFL.L.RAID_NO_MOCK_ACTIVE)
		end
	else
		-- Help
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_COMMANDS)
		BFL:DebugPrint("")
		BFL:DebugPrint(BFL.L.CORE_HELP_MOCK_COMMANDS)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_MOCK)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_FULL)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_SMALL)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_MYTHIC)
		BFL:DebugPrint(BFL.L.RAID_CMD_STRESS)
		BFL:DebugPrint("")
		BFL:DebugPrint(BFL.L.RAID_HELP_EVENTS)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_READY)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_ROLE)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_MOVE)
		BFL:DebugPrint("")
		BFL:DebugPrint(BFL.L.RAID_HELP_MANAGEMENT)
		BFL:DebugPrint(BFL.L.RAID_CMD_CONFIG)
		BFL:DebugPrint(BFL.L.RAID_CMD_LIST)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_CLEAR)
	end
end

-- Keep old CreateMockRaidData for backwards compatibility
function RaidFrame:CreateMockRaidData()
	self:CreateMockPreset_Standard()
end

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

function RaidFrame:PositionSecureProxyForButton(proxy, button)
	if not (proxy and button and button.GetScaledRect and UIParent) then
		return false
	end

	local rootScale = UIParent:GetEffectiveScale()
	if not rootScale or rootScale <= 0 then
		return false
	end

	local left, bottom, width, height = button:GetScaledRect()
	if not (left and bottom and width and height) or width <= 0 or height <= 0 then
		return false
	end

	-- Secure frames cannot anchor to BFL's intentionally insecure visual rows.
	-- Copy the row's screen rectangle instead, keeping the protected proxy
	-- anchored only to UIParent while preserving the same hit area.
	proxy:ClearAllPoints()
	proxy:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left / rootScale, bottom / rootScale)
	proxy:SetSize(width / rootScale, height / rootScale)
	return true
end

function RaidFrame:UpdateSecureProxyMouseButtons(proxy)
	if not proxy.SetPassThroughButtons then return end
	local captureLeft = SecureButton_GetModifiedAttribute(proxy, "type", "LeftButton") ~= nil
	if proxy.captureLeft == captureLeft then return end
	proxy.captureLeft = captureLeft
	if captureLeft then
		proxy:SetPassThroughButtons()
	else
		proxy:SetPassThroughButtons("LeftButton")
	end
end

local function GetRaidMouseFocus(proxy)
	local focus
	if GetMouseFoci then
		local frames = GetMouseFoci()
		if BFL:IsSecret(frames) or (issecrettable and issecrettable(frames)) then return end
		if frames then
			focus = frames[1]
			if proxy and not BFL:IsSecret(focus) and focus == proxy then
				focus = frames[2]
			end
		end
	elseif GetMouseFocus then
		focus = GetMouseFocus()
	end
	if not BFL:IsSecret(focus) then return focus end
end

local function IsRaidRowMouseFocus(row, focus)
	return row and focus and (focus == row or focus == row._bflRankTooltip
		or focus == row._bflMainTankTooltip or focus == row._bflMainAssistTooltip
		or focus == row._bflMasterLooterTooltip)
end

local function GetSecureProxyTarget(raid, proxy)
	local row = proxy.visualButton
	if BetterRaidFrame_DraggedUnit or not IsRaidRowMouseFocus(row, GetRaidMouseFocus(proxy)) then return end
	local unit, index, name = raid:GetRaidMenuUnit(row)
	if unit and unit == proxy.unit and name == proxy.rosterName and row:IsVisible() then
		return unit, index, name
	end
end

local function IsBlizzardRaidButtonRestricted(target, method, ...)
	local check = target[method]
	if not check then return false end
	local ok, result = pcall(check, target, ...)
	return not ok or BFL:IsSecret(result) or result == true
end

local function IsNativeRaidRow(target, unit, index, rosterName)
	if BFL:IsSecret(target) or not target or IsBlizzardRaidButtonRestricted(target, "IsForbidden")
		or IsBlizzardRaidButtonRestricted(target, "HasAccessConstraints")
	then return end
	local scriptedInput = Enum and Enum.ForbiddenAspect and Enum.ForbiddenAspect.ScriptedInput
	if scriptedInput and IsBlizzardRaidButtonRestricted(target, "HasAnyForbiddenAspects", scriptedInput) then return end
	if issecurevariable and (not issecurevariable(target, "unit") or not issecurevariable(target, "id")
		or not issecurevariable(target, "name"))
	then return end
	local targetUnit, targetIndex, targetName = target.unit, target.id, target.name
	if BFL:IsSecret(targetUnit) or BFL:IsSecret(targetIndex) or BFL:IsSecret(targetName)
		or targetUnit ~= unit or targetIndex ~= index or targetName ~= rosterName or not target.Click
	then return end
	return true
end

local function FindSocialRaidRow(view, unit, index, rosterName)
	if BFL:IsSecret(view) or not view or IsBlizzardRaidButtonRestricted(view, "IsForbidden") then return end
	local players = view.players
	if BFL:IsSecret(players) or type(players) ~= "table" or (issecrettable and issecrettable(players)) then return end
	for _, row in ipairs(players) do
		if IsNativeRaidRow(row, unit, index, rosterName) then return row end
	end
end

function RaidFrame:GetNativeRaidMenuTarget(unit, index, rosterName, prepare)
	local socialUI = _G.SocialUIFrame
	if not BFL:IsSecret(socialUI) and socialUI and not IsBlizzardRaidButtonRestricted(socialUI, "IsForbidden") then
		local row = FindSocialRaidRow(socialUI.RaidFrame, unit, index, rosterName)
		if row then return row, "SocialUI" end
	end

	local legacy = _G["RaidGroupButton" .. index]
	if IsNativeRaidRow(legacy, unit, index, rosterName) then
		-- On current Mainline builds the legacy handler uses the raid row as owner.
		local visible = legacy:IsVisible()
		if not BFL.IsMainline or (not BFL:IsSecret(visible) and visible) then return legacy, "RaidUI" end
	end

	if prepare and not self.nativeRaidMenuDriver then
		self:PrepareNativeRaidMenuView(unit, index, rosterName)
	end
	if self.nativeRaidMenuDriver then
		local row = FindSocialRaidRow(self.nativeRaidMenuView, unit, index, rosterName)
		if row then return row, "Blizzard raid template" end
	end
end

function RaidFrame:PrepareNativeRaidMenuView(unit, index, name)
	if not BFL.IsMainline or self.mockEnabled or not IsInRaid() or InCombatLockdown()
		or not RaidFrameSocialMixin or not RegisterStateDriver or self.nativeRaidMenuDriver
	then return end
	if not unit then
		local member = self.raidMembers and self.raidMembers[1]
		if not member or member.pendingName then return end
		unit, index, name = member.unit, member.index, member.name
	end
	if self:GetNativeRaidMenuTarget(unit, index, name) then return end

	local host = self.nativeRaidMenuHost
	if not host then
		-- Let Blizzard build the RAID rows on an add-on-owned view. Its native
		-- click handler does not use the row as the menu's owner.
		host = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
		host:Hide()
		host:SetSize(410, 675)
		host:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", -1000, -1000)
		host:SetAlpha(0)
		local view = CreateFrame("Frame", nil, host, "RaidFrameSocialTemplate")
		view:SetAllPoints(host)
		view:UnregisterEvent("SOCIAL_UI_RAID_LIST_SYSTEM_STATUS_UPDATED")
		self.nativeRaidMenuHost, self.nativeRaidMenuView = host, view
	end
	self.nativeRaidMenuDriver = true
	RegisterStateDriver(host, "visibility", "[group:raid,nocombat] show;hide")
end

function RaidFrame:HideNativeRaidMenuView()
	if not self.nativeRaidMenuDriver or InCombatLockdown() then return end
	self.nativeRaidMenuDriver = nil
	UnregisterStateDriver(self.nativeRaidMenuHost, "visibility")
	self.nativeRaidMenuHost:Hide()
end

function RaidFrame:CreateSecureProxy()
	if self.SecureProxy then
		return self.SecureProxy
	end

	local proxy = CreateFrame(
		"Button",
		"BFL_RaidFrame_SecureProxy",
		UIParent,
		"SecureActionButtonTemplate,SecureHandlerStateTemplate"
	)
	proxy:SetFrameStrata("DIALOG")
	proxy:SetAttribute("useOnKeyDown", false)
	proxy:Hide()
	proxy:RegisterForClicks("AnyUp")
	-- The row and its icon hit boxes own hover and tooltips.
	proxy:SetMouseClickEnabled(true)
	proxy:SetMouseMotionEnabled(false)

	-- Combat can begin with the cursor still over the proxy. Hide it from a
	-- secure state handler so the action cannot survive a raid roster change.
	proxy:SetAttribute("_onstate-combat", [[
		if newstate == "combat" then self:Hide() end
	]])
	RegisterStateDriver(proxy, "combat", "[combat] combat; nocombat")

	proxy:SetScript("PreClick", function(proxy, button)
		if InCombatLockdown() then return end
		local unit, index, name = GetSecureProxyTarget(self, proxy)
		if not unit then
			ClearRaidButtonAttributes(proxy)
			proxy:SetAttribute("unit", nil)
			self:HideSecureProxy()
			return
		end
		if button == "RightButton" and not IsModifierKeyDown() then
			local target, source = self:GetNativeRaidMenuTarget(unit, index, name, true)
			proxy:SetAttribute("clickbutton2", target)
			proxy:SetAttribute("type2", target and "click" or nil)
			if BFL.debugPrintEnabled then
				BFL:DebugPrint("[Raid] " .. unit .. " native RAID target: " .. (source or "unavailable"))
			end
		end
	end)

	proxy:SetScript("PostClick", function(proxy, button)
		if button == "RightButton" and not IsModifierKeyDown() then return end
		local visualButton = proxy.visualButton
		if visualButton and BetterRaidMemberButton_PostClick then
			BetterRaidMemberButton_PostClick(visualButton, button, true)
		end
	end)

	self.SecureProxy = proxy
	return proxy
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

function RaidFrame:ShowSecureProxyForButton(button)
	if InCombatLockdown() or BetterRaidFrame_DraggedUnit or not IsRaidFrameVisible()
		or self.secureProxyRosterDirty or not RegisterStateDriver or not button:IsVisible()
	then return false end
	local unit, _, rosterName = self:GetRaidMenuUnit(button)
	if not unit then return false end

	local proxy = self:CreateSecureProxy()
	if not proxy then
		return false
	end

	ClearRaidButtonAttributes(proxy)
	proxy.visualButton = button
	proxy.unit = unit
	proxy.rosterName = rosterName
	proxy.groupIndex = button.groupIndex
	proxy.slotIndex = button.slotIndex

	proxy:SetAttribute("unit", unit)
	proxy:SetAttribute("*type1", nil)
	proxy:SetAttribute("type1", nil)

	local DB = BFL and BFL:GetModule("DB")
	ApplyRaidShortcutAttributes(proxy, DB and DB:Get("raidShortcuts") or {})
	self:UpdateSecureProxyMouseButtons(proxy)

	if not self:PositionSecureProxyForButton(proxy, button) then
		self:HideSecureProxy()
		return false
	end
	-- Stay above the row and its tooltip hit boxes. Leave room for Blizzard's
	-- higher menu and menu-entry levels above this owner.
	proxy:SetFrameLevel(button:GetFrameLevel() + 4)
	proxy:Show()
	return true
end

function RaidFrame:StartSecureProxyRecovery(frame)
	if self.secureProxyRecoveryTicker then return end
	-- A menu or redraw can take hover away without a new OnEnter when it
	-- goes away. Recheck a stationary cursor while this tab is open.
	self.secureProxyRecoveryTicker = C_Timer.NewTicker(0.05, function()
		local proxy = self.SecureProxy
		if proxy and proxy.visualButton and proxy:IsVisible() then return end
		if self.secureProxyRefreshTimer or not IsInRaid() or not frame:IsMouseOver() then return end
		self:RefreshHoveredSecureProxy()
	end)
end

function RaidFrame:StopSecureProxyRecovery()
	if self.secureProxyRecoveryTicker then
		self.secureProxyRecoveryTicker:Cancel()
		self.secureProxyRecoveryTicker = nil
	end
end

function RaidFrame:QueueHoveredSecureProxyRefresh()
	if self.secureProxyRefreshTimer or InCombatLockdown() or not IsRaidFrameVisible() then return end
	-- Wait for hover to settle after a row redraw or a row/icon transition.
	self.secureProxyRefreshTimer = C_Timer.NewTimer(0, function()
		self.secureProxyRefreshTimer = nil
		self:RefreshHoveredSecureProxy()
	end)
end

function RaidFrame:RefreshHoveredSecureProxy()
	if InCombatLockdown() or BetterRaidFrame_DraggedUnit or self.secureProxyRosterDirty or not IsRaidFrameVisible() then return end
	local focus = GetRaidMouseFocus(self.SecureProxy)
	if focus then
		for _, group in pairs(self.memberButtons or {}) do
			for _, button in pairs(group) do
				if IsRaidRowMouseFocus(button, focus) and button:IsMouseOver() and self:ShowSecureProxyForButton(button) then
					return
				end
			end
		end
	end
	self:HideSecureProxy()
end

function RaidFrame:ApplyMemberContextMenuAttributes(button)
	button.BFL_RaidContextMenuType = "RAID_PLAYER"
	local fallback = not BFL.HasSecretValues and "togglemenu" or nil
	button:SetAttribute("type2", fallback)
end

function RaidFrame:ResolveMemberButton(frame)
	while frame do
		if frame.groupIndex and frame.slotIndex then
			return frame
		end
		frame = frame.GetParent and frame:GetParent() or nil
	end
	return nil
end

function RaidFrame:UpdateEmptyStateLayout()
	local raidFrame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	local emptyState = raidFrame and raidFrame.NotInRaid
	local groupsInset = raidFrame and raidFrame.GroupsInset
	if not (emptyState and groupsInset) then
		return false
	end

	-- RAID_DESCRIPTION is substantially longer than BFL's previous placeholder.
	-- Two inset-relative anchors give it a real wrap width in Retail Modern,
	-- Retail Legacy, and every Classic layout instead of its natural text width.
	emptyState:ClearAllPoints()
	emptyState:SetPoint("TOPLEFT", groupsInset, "TOPLEFT", 20, -20)
	emptyState:SetPoint("BOTTOMRIGHT", groupsInset, "BOTTOMRIGHT", -20, 20)
	emptyState:SetJustifyH("LEFT")
	emptyState:SetJustifyV("TOP")
	if emptyState.SetWordWrap then
		emptyState:SetWordWrap(true)
	end
	return true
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

function RaidFrame:ApplyReadyCheckVisualState(button, shown, available)
	button:SetShown(shown)
	button:SetEnabled(available)
	if not button.Icon then return end

	local friendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if friendsUI and friendsUI.RefreshModernReadyCheckIconColor and friendsUI:IsModernActive() then
		friendsUI:RefreshModernReadyCheckIconColor(button)
	else
		button.Icon:SetDesaturated(not available)
		button.Icon:SetAlpha(available and 1 or 0.45)
	end
end

return RaidFrame
