-- Modules/GuildFrame.lua
-- Guild Roster Tab Module
-- Displays guild members with search, filter, sort, and group integration

local ADDON_NAME, BFL = ...
local FontManager = BFL.FontManager

-- Register Module
local GuildFrame = BFL:RegisterModule("GuildFrame", {})

-- ========================================
-- Local Variables
-- ========================================

local L -- Set during Initialize (BFL.L)

-- Constants
local BUTTON_HEIGHT = 38
local CLASS_ICON_SIZE = 22
local CLASS_ICON_OFFSET = 5
local NAME_OFFSET_WITH_ICON = 34
local STATUS_ICON_SIZE = 14
local STATUS_TEX_AFK = _G.FRIENDS_TEXTURE_AFK or "Interface\\FriendsFrame\\StatusIcon-Away"
local STATUS_TEX_DND = _G.FRIENDS_TEXTURE_DND or "Interface\\FriendsFrame\\StatusIcon-DnD"
local STATUS_TEX_MOBILE = "Interface\\ChatFrame\\UI-ChatIcon-ArmoryChat"
local ROSTER_REFRESH_THROTTLE = 10 -- seconds (WoW server enforces this)
local GUILD_HEADER_CONTENT_HEIGHT = 82
local GUILD_HEADER_CONTENT_TOP = -28
local GUILD_NEWS_MAX_ENTRIES = 50
local GUILD_NEWS_ROW_HEIGHT = 15
local GUILD_NEWS_FILTER_IDS = { 1, 2, 3, 4, 5, 6, 9 }
local NEWS_GUILD_ACHIEVEMENT_TYPE = _G.NEWS_GUILD_ACHIEVEMENT or 0
local NEWS_PLAYER_ACHIEVEMENT_TYPE = _G.NEWS_PLAYER_ACHIEVEMENT or 1
local NEWS_DUNGEON_ENCOUNTER_TYPE = _G.NEWS_DUNGEON_ENCOUNTER or 2
local NEWS_ITEM_LOOTED_TYPE = _G.NEWS_ITEM_LOOTED or 3
local NEWS_ITEM_CRAFTED_TYPE = _G.NEWS_ITEM_CRAFTED or 4
local NEWS_ITEM_PURCHASED_TYPE = _G.NEWS_ITEM_PURCHASED or 5
local NEWS_LEGENDARY_LOOTED_TYPE = _G.NEWS_LEGENDARY_LOOTED or 8

-- Sort modes
local SORT_NAME = "name"
local SORT_RANK = "rank"
local SORT_LEVEL = "level"
local SORT_CLASS = "class"
local SORT_ZONE = "zone"
local SORT_ILVL = "ilvl"
local SORT_LAST_ONLINE = "lastonline"
local SORT_STATUS = "status"
local SORT_NICKNAME = "nickname"

-- Filter modes
local FILTER_ALL = "all"
local FILTER_ONLINE = "online"
local FILTER_OFFLINE = "offline"
local GUILD_COLUMN_HEADERS = { "NameHeader", "RankHeader", "LevelHeader", "ZoneHeader", "ILvlHeader" }

local function GetSortOptions()
	local actions = BFL.GetModule and BFL:GetModule("GuildActions")
	if actions and actions.GetSortOptions then
		return actions:GetSortOptions()
	end
	return {
		{ value = SORT_RANK, text = RANK or "Rank" },
		{ value = SORT_NAME, text = NAME or "Name" },
		{ value = SORT_LEVEL, text = LEVEL or "Level" },
		{ value = SORT_CLASS, text = CLASS or "Class" },
		{ value = SORT_ZONE, text = ZONE or "Zone" },
		{ value = SORT_LAST_ONLINE, text = LASTONLINE or "Last Online" },
		{ value = SORT_STATUS, text = STATUS or "Status" },
	}
end

local function IsValidSortMode(mode)
	for _, option in ipairs(GetSortOptions()) do
		if option.value == mode then
			return true
		end
	end
	return false
end

local function GetFilterOptions()
	local actions = BFL.GetModule and BFL:GetModule("GuildActions")
	if actions and actions.GetFilterOptions then
		return actions:GetFilterOptions()
	end
	return {
		{ value = FILTER_ONLINE, text = FRIENDS_LIST_ONLINE or "Online" },
		{ value = FILTER_ALL, text = ALL or "All" },
		{ value = FILTER_OFFLINE, text = FRIENDS_LIST_OFFLINE or "Offline" },
	}
end

local function IsValidFilterMode(mode)
	for _, option in ipairs(GetFilterOptions()) do
		if option.value == mode then
			return true
		end
	end
	return false
end

-- State
local viewState = { needsRender = false }
local lastRosterRequestTime = 0

-- Dirty flag: Set when data changes while frame is hidden
local rosterDirty = true

local function IsGuildFrameVisible()
	local guildFrame = BetterFriendsFrame and BetterFriendsFrame.GuildFrame
	return BetterFriendsFrame and BetterFriendsFrame:IsShown() and guildFrame and guildFrame:IsShown()
end

local function MarkDisplayListDirty(self)
	if not self then
		return
	end
	self._displayListDirty = true
	self._retailScrollBoxDirty = true
end

local function MarkRetailRowsDirty(self)
	if not self then
		return
	end
	self._retailScrollBoxVisualDirty = true
end

local function ResetGuildRenderCache(self)
	if not self then
		return
	end
	self._displayListDirty = true
	self._retailScrollBoxDirty = true
	self._retailScrollBoxVisualDirty = true
	self._retailRowData = nil
	self._headerControlsSignature = nil
