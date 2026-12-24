-- Lua 5.4: lua tools/BFL-FriendSelectionSmoke.lua <repo>
local root = assert(arg[1])
local function read(path)
	local file = assert(io.open(root .. "/" .. path, "rb"))
	local text = file:read("*a")
	file:close()
	return text
end

local function between(path, first, last)
	local text = read(path)
	local start = assert(text:find(first, 1, true))
	local stop = assert(text:find(last, start + #first, true))
	return text:sub(start, stop - 1)
end

local BFL, friends, secret = {}, {}, {}
function BFL:GetModule(name) if name == "FriendsList" then return friends end end
function BFL:IsSecret(value) return rawequal(value, secret) end
function BFL:ScheduleFriendsListRefresh() end
local env = setmetatable({ FriendsList = friends, BFL = BFL, GetFilterSortRegistry = function() end }, { __index = _G })
local function execute(source)
	assert(load(source, "@selection", "t", env))("BetterFriendlist", BFL)
end
execute(read("Utils/FriendNotes.lua"))
execute(read("Utils/FriendActions.lua"))
execute(between("Modules/FriendsList.lua", "function FriendsList:SetButtonSelectionVisual(", "function FriendsList:BindFriendGroupAction("))
execute(between("Modules/FriendsList.lua", "function FriendsList:SetSearchText(", "function FriendsList:IsTertiarySortEnabled("))
execute(read("Modules/FriendSelection.lua"))

local checks, updates = 0, 0
local function check(value, label)
	checks = checks + 1
	assert(value, label)
end
function friends:UpdateSendMessageButton() updates = updates + 1 end
local function contact(name)
	return { type = "wow", uid = "wow_" .. name, name = name, guid = "guid-" .. name }
end
local function entry(friend, group)
	return { friend = friend, groupId = group }
end
local function bind(row, data)
	row.friendData, row.groupId = data.friend, data.groupId
	row.bflGroupActionUID = data.friend.uid
	row.bflFriendAction = BFL.FriendActions.Capture(data.friend)
	function row:SetHighlightLocked(locked) self.locked = locked end
	friends:SetButtonSelectionVisual(row, friends:IsFriendSelected(data.friend.uid))
	return row
end

for _, classic in ipairs({ false, true }) do
	local a, b, c, d = contact("Ada"), contact("Bea"), contact("Cora"), contact("Dora")
	local rows = { entry(a, 1), entry(b, 1), { groupId = 2 }, entry(a, 2), entry(c, 2), entry(d, 2) }
	local first, duplicate, last = bind({}, rows[1]), bind({}, rows[4]), bind({}, rows[6])
	rows[#rows + 1] = { buttonType = 7 }
	local buttons = { first, duplicate, last, {} }
	friends.friendsList = { d, c, b, a }
	if classic then
		friends.classicDisplayList, friends.classicButtonPool = rows, buttons
	else
		local provider = { Enumerate = function() return ipairs(rows) end }
		friends.scrollBox = { GetFrames = function() return buttons end, GetDataProvider = function() return provider end }
	end
	local function click(button, ctrl, shift)
		return friends:HandleSelectionClick(button, ctrl or false, shift or false)
	end
	local function expect(label, ...)
		local selected, expected = friends:GetSelectedFriends(), { ... }
		check(friends:GetSelectionCount() == #expected and #selected == #expected, label .. " count")
		for index, friend in ipairs(expected) do
			check(selected[index] == friend and friends:IsFriendSelected(friend.uid), label .. " identity and order")
		end
		if #expected == 1 then
			check(friends.selectedFriendUID == expected[1].uid and BFL.FriendActions.Same(
				friends.selectedFriendAction, BFL.FriendActions.Capture(expected[1])), label .. " single recipient")
		else
			check(not friends.selectedFriendUID and not friends.selectedFriendAction, label .. " no single recipient")
		end
	end

	check(click(first), "Plain selection permits whisper")
	expect("Single", a)
	check(first.bflSelected and duplicate.bflSelected, "All copies selected")
	duplicate.bflNativeHover = true
	check(click(last), "Changing selection permits whisper")
	check(not first.bflSelected and not duplicate.bflSelected and duplicate.locked, "Both copies cleared, hover retained")
	duplicate.bflNativeHover = nil
	check(not click(last), "Plain toggle suppresses whisper")
	expect("Toggle")
	check(not click(first, true), "Ctrl suppresses whisper")
	click(last, true)
	expect("Add", a, d)
	click(duplicate, true)
	expect("Remove through duplicate", d)
	click(duplicate)
	check(not click(last, false, true), "Shift suppresses whisper")
	expect("Range from second group including offscreen Cora", a, c, d)
	click(first)
	click(last, false, true)
	expect("Range across headers, duplicates and offscreen rows", a, b, c, d)
	click(duplicate, false, true)
	expect("Shorter range retains original anchor", a, b)
	click(last, true)
	click(duplicate, true, true)
	expect("Ctrl+Shift extends selection", a, b, c, d)
	click(last)
	expect("Plain click replaces multi-selection", d)
	click(first, false, true)
	expect("Reverse range", a, b, c, d)

	local replacement = contact("Ada")
	rows[1].friend, rows[4].friend, friends.friendsList[4] = replacement, replacement, replacement
	friends:ReconcileFriendSelection(rows)
	expect("Refreshed contact survives", replacement, b, c, d)
	replacement.guid = "changed"
	friends:ReconcileFriendSelection(rows)
	expect("Reused UID with changed GUID removed", b, c, d)
	check(not click(first), "Stale click cannot replace selection")
	table.remove(friends.friendsList, 3)
	friends:ReconcileFriendSelection(rows)
	expect("Removed member pruned", c, d)
	table.remove(rows, 5)
	friends:ReconcileFriendSelection(rows)
	expect("Collapsed or filtered member pruned", d)
	bind(first, rows[1])
	click(first, true)
	friends:SetSearchText("Ada", true)
	expect("Search clears selection")
	click(first)
	friends:SetSearchText("Ada", true)
	expect("Unchanged search retains selection", replacement)
	friends:SetFilterMode("online")
	expect("Manual filter clears selection")
	friends.searchText, friends.filterMode = "", "all"
	friends.scrollBox, friends.classicDisplayList, friends.classicButtonPool = nil, nil, nil
end
-- Account IDs alone cannot authorize an action when Battle.net reuses a record.
do
	local owner = { type = "bnet", uid = "bnet_Ada#1234", bnetAccountID = 5, battleTag = "Ada#1234" }
	local other = contact("Grace")
	local rows = { entry(owner, 1), entry(other, 1), entry(owner, 2) }
	local first, duplicate, last = bind({}, rows[1]), bind({}, rows[3]), bind({}, rows[2])
	friends.friendsList, friends.classicDisplayList = { owner, other }, rows
	friends.classicButtonPool = { first, duplicate, last }
	friends:HandleSelectionClick(duplicate)
	table.remove(rows, 3)
	friends:ReconcileFriendSelection(rows)
	check(friends:GetSelectionCount() == 1, "A visible duplicate survives collapsing the original group")
	friends:HandleSelectionClick(last, false, true)
	check(friends:GetSelectionCount() == 1 and friends:IsFriendSelected(other.uid), "A hidden anchor cannot jump groups")
	friends:HandleSelectionClick(first, true)
	owner.battleTag = "Another#1234"
	local current = friends:GetSelectedFriends()
	check(#current == 1 and current[1] == other, "A pooled account cannot inherit a pending action")
	friends:ReconcileFriendSelection(rows)
	check(friends:GetSelectionCount() == 1 and not first.bflSelected, "Changed account removed from selection")
	owner.uid = secret
	check(not friends:HandleSelectionClick(first), "A restricted UID cannot become selected")
	check(not friends:IsFriendSelected(secret), "Restricted UIDs cannot access the selection table")
	owner.uid = "bnet_Ada#1234"
	friends:ClearSelection()
	friends.friendsList = { other, contact("Grace") }
	check(not friends:HandleSelectionClick(last), "Two roster contacts sharing a UID are ambiguous")
end
-- A roster can be published before the next provider repaint.
do
	local a, b, c = contact("Ana"), contact("Brook"), contact("Cali")
	friends.friendsList = { a, b, c }
	friends.classicDisplayList = { entry(a, 1), entry(b, 1), entry(c, 1) }
	local first, last = bind({}, friends.classicDisplayList[1]), bind({}, friends.classicDisplayList[3])
	friends.classicButtonPool = { first, last }
	friends:HandleSelectionClick(first)
	friends.friendsList[1] = contact("Replacement")
	friends:HandleSelectionClick(last, false, true)
	check(not friends:IsFriendSelected(b.uid), "A stale range anchor must never select intervening contacts")
	friends:ClearSelection()
end
-- Table binds the same identity and restores highlights on offscreen rows.
do
	env.BetterFriendsFrame = { ScrollFrame = { ScrollBox = {} } }
	env.TableView = { Configure = function() return {} end, Context = function() end }
	env.hosts = {}
	env.Safe = function(value) return value end
	env.Read = function(record, field) return record[field] end
	function friends:GetFriendUID(friend) return friend.uid end
	execute(between("Modules/FriendsList.lua", "function FriendsList:BindFriendGroupAction(", "function FriendsList:UpdateFriendButton("))
	execute(between("BetterFriendlist_TableView/TableView.lua", "function TableView:UpdateFriendRow(", 'local ui = BFL:GetModule("FriendsUI")') .. "end")
	local a, b, c = contact("Amy"), contact("Bel"), contact("Col")
	local data = { entry(a, 1), entry(b, 1), entry(c, 1), entry(a, 2) }
	local first, second, copy = { dragOverlay = {} }, { dragOverlay = {} }, { dragOverlay = {} }
	friends.classicDisplayList, friends.classicButtonPool = data, { first, second, copy }
	friends.friendsList = { a, b, c }
	env.TableView:UpdateFriendRow(friends, first, data[1])
	env.TableView:UpdateFriendRow(friends, second, data[2])
	friends:HandleSelectionClick(first)
	friends:HandleSelectionClick(second, true)
	env.TableView:UpdateFriendRow(friends, copy, data[4])
	check(first.bflSelected and second.bflSelected and copy.bflSelected, "Table binds highlighted duplicates after scrolling")
	env.TableView:UpdateFriendRow(friends, first, data[3])
	check(not first.bflSelected, "Table clears recycled highlights")
	first.bflFriendAction = false
	check(not friends:HandleSelectionClick(first) and friends:GetSelectionCount() == 2, "Unverified click is ignored")
	friends:ClearSelection()
	check(not second.bflSelected and not copy.bflSelected, "Table clears all copies")

	local tags = {}
	env.QuickFilters = {
		GetSelectedTagFilters = function() return tags end,
		RefreshDropdown = function() end, InvalidateTagFilterCache = function() end,
	}
	env.ResolveFilter = function(mode) return mode end
	env.RefreshVisibleMenuLabels = function() end
	env.GetFriendsList = function() return friends end
	env.wipe = function(values) for key in pairs(values) do values[key] = nil end end
	execute(between("Modules/QuickFilters.lua", "function QuickFilters:SetTagFilter(", "function QuickFilters:PassesTagFilters("))
	execute(between("Modules/QuickFilters.lua", "function QuickFilters:SetFilter(", "function QuickFilters:GetFilterText()"))
	execute(between("Modules/QuickFilters.lua", "function QuickFilters:GetActiveCount()", "local function GetFriendsFilterSelectionText("))
	function env.QuickFilters:GetActiveTagFilterDefinitions()
		local defs = {}
		for tag in pairs(tags) do defs[#defs + 1] = tag end
		return defs
	end
	local redraws = 0
	BFL.ForceRefreshFriendsList = function() redraws = redraws + 1 end
	friends:HandleSelectionClick(second)
	env.QuickFilters:SetFilter("online")
	check(friends:GetSelectionCount() == 0, "Dropdown mode clears selection")
	env.QuickFilters:SetFilter("all")
	friends:HandleSelectionClick(second)
	env.QuickFilters:SetTagFilter("raid", true)
	check(friends:GetSelectionCount() == 0, "Tag dropdown clears selection")
	friends:HandleSelectionClick(second)
	env.QuickFilters:SetTagFilter("raid", true)
	check(friends:GetSelectionCount() == 1, "Unchanged tags preserve selection")
	local before = redraws
	env.QuickFilters:ResetFilters()
	check(redraws > before, "Tag-only reset redraws the list")
	check(friends:GetSelectionCount() == 0, "Resetting only tag filters clears selection")
	env.QuickFilters:SetFilter("online")
	env.QuickFilters:SetTagFilter("raid", true)
	env.QuickFilters:SetTagFilter("pvp", true)
	check(env.QuickFilters:GetActiveCount() == 3, "Mode and tags contribute to the filter count")
	friends.searchText, friends.sortMode = "Amy", "name"
	env.QuickFilters:ResetFilters()
	check(env.QuickFilters:GetActiveCount() == 0 and not next(tags), "Reset clears all restrictions")
	check(friends.searchText == "Amy" and friends.sortMode == "name", "Reset preserves search and order")
end
check(updates > 0, "Selection changes refresh the action bar")
io.write("[OK] Friend selection: " .. checks .. " checks\n")
