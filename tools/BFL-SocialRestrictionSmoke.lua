-- Run with Lua 5.4: lua tools/BFL-SocialRestrictionSmoke.lua <repo>
-- Exercise production access paths. Sentinels model unreadable inputs, not client taint.
local root = assert(arg[1], "repository root required")
local BFL = { L = {}, UI = { CONSTANTS = {} }, modules = {}, HasSecretValues = true, IsRetail = true }
function BFL:RegisterModule(name, module) self.modules[name] = module; return module end
function BFL:GetModule(name) return self.modules[name] end
local secret = {}
function BFL:IsSecret(value)
	return rawequal(value, secret) or value == "Hidden" or value == 808
end

local attempted = 0
local function denied()
	attempted = attempted + 1
	error("restricted access")
end
local restricted = { __index = denied, __pairs = denied, __len = denied }
local hidden, blocked = setmetatable({}, restricted), setmetatable({}, restricted)
local now = 0
local env = setmetatable({
	issecrettable = function(t) return t == hidden end,
	canaccesstable = function(t) return t ~= blocked end,
	GetTime = function() return now end,
	wipe = function(t) for k in pairs(t) do t[k] = nil end end,
	SlashCmdList = {}, UNKNOWN = "Unknown",
}, { __index = _G })
for _, path in ipairs({ "Modules/GuildActions.lua", "Modules/QuickJoin.lua", "UI/RaidFrameCallbacks.lua" }) do
	assert(loadfile(root .. "/" .. path, "t", env))("BetterFriendlist", BFL)
