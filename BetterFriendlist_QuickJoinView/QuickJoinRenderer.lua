local _, BFL = ...
local QuickJoin = BFL:GetModule("QuickJoin")
local GetScaledQuickJoinValue, IsModernSocialUIActive, L, QUICK_JOIN_CARD_BASE_HEIGHT = BFL.DeferredViewsSources.QuickJoin()
BFL.DeferredViewsSources.QuickJoin = nil

function QuickJoin:InitializeRetailScrollBox(frame)
	if not BFL.HasModernScrollBox then
		return false
	end

	local contentInset = frame and frame.ContentInset
	local scrollBoxContainer = contentInset and contentInset.ScrollBoxContainer
	local scrollBox = scrollBoxContainer and scrollBoxContainer.ScrollBox
	local scrollBar = contentInset and contentInset.ScrollBar
	if not scrollBoxContainer or not scrollBox or not scrollBar then
		return false
	end

	frame.ScrollBox = scrollBox
	frame.ScrollBar = scrollBar

	if self.retailScrollBox == scrollBox and self.retailScrollBar == scrollBar then
		self:UpdateRetailScrollBoxWidth()
		return true
	end

	self.dataProvider = self.dataProvider or CreateDataProvider()

	local view = CreateScrollBoxListLinearView()
	view:SetElementInitializer("BetterFriendlistQuickJoinCardTemplate", function(button, elementData)
		if not elementData or not elementData.groupInfo then
			button.entry = nil
			button.guid = nil
			return
		end
		self:OnScrollBoxInitialize(button, elementData)
	end)
	view:SetElementExtentCalculator(function()
		-- Modern follows the 12.1 text scale. Legacy deliberately retains the
		-- fixed 65 px card contract from v2.7.0.
		return IsModernSocialUIActive()
			and GetScaledQuickJoinValue(QUICK_JOIN_CARD_BASE_HEIGHT)
			or QUICK_JOIN_CARD_BASE_HEIGHT
	end)
	if IsModernSocialUIActive() then
		view:SetPadding(10, 10, 6, 6, 3)
	else
		view:SetPadding(5, 5, 5, 5, 2)
	end

	if not BFL.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view) then
		return false
	end

	self.retailScrollBoxContainer = scrollBoxContainer
	self.retailScrollBox = scrollBox
	self.retailScrollBar = scrollBar
	self.retailScrollBoxView = view

	if self.retailScrollBarHooked ~= scrollBar then
		scrollBar:HookScript("OnShow", function()
			self:UpdateRetailScrollBoxWidth()
		end)
		scrollBar:HookScript("OnHide", function()
			self:UpdateRetailScrollBoxWidth()
		end)
		self.retailScrollBarHooked = scrollBar
	end

	self:UpdateRetailScrollBoxWidth()
	return true
end

