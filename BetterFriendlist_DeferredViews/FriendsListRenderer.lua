local _, BFL = ...
local FriendsList = BFL:GetModule("FriendsList")
local bindings = BFL.DeferredViewsSources.FriendsList()
BFL.DeferredViewsSources.FriendsList = nil

local AddGroupCollapseMenuItems = bindings.AddGroupCollapseMenuItems
local ApplyClientIcon = bindings.ApplyClientIcon
local ApplyGroupHeaderText = bindings.ApplyGroupHeaderText
local ApplyModernGroupCollapseButton = bindings.ApplyModernGroupCollapseButton
local BASE_FONT_SIZE = bindings.baseFontSize
local BuildGroupHeaderMenuItems = bindings.BuildGroupHeaderMenuItems
local BuildMultiAccountRowData = bindings.BuildMultiAccountRowData
local COMPACT_ROW_MINIMUM = bindings.compactRowMinimum
local CalculateFriendRowHeight = bindings.CalculateFriendRowHeight
local EMPTY_TABLE = bindings.emptyTable
local EnsureFontSet = bindings.EnsureFontSet
local EnsureGroupHeaderFont = bindings.EnsureGroupHeaderFont
local FRIEND_ROW_LINE_GAP = bindings.friendRowLineGap
local FRIEND_ROW_VERTICAL_PADDING = bindings.friendRowVerticalPadding
local FRIEND_TEXT_BASE_RIGHT_PADDING = bindings.friendTextBaseRightPadding
local FriendButton_OnSizeChanged = bindings.FriendButton_OnSizeChanged
local GetDB = bindings.GetDB
local GetFavoriteIconLayout = bindings.GetFavoriteIconLayout
local GetFontManager = bindings.GetFontManager
local GetFriendControlSizes = bindings.GetFriendControlSizes
local GetFriendControlTopOffset = bindings.GetFriendControlTopOffset
local GetFriendTextRightPadding = bindings.GetFriendTextRightPadding
local GetGroupHeaderFontString = bindings.GetGroupHeaderFontString
local GetGroups = bindings.GetGroups
local GetMultiAccountLineHeight = bindings.GetMultiAccountLineHeight
local HasAssignedTexture = bindings.HasAssignedTexture
local IsFontReady = bindings.IsFontReady
local L = bindings.L
local MODERN_ROW_MINIMUM = bindings.modernRowMinimum
local SafeSetFont = bindings.SafeSetFont
local SetFriendStatusVisual = bindings.SetFriendStatusVisual
local SetGroupHeaderArrowTexture = bindings.SetGroupHeaderArrowTexture
local SetTravelPassButtonTextures = bindings.SetTravelPassButtonTextures
local ShouldShowMultiAccountRow = bindings.ShouldShowMultiAccountRow

local renderer = {}

