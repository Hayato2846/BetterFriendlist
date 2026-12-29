-- Run with Lua 5.4: lua tools/BFL-InviteCompatibilitySmoke.lua <repo> [Forever UI source] [Classic UI source]
-- Executes the actual changed source blocks with deterministic Battle.net data.
-- This is not a replacement for secure/taint and server-side checks in WoW.
local repoRoot = assert(arg[1], "repository root argument is required")
local AddOns = dofile(repoRoot .. "/tools/BFL-SmokeAddOns.lua")
local separator = package.config:sub(1, 1)
local function read(root, path)
	local file = assert(io.open(root .. separator .. path:gsub("/", separator), "rb"))
	local contents = file:read("*a")
	file:close()
	return contents
end

local function between(source, first, last)
	local start = assert(source:find(first, 1, true), "missing source anchor: " .. first)
	local finish = assert(source:find(last, start + #first, true), "missing source anchor: " .. last)
	return source:sub(start, finish - 1)
end

local BFL = { L = {} }
function BFL:IsSecret() return false end
local env = setmetatable({ BFL = BFL }, { __index = _G })
function BFL:GetModule(name) if name == "FriendsList" then return env.FriendsList end end
env.SlashCmdList = {}
env.WOW_PROJECT_MAINLINE, env.WOW_PROJECT_CLASSIC, env.WOW_PROJECT_CAMELOT = 1, 2, 18
env.BNET_CLIENT_WOW, env.BNET_CLIENT_APP = "WoW", "App"
env.Enum = { GameMode = { Standard = 0, Plunderstorm = 1, WoWHack = 2 } }
env.UnitFactionGroup = function() return "Alliance" end
env.GetRealmID = function() return 100 end
env.GetNativeRealmID = function() return 100 end
env.max = math.max
local activeMode, crossFaction, questSession = 0, false, false
env.C_GameRules = { GetActiveGameMode = function() return activeMode end }
env.C_PartyInfo = { CanFormCrossFactionParties = function() return crossFaction end }
env.C_QuestSession = { Exists = function() return questSession end }
local accounts, calls = {}, {}
env.C_BattleNet = {
	GetFriendNumGameAccounts = function() return #accounts end,
	GetFriendGameAccountInfo = function(_, index) return accounts[index] end,
	GetGameAccountInfoByID = function(id)
		for _, account in ipairs(accounts) do if account.gameAccountID == id then return account end end
	end,
}
env.BNGetNumFriendGameAccounts = function() return #accounts end
env.BNGetFriendGameAccountInfo = function(_, index)
	local ga = accounts[index]
	local fields = { [1] = true, [2] = ga.characterName, [3] = ga.clientProgram,
		[4] = ga.realmName, [5] = ga.realmID, [6] = ga.factionName, [20] = ga.playerGuid, [21] = ga.wowProjectID }
	return table.unpack(fields, 1, 21)
end
local function execute(source, name)
	return assert(load(source, "@" .. name, "t", env))("BetterFriendlist", BFL)
end

local core = read(repoRoot, "Core.lua")
execute(between(core, "function BFL.ResolveClientFlavor(", "local clientFlavor ="), "Core.lua")
execute(read(repoRoot, "Utils/ClassicCompat.lua"), "Utils/ClassicCompat.lua")
execute(read(repoRoot, "Utils/FriendNotes.lua"), "Utils/FriendNotes.lua")
execute(read(repoRoot, "Utils/FriendActions.lua"), "Utils/FriendActions.lua")

local assertions = 0
local V = {}
function V:Assert(value, message)
	assertions = assertions + 1
	assert(value, message)
end
function V:AssertEqual(actual, expected, message)
	self:Assert(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local currentForever = BFL.ResolveClientFlavor(16001, 18, 1, 2, 18)
V:Assert(currentForever.isMainline and currentForever.isForever and not currentForever.isClassic,
	"Camelot project 18 must resolve as Forever/Mainline, not Classic Era")
function BFL:RegisterModule(_, module) return module end
local suite = execute(read(repoRoot, "BetterFriendlist_DevTools/Modules/TestSuite.lua"), "BetterFriendlist_DevTools/Modules/TestSuite.lua")
local tests = {}
function suite:RegisterTest(_, name, test) tests[name] = test end
suite:RegisterForeverCompatibilityTests()
tests.Forever_ClientFamilyMatrix.action(V)
tests.Forever_BNetInviteRealmGate.action(V)

local friendsSource = read(repoRoot, "Modules/FriendsList.lua")
local constants = between(friendsSource, "local INVITE_RESTRICTION_NONE =", "-- Helper Functions")
local statusBlock = between(friendsSource, "-- PHASE 4 OPTIMIZATION: Pre-calculate Invite Status", "-- The setting is explicitly mobile-only")
local FriendsList = {}
env.FriendsList = FriendsList
execute(constants .. between(friendsSource, "function FriendsList:IsReadableInviteRecord(", "function FriendsList:BuildAccountDisplay("), "production account eligibility")
local updateStatusMethod = execute(constants .. "\nreturn function(self, friend, accountInfo, i)\nlocal reopenRoster = {}\n"
	.. statusBlock .. "\nend", "FriendsList invite status")
local function updateStatus(friend, accountInfo, index) return updateStatusMethod(FriendsList, friend, accountInfo, index) end

local mainSource = read(repoRoot, "BetterFriendlist.lua")
local menuSource = read(repoRoot, "BetterFriendlist_Interactions/Modules/NativeMenuActions.lua")
local mainConstants = between(mainSource, "-- BFL-owned invite restriction values", "local function GetBFLInviteRestrictionText(")
env.BNGetNumFriends = function() return 1 end
BFL.IsBattleNetFriendsListEnabled = function() return true end
local liveTag = "Friend#1234"
local identity = { kind = "bnet", id = 42, tag = liveTag }
BFL.GetBNetFriendInfo = function() return { bnetAccountID = 42, battleTag = liveTag, isFriend = true } end
env.FriendsFrame_InviteOrRequestToJoin = function(guid, id) calls[#calls + 1] = { guid = guid, id = id } end
env.FriendsFrame_SetupTravelPassDropdown = function() calls[#calls + 1] = { picker = true } end

local friend, inviteType = nil, "INVITE"
env.GetFriendsList = function() return FriendsList end
function FriendsList:BuildAccountDisplay(ga)
	return { gameAccountID = ga.gameAccountID, playerGuid = ga.playerGuid, text = ga.characterName, isInvitable = ga.bflIsInvitable, raw = ga }
end
-- Load the existing picker with the click handler so both share its local.
execute(mainConstants .. between(mainSource, "local function GetInviteRestrictionText(", "BFL.ShowMultiAccountInvitePicker =")
	.. between(mainSource, "function BetterFriendsList_TravelPassButton_OnClick(", "local inviteTypeToButtonText ="), "TravelPass picker and click")
BFL.OpenSimpleContextMenu = function(_, _, items) calls[#calls + 1] = { picker = true, items = items } end
env.BFL_FindBNetFriendData = function() return friend, FriendsList end
env.BFL_GetDisplayedInviteTypeSafe = function() return inviteType end
env.GetDisplayedInviteType = env.BFL_GetDisplayedInviteTypeSafe
env.BFL_GetInviteButtonText = function(value) return value end
env.BFL_InvokeBNetInviteOrRequest = execute(between(menuSource, "local function BFL_InvokeBNetInviteOrRequest(", "-- Multi-Game-Account: Replace Blizzard") .. "\nreturn BFL_InvokeBNetInviteOrRequest", "BNet invite dispatch")
local addInviteButton = execute(between(menuSource, "local function BFL_AddInviteButton(", "local function BFL_GetBNetAccountInfo(") .. "\nreturn BFL_AddInviteButton", "BNet context invite")
local function menu()
	local root = { buttons = {} }
	function root:CreateButton(text, callback)
		local button = menu()
		button.text, button.callback = text, callback
		self.buttons[#self.buttons + 1] = button
		return button
	end
	function root:SetEnabled(enabled) self.enabled = enabled; self.disabled = not enabled end
	return root
end

-- Optionally compare the data-layer decision with Blizzard's real Camelot implementation.
local nativeRestriction, nativeClassicRestriction
if arg[2] then
	local nativeSource = read(AddOns(arg[2]), "Blizzard_FriendsFrame/Camelot/FriendsFrame.lua")
	local nativeConstants = between(nativeSource, "local INVITE_RESTRICTION_NO_GAME_ACCOUNTS =", "local FriendListEntries =")
	env.playerFactionGroup, env.playerRealmID = "Alliance", 100
	env.CanInviteByGameMode = execute(between(nativeSource, "local CLASS_ID_TO_GAME_MODE =", "local function ShouldGameModeShowRichPresence(") .. "\nreturn CanInviteByGameMode", "native game mode guard")
	nativeRestriction = execute(nativeConstants .. between(nativeSource, "function FriendsFrame_GetInviteRestriction(", "function FriendsFrame_GetInviteRestrictionText(") .. "\nlocal getRestriction = FriendsFrame_GetInviteRestriction\nreturn function(index) return getRestriction(index) == INVITE_RESTRICTION_NONE end", "Blizzard Camelot invite restriction")
end
if arg[3] then
	local nativeSource = read(AddOns(arg[3]), "Blizzard_UIPanels_Game/Classic/FriendsFrame.lua")
	local nativeConstants = between(nativeSource, "local INVITE_RESTRICTION_NO_GAME_ACCOUNTS =", "local FriendListEntries =")
	env.playerFactionGroup, env.playerNativeRealmID = "Alliance", 100
	nativeClassicRestriction = execute(nativeConstants .. between(nativeSource, "function FriendsFrame_GetInviteRestriction(", "function FriendsFrame_GetInviteRestrictionText(") .. "\nlocal getRestriction = FriendsFrame_GetInviteRestriction\nreturn function(index) return getRestriction(index) == INVITE_RESTRICTION_NONE end", "Blizzard Classic invite restriction")
end

local function account(overrides)
	local ga = { clientProgram = "WoW", wowProjectID = 18, realmID = 200, isInCurrentRegion = true, isOnline = true,
		factionName = "Alliance", playerGuid = "Player-200-1", gameAccountID = 99, characterName = "Friend", classID = 1 }
	for key, value in pairs(overrides or {}) do ga[key] = value end
	if ga.hasRealmInfo == nil then ga.hasRealmInfo = ga.realmID ~= 0 end
	return ga
end
local function check(name, project, list, expected, count)
	accounts = list
	env.WOW_PROJECT_ID = project
	local interfaces = { [18] = 16001, [1] = 120105, [2] = 11509, [5] = 20506, [11] = 30405, [14] = 40402, [19] = 50504 }
	local flavor = BFL.ResolveClientFlavor(interfaces[project], project, 1, 2, 18)
	BFL.IsClassic, BFL.IsForever, BFL.IsMainline, BFL.IsRetail = flavor.isClassic, flavor.isForever, flavor.isMainline, flavor.isMainline
	friend = { type = "bnet", bnetAccountID = 42, connected = true }
	updateStatus(friend, { gameAccountInfo = accounts[1] }, 1)
	V:AssertEqual(friend.canInvite, expected, name .. " enabled state")
	V:AssertEqual(friend.numInvitableAccounts, count, name .. " validated account count")
	local native = BFL.IsClassic and nativeClassicRestriction or (not BFL.IsClassic and nativeRestriction)
	if native and not (BFL.IsForever and crossFaction and accounts[1] and accounts[1].factionName == "Horde") then
		V:AssertEqual(friend.canInvite, native(1), name .. " Blizzard parity")
	end
	local root = menu()
	addInviteButton(root, { bnetIDAccount = 42, bflFriendAction = identity }, true, false)
	V:AssertEqual(#root.buttons, expected and 1 or 0, name .. " context entry")
	if expected then
		calls = {}
		if count == 1 then
			root.buttons[1].callback()
			V:AssertEqual(calls[1].id, friend.invitableAccounts[1].gameAccountID, name .. " menu dispatch")
			env.BetterFriendsList_TravelPassButton_OnClick({ friendData = friend, bflFriendAction = identity })
			V:AssertEqual(calls[2].id, friend.invitableAccounts[1].gameAccountID, name .. " row dispatch")
		else
			V:AssertEqual(#root.buttons[1].buttons, count, name .. " picker entries")
		end
	end
end

check("Forever cross realm, single login", 18, { account() }, true, 1)
check("Forever same realm", 18, { account({ realmID = 100 }) }, true, 1)
check("Retail cross realm", 1, { account({ wowProjectID = 1 }) }, true, 1)
do
	-- Modern shows the child button for WoW friends even though the Battle.net
	-- renderer never touched it. Exercise the row binding before clicking it.
	local function noop() end
	local ui = {
		IsModernActive = function() return true end,
		GetModernThemeColors = function() return {}, false end,
		GetFriendCardControlOffsets = function() return 0, 0 end,
		GetFriendCardGroupState = function() return false end,
		EnsureTravelPassArt = noop,
	}
	env.FriendsUI, env.MODERN_BLIZZARD_THEME_COLORS = ui, {}
	env.ApplyAtlasTexture, env.SetTextureDesaturated, env.ApplyTextureColor = noop, noop, noop
	execute(between(core, "function BFL:NormalizeWoWFriendName(", "function BFL:GetWoWFriendDisplayName(")
		.. between(friendsSource, "function FriendsList:BindFriendGroupAction(", "function FriendsList:UpdateFriendButton(")
		.. between(read(repoRoot, "Modules/FriendsUI.lua"), "function FriendsUI:StyleFriendCard(", "function FriendsUI:StyleQuickJoinCard("),
		"Modern friend card binding")
	local live
	env.C_FriendList = { GetFriendInfo = function(name) if live and live.name == name then return live end end }
	env.C_PartyInfo.InviteUnit = function(name) calls[#calls + 1] = { name = name } end
	for _, reused in ipairs({ false, true }) do
		local character = { type = "wow", name = "Aster-Realm", guid = "Player-100-1", connected = true, index = 1 }
		local action = {
			SetSize = noop, ClearAllPoints = noop, SetPoint = noop,
			Show = function(self) self.shown = true end,
			SetEnabled = function(self, enabled) self.enabled = enabled end,
		}
		if reused then action.friendData, action.bflFriendAction = friend, identity end
		local row = { friendData = character, travelPassButton = action }
		FriendsList:BindFriendRowActions(row, character, "wow_" .. character.name)
		ui:StyleFriendCard(row, {})
		V:Assert(action.shown and action.enabled, "Modern shows an enabled invite for an online character")
		live, calls = { name = character.name, guid = character.guid }, {}
		env.BetterFriendsList_TravelPassButton_OnClick(action)
		V:AssertEqual(#calls, 1, (reused and "Recycled" or "Fresh") .. " Modern card sends one character invite")
		V:AssertEqual(calls[1].name, character.name, "Modern invites the displayed character by full name")
		live.guid = "Player-100-2"
		env.BetterFriendsList_TravelPassButton_OnClick(action)
		V:AssertEqual(#calls, 1, "A replacement character with the same name is not invited")
		live = nil
		env.BetterFriendsList_TravelPassButton_OnClick(action)
		V:AssertEqual(#calls, 1, "A removed character is not invited")
	end
	env.C_FriendList, env.C_PartyInfo.InviteUnit = nil, nil
end
do
	local app = account({ clientProgram = "App", gameAccountID = 100 })
	local forever = account({ hasRealmInfo = true })
	forever.realmID = nil
	check("Forever with realm availability flag and an app session", 18, { app, forever }, true, 1)
	local retail = account({ wowProjectID = 1, hasRealmInfo = true })
	retail.realmID = nil
	check("Retail with realm availability flag and no numeric realm ID", 1, { retail }, true, 1)
	V:AssertEqual(BFL.HasBNetInviteRealmInfo(account({ hasRealmInfo = false })), false,
		"An explicit missing realm cannot be overridden by a numeric ID")
end
do
	local function retailWithoutGUID(overrides)
		local gameAccount = account({ wowProjectID = 1 })
		gameAccount.playerGuid, gameAccount.hasRealmInfo = nil, nil
		for key, value in pairs(overrides or {}) do gameAccount[key] = value end
		return gameAccount
	end
	local function click(liveAccounts)
		accounts, calls = liveAccounts, {}
		env.BetterFriendsList_TravelPassButton_OnClick({ friendData = friend, bflFriendAction = identity })
	end
	env.C_BattleNet.InviteFriend = function(id) calls[#calls + 1] = { id = id, direct = true } end
	click({ retailWithoutGUID() })
	V:AssertEqual(#calls, 1, "An unambiguous Retail account with no GUID sends exactly one invite")
	V:Assert(calls[1].direct and calls[1].id == 99, "Retail sends the live game-account ID directly")
	for _, other in ipairs({ { isOnline = false }, { hasRealmInfo = false } }) do
		other.gameAccountID = 100
		accounts = { retailWithoutGUID(), retailWithoutGUID(other) }
		updateStatus(friend, { gameAccountInfo = accounts[1] }, 1)
		V:Assert(friend.canInvite, "A clearly ineligible second login keeps the account-only button enabled")
		click(accounts)
		V:Assert(#calls == 1 and calls[1].direct and calls[1].id == 99, "Only the eligible login gets the invite")
	end
	click({ retailWithoutGUID({ hasRealmInfo = true, realmID = 0 }) })
	V:Assert(calls[1] and calls[1].direct, "PTR can invite the single GUID-less account using hasRealmInfo")
	click({ retailWithoutGUID({ hasRealmInfo = false }) })
	V:AssertEqual(#calls, 0, "A positive legacy realm ID cannot override hasRealmInfo=false")
	click({ retailWithoutGUID({ gameAccountID = 100, playerGuid = "" }), account({ clientProgram = "App" }) })
	V:Assert(calls[1] and calls[1].direct and calls[1].id == 100, "An app account does not make a WoW target ambiguous")
	click({ retailWithoutGUID(), retailWithoutGUID({ gameAccountID = 100 }) })
	V:AssertEqual(#calls, 0, "Two eligible GUID-less accounts cannot trigger an automatic invite")
	click({ retailWithoutGUID(), account({ wowProjectID = 1, gameAccountID = 100 }) })
	V:Assert(calls[1] and not calls[1].direct and calls[1].id == 100, "The existing GUID-based route takes precedence")
	click({ account({ wowProjectID = 1 }), account({ wowProjectID = 1, gameAccountID = 100 }) })
	V:Assert(#calls == 1 and calls[1].picker, "Multiple Retail accounts with GUIDs still show the picker")
	click({ retailWithoutGUID(), false })
	V:AssertEqual(#calls, 0, "An unreadable second account cannot establish a unique target")
	for _, changes in ipairs({
		{ isOnline = false }, { gameAccountID = 0 }, { wowProjectID = 18 },
		{ factionName = "Horde" }, { realmID = 0 }, { isInCurrentRegion = false }, { classID = 14 },
	}) do
		click({ retailWithoutGUID(changes) })
		V:AssertEqual(#calls, 0, "A missing GUID does not bypass the remaining eligibility checks")
	end
	local secret = {}
	function BFL:IsSecret(value) return value == secret end
	accounts = { retailWithoutGUID(), retailWithoutGUID({ gameAccountID = 100, hasRealmInfo = secret }) }
	updateStatus(friend, { gameAccountInfo = accounts[1] }, 1)
	V:Assert(not friend.canInvite, "An unreadable second login disables the account-only button")
	click(accounts)
	V:AssertEqual(#calls, 0, "A restricted realm flag is not an explicitly ineligible login")
	click({ retailWithoutGUID({ playerGuid = secret }) })
	V:AssertEqual(#calls, 0, "A restricted GUID is not a missing GUID")
	click({ retailWithoutGUID({ gameAccountID = secret }) })
	V:AssertEqual(#calls, 0, "A restricted game-account ID never reaches the invite API")
	click({ retailWithoutGUID({ hasRealmInfo = secret }) })
	V:AssertEqual(#calls, 0, "A restricted hasRealmInfo cannot authorize a direct invite through the legacy ID")
	function BFL:IsSecret() return false end
	local legacyDispatcher = env.FriendsFrame_InviteOrRequestToJoin
	env.FriendsFrame_InviteOrRequestToJoin = nil
	env.FriendsListUtil = { InviteOrRequestToJoin = legacyDispatcher }
	click({ retailWithoutGUID() })
	V:Assert(calls[1] and calls[1].direct, "The fallback also works with the modern Retail dispatcher")
	click({ account({ wowProjectID = 1 }), account({ wowProjectID = 1, gameAccountID = 100, playerGuid = "Player-200-2" }) })
	calls[1].items[2].func()
	V:Assert(calls[2] and calls[2].guid and not calls[2].direct, "Retail picker preserves the modern invite or request dispatcher")
	env.FriendsFrame_InviteOrRequestToJoin, env.FriendsListUtil = legacyDispatcher, nil
	env.WOW_PROJECT_ID, BFL.IsForever = 18, true
	click({ retailWithoutGUID({ wowProjectID = 18 }) })
	V:AssertEqual(#calls, 0, "Forever still requires a GUID")
	env.C_BattleNet.InviteFriend = nil
end
for _, classic in ipairs({ { "Era", 2 }, { "TBC", 5 }, { "Wrath", 11 }, { "Cata", 14 }, { "Mists", 19 } }) do
	check(classic[1] .. " cross realm", classic[2], { account({ wowProjectID = classic[2] }) }, false, 0)
	check(classic[1] .. " same realm", classic[2], { account({ wowProjectID = classic[2], realmID = 100 }) }, true, 1)
	local savedCapability = env.C_PartyInfo.CanFormCrossFactionParties
	env.C_PartyInfo.CanFormCrossFactionParties = nil
	check(classic[1] .. " other faction without Retail API", classic[2],
		{ account({ wowProjectID = classic[2], realmID = 100, factionName = "Horde" }) }, false, 0)
	calls = {}
	env.BetterFriendsList_TravelPassButton_OnClick({ friendData = friend, bflFriendAction = identity })
	V:AssertEqual(#calls, 0, "A forced click cannot invite across factions on Classic")
	env.C_PartyInfo.CanFormCrossFactionParties = savedCapability
end
check("Different WoW project", 18, { account({ wowProjectID = 1 }) }, false, 0)
check("Different region", 18, { account({ isInCurrentRegion = false }) }, false, 0)
check("Missing realm", 18, { account({ realmID = 0 }) }, false, 0)
check("No game accounts", 18, {}, false, 0)
check("App only", 18, { account({ clientProgram = "App" }) }, false, 0)
check("Two WoW logins", 18, { account(), account({ gameAccountID = 100 }) }, true, 2)
check("WoW and App", 18, { account(), account({ clientProgram = "App", gameAccountID = 100 }) }, true, 1)
check("One incompatible WoW login", 18, { account({ wowProjectID = 1, gameAccountID = 100 }), account() }, true, 1)
check("No cross faction capability", 18, { account({ factionName = "Horde" }) }, false, 0)
crossFaction = true
check("Forever requires same faction even with native cross faction enabled", 18, { account({ factionName = "Horde" }) }, false, 0)
questSession = true
check("Quest session blocks cross faction", 18, { account({ factionName = "Horde" }) }, false, 0)
questSession = false
check("Different game mode", 18, { account({ classID = 14 }) }, false, 0)
activeMode = 1
check("Same special game mode", 18, { account({ classID = 14 }) }, true, 1)
activeMode, inviteType = 0, "REQUEST_INVITE"
check("Request to join", 18, { account() }, true, 1)

-- The native dropdown uses FriendsFrame OnShow faction locals, which are not
-- initialized when BFL replaces that frame. The row must use the BFL picker.
env.FriendsFrame_SetupTravelPassDropdown = function() error("Hidden native FriendsFrame dropdown must not be used") end
inviteType = "INVITE"
accounts = { account(), account({ gameAccountID = 100 }) }
calls = {}
env.BetterFriendsList_TravelPassButton_OnClick({ friendData = friend, bflFriendAction = identity })
V:AssertEqual(#calls[1].items, 3, "Fresh multi-account picker has a title and two eligible accounts")
V:Assert(not calls[1].items[2].disabled and not calls[1].items[3].disabled, "Fresh accounts remain enabled without native cached faction data")
calls[1].items[3].func()
V:AssertEqual(calls[2].id, 100, "Row picker dispatches the selected account")

local gameAccountAPI = env.C_BattleNet.GetFriendGameAccountInfo
env.C_BattleNet.GetFriendGameAccountInfo = function(_, index) if index == 1 then return nil end; return accounts[index] end
calls = {}
env.BetterFriendsList_TravelPassButton_OnClick({ friendData = friend, bflFriendAction = identity })
V:AssertEqual(calls[1].id, 100, "An account disappearing during a click does not prevent inviting the remaining one")
env.C_BattleNet.GetFriendGameAccountInfo = gameAccountAPI
accounts = { account({ wowProjectID = 1 }) }
calls = {}
env.BetterFriendsList_TravelPassButton_OnClick({ friendData = friend, bflFriendAction = identity })
V:AssertEqual(#calls, 0, "A now-incompatible account does not open the hidden native dropdown")
friend.connected = false
accounts = { account() }
env.BetterFriendsList_TravelPassButton_OnClick({ friendData = friend, bflFriendAction = identity })
V:AssertEqual(#calls, 0, "An offline row cannot dispatch a stale invite")
friend.connected = true
updateStatus(friend, { gameAccountInfo = accounts[1] }, 1)

-- The older-client dispatcher still distinguishes requests from direct invites.
env.FriendsFrame_InviteOrRequestToJoin = nil
inviteType = "REQUEST_INVITE"
env.BNRequestInviteFriend = function(id) calls[#calls + 1] = { id = id, request = true } end
BFL.BNInviteFriend = function(id) calls[#calls + 1] = { id = id, invite = true } end
calls = {}
local root = menu()
addInviteButton(root, { bnetIDAccount = 42, bflFriendAction = identity }, true, false)
root.buttons[1].callback()
V:Assert(calls[1].request, "Legacy request-to-join uses BNRequestInviteFriend")
env.BetterFriendsList_TravelPassButton_OnClick({ friendData = friend, bflFriendAction = identity })
V:Assert(calls[2].request, "Legacy row request-to-join uses BNRequestInviteFriend")
inviteType = "INVITE"
root = menu()
addInviteButton(root, { bnetIDAccount = 42, bflFriendAction = identity }, true, false)
root.buttons[1].callback()
V:Assert(calls[3].invite, "Legacy direct invite uses BFL.BNInviteFriend")
env.BetterFriendsList_TravelPassButton_OnClick({ friendData = friend, bflFriendAction = identity })
V:Assert(calls[4].invite, "Legacy row direct invite uses BFL.BNInviteFriend")
do
	inviteType = "REQUEST_INVITE"
	accounts = { account(), account({ gameAccountID = 100, playerGuid = "Player-200-2" }) }
	updateStatus(friend, { gameAccountInfo = accounts[1] }, 1)
	local button = { friendData = friend, bflFriendAction = identity }
	calls = {}
	env.BetterFriendsList_TravelPassButton_OnClick(button)
	calls[1].items[2].func()
	V:Assert(calls[2] and calls[2].request, "A fallback picker cannot turn a join request into a direct invitation")
	env.BNRequestInviteFriend = nil
	calls[1].items[2].func()
	V:AssertEqual(#calls, 2, "A missing request API does not fall through to a direct invite")
	inviteType = "SUGGEST_INVITE"
	env.C_PartyInfo.IsPartyFull = function() return true end
	calls[1].items[2].func()
	V:AssertEqual(#calls, 2, "A full party cannot accept a suggestion from the fallback picker")
	inviteType = "INVITE"
	accounts = { account({ wowProjectID = 1 }) }
	env.WOW_PROJECT_ID, BFL.IsForever = 1, false
	updateStatus(friend, { gameAccountInfo = accounts[1] }, 1)
	accounts[1] = account({ wowProjectID = 1, playerGuid = "Player-200-Replacement" })
	env.BetterFriendsList_TravelPassButton_OnClick(button)
	V:AssertEqual(#calls, 2, "A fallback click cannot silently replace the displayed character on the same account")
	accounts[1] = account({ wowProjectID = 1 })
	accounts[1].isInCurrentRegion = false
	env.BetterFriendsList_TravelPassButton_OnClick(button)
	V:AssertEqual(#calls, 2, "A stale cached account cannot bypass the current region check")
	friend.invitableAccounts = nil
	env.BetterFriendsList_TravelPassButton_OnClick(button)
	V:AssertEqual(#calls, 2, "No cached accounts cannot bypass the current region check")
end
io.write("[OK] Invite compatibility smoke: " .. assertions .. " assertions" .. (nativeRestriction and ", including Blizzard Camelot parity" or "") .. (nativeClassicRestriction and " and Classic parity" or "") .. "\n")
