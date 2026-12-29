-- Lua 5.4: lua tools/BFL-RaidMenuSmoke.lua <repo> <Retail UI source>
-- Tests BFL's route and Blizzard's menu handler with mocked frames and roster.
local repo, retail = assert(arg[1]), assert(arg[2])
local AddOns = dofile(repo .. "/tools/BFL-SmokeAddOns.lua")

local function read(path)
	local file = assert(io.open(path, "rb"))
	local text = file:read("*a")
	file:close()
	return text
end

local function between(text, start, finish)
	local first = assert(text:find(start, 1, true))
	local last = assert(text:find(finish, first + #start, true))
	return text:sub(first, last - 1)
end

local combat, delegatedMenu, context = false
local roster = { "Ada", "Grace" }
local unitNames, events = {}, {}
local shortcuts = {
	mainTank = { modifier = "SHIFT", button = "RightButton" },
	mainAssist = { modifier = "CTRL", button = "RightButton" },
}
local secret = {}
local BFL = { HasSecretValues = true, IsMainline = true }
function BFL:IsSecret(value) return value == secret end
local db = { Get = function(_, key, default) if key == "raidShortcuts" then return shortcuts end return default end }
function BFL:GetModule(name) if name == "DB" then return db end end
function BFL:RegisterEventCallback(event, callback) events[event] = callback end
BFL.AreRegionalUniqueNamesEnabled = function() return false end
local env = setmetatable({
	BFL = BFL,
	RaidFrame = {},
	RAID_MEMBERS_TO_DISPLAY = 40,
	InCombatLockdown = function() return combat end,
	UnitExists = function(unit) return unit == "raid1" or unit == "raid2" end,
	GetRaidRosterInfo = function(index) return roster[index], 0, 1 end,
	UnitFullName = function(unit)
		local name = unitNames[unit]
		return name and name[1], name and name[2]
	end,
	UnitName = function() return "Unknown" end,
	IsInRaid = function() return true end,
	IsInGroup = function() return true end,
	GetNumGroupMembers = function() return #roster end,
	wipe = function(items) for key in pairs(items) do items[key] = nil end end,
	RegisterStateDriver = function() end,
	UnitPopup_OpenMenu = function(menu, data)
		delegatedMenu, context = menu, data
	end,
}, { __index = _G })
env._G = env
local core = read(repo .. "/Core.lua")
assert(load(between(core, "function BFL:IsPendingRaidRosterName(", "-- Get a safe"), "@Core.lua", "t", env))()
local raidCode = read(repo .. "/Modules/RaidFrame.lua")
local raidWindow = read(repo .. "/BetterFriendlist_SocialViews/RaidWindow.lua")
local code = between(raidCode, "local function IsPendingRaidRosterName(", "local function SafeSetFont(")
	.. between(raidCode, "local function GetUnitRosterName(", "-- CONSTANTS")
	.. between(raidCode, "local SORT_MODE_GROUP =", "-- Tab modes")
	.. between(raidCode, "local function IsRaidFrameVisible()", "function RaidFrame:ShouldDisplayMainTankAndAssist()")
	.. between(raidCode, "local function PositionRaidAssignmentTooltipHitboxes(", "local function UpdateRaidAssignmentIcons(")
	.. "\nRaidFrame.EnsureAssignmentTooltipForTest = EnsureRaidAssignmentTooltip\n"
	.. between(raidCode, "function RaidFrame:RegisterEvents(", "-- ROSTER MANAGER")
	.. between(raidCode, "function RaidFrame:UpdateRaidMembers(", "-- MEMBER BUTTON MANAGEMENT")
	.. between(raidCode, "local RAID_SHORTCUT_MODIFIERS", "--- Apply configured shortcuts")
	.. between(raidWindow, "local function ClearRaidButtonAttributes(", "function RaidFrame:CacheFontSettings(")
	.. between(raidCode, "function RaidFrame:RefreshRosterView(", "function RaidFrame:ResolveReadyCheckButtonState(")
	.. between(raidWindow, "function RaidFrame:PositionSecureProxyForButton(", "function RaidFrame:ResolveMemberButton(")
	.. between(raidWindow, "function RaidFrame:UpdateAllMemberButtons(", "function RaidFrame:InitializeMemberButtons(")
assert(load(code, "@Modules/RaidFrame.lua", "t", env))()

local native = read(AddOns(retail) .. "/Blizzard_RaidUI/Mainline/Blizzard_RaidUI.lua")
assert(load(between(native, "function RaidGroupButton_OpenMenu(", "function RaidGroupButton_OnLoad("),
	"@Blizzard_RaidUI.lua", "t", env))()
local nativeSocial = read(AddOns(retail) .. "/Blizzard_RaidFrame/Mainline/RaidFrameSocialView.lua")
env.RaidFrameSocialPlayerMixin = {}
assert(load(between(nativeSocial, "function RaidFrameSocialPlayerMixin:OnClick(", "function RaidFrameSocialPlayerMixin:RefreshDragVisual("),
	"@RaidFrameSocialView.lua", "t", env))()
local nativeActions = read(AddOns(retail) .. "/Blizzard_FrameXML/SecureTemplates.lua")
local nativeEntries = read(AddOns(retail) .. "/Blizzard_UnitPopupShared/UnitPopupSharedButtonMixins.lua")
local copiedName
env.SECURE_ACTIONS, env.UnitPopupCopyCharacterNameButtonMixin = {}, {}
env.CopyToClipboard = function(value) copiedName = value end
env.NameUtil = { GetFullNameWithoutRealm = function(name) return name end }
assert(load(between(nativeActions, "SECURE_ACTIONS.togglemenu =", "SECURE_ACTIONS.actionbar =")
	.. between(nativeActions, "local function SecureAction_ManageAssignment(", "SECURE_ACTIONS.attribute ="),
	"@SecureTemplates.lua", "t", env))()
assert(load(between(nativeEntries, "function UnitPopupCopyCharacterNameButtonMixin:OnClick(",
	"function UnitPopupCopyCharacterNameButtonMixin:CanShow("), "@UnitPopupSharedButtonMixins.lua", "t", env))()

local attributes = {}
local scripts = {}
local modifier = ""
local function noOp() end
env.Enum = { ForbiddenAspect = { ScriptedInput = {} } }
env.UnitIsUnit, env.UnitIsOtherPlayersBattlePet, env.UnitIsOtherPlayersPet = noOp, noOp, noOp
env.UnitIsPlayer, env.UnitInRaid = function() return true end, function() return true end
local proxy = {
	SetAttribute = function(_, key, value) assert(not combat); attributes[key] = value end,
	SetScript = function(_, key, value) scripts[key] = value end,
	SetPassThroughButtons = function(self, ...) self.passThrough = { ... } end,
	Show = function(self) assert(not combat); self.shown = true end,
	Hide = function(self) assert(not combat); self.shown = false end,
	ClearAllPoints = function() assert(not combat) end,
	SetMouseClickEnabled = function(self, enabled) assert(not combat); self.clickEnabled = enabled end,
	SetMouseMotionEnabled = function(self, enabled) assert(not combat); self.motionEnabled = enabled end,
	IsMouseOver = function() return true end,
	IsVisible = function(self) return self.shown end,
	SetFrameLevel = function(self, level) assert(not combat); self.frameLevel = level end,
	SetFrameStrata = noOp, RegisterForClicks = noOp,
}
env.CreateFrame = function(_, _, _, template)
	assert(template == "SecureActionButtonTemplate,SecureHandlerStateTemplate")
	return proxy
end
env.SecureButton_GetModifiedAttribute = function(_, attribute, button)
	local suffix = assert(({ LeftButton = 1, RightButton = 2, MiddleButton = 3 })[button])
	return attributes[modifier .. attribute .. suffix]
end
local raid = env.RaidFrame
function raid:PositionSecureProxyForButton() return true end

local function isShown() return true end
local row = { unit = "raid2", name = "Grace", groupIndex = 5, slotIndex = 1, memberData = {},
	IsVisible = isShown, IsMouseOver = isShown, GetFrameLevel = function() return 30 end }
raid.memberButtons = { { row } }
env.BetterFriendsFrame = { IsShown = isShown, RaidFrame = { IsShown = isShown } }
local foci = { row }
env.GetMouseFoci = function() return foci end
local pendingRefresh, recoveryTick
env.C_Timer = { NewTimer = function(delay, callback)
	assert(delay == 0 and not pendingRefresh)
	pendingRefresh = callback
	return { Cancel = function() pendingRefresh = nil end }
end, NewTicker = function(interval, callback)
	assert(interval == 0.05 and not recoveryTick)
	recoveryTick = callback
	return { Cancel = function() recoveryTick = nil end }
end }
local function runRefresh()
	local callback = assert(pendingRefresh)
	pendingRefresh = nil
	callback()
end
env.IsModifierKeyDown = function() return modifier ~= "" end
assert(raid:ShowSecureProxyForButton(row))
assert(proxy.shown and proxy.clickEnabled and not proxy.motionEnabled,
	"The secure proxy receives clicks without taking hover from the icon or the member row")
assert(proxy.frameLevel == 34, "The proxy sits above the row's +3 hit boxes and leaves headroom for Blizzard's menu layers")
local function rightClick()
	scripts.PreClick(proxy, "RightButton")
	local action = attributes.type2
	assert(not attributes["menu-function"] and not proxy.id and not proxy.name,
		"The add-on proxy never supplies the raw owner fields to Blizzard's raid-row handler")
	delegatedMenu, context = nil, nil
	if action then env.SECURE_ACTIONS[action](proxy, attributes.unit, "RightButton", false, false) end
	scripts.PostClick(proxy, "RightButton")
	return action
end
assert(not rightClick() and not delegatedMenu, "An unavailable native roster never substitutes another menu")
local blizzard = {
	id = 2, unit = "raid2", name = "Grace", IsVisible = function(self) return self.visible end,
	HasAccessConstraints = function(self) return self.restricted end,
	HasAnyForbiddenAspects = function(self) return self.forbidden end,
	Click = function(self, button)
		assert(self == env.RaidGroupButton2 and button == "RightButton")
		env.RaidGroupButton_OpenMenu(self)
	end,
}
env.RaidGroupButton2 = blizzard
assert(not rightClick(), "A hidden legacy Blizzard raid button cannot own a Mainline menu")
blizzard.visible, blizzard.restricted = true, true
assert(not rightClick(), "A restricted delegate is not clicked")
blizzard.restricted, blizzard.forbidden = false, true
assert(not rightClick(), "A scripted-input restriction is respected")
blizzard.forbidden = false
blizzard.name = "Wrong member"
assert(not rightClick(), "A stale Blizzard roster row cannot receive the click")
blizzard.name = "Grace"
assert(rightClick() == "click" and delegatedMenu == "RAID" and context.unit == "raid2")
assert(context.ownerFrame == nil or context.ownerFrame == blizzard)
foci = {}
raid:QueueHoveredSecureProxyRefresh()
runRefresh()
assert(not proxy.shown and (context.ownerFrame == nil or context.ownerFrame == blizzard),
	"Leaving the proxy cannot hide the native menu owner")
-- Mock Blizzard's name resolution at the menu entry boundary. The entry
-- itself is Blizzard's production callback, including on the fallback route.
context.name = "Grace"
env.UnitPopupCopyCharacterNameButtonMixin:OnClick(context)
assert(copiedName == "Grace")
foci = { row }
assert(raid:ShowSecureProxyForButton(row))
blizzard.visible = false
local social = {
	id = 2, unit = "raid2", name = "Grace",
	IsVisible = function() return false end,
	HasAccessConstraints = function() return false end,
	HasAnyForbiddenAspects = function() return false end,
	Click = env.RaidFrameSocialPlayerMixin.OnClick,
}
env.SocialUIFrame = { RaidFrame = { players = { social } } }
assert(rightClick() == "click" and attributes.clickbutton2 == social and delegatedMenu == "RAID" and not context.ownerFrame,
	"Blizzard's Social UI row opens exact RAID without using the hidden row as its menu owner")
context.name, copiedName = "Grace", nil
env.UnitPopupCopyCharacterNameButtonMixin:OnClick(context)
assert(copiedName == "Grace")
env.issecurevariable = function(frame) return frame ~= social end
assert(not rightClick() and not delegatedMenu, "A tainted Social UI record is not clicked")
env.issecurevariable = nil
env.SocialUIFrame = nil

local createProxy, registerDriver = env.CreateFrame, env.RegisterStateDriver
local host = { Hide = function(self) self.shown = false end, SetSize = noOp, SetPoint = noOp, SetAlpha = noOp }
local view = { SetAllPoints = noOp, UnregisterEvent = noOp }
env.RaidFrameSocialMixin = {}
env.CreateFrame = function(frameType, name, parent, template)
	if template == "SecureHandlerStateTemplate" then return host end
	if template == "RaidFrameSocialTemplate" then
		assert(parent == host, "The native template is instantiated in the add-on's own host")
		return view
	end
	return createProxy(frameType, name, parent, template)
end
env.RegisterStateDriver = function(frame, state, rule)
	assert(frame == host and state == "visibility" and rule == "[group:raid,nocombat] show;hide")
	host.shown = true
	view.players = { social }
end
env.UnregisterStateDriver = function(frame, state) assert(frame == host and state == "visibility") end
assert(rightClick() == "click" and delegatedMenu == "RAID" and not context.ownerFrame,
	"A cold raid roster is supplied by Blizzard's native template, without opening Blizzard's Social window")
assert(raid.nativeRaidMenuDriver and host.shown and raid.nativeRaidMenuView == view)
raid:HideNativeRaidMenuView()
assert(not raid.nativeRaidMenuDriver and not host.shown)
assert(not raid:GetNativeRaidMenuTarget("raid2", 2, "Grace"), "A closed host cannot supply a stale target")
env.RaidFrameSocialMixin = nil
env.CreateFrame, env.RegisterStateDriver = createProxy, registerDriver

assert(attributes["shift-type2"] == "maintank" and attributes["ctrl-type2"] == "mainassist")
assert(attributes["shift-action2"] == "toggle" and attributes["ctrl-action2"] == "toggle")
local assignments = {}
env.GetPartyAssignment = function(role, unit) return assignments[role] == unit end
env.SetPartyAssignment = function(role, unit) assignments[role] = unit end
env.ClearPartyAssignment = function(role) assignments[role] = nil end
for prefix, role in pairs({ ["shift-"] = "maintank", ["ctrl-"] = "mainassist" }) do
	modifier = prefix
	scripts.PreClick(proxy, "RightButton")
	env.SECURE_ACTIONS[attributes[prefix .. "type2"]](proxy, attributes.unit, "RightButton")
	assert(assignments[role] == "raid2", "Blizzard's secure assignment targets the hovered member")
	env.SECURE_ACTIONS[attributes[prefix .. "type2"]](proxy, attributes.unit, "RightButton")
	assert(assignments[role] == nil, "The same shortcut clears that assignment")
end
modifier = ""
for pair, prefix in pairs({ ["SHIFT-CTRL"] = "ctrl-shift-", ["SHIFT-ALT"] = "alt-shift-", ["CTRL-ALT"] = "alt-ctrl-" }) do
	shortcuts.mainTank = { modifier = pair, button = "Button4" }
	raid:HideSecureProxy()
	raid:RefreshHoveredSecureProxy()
	assert(attributes[prefix .. "type4"] == "maintank", prefix)
end
shortcuts.mainTank = { modifier = "SHIFT", button = "LeftButton" }
shortcuts.mainAssist = { modifier = "NONE", button = "Button3" }
raid:HideSecureProxy()
raid:RefreshHoveredSecureProxy()
assert(proxy.shown and proxy.visualButton == row, "Rebuild the proxy without a fresh mouse-enter event")
assert(attributes["shift-type1"] == "maintank" and attributes.type3 == "mainassist")
assert(not attributes["shift-type2"] and not attributes["ctrl-type2"])
assert(not attributes["ctrl-shift-type4"] and not attributes["alt-shift-type4"] and not attributes["alt-ctrl-type4"])
assert(#proxy.passThrough == 1 and proxy.passThrough[1] == "LeftButton", "Keep unmodified drag on the visual row")
modifier = "shift-"
raid:UpdateSecureProxyMouseButtons(proxy)
assert(#proxy.passThrough == 0, "The protected proxy receives the assigned Shift+Left click")
modifier = "ctrl-"
raid:UpdateSecureProxyMouseButtons(proxy)
assert(proxy.passThrough[1] == "LeftButton", "Ctrl+Left remains available for multi-selection")
modifier = ""
roster[2] = "Changed while hovered"
scripts.PreClick(proxy, "RightButton")
assert(not proxy.shown and attributes.type2 == nil and attributes.type3 == nil and attributes.unit == nil,
	"A roster replacement between hover and click cancels the menu and secure shortcuts")
roster[2] = "Grace"

-- A stationary cursor stays on the exact same icon hit box while the slot's
-- player changes. Exercise the actual tooltip scripts and redraw callback.
env.CreateFrame = function(frameType, _, parent)
	assert(frameType == "Frame" and parent == row)
	return {
		EnableMouse = noOp, SetPassThroughButtons = noOp, SetFrameLevel = noOp,
		SetScript = function(self, script, callback) self[script] = callback end,
		Hide = noOp, ClearAllPoints = noOp, SetSize = noOp, SetPoint = noOp,
	}
end
env.GameTooltip = {
	SetOwner = function(self, owner) self.owner = owner end,
	GetOwner = function(self) return self.owner end,
	Show = noOp,
	Hide = function(self) self.owner = nil end,
}
env.GameTooltip_AddNormalLine = noOp
local rank = raid.EnsureAssignmentTooltipForTest(row, {}, "_bflRankTooltip")
local role = raid.EnsureAssignmentTooltipForTest(row, {}, "_bflMainTankTooltip")
env.CreateFrame = createProxy
raid.PrepareMemberButtonUpdate = isShown
raid.UpdateCombatOverlay = noOp
env.SocialUIFrame = { RaidFrame = { players = { social } } }
for _, hitBox in ipairs({ rank, role }) do
	foci = { hitBox }
	hitBox.tooltipText = "Raid assignment"
	hitBox:OnEnter()
	assert(proxy.shown and env.GameTooltip:GetOwner() == hitBox, "Entering an icon arms the proxy and shows its tooltip")
	raid:HideSecureProxy()
	function raid:UpdateMemberButtonGroup(group)
		if group == row.groupIndex then row.unit, row.name = "raid1", "Ada" end
	end
	raid:UpdateAllMemberButtons()
	raid:QueueHoveredSecureProxyRefresh()
	runRefresh()
	assert(proxy.shown and attributes.unit == "raid1" and env.GameTooltip:GetOwner() == hitBox,
		"Redraw rebinds the player without requiring MouseEnter or dismissing the icon tooltip")
	social.id, social.unit, social.name = 1, "raid1", "Ada"
	assert(rightClick() == "click" and delegatedMenu == "RAID" and context.unit == "raid1" and not context.ownerFrame)
	context.name, copiedName = "Ada", nil
	env.UnitPopupCopyCharacterNameButtonMixin:OnClick(context)
	assert(copiedName == "Ada")
	scripts.PreClick(proxy, "MiddleButton")
	env.SECURE_ACTIONS[attributes.type3](proxy, attributes.unit, "MiddleButton")
	assert(assignments.mainassist == "raid1", "The shortcut targets the rebound unit under the icon")
	assignments.mainassist = nil
	row.unit, row.name = "raid2", "Grace"
	social.id, social.unit, social.name = 2, "raid2", "Grace"
end
foci = { rank }
rank:OnEnter()
foci = { role }
role:OnEnter()
rank:OnLeave()
runRefresh()
assert(proxy.shown and env.GameTooltip:GetOwner() == role, "An old icon's leave event cannot dismiss the new tooltip")
foci = { proxy, {}, role }
role:OnLeave()
assert(not rightClick() and not proxy.shown and not pendingRefresh,
	"A foreign top focus blocks a stale proxy before the deferred hover refresh")

local raidTab = env.BetterFriendsFrame.RaidFrame
raidTab.IsMouseOver = isShown
raid:StartSecureProxyRecovery(raidTab)
recoveryTick()
assert(not proxy.shown, "A menu or dialog covering the row still blocks rebinding")
foci = { row }
recoveryTick()
assert(proxy.shown and proxy.visualButton == row, "Recover a hidden proxy on the same row without any new hover event")
assert(rightClick() == "click" and delegatedMenu == "RAID" and context.unit == "raid2")

raid:RegisterEvents()
raid.OnRaidRosterUpdate = noOp -- Leave the debounced redraw pending.
events.GROUP_ROSTER_UPDATE()
assert(not proxy.shown and not attributes.unit)
foci = { rank }
rank:OnEnter()
recoveryTick()
assert(not proxy.shown, "Neither hover nor recovery can arm the proxy before the roster redraw")
raid.raidMembers, raid.displayList = {}, {}
raid.ShouldDisplayMainTankAndAssist = isShown
raid.UpdateControlPanel, raid.UpdateConvertButton, raid.UpdateMemberButtonGroup = noOp, noOp, noOp
function raid:PrepareMemberButtonUpdate() return true end
raid.UpdateGroupLayout = raid.UpdateAllMemberButtons
raid:RefreshRosterView()
foci = { {} } -- The first refresh still sees an overlay.
runRefresh()
assert(not proxy.shown)
foci = { rank }
combat = true
recoveryTick()
assert(not proxy.shown, "The recovery timer cannot arm an action in combat")
combat = false
recoveryTick()
assert(proxy.shown and proxy.visualButton == row, "Recovery rebinds over an icon after the one-shot refresh missed")
assert(rightClick() == "click" and delegatedMenu == "RAID" and context.unit == "raid2")
context.name, copiedName = "Grace", nil
env.UnitPopupCopyCharacterNameButtonMixin:OnClick(context)
assert(copiedName == "Grace")
raid:StopSecureProxyRecovery()
assert(not recoveryTick and not raid.secureProxyRecoveryTicker)

env.SocialUIFrame = nil
foci = { row }

assert(raid:FindGamepadRaidMember("Grace") == row)
roster[1], roster[2] = "Grace", "Ada"
local renderPending
local relocated
relocated, renderPending = raid:FindGamepadRaidMember("Grace")
assert(not relocated and renderPending, "A live roster move waits for the updated raid rows")
local moved = { unit = "raid1", name = "Grace", IsVisible = function() return true end }
raid.memberButtons[2] = { moved }
assert(raid:FindGamepadRaidMember("Grace") == moved, "The same player resolves under a different raid token")
roster[1], roster[2] = "Ada", "Grace"

-- Pre-secret clients' legacy menu does not need a visible owner.
BFL.HasSecretValues = false
BFL.IsMainline = false
assert(raid:ShowSecureProxyForButton(row) and rightClick() == "click" and delegatedMenu == "RAID")
raid:HideSecureProxy()
assert(not proxy.shown and proxy.visualButton == nil)
BFL.HasSecretValues = true
BFL.IsMainline = true

raid:HideSecureProxy()
roster[2] = "New member"
assert(not raid:ShowSecureProxyForButton(row))
roster[2] = "Grace"
row.memberData._isMock = true
assert(not raid:ShowSecureProxyForButton(row))
row.memberData._isMock = nil
combat = true
assert(not raid:ShowSecureProxyForButton(row))
raid:HideSecureProxy()
combat = false

local visual = { SetAttribute = proxy.SetAttribute }
raid:ApplyMemberContextMenuAttributes(visual)
assert(attributes.type2 == nil)
BFL.HasSecretValues = false
raid:ApplyMemberContextMenuAttributes(visual)
assert(attributes.type2 == "togglemenu")

-- A name can arrive through the unit API before the raid roster catches up.
local refreshed = 0
raid.raidMembers = {}
function raid:OnRaidRosterUpdate()
	refreshed = refreshed + 1
	self:UpdateRaidMembers()
	self.secureProxyRosterDirty = nil -- This fixture renders immediately.
end
raid:RegisterEvents()
roster[2] = "Unknown"
raid:UpdateRaidMembers()
assert(raid.raidMembers[2].pendingName and raid.raidMembers[2].name == "Unknown")
local nameUpdate = assert(events.UNIT_NAME_UPDATE, "A name event alone must refresh the raid roster")
nameUpdate("target")
nameUpdate(secret)
assert(refreshed == 0, "Unrelated or restricted event tokens are ignored")
unitNames.raid2 = { secret, "OtherRealm" }
nameUpdate("raid2")
assert(raid.raidMembers[2].pendingName, "A restricted unit name cannot become an actionable raid name")
unitNames.raid2 = { "Grace", "OtherRealm" }
nameUpdate("raid2")
local resolved = raid.raidMembers[2]
assert(resolved.name == "Grace-OtherRealm" and not resolved.pendingName)
row.name, row.pendingName = resolved.name, resolved.pendingName
BFL.HasSecretValues = true
assert(raid:ShowSecureProxyForButton(row), "The menu can use the resolved unit even while the raid roster says Unknown")
assert(attributes.type2 == nil and proxy.rosterName == "Grace-OtherRealm")
unitNames.raid2 = { "New member", "OtherRealm" }
assert(not raid:ShowSecureProxyForButton(row), "A change of unit identity invalidates the old row")
unitNames.raid2 = { "Grace", "OtherRealm" }
roster[2] = resolved.name
assert(raid:ShowSecureProxyForButton(row) and attributes.type2 == nil)

local getRosterInfo = env.GetRaidRosterInfo
env.GetRaidRosterInfo = function(index)
	if index == 1 then return "Ada", 2, 2, 80, "Mage", "MAGE" end
end
raid.displayList = {}
nameUpdate("raid2")
resolved = raid.raidMembers[2]
assert(resolved and resolved.name == "Grace-OtherRealm" and not resolved.pendingName,
	"A nil roster entry can resolve from a readable unit name")
for sortMode = 1, 4 do
	raid.sortMode = sortMode
	raid:BuildDisplayList()
	assert(#raid.displayList == 2, "Sorting tolerates a member whose roster metadata is still missing")
end
unitNames.raid2 = { "Grace", secret }
nameUpdate("raid2")
assert(#raid.raidMembers == 1, "A nil roster slot with no readable full name is skipped")
env.GetRaidRosterInfo = getRosterInfo

env.IsInRaid = function() return false end
env.GetNumSubgroupMembers = function() return 1 end
env.UnitExists = function(unit) return unit == "party1" or unit == "player" end
env.UnitLevel = function() return 80 end
env.UnitClass = function() return "Mage", "MAGE" end
env.UnitGroupRolesAssigned = function() return "DAMAGER" end
env.UnitIsGroupLeader = function() return false end
env.GetRealZoneText = function() return "Zone" end
env.UnitIsConnected = function() return true end
env.UnitIsDead = function() return false end
local names = { player = secret, party1 = secret }
env.UnitName = function(unit) return names[unit] end
unitNames.party1 = { secret, "OtherRealm" }
nameUpdate("party1")
for _, member in ipairs(raid.raidMembers) do
	assert(member.pendingName and member.name == "Unknown", "Secret party names become safe placeholders")
end
raid.sortMode = 1
raid:BuildDisplayList()
assert(#raid.displayList == 2, "Pending party names are safe to sort")
names.player = "Ada"
unitNames.party1 = { "Grace", "OtherRealm" }
nameUpdate("party1")
assert(raid.raidMembers[1].name == "Ada" and not raid.raidMembers[1].pendingName)
assert(raid.raidMembers[2].name == "Grace-OtherRealm" and not raid.raidMembers[2].pendingName,
	"A pending party name recovers when the unit name is readable")
names.party1 = "Grace"
nameUpdate("party1")
assert(raid.raidMembers[2].name == "Grace", "Readable party names keep their existing format")
local callbacks = read(repo .. "/UI/RaidFrameCallbacks.lua")
assert(load(between(callbacks, "local function IsPendingRaidRosterName(", "\nend") .. "\nend\n"
	.. between(callbacks, "function BetterRaidMemberButton_PostClick(", "function BetterRaidMemberButton_OnDragUpdate("),
	"@UI/RaidFrameCallbacks.lua", "t", env))()
local promoted, demoted, leader
BFL.IsSocialActionRestricted = function() return false end
BFL.PromoteToAssistant = function(unit) promoted = unit; return true end
BFL.DemoteAssistant = function(unit) demoted = unit; return true end
BFL.PromoteToLeader = function(unit) leader = unit; return true end
env.UnitExists = function(unit) return unit == "raid2" end
env.UnitIsGroupAssistant = function() return false end
env.GetRaidFrame = function() return raid end
env.IsShiftKeyDown, env.IsControlKeyDown, env.IsAltKeyDown, env.IsModifierKeyDown = noOp, noOp, noOp, noOp
shortcuts.promote = { modifier = "NONE", button = "Button3" }
env.BetterRaidMemberButton_PostClick(row, "MiddleButton", true)
assert(promoted == row.unit, "A saved Button3 binding matches the MiddleButton hardware name")
promoted = nil
env.UnitIsGroupAssistant = function() return true end
assert(raid:HandleShortcutClick(row, "MiddleButton", "NONE") and demoted == row.unit)
shortcuts.lead = { modifier = "ALT", button = "LeftButton" }
assert(raid:HandleShortcutClick(row, "LeftButton", "ALT") and leader == row.unit)
leader = nil
local currentName = roster[2]
roster[2] = "A different member"
assert(not raid:HandleShortcutClick(row, "LeftButton", "ALT") and leader == nil)
roster[2] = currentName
env.UnitIsGroupAssistant = function() return secret end
assert(not raid:HandleShortcutClick(row, "MiddleButton", "NONE") and promoted == nil)
assert(load(between(callbacks, "function BetterRaidFrame_EveryoneAssistCheckbox_OnEvent(",
	"function BetterRaidFrame_EveryoneAssistCheckbox_OnClick("), "@UI/RaidFrameCallbacks.lua", "t", env))()
local windowShown, raidShown, controlUpdates, now = false, true, 0, 10
env.BetterFriendsFrame = {
	IsShown = function() return windowShown end,
	RaidFrame = { IsShown = function() return raidShown end },
}
env.GetMouseFoci = function() return {} end
env.GetTime = function() return now end
env.BetterRaidFrame_UpdateControlPanelButtons = function() controlUpdates = controlUpdates + 1 end
local checkbox = {}
env.BetterRaidFrame_EveryoneAssistCheckbox_OnEvent(checkbox)
assert(controlUpdates == 0, "Roster events skip the raid panel while the main window is closed")
windowShown, raidShown = true, false
env.BetterRaidFrame_EveryoneAssistCheckbox_OnEvent(checkbox)
assert(controlUpdates == 0, "Roster events skip the hidden Raid tab")
raidShown = true
env.BetterRaidFrame_EveryoneAssistCheckbox_OnEvent(checkbox)
assert(controlUpdates == 1, "Roster events still refresh a visible Raid tab")
checkbox.clickCooldown = now
env.BetterRaidFrame_EveryoneAssistCheckbox_OnEvent(checkbox)
assert(controlUpdates == 1, "Visible Raid tab still waits for the server after a checkbox click")
now = now + 1
env.BetterRaidFrame_EveryoneAssistCheckbox_OnEvent(checkbox)
assert(controlUpdates == 2, "Visible Raid tab resumes updates after the click cooldown")

env.GetRaidFrame = function() return raid end
env.IsInRaid = function() return true end
env.IsInStoryModeRaid = function() return false end
env.IsInGroup = env.IsInRaid
BFL.L = {}
BFL.IsSocialActionRestricted = function() return false end
BFL.IsRaidListEnabled = function() return true end
local raidReads, rowUpdates, layoutUpdates, buttonUpdates = 0, 0, 0, 0
env.GetNumGroupMembers = function() raidReads = raidReads + 1; return 10 end
env.GetNumSavedRaidLockouts = function() raidReads = raidReads + 1; return 1 end
raid.UpdateAllMemberButtons = function() rowUpdates = rowUpdates + 1 end
raid.UpdateControlPanelLayout = function() layoutUpdates = layoutUpdates + 1 end
raid.CanControlRaid = function() return true end
local button = {
	Enable = function() buttonUpdates = buttonUpdates + 1 end,
	Disable = function() buttonUpdates = buttonUpdates + 1 end,
	SetText = function() end,
}
env.BetterFriendsFrame.RaidFrame.ControlPanel = { RaidInfoButton = button }
env.BetterFriendsFrame.RaidFrame.ConvertToRaidButton = button
assert(load("local L = BFL.L\n" .. between(raidCode, "local function IsRaidFrameVisible()", "function RaidFrame:ShouldDisplayMainTankAndAssist()")
	.. between(raidCode, "function RaidFrame:UpdateConvertButton()", "--- Handle Convert Button Click"), "@raid convert update", "t", env))()
assert(load(between(callbacks, "function BetterRaidFrame_Update()", "-- Update Control Panel Buttons"), "@legacy raid update", "t", env))()
assert(load(between(callbacks, "function BetterRaidFrame_UpdateRaidInfoButton()", "-- RAID MEMBER BUTTON CALLBACKS"), "@raid info update", "t", env))()
for _, visibility in ipairs({ { false, true }, { true, false }, { true, true } }) do
	windowShown, raidShown = table.unpack(visibility)
	env.BetterRaidFrame_Update()
	env.BetterRaidFrame_UpdateRaidInfoButton()
	events.PLAYER_REGEN_ENABLED()
	if not (windowShown and raidShown) then
		assert(raidReads == 0 and rowUpdates == 0 and layoutUpdates == 0 and buttonUpdates == 0,
			"Legacy raid events and combat transitions do no work for hidden windows")
	end
end
assert(raidReads == 3 and rowUpdates == 1 and layoutUpdates == 1 and buttonUpdates == 2,
	"Visible Raid updates its list, layout, lockout and convert controls")
io.write("[OK] Native raid menu, roster names, protected combat, and control panel visibility\n")

-- A ready check can restart while the previous result is still displayed.
do
	local function visible() return true end
	local first = { name = "Ada", unit = "party1" }
	local second = { name = "Ada", unit = "party2" }
	local group = { Slot1 = { memberData = first }, Slot2 = { memberData = second } }
	local model = { raidMembers = { first, second } }
	local pending, answers = {}, {}
	local function later(seconds, callback)
		assert(seconds == 5)
		local timer = { callback = callback, Cancel = function(self) self.cancelled = true end }
		pending[#pending + 1] = timer
		return timer
	end
	local function tick()
		for _, timer in ipairs(pending) do
			if not timer.cancelled then timer.callback() end
		end
		pending = {}
	end
	local fixture = setmetatable({
		BFL = BFL, RaidFrame = model, wipe = env.wipe,
		BetterFriendsFrame = { IsShown = visible, RaidFrame = { IsShown = visible,
			GroupsInset = { GroupsContainer = { Group1 = group } } } },
		C_Timer = { After = function(...) later(...) end, NewTimer = later },
		GetReadyCheckStatus = function(unit) return answers[unit] end,
	}, { __index = _G })
	assert(load(between(raidCode, "local function IsRaidFrameVisible()", "function RaidFrame:ShouldDisplayMainTankAndAssist()")
		.. between(raidCode, "function RaidFrame:OnGroupJoined(", "-- PHASE 8.2: MULTI-SELECT EVENT HANDLERS"),
		"@Modules/RaidFrame.lua", "t", fixture))()
	model.UpdateMemberButton = function(_, button, member) button.unit = member.unit end
	model:OnReadyCheck()
	local distinct = group.Slot2.unit == "party2"
	answers.party1 = "ready"
	model:OnReadyCheckConfirm("party1", true)
	model:OnReadyCheckFinished()
	answers.party1 = "waiting"
	model:OnReadyCheck()
	local reset = first.readyStatus == "waiting"
	answers.party1 = "notready"
	model:OnReadyCheckConfirm("party1", false)
	tick()
	assert(distinct and reset and first.readyStatus == "notready",
		("same-name slot=%s, new check reset=%s, retained=%s"):format(
			tostring(group.Slot2.unit), tostring(reset), tostring(first.readyStatus)))
	model:OnReadyCheckFinished()
	tick()
	assert(not first.readyStatus and not second.readyStatus, "Final check still clears normally")

	local mock = { _isMock = true, unit = "raid1", name = "Preview" }
	model.mockEnabled, model.raidMembers = true, { mock }
	fixture.IsEveryoneAssistant = function() error("read assignment status for the preview") end
	model.CacheFontSettings = noOp
	assert(load(between(raidWindow, "function RaidFrame:PrepareMemberButtonUpdate(", "function RaidFrame:PrepareMemberButtonGroup("),
		"@RaidWindow.lua", "t", fixture))()
	assert(model:PrepareMemberButtonUpdate() and model.everyoneIsAssistant == false)
	fixture.UpdateRaidClassIcon, fixture.UpdateRaidAssignmentIcons = noOp, noOp
	fixture.RAID_CLASS_COLORS = {}
	model.UpdatePvPIndicator = function(_, _, unit) assert(not unit, "mock row used live PvP data") end
	model.UpdateSecureAttributesForButton = noOp
	assert(load(between(read(repo .. "/BetterFriendlist_SocialViews/RaidFrameRenderer.lua"),
		"function RaidFrame:UpdateMemberButton(", "local ApplyModernRaidGroupTitleFont"), "@RaidFrameRenderer.lua", "t", fixture))()
	local button = { Show = noOp, RoleIcon = { Hide = noOp }, ReadyCheckIcon = { Hide = noOp } }
	model:UpdateMemberButton(button, mock)
	assert(not button.unit and mock.unit == "raid1", "mock tokens stay in the model, away from live callbacks")
	model:OnReadyCheck()
	assert(not mock.readyStatus, "live ready checks must not modify preview members")
end

-- Run the real callbacks and template scripts, including combat between mouse down and release.
do
	local function noop() end
	local function off() return false end
	local function size() return 12 end
	local locked, target, ctrl = false, nil, false
	local groups, rows, calls, messages = { 1, 2, 2, 2, 2, 1 }, {}, {}, {}
	local ghost = {
		text = { SetText = noop, SetTextColor = noop, GetStringWidth = size, GetStringHeight = size },
		SetSize = noop, SetPoint = noop, ClearAllPoints = noop,
		Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
	}
	local raid = {
		memberButtons = { rows }, HandleShortcutClick = off,
		StopSecureProxyRecovery = noop, HideSecureProxy = noop, HideNativeRaidMenuView = noop,
		ResolveMemberButton = function(_, frame) return frame end,
		SetButtonDragHighlight = function(_, index, value) rows[index].DragHighlight.shown = value end,
		SetButtonSelectionHighlight = function(_, index, value) rows[index].selected = value end,
	}
	for i, group in ipairs(groups) do
		rows[i] = {
			name = "Name" .. i, unit = "raid" .. i, groupIndex = group,
			DragHighlight = { Hide = ghost.Hide },
			SetScript = function(self, key, func) self[key] = func end,
		}
	end
	local addon = {
		AreRegionalUniqueNamesEnabled = off,
		UI = { CONSTANTS = {} }, IsSecret = BFL.IsSecret, IsPendingRaidRosterName = BFL.IsPendingRaidRosterName,
		GetModule = function(_, name) if name == "RaidFrame" then return raid end end,
		GetDragGhost = function() return ghost end,
		L = {
			RAID_ERROR_NOT_ENOUGH_SPACE = "full %d %d %d", RAID_MSG_BULK_MOVE_SUCCESS = "moved %d %d",
			RAID_ERROR_BULK_MOVE_FAILED = "failed %d",
			RAID_MSG_SWAP_SUCCESS = "swap %s %s", RAID_MSG_MOVE_SUCCESS = "move %s %d",
			MSG_MULTI_SELECTION_CLEARED = "cleared",
		},
	}
	local drag = setmetatable({
		RaidFrame = raid, BFL = addon, L = addon.L, UnitClass = noop, RAID_MEMBERS_TO_DISPLAY = 40,
		UnitExists = function(unit) return rows[tonumber(unit:match("^raid(%d+)$"))] ~= nil end,
		UnitFullName = noop, UnitName = noop,
		InCombatLockdown = function() return locked end,
		IsModifierKeyDown = function() return ctrl end, IsControlKeyDown = function() return ctrl end,
		IsShiftKeyDown = off, IsAltKeyDown = off, UnitIsGroupAssistant = off, UnitIsGroupLeader = function() return true end,
		UIParent = { GetEffectiveScale = size }, GetCursorPosition = function() return 0, 0 end,
		GetMouseFoci = function() assert(not locked) return { target } end,
		GetNumGroupMembers = function() return #groups end,
		GetRaidRosterInfo = function(i) return "Name" .. i, 0, groups[i] end,
		SetRaidSubgroup = function(i, group) calls[#calls + 1] = "move " .. i .. " " .. group end,
		SwapRaidSubgroup = function(i, j) calls[#calls + 1] = "swap " .. i .. " " .. j end,
		UIErrorsFrame = { AddMessage = function(_, msg) messages[#messages + 1] = msg end },
	}, { __index = _G })
	local handlers = between(raidCode, "local function IsPendingRaidRosterName(", "local function SafeSetFont(")
		.. between(raidCode, "local function GetUnitRosterName(", "-- CONSTANTS")
		.. between(raidCode, "function RaidFrame:GetRaidMenuUnit(", "function RaidFrame:FindGamepadRaidMember(")
		.. between(raidCode, "-- PHASE 8.2: MULTI-SELECT EVENT HANDLERS", "-- Load the internal commands")
	assert(load(handlers, "@Modules/RaidFrame.lua", "t", drag))()
	assert(load(callbacks, "@UI/RaidFrameCallbacks.lua", "t", drag))("BetterFriendlist", addon)

	local function begin(source, ...)
		calls, messages = {}, {}
		ctrl = true
		for _, i in ipairs({ ... }) do drag.BetterRaidMemberButton_PostClick(rows[i], "LeftButton") end
		ctrl = false
		drag.BetterRaidMemberButton_OnDragStart(rows[source])
		assert(ghost.shown and rows[source].OnUpdate and rows[source].DragHighlight.shown)
	end
	local function cleared()
		assert(not drag.BetterRaidFrame_DraggedUnit and not ghost.shown, "Raid drag still active")
		for _, row in ipairs(rows) do
			assert(not row.OnUpdate and not row.DragHighlight.shown and not row.selected, "Stale raid row state")
		end
	end
	target = { groupIndex = 2 }
	for _, file in ipairs({ "BetterFriendlist_SocialViews/Raid.xml", "BetterFriendlist_SocialViews/Raid_Classic.xml" }) do
		local template = between(read(repo .. "/" .. file), '<Button name="BetterRaidMemberButtonTemplate"', "</OnDragStop>")
		local script = assert(template:match("<OnDragStop>(.*)"))
		local stop = assert(load("return function(self) " .. script .. " end", "@" .. file, "t", drag))()
		begin(1)
		locked = true
		stop(rows[1])
		cleared()
		assert(#calls == 0)
		locked = false
		begin(1, 1, 2)
		locked = true
		raid:OnCombatStart()
		cleared()
		locked = false
		ghost:Show()
		stop(rows[1])
		assert(ghost.shown and #calls == 0, "Late release touched another drag or moved a player")
		ghost:Hide()
	end

	begin(1)
	drag.BetterRaidFrame_OnHide()
	cleared()
	for _, source in ipairs({ 1, 2 }) do
		begin(source, 1, 2)
		drag.BetterRaidMemberButton_OnDragStop(rows[source])
		cleared()
		assert(#calls == 1 and calls[1] == "move 1 2" and messages[1] == "moved 1 2", "Only one free slot required")
	end
	begin(1, 1, 2, 6)
	drag.BetterRaidMemberButton_OnDragStop(rows[1])
	assert(#calls == 0 and messages[1] == "full 2 1 2", "Check capacity before moving anyone")
	begin(1, 1, 2)
	groups[1] = 2
	drag.BetterRaidMemberButton_OnDragStop(rows[1])
	assert(#calls == 0 and #messages == 0, "Already in the full group at drop time")
	groups[1] = 1
	begin(1, 1, 2)
	groups[2] = secret
	drag.BetterRaidMemberButton_OnDragStop(rows[1])
	assert(#calls == 0, "Restricted subgroup information must not be used for capacity")
	groups[2] = 2
	begin(1, 1, 2)
	drag.BetterRaidFrame_SelectedPlayers[1].name = "PreviousName"
	drag.BetterRaidMemberButton_OnDragStop(rows[1])
	assert(#calls == 0, "Do not move a replacement in the same slot")
	begin(1)
	drag.BetterRaidMemberButton_OnDragStop(rows[2])
	assert(ghost.shown and rows[1].OnUpdate, "Unrelated drag stop canceled the current drag")
	drag.BetterRaidMemberButton_OnDragStop(rows[1])
	cleared()
	assert(#calls == 1 and calls[1] == "move 1 2", "Ordinary move still works")
	target = rows[2]
	begin(1)
	drag.BetterRaidMemberButton_OnDragStop(rows[1])
	cleared()
	assert(#calls == 1 and calls[1] == "swap 1 2", "Ordinary swap still works")

	local originalRoster, originalMove = drag.GetRaidRosterInfo, drag.SetRaidSubgroup
	for _, case in ipairs({
		{ slot = 1, name = "Name1-OtherRealm", empty = true },
		{ slot = 1, name = "Replacement" },
		{ slot = 2, name = "Replacement" },
		{ slot = 2, name = "Name2", group = 3 },
		{ slot = 2, name = "Name2", group = secret },
		{ slot = 2, name = secret },
		{ slot = 1, empty = true },
	}) do
		target = case.empty and { groupIndex = 2 } or rows[2]
		begin(1)
		drag.GetRaidRosterInfo = function(index)
			if index == case.slot then return case.name, 0, case.group or groups[index] end
			return originalRoster(index)
		end
		drag.BetterRaidMemberButton_OnDragStop(rows[1])
		cleared()
		assert(#calls == 0 and #messages == 0, "Roster changed while dragging, stale source or target used")
		drag.GetRaidRosterInfo = originalRoster
	end

	-- A successful first move may reassign later raid tokens.
	target = { groupIndex = 3 }
	begin(1, 1, 6)
	drag.SetRaidSubgroup = function(index, group)
		originalMove(index, group)
		drag.GetRaidRosterInfo = function(i)
			if i == 6 then return "Replacement", 0, 1 end
			return originalRoster(i)
		end
	end
	drag.BetterRaidMemberButton_OnDragStop(rows[1])
	cleared()
	assert(#calls == 1 and calls[1] == "move 1 3", "Later bulk move targeted a replacement")
	drag.SetRaidSubgroup, drag.GetRaidRosterInfo = originalMove, originalRoster
	begin(1, 1, 6)
	drag.BetterRaidMemberButton_OnDragStop(rows[1])
	assert(#calls == 2 and calls[2] == "move 6 3", "Stable roster accepts all moves after recovery")
end
io.write("[OK] Raid drag cancellation and subgroup capacity\n")

do
	local callback, refreshes, paints = nil, 0, 0
	local raid = { mockEnabled = true, raidMembers = { {}, {}, { online = true } },
		BuildDisplayList = function() refreshes = refreshes + 1 end }
	local mockBFL = {
		GetModule = function() return raid end,
		DeferredViewsSources = { RaidFrameMocks = function() return function() return false end, function() end end },
	}
	local mockEnv = setmetatable({
		C_Timer = { NewTicker = function(_, tick) callback = tick; return {} end },
		math = setmetatable({ random = function(first, last) return last == 100 and 10 or first end }, { __index = math }),
	}, { __index = _G })
	assert(load(read(repo .. "/BetterFriendlist_DevTools/Modules/RaidFrameMocks.lua"), "@RaidFrameMocks.lua", "t", mockEnv))(
		"BetterFriendlist_DevTools", mockBFL)
	raid.mockEnabled = true
	raid.mockConfig.dynamicUpdates = true
	raid:StartMockDynamicUpdates()
	assert(callback, "QA raid ticking starts with no Raid view loaded")
	callback()
	assert(refreshes == 1 and raid.raidMembers[3].online == false, "a cold QA raid tick still updates the model")
	raid.UpdateAllMemberButtons = function() paints = paints + 1 end
	callback()
	assert(refreshes == 2 and paints == 1 and raid.raidMembers[3].online == true,
		"QA raid ticks redraw member buttons once the Raid view is loaded")
end

io.write("[OK] Cold and loaded Raid preview ticks\n")