function renderer.UpdateGroupHeaderButton(self, button, elementData)
	local groupId = elementData.groupId
	local name = elementData.name
	local collapsed = elementData.collapsed

	local Groups = not self.settingsSample and GetGroups()

	-- Store group data on button
	button.groupId = groupId
	button.elementData = elementData

	-- Create drop target highlight if it doesn't exist
	if not button.dropHighlight then
		local dropHighlight = button:CreateTexture(nil, "BACKGROUND")
		dropHighlight:SetAllPoints()
		dropHighlight:SetColorTexture(0, 1, 0, 0.2)
		dropHighlight:Hide()
		button.dropHighlight = dropHighlight
	end

	-- Get group color (Default name color)
	local r, g, b, a = 1, 1, 1, 1 -- Default white

	-- Count and arrow colors default to white.
	local countR, countG, countB, countA = 1, 1, 1, 1
	local arrowR, arrowG, arrowB, arrowA = 1, 1, 1, 1

	local tagStyle
	if elementData.virtualTagGroup and elementData.tagProfile then
		local tags = BFL:GetModule("FriendTags")
		local settings = self.settingsSampleTagSettings
		local style = settings and settings.dynamicTagGroupHeaderStyle or tags and tags:GetSetting("dynamicTagGroupHeaderStyle", "standard")
		if style and style ~= "standard" then
			tagStyle = style
		end
	end
	if tagStyle == "chip" and elementData.tagProfile.color then
		local color = elementData.tagProfile.color
		local tint = button._bflTagHeaderColor or {}
		tint[1], tint[2], tint[3], tint[4] = color.r or 1, color.g or 1, color.b or 1, color.a or 1
		button._bflTagHeaderColor = tint
	else
		button._bflTagHeaderColor = nil
	end

	if elementData.color then
		r = elementData.color.r or elementData.color[1] or r
		g = elementData.color.g or elementData.color[2] or g
		b = elementData.color.b or elementData.color[3] or b
		a = elementData.color.a or elementData.color[4] or a
	end

	if (Groups or self.settingsSample) and not elementData.virtualTagGroup then
		local group = self.settingsSample and elementData.sampleColors or (Groups and Groups:GetHeaderStyle(groupId))
		if group and group.color then
			r = group.color.r or group.color[1] or 1
			g = group.color.g or group.color[2] or 1
			b = group.color.b or group.color[3] or 1
			a = group.color.a or group.color[4] or 1
		end

		-- Default to White (No Inheritance)
		countR, countG, countB = 1, 1, 1
		arrowR, arrowG, arrowB = 1, 1, 1

		-- Override if specific colors are set
		if group and group.countColor then
			countR, countG, countB = group.countColor.r, group.countColor.g, group.countColor.b
			countA = group.countColor.a or 1
		end
		if group and group.arrowColor then
			arrowR, arrowG, arrowB = group.arrowColor.r, group.arrowColor.g, group.arrowColor.b
			arrowA = group.arrowColor.a or 1
		end
	end

	local tagTextColor = tagStyle and elementData.tagProfile.textColor
	if tagTextColor then
		r, g, b, a = tagTextColor.r or 1, tagTextColor.g or 1, tagTextColor.b or 1, tagTextColor.a or 1
	end
	if tagStyle == "chip" then
		countR, countG, countB, countA = r, g, b, a
		arrowR, arrowG, arrowB, arrowA = r, g, b, a
	end

	local DB = self.settingsSampleDB or GetDB()

	local countText = self:FormatGroupHeaderCount(elementData)

	-- PERFY OPTIMIZATION: Direct cache access
	-- Apply Text Alignment and Font Settings (Feature Request)
	local align = self.settingsCache.groupHeaderAlign or "LEFT"
	local showArrow = self.settingsCache.showGroupArrow
	if showArrow == nil then
		showArrow = true
	end
	local arrowAlign = self.settingsCache.groupArrowAlign or "LEFT"
	button._bflTagHeaderArrow = (tagStyle or elementData.ruleset) and showArrow and arrowAlign or nil
	local arrowColor = { r = arrowR, g = arrowG, b = arrowB, a = arrowA }
	local usesModernCollapse =
		ApplyModernGroupCollapseButton(button, collapsed, showArrow, arrowAlign, align, arrowColor)
	local useNativeMultilingualFont, scriptFont = self:ShouldUseNativeMultilingualGroupHeaderFont(button, name)

	local fs = GetGroupHeaderFontString(button)
	if fs then
		-- Font Settings
		local appliedFont = false
		local fontSize = 12
		local fontOutline = ""
		local fontShadow = false
		if DB then
			local fontName = DB:Get("fontGroupHeader", "Friz Quadrata TT")
			fontSize = DB:Get("fontSizeGroupHeader", 12)
			fontOutline = DB:Get("fontOutlineGroupHeader", "NONE")
			fontShadow = DB:Get("fontShadowGroupHeader", false)
			local fontFlags = fontOutline
			if BFL.FontManager and BFL.FontManager.GetFontFlags then
				fontFlags = BFL.FontManager:GetFontFlags(fontOutline)
			end

			if useNativeMultilingualFont and _G.GameFontNormal then
				-- Keep the initialized family as a fallback. Apply a single face
				-- for known scripts without creating a runtime FontFamily in a header.
				fs:SetFontObject(_G.GameFontNormal)
				if scriptFont then SafeSetFont(fs, scriptFont, fontSize, fontFlags) end
				appliedFont = true
				if fontShadow then
					fs:SetShadowColor(0, 0, 0, 1)
					fs:SetShadowOffset(1, -1)
				else
					fs:SetShadowColor(0, 0, 0, 0)
					fs:SetShadowOffset(0, 0)
				end
			else
				local fontPath = BFL.FontManager:ResolveFontPath(fontName)
				-- Use FontManager to apply font with Alphabet support
				if fontPath and BFL.FontManager and BFL.FontManager.GetOrCreateFontFamily then
					-- For Group Headers (Buttons), we must set the Normal/Highlight FontObject
					-- instead of just setting the FontString, otherwise interaction resets it
					local familyObj = BFL.FontManager:GetOrCreateFontFamily(fontPath, fontSize, fontFlags, fontShadow)
					if familyObj then
						-- Modern headers use a dedicated FontString so the engine
						-- never has to reconcile a FontFamily with Button font
						-- states. Legacy headers keep their normal/highlight state.
						if not button.HeaderText then
							button:SetNormalFontObject(familyObj)
							button:SetHighlightFontObject(familyObj)
						end
						fs:SetFontObject(familyObj)
						appliedFont = true
					end
				elseif fontPath then
					SafeSetFont(fs, fontPath, fontSize, fontFlags)
					appliedFont = true

					if fontShadow then
						fs:SetShadowColor(0, 0, 0, 1)
						fs:SetShadowOffset(1, -1)
					else
						fs:SetShadowColor(0, 0, 0, 0)
						fs:SetShadowOffset(0, 0)
					end
				end
			end
		end

		if not appliedFont then
			local outline = fontOutline
			if BFL.FontManager and BFL.FontManager.GetFontFlags then
				outline = BFL.FontManager:GetFontFlags(outline)
			end
			if outline == "NONE" then
				outline = ""
			end
			SafeSetFont(fs, STANDARD_TEXT_FONT, fontSize, outline)
			if fontShadow then
				fs:SetShadowColor(0, 0, 0, 1)
				fs:SetShadowOffset(1, -1)
			else
				fs:SetShadowColor(0, 0, 0, 0)
				fs:SetShadowOffset(0, 0)
			end
		end

		ApplyGroupHeaderText(
			button,
			elementData.smartIcon and (BFL.FormatIcon(elementData.smartIcon, 14) .. " " .. name) or name,
			countText,
			{ r = r, g = g, b = b, a = a },
			{ r = countR, g = countG, b = countB, a = countA },
			align,
			tagStyle
		)
	end

	-- Reset visibility first
	if button.DownArrow then
		button.DownArrow:Hide()
	end
	if button.RightArrow then
		button.RightArrow:Hide()
	end

	if showArrow and not usesModernCollapse then
		local targetArrow = collapsed and button.RightArrow or button.DownArrow
		if targetArrow then
			targetArrow:Show()
			targetArrow:SetDesaturated(true)
			targetArrow:SetVertexColor(arrowR, arrowG, arrowB, arrowA)
			targetArrow:ClearAllPoints()

			-- Restore normal textures first (resetting any overrides)
			SetGroupHeaderArrowTexture(targetArrow, targetArrow == button.DownArrow and "down" or "right", false)

			-- Base coordinates for unpressed state
			local point, x, y
			if arrowAlign == "RIGHT" then
				point = "RIGHT"

				-- Override texture for Right Arrow (Collapsed state) to point Left
				if targetArrow == button.RightArrow then
					SetGroupHeaderArrowTexture(targetArrow, "right", true)
				end

				x = (targetArrow == button.DownArrow) and -8 or -6
				y = (targetArrow == button.DownArrow) and -2 or 0
			elseif arrowAlign == "CENTER" then
				point = "CENTER"

				if align == "CENTER" then
					-- If text is also centered, offset arrow to the left of text
					x = -(self:GetCenteredGroupHeaderWidth(button) / 2) - 12
				else
					x = (targetArrow == button.DownArrow) and 0 or 2
				end

				y = (targetArrow == button.DownArrow) and -2 or 0
			else -- LEFT (Default)
				point = "LEFT"
				x = (targetArrow == button.DownArrow) and 6 or 8
				y = (targetArrow == button.DownArrow) and -2 or 0
			end

			targetArrow:SetPoint(point, x, y)

			-- Override mouse scripts to support alignment (only once per button)
			if not self.settingsSample and not button.isArrowScriptHooked then
				button:SetScript("OnMouseDown", function(self)
					if self.DownArrow and self.DownArrow:IsShown() then
						local p, relativeTo, relativePoint, x, y = self.DownArrow:GetPoint()
						if p then
							self.DownArrow:SetPoint(p, relativeTo, relativePoint, x + 1, y - 1)
						end
					end
					if self.RightArrow and self.RightArrow:IsShown() then
						local p, relativeTo, relativePoint, x, y = self.RightArrow:GetPoint()
						if p then
							self.RightArrow:SetPoint(p, relativeTo, relativePoint, x + 1, y - 1)
						end
					end
				end)

				button:SetScript(
					"OnMouseUp",
					function(self) -- Trigger update to reset positions based on current settings
						if FriendsList and FriendsList.UpdateGroupHeaderButton and self.elementData then
							FriendsList:UpdateGroupHeaderButton(self, self.elementData)
						end
					end
				)
				button.isArrowScriptHooked = true
			end
		end
	end

	-- Apply font scaling
	local FontManager = GetFontManager()
	local headerFs = GetGroupHeaderFontString(button)
	if FontManager and headerFs then
		EnsureGroupHeaderFont(headerFs)
		if IsFontReady(headerFs) and not useNativeMultilingualFont then
			pcall(FontManager.ApplyFontSize, FontManager, headerFs)
		end
	end

	if usesModernCollapse and showArrow and arrowAlign == "CENTER" and align == "CENTER" then
		-- Re-evaluate CENTER after the configurable header font and final strings
		-- have their measured widths.
		ApplyModernGroupCollapseButton(button, collapsed, showArrow, arrowAlign, align, arrowColor)
	end

	if self.settingsSample then
		local ui = BFL:GetModule("FriendsUI")
		if ui and ui.StyleGroupHeader then ui:StyleGroupHeader(button) end
		button:Show()
		return
	end

	-- Tooltips for group headers
	button:SetScript("OnEnter", function(self) -- Check if we're currently dragging a friend
		local isDragging = FriendsList.activeFriendDrag ~= nil

		local Groups = GetGroups()
		local friendGroups = Groups and Groups:GetAll() or {}

		if isDragging and self.groupId and friendGroups[self.groupId] and not friendGroups[self.groupId].builtin then
			-- Show drop target tooltip
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(L.TOOLTIP_DROP_TO_ADD, 1, 1, 1)
			BFL_Tooltip:AddLine(L.TOOLTIP_HOLD_SHIFT, 0.7, 0.7, 0.7, true)
			BFL_Tooltip:Show()
		else
			-- Show group info tooltip
			if self.groupId and friendGroups[self.groupId] then
				local groupData = friendGroups[self.groupId]

				BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
				BFL_Tooltip:SetText(groupData.name, 1, 1, 1)
				BFL_Tooltip:AddLine(BFL.L.HINT_RIGHT_CLICK_OPTIONS, 0.7, 0.7, 0.7, true)
				if not groupData.builtin then
					BFL_Tooltip:AddLine(L.TOOLTIP_DRAG_HERE, 0.5, 0.8, 1.0, true)
				end
				BFL_Tooltip:Show()
			end
		end
	end)

	button:SetScript("OnLeave", function(self)
		BFL_Tooltip:Hide()
	end)

	if elementData.virtualTagGroup or elementData.smartFilterId then
		local smartID = elementData.smartFilterId
		button:SetScript("OnEnter", function(self)
			BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
			BFL_Tooltip:SetText(name or self.groupId, 1, 1, 1)
			BFL_Tooltip:AddLine(
				smartID and L.QF_SMART_HELP or L.FRIEND_TAGS_DYNAMIC_GROUP_TOOLTIP or "Dynamic friend tag group. Assignments are stored as tags, not friend groups.",
				0.7,
				0.7,
				0.7,
				true
			)
			BFL_Tooltip:Show()
		end)
		button:SetScript("OnLeave", function()
			BFL_Tooltip:Hide()
		end)
		button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		button:SetScript("OnClick", function(self, buttonName)
			if buttonName == "RightButton" and BFL.OpenSimpleContextMenu then
				local targetGroupId, targetTagId = self.groupId, self.elementData.tagId
				local items = {
					{
						type = "title",
						text = name or self.groupId,
					},
					{
						text = smartID and L.QF_SMART_EDIT or L.FRIEND_TAGS_EDITOR_EDIT or EDIT or "Edit",
						func = function()
							if smartID then Groups:OpenSmartGroupFilter(smartID); return end
							local FriendTags = BFL:GetModule("FriendTags")
							if FriendTags and FriendTags.OpenSettings then
								FriendTags:OpenSettings(targetTagId)
							end
						end,
					},
					{
						text = L.MENU_CREATE_GROUP,
						func = function() BFL.ShowInputDialog("BETTER_FRIENDLIST_CREATE_GROUP") end,
					},
				}
				local count = not smartID and FriendsList:GetInvitableCount(targetGroupId) or 0
				if count > 0 then
					items[#items + 1] = {
						text = L.MENU_INVITE_GROUP .. " (" .. count .. ")",
						func = function() FriendsList:InviteGroupToParty(targetGroupId) end,
					}
				end
				AddGroupCollapseMenuItems(items)
				BFL.OpenSimpleContextMenu(self, smartID and "BFL_SmartGroupDropdown" or "BFL_VirtualTagGroupDropdown", items)
			else
				FriendsList:ToggleGroup(self.groupId)
			end
		end)
		local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
		if FriendsUI and FriendsUI.StyleGroupHeader then
			FriendsUI:StyleGroupHeader(button)
		end
		button:Show()
		return
	end

	-- Add right-click menu functionality
	if Groups then
		local group = Groups:Get(groupId)
		local includeDelete = group and not group.builtin
		button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		button:SetScript("OnClick", function(self, buttonName)
			if buttonName == "RightButton" and BFL.OpenSimpleContextMenu then
				local targetGroupId = self.groupId
				BFL.OpenSimpleContextMenu(self, "BFL_GroupHeaderDropdown", function()
					return BuildGroupHeaderMenuItems(targetGroupId, includeDelete)
				end)
			else
				FriendsList:ToggleGroup(self.groupId)
			end
		end)
	end

	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.StyleGroupHeader then
		FriendsUI:StyleGroupHeader(button)
	end

	-- Ensure button is visible
	button:Show()
