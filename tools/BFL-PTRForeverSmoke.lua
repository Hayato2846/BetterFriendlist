-- Lua 5.4: lua tools/BFL-PTRForeverSmoke.lua <repo> [Retail PTR2 source]
-- Runs production guards, normalization, query storage and UI callbacks.
-- Secret sentinels are regressions checks, not proof of Blizzard secure access.
local repo = assert(arg[1], "repository root required")
local function read(path)
	local file = assert(io.open(repo .. "/" .. path, "rb"))
	local content = file:read("*a"); file:close(); return content
end
local function between(source, first, last)
	local start = assert(source:find(first, 1, true), first)
	local finish = assert(source:find(last, start + #first, true), last)
	return source:sub(start, finish - 1)
end
local assertions = 0
local function check(value, message) assertions = assertions + 1; assert(value, message) end
local function equal(actual, expected, message) check(actual == expected, message) end
local secret = setmetatable({}, {
	__index = function() error("secret indexed") end,
	__tostring = function() error("secret formatted") end,
	__concat = function() error("secret concatenated") end,
	__lt = function() error("secret compared") end,
	__sub = function() error("secret subtracted") end,
})
local restricted, inCombat, mutationCount = false, false, 0
local BFL = { modules = {}, L = {}, IsRetail = true, IsMainline = true }
function BFL:RegisterModule(name, module) self.modules[name] = module; return module end
function BFL:GetModule(name) return self.modules[name] end
function BFL:RegisterLocale() end
function BFL:IsSecret(value) return rawequal(value, secret) end
function BFL:IsActionRestricted() return restricted end
function BFL:IsGameRuleActive() return false end
local env = setmetatable({ BFL = BFL, BFL_LOCALE_ENUS = BFL.L, SlashCmdList = {},
	InCombatLockdown = function() return inCombat end,
	UNKNOWN = "Unknown", UNKNOWNOBJECT = "Unknown object", GetServerTime = function() return 1000 end,
	SecondsToTime = function(seconds) return tostring(seconds) .. "s" end,
	Enum = { BattleNetFriendLevel = { BattleTag = 1, RealID = 2, Title = 3 } },
	C_FriendList = {}, C_PartyInfo = {}, C_BattleNet = {},
	UnitExists = function(unit) return unit == "raid1" end,
	UnitFullName = function() return "Ada", "OtherRealm" end,
	GetNormalizedRealmName = function() return "MyRealm" end,
}, { __index = _G })
env._G = env
local function execute(source, label) return assert(load(source, "@" .. label, "t", env))("BetterFriendlist", BFL) end
execute(read("Locales/enUS.lua"), "locales")
execute(read("Utils/ClassicCompat.lua"), "compatibility")

local lfgUnlocked = false
env.C_SocialQueue = { IsSystemSupported = function() return true end, IsSystemEnabled = function() return true end }
env.Enum.PremadeGroupFinderStyle = { Vanilla = 1 }
env.C_LFGList = { GetPremadeGroupFinderStyle = function() return 1 end }
env.C_LFGInfo = {
	CanPlayerUseGroupFinder = function() return true end,
	CanPlayerUsePremadeGroup = function() return lfgUnlocked, "Requires level 10" end,
}
check(BFL.IsSocialQueueEnabled(), "Mainline without the Forever gate keeps its own Quick Join availability")
BFL.IsForever = true
local canUse, reason = BFL.GetQuickJoinGroupFinderAccess()
check(not canUse and reason == "Requires level 10", "Forever uses the native premade gate and localized reason")
check(not BFL.IsSocialQueueEnabled(), "The Forever social queue is hidden while Group Finder is locked")
lfgUnlocked = true
check(BFL.IsSocialQueueEnabled(), "Forever Quick Join becomes available when the native gate opens")
env.C_LFGList.GetPremadeGroupFinderStyle = function() return 2 end
env.C_LFGInfo.CanPlayerUseGroupFinder = function() return secret end
check(not BFL.IsSocialQueueEnabled(), "Unreadable Group Finder availability fails closed")
env.C_SocialQueue, env.C_LFGList, env.C_LFGInfo, BFL.IsForever = nil, nil, nil, nil

execute(read("Modules/GuildRosterData.lua"), "guild roster")
local guildRoster = BFL:GetModule("GuildRosterData")
local protectedTable = setmetatable({}, {
	__index = function() error("protected table read") end,
})
local clubMemberIDs = secret
local clubLookups = 0
env.issecrettable = function(value) return rawequal(value, protectedTable) end
env.C_Club = {
	GetGuildClubId = function() return 10 end,
	GetClubMembers = function() return clubMemberIDs end,
	GetMemberInfo = function(_, id)
		clubLookups = clubLookups + 1
		if id == 1 then
			return protectedTable
		end
		return { name = "Ada-OtherRealm", guid = secret, memberId = secret, profession1ID = 164 }
	end,
}
BFL.HasSecretValues = true
local guildMembers = { { fullName = "Ada-OtherRealm", name = "Ada", guid = "" } }
equal(guildRoster:EnrichRosterWithClubInfo(guildMembers), guildMembers, "Secret club list preserves the base roster")
check(guildMembers[1].clubId == nil and guildRoster.clubMemberSnapshotCache == nil,
	"Secret club list is skipped without caching a failed snapshot")
clubMemberIDs = protectedTable
check(guildRoster:GetClubMemberSnapshot() == nil, "Tables with protected contents cannot be iterated")
clubMemberIDs = { secret, 1, 2 }
guildRoster:EnrichRosterWithClubInfo(guildMembers)
equal(clubLookups, 2, "Only readable member IDs are passed to the club API")
equal(guildMembers[1].memberId, 2, "A secret profile member ID falls back to the readable list ID")
equal(guildMembers[1].profession1ID, 164, "A readable profile still enriches the roster")
equal(guildMembers[1].guid, "", "A secret profile GUID stays out of the roster")
env.C_Club, env.issecrettable, BFL.HasSecretValues = nil, nil, nil

do
	local events, reads, requests, paints = {}, 0, 0, 0
	local parentShown, tabShown = false, true
	env.BetterFriendsFrame = {
		IsShown = function() return parentShown end,
		GuildFrame = { IsShown = function() return tabShown end },
	}
	env.C_GuildInfo = { GetGuildNewsInfo = function() reads = reads + 1; return { newsType = 1 } end }
	env.GetNumGuildNews = function() return 2 end
	env.QueryGuildNews = function() requests = requests + 1 end
	local register = BFL.RegisterEventCallback
	BFL.RegisterEventCallback = function(_, event, handler) events[event] = handler end
	local guild = read("Modules/GuildFrame.lua")
	local create = "local GuildFrame = { headerDetailMode = 'news' }\n"
		.. "local GUILD_NEWS_MAX_ENTRIES = 50\nlocal GetGuildRosterData = ...\n"
	local frame = assert(load(create
		.. between(guild, "local function IsGuildFrameVisible()", "local function MarkDisplayListDirty(")
		.. between(guild, "function GuildFrame:RegisterGuildEvents()", "function GuildFrame:EnsureEnabled()")
		.. between(guild, "function GuildFrame:RefreshGuildNews()", "-- Kept as a compatibility entry point")
		.. "return GuildFrame", "@guild news visibility", "t", env))(function() return guildRoster end)
	frame.UpdateGuildFeatureBar = function() paints = paints + 1 end
	frame.UpdateHeaderEditButtons = function() end
	frame:RegisterGuildEvents()
	events.GUILD_NEWS_UPDATE()
	equal(reads, 0, "A news event never enumerates entries behind a hidden parent")
	parentShown, tabShown = true, false
	events.GUILD_NEWS_UPDATE()
	equal(reads, 0, "A news event skips a hidden Guild tab")
	tabShown, frame.headerDetailMode = true, "motd"
	events.GUILD_NEWS_UPDATE()
	equal(reads, 0, "A news event skips the guild message view")
	frame:SetGuildHeaderMode("news")
	check(requests == 1 and reads == 2 and #frame.guildNewsEntries == 2, "Entering News requests and displays fresh entries")
	local painted = paints
	events.GUILD_NEWS_UPDATE()
	check(reads == 4 and paints == painted + 1, "A visible news panel refreshes on its update event")
	BFL.RegisterEventCallback = register
	env.BetterFriendsFrame, env.C_GuildInfo, env.GetNumGuildNews, env.QueryGuildNews = nil, nil, nil, nil
end

do
	local shown, rendered = false, 0
	local tab = {
		IsShown = function() return true end,
		ScrollBox = { SetDataProvider = function() rendered = rendered + 1 end },
	}
	env.BetterFriendsFrame = { IsShown = function() return shown end, RecentAlliesFrame = tab }
	env.ScrollBoxConstants = {}
	local function yes() return true end
	local allies = { searchText = "", tableStyle = false, view = {}, IsSystemEnabled = yes, IsDataReady = yes,
		SetLoadingSpinnerShown = function() end, BuildDataProvider = function() return {} end }
	local source = read("BetterFriendlist_Interactions/Modules/RecentAlliesView.lua")
	assert(load("local RecentAllies = ...\n"
		.. between(source, "function RecentAllies:Refresh(", "function RecentAllies:HasActiveFilters()")
		.. read("Modules/RecentAllies.lua"):match("(function RecentAllies:SetSearchText.*)"),
		"@recent allies visibility", "t", env))(allies)
	local message, target
	local previous = BFL.SetSocialListMessage
	BFL.SetSocialListMessage = function(_, _, text, resetTab) message, target = text, resetTab end
	local hadRecentAllies = BFL.HasRecentAllies
	BFL.HasRecentAllies = true
	allies:SetSearchText("a")
	equal(rendered, 0, "A selected Recent Allies tab does not render under a closed parent")
	shown = true
	allies:Refresh(tab)
	equal(rendered, 1, "The visible Recent Allies tab can render the saved search state")
	local spinner, cleared
	allies.SetLoadingSpinnerShown = function(_, _, value) spinner = value end
	allies.view.GetDataProvider = yes
	allies.view.RemoveDataProvider = function() cleared = true end
	allies.BuildDataProvider = function() return {}, 0, "SOCIAL_VIEW_NO_MATCH" end
	allies:Refresh(tab)
	equal(target, 2, "recent allies has its own search reset")
	allies.BuildDataProvider = function() return {}, 0, "SOCIAL_ALLIES_EMPTY" end
	allies:Refresh(tab)
	equal(target, nil, "empty source has no misleading filter reset")
	allies.IsDataReady = function() return false end
	allies:Refresh(tab)
	equal(spinner and cleared and message == nil, true, "loading hides the stale list and reset")
	allies.IsSystemEnabled = function() return false end
	allies:Refresh(tab)
	equal(not spinner and message == BFL.L.RECENT_ALLIES_SYSTEM_UNAVAILABLE, true, "disabled system has no spinner")
	BFL.SetSocialListMessage = previous
	env.BetterFriendsFrame, env.ScrollBoxConstants, BFL.HasRecentAllies = nil, nil, hadRecentAllies
end

local dropdown = {
	SetupMenu = function() end,
	SetSelectionText = function(self, callback) self.selectionText = callback end,
	SetSelectionTranslator = function() error("A combined filter must not use per-selection translation") end,
}
BFL.InitializeDropdown(dropdown, { getCombinedSelectionText = function() return "Online" end })
equal(dropdown.selectionText({ { data = "online" }, { data = "all_professions" } }), "Online",
	"The guild dropdown summarizes the complete selection once")

check(BFL.IsRaidListSupported() and BFL.IsRaidListEnabled() and BFL.CanPromoteToLeader(), "Older clients retain existing capabilities")
for _, key in ipairs({ "IsRaidListSupported", "IsRaidListEnabled", "CanPromoteToLeader" }) do
	env.C_PartyInfo[key] = function() return false end
	check(not BFL[key](), key .. " respects disabled state")
	env.C_PartyInfo[key] = function() return secret end
	check(not BFL[key](), key .. " rejects secret state")
	env.C_PartyInfo[key] = function() error("unavailable") end
	check(not BFL[key](), key .. " fails closed on API error")
	env.C_PartyInfo[key] = function() return true end
end
env.C_BattleNet.AreRealIDFriendsEnabled = function() return false end
check(not BFL.AreRealIDFriendsEnabled(), "Modern Real ID capability wins")
env.C_BattleNet.AreRealIDFriendsEnabled = nil
env.BNGetInfo = function() return nil, nil, nil, nil, nil, nil, true end
check(BFL.AreRealIDFriendsEnabled(), "Legacy Real ID uses the seventh return")
equal(BFL.GetBNetFriendLevelLabel(secret), nil, "Secret levels have no badge")
equal(BFL.GetBNetFriendLevelLabel(999), nil, "Unknown levels are not guessed")
equal(BFL.GetBNetFriendLevelLabel(3), BFL.L.FRIEND_TYPE_WOW, "Title friends have the WoW badge")
check(not BFL.IsTitleFriend(secret), "A secret account is never indexed for Title metadata")
for _, entry in ipairs({ { accountInfo = secret }, { friendLevel = secret },
	{ friendLevel = 3, connected = secret }, { friendLevel = 3, isOnline = secret },
	{ friendLevel = 3, gameAccountInfo = secret }, { friendLevel = 3, gameAccountInfo = { isOnline = secret } } }) do
	check(not BFL.IsOfflineTitleFriend(entry), "Unreadable Title metadata never enters offline comparisons")
end
check(BFL.IsOfflineTitleFriend({ friendLevel = 3, gameAccountInfo = { isOnline = false } }), "Readable offline Title metadata remains available")
local lastName
local function mutate(name) mutationCount = mutationCount + 1; lastName = name end
for _, key in ipairs({ "PromoteToLeader", "PromoteToAssistant", "DemoteAssistant", "ConvertToRaid", "ConvertToParty", "InviteUnit" }) do env.C_PartyInfo[key] = mutate end
env.C_BattleNet.SetBlocked = mutate
local function attemptActions()
	BFL.PromoteToLeader("raid1"); BFL.PromoteToAssistant("raid1"); BFL.DemoteAssistant("raid1")
	BFL.ConvertToRaid(); BFL.ConvertToParty(); BFL.SetBNetBlocked(42, true)
end
inCombat = true; attemptActions(); equal(mutationCount, 0, "Combat prevents restricted social mutations")
inCombat, restricted = false, true; attemptActions()
equal(mutationCount, 1, "The general restriction still blocks other social actions")
equal(lastName, "Ada-OtherRealm", "Assistant promotion retains its exact target when only general addon restrictions are active")
mutationCount = 0
restricted = false
env.C_PartyInfo.CanPromoteToLeader = function() return false end
check(not BFL.PromoteToLeader("raid1"), "Leader promotion checks permission at execution")
equal(mutationCount, 0, "Denied promotion never invokes the mutation")
env.C_PartyInfo.CanPromoteToLeader = function() return true end
check(BFL.PromoteToLeader("raid1"), "Explicit unrestricted promotion remains callable")
equal(lastName, "Ada-OtherRealm", "Promotion preserves the exact cross-realm identity")
local before = mutationCount
BFL.PromoteToLeader(secret); BFL.PromoteToAssistant(secret); BFL.DemoteAssistant(secret)
BFL.SetBNetBlocked(secret, true); BFL.SetBNetBlocked(42, secret); BFL.InviteUnit(secret)
equal(mutationCount, before, "Secret action arguments never reach a C API")
env.UnitFullName = function() return secret, "Realm" end
check(not BFL.PromoteToLeader("raid1"), "Secret unit lookup fails closed")
equal(mutationCount, before, "Secret unit names cannot be promoted")
env.UnitFullName = function() return "Ada", "OtherRealm" end
local unitExists = env.UnitExists
for _, lookup in ipairs({ function() return secret end, function() error("lookup unavailable") end, function() return nil end }) do
	env.UnitExists = lookup
	check(not BFL.PromoteToLeader("raid1"), "Unreadable unit existence must not become a raw unit-token mutation")
end
env.UnitExists = unitExists
BFL.SetBNetBlocked(0, true); BFL.SetBNetBlocked(-1, true); BFL.SetBNetBlocked(0/0, true); BFL.SetBNetBlocked(math.huge, true)
equal(mutationCount, before, "Invalid account IDs never reach the native setter")
inCombat = true
check(BFL.InviteUnit("Ada"), "Readable invite targets keep the existing combat-capable API path")
inCombat = false
before = mutationCount

env.FriendTags = {}
env.IsSecret = function(value) return BFL:IsSecret(value) end
local tagsDB = { friendBlizzardTags = {} }
function env.FriendTags:GetFriendUID() return "bnet_42" end
function env.FriendTags:BuildSupportedBlizzardTagPayload() return { raiding = true }, { 1 } end
function env.FriendTags:NormalizeDB() return tagsDB end
function env.FriendTags:AreBlizzardTagsEnabled() return true end
env.CopySet = function(value) local result = {}; for k, v in pairs(value) do result[k] = v end; return result end
env.RefreshFriendAssignment = function() end
env.C_BattleNet.SetFriendTags = mutate
local tagSource = read("Modules/FriendTags.lua")
execute(between(tagSource, "function FriendTags:TrackPendingBlizzardTags(", "function FriendTags:GetBlizzardTagIdSetForFriend(")
	.. between(tagSource, "function FriendTags:SetBlizzardTagsForFriend(", "function FriendTags:GetLocalBlizzardHandoffInfo("), "Native tag mutation")
check(not env.FriendTags:SetBlizzardTagsForFriend({ type = "bnet", bnetAccountID = secret }, {}, { userInitiated = true }), "Secret tag account IDs are rejected before identity lookup")
check(not env.FriendTags:SetBlizzardTagsForFriend({ type = "bnet", bnetAccountID = 42 }, {}, {}), "Native tags require the existing explicit-user gate")
equal(mutationCount, before, "Rejected tag changes do not call the C API")
check(env.FriendTags:SetBlizzardTagsForFriend({ type = "bnet", bnetAccountID = 42 }, {}, { userInitiated = true }), "Readable user-initiated tags keep their native API path")
equal(mutationCount, before + 1, "A valid tag change invokes the mutation once")
before = mutationCount

-- The complete module loads with APIs absent on Classic as well.
env.LOCALIZED_CLASS_NAMES_MALE, env.LOCALIZED_CLASS_NAMES_FEMALE = {}, {}
local who = execute(read("Modules/WhoFrame.lua"), "WhoFrame")
local addon = "BetterFriendlist_DirectoryViews"
local namespace = {}
env.BetterFriendlist = BFL
for _, file in ipairs({ "Namespace.lua", "WhoFrameRenderer.lua", "WhoWindow.lua" }) do
	local path = addon .. "/" .. file
	assert(load(read(path), "@" .. path, "t", env))(addon, namespace)
end
local calls = {}
who._testFriendListAPI = { GetWhoRaceFilters = function() return {} end,
	SendWho = function(...) calls[#calls + 1] = table.pack(...) end }
check(not who:HasStructuredWhoFilters(), "API presence cannot enable addon-created structured filters")
check(who:DispatchWhoRequest("Ada", 1, { classIDs = { 1 } }), "Text dispatch remains available")
equal(calls[1].n, 2, "Production dispatch keeps the proven two-argument signature")
check(not who:DispatchWhoRequest(secret, 1), "Secret Who input is rejected")
equal(#calls, 1, "Rejected input performs no request")
local testAPI = who._testFriendListAPI
who._testFriendListAPI = nil
local productionCall
env.C_FriendList.SendWho = function(...) productionCall = table.pack(...) end
check(who:DispatchWhoRequest("Ada", 1, { classIDs = { 1 } }), "The non-test production dispatch remains callable")
equal(productionCall.n, 2, "The real C API path also excludes restricted structured payloads")
who._testFriendListAPI = testAPI
local originalAvailable = who.IsAvailable
who.IsAvailable = function() return true end
env.GetTime = function() return 100 end
env.UnitLevel, env.GetRealZoneText, env.GetMaxPlayerLevel = function() return 80 end, function() return secret end, function() return 80 end
local whoTimer
env.C_Timer = { NewTimer = function(_, callback)
	whoTimer = { callback = callback, Cancel = function(self) self.cancelled = true end }
	return whoTimer
end }
env.C_FriendList.SetWhoToUi = function(value) check(value == true, "Who routing stays with the submitted query") end
env.BetterFriendsFrame = { IsShown = function() return true end, WhoFrame = {
	IsShown = function() return true end,
	GroupInviteButton = { Disable = function() end },
	AddFriendButton = { Disable = function() end },
} }
local beforeRestrictedWho = #calls
inCombat = true
check(who:SendWhoRequest("Ada", 1), "Who submits to the native client during restrictions")
equal(#calls, beforeRestrictedWho + 1, "Restricted Who clicks submit exactly once")
check(who.whoPending, "A submitted query waits for its native result")
check(who:ReleaseNativeWhoRequest(who.nativeWhoRequestGuard), "The request can complete during restrictions")
check(whoTimer.cancelled and not who.whoPending, "Completing the request cancels its timeout and spinner")
who.lastWhoSendTime = nil
inCombat = false
check(not who:SendWhoRequest(secret, 1) and not who:SendWhoRequest({}, 1), "Unreadable Who requests are rejected at the boundary")
check(not who.whoPending, "Rejected Who requests never start a stale spinner")
check(not who:SendWhoRequest("", 1), "Generated default queries also reject secret zone metadata")
check(not who.whoPending, "An unreadable default query cannot suspend native listeners or start pending state")
who.IsAvailable = originalAvailable
who.builder = { selectedClass = "Mage", selectedRace = "Human", selectedClasses = { Mage = true }, selectedRaces = { Human = true } }
local query, filters = who:BuildBuilderRequest()
check(query:find('c-"Mage"', 1, true) and query:find('r-"Human"', 1, true), "Text fallback retains every selected filter")
equal(filters, nil, "Text fallback never silently drops filters into a restricted payload")

local values = { whoSearchHistoryEnabled = true, whoSearchHistoryMax = 3 }
local db = BFL:RegisterModule("DB", {})
function db:Get(key, default) if values[key] ~= nil then return values[key] end; return default end
function db:Set(key, value) values[key] = value end
execute(read("Modules/WhoSearches.lua"), "WhoSearches")
local searches = BFL.modules.WhoSearches
check(not searches:Record(secret) and not searches:Save(secret), "Queries never persist secret input")
check(not searches:Save(string.rep("x", 257)), "Queries exceeding the edit box limit are rejected")
for _, value in ipairs({ "A", "B", "C", "D", "B" }) do searches:Record(value) end
equal(table.concat(values.whoSearchHistory, ","), "B,D,C", "History is deduplicated, bounded and most-recent-first")
for i = 1, 12 do check(searches:Save("Preset " .. i), "Each preset is saved") end
check(not searches:Save("Overflow"), "Saved searches have a fixed capacity")
searches:Remove("Preset 1"); check(searches:Save("Replacement"), "Removing a preset makes room")
local editBox = { text = "Ada" }
function editBox:SetText(text) self.text = text end
function editBox:GetText() return self.text end
function editBox:ClearFocus() end
local function field(limit)
	return { text = "", SetText = function(self, value) self.text = limit and value:sub(1, limit) or value end,
		GetText = function(self) return self.text end }
end
who.builder = { nameInput = field(12), guildInput = field(), zoneInput = field(), levelMin = field(3), levelMax = field(3) }
who.builderDocked = true
env.BetterFriendsFrame = { WhoFrame = { EditBox = editBox } }
local beforeWho = #calls
check(searches:Load(editBox, "n-\"Ada\""), "A saved query loads")
equal(editBox.text, 'n-"Ada"', "Loading changes the owned search field")
equal(#calls, beforeWho, "Loading never dispatches a server request")
local exactQuery = '71  n-"LongCharacterName-Realm" c-"Mage" c-"Priest" custom'
check(searches:Load(editBox, exactQuery), "A free-form query loads into the real docked builder")
equal(editBox.text, exactQuery, "Narrow builder fields never truncate the loaded query")
equal(who:BuildBuilderRequest(), exactQuery, "The actual Search path retains the exact imported syntax")
who.builder.nameInput:SetText("Bea"); who:UpdateBuilderPreview()
check(editBox.text:find('n-"Bea"', 1, true) and not editBox.text:find("LongCharacter", 1, true), "An intentional builder edit replaces the preserved query")
local send = who.SendWhoRequest
local dispatched
who.SendWhoRequest = function(_, text) dispatched = text end
who.GetHoveredColumn = function() return "class" end
who._testForeverBuilderDispatch = true
local getText = editBox.GetText
editBox.GetText = function() return "widget-sourced query" end
who:HandleCtrlClick({ info = { classStr = "Mage" } })
equal(dispatched, "widget-sourced query", "Forever Ctrl-click uses the existing widget dispatch path")
who.SendWhoRequest, editBox.GetText, who._testForeverBuilderDispatch = send, getText, nil
check(not searches:Remove(secret), "Removing a saved search rejects secret input before comparisons")
values.whoSearchHistoryMax = 0/0
check(searches:Record("NaN capacity") and #values.whoSearchHistory <= 8, "Corrupt history limits still retain a finite bound")
values.whoSearchHistoryMax = 3
searches:Load(editBox, 'n-"Ada"')
local menu
BFL.OpenSimpleContextMenu = function(_, _, items) menu = items end
searches:OpenMenu({}, editBox)
local historyToggle
local storedCount, presetCount = #values.whoSearchHistory, #values.whoSearchPresets
values.whoSearchHistoryMax = 2
searches:OpenMenu({}, editBox)
local shown = 0
for i, item in ipairs(menu) do
	if item.type == "checkbox" then historyToggle = item
	elseif historyToggle and i < #menu then shown = shown + 1 end
end
equal(shown, 2, "Menu immediately honors a lower limit")
equal(historyToggle.text, string.format(BFL.L.WHO_HISTORY_DISABLE_COUNT, storedCount), "Disabling warns about all stored queries")
historyToggle.func()
equal(#values.whoSearchPresets, presetCount, "Disabling history preserves presets")
equal(#values.whoSearchHistory, 0, "Disabling history clears private query data")
check(not searches:Record("Secret preference"), "Disabled history has no persistence side effect")
values.whoSearchPresets = { string.rep("名", 64) }
searches:OpenMenu({}, editBox)
check(utf8.len(menu[3].text) == 25, "Long wide-character menu labels stay bounded and valid UTF-8")
equal(menu[3].tooltip, values.whoSearchPresets[1], "The complete query remains available in the tooltip")
menu[3].children[1].func()
equal(editBox.text, values.whoSearchPresets[1], "Truncated menu labels still load the entire query")
equal(#calls, beforeWho, "Menu callbacks never dispatch a server request")

execute(read("Modules/RecentAllies.lua"), "RecentAllies")
do
	local model = BFL:GetModule("RecentAllies")
	local opened, firstFrame = 0, {}
	local firstShow = between(read("BetterFriendlist.lua"), "function BetterRecentAlliesFrame_OnLoad(", "-- RAF Frame OnLoad")
	local report = assert(load("local BFL, model = ...; local function GetRecentAllies() return model end;\n"
		.. firstShow .. "\nreturn BetterRecentAlliesFrame_OnLoad, BetterRecentAlliesFrame_OnShow",
		"@Recent Allies lazy tab callbacks", "t", env))
	local onLoad, onShow = report(BFL, model)
	BFL.LoadInteractions = function()
		opened = opened + 1
		model.OnShow = function(_, frame) check(frame == firstFrame, "first show keeps the requested tab") end
		return true
	end
	onLoad(firstFrame)
	equal(opened, 0, "building the root does not load Recent Allies")
	onShow(firstFrame)
	onShow(firstFrame)
	equal(opened, 1, "the first Recent Allies tab show loads its renderer once")
	model.OnShow = nil
	BFL.LoadInteractions = nil
end

assert(load(read("BetterFriendlist_Interactions/Modules/RecentAlliesView.lua"), "@RecentAlliesView.lua", "t", env))("BetterFriendlist_DirectoryViews", { BFL = BFL })
local recent = BFL.modules.RecentAllies
local raw = { characterData = { guid = "Player-1", name = "Ada", fullName = "Ada-Realm", classID = 8, level = secret },
	stateData = { isOnline = true, currentLocation = secret, pinExpirationDate = secret },
	interactionData = { note = secret, interactions = {
		{ description = "Older", timestamp = 100, contextData = { locationName = "Dungeon", activityDifficultyLevel = 10 } },
		secret, { description = secret }, { description = "Newest", timestamp = 900 },
		{ description = "Unknown time", timestamp = secret },
	} } }
local safe = recent:NormalizeList({ secret, raw })
equal(#safe, 1, "Secret records are discarded without indexing")
equal(safe[1].characterData.level, 0, "Secret level uses an inert display value")
equal(safe[1].stateData.currentLocation, nil, "Secret location is discarded")
equal(safe[1].stateData.pinExpirationDate, nil, "Secret pin date never enters arithmetic")
equal(safe[1].interactionData.note, nil, "Secret notes never reach formatting")
local activities = safe[1].interactionData.interactions
equal(#activities, 3, "Only readable interactions remain")
equal(activities[1].description, "Newest", "History displays most-recent-first")
equal(activities[3].timestamp, nil, "Unknown timestamps do not participate in arithmetic")
check(recent:GetInteractionText(activities[2]):find("Dungeon", 1, true), "Activity context uses readable fields")
equal(raw.interactionData.interactions[1].description, "Older", "Native result tables are not rewritten")
raw.characterData.guid = secret
local menusOpened = 0
BFL.OpenContextMenu = function() menusOpened = menusOpened + 1 end
recent:OpenMenu({ elementData = raw })
equal(menusOpened, 0, "Secret identity never reaches the native menu")
local preview = recent:NormalizeAlly({ _isMock = true, characterData = { name = "Preview", fullName = "Preview-Realm", guid = "Player-Preview-1" }, stateData = { isOnline = true } })
check(preview._isMock, "The normalizer preserves the inert preview marker")
recent:OpenMenu({ elementData = preview })
equal(menusOpened, 0, "Preview identities never reach native menus")
local lastMenu, menuName, menuNote
BFL.OpenContextMenu = function(_, kind, context)
	lastMenu, menuName = kind, context.name
	menuNote = context.recentAllyData.interactionData.note
end
local savedStreamerMode = BFL.StreamerMode
local streamerActive = true
BFL.StreamerMode = { IsActive = function() return streamerActive end }
env.UnitPopupMenus = { RECENT_ALLY = {} }
safe[1].interactionData.note = "Private note"
recent:OpenMenu({ elementData = safe[1] })
equal(lastMenu, "RECENT_ALLY", "Recent Ally character actions remain available while streaming")
equal(menuNote, nil, "The menu receives no ordinary note while streaming")
streamerActive = false
recent:OpenMenu({ elementData = safe[1] })
equal(lastMenu, "RECENT_ALLY", "Outside Streamer Mode, native note and pin actions remain available")
equal(menuNote, "Private note", "Normal menu data is restored without modifying the roster")
env.UnitPopupMenus.RECENT_ALLY = nil
recent:OpenMenu({ elementData = safe[1] })
equal(lastMenu, "FRIEND", "Missing Recent Ally menus retain the legacy fallback")
local fullNameOnly = recent:NormalizeAlly({ characterData = { fullName = "Only-Realm", guid = "Player-2" } })
recent:OpenMenu({ elementData = fullNameOnly })
equal(menuName, "Only-Realm", "Menus always have a readable name even when only fullName is available")
local tooltip = { rows = {} }
function tooltip:AddDoubleLine(left, right) self.rows[#self.rows + 1] = { left, right } end
env.GameTooltip_AddBlankLineToTooltip = function() end
env.GameTooltip_AddNormalLine = function() end
env.GameTooltip_AddHighlightLine = function(_, text) tooltip.rows[#tooltip.rows + 1] = { text } end
recent:AddActivityTooltipLines(tooltip, activities)
equal(#tooltip.rows, 3, "All readable short-history activities appear in the tooltip")
equal(tooltip.rows[1][2], "100s", "Timeline age uses the sanitized timestamp")
tooltip.rows = {}
env.GameTooltip_AddNormalLine = env.GameTooltip_AddHighlightLine
BFL.L.RECENT_ALLIES_NOTE = "Note: %s"
env.C_CreatureInfo = {
	GetRaceInfo = function() end,
	GetClassInfo = function() end,
	GetFactionInfo = function() end,
}
safe[1].stateData.currentLocation = "Ashenvale"
streamerActive = true
recent:BuildTooltip({ elementData = safe[1] }, tooltip)
equal(tooltip.rows[1][1], "Ada-Realm", "Streamer Mode keeps the public ally identity")
equal(tooltip.rows[2][1], "Ashenvale", "Streamer Mode keeps the public location")
equal(tooltip.rows[5][1], "Newest", "Streamer Mode keeps readable recent activity")
for _, row in ipairs(tooltip.rows) do
	check(not row[1]:find("Private note", 1, true), "An ordinary note stays out of the Streamer Mode tooltip")
end
streamerActive, tooltip.rows = false, {}
recent:BuildTooltip({ elementData = safe[1] }, tooltip)
equal(tooltip.rows[1][1], "Ada-Realm", "The visible tooltip shows the readable name")
equal(tooltip.rows[2][1], "Ashenvale", "The visible tooltip shows the readable location")
equal(tooltip.rows[3][1], "Note: Private note", "The normal tooltip restores the note")
equal(tooltip.rows[6][1], "Newest", "The normal tooltip still shows the readable activity")

local function widget()
	local object = { scripts = {}, text = "" }
	for _, method in ipairs({ "SetSize", "SetPoint", "SetClampedToScreen", "SetFrameStrata", "EnableMouse",
		"SetBackdrop", "SetBackdropColor", "SetJustifyH", "SetJustifyV", "SetWordWrap", "SetWidth", "ClearAllPoints" }) do
		object[method] = function() end
	end
	function object:SetText(text) self.text = text end
	function object:GetText() return self.text end
	function object:SetHeight(height) self.height = height end
	function object:GetStringHeight() return #self.text end
	function object:SetVerticalScroll(offset) self.offset = offset end
	function object:SetEnabled(enabled) self.enabled = enabled end
	function object:SetScrollChild(child) self.child = child end
	function object:CreateFontString() return widget() end
	function object:SetScript(event, callback) self.scripts[event] = callback end
	function object:Show() self.visible = true end
	function object:Hide() self.visible = false; if self.scripts.OnHide then self.scripts.OnHide(self) end end
	return object
end
env.CreateFrame = function(_, _, parent, template)
	check(template ~= "SecureActionButtonTemplate", "History uses no secure action templates")
	local result = widget()
	result.parent = parent
	function result:SetPoint(...)
		self.point = { ... }
		check(self.point[2] ~= env.BetterFriendsFrame, "History never anchors to the protected social frame")
	end
	return result
end
env.date = os.date
env.UIParent = { GetEffectiveScale = function() return 1 end }
env.BetterFriendsFrame = { RecentAlliesFrame = {}, GetRight = function() error("Protected coordinates must not be read in combat") end }
inCombat, streamerActive = true, true
recent:ShowActivityHistory({ elementData = safe[1] })
inCombat, streamerActive = false, false
equal(recent.activityFrame.parent, env.UIParent, "The history display is outside the protected parent hierarchy")
check(recent.activityFrame.visible, "A row opens the read-only activity window")
check(recent.activityFrame.text.text:find("Newest", 1, true) and recent.activityFrame.text.text:find("Older", 1, true), "The scroll surface includes the complete history")
equal(recent.activityFrame.scroll.offset, 0, "A new history starts at the top")
recent.activityFrame:Hide()
equal(recent.activityFrame.text.text, "", "Closing discards displayed activity data")
equal(recent.activityFrame.title.text, "", "Closing discards the displayed identity")
recent.activityFrame = nil
env.BetterFriendsFrame.GetRight = function() return 800 end
env.BetterFriendsFrame.GetTop = function() return 600 end
env.BetterFriendsFrame.GetEffectiveScale = function() return 1 end
env.UIParent.GetEffectiveScale = function() return 2 end
recent:ShowActivityHistory({ elementData = safe[1] })
equal(recent.activityFrame.point[2], env.UIParent, "Out-of-combat placement also anchors only to UIParent")
equal(recent.activityFrame.point[4], 408, "History placement translates the source UI scale")
equal(recent.activityFrame.point[5], 300, "History placement translates vertical coordinates")
recent.activityFrame:Hide()

-- Exercise the real ScrollBox initializer and click handler. Table renders a
-- fresh normalized copy even when the provider supplies the same record.
do
	local list, history = env.BetterFriendsFrame.RecentAlliesFrame, recent.activityFrame
	local init, view, style = recent.InitializeEntry, recent.view, recent.tableStyle
	local friends, tableView = BFL.modules.FriendsList, BFL.modules.TableView
	local enabled, bind = BFL.HasRecentAllies, BFL.InitScrollBoxListWithScrollBar
	local linear, play, kit = env.CreateScrollBoxListLinearView, env.PlaySound, env.SOUNDKIT
	local frameUtil = env.FrameUtil
	local function noop() end
	local function newRow()
		local row = widget()
		function row:LockHighlight() self.selected = true end
		function row:UnlockHighlight() self.selected = false end
		function row:click() self.scripts.OnClick(self, "LeftButton") end
		return row
	end
	list.ScrollBox = {}
	env.CreateScrollBoxListLinearView = function()
		return { SetElementFactory = function(self, factory) self.factory = factory end,
			SetElementResetter = function(self, reset) self.reset = reset end,
			GetDataProvider = noop, SetElementExtentCalculator = noop }
	end
	env.FrameUtil = { UnregisterFrameForEvents = noop }
	env.PlaySound, env.SOUNDKIT = noop, {}
	BFL.HasRecentAllies, BFL.InitScrollBoxListWithScrollBar = true, noop
	BFL.modules.FriendsList = execute("local FriendsList = {}\n"
		.. between(read("Modules/FriendsList.lua"), "function FriendsList:SetButtonSelectionVisual(", "function FriendsList:ClearSelection(")
		.. "return FriendsList", "Recent ally highlight")
	recent.InitializeEntry = function(_, row, data) row.elementData = data end
	local other = recent:NormalizeAlly({ characterData = { name = "Ada", fullName = "Ada-Other" },
		interactionData = { interactions = { { description = "Another activity" } } } })
	for _, tableStyle in ipairs({ false, true }) do
		BFL.modules.TableView = { IsActive = function() return tableStyle end,
			UpdateRecentRow = function(_, model, row, data)
				model:InitializeEntry(row, model:NormalizeAlly(data))
				BFL.modules.FriendsList:SetButtonSelectionVisual(row, list.selectedEntry == row)
			end }
		recent:OnLoad(list)
		local function render(row, data)
			if row.elementData and recent.view.reset then recent.view.reset(row) end
			recent.view.factory(function(_, initialize) initialize(row, data) end, data)
		end
		local row, replacement = newRow(), newRow()
		recent.activityFrame = nil
		render(row, preview)
		row:click()
		check(not recent.activityFrame and not row.selected and not list.selectedEntry, "Empty histories leave no selection")
		recent.activityFrame = history
		render(row, safe[1])
		row:click()
		check(row.selected and history.visible and history.title.text == "Ada-Realm", "A click selects the first ally")
		render(row, recent:NormalizeAlly(safe[1]))
		check(row.selected and history.visible, "Refreshing the same GUID keeps the selected ally")
		render(row, other)
		local inherited = row.selected
		row:click()
		check(history.visible and history.title.text == "Ada-Other" and history.text.text:find("Another activity", 1, true),
			"One click opens the new ally's history on a reused row")
		check(not inherited and row.selected, "A reused row is highlighted only after selection")
		render(row, safe[1])
		render(replacement, other)
		check(not row.selected and replacement.selected, "Selection follows the ally back onto a different row")
		replacement:click()
		check(not history.visible and not replacement.selected, "Clicking the same ally again closes history")
		render(row, other)
		row:click()
		render(row, safe[1])
		history:Hide()
		render(row, other)
		check(not row.selected, "Closing history while scrolled away clears the selection")
		row:click()
		recent:OnHide(list)
		check(not row.selected and not history.visible and not list.selectedEntry, "Leaving Recent Allies closes history and clears selection")
	end
	recent.InitializeEntry, recent.view, recent.tableStyle = init, view, style
	BFL.modules.FriendsList, BFL.modules.TableView = friends, tableView
	BFL.HasRecentAllies, BFL.InitScrollBoxListWithScrollBar = enabled, bind
	env.CreateScrollBoxListLinearView, env.PlaySound, env.SOUNDKIT = linear, play, kit
	env.FrameUtil = frameUtil
	list.ScrollBox = nil
end
BFL.StreamerMode = savedStreamerMode

-- Exercise the real recycled-row click closure, including disabled programmatic clicks.
local setupInvite = execute("return function(self, button, elementData)\nlocal stateData, characterData = elementData.stateData, elementData.characterData\n"
	.. between(read("BetterFriendlist_Interactions/Modules/RecentAlliesView.lua"), "\t-- Enable/disable party button", "\t-- Setup party button tooltip") .. "\nend", "Recent ally invite callback")
local row = { elementData = preview, PartyButton = widget() }
setupInvite(recent, row, preview)
check(not row.PartyButton.enabled, "Preview invite buttons are disabled")
before = mutationCount
row.PartyButton.scripts.OnClick()
equal(mutationCount, before, "Even a synthetic preview click cannot invite")
row.elementData = safe[1]
row.PartyButton.scripts.OnClick()
equal(mutationCount, before + 1, "A recycled row invites its current readable identity")
row.elementData = { characterData = { fullName = secret }, stateData = { isOnline = true } }
row.PartyButton.scripts.OnClick()
equal(mutationCount, before + 1, "A recycled row never retains the previous action target")
before = mutationCount

env.FriendsUI = {}
env.GetL = function() return BFL.L end
local invite = { inviteID = 42, accountName = secret, creationTimestamp = secret, friendLevel = secret }
env.C_BattleNet.GetFriendInviteInfo = function() return invite end
execute(between(read("Modules/FriendsUI.lua"), "local function GetInviteInfo(index)", "function FriendsUI:OpenRequestDeclineMenu("), "Request metadata")
local normalized = env.FriendsUI:NormalizeInvite(1)
equal(normalized.accountName, "Unknown", "Secret request names have an inert label")
equal(normalized.creationTimestamp, nil, "Secret request times never enter age arithmetic")
equal(normalized.friendLevel, nil, "Secret request types are not guessed")
invite.inviteID = secret
equal(env.FriendsUI:NormalizeInvite(1), nil, "A secret request ID cannot create action controls")
equal(env.FriendsUI:GetFriendLevelLabel(secret), "Unknown", "Secret friend types are not compared")
check(not env.FriendsUI:IsRealIDInvite(secret) and not env.FriendsUI:IsTitleInvite(secret), "Secret requests do not enter type-specific paths")
env.Enum.BattleNetFriendLevel.Title = nil
check(not BFL.IsTitleFriend({}), "Missing Classic Title metadata never classifies an empty account as Title")
check(not env.FriendsUI:IsTitleInvite(nil), "Missing Classic Title enum is not an unknown invite match")
equal(env.FriendsUI:GetFriendLevelLabel(nil), "Unknown", "Missing enum fields never invent a request label")
local getInvite = BFL.GetBNetFriendInviteInfo
BFL.GetBNetFriendInviteInfo = function() return 123, "Real ID", false, 100 end
equal(env.FriendsUI:NormalizeInvite(1).friendLevel, 2, "Legacy tuple metadata maps to the current enum")
env.Enum.BattleNetFriendLevel = nil
normalized = env.FriendsUI:NormalizeInvite(1)
check(env.FriendsUI:IsRealIDInvite(normalized.friendLevel), "Legacy Real ID requests retain the privacy warning")
equal(env.FriendsUI:GetFriendLevelLabel(normalized.friendLevel), BFL.L.FRIENDS_UI_REQUEST_REAL_ID, "Legacy Real ID labels remain available")
BFL.GetBNetFriendInviteInfo = getInvite

do
	local oldTime, oldFormat, oldUtil, oldAtlas = env.time, env.SecondsToTime, env.FriendsListUtil, env.ApplyAtlasTexture
	local function noop() end
	local card = { Name = { SetText = noop }, FriendType = { SetText = noop }, DeclineButton = {},
		RequestTimestamp = { SetText = function(self, text) self.text = text end },
		AcceptButton = { SetText = noop, SetScript = noop } }
	local view = setmetatable({ SetupRequestDeclineButton = noop, StyleRequestCard = noop }, { __index = env.FriendsUI })
	env.time, env.ApplyAtlasTexture = function() return 1000 end, noop
	env.SecondsToTime = function(seconds) return seconds == 0 and "" or seconds .. "s" end
	execute(between(read("BetterFriendlist_DeferredViews/FriendsUIWindow.lua"), "function FriendsUI:InitializeRequestCard(",
		"function FriendsUI:InitializeRequestsScrollBox("), "Request timestamp display")
	local function stamp(timestamp)
		view:InitializeRequestCard(card, { inviteID = 42, creationTimestamp = timestamp })
		return card.RequestTimestamp.text
	end
	env.FriendsListUtil = nil
	equal(stamp(970), "Received 30s ago", "Legacy time formatter remains available")
	equal(stamp(0), "", "A recycled card clears a missing creation time instead of counting from 1970")
	equal(stamp(-1), "", "Negative request timestamps are unavailable")
	equal(stamp(1000), "", "An empty legacy duration cannot leave a sentence with a gap")
	env.FriendsListUtil = { GetRelativeTimeText = function(when)
		assert(when == 1000)
		return "seconds"
	end }
	equal(stamp(1000), "Received seconds ago", "Native request age handles the first second")
	equal(stamp(nil), "", "A missing timestamp clears the reused card")
	env.time, env.SecondsToTime, env.FriendsListUtil, env.ApplyAtlasTexture = oldTime, oldFormat, oldUtil, oldAtlas
end

-- Exercise the actual combat deferral before any frame calls are possible.
env.FriendsUI = {}
execute(between(read("Modules/FriendsUI.lua"), "function FriendsUI:OnGameRulesChanged()", "function FriendsUI:ShouldShowSection("), "Raid availability refresh")
inCombat = true
env.BetterFriendsFrame = setmetatable({}, { __index = function() error("Frame touched in combat") end })
env.FriendsUI:OnGameRulesChanged()
check(env.FriendsUI.pendingNavigationRefresh, "Raid availability changes are deferred during combat")
equal(mutationCount, before, "Reading, local storage and display perform no extra mutations")
local navigations, selections = 0, 0
env.BetterFriendsFrame = { IsShown = function() return true end }
function env.FriendsUI:RefreshNavigation() navigations = navigations + 1 end
function env.FriendsUI:GetSelectedSection() return "raid" end
function env.FriendsUI:IsSectionAvailable() return false end
function env.FriendsUI:BuildAvailableSectionIDs() return { "friends" } end
function env.FriendsUI:SelectSection(section) equal(section, "friends", "Unavailable Raid tab falls back to Friends"); selections = selections + 1 end
local regen
function BFL:RegisterEventCallback(event, callback) equal(event, "PLAYER_REGEN_ENABLED", "Production regen callback is registered"); regen = callback end
execute("local self = FriendsUI\n" .. between(read("Modules/FriendsUI.lua"), '\tBFL:RegisterEventCallback("PLAYER_REGEN_ENABLED", function()', '\tBFL:RegisterEventCallback("BN_FRIEND_INVITE_LIST_INITIALIZED", function()'), "Navigation combat drain")
inCombat = false
regen()
equal(navigations, 1, "Combat end drains the deferred navigation transaction once")
equal(selections, 1, "Combat end selects only the available fallback")
check(not env.FriendsUI.pendingNavigationRefresh, "Combat end clears the pending navigation flag")

env.RaidFrame, env.L = {}, BFL.L
function env.RaidFrame:GetRaidMenuUnit(row) return row.unit end
env.IsPendingRaidRosterName = function() return false end
env.UnitIsGroupAssistant = function() return false end
values.raidShortcuts = { promote = { button = "LeftButton", modifier = "CTRL" } }
execute(between(read("Modules/RaidFrame.lua"), "local RAID_SHORTCUT_BUTTON_IDS =", "--- Apply configured shortcuts")
	.. between(read("BetterFriendlist_SocialViews/RaidWindow.lua"), "function RaidFrame:HandleShortcutClick(", "function RaidFrame:"),
	"Raid shortcut click")
local nativeAssistant = BFL.PromoteToAssistant
BFL.PromoteToAssistant = function() return false end
check(not env.RaidFrame:HandleShortcutClick({ unit = "raid1", name = "Ada" }, "LeftButton", "CTRL"), "Rejected promotions never report shortcut success")
BFL.PromoteToAssistant = nativeAssistant
inCombat = true
check(not env.RaidFrame:HandleShortcutClick(setmetatable({}, { __index = function() error("Protected row accessed in combat") end }), "LeftButton", "CTRL"), "Combat shortcuts return before accessing the protected row")
inCombat = false

inCombat, BFL.IsMainline, BFL.IsRetail = false, false, false
env.C_PartyInfo, env.C_BattleNet = nil, nil
env.PromoteToLeader, env.ConvertToRaid = mutate, mutate
check(BFL.PromoteToLeader("Ada-Realm"), "Classic keeps the guarded legacy promotion fallback")
check(BFL.ConvertToRaid(), "Classic keeps the guarded legacy conversion fallback")
check(BFL.IsRaidListSupported() and BFL.IsRaidListEnabled(), "Classic does not call absent Mainline-only APIs")

-- Exercise the full Recent Allies row -> owned menu -> confirmation path. With
-- a PTR2 source, use Blizzard's actual event registration and dialog handlers.
do
	local addon = { modules = {}, L = {}, IsRetail = true, HasSecretValues = true, HasRecentAllies = true,
		IsSecret = BFL.IsSecret, GetModule = BFL.GetModule, RegisterModule = BFL.RegisterModule,
		IsActionRestricted = BFL.IsActionRestricted }
	local noop = function() end
	local guid, fullName = "Player-1234-0000ABCD", "Ada-Realm"
	local function ally()
		return { characterData = { guid = guid, name = "Ada", fullName = fullName },
			stateData = { isOnline = true, friendRequestSentThisSession = false } }
	end
	local button, current = { elementData = ally() }, ally()
	local connected, kiosk, streaming, previewing, existing, account, ownTag = true, false, false, false, false, nil, "Me#1234"
	local shown, prompts, sends, creations = false, 0, 0, 0
	local function send(id) equal(id, guid, "Only the confirmed GUID reaches Blizzard"); sends = sends + 1 end
	local frame = { IsShown = function() return shown end, OnBattleTagFriendInviteToRecentAllyRequested = noop }
	local registry = {}
	function registry:TriggerEvent(event, id, name)
		equal(event, "BattleNetInviteFrame.BattleTagFriendInviteToRecentAllyRequested", "Only the native Recent Ally confirmation is requested")
		equal(id, guid, "The confirmation receives the actual GUID")
		equal(name, fullName, "The confirmation receives the full name, not the short menu label")
		prompts = prompts + 1
		if self[event] then self[event](frame, id, name) end
	end
	local e = setmetatable({
		BFL = addon, SlashCmdList = {}, StaticPopupDialogs = {}, ADDON_NAME = "BetterFriendlist",
		ADD_FRIEND = "Add", CHARACTER_FRIEND = "Character", SEND_BATTLETAG_REQUEST = "BattleTag",
		Enum = { BattleNetFriendLevel = { BattleTag = 1 } }, C_FriendList = { IsFriend = function() return existing end },
		C_BattleNet = { GetFriendAccountInfo = noop, GetAccountInfoByGUID = function() return account end,
			SendBattleTagFriendInviteToRecentAlly = send },
		C_RecentAllies = { IsSystemEnabled = function() return true end, GetRecentAllyByGUID = function() return current end },
		Kiosk = { IsEnabled = function() return kiosk end }, BNFeaturesEnabledAndConnected = function() return connected end,
		BNGetInfo = function() return 7, ownTag end, InCombatLockdown = env.InCombatLockdown,
		EventRegistry = registry, BattleNetInviteFrame = frame, CreateBattleTagFrame = {},
		issecrettable = function(t) return rawequal(t, protectedTable) end,
		canaccesstable = function(t) return not rawequal(t, protectedTable) end,
	}, { __index = _G })
	e._G = e
	e.StaticPopupSpecial_Show = function(dialog)
		if dialog == frame then shown = true else equal(dialog, e.CreateBattleTagFrame, "Native BattleTag creation only"); creations = creations + 1 end
	end
	if arg[2] then
		local file = assert(io.open(arg[2] .. "/AddOns/Blizzard_AddFriend/AddFriendTemplates.lua", "rb"))
		local native = file:read("*a"); file:close()
		registry.RegisterFrameEventAndCallback = noop
		function registry:RegisterCallback(event, handler, owner)
			equal(owner, frame, "Native dialog owns the invite callback"); self[event] = handler
		end
		e.UserScaledElementMixin, e.PlaySound, e.SOUNDKIT = { OnLoad_UserScaledElement = noop }, noop, {}
		e.GenerateClosure = function(f, id) return function() f(id) end end
		e.StaticPopupSpecial_Hide = function(dialog) shown = false; dialog:OnHide() end
		frame.RegisterEvent, frame.InviteeName, frame.InviteText = noop, { SetText = noop }, { SetText = noop }
		local function bind(control, script, fn) control[script] = fn end
		frame.SendButton, frame.CancelButton = { SetScript = bind }, { SetScript = bind }
		assert(load(between(native, "BattleNetInviteFrameMixin = ", "function AddFriendFrame_Show("), "@PTR2 confirmation", "t", e))()
		frame.OnBattleTagFriendInviteToRecentAllyRequested = nil
		setmetatable(frame, { __index = e.BattleNetInviteFrameMixin })
		frame:OnLoad()
	end
	for _, file in ipairs({ "Utils/ClassicCompat.lua", "Modules/RecentAllies.lua" }) do
		assert(load(read(file), "@" .. file, "t", e))("BetterFriendlist", addon)
	end
	addon.NativeMenuSources = function() return nil, nil, nil, function(data) return data.bflOrigin == "BetterFriendlist" end end
	for _, file in ipairs({ "RecentAlliesView", "NativeMenuActions" }) do
		assert(load(read("BetterFriendlist_Interactions/Modules/" .. file .. ".lua"), "@" .. file, "t", e))("BetterFriendlist_Interactions", { BFL = addon })
	end
	addon.StreamerMode = { IsActive = function() return streaming end }
	addon.modules.PreviewMode = { IsComponentEnabled = function() return previewing end }
	local actions, root = {}, { CreateTitle = noop, QueueTitle = noop, QueueDivider = noop }
	function root:CreateButton(label, callback)
		if label == "BattleTag" then check(not actions[label], "Never duplicate the BattleTag action") end
		actions[label] = callback
		return self
	end
	addon.CreateContextMenu = function(owner, generate) generate(owner, root) end
	local model = addon.modules.RecentAllies
	local function open()
		actions = {}
		model:OpenMenu(button)
		return actions.BattleTag
	end
	local request = open()
	check(request and actions.Character, "Online Recent Allies offer both character and BattleTag requests")
	equal(prompts + sends, 0, "Opening the menu never requests or sends an invite")
	request()
	equal(prompts, 1, "One click requests one native confirmation")
	equal(sends, 0, "The addon never sends the invite")
	if arg[2] then
		check(shown and frame.sendInviteCallback, "PTR2 assigned a pending send callback")
		frame.CancelButton.OnClick()
		check(not shown and not frame.sendInviteCallback and sends == 0, "Native cancellation clears the callback without sending")
		request(); frame.SendButton.OnClick()
		equal(sends, 1, "Only Blizzard's Send click invokes the mock API")
	end
	local prior = prompts + sends
	local function blocked(reason)
		request()
		check(not open() and prompts + sends == prior and creations == 0, reason)
	end
	connected = false; blocked("Disconnected"); connected = true
	connected = secret; blocked("Unreadable connection status"); connected = true
	kiosk = true; blocked("Kiosk"); kiosk = false
	streaming = true; blocked("Streamer mode"); streaming = false
	previewing = true; blocked("Preview"); previewing = false
	existing = true; blocked("Existing character friend"); existing = false
	account = { isFriend = true }; blocked("Existing Battle.net friend"); account = nil
	account = { isFriend = false, isBattleTagFriend = true }; blocked("Existing BattleTag friend")
	account = { isFriend = false, isBattleTagFriend = false }; check(open(), "Readable non-friend account"); account = nil
	restricted = true; blocked("Restricted social actions"); restricted = false
	inCombat = true; blocked("Combat"); inCombat = false
	shown = true; blocked("Preserve another native confirmation"); shown = false
	button.elementData._isMock = true; blocked("Synthetic row"); button.elementData = ally()
	button.elementData.stateData.isOnline = false; blocked("Offline row"); button.elementData = ally()
	button.elementData.characterData.guid = "Player-1234-0000ABCE"; blocked("Recycled row"); button.elementData = ally()
	current = nil; blocked("Removed ally")
	current = protectedTable; blocked("Restricted response")
	e.issecrettable = nil
	current = ally(); current.characterData = protectedTable; blocked("Inaccessible identity table")
	current = ally(); current.characterData.guid = secret; blocked("Secret current GUID")
	current = ally(); current.characterData.fullName = secret; blocked("Secret current name")
	current = ally(); current.characterData.fullName = "Bea-Realm"; blocked("Changed name")
	current = ally(); current.stateData.isOnline = false; blocked("Went offline")
	current = ally(); current.stateData.friendRequestSentThisSession = true; blocked("Already requested")
	current = ally(); current.stateData.friendRequestSentThisSession = secret; blocked("Unknown request state")
	current = ally()
	e.C_BattleNet.SendBattleTagFriendInviteToRecentAlly = nil; blocked("Previous builds")
	check(actions.Character, "Older clients retain the character action")
	e.C_BattleNet.SendBattleTagFriendInviteToRecentAlly = send
	e.BattleNetInviteFrame = nil; blocked("No confirmation listener"); e.BattleNetInviteFrame = frame
	ownTag = secret; request(); equal(creations, 0, "Never inspect a secret BattleTag")
	ownTag = {}; request(); equal(prompts + sends, prior, "Invalid BattleTag cannot trigger confirmation")
	ownTag = nil; assert(open())(); equal(creations, 1, "Missing BattleTag opens only native creation")
	equal(prompts + sends, prior, "No request while creating a BattleTag")
	actions, ownTag = {}, "Me#1234"
	local nativeContext = { bflOrigin = "BetterFriendlist", name = fullName, guid = guid, recentAllyData = ally() }
	addon.NativeMenuActions.AddRecentAllyOptions(button, root, nativeContext)
	check(not actions.BattleTag, "The native menu modifier leaves Blizzard's BattleTag action alone")
	e.UnitPopupAddRecentAllyTitleFriendButtonMixin, e.C_BattleNet.AreTitleFriendsEnabled = {}, function() return true end
	actions = {}
	addon.NativeMenuActions.AddRecentAllyOptions(button, root, nativeContext)
	check(not actions.Character and not actions.BattleTag, "Native online friend options are not duplicated")
	check(open() and actions.Character, "The owned menu still provides both actions with Title Friends enabled")
	local titleTarget
	addon.SendTitleFriendInviteByName = function(name) titleTarget = name end
	actions.Character()
	equal(titleTarget, fullName, "The existing Title Friend action remains separate")
	equal(prompts + sends, prior, "The Title Friend action does not ask for BattleTag access")
end
io.write("[OK] PTR/Forever social smoke: " .. assertions .. " assertions; live secure execution still requires client QA\n")
