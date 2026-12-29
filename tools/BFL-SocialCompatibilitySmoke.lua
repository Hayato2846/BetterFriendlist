-- Run with Lua 5.4: lua tools/BFL-SocialCompatibilitySmoke.lua <repo>
-- Exercises production helpers and real menu/name paths without a WoW client.
-- Secret-value sentinels test our guards, not Blizzard's secure execution model.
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

local BFL = { L = {}, modules = {} }
function BFL:RegisterModule(name, module) self.modules[name] = module; return module end
function BFL:GetModule(name) return self.modules[name] end
local env = setmetatable({ BFL = BFL, SlashCmdList = {}, FULL_PLAYER_NAME = "%s-%s" }, { __index = _G })
local function execute(source, name)
	return assert(load(source, "@" .. name, "t", env))("BetterFriendlist", BFL)
end
execute(read("Utils/ClassicCompat.lua"), "Utils/ClassicCompat.lua")
execute(read("Utils/ClassUtils.lua"), "Utils/ClassUtils.lua")
env.WhoFrame = {}
execute(between(read("Modules/WhoFrame.lua"), "function WhoFrame:GetWhoClassFilters()", "function WhoFrame:GetWhoRaceFilters()"), "WHO class filters")
BFL.modules.WhoFrame = env.WhoFrame
local suite = execute(read("BetterFriendlist_DevTools/Modules/TestSuite.lua"), "BetterFriendlist_DevTools/Modules/TestSuite.lua")
local tests = {}
function suite:RegisterTest(_, name, test) tests[name] = test end
suite:RegisterForeverSocialCompatibilityTests()
local assertions = 0
local V = {}
function V:Assert(value, message)
	assertions = assertions + 1
	assert(value, message)
end
do
	local owner = {
		RegisterEvent = function() return false end,
		IsEventRegistered = function(_, event) return event == "PLAYER_REGEN_ENABLED" or event == "ADDON_LOADED" end,
	}
	V:Assert(BFL.Compat.RegisterEvent(owner, "PLAYER_REGEN_ENABLED"), "combat unlock already bound on core")
	V:Assert(BFL.Compat.RegisterEvent(owner, "ADDON_LOADED"), "late addon notifications already bound")
	V:Assert(not BFL.Compat.RegisterEvent(owner, "GROUP_ROSTER_UPDATE"), "unbound event remains unavailable")
	owner.IsEventRegistered = function() error("restricted") end
	V:Assert(not BFL.Compat.RegisterEvent(owner, "ADDON_LOADED"), "restricted ownership fails closed")
	owner.IsEventRegistered = nil
	V:Assert(not BFL.Compat.RegisterEvent(owner, "ADDON_LOADED"), "cannot infer ownership on older clients")
	owner.RegisterEvent = function() end
	V:Assert(BFL.Compat.RegisterEvent(owner, "ADDON_LOADED"), "older void return remains supported")
