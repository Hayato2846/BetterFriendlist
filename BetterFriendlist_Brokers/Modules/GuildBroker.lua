-- Modules/GuildBroker.lua
-- Guild Data Broker Integration Module (LibQTip-2.0)
-- Displays guild members via LibDataBroker-1.1 for display addons (Bazooka, Arcana, TitanPanel)

local ADDON_NAME, BFL = ...

-- Register Module
local GuildBroker = BFL:RegisterModule("GuildBroker", {})

-- ========================================
-- Module Dependencies
-- ========================================
local function GetDB()
	return BFL:GetModule("DB")
end

-- ========================================
-- Local Variables
-- ========================================
local LDB = LibStub and LibStub:GetLibrary("LibDataBroker-1.1", true)
local dataObject = nil
local updateThrottle = 0
local lastUpdateTime = 0
local THROTTLE_INTERVAL = 0.5 -- Guild data changes less frequently than friends

-- LibQTip tooltip references
local viewState = {}
local CreateLibQTipTooltip
local tooltipKey = "BetterFriendlistGuildBrokerTT"
-- Keep tooltip-only event callbacks out of the hidden broker path entirely.
local guildBrokerTooltipEventGate = { active = false }

local function ReleaseDetailTooltip()
	BFL.BrokerUtils.HideBrokerDetailTooltip(viewState.detailTooltip)
	viewState.detailTooltip = nil
end

-- Roster cache
local rosterCache = nil
local rosterCacheTime = 0
local ROSTER_CACHE_TTL = 2 -- seconds

-- Maximum tooltip height
local MAX_TOOLTIP_HEIGHT = 600
local MOTD_MAX_WIDTH = 520

-- ========================================
-- Shared Helpers from BrokerUtils
-- ========================================
local C = BFL.BrokerUtils.C
local GetStatusIcon = BFL.BrokerUtils.GetStatusIcon
local ClassColorTextByFile = BFL.BrokerUtils.ClassColorTextByFile
local GetClassIcon = BFL.BrokerUtils.GetClassIcon
local FormatLastOnline = BFL.BrokerUtils.FormatLastOnline
local IsMenuOpen = BFL.BrokerUtils.IsMenuOpen
local AddNameToEditBox = BFL.BrokerUtils.AddNameToEditBox
local AddTooltipSeparator = BFL.BrokerUtils.AddTooltipSeparator
local ApplyBrokerFooterSeparatorStyle = BFL.BrokerUtils.ApplyBrokerFooterSeparatorStyle
local ApplyBrokerFontToFontString = BFL.BrokerUtils.ApplyBrokerFontToFontString
local ApplyBrokerFontToTooltip = BFL.BrokerUtils.ApplyBrokerFontToTooltip

local function GetAccentColor(fallbackR, fallbackG, fallbackB, fallbackA)
	if BFL.GetThemeAccentColor then
		return BFL:GetThemeAccentColor(fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1)
	end
	return fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1
end

-- Guild Finder applicant count cache
local applicantCount = 0
local lastApplicantRequestTime = 0
local APPLICANT_REQUEST_INTERVAL = 20

-- ========================================
-- Localization Helper
-- ========================================
local function L(key)
	if BFL.L and BFL.L[key] then
		return BFL.L[key]
	end
	return key
end

local function GetGuildMOTDLabel()
	local label = _G.GUILD_MOTD_LABEL
		or (BFL.L and BFL.L.GUILD_MOTD_TOOLTIP_HEADER)
		or "Message of the Day"
	if not tostring(label):find("[:：]%s*$") then
		label = tostring(label) .. ":"
	end
	return label
end

local function ShouldAvoidSecretValueGuildActions()
	return BFL.HasSecretValues
end

local function IsSecretValue(value)
	return BFL.HasSecretValues and BFL.IsSecret and BFL:IsSecret(value)
end

local function SafeText(value, fallback)
	if value == nil or IsSecretValue(value) then
		return fallback or ""
	end
	return value
end

local function SafeIsInGuild()
	if viewState.previewData and viewState.previewData.guildName then
		return true
	end

	if not IsInGuild then
		return false
	end

	local ok, result = pcall(IsInGuild)
	return ok and result or false
