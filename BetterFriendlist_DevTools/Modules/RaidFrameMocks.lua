local _, BFL = ...
local RaidFrame = BFL:GetModule("RaidFrame")
local IsModernRaidLayout, SetModernRoleCountDisplay = BFL.DeferredViewsSources.RaidFrameMocks()
BFL.DeferredViewsSources.RaidFrameMocks = nil

-- ========================================
-- PROFESSIONAL MOCK SYSTEM (Debug/Testing)
-- ========================================
--[[
	Purpose: Simulate raid groups for testing RaidFrame functionality
	without requiring actual raid members.

	Design Principles:
	1. Mock data follows EXACT WoW raid structure
	2. Realistic player names, classes, and roles
	3. Dynamic updates simulate real raid activity
	4. Event simulation for testing event handlers
	5. Comprehensive presets for different scenarios

	Commands:
	- /bflraid mock           - Create 25-player raid (5 groups)
	- /bflraid mock full      - Create full 40-player raid (8 groups)
	- /bflraid mock small     - Create 10-player raid (2 groups)
	- /bflraid mock mythic    - Create 20-player mythic raid (4 groups)
	- /bflraid mock stress    - Create 40 players with rapid changes
	- /bflraid event readycheck - Simulate ready check
	- /bflraid event rolechange - Simulate role changes
	- /bflraid event move      - Simulate player group moves
	- /bflraid config         - Show/set mock configuration
	- /bflraid clear          - Remove mock data
]]

-- ============================================
-- MOCK SYSTEM CONSTANTS
-- ============================================

-- Realistic player names (lore characters + common MMO names)
local MOCK_PLAYER_NAMES = {
	-- Alliance Heroes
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
	"Valeera",
	-- Horde Heroes
	"Thrall",
	"Baine",
	"Lor'themar",
	"Thalyssra",
	"Gazlowe",
	"Ji",
	"Rokhan",
	"Geya'rah",
	"Calia",
	"Eitrigg",
	"Rexxar",
	"Zekhan",
	"Lilian",
	-- Neutral/Other
	"Chromie",
	"Wrathion",
	"Alexstrasza",
	"Ysera",
	"Nozdormu",
	"Kalecgos",
	"Ebonhorn",
	-- Common MMO-style Names
	"Shadowblade",
	"Lightforge",
	"Stormwind",
	"Ironhammer",
	"Darkflame",
	"Frostweaver",
	"Sunfire",
	"Moonshade",
	"Earthshaker",
	"Windwalker",
	"Bloodfang",
	"Steelclaw",
	"VeryLongNamePleaseTruncateMeCorrectlyOrResizeMeIfYouCanDoThatWithoutBreakingLayout",
	-- Korean
	"달빛기사",
	"불꽃마법사",
	-- Simplified Chinese
	"暴风城勇士",
	"艾泽拉斯",
	-- Traditional Chinese
	"暴風城勇士",
	"艾澤拉斯",
	-- Russian
	"Штормград",
	"Паладин",
}

-- Class data with role assignments
local MOCK_CLASSES = {
	{ name = "Warrior", file = "WARRIOR", roles = { "TANK", "DAMAGER" } },
	{ name = "Paladin", file = "PALADIN", roles = { "TANK", "HEALER", "DAMAGER" } },
	{ name = "Hunter", file = "HUNTER", roles = { "DAMAGER" } },
	{ name = "Rogue", file = "ROGUE", roles = { "DAMAGER" } },
	{ name = "Priest", file = "PRIEST", roles = { "HEALER", "DAMAGER" } },
	{ name = "Shaman", file = "SHAMAN", roles = { "HEALER", "DAMAGER" } },
	{ name = "Mage", file = "MAGE", roles = { "DAMAGER" } },
	{ name = "Warlock", file = "WARLOCK", roles = { "DAMAGER" } },
	{ name = "Monk", file = "MONK", roles = { "TANK", "HEALER", "DAMAGER" } },
	{ name = "Druid", file = "DRUID", roles = { "TANK", "HEALER", "DAMAGER" } },
	{ name = "Demon Hunter", file = "DEMONHUNTER", roles = { "TANK", "DAMAGER" } },
	{ name = "Death Knight", file = "DEATHKNIGHT", roles = { "TANK", "DAMAGER" } },
	{ name = "Evoker", file = "EVOKER", roles = { "HEALER", "DAMAGER" } },
}

