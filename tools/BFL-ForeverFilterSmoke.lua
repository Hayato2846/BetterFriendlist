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
	RULESET_TYPE_NORMAL = "Normal", RULESET_TYPE_PVP = "PvP", RULESET_TYPE_RP = "RP", RULESET_TYPE_RPPVP = "RP-PvP",
	RULESET_TYPE_HARDCORE = "Hardcore" },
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
do
	local previous, wasMainline = env.BetterFriendlistDB, BFL.IsMainline
	env.BetterFriendlistDB, BFL.IsMainline = { enableBetaFeatures = true }, true
	registry:NormalizeDB()
	local function contains(entries, id)
		for _, entry in ipairs(entries) do if entry.id == id then return true end end
		return false
	end
	V:Assert(contains(registry:GetQuickFilters(), "invitable"), "The invite filter is available on Mainline")
	V:Assert(contains(registry:GetFilterFieldCatalog(), "invitable"), "The builder can express invite eligibility")
	local copyID = registry:CreateCustomQuickFilter("invitable")
	local rules = registry:GetSettingsTemplateRules("filter", copyID)
	V:AssertEqual(rules.children[1].field, "invitable", "Copying the filter keeps the live invite condition")
	V:Assert(registry:QuickFilterUsesInviteState("invitable") and registry:QuickFilterUsesInviteState(copyID)
		and not registry:QuickFilterUsesInviteState("online"), "Only invite filters need current group information")
	local canInvite = false
	local protected = setmetatable({}, { __index = function() error("protected custom record read") end })
	BFL.modules.FriendsList = {
		GetInvitableFilterTarget = function() return canInvite end,
		IsReadableInviteRecord = function(_, value) return value ~= protected end,
	}
	local row = { type = "wow", name = "Test", connected = true }
	local sample = { type = "bnet", settingsSample = true, canInvite = true, connected = true, gameAccountInfo = {} }
	local included, game = registry:EvaluateQuickFilter("invitable", sample)
	V:Assert(included and game == sample.gameAccountInfo and registry:EvaluateQuickFilter(copyID, sample),
		"Settings can preview the sample even when the real group is full")
	V:Assert(not registry:EvaluateQuickFilter(copyID, row), "The builder copy does not degrade to Online")
	canInvite = true
	V:Assert(registry:EvaluateQuickFilter(copyID, row), "A copied filter also rechecks group eligibility")
	V:Assert(not registry:EvaluateQuickFilter(copyID, protected), "A copied filter skips inaccessible rows")
	BFL.modules.FriendsList = nil
	BFL.IsMainline, env.BetterFriendlistDB.quickFilter = false, "invitable"
	registry:InvalidateCaches()
	registry:NormalizeCurrentSelections()
	V:AssertEqual(env.BetterFriendlistDB.quickFilter, "all", "Classic normalizes an unsupported selection")
	V:Assert(not contains(registry:GetQuickFilters(true), "invitable")
		and not contains(registry:GetQuickFilters(true), copyID)
		and not contains(registry:GetFilterFieldCatalog(), "invitable"), "Classic omits unsupported filters and templates")
	V:AssertEqual(registry:NormalizeQuickFilterId(copyID), "all", "Classic normalizes unsupported custom filters")
	env.BetterFriendlistDB, BFL.IsMainline = previous, wasMainline
	registry:InvalidateCaches()
end
env.BetterFriendlistDB = { quickFilter = "forever" }
BFL.IsForever, BFL.IsMainline = true, true
BFL.L.FILTER_INVITABLE = "Invitable"
registry:InvalidateCaches()

