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

local entryType = select(11, BFL.DeferredViewsSources.QuickJoinPresentation())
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
