-- Modules/RecentAllies.lua
-- Recent Allies System Module
-- Manages the recent allies list, data provider, and player interactions

local ADDON_NAME, BFL = ...

-- Register Module
local RecentAllies = BFL:RegisterModule("RecentAllies", {})

local function SafeValue(value, expectedType, fallback)
	if (BFL.IsSecret and BFL:IsSecret(value)) or type(value) ~= expectedType then return fallback end
	if expectedType == "table" and ((issecrettable and issecrettable(value)) or (canaccesstable and not canaccesstable(value))) then
		return fallback
	end
	if expectedType == "string" and value == "" then return fallback end
	if expectedType == "number" and (value ~= value or value == math.huge or value == -math.huge) then return fallback end
	return value
end

local function SafeTable(value)
	return SafeValue(value, "table", {})
end

-- Copy only documented, readable fields. Native results stay untouched, and
-- secrets never enter comparisons, formatting, action arguments or storage.
function RecentAllies:NormalizeAlly(value)
	if not SafeValue(value, "table") then return nil end
	local character, state, interaction = SafeTable(value.characterData), SafeTable(value.stateData), SafeTable(value.interactionData)
	local data = { characterData = {}, stateData = {}, interactionData = { interactions = {} } }
	-- Keep BFL's preview marker across the private copy, never authorizing a
	-- native menu or invite for synthetic identities.
	data._isMock = SafeValue(value._isMock, "boolean", false)
	for _, key in ipairs({ "guid", "name", "fullName", "realmName" }) do
		data.characterData[key] = SafeValue(character[key], "string")
	end
	if not data.characterData.name and not data.characterData.fullName then return nil end
	for _, key in ipairs({ "level", "classID", "raceID", "sex" }) do
		data.characterData[key] = SafeValue(character[key], "number", 0)
	end
	for _, key in ipairs({ "isOnline", "isAFK", "isDND", "isConvertedLegacyFriend", "friendRequestSentThisSession", "hasFriendRequestPending" }) do
		data.stateData[key] = SafeValue(state[key], "boolean", false)
	end
	data.stateData.currentLocation = SafeValue(state.currentLocation, "string")
	data.stateData.pinExpirationDate = SafeValue(state.pinExpirationDate, "number")
	data.interactionData.note = SafeValue(interaction.note, "string")
	for index, entry in ipairs(SafeTable(interaction.interactions)) do
		if index > 100 then break end
		local raw = SafeTable(entry)
		local description = SafeValue(raw.description, "string")
		if description and description ~= "" then
			local context = SafeTable(raw.contextData)
			data.interactionData.interactions[#data.interactionData.interactions + 1] = {
				type = SafeValue(raw.type, "number"), description = description,
				timestamp = SafeValue(raw.timestamp, "number"),
				contextData = {
					locationName = SafeValue(context.locationName, "string"),
					itemID = SafeValue(context.itemID, "number"),
					activityDifficultyID = SafeValue(context.activityDifficultyID, "number"),
					activityDifficultyLevel = SafeValue(context.activityDifficultyLevel, "number"),
				},
			}
		end
	end
	-- Sort a private copy, putting undated entries last and retaining ties.
	for index, entry in ipairs(data.interactionData.interactions) do entry.order = index end
	table.sort(data.interactionData.interactions, function(a, b)
		local left, right = a.timestamp or -1, b.timestamp or -1
		if left ~= right then return left > right end
		return a.order < b.order
	end)
	return data
end