function QuickJoin:OnScrollBoxInitialize(button, elementData)
	local entry = elementData
	local info = entry.groupInfo

	-- 1. Set Icon (Activity Type)
	if button.Icon then
		local icon = info.activityIcon
		if not icon or icon == 0 then
			icon = 134400 -- Interface\Icons\INV_Misc_QuestionMark
		end

		-- Debug Icon
		-- BFL:DebugPrint("SetIcon:", info.groupTitle, icon, type(icon))

		button.Icon:SetTexture(icon)

		-- Handle EJ Icons (Crop to remove transparent padding)
		if info.isEJIcon then
			-- EJ Button images are usually in a texture atlas with padding
			-- Standard crop for EJ list buttons (from EncounterJournal.xml):
			button.Icon:SetTexCoord(0.00390625, 0.71484375, 0.0078125, 0.65625)
		else
			button.Icon:SetTexCoord(0, 1, 0, 1)
		end

		button.Icon:SetShown(true)
	end

	-- 2. Set Title (Group Name)
	if button.Title then
		button.Title:SetText(info.groupTitle or "")
	end

	-- 3. Set Activity (New Line)
	if button.Activity then
		local activityName = info.activityName
		if not activityName or activityName == "" then
			activityName = ""
		end
		button.Activity:SetText(activityName)
	end

	-- 4. Set Details (Leader + Friends)
	if button.Details then
		-- Leader Name (colored)
		local leaderName = info.leaderName or ""
		local leaderColor = info.leaderColor or "|cffffffff"
		local details = ""
		local hasDetails = false

		-- Only show leader if name is not empty
		-- 12.0.0+: leaderName may be secret - use truthiness check when secret
		if (info._hasSecretValues and leaderName) or (not info._hasSecretValues and leaderName ~= "") then
			details = L.LEADER_LABEL .. " " .. leaderColor .. leaderName .. "|r"
			hasDetails = true
		end

		-- Add other friends if present (already colored in GetGroupInfo)
		if info.otherFriends and #info.otherFriends > 0 then
			local friendsList = table.concat(info.otherFriends, ", ")
			if hasDetails then
				details = details .. " (+ " .. friendsList .. ")"
			else
				details = "+ " .. friendsList
			end
		end

		button.Details:SetText(details)
	end

	-- 5. Set Member Count (New Frame)
	if button.MemberCount then
		local tanks = info.numTanks or 0
		local healers = info.numHealers or 0
		local dps = info.numDPS or 0

		-- numMembers may be a secret value (not a number) in restricted mode.
		-- In that case, compute it from role counts if available.
		local count
		if type(info.numMembers) == "number" then
			count = info.numMembers
		elseif tanks + healers + dps > 0 then
			count = tanks + healers + dps
		else
			count = 1
		end

		-- Format: "14 (1/2/11)" - Show roles when available
		if tanks == 0 and healers == 0 and dps == 0 then
			-- No role data available: Just show count
			button.MemberCount:SetText(string.format("|cffffd100%d|r", count))
		else
			-- Role data available (from API or cached from non-secret state)
			button.MemberCount:SetText(
				string.format("|cffffd100%d|r |cffffffff(%d/%d/%d)|r", count, tanks, healers, dps)
			)
		end
	end

	-- 6. Update Role Icons
	if button.RoleContainer then
		local container = button.RoleContainer
		if container.TankIcon then
			container.TankIcon:SetShown(info.needTank)
		end
		if container.HealerIcon then
			container.HealerIcon:SetShown(info.needHealer)
		end
		if container.DPSIcon then
			container.DPSIcon:SetShown(info.needDamage)
		end

		-- Layout role icons (simple horizontal stack)
		local lastIcon = nil
		local icons = { container.TankIcon, container.HealerIcon, container.DPSIcon }
		for _, icon in ipairs(icons) do
			if icon and icon:IsShown() then
				icon:ClearAllPoints()
				if lastIcon then
					icon:SetPoint("LEFT", lastIcon, "RIGHT", 2, 0)
				else
					icon:SetPoint("LEFT", container, "LEFT", 0, 0)
				end
				lastIcon = icon
			end
		end
	end

	-- 5. Setup Join Button
	if button.JoinButton then
		button.JoinButton:SetEnabled(info.canJoin)
		button.JoinButton:SetText(info.lfgListCensored and (CENSORED_LFG_GROUP_SHOW or SHOW or "Show") or JOIN)
		button.JoinButton:SetScript("OnClick", function()
			if entry.groupInfo and entry.groupInfo.lfgListCensored then
				self:RevealCensoredGroup(entry.guid)
			else
				self:RequestToJoin(entry.guid)
			end
		end)
	end

	-- 6. CRITICAL: Store button references for selection system
	button.guid = entry.guid
	button.entry = entry
	self.selectedButtons[entry.guid] = button

	-- 7. Setup Click Handler for selection
	button:SetScript("OnClick", function(btn, mouseButton)
		BetterQuickJoinGroupButton_OnClick(btn, mouseButton)
	end)

	-- 8. Update selection visual if this button is the selected one
	if button.Selected then
		if self.selectedGUID == entry.guid then
			button.Selected:Show()
		else
			button.Selected:Hide()
		end
	end
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.StyleQuickJoinCard then
		FriendsUI:StyleQuickJoinCard(button)
	end

	-- 9. Tooltip
	button:SetScript("OnEnter", function()
		BFL_Tooltip:SetOwner(button, "ANCHOR_RIGHT")
		entry:ApplyToTooltip(BFL_Tooltip)
		BFL_Tooltip:Show()
	end)
	button:SetScript("OnLeave", function()
		BFL_Tooltip:Hide()
	end)
end

local FormatQuickJoinLevel, GetCensoredLFGGroupName, GetSafePlayerInfoByGUID, GetScaledQuickJoinValue, IsModernSocialUIActive,
	L, MAX_NUM_DISPLAYED_QUEUES, QUICK_JOIN_ENTRY_NAME_SEPARATION, QUICK_JOIN_ENTRY_VERTICAL_PADDING, QUICK_JOIN_ROLE_ATLASES_BORDERLESS,
	QuickJoinEntry = BFL.DeferredViewsSources.QuickJoinPresentation()
BFL.DeferredViewsSources.QuickJoinPresentation = nil

local function EnsureQuickJoinFontArray(frame, arrayName, baseKey)
	local array = frame[arrayName]
	if not array then
		array = {}
		frame[arrayName] = array
	end

	local baseFontString = frame[baseKey]
	if baseFontString and not array[1] then
		array[1] = baseFontString
	end

	return array
end

