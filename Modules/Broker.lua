-- Modules/Broker.lua
-- Data Broker Integration Module (LibQTip-2.0)
-- Exposes BetterFriendlist via LibDataBroker-1.1 for display addons (Bazooka, Arcana, TitanPanel)

local _, BFL = ...

-- Register Module
local Broker = BFL:RegisterModule("Broker", {})

-- ========================================
-- Module Dependencies
-- ========================================
local function GetDB()
	return BFL:GetModule("DB")
end
local function IsForeverFilter(id)
	return id == "forever" or id == "foreverruleset"
end

local function GetQuickFilters()
	return BFL:GetModule("QuickFilters")
end
local function GetFilterSortRegistry()
	return BFL:GetModule("FilterSortRegistry")
end

-- ========================================
-- Local Variables
-- ========================================
local dataObject = nil
local lastUpdateTime = 0
local THROTTLE_INTERVAL = 0.1 -- Update max 10 times per second (crisp but not spammy)
local pendingDeferredUpdate = false
local pendingTextUpdate = false
local pendingTooltipRefresh = false
local pendingTooltipBattleNetInvalidation = false
local friendCountsCache = nil
local FRIEND_COUNTS_CACHE_TTL = 2.0
local friendCountsEventVersion = 0
local bnetCountsCache = nil
-- Mobile filtering needs per-account Battle.net reads; keep it out of idle broker bursts.
local BNET_COUNTS_SNAPSHOT_TTL = 60.0
local bnetCountsHardInvalidated = true

-- LibQTip tooltip reference
local viewState = {}
local CreateLibQTipTooltip, CreateAdvancedTooltip
local tooltipKey = "BetterFriendlistBrokerTT"
-- Keep tooltip-only event callbacks out of the hidden broker path entirely.
local brokerTooltipEventGate = { active = false }
local filteredCountEventGate = { active = false }
local inviteFilterEventGate = { active = false }

-- Group membership is visible only in an open, detailed tooltip. Keep its
-- invite events independent of the selected filter's label refresh.
function Broker:SetObservingInviteGroups(active)
	inviteFilterEventGate.groups = active == true
	inviteFilterEventGate.active = inviteFilterEventGate.filter or inviteFilterEventGate.groups
end

-- ========================================
-- Helper Functions
-- ========================================

local function GetAccentColor(fallbackR, fallbackG, fallbackB, fallbackA)
	if BFL.GetThemeAccentColor then
		return BFL:GetThemeAccentColor(fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1)
	end
	return fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1
end

local function GetTitleFriendCustomName(accountInfo)
	if
		not (
			accountInfo
			and BFL.IsTitleFriend
			and BFL.IsTitleFriend(accountInfo)
			and BFL.AreTitleFriendCustomNamesEnabled
			and BFL.AreTitleFriendCustomNamesEnabled()
			and BFL.GetCustomTitleFriendName
		)
	then
		return nil
	end

	local customName = BFL.GetCustomTitleFriendName(accountInfo.bnetAccountID)
	if customName and customName ~= "" and not BFL:IsSecret(customName) then
		return customName
	end
	return nil
end

local function InvalidateFriendCountsCache()
	friendCountsCache = nil
	friendCountsEventVersion = friendCountsEventVersion + 1
end

local function InvalidateBattleNetCountsCache()
	bnetCountsCache = nil
	bnetCountsHardInvalidated = true
end

local GetBNetFilterGameAccounts
local function HasNonMobileLogin(index, online, client)
	if not online then return false end
	if client ~= "BSAp" then return true end
	local _, playing = GetBNetFilterGameAccounts(index, false, { clientProgram = client, isOnline = true })
	return playing == true
end

local function CountBattleNetOnlineFriends(numTotal)
	local onlineCount = 0
	local nonMobileOnlineByAccountID = {}
	for i = 1, numTotal or 0 do
		if BNGetFriendInfo then
			local accountID, _, _, _, _, _, client, isOnline = BNGetFriendInfo(i)
			local isNonMobileOnline = HasNonMobileLogin(i, isOnline, client)
			if accountID then
				nonMobileOnlineByAccountID[accountID] = isNonMobileOnline
			end
			if isNonMobileOnline then
				onlineCount = onlineCount + 1
			end
		else
			local accountInfo = BFL.GetBNetFriendInfo and BFL.GetBNetFriendInfo(i)
			local gameInfo = accountInfo and accountInfo.gameAccountInfo
			local client = gameInfo and gameInfo.clientProgram or "App"
			local isNonMobileOnline = HasNonMobileLogin(i, gameInfo and gameInfo.isOnline, client)
			if accountInfo and accountInfo.bnetAccountID then
				nonMobileOnlineByAccountID[accountInfo.bnetAccountID] = isNonMobileOnline
			end
			if isNonMobileOnline then
				onlineCount = onlineCount + 1
			end
		end
	end
	return onlineCount, nonMobileOnlineByAccountID
end

local function ClampBattleNetOnlineCount(onlineCount, numOnline)
	onlineCount = onlineCount or 0
	numOnline = numOnline or 0
	if onlineCount > numOnline then
		return numOnline
	end
	if onlineCount < 0 then
		return 0
	end
	return onlineCount
end

local function RefreshBattleNetCountsSnapshot(numTotal, numOnline, now)
	local filteredOnline, nonMobileOnlineByAccountID = CountBattleNetOnlineFriends(numTotal)
	bnetCountsCache = {
		time = now,
		numTotal = numTotal,
		numOnline = numOnline,
		total = numTotal,
		online = filteredOnline,
		nonMobileOnlineByAccountID = nonMobileOnlineByAccountID,
	}
	bnetCountsHardInvalidated = false
	return numTotal, filteredOnline
end

local function GetBattleNetCounts(treatMobileAsOffline)
	if not BNConnected or not BNGetNumFriends then
		return 0, 0
	end

	if not (BNConnected() and (not BFL.IsBattleNetFriendsListEnabled or BFL.IsBattleNetFriendsListEnabled())) then
		return 0, 0
	end

	local numTotal, numOnline = BNGetNumFriends()
	numTotal = numTotal or 0
	numOnline = numOnline or 0

	if not treatMobileAsOffline then
		return numTotal, numOnline
	end

	local now = GetTime and GetTime() or 0
	if numTotal == 0 or numOnline == 0 then
		bnetCountsCache = {
			time = now,
			numTotal = numTotal,
			numOnline = numOnline,
			total = numTotal,
			online = 0,
		}
		bnetCountsHardInvalidated = false
		return numTotal, 0
	end

	local cacheAge = bnetCountsCache and (now - (bnetCountsCache.time or 0)) or BNET_COUNTS_SNAPSHOT_TTL + 1
	if
		not bnetCountsCache
		or bnetCountsHardInvalidated
		or bnetCountsCache.numTotal ~= numTotal
		or cacheAge > BNET_COUNTS_SNAPSHOT_TTL
	then
		return RefreshBattleNetCountsSnapshot(numTotal, numOnline, now)
	end

	bnetCountsCache.numOnline = numOnline
	bnetCountsCache.total = numTotal
	return numTotal, ClampBattleNetOnlineCount(bnetCountsCache.online, numOnline)
