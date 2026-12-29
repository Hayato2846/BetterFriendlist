local _, namespace = ...
local BFL = namespace.BFL
local FriendsList = BFL:GetModule("FriendsList")
local bindings = BFL.DeferredViewsSources.FriendsListPresentation()
BFL.DeferredViewsSources.FriendsListPresentation = nil

local BASE_FONT_SIZE = bindings.baseFontSize
local BUTTON_TYPE_DIVIDER = bindings.buttonTypeDivider
local BUTTON_TYPE_FRIEND = bindings.buttonTypeFriend
local BUTTON_TYPE_GROUP_HEADER = bindings.buttonTypeGroupHeader
local BUTTON_TYPE_INVITE = bindings.buttonTypeInvite
local BUTTON_TYPE_INVITE_HEADER = bindings.buttonTypeInviteHeader
local BUTTON_TYPE_VIEW_NOTICE = bindings.buttonTypeViewNotice
local BUTTON_TYPE_SELF = bindings.buttonTypeSelf
local Button_OnDragStart = bindings.Button_OnDragStart
local Button_OnDragStop = bindings.Button_OnDragStop
local CLASSIC_BUTTON_HEIGHT = bindings.classicButtonHeight
local CLASSIC_COMPACT_BUTTON_HEIGHT = bindings.classicCompactButtonHeight
local CollectAdditionalGameAccounts = bindings.CollectAdditionalGameAccounts
local CompareElementData = bindings.CompareElementData
local FormatColorCode = bindings.FormatColorCode
local FriendButton_OnSizeChanged = bindings.FriendButton_OnSizeChanged
local GetClassFileForFriend = bindings.GetClassFileForFriend
local GetColoredLevelText = bindings.GetColoredLevelText
local GetDB = bindings.GetDB
local GetFilterSortRegistry = bindings.GetFilterSortRegistry
local GetFriendUID = bindings.GetFriendUID
local GetItemHeight = bindings.GetItemHeight
local HasTokenCaseInsensitive = bindings.HasTokenCaseInsensitive
local L = bindings.L
local ReplaceTokenCaseInsensitive = bindings.ReplaceTokenCaseInsensitive
local ShouldShowMultiAccountRow = bindings.ShouldShowMultiAccountRow

