-- Production Modern text/icon helpers and Table's client-specific fields.
local repo = assert(arg[1], "repository root required")
local function read(path)
	local file = assert(io.open(repo .. "/" .. path, "rb")); local value = file:read("*a"); file:close(); return value
end
local fixture = read("tools/BFL-FriendsListStartupSmoke.lua")
local boundary = assert(fixture:find("-- A layout switch replaces the view", 1, true))
local body = [=[
local context = setup({}, { colorClassNames = true, showFactionIcons = true })
local list, env, BFL = context.list, context.env, context.BFL
local friend = { uid = "bnet_Table#1234", type = "bnet", name = "Account", accountName = "Account", battleTag = "Table#1234",
	characterName = "Asteria", className = "Mage", classID = 8, factionName = "Alliance", level = 39, connected = true,
	gameAccountInfo = { clientProgram = "WoW", wowProjectID = 18, realmName = "CAMWOWEU01 Realm1 PvP" } }
list.settingsCache, list.settingsCacheVersion = nil, nil
check(list:GetTableNameText(friend, true) == "Account", "separate Character column removes the duplicate character from Name")
check(list.settingsCache ~= nil, "a preview can initialize Modern formatting before FriendsList Initialize runs")
check(list:GetTableNameText(friend, false):find("Asteria", 1, true), "Name retains its configured character when Character is hidden")
local character = list:GetTableCharacterText(friend)
check(character:find("|cff69ccf0", 1, true) and character:find("Asteria", 1, true), "Character uses the existing class color renderer")
check(character:find("|A", 1, true) or character:find("|T", 1, true), "Character uses the existing faction icon renderer")
local wowCharacter = list:GetTableCharacterText({ uid = "wow_Asteria", type = "wow", name = "Asteria", connected = true, classID = 8, factionName = "Alliance" })
check(wowCharacter:find("|cff69ccf0", 1, true), "character friends support plain class-color tables without ColorMixin methods")
list.settingsCache.showFactionIcons, list.settingsCache.colorClassNames = false, false
check(list:GetTableCharacterText(friend) == "Asteria", "disabled class color and faction icon settings remain authoritative")
env.GetQuestDifficultyColor = function() return { r = 1, g = 0.1, b = 0 } end
list.settingsCache.colorLevelByDifficulty = true
check(list:GetTableLevelText(39, true):find("|cff", 1, true), "Level uses difficulty color")
check(list:GetTableLevelText(39, false) == "39", "offline Level remains plain")
list.settingsCache.colorLevelByDifficulty = false
check(list:GetTableLevelText(39, true) == "39", "disabled difficulty color remains authoritative")
local texture = { SetTexCoord = function() end, SetSize = function() end, SetAlpha = function() end,
	SetTexture = function(self, value) self.value = value end, GetTexture = function(self) return self.value end,
	Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end }
local requests = 0
env.Enum["TitleIconVersion"] = { Medium = 2 }
if BFL.IsRetail then env["C_Texture"] = { SetTitleIconTexture = function(icon, client, version)
	requests = requests + 1; equal(client, "WoW", "Game uses the actual client program"); equal(version, 2, "Game uses Modern's title icon version"); icon.value = 123
end } end
BFL.modules.FriendsUI = { IsModernActive = function() return true end, IsTableActive = function() return true end }
local C_Texture = env["C_Texture"]
check(C_Texture and C_Texture.SetTitleIconTexture, "the Mainline title-icon fixture is installed")
if C_Texture and C_Texture.SetTitleIconTexture then
	list:SetFriendGameIcon(texture, friend, 18)
	list:SetFriendGameIcon(texture, friend, 18)
end
equal(requests, 1, "Game reuses the Modern title texture cache")
check(texture.shown, "connected game icon is visible")
friend.connected = false; list:SetFriendGameIcon(texture, friend, 18)
check(not texture.shown, "offline rows hide the game icon")
friend.connected = true
BFL.SetTextureOrAtlas = function(icon, atlas) icon.atlas = atlas end
local button = { status = texture }
list:SetFriendStatusVisual(button, "Interface\\FriendsFrame\\StatusIcon-Away")
equal(texture.atlas, "friends-status-away", "Status uses Modern's Away atlas")
list:SetFriendStatusVisual(button, "Interface\\FriendsFrame\\StatusIcon-DnD")
equal(texture.atlas, "friends-status-busy", "Status uses Modern's Busy atlas")
env.CopyTable = function(value)
	local result = {}; for key, child in pairs(value) do result[key] = type(child) == "table" and env.CopyTable(child) or child end; return result
end
assert(load(read("Data/TableColumns.lua"), "@Table fields", "t", env))("BetterFriendlist", BFL)
assert(load(read("BetterFriendlist_TableView/TableView.lua"), "@Table view", "t", env))("BetterFriendlist", BFL)
local tableView = BFL.modules.TableView
do
	local function noop() end
	local function createFontString()
		return {
			GetFont = function() return "TestFont", 10, "" end,
			SetFont = noop, SetWordWrap = noop, SetJustifyH = noop,
			SetText = function(self, text) self.text = text end,
			GetStringWidth = function(self) return #self.text * 5 end,
		}
	end
	env.UIParent = { CreateFontString = createFontString }
	tableView.measureText = createFontString()
	BFL.modules.FriendTags = {
		GetSetting = function(_, _, fallback) return fallback end,
		GetChipLabel = function(_, tag) return tag.name end,
	}
	context.execute(read("Modules/TagChips.lua"), "TagChips")
	local geometry = { { width = 80, column = { id = "tags", wrap = true } } }
	local function MeasureTags(tags)
		-- The ScrollBox needs the row height before the cell exists.
		return tableView:GetRowHeight("friends", friend, 80, geometry, {}, nil, { tags = tags }, list)
	end
	equal(MeasureTags({ { name = "DPS" } }), tableView:RowHeight(), "One tag with wrapping enabled fits the base row")
	equal(MeasureTags({ { name = "Healing" }, { name = "Dungeons" } }), 40,
		"Two tags that exceed the column width increase the measured row height")
end
BFL.IsForever = true
local layout = tableView:NormalizeLayout("friends", { columns = { { id = "realm", visible = true, width = 177 }, { id = "name", visible = true } } })
equal(layout.columns[1].id, "ruleset", "Forever migrates the Realm column to Ruleset")
equal(layout.columns[1].width, 177, "Ruleset migration keeps the existing column width and order")
check(tableView:Context("friends", friend).ruleset == BFL.L.RULESET_TYPE_PVP, "Ruleset uses the established Forever implementation")
friend.gameAccountInfo.realmID, friend.gameAccountInfo.realmName, friend.gameAccountInfo.realmDisplayName = 0, "", ""
friend.gameAccountInfo.richPresence = "Forever · PvP · Ashenvale"
equal(tableView:Context("friends", friend).ruleset, BFL.L.RULESET_TYPE_PVP, "Ruleset column reads presence when Forever hides realm metadata")
friend.gameAccountInfo.ruleSetDisplayName = "Trial Season"
friend.gameAccountInfo.gameAccountID = 123
friend.gameAccounts = { friend.gameAccountInfo }
local native, _, visual = tableView:Context("friends", friend)
equal(native.ruleset, "Trial Season", "Forever Table uses the new display field")
equal(tableView:Context("friends", friend, nil, nil, { forSort = true, fields = { ruleset = true } }).ruleset,
	"PvP", "Forever Table still sorts by the established ruleset label")
equal(native.zone, "Ashenvale", "Table keeps a structured zone separate from the native ruleset")
equal(visual.accounts[1].ruleSetDisplayName, "Trial Season", "Table's account picker retains the native ruleset label")
friend.gameAccounts, friend.gameAccountInfo.gameAccountID = nil, nil
friend.gameAccountInfo.areaName = ""
equal(tableView:Context("friends", friend, nil, nil, { fields = { zone = true } }).zone,
	"Ashenvale", "A zone-only projection can recover the area when the API's area is blank")
friend.gameAccountInfo.areaName = nil
BFL.IsForever = false
equal(tableView:Context("friends", friend).realm, "Trial Season", "Retail Table displays the native label in its existing location column")
friend.gameAccountInfo.wowProjectID = 1
equal(tableView:Context("friends", friend).zone, "", "After a project switch Table discards stale Forever status text")
friend.gameAccountInfo.wowProjectID = 18
BFL.IsForever, friend.gameAccountInfo.ruleSetDisplayName = true, nil
equal(tableView:Context("friends", friend).game, "World of Warcraft", "Table uses the same World of Warcraft label as format fields")
for _, view in ipairs({ "friends", "recent_allies" }) do
	local found = false
	for _, id in ipairs(tableView:FieldOrder(view)) do check(id ~= "realm", "Forever excludes the Realm column"); if id == "ruleset" then found = true end end
	check(found, view .. " offers the Forever Ruleset column")
end
BFL.IsForever = false
layout = tableView:NormalizeLayout("friends", layout)
equal(layout.columns[1].id, "realm", "Retail profile import restores the Realm column")
check(tableView:Context("friends", friend).realm == "", "Retail does not expose an internal Forever realm identifier as a realm label")
friend.gameAccountInfo.wowProjectID, friend.gameAccountInfo.realmDisplayName = 1, "Home Realm"
equal(tableView:Context("friends", friend).realm, "Home Realm", "Realm uses the established native display-location resolver")
local review = read("BetterFriendlist_Settings/Modules/LegacySettingsReview.lua")
local start = assert(review:find("local function IsRouteVisible", 1, true))
local finish = assert(review:find("local function Text", start, true))
local visible = assert(load("local BFL = ...;\n" .. review:sub(start, finish - 1) .. "\nreturn IsRouteVisible", "@settings availability", "t", env))(BFL)
check(visible("table"), "Table category is visible when Table is active")
BFL.modules.FriendsUI.IsTableActive = function() return false end
check(not visible("table") and visible("friendTabs"), "Modern hides only the Table category")
io.write("[OK] Modern Table presentation: " .. assertions .. " production checks\n")
]=]
assert(load(fixture:sub(1, boundary - 1) .. body, "@Table Modern smoke"))()
