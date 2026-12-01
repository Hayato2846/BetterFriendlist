local _, BFL = ...
if not BFL.IsForever then return end

local Gamepad = BFL:RegisterModule("ForeverGamepad", {
	panels = {},
	panelHandlers = {},
	dialogBookmarks = {},
	sectionSelections = {},
	hookedPanels = setmetatable({}, { __mode = "k" }),
})
local SETTING = "foreverGamepadEnabled"
local RADIAL_CLOSED = "Gamepad.HideMainMenu"
local MENU_SHOWN, MENU_CLOSED = "MenuProxy.OnShow", "MenuProxy.OnClose"
local friendBindings = {
	{ key = GAMEPAD_FACE_LEFT, button = "BetterFriendlistGamepadWhisperButton", action = "WhisperSelectedFriend", mask = 1 },
	{ key = GAMEPAD_FACE_TOP, button = "BetterFriendlistGamepadInviteButton", action = "InviteSelectedFriend", mask = 2 },
	{ key = GAMEPAD_STICK_RIGHT_PRESS, button = "BetterFriendlistGamepadMoreActionsButton", action = "OpenSelectedFriendActions", mask = 4 },
}
local function IsRestricted()
	if InCombatLockdown() then return true end
	local restriction = Enum and Enum.AddOnRestrictionType and Enum.AddOnRestrictionType.Combat
	return restriction and C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive
		and C_RestrictedActions.IsAddOnRestrictionActive(restriction)
end

local function GetManager()
	return GamepadMode and GamepadMode.FrameControlsManager
end

local function HasNavigation()
	local manager = GetManager()
	return manager and manager.FrameShown and manager.FrameHidden and manager.GetActiveFrame
		and SmartNavigation and SmartNavigation.GetActiveFrame and SmartNavigation.GetCurrentButton
		and SmartNavigation.IsCursorHidden and SmartNavigation.SetTargetButtonForFrame
		and SmartNavigation.HandlePanelOpen and SmartNavigation.ShowCursor
		and SmartNavigation.RefreshButtonGroups and InputUtil and InputUtil.IsGamepadUIEnabled
end

local function IsVisible(frame)
	return frame and frame.IsVisible and frame:IsVisible()
end

local function IsModernOpen()
	local ui = BFL:GetModule("FriendsUI")
	return IsVisible(BetterFriendsFrame) and ui and ui:IsModernActive()
end

local function CanFocus(button)
	return IsVisible(button) and (not button.IsEnabled or button:IsEnabled())
end

local function DescendsFrom(frame, parent)
	while frame do
		if frame == parent then return true end
		if not frame.GetParent then return false end
		frame = frame:GetParent()
	end
	return false
end

local function HasRootFocus(manager, root)
	if manager:GetActiveFrame() ~= root or SmartNavigation:GetActiveFrame() ~= root then return false end
	if SmartNavigation.IsCursorHidden and SmartNavigation:IsCursorHidden() then return false end
	local button = SmartNavigation:GetCurrentButton()
	return CanFocus(button) and DescendsFrom(button, root)
end