end

-- Zebra stripe colors (same as WhoFrame)
local ZEBRA_EVEN_COLOR = { r = 0.1, g = 0.1, b = 0.1, a = 0.3 }
local ZEBRA_ODD_COLOR = { r = 0, g = 0, b = 0, a = 0 }
local GUILD_SCROLLBAR_RESERVE = 22

-- ========================================
-- Module Dependencies
-- ========================================
local function GetDB()
	return BFL:GetModule("DB")
end

local function ShouldShowClassIcons(settings)
	local DB = settings or GetDB()
	return not DB or DB:Get("guildTabShowClassIcons", true) ~= false
end

local function ShouldUseGuildNicknames(settings)
	local DB = settings or GetDB()
	return DB and DB:Get("guildTabUseNicknames", true) ~= false
end

local function GetMemberProfession(member, professionID)
	professionID = tonumber(professionID)
	if not member or not professionID then
		return nil
	end
	for slot = 1, 2 do
		if tonumber(member["profession" .. slot .. "ID"]) == professionID then
			return member["profession" .. slot .. "Name"]
		end
	end
	return nil
end

local function HideGuildColumnHeaders(frame)
	if not frame then
		return
	end
	for _, key in ipairs(GUILD_COLUMN_HEADERS) do
		local header = frame[key]
		if header then
			header:Hide()
			if header.Disable then
				header:Disable()
			end
			header:EnableMouse(false)
		end
	end
end

local function SafeSetFont(fontObject, fontPath, fontSize, flags)
	local manager = BFL.FontManager or FontManager
	if manager and manager.SafeSetFont then
		return manager:SafeSetFont(fontObject, fontPath, fontSize, flags)
	end
	if not fontObject or not fontObject.SetFont or not fontPath or not fontSize then
		return false
	end
	local ok, result = pcall(fontObject.SetFont, fontObject, fontPath, fontSize, flags)
	return ok and result ~= false
end

local function GetAccentColor(fallbackR, fallbackG, fallbackB, fallbackA)
	if BFL.GetThemeAccentColor then
		return BFL:GetThemeAccentColor(fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1)
	end
	return fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1
end

local function GetGuildRosterData()
	return BFL:GetModule("GuildRosterData")
end

local function ReadGuildMembers(provider)
	local includeClubInfo = provider.HasClubMemberInfoAPI and provider:HasClubMemberInfoAPI() or false
	return provider:CollectRoster({ includeClubInfo = includeClubInfo })
end

local function GetGuildActions()
	return BFL:GetModule("GuildActions")
end

local function IsGuildTabEnabled()
	return BFL.IsGuildTabEnabled and BFL:IsGuildTabEnabled()
end

local function CanViewOfficerNote()
	local actions = GetGuildActions()
	if actions and actions.CanViewOfficerNote then
		return actions:CanViewOfficerNote()
	end
	local provider = GetGuildRosterData()
	if provider and provider.CanViewOfficerNote then
		return provider:CanViewOfficerNote()
	end
	if not (C_GuildInfo and C_GuildInfo.CanViewOfficerNote) then
		return false
	end
	local ok, result = pcall(C_GuildInfo.CanViewOfficerNote)
	return ok and result == true
end

local function ApplyDefaultSlugToFontString(fontString)
	if BFL.FontManager and BFL.FontManager.ApplyDefaultSlugToFontString then
		BFL.FontManager:ApplyDefaultSlugToFontString(fontString)
	end
end

local function ApplyDefaultSlugToButton(button)
	if button and button.GetFontString then
		ApplyDefaultSlugToFontString(button:GetFontString())
	end
end

local function ApplyBetterFriendlistSmallButtonFonts(button)
	if not button then
		return
	end
	if button.SetNormalFontObject then
		button:SetNormalFontObject("BetterFriendlistFontNormalSmall")
		button:SetHighlightFontObject("BetterFriendlistFontHighlightSmall")
		button:SetDisabledFontObject("BetterFriendlistFontDisableSmall")
	end
	ApplyDefaultSlugToButton(button)
end

local function ApplyBetterFriendlistHeaderButtonFonts(button)
	if not button then
		return
	end
	if button.SetNormalFontObject then
		button:SetNormalFontObject("BetterFriendlistFontHighlightSmall")
		button:SetHighlightFontObject("BetterFriendlistFontHighlightSmall")
		button:SetDisabledFontObject("BetterFriendlistFontDisableSmall")
	end
	ApplyDefaultSlugToButton(button)
end

local function ShouldSuppressGuildModuleForSecretValues()
	return false
end

-- ========================================
-- Module Lifecycle
-- ========================================

function GuildFrame:Initialize()
	L = BFL.L

	-- State
	self.guildMembers = {}
	self.displayList = {}
	local DB = GetDB()
	self.filterMode = DB and DB:Get("guildTabFilterMode", FILTER_ONLINE) or FILTER_ONLINE
	if not IsValidFilterMode(self.filterMode) then
		self.filterMode = FILTER_ONLINE
	end
	self.searchText = ""
	self.sortMode = DB and DB:Get("guildTabSortMode", SORT_RANK) or SORT_RANK
	if not IsValidSortMode(self.sortMode) then
		self.sortMode = SORT_RANK
	end
	self.sortReversed = {}
	self.selectedMember = nil
	self.professionFilterID = nil
	self.professionFilterName = nil
	self.guildNewsEntries = {}
	self.guildNewsRequested = false
	self.headerDetailMode = "motd"
	self.guildMOTDText = ""
	self.guildInfoText = nil
	self.totalMembers = 0
	self.onlineMembers = 0
	self.suppressedForSecretValues = false
	self.eventsRegistered = false
	self.showHookInstalled = false
	ResetGuildRenderCache(self)

	self:EnsureEnabled()
