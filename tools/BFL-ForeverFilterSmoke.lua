-- Run with Lua 5.4: lua tools/BFL-ForeverFilterSmoke.lua <repo>
-- Executes the real registry, quick-filter menu, list filter and broker paths.
local repoRoot = assert(arg[1], "repository root argument is required")
local separator = package.config:sub(1, 1)
local function read(path)
	local file = assert(io.open(repoRoot .. separator .. path:gsub("/", separator), "rb"))
	local source = file:read("*a")
	file:close()
	return source
end
local function between(source, first, last)
	local start = assert(source:find(first, 1, true), "missing source anchor: " .. first)
	local finish = assert(source:find(last, start + #first, true), "missing source anchor: " .. last)
	return source:sub(start, finish - 1)
end
local BFL = { L = { FILTER_FOREVER = "Forever Only", FILTER_FOREVER_RULESET = "My Ruleset Only",
	RULESET_TYPE_NORMAL = "Normal", RULESET_TYPE_PVP = "PvP", RULESET_TYPE_RP = "RP", RULESET_TYPE_RPPVP = "RP-PvP" },
	modules = {}, BrokerUtils = {} }
function BFL:RegisterModule(name, module) self.modules[name] = module; return module end
function BFL:GetModule(name) return self.modules[name] end
local env = setmetatable({ BFL = BFL, SlashCmdList = {}, BetterFriendlistDB = {}, BNET_CLIENT_WOW = "WoW",
	WOW_PROJECT_ID = 18, WOW_PROJECT_MAINLINE = 1, WOW_PROJECT_CAMELOT = 18, unpack = table.unpack }, { __index = _G })
env.GetTime = function() return 100 end
env.wipe = function(target) for key in pairs(target) do target[key] = nil end; return target end
local function execute(source, name)
	return assert(load(source, "@" .. name, "t", env))("BetterFriendlist", BFL)
end
execute(read("Utils/ClassicCompat.lua"), "ClassicCompat")
execute(read("Utils/FriendNotes.lua"), "FriendNotes")
execute(read("Modules/FilterSortRegistry.lua"), "FilterSortRegistry")
execute(read("BetterFriendlist_Settings/Modules/FilterSortEditor.lua"), "FilterSortEditor")
local registry = BFL.modules.FilterSortRegistry
local suite = execute(read("BetterFriendlist_DevTools/Modules/TestSuite.lua"), "TestSuite")
local tests = {}
function suite:RegisterTest(_, name, test) tests[name] = test end
suite:RegisterForeverQuickFilterTests()
suite:RegisterBuiltinQuickFilterMultiAccountTest()
local assertions = 0
local V = {}
function V:Assert(value, message) assertions = assertions + 1; assert(value, message) end
function V:AssertEqual(actual, expected, message)
	self:Assert(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
tests.Registry_ForeverQuickFilterContracts.action(V)
tests.Registry_BuiltinFilters_MatchSecondaryBNetGameAccount.action(V)
env.BetterFriendlistDB = { quickFilter = "forever" }
BFL.IsForever = true
registry:InvalidateCaches()

-- Test the real modern menu and selection, with lightweight descriptions.
execute(read("Modules/QuickFilters.lua"), "QuickFilters")
local quickFilters = BFL.modules.QuickFilters
local menu
menu = function()
	local root = { children = {}, radios = {} }
	function root:SetTag() end
	function root:SetMinimumWidth() end
	function root:SetMaximumWidth() end
	function root:CreateTitle() end
	function root:CreateButton(label) local child = menu(); child.label = label; self.children[#self.children + 1] = child; return child end
	function root:CreateRadio(label, selected, select, id) self.radios[#self.radios + 1] = { label = label, selected = selected, select = select, id = id } end
	return root
end
local root = menu()
quickFilters:PopulateMenu(root)
local foreverRadio, ownRulesetRadio
for _, radio in ipairs(root.children[1].radios) do
	if radio.id == "forever" then foreverRadio = radio end
	if radio.id == "foreverruleset" then ownRulesetRadio = radio end
end
V:Assert(foreverRadio ~= nil, "The existing quick-filter submenu exposes Forever")
V:Assert(foreverRadio.label:find("Forever Only", 1, true), "The submenu uses the renamed label")
V:Assert(foreverRadio.selected("forever"), "The menu reflects a restored Forever selection")
env.BetterFriendlistDB.quickFilter = "all"
foreverRadio.select("forever")
V:AssertEqual(env.BetterFriendlistDB.quickFilter, "forever", "Selecting Forever saves the stable ID")
V:AssertEqual(quickFilters:GetFilterText(), "Forever Only", "The header/tooltip label reflects Forever")
V:Assert(ownRulesetRadio and ownRulesetRadio.label:find("My Ruleset Only", 1, true), "Forever exposes the own-ruleset filter")

-- Exercise the list's actual predicate without search UI dependencies.
env.FriendsList = { filterMode = "forever" }
env.GetFilterSortRegistry = function() return registry end
local friendsSource = read("Modules/FriendsList.lua")
execute(between(friendsSource, "function FriendsList:PassesFilters(", "function FriendsList:"), "FriendsList filter")

-- Test fresh broker counts: focused Retail, secondary Forever, offline and App.
local focused = { clientProgram = "WoW", wowProjectID = 1, isOnline = true }
local secondary = { clientProgram = "WoW", wowProjectID = 18, isOnline = true }
local allAccounts = {
	{ focused, secondary },
	{ { clientProgram = "WoW", wowProjectID = 18, isOnline = false } },
	{ { clientProgram = "App", isOnline = true } },
}
env.C_BattleNet = {
	GetFriendNumGameAccounts = function(index) return #allAccounts[index] end,
	GetFriendGameAccountInfo = function(index, accountIndex) return allAccounts[index][accountIndex] end,
}
BFL.GetBNetFriendInfo = function(index) return { bnetAccountID = index, gameAccountInfo = allAccounts[index][1] } end
BFL.IsBattleNetFriendsListEnabled = function() return true end
BFL.GetNumWoWFriends = function() return 2 end
BFL.GetWoWFriendInfoByIndex = function(index) return { connected = index == 1 } end
env.BNConnected = function() return true end
env.BNGetNumFriends = function() return #allAccounts end
local brokerSource = read("BetterFriendlist_Brokers/Modules/Broker.lua")
local brokerUtilsSource = read("Utils/BrokerUtils.lua")
local bindCleanup = between(brokerUtilsSource, "function BU.BindBrokerTooltipCleanup(", "function BU.ScheduleBrokerTooltipRelease(")
assert(load("local BU = ...\n" .. bindCleanup, "@production tooltip cleanup", "t", env))(BFL.BrokerUtils)
local tooltipSource = read("BetterFriendlist_Interactions/Modules/BrokerTooltip.lua"):gsub("\n\t", "\n")
env.CreateFrame = function()
	return { SetSize = function() end, EnableMouse = function() end, SetFrameStrata = function() end, Hide = function() end }
end
local getCounts, isBrokerFriendOnline, getFilterAccounts, setDataObject = execute(
	between(brokerSource, "-- Modules/Broker.lua", "-- Tooltip Functions (GameTooltip fallback)")
		.. "\nreturn GetFilteredFriendCounts, IsPreviewFriendOnline, GetBNetFilterGameAccounts, function(object) dataObject = object end",
	"Broker label and tooltip counts")
local brokerForCounts = BFL:GetModule("Broker")
local wowOnline, wowTotal, bnetOnline, bnetTotal = getCounts()
V:AssertEqual(wowOnline, 1, "Broker includes local online Forever friends")
V:AssertEqual(wowTotal, 2, "Broker preserves unfiltered WoW totals")
V:AssertEqual(bnetOnline, 1, "Broker counts a secondary Forever login, not App/offline accounts")
V:AssertEqual(bnetTotal, 3, "Broker preserves unfiltered Battle.net totals")
local multi = { type = "bnet", connected = true, gameAccountInfo = focused, gameAccounts = allAccounts[1] }
V:Assert(env.FriendsList:PassesFilters(multi), "FriendsList agrees with the broker for multi-login presence")
V:Assert(not env.FriendsList:PassesFilters({ type = "bnet", connected = true, gameAccountInfo = allAccounts[3][1] }), "FriendsList rejects App-only presence")

-- The grouped tooltip must use the same evaluator for the new built-in.
local tooltipFilter = execute(between(brokerSource, "local function IsForeverFilter(", "local function GetQuickFilters(")
	.. between(tooltipSource, "local function IsWoWRosterFilter(", "local function GetFriendsList(")
	.. "local function GetBrokerTagFilter() end\nlocal viewState = {}\n"
	.. "return function(groupedFriends, sample)\nlocal settings = sample and sample.settings or BetterFriendlistDB\n"
	.. between(tooltipSource, "\t\t-- Apply the roster filter and the shared tag selections.", "\t\t-- Apply current sort mode")
	.. "\nreturn groupedFriends\nend", "Broker grouped tooltip filter")
local grouped = tooltipFilter({ nogroup = { multi, { type = "bnet", connected = true, gameAccountInfo = focused } } })
V:AssertEqual(#grouped.nogroup, 1, "Broker tooltip rejects Retail-only and retains secondary Forever")
V:Assert(grouped.nogroup[1] == multi, "Filtering retains the original contact and preferred account")
local sampleGrouped = tooltipFilter({ nogroup = { multi, { type = "bnet", connected = true, gameAccountInfo = focused } } },
	{ settings = { quickFilter = "all" } })
V:AssertEqual(#sampleGrouped.nogroup, 2, "A settings sample can compare the All Friends filter")
V:AssertEqual(env.BetterFriendlistDB.quickFilter, "forever", "The sample filter leaves the live setting intact")

env.IsPreviewFriendOnline = isBrokerFriendOnline
local bucketFriends = execute(
	[[return function(filter, friends)
		local settings = { quickFilter = filter }
		local groupsData = {}
		local groupedFriends = { nogroup = {} }
		local groupCounts = { nogroup = { total = 0, online = 0 } }
	]]
	.. between(tooltipSource, "\t\tlocal groupIds, assignedGroups = {}, {}", "\n\t\tif sample then")
	.. "\nfor _, friend in ipairs(friends) do ProcessFriend(friend) end\nreturn groupedFriends\nend",
	"Broker grouped tooltip presence gate")
local offlineCharacter = { type = "wow", connected = false }
local onlineCharacter = { type = "wow", connected = true }
local nonWoW = { clientProgram = "WTCG", isOnline = true }
local altWoW = { type = "bnet", connected = true, gameAccountInfo = nonWoW, gameAccounts = { nonWoW, focused } }
local offlineBNet = { type = "bnet", connected = false, client = "WoW", gameAccountInfo = { clientProgram = "WoW", isOnline = false } }
local appOnly = { type = "bnet", connected = true, client = "App", gameAccountInfo = allAccounts[3][1] }
local examples = { offlineCharacter, onlineCharacter, offlineBNet, altWoW, appOnly }
local function showWoWList(filter)
	local sample = { settings = { quickFilter = filter } }
	return tooltipFilter(bucketFriends(filter, examples), sample).nogroup
end
local beforeFilter = env.BetterFriendlistDB.quickFilter
env.BetterFriendlistDB.quickFilter = "all"
for _, isForever in ipairs({ false, true }) do
	BFL.IsForever = isForever
	registry:InvalidateCaches()
	local wowOnly, wowOnline = showWoWList("wow"), showWoWList("wowonline")
	V:AssertEqual(#wowOnly, 3, "WoW Only lists online WoW friends and the offline character friend")
	V:AssertEqual(#wowOnline, 2, "WoW Online keeps only online WoW friends")
	V:Assert(wowOnly[1] == offlineCharacter and wowOnly[2] == onlineCharacter and wowOnly[3] == altWoW,
		"The tooltip retains character friends and secondary WoW accounts")
	V:Assert(wowOnline[1] == onlineCharacter and wowOnline[2] == altWoW,
		"The tooltip excludes offline characters under WoW Online")
end
-- The native GameTooltip fallback also preserves the two WoW filter contracts.
local fallback = execute(
	between(brokerSource, "-- Modules/Broker.lua", "-- Tooltip Functions (GameTooltip fallback)")
		.. between(tooltipSource, "local function IsWoWRosterFilter(", "local function GetFriendsList(")
		.. between(tooltipSource, "local function GetFriendsList(", "local function GetRosterComparator(")
		.. between(tooltipSource, "local function GetRosterComparator(", "-- Get class color")
		.. between(tooltipSource, "local function CreateAdvancedTooltip", "-- Replace token case-insensitively")
		.. "\nreturn CreateAdvancedTooltip", "Broker GameTooltip fallback")
local savedConnected, savedFriendInfo = env.BNConnected, BFL.GetWoWFriendInfoByIndex
local savedNormalize = BFL.NormalizeWoWFriendName
BFL.NormalizeWoWFriendName = function(_, name) return name end
env.BNConnected = function() return false end
env.RAID_CLASS_COLORS = {}
BFL.L.BROKER_ONLINE_FRIENDS_COUNT = "%d/%d"
BFL.GetWoWFriendInfoByIndex = function(index)
	return { name = index == 1 and "OnlineWoW" or "OfflineWoW", connected = index == 1 }
end
local group = { id = "nogroup", name = "Friends" }
local savedGroups, savedFriends = BFL.modules.Groups, BFL.modules.FriendsList
BFL.modules.Groups = {
	GetDisplayGroups = function() return { nogroup = group } end,
	GetDisplayOrder = function() return { group }, { nogroup = 1 } end,
}
BFL.modules.FriendsList = {
	CreateDisplayGroupContext = function() return {} end,
	CollectDisplayGroups = function(_, _, _, ids) ids[1] = "nogroup" end,
}
for _, isForever in ipairs({ false, true }) do
	BFL.IsForever = isForever
	registry:InvalidateCaches()
	for _, filter in ipairs({ "wowonline", "wow" }) do
		env.BetterFriendlistDB.quickFilter = filter
		local names = {}
		fallback({ AddLine = function() end, AddDoubleLine = function(_, left)
			local name = left:match("^  (%w+) ")
			if name then names[name] = true end
		end })
		V:Assert(names.OnlineWoW, "The broker fallback retains online character friends")
		V:AssertEqual(names.OfflineWoW == true, filter == "wow", "Offline characters appear only under WoW Only")
	end
end
env.BNConnected, BFL.GetWoWFriendInfoByIndex = savedConnected, savedFriendInfo
BFL.NormalizeWoWFriendName = savedNormalize
BFL.modules.Groups, BFL.modules.FriendsList = savedGroups, savedFriends
env.BetterFriendlistDB.quickFilter = beforeFilter
registry:InvalidateCaches()

local mobile = { type = "bnet", connected = false, client = "BSAp",
	gameAccountInfo = { clientProgram = "BSAp", isOnline = true }, gameAccounts = { secondary } }
env.BetterFriendlistDB.treatMobileAsOffline = true
V:Assert(isBrokerFriendOnline(mobile, true), "The grouped tooltip retains active Forever behind a focused mobile app")
V:AssertEqual(#getFilterAccounts(1), 2, "Fresh account collection retains all logins without rewriting the focused account")
local oldCountAPI = env.C_BattleNet.GetFriendNumGameAccounts
env.C_BattleNet.GetFriendNumGameAccounts = function() error("temporarily unavailable") end
V:AssertEqual(getFilterAccounts(1), nil, "Failed enumeration uses the safe focused-account fallback")
env.C_BattleNet.GetFriendNumGameAccounts = function() return "unknown" end
V:AssertEqual(getFilterAccounts(1), nil, "Invalid enumeration counts do not trigger iteration")
env.C_BattleNet.GetFriendNumGameAccounts = nil
env.BNGetNumFriendGameAccounts = oldCountAPI
V:AssertEqual(#getFilterAccounts(1), 2, "Legacy count APIs remain usable with the compatibility wrapper")
env.C_BattleNet.GetFriendNumGameAccounts = oldCountAPI
env.BNGetNumFriendGameAccounts = nil

-- No local realm name is needed when all ruleset flags are readable.
local rules = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 }
local activeRules = { true, true, false }
env.Enum = { GameRule = rules }
env.C_GameRules = { IsGameRuleActive = function(rule) return activeRules[rule] end }
local gameRulesChanged
function BFL:RegisterEventCallback(event, handler) if event == "GAME_RULES_CHANGED" then gameRulesChanged = handler end end
registry:Initialize()
ownRulesetRadio.select("foreverruleset")
V:AssertEqual(quickFilters:GetFilterText(), "My Ruleset Only", "The real dropdown selects the own-ruleset filter")
secondary.realmName = nil
secondary.richPresence = "Forever - Roleplay PvP - Tirisfal Glades"
env.FriendsList.filterMode = "foreverruleset"
V:Assert(env.FriendsList:PassesFilters(multi), "A secondary RP-PvP session matches the combined player flags")
V:Assert(registry:EvaluateQuickFilter("foreverruleset", { type = "wow", connected = true }), "Local character friends are included when online")
local other = { type = "bnet", connected = true,
	gameAccountInfo = { clientProgram = "WoW", wowProjectID = 18, isOnline = true, richPresence = "Forever - Roleplay - Elwynn" } }
V:Assert(not env.FriendsList:PassesFilters(other), "RP and RP-PvP are different rulesets for filtering")
wowOnline, _, bnetOnline = getCounts()
V:AssertEqual(wowOnline, 1, "The broker includes online native character friends")
V:AssertEqual(bnetOnline, 1, "The broker matches a secondary account on the player's ruleset")
grouped = tooltipFilter({ nogroup = { multi, other } })
V:AssertEqual(#grouped.nogroup, 1, "The broker tooltip agrees with the friends list for own ruleset")
V:AssertEqual(grouped.nogroup[1], multi, "The combined ruleset retains the right contact")
activeRules[1] = false
assert(gameRulesChanged)()
V:Assert(not env.FriendsList:PassesFilters(multi), "A ruleset change invalidates cached filter results")
V:Assert(env.FriendsList:PassesFilters(other), "Current RP flags match the RP account")
activeRules[3] = true
gameRulesChanged()
V:Assert(not env.FriendsList:PassesFilters(other), "An unsupported local ruleset cannot be mistaken for another ruleset")
activeRules[3], activeRules[1] = false, nil
gameRulesChanged()
V:Assert(not env.FriendsList:PassesFilters(other), "Unavailable native flags cannot invent a match")
foreverRadio.select("forever")

-- Retail/Classic do not treat local WoW friends as Forever; BNet can still match.
env.WOW_PROJECT_ID, env.WOW_PROJECT_CAMELOT, BFL.IsForever = 1, nil, false
registry:InvalidateCaches()
V:AssertEqual(registry:NormalizeQuickFilterId("foreverruleset"), "all", "Other clients fall back from the Forever-only filter")
wowOnline, _, bnetOnline = getCounts()
V:AssertEqual(wowOnline, 0, "Retail local friends do not leak into Forever counts")
V:AssertEqual(bnetOnline, 1, "Retail can still filter Battle.net Forever friends")
env.WOW_PROJECT_ID = 2
registry:InvalidateCaches()
wowOnline, _, bnetOnline = getCounts()
V:AssertEqual(wowOnline, 0, "Classic local friends do not leak into Forever counts")
V:AssertEqual(bnetOnline, 1, "Classic can still filter Battle.net Forever friends")
env.BetterFriendlistDB.enableBetaFeatures = true
env.BetterFriendlistDB.quickFilterVisibility.forever = false
registry:InvalidateCaches()
V:AssertEqual(registry:NormalizeQuickFilterId("forever"), "all", "A hidden filter uses the standard selection fallback")
V:Assert(not isBrokerFriendOnline({ type = "wow", connected = false }, false), "A hidden Forever filter never marks offline fallback friends online")
-- Live Basic uses the same builder as its preview even with QTip installed.
local acquired, activated, anchored
local rows = {}
local tt = {
	ScrollFrame = { ClearAllPoints = function() end, SetPoint = function() end },
	Clear = function() end,
	GetScript = function() end,
	SetScript = function() end,
	SetFrameStrata = function() end,
	SetMaxHeight = function() end,
	SmartAnchorTo = function(_, anchor) anchored = anchor end,
	UpdateLayout = function() end,
	Show = function() end,
}
function tt:AddRow(...)
	local texts = { ... }
	rows[#rows + 1] = texts
	return { GetCell = function()
		return { SetTextColor = function() end, SetColSpan = function() end }
	end }
end
env.fixtureQTip = { AcquireTooltip = function(_, key, columns)
	acquired = { key, columns }
	return tt
end }
BFL.BrokerUtils.DismissActiveBrokerTooltip = function() end
BFL.BrokerUtils.SetActiveBrokerTooltip = function(active) activated = active end
BFL.BrokerUtils.AnchorBrokerTooltip = function(tooltip, anchor) tooltip.anchorFrame = anchor; anchored = anchor end
local route = execute(
	between(brokerSource, "-- Modules/Broker.lua", "-- Broker Text Update")
	.. between(brokerSource, "local function CreateBasicTooltip(gameTooltip, sample)", "function Broker:SetPreviewData")
	.. "\nlocal LQT = fixtureQTip\nlocal SetupTooltipAutoHide = function() end\nlocal ApplyElvUISkin = function() end\n"
	.. between(tooltipSource, "local RenderBasicQTipTooltip", "local tagCellProvider")
	.. between(tooltipSource, "local function AnchorLiveTooltip(", "local function SetBrokerTagCell(")
	.. between(tooltipSource, "local function CreateLibQTipTooltip", "\n\tlocal settings = sample and sample.settings or BetterFriendlistDB")
	.. "\nreturn 'advanced'\nend\n"
	.. between(tooltipSource, "function RenderBasicQTipTooltip(parent, sample)", "function Broker:RenderTooltipSample")
	.. "\nreturn CreateLibQTipTooltip", "Broker live Basic routing")
env.BetterFriendlistDB.brokerTooltipMode = "basic"
local anchor = {}
V:AssertEqual(route(anchor), tt, "Basic mode uses the live QTip instance")
V:AssertEqual(acquired[2], 2, "Basic QTip has only the summary columns")
V:AssertEqual(anchored, anchor, "the live Basic tooltip stays anchored to the Broker")
V:AssertEqual(activated, tt, "the live Basic tooltip joins the same active lifecycle")
V:Assert(#rows >= 5, "the Basic tooltip renders the summary, counts and filter")
do
	local repeated = {}
	function repeated:SetScript(_, handler) self.handler = handler end
	function repeated:GetScript() return self.handler end
	local cleanups, originalCalls = 0, 0
	local original = function() originalCalls = originalCalls + 1 end
	repeated.handler = original
	local cleanup = function() cleanups = cleanups + 1 end
	BFL.BrokerUtils.BindBrokerTooltipCleanup(repeated, cleanup)
	local bound = repeated.handler
	for _ = 1, 100 do BFL.BrokerUtils.BindBrokerTooltipCleanup(repeated, cleanup) end
	V:AssertEqual(repeated.handler, bound, "refreshing an acquired tooltip does not stack OnHide handlers")
	repeated.handler(repeated)
	V:AssertEqual(cleanups, 1, "hiding the tooltip cleans up once")
	V:AssertEqual(originalCalls, 1, "the original OnHide callback still runs once")
	V:AssertEqual(repeated.handler, original, "the pool no longer retains the cleanup wrapper")
end
env.BetterFriendlistDB.brokerTooltipMode = "advanced"
V:AssertEqual(route(anchor), "advanced", "Advanced retains the existing grouped-tooltip path")

BFL.IsForever = true
env.WOW_PROJECT_ID = 18
local selectedAccount = { clientProgram = "WoW", wowProjectID = 18, isOnline = true,
	richPresence = "Forever - Roleplay PvP - Tirisfal Glades" }
local rulesetFriend = { type = "bnet", connected = true }
V:Assert(registry:IsOtherForeverRuleset(rulesetFriend, selectedAccount, "PVP"), "a known different displayed ruleset is dimmed")
V:Assert(not registry:IsOtherForeverRuleset(rulesetFriend, selectedAccount, "RPPVP"), "matching rulesets retain their original color")
V:Assert(not registry:IsOtherForeverRuleset(rulesetFriend, { clientProgram = "App", isOnline = true }, "PVP"), "app-only contacts are not dimmed")
V:Assert(registry:IsOtherForeverRuleset(rulesetFriend, { clientProgram = "WoW", wowProjectID = 1, isOnline = true }, "PVP"),
	"online Retail is dimmed in Forever")
V:Assert(not registry:IsOtherForeverRuleset(rulesetFriend, { clientProgram = "WoW", wowProjectID = 1, isOnline = false }, "PVP"),
	"an offline Retail account does not dim an online friend")
V:Assert(not registry:IsOtherForeverRuleset(rulesetFriend, { clientProgram = "WoW", wowProjectID = 2, isOnline = true }, "PVP"),
	"Classic presence retains its existing appearance")
V:Assert(not registry:IsOtherForeverRuleset(rulesetFriend,
	{ clientProgram = "WoW", wowProjectID = 18, richPresence = "Forever - Mystery - Test" }, "PVP"), "unknown rulesets are not dimmed")
rulesetFriend.connected = false
V:Assert(not registry:IsOtherForeverRuleset(rulesetFriend, selectedAccount, "PVP"), "offline accounts do not use prior ruleset presence")
BFL.IsForever = false
rulesetFriend.connected = true
V:Assert(not registry:IsOtherForeverRuleset(rulesetFriend, selectedAccount, "PVP"), "the control has no effect on other clients")

local selectedTags, allowTagSearch = true, true
function BFL:StripAccents(value) return value:lower() end
function quickFilters:GetActiveTagFilterDefinitions() return selectedTags and { "team" } or {} end
function quickFilters:PassesTagFilters(friend) return friend.bnetAccountID == 1 end
local tags = BFL:RegisterModule("FriendTags", {})
function tags:CanDisplayTags() return allowTagSearch end
function tags:GetSearchText(friend) return friend.bnetAccountID == 3 and "Keystone Team" or nil end
env.BetterFriendlistDB.quickFilter = "all"
wowOnline, wowTotal, bnetOnline, bnetTotal = getCounts()
V:AssertEqual(wowOnline + bnetOnline, 1, "tag-only selection filters the broker counts")
V:AssertEqual(wowTotal + bnetTotal, 5, "tag selection preserves the overall roster total")
brokerForCounts.tagSearch = "keystone"
wowOnline, _, bnetOnline = getCounts()
V:AssertEqual(wowOnline + bnetOnline, 0, "broker search and tag selections must both match")
selectedTags = false
BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
wowOnline, _, bnetOnline = getCounts()
V:AssertEqual(wowOnline + bnetOnline, 1, "the broker uses Friend Tags' searchable text")
allowTagSearch = false
BFL.GetNumOnlineWoWFriends = function() return 1 end
env.BNGetNumFriends = function() return #allAccounts, 2 end
BFL.SettingsVersion = (BFL.SettingsVersion or 0) + 1
wowOnline, _, bnetOnline = getCounts()
V:AssertEqual(wowOnline + bnetOnline, 3, "a hidden tag query does not filter the broker in Streamer Mode")

local dataObject = {}
setDataObject(dataObject)
BFL.modules.Broker = brokerForCounts
BFL.modules.DB = {}
local settings = env.BetterFriendlistDB
settings.brokerShowLabel = false
settings.quickFilterVisibility.forever = nil
registry:InvalidateCaches()
brokerForCounts:UpdateBrokerText(true)
V:AssertEqual(dataObject.text, "3/5", "The unfiltered label keeps the full roster as its denominator")
BFL.IsForever = true
foreverRadio.select("forever")
V:AssertEqual(dataObject.text, "2/5", "The QuickFilter refreshes the closed LDB label to the same count as the tooltip")
settings.brokerShowGroups = true
settings.brokerShowWoWIcon, settings.brokerShowBNetIcon = false, false
brokerForCounts:UpdateBrokerText(true)
V:AssertEqual(dataObject.text, "1/2 | 1/3", "The split label follows the filter in both groups")
settings.brokerShowGroups = false
quickFilters:SetFilter("offline")
V:AssertEqual(dataObject.text, "2/5", "The offline QuickFilter shows the offline count in the label")
settings.brokerShowTotal = false
quickFilters:SetFilter("all")
V:AssertEqual(dataObject.text, "3", "The filtered label respects hiding totals")
selectedTags = true
quickFilters:SetTagFilter("team", true)
V:AssertEqual(dataObject.text, "1", "Selecting a tag refreshes the label while the tooltip is closed")
selectedTags = false
quickFilters:SetTagFilter("team", false)
V:AssertEqual(dataObject.text, "3", "Removing a tag restores the full online label count")
local settingsBeforeQueue = env.BetterFriendlistDB
settingsBeforeQueue.quickFilter = "inqueue"
registry:NormalizeDB()
registry:NormalizeCurrentSelections()
V:AssertEqual(settingsBeforeQueue.quickFilter, "all", "A removed queue selection falls back to All Friends")
for _, filter in ipairs(registry:GetVisibleQuickFilters()) do
	V:Assert(filter.id ~= "inqueue" and filter.id ~= "availableforqueue", "Retired queue filters stay out of the menu")
end
quickFilters:SetFilter("availableforqueue")
V:AssertEqual(dataObject.text, "3", "The closed label falls back to the All Friends count")
-- Exercise old profiles through startup, the real menu and the Broker click.
do
	local retired = { inqueue = true, availableforqueue = true }
	local searches = 0
	env.C_BattleNet.SearchFriends = function()
		searches = searches + 1
		error("The native friend search is restricted")
	end
	BFL.IsMainline = true
	function BFL:ForceRefreshFriendsList() end
	env.InCombatLockdown = function() return false end
	BFL.modules.FriendsList = env.FriendsList
	BFL.modules.DB = { Get = function() return env.BetterFriendlistDB end }
	execute("local RequestFriendsListRefresh = function() end\n"
		.. between(friendsSource, "function FriendsList:SetFilterMode(", "-- Set sort mode"), "FriendsList filter selection")
	local main = read("BetterFriendlist.lua")
	execute("local GetQuickFilters = function() return BFL:GetModule('QuickFilters') end\n"
		.. between(main, "function BetterFriendsFrame_SetQuickFilter(", "-- GROUP MANAGEMENT"), "Shared filter setter")
	local broker = BFL:GetModule("Broker")
	execute("local Broker = BFL:GetModule('Broker')\n"
		.. "local GetDB = function() return BFL:GetModule('DB') end\n"
		.. between(brokerSource, "function Broker:OnClick(", "-- Public API"), "Broker filter click")
	for id in pairs(retired) do
		env.BetterFriendlistDB = {
			enableBetaFeatures = true,
			quickFilter = id,
			quickFilterOrder = { "online", id, "all" },
			quickFilterVisibility = { [id] = true },
			quickFilterTags = { team = true },
		}
		registry:Initialize()
		quickFilters:Initialize()
		local db = env.BetterFriendlistDB
		V:AssertEqual(db.quickFilter, "all", "Startup saves All in place of " .. id)
		V:AssertEqual(env.FriendsList.filterMode, "all", "The friends list restores All")
		V:Assert(db.quickFilterTags.team, "The saved tag filter selection survives")
		V:AssertEqual(db.quickFilterOrder[2], "all", "The retired slot is removed from the saved order")
		V:AssertEqual(db.quickFilterVisibility[id], nil, "The retired visibility setting is removed")

		local filtersMenu = menu()
		quickFilters:PopulateMenu(filtersMenu)
		V:AssertEqual(filtersMenu.children[1].radios[1].id, "online", "The menu keeps the customized filter order")
		for _, radio in ipairs(filtersMenu.children[1].radios) do
			V:Assert(not retired[radio.id], "The menu excludes retired filters")
		end
		db.quickFilter = id
		broker:OnClick(nil, "MiddleButton")
		V:AssertEqual(db.quickFilter, "all", "An old selection falls back to All even when Online is first")
		for _ = 1, #registry:GetVisibleQuickFilters() do
			broker:OnClick(nil, "MiddleButton")
			V:Assert(not retired[db.quickFilter], "The Broker skips retired filters throughout a full cycle")
		end
		V:AssertEqual(db.quickFilter, "all", "The Broker wraps back to All after one full cycle")
	end
	V:AssertEqual(searches, 0, "Startup, the menu and Broker never call the restricted Blizzard search")
end
io.write("[OK] Forever filter smoke: " .. assertions .. " assertions, including real menu, list, broker count and tooltip paths\n")