end

function renderer.ReleaseMultiAccountRow(button)
	local row = button.multiAccountRow
	if not row then return end
	row:Hide()
	for _, entry in ipairs(row.entries) do
		entry.text:SetText("")
	end
	if row.remainderText then row.remainderText:SetText("") end

	local viewport = row.bflAccountViewport
	if viewport then
		row:ClearAllPoints()
		row:SetParent(viewport)
		local pool = viewport.bflFreeMultiAccountRows
		pool[#pool + 1] = row
		button.multiAccountRow = nil
	end
end

local function AcquireMultiAccountRow(button, viewport)
	local row
	if viewport then
		local pool = viewport.bflFreeMultiAccountRows or {}
		viewport.bflFreeMultiAccountRows = pool
		row = table.remove(pool)
	end
	if row then
		row:SetParent(button)
		row:SetFrameLevel(button:GetFrameLevel() + 1)
	else
		row = CreateFrame("Frame", nil, button)
		row.entries = {}
		row.bflAccountViewport = viewport
	end
	button.multiAccountRow = row
	return row
end

function renderer.UpdateMultiAccountRow(self, button, friend, availableWidth)
	if not button then return end
	local row = button.multiAccountRow
	if not row and not (self.scrollBox or self.settingsSample) then return end
	local data = BuildMultiAccountRowData(self, friend)
	if not data or not data.entries or #data.entries == 0 then
		renderer.ReleaseMultiAccountRow(button)
		button.lastHasMultiAccountRow = false
		return
	end

	if not row then
		row = AcquireMultiAccountRow(button, not self.settingsSample and self.scrollBox or nil)
	end
	button.lastHasMultiAccountRow = true
	local infoFontPath = self.fontCache and self.fontCache.infoPath
	local infoFontSize = self.fontCache and self.fontCache.infoSize or BASE_FONT_SIZE
	local infoFontOutline = self.fontCache and self.fontCache.infoOutline or "NONE"
	if infoFontOutline == "NONE" then
		infoFontOutline = ""
	end
	local infoShadow = self.fontCache and self.fontCache.infoShadow
	local infoR = (self.fontCache and self.fontCache.infoR) or 0.5
	local infoG = (self.fontCache and self.fontCache.infoG) or 0.5
	local infoB = (self.fontCache and self.fontCache.infoB) or 0.5
	local infoA = (self.fontCache and self.fontCache.infoA) or 1
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	local modern = FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive()

	local rowWidth = availableWidth or row:GetWidth() or (button and button.Name and button.Name:GetWidth()) or 0
	if not rowWidth or rowWidth <= 0 then
		rowWidth = (self.GetButtonWidth and self:GetButtonWidth()) or 200
	end
	rowWidth = math.max(rowWidth, 120) -- Ensure usable width for text/icon layout
	local iconSize = math.max(12, math.floor(infoFontSize * 1.2))
	local rowHeight = GetMultiAccountLineHeight(infoFontSize)
	row:SetHeight(rowHeight)
	row:SetWidth(rowWidth)

	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", button.Info, "BOTTOMLEFT", 0, -FRIEND_ROW_LINE_GAP)
	row:SetPoint("TOPRIGHT", button.Info, "BOTTOMRIGHT", 0, -FRIEND_ROW_LINE_GAP)

	for _, entry in ipairs(row.entries) do
		entry.icon:Hide()
		entry.text:Hide()
	end
	if row.remainderText then
		row.remainderText:Hide()
	end

	local cursorX = 0
	local titleIconSize
	if Enum and Enum.TitleIconVersion then titleIconSize = Enum.TitleIconVersion.Small end
	for idx, entryData in ipairs(data.entries or {}) do
		local entry = row.entries[idx]
		if not entry then
			local icon = row:CreateTexture(nil, "ARTWORK")
			local text = row:CreateFontString(nil, "ARTWORK", "BetterFriendlistFriendsFontSmall")
			text:SetJustifyH("LEFT")
			text:SetWordWrap(false)
			text:SetPoint("LEFT", icon, "RIGHT", 4, 0)
			entry = { icon = icon, text = text }
			row.entries[idx] = entry
		end
		entry.icon:ClearAllPoints()
		entry.icon:SetPoint("LEFT", row, "LEFT", cursorX, 0)

		ApplyClientIcon(
			entry.icon,
			entryData.clientProgram,
			iconSize,
			titleIconSize,
			modern,
			entryData.previewTitleIcon,
			entryData.subIcon,
			entryData.taleboundIcon
		)
		entry.icon:SetSize(iconSize, iconSize)
		entry.icon:Show()

		if infoFontPath then
			SafeSetFont(entry.text, infoFontPath, infoFontSize, infoFontOutline)
		end
		if infoShadow then
			entry.text:SetShadowOffset(1, -1)
		else
			entry.text:SetShadowOffset(0, 0)
		end
		entry.text:SetTextColor(infoR, infoG, infoB, infoA)
		entry.text:SetWidth(math.max(0, rowWidth - cursorX - iconSize - 4))

		-- Build display text: name + info (level, zone or richPresence)
		local displayText = entryData.name or ""
		local isWoW = entryData.clientProgram == (BNET_CLIENT_WOW or "WoW")
		if isWoW then
			local infoParts = {}
			local level = entryData.level
			local zone = entryData.zone
			local hideMaxLevel = self.settingsCache.hideMaxLevel
			local maxLevel = BFL.GetMaxLevel and BFL.GetMaxLevel() or 80
			if level and level > 0 then
				if not (hideMaxLevel and level == maxLevel) then
					infoParts[#infoParts + 1] = string.format((L and L.LEVEL_FORMAT) or "Lvl %d", level)
				end
			end
			if zone and zone ~= "" then
				infoParts[#infoParts + 1] = zone
			end
			if entryData.ruleset and entryData.ruleset ~= "" then
				infoParts[#infoParts + 1] = entryData.ruleset
			end
			if #infoParts > 0 then
				displayText = displayText .. " - " .. table.concat(infoParts, ", ")
			end
		else
			-- Non-WoW game: name IS the richPresence already (set in BuildMultiAccountRowData)
			-- No additional info to append
		end
		if entryData.restrictionText then displayText = displayText .. " (" .. entryData.restrictionText .. ")" end

		entry.text:SetText(displayText)

		local textWidth = entry.text:GetStringWidth() or 0
		cursorX = cursorX + iconSize + textWidth + 8

		entry.text:Show()
	end

	if data.remainder and data.remainder > 0 then
		if not row.remainderText then
			row.remainderText = row:CreateFontString(nil, "ARTWORK", "BetterFriendlistFriendsFontSmall")
			row.remainderText:SetJustifyH("LEFT")
		end
		if infoFontPath then
			SafeSetFont(row.remainderText, infoFontPath, infoFontSize, infoFontOutline)
		end
		if infoShadow then
			row.remainderText:SetShadowOffset(1, -1)
		else
			row.remainderText:SetShadowOffset(0, 0)
		end
		row.remainderText:SetTextColor(infoR, infoG, infoB, infoA)
		row.remainderText:ClearAllPoints()
		row.remainderText:SetPoint("LEFT", row, "LEFT", cursorX, 0)
		row.remainderText:SetWidth(math.max(0, rowWidth - cursorX))
		row.remainderText:SetText(string.format((L and L.INFO_MULTI_ACCOUNT_REMAINDER) or " (+%d)", data.remainder))
		row.remainderText:Show()
	end

	row:Show()
end

function renderer.UpdateModernGameIcons(self, button, friend, games, badgeCounts)
	local slots = button.additionalGameIcons
	if not slots and games and #games > 0 then
		slots = {}
		button.additionalGameIcons = slots
	end
	if not slots then return nil end

	local previous = button.gameIcon
	for index, account in ipairs(games or EMPTY_TABLE) do
		local slot = slots[index]
		if not slot then
			slot = { icon = button:CreateTexture(nil, "ARTWORK") }
			slots[index] = slot
		end
		local icon = slot.icon
		self:SetFriendGameIcon(icon, friend, button.gameIcon:GetWidth(), account)
		icon:ClearAllPoints()
		icon:SetPoint("LEFT", previous, "RIGHT", FriendsList.ModernGameIconGap, 0)
		previous = icon

		local count = badgeCounts and badgeCounts[account.clientProgram]
		if count and count > 1 and not slot.badge then slot.badge = self:CreateGameAccountBadge(button) end
		self:SetGameAccountBadge(slot.badge, icon, count)
	end
	for index = (games and #games or 0) + 1, #slots do
		local slot = slots[index]
		slot.icon:Hide()
		self:SetGameAccountBadge(slot.badge)
	end
	if previous ~= button.gameIcon then return previous end
end

local modernArtKeys = { "CardBackground", "FactionTint", "ThemeTint" }

local function ApplySharedFriendRowStyle(button, modern)
	if not button.bflSharedFriendRow or button.bflSharedFriendRowModern == modern then return end
	button.bflSharedFriendRowModern = modern
	local highlight, action = button.highlight, button.travelPassButton
	highlight:ClearAllPoints()
	if modern then
		local art = button.bflStoredModernArt
		if art then
			for _, key in ipairs(modernArtKeys) do button[key] = art[key] end
			button.bflStoredModernArt = nil
		end
		button.CardBackground:Show()
		button.background:ClearAllPoints()
		button.background:SetDrawLayer("BORDER", -8)
		button.background:SetAllPoints(button)
		BFL.SetTextureOrAtlas(highlight, "friends-card-selected")
		highlight:SetAllPoints(button)
		action.ActionIcon:Show()
	else
		local art = {}
		for _, key in ipairs(modernArtKeys) do
			art[key] = button[key]
			if button[key] then button[key]:Hide() end
			button[key] = nil
		end
		button.bflStoredModernArt = art
		button.background:SetDrawLayer("BACKGROUND")
		button.background:ClearAllPoints()
		button.background:SetPoint("TOPLEFT", 0, -1)
		button.background:SetPoint("BOTTOMRIGHT", 0, 1)
		highlight:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
		highlight:SetTexCoord(0, 1, 0, 1)
		highlight:SetPoint("TOPLEFT", 0, -1)
		highlight:SetPoint("BOTTOMRIGHT", 0, 1)
		highlight:SetDesaturated(false)
		highlight:SetVertexColor(HIGHLIGHT_LIGHT_BLUE:GetRGBA())
		action.ActionIcon:Hide()
	end
	button.lastBgR, button.lastInviteAtlas = nil, nil
end

local function OpenGameAccountPicker(overlay)
	local list = BFL:GetModule("FriendsList")
	if list and overlay.friendData then list:ShowGameAccountPicker(overlay, overlay.friendData) end
end

local function ShowGameAccountPickerTooltip(overlay)
	local friend = overlay.friendData
	if friend and friend.gameAccounts and #friend.gameAccounts > 1 then
		BFL_Tooltip:SetOwner(overlay, "ANCHOR_RIGHT")
		BFL_Tooltip:SetText((L and L.MENU_SWITCH_GAME_ACCOUNT) or "Switch Game Account", 1, 1, 1)
		BFL_Tooltip:Show()
	end
end

local function HideGameAccountPickerTooltip()
	BFL_Tooltip:Hide()
end

local function CreateGameAccountPickerOverlay(button)
	local overlay = CreateFrame("Button", nil, button)
	overlay.BFL_DarkInvisibleOverlayButton = true
	overlay:SetSize(28, 28)
	overlay:SetScript("OnClick", OpenGameAccountPicker)
	overlay:SetScript("OnEnter", ShowGameAccountPickerTooltip)
	overlay:SetScript("OnLeave", HideGameAccountPickerTooltip)
	button.gameIconOverlay = overlay
	return overlay
end

function renderer.UpdateFriendButton(self, button, elementData)
	local tableView = BFL:GetModule("TableView")
	if tableView and tableView:IsActive() and not elementData.forceCard and not self.settingsSample then
		return tableView:UpdateFriendRow(self, button, elementData)
	end
	local friend = elementData.friend
	local isSelf = friend.bflSelf == true
	local groupId = elementData.groupId
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	local modern = FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() == true
	ApplySharedFriendRowStyle(button, modern == true)
	local factionColor = not button.CardBackground and self.settingsCache.showFactionBg
		and self:GetFactionBackgroundColor(friend, self.playerFaction)
	button.BFL_FriendFactionColor = factionColor or nil

	-- Store friend data on button for tooltip and context menu
	button.friendIndex = friend.index
	button.friendData = not isSelf and friend or nil
	button.groupId = groupId
	-- Sync selection state to the recycled row. Modern cards use the template's
	-- native friends-card-selected highlight; legacy rows retain their custom
	-- selection texture.
	local friendUID = not isSelf and (friend.uid or (self.GetFriendUID and self:GetFriendUID(friend)))
	if not isSelf and not self.settingsSample then
		self:BindFriendRowActions(button, friend, friendUID)
	end
	local isSelected = not isSelf and (self.selectedFriend == friend
		or (self.IsFriendSelected and self:IsFriendSelected(friendUID))
		or (self.selectedFriendUID ~= nil and friendUID ~= nil and self.selectedFriendUID == friendUID))
	self:SetButtonSelectionVisual(button, isSelected)
	if isSelected and self.selectedFriendUID then
		self.selectedButton = button
	end

	-- Settings were refreshed at entry. The row can use this snapshot until the next render.
	local isCompactMode = self.settingsCache.compactMode or false
	local showGameIcon = self.settingsCache.showGameIcon
	if showGameIcon == nil then
		showGameIcon = true
	end

	local hasMultiAccountRow = ShouldShowMultiAccountRow(self, friend)

	-- Hide arrows if they exist
	if button.RightArrow then
		button.RightArrow:Hide()
	end
	if button.DownArrow then
		button.DownArrow:Hide()
	end

	-- Keep the overlay during a refresh of the current drag source.
	if button.dragOverlay and (not self.activeFriendDrag or self.activeFriendDrag.button ~= button) then
		button.dragOverlay:Hide()
	end

	-- Calculate dynamic row height for icon positioning (needed for layout updates)
	local nameSize = self.fontCache and self.fontCache.nameSize or BASE_FONT_SIZE
	local infoSize = self.fontCache and self.fontCache.infoSize or BASE_FONT_SIZE
	local visualMinimum = isCompactMode and COMPACT_ROW_MINIMUM or (modern and MODERN_ROW_MINIMUM or 34)
	local rowHeight = button:GetHeight()
		or CalculateFriendRowHeight(
			isCompactMode,
			nameSize,
			infoSize,
			self.settingsCache.infoDisabled,
			hasMultiAccountRow
		)
	local iconBaseRowHeight = CalculateFriendRowHeight(
		isCompactMode,
		nameSize,
		infoSize,
		self.settingsCache.infoDisabled,
			false,
			0,
			visualMinimum
		)
	local tagChipRowData = elementData and elementData._bflTagChipsRowData
	local fullWidthTagRows = tagChipRowData
		and tagChipRowData.canRender == true
		and tagChipRowData.fullWidthTagRows == true

	-- Controls belong to a stable lane at the top of the row. Wrapped names and
	-- tag lines may grow the card downward, but must never resize or recenter the
	-- status, game, and invite controls from one friend to the next.
	local controlLaneHeight = math.max(1, math.min(iconBaseRowHeight, rowHeight))

	-- Compact mode, font changes and measured row height can each invalidate the anchors.
	local infoDisabled = self.settingsCache.infoDisabled or false
	local nameContentHeight = elementData and elementData._bflNameContentHeight or (nameSize + 2)
	button.bflControlRowHeight = controlLaneHeight
	button.bflNameContentHeight = nameContentHeight
	local showFavoriteIcon = friend.type == "bnet"
		and friend.isFavorite
		and self.settingsCache.enableFavoriteIcon
	local textRightPadding, additionalGames, extraGameIconWidth, gameCounts = GetFriendTextRightPadding(
		self,
		friend,
		modern,
		isCompactMode,
		nameSize,
		infoSize,
		showFavoriteIcon
	)
	local textRightPaddingChanged = button.textRightPadding ~= textRightPadding
	button.textRightPadding = textRightPadding
	button.bflGameIconExtraWidth = extraGameIconWidth or 0
	local layoutChanged = button.lastCompactMode ~= isCompactMode
		or button.lastLayoutFontVersion ~= self.fontCacheVersion
		or button.lastRowHeight ~= rowHeight
		or button.lastInfoDisabled ~= infoDisabled
		or button.lastHasMultiAccountRow ~= hasMultiAccountRow
		or button.lastModernLayout ~= modern
		or button.lastNameContentHeight ~= nameContentHeight
		or button.lastFullWidthTagRows ~= fullWidthTagRows
		or textRightPaddingChanged
	if layoutChanged then
		button.lastCompactMode = isCompactMode
		button.lastLayoutFontVersion = self.fontCacheVersion
		button.lastRowHeight = rowHeight
		button.lastInfoDisabled = infoDisabled
		button.lastHasMultiAccountRow = hasMultiAccountRow
		button.lastModernLayout = modern
		button.lastNameContentHeight = nameContentHeight
		button.lastFullWidthTagRows = fullWidthTagRows

		local textLeftInset = modern and 38 or 44
		button.textLeftInset = textLeftInset
		local nameLineHeight = nameSize + 2
		local infoLineHeight = infoSize + 2

		-- XML supplies safe creation anchors only. Live friends are stacked from
		-- the card's top edge so added lines grow downward instead of recentering
		-- the existing text in a larger fixed-height row.
		button.Name:ClearAllPoints()
		button.Name:SetPoint("TOPLEFT", button, "TOPLEFT", textLeftInset, -FRIEND_ROW_VERTICAL_PADDING)
		button.Name:SetHeight(math.max(nameLineHeight, nameContentHeight))
		button.Info:ClearAllPoints()
		button.Info:SetPoint("TOPLEFT", button.Name, "BOTTOMLEFT", 0, -FRIEND_ROW_LINE_GAP)
		button.Info:SetHeight(infoLineHeight)
		FriendButton_OnSizeChanged(button, button:GetWidth(), rowHeight)
		button.Name:SetWordWrap(true)
		if button.Name.SetNonSpaceWrap then
			button.Name:SetNonSpaceWrap(true)
		end
		if button.Name.SetMaxLines then
			button.Name:SetMaxLines(0)
		end

		-- Show/hide friend elements based on compact mode and info disabled state
		if isCompactMode then
			button.Info:Hide() -- Hide second line in compact mode
			if button.Info.SetMaxLines then
				button.Info:SetMaxLines(1)
			end
		elseif infoDisabled then
			button.Info:Hide() -- Hide second line when info is disabled
		else
			button.Info:Show()
			if button.Info.SetMaxLines then
				button.Info:SetMaxLines(1)
			end
		end

		-- Invalidate favorite icon cache to force repositioning
		button.lastIsFavorite = nil
		-- CRITICAL: Also hide the icon immediately to prevent stale display on recycled buttons
		-- Without this, setting lastIsFavorite=nil when the new friend also has showFavIcon=nil
		-- causes nil~=nil -> false, skipping the hide logic entirely
		if button.favoriteIcon then
			button.favoriteIcon:Hide()
		end

		-- All controls derive from the same stable top lane. Their size therefore
		-- remains identical across one-line, wrapped, and tag-expanded rows.
		local statusSize, gameIconSize, actionWidth, actionHeight = GetFriendControlSizes(
			controlLaneHeight,
			modern
		)
		local statusYOffset = GetFriendControlTopOffset(
			controlLaneHeight,
			statusSize
		)
		button.status:SetSize(statusSize, statusSize)
		button.status:ClearAllPoints()
		button.status:SetPoint("TOPLEFT", 4, statusYOffset)

		local gameIconYOffset = GetFriendControlTopOffset(
			controlLaneHeight,
			gameIconSize
		)
		button.gameIcon:SetSize(gameIconSize, gameIconSize)
		button.gameIcon:ClearAllPoints()
		button.gameIcon:SetPoint("TOPRIGHT", -30, gameIconYOffset)

		if button.travelPassButton then
			local tpYOffset = GetFriendControlTopOffset(
				controlLaneHeight,
				actionHeight
			)
			button.travelPassButton:SetSize(actionWidth, actionHeight)
			button.travelPassButton:ClearAllPoints()
			button.travelPassButton:SetPoint("TOPRIGHT", 0, tpYOffset)

			local action = button.travelPassButton
			local normal, pushed = action:GetNormalTexture(), action:GetPushedTexture()
			local disabled, highlight = action:GetDisabledTexture(), action:GetHighlightTexture()
			if normal then normal:SetSize(actionWidth, actionHeight) end
			if pushed then pushed:SetSize(actionWidth, actionHeight) end
			if disabled then disabled:SetSize(actionWidth, actionHeight) end
			if highlight then highlight:SetSize(actionWidth, actionHeight) end
		end
	end

	-- OPTIMIZATION: Font Caching (Phase 9.9)
	-- Only apply font if settings changed (version check)
	local fontChanged = false
	if self.fontCache and button.lastFontVersion ~= self.fontCacheVersion then
		button.lastFontVersion = self.fontCacheVersion
		fontChanged = true

		-- Apply Friend Name Font Settings
		if self.fontCache.namePath then
			local outline = self.fontCache.nameOutline
			if outline == "NONE" then
				outline = ""
			end

			-- Use FontManager to apply font with Alphabet support
			if BFL.FontManager and BFL.FontManager.ApplyFont then
				BFL.FontManager:ApplyFont(
					button.Name,
					self.fontCache.namePath,
					self.fontCache.nameSize,
					outline,
					self.fontCache.nameShadow
				)
			else
				SafeSetFont(button.Name, self.fontCache.namePath, self.fontCache.nameSize, outline)
				if self.fontCache.nameShadow then
					button.Name:SetShadowColor(0, 0, 0, 1)
					button.Name:SetShadowOffset(1, -1)
				else
					button.Name:SetShadowColor(0, 0, 0, 0)
					button.Name:SetShadowOffset(0, 0)
				end
			end

			button.Name:SetTextColor(
				self.fontCache.nameR,
				self.fontCache.nameG,
				self.fontCache.nameB,
				self.fontCache.nameA
			)
		end

		-- Apply Friend Info Font Settings
		if not isCompactMode and self.fontCache.infoPath then
			local outline = self.fontCache.infoOutline
			if outline == "NONE" then
				outline = ""
			end

			-- Use FontManager to apply font with Alphabet support
			if BFL.FontManager and BFL.FontManager.ApplyFont then
				BFL.FontManager:ApplyFont(
					button.Info,
					self.fontCache.infoPath,
					self.fontCache.infoSize,
					outline,
					self.fontCache.infoShadow
				)
			else
				SafeSetFont(button.Info, self.fontCache.infoPath, self.fontCache.infoSize, outline)

				if self.fontCache.infoShadow then
					button.Info:SetShadowColor(0, 0, 0, 1)
					button.Info:SetShadowOffset(1, -1)
				else
					button.Info:SetShadowColor(0, 0, 0, 0)
					button.Info:SetShadowOffset(0, 0)
				end
			end

			button.Info:SetTextColor(
				self.fontCache.infoR,
				self.fontCache.infoG,
				self.fontCache.infoB,
				self.fontCache.infoA
			)
		end
	end

	-- Ensure status is shown (needed if button was recycled or hidden elsewhere)
	button.status:Show()

	if friend.type == "bnet" then
		-- Battle.net friend
		local displayName = friend.displayName or self:GetDisplayName(friend)

		-- Set background color (Optimized Phase 4: State Check)
		local bgR, bgG, bgB, bgA
		if friend.connected then
			bgR, bgG, bgB, bgA =
				FRIENDS_BNET_BACKGROUND_COLOR.r,
				FRIENDS_BNET_BACKGROUND_COLOR.g,
				FRIENDS_BNET_BACKGROUND_COLOR.b,
				FRIENDS_BNET_BACKGROUND_COLOR.a

			if factionColor then bgR, bgG, bgB, bgA = factionColor[1], factionColor[2], factionColor[3], 0.2 end
		else
			bgR, bgG, bgB, bgA =
				BFL.FRIENDS_OFFLINE_BACKGROUND_COLOR.r,
				BFL.FRIENDS_OFFLINE_BACKGROUND_COLOR.g,
				BFL.FRIENDS_OFFLINE_BACKGROUND_COLOR.b,
				BFL.FRIENDS_OFFLINE_BACKGROUND_COLOR.a
		end

		-- Explicit check for ANY change including Alpha
		if button.lastBgR ~= bgR or button.lastBgG ~= bgG or button.lastBgB ~= bgB or button.lastBgA ~= bgA then
			button.background:SetColorTexture(bgR, bgG, bgB, bgA)
			button.lastBgR, button.lastBgG, button.lastBgB, button.lastBgA = bgR, bgG, bgB, bgA
		end

		-- Set status icon (BSAp shows as AFK if setting enabled)
		-- PERFY OPTIMIZATION: Direct cache access
		local showMobileAsAFK = self.settingsCache.showMobileAsAFK or false
		local statusTexture

		if friend.connected then
			local isMobile = friend.gameAccountInfo
				and (friend.gameAccountInfo.clientProgram == "BSAp" or friend.gameAccountInfo.clientProgram == "App")
			-- Check both account status (App) and game status (WoW /afk)
			local isAFK = friend.isAFK
				or (friend.gameAccountInfo and (friend.gameAccountInfo.isAFK or friend.gameAccountInfo.isGameAFK))
			local isDND = friend.isDND
				or (friend.gameAccountInfo and (friend.gameAccountInfo.isDND or friend.gameAccountInfo.isGameBusy))

			if isDND then
				statusTexture = "Interface\\FriendsFrame\\StatusIcon-DnD"
			elseif isAFK or (showMobileAsAFK and isMobile) then
				statusTexture = "Interface\\FriendsFrame\\StatusIcon-Away"
			else
				statusTexture = "Interface\\FriendsFrame\\StatusIcon-Online"
			end
		else
			statusTexture = "Interface\\FriendsFrame\\StatusIcon-Offline"
		end


		SetFriendStatusVisual(button, statusTexture)

		-- Set game icon using Blizzard's modern API
		if showGameIcon and friend.gameAccountInfo and friend.gameAccountInfo.clientProgram and friend.connected then
			local clientProgram = friend.gameAccountInfo.clientProgram
			local subIcon = BFL.Compat.GetClientSubIcon(friend.gameAccountInfo.subIcon)
			local taleboundIcon = BFL.Compat.GetTaleboundGameIcon(friend.gameAccountInfo)
			local previewTitleIcon = friend._isMock
				and (friend._previewTitleIcon or friend.gameAccountInfo._previewTitleIcon)
				or nil

			local iconCacheKey = (modern and "modern-title:" or "legacy-title:")
				.. clientProgram
				.. ":" .. (subIcon or "")
				.. ":"
				.. tostring(previewTitleIcon or "") .. ":" .. (taleboundIcon or "")
			local hasResolvedIcon = HasAssignedTexture(button.gameIcon)
			if button.lastClientProgram ~= iconCacheKey or (modern and not hasResolvedIcon) then
				ApplyClientIcon(
					button.gameIcon,
					clientProgram,
					nil,
					Enum and Enum.TitleIconVersion and Enum.TitleIconVersion.Medium,
					modern,
					previewTitleIcon,
					subIcon,
					taleboundIcon
				)
				button.lastClientProgram = iconCacheKey
			end

			-- Fade icon for WoW friends on different project versions
			local fadeIcon = (clientProgram == BNET_CLIENT_WOW)
				and (friend.gameAccountInfo.wowProjectID ~= WOW_PROJECT_ID)
			local targetAlpha = fadeIcon and 0.6 or 1

			if button.lastGameIconAlpha ~= targetAlpha then
				button.gameIcon:SetAlpha(targetAlpha)
				button.lastGameIconAlpha = targetAlpha
			end

			button.gameIcon:Show()
		else
			button.gameIcon:Hide()
			button.gameIcon.BFLTitleIconRequestKey = nil
			button.gameIcon.BFLTitleIconAppliedKey = nil
			button.lastClientProgram = nil -- The pooled row no longer displays this client.
		end

		local badgeCount
		if self.settingsCache.showMultiAccountBadge and showGameIcon and friend.connected then
			if modern then
				local client = self:GetReadableInviteField(friend.gameAccountInfo, "clientProgram")
				if button.gameIcon:IsShown() and type(client) == "string" then
					gameCounts = gameCounts or BFL.Compat.CountOnlineGameAccountsByClient(friend.gameAccounts)
					badgeCount = gameCounts and gameCounts[client]
				end
			else
				badgeCount = friend.numGameAccounts
			end
		end
		if badgeCount and badgeCount > 1 and not button.gameAccountBadge then
			button.gameAccountBadge = self:CreateGameAccountBadge(button)
		end
		self:SetGameAccountBadge(button.gameAccountBadge, button.gameIcon, badgeCount)
		local lastGameIcon = self:UpdateModernGameIcons(button, friend,
			button.gameIcon:IsShown() and additionalGames, self.settingsCache.showMultiAccountBadge and gameCounts)

		-- The picker is shared by the whole game icon strip.
		if not isSelf and not self.settingsSample and self.scrollBox and friend.connected and friend.gameAccounts
			and #friend.gameAccounts > 1 and button.gameIcon:IsShown() then
			local overlay = button.gameIconOverlay or CreateGameAccountPickerOverlay(button)
			overlay.friendData = friend
			overlay:ClearAllPoints()
			overlay:SetPoint("TOPLEFT", button.gameIcon)
			overlay:SetPoint("BOTTOMRIGHT", lastGameIcon or button.gameIcon)
			overlay:SetFrameLevel(button:GetFrameLevel() + 10)
			overlay:Show()
		elseif button.gameIconOverlay then
			button.gameIconOverlay.friendData = nil
			button.gameIconOverlay:Hide()
		end


		-- Handle TravelPass button for Battle.net friends
		-- Optimized Phase 4: Use Pre-Calculated Data (O(1) complexity)
		if button.travelPassButton then
			if not isSelf and friend.connected then
				-- Store friend index for click handler
				button.travelPassButton.friendIndex = friend.index
				button.travelPassButton.friendData = friend
				button.travelPassButton.bflFriendAction = button.bflFriendAction

				-- Enable/disable button based on restriction (Pre-calculated)
				if friend.canInvite then
					button.travelPassButton:Enable()
				else
					button.travelPassButton:Disable()
				end

				-- Set art based on faction when the client has the atlas, otherwise keep the file fallback.
				local targetAtlas = friend.inviteAtlas or "default"
				if not modern and button.lastInviteAtlas ~= targetAtlas then
					if FriendsUI and FriendsUI.EnsureTravelPassArt then
						FriendsUI:EnsureTravelPassArt(button.travelPassButton)
					end
					button.lastInviteAtlas = targetAtlas
					SetTravelPassButtonTextures(button.travelPassButton, targetAtlas)
				end

				button.travelPassButton:Show()
			else
				button.lastInviteAtlas = nil -- The next friend needs a fresh invite icon.
				button.travelPassButton:Hide()
			end
		end

		-- Text handled by optimized shared cache (Phase 21)
	else
		-- WoW friend
		-- Set background color (Optimized Phase 4: State Check)
		local bgR, bgG, bgB, bgA
		if friend.connected then
			bgR, bgG, bgB, bgA =
				BFL.FRIENDS_WOW_BACKGROUND_COLOR.r,
				BFL.FRIENDS_WOW_BACKGROUND_COLOR.g,
				BFL.FRIENDS_WOW_BACKGROUND_COLOR.b,
				BFL.FRIENDS_WOW_BACKGROUND_COLOR.a

			if factionColor then bgR, bgG, bgB, bgA = factionColor[1], factionColor[2], factionColor[3], 0.2 end
		else
			bgR, bgG, bgB, bgA =
				BFL.FRIENDS_OFFLINE_BACKGROUND_COLOR.r,
				BFL.FRIENDS_OFFLINE_BACKGROUND_COLOR.g,
				BFL.FRIENDS_OFFLINE_BACKGROUND_COLOR.b,
				BFL.FRIENDS_OFFLINE_BACKGROUND_COLOR.a
		end

		if button.lastBgR ~= bgR or button.lastBgG ~= bgG or button.lastBgB ~= bgB or button.lastBgA ~= bgA then
			button.background:SetColorTexture(bgR, bgG, bgB, bgA)
			button.lastBgR, button.lastBgG, button.lastBgB, button.lastBgA = bgR, bgG, bgB, bgA
		end

		-- Set status icon
		local statusTexture
		if friend.connected then
			if friend.dnd then
				statusTexture = "Interface\\FriendsFrame\\StatusIcon-DnD"
			elseif friend.afk then
				statusTexture = "Interface\\FriendsFrame\\StatusIcon-Away"
			else
				statusTexture = "Interface\\FriendsFrame\\StatusIcon-Online"
			end
		else
			statusTexture = "Interface\\FriendsFrame\\StatusIcon-Offline"
		end


		SetFriendStatusVisual(button, statusTexture)

		button.gameIcon:Hide()
		button.gameIcon.BFLTitleIconRequestKey = nil
		button.gameIcon.BFLTitleIconAppliedKey = nil
		button.lastClientProgram = nil -- Reset state

		self:SetGameAccountBadge(button.gameAccountBadge)
		self:UpdateModernGameIcons(button, friend)
		if button.gameIconOverlay then
			button.gameIconOverlay.friendData = nil
			button.gameIconOverlay:Hide()
		end

		-- Hide TravelPass button for WoW friends (they don't have it)
		if button.travelPassButton then
			button.travelPassButton:Hide()
		end

		-- Text handled by optimized shared cache (Phase 21)
	end -- end of if friend.type == "bnet"

	-- Formatting belongs to the current friend; pooled rows only apply the result.
	local line1Text, line2Text, line1BaseText, line1SuffixText = self:GetFormattedButtonText(friend)
	line1BaseText = line1BaseText or line1Text
	line1SuffixText = line1SuffixText or ""

	-- Favorites Icon (Feature: Display Favorites)
	-- CRITICAL: GetStringWidth/Height are EXPENSIVE WoW API calls - only call when state changes!
	-- Guard: Only BNet friends can have favorites (WoW friends never have isFavorite)
	local isFavorite = (friend.type == "bnet") and friend.isFavorite
	local showFavIcon = isFavorite and self.settingsCache.enableFavoriteIcon
	local iconStyle = self.settingsCache and self.settingsCache.favoriteIconStyle or "bfl"

	-- Optimized Phase 4: State Check for Text
	local textChanged = false
	local displayLine1 = line1Text
	if showFavIcon and isCompactMode and line1SuffixText ~= "" then
		local favoriteLayout = GetFavoriteIconLayout(
			nameSize,
			self.settingsCache and self.settingsCache.favoriteIconStyle
		)
		displayLine1 = line1BaseText .. favoriteLayout.compactSpacer .. line1SuffixText
	end
	if button.lastLine1Text ~= displayLine1 then
		EnsureFontSet(button.Name)
		button.Name:SetText(displayLine1)
		button.lastLine1Text = displayLine1
		textChanged = true
	end

	-- We check if favorite state changed OR if the text changed (which means width changed)
	-- Also check if font changed, as that affects text width
	if button.lastIsFavorite ~= showFavIcon
		or (showFavIcon and (textChanged or fontChanged or layoutChanged or button.lastFavoriteIconStyle ~= iconStyle))
	then
		button.lastIsFavorite = showFavIcon

		if showFavIcon then
			-- Ensure icon exists (Safety fallback)
			if not button.favoriteIcon then
				button.favoriteIcon = button:CreateTexture(nil, "OVERLAY")
				button.favoriteIcon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\star")
			end

			if button.lastFavoriteIconStyle ~= iconStyle then
				local favoriteAtlas = self:GetFavoriteIconAtlas(iconStyle)
				if favoriteAtlas then
					local applied = false
					if BFL.SetTextureOrAtlas then
						applied = BFL.SetTextureOrAtlas(
							button.favoriteIcon,
							favoriteAtlas,
							"Interface\\AddOns\\BetterFriendlist\\Icons\\star",
							true
						)
					elseif button.favoriteIcon.SetAtlas then
						local ok = pcall(button.favoriteIcon.SetAtlas, button.favoriteIcon, favoriteAtlas, true)
						applied = ok == true
					end
					if not applied then
						button.favoriteIcon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\star")
					end
				else
					button.favoriteIcon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\star")
				end
				button.lastFavoriteIconStyle = iconStyle
			end

			-- Position Update Logic (Hoisted for reuse)
			local function UpdateFavoriteIconPosition()
				if not button or not button.Name or not button.favoriteIcon then
					return
				end

				local _, fontSize = button.Name:GetFont()
				fontSize = tonumber(fontSize) or BASE_FONT_SIZE
				local activeIconStyle = self.settingsCache and self.settingsCache.favoriteIconStyle
				local favoriteLayout = GetFavoriteIconLayout(fontSize, activeIconStyle)
				button.favoriteIcon:SetSize(favoriteLayout.iconSize, favoriteLayout.iconSize)

				-- Re-measure width (crucial for delayed updates)
				local currentWidth = button.Name:GetStringWidth() or 0
				local baseText = (line1BaseText ~= "" and line1BaseText) or line1Text
				local nameWidth = button.Name:GetWidth() or 0
				if baseText ~= "" and nameWidth > 0 then
					local measure = self.favoriteMeasure
					if not measure then
						local parent = self.settingsSampleParent or self.scrollBox or button:GetParent()
						measure = parent:CreateFontString(nil, "ARTWORK")
						measure:Hide()
						measure:SetJustifyH("LEFT")
						measure:SetWordWrap(true)
						if measure.SetNonSpaceWrap then measure:SetNonSpaceWrap(true) end
						if measure.SetMaxLines then measure:SetMaxLines(0) end
						self.favoriteMeasure = measure
					end
					local path, size, flags = button.Name:GetFont()
					if path then SafeSetFont(measure, path, size, flags) end
					measure:SetWidth(nameWidth)
					EnsureFontSet(measure)
					measure:SetText(baseText)
					local baseWidth = measure:GetStringWidth() or 0
					measure:SetText("")
					if baseWidth > 0 then
						currentWidth = baseWidth
					end
				end

				button.favoriteIcon:ClearAllPoints()
				button.favoriteIcon:SetPoint(
					"TOPLEFT",
					button.Name,
					"TOPLEFT",
					currentWidth + favoriteLayout.xOffset,
					favoriteLayout.yOffset
				)
				button.favoriteIcon:Show()
			end

			-- Apply immediately
			UpdateFavoriteIconPosition()

			-- CRITICAL FIX: Re-apply on next frame if font changed or on reload.
			-- After /reload or SetFont, GetStringWidth() often returns 0 or incorrect values.
			local targetFriend = friend
			if not self.settingsSample and (fontChanged or textChanged or self:NeedsRenderOnShow()) then
				C_Timer.After(0, function()
					-- Only update if the button still belongs to the same friend
					if button.friendData == targetFriend and button:IsVisible() then
						UpdateFavoriteIconPosition()
					end
				end)
			end
		else
			if button.favoriteIcon then
				button.favoriteIcon:Hide()
			end
		end
	end

	if not isCompactMode then
		if button.lastLine2Text ~= line2Text then
			EnsureFontSet(button.Info)
			button.Info:SetText(line2Text)
			button.lastLine2Text = line2Text
		end
	end

	-- Row measurement and live rendering share this padding, so wrapped names
	-- receive their required height before the ScrollBox commits the element.
	local padding = button.textRightPadding or FRIEND_TEXT_BASE_RIGHT_PADDING
	local nameWidth = (button.Name and button.Name:GetWidth()) or (self:GetButtonWidth() - 44 - padding)
	if nameWidth and nameWidth > 0 then
		self:UpdateMultiAccountRow(button, friend, nameWidth)
	else
		self:UpdateMultiAccountRow(button, friend)
	end

	local TagChips = self.tagChips or BFL:GetModule("TagChips")
	if not isSelf and TagChips and TagChips.UpdateRowChips then
		TagChips:UpdateRowChips(
			button,
			friend,
			self,
			elementData and elementData.groupId,
			elementData and elementData._bflTagChipsRowData
		)
	end

	if FriendsUI and FriendsUI.StyleFriendCard then
		FriendsUI:StyleFriendCard(button, self.settingsSample and self.settingsCache or nil, isSelf and friend or nil)
	end

	local friendMenu = not isSelf and not self.settingsSample and BFL:GetModule("NativeFriendMenu")
	if friendMenu then friendMenu:UpdateRow(self, button, friend) end

	-- Ensure button is visible
	button:Show()
end

function renderer.UpdateInviteHeaderButton(self, button, data)
	EnsureFontSet(button.Text)
	button.Text:SetFormattedText(L.INVITE_HEADER, data.count)
	local collapsed = GetCVarBool("friendInvitesCollapsed")

	-- Store data on button for callbacks (important for OnMouseUp refresh)
	button.elementData = data

	-- PERFY OPTIMIZATION: Direct cache access
	-- APPLY TEXT ALIGNMENT (Feature Request)
	local align = self.settingsCache.groupHeaderAlign or "LEFT"
	if button.Text then
		button.Text:ClearAllPoints()
		if align == "CENTER" then
			button.Text:SetPoint("CENTER", button, "CENTER", 0, 0)
			button.Text:SetJustifyH("CENTER")
		elseif align == "RIGHT" then
			button.Text:SetPoint("RIGHT", button, "RIGHT", -22, 0)
			button.Text:SetJustifyH("RIGHT")
		else -- "LEFT" (Default)
			button.Text:SetPoint("LEFT", button, "LEFT", 22, 0)
			button.Text:SetJustifyH("LEFT")
		end
	end

	-- PERFY OPTIMIZATION: Direct cache access
	-- ARROW ALIGNMENT & VISIBILITY
	local showArrow = self.settingsCache.showGroupArrow
	if showArrow == nil then
		showArrow = true
	end
	local arrowAlign = self.settingsCache.groupArrowAlign or "LEFT"

	-- Reset visibility
	if button.DownArrow then
		button.DownArrow:Hide()
	end
	if button.RightArrow then
		button.RightArrow:Hide()
	end

	if showArrow then
		local targetArrow = collapsed and button.RightArrow or button.DownArrow
		if targetArrow then
			targetArrow:Show()
			targetArrow:ClearAllPoints()

			-- Restore normal textures (resetting overrides)
			SetGroupHeaderArrowTexture(targetArrow, targetArrow == button.DownArrow and "down" or "right", false)

			-- Position Calculation
			local point, x, y
			if arrowAlign == "RIGHT" then
				point = "RIGHT"
				-- Flip right arrow to point left if aligned right
				if targetArrow == button.RightArrow then
					SetGroupHeaderArrowTexture(targetArrow, "right", true)
				end
				x = (targetArrow == button.DownArrow) and -8 or -6
				y = (targetArrow == button.DownArrow) and -2 or 0
			elseif arrowAlign == "CENTER" then
				point = "CENTER"
				if align == "CENTER" then
					local textWidth = button.Text and button.Text:GetStringWidth() or 0
					local offset = (textWidth / 2) + 12
					x = -offset
				else
					x = (targetArrow == button.DownArrow) and 0 or 2
				end
				y = (targetArrow == button.DownArrow) and -2 or 0
			else -- LEFT (Default)
				point = "LEFT"
				x = (targetArrow == button.DownArrow) and 6 or 8
				y = (targetArrow == button.DownArrow) and -2 or 0
			end

			targetArrow:SetPoint(point, x, y)

			-- Mouse Scripts for Arrow depression
			if not button.isArrowScriptHooked then
				button:SetScript("OnMouseDown", function(self)
					if self.DownArrow and self.DownArrow:IsShown() then
						local p, relativeTo, relativePoint, x, y = self.DownArrow:GetPoint()
						if p then
							self.DownArrow:SetPoint(p, relativeTo, relativePoint, x + 1, y - 1)
						end
					end
					if self.RightArrow and self.RightArrow:IsShown() then
						local p, relativeTo, relativePoint, x, y = self.RightArrow:GetPoint()
						if p then
							self.RightArrow:SetPoint(p, relativeTo, relativePoint, x + 1, y - 1)
						end
					end
				end)

				button:SetScript(
					"OnMouseUp",
					function(self) -- Trigger update via element factory if possible, or just re-run this function
						if FriendsList and FriendsList.UpdateInviteHeaderButton and self.elementData then
							FriendsList:UpdateInviteHeaderButton(self, self.elementData)
						end
					end
				)
				button.isArrowScriptHooked = true
			end
		end
	end

	-- Apply font scaling to header text
	local FontManager = BFL.FontManager
	if FontManager and button.Text then
		FontManager:ApplyFontSize(button.Text)
	end

	-- Setup OnClick handler for collapse/expand (only once)
	if not button.handlerRegistered then
		button:SetScript("OnClick", function(self)
			local collapsed = GetCVarBool("friendInvitesCollapsed")
			SetCVar("friendInvitesCollapsed", collapsed and "0" or "1")

			-- Force full rebuild of display list
			BFL:ForceRefreshFriendsList()
		end)
		button.handlerRegistered = true
	end

	-- Ensure button is visible
	button:Show()
end

function renderer.UpdateInviteButton(self, button, data)
	local inviteID, accountName
	button.friendLevel = nil

	-- Get invite info from mock or real API
	if BFL.MockFriendInvites.enabled then
		local mockInvite = BFL.MockFriendInvites.invites[data.inviteIndex]
		if mockInvite then
			inviteID = mockInvite.inviteID
			accountName = mockInvite.accountName
			button.friendLevel = mockInvite.friendLevel
		end
	else
		local inviteInfo = BFL.GetBNetFriendInviteInfo and BFL.GetBNetFriendInviteInfo(data.inviteIndex)
		if inviteInfo then
			inviteID = inviteInfo.inviteID
			accountName = inviteInfo.accountName
			button.friendLevel = inviteInfo.friendLevel
		end
	end

	if not inviteID then
		button.inviteID, button.inviteIndex = nil, nil
		button:Hide()
		return
	end

	-- Get current button height to determine if compact mode
	local height = button:GetHeight()
	local isCompact = height < 25

	-- Set name with cyan color (BNet style)
	EnsureFontSet(button.Name)
	local privacy = BFL.StreamerMode
	if privacy and privacy.GetRequestDisplayName then
		accountName = privacy:GetRequestDisplayName(accountName, button.friendLevel)
	end
	button.Name:SetText((FRIENDS_BNET_NAME_COLOR_CODE or "|cff82c5ff") .. BFL:GetSafeAccountName(accountName) .. "|r")

	-- Set Info text ALWAYS
	EnsureFontSet(button.Info)
	button.Info:SetText(L.INVITE_TAP_TEXT)

	-- Adjust positioning based on compact mode
	button.Name:ClearAllPoints()

	if isCompact then
		-- Compact mode: single line, vertically centered
		button.Name:SetPoint("LEFT", 10, 0)
		button.Info:Hide()
	else
		-- Normal mode: two-line layout (Info uses XML relative positioning)
		button.Name:SetPoint("TOPLEFT", 10, -6)
		button.Info:Show()
	end

	-- Apply font scaling (must be called after text is set)
	local FontManager = BFL.FontManager
	if FontManager then
		FontManager:ApplyFontSize(button.Name)
		if not isCompact then
			FontManager:ApplyFontSize(button.Info)
		end
		-- Apply to button text if exists
		if button.AcceptButton and button.AcceptButton:GetFontString() then
			FontManager:ApplyFontSize(button.AcceptButton:GetFontString())
		end
		if button.DeclineButton and button.DeclineButton:GetFontString() then
			FontManager:ApplyFontSize(button.DeclineButton:GetFontString())
		end
	end

	-- Store invite data
	button.inviteID = inviteID
	button.inviteIndex = data.inviteIndex

	-- Setup Accept button OnClick handler
	if button.AcceptButton and not button.AcceptButton.handlerRegistered then
		button.AcceptButton:SetScript("OnClick", function(self)
			local parent = self:GetParent()
			if parent.inviteID then
				if BFL.MockFriendInvites.enabled then
					-- Mock: Remove from list and refresh
					for i, invite in ipairs(BFL.MockFriendInvites.invites) do
						if invite.inviteID == parent.inviteID then
							table.remove(BFL.MockFriendInvites.invites, i)
							break
						end
					end
					BFL:ForceRefreshFriendsList()
				else
					-- Real API call
					BNAcceptFriendInvite(parent.inviteID)
				end
			end
		end)
		button.AcceptButton.handlerRegistered = true
	end

	-- Setup Decline button OnClick handler
	if button.DeclineButton and not button.DeclineButton.handlerRegistered then
		button.DeclineButton:SetScript("OnClick", function(self)
			local parent = self:GetParent()
			if not parent.inviteID or not parent.inviteIndex then
				return
			end

			local inviteID, inviteIndex = parent.inviteID, parent.inviteIndex
			local isMock = BFL.MockFriendInvites.enabled

			if not BFL.OpenSimpleContextMenu then
				return
			end

			local items = {
				{
					text = BFL.L.DECLINE or DECLINE or "Decline",
					func = function()
						if parent.inviteID ~= inviteID or isMock ~= BFL.MockFriendInvites.enabled then return end
						if isMock then
							-- Mock: Remove from list and refresh
							for i, invite in ipairs(BFL.MockFriendInvites.invites) do
								if invite.inviteID == inviteID then
									table.remove(BFL.MockFriendInvites.invites, i)
									break
								end
							end
							BFL:ForceRefreshFriendsList()
						elseif BFL.Compat.ResolveBNetFriendInvite(inviteIndex, inviteID) then
							BNDeclineFriendInvite(inviteID)
						end
					end,
				},
			}

			if not isMock then
				items[#items + 1] = {
					text = REPORT_PLAYER or "Report Player",
					func = function()
						if parent.inviteID == inviteID then
							BFL.Compat.ReportBNetFriendInvite(inviteIndex, inviteID)
						end
					end,
				}
				if BFL.CanBlockBNetFriendInviteByIndex(inviteIndex, inviteID) then
					items[#items + 1] = {
						text = BLOCK_INVITES or "Block Invites",
						destructive = true,
						func = function()
							if parent.inviteID == inviteID and BFL.CanBlockBNetFriendInviteByIndex(inviteIndex, inviteID) and BFL.SetBNetBlocked then
								BFL.SetBNetBlocked(inviteID, true)
							end
						end,
					}
				end
			end

			BFL.OpenSimpleContextMenu(self, "BFL_BNetInviteDeclineDropdown", items)
		end)
		button.DeclineButton.handlerRegistered = true
	end

	-- Ensure button is visible
	button:Show()
end

FriendsList.windowRenderer = renderer