-- Build DataProvider for ScrollBox system (replaces BuildDisplayList logic)
-- Returns a DataProvider object with elementData for each button
-- Build Display List (Optimization: Returns simplified table instead of DataProvider)
-- This allows for diffing before committing to ScrollBox
local function AcquireDisplayBuildList(self)
	if not BFL.HasModernScrollBox then
		return {}
	end
	local displayList = self.inactiveDisplayBuildList
	if not displayList or displayList == self.activeProviderDisplayList then
		displayList = self.cachedDisplayList
		if displayList == self.activeProviderDisplayList then
			displayList = nil
		end
	end
	displayList = displayList or {}
	local pool = displayList._bflEntryPool
	if type(pool) ~= "table" then
		pool = {}
		displayList._bflEntryPool = pool
	end
	for index = #displayList, 1, -1 do
		local entry = displayList[index]
		displayList[index] = nil
		if type(entry) == "table" then
			for key in pairs(entry) do
				entry[key] = nil
			end
			pool[#pool + 1] = entry
		end
	end
	return displayList
end

local function AppendDisplayBuildEntry(displayList)
	local pool = displayList._bflEntryPool
	local entry
	if pool and #pool > 0 then
		entry = pool[#pool]
		pool[#pool] = nil
	else
		entry = {}
	end
	displayList[#displayList + 1] = entry
	return entry
end

local function BuildDisplayList(self)
	-- PERFY OPTIMIZATION (Phase 2B): Input Version Tracking
	-- Skip expensive rebuild if inputs unchanged (600+ friends = 600+ operations!)
	local numInvitesForSignature
	if BFL.MockFriendInvites and BFL.MockFriendInvites.enabled then
		numInvitesForSignature = #BFL.MockFriendInvites.invites
	else
		numInvitesForSignature = (BNGetNumFriendInvites and BNGetNumFriendInvites()) or 0
	end

	local invitesCollapsed = GetCVarBool("friendInvitesCollapsed") and 1 or 0
	local buttonWidthForSignature = math.floor((self:GetButtonWidth() or 0) + 0.5)
	local FriendTags = BFL:GetModule("FriendTags")
	local friendTagsDefinitionVersion = FriendTags and FriendTags.GetDefinitionVersion and FriendTags:GetDefinitionVersion()
		or BFL.FriendTagsVersion
		or 0
	local friendTagsEnabled = FriendTags
		and FriendTags.IsEnabled
		and FriendTags:IsEnabled()
	local enableDynamicTagGroups = friendTagsEnabled
		and FriendTags.GetSetting
		and FriendTags:GetSetting("enableDynamicTagGroups", false) == true
	local tagAssignmentsAffectDisplay = (self.searchText or "") ~= "" or enableDynamicTagGroups == true
	local QuickFilters = BFL:GetModule("QuickFilters")
	local activeTags = QuickFilters and QuickFilters.GetActiveTagFilterDefinitions and QuickFilters:GetActiveTagFilterDefinitions()
	local hasTags = activeTags and #activeTags > 0
	if hasTags then tagAssignmentsAffectDisplay = true end
	local Registry = GetFilterSortRegistry()
	local smartPlans = Registry and Registry.GetSmartGroupPlans and Registry:GetSmartGroupPlans()
	if smartPlans and not tagAssignmentsAffectDisplay then
		for _, plan in ipairs(smartPlans) do
			if plan.usesTags then tagAssignmentsAffectDisplay = true; break end
		end
	end
	if not tagAssignmentsAffectDisplay and Registry and Registry.ResolveQuickFilter then
		local resolvedFilter = Registry:ResolveQuickFilter(self.filterMode or "all", true)
		tagAssignmentsAffectDisplay = resolvedFilter and resolvedFilter.isCustom == true
	end
	if
		not tagAssignmentsAffectDisplay
		and not (self.settingsCache and self.settingsCache.infoDisabled)
		and FriendTags
		and FriendTags.CanDisplayTags
		and FriendTags:CanDisplayTags("row")
	then
		tagAssignmentsAffectDisplay = true
	end
	local friendTagsAssignmentVersion = tagAssignmentsAffectDisplay
		and FriendTags
		and FriendTags.GetAssignmentVersion
		and FriendTags:GetAssignmentVersion()
		or 0
	local friendsVersion = BFL.FriendsListVersion or 0
	local settingsVersion = BFL.SettingsVersion or 0
	local streamerModeActive = BetterFriendlistDB and BetterFriendlistDB.streamerModeActive == true or false
	local registryVersion = BFL.FilterSortRegistryVersion or 0
	local filterMode = self.filterMode or "all"
	local searchText = self.searchText or ""
	local db = GetDB()
	local showSelf = db and db:Get("showSelfInFriendsList", false) and searchText == "" or false
	local knownCharactersVersion = searchText ~= "" and (BFL.KnownCharactersSearchVersion or 0) or 0
	local nicknameVersion = (searchText ~= "" or smartPlans) and (BFL.NicknameCacheVersion or 0) or 0
	local inputs = self.lastBuildInputs
	if
		self.lastBuildSignature ~= nil
		and inputs
		and inputs.friendsVersion == friendsVersion
		and inputs.settingsVersion == settingsVersion
		and inputs.streamerModeActive == streamerModeActive
		and inputs.friendTagsDefinitionVersion == friendTagsDefinitionVersion
		and inputs.friendTagsAssignmentVersion == friendTagsAssignmentVersion
		and inputs.registryVersion == registryVersion
		and inputs.filterMode == filterMode
		and inputs.searchText == searchText
		and inputs.showSelf == showSelf
		and inputs.knownCharactersVersion == knownCharactersVersion
		and inputs.nicknameVersion == nicknameVersion
		and inputs.buttonWidth == buttonWidthForSignature
		and inputs.numInvites == numInvitesForSignature
		and inputs.invitesCollapsed == invitesCollapsed
		and self.cachedDisplayList
	then
		-- BFL:DebugPrint("|cff00ff00BuildDisplayList:|r Cache HIT (inputs unchanged)")
		self.groupedFriends = self.cachedGroupedFriends or self.groupedFriends or {}
		return self.cachedDisplayList, true -- cacheHit flag
	end

	-- BFL:DebugPrint("|cffff8800BuildDisplayList:|r Cache MISS (rebuilding)")
	local displayList = AcquireDisplayBuildList(self)

	-- Optimization: SyncGroups removed (Called by UpdateFriendsList before Render)
	-- self:SyncGroups()

	-- Get DB
	local DB = db
	if not DB then
		return displayList -- Return empty list if DB missing
	end

	local context, orderedGroups = self:GetRosterDisplayGroupContext(DB)
	local displayGroups = context.groups

	-- Legacy keeps friend requests inline. Retail Modern owns a separate request provider.
	local numInvites = numInvitesForSignature
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	local showInvitesInline = not FriendsUI or FriendsUI:ShouldShowInvitesInline()

	if showInvitesInline and numInvites and numInvites > 0 then
		local inviteHeader = AppendDisplayBuildEntry(displayList)
		inviteHeader.buttonType = BUTTON_TYPE_INVITE_HEADER
		inviteHeader.count = numInvites

		if not GetCVarBool("friendInvitesCollapsed") then
			for i = 1, numInvites do
				local invite = AppendDisplayBuildEntry(displayList)
				invite.buttonType = BUTTON_TYPE_INVITE
				invite.inviteIndex = i
			end

			-- Separate expanded requests from the roster or local character.
			if showSelf or #self.friendsList > 0 then
				AppendDisplayBuildEntry(displayList).buttonType = BUTTON_TYPE_DIVIDER
			end
		end
	end

	if showSelf then AppendDisplayBuildEntry(displayList).buttonType = BUTTON_TYPE_SELF end

	-- Resolve placement once per friend, before filters and collapse state are applied.
	local groupedFriends, totalGroupCounts, onlineGroupCounts = { nogroup = {} }, {}, {}
	for groupId in pairs(displayGroups) do groupedFriends[groupId] = {} end

	local friendGroupIds, assignedGroups = {}, {}
	local anyMatch = false
	for _, friend in ipairs(self.friendsList) do
		self:CollectDisplayGroups(friend, context, friendGroupIds, assignedGroups)
		local passesFilters = self:PassesFilters(friend)
		if passesFilters then anyMatch = true end
		for _, groupId in ipairs(friendGroupIds) do
			totalGroupCounts[groupId] = (totalGroupCounts[groupId] or 0) + 1
			if friend.connected then onlineGroupCounts[groupId] = (onlineGroupCounts[groupId] or 0) + 1 end
			if passesFilters then table.insert(groupedFriends[groupId], friend) end
		end
	end

	local suggestedNames = false
	if not anyMatch and searchText ~= "" then
		local suggestions = self:FindSimilarNames(self.friendsList)
		suggestedNames = #suggestions > 0
		for _, friend in ipairs(suggestions) do
			self:CollectDisplayGroups(friend, context, friendGroupIds, assignedGroups)
			for _, groupId in ipairs(friendGroupIds) do table.insert(groupedFriends[groupId], friend) end
		end
	end
	local restricted = filterMode ~= "all" or hasTags
	local hasActiveFilter = restricted or searchText ~= ""
	local reveal = self.revealOfflineMatches
	if reveal and (reveal.mode ~= filterMode or reveal.query ~= searchText or reveal.version ~= settingsVersion
		or reveal.registry ~= registryVersion) then
		self.revealOfflineMatches, reveal = nil, nil
	end
	local noticeIndex = #displayList + 1
	local hidden, visible, hasResults
	local hideGroupsWithoutOnline = self.settingsCache.hideEmptyGroups and not reveal
		and not (Registry and Registry:KeepsOfflineGroupMatches(filterMode))

	local tableView = BFL:GetModule("TableView")
	-- Groups share the same roster records during a single display build.
	local friendSortKeys = tableView and tableView:IsActive() and {}
	for _, groupData in ipairs(orderedGroups) do
		local groupFriends = groupedFriends[groupData.id]
		if groupFriends then
			if friendSortKeys then tableView:Sort("friends", groupFriends, groupData.id, nil, friendSortKeys) end
			local shouldSkip = false
			if #groupFriends == 0 then
				shouldSkip = hasActiveFilter or hideGroupsWithoutOnline or groupData.virtualTagGroup or groupData.virtualSmartGroup or groupData.ruleset
			elseif hideGroupsWithoutOnline and not (groupData.smartPlan and groupData.smartPlan.keepsOffline) then
				shouldSkip = true
				for _, friend in ipairs(groupFriends) do
					if friend.connected then
						shouldSkip = false
						break
					end
				end
			end

			if #groupFriends > 0 then
				if not shouldSkip then hasResults = true end
				-- Count only eligible matches absent from *every* visible group.
				if hasActiveFilter and hideGroupsWithoutOnline then
					if shouldSkip then hidden = hidden or {} else visible = visible or {} end
					local set = shouldSkip and hidden or visible
					for _, friend in ipairs(groupFriends) do set[friend] = true end
				end
			end
			if not shouldSkip then
				-- Add group header
				local groupHeader = AppendDisplayBuildEntry(displayList)
				groupHeader.buttonType = BUTTON_TYPE_GROUP_HEADER
				groupHeader.groupId = groupData.id
				groupHeader.name = groupData.name
				groupHeader.count = #groupFriends
				groupHeader.totalCount = totalGroupCounts[groupData.id] or 0
				groupHeader.onlineCount = onlineGroupCounts[groupData.id] or 0
				groupHeader.onlineOnly = groupData.onlineOnly
				groupHeader.collapsed = groupData.collapsed
				groupHeader.ruleset = groupData.ruleset
				groupHeader.smartFilterId = groupData.smartFilterId
				groupHeader.smartIcon = groupData.virtualSmartGroup and groupData.icon or nil
				groupHeader.virtualTagGroup = groupData.virtualTagGroup
				groupHeader.tagId = groupData.tagId
				groupHeader.tagProfile = groupData.tagProfile

				-- Add friends if not collapsed
				if not groupData.collapsed then
					for _, friend in ipairs(groupFriends) do
						local friendEntry = AppendDisplayBuildEntry(displayList)
						friendEntry.buttonType = BUTTON_TYPE_FRIEND
						friendEntry.friend = friend
						friendEntry.groupId = groupData.id
						friendEntry._hasMultiAccountRow = ShouldShowMultiAccountRow(self, friend)
					end
				end
			end
		end
	end

	local hiddenCount = 0
	if hidden then
		for friend in pairs(hidden) do
			if not visible or not visible[friend] then hiddenCount = hiddenCount + 1 end
		end
	end
	if not self.settingsSample and ((suggestedNames and hasResults) or hiddenCount > 0 or (restricted and not hasResults)) then
		local notice = AppendDisplayBuildEntry(displayList)
		notice.buttonType, notice.hiddenCount = BUTTON_TYPE_VIEW_NOTICE, hiddenCount
		notice.similar, notice.reset = suggestedNames, restricted == true
		notice.height = (hiddenCount > 0 and suggestedNames and 64 or 34)
			+ ((notice.reset or hiddenCount > 0) and 26 or 0)
		table.remove(displayList)
		table.insert(displayList, noticeIndex, notice)
	end

	-- PERFY OPTIMIZATION (Phase 2B): Cache built display list
	inputs = inputs or {}
	inputs.friendsVersion = friendsVersion
	inputs.settingsVersion = settingsVersion
	inputs.streamerModeActive = streamerModeActive
	inputs.friendTagsDefinitionVersion = friendTagsDefinitionVersion
	inputs.friendTagsAssignmentVersion = friendTagsAssignmentVersion
	inputs.registryVersion = registryVersion
	inputs.filterMode = filterMode
	inputs.searchText = searchText
	inputs.suggestedNames = suggestedNames
	inputs.showSelf = showSelf
	inputs.knownCharactersVersion = knownCharactersVersion
	inputs.nicknameVersion = nicknameVersion
	inputs.buttonWidth = buttonWidthForSignature
	inputs.numInvites = numInvitesForSignature
	inputs.invitesCollapsed = invitesCollapsed
	self.lastBuildInputs = inputs
	self.lastBuildSignature = true
	self.cachedDisplayList = displayList
	self.groupedFriends = groupedFriends
	self.cachedGroupedFriends = groupedFriends

	return displayList
end

local function PublicValue(value, kind)
	if not BFL:IsSecret(value) and type(value) == kind then return value end
end

function FriendsList:CreateSelfRowDisplayData()
	-- Use only the localized label for account identity, even outside Streamer Mode.
	local friend = {
		bflSelf = true, type = "bnet", connected = true,
		accountName = L.FRIENDS_SELF_LABEL,
	}
	if self.settingsSample then
		friend.characterName, friend.realmName = "Liora", "Silvermoon"
		friend.level, friend.classFile, friend.classID = 42, "MAGE", 8
		friend.className = LOCALIZED_CLASS_NAMES_FEMALE and LOCALIZED_CLASS_NAMES_FEMALE.MAGE
		friend.areaName = L.SETTINGS_LEGACY_SAMPLE_ZONE
		friend.factionName = "Horde"
		if BFL.IsForever then friend.bflSelfRuleset = L.RULESET_TYPE_RP end
	else
		local registry = GetFilterSortRegistry()
		local token = registry and registry:GetPlayerForeverRuleset()
		friend.characterName, friend.realmName, friend.bflSelfRuleset = BFL.Compat.GetLocalCharacterDisplay(token)
		friend.level = UnitLevel and PublicValue(UnitLevel("player"), "number")
		friend.factionName = UnitFactionGroup and PublicValue(UnitFactionGroup("player"), "string")
		friend.areaName = GetRealZoneText and PublicValue(GetRealZoneText(), "string")
		friend.isAFK = UnitIsAFK and PublicValue(UnitIsAFK("player"), "boolean")
		friend.isDND = UnitIsDND and PublicValue(UnitIsDND("player"), "boolean")
		if UnitClass then
			local name, file, id = UnitClass("player")
			friend.className = PublicValue(name, "string")
			friend.classFile = PublicValue(file, "string")
			friend.classID = PublicValue(id, "number")
		end
	end
	friend.gameName = WORLD_OF_WARCRAFT
	friend.gameAccountInfo = {
		clientProgram = BNET_CLIENT_WOW or "WoW",
		wowProjectID = WOW_PROJECT_ID,
		realmName = friend.realmName,
		areaName = friend.areaName,
		ruleSetDisplayName = friend.bflSelfRuleset,
		isOnline = true,
	}
	local tableView = BFL:GetModule("TableView")
	local tableMode = tableView and tableView:IsActive() and tableView:HasSelfIdentityColumn()
	return { buttonType = BUTTON_TYPE_FRIEND, friend = friend, forceCard = not tableMode }
end

-- The provider keeps only a marker for the local player, never a selectable friend.
function FriendsList:GetTableSelfRecord(buttonType)
	if buttonType ~= BUTTON_TYPE_SELF then return end
	local display = self:CreateSelfRowDisplayData()
	if not display.forceCard then return display.friend end
end

local function GetFriendTemplate(self, modern, tableMode)
	if tableMode then
		return self.sampleTableHost and "BFLModernSocialCardSurfaceTemplate" or "BFLTableFriendRowTemplate"
	end
	local useCard = modern or (not self.settingsSample and BFL.IsRetail and BFL.HasModernScrollBox)
	return useCard and "BFLModernFriendCardTemplate" or "BetterFriendsListButtonTemplate"
end

local function DisableFriendRowInput(frame)
	frame:EnableMouse(false)
	for _, script in ipairs({ "OnClick", "OnDoubleClick", "OnEnter", "OnLeave" }) do
		frame:SetScript(script, nil)
	end
	if frame.travelPassButton then
		frame.travelPassButton:EnableMouse(false)
		frame.travelPassButton:Hide()
	end
end

function FriendsList:UpdateSelfRow(row, data)
	local ui = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	local modern = ui and ui:IsModernActive()
	local display = self:CreateSelfRowDisplayData()
	local tableView = BFL:GetModule("TableView")
	local template = GetFriendTemplate(self, modern, not display.forceCard)
	local button = row.selfRow
	if not button or row.selfRowTemplate ~= template then
		if button then button:Hide(); self.ReleaseRowData(button) end
		row.selfRowFrames = row.selfRowFrames or {}
		button = row.selfRowFrames[template]
		if not button then
			button = CreateFrame("Button", nil, row, template)
			button.bflSelfRow = true
			button.bflSharedFriendRow = template == "BFLModernFriendCardTemplate"
				and not self.settingsSample and BFL.IsRetail and BFL.HasModernScrollBox
			button:SetAllPoints(row)
			DisableFriendRowInput(button)
			if display.forceCard then button:SetScript("OnSizeChanged", FriendButton_OnSizeChanged) end
			row.selfRowFrames[template] = button
		end
		row.selfRow, row.selfRowTemplate = button, template
	end
	row.elementData = data
	local height
	if self.sampleTableHost and not display.forceCard then
		height = tableView:GetRowHeight("friends", display.friend, self.sampleWidth, self.sampleTableHost.geometry, nil, nil, nil, self)
		tableView:RenderSettingsSampleRow(self, button, display)
	else
		local settings = self.settingsCache
		height = GetItemHeight(display, settings.compactMode or false, settings.fontSizeFriendName or 12,
			settings.fontSizeFriendInfo or 10, self, settings.infoDisabled, modern)
		self:UpdateFriendButton(button, display)
		if display.forceCard then
			button.Name:SetJustifyH("LEFT")
			button.Info:SetJustifyH("LEFT")
		end
	end
	button:Show()
	return height
end

function FriendsList:RefreshVisibleSelfRow(remeasureColumns)
	if self.windowPresentationReleased or not (BetterFriendsFrame and BetterFriendsFrame:IsShown()) then return end
	local db = GetDB()
	if not (db and db:Get("showSelfInFriendsList", false)) or (self.searchText or "") ~= "" then return end
	if self.classicSelfRow and self.classicSelfRow:IsVisible() then
		if self:UpdateSelfRow(self.classicSelfRow, self.classicSelfRow.elementData) ~= self.classicSelfRow:GetHeight() then
			self:RenderClassicButtons()
		end
	elseif self.scrollBox and self.scrollBox:IsVisible() then
		-- A zone or level change can affect widths even when the row is scrolled out.
		local tableView = remeasureColumns and BFL:GetModule("TableView")
		if tableView and tableView:IsActive() and tableView:HasSelfIdentityColumn() then
			tableView:QueueContentWidthUpdate(self.scrollBox)
		end
		local extentChanged
		self.scrollBox:ForEachFrame(function(frame, data)
			if data.buttonType == BUTTON_TYPE_SELF then
				extentChanged = math.abs(self:UpdateSelfRow(frame, data) - frame:GetHeight()) > 0.01
			end
		end)
		if extentChanged then
			self.forceLayoutRebuild = true
			self:RenderDisplay()
		end
	end
end

-- Create element factory for ScrollBox button creation
-- Returns a factory function that creates buttons based on elementData.buttonType
function FriendsList:ShowOfflineMatchesOnce()
	local inputs = self.lastBuildInputs
	if not inputs then return end
	self.revealOfflineMatches = { query = inputs.searchText, mode = inputs.filterMode,
		version = inputs.settingsVersion, registry = inputs.registryVersion }
	self.lastBuildSignature = nil
	self:RenderDisplay(true)
end

local function InitViewNotice(row, data)
	if not row.message then
		local message = row:CreateFontString(nil, "ARTWORK", "BetterFriendlistFontNormalSmall")
		message:SetPoint("TOPLEFT", 5, -3)
		message:SetPoint("TOPRIGHT", -5, -3)
		message:SetWordWrap(true)
		message:SetJustifyH("CENTER")
		row.message = message
		row.reset = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
		row.reset:SetHeight(22)
		row.reset:SetText(L.QUICK_FILTER_RESET_ALL)
		row.reset:SetScript("OnClick", function() BFL:GetModule("QuickFilters"):ResetFilters() end)
		row.reveal = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
		row.reveal:SetHeight(22)
		row.reveal:SetText(L.QUICK_FILTER_REVEAL)
		row.reveal:SetScript("OnClick", function() FriendsList:ShowOfflineMatchesOnce() end)
	end
	local hidden = data.hiddenCount > 0
	local text = data.similar and L.SEARCH_SIMILAR_ONLY or ""
	if hidden then
		text = text .. (data.similar and "\n" or "") .. string.format(L.QUICK_FILTER_HIDDEN, data.hiddenCount)
	elseif not data.similar then
		text = L.QUICK_FILTER_NO_RESULTS
	end
	row.message:SetText(text)
	row.reset:SetShown(data.reset)
	row.reveal:SetShown(hidden)
	row.reset:ClearAllPoints()
	row.reveal:ClearAllPoints()
	if data.reset and hidden then
		row.reveal:SetSize(112, 22)
		row.reveal:SetPoint("BOTTOMLEFT", 2, 3)
		row.reset:SetPoint("BOTTOMLEFT", row.reveal, "BOTTOMRIGHT", 3, 0)
		row.reset:SetPoint("BOTTOMRIGHT", -2, 3)
	else
		local action = hidden and row.reveal or row.reset
		action:SetWidth(255)
		action:SetPoint("BOTTOM", 0, 3)
	end
end

function FriendsList.CreateElementFactory(friendsList) -- Capture friendsList reference in closure
	local self = friendsList

	-- Pre-define initializers to avoid closure allocation per row (Phase 9.3 Optimization)
	local function InitInviteHeader(button, data)
		self:UpdateInviteHeaderButton(button, data)
	end

	local function InitInviteButton(button, data)
		self:UpdateInviteButton(button, data)
	end

	local function InitSelfRow(row, data)
		self:UpdateSelfRow(row, data)
	end

	local function InitGroupHeader(button, data)
		self:UpdateGroupHeaderButton(button, data)
	end

	-- REFACTORED (Phase 21): Removed InitSearchBox - using Persistent Frame
	-- local function InitSearchBox(frame, data) ... end

	local function InitFriendButton(button, data)
		local tableView = BFL:GetModule("TableView")
		if self.sampleTableHost then
			tableView:RenderSettingsSampleRow(self, button, data)
			return
		end
		if tableView and tableView:IsActive() and not self.settingsSample then
			button:RegisterForDrag("LeftButton")
			button:SetScript("OnDragStart", Button_OnDragStart)
			button:SetScript("OnDragStop", Button_OnDragStop)
			tableView:UpdateFriendRow(self, button, data)
			return
		end
		-- One-time setup for recycled buttons (Phase 5 Optimization)
		if not button.initialized then
			-- Modern SocialUI cards own Blizzard's native
			-- friends-card-selected highlight. Keep the old QuestLog texture
			-- strictly for templates that do not provide one.
			if not button.selectionHighlight and not button.highlight then
				local selectionHighlight = button:CreateTexture(nil, "BACKGROUND")
				selectionHighlight:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
				selectionHighlight:SetBlendMode("ADD")
				selectionHighlight:SetAllPoints()
				selectionHighlight:SetVertexColor(0.510, 0.773, 1.0, 0.5)
				selectionHighlight:Hide()
				button.selectionHighlight = selectionHighlight
			end

			if not self.settingsSample then
				button.bflSharedFriendRow = BFL.IsRetail and BFL.HasModernScrollBox
				button:RegisterForDrag("LeftButton")
				button:SetScript("OnDragStart", Button_OnDragStart)
				button:SetScript("OnDragStop", Button_OnDragStop)
				button:HookScript("OnHide", FriendsList.CancelFriendDrag)
			end

			-- PERFY OPTIMIZATION (Phase 2A): Use pre-defined handler
			-- FIX: Responsive Layout (Phase 28)
			-- Ensure text width updates when button width changes (e.g. resizing frame)
			if not button.resizeHooked then
				button:SetScript("OnSizeChanged", FriendButton_OnSizeChanged)
				button.resizeHooked = true
			end

			button.initialized = true
		end

		self:UpdateFriendButton(button, data)
	end

	return function(factory, elementData)
		local buttonType = elementData.buttonType
		local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
		local modern = FriendsUI and FriendsUI:IsModernActive()

		if buttonType == BUTTON_TYPE_SELF then
			factory("BFLSelfRowTemplate", InitSelfRow)
		elseif buttonType == BUTTON_TYPE_DIVIDER then
			factory("BetterFriendsDividerTemplate")
		elseif buttonType == BUTTON_TYPE_INVITE_HEADER then
			factory("BFL_FriendInviteHeaderTemplate", InitInviteHeader)
		elseif buttonType == BUTTON_TYPE_INVITE then
			factory("BFL_FriendInviteButtonTemplate", InitInviteButton)
		elseif buttonType == BUTTON_TYPE_GROUP_HEADER then
			factory(modern and "BFLModernGroupHeaderTemplate" or "BetterFriendsGroupHeaderTemplate", InitGroupHeader)

		elseif buttonType == BUTTON_TYPE_VIEW_NOTICE then
			factory("BFLRosterNoticeTemplate", InitViewNotice)
		else -- BUTTON_TYPE_FRIEND
			local tableView = BFL:GetModule("TableView")
			local tableMode = self.sampleTableHost or (not self.settingsSample and tableView and tableView:IsActive())
			factory(GetFriendTemplate(self, modern, tableMode), InitFriendButton)
		end
	end
end

-- Create extent calculator for dynamic button heights
-- Returns a function that calculates height based on elementData.buttonType
function FriendsList.CreateExtentCalculator(self)
	-- PERFY OPTIMIZATION: Direct cache access (no DB dependency in closure)
	return function(dataIndex, elementData)
		local isCompactMode = self.settingsCache.compactMode or false
		local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
		local modern = FriendsUI and FriendsUI:IsModernActive()
		-- Fix #35/#40: Get font sizes from settings cache for dynamic row height
		local nameSize = self.settingsCache.fontSizeFriendName or 12
		local infoSize = self.settingsCache.fontSizeFriendInfo or 10

		if elementData.buttonType == BUTTON_TYPE_GROUP_HEADER then
			return modern and 24 or 22
		elseif elementData.buttonType == BUTTON_TYPE_INVITE_HEADER then
			return 22
		elseif elementData.buttonType == BUTTON_TYPE_INVITE then
			return 34
		elseif elementData.buttonType == BUTTON_TYPE_DIVIDER then
			return 8
		elseif elementData.buttonType == BUTTON_TYPE_VIEW_NOTICE then
			return elementData.height
		elseif elementData.buttonType == BUTTON_TYPE_FRIEND or elementData.buttonType == BUTTON_TYPE_SELF then
			if elementData.buttonType == BUTTON_TYPE_SELF and self.sampleTableHost then
				local display = self:CreateSelfRowDisplayData()
				if not display.forceCard then
					return BFL:GetModule("TableView"):GetRowHeight("friends", display.friend, self.sampleWidth,
						self.sampleTableHost.geometry, nil, nil, nil, self)
				end
			end
			local height = GetItemHeight(
				elementData,
				isCompactMode,
				nameSize,
				infoSize,
				self,
				self.settingsCache and self.settingsCache.infoDisabled,
				modern
			)
			elementData._bflCalculatedHeight = height
			return height
		else
			return 34
		end
	end
end

-- ========================================
-- Settings examples share the list's factory, extent calculation and renderer.
-- Their receiver owns its measurements, selection and text caches.
function FriendsList:BuildSettingsSampleContext(parent)
	local tags = BFL:GetModule("TagChips")
	local context = setmetatable({
		settingsSample = true,
		settingsSampleParent = parent,
		sampleFrames = {},
		settingsCache = {},
		settingsCacheVersion = false,
		fontCache = {},
		fontCacheVersion = 0,
		nameMeasure = false,
		displayNameCache = {},
		tagChips = tags and setmetatable({}, { __index = tags }),
		GetButtonWidth = function(self) return self.sampleWidth end,
	}, { __index = self })
	context.factory = FriendsList.CreateElementFactory(context)
	context.extent = FriendsList.CreateExtentCalculator(context)
	return context
end

function FriendsList:GetSettingsSampleRowHeight(index, data, width)
	self.sampleWidth = width
	self:UpdateFontCache()
	self:UpdateSettingsCache()
	data.buttonType = data.selfExample and BUTTON_TYPE_SELF or (data.friend and BUTTON_TYPE_FRIEND or BUTTON_TYPE_GROUP_HEADER)
	local tableView = BFL:GetModule("TableView")
	self.sampleTableHost = tableView and tableView:IsActive() and tableView:CreateSettingsSampleHost(self, width) or nil
	if self.sampleTableHost and data.friend then
		return tableView:GetRowHeight("friends", data.friend, width, self.sampleTableHost.geometry, nil, data.groupId, nil, self)
	end
	return self.extent(index, data)
end

function FriendsList:RenderSettingsSample(parent, widgets, index, data, width)
	local height = self:GetSettingsSampleRowHeight(index, data, width)
	self.factory(function(template, initialize)
		local frames = self.sampleFrames[index]
		if not frames then
			frames = {}
			self.sampleFrames[index] = frames
		end
		local previous = widgets[index]
		if previous and previous.sampleTemplate ~= template then
			previous:Hide()
			previous:ClearAllPoints()
			previous.elementData = nil
			previous.friendData = nil
		end
		local frame = frames[template]
		if not frame then
			frame = CreateFrame(data.selfExample and "Frame" or "Button", nil, parent, template)
			frame.sampleTemplate = template
			frames[template] = frame
			-- XML templates carry production handlers even on a fresh frame.
			for _, target in pairs({ row = frame, invite = frame.travelPassButton, collapse = frame.CollapseButton }) do
				for _, script in ipairs({ "OnClick", "OnDoubleClick", "OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp" }) do
					if not (data.selfExample and target == frame and (script == "OnClick" or script == "OnDoubleClick")) then
						target:SetScript(script, nil)
					end
				end
				target:EnableMouse(false)
			end
		end
		widgets[index] = frame
		frame:SetWidth(width)
		frame:SetHeight(height)
		initialize(frame, data)
	end, data)
	return widgets[index]
end

-- Render buttons in Classic FauxScrollFrame mode
function FriendsList:RenderClassicButtons()
	if not self.classicScrollFrame or not self.classicButtonPool then
		return
	end

	local displayList = self.classicDisplayList or {}
	local numItems = #displayList
	local offset = FauxScrollFrame_GetOffset(self.classicScrollFrame.FauxScrollFrame) or 0
	local numButtons = #self.classicButtonPool

	-- PERFY OPTIMIZATION: Direct cache access
	-- Get compact mode setting
	local isCompactMode = self.settingsCache.compactMode or false
	local nameSize = self.fontCache and self.fontCache.nameSize or BASE_FONT_SIZE
	local infoSize = self.fontCache and self.fontCache.infoSize or BASE_FONT_SIZE

	-- FauxScrollFrame converts pixels to row indices. Count the rows that
	-- actually fit at the bottom, including wrapped names and tag chips.
	local scrollHeight = isCompactMode and CLASSIC_COMPACT_BUTTON_HEIGHT or CLASSIC_BUTTON_HEIGHT
	local remaining = self.classicScrollFrame:GetHeight() or 400
	local numVisibleButtons = 0
	for i = numItems, math.max(1, numItems - numButtons + 1), -1 do
		remaining = remaining - GetItemHeight(displayList[i], isCompactMode, nameSize, infoSize, self,
			self.settingsCache.infoDisabled, false)
		if remaining < 0 then break end
		numVisibleButtons = numVisibleButtons + 1
	end
	numVisibleButtons = math.max(1, numVisibleButtons)
	FauxScrollFrame_Update(self.classicScrollFrame.FauxScrollFrame, numItems, numVisibleButtons, scrollHeight)
	offset = math.min(offset, math.max(0, numItems - numVisibleButtons))
	local yOffset = 0
	local buttonIndex = 1
	local headerIndex = 1
	local inviteHeaderIndex = 1
	local inviteButtonIndex = 1
	local dividerIndex = 1

	-- Hide all buttons and headers first
	if self.classicViewNotice then self.classicViewNotice:Hide() end
	if self.classicSelfRow then self.classicSelfRow:Hide() end
	for _, button in ipairs(self.classicButtonPool) do
		button:Hide()
	end
	for _, header in ipairs(self.classicHeaderPool) do
		header:Hide()
	end
	if self.classicInviteHeaderPool then
		for _, b in ipairs(self.classicInviteHeaderPool) do
			b:Hide()
		end
	end
	if self.classicInviteButtonPool then
		for _, b in ipairs(self.classicInviteButtonPool) do
			b:Hide()
		end
	end
	if self.classicDividerPool then
		for _, b in ipairs(self.classicDividerPool) do
			b:Hide()
		end
	end

	-- Render visible items
	for i = 1, numButtons do
		local dataIndex = offset + i
		if dataIndex <= numItems then
			local elementData = displayList[dataIndex]

			-- Use appropriate button type
			local button
			if elementData.buttonType == BUTTON_TYPE_VIEW_NOTICE then
				self.classicViewNotice = self.classicViewNotice or CreateFrame("Frame", nil, self.classicScrollFrame.ContentFrame)
				button = self.classicViewNotice
				InitViewNotice(button, elementData)
			elseif elementData.buttonType == BUTTON_TYPE_SELF then
				if not self.classicSelfRow then
					self.classicSelfRow = CreateFrame("Frame", nil, self.classicScrollFrame.ContentFrame, "BFLSelfRowTemplate")
				end
				button = self.classicSelfRow
			elseif elementData.buttonType == BUTTON_TYPE_GROUP_HEADER then
				-- Use header from header pool
				button = self.classicHeaderPool[headerIndex]
				headerIndex = headerIndex + 1
			elseif elementData.buttonType == BUTTON_TYPE_INVITE_HEADER then
				-- Use invite header from pool
				if self.classicInviteHeaderPool then
					button = self.classicInviteHeaderPool[inviteHeaderIndex]
					inviteHeaderIndex = inviteHeaderIndex + 1
				end
			elseif elementData.buttonType == BUTTON_TYPE_INVITE then
				-- Use invite button from pool
				if self.classicInviteButtonPool then
					button = self.classicInviteButtonPool[inviteButtonIndex]
					inviteButtonIndex = inviteButtonIndex + 1
				end
			elseif elementData.buttonType == BUTTON_TYPE_DIVIDER then
				-- Use divider from pool
				if self.classicDividerPool then
					button = self.classicDividerPool[dividerIndex]
					dividerIndex = dividerIndex + 1
				end
			else
				-- Use friend button from button pool
				button = self.classicButtonPool[buttonIndex]
				buttonIndex = buttonIndex + 1
			end

			if button and elementData then
				-- Position button (set BOTH TOPLEFT and RIGHT for full width)
				-- Right point set to -2 (small padding) because ScrollFrame is already -22 from edge
				button:ClearAllPoints()
				button:SetPoint("TOPLEFT", self.classicScrollFrame.ContentFrame, "TOPLEFT", 2, -yOffset) -- 2px left padding
				button:SetPoint("RIGHT", self.classicScrollFrame.ContentFrame, "RIGHT", -2, 0)

				-- Get height for this item type (using font sizes for dynamic friend row height)
				local itemHeight = GetItemHeight(
					elementData,
					isCompactMode,
					nameSize,
					infoSize,
					self,
					self.settingsCache and self.settingsCache.infoDisabled,
					false
				)
				button:SetHeight(itemHeight)

				-- Update button based on type
				if elementData.buttonType == BUTTON_TYPE_SELF then
					self:UpdateSelfRow(button, elementData)
				elseif elementData.buttonType == BUTTON_TYPE_FRIEND then
					self:UpdateFriendButton(button, elementData)
				elseif elementData.buttonType == BUTTON_TYPE_GROUP_HEADER then
					self:UpdateGroupHeaderButton(button, elementData)
				elseif elementData.buttonType == BUTTON_TYPE_INVITE_HEADER then
					self:UpdateInviteHeaderButton(button, elementData)
				elseif elementData.buttonType == BUTTON_TYPE_INVITE then
					self:UpdateInviteButton(button, elementData)
				end

				button:Show()
				yOffset = yOffset + itemHeight
			end
			-- Continue iterating to process other items in the logic (offset calculation)
		end
	end
end

-- Get last online time text (from Blizzard's FriendsFrame)
local function GetLastOnlineTime(timeDifference)
	if not timeDifference then
		timeDifference = 0
	end

	timeDifference = time() - timeDifference

	if timeDifference < 60 then
		return LASTONLINE_SECS
	elseif timeDifference >= 60 and timeDifference < 3600 then
		return string.format(LASTONLINE_MINUTES, math.floor(timeDifference / 60))
	elseif timeDifference >= 3600 and timeDifference < 86400 then
		return string.format(LASTONLINE_HOURS, math.floor(timeDifference / 3600))
	elseif timeDifference >= 86400 and timeDifference < 2592000 then
		return string.format(LASTONLINE_DAYS, math.floor(timeDifference / 86400))
	elseif timeDifference >= 2592000 and timeDifference < 31536000 then
		return string.format(LASTONLINE_MONTHS, math.floor(timeDifference / 2592000))
	else
		return string.format(LASTONLINE_YEARS, math.floor(timeDifference / 31536000))
	end
end

local function GetLastOnlineText(accountInfo)
	if not accountInfo or not accountInfo.lastOnlineTime or accountInfo.lastOnlineTime == 0 then
		return FRIENDS_LIST_OFFLINE
	else
		return string.format(BNET_LAST_ONLINE_TIME, GetLastOnlineTime(accountInfo.lastOnlineTime))
	end
end

local function FormatLevelLine(level, levelText)
	local formatString = (L and L.LEVEL_FORMAT) or "Level %d"
	local ok, formatted = pcall(string.format, formatString, level)
	if not ok then
		formatted = tostring(level)
	end
	if levelText and levelText ~= "" and levelText ~= tostring(level) then
		-- LEVEL_FORMAT is localized and normally uses %d. Replacing the
		-- already-formatted number preserves its grammar while allowing the
		-- difficulty color to affect only the level, not the zone/status text.
		formatted = formatted:gsub(tostring(level), levelText, 1)
	end
	return formatted
end

-- Build a short summary of online game accounts for the info line (BNet only)
local function BuildMultiAccountInfoLine(self, friend)
	if not self or not friend or friend.type ~= "bnet" then
		return nil
	end

	if not self.settingsCache or not self.settingsCache.showMultiAccountInfo then
		return nil
	end

	if not friend.connected then
		return nil
	end

	local accounts = friend.gameAccounts
	local totalAccounts = friend.numGameAccounts or (accounts and #accounts) or 0
	if not accounts or #accounts == 0 or totalAccounts <= 1 then
		return nil
	end

	local additionalAccounts = CollectAdditionalGameAccounts(friend)
	local additionalCount = totalAccounts - 1 -- exclude focus account from total
	if additionalCount <= 0 or not additionalAccounts or #additionalAccounts == 0 then
		return nil
	end

	local names = {}
	local maxNames = 2
	for _, ga in ipairs(additionalAccounts) do
		local isWoW = ga.clientProgram == (BNET_CLIENT_WOW or "WoW")
		local display = isWoW and self.BuildAccountDisplay and self:BuildAccountDisplay(ga)
		local nameText = display and (display.coloredName or display.text)
		if not isWoW then nameText = BFL.GetGameName(ga.clientProgram) or L.UNKNOWN_GAME end
		if display and display.ruleset and display.ruleset ~= "" then nameText = display.text end
		if not nameText or nameText == "" then
			nameText = ga.characterName or ga.gameAccountName or ga.name
		end
		if nameText and nameText ~= "" then
			names[#names + 1] = nameText
		end
		if #names >= maxNames then
			break
		end
	end

	local infoText = "+" .. tostring(additionalCount)
	if #names > 0 then
		infoText = infoText .. " (" .. table.concat(names, ", ") .. ")"
	end

	local extraCount = additionalCount - #names
	if extraCount > 0 then
		local remainderFmt = (L and L.INFO_MULTI_ACCOUNT_REMAINDER) or " (+%d)"
		infoText = infoText .. string.format(remainderFmt, extraCount)
	end

	return infoText
end

function FriendsList:FormatInfoLine(friend)
	local infoPreset = self.settingsCache.infoFormatPreset or "default"

	local function AppendMultiAccountInfo(baseText)
		-- Skip info-line summary when the dedicated multi-account row is shown
		if ShouldShowMultiAccountRow(self, friend) then
			return baseText
		end
		local extra = BuildMultiAccountInfoLine(self, friend)
		if extra and extra ~= "" then
			if baseText and baseText ~= "" then
				return baseText .. " | " .. extra
			end
			return extra
		end
		return baseText
	end

	-- Disabled: No info line at all
	if infoPreset == "disabled" then
		return nil
	end

	local hideMaxLevel = self.settingsCache.hideMaxLevel
	local maxLevel = BFL.GetMaxLevel and BFL.GetMaxLevel() or 60

	-- Determine raw data values
	local isBNet = (friend.type == "bnet")
	local level = friend.level
	local hasValidLevel = type(level) == "number" and level > 0
	local zone = isBNet and friend.areaName or friend.area or ""
	local className = friend.className or ""
	local gameName = friend.gameName or ""
	local realmName, locationKind = self:GetDisplayLocation(friend)
	local ruleset = locationKind == "ruleset" and realmName or ""
	local note = not self:IsStreamerModeActive() and (friend.note or friend.notes) or ""
	local awayStatus
	if friend.isAFK or friend.afk then
		awayStatus = CHAT_FLAG_AFK or "AFK"
	elseif friend.isDND or friend.dnd then
		awayStatus = CHAT_FLAG_DND or "DND"
	end
	local statusText = awayStatus or (friend.connected and (L.ONLINE_STATUS or "Online") or (L.OFFLINE_STATUS or "Offline"))

	-- Last online text
	local lastOnlineText
	if not friend.connected and friend.lastOnlineTime then
		lastOnlineText = GetLastOnlineText(friend)
	end

	-- Level text (respects hideMaxLevel and colorLevelByDifficulty)
	local levelText = ""
	if hasValidLevel then
		if hideMaxLevel and level == maxLevel then
			levelText = ""
		else
			local colorByDifficulty = self.settingsCache.colorLevelByDifficulty
			if colorByDifficulty == nil then
				colorByDifficulty = true
			end
			if colorByDifficulty and friend.connected then
				levelText = GetColoredLevelText(level) or tostring(level)
			else
				levelText = tostring(level)
			end
		end
	end

	-- Include a known Forever target's ruleset regardless of the viewer's client.
	if infoPreset == "default" then
		if friend.connected then
			local text
			local activity = isBNet and BFL.GetTaleboundActivity and BFL.GetTaleboundActivity(friend.gameAccountInfo)
			if activity then
				text = activity
			elseif hasValidLevel and zone and zone ~= "" then
				if hideMaxLevel and level == maxLevel then
					text = zone
				else
					text = FormatLevelLine(level, levelText) .. ", " .. zone
				end
			elseif hasValidLevel then
				text = hideMaxLevel and level == maxLevel and (L.FRIEND_MAX_LEVEL or "")
					or FormatLevelLine(level, levelText)
			elseif zone and zone ~= "" then
				text = zone
			elseif isBNet and gameName ~= "" then
				text = gameName
			else
				text = L.ONLINE_STATUS or "Online"
			end
			if friend.bflSelf and friend.realmName and friend.realmName ~= ruleset then
				text = text .. ", " .. friend.realmName
			end
			if ruleset ~= "" then
				text = text ~= "" and (text .. ", " .. ruleset) or ruleset
			end
			return isBNet and AppendMultiAccountInfo(text) or text
		else
			return (isBNet and lastOnlineText) or L.OFFLINE_STATUS or "Offline"
		end
	end

	-- Custom or preset format: Replace tokens
	lastOnlineText = lastOnlineText or ""
	local formatString = self.settingsCache.infoFormatString or "%level%, %zone%"
	local conditionalStatus = HasTokenCaseInsensitive(formatString, "statusonline")
	local colors = infoPreset == "custom" and self.settingsCache.friendFormatColors
	local privacy = BFL.StreamerMode
	local private = isBNet and (self:IsStreamerModeActive()
		or (privacy and privacy.ShouldMaskFriend and privacy:ShouldMaskFriend(friend.friendLevel)))
	local nameValue, battletag
	if HasTokenCaseInsensitive(formatString, "name") then
		nameValue = private and self:GetDisplayName(friend, false, "%name%")
			or (isBNet and BFL:GetSafeAccountName(friend.accountName, friend.battleTag)) or friend.name or "Unknown"
	end
	if HasTokenCaseInsensitive(formatString, "battletag") then
		local tag = self:GetReadableInviteField(friend, "battleTag")
		if privacy and privacy.IsBattleTagMasked and privacy:IsBattleTagMasked() then
			tag = privacy:MaskAccountName(tag)
		end
		battletag = tag and (tag:match("([^#]+)") or tag) or ""
	end

	-- An explicit conditional status also allows custom fields to render offline.
	if not friend.connected then
		if conditionalStatus or (HasTokenCaseInsensitive(formatString, "lastonline") and lastOnlineText ~= "") then
			local result = ReplaceTokenCaseInsensitive(formatString, "statusonline", "")
			result = ReplaceTokenCaseInsensitive(result, "lastonline", lastOnlineText, colors)
			-- Clear other tokens that don't apply to offline friends
			result = ReplaceTokenCaseInsensitive(result, "level", "")
			result = ReplaceTokenCaseInsensitive(result, "zone", "")
			result = ReplaceTokenCaseInsensitive(result, "class", "")
			result = ReplaceTokenCaseInsensitive(result, "game", "")
			result = ReplaceTokenCaseInsensitive(result, "activity", "")
			result = ReplaceTokenCaseInsensitive(result, "realm", "")
			result = ReplaceTokenCaseInsensitive(result, "ruleset", "")
			result = ReplaceTokenCaseInsensitive(result, "note", note, colors)
			result = ReplaceTokenCaseInsensitive(result, "status", statusText, colors)
			-- Phase 22b: Unified tokens - name tokens in info format
			if nameValue then result = ReplaceTokenCaseInsensitive(result, "name", nameValue, colors) end
			if battletag then result = ReplaceTokenCaseInsensitive(result, "battletag", battletag, colors) end
			local DB = GetDB()
			local uid = friend.uid or GetFriendUID(friend)
			result = ReplaceTokenCaseInsensitive(result, "nickname", (self.settingsSample and friend.sampleNickname) or (not friend.bflSelf and not self.settingsSample and DB and DB:GetNickname(uid)) or "", colors)
			result = ReplaceTokenCaseInsensitive(result, "character", friend.characterName or "", colors)
			-- Multi-Game-Account tokens (empty for offline)
			result = ReplaceTokenCaseInsensitive(result, "accounts", "")
			result = ReplaceTokenCaseInsensitive(result, "games", "")
			-- Cleanup empty delimiters
			result = result:gsub("%(%)", "")
			result = result:gsub("%[%]", "")
			result = result:gsub(",%s*,", ",")
			result = result:gsub("^%s*,%s*", "")
			result = result:gsub("%s*,%s*$", "")
			result = result:match("^%s*(.-)%s*$")
			if result == "" and not conditionalStatus then
				return lastOnlineText ~= "" and lastOnlineText or (L.OFFLINE_STATUS or "Offline")
			end
			return result
		else
			return lastOnlineText ~= "" and lastOnlineText or (L.OFFLINE_STATUS or "Offline")
		end
	end

	-- Replace tokens for online friends
	local result = formatString
	result = ReplaceTokenCaseInsensitive(result, "statusonline", awayStatus or "", colors)
	result = ReplaceTokenCaseInsensitive(result, "level", levelText, colors)
	result = ReplaceTokenCaseInsensitive(result, "zone", zone, colors)
	result = ReplaceTokenCaseInsensitive(result, "class", className, colors)
	result = ReplaceTokenCaseInsensitive(result, "game", self:GetFormatGameName(friend), colors)
	local explicitRuleset = locationKind == "ruleset" and HasTokenCaseInsensitive(formatString, "ruleset")
	result = ReplaceTokenCaseInsensitive(result, "realm", explicitRuleset and "" or realmName, colors)
	result = ReplaceTokenCaseInsensitive(result, "ruleset", ruleset, colors)
	result = ReplaceTokenCaseInsensitive(result, "note", note, colors)
	result = ReplaceTokenCaseInsensitive(result, "status", statusText, colors)
	result = ReplaceTokenCaseInsensitive(result, "lastonline", "")
	-- Phase 22b: Unified tokens - name tokens in info format
	if nameValue then result = ReplaceTokenCaseInsensitive(result, "name", nameValue, colors) end
	if battletag then result = ReplaceTokenCaseInsensitive(result, "battletag", battletag, colors) end
	local DB = GetDB()
	local uid = friend.uid or GetFriendUID(friend)
	result = ReplaceTokenCaseInsensitive(result, "nickname", (self.settingsSample and friend.sampleNickname) or (not friend.bflSelf and not self.settingsSample and DB and DB:GetNickname(uid)) or "", colors)
	result = ReplaceTokenCaseInsensitive(result, "character", friend.characterName or friend.name or "", colors)

	-- Multi-Game-Account tokens
	local accountCount = friend.numGameAccounts or (isBNet and 1 or 1)
	result = ReplaceTokenCaseInsensitive(result, "accounts", tostring(accountCount), colors)

	if HasTokenCaseInsensitive(formatString, "games") then
		local seen, titles = {}, {}
		for _, ga in ipairs(friend.gameAccounts or {}) do
			local title = BFL.CanShowGameAccount(ga) and BFL.GetGameName(ga.clientProgram)
			if title and not seen[title] then
				seen[title] = true
				titles[#titles + 1] = title
			end
		end
		local gamesText = #titles > 0 and table.concat(titles, ", ") or self:GetFormatGameName(friend)
		result = ReplaceTokenCaseInsensitive(result, "games", gamesText, colors)
	end
	if HasTokenCaseInsensitive(formatString, "activity") then
		result = ReplaceTokenCaseInsensitive(result, "activity", self:GetFormatGameActivity(friend), colors)
	end

	-- Append multi-account summary only when no dedicated row is shown
	if not ShouldShowMultiAccountRow(self, friend) then
		local multiAccountInfo = BuildMultiAccountInfoLine(self, friend)
		if multiAccountInfo and multiAccountInfo ~= "" then
			if result ~= "" then
				result = result .. " | " .. multiAccountInfo
			else
				result = multiAccountInfo
			end
		end
	end

	-- Cleanup empty delimiters and extra commas/spaces
	result = result:gsub("%(%)", "")
	result = result:gsub("%[%]", "")
	result = result:gsub(",%s*,", ",")
	result = result:gsub("^%s*,%s*", "")
	result = result:gsub("%s*,%s*$", "")
	result = result:match("^%s*(.-)%s*$")

	if result == "" and not conditionalStatus then
		return L.ONLINE_STATUS or "Online"
	end

	return result
end

function FriendsList:FormatGroupHeaderCount(elementData)
	local format = self.settingsCache.headerCountFormat or "visible"
	local visible, online, total = elementData.count, elementData.onlineCount or 0, elementData.totalCount or 0
	local singleTotal = elementData.onlineOnly and online == total

	if format == "online" then
		return singleTotal and online or string.format("%d/%d", online, total)
	elseif format == "both" and not singleTotal then
		return string.format("%d / %d / %d", visible, online, total)
	elseif total > visible then
		return string.format("%d/%d", visible, total)
	end
	return visible
end

-- Helper: Get formatted text for friend button (Cached)
-- This moves expensive string concatenation out of the render loop
function FriendsList:GetFormattedButtonText(friend)
	local DB = GetDB()
	local factionIcon, factionName = self:GetFriendFactionIcon(friend)
	if not self.settingsCache.showFactionIcons then factionIcon = "" end
	local locationText, locationKind, _, _, _, ruleset = self:GetDisplayLocation(friend)
	local grayRuleset = false
	if self.settingsCache.grayOtherRuleset and friend.type == "bnet" then
		local registry = GetFilterSortRegistry()
		grayRuleset = registry and registry:IsOtherForeverRuleset(friend, friend.gameAccountInfo,
			self.settingsSample and "PVP" or nil, ruleset or false) or false
	end

	-- [STREAMER MODE LOGIC INTEGRATED]
	-- We removed the early return here to allow formatted names (e.g. Nicknames)
	-- AND show friend info (Character Name, Zone, etc.) which is desired by the user.
	-- GetDisplayName (called below) handles the primary name masking.

	-- PERFY OPTIMIZATION: Direct cache access
	local isCompactMode = self.settingsCache.compactMode or false
	local currentSettingsVersion = BFL.SettingsVersion or 1

	local cache = self.formattedButtonText
	if not cache then
		cache = setmetatable({}, { __mode = "k" })
		self.formattedButtonText = cache
	end
	local entry = cache[friend]
	if entry
		and entry.version == currentSettingsVersion
		and entry.compact == isCompactMode
		and entry.factionIcon == factionIcon
		and entry.location == locationText
		and entry.locationKind == locationKind
		and entry.grayRuleset == grayRuleset
	then
		return entry.line1, entry.line2, entry.base, entry.suffix
	end

	-- Cache Miss - Calculate text (Slow Path - Happens once per friend/setting change)
	local line1Text = ""
	local line1BaseText = ""
	local line1SuffixText = ""
	local line2Text = ""

	-- GetDisplayName validates its persistent cache, including faction changes.
	local displayName = self:GetDisplayName(friend)

	-- External Formatter Support (FriendListColors)
	-- If FriendListColors is loaded, use it to format the name text (Line 1)
	local usedExternalFormatter = false
	-- Safety check: Ensure Format function exists
	-- Only supporting the official public API (FriendListColorsAPI)
	local formatFunc = nil
	if _G.FriendListColorsAPI and type(_G.FriendListColorsAPI.Format) == "function" then
		formatFunc = _G.FriendListColorsAPI.Format
	end

	if formatFunc and not friend.bflSelf then
		local flcData = {}
		flcData.isBNet = (friend.type == "bnet")

		-- Match Native FLC Logic: Only treat as "Online" for coloring if playing WoW
		-- FLC's internal package logic only merges game data (including isOnline) if client is WoW
		if friend.type == "bnet" then
			local isWoW = (friend.gameAccountInfo and friend.gameAccountInfo.clientProgram == "WoW")
			flcData.isOnline = isWoW and friend.connected
			flcData.connected = isWoW and friend.connected
		else
			flcData.isOnline = friend.connected
			flcData.connected = friend.connected
		end

		flcData.notes = not self:IsStreamerModeActive() and (friend.note or friend.notes) or ""

		if friend.type == "bnet" then
			local privacy = BFL.StreamerMode
			local private = self:IsStreamerModeActive() or (privacy and privacy.ShouldMaskFriend and privacy:ShouldMaskFriend(friend.friendLevel))
			if private then
				local safeName = displayName or self:GetDisplayName(friend)
				flcData.accountName = safeName
				flcData.name = friend.characterName or safeName
			else
				local safeAccountName = BFL:GetSafeAccountName(friend.accountName, friend.battleTag)
				flcData.accountName = safeAccountName
				flcData.name = friend.characterName or safeAccountName
			end
			flcData.battleTag = not private and self:GetReadableInviteField(friend, "battleTag") or nil
			flcData.characterName = friend.characterName
			flcData.level = friend.level
			flcData.className = friend.className
			flcData.areaName = friend.areaName
			flcData.factionName = factionName
			flcData.timerunningSeasonID = friend.timerunningSeasonID
			flcData.gameAccountInfo = friend.gameAccountInfo
		else
			flcData.name = friend.name
			flcData.level = friend.level
			flcData.className = friend.className
			flcData.area = friend.area
		end

		-- Use pcall for safety against external errors
		local success, flcText = pcall(formatFunc, flcData)
		if success and flcText and flcText ~= "" then
			line1Text = flcText
			usedExternalFormatter = true
		end
	end

	if friend.type == "bnet" then
		-- Battle.net Friend (PERFY OPTIMIZATION: Direct cache access)
		local playerFactionGroup = UnitFactionGroup("player")
		local grayOtherFaction = self.settingsCache.grayOtherFaction or false

		if friend.connected then
			local isOppositeFaction = factionName and factionName ~= playerFactionGroup
			local shouldGray = grayRuleset or (grayOtherFaction and isOppositeFaction)
			if shouldGray then
				line1Text = BFL.FormatDimmedFriendText(usedExternalFormatter and line1Text or displayName)
			elseif not usedExternalFormatter then
				line1Text = displayName
			end
		else
			-- Offline
			if not usedExternalFormatter then
				line1Text = "|cff7f7f7f" .. displayName .. "|r"
			end
		end

		-- Compact Mode Append (BNet)
		local infoDisabled = self.settingsCache.infoDisabled or false
		if isCompactMode or infoDisabled then
			if not usedExternalFormatter then
				line1BaseText = line1Text
				-- Phase 22: Use FormatInfoLine for compact suffix
				local infoLine = not infoDisabled and self:FormatInfoLine(friend)
				if infoLine and infoLine ~= "" then
					local infoColor = self.settingsCache.fontColorFriendInfo or { r = 0.5, g = 0.5, b = 0.5, a = 1 }
					local infoHex = FormatColorCode(infoColor.r, infoColor.g, infoColor.b, infoColor.a)
					if friend.connected then
						line1SuffixText = infoHex .. " - " .. infoLine .. "|r"
					else
						line1SuffixText = " " .. infoHex .. "- " .. infoLine .. "|r"
					end
					line1Text = line1Text .. line1SuffixText
				end
			end
		else
			-- Normal Mode Line 2 (Phase 22: Use FormatInfoLine)
			line2Text = self:FormatInfoLine(friend) or ""
		end
	else
		-- WoW Friend
		local playerFactionGroup = UnitFactionGroup("player")
		local grayOtherFaction = self.settingsCache.grayOtherFaction
		local showRealmName = self.settingsCache.showRealmName

		if friend.connected then
			local isOppositeFaction = factionName and factionName ~= playerFactionGroup
			local shouldGray = grayOtherFaction and isOppositeFaction
			if shouldGray and usedExternalFormatter then
				line1Text = BFL.FormatDimmedFriendText(line1Text)
			elseif not usedExternalFormatter then
				local characterName = displayName

				local useClassColor = self.settingsCache.colorClassNames
				if useClassColor == nil then
					useClassColor = true
				end

				if useClassColor and not shouldGray then
					local classFile = GetClassFileForFriend(friend)
					local classColor = BFL.ClassUtils:GetClassColorByFile(classFile)
					if classColor then
						line1Text = "|c" .. (classColor.colorStr or BFL.ClassUtils:GetClassColorHex(friend)) .. characterName .. "|r"
					else
						line1Text = characterName
					end
				else
					if shouldGray then
						line1Text = "|cff808080" .. characterName .. "|r"
					else
						line1Text = characterName
					end
				end
			end
		else
			if not usedExternalFormatter then
				line1Text = "|cff7f7f7f" .. displayName .. "|r"
			end
		end

		-- Compact Mode Append (WoW)
		local infoDisabledWow = self.settingsCache.infoDisabled or false
		if isCompactMode or infoDisabledWow then
			if not usedExternalFormatter then
				line1BaseText = line1Text
				-- Phase 22: Use FormatInfoLine for compact suffix
				local infoLine = not infoDisabledWow and self:FormatInfoLine(friend)
				if infoLine and infoLine ~= "" and friend.connected then
					local infoColor = self.settingsCache.fontColorFriendInfo or { r = 0.5, g = 0.5, b = 0.5, a = 1 }
					local infoHex = FormatColorCode(infoColor.r, infoColor.g, infoColor.b, infoColor.a)
					line1SuffixText = infoHex .. " - " .. infoLine .. "|r"
					line1Text = line1Text .. line1SuffixText
				end
			end
		else
			-- Normal Mode Line 2 (Phase 22: Use FormatInfoLine)
			line2Text = self:FormatInfoLine(friend) or ""
		end
	end

	-- %character% normally owns the icon. Name-only/custom/external formats need
	-- a row-level fallback, without duplicating an icon already in the name.
	if factionIcon ~= "" and not line1Text:find("|TInterface\\FriendsFrame\\PlusManz-Alliance", 1, true)
		and not line1Text:find("|TInterface\\FriendsFrame\\PlusManz-Horde", 1, true)
	then
		line1Text = factionIcon .. line1Text
		if line1BaseText ~= "" then line1BaseText = factionIcon .. line1BaseText end
	end
	if line1BaseText == "" then
		line1BaseText = line1Text
	end

	entry = entry or {}
	entry.version, entry.compact, entry.factionIcon = currentSettingsVersion, isCompactMode, factionIcon
	entry.location, entry.locationKind, entry.grayRuleset = locationText, locationKind, grayRuleset
	entry.line1, entry.line2, entry.base, entry.suffix = line1Text, line2Text, line1BaseText, line1SuffixText
	cache[friend] = entry
	return line1Text, line2Text, line1BaseText, line1SuffixText
end

function FriendsList.ReleaseRowData(row)
	if row.selfRow then
		row.elementData = nil
		FriendsList.ReleaseRowData(row.selfRow)
		return
	end
	row.elementData, row.friendData, row.friendIndex, row.groupId = nil, nil, nil, nil
	row.bflFriendAction, row.bflGroupActionUID, row.bflGroupActionKey = nil, nil, nil
	row.inviteID, row.inviteIndex = nil, nil
	row.tableRecord, row.tableContext, row.tableVisual, row.tableRenderedUID = nil, nil, nil, nil
	row._deferredHeaderUpdateElementData = nil
	if row.gameIconOverlay then row.gameIconOverlay.friendData = nil end
	local travelPass = row.travelPassButton
	if travelPass then
		travelPass.friendData, travelPass.friendIndex, travelPass.bflFriendAction = nil, nil, nil
	end
	row.lastLine1Text, row.lastLine2Text = nil, nil
	if row.Name then row.Name:SetText("") end
	if row.Info then row.Info:SetText("") end
	if row.tableCells then
		for _, cell in ipairs(row.tableCells) do
			local single, wrapped = cell.singleLineText, cell.wrappedText
			if single then single:SetText(""); single.tableValue = nil end
			if wrapped then wrapped:SetText(""); wrapped.tableValue = nil end
			if cell.text and cell.text ~= single and cell.text ~= wrapped then
				cell.text:SetText("")
				cell.text.tableValue = nil
			end
		end
	end
	if row.friendTagRow then
		local tags = BFL:GetModule("TagChips")
		if tags then tags:ReleaseRenderedRow(row.friendTagRow) end
	end
	FriendsList.windowRenderer.ReleaseMultiAccountRow(row)
end

function FriendsList:ReleaseWindowPresentation()
	self.windowPresentationReleased = true
	if self.revealOfflineMatches then self.revealOfflineMatches, self.lastBuildSignature = nil, nil end
	self.formattedButtonText, self.displayNameCache = nil, nil
	local tags = BFL:GetModule("TagChips")
	if tags then tags:ReleaseWindowRowData() end
	local tableView = BFL:GetModule("TableView")
	if tableView then tableView:ReleaseWindowMeasurements() end
	self.lastBuildSignature, self.lastBuildInputs = nil, nil
	self.cachedDisplayList, self.cachedGroupedFriends, self.groupedFriends = nil, nil, nil
	self.inactiveDisplayBuildList, self.activeProviderDisplayList = nil, nil
	self.tableRenderedDisplay, self.classicDisplayList = nil, nil

	if self.scrollView and self.scrollView:GetDataProvider() then
		self.windowScrollOffset = self.scrollBox:GetDerivedScrollOffset()
		-- Flush also releases active rows and their native element accessors
		-- when the hidden ScrollBox cannot process its normal layout pass.
		if self.scrollBox.Flush then
			self.scrollBox:Flush()
		else
			self.scrollView:RemoveDataProvider()
		end
	end
	if self.classicSelfRow then
		self.ReleaseRowData(self.classicSelfRow)
		self.classicSelfRow:Hide()
	end
	for _, pool in pairs({self.classicButtonPool, self.classicHeaderPool,
		self.classicInviteHeaderPool, self.classicInviteButtonPool}) do
		for _, row in ipairs(pool) do
			self.ReleaseRowData(row)
			row:Hide()
		end
	end
end

function FriendsList:RenderDisplayRows(ignoreVisibility, reopening, snapshotUnchanged, tableView)
	self.windowPresentationReleased = nil
	-- Build Display List (Returns simple table now)
	local newDisplayList, cacheHit = BuildDisplayList(self)
	if self.friendSelection then self:ReconcileFriendSelection(newDisplayList) end

	-- Classic: Use FauxScrollFrame rendering
	if not BFL.HasModernScrollBox then
		-- Convert DataProvider to display list for Classic
		self.classicDisplayList = newDisplayList
		-- Render with Classic button pool
		self:RenderClassicButtons()
		if ignoreVisibility then self:ReleaseInactiveRoster() end
		return
	end

	-- Retail: Optimized ScrollBox Rendering using Diffing
	if self.scrollBox then
		local currentProvider = self.scrollBox:GetDataProvider()
		local tableMode = tableView and tableView:IsActive() and not self.settingsSample
		local ui = tableMode and BFL:GetModule("FriendsUI")
		local skin = tableMode and BFL:GetModule("SkinEngine")
		local rendered = tableMode and self.tableRenderedDisplay
		local reuseRows = (reopening or snapshotUnchanged) and cacheHit and rendered and currentProvider and not self.forceLayoutRebuild
			and rendered.list == newDisplayList and rendered.provider == currentProvider
			and rendered.fontVersion == self.fontCacheVersion and rendered.tagsVersion == BFL.FriendTagsVersion
			and rendered.theme == (ui and ui.currentTheme) and rendered.skinVersion == (skin and skin.activationVersion)

		if reuseRows then
			self.scrollBox:ForEachFrame(function(frame, elementData)
				if elementData.buttonType == BUTTON_TYPE_SELF then
					self:UpdateSelfRow(frame, elementData)
				elseif elementData.buttonType == BUTTON_TYPE_FRIEND then
					if not tableView:ReuseFriendRow(self, frame, elementData) then
						self:UpdateFriendButton(frame, elementData)
					end
				elseif elementData.buttonType == BUTTON_TYPE_GROUP_HEADER and frame.elementData ~= elementData then
					self:UpdateGroupHeaderButton(frame, elementData)
				elseif elementData.buttonType == BUTTON_TYPE_INVITE then
					self:UpdateInviteButton(frame, elementData)
				elseif elementData.buttonType == BUTTON_TYPE_INVITE_HEADER then
					self:UpdateInviteHeaderButton(frame, elementData)
				end
			end)
			return true -- The theme hook can retain the skin on these existing rows.
		end

		self.tableRenderedDisplay = nil
		local function RememberTableRender(provider)
			if not tableMode then return end
			rendered = rendered or {}
			rendered.list, rendered.provider = newDisplayList, provider
			rendered.fontVersion, rendered.tagsVersion = self.fontCacheVersion, BFL.FriendTagsVersion
			rendered.theme, rendered.skinVersion = ui and ui.currentTheme, skin and skin.activationVersion
			self.tableRenderedDisplay = rendered
			tableView:QueueContentWidthUpdate(self.scrollBox)
		end
		local structureChanged = true

		-- PERF: Skip diffing when BuildDisplayList returned cached data
		if cacheHit and currentProvider and not self.forceLayoutRebuild then
			structureChanged = false
		elseif currentProvider then
			local currentSize = (currentProvider.GetSize and currentProvider:GetSize())
				or (currentProvider.Count and currentProvider:Count())
				or 0

			if currentSize == #newDisplayList then
				structureChanged = false
				local index = 1
				-- Enumerate is linear, so this compares in order
				for _, oldData in currentProvider:Enumerate() do
					local newData = newDisplayList[index]
					if not CompareElementData(oldData, newData) then
						structureChanged = true
						break
					end
					index = index + 1
				end
			end
		end

		-- Fix #35/#40: Force full rebuild if font sizes changed (affects row heights)
		if self.forceLayoutRebuild then
			structureChanged = true
			self.forceLayoutRebuild = false
		end

		-- The rows themselves are structurally stable, but settings, tag
		-- assignments, and live account data can change their calculated extent.
		-- Rebuild only when the top-down content stack actually gained or lost
		-- height; otherwise keep the fast in-place visual refresh.
		if not structureChanged and not cacheHit and currentProvider then
			local isCompactMode = self.settingsCache.compactMode or false
			local nameSize = self.settingsCache.fontSizeFriendName or BASE_FONT_SIZE
			local infoSize = self.settingsCache.fontSizeFriendInfo or BASE_FONT_SIZE
			local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
			local modern = FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive()
			local index = 1
			for _, oldData in currentProvider:Enumerate() do
				local newData = newDisplayList[index]
				if oldData.buttonType == BUTTON_TYPE_SELF and newData and newData.buttonType == BUTTON_TYPE_SELF then
					local newHeight = GetItemHeight(newData, isCompactMode, nameSize, infoSize, self, self.settingsCache.infoDisabled, modern)
					newData._bflCalculatedHeight = newHeight
					if newHeight ~= oldData._bflCalculatedHeight then structureChanged = true; break end
				elseif
					oldData.buttonType == BUTTON_TYPE_FRIEND
					and oldData.friend
					and newData
					and newData.buttonType == BUTTON_TYPE_FRIEND
				then
					local newHeight = GetItemHeight(
						newData,
						isCompactMode,
						nameSize,
						infoSize,
						self,
						self.settingsCache.infoDisabled,
						modern
					)
					newData._bflCalculatedHeight = newHeight
					if oldData._bflCalculatedHeight == nil or oldData._bflCalculatedHeight ~= newHeight then
						structureChanged = true
						break
					end
				end
				index = index + 1
			end
		end

		if not structureChanged then
			-- SMART UPDATE: Structure is identical, so we just update properties
			-- This avoids a full ScrollBox layout/rebuild!

			local index = 1
			for _, oldData in currentProvider:Enumerate() do
				local newData = newDisplayList[index]

				-- Copy value properties from new data to old data (in place)
				-- This ensures the existing elementData has the latest counts/states
				if newData.buttonType == BUTTON_TYPE_GROUP_HEADER then
					oldData.count = newData.count
					oldData.totalCount = newData.totalCount
					oldData.onlineCount = newData.onlineCount
					oldData.onlineOnly = newData.onlineOnly
					oldData.name = newData.name -- Fix #31/#32/#37: Copy renamed group name
					-- Virtual Friend Tag groups can keep the same structural identity while
					-- their presentation changes. The active provider owns the old element
					-- tables, so carry every render-relevant value across the smart update.
					oldData.ruleset = newData.ruleset
					oldData.smartFilterId = newData.smartFilterId
					oldData.smartIcon = newData.smartIcon
					oldData.virtualTagGroup = newData.virtualTagGroup
					oldData.tagId = newData.tagId
					oldData.tagProfile = newData.tagProfile
					oldData.color = newData.color
					oldData.collapsed = newData.collapsed
				elseif newData.buttonType == BUTTON_TYPE_FRIEND then
					-- A stable UID does not guarantee a stable table reference: the
					-- collection pool can remap a friend to another table after an API
					-- reorder. Keep the active provider attached to the fresh record.
					oldData.friend = newData.friend
					oldData.groupId = newData.groupId
					oldData._hasMultiAccountRow = newData._hasMultiAccountRow
					oldData._bflCalculatedHeight = newData._bflCalculatedHeight
					oldData._bflNameContentHeight = newData._bflNameContentHeight
					oldData._bflTagChipsRowData = newData._bflTagChipsRowData
				end

				index = index + 1
			end

			-- Force visible frames to refresh their visual state
			-- Loop only visible frames (SUPER FAST)
			self.scrollBox:ForEachFrame(function(frame, elementData)
				if elementData.buttonType == BUTTON_TYPE_SELF then
					self:UpdateSelfRow(frame, elementData)
				elseif elementData.buttonType == BUTTON_TYPE_FRIEND then
					self:UpdateFriendButton(frame, elementData)
				elseif elementData.buttonType == BUTTON_TYPE_GROUP_HEADER then
					self:UpdateGroupHeaderButton(frame, elementData)
				elseif elementData.buttonType == BUTTON_TYPE_INVITE then
					self:UpdateInviteButton(frame, elementData)
				elseif elementData.buttonType == BUTTON_TYPE_INVITE_HEADER then
					self:UpdateInviteHeaderButton(frame, elementData)
				end
			end)

			RememberTableRender(currentProvider)
			if ignoreVisibility then self:ReleaseInactiveRoster() end
			return
		end

		-- Structure Changed: Full Rebuild
		-- if BFL.DebugPrint then BFL:DebugPrint("Full Render: Rebuilding DataProvider") end

		local dataProvider = CreateDataProvider()
		-- Bulk insert is usually faster if available, but Insert loop is fine
		for _, data in ipairs(newDisplayList) do
			dataProvider:Insert(data)
		end
		self.scrollBox:SetDataProvider(dataProvider, true) -- retainScrollPosition = true
		if self.windowScrollOffset and #newDisplayList > 0 then
			self.scrollBox:ScrollToOffset(self.windowScrollOffset, true)
			self.windowScrollOffset = nil
		end
		RememberTableRender(dataProvider)
		self.inactiveDisplayBuildList = self.activeProviderDisplayList
		self.activeProviderDisplayList = newDisplayList
		if ignoreVisibility then self:ReleaseInactiveRoster() end
	end
end