end

local function SafeGetGuildInfo()
	if viewState.previewData and viewState.previewData.guildName then
		return viewState.previewData.guildName
	end

	if not GetGuildInfo then
		return nil
	end

	local ok, guildName = pcall(GetGuildInfo, "player")
	if ok and not IsSecretValue(guildName) and guildName then
		return guildName
	end
	return nil
end

local function SafeGetGuildMOTD()
	if viewState.previewData then
		local previewMOTD = viewState.previewData.motd
		if not IsSecretValue(previewMOTD) and previewMOTD ~= nil then
			return tostring(previewMOTD):gsub("|n", "\n"):gsub("\\n", "\n")
		end
	end

	if not SafeIsInGuild() or not BFL.GetGuildMOTD then
		return ""
	end

	local ok, motd = pcall(BFL.GetGuildMOTD)
	if not ok or IsSecretValue(motd) or motd == nil then
		return ""
	end
	return tostring(motd)
end

local function NormalizeRosterName(name)
	if not name or name == "" then
		return nil
	end
	if IsSecretValue(name) then
		return nil
	end

	return (name:gsub("%s+", ""):lower())
end

local function GetProfessionIcon(professionID, size)
	if not professionID or not C_TradeSkillUI or not C_TradeSkillUI.GetTradeSkillTexture then
		return ""
	end

	local texture = C_TradeSkillUI.GetTradeSkillTexture(professionID)
	if not texture then
		return ""
	end

	size = size or 14
	return string.format("|T%s:%d:%d:0:0|t", tostring(texture), size, size)
end

local function FormatProfessionEntry(professionID, professionName)
	if not professionID and (not professionName or professionName == "") then
		return ""
	end

	local icon = GetProfessionIcon(professionID)
	return icon ~= "" and icon or (professionName or "")
end

