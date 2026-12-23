-- lua tools/BFL-FriendSelectionActionsSmoke.lua <repo>
-- Production groups, tags and popup callbacks over an isolated roster and profile.
local root = arg[1] or "."
local file = assert(io.open(root .. "/tools/BFL-SettingsReliabilitySmoke.lua", "rb"))
local harness = file:read("*a")
file:close()
local start = assert(harness:find("BFL.modules.DB:Initialize()", 1, true))
local BFL, env, execute = assert(load(harness:sub(1, start - 1) .. "\nreturn BFL, env, execute", "@fixture"))()
local db, groups, tags = BFL.modules.DB, BFL.modules.Groups, BFL.modules.FriendTags
db:Initialize()
groups:Initialize()
tags:Initialize()
execute("Utils/FriendNotes.lua")
execute("Utils/FriendActions.lua")
execute("Modules/TitleFriendNotes.lua")
local friends = BFL:RegisterModule("FriendsList", {})
function friends:GetFriendUID(friend) return friend.uid end
local refreshes, syncs, checks = 0, 0, 0
function friends:SyncGroups() syncs = syncs + 1 end
function BFL:ForceRefreshFriendsList() refreshes = refreshes + 1 end
function BFL:GetInteractionModule(name) return self:GetModule(name) end
execute("Modules/FriendSelection.lua")
execute("Modules/FriendSelectionActions.lua")
execute("BetterFriendlist_Interactions/Modules/Dialogs.lua")
local function check(condition, message)
	checks = checks + 1
	assert(condition, message)
end
local function create(name)
	local ok, id = groups:Create(name)
	assert(ok, id)
	return id
end
local a = { type = "wow", name = "Ada-AuditRealm", guid = "Player-1", uid = "wow_Ada-AuditRealm" }
local b = { type = "bnet", battleTag = "Bert#123", bnetAccountID = 5, uid = "bnet_Bert#123", isFriend = true }
local selected = { a, b, a }
friends.friendsList = { a, b }
local group, other = create("Raid"), create("Keep")
db:AddFriendToGroup(a.uid, group)
db:AddFriendToGroup(a.uid, other)
local function options(kind, selection)
	if kind == "addTag" or kind == "removeTag" then
		return friends:GetSelectionTagOptions(selection or selected)
	end
	return friends:GetSelectionGroupOptions(selection or selected)
end
local function count(kind, id, selection)
	for _, entry in ipairs(options(kind, selection)) do
		check(entry.total > 0 and entry.count >= 0 and entry.count <= entry.total and entry.text ~= "", "Valid membership count")
		if entry.id == id then
			if kind == "addGroup" or kind == "addTag" then return entry.total - entry.count end
			return entry.count
		end
	end
	return 0
end
local function apply(kind, id, expected, selection)
	refreshes = 0
	local changed = friends:ApplySelectionOption(selection or selected, kind, id)
	check(changed == expected, ("%s %s expected %d changes, got %s"):format(kind, id, expected, tostring(changed)))
	check(refreshes == (expected > 0 and 1 or 0), kind .. " refreshes once per change")
