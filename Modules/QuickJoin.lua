--[[
	QuickJoin Module
	
	Provides Social Queue functionality for joining friends' groups.
	Based on Blizzard's QuickJoin system (Interface/AddOns/Blizzard_QuickJoin).
	
	Features:
	- List all available groups from friends (C_SocialQueue.GetAllGroups)
	- Display activity type, member count, roles needed
	- Request to join groups (C_SocialQueue.RequestToJoin)
	- Quick Join Toast Button (minimap notification)
	- Auto-update on SOCIAL_QUEUE_UPDATE event
	
	Public API:
	- QuickJoin:Initialize()
	- QuickJoin:Update()
	- QuickJoin:GetAvailableGroups()
	- QuickJoin:RequestToJoin(guid, tank, healer, damage)
	- QuickJoin:GetGroupInfo(guid)
	
	NOTE: QuickJoin/Social Queue is Retail-only. This module is disabled in Classic.
]]

local addonName, BFL = ...
local L = BFL.L

local function AddChatMessage(message)
	if DEFAULT_CHAT_FRAME and message then
		DEFAULT_CHAT_FRAME:AddMessage(message)
	end
end

-- Create Module
local QuickJoin = {}
BFL:RegisterModule("QuickJoin", QuickJoin)

-- Classic Guard: QuickJoin/Social Queue doesn't exist in Classic
local function IsSocialQueueSupported()
	if BFL.IsSocialQueueSupported then
		return BFL.IsSocialQueueSupported()
	end
	return BFL.IsRetail and C_SocialQueue ~= nil
end

local function IsSocialQueueEnabled()
	if BFL.IsSocialQueueEnabled then
		return BFL.IsSocialQueueEnabled()
	end
	return IsSocialQueueSupported()
end

local function RefreshQuickJoinAvailability()
	BFL.HasQuickJoin = IsSocialQueueSupported()
	return BFL.HasQuickJoin
end

local function IsModernSocialUIActive()
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	return FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() or false
end

BFL.HasQuickJoin = RefreshQuickJoinAvailability()

-- Constants
local MAX_DISPLAYED_MEMBERS = 8 -- Maximum members shown in group list
local TOAST_DURATION = 8.0 -- Toast button display duration

-- Module State
QuickJoin.initialized = false
QuickJoin.availableGroups = {} -- List of available group GUIDs
QuickJoin.groupCache = {} -- Cached group information
QuickJoin.activityInfoCache = {} -- Persistent cache: lfgListID -> {activityName, activityIcon, isEJIcon}
QuickJoin.lastUpdate = 0 -- Timestamp of last update
QuickJoin.updateQueued = false -- Pending update flag
QuickJoin.config = nil -- Social Queue Config (from C_SocialQueue.GetConfig)
QuickJoin.mockGroups = {} -- Mock groups for testing (added to real groups)
QuickJoin.mockGroupsVersion = 0
QuickJoin.selectedGUID = nil -- Currently selected group GUID
QuickJoin.selectedButtons = {} -- Track button selection states
QuickJoin.relationshipCache = {} -- Short-lived cache for relationship lookups
QuickJoin.mockMemberByGuid = {} -- Fast lookup for mock member GUIDs
QuickJoin.entriesCache = nil -- Cached QuickJoinEntry list
QuickJoin.entriesCacheVersion = nil
QuickJoin.groupPriorityCache = {} -- Per-update sort priority cache
QuickJoin.groupSortOrderCache = {} -- Per-update stable sort order cache

-- Dirty flag: Set when data changes while frame is hidden
local needsRenderOnShow = false
local needsRefreshOnShow = false
local updateTimer = nil
local RELATIONSHIP_CACHE_TTL = 0.5

local function GetOpaqueIdCachePart(id)
	if id == nil then
		return ""
	end
	return tostring(id)
end

local function GetRelationshipCacheKey(guid, missingNameFallback, clubId)
	-- Fast path: most calls have no clubId/fallback (avoids all concat/tostring)
	if not clubId and not missingNameFallback then
		return guid
	end
	-- Slow path: build composite key only when needed
	return guid
		.. "|"
		.. GetOpaqueIdCachePart(clubId)
		.. "|"
		.. (missingNameFallback and tostring(missingNameFallback) or "")
end

local function TryGetCachedRelationship(guid, missingNameFallback, clubId)
	if not guid then
		return nil
	end
	local entry = QuickJoin.relationshipCache[GetRelationshipCacheKey(guid, missingNameFallback, clubId)]
	if entry and entry.expires and entry.expires > GetTime() then
		return entry
	end
	return nil
end

local function CacheAndReturnRelationship(guid, missingNameFallback, clubId, name, color, relationship, playerLink)
	if guid then
		local cacheKey = GetRelationshipCacheKey(guid, missingNameFallback, clubId)
		local entry = QuickJoin.relationshipCache[cacheKey]
		if not entry then
			entry = {}
			QuickJoin.relationshipCache[cacheKey] = entry
		end
		-- Overwrite ALL fields to prevent stale data
		entry.name = name
		entry.color = color
		entry.relationship = relationship
		entry.playerLink = playerLink
		entry.expires = GetTime() + RELATIONSHIP_CACHE_TTL
	end
	return name, color, relationship, playerLink
end

local function GetCensoredLFGGroupName()
	local text = CENSORED_LFG_GROUP_NAME or "Censored Group"
	if RED_FONT_COLOR and RED_FONT_COLOR.WrapTextInColorCode then
		return RED_FONT_COLOR:WrapTextInColorCode(text)
	end
	return text
end

local function GetCensoredLFGGroupRevealText()
	local showText = CENSORED_LFG_GROUP_SHOW or SHOW or "Show"
	if NORMAL_FONT_COLOR and NORMAL_FONT_COLOR.WrapTextInColorCode then
		showText = NORMAL_FONT_COLOR:WrapTextInColorCode(showText)
	end
	return string.format("%s %s", GetCensoredLFGGroupName(), showText)
end

local function CanRevealCensoredLFGSearchResult(lfgListID)
	return lfgListID ~= nil and C_LFGList and C_LFGList.RevealCensoredSearchResult ~= nil
end

local GetLFGListIDFromGroupInfo

local function CanRevealCensoredLFGGroup(groupInfo)
	if not groupInfo or not groupInfo.lfgListCensored then
		return false
	end
	if groupInfo.canRevealCensoredLFG then
		return true
	end
	return CanRevealCensoredLFGSearchResult(GetLFGListIDFromGroupInfo(groupInfo))
end

GetLFGListIDFromGroupInfo = function(groupInfo)
	if not groupInfo then
		return nil
	end
	if groupInfo.lfgListID then
		return groupInfo.lfgListID
	end

	local lfgListInfo = groupInfo.lfgListInfo
	local queueData = lfgListInfo and lfgListInfo.queueData
	if queueData and queueData.lfgListID then
		return queueData.lfgListID
	end

	local queues = groupInfo.queues
	if queues then
		for _, queue in ipairs(queues) do
			queueData = queue and queue.queueData
			if queueData and queueData.lfgListID then
				return queueData.lfgListID
			end
		end
	end

	return nil
end

--[[
	Helper: GetFriendInfoByGUID
	C_FriendList.GetFriendInfoByGUID() does NOT exist in WoW 11.2!
	We need to iterate through all friends and match by GUID.
]]
local function GetFriendInfoByGUID(guid)
	if not guid then
		return nil
	end

	local numFriends = (BFL.GetNumWoWFriends and BFL.GetNumWoWFriends() or 0)
	for i = 1, numFriends do
		local friendInfo = BFL.GetWoWFriendInfoByIndex(i)
		if friendInfo and friendInfo.guid == guid then
			return friendInfo
		end
	end

	return nil
end

local function GetSafePlayerInfoByGUID(guid)
	if (BFL.IsSecret and BFL:IsSecret(guid)) or guid == nil or type(GetPlayerInfoByGUID) ~= "function" then
		return nil, nil, nil
	end

	local ok, name, realmName, level = pcall(function()
		return select(6, GetPlayerInfoByGUID(guid))
	end)
	if not ok then
		return nil, nil, nil
	end

	if BFL.IsSecret and BFL:IsSecret(name) then
		name = nil
	elseif type(name) ~= "string" or name == "" then
		name = nil
	end
	if BFL.IsSecret and BFL:IsSecret(realmName) then
		realmName = nil
	elseif type(realmName) ~= "string" then
		realmName = nil
	end
	if BFL.IsSecret and BFL:IsSecret(level) then
		level = nil
	elseif type(level) ~= "number" or level <= 0 then
		level = nil
	end

	return name, realmName, level
end

local function FormatQuickJoinLevel(level)
	if type(level) ~= "number" or level <= 0 then
		return nil
	end
	local ok, text = pcall(string.format, (L and L.LEVEL_FORMAT) or "Lvl %d", level)
	return ok and text or tostring(level)
end

QuickJoin.GetSafePlayerInfoByGUID = GetSafePlayerInfoByGUID
QuickJoin.FormatPlayerLevel = FormatQuickJoinLevel