function QuickJoinEntry:ApplyToFrame(frame)
	if not frame then
		return
	end

	local members = EnsureQuickJoinFontArray(frame, "Members", "MemberName")
	local queues = EnsureQuickJoinFontArray(frame, "Queues", "QueueName")
	local canJoin = self:CanJoin()
	local modern = IsModernSocialUIActive()
	local verticalPadding = GetScaledQuickJoinValue(QUICK_JOIN_ENTRY_VERTICAL_PADDING)
	if frame.MemberName then
		frame.MemberName:ClearAllPoints()
		frame.MemberName:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, modern and -verticalPadding or -8)
	end

	for i = 1, #self.displayedMembers do
		local member = self.displayedMembers[i]
		local name, color, _, playerLink = BetterFriendlist_GetRelationshipInfo(member.guid, nil, member.clubId)
		local nameObj = members[i]
		if not nameObj then
			nameObj = frame:CreateFontString(nil, "ARTWORK", "BetterQuickJoinButtonMemberTemplate")
			members[i] = nameObj
		end
		if i > 1 then
			nameObj:ClearAllPoints()
			nameObj:SetPoint("TOPLEFT", members[i - 1], "BOTTOMLEFT", 0, -QUICK_JOIN_ENTRY_NAME_SEPARATION)
			if modern then
				nameObj:SetPoint("TOPRIGHT", members[i - 1], "BOTTOMRIGHT", 0, -QUICK_JOIN_ENTRY_NAME_SEPARATION)
			end
		end

		local displayName = name or member.name or playerLink or ""
		nameObj.playerLink = playerLink
		nameObj.name = displayName

		if not BFL:IsSecret(displayName) then
			if i < #self.displayedMembers then
				displayName = displayName .. ","
			end

			if self.zombieMemberIndices[i] or not canJoin then
				displayName = DISABLED_FONT_COLOR_CODE .. displayName .. FONT_COLOR_CODE_CLOSE
			else
				displayName = (color or FRIENDS_WOW_NAME_COLOR_CODE) .. displayName .. FONT_COLOR_CODE_CLOSE
			end
		end

		nameObj:SetText(displayName)
		nameObj:Show()
	end

	for i = #self.displayedMembers + 1, #members do
		members[i]:Hide()
	end

	local firstQueue = self.displayedQueues[1]
	local queueData = firstQueue and firstQueue.queueData
	local useGroupIcon = queueData and queueData.queueType == "lfglist"
	if frame.Icon then
		local atlas = useGroupIcon and "socialqueuing-icon-group"
			or (modern and "friends-icon-eye" or "socialqueuing-icon-eye")
		BFL.SetTextureOrAtlas(frame.Icon, atlas)
		if modern then
			frame.Icon:SetSize(
				GetScaledQuickJoinValue(20),
				GetScaledQuickJoinValue(useGroupIcon and 18 or 20)
			)
		elseif frame.MemberName then
			frame.Icon:SetHeight(math.max(17, frame.MemberName:GetHeight()))
			frame.Icon:SetWidth(math.max(16, frame.Icon:GetHeight() * 0.95))
		end
		frame.Icon:SetDesaturation(canJoin and 0 or 1)
		frame.Icon:SetAlpha(canJoin and 0.9 or 0.3)
	end

	if frame.QueueName and frame.MemberName and frame.Icon then
		frame.QueueName:ClearAllPoints()
		frame.QueueName:SetPoint("TOPLEFT", frame.MemberName, "TOPRIGHT", frame.Icon:GetWidth() + (modern and 6 or 4), 0)
		if modern then
			frame.QueueName:SetPoint("RIGHT", frame, "RIGHT", -7, 0)
		end
	end

	for i = 1, #self.displayedQueues do
		local queue = self.displayedQueues[i]
		local queueObj = queues[i]
		if not queueObj then
			queueObj = frame:CreateFontString(nil, "ARTWORK", "BetterQuickJoinButtonQueueTemplate")
			queues[i] = queueObj
		end
		if i > 1 then
			queueObj:ClearAllPoints()
			queueObj:SetPoint("TOPLEFT", queues[i - 1], "BOTTOMLEFT", 0, -QUICK_JOIN_ENTRY_NAME_SEPARATION)
			if modern then
				queueObj:SetPoint("TOPRIGHT", queues[i - 1], "BOTTOMRIGHT", 0, -QUICK_JOIN_ENTRY_NAME_SEPARATION)
			end
		end

		if i == MAX_NUM_DISPLAYED_QUEUES and i ~= #self.displayedQueues then
			local color = canJoin and "|cffcccccc" or DISABLED_FONT_COLOR_CODE
			queueObj:SetText(
				string.format(color .. "+%d" .. FONT_COLOR_CODE_CLOSE, 1 + #self.displayedQueues - MAX_NUM_DISPLAYED_QUEUES)
			)
			queueObj:Show()
			break
		end

		local queueName = queue.cachedQueueName or ""
		if not BFL:IsSecret(queueName) then
			if queue.queueData and queue.queueData.queueType == "lfglist" then
				queueName = string.format(LFG_LIST_IN_QUOTES, queueName)
			end
			if i < #self.displayedQueues then
				queueName = queueName .. PLAYER_LIST_DELIMITER
			end
			if self.zombieQueueIndices[i] or not canJoin then
				queueName = DISABLED_FONT_COLOR_CODE .. queueName .. FONT_COLOR_CODE_CLOSE
			end
		end

		queueObj:SetText(queueName)
		queueObj:Show()
	end

	for i = #self.displayedQueues + 1, #queues do
		queues[i]:Hide()
	end

	frame:SetHeight(self:CalculateHeight())
end

local function IsUsableTooltipValue(value)
	return not (BFL.IsSecret and BFL:IsSecret(value)) and value ~= nil
end

local function GetQuickJoinEntryLFGListID(entry)
	if not entry or not entry.displayedQueues or not entry.displayedQueues[1] then
		return nil
	end

	local queueData = entry.displayedQueues[1].queueData
	if not queueData or queueData.queueType ~= "lfglist" then
		return nil
	end

	local groupInfo = entry.groupInfo
	if groupInfo and groupInfo._isMock then
		return nil
	end
	if groupInfo and (groupInfo._hasSecretValues or groupInfo.lfgListCensored) then
		return nil
	end
	if BFL.StreamerMode and BFL.StreamerMode.IsActive and BFL.StreamerMode:IsActive() then
		return nil
	end

	local lfgListID = queueData.lfgListID
	return IsUsableTooltipValue(lfgListID) and type(lfgListID) == "number" and lfgListID or nil
end

local function GetQuickJoinEntryQueueData(entry)
	return entry and entry.displayedQueues and entry.displayedQueues[1] and entry.displayedQueues[1].queueData
end

local function GetQuickJoinSearchResultInfo(lfgListID)
	if not IsUsableTooltipValue(lfgListID) or type(lfgListID) ~= "number"
		or not C_LFGList or not C_LFGList.GetSearchResultInfo
	then
		return nil
	end

	local ok, searchResultInfo = pcall(C_LFGList.GetSearchResultInfo, lfgListID)
	if not ok or not IsUsableTooltipValue(searchResultInfo) or type(searchResultInfo) ~= "table"
		or (issecrettable and issecrettable(searchResultInfo))
	then
		return nil
	end

	return searchResultInfo
end

local function GetQuickJoinPrimaryActivityID(entry, searchResultInfo)
	local queueData = GetQuickJoinEntryQueueData(entry)
	if queueData and type(queueData.activityID) == "number" then
		return queueData.activityID
	end

	if not searchResultInfo then
		return nil
	end

	local ok, activityID = pcall(function()
		return searchResultInfo.activityID
	end)
	if ok and type(activityID) == "number" then
		return activityID
	end

	local okActivityIDs, activityIDs = pcall(function()
		return searchResultInfo.activityIDs
	end)
	if not okActivityIDs or type(activityIDs) ~= "table" then
		return nil
	end

	local okFirst, firstActivityID = pcall(function()
		return activityIDs[1]
	end)
	if okFirst and type(firstActivityID) == "number" then
		return firstActivityID
	end

	local okIterated, iteratedActivityID = pcall(function()
		for key, value in pairs(activityIDs) do
			if type(value) == "number" then
				return value
			end
			if type(key) == "number" then
				return key
			end
		end
	end)
	if okIterated and type(iteratedActivityID) == "number" then
		return iteratedActivityID
	end

	return nil
end

local function GetQuickJoinActivityDisplayType(entry, searchResultInfo)
	local groupInfo = entry and entry.groupInfo
	if groupInfo and type(groupInfo.activityDisplayType) == "number" then
		return groupInfo.activityDisplayType
	end
	if groupInfo and groupInfo._isMock then
		return nil
	end

	local queueData = GetQuickJoinEntryQueueData(entry)
	if queueData and type(queueData.activityDisplayType) == "number" then
		return queueData.activityDisplayType
	end

	if not C_LFGList or not C_LFGList.GetActivityInfoTable then
		return nil
	end

	local activityID = GetQuickJoinPrimaryActivityID(entry, searchResultInfo)
	if not activityID then
		return nil
	end

	local ok, activityInfo = pcall(C_LFGList.GetActivityInfoTable, activityID)
	if ok and activityInfo and type(activityInfo.displayType) == "number" then
		return activityInfo.displayType
	end

	return nil
end

local function QuickJoinDisplayTypeEnumeratesMembers(displayType)
	local displayTypes = Enum and Enum.LFGListDisplayType
	local roleEnumerate = displayTypes and displayTypes.RoleEnumerate or 1
	local classEnumerate = displayTypes and displayTypes.ClassEnumerate or 2

	return displayType == roleEnumerate or displayType == classEnumerate
end

local function BuildQuickJoinMockMemberClassEntries(entry, memberCount)
	local groupInfo = entry and entry.groupInfo
	local mockMembers = groupInfo and groupInfo._mockLFGListMembers
	if not mockMembers or not memberCount or memberCount <= 0 then
		return nil
	end

	local displayType = GetQuickJoinActivityDisplayType(entry, nil)
	if not QuickJoinDisplayTypeEnumeratesMembers(displayType) then
		return nil
	end

	if #mockMembers ~= memberCount then
		return nil
	end

	local memberEntries = {}
	for i = 1, memberCount do
		local memberInfo = mockMembers[i]
		if
			not memberInfo
			or not IsUsableTooltipValue(memberInfo.assignedRole)
			or not IsUsableTooltipValue(memberInfo.classFilename)
			or not IsUsableTooltipValue(memberInfo.className)
		then
			return nil
		end

		if memberInfo.specName and not IsUsableTooltipValue(memberInfo.specName) then
			return nil
		end

		memberEntries[i] = {
			role = memberInfo.assignedRole,
			class = memberInfo.classFilename,
			classLocalized = memberInfo.className,
			specLocalized = memberInfo.specName,
			isLeader = memberInfo.isLeader == true,
			isLeaver = memberInfo.isLeaver == true,
		}
	end

	return memberEntries
end

local function GetQuickJoinRoleIconMarkup(role, size)
	size = tonumber(size) or 13

	local atlas = QUICK_JOIN_ROLE_ATLASES_BORDERLESS[role]
	if atlas and BFL.GetAtlasOrTextureMarkup then
		local markup = BFL.GetAtlasOrTextureMarkup(atlas, nil, size, size)
		if markup and markup ~= "" then
			return markup
		end
	end

	if BFL.Compat and BFL.Compat.GetRoleIconMarkup then
		local markup = BFL.Compat.GetRoleIconMarkup(role, size)
		if markup and markup ~= "" then
			return markup
		end
	end

	if role == "TANK" then
		return INLINE_TANK_ICON or "|TInterface\\LFGFrame\\UI-LFG-ICON-ROLES:13:13:0:0:64:16:0:16:0:16|t"
	elseif role == "HEALER" then
		return INLINE_HEALER_ICON or "|TInterface\\LFGFrame\\UI-LFG-ICON-ROLES:13:13:0:0:64:16:16:32:0:16|t"
	elseif role == "DAMAGER" then
		return INLINE_DAMAGER_ICON or "|TInterface\\LFGFrame\\UI-LFG-ICON-ROLES:13:13:0:0:64:16:32:48:0:16|t"
	end

	return ""
end

local function GetQuickJoinAtlasMarkup(atlas, width, height)
	if atlas and BFL.GetAtlasMarkup then
		local markup = BFL.GetAtlasMarkup(atlas, width, height, 0, 0)
		if markup and markup ~= "" then
			return markup
		end
	end

	if atlas and BFL.GetAtlasOrTextureMarkup then
		return BFL.GetAtlasOrTextureMarkup(atlas, nil, width, height)
	end

	return ""
end

local function FormatQuickJoinClassRole(className, specName)
	className = className or UNKNOWN or ""
	specName = specName or ""

	if LFG_LIST_TOOLTIP_CLASS_ROLE then
		return string.format(LFG_LIST_TOOLTIP_CLASS_ROLE, className, specName)
	end

	if specName ~= "" then
		return specName .. " " .. className
	end

	return className
end

local function GetQuickJoinSearchResultPlayerInfo(lfgListID, memberIndex)
	if not C_LFGList or not C_LFGList.GetSearchResultPlayerInfo then
		return nil
	end

	local ok, memberInfo = pcall(C_LFGList.GetSearchResultPlayerInfo, lfgListID, memberIndex)
	if not ok or not memberInfo then
		return nil
	end

	return memberInfo
end

local function BuildQuickJoinMemberClassEntries(entry, memberCount, hasSecrets, lfgListID, searchResultInfo)
	if hasSecrets or not memberCount or memberCount <= 0 then
		return nil
	end

	local mockEntries = BuildQuickJoinMockMemberClassEntries(entry, memberCount)
	if mockEntries then
		return mockEntries
	end

	if not lfgListID or not searchResultInfo then
		return nil
	end

	if C_LFGList and C_LFGList.HasSearchResultInfo then
		local ok, hasInfo = pcall(C_LFGList.HasSearchResultInfo, lfgListID)
		if ok and not hasInfo then
			return nil
		end
	end

	local displayType = GetQuickJoinActivityDisplayType(entry, searchResultInfo)
	if not QuickJoinDisplayTypeEnumeratesMembers(displayType) then
		return nil
	end

	local okMemberCount, searchResultMemberCount = pcall(function()
		return searchResultInfo.numMembers
	end)
	if okMemberCount and IsUsableTooltipValue(searchResultMemberCount)
		and type(searchResultMemberCount) == "number" and searchResultMemberCount > 0
	then
		memberCount = searchResultMemberCount
	end

	local memberEntries = {}
	for i = 1, memberCount do
		local memberInfo = GetQuickJoinSearchResultPlayerInfo(lfgListID, i)
		if not memberInfo or not memberInfo.assignedRole then
			return nil
		end

		if
			not IsUsableTooltipValue(memberInfo.classFilename)
			or not IsUsableTooltipValue(memberInfo.className)
			or not IsUsableTooltipValue(memberInfo.assignedRole)
		then
			return nil
		end

		if memberInfo.specName and not IsUsableTooltipValue(memberInfo.specName) then
			return nil
		end

		memberEntries[i] = {
			role = memberInfo.assignedRole,
			class = memberInfo.classFilename,
			classLocalized = memberInfo.className,
			specLocalized = memberInfo.specName,
			isLeader = memberInfo.isLeader == true,
			isLeaver = memberInfo.isLeaver == true,
		}
	end

	return memberEntries
end

local function AddQuickJoinMemberClassLines(tooltip, memberEntries)
	if not tooltip or not memberEntries or #memberEntries == 0 then
		return false
	end

	tooltip:AddLine(MEMBERS_COLON or (L.MEMBERS_LABEL or "Members:"))

	local leaderIcon = GetQuickJoinAtlasMarkup("groupfinder-icon-leader", 14, 9)
	local leaverIcon = GetQuickJoinAtlasMarkup("groupfinder-icon-leaver", 12, 12)

	for i = 1, #memberEntries do
		local memberInfo = memberEntries[i]
		local classColor = RAID_CLASS_COLORS and RAID_CLASS_COLORS[memberInfo.class] or NORMAL_FONT_COLOR
		local roleIcon = GetQuickJoinRoleIconMarkup(memberInfo.role, 13)
		local leaderString = (memberInfo.isLeader and leaderIcon ~= "") and (" " .. leaderIcon) or ""
		local leaverString = (memberInfo.isLeaver and leaverIcon ~= "") and (" " .. leaverIcon) or ""
		local line = roleIcon
			.. " "
			.. FormatQuickJoinClassRole(memberInfo.classLocalized, memberInfo.specLocalized)
			.. leaderString
			.. leaverString

		tooltip:AddLine(line, classColor.r, classColor.g, classColor.b)
	end

	return true
end

function QuickJoinEntry:ApplyToTooltip(tooltip)
	-- BFL-owned tooltip layout adapted from Retail's visible Group Finder data.
	-- We read the same C_LFGList member details, but avoid delegating tooltip
	-- construction to Blizzard frames/functions so our fallback and privacy guards stay in control.

	local groupTitle = nil
	local activityName = nil
	local leaderName = nil
	local leaderLevel = nil
	local comment = nil
	local needTank, needHealer, needDamage = false, false, false

	-- 12.0.0+: Track whether secret values are present (combat lockdown).
	-- Secret values can be stored/concatenated/displayed but NOT compared/iterated.
	local hasSecrets = self.groupInfo and self.groupInfo._hasSecretValues
	local leaderInfoGUID = self.groupInfo and self.groupInfo.leaderGUID
	if BFL.IsSecret and BFL:IsSecret(leaderInfoGUID) then
		leaderInfoGUID = nil
	end
	if not leaderInfoGUID and self.displayedMembers and self.displayedMembers[1] then
		leaderInfoGUID = self.displayedMembers[1].guid
	end
	local guidLeaderName, guidLeaderRealm
	guidLeaderName, guidLeaderRealm, leaderLevel = GetSafePlayerInfoByGUID(leaderInfoGUID)

	-- Get group title from first queue (this is searchResultInfo.name - "Wo ist Hayato")
	if self.displayedQueues and #self.displayedQueues > 0 and self.displayedQueues[1] then
		local firstQueue = self.displayedQueues[1]
		if firstQueue.queueData and firstQueue.queueData.name then
			groupTitle = firstQueue.queueData.name
		end

		-- Get role needs from first queue
		needTank = firstQueue.needTank or false
		needHealer = firstQueue.needHealer or false
		needDamage = firstQueue.needDamage or false

		-- Get comment if available
		if firstQueue.queueData and firstQueue.queueData.comment then
			comment = firstQueue.queueData.comment
		end
	end

	-- Get activity name from groupInfo (this is activityFullName - "Molten Core")
	if self.groupInfo and self.groupInfo.activityName then
		activityName = self.groupInfo.activityName
	end
	if self.groupInfo and self.groupInfo.lfgListCensored then
		groupTitle = GetCensoredLFGGroupName()
		comment = nil
	end

	-- Get leader name from the LFG search result when possible instead of
	-- treating the Battle.net account display name as the character leader name.

	-- User Request: Prioritize BNet Name if available
	local isBNetFriend = false
	if
		self.groupInfo
		and not self.groupInfo._isMock
		and leaderInfoGUID
		and C_BattleNet
		and C_BattleNet.GetAccountInfoByGUID
		and C_BattleNet.GetAccountInfoByGUID(leaderInfoGUID)
	then
		isBNetFriend = true
	end

	-- Use the current listing for optional details and for the non-Battle.net leader name.
	local detailsID = GetQuickJoinEntryLFGListID(self)
	local lookupID = detailsID
	if not lookupID and not isBNetFriend and not (self.groupInfo and self.groupInfo._isMock) then
		local queueData = GetQuickJoinEntryQueueData(self)
		if queueData and queueData.queueType == "lfglist" then
			lookupID = queueData.lfgListID
		end
	end
	local searchResultInfo = GetQuickJoinSearchResultInfo(lookupID)
	local listingCensored
	if searchResultInfo then
		hasSecrets = hasSecrets or BFL:IsSecret(searchResultInfo.searchResultID)
		listingCensored = searchResultInfo.censored
		if not hasSecrets and not BFL:IsSecret(listingCensored) and listingCensored then
			groupTitle = GetCensoredLFGGroupName()
			comment = nil
		end
		if not isBNetFriend then
			leaderName = searchResultInfo.leaderName
		end
	end

	-- Fallback to groupInfo.leaderName (may be BNet account name for non-lfglist queues, which is correct)
	-- 12.0.0+: When hasSecrets, leaderName may be a secret string (truthy).
	-- Skip the == "" comparison to avoid crash on secret values.
	if not leaderName or (not hasSecrets and leaderName == "") then
		if self.groupInfo and self.groupInfo.leaderName then
			leaderName = self.groupInfo.leaderName
		elseif self.displayedMembers and #self.displayedMembers > 0 and self.displayedMembers[1] then
			-- Check if this is a mock GUID first
			if self.groupInfo and self.groupInfo._mockLeaderName then
				leaderName = self.groupInfo._mockLeaderName
			elseif guidLeaderName then
				-- Format: "Name-Server" or just "Name" if same server
				if BFL.AreRegionalUniqueNamesEnabled() then
					leaderName = BFL.GetCopyCharacterName(guidLeaderName) or guidLeaderName
				elseif guidLeaderRealm and guidLeaderRealm ~= "" and guidLeaderRealm ~= GetNormalizedRealmName() then
					leaderName = guidLeaderName .. "-" .. guidLeaderRealm
				else
					leaderName = guidLeaderName
				end
			end
		end
	end

	-- SAFE fallbacks - empty strings are OK
	if not groupTitle then
		groupTitle = ""
	end
	if not leaderName then
		leaderName = ""
	end

	-- Line 1: Group Title (white, word-wrap enabled)
	-- Fix: GameTooltip:SetText arguments are (text, r, g, b, alpha, wrap)
	-- We must explicitly provide alpha (1) before the wrap boolean (true)
	-- Only show if not empty
	-- 12.0.0+: groupTitle may be secret - skip ~= "" comparison, pass directly to SetText
	if hasSecrets or (groupTitle and groupTitle ~= "") then
		tooltip:SetText(groupTitle or " ", 1, 1, 1, 1, true)
	else
		tooltip:SetText(" ", 1, 1, 1, 1, true) -- Fallback: single space to avoid empty tooltip
	end

	-- Line 2: Activity Name (GOLD - HIGHLIGHT_FONT_COLOR: 1.0, 0.82, 0) - Only if different from group title and not empty
	-- 12.0.0+: groupTitle may be secret - skip ~= groupTitle dedup comparison when secret
	if activityName and activityName ~= "" and (hasSecrets or activityName ~= groupTitle) then
		tooltip:AddLine(activityName, 1.0, 0.82, 0)
	end

	-- Line 3: Playstyle (GREEN - 0.1, 1.0, 0.1) - Displayed directly under activity name
	-- Playstyle values: 1 = Standard, 2 = Hardcore (from C_LFGList constants)
	-- 12.0.0+: playstyle may be secret - skip == comparison when secret
	local playstyle = self.groupInfo and self.groupInfo.playstyle
	if playstyle and not hasSecrets then
		local playstyleName = nil
		if playstyle == 1 then
			playstyleName = "Standard" -- LFG_LIST_PLAYSTYLE_STANDARD
		elseif playstyle == 2 then
			playstyleName = "Hardcore" -- LFG_LIST_PLAYSTYLE_HARDCORE
		end
		if playstyleName then
			tooltip:AddLine(playstyleName, 0.1, 1.0, 0.1) -- Green color
		end
	end

	if detailsID and searchResultInfo and not hasSecrets and not BFL:IsSecret(listingCensored)
		and not listingCensored
	then
		local isDelisted = searchResultInfo.isDelisted
		if not BFL:IsSecret(isDelisted) and not isDelisted then
			local newPlayerFriendly = searchResultInfo.newPlayerFriendly
			if IsUsableTooltipValue(newPlayerFriendly) and newPlayerFriendly == true then
				tooltip:AddLine(L.QUICK_JOIN_NEW_PLAYER_FRIENDLY, 0.1, 1.0, 0.1, true)
			end
			local voiceMode = searchResultInfo.voiceMode
			local discordMode = Enum and Enum.LFGEntryVoiceMode and Enum.LFGEntryVoiceMode.Discord
			if discordMode and IsUsableTooltipValue(voiceMode) and voiceMode == discordMode then
				tooltip:AddLine(L.QUICK_JOIN_DISCORD_VOICE, 1.0, 0.82, 0, true)
			end
		end
	end

	-- Comment (GRAY - 0.6, 0.6, 0.6) - Blizzard uses LFG_LIST_COMMENT_FONT_COLOR
	-- Format: "|cff44ccff[Comment]|r Comment text" (blue bracket, then gray text)
	if comment and (hasSecrets or comment ~= "") then
		tooltip:AddLine(string.format("[%s] %s", "Comment", comment), 0.6, 0.6, 0.6, true)
	elseif self.groupInfo and self.groupInfo.lfgListCensored and CENSORED_LFG_COMMENT then
		tooltip:AddLine(CENSORED_LFG_COMMENT, 0.6, 0.6, 0.6, true)
	end

	-- Blank line after title/activity/comment section, before leader
	tooltip:AddLine(" ")

	-- Line 3: Leader with faction indicator
	-- Format: "Leader: " (gold) + "Name-Server (Horde)" (white)
	-- Get leader faction from groupInfo
	local leaderFaction = self.groupInfo and self.groupInfo.leaderFactionGroup
	local playerFaction = UnitFactionGroup("player")

	-- Add faction indicator if different from player's faction
	-- 12.0.0+: leaderFaction may be secret - skip == comparison when secret
	local leaderNameWithFaction = leaderName
	if leaderFaction and not hasSecrets then
		local factionName = nil
		if leaderFaction == 0 then
			factionName = FACTION_HORDE
		elseif leaderFaction == 1 then
			factionName = FACTION_ALLIANCE
		end

		-- Show faction if different from player's faction
		if
			factionName
			and (
				(playerFaction == "Horde" and leaderFaction == 1)
				or (playerFaction == "Alliance" and leaderFaction == 0)
			)
		then
			leaderNameWithFaction = leaderName .. " (" .. factionName .. ")"
		end
	end
	local leaderLevelText = not hasSecrets and FormatQuickJoinLevel(leaderLevel) or nil
	if leaderLevelText then
		leaderNameWithFaction = string.format("%s — %s", leaderNameWithFaction, leaderLevelText)
	end

	-- Use color code format like MemberCount: gold "Leader:" + white name
	-- Only show if leader name is not empty
	-- 12.0.0+: leaderName may be secret - use truthiness check instead of ~= ""
	if (hasSecrets and leaderName) or (not hasSecrets and leaderName ~= "") then
		local leaderText =
			string.format("|cffffd100%s|r |cffffffff%s|r", L.LEADER_LABEL or "Leader:", leaderNameWithFaction)
		tooltip:AddLine(leaderText)
	end

	-- Line 4: Empty line (spacing) - BLIZZARD ADDS THIS BEFORE MEMBER COUNT
	tooltip:AddLine(" ")

	-- Line 5: Member count with role breakdown
	-- Format: "Members: 5 (1/1/3)" with gold "Members:" and white count
	-- IMPORTANT: Get CURRENT member count from groupInfo, not cached displayedMembers!
	local memberCount = (self.groupInfo and self.groupInfo.numMembers) or #self.displayedMembers

	-- Get role counts from groupInfo (stored from C_LFGList.GetSearchResultMemberCounts)
	local tankCount = (self.groupInfo and self.groupInfo.numTanks) or 0
	local healerCount = (self.groupInfo and self.groupInfo.numHealers) or 0
	local dpsCount = (self.groupInfo and self.groupInfo.numDPS) or 0

	local memberEntries = BuildQuickJoinMemberClassEntries(self, memberCount, hasSecrets, detailsID, searchResultInfo)
	if not AddQuickJoinMemberClassLines(tooltip, memberEntries) then
		local memberText = string.format(
			"|cffffd100%s|r |cffffffff%d (%d/%d/%d)|r",
			L.MEMBERS_LABEL or "Members:",
			memberCount,
			tankCount,
			healerCount,
			dpsCount
		)
		tooltip:AddLine(memberText)
	end

	-- Line 6: Empty line (spacing) - BLIZZARD ADDS THIS BEFORE AVAILABLE ROLES
	tooltip:AddLine(" ")

	-- Line 7: Available Roles label (GOLD - HIGHLIGHT_FONT_COLOR: 1.0, 0.82, 0)
	local roleIcons = ""
	if needTank then
		roleIcons = roleIcons
			.. (INLINE_TANK_ICON or "|TInterface\\LFGFrame\\UI-LFG-ICON-ROLES:16:16:0:0:64:16:0:16:0:16|t")
	end
	if needHealer then
		roleIcons = roleIcons
			.. (INLINE_HEALER_ICON or "|TInterface\\LFGFrame\\UI-LFG-ICON-ROLES:16:16:0:0:64:16:16:32:0:16|t")
	end
	if needDamage then
		roleIcons = roleIcons
			.. (INLINE_DAMAGER_ICON or "|TInterface\\LFGFrame\\UI-LFG-ICON-ROLES:16:16:0:0:64:16:32:48:0:16|t")
	end

	if roleIcons ~= "" then
		-- GOLD color (1.0, 0.82, 0) for "Available Roles:" text, avoid AddLine argument issues
		local rolesText = "|cffffd100" .. L.AVAILABLE_ROLES .. "|r " .. roleIcons
		tooltip:AddLine(rolesText)
	else
		tooltip:AddLine(L.NO_AVAILABLE_ROLES)
	end

	-- Auto-Accept indicator (Blizzard's hasRelationshipWithLeader logic)
	-- Only show if player has relationship with leader AND group is auto-accept
	-- Auto-accept means you can join instantly without waiting for leader approval
	local isAutoAccept = false
	if self.displayedQueues and self.displayedQueues[1] then
		isAutoAccept = self.displayedQueues[1].isAutoAccept and self.hasRelationshipWithLeader
	end

	if isAutoAccept then
		tooltip:AddLine(" ")
		tooltip:AddLine(L.AUTO_ACCEPT_TOOLTIP, LIGHTBLUE_FONT_COLOR.r, LIGHTBLUE_FONT_COLOR.g, LIGHTBLUE_FONT_COLOR.b)
	end
end