local function BuildGuildProfessionLookup()
	local lookup = {}

	if ShouldAvoidSecretValueGuildActions() then
		return lookup
	end

	if not C_Club or not C_Club.GetGuildClubId or not C_Club.GetClubMembers or not C_Club.GetMemberInfo then
		return lookup
	end

	local okClubId, clubId = pcall(C_Club.GetGuildClubId)
	if not okClubId or not clubId then
		return lookup
	end

	local okMembers, memberIds = pcall(C_Club.GetClubMembers, clubId)
	if not okMembers or not memberIds then
		return lookup
	end

	for _, memberId in ipairs(memberIds) do
		local okMemberInfo, memberInfo = pcall(C_Club.GetMemberInfo, clubId, memberId)
		if okMemberInfo and memberInfo and memberInfo.name then
			local professions = {}
			local firstProfession = FormatProfessionEntry(memberInfo.profession1ID, memberInfo.profession1Name)
			local secondProfession = FormatProfessionEntry(memberInfo.profession2ID, memberInfo.profession2Name)

			if firstProfession ~= "" then
				professions[#professions + 1] = firstProfession
			end
			if secondProfession ~= "" then
				professions[#professions + 1] = secondProfession
			end

			if #professions > 0 then
				local key = NormalizeRosterName(memberInfo.name)
				if key then
					lookup[key] = table.concat(professions, " ")
				end
			end
		end
	end

	return lookup
end

-- ========================================
-- Data Layer: Guild Roster Collection
-- ========================================

-- Collect and cache guild roster data
function GuildBroker:CollectGuildRoster()
	if viewState.previewData and viewState.previewData.members then
		return viewState.previewData.members
	end

	if not SafeIsInGuild() then
		rosterCache = nil
		return {}
	end

	-- Return cached data if still valid
	local now = GetTime()
	if rosterCache and (now - rosterCacheTime) < ROSTER_CACHE_TTL then
		return rosterCache
	end

	local maxRows = BetterFriendlistDB and BetterFriendlistDB.guildBrokerMaxRows or 100
	local GuildRosterData = BFL:GetModule("GuildRosterData")
	if GuildRosterData and GuildRosterData.CollectRoster and GuildRosterData:HasBaseRosterAPI() then
		local baseMembers = GuildRosterData:CollectRoster({ maxRows = maxRows })
		local professionLookup = BuildGuildProfessionLookup()
		local members = {}

		for _, baseMember in ipairs(baseMembers) do
			local member = {}
			for key, value in pairs(baseMember) do
				member[key] = value
			end
			member.professions = professionLookup[NormalizeRosterName(member.fullName)]
				or professionLookup[NormalizeRosterName(member.name)]
				or ""
			members[#members + 1] = member
		end

		rosterCache = members
		rosterCacheTime = now
		return members
	end

	if not GetNumGuildMembers then
		rosterCache = {}
		rosterCacheTime = now
		return rosterCache
	end

	local okCounts, numTotal = pcall(GetNumGuildMembers)
	if not okCounts or not numTotal or numTotal == 0 then
		rosterCache = {}
		rosterCacheTime = now
		return rosterCache
	end
	if not BFL.GetGuildRosterInfo then
		rosterCache = {}
		rosterCacheTime = now
		return rosterCache
	end

	local members = {}
	local professionLookup = BuildGuildProfessionLookup()

	for i = 1, numTotal do
		local okInfo, fullName, rank, rankIndex, level, className, zone, note, officerNote, online, status, classFile,
			achievementPoints, achievementRank, isMobile, isSoREligible, standingID = pcall(BFL.GetGuildRosterInfo, i)

		if okInfo and fullName then
			local safeFullName = SafeText(fullName, "Unknown")
			local name, realm
			if safeFullName == "Unknown" then
				name = "Unknown"
				realm = ""
			else
				name, realm = BFL.SplitPlayerName(safeFullName)
			end
			local isAFK = (status == 1)
			local isDND = (status == 2)

			-- Last online time (only relevant for offline members)
			local lastYears, lastMonths, lastDays, lastHours = 0, 0, 0, 0
			if not online and BFL.GetGuildRosterLastOnline then
				local okLastOnline, years, months, days, hours = pcall(BFL.GetGuildRosterLastOnline, i)
				if okLastOnline then
					lastYears, lastMonths, lastDays, lastHours = years, months, days, hours
				end
			end

			local safeZone = SafeText(zone, "")
			local safeRank = SafeText(rank, "")
			local safeClassName = SafeText(className, "")
			local safeClassFile = SafeText(classFile, "")
			local safeNote = SafeText(note, "")
			local safeOfficerNote = SafeText(officerNote, "")

			local professionText = professionLookup[NormalizeRosterName(safeFullName)]
				or professionLookup[NormalizeRosterName(name)]
				or ""

			table.insert(members, {
				index = i,
				fullName = safeFullName,
				name = name or safeFullName,
				realm = realm or "",
				professions = professionText,
				rank = safeRank,
				rankIndex = rankIndex or 0,
				level = level or 0,
				classFile = safeClassFile,
				className = safeClassName,
				zone = safeZone,
				note = safeNote,
				officerNote = safeOfficerNote,
				online = online or false,
				isAFK = isAFK,
				isDND = isDND,
				isMobile = isMobile or false,
				lastOnlineYears = lastYears or 0,
				lastOnlineMonths = lastMonths or 0,
				lastOnlineDays = lastDays or 0,
				lastOnlineHours = lastHours or 0,
			})
		end

		if #members >= maxRows then
			break
		end
	end

	rosterCache = members
	rosterCacheTime = now
	return members
end

-- Invalidate roster cache (called on events)
function GuildBroker:InvalidateCache()
	rosterCache = nil
	rosterCacheTime = 0
end

-- Get online/total counts
function GuildBroker:GetGuildCounts(sampleMembers)
	local members = sampleMembers or (viewState.previewData and viewState.previewData.members)
	if members then
		local total = #members
		local online = 0
		for _, member in ipairs(members) do
			if member.online then
				online = online + 1
			end
		end
		return online, total
	end

	if not SafeIsInGuild() then
		return 0, 0
	end
	if not GetNumGuildMembers then
		return 0, 0
	end
	local okCounts, numTotal, numOnline = pcall(GetNumGuildMembers)
	if not okCounts then
		return 0, 0
	end
	return numOnline or 0, numTotal or 0
end

-- ========================================
-- Sorting
-- ========================================

local function CompareMembersByName(a, b)
	return (a.name or ""):lower() < (b.name or ""):lower()
end

local function CompareMembers(a, b)
	-- Online always first
	if a.online ~= b.online then
		return a.online
	end

	-- Then by name
	return CompareMembersByName(a, b)
end

local function CompareMembersByRank(a, b)
	if a.online ~= b.online then
		return a.online
	end
	if a.rankIndex ~= b.rankIndex then
		return a.rankIndex < b.rankIndex
	end
	return CompareMembersByName(a, b)
end

local function CompareMembersByLevel(a, b)
	if a.online ~= b.online then
		return a.online
	end
	if a.level ~= b.level then
		return a.level > b.level
	end
	return CompareMembersByName(a, b)
end

local function CompareMembersByClass(a, b)
	if a.online ~= b.online then
		return a.online
	end
	if a.classFile ~= b.classFile then
		return (a.classFile or "") < (b.classFile or "")
	end
	return CompareMembersByName(a, b)
end

local function CompareMembersByZone(a, b)
	if a.online ~= b.online then
		return a.online
	end
	if (a.zone or "") ~= (b.zone or "") then
		return (a.zone or ""):lower() < (b.zone or ""):lower()
	end
	return CompareMembersByName(a, b)
end

local function GetGuildNickname(member)
	if member.settingsSample then
		return member.sampleNickname or ""
	end
	local DB = GetDB()
	return DB and DB:GetGuildNickname(member.fullName) or ""
end

local function CompareMembersByNickname(a, b)
	if a.online ~= b.online then
		return a.online
	end
	local nickA = GetGuildNickname(a)
	local nickB = GetGuildNickname(b)
	-- Members with nicknames come first
	if (nickA ~= "") ~= (nickB ~= "") then
		return nickA ~= ""
	end
	if nickA ~= "" and nickB ~= "" then
		return nickA:lower() < nickB:lower()
	end
	return CompareMembersByName(a, b)
end

local SORT_COMPARATORS = {
	name = CompareMembers,
	rank = CompareMembersByRank,
	level = CompareMembersByLevel,
	class = CompareMembersByClass,
	zone = CompareMembersByZone,
	nickname = CompareMembersByNickname,
}

-- ========================================
-- Filtering
-- ========================================

-- ========================================
-- Grouping
-- ========================================

-- ========================================
-- Guild Finder Applicant Count
-- ========================================

local function HasGuildApplicantPermission()
	if IsGuildLeader then
		local okLeader, isLeader = pcall(IsGuildLeader)
		if okLeader and isLeader then
			return true
		end
	end

	if C_GuildInfo and C_GuildInfo.IsGuildOfficer then
		local okOfficer, isOfficer = pcall(C_GuildInfo.IsGuildOfficer)
		if okOfficer and isOfficer then
			return true
		end
	end

	return false
end

local function GetGuildClubId()
	if not C_Club or not C_Club.GetGuildClubId then
		return nil
	end

	local ok, clubId = pcall(C_Club.GetGuildClubId)
	if ok and clubId then
		return clubId
	end
	return nil
end

function GuildBroker:CanShowApplicantCount()
	return BetterFriendlistDB
		and BetterFriendlistDB.guildBrokerShowApplicants ~= false
		and C_Club
		and C_Club.GetGuildClubId
		and C_ClubFinder
		and C_ClubFinder.RequestApplicantList
		and C_ClubFinder.ReturnClubApplicantList
		and Enum
		and Enum.ClubFinderRequestType
		and Enum.ClubFinderRequestType.Guild
		and HasGuildApplicantPermission()
end

function GuildBroker:RefreshApplicantCount(requestServer)
	applicantCount = 0

	if not self:CanShowApplicantCount() then
		return applicantCount
	end

	local clubId = GetGuildClubId()
	if not clubId then
		return applicantCount
	end

	if requestServer then
		pcall(C_ClubFinder.RequestApplicantList, Enum.ClubFinderRequestType.Guild)
	end

	local okApplicants, applicants = pcall(C_ClubFinder.ReturnClubApplicantList, clubId)
	if okApplicants and type(applicants) == "table" then
		applicantCount = #applicants
	end

	return applicantCount
end

function GuildBroker:RequestApplicantCountUpdate()
	if not self:CanShowApplicantCount() then
		applicantCount = 0
		return applicantCount
	end

	local now = GetTime()
	local shouldRequest = lastApplicantRequestTime == 0 or (now - lastApplicantRequestTime) >= APPLICANT_REQUEST_INTERVAL
	if shouldRequest then
		lastApplicantRequestTime = now
	end

	return self:RefreshApplicantCount(shouldRequest)
end

-- ========================================
-- Broker Text Update
-- ========================================

local function FormatGuildBrokerDisplay(guildName, onlineCount, totalCount, applicants, settings)
	settings = settings or BetterFriendlistDB
	if settings.guildBrokerExcludeSelf then
		totalCount = math.max(0, totalCount - 1)
		onlineCount = math.max(0, onlineCount - 1)
	end

	local showTotal = settings.guildBrokerShowTotal ~= false
	local text = showTotal and string.format("%d/%d", onlineCount, totalCount) or tostring(onlineCount)
	if applicants and applicants > 0 then
		text = text .. " " .. C("ff8800", "+" .. tostring(applicants))
	end
	if settings.guildBrokerShowLabel ~= false then
		text = guildName .. ": " .. text
	end
	local showIcon = settings.guildBrokerShowIcon ~= false
	return text, showIcon and "Interface\\GossipFrame\\TabardGossipIcon" or nil
end

function GuildBroker:RenderSettingsDisplaySample(settings, guildName)
	local applicants = settings.guildBrokerShowApplicants ~= false and 2 or 0
	return FormatGuildBrokerDisplay(guildName, 4, 7, applicants, settings)
end

function GuildBroker:UpdateBrokerText(force)
	if not dataObject then
		return
	end

	local currentTime = GetTime()
	if not force and currentTime - lastUpdateTime < THROTTLE_INTERVAL then
		return
	end
	lastUpdateTime = currentTime

	if not BetterFriendlistDB then
		return
	end

	if not SafeIsInGuild() then
		dataObject.text = L("GUILD_BROKER_NO_GUILD")
		return
	end

	self:RequestApplicantCountUpdate()

	local onlineCount, totalCount = self:GetGuildCounts()
	local guildName = BetterFriendlistDB.guildBrokerShowLabel ~= false
		and (SafeGetGuildInfo() or L("GUILD_BROKER_NO_GUILD"))
	dataObject.text, dataObject.icon = FormatGuildBrokerDisplay(guildName, onlineCount, totalCount, applicantCount)
end

-- ========================================
-- Colored Level Text
-- ========================================

-- ========================================
-- Click Handlers
-- ========================================

-- ========================================
-- Context Menu
-- ========================================

function GuildBroker:OpenMemberContextMenu(data)
	if not data then
		return
	end

	local GuildActions = BFL:GetModule("GuildActions")
	if GuildActions and GuildActions.ShowMemberMenu and GuildActions:ShowMemberMenu(UIParent, data, "BFL_GuildBrokerMemberDropdown") then
		-- The menu is owned by UIParent and stays open when the broker tooltip closes.
		if viewState.tooltip then viewState.tooltip:Hide() end
		return true
	end

	if BFL.DebugPrint then
		BFL:DebugPrint(L("GUILD_BROKER_ACTION_RESTRICTED"))
	end
	return false
end

-- ========================================
-- ElvUI Tooltip Skin Helpers (delegate to BrokerUtils)
-- ========================================
local ApplyElvUISkin = BFL.BrokerUtils.ApplyElvUISkin
local RemoveElvUISkin = BFL.BrokerUtils.RemoveElvUISkin

-- ========================================
-- Tooltip Cleanup
-- ========================================

-- ========================================
-- SetupTooltipAutoHide (wrapper)
-- ========================================

-- ========================================
-- Footer Height Calculation
-- ========================================

-- ========================================
-- Render Fixed Footer
-- ========================================

-- ========================================
-- Detail Tooltip (hover on member row)
-- ========================================

-- ========================================
-- LibQTip Tooltip Creation
-- ========================================

function GuildBroker:SetPreviewData(data)
	viewState.previewData = data
	self:InvalidateCache()
end

-- Refresh the tooltip
function GuildBroker:RefreshTooltip()
	if BFL.QTip and viewState.tooltip and viewState.tooltip:IsShown() then
		local anchor = viewState.tooltip.anchorFrame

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
		end
	end
end

-- ========================================
-- Basic Tooltip (GameTooltip fallback)
-- ========================================

local function CreateBasicTooltip(gameTooltip)
	gameTooltip:AddLine(L("GUILD_BROKER_TITLE"), GetAccentColor(1, 0.82, 0, 1))
	gameTooltip:AddLine(" ")

	if not SafeIsInGuild() then
		gameTooltip:AddLine(L("GUILD_BROKER_NO_GUILD"), 0.7, 0.7, 0.7)
		return
	end

	local guildName = SafeGetGuildInfo() or ""
	gameTooltip:AddLine(guildName, 0, 1, 0)

	local motd = SafeGetGuildMOTD()
	if motd ~= "" then
		local motdLabel = GetGuildMOTDLabel()
		gameTooltip:AddLine(C("ltyellow", motdLabel) .. " " .. C("white", motd), 1, 1, 1, true)
	end
	gameTooltip:AddLine(" ")

	local onlineCount, totalCount = GuildBroker:GetGuildCounts()
	gameTooltip:AddDoubleLine(
		L("GUILD_BROKER_TOOLTIP_HEADER"),
		string.format("%d / %d", onlineCount, totalCount),
		1, 1, 1, 0, 1, 0
	)

	if BetterFriendlistDB and BetterFriendlistDB.guildBrokerShowHints ~= false then
		gameTooltip:AddLine(" ")
		gameTooltip:AddLine(L("GUILD_BROKER_HINT_LEFT_CLICK") .. L("GUILD_BROKER_HINT_TOGGLE"), 0.5, 0.9, 1)
		gameTooltip:AddLine(L("GUILD_BROKER_HINT_RIGHT_CLICK") .. L("GUILD_BROKER_HINT_SETTINGS"), 0.5, 0.9, 1)
		gameTooltip:AddLine(L("GUILD_BROKER_HINT_MIDDLE_CLICK") .. L("GUILD_BROKER_HINT_CYCLE_FILTER"), 0.5, 0.9, 1)
	end
end

-- ========================================
-- DataObject OnClick Handler
-- ========================================

local function OpenGuildBrokerSettings()
	local Settings = BFL:GetModule("Settings")
	if not Settings then
		return false
	end

	if Settings.OpenSettingsTab then
		Settings:OpenSettingsTab("broker")
		return true
	end

	if Settings.Show then
		Settings:Show()
		if Settings.SelectCategory then
			Settings:SelectCategory(5)
		end
		return true
	end

	return false
end

local function OpenBetterFriendlistGuildTab()
	if not (BFL.IsGuildTabEnabled and BFL:IsGuildTabEnabled()) then
		return OpenGuildBrokerSettings(), "settings"
	end

	if ShowBetterFriendsFrame then
		ShowBetterFriendsFrame(1)
	elseif BetterFriendsFrame then
		BetterFriendsFrame:Show()
	end

	if BetterFriendsFrame_ShowTab then
		BetterFriendsFrame_ShowTab(4)
		return true, "guild_tab"
	end

	return false, "missing-guild-tab"
end

local function RunConfiguredLeftClickAction()
	local action = (BetterFriendlistDB and BetterFriendlistDB.guildBrokerClickAction) or "guild_tab"
	if action == "guild_frame" then
		action = "guild_tab"
		if BetterFriendlistDB then
			BetterFriendlistDB.guildBrokerClickAction = "guild_tab"
		end
	end

	if action == "settings" then
		return OpenGuildBrokerSettings(), "settings"
	end

	return OpenBetterFriendlistGuildTab()
end

function GuildBroker:OnClick(clickedFrame, button)
	if button == "MiddleButton" then
		-- Cycle filter: online <-> all
		if not BetterFriendlistDB then
			return
		end
		local currentFilter = BetterFriendlistDB.guildBrokerFilter or "online"
		if currentFilter == "online" then
			BetterFriendlistDB.guildBrokerFilter = "all"
		else
			BetterFriendlistDB.guildBrokerFilter = "online"
		end

		-- Release and recreate tooltip
		if BFL.QTip and viewState.tooltip then
			BFL.QTip:ReleaseTooltip(viewState.tooltip)
			viewState.tooltip = nil
		end
		if BFL.QTip and clickedFrame then
			viewState.tooltip = CreateLibQTipTooltip(clickedFrame)
		end
		self:UpdateBrokerText()
	elseif button == "RightButton" then
		-- Open settings
		OpenGuildBrokerSettings()
	else
		-- Left click: configurable action
		RunConfiguredLeftClickAction()
	end
end

-- ========================================
-- Initialization & Events
-- ========================================

-- Resolve the renderer on first use while keeping broker events and data available at login.
local TooltipSources = function()
	return AddNameToEditBox, AddTooltipSeparator, ApplyBrokerFontToFontString, ApplyBrokerFontToTooltip,
		ApplyBrokerFooterSeparatorStyle, ApplyElvUISkin, C, ClassColorTextByFile, CompareMembers,
		FormatGuildBrokerDisplay, FormatLastOnline, GetClassIcon, GetGuildMOTDLabel, GetGuildNickname,
		GetStatusIcon, L, MAX_TOOLTIP_HEIGHT, MOTD_MAX_WIDTH, ReleaseDetailTooltip, RemoveElvUISkin,
		SORT_COMPARATORS, SafeGetGuildInfo, SafeGetGuildMOTD, SafeIsInGuild, guildBrokerTooltipEventGate,
		tooltipKey
end
local function EnsureTooltipRenderer()
	if not CreateLibQTipTooltip and BFL:LoadInteractions() then
		CreateLibQTipTooltip = BFL.InstallGuildBrokerTooltip(GuildBroker, viewState, TooltipSources)
		TooltipSources = nil
	end
	return CreateLibQTipTooltip ~= nil
end

function GuildBroker:RenderSettingsSample(parent, sample)
	if EnsureTooltipRenderer() then return self:RenderTooltipSample(parent, sample) end
end

function GuildBroker:Initialize()
	-- A settings preview can load this module after startup without activating the data broker.
	local isEnabled = not BFL.modulesInitialized and BetterFriendlistDB and BetterFriendlistDB.guildBrokerEnabled

	if not isEnabled then
		return
	end

	if not LDB then
		return
	end

	if not BetterFriendlistDB then
		return
	end

	-- Create Data Broker object
	local dataObjectDef = {
		type = "data source",
		text = L("GUILD_BROKER_NO_GUILD"),
		icon = "Interface\\GossipFrame\\TabardGossipIcon",
		label = L("GUILD_BROKER_TITLE"),

		OnClick = function(clickedFrame, button)
			GuildBroker:OnClick(clickedFrame, button)
		end,
	}

	if BFL:AreInteractionsAvailable() then
		dataObjectDef.OnEnter = function(anchorFrame)
			if not EnsureTooltipRenderer() then return end
			-- Request fresh roster data when tooltip opens
			if BFL.GuildRoster then
				pcall(BFL.GuildRoster)
			end
			GuildBroker:RequestApplicantCountUpdate()
			viewState.tooltip = CreateLibQTipTooltip(anchorFrame)
		end
	else
		dataObjectDef.OnTooltipShow = function(gameTooltip)
			if gameTooltip and gameTooltip.AddLine then
				CreateBasicTooltip(gameTooltip)
			end
		end
	end

	dataObject = LDB:NewDataObject("BetterFriendlist - Guild", dataObjectDef)

	if dataObject then
		self:RegisterEvents()
		-- Request initial roster (async: UpdateBrokerText will be called by GUILD_ROSTER_UPDATE)
		self:UpdateBrokerText()
		if SafeIsInGuild() and BFL.GuildRoster then
			pcall(BFL.GuildRoster)
		end
	end
end

function GuildBroker:RegisterEvents()
	if not BetterFriendlistDB or not BetterFriendlistDB.guildBrokerEnabled then
		return
	end

	if not dataObject then
		return
	end

	BFL:RegisterEventCallback("GUILD_ROSTER_UPDATE", function()
		GuildBroker:InvalidateCache()
		GuildBroker:RequestApplicantCountUpdate()
		GuildBroker:UpdateBrokerText()
	end, 50)

	BFL:RegisterEventCallback("GUILD_MOTD", function(motd)
		if BFL.CacheGuildMOTD then
			BFL.CacheGuildMOTD(motd)
		end
	end, 50)

	BFL:RegisterEventCallback("PLAYER_GUILD_UPDATE", function(unitTarget)
		if unitTarget and unitTarget ~= "player" then
			return
		end
		if BFL.ClearGuildMOTDCache then
			BFL.ClearGuildMOTDCache()
		end
		GuildBroker:InvalidateCache()
		lastApplicantRequestTime = 0
		GuildBroker:RequestApplicantCountUpdate()
		GuildBroker:UpdateBrokerText()
		if SafeIsInGuild() and BFL.GuildRoster then
			pcall(BFL.GuildRoster)
		end
	end, 50)

	local function IsGuildClubFinderRequest(requestType)
		return not (
			Enum
			and Enum.ClubFinderRequestType
			and Enum.ClubFinderRequestType.Guild
			and requestType
			and requestType ~= Enum.ClubFinderRequestType.Guild
		)
	end

	pcall(function()
		BFL:RegisterEventCallback("CLUB_FINDER_APPLICATIONS_UPDATED", function(requestType)
			if not IsGuildClubFinderRequest(requestType) then
				return
			end

			GuildBroker:RefreshApplicantCount(false)
			lastUpdateTime = 0
			GuildBroker:UpdateBrokerText()
		end, 50)
	end)

	if BFL.RegisterEventCallback then
		-- GUILD_RANKS_UPDATE may not exist on all versions
		pcall(function()
			BFL:RegisterEventCallback("GUILD_RANKS_UPDATE", function()
				GuildBroker:InvalidateCache()
				GuildBroker:UpdateBrokerText()
			end, 50)
		end)

		-- Retail 12.1 adds a narrower active-player rank update event.
		pcall(function()
			BFL:RegisterEventCallback("GUILD_RANKS_UPDATE_ACTIVE_PLAYER", function()
				GuildBroker:InvalidateCache()
				GuildBroker:UpdateBrokerText()
			end, 50)
		end)
	end

	local function RegisterObservedTooltipEvent(event, shouldRefresh)
		BFL:RegisterEventCallback(event, function(...)
			if not shouldRefresh or shouldRefresh(...) then
				GuildBroker:RefreshTooltip()
			end
		end, 50, guildBrokerTooltipEventGate)
	end

	RegisterObservedTooltipEvent("GUILD_ROSTER_UPDATE")
	RegisterObservedTooltipEvent("GUILD_MOTD")
	RegisterObservedTooltipEvent("PLAYER_GUILD_UPDATE", function(unitTarget)
		return not unitTarget or unitTarget == "player"
	end)
	RegisterObservedTooltipEvent("CLUB_FINDER_APPLICATIONS_UPDATED", IsGuildClubFinderRequest)
	RegisterObservedTooltipEvent("GUILD_RANKS_UPDATE")
	RegisterObservedTooltipEvent("GUILD_RANKS_UPDATE_ACTIVE_PLAYER")
end

-- ========================================
-- Slash Command Support
-- ========================================

function GuildBroker:ToggleEnabled()
	if not BetterFriendlistDB then
		return
	end

	BetterFriendlistDB.guildBrokerEnabled = not BetterFriendlistDB.guildBrokerEnabled

	if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		local status = BetterFriendlistDB.guildBrokerEnabled and "|cff00ff00ENABLED|r" or "|cffff0000DISABLED|r"
		DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00BetterFriendlist:|r Guild Broker " .. status .. " - /reload to apply")
	end
end

-- Export module
BFL.GuildBroker = GuildBroker
return GuildBroker
