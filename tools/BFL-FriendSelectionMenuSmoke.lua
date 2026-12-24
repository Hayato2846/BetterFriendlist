-- Exercise the real friend click handlers, selection, menu dispatch and Escape in a tiny roster.
local repo = assert(arg[1])
local function read(path)
	local file = assert(io.open(repo .. "/" .. path, "r"))
	local source = file:read("*a")
	file:close()
	return source
end
local checks = 0
local function check(value, label)
	checks = checks + 1
	assert(value, label)
end
local ctrl, shift, combat, editing, openMenu
local calls, rows, menu = { refreshes = 0 }, {}
local friends = { friendsList = {}, activeProviderDisplayList = {}, classicButtonPool = rows }
local BFL = {
	RegisterLocale = function() end, L = {}, FriendNotes = {
		IsReadableTable = function(v) return type(v) == "table" end,
		IsReadableString = function(v) return type(v) == "string" end,
	},
	IsSecret = function() return false end,
	GetModule = function(_, name) if name == "FriendsList" then return friends end end,
	OpenSimpleContextMenu = function(owner, _, entries)
		menu, calls.owner = entries, owner
		if calls.legacy then return true end
		return true, { SetClosedCallback = function(_, fn) calls.dismiss = fn end }
	end,
	ForceRefreshFriendsList = function()
		calls.refreshes = calls.refreshes + 1
		if calls.nextDisplay then
			friends.activeProviderDisplayList, calls.nextDisplay = calls.nextDisplay, nil
		end
		friends:ReconcileFriendSelection()
	end,
	OpenFriendMenuFallback = function(_, row) calls.fallback = row end,
}
local tags = {}
function BFL:GetModule(name)
	if name == "FriendsList" then return friends end
	if name == "FriendTags" then return tags end
end
local keyboard = {}
function keyboard:EnableKeyboard(enabled) self.enabled = enabled end
function keyboard:SetScript(_, handler) self.key = handler end
function keyboard:SetPropagateKeyboardInput(propagate) self.propagate = propagate end
function keyboard:SetShown(show) self.shown = show end
local env = setmetatable({
	BFL = BFL, BFL_LOCALE_ENUS = BFL.L, SOUNDKIT = {}, INVITE = "Invite",
	MenuResponse = { Refresh = 1, CloseAll = 2 },
	StaticPopupDialogs = {},
	StaticPopup_Show = function(key, prompt, _, data) calls.popup = { key = key, text = prompt, data = data } end,
	GetFriendsList = function() return friends end,
	PlaySound = function() end,
	IsControlKeyDown = function() return ctrl end, IsShiftKeyDown = function() return shift end,
	InCombatLockdown = function() return combat end,
	GetCurrentKeyBoardFocus = function() return editing end,
	Menu = { GetManager = function() return { GetOpenMenu = function() return openMenu end } end },
	BetterFriendsFrame = { ScrollFrame = { IsVisible = function() return true end } },
	CreateFrame = function() return keyboard end,
}, { __index = _G })
env._G = env
local function run(source, name)
	return assert(load(source, "@" .. name, "t", env))("BetterFriendlist", BFL)
end
for _, path in ipairs({ "Locales/enUS.lua", "Utils/FriendActions.lua", "Modules/FriendSelection.lua", "Modules/FriendSelectionMenu.lua" }) do
	run(read(path), path)
end
local main = read("BetterFriendlist.lua")
local start = assert(main:find("function BetterFriendsList_Button_OnClick(", 1, true))
local stop = assert(main:find("\nend", main:find("function BetterFriendsList_Button_OnDoubleClick(", start, true), true))
run(main:sub(start, stop + 3), "friend click")
function friends:ClearSelection() self:ResetFriendSelection() end
function friends:SetButtonSelectionVisual(row, value) row.bflSelected = value end
function friends:UpdateSendMessageButton() end
function friends:HandleFriendWhisperClick() calls.whisper = true end
local invitePlan = {}
function friends:InviteSelectedFriends(selected, preview, plan)
	if preview then return 2, invitePlan end
	check(plan == invitePlan, "only invite targets previewed when opening the menu")
	calls.invited = #selected
end
function friends:CanCreateGroupForSelection() return true end
function friends:CreateGroupForSelection(selected) calls.created = #selected end
function friends:CreateTagForSelection(selected) calls.createdTag = #selected end
function tags:OpenTagManager() calls.managed = true end
function tags:GetSelectionTagPlan(options, enabled)
	return { count = 2, options = options, enabled = enabled }
