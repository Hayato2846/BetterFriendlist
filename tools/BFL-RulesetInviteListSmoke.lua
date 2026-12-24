-- lua tools/BFL-RulesetInviteListSmoke.lua <repo>
-- Real list ingestion, eligibility, menu models and bulk invite dispatch.
-- Engine APIs/rendering are mocked; no live invitations are sent.
local repo = arg[1] or "."
local file = assert(io.open(repo .. "/tools/BFL-FriendsListStartupSmoke.lua", "rb"))
local fixture = file:read("*a"); file:close()
-- Complete the engine fixture's existing game-mode enum so its native gate is
-- exercised when a fresh account changes mode after collection.
fixture = fixture:gsub("GameMode = { Standard = 0 }", "GameMode = { Standard = 0, Plunderstorm = 1, WoWHack = 2 }", 1)
local boundary = assert(fixture:find("-- A layout switch replaces the view", 1, true))
local cases = [=[
local function ga(id, ruleset, overrides)
	local value = { isOnline = true, clientProgram = "WoW", wowProjectID = 18, realmID = 100,
		realmName = "CAMWOW EU5 Realm 9 " .. (ruleset or "PvP"), characterName = "Ada Lovelace",
		characterLevel = 16, classID = 1, factionName = "Alliance", isInCurrentRegion = true,
		playerGuid = "Player-18-" .. id, gameAccountID = id, areaName = "Elwynn" }
	for key, field in pairs(overrides or {}) do value[key] = field end
	return value
end
local function scenario(accounts, options)
	options = options or {}
	local snapshot = options.battleTag and normal("Friend#1234") or title()
	snapshot.isFavorite, snapshot.isFriend = true, true
	snapshot.gameAccountInfo = accounts[1]
	local c = setup({ snapshot }, { modern = true, classic = options.classic,
		configure = function(BFL) BFL.IsForever = options.forever ~= false end })
	local env, BFL, list = c.env, c.BFL, c.list
	BFL.IsForever = options.forever ~= false
	env.WOW_PROJECT_ID = options.project or 18
	env.Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
	env.RegionalUniqueNamesEnabled = function() return BFL.IsForever end
	env.GetRealmName = function() return options.playerRealm or "CAMWOW EU5 Realm 1 PvP" end
	env.GetNormalizedRealmName = function() return env.GetRealmName():gsub("%s+", "") end
	env.C_PartyInfo.CanFormCrossFactionParties = function() return options.crossFaction == true end
	env.GetNumGroupMembers = function() return options.grouped and 1 or 0 end
	env.IsInRaid = function() return false end
	env.UnitNameUnmodified = function(unit) if options.grouped and unit == "party1" then return "Ada", "Byron" end end
	env.UnitName = env.UnitNameUnmodified
	local clock = 100
	env.GetTime = function() clock = clock + 1; return clock end
	c.sent, c.fresh, c.current = {}, 0, {}
	for _, account in ipairs(accounts) do c.current[account.gameAccountID] = account end
	env.C_BattleNet.GetFriendNumGameAccounts = function() return #accounts end
	env.C_BattleNet.GetFriendGameAccountInfo = function(_, index) return accounts[index] end
	env.C_BattleNet.GetGameAccountInfoByID = function(id) c.fresh = c.fresh + 1; return c.current[id] end
	env.C_BattleNet.InviteFriend = function(id) c.sent[#c.sent + 1] = id end
	BFL.modules.DB.GetPreferredGameAccount = function() return options.preferred end
	list:UpdateFriendsList()
	c.friend = assert(list.friendsList[1])
	return c
end
local function copy(value) local result = {}; for key, field in pairs(value) do result[key] = field end; return result end

local blocked = scenario({ ga(1, "PvE") })
check(not blocked.friend.canInvite, "Known Ruleset mismatch disables the friend")
equal(blocked.friend.numInvitableAccounts, 0, "Ruleset mismatch cannot enter eligible accounts")
equal(blocked.friend.inviteRestriction, 14, "Ruleset uses the BFL-owned restriction ID")
local display = blocked.list:BuildAccountDisplay(blocked.friend.gameAccountInfo)
check(not display.isInvitable and display.restriction == 14, "Account model stays disabled")
equal(display.restrictionText, blocked.BFL.L.INVITE_RESTRICTION_RULESET,
	"Ruleset restriction uses the concise localized invite message")
local entries = blocked.list:GetInviteAccountEntries(blocked.friend)
equal(#entries, 1, "A single blocked account remains visible in the invite menu model")
equal(entries[1].restrictionText, display.restrictionText, "Menu uses the exact detail reason")
equal(blocked.fresh, 0, "Building data and menu models performs no fresh target API reads")

local staleMetadata = copy(blocked.current[1])
staleMetadata.bflIsInvitable, staleMetadata.bflRestriction = true, 0
local pure = blocked.list:BuildAccountDisplay(staleMetadata)
check(not pure.isInvitable and pure.restriction == 14, "Pure Ruleset check overrides stale eligible metadata")
check(staleMetadata.bflIsInvitable and staleMetadata.bflRestriction == 0, "Display model does not rewrite caller metadata")
equal(pure.gameAccountID, staleMetadata.gameAccountID, "Display model preserves game account identity")
equal(pure.playerGuid, staleMetadata.playerGuid, "Display model preserves character identity")
local recoveredMetadata = copy(blocked.current[1])
recoveredMetadata.realmName = "UnrecognizedRealm"
local recoveredDisplay = blocked.list:BuildAccountDisplay(recoveredMetadata)
check(recoveredDisplay.isInvitable and recoveredDisplay.restrictionText == nil,
	"Cached Ruleset-only metadata cannot turn a now-unknown Ruleset into a new block")
check(not recoveredMetadata.bflIsInvitable and recoveredMetadata.bflRestriction == 14,
	"Model recovery leaves native snapshot metadata untouched")

local noProject = ga(1, "PvE"); noProject.wowProjectID = nil
local missingProject = scenario({ noProject })
check(not missingProject.friend.canInvite and missingProject.friend.inviteRestriction == 14,
	"Known mismatch is checked in the missing-project native branch")
for _, realm in ipairs({ "PvP", "UnrecognizedRealm" }) do
	local c = scenario({ ga(1, realm) })
	check(c.friend.canInvite, "Same or unknown Ruleset adds no new restriction")
end
local faction = scenario({ ga(1, "PvP", { factionName = "Horde" }) }, { crossFaction = true })
check(not faction.friend.canInvite and faction.friend.inviteRestriction == 2,
	"Forever factions must match even when the general native capability is true")
local unknownFaction = scenario({ ga(1, "PvP", { factionName = "" }) }, { crossFaction = true })
check(unknownFaction.friend.canInvite, "Unreadable/empty optional faction adds no invented known-faction mismatch")
local partial = ga(1, "PvP"); partial.isOnline = nil
equal(blocked.list:GetGameAccountInviteRestriction(partial), 4, "Missing native online evidence cannot create eligible accounts")
partial.isOnline, partial.gameAccountID = true, 1.5
equal(blocked.list:GetGameAccountInviteRestriction(partial), 4, "Invalid account IDs cannot create eligible accounts")

local mixed = scenario({ ga(1, "PvE"), ga(2, "PvP"), ga(3, "PvP", { factionName = "Horde" }),
	ga(4, "PvP", { wowProjectID = 1 }) }, { crossFaction = true })
check(mixed.friend.canInvite, "A compatible secondary login keeps the friend invitable")
equal(mixed.friend.numInvitableAccounts, 1, "Only the compatible secondary login is eligible")
equal(mixed.friend.invitableAccounts[1].gameAccountID, 2, "Primary mismatch cannot enter the eligible list")
entries = mixed.list:GetInviteAccountEntries(mixed.friend)
equal(#entries, 2, "Invite model exposes eligible plus Ruleset-blocked accounts only")
equal(entries[1].gameAccountID, 2, "Eligible entry retains its identity")
equal(entries[2].gameAccountID, 1, "Blocked primary appears exactly once")
check(not entries[2].isInvitable and entries[2].restrictionText ~= nil, "Blocked alternate carries hover detail")
equal(mixed.list:GetInvitableCount("favorites"), 1, "Bulk count finds the eligible secondary")
mixed.list:InviteGroupToParty("favorites")
equal(table.concat(mixed.sent, ","), "2", "Bulk dispatch sends only the fresh eligible secondary")
equal(mixed.fresh, 1, "Bulk dispatch refreshes the selected account once")

local allBlocked = scenario({ ga(1, "PvE"), ga(2, "RP") })
equal(#allBlocked.list:GetInviteAccountEntries(allBlocked.friend), 2, "All Ruleset-blocked accounts remain visible")
equal(allBlocked.list:GetInvitableCount("favorites"), 0, "Bulk count excludes known mismatches")
allBlocked.list:InviteGroupToParty("favorites")
equal(#allBlocked.sent, 0, "Bulk action cannot bypass a known Ruleset restriction")

-- Native gates are checked on the fresh record, beyond the new policy helper.
for _, mutation in ipairs({ { realmName = "CAMWOW EU5 Realm 9 PvE" }, { factionName = "Horde" },
	{ playerGuid = "Player-Other" }, { isOnline = false }, { isInCurrentRegion = false }, { realmID = 0 },
	{ classID = 14 }, { wowProjectID = 1 }, { clientProgram = "App" }, { gameAccountID = 99 } }) do
	local c = scenario({ ga(1, "PvP") })
	local fresh = copy(c.current[1]); for key, value in pairs(mutation) do fresh[key] = value end
	c.current[1] = fresh
	c.list:InviteGroupToParty("favorites")
	equal(#c.sent, 0, "Freshly incompatible or rebound account sends no invite: " .. next(mutation))
end
local recover = scenario({ ga(1, "PvP") })
recover.current[1] = nil
recover.list:InviteGroupToParty("favorites")
equal(#recover.sent, 0, "Missing fresh account does not replay cached eligibility")
recover.current[1] = ga(1, "UnknownRealm")
recover.list:InviteGroupToParty("favorites")
equal(table.concat(recover.sent, ","), "1", "A fresh unknown Ruleset recovers without a false block")

local names = scenario({ ga(1, "PvP") }, { grouped = true })
check(names.list:IsInviteTargetInGroup("Ada Byron"), "Complete native surname matches the grouped member")
check(not names.list:IsInviteTargetInGroup("Ada-Lovelace"), "Same first name cannot mask a different surname")
equal(names.list:GetInvitableCount("favorites"), 1, "Bulk count does not collapse two different Ada identities")
names.list:InviteGroupToParty("favorites")
equal(table.concat(names.sent, ","), "1", "Full identity match permits the distinct character")
local preferred = scenario({ ga(1, "PvP"), ga(2, "PvE") }, { preferred = 2 })
equal(preferred.friend.gameAccountInfo.gameAccountID, 2, "Saved display focus can remain an incompatible account")
equal(preferred.list:GetInvitableCount("favorites"), 1, "Saved incompatible focus does not hide an eligible login")
preferred.list:InviteGroupToParty("favorites")
equal(table.concat(preferred.sent, ","), "1", "Bulk invite never blindly follows incompatible saved focus")

local restricted = setmetatable({}, { __index = function() error("secret table indexed") end,
	__pairs = function() error("secret table iterated") end, __len = function() error("secret table measured") end })
blocked.env.issecrettable = function(value) return rawequal(value, restricted) end
equal(#blocked.list:GetInviteAccountEntries(restricted), 0, "Restricted friend container is skipped")
equal(#blocked.list:GetInviteAccountEntries({ invitableAccounts = restricted, gameAccounts = restricted,
	gameAccountInfo = restricted }), 0, "Restricted account containers are skipped")
check(not blocked.list:BuildAccountDisplay(restricted).isInvitable, "Restricted account model is disabled")
local secretAccount = ga(1, "PvP", { playerGuid = protectedAccount })
local secretState = scenario({ secretAccount })
check(not secretState.friend.canInvite, "Restricted target identity disables data-layer eligibility")
secretAccount.playerGuid = "Player-18-1"
secretState.list:UpdateFriendsList()
check(secretState.list.friendsList[1].canInvite, "Readable identity recovers on the normal friend refresh")

-- Run the actual TravelPass model-to-widget branch with painting mocked.
local rendererSource = read("BetterFriendlist_DeferredViews/FriendsListRenderer.lua")
local travelStart = assert(rendererSource:find("\t\t-- Handle TravelPass button for Battle.net friends", 1, true))
local travelEnd = assert(rendererSource:find("\t\t-- Text handled by optimized shared cache", travelStart, true))
blocked.env.SetTravelPassButtonTextures = function(button, atlas) button.atlas = atlas end
local applyTravel = assert(load("return function(button, friend)\n" .. rendererSource:sub(travelStart, travelEnd - 1)
	.. "\nend", "@production TravelPass rendering", "t", blocked.env))()
local function button()
	return { travelPassButton = { Enable = function(self) self.enabled = true end,
		Disable = function(self) self.enabled = false end, Show = function(self) self.shown = true end,
		Hide = function(self) self.shown = false end } }
end
local rulesetButton, factionButton = button(), button()
applyTravel(rulesetButton, blocked.friend); applyTravel(factionButton, faction.friend)
check(not rulesetButton.travelPassButton.enabled and rulesetButton.travelPassButton.shown,
	"Ruleset-mismatched TravelPass stays visible and disabled")
equal(rulesetButton.travelPassButton.atlas, factionButton.travelPassButton.atlas,
	"Ruleset mismatch uses the same disabled art family as faction mismatch")

-- Focus selection stays usable, while its label explains invite incompatibility.
local focus = scenario({ ga(1, "PvP"), ga(2, "PvE") })
local capturedItems
focus.BFL.OpenSimpleContextMenu = function(_, _, items) capturedItems = items end
focus.BFL.GetClientEmbeddedIcon = function() return "" end
focus.list:ShowGameAccountPicker({}, focus.friend)
local foundDetail = false
for _, item in ipairs(capturedItems) do
	if item.value == 2 then foundDetail = item.text:find(focus.list:BuildAccountDisplay(focus.current[2]).restrictionText, 1, true) ~= nil end
end
check(foundDetail, "Account focus picker includes the exact Ruleset detail")
assert(focus.BFL:LoadDeferredViews())
local rowBuilder
for index = 1, 30 do
	local name, value = debug.getupvalue(focus.list.windowRenderer.UpdateMultiAccountRow, index)
	if not name then break end
	if name == "BuildMultiAccountRowData" then rowBuilder = value end
end
local rowData = assert(rowBuilder)(focus.list, focus.friend)
equal(rowData.entries[1].restrictionText, focus.list:BuildAccountDisplay(focus.current[2]).restrictionText,
	"Multi-account row model carries the exact Ruleset detail")
local alternate = focus.current[2]
alternate.realmName, alternate.realmDisplayName, alternate.areaName = nil, nil, nil
alternate.richPresence = "Forever - Roleplay PvP - Tirisfal Glades"
local additionalDisplay = focus.list:BuildAccountDisplay(alternate)
equal(additionalDisplay.ruleset, "RP-PvP", "Account picker model receives the ruleset from the alternate account")
focus.list:ShowGameAccountPicker({}, focus.friend)
local foundAlternate = false
for _, item in ipairs(capturedItems) do
	if item.value == 2 then
		foundAlternate = item.text:find("RP-PvP", 1, true) and item.text:find("Tirisfal Glades", 1, true)
	end
end
check(foundAlternate, "Alternate focus choices display the current ruleset and zone before a roster refresh")
focus.list:UpdateFriendsList()
rowData = assert(rowBuilder)(focus.list, focus.list.friendsList[1])
equal(rowData.entries[1].ruleset, "RP-PvP", "Additional row carries its own ruleset")
equal(rowData.entries[1].zone, "Tirisfal Glades", "Additional row keeps the ruleset separate from its zone")

local retail = scenario({ ga(1, "PvE", { wowProjectID = 1, factionName = "Horde" }) },
	{ forever = false, project = 1, crossFaction = true })
check(retail.friend.canInvite, "Retail retains native cross-faction capability behavior")
equal(#retail.list:GetInviteAccountEntries(retail.friend), 1, "Retail retains its existing eligible menu list")
retail.list:InviteGroupToParty("favorites")
equal(table.concat(retail.sent, ","), "1", "Retail bulk selection remains the primary account")
equal(retail.fresh, 0, "Retail gains no Forever refresh policy")
local classic = scenario({ ga(1, "PvE", { wowProjectID = 2 }) },
	{ forever = false, project = 2, classic = true })
check(classic.friend.canInvite, "Classic same-realm native eligibility is unchanged")
do
	local target = normal("Mira#1234")
	target.isFriend, target.gameAccountInfo.wowProjectID = true, 1
	local c = setup({ target }, { modern = true })
	c.BFL.IsForever, c.env.WOW_PROJECT_ID = false, 1
	local gameInfo = target.gameAccountInfo
	c.env.C_BattleNet.GetFriendGameAccountInfo = function() return nil end
	c.list:UpdateFriendsList()
	check(not c.list.bnetFriendsByIndex[1].canInvite, "No action while the only indexed account is unavailable")
	c.env.C_BattleNet.GetFriendGameAccountInfo = function() return gameInfo end
	check(c.list:HasBNetFriendInfoChanged(1), "Recovery of the sole indexed account matters even with an unchanged focus")
	c.events.BN_FRIEND_INFO_CHANGED(1)
	local timer = assert(c.list.updateTimer or c.list.scheduledRefreshTimer)
	timer.callback()
	check(c.list.bnetFriendsByIndex[1].canInvite, "An ordinary friend update restores the button")
	check(not c.list:HasBNetFriendInfoChanged(1), "An unchanged resolved login can skip further redraws")
end

do
	local function testGroup(first, second, expected, message, member)
		local options = { forever = false, project = 1, grouped = member ~= nil }
		local c = scenario({ first, second }, options)
		c.env.GetNumGroupMembers = function() return member and 2 or 0 end
		c.env.UnitNameUnmodified = function(unit)
			if unit == "party1" and member then return member, "OtherRealm" end
		end
		c.env.UnitName = c.env.UnitNameUnmodified
		equal(c.list:GetInvitableCount("favorites"), expected and 1 or 0, message .. " count")
		c.list:InviteGroupToParty("favorites")
		equal(c.sent[1], expected, message .. " target")
		check(#c.sent <= 1, "Only one invitation per friend")
	end
	local function retailGame(id, name, realm)
		return ga(id, "PvE", { wowProjectID = 1, characterName = name, realmName = realm })
	end
	testGroup(retailGame(10, "Adara", "OtherRealm"), nil, 10, "A partial name is not a match", "Ada")
	testGroup(retailGame(10, "Ada", "AnotherRealm"), nil, 10, "A different realm is not a match", "Ada")
	testGroup(retailGame(10, "Ada", "OtherRealm"), nil, nil, "An exact group member is skipped", "Ada")
	local otherRegion = retailGame(11, "Alice", "Home")
	otherRegion.isInCurrentRegion = false
	local eligible = retailGame(22, "Bob", "Home")
	testGroup(otherRegion, eligible, 22, "Skip an incompatible focus")
	testGroup(otherRegion, nil, nil, "No compatible account")
	testGroup(ga(11, "PvE", { clientProgram = "D3" }), eligible, 22, "A different focused game does not hide WoW")
	testGroup(retailGame(11, "Alice", "Home"), eligible, 11, "Keep a compatible focus")
end

-- A queue or another party can change the native action per character without
-- changing the region, project or ruleset of either login.
do
	local first = ga(1, "PvP")
	local second = ga(2, "PvP", { characterName = "Bea Byron" })
	local c = scenario({ first, second }, { battleTag = true })
	local secondAction = "INVITE"
	c.env.GetDisplayedInviteType = function(guid)
		return guid == first.playerGuid and "REQUEST_INVITE" or secondAction
	end
	local _, unchanged = c.list:GetGroupInviteTarget(c.friend)
	equal(unchanged, 1, "Ordinary group invites keep the focused login")
	c.list.filterMode = "invitable"
	local shown, selected = c.list:GetInvitableFilterTarget(c.friend)
	check(shown and selected.gameAccountID == 2, "Only the secondary login accepts a direct invitation")
	local identity, id, guid = c.list:GetGroupInviteTarget(c.friend)
	check(identity and id == 2 and guid == second.playerGuid, "Filtered group action pins the matching ID and GUID")
	equal(c.list:GetInvitableCount("favorites"), 1, "One contact with a direct secondary login")
	c.list:InviteGroupToParty("favorites")
	equal(table.concat(c.sent, ","), "2", "Filtered group click never invites the request-only focus")
	secondAction = "SUGGEST_INVITE"
	equal(c.list:GetInvitableCount("favorites"), 0, "A cached group loses a now ineligible contact")
	c.list:InviteGroupToParty("favorites")
	equal(#c.sent, 1, "A stale group cannot dispatch a suggestion")
	secondAction = "INVITE"
	local resolve = c.BFL.FriendActions.ResolveInvitableGameAccount
	c.BFL.FriendActions.ResolveInvitableGameAccount = function(...)
		secondAction = "REQUEST_INVITE"
		return resolve(...)
	end
	c.list:InviteGroupToParty("favorites")
	equal(#c.sent, 1, "An action change during live resolution cancels dispatch")
end

-- The filter is a read-only projection of the current list, including compact
-- secondary logins. It must not reuse a result across changes to the party.
do
	local app = ga(10, "PvP", { clientProgram = "App" })
	local play = ga(11, "PvP")
	local c = scenario({ app, ga(12, "PvE"), play }, { battleTag = true })
	local registry = c.BFL:GetModule("FilterSortRegistry")
	local function matches(friend)
		return registry:EvaluateQuickFilter("invitable", friend)
	end
	local shown, selected = matches(c.friend)
	check(shown and selected and selected.gameAccountID == 11, "An eligible secondary character behind an app focus is returned")
	local mobile = scenario({ ga(15, "PvP", { clientProgram = "BSAp" }), play }, { battleTag = true })
	mobile.list.settingsCache.treatMobileAsOffline = true
	mobile.list:ApplyMobileFriendState(mobile.friend, mobile.friend.gameAccountInfo)
	local visible, secondary = mobile.BFL.FilterSortRegistry:EvaluateQuickFilter("invitable", mobile.friend)
	check(visible and secondary.gameAccountID == 11, "Mobile offline treatment preserves a playable secondary login")
	local identity, target = mobile.list:GetGroupInviteTarget(mobile.friend)
	check(identity and target == secondary.gameAccountID, "Bulk action and filter resolve the same secondary account")
	mobile.friend.canInvite = false
	check(not mobile.BFL.FilterSortRegistry:EvaluateQuickFilter("invitable", mobile.friend),
		"A disabled TravelPass row is not shown as invitable")
	mobile.friend.canInvite, mobile.friend.invitableAccounts[1].isInCurrentRegion = true, false
	check(not mobile.BFL.FilterSortRegistry:EvaluateQuickFilter("invitable", mobile.friend),
		"A stale positive canInvite value cannot bypass region restrictions")
	local wow = { type = "wow", name = "Ada Lovelace", connected = true, guid = play.playerGuid }
	local eligible, game = matches(wow)
	check(eligible and game == nil, "An online WoW friend has no Battle.net target")
	check(not matches({ type = "wow", name = wow.name, connected = true }), "Missing required WoW character identity")
	c.env.C_PartyInfo.IsGUIDInGroup = function(guid) return guid == play.playerGuid end
	check(not matches(wow) and not matches(c.friend), "Group changes affect both kinds without recycling friend rows")
	c.env.C_PartyInfo.IsGUIDInGroup = function() return false end
	check(matches(c.friend) and matches(wow), "Leaving a group restores both candidates")
	c.env.C_PartyInfo.IsPartyFull = function() return true end
	check(not matches(c.friend), "A full party cannot accept another player")
	c.env.C_PartyInfo.IsPartyFull = nil
	c.env.C_PartyInfo.CanInvite = function() return false end
	check(not matches(wow), "Only players with invite permission see candidates")
	c.env.C_PartyInfo.CanInvite = function() return true end
	for _, action in ipairs({ "SUGGEST_INVITE", "REQUEST_INVITE", protectedAccount }) do
		c.env.GetDisplayedInviteType = function() return action end
		check(not matches(wow) and not matches(c.friend), "Requests, suggestions and unreadable actions are excluded")
	end
	c.env.GetDisplayedInviteType = nil
	c.env.UnitGUID = function() return play.playerGuid end
	check(not matches(wow) and not matches(c.friend), "Never show the local player as an invite target")
	c.env.UnitGUID = nil
	for _, change in ipairs({ { connected = false }, { bflSelf = true }, { bflFriendAction = false },
		{ connected = protectedAccount }, { guid = protectedAccount }, { name = protectedAccount } }) do
		local row = copy(wow)
		for key, value in pairs(change) do row[key] = value end
		check(not matches(row), "Invalid, self and offline WoW rows cannot be invited")
	end
	check(not matches(protectedAccount), "An inaccessible friend is never inspected")
	local brokerRow = { type = "bnet", connected = true, gameAccountInfo = app }
	check(not matches(brokerRow), "An app alone is not playable")
	brokerRow.gameAccounts = { app, play }
	shown, selected = matches(brokerRow)
	check(shown and selected == play, "Supplementing a broker row re-evaluates the same object")
	for _, change in ipairs({ { isOnline = false }, { isInCurrentRegion = false }, { wowProjectID = 1 },
		{ hasRealmInfo = false }, { factionName = "Horde" }, { classID = 14 }, { gameAccountID = 0 },
		{ hasCompatibleRuleSetForParty = false }, { hasCompatibleRuleSetForParty = protectedAccount },
		{ playerGuid = protectedAccount }, { isInCurrentRegion = protectedAccount }, { characterName = protectedAccount } }) do
		brokerRow.gameAccounts[2] = ga(11, "PvP", change)
		check(not matches(brokerRow), "An unavailable secondary game account cannot qualify: " .. next(change))
	end
	brokerRow.gameAccounts[2] = ga(11, "PvE", { hasCompatibleRuleSetForParty = true })
	check(matches(brokerRow), "The native flag overrides the older Forever realm fallback")
	brokerRow.gameAccounts[2].playerGuid = nil
	check(not matches(brokerRow), "Forever cannot invite an unidentified character")
	brokerRow.gameAccounts = protectedAccount
	check(not matches(brokerRow), "An inaccessible login list cannot be iterated")
	c.list.filterMode, c.list.lastBuildSignature = "invitable", "previous"
	c.setShown(false)
	c.events.GROUP_ROSTER_UPDATE()
	check(not c.list.lastBuildSignature, "A party change invalidates display reuse with an unchanged roster")
	for _, event in ipairs({ "PARTY_LEADER_CHANGED", "SOCIAL_QUEUE_UPDATE", "LFG_UPDATE",
		"LFG_LIST_APPLICATION_STATUS_UPDATED", "UPDATE_BATTLEFIELD_STATUS" }) do
		c.list.filterMode, c.list.lastBuildSignature = "invitable", "previous"
		c.events[event]()
		check(not c.list.lastBuildSignature, event .. " invalidates the displayed invite action")
		c.list.filterMode, c.list.lastBuildSignature = "online", "previous"
		c.events[event]()
		equal(c.list.lastBuildSignature, "previous", event .. " preserves other filters' display cache")
	end
	equal(#c.sent, 0, "Filtering never invites anyone")
	equal(c.fresh, 0, "Filtering never performs a live invite lookup")

	local retail = scenario({ ga(2, "PvE", { wowProjectID = 1, realmName = "Home", characterName = "Alex" }) },
		{ forever = false, project = 1, battleTag = true })
	local retailRegistry = retail.BFL:GetModule("FilterSortRegistry")
	check(retailRegistry:EvaluateQuickFilter("invitable", retail.friend), "Retail supports inviting a WoW character")
	local withoutGUID = ga(23, "PvE", { wowProjectID = 1, realmName = "Home", characterName = "Bea" })
	withoutGUID.playerGuid = nil
	local retailRow = { type = "bnet", connected = true, gameAccountInfo = withoutGUID }
	check(not retailRegistry:EvaluateQuickFilter("invitable", retailRow), "A focused login alone cannot prove uniqueness")
	retailRow.gameAccounts = { withoutGUID }
	check(retailRegistry:EvaluateQuickFilter("invitable", retailRow), "Retail supports a single eligible login without GUID")
	retailRow.gameAccounts[2] = copy(withoutGUID)
	retailRow.gameAccounts[2].gameAccountID = 24
	check(not retailRegistry:EvaluateQuickFilter("invitable", retailRow), "Retail cannot choose between two GUID-less logins")
	retailRow.gameAccounts[2].playerGuid = "Player-1-Bea"
	local accepted, pinned = retailRegistry:EvaluateQuickFilter("invitable", retailRow)
	check(accepted and pinned == retailRow.gameAccounts[2], "A verified character takes priority over an ambiguous login")
	retail.env.UnitNameUnmodified = function(unit) if unit == "player" then return "Alex", "Home" end end
	check(not retailRegistry:EvaluateQuickFilter("invitable", retail.friend), "Self detection also works by full name")
end

do
	local other = ga(1, "PvE", { wowProjectID = 1, factionName = "Horde", realmName = "Home", characterName = "Bea" })
	local c = scenario({ other }, { forever = false, project = 1, battleTag = true, crossFaction = true })
	local active = false
	c.env.C_QuestSession.Exists = function() return active end
	local function change(entering, first, second)
		active = entering
		c.events[first]()
		local timer = assert(c.list.scheduledRefreshTimer, "Quest sessions refresh the collected roster")
		c.events[second]()
		equal(c.list.scheduledRefreshTimer, timer, "Quest events coalesce")
		check(not c.list.scheduledRefreshRenderOnly, "Quest sessions must rebuild the account restrictions")
		timer.callback()
		equal(c.list.friendsList[1].canInvite, not entering, "Cross-faction account eligibility follows quest sessions")
	end
	c.events.QUEST_SESSION_CREATED()
	check(not c.list.scheduledRefreshTimer, "An unrelated filter ignores quest-session updates")
	c.list.filterMode = "invitable"
	change(true, "QUEST_SESSION_CREATED", "QUEST_SESSION_JOINED")
	change(false, "QUEST_SESSION_LEFT", "QUEST_SESSION_DESTROYED")
end

-- Multi-selection is a direct invite to the current group, never a request,
-- suggestion, account picker or automatic conversion to a raid.
do
	local function count(c, rows, preview)
		rows = rows or { c.friend }
		local amount, plan = c.list:InviteSelectedFriends(rows, true)
		if preview then return amount, plan end
		return c.list:InviteSelectedFriends(rows, false, plan)
	end
	local function character(c, name, guid)
		local record = { name = name, guid = guid, connected = true }
		c.characters = c.characters or {}
		c.characters[name] = record
		c.env.C_FriendList.GetFriendInfo = function(who) return c.characters[who] end
		c.env.C_PartyInfo.InviteUnit = function(who) c.sent[#c.sent + 1] = who end
		return { type = "wow", uid = "wow_" .. name, name = name, guid = guid, connected = true }
	end
	local c = scenario({ ga(40, "PvP") })
	local rows = { c.friend, c.friend, character(c, "Ada Lovelace", "Player-18-40") }
	equal(count(c, rows, true), 1, "Duplicate rows and the same WoW character count once")
	equal(#c.sent, 0, "Opening a selection menu sends nothing")
	equal(count(c, rows), 1, "One Title invitation for a repeated friend")
	equal(table.concat(c.sent, ","), "40", "Title selection uses the game account")
	c.env.C_PartyInfo.CanInvite = function() return false end
	equal(count(c, rows, true), 0, "No invite permission")
	equal(count(c, rows), 0, "No dispatch after permission loss")
	c.env.C_PartyInfo.CanInvite = function() return true end
	c.env.C_PartyInfo.IsPartyFull = function() return true end
	equal(count(c, rows), 0, "Party full, including pending invitations")
	c.env.C_PartyInfo.IsPartyFull = nil
	for _, action in ipairs({ "REQUEST_INVITE", "SUGGEST_INVITE", protectedAccount }) do
		c.env.GetDisplayedInviteType = function() return action end
		equal(count(c, rows), 0, "A selection never requests or suggests membership")
	end
	c.env.GetDisplayedInviteType = nil
	c.env.InCombatLockdown = function() return true end
	equal(count(c, rows), 0, "Combat blocks the batch")
	equal(#c.sent, 1, "No unexpected actions while invitations are restricted")

	local ambiguous = scenario({ ga(11, "PvP"), ga(12, "PvP", { characterName = "Ada Byron" }) }, { battleTag = true })
	equal(count(ambiguous, nil, true), 0, "Two eligible characters need an explicit choice")
	equal(count(ambiguous), 0, "No implicit account choice for selection")
	equal(#ambiguous.sent, 0, "Ambiguous contact is skipped")
	local wrongTitle = scenario({ ga(21, "PvE"), ga(22, "PvP", { characterName = "Ada Byron" }) })
	equal(count(wrongTitle), 0, "A Title friend does not authorize another character")
	local secondary = scenario({ ga(21, "PvE"), ga(22, "PvP") }, { battleTag = true })
	equal(count(secondary, nil, true), 1, "The sole compatible account counts")
	equal(count(secondary), 1, "A single eligible secondary works")
	equal(secondary.sent[1], 22, "Only the compatible login receives an invitation")
	secondary.current[22] = ga(22, "PvE")
	equal(count(secondary), 0, "Ruleset changes are applied at click time")

	local settings = { forever = false, project = 1, playerRealm = "Home", crossFaction = true, battleTag = true }
	local login = ga(51, "PvE", { wowProjectID = 1, characterName = "Ada", realmName = "Home", factionName = "Horde" })
	local cross = scenario({ login }, settings)
	equal(count(cross, nil, true), 1, "Retail accepts permitted cross-faction targets")
	settings.crossFaction = false
	equal(count(cross), 0, "Changed cross-faction eligibility is rechecked")
	settings.crossFaction = true
	login.isOnline = false
	equal(count(cross), 0, "An offline login is excluded")
	login.isOnline = true
	equal(count(cross), 1, "Usable cross-faction target recovers")
	local record = ga(58, "PvE", { wowProjectID = 1, characterName = "Ada", realmName = "Home" })
	local compact = scenario({ record }, settings)
	compact.list:ReleaseIdleRosterProjection()
	local background = compact.list:GetFriendsForBackground()
	check(compact.list:IsCompactGameAccount(background[1].invitableAccounts[1]), "Selection accepts compact game records")
	equal(count(compact, background, true), 1, "Compact BattleTag projection resolves the selected player")
	record.hasCompatibleRuleSetForParty = false
	equal(count(compact, background), 0, "A fresh native ruleset block supersedes a compact eligible account")
	record.hasCompatibleRuleSetForParty = true
	equal(count(compact, background), 1, "Fresh native ruleset compatibility recovers")
	equal(compact.sent[1], 58, "The compact projection authorizes only the live account")
	local legacy = scenario({ ga(52, "PvE", { wowProjectID = 2, characterName = "Ada", realmName = "Home" }) },
		{ forever = false, project = 2, classic = true, playerRealm = "Home", battleTag = true })
	legacy.env.CanGroupInvite = function() return false end
	equal(count(legacy), 0, "Classic permission denial is honored")
	legacy.env.CanGroupInvite = function() return true end
	equal(count(legacy), 1, "A permitted Classic invitation uses the current game account")
	equal(legacy.sent[1], 52, "Classic uses the verified game account ID")

	-- A roster refresh can replace both invite targets without changing either selected contact.
	local games = { ga(51, "PvE", { wowProjectID = 1, characterName = "Ada", realmName = "Home" }) }
	local refreshed = scenario(games, settings)
	local sam = character(refreshed, "Sam-Home", "Player-1-Sam")
	sam.connected, refreshed.characters[sam.name].connected = false, false
	local amount, plan = count(refreshed, { refreshed.friend, sam }, true)
	equal(amount, 1, "Only the online character is offered when the menu opens")
	games[1] = ga(77, "PvE", { wowProjectID = 1, characterName = "Other", realmName = "Home" })
	refreshed.current[77], refreshed.accounts[1].gameAccountInfo = games[1], games[1]
	refreshed.list:UpdateFriendsList()
	sam.connected, refreshed.characters[sam.name].connected = true, true
	local now = { refreshed.list.friendsList[1], sam }
	equal(count(refreshed, now, true), 2, "A fresh menu can offer both new targets")
	equal(refreshed.list:InviteSelectedFriends(now, false, plan), 0, "Neither replacement nor newly online friend inherits the old invitation")
	equal(refreshed.list:InviteSelectedFriends(now, false), 0, "Dispatch requires a menu preview")
	equal(#refreshed.sent, 0, "No unpreviewed invite reaches the API")

	local changes = scenario({ ga(53, "PvE", { wowProjectID = 1, characterName = "Ada", realmName = "Home" }) }, settings)
	local group = { changes.friend, character(changes, "Sam-Home", "Player-1-Sam") }
	changes.env.C_BattleNet.InviteFriend = function(id)
		changes.sent[#changes.sent + 1] = id
		changes.characters["Sam-Home"].connected = false
	end
	equal(count(changes, group, true), 2, "Two currently eligible contacts")
	equal(count(changes, group), 1, "A second contact who went offline during dispatch is skipped")
	equal(#changes.sent, 1, "The stale character never reaches the API")

	local party = scenario({ ga(30, "PvP", { wowProjectID = 1 }) }, settings)
	local names = { "Ada-Home", "Ada-OtherRealm", "Adara-Home", "Ben-Home", "Cy-Home", "Dee-Home" }
	local players = {}
	for i, name in ipairs(names) do players[i] = character(party, name, "Player-1-" .. i) end
	party.env.C_PartyInfo.ConvertToRaid = function() error("Unexpected conversion") end
	local _, fullPlan = count(party, players, true)
	party.env.GetNumGroupMembers = function() return 4 end
	party.env.UnitIsGroupLeader = function() return true end
	local reordered = { players[6], players[5], players[4], players[3], players[2], copy(players[1]) }
	equal(party.list:InviteSelectedFriends(reordered, false, fullPlan), 1, "A smaller party budget applies to the original order")
	equal(party.sent[1], "Ada-Home", "A rebuilt row keeps its invitation when the selection reorders")
	local _, singlePlan = count(party, players, true)
	party.env.GetNumGroupMembers = function() return 0 end
	reordered[6].uid = "wow_Replaced-Home"
	equal(party.list:InviteSelectedFriends(reordered, false, singlePlan), 0, "Changed UID and newly free slots cannot add targets")
	equal(#party.sent, 1, "No other contact moves up into the original slot")
	party.sent = {}
	equal(count(party, players, true), 4, "Solo players have four free slots")
	equal(count(party, players), 4, "No automatic raid conversion")
	equal(table.concat(party.sent, ","), "Ada-Home,Ada-OtherRealm,Adara-Home,Ben-Home", "Exact identities in selection order")
	party.env.GetNumGroupMembers = function() return 4 end
	party.env.UnitIsGroupLeader = function() return false end
	party.env.UnitIsGroupAssistant = function() return false end
	equal(count(party, players), 0, "Group members without permission cannot invite")
	party.env.UnitIsGroupAssistant = function() return true end
	party.env.UnitNameUnmodified = function(unit) if unit == "party1" then return "Ada", "Home" end end
	party.characters["Ada-OtherRealm"].connected = false
	party.characters["Adara-Home"].guid = "Replaced"
	equal(count(party, players, true), 1, "Only one party slot remains")
	equal(count(party, players), 1, "Grouped, offline and rebound friends are skipped")
	equal(party.sent[5], "Ben-Home", "First available verified character receives the invitation")
	party.env.IsInRaid = function() return true end
	party.env.GetNumGroupMembers = function() return 39 end
	equal(count(party, players, true), 1, "Raid capacity uses the raid limit")
	party.env.GetNumGroupMembers = function() return 40 end
	equal(count(party, players), 0, "A full raid cannot invite")
	party.env.GetNumGroupMembers = function() return protectedAccount end
	equal(count(party, players), 0, "Restricted counts cannot authorize invitations")
end

local classicForeign = scenario({ ga(1, "PvP", { wowProjectID = 2, realmID = 200 }) },
	{ forever = false, project = 2, classic = true })
check(not classicForeign.friend.canInvite and classicForeign.friend.inviteRestriction == 3,
	"Classic native cross-realm restriction remains unchanged")
io.write("[OK] Ruleset invite list: " .. assertions .. " checks (production module; mocked APIs/widgets)\n")
]=]
arg = { repo }
assert(load(fixture:sub(1, boundary - 1) .. cases, "@Ruleset invite list production smoke"))()