end
local passed, failures = 0, {}
local function test(label, fn)
	attempted = 0
	local ok, err = pcall(fn)
	if ok and attempted == 0 then
		passed = passed + 1
	else
		failures[#failures + 1] = label .. " - " .. tostring(err or "attempted restricted access")
	end
end

local guild, quick = BFL.modules.GuildActions, BFL.modules.QuickJoin
for _, legacy in ipairs({ false, true }) do
	for _, enter in ipairs({ false, true }) do
		test(("guild confirmation legacy=%s enter=%s"):format(legacy, enter), function()
			local allowed, combat, calls = true, false, 0
			local function invite(name)
				assert(name == "Ada-Realm")
				calls = calls + 1
			end
			env.StaticPopupDialogs, env.StaticPopup_Show = {}, function() end
			env.CanGuildInvite = function() return allowed end
			BFL.IsActionRestricted = function() return combat end
			env.C_GuildInfo = not legacy and { Invite = invite } or nil
			env.GuildInvite = legacy and invite or nil
			local dialog = { Hide = function() end }
			local input = " Ada-Realm "
			local box = { GetParent = function() return dialog end, GetText = function() return input end }
			dialog.EditBox = box
			local function confirm(permission, restricted, text)
				allowed, combat, input = true, false, text
				guild:InviteToGuild()
				local popup = assert(env.StaticPopupDialogs.BFL_GUILD_INVITE_PLAYER)
				allowed, combat = permission, restricted
				if enter then popup.EditBoxOnEnterPressed(box) else popup.OnAccept(dialog) end
			end
			confirm(false, false, "Ada-Realm")
			confirm(true, true, "Ada-Realm")
			confirm(true, false, secret)
			confirm(true, false, " ")
			assert(calls == 0, "unauthorized or invalid invite")
			confirm(true, false, " Ada-Realm ")
			assert(calls == 1, "eligible invite after recovery")
		end)
	end
end
env.C_GuildInfo, env.GuildInvite, env.CanGuildInvite, BFL.IsActionRestricted = nil, nil, nil, nil
local member = { name = "Ada-Realm", rankIndex = 2 }
local match = { name = member.name, guid = "Player-1", guildRankOrder = 7 }
local members, detail
env.C_Club = {
	GetGuildClubId = function() return 55 end,
	GetClubMembers = function() return members end,
	GetMemberInfo = function(_, id)
		if id == secret then denied() end
		return detail
	end,
}
local function lookup(id, expectedGUID, expectedRank)
	member.memberId = id
	local guid, rank = guild:GetMemberGUID(member)
	assert(guid == expectedGUID and rank == expectedRank, "wrong GUID or rank")
end
test("guild readable fallback", function() members, detail = { 9 }, match; lookup(nil, match.guid, 7) end)
test("guild restricted list", function() members = hidden; lookup(nil, nil, 3) end)
test("guild restricted directory entry", function() members, detail = { 9 }, blocked; lookup(nil, nil, 3) end)
test("guild restricted direct record", function() detail = hidden; lookup(9, nil, 3) end)
test("guild hidden id and rank", function()
	members, detail = { secret, 9 }, { name = member.name, guid = match.guid, guildRankOrder = secret }
	lookup(nil, match.guid, 3)
end)
test("guild protected native scalar fields", function()
	detail = { name = member.name, guid = "Hidden", guildRankOrder = 808 }
	lookup(9, nil, 3)
end)
test("guild recovered", function() detail = match; lookup(9, match.guid, 7) end)
assert(loadfile(root .. "/Modules/GuildRosterData.lua", "t", env))("BetterFriendlist", BFL)
local guildData = BFL.modules.GuildRosterData
test("guild roster skips inaccessible directory", function()
	members = blocked
	assert(not guildData:GetClubMemberSnapshot())
end)
test("guild roster skips inaccessible profile and retries on recovery", function()
	members, detail = { 9 }, blocked
	local base = { { fullName = member.name } }
	guildData:EnrichRosterWithClubInfo(base)
	assert(not base[1].memberId)
	detail = match
	guildData:EnrichRosterWithClubInfo(base)
	assert(base[1].memberId == 9, "unreadable record cached as absent")
end)
test("guild roster never borrows professions from another GUID", function()
	guildData:InvalidateCache()
	members, detail = { 9 }, { guid = "Player-Other", name = member.name, profession1ID = 164 }
	local base = { { fullName = member.name, guid = "Player-1" } }
	guildData:EnrichRosterWithClubInfo(base)
	assert(not base[1].memberId and not base[1].profession1ID, "wrong member profile")
	detail = match
end)
test("guild classic without table predicates", function()
	local flag, access = env.issecrettable, env.canaccesstable
	env.issecrettable, env.canaccesstable, BFL.HasSecretValues = nil, nil, false
	lookup(9, match.guid, 7)
	env.issecrettable, env.canaccesstable, BFL.HasSecretValues = flag, access, true
end)

local result, counts
env.C_SocialQueue = {
	GetGroupInfo = function() return true, 1 end,
	GetGroupMembers = function() return { {} } end,
	GetGroupQueues = function() return { { queueData = { queueType = "lfglist", lfgListID = 101 } } } end,
	GetGroupForPlayer = function() end,
}
env.C_LFGList = {
	GetSearchResultInfo = function() return result end,
	GetSearchResultMemberCounts = function() return counts end,
	GetActivityInfoTable = function(id)
		if id == secret then denied() end
		return { fullName = "Dungeon", groupFinderActivityGroupID = 3, displayType = 1 }
	end,
	GetActivityGroupInfo = function() return nil, 123456 end,
	RevealCensoredSearchResult = denied,
}
local normal = { searchResultID = 101, name = "Group", leaderName = "Leader", numMembers = 4, activityIDs = { 5 } }
local roles = { TANK = 1, HEALER = 1, DAMAGER = 2 }
local function fetch(data, numbers)
	now, result, counts = now + 3, data, numbers
	return quick:GetGroupInfo("Party")
end
test("Quick Join readable", function()
	local info = fetch(normal, roles)
	assert(info.groupTitle == "Group" and info.numMembers == 4 and info.numTanks == 1 and info.activityName == "Dungeon")
end)
test("Quick Join restricted table preserves base and activity", function()
	local info = fetch(blocked)
	assert(info.canJoin and info.numMembers == 1 and info.activityName == "Dungeon")
	assert(info._hasSecretValues and not info.canRevealCensoredLFG)
	assert(quick:GetGroupInfo("Party") == info, "repeat read in the same frame fetched the listing twice")
end)
test("Quick Join secret-table flag", function() assert(fetch(hidden)._hasSecretValues) end)
test("Quick Join nested restrictions", function()
	local info = fetch({ searchResultID = 101, name = "Private", censored = secret, numMembers = secret,
		leaderName = secret, leaderFactionGroup = secret, activityIDs = hidden, playstyle = secret, autoAccept = secret }, blocked)
	assert(info.groupTitle ~= "Private" and not info.canRevealCensoredLFG)
	assert(info.numMembers == 1 and info.leaderName == "" and not info.leaderFactionGroup)
	assert(not info.playstyle and not info.isAutoAccept)
end)
test("Quick Join secret fields", function()
	local info = fetch({ name = secret, searchResultID = secret, activityID = secret }, { TANK = 808, HEALER = 0, DAMAGER = 1 })
	assert(info.groupTitle ~= secret and info._hasSecretValues and info.numTanks ~= 808)
end)
test("Quick Join recovered without stale negative cache", function()
	now = now + 0.02
	result, counts = normal, roles
	assert(quick:GetGroupInfo("Party").groupTitle == "Group")
end)
test("Quick Join censored", function()
	local info = fetch({ searchResultID = 101, name = "Private", censored = true })
	assert(info.groupTitle ~= "Private" and info.canRevealCensoredLFG)
end)
test("Quick Join blocked nested activities", function()
	local info = fetch({ searchResultID = 101, name = "Group", activityIDs = blocked }, roles)
	assert(info.groupTitle == "Group" and info.activityName == "Dungeon")
end)
test("Quick Join replacement listing does not inherit the previous activity", function()
	fetch(normal, roles)
	local original = env.C_SocialQueue.GetGroupQueues
	env.C_SocialQueue.GetGroupQueues = function() return { { queueData = { queueType = "lfglist", lfgListID = 102 } } } end
	local replacement = fetch(blocked)
	env.C_SocialQueue.GetGroupQueues = original
	assert(replacement.activityName ~= "Dungeon", "replacement retained another listing's activity")
end)
test("Quick Join cache cleanup keeps active listings and retires unused records", function()
	fetch(normal, roles)
	quick.relationshipCache.old = { expires = now - 1 }
	quick.relationshipCache.active = { expires = now + 1 }
	quick:CleanupCache()
	assert(quick.relationshipCache.active and quick.activityInfoCache[101])
	now = now + 301
	quick:CleanupCache()
	assert(not next(quick.relationshipCache) and not next(quick.activityInfoCache),
		"expired identities or activities retained after the last group expired")
end)

local entryType = select(11, BFL.DeferredViewsSources.QuickJoinPresentation())
test("Quick Join copies only visible comments into display entries", function()
	local data = { queueType = "lfglist", lfgListID = 101, comment = "Meet outside" }
	local group = { _isMock = true, queues = { { queueData = data } } }
	local function displayComment()
		return entryType:New("Preview", group).displayedQueues[1].queueData.comment
	end
	assert(displayComment() == data.comment)
	group.lfgListCensored = true
	assert(displayComment() == nil, "A censored comment reached the tooltip entry")
	group.lfgListCensored, data.comment = false, secret
	assert(displayComment() == nil, "A secret comment reached the tooltip entry")
end)
assert(loadfile(root .. "/BetterFriendlist_SocialViews/QuickJoinRenderer.lua", "t", env))("BetterFriendlist", BFL)
env.UnitFactionGroup = function() return "Alliance" end
local function tooltipText(record, memberInfo)
	result = record
	env.C_LFGList.GetSearchResultPlayerInfo = function() return memberInfo end
	local entry = setmetatable({
		displayedQueues = env.C_SocialQueue.GetGroupQueues(), displayedMembers = {},
		groupInfo = { leaderName = "Fallback", numMembers = 1 },
	}, entryType)
	local lines = {}
	local function add(_, text) lines[#lines + 1] = text end
	entry:ApplyToTooltip({ SetText = add, AddLine = add })
	return table.concat(lines, "\n")
end
test("Quick Join tooltip blocked detail", function() assert(tooltipText(blocked):find("Fallback", 1, true)) end)
test("Quick Join tooltip blocked member", function()
	assert(tooltipText(normal, hidden):find("Members:", 1, true))
end)
test("Quick Join tooltip hidden leader", function()
	assert(tooltipText({ searchResultID = 101, leaderName = secret }):find("Fallback", 1, true))
end)
test("Quick Join tooltip recovered", function()
	local text = tooltipText(normal)
	assert(text:find("Leader", 1, true) and not text:find("Fallback", 1, true))
end)

local mask = false
BFL.StreamerMode = { IsActive = function() return false end, ShouldMaskFriend = function(_, level) return mask and level == 2 end }
BFL.modules.FriendsList = { GetDisplayName = function(_, friend) assert(friend.friendLevel == 2); return "Masked" end }
BFL.FriendNotes = { GetBNetDisplayNote = function() end }
function BFL:GetSafeAccountName(name) return name end
env.GetBNPlayerLink = function(name) return "link:" .. name end
env.C_BattleNet = { GetAccountInfoByGUID = function() return { accountName = "Clear", friendLevel = 2 } end }
test("Quick Join native masking invalidates names and links", function()
	local name, _, _, link = env.BetterFriendlist_GetRelationshipInfo("Player-1")
	assert(name == "Clear" and link == "link:Clear")
	mask = true
	quick:OnNameMaskingChanged()
	name, _, _, link = env.BetterFriendlist_GetRelationshipInfo("Player-1")
	assert(name == "Masked" and link == nil and not next(quick.groupCache))
	env.C_SocialQueue.GetGroupMembers = function() return { { guid = "Player-1", name = "Clear" } } end
	assert(quick:GetGroupDisplayName("Party"):find("Masked", 1, true))
	mask = false
	quick:OnNameMaskingChanged()
	assert(env.BetterFriendlist_GetRelationshipInfo("Player-1") == "Clear")
end)
test("Quick Join no link fallback if display name unavailable", function()
	mask = true
	BFL.modules.FriendsList = { GetDisplayName = function() return nil end }
	local label, _, _, link = env.BetterFriendlist_GetRelationshipInfo("Player-2")
	assert(label == "Unknown" and link == nil)
end)

-- A queue refresh and a privacy change can share GetTime() in one frame.
do
	local timers, scans, groups = {}, 0, {}
	local function schedule(_, callback)
		local timer = { callback = callback, Cancel = function(self) self.cancelled = true end }
		timers[#timers + 1] = timer
		return timer
	end
	local function tick()
		local pending = timers
		timers = {}
		for _, timer in ipairs(pending) do
			if not timer.cancelled then timer.callback() end
		end
	end
	env.C_Timer = { After = function(...) schedule(...) end, NewTimer = schedule }
	env.C_SocialQueue.GetAllGroups = function() scans = scans + 1; return groups end
	env.C_SocialQueue.GetGroupMembers = function() return {} end
	env.C_SocialQueue.GetGroupForPlayer = function() denied() end
	local function shown() return true end
	local view = { IsShown = shown, ScrollBox = {
		SetDataProvider = function(self, provider) self.entries = provider.entries end,
	} }
	env.BetterFriendsFrame = { IsShown = shown, QuickJoinFrame = view }
	env.ScrollBoxConstants = {}
	env.CreateDataProvider = function()
		return { Flush = function(self) self.entries = nil end,
			InsertTable = function(self, entries) self.entries = entries end }
	end
	assert(loadfile(root .. "/BetterFriendlist_SocialViews/QuickJoinCallbacks.lua", "t", env))("BetterFriendlist", BFL)
	quick.UpdateJoinButtonState = function() end
	test("Quick Join group lookup never passes a party GUID to a player API", function()
		assert(fetch(normal, roles))
	end)
	env.C_SocialQueue.GetGroupForPlayer = function() end
	test("Quick Join batches one burst and preserves subsequent updates", function()
		for _ = 1, 25 do quick:Update() end
		tick()
		assert(scans == 1, "burst triggered " .. scans .. " group scans")
		quick:Update()
		tick()
		assert(scans == 2, "subsequent update lost")
	end)
	test("Quick Join immediate refresh consumes a pending scan", function()
		scans = 0
		quick:Update()
		quick:Update(true)
		tick()
		assert(scans == 1, "redundant scheduled refresh")
	end)
	test("Quick Join preserves an update raised inside a scan", function()
		local scan = env.C_SocialQueue.GetAllGroups
		scans = 0
		env.C_SocialQueue.GetAllGroups = function()
			env.C_SocialQueue.GetAllGroups = scan
			quick:Update()
			return scan()
		end
		quick:Update()
		tick()
		tick()
		assert(scans == 2, "event during an active scan was lost")
	end)
	test("Quick Join shows a replacement within the same frame", function()
		groups = { "Party-A" }
		env.BetterQuickJoinFrame_OnShow(view)
		assert(view.ScrollBox.entries[1].guid == "Party-A")
		groups = { "Party-B" }
		quick:Update(true)
		assert(view.ScrollBox.entries[1].guid == "Party-B", "stale group still visible")
	end)
	test("Quick Join drops selections missing from a full refresh", function()
		quick.selectedGUID = "Party-A"
		quick:Update(true)
		assert(quick.selectedGUID == nil, "old group remained selected")
	end)
	test("Quick Join mock queue never reaches native dialogs", function()
		env.IsInGroup, env.InCombatLockdown = function() return false end, function() return false end
		env.QuickJoinRoleSelectionFrame = { ShowForGroup = denied }
		env.LFGListApplicationDialog, env.LFGListApplicationDialog_Show = {}, denied
		env.UIErrorsFrame = { AddMessage = function() end }
		quick.mockGroups.Preview, quick.selectedGUID = { _isMock = true, activityIcon = 1 }, "Preview"
		quick:JoinQueue()
		quick.mockGroups.Preview.lfgListInfo = { queueData = { lfgListID = 101 } }
		quick:JoinQueue()
	end)
	env.BetterQuickJoinFrame_OnHide(view)
	env.BetterFriendsFrame, env.C_Timer = nil, nil
end

-- The visit button is owned by a recycled row. The overlay lives on UIParent.
do
	assert(loadfile(root .. "/Modules/HouseListProxy.lua", "t", env))("BetterFriendlist", BFL)
	local houses = BFL.modules.HouseListProxy
	local locked = false
	function BFL:IsActionRestricted() return locked end
	local function house(id) return { houseGUID = id, neighborhoodGUID = "Area", plotID = 1 } end
	local row = { houseInfo = house("A") }
	local button = {
		HookScript = function(self, key, fn) self[key] = fn end,
		GetParent = function() return row end,
		IsVisible = function() return true end, IsMouseOver = function() return true end,
		UnlockHighlight = function() end,
	}
	row.VisitHouseButton = button
	local proxy = {
		IsShown = function(self) return self.shown end,
		Show = function(self) self.shown = true end,
		Hide = function(self) self.shown = false end,
		SetAttribute = function(self, key, value) assert(not locked); self[key] = value end,
		SetAllPoints = function() end, ClearAllPoints = function() end, GetScript = function() end,
	}
	houses.secureProxy = proxy
	houses.CreateButtonCombatOverlay = function() end
	houses:SetupButtonInteraction(row)
	test("house visit hides when the owner collapses", function()
		button:OnEnter()
		assert(proxy.shown and proxy["house-guid"] == "A")
		if button.OnHide then button:OnHide() end
		assert(not proxy.shown and not proxy.visualButton, "visit overlay outlived its button")
	end)
	test("house visit unbinds a recycled row", function()
		button:OnEnter()
		row.houseInfo = house("B")
		houses:SetupButtonInteraction(row)
		assert(not proxy.shown, "previous destination still clickable")
		button:OnEnter()
		assert(proxy.shown and proxy["house-guid"] == "B")
	end)
	test("house visit rejects a stale deferred destination", function()
		houses:HideProxy()
		locked = true
		button:OnEnter()
		locked = false
		row.houseInfo = house("C")
		houses:ProcessPendingShow()
		assert(not proxy.shown, "queued destination reused after combat")
	end)
	test("house visit rejects restricted data and recovers", function()
		houses:HideProxy()
		for _, data in ipairs({ blocked, hidden, house(secret) }) do
			row.houseInfo = data
			button:OnEnter()
			assert(not proxy.shown)
		end
		row.houseInfo = house("D")
		locked = true
		button:OnEnter()
		locked = false
		houses:ProcessPendingShow()
		assert(proxy.shown and proxy["house-guid"] == "D")
	end)
	BFL.IsActionRestricted = nil
end

local function noop() end
local cls = "MAGE"
local ghost = { text = {
	SetText = function(self, text) self.label = text end,
	SetTextColor = function(self, r) self.red = r end,
	GetStringWidth = function() return 42 end, GetStringHeight = function() return 14 end,
}, SetPoint = noop, SetSize = noop, Show = noop }
env.RAID_CLASS_COLORS = setmetatable({ MAGE = { colorStr = "ff00ffff", r = 0, g = 1, b = 1 } }, { __index = denied })
env.UnitClass = function() return "Mage", cls end
env.IsModifierKeyDown = function() return false end
env.UnitIsGroupLeader = function() return true end
env.UnitIsGroupAssistant = function() return false end
env.UIParent = { GetEffectiveScale = function() return 1 end }
env.GetCursorPosition = function() return 0, 0 end
function BFL:GetDragGhost() return ghost end
local button = { name = "Ada", unit = "raid1", SetScript = noop }
local function drag(class, data)
	cls, button.memberData = class, data
	env.BetterRaidMemberButton_OnDragStart(button)
	return ghost.text.label, ghost.text.red
end
test("raid single hidden class", function() local name, r = drag(secret); assert(name == "Ada" and r == 1) end)
test("raid cached hidden class", function() local _, r = drag("MAGE", { classFileName = secret }); assert(r == 1) end)
test("raid recovered", function() local name, r = drag("MAGE"); assert(name == "Ada" and r == 0) end)
test("raid hidden name cannot start a drag", function()
	button.name = secret
	env.BetterRaidFrame_DraggedUnit = nil
	drag("MAGE")
	button.name = "Ada"
	assert(not env.BetterRaidFrame_DraggedUnit)
end)
test("raid hidden permission cannot authorize a drag", function()
	env.UnitIsGroupLeader = function() return secret end
	env.BetterRaidFrame_DraggedUnit = nil
	drag("MAGE")
	env.UnitIsGroupLeader = function() return true end
	assert(not env.BetterRaidFrame_DraggedUnit)
end)
env.BetterRaidFrame_SelectedPlayers = { { unit = "raid1", name = "Ada", raidIndex = 1 }, { unit = "raid2", name = secret, raidIndex = 2 } }
test("raid multi hidden identity", function() assert(drag(secret) == "Ada\nUnknown") end)
test("raid multi hidden name has no class color", function() assert(drag("MAGE") == "|cff00ffffAda|r\nUnknown") end)
env.BetterRaidFrame_SelectedPlayers[2].name = "Ben"
test("raid multi recovered", function() assert(drag("MAGE") == "|cff00ffffAda|r\n|cff00ffffBen|r") end)

assert(#failures == 0, ("%d passed, %d failed\n%s"):format(passed, #failures, table.concat(failures, "\n")))
io.write(("[OK] Social restrictions: %d cases (mocked tables, fields, recovery and display)\n"):format(passed))
