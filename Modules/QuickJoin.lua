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
local RELATIONSHIP_CACHE_TTL = 0.5

local function IsReadableTable(value)
	return not BFL:IsSecret(value) and type(value) == "table"
		and not (issecrettable and issecrettable(value))
		and (not canaccesstable or canaccesstable(value))
end

local function ShouldMaskAccount(account)
	local privacy = BFL.StreamerMode
	if privacy and privacy.ShouldMaskFriend then return privacy:ShouldMaskFriend(account.friendLevel) end
	return privacy and privacy:IsActive()
end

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
	if IsReadableTable(accountInfo) then
		-- [STREAMER MODE CHECK]
		if ShouldMaskAccount(accountInfo) then
			local FL = BFL:GetModule("FriendsList")
			local safeName = L.UNKNOWN or UNKNOWN or "Unknown"
			if FL then
				local friendObj = {
					type = "bnet",
					friendLevel = accountInfo.friendLevel,
					name = accountInfo.accountName,
					accountName = accountInfo.accountName,
					battleTag = accountInfo.battleTag,
					note = BFL.FriendNotes.GetBNetDisplayNote(accountInfo),
					uid = guid,
				}
				local displayName = FL:GetDisplayName(friendObj)
				if not BFL:IsSecret(displayName) and type(displayName) == "string" and displayName ~= "" then
					safeName = displayName
				end
			end
			-- A player link can reveal the unmasked account name.
			return CacheAndReturnRelationship(
				guid, missingNameFallback, clubId, safeName, FRIENDS_BNET_NAME_COLOR_CODE, "bnfriend", nil
			)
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
								if IsReadableTable(clubInfo) and not BFL:IsSecret(clubInfo.name) and type(clubInfo.name) == "string" then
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
			queueData.comment = nil
			if not groupInfo.lfgListCensored and not groupInfo._hasSecretValues and queue.queueData then
				local comment = queue.queueData.comment
				if not BFL:IsSecret(comment) and type(comment) == "string" then queueData.comment = comment end
			end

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

local function CancelPendingUpdate(quickJoin)
	if quickJoin.updateTimer then
		quickJoin.updateTimer:Cancel()
		quickJoin.updateTimer = nil
	end
end

function QuickJoin:ClearLiveState()
	CancelPendingUpdate(self)
	self.lastUpdate = GetTime()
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

-- Render Classic QuickJoin cards

-- Initialize a card in the ScrollBox

-- Cleanup old cache entries (called every 5 minutes)
function QuickJoin:CleanupCache()
	local currentTime = GetTime()
	self.lastCacheCleanup = currentTime
	local maxAge = 300 -- 5 minutes
	for guid, cached in pairs(self.groupCache) do
		if currentTime - cached.timestamp > maxAge then
			self.groupCache[guid] = nil
		end
	end

	for key, relationship in pairs(self.relationshipCache) do
		if relationship.expires <= currentTime then self.relationshipCache[key] = nil end
	end
	for listingID, activity in pairs(self.activityInfoCache) do
		local group = self.groupCache[activity.groupGUID]
		if not group or GetLFGListIDFromGroupInfo(group.info) ~= listingID then
			self.activityInfoCache[listingID] = nil
		end
	end
end

function QuickJoin:OnNameMaskingChanged()
	-- A policy change must take effect before either of the normal cache TTLs.
	wipe(self.relationshipCache)
	wipe(self.groupCache)
	self.entriesCache = nil
	self.entriesCacheVersion = nil
	self:Update(true)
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

	-- A forced refresh absorbs queued events. Clear the handle before scanning
	-- so an event received during the scan can schedule a follow-up.
	if not forceUpdate then
		if self.updateTimer then return end
		self.updateTimer = C_Timer.NewTimer(0, function()
			self.updateTimer = nil
			self:Update(true)
		end)
		return
	end
	CancelPendingUpdate(self)

	self.lastUpdate = GetTime()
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

	-- Refresh current listings before pruning their fallback activity data.
	if not previewOnly and self.lastUpdate - (self.lastCacheCleanup or 0) >= 300 then
		self:CleanupCache()
	end

	-- Hidden updates can remove a group without firing the visible removal path.
	if self.selectedGUID and not sortOrderCache[self.selectedGUID] then
		self:SelectGroup(nil)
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

local function ReadListingField(info, value)
	if BFL:IsSecret(value) then
		if info then info._hasSecretValues = true end
		return nil
	end
	return value
end