end
function V:AssertEqual(actual, expected, message)
	self:Assert(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
for _, name in ipairs({ "Forever_TitleBlockMetadataContracts", "Forever_WhoClassIDEnumeration",
	"Forever_RegionalDisplayNames", "Forever_SecretFrameStrata" }) do
	tests[name].action(V)
end

-- Execute the account-picker display builder, not a duplicated formatter.
env.FriendsList = {}
env.GetAccountClassFile = function() return "MAGE" end
env.RAID_CLASS_COLORS = { MAGE = { r = 0, g = 1, b = 1, colorStr = "ff00ffff", WrapTextInColorCode = function(_, name) return "|cff00ffff" .. name .. "|r" end } }
env.INVITE_RESTRICTION_NONE = 0
execute(between(read("Modules/FriendsList.lua"), "function FriendsList:IsReadableInviteRecord(", "local function GetInviteRestrictionTextSafe("), "account display and readability guards")
local account = { characterName = "Ada-Lovelace", realmName = "Realm", playerGuid = "Player-200-1",
	gameAccountID = 99, wowProjectID = 18, bflIsInvitable = true }
env.RegionalUniqueNamesEnabled = function() return true end
local display = env.FriendsList:BuildAccountDisplay(account)
V:AssertEqual(display.text, "|cff00ffffAda-Lovelace|r", "Regional picker retains class color and surname")
V:AssertEqual(display.realmName, "Realm", "Picker metadata retains the realm")
V:AssertEqual(display.playerGuid, account.playerGuid, "Display formatting never rewrites GUIDs")
V:AssertEqual(display.gameAccountID, 99, "Display formatting never rewrites account IDs")
V:Assert(display.raw == account and display.isInvitable, "Raw account and invitation capability are retained")
env.RegionalUniqueNamesEnabled = function() return false end
account.characterName = "Ada"
account.wowProjectID = 1
V:AssertEqual(env.FriendsList:BuildAccountDisplay(account).text, "|cff00ffffAda|r - Realm", "Traditional picker keeps realm label")

-- Load the complete QuickJoin module with mocked read-only APIs.
env.GetTime = function() return 0 end
BFL.IsSocialQueueSupported = function() return false end
BFL.IsWoWFriend = function() return false end
env.IsGuildMember = function() return false end
env.C_BattleNet = { GetAccountInfoByGUID = function() return nil end }
env.C_NameUtil = { ReplaceSurnameSeparatorWithLinkSeparator = function(name) return name:gsub("-", "~") end }
local playerName, playerRealm = "Ada-Lovelace", "Realm"
env.GetPlayerInfoByGUID = function() return nil, nil, nil, nil, nil, playerName, playerRealm, 60 end
local linkName, linkDisplay
env.GetPlayerLink = function(name, label) linkName, linkDisplay = name, label; return "link:" .. name end
execute(read("Modules/QuickJoin.lua"), "Modules/QuickJoin.lua")
local quickJoin = BFL.modules.QuickJoin
local shown = false
local secretResult = {}
function BFL:IsSecret(value) return value == secretResult end
env.BetterFriendsFrame = { IsShown = function() return shown end }
env.wipe = function(values) for key in pairs(values) do values[key] = nil end end
quickJoin.groupCache = setmetatable({
	lfg = { info = { lfgListID = 123 } },
	other = { info = {} },
}, { __pairs = function(cache)
	V:Assert(shown, "Hidden Quick Join events never traverse cached groups")
	return next, cache, nil
end })
for resultID = 1, 200 do quickJoin:OnLFGListSearchResultUpdated(resultID) end
V:Assert(quickJoin.groupCache.lfg, "Hidden events leave cache work queued")
shown = true
quickJoin:OnLFGListSearchResultUpdated(secretResult)
quickJoin:Update(true)
V:AssertEqual(quickJoin.groupCache.lfg, nil, "The next visible update clears stale LFG results")
V:Assert(quickJoin.groupCache.other, "Other activity caches stay valid")
env.BetterFriendsFrame = nil
env.RegionalUniqueNamesEnabled = function() return true end
local name, _, _, link = env.BetterFriendlist_GetRelationshipInfo("Player-200-1")
V:AssertEqual(name, "Ada-Lovelace", "Regional QuickJoin name has no appended realm")
V:AssertEqual(linkName, "Ada~Lovelace", "Regional QuickJoin link converts only the surname separator")
V:AssertEqual(linkDisplay, "Ada-Lovelace", "Regional QuickJoin link keeps the visible surname")
V:AssertEqual(link, "link:Ada~Lovelace", "Regional QuickJoin retains a usable player link")
quickJoin.relationshipCache = {}
env.RegionalUniqueNamesEnabled = function() return false end
playerName = "Ada"
name = env.BetterFriendlist_GetRelationshipInfo("Player-200-1")
V:AssertEqual(name, "Ada-Realm", "Traditional QuickJoin name includes the realm")
V:AssertEqual(linkName, "Ada-Realm", "Traditional QuickJoin link keeps the realm separator")
quickJoin.relationshipCache = {}
playerName, playerRealm = nil, nil
name, _, _, link = env.BetterFriendlist_GetRelationshipInfo("Player-200-1")
V:AssertEqual(name, "", "Unresolved players have no invented name")
V:AssertEqual(link, nil, "Unresolved players do not generate malformed links")

-- A Quick Join notification can select a group while its old card shows a different group.
do
	execute(read("BetterFriendlist_SocialViews/QuickJoinRenderer.lua"), "QuickJoinRenderer")
	BFL.modules.FriendsUI = {}
	assert(load(read("BetterFriendlist_SocialViews/QuickJoinWindow.lua"), "@QuickJoinWindow", "t", env))("BetterFriendlist_SocialViews", { BFL = BFL })
	local clickToast, dialogGUID, scrollLater
	local function noop() end
	local function card()
		return {
			SetScript = function(self, name, handler) self[name] = handler end,
			Selected = {
				Show = function(self) self.shown = true end,
				Hide = function(self) self.shown = false end,
				SetShown = function(self, value) self.shown = value end,
			},
		}
	end
	local groups = { A = { guid = "A", groupInfo = {} }, B = { guid = "B", groupInfo = {} } }
	local old, current = card(), card()
	local view = setmetatable({
		selectedButtons = {},
		GetGroupInfo = function(_, guid) return groups[guid].groupInfo end,
		retailScrollBox = {
			ScrollToElementDataByPredicate = function(_, predicate)
				V:Assert(predicate(groups.A) and not predicate(groups.B), "Scroll to the group from the notification")
			end,
		},
	}, { __index = quickJoin })
	env.QuickJoinToastMixin = { OnClick = noop }
	env.hooksecurefunc = function(_, _, callback) clickToast = callback end
	env.C_Timer = { After = function(_, callback) scrollLater = callback end }
	env.SOUNDKIT, env.PlaySound = {}, noop
	env.IsInGroup, env.InCombatLockdown = noop, noop
	env.QuickJoinRoleSelectionFrame = { ShowForGroup = function(_, guid) dialogGUID = guid end }
	V:Assert(view:InstallToastSelectionBridge(), "Quick Join notification hook installed")
	view:OnScrollBoxInitialize(old, groups.A)
	view:OnScrollBoxInitialize(old, groups.B)
	clickToast({ displayedToast = { guid = secretResult } })
	clickToast({ displayedToast = secretResult })
	V:Assert(not view.selectedGUID and not scrollLater, "Restricted notifications leave the selection untouched")
	clickToast({ displayedToast = { guid = "A" } })
	V:Assert(not old.Selected.shown, "A notification must not highlight a recycled card for another group")
	V:Assert(view.selectedButtons.A == nil, "The old group no longer owns the recycled card")
	scrollLater()
	view:OnScrollBoxInitialize(current, groups.A)
	V:Assert(current.Selected.shown and not old.Selected.shown, "Only the returning group is selected")
	view:JoinQueue()
	V:AssertEqual(dialogGUID, "A", "Role selection targets the group from the notification")
	view:SelectGroup("B")
	V:Assert(old.Selected.shown and not current.Selected.shown, "Changing group clears only the previous selection")
	-- During a reorder a replacement card can be bound before the old card is recycled.
	view:OnScrollBoxInitialize(current, groups.B)
	view:OnScrollBoxInitialize(old, groups.A)
	view:SelectGroup("A")
	V:Assert(old.Selected.shown and not current.Selected.shown, "Reusing the old card preserves the replacement binding")
	view.selectedButtons.B = old
	view:UpdateButtonSelection("B", false)
	V:Assert(old.Selected.shown, "Stale mappings cannot clear a different group's selection")
	view:SelectGroup(nil)
	old.entry.guid = "B"
	view:UpdateButtonSelection("A", true)
	V:Assert(not old.Selected.shown, "A recycled record cannot reselect its former card")
	old.entry.guid = "A"
	view:OnScrollBoxInitialize(old, groups.A)
	view:OnScrollBoxInitialize(old, nil)
	V:Assert(not old.Selected.shown and not view.selectedButtons.A and not old.guid, "Empty cards lose stale bindings")
end

-- Forever's second name part is a surname. Traditional rosters still split a realm.
do
	execute(read("Modules/GuildRosterData.lua"), "GuildRosterData")
	execute(read("Modules/GuildActions.lua"), "GuildActions")
	local roster, actions = BFL.modules.GuildRosterData, BFL.modules.GuildActions
	local filter = assert(load("local BFL = ...\n"
		.. between(read("BetterFriendlist_Interactions/Modules/GuildBrokerTooltip.lua"),
			"local function FilterMembers(", "local function GroupMembers(")
		.. "return FilterMembers", "@GuildBrokerTooltip.lua", "t", env))(BFL)
	local regional = false
	env.RegionalUniqueNamesEnabled = function() return regional end
	env.IsInGuild = function() return true end
	env.GetNumGuildMembers = function() return 2, 2 end
	env.GetNormalizedRealmName = function() return "Home" end
	env.UnitName = function() return "Ada" end
	env.UnitFullName = function() return "Ada", "Home" end
	env.UnitNameUnmodified = function() return "Ada", regional and "Lovelace" or "Home" end
	env.strsplit = function(_, name) return name:match("^(.-)%-(.+)$") end
	BFL.GuildRoster = function() end
	BFL.GetGuildRosterInfo = function(index)
		if index == 1 then return regional and "Ada-Lovelace" or "Ada-Home" end
		return "Ada-Other"
	end
	for _, mode in ipairs({ false, true }) do
		regional = mode
		local members = roster:CollectRoster()
		V:AssertEqual(members[1].name, regional and "Ada-Lovelace" or "Ada", "Roster preserves regional names")
		V:AssertEqual(members[1].realm, regional and "" or "Home", "Surname is never a realm")
		V:Assert(actions:IsSelf(members[1]) and not actions:IsSelf(members[2]), "Guild actions identify only the current player")
		local others = filter(members, "all", true)
		V:Assert(#others == 1 and others[1] == members[2], "Exclude self retains other players with the same first name")
	end
	regional = false
	env.IsInGuild, env.GetNumGuildMembers, env.GetNormalizedRealmName = nil, nil, nil
	env.UnitName, env.UnitFullName, env.UnitNameUnmodified, env.strsplit = nil, nil, nil, nil
	BFL.GuildRoster, BFL.GetGuildRosterInfo = nil, nil
end

-- Exercise the actual context menu through opening, clicking and confirming.
execute(read("Utils/FriendNotes.lua"), "Utils/FriendNotes.lua")
execute(read("Utils/FriendActions.lua"), "Utils/FriendActions.lua")
local currentAccount, failLookup, popupTarget
local blocks, popups = {}, 0
env.Enum = { BattleNetFriendLevel = { Title = 1 } }
env.C_BattleNet = {
	GetAccountInfoByID = function() if failLookup then error("unavailable") end; return currentAccount end,
	SetBlocked = function(id, blocked) blocks[#blocks + 1] = { id = id, blocked = blocked } end,
}
env.BFL_GetBNetAccountInfo = function() return currentAccount end
env.BFL_GetContextDisplayName = function() return "Friend" end
env.StaticPopupDialogs = {}
env.StaticPopup_Show = function(_, _, _, data) popups = popups + 1; popupTarget = data end
local addBlock = execute(between(read("BetterFriendlist_Interactions/Modules/NativeMenuActions.lua"), "local function BFL_AddIgnoreOrBlockButton(", "local function BFL_AddDeleteCommunityMessageButton(") .. "\nreturn BFL_AddIgnoreOrBlockButton", "context block button")
local function menu()
	local root = { buttons = {} }
	function root:CreateButton(text, callback) self.buttons[#self.buttons + 1] = { text = text, callback = callback } end
	addBlock(root, { bnetIDAccount = 42,
		bflFriendAction = BFL.FriendActions.Capture({ type = "bnet", bnetAccountID = 42, battleTag = "First#1234" }),
	}, true)
	return root
end
currentAccount = { bnetAccountID = 42, friendLevel = 1, battleTag = "First#1234", isFriend = true }
V:AssertEqual(#menu().buttons, 0, "Title friends have no Block entry")
currentAccount.friendLevel = nil
V:AssertEqual(#menu().buttons, 0, "Missing modern levels have no Block entry")
currentAccount.friendLevel = 2
local root = menu()
V:AssertEqual(#root.buttons, 1, "Normal friends retain the Block entry")
currentAccount.friendLevel = 1
root.buttons[1].callback()
V:AssertEqual(popups, 0, "Changing to Title while a menu is open prevents the confirmation")
currentAccount.friendLevel = 2
root.buttons[1].callback()
V:AssertEqual(popups, 1, "Eligible friends show the confirmation")
currentAccount.friendLevel = 1
local acceptBlock = env.StaticPopupDialogs.BFL_CONFIRM_BLOCK_BNET_FRIEND.OnAccept
V:Assert(popupTarget and popupTarget.tag == "First#1234", "Popup owns the displayed identity")
acceptBlock(nil, popupTarget)
V:AssertEqual(#blocks, 0, "Changing to Title while confirmation is open prevents SetBlocked")
currentAccount.friendLevel = 2
currentAccount.battleTag = "Other#5678"
acceptBlock(nil, popupTarget)
root.buttons[1].callback()
V:AssertEqual(popups, 1, "Stale menu cannot prompt for a replacement")
local originalAccount = currentAccount
currentAccount = setmetatable({}, { __index = function() error("restricted field read") end })
env.issecrettable = function(t) return rawequal(t, currentAccount) end
V:Assert(not BFL.CanBlockBNetAccount(currentAccount), "Restricted account rejected before index")
acceptBlock(nil, popupTarget)
env.issecrettable = nil
currentAccount = nil
acceptBlock(nil, popupTarget)
currentAccount = originalAccount
currentAccount.battleTag = "First#1234"
acceptBlock(nil, nil)
V:AssertEqual(#blocks, 0, "Replaced, restricted, missing and unbound targets cannot be blocked")
acceptBlock(nil, popupTarget)
V:AssertEqual(blocks[1].id, 42, "Eligible confirmation blocks the intended account")
V:Assert(blocks[1].blocked, "Eligible confirmation requests a block")
currentAccount = nil
V:AssertEqual(#menu().buttons, 0, "Disappeared accounts fail closed")
failLookup = true
V:AssertEqual(#menu().buttons, 0, "Lookup errors fail closed")
failLookup = false
env.C_BattleNet.GetAccountInfoByID = nil
env.Enum = {}
currentAccount = { bnetAccountID = 42, battleTag = "First#1234", isFriend = true }
env.BNGetNumFriends = function() return 1 end
env.BNGetFriendIndex = function() return 1 end
env.C_BattleNet.GetFriendAccountInfo = function() return currentAccount end
V:AssertEqual(#menu().buttons, 1, "Legacy account without friend level remains supported")
currentAccount.battleTag = "Other#5678"
acceptBlock(nil, popupTarget)
V:AssertEqual(#blocks, 1, "Legacy lookup revalidates the full BattleTag")
env.BNGetNumFriends, env.BNGetFriendIndex, env.C_BattleNet.GetFriendAccountInfo = nil, nil, nil

-- Request menus must use fresh request metadata, not a cached row level.
env.Enum = { BattleNetFriendLevel = { Title = 1 } }
local currentInvite = { inviteID = 42, friendLevel = 2 }
env.C_BattleNet.GetFriendInviteInfo = function() return currentInvite end
env.FriendsUI = {}
execute(between(read("Modules/FriendsUI.lua"), "function FriendsUI:RemoveMockInvite(", "function FriendsUI:GetContactChrome("), "request decline menus")
local requestItems
BFL.OpenSimpleContextMenu = function(_, _, items) requestItems = items end
local requestButton = { inviteID = 42, inviteIndex = 1, friendLevel = 2 }
env.FriendsUI:OpenRequestDeclineMenu(requestButton)
V:AssertEqual(#requestItems, 3, "Eligible request exposes Block Invites")
local blockRequest = requestItems[3].func
local previousBlocks = #blocks
currentInvite.friendLevel = 1
blockRequest()
V:AssertEqual(#blocks, previousBlocks, "Open request menu rechecks a changed Title level")
env.FriendsUI:OpenRequestDeclineMenu(requestButton)
V:AssertEqual(#requestItems, 2, "Fresh Title metadata overrides cached eligible row metadata")
currentInvite.friendLevel = nil
env.FriendsUI:OpenRequestDeclineMenu(requestButton)
V:AssertEqual(#requestItems, 2, "Missing modern request metadata cannot expose Block Invites")
currentInvite.friendLevel, currentInvite.inviteID = 2, 43
blockRequest()
V:AssertEqual(#blocks, previousBlocks, "Recycled request index cannot block a different sender")
env.FriendsUI:OpenRequestDeclineMenu(requestButton)
V:AssertEqual(#requestItems, 2, "Recycled request index cannot expose a block action")
currentInvite.inviteID = 42
blockRequest()
V:AssertEqual(blocks[#blocks].id, 42, "Eligible request blocks the intended sender")
currentInvite = nil
env.FriendsUI:OpenRequestDeclineMenu(requestButton)
V:AssertEqual(#requestItems, 2, "Disappeared requests cannot expose a block action")

-- The modern native-style dropdown also keeps the row's original sender ID.
local generateMenu
local dropdown = { inviteID = 42, inviteIndex = 1, friendLevel = 2 }
function dropdown:SetupMenu(generator) generateMenu = generator end
env.FriendsUI:SetupRequestDeclineButton(dropdown)
local function requestMenu()
	local root = { buttons = {} }
	function root:CreateButton(text, callback)
		local button = { text = text, callback = callback }
		self.buttons[#self.buttons + 1] = button
		return button
	end
	generateMenu(dropdown, root)
	return root
end
currentInvite = { inviteID = 43, friendLevel = 2 }
V:AssertEqual(#requestMenu().buttons, 2, "Native-style dropdown rejects a recycled sender ID")
currentInvite.inviteID, currentInvite.friendLevel = 42, 1
V:AssertEqual(#requestMenu().buttons, 2, "Native-style dropdown ignores cached normal row levels")
currentInvite = nil
V:AssertEqual(#requestMenu().buttons, 2, "Native-style dropdown rejects disappeared requests")
currentInvite = { inviteID = 42, friendLevel = 2, accountName = "Friend" }
root = requestMenu()
V:AssertEqual(#root.buttons, 3, "Native-style dropdown retains eligible Block Invites")
local previousPopups = popups
currentInvite.friendLevel = 1
root.buttons[3].callback()
V:AssertEqual(popups, previousPopups, "Native-style dropdown rechecks permission before confirming")
currentInvite.friendLevel = 2
local confirmedInviteID
env.StaticPopup_Show = function(_, _, _, inviteID) confirmedInviteID = inviteID end
root.buttons[3].callback()
V:AssertEqual(confirmedInviteID, 42, "Native-style dropdown confirms only the intended sender")

-- A request can move before the dropdown opens, or while its callbacks are still visible.
do
	local original = { inviteID = 42, friendLevel = 2, accountName = "Ada" }
	local other = { inviteID = 73, friendLevel = 2, accountName = "Bob" }
	local roster = { original, other }
	env.BNGetNumFriendInvites = function() return #roster end
	env.C_BattleNet.GetFriendInviteInfo = function(index) return roster[index] end
	BFL.MockFriendInvites = { enabled = false }
	local declined, report
	env.BNDeclineFriendInvite = function(id) declined = id end
	env.FriendsUI.ScheduleRequestsRefresh = function() end
	env.Enum.ReportType = { Friend = "Friend" }
	env.PlayerLocation = { CreateFromBattleNetID = function(_, id) return id end }
	env.ReportInfo = { CreateReportInfoFromType = function(_, kind) return kind end }
	env.ReportFrame = { InitiateReport = function(_, kind, name, location)
		V:AssertEqual(kind, "Friend", "Friend requests use the native friend report dialog")
		report = { name = name, id = location }
	end }
	local action = {}
	local label = { SetText = function() end, ClearAllPoints = function() end, SetPoint = function() end, Show = function() end }
	local row = { Name = label, Info = label, DeclineButton = action, GetHeight = function() return 30 end,
		Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end }
	function action:GetParent() return row end
	function action:SetScript(_, callback) self.callback = callback end
	env.L, env.EnsureFontSet, env.FriendsList = {}, function() end, {}
	BFL.GetSafeAccountName = function(_, name) return name end
	env.renderer = env.FriendsList
	execute(between(read("BetterFriendlist_DeferredViews/FriendsListRenderer.lua"), "function renderer.UpdateInviteButton(", "FriendsList.windowRenderer = renderer"), "legacy request row")
	env.FriendsList:UpdateInviteButton(row, { inviteIndex = 1 })
	V:AssertEqual(row.inviteID, 42, "Legacy row displays Ada")
	local nativeMenu = requestMenu()
	env.FriendsUI:OpenRequestDeclineMenu(requestButton)
	local fallback = requestItems
	roster = { other, original }
	action:callback()
	local legacy = requestItems
	local function exercise(menu, isNative)
		local decline = menu[1].callback or menu[1].func
		local openReport = menu[2].callback or menu[2].func
		declined, report, confirmedInviteID = nil, nil, nil
		local before = #blocks
		decline()
		V:AssertEqual(declined, 42, "Decline follows the visible sender when another request takes the old slot")
		openReport()
		V:Assert(report and report.id == 42 and report.name == "Ada", "Report uses the same sender and fresh metadata")
		local block = menu[3].callback or menu[3].func
		block()
		if isNative then
			V:AssertEqual(confirmedInviteID, 42, "The native block confirmation uses the verified sender")
		else
			V:Assert(#blocks == before + 1 and blocks[#blocks].id == 42, "Block follows only the verified request")
		end
	end
	exercise(legacy)
	exercise(nativeMenu.buttons, true)
	exercise(fallback)
	local function noActions()
		local before = #blocks
		declined, report, confirmedInviteID = nil, nil, nil
		for _, menu in ipairs({ legacy, nativeMenu.buttons, fallback }) do
			for _, item in ipairs(menu) do (item.callback or item.func)() end
		end
		V:Assert(not declined and not report and not confirmedInviteID and #blocks == before,
			"Removed, restricted and rebound requests never act on another player")
	end
	roster = { other }
	noActions()
	roster = { other, original }
	row.inviteID, dropdown.inviteID, requestButton.inviteID = 73, 73, 73
	noActions()
	row.inviteID, dropdown.inviteID, requestButton.inviteID = 42, 42, 42
	local indexed
	roster = { setmetatable({}, { __index = function() indexed = true; error("restricted request indexed") end }), { inviteID = secretResult } }
	env.issecrettable = function(value) return rawequal(value, roster[1]) end
	noActions()
	V:Assert(not indexed, "A restricted request is never indexed")
	env.issecrettable = nil
	roster = { other, original }
	original.accountName = secretResult
	nativeMenu.buttons[2].callback()
	nativeMenu.buttons[3].callback()
	V:Assert(not report and not confirmedInviteID, "A restricted sender name cannot enter a native dialog")
	original.accountName = "Ada"
	BFL.MockFriendInvites.enabled, BFL.MockFriendInvites.invites = true, {}
	noActions()
	local preview = requestMenu()
	BFL.MockFriendInvites.enabled = false
	preview.buttons[1].callback()
	V:Assert(not declined, "Closing preview cannot turn a mock decline into a live one")
	roster = {}
	env.FriendsList:UpdateInviteButton(row, { inviteIndex = 1 })
	V:Assert(not row.shown and not row.inviteID, "A missing request clears the recycled legacy row")
	roster = { other, original }
	env.C_BattleNet.GetFriendInviteInfo = nil
	env.BNGetFriendInviteInfo = function(index)
		local invite = roster[index]
		if invite then return invite.inviteID, invite.accountName end
	end
	env.Enum.BattleNetFriendLevel = nil
	exercise(nativeMenu.buttons, true)
end
io.write("[OK] Social compatibility smoke: " .. assertions .. " assertions, including actual picker, QuickJoin and context-menu paths\n")
