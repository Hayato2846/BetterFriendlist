-- Portable regression checks for saved layouts, typed sorting and privacy.
local root = arg[1] or "."
local modules, saved, private = {}, {}, false
local nicknames = {}
local secret = setmetatable({}, { __index = function() error("secret table was indexed") end })
local function Copy(value)
	if type(value) ~= "table" then return value end
	local result = {}
	for key, child in pairs(value) do result[key] = Copy(child) end
	return result
end
CopyTable = Copy
unpack = unpack or table.unpack
issecrettable = function(value) return value == secret end
GetServerTime = function() return 10000 end
SecondsToTime = function(value) return tostring(value) end
FRIENDS_LIST_ONLINE, FRIENDS_LIST_OFFLINE, AFK, DND = "Online", "Offline", "Away", "Busy"
SlashCmdList = {}
local BFL = { L = { BNET_GAME_FEN = "Diablo IV", BNET_GAME_GRY = "Warcraft Rumble" }, HasRecentAllies = true }
function BFL:IsSecret(value) return value == secret end
function BFL:RegisterModule(name, module) modules[name] = module; return module end
function BFL:GetModule(name) return modules[name] end
BFL.StreamerMode = { IsActive = function() return private end }
modules.DB = {
	Get = function(_, key, fallback) if saved[key] == nil then return fallback end; return saved[key] end,
	Set = function(_, key, value) saved[key] = value end,
	GetNickname = function(_, uid) return nicknames[uid] end,
}
modules.FriendsUI = { IsTableActive = function() return true end }
modules.FriendsList = {
	GetDisplayName = function(_, friend) return private and "***" or friend.name end,
	GetDisplayLocation = function(_, friend) return friend.zone end,
}
local function Load(path) assert(loadfile(root .. "/" .. path))("BetterFriendlist", BFL) end
Load("Utils/ClassicCompat.lua")
Load("Utils/ClassUtils.lua")
Load("Data/TableColumns.lua")
Load("BetterFriendlist_TableView/TableView.lua")
local model = modules.TableView
model:Initialize()
-- UI refresh is not part of this portable model test.
model.Refresh = function() end
local checks = 0
local function Check(value, message) checks = checks + 1; assert(value, message) end
do
	local account = { clientProgram = "WoW", wowProjectID = 1, classID = 15, isOnline = true }
	local contact = { name = "Player", connected = true, type = "bnet", gameAccountInfo = account }
	local context = model:Context("friends", contact, nil, modules.FriendsList)
	Check(context.zone == "Talebound", "Table shows the activity in the location cell")
	account.classID, account.areaName = 8, "Dornogal"
	Check(model:Context("friends", contact, nil, modules.FriendsList).zone == "Dornogal",
		"returning to regular Retail restores the location label")
end
do
	local before = saved.tableLayouts
	local fontLayout = { columns = {
		{ id = "note", font = "Unavailable media", fontSize = 99, fontFlags = "NONE",
			fontColor = { r = 1.5, g = 0.3, b = -0.5, a = 0 } },
		{ id = "name", font = "", fontSize = 0 / 0, fontFlags = secret, fontColor = { r = 1, g = 1, b = 1, a = math.huge } },
		{ id = "status", font = "Unused", fontSize = 24 },
	} }
	model:SaveLayout("friends", fontLayout)
	model:SaveLayout("recent_allies", { columns = { { id = "note", fontSize = 9 } } })
	local note = model:FindReadColumn("friends", "note")
	Check(note.font == "Unavailable media" and note.fontSize == 24 and note.fontFlags == "NONE",
		"normalization retains unknown media and explicit None, and bounds the size")
	Check(note.fontColor.r == 1 and note.fontColor.b == 0 and note.fontColor.a == 0,
		"normalization bounds color channels and preserves transparent alpha")
	local name = model:FindReadColumn("friends", "name")
	Check(not name.font and not name.fontSize and not name.fontFlags and not name.fontColor, "malformed overrides inherit safely")
	Check(not model:FindReadColumn("friends", "status").fontSize, "icon-only columns discard text overrides")
	model:SaveNamedView("friends", "Typography")
	model.editorView, model.editorID = "recent_allies", "note"
	local otherDraft = model:Draft()
	otherDraft.fontSize = 14
	model:ResetColumnWidths("friends")
	model:SetVisible("friends", "note", false)
	model:MoveColumn("friends", "note", "name", true)
	Check(model:FindReadColumn("friends", "note").fontSize == 24, "header operations preserve font settings")
	Check(model:LoadNamedView("friends", "Typography") and model:FindReadColumn("friends", "note").fontFlags == "NONE",
		"named layouts retain independent font settings")
	Check(model:Draft() == otherDraft and otherDraft.fontSize == 14 and model:FindReadColumn("recent_allies", "note").fontSize == 9,
		"loading a friends layout preserves the other view and its pending changes")
	model.editorView, model.editorID = "friends", nil
	saved.tableLayouts = before