end

function GuildFrame:IsEnabled()
	return IsGuildTabEnabled() == true
end

function GuildFrame:RegisterGuildEvents()
	if self.eventsRegistered then
		return
	end

	BFL:RegisterEventCallback("GUILD_ROSTER_UPDATE", function(...)
		self:OnGuildRosterUpdate(...)
	end, 50)

	BFL:RegisterEventCallback("GUILD_MOTD", function(motd)
		if IsGuildFrameVisible() then
			self:UpdateMOTD()
		else
			viewState.needsRender = true
		end
	end, 50)

	BFL:RegisterEventCallback("GUILD_NEWS_UPDATE", function()
		local provider = GetGuildRosterData()
		if provider and provider.InvalidateGuildNews then
			provider:InvalidateGuildNews()
		end
		self:RefreshGuildNews()
	end, 50)

	BFL:RegisterEventCallback("PLAYER_GUILD_UPDATE", function(...)
		self:OnPlayerGuildUpdate(...)
	end, 50)

	pcall(function()
		BFL:RegisterEventCallback("GUILD_RANKS_UPDATE_ACTIVE_PLAYER", function(...)
			self:OnGuildRosterUpdate(...)
		end, 50)
	end)

	self.eventsRegistered = true
end

function GuildFrame:EnsureEnabled()
	if not self:IsEnabled() then
		return false
	end

	self:RegisterGuildEvents()

	-- Hook OnShow to re-render if data changed while hidden
	if BetterFriendsFrame and not self.showHookInstalled then
		BetterFriendsFrame:HookScript("OnShow", function()
			if viewState.needsRender then
				local guildFrame = BetterFriendsFrame.GuildFrame
				if guildFrame and guildFrame:IsShown() then
					self:Refresh()
					viewState.needsRender = false
				end
			end
		end)
		self.showHookInstalled = true
	end

	return true
end

function GuildFrame:OnGuildTabSettingChanged()
	rosterDirty = true
	MarkDisplayListDirty(self)
	viewState.needsRender = true
	if self:EnsureEnabled() and IsGuildFrameVisible() then
		self:Refresh()
	end
end

function GuildFrame:OnPlayerLogin()
	if not self:EnsureEnabled() then
		return
	end

	-- The Guild section requests a fresh roster from its OnShow handler.
	viewState.needsRender = true
end

-- ========================================
-- Event Handlers
-- ========================================

function GuildFrame:OnGuildRosterUpdate(canRequestRosterUpdate)
	if not self:IsEnabled() then
		return
	end

	rosterDirty = true
	MarkDisplayListDirty(self)

	-- Check if our frame is visible
	if IsGuildFrameVisible() then
		self:Refresh()
	else
		viewState.needsRender = true
	end
end

function GuildFrame:OnPlayerGuildUpdate(unitTarget)
	if not self:IsEnabled() then
		return
	end

	rosterDirty = true
	self.professionFilterID = nil
	self.professionFilterName = nil
	self.guildNewsEntries = {}
	self.guildNewsRequested = false
	self.headerDetailMode = "motd"
	self.guildMOTDText = ""
	self.guildInfoText = nil
	MarkDisplayListDirty(self)

	-- Update empty state visibility
	if IsGuildFrameVisible() then
		self:UpdateEmptyState()
		local provider = GetGuildRosterData()
		if provider and provider.IsInGuild and provider:IsInGuild() then
			self:RequestRosterUpdate()
		end
	else
		viewState.needsRender = true
	end
end

-- ========================================
-- Roster Data Layer
-- ========================================

function GuildFrame:RequestRosterUpdate()
	if not self:EnsureEnabled() then
		return false
	end

	local now = GetTime()
	if (now - lastRosterRequestTime) < ROSTER_REFRESH_THROTTLE then
		return false -- Throttled
	end
	lastRosterRequestTime = now
	local provider = GetGuildRosterData()
	if provider and provider.RequestRosterUpdate then
		return provider:RequestRosterUpdate()
	end
	local ok = pcall(BFL.GuildRoster)
	return ok == true
end

function GuildFrame:CollectRoster()
	if not self:IsEnabled() then
		self.guildMembers = {}
		self.totalMembers = 0
		self.onlineMembers = 0
		rosterDirty = false
		MarkDisplayListDirty(self)
		return
	end

	local provider = GetGuildRosterData()
	if not (provider and provider.IsInGuild and provider:IsInGuild()) then
		self.guildMembers = {}
		self.totalMembers = 0
		self.onlineMembers = 0
		rosterDirty = false
		MarkDisplayListDirty(self)
		return
	end

	if not (provider and provider.CollectRoster) then
		self.guildMembers = {}
		self.totalMembers = 0
		self.onlineMembers = 0
		rosterDirty = false
		MarkDisplayListDirty(self)
		return
	end

	local members, counts = ReadGuildMembers(provider)
	self.guildMembers = members
	self.totalMembers = counts and counts.total or #members
	self.onlineMembers = counts and counts.online or 0
	rosterDirty = false
	MarkDisplayListDirty(self)
end

-- ========================================
-- Filter & Search
-- ========================================