end
check(count("addGroup", group) == 1 and count("removeGroup", group) == 1, "Mixed membership and duplicate rows")
local groupRows = friends:GetSelectionGroupOptions(selected)
check(#groupRows == 2 and groupRows[1].id == group and groupRows[2].id == other, "One row per group, in display order")
check(groupRows[1].count == 1 and groupRows[1].total == 2, "Count each eligible friend once")
check(groups:Get(group).icon and groupRows[1].iconProfile == nil, "Omit group icons from the selection menu")
db:AddFriendToGroup(b.uid, group)
check(friends:ApplySelectionOption(selected, "removeGroup", group, groupRows[1].preview) == 1 and db:IsFriendInGroup(b.uid, group),
	"A partial removal cannot affect new group members beyond its preview")
db:RemoveFriendFromGroup(b.uid, group)
db:AddFriendToGroup(a.uid, group)
apply("addGroup", group, 1)
apply("addGroup", group, 0)
check(count("addGroup", group) == 0 and count("removeGroup", group) == 2, "Fully assigned group")
apply("removeGroup", group, 2)
check(db:IsFriendInGroup(a.uid, other) and not db:IsFriendInGroup(b.uid, group), "Preserve unrelated assignments")
for _, id in ipairs({ "favorites", "ruleset:PVE", "tag:custom_1", "unknown" }) do
	check(count("addGroup", id) == 0, "No automatic or missing groups")
	apply("addGroup", id, 0)
end

local tag, keep = assert(tags:CreateCustomTag("Raid team")), assert(tags:CreateCustomTag("Keep"))
assert(tags:SetCustomTagForFriend(a, tag, true))
assert(tags:SetCustomTagForFriend(a, keep, true))
check(count("addTag", tag) == 1 and count("removeTag", tag) == 1, "Mixed tag counts")
apply("addTag", tag, 1)
check(tags:GetCustomTagIdSetForFriend(b)[tag], "Assignment visible after cache refresh")
apply("addTag", tag, 0)
apply("removeTag", tag, 2)
check(tags:GetCustomTagIdSetForFriend(a)[keep] and not tags:GetCustomTagIdSetForFriend(b)[tag], "Unrelated tags preserved")
apply("addTag", "blizzard:1", 0)
local section = tags:GetChipProfile(tag).section
assert(tags:SetTagSectionHidden(section, true))
check(count("addTag", tag) == 0, "Hidden sections never become menu entries")
apply("addTag", tag, 0)
assert(tags:SetTagSectionHidden(section, false))
tags:SetSetting("enabled", false)
check(#options("removeTag") == 0, "Disabled custom tags stay unavailable")
apply("addTag", tag, 0)
tags:SetSetting("enabled", true)
BFL.StreamerMode = { IsActive = function() return true end }
check(#options("addTag") == 0, "No private tags in Streamer Mode")
apply("addTag", tag, 0)
BFL.StreamerMode = nil

local popup
function BFL.ShowInputDialog(which, _, _, data)
	popup = { spec = assert(env.StaticPopupDialogs[which]), data = data }
end
BFL.GetWoWFriendInfo = function() return a end
env.C_BattleNet = { GetAccountInfoByID = function() return b end }
friends:CreateGroupForSelection(selected)
local editBox = { GetText = function() return "New team" end, GetParent = function() return popup end }
popup.Hide = function(self) self.hidden = true end
-- Rebind a pooled row and change selection before pressing Enter.
friends.friendsList = { b, a }
a.guid = "Player-3"
refreshes = 0
popup.spec.EditBoxOnEnterPressed(editBox)
check(popup.hidden and syncs == 1 and refreshes == 1, "Group dialog syncs and refreshes once")
check(db:IsFriendInGroup(b.uid, "custom_new_team") and not db:IsFriendInGroup(a.uid, "custom_new_team"), "No assignment to replacement")
friends:CreateGroupForSelection({ b })
b.bnetAccountID = 6
popup.spec.OnAccept({ EditBox = { GetText = function() return "Stale" end } }, popup.data)
check(not groups:Get("custom_stale"), "No empty group after all identities change")

BFL.IsForever, BFL.IsRetail = true, false
env.Enum = { BattleNetFriendLevel = { Title = 3 } }
BFL.AreTitleFriendsEnabled = function() return true end
env.BetterFriendlistDB.titleFriendNotes = { enabled = true }
local title = { type = "bnet", uid = "bnet_7", bnetAccountID = 7, friendLevel = 3, isFriend = true, note = "[BFL:12345678]" }
local accounts = { title }
env.BNGetNumFriends = function() return #accounts end
BFL.GetBNetFriendInfo = function(index) return accounts[index] end
local titleRows = { title, title }
local token = "bnet_title_12345678"
local titleTag = "blizzard:raiding"
apply("addTag", titleTag, 1, titleRows)
check(env.BetterFriendlistDB.friendBlizzardTags[token][titleTag] and not env.BetterFriendlistDB.friendBlizzardTags[title.uid],
	"Local Blizzard tags use the verified Title Friend token")
check(count("removeTag", titleTag, titleRows) == 1 and tags:GetBlizzardTagIdSetForFriend(title)[titleTag],
	"Single and multi-selection share the same local Title Friend tag")
apply("addGroup", group, 1, titleRows)
apply("addTag", tag, 1, titleRows)
check(env.BetterFriendlistDB.friendGroups[token][1] == group and not env.BetterFriendlistDB.friendGroups[title.uid],
	"Title group assigned to verified token")
check(tags:GetCustomTagIdSetForFriend(title)[tag] and not env.BetterFriendlistDB.friendCustomTags[title.uid],
	"Title tag assigned to verified token")
title.characterName, title.realmName = "Mira", "AuditRealm"
env.BetterFriendlistDB.friendCustomTags["wow_Mira-AuditRealm"] = { [keep] = true }
env.BetterFriendlistDB.friendCustomTags[title.uid] = { [tag] = true }
check(tags:GetCustomTagIdSetForFriend(title, title.uid)[keep], "Stable character assignments remain visible")
check(tags:SetCustomTagsForFriend(title, {}, nil, title.uid), "Single menu can undo a multi-assignment")
check(not tags:GetCustomTagIdSetForFriend(title)[tag], "Single and multi-assignment use the same verified key")
check(env.BetterFriendlistDB.friendCustomTags[title.uid][tag], "The unverified numeric assignment stays untouched")
apply("addTag", tag, 1, titleRows)
accounts[1] = { bnetAccountID = 7, friendLevel = 3, isFriend = true, note = "[BFL:87654321]" }
apply("removeGroup", group, 0, titleRows)
apply("removeTag", tag, 0, titleRows)
check(not tags:GetCustomTagIdSetForFriend(accounts[1], title.uid)[tag], "A reused account ID does not inherit a tag")
apply("removeTag", titleTag, 0, titleRows)
check(not tags:GetBlizzardTagIdSetForFriend(accounts[1], title.uid)[titleTag], "A replacement cannot inherit a local Blizzard tag")
accounts[1], accounts[2] = title, { bnetAccountID = 8, friendLevel = 3, isFriend = true, note = title.note }
apply("removeGroup", group, 0, titleRows)
apply("removeTag", tag, 0, titleRows)
apply("removeTag", titleTag, 0, titleRows)
accounts[2] = nil
apply("removeTag", titleTag, 1, titleRows)
apply("removeGroup", group, 1, titleRows)
apply("removeTag", tag, 1, titleRows)
title.note = ""
check(not friends:CanCreateGroupForSelection(titleRows), "No durable key for a Title Friend without a token")
apply("addTag", tag, 0, titleRows)
apply("addGroup", group, 0, titleRows)
apply("addTag", titleTag, 0, titleRows)

-- The same tag definitions drive the single-contact and multi-selection menus.
do
	BFL.IsRetail, BFL.IsForever = true, false
	local raid, pvp, dungeon = "blizzard:raiding", "blizzard:pvp", "blizzard:dungeons"
	local hidden, removed, unsupported = "blizzard:healer", "blizzard:questing", "blizzard:delves"
	local native, accountsByID, order, writes = false, {}, {}, {}
	local function contact(id, name, values)
		local friend = { type = "bnet", bnetAccountID = id, battleTag = name, uid = "bnet_" .. name,
			isFriend = true, friendTags = values or {} }
		accountsByID[id] = env.CopyTable(friend)
		order[#order + 1] = id
		return friend
	end
	env.Enum = { BattleNetFriendTag = { PvP = 1, Raiding = 2, Dungeons = 3, Delves = 4, Questing = 5, HealerRole = 8 } }
	env.C_BattleNet = {
		AreFriendTagsEnabled = function() return native end,
		IsFriendTagSupportedForCurrentGameType = function(value) return value ~= 4 end,
		GetAccountInfoByID = function(id) return accountsByID[id] end,
		SetFriendTags = function(id, values) writes[#writes + 1] = id .. ":" .. table.concat(values, ",") end,
	}
	env.BNGetNumFriends = function() return #order end
	BFL.GetBNetFriendInfo = function(index) return accountsByID[order[index]] end
	env.C_BattleNet.GetFriendAccountInfo = BFL.GetBNetFriendInfo
	tags:ClearCaches()
	local first, second = contact(11, "First#11"), contact(12, "Second#12")
	local mixed = { a, first, second, first, env.CopyTable(second) }
	local customSection = assert(tags:CreateTagSection("Duty"))
	assert(tags:SetTagSectionOrder({ "|roles", customSection, "|interests", "|custom" }))
	assert(tags:SetChipProfiles({ [raid] = { section = customSection }, [tag] = { section = customSection },
		[dungeon] = { section = customSection, visible = false }, [keep] = { section = false } }))
	assert(tags:SetTagOrder({ dungeon, tag, raid }))
	assert(tags:SetTagSectionHidden("|roles", true))
	assert(tags:SetBlizzardTagRemoved(removed, true))
	local entries = friends:GetSelectionTagOptions(mixed)
	local label, index = nil, 0
	for _, item in ipairs(tags:GetMenuItems(first, first.uid)) do
		if item.type == "title" then
			label = item.text
		elseif item.type == "checkbox" then
			index = index + 1
			local option = entries[index]
			check(option and option.text == item.text and option.section == label,
				"Same order and section as the single menu for " .. item.text)
			check(option.sectionId == (tags:GetChipProfile(option.id).section or ""), "Section ID matches the editor")
		end
	end
	check(index > 0 and index == #entries, "No extra or missing tags in the selection menu")
	for _, entry in ipairs(entries) do
		check(entry.count == (entry.id == keep and 1 or 0), "Only Ada has the existing custom tag")
		check(entry.total == (tags:IsCustomTag(entry.id) and 3 or 2), "Each tag counts eligible contacts only")
	end
	check(count("addTag", tag, mixed) == 3 and count("addTag", raid, mixed) == 2, "Blizzard tags count unique Battle.net friends only")
	check(count("addTag", raid, { a }) == 0, "Character-only selections never offer Blizzard tags")
	for _, id in ipairs({ hidden, removed, unsupported, "blizzard:missing" }) do
		check(count("addTag", id, mixed) == 0, "Unavailable tag is absent: " .. id)
		apply("addTag", id, 0, mixed)
	end

	-- Local Blizzard tags stay separate from custom tags and character contacts.
	assert(tags:SetBlizzardTagsForFriend(first, { [pvp] = true }))
	assert(tags:SetBlizzardTagsForFriend(second, { [raid] = true, [hidden] = true }))
	check(count("addTag", raid, mixed) == 1 and count("removeTag", raid, mixed) == 1, "Partial local assignment")
	apply("addTag", raid, 1, mixed)
	apply("addTag", raid, 0, mixed)
	local stored = env.BetterFriendlistDB.friendBlizzardTags
	check(stored[first.uid][pvp] and stored[first.uid][raid] and not stored[a.uid], "Local add preserves existing tags")
	apply("removeTag", raid, 2, mixed)
	check(stored[first.uid][pvp] and not stored[first.uid][raid] and stored[second.uid][hidden]
		and not stored[second.uid][raid] and #writes == 0, "Local removal preserves hidden and unrelated tags without native writes")
	local imported = contact(13, "Imported#13")
	stored[imported.uid] = { [unsupported] = true, [pvp] = true }
	assert(tags:SetBlizzardTagsForFriend(imported, { [raid] = true }))
	check(stored[imported.uid][unsupported] and stored[imported.uid][raid] and not stored[imported.uid][pvp],
		"Saving a local tag preserves assignments that are unavailable on this client")

	-- Retail replaces the complete enum list. Record writes without acknowledging them.
	native = true
	tags:ClearCaches()
	local left, right = contact(21, "Left#21", { 1 }), contact(22, "Right#22", { 2, 8 })
	local retail = { a, left, right, env.CopyTable(left), right }
	check(tags:AreBlizzardTagsEnabled() and count("addTag", raid, retail) == 1
		and count("removeTag", raid, retail) == 1 and #writes == 0, "Native preview is read-only and deduplicated")
	tags:SetSetting("enabled", false)
	check(count("addTag", tag, retail) == 0 and count("addTag", raid, retail) == 1,
		"Disabling custom tags leaves native tags available")
	tags:SetSetting("enabled", true)
	BFL.StreamerMode = { IsActive = function() return true end }
	check(#options("removeTag", retail) == 0, "Streamer Mode suppresses native tag labels")
	check(#tags:GetMenuItems(left) == 0, "The single menu hides the same private tags")
	tags:SetSetting("showTagsInStreamerMode", true)
	check(#tags:GetMenuItems(left) > 0 and #options("removeTag", retail) > 0, "Streamer opt-in covers both menus")
	tags:SetSetting("showTagsInStreamerMode", false)
	apply("addTag", raid, 0, retail)
	BFL.StreamerMode = nil
	accountsByID[21].friendTags = { 0, 1 }
	apply("addTag", raid, 1, retail)
	check(#writes == 1 and writes[1] == "21:0,1,2", "Native add merges a new tag acquired after the menu opened")
	apply("addTag", raid, 0, retail)
	apply("removeTag", raid, 2, retail)
	table.sort(writes)
	check(#writes == 3 and table.concat(writes, ";") == "21:0,1;21:0,1,2;22:8",
		"Native removal respects pending edits and keeps hidden tags")
	check(not stored[left.uid] and not stored[right.uid] and not stored[a.uid], "No shadow assignments on successful native writes")

	accountsByID[21].friendTags = { 0, 1, 3 }
	check(count("addTag", raid, { left }) == 0, "A conflicting server update pauses a pending edit")
	apply("addTag", raid, 0, { left })

	local changed = contact(31, "Former#31", { 1 })
	check(count("addTag", raid, { changed }) == 1, "Valid account at menu open")
	accountsByID[31].battleTag = "Replacement#31"
	apply("addTag", raid, 0, { changed })
	accountsByID[31].battleTag, accountsByID[31].bnetAccountID = changed.battleTag, 32
	apply("removeTag", pvp, 0, { changed })
	local invalid = contact(0, "Invalid#0")
	apply("addTag", raid, 0, { invalid })
	local secret = {}
	local restricted = setmetatable({}, { __index = function() error("restricted tags indexed") end,
		__pairs = function() error("restricted tags iterated") end, __len = function() error("restricted tags counted") end })
	env.issecrettable = function(value) return rawequal(value, restricted) end
	function BFL:IsSecret(value) return rawequal(value, secret) end
	local unsafe = contact(41, "Unsafe#41", { 1 })
	for _, values in ipairs({ { 1, 999 }, { [1] = 1, [3] = 3 }, { 1, secret }, secret, restricted }) do
		accountsByID[41].friendTags = values
		apply("addTag", raid, 0, { unsafe })
		apply("removeTag", pvp, 0, { unsafe })
	end
	for _, account in ipairs({ secret, restricted }) do
		accountsByID[41] = account
		apply("addTag", raid, 0, { unsafe })
	end
	check(#writes == 3 and not stored[invalid.uid] and not stored[changed.uid] and not stored[unsafe.uid],
		"Changed identities and unreadable payloads cannot overwrite tags or fall back to local assignment")

	accountsByID[11].friendTags = { 8 }
	apply("addTag", raid, 1, { first })
	check(#writes == 4 and writes[4] == "11:1,2,8" and not stored[first.uid],
		"Native activation merges stored and server tags before retiring the local copy")

	local known, loading, assigned = contact(61, "Known#61"), contact(62, "Loading#62"), contact(63, "Assigned#63", { 2 })
	local batch = { known, loading, assigned }
	accountsByID[62].friendTags = nil
	local option
	for _, entry in ipairs(options("addTag", batch)) do
		if entry.id == raid then option = entry end
	end
	check(option and option.count == 1 and option.total == 2, "The preview only counts eligible contacts")
	accountsByID[62].friendTags, accountsByID[63].friendTags = {}, {}
	check(friends:ApplySelectionOption(batch, "addTag", raid, option.preview) == 1 and writes[#writes] == "61:2",
		"Newly eligible contacts cannot silently join an open menu action")

	local final = contact(51, "Remove#51", { 1 })
	apply("removeTag", pvp, 1, { final })
	local latest = tags.pendingBlizzardTagWrites[final.uid]
	final.friendTags, accountsByID[51].friendTags = nil, nil
	tags:GetBlizzardTagIdSetForFriend(final)
	check(latest and tags.pendingBlizzardTagWrites[final.uid] == latest, "Missing tags never acknowledge a pending clear")
	apply("addTag", raid, 0, { final })
	accountsByID[51].friendTags = { 1 }
	local save = env.C_BattleNet.SetFriendTags
	env.C_BattleNet.SetFriendTags = function() error("native tag write unavailable") end
	apply("addTag", raid, 0, { final })
	check(not stored[final.uid] and tags.pendingBlizzardTagWrites[final.uid] == latest, "Failed writes leave the previous edit intact")
	env.C_BattleNet.SetFriendTags = save
	apply("addTag", raid, 1, { final })
	check(writes[#writes] == "51:2", "An empty pending set takes precedence over stale data")

	local single = contact(52, "Individual#52", { 1 })
	assert(tags:SetBlizzardTagsForFriend(single, { [pvp] = true, [raid] = true }, { userInitiated = true }))
	accountsByID[52].friendTags = { 1, 2, 8 }
	apply("removeTag", pvp, 0, { single })
	check(writes[#writes] == "52:1,2", "A different server snapshot after an individual edit is never overwritten")

	local function menuItem(friend, text)
		for _, item in ipairs(tags:GetMenuItems(friend, friend.uid)) do
			if item.text == text then return item end
		end
		error("Missing tag action: " .. text)
	end
	local raidLabel = tags:GetBlizzardTagLabel(raid)
	local edited = contact(70, "Edit#70", { 1 })
	local button = menuItem(edited, raidLabel)
	accountsByID[70].friendTags = { 1, 8 }
	button.func()
	check(button.checked() and writes[#writes] == "70:1,2,8", "Single edit keeps tags acquired after opening the menu")
	check(count("removeTag", raid, { edited }) == 1, "The next multi-edit sees the pending single change")
	apply("removeTag", raid, 1, { edited })
	check(writes[#writes] == "70:1,8", "Multi-edit reverses only the requested single tag")
	edited.friendTags = { 1, 8 }
	check(not tags:GetBlizzardTagIdSetForFriend(edited)[raid], "The original snapshot does not undo a rapid reversal")
	accountsByID[70].friendTags = { 1, 2, 8 }
	check(count("addTag", raid, { edited }) == 1, "A late delivery of our first edit cannot undo the second")
	accountsByID[70].friendTags = { 1, 2, 8, 3 }
	check(count("addTag", raid, { edited }) == 0, "A genuinely different update still pauses further changes")

	local unstable = contact(71, "Unstable#71", { 1 })
	local pick = menuItem(unstable, raidLabel)
	local before = #writes
	accountsByID[71].friendTags = { 1, 999 }
	pick.func()
	accountsByID[71].friendTags = nil
	pick.func()
	accountsByID[71].friendTags = { 1 }
	accountsByID[71].battleTag = "Different#71"
	pick.func()
	check(not pick.checked() and #writes == before, "Single edit requires a complete snapshot for the same account")
	accountsByID[71].battleTag = unstable.battleTag
	env.C_BattleNet.SetFriendTags = function() error("write failed") end
	pick.func()
	env.C_BattleNet.SetFriendTags = save
	check(not pick.checked() and not stored[unstable.uid], "A failed native click cannot check the box or write locally")
	pick.func()
	check(pick.checked() and writes[#writes] == "71:1,2", "A failed checkbox can be retried in the same menu")

	local bulk = contact(72, "Bulk#72", { 1 })
	local clear = menuItem(bulk, BFL.L.FRIEND_TAGS_CLEAR_ALL)
	accountsByID[72].friendTags = { 1, 8 }
	clear.func()
	check(writes[#writes] == "72:8", "Clear All rechecks the full snapshot and preserves newly assigned hidden tags")
	local sync = contact(73, "Sync#73", { 1 })
	stored[sync.uid] = { [raid] = true }
	accountsByID[73].friendTags = nil
	check(not tags:HandoffLocalBlizzardTagsForFriend(sync) and stored[sync.uid][raid],
		"Manual sync retains local data when the snapshot is incomplete")
	accountsByID[73].friendTags = { 1, 8 }
	check(tags:HandoffLocalBlizzardTagsForFriend(sync) and writes[#writes] == "73:1,2,8" and not stored[sync.uid],
		"Explicit sync merges current tags before retiring local assignments")

	-- These contacts mix local-only, native and temporarily unavailable sources.
	do
		local character = { type = "wow", name = "Eve-AuditRealm", guid = "Player-81", uid = "wow_Eve-AuditRealm" }
		local alpha = contact(81, "Alpha#81", { 8 })
		local beta = contact(82, "Beta#82", { 2, 8 })
		local late = contact(83, "Late#83", { 8 })
		local targets = { character, alpha, beta, late, alpha }
		local private = assert(tags:CreateCustomTag("Hidden tag"))
		assert(tags:SetChipProfile(private, { section = "|roles" }))
		assert(tags:SetCustomTagForFriend(character, private, true))
		local hints, previousHints = 0, BFL.modules.FriendTagHints
		BFL.modules.FriendTagHints = { OnAssigned = function(_, friend, ids)
			check(friend ~= nil and #ids > 0, "The hint describes an assignment made by this click")
			hints = hints + 1
		end }
		accountsByID[83].friendTags = nil
		local add = tags:GetSelectionTagPlan(friends:GetSelectionTagOptions(targets), true)
		check(add.count == 4, "Select All counts each affected friend once across tag sources")
		accountsByID[83].friendTags = { 8 }
		local start = #writes
		refreshes = 0
		check(friends:ApplySelectionTags(targets, add) == 4 and refreshes == 1 and hints == 1,
			"Select All redraws once and emits one hint for both sources")
		check(#writes == start + 2 and writes[start + 1]:match("^81:") and writes[start + 2]:match("^82:"),
			"Only the two eligible accounts receive one native write each")
		for _, person in ipairs(targets) do
			local own = tags:GetCustomTagIdSetForFriend(person)
			check(own[tag] and own[keep] and (own[private] == true) == (person == character),
				"Select All applies visible custom tags and leaves hidden assignments alone")
		end
		for _, person in ipairs({ alpha, beta }) do
			local set = tags:GetBlizzardTagIdSetForFriend(person)
			check(set[raid] and set[pvp] and set[hidden], "Native writes merge both visible tags and retain hidden ones")
		end
		check(not tags:GetBlizzardTagIdSetForFriend(late)[raid], "A late snapshot cannot expand the native preview")
		local clearPlan = tags:GetSelectionTagPlan(friends:GetSelectionTagOptions(targets), false)
		check(clearPlan.count == 4, "Clear All counts unique affected contacts")
		refreshes = 0
		check(friends:ApplySelectionTags(targets, clearPlan) == 4 and refreshes == 1 and hints == 1,
			"Clear All redraws once without an assignment hint")
		check(#writes == start + 4 and writes[start + 3] == "81:8" and writes[start + 4] == "82:8",
			"Clear All keeps hidden native tags and writes each changed account once")
		for _, person in ipairs(targets) do
			local own = tags:GetCustomTagIdSetForFriend(person)
			check(not own[tag] and not own[keep] and (own[private] == true) == (person == character),
				"Clear All removes only visible custom assignments")
		end
		local empty = tags:GetSelectionTagPlan(friends:GetSelectionTagOptions(targets), false)
		check(empty.count == 0 and friends:ApplySelectionTags(targets, empty) == 0 and refreshes == 1 and hints == 1,
			"An empty plan has no side effects")
		BFL.modules.FriendTagHints = previousHints
	end

	-- A Battle.net contact can display a tag owned by an unselected WoW character.
	do
		local linked = contact(84, "Linked#84")
		linked.characterName, linked.realmName = "Ada", "AuditRealm"
		local otherFriend = contact(85, "Other#85")
		local pair = { linked, otherFriend }
		local assignments = env.BetterFriendlistDB.friendCustomTags
		local function linkedOption()
			for _, entry in ipairs(friends:GetSelectionTagOptions(pair)) do
				if entry.id == keep then return entry end
			end
			error("Missing inherited tag")
		end
		local choice = linkedOption()
		local inherited = menuItem(linked, "Keep")
		check(inherited.checked() and choice.linked and choice.count == 1 and choice.total == 2,
			"Linked tags count the same in the single and multi menus")
		check(friends:ApplySelectionOption(pair, "addTag", keep, choice.preview) == 1 and linkedOption().count == 2,
			"Fill adds a linked tag only where it is missing")
		check(not assignments[linked.uid] and assignments[otherFriend.uid][keep], "Fill does not clone inherited tags")
		check(friends:ApplySelectionOption(pair, "removeTag", keep, linkedOption().preview) == 1,
			"Remove only changes a directly owned tag")
		check(linkedOption().count == 1 and assignments[a.uid][keep] and not assignments[otherFriend.uid],
			"The unselected source remains tagged and visible in the menu count")
		inherited.func()
		check(inherited.checked() and assignments[a.uid][keep], "Clicking an inherited tag cannot uncheck it on its owner")
		menuItem(linked, "Raid team").func()
		check(assignments[linked.uid][tag] and not assignments[linked.uid][keep],
			"Editing another tag cannot copy a linked character tag onto the Battle.net account")
	end

	-- Forever is Mainline. A native Title Friend can be verified without a local note.
	BFL.IsForever = true
	env.Enum.BattleNetFriendLevel = { Title = 3 }
	local nativeTitle = { type = "bnet", uid = "bnet_53", bnetAccountID = 53, friendLevel = 3, isFriend = true,
		gameAccountInfo = { playerGuid = "Player-53" }, friendTags = {} }
	accountsByID[53] = env.CopyTable(nativeTitle)
	check(count("addTag", raid, { nativeTitle }) == 1 and count("addTag", tag, { nativeTitle }) == 0,
		"A Title Friend without a durable token only qualifies for native tags")
	apply("addTag", raid, 1, { nativeTitle })
	check(writes[#writes] == "53:2" and not stored[nativeTitle.uid], "No temporary ID persisted")
	accountsByID[53].gameAccountInfo.playerGuid = "Replacement"
	apply("removeTag", raid, 0, { nativeTitle })
	local replacement = accountsByID[53]
	check(not tags:GetBlizzardTagIdSetForFriend(replacement)[raid], "A reused ID cannot inherit a pending tag")
	apply("removeTag", raid, 0, { replacement })
end

-- Menus can close and the roster can change before a name or confirmation arrives.
do
	BFL.IsForever = false
	friends.friendsList = { a, b }
	env.C_BattleNet.GetAccountInfoByID = function(id) if id == b.bnetAccountID then return b end end
	local timestamps = { [a.uid] = 100, [b.uid] = 101 }
	env.BetterFriendlistDB.recentlyAddedTimestamps = timestamps
	BFL.modules.RecentlyAdded = {
		IsFriendRecentlyAdded = function(_, uid) return timestamps[uid] ~= nil end,
		GetTimestamp = function(_, uid) return timestamps[uid] end,
		RemoveFriend = function(_, uid) timestamps[uid] = nil end,
	}
	db:AddFriendToGroup(a.uid, other)
	db:AddFriendToGroup(b.uid, other)
	local reset, recent = friends:GetSelectionGroupRemovals(selected)
	check(reset.count == 2 and recent.count == 2, "Group actions count distinct contacts")
	local newer = create("After preview")
	db:AddFriendToGroup(b.uid, newer)
	timestamps[b.uid] = 150
	refreshes = 0
	check(friends:RemoveSelectionGroups(selected, reset) == 2 and refreshes == 1, "One refresh for a group reset")
	check(not db:IsFriendInGroup(a.uid, other) and not db:IsFriendInGroup(b.uid, other)
		and db:IsFriendInGroup(b.uid, newer), "A group reset preserves later memberships")
	check(friends:RemoveSelectionRecent(selected, recent) == 1 and not timestamps[a.uid] and timestamps[b.uid] == 150
		and refreshes == 2, "Only the previewed recent entries are removed")
	friends:CreateTagForSelection(selected)
	check(popup.spec == env.StaticPopupDialogs.BFL_FRIEND_TAGS_CREATE_SELECTION, "Use the selection name prompt")
	local uid = b.uid
	b.bnetAccountID = 78
	refreshes = 0
	popup.spec.OnAccept({ EditBox = { GetText = function() return "Created together" end } }, popup.data)
	local created
	for _, entry in ipairs(friends:GetSelectionTagOptions({ a })) do
		if entry.text == "Created together" then created = entry.id end
	end
	check(created and tags:GetCustomTagIdSetForFriend(a)[created] and refreshes == 1,
		"Creating and applying a custom tag redraws once")
	check(not (env.BetterFriendlistDB.friendCustomTags[uid] or {})[created], "A replaced contact cannot receive the new tag")
end

io.write("[OK] Friend selection actions: " .. checks .. " checks\n")