--[[
	Blizzard's SocialQueueUtil_GetRelationshipInfo (1:1 copy from SocialQueue.lua)
	Returns: name, colorCode, relationshipType, playerLink
	
	Extended to support Mock Groups:
	- Mock group member GUIDs are checked against QuickJoin.mockGroups
	- Returns green color for mock members to distinguish them from real players
]]
function BetterFriendlist_GetRelationshipInfo(guid, missingNameFallback, clubId)
	local cached = TryGetCachedRelationship(guid, missingNameFallback, clubId)
	if cached then
		return cached.name, cached.color, cached.relationship, cached.playerLink
	end
	-- 1. Check if this is a mock group member first (BetterFriendlist-specific)
	if QuickJoin and QuickJoin.mockMemberByGuid and guid then
		local member = QuickJoin.mockMemberByGuid[guid]
		if member then
			local name = member.name or member.memberName or "MockPlayer"
			local mockColor = "|cff00ff00" -- Green for mock members
			return CacheAndReturnRelationship(guid, missingNameFallback, clubId, name, mockColor, "mock", nil)
		end
	end

	-- 2. Check BattleNet friend (like Blizzard)
	local accountInfo = C_BattleNet.GetAccountInfoByGUID(guid)
	if accountInfo then
		-- [STREAMER MODE CHECK]
		if BFL.StreamerMode and BFL.StreamerMode:IsActive() then
			local FL = BFL:GetModule("FriendsList")
			if FL then
				local friendObj = {
					type = "bnet",
					name = accountInfo.accountName,
					accountName = accountInfo.accountName,
					battleTag = accountInfo.battleTag,
					note = BFL.FriendNotes.GetBNetDisplayNote(accountInfo),
					uid = guid,
				}
				local safeName = FL:GetDisplayName(friendObj)
				-- Return masked name, default color, type, and NO LINK (to prevent leaking real ID in link)
				return CacheAndReturnRelationship(
					guid,
					missingNameFallback,
					clubId,
					safeName,
					FRIENDS_BNET_NAME_COLOR_CODE,
					"bnfriend",
					nil
				)
			end
		end

		local accountName = BFL:GetSafeAccountName(accountInfo.accountName, accountInfo.battleTag)
		local playerLink = GetBNPlayerLink(accountName, accountName, accountInfo.bnetAccountID, 0, 0, 0)
		return CacheAndReturnRelationship(
			guid,
			missingNameFallback,
			clubId,
			accountName,
			FRIENDS_BNET_NAME_COLOR_CODE,
			"bnfriend",
			playerLink
		)
	end

	-- 3. CRITICAL FIX: GetPlayerInfoByGUID fallback (like Blizzard's SocialQueueUtil_GetRelationshipInfo)
	-- This fixes "Unknown" name display for players without direct relationship
	local name, normalizedRealmName = GetSafePlayerInfoByGUID(guid)

	-- [STREAMER MODE CHECK FOR WOW FRIENDS]
	if BFL.StreamerMode and BFL.StreamerMode:IsActive() and BFL.IsWoWFriend(guid) then
		local FL = BFL:GetModule("FriendsList")
		local friendInfo = GetFriendInfoByGUID(guid) -- Use local helper (reliable)

		if FL and friendInfo then
			local friendObj = {
				type = "wow",
				name = friendInfo.name,
				note = friendInfo.notes,
				uid = guid,
			}
			local safeName = FL:GetDisplayName(friendObj)
			return CacheAndReturnRelationship(
				guid,
				missingNameFallback,
				clubId,
				safeName,
				FRIENDS_WOW_NAME_COLOR_CODE,
				"wowfriend",
				nil
			)
		end
	end

	name = name or missingNameFallback

	local hasName = name ~= nil
	if not hasName then
		name = ""
	else
		name = BFL.FormatPlayerDisplayName(name, normalizedRealmName) or name
	end

	local linkName = name
	if hasName and BFL.AreRegionalUniqueNamesEnabled() then
		linkName = BFL.ReplaceSurnameSeparatorWithLinkSeparator(name) or name
	end
	local playerLink

	if hasName then
		playerLink = GetPlayerLink(linkName, name)
	end

	-- 4. Check WoW friend (with already determined name)
	if BFL.IsWoWFriend(guid) then
		return CacheAndReturnRelationship(
			guid,
			missingNameFallback,
			clubId,
			name,
			FRIENDS_WOW_NAME_COLOR_CODE,
			"wowfriend",
			playerLink
		)
	end

	-- 5. Check guild member (with already determined name)
	if IsGuildMember(guid) then
		return CacheAndReturnRelationship(
			guid,
			missingNameFallback,
			clubId,
			name,
			RGBTableToColorCode(ChatTypeInfo.GUILD),
			"guild",
			playerLink
		)
	end

	-- 6. Check club/community (with already determined name) - FIX: Don't use GetMemberInfoForSelf!
	local clubInfo = clubId and C_Club.GetClubInfo(clubId) or nil
	if clubInfo then
		return CacheAndReturnRelationship(
			guid,
			missingNameFallback,
			clubId,
			name,
			FRIENDS_WOW_NAME_COLOR_CODE,
			"club",
			playerLink
		)
	end

	-- 7. Final fallback (name is already set by GetPlayerInfoByGUID)
	return CacheAndReturnRelationship(
		guid,
		missingNameFallback,
		clubId,
		name,
		FRIENDS_WOW_NAME_COLOR_CODE,
		nil,
		playerLink
	)
end

--[[
	Blizzard's SocialQueueUtil_SortGroupMembers (1:1 copy from SocialQueue.lua)
	Sorts group members by relationship priority: BNet > WoW Friend > Guild > Club > Unknown
	This ensures the most relevant member (usually leader/friend) appears first
]]
local relationshipPriorityOrdering = {
	["bnfriend"] = 1,
	["wowfriend"] = 2,
	["guild"] = 3,
	["club"] = 4,
}

-- Static sort state (avoids closure allocation per sort call)
local sortMemberInfoCache = {}

local function GetSortMemberInfo(member)
	local guid = member and member.guid
	if guid and sortMemberInfoCache[guid] then
		return sortMemberInfoCache[guid][1], sortMemberInfoCache[guid][2]
	end
	local name, _, relationship = BetterFriendlist_GetRelationshipInfo(guid, nil, member and member.clubId)
	if guid then
		-- PERF: Reuse existing cache entry table if present (avoids allocation on re-population)
		local existing = sortMemberInfoCache[guid]
		if existing then
			existing[1] = name or ""
			existing[2] = relationship
		else
			sortMemberInfoCache[guid] = { name or "", relationship }
		end
	end
	return name or "", relationship
end

local function MemberSortComparator(lhs, rhs)
	local lhsName, lhsRelationship = GetSortMemberInfo(lhs)
	local rhsName, rhsRelationship = GetSortMemberInfo(rhs)

	-- Sort by relationship priority first (lower = higher priority)
	if lhsRelationship ~= rhsRelationship then
		local lhsPriority = lhsRelationship and relationshipPriorityOrdering[lhsRelationship] or 10
		local rhsPriority = rhsRelationship and relationshipPriorityOrdering[rhsRelationship] or 10
		return lhsPriority < rhsPriority
	end

	-- Same relationship type: sort alphabetically by name
	return strcmputf8i(lhsName or "", rhsName or "") < 0
end

local function BetterFriendlist_SortGroupMembers(members)
	if not members then
		return members
	end
	-- Wipe cache completely before each sort to prevent stale data
	wipe(sortMemberInfoCache)
	table.sort(members, MemberSortComparator)
	return members
end

--[[
	Blizzard's SocialQueueUtil_HasRelationshipWithLeader (1:1 copy from SocialQueue.lua)
	Checks if the player has a relationship with the group leader
	Used for auto-accept logic in tooltips
]]
local function BetterFriendlist_HasRelationshipWithLeader(partyGuid)
	if not IsSocialQueueEnabled() or not (C_SocialQueue and C_SocialQueue.GetGroupInfo) then
		return false
	end
	local leaderGuid = select(8, C_SocialQueue.GetGroupInfo(partyGuid))
	if leaderGuid then
		local _, _, relationship = BetterFriendlist_GetRelationshipInfo(leaderGuid)
		return relationship ~= nil
	end
	return false
end

local function IsMockGroup(groupGUID, groupInfo)
	return (groupInfo and groupInfo._isMock == true)
		or (groupGUID ~= nil and QuickJoin.mockGroups[groupGUID] ~= nil)
end

function QuickJoin:IsCombinedPreviewActive()
	local PreviewMode = BFL:GetModule("PreviewMode")
	if not PreviewMode then
		return false
	end
	if PreviewMode.IsComponentEnabled then
		return PreviewMode:IsComponentEnabled("quick_join")
	end
	return PreviewMode.enabled == true
end

function QuickJoin:MarkMockGroupsChanged()
	self.mockGroupsVersion = self.mockGroupsVersion + 1
	self.previewPreparedMockVersion = nil
	self.previewRenderedMockVersion = nil
end

function QuickJoin:IsMockGroup(groupGUID, groupInfo)
	return IsMockGroup(groupGUID, groupInfo)
end

local function GetLeaderGUIDFromMembers(members)
	if not members or #members == 0 then
		return nil
	end

	local firstGUID
	for _, member in ipairs(members) do
		local guid = member and member.guid
		if guid and not firstGUID then
			firstGUID = guid
		end
		if guid and member and member.isLeader then
			return guid
		end
	end

	return firstGUID
end

local function GetPriorityFromRelationship(relationship)
	if relationship == "bnfriend" then
		return 1000
	elseif relationship == "wowfriend" then
		return 500
	elseif relationship == "guild" then
		return 100
	end

	return nil
end

--[[
	Helper: PopulateGroupMemberDetails
	Populates leaderName, leaderColor, and otherFriends from the members list.
	Shared logic for both Real and Mock groups.
]]
local function PopulateGroupMemberDetails(info)
	if not info.members then
		return
	end

	-- Recalculate numMembers from actual member list if not set
	if not info.numMembers or info.numMembers == 0 then
		info.numMembers = #info.members
	end

	-- PERF: Reuse existing otherFriends table if present (mock groups), lazy-create otherwise
	if info.otherFriends then
		wipe(info.otherFriends)
	end

	if info.members and #info.members > 0 then
		for i, member in ipairs(info.members) do
			if member.guid then
				local name, color, relationship, playerLink =
					BetterFriendlist_GetRelationshipInfo(member.guid, nil, member.clubId)

				-- Store details for context menu
				member.name = name
				member.playerLink = playerLink

				-- Check if this member is the leader
				local isLeader = (info.leaderGUID and member.guid == info.leaderGUID)

				-- Fallback: If no leaderGUID available, assume first member is leader (legacy behavior)
				if not info.leaderGUID and i == 1 then
					isLeader = true
				end

				if isLeader then
					info.leaderGUID = info.leaderGUID or member.guid
					info.leaderRelationship = relationship
					info.leaderPriority = GetPriorityFromRelationship(relationship) or 0
					if name and name ~= "" then
						-- Always use the resolved name for the leader if found in members list
						-- This ensures we use BNet/Friend name instead of Character name
						info.leaderName = name
						info.leaderColor = color -- Store color for leader
					end
				else
					-- Check if this member is someone the player knows (friend, guild, community, or mock)
					if relationship == "bnfriend" or relationship == "wowfriend" or relationship == "guild"
						or relationship == "club" or relationship == "mock" then
						if name and name ~= "" then
							-- Store colored name (lazy-create otherFriends table on first use)
							local coloredName = (color or "|cffffffff") .. name .. "|r"
							-- Append community name for club members (subtle gray)
							if relationship == "club" and member.clubId then
								local clubInfo = C_Club.GetClubInfo(member.clubId)
								-- 12.0.0+: clubInfo.name may be a secret value.
								-- Secret strings forbid #, strsub, comparisons, AND concatenation (..).
								-- Skip the entire block when the name is secret.
								if clubInfo and type(clubInfo.name) == "string" and not BFL:IsSecret(clubInfo.name) then
									local clubName = clubInfo.name
									if #clubName > 25 then
										clubName = strsub(clubName, 1, 23) .. ".."
									end
									coloredName = coloredName .. " |cff888888(" .. clubName .. ")|r"
								end
							end
							if not info.otherFriends then
								info.otherFriends = {}
							end
							table.insert(info.otherFriends, coloredName)
						end
					end
				end
			end
		end
	end
end

--[[ 
	Public API 
]]

-- QuickJoinEntry Class
local QuickJoinEntry = {}
QuickJoinEntry.__index = QuickJoinEntry
local MAX_NUM_DISPLAYED_QUEUES = 6
local QUICK_JOIN_ENTRY_NAME_SEPARATION = QUICK_JOIN_NAME_SEPARATION or 5
local QUICK_JOIN_ENTRY_DEFAULT_LINE_HEIGHT = 16
local QUICK_JOIN_ENTRY_VERTICAL_PADDING = 10
local QUICK_JOIN_CARD_BASE_HEIGHT = 65

local function GetScaledQuickJoinValue(value)
	if TextSizeManager and TextSizeManager.GetScaledValue then
		local ok, scaled = pcall(TextSizeManager.GetScaledValue, TextSizeManager, value)
		if not ok then
			ok, scaled = pcall(TextSizeManager.GetScaledValue, value)
		end
		if ok and type(scaled) == "number" then
			return scaled
		end
	end
	return value
end

-- PERF: Object pool to avoid per-update table allocations
-- Entries are recycled via wipe() instead of creating new tables each frame
local entryPool = {}
local entryPoolSize = 0

local function AcquireEntry()
	if entryPoolSize > 0 then
		local entry = entryPool[entryPoolSize]
		entryPool[entryPoolSize] = nil
		entryPoolSize = entryPoolSize - 1
		return entry
	end
	-- Pool empty: create new entry with pre-allocated sub-tables
	local entry = setmetatable({}, QuickJoinEntry)
	-- PERF: Pre-allocate common sub-table slots to reduce ReuseOrCreateSubTable allocations
	entry.displayedMembers = { {}, {}, {}, {}, {} }
	entry.displayedQueues = { {}, {}, {} }
	entry.zombieMemberIndices = {}
	entry.zombieQueueIndices = {}
	return entry
end

local function ReleaseEntries(entries)
	if not entries then
		return
	end
	for i = 1, #entries do
		local entry = entries[i]
		if entry then
			-- Keep sub-tables intact for reuse in next AcquireEntry().
			-- :New() will overwrite fields and nil-out surplus indices.
			-- Clear non-reusable references to avoid stale data leaks
			entry.guid = nil
			entry.groupInfo = nil
			entry.hasRelationshipWithLeader = nil
			entry.cachedHeight = nil
			entryPoolSize = entryPoolSize + 1
			entryPool[entryPoolSize] = entry
		end
		entries[i] = nil
	end
end

-- PERF helper: Reuse or create a sub-table at array index
local function ReuseOrCreateSubTable(array, index)
	local t = array[index]
	if t then
		wipe(t)
		return t
	end
	t = {}
	array[index] = t
	return t
end

-- PERF helper: Nil-out surplus entries beyond newCount
local function TruncateArray(array, newCount)
	for i = newCount + 1, #array do
		array[i] = nil
	end
end

local function CalculateQuickJoinEntryHeight(memberCount, queueCount)
	local numLines = math.max(memberCount, math.min(queueCount, MAX_NUM_DISPLAYED_QUEUES))
	if not IsModernSocialUIActive() then
		local legacyLineHeight = 12 + QUICK_JOIN_ENTRY_NAME_SEPARATION
		return 13 + legacyLineHeight * numLines
	end
	local textHeight = numLines * GetScaledQuickJoinValue(QUICK_JOIN_ENTRY_DEFAULT_LINE_HEIGHT)
		+ math.max(numLines - 1, 0) * QUICK_JOIN_ENTRY_NAME_SEPARATION
	return textHeight + GetScaledQuickJoinValue(QUICK_JOIN_ENTRY_VERTICAL_PADDING) * 2
end

local function GetActiveLFGListInfo(queues)
	if not queues then
		return nil
	end

	for _, queueInfo in ipairs(queues) do
		local queueData = queueInfo and queueInfo.queueData
		if queueData and queueData.queueType == "lfglist" and queueData.lfgListID then
			return queueInfo
		end
	end

	return nil
end

function QuickJoinEntry:New(guid, groupInfo)
	local entry = AcquireEntry()
	entry.guid = guid
	entry.groupInfo = groupInfo or {}
	entry.fontObject = BetterFriendlistFontNormalSmall

	-- Track relationship with leader (Blizzard's hasRelationshipWithLeader)
	-- Used for auto-accept logic in tooltips
	entry.hasRelationshipWithLeader = not IsMockGroup(guid, entry.groupInfo)
		and BetterFriendlist_HasRelationshipWithLeader(guid)
		or false

	-- Extract member data - use actual member info from groupInfo
	-- CRITICAL: Sort members by relationship priority first! (like Blizzard's SocialQueueUtil_SortGroupMembers)
	-- Copy members to avoid modifying the cached original array
	local sortedMembers = groupInfo.members
	if sortedMembers and #sortedMembers > 0 then
		local copy = {}
		for i, member in ipairs(groupInfo.members) do
			copy[i] = member
		end
		sortedMembers = copy
		-- Sort by relationship priority: BNet > WoW Friend > Guild > Club > Unknown
		BetterFriendlist_SortGroupMembers(sortedMembers)
	end

	local memberCount = 0
	if sortedMembers and #sortedMembers > 0 then
		for i, member in ipairs(sortedMembers) do
			-- Get name using BetterFriendlist_GetRelationshipInfo (like Blizzard)
			-- CRITICAL: C_SocialQueue.GetGroupMembers() only returns 'guid' and 'clubId'!
			-- Fields like 'name', 'memberName' do NOT exist - must resolve name from GUID
			local name
			if i == 1 and groupInfo.leaderName and (groupInfo._hasSecretValues or groupInfo.leaderName ~= "") then
				-- Use pre-resolved leaderName for first member if available
				name = groupInfo.leaderName
			elseif member.guid then
				-- Resolve name from GUID using BetterFriendlist_GetRelationshipInfo
				local resolvedName = BetterFriendlist_GetRelationshipInfo(member.guid, nil, member.clubId)
				name = resolvedName or ""
			else
				name = ""
			end

			-- PERF: Reuse existing sub-table from previous pool cycle
			local memberEntry = ReuseOrCreateSubTable(entry.displayedMembers, i)
			memberEntry.guid = member.guid or guid
			memberEntry.name = name
			memberEntry.clubId = member.clubId
			memberCount = i
		end
	else
		-- Fallback: Use leader name if no members array
		local memberEntry = ReuseOrCreateSubTable(entry.displayedMembers, 1)
		memberEntry.guid = guid
		memberEntry.name = groupInfo.leaderName or groupInfo._mockLeaderName or ""
		memberEntry.clubId = nil
		memberCount = 1
	end
	TruncateArray(entry.displayedMembers, memberCount)

	-- Extract queue data - Store GROUP TITLE (not activity name!)
	local queueCount = 0
	if groupInfo.queues and #groupInfo.queues > 0 then
		for i, queue in ipairs(groupInfo.queues) do
			-- Use groupTitle from groupInfo (the custom group name, e.g., "Wo ist Hayato")
			-- Do NOT use activityName here - that's only for the tooltip!
			local groupTitle = groupInfo.groupTitle or groupInfo._mockActivityName or ""

			-- Get lfgListID from queue data for fetching fresh searchResultInfo in tooltip
			local lfgListID = queue.queueData and queue.queueData.lfgListID
			local activityID = queue.queueData and queue.queueData.activityID
			local queueType = queue.queueData and queue.queueData.queueType or queue.queueType or "lfg"

			-- PERF: Reuse existing sub-table from previous pool cycle
			local queueEntry = ReuseOrCreateSubTable(entry.displayedQueues, i)
			local queueData = queueEntry.queueData
			if not queueData then
				queueData = {}
				queueEntry.queueData = queueData
			end
			queueData.name = groupTitle
			queueData.queueType = queueType
			queueData.lfgListID = lfgListID
			queueData.activityID = activityID
			queueData.activityDisplayType = groupInfo.activityDisplayType
			queueData.comment = groupInfo.lfgListCensored and nil or (queue.queueData and queue.queueData.comment)

			-- CRITICAL: Blizzard caches the queue name (QuickJoin.lua:386-393)
			-- This is what gets displayed in the button!
			queueEntry.cachedQueueName = groupTitle
			-- Extract role needs from groupInfo (returned by GetGroupInfo)
			-- These are used in the tooltip to show Available Roles
			queueEntry.needTank = groupInfo.needTank or false
			queueEntry.needHealer = groupInfo.needHealer or false
			queueEntry.needDamage = groupInfo.needDamage or false
			-- Auto-accept flag from groupInfo (for tooltip display)
			queueEntry.isAutoAccept = groupInfo.isAutoAccept or false
			queueEntry.isZombie = false -- Queue is active unless proven otherwise
			queueCount = i
		end
	else
		-- Fallback: Create one queue entry with group title
		local groupTitle = groupInfo.groupTitle or groupInfo._mockActivityName or ""
		local queueEntry = ReuseOrCreateSubTable(entry.displayedQueues, 1)
		local queueData = queueEntry.queueData
		if not queueData then
			queueData = {}
			queueEntry.queueData = queueData
		end
		queueData.name = groupTitle
		queueData.queueType = "lfg"
		queueData.lfgListID = nil
		queueData.comment = nil

		queueEntry.cachedQueueName = groupTitle
		-- Use role needs from groupInfo for fallback too
		queueEntry.needTank = groupInfo.needTank or false
		queueEntry.needHealer = groupInfo.needHealer or false
		queueEntry.needDamage = groupInfo.needDamage or false
		-- Auto-accept flag from groupInfo (for tooltip display)
		queueEntry.isAutoAccept = groupInfo.isAutoAccept or false
		queueEntry.isZombie = false
		queueCount = 1
	end
	TruncateArray(entry.displayedQueues, queueCount)

	-- Clear zombie indices from previous pool cycle
	wipe(entry.zombieMemberIndices)
	wipe(entry.zombieQueueIndices)
	entry.cachedHeight = CalculateQuickJoinEntryHeight(#entry.displayedMembers, #entry.displayedQueues)

	return entry
end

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

function QuickJoinEntry:CalculateHeight()
	return self.cachedHeight or CalculateQuickJoinEntryHeight(#self.displayedMembers, #self.displayedQueues)
end

function QuickJoinEntry:CanJoin()
	return self.groupInfo and self.groupInfo.canJoin ~= false
end

local QUICK_JOIN_ROLE_ATLASES_BORDERLESS = {
	TANK = "groupfinder-icon-role-micro-tank",
	HEALER = "groupfinder-icon-role-micro-heal",
	DAMAGER = "groupfinder-icon-role-micro-dps",
}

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

function QuickJoin:UpdateRetailScrollBoxWidth()
	local scrollBoxContainer = self.retailScrollBoxContainer
	local scrollBar = self.retailScrollBar
	if not scrollBoxContainer or not scrollBar then
		return
	end

	scrollBoxContainer:ClearAllPoints()
	scrollBoxContainer:SetPoint("TOPLEFT", 4, -4)
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() then
		local rightInset = FriendsUI.GetModernScrollBoxRightInset and FriendsUI:GetModernScrollBoxRightInset() or 20
		scrollBoxContainer:SetPoint("BOTTOMRIGHT", -rightInset, 4)
		return
	end
	if scrollBar:IsShown() then
		scrollBoxContainer:SetPoint("BOTTOMRIGHT", -24, 4)
	else
		scrollBoxContainer:SetPoint("BOTTOMRIGHT", -4, 4)
	end
end

function QuickJoin:ApplyFriendsUIStyle()
	local modern = IsModernSocialUIActive()
	if self.retailScrollBoxView then
		if modern then
			self.retailScrollBoxView:SetPadding(10, 10, 6, 6, 3)
		else
			self.retailScrollBoxView:SetPadding(5, 5, 5, 5, 2)
		end
	end
	for _, entry in ipairs(self.entriesCache or {}) do
		entry.cachedHeight = nil
	end
	self:UpdateRetailScrollBoxWidth()
	if self.retailScrollBox and self.retailScrollBox.FullUpdate then
		pcall(self.retailScrollBox.FullUpdate, self.retailScrollBox, ScrollBoxConstants and ScrollBoxConstants.UpdateImmediately)
	end
end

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

-- Initialize the QuickJoin module
function QuickJoin:Initialize()
	-- Classic Guard: QuickJoin/Social Queue is Retail-only
	RefreshQuickJoinAvailability()
	if BFL.IsClassic or not BFL.HasQuickJoin then
		-- BFL:DebugPrint("|cffffcc00BFL QuickJoin:|r Not available in Classic - module disabled")
		self.initialized = true -- Prevent future initialization attempts
		return
	end

	if self.initialized then
		return
	end

	-- Get Social Queue Configuration
	self.config = C_SocialQueue.GetConfig and C_SocialQueue.GetConfig()

	if not self.config then
		-- Set fallback config
		self.config = {
			TOASTS_DISABLED = false,
			TOAST_DURATION = TOAST_DURATION,
			DELAY_DURATION = 0.5,
		}
	end

	-- Register Events
	self:RegisterEvents()
	self:InstallToastSelectionBridge()
	if EventRegistry and EventRegistry.RegisterCallback and not self.textScaleCallbackRegistered then
		EventRegistry:RegisterCallback("TextSizeManager.OnTextScaleUpdated", self.OnTextScaleUpdated, self)
		self.textScaleCallbackRegistered = true
	end

	-- Initialize ScrollBox (Phase 1: Activity Cards)
	if BetterFriendsFrame and BetterFriendsFrame.QuickJoinFrame then
		-- Classic: Use FauxScrollFrame approach
		if not BFL.HasModernScrollBox then
			-- BFL:DebugPrint("|cff00ffffQuickJoin:|r Using Classic FauxScrollFrame mode")
			self:InitializeClassicQuickJoin()
		else
			self:InitializeRetailScrollBox(BetterFriendsFrame.QuickJoinFrame)
		end
	end

	-- Initial update
	self:Update()

	-- Hook OnShow to re-render if data changed while hidden
	if BetterFriendsFrame then
		BetterFriendsFrame:HookScript("OnShow", function()
			if needsRefreshOnShow then
				-- Refresh live data once when BFL becomes observable again. Update() will
				-- still defer the ScrollBox if another Modern section is selected.
				needsRefreshOnShow = false
				self:Update(true)
			elseif needsRenderOnShow
				and BetterFriendsFrame.QuickJoinFrame
				and BetterFriendsFrame.QuickJoinFrame:IsShown()
			then
				self:Update(true)
				needsRenderOnShow = false
			end
		end)
	end

	self.initialized = true
end

function QuickJoin:ClearLiveState()
	self.lastUpdate = GetTime()
	self.updateQueued = false
	self.entriesCache = nil
	self.entriesCacheVersion = nil
	self.availableGroups = {}
	wipe(self.groupPriorityCache)
	wipe(self.groupSortOrderCache)

	if self.selectedGUID then
		self:SelectGroup(nil)
	end

	ReleaseEntries(self._lastEntries)
	self._lastEntries = nil

	if self.dataProvider then
		self.dataProvider:Flush()
	end
	if self.classicQuickJoinDataList then
		wipe(self.classicQuickJoinDataList)
		self:RenderClassicQuickJoinCards()
	end

	if
		BetterFriendsFrame
		and BetterFriendsFrame.QuickJoinFrame
		and BetterFriendsFrame.QuickJoinFrame.ContentInset
		and BetterFriendsFrame.QuickJoinFrame.ContentInset.NoGroupsText
	then
		local noGroupsText = BetterFriendsFrame.QuickJoinFrame.ContentInset.NoGroupsText
		noGroupsText:SetShown(true)
		noGroupsText:SetText(L.QUICK_JOIN_NO_GROUPS or QUICK_JOIN_NO_GROUPS or "No groups available")
	end

	if BetterFriendsFrame and BetterFriendsFrame_UpdateQuickJoinTab then
		BetterFriendsFrame_UpdateQuickJoinTab()
	end

	if self.onUpdateCallback then
		self.onUpdateCallback(self.availableGroups)
	end
end

-- Initialize Classic FauxScrollFrame for QuickJoin
function QuickJoin:InitializeClassicQuickJoin()
	local quickJoinFrame = BetterFriendsFrame.QuickJoinFrame
	if not quickJoinFrame then
		return
	end

	self.classicQuickJoinDataList = {}
	self.classicQuickJoinButtonPool = {}

	local CARD_HEIGHT = 72 -- Height of QuickJoin cards
	local NUM_CARDS = 5 -- Max visible cards

	-- Create content frame
	local contentFrame = quickJoinFrame.ContentInset or quickJoinFrame

	-- Create buttons for Classic mode
	for i = 1, NUM_CARDS do
		local button =
			CreateFrame("Button", "BetterQuickJoinCard" .. i, contentFrame, "BetterFriendlistQuickJoinCardTemplate")
		button:SetPoint("TOPLEFT", contentFrame, "TOPLEFT", 5, -((i - 1) * (CARD_HEIGHT + 2)) - 5)
		button:SetPoint("RIGHT", contentFrame, "RIGHT", -27, 0)
		button:SetHeight(CARD_HEIGHT)
		button.classicIndex = i
		button:Hide()
		self.classicQuickJoinButtonPool[i] = button
	end

	-- Create scroll bar
	if not contentFrame.ClassicScrollBar then
		-- CRITICAL: Do NOT use UIPanelScrollBarTemplate in Classic - it requires SetVerticalScroll method
		local scrollBar = CreateFrame("Slider", nil, contentFrame)
		scrollBar:SetPoint("TOPRIGHT", contentFrame, "TOPRIGHT", -4, -20)
		scrollBar:SetPoint("BOTTOMRIGHT", contentFrame, "BOTTOMRIGHT", -4, 20)
		scrollBar:SetWidth(16)
		scrollBar:SetOrientation("VERTICAL")
		scrollBar:SetMinMaxValues(0, 0)
		scrollBar:SetValueStep(1)
		scrollBar:SetObeyStepOnDrag(true)
		scrollBar:EnableMouseWheel(true)

		-- Create thumb texture
		local thumb = scrollBar:CreateTexture(nil, "OVERLAY")
		thumb:SetTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
		thumb:SetSize(18, 24)
		scrollBar:SetThumbTexture(thumb)

		scrollBar:SetScript("OnValueChanged", function(self, value)
			QuickJoin:RenderClassicQuickJoinCards()
		end)
		scrollBar:SetScript("OnMouseWheel", function(self, delta)
			self:SetValue(self:GetValue() - delta)
		end)
		scrollBar:SetValue(0)
		contentFrame.ClassicScrollBar = scrollBar
	end

	-- DataProvider placeholder for Classic
	self.dataProvider = {
		GetSize = function()
			return #QuickJoin.classicQuickJoinDataList
		end,
		Flush = function()
			wipe(QuickJoin.classicQuickJoinDataList)
		end,
		Insert = function(_, data)
			table.insert(QuickJoin.classicQuickJoinDataList, data)
		end,
		Enumerate = function()
			return pairs(QuickJoin.classicQuickJoinDataList)
		end,
	}
end

-- Render Classic QuickJoin cards
function QuickJoin:RenderClassicQuickJoinCards()
	if not self.classicQuickJoinButtonPool then
		return
	end

	local dataList = self.classicQuickJoinDataList or {}
	local numItems = #dataList
	local numButtons = #self.classicQuickJoinButtonPool
	local offset = 0

	local contentFrame = BetterFriendsFrame.QuickJoinFrame.ContentInset or BetterFriendsFrame.QuickJoinFrame
	if contentFrame.ClassicScrollBar then
		offset = math.floor(contentFrame.ClassicScrollBar:GetValue() or 0)
	end

	-- Update scroll bar range
	if contentFrame.ClassicScrollBar then
		local maxValue = math.max(0, numItems - numButtons)
		contentFrame.ClassicScrollBar:SetMinMaxValues(0, maxValue)
	end

	-- Render buttons
	for i, button in ipairs(self.classicQuickJoinButtonPool) do
		local dataIndex = offset + i
		if dataIndex <= numItems then
			local elementData = dataList[dataIndex]
			self:OnScrollBoxInitialize(button, elementData)
			button:Show()
		else
			button:Hide()
		end
	end
end

-- Initialize a card in the ScrollBox
function QuickJoin:OnScrollBoxInitialize(button, elementData)
	-- A group can already have a new card when the old one is recycled.
	local previous = button.guid
	if previous and self.selectedButtons[previous] == button then
		self.selectedButtons[previous] = nil
	end
	local entry = elementData
	if not entry or not entry.groupInfo or BFL:IsSecret(entry.guid) or not entry.guid then
		button.entry, button.guid = nil, nil
		if button.Selected then button.Selected:Hide() end
		button:SetScript("OnClick", nil)
		button:SetScript("OnEnter", nil)
		button:SetScript("OnLeave", nil)
		if button.JoinButton then
			button.JoinButton:SetEnabled(false)
			button.JoinButton:SetScript("OnClick", nil)
		end
		return
	end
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

-- Cleanup old cache entries (called every 5 minutes)
function QuickJoin:CleanupCache()
	local currentTime = GetTime()
	self.lastCacheCleanup = currentTime
	local maxAge = 300 -- 5 minutes
	local cleaned = 0

	for guid, cached in pairs(self.groupCache) do
		if currentTime - cached.timestamp > maxAge then
			self.groupCache[guid] = nil
			cleaned = cleaned + 1
		end
	end

	if cleaned > 0 then
		-- BFL:DebugPrint("QuickJoin: Cleaned up", cleaned, "old cache entries")
	end
end

-- Update available groups list
function QuickJoin:Update(forceUpdate)
	local frameShown = BetterFriendsFrame and BetterFriendsFrame:IsShown()
	if not frameShown then
		needsRefreshOnShow = true
		needsRenderOnShow = true
		return
	end
	local previewOnly = self:IsCombinedPreviewActive()
	local previewVersion = self.mockGroupsVersion
	local quickJoinVisible = BetterFriendsFrame
		and frameShown
		and BetterFriendsFrame.QuickJoinFrame
		and BetterFriendsFrame.QuickJoinFrame:IsShown()
	if previewOnly and self.previewPreparedMockVersion == previewVersion then
		if not quickJoinVisible then
			needsRenderOnShow = true
			return
		end
		if
			self.previewRenderedMockVersion == previewVersion
			and self.previewRenderedSettingsVersion == (BFL.SettingsVersion or 0)
		then
			needsRenderOnShow = false
			return
		end
	end

	-- Event Coalescing (Micro-Throttling)
	if not forceUpdate and updateTimer then
		return
	end

	if not forceUpdate then
		updateTimer = C_Timer.After(0, function()
			updateTimer = nil
			self:Update(true)
		end)
		return
	end

	self.lastUpdate = GetTime()
	if not previewOnly and self.lastUpdate - (self.lastCacheCleanup or 0) >= 300 then
		self:CleanupCache()
	end
	self.updateQueued = false
	-- PERF: Do NOT wipe relationshipCache here. TTL-based invalidation (RELATIONSHIP_CACHE_TTL)
	-- handles expiration. Wiping forces CacheAndReturnRelationship to re-allocate new tables
	-- for every member on every update, even when data hasn't changed.
	self.entriesCache = nil
	self.entriesCacheVersion = nil

	if not previewOnly then
		if self.hiddenLFGResultsChanged then
			self.hiddenLFGResultsChanged = nil
			for guid, cached in pairs(self.groupCache) do
				if GetLFGListIDFromGroupInfo(cached.info) then
					self.groupCache[guid] = nil
				end
			end
		end
		RefreshQuickJoinAvailability()
	end
	local hasMockGroups = next(self.mockGroups) ~= nil
	local canReadLiveGroups = not previewOnly
		and IsSocialQueueEnabled()
		and C_SocialQueue
		and C_SocialQueue.GetAllGroups
	if not canReadLiveGroups and not hasMockGroups then
		self:ClearLiveState()
		if previewOnly then
			self.previewPreparedMockVersion = previewVersion
			if quickJoinVisible then
				self.previewRenderedMockVersion = previewVersion
				self.previewRenderedSettingsVersion = BFL.SettingsVersion or 0
				needsRenderOnShow = false
			end
		end
		return
	end

	-- Get all available groups from Social Queue API
	local groups = canReadLiveGroups and C_SocialQueue.GetAllGroups(false, false) or {}
	local priorityCache = self.groupPriorityCache
	local sortOrderCache = self.groupSortOrderCache
	wipe(priorityCache)
	wipe(sortOrderCache)

	-- Add mock groups to the list (if any exist)
	if hasMockGroups then
		for guid, _ in pairs(self.mockGroups) do
			table.insert(groups, guid)
		end
	end

	-- Clear old data
	self.availableGroups = {}

	-- Build group cache
	for i, groupGUID in ipairs(groups) do
		local groupInfo = self:GetGroupInfo(groupGUID)

		-- FIX: Explicitly exclude player's own group (defense in depth)
		-- API should return canJoin=false for own group, but this ensures it
		local leaderGUID = groupInfo and groupInfo.leaderGUID
		local isOwnGroup = false
		if
			leaderGUID
			and not IsMockGroup(groupGUID, groupInfo)
			and C_AccountInfo
			and C_AccountInfo.IsGUIDRelatedToLocalAccount
		then
			isOwnGroup = C_AccountInfo.IsGUIDRelatedToLocalAccount(leaderGUID)
		end

		if groupInfo and groupInfo.canJoin and groupInfo.numQueues > 0 and not isOwnGroup then
			local sortIndex = #self.availableGroups + 1
			self.availableGroups[sortIndex] = groupGUID
			priorityCache[groupGUID] = self:GetGroupPriority(groupGUID, groupInfo)
			sortOrderCache[groupGUID] = sortIndex
		end
	end

	-- Sort groups by priority (BNet friends first, then WoW friends, then guild)
	table.sort(self.availableGroups, function(a, b)
		local leftPriority = priorityCache[a] or 0
		local rightPriority = priorityCache[b] or 0
		if leftPriority == rightPriority then
			return (sortOrderCache[a] or 0) < (sortOrderCache[b] or 0)
		end
		return leftPriority > rightPriority
	end)
	if previewOnly then
		self.previewPreparedMockVersion = previewVersion
	end

	-- Update tab counter (ALWAYS update this, even if frame is hidden)
	if BetterFriendsFrame and BetterFriendsFrame_UpdateQuickJoinTab then
		BetterFriendsFrame_UpdateQuickJoinTab()
	end

	-- Visibility Optimization:
	-- If the frame (or the QuickJoin tab) is hidden, don't rebuild the ScrollBox.
	if
		not BetterFriendsFrame
		or not BetterFriendsFrame:IsShown()
		or not BetterFriendsFrame.QuickJoinFrame
		or not BetterFriendsFrame.QuickJoinFrame:IsShown()
	then
		needsRenderOnShow = true
		return
	end

	-- Update ScrollBox DataProvider
	if self.dataProvider then
		-- PERF: Release old entries back to pool before creating new ones
		ReleaseEntries(self._lastEntries)
		local entries = {}
		for _, guid in ipairs(self.availableGroups) do
			local groupInfo = self:GetGroupInfo(guid)
			if groupInfo then
				local entry = QuickJoinEntry:New(guid, groupInfo)
				table.insert(entries, entry)
			end
		end
		self._lastEntries = entries

		-- Classic mode: Use simple list and render
		if not BFL.HasModernScrollBox then
			self.classicQuickJoinDataList = entries
			self:RenderClassicQuickJoinCards()
		else
			-- Retail mode: Use DataProvider
			self.dataProvider:Flush()
			self.dataProvider:InsertTable(entries)
		end

		-- Update "No Groups" text
		if
			BetterFriendsFrame
			and BetterFriendsFrame.QuickJoinFrame
			and BetterFriendsFrame.QuickJoinFrame.ContentInset.NoGroupsText
		then
			BetterFriendsFrame.QuickJoinFrame.ContentInset.NoGroupsText:SetShown(#entries == 0)
			if #entries == 0 then
				BetterFriendsFrame.QuickJoinFrame.ContentInset.NoGroupsText:SetText(
					L.QUICK_JOIN_NO_GROUPS or QUICK_JOIN_NO_GROUPS or "No groups available"
				)
			end
		end
	end
	if previewOnly then
		self.previewRenderedMockVersion = previewVersion
		self.previewRenderedSettingsVersion = BFL.SettingsVersion or 0
		needsRenderOnShow = false
	end

	-- Fire callback for UI update (Legacy support)
	if self.onUpdateCallback then
		self.onUpdateCallback(self.availableGroups)
	end
end

-- Get information about a specific group
function QuickJoin:GetGroupInfo(groupGUID)
	if not groupGUID then
		return nil
	end

	-- Check for mock data first (mock groups are always prioritized)
	if self.mockGroups[groupGUID] then
		local mockGroup = self.mockGroups[groupGUID]
		-- Ensure details are populated for mock groups
		PopulateGroupMemberDetails(mockGroup)

		-- Try to resolve icon if missing (simulating real group behavior)
		if not mockGroup.activityIcon or mockGroup.activityIcon == 0 then
			self:ResolveMockIcon(mockGroup)
		end

		return mockGroup
	end

	-- Try to get cached info first
	local cached = self.groupCache[groupGUID]
	if cached and (GetTime() - cached.timestamp < 2.0) then
		return cached.info
	end

	if
		not IsSocialQueueEnabled()
		or not C_SocialQueue
		or not C_SocialQueue.GetGroupInfo
		or not C_SocialQueue.GetGroupMembers
		or not C_SocialQueue.GetGroupQueues
		or not C_SocialQueue.GetGroupForPlayer
	then
		return nil
	end

	-- Keep a reference to the old (possibly expired) cache entry.
	-- If we transition from non-secret to secret, we can reuse resolved
	-- data (activityName, activityIcon, role counts) from the old entry
	-- instead of losing them.
	local previousInfo = cached and cached.info or nil

	-- Get fresh info from API
	local canJoin, numQueues, needTank, needHealer, needDamage, isSoloQueueParty, questSessionActive, leaderGUID =
		C_SocialQueue.GetGroupInfo(groupGUID)

	if not canJoin then
		return nil
	end

	local members = C_SocialQueue.GetGroupMembers(groupGUID)
	local queues = C_SocialQueue.GetGroupQueues(groupGUID)

	local info = {
		canJoin = canJoin,
		numQueues = numQueues,
		needTank = needTank,
		needHealer = needHealer,
		needDamage = needDamage,
		isSoloQueueParty = isSoloQueueParty,
		questSessionActive = questSessionActive,
		leaderGUID = leaderGUID,
		members = members,
		queues = queues,
		lfgListInfo = GetActiveLFGListInfo(queues),
		requestedToJoin = C_SocialQueue.GetGroupForPlayer(groupGUID) ~= nil, -- Check if already requested
		numMembers = 0, -- Will be calculated below
		leaderName = "",
		activityName = "",
		activityIcon = nil, -- Will be resolved later
		queueInfo = "",
	}

	-- Calculate member count
	if info.members then
		PopulateGroupMemberDetails(info)
	end

	-- Get GROUP TITLE from queues (NOT activity name!)
	-- Blizzard's approach: Display searchResultInfo.name for LFG List (the group's custom title)
	if info.queues and #info.queues > 0 and info.queues[1] then
		local queueData = info.queues[1].queueData
		if queueData then
			-- BFL:DebugPrint("QuickJoin Debug: Processing Group", groupGUID)
			-- BFL:DebugPrint("  QueueType:", queueData.queueType)

			-- Get group title/name based on queue type
			if queueData.queueType == "lfglist" and queueData.lfgListID then
				-- BFL:DebugPrint("QuickJoin Debug: Processing Group", groupGUID)
				-- BFL:DebugPrint("  QueueType:", queueData.queueType)
				-- BFL:DebugPrint("  LFGList ID:", queueData.lfgListID)

				-- For LFG List: Blizzard displays searchResultInfo.name (the custom group title)
				-- NOT the activity name! (QuickJoin.lua doesn't even use activities)
				local searchResultInfo = C_LFGList
					and C_LFGList.GetSearchResultInfo
					and C_LFGList.GetSearchResultInfo(queueData.lfgListID)

				-- 12.0.0+: C_LFGList.GetSearchResultInfo returns secret field values during
				-- combat lockdown (SecretInChatMessagingLockdown). Secret values can be
				-- stored, concatenated, and passed to SetText/string.format, but CANNOT be
				-- compared, iterated (pairs/next), indexed, or used in arithmetic.
				-- We detect this and use a passthrough path that preserves display data.
				local hasSecretValues = searchResultInfo and BFL:IsSecret(searchResultInfo.searchResultID)
				local isCensored = searchResultInfo and not hasSecretValues and searchResultInfo.censored == true

				if searchResultInfo then
					if hasSecretValues then
						info._hasSecretValues = true
					elseif isCensored then
						info.lfgListCensored = true
						info.lfgListID = queueData.lfgListID
						info.canRevealCensoredLFG = CanRevealCensoredLFGSearchResult(queueData.lfgListID)
					end

					-- Detailed SearchResult Dump (skip when secret - pairs() crashes on secret values)
					if not hasSecretValues then
						for k, v in pairs(searchResultInfo) do
							-- BFL:DebugPrint(string.format("    searchResultInfo.%s = %s", tostring(k), tostring(v)))
						end
					end

					-- Protected strings are safe to use directly, but 12.1 censored entries
					-- should not expose their original group title until Blizzard reveals them.
					if isCensored then
						if info.canRevealCensoredLFG then
							info.groupTitle = GetCensoredLFGGroupRevealText()
						else
							info.groupTitle = GetCensoredLFGGroupName()
						end
					else
						info.groupTitle = searchResultInfo.name
					end

					-- IMPORTANT: Use numMembers from searchResultInfo, NOT from members array!
					-- members array only contains visible members (usually just leader)
					-- 12.0.0+: truthiness test on secret values is forbidden; short-circuit
					-- with hasSecretValues so the field is never evaluated when secret.
					if hasSecretValues or searchResultInfo.numMembers then
						info.numMembers = searchResultInfo.numMembers
					end

					-- IMPORTANT: Use leaderName and leaderFactionGroup from searchResultInfo!
					if hasSecretValues or searchResultInfo.leaderName then
						-- Only overwrite if NOT a BNet friend (User Request: Prioritize BNet Name)
						local isBNetFriend = false
						if
							info.leaderGUID
							and C_BattleNet
							and C_BattleNet.GetAccountInfoByGUID
							and C_BattleNet.GetAccountInfoByGUID(info.leaderGUID)
						then
							isBNetFriend = true
						end

						if not isBNetFriend then
							info.leaderName = searchResultInfo.leaderName
						end
					end
					if hasSecretValues or searchResultInfo.leaderFactionGroup then
						info.leaderFactionGroup = searchResultInfo.leaderFactionGroup
					end

					-- Get role distribution using C_LFGList.GetSearchResultMemberCounts
					-- Try even during secret mode (pcall) - the API might still work.
					-- If it fails, fall back to previously cached non-secret data.
					local gotRoleCounts = false
					local ok, memberCounts = false, nil
					if C_LFGList and C_LFGList.GetSearchResultMemberCounts then
						ok, memberCounts = pcall(C_LFGList.GetSearchResultMemberCounts, queueData.lfgListID)
					end
					if ok and memberCounts then
						local t = memberCounts.TANK
						local h = memberCounts.HEALER
						local d = memberCounts.DAMAGER
						-- Verify we got real numbers (not secret userdata)
						if type(t) == "number" and type(h) == "number" and type(d) == "number" then
							info.numTanks = t
							info.numHealers = h
							info.numDPS = d
							gotRoleCounts = true
						end
					end

					-- Fallback: Reuse role counts from a previous non-secret cache
					if not gotRoleCounts and previousInfo and not previousInfo._hasSecretValues then
						info.numTanks = previousInfo.numTanks or 0
						info.numHealers = previousInfo.numHealers or 0
						info.numDPS = previousInfo.numDPS or 0
						gotRoleCounts = true
					end

					if not gotRoleCounts then
						info.numHealers = 0
						info.numDPS = 0
					end

					-- Activity name & Icon
					local activityID

					-- 1. Try queueData (Always Safe, works for Secret and Normal)
					-- queueData comes from C_SocialQueue.GetGroupQueues which is allowed in restricted environments
					if queueData.activityID then
						activityID = queueData.activityID
					end

					-- 2. Try searchResultInfo (Riskier if secret, but necessary for primary LFG data)
					if not activityID and searchResultInfo then
						-- If secret, we cannot access fields of searchResultInfo userdata directly without care
						-- But we already handled 'hasSecretValues' check earlier for unsafe fields.
						-- activityID field access is generally safe unless it triggers a comparison metamethod.

						if searchResultInfo.activityID and type(searchResultInfo.activityID) == "number" then
							activityID = searchResultInfo.activityID
						end

						-- CRITICAL FIX: Handle activityIDs table (plural) which Blizzard uses now (11.0+)
						-- In secret mode, activityIDs is a secret value that throws errors when
						-- indexed or iterated. Skip entirely when secret - the previousInfo cache
						-- and activityInfoCache fallbacks will provide the activity data.
						if not activityID and not hasSecretValues and searchResultInfo.activityIDs then
							local ok, result = pcall(function()
								-- Try array index first
								if searchResultInfo.activityIDs[1] then
									return searchResultInfo.activityIDs[1]
								end
								-- Try pairs iteration as fallback
								for k, v in pairs(searchResultInfo.activityIDs) do
									if type(v) == "number" then
										return v
									end
									if type(k) == "number" then
										return k
									end
								end
								return nil
							end)

							if ok and result and type(result) == "number" then
								activityID = result
							end
						end
					end

					-- BFL:DebugPrint("  Resolved ActivityID:", activityID)

					if activityID then
						local activityInfo = C_LFGList.GetActivityInfoTable(activityID)
						if activityInfo then
							-- BFL:DebugPrint("  ActivityInfo Found:", activityInfo.fullName)
							info.activityName = activityInfo.fullName
							info.activityDisplayType = activityInfo.displayType

							-- Persist activity resolution so it survives secret mode transitions
							-- (the groupCache TTL causes previousInfo to be lost after repeated secret fetches)
							self.activityInfoCache[queueData.lfgListID] = self.activityInfoCache[queueData.lfgListID]
								or {}
							self.activityInfoCache[queueData.lfgListID].activityName = activityInfo.fullName
							self.activityInfoCache[queueData.lfgListID].activityDisplayType = activityInfo.displayType

							if activityInfo.groupFinderActivityGroupID then
								local _, groupIcon =
									C_LFGList.GetActivityGroupInfo(activityInfo.groupFinderActivityGroupID)
								-- BFL:DebugPrint("  GroupFinderActivityGroupID:", activityInfo.groupFinderActivityGroupID)
								-- BFL:DebugPrint("  GroupIcon from API:", groupIcon)

								-- Blizzard sometimes returns garbage IDs (like 20 for Tazavesh)
								-- Valid FileDataIDs are usually large numbers (> 10000)
								if groupIcon and groupIcon > 10000 then
									info.activityIcon = groupIcon
								else
									-- BFL:DebugPrint("  Ignored invalid GroupIcon from API:", groupIcon)
								end
							else
								-- BFL:DebugPrint("  No GroupFinderActivityGroupID in ActivityInfo")
							end

							-- Smart Fallback: Try to get icon from Encounter Journal via MapID
							if not info.activityIcon or info.activityIcon == 0 then
								-- BFL:DebugPrint("  Smart Fallback: Checking MapID:", activityInfo.mapID)

								local currentMapID = activityInfo.mapID
								local instanceID = 0
								local depth = 0

								-- Traverse up the map hierarchy (max 3 levels)
								while currentMapID and currentMapID > 0 and depth < 3 do
									instanceID = EJ_GetInstanceForMap(currentMapID)

									if instanceID and instanceID > 0 then
										break
									end

									local mapInfo = C_Map.GetMapInfo(currentMapID)
									if mapInfo and mapInfo.parentMapID then
										currentMapID = mapInfo.parentMapID
										depth = depth + 1
									else
										break
									end
								end

								if instanceID and instanceID > 0 then
									local name, _, _, buttonImage = EJ_GetInstanceInfo(instanceID)

									if buttonImage and buttonImage ~= 0 then
										info.activityIcon = buttonImage
										info.isEJIcon = true
										-- BFL:DebugPrint("  Smart Fallback: APPLIED EJ Icon:", buttonImage)
									end
								end
							end

							-- Smart Fallback 2: Name-based lookup in Encounter Journal
							-- If MapID lookup failed, try to find an instance with a matching name
							if (not info.activityIcon or info.activityIcon == 0) and info.activityName then
								-- BFL:DebugPrint("  Smart Fallback 2: Searching EJ by Name:", info.activityName)

								-- Clean activity name (remove difficulty suffix like " (Mythic)")
								local cleanName = info.activityName:gsub("%s*%(.*%)", "")

								-- Normalize names for split-dungeons or complex names to improve EJ matching
								if cleanName:find("Tazavesh") then
									cleanName = "Tazavesh"
								end
								if cleanName:find("Mechagon") then
									cleanName = "Mechagon"
								end
								if cleanName:find("Karazhan") then
									cleanName = "Karazhan"
								end

								-- BFL:DebugPrint("  Cleaned Name:", cleanName)

								-- Iterate through ALL tiers to find the instance
								-- We iterate backwards from the latest tier (most likely content) down to Classic.
								local numTiers = EJ_GetNumTiers()
								local currentTier = EJ_GetCurrentTier()

								local tiersToCheck = {}
								for i = numTiers, 1, -1 do
									table.insert(tiersToCheck, i)
								end

								for _, tier in ipairs(tiersToCheck) do
									EJ_SelectTier(tier)
									local index = 1
									while true do
										local instanceID, name, _, _, buttonImage = EJ_GetInstanceByIndex(index, true) -- Raid
										if not instanceID then
											break
										end

										if name and (name == cleanName or name:find(cleanName, 1, true)) then
											if buttonImage then
												info.activityIcon = buttonImage
												info.isEJIcon = true
												-- BFL:DebugPrint("  Smart Fallback 2: Found Match (Raid):", name, buttonImage)
												break
											end
										end
										index = index + 1
									end

									if info.activityIcon and info.activityIcon ~= 0 then
										break
									end

									index = 1
									while true do
										local instanceID, name, _, _, buttonImage = EJ_GetInstanceByIndex(index, false) -- Dungeon
										if not instanceID then
											break
										end

										if name and (name == cleanName or name:find(cleanName, 1, true)) then
											if buttonImage then
												info.activityIcon = buttonImage
												info.isEJIcon = true
												-- BFL:DebugPrint("  Smart Fallback 2: Found Match (Dungeon):", name, buttonImage)
												break
											end
										end
										index = index + 1
									end

									if info.activityIcon and info.activityIcon ~= 0 then
										break
									end
								end

								-- Restore original tier
								EJ_SelectTier(currentTier)
							end

							-- Fallback if icon is missing or 0
							if not info.activityIcon or info.activityIcon == 0 then
								local catID = activityInfo.categoryID
								-- BFL:DebugPrint("          Icon missing, trying category fallback: categoryID="..tostring(catID))

								if catID == 2 then -- Dungeons
									info.activityIcon = 525134 -- Fallback: Dungeon (Keystone)
									-- BFL:DebugPrint("          ✅ Applied Dungeon fallback icon: 525134")
								elseif catID == 3 then -- Raids
									info.activityIcon = 1536895 -- User Selected: Raid
									-- BFL:DebugPrint("          ✅ Applied Raid fallback icon: 1536895")
								elseif catID == 4 or catID == 5 or catID == 7 or catID == 8 or catID == 9 then -- PvP
									info.activityIcon = 236396 -- User Selected: PvP
									-- BFL:DebugPrint("          ✅ Applied PvP fallback icon: 236396")
								elseif catID == 1 then -- Questing
									info.activityIcon = 409602 -- User Selected: Quest
									-- BFL:DebugPrint("          ✅ Applied Quest fallback icon: 409602")
								elseif catID == 6 then -- Custom
									info.activityIcon = 134149 -- User Selected: Custom
									-- BFL:DebugPrint("          ✅ Applied Custom fallback icon: 134149")
								end

								-- Heuristic if category didn't match (e.g. Legacy Raids might have different ID)
								if not info.activityIcon or info.activityIcon == 0 then
									-- BFL:DebugPrint("          Category fallback failed, trying player count heuristic: maxNumPlayers="..tostring(activityInfo.maxNumPlayers))
									if activityInfo.maxNumPlayers and activityInfo.maxNumPlayers > 5 then
										info.activityIcon = 1536895 -- Assume Raid
										-- BFL:DebugPrint("          ✅ Heuristic: Assumed Raid (>5 players): 1536895")
									elseif activityInfo.maxNumPlayers and activityInfo.maxNumPlayers == 5 then
										info.activityIcon = 525134 -- Assume Dungeon (Keystone)
										-- BFL:DebugPrint("          ✅ Heuristic: Assumed Dungeon (5 players): 525134")
									end
								end

								-- Update persistent activity cache with resolved icon
								if self.activityInfoCache[queueData.lfgListID] then
									self.activityInfoCache[queueData.lfgListID].activityIcon = info.activityIcon
									self.activityInfoCache[queueData.lfgListID].isEJIcon = info.isEJIcon
								end
							end
						else
							-- BFL:DebugPrint("  ActivityInfo is NIL for ID:", activityID)
						end
					else
						-- BFL:DebugPrint("  No ActivityID found in SearchResult or QueueData")
						if info.activityName and info.activityName ~= "" then
							info.groupTitle = info.activityName
							-- BFL:DebugPrint("  Fixed GroupTitle using ActivityName:", info.groupTitle)
						end
					end

					-- Playstyle für Tooltip
					if not hasSecretValues and searchResultInfo.playstyle then
						info.playstyle = searchResultInfo.playstyle
					end

					-- Auto-Accept (Blizzard's isAutoAccept for auto-join groups)
					if not hasSecretValues and searchResultInfo.autoAccept then
						info.isAutoAccept = true
					end
				else
					-- BFL:DebugPrint("  SearchResult is NIL for ID:", queueData.lfgListID)
					-- Fallback if search result not available
					info.groupTitle = "LFG Group"

					-- Try to get activity name from queueData if available
					if queueData.activityID then
						-- BFL:DebugPrint("      Fallback: Using queueData.activityID="..tostring(queueData.activityID))
						local activityInfo = C_LFGList.GetActivityInfoTable(queueData.activityID)
						if activityInfo then
							info.activityName = activityInfo.fullName
							-- BFL:DebugPrint("      Fallback Activity Name: \""..(info.activityName or "NIL").."\"")
							local _, groupIcon = C_LFGList.GetActivityGroupInfo(activityInfo.groupFinderActivityGroupID)
							if groupIcon then
								info.activityIcon = groupIcon
							end
						else
							-- BFL:DebugPrint("  ActivityInfo is NIL for ID:", queueData.activityID)
						end
					else
						-- BFL:DebugPrint("  Fallback: No activityID in queueData")
					end
				end
			elseif queueData.queueType == "pvp" then
				-- BFL:DebugPrint("  QueueType: PvP")
				info.groupTitle = self:ResolveQueueName(info.queues[1]) or "PvP"
				info.activityIcon = 236396 -- User Selected: PvP
			elseif queueData.queueType == "lfg" then
				-- BFL:DebugPrint("  QueueType: LFG (Dungeon/Raid Finder)")
				info.groupTitle = self:ResolveQueueName(info.queues[1]) or "Dungeon Finder"

				-- Try to determine if it's a raid or dungeon for icon
				if info.groupTitle:find(SOCIAL_QUEUE_FORMAT_RAID or "(Raid)") then
					info.activityIcon = 1536895 -- Raid
				else
					info.activityIcon = 525134 -- Dungeon
				end
			elseif queueData.queueType == "dungeon" or queueData.lfgDungeonID then
				-- Legacy/Fallback handling
				info.groupTitle = self:ResolveQueueName(info.queues[1]) or "Dungeon"
				info.activityIcon = 525134 -- Dungeon
			elseif queueData.queueType == "raid" then
				info.groupTitle = self:ResolveQueueName(info.queues[1]) or "Raid"
				info.activityIcon = 1536895 -- Raid
			else
				-- BFL:DebugPrint("  QueueType: Unknown/Other:", queueData.queueType)
				info.groupTitle = self:ResolveQueueName(info.queues[1])
					or queueData.queueType
					or info.queues[1].name
					or ""
			end
		end

		-- Build queue info string
		if #info.queues > 1 then
			info.queueInfo = string.format("%d activities", #info.queues)
		end
	end

	-- FIX: Icon Overrides for known broken icons (Green Squares)
	if info.activityName then
		-- Add other overrides here if needed
	end

	-- Secret mode fallback: If we're in secret mode, reuse resolved activity data
	-- from previous cache or persistent activity cache. IMPORTANT: Secret kStrings
	-- (groupTitle, numMembers, leaderName) must NOT be compared with == / ~=.
	-- activityName and activityIcon are always normal Lua values (resolved from
	-- C_LFGList.GetActivityInfoTable) so they're safe to compare.
	if info._hasSecretValues and (info.activityName == nil or info.activityName == "") then
		-- Fallback 1: previousInfo (works regardless of whether it was also secret,
		-- because activityName is a normal Lua string, not a secret value)
		if previousInfo and previousInfo.activityName and previousInfo.activityName ~= "" then
			info.activityName = previousInfo.activityName
		end

		-- Fallback 2: Persistent activity cache (survives repeated secret refreshes)
		if info.activityName == nil or info.activityName == "" then
			local lfgListID = info.queues
				and info.queues[1]
				and info.queues[1].queueData
				and info.queues[1].queueData.lfgListID
			if lfgListID and self.activityInfoCache[lfgListID] then
				local cached = self.activityInfoCache[lfgListID]
				if cached.activityName and cached.activityName ~= "" then
					info.activityName = cached.activityName
				end
			end
		end
	end

	if info._hasSecretValues and (info.activityIcon == nil or info.activityIcon == 0) then
		if previousInfo and previousInfo.activityIcon then
			info.activityIcon = previousInfo.activityIcon
			info.isEJIcon = previousInfo.isEJIcon
		end

		if info.activityIcon == nil or info.activityIcon == 0 then
			local lfgListID = info.queues
				and info.queues[1]
				and info.queues[1].queueData
				and info.queues[1].queueData.lfgListID
			if lfgListID and self.activityInfoCache[lfgListID] then
				local cached = self.activityInfoCache[lfgListID]
				if cached.activityIcon then
					info.activityIcon = cached.activityIcon
					info.isEJIcon = cached.isEJIcon
				end
			end
		end
	end

	-- Cache the info
	self.groupCache[groupGUID] = {
		info = info,
		timestamp = GetTime(),
	}

	return info
end

--[[
	Resolve queue name based on Blizzard's SocialQueueUtil implementation
	Fixes missing details for PvP, Dungeons, and Raids
]]
function QuickJoin:ResolveQueueName(queue)
	if not queue or not queue.queueData then
		return nil
	end
	local queueData = queue.queueData
	local queueType = queueData.queueType

	if queueType == "lfg" then
		-- Dungeon/Raid Finder
		local names = {}
		if queueData.lfgIDs then
			for _, lfgID in ipairs(queueData.lfgIDs) do
				local name, typeID, subtypeID, _, _, _, _, _, _, _, _, _, _, _, isHoliday, _, _, isTimeWalker =
					GetLFGDungeonInfo(lfgID)

				if name then
					if isTimeWalker or isHoliday or typeID == TYPEID_RANDOM_DUNGEON then
						-- Name remains unchanged
					elseif subtypeID == LFG_SUBTYPEID_DUNGEON then
						-- SOCIAL_QUEUE_FORMAT_DUNGEON = "%s (Dungeon)"
						name = string.format(SOCIAL_QUEUE_FORMAT_DUNGEON or "%s (Dungeon)", name)
					elseif subtypeID == LFG_SUBTYPEID_HEROIC then
						-- SOCIAL_QUEUE_FORMAT_HEROIC_DUNGEON = "%s (Heroic)"
						name = string.format(SOCIAL_QUEUE_FORMAT_HEROIC_DUNGEON or "%s (Heroic)", name)
					elseif subtypeID == LFG_SUBTYPEID_RAID then
						-- SOCIAL_QUEUE_FORMAT_RAID = "%s (Raid)"
						name = string.format(SOCIAL_QUEUE_FORMAT_RAID or "%s (Raid)", name)
					elseif subtypeID == LFG_SUBTYPEID_FLEXRAID then
						name = string.format(SOCIAL_QUEUE_FORMAT_RAID or "%s (Raid)", name)
					elseif subtypeID == LFG_SUBTYPEID_WORLDPVP then
						-- SOCIAL_QUEUE_FORMAT_WORLDPVP = "%s (PvP)"
						name = string.format(SOCIAL_QUEUE_FORMAT_WORLDPVP or "%s (PvP)", name)
					end
					table.insert(names, name)
				end
			end
		end

		if #names > 0 then
			return table.concat(names, " + ")
		end
	elseif queueType == "pvp" then
		-- PvP Queues
		if queueData.isBrawl and C_PvP.GetAvailableBrawlInfo then
			local brawlInfo = C_PvP.GetAvailableBrawlInfo()
			if brawlInfo and brawlInfo.active and brawlInfo.name then
				return brawlInfo.name
			end
			return L.ACTIVITY_BRAWL or "Brawl"
		elseif queueData.battlefieldType == "BATTLEGROUND" then
			if queueData.mapName then
				name = string.format(SOCIAL_QUEUE_FORMAT_BATTLEGROUND or "%s (Battleground)", queueData.mapName)
				return name
			end
			return L.ACTIVITY_BATTLEGROUND or "Battleground"
		elseif queueData.battlefieldType == "ARENA" then
			if queueData.teamSize then
				return string.format(SOCIAL_QUEUE_FORMAT_ARENA or "%dv%d Arena", queueData.teamSize, queueData.teamSize)
			end
			return L.ACTIVITY_ARENA or "Arena"
		elseif queueData.battlefieldType == "ARENASKIRMISH" then
			return SOCIAL_QUEUE_FORMAT_ARENA_SKIRMISH or "Arena Skirmish"
		end
		return L.ACTIVITY_PVP or "PvP"
	end

	return nil
end

--[[
	Resolve icon for mock group using same logic as real groups
]]
function QuickJoin:ResolveMockIcon(info)
	if info.activityIcon and info.activityIcon ~= 0 then
		return
	end

	-- 1. EJ Lookup (Name based) - "Smart Fallback 2" logic
	if info.activityName then
		-- Clean activity name (remove difficulty suffix like " (Mythic)")
		local cleanName = info.activityName:gsub("%s*%(.*%)", "")

		-- Normalize names for split-dungeons or complex names to improve EJ matching
		if cleanName:find("Tazavesh") then
			cleanName = "Tazavesh"
		end
		if cleanName:find("Mechagon") then
			cleanName = "Mechagon"
		end
		if cleanName:find("Karazhan") then
			cleanName = "Karazhan"
		end

		-- Iterate through ALL tiers to find the instance
		local numTiers = EJ_GetNumTiers()
		local currentTier = EJ_GetCurrentTier()

		local tiersToCheck = {}
		for i = numTiers, 1, -1 do
			table.insert(tiersToCheck, i)
		end

		for _, tier in ipairs(tiersToCheck) do
			EJ_SelectTier(tier)
			local index = 1
			while true do
				local instanceID, name, _, _, buttonImage = EJ_GetInstanceByIndex(index, true) -- Raid
				if not instanceID then
					break
				end

				if name and (name == cleanName or name:find(cleanName, 1, true)) then
					if buttonImage and buttonImage ~= 0 then
						info.activityIcon = buttonImage
						info.isEJIcon = true
						break
					end
				end
				index = index + 1
			end

			if info.activityIcon and info.activityIcon ~= 0 then
				break
			end

			index = 1
			while true do
				local instanceID, name, _, _, buttonImage = EJ_GetInstanceByIndex(index, false) -- Dungeon
				if not instanceID then
					break
				end

				if name and (name == cleanName or name:find(cleanName, 1, true)) then
					if buttonImage and buttonImage ~= 0 then
						info.activityIcon = buttonImage
						info.isEJIcon = true
						break
					end
				end
				index = index + 1
			end

			if info.activityIcon and info.activityIcon ~= 0 then
				break
			end
		end

		-- Restore original tier
		EJ_SelectTier(currentTier)
	end

	-- 2. Category Fallback (based on queueType/activityType)
	if not info.activityIcon or info.activityIcon == 0 then
		if info._queueType == "lfglist" then
			if info.activityType == "Raid" or (info.activityName and info.activityName:find("Raid")) then
				info.activityIcon = 1536895 -- Raid
			elseif
				info.activityType == "Dungeon"
				or info.activityType == "Mythic+ Dungeon"
				or (info.activityName and info.activityName:find("Dungeon"))
			then
				info.activityIcon = 525134 -- Dungeon
			elseif info.activityType == "Questing" then
				info.activityIcon = 409602 -- Quest
			else
				info.activityIcon = 134149 -- Custom/Other
			end
		elseif info._queueType == "lfg" then
			info.activityIcon = 525134 -- Dungeon
		elseif info._queueType == "pvp" then
			info.activityIcon = 236396 -- PvP
		end
	end

	-- 3. Ultimate Fallback
	if not info.activityIcon then
		info.activityIcon = 134400
	end
end

-- Get all available groups
function QuickJoin:GetAvailableGroups()
	return self.availableGroups
end

function QuickJoin:RevealCensoredGroup(groupGUID)
	if not groupGUID then
		return false
	end

	local groupInfo = self:GetGroupInfo(groupGUID)
	if not groupInfo or not groupInfo.lfgListCensored then
		return false
	end

	if groupInfo._isMock then
		groupInfo.lfgListCensored = false
		groupInfo.canRevealCensoredLFG = false
		groupInfo.groupTitle = groupInfo._revealedGroupTitle or groupInfo.groupTitle
		if groupInfo._revealedActivityName then
			groupInfo.activityName = groupInfo._revealedActivityName
		end
		if groupInfo.queues and groupInfo.queues[1] and groupInfo.queues[1].queueData then
			groupInfo.queues[1].queueData.name = groupInfo.groupTitle
			groupInfo.queues[1].queueData.comment = groupInfo._revealedComment or ""
		end
		self.entriesCache = nil
		self.entriesCacheVersion = nil
		self:MarkMockGroupsChanged()
		self:Update(true)
		return true
	end

	local lfgListID = GetLFGListIDFromGroupInfo(groupInfo)
	if not CanRevealCensoredLFGSearchResult(lfgListID) then
		return false
	end

	local ok = pcall(C_LFGList.RevealCensoredSearchResult, lfgListID)
	if not ok then
		UIErrorsFrame:AddMessage(QUICK_JOIN_FAILED or "Quick Join request failed", 1.0, 0.1, 0.1, 1.0)
		return false
	end

	self.groupCache[groupGUID] = nil
	self.entriesCache = nil
	self.entriesCacheVersion = nil
	self:Update(true)
	return true
end

-- Request to join a group
function QuickJoin:RequestToJoin(groupGUID, applyAsTank, applyAsHealer, applyAsDamage)
	if not groupGUID then
		return false
	end

	-- Check if already in a group
	if IsInGroup() then
		UIErrorsFrame:AddMessage("You are already in a group!", 1.0, 0.1, 0.1, 1.0)
		return false
	end

	-- Check combat lockdown
	if InCombatLockdown() then
		UIErrorsFrame:AddMessage("Cannot join groups while in combat!", 1.0, 0.1, 0.1, 1.0)
		return false
	end

	-- Default to all roles if none specified
	if not applyAsTank and not applyAsHealer and not applyAsDamage then
		applyAsTank = true
		applyAsHealer = true
		applyAsDamage = true
	end

	-- Handle mock groups (don't actually send request)
	if self.mockGroups[groupGUID] then
		UIErrorsFrame:AddMessage(
			"|cff00ff00" .. (L.MOCK_JOIN_REQUEST_SENT or "Mock join request sent"),
			0.1,
			0.8,
			1.0,
			1.0
		)
		return true
	end

	if not IsSocialQueueEnabled() or not (C_SocialQueue and C_SocialQueue.RequestToJoin) then
		UIErrorsFrame:AddMessage(QUICK_JOIN_FAILED or "Quick Join request failed", 1.0, 0.1, 0.1, 1.0)
		return false
	end

	local success = C_SocialQueue.RequestToJoin(groupGUID, applyAsTank, applyAsHealer, applyAsDamage)

	if not success then
		UIErrorsFrame:AddMessage(QUICK_JOIN_FAILED or "Quick Join request failed", 1.0, 0.1, 0.1, 1.0)
	end

	return success
end

-- Get priority for sorting groups (higher = more important)
function QuickJoin:GetGroupPriority(groupGUID, groupInfo)
	local cached = groupGUID and self.groupCache[groupGUID]
	groupInfo = groupInfo or (cached and cached.info) or (groupGUID and self.mockGroups[groupGUID])
	if IsMockGroup(groupGUID, groupInfo) then
		return (groupInfo and groupInfo.leaderPriority) or 0
	end
	if groupInfo and groupInfo.leaderPriority then
		return groupInfo.leaderPriority
	end

	local leaderGUID = groupInfo and groupInfo.leaderGUID
	if not leaderGUID then
		leaderGUID = GetLeaderGUIDFromMembers(groupInfo and groupInfo.members)
	end
	if not leaderGUID and groupGUID and IsSocialQueueEnabled() and C_SocialQueue and C_SocialQueue.GetGroupMembers then
		leaderGUID = GetLeaderGUIDFromMembers(C_SocialQueue.GetGroupMembers(groupGUID))
	end
	if not leaderGUID then
		return 0
	end

	local priority = GetPriorityFromRelationship(groupInfo and groupInfo.leaderRelationship)
	if priority then
		return priority
	end

	local relationship = TryGetCachedRelationship(leaderGUID)
	priority = relationship and GetPriorityFromRelationship(relationship.relationship)
	if priority then
		return priority
	end

	if C_BattleNet.GetAccountInfoByGUID(leaderGUID) then
		return 1000
	end

	if BFL.IsWoWFriend and BFL.IsWoWFriend(leaderGUID) then
		return 500
	end

	return 0
end

-- QuickJoinEntry methods (Legacy/Bottom definition merged with top)

-- Apply entry data to button frame (Blizzard's HORIZONTAL layout)
-- Members (left) â†’ Icon (middle) â†’ Queues (right) ALL ON ONE LINE

-- Apply entry to tooltip (EXACT Blizzard replication)

-- Get all available groups as QuickJoinEntry objects (public API)
function QuickJoin:GetEntries()
	if self.entriesCache and self.entriesCacheVersion == self.lastUpdate then
		return self.entriesCache
	end

	-- PERF: Release old cached entries back to pool
	ReleaseEntries(self.entriesCache)

	local entries = {}
	local groups = self.availableGroups or {}

	for i, guid in ipairs(groups) do
		local groupInfo = self:GetGroupInfo(guid)
		if groupInfo then
			local entry = QuickJoinEntry:New(guid, groupInfo)
			table.insert(entries, entry)
		end
	end

	self.entriesCache = entries
	self.entriesCacheVersion = self.lastUpdate
	return entries
end

function QuickJoin:RebuildMockMemberIndex()
	wipe(self.mockMemberByGuid)
	for _, mockGroup in pairs(self.mockGroups) do
		if mockGroup.members then
			for _, member in ipairs(mockGroup.members) do
				if member.guid then
					self.mockMemberByGuid[member.guid] = member
				end
			end
		end
	end
end

-- Get all available groups as GUIDs (legacy API for tab counter)
function QuickJoin:GetAllGroups()
	return self.availableGroups or {}
end

-- Set callback for UI updates
function QuickJoin:SetUpdateCallback(callback)
	self.onUpdateCallback = callback
end

--[[ 
	Event Handlers 
]]

function QuickJoin:RegisterEvents()
	-- Register for Social Queue events
	BFL:RegisterEventCallback("SOCIAL_QUEUE_UPDATE", function(groupGUID, numAddedItems)
		self:OnSocialQueueUpdate(groupGUID, numAddedItems)
	end, 10)

	BFL:RegisterEventCallback("SOCIAL_QUEUE_CONFIG_UPDATED", function()
		self:OnConfigUpdated()
	end, 10)

	BFL:RegisterEventCallback("GROUP_JOINED", function()
		self:OnGroupJoined()
	end, 10)

	BFL:RegisterEventCallback("GROUP_LEFT", function()
		self:OnGroupLeft()
	end, 10)

	BFL:RegisterEventCallback("BN_FRIEND_ACCOUNT_ONLINE", function()
		-- Friend came online, might have a group
		self:Update()
	end, 10)

	BFL:RegisterEventCallback("BN_FRIEND_ACCOUNT_OFFLINE", function()
		-- Friend went offline, remove their groups
		self:Update()
	end, 10)

	BFL:RegisterEventCallback("ADDON_LOADED", function(loadedAddOn)
		if loadedAddOn == "Blizzard_QuickJoin" then
			self:InstallToastSelectionBridge()
		end
	end, 80)
end

function QuickJoin:OnTextScaleUpdated()
	self.previewRenderedSettingsVersion = nil
	self:Update(true)
end

function QuickJoin:InstallToastSelectionBridge()
	if self.toastSelectionBridgeInstalled or not (hooksecurefunc and QuickJoinToastMixin and QuickJoinToastMixin.OnClick) then
		return false
	end
	hooksecurefunc(QuickJoinToastMixin, "OnClick", function(toast)
		local displayedToast = toast and toast.displayedToast
		if BFL:IsSecret(displayedToast) or type(displayedToast) ~= "table"
			or (issecrettable and issecrettable(displayedToast)) or (canaccesstable and not canaccesstable(displayedToast)) then
			return
		end
		local guid = displayedToast.guid
		if BFL:IsSecret(guid) or not guid then
			return
		end
		-- ToggleQuickJoinPanel is redirected to BetterFriendlist. Blizzard 12.1
		-- subsequently selects its hidden SocialUI frame, so mirror that selection
		-- into BFL after the protected click handler has completed.
		self:SelectGroup(guid)
		if C_Timer and C_Timer.After then
			C_Timer.After(0, function()
				self:ScrollToGroup(guid)
			end)
		else
			self:ScrollToGroup(guid)
		end
	end)
	self.toastSelectionBridgeInstalled = true
	return true
end

function QuickJoin:OnSocialQueueUpdate(groupGUID, numAddedItems)
	if not BetterFriendsFrame or not BetterFriendsFrame:IsShown() then
		if groupGUID then
			self.groupCache[groupGUID] = nil
		end
		needsRefreshOnShow = true
		needsRenderOnShow = true
		return
	end
	if self:IsCombinedPreviewActive() then
		self:Update()
		return
	end

	-- Specific group updated
	if groupGUID then
		-- Invalidate cache for this group
		self.groupCache[groupGUID] = nil

		-- Check if group still exists
		local groupInfo = self:GetGroupInfo(groupGUID)
		if not groupInfo or not groupInfo.canJoin or groupInfo.numQueues == 0 then
			-- Group no longer available, remove from list
			for i, guid in ipairs(self.availableGroups) do
				if guid == groupGUID then
					table.remove(self.availableGroups, i)
					break
				end
			end

			-- Edge Case: Deselect group if it was selected and disappeared
			if self.selectedGUID == groupGUID then
				self:SelectGroup(nil)
			end
		end
	end

	-- Full update
	self:Update()
end

function QuickJoin:OnConfigUpdated()
	if self:IsCombinedPreviewActive() then
		return
	end

	-- Reload configuration
	if IsSocialQueueEnabled() and C_SocialQueue and C_SocialQueue.GetConfig then
		self.config = C_SocialQueue.GetConfig()
	end
end

function QuickJoin:OnSystemStatusUpdated()
	if self:IsCombinedPreviewActive() then
		self:Update(true)
		return
	end

	RefreshQuickJoinAvailability()
	if IsSocialQueueEnabled() and C_SocialQueue and C_SocialQueue.GetConfig then
		self.config = C_SocialQueue.GetConfig()
	else
		self:ClearLiveState()
		return
	end
	self:Update(true)
end

function QuickJoin:OnLFGListSearchResultUpdated(searchResultID)
	if self:IsCombinedPreviewActive() then
		return
	end

	if BFL:IsSecret(searchResultID) or not searchResultID then
		return
	end
	if not BetterFriendsFrame or not BetterFriendsFrame:IsShown() then
		self.hiddenLFGResultsChanged = true
		needsRefreshOnShow = true
		return
	end

	local matched = false
	for groupGUID, cached in pairs(self.groupCache) do
		local info = cached and cached.info
		if GetLFGListIDFromGroupInfo(info) == searchResultID then
			self.groupCache[groupGUID] = nil
			matched = true
		end
	end

	if matched then
		self.entriesCache = nil
		self.entriesCacheVersion = nil
		self:Update(true)
	end
end

function QuickJoin:OnGroupJoined()
	-- Player joined a group, update available groups
	self:Update()
end

function QuickJoin:OnGroupLeft()
	-- Player left a group, update available groups
	self:Update()
end

--[[ 
	Utility Functions 
]]

-- Get formatted group name for display
function QuickJoin:GetGroupDisplayName(groupGUID)
	-- Check for mock data first
	local mockGroup = self.mockGroups[groupGUID]
	if mockGroup then
		local leaderName = mockGroup.leaderName or ""
		local numMembers = mockGroup.numMembers or 1
		local color = "|cff00ff00" -- Green for mock groups

		if numMembers > 1 then
			return string.format("%s%s|r +%d", color, leaderName, numMembers - 1)
		else
			return string.format("%s%s|r", color, leaderName)
		end
	end

	if not IsSocialQueueEnabled() or not (C_SocialQueue and C_SocialQueue.GetGroupMembers) then
		return ""
	end

	local members = C_SocialQueue.GetGroupMembers(groupGUID)
	if not members or #members == 0 then
		return ""
	end

	-- Sort members (leader first)
	table.sort(members, function(a, b)
		return (a.isLeader or false) and not (b.isLeader or false)
	end)

	-- Get leader name
	if not members or #members == 0 or not members[1] then
		return ""
	end

	local leaderName = members[1].clubName or members[1].name or ""
	local color = "|cffffffff" -- Default white

	-- Try to determine relationship for color
	local accountInfo = C_BattleNet and C_BattleNet.GetAccountInfoByGUID and C_BattleNet.GetAccountInfoByGUID(members[1].guid)
	if accountInfo then
		color = FRIENDS_BNET_NAME_COLOR_CODE or "|cff82c5ff" -- BNet blue
	else
		local friendInfo = GetFriendInfoByGUID(members[1].guid)
		if friendInfo then
			color = FRIENDS_WOW_NAME_COLOR_CODE or "|cff00ff00" -- Friend green
		end
	end

	-- Format with extra players count
	if #members > 1 then
		leaderName = string.format("%s +%d", leaderName, #members - 1)
	end

	return string.format("%s%s|r", color, leaderName)
end

-- Get formatted queue name for display
function QuickJoin:GetQueueDisplayName(groupGUID)
	-- Check for mock data first
	local mockGroup = self.mockGroups[groupGUID]
	if mockGroup then
		return mockGroup.groupTitle or mockGroup.activityName or ""
	end

	if not IsSocialQueueEnabled() or not (C_SocialQueue and C_SocialQueue.GetGroupQueues) then
		return ""
	end

	local queues = C_SocialQueue.GetGroupQueues(groupGUID)
	if not queues or #queues == 0 or not queues[1] then
		return ""
	end

	-- Get queue name from first queue
	local queueName = ""
	local queueData = queues[1].queueData

	if queueData then
		if queueData.queueType == "lfglist" and queueData.lfgListID and C_LFGList and C_LFGList.GetActivityInfoTable then
			local activityInfo = C_LFGList.GetActivityInfoTable(queueData.lfgListID)
			if activityInfo then
				queueName = activityInfo.fullName or activityInfo.shortName or ""
			else
				queueName = ""
			end
		elseif queueData.queueType == "pvp" then
			queueName = L.ACTIVITY_PVP or "PvP"
		elseif queueData.queueType == "dungeon" then
			queueName = L.ACTIVITY_DUNGEON or "Dungeon"
		elseif queueData.queueType == "raid" then
			queueName = L.ACTIVITY_RAID or "Raid"
		else
			queueName = queueData.queueType or ""
		end
	end

	-- Add extra queue count if multiple
	if #queues > 1 then
		queueName = string.format("%s +%d", queueName, #queues - 1)
	end

	return queueName
end

--[[ 
	==========================================================================
	PROFESSIONAL MOCK SYSTEM (Debug/Testing)
	==========================================================================
	
	Purpose: Simulate Social Queue groups for testing Quick Join functionality
	without requiring actual friends to be online and in groups.
	
	Design Principles:
	1. Mock data follows EXACT Blizzard API structure (C_SocialQueue)
	2. Mock groups integrate seamlessly with real groups
	3. Dynamic updates simulate real-world scenarios (member joins/leaves)
	4. Event simulation for testing event handlers
	5. Comprehensive presets covering all queue types
	
	API Structure Reference:
	- C_SocialQueue.GetGroupInfo(guid) → canJoin, numQueues, needTank, needHealer, needDamage, isSoloQueueParty, questSessionActive, leaderGUID
	- C_SocialQueue.GetGroupMembers(guid) → {guid, clubId}[]
	- C_SocialQueue.GetGroupQueues(guid) → {clientID, eligible, needTank, needHealer, needDamage, isAutoAccept, queueData}[]
	
	QueueData Types:
	- "lfglist": LFG Finder groups (M+, raids) - has lfgListID
	- "lfg": LFG Dungeon Finder - has lfgIDs[]
	- "pvp": PvP queues - has battlefieldType, rated, teamSize
	- "petbattle": Pet Battle queue
	
	Commands:
	- /bflqj mock           - Create comprehensive test data
	- /bflqj mock dungeon   - Create dungeon-specific mocks
	- /bflqj mock pvp       - Create PvP-specific mocks
	- /bflqj mock raid      - Create raid-specific mocks
	- /bflqj mock stress    - Create 50+ groups for stress testing
	- /bflqj add <params>   - Add custom mock group
	- /bflqj event <type>   - Simulate events (add, remove, update)
	- /bflqj list           - List all mock groups
	- /bflqj clear          - Remove all mock groups
]]

-- ============================================
-- MOCK SYSTEM CONSTANTS
-- ============================================

local MOCK_PREFIX = "MockGroup-"

-- Realistic player names (from WoW lore characters)
local MOCK_PLAYER_NAMES = {
	-- Alliance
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
	-- Horde
	"Thrall",
	"Sylvanas",
	"Baine",
	"Lor'themar",
	"Thalyssra",
	"Gazlowe",
	"Ji",
	"Rokhan",
	"Geya'rah",
	"Calia",
	"Eitrigg",
	"Saurfang",
	"Vol'jin",
	"Rexxar",
	-- Neutral
	"Chromie",
	"Wrathion",
	"Alexstrasza",
	"Ysera",
	"Nozdormu",
	"Kalecgos",
	"VeryLongNamePleaseTruncateMeCorrectlyOrResizeMeIfYouCanDoThatWithoutBreakingLayout",
}

-- Realistic activity names by type
local MOCK_ACTIVITIES = {
	lfglist_mythicplus = {
		{ "M+ Gruppe sucht DD", "Mythic+ Dungeon", "Need experienced DPS, voice preferred" },
		{ "NW +22 Timing Run", "Mythic+ Dungeon", "2.8k+ rio, have route" },
		{ "Mists Weekly - Chill", "Mythic+ Dungeon", "No timer pressure, all welcome" },
		{ "Keys for Vault", "Mythic+ Dungeon", "Any level, just for vault slots" },
		{ "CoS +20 Push", "Mythic+ Dungeon", "Going for KSH, need good players" },
		{ "BRH Fortified Farm", "Mythic+ Dungeon", "Quick runs, know the dungeon" },
		{ "Atal'Dazar +18", "Mythic+ Dungeon", "Learning route, be patient" },
		{ "Stonevault +25 Title", "Mythic+ Dungeon", "0.1% title push, 3k+ only" },
		{
			"ThisIsAVeryLongSocialQueueTitleThatIdeallyShouldTruncateOrWrapCorrectlyInTheList",
			"Mythic+ Dungeon",
			"Testing long names in Social Queue",
		},
	},
	lfglist_raid = {
		{ "Nerub-ar Palace Normal", "Raid", "Full clear, new players welcome" },
		{ "NaP Heroic - AOTC Run", "Raid", "Link AOTC or 580+ ilvl" },
		{ "Queen Ansurek Only", "Raid", "Farm boss, know mechanics" },
		{ "Palace Mythic Progress", "Raid", "Guild run, need 1 healer" },
		{ "AnotherVeryLongRaidTitleForTestingTruncationInTheSocialQueueListLayout", "Raid", "Testing long raid names" },
	},
	lfg_dungeon = {
		{ "Random Heroic", "Heroic Dungeon" },
		{ "Normal Dungeon", "Normal Dungeon" },
		{ "Timewalking", "Timewalking Dungeon" },
		{ "Follower Dungeon", "Follower Dungeon" },
	},
	pvp = {
		{ "RBG 2400+ Push", "Rated Battleground", "Voice required, have strats" },
		{ "Casual BGs", "Battleground", "Just for fun, no ragers" },
		{ "Arena 3v3 Practice", "Arena", "Learning comps, be chill" },
		{ "Solo Shuffle Warmup", "Solo Shuffle", "Getting games in" },
		{ "Epic BG Group", "Epic Battleground", "AV/IoC farm" },
	},
}

-- Class data for realistic members
local MOCK_CLASSES = {
	{ name = "WARRIOR", icon = "Interface\\Icons\\ClassIcon_Warrior", roles = { "TANK", "DAMAGER" } },
	{ name = "PALADIN", icon = "Interface\\Icons\\ClassIcon_Paladin", roles = { "TANK", "HEALER", "DAMAGER" } },
	{ name = "HUNTER", icon = "Interface\\Icons\\ClassIcon_Hunter", roles = { "DAMAGER" } },
	{ name = "ROGUE", icon = "Interface\\Icons\\ClassIcon_Rogue", roles = { "DAMAGER" } },
	{ name = "PRIEST", icon = "Interface\\Icons\\ClassIcon_Priest", roles = { "HEALER", "DAMAGER" } },
	{ name = "DEATHKNIGHT", icon = "Interface\\Icons\\ClassIcon_DeathKnight", roles = { "TANK", "DAMAGER" } },
	{ name = "SHAMAN", icon = "Interface\\Icons\\ClassIcon_Shaman", roles = { "HEALER", "DAMAGER" } },
	{ name = "MAGE", icon = "Interface\\Icons\\ClassIcon_Mage", roles = { "DAMAGER" } },
	{ name = "WARLOCK", icon = "Interface\\Icons\\ClassIcon_Warlock", roles = { "DAMAGER" } },
	{ name = "MONK", icon = "Interface\\Icons\\ClassIcon_Monk", roles = { "TANK", "HEALER", "DAMAGER" } },
	{ name = "DRUID", icon = "Interface\\Icons\\ClassIcon_Druid", roles = { "TANK", "HEALER", "DAMAGER" } },
	{ name = "DEMONHUNTER", icon = "Interface\\Icons\\ClassIcon_DemonHunter", roles = { "TANK", "DAMAGER" } },
	{ name = "EVOKER", icon = "Interface\\Icons\\ClassIcon_Evoker", roles = { "HEALER", "DAMAGER" } },
}

local function GetMockLFGListDisplayType(kind)
	local displayTypes = Enum and Enum.LFGListDisplayType
	if kind == "class" then
		return displayTypes and displayTypes.ClassEnumerate or 2
	elseif kind == "role" then
		return displayTypes and displayTypes.RoleEnumerate or 1
	elseif kind == "hide" then
		return displayTypes and displayTypes.HideAll or 3
	elseif kind == "player" then
		return displayTypes and displayTypes.PlayerCount or 4
	end

	return displayTypes and displayTypes.RoleCount or 0
end

-- ============================================
-- MOCK SYSTEM STATE
-- ============================================
-- Note: QuickJoin.mockGroups is initialized at module top (line ~40)

QuickJoin.mockUpdateTimer = nil -- Timer for dynamic updates
QuickJoin.mockEventQueue = {} -- Queued events for simulation
QuickJoin.mockConfig = {
	dynamicUpdates = true, -- Enable/disable member count changes
	updateInterval = 3.0, -- Seconds between dynamic updates
	eventSimulation = false, -- Simulate SOCIAL_QUEUE events
}

-- ============================================
-- MOCK GROUP CREATION
-- ============================================

--[[
	Generate a unique mock GUID that follows WoW GUID format
	Real format: "Player-ServerID-PlayerID" or "Party-0-GroupID"
]]
local function GenerateMockGUID()
	-- Use smaller random range to avoid integer overflow (Lua max ~2^31)
	return string.format("%s%d-%08X", MOCK_PREFIX, GetServerTime() % 100000, math.random(0x10000000, 0x7FFFFFFF))
end

--[[
	Generate a mock player GUID
	Real format: "Player-ServerID-PlayerID"
]]
local function GenerateMockPlayerGUID()
	-- Use smaller random range to avoid integer overflow (Lua max ~2^31)
	return string.format("Player-%05d-%08X", math.random(1, 99999), math.random(0x10000000, 0x7FFFFFFF))
end

--[[
	Create mock members array following Blizzard API structure
	@param count: Number of members (1-40)
	@param leaderName: Name for the leader (first member)
	@return: Array of SocialQueuePlayerInfo objects
]]
local function CreateMockMembers(count, leaderName)
	local members = {}
	local usedNames = {}

	for i = 1, count do
		local name
		if i == 1 and leaderName then
			name = leaderName
		else
			-- Pick a unique random name
			repeat
				name = MOCK_PLAYER_NAMES[math.random(#MOCK_PLAYER_NAMES)]
			until not usedNames[name] or #usedNames >= #MOCK_PLAYER_NAMES
		end
		usedNames[name] = true

		-- Create member following exact Blizzard structure
		members[i] = {
			guid = GenerateMockPlayerGUID(),
			clubId = nil, -- Only set for community members
			-- BetterFriendlist extensions (for display)
			name = name,
			memberName = name,
		}
	end

	return members
end

local function CreateMockTooltipMembers(memberDefinitions, memberCount)
	if type(memberDefinitions) ~= "table" then
		return nil
	end

	if #memberDefinitions ~= memberCount then
		return nil
	end

	local members = {}
	for i = 1, memberCount do
		local definition = memberDefinitions[i]
		if type(definition) ~= "table" then
			return nil
		end

		members[i] = {
			assignedRole = definition.assignedRole or definition.role or "DAMAGER",
			classFilename = definition.classFilename or definition.class or "WARRIOR",
			className = definition.className or definition.classLocalized or definition.classFilename or "Warrior",
			specName = definition.specName or definition.specLocalized or "",
			isLeader = definition.isLeader == true,
			isLeaver = definition.isLeaver == true,
		}
	end

	return members
end

--[[
	Create mock queue data following Blizzard API structure
	@param queueType: "lfglist", "lfg", "pvp", "petbattle"
	@param activityName: Display name for the activity
	@param comment: Optional comment/description
	@param options: Additional options (needTank, needHealer, needDamage, rated, etc.)
	@return: SocialQueueGroupQueueInfo object
]]
local function CreateMockQueueData(queueType, activityName, comment, options)
	options = options or {}

	local queueData = {
		queueType = queueType,
	}

	if queueType == "lfglist" then
		-- LFG List (Group Finder) - has lfgListID and name
		queueData.lfgListID = math.random(100000, 999999)
		queueData.activityID = options.activityID or math.random(1000, 9999)
		queueData.activityDisplayType = options.activityDisplayType
		queueData.name = activityName -- Group title (shows in quotes)
		queueData.comment = comment or ""
	elseif queueType == "lfg" then
		-- LFG Dungeon Finder - has lfgIDs array
		queueData.lfgIDs = { math.random(1, 500) } -- Dungeon ID
	elseif queueType == "pvp" then
		-- PvP Queue
		queueData.battlefieldType = options.battlefieldType or "BATTLEGROUND"
		queueData.rated = options.rated or false
		queueData.teamSize = options.teamSize or 0
		queueData.mapName = activityName
	end

	return {
		clientID = math.random(10000, 99999),
		eligible = true,
		needTank = options.needTank ~= false,
		needHealer = options.needHealer ~= false,
		needDamage = options.needDamage ~= false,
		isAutoAccept = options.isAutoAccept or false,
		queueData = queueData,
	}
end

--[[
	Create a complete mock group with all required data
	@param params: Table with group parameters
	  - leaderName: Leader name (required)
	  - queueType: "lfglist", "lfg", "pvp" (default: "lfglist")
	  - activityName: Activity/group name (required)
	  - activityType: Type description for tooltip
	  - comment: Optional comment
	  - numMembers: 1-40 (default: random 1-5)
	  - needTank: boolean (default: true)
	  - needHealer: boolean (default: true)
	  - needDamage: boolean (default: true)
	@return: guid, groupData
]]
function QuickJoin:CreateMockGroup(params)
	params = params or {}

	-- Validate required params
	if not params.leaderName then
		params.leaderName = MOCK_PLAYER_NAMES[math.random(#MOCK_PLAYER_NAMES)]
	end
	if not params.activityName then
		params.activityName = "Test Group"
	end

	-- Generate unique GUID
	local guid = GenerateMockGUID()

	-- Create members
	local numMembers = params.numMembers or math.random(1, 5)
	numMembers = math.max(1, math.min(40, numMembers))
	local members = CreateMockMembers(numMembers, params.leaderName)

	-- Create queue data
	local queueType = params.queueType or "lfglist"
	local queues = {
		CreateMockQueueData(queueType, params.activityName, params.comment, {
			needTank = params.needTank,
			needHealer = params.needHealer,
			needDamage = params.needDamage,
			rated = params.rated,
			battlefieldType = params.battlefieldType,
			teamSize = params.teamSize,
			activityID = params.activityID,
			activityDisplayType = params.activityDisplayType,
		}),
	}
	local firstQueueData = queues[1] and queues[1].queueData
	local isCensored = (params.censored or params.lfgListCensored) and queueType == "lfglist"
	local revealedGroupTitle = params.revealedGroupTitle or params.originalGroupTitle or params.activityName
	local revealedActivityName = params.revealedActivityName or params.activityType
	local groupTitle = isCensored and GetCensoredLFGGroupRevealText() or params.activityName
	local activityName = isCensored and (params.activityType or params.activityName) or params.activityName
	local lfgListID = firstQueueData and firstQueueData.lfgListID
	local tooltipMembers = CreateMockTooltipMembers(params.tooltipMembers, numMembers)
	if isCensored and firstQueueData then
		firstQueueData.name = groupTitle
		firstQueueData.comment = nil
	end

	-- Build complete mock group following C_SocialQueue.GetGroupInfo structure
	local mockGroup = {
		-- Core API fields (match GetGroupInfo return values exactly)
		canJoin = true,
		numQueues = 1,
		needTank = params.needTank ~= false,
		needHealer = params.needHealer ~= false,
		needDamage = params.needDamage ~= false,
		isSoloQueueParty = false,
		questSessionActive = false,
		leaderGUID = members[1].guid,

		-- Extended data (from GetGroupMembers/GetGroupQueues)
		members = members,
		queues = queues,

		-- Calculated fields (for display)
		numMembers = numMembers,
		leaderName = params.leaderName,
		_mockLeaderName = params.leaderName,
		groupTitle = groupTitle,
		activityName = activityName, -- Prioritize specific name
		activityType = params.activityType, -- Store type for fallback logic
		activityDisplayType = params.activityDisplayType,
		activityIcon = params.icon, -- Allow nil to test resolution logic
		queueInfo = "",
		requestedToJoin = false,
		lfgListID = lfgListID,
		lfgListCensored = isCensored,
		canRevealCensoredLFG = isCensored,
		_revealedGroupTitle = revealedGroupTitle,
		_revealedActivityName = revealedActivityName,
		_revealedComment = params.comment,

		-- Mock metadata
		_isMock = true,
		_created = GetTime(),
		_queueType = queueType,
		_mockLFGListMembers = tooltipMembers,

		-- Fake role distribution for display
		numTanks = math.min(1, numMembers),
		numHealers = math.min(1, math.max(0, numMembers - 1)),
		numDPS = math.max(0, numMembers - 2),
	}

	-- Store mock group
	self.mockGroups[guid] = mockGroup
	self:RebuildMockMemberIndex()
	self:MarkMockGroupsChanged()

	-- BFL:DebugPrint(string.format("|cff00ff00QuickJoin Mock:|r Created '%s' (%s, %d members)",
	-- 	params.activityName, queueType, numMembers))

	return guid, mockGroup
end

--[[
	Remove a specific mock group
	@param guid: Group GUID to remove
	@return: true if removed, false if not found
]]
function QuickJoin:RemoveMockGroup(guid)
	if self.mockGroups[guid] then
		local name = self.mockGroups[guid].groupTitle or ""
		self.mockGroups[guid] = nil
		self:RebuildMockMemberIndex()
		self:MarkMockGroupsChanged()
		-- BFL:DebugPrint(string.format("|cff00ff00QuickJoin Mock:|r Removed '%s'", name))
		self:Update(true)
		return true
	end
	return false
end

--[[
	Clear all mock groups and stop timers
]]
function QuickJoin:ClearMockGroups()
	-- Stop dynamic update timer
	if self.mockUpdateTimer then
		self.mockUpdateTimer:Cancel()
		self.mockUpdateTimer = nil
	end

	-- Count and clear
	local count = 0
	for guid in pairs(self.mockGroups) do
		count = count + 1
	end

	wipe(self.mockGroups)
	wipe(self.mockMemberByGuid)
	self:MarkMockGroupsChanged()

	-- BFL:DebugPrint(string.format("|cff00ff00QuickJoin Mock:|r Cleared %d mock groups", count))
	AddChatMessage(string.format("|cff00ff00BFL QuickJoin:|r Cleared %d mock groups", count))

	self:Update(true)
end

-- ============================================
-- MOCK PRESETS
-- ============================================

--[[
	Create comprehensive mock data covering all scenarios
]]
function QuickJoin:CreateMockPreset_All()
	self:ClearMockGroups()

	-- M+ Groups (lfglist)
	for i, activity in ipairs(MOCK_ACTIVITIES.lfglist_mythicplus) do
		if i <= 5 then -- Limit to avoid overwhelming
			self:CreateMockGroup({
				leaderName = MOCK_PLAYER_NAMES[i],
				queueType = "lfglist",
				activityName = activity[1],
				activityType = activity[2],
				comment = activity[3],
				numMembers = math.random(1, 4),
				needTank = math.random() > 0.5,
				needHealer = math.random() > 0.5,
				needDamage = true,
				icon = 525134, -- Mythic+ Keystone
			})
		end
	end

	-- Raid Groups
	for i, activity in ipairs(MOCK_ACTIVITIES.lfglist_raid) do
		if i <= 2 then
			self:CreateMockGroup({
				leaderName = MOCK_PLAYER_NAMES[10 + i],
				queueType = "lfglist",
				activityName = activity[1],
				activityType = activity[2],
				comment = activity[3],
				numMembers = math.random(5, 15),
				needTank = true,
				needHealer = true,
				needDamage = true,
				icon = 1536895, -- User Selected: Raid
			})
		end
	end

	-- LFG Dungeon (lfg)
	for i, activity in ipairs(MOCK_ACTIVITIES.lfg_dungeon) do
		if i <= 2 then
			self:CreateMockGroup({
				leaderName = MOCK_PLAYER_NAMES[15 + i],
				queueType = "lfg",
				activityName = activity[1],
				activityType = activity[2],
				numMembers = math.random(1, 3),
				icon = 525134, -- Mythic+ Keystone
			})
		end
	end

	-- PvP Groups
	for i, activity in ipairs(MOCK_ACTIVITIES.pvp) do
		if i <= 2 then
			self:CreateMockGroup({
				leaderName = MOCK_PLAYER_NAMES[20 + i],
				queueType = "pvp",
				activityName = activity[1],
				activityType = activity[2],
				comment = activity[3],
				numMembers = math.random(1, 5),
				rated = i == 1,
				icon = 2056011, -- Honor Symbol
			})
		end
	end

	-- Fallback Icon Tests (Explicitly testing the fallback logic)
	-- 1. Dungeon Fallback (inv_relics_hourglass: 525134)
	self:CreateMockGroup({
		leaderName = "DungeonFallback",
		queueType = "lfg",
		activityName = "Fallback: Dungeon Icon",
		activityType = "Dungeon",
		icon = 525134, -- Mythic+ Keystone
		numMembers = 5,
	})

	-- 2. Raid Fallback (Achievement_Boss_CThun: 463432)
	self:CreateMockGroup({
		leaderName = "RaidFallback",
		queueType = "lfglist",
		activityName = "Fallback: Raid Icon",
		activityType = "Raid",
		icon = 463432, -- Skull/Boss
		numMembers = 20,
	})

	-- 3. PvP Fallback (pvpcurrency-honor-horde: 2056011)
	self:CreateMockGroup({
		leaderName = "PvPFallback",
		queueType = "pvp",
		activityName = "Fallback: PvP Icon",
		activityType = "Battleground",
		icon = 2056011, -- Honor Symbol
		numMembers = 10,
	})

	-- 4. Questing Fallback (inv_misc_map02: 1500869)
	self:CreateMockGroup({
		leaderName = "QuestFallback",
		queueType = "lfglist",
		activityName = "Fallback: Quest Icon",
		activityType = "Questing",
		icon = 1500869, -- Map/Exploration
		numMembers = 2,
	})

	-- 5. Custom Fallback (Achievement_Reputation_01: 237272)
	self:CreateMockGroup({
		leaderName = "CustomFallback",
		queueType = "lfglist",
		activityName = "Fallback: Custom Icon",
		activityType = "Custom",
		icon = 237272, -- Handshake/Social
		numMembers = 1,
	})

	-- Start dynamic updates
	self:StartMockDynamicUpdates()

	local count = 0
	for _ in pairs(self.mockGroups) do
		count = count + 1
	end
	AddChatMessage(string.format("|cff00ff00BFL QuickJoin:|r Created %d mock groups (dynamic updates enabled)", count))

	self:Update(true)
end

function QuickJoin:CreateMockPreset_Preview()
	self:ClearMockGroups()

	self:CreateMockGroup({
		leaderName = "Rosterlead",
		queueType = "lfglist",
		activityName = "Tooltip class roster preview",
		activityType = "Mythic+ Dungeon",
		comment = "Hover this card to review class and role rows.",
		numMembers = 5,
		needTank = false,
		needHealer = false,
		needDamage = true,
		icon = 525134,
		activityDisplayType = GetMockLFGListDisplayType("role"),
		tooltipMembers = {
			{ role = "TANK", class = "WARRIOR", className = "Warrior", specName = "Protection", isLeader = true },
			{ role = "HEALER", class = "PRIEST", className = "Priest", specName = "Holy" },
			{ role = "DAMAGER", class = "MAGE", className = "Mage", specName = "Frost" },
			{ role = "DAMAGER", class = "ROGUE", className = "Rogue", specName = "Subtlety" },
			{ role = "DAMAGER", class = "EVOKER", className = "Evoker", specName = "Devastation" },
		},
	})

	self:CreateMockGroup({
		leaderName = "Raidclasses",
		queueType = "lfglist",
		activityName = "Raid tooltip class comparison",
		activityType = "Raid",
		comment = "Includes a leaver marker and mixed roles.",
		numMembers = 8,
		needTank = true,
		needHealer = true,
		needDamage = true,
		icon = 1536895,
		activityDisplayType = GetMockLFGListDisplayType("class"),
		tooltipMembers = {
			{ role = "TANK", class = "DEATHKNIGHT", className = "Death Knight", specName = "Blood", isLeader = true },
			{ role = "TANK", class = "DEMONHUNTER", className = "Demon Hunter", specName = "Vengeance" },
			{ role = "HEALER", class = "DRUID", className = "Druid", specName = "Restoration" },
			{ role = "HEALER", class = "PALADIN", className = "Paladin", specName = "Holy" },
			{ role = "DAMAGER", class = "WARLOCK", className = "Warlock", specName = "Demonology" },
			{ role = "DAMAGER", class = "HUNTER", className = "Hunter", specName = "Marksmanship" },
			{ role = "DAMAGER", class = "SHAMAN", className = "Shaman", specName = "Elemental", isLeaver = true },
			{ role = "DAMAGER", class = "MONK", className = "Monk", specName = "Windwalker" },
		},
	})

	self:CreateMockGroup({
		leaderName = "Countfallback",
		queueType = "lfglist",
		activityName = "Tooltip count fallback comparison",
		activityType = "World Quest",
		comment = "Uses RoleCount display type, so it keeps the compact member count line.",
		numMembers = 4,
		needTank = true,
		needHealer = true,
		needDamage = true,
		icon = 409602,
		activityDisplayType = GetMockLFGListDisplayType("count"),
	})

	self:CreateMockGroup({
		leaderName = "Censorcheck",
		queueType = "lfglist",
		activityName = "Stonevault +12 chill key",
		activityType = "Mythic+ Dungeon",
		comment = "Hidden until the preview reveal action is clicked.",
		numMembers = 4,
		needTank = false,
		needHealer = true,
		needDamage = true,
		icon = 525134,
		censored = true,
	})

	AddChatMessage("|cff00ff00BFL QuickJoin:|r Created Quick Join tooltip preview groups")
	AddChatMessage("|cff888888Hover the Quick Join preview cards to compare class rows and the count fallback.|r")
	self:Update(true)
end

function QuickJoin:CreateMockPreset_12_1()
	self:ClearMockGroups()

	self:CreateMockGroup({
		leaderName = "Censorcheck",
		queueType = "lfglist",
		activityName = "Stonevault +12 chill key",
		activityType = "Mythic+ Dungeon",
		comment = "Hidden until the preview reveal action is clicked.",
		numMembers = 4,
		needTank = false,
		needHealer = true,
		needDamage = true,
		icon = 525134,
		censored = true,
	})

	self:CreateMockGroup({
		leaderName = "Reviewlead",
		queueType = "lfglist",
		activityName = "Manaforge Omega normal learning",
		activityType = "Raid",
		comment = "Censored raid listing for tooltip and context-menu testing.",
		numMembers = 13,
		needTank = true,
		needHealer = true,
		needDamage = true,
		icon = 1536895,
		censored = true,
	})

	self:CreateMockGroup({
		leaderName = "Visiblelead",
		queueType = "lfglist",
		activityName = "Visible comparison listing",
		activityType = "Mythic+ Dungeon",
		comment = "Normal, non-censored entry for side-by-side comparison.",
		numMembers = 3,
		needTank = true,
		needHealer = false,
		needDamage = true,
		icon = 525134,
	})

	self:CreateMockGroup({
		leaderName = "Longtitle",
		queueType = "lfglist",
		activityName = "ThisIsAVeryLong12Point1GroupFinderTitleForRevealAndTruncationTesting",
		activityType = "Raid",
		comment = "Long title comparison row for layout review.",
		numMembers = 18,
		needTank = false,
		needHealer = true,
		needDamage = true,
		icon = 1536895,
	})

	AddChatMessage("|cff00ff00BFL QuickJoin:|r Created Retail 12.1 PTR preview groups")
	self:Update(true)
end

--[[
	Create dungeon-specific mocks
]]
function QuickJoin:CreateMockPreset_Dungeon()
	self:ClearMockGroups()

	for i, activity in ipairs(MOCK_ACTIVITIES.lfglist_mythicplus) do
		self:CreateMockGroup({
			leaderName = MOCK_PLAYER_NAMES[i],
			queueType = "lfglist",
			activityName = activity[1],
			activityType = activity[2],
			comment = activity[3],
			numMembers = math.random(1, 4),
			icon = 525134, -- Mythic+ Keystone
		})
	end

	for i, activity in ipairs(MOCK_ACTIVITIES.lfg_dungeon) do
		self:CreateMockGroup({
			leaderName = MOCK_PLAYER_NAMES[10 + i],
			queueType = "lfg",
			activityName = activity[1],
			activityType = activity[2],
			numMembers = math.random(1, 4),
			icon = 525134, -- Mythic+ Keystone
		})
	end

	self:StartMockDynamicUpdates()

	local count = 0
	for _ in pairs(self.mockGroups) do
		count = count + 1
	end
	AddChatMessage(string.format("|cff00ff00BFL QuickJoin:|r Created %d dungeon mock groups", count))

	self:Update(true)
end

--[[
	Create PvP-specific mocks
]]
function QuickJoin:CreateMockPreset_PvP()
	self:ClearMockGroups()

	for i, activity in ipairs(MOCK_ACTIVITIES.pvp) do
		self:CreateMockGroup({
			leaderName = MOCK_PLAYER_NAMES[i],
			queueType = "pvp",
			activityName = activity[1],
			activityType = activity[2],
			comment = activity[3],
			numMembers = math.random(1, 10),
			rated = i <= 2,
			icon = 2056011, -- Honor Symbol
		})
	end

	self:StartMockDynamicUpdates()

	local count = 0
	for _ in pairs(self.mockGroups) do
		count = count + 1
	end
	AddChatMessage(string.format("|cff00ff00BFL QuickJoin:|r Created %d PvP mock groups", count))

	self:Update(true)
end

--[[
	Create raid-specific mocks
]]
function QuickJoin:CreateMockPreset_Raid()
	self:ClearMockGroups()

	for i, activity in ipairs(MOCK_ACTIVITIES.lfglist_raid) do
		self:CreateMockGroup({
			leaderName = MOCK_PLAYER_NAMES[i],
			queueType = "lfglist",
			activityName = activity[1],
			activityType = activity[2],
			comment = activity[3],
			numMembers = math.random(5, 25),
			icon = 1536895, -- User Selected: Raid
		})
	end

	self:StartMockDynamicUpdates()

	local count = 0
	for _ in pairs(self.mockGroups) do
		count = count + 1
	end
	AddChatMessage(string.format("|cff00ff00BFL QuickJoin:|r Created %d raid mock groups", count))

	self:Update(true)
end

--[[
	Create mock groups to test all fallback icons
]]
function QuickJoin:CreateMockPreset_Icons()
	self:ClearMockGroups()

	-- 1. Dungeon Fallback (Keystone: 525134)
	self:CreateMockGroup({
		leaderName = "DungeonFallback",
		queueType = "lfg",
		activityName = "Fallback: Dungeon",
		activityType = "Dungeon",
		icon = 525134,
		numMembers = 5,
	})

	-- 2. Raid Fallback (User Selected: 1536895)
	self:CreateMockGroup({
		leaderName = "RaidFallback",
		queueType = "lfglist",
		activityName = "Fallback: Raid",
		activityType = "Raid",
		icon = 1536895,
		numMembers = 20,
	})

	-- 3. PvP Fallback (User Selected: 236396)
	self:CreateMockGroup({
		leaderName = "PvPFallback",
		queueType = "pvp",
		activityName = "Fallback: PvP",
		activityType = "Battleground",
		icon = 236396,
		numMembers = 10,
	})

	-- 4. Questing Fallback (User Selected: 409602)
	self:CreateMockGroup({
		leaderName = "QuestFallback",
		queueType = "lfglist",
		activityName = "Fallback: Questing",
		activityType = "Questing",
		icon = 409602,
		numMembers = 2,
	})

	-- 5. Custom Fallback (User Selected: 134149)
	self:CreateMockGroup({
		leaderName = "CustomFallback",
		queueType = "lfglist",
		activityName = "Fallback: Custom",
		activityType = "Custom",
		icon = 134149,
		numMembers = 1,
	})

	-- 6. Default Question Mark (INV_Misc_QuestionMark: 134400)
	-- This is the ultimate fallback if no icon is set
	self:CreateMockGroup({
		leaderName = "UltimateFallback",
		queueType = "lfglist",
		activityName = "Fallback: Default",
		activityType = "Unknown",
		icon = 134400,
		numMembers = 3,
	})

	AddChatMessage("|cff00ff00BFL QuickJoin:|r " .. BFL.L.QJ_MOCK_CREATED_FALLBACK)

	self:Update(true)
end

--[[
	Create many groups for stress testing scrollbar
]]
function QuickJoin:CreateMockPreset_Stress()
	self:ClearMockGroups()

	local definitions = {
		-- Raid Valid (Should find icon via EJ lookup)
		{
			leaderName = "RaidLeader",
			queueType = "lfglist",
			activityName = "Molten Core", -- Valid EJ Name (Classic Raid)
			activityType = "Raid",
			comment = "Valid Raid Activity (EJ Lookup)",
			icon = nil, -- Force lookup
		},
		-- Raid Valid 2 (Should find icon via EJ lookup)
		{
			leaderName = "RaidLeader2",
			queueType = "lfglist",
			activityName = "Throne of the Four Winds", -- Valid EJ Name
			activityType = "Raid",
			comment = "Valid Raid Activity 2 (EJ Lookup)",
			icon = nil, -- Force lookup
		},
		-- Raid Fallback (Should fallback to generic Raid icon)
		{
			leaderName = "RaidFallback",
			queueType = "lfglist",
			activityName = "Unknown Raid Activity",
			activityType = "Raid",
			comment = "Fallback Raid Icon",
			icon = nil, -- Force lookup
		},
		-- M+ Valid (Should find icon via EJ lookup)
		{
			leaderName = "DungeonLeader",
			queueType = "lfglist",
			activityName = "The Stonevault", -- Valid EJ Name (TWW Dungeon)
			activityType = "Mythic+ Dungeon",
			comment = "Valid Dungeon Activity (EJ Lookup)",
			icon = nil, -- Force lookup
		},
		-- Dungeon Valid 2 (Should find icon via EJ lookup)
		{
			leaderName = "DungeonLeader2",
			queueType = "lfglist",
			activityName = "End Time", -- Valid EJ Name
			activityType = "Dungeon",
			comment = "Valid Dungeon Activity 2 (EJ Lookup)",
			icon = nil, -- Force lookup
		},
		-- M+ Fallback (Should fallback to generic Dungeon icon)
		{
			leaderName = "DungeonFallback",
			queueType = "lfglist",
			activityName = "Unknown Dungeon Activity",
			activityType = "Dungeon",
			comment = "Fallback Dungeon Icon",
			icon = nil, -- Force lookup
		},
		-- PvP Valid (Should find icon via EJ lookup if exists, or fallback)
		{
			leaderName = "PvPLeader",
			queueType = "pvp",
			activityName = "Warsong Gulch",
			activityType = "Battleground",
			comment = "Valid PvP Activity",
			icon = nil, -- Force lookup
		},
		-- PvP Fallback
		{
			leaderName = "PvPFallback",
			queueType = "pvp",
			activityName = "Unknown PvP",
			activityType = "PvP",
			comment = "Fallback PvP Icon",
			icon = nil, -- Force lookup
		},
	}

	-- Create 50 groups
	for i = 1, 50 do
		local defIndex = ((i - 1) % #definitions) + 1
		local def = definitions[defIndex]

		self:CreateMockGroup({
			leaderName = def.leaderName .. i,
			queueType = def.queueType,
			activityName = def.activityName,
			activityType = def.activityType,
			comment = def.comment,
			numMembers = math.random(1, 5),
			icon = def.icon,
		})
	end

	-- Don't enable dynamic updates for stress test (too much CPU)

	AddChatMessage("|cff00ff00BFL QuickJoin:|r " .. BFL.L.QJ_MOCK_CREATED_STRESS)

	self:Update(true)
end

-- ============================================
-- DYNAMIC UPDATE SYSTEM
-- ============================================

--[[
	Start timer for dynamic mock updates (simulates real activity)
]]
function QuickJoin:StartMockDynamicUpdates()
	-- Stop existing timer
	if self.mockUpdateTimer then
		self.mockUpdateTimer:Cancel()
	end

	self.mockUpdateTimer = C_Timer.NewTicker(self.mockConfig.updateInterval, function()
		self:ProcessMockDynamicUpdate()
	end)

	-- BFL:DebugPrint("|cff00ff00QuickJoin Mock:|r Dynamic updates started")
end

--[[
	Process one cycle of dynamic updates
]]
function QuickJoin:ProcessMockDynamicUpdate()
	if not self.mockConfig.dynamicUpdates then
		return
	end

	local updated = false

	for guid, group in pairs(self.mockGroups) do
		-- 30% chance to change member count
		if math.random() < 0.3 then
			local maxMembers = group._queueType == "lfglist"
					and (group.activityName and group.activityName:find("Raid") and 25 or 5)
				or 5
			local newCount = math.random(1, maxMembers)

			if newCount ~= group.numMembers then
				-- Update member count
				group.numMembers = newCount

				-- Rebuild members array
				group.members = CreateMockMembers(newCount, group.leaderName)
				group.leaderGUID = group.members[1].guid

				updated = true
				-- BFL:DebugPrint(string.format("|cff00ff00Mock Update:|r %s: %d members",
				-- 	group.leaderName, newCount))
			end
		end

		-- 10% chance to change role requirements
		if math.random() < 0.1 then
			group.needTank = math.random() > 0.3
			group.needHealer = math.random() > 0.3
			group.needDamage = math.random() > 0.2
			if group.queues and group.queues[1] then
				group.queues[1].needTank = group.needTank
				group.queues[1].needHealer = group.needHealer
				group.queues[1].needDamage = group.needDamage
			end
			updated = true
		end
	end

	if updated then
		self:MarkMockGroupsChanged()
		self:Update(true)
	end
end

-- ============================================
-- EVENT SIMULATION
-- ============================================

--[[
	Simulate SOCIAL_QUEUE_UPDATE event
	@param eventType: "group_added", "group_removed", "group_updated"
]]
function QuickJoin:SimulateMockEvent(eventType)
	if eventType == "group_added" then
		-- Add a random new group
		local activity = MOCK_ACTIVITIES.lfglist_mythicplus[math.random(#MOCK_ACTIVITIES.lfglist_mythicplus)]
		self:CreateMockGroup({
			leaderName = MOCK_PLAYER_NAMES[math.random(#MOCK_PLAYER_NAMES)],
			queueType = "lfglist",
			activityName = activity[1],
			activityType = activity[2],
			comment = activity[3],
			numMembers = math.random(1, 4),
		})
		AddChatMessage("|cff00ff00BFL QuickJoin:|r " .. BFL.L.QJ_SIM_ADDED)
	elseif eventType == "group_removed" then
		-- Remove a random group
		local guids = {}
		for guid in pairs(self.mockGroups) do
			table.insert(guids, guid)
		end
		if #guids > 0 then
			local guid = guids[math.random(#guids)]
			self:RemoveMockGroup(guid)
			AddChatMessage("|cff00ff00BFL QuickJoin:|r " .. BFL.L.QJ_SIM_REMOVED)
		else
			AddChatMessage("|cffff8800BFL QuickJoin:|r " .. BFL.L.QJ_ERR_NO_GROUPS_REMOVE)
		end
	elseif eventType == "group_updated" then
		-- Update a random group
		local guids = {}
		for guid in pairs(self.mockGroups) do
			table.insert(guids, guid)
		end
		if #guids > 0 then
			local guid = guids[math.random(#guids)]
			local group = self.mockGroups[guid]
			group.numMembers = math.random(1, 5)
			group.members = CreateMockMembers(group.numMembers, group.leaderName)
			self:MarkMockGroupsChanged()
			AddChatMessage(
				"|cff00ff00BFL QuickJoin:|r "
					.. string.format(BFL.L.QJ_SIM_UPDATED_FMT, group.leaderName, group.numMembers)
			)
		else
			AddChatMessage("|cffff8800BFL QuickJoin:|r " .. BFL.L.QJ_ERR_NO_GROUPS_UPDATE)
		end
	end

	self:Update(true)
end

-- ============================================
-- SLASH COMMAND HANDLER
-- ============================================

-- Both spellings use the same Quick Join QA commands.
SLASH_BFLQUICKJOIN1 = "/bflqj"
SLASH_BFLQUICKJOIN2 = "/bflquickjoin"
SlashCmdList["BFLQUICKJOIN"] = function(msg)
	local args = {}
	for word in msg:gmatch("%S+") do
		table.insert(args, word)
	end

	local cmd = args[1] and args[1]:lower() or "help"

	if cmd == "mock" then
		local subCmd = args[2] and args[2]:lower() or "all"

		if subCmd == "dungeon" or subCmd == "m+" or subCmd == "mythic" then
			QuickJoin:CreateMockPreset_Dungeon()
		elseif subCmd == "pvp" or subCmd == "arena" or subCmd == "bg" then
			QuickJoin:CreateMockPreset_PvP()
		elseif subCmd == "raid" then
			QuickJoin:CreateMockPreset_Raid()
		elseif subCmd == "preview" or subCmd == "tooltip" or subCmd == "classes" then
			QuickJoin:CreateMockPreset_Preview()
		elseif subCmd == "12.1" or subCmd == "121" or subCmd == "midnight" or subCmd == "censored" then
			QuickJoin:CreateMockPreset_12_1()
		elseif subCmd == "stress" or subCmd == "many" then
			QuickJoin:CreateMockPreset_Stress()
		elseif subCmd == "icons" or subCmd == "fallback" then
			QuickJoin:CreateMockPreset_Icons()
		else
			QuickJoin:CreateMockPreset_All()
		end
	elseif cmd == "add" then
		-- /bflqj add <leader> <activity> [members]
		local leaderName = args[2] or "TestPlayer"
		local activityName = args[3] or "Custom Group"
		local numMembers = tonumber(args[4]) or 2

		QuickJoin:CreateMockGroup({
			leaderName = leaderName,
			activityName = activityName,
			numMembers = numMembers,
		})
		QuickJoin:Update(true)
		AddChatMessage(
			"|cff00ff00BFL QuickJoin:|r "
				.. string.format(BFL.L.QJ_ADDED_GROUP_FMT, leaderName, activityName, numMembers)
		)
	elseif cmd == "event" then
		local eventType = args[2] and args[2]:lower() or "help"

		if eventType == "add" or eventType == "added" then
			QuickJoin:SimulateMockEvent("group_added")
		elseif eventType == "remove" or eventType == "removed" then
			QuickJoin:SimulateMockEvent("group_removed")
		elseif eventType == "update" or eventType == "updated" then
			QuickJoin:SimulateMockEvent("group_updated")
		else
			AddChatMessage(BFL.L.QJ_EVENT_COMMANDS)
			AddChatMessage("  |cffffcc00/bflqj event add|r - " .. BFL.L.QJ_HELP_CMD_ADD_DESC)
			AddChatMessage("  |cffffcc00/bflqj event remove|r - " .. BFL.L.QJ_HELP_CMD_REMOVE_DESC)
			AddChatMessage("  |cffffcc00/bflqj event update|r - " .. BFL.L.QJ_HELP_CMD_UPDATE_DESC)
		end
	elseif cmd == "clear" then
		QuickJoin:ClearMockGroups()
	elseif cmd == "list" then
		AddChatMessage(BFL.L.QJ_LIST_HEADER)
		local count = 0
		for guid, group in pairs(QuickJoin.mockGroups) do
			count = count + 1
			local queueType = group._queueType or "unknown"
			AddChatMessage(
				string.format(
					"  %d. |cff00ff00%s|r - %s (%s, %d members)",
					count,
					group.leaderName,
					group.groupTitle,
					queueType,
					group.numMembers
				)
			)
		end
		if count == 0 then
			AddChatMessage("  |cff888888" .. BFL.L.QJ_NO_GROUPS_HINT .. "|r")
		end
	elseif cmd == "config" then
		local setting = args[2] and args[2]:lower()
		local value = args[3]

		if setting == "dynamic" then
			QuickJoin.mockConfig.dynamicUpdates = (value == "on" or value == "true" or value == "1")
			AddChatMessage(
				"|cff00ff00BFL QuickJoin:|r "
					.. string.format(BFL.L.RAID_DYN_UPDATES, QuickJoin.mockConfig.dynamicUpdates and "ON" or "OFF")
			)
		elseif setting == "interval" then
			local interval = tonumber(value) or 3.0
			QuickJoin.mockConfig.updateInterval = math.max(1.0, interval)
			AddChatMessage(
				"|cff00ff00BFL QuickJoin:|r "
					.. string.format(BFL.L.RAID_UPDATE_INTERVAL, QuickJoin.mockConfig.updateInterval)
			)
		else
			AddChatMessage(BFL.L.QJ_CONFIG_HEADER)
			AddChatMessage(
				string.format(BFL.L.RAID_DYN_UPDATES_STATUS, QuickJoin.mockConfig.dynamicUpdates and "ON" or "OFF")
			)
			AddChatMessage(string.format(BFL.L.RAID_UPDATE_INTERVAL_STATUS, QuickJoin.mockConfig.updateInterval))
			AddChatMessage("")
			AddChatMessage("  |cffffcc00/bflqj config dynamic <on/off>|r")
			AddChatMessage("  |cffffcc00/bflqj config interval <seconds>|r")
		end
	else
		-- Help
		AddChatMessage(BFL.L.CORE_HELP_QJ_COMMANDS)
		AddChatMessage("")
		AddChatMessage(BFL.L.CORE_HELP_MOCK_COMMANDS)
		AddChatMessage(BFL.L.CORE_HELP_QJ_MOCK)
		AddChatMessage(BFL.L.CORE_HELP_QJ_DUNGEON)
		AddChatMessage(BFL.L.CORE_HELP_QJ_PVP)
		AddChatMessage(BFL.L.CORE_HELP_QJ_RAID)
		AddChatMessage("  |cffffffff/bflqj mock preview|r - Tooltip class rows")
		AddChatMessage("  |cffffffff/bflqj mock 12.1|r - Retail 12.1 PTR")
		AddChatMessage(BFL.L.QJ_MOCK_ICONS_HELP)
		AddChatMessage(BFL.L.CORE_HELP_QJ_STRESS)
		AddChatMessage("")
		AddChatMessage(BFL.L.RAID_HELP_MANAGEMENT)
		AddChatMessage(BFL.L.QJ_CMD_ADD_HELP)
		AddChatMessage(BFL.L.CORE_HELP_QJ_LIST)
		AddChatMessage(BFL.L.CORE_HELP_QJ_CLEAR)
		AddChatMessage("")
		AddChatMessage(BFL.L.RAID_HELP_EVENTS)
		AddChatMessage("  |cffffcc00/bflqj event add|r - " .. BFL.L.QJ_HELP_CMD_ADD_DESC)
		AddChatMessage("  |cffffcc00/bflqj event remove|r - " .. BFL.L.QJ_HELP_CMD_REMOVE_DESC)
		AddChatMessage("  |cffffcc00/bflqj event update|r - " .. BFL.L.QJ_HELP_CMD_UPDATE_DESC)
		AddChatMessage("")
		AddChatMessage(BFL.L.HELP_HEADER_CONFIGURATION)
		AddChatMessage(BFL.L.QJ_CMD_CONFIG_HELP)
		AddChatMessage("")
		AddChatMessage(BFL.L.QJ_EXT_FOOTER)
	end
end

--[[
	SelectGroup - Select a group for joining
	@param guid - Group GUID to select (nil to deselect)
]]
function QuickJoin:SelectGroup(guid)
	local oldGUID = self.selectedGUID
	self.selectedGUID = guid

	-- Update button visuals
	if oldGUID then
		self:UpdateButtonSelection(oldGUID, false)
	end
	if guid then
		self:UpdateButtonSelection(guid, true)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	end

	-- Update Join button state
	self:UpdateJoinButtonState()
end

--[[
	GetSelectedGroup - Get currently selected group
	@return guid - Selected group GUID or nil
]]
function QuickJoin:GetSelectedGroup()
	return self.selectedGUID
end

function QuickJoin:ScrollToGroup(guid)
	if not guid then
		return false
	end
	local scrollBox = self.retailScrollBox
	if scrollBox and scrollBox.ScrollToElementDataByPredicate then
		scrollBox:ScrollToElementDataByPredicate(function(elementData)
			return elementData and elementData.guid == guid
		end, ScrollBoxConstants and ScrollBoxConstants.AlignNearest, 0, true)
		return true
	end
	return false
end

--[[
	UpdateButtonSelection - Update a button's selection visual
	@param guid - Group GUID
	@param selected - true to mark selected, false to deselect
]]
function QuickJoin:UpdateButtonSelection(guid, selected)
	local button = self.selectedButtons[guid]
	if not button then return end
	if button.guid ~= guid or not button.entry or BFL:IsSecret(button.entry.guid) or button.entry.guid ~= guid then
		self.selectedButtons[guid] = nil
		return
	end
	if button.Selected then button.Selected:SetShown(selected) end
end

--[[
	UpdateJoinButtonState - Enable/disable Join button based on state
]]
function QuickJoin:UpdateJoinButtonState()
	local frame = BetterFriendsFrame and BetterFriendsFrame.QuickJoinFrame
	if not frame then
		return
	end

	local button = frame.ContentInset and frame.ContentInset.JoinQueueButton
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	if FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() and FriendsUI:GetSelectedSection() == "quick_join" then
		button = FriendsUI.root and FriendsUI.root.BottomActionBar and FriendsUI.root.BottomActionBar.AddFriendButton or button
	end
	if not button then
		return
	end
	button:SetText(JOIN_QUEUE or "Join Queue")

	if FriendsUI and FriendsUI.AreFriendsDisabled and FriendsUI:AreFriendsDisabled() then
		button:Disable()
		button.tooltip = ADDING_FRIENDS_DISABLED
		return
	end

	-- Check if in group
	if IsInGroup(LE_PARTY_CATEGORY_HOME) then
		button:Disable()
		button.tooltip = QUICK_JOIN_ALREADY_IN_PARTY
		return
	end

	-- Check if group selected
	if not self.selectedGUID then
		button:Disable()
		button.tooltip = nil
		return
	end

	-- Check if group still exists
	local groupInfo = self:GetGroupInfo(self.selectedGUID)
	if not groupInfo then
		button:Disable()
		button.tooltip = nil
		return
	end

	-- Enable button
	button:Enable()
	button.tooltip = nil

	-- Set button text based on activity type
	if groupInfo.lfgListInfo then
		button:SetText(SIGN_UP)
	else
		button:SetText(JOIN_QUEUE)
	end
end

--[[
	JoinQueue - Attempt to join the selected group
	Handles edge cases:
	- Group no longer exists
	- Already in a group
	- In combat lockdown
	- Missing dialog frames
]]
function QuickJoin:JoinQueue()
	if not self.selectedGUID then
		return
	end

	-- Edge Case: Group disappeared since selection
	local groupInfo = self:GetGroupInfo(self.selectedGUID)
	if not groupInfo then
		UIErrorsFrame:AddMessage(ERR_PARTY_NOT_FOUND or "Group is no longer available.", 1.0, 0.1, 0.1, 1.0)
		self:SelectGroup(nil)
		return
	end

	-- Edge Case: Already in a group (double-check, button should be disabled)
	if IsInGroup(LE_PARTY_CATEGORY_HOME) then
		UIErrorsFrame:AddMessage(ALREADY_IN_GROUP or "You are already in a group.", 1.0, 0.1, 0.1, 1.0)
		return
	end

	-- Edge Case: Combat lockdown (double-check, button should be disabled)
	if InCombatLockdown() then
		UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT or "Cannot join groups in combat.", 1.0, 0.1, 0.1, 1.0)
		return
	end

	-- Check if LFG List group
	local lfgListInfo = groupInfo.lfgListInfo
	local lfgListID = lfgListInfo and lfgListInfo.queueData and lfgListInfo.queueData.lfgListID
	if lfgListID then
		-- Show LFG List application dialog (Blizzard's native dialog)
		if LFGListApplicationDialog and LFGListApplicationDialog_Show then
			LFGListApplicationDialog_Show(LFGListApplicationDialog, lfgListID)
		else
			UIErrorsFrame:AddMessage("LFG List dialog not available.", 1.0, 0.1, 0.1, 1.0)
		end
	else
		-- Show role selection dialog for regular group (Blizzard's native QuickJoinRoleSelectionFrame)
		if QuickJoinRoleSelectionFrame and QuickJoinRoleSelectionFrame.ShowForGroup then
			QuickJoinRoleSelectionFrame:ShowForGroup(self.selectedGUID)
		else
			UIErrorsFrame:AddMessage("Role selection dialog not available.", 1.0, 0.1, 0.1, 1.0)
		end
	end
end

--[[
	OpenContextMenu - Show right-click context menu for a group
	@param guid - Group GUID
	@param anchorFrame - Frame to anchor menu to
]]
function QuickJoin:OpenContextMenu(guid, anchorFrame)
	if not guid then
		return
	end

	local groupInfo = self:GetGroupInfo(guid)
	if not groupInfo or not groupInfo.members or #groupInfo.members == 0 then
		return
	end

	-- Sort members to ensure the most relevant one is first (Friend/Leader)
	-- This mirrors Blizzard's behavior of showing the context menu for the primary friend
	BetterFriendlist_SortGroupMembers(groupInfo.members)

	-- Get first member (leader/friend) for context
	if not groupInfo.members[1] then
		return
	end
	local leaderInfo = groupInfo.members[1]
	if not leaderInfo then
		return
	end

	-- Create context menu
	local createContextMenu = BFL.CreateContextMenu
	if not createContextMenu then
		return
	end
	createContextMenu(anchorFrame, function(owner, rootDescription)
		-- Title: Leader name
		rootDescription:CreateTitle(leaderInfo.name or UNKNOWN)

		if CanRevealCensoredLFGGroup(groupInfo) then
			rootDescription:CreateButton(CENSORED_LFG_GROUP_SHOW or SHOW or "Show", function()
				self:RevealCensoredGroup(guid)
			end)
		end

		-- Whisper button
		rootDescription:CreateButton(WHISPER, function()
			if leaderInfo.playerLink then
				local link, text = LinkUtil.SplitLink(leaderInfo.playerLink)
				if BFL and BFL.SecureSetItemRef then
					BFL:SecureSetItemRef(link, text, "LeftButton")
				else
					SetItemRef(link, text, "LeftButton")
				end
			end
		end)
	end)
end

-- Export module
BFL.QuickJoin = QuickJoin
