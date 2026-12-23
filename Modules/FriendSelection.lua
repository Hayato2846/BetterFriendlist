-- Selection belongs to contacts, not pooled roster entries or the buttons displaying them.
local _, BFL = ...
local FriendsList = BFL:GetModule("FriendsList")
local Actions, Notes = BFL.FriendActions, BFL.FriendNotes
local EMPTY = {}

local function UID(self, friend)
	if not Notes.IsReadableTable(friend) or BFL:IsSecret(friend.uid) then return end
	local uid = friend.uid or self:GetFriendUID(friend)
	if Notes.IsReadableString(uid) and uid ~= "" then return uid end
end

-- The provider also includes rows outside the viewport. Optimized group toggles
-- can replace it without rebuilding the cached display list.
local function Display(self, rows)
	if rows then return ipairs(rows) end
	if self.classicDisplayList then return ipairs(self.classicDisplayList) end
	local box = self.scrollBox
	local provider = box and box.GetDataProvider and box:GetDataProvider()
	if provider then return provider:Enumerate() end
	return ipairs(self.activeProviderDisplayList or EMPTY)
end

function FriendsList:IsFriendSelected(uid)
	return self.friendSelection ~= nil and Notes.IsReadableString(uid) and self.friendSelection.members[uid] ~= nil
end

function FriendsList:GetSelectionCount()
	return self.friendSelection and self.friendSelection.count or 0
end

-- Build a short-lived lookup only for contacts we need to check. Roster tables
-- can be replaced, or reused for a different contact, between input and repaint.
function FriendsList:ResolveSelectionContacts(members)
	local current = {}
	for _, friend in ipairs(self.friendsList or EMPTY) do
		local uid = UID(self, friend)
		if uid and members[uid] then
			if current[uid] ~= nil then
				current[uid] = false -- ambiguous roster identity
			elseif Actions.Same(members[uid], Actions.Capture(friend)) then
				current[uid] = friend
			else
				current[uid] = false
			end
		end
	end
	return current
end

local function Verify(self, state, rows)
	local current = self:ResolveSelectionContacts(state.members)
	local valid, friends = {}, {}
	local anchored = false
	for _, data in Display(self, rows) do
		local uid = UID(self, data.friend)
		local friend = current[uid]
		if friend and (friend == data.friend or Actions.Same(state.members[uid], Actions.Capture(data.friend))) then
			if not valid[uid] then
				valid[uid] = state.members[uid]
				friends[#friends + 1] = friend
			end
			if uid == state.anchor and data.groupId == state.group then anchored = true end
		end
	end
	state.members, state.count = valid, #friends
	if not anchored then state.anchor, state.group = nil, nil end
	return friends
end

function FriendsList:GetSelectedFriends()
	if not self.friendSelection then return {} end
	return Verify(self, { members = self.friendSelection.members })
end

local function Publish(self, state, button)
	local previous = self.selectedButton
	self.friendSelection = state and state.count > 0 and state or nil
	self.selectedFriend, self.selectedButton = nil, nil
	self.selectedFriendUID, self.selectedFriendAction = nil, nil
	if state and state.count == 1 then
		self.selectedFriendUID, self.selectedFriendAction = next(state.members)
	end

	if previous then self:SetButtonSelectionVisual(previous, false) end
	local box = self.scrollBox
	local rows = self.classicButtonPool or (box and box.GetFrames and box:GetFrames())
	for _, row in ipairs(rows or EMPTY) do
		if row.friendData then
			local selected = self:IsFriendSelected(row.bflGroupActionUID)
			if row.bflSelected ~= selected then self:SetButtonSelectionVisual(row, selected) end
			if selected and self.selectedFriendUID then self.selectedButton = row end
		end
	end
	if button then
		local selected = self:IsFriendSelected(button.bflGroupActionUID)
		if button.bflSelected ~= selected then self:SetButtonSelectionVisual(button, selected) end
		if selected and self.selectedFriendUID then self.selectedButton = button end
	end
	self:UpdateSendMessageButton()
	if self.UpdateSelectionRouting then self:UpdateSelectionRouting() end
end

function FriendsList:ResetFriendSelection()
	Publish(self, nil)
end

function FriendsList:ReconcileFriendSelection(rows)
	local state = self.friendSelection
	if not state then return end
	-- A checkbox can move contacts into a collapsed group or out of a tag
	-- filter. The open menu validates against the roster, then reconciles
	-- visible rows once when it closes.
	if state.menu then return end
	local count = state.count
	Verify(self, state, rows)
	if state.count ~= count then Publish(self, state) end
end

local function AddRange(self, state, uid, group)
	local entries, first, last = {}, nil, nil
	for _, data in Display(self) do
		if data.friend then
			entries[#entries + 1] = data
			local key = UID(self, data.friend)
			if key == state.anchor and data.groupId == state.group
				and Actions.Same(self.friendSelection.members[key], Actions.Capture(data.friend)) then
				first = #entries
			end
			if key == uid and data.groupId == group then last = #entries end
		end
	end
	if not first or not last then return false end
	for i = math.min(first, last), math.max(first, last) do
		local friend = entries[i].friend
		local key = UID(self, friend)
		if key and not state.members[key] then state.members[key] = Actions.Capture(friend) end
	end
	return true
end

-- Only a plain, successful single selection may trigger click-to-whisper.
function FriendsList:HandleSelectionClick(button, ctrl, shift)
	local uid = UID(self, button.friendData)
	local action = button.bflFriendAction
	if not uid or uid ~= button.bflGroupActionUID or not action
		or not Actions.Same(action, Actions.Capture(button.friendData)) then
		return false
	end
	local old = self.friendSelection
	local state = { members = {} }
	if old then
		if ctrl then
			for key, saved in pairs(old.members) do state.members[key] = saved end
		end
		state.anchor, state.group = old.anchor, old.group
	end
	local range = shift and state.anchor and AddRange(self, state, uid, button.groupId)
	local deselect = not shift and old and (ctrl or old.count == 1) and Actions.Same(old.members[uid], action)
	if deselect then
		state.members[uid] = nil
		if state.anchor == uid then state.anchor, state.group = nil, nil end
	else
		state.members[uid] = action
		if not range then state.anchor, state.group = uid, button.groupId end
	end
	Verify(self, state)
	if (range and not state.anchor) or (not deselect and not state.members[uid]) then
		self:ReconcileFriendSelection()
		return false
	end
	Publish(self, state, button)
	return not ctrl and not shift and not deselect
end