function RecentAllies:NormalizeList(values)
	local result = {}
	for _, value in ipairs(SafeTable(values)) do
		local ally = self:NormalizeAlly(value)
		if ally then result[#result + 1] = ally end
	end
	return result
end

function RecentAllies:IsStreamerModeActive()
	local streamer = BFL.StreamerMode
	return streamer and streamer:IsActive() or false
end

-- ========================================
-- Module Dependencies
-- ========================================

-- No direct dependencies, uses global WoW API

-- ========================================
-- Local Variables
-- ========================================

-- Recent Allies List Events
local RecentAlliesListEvents = {
	"RECENT_ALLIES_CACHE_UPDATE",
	"RECENT_ALLIES_DATA_READY",
}

-- Current search text for filtering
RecentAllies.searchText = ""
RecentAllies.selectedFilters = {}

local STATUS_FILTER_OPTIONS = {
	{ id = "online", field = "isOnline", global = "SOCIAL_UI_PRESENCE_TYPE_LABEL_ONLINE", fallback = "FILTER_ONLINE" },
	{ id = "away", field = "isAFK", global = "SOCIAL_UI_PRESENCE_TYPE_LABEL_AWAY", fallback = "STATUS_AWAY" },
	{ id = "busy", field = "isDND", global = "SOCIAL_UI_PRESENCE_TYPE_LABEL_BUSY", fallback = "STATUS_BUSY" },
	{ id = "offline", field = "isOffline", global = "SOCIAL_UI_PRESENCE_TYPE_LABEL_OFFLINE", fallback = "FILTER_OFFLINE" },
}

local INTEREST_FILTER_OPTIONS = {
	{ id = "professions", enum = "Professions", global = "SOCIAL_UI_BATTLE_NET_FRIEND_TAG_LABEL_PROFESSIONS", fallback = "FRIEND_TAGS_BLIZZARD_PROFESSIONS" },
	{ id = "pvp", enum = "PvP", global = "SOCIAL_UI_BATTLE_NET_FRIEND_TAG_LABEL_PVP", fallback = "FRIEND_TAGS_BLIZZARD_PVP" },
	{ id = "raiding", enum = "Raiding", global = "SOCIAL_UI_BATTLE_NET_FRIEND_TAG_LABEL_RAIDING", fallback = "FRIEND_TAGS_BLIZZARD_RAIDING" },
	{ id = "dungeons", enum = "Dungeons", global = "SOCIAL_UI_BATTLE_NET_FRIEND_TAG_LABEL_DUNGEONS", fallback = "FRIEND_TAGS_BLIZZARD_DUNGEONS" },
	{ id = "delves", enum = "Delves", global = "SOCIAL_UI_BATTLE_NET_FRIEND_TAG_LABEL_DELVE", fallback = "FRIEND_TAGS_BLIZZARD_DELVES" },
	{ id = "questing", enum = "Questing", global = "SOCIAL_UI_BATTLE_NET_FRIEND_TAG_LABEL_QUESTING", fallback = "FRIEND_TAGS_BLIZZARD_QUESTING" },
	-- Build 68675's generated enum has only six values. Keep this dynamic so a
	-- later PTR can expose RolePlaying without making the current menu error.
	{ id = "roleplaying", enum = "RolePlaying", global = "SOCIAL_UI_BATTLE_NET_FRIEND_TAG_LABEL_ROLEPLAYING", fallback = "FRIEND_TAGS_BLIZZARD_ROLEPLAYING" },
}

local function CanUseNativeRecentAlliesSearch()
	return BFL.IsMainline and C_RecentAllies and type(C_RecentAllies.SearchRecentAllies) == "function"
end

function RecentAllies.ResolveSearchSchema(enumRoot, recentAlliesAPI)
	enumRoot = type(enumRoot) == "table" and enumRoot or {}
	recentAlliesAPI = type(recentAlliesAPI) == "table" and recentAlliesAPI or {}
	if type(enumRoot.RecentAlliesInteractionCategoryFilter) == "table" then
		return {
			kind = "interactionCategoryFilters",
			field = "interactionCategoryFilters",
			enum = enumRoot.RecentAlliesInteractionCategoryFilter,
			isSupported = recentAlliesAPI.IsInteractionCategoryFilterSupportedForCurrentGameType,
		}
	end
	if type(enumRoot.RecentAlliesFriendTag) == "table" then
		return {
			kind = "interests",
			field = "interests",
			enum = enumRoot.RecentAlliesFriendTag,
		}
	end
	return nil
end

function RecentAllies.IsSearchFilterValueSupported(schema, enumValue)
	if not schema or enumValue == nil then
		return false
	end
	if type(schema.isSupported) ~= "function" then
		return true
	end
	local ok, supported = pcall(schema.isSupported, enumValue)
	return ok and not BFL:IsSecret(supported) and supported == true
end

function RecentAllies:GetSearchSchema()
	return self.ResolveSearchSchema(Enum, C_RecentAllies)
end

function RecentAllies:IsSystemEnabled()
	local evaluator = C_RecentAllies and (C_RecentAllies.IsSystemEnabled or C_RecentAllies.IsRecentAlliesEnabled)
	if type(evaluator) ~= "function" then
		return false
	end
	local ok, enabled = pcall(evaluator)
	return ok and not BFL:IsSecret(enabled) and enabled == true
end

local function GetDataReadiness()
	local evaluator = C_RecentAllies and C_RecentAllies.IsRecentAllyDataReady
	if type(evaluator) == "function" then
		local ok, ready = pcall(evaluator)
		if ok then
			return SafeValue(ready, "boolean")
		end
	end
end

function RecentAllies:IsDataReady()
	return GetDataReadiness() == true
end

local function TraceNativeLoad(...)
	BFL:DebugPrint("[BFL-RA]", ...)
end

function RecentAllies:HideNativeLoadProxy()
	self.nativeLoadTab = nil
	if self.nativeLoadProxy and not InCombatLockdown() then
		self.nativeLoadProxy:Hide()
	end
end

function RecentAllies:HideNativeLoadView()
	if self.nativeLoadTimer then
		self.nativeLoadTimer:Cancel()
		self.nativeLoadTimer = nil
	end
	if self.nativeLoadHost and not InCombatLockdown() then
		self.nativeLoadHost:Hide()
	end
end

function RecentAllies:CreateNativeLoadProxy()
	C_AddOns.LoadAddOn("Blizzard_RecentAllies")
	local host = CreateFrame("Frame", nil, UIParent, "SecureFrameTemplate")
	host:Hide()
	host:SetAlpha(0)
	host:SetSize(300, 260)
	host:SetPoint("BOTTOMRIGHT", UIParent, "TOPLEFT", -64, 64)
	local view = CreateFrame("Frame", nil, host, "RecentAlliesListTemplate")
	if not view:GetScript("OnShow") then
		return
	end
	view:SetAllPoints()

	local proxy = CreateFrame("Button", nil, UIParent, "SecureHandlerClickTemplate,SecureHandlerStateTemplate")
	proxy:Hide()
	proxy:EnableMouse(true)
	proxy:SetPropagateMouseMotion(true)
	proxy:SetFrameStrata("TOOLTIP")
	proxy:SetFrameLevel(10000)
	proxy:RegisterForClicks("LeftButtonUp")
	proxy:SetFrameRef("viewHost", host)
	-- The native list requests data in OnShow. Its own host avoids the
	-- sounds and panel management of Blizzard's full friends window.
	proxy:SetAttribute("_onclick", [[
		if button == "LeftButton" and not down then
			local host = self:GetFrameRef("viewHost")
			host:Hide(true)
			host:Show(true)
		end
	]])
	proxy:SetAttribute("_onstate-combat", [[
		if newstate == "combat" then
			self:Hide()
			self:GetFrameRef("viewHost"):Hide(true)
		end
	]])
	RegisterStateDriver(proxy, "combat", "[combat] combat; nocombat")
	proxy:SetScript("OnLeave", function()
		self:HideNativeLoadProxy()
	end)
	proxy:SetScript("PostClick", function()
		local tab = self.nativeLoadTab
		self:HideNativeLoadProxy()
		if not tab or not tab:IsVisible() or not tab:IsEnabled() then
			self:HideNativeLoadView()
			return
		end
		TraceNativeLoad("Isolated Blizzard view visible", view:IsVisible())
		if self.nativeLoadTimer then
			self.nativeLoadTimer:Cancel()
		end
		self.nativeLoadTimer = C_Timer.NewTimer(5, function()
			self.nativeLoadTimer = nil
			self:HideNativeLoadView()
		end)
		-- The overlay receives the mouse release instead of the side tab.
		-- Its original handler plays the click sound and selects the section.
		local onMouseUp = tab.SetCustomOnMouseUpHandler and tab:GetScript("OnMouseUp")
		if onMouseUp then
			onMouseUp(tab, "LeftButton", true)
		else
			BFL:GetModule("FriendsUI"):SelectSection("recent_allies")
		end
	end)
	self.nativeLoadHost, self.nativeLoadProxy = host, proxy
end

function RecentAllies:ShowNativeLoadProxy(tab)
	if InCombatLockdown() or not tab:IsVisible() or not tab:IsEnabled() or not self:IsSystemEnabled()
		or GetDataReadiness() == nil
	then
		return
	end
	local left, bottom, width, height = tab:GetScaledRect()
	if not left or not bottom or not width or not height or width <= 0 or height <= 0 then
		return
	end
	if not self.nativeLoadProxy and not self.nativeLoadSetupFailed then
		local ok, err = pcall(self.CreateNativeLoadProxy, self)
		self.nativeLoadSetupFailed = not self.nativeLoadProxy
		if self.nativeLoadSetupFailed then
			TraceNativeLoad("Isolated Blizzard view unavailable", not ok and err or nil)
		end
	end
	local proxy = self.nativeLoadProxy
	if not proxy then
		return
	end
	local scale = UIParent:GetEffectiveScale()
	proxy:ClearAllPoints()
	proxy:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left / scale, bottom / scale)
	proxy:SetSize(width / scale, height / scale)
	self.nativeLoadTab = tab
	proxy:Show()
