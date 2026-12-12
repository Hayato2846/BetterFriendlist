local _, BFL = ...
local QuickJoin = BFL:GetModule("QuickJoin")
local GetCensoredLFGGroupRevealText = BFL.DeferredViewsSources.QuickJoinMocks()
BFL.DeferredViewsSources.QuickJoinMocks = nil

local function AddChatMessage(message)
	if DEFAULT_CHAT_FRAME and message then
		DEFAULT_CHAT_FRAME:AddMessage(message)
	end
end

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
function QuickJoin:RunMockCommand(msg)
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
