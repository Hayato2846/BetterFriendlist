local _, BFL = ...
local FontManager = BFL.FontManager
local GuildFrame = BFL:GetModule("GuildFrame")
local bindings = BFL.DeferredViewsSources.GuildFrame()
BFL.DeferredViewsSources.GuildFrame = nil

local CLASS_ICON_OFFSET = bindings.classIconOffset
local CLASS_ICON_SIZE = bindings.classIconSize
local GetAccentColor = bindings.GetAccentColor
local GetGuildActions = bindings.GetGuildActions
local GetGuildRosterData = bindings.GetGuildRosterData
local GetMemberProfession = bindings.GetMemberProfession
local GetRosterNickname = bindings.GetRosterNickname
local STATUS_ICON_SIZE = bindings.statusIconSize
local STATUS_TEX_AFK = bindings.statusTexAfk
local STATUS_TEX_DND = bindings.statusTexDnd
local STATUS_TEX_MOBILE = bindings.statusTexMobile
local ShouldShowClassIcons = bindings.ShouldShowClassIcons
local ShouldUseGuildNicknames = bindings.ShouldUseGuildNicknames
local ZEBRA_EVEN_COLOR = bindings.zebraEvenColor
local ZEBRA_ODD_COLOR = bindings.zebraOddColor

function GuildFrame:SetupMemberButton(button, settingsSample)
	-- Background (zebra striping)
	button.bg = button:CreateTexture(nil, "BACKGROUND")
	button.bg:SetAllPoints()
	button.bg:SetColorTexture(0, 0, 0, 0)

	-- Class icon
	button.iconBorder = button:CreateTexture(nil, "BORDER")
	button.iconBorder:SetColorTexture(0, 0, 0, 0.85)
	button.iconBorder:Hide()

	button.classIcon = button:CreateTexture(nil, "ARTWORK")
	button.classIcon:SetSize(CLASS_ICON_SIZE, CLASS_ICON_SIZE)
	button.classIcon:SetPoint("TOPLEFT", button, "TOPLEFT", CLASS_ICON_OFFSET, -8)

	-- Primary name line
	button.nameText = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	FontManager:ApplyDefaultSlugToFontString(button.nameText)
	button.nameText:SetPoint("TOPLEFT", button.classIcon, "TOPRIGHT", 4, 1)
	button.nameText:SetJustifyH("LEFT")
	button.nameText:SetMaxLines(1)
	button.nameText:SetWordWrap(false)
	button.nameText:SetNonSpaceWrap(false)
	button.nameText:SetShadowColor(0, 0, 0, 0.9)
	button.nameText:SetShadowOffset(1, -1)

	-- Status icon (Blizzard AFK/DND/Mobile textures; hidden for online & offline)
	button.statusIcon = button:CreateTexture(nil, "OVERLAY")
	button.statusIcon:SetSize(STATUS_ICON_SIZE, STATUS_ICON_SIZE)
	button.statusIcon:Hide()

	button.rowAction = CreateFrame("Button", nil, button)
	button.rowAction:SetSize(18, 18)
	button.rowAction:SetPoint("RIGHT", button, "RIGHT", -5, 0)
	button.rowAction.icon = button.rowAction:CreateTexture(nil, "ARTWORK")
	button.rowAction.icon:SetPoint("TOPLEFT", button.rowAction, "TOPLEFT", 2, -2)
	button.rowAction.icon:SetPoint("BOTTOMRIGHT", button.rowAction, "BOTTOMRIGHT", -2, 2)
	button.rowAction.icon:SetAlpha(0.82)
	button.rowAction:RegisterForClicks("LeftButtonUp")
	button.rowAction:SetScript("OnClick", function(actionButton)
		local memberData = actionButton:GetParent() and actionButton:GetParent().memberData
		if not memberData then
			return
		end
		local actions = GetGuildActions()
		if self.professionFilterID and actions and actions.QueryMemberRecipes then
			actions:QueryMemberRecipes(memberData, self.professionFilterID)
		end
	end)
	button.rowAction:SetScript("OnEnter", function(actionButton)
		actionButton.icon:SetAlpha(1)
		if not self.professionFilterID then
			return
		end
		GameTooltip:SetOwner(actionButton, "ANCHOR_RIGHT")
		local professionName = GetMemberProfession(actionButton:GetParent().memberData, self.professionFilterID)
		GameTooltip:SetText(string.format(
			(L and L.GUILD_PROFESSION_VIEW_RECIPES) or "View %s Recipes",
			professionName or self.professionFilterName or PROFESSIONS_COLUMN_LABEL or "Profession"
		))
		GameTooltip:Show()
	end)
	button.rowAction:SetScript("OnLeave", function(actionButton)
		actionButton.icon:SetAlpha(0.82)
		if GameTooltip:IsOwned(actionButton) then
			GameTooltip:Hide()
		end
	end)

	-- Secondary info line (rank, level, class, zone/last online)
	button.rankText = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	FontManager:ApplyDefaultSlugToFontString(button.rankText)
	button.rankText:SetJustifyH("LEFT")
	button.rankText:SetTextColor(0.6, 0.6, 0.6)
	button.rankText:SetMaxLines(1)
	button.rankText:SetWordWrap(false)
	button.rankText:SetNonSpaceWrap(false)
	button.rankText:SetShadowColor(0, 0, 0, 0.75)
	button.rankText:SetShadowOffset(1, -1)

	-- Level text
	button.levelText = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	FontManager:ApplyDefaultSlugToFontString(button.levelText)
	button.levelText:SetJustifyH("CENTER")
	button.levelText:Hide()

	-- Zone text
	button.zoneText = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	FontManager:ApplyDefaultSlugToFontString(button.zoneText)
	button.zoneText:SetJustifyH("LEFT")
	button.zoneText:SetMaxLines(1)
	button.zoneText:SetWordWrap(false)
	button.zoneText:Hide()

	-- Item Level text
	button.ilvlText = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	FontManager:ApplyDefaultSlugToFontString(button.ilvlText)
	button.ilvlText:SetJustifyH("RIGHT")
	button.ilvlText:SetTextColor(GetAccentColor(1, 0.82, 0, 1))
	button.ilvlText:Hide()

	-- Highlight texture
	button.highlight = button:CreateTexture(nil, "HIGHLIGHT")
	button.highlight:SetAllPoints()
	button.highlight:SetColorTexture(GetAccentColor(1, 0.82, 0, 0.14))

	button.selectionBar = button:CreateTexture(nil, "OVERLAY")
	button.selectionBar:SetPoint("TOPLEFT", button, "TOPLEFT", 0, -3)
	button.selectionBar:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 3)
	button.selectionBar:SetWidth(2)
	button.selectionBar:Hide()

	if settingsSample then
		button:EnableMouse(false)
		button.rowAction:EnableMouse(false)
		return
	end

	-- Enable mouse
	button:EnableMouse(true)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	-- Click / hover handlers (Retail ScrollBox buttons are recycled; Classic buttons
	-- also call SetupMemberButton but additionally set their own OnClick - the hook
	-- below is harmless there because it is simply overridden)
	local self = self
	button:SetScript("OnClick", function(btn, mouseButton)
		self:OnMemberClick(btn, mouseButton)
	end)
	button:SetScript("OnEnter", function(btn)
		self:OnMemberEnter(btn)
	end)
	button:SetScript("OnLeave", function(btn)
		if GameTooltip:IsOwned(btn) then GameTooltip:Hide() end
	end)