end
function friends:ResolveSelectionSnapshot(members)
	local result = {}
	for _, friend in pairs(self:ResolveSelectionContacts(members)) do
		if friend then result[#result + 1] = friend end
	end
	return result
end
function friends:ApplySelectionTags(selected, plan) calls.bulk = { size = #selected, enabled = plan.enabled } end
function friends:RemoveSelectionGroups(selected) calls.removed = #selected end
function friends:RemoveSelectionRecent(selected) calls.recent = #selected end
local assigned = { team = 1, tank = 1, healer = 2, raid = 0 }
local total = { team = 3, tank = 2, healer = 2, raid = 3 }
local scopes = {}
local function option(id, label, section)
	scopes[id] = {}
	return {
		id = id, text = label, count = assigned[id], total = total[id], iconProfile = section and {},
		section = section, sectionId = section, preview = scopes[id],
	}
end
function friends:GetSelectionGroupOptions()
	if calls.empty then return {} end
	return { option("team", "Team") }
end
function friends:GetSelectionGroupRemovals(selected)
	local members = {}
	for _, friend in ipairs(selected) do members[friend.uid] = BFL.FriendActions.Capture(friend) end
	return { count = calls.empty and 0 or assigned.team, members = members }, { count = calls.empty and 0 or 1 }
end
function friends:GetSelectionTagOptions()
	if calls.empty then return {}, { custom = true, emptyCustom = true } end
	return { option("tank", "Tank", "Roles"), option("healer", "Healer", "Roles"), option("raid", "Raid", "Custom Tags") },
		{ custom = true, showCount = not calls.hideCounts }
end
function friends:ApplySelectionOption(selected, kind, id, preview, refresh)
	check(preview == scopes[id], "the menu forwards the latest scope")
	calls.changed, calls.kind, calls.id = #selected, kind, id
	if calls.fail then return 0 end
	assigned[id] = calls.partial and 1 or (kind:find("add") and total[id] or 0)
	if refresh then refresh() else BFL:ForceRefreshFriendsList() end
	return 1
end
for i = 1, 4 do
	local uid = "wow_Friend" .. i
	local friend = { uid = uid, type = "wow", name = "Friend" .. i, guid = "Player-" .. i }
	friends.friendsList[i] = friend
	friends.activeProviderDisplayList[i] = { friend = friend, groupId = "team" }
	rows[i] = { friendData = friend, groupId = "team", bflGroupActionUID = uid, bflFriendAction = BFL.FriendActions.Capture(friend) }
end
local function click(i, button, control, range)
	ctrl, shift = control, range
	env.BetterFriendsList_Button_OnClick(rows[i], button)
end
local function find(text, items)
	for _, item in ipairs(items or menu) do if item.text == text then return item end end
end
local function box(parent, id)
	for _, item in ipairs(parent.children) do if item.option and item.option.id == id then return item end end
end
local function toggle(item, nextDisplay)
	local before = calls.refreshes
	calls.nextDisplay = nextDisplay
	check(item.func() == env.MenuResponse.Refresh, item.text .. " keeps the menu open")
	check(calls.refreshes == before + (calls.fail and 0 or 1), item.text .. " redraws once per successful click")
end
combat = true
click(1, "LeftButton", true)
click(3, "LeftButton", false, true)
check(BFL.pendingFriendSelectionRouting and not keyboard.key, "combat defers the first Escape handler")
combat = false
local core = read("Core.lua")
local pending = assert(core:find("if BFL.pendingFriendSelectionRouting then", 1, true))
local _, resumeEnd = assert(core:find("\n%s*end", pending))
run(core:sub(pending, resumeEnd), "PLAYER_REGEN_ENABLED")
check(not BFL.pendingFriendSelectionRouting and keyboard.key, "Escape is installed after combat ends")
env.BetterFriendsList_Button_OnDoubleClick(rows[3], "LeftButton")
check(not calls.whisper and friends:GetSelectionCount() == 3, "modifier clicks select a range without whispering")
check(not friends.selectedFriendUID and keyboard.shown, "multiple selection has no individual recipient")
click(2, "RightButton")
check(menu and not calls.fallback and menu[1].text == "3 friends selected", "multiple menu replaces the row menu")
local invite = find("Invite (2 of 3)")
check(invite and not invite.disabled and not calls.invited, "opening a menu only previews eligible invites")
invite.func()
check(calls.invited == 3, "invitation helper receives the current selection")
check(calls.owner == env.BetterFriendsFrame.ScrollFrame, "A recycled row cannot close the menu")
local group = find("Groups")
local team = box(group, "team")
check(group.children[1].text == BFL.L.MENU_CREATE_GROUP and not find(BFL.L.MENU_CREATE_GROUP), "Create Group lives under Groups")
check(group.scrollHeight == 300 and team.type == "checkbox" and team.keepShownOnClick,
	"Groups are persistent checkboxes")
check(team.mixed() and not team.checked() and team.text == "Team (1/3)", "Groups display the current assignments")
check(team.iconProfile == nil, "Group checkboxes have no icon")
local visible = friends.activeProviderDisplayList
toggle(team, { visible[2] })
calls.invited = nil
invite.func()
check(not calls.invited, "a hidden selection must not receive invites from the open menu")
check(#friends.activeProviderDisplayList == 1, "Group changes redraw the list immediately")
check(calls.kind == "addGroup" and calls.changed == 3 and team.checked() and not team.mixed() and team.text == "Team (3/3)",
	"A normal mixed click fills the missing assignments")
check(friends:GetSelectionCount() == 3, "Moving rows into a collapsed group cannot retarget an open menu")
toggle(team)
check(calls.changed == 3, "A second click still acts on the original selection")
check(calls.kind == "removeGroup" and team.text == "Team (0/3)" and not team.checked() and not team.mixed(), "Full to empty")
calls.partial = true
toggle(team)
calls.partial = nil
check(team.mixed() and team.text == "Team (1/3)", "Partial writes are read back, never assumed")
shift = true
toggle(team, visible)
check(calls.kind == "removeGroup" and team.text == "Team (0/3)", "Shift-click clears a mixed group directly")
shift = false

local parent = find("Friend Tags (2)")
check(menu[4] == parent and menu[5] == group, "Tags precede Groups in both menus")
local choices = parent.children
local tank, healer, raid = box(parent, "tank"), box(parent, "healer"), box(parent, "raid")
check(find("Roles", choices).type == "title" and tank.iconProfile, "section and tag icon")
check(tank.text == "Tank (1/2)" and tank.mixed() and not tank.checked() and tank.tooltip == BFL.L.FRIEND_SELECTION_TOGGLE_HINT,
	"Mixed tags explain Shift-click and exclude ineligible contacts")
check(healer.text == "Healer (2/2)" and healer.checked() and not healer.mixed(), "All eligible Battle.net friends are checked")
check(find("Custom Tags", choices).type == "title", "one heading per section")
check(find(BFL.L.MENU_REMOVE_ALL_GROUPS, group.children).disabled, "No group reset on an empty set")
shift = true
toggle(tank, { visible[4] })
check(friends:GetSelectionCount() == 3, "A tag filter can hide every selected row during refresh")
check(calls.kind == "removeTag" and tank.text == "Tank (0/2)", "Shift-click removes a mixed tag")
shift = false
toggle(tank, visible)
check(calls.changed == 3, "Reapplying a tag refreshes the same contacts immediately")
check(tank.checked() and calls.kind == "addTag" and calls.id == "tank", "Native tag can be applied immediately")
toggle(tank)
check(not tank.checked() and tank.text == "Tank (0/2)", "Native tag can be removed in the same menu")
calls.fail = true
toggle(raid)
check(raid.text == "Raid (0/3)" and not raid.checked(), "Rejected changes leave the correct state")
calls.fail = nil
toggle(raid)
check(raid.checked() and calls.kind == "addTag" and calls.id == "raid", "Custom tag uses the same submenu")
check(parent.text == "Friend Tags (2)", "The title shows the updated number of distinct tags")
find(BFL.L.MENU_CREATE_GROUP, group.children).func()
check(calls.created == 3, "create a group with the selection")
local beforeDismiss = calls.refreshes
calls.dismiss()
check(calls.refreshes == beforeDismiss and not friends.friendSelection.menu, "Closing the menu does not redraw again")
check(raid.func() == env.MenuResponse.CloseAll and raid.checked(), "A dismissed menu cannot change assignments")
click(2, "RightButton")
local stillOpen = box(find("Groups"), "team")
calls.invited = nil
click(4, "LeftButton", true)
check(stillOpen.func() == env.MenuResponse.CloseAll and not stillOpen.checked(), "A changed selection invalidates old checkboxes")
invite.func()
check(not calls.invited, "a stale menu cannot target another selection")
click(2, "RightButton")
local stale = find("Invite (2 of 4)")
rows[1].friendData.guid = "Replacement"
stale.func()
check(not calls.invited, "a replacement cannot be invited through an open menu")
rows[1].friendData.guid = "Player-1"
click(4, "LeftButton", true)
click(4, "RightButton")
check(calls.fallback == rows[4] and friends:GetSelectionCount() == 0, "an unselected row gets its normal menu")
click(1, "LeftButton")
check(calls.whisper, "unmodified clicks retain the individual whisper behavior")
click(2, "LeftButton", true)
openMenu = true
keyboard:key("ESCAPE")
check(keyboard.propagate and friends:GetSelectionCount() == 2, "Escape closes menus first")
openMenu, editing = nil, true
keyboard:key("ESCAPE")
check(keyboard.propagate and friends:GetSelectionCount() == 2, "Escape respects text input")
editing, combat = nil, true
keyboard:key("ESCAPE")
check(keyboard.propagate and friends:GetSelectionCount() == 2, "keyboard propagation stays untouched in combat")
combat = false
keyboard:key("ESCAPE")
check(not keyboard.shown and not keyboard.propagate and friends:GetSelectionCount() == 0, "Escape clears the selection")
click(1, "LeftButton", true)
click(2, "LeftButton", true)
calls.legacy = true
click(1, "RightButton")
local legacy = box(find("Groups"), "team")
toggle(legacy)
check(legacy.checked(), "Legacy menus without a close callback update immediately")
find(BFL.L.FRIEND_SELECTION_CLEAR).func()
check(friends:GetSelectionCount() == 0, "the menu clears the selection")
calls.legacy = nil
click(1, "LeftButton", true)
click(2, "LeftButton", true)
click(1, "RightButton")
toggle(box(find("Groups"), "team"), { visible[2] })
check(friends:GetSelectionCount() == 2, "Hidden members remain selected while the menu is open")
calls.dismiss()
check(friends:GetSelectionCount() == 1 and friends:IsFriendSelected(rows[2].bflGroupActionUID),
	"Closing the menu drops only contacts hidden by the last refresh")
friends.activeProviderDisplayList = visible
click(1, "LeftButton", true)
calls.empty = true
click(1, "RightButton")
local empty = find(BFL.L.FRIEND_TAGS_MENU_TITLE).children
check(find(BFL.L.FRIEND_TAGS_NO_CUSTOM_TAGS, empty) and find(BFL.L.MENU_CREATE_GROUP, find("Groups").children),
	"First group and first tag are available on an empty profile")
find(BFL.L.FRIEND_TAGS_CREATE_CUSTOM, empty).func()
find(BFL.L.FRIEND_TAGS_MANAGE, empty).func()
check(calls.createdTag == 2 and calls.managed, "Create and manage tags from selection")
calls.dismiss()
calls.empty, calls.hideCounts, assigned.team = false, true, 2
click(1, "RightButton")
local links = find(BFL.L.FRIEND_TAGS_MENU_TITLE).children
local groups = find("Groups").children
find(BFL.L.MENU_REMOVE_RECENTLY_ADDED, groups).func()
check(calls.recent == 2 and not calls.popup, "Recently Added is a direct action")
find(BFL.L.MENU_REMOVE_ALL_GROUPS, groups).func()
check(calls.popup.text == string.format(BFL.L.FRIEND_SELECTION_CONFIRM_REMOVE_GROUPS, 2) and not calls.removed,
	"Group removal waits for confirmation")
local function accept()
	local popup = calls.popup
	calls.popup = nil
	env.StaticPopupDialogs[popup.key].OnAccept(nil, popup.data)
end
accept()
check(calls.removed == 2, "Confirmed group reset")
find(BFL.L.FRIEND_TAGS_SELECT_ALL, links).func()
check(calls.popup.text == string.format(BFL.L.FRIEND_SELECTION_CONFIRM_ADD_TAGS, 2) and not calls.bulk,
	"Assigning all visible tags waits for confirmation")
calls.popup = nil
find(BFL.L.FRIEND_TAGS_CLEAR_ALL, links).func()
check(calls.popup.text == string.format(BFL.L.FRIEND_SELECTION_CONFIRM_REMOVE_TAGS, 2) and not calls.bulk,
	"Cancel does nothing and clearing tags requires its own confirmation")
calls.dismiss()
click(4, "LeftButton", true)
rows[1].friendData.guid = "Replacement"
accept()
check(calls.bulk.size == 1 and not calls.bulk.enabled, "A pending confirmation skips new and replaced contacts")
io.write("[OK] Friend selection menu and routing: " .. checks .. " checks\n")
