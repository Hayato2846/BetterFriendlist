-- The action bar and selected rows share the same verified selection menu.
local _, BFL = ...
local FriendsList = BFL:GetModule("FriendsList")

local function CountLabel(label, amount, total)
	return string.format(BFL.L.FRIEND_SELECTION_COUNT, label, amount, total)
end

local function ConfirmSelection(text, count, accept)
	if count < 1 then return end
	local key = "BFL_FRIEND_SELECTION_CONFIRM"
	StaticPopupDialogs[key] = StaticPopupDialogs[key] or {
		text = "%s", button1 = ACCEPT, button2 = CANCEL, timeout = 0, whileDead = true, hideOnEscape = true,
		OnAccept = function(_, callback) callback() end,
	}
	StaticPopup_Show(key, string.format(text, count), nil, accept)
end

local function AddAction(children, label, action)
	local item = { text = label, func = action }
	children[#children + 1] = item
	return item
end

local function SetAvailable(item, available)
	item.disabled = not available
	if item.setEnabled then item.setEnabled(available) end
end

local function AddTagActions(self, parent, options, info, current)
	local L, tags = BFL.L, BFL:GetModule("FriendTags")
	local children = parent.children
	local function Bulk(enabled, prompt)
		local selected = current()
		if not selected then return end
		local plan = tags:GetSelectionTagPlan(options, enabled)
		local targets = {}
		for _, friend in ipairs(selected) do
			local uid = friend.uid or self:GetFriendUID(friend)
			targets[uid] = BFL.FriendActions.Capture(friend)
		end
		ConfirmSelection(prompt, plan.count, function()
			self:ApplySelectionTags(self:ResolveSelectionSnapshot(targets), plan)
		end)
	end
	local add, remove
	if #options > 0 then
		add = AddAction(children, L.FRIEND_TAGS_SELECT_ALL, function() Bulk(true, L.FRIEND_SELECTION_CONFIRM_ADD_TAGS) end)
		remove = AddAction(children, L.FRIEND_TAGS_CLEAR_ALL, function() Bulk(false, L.FRIEND_SELECTION_CONFIRM_REMOVE_TAGS) end)
		add.dynamicEnabled, remove.dynamicEnabled = true, true
	end
	parent.dynamicLabel = true
	return function(updated)
		options = updated
		local count = 0
		for _, option in ipairs(updated) do
			if option.count > 0 then count = count + 1 end
		end
		parent.text = info.showCount and count > 0 and string.format(L.FRIEND_TAGS_MENU_TITLE_COUNT, count)
			or L.FRIEND_TAGS_MENU_TITLE
		if add then
			SetAvailable(add, tags:GetSelectionTagPlan(options, true).count > 0)
			SetAvailable(remove, tags:GetSelectionTagPlan(options, false).count > 0)
		end
	end
end

local function AddGroupActions(self, parent, selected, current, options)
	local children, L = parent.children, BFL.L
	parent.text = L.MENU_GROUPS
	if self:CanCreateGroupForSelection(selected) then
		AddAction(children, L.MENU_CREATE_GROUP, function()
			local friends = current()
			if friends then self:CreateGroupForSelection(friends) end
		end)
	end
	local all, recent = self:GetSelectionGroupRemovals(selected)
	local remove
	if all.count > 0 or #options > 0 then
		remove = AddAction(children, L.MENU_REMOVE_ALL_GROUPS, function()
			if not current() then return end
			local preview = all
			ConfirmSelection(L.FRIEND_SELECTION_CONFIRM_REMOVE_GROUPS, preview.count, function()
				self:RemoveSelectionGroups(self:ResolveSelectionSnapshot(preview.members), preview)
			end)
		end)
		remove.dynamicEnabled = true
	end
	if recent.count > 0 then
		AddAction(children, L.MENU_REMOVE_RECENTLY_ADDED, function()
			local friends = current()
			if friends then self:RemoveSelectionRecent(friends, recent) end
		end)
	end
	return function(_, friends)
		if friends then all = self:GetSelectionGroupRemovals(friends) end
		if remove then SetAvailable(remove, all.count > 0) end
	end
end

function FriendsList:OpenSelectionMenu(row)
	local state = self.friendSelection
	if not state or state.count < 2 then return false end
	if not self.selectionBar or row ~= self.selectionBar.actions then
		local uid = row.bflGroupActionUID
		if not self:IsFriendSelected(uid) then
			self:ClearSelection()
			return false
		end
		-- Ignore a stale click without falling through to an individual social action.
		local actions = BFL.FriendActions
		if not actions.Same(state.members[uid], row.bflFriendAction)
			or not actions.Same(row.bflFriendAction, actions.Capture(row.friendData)) then return true end
	end

	local total = state.count
	local session, closed
	local function CurrentSelection()
		-- A menu callback may outlive its row, a roster refresh or the selection itself.
		if closed or self.friendSelection ~= state or state.count ~= total then return end
		if session then
			if state.menu ~= session then return end
			local contacts = self:ResolveSelectionContacts(state.members)
			local result = {}
			for uid in pairs(state.members) do
				if not contacts[uid] then return end
				result[#result + 1] = contacts[uid]
			end
			return result
		end
		local current = self:GetSelectedFriends()
		if #current == total then return current end
	end
	local selected = CurrentSelection()
	if not selected then
		self:ReconcileFriendSelection()
		return true
	end

	local L = BFL.L
	local invitable, plan, skipped = self:InviteSelectedFriends(selected, true)
	local items = {
		{ type = "title", text = string.format(L.FRIEND_SELECTION_TITLE, total) },
		{
			text = CountLabel(INVITE or PARTY_INVITE or L.GUILD_BROKER_MENU_INVITE, invitable, total),
			disabled = invitable == 0,
			func = function()
				local current = CurrentSelection()
				if current and invitable > 0 then
					local visible = self:GetSelectedFriends()
					if #visible ~= total then return end
					local sent = self:InviteSelectedFriends(visible, false, plan)
					if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(string.format(L.SELECTION_DISPATCHED, sent, total - sent)) end
				end
			end,
		},
	}

	if skipped then
		for _, reason in ipairs({ "capacity", "ambiguous", "unavailable" }) do
			if skipped[reason] > 0 then
				items[#items + 1] = { type = "title", text = string.format(L["SELECTION_SKIP_" .. reason:upper()], skipped[reason]) }
			end
		end
	end

	local function AddOptions(kind, getter)
		local options, info = getter(self, selected)
		local isTag = kind == "Tag"
		if isTag and not info then return end
		local children, entries, section = {}, {}, nil
		local parent = { children = children, scrollHeight = isTag and 320 or 300 }
		local updateActions
		if isTag then
			updateActions = AddTagActions(self, parent, options, info, CurrentSelection)
		else
			updateActions = AddGroupActions(self, parent, selected, CurrentSelection, options)
			if #children > 0 and #options > 0 then children[#children + 1] = { type = "divider" } end
		end
		updateActions(options)
		local function Update(entry, option)
			entry.option = option
			entry.text = string.format("%s (%d/%d)", option.text, option.count, option.total)
			entry.iconProfile = option.iconProfile
			entry.tooltip = L.FRIEND_SELECTION_TOGGLE_HINT
			if option.linked then entry.tooltip = entry.tooltip .. "\n\n" .. L.FRIEND_SELECTION_LINKED_TAG_HINT end
		end
		local function Toggle(entry)
			local current = CurrentSelection()
			if not current then return MenuResponse and MenuResponse.CloseAll end
			local option = entry.option
			local remove = option.count == option.total or IsShiftKeyDown()
			local action = (remove and "remove" or "add") .. kind
			-- The action refreshes the list once after applying the whole selection.
			self:ApplySelectionOption(current, action, option.id, option.preview)
			-- A partial write or a changed account can leave some boxes mixed.
			-- Read back actual assignments and renew the scope for the next click.
			current = CurrentSelection()
			if not current then return MenuResponse and MenuResponse.CloseAll end
			local updated = getter(self, current)
			if #updated ~= #options then return MenuResponse and MenuResponse.CloseAll end
			for i, value in ipairs(updated) do
				if value.id ~= options[i].id then return MenuResponse and MenuResponse.CloseAll end
				Update(entries[i], value)
			end
			updateActions(updated, current)
			return MenuResponse and MenuResponse.Refresh
		end
		for i, option in ipairs(options) do
			if option.sectionId and option.sectionId ~= section then
				if #children > 0 then children[#children + 1] = { type = "divider" } end
				children[#children + 1] = { type = "title", text = option.section }
				section = option.sectionId
			end
			local entry = {
				type = "checkbox", keepShownOnClick = true,
				tooltipIsWarning = false,
			}
			Update(entry, option)
			entry.checked = function() return entry.option.count == entry.option.total end
			entry.mixed = function() return entry.option.count > 0 and not entry.checked() end
			entry.func = function() return Toggle(entry) end
			entries[i] = entry
			children[#children + 1] = entry
		end
		if isTag and info.custom then
			if info.emptyCustom then
				if #children > 0 then children[#children + 1] = { type = "divider" } end
				children[#children + 1] = { type = "title", text = L.FRIEND_TAGS_NO_CUSTOM_TAGS }
			end
			if #children > 0 then children[#children + 1] = { type = "divider" } end
			AddAction(children, L.FRIEND_TAGS_CREATE_CUSTOM, function()
				local current = CurrentSelection()
				if current then self:CreateTagForSelection(current) end
			end)
			AddAction(children, L.FRIEND_TAGS_MANAGE, function()
				if CurrentSelection() then BFL:GetModule("FriendTags"):OpenTagManager() end
			end)
		end
		if #children > 0 then items[#items + 1] = parent end
	end
	items[#items + 1] = { type = "divider" }
	AddOptions("Tag", self.GetSelectionTagOptions)
	AddOptions("Group", self.GetSelectionGroupOptions)
	if items[#items].type ~= "divider" then items[#items + 1] = { type = "divider" } end
	items[#items + 1] = {
		text = L.FRIEND_SELECTION_CLEAR,
		func = function()
			if not closed and self.friendSelection == state then self:ClearSelection() end
		end,
	}
	local owner = BetterFriendsFrame and BetterFriendsFrame.ScrollFrame or row
	local _, menu = BFL.OpenSimpleContextMenu(owner, "BFLFriendSelectionDropdown", items)
	if menu and menu.SetClosedCallback then
		-- A refresh can move or hide rows. Keep targeting the original contacts
		-- until the menu closes, then reconcile the selection with visible rows.
		session = {}
		state.menu = session
		menu:SetClosedCallback(function()
			closed = true
			if state.menu == session then state.menu = nil end
			if self.friendSelection == state then self:ReconcileFriendSelection() end
		end)
	end
	return true
end

-- Lazily cover the normal action row, leaving all roster rows and their scroll range intact.
function FriendsList:UpdateSelectionBar()
	local frame = BetterFriendsFrame
	local list = frame and frame.ScrollFrame
	local count = self:GetSelectionCount()
	local bar = self.selectionBar
	if count < 2 or not list or not list.HookScript then
		if bar then bar:Hide() end
		return
	end
	if not bar then
		bar = CreateFrame("Frame", nil, frame)
		self.selectionBar = bar
		bar:SetFrameLevel(frame:GetFrameLevel() + 40)
		bar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 6, 6)
		bar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 6)
		bar:SetHeight(38)
		bar:EnableMouse(true)
		local bg = bar:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(0.08, 0.08, 0.09, 1)
		local function Button(label, anchor, click)
			local button = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
			button:SetText(label)
			button:SetSize(math.max(82, button:GetFontString():GetStringWidth() + 20), 24)
			button:SetPoint("RIGHT", anchor, anchor == bar and "RIGHT" or "LEFT", -6, 0)
			button:SetScript("OnClick", click)
			return button
		end
		bar.clear = Button(BFL.L.SELECTION_CLEAR_SHORT, bar, function() self:ClearSelection() end)
		bar.actions = Button(BFL.L.SELECTION_ACTIONS, bar.clear, function(button) self:OpenSelectionMenu(button) end)
		bar.label = bar:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
		bar.label:SetPoint("LEFT", 10, 0)
		bar.label:SetPoint("RIGHT", bar.actions, "LEFT", -4, 0)
		bar.label:SetJustifyH("LEFT")
		list:HookScript("OnHide", function() bar:Hide() end)
		list:HookScript("OnShow", function() self:UpdateSelectionBar() end)
	end
	bar.label:SetText(string.format(BFL.L.SELECTION_SHORT, count))
	bar:SetShown(list:IsVisible())
end

-- Leave Escape to the active editor, popup or menu until it closes.
function BFL.ConsumeFriendSelectionEscape()
	if not FriendsList.friendSelection or InCombatLockdown() then return false end
	local frame = BetterFriendsFrame
	if not frame or not frame.ScrollFrame or not frame.ScrollFrame:IsVisible() then return false end
	if GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() then return false end
	local manager = Menu and Menu.GetManager and Menu.GetManager()
	if manager and manager.GetOpenMenu and manager:GetOpenMenu() then return false end
	if DropDownList1 and DropDownList1:IsShown() then return false end
	if StaticPopup_Visible and StaticPopup_Visible("BETTER_FRIENDLIST_CREATE_GROUP") then return false end
	if BFLInputDialog and BFLInputDialog:IsShown() then return false end
	FriendsList:ClearSelection()
	return true
end

local escape
function FriendsList:UpdateSelectionRouting()
	self:UpdateSelectionBar()
	local native = BFL:GetModule("NativeFriendMenu")
	if native and native.RefreshSelectionRouting then native:RefreshSelectionRouting(self) end
	-- Forever already dispatches Escape locally. On other clients keep the
	-- listener off the keyboard path unless friends are selected.
	if BFL.IsForever or not BetterFriendsFrame then return end
	if InCombatLockdown() then
		BFL.pendingFriendSelectionRouting = true
		return
	end
	BFL.pendingFriendSelectionRouting = nil
	if not escape and self.friendSelection then
		escape = CreateFrame("Frame", nil, BetterFriendsFrame)
		escape:EnableKeyboard(true)
		escape:SetScript("OnKeyDown", function(owner, key)
			if not InCombatLockdown() then
				local consumed = key == "ESCAPE" and BFL.ConsumeFriendSelectionEscape()
				owner:SetPropagateKeyboardInput(not consumed)
			end
		end)
	end
	if escape then
		escape:SetPropagateKeyboardInput(true)
		escape:SetShown(self.friendSelection ~= nil)
	end
end
