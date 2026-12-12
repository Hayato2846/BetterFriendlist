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
			local buttonType = data.button
			if buttonType and (actionKey == "mainTank" or actionKey == "mainAssist") then
				local modPrefix = RAID_SHORTCUT_MODIFIERS[data.modifier] or ""
				local btnID = RAID_SHORTCUT_BUTTON_IDS[buttonType] or 1

				if actionKey == "mainTank" then
					button:SetAttribute(modPrefix .. "type" .. btnID, "maintank")
					button:SetAttribute(modPrefix .. "action" .. btnID, "toggle")
				elseif actionKey == "mainAssist" then
					button:SetAttribute(modPrefix .. "type" .. btnID, "mainassist")
					button:SetAttribute(modPrefix .. "action" .. btnID, "toggle")
				end
			end
		end
	end
end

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

	-- Apply ONLY MainTank/MainAssist shortcuts (have native secure types)
	ApplyRaidShortcutAttributes(button, shortcuts)
end

function RaidFrame:HandleShortcutClick(button, clickedButton, modifier)
	if BFL.IsSocialActionRestricted() then
		return false
	end

	if not button.unit then
		return false
	end
	if button.pendingName or IsPendingRaidRosterName(button.name) then
		return false
	end

	local DB = BFL and BFL:GetModule("DB")
	local shortcuts = DB and DB:Get("raidShortcuts") or {}

	-- Check if this modifier+button combination matches a shortcut
	for actionKey, data in pairs(shortcuts) do
		if DB:Get("raidShortcutEnabled_" .. actionKey, true) then
			if data.modifier == modifier and data.button == clickedButton then
				-- Execute action (ONLY Promote/Lead, MainTank/MainAssist handled via attributes)
				if actionKey == "lead" then
					return BFL.PromoteToLeader(button.unit)
				elseif actionKey == "promote" then
					if UnitIsGroupAssistant(button.unit) then
						return BFL.DemoteAssistant(button.unit)
					else
						return BFL.PromoteToAssistant(button.unit)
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

function RaidFrame:UpdateAllMemberButtons()
	if not self:PrepareMemberButtonUpdate() then
		return
	end
	for groupIndex = 1, 8 do
		self:UpdateMemberButtonGroup(groupIndex)
	end
	self:UpdateCombatOverlay()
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
	proxy:SetFrameLevel(9999)
	proxy:SetAttribute("useOnKeyDown", false)
	proxy:Hide()

	local highlight = proxy:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
	highlight:SetBlendMode("ADD")
	highlight:SetAllPoints(proxy)
	proxy:SetHighlightTexture(highlight)

	proxy:RegisterForClicks("AnyUp")
	if proxy.SetPassThroughButtons then
		-- The visual row continues to own selection, drag-and-drop, and shortcuts
		-- assigned to buttons other than RightButton.
		proxy:SetPassThroughButtons("LeftButton", "Button3", "Button4", "Button5")
	end

	proxy:SetScript("OnEnter", function(self)
		local visualButton = self.visualButton
		if visualButton then
			self.unit = visualButton.unit
			self.name = visualButton.name
			self.id = tonumber(string.match(self.unit or "", "raid(%d+)"))
			self.groupIndex = visualButton.groupIndex
			self.slotIndex = visualButton.slotIndex
			if visualButton.Highlight then
				visualButton.Highlight:Show()
			end
		end

		if self.unit then
			pcall(UnitFrame_UpdateTooltip, self)
		end
	end)

	proxy:SetScript("OnLeave", function()
		self:HideSecureProxy()
	end)

	-- Combat can begin with the cursor still over the proxy. Hide it from a
	-- secure state handler so the action cannot survive a raid roster change.
	proxy:SetAttribute("_onstate-combat", [[
		if newstate == "combat" then self:Hide() end
	]])
	RegisterStateDriver(proxy, "combat", "[combat] combat; nocombat")

	proxy:SetScript("PostClick", function(self, button)
		local visualButton = self.visualButton
		if visualButton and BetterRaidMemberButton_PostClick then
			BetterRaidMemberButton_PostClick(visualButton, button, true)
		end
	end)

	self.SecureProxy = proxy
	return proxy
end

local function GetBlizzardRaidButton(unit, index, rosterName)
	if not _G.RaidGroupButton1 then
		-- Blizzard normally loads and populates this roster on login or a
		-- group update. A late load can leave the rows unnamed until Blizzard
		-- refreshes them, so the identity check below must still pass.
		local loadAddOn = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
		if loadAddOn then pcall(loadAddOn, "Blizzard_RaidUI") end
	end
	local target = _G["RaidGroupButton" .. index]
	if BFL:IsSecret(target) or not target or IsBlizzardRaidButtonRestricted(target, "IsForbidden")
		or IsBlizzardRaidButtonRestricted(target, "HasAccessConstraints")
	then return end
	local scriptedInput = Enum and Enum.ForbiddenAspect and Enum.ForbiddenAspect.ScriptedInput
	if scriptedInput and IsBlizzardRaidButtonRestricted(target, "HasAnyForbiddenAspects", scriptedInput) then return end
	local targetUnit, targetName = target.unit, target.name
	if BFL:IsSecret(targetUnit) or BFL:IsSecret(targetName)
		or targetUnit ~= unit or targetName ~= rosterName or not target.Click
	then return end
	return target
end

function RaidFrame:ShowSecureProxyForButton(button)
	if InCombatLockdown() or not RegisterStateDriver then return false end
	local unit, index, rosterName = self:GetRaidMenuUnit(button)
	if not unit then return false end
	local target = GetBlizzardRaidButton(unit, index, rosterName)
	if not target and not BFL.HasSecretValues then return false end

	local proxy = self:CreateSecureProxy()
	if not proxy then
		return false
	end

	ClearRaidButtonAttributes(proxy)
	proxy.visualButton = button
	proxy.unit = button.unit
	proxy.name = button.name
	proxy.groupIndex = button.groupIndex
	proxy.slotIndex = button.slotIndex

	proxy:SetAttribute("unit", unit)
	proxy:SetAttribute("*type1", nil)
	proxy:SetAttribute("type1", nil)
	proxy:SetAttribute("clickbutton2", target)
	proxy:SetAttribute("type2", target and "click" or "togglemenu")
	proxy.BFL_RaidContextMenuType = target and "RAID" or "RAID_PLAYER"

	local DB = BFL and BFL:GetModule("DB")
	ApplyRaidShortcutAttributes(proxy, DB and DB:Get("raidShortcuts") or {})

	if not self:PositionSecureProxyForButton(proxy, button) then
		self:HideSecureProxy()
		return false
	end
	proxy:Show()
	return true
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
