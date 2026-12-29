local _, namespace = ...
local BFL = namespace.BFL
local RaidFrame = BFL:GetModule("RaidFrame")
local EnsureRaidAssignmentTooltip, FormatRoleCount, GetRoleIconUseAtlasSize,
	IsBlizzardRaidButtonRestricted, IsModernRaidLayout, IsPendingRaidRosterName, IsRaidFrameVisible, L,
	RAID_PVP_INDICATOR_SIZE, RAID_SHORTCUT_BUTTON_IDS, RAID_SHORTCUT_MODIFIERS, SetModernRoleCountDisplay = BFL.DeferredViewsSources.RaidWindow()
BFL.DeferredViewsSources.RaidWindow = nil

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

local function GetRoleIconString(role, size)
	size = size or 16
	if BFL.GetRoleIconMarkup then
		return BFL.GetRoleIconMarkup(role, size)
	end
	return ""
end

local function SetRoleCountIcon(texture, role)
	if BFL.SetRoleIconTexture then
		BFL.SetRoleIconTexture(texture, role, GetRoleIconUseAtlasSize())
	end
end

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

local function ClearRaidButtonAttributes(button)
	if not button then
		return
	end
	for _, mod in ipairs({ "", "shift-", "ctrl-", "alt-", "ctrl-shift-", "alt-shift-", "alt-ctrl-" }) do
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
	self.everyoneIsAssistant = not self.mockEnabled and IsEveryoneAssistant() or false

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
	local groupButtons = self.memberButtons and self.memberButtons[groupIndex]
	local button = groupButtons and groupButtons[slotIndex]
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

function RaidFrame:UpdateMemberButtons()
	return self:UpdateAllMemberButtons()
end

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
			local target = self:GetNativeRaidMenuTarget(unit, index, name, true)
			proxy:SetAttribute("clickbutton2", target)
			proxy:SetAttribute("type2", target and "click" or nil)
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