-- Zone names for variety
local MOCK_ZONES = {
	"Dornogal",
	"The Ringing Deeps",
	"Hallowfall",
	"Azj-Kahet",
	"Isle of Dorn",
	"City of Threads",
	"Priory of the Sacred Flame",
	"Cinderbrew Meadery",
	"The Stonevault",
	"The Dawnbreaker",
	"Ara-Kara, City of Echoes",
	"Nerub-ar Palace",
	"Grim Batol",
	"Siege of Boralus",
}

-- ============================================
-- MOCK SYSTEM STATE
-- ============================================

RaidFrame.mockEnabled = false -- Is mock mode active?
RaidFrame.mockUpdateTimer = nil -- Timer for dynamic updates
RaidFrame.mockConfig = {
	dynamicUpdates = true, -- Enable/disable dynamic changes
	updateInterval = 5.0, -- Seconds between dynamic updates
	readyCheckDuration = 35, -- Ready check duration (seconds)
}

-- ============================================
-- MOCK MEMBER CREATION
-- ============================================

--[[
	Create a single mock raid member
	@param index: Raid index (1-40)
	@param name: Player name
	@param classInfo: Class data table
	@param subgroup: Group number (1-8)
	@param role: Combat role (TANK, HEALER, DAMAGER, NONE)
	@param rank: Raid rank (0=member, 1=assistant, 2=leader)
	@param options: Additional options (online, isDead, zone, raidRole)
	@return: Member data table
]]
local function CreateMockMember(index, name, classInfo, subgroup, role, rank, options)
	options = options or {}

	return {
		index = index,
		name = name,
		rank = rank or 0,
		subgroup = subgroup,
		level = options.level or 80,
		class = classInfo.name,
		classFileName = classInfo.file,
		zone = options.zone or MOCK_ZONES[math.random(#MOCK_ZONES)],
		online = options.online ~= false, -- Default true
		isDead = options.isDead or false,
		role = options.raidRole or nil, -- MAINTANK, MAINASSIST or nil (from GetRaidRosterInfo)
		combatRole = role, -- TANK, HEALER, DAMAGER, NONE (from UnitGroupRolesAssigned)
		isML = options.isML or false,
		unit = "raid" .. index,
		raidIndex = index,
		-- Mock metadata
		_isMock = true,
		_created = GetTime(),
	}
end

--[[
	Generate a realistic raid composition
	@param numMembers: Total members (10, 20, 25, or 40)
	@return: Array of member data
]]
local function GenerateRaidComposition(numMembers)
	local members = {}
	local usedNames = {}

	-- Determine role counts based on raid size
	local numTanks, numHealers, numDPS
	if numMembers <= 10 then
		numTanks = 2
		numHealers = 2
		numDPS = numMembers - 4
	elseif numMembers <= 20 then
		numTanks = 2
		numHealers = 4
		numDPS = numMembers - 6
	elseif numMembers <= 25 then
		numTanks = 2
		numHealers = 5
		numDPS = numMembers - 7
	else
		numTanks = 2
		numHealers = 8
		numDPS = numMembers - 10
	end

	-- Helper: Get unique name
	local function getUniqueName()
		local name
		local attempts = 0
		repeat
			name = MOCK_PLAYER_NAMES[math.random(#MOCK_PLAYER_NAMES)]
			attempts = attempts + 1
			if attempts > 50 then
				-- Generate numbered name as fallback
				name = "Player" .. math.random(1000, 9999)
				break
			end
		until not usedNames[name]
		usedNames[name] = true
		return name
	end

	-- Helper: Get class for role
	local function getClassForRole(role)
		local validClasses = {}
		for _, classInfo in ipairs(MOCK_CLASSES) do
			for _, classRole in ipairs(classInfo.roles) do
				if classRole == role then
					table.insert(validClasses, classInfo)
					break
				end
			end
		end
		return validClasses[math.random(#validClasses)]
	end

	local index = 1
	local numGroups = math.ceil(numMembers / 5)

	-- Create tanks (Group 1)
	for i = 1, numTanks do
		local name = getUniqueName()
		local classInfo = getClassForRole("TANK")
		local rank = (i == 1) and 2 or 0 -- First tank is leader

		members[index] = CreateMockMember(index, name, classInfo, 1, "TANK", rank, {
			isML = (i == 1), -- Preview the Master Looter marker on the raid leader
			raidRole = (i == 1) and "MAINTANK" or ((i == 2) and "MAINASSIST" or nil), -- First tank = MT, second = MA
		})
		index = index + 1
	end

	-- Create healers (Group 2)
	for i = 1, numHealers do
		local name = getUniqueName()
		local classInfo = getClassForRole("HEALER")
		local rank = (i == 1) and 1 or 0 -- First healer is assistant
		local subgroup = math.min(2, numGroups)

		members[index] = CreateMockMember(index, name, classInfo, subgroup, "HEALER", rank)
		index = index + 1
	end

	-- Forced international names to guarantee non-roman alphabet coverage in previews
	local forcedDPSNames = {
		[1] = "VeryLongNamePleaseTruncateMeCorrectlyOrResizeMeIfYouCanDoThatWithoutBreakingLayout",
		[2] = "달빛기사", -- Korean
		[3] = "暴风城勇士", -- Simplified Chinese
		[4] = "暴風城勇士", -- Traditional Chinese
		[5] = "Штормград", -- Russian
	}

	-- Create DPS (Groups 3-8)
	local currentGroup = 3
	local membersInGroup = 0
	for i = 1, numDPS do
		local name
		if forcedDPSNames[i] then
			-- Force specific names for testing truncation and non-roman alphabets
			name = forcedDPSNames[i]
			usedNames[name] = true
		else
			name = getUniqueName()
		end

		local classInfo = getClassForRole("DAMAGER")
		local rank = (i == 1) and 1 or 0 -- First DPS is assistant

		-- Distribute across groups
		local subgroup = math.min(currentGroup, numGroups)
		members[index] = CreateMockMember(index, name, classInfo, subgroup, "DAMAGER", rank)

		membersInGroup = membersInGroup + 1
		if membersInGroup >= 5 then
			currentGroup = currentGroup + 1
			membersInGroup = 0
		end

		index = index + 1
	end

	-- Add some variety: offline players, dead players
	if numMembers >= 10 then
		-- Make 1-2 players offline
		local offlineCount = math.max(1, math.floor(numMembers / 15))
		for i = 1, offlineCount do
			local randomIndex = math.random(numTanks + numHealers + 1, numMembers) -- Only DPS
			if members[randomIndex] then
				members[randomIndex].online = false
			end
		end

		-- Make 1 player dead (if online)
		local deadIndex = math.random(numTanks + 1, numMembers)
		if members[deadIndex] and members[deadIndex].online then
			members[deadIndex].isDead = true
		end
	end

	return members
end

-- ============================================
-- MOCK PRESET FUNCTIONS
-- ============================================

--[[
	Create standard 25-player raid (Heroic/Normal)
]]
function RaidFrame:CreateMockPreset_Standard(options)
	options = options or {}
	self:ClearMockData()
	self.mockEnabled = true

	self.raidMembers = GenerateRaidComposition(25)

	if not options.deferApply then
		self:ApplyMockData()
	end
	if not options.deferDynamicUpdates then
		self:StartMockDynamicUpdates()
	end

	BFL:DebugPrint("BetterFriendlist Raid: " .. BFL.L.RAID_MOCK_CREATED_25)
	BFL:DebugPrint("  Tanks: 2, Healers: 5, DPS: 18")
	BFL:DebugPrint("  Leader + 2 Assistants assigned")
end

--[[
	Create full 40-player raid (Classic/Large events)
]]
function RaidFrame:CreateMockPreset_Full()
	self:ClearMockData()
	self.mockEnabled = true

	self.raidMembers = GenerateRaidComposition(40)

	self:ApplyMockData()
	self:StartMockDynamicUpdates()

	BFL:DebugPrint("BetterFriendlist Raid: " .. BFL.L.RAID_MOCK_CREATED_40)
	BFL:DebugPrint("  Tanks: 2, Healers: 8, DPS: 30")
	BFL:DebugPrint("  Full scrollbar test!")
end

--[[
	Create small 10-player raid (Flex minimum)
]]
function RaidFrame:CreateMockPreset_Small()
	self:ClearMockData()
	self.mockEnabled = true

	self.raidMembers = GenerateRaidComposition(10)

	self:ApplyMockData()
	self:StartMockDynamicUpdates()

	BFL:DebugPrint("BetterFriendlist Raid: " .. BFL.L.RAID_MOCK_CREATED_10)
	BFL:DebugPrint("  Tanks: 2, Healers: 2, DPS: 6")
end

--[[
	Create 20-player mythic raid
]]
function RaidFrame:CreateMockPreset_Mythic()
	self:ClearMockData()
	self.mockEnabled = true

	self.raidMembers = GenerateRaidComposition(20)

	self:ApplyMockData()
	self:StartMockDynamicUpdates()

	BFL:DebugPrint("BetterFriendlist Raid: " .. BFL.L.RAID_MOCK_CREATED_MYTHIC)
	BFL:DebugPrint("  Tanks: 2, Healers: 4, DPS: 14")
	BFL:DebugPrint("  Mythic composition!")
end

--[[
	Create stress test with rapid changes
]]
function RaidFrame:CreateMockPreset_Stress()
	self:ClearMockData()
	self.mockEnabled = true

	self.raidMembers = GenerateRaidComposition(40)

	-- Override config for stress test
	self.mockConfig.updateInterval = 1.0 -- Very fast updates

	self:ApplyMockData()
	self:StartMockDynamicUpdates()

	BFL:DebugPrint("BetterFriendlist Raid: " .. BFL.L.RAID_MOCK_STRESS)
	BFL:DebugPrint(BFL.L.RAID_WARN_CPU)
end

-- ============================================
-- MOCK DATA APPLICATION
-- ============================================

--[[
	Apply mock data to the UI
]]
local MOCK_DATA_APPLY_PHASES = {
	"build_display",
	"member_buttons",
	"visibility",
	"control_panel",
	"button_visuals",
	"layout",
}

function RaidFrame:GetMockDataApplyPhases()
	return MOCK_DATA_APPLY_PHASES
end

function RaidFrame:ApplyMockDataPhase(phase)
	if phase == "build_display" then
		self:BuildDisplayList()
		return
	elseif phase == "member_buttons" then
		if self.UpdateAllMemberButtons then self:UpdateAllMemberButtons() end
		return
	end

	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not frame then
		return
	end

	if phase == "visibility" then
		if frame.NotInRaid then
			frame.NotInRaid:Hide()
		end
		if frame.GroupsInset and frame.GroupsInset.GroupsContainer then
			frame.GroupsInset.GroupsContainer:Show()
		end
	elseif phase == "control_panel" then
		self:UpdateMockControlPanel()
	elseif phase == "button_visuals" then
		self:FixMockButtonVisuals()
	elseif phase == "layout" then
		self:UpdateGroupLayout()
	end
end

function RaidFrame:ApplyMockData()
	for _, phase in ipairs(MOCK_DATA_APPLY_PHASES) do
		self:ApplyMockDataPhase(phase)
	end
end

--[[
	Update control panel for mock data
]]
function RaidFrame:UpdateMockControlPanel()
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not frame or not frame.ControlPanel then
		return
	end

	local controlPanel = frame.ControlPanel

	-- Show all control panel elements
	if controlPanel.EveryoneAssistCheckbox then
		controlPanel.EveryoneAssistCheckbox:Show()
	end
	if controlPanel.EveryoneAssistLabel then
		controlPanel.EveryoneAssistLabel:Show()
		if IsModernRaidLayout() then
			controlPanel.EveryoneAssistLabel:SetText(ALL_ASSIST_LABEL_SHORT or ALL or "All")
		else
			local ASSIST_ICON = "|TInterface\\GroupFrame\\UI-Group-AssistantIcon:14:14|t"
			controlPanel.EveryoneAssistLabel:SetText("All " .. ASSIST_ICON)
		end
	end

	-- Update member count
	if controlPanel.MemberCount then
		controlPanel.MemberCount:Show()
		local FRIEND_ICON = "|TInterface\\FriendsFrame\\UI-Toast-FriendOnlineIcon:16:16|t"
		local modernLayout = IsModernRaidLayout()
		controlPanel.MemberCount:SetText(
			modernLayout and (#self.raidMembers .. "/40") or (FRIEND_ICON .. " " .. #self.raidMembers .. "/40")
		)
	end

	-- Update role summary
	if controlPanel.RoleSummary then
		controlPanel.RoleSummary:Show()

		local tanks, healers, dps = 0, 0, 0
		for _, member in ipairs(self.raidMembers) do
			if member.combatRole == "TANK" then
				tanks = tanks + 1
			elseif member.combatRole == "HEALER" then
				healers = healers + 1
			elseif member.combatRole == "DAMAGER" then
				dps = dps + 1
			end
		end

		local minimumDigits
		local PreviewMode = BFL:GetModule("PreviewMode")
		if PreviewMode and PreviewMode.IsComponentEnabled and PreviewMode:IsComponentEnabled("raid") then
			minimumDigits = 2
		end

		self:ApplyRoleCountDisplay(controlPanel.RoleSummary, tanks, healers, dps, minimumDigits)
		SetModernRoleCountDisplay(controlPanel, tanks, healers, dps, minimumDigits)
	end

	-- Trigger layout update
	self:UpdateControlPanelLayout()
end

--[[
	Fix button visuals for mock data
]]
function RaidFrame:FixMockButtonVisuals()
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if not frame then
		return
	end

	local groupsContainer = frame.GroupsInset and frame.GroupsInset.GroupsContainer
	if not groupsContainer then
		return
	end

	for groupIndex = 1, 8 do
		local groupFrame = groupsContainer["Group" .. groupIndex]
		if groupFrame then
			for slotIndex = 1, 5 do
				local button = groupFrame["Slot" .. slotIndex]
				if button then
					-- Show ALL slots
					button:Show()

					if button.memberData then
						-- Occupied slot
						if button.EmptyText then
							button.EmptyText:Hide()
						end

						-- Background alpha
						if button.Background then
							button.Background:SetAlpha(button.memberData.online and 0.5 or 0.3)
						end

						-- Class color tint
						if button.ClassColorTint then
							local classColor = RAID_CLASS_COLORS[button.memberData.classFileName]
							if classColor and button.memberData.online then
								button.ClassColorTint:SetColorTexture(classColor.r, classColor.g, classColor.b, 0.3)
							else
								button.ClassColorTint:SetColorTexture(0.1, 0.1, 0.1, 0.5)
							end
						end
					else
						-- Empty slot
						if button.EmptyText then
							button.EmptyText:Show()
						end
						if button.Name then
							button.Name:SetText("")
						end
						if button.Level then
							button.Level:SetText("")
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
						if button.ClassColorTint then
							button.ClassColorTint:SetColorTexture(0.1, 0.1, 0.1, 0.3)
						end
					end
				end
			end
		end
	end
end

-- ============================================
-- DYNAMIC UPDATE SYSTEM
-- ============================================

--[[
	Start timer for dynamic mock updates
]]
function RaidFrame:StartMockDynamicUpdates()
	if self.mockUpdateTimer then
		self.mockUpdateTimer:Cancel()
	end

	if not self.mockConfig.dynamicUpdates then
		return
	end

	self.mockUpdateTimer = C_Timer.NewTicker(self.mockConfig.updateInterval, function()
		self:ProcessMockDynamicUpdate()
	end)

	-- BFL:DebugPrint("|cff00ff00RaidFrame Mock:|r Dynamic updates started (interval: " .. self.mockConfig.updateInterval .. "s)")
end

--[[
	Process one cycle of dynamic updates
]]
function RaidFrame:ProcessMockDynamicUpdate()
	if not self.mockEnabled or not self.mockConfig.dynamicUpdates then
		return
	end

	-- Safety check: Need at least 3 members for meaningful updates
	local memberCount = #self.raidMembers
	if memberCount < 3 then
		return
	end

	local updated = false
	local updateType = math.random(1, 100)

	if updateType <= 20 then
		-- 20% chance: Player goes offline/online
		local memberIndex = math.random(3, memberCount) -- Skip tanks
		local member = self.raidMembers[memberIndex]
		if member then
			member.online = not member.online
			member.isDead = false -- Coming online = alive
			updated = true
			-- BFL:DebugPrint(string.format("|cff00ff00Mock Update:|r %s is now %s",
			-- 	member.name, member.online and "online" or "offline"))
		end
	elseif updateType <= 35 then
		-- 15% chance: Player dies/revives
		local memberIndex = math.random(3, memberCount)
		local member = self.raidMembers[memberIndex]
		if member and member.online then
			member.isDead = not member.isDead
			updated = true
			-- BFL:DebugPrint(string.format("|cff00ff00Mock Update:|r %s %s",
			-- 	member.name, member.isDead and "died" or "revived"))
		end
	elseif updateType <= 50 then
		-- 15% chance: Player changes zone
		local memberIndex = math.random(1, memberCount)
		local member = self.raidMembers[memberIndex]
		if member and member.online then
			member.zone = MOCK_ZONES[math.random(#MOCK_ZONES)]
			updated = true
			-- BFL:DebugPrint(string.format("|cff00ff00Mock Update:|r %s moved to %s",
			-- 	member.name, member.zone))
		end
	elseif updateType <= 60 then
		-- 10% chance: Player swaps groups
		if memberCount >= 10 then
			local memberIndex = math.random(3, memberCount)
			local member = self.raidMembers[memberIndex]
			if member then
				local numGroups = math.ceil(memberCount / 5)
				local newGroup = math.random(1, numGroups)
				if newGroup ~= member.subgroup then
					member.subgroup = newGroup
					updated = true
					-- BFL:DebugPrint(string.format("|cff00ff00Mock Update:|r %s moved to Group %d",
					-- 	member.name, newGroup))
				end
			end
		end
	end
	-- 40% chance: Nothing happens (realistic idle time)

	if updated then
		self:BuildDisplayList()
		self:ApplyMockDataPhase("member_buttons")
		self:FixMockButtonVisuals()
		self:UpdateMockControlPanel()
	end
end

-- ============================================
-- EVENT SIMULATION
-- ============================================

--[[
	Simulate a ready check
]]
function RaidFrame:SimulateReadyCheck()
	if not self.mockEnabled or #self.raidMembers == 0 then
		BFL:DebugPrint(BFL.L.RAID_NO_MOCK_DATA)
		return
	end

	BFL:DebugPrint("BetterFriendlist Raid: " .. BFL.L.RAID_SIM_READY_CHECK)

	-- Set all online members to "waiting"
	for _, member in ipairs(self.raidMembers) do
		if member.online then
			member.readyStatus = "waiting"
		end
	end
	self:RefreshMemberButtons()

	-- Gradually confirm players
	local confirmedCount = 0
	local totalOnline = 0
	for _, member in ipairs(self.raidMembers) do
		if member.online then
			totalOnline = totalOnline + 1
		end
	end

	-- Confirm players over 8 seconds
	for i, member in ipairs(self.raidMembers) do
		if member.online then
			local delay = math.random(1, 80) / 10 -- 0.1 to 8.0 seconds
			C_Timer.After(delay, function()
				if not self.mockEnabled then
					return
				end

				-- 90% ready, 10% not ready
				if math.random(1, 100) <= 90 then
					member.readyStatus = "ready"
				else
					member.readyStatus = "notready"
				end
				self:RefreshMemberButtons()
			end)
		end
	end

	-- Clear ready check after duration
	C_Timer.After(self.mockConfig.readyCheckDuration, function()
		if not self.mockEnabled then
			return
		end

		local ready, notReady = 0, 0
		for _, member in ipairs(self.raidMembers) do
			if member.readyStatus == "ready" then
				ready = ready + 1
			elseif member.readyStatus == "notready" then
				notReady = notReady + 1
			end
			member.readyStatus = nil
		end
		self:RefreshMemberButtons()

		BFL:DebugPrint(string.format("BetterFriendlist Raid: Ready Check finished: %d ready, %d not ready", ready, notReady))
	end)
end

--[[
	Simulate role changes
]]
function RaidFrame:SimulateRoleChanges()
	if not self.mockEnabled or #self.raidMembers == 0 then
		BFL:DebugPrint(BFL.L.RAID_NO_MOCK_DATA)
		return
	end

	local changed = 0
	for _, member in ipairs(self.raidMembers) do
		-- 30% chance to change role (if class supports multiple)
		if math.random(1, 100) <= 30 then
			local classInfo
			for _, c in ipairs(MOCK_CLASSES) do
				if c.file == member.classFileName then
					classInfo = c
					break
				end
			end

			if classInfo and #classInfo.roles > 1 then
				local newRole = classInfo.roles[math.random(#classInfo.roles)]
				if newRole ~= member.combatRole then
					member.role = newRole
					member.combatRole = newRole
					changed = changed + 1
				end
			end
		end
	end

	self:BuildDisplayList()
	self:ApplyMockDataPhase("member_buttons")
	self:FixMockButtonVisuals()
	self:UpdateMockControlPanel()

	BFL:DebugPrint(string.format("BetterFriendlist Raid: Simulated %d role changes", changed))
end

--[[
	Simulate group moves (shuffle players)
]]
function RaidFrame:SimulateGroupMoves()
	if not self.mockEnabled or #self.raidMembers == 0 then
		BFL:DebugPrint(BFL.L.RAID_NO_MOCK_DATA)
		return
	end

	local numGroups = math.ceil(#self.raidMembers / 5)
	local moved = 0

	for _, member in ipairs(self.raidMembers) do
		-- 40% chance to move (skip leader)
		if member.rank ~= 2 and math.random(1, 100) <= 40 then
			local newGroup = math.random(1, numGroups)
			if newGroup ~= member.subgroup then
				member.subgroup = newGroup
				moved = moved + 1
			end
		end
	end

	self:BuildDisplayList()
	self:ApplyMockDataPhase("member_buttons")
	self:FixMockButtonVisuals()

	BFL:DebugPrint(string.format("BetterFriendlist Raid: Moved %d players to different groups", moved))
end

-- ============================================
-- MOCK DATA MANAGEMENT
-- ============================================

--[[
	Clear all mock data and stop timers
]]
function RaidFrame:ClearMockData()
	-- Stop dynamic update timer
	if self.mockUpdateTimer then
		self.mockUpdateTimer:Cancel()
		self.mockUpdateTimer = nil
	end

	-- Reset config to defaults
	self.mockConfig.updateInterval = 5.0

	-- Clear state
	self.mockEnabled = false
	wipe(self.raidMembers)
	wipe(self.displayList)
	self.selectedMember = nil

	-- Reset all buttons
	if self.memberButtons then
		for groupIndex = 1, 8 do
			if self.memberButtons[groupIndex] then
				for slotIndex = 1, 5 do
					local button = self.memberButtons[groupIndex][slotIndex]
					if button then
						button.memberData = nil
						button.unit = nil
						button.name = nil
						button.raidSlot = nil
						button.pendingName = nil
						self:UpdateSecureAttributesForButton(button)
					end
				end
			end
		end
	end

	-- Update UI to show "Not in Raid" if applicable
	local frame = BetterFriendsFrame and BetterFriendsFrame.RaidFrame
	if frame then
		if not IsInRaid() and not IsInGroup() then
			if frame.NotInRaid then
				frame.NotInRaid:Show()
			end
			if frame.GroupsInset and frame.GroupsInset.GroupsContainer then
				frame.GroupsInset.GroupsContainer:Hide()
			end
		end
	end

	-- BFL:DebugPrint("|cff00ff00RaidFrame Mock:|r Cleared all mock data")
	BFL:DebugPrint("BetterFriendlist Raid: " .. BFL.L.RAID_MOCK_CLEARED)
end

-- ============================================
-- SLASH COMMAND HANDLER
-- ============================================

-- /bflmock is an alias for /bflraid.
function RaidFrame:RunMockCommand(msg)
	local args = {}
	for word in msg:gmatch("%S+") do
		table.insert(args, word)
	end

	local cmd = args[1] and args[1]:lower() or "help"

	if cmd == "storyoverride" then
		local FriendsUI = BFL:GetModule("FriendsUI")
		if not (FriendsUI and FriendsUI.SetStoryRaidTabOverrideEnabled) then
			if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
				DEFAULT_CHAT_FRAME:AddMessage("|cffff0000[BetterFriendlist Internal]|r Story raid override is unavailable on this client.")
			end
			return
		end
		local enabled = not FriendsUI:IsStoryRaidTabOverrideEnabled()
		FriendsUI:SetStoryRaidTabOverrideEnabled(enabled)
		if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
			DEFAULT_CHAT_FRAME:AddMessage(
				"|cff00ccff[BetterFriendlist Internal]|r Story raid tab override "
					.. (enabled and "|cff00ff00enabled|r" or "|cffff0000disabled|r")
					.. " for this session."
			)
		end
	elseif cmd == "mock" then
		local subCmd = args[2] and args[2]:lower() or "standard"

		if subCmd == "full" or subCmd == "40" then
			RaidFrame:CreateMockPreset_Full()
		elseif subCmd == "small" or subCmd == "10" then
			RaidFrame:CreateMockPreset_Small()
		elseif subCmd == "mythic" or subCmd == "20" then
			RaidFrame:CreateMockPreset_Mythic()
		elseif subCmd == "stress" then
			RaidFrame:CreateMockPreset_Stress()
		else
			RaidFrame:CreateMockPreset_Standard()
		end
	elseif cmd == "event" then
		local eventType = args[2] and args[2]:lower() or "help"

		if eventType == "readycheck" or eventType == "ready" then
			RaidFrame:SimulateReadyCheck()
		elseif eventType == "rolechange" or eventType == "role" or eventType == "roles" then
			RaidFrame:SimulateRoleChanges()
		elseif eventType == "move" or eventType == "shuffle" then
			RaidFrame:SimulateGroupMoves()
		else
			BFL:DebugPrint(BFL.L.RAID_EVENT_COMMANDS)
			BFL:DebugPrint("  |cffffcc00/bflraid event readycheck|r - Simulate ready check")
			BFL:DebugPrint("  |cffffcc00/bflraid event rolechange|r - Simulate role changes")
			BFL:DebugPrint("  |cffffcc00/bflraid event move|r - Shuffle players between groups")
		end
	elseif cmd == "config" then
		local setting = args[2] and args[2]:lower()
		local value = args[3]

		if setting == "dynamic" then
			RaidFrame.mockConfig.dynamicUpdates = (value == "on" or value == "true" or value == "1")
			BFL:DebugPrint(
				"|cff00ff00BetterFriendlist Raid:|r "
					.. string.format(BFL.L.RAID_DYN_UPDATES, RaidFrame.mockConfig.dynamicUpdates and "ON" or "OFF")
			)
		elseif setting == "interval" then
			local interval = tonumber(value) or 5.0
			RaidFrame.mockConfig.updateInterval = math.max(1.0, interval)
			BFL:DebugPrint(
				"|cff00ff00BetterFriendlist Raid:|r "
					.. string.format(BFL.L.RAID_UPDATE_INTERVAL, RaidFrame.mockConfig.updateInterval)
			)
		else
			BFL:DebugPrint(BFL.L.RAID_CONFIG_HEADER)
			BFL:DebugPrint(string.format(BFL.L.RAID_MOCK_ENABLED_STATUS, RaidFrame.mockEnabled and "YES" or "NO"))
			BFL:DebugPrint(
				string.format(BFL.L.RAID_DYN_UPDATES_STATUS, RaidFrame.mockConfig.dynamicUpdates and "ON" or "OFF")
			)
			BFL:DebugPrint(string.format(BFL.L.RAID_UPDATE_INTERVAL_STATUS, RaidFrame.mockConfig.updateInterval))
			BFL:DebugPrint(string.format(BFL.L.RAID_MEMBERS_STATUS, #RaidFrame.raidMembers))
			BFL:DebugPrint("")
			BFL:DebugPrint("  |cffffcc00/bflraid config dynamic <on/off>|r")
			BFL:DebugPrint("  |cffffcc00/bflraid config interval <seconds>|r")
		end
	elseif cmd == "clear" then
		RaidFrame:ClearMockData()
	elseif cmd == "list" or cmd == "info" then
		if RaidFrame.mockEnabled and #RaidFrame.raidMembers > 0 then
			BFL:DebugPrint(BFL.L.RAID_INFO_HEADER)
			BFL:DebugPrint(string.format(BFL.L.RAID_TOTAL_MEMBERS, #RaidFrame.raidMembers))

			local tanks, healers, dps, offline, dead = 0, 0, 0, 0, 0
			for _, member in ipairs(RaidFrame.raidMembers) do
				if member.combatRole == "TANK" then
					tanks = tanks + 1
				elseif member.combatRole == "HEALER" then
					healers = healers + 1
				elseif member.combatRole == "DAMAGER" then
					dps = dps + 1
				end
				if not member.online then
					offline = offline + 1
				end
				if member.isDead then
					dead = dead + 1
				end
			end

			BFL:DebugPrint(string.format(BFL.L.RAID_COMPOSITION, tanks, healers, dps))
			BFL:DebugPrint(string.format(BFL.L.RAID_STATUS, offline, dead))
			BFL:DebugPrint(
				string.format(BFL.L.RAID_DYN_UPDATES_STATUS, RaidFrame.mockConfig.dynamicUpdates and "ON" or "OFF")
			)
		else
			BFL:DebugPrint(BFL.L.RAID_NO_MOCK_ACTIVE)
		end
	else
		-- Help
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_COMMANDS)
		BFL:DebugPrint("")
		BFL:DebugPrint(BFL.L.CORE_HELP_MOCK_COMMANDS)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_MOCK)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_FULL)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_SMALL)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_MYTHIC)
		BFL:DebugPrint(BFL.L.RAID_CMD_STRESS)
		BFL:DebugPrint("")
		BFL:DebugPrint(BFL.L.RAID_HELP_EVENTS)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_READY)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_ROLE)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_MOVE)
		BFL:DebugPrint("")
		BFL:DebugPrint(BFL.L.RAID_HELP_MANAGEMENT)
		BFL:DebugPrint(BFL.L.RAID_CMD_CONFIG)
		BFL:DebugPrint(BFL.L.RAID_CMD_LIST)
		BFL:DebugPrint(BFL.L.CORE_HELP_RAID_CLEAR)
	end
end

-- Keep old CreateMockRaidData for backwards compatibility
function RaidFrame:CreateMockRaidData()
	self:CreateMockPreset_Standard()
end
