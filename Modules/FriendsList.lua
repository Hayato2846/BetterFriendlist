-- Friends List Core Logic Module

local ADDON_NAME, BFL = ...
local FriendsList = BFL:RegisterModule("FriendsList", {})
local L = BFL.L -- Localization table
local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
local EMPTY_TABLE = {}
local ROSTER_REOPEN_SECONDS = 15
local ROSTER_RESERVE_SECONDS = 2
if table.freeze then
	table.freeze(EMPTY_TABLE)
end

-- ========================================
-- Module Dependencies
-- ========================================
local function GetDB()
	return BFL:GetModule("DB")
end
function FriendsList:GetDisplayLocation(friend)
	return BFL.GetWoWAccountLocation(friend.gameAccountInfo or friend, friend.realmName)
end
local function GetGroups()
	return BFL:GetModule("Groups")
end
local function GetColorManager()
	return BFL.ColorManager
end
local function GetFontManager()
	return BFL.FontManager
end
local function GetFilterSortRegistry()
	return BFL:GetModule("FilterSortRegistry")
end

function FriendsList:IsFriendInGameForGroup(friend, mode)
	if not friend.connected then
		return false
	end
	if friend.type == "wow" then
		return true
	end
	local account = friend.type == "bnet" and friend.gameAccountInfo
	if not account then
		return false
	end
	local client = account.clientProgram
	if mode == "any_game" then
		return account.isOnline and client and client ~= "" and client ~= "App" and client ~= "BSAp"
	end
	return client == BNET_CLIENT_WOW and account.wowProjectID == WOW_PROJECT_ID
end

do
	local function GetTagGroupAccountState(self, account, primary)
		if BFL.IsSecret and BFL:IsSecret(account) then return "unknown" end
		if account == nil then return "offline" end
		if not self:IsReadableInviteRecord(account) then return "unknown" end
		if BFL.IsSecret and BFL:IsSecret(account.isOnline) then return "unknown" end
		local online = account.isOnline
		if online == nil then online = primary end
		if not online then return "offline" end
		local client = self:GetReadableInviteField(account, "clientProgram")
		if client == (BNET_CLIENT_WOW or "WoW") then
			local project = self:GetReadableInviteField(account, "wowProjectID")
			if project == nil then return "unknown" end
			return project == WOW_PROJECT_ID and "same_flavor" or "other"
		end
		if client == "App" or client == "BSAp" or client == "CLNT" then return "app" end
		return type(client) == "string" and client ~= "" and "other" or "unknown"
	end

	function FriendsList:PassesDynamicTagGroupFilter(friend, mode)
		if mode ~= "same_flavor_online" then return true end
		if self:GetReadableInviteField(friend, "connected") ~= true then return false end
		local friendType = self:GetReadableInviteField(friend, "type")
		if friendType == "wow" then return true end
		if friendType ~= "bnet" then return false end
		local state = GetTagGroupAccountState(self, friend.gameAccountInfo, true)
		if state == "same_flavor" then return true end
		local hasApp = state == "app"
		local hasOtherGame = state == "other" or state == "unknown"
		local accounts = friend.gameAccounts
		if BFL.IsSecret and BFL:IsSecret(accounts) then return false end
		if accounts ~= nil then
			if not self:IsReadableInviteRecord(accounts) then return false end
			for _, account in ipairs(accounts) do
				state = GetTagGroupAccountState(self, account, false)
				if state == "same_flavor" then return true end
				hasApp = hasApp or state == "app"
				hasOtherGame = hasOtherGame or state == "other" or state == "unknown"
			end
		end
		-- App sessions often accompany games. Only app-only friends qualify here;
		-- any readable online account in this WoW flavor already qualified above.
		return hasApp and not hasOtherGame
	end
end

do
	local ALLIANCE_BACKGROUND = { 0.03, 0.30, 0.85 }
	local HORDE_BACKGROUND = { 0.85, 0.03, 0.03 }

	function FriendsList:GetFactionBackgroundColor(friend, playerFaction)
		if self:GetReadableInviteField(friend, "connected") ~= true then return nil end
		local faction = self:GetReadableInviteField(friend, "factionName")
		if not faction or faction == "" then
			faction = self:GetReadableInviteField(friend.gameAccountInfo, "factionName")
			if (not faction or faction == "") and friend.type == "wow" then faction = playerFaction end
		end
		if faction == "Alliance" or faction == "Allianz" or (faction and faction == FACTION_ALLIANCE) then
			return ALLIANCE_BACKGROUND
		elseif faction == "Horde" or (faction and faction == FACTION_HORDE) then
			return HORDE_BACKGROUND
		end
	end
end

local function GetLocaleSortKey(value)
	if BFL.IsSecret and BFL:IsSecret(value) then
		return ""
	end
	local compat = BFL.IntlCompat
	if compat and compat.GetSortKey then
		return compat.GetSortKey(value)
	end
	return BFL:StripAccents(value or "")
end

local IsModernDropdown = BFL.IsModernDropdown

local function SetTextureOrAtlas(texture, atlasName, fallbackFile, useAtlasSize)
	if BFL.SetTextureOrAtlas then
		return BFL.SetTextureOrAtlas(texture, atlasName, fallbackFile, useAtlasSize)
	end
	if texture and fallbackFile then
		texture:SetTexture(fallbackFile)
	end
	return false
end

local function SetGroupHeaderArrowTexture(arrow, direction, flipAtlas)
	if not arrow then
		return
	end

	local atlas = direction == "down" and "friendslist-categorybutton-arrow-down" or "friendslist-categorybutton-arrow-left"
	local fallback
	if direction == "down" then
		fallback = "Interface\\AddOns\\BetterFriendlist\\Icons\\chevron-down"
	elseif flipAtlas then
		fallback = "Interface\\AddOns\\BetterFriendlist\\Icons\\chevron-left"
	else
		fallback = "Interface\\AddOns\\BetterFriendlist\\Icons\\chevron-right"
	end

	local usedAtlas = SetTextureOrAtlas(arrow, atlas, fallback)
	if arrow.SetRotation then
		arrow:SetRotation((flipAtlas and usedAtlas) and math.pi or 0)
	end
end

local INVITE_BUTTON_ATLAS_SETS = {
	default = {
		normal = "friendslist-invitebutton-default-normal",
		pushed = "friendslist-invitebutton-default-pressed",
		disabled = "friendslist-invitebutton-default-disabled",
	},
	horde = {
		normal = "friendslist-invitebutton-horde-normal",
		pushed = "friendslist-invitebutton-horde-pressed",
		disabled = "friendslist-invitebutton-horde-disabled",
	},
	alliance = {
		normal = "friendslist-invitebutton-alliance-normal",
		pushed = "friendslist-invitebutton-alliance-pressed",
		disabled = "friendslist-invitebutton-alliance-disabled",
	},
}

local INVITE_BUTTON_FALLBACK = "Interface\\FriendsFrame\\TravelPass-Invite"
local INVITE_BUTTON_FALLBACK_TEX_COORDS = {
	normal = { 0.01562500, 0.39062500, 0.27343750, 0.52343750 },
	pushed = { 0.42187500, 0.79687500, 0.27343750, 0.52343750 },
	disabled = { 0.01562500, 0.39062500, 0.00781250, 0.25781250 },
	highlight = { 0.42187500, 0.79687500, 0.00781250, 0.25781250 },
}

local function SetTravelPassButtonTexture(texture, atlasName, fallbackState)
	local usedAtlas = false
	if BFL.IsClassic then
		if texture then
			texture:SetTexture(INVITE_BUTTON_FALLBACK)
		end
	else
		usedAtlas = SetTextureOrAtlas(texture, atlasName, INVITE_BUTTON_FALLBACK)
	end
	if not usedAtlas and texture and texture.SetTexCoord then
		local texCoord = INVITE_BUTTON_FALLBACK_TEX_COORDS[fallbackState]
		texture:SetTexCoord(texCoord[1], texCoord[2], texCoord[3], texCoord[4])
	end
end

local function SetTravelPassButtonTextures(travelPassButton, atlasSetKey)
	if not travelPassButton then
		return
	end

	local atlasSet = INVITE_BUTTON_ATLAS_SETS[atlasSetKey] or INVITE_BUTTON_ATLAS_SETS.default
	SetTravelPassButtonTexture(travelPassButton:GetNormalTexture(), atlasSet.normal, "normal")
	SetTravelPassButtonTexture(travelPassButton:GetPushedTexture(), atlasSet.pushed, "pushed")
	SetTravelPassButtonTexture(travelPassButton:GetDisabledTexture(), atlasSet.disabled, "disabled")
	SetTravelPassButtonTexture(travelPassButton:GetHighlightTexture(), "friendslist-invitebutton-highlight", "highlight")
end

local function GetDefaultUIFontFlags(flags)
	local FontManager = GetFontManager()
	if FontManager and FontManager.GetDefaultUIFontFlags then
		return FontManager:GetDefaultUIFontFlags(flags)
	end
	if FontManager and FontManager.GetFontFlags then
		return FontManager:GetFontFlags(flags)
	end
	return flags
end

local function SafeSetFont(fontObject, fontPath, fontSize, flags)
	local FontManager = GetFontManager()
	if FontManager and FontManager.SafeSetFont then
		return FontManager:SafeSetFont(fontObject, fontPath, fontSize, flags)
	end
	if not fontObject or not fontObject.SetFont or not fontPath or not fontSize then
		return false
	end
	local ok, result = pcall(fontObject.SetFont, fontObject, fontPath, fontSize, flags)
	return ok and result ~= false
end

function FriendsList:CreateGameAccountBadge(parent)
	local badge = CreateFrame("Frame", nil, parent)
	badge:SetSize(16, 16)
	badge:Hide()

	local background = badge:CreateTexture(nil, "OVERLAY", nil, 1)
	background:SetAllPoints(badge)
	background:SetColorTexture(0.1, 0.1, 0.1, 0.9)
	local mask = badge:CreateMaskTexture(nil, "OVERLAY")
	mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
	mask:SetAllPoints(badge)
	background:AddMaskTexture(mask)
	badge.gameAccountBadgeBg = background

	local label = badge:CreateFontString(nil, "OVERLAY", nil, 2)
	label:SetPoint("CENTER")
	label:SetJustifyH("CENTER")
	badge.gameAccountBadgeText = label
	return badge
end

function FriendsList:SetGameAccountBadge(badge, icon, count)
	if not badge then return end
	local background, label = badge.gameAccountBadgeBg, badge.gameAccountBadgeText
	if not count or count < 2 then
		badge:Hide()
		background:Hide()
		label:Hide()
		return
	end

	local size = math.max(14, math.floor(icon:GetWidth() * 0.54))
	badge:SetSize(size, size)
	SafeSetFont(label, STANDARD_TEXT_FONT, math.max(10, math.floor(size * 0.55)), GetDefaultUIFontFlags("OUTLINE"))
	local r, g, b = 1, 0.82, 0
	if BFL.GetThemeAccentColor then r, g, b = BFL:GetThemeAccentColor(r, g, b, 1) end
	label:SetTextColor(r, g, b, 1)
	if badge.accountCount ~= count then
		label:SetText(tostring(count))
		badge.accountCount = count
	end
	badge:ClearAllPoints()
	badge:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 4, -4)
	background:SetShown(not BFL.GetEffectiveTheme or BFL:GetEffectiveTheme() ~= "atrocity")
	label:Show()
	badge:Show()
end

local function ApplyDefaultSlugToFontString(fontString)
	local FontManager = GetFontManager()
	if FontManager and FontManager.ApplyDefaultSlugToFontString then
		FontManager:ApplyDefaultSlugToFontString(fontString)
	end
end

local function AddChatMessage(message)
	if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		DEFAULT_CHAT_FRAME:AddMessage(message)
	end
end

local function GetFriendsListModule()
	return BFL:GetModule("FriendsList")
end

-- ========================================
-- Constants
-- ========================================
local BUTTON_TYPE_FRIEND = 1
local BUTTON_TYPE_GROUP_HEADER = 2
local BUTTON_TYPE_INVITE_HEADER = 3
local BUTTON_TYPE_INVITE = 4
local BUTTON_TYPE_DIVIDER = 5
local BUTTON_TYPE_VIEW_NOTICE = 6
local BUTTON_TYPE_SELF = 7
local MAX_MULTI_ACCOUNT_ROW_ENTRIES = 2 -- Info Line Formatting (Phase 22)
local LARGE_BNET_FRIEND_LIST_THRESHOLD = 100
local VERY_LARGE_BNET_FRIEND_LIST_THRESHOLD = 300
local EXTREME_BNET_FRIEND_LIST_THRESHOLD = 600
local LARGE_FRIENDS_LIST_MAX_BATCH_SIZE = 25
local VERY_LARGE_FRIENDS_LIST_MAX_BATCH_SIZE = 20
local EXTREME_FRIENDS_LIST_MAX_BATCH_SIZE = 15
local FRIENDS_LIST_UPDATE_TIME_BUDGET_MS = 4
local GetFriendsListProfileTime = debugprofilestop

-- Forward declarations for helpers referenced before their definitions
local ShouldShowMultiAccountRow

-- Reference to Groups (Upvalue shared by all functions)
local friendGroups = {}

-- Race condition protection
local isUpdatingFriendsList = false
local hasPendingUpdate = false
-- Declare before the OnShow callbacks so they read this local dirty flag.
local needsRenderOnShow = true
-- Reused scratch arrays for OptimizedGroupToggle.
local _ogtItems, _ogtNewItems = {}, {}

-- ========================================
-- PERFY OPTIMIZATION (Phase 2A): Named Event Callbacks
-- Pre-define event handlers to eliminate closure allocation overhead
-- These are called 1000s of times per session, closures are expensive!
-- ========================================

local function EventCallback_FriendListUpdate()
	local friends = BFL.FriendsList
	if friends:HasWoWFriendListGrown() then
		friends:ScheduleRefresh("wow-friend-added", 0)
	else
		friends:OnFriendListUpdate()
	end
end

local function EventCallback_BNetFriendListSizeChanged()
	local DB = GetDB()
	if DB and DB.ClearTitleFriendGroupKeys then DB:ClearTitleFriendGroupKeys() end
	BFL.FriendsList:ScheduleRefresh("bnet-list-size", 0)
end

local function EventCallback_BNetAccountOnline()
	local DB = GetDB()
	if DB and DB.InvalidateTitleFriendGroupKeys then DB:InvalidateTitleFriendGroupKeys() end
	BFL.FriendsList:OnFriendListUpdate()
end

local function EventCallback_BNetAccountOffline()
	local DB = GetDB()
	if DB and DB.InvalidateTitleFriendGroupKeys then DB:InvalidateTitleFriendGroupKeys() end
	BFL.FriendsList:OnFriendListUpdate()
end

local function EventCallback_BNetFriendInfoChanged(friendIndex)
	local DB = GetDB()
	if DB and DB.InvalidateTitleFriendGroupKeys then DB:InvalidateTitleFriendGroupKeys() end
	BFL.FriendsList:OnBNetFriendInfoChanged(friendIndex)
end

local function EventCallback_BNetInfoChanged()
	BFL.FriendsList:OnFriendListUpdate()
end

local function RegisterOptionalEventCallback(eventName, callback, priority)
	pcall(function()
		BFL:RegisterEventCallback(eventName, callback, priority)
	end)
end

local function EventCallback_BNetConnected()
	BFL.FriendsList:OnFriendListUpdate()
end

local function EventCallback_BNetDisconnected()
	local DB = GetDB()
	if DB and DB.ClearTitleFriendGroupKeys then DB:ClearTitleFriendGroupKeys() end
	BFL.FriendsList:OnFriendListUpdate()
end

local function InvalidateInviteFilter()
	local list = BFL.FriendsList
	local registry = GetFilterSortRegistry()
	if not registry then return false end
	local plans = registry.GetSmartGroupPlans and registry:GetSmartGroupPlans()
	local depends = list.filterMode ~= "all" and registry.QuickFilterUsesInviteState and registry:QuickFilterUsesInviteState(list.filterMode)
	if plans and not depends then
		for _, plan in ipairs(plans) do
			if plan.usesInviteState then depends = true; break end
		end
	end
	if depends then
		-- An identical table snapshot can have a different set of invite targets.
		list.lastBuildSignature = nil
		return true
	end
	return false
end

-- Group membership also affects the regular invite buttons.
local function EventCallback_GroupRosterUpdate()
	InvalidateInviteFilter()
	BFL.FriendsList:OnFriendListUpdate()
end

local EventCallback_BNetInviteListInitialized, EventCallback_BNetInviteAdded
do
	local function ShowNativeFriendRequestToast(event, ...)
		-- Both Battle.net and Title Friend requests use the same Blizzard events.
		local toast = BNToastFrame
		if not toast or type(toast.OnEvent) ~= "function" or toast:IsEventRegistered(event)
			or GetCVar("showToastWindow") == "0" or GetCVar("showToastFriendRequest") == "0"
			or BFL:IsGameRuleActive("IngameFriendsListDisabled")
		then
			return
		end
		toast:OnEvent(event, ...)
	end

	function EventCallback_BNetInviteListInitialized(count)
		if not BFL:IsSecret(count) and type(count) == "number" and count > 0 then
			ShowNativeFriendRequestToast("BN_FRIEND_INVITE_LIST_INITIALIZED", count)
		end
		BFL.FriendsList:ScheduleRefresh("bnet-invite", 0.05) -- Defer synchronous request-card event handling
	end

	function EventCallback_BNetInviteAdded()
		ShowNativeFriendRequestToast("BN_FRIEND_INVITE_ADDED")

		local collapsed = GetCVarBool("friendInvitesCollapsed")
		if collapsed then
			BFL.FriendsList:FlashInviteHeader()
		end
		BFL.FriendsList:ScheduleRefresh("bnet-invite", 0.05)
	end
end

local function EventCallback_BNetInviteRemoved()
	BFL.FriendsList:ScheduleRefresh("bnet-invite", 0.05)
end

-- Bound method for UpdateFriendsList throttle timer
local function Timer_UpdateFriendsList()
	if BFL.FriendsList then
		local list = BFL.FriendsList
		local noteIndex = list.pendingNoteIndex
		list.updateTimer, list.pendingNoteIndex = nil, nil
		if noteIndex then
			if list:TryRefreshFriendNote(noteIndex) then return end
			list:InvalidateReopenRoster()
		end
		list:UpdateFriendsList()
	end
end

local RENDER_ONLY_REFRESH_REASONS = {
	["friend-tags"] = true,
	["friend-tags-assignment"] = true,
	["character-specs"] = true,
	["group-order"] = true,
	["native-friend-search"] = true,
	["native-friend-search-release"] = true,
	filter = true,
	search = true,
}

local function IsRenderOnlyRefresh(reason)
	return RENDER_ONLY_REFRESH_REASONS[tostring(reason or "")] == true
end

local function Timer_ScheduledFriendsListRefresh()
	local self = BFL.FriendsList
	if not self then
		return
	end
	local ignoreVisibility = self.scheduledRefreshIgnoreVisibility == true
	local renderOnly = self.scheduledRefreshRenderOnly == true
	self.scheduledRefreshTimer = nil
	self.scheduledIncompleteOnly = nil
	self.scheduledRefreshIgnoreVisibility = nil
	self.scheduledRefreshRenderOnly = nil
	self.scheduledRefreshNextFrame = nil
	if not ignoreVisibility and not (BetterFriendsFrame and BetterFriendsFrame:IsShown()) then
		needsRenderOnShow = true
		return
	end
	if self.UpdateFontCache then
		self:UpdateFontCache()
	end
	if renderOnly then
		if self.UpdateSettingsCache then
			self:UpdateSettingsCache()
		end
		self:RenderDisplay(ignoreVisibility)
		if self.UpdateSendMessageButton then
			self:UpdateSendMessageButton()
		end
	else
		self:UpdateFriendsList(ignoreVisibility)
	end
end

-- PERFY OPTIMIZATION (Phase 2A): Pre-defined SetScript Handlers
local function FriendButton_OnSizeChanged(self, width, height)
	local padding = self.textRightPadding or 80
	local leftInset = self.textLeftInset or 44
	local nameWidth = width - leftInset - padding
	if nameWidth < 10 then
		nameWidth = 10
	end
	if self.Name then
		self.Name:SetWidth(nameWidth)
	end
	if self.Info then
		self.Info:SetWidth(nameWidth)
	end
	if self.multiAccountRow then
		self.multiAccountRow:SetWidth(nameWidth)
	end
end

-- Performance Caches (Phase 9.7)
local uidCache = {} -- Interned strings for UIDs (bnet_Tag123)
local displayFormatBlueprint = nil -- Parsed structure for fast string building

-- Selected friend for "Send Message" button (matching Blizzard's FriendsFrame)
FriendsList.selectedFriend = nil
FriendsList.selectedFriendUID = nil
FriendsList.selectedButton = nil -- Reference to the selected button for highlight management

-- BFL-owned invite restriction ordering. Blizzard keeps native constants local.
local INVITE_RESTRICTION_NONE = 0
local INVITE_RESTRICTION_LEADER = 1
local INVITE_RESTRICTION_FACTION = 2
local INVITE_RESTRICTION_REALM = 3
local INVITE_RESTRICTION_INFO = 4
local INVITE_RESTRICTION_CLIENT = 5
local INVITE_RESTRICTION_WOW_PROJECT_ID = 6

-- Forward Declarations for Drag Handlers (Phase 9.2 / Phase 5)
local Button_OnDragStart, Button_OnDragStop, Button_OnDragUpdate
local INVITE_RESTRICTION_WOW_PROJECT_MAINLINE = 7
local INVITE_RESTRICTION_WOW_PROJECT_CLASSIC = 8
local INVITE_RESTRICTION_MOBILE = 9
local INVITE_RESTRICTION_REGION = 10
local INVITE_RESTRICTION_QUEST_SESSION = 11
local INVITE_RESTRICTION_NO_GAME_ACCOUNTS = 12
local INVITE_RESTRICTION_GAME_MODE = 13

local CLASS_ID_TO_GAME_MODE = {}
if Enum and Enum.GameMode then
	CLASS_ID_TO_GAME_MODE[14] = Enum.GameMode.Plunderstorm
	CLASS_ID_TO_GAME_MODE[15] = Enum.GameMode.WoWHack
end

local function CanInviteGameAccountByGameMode(gameAccountInfo)
	if BFL.IsClassic or not C_GameRules or not C_GameRules.GetActiveGameMode or not Enum or not Enum.GameMode then
		return true
	end

	local standardGameMode = Enum.GameMode.Standard
	if not standardGameMode then
		return true
	end

	local otherGameMode = CLASS_ID_TO_GAME_MODE[gameAccountInfo.classID]
	local activeGameMode = C_GameRules.GetActiveGameMode()

	if otherGameMode then
		return otherGameMode == activeGameMode
	end

	return activeGameMode == standardGameMode
end

-- ========================================
-- Helper Functions
-- ========================================

-- Dynamic friend-row geometry. Text is laid out top-down with an explicit
-- three-pixel outer inset; every optional line contributes only its own line
-- height plus the small gap that precedes it.
local BASE_FONT_SIZE = 12
local FRIEND_ROW_VERTICAL_PADDING = 3
local FRIEND_ROW_LINE_GAP = 1
local LEGACY_ROW_MINIMUM, COMPACT_ROW_MINIMUM = 22, 24 -- shared stable row baselines
local MODERN_ROW_MINIMUM = 40 -- 34px Modern action button plus the shared vertical inset
local FRIEND_TEXT_BASE_RIGHT_PADDING = 25
local FRIEND_TEXT_RIGHT_ELEMENT_GAP = 24
local FRIEND_GAME_ICON_RIGHT_OFFSET = 30
local FRIEND_TAG_CONTROL_GAP = 4
local MODERN_GAME_ICON_ACTION_OFFSET = 10
FriendsList.ModernGameIconGap = 6

local function GetMultiAccountLineHeight(infoSize)
	local fontSize = infoSize or BASE_FONT_SIZE
	return math.max(12, math.floor(fontSize * 1.2), fontSize + 2)
end

local function CalculateFriendRowHeight(
	isCompactMode,
	nameSize,
	infoSize,
	infoDisabled,
	hasMultiAccountRow,
	tagExtraHeight,
	minimumHeight,
	nameContentHeight,
	fullWidthTagRows
)
	local nameFontSize = nameSize or BASE_FONT_SIZE
	local infoFontSize = infoSize or BASE_FONT_SIZE
	local nameLineHeight = nameFontSize + 2
	local infoLineHeight = infoFontSize + 2
	local resolvedNameHeight = math.max(nameLineHeight, tonumber(nameContentHeight) or nameLineHeight)
	local calculatedHeight = (FRIEND_ROW_VERTICAL_PADDING * 2) + resolvedNameHeight

	if not isCompactMode and not infoDisabled then
		calculatedHeight = calculatedHeight + FRIEND_ROW_LINE_GAP + infoLineHeight
		if hasMultiAccountRow then
			calculatedHeight = calculatedHeight + FRIEND_ROW_LINE_GAP + GetMultiAccountLineHeight(infoFontSize)
		end
	end

	local resolvedTagExtraHeight = math.max(0, tonumber(tagExtraHeight) or 0)
	local resolvedMinimumHeight = tonumber(minimumHeight) or 1
	if fullWidthTagRows and resolvedTagExtraHeight > 0 then
		return math.max(resolvedMinimumHeight, math.ceil(calculatedHeight)) + math.ceil(resolvedTagExtraHeight)
	end
	calculatedHeight = calculatedHeight + resolvedTagExtraHeight
	return math.max(resolvedMinimumHeight, math.ceil(calculatedHeight))
end

function FriendsList:CalculateFriendRowHeight(
	nameSize,
	infoSize,
	infoDisabled,
	hasMultiAccountRow,
	tagExtraHeight,
	minimumHeight,
	nameContentHeight,
	fullWidthTagRows
)
	return CalculateFriendRowHeight(
		false,
		nameSize,
		infoSize,
		infoDisabled,
		hasMultiAccountRow,
		tagExtraHeight,
		minimumHeight,
		nameContentHeight,
		fullWidthTagRows
	)
end

local function GetFriendControlTopOffset(controlLaneHeight, controlHeight)
	controlLaneHeight = math.max(1, tonumber(controlLaneHeight) or 1)
	controlHeight = math.max(1, tonumber(controlHeight) or 1)
	return -math.floor(math.max(0, controlLaneHeight - controlHeight) / 2)
end

local function GetFriendControlSizes(controlLaneHeight, isModern)
	controlLaneHeight = math.max(1, tonumber(controlLaneHeight) or 1)
	-- Compact rows need a clearly legible status marker. Cap the normal layout
	-- at Blizzard's 16px size while retaining a 14px marker in the 24px lane.
	local statusSize = math.min(controlLaneHeight, math.min(16, math.max(12, math.floor(controlLaneHeight * 0.60))))
	local gameIconSize = math.floor(controlLaneHeight * 0.82)
	local actionHeight = math.floor(controlLaneHeight * 0.94)
	local actionWidth = math.floor(actionHeight * 0.75)
	if isModern then
		gameIconSize = math.min(20, gameIconSize)
		actionHeight = math.min(34, actionHeight)
		actionWidth = actionHeight
	end
	return statusSize, gameIconSize, actionWidth, actionHeight
end

local function GetFriendTagRowRightInset(controlLaneHeight, isModern)
	local _, gameIconSize, actionWidth = GetFriendControlSizes(controlLaneHeight, isModern)
	if isModern then
		-- Modern cards place the game icon actionSize + 10px from the right.
		-- Reserve exactly that geometry plus a small chip/control gap.
		return actionWidth + MODERN_GAME_ICON_ACTION_OFFSET + gameIconSize + FRIEND_TAG_CONTROL_GAP
	end
	-- Legacy cards anchor the game icon 30px from the right edge. It is the
	-- left-most right-side control and therefore defines the usable chip width.
	return math.max(actionWidth, FRIEND_GAME_ICON_RIGHT_OFFSET + gameIconSize) + FRIEND_TAG_CONTROL_GAP
end

function FriendsList:GetFavoriteIconAtlas(style)
	if style == "modern" then
		return "friends-icon-favorites"
	elseif style == "blizzard" then
		return "friendslist-favorite"
	end
end

local function GetFavoriteIconLayout(fontSize, style)
	fontSize = tonumber(fontSize) or BASE_FONT_SIZE
	local bflIconSize = math.max(1, math.floor(fontSize * 0.70))
	local isBlizzard = style == "blizzard"
	local iconSize = isBlizzard and math.max(1, math.floor(fontSize * 1.2))
		or (style == "modern" and math.max(1, math.floor(fontSize * 0.9)))
		or bflIconSize
	local sizeDifferenceOffset = isBlizzard and math.floor((iconSize - bflIconSize) / 2) or 0
	return {
		iconSize = iconSize,
		-- Keep the release anchoring: both artworks sit against the character
		-- name even though Blizzard's atlas is physically larger.
		xOffset = 2 - sizeDifferenceOffset,
		yOffset = sizeDifferenceOffset,
		-- The suffix already begins with one space. Three explicit spaces leave
		-- both favorite artworks enough breathing room before the following info
		-- while avoiding Blizzard's previous five-space reservation from #119.
		compactSpacer = "   ",
		rightPadding = iconSize + 2,
	}
end

function FriendsList:GetModernGameIcons(friend, controlLaneHeight)
	local settings = self.settingsCache or EMPTY_TABLE
	if not friend or friend.type ~= "bnet" or not friend.connected or settings.showGameIcon == false
		or settings.showMultiAccountInfo == false then return nil, 0 end
	local primary = self:GetReadableInviteField(friend.gameAccountInfo, "clientProgram")
	if type(primary) ~= "string" or primary == "" or not self:IsReadableInviteRecord(friend.gameAccounts) then return nil, 0 end
	local _, iconSize, actionWidth = GetFriendControlSizes(controlLaneHeight, true)
	local singleIconPadding = actionWidth + MODERN_GAME_ICON_ACTION_OFFSET + iconSize + FRIEND_TEXT_RIGHT_ELEMENT_GAP
	local stride = iconSize + FriendsList.ModernGameIconGap
	local width = self.GetButtonWidth and self:GetButtonWidth() or 0
	local capacity = math.floor((width - 38 - singleIconPadding - 100) / stride)
	if capacity < 1 then return nil, 0 end

	local representatives = {}
	local counts = BFL.Compat.CountOnlineGameAccountsByClient(friend.gameAccounts, representatives)
	local count = 0
	for _, account in ipairs(representatives) do
		if account.clientProgram ~= primary then
			count = count + 1
			representatives[count] = account
			if count == capacity then break end
		end
	end
	for index = #representatives, count + 1, -1 do representatives[index] = nil end
	return representatives, count * stride, counts
end

local function GetFriendTextRightPadding(
	self,
	friend,
	isModern,
	isCompactMode,
	nameSize,
	infoSize,
	showFavoriteIcon
)
	local settings = self and self.settingsCache or nil
	local showGameIcon = not settings or settings.showGameIcon
	if showGameIcon == nil then
		showGameIcon = true
	end

	local isConnectedBNetFriend = friend and friend.type == "bnet" and friend.connected == true
	local hasGameIcon = isConnectedBNetFriend
		and showGameIcon
		and friend.gameAccountInfo
		and friend.gameAccountInfo.clientProgram
		and friend.gameAccountInfo.clientProgram ~= ""
	-- Modern cards always expose their right-side social action, including
	-- WoW-only friends. Reserve that space during both measurement and render
	-- so long title/contact names wrap before the button instead of underneath it.
	local hasActionButton = friend ~= nil and (isModern or isConnectedBNetFriend)

	local minimumHeight = isCompactMode and COMPACT_ROW_MINIMUM or (isModern and MODERN_ROW_MINIMUM or 34)
	local iconBaseRowHeight = CalculateFriendRowHeight(
		isCompactMode,
		nameSize,
		infoSize,
		settings and settings.infoDisabled or false,
		false,
		0,
		minimumHeight
	)

	local padding = FRIEND_TEXT_BASE_RIGHT_PADDING
	local additionalGames, extraGameIconWidth, gameCounts
	if hasGameIcon then
		if isModern and self then
			additionalGames, extraGameIconWidth, gameCounts = self:GetModernGameIcons(friend, iconBaseRowHeight)
			local _, iconSize, actionWidth = GetFriendControlSizes(iconBaseRowHeight, true)
			padding = actionWidth + MODERN_GAME_ICON_ACTION_OFFSET + iconSize + FRIEND_TEXT_RIGHT_ELEMENT_GAP + extraGameIconWidth
		else
			local gameIconSize = math.floor(iconBaseRowHeight * 0.82)
			padding = FRIEND_GAME_ICON_RIGHT_OFFSET + gameIconSize + FRIEND_TEXT_RIGHT_ELEMENT_GAP
		end
	elseif hasActionButton then
		local actionHeight = math.floor(iconBaseRowHeight * 0.94)
		local actionWidth = math.floor(actionHeight * 0.75)
		padding = actionWidth + FRIEND_TEXT_RIGHT_ELEMENT_GAP
	end

	if showFavoriteIcon then
		local favoriteLayout = GetFavoriteIconLayout(nameSize, settings and settings.favoriteIconStyle)
		padding = padding + favoriteLayout.rightPadding
	end
	return padding, additionalGames, extraGameIconWidth, gameCounts
end

function FriendsList:GetFavoriteIconLayout(fontSize, style)
	return GetFavoriteIconLayout(fontSize, style)
end

function FriendsList:GetFriendTextRightPadding(friend, isModern, isCompactMode, nameSize, infoSize, showFavoriteIcon)
	return GetFriendTextRightPadding(
		self,
		friend,
		isModern,
		isCompactMode,
		nameSize,
		infoSize,
		showFavoriteIcon
	)
end

local function ConfigureNameMeasureFont(self, measure, nameFontSize)
	if self.fontCache and self.fontCache.namePath then
		local outline = self.fontCache.nameOutline
		if outline == "NONE" then
			outline = ""
		end
		SafeSetFont(measure, self.fontCache.namePath, nameFontSize, outline)
	else
		local _, _, flags = measure:GetFont()
		SafeSetFont(measure, STANDARD_TEXT_FONT, nameFontSize, GetDefaultUIFontFlags(flags))
	end
end

local function MeasureWrappedFriendNameHeight(self, nameSize, nameText, nameWidth, friend)
	local nameFontSize = nameSize or BASE_FONT_SIZE
	local nameLineHeight = nameFontSize + 2
	local fallbackContentHeight = nameLineHeight * 2
	local fontCacheVersion = self and self.fontCacheVersion or 0
	if
		type(friend) == "table"
		and friend._bflMeasuredNameText == nameText
		and friend._bflMeasuredNameWidth == nameWidth
		and friend._bflMeasuredNameSize == nameFontSize
		and friend._bflMeasuredNameFontVersion == fontCacheVersion
	then
		return friend._bflMeasuredNameHeight
	end

	if not nameText or nameText == "" or not nameWidth or nameWidth <= 0 then
		return math.max(nameLineHeight, math.ceil(fallbackContentHeight))
	end

	if self and not self.nameMeasure then
		local parent = self.settingsSampleParent or BetterFriendsFrame or UIParent
		if parent then
			self.nameMeasure = parent:CreateFontString(nil, "ARTWORK")
			self.nameMeasure:Hide()
			self.nameMeasure:SetJustifyH("LEFT")
			self.nameMeasure:SetWordWrap(true)
			if self.nameMeasure.SetNonSpaceWrap then
				self.nameMeasure:SetNonSpaceWrap(true)
			end
		end
	end

	if not (self and self.nameMeasure) then
		return math.max(nameLineHeight, math.ceil(fallbackContentHeight))
	end

	local measure = self.nameMeasure
	ConfigureNameMeasureFont(self, measure, nameFontSize)

	measure:SetWidth(nameWidth)
	if measure.SetMaxLines then
		measure:SetMaxLines(0)
	end
	-- Retail 12.1 retains a FontString's previous wrapping geometry until its
	-- height constraint is cleared. Blizzard does the same reset in the
	-- Objective Tracker before measuring variable-height text.
	measure:SetHeight(0)
	measure:SetText(nameText)

	-- Follow Blizzard's Objective Tracker contract and consume only the height
	-- resolved after the reset. GetStringHeight can briefly retain the previous
	-- wrapped text when Compact Mode changes the same measuring FontString from
	-- a long single-row label back to the normal name-only label.
	local measuredHeight = measure:GetHeight() or 0
	-- Keep the live row safe from sub-pixel rounding differences between the
	-- hidden measuring string and the ScrollBox-created FontString. This also
	-- gives CJK/non-space names an explicit multi-line minimum instead of
	-- allowing the live FontString to fall back to an ellipsis.
	if measure.GetUnboundedStringWidth then
		local unboundedWidth = measure:GetUnboundedStringWidth() or 0
		if unboundedWidth > 0 then
			local wrappedLines = math.max(1, math.ceil(unboundedWidth / math.max(1, nameWidth - 1)))
			local measuredLineHeight = measure.GetLineHeight and measure:GetLineHeight() or 0
			measuredHeight = math.max(measuredHeight, wrappedLines * math.max(nameLineHeight, measuredLineHeight))
		end
	end
	if measuredHeight <= 0 then
		measuredHeight = fallbackContentHeight
	end

	local result = math.max(nameLineHeight, math.ceil(measuredHeight))
	if type(friend) == "table" then
		friend._bflMeasuredNameText = nameText
		friend._bflMeasuredNameWidth = nameWidth
		friend._bflMeasuredNameSize = nameFontSize
		friend._bflMeasuredNameFontVersion = fontCacheVersion
		friend._bflMeasuredNameHeight = result
	end
	return result
end

function FriendsList:MeasureWrappedFriendNameHeight(nameSize, nameText, nameWidth)
	return MeasureWrappedFriendNameHeight(self, nameSize, nameText, nameWidth)
end

local BNET_FRIEND_TAG_BITS = {
	[0] = 1,
	[1] = 2,
	[2] = 4,
	[3] = 8,
	[4] = 16,
	[5] = 32,
	[6] = 64,
	[7] = 128,
	[8] = 256,
	[9] = 512,
}

local function CopyFriendTags(friendTags)
	if type(friendTags) ~= "table" then
		return nil, nil
	end
	local copy = {}
	local mask = 0
	for index, tag in ipairs(friendTags) do
		copy[index] = tag
		local tagBit = BNET_FRIEND_TAG_BITS[tag]
		if tagBit then
			mask = mask and (mask + tagBit) or nil
		else
			-- Preserve correctness if Retail adds a new enum before this compact
			-- snapshot is updated. Unknown masks keep the conservative fallback.
			mask = nil
		end
	end
	return copy, mask
end

local function GetSafeBNetAccountName(accountInfo)
	local accountName = accountInfo and accountInfo.accountName
	if BFL:IsSecret(accountName) then
		return nil
	end
	if accountName == nil or accountName == "" or accountName == "???" then
		return nil
	end
	return accountName
end

local function IsBNetFriendIdentityReady(accountInfo)
	if not accountInfo then
		return false
	end
	-- Title friends do not expose a BattleTag. Their loaded account ID is the
	-- identity used below; waiting for a BattleTag would block every friend.
	if BFL.IsTitleFriend and BFL.IsTitleFriend(accountInfo) then
		return not BFL:IsSecret(accountInfo.bnetAccountID) and type(accountInfo.bnetAccountID) == "number"
	end
	local battleTag = accountInfo.battleTag
	return not BFL:IsSecret(battleTag) and type(battleTag) == "string" and battleTag ~= ""
end

local function AreSafeValuesEqual(left, right)
	if BFL:IsSecret(left) or BFL:IsSecret(right) then
		return false
	end
	return left == right
end

local function AreFriendTagsEqual(left, right)
	if not FriendsList:IsReadableInviteRecord(left) or not FriendsList:IsReadableInviteRecord(right) then return nil end
	if #left ~= #right then return false end
	for index = 1, #left do
		local old, current = left[index], right[index]
		if BFL:IsSecret(old) or BFL:IsSecret(current) then return nil end
		if old ~= current then return false end
	end
	return true
end

local GAME_ACCOUNT_COMPARE_FIELDS = {
	"gameAccountID",
	"clientProgram",
	"subIcon",
	"isOnline",
	"isGameBusy",
	"isGameAFK",
	"isAFK",
	"isDND",
	"isAppearOffline",
	"wowProjectID",
	"characterName",
	"realmName",
	"realmDisplayName",
	"realmID",
	"hasRealmInfo",
	"factionName",
	"classID",
	"className",
	"classFilename",
	"areaName",
	"characterLevel",
	"richPresence",
	"playerGuid",
	"regionID",
	"isInCurrentRegion",
	"hasCompatibleRuleSetForParty",
	"timerunningSeasonID",
	"guildName",
	"inviteRestriction",
}

local function AreGameAccountInfosEqual(left, right, keepRace)
	if BFL:IsSecret(left) or BFL:IsSecret(right) then return false end
	if type(left) ~= "table" or type(right) ~= "table" then
		return left == right
	end
	if not FriendsList:IsReadableInviteRecord(left) or not FriendsList:IsReadableInviteRecord(right) then return false end
	local normalize = BFL.Compat.NormalizeRulesetDisplayName
	if normalize(left.ruleSetDisplayName) ~= normalize(right.ruleSetDisplayName) then return false end
	for _, fieldName in ipairs(GAME_ACCOUNT_COMPARE_FIELDS) do
		if not AreSafeValuesEqual(left[fieldName], right[fieldName]) then
			return false
		end
	end
	return not keepRace or AreSafeValuesEqual(left.raceName, right.raceName)
end

-- Each byte maps a named field to its value slot. The shape string is shared
-- by records with the same fields, and the array stores only present values.
local function CreateCompactRosterLayout(fields, mutable)
	local slots = {}
	for index, field in ipairs(fields) do slots[field] = index end
	local unpackValues = unpack or table.unpack
	local layout = {
		__index = function(record, field)
			local slot = slots[field]
			local valueSlot = slot and string.byte(record[1], slot)
			if valueSlot and valueSlot > 0 then return rawget(record, valueSlot + 1) end
		end,
	}
	if mutable then
		layout.__newindex = function(record, field, value)
			local slot = slots[field]
			local valueSlot = slot and string.byte(record[1], slot)
			if valueSlot and valueSlot > 0 then
				rawset(record, valueSlot + 1, value)
			else
				rawset(record, field, value)
			end
		end
	end

	local function Pack(record, fieldCount, skipSlot)
		local positions, values, count = {}, {}, 0
		for slot = 1, fieldCount do
			local value
			if slot ~= skipSlot then value = record[fields[slot]] end
			if BFL:IsSecret(value) then return record end
			if value ~= nil then
				count = count + 1
				values[count] = value
				positions[slot] = count
			else
				positions[slot] = 0
			end
		end
		return setmetatable({ string.char(unpackValues(positions, 1, fieldCount)), unpackValues(values, 1, count) }, layout)
	end
	return Pack, layout, slots
end

do
	local fields = {}
	for _, field in ipairs(GAME_ACCOUNT_COMPARE_FIELDS) do fields[#fields + 1] = field end
	fields[#fields + 1] = "ruleSetDisplayName"
	fields[#fields + 1] = "bflRestriction"
	fields[#fields + 1] = "bflIsInvitable"
	fields[#fields + 1] = "raceName" -- Last slot, retained only for opted-in observation.
	local packRecord, compact, slots = CreateCompactRosterLayout(fields)

	function FriendsList:IsCompactGameAccount(account)
		return self:IsReadableInviteRecord(account) and getmetatable(account) == compact
	end

	local function Pack(self, account, keepRace, cache)
		if not self:IsReadableInviteRecord(account) then return account end
		local prior = cache[account]
		if prior then return prior end
		-- An unreadable display hint must not retain an entire native record.
		local omitLabel = not BFL.Compat.NormalizeRulesetDisplayName(account.ruleSetDisplayName)
		local packed = packRecord(account, keepRace and #fields or #fields - 1, omitLabel and slots.ruleSetDisplayName)
		cache[account] = packed
		return packed
	end

	local function PackList(self, list, keepRace, cache)
		for index, account in ipairs(list or EMPTY_TABLE) do
			list[index] = Pack(self, account, keepRace, cache)
		end
	end

	function FriendsList:CompactRosterGameAccounts(friend, keepRace, cache)
		local selected = friend.gameAccountInfo
		local focused = friend.originalGameAccountInfo or selected
		local focusedSource = focused
		local id = self:GetReadableInviteField(focused, "gameAccountID")
		if type(id) == "number" and id > 0 then
			for _, account in ipairs(friend.gameAccounts or friend.invitableAccounts or EMPTY_TABLE) do
				if self:GetReadableInviteField(account, "gameAccountID") == id
					and AreGameAccountInfosEqual(focused, account, keepRace) then
					focusedSource = account
					break
				end
			end
		end

		local packedFocus = Pack(self, focusedSource, keepRace, cache)
		if friend.originalGameAccountInfo then friend.originalGameAccountInfo = packedFocus end
		if friend.knownCharacterPrimary then friend.knownCharacterPrimary = packedFocus end
		if not BFL:IsSecret(selected) and not BFL:IsSecret(focused) and selected == focused then
			friend.gameAccountInfo = packedFocus
		else
			friend.gameAccountInfo = Pack(self, selected, keepRace, cache)
		end
		PackList(self, friend.gameAccounts, keepRace, cache)
		PackList(self, friend.invitableAccounts, keepRace, cache)
		wipe(cache)
	end
end

local function IsVisibleGameAccount(client)
	return client ~= BNET_CLIENT_APP and client ~= "CLNT" and client ~= "BSAp"
end

local function FindGameAccountByID(gameAccounts, gameAccountID)
	if not FriendsList:IsReadableInviteRecord(gameAccounts) then return nil end
	for _, gameAccountInfo in ipairs(gameAccounts) do
		if FriendsList:GetReadableInviteField(gameAccountInfo, "gameAccountID") == gameAccountID then
			return gameAccountInfo
		end
	end
	return nil
end

local function FormatColorCode(r, g, b, a)
	local alpha = a
	if alpha == nil then
		alpha = 1
	end
	return string.format(
		"|c%02x%02x%02x%02x",
		math.floor(alpha * 255),
		math.floor((r or 1) * 255),
		math.floor((g or 1) * 255),
		math.floor((b or 1) * 255)
	)
end

local GROUP_HEADER_TEXT_GAP = 4

local EnsureGroupHeaderFont

local function GetGroupHeaderFontString(button)
	if not button then
		return nil
	end
	return button.HeaderText or (button.GetFontString and button:GetFontString())
end

local function DecodeUTF8Codepoint(text, index)
	local first = string.byte(text, index)
	if not first then
		return nil
	end
	if first <= 0x7F then
		return first, index + 1
	end

	local second = string.byte(text, index + 1)
	if not second or second < 0x80 or second > 0xBF then
		return nil
	end
	if first >= 0xC2 and first <= 0xDF then
		return ((first - 0xC0) * 0x40) + (second - 0x80), index + 2
	end

	local third = string.byte(text, index + 2)
	if not third or third < 0x80 or third > 0xBF then
		return nil
	end
	if first >= 0xE0 and first <= 0xEF then
		if (first == 0xE0 and second < 0xA0) or (first == 0xED and second > 0x9F) then
			return nil
		end
		return ((first - 0xE0) * 0x1000) + ((second - 0x80) * 0x40) + (third - 0x80), index + 3
	end

	local fourth = string.byte(text, index + 3)
	if not fourth or fourth < 0x80 or fourth > 0xBF then
		return nil
	end
	if first >= 0xF0 and first <= 0xF4 then
		if (first == 0xF0 and second < 0x90) or (first == 0xF4 and second > 0x8F) then
			return nil
		end
		return
			((first - 0xF0) * 0x40000)
				+ ((second - 0x80) * 0x1000)
				+ ((third - 0x80) * 0x40)
				+ (fourth - 0x80),
			index + 4
	end

	return nil
end

local function IsLatinOrNeutralHeaderCodepoint(codepoint)
	return codepoint <= 0x7F
		or (codepoint >= 0x00A0 and codepoint <= 0x036F)
		or (codepoint >= 0x1AB0 and codepoint <= 0x1AFF)
		or (codepoint >= 0x1D00 and codepoint <= 0x1DFF)
		or (codepoint >= 0x1E00 and codepoint <= 0x1EFF)
		or (codepoint >= 0x2000 and codepoint <= 0x206F)
		or (codepoint >= 0x20A0 and codepoint <= 0x20CF)
		or (codepoint >= 0x2100 and codepoint <= 0x27BF)
		or (codepoint >= 0x2C60 and codepoint <= 0x2C7F)
		or (codepoint >= 0x2E00 and codepoint <= 0x2E7F)
		or (codepoint >= 0xA720 and codepoint <= 0xA7FF)
		or (codepoint >= 0xAB30 and codepoint <= 0xAB6F)
		or (codepoint >= 0xFB00 and codepoint <= 0xFB06)
		or (codepoint >= 0xFE00 and codepoint <= 0xFE0F)
		or (codepoint >= 0xFE20 and codepoint <= 0xFE2F)
		or (codepoint >= 0x10780 and codepoint <= 0x107BF)
		or (codepoint >= 0x1DF00 and codepoint <= 0x1DFFF)
end

function FriendsList:ShouldUseNativeMultilingualGroupHeaderFont(button, text)
	if not (button and button.HeaderText) or type(text) ~= "string" then
		return false
	end

	-- Select a Blizzard font by the name's script. The default FontFamily can
	-- resolve to the client alphabet even when the name uses another script.
	local index = 1
	local nonLatin, han, cyrillic = false, false, false
	while index <= #text do
		local codepoint, nextIndex = DecodeUTF8Codepoint(text, index)
		if not codepoint then return true end
		if (codepoint >= 0x1100 and codepoint <= 0x11FF)
			or (codepoint >= 0x3130 and codepoint <= 0x318F)
			or (codepoint >= 0xA960 and codepoint <= 0xA97F)
			or (codepoint >= 0xAC00 and codepoint <= 0xD7FF) then
			-- A Korean name can also contain Han characters.
			return true, "Fonts\\2002.TTF"
		end
		han = han or (codepoint >= 0x3400 and codepoint <= 0x9FFF)
			or (codepoint >= 0xF900 and codepoint <= 0xFAFF)
		cyrillic = cyrillic or (codepoint >= 0x0400 and codepoint <= 0x052F)
			or (codepoint >= 0x2DE0 and codepoint <= 0x2DFF)
			or (codepoint >= 0xA640 and codepoint <= 0xA69F)
		nonLatin = nonLatin or not IsLatinOrNeutralHeaderCodepoint(codepoint)
		index = nextIndex
	end
	if han then
		return true, GetLocale() == "zhTW" and "Fonts\\blei00d.TTF" or "Fonts\\ARKai_T.ttf"
	end
	if cyrillic then return true, "Fonts\\FRIZQT___CYR.TTF" end
	return nonLatin
end

local function GetGroupHeaderContentWidth(fontString)
	if fontString.GetUnboundedStringWidth then
		local ok, width = pcall(fontString.GetUnboundedStringWidth, fontString)
		if ok and width then
			return width
		end
	end
	return fontString:GetStringWidth() or 0
end

local function EnsureGroupHeaderCountText(button)
	if button.CountText then
		return button.CountText
	end

	local countText = button:CreateFontString(nil, "OVERLAY")
	countText:SetJustifyH("LEFT")
	local baseFont = GetGroupHeaderFontString(button)
	local baseFontObj = baseFont and baseFont:GetFontObject()
	if baseFontObj then
		countText:SetFontObject(baseFontObj)
	elseif _G.GameFontNormal then
		countText:SetFontObject(_G.GameFontNormal)
		ApplyDefaultSlugToFontString(countText)
	else
		-- Only hardcode fallback if no FontObject is available at all
		SafeSetFont(countText, STANDARD_TEXT_FONT, 12, GetDefaultUIFontFlags(""))
	end
	EnsureGroupHeaderFont(countText)
	button.CountText = countText
	return countText
end

EnsureGroupHeaderFont = function(fs)
	if not fs then
		return
	end
	if fs:GetFontObject() then
		return
	end
	if fs:GetFont() then
		return
	end

	local fallback = _G.GameFontNormal
	if fallback then
		fs:SetFontObject(fallback)
		ApplyDefaultSlugToFontString(fs)
		return
	end

	if fallback and fallback.GetFont then
		local fontPath, fontSize, fontFlags = fallback:GetFont()
		if fontPath then
			SafeSetFont(fs, fontPath, fontSize or 12, GetDefaultUIFontFlags(fontFlags))
			return
		end
	end

	SafeSetFont(fs, STANDARD_TEXT_FONT, 12, GetDefaultUIFontFlags(""))
end

local function SyncGroupHeaderFont(fs, countFs)
	if not (fs and countFs) then
		return
	end

	local fontObj = fs:GetFontObject()
	if fontObj then
		countFs:SetFontObject(fontObj)
		-- Also apply SetFont to clear any per-instance font override
		-- that may persist from EnsureGroupHeaderCountText or previous renders
		local fontPath, fontSize, fontFlags = fs:GetFont()
		if fontPath then
			SafeSetFont(countFs, fontPath, fontSize, fontFlags or "")
		end
		return
	end

	local fontPath, fontSize, fontFlags = fs:GetFont()
	if fontPath then
		SafeSetFont(countFs, fontPath, fontSize, fontFlags)
	end
end

local function IsFontReady(fs)
	if not fs then
		return false
	end
	return (fs.GetFontObject and fs:GetFontObject()) or (fs.GetFont and fs:GetFont())
end

-- General-purpose font guard: ensures a FontString has a font before SetText
-- Prevents "FontString:SetText(): Font not set" errors and ScrollBox taint
local function EnsureFontSet(fs)
	if not fs then
		return
	end
	-- Fast path: font is already set
	if fs.GetFont and fs:GetFont() then
		return
	end
	-- Try FontObject fallback
	if fs.GetFontObject and fs:GetFontObject() then
		local obj = fs:GetFontObject()
		if obj and obj.GetFont and obj:GetFont() then
			return
		end
	end
	-- Font is NOT set: apply hardcoded fallback
	local fallback = _G.GameFontNormal
	if fallback then
		fs:SetFontObject(fallback)
		ApplyDefaultSlugToFontString(fs)
		if fs:GetFont() then
			return
		end
	end
	SafeSetFont(fs, STANDARD_TEXT_FONT, 12, GetDefaultUIFontFlags(""))
end

local function SafeSetText(fs, text)
	EnsureGroupHeaderFont(fs)
	if not IsFontReady(fs) then
		SafeSetFont(fs, STANDARD_TEXT_FONT, 12, GetDefaultUIFontFlags(""))
	end
	if IsFontReady(fs) then
		local ok = pcall(fs.SetText, fs, text or "")
		return ok
	end
	return false
end

local function EnsureHeaderFontFromButton(button, fs, countFs)
	-- Modern headers manage their own FontStrings, separate from ButtonText.
	if not (button and not button.HeaderText and button.GetNormalFontObject and fs) then
		return false
	end
	local fontObj = button:GetNormalFontObject()
	if not fontObj then
		return false
	end
	fs:SetFontObject(fontObj)
	if countFs then
		countFs:SetFontObject(fontObj)
	end
	return true
end

-- ScrollBox can recycle a header button while its font regions are between
-- initializers. Never let a failed font/text update create a self-sustaining
-- C_Timer.After(0) chain: coalesce failures and permit one next-frame retry.
local function ScheduleGroupHeaderTextRetry(button, retry)
	if not (button and C_Timer and C_Timer.After) then
		return
	end

	button._deferredHeaderUpdateCallback = retry
	button._deferredHeaderUpdateElementData = button.elementData
	if button._deferredHeaderUpdate then
		return
	end

	button._deferredHeaderUpdate = true
	C_Timer.After(0, function()
		button._deferredHeaderUpdate = false
		local callback = button._deferredHeaderUpdateCallback
		local expectedElementData = button._deferredHeaderUpdateElementData
		button._deferredHeaderUpdateCallback = nil
		button._deferredHeaderUpdateElementData = nil

		if callback and button.elementData == expectedElementData and button:IsVisible() then
			callback()
		end
	end)
end

local function ClearGroupHeaderTextRetry(button)
	button._deferredHeaderUpdateCallback = nil
	button._deferredHeaderUpdateElementData = nil
end

local function ApplyModernGroupCollapseButton(button, collapsed, showArrow, arrowAlign, textAlign, color)
	local collapseButton = button and button.HeaderText and button.CollapseButton
	if not collapseButton then
		return false
	end

	showArrow = showArrow ~= false
	arrowAlign = arrowAlign == "CENTER" and "CENTER" or arrowAlign == "RIGHT" and "RIGHT" or "LEFT"
	button._bflCollapseButtonShown = showArrow
	button._bflCollapseButtonAlign = arrowAlign
	button._bflCollapseButtonState = collapsed == true
	if not showArrow then
		collapseButton:Hide()
		return true
	end

	collapseButton:Show()
	if collapseButton.UpdateCollapsedState and collapseButton.collapsed ~= (collapsed == true) then
		collapseButton:UpdateCollapsedState(collapsed == true)
	end

	local xOffset = arrowAlign == "RIGHT" and -6 or arrowAlign == "LEFT" and 6 or 0
	if arrowAlign == "CENTER" and textAlign == "CENTER" then
		xOffset = -(FriendsList:GetCenteredGroupHeaderWidth(button) / 2) - 12
	end
	collapseButton:ClearAllPoints()
	collapseButton:SetPoint(arrowAlign, button, arrowAlign, xOffset, 0)

	local arrowColor = color or { r = 1, g = 1, b = 1, a = 1 }
	if collapseButton.Icon then
		collapseButton.Icon:SetDesaturated(true)
		collapseButton.Icon:SetVertexColor(arrowColor.r or 1, arrowColor.g or 1, arrowColor.b or 1, arrowColor.a or 1)
	end
	local highlight = collapseButton.GetHighlightTexture and collapseButton:GetHighlightTexture()
	if highlight then
		highlight:SetDesaturated(true)
		highlight:SetVertexColor(
			arrowColor.r or 1,
			arrowColor.g or 1,
			arrowColor.b or 1,
			arrowColor.a or 1
		)
	end
	return true
end

local function ApplyGroupHeaderText(button, nameText, countText, nameColor, countColor, align, tagStyle, allowDeferred)
	local fs = GetGroupHeaderFontString(button)
	if not fs then
		return
	end

	local countFs = EnsureGroupHeaderCountText(button)
	if button.TagHeaderIcon then button.TagHeaderIcon:Hide() end
	if button.RulesetHeaderIcon then button.RulesetHeaderIcon:Hide() end
	local ruleset = button.elementData and button.elementData.ruleset
	local usesIconLayout = tagStyle or ruleset
	button._bflTagHeaderWidth = nil
	if button._bflLegacyHeaderMaxLines and not usesIconLayout then
		fs:SetWidth(0)
		countFs:SetWidth(0)
		fs:SetMaxLines(button._bflLegacyHeaderMaxLines)
		fs:SetWordWrap(button._bflLegacyHeaderWordWrap)
		button._bflLegacyHeaderMaxLines = nil
		button._bflLegacyHeaderWordWrap = nil
	end
	fs:Show()
	countFs:Show()

	EnsureHeaderFontFromButton(button, fs, countFs)
	if not IsFontReady(fs) or not IsFontReady(countFs) then
		if allowDeferred ~= false then
			ScheduleGroupHeaderTextRetry(button, function()
				ApplyGroupHeaderText(button, nameText, countText, nameColor, countColor, align, tagStyle, false)
			end)
		end
		return
	end

	EnsureGroupHeaderFont(fs)
	EnsureGroupHeaderFont(countFs)
	SyncGroupHeaderFont(fs, countFs)

	local okName = SafeSetText(fs, nameText or "")
	local okCount = true
	if countText and countText ~= "" then
		okCount = SafeSetText(countFs, "(" .. countText .. ")")
	else
		okCount = SafeSetText(countFs, "")
	end
	if not okName or not okCount then
		if allowDeferred ~= false then
			ScheduleGroupHeaderTextRetry(button, function()
				ApplyGroupHeaderText(button, nameText, countText, nameColor, countColor, align, tagStyle, false)
			end)
		end
		return
	end
	ClearGroupHeaderTextRetry(button)

	if nameColor then
		fs:SetTextColor(nameColor.r, nameColor.g, nameColor.b, nameColor.a or 1)
	end
	if countColor then
		countFs:SetTextColor(countColor.r, countColor.g, countColor.b, countColor.a or 1)
	end

	local shadowX, shadowY = fs:GetShadowOffset()
	local shadowR, shadowG, shadowB, shadowA = fs:GetShadowColor()
	countFs:SetShadowOffset(shadowX, shadowY)
	countFs:SetShadowColor(shadowR, shadowG, shadowB, shadowA)

	fs:ClearAllPoints()
	countFs:ClearAllPoints()

	if button.HeaderText or usesIconLayout then
		-- The Modern 12.1 header owns independent FontStrings rather than a
		-- stateful ButtonText. Give both regions explicit, finite widths and
		-- one anchor each; this avoids the over-constrained
		-- HeaderText -> CountText -> CollapseButton chain that could make the
		-- native FontFamily layout continuously invalidate itself.
		local arrow = usesIconLayout and button._bflTagHeaderArrow
		if not usesIconLayout and button._bflCollapseButtonShown then
			arrow = button._bflCollapseButtonAlign
		end
		local arrowPadding = button.HeaderText and 32 or 22
		local leftPadding = arrow == "LEFT" and arrowPadding or 8
		local rightPadding = arrow == "RIGHT" and arrowPadding or 8
		local buttonWidth = button:GetWidth() or 0
		if usesIconLayout and buttonWidth <= 0 and allowDeferred ~= false then
			ScheduleGroupHeaderTextRetry(button, function()
				ApplyGroupHeaderText(button, nameText, countText, nameColor, countColor, align, tagStyle, false)
			end)
			return
		end
		if usesIconLayout and arrow == "CENTER" then
			if align == "LEFT" then
				rightPadding = buttonWidth / 2 + 12
			elseif align == "RIGHT" then
				leftPadding = buttonWidth / 2 + 12
			else
				leftPadding, rightPadding = arrowPadding, arrowPadding
			end
		end
		local availableWidth = math.max(1, buttonWidth - leftPadding - rightPadding)
		local countWidth = GetGroupHeaderContentWidth(countFs)
		local hasCount = countText and countText ~= ""
		if not hasCount then
			countWidth = 0
		end
		local gap = hasCount and GROUP_HEADER_TEXT_GAP or 0
		if usesIconLayout then
			countWidth = math.min(countWidth, math.max(0, availableWidth - gap - 1))
		end
		local maxNameWidth = math.max(1, availableWidth - countWidth - gap)
		local iconSpace, headerIcon = 0, nil
		if ruleset and maxNameWidth > 22 then
			local overlay = button.RulesetHeaderIconOverlay
			if not overlay then
				overlay = CreateFrame("Frame", nil, button)
				overlay:SetAllPoints(button)
				overlay.BFL_SkipSkin = true
				overlay.BFL_DarkManagedSubtree = true
				button.RulesetHeaderIconOverlay = overlay
				button.RulesetHeaderIcon = overlay:CreateTexture(nil, "OVERLAY")
			end
			local frameLevel = button:GetFrameLevel() + 2
			if overlay:GetFrameLevel() ~= frameLevel then overlay:SetFrameLevel(frameLevel) end
			headerIcon = button.RulesetHeaderIcon
			FriendsList:SetForeverGroupIcon(headerIcon, 14)
			headerIcon:Show()
			iconSpace = 14 + GROUP_HEADER_TEXT_GAP
		elseif tagStyle == "chip" then
			local chips = BFL:GetModule("TagChips")
			local iconWidth = chips and chips:ShowGroupHeaderIcon(
				button, button.elementData.tagProfile, maxNameWidth - GROUP_HEADER_TEXT_GAP - 1
			) or 0
			if iconWidth > 0 then
				headerIcon = button.TagHeaderIcon
				iconSpace = iconWidth + GROUP_HEADER_TEXT_GAP
			end
		end
		local nameWidth = math.min(GetGroupHeaderContentWidth(fs), maxNameWidth - iconSpace)
		local totalWidth = iconSpace + nameWidth + gap + countWidth
		local offset = leftPadding
		if align == "RIGHT" then
			offset = leftPadding + math.max(0, availableWidth - totalWidth)
		elseif align == "CENTER" then
			offset = leftPadding + math.max(0, (availableWidth - totalWidth) / 2)
		end

		if usesIconLayout then
			button._bflTagHeaderWidth = totalWidth
			if not button.HeaderText and not button._bflLegacyHeaderMaxLines then
				button._bflLegacyHeaderMaxLines = fs:GetMaxLines()
				button._bflLegacyHeaderWordWrap = fs:CanWordWrap()
				fs:SetMaxLines(1)
				fs:SetWordWrap(false)
			end
		end
		fs:SetWidth(nameWidth)
		countFs:SetWidth(math.max(1, countWidth))
		if headerIcon then
			headerIcon:ClearAllPoints()
			headerIcon:SetPoint("LEFT", button, "LEFT", offset, 0)
		end
		fs:SetPoint("LEFT", button, "LEFT", offset + iconSpace, 0)
		countFs:SetPoint("LEFT", fs, "RIGHT", gap, 0)
		fs:SetJustifyH("LEFT")
		countFs:SetJustifyH("LEFT")
	elseif align == "RIGHT" then
		countFs:SetPoint("RIGHT", button, "RIGHT", -22, 0)
		fs:SetPoint("RIGHT", countFs, "LEFT", -GROUP_HEADER_TEXT_GAP, 0)
		fs:SetJustifyH("RIGHT")
		countFs:SetJustifyH("RIGHT")
	elseif align == "CENTER" then
		local nameWidth = fs:GetStringWidth() or 0
		local countWidth = countFs:GetStringWidth() or 0
		local totalWidth = nameWidth + GROUP_HEADER_TEXT_GAP + countWidth
		if totalWidth <= 0 then
			fs:SetPoint("LEFT", button, "LEFT", 22, 0)
			countFs:SetPoint("LEFT", fs, "RIGHT", GROUP_HEADER_TEXT_GAP, 0)
		else
			fs:SetPoint("LEFT", button, "CENTER", -totalWidth / 2, 0)
			countFs:SetPoint("LEFT", fs, "RIGHT", GROUP_HEADER_TEXT_GAP, 0)
		end
		fs:SetJustifyH("LEFT")
		countFs:SetJustifyH("LEFT")
	else
		fs:SetPoint("LEFT", button, "LEFT", 22, 0)
		countFs:SetPoint("LEFT", fs, "RIGHT", GROUP_HEADER_TEXT_GAP, 0)
		fs:SetJustifyH("LEFT")
		countFs:SetJustifyH("LEFT")
	end
end

local function ApplyGroupHeaderSingleText(button, text, align, allowDeferred)
	local fs = GetGroupHeaderFontString(button)
	if not fs then
		return
	end

	EnsureHeaderFontFromButton(button, fs)
	if not IsFontReady(fs) then
		if allowDeferred ~= false then
			ScheduleGroupHeaderTextRetry(button, function()
				ApplyGroupHeaderSingleText(button, text, align, false)
			end)
		end
		return
	end

	EnsureGroupHeaderFont(fs)
	fs:Show()
	if not SafeSetText(fs, text or "") then
		if allowDeferred ~= false then
			ScheduleGroupHeaderTextRetry(button, function()
				ApplyGroupHeaderSingleText(button, text, align, false)
			end)
		end
		return
	end
	ClearGroupHeaderTextRetry(button)

	if button.CountText then
		button.CountText:Hide()
	end

	fs:ClearAllPoints()
	if button.HeaderText then
		local collapseShown = button._bflCollapseButtonShown == true
		local collapseAlign = button._bflCollapseButtonAlign
		local leftPadding = collapseShown and collapseAlign == "LEFT" and 32 or 8
		local rightPadding = collapseShown and collapseAlign == "RIGHT" and 32 or 8
		local availableWidth = math.max(1, (button:GetWidth() or 0) - leftPadding - rightPadding)
		fs:SetWidth(availableWidth)
		if align == "CENTER" then
			fs:SetPoint("CENTER", button, "CENTER", (leftPadding - rightPadding) / 2, 0)
			fs:SetJustifyH("CENTER")
		elseif align == "RIGHT" then
			fs:SetPoint("RIGHT", button, "RIGHT", -rightPadding, 0)
			fs:SetJustifyH("RIGHT")
		else
			fs:SetPoint("LEFT", button, "LEFT", leftPadding, 0)
			fs:SetJustifyH("LEFT")
		end
	elseif align == "CENTER" then
		fs:SetPoint("CENTER", button, "CENTER", 0, 0)
		fs:SetJustifyH("CENTER")
	elseif align == "RIGHT" then
		fs:SetPoint("RIGHT", button, "RIGHT", -22, 0)
		fs:SetJustifyH("RIGHT")
	else
		fs:SetPoint("LEFT", button, "LEFT", 22, 0)
		fs:SetJustifyH("LEFT")
	end
end

-- Get height of a display list item based on its type
-- CRITICAL: These heights MUST match XML template heights and ButtonPool SetHeight() calls
-- Otherwise buttons will drift out of position!
local function GetItemHeight(item, isCompactMode, nameSize, infoSize, self, infoDisabled, isModern)
	if not item then
		return 0
	end

	-- Support both .type (Retail) and .buttonType (Classic)
	local itemType = item.type or item.buttonType

	if itemType == BUTTON_TYPE_GROUP_HEADER then
		return 22
	elseif itemType == BUTTON_TYPE_INVITE_HEADER then
		return 22 -- Invite header height (BFL_FriendInviteHeaderTemplate y="22")
	elseif itemType == BUTTON_TYPE_INVITE then
		return 34 -- Invite button height (BFL_FriendInviteButtonTemplate y="34")
	elseif itemType == BUTTON_TYPE_DIVIDER then
		return 8 -- Divider height (BetterFriendsDividerTemplate y="8") - FIXED from 16!
	elseif itemType == BUTTON_TYPE_VIEW_NOTICE then
		return item.height
	elseif itemType == BUTTON_TYPE_SELF then
		local data = self:CreateSelfRowDisplayData()
		return GetItemHeight(data, isCompactMode, nameSize, infoSize, self, infoDisabled, isModern)
	elseif itemType == BUTTON_TYPE_FRIEND then
		local tableView = BFL:GetModule("TableView")
		if tableView and tableView:IsActive() and not item.forceCard and not (self and self.settingsSample) then
			return tableView:EntryHeight("friends", item.friend, item.groupId)
		end
		local fontVersion = self and self.fontCacheVersion or 0
		local friendsVersion = BFL.FriendsListVersion or 0
		local settingsVersion = BFL.SettingsVersion or 0
		local settings = self and self.settingsCache or EMPTY_TABLE
		local friend = item.friend
		local hasMultiAccountRow = self and ShouldShowMultiAccountRow(self, friend) or false
		local buttonWidth = self and self.GetButtonWidth and self:GetButtonWidth() or 0
		local streamerModeActive = (self and self.settingsSampleStreamerMode)
			or (BetterFriendlistDB and BetterFriendlistDB.streamerModeActive == true)
			or false
		local FriendTags = BFL:GetModule("FriendTags")
		local tagSettings = self and self.settingsSampleTagSettings
		local fullWidthTagRows
		if tagSettings then
			fullWidthTagRows = tagSettings.fullWidthTagRows == true
		else
			fullWidthTagRows = FriendTags and FriendTags:GetSetting("fullWidthTagRows", false) == true or false
		end
		local tagsDefinitionVersion = FriendTags and FriendTags.GetDefinitionVersion and FriendTags:GetDefinitionVersion()
			or BFL.FriendTagsVersion
			or 0
		local tagsGlobalAssignmentVersion = FriendTags and FriendTags.GetAssignmentVersion and FriendTags:GetAssignmentVersion()
			or BFL.FriendTagsVersion
			or 0

		-- ScrollBox asks for the same element extent several times during one
		-- layout pass. Check the complete external input signature before asking
		-- TagChips to resolve aliases and row data again. Friend identity and every
		-- visual input remain part of the key, so provider reuse, resizes, privacy
		-- changes, and live tag/theme updates cannot retain a stale row height.
		if
			item._bflCalculatedHeight ~= nil
			and item._bflHeightFriend == friend
			and item._bflHeightGroupId == item.groupId
			and item._bflHeightFriendsVersion == friendsVersion
			and item._bflHeightSettingsVersion == settingsVersion
			and item._bflHeightFontVersion == fontVersion
			and item._bflHeightTagsGlobalDefinitionVersion == tagsDefinitionVersion
			and item._bflHeightTagsGlobalAssignmentVersion == tagsGlobalAssignmentVersion
			and item._bflHeightButtonWidth == buttonWidth
			and item._bflHeightStreamerModeActive == streamerModeActive
			and item._bflHeightCompactMode == isCompactMode
			and item._bflHeightNameSize == nameSize
			and item._bflHeightInfoSize == infoSize
			and item._bflHeightInfoDisabled == infoDisabled
			and item._bflHeightModern == isModern
			and item._bflHeightFavoriteIcon == settings.enableFavoriteIcon
			and item._bflHeightFavoriteIconStyle == settings.favoriteIconStyle
			and item._bflHeightShowGameIcon == settings.showGameIcon
			and item._bflHeightMultiAccountRow == hasMultiAccountRow
			and item._bflHeightFullWidthTagRows == fullWidthTagRows
		then
			return item._bflCalculatedHeight
		end

		local tagExtraHeight = 0
		local TagChips = self and self.tagChips or BFL:GetModule("TagChips")
		local tagChipRowData
		if not (friend and friend.bflSelf) and TagChips and TagChips.GetRowData then
			tagChipRowData = TagChips:GetRowData(item.friend, self, item.groupId)
			item._bflTagChipsRowData = tagChipRowData
			tagExtraHeight = tagChipRowData.height or 0
			fullWidthTagRows = tagChipRowData.fullWidthTagRows == true
		elseif not (friend and friend.bflSelf) and TagChips and TagChips.GetRowExtraHeight then
			tagExtraHeight = TagChips:GetRowExtraHeight(item.friend, self, item.groupId)
		end
		if
			item._bflCalculatedHeight ~= nil
			and item._bflHeightFriend == friend
			and item._bflHeightGroupId == item.groupId
			and item._bflHeightFriendsVersion == friendsVersion
			and item._bflHeightSettingsVersion == settingsVersion
			and item._bflHeightFontVersion == fontVersion
			and item._bflHeightTagsDefinitionVersion == (tagChipRowData and tagChipRowData.cacheTagsDefinitionVersion)
			and item._bflHeightTagsAssignmentVersion == (tagChipRowData and tagChipRowData.cacheTagsAssignmentVersion)
			and item._bflHeightTagsSettingsVersion == (tagChipRowData and tagChipRowData.cacheSettingsVersion)
			and item._bflHeightAvailableWidth == (tagChipRowData and tagChipRowData.availableWidth)
			and item._bflHeightTagGroupId == (tagChipRowData and tagChipRowData.cacheGroupId)
			and item._bflHeightButtonWidth == buttonWidth
			and item._bflHeightStreamerModeActive == streamerModeActive
			and item._bflHeightCompactMode == isCompactMode
			and item._bflHeightNameSize == nameSize
			and item._bflHeightInfoSize == infoSize
			and item._bflHeightInfoDisabled == infoDisabled
			and item._bflHeightModern == isModern
			and item._bflHeightFavoriteIcon == settings.enableFavoriteIcon
			and item._bflHeightFavoriteIconStyle == settings.favoriteIconStyle
			and item._bflHeightShowGameIcon == settings.showGameIcon
			and item._bflHeightMultiAccountRow == hasMultiAccountRow
			and item._bflHeightFullWidthTagRows == fullWidthTagRows
		then
			item._bflHeightTagsGlobalDefinitionVersion = tagsDefinitionVersion
			item._bflHeightTagsGlobalAssignmentVersion = tagsGlobalAssignmentVersion
			return item._bflCalculatedHeight
		end
		local minimumHeight = isCompactMode and COMPACT_ROW_MINIMUM or (isModern and MODERN_ROW_MINIMUM or LEGACY_ROW_MINIMUM)

		if self then
			local formatted = self.formattedButtonText and self.formattedButtonText[friend]
			local line1Text, line1BaseText, line1SuffixText
			if formatted then
				line1Text, line1BaseText, line1SuffixText = formatted.line1, formatted.base, formatted.suffix
			elseif friend and self.GetFormattedButtonText then
				local unneededLine2
				line1Text, unneededLine2, line1BaseText, line1SuffixText = self:GetFormattedButtonText(friend)
			end
			line1BaseText, line1SuffixText = line1BaseText or line1Text or "", line1SuffixText or ""
			local showFavIcon = friend
				and (friend.type == "bnet")
				and friend.isFavorite
				and self.settingsCache
				and self.settingsCache.enableFavoriteIcon

			local displayLine1 = line1Text or ""
			if isCompactMode and line1SuffixText ~= "" and showFavIcon then
				local favoriteLayout = GetFavoriteIconLayout(
					nameSize,
					self.settingsCache and self.settingsCache.favoriteIconStyle
				)
				displayLine1 = line1BaseText .. favoriteLayout.compactSpacer .. line1SuffixText
			end

			local padding = GetFriendTextRightPadding(
				self,
				friend,
				isModern,
				isCompactMode,
				nameSize,
				infoSize,
				showFavIcon
			)
			local leftInset = isModern and 38 or 44
			local nameWidth = buttonWidth - leftInset - padding
			if nameWidth < 10 then
				nameWidth = 10
			end

			local nameContentHeight = MeasureWrappedFriendNameHeight(
				self,
				nameSize,
				displayLine1,
				nameWidth,
				friend
			)
			item._bflNameContentHeight = nameContentHeight
		end

		local nameContentHeight = item._bflNameContentHeight or ((nameSize or BASE_FONT_SIZE) + 2)
		item._bflNameContentHeight = nameContentHeight
		local height = CalculateFriendRowHeight(
			isCompactMode,
			nameSize,
			infoSize,
			infoDisabled,
			hasMultiAccountRow,
			tagExtraHeight,
			minimumHeight,
			nameContentHeight,
			fullWidthTagRows
		)
		item._bflCalculatedHeight = height
		item._bflHeightFriend = friend
		item._bflHeightGroupId = item.groupId
		item._bflHeightFriendsVersion = friendsVersion
		item._bflHeightSettingsVersion = settingsVersion
		item._bflHeightFontVersion = fontVersion
		item._bflHeightTagsGlobalDefinitionVersion = tagsDefinitionVersion
		item._bflHeightTagsGlobalAssignmentVersion = tagsGlobalAssignmentVersion
		item._bflHeightTagsDefinitionVersion = tagChipRowData and tagChipRowData.cacheTagsDefinitionVersion
		item._bflHeightTagsAssignmentVersion = tagChipRowData and tagChipRowData.cacheTagsAssignmentVersion
		item._bflHeightTagsSettingsVersion = tagChipRowData and tagChipRowData.cacheSettingsVersion
		item._bflHeightAvailableWidth = tagChipRowData and tagChipRowData.availableWidth
		item._bflHeightTagGroupId = tagChipRowData and tagChipRowData.cacheGroupId
		item._bflHeightButtonWidth = buttonWidth
		item._bflHeightStreamerModeActive = streamerModeActive
		item._bflHeightCompactMode = isCompactMode
		item._bflHeightNameSize = nameSize
		item._bflHeightInfoSize = infoSize
		item._bflHeightInfoDisabled = infoDisabled
		item._bflHeightModern = isModern
		item._bflHeightFavoriteIcon = settings.enableFavoriteIcon
		item._bflHeightFavoriteIconStyle = settings.favoriteIconStyle
		item._bflHeightShowGameIcon = settings.showGameIcon
		item._bflHeightMultiAccountRow = hasMultiAccountRow
		item._bflHeightFullWidthTagRows = fullWidthTagRows
		return height
	else
		return 34 -- Default fallback
	end
end

-- ========================================
-- ScrollBox/DataProvider Functions (NEW - Phase 1)
-- ========================================

function FriendsList:AppendDynamicTagGroups(tags, virtualTagGroupByTagId, groupedFriends, assignedGroups, friendGroupIds, prioritize, rank)
	local highest
	for _, tag in ipairs(tags) do
		local tagGroupId = virtualTagGroupByTagId[tag.id]
		if tagGroupId and groupedFriends[tagGroupId] and not assignedGroups[tagGroupId] then
			if prioritize and rank then
				if not highest or rank[tagGroupId] < rank[highest] then highest = tagGroupId end
			else
				friendGroupIds[#friendGroupIds + 1] = tagGroupId
				assignedGroups[tagGroupId] = true
				if prioritize then break end
			end
		end
	end
	if highest then friendGroupIds[#friendGroupIds + 1] = highest end
end

function FriendsList:AppendRulesetGroups(friend, groups, ids, assigned)
	if self:GetReadableInviteField(friend, "connected") ~= true then return end
	local Groups = GetGroups()
	local function Add(account, primary)
		if not self:IsReadableInviteRecord(account) then return end
		local online = account.isOnline
		if BFL:IsSecret(online) or (online ~= true and not (primary and online == nil)) then return end
		local _, kind, _, _, _, token = BFL.GetWoWAccountLocation(account)
		local id = kind == "ruleset" and Groups:GetRulesetGroupId(token)
		if id and groups[id] and not assigned[id] then
			ids[#ids + 1] = id
			assigned[id] = true
		end
	end

	if friend.type == "wow" then
		Add(friend, true)
	else
		Add(friend.gameAccountInfo, true)
		if self:IsReadableInviteRecord(friend.gameAccounts) then
			for _, account in ipairs(friend.gameAccounts) do Add(account, false) end
		end
	end
end

function FriendsList:CollectDisplayGroups(friend, context, ids, assigned)
	wipe(ids)
	wipe(assigned)
	local groups = context.groups
	local friendUID
	if context.broker then
		local titleUID = BFL.IsForever and BFL.FriendNotes and BFL.FriendNotes.GetTitleFriendUID(friend.accountInfo)
		friendUID = titleUID or friend.id
	else
		friendUID = friend.uid or self:GetFriendUID(friend)
	end
	if groups.favorites and friend.type == "bnet" and friend.isFavorite then ids[#ids + 1] = "favorites" end
	if groups.ingame and self:IsFriendInGameForGroup(friend, context.inGameMode) then ids[#ids + 1] = "ingame" end
	if groups.recentlyadded and context.recentlyAdded and context.recentlyAdded:IsFriendRecentlyAdded(friendUID) then
		ids[#ids + 1] = "recentlyadded"
	end
	if friendUID then
		for _, id in ipairs(context.db:GetFriendGroups(friendUID)) do
			local group = groups[id]
			if group and not group.builtin and not assigned[id] then
				ids[#ids + 1] = id
				assigned[id] = true
			end
		end
	end
	if context.rulesets then self:AppendRulesetGroups(friend, groups, ids, assigned) end
	if context.tagIds and next(context.tagIds) and self:PassesDynamicTagGroupFilter(friend, context.tagFilter) then
		self:AppendDynamicTagGroups(context.tags:GetTagsForFriend(friend, context.broker and "broker" or "group"),
			context.tagIds, groups, assigned, ids, context.prioritizeTags, context.rank)
	end
	-- Smart Groups participate in the same ranking as manual groups, tags and
	-- rulesets. They never write the membership table read by group predicates.
	if context.smartGroups then
		for _, group in ipairs(context.smartGroups) do
			if context.registry:EvaluateSmartGroup(group.smartPlan, friend) then
				ids[#ids + 1] = group.id
			end
		end
	end
	if context.highestOnly then GetGroups():KeepHighestGroup(ids, context.rank) end
	if #ids == 0 then ids[1] = "nogroup" end
end

function FriendsList:CreateDisplayGroupContext(db, groups, tagIds, rank, broker)
	local tags = BFL:GetModule("FriendTags")
	local highestOnly = rank and db:Get("highestGroupOnly", false)
	local Groups = GetGroups()
	local context = {
		db = db, groups = groups, tagIds = tagIds, tags = tags, broker = broker,
		inGameMode = db:Get("inGameGroupMode", "same_game"),
		recentlyAdded = BFL:GetModule("RecentlyAdded"),
		rulesets = Groups and groups[Groups:GetRulesetGroupId("PVE")] ~= nil,
		rank = rank, highestOnly = highestOnly,
		tagFilter = tags and tags:GetSetting("dynamicTagGroupFilter", "all"),
		prioritizeTags = not highestOnly and tags and tags:GetSetting("prioritizeDynamicTagGroups", false),
	}
	local registry = GetFilterSortRegistry()
	if registry and registry.GetSmartGroupPlans and registry:GetSmartGroupPlans() then
		for _, group in pairs(groups) do
			local plan = group.smartPlan
			if plan and group.virtualSmartGroup then
				context.registry = registry
				context.smartGroups = context.smartGroups or {}
				context.smartGroups[#context.smartGroups + 1] = group
				context.smartUsesTags = context.smartUsesTags or plan.usesTags
				context.smartUsesInviteState = context.smartUsesInviteState or plan.usesInviteState
				context.smartUsesGameAccounts = context.smartUsesGameAccounts or plan.usesGameAccounts
			end
		end
	end
	return context
end

function FriendsList:GetRosterDisplayGroupContext(db)
	local Groups = GetGroups()
	if Groups then
		local groups, tagIds = Groups:GetDisplayGroups()
		local ordered, rank = Groups:GetDisplayOrder(groups)
		return self:CreateDisplayGroupContext(db, groups, tagIds, rank), ordered
	end

	-- Retain the built-in fallback used during initialization without Groups.
	if not friendGroups.nogroup then self:SyncGroups() end
	return self:CreateDisplayGroupContext(db, friendGroups), { friendGroups.favorites, friendGroups.nogroup }
end

-- Responsive ScrollBox Functions (Phase 3)
-- ========================================

-- Update SearchBox visibility and anchors (Phase 22 Fix)

-- Update ScrollBox/ScrollFrame height when frame is resized (called from MainFrameEditMode)

-- Get button width based on current frame size (Phase 3)

-- ========================================
-- ScrollBox Initialization (NEW - Phase 1)
-- ========================================

-- Apply the saved Mainline preference before binding, or immediately after a live settings change.

-- Initialize scroll system (called once in Initialize())
-- Retail: Modern ScrollBox/DataProvider system
-- Classic: FauxScrollFrame with button pool

-- ========================================
-- Classic FauxScrollFrame Implementation
-- ========================================

-- Classic button pool configuration
local CLASSIC_BUTTON_HEIGHT = 34
local CLASSIC_COMPACT_BUTTON_HEIGHT = 24
local CLASSIC_MAX_BUTTONS = 50 -- Max visible buttons (Increased for safety)

-- Initialize Classic FauxScrollFrame with button pool

-- ========================================
-- Legacy Helper Functions
-- ========================================

-- Convert localized class name to English class filename for RAID_CLASS_COLORS
-- This fixes class coloring in non-English clients (deDE, frFR, esES, etc.)
-- CRITICAL: gameAccountInfo.className and friendInfo.className are LOCALIZED
-- German client: "Krieger", French client: "Guerrier", English client: "Warrior"
-- We must convert localized → English classFile (e.g., "Krieger" → "WARRIOR")
--
-- IMPORTANT: German (and other languages) use GENDERED class names:
-- - Masculine: "Krieger", "Dämonenjäger" (from GetClassInfo)
-- - Feminine: "Kriegerin", "Dämonenjägerin" (from gameAccountInfo.className)
-- We need to strip gender suffixes before matching
--
-- ⚠️ DEPRECATED: Logic moved to BFL.ClassUtils
local function GetClassFileFromClassName(className)
	return BFL.ClassUtils:GetClassFileFromClassName(className)
end

-- Get class file for friend (optimized for 11.2.7+)
local function GetClassFileForFriend(friend)
	return BFL.ClassUtils:GetClassFileForFriend(friend)
end

local function GetAccountClassFile(account)
	if not account then
		return nil
	end

	if BFL.ClassUtils and BFL.ClassUtils.GetClassFileForFriend then
		return BFL.ClassUtils:GetClassFileForFriend(account)
	end

	return nil
end

-- Build display data for a single game account (shared by menus/tooltips)
function FriendsList:IsReadableInviteRecord(value)
	if (BFL.IsSecret and BFL:IsSecret(value)) or type(value) ~= "table" then return false end
	if canaccesstable and not canaccesstable(value) then return false end
	if type(issecrettable) == "function" then
		local ok, restricted = pcall(issecrettable, value)
		if not ok or (BFL.IsSecret and BFL:IsSecret(restricted)) or restricted then return false end
	end
	return true
end

function FriendsList:GetReadableInviteField(record, key)
	if not self:IsReadableInviteRecord(record) then return nil end
	local value = record[key]
	if BFL.IsSecret and BFL:IsSecret(value) then return nil end
	return value
end

function FriendsList:GetGameAccountInviteRestriction(gameAccountInfo, playerFactionGroup, playerRealmID)
	if not self:IsReadableInviteRecord(gameAccountInfo) then return INVITE_RESTRICTION_INFO end
	for _, key in ipairs({ "clientProgram", "wowProjectID", "isInCurrentRegion", "factionName", "classID", "isOnline", "gameAccountID", "playerGuid" }) do
		if BFL.IsSecret and BFL:IsSecret(gameAccountInfo[key]) then return INVITE_RESTRICTION_INFO end
	end
	if gameAccountInfo.clientProgram ~= BNET_CLIENT_WOW then return INVITE_RESTRICTION_CLIENT end
	if gameAccountInfo.wowProjectID and WOW_PROJECT_ID and gameAccountInfo.wowProjectID ~= WOW_PROJECT_ID then
		if gameAccountInfo.wowProjectID == WOW_PROJECT_CLASSIC then return INVITE_RESTRICTION_WOW_PROJECT_CLASSIC end
		if gameAccountInfo.wowProjectID == WOW_PROJECT_MAINLINE then return INVITE_RESTRICTION_WOW_PROJECT_MAINLINE end
		return INVITE_RESTRICTION_WOW_PROJECT_ID
	end
	if not BFL.HasBNetInviteRealmInfo(gameAccountInfo)
		or gameAccountInfo.isOnline ~= true
		or type(gameAccountInfo.gameAccountID) ~= "number" or gameAccountInfo.gameAccountID <= 0
		or gameAccountInfo.gameAccountID >= math.huge or gameAccountInfo.gameAccountID % 1 ~= 0
		or (BFL.IsForever and (type(gameAccountInfo.playerGuid) ~= "string" or gameAccountInfo.playerGuid == "")) then
		return INVITE_RESTRICTION_INFO
	end
	if playerRealmID == nil then
		playerRealmID = (GetNativeRealmID and GetNativeRealmID()) or (GetRealmID and GetRealmID())
	end
	if (BFL.IsSecret and BFL:IsSecret(playerRealmID)) then return INVITE_RESTRICTION_INFO end
	if BFL.IsBNetInviteRealmRestricted(gameAccountInfo, playerRealmID) then return INVITE_RESTRICTION_REALM end
	if not gameAccountInfo.isInCurrentRegion then return INVITE_RESTRICTION_REGION end
	if playerFactionGroup == nil and UnitFactionGroup then playerFactionGroup = UnitFactionGroup("player") end
	if BFL.IsSecret and BFL:IsSecret(playerFactionGroup) then return INVITE_RESTRICTION_INFO end
	if (BFL.IsForever or (gameAccountInfo.wowProjectID and WOW_PROJECT_ID))
		and gameAccountInfo.factionName ~= playerFactionGroup then
		if BFL.IsForever and type(gameAccountInfo.factionName) == "string" and gameAccountInfo.factionName ~= ""
			and type(playerFactionGroup) == "string" and playerFactionGroup ~= "" then return INVITE_RESTRICTION_FACTION end
		if self:IsReadableInviteRecord(C_QuestSession) and C_QuestSession.Exists then
			local ok, active = pcall(C_QuestSession.Exists)
			if not ok or (BFL.IsSecret and BFL:IsSecret(active)) then return INVITE_RESTRICTION_INFO end
			if active then return INVITE_RESTRICTION_QUEST_SESSION end
		end
		if self:IsReadableInviteRecord(C_PartyInfo) and C_PartyInfo.CanFormCrossFactionParties then
			local ok, allowed = pcall(C_PartyInfo.CanFormCrossFactionParties)
			if not ok or (BFL.IsSecret and BFL:IsSecret(allowed)) then return INVITE_RESTRICTION_INFO end
			if not allowed then return INVITE_RESTRICTION_FACTION end
		end
	end
	if gameAccountInfo.wowProjectID and WOW_PROJECT_ID then
		local ok, allowed = pcall(CanInviteGameAccountByGameMode, gameAccountInfo)
		if not ok or (BFL.IsSecret and BFL:IsSecret(allowed)) then return INVITE_RESTRICTION_INFO end
		if not allowed then return INVITE_RESTRICTION_GAME_MODE end
	end
	local reason = BFL.GetGameAccountRulesetInviteRestriction(gameAccountInfo)
	if reason then return BFL.INVITE_RESTRICTION_RULESET, reason end
	if WOW_PROJECT_ID and not gameAccountInfo.wowProjectID then return INVITE_RESTRICTION_INFO end
	return INVITE_RESTRICTION_NONE
end

function FriendsList:GetGameAccountDetails(friend, snapshot)
	-- Preview and native records already carry the full data. For roster
	-- projections, resolve the current owner and account only on UI entry.
	if not self:IsReadableInviteRecord(friend) then return snapshot end
	if not (self:IsCompactGameAccount(snapshot) or self:IsCompactGameAccount(friend.gameAccountInfo)) then return snapshot end
	if self:GetReadableInviteField(snapshot, "isOnline") ~= true then return snapshot end
	local actions = BFL.FriendActions
	local identity = actions and actions.ResolveGameAccount and actions.Capture(friend)
	if not identity then return snapshot end
	local id = self:GetReadableInviteField(snapshot, "gameAccountID")
	local guid = self:GetReadableInviteField(snapshot, "playerGuid")
	local live = actions.ResolveGameAccount(identity, id, guid)
	if not self:IsReadableInviteRecord(live) then return snapshot end
	if not guid or guid == "" then
		for _, field in ipairs({ "clientProgram", "wowProjectID", "characterName", "realmName" }) do
			local stored = snapshot[field]
			if BFL:IsSecret(stored) or (stored ~= nil and not AreSafeValuesEqual(stored, live[field])) then return snapshot end
		end
	end
	return live, true
end

function FriendsList:BuildAccountDisplay(gameAccountInfo, friend)
	local live
	if friend then gameAccountInfo, live = self:GetGameAccountDetails(friend, gameAccountInfo) end
	if not self:IsReadableInviteRecord(gameAccountInfo) then
		return {
			text = "Unknown",
			isInvitable = false,
		}
	end

	local charName = BFL.FormatPlayerDisplayName(gameAccountInfo.characterName) or UNKNOWN or "Unknown"
	local locationText, locationKind, _, presenceArea = BFL.GetWoWAccountLocation(gameAccountInfo)

	local classFile = GetAccountClassFile(gameAccountInfo)

	local coloredName = charName
	local classColor = BFL.ClassUtils:GetClassColorByFile(classFile)
	if classColor then
		coloredName = "|c" .. (classColor.colorStr or BFL.ClassUtils:GetClassColorHex(gameAccountInfo)) .. charName .. "|r"
	end

	local activity = BFL.GetTaleboundActivity and BFL.GetTaleboundActivity(gameAccountInfo)
	local text = coloredName
	if activity then text = text .. " - " .. activity
	elseif locationText ~= "" then text = text .. " - " .. locationText end

	local restriction = self:GetReadableInviteField(gameAccountInfo, "bflRestriction")
		or self:GetReadableInviteField(gameAccountInfo, "inviteRestriction")
	local restrictionNone = INVITE_RESTRICTION_NONE
	local isInvitable, restrictionText

	local cachedInvitable = self:GetReadableInviteField(gameAccountInfo, "bflIsInvitable")
	if live or restriction == BFL.INVITE_RESTRICTION_RULESET then
		restriction, restrictionText = self:GetGameAccountInviteRestriction(gameAccountInfo)
		isInvitable = restriction == restrictionNone
	elseif cachedInvitable ~= nil then
		isInvitable = cachedInvitable
	elseif restrictionNone then
		isInvitable = restriction == restrictionNone
	else
		isInvitable = restriction == nil
	end
	for _, key in ipairs({ "bflIsInvitable", "bflRestriction", "inviteRestriction", "gameAccountID", "playerGuid", "wowProjectID", "clientProgram" }) do
		if BFL.IsSecret and BFL:IsSecret(gameAccountInfo[key]) then
			isInvitable = false
			restriction = INVITE_RESTRICTION_INFO
			restrictionText = nil
		end
	end
	if not live and (restriction == nil or restriction == restrictionNone) then
		restrictionText = BFL.GetGameAccountRulesetInviteRestriction(gameAccountInfo)
		if restrictionText then
			restriction = BFL.INVITE_RESTRICTION_RULESET
			isInvitable = false
		end
	end

	return {
		text = text,
		coloredName = coloredName,
		realmName = self:GetReadableInviteField(gameAccountInfo, "realmName"),
		locationText = locationText,
		ruleset = locationKind == "ruleset" and locationText or nil,
		presenceArea = presenceArea,
		classFile = classFile,
		isInvitable = isInvitable and true or false,
		restriction = restriction,
		restrictionText = restrictionText,
		gameAccountID = self:GetReadableInviteField(gameAccountInfo, "gameAccountID"),
		playerGuid = self:GetReadableInviteField(gameAccountInfo, "playerGuid"),
		factionName = self:GetReadableInviteField(gameAccountInfo, "factionName"),
		projectID = self:GetReadableInviteField(gameAccountInfo, "wowProjectID"),
		gameMode = self:GetReadableInviteField(gameAccountInfo, "classID"),
		raw = gameAccountInfo,
	}
end

-- Menu collection is shared by right-click and account-picker callers. Only
-- the new Ruleset restriction adds previously hidden accounts to the menu.
function FriendsList:GetInviteAccountEntries(friend)
	if not self:IsReadableInviteRecord(friend) then return {} end
	local entries, seen = {}, {}
	local function Add(account, rulesetOnly)
		if not self:IsReadableInviteRecord(account) then return end
		local id = account.gameAccountID
		if (BFL.IsSecret and BFL:IsSecret(id)) or type(id) ~= "number" or id <= 0 or id % 1 ~= 0 or seen[id] then return end
		local entry = self:BuildAccountDisplay(account, friend)
		if rulesetOnly and (entry.restriction ~= BFL.INVITE_RESTRICTION_RULESET
			or self:GetGameAccountInviteRestriction(entry.raw) ~= BFL.INVITE_RESTRICTION_RULESET) then return end
		seen[id] = true
		entries[#entries + 1] = entry
	end
	if self:IsReadableInviteRecord(friend.invitableAccounts) then
		for _, account in ipairs(friend.invitableAccounts) do Add(account, false) end
	end
	local restrictionTypes = BattleNetFriendPartyInviteRestrictionType
	if BFL.IsForever or (restrictionTypes and restrictionTypes.IncompatibleRuleSet) then
		if self:IsReadableInviteRecord(friend.gameAccounts) then
			for _, account in ipairs(friend.gameAccounts) do Add(account, true) end
		end
		Add(friend.gameAccountInfo, true)
	end
	return entries
end

function FriendsList:GetLiveMenuInviteAccount(entry)
	local id = entry.gameAccountID
	local getAccount = C_BattleNet and C_BattleNet.GetGameAccountInfoByID
	if not getAccount or BFL:IsSecret(id) or BFL:IsSecret(entry.playerGuid)
		or type(id) ~= "number" or id <= 0 or id % 1 ~= 0
	then
		return nil, ERR_TRAVEL_PASS_NO_INFO
	end

	local ok, account = pcall(getAccount, id)
	if not ok or self:GetReadableInviteField(account, "gameAccountID") ~= id
		or self:GetReadableInviteField(account, "isOnline") ~= true
	then
		return nil, ERR_TRAVEL_PASS_NO_INFO
	end

	local restriction, reason = self:GetGameAccountInviteRestriction(account)
	if restriction ~= INVITE_RESTRICTION_NONE then
		return nil, reason or (BFL.GetInviteRestrictionText and BFL.GetInviteRestrictionText(restriction))
	end
	if self:GetReadableInviteField(account, "playerGuid") ~= entry.playerGuid then
		return nil, ERR_TRAVEL_PASS_NO_INFO
	end
	return account
end

function FriendsList:IsOnlyOnlineMenuInviteAccount(identity, gameAccountID)
	if not (C_BattleNet and C_BattleNet.GetFriendNumGameAccounts and C_BattleNet.GetFriendGameAccountInfo) then
		return false
	end
	-- A valid-looking native index may now belong to a different friend.
	local _, index = BFL.FriendActions.ResolveBNetIndex(identity)
	if not index then return false end
	local count = C_BattleNet.GetFriendNumGameAccounts(index)
	if BFL:IsSecret(count) or count ~= 1 then return false end
	local account = C_BattleNet.GetFriendGameAccountInfo(index, 1)
	if not self:IsReadableInviteRecord(account) then return false end
	local guid = account.playerGuid
	local _, currentIndex = BFL.FriendActions.ResolveBNetIndex(identity)
	return currentIndex == index and self:GetReadableInviteField(account, "gameAccountID") == gameAccountID
		and self:GetReadableInviteField(account, "isOnline") == true
		and self:GetReadableInviteField(account, "wowProjectID") == WOW_PROJECT_ID
		and BFL.HasBNetInviteRealmInfo(account)
		and not BFL.GetGameAccountRulesetInviteRestriction(account)
		and not BFL:IsSecret(guid) and (guid == nil or guid == "")
end

local function GetInviteRestrictionTextSafe(restriction)
	if BFL and BFL.GetInviteRestrictionText then
		return BFL.GetInviteRestrictionText(restriction)
	end
	return nil
end

-- ========================================
-- Module State
-- ========================================
FriendsList.friendsList = {} -- Raw friends data from API
FriendsList.searchText = "" -- Current search filter
FriendsList.filterMode = "all" -- Current filter mode: all, online, offline, wowonline, wow, bnet
FriendsList.sortMode = "status" -- Current sort mode: status, name, level, zone

-- Reference to Groups
-- local friendGroups = {} -- MOVED TO TOP OF FILE

-- ========================================
-- Private Helper Functions
-- ========================================

-- Count table entries (replacement for tsize)
local function CountTableEntries(t)
	local count = 0
	for _ in pairs(t) do
		count = count + 1
	end
	return count
end

-- Get friend unique ID (matching BetterFriendlist.lua format)
local function GetFriendUID(friend)
	if not friend or friend.bflSelf then
		return nil
	end
	if friend.type == "bnet" then
		local titleUID = BFL.IsForever and BFL.FriendNotes and BFL.FriendNotes.GetTitleFriendUID(friend)
		if titleUID then return titleUID end
		-- Use battleTag as persistent identifier (bnetAccountID is temporary per session)
		-- CRITICAL: Check for non-empty string, not just truthy value
		if friend.battleTag and friend.battleTag ~= "" then
			-- Phase 9.7: UID Interning to reduce string garbage
			local tag = friend.battleTag
			local cached = uidCache[tag]
			if not cached then
				cached = "bnet_" .. tag
				uidCache[tag] = cached
			end
			return cached
		else
			-- Title friends have no BattleTag and use their account ID here.
			return "bnet_" .. tostring(friend.bnetAccountID or "unknown")
		end
	else
		-- WoW friends: Always use Name-Realm format for consistency
		local normalizedName = BFL:NormalizeWoWFriendName(friend.name)
		return normalizedName and ("wow_" .. normalizedName) or nil
	end
end

-- Resolve current BNet friend index by stable identifiers (index is not persistent)
function FriendsList:ResolveBNetFriendIndex(bnetAccountID, battleTag)
	if BFL.IsBattleNetFriendsListEnabled and not BFL.IsBattleNetFriendsListEnabled() then
		return nil
	end

	local numBNet = BNGetNumFriends and select(1, BNGetNumFriends()) or 0
	if numBNet == 0 then
		return nil
	end

	local Compat = BFL and BFL.Compat
	local getInfo = Compat and Compat.GetBNetFriendInfo or (C_BattleNet and C_BattleNet.GetFriendAccountInfo)
	if not getInfo then
		return nil
	end

	for i = 1, numBNet do
		local accountInfo = getInfo(i)
		if accountInfo then
			if bnetAccountID and accountInfo.bnetAccountID == bnetAccountID then
				return i
			end
			if (not bnetAccountID) and battleTag and accountInfo.battleTag == battleTag then
				return i
			end
		end
	end

	return nil
end

-- Resolve the current index and API name from a stable WoW friend identity.
function FriendsList:ResolveWoWFriendIndex(name)
	if not name then
		return nil
	end

	local numFriends = BFL.GetNumWoWFriends and BFL.GetNumWoWFriends() or 0
	if numFriends == 0 then
		return nil
	end

	local targetName = BFL:NormalizeWoWFriendName(name)
	if not targetName then
		return nil
	end

	for i = 1, numFriends do
		local info = BFL.GetWoWFriendInfoByIndex(i)
		local friendListName = self:GetReadableInviteField(info, "name")
		if friendListName and BFL:NormalizeWoWFriendName(friendListName) == targetName then
			return i, friendListName
		end
	end

	return nil
end

-- Resolve current friend data by stable UID
function FriendsList:ResolveFriendByUID(uid)
	if not uid then
		return nil
	end

	for _, friend in ipairs(self:GetFriendsForBackground()) do
		local friendUID = friend.uid or GetFriendUID(friend)
		if friendUID == uid then
			return friend
		end
	end

	return nil
end

-- Resolve the currently selected friend from UID (safe across list refreshes)
function FriendsList:ResolveSelectedFriend()
	local friend = self:ResolveFriendByUID(self.selectedFriendUID)
	if self.selectedFriendAction ~= nil and not BFL.FriendActions.Same(
		self.selectedFriendAction, BFL.FriendActions.Capture(friend)) then
		return nil
	end
	return friend
end

function FriendsList:GetClickWhisperMode()
	local DB = self.settingsSampleDB or GetDB()
	if not DB or not DB:Get("friendListClickWhisperEnabled", false) then
		return nil
	end
	return DB:Get("friendListClickWhisperMode", "double") == "single" and "single" or "double"
end

function FriendsList:HandleFriendWhisperClick(friend, clickMode)
	if InCombatLockdown() or self:GetClickWhisperMode() ~= clickMode or (IsModifiedClick and IsModifiedClick("CHATLINK")) then
		return false
	end

	local friendMenu = BFL:GetModule("NativeFriendMenu")
	if friendMenu and friend then friendMenu:ShowWhisperUnavailable() end
	return false
end

-- Replace token case-insensitively in format string
function FriendsList:ColorFormatField(colors, token, value)
	local color = colors and colors[token]
	if not color or value == "" then return value end
	local plainValue = value:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	return FormatColorCode(color.r, color.g, color.b) .. plainValue .. "|r"
end

local function ReplaceTokenCaseInsensitive(str, token, value, colors)
	-- Create pattern that matches token case-insensitively
	local pattern = "%%"
	for i = 1, #token do
		local c = token:sub(i, i)
		if c:match("%a") then
			pattern = pattern .. "[" .. c:upper() .. c:lower() .. "]"
		else
			pattern = pattern .. c
		end
	end
	pattern = pattern .. "%%"

	if colors and colors[token] and value ~= "" then
		-- Paired punctuation belongs to the field when nothing else is inside it.
		str = str:gsub("%((%s*)" .. pattern .. "(%s*)%)", function(before, after)
			return FriendsList:ColorFormatField(colors, token, "(" .. before .. value .. after .. ")")
		end)
		str = str:gsub("%[(%s*)" .. pattern .. "(%s*)%]", function(before, after)
			return FriendsList:ColorFormatField(colors, token, "[" .. before .. value .. after .. "]")
		end)
	end

	-- Escape value for replacement
	local safeValue = FriendsList:ColorFormatField(colors, token, value):gsub("%%", "%%%%")
	return str:gsub(pattern, safeValue)
end

-- Check if token exists case-insensitively
local function HasTokenCaseInsensitive(str, token)
	local pattern = "%%"
	for i = 1, #token do
		local c = token:sub(i, i)
		if c:match("%a") then
			pattern = pattern .. "[" .. c:upper() .. c:lower() .. "]"
		else
			pattern = pattern .. c
		end
	end
	pattern = pattern .. "%%"
	return str:find(pattern) ~= nil
end

-- ========================================
-- Info Line Formatting (Phase 22)
-- ========================================
local function CollectAdditionalGameAccounts(friend)
	if not friend then
		return nil
	end

	local accounts = friend.gameAccounts
	if not accounts or #accounts == 0 then
		return nil
	end

	local primaryGameAccountID = friend.gameAccountInfo and friend.gameAccountInfo.gameAccountID
	local primaryPlayerGuid = friend.gameAccountInfo and friend.gameAccountInfo.playerGuid

	local additional = {}
	for _, ga in ipairs(accounts) do
		local gaId = ga.gameAccountID
		local gaGuid = ga.playerGuid
		local isPrimary = (gaId and primaryGameAccountID and gaId == primaryGameAccountID)
			or (gaGuid and primaryPlayerGuid and gaGuid == primaryPlayerGuid)
			or ga == friend.gameAccountInfo

		if not isPrimary then
			additional[#additional + 1] = ga
		end
	end

	return additional
end

function ShouldShowMultiAccountRow(self, friend)
	if not self or not self.settingsCache then
		return false
	end

	if self.settingsCache.compactMode or self.settingsCache.infoDisabled then
		return false
	end

	if not self.settingsCache.showMultiAccountInfo then
		return false
	end

	if not friend or friend.type ~= "bnet" or not friend.connected then
		return false
	end

	local accounts = friend.gameAccounts
	local totalAccounts = friend.numGameAccounts or (accounts and #accounts) or 0
	if not accounts or #accounts == 0 then
		return false
	end

	return totalAccounts > 1
end

-- Helper: Get colored level text (used by info format system)
local function GetColoredLevelText(level)
	if not level or level == 0 then
		return ""
	end

	local color = GetQuestDifficultyColor and GetQuestDifficultyColor(level)
	if color then
		return string.format(
			"|cff%02x%02x%02x%d|r",
			math.floor(((color.r or 1) * 255) + 0.5),
			math.floor(((color.g or 1) * 255) + 0.5),
			math.floor(((color.b or 1) * 255) + 0.5),
			level
		)
	end
	return tostring(level)
end

local function BuildMultiAccountRowData(self, friend)
	if not ShouldShowMultiAccountRow(self, friend) then
		return nil
	end

	local accounts = CollectAdditionalGameAccounts(friend)
	local totalAccounts = friend.numGameAccounts or (friend.gameAccounts and #friend.gameAccounts) or 0
	local additionalCount = totalAccounts - 1
	if not accounts or #accounts == 0 or additionalCount <= 0 then
		return nil
	end

	local entries = {}
	for _, ga in ipairs(accounts) do
		local isWoW = ga.clientProgram == (BNET_CLIENT_WOW or "WoW")
		local nameText
		local display
		if isWoW then
			display = self.BuildAccountDisplay and self:BuildAccountDisplay(ga)
			nameText = display and (display.coloredName or display.text)
			if not nameText or nameText == "" then
				nameText = ga.characterName or "Unknown"
			end
		else
			-- Non-WoW: no character name, just richPresence
			nameText = ga.richPresence or ""
		end
		if nameText and nameText ~= "" then
			local zone = ga.areaName
			if BFL:IsSecret(zone) or zone == nil or zone == "" then zone = display and display.presenceArea or "" end
			entries[#entries + 1] = {
				name = nameText,
				clientProgram = ga.clientProgram,
				subIcon = BFL.Compat.GetClientSubIcon(ga.subIcon),
				taleboundIcon = BFL.Compat.GetTaleboundGameIcon(ga),
				previewTitleIcon = ga._previewTitleIcon,
				classFile = display and display.classFile,
				level = ga.characterLevel,
				zone = zone,
				ruleset = display and display.ruleset,
				className = ga.className or "",
				raceName = ga.raceName or "",
				richPresence = ga.richPresence or "",
				wowProjectID = ga.wowProjectID,
				realmName = ga.realmName or "",
				gameAccountID = ga.gameAccountID,
				restrictionText = display and display.restrictionText,
			}
		end
		if #entries >= MAX_MULTI_ACCOUNT_ROW_ENTRIES then
			break
		end
	end

	local remainder = additionalCount - #entries
	if remainder < 0 then
		remainder = 0
	end

	return {
		entries = entries,
		remainder = remainder,
	}
end

-- Format the info line (line 2) using the info format system
-- Returns formatted string, or nil if info is disabled
function FriendsList:GetFormatGameName(friend)
	if self:GetReadableInviteField(friend, "connected") ~= true then return "" end
	if self:GetReadableInviteField(friend, "type") == "wow" then return WORLD_OF_WARCRAFT or "World of Warcraft" end

	local account = friend.gameAccountInfo
	local activity = BFL.GetTaleboundActivity and BFL.GetTaleboundActivity(account)
	if activity then return activity end
	local client = self:GetReadableInviteField(account, "clientProgram")
		or self:GetReadableInviteField(friend, "clientProgram")
	if client == (BNET_CLIENT_WOW or "WoW") then return WORLD_OF_WARCRAFT or "World of Warcraft" end
	if client == "BSAp" then return L.STATUS_MOBILE end
	if client == "App" or client == "CLNT" then return L.STATUS_IN_APP end
	local presence = self:GetReadableInviteField(friend, "gameName")
	if type(presence) == "string" and presence ~= "" then return presence end
	presence = self:GetReadableInviteField(account, "richPresence")
	if type(presence) == "string" and presence ~= "" then return presence end
	return type(client) == "string" and client or ""
end

-- Get display name based on format setting
-- @param forSorting (boolean) If true, use BattleTag instead of AccountName for BNet friends (prevents sorting issues with protected strings)
function FriendsList:ResolveStreamerAccountName(mode, battleTag, nickname, note, characterName, friend)
	-- Force BattleTag uses the original Title Friend name, including offline.
	-- Never infer a Title Friend from a missing tag alone.
	if mode == "battletag" and friend and BFL.GetTitleFriendAccountName then
		local titleName = BFL.GetTitleFriendAccountName(friend)
		if titleName then return titleName, "titleAccount" end
	end
	local function Label(text)
		return not BFL:IsSecret(text) and type(text) == "string" and text:find("%S") and text or nil
	end
	local alias = (mode == "nickname" and Label(nickname)) or (mode == "note" and Label(note))
	if alias then return alias end
	local tag = Label(battleTag)
	tag = tag and Label(tag:match("^[^#]+"))
	if tag then return tag end
	local character = Label(characterName)
	if character then return character, "character" end
	return L.UNKNOWN or UNKNOWN or "Unknown"
end

function FriendsList:IsStreamerModeActive()
	if self.settingsSampleStreamerMode ~= nil then return self.settingsSampleStreamerMode end
	return BFL.StreamerMode and BFL.StreamerMode:IsActive()
end

-- A formatted sort key keeps the selected name format and never enters the
-- visible-name cache. Native numeric masks must not change row ordering.
function FriendsList:GetDisplayName(friend, forSorting, formatOverride, formattedSortKey)
	local isSelf = friend.bflSelf == true
	-- PERFY OPTIMIZATION: Direct cache access
	-- [STREAMER MODE] Determine if active (used below to override %name%)
	local isStreamerMode = self:IsStreamerModeActive()
	local streamerNameFormat = isStreamerMode and (self.settingsCache.streamerModeNameFormat or "battletag") or nil

	-- Native menus can request a formatted name while the window is closed.
	-- Keep those lookups off the per-window cache.
	local cacheByUID
	if not isSelf and not self.backgroundRoster and not formattedSortKey then
		self.displayNameCache = self.displayNameCache or {}
		cacheByUID = self.displayNameCache
	end

	-- PERFY OPTIMIZATION: Direct cache access (Phase 22: Use preset system)
	local format = formatOverride or self.settingsCache.nameFormatString or "%name%"
	local formatGameName = not forSorting and HasTokenCaseInsensitive(format, "game")
		and self:GetFormatGameName(friend) or ""
	local colors = not forSorting and not formatOverride and not isStreamerMode
		and self.settingsCache.nameFormatPreset == "custom" and self.settingsCache.friendFormatColors
	local uid = friend.uid or GetFriendUID(friend)
	local note = (friend.note or friend.notes or "")
	if BFL:IsSecret(note) then note = "" end
	local showRealmName = self.settingsCache.showRealmName or false
	local colorClassNames = self.settingsCache.colorClassNames
	if colorClassNames == nil then
		colorClassNames = true
	end
	local showFactionIcons = self.settingsCache.showFactionIcons or false
	local factionIcon = showFactionIcons and self:GetFriendFactionIcon(friend) or ""
	local locationText, locationKind = self:GetDisplayLocation(friend)
	local nicknameVersion = BFL.NicknameCacheVersion or 0 -- Phase 6: Version Check

	-- Inputs for validation
	local rawName = friend.name
	local rawBattleTag = friend.battleTag
	if BFL:IsSecret(rawBattleTag) then
		rawBattleTag = nil
	end
	local characterName = friend.characterName
	if BFL:IsSecret(characterName) or type(characterName) ~= "string" then
		characterName = ""
	end
	local level = not BFL:IsSecret(friend.level) and tonumber(friend.level) or 0
	local zone = friend.areaName
	if BFL:IsSecret(zone) or not zone then zone = friend.area end
	if BFL:IsSecret(zone) or type(zone) ~= "string" then zone = "" end
	local rawAccountName = friend.accountName
	local titleAccountName = not isStreamerMode and not forSorting
		and not isSelf and self.settingsCache.showTitleFriendAccountName == true and BFL.GetTitleFriendAccountName(friend)
	local rawTitleCustomName = friend.titleCustomName
	local friendLevel = friend.friendLevel
	if BFL:IsSecret(friendLevel) then friendLevel = nil end
	local timerunningSeasonID = friend.timerunningSeasonID
	if BFL:IsSecret(timerunningSeasonID) then timerunningSeasonID = nil end
	local hasPublicClassData = not BFL:IsSecret(friend.className)
		and not BFL:IsSecret(friend.classID) and not BFL:IsSecret(friend.classFile)
		and not BFL:IsSecret(friend.classFileName) and not BFL:IsSecret(friend.classFilename)

	-- CACHE CHECK (Persistent with Validation)
	local friendCache, modeKey
	if cacheByUID then
		friendCache = cacheByUID[uid]
		if not friendCache then
			friendCache = {}
			cacheByUID[uid] = friendCache
		end
		modeKey = formatOverride and ("format:" .. formatOverride) or (forSorting and 2 or 1)
	end
	local cacheEntry = friendCache and friendCache[modeKey]

	-- Check if cache is valid (inputs haven't changed)
	if
		cacheEntry
		and not BFL:IsSecret(rawAccountName)
		and not BFL:IsSecret(rawTitleCustomName)
		and hasPublicClassData
		and cacheEntry.format == format
		and cacheEntry.formatGameName == formatGameName
		and cacheEntry.formatColors == colors
		and cacheEntry.showRealmName == showRealmName
		and cacheEntry.colorClassNames == colorClassNames
		and cacheEntry.showFactionIcons == showFactionIcons
		and cacheEntry.factionIcon == factionIcon
		and cacheEntry.locationText == locationText
		and cacheEntry.locationKind == locationKind
		and cacheEntry.isStreamerMode == isStreamerMode
		and cacheEntry.streamerNameFormat == streamerNameFormat
		and cacheEntry.note == note
		and cacheEntry.rawName == rawName
		and cacheEntry.rawAccountName == rawAccountName
		and cacheEntry.titleAccountName == titleAccountName
		and cacheEntry.rawBattleTag == rawBattleTag
		and cacheEntry.rawTitleCustomName == rawTitleCustomName
		and cacheEntry.friendLevel == friendLevel
		and cacheEntry.timerunningSeasonID == timerunningSeasonID
		and cacheEntry.connected == friend.connected
		and cacheEntry.className == friend.className
		and cacheEntry.classID == friend.classID
		and cacheEntry.classFile == friend.classFile
		and cacheEntry.classFileName == friend.classFileName
		and cacheEntry.classFilename == friend.classFilename
		and cacheEntry.nicknameVersion == nicknameVersion
		and cacheEntry.characterName == characterName
		and cacheEntry.level == level
		and cacheEntry.hideMaxLevel == self.settingsCache.hideMaxLevel
		and cacheEntry.zone == zone
		and cacheEntry.colorLevelByDifficulty == self.settingsCache.colorLevelByDifficulty
	then -- Phase 6: Check version instead of value
		return cacheEntry.result
	end

	-- 1. Prepare Data (Only on Cache Miss)
	-- Fetch nickname now if we haven't already (lazy load)
	local DB = GetDB()
	local nickname = not isSelf and ((self.settingsSample and friend.sampleNickname)
		or (not self.settingsSample and DB and DB:GetNickname(uid))) or ""
	local titleCustomName = not BFL:IsSecret(rawTitleCustomName)
		and type(rawTitleCustomName) == "string" and rawTitleCustomName ~= "" and rawTitleCustomName or nil
	local titleCharacterName
	if not isSelf and not titleAccountName and not forSorting and friend.type == "bnet" and characterName ~= ""
		and BFL.IsTitleFriend and BFL.IsTitleFriend(friend)
	then
		titleCharacterName = characterName
	end

	local streamerSource
	local name = "Unknown"
	local battletag = rawBattleTag or ""
	local privacy = not forSorting and not formattedSortKey and friend.type == "bnet" and BFL.StreamerMode
	if privacy and privacy.IsBattleTagMasked and privacy:IsBattleTagMasked() then
		battletag = privacy:MaskAccountName(battletag)
	end

	-- Process battletag to be short version (before #)
	if battletag ~= "" then
		local hashIndex = string.find(battletag, "#")
		if hashIndex then
			battletag = string.sub(battletag, 1, hashIndex - 1)
		end
	end

	if friend.type == "bnet" then
		if isSelf then
			name = L.FRIENDS_SELF_LABEL
		elseif isStreamerMode then
			name, streamerSource = self:ResolveStreamerAccountName(
				streamerNameFormat, battletag, nickname, note, characterName, not forSorting and not formattedSortKey and friend)
			if streamerSource == "titleAccount" then nickname, battletag = "", "" end
		elseif forSorting then
			-- SORTING MODE: Use BattleTag (Short) first
			if rawBattleTag and rawBattleTag ~= "" then
				local hashIndex = string.find(rawBattleTag, "#")
				if hashIndex then
					name = string.sub(rawBattleTag, 1, hashIndex - 1)
				else
					name = rawBattleTag
				end
			else
				name = BFL:GetSafeAccountName(rawAccountName, rawBattleTag)
			end
		else
			-- DISPLAY MODE: Follow Blizzard's BNet_GetBNetAccountName pattern
			-- accountName is a kString. If nil/empty, fall back to short BattleTag.
			if titleAccountName then
				name = titleAccountName
			elseif titleCustomName then
				name = titleCustomName
			elseif titleCharacterName then
				-- Title identity is the character, not the potentially encoded account label.
				name = titleCharacterName
			elseif not BFL:IsSecret(rawAccountName) and rawAccountName and rawAccountName ~= "" then
				name = privacy and privacy.MaskAccountName and privacy:MaskAccountName(rawAccountName, friend.friendLevel) or rawAccountName
			else
				name = battletag ~= "" and battletag or "Unknown"
			end
		end
	else
		-- WoW: Name is Character Name
		local fullName = rawName or "Unknown"

		if BFL.AreRegionalUniqueNamesEnabled() then
			name = fullName
		elseif showRealmName then
			name = fullName
		else
			local n, r = strsplit("-", fullName)
			local playerRealm = GetNormalizedRealmName()

			if r and r ~= playerRealm then
				name = n .. "*" -- Indicate cross-realm
			else
				name = n
			end
		end
	end

	-- 2. Replace Tokens (case-insensitive)
	local result = format
	-- Collapse the standard Title name/character pair by friend type. Raw account
	-- labels can render identically without being equal; only explicit aliases matter.
	if titleCharacterName and (not isStreamerMode or streamerSource) then
		local alias = streamerSource == "titleAccount" and name or (not isStreamerMode and titleCustomName or nil)
		result = BFL.GetTitleFriendNameFormat(format, titleCharacterName, alias, nickname, battletag)
	end

	-- Smart Fallback Logic:
	local usesNameFallback = false
	if
		nickname == ""
		and HasTokenCaseInsensitive(result, "nickname")
		and not HasTokenCaseInsensitive(result, "name")
	then
		nickname = name
		usesNameFallback = true
	end
	if
		battletag == ""
		and HasTokenCaseInsensitive(result, "battletag")
		and not HasTokenCaseInsensitive(result, "name")
	then
		battletag = name
		usesNameFallback = true
	end

	-- A name-only Title layout still represents the character. Color just its
	-- label, without adding the realm/icons of %character% or coloring offline names.
	if titleCharacterName and (not isStreamerMode or streamerSource == "character")
		and friend.connected and colorClassNames and hasPublicClassData
		and result:match("^%s*%%[Nn][Aa][Mm][Ee]%%%s*$")
	then
		local classFile = GetClassFileForFriend(friend)
		local classColor = BFL.ClassUtils:GetClassColorByFile(classFile)
		if classColor then
			name = "|c" .. (classColor.colorStr or BFL.ClassUtils:GetClassColorHex(friend)) .. name .. "|r"
		end
	end

	-- Replace tokens case-insensitively
	result = ReplaceTokenCaseInsensitive(result, "name", name, colors)
	result = ReplaceTokenCaseInsensitive(result, "note", isStreamerMode and "" or note, colors)
	result = ReplaceTokenCaseInsensitive(result, "nickname", nickname, colors)
	result = ReplaceTokenCaseInsensitive(result, "battletag", battletag, colors)

	-- Phase 22b: Unified token system - all tokens available in name format
	local character = characterName
	if friend.type == "wow" and character == "" and not usesNameFallback and not HasTokenCaseInsensitive(format, "name")
		and not BFL:IsSecret(rawName) and type(rawName) == "string" then
		character = (not showRealmName and not HasTokenCaseInsensitive(format, "realm")) and name
			or (BFL.AreRegionalUniqueNamesEnabled() and rawName or strsplit("-", rawName))
	end
	local realm = locationText
	-- For rulesets, %realm% is a legacy alias. An explicit field wins over
	-- the automatic suffix, and %ruleset% wins when both fields are present.
	local explicitRuleset = locationKind == "ruleset" and HasTokenCaseInsensitive(format, "ruleset")

	-- Apply class coloring, faction icon, timerunning, and realm to %character% token
	if character ~= "" and HasTokenCaseInsensitive(result, "character") and not forSorting then
		local decoratedChar = character

		-- Timerunning icon
		if timerunningSeasonID and TimerunningUtil and TimerunningUtil.AddSmallIcon then
			decoratedChar = TimerunningUtil.AddSmallIcon(decoratedChar)
		end

		-- Faction icon
		decoratedChar = factionIcon .. decoratedChar

		-- Realm name
		if showRealmName and realm ~= "" and not explicitRuleset
			and not HasTokenCaseInsensitive(format, "realm") then
			local playerRealm = GetRealmName()
			if realm ~= playerRealm then
				decoratedChar = decoratedChar .. " - " .. realm
			end
		end

		-- Class coloring
		local useClassColor = self.settingsCache.colorClassNames
		if useClassColor == nil then
			useClassColor = true
		end
		local colorStr = nil
		if useClassColor and hasPublicClassData then
			local classFile = GetClassFileForFriend(friend)
			local classColor = BFL.ClassUtils:GetClassColorByFile(classFile)
			if classColor then
				colorStr = classColor.colorStr or BFL.ClassUtils:GetClassColorHex(friend)
			end
		end

		-- Check if %character% is wrapped in parentheses: (%character%) → include parens in class coloring
		local wrappedPattern = "%(%%[Cc][Hh][Aa][Rr][Aa][Cc][Tt][Ee][Rr]%%%)"
		local wrapStart, wrapEnd
		if not (colors and colors.character) then
			wrapStart, wrapEnd = result:find(wrappedPattern)
		end
		if wrapStart then
			-- Replace (%character%) with class-colored (CharName) - parens inside color
			local wrappedReplacement
			if colors and colors.character then
				wrappedReplacement = self:ColorFormatField(colors, "character", "(" .. decoratedChar .. ")")
			elseif colorStr then
				wrappedReplacement = "|c" .. colorStr .. "(" .. decoratedChar .. ")|r"
			else
				wrappedReplacement = "(" .. decoratedChar .. ")"
			end
			-- Use find+sub instead of gsub to avoid replacement string interpretation issues
			result = result:sub(1, wrapStart - 1) .. wrappedReplacement .. result:sub(wrapEnd + 1)
			-- Also replace any remaining standalone %character% tokens (unlikely but safe)
			if HasTokenCaseInsensitive(result, "character") then
				local standaloneReplacement = colorStr and ("|c" .. colorStr .. decoratedChar .. "|r") or decoratedChar
				result = ReplaceTokenCaseInsensitive(result, "character", standaloneReplacement, colors)
			end
		else
			-- Standard replacement: class color without parens
			local replacement = colorStr and ("|c" .. colorStr .. decoratedChar .. "|r") or decoratedChar
			result = ReplaceTokenCaseInsensitive(result, "character", replacement, colors)
		end
	else
		-- Empty character or forSorting: remove wrapping parens for empty character, then replace
		if character == "" then
			local wrappedPattern = "%(%%[Cc][Hh][Aa][Rr][Aa][Cc][Tt][Ee][Rr]%%%)"
			result = result:gsub(wrappedPattern, "")
		end
		result = ReplaceTokenCaseInsensitive(result, "character", character, colors)
	end
	result = ReplaceTokenCaseInsensitive(result, "realm", explicitRuleset and "" or realm, colors)
	result = ReplaceTokenCaseInsensitive(result, "ruleset", locationKind == "ruleset" and realm or "", colors)

	-- Info tokens available in name format (Phase 22b: Unified tokens)
	if not forSorting then
		local levelText = ""
		if level > 0 and HasTokenCaseInsensitive(format, "level")
			and not (self.settingsCache.hideMaxLevel and level == BFL.GetMaxLevel()) then
			local colorLevelByDifficulty = self.settingsCache.colorLevelByDifficulty
			if colorLevelByDifficulty == nil then
				colorLevelByDifficulty = true
			end
			if colorLevelByDifficulty then
				levelText = GetColoredLevelText(level)
			else
				levelText = tostring(level)
			end
		end
		local className = friend.className or ""
		result = ReplaceTokenCaseInsensitive(result, "level", levelText, colors)
		result = ReplaceTokenCaseInsensitive(result, "zone", zone, colors)
		result = ReplaceTokenCaseInsensitive(result, "class", className, colors)
		result = ReplaceTokenCaseInsensitive(result, "game", formatGameName, colors)
		result = ReplaceTokenCaseInsensitive(result, "status", "")
		result = ReplaceTokenCaseInsensitive(result, "lastonline", "")
	else
		result = ReplaceTokenCaseInsensitive(result, "level", "")
		result = ReplaceTokenCaseInsensitive(result, "zone", "")
		result = ReplaceTokenCaseInsensitive(result, "class", "")
		result = ReplaceTokenCaseInsensitive(result, "game", "")
		result = ReplaceTokenCaseInsensitive(result, "status", "")
		result = ReplaceTokenCaseInsensitive(result, "lastonline", "")
	end

	-- 3. Cleanup
	result = result:gsub("%(%)", "")
	result = result:gsub("%[%]", "")
	result = result:gsub(",%s*,", ",")
	result = result:gsub("^%s*,%s*", "")
	result = result:gsub("%s*,%s*$", "")
	result = result:match("^%s*(.-)%s*$")

	-- 4. Fallback
	if result == "" then
		result = name
	end

	if friendCache then
		-- Update Cache
		friendCache[modeKey] = {
			result = result,
			format = format,
			formatGameName = formatGameName,
			formatColors = colors,
			showRealmName = showRealmName,
			colorClassNames = colorClassNames,
			showFactionIcons = showFactionIcons,
			factionIcon = factionIcon,
			locationText = locationText,
			locationKind = locationKind,
			isStreamerMode = isStreamerMode,
			streamerNameFormat = streamerNameFormat,
			note = note,
			nicknameVersion = nicknameVersion,
			level = level,
			hideMaxLevel = self.settingsCache.hideMaxLevel,
			zone = zone,
			colorLevelByDifficulty = self.settingsCache.colorLevelByDifficulty,
			rawName = rawName,
			rawBattleTag = rawBattleTag,
			rawAccountName = rawAccountName,
			titleAccountName = titleAccountName,
			rawTitleCustomName = rawTitleCustomName,
			friendLevel = friendLevel,
			timerunningSeasonID = timerunningSeasonID,
			connected = friend.connected,
			className = friend.className,
			classID = friend.classID,
			classFile = friend.classFile,
			classFileName = friend.classFileName,
			classFilename = friend.classFilename,
			characterName = characterName, -- Phase 22b: Cache invalidation for character changes
		}
	end

	return result
end

-- Public display metadata only. In particular, a character-only WoW friend
-- has no faction field in FriendInfo; never infer it from the player's faction.
function FriendsList:GetFriendFactionIcon(friend)
	if BFL:IsSecret(friend.connected) or friend.connected ~= true then return "" end
	local faction = friend.factionName
	if BFL:IsSecret(faction) then return "" end
	if faction == nil or faction == "" then
		local gameAccount = friend.gameAccountInfo
		if BFL:IsSecret(gameAccount) or type(gameAccount) ~= "table" then return "" end
		faction = gameAccount.factionName
		if BFL:IsSecret(faction) then return "" end
	end
	if faction == "Horde" then
		return "|TInterface\\FriendsFrame\\PlusManz-Horde:12:12:0:0|t", faction
	elseif faction == "Alliance" then
		return "|TInterface\\FriendsFrame\\PlusManz-Alliance:12:12:0:0|t", faction
	end
	return ""
end

-- Update "Send Message" button state based on selection
function FriendsList:UpdateSendMessageButton()
	local frame = BetterFriendsFrame
	if not frame or not frame.SendMessageButton then
		return
	end

	local button = frame.SendMessageButton
	local friend = self:ResolveSelectedFriend()
	local friendMenu = BFL:GetModule("NativeFriendMenu")
	local linkReady = friendMenu and friendMenu:UpdateSendMessage(self, button, friend)

	if linkReady ~= false and friend and (friend.type == "bnet" or (friend.type == "wow"
		and not BFL:IsSecret(friend.connected) and friend.connected == true))
	then
		button:Enable()
	else
		button:Disable()
	end
end

-- ========================================
-- Public API
-- ========================================

-- Initialize the module
function FriendsList:Initialize() -- Initialize sort modes and filter from database
	-- Guard against double initialization (Core.lua and BetterFriendlist.lua both call Initialize)
	-- Double init in Classic creates orphaned button frames that cause duplicate rendering
	if self.initialized then
		return
	end
	self.initialized = true

	local DB = BFL:GetModule("DB")
	local db = DB and DB:Get() or {}
	local Registry = GetFilterSortRegistry()
	if Registry and Registry.NormalizeCurrentSelections then
		Registry:NormalizeCurrentSelections()
	end
	self.sortMode = Registry and Registry.NormalizePrimarySorterId and Registry:NormalizePrimarySorterId(db.primarySort)
		or (db.primarySort or "status")
	self.secondarySort = Registry and Registry.NormalizeSecondarySorterId and Registry:NormalizeSecondarySorterId(db.secondarySort, self.sortMode)
		or (db.secondarySort or "name")

	-- Compatibility: Prevent invalid state where Primary == Secondary
	if self.sortMode == self.secondarySort then
		self.secondarySort = "none"
		if DB then
			DB:Set("secondarySort", "none")
		end
		if BFL.FrameInitializer and BFL.FrameInitializer.SetSecondarySortMode_UI then
			BFL.FrameInitializer:SetSecondarySortMode_UI("none") -- Update UI if needed, though this runs early
		end
	end

	-- CRITICAL: Load filterMode from DB to ensure consistency
	self.filterMode = Registry and Registry.NormalizeQuickFilterId and Registry:NormalizeQuickFilterId(db.quickFilter)
		or (db.quickFilter or "all")

	-- Initialize settings cache
	self:UpdateSettingsCache()

	function FriendsList:ApplyMobileFriendState(friend, focusedGameAccount)
	if self.settingsCache.treatMobileAsOffline
		and self:IsFocusedAccountMobileOnly(focusedGameAccount, friend.gameAccounts)
	then
		friend.connected = false
		friend.isMobileButTreatedOffline = true
	end
end

-- Sync groups from Groups module
	self:SyncGroups()

	-- PERFY OPTIMIZATION (Phase 2A): Use pre-defined named event callbacks
	-- Register event callbacks for friend list updates
	BFL:RegisterEventCallback("FRIENDLIST_UPDATE", EventCallback_FriendListUpdate, 10)
	BFL:RegisterEventCallback("BN_FRIEND_LIST_SIZE_CHANGED", EventCallback_BNetFriendListSizeChanged, 10)
	BFL:RegisterEventCallback("BN_FRIEND_ACCOUNT_ONLINE", EventCallback_BNetAccountOnline, 10)
	BFL:RegisterEventCallback("BN_FRIEND_ACCOUNT_OFFLINE", EventCallback_BNetAccountOffline, 10)
	BFL:RegisterEventCallback("BN_FRIEND_INFO_CHANGED", EventCallback_BNetFriendInfoChanged, 10)
	BFL:RegisterEventCallback("BN_INFO_CHANGED", EventCallback_BNetInfoChanged, 10)
	RegisterOptionalEventCallback("BATTLE_NET_TITLE_FRIEND_CUSTOM_NAME_ENABLED_STATUS_UPDATED", EventCallback_BNetInfoChanged, 10)
	RegisterOptionalEventCallback("LEGACY_FRIEND_SYSTEM_STATUS_UPDATED", EventCallback_FriendListUpdate, 10)

	-- Additional events from Blizzard's FriendsFrame
	BFL:RegisterEventCallback("BN_CONNECTED", EventCallback_BNetConnected, 10)
	BFL:RegisterEventCallback("BN_DISCONNECTED", EventCallback_BNetDisconnected, 10)
	BFL:RegisterEventCallback("GROUP_ROSTER_UPDATE", EventCallback_GroupRosterUpdate, 10)
	if BFL.IsMainline then
		-- GetDisplayedInviteType can change without a new Battle.net snapshot.
		local function RefreshInviteFilter()
			if InvalidateInviteFilter() then self:ScheduleRefresh("filter", 0.1) end
		end
		BFL:RegisterEventCallback("PARTY_LEADER_CHANGED", RefreshInviteFilter, 10)
		BFL:RegisterEventCallback("SOCIAL_QUEUE_UPDATE", RefreshInviteFilter, 10)
		BFL:RegisterEventCallback("LFG_UPDATE", RefreshInviteFilter, 10)
		BFL:RegisterEventCallback("LFG_LIST_APPLICATION_STATUS_UPDATED", RefreshInviteFilter, 10)
		BFL:RegisterEventCallback("UPDATE_BATTLEFIELD_STATUS", RefreshInviteFilter, 10)
		if not BFL.IsForever and C_QuestSession and C_QuestSession.Exists then
			-- Cross-faction eligibility also changes the collected account list.
			local function RefreshInviteAccounts()
				if InvalidateInviteFilter() then self:ScheduleRefresh("quest-session", 0.1) end
			end
			BFL:RegisterEventCallback("QUEST_SESSION_CREATED", RefreshInviteAccounts, 10)
			BFL:RegisterEventCallback("QUEST_SESSION_JOINED", RefreshInviteAccounts, 10)
			BFL:RegisterEventCallback("QUEST_SESSION_LEFT", RefreshInviteAccounts, 10)
			BFL:RegisterEventCallback("QUEST_SESSION_DESTROYED", RefreshInviteAccounts, 10)
		end
	end
	-- Keep the optional local character row current without recollecting the roster.
	local function RefreshSelfContent()
		if self.RefreshVisibleSelfRow then self:RefreshVisibleSelfRow(true) end
	end
	BFL:RegisterEventCallback("PLAYER_ENTERING_WORLD", function()
		self:InvalidateReopenRoster()
		RefreshSelfContent()
	end, 10)
	for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_LEVEL_UP" }) do
		RegisterOptionalEventCallback(event, RefreshSelfContent, 10)
	end
	RegisterOptionalEventCallback("UNIT_FLAGS", function(unit)
		if not BFL:IsSecret(unit) and unit == "player" and self.RefreshVisibleSelfRow then
			self:RefreshVisibleSelfRow()
		end
	end, 10)

	-- Register friend invite events
	BFL:RegisterEventCallback("BN_FRIEND_INVITE_LIST_INITIALIZED", EventCallback_BNetInviteListInitialized, 10)
	BFL:RegisterEventCallback("BN_FRIEND_INVITE_ADDED", EventCallback_BNetInviteAdded, 10)
	BFL:RegisterEventCallback("BN_FRIEND_INVITE_REMOVED", EventCallback_BNetInviteRemoved, 10)

	self:UpdateFontCache()
	if BetterFriendsFrame then
		self:InitializeFriendsWindow(BetterFriendsFrame)
	end
end

local function HookScript_OnFrameShow()
	local self = BFL.FriendsList
	local recentlyAdded = BFL:GetModule("RecentlyAdded")
	if recentlyAdded and recentlyAdded.FlushSourceUpdates then
		recentlyAdded:FlushSourceUpdates()
	end
	if BFL.IsForever and BFL.TitleFriendNotes then
		BFL.TitleFriendNotes:ResumeProcessing()
	end
	-- CRITICAL FIX: Update layout immediately when shown
	-- This ensures SearchBox appears instantly in Simple Mode,
	-- instead of waiting for the threaded UpdateFriendsList -> RenderDisplay cycle
	self:UpdateScrollBoxExtent()

	if needsRenderOnShow and not self:DeferRosterRefreshForOtherView() then
		if self:CanReuseRosterOnOpen() then
			self:RenderReusedRoster()
		else
			self:UpdateFriendsList()
		end
	end
end

do
	-- Keep the fields used for background reconciliation and native actions.
	-- Put the fields shared by offline contacts first.
	local fields = {
		"type", "index", "uid", "connected", "bnetAccountID", "battleTag", "accountName",
		"bflFriendAction", "isFavorite", "lastOnlineTime", "rawNote", "note", "customMessage",
		"customMessageTime", "isAFK", "isDND", "friendLevel", "friendTags", "friendTagsMask",
		"titleCustomName", "knownCharacterAppearOffline", "knownCharacterIsFriend",
		"knownCharacterPrimary", "gameAccountInfo", "numGameAccounts", "canInvite",
		"name", "guid", "notes", "afk", "dnd", "area", "realmName", "level", "className", "classID",
		"classFilename", "characterName", "areaName", "factionName", "timerunningSeasonID",
		"gameName", "isMobileButTreatedOffline", "totalGameAccounts", "gameAccounts",
		"invitableAccounts", "numInvitableAccounts", "inviteAtlas", "inviteRestriction",
		"originalGameAccountInfo", "hasPreferredAccountOverride",
	}
	local packRecord, compactRecord, slots = CreateCompactRosterLayout(fields, true)

	local function PackFriend(record)
		local action = record.bflFriendAction
		local skipSlot
		if FriendsList:IsReadableInviteRecord(action) and action.kind == "bnet" and action.tag
			and not BFL:IsSecret(record.battleTag) and action.tag == record.battleTag
			and not BFL:IsSecret(record.bnetAccountID) and action.id == record.bnetAccountID then
			-- Capture can reconstruct an ordinary BattleTag identity from the
			-- same record. Retain the distinct Title Friend and fail-closed paths.
			skipSlot = slots.bflFriendAction
		end
		return packRecord(record, #fields, skipSlot)
	end

	function FriendsList:GetFriendsForBackground()
		return self.backgroundRoster or self.friendsList
	end

	function FriendsList:CopyFriendRecord(record)
		local copy = {}
		if getmetatable(record) == compactRecord then
			for _, key in ipairs(fields) do copy[key] = record[key] end
		else
			for key, value in pairs(record) do copy[key] = value end
		end
		return copy
	end

	function FriendsList:GetLegacyFriendsList()
		if not self.backgroundRoster then return self.friendsList end
		local friends = {}
		for position, friend in ipairs(self.backgroundRoster) do
			friends[position] = self:CopyFriendRecord(friend)
		end
		return friends
	end

	function FriendsList:ReleaseIdleRosterProjection()
		if self.backgroundRoster or #self.friendsList == 0 then return end

		local roster, index = {}, {}
		for position, friend in ipairs(self.friendsList) do
			local record = PackFriend(friend)
			roster[position] = record
			if friend.type == "bnet" and not BFL:IsSecret(friend.index) and friend.index then
				index[friend.index] = record
			end
		end

		self.backgroundRoster, self.bnetFriendsByIndex = roster, index
		self.friendsList = {}
		self:DropRosterReserve()
		self.nextBNetFriendTagMasksByAccount = nil
		self.displayNameCache = nil
		needsRenderOnShow = true
	end
end

function FriendsList:ScheduleIdlePresentationRelease(frame, delay)
	local friendTags = BFL:GetModule("FriendTags")
	if #self.friendsList == 0 and not (self.chunkedTableSnapshot or (friendTags and friendTags.runtimeCache)) then return end
	if not (C_Timer and C_Timer.NewTimer) then return end

	local timer
	self.idlePresentationTimer = C_Timer.NewTimer(delay or ROSTER_REOPEN_SECONDS, function()
		if self.idlePresentationTimer ~= timer then return end
		self.idlePresentationTimer = nil
		if self.friendsWindowOwner ~= frame or frame:IsShown() then return end
		if isUpdatingFriendsList or self.chunkedFriendsListUpdate then
			self:ScheduleIdlePresentationRelease(frame, 0.25)
			return
		end

		local preview = BFL:GetModule("PreviewMode")
		if self.settingsSample or (preview and preview.IsComponentEnabled and preview:IsComponentEnabled("friends")) then
			return
		end
		self.chunkedTableSnapshot = nil
		if friendTags then friendTags:ReleaseIdlePresentationCaches(self.friendsList) end
		self:ReleaseIdleRosterProjection()
	end)
	timer = self.idlePresentationTimer
end

function FriendsList:EnsureFriendsViewport(frame)
	if self.friendsWindowLayoutReady == frame then return true end
	if not self.InitializeFriendsWindowLayout and not BFL:LoadDeferredViews() then return false end
	self:InitializeFriendsWindowLayout()
	self.friendsWindowLayoutReady = frame
	return true
end

function FriendsList:InitializeFriendsWindow(frame)
	if self.friendsWindowOwner == frame then return end
	self.friendsWindowOwner = frame

	-- Classic's FauxScrollFrame still initializes on the first window show.
	if BFL.IsClassic and frame:IsShown() then self:EnsureFriendsViewport(frame) end
	frame:HookScript("OnShow", function()
		local idleTimer = self.idlePresentationTimer
		if idleTimer then
			self.idlePresentationTimer = nil
			idleTimer:Cancel()
		end
		if not BFL.IsClassic or self:EnsureFriendsViewport(frame) then HookScript_OnFrameShow() end
	end)
	frame:HookScript("OnHide", function()
		self:CancelRosterReserveRelease()
		self:ReleaseInactiveRoster()
		self:ScheduleIdlePresentationRelease(frame)
		if self.ReleaseWindowPresentation then
			if self.activeFriendDrag then self.CancelFriendDrag(self.activeFriendDrag.button) end
			self:ClearSelection()
			wipe(_ogtItems)
			wipe(_ogtNewItems)
			needsRenderOnShow = true
			self:ReleaseWindowPresentation()
		end
	end)
	if frame.ScrollFrame then
		frame.ScrollFrame:HookScript("OnShow", function()
			if self.friendsWindowLayoutReady == frame then self:UpdateScrollBoxExtent() end
		end)
	end
end

-- Update cached font paths and colors to avoid lookups in render loop
function FriendsList:UpdateFontCache()
	if not self.fontCache then
		self.fontCache = {}
	end

	local DB = self.settingsSampleDB or GetDB()
	if not DB then
		return
	end

	local cache = self.fontCache
	local oldNamePath, oldNameSize, oldNameOutline = cache.namePath, cache.nameSize, cache.nameOutline
	local oldInfoPath, oldInfoSize, oldInfoOutline = cache.infoPath, cache.infoSize, cache.infoOutline

	-- Function to safely get color table
	local function GetColor(key)
		local c = DB:Get(key)
		if c and c.r and c.g and c.b then
			return c.r, c.g, c.b, c.a or 1
		end
		-- Default fallbacks if DB is missing or corrupt
		if key == "fontColorFriendName" then
			return 1, 0.82, 0, 1
		end -- Gold/Yellow
		if key == "fontColorFriendInfo" then
			return 0.5, 0.5, 0.5, 1
		end -- Gray
		return 1, 1, 1, 1
	end

	-- Name Font
	local nameFontName = DB:Get("fontFriendName", "Friz Quadrata TT")
	local namePath = BFL.FontManager:ResolveFontPath(nameFontName)
	local nameSize = DB:Get("fontSizeFriendName", 12)
	local nameOutline = BFL.FontManager:GetFontFlags(DB:Get("fontOutlineFriendName", "NONE"))
	local nameShadow = DB:Get("fontShadowFriendName", false)
	local nameR, nameG, nameB, nameA =
		GetColor("fontColorFriendName")

	-- Info Font
	local infoFontName = DB:Get("fontFriendInfo", "Friz Quadrata TT")
	local infoPath = BFL.FontManager:ResolveFontPath(infoFontName)
	local infoSize = DB:Get("fontSizeFriendInfo", 10)
	local infoOutline = BFL.FontManager:GetFontFlags(DB:Get("fontOutlineFriendInfo", "NONE"))
	local infoShadow = DB:Get("fontShadowFriendInfo", false)
	local infoR, infoG, infoB, infoA =
		GetColor("fontColorFriendInfo")

	local changed = cache.namePath ~= namePath
		or cache.nameSize ~= nameSize
		or cache.nameOutline ~= nameOutline
		or cache.nameShadow ~= nameShadow
		or cache.nameR ~= nameR
		or cache.nameG ~= nameG
		or cache.nameB ~= nameB
		or cache.nameA ~= nameA
		or cache.infoPath ~= infoPath
		or cache.infoSize ~= infoSize
		or cache.infoOutline ~= infoOutline
		or cache.infoShadow ~= infoShadow
		or cache.infoR ~= infoR
		or cache.infoG ~= infoG
		or cache.infoB ~= infoB
		or cache.infoA ~= infoA

	cache.namePath, cache.nameSize, cache.nameOutline, cache.nameShadow = namePath, nameSize, nameOutline, nameShadow
	cache.nameR, cache.nameG, cache.nameB, cache.nameA = nameR, nameG, nameB, nameA
	cache.infoPath, cache.infoSize, cache.infoOutline, cache.infoShadow = infoPath, infoSize, infoOutline, infoShadow
	cache.infoR, cache.infoG, cache.infoB, cache.infoA = infoR, infoG, infoB, infoA
	if changed then
		self.fontCacheVersion = (self.fontCacheVersion or 0) + 1
	end

	-- Font geometry changes affect wrapped row heights and ScrollBox extents.
	if oldNamePath ~= namePath
		or oldNameSize ~= nameSize
		or oldNameOutline ~= nameOutline
		or oldInfoPath ~= infoPath
		or oldInfoSize ~= infoSize
		or oldInfoOutline ~= infoOutline
	then
		self.forceLayoutRebuild = true
	end
end

function FriendsList:OnTextScaleUpdated()
	-- UserScaled regions can change their measured bounds without touching BFL's
	-- font settings version. Invalidate both row measurements and ScrollBox
	-- ownership so Modern never reuses extents from the previous text scale.
	self.fontCacheVersion = (self.fontCacheVersion or 0) + 1
	if self.scrollBox and self.scrollBox.ForEachFrame then
		self.scrollBox:ForEachFrame(function(button)
			button.lastFontVersion = nil
			button.lastLayoutFontVersion = nil
		end)
	end
	self.lastBuildSignature = nil
	self.lastBuildInputs = nil
	self.cachedDisplayList = nil
	self.cachedGroupedFriends = nil
	self.inactiveDisplayBuildList = nil
	self.activeProviderDisplayList = nil
	self.forceLayoutRebuild = true
	self:UpdateScrollBoxExtent()
	if self.scrollBox then self:RenderDisplay(true) end
end

-- Invalidate settings cache (called by DB:Set to ensure immediate UI response)
function FriendsList:InvalidateSettingsCache()
	self.settingsCacheVersion = nil
end

-- Update cached settings to avoid DB lookups in render loop
-- PERFY FIX: Version-based lazy loading - only rebuild if settings changed
function FriendsList:UpdateSettingsCache()
	local DB = self.settingsSampleDB or GetDB()
	if not DB then
		return
	end

	-- Check if cache is already up-to-date
	local currentVersion = BFL.SettingsVersion or 1
	if self.settingsCacheVersion == currentVersion then
		return -- Cache still valid
	end

	-- Rebuild cache with new settings
	self.settingsCacheVersion = currentVersion
	self.settingsCache = self.settingsCache or {}

	-- Track layout-affecting settings for forceLayoutRebuild
	local oldInfoDisabled = self.settingsCache.infoDisabled
	local oldCompactMode = self.settingsCache.compactMode
	local oldShowMultiAccountInfo = self.settingsCache.showMultiAccountInfo

	-- Core Display Settings (Phase 22: Preset system)
	self.settingsCache.nameDisplayFormat = DB:Get("nameDisplayFormat", "%name%") -- Legacy compat
	self.settingsCache.nameFormatString = DB:GetNameFormatString()
	self.settingsCache.nameFormatPreset = DB:Get("nameFormatPreset", "default")
	self.settingsCache.friendFormatColors = DB:Get("friendFormatColors")
	self.settingsCache.infoFormatPreset = DB:Get("infoFormatPreset", "default")
	self.settingsCache.infoFormatString = DB:GetInfoFormatString()
	self.settingsCache.infoDisabled = DB:IsInfoDisabled()
	self.settingsCache.showRealmName = DB:Get("showRealmName", false)
	self.settingsCache.showTitleFriendAccountName = DB:Get("showTitleFriendAccountName", false)
	self.settingsCache.compactMode = DB:Get("compactMode", false)

	-- Force layout rebuild if row height-affecting settings changed
	if
		oldInfoDisabled ~= self.settingsCache.infoDisabled
		or oldCompactMode ~= self.settingsCache.compactMode
	then
		self.forceLayoutRebuild = true
	end

	-- Group Settings
	self.settingsCache.enableInGameGroup = DB:Get("enableInGameGroup", false)
	self.settingsCache.inGameGroupMode = DB:Get("inGameGroupMode", "same_game")
	self.settingsCache.enableRecentlyAddedGroup = DB:Get("enableRecentlyAddedGroup", false)
	self.settingsCache.hideEmptyGroups = DB:Get("hideEmptyGroups", false)
	self.settingsCache.accordionGroups = DB:Get("accordionGroups", false)

	-- Visual Settings
	self.settingsCache.grayOtherFaction = DB:Get("grayOtherFaction", false)
	self.settingsCache.grayOtherRuleset = BFL.IsForever and DB:Get("grayOtherRuleset", false)
	self.settingsCache.showFactionIcons = DB:Get("showFactionIcons", false)
	self.settingsCache.colorClassNames = DB:Get("colorClassNames", true)
	self.settingsCache.hideMaxLevel = DB:Get("hideMaxLevel", false)
	self.settingsCache.colorLevelByDifficulty = DB:Get("colorLevelByDifficulty", true)
	self.settingsCache.showGameIcon = DB:Get("showGameIcon", true)
	self.settingsCache.showMobileAsAFK = DB:Get("showMobileAsAFK", false)
	self.settingsCache.treatMobileAsOffline = DB:Get("treatMobileAsOffline", false)
	self.settingsCache.enableFavoriteIcon = DB:Get("enableFavoriteIcon", true)
	self.settingsCache.favoriteIconStyle = DB:Get("favoriteIconStyle", "bfl")
	self.settingsCache.showFactionBg = DB:Get("showFactionBg", false)
	self.settingsCache.showMultiAccountBadge = DB:Get("showMultiAccountBadge", true)
	self.settingsCache.showMultiAccountInfo = DB:Get("showMultiAccountInfo", true)
	if oldShowMultiAccountInfo ~= self.settingsCache.showMultiAccountInfo then
		self.forceLayoutRebuild = true
	end
	self.settingsCache.fontColorFriendInfo = DB:Get("fontColorFriendInfo") or { r = 0.5, g = 0.5, b = 0.5, a = 1 }

	-- Fix #35/#40: Font Size Settings for Dynamic Row Height
	self.settingsCache.fontSizeFriendName = DB:Get("fontSizeFriendName", 12)
	self.settingsCache.fontSizeFriendInfo = DB:Get("fontSizeFriendInfo", 10)

	-- Group Header Settings (Hot Path in UpdateGroupHeaderButton)
	self.settingsCache.headerCountFormat = DB:Get("headerCountFormat", "visible")
	self.settingsCache.groupHeaderAlign = DB:Get("groupHeaderAlign", "LEFT")
	self.settingsCache.showGroupArrow = DB:Get("showGroupArrow", true)
	self.settingsCache.groupArrowAlign = DB:Get("groupArrowAlign", "LEFT")

	-- Simple Mode Settings
	self.settingsCache.simpleMode = DB:Get("simpleMode", false)
	self.settingsCache.simpleModeShowSearch = DB:Get("simpleModeShowSearch", true)

	-- Streamer Mode Settings
	self.settingsCache.streamerModeNameFormat = DB:Get("streamerModeNameFormat", "battletag")

	-- Cache player faction for background rendering (Optimized Phase 4.1)
	self.playerFaction = UnitFactionGroup("player")
end

-- The client may omit the index, including during Battle.net event bursts.
local function BNetFriendEventIndex(value)
	if not BFL:IsSecret(value) and type(value) == "number"
		and value > 0 and value < math.huge and value % 1 == 0 then return value end
end

function FriendsList:HasBNetFriendInfoChanged(friendIndex)
	local friend = self.bnetFriendsByIndex and self.bnetFriendsByIndex[friendIndex]
	local getFriend = BFL.GetBNetFriendInfo
	if not friend or friend.type ~= "bnet" or not getFriend then return true end
	local ok, accountInfo = pcall(getFriend, friendIndex)
	if not ok then return true end
	local changed, tagsChanged, indexChanged = self:CompareBNetFriendSnapshot(friendIndex, friend, accountInfo)
	self.lastBNetFriendInfoEventTagsChanged = tagsChanged
	local noteChanged = changed and tagsChanged == false and friend.bflFriendAction and friend.bflFriendAction.tag
		and BFL.FriendNotes.IsReadableString(accountInfo.note) and not BFL:IsSecret(friend.rawNote)
		and friend.rawNote ~= accountInfo.note
	return changed, indexChanged, noteChanged
end

function FriendsList:CompareBNetFriendSnapshot(friendIndex, friend, accountInfo, favoriteCount)
	if not self:IsReadableInviteRecord(accountInfo) then return true end
	local accountID, battleTag = accountInfo.bnetAccountID, accountInfo.battleTag
	if not BNetFriendEventIndex(accountID) then return true end
	if not AreSafeValuesEqual(friend.bnetAccountID, accountID) then return true, nil, true end
	if not AreSafeValuesEqual(friend.battleTag, battleTag) then return true end

	if BFL.AreBattleNetFriendTagsEnabled and BFL.AreBattleNetFriendTagsEnabled() then
		local equal = AreFriendTagsEqual(friend.friendTags, accountInfo.friendTags)
		if equal == nil then return true end
		if not equal then return true, true end
	end

	local favorite = accountInfo.isFavorite
	if BFL:IsSecret(accountInfo.accountName) or BFL:IsSecret(favorite)
		or not AreSafeValuesEqual(friend.accountName, GetSafeBNetAccountName(accountInfo))
		or not AreSafeValuesEqual(friend.friendLevel, accountInfo.friendLevel)
		or not AreSafeValuesEqual(friend.lastOnlineTime, accountInfo.lastOnlineTime)
		or not AreSafeValuesEqual(friend.isAFK, accountInfo.isAFK)
		or not AreSafeValuesEqual(friend.isDND, accountInfo.isDND)
		or not AreSafeValuesEqual(friend.isFavorite, favorite or (favoriteCount and friendIndex <= favoriteCount) or false)
		or not AreSafeValuesEqual(friend.rawNote, accountInfo.note)
		or not AreSafeValuesEqual(friend.customMessage, accountInfo.customMessage)
		or not AreSafeValuesEqual(friend.customMessageTime, accountInfo.customMessageTime)
	then return true, false end

	local titleFriendCustomNamesEnabled = BFL.AreTitleFriendCustomNamesEnabled
		and BFL.AreTitleFriendCustomNamesEnabled()
	if titleFriendCustomNamesEnabled and BFL.IsTitleFriend and BFL.IsTitleFriend(accountInfo) then
		local getCustomName = BFL.GetCustomTitleFriendName
		if not getCustomName then return true, false end
		local readable, titleCustomName = pcall(getCustomName, accountID)
		if not readable or BFL:IsSecret(titleCustomName) then return true, false end
		if titleCustomName == "" then titleCustomName = nil end
		if not AreSafeValuesEqual(friend.titleCustomName, titleCustomName) then return true, false end
	elseif friend.titleCustomName ~= nil then
		return true, false
	end

	local known = BFL:GetModule("KnownCharacters")
	local keepRace = known and known:IsObservingBattleNet()
	if keepRace and (not AreSafeValuesEqual(friend.knownCharacterAppearOffline, accountInfo.appearOffline)
		or not AreSafeValuesEqual(friend.knownCharacterIsFriend, accountInfo.isFriend)) then return true, false end

	local focused = friend.originalGameAccountInfo or friend.gameAccountInfo
	local liveFocus = accountInfo.gameAccountInfo
	if not AreGameAccountInfosEqual(focused, liveFocus, keepRace) then return true, false end
	if liveFocus == nil then return false, false end
	local online = self:GetReadableInviteField(liveFocus, "isOnline")
	if online == false then return false, false end
	if online ~= true then return true, false end

	local getCount = C_BattleNet and C_BattleNet.GetFriendNumGameAccounts
	local getGame = BFL.GetBNetFriendGameAccountInfo
	if not getCount or not getGame then return true, false end
	local countOK, count = pcall(getCount, friendIndex)
	if not countOK or BFL:IsSecret(count) or type(count) ~= "number" or count < 0
		or count >= math.huge or count % 1 ~= 0 or count ~= (friend.totalGameAccounts or 0) then return true, false end

	local visible = 0
	for gameIndex = 1, count do
		local readable, game = pcall(getGame, friendIndex, gameIndex)
		local client = readable and self:GetReadableInviteField(game, "clientProgram")
		if type(client) ~= "string" or client == "" then return true, false end
		if count == 1 then
			-- An unchanged focus cannot prove that the indexed login was readable.
			if not friend.canInvite and friend.bflFriendAction ~= false
				and self:GetGameAccountInviteRestriction(game) == INVITE_RESTRICTION_NONE then return true, false end
			local previous = friend.invitableAccounts and friend.invitableAccounts[1] or focused
			if not AreGameAccountInfosEqual(previous, game, keepRace) then return true, false end
		elseif IsVisibleGameAccount(client) then
			visible = visible + 1
			local id = self:GetReadableInviteField(game, "gameAccountID")
			local previous
			if favoriteCount then
				-- Game accounts inside a contact also have an order in BFL's
				-- account picker. Verify that only the friend indices changed.
				previous = friend.gameAccounts and friend.gameAccounts[visible]
			else
				previous = BNetFriendEventIndex(id) and FindGameAccountByID(friend.gameAccounts, id)
			end
			if not previous or not AreGameAccountInfosEqual(previous, game, keepRace) then return true, false end
		elseif favoriteCount and self:GetGameAccountInviteRestriction(game) ~= INVITE_RESTRICTION_CLIENT then
			return true, false
		end
	end
	if count > 1 and visible ~= (friend.numGameAccounts or 0) then return true, false end

	-- Indexed reads must still belong to the same contact after an API reorder.
	local verified, current = pcall(BFL.GetBNetFriendInfo, friendIndex)
	if not verified or not self:IsReadableInviteRecord(current)
		or not AreSafeValuesEqual(accountID, current.bnetAccountID)
		or not AreSafeValuesEqual(battleTag, current.battleTag) then
		return true
	end
	return false, false
end

function FriendsList:GetLastBNetFriendInfoEventTagsChanged(friendIndex)
	friendIndex = BNetFriendEventIndex(friendIndex)
	if self.lastBNetFriendInfoEventIndex ~= friendIndex then return nil end
	local friend = self.bnetFriendsByIndex and self.bnetFriendsByIndex[friendIndex]
	return self.lastBNetFriendInfoEventTagsChanged, friend, self.bnetFriendTagSnapshotComplete == true
end

-- Only a single event on a fresh, visible roster can use a local note update.
-- Keep the original snapshot age. Index, ID, tag and all other fields must
-- still match after the event burst, including the order of game accounts.
function FriendsList:TryRefreshFriendNote(index)
	local privacy = BFL.StreamerMode
	if (privacy and (privacy.maskBattleTag or privacy.maskRealID)) or not BetterFriendsFrame
		or not BetterFriendsFrame:IsShown() or self:DeferRosterRefreshForOtherView()
		or self.chunkedTableSnapshot or self.bnetSnapshotTimer or self.scheduledRefreshTimer
		or self:IsStreamerModeActive() or not self:IsRosterCurrentForReuse() then return false end
	local friend = self.bnetFriendsByIndex[index]
	local identity = friend and friend.bflFriendAction
	if not identity or not identity.tag or friend.index ~= index or friend.uid ~= "bnet_" .. identity.tag then return false end
	local ok, account = pcall(BFL.GetBNetFriendInfo, index)
	if not ok or not self:IsReadableInviteRecord(account) or not BFL.IsTitleFriend or BFL.IsTitleFriend(account)
		or not AreSafeValuesEqual(identity.id, account.bnetAccountID)
		or not AreSafeValuesEqual(identity.tag, account.battleTag)
		or not BFL.FriendNotes.IsReadableString(account.note) then return false end

	local candidate = setmetatable({ rawNote = account.note }, { __index = friend })
	if self:CompareBNetFriendSnapshot(index, candidate, account, self.reopenRoster.bnetFavorites)
		or not self:IsRosterCurrentForReuse() then return false end

	friend.rawNote, friend.note = account.note, BFL.FriendNotes.GetBNetDisplayNote(account)
	if self.formattedButtonText then self.formattedButtonText[friend] = nil end
	local chips = self.tagChips or BFL:GetModule("TagChips")
	if chips and chips.transientRowDataByFriend then chips.transientRowDataByFriend[friend] = nil end
	friend.displayName = self:GetDisplayName(friend, false) or "Unknown"
	friend._sort_displayName = GetLocaleSortKey(friend.displayName)
	BFL.FriendsListVersion = BFL.FriendsListVersion + 1
	self.reopenRoster.rosterVersion = BFL.FriendsListVersion
	self:ApplySort()
	self:RenderDisplay()
	self:UpdateSendMessageButton()
	return true
end

function FriendsList:OnBNetFriendInfoChanged(friendIndex)
	friendIndex = BNetFriendEventIndex(friendIndex)
	if self.pendingNoteIndex then self:InvalidateReopenRoster() end
	-- FriendTags consumes this result after FriendsList. Unknown events keep
	-- its conservative fallback, while a closed list can use a valid index.
	self.lastBNetFriendInfoEventIndex = friendIndex
	self.lastBNetFriendInfoEventTagsChanged = nil

	-- An in-flight scan or verification may already have read this contact.
	-- Keep the authoritative refresh path for events in that interval.
	if not self.bnetDataReady or isUpdatingFriendsList or self.chunkedFriendsListUpdate or self.bnetSnapshotCheckActive then
		self:OnFriendListUpdate()
		return
	end
	if self.bnetSnapshotTimer then return end

	if friendIndex then
		local changed, indexChanged, noteChanged = self:HasBNetFriendInfoChanged(friendIndex)
		if not changed then return end
		if noteChanged and not self.updateTimer and not self.rosterChanged and not self.backgroundRoster
			and BetterFriendsFrame and BetterFriendsFrame:IsShown() and not self:DeferRosterRefreshForOtherView() then
			self.pendingNoteIndex = friendIndex
			self.updateTimer = C_Timer.NewTimer(0.1, Timer_UpdateFriendsList)
			return
		end
		if not indexChanged then
			self:OnFriendListUpdate()
			return
		end
	end

	local snapshot = self.reopenRoster
	if not snapshot or not snapshot.completedAt or self.rosterChanged then
		self:OnFriendListUpdate()
		return
	end

	-- A burst can report a generic update and several indexes from the new
	-- order. Validate the entire snapshot once after that burst.
	self.bnetSnapshotTimer = C_Timer.NewTimer(0.1, function()
		if not self:FlushBNetSnapshotCheck() then self:OnFriendListUpdate() end
	end)
end

function FriendsList:CancelBNetSnapshotCheck()
	local timer = self.bnetSnapshotTimer
	if timer then
		self.bnetSnapshotTimer = nil
		timer:Cancel()
	end
end

function FriendsList:FlushBNetSnapshotCheck()
	self:CancelBNetSnapshotCheck()
	self.bnetSnapshotCheckActive = true
	local checked, reconciled = pcall(self.ReconcileBNetSnapshot, self)
	self.bnetSnapshotCheckActive = nil
	if checked and reconciled then return true end
	self:InvalidateReopenRoster()
	return false
end

function FriendsList:ReconcileBNetSnapshot()
	if not self:IsRosterCurrentForReuse(true) then return false end

	local snapshot, index = self.reopenRoster, self.bnetFriendsByIndex
	local getFriend = BFL.GetBNetFriendInfo
	if not index or not getFriend then return false end
	local previousByID, candidate = {}, {}
	for _, friend in pairs(index) do
		local id = self:GetReadableInviteField(friend, "bnetAccountID")
		if not BNetFriendEventIndex(id) or previousByID[id] then return false end
		previousByID[id] = friend
	end

	local reordered = false
	for friendIndex = 1, snapshot.bnetCount do
		local ok, account = pcall(getFriend, friendIndex)
		local id = ok and self:GetReadableInviteField(account, "bnetAccountID")
		local friend = BNetFriendEventIndex(id) and previousByID[id]
		if not friend or self:CompareBNetFriendSnapshot(friendIndex, friend, account, snapshot.bnetFavorites) then
			return false
		end
		previousByID[id] = nil
		candidate[friendIndex] = friend
		if friend ~= index[friendIndex] then reordered = true end
	end
	if next(previousByID) or self.reopenRoster ~= snapshot or self.bnetFriendsByIndex ~= index
		or not self:IsRosterCurrentForReuse(true) then return false end

	-- Publish the new positions only after every contact has been verified.
	-- The roster array, UI order and version stay valid across a native reorder.
	if reordered then
		for friendIndex, friend in ipairs(candidate) do friend.index = friendIndex end
		self.bnetFriendsByIndex = candidate
	end
	return true
end

function FriendsList:HasWoWFriendListGrown()
	if self.wowFriendCount == nil or not BFL.GetNumWoWFriends then
		return false
	end
	local count = BFL.GetNumWoWFriends()
	return not BFL:IsSecret(count) and type(count) == "number" and count > self.wowFriendCount
end

function FriendsList:CancelStatusUpdate()
	if self.pendingNoteIndex then self:InvalidateReopenRoster() end
	if self.updateTimer then
		self.updateTimer:Cancel()
		self.updateTimer = nil
	end
end

function FriendsList:OnFriendListUpdate(forceImmediate) -- Event Coalescing (Micro-Throttling)
	self:InvalidateReopenRoster()
	-- Batch ordinary friend status changes.
	-- This handles "event bursts" (e.g. 50 friends coming online at once) by updating only once.
	-- Visibility is the first gate: BNet readiness is only relevant when the list
	-- can be rendered. Keeping this ahead of the readiness fast path prevents a
	-- hidden, never-rendered list from calling UpdateFriendsList for every event.
	if not BetterFriendsFrame or not BetterFriendsFrame:IsShown() then
		if not needsRenderOnShow then
			needsRenderOnShow = true
		end
		return
	end
	if self:DeferRosterRefreshForOtherView() then return end

	if self.scheduledRefreshNextFrame and forceImmediate ~= true then
		return
	end

	-- Allow a forced refresh or immediate startup population while BattleTags are loading.
	if forceImmediate == true or not self.bnetDataReady then
		self:CancelStatusUpdate()
		self:CancelScheduledRefresh()
		self:UpdateFriendsList()
		return
	end

	if self.updateTimer then
		-- Another status refresh is already queued.
		return
	end

	-- PERFY OPTIMIZATION (Phase 2A): Use bound method instead of closure
	-- Schedule update with a small delay (0.1s) to batch multiple events
	-- This significantly reduces CPU usage during login or mass status changes
	self.updateTimer = C_Timer.NewTimer(0.1, Timer_UpdateFriendsList)
end

function FriendsList:CancelScheduledRefresh()
	if self.scheduledRefreshTimer and self.scheduledRefreshTimer.Cancel then
		self.scheduledRefreshTimer:Cancel()
	end
	self.scheduledRefreshTimer = nil
	self.scheduledIncompleteOnly = nil
	self.scheduledRefreshIgnoreVisibility = nil
	self.scheduledRefreshRenderOnly = nil
	self.scheduledRefreshNextFrame = nil
end

function FriendsList:ScheduleRefresh(reason, delay, ignoreVisibility)
	local renderOnly = IsRenderOnlyRefresh(reason)
	if not renderOnly then self:InvalidateReopenRoster() end
	if not ignoreVisibility and (not BetterFriendsFrame or not BetterFriendsFrame:IsShown()) then
		if not needsRenderOnShow then
			needsRenderOnShow = true
		end
		return
	end
	if not ignoreVisibility and self:DeferRosterRefreshForOtherView() then return end
	local nextFrame = delay == 0
	if nextFrame and not renderOnly then
		self:CancelStatusUpdate()
	end
	self.scheduledRefreshIgnoreVisibility = self.scheduledRefreshIgnoreVisibility or ignoreVisibility == true
	if self.scheduledRefreshTimer then
		-- A shared timer also owns the other request, even a render-only one.
		if reason ~= "bnet-data-incomplete" then self.scheduledIncompleteOnly = nil end
		self.scheduledRefreshRenderOnly = self.scheduledRefreshRenderOnly and renderOnly
		if not nextFrame or self.scheduledRefreshNextFrame then
			return
		end
		self.scheduledRefreshTimer:Cancel()
	else
		self.scheduledRefreshRenderOnly = renderOnly
		self.scheduledIncompleteOnly = reason == "bnet-data-incomplete"
	end
	self.scheduledRefreshNextFrame = nextFrame
	delay = delay or 0.05
	if C_Timer and C_Timer.NewTimer then
		self.scheduledRefreshTimer = C_Timer.NewTimer(delay, Timer_ScheduledFriendsListRefresh)
	else
		Timer_ScheduledFriendsListRefresh()
	end
end

function FriendsList:IsFocusedAccountMobileOnly(focusedGameAccount, gameAccounts)
	if
		type(focusedGameAccount) ~= "table"
		or focusedGameAccount.clientProgram ~= "BSAp"
		or not focusedGameAccount.isOnline
	then
		return false
	end

	if type(gameAccounts) == "table" then
		for _, gameAccountInfo in ipairs(gameAccounts) do
			if type(gameAccountInfo) == "table" and gameAccountInfo.isOnline then
				local client = gameAccountInfo.clientProgram
				if client and client ~= "" and client ~= "App" and client ~= "CLNT" and client ~= "BSAp" then
					return false
				end
			end
		end
	end

	return true
end

-- Sync groups from Groups module
function FriendsList:SyncGroups()
	local Groups = GetGroups()
	if Groups then
		friendGroups = Groups:GetAll()
	else
		-- Fallback: Use built-in groups
		friendGroups = {
			favorites = {
				id = "favorites",
				name = BFL.L.GROUP_FAVORITES,
				collapsed = false,
				builtin = true,
				order = 1,
				color = { r = 1.0, g = 0.82, b = 0.0 },
				icon = "Interface\\FriendsFrame\\Battlenet-Battleneticon",
			},
			nogroup = {
				id = "nogroup",
				name = BFL.L.GROUP_NO_GROUP,
				collapsed = false,
				builtin = true,
				order = 999,
				color = { r = 0.5, g = 0.5, b = 0.5 },
				icon = "Interface\\FriendsFrame\\UI-Toast-FriendOnlineIcon",
			},
		}
	end

	-- Feature: In-Game Group (Dynamic)
	-- Now handled by Groups module (Groups:GetAll filters it based on settings)
end

-- ========================================
-- Sorting Priority Calculation Helpers (Optimized)
-- ========================================

local function CalculateStatusPriority(friend)
	if not ((friend.type == "bnet" and friend.connected) or (friend.type == "wow" and friend.connected)) then
		return 3 -- Offline lowest priority
	end

	-- Check DND first (Priority 1)
	local isDND = false
	if friend.type == "bnet" then
		isDND = friend.isDND
			or (friend.gameAccountInfo and (friend.gameAccountInfo.isDND or friend.gameAccountInfo.isGameBusy))
	elseif friend.type == "wow" then
		isDND = friend.dnd
	end
	if isDND then
		return 1
	end

	-- Check AFK second (Priority 2)
	local isAFK = false
	if friend.type == "bnet" then
		isAFK = friend.isAFK
			or (friend.gameAccountInfo and (friend.gameAccountInfo.isAFK or friend.gameAccountInfo.isGameAFK))
		if friend.gameAccountInfo and friend.gameAccountInfo.clientProgram == "BSAp" then
			isAFK = true
		end
	elseif friend.type == "wow" then
		isAFK = friend.afk
	end
	if isAFK then
		return 2
	end

	return 0 -- Online (Priority 0)
end

local function CalculateGamePriority(friend)
	-- Offline = lowest priority
	if not ((friend.type == "bnet" and friend.connected) or (friend.type == "wow" and friend.connected)) then
		return 999
	end

	-- WoW-only friends: Check if same project as player
	if friend.type == "wow" then
		return 0 -- Always highest (same game by definition)
	end

	-- BNet friends: check clientProgram and wowProjectID
	if friend.type == "bnet" and friend.gameAccountInfo then
		local clientProgram = friend.gameAccountInfo.clientProgram
		local friendProjectID = friend.gameAccountInfo.wowProjectID

		-- WoW games: Use DYNAMIC wowProjectID prioritization
		if clientProgram == "WoW" and friendProjectID then
			-- Priority 0: Same WoW version as player
			if friendProjectID == WOW_PROJECT_ID then
				return 0 -- HIGHEST: Same version
			end

			-- Priority 1-99: Other WoW versions (sorted by projectID)
			return friendProjectID -- Natural priority based on projectID
		end

		-- Non-WoW Blizzard games: Lower priority
		if clientProgram == "ANBS" then
			return 100
		end -- Diablo IV
		if clientProgram == "WTCG" then
			return 101
		end -- Hearthstone
		if clientProgram == "DIMAR" then
			return 102
		end -- Diablo Immortal
		if clientProgram == "Pro" then
			return 103
		end -- Overwatch 2
		if clientProgram == "S2" then
			return 104
		end -- StarCraft II
		if clientProgram == "D3" then
			return 105
		end -- Diablo III
		if clientProgram == "Hero" then
			return 106
		end -- Heroes of the Storm
		if clientProgram == "BSAp" or clientProgram == "App" then
			return 200
		end -- Lowest priority (mobile/app)
		return 150 -- Unknown/Other games
	end

	return 999 -- Fallback (offline)
end

local function CalculateFactionPriority(friend)
	local playerFaction = UnitFactionGroup("player")

	-- Offline or non-WoW = lowest priority
	if not ((friend.type == "bnet" and friend.connected) or (friend.type == "wow" and friend.connected)) then
		return 3
	end

	local friendFaction = nil

	-- WoW-only friends
	if friend.type == "wow" and friend.factionName then
		friendFaction = friend.factionName
	end

	-- BNet friends playing WoW
	if friend.type == "bnet" and friend.gameAccountInfo then
		if friend.gameAccountInfo.clientProgram == "WoW" and friend.gameAccountInfo.factionName then
			friendFaction = friend.gameAccountInfo.factionName
		end
	end

	-- Priority logic
	if not friendFaction then
		return 3 -- No faction data
	elseif friendFaction == playerFaction then
		return 0 -- Same faction (highest priority)
	else
		return 1 -- Other faction
	end
end

local function CalculateGuildPriority(friend)
	local playerGuild = GetGuildInfo("player")
	local friendGuild = nil
	local isPlayingWoW = false

	-- WoW-only friends
	if friend.type == "wow" and friend.connected then
		isPlayingWoW = true
		friendGuild = GetGuildInfo(friend.name)
	end

	-- BNet friends playing WoW
	if friend.type == "bnet" and friend.gameAccountInfo then
		if friend.gameAccountInfo.clientProgram == "WoW" then
			isPlayingWoW = true
			friendGuild = friend.gameAccountInfo.guildName
		end
	end

	-- Not playing WoW = lowest priority
	if not isPlayingWoW then
		return 3, ""
	end

	-- Priority logic for WoW players
	if not friendGuild then
		return 2, "" -- No guild
	elseif playerGuild and friendGuild == playerGuild then
		return 0, friendGuild -- Same guild (highest)
	else
		return 1, friendGuild -- Other guild
	end
end

local TANK_CLASSES = { WARRIOR = 1, PALADIN = 1, DEATHKNIGHT = 1, DRUID = 1, MONK = 1, DEMONHUNTER = 1 }
local HEALER_CLASSES = { PRIEST = 1, PALADIN = 1, SHAMAN = 1, DRUID = 1, MONK = 1, EVOKER = 1 }

local function CalculateClassPriority(friend)
	-- Check if friend is actually playing WoW
	local isPlayingWoW = false
	if friend.type == "wow" and friend.connected then
		isPlayingWoW = true
	elseif friend.type == "bnet" and friend.gameAccountInfo and friend.gameAccountInfo.clientProgram == "WoW" then
		isPlayingWoW = true
	end

	-- Not playing WoW = lowest priority (below all DPS)
	if not isPlayingWoW then
		return 10, ""
	end

	-- friend.class already contains the English class file (WARRIOR, MAGE, etc.)
	local classFile = friend.class

	if not classFile or classFile == "" or classFile == "Unknown" then
		return 9, "" -- Playing WoW but no class
	end

	if TANK_CLASSES[classFile] and HEALER_CLASSES[classFile] then
		return 0, classFile -- Hybrid (tank priority)
	elseif TANK_CLASSES[classFile] then
		return 0, classFile -- Pure tank
	elseif HEALER_CLASSES[classFile] then
		return 1, classFile -- Pure healer
	else
		return 2, classFile -- DPS
	end
end

local function CalculateRealmPriority(friend)
	local playerRealm = GetRealmName()
	local friendRealm = nil

	-- WoW-only friends
	if friend.type == "wow" and friend.name then
		friendRealm = friend.name:match("-(.+)$") or playerRealm
	end

	-- BNet friends playing WoW
	if friend.type == "bnet" and friend.gameAccountInfo then
		if friend.gameAccountInfo.clientProgram == "WoW" then
			friendRealm = friend.gameAccountInfo.realmName or friend.realmName
		end
	end

	if not friendRealm then
		return 2, "" -- No realm (offline/non-WoW)
	elseif friendRealm == playerRealm then
		return 0, friendRealm -- Same realm
	else
		return 1, friendRealm -- Other realm
	end
end

-- PERFY OPTIMIZATION: Numeric key extractors for pre-computation (called O(N) in BuildDisplayList)
-- Maps each sort mode to a function returning a numeric value where lower = higher priority
local sortNumericKey = {
	status = function(f)
		return f._sort_isOnline and (f._sort_status or 3) or (1000 + (f._sort_status or 3))
	end,
	name = function()
		return 0
	end,
	level = function(f)
		return -(f._sort_level or 0)
	end,
	zone = function(f)
		return f._sort_hasZone and 0 or (f._sort_isOnline and 1 or 2)
	end,
	activity = function(f)
		return -(f._sort_activity or 0)
	end,
	game = function(f)
		return f._sort_game or 999
	end,
	faction = function(f)
		return f._sort_faction or 3
	end,
	guild = function(f)
		return f._sort_guildPriority or 3
	end,
	class = function(f)
		return f._sort_classPriority or 10
	end,
	realm = function(f)
		return f._sort_realmPriority or 2
	end,
}

-- Update the friends list from WoW API
function FriendsList:InvalidateReopenRoster()
	self.pendingNoteIndex = nil
	self.rosterChanged = true
	self:CancelBNetSnapshotCheck()
end

do
	local rosterIndependentViews = { "RecruitAFriendFrame", "RaidFrame", "QuickJoinFrame" }

	function FriendsList:DeferRosterRefreshForOtherView()
		local frame, targetView = BetterFriendsFrame, BFL.openingFriendsWindowView
		for _, name in ipairs(rosterIndependentViews) do
			local view = frame and frame[name]
			if targetView == name or (view and view:IsVisible()) then
				self.rosterRefreshDeferred = true
				return true
			end
		end
		return false
	end
end

function FriendsList:MarkNeedsRenderOnShow()
	self:InvalidateReopenRoster()
	if needsRenderOnShow then
		return false
	end
	needsRenderOnShow = true
	return true
end

function FriendsList:DeferIncompleteBNetData(ignoreVisibility, canPublishIncompleteRoster)
	local attempts = self.bnetIncompleteRetryAttempts or 0
	local canRetry = attempts < 3
	if canPublishIncompleteRoster and not canRetry then
		return false
	end

	needsRenderOnShow = true
	isUpdatingFriendsList = false
	self.bnetIncompleteRetryAttempts = attempts + 1
	if canRetry then
		self:ScheduleRefresh("bnet-data-incomplete", 0.2, ignoreVisibility)
	end
	return true
end

local function CanRunChunkedFriendsListUpdate()
	return coroutine
		and coroutine.create
		and coroutine.resume
		and coroutine.status
		and coroutine.yield
		and C_Timer
		and C_Timer.After
end

function FriendsList:CancelRosterReserveRelease()
	local timer = self.rosterReserveTimer
	if timer then
		self.rosterReserveTimer = nil
		timer:Cancel()
	end
end

function FriendsList:DropRosterReserve()
	self:CancelRosterReserveRelease()
	local buffer = self.chunkedFriendsListBuffer
	if not buffer or buffer == self.friendsList then return end

	-- Other consumers can still own individual records or a Table snapshot.
	-- Dropping the reserve references lets those readers finish with intact data.
	self.chunkedFriendsListBuffer = nil
	if self.chunkedBNetIndexBuffer ~= self.bnetFriendsByIndex then
		self.chunkedBNetIndexBuffer = nil
	end

	-- A replaced provider can still hold the previous contacts through its rows.
	-- An in-place refresh can instead make this array the current display cache.
	local rows = self.inactiveDisplayBuildList
	if rows and rows ~= self.activeProviderDisplayList and rows ~= self.cachedDisplayList
		and not (self.tableRenderedDisplay and self.tableRenderedDisplay.list == rows) then
		self.inactiveDisplayBuildList = nil
	end
end

function FriendsList:ScheduleRosterReserveRelease()
	self:CancelRosterReserveRelease()
	local buffer = self.chunkedFriendsListBuffer
	if not buffer or buffer == self.friendsList or #buffer == 0 or self.settingsSample
		or not (BetterFriendsFrame and BetterFriendsFrame:IsShown() and C_Timer and C_Timer.NewTimer) then
		return
	end

	-- Keep the scratch tables for a burst of refreshes. Never capture the old
	-- records here or release a buffer while a suspended worker is using it.
	local timer
	self.rosterReserveTimer = C_Timer.NewTimer(ROSTER_RESERVE_SECONDS, function()
		if self.rosterReserveTimer ~= timer then return end
		self.rosterReserveTimer = nil
		if isUpdatingFriendsList or self.chunkedFriendsListUpdate or hasPendingUpdate
			or self.updateTimer or self.scheduledRefreshTimer or self.styleRefreshTimer
			or self.bnetSnapshotTimer or self.bnetSnapshotCheckActive or self.bnetZeroFallbackTimer
			or BFL.pendingUpdateTicker or BFL.callbackTicker then
			self:ScheduleRosterReserveRelease()
			return
		end
		self:DropRosterReserve()
	end)
	timer = self.rosterReserveTimer
end

function FriendsList:PublishMockRoster(records)
	-- A yielded native scan must not publish after Preview has taken over the list.
	if self.chunkedFriendsListUpdate then
		self.chunkedFriendsListUpdate, self.chunkedFriendsListIgnoreVisibility = nil, nil
		isUpdatingFriendsList, hasPendingUpdate = false, false
		self.pendingUpdateIgnoreVisibility = nil
	end
	self:InvalidateReopenRoster()

	local roster, index = {}, {}
	for position, friend in ipairs(records) do
		roster[position] = friend
		if friend.type == "bnet" and friend.index then index[friend.index] = friend end
	end
	self.friendsList, self.bnetFriendsByIndex = roster, index
	self.backgroundRoster, self.chunkedTableSnapshot = nil, nil
	self:DropRosterReserve()
	self.displayNameCache, self.formattedButtonText = nil, nil
	BFL.FriendsListVersion = (BFL.FriendsListVersion or 0) + 1
end

function FriendsList:ReleaseInactiveRoster()
	if isUpdatingFriendsList or self.chunkedFriendsListUpdate or (BetterFriendsFrame and BetterFriendsFrame:IsShown()) then
		return
	end
	self:DropRosterReserve()
end

local function ResumeChunkedFriendsListUpdate(self, updateThread, ignoreVisibility, snapshotPublished)
	if self.chunkedFriendsListUpdate ~= updateThread then
		return
	end
	if not snapshotPublished and not ignoreVisibility and not self.pendingUpdateIgnoreVisibility
		and not (BetterFriendsFrame and BetterFriendsFrame:IsShown()) then
		self.chunkedFriendsListUpdate = nil
		self.chunkedFriendsListIgnoreVisibility = nil
		isUpdatingFriendsList = false
		self:ClearPendingUpdate()
		needsRenderOnShow = true
		self:ReleaseInactiveRoster()
		return
	end

	local ok, publishedOrError = coroutine.resume(updateThread)
	if not ok then
		self.chunkedFriendsListUpdate = nil
		self.chunkedFriendsListIgnoreVisibility = nil
		isUpdatingFriendsList = false
		error(publishedOrError, 0)
	end

	if coroutine.status(updateThread) == "dead" then
		self.chunkedFriendsListUpdate = nil
		self.chunkedFriendsListIgnoreVisibility = nil
		self:ReleaseInactiveRoster()
		return
	end

	C_Timer.After(0, function()
		ResumeChunkedFriendsListUpdate(self, updateThread, ignoreVisibility, publishedOrError)
	end)
end

function FriendsList:StartChunkedFriendsListUpdate(ignoreVisibility)
	if self.chunkedFriendsListUpdate then
		if isUpdatingFriendsList then
			hasPendingUpdate = true
			self.pendingUpdateIgnoreVisibility = self.pendingUpdateIgnoreVisibility or ignoreVisibility == true
		else
			-- Both requests precede the first API read and share the queued scan.
			self.chunkedFriendsListIgnoreVisibility = self.chunkedFriendsListIgnoreVisibility or ignoreVisibility == true
		end
		return
	end
	self.chunkedFriendsListIgnoreVisibility = ignoreVisibility == true
	local updateThread = coroutine.create(function()
		self:UpdateFriendsList(self.chunkedFriendsListIgnoreVisibility, true)
	end)
	self.chunkedFriendsListUpdate = updateThread
	C_Timer.After(0, function()
		ResumeChunkedFriendsListUpdate(self, updateThread, self.chunkedFriendsListIgnoreVisibility)
	end)
end

local function GetChunkedFriendsListUpdateMaxBatchSize(friendCount)
	if friendCount > EXTREME_BNET_FRIEND_LIST_THRESHOLD then
		return EXTREME_FRIENDS_LIST_MAX_BATCH_SIZE
	elseif friendCount > VERY_LARGE_BNET_FRIEND_LIST_THRESHOLD then
		return VERY_LARGE_FRIENDS_LIST_MAX_BATCH_SIZE
	end
	return LARGE_FRIENDS_LIST_MAX_BATCH_SIZE
end

function FriendsList:GetChunkedFriendsListUpdateMaxBatchSize(friendCount)
	return GetChunkedFriendsListUpdateMaxBatchSize(friendCount or 0)
end

local function ResetChunkedFriendsListUpdateBudget(updateBudget)
	updateBudget.processedCount = 0
	updateBudget.batchStartedAt = GetFriendsListProfileTime and GetFriendsListProfileTime() or nil
end

local function CreateChunkedFriendsListUpdateBudget(friendCount)
	local updateBudget = {
		maxBatchSize = GetChunkedFriendsListUpdateMaxBatchSize(friendCount),
	}
	ResetChunkedFriendsListUpdateBudget(updateBudget)
	return updateBudget
end

local function YieldChunkedFriendsListUpdate(isChunkedUpdate, updateBudget)
	if not isChunkedUpdate or not updateBudget then
		return
	end

	updateBudget.processedCount = updateBudget.processedCount + 1
	local countBudgetReached = updateBudget.processedCount >= updateBudget.maxBatchSize
	local timeBudgetReached = updateBudget.batchStartedAt
		and GetFriendsListProfileTime
		and GetFriendsListProfileTime() - updateBudget.batchStartedAt >= FRIENDS_LIST_UPDATE_TIME_BUDGET_MS
	if not countBudgetReached and not timeBudgetReached then
		return
	end

	coroutine.yield()
	ResetChunkedFriendsListUpdateBudget(updateBudget)
end

local function YieldChunkedFriendsListUpdatePhase(isChunkedUpdate, updateBudget, forceYield)
	if not isChunkedUpdate or (not forceYield and updateBudget and updateBudget.processedCount == 0) then
		return
	end
	coroutine.yield()
	ResetChunkedFriendsListUpdateBudget(updateBudget)
end

-- Snapshot records are in API collection order, even when the displayed roster is sorted.
function FriendsList:CanReuseTableSnapshot(snapshot)
	local tableView = BFL:GetModule("TableView")
	return snapshot and tableView and tableView:IsActive() and self.bnetFriendTagSnapshotComplete ~= false
		and snapshot.roster == self.friendsList and snapshot.version == BFL.FriendsListVersion
		and snapshot.settingsVersion == BFL.SettingsVersion and snapshot.settingsCache == self.settingsCache
		and snapshot.registryVersion == BFL.FilterSortRegistryVersion and snapshot.locale == BFL.ConfiguredLocale
		and snapshot.sortMode == self.sortMode and snapshot.secondarySort == self.secondarySort
		and snapshot.tertiarySort == self:GetActiveTertiarySortMode()
		and snapshot.streamerMode == (BetterFriendlistDB and BetterFriendlistDB.streamerModeActive == true)
		-- An invite can change identity without changing the number of invites.
		and not (BFL.MockFriendInvites and BFL.MockFriendInvites.enabled)
		and (not BNGetNumFriendInvites or BNGetNumFriendInvites() == 0)
end

function FriendsList:GetReopenInviteState()
	if InCombatLockdown and InCombatLockdown() then return nil end
	local gameMode
	if C_GameRules and C_GameRules.GetActiveGameMode then
		local ok, mode = pcall(C_GameRules.GetActiveGameMode)
		if not ok or BFL:IsSecret(mode) or type(mode) ~= "number" then return nil end
		gameMode = mode
	end
	if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
		local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
		if not ok or BFL:IsSecret(locked) or locked ~= false then return nil end
	end
	if C_QuestSession and C_QuestSession.Exists then
		local ok, active = pcall(C_QuestSession.Exists)
		if not ok or BFL:IsSecret(active) or type(active) ~= "boolean" then return nil end
		if active then return "quest-session", gameMode end
	end
	if C_PartyInfo and C_PartyInfo.CanFormCrossFactionParties then
		local ok, allowed = pcall(C_PartyInfo.CanFormCrossFactionParties)
		if not ok or BFL:IsSecret(allowed) or type(allowed) ~= "boolean" then return nil end
		if not allowed then return "same-faction", gameMode end
	end
	return "cross-faction", gameMode
end

-- Group and tag order are applied when arranging display rows. Advance the
-- completed roster only across a single known display-only settings write.
function FriendsList:PreserveRosterForDisplaySettings(previousVersion)
	local snapshot = self.reopenRoster
	if type(previousVersion) == "number" and BFL.SettingsVersion == previousVersion + 1
		and snapshot and snapshot.completedAt and snapshot.settingsVersion == previousVersion
	then
		snapshot.settingsVersion = BFL.SettingsVersion
	end
end

function FriendsList:CanReuseRosterOnOpen()
	if self.bnetSnapshotCheckActive then return false end
	if self.bnetSnapshotTimer and not self:FlushBNetSnapshotCheck() then return false end
	return self:IsRosterCurrentForReuse()
end

function FriendsList:IsRosterCurrentForReuse(verifyBackground)
	local snapshot = self.reopenRoster
	if not snapshot or not snapshot.completedAt or self.rosterChanged or isUpdatingFriendsList or hasPendingUpdate
		or self.chunkedFriendsListUpdate or self.updateTimer
		or (self.scheduledRefreshTimer and not self.scheduledRefreshRenderOnly)
		or BFL.pendingUpdateTicker or BFL.callbackTicker or self.bnetZeroFallbackTimer
		or self.bnetFriendTagSnapshotComplete == false
		or snapshot.rosterVersion ~= BFL.FriendsListVersion or snapshot.settingsVersion ~= BFL.SettingsVersion
		or snapshot.registryVersion ~= BFL.FilterSortRegistryVersion or snapshot.locale ~= BFL.ConfiguredLocale
		or snapshot.streamerMode ~= (BetterFriendlistDB and BetterFriendlistDB.streamerModeActive == true)
		-- The roster API has no revision token. Reuse applies to brief reopenings.
		or (not verifyBackground and (self.backgroundRoster or GetTime() - snapshot.completedAt > ROSTER_REOPEN_SECONDS))
		or not (BNConnected and BNGetNumFriends and BNGetNumFriendInvites and BFL.GetNumWoWFriends)
		or (BFL.IsBattleNetFriendsListEnabled and not BFL.IsBattleNetFriendsListEnabled())
		or (BFL.MockFriendInvites and BFL.MockFriendInvites.enabled)
	then return false end
	local preview = BFL:GetModule("PreviewMode")
	if preview and preview.IsComponentEnabled and preview:IsComponentEnabled("friends") then return false end
	local connected, invites = BNConnected(), BNGetNumFriendInvites()
	if BFL:IsSecret(connected) or connected ~= true or BFL:IsSecret(invites) or invites ~= 0 then return false end
	local inviteState, gameMode = self:GetReopenInviteState()
	if inviteState ~= snapshot.inviteState or gameMode ~= snapshot.gameMode then return false end
	local total, online, favorites = BNGetNumFriends()
	local wowCount, faction = BFL.GetNumWoWFriends(), UnitFactionGroup("player")
	return not (BFL:IsSecret(total) or BFL:IsSecret(online) or BFL:IsSecret(favorites)
		or BFL:IsSecret(wowCount) or BFL:IsSecret(faction))
		and total == snapshot.bnetCount and online == snapshot.bnetOnline
		and favorites == snapshot.bnetFavorites and wowCount == self.wowFriendCount and faction == snapshot.faction
end

function FriendsList:RenderReusedRoster()
	self.rosterRefreshDeferred = nil
	self:UpdateSettingsCache()
	self:SyncGroups()
	self:RenderDisplay()
	self:UpdateSendMessageButton()
end

function FriendsList:ResumeDeferredRosterRefresh()
	if not self.rosterRefreshDeferred then return false end
	local frame = BetterFriendsFrame
	if not (frame and frame:IsShown() and frame.ScrollFrame and frame.ScrollFrame:IsShown())
		or self:DeferRosterRefreshForOtherView()
	then
		return false
	end
	if self:CanReuseRosterOnOpen() then
		self:RenderReusedRoster()
	else
		self:UpdateFriendsList()
	end
	return true
end

function FriendsList:AreTableSnapshotRecordsEqual(current, previous, depth)
	if not self:IsReadableInviteRecord(current) or not self:IsReadableInviteRecord(previous) then return false end

	if self:IsCompactGameAccount(current) then
		if not self:IsCompactGameAccount(previous) or #current ~= #previous then return false end
		for slot = 1, #current do
			if current[slot] ~= previous[slot] then return false end
		end
		return true
	end

	local fields = 0
	for key, value in pairs(current) do
		if BFL:IsSecret(key) or BFL:IsSecret(value) then return false end
		local old = previous[key]
		if BFL:IsSecret(old) then return false end
		if type(value) == "table" then
			if depth == 3 or not self:AreTableSnapshotRecordsEqual(value, old, depth + 1) then return false end
		elseif value ~= old then
			return false
		end
		fields = fields + 1
	end
	for key in pairs(previous) do
		if BFL:IsSecret(key) then return false end
		-- The published friend also owns derived display, search and sort data.
		if depth ~= 0 or type(key) ~= "string" or (key ~= "displayName" and key:sub(1, 1) ~= "_") then
			fields = fields - 1
		end
	end
	return fields == 0
end

function FriendsList:FinishRosterRefresh(ignoreVisibility)
	if ignoreVisibility or (BetterFriendsFrame and BetterFriendsFrame:IsShown()) then
		self:UpdateSendMessageButton()
	end
	isUpdatingFriendsList = false
	local snapshot = self.reopenRoster
	if snapshot and snapshot.readable and not self.rosterChanged and not hasPendingUpdate then
		snapshot.rosterVersion = BFL.FriendsListVersion
		snapshot.completedAt = GetTime()
		-- Only a fully published, readable scan supersedes a pending data retry.
		if self.scheduledIncompleteOnly and not self.bnetRosterIncomplete and not self.updateTimer
			and self.bnetIncompleteRetryAttempts == 0 and self.bnetFriendTagSnapshotComplete ~= false
			and snapshot.settingsVersion == BFL.SettingsVersion and snapshot.registryVersion == BFL.FilterSortRegistryVersion
			and snapshot.locale == BFL.ConfiguredLocale then
			self:CancelScheduledRefresh()
		end
	end

	-- A request received after collection starts can include data already read.
	if hasPendingUpdate then
		local pendingIgnoreVisibility = ignoreVisibility or self.pendingUpdateIgnoreVisibility
		self:ClearPendingUpdate()
		self:ScheduleRefresh("pending-update", 0.05, pendingIgnoreVisibility)
	end
end

local function PrepareRosterSortKeys(self, friendsList, tableSnapshot, isChunkedUpdate, updateBudget)
	local primarySort = self.sortMode or "status"
	local secondarySort = self.secondarySort or "name"
	local privacy = BFL.StreamerMode
	local nativeMask = privacy and (privacy.maskBattleTag or privacy.maskRealID)

	local needGame = (primarySort == "game" or secondarySort == "game")
	local needFaction = (primarySort == "faction" or secondarySort == "faction")
	local needGuild = (primarySort == "guild" or secondarySort == "guild")
	local needClass = (primarySort == "class" or secondarySort == "class")
	local needRealm = (primarySort == "realm" or secondarySort == "realm")
	local needZone = (primarySort == "zone" or secondarySort == "zone")

	-- Select numeric key extractors once per roster, before comparing any rows.
	local primaryKeyFn = sortNumericKey[primarySort] or sortNumericKey.status
	local secondaryKeyFn = sortNumericKey[secondarySort] or sortNumericKey.name
	local bnetFriendsByIndex = (not self.backgroundRoster and self.bnetFriendsByIndex) or {}
	if isChunkedUpdate then
		bnetFriendsByIndex = self.chunkedBNetIndexBuffer or {}
		self.chunkedBNetIndexBuffer = bnetFriendsByIndex
	end
	wipe(bnetFriendsByIndex)

	for index, friend in ipairs(friendsList) do
		if tableSnapshot then tableSnapshot.records[index] = friend end
		if friend.type == "bnet" and friend.index then
			bnetFriendsByIndex[friend.index] = friend
		end

		friend._sort_status = CalculateStatusPriority(friend)

		-- Share the displayed name with the renderer; Battle.net sorting uses the short BattleTag.
		local displayName = self:GetDisplayName(friend, false) or "Unknown"
		friend.displayName = displayName

		local sortLabel = nativeMask and friend.type == "bnet" and self:GetDisplayName(friend, false, nil, true) or displayName
		local nameForSort = (friend.type == "bnet" and friend.battleTag) and friend.battleTag:match("([^#]+)")
			or sortLabel
		friend._sort_name = GetLocaleSortKey(nameForSort)
		friend._sort_displayName = GetLocaleSortKey(sortLabel)
		friend._sort_level = friend.level or 0
		friend._sort_accountCount = friend.numGameAccounts or 0

		if needGame then
			friend._sort_game = CalculateGamePriority(friend)
		else
			friend._sort_game = nil
		end

		if needFaction then
			friend._sort_faction = CalculateFactionPriority(friend)
		else
			friend._sort_faction = nil
		end

		if needGuild then
			local gp, gName = CalculateGuildPriority(friend)
			friend._sort_guildPriority = gp
			friend._sort_guildName = GetLocaleSortKey(gName)
		else
			friend._sort_guildPriority = nil
			friend._sort_guildName = nil
		end

		if needClass then
			local cp, cName = CalculateClassPriority(friend)
			friend._sort_classPriority = cp
			friend._sort_className = GetLocaleSortKey(cName)
		else
			friend._sort_classPriority = nil
			friend._sort_className = nil
		end

		if needRealm then
			local rp, rName = CalculateRealmPriority(friend)
			friend._sort_realmPriority = rp
			friend._sort_realmName = GetLocaleSortKey(rName)
		else
			friend._sort_realmPriority = nil
			friend._sort_realmName = nil
		end

		local isOnline = ((friend.type == "bnet" and friend.connected) or (friend.type == "wow" and friend.connected))
		friend._sort_isOnline = isOnline

		if needZone then
			local zoneName = (friend.areaName or friend.area or "")
			local hasZone = isOnline and zoneName ~= ""
			friend._sort_hasZone = hasZone
			friend._sort_zoneName = GetLocaleSortKey(zoneName)
		else
			friend._sort_hasZone = nil
			friend._sort_zoneName = nil
		end

		friend._sort_activity = friend.lastOnlineTime or 0

		friend._sort_primaryNumeric = primaryKeyFn(friend)
		friend._sort_secondaryNumeric = secondaryKeyFn(friend)
		YieldChunkedFriendsListUpdate(isChunkedUpdate, updateBudget)
	end
	return bnetFriendsByIndex
end

local function PublishRosterSnapshot(self, friendsList, bnetFriendsByIndex, tableSnapshot, numWoWFriends, ignoreVisibility, isChunkedUpdate, updateBudget, bnetRosterIncomplete)
	local rebuildingProjection = self.backgroundRoster ~= nil
	-- Keep the previous roster and index together until the next snapshot can
	-- be published. A hidden frame can discard any earlier slice safely.
	YieldChunkedFriendsListUpdatePhase(isChunkedUpdate, updateBudget, false)
	if isChunkedUpdate then
		self.chunkedFriendsListBuffer, self.friendsList = self.friendsList, friendsList
		self.chunkedBNetIndexBuffer = not self.backgroundRoster and self.bnetFriendsByIndex or nil
	end
	self.backgroundRoster = nil
	self.bnetFriendsByIndex = bnetFriendsByIndex
	self.bnetRosterIncomplete = bnetRosterIncomplete
	self:ApplyFilters()
	self:ApplySort()
	if isChunkedUpdate and (not rebuildingProjection or not GetFriendsListProfileTime
		or GetFriendsListProfileTime() - updateBudget.batchStartedAt >= FRIENDS_LIST_UPDATE_TIME_BUDGET_MS) then
		coroutine.yield(true)
	end

	-- A published roster and its indexes share one version. Renderers keep the previous version until this point.
	BFL.FriendsListVersion = (BFL.FriendsListVersion or 0) + 1
	if tableSnapshot then tableSnapshot.version = BFL.FriendsListVersion end
	self.chunkedTableSnapshot = tableSnapshot or nil
	self.wowFriendCount = numWoWFriends
	self:RenderDisplay(ignoreVisibility)
	self:FinishRosterRefresh(ignoreVisibility)
	if isChunkedUpdate then self:ScheduleRosterReserveRelease() end
end

function FriendsList:UpdateFriendsList(ignoreVisibility, isChunkedUpdate)
	if not ignoreVisibility and not isChunkedUpdate and self:DeferRosterRefreshForOtherView() then return end
	-- If the frame is hidden, we don't need to fetch data or rebuild the list.
	-- Just mark it as dirty so it updates when shown.
	if (not BetterFriendsFrame or not BetterFriendsFrame:IsShown()) and not ignoreVisibility then
		self:InvalidateReopenRoster()
		needsRenderOnShow = true
		return
	end

	self.rosterRefreshDeferred = nil
	-- Prevent concurrent updates and merge requests into a worker that has yet to start.
	if not isChunkedUpdate and self.chunkedFriendsListUpdate then
		self:StartChunkedFriendsListUpdate(ignoreVisibility)
		return
	end
	if isUpdatingFriendsList then
		hasPendingUpdate = true
		self.pendingUpdateIgnoreVisibility = self.pendingUpdateIgnoreVisibility or ignoreVisibility == true
		return
	end

	isUpdatingFriendsList = true
	self:CancelBNetSnapshotCheck()
	self.rosterChanged = false
	local reopenRoster = self.reopenRoster or {}
	self.reopenRoster = reopenRoster
	reopenRoster.completedAt, reopenRoster.readable = nil, false
	reopenRoster.settingsVersion, reopenRoster.registryVersion = BFL.SettingsVersion, BFL.FilterSortRegistryVersion
	reopenRoster.locale = BFL.ConfiguredLocale
	reopenRoster.streamerMode = BetterFriendlistDB and BetterFriendlistDB.streamerModeActive == true
	local updateBudget = isChunkedUpdate and CreateChunkedFriendsListUpdateBudget(0) or nil
	local rebuildingProjection = self.backgroundRoster ~= nil

	-- Update settings cache before processing
	self:UpdateSettingsCache()

	-- A chunked collection writes into a separate roster until publication. Its worker may yield without exposing partial data.
	local friendsList = self.friendsList
	if isChunkedUpdate then
		friendsList = self.chunkedFriendsListBuffer or {}
		self.chunkedFriendsListBuffer = friendsList
	end
	local tableView = isChunkedUpdate and BFL.HasModernScrollBox and BFL:GetModule("TableView")
	local tableSnapshot = tableView and tableView:IsActive() and not self.settingsSample and {
		records = {}, roster = friendsList, settingsVersion = BFL.SettingsVersion, settingsCache = self.settingsCache,
		registryVersion = BFL.FilterSortRegistryVersion, locale = BFL.ConfiguredLocale,
		sortMode = self.sortMode, secondarySort = self.secondarySort, tertiarySort = self:GetActiveTertiarySortMode(),
		streamerMode = BetterFriendlistDB and BetterFriendlistDB.streamerModeActive == true,
	}
	local previousSnapshot = self.chunkedTableSnapshot
	local snapshotUnchanged = tableSnapshot and self:CanReuseTableSnapshot(previousSnapshot)
	local listIndex = 0
	local tagChips = self.tagChips or BFL:GetModule("TagChips")

	local function GetNextFriendObject()
		listIndex = listIndex + 1
		local f = friendsList[listIndex]
		if not f then
			f = {}
			friendsList[listIndex] = f
		else
			-- A recycled roster table can describe a different friend or changed
			-- account. Its display caches have the same lifetime as the old data.
			if self.formattedButtonText then self.formattedButtonText[f] = nil end
			if tagChips and tagChips.transientRowDataByFriend then tagChips.transientRowDataByFriend[f] = nil end
			wipe(f)
		end
		return f
	end

	-- Sync groups first
	self:SyncGroups()

	-- Collect Battle.net friends first. Classic may have no Battle.net provider.
	local bnetFriends = BNGetNumFriends and C_BattleNet
		and C_BattleNet.GetFriendNumGameAccounts
		and C_BattleNet.GetFriendAccountInfo
		and (not BFL.IsBattleNetFriendsListEnabled or BFL.IsBattleNetFriendsListEnabled())
		or nil
	local bnetRosterIncomplete = false
	if bnetFriends then
		local numBNetTotal, numBNetOnline, numBNetFavorite = BNGetNumFriends()
		if BFL:IsSecret(numBNetTotal) or type(numBNetTotal) ~= "number" or numBNetTotal < 0
			or numBNetTotal >= math.huge or numBNetTotal % 1 ~= 0 then
			self:DeferIncompleteBNetData(ignoreVisibility)
			return
		end
		if updateBudget then
			updateBudget.maxBatchSize = GetChunkedFriendsListUpdateMaxBatchSize(numBNetTotal)
			if rebuildingProjection and GetFriendsListProfileTime and numBNetTotal <= VERY_LARGE_BNET_FRIEND_LIST_THRESHOLD then
				-- While restoring a released view, let the frame time budget
				-- take precedence over the normal item cap on moderately sized lists.
				updateBudget.maxBatchSize = LARGE_BNET_FRIEND_LIST_THRESHOLD
			end
		end
		if
			not isChunkedUpdate
			and numBNetTotal > LARGE_BNET_FRIEND_LIST_THRESHOLD
			and CanRunChunkedFriendsListUpdate()
		then
			isUpdatingFriendsList = false
			self:StartChunkedFriendsListUpdate(ignoreVisibility)
			return
		end
		reopenRoster.bnetCount, reopenRoster.bnetOnline, reopenRoster.bnetFavorites = numBNetTotal, numBNetOnline, numBNetFavorite
		reopenRoster.inviteState, reopenRoster.gameMode = self:GetReopenInviteState()
		reopenRoster.faction = self.playerFaction
		local connected = BNConnected and BNConnected()
		reopenRoster.readable = not (BFL:IsSecret(connected) or BFL:IsSecret(numBNetOnline) or BFL:IsSecret(numBNetFavorite)
			or BFL:IsSecret(reopenRoster.faction)) and connected == true and numBNetTotal > 0
			and type(numBNetOnline) == "number" and type(numBNetFavorite) == "number"
			and reopenRoster.inviteState ~= nil
		local friendTagsEnabled = BFL.AreBattleNetFriendTagsEnabled and BFL.AreBattleNetFriendTagsEnabled()
		local titleFriendCustomNamesEnabled = BFL.AreTitleFriendCustomNamesEnabled
			and BFL.AreTitleFriendCustomNamesEnabled()

		-- The count can briefly be zero while Battle.net data loads at login.
		if not self.bnetDataReady and numBNetTotal == 0 then
			if not self.bnetZeroFallbackTimer then
				self.bnetZeroFallbackTimer = C_Timer.NewTimer(1.0, function()
					self.bnetZeroFallbackTimer = nil
					if not self.bnetDataReady then
						self.bnetDataReady = true
						self:UpdateFriendsList()
					end
				end)
			end
			isUpdatingFriendsList = false
			return
		end

		-- This scan covers status requests queued before the first read. Later
		-- events must be free to request another scan for already-read contacts.
		self:CancelStatusUpdate()

		-- Keep the last complete display during a gap. On startup or after the
		-- display has been released, show available rows after the retries.
		local hasCompleteDisplay = #self.friendsList > 0 and not self.bnetRosterIncomplete
		local bnetAccountInfos = {}
		for i = 1, numBNetTotal do
			local accountInfo = BFL.GetBNetFriendInfo and BFL.GetBNetFriendInfo(i)
			if not self:IsReadableInviteRecord(accountInfo) then
				local canPublishIncompleteRoster = not hasCompleteDisplay
					and not BFL:IsSecret(accountInfo) and accountInfo == nil
				if self:DeferIncompleteBNetData(ignoreVisibility, canPublishIncompleteRoster) then
					return
				end
				bnetRosterIncomplete = true
				reopenRoster.readable = false
			else
				if not self.bnetDataReady then
					if not IsBNetFriendIdentityReady(accountInfo) then
						self:DeferIncompleteBNetData(ignoreVisibility)
						return
					end
					self.bnetDataReady = true
					if self.bnetZeroFallbackTimer then
						self.bnetZeroFallbackTimer:Cancel()
						self.bnetZeroFallbackTimer = nil
					end
				end
				if reopenRoster.readable then
					local id = accountInfo.bnetAccountID
					reopenRoster.readable = not BFL:IsSecret(id) and type(id) == "number" and id > 0
						and IsBNetFriendIdentityReady(accountInfo)
				end
				bnetAccountInfos[i] = accountInfo
			end
			YieldChunkedFriendsListUpdate(isChunkedUpdate, updateBudget)
		end
		if bnetRosterIncomplete and not next(bnetAccountInfos) then
			self:DeferIncompleteBNetData(ignoreVisibility)
			return
		end
		if not bnetRosterIncomplete then
			self.bnetIncompleteRetryAttempts = 0
			local DB = GetDB()
			if DB and DB.RefreshTitleFriendGroupKeys then DB:RefreshTitleFriendGroupKeys(bnetAccountInfos) end
		end
		local previousFriendTagMasks = self.bnetFriendTagMasksByAccount
		local nextFriendTagMasks
		if not bnetRosterIncomplete then
			nextFriendTagMasks = self.nextBNetFriendTagMasksByAccount or {}
			wipe(nextFriendTagMasks)
		end
		local friendTagSnapshotComplete = not bnetRosterIncomplete
		local needsInviteRefresh = false
		local FriendTags = friendTagsEnabled and BFL:GetModule("FriendTags") or nil
		local KnownCharacters = BFL:GetModule("KnownCharacters")
		local keepRace = KnownCharacters and KnownCharacters:IsObservingBattleNet()
		local compactAccounts = {}

		for i = 1, numBNetTotal do
			local accountInfo = bnetAccountInfos[i]
			if accountInfo then
				local friend = GetNextFriendObject()

				friend.type = "bnet"
				friend.index = i
				friend.bnetAccountID = accountInfo.bnetAccountID
				-- Follow Blizzard's BNet_GetBNetAccountName pattern:
				-- accountName is a kString (|Kq..|k). Store nil if empty or "???" so display fallback triggers.
				-- On 12.0.0+, accountName could theoretically be a secret value. Guard comparisons.
				friend.accountName = GetSafeBNetAccountName(accountInfo)
				friend.battleTag = self:GetReadableInviteField(accountInfo, "battleTag")

				-- PHASE 9.6: Cache UID (Hot Path)
				-- CRITICAL: Check for non-empty string, not just truthy value
				local titleUID = BFL.IsForever and BFL.FriendNotes.GetTitleFriendUID(accountInfo)
				if titleUID then
					friend.uid = titleUID
				elseif friend.battleTag and friend.battleTag ~= "" then
					friend.uid = "bnet_" .. friend.battleTag
				else
					friend.uid = "bnet_" .. (accountInfo.bnetAccountID or "unknown")
				end

				friend.connected = accountInfo.gameAccountInfo and accountInfo.gameAccountInfo.isOnline or false
				friend.rawNote = accountInfo.note
				friend.bflFriendAction = BFL.FriendActions.CaptureBNetAccount(accountInfo) or false
				if friend.connected and not friend.bflFriendAction and not BFL.IsTitleFriend(accountInfo) then
					needsInviteRefresh = true
				end
				friend.note = BFL.FriendNotes.GetBNetDisplayNote(accountInfo)
				friend.customMessage = accountInfo.customMessage
				friend.customMessageTime = accountInfo.customMessageTime
				local isFavoriteByOrder = numBNetFavorite and i <= numBNetFavorite
				friend.isFavorite = accountInfo.isFavorite or isFavoriteByOrder or false
				friend.friendLevel = accountInfo.friendLevel
				if titleFriendCustomNamesEnabled and BFL.IsTitleFriend and BFL.IsTitleFriend(accountInfo) then
					local customName = BFL.GetCustomTitleFriendName
						and BFL.GetCustomTitleFriendName(accountInfo.bnetAccountID)
					if not BFL:IsSecret(customName) and customName and customName ~= "" then
						friend.titleCustomName = customName
					end
				end
				local friendTagMask = 0
				if friendTagsEnabled then
					friend.friendTags, friendTagMask = CopyFriendTags(accountInfo.friendTags)
				end
				friend.friendTagsMask = friendTagMask
				local friendTagAssignmentChanged = false

				local friendTagSnapshotKey = accountInfo.bnetAccountID
				local friendTagSnapshotKeyUsable = friendTagSnapshotKey ~= nil
					and not BFL:IsSecret(friendTagSnapshotKey)
				if not friendTagSnapshotKeyUsable then
					friendTagSnapshotKey = accountInfo.battleTag
					friendTagSnapshotKeyUsable = friendTagSnapshotKey ~= nil
						and friendTagSnapshotKey ~= ""
						and not BFL:IsSecret(friendTagSnapshotKey)
				end
				if
					friendTagMask == nil
					or not friendTagSnapshotKeyUsable
				then
					friendTagSnapshotComplete = false
				elseif nextFriendTagMasks then
					nextFriendTagMasks[friendTagSnapshotKey] = friendTagMask
					local previousMask = previousFriendTagMasks and previousFriendTagMasks[friendTagSnapshotKey]
					friendTagAssignmentChanged = friendTagsEnabled
						and previousMask ~= nil
						and previousMask ~= friendTagMask
				end
				friend.gameAccountInfo = accountInfo.gameAccountInfo
				friend.lastOnlineTime = accountInfo.lastOnlineTime
				friend.isAFK = accountInfo.isAFK
				friend.isDND = accountInfo.isDND

				-- If they're playing WoW, get game info (EXACT COPY OF OLD LOGIC)
				if accountInfo.gameAccountInfo and accountInfo.gameAccountInfo.isOnline then
					local gameInfo = accountInfo.gameAccountInfo
					if gameInfo.clientProgram == "WoW" then
						-- DEBUG: Log raw data for analysis
						if BFL.DebugPrint then
							-- BFL:DebugPrint(string.format("BNet Friend: %s (Prog: %s, Proj: %s, Class: %s, Area: %s, Rich: %s)",
							-- 	tostring(gameInfo.characterName),
							-- 	tostring(gameInfo.clientProgram),
							-- 	tostring(gameInfo.wowProjectID),
							-- 	tostring(gameInfo.className),
							-- 	tostring(gameInfo.areaName),
							-- 	tostring(gameInfo.richPresence)
							-- ))
						end

						friend.characterName = gameInfo.characterName
						friend.className = gameInfo.className
						friend.classID = gameInfo.classID -- 11.2.7+: Store classID for optimized class color lookup
						friend.classFilename = gameInfo.classFilename
						-- friend.richPresence = gameInfo.richPresence -- REVERTED: Caused issues with zone display
						friend.level = gameInfo.characterLevel
						friend.areaName, friend.realmName = BFL.Compat.GetBNetWoWAreaAndRealm(gameInfo)
						friend.factionName = gameInfo.factionName
						friend.timerunningSeasonID = gameInfo.timerunningSeasonID

						if gameInfo.timerunningSeasonID then
							friend.timerunningSeasonID = gameInfo.timerunningSeasonID
						end
					elseif gameInfo.clientProgram == "BSAp" then
						friend.gameName = BFL.L.STATUS_MOBILE
					elseif gameInfo.clientProgram == "App" then
						friend.gameName = BFL.L.STATUS_IN_APP
					else
						-- Non-WoW games (Overwatch, Diablo, Hearthstone, etc.): Use richPresence
						-- for info text, matching Blizzard's behavior (e.g., "Competitive: In Game")
						local richPresence = gameInfo.richPresence
						if richPresence and richPresence ~= "" then
							friend.gameName = richPresence
						else
							friend.gameName = gameInfo.clientProgram or BFL.L.UNKNOWN_GAME
						end
					end
				end

				-- PHASE 4 OPTIMIZATION: Pre-calculate Invite Status
				-- Data, menus and dispatch share the same per-account eligibility.
				friend.canInvite = false
				friend.inviteAtlas = nil
				friend.inviteRestriction = nil
				local observedIndexedAccounts
				if friend.connected then
					local numGameAccounts = C_BattleNet.GetFriendNumGameAccounts(i)
					if (BFL.IsSecret and BFL:IsSecret(numGameAccounts)) or type(numGameAccounts) ~= "number"
						or numGameAccounts < 0 or numGameAccounts >= math.huge or numGameAccounts % 1 ~= 0 then
						numGameAccounts = 0
						reopenRoster.readable = false
					end
					friend.numGameAccounts = numGameAccounts
					friend.totalGameAccounts = numGameAccounts
					local gameAccounts = numGameAccounts > 1 and {} or nil
					local observeIndexed = gameAccounts and KnownCharacters and KnownCharacters:BeginIndexedObservation(accountInfo, i)
					local invitableAccounts
					local restriction, missingAccount, hasCharacter
					local playerFactionGroup = UnitFactionGroup("player")
					local playerRealmID = (GetNativeRealmID and GetNativeRealmID()) or (GetRealmID and GetRealmID())
					for k = 1, numGameAccounts do
						local gameAccountInfo = C_BattleNet.GetFriendGameAccountInfo(i, k)
						if self:IsReadableInviteRecord(gameAccountInfo) then
							local client = self:GetReadableInviteField(gameAccountInfo, "clientProgram")
							if gameAccounts and client and client ~= BNET_CLIENT_APP and client ~= "CLNT" and client ~= "BSAp" then
								gameAccounts[#gameAccounts + 1] = gameAccountInfo
							end
							local accountRestriction = self:GetGameAccountInviteRestriction(gameAccountInfo, playerFactionGroup, playerRealmID)
							if friend.bflFriendAction == false and accountRestriction == INVITE_RESTRICTION_NONE then
								accountRestriction = INVITE_RESTRICTION_INFO
							end
							if accountRestriction == INVITE_RESTRICTION_INFO then reopenRoster.readable = false end
							gameAccountInfo.bflRestriction = accountRestriction
							gameAccountInfo.bflIsInvitable = accountRestriction == INVITE_RESTRICTION_NONE
							if accountRestriction == INVITE_RESTRICTION_NONE then
								invitableAccounts = invitableAccounts or {}
								invitableAccounts[#invitableAccounts + 1] = gameAccountInfo
								local guid = gameAccountInfo.playerGuid
								if type(guid) == "string" and guid ~= "" then hasCharacter = true end
							end
							if not restriction or accountRestriction > restriction then restriction = accountRestriction end
						else
							reopenRoster.readable = false
							missingAccount = true
						end
					end
					if observeIndexed then observedIndexedAccounts = observeIndexed(gameAccounts) end
					friend.gameAccounts = gameAccounts
					friend.invitableAccounts = invitableAccounts
					friend.numInvitableAccounts = invitableAccounts and #invitableAccounts or 0
					if gameAccounts then friend.numGameAccounts = #gameAccounts end
					if invitableAccounts then restriction = INVITE_RESTRICTION_NONE end
					-- Retail can send one unambiguous account-only invite. Never
					-- enable the button when the click would have to guess.
					if missingAccount then needsInviteRefresh = true end
					if BFL.IsRetail and not BFL.IsForever and not hasCharacter and friend.numInvitableAccounts > 0
						and (missingAccount or friend.numInvitableAccounts > 1) then
						restriction = INVITE_RESTRICTION_INFO
						needsInviteRefresh = true
					end
					friend.inviteRestriction = restriction or INVITE_RESTRICTION_NO_GAME_ACCOUNTS
					friend.canInvite = friend.inviteRestriction == INVITE_RESTRICTION_NONE
					if friend.canInvite then
						if BFL.IsForever then
							friend.inviteAtlas = "default"
						elseif not BFL.IsClassic then
							local focused = accountInfo.gameAccountInfo
							local faction = self:GetReadableInviteField(focused, "factionName")
							friend.inviteAtlas = faction and faction ~= playerFactionGroup and
								(faction == "Horde" and "horde" or faction == "Alliance" and "alliance" or nil) or "default"
						end
					end
				else
					friend.numGameAccounts = 0
				end

				-- The setting is explicitly mobile-only: keep the friend online when any
				-- other visible game account is active, even if Battle.net focuses Mobile.
				self:ApplyMobileFriendState(friend, accountInfo.gameAccountInfo)

				-- Preferred Game Account Override:
				-- If the user has selected a preferred account for this friend,
				-- swap out the focused gameAccountInfo and re-derive character fields.
				if friend.connected and friend.gameAccounts and #friend.gameAccounts > 1 then
					local prefID = self:GetPreferredGameAccountID(friend.uid)
					if prefID then
						local prefAccount
						for _, ga in ipairs(friend.gameAccounts) do
							if ga.gameAccountID == prefID then
								prefAccount = ga
								break
							end
						end
						if prefAccount then
							-- Store original focused account for reference
							friend.originalGameAccountInfo = friend.gameAccountInfo
							friend.gameAccountInfo = prefAccount
							friend.hasPreferredAccountOverride = true

							-- Re-derive character fields from preferred account
							if prefAccount.clientProgram == "WoW" then
								friend.characterName = prefAccount.characterName
								friend.className = prefAccount.className
								friend.classID = prefAccount.classID
								friend.classFilename = prefAccount.classFilename
								friend.level = prefAccount.characterLevel
								friend.areaName, friend.realmName = BFL.Compat.GetBNetWoWAreaAndRealm(prefAccount)
								friend.factionName = prefAccount.factionName
								friend.timerunningSeasonID = prefAccount.timerunningSeasonID
								friend.gameName = nil
							elseif prefAccount.clientProgram == "BSAp" then
								friend.characterName = nil
								friend.className = nil
								friend.classID = nil
								friend.classFilename = nil
								friend.areaName = nil
								friend.level = nil
								friend.realmName = nil
								friend.gameName = BFL.L.STATUS_MOBILE
							else
								friend.characterName = nil
								friend.className = nil
								friend.classID = nil
								friend.classFilename = nil
								friend.areaName = nil
								friend.level = nil
								friend.realmName = nil
								local rp = prefAccount.richPresence
								friend.gameName = (rp and rp ~= "") and rp
									or (prefAccount.clientProgram or BFL.L.UNKNOWN_GAME)
							end

							-- Recalculate cross-faction atlas for preferred account
							if not BFL.IsClassic and friend.canInvite then
								local prefFactionGroup = UnitFactionGroup("player")
								local isCrossFaction = prefAccount.factionName
									and prefAccount.factionName ~= prefFactionGroup
								if isCrossFaction then
									if prefAccount.factionName == "Horde" then
										friend.inviteAtlas = "horde"
									elseif prefAccount.factionName == "Alliance" then
										friend.inviteAtlas = "alliance"
									end
								else
									friend.inviteAtlas = "default"
								end
							end
						else
							-- Preferred account no longer online/available, clear it silently
							-- (Do NOT call ClearPreferredGameAccount here as it triggers ForceRefresh recursion)
							local DB = BFL:GetModule("DB")
							if DB then
								DB:ClearPreferredGameAccount(friend.uid)
							end
						end
					end
				end

				if KnownCharacters then
					-- Hover observation uses the atomic primary, independent of the displayed account.
					friend.knownCharacterPrimary = accountInfo.gameAccountInfo
					friend.knownCharacterAppearOffline = accountInfo.appearOffline
					friend.knownCharacterIsFriend = accountInfo.isFriend
					if not observedIndexedAccounts then KnownCharacters:ObserveAccount(accountInfo) end
				end
				self:CompactRosterGameAccounts(friend, keepRace, compactAccounts)
				if friendTagAssignmentChanged and FriendTags and FriendTags.InvalidateFriendAssignment then
					FriendTags:InvalidateFriendAssignment(friend)
				end
				if snapshotUnchanged then
					snapshotUnchanged = self:AreTableSnapshotRecordsEqual(friend, previousSnapshot.records[listIndex], 0)
				end
			end
			YieldChunkedFriendsListUpdate(isChunkedUpdate, updateBudget)
		end

		if nextFriendTagMasks then
			self.bnetFriendTagMasksByAccount = nextFriendTagMasks
			self.nextBNetFriendTagMasksByAccount = previousFriendTagMasks or {}
		end
		self.bnetFriendTagSnapshotComplete = friendTagSnapshotComplete
		-- Refresh the roster, never a captured click. One late BattleTag must
		-- neither block other friends nor keep the list refreshing indefinitely.
		if not needsInviteRefresh and not bnetRosterIncomplete then
			self.bnetIdentityRetries = nil
		elseif needsInviteRefresh and (self.bnetIdentityRetries or 0) < 3
			and BetterFriendsFrame and BetterFriendsFrame:IsShown() then
			self.bnetIdentityRetries = (self.bnetIdentityRetries or 0) + 1
			self:ScheduleRefresh("bnet-identity", 0.2)
		end
	end

	-- Classic fallback: If BNet APIs don't exist, mark data as ready immediately
	if not self.bnetDataReady then
		self.bnetDataReady = true
	end

	-- Append character friends to the same candidate roster.
	local numWoWFriends = (BFL.GetNumWoWFriends and BFL.GetNumWoWFriends() or 0)
	if BFL:IsSecret(numWoWFriends) or type(numWoWFriends) ~= "number" or numWoWFriends < 0
		or numWoWFriends >= math.huge or numWoWFriends % 1 ~= 0 then
		self:DeferIncompleteBNetData(ignoreVisibility)
		return
	end
	-- Without Battle.net the first read is a character friend. Never cancel
	-- a timer raised while the Battle.net collection was yielding.
	if not bnetFriends then self:CancelStatusUpdate() end
	-- Optimization: Cache player realm to avoid repeated API calls in loop
	local playerRealm = GetNormalizedRealmName()

	for i = 1, numWoWFriends do
		local friendInfo = BFL.GetWoWFriendInfoByIndex(i)
		if self:IsReadableInviteRecord(friendInfo) then
			-- Normalize to a stable Name-Realm or regional full-name identity.
			local normalizedName = BFL:NormalizeWoWFriendName(friendInfo.name, playerRealm)

			if normalizedName then
				-- The second component is a realm only outside regional-unique-name
				-- clients, where it may instead be a surname.
				local _, realmName
				if BFL.SplitPlayerName then
					_, realmName = BFL.SplitPlayerName(normalizedName)
				else
					_, realmName = strsplit("-", normalizedName)
				end

				-- Classic Fallback: Ensure area is populated
				-- C_FriendList might return nil area in some Classic versions
				local area = friendInfo.area
				if (not area or area == "") and BFL.IsClassic and GetFriendInfo then
					local _, _, _, classicArea = GetFriendInfo(i)
					area = classicArea
				end

				local friend = GetNextFriendObject()

				friend.type = "wow"
				friend.index = i
				friend.name = normalizedName
				friend.guid = friendInfo.guid

				-- PHASE 9.6: Cache UID
				friend.uid = "wow_" .. normalizedName

				friend.realmName = realmName -- Explicitly store realm name for display
				friend.connected = friendInfo.connected
				friend.level = friendInfo.level
				friend.className = friendInfo.className
				friend.area = area
				friend.notes = friendInfo.notes
				friend.afk = friendInfo.afk
				friend.dnd = friendInfo.dnd
				if snapshotUnchanged then
					snapshotUnchanged = self:AreTableSnapshotRecordsEqual(friend, previousSnapshot.records[listIndex], 0)
				end
			else
				reopenRoster.readable = false
			end
		else
			reopenRoster.readable = false
		end
		YieldChunkedFriendsListUpdate(isChunkedUpdate, updateBudget)
	end

	-- Clean up excess recycled objects
	for i = #friendsList, listIndex + 1, -1 do
		friendsList[i] = nil
	end

	-- Keep the published roster, its indexes and the display cache when collection
	-- produced the same data. RenderDisplay still handles changed inputs and live row state.
	if snapshotUnchanged and listIndex == #previousSnapshot.records and numWoWFriends == self.wowFriendCount
		and self:CanReuseTableSnapshot(previousSnapshot) then
		self:DropRosterReserve()
		self:RenderDisplay(ignoreVisibility, nil, true)
		self:FinishRosterRefresh(ignoreVisibility)
		return
	end

	local bnetFriendsByIndex = PrepareRosterSortKeys(self, friendsList, tableSnapshot, isChunkedUpdate, updateBudget)
	PublishRosterSnapshot(self, friendsList, bnetFriendsByIndex, tableSnapshot, numWoWFriends, ignoreVisibility, isChunkedUpdate, updateBudget, bnetRosterIncomplete)
end

-- Clear pending update flag (used by ForceRefreshFriendsList to prevent race conditions)
function FriendsList:ClearPendingUpdate()
	hasPendingUpdate = false
	self.pendingUpdateIgnoreVisibility = nil
end

-- Apply search and filter to friends list
function FriendsList:ApplyFilters() -- Filter is applied in RenderDisplay / BuildDataProvider
end

local compareByMode = {
	status = function(a, b)
		if a._sort_isOnline ~= b._sort_isOnline then
			return a._sort_isOnline
		end
		local aP = a._sort_status or 3
		local bP = b._sort_status or 3
		if aP ~= bP then
			return aP < bP
		end
		return nil
	end,
	name = function(a, b)
		local aName = a._sort_name or ""
		local bName = b._sort_name or ""
		if aName ~= bName then
			return aName < bName
		end
		return nil
	end,
	level = function(a, b)
		local aLevel = a._sort_level or 0
		local bLevel = b._sort_level or 0
		if aLevel ~= bLevel then
			return aLevel > bLevel
		end
		return nil
	end,
	zone = function(a, b)
		if a._sort_hasZone ~= b._sort_hasZone then
			return a._sort_hasZone
		end
		if a._sort_hasZone then
			if a._sort_zoneName ~= b._sort_zoneName then
				return a._sort_zoneName < b._sort_zoneName
			end
			return nil
		end
		if a._sort_isOnline ~= b._sort_isOnline then
			return a._sort_isOnline
		end
		return nil
	end,
	activity = function(a, b)
		local aTime = a._sort_activity or 0
		local bTime = b._sort_activity or 0
		if aTime ~= bTime then
			return aTime > bTime
		end
		return nil
	end,
	game = function(a, b)
		local aP = a._sort_game or 999
		local bP = b._sort_game or 999
		if aP ~= bP then
			return aP < bP
		end
		return nil
	end,
	faction = function(a, b)
		local aP = a._sort_faction or 3
		local bP = b._sort_faction or 3
		if aP ~= bP then
			return aP < bP
		end
		return nil
	end,
	guild = function(a, b)
		local aP = a._sort_guildPriority or 3
		local bP = b._sort_guildPriority or 3
		if aP ~= bP then
			return aP < bP
		end
		if aP == 1 then
			if a._sort_guildName ~= b._sort_guildName then
				return a._sort_guildName < b._sort_guildName
			end
		end
		return nil
	end,
	class = function(a, b)
		local aP = a._sort_classPriority or 10
		local bP = b._sort_classPriority or 10
		if aP ~= bP then
			return aP < bP
		end
		if a._sort_className ~= b._sort_className then
			return a._sort_className < b._sort_className
		end
		return nil
	end,
	realm = function(a, b)
		local aP = a._sort_realmPriority or 2
		local bP = b._sort_realmPriority or 2
		if aP ~= bP then
			return aP < bP
		end
		if a._sort_realmName ~= b._sort_realmName then
			return a._sort_realmName < b._sort_realmName
		end
		return nil
	end,
}

-- String tiebreaker fields for sort modes with string components (nil = pure numeric)
local sortStringField = {
	name = "_sort_name",
	zone = "_sort_zoneName",
	guild = "_sort_guildName",
	class = "_sort_className",
	realm = "_sort_realmName",
}

local fastSortMode = {
	none = true,
	status = true,
	name = true,
	level = true,
	zone = true,
	game = true,
	faction = true,
	guild = true,
	class = true,
	realm = true,
}

local function CanUseFastSortMode(registry, mode)
	if not fastSortMode[mode] then
		return false
	end
	if mode == "none" then
		return true
	end
	if registry and registry.IsSorterVisible and not registry:IsSorterVisible(mode) then
		return false
	end
	return true
end

local currentPrimaryStringField = nil
local currentSecondaryStringField = nil

-- PERFY OPTIMIZATION: Inline sort comparator using pre-computed numeric keys
-- Eliminates 2+ indirect function calls per comparison (N*log(N) savings)
local function SortComparator(a, b)
	-- Primary numeric comparison (pre-computed on friend object)
	local aPrim = a._sort_primaryNumeric
	local bPrim = b._sort_primaryNumeric
	if aPrim ~= bPrim then
		return aPrim < bPrim
	end

	-- Primary string tiebreaker (for name/zone/guild/class/realm)
	if currentPrimaryStringField then
		local aStr = a[currentPrimaryStringField]
		local bStr = b[currentPrimaryStringField]
		if aStr ~= bStr then
			return aStr < bStr
		end
	end

	-- Favorites (within same primary bucket)
	if (a.isFavorite == true) ~= (b.isFavorite == true) then
		return a.isFavorite == true
	end

	-- Secondary numeric comparison
	local aSec = a._sort_secondaryNumeric
	local bSec = b._sort_secondaryNumeric
	if aSec ~= bSec then
		return aSec < bSec
	end

	-- Secondary string tiebreaker
	if currentSecondaryStringField then
		local aStr = a[currentSecondaryStringField]
		local bStr = b[currentSecondaryStringField]
		if aStr ~= bStr then
			return aStr < bStr
		end
	end

	-- Offline friends: sort by last online time (more recent first)
	if not a._sort_isOnline and not b._sort_isOnline then
		local aTime = a.lastOnlineTime or 0
		local bTime = b.lastOnlineTime or 0
		if aTime ~= bTime then
			return aTime > bTime
		end
	end

	-- Name fallback
	local aName = a._sort_name or ""
	local bName = b._sort_name or ""
	if aName ~= bName then
		return aName < bName
	end

	-- Stable sort: index fallback
	return (a.index or 0) < (b.index or 0)
end

-- Apply sort order to friends list (with primary and secondary sort)
function FriendsList:ApplySort()
	local primarySort = self.sortMode or "status"
	local secondarySort = self.secondarySort or "name"
	local Registry = GetFilterSortRegistry()
	local tertiarySort = self:GetActiveTertiarySortMode()

	if tertiarySort == "none" and CanUseFastSortMode(Registry, primarySort) and CanUseFastSortMode(Registry, secondarySort) then
		-- Set string tiebreaker fields for the inline comparator
		currentPrimaryStringField = sortStringField[primarySort]
		currentSecondaryStringField = sortStringField[secondarySort]

		-- Use inline comparator with pre-computed numeric keys (Phase 9.4+ Optimization)
		table.sort(self.friendsList, SortComparator)
		return
	end

	if Registry and Registry.CreateSortPlan and Registry.CompareFriendsWithSortPlan then
		local sortPlan = Registry:CreateSortPlan(primarySort, secondarySort, false, tertiarySort)
		table.sort(self.friendsList, function(a, b)
			return Registry:CompareFriendsWithSortPlan(a, b, sortPlan)
		end)
	elseif Registry and Registry.CompareFriends then
		table.sort(self.friendsList, function(a, b)
			return Registry:CompareFriends(a, b, primarySort, secondarySort, tertiarySort)
		end)
	else
		currentPrimaryStringField = sortStringField[primarySort]
		currentSecondaryStringField = sortStringField[secondarySort]
		table.sort(self.friendsList, SortComparator)
	end
end

-- Compare two friends by a specific sort mode (returns true, false, or nil if equal)
-- Compare two friends by a specific sort mode (Optimized)
function FriendsList:CompareFriends(a, b, sortMode)
	local Registry = GetFilterSortRegistry()
	if Registry and Registry.CompareFriends then
		return Registry:CompareFriends(a, b, sortMode or self.sortMode, "none")
	end
	local comparator = compareByMode[sortMode]
	if comparator then
		return comparator(a, b)
	end
	return nil
end

local function NormalizeSearchValue(text)
	if BFL.IsSecret and BFL:IsSecret(text) then
		return nil
	end
	if text and text ~= "" and text ~= "???" then
		text = tostring(text)
		if text:sub(1, 2) == "|K" then
			return nil
		end
		local compat = BFL.IntlCompat
		return compat and compat.NormalizeForSearch and compat.NormalizeForSearch(text) or BFL:StripAccents(text)
	end
	return nil
end

local function GetGameAccountSearchData(friend)
	if friend.type ~= "bnet" then return nil end
	local searchParts, rulesets = {}, {}
	local readable = BFL.IsReadableGameAccountInfo
	local function AddRuleset(account)
		if not readable(account) then return end
		local online = account.isOnline
		if BFL:IsSecret(online) or not (online == true or (online == nil and account == friend.gameAccountInfo and friend.connected)) then
			return
		end
		local label, kind, _, _, key, token = BFL.GetWoWAccountLocation(account)
		if kind ~= "ruleset" or label == "" then return end
		if token then rulesets[token] = true end
		rulesets[#rulesets + 1] = NormalizeSearchValue(label)
		local localized = key and BFL.L and BFL.L[key]
		if localized and localized ~= label then rulesets[#rulesets + 1] = NormalizeSearchValue(localized) end
	end

	AddRuleset(friend.gameAccountInfo)
	if readable(friend.gameAccounts) then
		for _, gameAccountInfo in ipairs(friend.gameAccounts) do
			if readable(gameAccountInfo) then
				local characterName = NormalizeSearchValue(gameAccountInfo.characterName)
				local realmName = NormalizeSearchValue(gameAccountInfo.realmName)
				if characterName then searchParts[#searchParts + 1] = characterName end
				if realmName then searchParts[#searchParts + 1] = realmName end
				if gameAccountInfo ~= friend.gameAccountInfo then AddRuleset(gameAccountInfo) end
			end
		end
	end

	return #searchParts > 0 and table.concat(searchParts, "\n") or nil, next(rulesets) and rulesets or nil
end

local function SearchCacheContains(normalizedText, searchNormalized)
	if BFL.IsSecret and (BFL:IsSecret(normalizedText) or BFL:IsSecret(searchNormalized)) then
		return false
	end
	local compat = BFL.IntlCompat
	if compat and compat.Contains then
		return normalizedText ~= nil and compat.Contains(normalizedText, searchNormalized, true)
	end
	return normalizedText and normalizedText:find(searchNormalized, 1, true) ~= nil
end

local function GetNormalizedSearchText(self)
	local searchText = self.searchText or ""
	if self._normalizedSearchTextRaw ~= searchText or self._normalizedSearchLocale ~= BFL.ConfiguredLocale then
		self._normalizedSearchLocale = BFL.ConfiguredLocale
		self._normalizedSearchTextRaw = searchText
		local compat = BFL.IntlCompat
		self._normalizedSearchText = compat and compat.NormalizeForSearch and compat.NormalizeForSearch(searchText)
			or BFL:StripAccents(searchText)
		self._searchRulesetToken = BFL.Compat.GetForeverRulesetSearchToken(searchText)
	end
	return self._normalizedSearchText
end

local function RefreshFriendSearchCache(self, friend)
	if type(friend) ~= "table" then
		return
	end
	local friendsVersion = BFL.FriendsListVersion or 0
	local nicknameVersion = BFL.NicknameCacheVersion or 0
	if
		friend._bfl_search_friend_version == friendsVersion
		and friend._bfl_search_nickname_version == nicknameVersion
		and friend._bfl_search_locale == BFL.ConfiguredLocale
	then
		return
	end

	friend._bfl_search_friend_version = friendsVersion
	friend._bfl_search_nickname_version = nicknameVersion
	friend._bfl_search_locale = BFL.ConfiguredLocale
	friend._bfl_search_accountName = NormalizeSearchValue(friend.accountName)
	friend._bfl_search_titleCustomName = NormalizeSearchValue(friend.titleCustomName)
	friend._bfl_search_battleTag = NormalizeSearchValue(friend.battleTag)
	friend._bfl_search_characterName = NormalizeSearchValue(friend.characterName)
	friend._bfl_search_gameAccounts, friend._bfl_search_rulesets = GetGameAccountSearchData(friend)
	friend._bfl_search_realmName = NormalizeSearchValue(friend.realmName)
	local note = friend.note
	if friend.type == "wow" then note = friend.notes end
	friend._bfl_search_note = NormalizeSearchValue(note)
	friend._bfl_search_name = NormalizeSearchValue(friend.name)

	local DB = GetDB()
	local uid = friend.uid or GetFriendUID(friend)
	local nickname = DB and DB:GetNickname(uid) or nil
	friend._bfl_search_nickname = NormalizeSearchValue(nickname)
end

local function GetFriendTagSearchCache(friend)
	if type(friend) ~= "table" then
		return nil
	end
	local FriendTags = BFL:GetModule("FriendTags")
	local tagDefinitionVersion = FriendTags and FriendTags.GetDefinitionVersion and FriendTags:GetDefinitionVersion()
		or BFL.FriendTagsVersion
		or 0
	local tagAssignmentVersion = FriendTags and FriendTags.GetFriendAssignmentVersion and FriendTags:GetFriendAssignmentVersion(friend)
		or BFL.FriendTagsVersion
		or 0
	local settingsVersion = BFL.SettingsVersion or 0
	if
		friend._bfl_search_tag_definition_version == tagDefinitionVersion
		and friend._bfl_search_tag_assignment_version == tagAssignmentVersion
		and friend._bfl_search_tag_settings_version == settingsVersion
	then
		return friend._bfl_search_tag_text
	end

	local text = FriendTags and FriendTags.GetSearchText and FriendTags:GetSearchText(friend) or nil
	friend._bfl_search_tag_definition_version = tagDefinitionVersion
	friend._bfl_search_tag_assignment_version = tagAssignmentVersion
	friend._bfl_search_tag_settings_version = settingsVersion
	friend._bfl_search_tag_text = NormalizeSearchValue(text)
	return friend._bfl_search_tag_text
end

function FriendsList:MatchesRulesetSearch(friend, query)
	local token = self._searchRulesetToken
	if friend.type == "wow" then
		if not (BFL.IsForever and friend.connected and token) then return false end
		local registry = GetFilterSortRegistry()
		local own = registry and registry:GetPlayerForeverRuleset()
		return own == token or (own == "RPPVP" and (token == "PVP" or token == "RP"))
	end
	local rulesets = friend._bfl_search_rulesets
	if not rulesets then return false end
	if token then
		if rulesets[token] or ((token == "PVP" or token == "RP") and rulesets.RPPVP) then return true end
	end
	for _, label in ipairs(rulesets) do
		if SearchCacheContains(label, query) then return true end
	end
	return false
end

function FriendsList:CanSuggestNames()
	return BFL.IsMainline and not BFL.IsForever and type(FuzzySearch) == "table"
		and type(FuzzySearch.CreateMatcher) == "function" and type(FuzzySearch.Contains) == "function"
end

-- A second pass runs only if no regular match passed the active filters.
-- Reuse the normalized fields from that pass and discard the matcher after this build.
function FriendsList:FindSimilarNames(roster)
	if not self:CanSuggestNames() or not GetDB():Get("suggestSimilarNames", true) then return EMPTY_TABLE end
	local query = BFL:StripAccents(GetNormalizedSearchText(self))
	-- Blizzard counts bytes, so leave untransliterated scripts to WoW's exact collation.
	if not query or #query < 4 or #query > 48 or not query:match("^%a[%a '%-]*$") then return EMPTY_TABLE end
	local ok, matcher = pcall(FuzzySearch.CreateMatcher, query)
	if not ok or BFL:IsSecret(matcher) or type(matcher) ~= "table" or (issecrettable and issecrettable(matcher)) then
		return EMPTY_TABLE
	end
	-- Blizzard counts an adjacent swap as two edits, which it allows from
	-- eight characters on. Build at most six literal alternatives per query.
	local swaps
	if #query < 8 then
		swaps = {}
		for i = 1, #query - 1 do
			local left, right = query:sub(i, i), query:sub(i + 1, i + 1)
			if left ~= right and left:match("%a") and right:match("%a") then
				swaps[#swaps + 1] = query:sub(1, i - 1) .. right .. left .. query:sub(i + 2)
			end
		end
	end
	local function matches(name)
		if not name or name == "" or #name > 128 then return false end
		if name:find("[\128-\255]") then name = BFL:StripAccents(name) end
		local success, found = pcall(FuzzySearch.Contains, name, matcher)
		if not success or BFL:IsSecret(found) then return false end
		if found == true then return true end
		if swaps and #name >= #query then
			for _, swapped in ipairs(swaps) do
				if name:find(swapped, 1, true) then return true end
			end
		end
		return false
	end
	local privacy = BFL.StreamerMode
	local private = self:IsStreamerModeActive() or (privacy and (privacy.maskBattleTag or privacy.maskRealID))
	local function matchesName(friend)
		if friend.type == "wow" then
			local name = friend._bfl_search_name
			return matches(name and name:match("^[^-]+"))
		end
		if matches(friend._bfl_search_characterName) then return true end
		if not private then
			local tag = friend._bfl_search_battleTag
			if matches(friend._bfl_search_accountName) or matches(friend._bfl_search_titleCustomName)
				or matches(friend._bfl_search_nickname) or matches(tag and tag:match("^[^#]+")) then return true end
		end
		local readable = BFL.IsReadableGameAccountInfo
		if readable(friend.gameAccounts) then
			for _, account in ipairs(friend.gameAccounts) do
				if readable(account) and matches(NormalizeSearchValue(account.characterName)) then return true end
			end
		end
		return false
	end
	local results = {}
	for _, friend in ipairs(roster) do
		if self:PassesFilters(friend, matchesName) then results[#results + 1] = friend end
	end
	return results
end

-- Suggestions replace just the text predicate. Tags and quick filters still apply.
function FriendsList:PassesFilters(friend, matchesName)
	if matchesName then
		if not matchesName(friend) then return false end
	elseif self.searchText and self.searchText ~= "" then
		local searchNormalized = GetNormalizedSearchText(self)
		local found = false
		RefreshFriendSearchCache(self, friend)

		-- The native search index and cached account fields contain unmasked
		-- names. Only search the displayed label while either mask is active.
		local privacy = BFL.StreamerMode
		local privateSearch = self:IsStreamerModeActive()
			or (friend.type == "bnet" and privacy and (privacy.maskBattleTag or privacy.maskRealID))
		if privateSearch then
			found = SearchCacheContains(NormalizeSearchValue(self:GetDisplayName(friend)), searchNormalized)
				or SearchCacheContains(friend._bfl_search_characterName, searchNormalized)
				or SearchCacheContains(friend._bfl_search_gameAccounts, searchNormalized)
				or SearchCacheContains(friend._bfl_search_realmName, searchNormalized)
				or (friend.type == "wow" and SearchCacheContains(friend._bfl_search_name, searchNormalized))
		elseif friend.type == "bnet" then
			found = SearchCacheContains(friend._bfl_search_accountName, searchNormalized)
				or SearchCacheContains(friend._bfl_search_titleCustomName, searchNormalized)
				or SearchCacheContains(friend._bfl_search_battleTag, searchNormalized)
				or SearchCacheContains(friend._bfl_search_characterName, searchNormalized)
				or SearchCacheContains(friend._bfl_search_gameAccounts, searchNormalized)
				or SearchCacheContains(friend._bfl_search_realmName, searchNormalized)
				or SearchCacheContains(friend._bfl_search_note, searchNormalized)
				or SearchCacheContains(friend._bfl_search_nickname, searchNormalized)
		else
			-- WoW friends: search in name, note
			found = SearchCacheContains(friend._bfl_search_name, searchNormalized)
				or SearchCacheContains(friend._bfl_search_note, searchNormalized)
		end

		if not found then found = self:MatchesRulesetSearch(friend, searchNormalized) end
		if not found then
			found = SearchCacheContains(GetFriendTagSearchCache(friend), searchNormalized)
		end
		if not found then
			local known = BFL:GetModule("KnownCharacters")
			local names = known and known:GetSearchNames(friend)
			if names then
				for _, name in ipairs(names) do
					if SearchCacheContains(name, searchNormalized) then
						found = true
						break
					end
				end
			end
		end
		if not found and not privateSearch and friend.type == "bnet" and BFL.NativeFriendsSearch then
			found = BFL.NativeFriendsSearch:Matches(friend, self.searchText)
		end

		-- If no match found in any field, filter out this friend
		if not found then
			return false
		end
	end

	local QuickFilters = BFL:GetModule("QuickFilters")
	if QuickFilters and QuickFilters.PassesTagFilters and not QuickFilters:PassesTagFilters(friend) then
		return false
	end

	local filterMode = self.filterMode or "all"
	if filterMode == "all" then
		return true
	end

	local Registry = GetFilterSortRegistry()
	if Registry and Registry.EvaluateQuickFilter then
		return Registry:EvaluateQuickFilter(filterMode, friend)
	end

	-- Filter mode (use 'connected' field for both BNet and WoW friends)
	if filterMode == "online" then
		if not friend.connected then
			return false
		end
	elseif filterMode == "offline" then
		if friend.connected then
			return false
		end
	elseif filterMode == "wow" then
		if friend.type == "bnet" then
			-- BNet friend must be in WoW
			if not friend.connected or not friend.gameAccountInfo then
				return false
			end
			if friend.gameAccountInfo.clientProgram ~= BNET_CLIENT_WOW then
				return false
			end
		end
		-- WoW friends always pass
	elseif filterMode == "wowonline" then
		if friend.type == "bnet" then
			if not friend.connected or not friend.gameAccountInfo then
				return false
			end
			if friend.gameAccountInfo.clientProgram ~= BNET_CLIENT_WOW then
				return false
			end
		elseif friend.type == "wow" then
			if not friend.connected then
				return false
			end
		end
	elseif filterMode == "bnet" then
		if friend.type ~= "bnet" then
			return false
		end
	elseif filterMode == "hideafk" then
		-- Hide AFK/DND friends (show all friends, but hide those who are AFK or DND)
		if friend.type == "bnet" then
			-- CRITICAL: isAFK/isDND are on friend object directly, not in gameAccountInfo
			if friend.isAFK or friend.isDND then
				return false
			end
		elseif friend.type == "wow" then
			-- WoW friends have afk/dnd status fields (set during data collection)
			if friend.afk or friend.dnd then
				return false
			end
		end
	elseif filterMode == "retail" then
		-- Show only Retail/Mainline WoW friends
		if friend.type == "bnet" then
			-- BNet friend must be in WoW Retail
			if not friend.connected or not friend.gameAccountInfo then
				return false
			end
			if friend.gameAccountInfo.clientProgram ~= BNET_CLIENT_WOW then
				return false
			end
			-- Check if it's Retail (Mainline)
			if friend.gameAccountInfo.wowProjectID and friend.gameAccountInfo.wowProjectID ~= WOW_PROJECT_MAINLINE then
				return false
			end
		end
		-- WoW friends are assumed to be on same version as player
	elseif filterMode == "ingame" then
		-- Show only friends currently playing any game (not just on App/Mobile)
		if friend.type == "bnet" then
			if not friend.connected or not friend.gameAccountInfo then
				return false
			end
			local client = friend.gameAccountInfo.clientProgram
			if not client or client == "" or client == "App" or client == "BSAp" then
				return false
			end
		elseif friend.type == "wow" then
			-- WoW friends are always in a game, but must be online
			if not friend.connected then
				return false
			end
		end
	end

	return true
end

-- Group and tag hints run after the roster refresh. Use the actual suggestions
-- from that render without retaining a second list of contacts or a matcher.
function FriendsList:MatchesCurrentView(friend)
	local inputs = self.lastBuildInputs
	if inputs and inputs.suggestedNames and self.lastBuildSignature and self.groupedFriends
		and inputs.searchText == self.searchText and inputs.filterMode == (self.filterMode or "all") then
		for _, members in pairs(self.groupedFriends) do
			for _, member in ipairs(members) do
				if member == friend then return true end
			end
		end
		return false
	end
	return self:PassesFilters(friend)
end

-- Get friend UID (public helper)
function FriendsList:GetFriendUID(friend)
	return GetFriendUID(friend)
end

function FriendsList:GetLastInvitedAccountID(friendUID)
	local DB = BFL:GetModule("DB")
	if not DB then
		return nil
	end

	return DB:GetLastInvitedAccount(friendUID)
end

function FriendsList:SetLastInvitedAccountID(friendUID, gameAccountID)
	local DB = BFL:GetModule("DB")
	if not DB then
		return
	end

	DB:SetLastInvitedAccount(friendUID, gameAccountID)
end

-- Preferred Game Account: user-selected account override for display
function FriendsList:GetPreferredGameAccountID(friendUID)
	local DB = BFL:GetModule("DB")
	if not DB then
		return nil
	end
	return DB:GetPreferredGameAccount(friendUID)
end

function FriendsList:SetPreferredGameAccount(friendUID, gameAccountID)
	local DB = BFL:GetModule("DB")
	if not DB then
		return
	end
	DB:SetPreferredGameAccount(friendUID, gameAccountID)
	BFL:ForceRefreshFriendsList()
end

function FriendsList:ClearPreferredGameAccount(friendUID)
	local DB = BFL:GetModule("DB")
	if not DB then
		return
	end
	DB:ClearPreferredGameAccount(friendUID)
	BFL:ForceRefreshFriendsList()
end

-- Show account picker dropdown on the game icon for switching preferred game account
function FriendsList:ShowGameAccountPicker(anchorFrame, friend, accounts)
	if not self:IsReadableInviteRecord(friend) then return end
	accounts = accounts or self:GetReadableInviteField(friend, "gameAccounts")
	if not self:IsReadableInviteRecord(accounts) or #accounts <= 1 then
		return
	end

	local friendUID = friend.uid or GetFriendUID(friend)
	if not friendUID then
		return
	end

	local currentPrefID = self:GetPreferredGameAccountID(friendUID)

	local function IsSelected(gaID)
		if gaID == "default" then
			return currentPrefID == nil
		end
		return currentPrefID == gaID
	end

	local function SetSelected(gaID)
		if gaID == "default" then
			self:ClearPreferredGameAccount(friendUID)
		else
			self:SetPreferredGameAccount(friendUID, gaID)
		end
		if CloseDropDownMenus then
			CloseDropDownMenus()
		end
	end

	local items = {
		{
			type = "title",
			text = self:GetDisplayName(friend),
		},
		{
			type = "radio",
			text = (L and L.MENU_DEFAULT_FOCUS) or "Default (Server)",
			value = "default",
			checked = IsSelected,
			func = SetSelected,
		},
		{ type = "divider" },
	}

	for _, ga in ipairs(accounts) do
		local client = self:GetReadableInviteField(ga, "clientProgram")
		local id = self:GetReadableInviteField(ga, "gameAccountID")
		if type(client) == "string" and client ~= "" and type(id) == "number" and id > 0
			and client ~= "App" and client ~= "CLNT" and client ~= "BSAp"
			and self:GetReadableInviteField(ga, "isOnline") ~= false
		then
			local isWoW = client == (BNET_CLIENT_WOW or "WoW")
			local label
			if isWoW then
				local display = self:BuildAccountDisplay(ga, friend)
				label = display and (display.coloredName or display.text) or self:GetReadableInviteField(ga, "characterName") or "Unknown"
				if display and display.ruleset and display.ruleset ~= "" then label = display.text end
				local details = display and display.raw or ga
				local area = (BFL.GetTaleboundActivity and BFL.GetTaleboundActivity(details))
					or self:GetReadableInviteField(details, "areaName")
				if type(area) ~= "string" or area == "" then area = display and display.presenceArea end
				if area and area ~= "" then label = label .. " - " .. area end
				if display and display.restrictionText then label = label .. " (" .. display.restrictionText .. ")" end
			else
				-- Non-WoW: just richPresence, no character name
				label = self:GetReadableInviteField(ga, "richPresence") or client
			end

			label = BFL:GetClientEmbeddedIcon(client, 16, self:GetReadableInviteField(ga, "subIcon")) .. label
			table.insert(items, {
				type = "radio",
				text = label,
				value = id,
				checked = IsSelected,
				func = SetSelected,
			})
		end
	end

	if BFL.OpenSimpleContextMenu then
		BFL.OpenSimpleContextMenu(anchorFrame, "BFL_GameAccountPickerDropdown", items)
	end
end

-- Set search text
function FriendsList:SetSearchText(text, skipRefresh)
	local newText = text or ""
	if self.searchText == newText then
		return
	end
	self.searchText = newText
	if self.friendSelection then self:ClearSelection() end
	if not skipRefresh then
		if BFL.ScheduleFriendsListRefresh then
			BFL:ScheduleFriendsListRefresh("search", 0.05)
		else
			BFL:ForceRefreshFriendsList()
		end
	end
end

local function RequestFriendsListRefresh(reason)
	if BFL.ScheduleFriendsListRefresh then
		BFL:ScheduleFriendsListRefresh(reason, 0.05)
	else
		BFL:ForceRefreshFriendsList()
	end

	local QuickFilters = BFL:GetModule("QuickFilters")
	local header = BetterFriendsFrame and BetterFriendsFrame.FriendsTabHeader
	local dropdown = header and header.QuickFilterDropdown
	if QuickFilters and dropdown and QuickFilters.RefreshDropdown then
		QuickFilters:RefreshDropdown(dropdown)
	end
end

-- Set filter mode
function FriendsList:SetFilterMode(mode)
	local Registry = GetFilterSortRegistry()
	local newMode = Registry and Registry.NormalizeQuickFilterId and Registry:NormalizeQuickFilterId(mode) or (mode or "all")
	if self.filterMode == newMode then
		return
	end
	self.filterMode = newMode
	if self.friendSelection then self:ClearSelection() end

	-- Save to database
	local DB = BFL:GetModule("DB")
	if DB then
		local db = DB:Get()
		db.quickFilter = self.filterMode
	end

	RequestFriendsListRefresh("filter")
end

function FriendsList:IsTertiarySortEnabled()
	local DB = GetDB()
	return DB ~= nil and DB:Get("enableTertiarySort", false) == true
end

function FriendsList:GetActiveTertiarySortMode()
	local DB, registry = GetDB(), GetFilterSortRegistry()
	if DB and registry and registry.NormalizeTertiarySorterId and DB:Get("enableTertiarySort", false) == true then
		return registry:NormalizeTertiarySorterId(DB:Get("tertiarySort", "none"), self.sortMode, self.secondarySort)
	end
	return "none"
end

function FriendsList:RefreshSortSelection()
	local DB, registry = GetDB(), GetFilterSortRegistry()
	local configured = DB and DB:Get("tertiarySort", "none")
	if configured and configured ~= "none" and registry then
		local tertiary = registry:NormalizeTertiarySorterId(configured, self.sortMode, self.secondarySort)
		if tertiary ~= configured then DB:Set("tertiarySort", tertiary) end
	end
	RequestFriendsListRefresh("sort")
	local friendsUI = BFL:GetModule("FriendsUI")
	if friendsUI and friendsUI.RefreshSortButtonText then friendsUI:RefreshSortButtonText() end
	local broker = BFL:GetModule("Broker")
	if broker and broker.ScheduleObservedTooltipRefresh then broker:ScheduleObservedTooltipRefresh() end
end

function FriendsList:SetTertiarySortEnabled(enabled)
	local DB = GetDB()
	if DB and DB:Get("enableTertiarySort", false) ~= enabled then
		DB:Set("enableTertiarySort", enabled)
		self:RefreshSortSelection()
	end
end

function FriendsList:SetTertiarySortMode(mode)
	local DB, registry = GetDB(), GetFilterSortRegistry()
	if not DB or not self:IsTertiarySortEnabled() or not registry then return end
	mode = registry:NormalizeTertiarySorterId(mode, self.sortMode, self.secondarySort)
	if DB:Get("tertiarySort", "none") ~= mode then
		DB:Set("tertiarySort", mode)
		self:RefreshSortSelection()
	end
end

-- Set sort mode
function FriendsList:SetSortMode(mode)
	local tableView = BFL:GetModule("TableView")
	if tableView and tableView:IsActive() then tableView:ResetSort("friends") end
	local Registry = GetFilterSortRegistry()
	local newMode = Registry and Registry.NormalizePrimarySorterId and Registry:NormalizePrimarySorterId(mode) or (mode or "status")
	if self.sortMode == newMode then
		return
	end
	self.sortMode = newMode

	-- Reset a lower-priority selection when its criterion moves to primary.
	if self.secondarySort == newMode then
		self.secondarySort = "none"
	end

	-- Save to database
	local DB = BFL:GetModule("DB")
	if DB then
		local db = DB:Get()
		db.primarySort = self.sortMode
		db.secondarySort = self.secondarySort
	end

	self:RefreshSortSelection()
end

-- Set secondary sort mode (for multi-criteria sorting)
function FriendsList:SetSecondarySortMode(mode)
	local tableView = BFL:GetModule("TableView")
	if tableView and tableView:IsActive() then tableView:ResetSort("friends") end
	mode = mode or "name"
	local Registry = GetFilterSortRegistry()
	if Registry and Registry.NormalizeSecondarySorterId then
		mode = Registry:NormalizeSecondarySorterId(mode, self.sortMode)
	end
	if self.secondarySort == mode then
		return
	end

	-- Prevent parallel sorting: Cannot set Secondary to same as Primary
	if mode == self.sortMode and mode ~= "none" then
		return
	end

	self.secondarySort = mode

	-- Save to database
	local DB = BFL:GetModule("DB")
	if DB then
		local db = DB:Get()
		db.secondarySort = self.secondarySort
	end

	self:RefreshSortSelection()
end

-- Helper to populate the Sort menu for the Contacts menu
function FriendsList:PopulateSortMenu(rootDescription, sortType)
	local Registry = GetFilterSortRegistry()
	if not Registry then
		return
	end

	if sortType == "primary" then
		local function IsPrimarySelected(mode)
			return self.sortMode == mode
		end

		local function SetPrimarySelected(mode)
			self:SetSortMode(mode)
		end

		local function CreatePrimaryRadio(root, text, mode)
			root:CreateRadio(text, IsPrimarySelected, SetPrimarySelected, mode)
		end

		for _, sorter in ipairs(Registry:GetVisibleSorters()) do
			CreatePrimaryRadio(rootDescription, Registry:FormatIcon(sorter.icon, 16) .. " " .. sorter.name, sorter.id)
		end
	elseif sortType == "secondary" or sortType == "tertiary" then
		local isTertiary = sortType == "tertiary"
		local function IsSelected(mode)
			if isTertiary then return self:GetActiveTertiarySortMode() == mode end
			return self.secondarySort == mode
		end

		local function Select(mode)
			if isTertiary then
				self:SetTertiarySortMode(mode)
			else
				self:SetSecondarySortMode(mode)
			end
		end

		rootDescription:CreateRadio(Registry:FormatIcon(Registry:GetSorterIcon("none"), 16) .. " " .. L.SORT_NONE,
			IsSelected, Select, "none")
		local secondaryId = isTertiary and self.secondarySort or nil
		for _, sorter in ipairs(Registry:GetVisibleSorters(self.sortMode, secondaryId)) do
			rootDescription:CreateRadio(Registry:FormatIcon(sorter.icon, 16) .. " " .. sorter.name,
				IsSelected, Select, sorter.id)
		end
	end
end

-- ========================================
-- Group Management API
-- ========================================

-- Helper: Get friends in a specific group (optimized for single group access)
function FriendsList:GetFriendsForGroup(targetGroupId)
	local groupFriends = {}
	local grouped = self.groupedFriends or self.cachedGroupedFriends
	if grouped and grouped[targetGroupId] then
		return grouped[targetGroupId]
	end

	local DB = GetDB()
	if not DB then return groupFriends end
	local context = self:GetRosterDisplayGroupContext(DB)
	local ids, assigned = {}, {}
	local roster = self:GetFriendsForBackground()
	local function addMember(friend)
		self:CollectDisplayGroups(friend, context, ids, assigned)
		for _, id in ipairs(ids) do
			if id == targetGroupId then
				groupFriends[#groupFriends + 1] = friend
				break
			end
		end
	end
	local anyMatch = false
	for _, friend in ipairs(roster) do
		if self:PassesFilters(friend) then
			anyMatch = true
			addMember(friend)
		end
	end
	if not anyMatch and self.searchText and self.searchText ~= "" then
		for _, friend in ipairs(self:FindSimilarNames(roster)) do addMember(friend) end
	end
	return groupFriends
end

-- Attempt optimized group toggle without full list rebuild
-- PERF (Round 3): Batch rebuild instead of per-item InsertAtIndex (O(N^2) → O(N))
function FriendsList:OptimizedGroupToggle(groupId, expanding, groupFriends) -- Only possible with ScrollBox
	if not self.scrollBox then
		return false
	end

	local dataProvider = self.scrollBox:GetDataProvider()
	if not dataProvider then
		return false
	end

	-- Collect all current items into a flat table
	local items = _ogtItems
	wipe(items)
	local headerIndex = nil

	for _, data in dataProvider:Enumerate() do
		items[#items + 1] = data
		if not headerIndex and data.buttonType == BUTTON_TYPE_GROUP_HEADER and data.groupId == groupId then
			headerIndex = #items
		end
	end

	if not headerIndex or (groupFriends and items[headerIndex].collapsed ~= expanding) then
		wipe(items)
		return false
	end

	-- Update header state
	items[headerIndex].collapsed = not expanding

	-- Build new item list in O(N)
	local newItems = _ogtNewItems
	wipe(newItems)

	if expanding then
		local friends = groupFriends or self:GetFriendsForGroup(groupId)

		-- Copy items up to and including header
		for i = 1, headerIndex do
			newItems[#newItems + 1] = items[i]
		end

		-- Insert new friends after header
		for _, friend in ipairs(friends) do
			newItems[#newItems + 1] = {
				buttonType = BUTTON_TYPE_FRIEND,
				friend = friend,
				groupId = groupId,
				_hasMultiAccountRow = ShouldShowMultiAccountRow(self, friend),
			}
		end

		-- Copy remaining items after header
		for i = headerIndex + 1, #items do
			newItems[#newItems + 1] = items[i]
		end
	else
		-- COLLAPSING: Copy all items, skipping friends of this group after header
		local skipping = false
		for i = 1, #items do
			if i == headerIndex then
				newItems[#newItems + 1] = items[i]
				skipping = true
			elseif skipping then
				local data = items[i]
				if data.buttonType == BUTTON_TYPE_FRIEND and data.groupId == groupId then
					-- skip (collapsing)
				else
					skipping = false
					newItems[#newItems + 1] = data
				end
			else
				newItems[#newItems + 1] = items[i]
			end
		end
	end

	-- PERF: Rebuild DataProvider in one shot (avoids O(N^2) InsertAtIndex)
	local newProvider = CreateDataProvider()
	for i = 1, #newItems do
		newProvider:Insert(newItems[i])
	end
	-- Reconcile against the installed provider, before releasing the scratch rows.
	self.scrollBox:SetDataProvider(newProvider, true) -- retainScrollPosition
	if self.friendSelection then self:ReconcileFriendSelection(newItems) end
	wipe(items)
	wipe(newItems)

	-- OptimizedGroupToggle bypasses BuildDisplayList and installs a provider made
	-- from the previous provider plus transient entries. It therefore cannot
	-- remain associated with either reusable build-list buffer. The next render
	-- rebuilds one inactive buffer and establishes a fresh ownership relation.
	self.lastBuildSignature = nil
	self.lastBuildInputs = nil
	self.cachedDisplayList = nil
	self.cachedGroupedFriends = nil
	self.activeProviderDisplayList = nil
	self.inactiveDisplayBuildList = nil

	return true
end

function FriendsList:GetGamepadRowKind(data)
	if not self:IsReadableInviteRecord(data) then return end
	local buttonType = self:GetReadableInviteField(data, "buttonType")
	if buttonType == BUTTON_TYPE_FRIEND then return "friend" end
	if buttonType == BUTTON_TYPE_GROUP_HEADER then return "group" end
	if buttonType == BUTTON_TYPE_INVITE_HEADER or buttonType == BUTTON_TYPE_INVITE then return "control" end
end

-- Toggle group collapsed state (Optimized)
function FriendsList:ToggleGroup(groupId)
	local smart = type(groupId) == "string" and groupId:match("^smart:(.+)")
	if smart or type(groupId) == "string" and groupId:match("^tag:") then
		if not BetterFriendlistDB then
			return
		end
		local groups = GetGroups()
		if smart then
			local filter = BetterFriendlistDB.customQuickFilters and BetterFriendlistDB.customQuickFilters[smart]
			if not groups or not BetterFriendlistDB.enableBetaFeatures or not filter or not filter.smartGroup then return end
		end
		BetterFriendlistDB.groupStates = BetterFriendlistDB.groupStates or {}
		local newCollapsed = BetterFriendlistDB.groupStates[groupId] ~= true
		BetterFriendlistDB.groupStates[groupId] = newCollapsed
		local broker = BFL:GetModule("Broker")
		if broker and broker.ScheduleObservedTooltipRefresh then broker:ScheduleObservedTooltipRefresh() end
		if groups and not newCollapsed and self.settingsCache.accordionGroups then
			for id, group in pairs(groups.groups) do
				if not group.collapsed then groups:SetCollapsed(id, true, true) end
			end
			groups:SetSmartGroupsCollapsed(true, groupId)
			groups:SetTagGroupsCollapsed(true, groupId)
			self.lastBuildSignature = nil
			self:RenderDisplay()
			return
		end
		-- The displayed buckets already include group priority, filters, and sort order.
		local groupFriends = self.groupedFriends and self.groupedFriends[groupId]
		if groupFriends and self:OptimizedGroupToggle(groupId, not newCollapsed, groupFriends) then
			return
		end
		self.lastBuildSignature = nil
		self:RenderDisplay()
		return
	end

	local Groups = GetGroups()
	if not Groups then
		return
	end

	-- PERFY OPTIMIZATION: Direct cache access
	-- Handle Accordion Mode
	-- Note: We do this before the main toggle to clear others
	local accordionMode = self.settingsCache.accordionGroups or false
	local needsFullRefresh = false

	if accordionMode then
		local group = Groups:Get(groupId)
		-- If we are expanding a closed group
		if group and group.collapsed then
			needsFullRefresh = Groups.SetSmartGroupsCollapsed and Groups:SetSmartGroupsCollapsed(true)
			if Groups.SetTagGroupsCollapsed and Groups:SetTagGroupsCollapsed(true) then needsFullRefresh = true end
			for gid, gData in pairs(Groups.groups) do
				if gid ~= groupId and not gData.collapsed then
					-- Force collapse, suppress update
					Groups:SetCollapsed(gid, true, true)
					needsFullRefresh = true -- Multiple changes, safer to full refresh
				end
			end
		end
	end

	-- Toggle the target group, suppress native update
	local toggled = Groups:Toggle(groupId, true)
	if toggled and not needsFullRefresh and self:OptimizedGroupToggle(groupId, not Groups:Get(groupId).collapsed) then
		return
	end
	if toggled or needsFullRefresh then
		-- Collapse state affects rows only. Core verifies freshness before reuse.
		self.lastBuildSignature = nil
		BFL:ForceRefreshFriendsList(true)
	end
end

-- Create a new custom group
function FriendsList:CreateGroup(groupName, friendUID, expectedGroupKey)
	local Groups = GetGroups()
	if not Groups then
		return false, "Groups module not available"
	end
	local DB = GetDB()
	if friendUID and DB and not DB:RequireFriendGroupKey(friendUID, expectedGroupKey) then return false end

	local success, result = Groups:Create(groupName)
	if success then
		local assigned = friendUID and Groups:ToggleFriendInGroup(friendUID, result, expectedGroupKey)
		self:SyncGroups()
		BFL:ForceRefreshFriendsList()
		local hints = BFL:GetInteractionModule("NewGroupHints")
		if hints then hints:OnCreated(self, assigned and friendUID or nil) end
	end

	return success, result
end

-- Rename a group
function FriendsList:RenameGroup(groupId, newName)
	local Groups = GetGroups()
	if not Groups then
		return false, "Groups module not available"
	end

	local success, err = Groups:Rename(groupId, newName)
	if success then
		self:SyncGroups()
		BFL:ForceRefreshFriendsList()
	end

	return success, err
end

-- Open color picker for a group
function FriendsList:OpenColorPicker(groupId)
	local Groups = GetGroups()
	if not Groups then
		return
	end

	local group = Groups:Get(groupId)
	if not group then
		return
	end

	local r, g, b, a = 1, 1, 1, 1
	if group.color then
		r = group.color.r or 1
		g = group.color.g or 1
		b = group.color.b or 1
		a = group.color.a or 1 -- Fix #34: Alpha support
	end

	local info = {
		swatchFunc = function()
			local newR, newG, newB = ColorPickerFrame:GetColorRGB()
			local newA = ColorPickerFrame:GetColorAlpha() or 1 -- Fix #34
			Groups:SetColor(groupId, newR, newG, newB, newA)
			BFL:ForceRefreshFriendsList()
		end,
		opacityFunc = function() -- Fix #34: Update on alpha slider change
			local newR, newG, newB = ColorPickerFrame:GetColorRGB()
			local newA = ColorPickerFrame:GetColorAlpha() or 1
			Groups:SetColor(groupId, newR, newG, newB, newA)
			BFL:ForceRefreshFriendsList()
		end,
		cancelFunc = function(previousValues)
			if previousValues then
				local prevA = previousValues.a or 1 -- Fix #34
				Groups:SetColor(groupId, previousValues.r, previousValues.g, previousValues.b, prevA)
				BFL:ForceRefreshFriendsList()
			end
		end,
		r = r,
		g = g,
		b = b,
		opacity = a, -- Fix #34
		hasOpacity = true, -- Fix #34: Enable alpha slider
	}

	ColorPickerFrame:SetupColorPickerAndShow(info)
end

-- Delete a group
function FriendsList:DeleteGroup(groupId)
	local Groups = GetGroups()
	if not Groups then
		return false, "Groups module not available"
	end

	local success, err = Groups:Delete(groupId)
	if success then
		self:SyncGroups()
		BFL:ForceRefreshFriendsList()
	end

	return success, err
end

function FriendsList:IsInviteTargetInGroup(characterName, realmName, guid)
	if (BFL.IsSecret and BFL:IsSecret(characterName)) or type(characterName) ~= "string" then return false end
	if type(guid) == "string" and guid ~= "" and BFL.IsGUIDInGroup then
		local grouped = BFL.IsGUIDInGroup(guid, LE_PARTY_CATEGORY_HOME)
		if BFL:IsSecret(grouped) or grouped then return true end
	end
	local target = BFL.NormalizePlayerIdentityName(characterName, not BFL.IsForever and realmName or nil)
	if not target then return false end
	target = target:lower()
	local function Matches(unit)
		local fullName = BFL.GetUnmodifiedUnitFullName and BFL.GetUnmodifiedUnitFullName(unit)
		if not fullName and UnitName then
			local first, surname = UnitName(unit)
			if not (BFL.IsSecret and (BFL:IsSecret(first) or BFL:IsSecret(surname))) then
				fullName = BFL.NormalizePlayerIdentityName(first, surname)
			end
		end
		fullName = BFL.NormalizePlayerIdentityName(fullName)
		return fullName ~= nil and fullName:lower() == target
	end
	if Matches("player") then return true end
	local count = GetNumGroupMembers and GetNumGroupMembers() or 0
	if (BFL.IsSecret and BFL:IsSecret(count)) or type(count) ~= "number"
		or count < 0 or count >= math.huge or count % 1 ~= 0 then return false end
	local raid = IsInRaid and IsInRaid()
	if BFL.IsSecret and BFL:IsSecret(raid) then return false end
	for index = 1, count do
		if Matches((raid and "raid" or "party") .. index) then return true end
	end
	return false
end

-- Count and dispatch must choose the same eligible character. Prefer the
-- focused login, then consider other compatible logins on the same account.
function FriendsList:GetGroupInviteTarget(friend)
	if self.filterMode == "invitable" then
		local eligible, game = self:GetInvitableFilterTarget(friend)
		if not eligible then return end
		local identity = BFL.FriendActions.Capture(friend)
		if identity and identity.kind == "wow" and not game then return identity end
		if identity and identity.kind == "bnet" and game then return identity, game.gameAccountID, game.playerGuid end
		return
	end
	if not friend.connected then return end
	local identity = BFL.FriendActions.Capture(friend)
	if not identity then return end
	if identity.kind == "wow" then
		if not self:IsInviteTargetInGroup(identity.name, nil, identity.guid) then return identity end
		return
	end
	if not friend.canInvite or not self:IsReadableInviteRecord(friend.invitableAccounts) then return end
	local primaryID = self:GetReadableInviteField(friend.gameAccountInfo, "gameAccountID")
	for pass = 1, 2 do
		for _, account in ipairs(friend.invitableAccounts) do
			local id = self:GetReadableInviteField(account, "gameAccountID")
			if id and (id == primaryID) == (pass == 1)
				and self:GetGameAccountInviteRestriction(account) == INVITE_RESTRICTION_NONE then
				local name = self:GetReadableInviteField(account, "characterName")
				local realm = self:GetReadableInviteField(account, "realmName")
				local guid = self:GetReadableInviteField(account, "playerGuid")
				if type(name) == "string" and name ~= "" and not self:IsInviteTargetInGroup(name, realm, guid) then
					return identity, id, guid
				end
			end
		end
	end
end

do
	-- A selection can only invite to the current group. It cannot convert the
	-- party or turn a direct invite into a request to join another player's group.
	local function SelectionInviteSlots(readOnly)
		if not GetNumGroupMembers or not IsInRaid or (not readOnly and InCombatLockdown and InCombatLockdown()) then return 0 end
		local members = GetNumGroupMembers(LE_PARTY_CATEGORY_HOME)
		local raid = IsInRaid(LE_PARTY_CATEGORY_HOME)
		if BFL:IsSecret(members) or BFL:IsSecret(raid) or type(members) ~= "number"
			or members < 0 or members % 1 ~= 0 or type(raid) ~= "boolean" then return 0 end
		if C_PartyInfo and C_PartyInfo.IsPartyFull then
			local full = C_PartyInfo.IsPartyFull(LE_PARTY_CATEGORY_HOME)
			if BFL:IsSecret(full) or full ~= false then return 0 end
		end
		local canInvite = C_PartyInfo and C_PartyInfo.CanInvite or CanGroupInvite
		if canInvite then
			local allowed = canInvite()
			if BFL:IsSecret(allowed) or allowed ~= true then return 0 end
		elseif members > 0 then
			local leader = UnitIsGroupLeader and UnitIsGroupLeader("player", LE_PARTY_CATEGORY_HOME)
			local assistant = UnitIsGroupAssistant and UnitIsGroupAssistant("player", LE_PARTY_CATEGORY_HOME)
			if (BFL:IsSecret(leader) or not leader) and (BFL:IsSecret(assistant) or not assistant) then return 0 end
		end
		return math.max(0, (raid and 40 or 5) - math.max(1, members))
	end

	local function CanSendSelectionInvite(list, name, realm, guid)
		if list:IsInviteTargetInGroup(name, realm, guid) then return false end
		if not GetDisplayedInviteType then return true end
		local ok, action = pcall(GetDisplayedInviteType, guid)
		return ok and not BFL:IsSecret(action) and (action == "INVITE" or action == "INVITE_CROSS_FACTION")
	end

	local function SelectionGameName(list, game)
		local name = list:GetReadableInviteField(game, "characterName")
		local realm = not BFL.IsForever and list:GetReadableInviteField(game, "realmName") or nil
		if type(name) ~= "string" or name == "" then return end
		if not BFL.IsForever and (not realm or realm == "") and not name:find("-", 1, true) then return end
		return BFL.NormalizePlayerIdentityName(name, realm)
	end

	-- A filter uses only the supplied roster or broker snapshot. Never resolve
	-- live identities or start the action/confirmation path during a list scan.
	local function IsFilterTarget(list, name, guid)
		if type(name) ~= "string" or name == "" or BFL:IsSecret(guid) then return false end
		if guid ~= nil then
			if type(guid) ~= "string" or guid == "" then return false end
			local player = UnitGUID and UnitGUID("player")
			if BFL:IsSecret(player) or guid == player then return false end
		end
		return CanSendSelectionInvite(list, name, nil, guid)
	end

	local function IsFilterAccount(list, game)
		if list:GetGameAccountInviteRestriction(game) ~= INVITE_RESTRICTION_NONE
			or game.isInCurrentRegion ~= true or BFL:IsSecret(game.hasCompatibleRuleSetForParty)
			or BFL:IsSecret(game.realmName) then return false end
		local guid = game.playerGuid ~= "" and game.playerGuid or nil
		return IsFilterTarget(list, SelectionGameName(list, game), guid), guid
	end

	function FriendsList:HasInviteFilterCapacity()
		return SelectionInviteSlots(true) > 0
	end

	function FriendsList:CanInviteFilteredAccount(game, displayedFriend)
		if not self:HasInviteFilterCapacity() or not IsFilterAccount(self, game) then return false end
		if not displayedFriend then return true end
		-- A fresh login must not inherit the click on a previously displayed character.
		local accounts = self:GetReadableInviteField(displayedFriend, "invitableAccounts")
		if not self:IsReadableInviteRecord(accounts) then return false end
		for _, shown in ipairs(accounts) do
			if self:GetReadableInviteField(shown, "gameAccountID") == game.gameAccountID
				and not BFL:IsSecret(shown.playerGuid) and shown.playerGuid == game.playerGuid then return true end
		end
		return false
	end

	function FriendsList:GetInvitableFilterTarget(friend)
		if not self:IsReadableInviteRecord(friend) or BFL:IsSecret(friend.connected) or friend.connected ~= true
			or BFL:IsSecret(friend.bflSelf) or friend.bflSelf or BFL:IsSecret(friend.bflFriendAction)
			or friend.bflFriendAction == false or BFL:IsSecret(friend.type) or not self:HasInviteFilterCapacity() then return false end
		if friend.type == "wow" then
			local name = self:GetReadableInviteField(friend, "fullName") or self:GetReadableInviteField(friend, "name")
			local guid = self:GetReadableInviteField(friend, "guid")
			return guid ~= nil and IsFilterTarget(self, name, guid)
		end
		if friend.type ~= "bnet" or BFL:IsSecret(friend.canInvite) or friend.canInvite == false then return false end
		-- The roster has already narrowed the list. A broker row can instead
		-- carry raw game accounts, or just a single focused presence.
		local accounts = friend.invitableAccounts
		if BFL:IsSecret(accounts) then return false end
		if accounts == nil then accounts = friend.gameAccounts end
		if BFL:IsSecret(accounts) then return false end
		local primary = friend.gameAccountInfo
		if accounts == nil then
			local allowed, guid = IsFilterAccount(self, primary)
			if allowed and (guid or self:GetReadableInviteField(friend, "numGameAccounts") == 1) then return true, primary end
		elseif self:IsReadableInviteRecord(accounts) then
			local primaryID = self:GetReadableInviteField(primary, "gameAccountID")
			local unpinned, count = nil, 0
			for pass = 1, 2 do
				for _, game in ipairs(accounts) do
					local id = self:GetReadableInviteField(game, "gameAccountID")
					if id and (id == primaryID) == (pass == 1) then
						local allowed, guid = IsFilterAccount(self, game)
						if allowed and guid then return true, game end
						if allowed then unpinned, count = game, count + 1 end
					end
				end
			end
			-- Retail also permits a single unambiguous account-only invitation.
			if count == 1 then return true, unpinned end
		end
		return false
	end

	local function GetSelectionInvite(list, friend, preview)
		if list:GetReadableInviteField(friend, "connected") ~= true then return end
		local identity = BFL.FriendActions.Capture(friend)
		if not identity then return end
		if identity.kind == "wow" then
			local current = BFL.FriendActions.Resolve(identity)
			if list:GetReadableInviteField(current, "connected") ~= true or BFL:IsSecret(current.guid) then return end
			if BFL.IsForever and (BFL.GetForeverRulesetInviteRestriction(friend) or BFL.GetForeverRulesetInviteRestriction(current)) then return end
			local name = BFL:NormalizeWoWFriendName(identity.name)
			local guid = list:GetReadableInviteField(current, "guid")
			if name and CanSendSelectionInvite(list, name, nil, guid) then
				return { identity = identity, name = name:lower(), guid = guid }
			end
			return
		end

		local visible = list:GetReadableInviteField(friend, "invitableAccounts")
		if list:GetReadableInviteField(friend, "canInvite") ~= true or not list:IsReadableInviteRecord(visible) then return end
		local account, index = BFL.FriendActions.ResolveBNetIndex(identity, not preview)
		if not index then return end
		local indexed = C_BattleNet and C_BattleNet.GetFriendNumGameAccounts and C_BattleNet.GetFriendGameAccountInfo
		local count = 1
		if indexed then count = C_BattleNet.GetFriendNumGameAccounts(index) end
		if BFL:IsSecret(count) or type(count) ~= "number" or count < 1 or count % 1 ~= 0 then return end
		local target
		for i = 1, count do
			local game
			if indexed then game = indexed(index, i) else game = account.gameAccountInfo end
			if not list:IsReadableInviteRecord(game) then return end
			if list:GetGameAccountInviteRestriction(game) == INVITE_RESTRICTION_NONE then
				local name = SelectionGameName(list, game)
				if not name then return end
				local guid = game.playerGuid
				if CanSendSelectionInvite(list, name, nil, guid) then
					-- There is no character picker in the selection menu.
					if target then return nil, "ambiguous" end
					target = { identity = identity, gameID = game.gameAccountID, guid = guid, name = name:lower(), game = game }
				end
			end
		end
		if not target then return end
		if identity.title or identity.groupKey then
			local primary = list:GetReadableInviteField(account, "gameAccountInfo")
			if list:GetReadableInviteField(primary, "gameAccountID") ~= target.gameID
				or list:GetReadableInviteField(primary, "playerGuid") ~= target.guid then return end
		end
		local _, verifiedIndex = BFL.FriendActions.ResolveBNetIndex(identity, false)
		if index ~= verifiedIndex then return end
		if BFL.IsForever then
			local allowed, _, fresh = BFL.ValidateForeverInviteTarget(target.game)
			local name = allowed and SelectionGameName(list, fresh)
			if not name or name:lower() ~= target.name then return end
		end
		-- A newly logged-in character must not inherit the original selection.
		for _, game in ipairs(visible) do
			if list:GetReadableInviteField(game, "gameAccountID") == target.gameID then
				local previous = SelectionGameName(list, game)
				if previous and previous:lower() == target.name and list:GetReadableInviteField(game, "playerGuid") == target.guid then
					return target
				end
			end
		end
	end

	function FriendsList:InviteSelectedFriends(selected, preview, plan)
		local slots = SelectionInviteSlots()
		if not self:IsReadableInviteRecord(selected) then return 0, {} end
		if slots == 0 then return 0, {}, { capacity = #selected, ambiguous = 0, unavailable = 0 } end
		if preview then
			local invitations, accounts, names, guids = {}, {}, {}, {}
			local skipped = { capacity = 0, ambiguous = 0, unavailable = 0 }
			for _, friend in ipairs(selected) do
				local uid = self:GetReadableInviteField(friend, "uid")
				local target, reason
				if type(uid) == "string" and uid ~= "" then target, reason = GetSelectionInvite(self, friend, true) end
				if target and not accounts[target.identity.id] and not names[target.name] and not guids[target.guid] then
					if target.identity.id then accounts[target.identity.id] = true end
					if target.guid and target.guid ~= "" then guids[target.guid] = true end
					names[target.name] = true
					-- The roster and game records can be recycled while the menu stays open.
					target.uid, target.game = uid, nil
					invitations[#invitations + 1] = target
					if #invitations == slots then
						skipped.capacity = #selected - #invitations - skipped.ambiguous - skipped.unavailable
						break
					end
				elseif reason == "ambiguous" or target then
					skipped.ambiguous = skipped.ambiguous + 1
				else
					skipped.unavailable = skipped.unavailable + 1
				end
			end
			return #invitations, invitations, skipped
		end

		if not self:IsReadableInviteRecord(plan) then return 0 end
		local selectedByUID = {}
		for _, friend in ipairs(selected) do
			local uid = self:GetReadableInviteField(friend, "uid")
			if type(uid) == "string" then selectedByUID[uid] = friend end
		end
		-- Recheck each original target immediately before dispatch. Never fill
		-- a vacant slot with another character or a newly available friend.
		local sent = 0
		for _, target in ipairs(plan) do
			if sent >= slots or SelectionInviteSlots() == 0 then break end
			local friend = selectedByUID[target.uid]
			local current = self:GetReadableInviteField(friend, "uid") == target.uid and GetSelectionInvite(self, friend, false)
			if current and BFL.FriendActions.Same(current.identity, target.identity)
				and current.gameID == target.gameID and current.guid == target.guid and current.name == target.name then
				local dispatched
				if target.gameID then
					dispatched = BFL.BNInviteFriend(target.gameID)
				else
					dispatched = BFL.InviteUnit(target.identity.name)
				end
				if dispatched then sent = sent + 1 end
			end
		end
		return sent
	end
end

function FriendsList:GetInvitableCount(groupId)
	if not GetDB() then return 0 end
	local count = 0
	for _, friend in ipairs(self:GetFriendsForGroup(groupId)) do
		if self:GetGroupInviteTarget(friend) then count = count + 1 end
	end
	return count
end

function FriendsList:InviteGroupToParty(groupId)
	if not GetDB() then return end
	local directOnly = self.filterMode == "invitable"
	local inviteCandidates = {}
	for _, friend in ipairs(self:GetFriendsForGroup(groupId)) do
		local identity, gameID, guid = self:GetGroupInviteTarget(friend)
		if identity then
			inviteCandidates[#inviteCandidates + 1] = { identity = identity, gameID = gameID, guid = guid }
		end
	end

	if #inviteCandidates == 0 then
		AddChatMessage(BFL.L.MSG_NO_FRIENDS_AVAILABLE)
		return
	end

	-- 2. Check Group Status & Raid Conversion
	local numGroupMembers = GetNumGroupMembers()
	if numGroupMembers == 0 then
		numGroupMembers = 1
	end -- Self count is 1 if solo

	local totalSize = numGroupMembers + #inviteCandidates

	if not IsInRaid() and totalSize > 5 then
		-- Need to convert to raid
		if BFL:IsActionRestricted() then
			UIErrorsFrame:AddMessage(ERR_AFFECTING_COMBAT, 1.0, 0.1, 0.1, 1.0)
			return
		end
		AddChatMessage(BFL.L.MSG_INVITE_CONVERT_RAID)
		if BFL.ConvertToRaid then
			BFL.ConvertToRaid()
		end
	end

	-- 3. Check Raid Cap (40)
	local raidCap = 40
	local inviteLimit = #inviteCandidates

	if totalSize > raidCap then
		AddChatMessage(string.format(BFL.L.MSG_INVITE_RAID_FULL, raidCap))
		inviteLimit = raidCap - numGroupMembers
		if inviteLimit < 0 then
			inviteLimit = 0
		end
	end

	-- 4. Execute Invites
	local inviteCount = 0
	for i = 1, inviteLimit do
		local candidate = inviteCandidates[i]
		local identity = candidate.identity
		if identity.kind == "bnet" then
			local current = BFL.FriendActions.ResolveInvitableGameAccount(identity, candidate.gameID, candidate.guid)
			if current and BFL.IsForever then
				local allowed, _, fresh = BFL.ValidateForeverInviteTarget(current)
				current = allowed and fresh or nil
			end
			if current and directOnly and (not self:CanInviteFilteredAccount(current)
				or current.playerGuid ~= candidate.guid) then current = nil end
			if current and (directOnly or self:GetGameAccountInviteRestriction(current) == INVITE_RESTRICTION_NONE) then
				BFL.BNInviteFriend(current.gameAccountID)
				inviteCount = inviteCount + 1
			end
		else
			local current = BFL.FriendActions.Resolve(identity)
			if current and (not directOnly or self:GetInvitableFilterTarget({
				type = "wow", name = current.name, connected = current.connected, guid = current.guid,
			})) then
				BFL.InviteUnit(identity.name)
				inviteCount = inviteCount + 1
			end
		end
	end

	if inviteCount > 0 then
		AddChatMessage(string.format(BFL.L.MSG_INVITE_COUNT, inviteCount))
	end
end

-- Toggle friend in group
function FriendsList:ToggleFriendInGroup(friendUID, groupId)
	local Groups = GetGroups()
	if not Groups then return end
	Groups:ToggleFriendInGroup(friendUID, groupId)
	self:RenderDisplay()
	return Groups:IsFriendInGroup(friendUID, groupId)
end

-- Check if friend is in group
function FriendsList:IsFriendInGroup(friendUID, groupId)
	local DB = GetDB()
	return DB and DB:IsFriendInGroup(friendUID, groupId) or false
end

-- Remove friend from group
function FriendsList:RemoveFriendFromGroup(friendUID, groupId)
	local DB = GetDB()
	if DB and DB:RemoveFriendFromGroup(friendUID, groupId) then self:RenderDisplay() end
end

-- ========================================
-- Friends Display Rendering
-- ========================================

-- Helper to compare element data for structural equivalence
local function CompareElementData(a, b)
	if not a or not b then
		return false
	end
	if a.buttonType ~= b.buttonType then
		return false
	end

	if a.buttonType == BUTTON_TYPE_FRIEND then
		-- FIX (Fehlerklasse 4): Use UID comparison instead of reference comparison
		-- Object Pooling recycles friend tables, so reference equality is unreliable
		-- (same table can hold different friend data after wipe+refill)
		if a.friend and b.friend then
			return a.friend.uid == b.friend.uid and a.groupId == b.groupId
		end
		return false
	elseif a.buttonType == BUTTON_TYPE_GROUP_HEADER then
		-- For headers, we check ID and if collapsed state matches
		-- Counts might change, but that's a property update, not a structure update
		return a.groupId == b.groupId and a.collapsed == b.collapsed
	elseif a.buttonType == BUTTON_TYPE_INVITE then
		return a.inviteIndex == b.inviteIndex
	elseif a.buttonType == BUTTON_TYPE_VIEW_NOTICE then
		return a.similar == b.similar and a.reset == b.reset and a.hiddenCount == b.hiddenCount
	elseif a.buttonType == BUTTON_TYPE_SELF then
		return true -- Always matches, content updated dynamically
	end
end

-- Friends Display Rendering
function FriendsList:RenderDisplay(ignoreVisibility, reopening, snapshotUnchanged)
	if self.backgroundRoster then
		needsRenderOnShow = true
		return
	end
	if self.styleRefreshTimer then
		self.styleRefreshIgnoreVisibility = self.styleRefreshIgnoreVisibility or ignoreVisibility
		return
	end

	if not BetterFriendsFrame or not self.RenderDisplayRows
		or (not BetterFriendsFrame:IsShown() and (not ignoreVisibility or self.windowPresentationReleased)) then
		needsRenderOnShow = true
		return
	end

	local tableView = BFL:GetModule("TableView")
	if tableView and tableView:DeferOpeningRender(ignoreVisibility) then
		return true -- The opening batch owns the pending row render and skin update.
	end
	if BFL.deferringFriendsOpenDisplay and not ignoreVisibility and not self.settingsSample then
		needsRenderOnShow = true
		return true
	end

	-- Keep layout (SearchBox) in sync before visible or explicitly forced renders.
	self:UpdateScrollBoxExtent()

	-- Skip update if Friends list elements are hidden (means we're on another tab)
	if BetterFriendsFrame.ScrollFrame and not BetterFriendsFrame.ScrollFrame:IsShown() and not ignoreVisibility then
		needsRenderOnShow = true
		return
	end

	-- Skip update if we're not on the Friends tab (tab 1)
	if BetterFriendsFrame.FriendsTabHeader then
		local selectedTab = PanelTemplates_GetSelectedTab(BetterFriendsFrame.FriendsTabHeader)
		if selectedTab and selectedTab ~= 1 then
			needsRenderOnShow = true
			return
		end
	end

	if not BFL.IsClassic and self.friendsWindowOwner == BetterFriendsFrame and not self:EnsureFriendsViewport(BetterFriendsFrame) then
		needsRenderOnShow = true
		return
	end
	-- Clear dirty flag since we're rendering now
	needsRenderOnShow = false

	return self:RenderDisplayRows(ignoreVisibility, reopening, snapshotUnchanged, tableView)
end

-- Check if render is needed (called when frame is shown)
function FriendsList:NeedsRenderOnShow()
	return needsRenderOnShow
end

-- ========================================
-- Button Update Functions (called by ScrollBox Factory)
-- ========================================

local function SetAllGroupsCollapsed(collapsed)
	local Groups, DB = GetGroups(), GetDB()
	if not (Groups and Groups.groups and DB) then return end
	for groupId in pairs(Groups.groups) do
		Groups:SetCollapsed(groupId, collapsed, true)
	end

	if Groups.SetSmartGroupsCollapsed then Groups:SetSmartGroupsCollapsed(collapsed) end
	local FriendTags = BFL:GetModule("FriendTags")
	if FriendTags then
		for _, group in ipairs(FriendTags:GetDynamicGroups()) do
			DB:SetGroupState(group.id, collapsed)
		end
	end
	FriendsList.lastBuildSignature = nil
	FriendsList:RenderDisplay()
end

local function AddGroupCollapseMenuItems(items)
	table.insert(items, {
		type = "divider",
	})
	table.insert(items, {
		text = BFL.L.MENU_COLLAPSE_ALL,
		func = function() SetAllGroupsCollapsed(true) end,
	})
	table.insert(items, {
		text = BFL.L.MENU_EXPAND_ALL,
		func = function() SetAllGroupsCollapsed(false) end,
	})
end

local function AddRecentlyAddedMenuItems(items, Groups)
	local RecentlyAddedModule = BFL:GetModule("RecentlyAdded")
	if not RecentlyAddedModule then
		return
	end

	local recentUIDs = RecentlyAddedModule:GetAllRecentFriendUIDs()
	if not recentUIDs or #recentUIDs == 0 then
		return
	end

	local customGroups = {}
	local allGroups = Groups and Groups:GetAll()
	for gid, gData in pairs(allGroups or {}) do
		if not gData.builtin then
			table.insert(customGroups, { id = gid, data = gData })
		end
	end

	if #customGroups > 0 then
		table.sort(customGroups, function(a, b)
			return (a.data.order or 0) < (b.data.order or 0)
		end)

		local children = {}
		for _, customGroup in ipairs(customGroups) do
			local targetGroupId = customGroup.id
			table.insert(children, {
				text = customGroup.data.name,
				func = function()
					local DB = BFL:GetModule("DB")
					if DB then
						for _, uid in ipairs(recentUIDs) do
							if not DB:IsFriendInGroup(uid, targetGroupId) then
								DB:AddFriendToGroup(uid, targetGroupId)
							end
						end
					end
					BFL:ForceRefreshFriendsList()
				end,
			})
		end

		table.insert(items, {
			text = BFL.L.MENU_ADD_ALL_TO_GROUP or "Add All to Group",
			children = children,
		})
	end

	table.insert(items, {
		text = BFL.L.MENU_CLEAR_ALL_RECENTLY_ADDED or "Clear All",
		func = function()
			RecentlyAddedModule:ClearAll()
			BFL:ForceRefreshFriendsList()
		end,
	})
end

local function BuildGroupHeaderMenuItems(groupId, includeDelete)
	local Groups = GetGroups()
	local groupData = Groups and Groups:Get(groupId)
	if not groupData then
		return {}
	end

	local items = {
		{
			type = "title",
			text = groupData.name,
		},
		{
			text = BFL.L.MENU_CREATE_GROUP,
			func = function() BFL.ShowInputDialog("BETTER_FRIENDLIST_CREATE_GROUP") end,
		},
		{
			text = BFL.L.MENU_RENAME_GROUP,
			func = function()
				BFL.ShowInputDialog("BETTER_FRIENDLIST_RENAME_GROUP", nil, nil, groupId)
			end,
		},
		{
			text = BFL.L.MENU_CHANGE_COLOR,
			func = function()
				FriendsList:OpenColorPicker(groupId)
			end,
		},
	}

	if includeDelete then
		table.insert(items, {
			text = BFL.L.MENU_DELETE_GROUP,
			func = function()
				BFL.ShowInteractionPopup("BETTER_FRIENDLIST_DELETE_GROUP", nil, nil, groupId)
			end,
		})
	end

	local invitableCount = FriendsList:GetInvitableCount(groupId)
	if invitableCount > 0 then
		if includeDelete then
			table.insert(items, {
				type = "divider",
			})
		end
		table.insert(items, {
			text = BFL.L.MENU_INVITE_GROUP .. " (" .. invitableCount .. ")",
			func = function()
				FriendsList:InviteGroupToParty(groupId)
			end,
		})
	end

	if groupId == "recentlyadded" then
		AddRecentlyAddedMenuItems(items, Groups)
	end

	AddGroupCollapseMenuItems(items)
	return items
end

-- Update group header button (NEW - Phase 1)

function FriendsList:UpdateGroupHeaderButton(button, elementData)
	local renderer = self.windowRenderer
	if not renderer then
		if not BFL:LoadDeferredViews() then return end
		renderer = self.windowRenderer
	end
	return renderer.UpdateGroupHeaderButton(self, button, elementData)
end

-- ========================================
-- Friend Button Update (ScrollBox Factory Callback)
-- ========================================

-- ========================================
-- Drag & Drop Handlers (Hoisted - Phase 9.2)
-- ========================================

do
	local function FindFriendDropTarget(button)
		local groups = GetGroups()
		if not groups then return end
		local groupsByID = groups:GetAll()
		local frames = FriendsList.classicHeaderPool
		if not frames then
			local scrollBox = FriendsList.scrollBox
			if not scrollBox then
				local parent = button:GetParent()
				scrollBox = parent and parent:GetParent()
			end
			frames = scrollBox and scrollBox.GetFrames and scrollBox:GetFrames()
		end
		for _, frame in pairs(frames or EMPTY_TABLE) do
			local groupID = frame.groupId
			local group = groupID and groupsByID[groupID]
			if frame.dropHighlight and group and (groupID == "nogroup" or not group.builtin)
				and frame:IsVisible() and BFL:IsRegionMouseOver(frame) then
				return frame, group
			end
		end
	end

	local function ClearFriendDropHighlight(drag)
		local header = drag.header
		if not header then return end
		header.dropHighlight:Hide()
		drag.header, drag.headerGroupID = nil, nil
		if header:IsShown() and header.elementData then
			FriendsList:UpdateGroupHeaderButton(header, header.elementData)
		end
	end

	FriendsList.CancelFriendDrag = function(button)
		local drag = FriendsList.activeFriendDrag
		if not drag or drag.button ~= button then return end
		FriendsList.activeFriendDrag = nil
		button:SetScript("OnUpdate", nil)
		button.dragOverlay:Hide()
		button:SetAlpha(1.0)
		if drag.ghost then
			drag.ghost:Hide()
			drag.ghost:ClearAllPoints()
		end
		ClearFriendDropHighlight(drag)
	end

	Button_OnDragUpdate = function(button)
		local drag = FriendsList.activeFriendDrag
		if not drag or drag.button ~= button then return end
		if drag.uid ~= FriendsList:GetFriendUID(button.friendData) then
			FriendsList.CancelFriendDrag(button)
			return
		end

		local ghost = drag.ghost
		if ghost and ghost:IsShown() then
			local x, y = GetCursorPosition()
			local scale = UIParent:GetEffectiveScale()
			ghost:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 12, y / scale - 8)
		end

		local header, group = FindFriendDropTarget(button)
		local groupID = header and header.groupId
		if drag.header == header and drag.headerGroupID == groupID then return end
		ClearFriendDropHighlight(drag)
		if header then
			drag.header, drag.headerGroupID = header, groupID
			header.dropHighlight:Show()
			if groupID ~= "nogroup" then
				local text = string.format(L.HEADER_ADD_FRIEND, drag.name, group.name)
				local align = FriendsList.settingsCache and FriendsList.settingsCache.groupHeaderAlign or "LEFT"
				ApplyGroupHeaderSingleText(header, text, align, false)
			end
		end
	end

	FriendsList.ShowFriendDragGhost = (function()
		local blizzardDragBackdrop = {
			bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			edgeSize = 10,
			insets = { left = 2, right = 2, top = 2, bottom = 2 },
		}
		local skinnedDragBackdrop = {
			bgFile = "Interface\\Buttons\\WHITE8x8",
			edgeFile = "Interface\\Buttons\\WHITE8x8",
			edgeSize = 1,
		}

		local function GetDragPalette(theme)
			if theme == "elvui" then
				local skin = BFL:GetModule("ElvUISkin")
				if skin then return skin:GetSettingsSampleBackdropColors() end
			elseif theme == "ellesmereui" then
				local skin = BFL:GetModule("EllesmereUISkin")
				if skin then
					local colors = skin:GetPalette()
					return colors.control, colors.border
				end
			elseif theme == "dark" or theme == "custom" then
				local skin = BFL:GetModule("SkinEngine")
				if skin and skin.colors then return skin.colors.control, skin.colors.controlBorder end
			end
		end

		local function CopyDragStatusIcon(target, source)
			if not source or not source:IsShown() then
				target:Hide()
				return false
			end
			local atlas = source.GetAtlas and source:GetAtlas()
			if atlas then
				BFL.SetTextureOrAtlas(target, atlas)
			else
				target:SetTexture(source:GetTexture())
				target:SetTexCoord(source:GetTexCoord())
			end
			target:SetVertexColor(source:GetVertexColor())
			target:SetAlpha(source:GetAlpha())
			target:Show()
			return true
		end

		return function(self, button, name)
			local ghost = self.friendDragGhost
			if not ghost then
				ghost = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
				ghost:Hide()
				ghost:SetFrameStrata("TOOLTIP")
				ghost:EnableMouse(false)
				ghost:SetClampedToScreen(true)
				ghost.card = ghost:CreateTexture(nil, "ARTWORK", nil, -1)
				ghost.card:SetPoint("TOPLEFT", 3, -3)
				ghost.card:SetPoint("BOTTOMRIGHT", -3, 3)
				ghost.status = ghost:CreateTexture(nil, "OVERLAY")
				ghost.status:SetSize(15, 15)
				ghost.status:SetPoint("LEFT", 10, 0)
				ghost.text = ghost:CreateFontString(nil, "OVERLAY", "BetterFriendlistFriendsFontNormal")
				ghost.text:SetWordWrap(false)
				ghost.text:SetMaxLines(1)
				ghost.text:SetJustifyH("LEFT")
				self.friendDragGhost = ghost
			end

			local theme = BFL:IsElvUISkinActive() and "elvui" or BFL:GetEffectiveTheme()
			local bg, border = GetDragPalette(theme)
			ghost:SetBackdrop(bg and skinnedDragBackdrop or blizzardDragBackdrop)
			if bg and border then
				ghost:SetBackdropColor(bg[1], bg[2], bg[3], math.max(bg[4] or 1, 0.92))
				ghost:SetBackdropBorderColor(unpack(border))
				ghost.card:Hide()
			else
				ghost:SetBackdropColor(0.06, 0.05, 0.04, 0.98)
				ghost:SetBackdropBorderColor(0.74, 0.60, 0.42, 0.95)
				local rowCard = button.CardBackground
				local atlas = rowCard and rowCard.GetAtlas and rowCard:GetAtlas()
				local friend = button.friendData
				atlas = atlas or (not friend.connected and "friends-card-disabled"
					or (friend.type == "bnet" and "friends-card-battleNet" or "friends-card-default"))
				ghost.card:SetShown(BFL.SetTextureOrAtlas(ghost.card, atlas) == true)
			end

			local label = button.Name
			local font, size, flags = label:GetFont()
			SafeSetFont(ghost.text, font, size, flags)
			ghost.text:SetTextColor(label:GetTextColor())
			ghost.text:SetText(name)
			local left = CopyDragStatusIcon(ghost.status, button.status) and 32 or 12
			local maxWidth = math.max(136, math.min(380, button:GetWidth()))
			local width = math.min(maxWidth, math.max(136, math.ceil(ghost.text:GetUnboundedStringWidth()) + left + 12))
			ghost:SetSize(width, math.max(32, (size or 12) + 16))
			ghost.text:ClearAllPoints()
			ghost.text:SetPoint("LEFT", left, 0)
			ghost.text:SetPoint("RIGHT", -12, 0)
			local x, y = GetCursorPosition()
			local scale = UIParent:GetEffectiveScale()
			ghost:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 12, y / scale - 8)
			ghost:Show()
			return ghost
		end
	end)()

	Button_OnDragStart = function(button)
		local friend = button.friendData
		if FriendsList.activeFriendDrag or not friend then return end
		local uid = FriendsList:GetFriendUID(friend)
		if not uid or uid ~= button.bflGroupActionUID then return end

		local groupKey = button.bflGroupActionKey
		if groupKey ~= nil then
			-- Check the displayed link before accepting a drag against the live roster.
			local db = GetDB()
			if not db or not db:RequireFriendGroupKey(uid, groupKey) then return end
		end

		local name = button.Name and button.Name:GetText()
		if BFL:IsSecret(name) or type(name) ~= "string" or name == "" then
			name = FriendsList:GetDisplayName(friend)
		end
		if BFL:IsSecret(name) then name = UNKNOWN or "" end
		local ghost = FriendsList:ShowFriendDragGhost(button, name)
		FriendsList.activeFriendDrag = { button = button, uid = uid, key = groupKey, name = name, ghost = ghost }
		local overlay = button.dragOverlay
		if not overlay then
			overlay = button:CreateTexture(nil, "OVERLAY")
			overlay:SetAllPoints()
			overlay:SetColorTexture(1.0, 0.843, 0.0, 0.5)
			overlay:SetBlendMode("ADD")
			button.dragOverlay = overlay
		end
		overlay:Show()
		button:SetAlpha(0.5)
		BFL_Tooltip:Hide()
		button:SetScript("OnUpdate", Button_OnDragUpdate)
		return true
	end

	Button_OnDragStop = function(button)
		local drag = FriendsList.activeFriendDrag
		if not drag or drag.button ~= button then return end
		local header
		if button:IsVisible() and drag.uid == FriendsList:GetFriendUID(button.friendData) then
			header = FindFriendDropTarget(button)
		end
		local groupID = header and header.groupId
		FriendsList.CancelFriendDrag(button)

		local db = groupID and GetDB()
		if not db then return end
		local changed
		if groupID == "nogroup" then
			changed = db:SetFriendGroups(drag.uid, nil, true, drag.key)
		elseif IsShiftKeyDown() then
			changed = db:AddFriendToGroup(drag.uid, groupID, true, drag.key)
		else
			changed = db:SetFriendGroups(drag.uid, { groupID }, true, drag.key)
		end
		if changed then BFL:ForceRefreshFriendsList() end
	end
end

-- ========================================
-- Friend Text Optimization (Phase 21)
-- ========================================

local function ApplyLegacyClientIcon(texture, clientProgram)
	if clientProgram and BNet_GetClientTexture then
		local ok, texturePath = pcall(BNet_GetClientTexture, clientProgram)
		if ok and texturePath then
			texture:SetTexture(texturePath)
			return true
		end
	end

	if clientProgram and BNet_GetBattlenetClientAtlas and texture.SetAtlas then
		local ok, atlas = pcall(BNet_GetBattlenetClientAtlas, clientProgram)
		if ok and atlas then
			ok = pcall(texture.SetAtlas, texture, atlas, false)
			if ok then
				return true
			end
		end
	end

	texture:SetTexture("Interface\\FriendsFrame\\Battlenet-Battleneticon")
	return false
end

local function HasAssignedTexture(texture)
	if not (texture and texture.GetTexture) then
		return false
	end
	local ok, value = pcall(texture.GetTexture, texture)
	if not ok then
		return false
	end
	if issecretvalue and issecretvalue(value) then
		return true
	end
	return value ~= nil
end

local function ApplyClientIcon(texture, clientProgram, iconSize, titleIconVersion, useModernTitleIcon, previewTexture, subIcon, taleboundIcon)
	if not texture then
		return false
	end

	texture:SetTexCoord(0, 1, 0, 1)
	if iconSize then
		texture:SetSize(iconSize, iconSize)
	end

	if taleboundIcon then
		local color = BFL.ClassUtils:GetClassColorByFile("TRAVELER")
		local atlas = BFL.GetAtlasInfo(taleboundIcon)
		local file = atlas and (atlas.file or atlas.filename)
		if color and file then
			-- Trim the shop logo's transparent margins to fill the existing icon slot.
			local left, right, top, bottom = atlas.leftTexCoord, atlas.rightTexCoord, atlas.topTexCoord, atlas.bottomTexCoord
			local width, height = right - left, bottom - top
			texture:SetTexture(file)
			texture:SetTexCoord(left + width * (84 / 320), left + width * (244 / 320),
				top + height * (84 / 320), top + height * (244 / 320))
			texture:SetDesaturated(true)
			texture:SetVertexColor(color.r, color.g, color.b)
			texture.BFLTaleboundTinted = true
			texture.BFLTitleIconRequestKey = nil
			texture.BFLTitleIconAppliedKey = nil
			return true
		end
	end
	if texture.BFLTaleboundTinted then
		texture:SetDesaturated(false)
		texture:SetVertexColor(1, 1, 1)
		texture.BFLTaleboundTinted = nil
	end

	if previewTexture then
		texture.BFLTitleIconRequestKey = nil
		texture.BFLTitleIconAppliedKey = "preview:" .. previewTexture
		texture:SetTexture(nil)
		texture:SetTexture(previewTexture)
		return true
	end

	local version = titleIconVersion or (Enum and Enum.TitleIconVersion and Enum.TitleIconVersion.Small)
	subIcon = BFL.Compat.GetClientSubIcon(subIcon)
	local requestKey = clientProgram and version and (tostring(clientProgram) .. ":" .. tostring(version) .. ":" .. (subIcon or "")) or nil

	if useModernTitleIcon then
		if requestKey and texture.BFLTitleIconAppliedKey == requestKey and HasAssignedTexture(texture) then
			return true
		end
		if not (requestKey and C_Texture and C_Texture.SetTitleIconTexture and version) then
			return false
		end

		-- Match Blizzard's 12.1 friend-card implementation exactly for real
		-- Battle.net rows. Synthetic Preview rows have already returned through
		-- the deterministic local-texture branch above.
		texture.BFLTitleIconRequestKey = nil
		texture:SetTexture(nil)
		local ok = pcall(C_Texture.SetTitleIconTexture, texture, clientProgram, version, subIcon)
		if ok then
			texture.BFLTitleIconAppliedKey = requestKey
		else
			texture.BFLTitleIconAppliedKey = nil
		end
		return ok
	end

	-- A row may be recycled while the 12.1 title texture is loading. The key
	-- lets the callback reject stale results without consulting Preview Mode or
	-- treating mock rows differently from live Battle.net data.
	if requestKey and texture.BFLTitleIconAppliedKey == requestKey then
		return true
	end

	if requestKey and texture.BFLTitleIconRequestKey == requestKey then
		return true
	end

	texture.BFLTitleIconAppliedKey = nil
	texture.BFLTitleIconRequestKey = requestKey
	texture:SetTexture(nil)

	if requestKey and C_Texture and version then
		local ready = false
		if C_Texture.IsTitleIconTextureReady then
			local ok, isReady = pcall(C_Texture.IsTitleIconTextureReady, clientProgram, version, subIcon)
			ready = ok and isReady == true
		end

		if ready and C_Texture.SetTitleIconTexture then
			local ok = pcall(C_Texture.SetTitleIconTexture, texture, clientProgram, version, subIcon)
			if ok and HasAssignedTexture(texture) then
				texture.BFLTitleIconRequestKey = nil
				texture.BFLTitleIconAppliedKey = requestKey
				return true
			end
		end

		if C_Texture.GetTitleIconTexture then
			local ok = pcall(C_Texture.GetTitleIconTexture, clientProgram, version, function(success, resolvedTexture)
				if texture.BFLTitleIconRequestKey ~= requestKey then
					return
				end

				texture.BFLTitleIconRequestKey = nil
				if success and resolvedTexture then
					texture:SetTexture(resolvedTexture)
					texture.BFLTitleIconAppliedKey = requestKey
				else
					ApplyLegacyClientIcon(texture, clientProgram)
					texture.BFLTitleIconAppliedKey = requestKey
				end
				if iconSize then
					texture:SetSize(iconSize, iconSize)
				end
			end, subIcon)
			if ok then
				-- Match Blizzard's card path as well. SetTitleIconTexture can
				-- populate the region before the explicit resolver completes.
				if texture.BFLTitleIconRequestKey == requestKey and C_Texture.SetTitleIconTexture then
					pcall(C_Texture.SetTitleIconTexture, texture, clientProgram, version, subIcon)
				end
				return true
			end
		elseif C_Texture.SetTitleIconTexture then
			local ok = pcall(C_Texture.SetTitleIconTexture, texture, clientProgram, version, subIcon)
			if ok then
				texture.BFLTitleIconRequestKey = nil
				texture.BFLTitleIconAppliedKey = requestKey
				return true
			end
		end
	end

	ApplyLegacyClientIcon(texture, clientProgram)
	texture.BFLTitleIconRequestKey = nil
	texture.BFLTitleIconAppliedKey = requestKey
	return false
end

function FriendsList:SetForeverGroupIcon(texture, size)
	local applied = ApplyClientIcon(texture, BNET_CLIENT_WOW or "WoW", size, nil, false, nil, "WoWF")
	if not applied or not HasAssignedTexture(texture) then
		texture:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\title-icon-wow")
	end
end

-- Returns an embedded texture string (|T...|t) for a game client icon, for use in text/menu labels
function BFL:GetClientEmbeddedIcon(clientProgram, size, subIcon)
	if not clientProgram then
		return ""
	end
	size = size or 16
	subIcon = BFL.Compat.GetClientSubIcon(subIcon)
	-- Retail: Use C_Texture API for proper high-res icon
	if C_Texture and C_Texture.GetTitleIconTexture and C_Texture.IsTitleIconTextureReady then
		if
			Enum
			and Enum.TitleIconVersion
			and C_Texture.IsTitleIconTextureReady(clientProgram, Enum.TitleIconVersion.Small, subIcon)
		then
			local iconStr = ""
			C_Texture.GetTitleIconTexture(clientProgram, Enum.TitleIconVersion.Small, function(success, texture)
				if success and BNet_GetClientEmbeddedTexture then
					iconStr = BNet_GetClientEmbeddedTexture(texture, size, size, 0) .. " "
				end
			end, subIcon)
			if iconStr ~= "" then
				return iconStr
			end
		end
	end

	-- Synchronous fallback for Classic or a title icon that is not ready yet.
	if BNet_GetClientTexture then
		local ok, texturePath = pcall(BNet_GetClientTexture, clientProgram)
		if ok and texturePath then
			if BNet_GetClientEmbeddedTexture then
				return BNet_GetClientEmbeddedTexture(texturePath, size, size, 0) .. " "
			else
				return "|T" .. texturePath .. ":" .. size .. ":" .. size .. ":0:0|t "
			end
		end
	end

	if BNet_GetClientEmbeddedAtlas then
		local ok, markup = pcall(BNet_GetClientEmbeddedAtlas, clientProgram, size, size, 0, 0)
		if ok and markup then
			return markup .. " "
		end
	end

	return ""
end

function FriendsList:UpdateMultiAccountRow(button, friend, availableWidth)
	local renderer = self.windowRenderer
	if not renderer then
		if not BFL:LoadDeferredViews() then return end
		renderer = self.windowRenderer
	end
	return renderer.UpdateMultiAccountRow(self, button, friend, availableWidth)
end

-- Update friend button (called by ScrollBox factory for each visible friend)
local function SetFriendStatusVisual(button, statusTexture)
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	local modern = FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive()
	local visual = statusTexture
	if modern then
		if statusTexture == "Interface\\FriendsFrame\\StatusIcon-Online" then
			visual = "friends-status-online"
		elseif statusTexture == "Interface\\FriendsFrame\\StatusIcon-Away" then
			visual = "friends-status-away"
		elseif statusTexture == "Interface\\FriendsFrame\\StatusIcon-DnD" then
			visual = "friends-status-busy"
		else
			visual = "friends-status-offline"
		end
	end

	if button.lastStatusVisual == visual and HasAssignedTexture(button.status) then
		return
	end
	if modern and BFL.SetTextureOrAtlas then
		-- The atlas entries have different native dimensions. Preserve the row's
		-- explicit square so every status remains the same size and alignment.
		BFL.SetTextureOrAtlas(button.status, visual, statusTexture, false)
	else
		button.status:SetTexture(statusTexture)
	end
	button.lastStatusVisual = visual
end

-- Table uses the same native icon and text renderers as Modern cards.
function FriendsList:SetFriendStatusVisual(button, statusTexture)
	SetFriendStatusVisual(button, statusTexture)
end

function FriendsList:SetFriendGameIcon(texture, friend, size, gameAccount)
	local account = gameAccount or friend.gameAccountInfo
	if BFL:IsSecret(account) or type(account) ~= "table" or (issecrettable and issecrettable(account)) then account = nil end
	local client = account and self:GetReadableInviteField(account, "clientProgram")
	if not client and friend.type == "wow" and friend.connected then client = BNET_CLIENT_WOW or "WoW" end
	if not client or not friend.connected then texture:Hide(); return end
	local preview
	if friend._isMock then
		preview = account and account._previewTitleIcon
		if not gameAccount then preview = friend._previewTitleIcon or preview end
	end
	local subIcon = account and BFL.Compat.GetClientSubIcon(self:GetReadableInviteField(account, "subIcon"))
	local applied = ApplyClientIcon(texture, client, size, Enum and Enum.TitleIconVersion and Enum.TitleIconVersion.Medium,
		true, preview, subIcon, BFL.Compat.GetTaleboundGameIcon(account))
	if not applied then
		texture:SetTexture(BNet_GetClientTexture and BNet_GetClientTexture(client) or "Interface\\ChatFrame\\UI-ChatIcon-WoW")
	end
	texture:SetAlpha(client == (BNET_CLIENT_WOW or "WoW") and account and self:GetReadableInviteField(account, "wowProjectID") ~= WOW_PROJECT_ID and 0.6 or 1)
	texture:Show()
end

function FriendsList:UpdateModernGameIcons(button, friend, games, badgeCounts)
	local renderer = self.windowRenderer
	if not renderer then
		if not BFL:LoadDeferredViews() then return end
		renderer = self.windowRenderer
	end
	return renderer.UpdateModernGameIcons(self, button, friend, games, badgeCounts)
end

function FriendsList:GetTableNameText(friend, separateCharacter, formattedSortKey)
	self:UpdateSettingsCache()
	self.settingsCache = self.settingsCache or {}
	if not separateCharacter then return self:GetDisplayName(friend, false, nil, formattedSortKey) end
	if friend.bflSelf then return L.FRIENDS_SELF_LABEL end
	local format = self.settingsCache.nameFormatString or "%name%"
	-- The Name cell keeps the selected primary identity. Character decoration
	-- belongs to its own column when both are visible.
	local primary = format:lower():find("%nickname%", 1, true) and "%nickname%"
		or (format:lower():find("%battletag%", 1, true) and not format:lower():find("%name%", 1, true)) and "%battletag%" or "%name%"
	return self:GetDisplayName(friend, false, primary, formattedSortKey)
end

function FriendsList:GetTableCharacterText(friend)
	self:UpdateSettingsCache()
	self.settingsCache = self.settingsCache or {}
	if friend.type == "bnet" then return self:GetDisplayName(friend, false, "%character%") end
	local character = self:GetDisplayName(friend, false, "%name%")
	if friend.connected and self.settingsCache.colorClassNames ~= false then
		local color = BFL.ClassUtils:GetClassColorByFile(GetClassFileForFriend(friend))
		if color then character = "|c" .. (color.colorStr or BFL.ClassUtils:GetClassColorHex(friend)) .. character .. "|r" end
	end
	return (self.settingsCache.showFactionIcons and self:GetFriendFactionIcon(friend) or "") .. character
end

function FriendsList:GetTableLevelText(level, connected)
	self:UpdateSettingsCache()
	self.settingsCache = self.settingsCache or {}
	if not level or level <= 0 then return "" end
	if self.settingsCache.hideMaxLevel and level == BFL.GetMaxLevel() then return "" end
	return connected and self.settingsCache.colorLevelByDifficulty ~= false and GetColoredLevelText(level) or tostring(level)
end

function FriendsList:SetButtonSelectionVisual(button, selected)
	if not button then
		return
	end
	selected = selected == true
	button.bflSelected = selected
	local highlighted = selected or button.bflNativeHover == true
	if button.SetHighlightLocked then
		button:SetHighlightLocked(highlighted)
	elseif highlighted and button.LockHighlight then
		button:LockHighlight()
	elseif not highlighted and button.UnlockHighlight then
		button:UnlockHighlight()
	elseif button.selectionHighlight then
		button.selectionHighlight:SetShown(selected)
	end
	if button.selectionHighlight then
		button.selectionHighlight:SetShown(selected)
	end
end

function FriendsList:ClearSelection()
	if self.friendSelection then return self:ResetFriendSelection() end
	local selectedButton = self.selectedButton

	-- Clear the model first so a pooled row cannot immediately restore a stale
	-- highlight while the dependent button state is being refreshed.
	self.selectedFriend = nil
	self.selectedFriendUID = nil
	self.selectedFriendAction = nil
	self.selectedButton = nil

	if selectedButton then
		self:SetButtonSelectionVisual(selectedButton, false)
	end
	if self.UpdateSendMessageButton then
		self:UpdateSendMessageButton()
	end
end

function FriendsList:BindFriendGroupAction(button, uid, note)
	local db = BFL.IsForever and GetDB()
	local key
	if db then key = db:GetTitleFriendGroupActionKey(uid, note) end
	local drag = self.activeFriendDrag
	if drag and drag.button == button and (drag.uid ~= uid or drag.key ~= key) then
		self.CancelFriendDrag(button)
	end
	button.bflGroupActionUID = uid
	button.bflGroupActionKey = key
end

function FriendsList:BindFriendRowActions(button, friend, uid)
	self:BindFriendGroupAction(button, uid, friend.rawNote)
	button.bflFriendAction = BFL.FriendActions.Capture(friend, button.bflGroupActionKey) or false
end

function FriendsList:UpdateFriendButton(button, elementData)
	local renderer = self.windowRenderer
	if not renderer then
		if not BFL:LoadDeferredViews() then return end
		renderer = self.windowRenderer
	end
	return renderer.UpdateFriendButton(self, button, elementData)
end

function FriendsList:ScheduleStyleRefresh()
	if not BFL.HasModernScrollBox or self.styleRefreshTimer then return end
	-- Layout, theme and tab selection all run before the list paints the new style.
	self.styleRefreshTimer = C_Timer.NewTimer(0, function()
		self.styleRefreshTimer = nil
		self:OnFriendsUIStyleChanged()
	end)
end

-- ========================================
-- Friend Invite Functions
-- ========================================

function FriendsList:UpdateInviteHeaderButton(button, data)
	local renderer = self.windowRenderer
	if not renderer then
		if not BFL:LoadDeferredViews() then return end
		renderer = self.windowRenderer
	end
	return renderer.UpdateInviteHeaderButton(self, button, data)
end

-- Update invite button
function FriendsList:UpdateInviteButton(button, data)
	local renderer = self.windowRenderer
	if not renderer then
		if not BFL:LoadDeferredViews() then return end
		renderer = self.windowRenderer
	end
	return renderer.UpdateInviteButton(self, button, data)
end

-- Flash invite header when new invite arrives while collapsed
function FriendsList:FlashInviteHeader()
	if not self.scrollBox then
		return
	end

	-- Get all currently visible frames from ScrollBox
	local frames = self.scrollBox:GetFrames()
	if not frames then
		return
	end

	-- Find the invite header button and flash it
	for _, frame in pairs(frames) do
		-- Check if this is an invite header button by verifying its unique children
		if frame:GetObjectType() == "Button" and frame.Text and frame.DownArrow and frame.RightArrow then
			-- Flash animation (simple alpha pulse)
			UIFrameFlash(frame, 0.5, 0.5, 2, false, 0, 0)
			break
		end
	end
end

-- ========================================
-- Event Hooks (for future Raid/QuickJoin integration)
-- ========================================
function FriendsList:FireEvent(eventName, ...) -- TODO: Implement event system for module communication
	-- This will allow Raid/QuickJoin modules to hook into friend list updates
end

-- ========================================
-- Responsive UI Functions
-- ========================================

-- Update SearchBox width dynamically based on available space

function FriendsList:CalculateFriendRowHeightForLayout(
	isModern,
	isCompactMode,
	nameSize,
	infoSize,
	infoDisabled,
	hasMultiAccountRow,
	tagExtraHeight,
	nameContentHeight,
	fullWidthTagRows
)
	local minimumHeight = isCompactMode and COMPACT_ROW_MINIMUM
		or (isModern and MODERN_ROW_MINIMUM or LEGACY_ROW_MINIMUM)
	return CalculateFriendRowHeight(
		isCompactMode,
		nameSize,
		infoSize,
		infoDisabled,
		hasMultiAccountRow,
		tagExtraHeight,
		minimumHeight,
		nameContentHeight,
		fullWidthTagRows
	)
end

function FriendsList:GetFriendControlTopOffsetForLayout(rowHeight, controlHeight, nameContentHeight, fullWidthTagRows)
	return GetFriendControlTopOffset(rowHeight, controlHeight, nameContentHeight, fullWidthTagRows)
end

function FriendsList:GetFriendControlSizesForLayout(controlLaneHeight, isModern)
	return GetFriendControlSizes(controlLaneHeight, isModern)
end

function FriendsList:GetFriendTagRowRightInsetForLayout(controlLaneHeight, isModern)
	return GetFriendTagRowRightInset(controlLaneHeight, isModern)
end

function FriendsList:GetFriendTagRowRightInset(friend)
	local settings = self.settingsCache or EMPTY_TABLE
	local isCompactMode = settings.compactMode == true
	local nameSize = self.fontCache and self.fontCache.nameSize or BASE_FONT_SIZE
	local infoSize = self.fontCache and self.fontCache.infoSize or BASE_FONT_SIZE
	local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
	local modern = FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() or false
	local minimumHeight = isCompactMode and COMPACT_ROW_MINIMUM or (modern and MODERN_ROW_MINIMUM or 34)
	local controlLaneHeight = CalculateFriendRowHeight(
		isCompactMode,
		nameSize,
		infoSize,
		settings.infoDisabled == true,
		false,
		0,
		minimumHeight
	)
	local inset = GetFriendTagRowRightInset(controlLaneHeight, modern)
	if modern and friend then
		local _, extraWidth = self:GetModernGameIcons(friend, controlLaneHeight)
		inset = inset + extraWidth
	end
	return inset
end

-- Expose the friend-row drag handlers
FriendsList.OnDragStart = Button_OnDragStart
FriendsList.OnDragStop = Button_OnDragStop
FriendsList.OnDragUpdate = Button_OnDragUpdate

-- Export module to BFL namespace (required for BFL.FriendsList access)
BFL.FriendsList = FriendsList

BFL.DeferredViewsSources = BFL.DeferredViewsSources or {}
BFL.DeferredViewsSources.FriendsList = function()
	return {
		AddGroupCollapseMenuItems = AddGroupCollapseMenuItems,
		ApplyClientIcon = ApplyClientIcon,
		ApplyGroupHeaderText = ApplyGroupHeaderText,
		ApplyModernGroupCollapseButton = ApplyModernGroupCollapseButton,
		baseFontSize = BASE_FONT_SIZE,
		BuildGroupHeaderMenuItems = BuildGroupHeaderMenuItems,
		BuildMultiAccountRowData = BuildMultiAccountRowData,
		compactRowMinimum = COMPACT_ROW_MINIMUM,
		CalculateFriendRowHeight = CalculateFriendRowHeight,
		emptyTable = EMPTY_TABLE,
		EnsureFontSet = EnsureFontSet,
		EnsureGroupHeaderFont = EnsureGroupHeaderFont,
		friendRowLineGap = FRIEND_ROW_LINE_GAP,
		friendRowVerticalPadding = FRIEND_ROW_VERTICAL_PADDING,
		friendTextBaseRightPadding = FRIEND_TEXT_BASE_RIGHT_PADDING,
		FriendButton_OnSizeChanged = FriendButton_OnSizeChanged,
		GetDB = GetDB,
		GetFavoriteIconLayout = GetFavoriteIconLayout,
		GetFontManager = GetFontManager,
		GetFriendControlSizes = GetFriendControlSizes,
		GetFriendControlTopOffset = GetFriendControlTopOffset,
		GetFriendTextRightPadding = GetFriendTextRightPadding,
		GetGroupHeaderFontString = GetGroupHeaderFontString,
		GetGroups = GetGroups,
		GetMultiAccountLineHeight = GetMultiAccountLineHeight,
		HasAssignedTexture = HasAssignedTexture,
		IsFontReady = IsFontReady,
		L = L,
		modernRowMinimum = MODERN_ROW_MINIMUM,
		SafeSetFont = SafeSetFont,
		SetFriendStatusVisual = SetFriendStatusVisual,
		SetGroupHeaderArrowTexture = SetGroupHeaderArrowTexture,
		SetTravelPassButtonTextures = SetTravelPassButtonTextures,
		ShouldShowMultiAccountRow = ShouldShowMultiAccountRow,
	}
end

BFL.DeferredViewsSources.FriendsListWindow = function()
	return {
		buttonTypeGroupHeader = BUTTON_TYPE_GROUP_HEADER,
		Button_OnDragStart = Button_OnDragStart,
		Button_OnDragStop = Button_OnDragStop,
		classicButtonHeight = CLASSIC_BUTTON_HEIGHT,
		classicCompactButtonHeight = CLASSIC_COMPACT_BUTTON_HEIGHT,
		classicMaxButtons = CLASSIC_MAX_BUTTONS,
		groupHeaderTextGap = GROUP_HEADER_TEXT_GAP,
		GetDB = GetDB,
		GetGroupHeaderFontString = GetGroupHeaderFontString,
		IsModernDropdown = IsModernDropdown,
	}
end

BFL.DeferredViewsSources.FriendsListPresentation = function()
	return {
		baseFontSize = BASE_FONT_SIZE,
		buttonTypeDivider = BUTTON_TYPE_DIVIDER,
		buttonTypeFriend = BUTTON_TYPE_FRIEND,
		buttonTypeGroupHeader = BUTTON_TYPE_GROUP_HEADER,
		buttonTypeInvite = BUTTON_TYPE_INVITE,
		buttonTypeInviteHeader = BUTTON_TYPE_INVITE_HEADER,
		buttonTypeViewNotice = BUTTON_TYPE_VIEW_NOTICE,
		buttonTypeSelf = BUTTON_TYPE_SELF,
		Button_OnDragStart = Button_OnDragStart,
		Button_OnDragStop = Button_OnDragStop,
		classicButtonHeight = CLASSIC_BUTTON_HEIGHT,
		classicCompactButtonHeight = CLASSIC_COMPACT_BUTTON_HEIGHT,
		CollectAdditionalGameAccounts = CollectAdditionalGameAccounts,
		CompareElementData = CompareElementData,
		FormatColorCode = FormatColorCode,
		FriendButton_OnSizeChanged = FriendButton_OnSizeChanged,
		GetClassFileForFriend = GetClassFileForFriend,
		GetColoredLevelText = GetColoredLevelText,
		GetDB = GetDB,
		GetFilterSortRegistry = GetFilterSortRegistry,
		GetFriendUID = GetFriendUID,
		GetItemHeight = GetItemHeight,
		HasTokenCaseInsensitive = HasTokenCaseInsensitive,
		L = L,
		ReplaceTokenCaseInsensitive = ReplaceTokenCaseInsensitive,
		ShouldShowMultiAccountRow = ShouldShowMultiAccountRow,
	}
end

function FriendsList:CreateSettingsSampleContext(parent)
	if not self.BuildSettingsSampleContext and not BFL:LoadDeferredViews() then return end
	if self.BuildSettingsSampleContext then return self:BuildSettingsSampleContext(parent) end
end

return FriendsList