end

-- GuildRosterData supplies readable strings. A roster index can change on any refresh.
local function IsSelectedMember(selected, member)
	if not selected then return false end
	if selected.guid and selected.guid ~= "" and member.guid and member.guid ~= "" then
		return selected.guid == member.guid
	end
	local name = selected.fullName
	return name and name ~= "" and name ~= "Unknown" and name ~= UNKNOWN and name ~= UNKNOWNOBJECT
		and name == member.fullName
end

function GuildFrame:UpdateMemberButton(button, member, dataIndex)
	if not button or not member then return end

	-- Store reference
	button.memberData = member

	-- Zebra striping
	if IsSelectedMember(self.selectedMember, member) then
		local r, g, b = GetAccentColor(1, 0.82, 0, 1)
		button.bg:SetColorTexture(r, g, b, 0.15)
		if button.selectionBar then
			button.selectionBar:SetColorTexture(r, g, b, 0.9)
			button.selectionBar:Show()
		end
	elseif dataIndex % 2 == 0 then
		button.bg:SetColorTexture(ZEBRA_EVEN_COLOR.r, ZEBRA_EVEN_COLOR.g, ZEBRA_EVEN_COLOR.b, ZEBRA_EVEN_COLOR.a)
		if button.selectionBar then
			button.selectionBar:Hide()
		end
	else
		button.bg:SetColorTexture(ZEBRA_ODD_COLOR.r, ZEBRA_ODD_COLOR.g, ZEBRA_ODD_COLOR.b, ZEBRA_ODD_COLOR.a)
		if button.selectionBar then
			button.selectionBar:Hide()
		end
	end

	-- Class icon
	if button.classIcon then
		local shown = ShouldShowClassIcons(self.settingsSampleDB)
			and BFL.ClassUtils:ApplyClassIcon(button.classIcon, member.classFile, self.settingsSampleDB)
		button.classIcon:SetShown(not not shown)
		if button.iconBorder then button.iconBorder:SetShown(not not shown) end
	end

	-- Name with class color
	local classColor = RAID_CLASS_COLORS and RAID_CLASS_COLORS[member.classFile]
	local nameColor = classColor and format("|cff%02x%02x%02x", classColor.r * 255, classColor.g * 255, classColor.b * 255) or "|cffffffff"
	local statusSuffix = ""
	if member.isAFK then
		statusSuffix = " |cffff8000" .. (CHAT_FLAG_AFK or "<AFK>") .. "|r"
	elseif member.isDND then
		statusSuffix = " |cffff0000" .. (CHAT_FLAG_DND or "<DND>") .. "|r"
	elseif member.isMobile then
		statusSuffix = " |cff82c5ff" .. (REMOTE_CHAT or "(Mobile)") .. "|r"
	end

	if button.nameText then
		local displayName = Ambiguate(member.fullName, "guild")
		local nickname = ShouldUseGuildNicknames(self.settingsSampleDB) and GetRosterNickname(member)
		if nickname and nickname ~= "" then
			displayName = nickname
		end
		if member.online then
			button.nameText:SetText(nameColor .. displayName .. "|r" .. statusSuffix)
		else
			button.nameText:SetText("|cff808080" .. displayName .. "|r")
		end
	end

	local provider = GetGuildRosterData()
	local canViewRecipes = not member._isMock
		and self.professionFilterID
		and provider and provider.HasGuildRecipeAPI and provider:HasGuildRecipeAPI()
		and GetMemberProfession(member, self.professionFilterID)

	-- Status icon (Blizzard AFK/DND/Mobile, hidden for plain online)
	if button.statusIcon then
		button.statusIcon:ClearAllPoints()
		button.statusIcon:SetPoint("TOPRIGHT", button, "TOPRIGHT", canViewRecipes and -27 or -7, -7)
		if member.online and member.isDND then
			button.statusIcon:SetTexture(STATUS_TEX_DND)
			button.statusIcon:SetVertexColor(1, 1, 1, 1)
			button.statusIcon:Show()
		elseif member.online and member.isAFK then
			button.statusIcon:SetTexture(STATUS_TEX_AFK)
			button.statusIcon:SetVertexColor(1, 1, 1, 1)
			button.statusIcon:Show()
		elseif member.online and member.isMobile then
			button.statusIcon:SetTexture(STATUS_TEX_MOBILE)
			button.statusIcon:SetVertexColor(1, 1, 1, 1)
			button.statusIcon:Show()
		else
			button.statusIcon:Hide()
		end
	end

	if button.rowAction then
		if canViewRecipes then
			button.rowAction.icon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\tool.blp")
			button.rowAction:Show()
		else
			button.rowAction:Hide()
		end
	end

	-- Offline dim (alpha on classIcon only; name handled via color)
	if button.classIcon then
		button.classIcon:SetAlpha(member.online and 1.0 or 0.55)
	end

	local locationText = ""
	if member.online then
		locationText = member.zone or ""
	else
		locationText = self:FormatLastOnline(member)
	end
	local levelLabel = LEVEL_ABBR or LEVEL or "Level"
	local levelText = ""
	if member.level and member.level > 0 then
		levelText = string.format("%s %d", levelLabel, member.level)
	end
	local infoParts = {}
	if self.professionFilterID then
		local professionName = GetMemberProfession(member, self.professionFilterID)
		if professionName and professionName ~= "" then
			table.insert(infoParts, professionName)
		end
	end
	if member.rank and member.rank ~= "" then
		table.insert(infoParts, member.rank)
	end
	if levelText ~= "" then
		table.insert(infoParts, levelText)
	end
	if member.className and member.className ~= "" then
		table.insert(infoParts, member.className)
	end
	if locationText ~= "" then
		table.insert(infoParts, locationText)
	end
	if button.rankText then
		button.rankText:SetText(table.concat(infoParts, " - "))
		if member.online then
			button.rankText:SetTextColor(0.72, 0.72, 0.62)
		else
			button.rankText:SetTextColor(0.5, 0.5, 0.5)
		end
	end

	if button.levelText then
		button.levelText:SetText("")
		button.levelText:Hide()
	end

	if button.zoneText then
		button.zoneText:SetText("")
		button.zoneText:Hide()
	end

	if button.ilvlText then
		button.ilvlText:SetText("")
		button.ilvlText:Hide()
	end

	-- Apply responsive row layout
	self:ApplyColumnWidths(button)
end

-- ========================================
-- Last Online Formatting
-- ========================================