end

function RecentAllies:BindNativeLoadTab(tab)
	if not self.nativeLoadEnabled or not tab or tab.bflNativeRecentAlliesLoad then
		return
	end
	tab.bflNativeRecentAlliesLoad = true
	tab:HookScript("OnEnter", function(button) self:ShowNativeLoadProxy(button) end)
	tab:HookScript("OnHide", function(button)
		if self.nativeLoadTab == button then
			self:HideNativeLoadProxy()
		end
	end)
end

function RecentAllies:InitializeNativeLoad()
	if not BFL.IsRetail or BFL.IsForever or self.nativeLoadEnabled then
		return
	end
	self.nativeLoadEnabled = true
	BFL:RegisterEventCallback("PLAYER_REGEN_DISABLED", function()
		self:HideNativeLoadProxy()
		self:HideNativeLoadView()
	end, 20)

	local header = BetterFriendsFrame and BetterFriendsFrame.FriendsTabHeader
	self:BindNativeLoadTab(header and header.Tab2)
	local friendsUI = BFL:GetModule("FriendsUI")
	for _, tab in ipairs(friendsUI.sideTabs or {}) do
		if tab.sectionID == "recent_allies" then
			self:BindNativeLoadTab(tab)
		end
	end
end

-- ========================================
-- Public API
-- ========================================

