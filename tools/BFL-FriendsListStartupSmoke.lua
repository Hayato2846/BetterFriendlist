-- Lua 5.4: lua tools/BFL-FriendsListStartupSmoke.lua <repo> [--reproduce]
-- Loads the complete production module: startup, updates, sorting and display
-- rows are real. Blizzard C APIs, frame geometry and painting are mocked.
local repo = assert(arg[1], "repository root is required")
local function read(path)
	if arg[2] == "--performance-fixture" and arg[3] then arg[3](path) end
	local file = assert(io.open(repo .. "/" .. path, "rb"))
	local content = file:read("*a"); file:close(); return content
end
local source = read("Modules/FriendsList.lua")
if arg[2] == "--reproduce" then
	-- Restore only the old guard in memory, never in the working tree.
	local replacements
	source, replacements = source:gsub("if not IsBNetFriendIdentityReady%(accountInfo%) then",
		"if not accountInfo.battleTag or accountInfo.battleTag == \"\" then", 1)
	assert(replacements == 1, "production readiness guard anchor missing")
end
local coreSource = read("Core.lua")
local eventStart = assert(coreSource:find("function BFL:FireEventCallbacks(", 1, true))
local eventEnd = assert(coreSource:find("-- Normalize a WoW friend identity.", eventStart, true))
local eventSource = coreSource:sub(eventStart, eventEnd - 1)
local forceStart = assert(coreSource:find("function BFL:ForceRefreshFriendsList(", 1, true))
local forceEnd = assert(coreSource:find("function BFL:ScheduleFriendsListRefresh(", forceStart, true))
local forceSource = coreSource:sub(forceStart, forceEnd - 1)
local mainSource = read("BetterFriendlist.lua")
local uidStart = assert(mainSource:find("function GetFriendUID(", 1, true))
local uidEnd = assert(mainSource:find("-- DISPLAY MANAGEMENT", uidStart, true))
local globalUIDSource = mainSource:sub(uidStart, uidEnd - 1)
local assertions = 0
local function check(value, message) assertions = assertions + 1; assert(value, message) end
local function equal(actual, expected, message)
	check(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function game(online)
	return { isOnline = online, clientProgram = "WoW", wowProjectID = 18, characterName = "Ada Lovelace",
		characterLevel = 0, realmID = 100, realmName = "Home", areaName = "Elwynn", factionName = "Alliance",
		isInCurrentRegion = true, playerGuid = "Player-42", gameAccountID = 123, classID = 1, regionID = 3 }
end
local function title(id, online)
	return { bnetAccountID = id or 42, accountName = "Ada Lovelace", battleTag = "", friendLevel = 3,
		gameAccountInfo = game(online ~= false), friendTags = {} }
end
local function normal(tag)
	return { bnetAccountID = 43, accountName = "Other friend", battleTag = tag, friendLevel = 1,
		gameAccountInfo = game(true), friendTags = {} }
end
local protectedAccount = setmetatable({}, { __index = function() error("Protected account labels must not be inspected") end })
local function setup(accounts, options)
	options = options or {}
	local BFL = { L = {}, modules = {}, IsRetail = not options.classic, IsMainline = not options.classic,
		IsForever = not options.classic, IsClassic = options.classic == true, HasModernScrollBox = options.modern == true }
	function BFL:RegisterModule(name, module) self.modules[name] = module; self[name] = module; return module end
	function BFL:GetModule(name) return self.modules[name] end
	function BFL:RegisterLocale() end
	function BFL:IsSecret(value) return value == protectedAccount end
	function BFL:StripAccents(text) return text:lower() end
	function BFL:GetSafeAccountName(name, tag) return name or tag or "Unknown" end
	local timers, eventCallbacks, hooks = {}, {}, {}
	BFL.EventCallbacks = {}
	function BFL:RegisterEventCallback(event, callback)
		eventCallbacks[event] = callback
		self.EventCallbacks[event] = { { callback = callback } }
	end
	function BFL:NormalizeWoWFriendName(name, playerRealm)
		return self.NormalizePlayerIdentityName(name, nil, playerRealm)
	end
	BFL.FontManager = { ResolveFontPath = function() return "TestFont" end, GetFontFlags = function() return "" end }
	local settings = { quickFilter = "all", primarySort = "status", secondarySort = "name", colorClassNames = options.colorClassNames == true,
		showFactionIcons = options.showFactionIcons == true, compactMode = options.compact == true,
		enableSmoothScrolling = options.smoothScrolling }
	BFL.modules.DB = {
		Get = function(_, key, fallback) if not key then return settings end; if settings[key] ~= nil then return settings[key] end; return fallback end,
		Set = function(_, key, value) settings[key] = value end,
		GetNameFormatString = function() return options.nameFormat or "%name% (%character%)" end,
		GetInfoFormatString = function() return "%zone%" end,
		IsInfoDisabled = function() return false end,
		GetNickname = function() return "" end,
		GetFriendGroups = function() return {} end,
	}
	local shown = not options.closedAtStartup
	local frame = { IsShown = function() return shown end, GetWidth = function() return 440 end,
		HookScript = function(_, name, callback) hooks[name] = callback end }
	local env = setmetatable({ BFL = BFL, BFL_LOCALE_ENUS = BFL.L, BetterFriendsFrame = frame,
		BetterFriendlistDB = { friendGroups = {}, knownCharacters = options.knownCharacters }, SlashCmdList = {}, StaticPopupDialogs = {},
		Enum = { BattleNetFriendLevel = { BattleTag = 1, RealID = 2, Title = 3 }, GameMode = { Standard = 0 } },
		BNET_CLIENT_WOW = "WoW", WOW_PROJECT_ID = 18, WOW_PROJECT_MAINLINE = 1, WOW_PROJECT_CLASSIC = 2,
		UnitFactionGroup = function() return "Alliance" end, GetRealmID = function() return 100 end,
		GetNormalizedRealmName = function() return "Home" end, GetRealmName = function() return "Home" end,
		GetCurrentRegion = function() return 3 end, GetServerTime = function() return 1700000000 end,
		GetCVarBool = function() return false end, BNGetNumFriendInvites = function() return 0 end,
		debugprofilestop = options.profileTime,
		C_PartyInfo = { CanFormCrossFactionParties = function() return false end },
		C_QuestSession = { Exists = function() return false end },
		C_GameRules = { GetActiveGameMode = function() return 0 end },
		RegionalUniqueNamesEnabled = function() return not options.classic end,
		RAID_CLASS_COLORS = { WARRIOR = { r = 199/255, g = 156/255, b = 110/255, colorStr = "ffc79c6e" }, MAGE = { r = 105/255, g = 204/255, b = 240/255, colorStr = "ff69ccf0" } },
		wipe = function(value) for key in pairs(value) do value[key] = nil end; return value end,
		strtrim = function(value) return value:match("^%s*(.-)%s*$") end,
		strsplit = function(delimiter, value)
			local first, last = value:find(delimiter, 1, true)
			if first then return value:sub(1, first - 1), value:sub(last + 1) end
			return value
		end,
	}, { __index = _G })
	env._G = env
	env.C_Timer = {
		After = function(delay, callback) timers[#timers + 1] = { delay = delay, callback = callback } end,
		NewTimer = function(delay, callback)
			local timer = { delay = delay, callback = callback, Cancel = function(self) self.cancelled = true end }
			timers[#timers + 1] = timer; return timer
		end,
	}
	env.C_BattleNet = {
		GetFriendAccountInfo = function(index) return accounts[index] end,
		GetFriendNumGameAccounts = function(index) return accounts[index].gameAccountInfo.isOnline and 1 or 0 end,
		GetFriendGameAccountInfo = function(index) return accounts[index].gameAccountInfo end,
		AreTitleFriendCustomNamesEnabled = function() return true end,
		GetCustomTitleFriendName = function(id) return options.aliases and options.aliases[id] end,
	}
	env.BNGetNumFriends = function() return options.count or #accounts, #accounts, 0 end
	env.C_FriendList = { GetNumFriends = function() return 0 end }
	if options.configure then options.configure(BFL, env) end
	local function execute(content, label) return assert(load(content, "@" .. label, "t", env))("BetterFriendlist", BFL) end
	execute(read("Locales/enUS.lua"), "Locales/enUS.lua")
	execute(read("Data/ClassColors.lua"), "Data/ClassColors.lua")
	execute(read("Utils/ClassicCompat.lua"), "Utils/ClassicCompat.lua")
	execute(read("Utils/FriendNotes.lua"), "Utils/FriendNotes.lua")
	execute(read("Utils/FriendActions.lua"), "Utils/FriendActions.lua")
	execute(read("Modules/KnownCharacters.lua"), "Modules/KnownCharacters.lua")
	execute(read("Utils/ClassUtils.lua"), "Utils/ClassUtils.lua")
	execute(read("Modules/FilterSortRegistry.lua"), "Modules/FilterSortRegistry.lua")
	execute(globalUIDSource, "BetterFriendlist global UID helper")
	execute(eventSource, "Core event dispatcher")
	execute(source, "Modules/FriendsList.lua")
	function BFL:LoadDeferredViews()
		if not self.DeferredViewsReady then
			execute(read("BetterFriendlist_DeferredViews/FriendsListRenderer.lua"), "FriendsListRenderer.lua")
			assert(load(read("BetterFriendlist_DeferredViews/FriendsListPresentation.lua"), "@FriendsListPresentation.lua", "t", env))(
				"BetterFriendlist_DeferredViews", { BFL = self })
			assert(load(read("BetterFriendlist_DeferredViews/FriendsListWindow.lua"), "@FriendsListWindow.lua", "t", env))(
				"BetterFriendlist_DeferredViews", { BFL = self })
			self.DeferredViewsReady = true
		end
		return true
	end
	local list = BFL.FriendsList
	if not options.closedAtStartup then BFL:LoadDeferredViews() end
	local paints, renderClassic = 0, list.RenderClassicButtons
	list.RenderClassicButtons = function() paints = paints + 1 end -- Painting only; real rows are in classicDisplayList.
	if options.modern then
		local provider
		list.scrollBox = { GetDataProvider = function() return provider end, GetWidth = function() return 396 end,
			SetDataProvider = function(_, nextProvider) provider = nextProvider; paints = paints + 1 end }
		env.CreateDataProvider = function()
			local value = { rows = {} }
			function value:Insert(row) self.rows[#self.rows + 1] = row end
			function value:Enumerate() return ipairs(self.rows) end
			return value
		end
	end
	list:Initialize()
	return { list = list, BFL = BFL, accounts = accounts, env = env, hooks = hooks, events = eventCallbacks, timers = timers, execute = execute,
		setShown = function(value) shown = value end, paints = function() return paints end, renderClassic = renderClassic,
		rows = function() return options.modern and list.scrollBox:GetDataProvider().rows or list.classicDisplayList end,
	}
end
-- Reuse the same harness against either benchmark source tree.
if arg[2] == "--performance-fixture" then return setup, normal, title end
do
	local context = setup({}, { classic = true, closedAtStartup = true })
	local calls = 0
	function context.list:UpdateFriendsList() calls = calls + 1 end
	context.list:RenderDisplay(true)
	check(not context.BFL.DeferredViewsReady and not context.list.RenderDisplayRows,
		"A forced refresh with the Classic frame hidden leaves the presentation unloaded at login")
	context.list:MarkNeedsRenderOnShow()
	context.setShown(true)
	context.hooks.OnShow()
	check(context.BFL.DeferredViewsReady and context.list.RenderDisplayRows, "Showing the Classic frame loads the renderer")
	equal(calls, 1, "The first Classic show consumes the current pending render state")
end
do
	local context = setup({})
	context.BFL.modules.DB.GetNickname = function(_, uid)
		if uid == "bnet_43" then return "Shared keyword" end
	end
	context.BFL.NativeFriendsSearch = {
		Matches = function(_, friend, text)
			return friend.bnetAccountID == 42 and text == "shared keyword"
		end,
	}
	context.list:SetSearchText("shared keyword", true)
	check(context.list:PassesFilters({ type = "bnet", bnetAccountID = 42 }), "A Blizzard-only match is included")
	check(context.list:PassesFilters({ type = "bnet", bnetAccountID = 43, uid = "bnet_43" }), "A BFL nickname match is included")
	check(context.list:PassesFilters({ type = "bnet", bnetAccountID = 44, note = "Shared keyword" }), "A BFL note match is included")
	check(not context.list:PassesFilters({ type = "bnet", bnetAccountID = 45 }), "A friend matching neither search is filtered")
end
do
	local account = normal("Test#1234")
	local context = setup({ account })
	local BFL, env, list = context.BFL, context.env, context.list
	local accountReads = 0
	env.C_BattleNet.GetFriendAccountInfo = function(index)
		accountReads = accountReads + 1
		return context.accounts[index]
	end
	list:UpdateFriendsList()
	local roster, version = list.friendsList, BFL.FriendsListVersion
	local displayedFriend = roster[1]
	local isNativeMatch = false
	BFL.NativeFriendsSearch = { Matches = function() return isNativeMatch end }
	list:SetSearchText("talebound", true)
	list:RenderDisplay()
	local function IsFriendDisplayed()
		for _, row in ipairs(context.rows()) do
			if row.friend == displayedFriend then return true end
		end
		return false
	end
	local function ApplyNativeRefresh(reason)
		accountReads = 0
		list.lastBuildInputs = nil
		list:ScheduleRefresh(reason, 0.05)
		assert(list.scheduledRefreshTimer, "native search schedules a display refresh").callback()
		equal(accountReads, 0, reason .. " does not read Battle.net accounts")
		equal(list.friendsList, roster, reason .. " keeps the roster")
		equal(BFL.FriendsListVersion, version, reason .. " keeps the roster version")
	end

	check(not IsFriendDisplayed(), "active search starts without a matching friend")
	isNativeMatch = true
	ApplyNativeRefresh("native-friend-search")
	check(IsFriendDisplayed(), "native matches refilter the existing roster")
	isNativeMatch = false
	ApplyNativeRefresh("native-friend-search")
	check(not IsFriendDisplayed(), "removing a native match hides the existing row")
	list:SetSearchText("", true)
	ApplyNativeRefresh("native-friend-search-release")
	check(IsFriendDisplayed(), "releasing native search restores the unfiltered roster")
end
do
	local context = setup({ normal("Idle#1234") })
	local list, BFL = context.list, context.BFL
	local tags = context.execute(read("Modules/FriendTags.lua"), "FriendTags")
	local friend = { type = "bnet", index = 1, uid = "bnet_Tag#1234", battleTag = "Tag#1234",
		bnetAccountID = 42, connected = false, bflFriendAction = { kind = "bnet", id = 42, tag = "Tag#1234" },
		displayName = "Display-only text", _sort_status = 8,
		_bflFriendTagsCacheKeys = { row = "row|bnet|1", broker = "broker|bnet|1" } }
	local roster = { friend }
	local snapshot = { records = roster }
	local cache = {
		tagsByFriendSurface = { ["row|bnet|1"] = {}, ["group|bnet|1"] = {}, ["broker|bnet|1"] = {},
			["search|bnet|1"] = {}, ["filter|bnet|1"] = {} },
		tooltipTextByFriend = { ["tooltipText|bnet|1"] = false },
		brokerTextByFriend = { ["brokerText|bnet|1"] = "Friends" },
		menuTagLayouts = { menu = {} },
		friendCacheEntries = 7,
	}
	tags.runtimeCache = cache
	local index = {}
	list.friendsList, list.bnetFriendsByIndex, list.chunkedTableSnapshot = roster, index, snapshot
	context.setShown(false)
	context.hooks.OnHide()
	local firstTimer = assert(list.idlePresentationTimer)
	equal(firstTimer.delay, 15, "Closing starts the idle grace period")
	context.setShown(true)
	list.UpdateFriendsList = function() end
	context.hooks.OnShow()
	check(firstTimer.cancelled, "A warm reopen cancels the grace-period timer")
	context.setShown(false)
	list.friendsList, list.bnetFriendsByIndex, list.chunkedTableSnapshot = roster, index, snapshot
	tags.runtimeCache = cache
	context.hooks.OnHide()
	local secondTimer = assert(list.idlePresentationTimer)
	firstTimer.callback()
	equal(list.chunkedTableSnapshot, snapshot, "A stale timer cannot release the current snapshot")
	list.chunkedFriendsListUpdate = {}
	secondTimer.callback()
	local retry = assert(list.idlePresentationTimer)
	equal(list.chunkedTableSnapshot, snapshot, "A working scan keeps its comparison snapshot")
	list.chunkedFriendsListUpdate = nil
	local version = BFL.FriendsListVersion
	retry.callback()
	check(not list.idlePresentationTimer and not list.chunkedTableSnapshot, "Table comparison is released after idle")
	equal(#list.friendsList, 0, "Idle release drops the presentation roster")
	local background = list:GetFriendsForBackground()
	check(background ~= roster and #background == #roster, "Idle release keeps a compact background roster")
	local packed = background[1]
	equal(list.bnetFriendsByIndex[1], packed, "Battle.net index references the compact record")
	equal(list:ResolveFriendByUID(friend.uid), packed, "Closed-window actions resolve the current friend")
	equal(packed.connected, false, "Compaction retains false values")
	equal(packed.bflFriendAction, nil, "The background record does not duplicate its BattleTag identity")
	check(BFL.FriendActions.Same(BFL.FriendActions.Capture(packed), friend.bflFriendAction),
		"Capturing a compact record recreates the same action identity")
	check(packed.displayName == nil and packed._sort_status == nil, "Compaction drops view-only fields")
	equal(tags:NormalizeFriendContext(packed).bnetAccountID, 42, "Native tag menus receive a keyed friend record")
	packed.index = 3
	equal(list:CopyFriendRecord(packed).index, 3, "A native reorder can update the compact record")
	check(not list:CanReuseRosterOnOpen(), "An expired presentation cannot be rendered as a warm reopen")
	equal(BFL.FriendsListVersion, version, "Idle release does not publish a roster update")
	check(cache.tagsByFriendSurface["broker|bnet|1"] and cache.tagsByFriendSurface["filter|bnet|1"]
		and cache.tagsByFriendSurface["search|bnet|1"] and cache.brokerTextByFriend["brokerText|bnet|1"],
		"Idle release keeps Broker, search and filter tag data")
	check(not cache.tagsByFriendSurface["row|bnet|1"] and not cache.tagsByFriendSurface["group|bnet|1"]
		and not next(cache.tooltipTextByFriend) and not cache.menuTagLayouts,
		"Idle release clears row, group, tooltip and menu tag data")
	equal(roster[1]._bflFriendTagsCacheKeys.broker, "broker|bnet|1", "Background tag cache key is retained")
	check(not roster[1]._bflFriendTagsCacheKeys.row, "Display-only tag cache key is released")
	equal(cache.friendCacheEntries, 4, "Removed cache entries are accounted for")
end
local brokerSource = read("Modules/Broker.lua"):gsub("return Broker%s*$", "")
local function LoadBroker(context, testEntry)
	context.BFL.BrokerUtils = {}
	context.env.CreateFrame = function()
		local function noop() end
		return { Hide = noop, SetSize = noop, EnableMouse = noop, SetFrameStrata = noop }
	end
	function context.BFL:AreInteractionsAvailable() return true end
	return context.execute(brokerSource .. testEntry, "Broker")
end
local function LoadBrokerTooltipFunctions(context, exports)
	local broker, state, sources = LoadBroker(context, "\nreturn Broker, viewState, TooltipSources")
	local renderer = read("BetterFriendlist_Interactions/Modules/BrokerTooltip.lua")
	local updated, count = renderer:gsub("return CreateLibQTipTooltip, CreateAdvancedTooltip", "return " .. exports)
	assert(count == 1)
	assert(load(updated, "@BrokerTooltip.lua", "t", context.env))("BetterFriendlist_Interactions", { BFL = context.BFL })
	return context.BFL.InstallBrokerTooltip(broker, state, sources)
end
do
	local options = { nameFormat = "%GaMe% [%AcTiViTy%]" }
	local context = setup({}, options)
	local BFL = context.BFL
	local format, display, apply = LoadBrokerTooltipFunctions(context,
		"GetFriendDisplayName, GetFriendGameDisplay, ApplyGameAccountToFriend")
	local account = { clientProgram = "WTCG", isOnline = true, richPresence = "Ranked 50%" }
	local row = { type = "bnet", connected = true, accountName = "Friend", friendLevel = 1 }
	apply(row, account)
	equal(format(row), "Hearthstone [Ranked 50%]", "Broker formats game and activity independently")
	equal(display(row), "Hearthstone", "Broker Game column uses the localized product")
	BFL.StreamerMode = { IsActive = function() return false end, ShouldMaskFriend = function(_, level) return level == 1 end }
	equal(format(row), "Hearthstone", "Broker hides masked activity")
	BFL.StreamerMode = { IsActive = function() return true end }
	equal(format(row), "Hearthstone", "Broker hides activity during streaming")
	BFL.StreamerMode = nil
	account.richPresence = protectedAccount
	equal(format(row), "Hearthstone", "A restricted activity never replaces the title")
	account.richPresence = "Match found"
	equal(format(row), "Hearthstone [Match found]", "Broker refreshes activity without replacing the account")
	apply(row, { clientProgram = "WoW", wowProjectID = 1, classID = 15, isOnline = true })
	equal(format(row), "World of Warcraft", "A preferred WoW login replaces the previous activity")
	check(display(row):find(BFL.L.ACTIVITY_TALEBOUND, 1, true), "Broker still identifies Talebound")
	row.connected, options.nameFormat = false, "%name% (%game%) [%activity%]"
	equal(format(row), "Friend", "Offline broker names omit the game and activity")
	equal(display(row), "", "Offline broker rows omit the game column value")
end
do
	local context = setup({})
	local BFL = context.BFL
	BFL.QTip = {}
	local setTooltip = LoadBroker(context, "\ndataObject = {}; return function(frame) viewState.tooltip = frame end")
	local broker = BFL.Broker
	local timers = {}
	context.env.C_Timer.After = function(_, callback) timers[#timers + 1] = callback end
	local textUpdates = 0
	broker.UpdateBrokerText = function() textUpdates = textUpdates + 1 end
	local function FlushTimers()
		while #timers > 0 do
			local callback = table.remove(timers, 1)
			callback()
		end
	end

	broker:ScheduleBrokerTextUpdate(false)
	broker:ScheduleBrokerTextUpdate(false)
	equal(#timers, 1, "Broker text updates coalesce without a tooltip")
	FlushTimers()
	equal(textUpdates, 1, "Broker text updates with the tooltip closed")

	local filterTooltip = { bflBrokerFilterOpen = true, IsShown = function() return true end }
	setTooltip(filterTooltip)
	BFL.BrokerUtils.IsMenuOpen = function() return true end
	broker:ScheduleBrokerTextUpdate(false)
	broker:ScheduleObservedTooltipRefresh()
	FlushTimers()
	equal(textUpdates, 2, "An open filter menu does not block Broker text updates")
	check(filterTooltip.bflBrokerFilterDirty, "An open filter menu keeps the tooltip refresh pending")
end
do
	local context = setup({})
	local groupId = "tag:raid"
	local states = { [groupId] = true }
	context.env.BetterFriendlistDB.groupStates = states
	context.list.RenderDisplay = function() end
	local marker = 'groupRow:SetScript("OnMouseUp", function(frame, button)'
	local source = read("BetterFriendlist_Interactions/Modules/BrokerTooltip.lua")
	local first = assert(source:find(marker, 1, true))
	local closing = "\n\t\t\t\t\t\t\tend)"
	local last = assert(source:find(closing, first, true))
	local installClick = context.execute("local viewState = {}; return function(groupRow, groupInfo, roster, Broker, groupId)\n"
		.. source:sub(first, last + #closing) .. "\nend", "Broker group click")
	local handlers, renderedStates = {}, {}
	local qtip = { TooltipManager = { RowPrototype = {} }, ScriptManager = {},
		FrameMetatable = { __index = { SetScript = function(_, script, fn) handlers[script] = fn end } } }
	context.BFL.QTip, context.env.unpack = qtip, table.unpack
	context.execute(read("BetterFriendlist_Interactions/Libs/BFL_QTip/Internals/ScriptManager.lua"), "ScriptManager")
	context.execute(read("BetterFriendlist_Interactions/Libs/BFL_QTip/Components/Row.lua"), "Row")
	local row = setmetatable({ EnableMouse = function() end }, { __index = qtip.TooltipManager.RowPrototype })
	local broker = { RefreshTooltip = function() renderedStates[#renderedStates + 1] = states[groupId] end }
	installClick(row, { virtualTagGroup = true }, context.list, broker, groupId)
	handlers.OnMouseUp(row, "LeftButton")
	equal(renderedStates[1], false, "Clicking a collapsed tag group redraws the expanded tooltip")
	handlers.OnMouseUp(row, "LeftButton")
	equal(renderedStates[2], true, "Clicking an expanded tag group redraws the collapsed tooltip")
	local pressed
	row:SetScript("OnMouseDown", function(_, button) pressed = button end)
	handlers.OnMouseDown(row, "RightButton")
	equal(pressed, "RightButton", "An unbound QTip callback sees the native mouse button")
	row:SetScript("OnMouseUp", function(_, bound, button)
		equal(bound, false, "An explicit callback parameter is preserved")
		equal(button, "RightButton", "The button follows an explicit parameter")
	end, false)
	handlers.OnMouseUp(row, "RightButton")
	qtip.ScriptManager:ClearScripts(row)
	check(not handlers.OnMouseUp and not handlers.OnMouseDown, "Released rows keep no stale click handlers")
end
-- CustomNames v1.2.3a fires no Add/Update callback for an unlinked BattleTag.
do
	local tag = "42Solo#1234"
	local otherTag = "42Solo#5678"
	local otherAccount = normal(otherTag)
	otherAccount.bnetAccountID = 44
	local context = setup({ normal(tag), otherAccount }, { modern = true })
	local BFL, env, list = context.BFL, context.env, context.list
	local callbacks, aliases = {}, {}
	local customNames = {
		RegisterCallback = function(_, event, callback) callbacks[event] = callback end,
		Get = function(name) return aliases[name] or name end,
		Set = function(name, alias)
			if alias == "Rejected" then return false end
			local old = aliases[name]
			aliases[name] = alias
			if not alias and old then callbacks.Name_Removed("Name_Removed", name) end
			return true
		end,
	}
	env.LibStub = setmetatable({ GetLibrary = function() end }, {
		__call = function(_, name) if name == "CustomNames" then return customNames end end,
	})
	local installedHooks = 0
	env.hooksecurefunc = function(object, method, hook)
		local original = object[method]
		object[method] = function(...)
			local result = original(...)
			hook(...)
			return result
		end
		installedHooks = installedHooks + 1
	end
	function BFL:ScheduleFriendsListRefresh(reason) list:ScheduleRefresh(reason) end
	env.BetterFriendlistDB.colorClassNames = false
	env.BetterFriendlistDB.nicknames = { bnet_44 = "Unverified previous-session alias" }
	env.C_BattleNet.GetAccountInfoByID = function(id) if id == 44 then return otherAccount end end
	context.execute(read("Modules/Database.lua"), "Database")
	local db = BFL.DB
	db:Initialize()
	equal(installedHooks, 1, "CustomNames Set receives one post-hook")
	equal(aliases[otherTag], nil, "CustomNames never receives a numeric legacy key matched to a new account")
	equal(db:GetNickname("bnet_44"), nil, "BFL doesn't display an old alias under a new contact's account ID")
	db:Initialize()
	equal(installedHooks, 1, "Repeated initialization retains the same post-hook")
	db:Set("nameFormatPreset", "nickname")
	equal(db:GetLibKey("bnet_" .. tag), tag, "Digit-prefixed BattleTags are not mistaken for numeric account IDs")

	-- Track a real Broker refresh with mocked QTip drawing and the production name formatter.
	local brokerName, nicknameColumn, otherBrokerNickname
	local releases = 0
	BFL.QTip = { ReleaseTooltip = function() releases = releases + 1 end }
	context.env.GetFriendDisplayName, context.env.GetBrokerNickname =
		LoadBrokerTooltipFunctions(context, "GetFriendDisplayName, GetBrokerNickname")
	local openBroker = LoadBroker(context, [[
return function(friend, anchor, paint)
	CreateLibQTipTooltip = function(nextAnchor)
		paint(GetFriendDisplayName(friend), GetBrokerNickname(friend), GetBrokerNickname({
			id = "bnet_42Solo#5678", type = "bnet", battleTag = "42Solo#5678",
		}))
		return { anchorFrame = nextAnchor, IsShown = function() return true end, IsMouseOver = anchor.IsMouseOver }
	end
	viewState.tooltip = CreateLibQTipTooltip(anchor)
end
]])
	local function DrainTimers()
		local count = 0
		while #context.timers > 0 do
			local timer = table.remove(context.timers, 1)
			if not timer.cancelled then timer.callback() end
			count = count + 1
			assert(count <= 40, "Unexpected timer loop")
		end
	end

	local hovered = true
	local function OpenBroker()
		openBroker({ id = "bnet_" .. tag, type = "bnet", battleTag = tag, accountName = "Other friend" },
			{ IsMouseOver = function() return hovered end }, function(name, nickname, otherNickname)
				brokerName, nicknameColumn, otherBrokerNickname = name, nickname, otherNickname
			end)
	end
	local function VisibleFriendName(battleTag) return list:ResolveFriendByUID("bnet_" .. (battleTag or tag)).displayName end
	list:UpdateFriendsList()
	db:SetNickname("bnet_" .. otherTag, "Other alias")
	DrainTimers()
	OpenBroker()

	local function CheckAlias(expected)
		check(VisibleFriendName():find(expected, 1, true), "Roster displays " .. expected)
		check(brokerName:find(expected, 1, true), "Broker name displays " .. expected)
		equal(nicknameColumn, expected, "Broker nickname column uses the current alias")
		check(VisibleFriendName(otherTag):find("Other alias", 1, true), "Roster keeps the other same-name account's alias")
		equal(otherBrokerNickname, "Other alias", "Broker keeps the other same-name account's alias")
		equal(env.BetterFriendlistDB.nicknames[tag], expected, "BFL keeps the confirmed alias for offline use")
	end

	check(customNames.Set(tag, "First alias"), "Unlinked BattleTag creation succeeds")
	DrainTimers()
	CheckAlias("First alias")
	equal(releases, 1, "Creation refreshes the already shown broker tooltip")

	local paints = context.paints()
	customNames.Set(tag, "Intermediate alias")
	customNames.Set(tag, "Latest alias")
	DrainTimers()
	CheckAlias("Latest alias")
	equal(context.paints(), paints + 1, "A burst of alias changes rebuilds the visible list once")
	equal(releases, 2, "A burst of alias changes refreshes the visible broker once")

	local version = BFL.NicknameCacheVersion
	equal(customNames.Set(tag, "Rejected"), false, "Post-hook preserves unsuccessful writes")
	DrainTimers()
	equal(BFL.NicknameCacheVersion, version, "A rejected write does not invalidate nicknames")
	CheckAlias("Latest alias")

	check(customNames.Set(tag, nil), "Nickname removal succeeds through the existing callback")
	DrainTimers()
	check(not VisibleFriendName():find("Latest alias", 1, true), "Removal clears the roster nickname")
	equal(nicknameColumn, "", "Removal clears the visible broker nickname")
	equal(env.BetterFriendlistDB.nicknames[tag], nil, "Removal clears the stored BFL alias")

	hovered = false
	context.setShown(false)
	customNames.Set(tag, "After reopening")
	DrainTimers()
	equal(releases, 3, "An unobserved broker tooltip does no work")
	context.setShown(true)
	context.hooks.OnShow()
	DrainTimers()
	hovered = true
	OpenBroker()
	CheckAlias("After reopening")
end

-- Both menu slots expose the new sorters and use the same order in the roster and Broker.
do
	local contacts = { normal("Beta#1234"), normal("PvP#1234"), normal("Alpha#1234") }
	local rules = { "PVE", "PVP", "PVE" }
	for index, contact in ipairs(contacts) do
		contact.bnetAccountID = index + 10
		contact.gameAccountInfo.realmName = "Realm " .. rules[index]
	end

	local context = setup(contacts, { modern = true })
	local BFL, list = context.BFL, context.list
	function BFL:ScheduleFriendsListRefresh(reason) list:ScheduleRefresh(reason) end
	local names = { ["bnet_Beta#1234"] = "Beta", ["bnet_PvP#1234"] = "Alpha", ["bnet_Alpha#1234"] = "Alpha" }
	BFL.modules.DB.GetNickname = function(_, uid) return names[uid] end
	context.execute(read("Modules/FriendsUI.lua"), "FriendsUI")
	BFL.FriendsUI.appliedStyle = "table"
	local function SelectModern(slot, id)
		for _, option in ipairs(BFL.FriendsUI:GetSortMenuItems()[slot].items) do
			if option.value == id then option.func(id); return true end
		end
		return false
	end
	local function SelectLegacy(slot, id)
		local options = {}
		list:PopulateSortMenu({ CreateRadio = function(_, _, _, select, value) options[value] = select end }, slot)
		if options[id] then options[id](id); return true end
		return false
	end

	local createBrokerComparator = LoadBrokerTooltipFunctions(context, "GetRosterComparator")
	local function AssertOrder(expectedSecond, expectedThird)
		list:UpdateFriendsList()
		equal(list.friendsList[1].battleTag, "Alpha#1234", "Both sort keys resolve the first contact")
		equal(list.friendsList[2].battleTag, expectedSecond, "FriendsList honors the primary and secondary choices")
		equal(list.friendsList[3].battleTag, expectedThird, "FriendsList resolves remaining ties")
		local brokerFriends = {}
		for index, contact in ipairs(contacts) do
			brokerFriends[index] = { id = "bnet_" .. contact.battleTag, gameAccountInfo = contact.gameAccountInfo, connected = true }
		end
		table.sort(brokerFriends, createBrokerComparator(BFL.modules.DB:Get()))
		equal(brokerFriends[1].id, "bnet_Alpha#1234", "Broker resolves aliases using its own contact record")
		equal(brokerFriends[2].id, "bnet_" .. expectedSecond, "Broker matches the order selected in the friend list")
	end

	check(SelectModern(1, "ruleset") and SelectModern(2, "nickname"), "Table offers Ruleset primary and Nickname secondary")
	AssertOrder("Beta#1234", "PvP#1234")
	check(SelectModern(1, "nickname") and SelectModern(2, "ruleset"), "Table offers Nickname primary and Ruleset secondary")
	AssertOrder("PvP#1234", "Beta#1234")
	check(SelectLegacy("primary", "ruleset") and SelectLegacy("secondary", "nickname"), "Legacy offers Ruleset primary and Nickname secondary")
	AssertOrder("Beta#1234", "PvP#1234")
	check(SelectLegacy("primary", "nickname") and SelectLegacy("secondary", "ruleset"), "Legacy offers Nickname primary and Ruleset secondary")
	AssertOrder("PvP#1234", "Beta#1234")

	local registry = BFL:GetModule("FilterSortRegistry")
	context.env.BetterFriendlistDB.enableBetaFeatures = true
	context.execute(read("BetterFriendlist_Settings/Modules/FilterSortEditor.lua"), "FilterSortEditor")
	local custom = registry:CreateCustomSorter("faction")
	list:SetTertiarySortEnabled(true)
	local menu = BFL.FriendsUI:GetSortMenuItems()
	local tertiary = {}
	for _, option in ipairs(menu[3].items) do tertiary[#tertiary + 1] = option.value end
	local expected = {}
	for _, option in ipairs(menu[2].items) do
		if option.value ~= list.secondarySort then expected[#expected + 1] = option.value end
	end
	equal(table.concat(tertiary, ","), table.concat(expected, ","), "Modern tertiary offers the remaining secondary choices in order")
	local legacy = {}
	list:PopulateSortMenu({ CreateRadio = function(_, _, _, _, id) legacy[#legacy + 1] = id end }, "tertiary")
	equal(table.concat(legacy, ","), table.concat(expected, ","), "Legacy tertiary offers the same choices as Modern")
	check(SelectLegacy("tertiary", custom), "Tertiary accepts a visible custom sorter")
	check(SelectModern(2, custom), "A tertiary criterion can be moved to secondary")
	equal(BFL.modules.DB:Get("tertiarySort"), "none", "Moving a criterion to secondary clears the conflicting tertiary selection")
	check(SelectModern(3, "ruleset") and SelectModern(1, "ruleset"), "A tertiary criterion can be moved to primary")
	equal(BFL.modules.DB:Get("tertiarySort"), "none", "Moving a criterion to primary clears the conflicting tertiary selection")
end
-- The real roster uses already requested game rows and revalidates the friend index.
for _, modern in ipairs({ false, true }) do
	local account = normal("History#1234")
	account.gameAccountInfo.characterName = "Anchor Prime"
	local context = setup({ account }, { modern = modern })
	local BFL, env, list = context.BFL, context.env, context.list
	local known = BFL:GetModule("KnownCharacters")
	BFL.modules.DB.GetPreferredGameAccount = function() end
	local secondary = game(true)
	secondary.characterName, secondary.raceName, secondary.className = "Remembered Twink", "Human", "Mage"
	secondary.characterLevel, secondary.areaName = 32, nil
	secondary.richPresence = "Forever · PvP · Duskwood"
	local unrelated = normal("Different#1234")
	unrelated.bnetAccountID = 12
	local moved, changeSeat, secondaryReads = false, false, 0
	env.C_BattleNet.GetFriendAccountInfo = function(index)
		return index == 1 and (moved and unrelated or account) or nil
	end
	env.C_BattleNet.GetFriendNumGameAccounts = function() return 2 end
	env.C_BattleNet.GetFriendGameAccountInfo = function(_, k)
		if k == 1 then return account.gameAccountInfo end
		secondaryReads = secondaryReads + 1
		moved = changeSeat
		return secondary
	end
	local streamer = false
	BFL.StreamerMode = { IsActive = function() return streamer end }

	list:UpdateFriendsList()
	equal(#known:GetEntries(account), 0, "Startup does not observe without consent")
	known:SetSetting("enabled", true)
	known:SetSetting("observeBattleNet", true)
	changeSeat = true
	secondary.characterName = "Wrong Seat"
	list:UpdateFriendsList()
	equal(#known:GetEntries(account), 1, "A mid-batch index reassignment preserves only the atomic primary")
	equal(secondaryReads, 2, "Additional tracking does not issue extra indexed game reads")
	moved, changeSeat = false, false
	secondary.characterName = "Remembered Twink"
	list:UpdateFriendsList()
	equal(#known:GetEntries(account), 2, "A validated second active character is remembered")
	equal(secondaryReads, 3, "The roster observes its existing second account result")
	local tooltipText = table.concat(known:GetTooltipLines(account), "\n")
	check(tooltipText:find("Last known zone: Duskwood", 1, true), "Forever recovers the zone from structured presence")
	check(tooltipText:find("Ruleset: PvP", 1, true), "The Forever ruleset is stored separately from the zone")

	account.gameAccountInfo = game(false)
	account.gameAccountInfo.characterName = nil
	list:SetSearchText("remembered twink", true)
	list:UpdateFriendsList()
	local function HasFriendRow()
		for _, row in ipairs(context.rows() or {}) do
			if row.friend and row.friend.battleTag == account.battleTag then return true end
		end
		return false
	end
	check(not list.friendsList[1].connected, "The search fixture is offline")
	check(list:PassesFilters(list.friendsList[1]) and HasFriendRow(), "A remembered twink finds the owning offline friend")
	streamer, env.BetterFriendlistDB.streamerModeActive = true, true
	list:RenderDisplay()
	check(not HasFriendRow(), "Streamer Mode suppresses stored-alt search results")
	streamer, env.BetterFriendlistDB.streamerModeActive = false, false
	list:RenderDisplay()
	check(HasFriendRow(), "Leaving Streamer Mode restores the normal search results")
	check(known:Remove(account, "Remembered Twink"), "The search result can be forgotten")
	list:RenderDisplay()
	check(not HasFriendRow(), "Unlink invalidates an already rendered search without changing the query")
end

-- Closing releases provider rows and display caches while preserving published data.
do
	local context = setup({}, { modern = true })
	local list = context.list
	local entry = { uid = "wow_Example" }
	local roster, index = {entry}, {[1] = entry}
	local presentation = {{ friend = entry }}
	local row = { elementData = presentation[1], friendData = entry, tableRecord = entry, tableContext = {} }
	local provider = {}
	list.friendsList, list.bnetFriendsByIndex = roster, index
	list.groupedFriends, list.cachedGroupedFriends = {all = roster}, {all = roster}
	list.activeProviderDisplayList, list.inactiveDisplayBuildList = presentation, presentation
	list.cachedDisplayList, list.tableRenderedDisplay = presentation, { list = presentation, provider = provider }
	list.scrollBox.GetDerivedScrollOffset = function() return 37 end
	list.scrollView = {
		GetDataProvider = function() return provider end,
		RemoveDataProvider = function()
			list.ReleaseRowData(row)
			provider = nil
		end,
	}
	context.setShown(false)
	context.hooks.OnHide()
	check(not provider and not row.friendData and not row.elementData and not row.tableContext, "Closing releases the provider and recycled row data")
	check(not list.activeProviderDisplayList and not list.inactiveDisplayBuildList and not list.cachedDisplayList
		and not list.tableRenderedDisplay and not list.groupedFriends and not list.cachedGroupedFriends, "Closing releases all display owners")
	check(list.friendsList == roster and list.bnetFriendsByIndex == index and list.friendsList[1] == entry,
		"Closing preserves the published roster and index for background use")
	check(list.windowScrollOffset == 37 and list:NeedsRenderOnShow(), "Closing saves the scroll position and schedules a view rebuild")
end

-- A layout switch replaces the view only when the native view needs repair.
for _, preference in ipairs({ {}, { value = false }, { value = true } }) do
	local context = setup({}, { smoothScrolling = preference.value })
	local bindings = 0
	local function ScrollControl()
		return {
			SetInterpolateScroll = function(self, enabled) self.interpolate = enabled end,
			GetView = function(self) return self.view end,
			SetView = function(self, view) self.view = view end,
		}
	end
	local scrollBox, scrollBar = ScrollControl(), ScrollControl()
	context.env.BetterFriendsFrame.ScrollFrame = { ScrollBox = scrollBox }
	context.env.BetterFriendsFrame.MinimalScrollBar = scrollBar
	context.env.CreateScrollBoxListLinearView = function()
		return { SetElementFactory = function() end, SetElementResetter = function() end, SetElementExtentCalculator = function() end }
	end
	context.env.ScrollUtil = {
		InitScrollBoxListWithScrollBar = function(box, bar, view)
			equal(box.interpolate, preference.value == true, "Saved interpolation preference applies before Blizzard binds the ScrollBox")
			equal(bar.interpolate, preference.value == true, "Saved interpolation preference applies before Blizzard binds the scroll bar")
			bindings = bindings + 1
			box:SetView(view)
		end,
	}
	context.BFL.HasModernScrollBox = true
	context.list:InitializeScrollBox()
	equal(scrollBox.interpolate, preference.value == true, "Smooth scrolling requires explicit opt-in")
	equal(scrollBar.interpolate, preference.value == true, "Both native scroll controls share the preference")
	equal(bindings, 1, "The scroll pair is bound on first initialization")
	local firstView = scrollBox.view
	context.list:InitializeScrollBox()
	equal(scrollBox.view, firstView, "An initialized scroll pair retains its view")
	scrollBox.view = nil
	context.list:InitializeScrollBox()
	check(scrollBox.view and scrollBox.view ~= firstView, "A missing native view is recreated")
	equal(bindings, 1, "Repairing the view keeps the existing scroll binding")
	equal(scrollBox.interpolate, preference.value == true, "The interpolation preference survives the layout switch")
	equal(scrollBar.interpolate, preference.value == true, "The bar preference survives the layout switch")
	context.BFL.modules.DB:Set("enableSmoothScrolling", true)
	equal(context.list:ApplyScrollInterpolation(), true, "Preference can be enabled live")
	context.BFL.modules.DB:Set("enableSmoothScrolling", false)
	equal(context.list:ApplyScrollInterpolation(), false, "Preference can be disabled live")
	check(not scrollBox.interpolate and not scrollBar.interpolate, "Live disable immediately restores stepped scrolling")
	equal(bindings, 1, "Live preference changes do not rebind native callbacks")
end

-- A real style transition must paint the final template once, after all tab callbacks.
do
	local context = setup({}, { modern = true })
	local list, BFL, env = context.list, context.BFL, context.env
	local requestedStyle, template, viewCount = "modern", nil, 0
	local box, bar = list.scrollBox, {}
	local frame = env.BetterFriendsFrame
	frame.ScrollFrame, frame.MinimalScrollBar = { ScrollBox = box, IsShown = frame.IsShown }, bar
	box.GetView = function(self) return self.view end
	box.SetView = function(self, view) self.view = view end
	env.CreateScrollBoxListLinearView = function()
		viewCount = viewCount + 1
		return { SetElementFactory = function(self, factory) self.factory = factory end, SetElementResetter = function() end, SetElementExtentCalculator = function() end }
	end
	env.ScrollUtil = { InitScrollBoxListWithScrollBar = function(scrollBox, _, view) scrollBox:SetView(view) end }
	list.UpdateScrollBoxExtent = function() end
	list.UpdateSearchBoxState = function() end
	BFL.FontManager.RefreshWindowFonts = function() end
	local setProvider = box.SetDataProvider
	box.SetDataProvider = function(self, provider, retain)
		check(retain, "Changing templates preserves the scroll position")
		self.view.factory(function(rowTemplate) template = rowTemplate end, { buttonType = 1 })
		setProvider(self, provider)
	end

	local function Between(content, start, finish)
		local first = assert(content:find(start, 1, true))
		local last = assert(content:find(finish, first + 1, true))
		return content:sub(first, last - 1)
	end
	local renderTabs = context.execute("local _, BFL = ...; local function GetFriendsList() return BFL.FriendsList end; local UpdateFriendsDisplay;\n"
		.. Between(mainSource, "UpdateFriendsDisplay = function()", "local function IsBetterFriendsFrameVisible()")
		.. "\nreturn UpdateFriendsDisplay", "production tab render")
	local ui = {
		appliedStyle = "modern",
		GetEffectiveStyle = function() return requestedStyle end,
		GetSelectedSection = function() return "friends" end,
		IsModernActive = function(self) return self.appliedStyle ~= "legacy" end,
		ShouldShowInvitesInline = function(self) return not self:IsModernActive() end,
		ApplyModernLayout = function() list:RenderDisplay() end,
		RestoreLegacyLayout = function() list:RenderDisplay() end,
		RestoreLegacyTabs = function() end,
		RefreshRaidInfoFrameAnchor = function() end,
		RestoreLegacyHeaderActions = function() end,
		QueueLegacyHeaderActionRestore = function() end,
		SelectSection = function() renderTabs(); renderTabs() end,
	}
	BFL.modules.FriendsUI = ui
	local widthQueues = 0
	BFL.modules.TableView = {
		IsActive = function() return ui.appliedStyle == "table" end,
		OnStyleChanged = function() end,
		Sort = function() end,
		QueueContentWidthUpdate = function(_, target)
			equal(target, box, "Automatic width tracks the active provider")
			widthQueues = widthQueues + 1
		end,
		DeferOpeningRender = function() return false end,
	}
	function BFL:LoadTableView() return self:GetModule("TableView") end
	context.execute('local _, BFL = ...; local FriendsUI = BFL:GetModule("FriendsUI"); local STYLE_LEGACY = "legacy";\n'
		.. 'local function IsModernStyle(style) return style ~= STYLE_LEGACY end;\n'
		.. Between(read("Modules/FriendsUI.lua"), "function FriendsUI:ApplyEffectiveStyle(", "function FriendsUI:OnLegacyTabSelected("),
		"production style change")
	list:InitializeScrollBox()
	local firstView = box:GetView()
	list:RenderDisplay()
	equal(template, "BFLModernFriendCardTemplate", "Initial provider uses Modern rows")
	local paints, pending = context.paints(), #context.timers
	requestedStyle = "legacy"
	ui:ApplyEffectiveStyle("test")
	requestedStyle = "table"
	ui:ApplyEffectiveStyle("test")
	equal(context.paints(), paints, "Layout and tab callbacks leave the refresh pending")
	equal(#context.timers, pending + 1, "Rapid style changes share one timer")
	context.timers[#context.timers].callback()
	equal(context.paints(), paints + 1, "The selected style is rendered once")
	equal(template, "BFLTableFriendRowTemplate", "The existing view acquires Table row templates")
	equal(widthQueues, 1, "The new provider queues its automatic width update")
	equal(box:GetView(), firstView, "The style switch keeps the bound view")
	equal(viewCount, 1, "Changing styles creates no additional views")

	context.setShown(false)
	requestedStyle = "legacy"
	ui:ApplyEffectiveStyle("test")
	context.timers[#context.timers].callback()
	equal(context.paints(), paints + 1, "Rendering is postponed while the friends window is hidden")
	check(list:NeedsRenderOnShow(), "Opening the window will refresh the hidden roster")
	context.setShown(true)
	renderTabs()
	equal(context.paints(), paints + 2, "A later tab render applies the pending Legacy style")
	equal(template, "BFLModernFriendCardTemplate", "Legacy and Modern share the same ScrollBox row pool")
end

local function visibleCount(context)
	local count = 0
	for _, row in ipairs(context.rows() or {}) do if row.friend then count = count + 1 end end
	return count
end
if arg[2] == "--reproduce" then
	local context = setup({ title() })
	for _ = 1, 5 do context.list:UpdateFriendsList() end
	equal(#context.list.friendsList, 0, "Old first-Title guard keeps the entire list empty")
	equal(context.list.bnetIncompleteRetryAttempts, 5, "Every attempt defers without a Lua error")
	equal(context.paints(), 0, "The old guard never reaches the rendering path")
	io.write("[REPRODUCED] Complete FriendsList module: first Title account with empty BattleTag blocks all five updates without a Lua error\n")
	return
end
for _, modern in ipairs({ false, true }) do
	for _, fixtures in ipairs({ { title() }, { title(42, false) }, { title(), normal("Other#1234") }, { normal("Other#1234"), title() }, { title(), title(44, false) } }) do
		local context = setup(fixtures, { modern = modern })
		context.list:UpdateFriendsList()
		equal(#context.list.friendsList, #fixtures, "All available friends reach the production data list")
		equal(visibleCount(context), #fixtures, "Production sorting/group/filter/render reaches the visible rows")
		check(context.list.bnetDataReady, "A complete Title-first snapshot is ready immediately")
		equal(context.list.bnetIncompleteRetryAttempts, 0, "Complete identities do not enter the retry loop")
		equal(context.list.bnetIdentityRetries, nil, "Title friends do not trigger BattleTag retries")
		check(context.paints() > 0, "The UI backend receives the completed rows")
	end
end
for _, modern in ipairs({ false, true }) do
	for _, fixture in ipairs({
		{ accountName = "|Kq42|k", expected = "Ada Lovelace" },
		{ accountName = protectedAccount, expected = "Ada Lovelace" },
		{ accountName = "|Kq42|k", alias = "My mage", expected = "My mage (Ada Lovelace)" },
		{ accountName = "|Kq42|k", alias = "Ada Lovelace", expected = "Ada Lovelace" },
		{ accountName = "|Kq42|k", offline = true, expected = "|Kq42|k" },
	}) do
		local account = title(42, not fixture.offline)
		account.accountName = fixture.accountName
		local context = setup({ account }, { modern = modern, aliases = { [42] = fixture.alias } })
		context.list:UpdateFriendsList()
		equal(visibleCount(context), 1, "Encoded/protected Title labels still reach the visible list")
		equal(context.list.friendsList[1].displayName, fixture.expected, "The complete module formats Title names and aliases correctly")
		for _, row in ipairs(context.rows()) do
			if row.friend then equal(row.friend.displayName, fixture.expected, "The UI backend receives the nonduplicated Title display name") end
		end
	end
end
for _, modern in ipairs({ false, true }) do
	local account = title()
	account.accountName = "Original Friend"
	local context = setup({ account }, { modern = modern })
	local bfl, db, list = context.BFL, context.BFL.modules.DB, context.list
	function bfl:GetSafeAccountName(name, tag)
		return not self:IsSecret(name) and name or tag or "Unknown"
	end
	list:UpdateFriendsList()
	local friend = list.friendsList[1]
	local brokerName = LoadBrokerTooltipFunctions(context, "GetFriendDisplayName")
	local function plainBrokerName()
		return (brokerName(friend):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
	end
	local function setOption(active)
		db:Set("showTitleFriendAccountName", active)
		context.env.BetterFriendlistDB.showTitleFriendAccountName = active
		list:InvalidateSettingsCache()
		list:UpdateSettingsCache()
	end
	equal(list:GetDisplayName(friend), "Ada Lovelace", "Title Friends keep their compact default")
	equal(plainBrokerName(), "Ada Lovelace", "The Broker keeps its compact default")
	setOption(true)
	equal(list:GetDisplayName(friend), "Original Friend (Ada Lovelace)", "Toggling on invalidates the title name cache")
	equal(list:GetTableNameText(friend, true), "Original Friend", "Table Name uses the account when Character has its own column")
	equal(list:GetTableCharacterText(friend), "Ada Lovelace", "Table Character keeps the active character")
	equal(plainBrokerName(), "Original Friend (Ada Lovelace)", "The Broker uses the normal Battle.net name format")
	bfl.StreamerMode = { IsActive = function() return true end }
	equal(list:GetDisplayName(friend), "Original Friend (Ada Lovelace)", "Force BattleTag keeps the Title account and active character")
	equal(plainBrokerName(), "Original Friend (Ada Lovelace)", "The Broker uses the same Title identity")
	bfl.StreamerMode = nil
	friend.accountName = protectedAccount
	equal(list:GetDisplayName(friend), "Ada Lovelace", "A secret account name falls back to the compact list title")
	equal(plainBrokerName(), "Ada Lovelace", "A secret account name falls back to the compact Broker title")
	friend.accountName = account.accountName
	setOption(false)
	equal(list:GetDisplayName(friend), "Ada Lovelace", "Toggling off restores the compact title")
end
for _, modern in ipairs({ false, true }) do
	local account = title()
	local context = setup({ account }, { modern = modern, showFactionIcons = true })
	local seasonIcon = "|TTimerunningIcon:12:12|t"
	context.env.TimerunningUtil = { AddSmallIcon = function(name) return seasonIcon .. name end }
	context.list:UpdateFriendsList()
	local friend = context.list.friendsList[1]
	local initial = context.list:GetDisplayName(friend)
	check(initial:find("PlusManz-", 1, true) and not initial:find("(", 1, true), "The default Title name keeps its faction icon without parentheses")
	friend.timerunningSeasonID = 1
	equal(context.list:GetDisplayName(friend), initial:gsub("Ada Lovelace", seasonIcon .. "Ada Lovelace"),
		"The Title name cache updates when the character gains a Timerunning icon")
	friend.timerunningSeasonID = nil
	equal(context.list:GetDisplayName(friend), initial, "The Title name cache drops the old Timerunning icon")
end
for _, modern in ipairs({ false, true }) do
	local account = title()
	account.accountName = "Raizor Spellweaver"
	account.gameAccountInfo.characterName = account.accountName
	for _, format in ipairs({ "%nickname% (%character%)", "%battletag% (%character%)" }) do
		local context = setup({ account }, { modern = modern, nameFormat = format, showFactionIcons = true, colorClassNames = true })
		context.list:UpdateFriendsList()
		local line = context.list:GetFormattedButtonText(context.list.friendsList[1])
		check(line:find("PlusManz-", 1, true), "The Title character keeps its faction icon in the rendered row")
		check(line:find("|cffc79c6e", 1, true), "The Title character keeps its class color in the rendered row")
		local _, occurrences = line:gsub("Raizor Spellweaver", "")
		check(occurrences == 1 and not line:find("(", 1, true), "A missing nickname or BattleTag must not repeat a Title character: " .. line)
	end
end
for _, modern in ipairs({ false, true }) do
	local account = title()
	local context = setup({ account }, { modern = modern, nameFormat = "%name%", colorClassNames = true })
	local function refresh(expected, message, expectedButtonText)
		context.list:UpdateFriendsList()
		equal(visibleCount(context), 1, "Class-colored name-only Titles reach the visible list")
		local friend = context.list.friendsList[1]
		equal(friend.displayName, expected, message .. " (production data/display path)")
		equal(context.list:GetFormattedButtonText(friend), expectedButtonText or expected, message .. " (production UI text)")
	end
	refresh("|cffc79c6eAda Lovelace|r", "Online Title uses its class-ID color")
	account.gameAccountInfo.isOnline = false
	refresh("Ada Lovelace", "Offline Title remains gray", "|cff7f7f7fAda Lovelace|r")
	account.gameAccountInfo.isOnline, account.gameAccountInfo.classID = true, 8
	refresh("|cff69ccf0Ada Lovelace|r", "Reconnected Title uses its current class color")
end
do
	local context = setup({ title() }, { modern = true, nameFormat = "%name%", colorClassNames = true })
	local list, BFL = context.list, context.BFL
	list:UpdateFriendsList()
	local roster, index = list.friendsList, list.bnetFriendsByIndex
	local friend = roster[1]
	local first = list:GetFormattedButtonText(friend)
	check(list.formattedButtonText[friend] and friend._cache_text_line1 == nil,
		"formatted text belongs to the window cache instead of the roster")
	check(next(list.displayNameCache) ~= nil, "the populated name cache is available to release")
	local label = { SetText = function(self, value) self.value = value end, value = first }
	local row = {
		friendData = friend, Name = label, lastLine1Text = first,
		gameIconOverlay = { friendData = friend }, travelPassButton = { friendData = friend, bflFriendAction = {} },
		multiAccountRow = {
			entries = { { text = label } }, remainderText = label, visible = true,
			Hide = function(self) self.visible = false end,
		},
		Hide = function() end,
	}
	local droppedProvider, droppedTags, droppedMeasurements
	list.scrollBox = { GetDerivedScrollOffset = function() return 5 end }
	list.scrollView = { GetDataProvider = function() return true end,
		RemoveDataProvider = function() droppedProvider = true end }
	list.classicButtonPool = { row }
	BFL.modules.TagChips = { ReleaseWindowRowData = function() droppedTags = true end }
	BFL.modules.TableView = { ReleaseWindowMeasurements = function() droppedMeasurements = true end }
	list:ReleaseWindowPresentation()
	check(droppedProvider and droppedTags and droppedMeasurements, "closing drops the row, tag and Table measurements")
	check(list.formattedButtonText == nil and list.displayNameCache == nil
		and roster == list.friendsList and index == list.bnetFriendsByIndex,
		"closing releases formatted text and names while the published roster and index remain available")
	check(row.friendData == nil and row.gameIconOverlay.friendData == nil and row.travelPassButton.friendData == nil
		and row.travelPassButton.bflFriendAction == nil and row.lastLine1Text == nil and label.value == ""
		and not row.multiAccountRow.visible,
		"pooled rows clear text and child action references")
	local nativeAccessor = function() return friend end
	list.scrollBox.Flush = function()
		droppedProvider = true
		nativeAccessor = nil
	end
	list.scrollView.RemoveDataProvider = function() error("Expected the native ScrollBox flush") end
	droppedProvider = false
	list:ReleaseWindowPresentation()
	check(droppedProvider and not nativeAccessor and list.windowScrollOffset == 5,
		"closing flushes hidden native rows and keeps the scroll offset")
	equal(list:GetFormattedButtonText(friend), first, "reopening reconstructs the original formatted name")
end

for _, modern in ipairs({ false, true }) do
	local account = title(42, false)
	account.accountName, account.note = "Original Hero", "Private note"
	local context = setup({ account }, { modern = modern, aliases = { [42] = "Custom name" } })
	local bfl, list = context.BFL, context.list
	bfl.StreamerMode = { IsActive = function() return true end }
	bfl.modules.DB.GetNickname = function() return "Private nickname" end
	list:UpdateFriendsList()
	local friend = list.friendsList[1]
	equal(friend.displayName, "Original Hero", "Offline Force BattleTag uses the Title account without opting in")
	equal(list:GetTableNameText(friend, true), "Original Hero", "The Table Name cell shows the Title account")
	equal(list:GetDisplayName(friend, false, "%nickname%"), "Original Hero", "A nickname layout cannot override Force BattleTag")
	local brokerName = LoadBrokerTooltipFunctions(context, "GetFriendDisplayName")
	equal(brokerName(friend), "Original Hero", "The Broker uses the offline Title account")
	local menuTitle
	bfl.HasSecretValues = true
	bfl.OpenBetterFriendlistContextMenu = function(_, _, _, data) menuTitle = data.bfl_streamerDisplayName; return true end
	local menu = { bnetIDAccount = 42, name = "Whisper target" }
	bfl.OpenContextMenu(nil, "BN_FRIEND_OFFLINE", menu)
	equal(menuTitle, "Original Hero", "The offline menu uses the Title account")
	equal(menu.name, "Whisper target", "The Title label never replaces the whisper target")
	list.settingsCache.streamerModeNameFormat = "nickname"
	equal(list:GetDisplayName(friend), "Private nickname", "Force Nickname is independent")
	list.settingsCache.streamerModeNameFormat = "note"
	equal(list:GetDisplayName(friend), "Private note", "Force Note is independent")
	list.settingsCache.streamerModeNameFormat = "battletag"
	friend.accountName = protectedAccount
	equal(list:GetDisplayName(friend), "Unknown", "An unreadable offline Title account stays hidden")
	friend.accountName = "Private identity"
	for _, level in ipairs({ 1, 2, protectedAccount }) do
		friend.friendLevel = level
		equal(list:GetDisplayName(friend), "Unknown", "Non-Title and unreadable levels cannot reveal the account")
	end
end
for _, modern in ipairs({ false, true }) do
	local account = title()
	account.accountName = protectedAccount
	local context = setup({ account }, { modern = modern, aliases = { [42] = "Private title alias" } })
	context.BFL.StreamerMode = { IsActive = function() return true end }
	context.list:UpdateFriendsList()
	local friend = context.list.friendsList[1]
	equal(friend.displayName, "Ada Lovelace", "Streamer Title fallback uses just the character")
	for _, row in ipairs(context.rows()) do
		if row.friend then equal(row.friend.displayName, "Ada Lovelace", "The list renders the safe Title fallback") end
	end

	local menuContext = { bnetIDAccount = 42, name = "Whisper target" }
	local displayedTitle
	context.BFL.HasSecretValues = true
	context.BFL.OpenBetterFriendlistContextMenu = function(_, _, _, data)
		displayedTitle = data.bfl_streamerDisplayName
		return true
	end
	context.BFL.OpenContextMenu(nil, "BN_FRIEND", menuContext)
	equal(displayedTitle, "Ada Lovelace", "BFL prepares the masked title before opening its own context menu")
	context.BFL.OpenContextMenu(nil, "BN_FRIEND_OFFLINE", { bnetIDAccount = 99, name = account.accountName })
	equal(displayedTitle, "Unknown", "An unmatched BNet menu cannot fall back to its raw account name")
	equal(menuContext.name, "Whisper target", "Whisper routing keeps its original target")

	context.list.settingsCache.nameFormatString = "%name%"
	friend.battleTag = "SafeTag#1234"
	equal(context.list:GetDisplayName(friend), "SafeTag", "A readable BattleTag still takes priority")
	friend.battleTag = protectedAccount
	equal(context.list:GetDisplayName(friend), "Ada Lovelace", "An unreadable BattleTag uses the safe Title fallback")
	friend.characterName = protectedAccount
	equal(context.list:GetDisplayName(friend), "Unknown", "An unreadable character never falls back to the Real-ID name")
	friend.characterName, friend.battleTag, friend.friendLevel = "Ada Lovelace", "", 2
	equal(context.list:GetDisplayName(friend), "Ada Lovelace", "The public character fallback also works for Real ID friends")
	context.list.settingsCache.streamerModeNameFormat = "note"
	friend.note = "Selected alias"
	equal(context.list:GetDisplayName(friend, false, "%note%"), "Selected alias", "A note selected as the alias can provide the masked name")
	context.list.settingsCache.streamerModeNameFormat = "battletag"
	equal(context.list:GetDisplayName(friend, false, "%note%"), "Ada Lovelace", "An ordinary note stays hidden even in a custom format")
end
local delayed = setup({ normal("") })
delayed.list:UpdateFriendsList()
equal(#delayed.list.friendsList, 0, "Incomplete normal BattleTag data still waits")
check(not delayed.list.bnetDataReady and delayed.list.bnetIncompleteRetryAttempts == 1, "Normal login identity protection stays active")
delayed.accounts[1].battleTag = "Other#1234"
delayed.events.FRIENDLIST_UPDATE()
equal(visibleCount(delayed), 1, "The real friend-list event recovers after normal data arrives")
do
	local first, second = normal("First#1234"), normal("")
	first.bnetAccountID, first.gameAccountInfo.gameAccountID = 42, 122
	first.gameAccountInfo.wowProjectID, second.gameAccountInfo.wowProjectID = 1, 1
	local context = setup({ first, second }, { modern = true })
	context.BFL.IsForever, context.env.WOW_PROJECT_ID = false, 1
	local list = context.list
	context.setShown(false)
	list:UpdateFriendsList(true)
	equal(list.bnetIdentityRetries, nil, "A hidden refresh does not spend the visible retry budget")
	context.setShown(true)
	list:UpdateFriendsList()
	equal(visibleCount(context), 2, "A late BattleTag does not hide other friends")
	check(list.bnetFriendsByIndex[1].canInvite, "Other friends can still be invited")
	local pending = list.bnetFriendsByIndex[2]
	check(pending.bflFriendAction == false and not pending.canInvite, "Missing identity cannot enable an invite")
	local row = {}
	list:BindFriendRowActions(row, pending, pending.uid)
	context.accounts[2].battleTag = "Other#1234"
	assert(list.scheduledRefreshTimer, "A missing BattleTag schedules a roster refresh").callback()
	local ready = list.bnetFriendsByIndex[2]
	check(ready.canInvite and ready.bflFriendAction.tag == "Other#1234", "A fresh roster restores the invite target")
	equal(row.bflFriendAction, false, "Recovery cannot redirect a previously captured action")
	equal(list.scheduledRefreshTimer, nil, "No retries remain once the BattleTag loads")
	context.accounts[2].battleTag = ""
	list:UpdateFriendsList()
	for _ = 1, 3 do
		assert(list.scheduledRefreshTimer, "Retry budget resets after recovery").callback()
	end
	equal(list.scheduledRefreshTimer, nil, "Persistent empty BattleTags cannot cause an endless scan")
end
local missing = setup({ title(), nil }, { count = 2 })
missing.list:UpdateFriendsList()
equal(missing.paints(), 0, "Missing account records do not publish a partial snapshot")
missing.accounts[2] = normal("Other#1234")
missing.list:UpdateFriendsList()
equal(visibleCount(missing), 2, "Missing account records recover once available")

for _, missingIndex in ipairs({ 1, 17 }) do
	local accounts = {}
	for index = 1, 33 do
		accounts[index] = normal("Friend" .. index .. "#1234")
		accounts[index].bnetAccountID = index
	end
	local missingAccount = accounts[missingIndex]
	if missingIndex == 17 then accounts[missingIndex] = protectedAccount else accounts[missingIndex] = nil end
	local context = setup(accounts, { count = 33, modern = missingIndex == 17 })
	context.env.BNConnected = function() return true end
	context.env.GetTime = function() return 100 end
	local list = context.list
	local groupKeyRefreshes = 0
	context.BFL.modules.DB.RefreshTitleFriendGroupKeys = function(_, roster)
		equal(roster[missingIndex], missingAccount, "Group keys only receive a complete Battle.net roster")
		groupKeyRefreshes = groupKeyRefreshes + 1
	end

	local function runRetries()
		for _ = 1, 3 do
			local timer = list.scheduledRefreshTimer
			check(timer and timer.delay == 0.2, "An incomplete roster schedules a short retry")
			timer.callback()
		end
		equal(list.scheduledRefreshTimer, nil, "The roster stops scheduling retries at the limit")
	end

	list:UpdateFriendsList()
	equal(context.paints(), 0, "Startup waits for a temporarily missing account")
	runRetries()
	if missingIndex == 17 then
		equal(context.paints(), 0, "A protected account does not allow an incomplete roster to be published")
		accounts[missingIndex] = nil
		list:UpdateFriendsList()
	end
	equal(visibleCount(context), 32, "A persistent gap still shows all 32 available friends")
	equal(list.bnetFriendsByIndex[missingIndex], nil, "The missing index has no friend row")
	equal(list.bnetFriendsByIndex[33].bnetAccountID, 33, "The final friend retains its original Blizzard index")
	equal(list.bnetFriendTagSnapshotComplete, false, "A partial roster cannot establish complete tag data")
	equal(groupKeyRefreshes, 0, "A partial roster cannot refresh verified group keys")
	equal(list.reopenRoster.completedAt, nil, "A partial roster is ineligible for cached reopen verification")

	local getAccount = context.env.C_BattleNet.GetFriendAccountInfo
	context.env.C_BattleNet.GetFriendAccountInfo = function() return nil end
	list:UpdateFriendsList()
	equal(visibleCount(context), 32, "Losing all records preserves the available roster")
	context.env.C_BattleNet.GetFriendAccountInfo = getAccount

	accounts[33].note = "New note"
	context.events.BN_FRIEND_INFO_CHANGED(33)
	list.updateTimer.callback()
	equal(list.bnetFriendsByIndex[33].rawNote, "New note", "Available friends still refresh during the gap")

	accounts[missingIndex] = missingAccount
	context.events.BN_FRIEND_INFO_CHANGED(missingIndex)
	list.updateTimer.callback()
	equal(visibleCount(context), 33, "The friend-list event restores the missing row")
	equal(list.bnetIncompleteRetryAttempts, 0, "A complete roster resets the retry budget")
	equal(groupKeyRefreshes, 1, "Group keys refresh once the whole roster is available")
	check(list.bnetFriendTagSnapshotComplete, "A complete roster restores the tag snapshot")

	local completeTagMasks = list.bnetFriendTagMasksByAccount
	accounts[missingIndex] = nil
	list:UpdateFriendsList()
	runRetries()
	equal(visibleCount(context), 33, "The last complete roster survives a later persistent gap")
	equal(list.bnetFriendTagMasksByAccount, completeTagMasks, "The complete tag data is preserved")
	equal(groupKeyRefreshes, 1, "A later gap cannot rebuild verified group keys")

	list:ReleaseIdleRosterProjection()
	equal(#list.backgroundRoster, 33, "The complete roster is retained while its display is released")
	context.hooks.OnShow()
	equal(visibleCount(context), 32, "Reopening after a release can show the available friends")
	equal(list.bnetFriendTagMasksByAccount, completeTagMasks, "Reopening with a gap preserves verified tag data")
end

local nilTag = title()
nilTag.battleTag = nil
local nilTagContext = setup({ nilTag })
nilTagContext.list:UpdateFriendsList()
equal(visibleCount(nilTagContext), 1, "An omitted Title BattleTag is as valid as an empty one")
equal(nilTagContext.list.friendsList[1].uid, "bnet_42", "Title identity continues to use the existing account-ID key")
local absentID = title()
absentID.bnetAccountID = nil
local absentIDContext = setup({ absentID })
absentIDContext.list:UpdateFriendsList()
check(not absentIDContext.list.bnetDataReady and absentIDContext.paints() == 0, "A Title account without an identity still waits")
absentID.bnetAccountID = 42
absentIDContext.events.FRIENDLIST_UPDATE()
equal(visibleCount(absentIDContext), 1, "Title startup recovers when its account ID arrives")
local opened = setup({ normal("Other#1234") })
opened.setShown(false)
opened.list:UpdateFriendsList()
equal(opened.paints(), 0, "Hidden updates defer rendering")
opened.setShown(true)
opened.hooks.OnShow()
equal(visibleCount(opened), 1, "Opening the frame reads the real dirty flag and fills the list")
for _, view in ipairs({
	{ name = "RecruitAFriendFrame" },
	{ name = "RaidFrame" },
	{ name = "RaidFrame", classic = true },
	{ name = "QuickJoinFrame" },
}) do
	local context = setup({ normal("Contact#1234") }, { classic = view.classic })
	local list, BFL, env = context.list, context.BFL, context.env
	BFL.IsForever = false
	local otherViewVisible = false
	local viewInitializations = 0
	list.InitializeFriendsWindowLayout = function() viewInitializations = viewInitializations + 1 end
	list.UpdateScrollBoxExtent = function() end
	env.BetterFriendsFrame[view.name] = { IsVisible = function() return otherViewVisible end }
	env.BetterFriendsFrame.ScrollFrame = { IsShown = function() return not otherViewVisible end }
	local reads = 0
	local getAccount = BFL.GetBNetFriendInfo
	BFL.GetBNetFriendInfo = function(index)
		reads = reads + 1
		return getAccount(index)
	end
	context.execute(forceSource, "Core force refresh")
	local renderStart = assert(mainSource:find("UpdateFriendsDisplay = function()", 1, true))
	local renderEnd = assert(mainSource:find("local function IsBetterFriendsFrameVisible()", renderStart, true))
	local render = context.execute("local _, BFL = ...; local function GetFriendsList() return BFL.FriendsList end; local UpdateFriendsDisplay;\n"
		.. mainSource:sub(renderStart, renderEnd - 1) .. "\nreturn UpdateFriendsDisplay", "production tab render")

	BFL.openingFriendsWindowView = view.name
	context.hooks.OnShow()
	BFL:ForceRefreshFriendsList()
	equal(reads, 0, "Opening " .. view.name .. " defers the initial Friends scan even while the Friends pane is shown")
	check(list.rosterRefreshDeferred and not list.reopenRoster, "Direct opening leaves no published snapshot")

	otherViewVisible, BFL.openingFriendsWindowView = true, nil
	list:OnFriendListUpdate(true)
	list:ScheduleRefresh("friend-lists-changed", 0)
	list:UpdateFriendsList()
	render()
	equal(reads, 0, "Automatic refreshes wait until Friends is selected")
	check(not list.scheduledRefreshTimer, "The other view does not schedule an unused roster update")
	equal(viewInitializations, 0, "Opening another view leaves the Friends viewport cold")

	otherViewVisible = false
	render()
	check(reads > 0 and not list.rosterRefreshDeferred, "Switching to Friends completes the deferred scan")
	equal(visibleCount(context), 1, "Friends paints the populated roster on section switch")
	equal(viewInitializations, BFL.IsClassic and 0 or 1, "Mainline creates the Friends viewport on first render")
	local published, scannedReads = list.friendsList, reads

	otherViewVisible = true
	BFL:ForceRefreshFriendsList()
	equal(reads, scannedReads, "The other view leaves an existing published roster available")
	equal(list.friendsList, published, "The other view keeps the same published records")
	list:UpdateFriendsList(true)
	check(reads > scannedReads, "A caller that explicitly requests background reads still refreshes")
end
do
	local context = setup({ normal("Warm#1234") }, { modern = true })
	local list, BFL, env = context.list, context.BFL, context.env
	BFL.IsForever = false
	list.scrollBox.ForEachFrame = function() end
	local now, connected, invites, reads = 10, true, 0, 0
	env.GetTime = function() return now end
	env.BNConnected = function() return connected end
	env.BNGetNumFriendInvites = function() return invites end
	local getAccount = BFL.GetBNetFriendInfo
	BFL.GetBNetFriendInfo = function(index)
		reads = reads + 1
		return getAccount(index)
	end
	context.execute(forceSource, "Core force refresh")
	check(not list:CanReuseRosterOnOpen(), "First opening needs a complete scan")
	list:UpdateFriendsList()
	local published, scannedReads = list.friendsList, reads
	local function Reopen()
		context.setShown(false)
		context.hooks.OnHide()
		context.setShown(true)
		context.hooks.OnShow()
		BFL:ForceRefreshFriendsList(true)
	end
	now = now + 2
	check(list:CanReuseRosterOnOpen(), "A recent complete snapshot can be reopened")
	Reopen()
	equal(reads, scannedReads, "Reopening an unchanged list does not query any Battle.net account")
	equal(list.friendsList, published, "Reopening keeps the published roster for background readers")
	BFL:ForceRefreshFriendsList()
	check(reads > scannedReads, "Ordinary forced refresh still reads the API")

	context.setShown(false)
	context.hooks.OnHide()
	scannedReads = reads
	local beforeEvent = list.friendsList
	context.events.BN_FRIEND_INFO_CHANGED(1)
	equal(reads, scannedReads + 2, "A hidden no-op reads and verifies the indexed friend only")
	check(list:CanReuseRosterOnOpen() and not list.updateTimer, "A verified hidden no-op preserves reuse")
	Reopen()
	equal(reads, scannedReads + 2, "Reopening after a verified no-op adds no account reads")
	equal(list.friendsList, beforeEvent, "A verified no-op preserves the published roster object")

	context.events.BN_FRIEND_INFO_CHANGED(1)
	check(list:CanReuseRosterOnOpen() and not list.updateTimer, "A verified visible no-op leaves the snapshot current")
	context.setShown(false)
	context.hooks.OnHide()
	scannedReads = reads
	context.events.BN_FRIEND_INFO_CHANGED(nil)
	local batch = list.bnetSnapshotTimer
	check(batch, "An event without an index schedules a snapshot check")
	context.events.BN_FRIEND_INFO_CHANGED(1)
	equal(list.bnetSnapshotTimer, batch, "Following indexed events join the pending batch")
	equal(reads, scannedReads, "Events do no indexed reads before the batch runs")
	check(list:CanReuseRosterOnOpen(), "A quick reopen verifies the pending batch before reuse")
	check(not list.bnetSnapshotTimer and batch.cancelled, "A quick reopen consumes the pending timer")
	equal(reads, scannedReads + 2, "Reconciliation reads the live contact and verifies its index")
	Reopen()
	equal(reads, scannedReads + 2, "Reopening after a verified batch does not scan again")

	scannedReads = reads
	context.setShown(false)
	context.accounts[1].battleTag = "Changed#1234"
	context.events.BN_FRIEND_INFO_CHANGED(1)
	check(not list:CanReuseRosterOnOpen(), "A hidden account event invalidates the roster")
	Reopen()
	check(reads > scannedReads and list.friendsList[1].battleTag == "Changed#1234", "A dirty reopen reads changed friend data")

	BFL:FireEventCallbacks("FRIENDLIST_UPDATE")
	check(BFL.pendingUpdateTicker and not list:CanReuseRosterOnOpen(), "WoW changes block reuse before their debounced callback")
	BFL.pendingUpdateTicker.callback()
	local pendingStatus = assert(list.updateTimer)
	check(not list:CanReuseRosterOnOpen(), "An outstanding update timer blocks reuse")
	list:UpdateFriendsList()
	check(pendingStatus.cancelled and not list.updateTimer, "A complete synchronous scan covers the pending status update")
	check(list:CanReuseRosterOnOpen(), "Completing the scan restores reuse")

	connected = false
	check(not list:CanReuseRosterOnOpen(), "A disconnected session cannot reuse the roster")
	context.events.BN_DISCONNECTED()
	connected = true
	context.events.BN_CONNECTED()
	check(not list:CanReuseRosterOnOpen(), "Reconnecting still requires a complete scan")
	list.updateTimer.callback()
	invites = 1
	check(not list:CanReuseRosterOnOpen(), "Pending invites use the full refresh path")
	invites = 0
	env.C_QuestSession.Exists = function() return true end
	check(not list:CanReuseRosterOnOpen(), "A different invite context requires fresh eligibility")
	env.C_QuestSession.Exists = function() return false end
	BFL.SettingsVersion = 2
	check(not list:CanReuseRosterOnOpen(), "Roster-affecting settings must match the published snapshot")
	list:UpdateFriendsList()
	now = now + 16
	check(not list:CanReuseRosterOnOpen(), "An older snapshot requires an authoritative scan")

	env.C_BattleNet.GetFriendGameAccountInfo = function() return nil end
	list:UpdateFriendsList()
	check(not list:CanReuseRosterOnOpen(), "An incomplete indexed game result cannot authorize reuse")
end
for _, modern in ipairs({ false, true }) do
	local context = setup({ normal("GroupOrder#1234") }, { classic = not modern, modern = modern })
	local list, BFL, env = context.list, context.BFL, context.env
	BFL.IsForever = false
	BFL.SettingsVersion = 1
	env.GetTime = function() return 10 end
	env.BNConnected = function() return true end
	local db = BFL.modules.DB
	local set = db.Set
	function db:Set(key, value)
		BFL.SettingsVersion = BFL.SettingsVersion + 1
		set(self, key, value)
		list:InvalidateSettingsCache()
	end
	function db:GetFriendGroups() return { "alpha", "beta" } end
	db:Set("highestGroupOnly", true)
	db:Set("groupOrder", { "alpha", "beta", "nogroup" })
	context.execute(read("Modules/Groups.lua"), "production group ordering")
	local groups = BFL:GetModule("Groups")
	local alpha, beta = { id = "alpha", name = "Alpha" }, { id = "beta", name = "Beta" }
	groups.groups = { alpha = alpha, beta = beta, nogroup = { id = "nogroup", name = "Friends", builtin = true } }
	local getAccount, reads = BFL.GetBNetFriendInfo, 0
	BFL.GetBNetFriendInfo = function(index)
		reads = reads + 1
		return getAccount(index)
	end

	list:UpdateFriendsList()
	local roster, index, version, previousReads = list.friendsList, list.bnetFriendsByIndex, BFL.FriendsListVersion, reads
	check(list:CanReuseRosterOnOpen(), "baseline roster is current before changing group order")
	equal(#list:GetFriendsForGroup("alpha"), 1, "the current group ranking places the friend first")
	groups:SaveOrderRows({ beta, alpha })
	list:ScheduleRefresh("group-order")
	check(list.scheduledRefreshRenderOnly, "group order schedules a render-only refresh")
	check(list:CanReuseRosterOnOpen(), "a queued display-only refresh leaves the roster current")
	list.scheduledRefreshTimer.callback()
	equal(reads, previousReads, "changing display priority does not read Battle.net again")
	equal(list.friendsList, roster, "group order retains the published roster")
	equal(list.bnetFriendsByIndex, index, "group order retains the published index")
	equal(BFL.FriendsListVersion, version, "group order does not publish a second roster")
	check(list:CanReuseRosterOnOpen(), "a display-only settings write preserves snapshot eligibility")
	equal(#list:GetFriendsForGroup("beta"), 1, "changing order updates highest-group-only membership")
	equal(#list:GetFriendsForGroup("alpha"), 0, "the previous priority loses the shared friend")

	list:ScheduleRefresh("friend-lists-changed", 0.05)
	groups:SaveOrderRows({ alpha, beta })
	list:ScheduleRefresh("group-order")
	check(not list.scheduledRefreshRenderOnly, "group order cannot replace a queued data refresh")
	check(not list:CanReuseRosterOnOpen(), "a queued data refresh still blocks roster reuse")
	list.scheduledRefreshTimer.callback()
	check(reads > previousReads and BFL.FriendsListVersion > version, "the queued data refresh still publishes")

	db:Set("compactMode", true)
	groups:SaveOrderRows({ beta, alpha })
	check(not list:CanReuseRosterOnOpen(), "group order does not bless other unapplied settings")
end
for _, mode in ipairs({ "changed-index", "restricted-count", "restricted-account" }) do
	local account = normal("Indexed#1234")
	local context = setup({ account })
	local list, env = context.list, context.env
	env.GetTime = function() return 10 end
	env.BNConnected = function() return true end
	list:UpdateFriendsList()
	check(list:CanReuseRosterOnOpen(), "The baseline has a reusable roster for " .. mode)
	context.setShown(false)
	local index = 1
	if mode == "changed-index" then
		env.C_BattleNet.GetFriendGameAccountInfo = function()
			env.C_BattleNet.GetFriendAccountInfo = function() return normal("Reordered#1234") end
			return account.gameAccountInfo
		end
	elseif mode == "restricted-count" then
		env.C_BattleNet.GetFriendNumGameAccounts = function() return protectedAccount end
	else
		env.C_BattleNet.GetFriendAccountInfo = function() return protectedAccount end
	end
	context.events.BN_FRIEND_INFO_CHANGED(index)
	check(not list:CanReuseRosterOnOpen(), "An ambiguous hidden event invalidates the snapshot for " .. mode)
	if mode == "changed-index" then
		equal(list:GetLastBNetFriendInfoEventTagsChanged(1), nil, "A reorder leaves the tag comparison unknown")
	end
end

for _, outcome in ipairs({ "reorder", "favorite", "metadata", "event-during-check" }) do
	local first, second = normal("First#1234"), normal("Second#1234")
	second.bnetAccountID, second.gameAccountInfo.gameAccountID = 44, 124
	local context = setup({ first, second }, { modern = true })
	local list, env, BFL = context.list, context.env, context.BFL
	env.GetTime = function() return 10 end
	env.BNConnected = function() return true end
	local favorites = outcome == "favorite" and 1 or 0
	env.BNGetNumFriends = function() return 2, 2, favorites end
	list:UpdateFriendsList()
	check(list:CanReuseRosterOnOpen(), outcome .. " has a reusable baseline")
	local roster, oldIndex, version = list.friendsList, list.bnetFriendsByIndex, BFL.FriendsListVersion
	local firstRow, secondRow, firstDisplayRow = oldIndex[1], oldIndex[2], roster[1]
	context.setShown(false)
	context.hooks.OnHide()
	context.accounts[1], context.accounts[2] = second, first
	if outcome == "metadata" then second.note = "New note" end
	if outcome == "event-during-check" then
		local original = env.C_BattleNet.GetFriendGameAccountInfo
		env.C_BattleNet.GetFriendGameAccountInfo = function(index)
			context.events.BN_FRIEND_INFO_CHANGED(index)
			return original(index)
		end
	end

	-- The first indexed event can arrive before the indexless event.
	context.events.BN_FRIEND_INFO_CHANGED(1)
	local timer = list.bnetSnapshotTimer
	check(timer, outcome .. " queues verification for an index pointing at another contact")
	context.events.BN_FRIEND_INFO_CHANGED(protectedAccount)
	context.events.BN_FRIEND_INFO_CHANGED(2)
	equal(list.bnetSnapshotTimer, timer, "Unidentified and indexed events join the same timer")
	timer.callback()
	if outcome == "reorder" then
		check(list:CanReuseRosterOnOpen(), "A verified reorder keeps the snapshot reusable")
		check(list.bnetFriendsByIndex ~= oldIndex and list.bnetFriendsByIndex[1] == secondRow
			and list.bnetFriendsByIndex[2] == firstRow, "Only the published index is replaced")
		check(firstRow.index == 2 and secondRow.index == 1, "Runtime lookups use the contacts' new native indices")
		equal(list.friendsList, roster, "A native reorder preserves roster identity")
		equal(roster[1], firstDisplayRow, "A native reorder preserves the published display order")
		equal(BFL.FriendsListVersion, version, "A native reorder preserves the roster generation")
		context.setShown(true)
		context.hooks.OnShow()
		equal(BFL.FriendsListVersion, version, "Reopening after an index-only update does not rebuild the roster")
	else
		check(not list:CanReuseRosterOnOpen(), outcome .. " requires the authoritative refresh")
		equal(list.bnetFriendsByIndex, oldIndex, "A failed verification keeps the old index until a rebuild")
		check(firstRow.index == 1 and secondRow.index == 2, "A failed verification makes no partial index changes")
	end
end

local classic = setup({ normal("Classic#1234") }, { classic = true })
classic.env.WOW_PROJECT_ID, classic.accounts[1].gameAccountInfo.wowProjectID = 2, 2
classic.list:UpdateFriendsList()
equal(visibleCount(classic), 1, "Classic normal-friend startup remains supported")
do
	local context = setup({}, { classic = true })
	local list, BFL = context.list, context.BFL
	context.env.C_BattleNet, context.env.BNGetNumFriends = nil, nil
	BFL.GetNumWoWFriends = function() return 1 end
	BFL.GetWoWFriendInfoByIndex = function() return { name = "Local", area = "Elwynn" } end
	list:UpdateFriendsList()
	list:OnFriendListUpdate()
	local queued = assert(list.updateTimer)
	list:UpdateFriendsList()
	check(queued.cancelled and not list.updateTimer, "A Classic character-only scan consumes its old timer")
	equal(visibleCount(context), 1, "Classic character friends remain visible without the Battle.net API")
end
local empty = setup({})
empty.list:UpdateFriendsList()
check(not empty.list.bnetDataReady, "Initial zero counts still allow server data to arrive")
for _, timer in ipairs(empty.timers) do if timer.delay == 1 then timer.callback(); break end end
check(empty.list.bnetDataReady and empty.paints() > 0, "The zero-friend fallback eventually renders without an endless wait")
empty.accounts[1] = title()
empty.events.FRIENDLIST_UPDATE()
for _, timer in ipairs(empty.timers) do if not timer.cancelled and timer.delay == 0.1 then timer.callback() end end
-- A ready list debounces events; call its scheduled update timer as the client does.
for _, timer in ipairs(empty.timers) do if not timer.cancelled and timer.delay == 0.05 then timer.callback() end end
equal(visibleCount(empty), 1, "A Title friend arriving after the zero-count fallback is displayed")
do
	local account = normal("Other#1234")
	account.gameAccountInfo.realmID, account.gameAccountInfo.hasRealmInfo = 0, false
	local context = setup({ account })
	context.env.GetRealmID = function() return 0 end
	context.list:UpdateFriendsList()
	equal(context.list.bnetFriendsByIndex[1].canInvite, false, "Forever invite starts disabled without realm info")
	equal(context.list.bnetFriendsByIndex[1].bflFriendAction.tag, "Other#1234", "Roster actions capture the account's BattleTag")

	for _, hasRealmInfo in ipairs({ true, false }) do
		local snapshot = {}
		for key, value in pairs(account.gameAccountInfo) do snapshot[key] = value end
		snapshot.hasRealmInfo = hasRealmInfo
		account.gameAccountInfo = snapshot

		context.events.BN_FRIEND_INFO_CHANGED(1)
		local refresh = context.list.updateTimer
		check(refresh, "A hasRealmInfo-only Battle.net event schedules a refresh")
		refresh.callback()
		local friend = context.list.bnetFriendsByIndex[1]
		equal(friend.canInvite, hasRealmInfo, "The refresh recalculates Forever invite eligibility from hasRealmInfo")
		equal(friend.numInvitableAccounts, hasRealmInfo and 1 or 0, "Roster records count eligible accounts")
		if hasRealmInfo then
			check(context.list:IsCompactGameAccount(friend.invitableAccounts[1]), "The invitation list keeps the compact eligible account")
			equal(friend.invitableAccounts[1].gameAccountID, snapshot.gameAccountID, "The compact invitation keeps the same target")
			equal(friend.invitableAccounts[1], friend.gameAccountInfo, "The same focused and invitation target share one record")
		else
			equal(friend.invitableAccounts, nil, "An ineligible account leaves the invitation list absent")
		end
	end
end
for _, modern in ipairs({ false, true }) do
	local contact = normal("Nickname#1234")
	contact.friendLevel = 2
	local context = setup({ contact }, { nameFormat = "%name%", modern = modern })
	local list, BFL, env = context.list, context.BFL, context.env
	BFL.Modules = BFL.modules
	context.execute(read("Modules/StreamerMode.lua"), "Streamer Mode")
	context.execute(forceSource, "Core force refresh")
	local mask, change
	env.NameMaskingUtil = {
		IsMaskingEnabled = function(key) return key == "realIDNameMasking" and mask end,
		MaskName = function() return "1234" end,
	}
	env.CVarCallbackRegistry = { RegisterCallback = function(_, key, callback, owner)
		if key == "realIDNameMasking" then change = function() callback(owner) end end
	end }
	BFL.StreamerMode:Initialize()
	list:UpdateFriendsList()
	local row, paints = list.friendsList[1], context.paints()
	equal(list:GetFormattedButtonText(row), "Other friend", "The initial row shows the Real ID name")
	local getFriend = BFL.GetBNetFriendInfo
	BFL.GetBNetFriendInfo = function() return nil end
	BFL.StreamerMode:Toggle()
	check(context.paints() > paints, "Privacy repaints visible rows even while the next account scan is incomplete")
	equal(list:GetFormattedButtonText(row), "Nickname", "An incomplete scan cannot keep a cached Real ID name visible")
	BFL.GetBNetFriendInfo = getFriend
	paints = context.paints()
	BFL.StreamerMode:Toggle()
	equal(context.paints(), paints + 1, "A complete scan repaints only once on a privacy change")
	equal(list:GetFormattedButtonText(list.friendsList[1]), "Other friend", "Returning account data restores the configured name")
	BFL.GetBNetFriendInfo, mask, paints = function() return nil end, true, context.paints()
	change()
	check(context.paints() > paints, "Native masking also repaints immediately during a gap")
	equal(list:GetFormattedButtonText(list.friendsList[1]), "1234", "Native masking replaces cached Real ID text")
end
do
	local contact, other = normal("Original#1234"), normal("Replacement#1234")
	other.bnetAccountID = 44
	local context = setup({ other, contact })
	local list = context.list
	equal(list:ResolveBNetFriendIndex(43, "Original#1234"), 2, "A Battle.net tooltip follows a moved contact")
	other.bnetAccountID, context.accounts[2] = 43, nil
	equal(list:ResolveBNetFriendIndex(43, "Original#1234"), nil, "A reused Battle.net ID cannot select another contact")
	context.accounts[1] = protectedAccount
	equal(list:ResolveBNetFriendIndex(43, "Original#1234"), nil, "Restricted accounts are not valid tooltip targets")
	context.accounts[1] = title()
	equal(list:ResolveBNetFriendIndex(42, ""), 1, "A Title friend can still be resolved without a BattleTag")
	equal(list:ResolveBNetFriendIndex(nil, ""), nil, "An empty tag alone is never a contact identity")
end
do
	local owner = normal("Preferred#1234")
	local focused = owner.gameAccountInfo
	focused.timerunningSeasonID = 1
	local alt = { gameAccountID = 456, clientProgram = "WTCG", isOnline = true }
	local context = setup({ owner }, { showFactionIcons = true })
	local list, env = context.list, context.env
	context.BFL.modules.DB.GetPreferredGameAccount = function() return 456 end
	env.C_BattleNet.GetFriendNumGameAccounts = function() return 2 end
	env.C_BattleNet.GetFriendGameAccountInfo = function(_, index) return index == 1 and focused or alt end
	list:UpdateFriendsList()
	local row = list.friendsList[1]
	equal(row.gameAccountInfo.gameAccountID, 456, "An active non-WoW preference replaces the WoW focus")
	check(not list:GetFormattedButtonText(row):find("PlusManz-", 1, true), "A different game never inherits the WoW faction icon")
	equal(row.timerunningSeasonID, nil, "A different game never inherits the WoW season")
	alt.isOnline = false
	list:UpdateFriendsList()
	row = list.friendsList[1]
	equal(row.gameAccountInfo.gameAccountID, 123, "An indexed offline preference cannot replace a live focus")
	equal(row.factionName, "Alliance", "The restored WoW focus retains its own faction")
	alt.isOnline = true
	list:UpdateFriendsList()
	equal(list.friendsList[1].gameAccountInfo.gameAccountID, 456, "A returning preferred login is selected again")
end
do
	local owner = normal("Snapshot#1234")
	owner.isFriend = true
	local focused = owner.gameAccountInfo
	focused.raceName, focused.hasFocus, focused.isGameAFK = "Human", true, false
	local alt = game(true)
	alt.gameAccountID, alt.playerGuid, alt.characterName = 456, "Player-456", "Alternate"
	local context = setup({owner})
	context.BFL.modules.DB.GetPreferredGameAccount = function() end
	local list, env = context.list, context.env
	local reads, moved = 0, false
	local stranger = normal("Other#1234")
	stranger.isFriend = true
	env.C_BattleNet.GetFriendAccountInfo = function() return moved and stranger or owner end
	env.C_BattleNet.GetFriendNumGameAccounts = function() return 2 end
	env.C_BattleNet.GetFriendGameAccountInfo = function(_, index)
		reads = reads + 1
		return index == 1 and focused or alt
	end

	list:UpdateFriendsList()
	local friend = list.bnetFriendsByIndex[1]
	local primary = friend.gameAccountInfo
	check(list:IsCompactGameAccount(primary) and list:IsCompactGameAccount(friend.gameAccounts[2]), "The scan publishes compact game-account data")
	check(primary ~= focused and primary == friend.gameAccounts[1] and primary == friend.invitableAccounts[1],
		"Focus, the account list and invitations share an identical account")
	equal(primary.isGameAFK, false, "Compact data preserves false")
	equal(primary.raceName, nil, "A roster without observation omits the tooltip race")
	equal(primary.hasFocus, nil, "The tooltip-focus detail is fetched when needed")
	equal(reads, 2, "Packing does not add any game-account reads to the scan")
	equal(list:GetGameAccountDetails(friend, primary), focused, "The live tooltip can retrieve the current full record")
	equal(reads, 3, "The first tooltip looks up only its target")
	focused.playerGuid = "Player-999"
	equal(list:GetGameAccountDetails(friend, primary), primary, "An account with a different GUID cannot supply details")
	focused.playerGuid = primary.playerGuid
	moved = true
	equal(list:GetGameAccountDetails(friend, primary), primary, "An index belonging to another BattleTag cannot supply details")
end
for _, modern in ipairs({ false, true }) do
	local large = {}
	for index = 1, 150 do large[index] = title(index) end
	local chunked = setup(large, { modern = modern })
	chunked.list:UpdateFriendsList()
	local timerIndex = 1
	while timerIndex <= #chunked.timers do
		check(timerIndex < 100, "Chunked startup finishes in bounded next-frame work")
		local timer = chunked.timers[timerIndex]
		if not timer.cancelled and timer.delay == 0 then timer.callback() end
		timerIndex = timerIndex + 1
	end
	equal(#chunked.list.friendsList, 150, "Large Title-first lists finish collection")
	equal(visibleCount(chunked), 150, "Large Title-first lists reach all visible rows")
	check(chunked.list.chunkedFriendsListUpdate == nil, "The chunked worker completes")
end
do
	local large = {}
	for index = 1, 150 do large[index] = title(index) end
	local context = setup(large, { modern = true })
	local list = context.list
	context.env.GetTime = function() return 20 end
	context.env.BNConnected = function() return true end
	list:UpdateFriendsList()
	local firstSlice = 1
	while context.timers[firstSlice].delay ~= 0 do firstSlice = firstSlice + 1 end
	context.timers[firstSlice].callback()
	check(not list:CanReuseRosterOnOpen(), "An in-progress worker cannot authorize reuse")
	context.events.BN_FRIEND_ACCOUNT_ONLINE()
	for index, timer in ipairs(context.timers) do
		if index > firstSlice and timer.delay == 0 and not timer.cancelled then timer.callback() end
	end
	check(not list.chunkedFriendsListUpdate and not list:CanReuseRosterOnOpen(),
		"An event during collection prevents the completed scan from authorizing reuse")
end
do
	local large = {}
	for index = 1, 150 do large[index] = title(index) end
	local context = setup(large, { modern = true })
	local reads = 0
	local getAccount = context.BFL.GetBNetFriendInfo
	context.BFL.GetBNetFriendInfo = function(index)
		reads = reads + 1
		return getAccount(index)
	end

	context.list:UpdateFriendsList()
	local firstTimer
	for index, timer in ipairs(context.timers) do
		if timer.delay == 0 then firstTimer = index; break end
	end
	check(firstTimer ~= nil, "Start a chunked roster update")
	context.timers[firstTimer].callback()
	check(reads > 0 and reads < #large, "Only the first slice has read accounts")
	while not context.list.chunkedFriendsListBuffer[1] do
		firstTimer = firstTimer + 1
		check(firstTimer < 12 and context.timers[firstTimer], "The worker fills the first spare record")
		context.timers[firstTimer].callback()
	end
	local readsAtClose = reads
	local spare = context.list.chunkedFriendsListBuffer[1]
	context.setShown(false)
	context.hooks.OnHide()
	check(next(spare) ~= nil, "Closing cannot clear records still owned by the worker")
	context.timers[firstTimer + 1].callback()
	equal(reads, readsAtClose, "A closed frame cancels the rest of the roster reads")
	check(context.list.chunkedFriendsListUpdate == nil and #context.list.friendsList == 0,
		"Cancellation releases the worker and keeps the previous snapshot")
	equal(context.list.chunkedFriendsListBuffer, nil, "Cancellation drops the partial roster and its records")
	equal(context.list.chunkedBNetIndexBuffer, nil, "Cancellation drops the spare lookup")

	context.setShown(true)
	context.hooks.OnShow()
	local timerIndex = firstTimer + 2
	while timerIndex <= #context.timers do
		check(timerIndex < firstTimer + 100, "Reopen completes in bounded next-frame work")
		local timer = context.timers[timerIndex]
		if not timer.cancelled and timer.delay == 0 then timer.callback() end
		timerIndex = timerIndex + 1
	end
	equal(visibleCount(context), #large, "Reopening publishes a complete roster")
end
do
	local function MeasureRebuild(profileStep)
		local accounts, profileTime = {}, 0
		for index = 1, 137 do
			local account = normal(("Restore%d#1234"):format(index))
			account.bnetAccountID = index
			accounts[index] = account
		end
		local context = setup(accounts, { modern = true, profileTime = function()
			profileTime = profileTime + profileStep
			return profileTime
		end })
		local list, cursor = context.list, 1
		local function Drain()
			local slices = 0
			while cursor <= #context.timers do
				local timer = context.timers[cursor]
				cursor = cursor + 1
				if not timer.cancelled and timer.delay == 0 then
					timer.callback()
					slices = slices + 1
					check(slices < 2000, "Roster work finishes in bounded slices")
				end
			end
			return slices
		end
		list:UpdateFriendsList()
		local initial = Drain()
		context.setShown(false)
		context.hooks.OnHide()
		assert(list.idlePresentationTimer).callback()
		check(list.backgroundRoster ~= nil, "The timed reopen rebuilds a released presentation")
		context.setShown(true)
		context.hooks.OnShow()
		local reopen = Drain()
		equal(#list.friendsList, #accounts, "The reopened presentation contains the full roster")
		return initial, reopen
	end
	local quickInitial, quickReopen = MeasureRebuild(0)
	check(quickInitial - quickReopen >= 4, "A moderately sized idle reopen schedules fewer cheap slices")
	local slowInitial, slowReopen = MeasureRebuild(2)
	check(slowReopen >= slowInitial - 2, "The time cap still splits expensive work")
end
-- Closing detaches the presentation but preserves published data and records still used by other readers.
for _, count in ipairs({ 100, 101, 301 }) do
	local accounts = {}
	for index = 1, count do
		local account = normal(("Friend%d#1234"):format(index))
		account.bnetAccountID = index
		accounts[index] = account
	end
	local modern = count == 301
	local context = setup(accounts, { modern = modern, classic = not modern })
	local list, timerIndex = context.list, 1
	if modern then
		local box = list.scrollBox
		box.ForEachFrame = function() end
		box.GetDerivedScrollOffset = function() return 13 end
		box.ScrollToOffset = function(_, offset) equal(offset, 13, "Reopening restores the saved offset") end
		list.scrollView = {
			GetDataProvider = box.GetDataProvider,
			RemoveDataProvider = function() box:SetDataProvider(nil) end,
		}
	end
	local function step()
		while timerIndex <= #context.timers do
			local timer = context.timers[timerIndex]
			timerIndex = timerIndex + 1
			if not timer.cancelled and timer.delay == 0 then timer.callback(); return true end
		end
		return false
	end
	local function drain()
		local steps = 0
		while step() do
			steps = steps + 1
			check(steps < 150, "Roster work settles in bounded slices")
		end
	end

	list:UpdateFriendsList()
	equal(list.chunkedFriendsListUpdate ~= nil, count > 100, "Only lists above 100 friends chunk")
	drain()
	equal(#list.friendsList, count, "First refresh publishes a complete roster")
	equal(list.rosterReserveTimer, nil, "The first publication has no previous roster to retire")
	if count > 100 then
		local previous, previousProvider = list.friendsList, context.rows()
		local spare = previous[1]
		accounts[1].note = "Changed while open"
		list:UpdateFriendsList()
		if modern then
			while list.friendsList == previous do check(step(), "Worker publishes before rendering") end
			context.setShown(false)
			context.hooks.OnHide()
			drain()
			equal(list.scrollBox:GetDataProvider(), nil, "The hide hook detaches the previous provider")
			equal(list.chunkedFriendsListBuffer, nil, "The stopped worker releases the spare roster after the hide hook")
			check(next(spare) ~= nil and previousProvider[1] ~= nil, "The detached provider's records remain intact for other readers")
			list.forceLayoutRebuild = true
			list:RenderDisplay(true)
			equal(list.scrollBox:GetDataProvider(), nil, "A hidden refresh leaves the closed view detached")
		else
			drain()
			context.setShown(false)
			context.hooks.OnHide()
		end

		local published, index = list.friendsList, list.bnetFriendsByIndex
		equal(list.rosterReserveTimer, nil, "Closing during or after a scan leaves no delayed reserve release")
		equal(list.chunkedFriendsListBuffer, nil, "The spare roster array is released")
		check(next(spare) ~= nil, "Previous records still referenced by another reader remain intact")
		equal(list.chunkedBNetIndexBuffer, nil, "The inactive lookup is released")
		equal(index[1].rawNote, "Changed while open", "Background consumers can still use the published lookup")
		equal(#published, count, "The published roster is retained")
		context.setShown(true)
		list:UpdateFriendsList()
		drain()
		check(list.friendsList ~= previous, "Reopening builds a fresh roster")
		local reused = false
		for _, record in ipairs(list.friendsList) do if record == spare then reused = true end end
		check(not reused, "Reopening does not mutate any previous records")
		local expiry = assert(list.rosterReserveTimer, "A second published roster starts the reserve grace period")
		equal(expiry.delay, 2, "Back-to-back scans get two seconds to reuse the spare roster")
		equal(list.chunkedFriendsListBuffer, published, "The grace period retains the previous roster")
		equal(list.chunkedBNetIndexBuffer, index, "The grace period retains the old index with its roster")
		local current, lookup, rows = list.friendsList, list.bnetFriendsByIndex, context.rows()
		local version = context.BFL.FriendsListVersion
		expiry.callback()
		equal(list.chunkedFriendsListBuffer, nil, "An open window releases the previous roster after a quiet period")
		equal(list.chunkedBNetIndexBuffer, nil, "The previous index expires with the roster")
		equal(list.rosterReserveTimer, nil, "A completed release leaves no timer")
		check(current == list.friendsList and lookup == list.bnetFriendsByIndex and rows == context.rows(),
			"Expiry keeps the current roster, index and visible provider")
		equal(context.BFL.FriendsListVersion, version, "Expiry does not publish a new roster")
		equal(index[1].rawNote, "Changed while open", "An external reader keeps its intact previous record")
	else
		list:UpdateFriendsList()
		drain()
		equal(list.rosterReserveTimer, nil, "Synchronous refreshes never schedule reserve cleanup")
	end
end
-- Reopening supersedes the queued status refresh, even if Table reuses its snapshot.
for _, view in ipairs({ "Modern", "Table", "Classic", "Small" }) do
	local count = view == "Small" and 1 or 136
	local accounts = {}
	for i = 1, count do accounts[i] = title(i) end
	local context = setup(accounts, { modern = view ~= "Classic", classic = view == "Classic" })
	local list, BFL, env = context.list, context.BFL, context.env
	context.execute(forceSource, "Core force refresh")
	env.GetTime = function() return 10 end
	env.BNConnected = function() return true end
	if view == "Table" then
		BFL.modules.TableView = {
			IsActive = function() return true end, DeferOpeningRender = function() return false end,
			EntryHeight = function() return 24 end, Sort = function() end,
			ReuseFriendRow = function() return true end, ReleaseWindowMeasurements = function() end,
			QueueContentWidthUpdate = function() end,
		}
	end
	if list.scrollBox then list.scrollBox.ForEachFrame = function() end end
	local reads, cursor = 0, 1
	env.C_BattleNet.GetFriendAccountInfo = function(index)
		reads = reads + 1
		-- A later note change cannot mutate an already returned record.
		local copy = {}
		for key, value in pairs(accounts[index]) do copy[key] = value end
		return copy
	end
	local function drain(firstSliceOnly)
		local start = cursor
		while cursor <= #context.timers do
			local timer = context.timers[cursor]
			cursor = cursor + 1
			assert(cursor - start < 150, "Bounded worker slices")
			if not timer.cancelled and timer.delay == 0 then
				timer.callback()
				if firstSliceOnly then return end
			end
		end
	end
	list:UpdateFriendsList()
	drain()
	reads = 0
	list:OnFriendListUpdate()
	local old = assert(list.updateTimer)
	context.setShown(false)
	context.hooks.OnHide()
	context.setShown(true)
	context.hooks.OnShow()
	BFL:ForceRefreshFriendsList(true)
	if count > 100 then
		check(list.chunkedFriendsListUpdate and list.updateTimer == old and not old.cancelled,
			view .. " queuing a worker is not yet a full scan")
	end
	drain()
	if not old.cancelled then old.callback(); drain() end
	equal(reads, count, view .. " fast reopen reads each account once despite the old status timer")
	check(old.cancelled and not list.updateTimer, view .. " full scan consumes the old timer")
	if count > 100 then
		list:OnFriendListUpdate()
		local beforeScan = assert(list.updateTimer)
		BFL:ForceRefreshFriendsList()
		drain(true)
		check(reads > count and list.chunkedFriendsListUpdate, "The worker has read the first account")
		accounts[1].note = "Changed during collection"
		context.events.BN_FRIEND_INFO_CHANGED(1)
		local late = assert(list.updateTimer)
		check(beforeScan.cancelled and beforeScan ~= late and not late.cancelled, "A late event gets a fresh timer")
		late.callback()
		drain()
		assert(list.scheduledRefreshTimer).callback()
		drain()
		equal(reads, count * 3, view .. " an event after the first read retains exactly one follow-up")
		equal(list.bnetFriendsByIndex[1].rawNote, accounts[1].note, view .. " the late change is published")
	end
end
-- Refresh bursts must keep reusing the reserve until the last worker settles.
do
	local accounts = {}
	for index = 1, 136 do accounts[index] = title(index) end
	local context = setup(accounts, { modern = true })
	local list, timers, cursor = context.list, context.timers, 1
	list.scrollBox.ForEachFrame = function() end
	local function drainWorker()
		local start = cursor
		while cursor <= #timers do
			local timer = timers[cursor]
			cursor = cursor + 1
			check(cursor - start < 100, "Reserve test worker settles")
			if not timer.cancelled and timer.delay == 0 then timer.callback() end
		end
		equal(list.chunkedFriendsListUpdate, nil, "The worker finished before checking the reserve")
	end
	local function refresh(note)
		accounts[1].note = note
		list:UpdateFriendsList()
		drainWorker()
	end
	-- A group toggle can retain contacts through both temporary row arrays.
	refresh("Before group changes")
	for _, action in ipairs({ "collapse", "expand", "missing" }) do
		local held = setmetatable({ list.bnetFriendsByIndex[1] }, { __mode = "v" })
		if action == "missing" then
			check(not list:OptimizedGroupToggle("missing", false), "A missing header rejects the toggle")
		else
			check(list:OptimizedGroupToggle("nogroup", false), "The available group collapses")
			if action == "expand" then
				check(list:OptimizedGroupToggle("nogroup", true, list.friendsList), "The collapsed group expands")
			end
		end
		equal(visibleCount(context), action == "collapse" and 0 or #accounts, "The provider owns its rows after " .. action)
		refresh("After " .. action)
		assert(list.rosterReserveTimer).callback()
		collectgarbage("collect")
		equal(held[1], nil, "The previous contact is collectible after " .. action)
	end
	local first = list.friendsList
	refresh("Second")
	local old = assert(list.rosterReserveTimer)
	local previous, entries = list.friendsList, list.activeProviderDisplayList
	accounts[1].note = "Third"
	list:OnFriendListUpdate()
	local pending = assert(list.updateTimer)
	old.callback()
	equal(list.chunkedFriendsListBuffer, first, "A pending refresh keeps the spare available")
	pending.callback()
	local retry = assert(list.rosterReserveTimer, "A pending refresh defers cleanup")
	retry.callback()
	equal(list.chunkedFriendsListBuffer, first, "A queued worker cannot lose its candidate")
	drainWorker()
	local quiet = assert(list.rosterReserveTimer)
	check(quiet ~= old and quiet ~= retry, "The latest publication owns a fresh grace period")
	equal(list.friendsList, first, "A quick follow-up reused the spare array")
	equal(list.chunkedFriendsListBuffer, previous, "The most recent old roster becomes the reserve")
	equal(list.inactiveDisplayBuildList, entries, "A provider rebuild retained the previous display rows")
	old.callback()
	retry.callback()
	equal(list.rosterReserveTimer, quiet, "Stale callbacks cannot retire the new timer")
	equal(list.chunkedFriendsListBuffer, previous, "Stale callbacks cannot retire the new reserve")
	local active, cache = list.activeProviderDisplayList, list.cachedDisplayList
	quiet.callback()
	equal(list.inactiveDisplayBuildList, nil, "Unowned display rows no longer retain the previous contacts")
	check(list.activeProviderDisplayList == active and list.cachedDisplayList == cache and #active > 0,
		"Retiring the old display keeps live rows intact")
	check(entries[1] and previous[1], "An external reader retains the detached data")
	equal(list.bnetFriendsByIndex[1].rawNote, "Third", "Expiry retains the most recent note")
	refresh("After expiry")
	check(list.friendsList ~= previous, "A later refresh cannot overwrite the detached roster")
	equal(list.bnetFriendsByIndex[1].rawNote, "After expiry", "A later refresh publishes new data")
	local closing = assert(list.rosterReserveTimer)
	context.setShown(false)
	context.hooks.OnHide()
	check(closing.cancelled and not list.rosterReserveTimer, "Closing cancels the grace period")
	closing.callback()
	equal(list.rosterReserveTimer, nil, "A late callback cannot restart cleanup after closing")
end
do
	local accounts = {}
	for index = 1, 150 do accounts[index] = title(index) end
	local context = setup(accounts, { modern = true })
	local list, BFL = context.list, context.BFL
	local scans, reused, nextTimer = 0, 0, 1
	BFL.modules.TableView = {
		IsActive = function() return true end,
		DeferOpeningRender = function() return false end,
		EntryHeight = function() return 24 end,
		Sort = function() end,
		ReuseFriendRow = function() reused = reused + 1; return true end,
		QueueContentWidthUpdate = function() end,
	}
	list.scrollBox.ForEachFrame = function(self, callback)
		for _, data in self:GetDataProvider():Enumerate() do
			if data.friend then callback({}, data) end
		end
	end

	-- The native APIs return fresh records. A changed fixture must not mutate
	-- the already published record that the comparison is supposed to protect.
	local function copy(record)
		local result = {}
		for key, value in pairs(record) do result[key] = type(value) == "table" and copy(value) or value end
		return result
	end
	context.env.C_BattleNet.GetFriendAccountInfo = function(index)
		if index == 1 then scans = scans + 1 end
		return copy(accounts[index])
	end
	context.env.C_BattleNet.GetFriendGameAccountInfo = function(index) return copy(accounts[index].gameAccountInfo) end

	local function runTimer()
		while nextTimer <= #context.timers do
			local timer = context.timers[nextTimer]
			nextTimer = nextTimer + 1
			if not timer.cancelled and (timer.delay == 0 or timer.delay == 0.05) then
				timer.callback()
				return true
			end
		end
		return false
	end
	local function drain()
		local frames = 0
		while runTimer() do
			frames = frames + 1
			check(frames < 150, "Refreshes settle within a bounded number of slices")
		end
	end

	list:UpdateFriendsList()
	drain()
	local roster, index, version, scansBefore = list.friendsList, list.bnetFriendsByIndex, BFL.FriendsListVersion, scans
	local cache = list.cachedDisplayList
	local paints = context.paints()
	list.chunkedBNetIndexBuffer = { [1] = {} }
	list:UpdateFriendsList()
	list:UpdateFriendsList()
	list:UpdateFriendsList()
	drain()
	equal(scans, scansBefore + 1, "Refresh requests queued before collection share one scan")
	equal(list.friendsList, roster, "An unchanged scan retains its published roster and object identities")
	equal(list.bnetFriendsByIndex, index, "An unchanged scan keeps the published index")
	equal(list.cachedDisplayList, cache, "An unchanged scan reuses the display list")
	equal(BFL.FriendsListVersion, version, "An unchanged scan preserves the roster version")
	equal(context.paints(), paints, "An unchanged scan retains the provider")
	equal(reused, #accounts, "The normal Table row reuse path handles an unchanged snapshot")
	equal(list.chunkedFriendsListBuffer, nil, "An unchanged Table scan releases the reserve with the window open")
	equal(list.chunkedBNetIndexBuffer, nil, "The inactive index is released along with the reserve")
	equal(list.rosterReserveTimer, nil, "An unchanged Table scan needs no delayed cleanup")

	scansBefore = scans
	list:UpdateFriendsList()
	check(runTimer(), "The next refresh starts reading the current records")
	accounts[1].note = "Late Note"
	list:UpdateFriendsList()
	list:UpdateFriendsList()
	drain()
	equal(scans, scansBefore + 2, "Requests after collection starts share one follow-up")
	equal(BFL.FriendsListVersion, version + 1, "A real late change publishes exactly once")
	equal(list.bnetFriendsByIndex[1].rawNote, "Late Note", "Changes to data already read reach the published roster")
	check(list.cachedDisplayList ~= cache, "Changed friend data rebuilds the display list")
	check(list.friendsList ~= roster, "Changed friend data publishes the new roster")

	accounts[1].gameAccountInfo.areaName = "New Zone"
	list:UpdateFriendsList()
	drain()
	equal(BFL.FriendsListVersion, version + 2, "A nested game-account change publishes a new snapshot")
	equal(list.bnetFriendsByIndex[1].gameAccountInfo.areaName, "New Zone", "The nested change reaches the published roster")

	accounts[1].gameAccountInfo.areaName = nil
	list:UpdateFriendsList()
	drain()
	equal(BFL.FriendsListVersion, version + 3, "Removed fields invalidate an otherwise equal snapshot")
	equal(list.bnetFriendsByIndex[1].gameAccountInfo.areaName, nil, "The removed field is dropped")
	check(not list:AreTableSnapshotRecordsEqual({ nested = protectedAccount }, { nested = protectedAccount }, 0),
		"Restricted values cannot make a snapshot eligible for reuse")

	-- A smart Table update can put the current cache in the inactive build slot.
	local provider = list.scrollBox:GetDataProvider()
	function provider:GetSize() return #self.rows end
	for _, row in ipairs(provider.rows) do row._bflCalculatedHeight = 24 end
	list.scrollBox.ForEachFrame = function() end
	accounts[1].note = "New note, same layout"
	list:UpdateFriendsList()
	drain()
	local display, snapshot = list.cachedDisplayList, list.chunkedTableSnapshot
	equal(list.scrollBox:GetDataProvider(), provider, "The smart update keeps its provider")
	check(display == list.inactiveDisplayBuildList and display == list.tableRenderedDisplay.list,
		"The inactive slot is also the current Table render cache")
	local expiry = assert(list.rosterReserveTimer, "Changed Table data has a grace period")
	expiry.callback()
	equal(list.chunkedFriendsListBuffer, nil, "Changed Table data retires its previous roster")
	check(list.inactiveDisplayBuildList == display and list.cachedDisplayList == display and #display > 0,
		"The current Table display is protected from cleanup")
	check(list.chunkedTableSnapshot == snapshot and snapshot.roster == list.friendsList,
		"The published comparison snapshot remains usable after expiry")
	equal(list.bnetFriendsByIndex[1].rawNote, "New note, same layout", "Table shows the current note")
end
do
	local context = setup({})
	local list, BFL = context.list, context.BFL
	local db = BFL:GetModule("DB")
	local registry = BFL:GetModule("FilterSortRegistry")
	BFL.ScheduleFriendsListRefresh = function() end
	local reads = 0
	db.GetNickname = function(_, uid)
		reads = reads + 1
		return uid
	end
	local function Friend(name, ruleset, faction, favorite)
		return { type = "bnet", uid = name, battleTag = name .. "#2345", connected = true,
			isFavorite = favorite == true, factionName = faction,
			gameAccountInfo = { clientProgram = "WoW", wowProjectID = 18, isOnline = true,
				richPresence = "Forever - " .. ruleset .. " - Elwynn" } }
	end
	local rows = {
		Friend("Ally PvP", "PvP", "Alliance"),
		Friend("Ally Horde", "Normal", "Horde"),
		Friend("Zed", "Normal", "Alliance", true),
		Friend("Ally", "Normal", "Alliance"),
	}
	list.sortMode, list.secondarySort = "ruleset", "faction"
	list.friendsList = rows
	db:Set("tertiarySort", "nickname")
	list:ApplySort()
	equal(reads, 0, "an opt-out never evaluates a third sort key")
	equal(rows[1].uid, "Zed", "existing favorite priority is preserved with third sort off")
	list:SetTertiarySortEnabled(true)
	list:ApplySort()
	equal(reads, 2, "third-stage nickname lookup is limited to the tied pair")
	equal(rows[1].uid, "Ally", "third sort breaks a tie after ruleset and faction")
	equal(rows[2].uid, "Zed", "implicit favorites follow the three explicit criteria")
	equal(rows[3].uid, "Ally Horde", "faction takes precedence over nickname")
	equal(rows[4].uid, "Ally PvP", "ruleset takes precedence over faction")
	equal(registry:NormalizeTertiarySorterId("faction", "ruleset", "faction"), "none", "a duplicate selection is inactive")
	equal(registry:NormalizeTertiarySorterId("missing"), "none", "an invalid selection never silently takes effect")

	local comparatorFactory = LoadBrokerTooltipFunctions(context, "GetRosterComparator")
	local brokerOptions = { primarySort = "ruleset", secondarySort = "faction", tertiarySort = "nickname", enableTertiarySort = true }
	local reverse = { rows[4], rows[3], rows[2], rows[1] }
	table.sort(reverse, comparatorFactory(brokerOptions))
	for index, friend in ipairs(rows) do equal(reverse[index], friend, "broker and friends list share the three-stage order") end
	list:SetTertiarySortEnabled(false)
	equal(db:Get("tertiarySort"), "nickname", "disabling the feature retains the configured third sort")
	list:ApplySort()
	equal(rows[1].uid, "Zed", "disabling the feature restores the previous sort rules")
end
-- A filter that explicitly accepts offline contacts keeps its real rows and group headers.
for _, client in ipairs({ "retail", "forever", "classic" }) do
	local modern = client ~= "classic"
	local context = setup({}, { modern = modern, classic = not modern })
	local list, BFL = context.list, context.BFL
	BFL.IsForever = client == "forever"
	context.env.WOW_PROJECT_ID = BFL.IsForever and 18 or (modern and 1 or 2)
	context.execute(read("Modules/Groups.lua"), "Modules/Groups.lua")
	local groups, db = BFL.Groups, BFL.modules.DB
	groups.groups = {
		nogroup = { id = "nogroup", name = "Friends", builtin = true },
		offlineGroup = { id = "offlineGroup", name = "Offline group", order = 50 },
		empty = { id = "empty", name = "Empty group", order = 60 },
	}
	local offlineCharacter = { type = "wow", uid = "wow_Offline", name = "Offline", connected = false }
	local onlineCharacter = { type = "wow", uid = "wow_Online", name = "Online", connected = true }
	local offlineBNet = { type = "bnet", uid = "bnet_Offline#42", accountName = "Offline BNet", connected = false,
		gameAccountInfo = { clientProgram = "WoW", isOnline = false } }
	local onlineBNet = { type = "bnet", uid = "bnet_Online#42", accountName = "Online BNet", connected = true,
		gameAccountInfo = { clientProgram = "WoW", isOnline = true } }
	local app = { type = "bnet", uid = "bnet_App#42", accountName = "App", connected = true,
		gameAccountInfo = { clientProgram = "App", isOnline = true } }
	list.friendsList = { onlineCharacter, offlineCharacter, onlineBNet, offlineBNet, app }
	db.GetFriendGroups = function(_, uid) return uid == offlineCharacter.uid and { "offlineGroup" } or {} end
	db:Set("hideEmptyGroups", true)
	list:InvalidateSettingsCache()
	list:UpdateSettingsCache()
	BFL.ForceRefreshFriendsList = function() list:RenderDisplay(true) end
	local function display(mode)
		list:SetFilterMode(mode)
		local shown, headers = {}, {}
		for _, row in ipairs(context.rows()) do
			if row.friend then shown[row.friend] = true
			elseif row.groupId then headers[row.groupId] = row end
		end
		return shown, headers
	end
	local shown, headers = display("wowonline")
	check(shown[onlineCharacter] and shown[onlineBNet], client .. " WoW Online keeps online WoW friends")
	check(not shown[offlineCharacter] and not shown[offlineBNet] and not shown[app] and not headers.offlineGroup,
		client .. " WoW Online excludes offline friends and Battle.net app")
	shown, headers = display("wow")
	check(shown[onlineCharacter] and shown[onlineBNet] and shown[offlineCharacter], client .. " WoW Only keeps offline character friends")
	check(not shown[offlineBNet] and not shown[app] and not headers.empty, client .. " WoW Only excludes offline Battle.net and empty groups")
	equal(headers.offlineGroup.onlineCount, 0, "Offline-only group still reports zero online friends")
	equal(headers.offlineGroup.count, 1, "Offline-only group reports its matching character friend")
	shown = display("offline")
	check(shown[offlineCharacter] and shown[offlineBNet] and not shown[onlineCharacter], client .. " Offline Only keeps matching groups")
	shown, headers = display("all")
	check(not shown[offlineCharacter] and not headers.offlineGroup and not headers.empty,
		client .. " All still respects the no-online-member setting")
end
-- The conditional status is usable by itself and can be colored as a custom field.
do
	local context = setup({})
	local list = context.list
	list.settingsCache.infoFormatPreset = "custom"
	list.settingsCache.infoFormatString = "%statusonline%"
	local friend = { type = "wow", name = "Testfriend", uid = "wow_Testfriend", connected = true }
	equal(list:FormatInfoLine(friend), "", "Ordinary online presence has no conditional status")
	friend.afk = true
	equal(list:FormatInfoLine(friend), "AFK", "AFK appears in the conditional status field")
	friend.afk, friend.dnd = false, true
	list.settingsCache.friendFormatColors = { statusonline = { r = 1, g = 0, b = 0 } }
	equal(list:FormatInfoLine(friend), "|cffff0000DND|r", "Custom color applies to the conditional status")
	list.settingsCache.infoFormatString = "[ %statusonline% ]"
	equal(list:FormatInfoLine(friend), "|cffff0000[ DND ]|r", "An info field's brackets and spaces share its custom color")
	list.settingsCache.infoFormatString = "%statusonline%"
	friend.connected = false
	equal(list:FormatInfoLine(friend), "", "Offline presence clears the conditional status")
end
-- The default and custom info formats each calculate last-online text once.
do
	local context = setup({})
	local list, env = context.list, context.env
	local calls = 0
	env.BNET_LAST_ONLINE_TIME = "Last online: %s"
	env.LASTONLINE_DAYS = "%d day ago"
	env.time = function()
		calls = calls + 1
		return 123 + 86400
	end
	list.settingsCache.infoFormatPreset = "default"
	local friend = { type = "bnet", uid = "bnet_test#1234", accountName = "Friend", connected = false, lastOnlineTime = 123 }
	equal(list:FormatInfoLine(friend), "Last online: 1 day ago", "The default format shows the last seen time")
	equal(calls, 1, "The default format queries the last seen time once")
	friend.lastOnlineTime = 0
	env.FRIENDS_LIST_OFFLINE = ""
	equal(list:FormatInfoLine(friend), "", "The default format preserves an empty Blizzard offline label")
	friend.lastOnlineTime = nil
	equal(list:FormatInfoLine(friend), context.BFL.L.OFFLINE_STATUS, "A missing timestamp uses the BetterFriendlist offline label")
	friend.lastOnlineTime = 123
	list.settingsCache.infoFormatPreset = "custom"
	list.settingsCache.infoFormatString = "%lastonline%"
	equal(list:FormatInfoLine(friend), "Last online: 1 day ago", "The custom token shows the same last seen time")
	equal(calls, 2, "The custom token does one more time lookup")
end
-- Both custom lines use the active game's label, including character friends without an account record.
for _, client in ipairs({ "forever", "retail", "classic" }) do
	local context = setup({}, { classic = client == "classic" })
	context.BFL.IsForever = client == "forever"
	context.env.WORLD_OF_WARCRAFT = "Localized WoW"
	local list = context.list
	list.settingsCache.infoFormatPreset = "custom"
	list.settingsCache.infoFormatString = "%game%"
	list.settingsCache.nameFormatPreset = "custom"
	list.settingsCache.nameFormatString = "%name% (%game%)"
	local character = { type = "wow", name = "Testfriend", uid = "wow_Testfriend", connected = true }
	equal(list:FormatInfoLine(character), "Localized WoW", client .. " character info renders %game%")
	check(list:GetDisplayName(character):find("(Localized WoW)", 1, true), client .. " character name renders %game%")
	local bnet = { type = "bnet", uid = "bnet_test#1234", accountName = "Friend", connected = true,
		gameAccountInfo = { clientProgram = "WoW", richPresence = "" } }
	equal(list:FormatInfoLine(bnet), "Localized WoW", client .. " WoW info works without presence text")
	check(list:GetDisplayName(bnet):find("(Localized WoW)", 1, true), client .. " WoW name uses the game label")
	bnet.gameAccountInfo = { clientProgram = "App", richPresence = "" }
	check(list:GetDisplayName(bnet):find(context.BFL.L.STATUS_IN_APP, 1, true), "Cached names follow selected game accounts")
	bnet.gameAccountInfo = { clientProgram = "WTCG", richPresence = "Playing Hearthstone" }
	equal(list:FormatInfoLine(bnet), "Hearthstone", "Game field names the product, not the current activity")
	list.settingsCache.infoFormatString = "%game% (%AcTivity%)"
	list.settingsCache.nameFormatString = "%name% (%game%) [%activity%]"
	equal(list:FormatInfoLine(bnet), "Hearthstone (Playing Hearthstone)", "Custom activity in info")
	check(list:GetDisplayName(bnet):find("[Playing Hearthstone]", 1, true), "Custom activity in name")
	bnet.gameAccountInfo.richPresence = "Ranked 50% %level%"
	check(list:GetDisplayName(bnet):find("[Ranked 50% %level%]", 1, true), "Activity refreshes without expanding fields in its value")
	bnet.gameAccountInfo.richPresence = "Ranked"
	context.BFL.StreamerMode = { IsActive = function() return true end }
	equal(list:GetFormatGameName(bnet), "Hearthstone", "Streamer Mode keeps the game title")
	check(not list:FormatInfoLine(bnet):find("Ranked") and not list:GetDisplayName(bnet):find("Ranked"), "Streamer Mode hides activity")
	context.BFL.StreamerMode = nil
	bnet.gameAccountInfo.richPresence = protectedAccount
	equal(list:GetFormatGameName(bnet), "Hearthstone", "Unreadable presence does not affect the title")
	equal(list:GetFormatGameActivity(bnet), "", "Unreadable activity is omitted")
	bnet.gameAccountInfo = { clientProgram = "GRY", richPresence = "Campaign" }
	equal(list:GetFormatGameName(bnet), "Warcraft Rumble", "Product name is shared with toasts")
	list.settingsCache.infoFormatString = "%game% · %activity%"
	equal(list:FormatInfoLine(character), "Localized WoW", "An empty activity has no dangling separator")
	bnet.gameAccountInfo.richPresence = "Test |c12345678T1337:9|t"
	list.settingsCache.friendFormatColors = { activity = { r = 1, g = 0, b = 0 } }
	check(list:FormatInfoLine(bnet):find("Test ||c12345678T1337:9||t", 1, true), "Keep escaped pipes in colored activity")
	list.settingsCache.friendFormatColors = nil
	bnet.gameAccountInfo.richPresence = "Campaign"
	for _, unavailable in ipairs({ false, protectedAccount }) do
		bnet.gameAccountInfo.isOnline = unavailable
		equal(list:GetFormatGameName(bnet), "", "No title when the selected account went offline or is restricted")
		equal(list:GetFormatGameActivity(bnet), "", "No activity for the stale selected account")
	end
	bnet.gameAccountInfo.isOnline = true
	bnet.gameAccounts = { bnet.gameAccountInfo, { clientProgram = "WTCG", isOnline = protectedAccount } }
	list.settingsCache.infoFormatString = "%games%"
	equal(list:FormatInfoLine(bnet), "Warcraft Rumble", "Restricted accounts are omitted from %games%")
	bnet.gameAccounts = nil
	bnet.gameAccountInfo.clientProgram = "UNKNOWN_PRODUCT"
	equal(list:GetFormatGameName(bnet), "", "Never show an unknown client code")
	equal(list:GetFormatGameActivity(bnet), "Campaign", "Activity remains independent of the title")
	bnet.connected = false
	equal(list:GetFormatGameName(bnet), "", "Offline contacts have no current game")
	equal(list:GetFormatGameActivity(bnet), "", "Offline contacts have no current activity")
end
-- Status events still update the broker counter while both roster views are closed.
do
	local context = setup({ normal("Alpha#1234"), title(42) })
	local BFL, env, list = context.BFL, context.env, context.list
	local settings = env.BetterFriendlistDB
	settings.brokerEnabled, settings.brokerShowLabel, settings.enableBetaFeatures = true, false, true
	settings.quickFilter = "custom_filter_7"
	settings.customQuickFilters = {
		custom_filter_7 = { name = "Offline fixture", ast = {
			type = "group", op = "AND", children = { { type = "condition", field = "online", op = "is", value = false } },
		} },
	}
	settings.enableTertiarySort, settings.tertiarySort = true, "nickname"
	BFL:GetModule("FilterSortRegistry"):Initialize()
	context.setShown(false)
	BFL.modules.DB:Set("enableTertiarySort", true)
	BFL.modules.DB:Set("tertiarySort", "nickname")
	function BFL:RegisterEventCallback(event, callback, _, gate)
		self.EventCallbacks[event] = self.EventCallbacks[event] or {}
		table.insert(self.EventCallbacks[event], { callback = callback, gate = gate })
	end
	local dataObject, countReads = nil, 0
	env.LibStub = { GetLibrary = function()
		return { NewDataObject = function(_, _, definition) dataObject = definition; return definition end }
	end }
	BFL.QTip = {}
	BFL.GetNumOnlineWoWFriends = function() countReads = countReads + 1; return 0 end
	env.GetTime = function() return 100 end
	env.BNConnected = function() return true end
	local setTooltip = LoadBroker(context, "\nreturn function(frame) viewState.tooltip = frame; brokerTooltipEventGate.active = frame ~= nil end")
	BFL.Broker:Initialize()
	check(dataObject, "Broker registered its display object")
	equal(dataObject.text, "0/2", "The saved custom filter controls the broker from startup")
	equal(#list:GetFriendsForBackground(), 0, "Applying the startup filter does not build the Friends roster")
	settings.quickFilter = "all"
	BFL.Broker:UpdateBrokerText(true)
	check(countReads > 0, "The all-friends broker uses its count fast path")
	context.setShown(true)
	list:UpdateFriendsList()
	context.setShown(false)
	local sortCalls = 0
	env.table = setmetatable({ sort = function(...)
		sortCalls = sortCalls + 1
		return table.sort(...)
	end }, { __index = table })

	local timerIndex = 1
	local function FlushTimers()
		while timerIndex <= #context.timers do
			assert(timerIndex <= 40, "Unexpected timer loop")
			local timer = context.timers[timerIndex]
			if not timer.cancelled then timer.callback() end
			timerIndex = timerIndex + 1
		end
	end
	local initialCountReads = countReads
	BFL:FireEventCallbacks("BN_FRIEND_INFO_CHANGED", 1)
	FlushTimers()
	equal(countReads, initialCountReads, "Presence detail changes leave the unfiltered closed broker on its fast path")

	for _, event in ipairs({ "FRIENDLIST_UPDATE", "BN_FRIEND_INFO_CHANGED", "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE" }) do
		BFL:FireEventCallbacks(event, 1, false)
	end
	local tooltipShown = true
	setTooltip({ IsShown = function() return tooltipShown end, IsMouseOver = function() return tooltipShown end })
	BFL.Broker:ScheduleObservedTooltipRefresh(true)
	tooltipShown = false
	local startingCountReads = countReads
	FlushTimers()
	check(countReads > startingCountReads, "The closed broker still refreshes its count display")
	settings.quickFilter, settings.brokerShowLabel = "hideafk", false
	BFL.Broker:ScheduleBrokerTextUpdate()
	FlushTimers()
	equal(dataObject.text, "2/2", "The filtered label starts with two active friends")
	context.accounts[1].isAFK = true
	BFL:FireEventCallbacks("BN_FRIEND_INFO_CHANGED", 1)
	FlushTimers()
	equal(dataObject.text, "1/2", "A status change updates the filtered label with both views closed")
	equal(sortCalls, 0, "Closing both views prevents sorting after friend events and a pending tooltip refresh")
	context.setShown(true)
	context.hooks.OnShow()
	check(sortCalls > 0, "Reopening sorts the pending roster")
end
-- Character additions bypass both timers without expediting status events.
for _, classic in ipairs({ false, true }) do
	local context = setup({ normal("Existing#1234") }, { classic = classic, modern = not classic })
	context.env.RegionalUniqueNamesEnabled = function() return false end
	context.BFL.IsForever = false
	local characterFriends = {}
	context.env.C_FriendList.GetNumFriends = function() return #characterFriends end
	context.env.C_FriendList.GetFriendInfoByIndex = function(index) return characterFriends[index] end
	context.list:UpdateFriendsList()

	context.BFL:FireEventCallbacks("FRIENDLIST_UPDATE")
	local status = context.timers[#context.timers]
	equal(status.delay, 0.2, "An ordinary status event still waits for the Core debounce")
	characterFriends[1] = { name = "Newfriend", connected = true, level = 30, className = "Warrior", area = "Elwynn" }
	context.BFL:FireEventCallbacks("FRIENDLIST_UPDATE")
	local addition = context.timers[#context.timers]
	check(status.cancelled, "A new character friend supersedes the pending status debounce")
	equal(addition.delay, 0, "A confirmed character addition dispatches the callbacks next frame")
	context.BFL:FireEventCallbacks("FRIENDLIST_UPDATE")
	equal(context.timers[#context.timers], addition, "Event bursts do not postpone the queued addition")
	addition.callback()

	local rosterRefresh = context.timers[#context.timers]
	equal(rosterRefresh.delay, 0, "The confirmed character addition also bypasses the list's status timer")
	rosterRefresh.callback()
	equal(visibleCount(context), 2, "The new character is visible through the production render path")
end

-- Accepted Battle.net and Title invitations publish when the roster has the friend.
for _, friend in ipairs({ normal("New#1234"), title(42) }) do
	local context = setup({ title(99) }, { modern = true })
	context.list:UpdateFriendsList()
	context.list:OnFriendListUpdate()
	local status = context.timers[#context.timers]
	equal(status.delay, 0.1, "The list batches ordinary status updates")
	context.BFL:FireEventCallbacks("BN_FRIEND_INVITE_REMOVED")
	local requestRefresh = context.timers[#context.timers]
	equal(requestRefresh.delay, 0.05, "An invite disappearing alone keeps the ordinary fallback")
	equal(visibleCount(context), 1, "The invite event alone does not invent a friend")

	context.accounts[2] = friend
	local previousPaints = context.paints()
	context.BFL:FireEventCallbacks("BN_FRIEND_LIST_SIZE_CHANGED")
	local rosterRefresh = context.timers[#context.timers]
	check(status.cancelled and requestRefresh.cancelled, "The confirmed roster change subsumes pending refreshes")
	equal(rosterRefresh.delay, 0, "Both friend types refresh the next frame after the size change")
	equal(context.paints(), previousPaints, "A synchronous accept event cannot rebuild the list in its responder")
	context.BFL:FireEventCallbacks("BN_FRIEND_INVITE_REMOVED")
	context.BFL:FireEventCallbacks("BN_FRIEND_LIST_SIZE_CHANGED")
	equal(context.timers[#context.timers], rosterRefresh, "Coalesced invite and size events share one refresh")
	rosterRefresh.callback()
	equal(visibleCount(context), 2, "The accepted Battle.net or Title friend is visible")
	equal(context.paints(), previousPaints + 1, "One roster change produces one display update")
end

do
	local options = { count = 1 }
	local context = setup({ normal("Existing#1234") }, options)
	context.list:UpdateFriendsList()
	options.count = 2
	context.BFL:FireEventCallbacks("BN_FRIEND_LIST_SIZE_CHANGED")
	context.timers[#context.timers].callback()
	equal(visibleCount(context), 1, "A reported addition without data retains the complete old list")
	local retry = context.timers[#context.timers]
	equal(retry.delay, 0.2, "An incomplete snapshot keeps the bounded retry")
	context.accounts[2] = title()
	retry.callback()
	equal(visibleCount(context), 2, "A Title friend appears once its account record is available")
end

-- Faction decoration belongs to the rendered row, not the presence of a
-- particular name-format token. Run the real Modern/Legacy text path.
for _, modern in ipairs({ false, true }) do
	for _, format in ipairs({ "%name%", "%battletag%", "%name% (%character%)", "%character%" }) do
		for _, compact in ipairs({ false, true }) do
			local context = setup({ normal("Other#1234") }, { modern = modern, nameFormat = format,
				showFactionIcons = true, compact = compact })
			context.list:UpdateFriendsList()
			local text = context.list:GetFormattedButtonText(context.list.friendsList[1])
			local _, icons = text:gsub("PlusManz%-Alliance", "")
			equal(icons, 1, "Enabled faction icons appear exactly once for every name preset and row style")
		end
	end
end
local factionContext = setup({ normal("Other#1234") }, { modern = true, showFactionIcons = true })
factionContext.list:UpdateFriendsList()
local factionFriend = factionContext.list.friendsList[1]
local oldName = factionContext.list:GetDisplayName(factionFriend)
local oldText = factionContext.list:GetFormattedButtonText(factionFriend)
check(oldName:find("PlusManz-Alliance", 1, true) and oldText:find("PlusManz-Alliance", 1, true), "Both faction-sensitive caches are populated before switching faction")
factionFriend.factionName, factionFriend.gameAccountInfo.factionName = "Horde", "Horde"
local changedName = factionContext.list:GetDisplayName(factionFriend)
check(changedName:find("PlusManz-Horde", 1, true) and not changedName:find("PlusManz-Alliance", 1, true), "Faction changes invalidate the persistent name cache")
check(factionContext.list:GetFormattedButtonText(factionFriend):find("PlusManz-Horde", 1, true), "Faction changes also invalidate rendered row text")
check(not factionContext.list:GetDisplayName(factionFriend, true):find("PlusManz", 1, true), "Sorting never receives faction markup")
for _, faction in ipairs({ "Neutral", "", protectedAccount }) do
	factionFriend.factionName, factionFriend.gameAccountInfo.factionName = faction, faction
	local text = factionContext.list:GetFormattedButtonText(factionFriend)
	check(not text:find("PlusManz", 1, true), "Unknown or secret factions never produce a guessed icon")
end
factionFriend.factionName, factionFriend.gameAccountInfo.factionName = nil, "Alliance"
check(factionContext.list:GetFormattedButtonText(factionFriend):find("PlusManz-Alliance", 1, true), "Readable nested faction metadata is a valid fallback")
factionFriend.gameAccountInfo = protectedAccount
factionFriend.factionName = nil
check(not factionContext.list:GetFriendFactionIcon(factionFriend):find("PlusManz", 1, true), "Secret game-account tables are never indexed for faction display")
factionFriend.gameAccountInfo = game(true)
factionFriend.factionName = "Alliance"
factionContext.env.FriendListColorsAPI = { Format = function() return "External name" end }
local BFL = factionContext.BFL
BFL.SettingsVersion = (BFL.SettingsVersion or 1) + 1
local externalText = factionContext.list:GetFormattedButtonText(factionFriend)
check(externalText:find("External name", 1, true) and externalText:find("PlusManz-Alliance", 1, true), "External name formatters do not silently disable the faction setting")
factionContext.env.FriendListColorsAPI.Format = function() return "|TInterface\\FriendsFrame\\PlusManz-Alliance:16:16|tExternal name" end
BFL.SettingsVersion = BFL.SettingsVersion + 1
local _, externalIcons = factionContext.list:GetFormattedButtonText(factionFriend):gsub("PlusManz%-Alliance", "")
equal(externalIcons, 1, "An external formatter's existing faction icon is not duplicated")
factionContext.env.FriendListColorsAPI = nil
local wowFriend = { type = "wow", uid = "wow_Ada-Home", name = "Ada-Home", connected = true }
check(not factionContext.list:GetFriendFactionIcon(wowFriend):find("PlusManz", 1, true), "WoW friends without faction metadata are not assigned the player's faction")
wowFriend.factionName, wowFriend.characterName = "Alliance", "Ada"
local wowName = factionContext.list:GetFormattedButtonText(wowFriend)
local _, wowIcons = wowName:gsub("PlusManz%-Alliance", "")
equal(wowIcons, 1, "A WoW row with known faction metadata also has only one icon")
factionContext.env.InCombatLockdown = function() return true end
BFL.SettingsVersion = BFL.SettingsVersion + 1
check(factionContext.list:GetFormattedButtonText(wowFriend):find("PlusManz-Alliance", 1, true), "Read-only row formatting needs no protected action or combat-time mutation")
local classicIcons = setup({ normal("Classic#1234") }, { classic = true, showFactionIcons = true, nameFormat = "%name%" })
classicIcons.env.WOW_PROJECT_ID, classicIcons.accounts[1].gameAccountInfo.wowProjectID = 2, 2
classicIcons.list:UpdateFriendsList()
check(classicIcons.list:GetFormattedButtonText(classicIcons.list.friendsList[1]):find("PlusManz-Alliance", 1, true), "Classic uses the same metadata-only, legacy-texture fallback")
for _, state in ipairs({ { enabled = false, online = true }, { enabled = true, online = false } }) do
	local context = setup({ normal("Other#1234") }, { showFactionIcons = state.enabled, nameFormat = "%name%" })
	context.accounts[1].gameAccountInfo.isOnline = state.online
	context.list:UpdateFriendsList()
	check(not context.list:GetFormattedButtonText(context.list.friendsList[1]):find("PlusManz", 1, true), "Disabled or unavailable live faction data leaves no stale icon")
end
for _, classic in ipairs({ false, true }) do
	local snapshot = normal("Known#1234")
	if classic then snapshot.gameAccountInfo.characterName, snapshot.gameAccountInfo.wowProjectID = "Ada", 2 end
	local context = setup({ snapshot }, { classic = classic,
		knownCharacters = { enabled = true, observeBattleNet = true, maxTooltipCharacters = 3, contacts = {} } })
	if classic then context.env.WOW_PROJECT_ID = 2 end
	context.list:UpdateFriendsList()
	local entries = context.BFL.modules.KnownCharacters:GetEntries(context.list.friendsList[1])
	equal(#entries, 1, "The actual Retail/Classic collection path passes its native account snapshot to KnownCharacters")
	equal(entries[1].source, "observed", "Production collection stores an observed, not guessed, association")
end
do
	local account = title()
	account.isFriend, account.note = true, ""
	local context = setup({ account }, {
		knownCharacters = { enabled = true, observeBattleNet = true, maxTooltipCharacters = 3, contacts = {} },
	})
	local BFL, env, list = context.BFL, context.env, context.list
	env.C_BattleNet.AreTitleFriendsEnabled = function() return true end
	env.BetterFriendlistDB.titleFriendNotes = { enabled = true, notes = {}, originals = {}, backups = {}, active = {} }
	context.execute(read("Modules/Database.lua"), "Database")
	context.execute(read("Modules/TitleFriendNotes.lua"), "TitleFriendNotes")
	local known, db, notes = BFL.KnownCharacters, BFL.DB, BFL.FriendNotes
	local token = "ABCD2345"
	local marker = notes.AppendTitleGroupToken("", token)
	local groupKey = "t:forever:18:3:" .. token
	local function scan()
		list:UpdateFriendsList()
		return list.friendsList[1]
	end
	local function history(friend)
		return known:GetEntries(friend)
	end
	local row = scan()
	equal(#history(row), 0, "A session ID without a verified Title marker stores no observation")
	local other = { type = "bnet", battleTag = "Different#1234" }
	check(known:AddManual(other, account.gameAccountInfo.characterName), "An unrelated account can have the same manual name")
	equal(#history(row), 0, "An unlinked Title account never inherits a BattleTag group by character name")
	known:ClearContact(other)
	check(known:AddManual(row, "Old Manual"), "An unlinked Title Friend still supports manual links")
	check(known:SetMain(row, "Old Manual"), "An existing manual Title group can hold a selected main")
	account.note = marker
	local alt = game(true)
	alt.characterName, alt.gameAccountID = "Alt Lovelace", 321
	env.C_BattleNet.GetFriendNumGameAccounts = function() return 2 end
	env.C_BattleNet.GetFriendGameAccountInfo = function(_, k)
		return k == 1 and account.gameAccountInfo or alt
	end
	row = scan()
	equal(db:GetVerifiedTitleFriendToken("bnet_42", false, true), token, "Known Characters shares the roster's verified group token")
	equal(#history(row), 3, "The focused and indexed characters share a history with existing manual links")
	check(history(row)[1].isMain and history(row)[1].source == "manual", "Migrating a manual Title group retains its main and source")
	check(env.BetterFriendlistDB.knownCharacters.contacts[groupKey], "The saved history is keyed by scope and token")
	account.bnetAccountID, account.gameAccountInfo = 77, game(false)
	account.gameAccountInfo.characterName = nil
	db:InvalidateTitleFriendGroupKeys()
	known:Sanitize(known:GetStore(false))
	row = scan()
	equal(#history(row), 3, "Saved Title history survives a new session ID and an offline row without a character name")
	equal(#history({ type = "bnet", accountInfo = account }), 3, "The broker can read verified Title history through its account snapshot")

	account.gameAccountInfo = game(true)
	account.gameAccountInfo.characterName = "Third Lovelace"
	account.appearOffline = true
	row = scan()
	equal(#history(row), 3, "Appearing offline never records the current Title character")
	account.appearOffline = false
	known:SetSetting("observeBattleNet", false)
	row = scan()
	equal(#history(row), 3, "Disabling observation leaves saved Title history available")
	known:SetSetting("observeBattleNet", true)
	row = scan()
	equal(#history(row), 4, "A later character is added to the same verified contact")
	equal(#known:GetTooltipEntries(row), 3, "The tooltip shows the other known characters without repeating the current one")
	local matchingCharacter = { type = "wow", name = "Alt Lovelace" }
	equal(#history(matchingCharacter), 4, "Exact reverse lookup still finds manually linked and observed Title history")

	local duplicate = title(99)
	duplicate.note, duplicate.isFriend = marker, true
	context.accounts[2] = duplicate
	db:RefreshTitleFriendGroupKeys(context.accounts)
	equal(#history(row), 0, "A duplicated marker cannot resolve a saved Title history")
	equal(#history(matchingCharacter), 0, "A duplicated marker cannot reveal Title history through a reverse match")
	check(not known:BeginIndexedObservation(account, 1), "A duplicated marker cannot authorize indexed observation")
	known:ObserveAccount(account)
	context.accounts[2] = nil
	db:RefreshTitleFriendGroupKeys(context.accounts)
	equal(#history(row), 4, "Title history is visible again after the marker verifies")

	local complete = known:BeginIndexedObservation(account, 1)
	check(complete, "A verified Title Friend opens an indexed observation batch")
	account.note = notes.AppendTitleGroupToken("", "BCDE2345")
	check(not complete({ alt }), "A changed Title marker invalidates the batch even when its session ID is unchanged")
	account.note = marker
	check(known:Remove(row, "Third Lovelace") and known:AddManual(row, "New Alt"), "A separate manual link is allowed")
	equal(#history(row), 4, "A new link must not restore the excluded Title character")
	account.note = ""
	account.gameAccountInfo.characterName = "Future Lovelace"
	db:InvalidateTitleFriendGroupKeys()
	row = scan()
	check(known:AddManual(row, "Legacy Alt"), "Unverified Title links stay local")
	check(known:AddManual(row, "Third Lovelace"), "An unverified group can share a name with an exclusion")
	check(known:SetMain(row, "Third Lovelace"), "A legacy main may be excluded by the destination")
	account.note = marker
	db:InvalidateTitleFriendGroupKeys()
	row = scan()
	local merged = env.BetterFriendlistDB.knownCharacters.contacts[groupKey]
	check(merged.characters["legacy alt"] and not merged.characters["third lovelace"], "Title merge respects individual exclusions")
	check(not env.BetterFriendlistDB.knownCharacters.contacts["p:forever:18:3:future lovelace"], "Adoption frees legacy contact slot")
	known:ClearContact(row)
	row = scan()
	equal(#history(row), 0, "Forgetting a Title contact blocks future sightings")
end
-- These are the same fixture situations used by the settings comparisons.
for _, classic in ipairs({ false, true }) do
	local context = setup({}, { classic = classic })
	local list, project = context.list, context.env.WOW_PROJECT_ID
	local function Match(program, mode, projectID)
		return list:IsFriendInGameForGroup({ type = "bnet", connected = true,
			gameAccountInfo = { isOnline = true, clientProgram = program, wowProjectID = projectID } }, mode)
	end
	check(list:IsFriendInGameForGroup({ type = "wow", connected = true }, "same_game"), "online character friend belongs to In-Game")
	check(not list:IsFriendInGameForGroup({ type = "wow", connected = false }, "any_game"), "offline character friend stays out of In-Game")
	check(Match("WoW", "same_game", project), "same WoW flavor appears in WoW Only")
	check(not Match("WoW", "same_game", project + 1), "different WoW flavor stays out of WoW Only")
	check(not Match("WTCG", "same_game", project) and Match("WTCG", "any_game"), "other games appear only in Any Game")
	check(not Match("App", "any_game") and not Match("BSAp", "any_game"), "Battle.net desktop and mobile app stay out of Any Game")

	local mappings = { a = "tag:a", b = "tag:b" }
	local groups = { ["tag:a"] = {}, ["tag:b"] = {} }
	local tags = { { id = "b" }, { id = "a" } }
	local matched, prioritized = {}, {}
	list:AppendDynamicTagGroups(tags, mappings, groups, {}, matched, false)
	list:AppendDynamicTagGroups(tags, mappings, groups, {}, prioritized, true)
	equal(table.concat(matched, ","), "tag:b,tag:a", "multiple matches follow the supplied tag order")
	equal(table.concat(prioritized, ","), "tag:b", "the first matching group wins when prioritized")
end

do
	local context = setup({}, { modern = true })
	local list, env, BFL = context.list, context.env, context.BFL
	local groupId = "tag:test"
	local first, second = { name = "First" }, { name = "Second" }
	local header = { buttonType = 2, groupId = groupId, collapsed = true, count = 2 }
	local nextHeader = { buttonType = 2, groupId = "tag:next" }
	local createProvider = env.CreateDataProvider
	env.CreateDataProvider = function()
		local provider = createProvider()
		function provider:Enumerate() return ipairs(self.rows) end
		return provider
	end
	local provider = env.CreateDataProvider()
	provider:Insert(header)
	provider:Insert(nextHeader)
	list.scrollBox:SetDataProvider(provider)
	list.groupedFriends = { [groupId] = { first, second } }
	env.BetterFriendlistDB.groupStates = { [groupId] = true }
	BFL.SettingsVersion = 5
	BFL.ForceRefreshFriendsList = function() error("Toggling a tag group must not reload friends") end
	local function Toggle()
		list:ToggleGroup(groupId)
		return context.rows()
	end
	local rows = Toggle()
	equal(#rows, 4, "Expanding inserts only the displayed members")
	equal(rows[2].friend, first, "Expanding preserves the filtered sort order")
	equal(rows[3].friend, second, "The second filtered friend follows the first")
	equal(rows[4], nextHeader, "Expanding preserves the next group")
	equal(header.collapsed, false, "Expanding updates the header")
	rows = Toggle()
	equal(#rows, 2, "Collapsing removes the tag group's rows")
	equal(rows[2], nextHeader, "Collapsing leaves the next group untouched")
	equal(env.BetterFriendlistDB.groupStates[groupId], true, "The collapsed state persists")
	equal(#Toggle(), 4, "Repeated toggles keep the member cache usable")
	equal(BFL.SettingsVersion, 5, "A display-only toggle does not invalidate settings")
	list.scrollBox = nil
	local rendered = false
	list.RenderDisplay = function(self)
		check(self.lastBuildSignature == nil, "The fallback invalidates the display cache")
		rendered = true
	end
	list:ToggleGroup(groupId)
	check(rendered, "The fallback redraws without reloading friends")
end

-- Dynamic tag groups classify presence independently from the list filter.
for _,project in ipairs({1,18,2,5,11,14,19}) do
	local context=setup({})
	context.env.WOW_PROJECT_ID=project
	local list=context.list
	local function friend(client,id,online)
		return {type="bnet",connected=online~=false,gameAccountInfo={clientProgram=client,wowProjectID=id,isOnline=online~=false}}
	end
	local mode="same_flavor_online"
	check(list:PassesDynamicTagGroupFilter(friend("WoW",project),mode),"same flavor qualifies on each supported project")
	check(not list:PassesDynamicTagGroupFilter(friend("WoW",project+100),mode),"another flavor goes to the default group")
	check(not list:PassesDynamicTagGroupFilter(friend("WoW",nil),mode),"missing flavor metadata is not guessed")
	check(not list:PassesDynamicTagGroupFilter(friend("WoW",project,false),mode),"offline same-flavor friends do not qualify")
	check(list:PassesDynamicTagGroupFilter({type="wow",connected=true},mode),"online local WoW friends use the current flavor")
	check(not list:PassesDynamicTagGroupFilter({type="wow",connected=false},mode),"offline local friends fall back")
	for _,client in ipairs({"App","BSAp","CLNT"}) do
		local app=friend(client)
		check(list:PassesDynamicTagGroupFilter(app,mode),"online app-only contacts qualify")
		app.gameAccounts={{clientProgram="WTCG",isOnline=true}}
		check(not list:PassesDynamicTagGroupFilter(app,mode),"a parallel app session does not admit another game")
		app.gameAccounts[2]={clientProgram="WoW",wowProjectID=project,isOnline=true}
		check(list:PassesDynamicTagGroupFilter(app,mode),"an additional online matching WoW account qualifies")
	end
	check(not list:PassesDynamicTagGroupFilter(friend("WTCG"),mode),"other online games do not qualify")
	check(list:PassesDynamicTagGroupFilter(friend("WTCG"),"all"),"default preserves all online games")
	check(list:PassesDynamicTagGroupFilter(friend("WoW",project,false),"all"),"default preserves offline contacts")
	local hidden=friend("App");hidden.gameAccounts=protectedAccount
	check(not list:PassesDynamicTagGroupFilter(hidden,mode),"restricted account lists cannot prove app-only presence")
	hidden=friend("WoW",project);hidden.gameAccountInfo.wowProjectID=protectedAccount
	check(not list:PassesDynamicTagGroupFilter(hidden,mode),"secret project IDs are never compared")
end

-- Smart groups use the same presentation path on Classic and ScrollBox,
-- without writing friend assignments or requiring Settings to be loaded.
for _, modern in ipairs({ false, true }) do
	local context = setup({}, { modern = modern })
	local BFL, list, saved = context.BFL, context.list, context.env.BetterFriendlistDB
	context.execute(read("Modules/Groups.lua"), "production Smart Group ordering")
	local db, groups, registry = BFL.modules.DB, BFL.Groups, BFL:GetModule("FilterSortRegistry")
	local manual = { id = "manual", name = "Raid team", order = 50 }
	groups.groups = { manual = manual, nogroup = { id = "nogroup", name = "Others", builtin = true } }
	saved.enableBetaFeatures, saved.groupStates, saved.customGroups = true, {}, { manual = manual }
	saved.groupHeaderBackgrounds = {}
	local onlineID, favoriteID = "smart:custom_filter_7", "smart:custom_filter_8"
	local order = { onlineID, "manual", favoriteID, "nogroup" }
	saved.groupOrder = order
	db:Set("groupOrder", order)
	db:Set("groupHeaderBackgrounds", saved.groupHeaderBackgrounds)
	db.SetGroupState = function(_, id, flag) saved.groupStates[id] = flag end
	local assignments = { "manual" }
	db.GetFriendGroups = function(_, uid) return uid == "bnet_A" and assignments or {} end
	local function rule(id, name, field)
		return { id = id, name = name, smartGroup = true, ast = { type = "group", op = "AND",
			children = { {type = "condition", field = field, op = "is", value = true} } } }
	end
	local online = rule("custom_filter_7", "Available", "online")
	local favorite = rule("custom_filter_8", "Regulars", "favorite")
	saved.customQuickFilters = { [online.id] = online, [favorite.id] = favorite }
	saved.quickFilterVisibility = { [online.id] = false }
	registry:NormalizeDB()
	local function friend(id, connected, starred)
		return { type = "bnet", uid = "bnet_" .. id, battleTag = id, accountName = id, connected = connected,
			isFavorite = starred, gameAccountInfo = { clientProgram = "WoW", wowProjectID = 18, isOnline = connected } }
	end
	local a, b, c = friend("A", true, true), friend("B", true, false), friend("C", false, false)
	list.friendsList = { a, b, c }
	function BFL:ForceRefreshFriendsList()
		list.lastBuildSignature = nil
		list:RenderDisplay(true)
	end
	if list.scrollBox then list.scrollBox.ForEachFrame = function() end end -- no visible widgets in this fixture
	local checks, evaluate = 0, registry.EvaluateSmartGroup
	registry.EvaluateSmartGroup = function(self, ...)
		checks = checks + 1
		return evaluate(self, ...)
	end
	local function header(id)
		for _, row in ipairs(context.rows()) do
			if row.groupId == id and not row.friend then return row end
		end
	end
	local function render()
		BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
		list:RenderDisplay(true)
	end
	render()
	equal(checks, 6, "each enabled rule runs once per record")
	list:RenderDisplay(true)
	equal(checks, 6, "cached rendering does not evaluate smart filters again")
	check(not groups:Get(onlineID) and not groups:GetAll()[onlineID], "smart groups cannot be assigned or used as manual drop targets")
	equal(header(onlineID).smartFilterId, online.id, "menu-hidden source remains linked")
	equal(header(onlineID).totalCount, 2, "smart group total")
	equal(header(onlineID).onlineCount, 2, "smart group online count")
	equal(#list:GetFriendsForGroup("manual"), 1, "keeps manual placement")
	equal(#list:GetFriendsForGroup(favoriteID), 1, "one friend may match multiple independent smart groups")
	equal(list:GetFriendsForGroup("nogroup")[1], c, "only non-matches reach the fallback")
	local function menu(button)
		local items
		BFL.OpenSimpleContextMenu = function(_, _, choices) items = choices end
		list:UpdateGroupHeaderButton(button, header(onlineID))
		button:OnClick("RightButton")
		return assert(items)
	end
	local opened
	local fake = { dropHighlight = {}, SetScript = function(self, key, fn) self[key] = fn end,
		RegisterForClicks = function() end, Show = function() end }
	BFL.modules.Settings = { LoadReview = function() return true end, OpenSmartGroupFilter = function(_, id) opened = id end }
	local actions = menu(fake)
	for _, action in ipairs(actions) do
		if action.text == BFL.L.QF_SMART_EDIT then action.func() end
	end
	equal(opened, online.id, "smart header opens the owning QuickFilter by stable ID")
	fake:OnClick("LeftButton")
	check(header(onlineID).collapsed and saved.groupStates[onlineID], "smart collapse survives redraw")
	fake:OnClick("LeftButton")
	check(not header(onlineID).collapsed, "smart expansion works")
	for _, action in ipairs(actions) do
		if action.text == BFL.L.MENU_COLLAPSE_ALL then action.func() end
	end
	check(saved.groupStates[onlineID] and saved.groupStates[favoriteID] and manual.collapsed, "collapse-all includes smart groups")
	list.settingsCache.accordionGroups = true
	list:ToggleGroup(onlineID)
	list:ToggleGroup(favoriteID)
	check(header(onlineID).collapsed and not header(favoriteID).collapsed, "accordion switches between smart groups")
	list:ToggleGroup("manual")
	check(header(favoriteID).collapsed and not manual.collapsed, "accordion can switch back to a normal group")
	list.settingsCache.accordionGroups = false
	for _, action in ipairs(actions) do
		if action.text == BFL.L.MENU_EXPAND_ALL then action.func() end
	end
	check(not header(onlineID).collapsed and not header(favoriteID).collapsed, "expand-all restores smart groups")
	db:Set("highestGroupOnly", true)
	render()
	check(#list:GetFriendsForGroup(onlineID) == 2 and #list:GetFriendsForGroup("manual") == 0
		and not header(favoriteID), "highest-only uses the shared order and hides empty smart groups")
	db:Set("groupOrder", { "manual", onlineID, favoriteID, "nogroup" })
	render()
	check(list:GetFriendsForGroup("manual")[1] == a and list:GetFriendsForGroup(onlineID)[1] == b,
		"moving a manual group ahead of a smart one changes only effective placement")
	db:Set("highestGroupOnly", false)
	list.filterMode = "offline"
	render()
	check(not header(onlineID) and list:GetFriendsForGroup("nogroup")[1] == c, "global filters still intersect smart groups")
	list.filterMode = "all"
	a.connected, b.connected = false, false
	render()
	check(not header(onlineID) and #list:GetFriendsForGroup("nogroup") == 2, "logout removes empty groups and restores fallback")
	a.connected = true
	render()
	check(header(onlineID) and header(onlineID).count == 1, "login restores the matching group")
	local baseline = checks
	saved.enableBetaFeatures = false
	render()
	check(not header(onlineID) and checks == baseline and #assignments == 1 and assignments[1] == "manual",
		"beta opt-out has no smart evaluation or stored assignment side effects")
	saved.enableBetaFeatures = true
	render()
	check(header(onlineID) ~= nil, "re-enabling beta restores saved groups")
	context.execute(read("BetterFriendlist_Settings/Modules/FilterSortEditor.lua"), "Smart group editor")
	saved.groupHeaderBackgrounds[onlineID] = { r = 0, g = 1, b = 0 }
	local defaults = groups:GetDisplayGroups()[onlineID]
	for _, field in ipairs({ "color", "countColor", "arrowColor" }) do
		local color = defaults[field]
		check(color.r == 1 and color.g == 0.82 and color.b == 0 and color.a == 1,
			"Smart Group defaults to gold for " .. field)
	end
	saved.groupColors = { [onlineID] = { r = 0.25 }, [favoriteID] = { r = 1, g = 1, b = 1, a = 1 } }
	saved.groupCountColors = { [onlineID] = { r = 0.5 } }
	saved.groupArrowColors = { [onlineID] = { r = 0, a = 0 } }
	saved.groupStates[onlineID] = true
	local edited = { ast = saved.customQuickFilters[online.id].ast, name = "Renamed", smartGroup = true, visible = false }
	equal(registry:SaveQuickFilterDraft(online.id, edited), online.id, "edit keeps the same id")
	render()
	check(header(onlineID).name == "Renamed" and header(onlineID).collapsed, "rename retains collapse and order")
	local style = groups:GetHeaderStyle(onlineID)
	check(style.color.r == 0.25 and style.countColor.r == 0.5 and style.arrowColor.a == 0
		and groups:GetDisplayGroups()[favoriteID].countColor.g == 0.82, "rename retains independent smart header colors")
	edited.smartGroup = false
	registry:SaveQuickFilterDraft(online.id, edited)
	render()
	check(not header(onlineID) and saved.groupStates[onlineID] and saved.groupOrder[1] == onlineID,
		"temporary disable preserves preferences and the filter")
	check(registry:DeleteCustomQuickFilter(online.id), "remove the hidden filter")
	check(not saved.groupColors[onlineID] and not saved.groupCountColors[onlineID]
		and not saved.groupArrowColors[onlineID] and groups:GetHeaderStyle(favoriteID).color.b == 1,
		"deleting a filter clears only its Smart Group colors")
	check(saved.groupStates[onlineID] == nil and not saved.groupHeaderBackgrounds[onlineID] and saved.groupOrder[1] == "manual"
		and saved.groupOrder[2] == favoriteID, "deleting an owner removes only its display state")
	context.env.GetServerTime = function() return 1700000000 end
	c.lastOnlineTime=1700000000-45*86400
	b.connected = true
	local away = rule("custom_filter_9","Offline 30-90","online")
	away.ast.children[1].value=false
	away.ast.children[2]={type="condition",field="lastOnline",op="between",value={30,90}}
	saved.customQuickFilters[away.id]=away
	saved.quickFilterVisibility[away.id]=true
	registry:NormalizeDB()
	registry:InvalidateCaches()
	local id = "smart:" .. away.id
	for _, hide in ipairs({ false, true }) do
		db:Set("hideEmptyGroups",hide)
		for _, mode in ipairs({ "all", away.id, "offline" }) do
			list:UpdateSettingsCache()
			list.filterMode = mode
			render()
			check(registry:EvaluateQuickFilter(away.id, c), "45-day contact failed the 30–90 day rule")
			check(header(id) and header(id).count == 1, "An explicit offline smart group must remain visible")
			local displayed
			for _, row in ipairs(context.rows()) do
				if row.friend == c and row.groupId == id then displayed = true end
			end
			check(displayed, "45-day match was silently hidden")
		end
	end
	saved.customQuickFilters[away.id] = nil
	registry:InvalidateCaches()
	list.filterMode = "all"
	list.searchText = "C"
	local matches = list.PassesFilters
	list.PassesFilters = function(_, friend) return friend == c end
	render()
	local notice = context.rows()[1]
	check(notice.hiddenCount == 1, "Only eligible hidden matches should be counted")
	list:ShowOfflineMatchesOnce()
	check(header("nogroup") and list.settingsCache.hideEmptyGroups, "One-time reveal changed the saved group preference")
	list.searchText = "C2"
	render()
	check(context.rows()[1].hiddenCount == 1, "One-time reveal leaked into a different search")
	list.PassesFilters = matches
end

for _,modern in ipairs({false,true}) do
	local context=setup({}, {modern=modern})
	local list,BFL=context.list,context.BFL
	context.execute(read("Modules/Groups.lua"), "Modules/Groups.lua")
	local groups, db = BFL.Groups, BFL.modules.DB
	local normalGroup = { id = "nogroup", name = "Friends", builtin = true }
	groups.groups = { nogroup = normalGroup }
	local preference={enableDynamicTagGroups=true,dynamicTagGroupFilter="all"}
	local definitions={{id="custom:a",name="A",order=1},{id="custom:b",name="B",order=2}}
	BFL.modules.FriendTags={
		IsEnabled=function()return true end,
		GetSetting=function(_,key,fallback)if preference[key]~=nil then return preference[key] end;return fallback end,
		GetAllTagDefinitions=function()return definitions end,
		GetTagSections=function()return {} end,
		GetChipProfile=function(_,tag)return {visible=true,order=tag.order} end,
		ShouldIncludeTagOnSurface=function()return true end,
		CanDisplayTags=function(_,surface)return surface=="group" end,
		GetChipLabel=function(_,tag)return tag.name end,
		GetTagsForFriend=function()return definitions end,
	}
	local tagSource = read("Modules/FriendTags.lua")
	local first = assert(tagSource:find("function FriendTags:GetDynamicGroups(", 1, true))
	local last = assert(tagSource:find("function FriendTags:GetTagIdsForFriend(", first, true))
	context.env.FriendTags = BFL.modules.FriendTags
	context.execute("local EMPTY_TABLE = {}; local function T(_, fallback) return fallback end\n" .. tagSource:sub(first, last - 1), "dynamic tag groups")
	local function record(id,client,project,online)
		return {uid="bnet_"..id,type="bnet",battleTag=id,accountName=id,connected=online,
			gameAccountInfo={clientProgram=client,wowProjectID=project,isOnline=online}}
	end
	list.friendsList={record("Same","WoW",18,true),record("Other","WoW",1,true),record("App","App",nil,true),
		record("Game","WTCG",nil,true),record("Offline","WoW",18,false)}
	local function render()
		BFL.SettingsVersion=(BFL.SettingsVersion or 0)+1
		list:RenderDisplay(true)
	end
	render()
	equal(#list:GetFriendsForGroup("tag:custom:a"),5,"default keeps all tagged friends")
	preference.dynamicTagGroupFilter="same_flavor_online";render()
	equal(#list:GetFriendsForGroup("tag:custom:a"),2,"restricted tag groups contain only matching WoW and app contacts")
	equal(#list:GetFriendsForGroup("tag:custom:b"),2,"multiple matching tags remain available")
	equal(#list:GetFriendsForGroup("nogroup"),3,"other flavors, games and offline contacts remain reachable in Friends")
	for _,row in ipairs(context.rows()) do
		if row.groupId=="tag:custom:a" and not row.friend then
			equal(row.totalCount,2,"tag totals follow the grouping rule")
			equal(row.onlineCount,2,"tag online totals follow the same rule")
			check(row.onlineOnly, "the restricted tag membership supplies a single total")
			list.settingsCache.headerCountFormat = "online"
			equal(list:FormatGroupHeaderCount(row), 2, "an online-only group shows one count")
			list.settingsCache.headerCountFormat = "both"
			equal(list:FormatGroupHeaderCount(row), 2, "an unfiltered online-only group omits the repeated count")
			equal(list:FormatGroupHeaderCount({ count = 1, onlineCount = 2, totalCount = 2, onlineOnly = true }),
				"1/2", "an active filter keeps the distinct match count")
			equal(list:FormatGroupHeaderCount({ count = 1, onlineCount = 1, totalCount = 2, onlineOnly = true }),
				"1 / 1 / 2", "an actual difference in online and total counts remains visible")
			equal(list:FormatGroupHeaderCount({ count = 2, onlineCount = 2, totalCount = 2 }),
				"2 / 2 / 2", "a mixed-membership group honors its selected format even if everyone is online")
			list.settingsCache.headerCountFormat = "visible"
		end
	end
	list.groupedFriends,list.cachedGroupedFriends=nil,nil
	equal(#list:GetFriendsForGroup("tag:custom:a"),2,"uncached group expansion uses the same eligibility rule")
	equal(#list:GetFriendsForGroup("nogroup"),3,"uncached Friends membership matches rendered membership")
	list.friendsList[2].gameAccountInfo.wowProjectID=18;render()
	equal(#list:GetFriendsForGroup("tag:custom:a"),3,"changing flavor moves a friend back into tag groups")
	list.friendsList[1].connected=false;render()
	equal(#list:GetFriendsForGroup("nogroup"),3,"going offline moves the friend into Friends")
	preference.dynamicTagGroupFilter="all";render()
	equal(#list:GetFriendsForGroup("tag:custom:a"),5,"turning the option off restores all assignments")

	local states, refreshes = {}, 0
	context.env.BetterFriendlistDB.groupStates = states
	BFL.modules.DB.SetGroupState = function(_, id, collapsed) states[id] = collapsed end
	local renderDisplay = list.RenderDisplay
	list.RenderDisplay = function(self, ...)
		refreshes = refreshes + 1
		return renderDisplay(self, ...)
	end
	list.GetInvitableCount = function() return 0 end
	local function ClickGroupMenu(group, label)
		local button = {
			dropHighlight = {},
			SetScript = function(self, script, callback) self[script] = callback end,
			RegisterForClicks = function() end,
			Show = function() end,
		}
		local menu
		BFL.OpenSimpleContextMenu = function(_, _, items)
			menu = type(items) == "function" and items() or items
		end
		group.groupId, group.count = group.id, 0
		list:UpdateGroupHeaderButton(button, group)
		button:OnClick("RightButton")
		for _, item in ipairs(assert(menu)) do
			if item.text == label then
				item.func()
				return
			end
		end
		error("Missing group menu action: " .. label)
	end
	local tagGroupId = "tag:custom:a"
	ClickGroupMenu(normalGroup, BFL.L.MENU_COLLAPSE_ALL)
	equal(refreshes, 1, "Collapse All redraws once for all group types")
	check(normalGroup.collapsed and states.nogroup and states[tagGroupId] and states["tag:custom:b"],
		"Collapse All persists ordinary and dynamic group state")
	local function CountTagGroupRows()
		local count = 0
		for _, row in ipairs(context.rows()) do
			if row.groupId == tagGroupId and row.friend then count = count + 1 end
		end
		return count
	end
	equal(CountTagGroupRows(), 0, "Collapsed tag group hides friend rows")
	local tagGroups = BFL.modules.FriendTags:GetDynamicGroups()
	local tagGroup = tagGroups[1]
	ClickGroupMenu(tagGroup, BFL.L.MENU_EXPAND_ALL)
	equal(refreshes, 2, "Expand All from a tag header redraws once")
	check(normalGroup.collapsed == false and states.nogroup == false and states[tagGroupId] == false
		and states["tag:custom:b"] == false, "Expand All opens ordinary and dynamic groups")
	equal(CountTagGroupRows(), 5, "Expanded tag group shows its friends again")

	preference.enableDynamicTagGroups=false;render()
	equal(#list:GetFriendsForGroup("nogroup"),5,"disabling dynamic groups restores ordinary grouping")
	ClickGroupMenu(normalGroup, BFL.L.MENU_COLLAPSE_ALL)
	check(normalGroup.collapsed and states[tagGroupId] == false, "Disabled dynamic groups keep their saved state")

	-- Both settings must redraw an existing header even when its members stay the same.
	list.friendsList = { record("Same", "WoW", 18, true), record("App", "App", nil, true) }
	list.settingsCache.headerCountFormat = "online"
	preference.enableDynamicTagGroups = true
	for _, id in ipairs({ "tag:custom:a", "tag:custom:b" }) do states[id] = true end
	render()
	local provider = modern and list.scrollBox:GetDataProvider()
	local function GetTagHeader()
		for _, data in ipairs(context.rows()) do
			if data.groupId == tagGroupId and not data.friend then return data end
		end
	end
	local header = assert(GetTagHeader())
	equal(list:FormatGroupHeaderCount(header), "2/2", "All-members mode uses both counts with unchanged online members")
	local refreshed
	if provider then
		function provider:GetSize() return #self.rows end
		function list.scrollBox:ForEachFrame(visit)
			for _, data in ipairs(provider.rows) do
				if data == header then visit({}, data) end
			end
		end
	end
	local updateHeader = list.UpdateGroupHeaderButton
	function list:UpdateGroupHeaderButton(_, data)
		refreshed = self:FormatGroupHeaderCount(data)
	end
	preference.dynamicTagGroupFilter = "same_flavor_online"
	render()
	equal(list:FormatGroupHeaderCount(assert(GetTagHeader())), 2, "Online mode updates the count on the next render")
	if provider then
		equal(list.scrollBox:GetDataProvider(), provider, "unchanged membership reuses the ScrollBox provider")
		equal(refreshed, 2, "the existing header receives a redraw with the new count")
	end
	preference.dynamicTagGroupFilter = "all"
	render()
	equal(list:FormatGroupHeaderCount(assert(GetTagHeader())), "2/2", "switching back restores the two-count format")
	if provider then equal(refreshed, "2/2", "the reused header redraws on both transitions") end
	list.UpdateGroupHeaderButton = updateHeader
	list.settingsCache.headerCountFormat = "visible"

	-- The Ruleset resolver uses the same readable Forever account data as search.
	local pve, pvp, rp, rppvp = "ruleset:PVE", "ruleset:PVP", "ruleset:RP", "ruleset:RPPVP"
	local custom = { id = "custom", name = "Custom", order = 50 }
	groups.groups.custom = custom
	groups.groups.favorites = { id = "favorites", name = "Favorites", builtin = true, order = 1 }
	for _, id in ipairs({ pve, pvp, rp, rppvp }) do
		groups.groups[id] = { id = id, name = id, builtin = true, ruleset = id:sub(9), order = 899 }
	end
	groups.groups[pvp].name = "PvP"
	check(groups:ValidateGroupName("PvP"), "a Ruleset name remains available for a custom group")
	custom.name = "PvP"
	equal(groups:GetGroupIdByName("PvP"), custom.id, "note migration resolves the custom PvP group")
	check(groups:ValidateGroupName("PvP", pvp), "a Ruleset can keep its own default name")
	db.GetFriendGroups = function() return { custom.id, custom.id } end
	db:Set("enableRulesetGroups", true)
	preference.enableDynamicTagGroups = true
	local active = record("Multiple", "WoW", 18, true)
	active.gameAccountInfo.realmName = "Normal"
	active.isFavorite = true
	active.gameAccounts = {
		{ clientProgram = "WoW", wowProjectID = 18, isOnline = true, realmName = "PvP" },
		{ clientProgram = "WoW", wowProjectID = 18, isOnline = true, realmName = "PvP" },
		{ clientProgram = "WoW", wowProjectID = 18, isOnline = false, realmName = "RP-PvP" },
		protectedAccount,
	}
	list.friendsList = { active }
	render()
	equal(#list:GetFriendsForGroup(pve), 1, "primary online ruleset is displayed")
	equal(#list:GetFriendsForGroup(pvp), 1, "additional online ruleset is deduplicated")
	equal(#list:GetFriendsForGroup(rppvp), 0, "offline or restricted accounts do not create rows")
	equal(#list:GetFriendsForGroup(custom.id), 1, "duplicate saved group assignments produce one row per group")
	check(groups:GetDisplayGroups()[rp], "an empty ruleset is visible in Settings")
	for _, row in ipairs(context.rows()) do
		check(row.groupId ~= rp and row.groupId ~= rppvp, "empty rulesets have no roster headers")
	end

	definitions[1], definitions[2] = definitions[2], definitions[1]
	db:Set("groupOrder", { pvp, "tag:custom:b", "favorites", custom.id, pve, "nogroup" })
	db:Set("highestGroupOnly", true)
	preference.prioritizeDynamicTagGroups = true
	render()
	equal(#list:GetFriendsForGroup(pvp), 1, "the highest matching ruleset wins over tags and favorites")
	equal(#list:GetFriendsForGroup(tagGroupId), 0, "global priority suppresses lower tags")
	equal(#list:GetFriendsForGroup(custom.id), 0, "global priority suppresses lower custom groups")
	list.groupedFriends, list.cachedGroupedFriends = nil, nil
	equal(#list:GetFriendsForGroup(pvp), 1, "uncached membership uses global group priority")

	db:Set("enableRulesetGroups", false)
	render()
	equal(#list:GetFriendsForGroup("tag:custom:b"), 1, "disabled rulesets yield to the next enabled group")
	equal(#list:GetFriendsForGroup(tagGroupId), 0, "the shared priority respects the tag editor within the section")
	local order = groups:GetDisplayOrder(groups:GetDisplayGroups())
	groups:SaveDisplayOrder(order)
	equal(db:Get("groupOrder")[1], pvp, "saving while rulesets are disabled preserves their place")
	db:Set("enableRulesetGroups", true)
	render()
	equal(#list:GetFriendsForGroup(pvp), 1, "re-enabled rulesets regain their place")
	db:Set("highestGroupOnly", false)
	render()
	equal(#list:GetFriendsForGroup(custom.id), 1, "disabling priority restores custom membership")
	equal(#list:GetFriendsForGroup("tag:custom:b"), 1, "tag-only priority follows central order")
	equal(#list:GetFriendsForGroup(tagGroupId), 0, "tag-only priority still limits tag rows")
	active.connected = false
	render()
	equal(#list:GetFriendsForGroup(pve), 0, "logout removes the primary ruleset")
	equal(#list:GetFriendsForGroup(pvp), 0, "logout removes secondary rulesets")

	-- Initialize the real built-in catalog for Retail and then for Classic.
	BFL.IsForever = false
	context.env.WOW_PROJECT_ID = 1
	context.env.CopyTable = function(source)
		local copy = {}
		for key, value in pairs(source) do copy[key] = value end
		return copy
	end
	db.GetCustomGroups = function() return {} end
	db.GetGroupState = function() return nil end
	local function SkipMigration() end
	groups.MigrateFriendAssignments = SkipMigration
	groups.RunSmartMigration = SkipMigration
	groups.RunColorSnapshotMigration = SkipMigration
	db:Set("enableRulesetGroups", false)
	groups:Initialize()
	check(not groups:GetDisplayGroups()[pve], "Retail ruleset groups are opt-in")
	local retail = record("Retail", "WoW", 1, true)
	retail.gameAccountInfo.richPresence = "永恆 - PvP - 辛特蘭"
	active.connected = true
	active.gameAccountInfo.realmName = ""
	active.gameAccountInfo.richPresence = "永恆 - 普通 - 辛特蘭"
	active.gameAccounts[1].realmName = ""
	active.gameAccounts[1].richPresence = "无限 - PvP - 辛特兰"
	active.gameAccounts[2].ruleSetDisplayName = "Hardcore"
	list.friendsList = { active, retail }
	db:Set("enableRulesetGroups", true)
	render()
	equal(list:GetFriendsForGroup(pve)[1], active, "Retail groups the primary localized Forever ruleset")
	equal(#list:GetFriendsForGroup(pvp), 1, "Retail deduplicates online accounts and excludes stale status on Retail accounts")
	equal(list:GetFriendsForGroup(pvp)[1], active, "Retail groups the secondary localized Forever ruleset")
	equal(list:GetFriendsForGroup("ruleset:HARDCORE")[1], active, "Retail groups a second character with a current Hardcore label")
	check(groups:GetDisplayGroups()[rp], "Retail can configure an empty ruleset group")
	db:Set("enableRulesetGroups", false)
	render()
	equal(#list:GetFriendsForGroup(pvp), 0, "Disabling ruleset groups in Retail removes them from the roster")
	BFL.IsMainline, BFL.IsRetail, BFL.IsClassic, context.env.WOW_PROJECT_ID = false, false, true, 2
	db:Set("enableRulesetGroups", true)
	groups:Initialize()
	check(not groups:GetDisplayGroups()[pve], "Classic ignores a saved Retail ruleset setting")
	check(not groups:GetDisplayGroups()["ruleset:HARDCORE"], "Classic does not add a Forever Hardcore group")
end
do
	local context = setup({})
	local list = context.list
	list.settingsSample = true
	list.settingsCache.headerCountFormat = "online"
	local function Nothing() end
	local function FontString()
		return {
			GetFont = function() return "TestFont", 12, "" end,
			GetFontObject = Nothing, SetFont = Nothing, SetTextColor = Nothing,
			GetShadowOffset = function() return 0, 0 end,
			GetShadowColor = function() return 0, 0, 0, 1 end,
			SetShadowOffset = Nothing, SetShadowColor = Nothing, Show = Nothing,
			ClearAllPoints = Nothing, SetPoint = Nothing, SetWidth = Nothing, SetJustifyH = Nothing,
			SetText = function(self, text) self.text = text end,
			GetStringWidth = function(self) return #self.text * 7 end,
		}
	end
	local width, frameLevel = 0, 5
	local button = {
		HeaderText = FontString(), CountText = FontString(), dropHighlight = {}, Show = Nothing,
		GetWidth = function() return width end, IsVisible = function() return true end,
		GetFrameLevel = function() return frameLevel end,
	}
	local overlays = 0
	context.env.CreateFrame = function(frameType, _, parent)
		equal(frameType, "Frame", "The icon overlay has no button behavior")
		equal(parent, button, "The overlay follows the recycled group header")
		overlays = overlays + 1
		return {
			SetAllPoints = function(self, target) self.target = target end,
			GetFrameLevel = function(self) return self.level end,
			SetFrameLevel = function(self, level) self.level = level end,
			CreateTexture = function(self, _, layer)
				return {
					parent = self, layer = layer,
					SetTexCoord = Nothing, SetSize = Nothing, ClearAllPoints = Nothing,
					SetPoint = function(icon, _, relativeTo) icon.relativeTo = relativeTo end,
					SetTexture = function(icon, path) icon.texture = path end,
					Show = function(icon) icon.shown = true end, Hide = function(icon) icon.shown = false end,
				}
			end,
		}
	end
	local row = { groupId = "ruleset:PVP", ruleset = "PVP", name = "PvP", count = 2,
		onlineCount = 2, totalCount = 2, onlineOnly = true }
	list:UpdateGroupHeaderButton(button, row)
	check(button._deferredHeaderUpdate, "ruleset header waits for ScrollBox width on the initial paint")
	width = 320
	context.timers[#context.timers].callback()
	equal(button.CountText.text, "(2)", "the ruleset count remains compact after the deferred paint")
	check(button.RulesetHeaderIcon and button.RulesetHeaderIcon.shown and button.RulesetHeaderIcon.texture,
		"the ruleset icon is visible once the header has a width")
	local icon, overlay = button.RulesetHeaderIcon, button.RulesetHeaderIconOverlay
	equal(icon.parent, overlay, "The ruleset icon is drawn outside the header's chrome")
	equal(icon.layer, "OVERLAY", "The icon uses the overlay draw layer")
	equal(overlay.level, frameLevel + 2, "The overlay is above the Dark row backdrop")
	equal(overlay.target, button, "The overlay spans the group header")
	equal(icon.relativeTo, button, "The icon is still anchored to the group text layout")
	check(overlay.BFL_SkipSkin and overlay.BFL_DarkManagedSubtree, "The icon overlay owns its artwork")
	list:UpdateGroupHeaderButton(button, { groupId = "custom", name = "Custom", count = 2, onlineCount = 2, totalCount = 2 })
	check(not icon.shown, "recycling the button for a custom group hides its ruleset icon")
	frameLevel = frameLevel + 3
	list:UpdateGroupHeaderButton(button, row)
	equal(overlays, 1, "Recycling the header reuses the same overlay")
	equal(overlay.level, frameLevel + 2, "The overlay follows frame-level changes on recycling")
	check(icon.shown, "Recycling the button back to a ruleset shows the existing icon")
end
do
	local context=setup({})
	local reviewSource=read("BetterFriendlist_Settings/Modules/LegacySettingsReview.lua")
	local first=assert(reviewSource:find("local function BuildTagGroupComparison",1,true))
	local last=assert(reviewSource:find("function Review:RenderComparisonLane",first,true))
	local env=setmetatable({Text=function(key)return key end},{__index=_G})
	local compare=assert(load(reviewSource:sub(first,last-1).."\nreturn BuildTagGroupComparison","@tag grouping comparison","t",env))()
	local tags={CreateSettingsTagExamples=function()return {{id="a",name="A"},{id="b",name="B"}} end}
	local entry={friend={type="bnet",connected=false,uid="example"}}
	local options={enableDynamicTagGroups=true,dynamicTagGroupFilter="same_flavor_online"}
	local result=compare(context.list,entry,tags,options)
	equal(result[1].groupId,"nogroup","filtered comparison shows the default group")
	equal(result[1].onlineCount,0,"offline comparison never counts a contact as online")
	options.dynamicTagGroupFilter="all"
	result=compare(context.list,entry,tags,options)
	equal(#result,2,"All Contacts comparison preserves both matching tags")
	equal(result[1].onlineCount,0,"unfiltered comparison has correct offline totals")
end
do
	for _, modern in ipairs({ false, true }) do
		local context = setup({}, { classic = not modern, modern = modern })
		local list, env, bfl = context.list, context.env, context.BFL
		local db = bfl:GetModule("DB")
		local inviteCount = 0
		env.BNGetNumFriendInvites = function() return inviteCount end
		env.RegionalUniqueNamesEnabled = function() return false end
		env.UnitFullName = function() return "Liora" end
		local function SelfEntry()
			local found
			for _, entry in ipairs(context.rows()) do
				if entry.buttonType == 7 then
					check(not found and not entry.friend and not entry.uid and not entry.groupId, "One passive provider entry")
					found = entry
				end
			end
			return found
		end
		if modern then
			list.scrollBox.ForEachFrame = function() end
			list.scrollBox.IsVisible = function() return true end
		end
		list:RenderDisplayRows(false, false, false)
		check(not SelfEntry(), "Self row is off by default")
		db:Set("showSelfInFriendsList", true)
		list:RenderDisplayRows(false, false, false)
		local selfEntry = assert(SelfEntry(), "self row missing from an empty roster")
		equal(context.rows()[1], selfEntry, "Self precedes groups")
		equal(#list.friendsList, 0, "Self does not add a roster record")
		check(not list:GetGamepadRowKind(selfEntry), "Gamepad skips the self entry")
		env.UnitLevel = function() return 42 end
		env.UnitClass = function() return "Mage", "MAGE", 8 end
		env.GetRealZoneText = function() return "Stormwind" end
		list.nameMeasure = {
			SetFont = function() return true end, SetWidth = function() end,
			SetHeight = function() end, SetText = function() end, GetHeight = function() return 14 end,
		}
		local function Font()
			return { SetText = function(self, value) self.text = value end, SetJustifyH = function() end }
		end
		local function Widget()
			return {
				Hide = function(self) self.shown = false end, Show = function(self) self.shown = true end,
				ClearAllPoints = function() end,
				SetPoint = function(self, point, _, _, _, y) if point == "TOPLEFT" then self.y = y end end,
				SetHeight = function(self, height) self.height = height end, GetHeight = function(self) return self.height or 80 end,
				GetWidth = function() return 180 end,
				SetAllPoints = function(self, owner) self.owner = owner end,
				SetScript = function() end, EnableMouse = function(self, value) self.mouse = value end,
			}
		end
		local row = Widget()
		local child, childCreates, containerCreates = Widget(), 0, 0
		child.Name, child.Info, child.travelPassButton = Font(), Font(), Widget()
		env.CreateFrame = function(kind, _, _, template)
			if kind == "Frame" then
				equal(template, "BFLSelfRowTemplate", "Classic allocates a passive self frame")
				containerCreates = containerCreates + 1
				return row
			end
			equal(template, modern and "BFLModernFriendCardTemplate" or "BetterFriendsListButtonTemplate",
				"Self uses the regular friend-row template")
			childCreates = childCreates + 1
			return child
		end
		list.windowRenderer.UpdateFriendButton = function(self, button, display)
			local record = display.friend
			check(button.bflSelfRow and button.mouse == false and button.travelPassButton.mouse == false,
				"The nested friend button and its invite control have no mouse input")
			check(record.bflSelf and record.type == "bnet" and not self:GetFriendUID(record),
				"The renderer receives display data without a contact identity")
			button.Name.text, button.Info.text = self:GetFormattedButtonText(record)
			button.displayLevel, button.displayClass = record.level, record.classFile
		end
		list:CreateElementFactory()(function(template, initialize)
			equal(template, "BFLSelfRowTemplate", "Self binds a passive Frame template")
			initialize(row, selfEntry)
		end, selfEntry)
		check(child.Name.text:find("Liora", 1, true) and child.Name.text:find(bfl.L.FRIENDS_SELF_LABEL, 1, true),
			"The normal name line shows both the player and the You label")
		local own = list:CreateSelfRowDisplayData().friend
		equal(child.Name.text, list:GetDisplayName(own, false, "%name% (%character%)"),
			"Self uses the regular name and parenthesized character")
		local original = list.settingsCache.nameFormatString
		for _, format in ipairs({ "%name%", "%character%", "%battletag% (%character%)", "%character% - %name%" }) do
			list.settingsCache.nameFormatString = format
			equal(list:GetDisplayName(own), list:GetDisplayName(own, false, format), "Self follows " .. format)
		end
		list.settingsCache.nameFormatString = original
		check(child.Info.text:find("Stormwind", 1, true) and child.Info.text:find("Home", 1, true)
			and child.displayLevel == 42 and child.displayClass == "MAGE", "The normal row receives zone, realm, level and class")
		check(not row.friendData and not child.friendData and not selfEntry.friend, "The row is not a selectable contact")
		env.BetterFriendlistDB.streamerModeActive = true
		bfl.StreamerMode = { IsActive = function() return true end }
		list:UpdateSelfRow(row, selfEntry)
		local streamed = list:CreateSelfRowDisplayData().friend
		check(streamed.accountName == bfl.L.FRIENDS_SELF_LABEL and not streamed.battleTag and not streamed.realID,
			"Self has only a localized account label")
		check(child.Name.text:find("Liora", 1, true) and child.Name.text:find(bfl.L.FRIENDS_SELF_LABEL, 1, true)
			and child.Info.text:find("Stormwind", 1, true) and child.Info.text:find("Home", 1, true),
			"Streamer Mode keeps the character, zone and realm in the self row")
		equal(list:GetDisplayName(streamed, false, "%battletag%"), bfl.L.FRIENDS_SELF_LABEL,
			"Streamer Mode uses You for BattleTag-only formats")
		if modern then
			local queued, identity = 0, true
			bfl.modules.TableView = {
				IsActive = function() return true end,
				HasSelfIdentityColumn = function() return identity end,
				QueueContentWidthUpdate = function(_, box)
					equal(box, list.scrollBox, "Self changes target the friends table")
					queued = queued + 1
				end,
			}
			local record = list:GetTableSelfRecord(selfEntry.buttonType)
			check(record.bflSelf and record.characterName == "Liora" and not selfEntry.friend,
				"Table measurement uses the current player without mutating the provider")
			env.GetRealZoneText = function() return "The Hinterlands" end
			context.events.ZONE_CHANGED_NEW_AREA()
			equal(queued, 1, "An offscreen self row still requests automatic sizing after a zone change")
			equal(list:GetTableSelfRecord(selfEntry.buttonType).areaName, "The Hinterlands", "Measurement reads the new zone")
			identity = false
			check(not list:GetTableSelfRecord(selfEntry.buttonType), "A standalone self card cannot size table columns")
			bfl.modules.TableView = nil
		end
		bfl.StreamerMode = nil
		env.BetterFriendlistDB.streamerModeActive = false
		env.UnitFullName = function() return protectedAccount end
		list:UpdateSelfRow(row, selfEntry)
		equal(child.Name.text, bfl.L.FRIENDS_SELF_LABEL, "Secret identity is discarded before rendering")
		env.UnitFullName = function() return "Fern" end
		if modern then
			list.scrollBox.ForEachFrame = function(_, visit) visit(row, selfEntry) end
			list:RenderDisplayRows(false, true, true)
			check(child.Name.text:find("Fern", 1, true), "Warm reopening refreshes local identity with stable provider structure")
			list.scrollBox.ForEachFrame = function() end
		end
		local single, wrapped = Font(), Font()
		single.text, single.tableValue, wrapped.text, wrapped.tableValue = "Fern", "Fern", "Fern", "Fern"
		child.tableCells = { { singleLineText = single, wrappedText = wrapped, text = single } }
		list.ReleaseRowData(row)
		check(not row.elementData and child.Name.text == "" and child.Info.text == "", "Released frame clears identity")
		check(single.text == "" and wrapped.text == "" and not single.tableValue and not wrapped.tableValue,
			"Releasing Table cells clears hidden text and allows identical values to be painted on reopening")
		if not modern then
			local offset = 0
			local last = Widget()
			list.classicScrollFrame = { FauxScrollFrame = {}, ContentFrame = {}, GetHeight = function() return 68 end }
			list.classicButtonPool, list.classicHeaderPool = { Widget(), Widget() }, {}
			list.classicDividerPool = { Widget(), last }
			list.classicDisplayList = { selfEntry, { buttonType = 5 }, { buttonType = 5 } }
			env.FauxScrollFrame_GetOffset = function() return offset end
			env.FauxScrollFrame_Update = function(_, items, visible)
				check(items == 3 and visible == 2, "Classic includes one self entry in its scroll range")
			end
			context.renderClassic(list)
			local nameSize, infoSize = list.fontCache.nameSize, list.fontCache.infoSize
			local expectedHeight = list:CalculateFriendRowHeightForLayout(false, false,
				nameSize, infoSize, list.settingsCache.infoDisabled, false)
			check(row.shown and row.height == expectedHeight and list.classicDividerPool[1].y == -row.height,
				"Classic stacks the next row after a normal-height self row")
			offset = 1
			context.renderClassic(list)
			check(not row.shown and last.shown and last.y == -8, "Classic hides self and reaches the last entry as it scrolls")
			offset = 0
			context.renderClassic(list)
			check(row.shown and containerCreates == 1 and childCreates == 1, "Classic reuses its single normal-height self row")
			list.classicScrollFrame, list.classicDividerPool, list.classicButtonPool = nil, nil, nil
		end
		inviteCount = 1
		list:RenderDisplayRows(false, false, false)
		equal(context.rows()[4], SelfEntry(), "Self follows the request header, request and divider")
		list.searchText = "does not exist"
		list:RenderDisplayRows(false, false, false)
		check(not SelfEntry(), "Text searches hide the passive row")
		list.searchText, list.filterMode = "", "online"
		list:RenderDisplayRows(false, false, false)
		check(SelfEntry(), "A quick filter keeps the self row after clearing the search")
	end

	local context = setup({}, {})
	local env, compat = context.env, context.BFL.Compat
	env.RegionalUniqueNamesEnabled = function() return true end
	env.UnitNameUnmodified = function() return "Liora", "Haven" end
	env.GetRealmName = function() return "CAMWOW EU1 Realm2 RP" end
	local name, realm, ruleset = compat.GetLocalCharacterDisplay("RP")
	check(name:find("Liora", 1, true) and name:find("Haven", 1, true), "Regional surname remains part of the name")
	check(realm == nil and ruleset == context.BFL.L.RULESET_TYPE_RP, "The localized ruleset replaces the internal shard")
	env.GetRealmName = function() return "Silvermoon (RP)" end
	name, realm, ruleset = compat.GetLocalCharacterDisplay("RP")
	check(realm == "Silvermoon" and ruleset == context.BFL.L.RULESET_TYPE_RP, "The distinct realm is retained without its duplicate suffix")
	env.GetRealmName = function() return "CAMWOW EU1 Realm2" end
	name, realm, ruleset = compat.GetLocalCharacterDisplay()
	check(not realm and not ruleset, "An unknown ruleset and internal shard are omitted")
end
do
	local context = setup({})
	local list, BFL = context.list, context.BFL
	local realFriend = { type = "wow", name = "Real-Home", index = 1, connected = false }
	local mockFriend = { type = "wow", name = "Preview-Home", index = 1, connected = false, _isMock = true }
	list.friendsList = { realFriend }
	list:ReleaseIdleRosterProjection()
	check(list.backgroundRoster ~= nil, "preview regression starts with the compact background roster in use")
	list.UpdateScrollBoxExtent = function() end
	list.friendsWindowLayoutReady = context.env.BetterFriendsFrame
	context.env.BetterFriendsFrame.GetHeight = function() return 500 end
	local paints, paintedName = 0
	list.RenderDisplayRows = function(self)
		self.windowPresentationReleased, self.forceLayoutRebuild = nil, false
		paints = paints + 1
		paintedName = self:GetFormattedButtonText(self.friendsList[1])
	end
	local preview = context.execute(read("BetterFriendlist_DevTools/Modules/PreviewMode.lua"), "PreviewMode")
	preview.enabled, preview.activeProfile, preview.activeComponents = true, "friends_plain", { friends = true }
	preview.mockData.friends = { mockFriend }
	list:StartChunkedFriendsListUpdate()
	local pendingNativeScan = context.timers[#context.timers]
	preview:ApplyMockFriendsPhase("hook", false)
	check(preview:RenderMockFriendsNow(list, true), "the QA preview requests a first mock render")
	check(paints == 1 and paintedName:find("Preview", 1, true) and not list.backgroundRoster,
		"preview names render after replacing a parked real roster")
	local firstVersion = BFL.FriendsListVersion
	pendingNativeScan.callback()
	check(list.friendsList[1] == mockFriend and BFL.FriendsListVersion == firstVersion,
		"a native scan queued before preview cannot overwrite the published mock roster")
	list:UpdateFriendsList()
	check(paints == 1 and BFL.FriendsListVersion == firstVersion, "unchanged preview data still skips unnecessary work")
	mockFriend.name = "Fresh-Home"
	preview.mockFriendsRevision = preview.mockFriendsRevision + 1
	list:UpdateFriendsList()
	check(paints == 2 and paintedName:find("Fresh", 1, true) and BFL.FriendsListVersion > firstVersion,
		"a changed mock name invalidates the formatted name and displayed roster caches")
	context.setShown(false)
	context.hooks.OnHide()
	context.setShown(true)
	context.hooks.OnShow()
	check(paints == 3 and paintedName:find("Fresh", 1, true), "an unchanged preview repaints released rows on reopen")
end
io.write("[OK] FriendsList startup smoke: " .. assertions .. " assertions (complete production module; mocked C APIs/widgets)\n")
