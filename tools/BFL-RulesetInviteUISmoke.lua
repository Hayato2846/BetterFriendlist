-- lua tools/BFL-RulesetInviteUISmoke.lua <repo> <Forever live source> [Forever PTR source] [Retail PTR source]
-- Production model/menu/row/hover/Broker callbacks with real compatibility and
-- native invite-selection helpers. No live protected execution or server ACK.
local repo, native = assert(arg[1]), assert(arg[2])
local file = assert(io.open(repo .. "/tools/BFL-RulesetInviteSmoke.lua", "rb"))
local fixture = file:read("*a"); file:close()
local boundary = assert(fixture:find("equal(BFL.INVITE_RESTRICTION_RULESET,", 1, true))
local body = [=[
local function check(value, message) checks = checks + 1; assert(value, message) end
local function between(source, first, last)
	local a = assert(source:find(first, 1, true), first)
	return source:sub(a, assert(source:find(last, a + #first, true), last) - 1)
end
local FriendsList = {}
env.FriendsList, env.L = FriendsList, BFL.L
BFL.modules = { FriendsList = FriendsList }
function BFL:GetModule(name) return self.modules[name] end
local function run(source, label)
	return assert(load("local BFL, L, FriendsList = ...\n" .. source, "@" .. label, "t", env))(BFL, BFL.L, FriendsList)
end
execute(repo, "Data/ClassColors.lua")
execute(repo, "Utils/ClassUtils.lua")
execute(repo, "Utils/FriendNotes.lua")
execute(repo, "Utils/FriendActions.lua")
local model, main = read(repo, "Modules/FriendsList.lua"), read(repo, "BetterFriendlist.lua")
local menuSource = read(repo, "BetterFriendlist_Interactions/Modules/NativeMenuActions.lua")
local constants = between(model, "local INVITE_RESTRICTION_NONE =", "-- Helper Functions")
run(constants .. "local EMPTY_TABLE = {}\n"
	.. between(model, "local function AreSafeValuesEqual(", "local function IsVisibleGameAccount(")
	.. between(model, "local function GetClassFileFromClassName(", "local function GetInviteRestrictionTextSafe(")
	.. between(model, "function FriendsList:IsInviteTargetInGroup(", "-- Count and dispatch must choose")
	.. between(model, "local function SelectionInviteSlots(", "local function GetSelectionInvite("), "production invite model")
local updateStatus = run(constants .. "\nreturn function(self, friend, accountInfo, i)\nlocal reopenRoster = {}\n"
	.. between(model, "-- PHASE 4 OPTIMIZATION: Pre-calculate Invite Status", "-- The setting is explicitly mobile-only")
	.. "\nend", "production account availability")
local currentFriend, calls, picker, groupMember = nil, {}, nil, false
env.GetFriendsList = function() return FriendsList end
env.BFL_FindBNetFriendData = function() return currentFriend, FriendsList end
function FriendsList:GetFriendUID() return "bnet_42" end
function FriendsList:GetLastInvitedAccountID() return nil end
function FriendsList:SetLastInvitedAccountID(_, id) self.lastInvited = id end
env.BNGetNumFriends = function() return 1 end
BFL.IsBattleNetFriendsListEnabled = function() return true end
local identity = { kind = "bnet", id = 42, tag = "Friend#1234" }
local liveTag = identity.tag
BFL.GetBNetFriendInfo = function() return { bnetAccountID = 42, battleTag = liveTag, isFriend = true } end
env.GetNativeRealmID = function() return 100 end
env.RegionalUniqueNamesEnabled = function() return BFL.IsForever end
env.LE_PARTY_CATEGORY_HOME = 1
env.IsInGroup = function() return groupMember end
env.UnitIsGroupLeader = function() return not groupMember end
env.C_BattleNet.InviteFriend = function(id) calls[#calls + 1] = { kind = "invite", id = id } end
env.C_PartyInfo.RequestInviteFromUnit = function(name) calls[#calls + 1] = { kind = "request-unit", name = name } end
env.BNRequestInviteFriend = function(id) calls[#calls + 1] = { kind = "request", id = id } end
env.HelpTip = { Acknowledge = function() end }
env.FriendsFrame = {}
env.C_PartyInfo.IsPartyFull = function() return false end
local nativeFriends = read(AddOns(native), "Blizzard_FriendsFrame/Camelot/FriendsFrame.lua")
local nativeWrapper = run(between(nativeFriends, "function FriendsFrame_InviteOrRequestToJoin(", "function FriendsFrame_BattlenetInviteByIndex(")
	.. "\nreturn FriendsFrame_InviteOrRequestToJoin", "native invite versus Request Join dispatch")
env.FriendsFrame_InviteOrRequestToJoin = nativeWrapper
env.BFL_GetDisplayedInviteTypeSafe, env.BFL_GetInviteButtonText, env.BFL_InvokeBNetInviteOrRequest, env.BFL_InvokeVerifiedMenuInvite = run(
	between(menuSource, "local function BFL_GetDisplayedInviteTypeSafe(", "-- Multi-Game-Account: Replace Blizzard")
	.. "\nreturn BFL_GetDisplayedInviteTypeSafe, BFL_GetInviteButtonText, BFL_InvokeBNetInviteOrRequest, BFL_InvokeVerifiedMenuInvite",
	"production menu dispatch")
local addInvite = run(between(menuSource, "local function BFL_AddInviteButton(", "local function BFL_GetBNetAccountInfo(")
	.. "\nreturn BFL_AddInviteButton", "production context invite button")
env.BFL_GetContextFullName = function(data) return data.name end
env.TRAVEL_PASS_INVITE, env.INVITE, env.GROUP_INVITE, env.PARTY_INVITE = "Invite", "Invite", "Invite", "Invite"
env.REQUEST_INVITE, env.SUGGEST_INVITE = "Request Join", "Suggest Invite"
env.RED_FONT_COLOR, env.HIGHLIGHT_FONT_COLOR = { r = 1, g = 0, b = 0 }, { r = 1, g = 1, b = 1 }
env.FACTION_ALLIANCE, env.FACTION_HORDE = "Alliance", "Horde"
env.SOCIAL_UI_FRIENDS_LIST_PARTY_BUTTON_OFFLINE_TOOLTIP = "Offline"
env.max = math.max
local function Tooltip()
	local tooltip = { lines = {} }
	function tooltip:SetOwner() self.lines = {} end
	function tooltip:SetText(text) self.text = text end
	function tooltip:AddLine(text) self.lines[#self.lines + 1] = text end
	function tooltip:Show() self.shown = true end
	return tooltip
end
env.BFL_Tooltip = Tooltip()
BFL.OpenSimpleContextMenu = function(_, _, items) picker = items end
local uiBlock = between(main, "local BFL_INVITE_RESTRICTION_NONE =", "-- Display state")
	.. between(main, "local function GetInviteRestrictionText(", "-- TravelPass Button Handlers")
	.. between(main, "function BetterFriendsList_TravelPassButton_OnClick(", "local inviteTypeToButtonText =")
	.. between(main, "local inviteTypeToButtonText =", "-- Button OnClick Handler")
run(uiBlock, "production picker, TravelPass click and hover")
local smartInvite = run(between(read(repo, "BetterFriendlist_Interactions/Modules/BrokerTooltip.lua"), "local function SmartInviteOrJoin(", "local function OpenFriendContextMenu(")
	.. "\nreturn SmartInviteOrJoin", "production Broker invite/request")
local function Menu()
	local menu = { buttons = {} }
	function menu:CreateButton(text, callback)
		local button = Menu(); button.text, button.callback = text, callback
		function button:SetEnabled(value) self.enabled = value end
		function button:SetTooltip(callback) self.tooltip = callback end
		self.buttons[#self.buttons + 1] = button; return button
	end
	return menu
end
local function leaves(root)
	local result = {}
	local function visit(node)
		for _, button in ipairs(node.buttons) do
			if #button.buttons > 0 then visit(button) else result[#result + 1] = button end
		end
	end
	visit(root); return result
end
local function setAccounts(games, online)
	accounts, fresh, calls, picker = games, {}, {}, nil
	for _, account in ipairs(games) do
		if type(account) == "table" and account ~= restricted then
			account.characterName = account.characterName or "Ada Lovelace"
			fresh[account.gameAccountID] = account
		end
	end
	currentFriend = { type = "bnet", bnetAccountID = 42, connected = online ~= false, gameAccountInfo = games[1] }
	updateStatus(FriendsList, currentFriend, { gameAccountInfo = games[1] }, 1)
	return currentFriend
end
local function menu()
	local root = Menu(); addInvite(root, { bnetIDAccount = 42, bflFriendAction = identity }, true, not currentFriend.connected); return leaves(root)
end
local function rowClick() env.BetterFriendsList_TravelPassButton_OnClick({ friendData = currentFriend, bflFriendAction = identity }) end
local function hover()
	env.BetterFriendsList_TravelPassButton_OnEnter({ friendData = currentFriend, bflFriendAction = identity })
	return table.concat(env.BFL_Tooltip.lines, "\n")
end
local function broker(account)
	smartInvite("bnet", { type = "bnet", bnetAccountID = 42, battleTag = identity.tag, client = "WoW", gameAccountID = account.gameAccountID,
		gameAccountInfo = account, characterName = account.characterName, realmName = account.realmName })
end
local function noAction(callback, message)
	local before = #calls; callback(); equal(#calls, before, message)
end

-- The Table focus picker receives a second projection of the compact roster.
-- Its labels must agree with the regular picker even if live lookup fails.
local function checkTablePicker()
	local source = read(repo, "BetterFriendlist_TableView/TableView.lua")
	local summary = run(between(source, "local function Safe(", "local function Text(")
		.. between(source, "local function AccountSummary(", "local function WithoutTextColor(")
		.. "return AccountSummary", "production Table account summaries")
	run(between(model, "function FriendsList:ShowGameAccountPicker(", "-- Set search text"), "production account picker")
	env.wipe = function(t) for key in pairs(t) do t[key] = nil end end
	function FriendsList:GetDisplayName() return "Friend" end
	function FriendsList:GetPreferredGameAccountID() return nil end
	function BFL:GetClientEmbeddedIcon(client, size, subIcon) return subIcon or "" end

	local blocked, allowed = game(401, "PvE"), game(402, "PvP", "Player-18-B")
	blocked.wowProjectID, allowed.wowProjectID = env.WOW_PROJECT_ID, env.WOW_PROJECT_ID
	blocked.hasCompatibleRuleSetForParty, allowed.hasCompatibleRuleSetForParty = false, true
	blocked.subIcon, blocked.realmID = "WoWF", nil
	local friend = setAccounts({ blocked, allowed })
	friend.uid, friend.bflFriendAction = "bnet_" .. identity.tag, identity
	FriendsList:CompactRosterGameAccounts(friend, false, {})
	local _, _, snapshots = summary(friend, friend.gameAccountInfo, false, false, true)
	equal(snapshots[1].subIcon, "WoWF", "Table keeps the title icon variant")
	equal(snapshots[1].bflRestriction, BFL.INVITE_RESTRICTION_RULESET, "Table keeps the numeric restriction")
	equal(snapshots[2].bflRestriction, 0, "Table keeps the unrestricted numeric value")
	equal(snapshots[1].hasCompatibleRuleSetForParty, false, "Table preserves explicit incompatibility")
	equal(snapshots[2].hasCompatibleRuleSetForParty, true, "Table preserves compatibility across different realm labels")
	liveTag = "Replacement#1234"
	FriendsList:ShowGameAccountPicker({}, friend)
	local regular = picker
	check(regular[4].text:find(BFL.L.INVITE_RESTRICTION_RULESET, 1, true), "The blocked account shows its reason")
	check(not regular[5].text:find(BFL.L.INVITE_RESTRICTION_RULESET, 1, true), "The compatible account has no block")
	FriendsList:ShowGameAccountPicker({}, friend, snapshots)
	equal(picker[4].text, regular[4].text, "Table keeps the blocked account label without a realm ID")
	equal(picker[5].text, regular[5].text, "Table does not invent a block for the alternate account")
	liveTag = identity.tag
	allowed.hasCompatibleRuleSetForParty = false
	FriendsList:ShowGameAccountPicker({}, friend, snapshots)
	check(picker[5].text:find(BFL.L.INVITE_RESTRICTION_RULESET, 1, true), "Live data supersedes the Table snapshot on recovery")
	equal(#calls, 0, "Opening the focus picker never submits an invitation")

	local hidden = game(403, "PvE")
	hidden.subIcon, hidden.hasCompatibleRuleSetForParty, hidden.bflRestriction = secret, secret, secret
	hidden.hasRealmInfo = false
	local _, _, filtered = summary({ gameAccounts = { hidden } }, hidden, false, false, true)
	equal(filtered[1].hasRealmInfo, false, "A numeric realm ID cannot override missing realm information")
	check(filtered[1].subIcon == nil and filtered[1].hasCompatibleRuleSetForParty == nil and filtered[1].bflRestriction == nil,
		"Table skips unreadable account hints")
end
checkTablePicker()

for _, own in ipairs({ "PvE", "PvP", "RP", "RP PvP" }) do
	playerRealm = "CAMWOW EU5 Realm 5 " .. own
	for _, target in ipairs({ "PvE", "PvP", "RP", "RP PvP" }) do
		for _, request in ipairs({ false, true }) do
			local account = game(10, target, request and "Player-18-B" or "Player-18-A")
			setAccounts({ account })
			local buttons = menu()
			equal(currentFriend.canInvite, own == target, "TravelPass model enablement follows the same Ruleset decision")
			equal(#buttons, 1, "same/cross Ruleset stays represented by one real menu entry")
			equal(buttons[1].enabled, own == target, "production menu enablement matches canonical Ruleset equality")
			if own ~= target then
				local tip = Tooltip(); buttons[1].tooltip(tip)
				check(#tip.lines > 0, "disabled menu entry retains its reason on hover")
				noAction(buttons[1].callback, "forced disabled menu click cannot submit")
				noAction(rowClick, "forced disabled TravelPass click cannot submit")
				noAction(function() broker(account) end, "Broker cannot submit across Rulesets")
				check(hover():lower():find("ruleset", 1, true) ~= nil, "TravelPass hover names the Ruleset restriction")
			else
				buttons[1].callback(); equal(#calls, 1, "same Ruleset menu submits exactly once")
				equal(calls[1].kind, request and "request" or "invite", "native menu wrapper preserves invite/request intent")
				rowClick(); equal(#calls, 2, "same Ruleset row submits once")
				equal(calls[2].kind, request and "request" or "invite", "native TravelPass wrapper preserves invite/request intent")
				groupMember = request; broker(account); groupMember = false
				equal(#calls, 3, "same Ruleset Broker submits once")
				equal(calls[3].kind, request and "request-unit" or "invite", "Broker preserves invite/request intent")
			end
		end
	end
end

-- Exercise the real shared dispatcher with HasSecretValues=false. Only the
-- final owned-menu surface is mocked; its invite builder remains production.
playerRealm = "CAMWOW EU5 Realm 5 PvE"
setAccounts({ game(10, "PvP") })
local dispatchedMenu
function BFL:OpenBetterFriendlistContextMenu(_, menuType, context)
	equal(menuType, "BN_FRIEND", "real dispatcher retains the BNet menu type")
	check(context.bflOrigin == "BetterFriendlist", "real dispatcher marks owned context")
	dispatchedMenu = Menu(); addInvite(dispatchedMenu, context, true, false); return true
end
BFL.OpenContextMenu({}, "BN_FRIEND", { bnetIDAccount = 42 }, "Friend")
check(dispatchedMenu and leaves(dispatchedMenu)[1].enabled == false,
	"Forever routes to its owned disabled menu even when HasSecretValues is false")

for _, request in ipairs({ false, true }) do
	setAccounts({ game(10, "PvE", request and "Player-18-B" or "Player-18-A") })
	env.FriendsFrame_InviteOrRequestToJoin = nil
	menu()[1].callback()
	equal(calls[1].kind, request and "request" or "invite", "context fallback preserves Request Join versus Invite")
	rowClick()
	equal(calls[2].kind, request and "request" or "invite", "row fallback preserves Request Join versus Invite")
	env.FriendsFrame_InviteOrRequestToJoin = nativeWrapper
end

setAccounts({ game(10, "Unknown") })
equal(menu()[1].enabled, true, "unknown target Ruleset preserves existing native eligibility")
rowClick(); equal(#calls, 1, "unknown Ruleset does not invent a row restriction")
local normalizedTarget = game(10, "Unknown")
normalizedTarget.realmName, normalizedTarget.richPresence = nil, "Westfall - CAMWOWEU5Realm9RPPvP"
setAccounts({ normalizedTarget })
equal(menu()[1].enabled, false, "UI consumes the real helper's normalized rich-presence Ruleset")
noAction(rowClick, "normalized rich-presence mismatch cannot submit")

playerRealm = "CAMWOW EU5 Realm 5 PvE"
local blocked, allowed = game(10, "PvP"), game(11, "PvE", "Player-18-B")
setAccounts({ blocked, allowed })
local buttons = menu()
equal(#buttons, 2, "mixed-account menu shows the blocked and valid character")
local good, bad
for _, button in ipairs(buttons) do if button.enabled then good = button else bad = button end end
check(good and bad, "exactly one mixed-account entry is actionable")
noAction(bad.callback, "forced mixed blocked click cannot submit")
good.callback(); equal(calls[1].id, allowed.gameAccountID, "mixed menu submits only the compatible character")
rowClick(); equal(calls[2].id, allowed.gameAccountID, "mixed TravelPass bypasses blocked native focus")
check(not hover():lower():find("ruleset", 1, true), "mixed TravelPass hover uses its eligible account")

setAccounts({ game(10, "PvE"), game(11, "PvE", "Player-18-B") })
BFL.ShowMultiAccountInvitePicker(accounts, { friendData = currentFriend, bflFriendAction = identity })
equal(#picker, 3, "compatible multi-account picker preserves both actions")
picker[2].func(); picker[3].func()
local actionsByID = {}; for _, action in ipairs(calls) do actionsByID[action.id] = action.kind end
equal(actionsByID[10], "invite", "picker executes native Invite for the selected character")
equal(actionsByID[11], "request", "picker executes native Request Join for the selected character")

do
	local previous = env.GetDisplayedInviteType
	env.GetNumGroupMembers, env.IsInRaid = function() return 0 end, function() return false end
	FriendsList.filterMode = "invitable"
	setAccounts({ game(10, "PvE", "Player-18-B"), game(11, "PvE", "Player-18-A") })
	rowClick()
	check(not picker and #calls == 1 and calls[1].kind == "invite" and calls[1].id == 11,
		"Filtered TravelPass targets the direct secondary instead of requesting the primary")
	hover()
	equal(env.BFL_Tooltip.text, "Invite", "Filtered TravelPass describes a direct invitation")
	local previousLogin = accounts[2]
	local replacement = game(11, "PvE", "Player-18-Replacement")
	replacement.characterName = "Bea Byron"
	accounts[2], fresh[11] = replacement, replacement
	noAction(rowClick, "A new character on the secondary login cannot inherit a filtered button click")
	accounts[2], fresh[11] = previousLogin, previousLogin
	env.GetDisplayedInviteType = function() return "INVITE" end
	rowClick()
	check(picker and #picker == 3, "Two direct characters still offer a picker")
	env.GetDisplayedInviteType = function() return "REQUEST_INVITE" end
	noAction(picker[2].func, "A filtered picker cannot turn into a join request")
	noAction(rowClick, "A filtered row cannot turn into a join request")
	env.GetDisplayedInviteType, FriendsList.filterMode = previous, "all"
	env.GetNumGroupMembers, env.IsInRaid = nil, nil
end

setAccounts({ game(10, "PvE"), game(11, "PvE", "Player-18-B") })
local oldMenuInvite = menu()[1].callback
BFL.ShowMultiAccountInvitePicker(accounts, { friendData = currentFriend, bflFriendAction = identity })
local oldPickerInvite = picker[2].func
liveTag = "Replacement#1234"
noAction(oldMenuInvite, "an open invite menu cannot invite a replacement Battle.net account")
noAction(oldPickerInvite, "an open account picker cannot invite a replacement Battle.net account")
noAction(rowClick, "the stale invite row cannot invite a replacement Battle.net account")
liveTag = identity.tag
local retained = accounts[2]
accounts = { retained }
noAction(oldMenuInvite, "a separately readable game account must still belong to the selected friend")
noAction(oldPickerInvite, "an open picker rejects an account that moved out of the selected friend's roster")

setAccounts({ game(10, "PvP"), game(11, "RP") })
buttons = menu(); equal(#buttons, 2, "all-blocked menu preserves both reasons")
for _, button in ipairs(buttons) do
	equal(button.enabled, false, "every blocked submenu button uses actual SetEnabled(false)")
	noAction(button.callback, "forced all-blocked callback cannot submit")
end
BFL.ShowMultiAccountInvitePicker(accounts, { friendData = currentFriend, bflFriendAction = identity })
equal(#picker, 3, "account picker contains title and both blocked characters")
for i = 2, #picker do
	check(picker[i].disabled and picker[i].text:lower():find("ruleset", 1, true), "picker labels its disabled Ruleset entries")
	noAction(picker[i].func, "forced disabled picker callback cannot submit")
end

setAccounts({ restricted })
equal(#menu(), 0, "restricted account containers cannot create invite actions")
noAction(rowClick, "restricted native account cannot be dispatched by forced row click")
local hoverOK, hoverError = pcall(hover)
check(hoverOK, "restricted native account hover must fail closed: " .. tostring(hoverError))
do
	local native, forever = BFL.GetBNetInviteTooltipInfo, BFL.IsForever
	BFL.GetBNetInviteTooltipInfo, BFL.IsForever = function() return nil end, false
	local ok, err = pcall(hover)
	BFL.GetBNetInviteTooltipInfo, BFL.IsForever = native, forever
	check(ok, "Fallback hover skips inaccessible game accounts outside Forever: " .. tostring(err))
end

for _, mutation in ipairs({ "guid", "ruleset", "offline", "faction", "missing", "forbidden", "secret", "region", "gameMode", "secretFaction" }) do
	local captured = game(10, "PvE")
	setAccounts({ captured })
	local callback = menu()[1].callback
	BFL.ShowMultiAccountInvitePicker({ captured }, { friendData = currentFriend, bflFriendAction = identity })
	local pickerCallback = picker[2].func
	local changed = {}; for key, value in pairs(captured) do changed[key] = value end
	if mutation == "guid" then changed.playerGuid = "Player-18-Reassigned"
	elseif mutation == "ruleset" then changed.realmName = "CAMWOW EU5 Realm 5 PvP"
	elseif mutation == "offline" then changed.isOnline = false
	elseif mutation == "faction" then changed.factionName = "Horde"
	elseif mutation == "missing" then changed = nil
	elseif mutation == "secret" then changed = restricted
	elseif mutation == "region" then changed.isInCurrentRegion = false
	elseif mutation == "gameMode" then changed.classID = 14
	elseif mutation == "secretFaction" then changed.factionName = secret
	else refreshError = true end
	fresh[10] = changed
	local entry = FriendsList:BuildAccountDisplay(captured)
	equal(FriendsList:GetLiveMenuInviteAccount(entry), nil, mutation .. " prevents fresh menu target validation")
	noAction(callback, mutation .. " stale menu cannot submit")
	noAction(pickerCallback, mutation .. " stale picker cannot submit")
	noAction(function() broker(captured) end, mutation .. " stale Broker cannot submit")
	noAction(rowClick, mutation .. " stale TravelPass cannot submit")
	refreshError = false
end

setAccounts({ game(10, "PvE") })
local openBeforePlayerSwitch = menu()[1].callback
playerRealm = "CAMWOW EU5 Realm 5 PvP"
noAction(openBeforePlayerSwitch, "player Ruleset change also invalidates an already open menu")
playerRealm = "CAMWOW EU5 Realm 5 PvE"
local captured = game(10, "PvE")
setAccounts({ captured })
local readOnly = {}; for key, value in pairs(captured) do if key:sub(1, 3) ~= "bfl" then readOnly[key] = value end end
setmetatable(readOnly, { __newindex = function() error("Native snapshot mutated") end })
fresh[10] = readOnly
equal(FriendsList:GetLiveMenuInviteAccount(FriendsList:BuildAccountDisplay(captured)), readOnly,
	"menu validation accepts the unchanged fresh account")
rowClick(); equal(#calls, 1, "fresh immutable account can be dispatched without writing addon fields")
equal(readOnly.bflIsInvitable, nil, "UI does not add cached eligibility to fresh native records")

env.BNGetFriendIndex = function(id) return id == 42 and 1 or nil end
local withoutGUID = game(10, "PvE"); withoutGUID.playerGuid = nil
setAccounts({ withoutGUID })
check(FriendsList:IsOnlyOnlineMenuInviteAccount(identity, 10), "the only GUID-less online account is identified")
check(not FriendsList:IsOnlyOnlineMenuInviteAccount({ kind = "bnet", id = 43, tag = identity.tag }, 10), "an unknown friend cannot authorize a direct invite")
check(not FriendsList:IsOnlyOnlineMenuInviteAccount(identity, 11), "a different account cannot authorize a direct invite")
setAccounts({ withoutGUID, game(11, "PvE") })
check(not FriendsList:IsOnlyOnlineMenuInviteAccount(identity, 10), "multiple live accounts make the direct invite ambiguous")

for _, missingGUID in ipairs({ false, "" }) do
	local unpinned = game(10, "PvE"); unpinned.playerGuid = missingGUID or nil
	setAccounts({ unpinned })
	equal(currentFriend.canInvite, false, "missing/empty GUID is unavailable in the production model")
	equal(#menu(), 0, "missing/empty GUID cannot create an active menu entry")
	local staleEntry = FriendsList:BuildAccountDisplay(unpinned)
	staleEntry.isInvitable = true -- Force past the UI state to test the dispatch guard itself.
	fresh[10] = game(10, "PvE", "Player-18-OtherCharacter")
	noAction(function() env.BFL_InvokeBNetInviteOrRequest(staleEntry) end,
		"missing captured GUID cannot authorize a newly bound character")
	noAction(rowClick, "unverifiable captured GUID cannot submit through the row either")
end
setAccounts({ game(10, "PvE", "Player-18-Recovered") })
equal(menu()[1].enabled, true, "readable GUID recovery restores normal invite enablement")
rowClick(); equal(#calls, 1, "readable GUID recovery dispatches normally")

setAccounts({ game(10, "PvE") }, false)
equal(#menu(), 0, "offline friend has no context invite")
noAction(rowClick, "offline TravelPass cannot submit")
check(hover():find("Offline", 1, true), "offline hover does not retain an old Ruleset reason")
for _, field in ipairs({ "realmID", "isInCurrentRegion", "wowProjectID", "classID" }) do
	local account = game(10, "PvE")
	account[field] = ({ realmID = 0, isInCurrentRegion = false, wowProjectID = 1, classID = 14 })[field]
	if field == "realmID" then account.hasRealmInfo = false end
	setAccounts({ account })
	equal(currentFriend.canInvite, false, "existing native gate remains blocked: " .. field)
	equal(#menu(), 0, "Ruleset equality cannot create an entry through native gate: " .. field)
	noAction(rowClick, "forced row preserves native gate: " .. field)
end

for _, flavor in ipairs({ { 1, false }, { 2, true } }) do
	BFL.IsForever, BFL.IsClassic, env.WOW_PROJECT_ID = false, flavor[2], flavor[1]
	local account = game(10, "PvP"); account.wowProjectID = flavor[1]
	setAccounts({ account })
	equal(menu()[1].enabled, true, "Retail/Classic retain native eligibility without Forever Ruleset gating")
	rowClick(); equal(#calls, 1, "Retail/Classic row behavior remains available")
end

BFL.IsClassic, BFL.IsRetail, BFL.HasSecretValues, env.WOW_PROJECT_ID = false, true, true, 1
env.InCombatLockdown = function() return false end
do
	local target = game(10, "PvE")
	target.wowProjectID = 1
	setAccounts({ target })
	local root = Menu()
	addInvite(root, { bnetIDAccount = 42, bflFriendAction = false }, true, false, nil, currentFriend)
	local button = leaves(root)[1]
	check(not button or not button.enabled, "A missing row identity cannot offer an active fallback invite")
	local getFriend, getIndex, count = BFL.GetBNetFriendInfo, env.BNGetFriendIndex, env.BNGetNumFriends
	env.BNGetFriendIndex = function() return 1 end
	env.BNGetNumFriends = function() return 2 end
	BFL.GetBNetFriendInfo = function(index)
		if index == 2 then return getFriend() end
		return { bnetAccountID = 99, battleTag = identity.tag, isFriend = true }
	end
	rowClick()
	equal(#calls, 1, "TravelPass finds the original friend after a stale positive index")
	equal(calls[1].id, 10, "TravelPass sends only to the original game account")
	env.BNGetNumFriends = function() return 1 end
	noAction(rowClick, "A matching BattleTag alone cannot authorize an invite after removal")
	BFL.GetBNetFriendInfo, env.BNGetFriendIndex, env.BNGetNumFriends = getFriend, getIndex, count
	target.wowProjectID = nil
	setAccounts({ target })
	check(not currentFriend.canInvite, "Missing project data cannot enable an unusable Retail button")
	target.wowProjectID, target.isOnline = 1, false
	setAccounts({ target })
	check(not currentFriend.canInvite, "An offline WoW session cannot enable a Retail invite")
	target.isOnline, target.gameAccountID = true, 0
	setAccounts({ target })
	check(not currentFriend.canInvite, "An invalid game account cannot enable a Retail invite")
end
local ptrAccount = game(10, "PvE")
ptrAccount.wowProjectID, ptrAccount.hasRealmInfo, ptrAccount.realmID, ptrAccount.playerGuid = 1, true, nil, nil
setAccounts({ ptrAccount })
check(currentFriend.canInvite, "PTR account with hasRealmInfo=true is eligible without a realm ID")
check(FriendsList:IsOnlyOnlineMenuInviteAccount(identity, 10), "The verified menu can use the one PTR account without a GUID")
local verifiedMenu = Menu()
addInvite(verifiedMenu, { bnetIDAccount = 42, bflFriendAction = identity }, true, false, nil, currentFriend)
local verifiedButton = leaves(verifiedMenu)[1]
check(verifiedButton and verifiedButton.enabled, "PTR GUID-less menu invite is enabled")
verifiedButton.callback()
equal(#calls, 1, "Verified Retail menu issues one invite for the PTR account")

do
	local oldFriend, oldIndex, oldCount = BFL.GetBNetFriendInfo, env.BNGetFriendIndex, env.BNGetNumFriends
	local oldGame = env.C_BattleNet.GetFriendGameAccountInfo
	env.BNGetFriendIndex = function() return 1 end
	env.BNGetNumFriends = function() return 2 end
	BFL.GetBNetFriendInfo = function(index)
		if index == 2 then return oldFriend(index) end
		return { bnetAccountID = 99, battleTag = "Other#1000", isFriend = true }
	end
	env.C_BattleNet.GetFriendGameAccountInfo = function(index, slot)
		if index == 2 then return oldGame(index, slot) end
		return { gameAccountID = 299, isOnline = true, wowProjectID = 1 }
	end
	verifiedButton.callback()
	equal(#calls, 2, "The final GUID-less menu check follows the verified friend to the new slot")
	equal(calls[2].id, 10, "The stale index cannot redirect the invitation")
	env.BNGetNumFriends = function() return 1 end
	noAction(verifiedButton.callback, "An absent friend cannot be invited through a stale menu")
	BFL.GetBNetFriendInfo, env.BNGetFriendIndex, env.BNGetNumFriends = oldFriend, oldIndex, oldCount
	env.C_BattleNet.GetFriendGameAccountInfo = oldGame
end

do
	local a, b = game(10, "PvE"), game(11, "PvE")
	a.wowProjectID, b.wowProjectID = 1, 1
	a.playerGuid, b.playerGuid = nil, ""
	setAccounts({ a, b })
	check(not currentFriend.canInvite, "Two unknown characters cannot enable a dead Invite button")
	noAction(rowClick, "No automatic choice between unknown characters")
	a.playerGuid, b.playerGuid = "Player-1-A", "Player-1-B"
	a.factionName, b.factionName = "Horde", "Horde"
	local previous = env.C_PartyInfo.CanFormCrossFactionParties
	local allowedNow = true
	env.C_PartyInfo.CanFormCrossFactionParties = function() return allowedNow end
	setAccounts({ a, b })
	rowClick()
	local choose = assert(picker[2].func)
	allowedNow = false
	noAction(choose, "A picker opened earlier cannot bypass a new faction restriction")
	env.C_PartyInfo.CanFormCrossFactionParties = previous
	setAccounts({ ptrAccount })
end

local blockedAccount = game(10, "PvE")
blockedAccount.wowProjectID, blockedAccount.hasRealmInfo, blockedAccount.playerGuid = 1, false, nil
accounts[1] = blockedAccount
noAction(verifiedButton.callback, "The single-account recheck rejects hasRealmInfo=false despite a positive realm ID")
setAccounts({ blockedAccount })
equal(currentFriend.canInvite, false, "PTR friend list blocks hasRealmInfo=false despite a positive realm ID")
check(not FriendsList:IsOnlyOnlineMenuInviteAccount(identity, 10), "The single-account check preserves an explicit false")

local function checkPTR(root, sourcePath, projectID, isForever)
	BFL.IsMainline, BFL.IsClassic, BFL.IsRetail, BFL.IsForever = true, false, true, isForever
	env.WOW_PROJECT_ID = projectID
	env.ERR_PARTY_INVITE_INCOMPATIBLE_RULE_SET = BFL.L.INVITE_RESTRICTION_RULESET
	execute(root, sourcePath .. "/FriendsListConstants.lua")
	execute(root, sourcePath .. "/FriendsListUtil.lua")
	playerRealm = "CAMWOW EU5 Realm 5 PvE"
	checkTablePicker()
	local blocked, allowed = game(401, "PvE"), game(402, "PvP", "Player-18-B")
	blocked.wowProjectID, allowed.wowProjectID = projectID, projectID
	equal(BFL.GetGameAccountRulesetInviteRestriction(blocked), nil, "Missing compatibility keeps matching rulesets eligible")
	equal(BFL.GetGameAccountRulesetInviteRestriction(allowed), isForever and BFL.L.INVITE_RESTRICTION_RULESET or nil,
		"Missing compatibility preserves the Forever realm fallback only")
	blocked.hasCompatibleRuleSetForParty, allowed.hasCompatibleRuleSetForParty = false, true
	if not isForever then allowed.factionName = "Horde" end -- Native selection prefers the blocked Alliance account.
	setAccounts({ blocked, allowed })
	equal(currentFriend.numInvitableAccounts, 1, "The model counts only the compatible account")
	equal(currentFriend.invitableAccounts[1].gameAccountID, 402, "Native true takes priority over a mismatch in realm text")
	local buttons = menu()
	equal(#buttons, 2, "Both accounts are shown")
	equal(buttons[1].enabled, true, "The compatible account stays enabled")
	equal(buttons[2].enabled, false, "Native false blocks the matching realm text")
	local tooltipInfo, reason = BFL.GetBNetInviteTooltipInfo(1)
	equal(reason, "", "The hover allows a compatible account when another is blocked")
	equal(tooltipInfo.playerGUID, allowed.playerGuid, "The hover selects the same compatible account as the row")
	equal(tooltipInfo.inviteType, isForever and "REQUEST_INVITE" or "REQUEST_INVITE_CROSS_FACTION",
		"The hover preserves request and faction labels for the selected account")
	noAction(buttons[2].callback, "A disabled account does not dispatch")
	noAction(function() broker(blocked) end, "The Broker cannot dispatch to the incompatible account")
	buttons[1].callback()
	rowClick()
	equal(#calls, 2, "The compatible menu and row each dispatch once")
	equal(calls[1].id, 402, "The menu dispatches to the compatible account")
	equal(calls[2].id, 402, "The row dispatches to the compatible account")
	allowed.hasCompatibleRuleSetForParty = false
	noAction(buttons[1].callback, "An open menu rechecks a changed ruleset before dispatch")
	noAction(rowClick, "The row cannot dispatch when both accounts become incompatible")
	equal(select(2, BFL.GetBNetInviteTooltipInfo(1)), BFL.L.INVITE_RESTRICTION_RULESET,
		"The hover names the ruleset restriction when no account qualifies")
end

if arg[3] then checkPTR(arg[3], "Interface/AddOns/Blizzard_FriendsFrame/Mainline", 18, true) end
if arg[4] then checkPTR(arg[4], "AddOns/Blizzard_FriendsFrame/Mainline", 1, false) end

io.write(("Ruleset invite UI smoke: %d checks passed\n"):format(checks))
]=]
assert(load(fixture:sub(1, boundary - 1) .. body, "@production Ruleset invite UI smoke", "t", _G))()