-- Test the real modern menu and selection, with lightweight descriptions.
execute(read("Modules/QuickFilters.lua"), "QuickFilters")
local quickFilters = BFL.modules.QuickFilters
local menu
menu = function()
	local root = { children = {}, radios = {} }
	function root:SetTag() end
	function root:SetMinimumWidth(width) self.minWidth = width end
	function root:SetMaximumWidth(width) self.maxWidth = width end
	function root:CreateTitle() end
	function root:CreateButton(label) local child = menu(); child.label = label; self.children[#self.children + 1] = child; return child end
	function root:CreateRadio(label, selected, select, id) self.radios[#self.radios + 1] = { label = label, selected = selected, select = select, id = id } end
	return root
end
local root = menu()
quickFilters:PopulateMenu(root)
V:AssertEqual(#root.children, 3, "An active filter includes the reset action")
V:Assert(root.minWidth == 120 and not root.maxWidth, "The localized reset action determines the menu width above its compact minimum")
local foreverRadio, ownRulesetRadio, inviteRadio
for _, radio in ipairs(root.children[1].radios) do
	if radio.id == "forever" then foreverRadio = radio end
	if radio.id == "foreverruleset" then ownRulesetRadio = radio end
	if radio.id == "invitable" then inviteRadio = radio end
end
V:Assert(foreverRadio ~= nil, "The existing quick-filter submenu exposes Forever")
V:Assert(foreverRadio.label:find("Forever Only", 1, true), "The submenu uses the renamed label")
V:Assert(foreverRadio.selected("forever"), "The menu reflects a restored Forever selection")
V:Assert(inviteRadio and inviteRadio.label:find("Invitable", 1, true), "The menu offers the localized invite filter")
inviteRadio.select("invitable")
V:AssertEqual(env.BetterFriendlistDB.quickFilter, "invitable", "Selecting Invitable saves the stable ID")
env.BetterFriendlistDB.quickFilter = "all"
do
	local idle = menu()
	quickFilters:PopulateMenu(idle)
	V:AssertEqual(#idle.children, 2, "Clearing all filters removes the reset action")
	V:Assert(idle.minWidth == root.minWidth and not idle.maxWidth, "Inactive filters use the same content-based layout")
end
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
local brokerSource = read("Modules/Broker.lua")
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
	.. "return function(groupedFriends, sample)\nlocal settings = sample and sample.settings or BetterFriendlistDB\nlocal filterRegistry = GetFilterSortRegistry()\nlocal filterMode = filterRegistry:NormalizeQuickFilterId(settings.quickFilter or 'all')\n"
	.. between(tooltipSource, "-- Apply the roster filter and the shared tag selections.", "-- Apply current sort mode")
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
	.. between(tooltipSource, "\tlocal groupIds, assignedGroups = {}, {}", "\n\tif sample then")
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
do
	local db = env.BetterFriendlistDB
	local old = db.quickFilter
	db.quickFilter = "bnet"
	local _, _, bnet = getCounts()
	V:AssertEqual(bnet, 2, "Battle.net counts include a WoW login")
	V:AssertEqual(#showWoWList("bnet"), 2, "Battle.net tooltip includes WoW and App accounts")
	local first = allAccounts[1][1]
	allAccounts[1][1] = nonWoW
	db.quickFilter = "wowonline"
	local _, _, online = getCounts()
	V:AssertEqual(online, 1, "Secondary WoW login qualifies in the counter")
	local foreverOnly = { type = "bnet", connected = true, client = "WoW", gameAccountInfo = secondary }
	local retail = tooltipFilter({ nogroup = { foreverOnly } }, { settings = { quickFilter = "retail" } })
	V:AssertEqual(#retail.nogroup, 0, "Retail tooltip excludes Forever")
	db.quickFilter, allAccounts[1][1] = old, first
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
env.BNConnected = savedConnected
do
	local previous, savedAccount, oldTime = env.BetterFriendlistDB, BFL.GetBNetFriendInfo, env.GetServerTime
	local savedSplit = BFL.SplitPlayerName
	BFL.SplitPlayerName = function(name) return name end
	local getCount, scans = env.C_BattleNet.GetFriendNumGameAccounts, 0
	env.C_BattleNet.GetFriendNumGameAccounts = function(i) scans = scans + 1; return getCount(i) end
	env.BetterFriendlistDB = { enableBetaFeatures = true }
	registry:NormalizeDB()
	env.GetServerTime = function() return 200 * 86400 end
	local safeName = BFL.GetSafeAccountName
	BFL.GetSafeAccountName = function(_, name) return name end
	BFL.GetBNetFriendInfo = function(index)
		local info = savedAccount(index)
		info.accountName, info.battleTag = "B" .. index, "T" .. index
		info.isFavorite, info.lastOnlineTime = index == 1, 50 * 86400
		return info
	end
	local inactivity = registry:CreateCustomQuickFilter("offline")
	local ast = registry:GetSettingsTemplateRules("filter", inactivity)
	ast.children[2] = { type = "condition", field = "lastOnline", op = "gte", value = 90 }
	ast.children[3] = { type = "condition", field = "favorite", op = "is", value = false }
	registry:UpdateCustomQuickFilter(inactivity, { ast = ast })
	env.BetterFriendlistDB.quickFilter = inactivity
	V:AssertEqual(select(3, getCounts()), 1, "The broker counts offline non-favorites with a known last login")
	local function FallbackName()
		local names = {}
		fallback({ AddLine = function() end, AddDoubleLine = function(_, left)
			local name = left:match("^  (%w+) ")
			if name then names[#names + 1] = name end
		end })
		table.sort(names)
		return table.concat(names, ",")
	end
	V:AssertEqual(FallbackName(), "B2", "GameTooltip keeps the offline match")
	local inactive = { type = "bnet", connected = false, lastOnlineTime = 50 * 86400 }
	V:AssertEqual(#tooltipFilter(bucketFriends(inactivity, { inactive })).nogroup, 1, "Grouped tooltip keeps the offline match")
	ast.children[1].value, ast.children[3].value = true, true
	registry:UpdateCustomQuickFilter(inactivity, { ast = ast })
	V:AssertEqual(select(3, getCounts()), 1, "A custom favorite rule sees the account favorite flag")
	local db = BFL.modules.DB
	BFL.modules.DB = { GetFriendGroups = function(_, uid)
		return uid == "bnet_T3" and { "custom_raid" } or {}
	end }
	ast.children = { { type = "condition", field = "group", op = "is", value = "custom_raid" } }
	registry:UpdateCustomQuickFilter(inactivity, { ast = ast })
	V:AssertEqual(select(3, getCounts()), 1, "Custom groups resolve by the same BattleTag key as the friends list")
	BFL.modules.DB = db
	V:AssertEqual(scans, 0, "Age, favorites and groups require no game-account enumeration")
	local copied = registry:CreateCustomQuickFilter("forever")
	env.BetterFriendlistDB.quickFilter = copied
	V:AssertEqual(select(3, getCounts()), 1, "A copied preset counts the secondary Forever login")
	V:AssertEqual(FallbackName(), "B1,OnlineWoW", "The fallback checks secondary logins for a copied preset")
	-- The detailed broker uses the display groups, independently of menu
	-- visibility and the active label filter. Exercise both live row builders.
	local groupedTooltip = execute(
		between(brokerSource, "-- Modules/Broker.lua", "-- Tooltip Functions (GameTooltip fallback)")
			.. between(tooltipSource, "local function IsWoWRosterFilter(", "local function GetRosterComparator(")
			.. between(tooltipSource, "local function ApplyGameAccountToFriend(", "local function CreateAdvancedTooltip(")
			.. [[return function()
				local settings, observeInviteGroups = BetterFriendlistDB
				local GetRealmName, UnitFactionGroup, GetGuildInfo = function() return "Home" end, function() end, function() end
			]]
			.. between(tooltipSource, "local Groups = not sample and GetGroups()", "-- Apply current sort mode")
			.. "\nreturn groupedFriends\nend", "Broker smart group rows")
	local oldTotal, oldRoster, oldGroups = env.BNGetNumFriends, BFL.modules.FriendsList, BFL.modules.Groups
	env.BNGetNumFriends = function() return #allAccounts, 2 end
	BFL.modules.DB = {
		Get = function(_, _, default) return default end,
		GetFriendGroups = function() return {} end,
	}
	local smart = { id = "smart:" .. copied, name = "Smart" }
	local groupSource = read("Modules/Groups.lua")
	BFL.modules.Groups = execute([[
		local Groups = { GetAll = function() return { nogroup = { id = "nogroup", name = "Friends" } } end }
		function Groups:GetRulesetGroupId() return "ruleset:PVE" end
	]] .. between(groupSource, "local defaultGroupColor =", "function Groups:OpenSmartGroupFilter(")
		.. between(groupSource, "function Groups:GetDisplayOrder(", "function Groups:MoveOrderEntry(")
		.. "\nreturn Groups", "Broker smart display groups")
	BFL.modules.FriendsList = execute([[
		local FriendsList = {}
		local function GetGroups() return BFL:GetModule("Groups") end
	]] .. between(friendsSource, "function FriendsList:CollectDisplayGroups(", "function FriendsList:GetRosterDisplayGroupContext(")
		.. "\nreturn FriendsList", "Broker smart display context")
	local function smartNames()
		local names, collecting, header = {}, false, false
		fallback({ AddLine = function(_, text)
			collecting = text:find(smart.name, 1, true) ~= nil
			header = header or collecting
		end, AddDoubleLine = function(_, left)
			if collecting then names[#names + 1] = left:match("^  (%w+) ") end
		end })
		table.sort(names)
		return table.concat(names, ","), header
	end
	local settings = env.BetterFriendlistDB
	do
		local roster = BFL.modules.FriendsList
		execute(between(friendsSource, "function FriendsList:IsReadableInviteRecord(", "function FriendsList:GetGameAccountInviteRestriction(")
			.. between(friendsSource, "function FriendsList:IsFocusedAccountMobileOnly(", "-- Sync groups from Groups module"), "Mobile presence")
		roster.IsReadableInviteRecord = env.FriendsList.IsReadableInviteRecord
		roster.IsFocusedAccountMobileOnly = env.FriendsList.IsFocusedAccountMobileOnly
		local oldAccounts, oldMobile = allAccounts, settings.treatMobileAsOffline
		local originalSecret = BFL.IsSecret
		BFL.IsSecret = function() return false end
		local mobile = { clientProgram = "BSAp", isOnline = true }
		allAccounts, settings.treatMobileAsOffline = { { mobile, focused }, { mobile } }, true
		for _, key in ipairs({ "wowonline", "bnet", "retail", "ingame", "all", "online", "hideafk", "offline" }) do
			settings.quickFilter = key
			V:AssertEqual(select(3, getCounts()), 1, key .. " counts only the secondary login")
			local names = FallbackName()
			local id = key == "offline" and "2" or "1"
			V:AssertEqual(names:match("B(%d)") or "", id, key .. " fallback chooses the expected contact")
			V:Assert(not names:match("B%d.*B%d"), key .. " fallback includes just one contact")
			local rows = tooltipFilter(groupedTooltip()).nogroup
			local ids = {}
			for _, row in ipairs(rows) do if row.type == "bnet" then ids[#ids + 1] = row.index end end
			V:AssertEqual(table.concat(ids), id, key .. " detailed rows include the right login")
		end
		allAccounts, settings.treatMobileAsOffline = oldAccounts, oldMobile
		settings.quickFilter = "all"
		local offline = { clientProgram = "WoW", isOnline = false, gameAccountID = 57 }
		allAccounts = { { offline }, { focused, offline }, { secondary } }
		env.BNGetNumFriends = function() return 3, 2, 1, 0 end
		roster.GetPreferredGameAccountID = function() return 57 end
		local displayed
		for _, row in ipairs(groupedTooltip().nogroup) do
			if row.type == "bnet" and row.index == 2 then displayed = row.gameAccountInfo end
		end
		V:Assert(displayed == focused, "The broker cannot replace an active game with an offline preference")
		V:AssertEqual(FallbackName(), "B2,B3,OnlineWoW", "An offline favorite cannot displace an online friend in GameTooltip")
		local definitions, passes = quickFilters.GetActiveTagFilterDefinitions, quickFilters.PassesTagFilters
		function quickFilters:GetActiveTagFilterDefinitions() return { "team" } end
		function quickFilters:PassesTagFilters(friend) return friend.bnetAccountID == 3 end
		V:AssertEqual(FallbackName(), "B3", "The GameTooltip fallback respects active tag filters under All")
		quickFilters.GetActiveTagFilterDefinitions, quickFilters.PassesTagFilters = definitions, passes
		roster.GetPreferredGameAccountID = nil
		allAccounts = oldAccounts
		env.BNGetNumFriends = function() return #allAccounts, 2 end
		BFL.IsSecret = originalSecret
	end
	settings.quickFilter, settings.quickFilterVisibility[copied] = "all", false
	settings.customQuickFilters[copied].smartGroup, settings.customQuickFilters[copied].name = true, smart.name
	settings.groupStates = {}
	registry:InvalidateCaches()
	scans = 0
	V:AssertEqual(select(3, getCounts()), 2, "A hidden smart filter cannot change the active label count")
	V:AssertEqual(scans, 0, "A smart group never enumerates logins while updating the label")
	V:AssertEqual(smartNames(), "B1,OnlineWoW", "GameTooltip sees the hidden group's secondary login")
	V:AssertEqual(scans, 2, "GameTooltip scans once per online account for a hidden presence rule")
	local rows = groupedTooltip()[smart.id]
	V:AssertEqual(#rows, 2, "The grouped broker includes the same hidden smart group matches")
	V:AssertEqual(scans, 4, "The grouped tooltip reuses its login scan for smart membership")
	settings.groupStates[smart.id] = true
	local names, header = smartNames()
	V:Assert(header and names == "", "A collapsed smart group keeps its header and hides its friends")
	settings.groupStates[smart.id], settings.quickFilter, settings.hideEmptyGroups = false, "offline", true
	settings.customQuickFilters[copied].ast = { type = "group", op = "AND", children = {
		{ type = "condition", field = "lastOnline", op = "gte", value = 90 },
	} }
	registry:InvalidateCaches()
	scans = 0
	V:AssertEqual(smartNames(), "B2", "A standalone offline filter keeps the smart group's age match")
	V:AssertEqual(scans, 0, "Age rules do not require new account reads")
	local offlineRows = groupedTooltip()[smart.id]
	V:AssertEqual(#offlineRows, 1, "The grouped tooltip supplies last login outside a custom selection")
	V:AssertEqual(offlineRows[1].id, "bnet_T2", "Both tooltips group the same offline account")
	settings.quickFilter = "all"
	settings.customQuickFilters[copied].ast.children[1] = { type = "condition", field = "favorite", op = "is", value = true }
	registry:InvalidateCaches()
	V:AssertEqual(smartNames(), "B1", "A favorite group can use the live account field")
	settings.customQuickFilters[copied].ast.children[1].field = "dnd"
	registry:InvalidateCaches()
	V:Assert(not select(2, smartNames()), "A smart group with no matches does not leave an empty header")
	for key, field in pairs({ isGameBusy = "dnd", isDND = "dnd", isGameAFK = "afk", isAFK = "afk" }) do
		focused[key] = true
		settings.customQuickFilters[copied].ast.children[1].field = field
		registry:InvalidateCaches()
		V:AssertEqual(smartNames(), "B1", "GameTooltip smart membership sees focused " .. key)
		V:AssertEqual(#groupedTooltip()[smart.id], 1, "The grouped broker sees focused " .. key)
		settings.quickFilter, settings.quickFilterVisibility[copied] = copied, true
		registry:InvalidateCaches()
		V:AssertEqual(select(3, getCounts()), 1, "A custom label sees focused " .. key)
		settings.quickFilter, settings.quickFilterVisibility[copied] = "hideafk", false
		registry:InvalidateCaches()
		V:AssertEqual(select(3, getCounts()), 1, "Hide AFK removes focused " .. key .. " from the label")
		V:AssertEqual(FallbackName(), "B3,OnlineWoW", "Hide AFK removes focused " .. key .. " from GameTooltip")
		V:AssertEqual(#groupedTooltip()[smart.id], 0, "Hide AFK removes focused " .. key .. " from the grouped tooltip")
		focused[key], settings.quickFilter = nil, "all"
	end
	env.BNGetNumFriends, BFL.modules.FriendsList, BFL.modules.Groups, BFL.modules.DB = oldTotal, oldRoster, oldGroups, db
	BFL.GetWoWFriendInfoByIndex, BFL.SplitPlayerName = savedFriendInfo, savedSplit
	BFL.GetSafeAccountName, env.C_BattleNet.GetFriendNumGameAccounts = safeName, getCount
	env.BetterFriendlistDB, BFL.GetBNetFriendInfo, env.GetServerTime = previous, savedAccount, oldTime
end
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
do
	local db, broker = env.BetterFriendlistDB, BFL.modules.Broker
	env.BetterFriendlistDB = { enableBetaFeatures = true }
	registry:NormalizeDB()
	env.BetterFriendlistDB.quickFilter = registry:CreateCustomQuickFilter("foreverruleset")
	local updates = 0
	BFL.modules.Broker = { ScheduleBrokerTextUpdate = function() updates = updates + 1 end }
	activeRules[1] = false
	assert(gameRulesChanged)()
	V:AssertEqual(updates, 1, "A copied My Ruleset filter refreshes the broker on rule changes")
	env.BetterFriendlistDB, BFL.modules.Broker = db, broker
	registry:InvalidateCaches()
end
V:Assert(not env.FriendsList:PassesFilters(multi), "A ruleset change invalidates cached filter results")
V:Assert(env.FriendsList:PassesFilters(other), "Current RP flags match the RP account")
activeRules[3] = true
gameRulesChanged()
V:Assert(not env.FriendsList:PassesFilters(other), "Hardcore does not match RP even when both flags are set")
do
	local account = { clientProgram = "WoW", wowProjectID = 18, isOnline = true,
		ruleSetDisplayName = "Hardcore", realmName = "CAMWOW EU5 Realm 6 PvP" }
	local friend = { type = "bnet", connected = true, gameAccountInfo = account }
	V:AssertEqual(registry:GetPlayerForeverRuleset(), "HARDCORE", "Older clients can use the Hardcore game rule")
	V:Assert(env.FriendsList:PassesFilters(friend), "The current Hardcore label wins over a cached PvP shard")
	V:Assert(registry:EvaluateQuickFilter("foreverruleset", { type = "wow", connected = true }), "Local Hardcore characters match")
	local reads = 0
	env.GetRealmName = function() return "CAMWOW EU5 Realm 9 RP PvP" end
	env.C_GameRules.IsHardcoreActive = function() reads = reads + 1; return true end
	activeRules[3] = false
	gameRulesChanged()
	V:AssertEqual(registry:GetPlayerForeverRuleset(), "HARDCORE", "The current Hardcore API wins over stale realm and flags")
	V:Assert(not registry:IsOtherForeverRuleset(friend, account), "Hardcore friends keep their normal colors")
	V:Assert(registry:IsOtherForeverRuleset(other, other.gameAccountInfo), "A different ruleset is dimmed for a Hardcore player")
	V:AssertEqual(reads, 1, "The Hardcore state is shared across rows until invalidated")
	env.C_GameRules.IsHardcoreActive = function() return false end
	gameRulesChanged()
	V:Assert(registry:IsOtherForeverRuleset(friend, account), "Leaving Hardcore invalidates the cached state")
	env.C_GameRules.IsHardcoreActive = function() error("unavailable") end
	env.GetRealmName = nil
	activeRules[3] = true
	gameRulesChanged()
	V:AssertEqual(registry:GetPlayerForeverRuleset(), "HARDCORE", "A failed query falls back to the game rule")
	env.C_GameRules.IsHardcoreActive = nil
end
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
-- Exercise the broker's invitation-state event gate, count cache and live tooltip
-- projection. Registry eligibility itself is covered separately above.
do
	local events, timers, reads = {}, {}, {}
	local busy, tooltipUpdates = false, 0
	local mobileFocus = { clientProgram = "BSAp", isOnline = true }
	local available = { isInCurrentRegion = true, playerGuid = "Player-57", clientProgram = "WoW", isOnline = true, gameAccountID = 57, characterName = "Second",
		characterLevel = 80, areaName = "Zone", realmName = "Realm", className = "Mage" }
	local offline = { clientProgram = "WoW", isOnline = false }
	local logins = { { mobileFocus, available }, { offline }, { available } }
	BFL.IsRetail, BFL.IsForever, BFL.IsMainline = true, false, true
	BFL.modules.QuickFilters = nil
	local secret = setmetatable({}, { __index = function() error("protected record read") end })
	BFL.IsSecret = function(_, value) return rawequal(secret, value) end
	execute(read("Utils/FriendActions.lua"), "Broker identity capture")
	BFL.modules.FriendsList = env.FriendsList
	env.GetNumGroupMembers, env.IsInRaid = function() return busy and 5 or 0 end, function() return false end
	env.FriendsList.IsInviteTargetInGroup = function(_, _, _, guid) return guid == "Player-2" end
	env.FriendsList.GetGameAccountInviteRestriction = function(_, game) return game == available and 0 or 1 end
	execute("local INVITE_RESTRICTION_NONE = 0\n"
		.. between(friendsSource, "function FriendsList:IsReadableInviteRecord(", "function FriendsList:GetGameAccountInviteRestriction(")
		.. between(friendsSource, "function FriendsList:IsFocusedAccountMobileOnly(", "-- Sync groups from Groups module")
		.. between(friendsSource, "local function SelectionInviteSlots(", "local function GetSelectionInvite("),
		"Broker invitation target selection")
	env.BetterFriendlistDB = { brokerEnabled = true, quickFilter = "invitable", brokerShowLabel = false,
		treatMobileAsOffline = true, enableBetaFeatures = true }
	registry:InvalidateCaches()
	registry:NormalizeDB()
	env.BNGetNumFriends = function() return #logins, 2 end
	BFL.GetWoWFriendInfoByIndex = function(i) return { name = "Player" .. i, guid = "Player-" .. i, connected = true } end
	BFL.GetBNetFriendInfo = function(i)
		return { isFriend = true, bnetAccountID = i, battleTag = "Test#" .. i, gameAccountInfo = logins[i][1] }
	end
	env.C_BattleNet.GetFriendNumGameAccounts = function(i) reads[i] = (reads[i] or 0) + 1; return #logins[i] end
	env.C_BattleNet.GetFriendGameAccountInfo = function(i, k) return logins[i][k] end
	function BFL:RegisterEventCallback(event, callback, _, gate) events[event] = { callback, gate } end
	env.C_QuestSession = { Exists = function() return false end }
	env.C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
	local broker, state, label = execute(brokerSource:gsub("return Broker%s*$",
		"dataObject = {}; return Broker, viewState, dataObject"), "Broker invitation updates")
	broker:RegisterEvents()
	broker:UpdateBrokerText(true)
	V:AssertEqual(label.text, "3/5", "Broker counts the WoW GUID and two BNet contacts, including a mobile focus")
	broker:UpdateBrokerText(true)
	V:AssertEqual(reads[1], 1, "Cached invitation counts reuse secondary account reads")
	V:Assert(not reads[2] and not reads[3], "No extra reads for offline contacts or a matching primary login")
	local function fire(event)
		local callback, gate = table.unpack(events[event])
		if gate.active then callback() end
	end
	local function fireQueueChanges()
		for _, event in ipairs({ "LFG_UPDATE", "LFG_LIST_APPLICATION_STATUS_UPDATED", "UPDATE_BATTLEFIELD_STATUS",
			"QUEST_SESSION_CREATED", "QUEST_SESSION_DESTROYED", "QUEST_SESSION_JOINED", "QUEST_SESSION_LEFT" }) do
			V:Assert(events[event][2] == events.GROUP_ROSTER_UPDATE[2], event .. " uses the invitation gate")
			fire(event)
		end
	end
	busy = true
	fireQueueChanges()
	fire("GROUP_ROSTER_UPDATE")
	fire("SOCIAL_QUEUE_UPDATE")
	fire("PARTY_LEADER_CHANGED")
	V:AssertEqual(#timers, 1, "Roster/leader changes coalesce with the broker tooltip closed")
	table.remove(timers, 1)()
	V:AssertEqual(reads[1], 1, "A full group only reads the roster totals")
	V:AssertEqual(label.text, "0/5", "The invitation count changes without a friend status event")
	BFL.QTip = {}
	state.tooltip = { IsShown = function() return true end, IsMouseOver = function() return true end }
	broker.RefreshTooltip = function() tooltipUpdates = tooltipUpdates + 1 end
	busy = false
	fire("GROUP_ROSTER_UPDATE")
	fire("PARTY_LEADER_CHANGED")
	while #timers > 0 do table.remove(timers, 1)() end
	V:AssertEqual(tooltipUpdates, 1, "The observed invitation tooltip refreshes once per burst")
	V:AssertEqual(label.text, "3/5", "The count recovers without an online/offline event")
	local project = execute(
		between(tooltipSource, "local function ApplyGameAccountToFriend(", "local function CreateAdvancedTooltip(")
		.. [[return function(friend)
			local settings = BetterFriendlistDB
			local groupsData, groupedFriends = {}, { nogroup = {} }
			local groupCounts = { nogroup = { total = 0, online = 0 } }
		]]
		.. between(tooltipSource, "\tlocal groupIds, assignedGroups = {}, {}", "\n\tif sample then")
		.. "\nProcessFriend(friend, true)\nreturn groupedFriends.nogroup[1]\nend", "Broker invite tooltip row")
	local account = BFL.GetBNetFriendInfo(1)
	local row = project({ type = "bnet", connected = true, gameAccountInfo = mobileFocus,
		accountInfo = account, gameAccounts = logins[1] })
	V:Assert(row and row.gameAccountID == 57 and row.characterName == "Second" and row.client == "WoW",
		"Tooltip shows the eligible login rather than the focused app")
	V:Assert(account.gameAccountInfo == mobileFocus, "The native focused login stays intact")
	env.ApplyGameAccountToFriend = execute(between(tooltipSource, "local function ApplyGameAccountToFriend(",
		"local function CreateAdvancedTooltip(") .. "\nreturn ApplyGameAccountToFriend", "Broker fallback login")
	BFL.modules.Groups = {
		GetDisplayGroups = function() return { nogroup = group } end,
		GetDisplayOrder = function() return { group }, { nogroup = 1 } end,
	}
	env.FriendsList.CreateDisplayGroupContext = function() return {} end
	env.FriendsList.CollectDisplayGroups = function(_, _, _, ids) ids[1] = "nogroup" end
	BFL.GetSafeAccountName = function(_, _, tag) return tag end
	BFL.NormalizeWoWFriendName = function(_, name) return name end
	local secondaryZone = false
	fallback({ AddLine = function() end, AddDoubleLine = function(_, left, right)
		if left:find("Test#1", 1, true) and right == "Zone" then secondaryZone = true end
	end })
	V:Assert(secondaryZone, "GameTooltip fallback shows the matching login's zone")
	local originalInfo = BFL.GetBNetFriendInfo
	for _, unsafe in ipairs({ secret, { gameAccountInfo = secret }, { gameAccountInfo = { isOnline = secret } } }) do
		BFL.GetBNetFriendInfo = function() return unsafe end
		fire("SOCIAL_QUEUE_UPDATE")
		while #timers > 0 do table.remove(timers, 1)() end
		V:AssertEqual(label.text, "1/5", "Protected presence never counts as an invitable friend")
	end
	BFL.GetBNetFriendInfo = originalInfo
	logins[1] = { mobileFocus }
	fire("SOCIAL_QUEUE_UPDATE")
	while #timers > 0 do table.remove(timers, 1)() end
	V:AssertEqual(label.text, "2/5", "A standalone mobile login does not pass")
	logins[1] = { mobileFocus, available }
	logins[3], available.playerGuid = { available, secret }, nil
	fire("SOCIAL_QUEUE_UPDATE")
	while #timers > 0 do table.remove(timers, 1)() end
	V:AssertEqual(label.text, "2/5", "Only a complete account snapshot permits a unique GUID-less Retail login")
	logins[3], available.playerGuid = { available }, "Player-57"
	local negative = registry:CreateCustomQuickFilter("invitable")
	local condition = registry:GetSettingsTemplateRules("filter", negative)
	condition.children[1].value = false
	registry:UpdateCustomQuickFilter(negative, { ast = condition })
	env.BetterFriendlistDB.quickFilter = negative
	broker:UpdateBrokerText(true)
	V:AssertEqual(label.text, "2/5", "Negating eligibility sees all game accounts before evaluation")
	BFL.L.BROKER_MATCHING_FRIENDS = "matching %d/%d"
	V:AssertEqual(broker:FormatFilterCount(negative, 2, 5, "BROKER_ONLINE_FRIENDS_COUNT"), "matching 2/5", "mixed results")
	V:AssertEqual(broker:FormatFilterCount("offline", 3, 5, "BROKER_ONLINE_FRIENDS_COUNT"), "matching 3/5", "offline results")
	V:AssertEqual(broker:FormatFilterCount("online", 2, 5, "BROKER_ONLINE_FRIENDS_COUNT"), "2/5", "online count")
	local alreadyGrouped = { type = "wow", name = "Player2", guid = "Player-2", connected = true }
	local offlineContact = { type = "bnet", connected = false, gameAccountInfo = offline }
	local matches = tooltipFilter(bucketFriends(negative, { row, alreadyGrouped, offlineContact })).nogroup
	V:Assert(#matches == 2 and matches[1] == alreadyGrouped and matches[2] == offlineContact,
		"Custom invitation rules retain offline friends until the grouped tooltip evaluates the full expression")
	local fallbackRows = {}
	fallback({ AddLine = function() end, AddDoubleLine = function(_, left)
		local name = left:match("^  (%S+) ")
		if name then fallbackRows[#fallbackRows + 1] = name end
	end })
	table.sort(fallbackRows)
	V:AssertEqual(table.concat(fallbackRows, ","), "Player2,Test#2", "GameTooltip agrees with the negative invitation count")
	V:Assert(events.GROUP_ROSTER_UPDATE[2].active, "A custom invitation rule observes roster changes")
	env.BetterFriendlistDB.quickFilter = "online"
	env.BetterFriendlistDB.treatMobileAsOffline = false
	broker:UpdateBrokerText(true)
	fire("GROUP_ROSTER_UPDATE")
	fire("PARTY_LEADER_CHANGED")
	fireQueueChanges()
	V:AssertEqual(#timers, 0, "Other filters schedule no work for party changes")
	local previousUpdates = tooltipUpdates
	broker:SetObservingInviteGroups(true)
	broker:UpdateBrokerText(true)
	fire("GROUP_ROSTER_UPDATE")
	fireQueueChanges()
	V:AssertEqual(#timers, 1, "An observed smart invitation group schedules only a tooltip update")
	table.remove(timers, 1)()
	V:AssertEqual(tooltipUpdates, previousUpdates + 1, "Invite state refreshes the group even under the online filter")
	broker:SetObservingInviteGroups(false)
	fire("GROUP_ROSTER_UPDATE")
	V:AssertEqual(#timers, 0, "Closing the smart group tooltip restores the inactive event gate")
	-- A hidden invitation group must not switch the clicked row to another
	-- login, nor lose the offline contact when no game record is available.
	local hidden = registry:CreateCustomQuickFilter("invitable")
	local db = env.BetterFriendlistDB
	db.quickFilterVisibility[hidden], db.customQuickFilters[hidden].smartGroup = false, true
	registry:InvalidateCaches()
	local plan = assert(registry:GetSmartGroupPlans())[1]
	local inviteGroup = { id = "smart:" .. hidden, virtualSmartGroup = true, name = "Eligible", smartPlan = plan }
	local groups, list = BFL.modules.Groups, BFL.modules.FriendsList
	groups.GetDisplayGroups = function() return { [inviteGroup.id] = inviteGroup, nogroup = group } end
	groups.GetDisplayOrder = function() return { inviteGroup, group }, {} end
	list.CreateDisplayGroupContext = function() return { smartGroups = { inviteGroup }, smartUsesInviteState = plan.usesInviteState } end
	list.CollectDisplayGroups = function(_, friend, _, ids)
		ids[1] = registry:EvaluateSmartGroup(plan, friend) and inviteGroup.id or "nogroup"
	end
	db.treatMobileAsOffline = true
	local matches, currentGroup = {}, ""
	fallback({ AddLine = function(_, text) currentGroup = text end, AddDoubleLine = function(_, text)
		if currentGroup == inviteGroup.name then matches[#matches + 1] = text:match("^  (%S+) ") end
	end })
	table.sort(matches)
	V:AssertEqual(table.concat(matches, ","), "Player1,Test#1,Test#3", "An invite group sees the playable login behind mobile")
	V:Assert(logins[1][1] == mobileFocus and db.quickFilter == "online", "The invitation group leaves the focused login and active filter alone")
	local hadOffline = false
	db.quickFilter, logins[2] = "offline", {}
	fallback({ AddLine = function() end, AddDoubleLine = function(_, text)
		if text:find("Test#2", 1, true) then hadOffline = true end
	end })
	V:Assert(hadOffline, "An unrelated invite group preserves offline friends without a game record")
	db.quickFilter, db.treatMobileAsOffline, logins[2] = "online", false, { offline }
	db.customQuickFilters[hidden].smartGroup = nil
	registry:InvalidateCaches()

	-- Alt-clicking an Invitable row can only send a direct invite, even if
	-- the player's role or the target's queue state changes while hovering.
	local click = execute(between(tooltipSource, "local function SmartInviteOrJoin(", "local function OpenFriendContextMenu(")
		.. "\nreturn SmartInviteOrJoin", "Broker invitation click")
	local assistant, action, calls = true, "INVITE", {}
	env.IsInGroup, env.IsInRaid = function() return true end, function() return true end
	env.GetNumGroupMembers = function() return 3 end
	env.UnitIsGroupLeader = function() return false end
	env.UnitIsGroupAssistant = function() return assistant end
	env.GetDisplayedInviteType = function() return action end
	env.GetBNetFilterGameAccounts = getFilterAccounts
	BFL.GetWoWFriendInfo = function() return BFL.GetWoWFriendInfoByIndex(1) end
	BFL.RequestInviteFromUnit = function() error("Invitable turned a click into a join request") end
	BFL.BNInviteFriend = function(id) calls[#calls + 1] = id end
	BFL.InviteUnit = function(name) calls[#calls + 1] = name end
	local wowRow = { type = "wow", fullName = "Player1", guid = "Player-1" }
	env.BetterFriendlistDB.quickFilter = "invitable"
	click("bnet", row)
	click("wow", wowRow)
	V:AssertEqual(table.concat(calls, ","), "57,Player1", "Assistant invites the displayed game account and WoW character")
	available.playerGuid = nil
	click("bnet", row)
	V:AssertEqual(calls[3], 57, "The selected GUID-less Retail login is still unique at click time")
	logins[1][3] = secret
	click("bnet", row)
	V:AssertEqual(#calls, 3, "An incomplete fresh snapshot cannot authorize an ambiguous account-only invite")
	logins[1][3], available.playerGuid = nil, "Player-57"
	assistant = false
	click("bnet", row)
	click("wow", wowRow)
	assistant, action = true, "REQUEST_INVITE"
	env.BetterFriendlistDB.quickFilter = "online"
	click("bnet", row, true)
	click("wow", wowRow, true)
	V:AssertEqual(#calls, 3, "Lost permissions or a changed action cancel even an old Invitable row")
end
io.write("[OK] Forever filter smoke: " .. assertions .. " assertions, including real menu, list, broker count and tooltip paths\n")
