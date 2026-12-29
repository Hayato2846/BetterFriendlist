local _, BFL = ...
local RaidFrame = BFL:GetModule("RaidFrame")
local FontManager, L, SafeSetFont, SetRoleIconTexture, UpdateRaidAssignmentIcons, UpdateRaidClassIcon = BFL.DeferredViewsSources.RaidFrame()
BFL.DeferredViewsSources.RaidFrame = nil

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
	-- A preview's synthetic raidN token can refer to an unrelated live player.
	button.unit = not memberData._isMock and memberData.unit or nil
	button.name = memberData.name
	button.raidSlot = memberData.raidIndex
	button.pendingName = memberData.pendingName

	UpdateRaidClassIcon(button, memberData)
	self:UpdatePvPIndicator(button, button.unit)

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

local ApplyModernRaidGroupTitleFont, IsModernRaidLayout, MODERN_RAID_GROUP_HEADER_HEIGHT, PositionRaidAssignmentTooltipHitboxes = BFL.DeferredViewsSources.RaidLayout()
BFL.DeferredViewsSources.RaidLayout = nil

local layoutRenderer = {}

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

function layoutRenderer.LayoutGroupVisuals(self, group, width, newButtonHeight, groupHeaderHeight, newButtonGap, modernLayout, sample)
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

function layoutRenderer.UpdateGroupLayout(self)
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

function layoutRenderer.UpdateControlPanelLayout(self)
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

RaidFrame.layoutRenderer = layoutRenderer
