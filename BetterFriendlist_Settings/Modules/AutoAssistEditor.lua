local _, namespace = ...
local BFL = namespace.BFL
local AutoRaidAssist = BFL:GetModule("AutoRaidAssist")
local CANDIDATE_SOURCE_PRIORITY, CanonicalContactKey, CurrentRealm, GUILD_ROSTER_REFRESH_INTERVAL,
	GetContactIdentity, GetDB, GetFriendCandidateSource, GetFriendsList, HasReadableUnit,
	IsActiveRaidContext, IsReadableTable, IsSecret, MAX_SUGGESTIONS, MAX_TARGET_ROWS, ReadBoolean,
	ResolveFriendContactKey, SUGGESTION_ROW_HEIGHT, SafeTime, TARGET_ROW_HEIGHT, UsesRegionalNames =
	AutoRaidAssist.GetEditorSources()
AutoRaidAssist.GetEditorSources = nil
local editor

local function L(key, fallback)
	local locale = BFL and (BFL.L or _G.BFL_L)
	local value = locale and locale[key]
	if value ~= nil and value ~= "" and value ~= key then
		return value
	end
	return fallback or key
end

local function GetGuildRosterData()
	return BFL and BFL.GetModule and BFL:GetModule("GuildRosterData")
end

local function NameLocale(key, fallback, regionalFallback)
	if UsesRegionalNames() then
		return L(key .. "_FOREVER", regionalFallback)
	end
	return L(key, fallback)
end

local function GetFriendLocation(friend)
	if not IsReadableTable(friend) or not BFL.GetWoWAccountLocation then return nil end
	local game = IsReadableTable(friend.gameAccountInfo) and friend.gameAccountInfo or nil
	local location, kind = BFL.GetWoWAccountLocation(game or friend, friend.realmName)
	if IsSecret(location) or type(location) ~= "string" or location == "" then return nil end
	return location, kind
end