-- Initialize (called from ADDON_LOADED)
function RecentAllies:Initialize()
	-- Capability-gated Mainline feature (Midnight Standard and Forever).
	if not BFL.HasRecentAllies then
		-- BFL:DebugPrint("|cffffcc00BFL RecentAllies:|r Not available in Classic - module disabled")
		return
	end
	BFL:RegisterEventCallback("RECENT_ALLIES_SYSTEM_STATUS_UPDATED", function()
		self:OnSystemStatusUpdated()
	end, 20)
	self:InitializeNativeLoad()
end

function RecentAllies:OnSystemStatusUpdated()
	self:HideNativeLoadProxy()
	self:HideNativeLoadView()
	local FriendsUI = BFL:GetModule("FriendsUI")
	if InCombatLockdown and InCombatLockdown() then
		if FriendsUI then FriendsUI.pendingNavigationRefresh = true end
		return
	end
	if not BetterFriendsFrame or not BetterFriendsFrame:IsShown() then
		if FriendsUI then
			FriendsUI.navigationDirty = true
		end
		return
	end
	if FriendsUI then
		if FriendsUI:IsModernActive() then
			FriendsUI:RefreshNavigation()
		else
			local selectedSection = FriendsUI:GetSelectedSection()
			if not FriendsUI:IsSectionAvailable(selectedSection) then
				FriendsUI:SelectSection(FriendsUI:BuildAvailableSectionIDs()[1] or "friends")
			else
				FriendsUI:RestoreLegacyTabs(false)
			end
		end
	end

	local frame = BetterFriendsFrame and BetterFriendsFrame.RecentAlliesFrame
	if frame and frame:IsShown() then
		self:Refresh(frame, ScrollBoxConstants.RetainScrollPosition)
	end
end

function RecentAllies:OnStreamerModeChanged()
	if self.RefreshStreamerModeView then self:RefreshStreamerModeView() end
end

-- The Table editor also formats samples before the Recent Allies tab loads.
function RecentAllies:GetDisplayName(characterData, useFullName)
	-- Both row renderers receive the readable character data from NormalizeAlly.
	if characterData.fullName
		and (useFullName or BFL.AreRegionalUniqueNamesEnabled and BFL.AreRegionalUniqueNamesEnabled())
	then
		return characterData.fullName
	end
	return characterData.name or characterData.fullName or UNKNOWN or ""
end

function RecentAllies:GetInteractionText(interaction)
	local text = interaction.description
	local context = interaction.contextData or {}
	if context.locationName and context.locationName ~= "" then
		text = text .. " — " .. context.locationName
	end
	if context.activityDifficultyLevel and context.activityDifficultyLevel > 0 then
		text = text .. " (" .. context.activityDifficultyLevel .. ")"
	end
	return text
end

RecentAllies.GetViewSources = function()
	return CanUseNativeRecentAlliesSearch, INTEREST_FILTER_OPTIONS, RecentAlliesListEvents,
		STATUS_FILTER_OPTIONS, SafeValue, TraceNativeLoad
end

function RecentAllies:SetSearchText(text, skipRefresh)
	local newText = text or ""
	if self.searchText == newText then
		return
	end
	self.searchText = newText

	if skipRefresh or not self.Refresh then return end

	-- Refresh the list with the new search filter
	local frame = BetterFriendsFrame and BetterFriendsFrame.RecentAlliesFrame
	if frame and frame:IsShown() then
		self:Refresh(frame, ScrollBoxConstants.DiscardScrollPosition)
	end
end