-- Also used by the on-demand tooltip when it refreshes a listing.
local function GetPrimaryActivityID(queueData, result, info)
	local id = queueData and ReadListingField(info, queueData.activityID)
	if type(id) == "number" then return id end
	if not result then return nil end
	id = ReadListingField(info, result.activityID)
	if type(id) == "number" then return id end

	local ids = ReadListingField(info, result.activityIDs)
	if not ids then return nil end
	if not IsReadableTable(ids) then
		if info then info._hasSecretValues = true end
		return nil
	end
	local first = ReadListingField(info, ids[1])
	if type(first) == "number" then return first end
	for key, value in pairs(ids) do
		if not BFL:IsSecret(value) then
			if type(value) == "number" then return value end
			if not BFL:IsSecret(key) and type(key) == "number" then return key end
		elseif info then
			info._hasSecretValues = true
		end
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

	-- The sort and render passes can share one restricted read in this frame.
	-- Recheck partial data on the next refresh instead of waiting for the normal TTL.
	local now = GetTime()
	local cached = self.groupCache[groupGUID]
	if cached and (cached.timestamp == now or (not cached.info._hasSecretValues and now - cached.timestamp < 2.0)) then
		return cached.info
	end

	if
		not IsSocialQueueEnabled()
		or not C_SocialQueue
		or not C_SocialQueue.GetGroupInfo
		or not C_SocialQueue.GetGroupMembers
		or not C_SocialQueue.GetGroupQueues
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
				-- The same party can start a different listing during a restricted read.
				if previousInfo and GetLFGListIDFromGroupInfo(previousInfo) ~= queueData.lfgListID then
					previousInfo = nil
				end
				local savedActivity = self.activityInfoCache[queueData.lfgListID]
				if savedActivity and savedActivity.groupGUID ~= groupGUID then
					self.activityInfoCache[queueData.lfgListID] = nil
				end
				-- BFL:DebugPrint("QuickJoin Debug: Processing Group", groupGUID)
				-- BFL:DebugPrint("  QueueType:", queueData.queueType)
				-- BFL:DebugPrint("  LFGList ID:", queueData.lfgListID)

				-- For LFG List: Blizzard displays searchResultInfo.name (the custom group title)
				-- NOT the activity name! (QuickJoin.lua doesn't even use activities)
				local searchResultInfo = C_LFGList
					and C_LFGList.GetSearchResultInfo
					and C_LFGList.GetSearchResultInfo(queueData.lfgListID)

				-- Chat lockdown can restrict the entire table or individual fields.
				-- Never copy a restricted value into the sortable, cached group model.
				if not IsReadableTable(searchResultInfo) then
					if BFL:IsSecret(searchResultInfo) or type(searchResultInfo) == "table" then
						info._hasSecretValues = true
					end
					searchResultInfo = nil
				end
				if searchResultInfo then
					local censored = searchResultInfo.censored
					if BFL:IsSecret(searchResultInfo.searchResultID) or BFL:IsSecret(censored) then
						info._hasSecretValues = true
						info.groupTitle = GetCensoredLFGGroupName()
					elseif censored then
						info.lfgListCensored = true
						info.lfgListID = queueData.lfgListID
						info.canRevealCensoredLFG = CanRevealCensoredLFGSearchResult(queueData.lfgListID)
						info.groupTitle = info.canRevealCensoredLFG and GetCensoredLFGGroupRevealText() or GetCensoredLFGGroupName()
					else
						info.groupTitle = ReadListingField(info, searchResultInfo.name) or "LFG Group"
					end

					-- The social queue may only contain the leader. Preserve its readable
					-- data if the more complete listing details are restricted.
					info.numMembers = ReadListingField(info, searchResultInfo.numMembers) or info.numMembers
					local leaderName = ReadListingField(info, searchResultInfo.leaderName)
					if leaderName then
						local account = info.leaderGUID and C_BattleNet and C_BattleNet.GetAccountInfoByGUID
							and C_BattleNet.GetAccountInfoByGUID(info.leaderGUID)
						if not BFL:IsSecret(account) and not account then
							info.leaderName = leaderName
						end
					end
					info.leaderFactionGroup = ReadListingField(info, searchResultInfo.leaderFactionGroup)

					-- Get role distribution using C_LFGList.GetSearchResultMemberCounts
					-- Try even during secret mode (pcall) - the API might still work.
					-- If it fails, fall back to previously cached non-secret data.
					local gotRoleCounts = false
					local ok, memberCounts = false, nil
					if C_LFGList and C_LFGList.GetSearchResultMemberCounts then
						ok, memberCounts = pcall(C_LFGList.GetSearchResultMemberCounts, queueData.lfgListID)
					end
					if ok and IsReadableTable(memberCounts) then
						local t = ReadListingField(info, memberCounts.TANK)
						local h = ReadListingField(info, memberCounts.HEALER)
						local d = ReadListingField(info, memberCounts.DAMAGER)
						if type(t) == "number" and type(h) == "number" and type(d) == "number" then
							info.numTanks = t
							info.numHealers = h
							info.numDPS = d
							gotRoleCounts = true
						end
					elseif ok and (BFL:IsSecret(memberCounts) or type(memberCounts) == "table") then
						info._hasSecretValues = true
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

					local activityID = GetPrimaryActivityID(queueData, searchResultInfo, info)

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
								or { groupGUID = groupGUID }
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

					info.playstyle = ReadListingField(info, searchResultInfo.playstyle)
					if ReadListingField(info, searchResultInfo.autoAccept) then
						info.isAutoAccept = true
					end
				else
					-- BFL:DebugPrint("  SearchResult is NIL for ID:", queueData.lfgListID)
					-- Fallback if search result not available
					info.groupTitle = "LFG Group"

					-- Try to get activity name from queueData if available
					if not BFL:IsSecret(queueData.activityID) and queueData.activityID then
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
				local title, isRaid = self:ResolveQueueName(info.queues[1])
				info.groupTitle = title or "Dungeon Finder"
				if isRaid then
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

	-- Preserve known activity data while the listing is restricted.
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
		timestamp = now,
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
		local names, isRaid = {}, false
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
					elseif subtypeID == LFG_SUBTYPEID_RAID or subtypeID == LFG_SUBTYPEID_FLEXRAID then
						isRaid = true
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
			return table.concat(names, " + "), isRaid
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
	local function RefreshJoinEligibility()
		local frame = BetterFriendsFrame and BetterFriendsFrame.QuickJoinFrame
		if frame and frame:IsVisible() and self.UpdateJoinButtonState then self:UpdateJoinButtonState() end
	end
	BFL:RegisterEventCallback("PLAYER_REGEN_DISABLED", RefreshJoinEligibility, 10)
	BFL:RegisterEventCallback("PLAYER_REGEN_ENABLED", RefreshJoinEligibility, 10)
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
		if not IsReadableTable(displayedToast) then return end
		local guid = displayedToast.guid
		if BFL:IsSecret(guid) or not guid then
			return
		end
		-- ToggleQuickJoinPanel is redirected to BetterFriendlist. Blizzard 12.1
		-- subsequently selects its hidden SocialUI frame, so mirror that selection
		-- into BFL after the protected click handler has completed.
		self:SelectGroup(guid)
		if not self.ScrollToGroup then return end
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
	if IsReadableTable(accountInfo) then
		if ShouldMaskAccount(accountInfo) then
			leaderName = BetterFriendlist_GetRelationshipInfo(members[1].guid) or UNKNOWN or "Unknown"
		end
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

-- Load the internal commands only when invoked in a QA installation.
local function RunMockCommand(msg)
	if BFL:LoadOnDemandAddOn(BFL.DEVTOOLS_ADDON) and QuickJoin.RunMockCommand then
		QuickJoin:RunMockCommand(msg)
	end
end

SLASH_BFLQUICKJOIN1 = "/bflqj"
SLASH_BFLQUICKJOIN2 = "/bflquickjoin"
SlashCmdList.BFLQUICKJOIN = RunMockCommand

--[[
	SelectGroup - Select a group for joining
	@param guid - Group GUID to select (nil to deselect)
]]
function QuickJoin:SelectGroup(guid)
	local oldGUID = self.selectedGUID
	self.selectedGUID = guid

	-- Update button visuals
	if oldGUID and self.UpdateButtonSelection then
		self:UpdateButtonSelection(oldGUID, false)
	end
	if guid then
		if self.UpdateButtonSelection then self:UpdateButtonSelection(guid, true) end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	end

	-- Update Join button state
	if self.UpdateJoinButtonState then self:UpdateJoinButtonState() end
end

--[[
	GetSelectedGroup - Get currently selected group
	@return guid - Selected group GUID or nil
]]
function QuickJoin:GetSelectedGroup()
	return self.selectedGUID
end

--[[
	UpdateButtonSelection - Update a button's selection visual
	@param guid - Group GUID
	@param selected - true to mark selected, false to deselect
]]

--[[
	UpdateJoinButtonState - Enable/disable Join button based on state
]]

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

	-- Preview IDs must never open Blizzard dialogs for a real group.
	if self.mockGroups[self.selectedGUID] then
		return self:RequestToJoin(self.selectedGUID)
	end
	if groupInfo._isMock or self:IsCombinedPreviewActive() then return end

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

-- Export module
BFL.QuickJoin = QuickJoin

BFL.DeferredViewsSources = BFL.DeferredViewsSources or {}
BFL.DeferredViewsSources.QuickJoin = function()
	return GetScaledQuickJoinValue, IsModernSocialUIActive, L, QUICK_JOIN_CARD_BASE_HEIGHT
end

BFL.DeferredViewsSources.QuickJoinPresentation = function()
	return FormatQuickJoinLevel, GetCensoredLFGGroupName, GetSafePlayerInfoByGUID, GetScaledQuickJoinValue, IsModernSocialUIActive,
		L, MAX_NUM_DISPLAYED_QUEUES, QUICK_JOIN_ENTRY_NAME_SEPARATION, QUICK_JOIN_ENTRY_VERTICAL_PADDING, QUICK_JOIN_ROLE_ATLASES_BORDERLESS,
		QuickJoinEntry, IsReadableTable, GetPrimaryActivityID
end

BFL.DeferredViewsSources = BFL.DeferredViewsSources or {}
BFL.DeferredViewsSources.QuickJoinWindow = function()
	return BetterFriendlist_SortGroupMembers, CanRevealCensoredLFGSearchResult, GetLFGListIDFromGroupInfo,
		IsModernSocialUIActive
end

BFL.DeferredViewsSources.QuickJoinMocks = function()
	return GetCensoredLFGGroupRevealText
end
