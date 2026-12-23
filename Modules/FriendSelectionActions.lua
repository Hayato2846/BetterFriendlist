-- Group and tag actions shared by the friends list and Table.
local _, BFL = ...
local FriendsList = BFL:GetModule("FriendsList")
local Actions = BFL.FriendActions

-- The selection was checked when the menu opened. Recheck a Title Friend's
-- token against the roster once per batch, never persist a temporary account ID.
local function CollectMembers(self, selected, fresh, nativeTags)
	local members, seen = {}, {}
	local db = BFL:GetModule("DB")
	if self.settingsSample or not db then return members end
	for _, friend in ipairs(selected) do
		local identity = Actions.Capture(friend)
		if identity and not friend._isMock and not BFL:IsSecret(friend.uid) then
			local uid = friend.uid or self:GetFriendUID(friend)
			local key = identity.groupKey
			local valid = (identity.kind == "wow" and uid == self:GetFriendUID(friend))
				or (identity.tag and uid == "bnet_" .. identity.tag)
				or (nativeTags and identity.title and uid == "bnet_" .. identity.id)
			if key and uid == "bnet_" .. identity.id then
				valid = db:MatchesTitleFriendGroupActionKey(uid, key, fresh)
				fresh = false
			end
			if valid and uid and not seen[uid] then
				seen[uid] = true
				members[#members + 1] = { uid = uid, identity = identity, groupKey = key, friend = friend }
			end
		end
	end
	return members
end

local function SavedGroup(groups, db, id)
	if type(id) ~= "string" or id:match("^tag:") or id:match("^ruleset:") then return end
	local group = groups:Get(id)
	if group and not group.builtin and not group.ruleset and not group.virtualTagGroup
		and db:GetCustomGroup(id) then return group end
end

local function MenuTags()
	local tags = BFL:GetModule("FriendTags")
	local streamer = BFL.StreamerMode
	if tags and tags:CanDisplayTags("menu", nil, streamer and streamer:IsActive()) then
		return tags
	end
end

function FriendsList:GetSelectionGroupOptions(selected)
	local options = {}
	local members = CollectMembers(self, selected, false)
	if #members == 0 then return options end
	local groups, db = BFL:GetModule("Groups"), BFL:GetModule("DB")
	local counts, preview = {}, {}
	for _, member in ipairs(members) do
		local assigned = {}
		preview[member.uid] = assigned
		for _, id in ipairs(db:GetFriendGroups(member.uid, member.groupKey)) do
			if not assigned[id] then
				assigned[id] = true
				counts[id] = (counts[id] or 0) + 1
			end
		end
	end
	for _, group in ipairs(groups:GetDisplayOrder(groups:GetAll())) do
		if SavedGroup(groups, db, group.id) then
			options[#options + 1] = {
				id = group.id, text = group.name, count = counts[group.id] or 0, total = #members, preview = preview,
				iconProfile = group.icon and { iconType = "texture", iconValue = group.icon, texture = group.icon },
			}
		end
	end
	return options
end

function FriendsList:GetSelectionTagOptions(selected)
	local tags = MenuTags()
	if not tags then return {} end
	return tags:GetSelectionTagOptions(CollectMembers(self, selected, false, tags:AreBlizzardTagsEnabled()))
end

local function AssignGroup(members, id, add, preview, assigned)
	local db = BFL:GetModule("DB")
	local changed = 0
	for _, member in ipairs(members) do
		local updated
		local original = preview and preview[member.uid]
		if not preview or (original and (original[id] == true) ~= add) then
			if add then
				updated = db:AddFriendToGroup(member.uid, id, false, member.groupKey)
			else
				updated = db:RemoveFriendFromGroup(member.uid, id, false, member.groupKey)
			end
		end
		if updated then
			changed = changed + 1
			if assigned then assigned[member.uid] = member.identity end
		end
	end
	return changed
end

local function RefreshList()
	BFL:ForceRefreshFriendsList()
end

function FriendsList:ApplySelectionOption(selected, kind, id, preview, refresh)
	refresh = refresh or RefreshList
	if kind == "addTag" or kind == "removeTag" then
		local tags = MenuTags()
		if not tags then return 0 end
		local members = CollectMembers(self, selected, true, tags:AreBlizzardTagsEnabled())
		return tags:AssignSelectionTag(members, id, kind == "addTag", refresh, preview)
	end
	local members = CollectMembers(self, selected, true)
	if #members == 0 then return 0 end
	local changed = 0
	if kind == "addGroup" or kind == "removeGroup" then
		local groups, db = BFL:GetModule("Groups"), BFL:GetModule("DB")
		if not SavedGroup(groups, db, id) then return 0 end
		changed = AssignGroup(members, id, kind == "addGroup", preview)
	end
	if changed > 0 then refresh() end
	return changed
end

-- Confirmation and name-entry dialogs outlive the popup menu. Resolve only
-- the original contacts, even if a filter or a new selection has replaced it.
function FriendsList:ResolveSelectionSnapshot(snapshot)
	local result = {}
	for uid, friend in pairs(self:ResolveSelectionContacts(snapshot)) do
		if friend and Actions.Resolve(snapshot[uid], false, true) then
			result[#result + 1] = friend
		end
	end
	return result
end

function FriendsList:ApplySelectionTags(selected, plan)
	local tags = MenuTags()
	if not tags then return 0 end
	local members = CollectMembers(self, selected, true, tags:AreBlizzardTagsEnabled())
	return tags:AssignSelectionTags(members, plan.options, plan.enabled, RefreshList)
end

function FriendsList:CreateTagForSelection(selected)
	local tags = MenuTags()
	if not (tags and tags:IsEnabled()) then return end
	local snapshot = {}
	for _, member in ipairs(CollectMembers(self, selected, true)) do
		snapshot[member.uid] = member.identity
	end
	if not next(snapshot) then return end
	return BFL.ShowInputDialog("BFL_FRIEND_TAGS_CREATE_SELECTION", nil, nil, {
		create = function(name)
			if not MenuTags() or not tags:IsEnabled() then return end
			local current = self:ResolveSelectionSnapshot(snapshot)
			local members = CollectMembers(self, current, true)
			if #members > 0 then tags:CreateTagForMembers(name, members, RefreshList) end
		end,
	})
end

local function RecentTimestamp(recent, uid)
	if not recent or not recent:IsFriendRecentlyAdded(uid) then return end
	return recent:GetTimestamp(uid)
end

function FriendsList:GetSelectionGroupRemovals(selected)
	local db, groups, recent = BFL:GetModule("DB"), BFL:GetModule("Groups"), BFL:GetModule("RecentlyAdded")
	local all = { count = 0, members = {}, groups = {} }
	local added = { count = 0, members = {}, timestamps = {} }
	for _, member in ipairs(CollectMembers(self, selected, false)) do
		local uid = member.uid
		for _, id in ipairs(db:GetFriendGroups(uid, member.groupKey)) do
			if SavedGroup(groups, db, id) then
				if not all.members[uid] then
					all.count = all.count + 1
					all.members[uid], all.groups[uid] = member.identity, {}
				end
				all.groups[uid][id] = true
			end
		end
		local timestamp = RecentTimestamp(recent, uid)
		if timestamp then
			added.count = added.count + 1
			added.members[uid], added.timestamps[uid] = member.identity, timestamp
		end
	end
	return all, added
end

local function RemoveFromSelection(self, selected, preview, remove)
	local changed = 0
	for _, member in ipairs(CollectMembers(self, selected, true)) do
		local uid = member.uid
		if Actions.Same(member.identity, preview.members[uid]) and Actions.Resolve(member.identity, false, true)
			and remove(uid, member.groupKey) then
			changed = changed + 1
		end
	end
	if changed > 0 then RefreshList() end
	return changed
end

function FriendsList:RemoveSelectionGroups(selected, preview)
	local db, groups = BFL:GetModule("DB"), BFL:GetModule("Groups")
	return RemoveFromSelection(self, selected, preview, function(uid, key)
		-- Preserve any memberships added after the confirmation was opened.
		local original, keep = preview.groups[uid], {}
		local current = db:GetFriendGroups(uid, key)
		for _, id in ipairs(current) do
			if not original[id] or not SavedGroup(groups, db, id) then keep[#keep + 1] = id end
		end
		return #keep < #current and db:SetFriendGroups(uid, keep, false, key)
	end)
end

function FriendsList:RemoveSelectionRecent(selected, preview)
	local recent = BFL:GetModule("RecentlyAdded")
	return RemoveFromSelection(self, selected, preview, function(uid)
		local timestamp = RecentTimestamp(recent, uid)
		if not timestamp or timestamp ~= preview.timestamps[uid] then return false end
		recent:RemoveFriend(uid)
		return true
	end)
end

function FriendsList:CanCreateGroupForSelection(selected)
	return #CollectMembers(self, selected, false) > 0
end

function FriendsList:CreateGroupForSelection(selected)
	local snapshot = {}
	for _, member in ipairs(CollectMembers(self, selected, true)) do
		snapshot[member.uid] = member.identity
	end
	if not next(snapshot) then return end
	return BFL.ShowInputDialog("BETTER_FRIENDLIST_CREATE_GROUP_AND_ADD_FRIEND", nil, nil, { selection = snapshot })
end

function FriendsList:CommitSelectionGroup(name, snapshot)
	local current = self:ResolveSelectionSnapshot(snapshot)
	local members = CollectMembers(self, current, true)
	if #members == 0 then return false end
	local created, id = BFL:GetModule("Groups"):Create(name)
	if not created then return false, id end
	local assigned = {}
	AssignGroup(members, id, true, nil, assigned)
	self:SyncGroups()
	BFL:ForceRefreshFriendsList()
	local hints = BFL:GetModule("NewGroupHints")
	if hints then hints:OnCreated(self, assigned) end
	return true, id
end