function GuildFrame:SetFilter(mode)
	if not IsValidFilterMode(mode) then
		mode = FILTER_ONLINE
	end
	if self.filterMode == mode then
		return
	end
	self.filterMode = mode
	MarkDisplayListDirty(self)
	local DB = GetDB()
	if DB and DB.Set then
		DB:Set("guildTabFilterMode", mode)
	end
	if self.RefreshFilterDropdown then self:RefreshFilterDropdown() end
	if self.RefreshHeaderControls then self:RefreshHeaderControls() end
	self:Refresh()
end

function GuildFrame:SetSearchText(text, skipRefresh)
	local newText = (text or ""):lower()
	if self.searchText == newText then
		return
	end
	self.searchText = newText
	MarkDisplayListDirty(self)

	if skipRefresh then
		return
	end

	local guildFrame = BetterFriendsFrame and BetterFriendsFrame.GuildFrame
	if guildFrame and guildFrame:IsShown() then
		self:Refresh()
	end
end

function GuildFrame:PassesFilter(member)
	-- Filter mode
	if self.filterMode == FILTER_ONLINE then
		if not member.online then return false end
	elseif self.filterMode == FILTER_OFFLINE then
		if member.online then return false end
	end

	if self.professionFilterID then
		local professionName = GetMemberProfession(member, self.professionFilterID)
		if not professionName then
			return false
		end
	end

	-- Search text
	if self.searchText ~= "" then
		local s = self.searchText
		if (member.name or ""):lower():find(s, 1, true) then return true end
		if (member.fullName or ""):lower():find(s, 1, true) then return true end
		if (member.rank or ""):lower():find(s, 1, true) then return true end
		if (member.zone or ""):lower():find(s, 1, true) then return true end
		if (member.className or ""):lower():find(s, 1, true) then return true end
		if (member.profession1Name or ""):lower():find(s, 1, true) then return true end
		if (member.profession2Name or ""):lower():find(s, 1, true) then return true end
		if (member.note or ""):lower():find(s, 1, true) then return true end
		if CanViewOfficerNote() then
			if (member.officerNote or ""):lower():find(s, 1, true) then return true end
		end
		return false
	end

	return true
end

-- ========================================
-- Sorting
-- ========================================

function GuildFrame:SetSort(mode, skipToggle)
	if not IsValidSortMode(mode) then
		return
	end
	if self.sortMode == mode and skipToggle then
		return
	end
	if self.sortMode == mode and not skipToggle then
		-- Toggle reverse on same column
		self.sortReversed[mode] = not self.sortReversed[mode]
	else
		self.sortMode = mode
	end
	MarkDisplayListDirty(self)
	local DB = GetDB()
	if DB and DB.Set then
		DB:Set("guildTabSortMode", self.sortMode)
	end
	if self.RefreshSortDropdown then self:RefreshSortDropdown() end
	if self.RefreshHeaderControls then self:RefreshHeaderControls() end
	self:Refresh()
end

local function GetRosterNickname(member)
	if member.settingsSample then
		return member.sampleNickname
	end
	local DB = GetDB()
	return DB and DB:GetGuildNickname(member.fullName) or nil
end

function GuildFrame:SortMembers(list)
	local mode = self.sortMode
	local reversed = self.sortReversed[mode]

	table.sort(list, function(a, b)
		-- Online always first
		if a.online ~= b.online then
			return a.online
		end

		local result

		if mode == SORT_NAME then
			local aName, bName = (a.name or ""):lower(), (b.name or ""):lower()
			if aName ~= bName then
				result = aName < bName
			end
		elseif mode == SORT_RANK then
			if a.rankIndex ~= b.rankIndex then
				result = a.rankIndex < b.rankIndex
			end
		elseif mode == SORT_LEVEL then
			if (a.level or 0) ~= (b.level or 0) then
				result = (a.level or 0) > (b.level or 0) -- Higher level first
			end
		elseif mode == SORT_CLASS then
			local aClass, bClass = a.className or "", b.className or ""
			if aClass ~= bClass then
				result = aClass < bClass
			end
		elseif mode == SORT_ZONE then
			local aZone, bZone = a.zone or "", b.zone or ""
			if aZone ~= bZone then
				result = aZone < bZone
			end
		elseif mode == SORT_NICKNAME then
			local aName = ShouldUseGuildNicknames(self.settingsSampleDB) and GetRosterNickname(a) or ""
			local bName = ShouldUseGuildNicknames(self.settingsSampleDB) and GetRosterNickname(b) or ""
			if aName == "" then
				aName = a.name or ""
			end
			if bName == "" then
				bName = b.name or ""
			end
			aName, bName = aName:lower(), bName:lower()
			if aName ~= bName then
				result = aName < bName
			end
		elseif mode == SORT_ILVL then
			if (a.itemLevel or 0) ~= (b.itemLevel or 0) then
				result = (a.itemLevel or 0) > (b.itemLevel or 0) -- higher first
			end
		elseif mode == SORT_LAST_ONLINE then
			local function toHours(m)
				return (m.lastOnlineYears or 0) * 8760
					+ (m.lastOnlineMonths or 0) * 730
					+ (m.lastOnlineDays or 0) * 24
					+ (m.lastOnlineHours or 0)
			end
			local ah, bh = toHours(a), toHours(b)
			if ah ~= bh then
				result = ah < bh -- most recently online first
			end
		elseif mode == SORT_STATUS then
			-- Online > AFK > DND > Offline
			local function rank(m)
				if not m.online then return 3 end
				if m.isDND then return 2 end
				if m.isAFK then return 1 end
				return 0
			end
			local ar, br = rank(a), rank(b)
			if ar ~= br then
				result = ar < br
			end
		end

		-- Tiebreaker: name (strict ordering guarantee)
		if result == nil then
			local aName, bName = (a.name or ""):lower(), (b.name or ""):lower()
			if aName ~= bName then
				result = aName < bName
			else
				-- Final tiebreaker: guildIndex (unique per member, guarantees strict ordering)
				return (a.guildIndex or 0) < (b.guildIndex or 0)
			end
		end

		if reversed then
			return not result
		end
		return result
	end)