end
local friends, recent = model:GetLayout("friends"), model:GetLayout("recent_allies")
Check(#friends.columns == 18 and #recent.columns == 12, "context-specific catalogs include optional friend-only favorites and account details")
do
	local reads = 0
	modules.KnownCharacters = { GetSpecSummary = function()
		reads = reads + 1
		return { charspecs = "Guardian", accountspecs = "Blood, Guardian", accountroles = "Tank" }
	end }
	for _, id in ipairs({ "charspecs", "accountspecs", "accountroles" }) do
		Check(model:FindColumn("friends", id).visible == false and not model:FindColumn("recent_allies", id),
			"Manual tracker columns are optional and friends-only")
	end
	model:Context("friends", {}, nil, nil, { fields = { level = true } })
	model:Context("friends", {})
	Check(reads == 0, "Other projections and ordinary rows with hidden tracker columns never read spec data")
	local tracker = { fields = { charspecs = true, accountspecs = true, accountroles = true } }
	local result = model:Context("friends", {}, nil, nil, tracker)
	Check(reads == 1 and result.charspecs == "Guardian" and result.accountspecs == "Blood, Guardian"
		and result.accountroles == "Tank", "A projection resolves all three columns together")
	private = true
	result = model:Context("friends", {}, nil, nil, tracker)
	Check(reads == 1 and not result.accountroles, "Streamer mode skips all spec columns")
	private = false
	local layout = model:GetLayout("friends")
	table.insert(layout.columns, { id = "custom:71", format = "%accountroles%", visible = true })
	model:SaveLayout("friends", layout, "layout")
	Check(model:Context("friends", {}).accountroles == "Tank", "Visible custom columns request the referenced data")
	layout.columns[#layout.columns].format, layout.columns[#layout.columns].sortField = "%name%", "accountroles"
	layout.sort = { id = "custom:71" }
	model:SaveLayout("friends", layout)
	Check(model:UsesSpecColumns(), "A custom sort by a hidden tracker field is refreshed on edits")
	model:SaveLayout("friends", friends, "layout")
	Check(not model:Context("friends", {}).accountroles, "Hiding the last tracker field releases the data")
	modules.KnownCharacters = nil
end
do
	BFL.IsForever = true
	BFL.L.KC_CHARACTER_ROLES, BFL.L.KC_ACCOUNT_ROLES = "Character roles", "Account roles"
	local columns = model:DefaultLayout("friends").columns
	Check(#columns == 17 and columns[16].id == "charspecs" and columns[17].id == "accountroles"
		and model:Title(columns[16]) == "Character roles" and model:Title(columns[17]) == "Account roles",
		"Forever offers only character and account roles")
	for _, legacyFirst in ipairs({ true, false }) do
		local legacy = { id = "accountspecs", visible = true, width = 218 }
		local roles = { id = "accountroles", visible = false, width = 170 }
		local savedLayout = { columns = legacyFirst and { legacy, roles } or { roles, legacy }, sort = { id = "accountspecs", descending = true } }
		local layout = model:NormalizeLayout("friends", savedLayout)
		Check(#layout.columns == 17 and layout.columns[1].id == "accountroles" and layout.columns[1].visible
			and layout.columns[1].width == 218 and layout.sort.id == "accountroles" and layout.sort.descending,
			"Forever keeps visible imported account specs as a single sortable role column")
		roles.visible = true
		Check(model:NormalizeLayout("friends", savedLayout).columns[1].width == 170,
			"An already visible account role column takes precedence")
	end
	Check(model:ValidateFormat("friends", "%charspecs% / %accountspecs%") and not model:ValidateFormat("recent_allies", "%accountspecs%"),
		"Existing custom tracker fields stay valid only for friends on Forever")
	local custom = model:NormalizeLayout("friends", { columns = {
		{ id = "custom:7", format = "%charspecs% / %accountspecs%", sortField = "accountspecs" },
	} }).columns[1]
	modules.KnownCharacters = { GetSpecSummary = function()
		return { rolesOnly = true, charspecs = "Tank", accountspecs = "Healer, Tank", accountroles = "Tank, Healer" }
	end }
	local context = model:Context("friends", {}, nil, nil, { fields = { charspecs = true, accountspecs = true } })
	Check(custom.sortField == "accountroles" and model:Cell(custom, context) == "Tank / Tank, Healer",
		"Imported formats show the same stable role order as the account role column")
	modules.KnownCharacters = nil
	BFL.IsForever = false
end
Check(model:FindColumn("friends", "guild") == nil, "unsupported guild column is unavailable")
do
	local original = model:GetLayout("friends")
	model:SetColumnWidth("friends", "name", 190)
	model:ToggleSort("friends", "name")
	Check(model:SaveNamedView("friends", "  Raid  "), "save the current layout under a trimmed name")
	Check(not model:SaveNamedView("friends", "Raid"), "duplicates cannot overwrite a saved view")
	Check(model:SaveNamedView("recent_allies", "Raid"), "each tab has independent named views")
	Check(model:SaveNamedView("friends", "Groups", "Raid"), "a saved layout can be renamed")
	Check(not model:LoadNamedView("friends", "Raid"), "the previous name no longer resolves")
	model:SaveLayout("friends", original)
	model.drafts["friends:name"], model.drafts["recent_allies:name"] = {}, {}
	Check(model:LoadNamedView("friends", "Groups"), "apply the renamed layout")
	local applied = model:GetLayout("friends")
	Check(applied.sort.id == "name" and model:FindColumn("friends", "name").width == 190,
		"saved views restore the precise width and sort")
	Check(not model.drafts["friends:name"] and model.drafts["recent_allies:name"], "load clears drafts for the target tab only")
	model:SetColumnWidth("friends", "name", 220)
	model:LoadNamedView("friends", "Groups")
	Check(model:FindColumn("friends", "name").width == 190, "live edits do not mutate a named snapshot")
	Check(model:DeleteNamedView("friends", "Groups"), "delete a named snapshot")
	Check(not model:LoadNamedView("friends", "Groups") and model:LoadNamedView("recent_allies", "Raid"),
		"delete affects the chosen tab and saved view only")
	model:DeleteNamedView("recent_allies", "Raid")
	model:SaveLayout("friends", original)
end
model:SetWrap("friends", "name", true)
Check(model:FindColumn("friends", "name").wrap == true, "column wrapping survives persistence")
model:SetWrap("friends", "status", true)
Check(not model:FindColumn("friends", "status").wrap, "icon columns do not acquire text wrapping")
model:SetWrap("friends", "name", false)
model:SetVisible("friends", "level", false)
Check(not model:FindColumn("friends", "level").visible, "explicit false survives save")
Check(model:FindColumn("recent_allies", "level").visible, "independent view visibility")
model:MoveColumn("friends", "status", "character", false)
Check(model:GetLayout("friends").columns[2].id == "status", "moving right before a target accounts for removing the source")
model:MoveColumn("friends", "status", "character", true)
Check(model:GetLayout("friends").columns[3].id == "status", "moving after a target uses its trailing edge")
model:MoveColumn("friends", "status", "name", false)
Check(model:GetLayout("friends").columns[1].id == "status", "moving left before the first column keeps the insertion edge")
Check(model:GetLayout("recent_allies").columns[1].id == "status", "independent view order")
local invalid = model:NormalizeLayout("friends", { columns = { { id = "name", visible = false }, { id = "name", visible = false }, { id = "bogus" } } })
Check(#invalid.columns == 18 and invalid.columns[1].visible, "deduplicate, recover missing fields and retain a visible column")
Check(#model:NormalizeLayout("friends", secret).columns == 18, "secret layout is never indexed")
local migrated = model:NormalizeLayout("friends", { columns = { { id = "guild", visible = true }, { id = "name", visible = true } } })
Check(migrated.columns[1].id == "name", "saved layouts discard the unsupported guild column")
Check(model:ValidateFormat("friends", "%NAME% (%level%)"), "case-insensitive supported placeholders")
Check(not model:ValidateFormat("recent_allies", "%battletag%"), "reject fields from the wrong context")
Check(not model:ValidateFormat("friends", "%missing%"), "reject unknown placeholders")
Check(not model:ValidateFormat("friends", "first\nsecond"), "reject multiline formats")
model.editorView = "friends"
model:CreateColumn()
local custom = model:EditorColumn()
local draft = model:Draft()
draft.title, draft.format = "Details", "%character% - %level%"
draft.wrap = true
Check(model:FindColumn("friends", custom.id).title ~= "Details", "draft does not alter saved fields")
Check(not model:FindColumn("friends", custom.id).wrap and model:Draft().wrap, "custom wrapping stays in the preview draft until Apply")
model.editorView = "recent_allies"; model.editorID = nil; model:Draft()
model.editorView, model.editorID = "friends", custom.id
Check(model:Draft().title == "Details", "draft survives view switching")
Check(model:ApplyDraft(), "valid custom draft applies")
Check(model:FindColumn("friends", custom.id).wrap == true, "Apply commits custom wrapping")
model:SetWrap("friends", custom.id, false)
model.editorID = "name"
model:Draft().wrap = true
Check(not model:FindColumn("friends", "name").wrap and model:ApplyDraft(), "built-in wrapping supports explicit Apply")
model:Draft().wrap = false
model.drafts["friends:name"] = nil
Check(model:Draft().wrap == true, "Discard restores the saved built-in text mode")
model:SetWrap("friends", "name", false)
model.editorID = custom.id
Check(model:Cell(model:EditorColumn(), { character = "Aster", level = "80" }) == "Aster - 80", "custom cell uses context fields")
friends = model:GetLayout("friends")
friends.sort = { id = "level", descending = false }
for _, column in ipairs(friends.columns) do if column.id == "level" then column.visible = true end end
model:SaveLayout("friends", friends)
local records = { { name = "A", level = 100 }, { name = "B", level = 9 }, { name = "C" }, { name = "D", level = 9 } }
model:Sort("friends", records)
Check(records[1].name == "B" and records[2].name == "D" and records[3].name == "A" and records[4].name == "C", "numeric ascending, stable ties and missing values last")
model:ToggleSort("friends", "level")
model:Sort("friends", records)
Check(records[1].name == "A" and records[4].name == "C", "descending still puts missing values last")
model:SetVisible("friends", "level", false)
Check(model:GetLayout("friends").sort == nil, "hiding sorted column restores base ordering")
Load("Utils/IntlCompat.lua")
BFL.IntlCompat._testAPI = false
function BFL:StripAccents(text) return (text:gsub("Ä", "A"):lower()) end
model:ToggleSort("friends", "name")
records = { { name = "Zebra" }, { name = "" }, { name = "|cff88aaffÄnne|r" }, { name = "Anton" } }
model:Sort("friends", records)
Check(records[1].name:find("Änne", 1, true) and records[2].name == "Anton" and records[4].name == "",
	"text column sorting uses BFL's accent handling, ignores color markup and leaves empty values last")
model:ResetSort("friends")

do
	local prior = model:GetLayout("friends")
	local layout = { columns = { { id = "custom:99", title = "Note and level", format = "%note% %level%", sortField = "text", visible = true } },
		sort = { id = "custom:99" } }
	model:SaveLayout("friends", layout)
	local normalize, passes = model.NormalizeLayout, 0
	model.NormalizeLayout = function(self, ...)
		passes = passes + 1
		return normalize(self, ...)
	end
	local function Unexpected() error("the custom sort read an unrelated field") end
	modules.FriendsList.GetTableNameText = Unexpected
	modules.FriendsList.GetFormatGameName = Unexpected
	modules.TagChips = { GetVisibleRowTags = Unexpected }
	local customRecords = {
		{ name = "A", type = "bnet", connected = true, note = "Zebra", level = 1 },
		{ name = "Z", type = "bnet", connected = true, note = "Amber", level = 9 },
	}
	model:Sort("friends", customRecords)
	Check(customRecords[1].name == "Z" and passes == 1, "custom sort resolves its format tokens and normalizes the layout once")
	model.NormalizeLayout = normalize
	modules.FriendsList.GetTableNameText, modules.FriendsList.GetFormatGameName, modules.TagChips = nil, nil, nil

	model:SaveLayout("friends", { columns = { { id = "lastonline", visible = true } }, sort = { id = "lastonline" } })
	local lastOnlineRecords = { { connected = true, lastOnlineTime = 10 }, { lastOnlineTime = 200 }, { lastOnlineTime = 100 } }
	model:Sort("friends", lastOnlineRecords)
	Check(lastOnlineRecords[1].lastOnlineTime == 100 and lastOnlineRecords[3].connected,
		"Last Online sorts offline timestamps and places online friends with missing values last")
	model:SaveLayout("friends", prior)
end

do
	local prior = model:GetLayout("friends")
	model:SaveLayout("friends", { columns = { { id = "level", visible = true } }, sort = { id = "level" } })
	local alpha, bravo, unknown = { level = 12 }, { level = 12 }, {}
	local context, reads = model.Context, 0
	model.Context = function(self, ...)
		reads = reads + 1
		return context(self, ...)
	end

	local keys = {}
	local first, second = { unknown, bravo, alpha }, { alpha, unknown, bravo }
	model:Sort("friends", first, "favorites", nil, keys)
	model:Sort("friends", second, "custom", nil, keys)
	Check(reads == 3, "shared rows with numeric and missing sort values are each read once per build")
	Check(first[1] == bravo and second[1] == alpha and first[3] == unknown and second[3] == unknown,
		"ties retain each group's original order and missing keys remain last")
	alpha.level = 3
	model:Sort("friends", first, "favorites", nil, {})
	Check(reads == 6 and first[1] == alpha, "the next display build reads fresh sort values")

	local groupReads = 0
	modules.TagChips = { GetVisibleRowTags = function(_, friend, _, groupId)
		groupReads = groupReads + 1
		local comesFirst = (friend == alpha) == (groupId == "tag:one")
		return { { name = comesFirst and "Amber" or "Zebra" } }
	end }
	local tagColumn = { id = "custom:99", visible = true, title = "Tags", format = "%TaGs%", sortField = "text" }
	for _, column in ipairs({ { id = "tags", visible = true }, tagColumn }) do
		model:SaveLayout("friends", { columns = { column }, sort = { id = column.id } })
		keys = {}
		first, second = { alpha, bravo }, { alpha, bravo }
		model:Sort("friends", first, "tag:one", nil, keys)
		model:Sort("friends", second, "tag:two", nil, keys)
		Check(first[1] == alpha and second[1] == bravo and next(keys) == nil,
			"tag sorting honors each group's displayed values for " .. column.id)
	end
	Check(groupReads == 8, "both groups resolve their own tag sort keys")

	tagColumn.sortField = "level"
	model:SaveLayout("friends", { columns = { tagColumn }, sort = { id = tagColumn.id } })
	keys, reads = {}, 0
	model:Sort("friends", first, "tag:one", nil, keys)
	model:Sort("friends", second, "tag:two", nil, keys)
	Check(reads == 2 and groupReads == 8 and first[1] == alpha and second[1] == alpha,
		"a custom column with tags displayed still shares keys when it sorts by an independent field")
	modules.TagChips, model.Context = nil, context
	model:SaveLayout("friends", prior)
end

do
	local prior = model:GetLayout("friends")
	local priorView, priorID = model.editorView, model.editorID
	model:SaveLayout("friends", { columns = {
		{ id = "name", visible = true },
		{ id = "level", visible = true },
		{ id = "custom:51", title = "Menu test", format = "%name%", visible = true },
	} })
	model.editorView, model.editorID = "friends", "name"
	local normalize, passes = model.NormalizeLayout, 0
	model.NormalizeLayout = function(self, ...)
		passes = passes + 1
		return normalize(self, ...)
	end
	local menu = {}
	BFL.L.TABLE_TEXT_WRAP = "Wrap test"
	BFL.L.TABLE_SHOW_COLUMN_HEADER = "Show label"
	BFL.L.TABLE_AUTO_WIDTH = "Automatic column width"
	BFL.CreateContextMenu = function(owner, generate)
		generate(owner, {
			CreateButton = function(self) return self end, CreateDivider = function() end,
			CreateTitle = function(_, text) assert(text == BFL.L.TABLE_SCOPE_COLUMN or text == BFL.L.TABLE_SCOPE_VIEW) end,
			CreateCheckbox = function(_, title, selected, click) menu[title] = { selected = selected, click = click } end,
		})
	end
	local layout = model:GetReadLayout("friends")
	local name, index = model:FindReadColumn("friends", "name")
	model:HeaderMenu({ column = name }, "friends")
	local nameChoice = assert(menu[model:Title(name)])
	local customChoice = assert(menu["Menu test"])
	local wrapChoice = assert(menu["Wrap test"])
	for _ = 1, 3 do
		Check(model:GetReadLayout("friends") == layout and model:EditorColumn() == name
			and model:FindReadColumn("friends", "name") == layout.columns[index] and nameChoice.selected(),
			"the editor and open menu reuse the same normalized snapshot")
	end
	Check(passes == 1, "repeated column and menu queries normalize only once")
	local recentLayout = model:GetReadLayout("recent_allies")
	local afterRecent = passes
	Check(recentLayout ~= layout and model:GetReadLayout("recent_allies") == recentLayout and passes == afterRecent,
		"each view has its own reusable snapshot")

	local editable = model:GetLayout("friends")
	editable.columns[1].visible = false
	Check(nameChoice.selected(), "editing a writable layout copy does not alter menu reads")
	model:SetVisible("friends", "name", false)
	Check(not nameChoice.selected() and model:GetReadLayout("friends") ~= layout,
		"an already open menu sees the updated saved layout")
	nameChoice.click()
	Check(nameChoice.selected(), "the menu action reads and toggles the current visibility")
	wrapChoice.click()
	Check(wrapChoice.selected() and model:EditorColumn().wrap, "the editor and open menu see the same saved wrapping")
	local labelChoice = assert(menu["Show label"])
	model:ToggleSort("friends", "name")
	labelChoice.click()
	Check(not labelChoice.selected() and nameChoice.selected() and model:Draft().hideHeader,
		"hiding the label keeps the column visible and updates its editor draft")
	Check(model:GetReadLayout("friends").sort.id == "name"
		and not model:FindReadColumn("recent_allies", "name").hideHeader,
		"the label toggle preserves sorting and the other view")
	Check(model:SaveNamedView("friends", "Compact") and model:GetReadLayout("friends").columns[1].hideHeader,
		"named layouts can save a hidden label")
	labelChoice.click()
	Check(labelChoice.selected() and not model:Draft().hideHeader, "the header label can be restored")
	model:LoadNamedView("friends", "Compact")
	Check(not labelChoice.selected(), "named views restore the saved label state")
	model:DeleteNamedView("friends", "Compact")
	model:SaveLayout("friends", prior)
	Check(not customChoice.selected(), "open menu reads tolerate a column removed by a concurrent editor action")
	customChoice.click()
	Check(not model:FindReadColumn("friends", "custom:51"), "a stale menu action cannot restore a removed column")

	model.NormalizeLayout, BFL.CreateContextMenu, BFL.L.TABLE_TEXT_WRAP = normalize, nil, nil
	model.editorView, model.editorID = priorView, priorID
end

local function CheckRealmSort(view, input, expected)
	local columns = { { id = input, visible = true }, { id = "custom:1", title = "Test", format = "%name%", sortField = input, visible = true } }
	local layout = model:NormalizeLayout(view, { columns = columns, sort = { id = input, descending = true } })
	Check(layout.columns[1].id == expected and layout.sort.id == expected and layout.sort.descending,
		view .. " retains the active location column and direction after converting Realm/Ruleset")
	Check(layout.columns[2].sortField == expected, view .. " retains location-based custom sorting after converting Realm/Ruleset")
end
for _, view in ipairs({ "friends", "recent_allies" }) do
	BFL.IsForever = true
	CheckRealmSort(view, "realm", "ruleset")
	BFL.IsForever = false
	CheckRealmSort(view, "ruleset", "realm")
end
Check(model:FindColumn("friends", "nickname").visible == false and not model:FindColumn("recent_allies", "nickname"),
	"Nickname is optional for Friends and unavailable for Recent Allies")
Check(model:ValidateFormat("friends", "%nickname%") and not model:ValidateFormat("recent_allies", "%nickname%"),
	"Nickname remains a friend-only format field")

Load("Modules/FilterSortRegistry.lua")
Load("BetterFriendlist_Settings/Modules/FilterSortEditor.lua")
local registry = modules.FilterSortRegistry
local function HasID(entries, id)
	for _, entry in ipairs(entries) do
		if entry.id == id then return true end
	end
	return false
end

for _, flavor in ipairs({ "retail", "classic", "forever" }) do
	BFL.IsForever, BFL.IsClassic = flavor == "forever", flavor == "classic"
	local expected = BFL.IsForever and "ruleset" or "realm"
	local other = BFL.IsForever and "realm" or "ruleset"
	Check(registry:NormalizePrimarySorterId(other) == expected, flavor .. " adapts the saved location sort")
	local fields, sorters = registry:GetSortFieldCatalog(), registry:GetVisibleSorters()
	Check(HasID(fields, expected) and not HasID(fields, other) and HasID(fields, "nickname"),
		flavor .. " shows its own location field and Nickname in the sorter editor")
	Check(HasID(sorters, expected) and not HasID(sorters, other) and HasID(sorters, "nickname"),
		flavor .. " exposes the expected built-in sorters without Beta Features")
end

BFL.GetWoWAccountLocation = function(account)
	assert(account ~= secret, "sorters must skip a secret account")
	return account.location, account.locationKind
end
nicknames.bnet_Zoe, nicknames.wow_Alpha, nicknames.bnet_Solo = "Zoe", "Alpha", "Solo"
local zoe = { id = "bnet_Zoe", bnetAccountID = 6, name = "Adam", connected = true,
	gameAccountInfo = { location = "Normal", locationKind = "ruleset" } }
local alpha = { id = "wow_Alpha", name = "Zandra", connected = true, location = "Normal", locationKind = "ruleset" }
local pvp = { name = "PvP", connected = true, location = "PvP", locationKind = "ruleset" }
local hidden = { id = "bnet_Solo", name = "Beta", connected = true, gameAccountInfo = secret }
local unrelated = { name = "Charlie", connected = true, location = "A Realm", locationKind = "realm" }
local plan = registry:CreateSortPlan("ruleset", "nickname")
local ordered = { pvp, zoe, hidden, unrelated, alpha }
table.sort(ordered, function(a, b) return registry:CompareFriendsWithSortPlan(a, b, plan) end)
Check(ordered[1] == alpha and ordered[2] == zoe and ordered[3] == pvp and ordered[4] == hidden,
	"Ruleset sorts ahead of Nickname and leaves redacted and non-Forever accounts at the end")
local builderPlan = registry:CreateSettingsSortPlan({ { field = "realm" }, { field = "nickname", direction = "desc" } }, "none")
Check(registry:CompareFriendsWithSortPlan(zoe, alpha, builderPlan),
	"older custom location chains use Ruleset on Forever with their configured Nickname direction")
private = true
Check(registry:CompareFriends(zoe, alpha, "nickname", "none"), "Streamer Mode uses the existing name fallback")
private = false
BFL.IsForever = false
zoe.uid, alpha.uid = zoe.id, alpha.id
model:SetVisible("friends", "nickname", true)
model:ToggleSort("friends", "nickname")
ordered = { zoe, pvp, alpha }
model:Sort("friends", ordered)
Check(ordered[1] == alpha and ordered[2] == zoe and ordered[3] == pvp,
	"the built-in Nickname column sorts aliases and places absent values last")
model:SetVisible("friends", "nickname", false)

local record = { type = "bnet", name = "Real name", characterName = "Character", note = "Secret note", zone = "Zone", realmName = "Realm", battleTag = "PublicTag#1234", gameAccountInfo = { clientProgram = "WoW", location = "Realm", locationKind = "realm" } }
private = true
local context = model:Context("friends", record)
Check(context.name == "***" and context.character:find("Character", 1, true) and context.note == ""
	and context.realm == "Realm" and context.battletag == "PublicTag", "friend fields hide private data and retain public character details")
private = false
record.areaName = "Area"
Check(model:Context("friends", record).zone == "Area", "zone column uses area rather than realm")
record.note = "line one\nline two"
Check(model:Context("friends", record).note == "line one line two", "data stays on one line")
Check(model:ValidateFormat("friends", "%game% - %activity%") and not model:ValidateFormat("recent_allies", "%activity%"),
	"Battle.net activity is offered for friends only")
local product = { type = "bnet", connected = true, gameAccountInfo = { clientProgram = "GRY", richPresence = "Campaign" } }
local productFields = model:Context("friends", product)
Check(productFields.game == "Warcraft Rumble" and productFields.activity == "Campaign", "separate product and activity")
private = true
Check(model:Context("friends", product).activity == "", "masked activity is empty")
private = false
product.friendLevel = secret
Check(model:Context("friends", product).activity == "", "a restricted friend level hides activity")
product.friendLevel = nil
product.connected = false
Check(model:Context("friends", product).activity == "", "no stale activity while offline")
local primary = { gameAccountID = 1, clientProgram = "WoW", richPresence = "Elwynn Forest", isOnline = true }
local multi = { uid = "bnet_Twin", type = "bnet", name = "Twin", connected = true, factionName = "Horde", isFavorite = true,
	gameAccountInfo = primary, gameAccounts = { primary, { gameAccountID = 2, clientProgram = "Fen", richPresence = "In town" }, secret } }
saved.grayOtherFaction = true
UnitFactionGroup = function() return "Alliance" end
local values, numeric, visual = model:Context("friends", multi)
Check(values.games == "World of Warcraft, Diablo IV" and values.accountdetails == "Diablo IV", "the games token and extra accounts exclude unreadable records")
Check(visual.gameCounts.WoW == 1 and visual.gameCounts.Fen == 1 and #visual.accounts == 2,
	"badge counts and picker use readable accounts and group counts by game")
Check(numeric.accountdetails == 1 and not model:CanWrap({ id = "accountdetails" }),
	"the compact column sorts by extra accounts without treating the count as wrappable text")
Check(values.name == "|cff808080Twin|r", "other-faction identity uses the Modern gray tint")
saved.grayOtherFaction = false
local decoratedCharacter = modules.FriendsList.GetTableCharacterText
modules.FriendsList.GetTableCharacterText = function(_, friend)
	return friend.characterName and ("|cffabcdef" .. friend.characterName .. "|r") or friend.name
end
Check(model:Context("friends", multi).character == "", "Battle.net accounts without a character never repeat the account label")
multi.characterName = ""
Check(model:Context("friends", multi).character == "", "an empty character name is treated as missing")
multi.characterName = "Twin"
Check(model:Context("friends", multi).character == "|cffabcdefTwin|r", "a real character can share the account label and keeps its formatting")
modules.FriendsList.GetTableCharacterText = decoratedCharacter
multi.characterName = nil
Check(visual.favorite and model:CanWrap({ id = "favorite" }) == false, "favorites use a dedicated icon without changing the text used for sorting")
saved.enableFavoriteIcon, saved.showMultiAccountInfo = false, false
values, _, visual = model:Context("friends", multi)
Check(not visual.favorite and values.accountdetails == "", "favorite and account visibility settings remain authoritative")
private = true
saved.showMultiAccountInfo = true
values, numeric, visual = model:Context("friends", multi)
Check(values.games == "World of Warcraft, Diablo IV" and #visual.accounts == 2 and numeric.accountdetails == 1,
	"Streamer Mode preserves active accounts, icons, and the picker count")
modules.RecentAllies = {
	NormalizeAlly = function(_, ally) return ally end,
	IsStreamerModeActive = function() return private end,
	GetDisplayName = function(_, character) return character.name end,
	GetInteractionText = function() return "Fought Together" end,
}
local ally = {
	characterData = { name = "PublicAlly", realmName = "Realm", level = 80, classID = 0 },
	stateData = { currentLocation = "Zone", isOnline = true },
	interactionData = { note = "Private note", interactions = { { timestamp = 9999 } } },
}
local allyValues = model:Context("recent_allies", ally)
Check(allyValues.name == "PublicAlly" and allyValues.zone == "Zone" and allyValues.interaction == "Fought Together"
	and allyValues.note == "", "Streamer Mode keeps Recent Allies' character and activity visible without the note")
modules.RecentAllies = nil
private, UnitFactionGroup = false, nil
saved.grayOtherFaction, saved.enableFavoriteIcon, saved.showMultiAccountInfo = nil, nil, nil
local geometry = model:Geometry("friends", 40)
for _, entry in ipairs(geometry) do Check(entry.width >= entry.min, "narrow geometry preserves minimum widths") end
do
	local previous = saved.tableLayouts
	model:SaveLayout("friends", { columns = { { id = "name" }, { id = "class" }, { id = "faction" } } })
	local compact, total = model:Geometry("friends", 900)
	Check(compact[2].width == 54 and compact[3].width == 62 and total == 900,
		"automatic icon columns stay compact and other columns fill available space")
	local narrow = model:Geometry("friends", 180)
	Check(narrow[2].width == 46 and narrow[3].width == 52, "icon columns can shrink to their minimums")
	model:SetColumnWidth("friends", "class", 116)
	model:SetColumnWidth("friends", "faction", 121)
	local widened = model:Geometry("friends", 190)
	Check(widened[2].width == 116 and widened[3].width == 121, "manually widened icon columns keep their saved widths")
	local resizing = model:Geometry("friends", 900, "class", 145)
	Check(resizing[2].width == 145 and resizing[3].width == 121, "the resize preview honors manual icon column widths")
	saved.tableLayouts = previous
end
Load("Modules/FrameSettings.lua")
local frameSettings = modules.FrameSettings
frameSettings.db = { defaultFrameWidth = 415, defaultFrameHeight = 570, mainFrameSize = {} }
frameSettings:EnsureLayout("RetailModern")
frameSettings:EnsureLayout("RetailTable")
frameSettings.db.mainFrameSize.RetailTable.width = 700
Check(frameSettings.db.mainFrameSize.RetailModern.width == 410, "Table window size is independent")
local opened
modules.Settings = { ShowLegacyReview = function(_, route) opened = route end }
model:OpenSettings("recent_allies")
Check(opened == "table" and model.editorView == "recent_allies", "header opens the active settings route for the correct view")
Load("BetterFriendlist_Settings/Modules/TableSettings.lua")
Check(modules.TableSettings and modules.TableSettings.Build, "active settings integration is registered")
-- Settings can open before any Blizzard Who templates are available.
local function ReadFile(path)
	local file = assert(io.open(root .. "/" .. path, "rb"))
	local text = file:read("*a"); file:close(); return text
end
local headerTemplate = "BFLWhoColumnHeaderTemplate"
local createdHeaders = {}
local noop = function() end
local Node = {}
Node.__index = Node
function Node:SetNonSpaceWrap() end
function Node:GetWidth() return self.width end
function Node:GetWrappedWidth() return 40 end
function Node:GetHeight() return self.height end
function Node:SetSize(width, height) self.width, self.height = width, height end
function Node:SetWidth(width) self.width = width end
function Node:SetTexCoord() end
function Node:SetAlpha() end
function Node:SetHeight(height) self.height = height end
function Node:SetScript(script, handler) self.scripts[script] = handler end
function Node:GetScript(script) return self.scripts[script] end
local function NewNode(parent)
	return setmetatable({ width = parent and parent.width or 640, height = 24, scripts = {} }, Node)
end
function Node:CreateTexture() return NewNode(self) end
function Node:CreateFontString() return NewNode(self) end
for _, method in ipairs({ "SetPoint", "ClearAllPoints", "SetClipsChildren", "SetColorTexture", "SetJustifyH", "SetJustifyV", "SetWordWrap", "SetMaxLines", "SetText", "SetTextColor", "Show", "Hide", "SetParent", "EnableMouse", "RegisterForClicks", "SetShown", "SetTexture" }) do Node[method] = noop end
BFL.SetTextureOrAtlas = function(texture, atlas) texture:SetTexture(atlas) end
CreateFrame = function(_, _, parent, template)
	assert(not template or template == headerTemplate or template == "BFLModernSocialCardSurfaceTemplate", "Unavailable inherited template: " .. tostring(template))
	local node = NewNode(parent)
	if template == headerTemplate then createdHeaders[#createdHeaders + 1] = node end
	return node
end
modules.FriendsUI.StyleModernWhoHeader = function(_, header) header:SetHeight(24) end
BFL.L.TABLE_PREVIEW, BFL.L.FRIEND_TAGS_COMPACT_HIDDEN = "Preview", "Hidden"
local parent = NewNode()
model:RenderPreview(parent)
local previewHeaderCount = #createdHeaders
Check(previewHeaderCount > 0, "preview creates headers without Blizzard Who templates")
for _, header in ipairs(createdHeaders) do Check(header:GetScript("OnClick") == nil, "preview headers have no Who sort callback") end
local liveHeader = model:CreateHeader({ headerClip = parent, headers = {}, view = "friends" }, 1)
Check(type(liveHeader:GetScript("OnClick")) == "function", "live header uses its Table callback")
local xml = ReadFile("BetterFriendlist_DirectoryViews/Views.xml")
local shared = ReadFile("BetterFriendlist_Modern.xml")
local sharedHeader = assert(shared:match('<Button name="' .. headerTemplate .. '".-</Button>'), "shared Who header definition is missing")
Check(not sharedHeader:find("inherits=", 1, true) and not sharedHeader:find("mixin=", 1, true) and not sharedHeader:find("<Scripts>", 1, true), "shared header is independent of Blizzard Who templates and callbacks")
local whoTemplate = '<Frame name="BFLWhoFrameTemplate"'
local who = assert(xml:match(whoTemplate .. '.-<!%-%- Bottom Buttons %-%->'), "Who layout is missing")
for _, key in ipairs({ "NameHeader", "LevelHeader", "ClassHeader" }) do
	Check(who:find('<Button parentKey="' .. key .. '" inherits="' .. headerTemplate .. '"', 1, true), "Who and Table share the same " .. key .. " template")
end
Check(not xml:find('<Button name="' .. headerTemplate, 1, true), "Who reuses the template shared with the Table editor")
do
	Load("Utils/IntlCompat.lua")
	local layout = model:GetLayout("friends")
	layout.sort = { id = "name", descending = false }
	model:SaveLayout("friends", layout)
	local encoded = { name = "|Kq7|k", battleTag = "Alpha#1234", type = "bnet", connected = true }
	local ordinary = { name = "Zulu", type = "wow", connected = true }
	local rows = { ordinary, encoded }
	model:Sort("friends", rows)
	Check(rows[1] == encoded, "opaque Battle.net display names sort by the readable short BattleTag")
	Check(model:Context("friends", encoded).name == encoded.name, "sorting does not replace the displayed name")
	private = true
	local context = model:Context("friends", encoded, nil, nil, { fields = { name = true }, forSort = true })
	Check(context.name == "***", "Streamer Mode keeps the configured private display name during sorting")
	private = false
end

io.write("[OK] Table view: " .. checks .. " portable regression checks\n")
