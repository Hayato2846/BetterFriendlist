-- Modules/WhoFrame.lua
-- WHO Frame System Module
-- Manages WHO search, display, sorting, and selection

local ADDON_NAME, BFL = ...
local FontManager = BFL.FontManager

-- Register Module
local WhoFrame = BFL:RegisterModule("WhoFrame", {})

-- ========================================
-- Module Dependencies
-- ========================================

-- No direct dependencies, but uses global WoW API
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

local IsModernDropdown = BFL.IsModernDropdown

local function GetAccentColor(fallbackR, fallbackG, fallbackB, fallbackA)
	if BFL.GetThemeAccentColor then
		return BFL:GetThemeAccentColor(fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1)
	end
	return fallbackR or 1, fallbackG or 0.82, fallbackB or 0, fallbackA or 1
end

-- ========================================
-- Local Variables
-- ========================================

-- WHO constants
local MAX_WHOS_FROM_SERVER = 50
local BUTTON_HEIGHT = 22 -- Increased from 16 for class icons + readability
local CLASS_ICON_SIZE = 14
local CLASS_ICON_OFFSET = 4
local NAME_OFFSET_WITH_ICON = 22 -- 4 (icon offset) + 14 (icon) + 4 (gap)
local NAME_OFFSET_WITHOUT_ICON = 6
local WHO_HEADER_INSET_X = 4
local WHO_HEADER_OVERLAP = -1
local WHO_CLASSIC_DROPDOWN_X_OFFSET = -12
local WHO_CLASSIC_DROPDOWN_VISUAL_WIDTH = 76
local WHO_CLASSIC_ELVUI_DROPDOWN_VISUAL_WIDTH = 106
local WHO_SCROLLBAR_RESERVE = 18
local LEGACY_SEARCH_BOTTOM_OFFSET = 15

local function GetWhoSearchInstructions()
	local locale = BFL.L or {}
	return locale.WHO_LIST_SEARCH_INSTRUCTIONS or SEARCH or ""
end

local WHO_QUERY_FIELDS = {
	n = "name",
	g = "guild",
	z = "zone",
	c = "class",
	r = "race",
}

local WHO_QUERY_GLOBAL_TAGS = {
	WHO_TAG_NAME = "name",
	WHO_TAG_GUILD = "guild",
	WHO_TAG_ZONE = "zone",
	WHO_TAG_CLASS = "class",
	WHO_TAG_RACE = "race",
}