end

-- Account online/offline events identify the changed account; companion-app
-- transitions are excluded by the callers below. Once the initial snapshot
-- exists, update the permanently visible non-mobile count in O(1) instead of
-- re-reading every Battle.net friend.
local function ApplyBattleNetAccountStatusEvent(friendID, isOnline)
	local states = bnetCountsCache and bnetCountsCache.nonMobileOnlineByAccountID
	if bnetCountsHardInvalidated or not states or not friendID or states[friendID] == nil then
		return false
	end

	local wasOnline = states[friendID] == true
	if wasOnline ~= isOnline then
		states[friendID] = isOnline
		bnetCountsCache.online = math.max(0, (bnetCountsCache.online or 0) + (isOnline and 1 or -1))
	end
	bnetCountsCache.time = GetTime and GetTime() or bnetCountsCache.time
	return true
end

local function CopyFriendTags(friendTags)
	if (BFL.IsSecret and BFL:IsSecret(friendTags)) or type(friendTags) ~= "table"
		or (type(issecrettable) == "function" and issecrettable(friendTags))
	then
		return nil
	end
	local copy = {}
	for _, tag in ipairs(friendTags) do
		if not (BFL.IsSecret and BFL:IsSecret(tag)) then copy[#copy + 1] = tag end
	end
	return copy
end

-- Get localized string (fallback to key if L table not available)
local function L(key)
	if BFL.L and BFL.L[key] then
		return BFL.L[key]
	end
	return key
end

local function GetPreviewFriendGameInfo(friend)
	return friend and (friend.gameAccountInfo or (friend.accountInfo and friend.accountInfo.gameAccountInfo))
end

local function GetPreviewFriendClient(friend)
	local gameInfo = GetPreviewFriendGameInfo(friend)
	return (friend and friend.client) or (gameInfo and gameInfo.clientProgram) or ""
end

local function IsPreviewFriendOnline(friend, treatMobileAsOffline)
	if not friend then
		return false
	end
	if BetterFriendlistDB and IsForeverFilter(BetterFriendlistDB.quickFilter) then
		local registry = GetFilterSortRegistry()
		if registry and registry.EvaluateQuickFilter and registry.NormalizeQuickFilterId
			and registry:NormalizeQuickFilterId("forever") == "forever"
		then
			return registry:EvaluateQuickFilter("forever", friend)
		end
	end

	local client = GetPreviewFriendClient(friend)
	if treatMobileAsOffline and client == "BSAp" then
		return false
	end

	if friend.connected ~= nil then
		return friend.connected and true or false
	end

	local gameInfo = GetPreviewFriendGameInfo(friend)
	return gameInfo and gameInfo.isOnline or false
end

local function PreviewFriendPassesFilter(friend, currentFilter, isOnline)
	local client = GetPreviewFriendClient(friend)
	local wowClient = BNET_CLIENT_WOW or "WoW"

	if currentFilter == "all" or currentFilter == "online" then
		return isOnline
	elseif currentFilter == "offline" then
		return not isOnline
	elseif currentFilter == "wowonline" or currentFilter == "wow" or currentFilter == "retail" or currentFilter == "ingame" then
		local registry = GetFilterSortRegistry()
		if registry then return isOnline and registry:EvaluateQuickFilter(currentFilter, friend) end
		return isOnline and (friend.type == "wow" or client == wowClient)
	elseif currentFilter == "bnet" then
		return isOnline and friend.type == "bnet"
	elseif currentFilter == "hideafk" then
		local registry = GetFilterSortRegistry()
		if registry then return isOnline and registry:EvaluateQuickFilter(currentFilter, friend) end
		return isOnline and not (friend.isAFK or friend.isDND)
	end

	local Registry = GetFilterSortRegistry()
	if Registry and Registry.EvaluateQuickFilter then
		return Registry:EvaluateQuickFilter(currentFilter, friend)
	end

	return isOnline
end

local function GetPreviewFriendCounts(currentFilter, friends)
	local treatMobileAsOffline = BetterFriendlistDB and BetterFriendlistDB.treatMobileAsOffline
	local wowFiltered, wowTotal = 0, 0
	local bnetFiltered, bnetTotal = 0, 0

	for _, friend in ipairs(friends or (viewState.previewData and viewState.previewData.friends) or {}) do
		local isOnline = IsPreviewFriendOnline(friend, treatMobileAsOffline)
		local passes = PreviewFriendPassesFilter(friend, currentFilter or "all", isOnline)

		if friend.type == "wow" then
			wowTotal = wowTotal + 1
			if passes then
				wowFiltered = wowFiltered + 1
			end
		else
			bnetTotal = bnetTotal + 1
			if passes then
				bnetFiltered = bnetFiltered + 1
			end
		end
	end

	return wowFiltered, wowTotal, bnetFiltered, bnetTotal
end

function Broker:GetClickHint(settings)
	local action = settings and settings.brokerClickAction
	if action == "settings" then return " " .. L("BROKER_CLICK_SETTINGS") end
	if action == "friends" then return " " .. L("BROKER_CLICK_FRIENDS") end
	return L("BROKER_HINT_TOGGLE")
end

-- The first number is the filter result, which may include offline friends.
function Broker:FormatFilterCount(filter, matches, total, onlineFormat)
	local registry = GetFilterSortRegistry()
	if filter == "offline" or (registry and registry.GetCustomQuickFilterPlan and registry:GetCustomQuickFilterPlan(filter or "all")) then
		return string.format(L("BROKER_MATCHING_FRIENDS"), matches, total)
	end
	return string.format(L(onlineFormat), matches, total)
end

-- Get friend counts (online/total) for WoW and BNet
-- Respects treatMobileAsOffline setting
local function GetFriendCounts()
	local wowOnline, wowTotal = 0, 0
	local bnetOnline, bnetTotal = 0, 0
	local treatMobileAsOffline = BetterFriendlistDB and BetterFriendlistDB.treatMobileAsOffline

	-- WoW Friends (not affected by mobile setting)
	wowTotal = (BFL.GetNumWoWFriends and BFL.GetNumWoWFriends() or 0)
	wowOnline = (BFL.GetNumOnlineWoWFriends and BFL.GetNumOnlineWoWFriends() or 0)

	-- BNet Friends
	bnetTotal, bnetOnline = GetBattleNetCounts(treatMobileAsOffline)

	return wowOnline, wowTotal, bnetOnline, bnetTotal
end

-- Get filtered friend counts based on the active QuickFilter
-- Returns wowFiltered, wowTotal, bnetFiltered, bnetTotal
-- The first value is the number to display as "online/current"; never report
-- total friends as online just because the active filter is "All".
local function BuildFriendCountsCacheSignature(currentFilter)
	return table.concat({
		currentFilter or "all",
		BFL.FriendsListVersion or 0,
		BFL.FilterSortRegistryVersion or 0,
		BFL.FriendTagsVersion or 0,
		BFL.FriendTagsAssignmentVersion or 0,
		Broker.tagSearch or "",
		BFL.SettingsVersion or 0,
		BetterFriendlistDB and BetterFriendlistDB.treatMobileAsOffline and 1 or 0,
		friendCountsEventVersion or 0,
		tostring(viewState.previewData or ""),
	}, "|")
end

-- The invite filter shares the roster's identity and readability checks.
-- Capturing an identity is local and never resolves or dispatches an action.
local function GetBrokerBNetFriend(index, inviteState)
	local account = BFL.GetBNetFriendInfo and BFL.GetBNetFriendInfo(index)
	if not inviteState then return account end
	local friends = BFL:GetModule("FriendsList")
	if not friends or not friends:IsReadableInviteRecord(account)
		or BFL:IsSecret(account.battleTag) or BFL:IsSecret(account.bnetAccountID) then return end
	local game = account.gameAccountInfo
	-- An offline friend can have no focused login. Keep that contact for
	-- other groups and negative predicates without granting an invite target.
	if not BFL:IsSecret(game) and game == nil then return account, false end
	if not friends:IsReadableInviteRecord(game) or BFL:IsSecret(game.isOnline)
		or BFL:IsSecret(game.clientProgram) or BFL:IsSecret(game.gameAccountID) then return end
	if not game.isOnline then return account, false end
	return account, BFL.FriendActions.CaptureBNetAccount(account) or false
end

GetBNetFilterGameAccounts = function(friendIndex, inviteState, mobileFocus)
	local countAPI = (C_BattleNet and C_BattleNet.GetFriendNumGameAccounts) or BNGetNumFriendGameAccounts
	if type(countAPI) ~= "function" or not BFL.GetBNetFriendGameAccountInfo then
		return nil
	end
	local ok, count = pcall(countAPI, friendIndex)
	if not ok or (BFL.IsSecret and BFL:IsSecret(count))
		or type(count) ~= "number" or count < 0 or count % 1 ~= 0
	then
		return nil
	end
	local accounts = {}
	local friends = (inviteState or mobileFocus) and BFL:GetModule("FriendsList")
	for accountIndex = 1, count do
		local infoOK, info = pcall(BFL.GetBNetFriendGameAccountInfo, friendIndex, accountIndex)
		if infoOK and type(info) == "table" and (not friends or (friends:IsReadableInviteRecord(info)
			and not BFL:IsSecret(info.isOnline) and not BFL:IsSecret(info.clientProgram)
			and not BFL:IsSecret(info.gameAccountID))) then
			accounts[#accounts + 1] = info
		end
	end
	-- A partial result cannot establish that a GUID-less Retail login is
	-- unique. Keep only targets that can still be identified individually.
	if inviteState and friends and #accounts < count then
		for i = #accounts, 1, -1 do
			local guid = friends:GetReadableInviteField(accounts[i], "playerGuid")
			if type(guid) ~= "string" or guid == "" then table.remove(accounts, i) end
		end
	end
	return accounts, mobileFocus and friends and not friends:IsFocusedAccountMobileOnly(mobileFocus, accounts)
end

local function NormalizeTagSearch(value)
	local intl = BFL.IntlCompat
	return intl and intl.NormalizeForSearch and intl.NormalizeForSearch(value) or BFL:StripAccents(value)
end

local function GetBrokerTagFilter()
	local quickFilters = GetQuickFilters()
	local tags = BFL:GetModule("FriendTags")
	local query = Broker.tagSearch and tags and tags:CanDisplayTags("broker") and Broker.tagSearch or nil
	local selected = quickFilters and quickFilters.GetActiveTagFilterDefinitions
		and #quickFilters:GetActiveTagFilterDefinitions() > 0
	if not query and not selected then return nil end
	local normalized = query and NormalizeTagSearch(query)
	return function(friend)
		if selected and not quickFilters:PassesTagFilters(friend) then return false end
		if not normalized then return true end
		local text = tags:GetSearchText(friend)
		return text ~= nil and NormalizeTagSearch(text):find(normalized, 1, true) ~= nil
	end
end

local function GetCurrentFilter()
	local currentFilter = BetterFriendlistDB and BetterFriendlistDB.quickFilter or "all"
	local Registry = GetFilterSortRegistry()
	if Registry and Registry.NormalizeQuickFilterId then
		currentFilter = Registry:NormalizeQuickFilterId(currentFilter)
	end
	return currentFilter, Registry
end

local function GetFilteredFriendCounts()
	local currentFilter, Registry = GetCurrentFilter()
	local cacheSignature = BuildFriendCountsCacheSignature(currentFilter)
	local now = GetTime and GetTime() or 0
	if
		friendCountsCache
		and friendCountsCache.signature == cacheSignature
		and now - (friendCountsCache.time or 0) <= FRIEND_COUNTS_CACHE_TTL
	then
		return friendCountsCache.wowOnline,
			friendCountsCache.wowTotal,
			friendCountsCache.bnetOnline,
			friendCountsCache.bnetTotal
	end

	local resolvedFilter = Registry and Registry.ResolveQuickFilter and Registry:ResolveQuickFilter(currentFilter, true)
	local foreverFilter = IsForeverFilter(currentFilter)
	local custom = resolvedFilter and resolvedFilter.isCustom and Registry:GetCustomQuickFilterPlan(currentFilter)
	local inviteFilter = currentFilter == "invitable"
	local inviteState = inviteFilter or (Registry and Registry.QuickFilterUsesInviteState
		and Registry:QuickFilterUsesInviteState(currentFilter))
	local inviteList = inviteFilter and BFL:GetModule("FriendsList")
	local gameFilter = currentFilter == "wow" or currentFilter == "wowonline" or currentFilter == "retail" or currentFilter == "ingame"
	local useRegistryFilter = resolvedFilter and (resolvedFilter.isCustom or foreverFilter or inviteFilter or gameFilter or currentFilter == "bnet")
	local tagFilter = GetBrokerTagFilter()
	local useSimpleCounts = not useRegistryFilter and not tagFilter and (currentFilter == "all" or currentFilter == "online")
	filteredCountEventGate.active = not useSimpleCounts and not viewState.previewData
	inviteFilterEventGate.filter = inviteState and not viewState.previewData
	inviteFilterEventGate.active = inviteFilterEventGate.filter or inviteFilterEventGate.groups

	local wowFiltered, wowTotal, bnetFiltered, bnetTotal
	if viewState.previewData and viewState.previewData.friends then
		wowFiltered, wowTotal, bnetFiltered, bnetTotal = GetPreviewFriendCounts(currentFilter)
	elseif useSimpleCounts then
		wowFiltered, wowTotal, bnetFiltered, bnetTotal = GetFriendCounts()
	elseif inviteFilter and not (inviteList and inviteList.HasInviteFilterCapacity and inviteList:HasInviteFilterCapacity()) then
		-- No group slots or permissions. Only the two denominators can change.
		wowFiltered, wowTotal = 0, BFL.GetNumWoWFriends and BFL.GetNumWoWFriends() or 0
		bnetFiltered, bnetTotal = 0, 0
		if BNConnected() and (not BFL.IsBattleNetFriendsListEnabled or BFL.IsBattleNetFriendsListEnabled()) then
			bnetTotal = BNGetNumFriends() or 0
		end
	else
		local treatMobileAsOffline = BetterFriendlistDB and BetterFriendlistDB.treatMobileAsOffline
		local BNET_CLIENT_WOW_LOCAL = BNET_CLIENT_WOW or "WoW"

		wowFiltered, wowTotal = 0, 0
		bnetFiltered, bnetTotal = 0, 0

		-- WoW Friends
		local numWoWFriends = (BFL.GetNumWoWFriends and BFL.GetNumWoWFriends() or 0)
		wowTotal = numWoWFriends
		for i = 1, numWoWFriends do
			local friendInfo = BFL.GetWoWFriendInfoByIndex(i)
			if friendInfo and (not inviteFilter or friendInfo.connected) then
				local connected = friendInfo.connected
				local passes = false
				local friendForRegistry

				if useRegistryFilter or tagFilter then
					friendForRegistry = {
						type = "wow",
						index = i,
						name = friendInfo.name,
						fullName = friendInfo.name,
						guid = friendInfo.guid,
						characterName = friendInfo.name,
						connected = connected,
						level = friendInfo.level,
						className = friendInfo.className,
						area = friendInfo.area,
						realmName = friendInfo.name and select(2, BFL.SplitPlayerName(friendInfo.name)),
						note = friendInfo.notes,
						notes = friendInfo.notes,
						afk = friendInfo.afk,
						dnd = friendInfo.dnd,
					}
				end
				if useRegistryFilter then
					passes = (not gameFilter or connected) and Registry:EvaluateQuickFilter(currentFilter, friendForRegistry)
				elseif currentFilter == "all" or currentFilter == "online" then
					passes = connected
				elseif currentFilter == "offline" then
					passes = not connected
				elseif currentFilter == "wowonline" then
					passes = connected
				elseif currentFilter == "wow" then
					-- WoW friends always pass "wow" filter if online
					passes = connected
				elseif currentFilter == "bnet" then
					-- WoW friends never pass "bnet" filter
					passes = false
				elseif currentFilter == "hideafk" then
					passes = connected and not (friendInfo.afk or friendInfo.dnd)
				elseif currentFilter == "retail" then
					-- WoW friends assumed same version as player
					passes = connected
				elseif currentFilter == "ingame" then
					passes = connected
				end

				if passes and (not tagFilter or tagFilter(friendForRegistry)) then
					wowFiltered = wowFiltered + 1
				end
			end
		end

		-- BNet Friends
		if BNConnected() and (not BFL.IsBattleNetFriendsListEnabled or BFL.IsBattleNetFriendsListEnabled()) then
			local numBNetTotal, numBNetOnline = BNGetNumFriends()
			bnetTotal = numBNetTotal or 0
			-- The live status predicate is uncached. One local row suffices for
			-- the whole label, without attaching state to native account records.
			local statusRow = currentFilter == "hideafk" and Registry and { type = "bnet" }
			local nativeTags = (tagFilter or (custom and custom.usesTags))
				and BFL.AreBattleNetFriendTagsEnabled and BFL.AreBattleNetFriendTagsEnabled()

			for i = 1, bnetTotal do
				local accountInfo, identity = GetBrokerBNetFriend(i, inviteState)
				if accountInfo and (not inviteFilter or identity) then
					local gameInfo = accountInfo.gameAccountInfo or {}
					local isOnline = gameInfo.isOnline or false
					local client = gameInfo.clientProgram or "App"
					local isMobile = (client == "BSAp")

					-- An online mobile focus can coexist with an invitable WoW login.
					if treatMobileAsOffline and isMobile and not inviteFilter then
						isOnline = not useRegistryFilter and HasNonMobileLogin(i, isOnline, client)
					end

					local passes = false
					local friendForRegistry

					if inviteFilter and not tagFilter then
						-- No labels, notes or tags are needed for eligibility alone.
						friendForRegistry = {
							type = "bnet", index = i, connected = true, gameAccountInfo = gameInfo,
							bnetAccountID = accountInfo.bnetAccountID, battleTag = accountInfo.battleTag,
							friendLevel = accountInfo.friendLevel,
						}
					elseif useRegistryFilter or tagFilter then
						friendForRegistry = {
							type = "bnet",
							index = i,
							bnetAccountID = accountInfo.bnetAccountID,
							accountName = accountInfo.accountName,
							titleCustomName = GetTitleFriendCustomName(accountInfo),
							battleTag = accountInfo.battleTag,
							friendLevel = accountInfo.friendLevel,
							connected = isOnline,
							lastOnlineTime = custom and accountInfo.lastOnlineTime,
							isFavorite = custom and accountInfo.isFavorite,
							isAFK = accountInfo.isAFK,
							isDND = accountInfo.isDND,
							note = BFL.FriendNotes.GetBNetDisplayNote(accountInfo),
							customMessage = accountInfo.customMessage,
							gameAccountInfo = gameInfo,
							characterName = gameInfo.characterName,
							level = gameInfo.characterLevel,
							className = gameInfo.className,
							areaName = gameInfo.areaName,
							realmName = gameInfo.realmName,
							factionName = gameInfo.factionName,
							gameName = gameInfo.richPresence,
							numGameAccounts = accountInfo.numGameAccounts,
							friendTags = nativeTags and CopyFriendTags(accountInfo.friendTags) or nil,
						}
						-- A copied presence preset or a negated invitation check may
						-- depend on a different login than the focused one.
						local mobileFocus = useRegistryFilter and gameInfo.isOnline and isMobile and not isOnline and gameInfo
						if foreverFilter or mobileFocus
							or (custom and (custom.usesGameAccounts or inviteState) and gameInfo.isOnline) then
							local alsoPlaying
							friendForRegistry.gameAccounts, alsoPlaying = GetBNetFilterGameAccounts(i, inviteState,
								mobileFocus)
							if alsoPlaying then friendForRegistry.connected = true end
						end
					end
					if useRegistryFilter then
						friendForRegistry.bflFriendAction = identity
						passes = (not (gameFilter or currentFilter == "bnet") or friendForRegistry.connected)
							and Registry:EvaluateQuickFilter(currentFilter, friendForRegistry, gameFilter)
						-- Only read secondary logins if the focused login did not match.
						if (inviteFilter or (gameFilter and isOnline)) and not passes then
							friendForRegistry.gameAccounts = GetBNetFilterGameAccounts(i, inviteFilter)
							if friendForRegistry.gameAccounts and #friendForRegistry.gameAccounts > 0 then
								passes = Registry:EvaluateQuickFilter(currentFilter, friendForRegistry)
							end
						end
					elseif currentFilter == "all" or currentFilter == "online" then
						passes = isOnline
					elseif currentFilter == "offline" then
						passes = not isOnline
					elseif currentFilter == "wowonline" then
						passes = isOnline and (client == BNET_CLIENT_WOW_LOCAL)
					elseif currentFilter == "wow" then
						passes = isOnline and (client == BNET_CLIENT_WOW_LOCAL)
					elseif currentFilter == "bnet" then
						passes = isOnline
					elseif statusRow then
						statusRow.isAFK, statusRow.isDND = accountInfo.isAFK, accountInfo.isDND
						statusRow.gameAccountInfo = gameInfo
						passes = isOnline and Registry:EvaluateQuickFilter(currentFilter, statusRow)
					elseif currentFilter == "hideafk" then
						passes = isOnline and not (accountInfo.isAFK or accountInfo.isDND)
					elseif currentFilter == "retail" then
						passes = isOnline and (client == BNET_CLIENT_WOW_LOCAL)
						if passes and gameInfo.wowProjectID and gameInfo.wowProjectID ~= WOW_PROJECT_MAINLINE then
							passes = false
						end
					elseif currentFilter == "ingame" then
						passes = isOnline and client ~= "" and client ~= "App" and client ~= "BSAp"
					end

					if passes and (not tagFilter or tagFilter(friendForRegistry)) then
						bnetFiltered = bnetFiltered + 1
					end
				end
			end
		end
	end

	friendCountsCache = {
		signature = cacheSignature,
		time = now,
		wowOnline = wowFiltered,
		wowTotal = wowTotal,
		bnetOnline = bnetFiltered,
		bnetTotal = bnetTotal,
	}
	return wowFiltered, wowTotal, bnetFiltered, bnetTotal
end

-- ========================================
-- Broker Text Update
-- ========================================

local function FormatBrokerDisplay(wowOnline, wowTotal, bnetOnline, bnetTotal, settings)
	settings = settings or BetterFriendlistDB
	local totalOnline = wowOnline + bnetOnline
	local totalFriends = wowTotal + bnetTotal

	-- Format text based on config
	local text
	local showLabel = settings.brokerShowLabel ~= false -- Default true
	local showTotal = settings.brokerShowTotal ~= false -- Default true

	if settings.brokerShowGroups then
		local wowText = showTotal and string.format("%d/%d", wowOnline, wowTotal) or tostring(wowOnline)
		local bnetText = showTotal and string.format("%d/%d", bnetOnline, bnetTotal) or tostring(bnetOnline)

		local wowIcon = "|T939375:16:16:0:0:64:64:5:59:5:59|t"
		local bnetIcon = "|TInterface\\AddOns\\BetterFriendlist\\Icons\\filter-all:16:16:0:0|t"

		local showWoWIcon = settings.brokerShowWoWIcon ~= false
		local showBNetIcon = settings.brokerShowBNetIcon ~= false

		local wowPart = (showWoWIcon and (wowIcon .. " ") or "") .. wowText
		local bnetPart = (showBNetIcon and (bnetIcon .. " ") or "") .. bnetText

		text = string.format("%s | %s", wowPart, bnetPart)

		if showLabel then
			text = L("BROKER_LABEL_FRIENDS") .. text
		end
	else
		local countText = showTotal and string.format("%d/%d", totalOnline, totalFriends) or tostring(totalOnline)
		if showLabel then
			text = string.format(L("BROKER_LABEL_FRIENDS") .. "%s", countText)
		else
			text = countText
		end
	end

	local showIcon = settings.brokerShowIcon ~= false -- Default true
	return text, showIcon and "Interface\\AddOns\\BetterFriendlist\\Textures\\PortraitIcon.blp" or nil
end

function Broker:RenderSettingsDisplaySample(settings)
	return FormatBrokerDisplay(2, 5, 3, 8, settings)
end

function Broker:UpdateBrokerText(force)
	if not dataObject then
		return
	end

	local currentTime = GetTime()
	if not force and currentTime - lastUpdateTime < THROTTLE_INTERVAL then
		return
	end
	lastUpdateTime = currentTime

	local DB = GetDB()
	if not DB or not BetterFriendlistDB then
		return
	end

	local wowOnline, wowTotal, bnetOnline, bnetTotal = GetFilteredFriendCounts()
	dataObject.text, dataObject.icon = FormatBrokerDisplay(wowOnline, wowTotal, bnetOnline, bnetTotal)
end

function Broker:ScheduleBrokerTextUpdate(invalidateBattleNet)
	if not dataObject then return end
	-- Invalidate before the deferred pass so the label and an open tooltip can share the next result.
	InvalidateFriendCountsCache()
	pendingTextUpdate = true

	if pendingDeferredUpdate then
		if invalidateBattleNet then
			InvalidateBattleNetCountsCache()
		end
		return
	end

	if invalidateBattleNet then
		InvalidateBattleNetCountsCache()
	end

	pendingDeferredUpdate = true
	local function FlushBrokerTextUpdate()
		pendingDeferredUpdate = false
		if not pendingTextUpdate then
			return
		end
		pendingTextUpdate = false
		Broker:UpdateBrokerText(true)
	end

	if C_Timer and C_Timer.After then
		C_Timer.After(0.25, FlushBrokerTextUpdate)
	else
		FlushBrokerTextUpdate()
	end
end

local function IsBrokerTooltipObserved()
	if not (BFL.QTip and viewState.tooltip and viewState.tooltip.IsShown and viewState.tooltip:IsShown()) then
		return false
	end

	if viewState.tooltip.IsMouseOver and viewState.tooltip:IsMouseOver() then
		return true
	end
	if viewState.tooltip.bflBrokerFilterOpen and BFL.BrokerUtils.IsMenuOpen() then return true end

	local anchor = viewState.tooltip.anchorFrame
	return anchor and anchor.IsMouseOver and anchor:IsMouseOver() or false
end

-- Presence/details are only observable while the broker tooltip is hovered.
-- Coalesce its noisy Battle.net events and do no cache work at all otherwise.
function Broker:ScheduleObservedTooltipRefresh(invalidateBattleNet)
	if not IsBrokerTooltipObserved() then
		return
	end

	InvalidateFriendCountsCache()
	pendingTooltipBattleNetInvalidation = pendingTooltipBattleNetInvalidation or invalidateBattleNet
	if pendingTooltipRefresh then
		return
	end

	pendingTooltipRefresh = true
	local function FlushObservedTooltipRefresh()
		pendingTooltipRefresh = false
		if not IsBrokerTooltipObserved() then
			pendingTooltipBattleNetInvalidation = false
			return
		end

		if pendingTooltipBattleNetInvalidation then
			InvalidateBattleNetCountsCache()
			if not filteredCountEventGate.active then InvalidateFriendCountsCache() end
		end
		pendingTooltipBattleNetInvalidation = false
		Broker:RefreshTooltip()
	end

	if C_Timer and C_Timer.After then
		C_Timer.After(0.25, FlushObservedTooltipRefresh)
	else
		FlushObservedTooltipRefresh()
	end
end

-- ========================================
-- Tooltip Functions (GameTooltip fallback)
-- ========================================

-- Basic Tooltip
local function CreateBasicTooltip(gameTooltip, sample)
	gameTooltip:AddLine(L("BROKER_TITLE"), GetAccentColor(1, 0.82, 0, 1))
	gameTooltip:AddLine(" ")

	local wowOnline, wowTotal, bnetOnline, bnetTotal
	local settings = sample and sample.settings or BetterFriendlistDB
	local filter = sample and (settings.quickFilter or "all") or GetCurrentFilter()
	if sample then
		wowOnline, wowTotal, bnetOnline, bnetTotal = GetPreviewFriendCounts(filter, sample.friends)
	else
		wowOnline, wowTotal, bnetOnline, bnetTotal = GetFilteredFriendCounts()
	end

	gameTooltip:AddDoubleLine(
		L("BROKER_WOW_FRIENDS"),
		Broker:FormatFilterCount(filter, wowOnline, wowTotal, "BROKER_ONLINE_TOTAL"),
		1,
		1,
		1,
		0,
		1,
		0
	)
	gameTooltip:AddDoubleLine(
		L("BROKER_HEADER_BNET"),
		Broker:FormatFilterCount(filter, bnetOnline, bnetTotal, "BROKER_ONLINE_TOTAL"),
		1,
		1,
		1,
		0,
		0.5,
		1
	)
	gameTooltip:AddLine(" ")

	local QuickFilters = not sample and GetQuickFilters()
	local registry = sample and GetFilterSortRegistry()
	local currentFilter = registry and registry:GetQuickFilterText(filter) or filter
	if QuickFilters then
		local filterText = QuickFilters:GetFilterText()
		if filterText then
			currentFilter = filterText
		end
	end
	gameTooltip:AddDoubleLine(L("BROKER_CURRENT_FILTER"), currentFilter, 1, 1, 1, 1, 1, 0)

	if settings and settings.brokerShowHints ~= false then
		gameTooltip:AddLine(" ")
		gameTooltip:AddLine(L("BROKER_HINT_LEFT_CLICK") .. Broker:GetClickHint(settings), 0.5, 0.9, 1, 1)
		gameTooltip:AddLine(L("BROKER_TOOLTIP_FOOTER_RIGHT"), 0.5, 0.9, 1, 1)
		gameTooltip:AddLine(L("BROKER_HINT_CYCLE_FILTER_FULL"), 0.5, 0.9, 1, 1)
	end
end

function Broker:SetPreviewData(data)
	viewState.previewData = data
	InvalidateFriendCountsCache()
end

function Broker:GetTooltipScrollOffset(tt)
	local slider = tt and tt.Slider
	if not (slider and slider.IsShown and slider:IsShown() and slider.GetValue) then
		return nil
	end

	local offset = tonumber(slider:GetValue())
	return offset and offset > 0 and offset or nil
end

function Broker:RestoreTooltipScrollOffset(tt, offset)
	offset = tonumber(offset)
	local slider = tt and tt.Slider
	if
		not offset
		or offset <= 0
		or not (slider and slider.IsShown and slider:IsShown() and slider.GetMinMaxValues and slider.SetValue)
	then
		return false
	end

	local minValue, maxValue = slider:GetMinMaxValues()
	minValue = tonumber(minValue)
	maxValue = tonumber(maxValue)
	if not minValue or not maxValue or maxValue <= minValue then
		return false
	end

	slider:SetValue(math.max(minValue, math.min(offset, maxValue)))
	return true
end

-- Refresh the tooltip (re-create it) to update content
function Broker:RefreshTooltip()
	if BFL.QTip and viewState.tooltip and viewState.tooltip:IsShown() then
		if viewState.tooltip.bflBrokerFilterOpen and BFL.BrokerUtils.IsMenuOpen() then
			viewState.tooltip.bflBrokerFilterDirty = true
			return
		end
		local anchor = viewState.tooltip.anchorFrame
		local scrollOffset = self:GetTooltipScrollOffset(viewState.tooltip)

		-- Don't re-create if nobody is looking (prevents event-driven refreshes
		-- from resetting the auto-hide timer after the user moved away)
		local isOver = viewState.tooltip:IsMouseOver()
		if not isOver and anchor and anchor.IsMouseOver then
			isOver = anchor:IsMouseOver()
		end
		if not isOver then
			BFL.QTip:ReleaseTooltip(viewState.tooltip)
			viewState.tooltip = nil
			return
		end

		BFL.QTip:ReleaseTooltip(viewState.tooltip)
		viewState.tooltip = nil
		if anchor then
			viewState.tooltip = CreateLibQTipTooltip(anchor)
			self:RestoreTooltipScrollOffset(viewState.tooltip, scrollOffset)
		end
	end
end

function Broker:OnPrivacyChanged()
	if not dataObject then return end
	InvalidateFriendCountsCache()
	self:ScheduleBrokerTextUpdate()
	if viewState.detailTooltip then
		BFL.BrokerUtils.HideBrokerDetailTooltip(viewState.detailTooltip)
		viewState.detailTooltip = nil
	end
	if BFL.QTip and viewState.tooltip then
		BFL.QTip:ReleaseTooltip(viewState.tooltip)
		viewState.tooltip = nil
	end
	if StaticPopup_Hide then StaticPopup_Hide("BFL_BROKER_TAG_SEARCH") end
end

-- ========================================
-- Broker Detail Tooltip
-- ========================================

-- Release detail tooltip on mouse leave
local function ReleaseDetailTooltip()
	BFL.BrokerUtils.HideBrokerDetailTooltip(viewState.detailTooltip)
	viewState.detailTooltip = nil
end

-- ========================================
-- Click Handlers (Data Broker)
-- ========================================

function Broker:OnClick(clickedFrame, button)
	-- Safety: Don't process clicks in combat
	if InCombatLockdown() then
		return
	end

	local DB = GetDB()
	if not DB or not BetterFriendlistDB then
		return
	end

	local action = "none"
	if button == "LeftButton" then
		action = BetterFriendlistDB.brokerClickAction or "toggle"
	elseif button == "RightButton" then
		action = BetterFriendlistDB.brokerRightClickAction or "settings"
	elseif button == "MiddleButton" then
		action = "cycle_filter"
	end

	if action == "toggle" then
		if _G.ToggleBetterFriendsFrame then
			_G.ToggleBetterFriendsFrame(1)
		elseif BetterFriendsFrame then
			BetterFriendsFrame:Show()
		end
	elseif action == "friends" then
		if BFL.ShowBlizzardFriendsFrame then
			BFL.ShowBlizzardFriendsFrame()
		elseif BFL.OriginalToggleFriendsFrame then
			BFL.OriginalToggleFriendsFrame(1)
		else
			ToggleFriendsFrame(1)
		end
	elseif action == "settings" then
		-- Ensure the friendlist is open first (never close it)
		if BetterFriendsFrame and not BetterFriendsFrame:IsShown() then
			if _G.ShowBetterFriendsFrame then
				_G.ShowBetterFriendsFrame()
			else
				BetterFriendsFrame:Show()
			end
		end
		local Settings = BFL:GetModule("Settings")
		if Settings then
			if BetterFriendlistSettingsFrame and BetterFriendlistSettingsFrame:IsShown() then
				Settings:Hide()
			else
				Settings:Show()
				if Settings.SelectCategory then
					Settings:SelectCategory(5) -- Data Broker tab
				end
			end
		end
	elseif action == "bnet" then
		if _G.ToggleBetterFriendsFrame then
			_G.ToggleBetterFriendsFrame(1)
		elseif BetterFriendsFrame then
			BetterFriendsFrame:Show()
		end
	elseif action == "cycle_filter" then
		local Registry = GetFilterSortRegistry()
		local currentFilter = BetterFriendlistDB.quickFilter or "all"
		local nextFilter = Registry and Registry.NormalizeQuickFilterId and Registry:NormalizeQuickFilterId(currentFilter)
			or currentFilter

		if nextFilter == currentFilter then
			local filters = Registry and Registry.GetVisibleQuickFilters and Registry:GetVisibleQuickFilters() or {}
			nextFilter = filters[1] and filters[1].id or (Registry and Registry.FALLBACK_FILTER) or "all"
			for index, filter in ipairs(filters) do
				if filter.id == currentFilter then
					nextFilter = filters[(index % #filters) + 1].id
					break
				end
			end
		end

		if BetterFriendsFrame_SetQuickFilter then
			BetterFriendsFrame_SetQuickFilter(nextFilter)
		else
			if BetterFriendlistDB then
				BetterFriendlistDB.quickFilter = nextFilter
			end
			self:ScheduleBrokerTextUpdate()
		end

		BFL:ForceRefreshFriendsList()

		if BFL.QTip and viewState.tooltip then
			BFL.QTip:ReleaseTooltip(viewState.tooltip)
			viewState.tooltip = nil
		end

		-- Another interaction can load QTip before the first broker hover.
		if CreateLibQTipTooltip and BFL.QTip and dataObject and dataObject.OnEnter and clickedFrame then
			viewState.tooltip = CreateLibQTipTooltip(clickedFrame)
		end
	end
end

-- ========================================
-- Public API
-- ========================================

-- Resolve the renderer on first use while keeping broker events and data available at login.
local TooltipSources = function()
	local utils = BFL.BrokerUtils
	local FOOTER_HEIGHT, FOOTER_HEIGHT_NO_HINTS, MAX_TOOLTIP_HEIGHT = 160, 65, 690
	return utils.AddNameToEditBox, utils.AddTooltipSeparator, utils.ApplyBrokerFooterSeparatorStyle, utils.ApplyElvUISkin, utils.C,
		utils.ClassColorText, CopyFriendTags, CreateBasicTooltip, FOOTER_HEIGHT, FOOTER_HEIGHT_NO_HINTS,
		FormatBrokerDisplay, GetAccentColor, GetBNetFilterGameAccounts, GetBrokerTagFilter, GetDB,
		utils.GetFactionIcon, GetFilterSortRegistry, GetFilteredFriendCounts, GetPreviewFriendCounts,
		GetQuickFilters, utils.GetStatusIcon, GetTitleFriendCustomName, IsForeverFilter, IsPreviewFriendOnline, L,
		MAX_TOOLTIP_HEIGHT, ReleaseDetailTooltip, utils.RemoveElvUISkin, brokerTooltipEventGate,
		tooltipKey, GetBrokerBNetFriend
end
local function EnsureTooltipRenderer()
	if not CreateLibQTipTooltip and BFL:LoadInteractions() then
		CreateLibQTipTooltip, CreateAdvancedTooltip = BFL.InstallBrokerTooltip(Broker, viewState, TooltipSources)
		TooltipSources = nil
	end
	return CreateLibQTipTooltip ~= nil
end

function Broker:RenderSettingsSample(parent, sample)
	if EnsureTooltipRenderer() then return self:RenderTooltipSample(parent, sample) end
end

local function StartBroker(self)
	if not BetterFriendlistDB.brokerEnabled or not GetDB() then
		return
	end

	local LDB = LibStub and type(LibStub.GetLibrary) == "function" and LibStub:GetLibrary("LibDataBroker-1.1", true)
	if type(LDB) ~= "table" or type(LDB.NewDataObject) ~= "function" then
		return
	end

	-- Create Data Broker object
	local dataObjectDef = {
		type = "data source",
		text = "Friends: 0/0",
		icon = "Interface\\AddOns\\BetterFriendlist\\Textures\\PortraitIcon.blp",
		label = L("BROKER_TITLE"),

		OnClick = function(clickedFrame, button)
			Broker:OnClick(clickedFrame, button)
		end,
	}

	-- Define Tooltip Handlers based on LibQTip availability
	if BFL:AreInteractionsAvailable() then
		dataObjectDef.OnEnter = function(anchorFrame)
			if not EnsureTooltipRenderer() then return end
			if viewState.tooltip and viewState.tooltip.IsShown and viewState.tooltip:IsShown() and viewState.tooltip.anchorFrame == anchorFrame then
				return
			end
			InvalidateFriendCountsCache()
			InvalidateBattleNetCountsCache()
			viewState.tooltip = CreateLibQTipTooltip(anchorFrame)
		end
	else
		dataObjectDef.OnTooltipShow = function(gameTooltip)
			if gameTooltip and gameTooltip.AddLine then
				InvalidateFriendCountsCache()
				InvalidateBattleNetCountsCache()
				if BetterFriendlistDB.brokerTooltipMode == "advanced" and EnsureTooltipRenderer() then
					CreateAdvancedTooltip(gameTooltip)
				else
					CreateBasicTooltip(gameTooltip)
				end
			end
		end
	end

	dataObject = LDB:NewDataObject("BetterFriendlist", dataObjectDef)

	if dataObject then
		self:RegisterEvents()
		self:UpdateBrokerText()
	end
end

local function Noop() end

function Broker:Initialize()
	if dataObject or BFL.modulesInitialized or not BetterFriendlistDB then return end

	-- Activation only changes on reload. Drop the startup code after this session's decision.
	StartBroker(self)
	self.Initialize = Noop
	self.RegisterEvents = Noop
	if dataObject then return end

	-- Other modules can still request updates. Settings and tooltips only need sample data.
	self.OnClick = Noop
	self.UpdateBrokerText = Noop
	self.ScheduleBrokerTextUpdate = Noop
	self.ScheduleObservedTooltipRefresh = Noop
	self.RefreshTooltip = Noop
	self.OnPrivacyChanged = Noop
	GetFilteredFriendCounts = function()
		local filter = GetCurrentFilter()
		return GetPreviewFriendCounts(filter)
	end
end

function Broker:RegisterEvents()
	if not BetterFriendlistDB.brokerEnabled then
		return
	end

	if not dataObject then
		return
	end

	BFL:RegisterEventCallback("BN_FRIEND_ACCOUNT_ONLINE", function(friendID, isCompanionApp)
		if BetterFriendlistDB.treatMobileAsOffline then
			if not isCompanionApp then
				Broker:ScheduleBrokerTextUpdate(not ApplyBattleNetAccountStatusEvent(friendID, true))
			end
		else
			Broker:ScheduleBrokerTextUpdate(false)
		end
	end)

	BFL:RegisterEventCallback("BN_FRIEND_ACCOUNT_OFFLINE", function(friendID, isCompanionApp)
		if BetterFriendlistDB.treatMobileAsOffline then
			if not isCompanionApp then
				Broker:ScheduleBrokerTextUpdate(not ApplyBattleNetAccountStatusEvent(friendID, false))
			end
		else
			Broker:ScheduleBrokerTextUpdate(false)
		end
	end)

	BFL:RegisterEventCallback("BN_FRIEND_LIST_SIZE_CHANGED", function(...)
		Broker:ScheduleBrokerTextUpdate(true)
	end)

	BFL:RegisterEventCallback("FRIENDLIST_UPDATE", function(...)
		Broker:ScheduleBrokerTextUpdate(false)
	end)

	pcall(function()
		BFL:RegisterEventCallback("LEGACY_FRIEND_SYSTEM_STATUS_UPDATED", function(...)
			Broker:ScheduleBrokerTextUpdate(false)
		end)
	end)

	BFL:RegisterEventCallback("BN_CONNECTED", function(...)
		Broker:ScheduleBrokerTextUpdate(true)
	end)

	BFL:RegisterEventCallback("BN_DISCONNECTED", function(...)
		Broker:ScheduleBrokerTextUpdate(true)
	end)

	-- An online friend can switch games or status without signing in or out.
	local function RefreshFilteredCount()
		Broker:ScheduleBrokerTextUpdate()
	end
	BFL:RegisterEventCallback("BN_FRIEND_INFO_CHANGED", RefreshFilteredCount, nil, filteredCountEventGate)
	BFL:RegisterEventCallback("BN_INFO_CHANGED", RefreshFilteredCount, nil, filteredCountEventGate)

	if BFL.IsMainline then
		local function RefreshInviteFilter()
			if inviteFilterEventGate.filter then Broker:ScheduleBrokerTextUpdate() end
			Broker:ScheduleObservedTooltipRefresh()
		end
		BFL:RegisterEventCallback("GROUP_ROSTER_UPDATE", RefreshInviteFilter, nil, inviteFilterEventGate)
		BFL:RegisterEventCallback("PARTY_LEADER_CHANGED", RefreshInviteFilter, nil, inviteFilterEventGate)
		BFL:RegisterEventCallback("SOCIAL_QUEUE_UPDATE", RefreshInviteFilter, nil, inviteFilterEventGate)
		BFL:RegisterEventCallback("LFG_UPDATE", RefreshInviteFilter, nil, inviteFilterEventGate)
		BFL:RegisterEventCallback("LFG_LIST_APPLICATION_STATUS_UPDATED", RefreshInviteFilter, nil, inviteFilterEventGate)
		BFL:RegisterEventCallback("UPDATE_BATTLEFIELD_STATUS", RefreshInviteFilter, nil, inviteFilterEventGate)
		if not BFL.IsForever and C_QuestSession and C_QuestSession.Exists then
			BFL:RegisterEventCallback("QUEST_SESSION_CREATED", RefreshInviteFilter, nil, inviteFilterEventGate)
			BFL:RegisterEventCallback("QUEST_SESSION_DESTROYED", RefreshInviteFilter, nil, inviteFilterEventGate)
			BFL:RegisterEventCallback("QUEST_SESSION_JOINED", RefreshInviteFilter, nil, inviteFilterEventGate)
			BFL:RegisterEventCallback("QUEST_SESSION_LEFT", RefreshInviteFilter, nil, inviteFilterEventGate)
		end
	end

	local function RegisterObservedTooltipEvent(event, invalidateBattleNet)
		BFL:RegisterEventCallback(event, function()
			Broker:ScheduleObservedTooltipRefresh(invalidateBattleNet)
		end, nil, brokerTooltipEventGate)
	end

	RegisterObservedTooltipEvent("BN_FRIEND_ACCOUNT_ONLINE", true)
	RegisterObservedTooltipEvent("BN_FRIEND_ACCOUNT_OFFLINE", true)
	RegisterObservedTooltipEvent("BN_FRIEND_INFO_CHANGED", true)
	RegisterObservedTooltipEvent("BN_INFO_CHANGED", true)
	RegisterObservedTooltipEvent("BATTLE_NET_TITLE_FRIEND_CUSTOM_NAME_ENABLED_STATUS_UPDATED", false)
	RegisterObservedTooltipEvent("BN_FRIEND_LIST_SIZE_CHANGED", true)
	RegisterObservedTooltipEvent("FRIENDLIST_UPDATE", false)
	RegisterObservedTooltipEvent("LEGACY_FRIEND_SYSTEM_STATUS_UPDATED", false)
	RegisterObservedTooltipEvent("BN_CONNECTED", true)
	RegisterObservedTooltipEvent("BN_DISCONNECTED", true)
end

-- ========================================
-- Slash Command Support
-- ========================================

function Broker:ToggleEnabled()
	if not BetterFriendlistDB then
		return
	end

	BetterFriendlistDB.brokerEnabled = not BetterFriendlistDB.brokerEnabled

	local message
	if BetterFriendlistDB.brokerEnabled then
		message = "|cff00ff00BetterFriendlist:|r Data Broker |cff00ff00ENABLED|r - /reload to apply"
	else
		message = "|cff00ff00BetterFriendlist:|r Data Broker |cffff0000DISABLED|r - /reload to apply"
	end
	if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		DEFAULT_CHAT_FRAME:AddMessage(message)
	end
end

-- Export module
BFL.Broker = Broker
return Broker