local function AddSearchText(parts, value)
	if not IsSecret(value) and (type(value) == "string" or type(value) == "number") and value ~= "" then
		local text = tostring(value):lower()
		parts[#parts + 1] = text
		if UsesRegionalNames() then
			parts[#parts + 1] = text:gsub("-", " ")
			parts[#parts + 1] = text:gsub("%s+", "-")
		end
	end
end

local function ClearSearchParts(parts)
	for index = 1, #parts do
		parts[index] = nil
	end
end

local function FinalizeCandidateSearch(candidate, parts)
	candidate.haystack = table.concat(parts, " ")
	candidate.sortKey = tostring(candidate.displayName or candidate.value or ""):lower()
	ClearSearchParts(parts)
	return candidate
end

local function CandidateSortsBefore(a, b)
	local aPriority = CANDIDATE_SOURCE_PRIORITY[a.source] or math.huge
	local bPriority = CANDIDATE_SOURCE_PRIORITY[b.source] or math.huge
	if aPriority ~= bPriority then
		return aPriority < bPriority
	end

	local aSortKey = a.sortKey or ""
	local bSortKey = b.sortKey or ""
	if aSortKey ~= bSortKey then
		return aSortKey < bSortKey
	end
	return tostring(a.key or ""):lower() < tostring(b.key or ""):lower()
end

local function CopyClassColor(color)
	if type(color) ~= "table" then
		return nil
	end
	local ok, r, g, b = pcall(function()
		return tonumber(color.r), tonumber(color.g), tonumber(color.b)
	end)
	if not ok or not r or not g or not b then
		return nil
	end
	return { r = r, g = g, b = b }
end

local function GetFriendCandidateColor(friend, source)
	if source ~= "wowFriend" and source ~= "titleFriend" then
		return source == "bnetFriend" and CopyClassColor(FRIENDS_BNET_NAME_COLOR) or nil
	end
	local classUtils = BFL and BFL.ClassUtils
	if not (classUtils and classUtils.GetClassColorForFriend) then
		return nil
	end
	local ok, color = pcall(classUtils.GetClassColorForFriend, classUtils, friend)
	return ok and CopyClassColor(color) or nil
end

local function GetGuildCandidateClassColor(member)
	local classFile = member and member.classFile
	if IsSecret(classFile) then return nil end
	return CopyClassColor(RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile])
end

local function GetCurrentGroupLabel()
	if IsActiveRaidContext() then
		return RAID or GROUP or "Raid"
	end
	return PARTY or GROUP or "Group"
end

local function SetFrameBackdrop(frame, r, g, b, a, br, bg, bb, ba)
	if not frame or not frame.SetBackdrop then
		return
	end
	BFL.SetOwnedBackdrop(frame, {
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8",
		edgeSize = 1,
	})
	frame:SetBackdropColor(r or 0.03, g or 0.025, b or 0.02, a or 0.65)
	frame:SetBackdropBorderColor(br or 0.18, bg or 0.14, bb or 0.08, ba or 0.72)
end

local function ApplyInlineButtonStyle(button, state)
	if not (button and button.SetBackdrop) then
		return
	end
	local bg = { 0.030, 0.026, 0.018, 0.90 }
	local border = { 0.48, 0.34, 0.10, 0.72 }
	local textColor = { 1, 0.82, 0, 1 }
	if state == "hover" then
		bg = { 0.085, 0.070, 0.035, 0.95 }
		border = { 0.92, 0.72, 0.20, 0.95 }
		textColor = { 1, 0.92, 0.45, 1 }
	elseif state == "disabled" then
		bg = { 0.018, 0.016, 0.012, 0.72 }
		border = { 0.20, 0.16, 0.08, 0.46 }
		textColor = { 0.45, 0.43, 0.36, 1 }
	end

	BFL.SetOwnedBackdrop(button, {
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8",
		edgeSize = 1,
	})
	button:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
	button:SetBackdropBorderColor(border[1], border[2], border[3], border[4])
	if button.Text then
		button.Text:SetTextColor(textColor[1], textColor[2], textColor[3], textColor[4])
	end
end

local function CreateSmallButton(parent, text, width, options)
	options = options or {}
	if options.variant == "legacy" then
		local components = BFL.SettingsComponents
		local template = components and components:GetActionButtonTemplate() or "UIPanelButtonTemplate"
		local button = CreateFrame("Button", nil, parent, template)
		button:SetSize(width or 76, 22)
		button:SetText(text or "")
		button:SetNormalFontObject("BetterFriendlistFontNormal")
		button:SetHighlightFontObject("BetterFriendlistFontHighlight")
		button:SetDisabledFontObject("BetterFriendlistFontDisable")
		return button
	end

	local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
	button:SetSize(width or 76, 22)
	button.Text = button:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlightSmall")
	button.Text:SetPoint("CENTER", 0, 1)
	button.Text:SetText(text or "")
	ApplyInlineButtonStyle(button)
	button:SetScript("OnEnter", function(owner)
		ApplyInlineButtonStyle(owner, "hover")
	end)
	button:SetScript("OnLeave", function(owner)
		ApplyInlineButtonStyle(owner)
	end)
	button:SetScript("OnDisable", function(owner)
		ApplyInlineButtonStyle(owner, "disabled")
	end)
	button:SetScript("OnEnable", function(owner)
		ApplyInlineButtonStyle(owner)
	end)
	return button
end

local function CreateLabel(parent, text, fontObject)
	local label = parent:CreateFontString(nil, "ARTWORK", fontObject or "BetterFriendlistFontHighlightSmall")
	label:SetText(text or "")
	label:SetJustifyH("LEFT")
	return label
end

function AutoRaidAssist:FindFriendByContactKey(contactKey)
	local ContactIdentity = GetContactIdentity()
	local FriendsList = GetFriendsList()
	if not (ContactIdentity and FriendsList and FriendsList:GetFriendsForBackground()) then
		return nil
	end
	local lookupKey = ContactIdentity:NormalizeLookupKey(CanonicalContactKey(ContactIdentity, contactKey))
	if not lookupKey then return nil end
	for _, friend in ipairs(FriendsList:GetFriendsForBackground()) do
		local friendKey = ResolveFriendContactKey(ContactIdentity, friend)
		if ContactIdentity:NormalizeLookupKey(friendKey) == lookupKey then
			return friend
		end
	end
	return nil
end

function AutoRaidAssist:RequestGuildRosterRefresh()
	local GuildRosterData = GetGuildRosterData()
	if not (GuildRosterData and GuildRosterData.RequestRosterUpdate) then
		return false
	end
	local now = SafeTime()
	if self.lastGuildRosterRequest and now - self.lastGuildRosterRequest < GUILD_ROSTER_REFRESH_INTERVAL then
		return false
	end
	self.lastGuildRosterRequest = now
	return GuildRosterData:RequestRosterUpdate()
end

function AutoRaidAssist:GetCurrentGroupCandidateUnits()
	local units = {}
	if IsActiveRaidContext() then
		local count = GetNumGroupMembers and GetNumGroupMembers() or 0
		for index = 1, count do
			units[#units + 1] = "raid" .. index
		end
	elseif ReadBoolean(IsInGroup) then
		local count = GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
		for index = 1, count do
			units[#units + 1] = "party" .. index
		end
	end
	return units
end

function AutoRaidAssist:GetCandidateCacheSignature(FriendsList, GuildRosterData)
	local groupState = "solo"
	if IsActiveRaidContext() then
		groupState = "raid"
	elseif ReadBoolean(IsInGroup) then
		groupState = "party"
	end
	local groupCount = GetNumGroupMembers and GetNumGroupMembers() or 0
	local guildOnline, guildTotal = 0, 0
	if GuildRosterData and GuildRosterData.GetCounts then
		guildOnline, guildTotal = GuildRosterData:GetCounts()
	end
	return table.concat({
		self.candidateSourceVersion or 0,
		BFL.NicknameCacheVersion or 0,
		FriendsList and FriendsList:GetFriendsForBackground() and #FriendsList:GetFriendsForBackground() or 0,
		groupState,
		groupCount or 0,
		guildOnline or 0,
		guildTotal or 0,
	}, "|")
end

function AutoRaidAssist:AddCurrentGroupCandidates(candidates, seen, query, ContactIdentity, DB, parts)
	ContactIdentity = ContactIdentity or GetContactIdentity()
	if not ContactIdentity then
		return
	end

	DB = DB or GetDB()
	parts = parts or {}
	query = query or ""
	local groupLabel = GetCurrentGroupLabel()
	for _, unit in ipairs(self:GetCurrentGroupCandidateUnits()) do
		if HasReadableUnit(unit) and not ReadBoolean(UnitIsUnit, unit, "player") then
			local key = self:GetUnitContactKey(unit)
			local lookupKey = ContactIdentity:NormalizeLookupKey(key)
			if key and lookupKey and not seen[lookupKey] then
				local name, realm = self:GetUnitNameParts(unit)

				local _, value = ContactIdentity:SplitContactKey(key)
				local normalizedName = ContactIdentity:NormalizePlayerName(name, realm) or value
				local nicknameUID = normalizedName and ("wow_" .. normalizedName) or nil
				local nickname = nicknameUID and DB and DB.GetNickname and DB:GetNickname(nicknameUID) or nil
				local displayName = ContactIdentity:CleanString(name) or value or key
				AddSearchText(parts, displayName)
				AddSearchText(parts, nickname)
				AddSearchText(parts, normalizedName)
				AddSearchText(parts, value)
				if not UsesRegionalNames() then AddSearchText(parts, realm) end
				AddSearchText(parts, groupLabel)

				local candidate = FinalizeCandidateSearch({
					key = key,
					kind = "player",
					value = normalizedName or value,
					source = "group",
					displayName = displayName,
					nickname = nickname,
					subtitle = groupLabel .. " - " .. tostring(normalizedName or value or ""),
				}, parts)
				if query == "" or candidate.haystack:find(query, 1, true) then
					seen[lookupKey] = true
					candidates[#candidates + 1] = candidate
				end
			end
		end
	end
end

-- A saved display name can be a Real ID from before masking was enabled.
-- Use the current roster formatter or the protected tag, never that fallback.
local function GetEditorLabels(friend, kind, value, savedName)
	local privacy = BFL.StreamerMode
	if kind == "bnet" and privacy and (privacy:IsActive() or privacy.maskRealID or privacy:IsBattleTagMasked()) then
		-- ContactIdentity can fall back to a numeric account ID without a tag.
		local tag = value:match("^%d+$") and L("UNKNOWN", "Unknown") or privacy:GetDisplayBattleTag(value)
		local list = GetFriendsList()
		if friend and list and list.GetDisplayName and not IsSecret(friend.friendLevel)
			and (friend.friendLevel ~= nil or not privacy.maskRealID) then
			local name = list:GetDisplayName(friend)
			if not IsSecret(name) and type(name) == "string" and name ~= "" and name ~= value then
				return name, tag, true
			end
		end
		return tag, tag, true
	end
	-- Title friends use character keys but can also carry account fields.
	local hideAliases = friend and privacy and privacy:IsActive() and (IsSecret(friend.type) or friend.type == "bnet")
	return friend and AutoRaidAssist:GetFriendDisplayName(friend) or savedName or value, value, hideAliases
end

function AutoRaidAssist:OnPrivacyChanged()
	self:InvalidateCandidateCache()
	if not editor then return end
	editor.selectedIndex, editor.selectedKey = nil, nil
	if editor.parent:IsVisible() then
		editor:RefreshSuggestions()
		editor:RefreshTargets()
	else
		editor.privacyDirty = true
	end
end

function AutoRaidAssist:BuildCandidateCache()
	local ContactIdentity = GetContactIdentity()
	local FriendsList = GetFriendsList()
	if not ContactIdentity then
		return { signature = "missing-identity", candidates = {}, results = {} }
	end

	local GuildRosterData = GetGuildRosterData()
	local signature = self:GetCandidateCacheSignature(FriendsList, GuildRosterData)
	if self.candidateCache and self.candidateCache.signature == signature then
		return self.candidateCache
	end

	local DB = GetDB()
	local candidates = {}
	local seen = {}
	local parts = {}

	if FriendsList and FriendsList:GetFriendsForBackground() then
		for _, friend in ipairs(FriendsList:GetFriendsForBackground()) do
			local key = ResolveFriendContactKey(ContactIdentity, friend)
			local lookupKey = ContactIdentity:NormalizeLookupKey(key)
			if key and lookupKey and not seen[lookupKey] then
				local kind, value = ContactIdentity:SplitContactKey(key)
				local source = GetFriendCandidateSource(friend, kind)
				local displayName, displayValue, private = GetEditorLabels(friend, kind, value)
				local nicknameUID = ContactIdentity:CleanString(friend.uid)
				if not nicknameUID and kind == "bnet" then
					nicknameUID = "bnet_" .. tostring(value or "")
				elseif not nicknameUID and kind == "player" then
					nicknameUID = "wow_" .. tostring(value or "")
				end
				local nickname = DB and DB.GetNickname and DB:GetNickname(nicknameUID) or nil
				local gameAccountInfo = IsReadableTable(friend.gameAccountInfo) and friend.gameAccountInfo or nil
				AddSearchText(parts, displayName)
				AddSearchText(parts, nickname)
				if not private then
					AddSearchText(parts, friend.accountName)
					AddSearchText(parts, friend.battleTag)
					AddSearchText(parts, friend.name)
				end
				AddSearchText(parts, friend.characterName)
				AddSearchText(parts, displayValue)
				if not UsesRegionalNames() then AddSearchText(parts, friend.realmName) end
				AddSearchText(parts, gameAccountInfo and gameAccountInfo.characterName)
				if not UsesRegionalNames() then AddSearchText(parts, gameAccountInfo and gameAccountInfo.realmName) end

				seen[lookupKey] = true
				candidates[#candidates + 1] = FinalizeCandidateSearch({
					key = key,
					kind = kind,
					value = value,
					friend = friend,
					source = source,
					classColor = GetFriendCandidateColor(friend, source),
					displayName = displayName,
					nickname = nickname,
					subtitle = self:GetCandidateSubtitle(friend, kind, value),
				}, parts)
			end
		end
	end

	if GuildRosterData and GuildRosterData.CollectRoster and GuildRosterData.HasBaseRosterAPI
		and GuildRosterData:HasBaseRosterAPI() and (not GuildRosterData.IsInGuild or GuildRosterData:IsInGuild()) then
		self:RequestGuildRosterRefresh()

		local members
		if GuildRosterData.CollectRosterCached then
			members = GuildRosterData:CollectRosterCached({ maxAge = 15 })
		else
			members = GuildRosterData:CollectRoster()
		end
		for _, member in ipairs(IsReadableTable(members) and members or {}) do
			if IsReadableTable(member) then
				local realm = not UsesRegionalNames() and ContactIdentity:CleanString(member.realm) or nil
				realm = realm or CurrentRealm()
				local fullName = ContactIdentity:FirstCleanString(member.fullName, member.name)
				local normalizedName = ContactIdentity:NormalizePlayerName(fullName, realm)
				local key = ContactIdentity:GetContactKeyFromPlayerName(fullName, realm)
				local lookupKey = ContactIdentity:NormalizeLookupKey(key)
				if key and normalizedName and lookupKey and not seen[lookupKey] then
					local nicknameUID = "wow_" .. normalizedName
					local nickname = DB and DB.GetNickname and DB:GetNickname(nicknameUID) or nil
					local displayName = UsesRegionalNames() and normalizedName or ContactIdentity:CleanString(member.name) or normalizedName
					AddSearchText(parts, displayName)
					AddSearchText(parts, nickname)
					AddSearchText(parts, normalizedName)
					AddSearchText(parts, member.fullName)
					if not UsesRegionalNames() then AddSearchText(parts, member.realm) end
					AddSearchText(parts, member.rank)

					seen[lookupKey] = true
					candidates[#candidates + 1] = FinalizeCandidateSearch({
						key = key,
						kind = "player",
						value = normalizedName,
						source = "guild",
						classColor = GetGuildCandidateClassColor(member),
						displayName = displayName,
						nickname = nickname,
						subtitle = (GUILD or "Guild") .. " - " .. normalizedName,
					}, parts)
				end
			end
		end
	end

	self:AddCurrentGroupCandidates(candidates, seen, "", ContactIdentity, DB, parts)

	table.sort(candidates, CandidateSortsBefore)

	self.candidateCache = {
		signature = signature,
		candidates = candidates,
		results = {},
	}
	return self.candidateCache
end

local function IsExactName(candidate, query)
	if query == "" then return false end
	local name = candidate.sortKey or ""
	return name == query or (candidate.kind == "player" and (name:match("^[^-]+") == query
		or (candidate.value or ""):lower() == query))
end

function AutoRaidAssist:BuildCandidateList(query, limit)
	local ContactIdentity = GetContactIdentity()
	if not ContactIdentity then
		return {}
	end

	query = ContactIdentity:CleanString(query) or ""
	query = query:lower()
	limit = limit or MAX_SUGGESTIONS

	local cache = self:BuildCandidateCache()
	local resultKey = query .. "|" .. tostring(limit)
	if cache.results and cache.results[resultKey] then
		return cache.results[resultKey]
	end

	-- Stable priority within each bucket. Exact characters can be beyond the
	-- first five account matches, so apply the display cap after ranking.
	local results, partial = {}, {}
	for _, candidate in ipairs(cache.candidates or {}) do
		if query == "" or (candidate.haystack and candidate.haystack:find(query, 1, true)) then
			if IsExactName(candidate, query) then
				results[#results + 1] = candidate
				if #results >= limit then break end
			elseif #partial < limit then
				partial[#partial + 1] = candidate
				if query == "" and #partial >= limit then break end
			end
		end
	end
	for i = 1, math.min(#partial, limit - #results) do results[#results + 1] = partial[i] end
	if cache.results then
		cache.results[resultKey] = results
	end
	return results
end

function AutoRaidAssist:GetCandidateSubtitle(friend, kind, value)
	if kind == "bnet" then
		local gameAccountInfo = IsReadableTable(friend.gameAccountInfo) and friend.gameAccountInfo or nil
		local identity = GetContactIdentity()
		local character = identity and identity:FirstCleanString(gameAccountInfo and gameAccountInfo.characterName, friend.characterName)
		local realm = identity and identity:FirstCleanString(gameAccountInfo and gameAccountInfo.realmName, friend.realmName)
		local locationKind
		if BFL.GetWoWAccountLocation then
			realm, locationKind = GetFriendLocation(friend)
		elseif UsesRegionalNames() then
			realm = nil
		end
		if character and character ~= "" then
			if realm and realm ~= "" then
				return L("AUTO_RAID_ASSIST_BNET", "BattleTag") .. " - " .. character .. (locationKind == "ruleset" and " - " or "-") .. realm
			end
			return L("AUTO_RAID_ASSIST_BNET", "BattleTag") .. " - " .. character
		end
		return L("AUTO_RAID_ASSIST_BNET", "BattleTag")
	end
	local subtitle = L("AUTO_RAID_ASSIST_WOW", "WoW Friend") .. " - " .. tostring(value or "")
	local location, locationKind = GetFriendLocation(friend)
	if locationKind == "ruleset" then subtitle = subtitle .. " - " .. location end
	return subtitle
end

function AutoRaidAssist:GetTargetNameColor(target, friend, kind)
	if type(target) ~= "table" then
		return nil
	end
	if friend then
		local source = GetFriendCandidateSource(friend, kind)
		return GetFriendCandidateColor(friend, source)
	end
	if kind == "bnet" or target.source == "bnetFriend" then
		return CopyClassColor(FRIENDS_BNET_NAME_COLOR)
	end

	local ContactIdentity = GetContactIdentity()
	local lookupKey = ContactIdentity and ContactIdentity:NormalizeLookupKey(target.key or target.id)
	if not lookupKey then
		return nil
	end
	local cache = self:BuildCandidateCache()
	for _, candidate in ipairs(cache.candidates or {}) do
		if ContactIdentity:NormalizeLookupKey(candidate.key) == lookupKey then
			return CopyClassColor(candidate.classColor)
		end
	end
	return nil
end

function AutoRaidAssist:GetTargetDisplay(target)
	local ContactIdentity = GetContactIdentity()
	local kind, value
	if ContactIdentity then
		kind, value = ContactIdentity:SplitContactKey(target.key or target.id)
	end
	local friend = self:FindFriendByContactKey(target.key or target.id)
	local displayName, displayValue = GetEditorLabels(friend, kind, value, target.displayName)
	local source
	if kind == "bnet" then
		source = L("AUTO_RAID_ASSIST_BNET", "BattleTag")
	elseif target.source == "guild" then
		source = GUILD or "Guild"
	elseif target.source == "group" then
		source = GROUP or PARTY or "Group"
	elseif target.source == "manual" then
		source = L("AUTO_RAID_ASSIST_MANUAL", "Manual")
	else
		source = L("AUTO_RAID_ASSIST_WOW", "WoW Friend")
	end
	local subtitle = source .. " - " .. tostring(displayValue or "")
	local location, locationKind = GetFriendLocation(friend)
	if locationKind == "ruleset" then subtitle = subtitle .. " - " .. location end
	return displayName, subtitle, self:GetTargetNameColor(target, friend, kind)
end

function AutoRaidAssist:GetSettingsPageHeight(options)
	options = options or {}
	local targetRows = math.min(math.max(self:GetTargetCount(), 1), MAX_TARGET_ROWS)
	local includeEnableToggle = options.includeEnableToggle
	if includeEnableToggle == nil then
		includeEnableToggle = options.settingsCenter ~= true
	end
	return (includeEnableToggle and 196 or 160) + (targetRows * TARGET_ROW_HEIGHT)
end

function AutoRaidAssist:GetSettingsEditorControlHeight()
	return self:GetSettingsPageHeight({
		settingsCenter = true,
		includeEnableToggle = false,
	}) + 62
end

function AutoRaidAssist:RenderSettingsPage(parent, options)
	if not parent then
		return nil
	end
	options = options or {}
	local Components = BFL.SettingsComponents
	local buttonOptions = {
		variant = options.variant == "legacy" and "legacy" or nil,
	}
	local handle = {
		parent = parent,
		searchText = "",
		suggestionRows = {},
		targetRows = {},
		searchFocused = false,
		includeEnableToggle = options.settingsCenter ~= true,
		requestLayout = options.requestLayout,
	}
	local y = -14

	local function Add(frame, height)
		if height and frame.SetHeight then
			frame:SetHeight(height)
		end
		frame:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y)
		frame:SetPoint("RIGHT", parent, "RIGHT", -14, 0)
		y = y - (height or frame:GetHeight() or 24) - 8
		return frame
	end

	if options.variant == "legacy" then handle.guideRows = {} end
	if handle.includeEnableToggle then
		local enableToggle = Components and Components:CreateCheckbox(parent, {
			label = L("AUTO_RAID_ASSIST_ENABLE", "Enable Auto Raid Assist"),
			initialValue = self:GetEnabledSetting(),
			callback = function(checked)
				AutoRaidAssist:SetEnabled(checked == true)
			end,
			tooltipTitle = L("AUTO_RAID_ASSIST_ENABLE", "Enable Auto Raid Assist"),
			tooltipDesc = L(
				"AUTO_RAID_ASSIST_ENABLE_DESC",
				"Automatically promote selected friends and characters to raid assistant when they join your raid."
			),
		})
		if enableToggle then
			handle.enableToggle = enableToggle
			if handle.guideRows then handle.guideRows[#handle.guideRows + 1] = enableToggle end
			Add(enableToggle, 28)
		end
	end

	local searchTitle = CreateLabel(
		parent,
		L("AUTO_RAID_ASSIST_SEARCH_LABEL", "Find Friend") .. " / " .. NameLocale("AUTO_RAID_ASSIST_MANUAL_LABEL", "Character-Realm", "First name-Last name"),
		"BetterFriendlistFontNormal"
	)
	local searchLabel = searchTitle:GetText()
	Add(searchTitle, 18)

	local searchRow = CreateFrame("Frame", nil, parent)
	searchRow:SetHeight(26)
	local searchBox = CreateFrame("EditBox", nil, searchRow, "InputBoxTemplate")
	searchBox:SetAutoFocus(false)
	searchBox:SetHeight(22)
	searchBox:SetPoint("LEFT", searchRow, "LEFT", 0, 0)
	searchBox:SetPoint("RIGHT", searchRow, "RIGHT", -88, 0)
	searchBox:SetFontObject("BetterFriendlistFontHighlightSmall")

	local addButton = CreateSmallButton(searchRow, L("AUTO_RAID_ASSIST_ADD", "Add"), 76, buttonOptions)
	handle.searchBox, handle.addButton = searchBox, addButton
	addButton:SetPoint("RIGHT", searchRow, "RIGHT", 0, 0)
	local actions = buttonOptions.variant == "legacy" and { addButton }
	if handle.guideRows then
		searchRow.Input = searchBox
		searchRow.BFL_SearchLabels = { searchTitle:GetText(), addButton:GetText() }
		searchRow.BFL_SettingSlotCount = 2
		searchRow.BFL_SettingsExactSlots = true
		searchRow.BFL_SettingSlotRects = { searchBox, addButton }
		searchRow.BFL_SettingDescriptions = { NameLocale("AUTO_RAID_ASSIST_MANAGE_DESC",
			"Choose a friend, a nickname match, or enter a Character-Realm target.",
			"Choose a friend, a nickname match, or enter a First name-Last name target."),
			L("AUTO_RAID_ASSIST_ADD_GUIDE") }
		handle.guideRows[#handle.guideRows + 1] = searchRow
	end
	Add(searchRow, 28)

	local suggestionsFrame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	suggestionsFrame:SetPoint("TOPLEFT", searchBox, "BOTTOMLEFT", 0, -4)
	suggestionsFrame:SetPoint("RIGHT", searchBox, "RIGHT", 0, 0)
	suggestionsFrame:SetHeight(32)
	suggestionsFrame:SetFrameLevel((parent:GetFrameLevel() or 1) + 30)
	SetFrameBackdrop(suggestionsFrame, 0.018, 0.016, 0.012, 0.96, 0.48, 0.34, 0.10, 0.84)
	suggestionsFrame:Hide()
	handle.suggestionsFrame = suggestionsFrame

	for index = 1, MAX_SUGGESTIONS do
		local row = CreateFrame("Button", nil, suggestionsFrame, "BackdropTemplate")
		row:SetHeight(SUGGESTION_ROW_HEIGHT - 4)
		row:SetPoint("TOPLEFT", suggestionsFrame, "TOPLEFT", 4, -4 - ((index - 1) * SUGGESTION_ROW_HEIGHT))
		row:SetPoint("RIGHT", suggestionsFrame, "RIGHT", -4, 0)
		SetFrameBackdrop(row)
		row.primary = CreateLabel(row, "", "BetterFriendlistFontHighlightSmall")
		row.primary:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -5)
		row.primary:SetPoint("RIGHT", row, "RIGHT", -8, 0)
		row.primary:SetHeight(14)
		row.secondary = CreateLabel(row, "", "BetterFriendlistFontDisableSmall")
		row.secondary:SetPoint("TOPLEFT", row.primary, "BOTTOMLEFT", 0, -3)
		row.secondary:SetPoint("RIGHT", row.primary, "RIGHT", 0, 0)
		row.secondary:SetHeight(12)
		row:SetScript("OnEnter", function(button)
			SetFrameBackdrop(button, 0.07, 0.055, 0.03, 0.82, 0.45, 0.34, 0.12, 0.95)
		end)
		row:SetScript("OnLeave", function(button)
			SetFrameBackdrop(button)
		end)
		row:SetScript("OnClick", function()
			if row.candidate then
				local ok, reason = AutoRaidAssist:AddTargetFromCandidate(row.candidate)
				handle:SetStatus(ok and "" or reason)
				if ok then
					searchBox:SetText("")
					searchBox:ClearFocus()
					handle:HideSuggestions()
				end
				handle:RefreshTargets(ok)
				handle:RefreshSuggestions()
			end
		end)
		handle.suggestionRows[index] = row
	end

	local noSuggestions = CreateLabel(suggestionsFrame, L("AUTO_RAID_ASSIST_NO_RESULTS", "No matching friends"), "BetterFriendlistFontDisableSmall")
	noSuggestions:SetPoint("LEFT", suggestionsFrame, "LEFT", 10, 0)
	noSuggestions:SetPoint("RIGHT", suggestionsFrame, "RIGHT", -10, 0)
	noSuggestions:SetHeight(24)
	handle.noSuggestions = noSuggestions

	local status = CreateLabel(parent, "", "BetterFriendlistFontDisableSmall")
	handle.status = Add(status, 18)

	local targetsTitle = CreateLabel(parent, L("AUTO_RAID_ASSIST_TARGETS", "Targets"), "BetterFriendlistFontNormal")
	Add(targetsTitle, 18)
	local nextPage = CreateSmallButton(parent, ">", 30, buttonOptions)
	local previousPage = CreateSmallButton(parent, "<", 30, buttonOptions)
	nextPage:SetPoint("RIGHT", targetsTitle, "RIGHT", 0, 0)
	previousPage:SetPoint("RIGHT", nextPage, "LEFT", -4, 0)
	if actions then
		actions[#actions + 1] = previousPage
		actions[#actions + 1] = nextPage
	end

	local targetsFrame = CreateFrame("Frame", nil, parent)
	targetsFrame:SetHeight(math.max(24, math.min(math.max(self:GetTargetCount(), 1), MAX_TARGET_ROWS) * TARGET_ROW_HEIGHT))
	handle.targetsFrame = Add(targetsFrame, targetsFrame:GetHeight())

	function handle:ScrollTargets(delta)
		self.offset = (self.offset or 0) + delta
		self:RefreshTargets()
	end
	previousPage:SetScript("OnClick", function() handle:ScrollTargets(-MAX_TARGET_ROWS) end)
	nextPage:SetScript("OnClick", function() handle:ScrollTargets(MAX_TARGET_ROWS) end)
	targetsFrame:SetScript("OnMouseWheel", function(_, delta) handle:ScrollTargets(-delta) end)

	for index = 1, MAX_TARGET_ROWS do
		local row = CreateFrame("Frame", nil, targetsFrame, "BackdropTemplate")
		row:SetHeight(TARGET_ROW_HEIGHT - 4)
		row:SetPoint("TOPLEFT", targetsFrame, "TOPLEFT", 0, -((index - 1) * TARGET_ROW_HEIGHT))
		row:SetPoint("RIGHT", targetsFrame, "RIGHT", 0, 0)
		SetFrameBackdrop(row, 0.025, 0.022, 0.018, 0.55)
		row.primary = CreateLabel(row, "", "BetterFriendlistFontHighlightSmall")
		row.primary:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -5)
		row.primary:SetPoint("RIGHT", row, "RIGHT", -88, 0)
		row.primary:SetHeight(14)
		row.secondary = CreateLabel(row, "", "BetterFriendlistFontDisableSmall")
		row.secondary:SetPoint("TOPLEFT", row.primary, "BOTTOMLEFT", 0, -3)
		row.secondary:SetPoint("RIGHT", row.primary, "RIGHT", 0, 0)
		row.secondary:SetHeight(12)
		row.removeButton = CreateSmallButton(row, L("AUTO_RAID_ASSIST_REMOVE", "Remove"), 74, buttonOptions)
		row.removeButton:SetPoint("RIGHT", row, "RIGHT", -6, 0)
		if actions then actions[#actions + 1] = row.removeButton end
		if handle.guideRows then
			local remove = row.removeButton
			remove.BFL_SearchLabels = { remove:GetText() }
			remove.BFL_SettingDescriptions = { L("AUTO_RAID_ASSIST_REMOVE_GUIDE") }
			remove.BFL_SettingIdentity = "auto-raid-assist-target/" .. index
			handle.guideRows[#handle.guideRows + 1] = remove
		end
		row.removeButton:SetScript("OnClick", function()
			if row.target then
				AutoRaidAssist:RemoveTarget(row.target.key or row.target.id)
				handle:SetStatus("")
				handle:RefreshTargets()
			end
		end)
		handle.targetRows[index] = row
	end
	if actions then
		local style = BFL:GetModule("LegacySettingsStyle")
		if style then style:SkinActions(actions, searchBox) end
	end

	local noTargets = CreateLabel(targetsFrame, L("AUTO_RAID_ASSIST_NO_TARGETS", "No targets selected"), "BetterFriendlistFontDisableSmall")
	noTargets:SetPoint("TOPLEFT", targetsFrame, "TOPLEFT", 0, -2)
	noTargets:SetPoint("RIGHT", targetsFrame, "RIGHT", 0, 0)
	noTargets:SetHeight(18)
	handle.noTargets = noTargets

	local function AddSearchInput()
		local ContactIdentity = GetContactIdentity()
		local query = ContactIdentity and ContactIdentity:CleanString(searchBox:GetText()) or (searchBox:GetText() or "")
		if not query or query == "" then
			handle:SetStatus("")
			handle:HideSuggestions()
			return
		end

		local candidates = AutoRaidAssist:BuildCandidateList(query, MAX_SUGGESTIONS)
		local selected = candidates[handle.selectedIndex or 1]
		if (handle.selectedKey or candidates[2]) and (not selected or handle.selectedKey ~= selected.key) then
			searchBox:SetFocus()
			handle:RefreshSuggestions()
			return
		end
		if selected then
			local ok, reason = AutoRaidAssist:AddTargetFromCandidate(selected)
			handle:SetStatus(ok and "" or reason)
			if ok then
				searchBox:SetText("")
				searchBox:ClearFocus()
				handle:HideSuggestions()
			end
			handle:RefreshTargets(ok)
			handle:RefreshSuggestions()
			return
		end

		local ok, reason = AutoRaidAssist:AddManualCharacterTarget(query)
		handle:SetStatus(ok and "" or (reason == "invalidCharacter" and "noResults" or reason))
		if ok then
			searchBox:SetText("")
			searchBox:ClearFocus()
			handle:HideSuggestions()
		end
		handle:RefreshTargets(ok)
		handle:RefreshSuggestions()
	end

	addButton:SetScript("OnClick", AddSearchInput)
	searchBox:SetScript("OnTextChanged", function(editBox)
		handle.selectedIndex, handle.selectedKey = nil, nil
		handle:SetStatus("")
		handle.searchText = editBox:GetText() or ""
		handle:RefreshSuggestions()
	end)
	searchBox:SetScript("OnEditFocusGained", function()
		handle.searchFocused = true
		handle:RefreshSuggestions()
	end)
	searchBox:SetScript("OnEditFocusLost", function()
		handle.searchFocused = false
		if C_Timer and C_Timer.After then
			C_Timer.After(0.12, function()
				if not handle.searchFocused then
					handle:HideSuggestions()
				end
			end)
		else
			handle:HideSuggestions()
		end
	end)
	searchBox:SetScript("OnArrowPressed", function(_, key)
		if (key ~= "DOWN" and key ~= "UP") or handle.searchText == "" then return end
		local candidates = AutoRaidAssist:BuildCandidateList(handle.searchText, MAX_SUGGESTIONS)
		if #candidates == 0 then return end
		local step = key == "DOWN" and 1 or -1
		local index = ((handle.selectedIndex or (step == 1 and 0 or 1)) + step - 1) % #candidates + 1
		handle.selectedIndex, handle.selectedKey = index, candidates[index].key
		handle:RefreshSuggestions()
	end)
	searchBox:SetScript("OnEnterPressed", AddSearchInput)
	searchBox:SetScript("OnEscapePressed", function(editBox)
		editBox:ClearFocus()
		handle:HideSuggestions()
	end)

	function handle:SetStatus(reason)
		if not self.status then
			return
		end
		if reason == "duplicate" then
			self.status:SetText(L("AUTO_RAID_ASSIST_DUPLICATE", "Already selected."))
		elseif reason == "invalidCharacter" or reason == "invalid" then
			self.status:SetText(NameLocale("AUTO_RAID_ASSIST_INVALID_CHARACTER", "Use Name-Realm.", "Use First name-Last name."))
		elseif reason == "noResults" then
			self.status:SetText(L("AUTO_RAID_ASSIST_NO_RESULTS", "No matching friends"))
		else
			self.status:SetText("")
		end
	end

	local function ShowTargetList(visible)
		targetsFrame:SetShown(visible)
		targetsTitle:SetShown(visible)
		status:SetShown(visible)
		local showArrows = visible and AutoRaidAssist:GetTargetCount() > MAX_TARGET_ROWS
		previousPage:SetShown(showArrows)
		nextPage:SetShown(showArrows)
	end

	function handle:HideSuggestions()
		ShowTargetList(true)
		self.selectedIndex, self.selectedKey = nil, nil
		searchTitle:SetText(searchLabel)
		if self.suggestionsFrame then
			self.suggestionsFrame:Hide()
		end
	end

	function handle:RefreshSuggestions()
		if not self.suggestionsFrame then
			return
		end
		local query = self.searchText or ""
		if not self.searchFocused or query == "" then
			self:HideSuggestions()
			return
		end

		local candidates = AutoRaidAssist:BuildCandidateList(query, MAX_SUGGESTIONS)
		local selected = candidates[self.selectedIndex]
		if not selected or selected.key ~= self.selectedKey then self.selectedIndex, self.selectedKey = nil, nil end
		searchTitle:SetText(candidates[2] and L("AUTO_RAID_ASSIST_CHOOSE", "Choose a target with the mouse or arrow keys") or searchLabel)
		for index, row in ipairs(self.suggestionRows) do
			local candidate = candidates[index]
			row.candidate = candidate
			if candidate then
				row.primary:SetText((self.selectedIndex == index and "> " or "") .. (candidate.displayName or ""))
				local classColor = candidate.classColor
				if classColor then
					row.primary:SetTextColor(classColor.r, classColor.g, classColor.b)
				else
					row.primary:SetTextColor(1, 1, 1)
				end
				local scope = candidate.kind == "bnet" and L("AUTO_RAID_ASSIST_ACCOUNT", "Battle.net account")
					or L("AUTO_RAID_ASSIST_CHARACTER", "Character only")
				row.secondary:SetText(scope .. " · " .. (candidate.subtitle or ""))
				row.secondary:SetTextColor(0.85, 0.85, 0.85)
				row:Show()
			else
				row:Hide()
			end
		end
		if #candidates == 0 then
			self.noSuggestions:Show()
			self.suggestionsFrame:SetHeight(32)
		else
			self.noSuggestions:Hide()
			self.suggestionsFrame:SetHeight((math.min(#candidates, MAX_SUGGESTIONS) * SUGGESTION_ROW_HEIGHT) + 8)
		end
		ShowTargetList(false)
		self.suggestionsFrame:Show()
	end

	function handle:RefreshTargets(revealLast)
		local targets = AutoRaidAssist:GetTargets()
		local visibleTargets = math.min(#targets, MAX_TARGET_ROWS)
		local last = #targets - visibleTargets
		self.offset = revealLast and last or math.min(last, math.max(0, self.offset or 0))
		targetsFrame:EnableMouseWheel(last > 0)
		ShowTargetList(not self.searchFocused or (self.searchText or "") == "")
		previousPage:SetEnabled(self.offset > 0)
		nextPage:SetEnabled(self.offset < last)
		local range = last > 0 and string.format("%d–%d / ", self.offset + 1, self.offset + visibleTargets) or ""
		targetsTitle:SetText(L("AUTO_RAID_ASSIST_TARGETS", "Targets") .. " · " .. range .. #targets)
		for index, row in ipairs(self.targetRows) do
			local target = targets[self.offset + index]
			row.target = target
			if target then
				local primary, secondary, nameColor = AutoRaidAssist:GetTargetDisplay(target)
				row.primary:SetText(primary or "")
				if nameColor then
					row.primary:SetTextColor(nameColor.r, nameColor.g, nameColor.b)
				else
					row.primary:SetTextColor(1, 1, 1)
				end
				row.secondary:SetText(secondary or "")
				row:Show()
			else
				row:Hide()
			end
		end
		if #targets == 0 then
			self.noTargets:Show()
		else
			self.noTargets:Hide()
		end
		if self.targetsFrame then
			self.targetsFrame:SetHeight(#targets == 0 and 24 or (visibleTargets * TARGET_ROW_HEIGHT))
		end
		if self.parent and self.parent.SetHeight then
			local nextHeight = AutoRaidAssist:GetSettingsPageHeight({
				includeEnableToggle = self.includeEnableToggle,
			})
			self.parent:SetHeight(nextHeight)
			if self.layoutReady and self.lastHeight ~= nextHeight and type(self.requestLayout) == "function" then
				self.lastHeight = nextHeight
				self.requestLayout()
			else
				self.lastHeight = nextHeight
			end
		end
	end

	function handle:Refresh()
		self.privacyDirty = nil
		if self.enableToggle then self.enableToggle:SetValue(AutoRaidAssist:GetEnabledSetting()) end
		self:RefreshSuggestions()
		self:RefreshTargets()
	end

	editor = handle
	parent:HookScript("OnShow", function()
		if handle.privacyDirty then handle:Refresh() end
	end)
	handle:Refresh()
	handle.layoutReady = true
	return handle
end