end

-- ========================================
-- Build Display List
-- ========================================

function GuildFrame:BuildDisplayList()
	if not self:IsEnabled() then
		self.guildMembers = {}
		self.displayList = {}
		ResetGuildRenderCache(self)
		return self.displayList, false
	end

	if rosterDirty or not self.guildMembers then
		self:CollectRoster()
	end

	if not self._displayListDirty and self.displayList then
		return self.displayList, true
	end

	local filtered = {}
	for _, member in ipairs(self.guildMembers) do
		if self:PassesFilter(member) then
			filtered[#filtered + 1] = member
		end
	end

	self:SortMembers(filtered)
	self.displayList = filtered
	self._displayListDirty = false
	self._retailScrollBoxDirty = true
	return filtered, false
end

-- ========================================
-- Refresh & Render (Retail ScrollBox)
-- ========================================

function GuildFrame:RefreshSettings()
	-- Row visuals and nickname sorting can change without a roster event.
	MarkDisplayListDirty(self)
	MarkRetailRowsDirty(self)
	if self.RefreshHeaderControls then self:RefreshHeaderControls(true) end
	self:Refresh()
end

function GuildFrame:Refresh()
	if not self:IsEnabled() then
		self.guildMembers = {}
		self.displayList = {}
		ResetGuildRenderCache(self)
		return
	end
	if not IsGuildFrameVisible() then
		viewState.needsRender = true
		return
	end

	self:BuildDisplayList()

	local guildFrame = BetterFriendsFrame and BetterFriendsFrame.GuildFrame
	if not guildFrame then return end

	-- Update header info
	self:UpdateHeaderInfo()
	self:UpdateGuildFeatureBar()
	self:UpdateEmptyState()
	self:UpdateFilterHighlight()

	-- Update scroll list
	if BFL.HasModernScrollBox then
		self:UpdateRetailScrollBox()
	else
		self:UpdateClassicScrollFrame()
	end
end

-- ========================================
-- Classic FauxScrollFrame
-- ========================================

-- ========================================
-- Retail ScrollBox Initialization
-- ========================================

function GuildFrame:ApplyV1Visibility(frame)
	if not frame then
		return
	end

	HideGuildColumnHeaders(frame)
	if frame.FilterAll then
		frame.FilterAll:Hide()
		frame.FilterAll:Disable()
	end
	if frame.FilterOnline then
		frame.FilterOnline:Hide()
		frame.FilterOnline:Disable()
	end
	if frame.FilterOffline then
		frame.FilterOffline:Hide()
		frame.FilterOffline:Disable()
	end
	if frame.InvitePlayerButton then
		frame.InvitePlayerButton:Hide()
		frame.InvitePlayerButton:Disable()
	end
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	local modernDirectory = BFL.IsRetail
		and FriendsUI
		and FriendsUI.IsModernActive
		and FriendsUI:IsModernActive()
	if frame.SearchBox then
		if BFL.IsClassic or modernDirectory then
			frame.SearchBox:Show()
		else
			frame.SearchBox:SetText("")
			frame.SearchBox:Hide()
		end
	end
	if frame.SortDropdown then
		if BFL.IsClassic or modernDirectory then
			frame.SortDropdown:Show()
		else
			frame.SortDropdown:Hide()
		end
	end
	if frame.FilterDropdown then
		if BFL.IsClassic or modernDirectory then
			frame.FilterDropdown:Show()
		else
			frame.FilterDropdown:Hide()
		end
	end
	if frame._bflTabard then
		frame._bflTabard:Hide()
	end
end

function GuildFrame:GetSortLabel(mode)
	for _, option in ipairs(GetSortOptions()) do
		if option.value == mode then
			return option.text
		end
	end
	return RANK or "Rank"
end

function GuildFrame:GetFilterLabel(mode)
	local statusLabel
	for _, option in ipairs(GetFilterOptions()) do
		if option.value == mode then
			statusLabel = option.text
			break
		end
	end
	statusLabel = statusLabel or FRIENDS_LIST_ONLINE or "Online"
	if self.professionFilterName then
		return statusLabel .. " · " .. self.professionFilterName
	end
	return statusLabel
end

local function IsModernDropdown(dropdown)
	return BFL.IsModernDropdown and BFL.IsModernDropdown(dropdown)
end

local function BuildDropdownOptionsFromItems(items, fallbackOptions, getSelectionText)
	local labels = {}
	local values = {}

	if items then
		for _, item in ipairs(items) do
			local itemType = item.type or "button"
			if not item.hidden and itemType ~= "divider" and itemType ~= "title" and item.value ~= nil then
				labels[#labels + 1] = item.text or tostring(item.value)
				values[#values + 1] = item.value
			end
		end
	end

	if #values == 0 and fallbackOptions then
		for _, option in ipairs(fallbackOptions) do
			if option.value ~= nil then
				labels[#labels + 1] = option.text or tostring(option.value)
				values[#values + 1] = option.value
			end
		end
	end

	if #values == 0 then
		return nil
	end

	return {
		labels = labels,
		values = values,
		getSelectionText = getSelectionText,
	}
end

function GuildFrame:SetProfessionFilter(professionID, professionName)
	professionID = tonumber(professionID)
	if professionID and professionID <= 0 then
		professionID = nil
	end
	if self.professionFilterID == professionID then
		return
	end
	self.professionFilterID = professionID
	self.professionFilterName = professionID and professionName or nil
	MarkDisplayListDirty(self)
	self:RefreshFilterDropdown()
	self:RefreshHeaderControls(true)
	self:Refresh()
end

function GuildFrame:RefreshGuildNews()
	-- The event invalidates the provider even when the news panel is closed.
	-- Entering News requests the current data and consumes that invalidation.
	if self.headerDetailMode ~= "news" or not IsGuildFrameVisible() then return end
	local provider = GetGuildRosterData()
	if not (provider and provider.HasGuildNewsAPI and provider:HasGuildNewsAPI()) then
		self.guildNewsEntries = {}
		return
	end
	self.guildNewsEntries = provider and provider.CollectGuildNews
		and provider:CollectGuildNews(GUILD_NEWS_MAX_ENTRIES) or {}
	self.guildNewsResetScroll = true
	self:UpdateGuildFeatureBar()
end

function GuildFrame:RequestGuildNews(force)
	if self.guildNewsRequested and not force then
		return true
	end
	local provider = GetGuildRosterData()
	if not (provider and provider.HasGuildNewsAPI and provider:HasGuildNewsAPI()) then
		return false
	end
	self.guildNewsRequested = true
	local requested = provider.RequestGuildNews and provider:RequestGuildNews() or false
	self:RefreshGuildNews()
	return requested
end

function GuildFrame:SetGuildHeaderMode(mode)
	if mode ~= "motd" and mode ~= "info" and mode ~= "news" then
		mode = "motd"
	end

	local provider = GetGuildRosterData()
	if mode == "info" then
		if not (provider and provider.HasGuildInfoTextAPI and provider:HasGuildInfoTextAPI()) then
			mode = "motd"
		else
			self.guildInfoText = provider.GetGuildInfoText and provider:GetGuildInfoText() or ""
		end
	elseif mode == "news" then
		if not (provider and provider.HasGuildNewsAPI and provider:HasGuildNewsAPI()) then
			mode = "motd"
		end
	end

	self.headerDetailMode = mode
	if mode == "news" then
		-- Match Blizzard's Guild News panel: entering the view always requests
		-- current server data and applies the active filters/sticky ordering.
		self:RequestGuildNews(true)
	end
	self:UpdateGuildFeatureBar()
	self:UpdateHeaderEditButtons()
end

-- Kept as a compatibility entry point for callers from older UI revisions.
function GuildFrame:ToggleGuildInfo()
	self:SetGuildHeaderMode("info")
end

-- ========================================
-- Button Setup & Update
-- ========================================

function GuildFrame:FormatLastOnline(member)
	local years = member.lastOnlineYears or 0
	local months = member.lastOnlineMonths or 0
	local days = member.lastOnlineDays or 0
	local hours = member.lastOnlineHours or 0

	if years > 0 then
		return format(GUILD_LASTONLINE_YEARS or "%d yr", years)
	elseif months > 0 then
		return format(GUILD_LASTONLINE_MONTHS or "%d mo", months)
	elseif days > 0 then
		return format(GUILD_LASTONLINE_DAYS or "%d d", days)
	elseif hours > 0 then
		return format(GUILD_LASTONLINE_HOURS or "%d hr", hours)
	else
		return LASTONLINE_SECONDS or "< 1 hr"
	end
end

-- ========================================
-- Header Info (Guild name, MOTD, counts)
-- ========================================

function GuildFrame:UpdateMOTD()
	local guildFrame = BetterFriendsFrame and BetterFriendsFrame.GuildFrame
	if not guildFrame then return end
	if not IsGuildFrameVisible() then
		viewState.needsRender = true
		return
	end

	local motd = ""
	local provider = GetGuildRosterData()
	local getGuildMOTD = provider and provider.GetGuildMOTD
	if getGuildMOTD then
		local ok, result = pcall(getGuildMOTD, provider)
		if ok and result then
			motd = tostring(result):gsub("|n", " "):gsub("\\n", " "):gsub("\n", " ")
		end
	elseif BFL.GetGuildMOTD then
		local ok, result = pcall(BFL.GetGuildMOTD)
		if ok and result then
			motd = tostring(result):gsub("|n", " "):gsub("\\n", " "):gsub("\n", " ")
		end
	end

	self.guildMOTDText = motd
	if guildFrame.MOTDText then
		guildFrame.MOTDText:SetText("")
		guildFrame.MOTDText:Hide()
	end
	if guildFrame.HeaderDivider then
		guildFrame.HeaderDivider:Hide()
	end
	if BFL.IsClassic then
		self:UpdateGuildFeatureBar()
	else
		self:UpdateLayout()
	end
end

function GuildFrame:OnTopTabChanged(tabIndex)
	if BFL.IsClassic or not self.RefreshHeaderControls then
		return
	end

	local active = tabIndex == 4 and self:IsEnabled() or false
	if self._lastRetailHeaderActive == active then
		return
	end
	self._lastRetailHeaderActive = active
	self:RefreshHeaderControls()
end

function GuildFrame:GetHeaderFilterText()
	return self:GetFilterLabel(self.filterMode)
end

function GuildFrame:GetHeaderFilterIcon()
	local actions = GetGuildActions()
	return actions and actions.GetFilterIcon and actions:GetFilterIcon(self.filterMode)
		or "Interface\\AddOns\\BetterFriendlist\\Icons\\filter-online.blp"
end

function GuildFrame:GetHeaderSortText()
	local actions = GetGuildActions()
	return actions and actions.GetSortLabel and actions:GetSortLabel(self.sortMode)
		or self:GetSortLabel(self.sortMode)
end

function GuildFrame:GetHeaderSortIcon()
	local actions = GetGuildActions()
	return actions and actions.GetSortIcon and actions:GetSortIcon(self.sortMode)
		or "Interface\\AddOns\\BetterFriendlist\\Icons\\guild.blp"
end

-- ========================================
-- Dynamic Layout (positions the unified guild header and roster)
-- ========================================

-- ========================================
-- Filter Highlight (which filter button is active)
-- ========================================

-- ========================================
-- Empty State
-- ========================================

-- ========================================
-- Member Click Handlers
-- ========================================

-- ========================================
-- Context Menu (placeholder - will be extended in MenuSystem)
-- ========================================

-- ========================================
-- Public API
-- ========================================

function GuildFrame:GetMemberByName(name)
	if not self:IsEnabled() then
		return nil
	end

	local members = self.guildMembers
	if not members then
		local provider = GetGuildRosterData()
		if not (provider and provider.CollectRoster) then return nil end
		members = ReadGuildMembers(provider)
	end
	for _, member in ipairs(members) do
		if member.fullName == name or member.name == name then
			return member
		end
	end
	return nil
end

function GuildFrame:GetDisplayList()
	return self.displayList
end

function GuildFrame:GetMemberCount()
	return self.onlineMembers, self.totalMembers
end

function GuildFrame:IsInGuild()
	local provider = GetGuildRosterData()
	return provider and provider.IsInGuild and provider:IsInGuild() == true or false
end

-- ========================================
-- Row Layout Management (Responsive)
-- ========================================

-- Apply Friendlist-style row layout to a button's text elements.

-- ========================================
-- Filter Button Styling (Blizzard UIPanelButton)
-- ========================================

function GuildFrame.StylePillButton(button, isActive)
	if not button then return end
	if isActive then
		button:LockHighlight()
		button:SetNormalFontObject("BetterFriendlistFontHighlightSmall")
	else
		button:UnlockHighlight()
		button:SetNormalFontObject("BetterFriendlistFontNormalSmall")
	end
end

-- ========================================
-- MOTD Tooltip (shows full MOTD on hover)
-- ========================================

-- ========================================
-- Guild Tabard (optional, setting-controlled)
-- ========================================

-- ========================================
-- Member Info Panel (left-click target)
-- ========================================

function GuildFrame:RefreshClassIcons()
	self:RefreshSettings()
	local panel = self._infoPanel
	if panel and panel:IsShown() and panel._currentMember then
		local shown = BFL.ClassUtils:ApplyClassIcon(panel.classIcon, panel._currentMember.classFile)
		panel.classIcon:SetShown(shown)
		panel.classIconBorder:SetShown(shown)
	end
end

-- ========================================
-- Invite Player Dialog (StaticPopup-based)
-- ========================================

local INVITE_DIALOG_KEY = "BFL_GUILD_INVITE_PLAYER"

local function EnsureInviteDialog()
	if StaticPopupDialogs[INVITE_DIALOG_KEY] then return end
	StaticPopupDialogs[INVITE_DIALOG_KEY] = {
		text = "%s",
		button1 = (BFL.L and BFL.L.GUILD_INVITE_BUTTON) or "Invite",
		button2 = CANCEL or "Cancel",
		hasEditBox = 1,
		editBoxWidth = 240,
		maxLetters = 60,
		OnShow = function(self)
			self.editBox:SetText("")
			self.editBox:SetFocus()
		end,
		OnAccept = function(self)
			local name = self.editBox:GetText()
			if name and name ~= "" and GuildInvite then
				GuildInvite(name)
			end
		end,
		EditBoxOnEnterPressed = function(self)
			local parent = self:GetParent()
			local name = parent.editBox:GetText()
			if name and name ~= "" and GuildInvite then
				GuildInvite(name)
			end
			parent:Hide()
		end,
		EditBoxOnEscapePressed = function(self)
			self:GetParent():Hide()
		end,
		timeout = 0,
		whileDead = 1,
		hideOnEscape = 1,
		preferredIndex = 3,
	}
end

function BFL_GuildFrame_OnLoad(frame)
	local GF = BFL:GetModule("GuildFrame")
	if GF then
		GF:OnLoad(frame)
	end
end

function BFL_GuildFrame_OnShow(frame)
	local GF = BFL:GetModule("GuildFrame")
	if GF then
		if not GF:EnsureEnabled() then
			frame:Hide()
			return
		end
		GF:ApplyV1Visibility(frame)

		-- Set locale text for buttons (L is not available during OnLoad, only after Initialize)
		if frame.ActionsButton and BFL.L then
			frame.ActionsButton:SetText(BFL.L.GUILD_ACTIONS_MENU or "Guild Actions")
			ApplyDefaultSlugToButton(frame.ActionsButton)
		end
		if frame.FilterOffline and BFL.L then
			frame.FilterOffline:SetText(BFL.L.GUILD_FILTER_OFFLINE or FRIENDS_LIST_OFFLINE or "Offline")
			ApplyDefaultSlugToButton(frame.FilterOffline)
		end
		if frame.SearchBox and frame.SearchBox.Instructions and BFL.L then
			frame.SearchBox.Instructions:SetText(BFL.L.GUILD_SEARCH_PLACEHOLDER or SEARCH or "Search")
		end
		-- Enlarge GuildName for visual weight
		if frame.GuildName then
			local f, _, flags = frame.GuildName:GetFont()
			if f then
				local fontFlags = flags or ""
				if BFL.FontManager and BFL.FontManager.GetDefaultUIFontFlags then
					fontFlags = BFL.FontManager:GetDefaultUIFontFlags(fontFlags)
				end
				SafeSetFont(frame.GuildName, f, 18, fontFlags)
			end
		end
		-- Pill-style filter buttons
		GF:SetupFilterPills()
		-- Every visit to the Guild tab starts with the guild message.
		GF.headerDetailMode = "motd"
		GF:UpdateHeaderEditButtons()

		-- Request roster update
		local provider = GetGuildRosterData()
		if provider and provider.IsInGuild and provider:IsInGuild() then
			GF:RequestRosterUpdate()
		end
		GF:Refresh()
		GF:UpdateResponsiveLayout()
	end
end

function BFL_GuildFrame_OnHide(frame)
	local GF = BFL:GetModule("GuildFrame")
	if GF and GF.frame == frame then
		GF:ReleaseViewData(frame)
	end
end

function BFL_GuildFrame_SearchChanged(editBox)
	local GF = BFL:GetModule("GuildFrame")
	if GF and GF:IsEnabled() then
		GF:SetSearchText(editBox:GetText())
	end
end

function BFL_GuildFrame_FilterAll()
	local GF = BFL:GetModule("GuildFrame")
	if GF and GF:IsEnabled() then
		GF:SetFilter(FILTER_ALL)
	end
end

function BFL_GuildFrame_FilterOnline()
	local GF = BFL:GetModule("GuildFrame")
	if GF and GF:IsEnabled() then
		GF:SetFilter(FILTER_ONLINE)
	end
end

function BFL_GuildFrame_FilterOffline()
	local GF = BFL:GetModule("GuildFrame")
	if GF and GF:IsEnabled() then
		GF:SetFilter(FILTER_OFFLINE)
	end
end

function BFL_GuildFrame_SortByName()
	local GF = BFL:GetModule("GuildFrame")
	if GF and GF:IsEnabled() then GF:SetSort(SORT_NAME) end
end

function BFL_GuildFrame_SortByRank()
	local GF = BFL:GetModule("GuildFrame")
	if GF and GF:IsEnabled() then GF:SetSort(SORT_RANK) end
end

function BFL_GuildFrame_SortByLevel()
	local GF = BFL:GetModule("GuildFrame")
	if GF and GF:IsEnabled() then GF:SetSort(SORT_LEVEL) end
end

function BFL_GuildFrame_SortByZone()
	local GF = BFL:GetModule("GuildFrame")
	if GF and GF:IsEnabled() then GF:SetSort(SORT_ZONE) end
end

function BFL_GuildFrame_SortByILvl()
	return
end

function BFL_GuildFrame_ShowInviteDialog()
	local GF = BFL:GetModule("GuildFrame")
	if GF and GF.ShowInviteDialog then
		GF:ShowInviteDialog()
	end
end

function BFL_GuildFrame_ShowActionsMenu(button)
	local actions = BFL:GetModule("GuildActions")
	if actions and actions.ShowGuildActionsMenu then
		local owner = button
			or (BetterFriendsFrame and BetterFriendsFrame.GuildFrame and BetterFriendsFrame.GuildFrame.ActionsButton)
			or UIParent
		actions:ShowGuildActionsMenu(owner)
	end
end

BFL.DeferredViewsSources = BFL.DeferredViewsSources or {}
BFL.DeferredViewsSources.GuildFrame = function()
	return ApplyDefaultSlugToFontString, CLASS_ICON_OFFSET, CLASS_ICON_SIZE, GetAccentColor, GetGuildActions, GetGuildRosterData, GetMemberProfession, GetRosterNickname, STATUS_ICON_SIZE, STATUS_TEX_AFK, STATUS_TEX_DND, STATUS_TEX_MOBILE, ShouldShowClassIcons, ShouldUseGuildNicknames, ZEBRA_EVEN_COLOR, ZEBRA_ODD_COLOR
end

BFL.DeferredViewsSources = BFL.DeferredViewsSources or {}
BFL.DeferredViewsSources.GuildWindow = function()
	return ApplyBetterFriendlistHeaderButtonFonts, ApplyBetterFriendlistSmallButtonFonts,
		ApplyDefaultSlugToButton, ApplyDefaultSlugToFontString, BUTTON_HEIGHT, BuildDropdownOptionsFromItems,
		CLASS_ICON_OFFSET, CLASS_ICON_SIZE, CanViewOfficerNote, GUILD_HEADER_CONTENT_HEIGHT,
		GUILD_HEADER_CONTENT_TOP, GUILD_NEWS_FILTER_IDS, GUILD_NEWS_ROW_HEIGHT, GUILD_SCROLLBAR_RESERVE,
		GetAccentColor, GetDB, GetGuildActions, GetGuildRosterData, GetSortOptions, HideGuildColumnHeaders,
		IsModernDropdown, MarkRetailRowsDirty, NAME_OFFSET_WITH_ICON, NEWS_DUNGEON_ENCOUNTER_TYPE,
		NEWS_GUILD_ACHIEVEMENT_TYPE, NEWS_ITEM_CRAFTED_TYPE, NEWS_ITEM_LOOTED_TYPE, NEWS_ITEM_PURCHASED_TYPE,
		NEWS_LEGENDARY_LOOTED_TYPE, NEWS_PLAYER_ACHIEVEMENT_TYPE, ResetGuildRenderCache, STATUS_ICON_SIZE,
		ShouldShowClassIcons, ShouldUseGuildNicknames, viewState
end