local function ReadableTable(value)
	return not BFL:IsSecret(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
end

local function ReadKey(record, key)
	if not ReadableTable(record) then return end
	local value = record[key]
	if not BFL:IsSecret(value) and (type(value) == "string" or type(value) == "number") then return value end
end

local function RowKey(data)
	if not ReadableTable(data) then return end
	local key = ReadKey(data.friend, "uid") or ReadKey(data.characterData, "guid")
		or ReadKey(data.member, "guid") or ReadKey(data.member, "fullName")
		or ReadKey(data.info, "fullName") or ReadKey(data, "guid") or ReadKey(data, "inviteID")
		or ReadKey(data, "bnetAccountID") or ReadKey(data, "groupId")
	return key, ReadKey(data, "groupId"), ReadKey(data, "buttonType")
end

local rowControls = { "AcceptButton", "DeclineButton", "CollapseButton", "PartyButton", "travelPassButton" }

local function CaptureRow(button, control)
	local row, scrollBox
	local parent = button
	while parent do
		if parent.GetElementData and not row then row = parent end
		if parent.GetDataProvider and parent.ScrollToElementDataByPredicate then
			scrollBox = parent
			break
		end
		parent = parent:GetParent()
	end
	if not (row and scrollBox) then return end
	local data = row:GetElementData()
	local key, group, kind = RowKey(data)
	if not ReadableTable(data) then return end
	local reference = { row = row, scrollBox = scrollBox, data = data, key = key, group = group, kind = kind }
	for _, role in ipairs(rowControls) do
		if row[role] == control then
			reference.role = role
			break
		end
	end
	return reference
end

local function MatchesRow(reference, data)
	if not ReadableTable(data) then return false end
	if reference.key == nil then return reference.data == data end
	local key, group, kind = RowKey(data)
	return key == reference.key and group == reference.group and kind == reference.kind
end

function Gamepad:IsActive()
	return self.enabled and not IsRestricted() and HasNavigation() and InputUtil.IsGamepadUIEnabled()
		and IsModernOpen()
end

function Gamepad:CanUsePanel(panel)
	return self:IsActive() and IsVisible(panel) and GetManager():GetActiveFrame() == panel
end

function Gamepad:UsesLocalSearch()
	return self.enabled and InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
end

local function GetOrderedTabs(ui)
	local tabs = {}
	for _, sectionID in ipairs(ui:GetFriendTabOrder()) do
		for _, tab in ipairs(ui.sideTabs or {}) do
			if tab.sectionID == sectionID and CanFocus(tab) then
				tabs[#tabs + 1] = tab
				break
			end
		end
	end
	return tabs
end

function Gamepad:GetSelectedTab()
	local ui = BFL:GetModule("FriendsUI")
	if not ui then return end
	local section = ui:GetSelectedSection()
	local tabs = GetOrderedTabs(ui)
	for _, tab in ipairs(tabs) do
		if tab.sectionID == section then return tab end
	end
	return tabs[1]
end

local function FindListControl(scrollBox, pick)
	if not IsVisible(scrollBox) or not scrollBox.FindFrameByPredicate then return end
	if scrollBox.GetView and not scrollBox:GetView() then return end
	local control
	scrollBox:FindFrameByPredicate(function(row)
		local candidate = row
		if pick then candidate = pick(row) end
		if CanFocus(candidate) and candidate:IsObjectType("Button") then
			control = candidate
			return true
		end
	end)
	return control
end

local function FindFriendsRow(preferFriend)
	local friends = BFL:GetModule("FriendsList")
	local scrollBox = friends and friends.scrollBox
	local row = preferFriend and FindListControl(scrollBox, function(frame)
		if ReadableTable(frame.friendData) then return frame end
	end)
	return row or FindListControl(scrollBox)
end

function Gamepad:FocusControl(panel, target)
	local selected = self.selected
	SmartNavigation:SetTargetButtonForFrame(panel, target)
	if self.selected == selected and SmartNavigation:GetCurrentButton() == target then
		self:SelectControl(panel, target)
	end
end

local function FindNavigationSearch(frame)
	local header = frame.FriendsTabHeader
	local search = header and header.SearchBox
	if CanFocus(search) then return search end
end

local function FindSectionEntry(ui, frame, section)
	if section == "friends" then
		return FindFriendsRow(true) or FindNavigationSearch(frame)
	elseif section == "friend_requests" then
		local requests = ui.root and ui.root.RequestsFrame
		return FindListControl(requests and requests.ScrollBox, function(row)
			if CanFocus(row.AcceptButton) then return row.AcceptButton end
			if CanFocus(row.DeclineButton) then return row.DeclineButton end
		end)
	elseif section == "recent_allies" then
		local recent = frame.RecentAlliesFrame
		return FindListControl(recent and recent.ScrollBox, function(row)
			if row.PartyButton then return row end
		end)
	elseif section == "who" then
		local who = frame.WhoFrame
		return who and (FindListControl(who.ScrollBox) or who.EditBox)
	elseif section == "guild" then
		local guild = frame.GuildFrame
		return guild and (FindListControl(guild.ScrollBox) or guild.SearchBox)
	elseif section == "quick_join" then
		local quickJoin = frame.QuickJoinFrame
		local inset = quickJoin and quickJoin.ContentInset
		local container = inset and inset.ScrollBoxContainer
		return FindListControl(container and container.ScrollBox or inset and inset.ScrollBox)
	elseif section == "recruit_a_friend" then
		local recruit = frame.RecruitAFriendFrame
		local list = recruit and recruit.RecruitList
		return FindListControl(list and list.ScrollBox) or frame.bflModernRecruitmentButton or frame.RecruitmentButton
	elseif section == "raid" then
		local controls = frame.RaidFrame and frame.RaidFrame.ControlPanel
		return controls and controls.RaidInfoButton
	end
end

local function SetNavigationOverride(selection, direction, target)
	if not direction or not target or not SmartNavigation_AddJumpNavigationOverride
		or not SmartNavigation_ClearJumpNavigationOverridesInDirection
	then return end
	selection.directions = selection.directions or {}
	selection.directions[direction] = true
	SmartNavigation_AddJumpNavigationOverride(selection.button, direction, target)
end

local function ClearNavigationOverrides(selection)
	for direction in pairs(selection.directions) do
		SmartNavigation_ClearJumpNavigationOverridesInDirection(selection.button, direction)
	end
end

function Gamepad:QueueListFocus(selection, target, data)
	if self.listFocusTimer then return true end
	self.listFocusTimer = C_Timer.NewTimer(0, function()
		self.listFocusTimer = nil
		local panel = selection.panel
		if self.selected ~= selection or not self:CanUsePanel(panel) then return end
		if data then
			local scrollBox = target
			local index = scrollBox:FindElementDataIndex(data)
			target = nil
			if index then
				scrollBox:ScrollToNearest(index, nil, true)
				target = scrollBox:FindFrame(data)
			end
		elseif type(target) == "function" then
			target = target()
		end
		if CanFocus(target) then
			self:FocusControl(panel, target)
		else
			self:RestoreSelection(panel, selection)
		end
	end)
	return true
end

function Gamepad:MoveInFriendsList(selection, friends, step)
	if self.selected ~= selection or not self:CanUsePanel(selection.panel) then return end
	local reference = selection.row
	local scrollBox = reference and reference.scrollBox
	if not scrollBox or scrollBox ~= friends.scrollBox or not scrollBox.FindElementDataIndex then return end
	local data = reference.row:GetElementData()
	local index = MatchesRow(reference, data) and scrollBox:FindElementDataIndex(data)
	if not index then
		self:RequestRefresh(true)
		return true
	end
	local lastIndex = step < 0 and 1 or scrollBox:GetDataProviderSize()
	for nextIndex = index + step, lastIndex, step do
		local nextData = scrollBox:FindElementData(nextIndex)
		if friends:GetGamepadRowKind(nextData) then
			return self:QueueListFocus(selection, scrollBox, nextData)
		end
	end
	if step < 0 then
		local tableView = BFL:GetModule("TableView")
		local header = tableView and tableView.GetVisibleGamepadHeader and tableView:GetVisibleGamepadHeader(scrollBox)
		local target = header or FindNavigationSearch(selection.panel)
		if target then return self:QueueListFocus(selection, target) end
	end
end

function Gamepad:GetContextMenuOwner(owner)
	local root = BetterFriendsFrame
	if not self:IsActive() or BFL:IsSecret(owner) or not DescendsFrom(owner, root) or owner == root then return end
	if not self.menuAnchor then self.menuAnchor = CreateFrame("Frame", nil, root) end
	-- The row can leave the ScrollBox pool while a menu is open. Anchor its
	-- geometry without inheriting its visibility or its click handlers.
	self.menuAnchor:ClearAllPoints()
	self.menuAnchor:SetAllPoints(owner)
	return self.menuAnchor
end

local function GetOpenNativeMenu()
	local manager = Menu and Menu.GetManager and Menu.GetManager()
	return manager and manager.GetOpenMenu and manager:GetOpenMenu()
end

function Gamepad:OwnsMenu(menu)
	if BFL:IsSecret(menu) or not menu or not menu.GetOwnerRegion then return false end
	local owner = menu:GetOwnerRegion()
	return not BFL:IsSecret(owner) and DescendsFrom(owner, BetterFriendsFrame)
end

function Gamepad:GetRootActionSelection()
	local root, selected = BetterFriendsFrame, self.selected
	if not selected or selected.panel ~= root or self.pendingRootReturn
		or not self:CanUsePanel(root) or not HasRootFocus(GetManager(), root)
		or SmartNavigation:GetCurrentButton() ~= selected.button
		or IsVisible(GamepadRadial)
		or (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus())
	then return end
	local menu = GetOpenNativeMenu()
	if BFL:IsSecret(menu) or menu then return end
	local actions = BFL:GetModule("ForeverGamepadMenu")
	if actions and actions:IsOpen(root) then return end
	return selected
end

function Gamepad:GetFriendActionSelection()
	local selected = self:GetRootActionSelection()
	if not selected or not selected.friend then return end
	local reference = selected.row
	local friend = reference.row.friendData
	if CanFocus(reference.row) and not BFL:IsSecret(friend) and friend == selected.friend
		and MatchesRow(reference, reference.row:GetElementData())
	then return selected end
end

function Gamepad:GetRaidActionSelection()
	local selected = self:GetRootActionSelection()
	if not selected or not selected.raidMember or self.raidMenu
		or BFL:GetModule("FriendsUI"):GetSelectedSection() ~= "raid"
	then return end
	local raid = BFL:GetModule("RaidFrame")
	local unit, index, name = raid:GetRaidMenuUnit(selected.button)
	if unit and name == selected.raidMember then return selected, unit, index end
end

function Gamepad:CreateRaidMenuButton()
	if not RaidGroupButton_OpenMenu and C_AddOns and C_AddOns.LoadAddOn then
		pcall(C_AddOns.LoadAddOn, "Blizzard_RaidUI")
	end
	if type(RaidGroupButton_OpenMenu) ~= "function" or not RegisterStateDriver then return end
	local button = CreateFrame("Button", "BetterFriendlistGamepadRaidMenuButton", UIParent,
		"SecureActionButtonTemplate,SecureHandlerStateTemplate")
	button:EnableMouse(false)
	button:RegisterForClicks("RightButtonUp")
	button:SetAttribute("useOnKeyDown", false)
	-- A secure hardware click calls Blizzard's own RAID menu function. This
	-- button stays visible as its owner even if the native raid panel is closed.
	button:SetAttribute("menu-function", RaidGroupButton_OpenMenu)
	button:SetAttribute("_onstate-combat", [[
		if newstate == "combat" then
			self:ClearBindings()
			self:SetAttribute("type2", nil)
		end
	]])
	RegisterStateDriver(button, "combat", "[combat] combat; nocombat")
	button:SetScript("PreClick", function(owner)
		local selected, unit = self:GetRaidActionSelection()
		if self.raidBinding and selected == self.raidBinding and unit == owner.unit then
			self.raidMenuOpening = selected
		else
			-- The native function requires a name. Cancel before using a stale raid token.
			owner.name = nil
			self.raidMenuOpening = nil
		end
		self:QueueActionUpdate()
	end)
	button:Hide()
	self.raidMenuButton = button
	return button
end

function Gamepad:UpdateRaidMenuBinding()
	if InCombatLockdown() then return end
	local selected, unit, index = self:GetRaidActionSelection()
	local button = self.raidMenuButton
	if selected then button = button or self:CreateRaidMenuButton() end
	if not button then return end
	if selected and BFL:GetModule("RaidFrame"):PositionSecureProxyForButton(button, selected.button) then
		if self.raidBinding ~= selected or button.unit ~= unit or button.name ~= selected.raidMember then
			button.id, button.name, button.unit = index, selected.raidMember, unit
			button:SetAttribute("unit", unit)
			button:SetAttribute("type2", "menu")
			button:Show()
			SetOverrideBindingClick(button, true, GAMEPAD_FACE_BOTTOM, button:GetName(), "RightButton")
			self.raidBinding = selected
		end
	elseif self.raidBinding or button:IsShown() then
		ClearOverrideBindings(button)
		self.raidBinding = nil
		button:SetAttribute("type2", nil)
		if not self.raidMenu then
			button:Hide()
			button.id, button.name, button.unit = nil, nil, nil
			button:SetAttribute("unit", nil)
		end
	end
	self.raidMenuOpening = nil
end

function Gamepad:OnRaidRowsUpdated()
	if self.rootSelection and self.rootSelection.section == "raid" then self:RequestRefresh(true) end
end

function Gamepad:UpdatePrompts(available)
	local actions = BFL:GetModule("ForeverGamepadMenu")
	if not actions then return end
	local manager = GetManager()
	local panel = self:IsActive() and manager:GetActiveFrame()
	local menu = panel and GetOpenNativeMenu()
	if not panel or not self.panelHandlers[panel] or not HasRootFocus(manager, panel)
		or IsVisible(GamepadRadial) or BFL:IsSecret(menu) or menu
	then
		actions:UpdatePrompts()
		return
	end
	local edit = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
	if edit and not DescendsFrom(edit, panel) then
		actions:UpdatePrompts()
		return
	end
	local prompts = {}
	if not edit and (not SmartNavigation_IsCurrentButtonClickable or SmartNavigation_IsCurrentButtonClickable()) then
		local label = self.raidBinding and BFL.L.FOREVER_GAMEPAD_CONTEXT or ACTION_LABEL_SELECT or BFL.L.FOREVER_GAMEPAD_SELECT
		if self.raidBinding or not (self.selected and self.selected.isRaidRow) then
			prompts[#prompts + 1] = { GAMEPAD_FACE_BOTTOM, label, "A" }
		end
	end
	if available[1] then prompts[#prompts + 1] = { friendBindings[1].key, WHISPER or "Whisper", "X" } end
	if available[2] then prompts[#prompts + 1] = { friendBindings[2].key, PARTY_INVITE or INVITE or "Invite", "Y" } end
	if available[3] then prompts[#prompts + 1] = { friendBindings[3].key, CONTEXT_ACTION_LABEL_MORE_ACTIONS or BFL.L.FOREVER_GAMEPAD_CONTEXT, "R3" } end
	local backLabel = FRAME_ACTION_BACK or BACK or "Back"
	if panel == BetterFriendsFrame and not actions:IsOpen(panel) and SmartNavigation:GetCurrentButton() == self:GetSelectedTab() then
		backLabel = CLOSE or backLabel
	elseif panel == _G.BFLInputDialog and not edit then
		backLabel = CANCEL or backLabel
	end
	prompts[#prompts + 1] = { GAMEPAD_FACE_RIGHT, backLabel, "B" }
	actions:UpdatePrompts(panel, prompts)
end

function Gamepad:UpdateActionBindings()
	self:UpdateRaidMenuBinding()
	local selected = self:GetFriendActionSelection()
	local mask = 0
	local available = {}
	if selected then
		local native = BFL:GetModule("NativeFriendMenu")
		available[1] = native and native:GetGamepadWhisperTarget(selected.friend, false, selected.row.row.bflFriendAction or false)
		available[2] = BFL.CanInviteGamepadFriend and BFL:CanInviteGamepadFriend(selected.friend, selected.row.row.bflFriendAction or false)
		available[3] = BFL.GetGamepadFriendActions and ReadKey(selected.friend, "uid") ~= nil
		for index, binding in ipairs(friendBindings) do
			if available[index] then mask = mask + binding.mask end
		end
	end
	self:UpdatePrompts(available)
	if InCombatLockdown() or mask == self.actionBindings then return end
	local owner = self.actionOwner
	if mask == 0 then
		if owner then ClearOverrideBindings(owner) end
		self.actionBindings = 0
		return
	end
	if not owner then
		owner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
		-- Release our temporary overrides at combat start, when addons can
		-- no longer clear bindings themselves. The driver binds no actions.
		owner:SetAttribute("_onstate-combat", [[ if newstate == "combat" then self:ClearBindings() end ]])
		RegisterStateDriver(owner, "combat", "[combat] combat; nocombat")
		for _, binding in ipairs(friendBindings) do
			local button = CreateFrame("Button", binding.button, owner)
			button:SetScript("OnClick", function() self[binding.action](self) end)
		end
		self.actionOwner = owner
	else
		ClearOverrideBindings(owner)
	end
	for index, binding in ipairs(friendBindings) do
		if available[index] then SetOverrideBindingClick(owner, true, binding.key, binding.button) end
	end
	self.actionBindings = mask
end

function Gamepad:QueueActionUpdate()
	if self.actionTimer or ((self.actionBindings or 0) == 0 and (not self.enabled or not IsModernOpen())) then return end
	self.actionTimer = C_Timer.NewTimer(0, function()
		self.actionTimer = nil
		self:ResumeRootSelection()
		self:UpdateActionBindings()
	end)
end

function Gamepad:QueueRootReturn(bookmark)
	if not bookmark or bookmark.panel ~= BetterFriendsFrame then return end
	self.pendingRootReturn = self.pendingRootReturn or { bookmark = bookmark }
	self:QueueActionUpdate()
end

function Gamepad:ResumeRootSelection()
	local root = BetterFriendsFrame
	if not self:IsActive() or not self.panelHandlers[root] or IsVisible(GamepadRadial) then return end
	local returning = self.pendingRootReturn
	if returning and returning.bookmark.section ~= BFL:GetModule("FriendsUI"):GetSelectedSection() then
		self.pendingRootReturn = nil
		returning = nil
	end
	if returning and (returning.opening or (returning.edit and returning.edit:HasFocus())) then return end
	if not returning and not self.pendingRootFocus then return end
	local menu = GetOpenNativeMenu()
	if BFL:IsSecret(menu) or menu or (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()) then return end

	local manager = GetManager()
	local active = manager:GetActiveFrame()
	if not active and not (returning and returning.bookmark.raidMember) and manager:FrameShown(root) then
		self.panels[root] = true
	end
	if manager:GetActiveFrame() ~= root or manager.isUIFocused == false then return end

	-- FrameControlsManager may have picked our frame before Smart Navigation
	-- has attached its cursor. Restore through the wrapped navigation methods
	-- without asking the frame manager to tear down and rebuild its bindings.
	if SmartNavigation:GetActiveFrame() ~= root then
		SmartNavigation:HandlePanelOpen(root)
	end
	if SmartNavigation:GetActiveFrame() ~= root then return end
	if SmartNavigation:IsCursorHidden() then SmartNavigation:ShowCursor(false) end
	if SmartNavigation:IsCursorHidden() then return end
	if self:RestoreSelection(root, returning and returning.bookmark) and HasRootFocus(manager, root) then
		self.pendingRootReturn, self.pendingRootFocus = nil, nil
		return true
	end
end

function Gamepad:OpenWhisper(friend, bookmark, isCharacterContext, identity)
	local native = BFL:GetModule("NativeFriendMenu")
	if not self:IsActive() or self.pendingRootReturn or not bookmark or not native then return false end
	local returning = { bookmark = bookmark, opening = true }
	self.pendingRootReturn = returning
	self:UpdateActionBindings()
	local ok, opened = pcall(native.OpenGamepadWhisper, native, friend, isCharacterContext, identity)
	returning.opening = nil
	if ok and opened then
		returning.edit = returning.edit or ChatFrameUtil.GetActiveWindow()
		if returning.edit then
			self:QueueActionUpdate()
			return true
		end
	end
	self.pendingRootReturn = nil
	native:ShowWhisperUnavailable()
	self:QueueActionUpdate()
	if not ok then error(opened, 0) end
	return false
end

function Gamepad:WhisperSelectedFriend()
	local selected = self:GetFriendActionSelection()
	if selected then self:OpenWhisper(selected.friend, selected, false, selected.row.row.bflFriendAction or false) end
end

function Gamepad:WhisperFromMenu(menu, friend, isCharacterContext, identity)
	if BFL:IsSecret(menu) or not menu or menu ~= self.watchedMenu or not self:CanUsePanel(menu) then return false end
	return self:OpenWhisper(friend, self.menuBookmark, isCharacterContext, identity)
end

function Gamepad:InviteSelectedFriend()
	local selected = self:GetFriendActionSelection()
	if not selected or not BFL.InviteGamepadFriend then return end
	local actions = BFL:GetModule("ForeverGamepadMenu")
	BFL:InviteGamepadFriend(selected.friend, function(choices)
		if not actions then return end
		actions:Open(self, selected.panel, choices, selected, function()
			-- The controller can move within the chooser as friends refresh.
			-- The invite callback revalidates the chosen account against live data.
			return self:CanUsePanel(selected.panel)
		end)
		self:UpdateActionBindings()
	end, selected.row.row.bflFriendAction or false)
end

function Gamepad:OpenSelectedFriendActions()
	local selected = self:GetFriendActionSelection()
	local actions = BFL:GetModule("ForeverGamepadMenu")
	if not selected or not actions then return end
	local items, uid = BFL:GetGamepadFriendActions(selected.row.row, selected.friend)
	if #items == 0 or not uid then return end
	local friends = BFL:GetModule("FriendsList")
	actions:Open(self, selected.panel, items, selected, function()
		-- Group changes can recycle the original widget while the menu is open.
		return self:CanUsePanel(selected.panel) and friends:ResolveFriendByUID(uid) ~= nil
	end)
	self:UpdateActionBindings()
end

function Gamepad:CloseOwnedMenu(panel)
	if IsRestricted() then return end
	local friendActions = BFL:GetModule("ForeverGamepadMenu")
	if friendActions and friendActions:IsOpen(panel) then friendActions:Close(false) end
	if not self.enabled or not InputUtil or not InputUtil.IsGamepadUIEnabled
		or not InputUtil.IsGamepadUIEnabled()
	then return end
	local menu = GetOpenNativeMenu()
	if not menu or not menu.GetOwnerRegion or not menu.Close then return end
	local owner = menu:GetOwnerRegion()
	if not BFL:IsSecret(owner) and DescendsFrom(owner, panel) then menu:Close() end
end

function Gamepad:BindFriendActions(selection, friendActions)
	local button = selection.button
	if not DescendsFrom(button, friendActions.frame) then
		friendActions:QueueMove(0)
		return
	end
	local action = button
	while action and action ~= friendActions.frame and not action.actionIndex do action = action:GetParent() end
	if not action or not action.actionIndex then
		friendActions:QueueMove(0)
		return
	end
	friendActions.pages[#friendActions.pages].index = action.actionIndex
	local directions = SMART_NAV_INPUT_DIRECTION
	if directions then
		SetNavigationOverride(selection, directions.UP, function() return friendActions:QueueMove(-1) end)
		SetNavigationOverride(selection, directions.DOWN, function() return friendActions:QueueMove(1) end)
		SetNavigationOverride(selection, directions.LEFT, true)
		SetNavigationOverride(selection, directions.RIGHT, true)
	end
	selection.click = function()
		if self:CanUsePanel(selection.panel) then
			friendActions:Activate(action)
		end
	end
	button.OnSmartNavClick = selection.click
end

function Gamepad:ClearSelection()
	local selected = self.selected
	if not selected then return end
	if selected.click and selected.button.OnSmartNavClick == selected.click then
		selected.button.OnSmartNavClick = selected.original
	end
	if selected.row then
		selected.row.scrollBox:UnregisterCallback("OnDataProviderReassigned", self)
	end
	if selected.directions then
		if IsRestricted() then
			self.pendingListJump = selected
		else
			ClearNavigationOverrides(selected)
		end
	end
	self.selected = nil
end

-- Menus, normal left-click actions and protected inputs continue through their
-- existing handlers. Gamepad adds an explicit route to the right-click actions.
function Gamepad:OpenRowActions(panel, row, reference)
	local function CanPick()
		return self:CanUsePanel(panel) and CanFocus(row)
			and (not reference or MatchesRow(reference, reference.row:GetElementData()))
	end
	local actions = BFL:GetModule("ForeverGamepadMenu")
	if not actions then return end
	actions:Open(self, panel, {
		{ text = BFL.L.FOREVER_GAMEPAD_SELECT, notCheckable = true, func = function() row:Click("LeftButton") end },
		{ text = BFL.L.FOREVER_GAMEPAD_CONTEXT, notCheckable = true, func = function() row:Click("RightButton") end },
	}, self.selected, CanPick)
end

function Gamepad:SelectControl(panel, button)
	self:ClearSelection()
	self:QueueActionUpdate()
	if not self:CanUsePanel(panel) or not IsVisible(button) or not DescendsFrom(button, panel) then return end
	if self.editBox and self.editBox ~= button then
		self.editBox:ClearFocus()
		self.editBox = nil
	end

	local native = BFL:GetModule("NativeFriendMenu")
	local row = (native and native.GetGamepadRow and native:GetGamepadRow(button)) or button
	local reference = CaptureRow(row, button)
	local selected = { panel = panel, button = button, row = reference, original = button.OnSmartNavClick }
	self.selected = selected
	local friendActions = BFL:GetModule("ForeverGamepadMenu")
	if friendActions and friendActions:IsOpen(panel) then
		self:BindFriendActions(selected, friendActions)
		return
	end
	local ui = BFL:GetModule("FriendsUI")
	local section = panel == BetterFriendsFrame and ui:GetSelectedSection()
	local isSideTab = section and ui.sideTabs and tContains(ui.sideTabs, button)
	if section then
		selected.section = section
		self.rootSelection = selected
		if reference and not isSideTab then self.sectionSelections[section] = selected end
	end
	if SmartNavigation.SetScrollFrameForFrame and (reference or isSideTab) then
		SmartNavigation:SetScrollFrameForFrame(panel, reference and reference.scrollBox)
	end

	if reference then
		reference.scrollBox:RegisterCallback("OnDataProviderReassigned", function()
			self:RequestRefresh(true)
		end, self)
	end

	local action
	local directions = SMART_NAV_INPUT_DIRECTION
	if panel == BetterFriendsFrame and ui:IsTableActive() then
		local tableView = BFL:GetModule("TableView")
		if tableView and tableView:RevealGamepadHeader(button) then
			selected.columnID = ReadKey(button.column, "id")
			action = function() tableView:OpenGamepadHeaderMenu(button) end
			if directions then
				for direction, step in pairs({ [directions.LEFT] = -1, [directions.RIGHT] = 1 }) do
					SetNavigationOverride(selected, direction, function()
						return self:QueueListFocus(selected, function()
							local target = tableView:GetAdjacentGamepadHeader(button, step)
							if target then SmartNavigation:RefreshButtonGroups(panel) end
							return target
						end)
					end)
				end
				SetNavigationOverride(selected, directions.DOWN, function()
					return self:QueueListFocus(selected, function() return self:GetSectionEntry(ui, panel, section) end)
				end)
				SetNavigationOverride(selected, directions.UP, FindNavigationSearch(panel))
			end
		elseif tableView and directions and section == "recent_allies" and reference then
			SetNavigationOverride(selected, directions.UP, function()
				local scrollBox = reference.scrollBox
				if scrollBox:FindElementDataIndex(reference.row:GetElementData()) ~= 1 then return end
				local header = tableView:GetVisibleGamepadHeader(scrollBox)
				if header then return self:QueueListFocus(selected, header) end
			end)
		end
	end
	local groupId
	if section == "friends" then
		local friends = BFL:GetModule("FriendsList")
		local kind = reference and friends and friends:GetGamepadRowKind(reference.data)
		if kind == "friend" and reference.scrollBox == friends.scrollBox and ReadableTable(reference.row.friendData) then
			local friend = reference.row.friendData
			local friendType = ReadKey(friend, "type")
			if (friendType == "wow" or friendType == "bnet") and not BFL:IsSecret(friend._isMock) and not friend._isMock then
				selected.friend = friend
			end
		end
		if friends and directions then
			if kind and reference.scrollBox == friends.scrollBox then
				SetNavigationOverride(selected, directions.UP, function() return self:MoveInFriendsList(selected, friends, -1) end)
				SetNavigationOverride(selected, directions.DOWN, function() return self:MoveInFriendsList(selected, friends, 1) end)
				if kind == "group" and (row == reference.row or button == reference.row.CollapseButton) then
					groupId = ReadKey(reference.data, "groupId")
				end
			elseif button == FindNavigationSearch(panel) then
				SetNavigationOverride(selected, directions.DOWN, function()
					local tableView = BFL:GetModule("TableView")
					local header = tableView and tableView:GetVisibleGamepadHeader(friends.scrollBox)
					local target = header or FindFriendsRow(false)
					if target then return self:QueueListFocus(selected, target) end
				end)
			end
		end
	end
	if isSideTab then
		if directions then
			local tabs = GetOrderedTabs(ui)
			for index, tab in ipairs(tabs) do
				if tab == button then
					SetNavigationOverride(selected, directions.UP, index == 1 or tabs[index - 1])
					SetNavigationOverride(selected, directions.DOWN, index == #tabs or tabs[index + 1])
					break
				end
			end
			local inward = ui:GetSideTabPosition() == "left" and directions.RIGHT or directions.LEFT
			if self.sectionSelections[section] or FindSectionEntry(ui, panel, section) then
				SetNavigationOverride(selected, inward, function()
					return self:QueueListFocus(selected, function() return self:GetSectionEntry(ui, panel, section) end)
				end)
			end
		end
		action = function()
			if not button:IsEnabled() then return end
			if button.sectionID ~= ui:GetSelectedSection() then
				ui:SelectSection(button.sectionID)
			else
				local target = self:GetSectionEntry(ui, panel, button.sectionID)
				if CanFocus(target) then self:FocusControl(panel, target) end
			end
		end
	elseif button:IsObjectType("EditBox") and button.SetFocus then
		action = function()
			self.editBox = button
			button:SetFocus()
			self:QueueActionUpdate()
		end
	elseif native and native.IsGamepadSendMessageControl and native:IsGamepadSendMessageControl(panel, button) then
		action = function()
			local friends = BFL:GetModule("FriendsList")
			self:OpenWhisper(friends and friends:ResolveSelectedFriend(), selected)
		end
	elseif groupId then
		action = function() BFL:GetModule("FriendsList"):ToggleGroup(groupId) end
	elseif (section == "recent_allies" and row.elementData and row.PartyButton)
		or (section == "who" and ReadableTable(row.info))
		or (section == "guild" and (ReadableTable(row.memberData) or ReadableTable(row.entry)))
		or (section == "quick_join" and ReadKey(row, "guid"))
	then
		action = function() self:OpenRowActions(panel, row, reference) end
	elseif section == "recruit_a_friend" and ReadableTable(row.recruitInfo) then
		action = function() row:Click("RightButton") end
	elseif section == "raid" and row.groupIndex and row.slotIndex then
		selected.isRaidRow = true
		local raid = BFL:GetModule("RaidFrame")
		if raid then
			local _, _, name = raid:GetRaidMenuUnit(row)
			selected.raidMember = name
		end
		-- A opens the menu through the secure binding once the row is verified.
		action = function() end
	end

	-- Also guard native clicks for pooled rows whose widget has changed identity
	-- between navigation and the activation button being pressed.
	if not action and not reference then return end
	selected.click = function(widget)
		if not self:CanUsePanel(panel) or not CanFocus(row) then return end
		if reference and not MatchesRow(reference, reference.row:GetElementData()) then
			self:RequestRefresh(true)
			return
		end
		if action then
			action()
		elseif selected.original then
			selected.original(widget)
		elseif widget.Click and not widget:IsProtected() then
			widget:Click("LeftButton")
		end
	end
	-- Never put an addon click wrapper on a protected control's native action.
	if action or not button:IsProtected() then button.OnSmartNavClick = selected.click end
end

local function RevealRow(scrollBox, match)
	-- The native nearest-by-predicate wrapper forwards noInterpolation into the offset slot.
	scrollBox:ScrollToElementDataByPredicate(match, ScrollBoxConstants.AlignNearest, nil,
		ScrollBoxConstants.NoScrollInterpolation)
	return scrollBox:FindFrameByPredicate(function(_, data) return match(data) end)
end

local function ResolveRowControl(selected, section)
	local reference = selected.row
	if not IsVisible(reference.scrollBox) then return end
	local row = RevealRow(reference.scrollBox, function(data) return MatchesRow(reference, data) end)
	if not row and selected.friend and reference.key ~= nil then
		row = RevealRow(reference.scrollBox, function(data)
			local key, _, kind = RowKey(data)
			return key == reference.key and kind == reference.kind
		end)
	end
	if not row and section == "friends" and reference.group then
		local friends = BFL:GetModule("FriendsList")
		if friends and reference.scrollBox == friends.scrollBox then
			row = RevealRow(reference.scrollBox, function(data)
				return friends:GetGamepadRowKind(data) == "group" and ReadKey(data, "groupId") == reference.group
			end)
		end
	end
	if row == reference.row and CanFocus(selected.button) then return selected.button end
	local control = row and reference.role and row[reference.role]
	if CanFocus(control) then return control end
	if CanFocus(row) then return row end
end

function Gamepad:GetSectionEntry(ui, panel, section)
	local selected = self.sectionSelections[section]
	return (selected and ResolveRowControl(selected, section)) or FindSectionEntry(ui, panel, section)
end

function Gamepad:RestoreSelection(panel, bookmark)
	if not self:CanUsePanel(panel) or SmartNavigation:GetActiveFrame() ~= panel then return false end
	local friendActions = BFL:GetModule("ForeverGamepadMenu")
	if friendActions and friendActions:IsOpen(panel) then
		friendActions:Focus()
		return true
	end
	local selected = bookmark or (panel == BetterFriendsFrame and self.rootSelection or self.selected)
	local target
	local ui = BFL:GetModule("FriendsUI")
	local section = panel == BetterFriendsFrame and ui:GetSelectedSection()
	if selected and selected.panel == panel and selected.section == (section or nil) then
		local reference = selected.row
		if selected.raidMember then
			local raid = BFL:GetModule("RaidFrame")
			local waiting
			if raid then target, waiting = raid:FindGamepadRaidMember(selected.raidMember) end
			if not target and waiting then return false end
		elseif bookmark and self.selected and self.selected.button == selected.button
			and SmartNavigation:GetCurrentButton() == selected.button and CanFocus(selected.button)
			and (not SmartNavigation.IsCursorHidden or not SmartNavigation:IsCursorHidden())
			and (not reference or MatchesRow(reference, reference.row:GetElementData()))
			and (not selected.columnID or ReadKey(selected.button.column, "id") == selected.columnID)
		then return true
		elseif reference then
			target = ResolveRowControl(selected, section)
		elseif selected.columnID then
			local tableView = BFL:GetModule("TableView")
			target = tableView and tableView:RestoreGamepadHeader(selected.button, selected.columnID)
		elseif CanFocus(selected.button) then
			target = selected.button
		end
	end
	if panel == BetterFriendsFrame then target = target or self:GetSelectedTab() end
	SmartNavigation:RefreshButtonGroups(panel)
	if target then self:FocusControl(panel, target) end
	return target ~= nil and SmartNavigation:GetCurrentButton() == target
end

function Gamepad:TrackPanel(panel)
	if not panel or self.hookedPanels[panel] then return end
	self.hookedPanels[panel] = true
	panel:HookScript("OnSizeChanged", function() self:QueueActionUpdate() end)
	panel:HookScript("OnDragStop", function() self:QueueActionUpdate() end)
	panel:HookScript("OnShow", function(owner)
		if self.enabled then
			if owner == BetterFriendsFrame then
				self.pendingRootFocus = true
			else
				self.dialogBookmarks[owner] = self.rootSelection
			end
		end
		self:RequestRefresh()
	end)
	panel:HookScript("OnHide", function(owner)
		if owner == BetterFriendsFrame then
			self:CloseOwnedMenu(owner)
			if self.selected and self.selected.panel == owner then self:ClearSelection() end
			self.pendingRootFocus = nil
			self.rootSelection, self.menuBookmark, self.watchedMenu = nil, nil, nil
			self.raidMenu, self.raidMenuOpening = nil, nil
			self.pendingRootReturn = nil
			wipe(self.dialogBookmarks)
			self:UpdateActionBindings()
		else
			self:QueueRootReturn(self.dialogBookmarks[owner])
			self.dialogBookmarks[owner] = nil
		end
		self:RequestRefresh()
	end)
end

function Gamepad:TryShowRootPanel(root)
	if not self.enabled or IsRestricted() or not HasNavigation() or not InputUtil.IsGamepadUIEnabled()
		or not ShowUIPanel or root:IsShown()
	then return false end
	local ui = BFL:GetModule("FriendsUI")
	if not ui or not ui:IsModernActive() then return false end

	-- ShowUIPanel announces the frame to the native controller even when BFL's
	-- automatic repositioning is off and the frame has no panel layout.
	self:TrackPanel(root)
	self:InstallPanelHandlers(root)
	ShowUIPanel(root)
	if not root:IsShown() then return false end
	if GetManager():GetActiveFrame() == root then self.panels[root] = true end
	return true
end

function Gamepad:InstallPanelHandlers(panel)
	if self.panelHandlers[panel] then return end
	local handlers = { select = panel.SmartNavigationOnSelect, close = panel.SmartNavigationCloseHandler }
	handlers.onSelect = function(owner, button) self:SelectControl(owner, button) end
	handlers.onClose = function(owner)
		if not self:CanUsePanel(owner) then
			if handlers.close then return handlers.close(owner) end
			return
		end
		local friendActions = BFL:GetModule("ForeverGamepadMenu")
		if friendActions and friendActions:IsOpen(owner) then
			friendActions:Back()
			return true
		end
		local edit = self.editBox or (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus())
		if edit and edit:HasFocus() and DescendsFrom(edit, owner) then
			edit:ClearFocus()
			self.editBox = nil
			self:QueueActionUpdate()
			return true
		end
		if owner == BetterFriendsFrame then
			local tab = self:GetSelectedTab()
			if tab and SmartNavigation:GetCurrentButton() ~= tab then
				self:FocusControl(owner, tab)
			else
				HideBetterFriendsFrame()
			end
		elseif owner == _G.BFLInputDialog and owner.button2:IsShown() then
			owner.button2:Click()
		else
			owner:Hide()
		end
		return true
	end
	self.panelHandlers[panel] = handlers
	panel.SmartNavigationOnSelect = handlers.onSelect
	panel.SmartNavigationCloseHandler = handlers.onClose
end

function Gamepad:RemovePanelHandlers(panel, handlers)
	if panel.SmartNavigationOnSelect == handlers.onSelect then panel.SmartNavigationOnSelect = handlers.select end
	if panel.SmartNavigationCloseHandler == handlers.onClose then panel.SmartNavigationCloseHandler = handlers.close end
	self.panelHandlers[panel] = nil
end

function Gamepad:Refresh(restore)
	if IsRestricted() or not HasNavigation() then return end
	if self.pendingListJump then
		local selected = self.pendingListJump
		self.pendingListJump = nil
		ClearNavigationOverrides(selected)
	end

	local root = BetterFriendsFrame
	local manager = GetManager()
	local mode = InputUtil.IsGamepadUIEnabled()
	local active = self.enabled and mode and IsModernOpen()
	local allies = BFL:GetModule("RecentAllies")
	local panels = {
		root, _G.BFLInputDialog, allies and allies.activityFrame, _G.BFL_GuildMemberInfoPanel,
		root and root.IgnoreListWindow,
	}
	for frame in pairs(self.panels) do
		if not mode or not active or not IsVisible(frame) then
			if mode then manager:FrameHidden(frame) end
			self.panels[frame] = nil
		end
	end
	for frame, handlers in pairs(self.panelHandlers) do
		if not active or not IsVisible(frame) then self:RemovePanelHandlers(frame, handlers) end
	end
	if not active then
		local friendActions = BFL:GetModule("ForeverGamepadMenu")
		if friendActions and friendActions:IsOpen(root) then friendActions:Close(false) end
		self:ClearSelection()
		self.editBox = nil
		self.pendingRootFocus = nil
		self.pendingRootReturn = nil
		self.rootSelection, self.menuBookmark, self.watchedMenu = nil, nil, nil
		self.raidMenu, self.raidMenuOpening = nil, nil
		wipe(self.dialogBookmarks)
		self:UpdateActionBindings()
		if not self.enabled and self.events then self.events:UnregisterAllEvents() end
		return
	end
	-- The radial runs its selection action before releasing its bindings.
	-- Its OnHide callback will queue another refresh after native focus settles.
	if IsVisible(GamepadRadial) then return end

	for index = 1, 5 do
		local frame = panels[index]
		self:TrackPanel(frame)
		if IsVisible(frame) and not self.panels[frame] then
			if frame ~= root then self.dialogBookmarks[frame] = self.dialogBookmarks[frame] or self.rootSelection end
			self:InstallPanelHandlers(frame)
			if manager:FrameShown(frame) then self.panels[frame] = true end
		end
	end
	local returned = self:ResumeRootSelection()
	if not returned and manager:GetActiveFrame() == root and not self.pendingRootFocus and not self.pendingRootReturn
		and (restore or not self.selected or self.selected.panel ~= root)
	then
		self:RestoreSelection(root)
	end
	self:QueueActionUpdate()
end

function Gamepad:RequestRefresh(restore)
	if not self.enabled and not self.pendingListJump and not next(self.panelHandlers) and not next(self.panels) then return end
	self.pendingRestore = self.pendingRestore or restore
	if self.refreshTimer then return end
	self.refreshTimer = C_Timer.NewTimer(0, function()
		self.refreshTimer = nil
		local restoreSelection = self.pendingRestore
		self.pendingRestore = nil
		self:Refresh(restoreSelection)
	end)
end

function Gamepad:WatchPanel(panel)
	if not self.enabled then return end
	self:TrackPanel(panel)
	self:RequestRefresh()
end

function Gamepad:ApplyEnabled(enabled)
	self.enabled = enabled
	if not enabled then
		self.pendingRootReturn = nil
		self:UpdateActionBindings()
	end
	if enabled and not self.watchingRadial and EventRegistry and EventRegistry.RegisterCallback then
		self.watchingRadial = true
		EventRegistry:RegisterCallback(RADIAL_CLOSED, function()
			if self.pendingRootFocus then self:RequestRefresh(true) end
			self:QueueActionUpdate()
		end, self)
		EventRegistry:RegisterCallback("Gamepad.ShowMainMenu", function() self:QueueActionUpdate() end, self)
		EventRegistry:RegisterCallback("Gamepad.RefreshFrameFocus", function() self:QueueActionUpdate() end, self)
		EventRegistry:RegisterCallback("ChatFrame.OnEditBoxFocusGained", function(_, edit)
			local returning = self.pendingRootReturn
			if returning and returning.opening then returning.edit = edit end
			self:QueueActionUpdate()
		end, self)
		EventRegistry:RegisterCallback("ChatFrame.OnEditBoxFocusLost", function() self:QueueActionUpdate() end, self)
		EventRegistry:RegisterCallback(MENU_SHOWN, function(_, menu)
			self:QueueActionUpdate()
			if not self:IsActive() or BFL:IsSecret(menu) or not menu or not menu.GetOwnerRegion then return end
			local owner = menu:GetOwnerRegion()
			if self.raidMenuOpening and not BFL:IsSecret(owner) and owner == self.raidMenuButton then
				self.watchedMenu, self.menuBookmark, self.raidMenu = menu, self.raidMenuOpening, menu
				self.raidMenuOpening = nil
			elseif self:OwnsMenu(menu) and not self.raidMenu then
				self.watchedMenu, self.menuBookmark = menu, self.rootSelection
			end
		end, self)
		EventRegistry:RegisterCallback(MENU_CLOSED, function(_, menu)
			self:QueueActionUpdate()
			if BFL:IsSecret(menu) or not menu or menu ~= self.watchedMenu then return end
			-- Blizzard handles Back and resumes the root panel. Restore only the
			-- saved control once that transition and its binding cleanup finish.
			local bookmark = self.menuBookmark
			self.watchedMenu, self.menuBookmark = nil, nil
			if menu == self.raidMenu then self.raidMenu = nil end
			self:QueueRootReturn(bookmark)
		end, self)
	elseif not enabled and self.watchingRadial then
		EventRegistry:UnregisterCallback(RADIAL_CLOSED, self)
		EventRegistry:UnregisterCallback(MENU_SHOWN, self)
		EventRegistry:UnregisterCallback("Gamepad.ShowMainMenu", self)
		EventRegistry:UnregisterCallback("Gamepad.RefreshFrameFocus", self)
		EventRegistry:UnregisterCallback("ChatFrame.OnEditBoxFocusGained", self)
		EventRegistry:UnregisterCallback("ChatFrame.OnEditBoxFocusLost", self)
		EventRegistry:UnregisterCallback(MENU_CLOSED, self)
		self.watchingRadial = nil
	end
	if enabled and not self.watchingIconSet and InputDeviceIconSetManager and InputDeviceIconSetManager.RegisterActiveInputDeviceIconSetUpdatedCallback then
		self.watchingIconSet = true
		InputDeviceIconSetManager:RegisterActiveInputDeviceIconSetUpdatedCallback(function() self:QueueActionUpdate() end, self)
	end
	if not self.events and enabled then
		self.events = CreateFrame("Frame")
		self.events:SetScript("OnEvent", function(_, event)
			if event == "INPUT_DEVICE_INTERFACE_TRANSITION" then
				self:ClearSelection()
				self.pendingRootReturn = nil
				self.pendingRootFocus = IsModernOpen() or nil
				if BFL.NativeFriendsSearch then BFL.NativeFriendsSearch:QueueLayout() end
			end
			if event == "PLAYER_REGEN_DISABLED" then
				self.actionBindings, self.raidBinding = 0, nil
			end
			self:QueueActionUpdate()
			self:RequestRefresh(true)
		end)
	end
	if self.events then
		self.events:UnregisterAllEvents()
		if enabled then
			self.events:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
			self.events:RegisterEvent("GAME_PAD_ACTIVE_CHANGED")
			self.events:RegisterEvent("GAME_PAD_CONFIGS_CHANGED")
			self.events:RegisterEvent("PLAYER_REGEN_DISABLED")
			self.events:RegisterEvent("GROUP_ROSTER_UPDATE")
			self:TrackPanel(BetterFriendsFrame)
			if IsVisible(BetterFriendsFrame) then self.pendingRootFocus = true end
		end
		if enabled or self.pendingListJump or next(self.panels) or next(self.panelHandlers) then
			self.events:RegisterEvent("PLAYER_REGEN_ENABLED")
		end
	end
	if BFL.NativeFriendsSearch then BFL.NativeFriendsSearch:QueueLayout() end
	self:RequestRefresh(true)
end

function Gamepad:SetEnabled(enabled)
	local db = BFL:GetModule("DB")
	if not db then return end
	db:Set(SETTING, enabled)
	self:ApplyEnabled(enabled)
	if DEFAULT_CHAT_FRAME then
		DEFAULT_CHAT_FRAME:AddMessage("BetterFriendlist: " .. BFL.L[enabled and "FOREVER_GAMEPAD_ON" or "FOREVER_GAMEPAD_OFF"])
	end
end

function Gamepad:OnPlayerLogin()
	local db = BFL:GetModule("DB")
	if db and db:Get(SETTING, true) then self:ApplyEnabled(true) end
end
