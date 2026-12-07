-- Models BFL's use of native gamepad callbacks. Hardware input and taint need a live client.
local source = (arg[1] or ".") .. "/Modules/"
local report = print
local checks = 0
local function Check(value, message)
	assert(value, message)
	checks = checks + 1
end

local function Frame(kind, parent)
	local frame = { parent = parent, visible = true, enabled = true, events = {}, scripts = {}, clicks = {} }
	function frame:GetParent() return self.parent end
	function frame:IsVisible() return self.visible and (not self.parent or self.parent:IsVisible()) end
	function frame:IsShown() return self.visible end
	function frame:IsEnabled() return self.enabled end
	function frame:IsObjectType(query) return query == kind end
	function frame:IsProtected() return false end
	function frame:IsForbidden() return false end
	function frame:ClearAllPoints() self.anchor = nil end
	function frame:SetAllPoints(owner) self.anchor = owner end
	function frame:SetPoint(...) self.anchor = { ... } end
	function frame:SetParent(value) self.parent = value end
	function frame:SetClampedToScreen() end
	function frame:GetBottom() return self.bottom or 80 end
	function frame:SetFrameLevel(level) self.frameLevel = level end
	function frame:GetFrameLevel() return self.frameLevel or 1 end
	function frame:EnableMouse() end
	function frame:RegisterForClicks(...) self.clickTypes = { ... } end
	function frame:GetName() return self.frameName end
	function frame:SetBackdrop() end
	function frame:CreateTexture()
		return { SetPoint = function() end, SetAllPoints = function() end, SetColorTexture = function() end }
	end
	function frame:CreateFontString()
		local label = Frame("FontString", self)
		function label:SetJustifyH() end
		function label:SetWordWrap() end
		function label:SetMaxLines() end
		function label:SetWidth(width) self.width = width end
		function label:GetUnboundedStringWidth() return #self.text * 6 end
		return label
	end
	function frame:SetScrollChild(child) self.scrollChild = child end
	function frame:SetSize(width, height) self.width, self.height = width, height end
	function frame:GetWidth() return self.width or 400 end
	function frame:GetHeight() return self.height or 600 end
	function frame:SetHeight(height) self.height = height end
	function frame:GetVerticalScroll() return self.offset or 0 end
	function frame:SetVerticalScroll(offset) self.offset = offset end
	function frame:SetNormalFontObject() end
	function frame:SetDisabledFontObject() end
	function frame:SetHighlightTexture() end
	function frame:SetMotionScriptsWhileDisabled() end
	function frame:SetEnabled(enabled) self.enabled = enabled end
	function frame:SetAttribute(key, value) self[key] = value end
	function frame:GetAttribute(key) return self[key] end
	function frame:SetText(content) self.text = content end
	function frame:GetFontString() return nil end
	function frame:Click(mouse) self.clicks[#self.clicks + 1] = mouse or "LeftButton" end
	function frame:HookScript(script, func) self.scripts[script] = func end
	frame.SetScript = frame.HookScript
	function frame:Hide()
		self.visible = false
		if self.scripts.OnHide then self.scripts.OnHide(self) end
	end
	function frame:Show()
		self.visible = true
		if self.scripts.OnShow then self.scripts.OnShow(self) end
	end
	function frame:RegisterEvent(event) self.events[event] = true end
	function frame:UnregisterAllEvents() self.events = {} end
	return frame
end

local root = Frame("Frame")
BetterFriendsFrame = root
local focus, registered, mode, restricted = nil, {}, true, false
local closed, refreshed, shownCalls, hiddenCalls = 0, 0, 0, 0
local manager = {}
function manager:FrameShown(panel)
	shownCalls = shownCalls + 1
	if registered[panel] then return false end
	registered[panel], focus = true, panel
	if panel.firstMenuButton then SmartNavigation:HandlePanelOpen(panel) end
	return true
end
function manager:FrameHidden(panel)
	hiddenCalls = hiddenCalls + 1
	local wasRegistered = registered[panel]
	registered[panel] = nil
	if focus == panel then focus = registered[root] and root or nil end
	return not not wasRegistered
end
function manager:GetActiveFrame() return focus end
GamepadMode = { FrameControlsManager = manager }
InputUtil = { IsGamepadUIEnabled = function() return mode end }
function InCombatLockdown() return restricted end
function wipe(values) for key in pairs(values) do values[key] = nil end end
function HideBetterFriendsFrame()
	closed = closed + 1
	root:Hide()
end
local namedFrames, bindings = {}, {}
local bindingOwners, bindingButtons = {}, {}
function CreateFrame(kind, name, parent)
	local frame = Frame(kind, parent)
	frame.frameName = name
	if name then namedFrames[name] = frame end
	return frame
end
function RegisterStateDriver() end
GAMEPAD_FACE_LEFT, GAMEPAD_FACE_TOP = "PAD3", "PAD4"
GAMEPAD_FACE_BOTTOM, GAMEPAD_FACE_RIGHT, GAMEPAD_STICK_RIGHT_PRESS = "PAD1", "PAD2", "PADRSTICK"
InputIconTextureState = { Normal = 1 }
InputIconTextureSetUtility = {
	GetActiveInputIconButtonTextures = function(key) return { "controller-" .. key } end,
}
CONTEXT_ACTION_LABEL_MORE_ACTIONS = "More Actions"
function ClearOverrideBindings(owner)
	for key, source in pairs(bindingOwners) do
		if source == owner then bindings[key], bindingOwners[key], bindingButtons[key] = nil, nil, nil end
	end
end
function SetOverrideBindingClick(owner, _, key, name, mouseButton)
	bindings[key] = assert(namedFrames[name])
	bindingOwners[key], bindingButtons[key] = owner, mouseButton
end
function tContains(list, value)
	for _, item in ipairs(list) do if item == value then return true end end
end

local native = {}
SmartNavigation = native
function native:RefreshButtonGroups()
	refreshed = refreshed + 1
end
function native:SetTargetButtonForFrame(panel, button)
	if self:GetActiveFrame() ~= panel or self:IsCursorHidden() then return end
	if self.button ~= button then
		self.button = button
		panel:SmartNavigationOnSelect(button)
	end
end
function native:GetCurrentButton() return self.button end
function native:GetActiveFrame() return self.focusOverride or focus end
function native:HandlePanelOpen(panel)
	if self.deferPanelOpen then return end
	self.focusOverride = nil
	self.button = panel.firstMenuButton
end
function native:SelectTopLeftButton()
	self.button = self:GetActiveFrame().firstMenuButton
end
function native:SetScrollFrameForFrame(panel, scrollBox) self.scrollPanel, self.scrollBox = panel, scrollBox end
SMART_NAV_INPUT_DIRECTION = { LEFT = "left", RIGHT = "right", UP = "up", DOWN = "down" }
function SmartNavigation_AddJumpNavigationOverride(button, direction, target)
	button.overrides = button.overrides or {}
	button.overrides[direction] = target
	button.jumpDirection, button.jumpTarget = direction, target
end
function SmartNavigation_ClearJumpNavigationOverridesInDirection(button, direction)
	button.overrides[direction] = nil
	if button.jumpDirection == direction then button.jumpDirection, button.jumpTarget = nil, nil end
end

local pending = {}
C_Timer = { After = function(_, fn) pending[#pending + 1] = fn end }
C_Timer.NewTimer = function(delay, callback)
	local timer = {}
	function timer:Cancel() self.cancelled = true end
	C_Timer.After(delay, function() if not timer.cancelled then callback() end end)
	return timer
end
local function Tick()
	local callbacks = pending
	pending = {}
	for _, fn in ipairs(callbacks) do fn() end
end

local callbacks = {}
EventRegistry = {}
function EventRegistry:RegisterCallback(event, callback, owner)
	callbacks[event] = function(...) callback(owner, ...) end
end
function EventRegistry:UnregisterCallback(event)
	callbacks[event] = nil
end
GamepadRadial = Frame("Frame")
GamepadRadial.visible = false
local openPanelCalls, closePanelCalls = 0, 0
local cursorHidden = false
function SmartNavigation:IsCursorHidden() return cursorHidden end
function SmartNavigation:ShowCursor() cursorHidden = false end
function ShowUIPanel(panel)
	openPanelCalls = openPanelCalls + 1
	panel:Show()
	manager:FrameShown(panel)
end
function HideUIPanel(panel)
	closePanelCalls = closePanelCalls + 1
	panel:Hide()
	manager:FrameHidden(panel)
end

local sections = { "friends", "recent_allies", "friend_requests", "who", "raid", "quick_join", "guild", "recruit_a_friend" }
local ui = { selected = "friends", sideTabs = {}, modern = true }
function ui:GetFriendTabOrder() return sections end
function ui:GetSelectedSection() return self.selected end
function ui:SelectSection(section) self.selected = section end
function ui:IsModernActive() return self.modern end
function ui:IsTableActive() return self.tableStyle end
function ui:GetSideTabPosition() return self.side or "right" end
for _, section in ipairs(sections) do
	local tab = Frame("Button", root)
	tab.sectionID = section
	ui.sideTabs[#ui.sideTabs + 1] = tab
end

function GetMouseFoci() error("Gamepad actions must not read mouse focus") end
function SetCursorPosition() error("Gamepad actions must not move the mouse") end
function SimulateMouseClick() error("Gamepad actions must not simulate mouse input") end
local raid = {}
function raid:GetRaidMenuUnit(row) return row.unit, row.raidIndex, row.memberName end
function raid:PositionSecureProxyForButton(button, row) button:SetAllPoints(row); return true end
function raid:FindGamepadRaidMember(name)
	if self.member and self.member.memberName == name then return self.member end
	return nil, self.waiting
end
local tableView = {}
function tableView:RevealGamepadHeader(button) return button == self.header end
function tableView:OpenGamepadHeaderMenu(button) self.opened = button end
function tableView:GetVisibleGamepadHeader() end
function tableView:GetAdjacentGamepadHeader(button, step)
	if button == self.header and step == 1 then return self.nextHeader end
end
local modules = { FriendsUI = ui, RaidFrame = raid, TableView = tableView }
local db = {}
function db:Get(key, default) if self[key] == nil then return default end; return self[key] end
function db:Set(key, value) self[key] = value end
modules.DB = db
local activationMessages = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, message) activationMessages[#activationMessages + 1] = message end }
local bflMenuCalls = 0
local addon = {
	IsForever = true, L = {
		FOREVER_GAMEPAD_SELECT = "Select", FOREVER_GAMEPAD_CONTEXT = "Context Menu",
		FOREVER_GAMEPAD_ON = "Enabled", FOREVER_GAMEPAD_OFF = "Disabled",
	},
	GetAtlasMarkup = function(icon) return "<" .. icon .. ">" end,
	CreateContextMenu = function()
		bflMenuCalls = bflMenuCalls + 1
	end,
}
local currentMenu
Menu = { GetManager = function()
	return { GetOpenMenu = function() return currentMenu end }
end }
local raidMenuOpens = 0
local function OpenNativeRaidUnitMenu(unit, owner)
	raidMenuOpens = raidMenuOpens + 1
	local menu = Frame("Frame")
	menu.unit = unit
	function menu:GetOwnerRegion() return owner end
	function menu:SmartNavigationCloseHandler()
		currentMenu, focus = nil, nil
		callbacks["MenuProxy.OnClose"](self)
	end
	currentMenu, focus = menu, menu
	callbacks["MenuProxy.OnShow"](menu)
end
function raid:GetNativeRaidMenuTarget(unit, index, name)
	local member = self.member
	if not member or member.unit ~= unit or member.raidIndex ~= index or member.memberName ~= name then return end
	return { Click = function(_, button)
		assert(button == "RightButton")
		OpenNativeRaidUnitMenu(unit, UIParent)
	end }
end
local chat = Frame("Frame")
local chatEdit = Frame("EditBox", chat)
function chatEdit:HasFocus() return focus == chat end
function chat:SmartNavigationCloseHandler()
	if not self.skipEditEvent then callbacks["ChatFrame.OnEditBoxFocusLost"](chatEdit) end
	focus = root
	native.focusOverride = chat
	native.button = nil
	cursorHidden = true
	callbacks["Gamepad.RefreshFrameFocus"]()
end
ChatFrameUtil = { GetActiveWindow = function() end }
local nativeWhispers, invites, multipleAccounts = 0, 0, false
local whisperRecipient, whisperCharacterContext
local favorite, group, note = false, false, 0
modules.NativeFriendMenu = {
	GetGamepadWhisperTarget = function(_, friend) return not friend.noWhisper end,
	IsGamepadSendMessageControl = function(_, panel, button) return button == panel.SendMessageButton end,
	OpenGamepadWhisper = function(_, friend, isCharacterContext)
		if not friend then return false end
		whisperRecipient, whisperCharacterContext = friend, isCharacterContext
		nativeWhispers = nativeWhispers + 1
		focus = chat
		callbacks["ChatFrame.OnEditBoxFocusGained"](chatEdit)
		return true
	end,
}
function addon:CanInviteGamepadFriend(friend) return not friend.noInvite end
function addon:GetGamepadFriendActions(_, friend)
	return {
		{ text = "Favorite", notCheckable = true, func = function() favorite = true end },
		{ text = "Set Note", notCheckable = true, func = function() note = note + 1 end },
		{ text = "Groups", notCheckable = true, menuList = {
			{ text = "Custom Group", checked = function() return group end,
				keepShownOnClick = true, func = function() group = not group end },
		} },
	}, friend.uid
end
function addon:InviteGamepadFriend(_, chooseCharacter)
	local function Invite() invites = invites + 1 end
	if multipleAccounts then
		chooseCharacter({ { text = "Character", notCheckable = true, func = Invite } })
	else
		Invite()
	end
end
function addon:RegisterModule(name, module) modules[name] = module; return module end
function addon:GetModule(name) return modules[name] end
function addon:IsSecret() return false end
assert(loadfile(source .. "ForeverGamepad.lua"))("BetterFriendlist", {})
Check(not modules.ForeverGamepad, "Feature does not register outside Forever")
assert(loadfile(source .. "ForeverGamepad.lua"))("BetterFriendlist", addon)
assert(loadfile(source .. "ForeverGamepadMenu.lua"))("BetterFriendlist", addon)
local gamepad = modules.ForeverGamepad
local friendActions = modules.ForeverGamepadMenu
mode = false
gamepad:OnPlayerLogin()
Tick()
Check(gamepad.enabled and gamepad.events.events.INPUT_DEVICE_INTERFACE_TRANSITION and shownCalls == 0,
	"Default startup watches for the client UI style without claiming a mouse-mode panel")
gamepad.events.scripts.OnEvent(gamepad.events, "GAME_PAD_ACTIVE_CHANGED")
Tick()
Check(shownCalls == 0 and not gamepad:UsesLocalSearch(), "Controller input alone does not enable BFL's Gamepad UI")
mode = true
gamepad.events.scripts.OnEvent(gamepad.events, "INPUT_DEVICE_INTERFACE_TRANSITION")
Tick()
Check(registered[root] and native.button == ui.sideTabs[1] and gamepad:UsesLocalSearch()
	and db.foreverGamepadEnabled == nil and #activationMessages == 0,
	"An open Modern panel follows the Gamepad UI automatically without a saved choice or a chat message")
gamepad:SetEnabled(true)
Tick()
Check(db.foreverGamepadEnabled and registered[root] and native.button == ui.sideTabs[1], "Enables and focuses Modern")
Check(activationMessages[#activationMessages] == "BetterFriendlist: Enabled", "Reports successful activation to the user")
for index, section in ipairs(sections) do
	local tab = ui.sideTabs[index]
	native:SetTargetButtonForFrame(root, tab)
	tab:OnSmartNavClick()
	Check(ui.selected == section, "Gamepad selects " .. section)
end
ui.sideTabs[2]:Hide()
ui.sideTabs[3]:SetEnabled(false)
native:SetTargetButtonForFrame(root, ui.sideTabs[1])
Check(ui.sideTabs[1].overrides.up == true and ui.sideTabs[1].overrides.down == ui.sideTabs[4],
	"Up and Down stay in the ordered tab rail and skip unavailable tabs")
native:SetTargetButtonForFrame(root, ui.sideTabs[4])
Check(ui.sideTabs[4].overrides.up == ui.sideTabs[1], "The route between visible tabs works both ways")
ui.sideTabs[2]:Show()
ui.sideTabs[3]:SetEnabled(true)
local contextualRows = {
	{ section = "recent_allies", field = "elementData", value = {}, partyButton = true },
	{ section = "who", field = "info", value = { fullName = "Player" } },
	{ section = "quick_join", field = "guid", value = "group-1" },
	{ section = "guild", field = "memberData", value = {} },
}
for _, data in ipairs(contextualRows) do
	local control = Frame("Button", root)
	control[data.field] = data.value
	if data.partyButton then control.PartyButton = Frame("Button", control) end
	ui:SelectSection(data.section)
	native:SetTargetButtonForFrame(root, control)
	control:OnSmartNavClick()
	Check(friendActions:IsOpen(root) and native.button.text == "Select" and bflMenuCalls == 0,
		"Content actions open without a native menu transition in " .. data.section)
	native.button.overrides.down()
	Tick()
	native.button:OnSmartNavClick()
	Tick()
	Check(control.clicks[1] == "RightButton" and native.button == control,
		"The context action uses the existing row handler and returns focus in " .. data.section)
	if data.section == "recent_allies" then
		modules.RecentAllies = { IsStreamerModeActive = function() return true end }
		control:OnSmartNavClick()
		Check(friendActions:IsOpen(root), "Recent Allies' player actions remain available in Streamer Mode")
		friendActions:Close(root)
		modules.RecentAllies = nil
	end
end
local recruit = Frame("Button", root)
recruit.recruitInfo = {}
ui:SelectSection("recruit_a_friend")
native:SetTargetButtonForFrame(root, recruit)
recruit:OnSmartNavClick()
Check(recruit.clicks[1] == "RightButton", "Recruitment rows open their native actions")
local accept = Frame("Button", root)
ui:SelectSection("friend_requests")
native:SetTargetButtonForFrame(root, accept)
Check(not accept.OnSmartNavClick, "Requests keep the native confirmation action")
local function PressRaidMenu()
	local anchor = assert(bindings.PAD1)
	assert(bindingButtons.PAD1 == "RightButton" and anchor.clickTypes[1] == "RightButtonUp")
	assert(anchor["menu-function"] == nil and not anchor.id and not anchor.name, "No add-on data is passed to the Blizzard raid-row handler")
	anchor.scripts.PreClick(anchor)
	if anchor.type2 == "click" then anchor:GetAttribute("clickbutton2"):Click("RightButton") end
	anchor.scripts.PostClick(anchor)
	return anchor
end
for _, useTable in ipairs({ false, true }) do
	ui.tableStyle = useTable
	ui:SelectSection("raid")
	local raidButton = Frame("Button", root)
	raidButton.groupIndex, raidButton.slotIndex = 1, 1
	raidButton.memberName, raidButton.unit, raidButton.raidIndex = "Grace-Realm", "raid2", 2
	raid.member = raidButton
	native:SetTargetButtonForFrame(root, raidButton)
	Tick()
	local anchor = PressRaidMenu()
	Check(currentMenu and currentMenu.unit == "raid2",
		"A sends a hardware binding to the native raid unit menu for the selected member")
	Tick()
	Check(not bindings.PAD1 and anchor:IsShown() and currentMenu, "A is released to the native menu while its anchor stays visible")
	local shown, hidden = shownCalls, hiddenCalls
	currentMenu:SmartNavigationCloseHandler()
	Tick()
	Check(gamepad.pendingRootReturn and shownCalls == shown and hiddenCalls == hidden,
		"BFL waits for Blizzard to return focus after native Back")
	raidButton.memberName = "Other-Realm"
	raid.member, raid.waiting = nil, true
	focus = root
	callbacks["Gamepad.RefreshFrameFocus"]()
	Tick()
	Check(gamepad.pendingRootReturn, "The bookmark survives a roster move before rows are ready")
	local moved = Frame("Button", root)
	moved.groupIndex, moved.slotIndex = 2, 1
	moved.memberName, moved.unit, moved.raidIndex = "Grace-Realm", "raid3", 3
	raid.member, raid.waiting = moved, nil
	gamepad:OnRaidRowsUpdated()
	Tick()
	Tick()
	Check(native.button == moved and not gamepad.pendingRootReturn and bindings.PAD1 == anchor,
		"Back restores the same member in their new group")
	if not useTable then
		anchor.ClearBindings = ClearOverrideBindings
		local handler = assert(load("return function(self, newstate)\n" .. anchor["_onstate-combat"] .. "\nend"))()
		restricted = true
		handler(anchor, "combat")
		gamepad.events.scripts.OnEvent(gamepad.events, "PLAYER_REGEN_DISABLED")
		Tick()
		Check(not bindings.PAD1 and not anchor.type2, "Combat disarms A and the action on the secure button")
		restricted = false
		gamepad.events.scripts.OnEvent(gamepad.events, "PLAYER_REGEN_ENABLED")
		Tick()
		Tick()
		Check(bindings.PAD1 == anchor and anchor:GetAttribute("unit") == moved.unit, "Leaving combat rearms A for the verified member")
	end
	moved.memberName = "Replaced-Realm"
	local before = raidMenuOpens
	PressRaidMenu()
	Check(raidMenuOpens == before, "A rejects a raid-token change between focus and hardware press")
	Tick()
	Check(not bindings.PAD1 and not anchor:IsShown(), "An invalid target releases A and hides the unused menu anchor")
end
ui.tableStyle = false

local edit = Frame("EditBox", root)
function edit:SetFocus() self.focused = true end
function edit:HasFocus() return self.focused end
function edit:ClearFocus() self.focused = nil end
native:SetTargetButtonForFrame(root, edit)
edit:OnSmartNavClick()
Check(edit:HasFocus() and root:SmartNavigationCloseHandler() and not edit:HasFocus(), "Back releases text focus")
root:SmartNavigationCloseHandler()
Check(native.button == ui.sideTabs[5] and closed == 0, "Back takes content to the active tab")
native:SetTargetButtonForFrame(root, edit)
edit:OnSmartNavClick()
native:SetTargetButtonForFrame(root, ui.sideTabs[5])
Check(not edit:HasFocus(), "Directional navigation out of a text field releases keyboard focus")

ScrollBoxConstants = { AlignNearest = -1, NoScrollInterpolation = true }
local list = Frame("Frame", root)
function list:GetDataProvider() return self end
function list:ScrollToNearestByPredicate(match, _, noInterpolation)
	-- Mirror the argument forwarding in Forever's Blizzard ScrollBox.
	self:ScrollToElementDataByPredicate(match, ScrollBoxConstants.AlignNearest, noInterpolation)
end
function list:ScrollToElementDataByPredicate(match, alignment, offset, noInterpolation)
	for _, control in ipairs(self.rows or { self.substitute }) do
		if match(control.data) then
			Check(offset == nil or type(offset) == "number", "ScrollBox requires a numeric offset when showing a row")
			Check(alignment == ScrollBoxConstants.AlignNearest and noInterpolation == ScrollBoxConstants.NoScrollInterpolation,
				"Bookmarks use nearest alignment and scroll immediately")
			control:Show()
			self.revealed = control
			return
		end
	end
end
function list:FindFrameByPredicate(match)
	for _, control in ipairs(self.rows or { self.substitute }) do
		if control:IsVisible() and match(control, control.data) then return control end
	end
end
function list:RegisterCallback(_, callback) self.changed = callback end
function list:UnregisterCallback() self.changed = nil end
local function Friend(uid, group)
	local row = Frame("Button", list)
	row.friendData = { uid = uid, type = "bnet" }
	row.data = { friend = row.friendData, groupId = group }
	function row:GetElementData() return self.data end
	return row
end
local row = Friend("bnet_friend", "friends")
list.substitute = Friend("bnet_friend", "friends")
list.rows = { row }
modules.FriendsList = {
	scrollBox = list,
	GetGamepadRowKind = function(_, data) return data.friend and "friend" end,
	ResolveFriendByUID = function(_, uid) if uid == row.friendData.uid then return row.friendData end end,
}
ui:SelectSection("friends")
native:SetTargetButtonForFrame(root, row)
Tick()
Check(bindings.PAD3 and bindings.PAD4 and bindings.PADRSTICK, "A focused friend in Modern owns X, Y and R3")
local function Prompt(key)
	for _, label in ipairs(friendActions.promptLabels) do
		if friendActions.footer:IsVisible() and label:IsVisible() and label.text:find("<controller-" .. key .. ">", 1, true) then
			return label
		end
	end
end
Check(Prompt("PAD1") and Prompt("PAD2") and Prompt("PAD3") and Prompt("PAD4") and Prompt("PADRSTICK"),
	"The footer shows the device glyphs and available friend actions")
row.friendData.noWhisper, row.friendData.noInvite = true, true
gamepad:UpdateActionBindings()
Check(not (Prompt("PAD3") or Prompt("PAD4") or bindings.PAD3 or bindings.PAD4) and Prompt("PADRSTICK"),
	"Unavailable social actions are hidden and unbound independently of More Actions")
row.friendData.noWhisper, row.friendData.noInvite = nil, nil
root.width, root.bottom = 185, 0
gamepad:UpdateActionBindings()
Check(friendActions.footer:GetHeight() > 28 and friendActions.footer.anchor[1] == "BOTTOMLEFT",
	"Prompts wrap at narrow widths and move above a panel at the bottom of the screen")
root.width, root.bottom = nil, nil
gamepad:UpdateActionBindings()
row:OnSmartNavClick()
Check(not currentMenu and row.clicks[1] == "LeftButton", "A selects the friend without opening the context menu")

local shownBeforeActions, hiddenBeforeActions = shownCalls, hiddenCalls
local function Press(key)
	local button = assert(bindings[key], "Missing temporary binding for " .. key)
	button.scripts.OnClick(button)
end
Press("PADRSTICK")
Tick()
Check(friendActions:IsOpen(root) and native.button.text == "Favorite" and not currentMenu,
	"R3 opens the addon action menu and focuses its first action")
Check(not next(bindings) and Prompt("PAD1") and Prompt("PAD2") and not Prompt("PADRSTICK"),
	"The action menu shows only navigation prompts")
native.button:OnSmartNavClick()
Tick()
Check(favorite and native.button == row, "Favorite activation returns focus to the friend")
Press("PADRSTICK")
friendActions:Focus(2)
native.button:OnSmartNavClick()
Tick()
Check(note == 1 and native.button == row, "Set Note uses the friend action for the selected row")
Press("PADRSTICK")
friendActions:Focus(3)
native.button:OnSmartNavClick()
native.button:OnSmartNavClick()
Check(group and native.button.text == "[+] Custom Group", "Group membership toggles and updates the checkbox")
root:SmartNavigationCloseHandler()
Check(friendActions:IsOpen(root) and native.button.text == "Groups  >", "Back returns to the Groups entry")
root:SmartNavigationCloseHandler()
Tick()
Check(not friendActions:IsOpen(root) and native.button == row and Prompt("PADRSTICK"), "Back returns to the friend row")
Press("PAD3")
Check(nativeWhispers == 1 and not next(bindings), "X opens Blizzard chat and releases BFL's bindings")
Check(not currentMenu and focus == chat, "X does not show any context menu")

row.data = { friend = row.friendData, groupId = "otherGroup" }
list.rows = { list.substitute, row }
list.substitute:Hide()
native.deferPanelOpen = true
chat:SmartNavigationCloseHandler()
Tick()
Check(gamepad.pendingRootReturn and not next(bindings), "The return is retained while native navigation still belongs to chat")
native.deferPanelOpen = false
manager.isUIFocused = false
callbacks["Gamepad.RefreshFrameFocus"]()
Tick()
Check(gamepad.pendingRootReturn and cursorHidden, "The return waits for Blizzard to resume UI focus")
manager.isUIFocused = true
callbacks["Gamepad.RefreshFrameFocus"]()
Tick()
Check(list.revealed == list.substitute and native.button == list.substitute,
	"B reveals and focuses the same friend when the replacement row starts off-screen")
Check(bindings.PAD3 and bindings.PAD4, "Returning to the row restores its bindings")

Press("PAD4")
Check(invites == 1 and native.button == list.substitute and not currentMenu,
	"Y invites one eligible target without moving focus or opening a menu")
multipleAccounts = true
Press("PAD4")
Tick()
Check(friendActions:IsOpen(root) and not next(bindings) and not currentMenu, "Y opens the in-panel chooser when ambiguous")
root:SmartNavigationCloseHandler()
Tick()
Check(not friendActions:IsOpen(root) and invites == 1 and native.button == list.substitute,
	"B cancels character selection and restores the original friend")
Press("PAD4")
native.button:OnSmartNavClick()
Tick()
Check(invites == 2 and native.button == list.substitute, "A confirms an exact character and restores focus")
multipleAccounts = false

ui.tableStyle = true
Press("PAD3")
Check(nativeWhispers == 2, "X works for the shared friend row in Table")
chat.skipEditEvent = true
list.substitute.data.groupId = "moved"
list.rows = { list.substitute }
list.substitute:Hide()
list.revealed = nil
chat:SmartNavigationCloseHandler()
Tick()
Check(native.button == list.substitute and list.revealed == list.substitute,
	"Table can resume on the same friend after a group change and without a separate edit-box event")
chat.skipEditEvent = false
Press("PAD4")
Check(invites == 3, "Y works for the shared friend row in Table")
ui.tableStyle = false
Check(shownCalls == shownBeforeActions and hiddenCalls == hiddenBeforeActions and registered[root],
	"The actions never re-register the BFL frame or call into Blizzard's binding stack")

root.SendMessageButton = Frame("Button", root)
local messageTarget = row.friendData
function modules.FriendsList:ResolveSelectedFriend() return messageTarget end
for _, useTable in ipairs({ false, true }) do
	ui.tableStyle = useTable
	native:SetTargetButtonForFrame(root, root.SendMessageButton)
	Tick()
	messageTarget = useTable and list.substitute.friendData or row.friendData
	local before = nativeWhispers
	root.SendMessageButton:OnSmartNavClick()
	Check(nativeWhispers == before + 1 and whisperRecipient == messageTarget and focus == chat,
		"Send Message opens direct Blizzard chat for the current friend without mouse focus")
	chat:SmartNavigationCloseHandler()
	Tick()
	Check(native.button == root.SendMessageButton and not gamepad.pendingRootReturn,
		"Back from Send Message restores the initiating control")

	native:SetTargetButtonForFrame(root, list.substitute)
	local menu = Frame("Frame")
	function menu:GetOwnerRegion() return list.substitute end
	currentMenu, focus = menu, menu
	callbacks["MenuProxy.OnShow"](menu)
	local character = { type = "wow", name = "Player-Realm" }
	Check(gamepad:WhisperFromMenu(menu, character, true) and whisperRecipient == character and whisperCharacterContext,
		"The active BFL menu opens the same direct whisper path for a character outside the friend list")
	currentMenu = nil
	callbacks["MenuProxy.OnClose"](menu)
	Tick()
	Check(gamepad.pendingRootReturn and gamepad.pendingRootReturn.edit == chatEdit,
		"The native menu close keeps the pending chat bookmark")
	chat:SmartNavigationCloseHandler()
	Tick()
	Check(native.button == list.substitute and not gamepad.pendingRootReturn,
		"Back after menu Whisper returns to the originating row")
	Check(not gamepad:WhisperFromMenu(menu, character, true), "A released menu cannot reopen the chat")
end
ui.tableStyle = false

local prior = list.substitute.friendData
list.substitute.friendData = row.friendData
Press("PAD4")
Check(invites == 3, "A recycled row cannot invite a different friend from a stale binding")
list.substitute.friendData = prior
GamepadRadial:Show()
callbacks["Gamepad.ShowMainMenu"]()
Tick()
Check(not next(bindings), "BFL releases X and Y while the radial is open")
GamepadRadial:Hide()
callbacks["Gamepad.HideMainMenu"]()
Tick()
Check(bindings.PAD3 and bindings.PAD4, "BFL regains X and Y after the radial closes")
ui.modern = false
gamepad:RequestRefresh(true)
Tick()
Check(not next(bindings), "The layout teardown releases action bindings even without a separate focus event")
ui.modern = true
gamepad:RequestRefresh(true)
Tick()
native:SetTargetButtonForFrame(root, list.substitute)
Tick()
list.rows = nil

local popup = Frame("Frame")
BFLInputDialog = popup
popup.button2 = Frame("Button", popup)
gamepad:WatchPanel(popup)
Tick()
Check(focus == popup, "Owned dialog receives native focus")
native:SetTargetButtonForFrame(popup, popup.button2)
popup:SmartNavigationCloseHandler()
Check(popup.button2.clicks[1] == "LeftButton", "Back uses the dialog cancellation path")
popup:Hide()
Tick()
Check(focus == root and not registered[popup] and native.button == list.substitute,
	"Closing a dialog restores the original control in the parent panel")

ui.tableStyle = true
tableView.header = Frame("Button", root)
native:SetTargetButtonForFrame(root, tableView.header)
tableView.header:OnSmartNavClick()
Check(tableView.opened == tableView.header, "Table reuses the same navigation and exposes header actions")
tableView.nextHeader = Frame("Button", root)
Check(tableView.header.overrides.right(), "Table uses its column order when moving right")
Tick()
Check(native.button == tableView.nextHeader, "Table focuses the newly revealed adjacent column")

restricted = true
gamepad:SetEnabled(false)
Tick()
Check(registered[root] and gamepad.events.events.PLAYER_REGEN_ENABLED, "Protected cleanup waits for combat to end")
restricted = false
gamepad.events.scripts.OnEvent(gamepad.events, "PLAYER_REGEN_ENABLED")
Tick()
Check(not registered[root] and not root.SmartNavigationOnSelect and not tableView.header.OnSmartNavClick
	and next(gamepad.events.events) == nil, "Disable detaches panels, callbacks and event listeners")
gamepad:OnPlayerLogin()
Tick()
Check(db.foreverGamepadEnabled == false and not gamepad.enabled and not registered[root]
	and next(gamepad.events.events) == nil, "An explicitly disabled profile stays disabled on login with Gamepad UI active")
ui.modern = false
gamepad:SetEnabled(true)
Tick()
Check(not registered[root] and not root.SmartNavigationOnSelect, "Legacy is excluded")
ui.modern = true
gamepad:RequestRefresh(true)
Tick()
mode = false
focus, registered = nil, {}
gamepad.events.scripts.OnEvent(gamepad.events, "INPUT_DEVICE_INTERFACE_TRANSITION")
Tick()
Check(next(gamepad.panels) == nil and not root.SmartNavigationOnSelect, "Mouse/keyboard interface drops prototype ownership")
Check(refreshed > 0 and closed == 0, "The native focus graph was refreshed without closing the window")

mode = true
root:Hide()
Tick()
native.button = nil
GamepadRadial:Show()
root:Show()
Tick()
Check(not registered[root], "Does not claim controls while the radial retains its bindings")
GamepadRadial:Hide()
assert(callbacks["Gamepad.HideMainMenu"], "Tracks the native radial-close event")()
Check(not registered[root], "Waits until the native OnHide has finished restoring focus")
Tick()
Check(registered[root] and focus == root and native.button == ui.sideTabs[1], "Opening from the radial acquires native focus")

root:Hide()
Tick()
GamepadRadial:Show()
Check(gamepad:TryShowRootPanel(root) and openPanelCalls == 1, "Floating Modern window uses the native panel open notification")
local showCount = shownCalls
cursorHidden = true
Tick()
Check(shownCalls == showCount, "Does not retry native registration while the radial is visible")
GamepadRadial:Hide()
callbacks["Gamepad.HideMainMenu"]()
-- The frame manager remembers the panel after the radial closes even if
-- Smart Navigation has yet to attach its cursor.
local hideCount = hiddenCalls
native.focusOverride = GamepadRadial
Tick()
Check(shownCalls == showCount and hiddenCalls == hideCount and registered[root]
	and not cursorHidden and native.button == ui.sideTabs[1],
	"Repairs the cursor after a radial handoff without recycling the native registration")
root:Hide()
Check(gamepad.selected == nil and next(bindings) == nil, "Closing the window clears the selection and action bindings immediately")
root:Show()
cursorHidden = true
native.focusOverride = GamepadRadial
Tick()
Check(native.button == ui.sideTabs[1] and not cursorHidden and hiddenCalls == hideCount,
	"Rapid reopen replaces stale cursor state without removing a reopened panel")
local main = assert(io.open((arg[1] or ".") .. "/BetterFriendlist.lua", "r"))
local hideSource = assert(main:read("*a"):match("(function HideBetterFriendsFrame%(%)%s*.-\nend)"))
main:close()
local layout = { useUIPanelSystem = false }
local hideFrame = assert(load(hideSource .. "\nreturn HideBetterFriendsFrame", "@HideBetterFriendsFrame", "t", setmetatable({
	BFL = addon,
	BetterFriendlistDB = layout,
	GetFriendsList = function() end,
}, { __index = _G })))()
hideFrame()
Check(not root:IsShown() and closePanelCalls == 0 and registered[root],
	"Closing the floating frame avoids the synchronous HideUIPanel callback")
Tick()
Check(not registered[root], "The existing OnHide refresh releases the floating window's gamepad registration")
layout.useUIPanelSystem = true
root:Show()
Tick()
hideFrame()
Tick()
Check(closePanelCalls == 1 and not registered[root], "A window using panel layout still closes through Blizzard's layout manager")
layout.useUIPanelSystem = false
Tick()
ui.modern = false
Check(not gamepad:TryShowRootPanel(root) and openPanelCalls == 1, "Legacy stays on its existing window open path")

gamepad:ApplyEnabled(false)
Tick()
Check(db.foreverGamepadEnabled and not gamepad.enabled, "Session cleanup keeps the saved opt-in")
gamepad:OnPlayerLogin()
Tick()
Check(gamepad.enabled and gamepad.events.events.INPUT_DEVICE_INTERFACE_TRANSITION, "Login restores the saved opt-in through the registered DB module")

ui.modern, ui.selected = true, "friends"
local friendList = { scrollBox = list }
function friendList:GetGamepadRowKind(data) return data and data.kind end
function friendList:ToggleGroup(id) self.toggled = id end
modules.FriendsList = friendList
local friend = list.substitute
local friendsTab = ui.sideTabs[1]
root:Show()
Tick()
Check(type(friendsTab.overrides.left) == "function", "Right-side Friends tab has a direct route into the list")
ui.side = "left"
gamepad:RestoreSelection(root)
Check(type(friendsTab.overrides.right) == "function", "The list entry route follows the side-tab position")
friendsTab:OnSmartNavClick()
Check(native.button == friend and native.scrollPanel == root and native.scrollBox == list, "Confirming the active tab focuses the first friend and activates list scrolling")
Check(next(friendsTab.overrides) == nil, "Leaving the tab restores its normal navigation overrides")

local anchor = gamepad:GetContextMenuOwner(friend)
friend:Hide()
Check(anchor:IsVisible() and anchor.anchor == friend, "Recycling a row cannot hide the native menu's owner")
local closeCalls = 0
local function OpenMenuFor(owner)
	currentMenu = {
		GetOwnerRegion = function() return owner end,
		Close = function()
			Check(root:IsShown() and registered[root], "Closes the menu while its panel still owns native focus registration")
			currentMenu = nil
			closeCalls = closeCalls + 1
		end,
	}
end
OpenMenuFor(Frame("Button"))
gamepad:CloseOwnedMenu(root)
Check(closeCalls == 0, "Does not close unrelated Blizzard menus")
OpenMenuFor(anchor)
gamepad:CloseOwnedMenu(root)
Check(closeCalls == 1 and not currentMenu, "Closes an owned menu ahead of panel teardown")
friend:Show()
native:SetTargetButtonForFrame(root, friend)
OpenMenuFor(anchor)
callbacks["MenuProxy.OnShow"](currentMenu)
native:SetTargetButtonForFrame(root, ui.sideTabs[1])
callbacks["MenuProxy.OnClose"](currentMenu)
currentMenu = nil
Tick()
Check(native.button == friend, "An owned native menu restores the saved row after Blizzard changes the selection")
OpenMenuFor(anchor)
callbacks["MenuProxy.OnShow"](currentMenu)
native:SetTargetButtonForFrame(root, friendsTab)
focus = currentMenu
callbacks["MenuProxy.OnClose"](currentMenu)
currentMenu = nil
Tick()
Check(gamepad.pendingRootReturn, "A menu keeps its bookmark while the native handoff is pending")
focus = root
callbacks["Gamepad.RefreshFrameFocus"]()
Tick()
Check(native.button == friend and not gamepad.pendingRootReturn, "A delayed menu handoff restores the original row")

local group = Frame("Button", list)
group.data = { kind = "group", groupId = "friends" }
function group:GetElementData() return self.data end
group.CollapseButton = Frame("Button", group)
friend:Show()
friend.data.kind = "friend"
friend.data.groupId = "friends"
local divider = Frame("Frame", list)
divider.data = {}
local nextFriend = Friend("bnet_second", "friends")
nextFriend.data.kind = "friend"
nextFriend:Hide()
list.rows = { group, friend, divider, nextFriend }
function list:FindElementData(index) return self.rows[index].data end
function list:FindElementDataIndex(data)
	for index, frame in ipairs(self.rows) do if frame.data == data then return index end end
end
function list:GetDataProviderSize() return #self.rows end
function list:FindFrame(data)
	local index = self:FindElementDataIndex(data)
	return index and self.rows[index]
end
function list:ScrollToNearest(index) self.rows[index]:Show(); self.lastScrollIndex = index end
root.FriendsTabHeader = { SearchBox = edit }
native:SetTargetButtonForFrame(root, group.CollapseButton)
group.CollapseButton:OnSmartNavClick()
Check(friendList.toggled == "friends", "A toggles a group even when focused on its nested collapse button")
Check(group.CollapseButton.overrides.down(), "Down uses the list model")
Tick()
Check(native.button == friend, "Moves from the group header to its first friend")
Check(friend.overrides.down(), "Moves past the divider")
Tick()
Check(native.button == nextFriend and list.lastScrollIndex == 4, "Scrolls a pooled contact into view before selecting it")
root:SmartNavigationCloseHandler()
friendsTab:OnSmartNavClick()
Check(native.button == nextFriend, "B then A returns to the remembered contact")
root:SmartNavigationCloseHandler()
Check(friendsTab.overrides.right(), "The inward direction reaches remembered content")
Tick()
Check(native.button == nextFriend, "Inward navigation uses the same contact bookmark")
native:SetTargetButtonForFrame(root, edit)
Check(edit.overrides.down(), "Search has an explicit route to the list")
Tick()
Check(native.button == group, "Down from search returns to the group header")
Check(group.overrides.up(), "Up from the first entry leads to search")
Tick()
Check(native.button == edit, "The search and the list can be reached in both directions")
native:SetTargetButtonForFrame(root, friend)
list.rows = { group, divider, nextFriend }
gamepad:RequestRefresh(true)
Tick()
Check(native.button == group, "A disappearing friend returns focus to the still visible group header")

ui:SelectSection("friend_requests")
local requestCards = Frame("Frame", root)
function requestCards:GetDataProvider() return self end
function requestCards:ScrollToElementDataByPredicate() end
function requestCards:FindFrameByPredicate(predicate)
	if predicate(self.card, self.card.data) then return self.card end
end
function requestCards:RegisterCallback() end
function requestCards:UnregisterCallback() end
local function RequestCard()
	local card = Frame("Button", requestCards)
	card.data = { inviteID = 73 }
	function card:GetElementData() return self.data end
	card.DeclineButton = Frame("Button", card)
	return card
end
local originalCard = RequestCard()
requestCards.card = originalCard
native:SetTargetButtonForFrame(root, originalCard.DeclineButton)
local savedRequest = gamepad.selected
originalCard:Hide()
requestCards.card = RequestCard()
Check(gamepad:RestoreSelection(root, savedRequest) and native.button == requestCards.card.DeclineButton,
	"A recycled request restores Decline on the matching card")
wipe(gamepad.sectionSelections)

local function SingleRowList(control, parent)
	local scrollBox = Frame("Frame", parent or root)
	function scrollBox:FindFrameByPredicate(predicate)
		if predicate(control) then return control end
	end
	return scrollBox
end

local request = Frame("Frame", root)
request.AcceptButton = Frame("Button", request)
local ally = Frame("Button", root)
ally.PartyButton = Frame("Button", ally)
local whoSearch, guildSearch = Frame("EditBox", root), Frame("EditBox", root)
local raidInfo, join, recruiter = Frame("Button", root), Frame("Button", root), Frame("Button", root)
root.RecentAlliesFrame = { ScrollBox = SingleRowList(ally) }
ui.root = { RequestsFrame = { ScrollBox = SingleRowList(request) } }
root.WhoFrame, root.GuildFrame = { EditBox = whoSearch }, { SearchBox = guildSearch }
root.RaidFrame = { ControlPanel = { RaidInfoButton = raidInfo } }
root.QuickJoinFrame = { ContentInset = { ScrollBoxContainer = { ScrollBox = SingleRowList(join) } } }
root.RecruitAFriendFrame = { RecruitList = { ScrollBox = SingleRowList(recruiter) } }
for index, control in ipairs({ nextFriend, ally, request.AcceptButton, whoSearch, raidInfo, join, guildSearch, recruiter }) do
	local tab = ui.sideTabs[index]
	ui:SelectSection(tab.sectionID)
	native:SetTargetButtonForFrame(root, tab)
	Check(type(tab.overrides.right) == "function", "The tab links to visible content in " .. tab.sectionID)
	tab:OnSmartNavClick()
	Check(native.button == control, "A can enter the active tab's content in " .. tab.sectionID)
	root:SmartNavigationCloseHandler()
	Check(native.button == tab and closed == 0, "B returns to the tab from " .. tab.sectionID)
end
report(string.format("[OK] Forever gamepad smoke (%d checks).", checks))