local function TokenizeWhoQuery(query)
	local tokens = {}
	local position = 1
	local length = #query

	while position <= length do
		while position <= length and query:sub(position, position):match("%s") do
			position = position + 1
		end
		if position > length then
			break
		end

		local startPosition = position
		local insideQuotes = false
		while position <= length do
			local character = query:sub(position, position)
			if character == '"' then
				insideQuotes = not insideQuotes
			elseif not insideQuotes and character:match("%s") then
				break
			end
			position = position + 1
		end
		tokens[#tokens + 1] = query:sub(startPosition, position - 1)
	end

	return tokens
end

local function GetWhoQueryFieldMap()
	local fields = {}
	for tag, field in pairs(WHO_QUERY_FIELDS) do
		fields[tag] = field
	end
	for globalName, field in pairs(WHO_QUERY_GLOBAL_TAGS) do
		local localizedTag = _G[globalName]
		if type(localizedTag) == "string" then
			local tag = localizedTag:match("^%s*(.-)%-%s*$")
			if tag and tag ~= "" then
				fields[tag:lower()] = field
			end
		end
	end
	return fields
end

local function DecodeWhoQueryValue(rawValue)
	if rawValue:sub(1, 1) == '"' then
		if #rawValue < 2 or rawValue:sub(-1) ~= '"' then
			return nil
		end
		return rawValue:sub(2, -2)
	end
	if rawValue:find('"', 1, true) then
		return nil
	end
	return rawValue
end

local function GetWhoResultCounts()
	return C_FriendList.GetNumWhoResults()
end

local function GetWhoResult(index)
	return C_FriendList.GetWhoInfo(index)
end

local function GetFriendListAPI(module)
	return module._testFriendListAPI or C_FriendList
end

function WhoFrame:HasStructuredWhoFilters()
	if self._testStructuredWhoFilters ~= nil then
		return self._testStructuredWhoFilters == true
	end
	-- API presence and Blizzard-owned payloads do not prove addon access.
	-- Forever rejects addon-created tables; PTR 12.1.7 has the same restriction
	-- metadata. Enable only in tests until an in-client addon test proves access.
	return false
end

-- Production always keeps the proven two-argument call inside the user's
-- hardware event. The structured path below exists for contract tests only.
function WhoFrame:DispatchWhoRequest(text, origin, filters)
	if BFL.IsSecret and (BFL:IsSecret(text) or BFL:IsSecret(origin)) then return false end
	if text ~= nil and type(text) ~= "string" then return false end
	local requestText = text or ""
	local requestOrigin = origin
	if requestOrigin == nil and Enum and Enum.SocialWhoOrigin then
		requestOrigin = Enum.SocialWhoOrigin.Social
	end

	local testAPI = self._testFriendListAPI
	if testAPI then
		if filters and self:HasStructuredWhoFilters() then
			testAPI.SendWho(requestText, requestOrigin, filters)
		else
			testAPI.SendWho(requestText, requestOrigin)
		end
		return true
	end

	if filters and self:HasStructuredWhoFilters() then
		C_FriendList.SendWho(requestText, requestOrigin, filters)
	else
		C_FriendList.SendWho(requestText, requestOrigin)
	end
	return true
end

function WhoFrame:GetWhoClassFilters()
	if self._testWhoClassFilters then
		return self._testWhoClassFilters
	end
	if type(GetClassInfo) ~= "function" or not BFL.ClassUtils then
		return nil
	end
	local classIDs = BFL.ClassUtils:GetAvailableClassIDs()
	if not classIDs then
		return nil
	end
	local result = {}
	for _, availableID in ipairs(classIDs) do
		local infoOK, name, _classFile, classID = pcall(GetClassInfo, availableID)
		local safeInfo = not (BFL.IsSecret and (BFL:IsSecret(name) or BFL:IsSecret(classID)))
		if safeInfo then classID = classID or availableID end
		if infoOK and safeInfo and type(name) == "string" and name ~= "" and type(classID) == "number"
		then
			result[#result + 1] = { name = name, ID = classID }
		end
	end
	return result
end

function WhoFrame:GetWhoRaceFilters()
	local api = GetFriendListAPI(self)
	if not (api and type(api.GetWhoRaceFilters) == "function") then
		return nil
	end
	local ok, filters = pcall(api.GetWhoRaceFilters)
	if not ok or type(filters) ~= "table" or (BFL.IsSecret and BFL:IsSecret(filters)) then
		return nil
	end
	local result = {}
	for _, filter in ipairs(filters) do
		if type(filter) == "table"
			and type(filter.name) == "string"
			and type(filter.ID) == "number"
			and not (BFL.IsSecret and (BFL:IsSecret(filter.name) or BFL:IsSecret(filter.ID)))
		then
			result[#result + 1] = { name = filter.name, ID = filter.ID }
		end
	end
	return result
end

local function GetSelectedWhoFilterNames(selection)
	local selected = {}
	if type(selection) == "string" then
		if selection ~= "" then selected[selection] = true end
	elseif type(selection) == "table" then
		for key, value in pairs(selection) do
			local name = type(key) == "number" and value or key
			local enabled = type(key) == "number" or value == true
			if enabled and type(name) == "string" and name ~= "" then
				selected[name] = true
			end
		end
	end
	return selected
end

local function CountSelectedWhoFilters(selection)
	local count, single = 0, nil
	for name in pairs(GetSelectedWhoFilterNames(selection)) do
		count = count + 1
		single = name
	end
	return count, single
end

local function BuildExcludedWhoFilterIDs(entries, selection)
	local selectedNames = GetSelectedWhoFilterNames(selection)
	local selectedCount = 0
	for _ in pairs(selectedNames) do selectedCount = selectedCount + 1 end
	if selectedCount == 0 then
		return {}, true
	end
	if type(entries) ~= "table" then
		return {}, false
	end
	local resolvedCount = 0
	for _, entry in ipairs(entries) do
		if selectedNames[entry.name] then
			resolvedCount = resolvedCount + 1
		end
	end
	if resolvedCount ~= selectedCount then
		return {}, false
	end
	local excluded = {}
	for _, entry in ipairs(entries) do
		if not selectedNames[entry.name] then
			excluded[#excluded + 1] = entry.ID
		end
	end
	table.sort(excluded)
	return excluded, true
end

-- SendWhoFilters uses exclusion lists for class/race and an inclusion list for
-- maps. BFL currently keeps its free-text zone field, but accepts map IDs here
-- so future/native map pickers can use the same payload without another API
-- migration.
function WhoFrame:BuildStructuredWhoFilters(className, raceName, uiMapIDs)
	if not self:HasStructuredWhoFilters() then
		return nil, false, false
	end
	local classIDs, classCovered = BuildExcludedWhoFilterIDs(self:GetWhoClassFilters(), className)
	local raceIDs, raceCovered = BuildExcludedWhoFilterIDs(self:GetWhoRaceFilters(), raceName)
	local mapIDs = {}
	for _, mapID in ipairs(type(uiMapIDs) == "table" and uiMapIDs or {}) do
		if type(mapID) == "number" and not (BFL.IsSecret and BFL:IsSecret(mapID)) then
			mapIDs[#mapIDs + 1] = mapID
		end
	end
	if #classIDs == 0 and #raceIDs == 0 and #mapIDs == 0 then
		return nil, classCovered, raceCovered
	end
	return {
		classIDs = classIDs,
		raceIDs = raceIDs,
		uiMapIDs = mapIDs,
	}, classCovered, raceCovered
end

-- Zebra stripe colors
local ZEBRA_EVEN_COLOR = { r = 0.1, g = 0.1, b = 0.1, a = 0.3 }
local ZEBRA_ODD_COLOR = { r = 0, g = 0, b = 0, a = 0 }

local function ApplyZebraStripe(button, dataIndex, enabled, strength)
	if not button or not button.background then
		return
	end
	if enabled and dataIndex % 2 == 0 then
		strength = math.max(0, math.min(1, tonumber(strength) or ZEBRA_EVEN_COLOR.a))
		button.background:SetColorTexture(
			ZEBRA_EVEN_COLOR.r,
			ZEBRA_EVEN_COLOR.g,
			ZEBRA_EVEN_COLOR.b,
			strength
		)
	else
		button.background:SetColorTexture(ZEBRA_ODD_COLOR.r, ZEBRA_ODD_COLOR.g, ZEBRA_ODD_COLOR.b, ZEBRA_ODD_COLOR.a)
	end
end

-- WHO sort values
local viewState = { sortValue = 1, needsRender = false }

-- Data Provider

-- Selected WHO button

-- Font cache for performance
local cachedFontHeight = nil

local function GetClassicColumnDropdownVisualWidth()
	local isClassicElvUISkinActive = BFL.IsClassic and BFL.IsElvUISkinActive and BFL:IsElvUISkinActive()
	return isClassicElvUISkinActive and WHO_CLASSIC_ELVUI_DROPDOWN_VISUAL_WIDTH or WHO_CLASSIC_DROPDOWN_VISUAL_WIDTH
end

-- Dirty flag: Set when data changes while frame is hidden

-- Double-click tracking
local lastClickTime = 0
local lastClickButton = nil
local DOUBLE_CLICK_THRESHOLD = 0.4

-- WHO throttle constants
local WHO_COOLDOWN = 5 -- seconds between WHO queries
local WHO_TIMEOUT = 8 -- seconds to wait for WHO_LIST_UPDATE before showing timeout
local WHO_LIST_UPDATE_EVENT = "WHO_LIST_UPDATE"
local FOREVER_GROUP_FINDER_ADDON = "Blizzard_GroupFinder_VanillaStyle"

-- ========================================
-- Module Lifecycle
-- ========================================

function WhoFrame:IsAvailable()
	if BFL:IsGameRuleActive("IngameWhoListDisabled") then
		return false
	end
	return type(C_FriendList) == "table"
		and type(C_FriendList.GetNumWhoResults) == "function"
		and type(C_FriendList.GetWhoInfo) == "function"
		and type(C_FriendList.SetWhoToUi) == "function"
		and type(C_FriendList.SendWho) == "function"
end

-- EventRegistrations is a forbidden aspect on current clients. Never try to
-- clear that aspect or change native scripts/visibility if access is denied.
local function CanAccessNativeWhoEvents(frame)
	if BFL.IsSecret and BFL:IsSecret(frame) then return false end
	local ok, allowed = pcall(function()
		if type(issecrettable) == "function" then
			local secret = issecrettable(frame)
			if (BFL.IsSecret and BFL:IsSecret(secret)) or secret ~= false then return false end
		end
		if type(frame.IsForbidden) == "function" then
			local forbidden = frame:IsForbidden()
			if (BFL.IsSecret and BFL:IsSecret(forbidden)) or forbidden ~= false then return false end
		end
		local aspect = Enum and Enum.ForbiddenAspect and Enum.ForbiddenAspect.EventRegistrations
		if aspect and type(frame.HasAnyForbiddenAspects) == "function" then
			local forbidden = frame:HasAnyForbiddenAspects(aspect)
			if (BFL.IsSecret and BFL:IsSecret(forbidden)) or forbidden ~= false then return false end
		end
		return true
	end)
	return ok and allowed == true
end

function WhoFrame:ShouldOwnNativeWhoRequests()
	if BFL.AllowBlizzardFriendsFrame or not self:IsAvailable() then return false end
	if Kiosk and type(Kiosk.IsEnabled) == "function" and Kiosk.IsEnabled() then return false end
	return not BFL.ShouldInterceptNativeWhoPanel or BFL:ShouldInterceptNativeWhoPanel()
end

function WhoFrame:UsesPersistentNativeWhoIsolation()
	-- Forever's native Who view opens LFGParentFrame on every result, including
	-- late results after a timeout. Its listener must stay isolated while BFL
	-- replaces Who. Listing/Browse and native OnShow/OnHide scripts stay intact.
	return BFL.IsForever == true and self:ShouldOwnNativeWhoRequests()
end

function WhoFrame:ShowWhoResults()
	if not self:ShouldOwnNativeWhoRequests() then return false end
	-- This path only opens addon UI; HandleFriendsFrameRedirect would also hide
	-- a native FriendsFrame that happened to be visible in the secure caller.
	if BFL.ApplyBetterFriendsFrameTarget then
		BFL:ApplyBetterFriendsFrameTarget(2)
		return true
	end
	return false
end

function WhoFrame:IsNativeWhoAutoOpenActive()
	if self:UsesPersistentNativeWhoIsolation() then return true end
	local socialUI = self._testSocialUIAPI or C_SocialUI
	if type(socialUI) ~= "table" or type(socialUI.IsSystemEnabled) ~= "function" then
		return false
	end

	local ok, isEnabled = pcall(socialUI.IsSystemEnabled)
	return ok and isEnabled == false
end

function WhoFrame:SuspendNativeWhoListUpdates(nativeWhoFrame)
	if not self:IsNativeWhoAutoOpenActive() then
		return false
	end

	local frames = {}
	if nativeWhoFrame then
		frames[1] = nativeWhoFrame
	else
		if _G.FriendsFrame then
			frames[#frames + 1] = _G.FriendsFrame
		end
		if _G.LFGWhoListFrame and _G.LFGWhoListFrame ~= _G.FriendsFrame then
			frames[#frames + 1] = _G.LFGWhoListFrame
		end
	end
	self.suspendedNativeWhoListFrames = self.suspendedNativeWhoListFrames or {}
	self.suspendedNativeWhoListFrameSet = self.suspendedNativeWhoListFrameSet or {}
	local suspendedAny = false

	for _, frame in ipairs(frames) do
		if frame
			and not self.suspendedNativeWhoListFrameSet[frame]
			and CanAccessNativeWhoEvents(frame)
			and type(frame.IsEventRegistered) == "function"
			and type(frame.UnregisterEvent) == "function"
		then
			local ok, isRegistered = pcall(frame.IsEventRegistered, frame, WHO_LIST_UPDATE_EVENT)
			if ok and not (BFL.IsSecret and BFL:IsSecret(isRegistered)) and isRegistered == true then
				ok = pcall(frame.UnregisterEvent, frame, WHO_LIST_UPDATE_EVENT)
				if ok then
					self.suspendedNativeWhoListFrames[#self.suspendedNativeWhoListFrames + 1] = frame
					self.suspendedNativeWhoListFrameSet[frame] = true
					suspendedAny = true
				end
			end
		end
	end

	return suspendedAny
end

function WhoFrame:RestoreNativeWhoListUpdates()
	local frames = self.suspendedNativeWhoListFrames
	self.suspendedNativeWhoListFrames = nil
	self.suspendedNativeWhoListFrameSet = nil
	if not frames then
		return false
	end

	local restoredAny = false
	for _, frame in ipairs(frames) do
		local restored = false
		if frame and CanAccessNativeWhoEvents(frame) and type(frame.RegisterEvent) == "function" then
			local isRegistered = false
			if type(frame.IsEventRegistered) == "function" then
				local ok, registered = pcall(frame.IsEventRegistered, frame, WHO_LIST_UPDATE_EVENT)
				isRegistered = ok and not (BFL.IsSecret and BFL:IsSecret(registered)) and registered == true
			end

			if not isRegistered then
				local ok = pcall(frame.RegisterEvent, frame, WHO_LIST_UPDATE_EVENT)
				if ok and type(frame.IsEventRegistered) == "function" then
					local readOK, registered = pcall(frame.IsEventRegistered, frame, WHO_LIST_UPDATE_EVENT)
					isRegistered = readOK and not (BFL.IsSecret and BFL:IsSecret(registered)) and registered == true
				end
			end
			if isRegistered then
				restoredAny = true
				restored = true
			end
		end
		if not restored then
			-- Keep the original registration for a later permitted restore.
			self.suspendedNativeWhoListFrames = self.suspendedNativeWhoListFrames or {}
			self.suspendedNativeWhoListFrameSet = self.suspendedNativeWhoListFrameSet or {}
			self.suspendedNativeWhoListFrames[#self.suspendedNativeWhoListFrames + 1] = frame
			self.suspendedNativeWhoListFrameSet[frame] = true
		end
	end

	return restoredAny
end

function WhoFrame:OnNativeWhoListAddonLoaded(addonName, nativeWhoFrame)
	if BFL.IsForever and addonName == FOREVER_GROUP_FINDER_ADDON then
		self:InstallNativeWhoWidgetHooks()
	end
	if (addonName ~= FOREVER_GROUP_FINDER_ADDON and addonName ~= "Blizzard_FriendsFrame")
		or (not self.whoPending and not self:UsesPersistentNativeWhoIsolation())
	then
		return false
	end

	return self:SuspendNativeWhoListUpdates(nativeWhoFrame)
end

function WhoFrame:ReleaseNativeWhoRequest(requestGuard)
	if not requestGuard or self.nativeWhoRequestGuard ~= requestGuard then
		return false
	end
	self.nativeWhoRequestGuard = nil
	self.whoPending = false
	if self.whoTimeoutTimer then
		self.whoTimeoutTimer:Cancel()
		self.whoTimeoutTimer = nil
	end
	if not self:UsesPersistentNativeWhoIsolation() then self:RestoreNativeWhoListUpdates() end
	self:SetLoadingSpinnerShown(nil, false)
	return true
end

function WhoFrame:OnNativeWhoRequestSent(showResults)
	if self.nativeWhoSendInProgress then
		return false
	end
	if self.nativeWhoRequestGuard then self.nativeWhoRequestGuard.externalWhoSent = true end
	if not self:ShouldOwnNativeWhoRequests() then
		self:ReleaseNativeWhoRequest(self.nativeWhoRequestGuard)
		self:RestoreNativeWhoListUpdates()
		return false
	end
	if not BFL.IsForever then
		return self:ReleaseNativeWhoRequest(self.nativeWhoRequestGuard)
	end
	self:SuspendNativeWhoListUpdates()
	if not showResults then return false end
	-- An explicit native UI action already sent the query. Its result may
	-- already be available, so show the shared list without starting a timeout.
	self:ReleaseNativeWhoRequest(self.nativeWhoRequestGuard)
	self.whoWaitMessage = nil
	self.lastWhoSendTime = GetTime()
	self:RefreshCooldownButtons()
	return self:ShowWhoResults()
end

local function IsChatPlayerLinkShiftClick(context)
	if not (IsShiftKeyDown and IsShiftKeyDown()) or not (ChatFrameUtil and ChatFrameUtil.GetChatFrame) then
		return false
	end
	if (BFL.IsSecret and BFL:IsSecret(context)) or type(context) ~= "table"
		or (issecrettable and issecrettable(context))
	then
		return false
	end
	local button, frame = context.button, context.frame
	if (BFL.IsSecret and (BFL:IsSecret(button) or BFL:IsSecret(frame))) or button ~= "LeftButton"
		or type(frame) ~= "table" or (issecrettable and issecrettable(frame)) or type(frame.GetID) ~= "function"
	then
		return false
	end
	local ok, id = pcall(frame.GetID, frame)
	return ok and not (BFL.IsSecret and BFL:IsSecret(id))
		and type(id) == "number" and ChatFrameUtil.GetChatFrame(id) == frame
end

local function IsWhoPlayerLink(link)
	if (BFL.IsSecret and BFL:IsSecret(link)) or type(link) ~= "string" or not LinkTypes then return false end
	local linkType = link:match("^([^:]+):[^:]+")
	return linkType == LinkTypes.Player or linkType == LinkTypes.PlayerCommunity or linkType == LinkTypes.PlayerGM
end

function WhoFrame:OnNativeWhoChatLinkClicked(link, button)
	if (BFL.IsSecret and BFL:IsSecret(button)) or button ~= "LeftButton"
		or not (IsShiftKeyDown and IsShiftKeyDown()) or not IsWhoPlayerLink(link)
	then
		return
	end
	-- Blizzard emits this event before dispatching the hyperlink. A chat
	-- wrapper may drop the frame before LinkUtil receives the context.
	local click = { link = link }
	self.nativeWhoChatClick = click
	RunNextFrame(function()
		if self.nativeWhoChatClick == click then self.nativeWhoChatClick = nil end
	end)
end

function WhoFrame:OnNativeWhoPlayerLinkProcessed(link, context)
	local sent = self.nativeWhoLinkSent
	self.nativeWhoLinkSent = nil
	if not IsWhoPlayerLink(link) then return end
	local click = self.nativeWhoChatClick
	local fromChatClick = click and click.link == link
	if fromChatClick then self.nativeWhoChatClick = nil end
	if not sent then return end
	-- The Blizzard handler also uses modified clicks to paste player names.
	-- A send observed earlier in the same frame must not turn a paste into Who.
	if not IsModifiedClick("CHATLINK") or ChatFrameUtil.GetActiveWindow()
		or StaticPopup_Visible("ADD_IGNORE") or StaticPopup_Visible("ADD_FRIEND")
		or StaticPopup_Visible("ADD_GUILDMEMBER") or StaticPopup_Visible("CHANNEL_INVITE")
	then
		return
	end
	-- Blizzard already sent the chat lookup. Keep it in the chat flow instead
	-- of treating it as an explicit request to open BetterFriendlist's Who tab.
	if (fromChatClick or IsChatPlayerLinkShiftClick(context)) and self:GetSetting("whoOpenOnChatShiftClick", false) ~= true then
		return
	end
	self:OnNativeWhoRequestSent(true)
end

function WhoFrame:InstallNativeWhoWidgetHooks()
	local frame = _G.LFGWhoListFrame
	if (BFL.IsSecret and BFL:IsSecret(frame)) or not frame then return end
	self.nativeWhoWidgetHooks = self.nativeWhoWidgetHooks or {}
	local function hook(widget, script)
		if (BFL.IsSecret and BFL:IsSecret(widget)) or not widget or self.nativeWhoWidgetHooks[widget] then return end
		if widget:IsForbidden() then return end
		widget:HookScript(script, function()
			self:OnNativeWhoRequestSent(true)
		end)
		self.nativeWhoWidgetHooks[widget] = true
	end
	pcall(function()
		if not frame:IsForbidden() then
			hook(frame.EditBox, "OnEnterPressed")
			hook(frame.WhoSearch, "OnClick")
		end
	end)
end

function WhoFrame:InstallNativeWhoRequestObserver()
	if self.nativeWhoSendObserverInstalled then
		return true
	end
	if type(hooksecurefunc) ~= "function"
		or type(C_FriendList) ~= "table"
		or type(C_FriendList.SendWho) ~= "function"
	then
		return false
	end
	local itemOrigin = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Item
	local observePlayerLinks = BFL.IsForever and itemOrigin and LinkUtil and type(LinkUtil.ProcessLink) == "function"
	if observePlayerLinks then
		if EventRegistry and type(EventRegistry.RegisterCallback) == "function" then
			EventRegistry:RegisterCallback("ChatFrame.OnHyperlinkClick", function(_, _frame, link, _text, button)
				self:OnNativeWhoChatLinkClicked(link, button)
			end, self)
		end
		hooksecurefunc(LinkUtil, "ProcessLink", function(link, _, context)
			self:OnNativeWhoPlayerLinkProcessed(link, context)
		end)
	end
	hooksecurefunc(C_FriendList, "SendWho", function(_, origin)
		self:OnNativeWhoRequestSent()
		-- The origin alone is just an argument any caller can pass. Wait for
		-- the player-link handler to finish before taking an action in the UI.
		if observePlayerLinks and not self.nativeWhoSendInProgress
			and not (BFL.IsSecret and BFL:IsSecret(origin))
			and origin == itemOrigin and not self.nativeWhoLinkSent
		then
			self.nativeWhoLinkSent = true
			RunNextFrame(function() self.nativeWhoLinkSent = nil end)
		end
	end)
	self.nativeWhoSendObserverInstalled = true
	return true
end

function WhoFrame:Initialize()
	if not self:IsAvailable() then
		return
	end
	self:InstallNativeWhoRequestObserver()
	if BFL.IsForever then
		self:InstallNativeWhoWidgetHooks()
		if self:UsesPersistentNativeWhoIsolation() then self:SuspendNativeWhoListUpdates() end
	end
	-- Register event callback for WHO list updates
	BFL:RegisterEventCallback("WHO_LIST_UPDATE", function(...)
		self:OnWhoListUpdate(...)
	end, 10)
	BFL:RegisterEventCallback("CHAT_MSG_SYSTEM", function(message)
		self:OnWhoSystemMessage(message)
	end, 10)
	BFL:RegisterEventCallback("ADDON_LOADED", function(addonName)
		self:OnNativeWhoListAddonLoaded(addonName)
	end, 10)
	BFL:RegisterEventCallback("ADDONS_UNLOADING", function()
		self:RestoreNativeWhoListUpdates()
	end, 10)

	if BetterFriendsFrame then self:InitializeFriendsWindow(BetterFriendsFrame) end
end

function WhoFrame:InitializeFriendsWindow(frame)
	frame:HookScript("OnShow", function()
		if viewState.needsRender and frame.WhoFrame and frame.WhoFrame:IsShown() and _G.BetterWhoFrame_Update then
			_G.BetterWhoFrame_Update(true)
		end
	end)
end

function WhoFrame:IsModernSearchBuilderEmbedded()
	local FriendsUI = BFL:GetModule("FriendsUI")
	return FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive() or false
end

local function SetModernBFLIconColor(icon, fallbackR, fallbackG, fallbackB, fallbackA)
	if not icon then
		return
	end
	local usesThemeAccent = WhoFrame.IsModernSearchBuilderEmbedded
		and WhoFrame:IsModernSearchBuilderEmbedded()
		and (
			(BFL.UsesDarkSkinTheme and BFL:UsesDarkSkinTheme())
			or (BFL.IsEllesmereUISkinActive and BFL:IsEllesmereUISkinActive())
		)
	if icon.SetDesaturated then
		-- BFL's builder icons have a baked gold source color. Desaturate before
		-- tinting so Dark/Custom and EUI receive the exact accent on every state.
		icon:SetDesaturated(usesThemeAccent == true)
	end
	if usesThemeAccent then
		icon:SetVertexColor(GetAccentColor(1, 0.82, 0, 1))
	else
		icon:SetVertexColor(fallbackR or 1, fallbackG or 1, fallbackB or 1, fallbackA or 1)
	end
end

-- Reapply the Retail Legacy Who search surface. The live 2.7 layout keeps the
-- field close to the inset footer so the result list can consume the remaining
-- height. Modern temporarily changes both this geometry and its visual chrome.

-- Modern Who deliberately repurposes nearly every region in the directory
-- frame. Restore the complete v2.7.0 Retail layout as one atomic operation so
-- a live style switch has the same geometry as a cold Legacy load.

-- Proxy swaps synchronize the newly active button set with the authoritative
-- Who selection/cooldown state. Mouse routing remains owned by the templates.

-- Get a WHO setting from the database with fallback
function WhoFrame:GetSetting(key, default)
	local DB = BFL:GetModule("DB")
	if DB then
		return DB:Get(key, default)
	end
	return default
end

-- Handle WHO_LIST_UPDATE event
function WhoFrame:OnWhoListUpdate(...)
	-- Restore after this event dispatch has completely unwound. Re-registering
	-- immediately would let the native frame receive the same BFL-owned result.
	local suspendedFrames = self.suspendedNativeWhoListFrames
	if suspendedFrames and not self:UsesPersistentNativeWhoIsolation() then
		C_Timer.After(0, function()
			if self.suspendedNativeWhoListFrames == suspendedFrames and not self:UsesPersistentNativeWhoIsolation() then
				self:RestoreNativeWhoListUpdates()
			end
		end)
	end
	local requestGuard = self.nativeWhoRequestGuard
	if requestGuard then
		C_Timer.After(0, function()
			if self.nativeWhoRequestGuard == requestGuard then
				self.nativeWhoRequestGuard = nil
			end
		end)
	end

	-- Clear pending state - results arrived successfully
	self.whoPending = false
	self.whoWaitMessage = nil
	if self.whoTimeoutTimer then
		self.whoTimeoutTimer:Cancel()
		self.whoTimeoutTimer = nil
	end

	-- CRITICAL: When WHO list updates, we MUST force a rebuild
	-- The data in C_FriendList has changed, so our cached DataProvider is invalid
	-- regardless of whether the count matches the previous count.
	self:Update(true)
end

-- ========================================
-- Responsive Layout Functions
-- ========================================

-- ========================================
-- WHO Frame Core Functions
-- ========================================

function WhoFrame:RefreshActionButtonState()
	local whoFrame = BetterFriendsFrame and BetterFriendsFrame.WhoFrame
	if not whoFrame then
		return
	end

	self:WatchCooldownButton(whoFrame.WhoButton)
	self:RefreshCooldownButtons()
	local hasSelection = whoFrame.selectedWho ~= nil and whoFrame.selectedName ~= nil and whoFrame.selectedName ~= ""
	if whoFrame.AddFriendButton then
		whoFrame.AddFriendButton:SetEnabled(hasSelection)
	end
	if whoFrame.GroupInviteButton then
		whoFrame.GroupInviteButton:SetEnabled(hasSelection)
	end
end

function WhoFrame:SetLoadingSpinnerShown(frame, shown)
	frame = frame or (BetterFriendsFrame and BetterFriendsFrame.WhoFrame)
	if not (BetterFriendsFrame and BetterFriendsFrame:IsShown() and frame and frame:IsShown()) then
		return false
	end

	if frame.LoadingSpinner then
		frame.LoadingSpinner:SetShown(shown)
	end
	if frame.ScrollBox then
		frame.ScrollBox:SetShown(not shown)
	end
	if frame.ScrollBar then
		frame.ScrollBar:SetShown(not shown)
	end
	if frame.ClassicScrollBar then
		if shown then
			frame.ClassicScrollBar:Hide()
		else
			self:RenderClassicWhoButtons()
		end
	end
	if shown and self.emptyStateText then
		self.emptyStateText:Hide()
	end
	return true
end

function WhoFrame:EnsureFrame(owner)
	if owner.WhoFrame then
		return owner.WhoFrame
	end
	if not owner:IsVisible() or not self:IsAvailable() then
		return
	end

	if not BFL:LoadDirectoryViews() then return end
	local frame = CreateFrame("Frame", owner:GetName() .. "WhoFrame", owner, "BFLWhoFrameTemplate")
	local db = BFL:GetModule("DB")
	if db and self.builderFlyout and not self:IsModernSearchBuilderEmbedded() and db:Get("whoSearchBuilderDocked", false) then
		self:SetBuilderDocked(true)
	end

	local friendsUI = BFL:GetModule("FriendsUI")
	if friendsUI then
		friendsUI:OnWhoFrameCreated(frame)
	end
	local elvUISkin = BFL:GetModule("ElvUISkin")
	if elvUISkin and elvUISkin:IsSkinEnabled() then
		elvUISkin:RegisterSkin()
	end
	self:RefreshActionButtonState()
	return frame
end

-- Initialize Who Frame with ScrollBox (Retail) or FauxScrollFrame (Classic)

-- Initialize Classic WHO FauxScrollFrame

-- Legacy Classic UIDropDownMenu fallback for older XML/worktree states.

-- Render Classic WHO buttons

-- Initialize individual Who button

-- Check if WHO search is currently on cooldown
function WhoFrame:IsOnCooldown()
	return self.lastWhoSendTime and (GetTime() - self.lastWhoSendTime < WHO_COOLDOWN)
end

function WhoFrame:BeginWhoRequest()
	self.lastWhoSendTime = GetTime()
	self.whoPending = true
	self.whoWaitMessage = nil
	local requestGuard = {}
	self.nativeWhoRequestGuard = requestGuard
	self:RefreshCooldownButtons()
	if self.whoTimeoutTimer then self.whoTimeoutTimer:Cancel() end
	self.whoTimeoutTimer = C_Timer.NewTimer(WHO_TIMEOUT, function()
		if self:ApplyWhoWaitMessage(requestGuard) then return end
		if self:ReleaseNativeWhoRequest(requestGuard) then self:ShowThrottleHint() end
	end)
	self:ShowPendingState()
	if self.SetSelectedButton and BetterFriendsFrame and BetterFriendsFrame.WhoFrame then
		self:SetSelectedButton(nil)
	end
	if not self:UsesPersistentNativeWhoIsolation() then self:RestoreNativeWhoListUpdates() end
	self:SuspendNativeWhoListUpdates()
	return requestGuard
end

-- Send a Who request through BFL's own UI. Forever deliberately uses the
-- legacy two-argument text query because its structured payload is restricted.
function WhoFrame:SendWhoRequest(text, origin, filters)
	if not self:IsAvailable() then
		return
	end
	if (BFL.IsSecret and (BFL:IsSecret(text) or BFL:IsSecret(origin)))
		or (text ~= nil and type(text) ~= "string")
		or (origin ~= nil and type(origin) ~= "number")
	then
		return false
	end
	-- Throttle: Prevent queries faster than the server allows
	local now = GetTime()
	if self.lastWhoSendTime and (now - self.lastWhoSendTime < WHO_COOLDOWN) then
		self:RefreshCooldownButtons()
		return
	end

	if (not text or text == "") and not filters then
		-- Use default Who command if no text provided
		local level = UnitLevel("player")
		local zone, levelCap = GetRealZoneText(), GetMaxPlayerLevel()
		if (BFL.IsSecret and (BFL:IsSecret(level) or BFL:IsSecret(zone) or BFL:IsSecret(levelCap)))
			or type(level) ~= "number" or type(zone) ~= "string" or type(levelCap) ~= "number"
			or level ~= level or level <= 0 or level == math.huge
			or levelCap ~= levelCap or levelCap <= 0 or levelCap == math.huge
		then return false end
		local minLevel = level - 3
		if minLevel <= 0 then
			minLevel = 1
		end
		local maxLevel = math.min(level + 3, levelCap)
		text = 'z-"' .. zone .. '" ' .. minLevel .. "-" .. maxLevel
	end

	local requestGuard = self:BeginWhoRequest()

	-- The observer runs after the native call, within this same hardware event.
	-- Always reset the addon-owned marker, including rejected/error dispatches.
	local wasSending = self.nativeWhoSendInProgress
	self.nativeWhoSendInProgress = true
	local ok, sent = pcall(function()
		-- Keep routing and the send together, before the hardware event unwinds.
		C_FriendList.SetWhoToUi(true)
		requestGuard.dispatchStarted = true
		return self:DispatchWhoRequest(text, origin, filters)
	end)
	self.nativeWhoSendInProgress = wasSending
	if not ok or not sent then
		self:ReleaseNativeWhoRequest(requestGuard)
		if not ok then error(sent, 0) end
		return false
	end
	local searches = BFL:GetModule("WhoSearches")
	if sent and searches then searches:Record(text) end
	return sent
end

-- Show "Searching..." in the totals area while waiting for results
-- Also clears old result rows so they don't remain visible underneath
function WhoFrame:ShowPendingState()
	local frame = BetterFriendsFrame and BetterFriendsFrame.WhoFrame
	if not frame then
		return
	end
	self:SetLoadingSpinnerShown(frame, true)

	local L = BFL.L
	local pendingText = L and L.WHO_SEARCH_PENDING or "Searching..."
	local totalsElement = frame.ListInset and frame.ListInset.Totals or frame.Totals
	if totalsElement and totalsElement.Text then
		totalsElement.Text:SetText(pendingText)
	elseif totalsElement and totalsElement.SetText then
		totalsElement:SetText(pendingText)
	end

	-- Clear old result rows so they don't show below "Searching..."
	if viewState.dataProvider then
		viewState.dataProvider:Flush()
	end
	if self.classicWhoDataList then
		wipe(self.classicWhoDataList)
		self:RenderClassicWhoButtons()
	end

	-- Hide the empty state text (we have "Searching..." instead)
	if self.emptyStateText then
		self.emptyStateText:Hide()
	end
end

local function IsWhoWaitMessage(message)
	local short = _G.WHO_COOLDOWN_SHORT
	if not (BFL.IsSecret and BFL:IsSecret(short)) and type(short) == "string"
		and short ~= "" and message == short then
		return true
	end

	local timed = _G.WHO_COOLDOWN
	if not (BFL.IsSecret and BFL:IsSecret(timed)) and type(timed) == "string" then
		-- There is only one argument. Accept both spellings of its format specifier.
		timed = timed:gsub("%%1%$d", "%%d")
		if timed:find("%d", 1, true) then
			for digits in message:gmatch("%d+") do
				local ok, expected = pcall(string.format, timed, tonumber(digits))
				if ok and message == expected then return true end
			end
		end
	end

	-- Some client flavors do not provide these GlobalStrings.
	return message == "You must wait a moment longer before using /who again."
		or message:match("^You must wait %d+ seconds? before using /who again%.$") ~= nil
end

function WhoFrame:OnWhoSystemMessage(message)
	local requestGuard = self.nativeWhoRequestGuard
	if not self.whoPending or not requestGuard or not requestGuard.dispatchStarted
		or requestGuard.externalWhoSent or requestGuard.waitMessage then
		return
	end
	if (BFL.IsSecret and BFL:IsSecret(message)) or type(message) ~= "string" then return end
	if not IsWhoWaitMessage(message) then return end
	requestGuard.waitMessage = message
	-- A system event can fire inside SendWho. Let its post-hook identify any
	-- intervening external send before treating this notice as our response.
	C_Timer.After(0, function() self:ApplyWhoWaitMessage(requestGuard) end)
end

function WhoFrame:ApplyWhoWaitMessage(requestGuard)
	if not self.whoPending or not requestGuard.waitMessage or requestGuard.externalWhoSent then return false end
	if not self:ReleaseNativeWhoRequest(requestGuard) then return false end
	self.whoWaitMessage = requestGuard.waitMessage
	self:ShowWhoStatus(self.whoWaitMessage)
	return true
end

function WhoFrame:ShowWhoStatus(message)
	local frame = BetterFriendsFrame and BetterFriendsFrame.WhoFrame
	if not (frame and BetterFriendsFrame:IsShown() and frame:IsShown()) then
		return
	end
	self:SetLoadingSpinnerShown(frame, false)

	local totalsElement = frame.ListInset and frame.ListInset.Totals or frame.Totals
	if totalsElement and totalsElement.Text then
		totalsElement.Text:SetText(message)
	elseif totalsElement and totalsElement.SetText then
		totalsElement:SetText(message)
	end

	-- This status represents a search without a completed result list.
	if self.emptyStateText then
		self.emptyStateText:Hide()
	end
end

function WhoFrame:ShowThrottleHint()
	local L = BFL.L
	self.whoWaitMessage = L and L.WHO_SEARCH_TIMEOUT or "No response. Try again."
	self:ShowWhoStatus(self.whoWaitMessage)
end

local function RefreshVisibleCooldownButton(button, hiding, label, seconds)
	if not button or button == hiding or not button:IsVisible() then return false end
	if seconds > 0 then
		button:Disable()
		button:SetText(format("%s (%ds)", label, seconds))
	else
		button:Enable()
		button:SetText(label)
	end
	return true
end

function WhoFrame:RefreshCooldownButtons(hiding)
	if self.cooldownTimer then
		self.cooldownTimer:Cancel()
		self.cooldownTimer = nil
	end

	local remaining = self.lastWhoSendTime and WHO_COOLDOWN - (GetTime() - self.lastWhoSendTime) or 0
	local seconds = math.max(0, math.ceil(remaining))
	local frame = BetterFriendsFrame and BetterFriendsFrame.WhoFrame
	local refreshVisible = RefreshVisibleCooldownButton(frame and frame.WhoButton, hiding, REFRESH or "Refresh", seconds)
	local builderVisible = RefreshVisibleCooldownButton(self.builder and self.builder.searchBtn, hiding,
		BFL.L and BFL.L.WHO_BUILDER_SEARCH or "Search", seconds)

	-- The request throttle is based on the send time. Only the on-screen
	-- countdown needs a timer, and reopening resumes from that same deadline.
	if seconds > 0 and (refreshVisible or builderVisible) then
		self.cooldownTimer = C_Timer.NewTimer(remaining - seconds + 1, function()
			self.cooldownTimer = nil
			self:RefreshCooldownButtons()
		end)
	end
end

function WhoFrame:WatchCooldownButton(button)
	if not button or button.BFL_WhoCooldownWatched then return end
	button.BFL_WhoCooldownWatched = true
	button:HookScript("OnShow", function() self:RefreshCooldownButtons() end)
	button:HookScript("OnHide", function(owner) self:RefreshCooldownButtons(owner) end)
end

function WhoFrame:Update(forceRebuild)
	if not BetterFriendsFrame or not BetterFriendsFrame.WhoFrame then
		viewState.needsRender = true
		return
	end
	local frame = BetterFriendsFrame.WhoFrame

	-- Classic: Check if using Classic mode
	local isClassicMode = not BFL.HasModernScrollBox

	-- Retail: Check if DataProvider exists
	if not isClassicMode and not viewState.dataProvider then
		return
	end

	if not BetterFriendsFrame:IsShown() or not frame:IsShown() then
		viewState.needsRender = true
		return
	end

	if self.whoPending then
		self:SetLoadingSpinnerShown(frame, true)
		return
	end
	self:SetLoadingSpinnerShown(frame, false)

	if self.whoWaitMessage then
		self:ShowWhoStatus(self.whoWaitMessage)
		return
	end
	-- Consume hidden result changes only when Who itself can render. Opening
	-- Contacts must not discard the rebuild needed by an equal-sized result.
	forceRebuild = forceRebuild or viewState.needsRender
	viewState.needsRender = false

	local numWhos, totalCount = GetWhoResultCounts()

	-- Update totals text with improved format
	local L = BFL.L
	local totalsText
	if totalCount == 0 then
		totalsText = ""
	elseif totalCount > MAX_WHOS_FROM_SERVER then
		totalsText = format(L and L.WHO_RESULTS_SHOWING or "%d of %d players", MAX_WHOS_FROM_SERVER, totalCount)
	else
		totalsText = format(WHO_FRAME_TOTAL_TEMPLATE or "Total: %d", totalCount)
	end

	-- Classic: Totals is a Frame with a Text FontString child
	-- Retail: Totals is a FontString directly
	local totalsElement = frame.ListInset and frame.ListInset.Totals or frame.Totals
	if totalsElement then
		if totalsElement.Text then
			totalsElement.Text:SetText(totalsText)
		elseif totalsElement.SetText then
			totalsElement:SetText(totalsText)
		end
	end

	-- Empty state message
	self:UpdateEmptyState(numWhos)

	-- Hidden result changes and WHO_LIST_UPDATE force a rebuild, even when
	-- the count matches. Ordinary modern refreshes can still reuse their rows.
	if not isClassicMode and not forceRebuild then
		local currentSize = viewState.dataProvider:GetSize()
		if currentSize == numWhos and currentSize > 0 then
			return
		end
	end

	-- Both renderers must preserve the active sort on ordinary updates, too.
	if frame.currentSort then
		self:SortByColumn(frame.currentSort, true)
		return
	end

	-- PERFORMANCE: Cache fontObject reference instead of string lookup
	local fontObj = "BetterFriendlistFontNormalSmall"

	-- Classic mode: Build data list and render
	if isClassicMode then
		self.classicWhoDataList = {}
		for i = 1, numWhos do
			local info = GetWhoResult(i)
			if info then
				if info.fullName then
					info.fullName = info.fullName:gsub("%-$", "")
				end
				if info.name then
					info.name = info.name:gsub("%-$", "")
				end
				table.insert(self.classicWhoDataList, {
					index = i,
					dataIndex = i,
					info = info,
					fontObject = fontObj,
				})
			end
		end
		self:RenderClassicWhoButtons()
		return
	end

	-- No sort active: build unsorted list
	viewState.dataProvider:Flush()

	for i = 1, numWhos do
		local info = GetWhoResult(i)
		if info then
			if info.fullName then
				info.fullName = info.fullName:gsub("%-$", "")
			end
			if info.name then
				info.name = info.name:gsub("%-$", "")
			end
			viewState.dataProvider:Insert({
				index = i,
				dataIndex = i,
				info = info,
				fontObject = fontObj,
			})
		end
	end
end

-- Set selected Who button

-- Set button selection visual state

-- Sort by column
function WhoFrame:SortByColumn(sortType, preserveDirection)
	-- Store current sort type for client-side sorting
	if not BetterFriendsFrame.WhoFrame.currentSort then
		BetterFriendsFrame.WhoFrame.currentSort = "name"
		BetterFriendsFrame.WhoFrame.sortAscending = true
	end

	-- Toggle sort direction or switch column
	if not preserveDirection and BetterFriendsFrame.WhoFrame.currentSort == sortType then
		BetterFriendsFrame.WhoFrame.sortAscending = not BetterFriendsFrame.WhoFrame.sortAscending
	elseif not preserveDirection then
		-- Save previous sort state for stable sorting
		BetterFriendsFrame.WhoFrame.prevSort = BetterFriendsFrame.WhoFrame.currentSort
		BetterFriendsFrame.WhoFrame.prevSortAscending = BetterFriendsFrame.WhoFrame.sortAscending

		BetterFriendsFrame.WhoFrame.currentSort = sortType
		BetterFriendsFrame.WhoFrame.sortAscending = true
	end

	-- Always update currentSort when preserveDirection is true (for re-sorting)
	if preserveDirection then
		BetterFriendsFrame.WhoFrame.currentSort = sortType
	end

	-- Client-side sort: Get all WHO data and sort it locally
	local numWhos = GetWhoResultCounts()

	-- Collect all WHO data
	local whoData = {}
	for i = 1, numWhos do
		local info = GetWhoResult(i)
		if info then
			table.insert(whoData, { index = i, info = info })
		end
	end

	-- Value extractor helper
	local function GetSortValue(entry, type)
		if type == "name" then
			return entry.info.fullName or ""
		elseif type == "level" then
			return entry.info.level or 0
		elseif type == "class" then
			return entry.info.classStr or ""
		elseif type == "zone" then
			return entry.info.area or ""
		elseif type == "guild" then
			return entry.info.fullGuildName or ""
		elseif type == "race" then
			return entry.info.raceStr or ""
		end
		return ""
	end

	-- PERFY OPTIMIZATION: Pre-extract sort values to avoid repeated GetSortValue calls in comparator
	local currentSort = BetterFriendsFrame.WhoFrame.currentSort
	local prevSort = BetterFriendsFrame.WhoFrame.prevSort

	for _, entry in ipairs(whoData) do
		entry._sortPrimary = GetSortValue(entry, currentSort)
		entry._sortSecondary = (prevSort and prevSort ~= currentSort) and GetSortValue(entry, prevSort) or nil
		entry._sortName = (currentSort ~= "name" and prevSort ~= "name") and GetSortValue(entry, "name") or nil
	end

	local currentAsc = BetterFriendsFrame.WhoFrame.sortAscending
	local prevAsc = BetterFriendsFrame.WhoFrame.prevSortAscending
	local hasPrevSort = prevSort and prevSort ~= currentSort
	local hasNameFallback = currentSort ~= "name" and prevSort ~= "name"

	-- Sort the data with detailed fallback logic
	table.sort(whoData, function(a, b)
		-- 1. Primary Sort (pre-extracted)
		local aVal = a._sortPrimary
		local bVal = b._sortPrimary

		if aVal ~= bVal then
			if currentAsc then
				return aVal < bVal
			else
				return aVal > bVal
			end
		end

		-- 2. Secondary Sort (pre-extracted)
		if hasPrevSort then
			local aPrev = a._sortSecondary
			local bPrev = b._sortSecondary

			if aPrev ~= bPrev then
				if prevAsc then
					return aPrev < bPrev
				else
					return aPrev > bPrev
				end
			end
		end

		-- 3. Tertiary Sort (Name) - Deterministic fallback
		if hasNameFallback then
			return a._sortName < b._sortName
		end

		return false
	end)

	-- Rebuild DataProvider with sorted data
	if viewState.dataProvider then
		viewState.dataProvider:Flush()

		local fontObj = "BetterFriendlistFontNormalSmall"
		for i, entry in ipairs(whoData) do
			viewState.dataProvider:Insert({
				index = i,
				dataIndex = i,
				info = entry.info,
				fontObject = fontObj,
			})
		end
	elseif self.classicWhoFrame or not BFL.HasModernScrollBox then
		-- Classic Mode Support
		self.classicWhoDataList = {}
		local fontObj = "BetterFriendlistFontNormalSmall"
		for i, entry in ipairs(whoData) do
			table.insert(self.classicWhoDataList, {
				index = entry.index,
				dataIndex = i,
				info = entry.info,
				fontObject = fontObj,
			})
		end
		self:RenderClassicWhoButtons()
	end
end

-- Set whoSortValue (for dropdown)
function WhoFrame:SetSortValue(value)
	viewState.sortValue = value
end

-- Get whoSortValue
function WhoFrame:GetSortValue()
	return viewState.sortValue
end

-- Invalidate font cache (called when font scale changes)
function WhoFrame:InvalidateFontCache()
	cachedFontHeight = nil
	viewState.extent = nil
end

-- Handle button click

-- ========================================
-- ========================================
-- Empty State
-- ========================================

-- Create empty state message for when no results are found

-- Mirror Recent Allies' loading behavior while waiting for WHO_LIST_UPDATE.

-- Show/hide empty state based on result count

-- ========================================
-- Ctrl+Click Interactive Search
-- ========================================

-- Determine which column the cursor is hovering over based on X position
-- Returns: "name", "variable", "level", "class", or nil

-- Handle Alt+Click on a WHO result to populate the Search Builder field

-- Handle Ctrl+Click on a WHO result to search by the hovered column

-- ========================================
-- Rich Tooltip (OnEnter/OnLeave)
-- ========================================

-- Show rich tooltip for WHO result button
function _G.BetterWhoListButton_OnEnter(self)
	if not self.tooltipInfo then
		return
	end

	local info = self.tooltipInfo
	BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")

	-- Name as header (class-colored if available)
	local classColor = info.filename and RAID_CLASS_COLORS[info.filename]
	if classColor then
		BFL_Tooltip:AddLine(info.fullName or "", classColor.r, classColor.g, classColor.b)
	else
		BFL_Tooltip:AddLine(info.fullName or "", GetAccentColor(1, 0.82, 0, 1))
	end

	-- Level, Race, Class line
	local levelRaceClass = ""
	if info.level then
		local diffColor = GetQuestDifficultyColor(info.level)
		local levelStr = format(
			"|cff%02x%02x%02x%s %d|r",
			(diffColor.r or 1) * 255,
			(diffColor.g or 1) * 255,
			(diffColor.b or 1) * 255,
			LEVEL or "Level",
			info.level
		)

		if info.raceStr then
			levelRaceClass = levelStr .. " " .. info.raceStr
		else
			levelRaceClass = levelStr
		end

		if info.classStr then
			if classColor then
				levelRaceClass = levelRaceClass
					.. " |cff"
					.. format("%02x%02x%02x", classColor.r * 255, classColor.g * 255, classColor.b * 255)
					.. info.classStr
					.. "|r"
			else
				levelRaceClass = levelRaceClass .. " " .. info.classStr
			end
		end
	end
	if levelRaceClass ~= "" then
		BFL_Tooltip:AddLine(levelRaceClass, 1, 1, 1)
	end

	-- Guild
	if info.guild and info.guild ~= "" then
		BFL_Tooltip:AddLine("<" .. info.guild .. ">", 0.25, 1, 0.25)
	end

	-- Zone
	if info.area and info.area ~= "" then
		BFL_Tooltip:AddLine(info.area, 1, 1, 1)
	end

	-- Hints
	BFL_Tooltip:AddLine(" ")
	local L = BFL.L
	BFL_Tooltip:AddLine(L and L.WHO_TOOLTIP_HINT_CLICK or "Click to select", 0.5, 0.5, 0.5)
	local DB = BFL:GetModule("DB")
	local dblClickAction = DB and DB:Get("whoDoubleClickAction", "whisper") or "whisper"
	local dblClickHint
	if dblClickAction == "invite" then
		dblClickHint = L and L.WHO_TOOLTIP_HINT_DBLCLICK_INVITE or "Double-click to invite"
	else
		dblClickHint = L and L.WHO_TOOLTIP_HINT_DBLCLICK or "Double-click to whisper"
	end
	BFL_Tooltip:AddLine(dblClickHint, 0.5, 0.5, 0.5)

	-- Dynamic Ctrl+Click hint based on hovered column
	local WhoFrameModule = BFL:GetModule("WhoFrame")
	local column = WhoFrameModule:GetHoveredColumn(self)
	local columnLabel
	if column == "name" then
		columnLabel = L and L.WHO_BUILDER_NAME or "Name"
	elseif column == "variable" then
		if viewState.sortValue == 2 then
			columnLabel = L and L.WHO_BUILDER_GUILD or "Guild"
		elseif viewState.sortValue == 3 then
			columnLabel = L and L.WHO_BUILDER_RACE or "Race"
		else
			columnLabel = L and L.WHO_BUILDER_ZONE or "Zone"
		end
	elseif column == "level" then
		columnLabel = L and L.WHO_BUILDER_LEVEL or "Level"
	elseif column == "class" then
		columnLabel = L and L.WHO_BUILDER_CLASS or "Class"
	end

	if columnLabel then
		local ctrlFormat = L and L.WHO_TOOLTIP_HINT_CTRL_FORMAT or "Ctrl+Click to search %s"
		BFL_Tooltip:AddLine(format(ctrlFormat, columnLabel), 0.5, 0.5, 0.5)
		local altFormat = L and L.WHO_TOOLTIP_HINT_ALT_FORMAT or "Alt+Click to add %s to Search Builder"
		BFL_Tooltip:AddLine(format(altFormat, columnLabel), 0.5, 0.5, 0.5)
	else
		BFL_Tooltip:AddLine(L and L.WHO_TOOLTIP_HINT_CTRL_FORMAT or "Ctrl+Click to search", 0.5, 0.5, 0.5)
	end

	BFL_Tooltip:AddLine(L and L.WHO_TOOLTIP_HINT_RIGHTCLICK or "Right-click for options", 0.5, 0.5, 0.5)

	BFL_Tooltip:Show()

	-- Track hovered column for dynamic tooltip refresh
	self.lastHoveredColumn = column
	if not self.columnTrackingActive then
		self.columnTrackingActive = true
		self:SetScript("OnUpdate", function(btn)
			local WFM = BFL:GetModule("WhoFrame")
			local col = WFM:GetHoveredColumn(btn)
			if col ~= btn.lastHoveredColumn then
				_G.BetterWhoListButton_OnEnter(btn)
			end
		end)
	end

	-- Highlight row
	if self.background then
		self.background:SetColorTexture(0.15, 0.15, 0.3, 0.4)
	end
end

-- Hide tooltip when leaving WHO result button
function _G.BetterWhoListButton_OnLeave(self)
	BFL_Tooltip:Hide()
	self.columnTrackingActive = nil
	self.lastHoveredColumn = nil
	self:SetScript("OnUpdate", nil)

	-- Restore zebra stripe
	if self.background and self.elementData then
		local WhoFrameModule = BFL:GetModule("WhoFrame")
		local zebraStripes = WhoFrameModule and WhoFrameModule:GetSetting("whoZebraStripes", true)
		local zebraStripeStrength = WhoFrameModule and WhoFrameModule:GetSetting("whoZebraStripeStrength", ZEBRA_EVEN_COLOR.a)
		local dataIndex = self.elementData.dataIndex or self.elementData.index or 1
		ApplyZebraStripe(self, dataIndex, zebraStripes, zebraStripeStrength)
	end
end

-- ========================================
-- Double-Click Handler
-- ========================================

-- Handle double-click on WHO result button
function _G.BetterWhoListButton_OnDoubleClick(self, mouseButton)
	if mouseButton ~= "LeftButton" then
		return
	end

	if not self.info or not self.info.fullName then
		return
	end

	local WhoFrameModule = BFL:GetModule("WhoFrame")
	local action = WhoFrameModule:GetSetting("whoDoubleClickAction", "whisper")

	local name = self.info.fullName
	if action == "invite" then
		BFL.InviteUnit(name)
	elseif not (InCombatLockdown() or IsAltKeyDown() or IsControlKeyDown() or IsShiftKeyDown()
		or (IsModifiedClick and IsModifiedClick("CHATLINK")))
	then
		local friendMenu = BFL:GetModule("NativeFriendMenu")
		if friendMenu then friendMenu:ShowWhisperUnavailable() end
	end
end

-- ========================================
-- WHO FRAME UI MIXINS
-- ========================================

-- Use BFL-specific global names for every XML mixin. Forever loads Blizzard's
-- own WhoFrameEditBoxMixin later; sharing that name taints its protected LFG
-- Who frame during Blizzard_GroupFinder_VanillaStyle initialization.
local BetterFriendlistWhoFrameEditBoxMixin = {}

function BetterFriendlistWhoFrameEditBoxMixin:OnLoad()
	-- SearchBoxTemplate OnLoad already ran (inherit="append")
	-- Override its generic SEARCH placeholder with BFL-owned localization. Do
	-- not publish this through Blizzard's WHO_LIST_SEARCH_INSTRUCTIONS global.
	self.instructionText = GetWhoSearchInstructions()

	-- Hide old-style textures (we use modern SearchBoxTemplate)
	if self.Left then
		self.Left:Hide()
	end
	if self.Middle then
		self.Middle:Hide()
	end
	if self.Right then
		self.Right:Hide()
	end

	-- Set up search icon
	if self.searchIcon then
		if BFL.SetTextureOrAtlas then
			local ignoreAtlasSize = true
			if TextureKitConstants and TextureKitConstants.IgnoreAtlasSize ~= nil then
				ignoreAtlasSize = TextureKitConstants.IgnoreAtlasSize
			end
			BFL.SetTextureOrAtlas(
				self.searchIcon,
				"glues-characterSelect-icon-search",
				"Interface\\AddOns\\BetterFriendlist\\Icons\\search",
				ignoreAtlasSize
			)
		else
			self.searchIcon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\search")
		end
	end

	if self.Instructions then
		self.Instructions:SetText(self.instructionText)
		self.Instructions:SetMaxLines(2)
		self.Instructions:SetFontObject("BetterFriendlistFontDisableSmall")
	end
end

function BetterFriendlistWhoFrameEditBoxMixin:OnShow()
	-- Register for font scale updates
	if EventRegistry then
		EventRegistry:RegisterCallback("TextSizeManager.OnTextScaleUpdated", function()
			self:AdjustHeightToFitInstructions()
		end, self)
	end

	-- Adjust height initially
	self:AdjustHeightToFitInstructions()

	-- Clear focus
	EditBox_ClearFocus(self)
end

function BetterFriendlistWhoFrameEditBoxMixin:OnHide()
	-- Unregister from font scale updates
	if EventRegistry then
		EventRegistry:UnregisterCallback("TextSizeManager.OnTextScaleUpdated", self)
	end
end

function BetterFriendlistWhoFrameEditBoxMixin:AdjustHeightToFitInstructions()
	if not self.Instructions then
		return
	end

	local linesShown = math.min(self.Instructions:GetNumLines(), self.Instructions:GetMaxLines())
	local totalInstructionHeight = linesShown * self.Instructions:GetLineHeight()
	local padding = 20
	self:SetHeight(totalInstructionHeight + padding)
end

function BetterFriendlistWhoFrameEditBoxMixin:OnEnterPressed()
	local text = self:GetText()

	-- Send while the Enter key's hardware event is still active. Forever marks
	-- SendWho as restricted and rejects the request after focus is cleared.
	if _G.BetterWhoFrame_SendWhoRequest then
		_G.BetterWhoFrame_SendWhoRequest(text)
	end
	self:ClearFocus()

	-- Update the Who list after search (wait for server response)
	C_Timer.After(0.3, function()
		if BetterFriendsFrame and BetterFriendsFrame.WhoFrame and BetterFriendsFrame.WhoFrame:IsShown() then
			if _G.BetterWhoFrame_Update then
				_G.BetterWhoFrame_Update()
			end
		end
	end)
end

function BetterFriendlistWhoFrameEditBoxMixin:OnEnter()
	if self.Instructions:IsShown() and self.Instructions:IsTruncated() then
		BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
		BFL_Tooltip:AddLine(self.instructionText or GetWhoSearchInstructions(), 1, 1, 1, true)
		BFL_Tooltip:Show()
	end
end

function BetterFriendlistWhoFrameEditBoxMixin:OnLeave()
	BFL_Tooltip:Hide()
end

-- WHO Column Dropdown Mixin (Variable Column: Zone/Guild/Race)
local BetterFriendlistWhoFrameColumnDropdownMixin = {}

function BetterFriendlistWhoFrameColumnDropdownMixin:OnLoad()
	-- Set up dropdown with user-scalable font
	self.fontObject = "BetterFriendlistFontNormalSmall"

	if self.Text then
		self.Text:SetFontObject("BetterFriendlistFontNormalSmall")
		-- Fix font color: Use white instead of yellow
		self.Text:SetTextColor(1, 1, 1) -- RGB: white
		self.Text:ClearAllPoints()
		self.Text:SetPoint("LEFT", self, 8, 0)
		self.Text:SetPoint("RIGHT", self.Arrow, "LEFT", -8, 0)
	end

	if self.Arrow then
		self.Arrow:SetPoint("RIGHT", self, -1, -2)
	end

	BFL.InitializeDropdown(self, {
		getSelectionText = function(data)
			data = data or {}
			-- data contains {value, sortType}
			local selectionTexts = { ZONE, GUILD, RACE }
			return selectionTexts[data.value] or ZONE
		end,
		populateRootDescription = function(rootDescription)
			rootDescription:SetTag("MENU_WHO_COLUMN")

			-- Create radio group for column selection
			local function IsSelected(data)
				return WhoFrame:GetSortValue() == data.value
			end

			local function SetSelected(data)
				WhoFrame:SetSortValue(data.value)

				-- Force dropdown to update its text immediately
				if self.GenerateMenu then
					self:GenerateMenu()
				end

				-- Update the Who list after changing sort
				-- CRITICAL: Must force rebuild because data count hasn't changed,
				-- but the displayed content (Variable column) has changed!
				if WhoFrame and WhoFrame.Update then
					WhoFrame:Update(true)
				elseif _G.BetterWhoFrame_Update then
					_G.BetterWhoFrame_Update(true)
				end
			end

			local function CreateRadio(text, value, sortType)
				local radio = rootDescription:CreateButton(text, function() end, { value = value, sortType = sortType })
				radio:SetIsSelected(IsSelected)
				radio:SetResponder(SetSelected)
				radio:AddInitializer(function(button, description, menu)
					-- Ensure dropdown items use the correct font
					local fontString = button.fontString or button.Text
					if fontString then
						fontString:SetFontObject("BetterFriendlistFontNormalSmall")
					end
				end)
			end

			CreateRadio(ZONE, 1, "zone")
			CreateRadio(GUILD, 2, "guild")
			CreateRadio(RACE, 3, "race")
		end,
	}, nil, nil)

	if self.GenerateMenu then
		self:GenerateMenu()
	end
end

-- Export mixins globally for XML access
_G.BetterFriendlistWhoFrameEditBoxMixin = BetterFriendlistWhoFrameEditBoxMixin
_G.BetterFriendlistWhoFrameColumnDropdownMixin = BetterFriendlistWhoFrameColumnDropdownMixin

-- ========================================
-- WHO SEARCH BUILDER
-- ========================================

-- Race lists for dropdown, split by faction (English internal names used in WHO queries)
-- Global Wrapper Functions for XML Access
-- ========================================

-- Global wrapper for WHO list button OnClick
function _G.BetterWhoListButton_OnClick(button, mouseButton)
	if WhoFrame and WhoFrame.OnButtonClick then
		WhoFrame:OnButtonClick(button, mouseButton)
	end
end

-- ========================================
-- Module Return
-- ========================================

-- Export module to BFL namespace (required for BFL.WhoFrame access)
BFL.WhoFrame = WhoFrame

BFL.DeferredViewsSources = BFL.DeferredViewsSources or {}
BFL.DeferredViewsSources.WhoFrame = function()
	return ApplyDefaultSlugToButton, ApplyDefaultSlugToFontString, CountSelectedWhoFilters, DecodeWhoQueryValue, GetAccentColor, GetWhoQueryFieldMap, IsModernDropdown, SetModernBFLIconColor, TokenizeWhoQuery
end

BFL.DeferredViewsSources = BFL.DeferredViewsSources or {}
BFL.DeferredViewsSources.WhoWindow = function()
	return ApplyBetterFriendlistHeaderButtonFonts, ApplyBetterFriendlistSmallButtonFonts,
		ApplyDefaultSlugToFontString, ApplyZebraStripe, BUTTON_HEIGHT, FontManager,
		GetClassicColumnDropdownVisualWidth, GetWhoResult, GetWhoSearchInstructions, IsModernDropdown,
		LEGACY_SEARCH_BOTTOM_OFFSET, NAME_OFFSET_WITHOUT_ICON, NAME_OFFSET_WITH_ICON,
		WHO_CLASSIC_DROPDOWN_X_OFFSET, WHO_HEADER_INSET_X, WHO_HEADER_OVERLAP, WHO_SCROLLBAR_RESERVE,
		ZEBRA_EVEN_COLOR, viewState
end

return WhoFrame
