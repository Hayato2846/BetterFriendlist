-- Lua 5.4: lua tools/BFL-TitleFriendTooltipSmoke.lua <repo> <WoW UI source> [forever]
-- Runs the full production friend tooltip and Blizzard's real line measurements.
-- FontStrings/C APIs are mocked; final rendering still needs in-game QA.
local repo = assert(arg[1], "repository root is required")
local AddOns = dofile(repo .. "/tools/BFL-SmokeAddOns.lua")
local addons = AddOns(assert(arg[2], "WoW UI source root is required"))
local function read(root, path)
	local file = assert(io.open(root .. "/" .. path, "rb"))
	local text = file:read("*a")
	file:close()
	return text
end
local count = 0
local function check(value, message) count = count + 1; assert(value, message) end
local function equal(actual, expected, message)
	check(actual == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function widget(width)
	local object = { points = {}, width = width or 176, text = "", shown = false }
	function object:SetPoint(...)
		local point = { ... }
		for index, previous in ipairs(self.points) do
			if previous[1] == point[1] then self.points[index] = point; return end
		end
		self.points[#self.points + 1] = point
	end
	function object:GetPoint(index) return table.unpack(self.points[index or 1]) end
	function object:GetNumPoints() return #self.points end
	function object:ClearAllPoints() self.points = {} end
	function object:SetText(value) self.text = value or "" end
	function object:SetTextColor(...) self.color = { ... } end
	function object:GetHeight() return self.height or 14 end
	function object:GetWidth() return self.width end
	function object:GetStringWidth() return #self.text * 4 end
	function object:SetHeight(value) self.height = value end
	function object:SetWidth(value) self.width = value end
	function object:SetSize(w, h) self.width, self.height = w, h end
	function object:SetScale(value) self.scale = value end
	function object:SetTexture(value) self.texture = value; return true end
	function object:SetColorTexture(...) self.color = { ... } end
	function object:SetVertexColor(...) self.color = { ... } end
	function object:SetTexCoord() end
	function object:SetDesaturated(value) self.desaturated = value end
	function object:SetFont(path, size, flags) self.font = { path, size, flags } end
	function object:CreateTexture() return widget() end
	function object:SetShown(value) if value then self:Show() else self:Hide() end end
	function object:Show() self.shown = true end
	function object:Hide()
		self.shown = false
		if self.onHide then self.onHide(self) end
	end
	function object:HookScript(event, callback) if event == "OnHide" then self.onHide = callback end end
	function object:IsShown() return self.shown end
	function object:SetParent(value) self.parent = value end
	function object:EnableMouse() end
	function object:SetJustifyH() end
	function object:SetJustifyV() end
	function object:SetFontObject() end
	function object:SetWordWrap() end
	function object:SetNonSpaceWrap() end
	function object:CreateFontString() return widget() end
	return object
end
local BFL = { modules = {}, L = { FRIEND_TYPE_WOW = "WoW friend", FRIEND_TYPE_BATTLETAG = "BattleTag friend",
	FRIEND_TYPE_REAL_ID = "Real ID friend" }, IsClassic = false, HasSecretValues = true }
function BFL:GetModule(name) return self.modules[name] end
function BFL:RegisterModule(name, module) self.modules[name] = module; return module end
local secret = setmetatable({}, { __index = function() error("Secret metadata must not be inspected") end })
function BFL:IsSecret(value) return value == secret end
function BFL:GetSafeAccountName(account, tag) return self:IsSecret(account) and tag or account or tag or "Unknown" end
local env = setmetatable({ BFL = BFL, UIParent = widget(), CreateFrame = function() return widget() end,
	SlashCmdList = {}, StaticPopupDialogs = {},
	unpack = table.unpack, max = math.max, UNKNOWN = "Unknown", UnitFactionGroup = function() return "Alliance" end,
	Enum = { BattleNetFriendLevel = { BattleTag = 1, RealID = 2, Title = 3 } },
	BNET_CLIENT_WOW = "WoW", BNET_CLIENT_APP = "App", BNET_CLIENT_CLNT = "CLNT",
	WOW_PROJECT_ID = 18, WOW_PROJECT_CLASSIC = 2, FRIENDS_BUTTON_TYPE_BNET = 1, FRIENDS_BUTTON_TYPE_WOW = 2,
	PLAYER_DIFFICULTY1 = "Normal", PLAYER_DIFFICULTY2 = "Heroic", PLAYER_DIFFICULTY6 = "Mythic",
	DUNGEON_SCORE = "Mythic+ Rating", LFG_LIST_BEST_RUN = "Best Run", RAID = "Raid",
	FRIENDS_TOOLTIP_MAX_WIDTH = 200, FRIENDS_TOOLTIP_MARGIN_WIDTH = 24, FRIENDS_TOOLTIP_MAX_GAME_ACCOUNTS = 4,
	FRIENDS_TOOLTIP_WOW_TOON_TEMPLATE = "%s · %d %s %s", FRIENDS_LEVEL_TEMPLATE = "Level %d %s",
	BNET_FRIEND_TOOLTIP_ZONE_AND_REALM = "Zone: %s\nRealm: %s", BNET_FRIEND_TOOLTIP_ZONE_AND_REGION = "Zone: %s\nRegion: %s",
	FRIENDS_LIST_OFFLINE = "Offline", CANNOT_COOPERATE_LABEL = "*", FRIENDS_TOOLTIP_TOO_MANY_CHARACTERS = "+%d characters",
	FRIENDS_BNET_NAME_COLOR = { r = 0.51, g = 0.77, b = 1 }, FRIENDS_GRAY_COLOR = { r = 0.5, g = 0.5, b = 0.5 },
	RAID_CLASS_COLORS = { ROGUE = { r = 1, g = 245/255, b = 105/255, colorStr = "fffff569" } }, BetterFriendlistDB = { colorClassNames = true },
	BFL_Tooltip = widget(),
}, { __index = _G })
env._G = env
env.FriendsTooltip = widget(200)
-- Both families can be present in one export. Use the loaded XML/Lua pair,
-- never a Camelot template as a substitute for missing Retail widgets.
local family = arg[3] == "forever" and "Camelot" or "Mainline"
local base = "Blizzard_FriendsFrame/" .. family .. "/FriendsFrame"
local frameFile = io.open(addons .. "/" .. base .. ".xml", "rb")
if frameFile then frameFile:close() else base = "Blizzard_UIPanels_Game/Classic/FriendsFrame" end
local template = assert(read(addons, base .. ".xml"):match('<Frame name="FriendsTooltip".-</Frame>'), "FriendsTooltip XML required")
for name in template:gmatch('name="%$parent([%w_]+)"') do
	local line = widget(name:match("GameAccount%d+Info") and 168 or 176)
	env["FriendsTooltip" .. name] = line
	line:SetPoint("TOPLEFT", env.FriendsTooltip, "TOPLEFT", 12, -12)
end
for index = 1, env.FRIENDS_TOOLTIP_MAX_GAME_ACCOUNTS do
	local name, info = env["FriendsTooltipGameAccount" .. index .. "Name"], env["FriendsTooltipGameAccount" .. index .. "Info"]
	name:ClearAllPoints()
	info:ClearAllPoints()
	name:SetPoint("LEFT", env.FriendsTooltip, "LEFT", 12, 0)
	name:SetPoint("TOP", env.FriendsTooltipHeader, "BOTTOM", 0, -4)
	info:SetPoint("LEFT", env.FriendsTooltip, "LEFT", 20, 0)
	info:SetPoint("TOP", name, "BOTTOM", 0, -4)
end
local function execute(text, label)
	return assert(load(text, "@" .. label, "t", env))("BetterFriendlist", BFL)
end
execute(read(repo, "Utils/ClassicCompat.lua"), "Utils/ClassicCompat.lua")
execute(read(repo, "Data/ClassColors.lua"), "Data/ClassColors.lua")
execute(read(repo, "BetterFriendlist_Interactions/Data/FriendTooltipProfiles.lua"), "BetterFriendlist_Interactions/Data/FriendTooltipProfiles.lua")
execute(read(repo, "Utils/ClassUtils.lua"), "Utils/ClassUtils.lua")
local nativePath = base .. ".lua"
local nativeSource = read(addons, nativePath)
local start = assert(nativeSource:find("function FriendsFrameTooltip_SetLine(", 1, true))
local finish = assert(nativeSource:find("\nend", start, true)) + #"\nend"
execute(nativeSource:sub(start, finish), nativePath .. " (native line measurement)")
BFL.modules.FriendsList = {
	ResolveBNetFriendIndex = function() return 1 end,
	ResolveWoWFriendIndex = function() return 1 end,
	GetDisplayName = function() return "Masked friend" end,
}
BFL.modules.ContactMemory = { GetTooltipSummaryForFriend = function(_, friend)
	if friend.tags then return { title = "Notes & Tags", tagsText = friend.tags } end
end }
local nativeEnters = 0
env.FriendsListButtonMixin = { OnEnter = function(self)
	nativeEnters = nativeEnters + 1
	env.FriendsTooltip.height, env.FriendsTooltip.maxWidth = 0, 0
	env.FriendsFrameTooltip_SetLine(env.FriendsTooltipHeader, nil, self.friendData.name)
	env.FriendsFrameTooltip_SetLine(env.FriendsTooltipGameAccount1Name, nil, "Level 7 Rogue")
	if self.friendData.notes then
		env.FriendsTooltipNoteIcon:Show()
		env.FriendsFrameTooltip_SetLine(env.FriendsTooltipNoteText, nil, self.friendData.notes)
	end
end }
execute(read(repo, "Modules/Interactions.lua"), "core Tooltip entry points")
local showSafe, proxy = execute(read(repo, "BetterFriendlist_Interactions/Modules/FriendTooltip.lua")
	.. "\nreturn ShowSafeRetailBNetTooltip, proxyButton", "BetterFriendlist_Interactions/Modules/FriendTooltip.lua")
local game = { gameAccountID = 101, isOnline = true, clientProgram = "WoW", wowProjectID = 18,
	characterName = "Raizor Shadowstalke", characterLevel = 7, raceName = "Human", className = "Rogue",
	factionName = "Alliance", realmID = 100, isInCurrentRegion = true, realmName = "Classic Beta PvE 2",
	areaName = "Elwynn Forest", richPresence = "In the world" }
local friend = { type = "bnet", index = 1, bnetAccountID = 42, friendLevel = 3,
	accountName = game.characterName, characterName = game.characterName, connected = true,
	gameAccountInfo = game, totalGameAccounts = 1, note = "ABC", tags = "DPS, Healer, Tank" }
local button = { friendIndex = 1, friendData = friend }
local header, name, info = env.FriendsTooltipHeader, env.FriendsTooltipGameAccount1Name, env.FriendsTooltipGameAccount1Info
local function show() BFL.ShowFriendRowTooltip(button) end
local function nameOccurrences()
	local occurrences = 0
	for _, line in ipairs({ header, name, info }) do
		if line:IsShown() then
			local _, matches = line.text:gsub(game.characterName, "")
			occurrences = occurrences + matches
		end
	end
	return occurrences
end
show()
equal(env.FriendsTooltip.BFLFriendTypeLine.text, "WoW friend", "Title type appears in the addon-owned tooltip line")
equal(nameOccurrences(), 1, "An online Title character appears only once")
check(not header:IsShown(), "The redundant Title account header is hidden")
check(name:IsShown() and name.text:find("|cfffff569Raizor Shadowstalke|r", 1, true), "The retained character uses class color")
check(name.text:find("7 Human Rogue", 1, true), "Level, race and class remain available")
equal(info.text, "Elwynn Forest", "Forever hides the realm when its ruleset is unknown")
equal(env.FriendsTooltipNoteText.text, "ABC", "The friend note remains available")
equal(env.FriendsTooltip.ContactMemoryLines[2].text, "DPS, Healer, Tank", "Friend tags remain available")
local point, relative, relativePoint, x, y = name:GetPoint(1)
equal(point, "TOPLEFT", "The remaining line starts at the header position")
equal(relative, env.FriendsTooltip, "The line no longer depends on a hidden header's height")
equal(x, 12, "Native left padding is retained")
equal(y, -12, "Native top padding is retained")
local titleHeight = env.FriendsTooltip.height
do
	local wasForever = BFL.IsForever
	local function checkPrimaryMarker(expected, message)
		show()
		equal(name.text:find(env.CANNOT_COOPERATE_LABEL, 1, true) ~= nil, expected, message)
	end
	BFL.IsForever = false
	checkPrimaryMarker(false, "A matching Retail faction and realm data need no marker")
	game.factionName = "Horde"
	checkPrimaryMarker(true, "A different faction still receives the primary marker")
	game.factionName, game.realmID, game.hasRealmInfo = "Alliance", nil, true
	BFL.IsForever = true
	checkPrimaryMarker(false, "Forever uses its realm information flag without a numeric realm")
	game.realmID, game.hasRealmInfo = 100, false
	checkPrimaryMarker(true, "A negative Forever realm flag overrides a stale ID")
	game.hasRealmInfo, BFL.IsForever = nil, wasForever
	show()
end
do
	local nativeIcon, nativeText = env.FriendsTooltipBroadcastIcon, env.FriendsTooltipBroadcastText
	local function checkBroadcast(icon, text)
		env.FriendsTooltipBroadcastIcon, env.FriendsTooltipBroadcastText = icon, text
		if icon then icon:Show() end
		if text then text:Show() end
		friend.customMessage, friend.customMessageTime = "Status", 123
		env.FriendsFrame_GetLastOnline = function() return "1 hour" end
		env.BNET_BROADCAST_SENT_TIME = nil
		show()
		local complete = icon ~= nil and text ~= nil
		equal(env.FriendsTooltip.hasBroadcast, complete and true or nil, "Refresh requires both broadcast widgets")
		if icon then equal(icon:IsShown(), complete, "No orphan broadcast icon") end
		if text then
			equal(text:IsShown(), complete, "No orphan broadcast text")
			equal(text.text, complete and "Status" or "", "Missing time format cannot break a status")
		end
		local _, anchor = env.FriendsTooltip.BFLFriendTypeLine:GetPoint(1)
		equal(anchor, complete and text or env.FriendsTooltipNoteText, "Friend type follows the last available line")
		env.BNET_BROADCAST_SENT_TIME = "Sent %s ago"
		proxy:OnEnter()
		if complete then
			check(text.text:find("Sent 1 hour ago", 1, true), "Native timestamp is retained when supported")
		else
			equal(env.FriendsTooltip.height, titleHeight, "No broadcast gap on refresh")
		end
		friend.customMessage, friend.customMessageTime = nil, nil
		show()
		equal(env.FriendsTooltip.hasBroadcast, nil, "A new row clears the broadcast refresh flag")
		equal(env.FriendsTooltip.height, titleHeight, "A new row restores the original height")
		if icon then check(not icon:IsShown(), "A new row hides the broadcast icon") end
		if text then check(not text:IsShown() and text.text == "", "A new row clears the broadcast text") end
	end
	checkBroadcast(nativeIcon, nativeText)
	checkBroadcast(widget(), widget())
	checkBroadcast(nil, nil)
	checkBroadcast(widget(), nil)
	checkBroadcast(nil, widget())
	env.FriendsTooltipBroadcastIcon, env.FriendsTooltipBroadcastText = nativeIcon, nativeText
	env.BNET_BROADCAST_SENT_TIME, env.FriendsFrame_GetLastOnline = nil, nil
end
for _ = 1, 5 do
	proxy:OnEnter()
	equal(nameOccurrences(), 1, "Broadcast refresh cannot restore the redundant header")
	equal(env.FriendsTooltip.height, titleHeight, "Repeated refresh does not accumulate tooltip height")
end
for _, account in ipairs({ "|Kq42|k", secret }) do
	friend.accountName = account
	show()
	equal(nameOccurrences(), 1, "Title character display does not depend on account labels")
	check(not header:IsShown(), "Encoded/restricted account labels do not create a header")
end
friend.accountName, friend.titleCustomName = game.characterName, "Raid buddy"
show()
equal(nameOccurrences(), 1, "The requested Title tooltip keeps just the character, even with a custom alias")
friend.titleCustomName = nil
do
	local forever, hasSecrets = BFL.IsForever, BFL.HasSecretValues
	BFL.IsForever, BFL.HasSecretValues = true, false
	friend.accountName = "Original Character"
	env.BetterFriendlistDB.showTitleFriendAccountName = true
	show()
	equal(header.text, "Original Character", "The native Title tooltip shows the opted-in account header")
	check(header:IsShown() and name:IsShown() and nameOccurrences() == 1, "The active character has a separate line under the account")
	proxy:OnEnter()
	equal(header.text, "Original Character", "The native Forever proxy keeps the opted-in header on refresh")
	friend.accountName = secret
	show()
	check(not header:IsShown() and nameOccurrences() == 1, "A secret account name leaves the native tooltip compact")
	env.BetterFriendlistDB.showTitleFriendAccountName = false
	friend.accountName = game.characterName
	BFL.IsForever, BFL.HasSecretValues = forever, hasSecrets
	show()
end
env.BetterFriendlistDB.colorClassNames = false
show()
check(not name.text:find("|c", 1, true), "Disabled class coloring remains disabled")
equal(nameOccurrences(), 1, "Disabling colors does not reintroduce duplicate names")
env.BetterFriendlistDB.colorClassNames = true
game.className = secret
show()
check(not name.text:find("|c", 1, true), "Restricted class metadata does not invent a color")
game.className = "Rogue"
game.areaName = nil
show()
equal(nameOccurrences(), 1, "Rich-presence Title tooltips also omit the account header")
equal(name.text, "|cfffff569Raizor Shadowstalke|r", "Rich-presence names retain class color")
equal(info.text, "In the world", "Rich presence remains available")
game.areaName = "Elwynn Forest"
friend.connected, game.isOnline = false, false
show()
check(header:IsShown() and not name:IsShown(), "Offline Title tooltips show only their account fallback")
equal(header.text, game.characterName, "Offline Title names remain available")
equal(header.color[1], 0.5, "Offline Title names stay gray")
check(not header.text:find("|c", 1, true), "Offline names do not retain online class markup")
equal(env.FriendsTooltipLastOnline.text, "Offline", "Offline status remains available")
friend.connected, game.isOnline = true, true
show()
equal(nameOccurrences(), 1, "Reconnecting restores one class-colored Title name")
friend.gameAccountInfo = nil
show()
check(header:IsShown() and not name:IsShown(), "Missing game data keeps a usable header fallback")
friend.gameAccountInfo = game
do
	local other = {
		gameAccountID = 102, characterName = "Nightwhisper", characterLevel = 20, raceName = "Human", className = "Rogue",
		clientProgram = "WoW", wowProjectID = 18, isOnline = true, areaName = "Stormwind", realmName = "Home", factionName = "Alliance",
	}
	env.GetRealmName = function() return "Home" end
	env.UnitFactionGroup = function() return "Alliance" end
	friend.totalGameAccounts, friend.gameAccounts = 2, { game, other }
	show()
	local primaryText = name.text
	local otherLine = env.FriendsTooltipGameAccount2Name
	local function checkMarker(expected, message)
		show()
		check(env.FriendsTooltipOtherGameAccounts:IsShown() and otherLine:IsShown(), "Other Game Accounts renders the secondary character")
		local suffix = expected and env.CANNOT_COOPERATE_LABEL or ""
		equal(otherLine.text, "|cfffff569Nightwhisper|r" .. suffix .. " · 20 Human Rogue", message)
	end

	checkMarker(false, "Readable matching realm and faction need no marker without the new API")
	game.hasFocus = true
	friend.gameAccountInfo, friend.originalGameAccountInfo, friend.hasPreferredAccountOverride = other, game, true
	show()
	check(name.text:find(other.characterName, 1, true), "The preferred login remains the primary character")
	check(otherLine:IsShown() and otherLine.text:find(game.characterName, 1, true),
		"The active Battle.net focus stays visible under Other Game Accounts after switching")
	game.hasFocus = nil
	friend.gameAccountInfo, friend.originalGameAccountInfo, friend.hasPreferredAccountOverride = game, nil, nil
	other.realmName = "Other realm"
	checkMarker(true, "Older client adds the native label after the name for a different realm")
	other.realmName, other.factionName = "Home", "Horde"
	checkMarker(true, "Older client marks a different faction on the same realm")
	other.factionName = "Alliance"

	local function setRealmResult(result)
		env.C_BattleNet = {
			IsGameAccountOnSameRealm = function(id)
				equal(id, other.gameAccountID, "The new API receives the secondary game-account ID")
				return result
			end,
		}
	end
	setRealmResult(false)
	checkMarker(true, "The new API detects a different realm despite matching display names")
	other.realmName = "Other realm"
	setRealmResult(true)
	checkMarker(false, "The new API recognizes a shared realm despite different display names")
	other.factionName = "Horde"
	checkMarker(true, "A different faction still gets the marker with a matching native realm")
	other.realmName, other.factionName = nil, secret
	setRealmResult(secret)
	checkMarker(false, "Unavailable realm and faction data do not claim a mismatch")
	env.C_BattleNet.IsGameAccountOnSameRealm = function() error("Native query unavailable") end
	other.realmName, other.factionName = "Other realm", "Alliance"
	checkMarker(true, "Readable realm names remain usable if the native query fails")
	equal(name.text, primaryText, "Realm checks only change the secondary account line")
	friend.totalGameAccounts, friend.gameAccounts = 1, nil
	env.C_BattleNet, env.GetRealmName, env.UnitFactionGroup = nil, nil, nil
end

for _, level in ipairs({ 1, 2 }) do
	friend.friendLevel = level
	show()
	check(header:IsShown() and name:IsShown(), "BattleTag and Real ID keep both native lines")
	equal(nameOccurrences(), 2, "Non-Title friends are not deduplicated merely because the labels match")
	equal(header.color[3], 1, "Ordinary online account headers retain Battle.net blue")
	point, relative = name:GetPoint(1)
	equal(point, "LEFT", "The original character-line anchors are restored")
	local topPoint, topRelative, bottomPoint, _, gap = name:GetPoint(2)
	equal(topPoint, "TOP", "The native vertical anchor is restored")
	equal(topRelative, header, "Normal character details sit below the header")
	equal(gap, -4, "The native header gap is restored")
	equal(env.FriendsTooltip.height, titleHeight + header:GetHeight(), "The Title tooltip has no blank header space")
end
friend.friendLevel = 3
show()
button.friendData = { type = "wow", index = 1, name = "Other rogue", connected = true }
show()
equal(nativeEnters, 1, "WoW friends still use the native tooltip path")
equal(name:GetPoint(1), "LEFT", "A following native tooltip does not inherit the Title layout")
equal(header.text, "Other rogue", "A following native tooltip keeps its header")
do
	local friends = BFL.modules.FriendsList
	local resolve = friends.ResolveWoWFriendIndex
	friends.ResolveWoWFriendIndex = function() return nil end
	show()
	equal(nativeEnters, 1, "A removed character cannot open the next occupant's tooltip")
	friends.ResolveWoWFriendIndex = function() return 2 end
	show()
	equal(proxy.id, 2, "A character who moved retains the correct tooltip")
	friends.ResolveWoWFriendIndex = resolve
end
do
	button.friendData.notes = "Private character note"
	BFL.StreamerMode = { IsActive = function() return true end }
	show()
	check(not env.FriendsTooltipNoteText:IsShown() and not env.FriendsTooltipNoteIcon:IsShown(),
		"Streamer Mode removes character notes from the native tooltip")
	proxy:OnEnter()
	check(not env.FriendsTooltipNoteText:IsShown(), "A native refresh cannot restore a hidden note")
	BFL.StreamerMode = nil
	show()
	equal(env.FriendsTooltipNoteText.text, button.friendData.notes, "Character notes return with privacy disabled")
end
button.friendData = friend
show()
check(not header:IsShown(), "Returning to a Title friend restores the compact layout")
BFL.HideFriendRowTooltip(button)
equal(name:GetPoint(1), "LEFT", "Leaving restores anchors for tooltips opened outside BFL")
check(not env.FriendsTooltip:IsShown(), "Leaving still hides the friend tooltip")
check(not env.FriendsTooltip.BFLFriendTypeLine:IsShown(), "Leaving clears the addon-owned friend type")
check(not env.FriendsTooltip.ContactMemoryLines[1]:IsShown(), "Leaving clears addon-owned contact memory")
env.FriendsTooltip:Show()
check(not env.FriendsTooltip.BFLFriendTypeLine:IsShown(), "A foreign native hover cannot resurrect the previous friend type")
show()
env.FriendsTooltip:Hide()
check(not env.FriendsTooltip.BFLFriendTypeLine:IsShown(), "Parent hide also clears additions without an OnLeave event")
env.Enum.BattleNetFriendLevel = nil
show()
check(header:IsShown() and name:IsShown(), "Clients without Title friend capability retain ordinary BNet behavior")
-- Exercise the actual KnownCharacters model through the complete production
-- tooltip renderer and Blizzard's native line-measurement helper.
env.GetCurrentRegion = function() return 3 end
BFL.L.KC_TITLE, BFL.L.KC_MANUAL, BFL.L.KC_MORE = "Known characters", "%s (manual)", "%d more known characters"
execute(read(repo, "Utils/FriendNotes.lua"), "FriendNotes")
local known = execute(read(repo, "Modules/KnownCharacters.lua"), "KnownCharacters")
known:SetSetting("enabled", true)
known:SetSetting("maxTooltipCharacters", 2)
friend.battleTag = "Ada#1234"
for _, fullName in ipairs({ "One-Home", "Two-Home", "Three-Home", "Four-Home" }) do check(known:AddManual(friend, fullName), "Tooltip fixture links a manual character") end
show()
local knownLines = env.FriendsTooltip.KnownCharacterLines
equal(#knownLines, 4, "Native tooltip has a title, two characters and a remainder count")
equal(knownLines[1].text, BFL.L.KC_TITLE, "Known characters has its own localized section")
check(knownLines[4].text:find("2", 1, true), "The remainder reports known characters, not a complete alt total")
local knownHeight = env.FriendsTooltip.height
for _ = 1, 3 do show(); equal(env.FriendsTooltip.height, knownHeight, "Repeated known-character refresh never accumulates height") end
BFL.HideFriendRowTooltip(button)
for _, line in ipairs(knownLines) do check(not line:IsShown() and line.text == "", "Tooltip leave scrubs every addon-owned known-character line") end
show()
BFL.StreamerMode = { IsActive = function() return true end }
known:HideSurfaces()
for _, line in ipairs(knownLines) do check(not line:IsShown(), "Streamer privacy cleanup immediately hides known-character lines") end
show()
for _, line in ipairs(knownLines) do check(not line:IsShown(), "Streamer refresh cannot repopulate known-character lines") end
BFL.StreamerMode = nil
known:ClearContact(friend)
show()
for _, line in ipairs(knownLines) do check(not line:IsShown(), "Deleted character links cannot reappear in recycled tooltips") end
local modern = env.BFL_Tooltip
env.UIParent:SetHeight(900)
env.HIGHLIGHT_FONT_COLOR = { r = 1, g = 1, b = 1 }
env.NORMAL_FONT_COLOR = { r = 1, g = .82, b = 0 }
BFL.L.CONTACT_MEMORY_TOOLTIP_TITLE = "Notes & Tags"
BFL.L.FRIEND_TOOLTIP_OTHER_ACCOUNTS = "Other active accounts"
BFL.L.FRIEND_TOOLTIP_BROADCAST = "Status message"
BFL.L.LEVEL_FORMAT = "Lvl %d"
BFL.L.BNET_GAME_FEN, BFL.L.UNKNOWN_GAME = "Diablo IV", "Unknown Game"
function modern:SetOwner(owner) self.owner, self.lines = owner, {} end
function modern:GetOwner() return self.owner end
function modern:NumLines() return #self.lines end
function modern:AddLine(text, r, g, b)
	self.lines[#self.lines + 1] = { text = text, color = { r, g, b } }
end
function modern:AddDoubleLine(left, right, lr, lg, lb, rr, rg, rb)
	self.lines[#self.lines + 1] = { text = left, right = right, color = { lr, lg, lb }, rightColor = { rr, rg, rb } }
end
local function modernText()
	local lines = {}
	for index, line in ipairs(modern.lines) do lines[index] = line.text end
	return table.concat(lines, "\n")
end
local style, optIn = "modern", false
BFL.modules.FriendsUI = { IsModernActive = function() return style ~= "legacy" end }
BFL.modules.DB = { Get = function(_, key, default) if key == "useLegacyFriendTooltip" then return optIn end return default end }
BFL.modules.ClassIconPacks = { GetMarkup = function(_, file) return file == "ROGUE" and "|Ttestpack:15|t" or nil end }
friend.gameAccounts = { game, { gameAccountID = 202, isOnline = true, clientProgram = "Fen", richPresence = "In town" }, secret }
friend.customMessage = "Running keys"
friend.accountName = "Shared tag"
friend.note = "Raid note"
known:AddManual(friend, "Known-Home")
BFL.L.KC_OBSERVED = "%s (last observed %s)"
env.date = function() return "11/25/26" end
check(known:Put(known:FindOwner(friend), "Known-Home", "observed", 1795564800, { className = "Rogue" }),
	"Tooltip fixture enriches a saved character with an observation")
show()
local content = modernText()
local observedLine
for _, line in ipairs(modern.lines) do
	if line.text:find("last observed", 1, true) then observedLine = line; break end
end
equal(observedLine and observedLine.text, "|Ttestpack:15|t |cfffff569Known-Home|r (manual) (last observed 11/25/26)",
	"Known character class color is confined to the name")
equal(observedLine and observedLine.color[1], .69, "Observation text uses the muted tooltip color")
check(modern:IsShown() and modern:GetOwner() == button and not env.FriendsTooltip:IsShown(),
	"Modern uses the addon-owned tooltip by default")
check(content:find("|Ttestpack:15|t", 1, true) and content:find("Lvl 7", 1, true),
	"class icon packs and character details are used in Modern")
check(content:find("Raid note", 1, true) and content:find("DPS, Healer, Tank", 1, true)
	and content:find("Running keys", 1, true) and content:find("Diablo IV\nIn town", 1, true)
	and content:find("Known-Home", 1, true), "Modern includes contact details, other active accounts and known characters")
local forever, friendLevel, friendLevels = BFL.IsForever, friend.friendLevel, env.Enum.BattleNetFriendLevel
env.Enum.BattleNetFriendLevel = { BattleTag = 1, RealID = 2, Title = 3 }
BFL.IsForever, friend.friendLevel = true, env.Enum.BattleNetFriendLevel.Title
env.BetterFriendlistDB.showTitleFriendAccountName = true
friend.accountName = "Original Character"
show()
equal(modern.lines[1].text, "Original Character", "Modern shows the opted-in account name in the header")
check(modernText():find(game.characterName, 1, true), "Modern still shows the separately active character")
env.BetterFriendlistDB.showTitleFriendAccountName = false
show()
check(modern.lines[1].text:find(game.characterName, 1, true), "Turning off the option restores Modern's compact character header")
env.BetterFriendlistDB.showTitleFriendAccountName = true
BFL.StreamerMode = { IsActive = function() return true end }
friend.accountName, friend.name = "Private Real ID", "Private Real ID"
show()
equal(modern.lines[1].text, "Masked friend", "Modern tooltip honors the Streamer Mode name")
content = modernText()
check(content:find(game.characterName, 1, true) and content:find("Lvl 7", 1, true)
	and content:find("Elwynn Forest", 1, true) and content:find("Diablo IV", 1, true),
	"Streamer Mode keeps the current character, game details, and other active accounts")
check(not content:find("Raid note", 1, true) and not content:find("Known-Home", 1, true)
	and not content:find("Running keys", 1, true) and not content:find("Private Real ID", 1, true)
	and not content:find("In town", 1, true),
	"Streamer Mode hides the account name and private contact data")
local activeCharacterName = game.characterName
game.characterName, friend.characterName = nil, nil
show()
check(not modernText():find("Private Real ID", 1, true), "A missing character cannot fall back to the Real ID name")
game.characterName, friend.characterName = activeCharacterName, activeCharacterName
friend.accountName, friend.name = "Shared tag", nil
BFL.StreamerMode = nil
env.BetterFriendlistDB.showTitleFriendAccountName = nil
BFL.IsForever, friend.friendLevel = forever, friendLevel
env.Enum.BattleNetFriendLevel = friendLevels

do
	local file = io.open(addons .. "/Blizzard_SharedXML/SharedTooltipTemplates.lua", "rb")
	local source = file and file:read("*a")
	if file then file:close() end
	if source and source:find("function GameTooltip_InsertFrame(", 1, true) then
		local function NativeFunction(name)
			local start = assert(source:find("function " .. name .. "(", 1, true))
			local boundary = assert(source:find("\nend", start, true))
			execute(source:sub(start, boundary + 3), name)
		end
		NativeFunction("SharedTooltip_ClearInsertedFrames")
		NativeFunction("GameTooltip_AddBlankLinesToTooltip")
		NativeFunction("GameTooltip_InsertFrame")
		env.Round = function(number) return math.floor(number + .5) end
		env.tinsert = table.insert
		env.STANDARD_TEXT_FONT = "test-font"
		function modern:GetMinimumWidth() return self.minimumWidth or 0 end
		function modern:SetMinimumWidth(value) self.minimumWidth = value end
		function modern:GetCustomLineSpacing() return 2 end
		function modern:GetLeftLine(index)
			return self.lines[index] and { GetLineHeight = function() return 12 end }
		end
		function modern:SetOwner(owner)
			env.SharedTooltip_ClearInsertedFrames(self)
			self.owner, self.lines = owner, {}
		end

		local chipProfile = { chipLabel = "Tank custom", iconType = "texture", iconValue = 134400,
			color = { r = .3, g = .4, b = .5, a = .7 }, textColor = { r = .8, g = .7, b = .6, a = 1 },
			iconColor = { r = .2, g = .5, b = .9, a = 1 } }
		local iconOnlyProfile = { chipLabel = "", iconType = "texture", iconValue = 134401 }
		local tagList = {
			{ name = "Tank", chipProfile = chipProfile },
			{ name = "Healer", chipProfile = iconOnlyProfile },
			{ name = "Old hidden alias", legacy = true, chipProfile = chipProfile },
			{ name = "DPS", chipProfile = {} },
		}
		local chipsEnabled = true
		local settings = { maxTooltipChips = 2, chipsPerLine = 1, chipFontSize = 14, chipIconSize = 18 }
		BFL.modules.FriendTags = {
			GetTagsForFriend = function(_, _, surface)
				equal(surface, "tooltip", "Modern chips use the tooltip-specific tag visibility")
				return chipsEnabled and tagList or {}
			end,
			GetSetting = function(_, key, default) return settings[key] or default end,
			GetSettings = function() return settings end,
			GetChipLabel = function(_, tag)
				local label = tag.chipProfile.chipLabel
				return label == nil and tag.name or label
			end,
		}
		execute(read(repo, "Modules/TagChips.lua"), "TagChips")
		show()
		local holder = modern.bflFriendTagContainer
		check(holder and holder:IsShown() and #modern.insertedFrames == 1, "The native tooltip embeds one reusable chip holder")
		local label, iconOnly, overflow = table.unpack(holder.tagChips)
		equal(label.label.text, "Tank custom", "Tooltip uses the edited chip label")
		equal(label.icon.texture, 134400, "The assigned tag texture is shown")
		equal(label.icon.width, 18, "Tooltip preserves the configured icon size")
		equal(label.icon.color[1], .2, "Tooltip preserves the configured icon tint")
		equal(label.label.font[2], 14, "Tooltip preserves the configured font size")
		equal(label.label.color[1], .8, "Tooltip preserves the configured text color")
		equal(label.pillBackground.middle.color[4], .7, "Tooltip preserves the configured background opacity")
		check(iconOnly.icon:IsShown() and not iconOnly.label:IsShown() and iconOnly.bareIcon,
			"Icon-only tags keep their bare-icon appearance")
		equal(overflow.label.text, "+1", "The tooltip chip limit excludes legacy aliases")
		check(holder.height > label.height and not modernText():find("DPS, Healer, Tank", 1, true),
			"Chips wrap onto new rows and replace the old plain text")
		chipsEnabled = false
		show()
		check(not holder:IsShown(), "A following tooltip with hidden tags clears the old chip holder")
		chipsEnabled = true
		style = "table"
		show()
		equal(modern.bflFriendTagContainer, holder, "Table reuses the same chip holder")
		check(holder:IsShown(), "Table shows chips with the new tooltip")
		BFL.StreamerMode = { IsActive = function() return true end }
		show()
		check(holder:IsShown(), "Streamer Mode preserves tooltip chips permitted by the Friend Tags settings")
		chipsEnabled = false
		show()
		check(not holder:IsShown(), "Privacy settings can still hide tooltip chips")
		chipsEnabled = true
		BFL.StreamerMode = nil
		for index = 1, 20 do tagList[index] = { name = "Long tag " .. index, chipProfile = {} } end
		settings.maxTooltipChips, settings.chipFontSize, settings.chipIconSize = 20, 24, 24
		BFL.FriendTagsDefinitionVersion = (BFL.FriendTagsDefinitionVersion or 0) + 1
		show()
		check(holder.height <= 300, "Large chips keep room for other tooltip details")
		equal(holder.tagChips[9].label.text, "+12", "The height limit reports the number of hidden tags")
		BFL.modules.FriendTags, BFL.modules.TagChips = nil, nil
		style = "modern"
	end
end

BFL.L.STATUS_IN_APP, BFL.L.STATUS_MOBILE = "In App", "Mobile"
local function CheckModernStatusColor(client, status, color)
	friend.gameAccountInfo = { clientProgram = client, richPresence = status }
	show()
	for _, line in ipairs(modern.lines) do
		if line.text == status then
			check(line.color[1] == color.r and line.color[2] == color.g and line.color[3] == color.b,
				client .. " has the correct tooltip text color")
			return
		end
	end
	check(false, client .. " status is visible")
end
CheckModernStatusColor("App", BFL.L.STATUS_IN_APP, env.HIGHLIGHT_FONT_COLOR)
CheckModernStatusColor("CLNT", BFL.L.STATUS_IN_APP, env.HIGHLIGHT_FONT_COLOR)
CheckModernStatusColor("BSAp", BFL.L.STATUS_MOBILE, env.HIGHLIGHT_FONT_COLOR)
CheckModernStatusColor("Fen", "Diablo IV", env.NORMAL_FONT_COLOR)
do
	local previousAccounts, previousLevel = friend.gameAccounts, friend.friendLevel
	local account = { gameAccountID = 203, clientProgram = "Fen", isOnline = true, richPresence = "In town" }
	friend.gameAccounts, friend.friendLevel, friend.gameAccountInfo = nil, 1, account
	local function checkPresence(expected, message)
		optIn = false
		show()
		local text = modernText()
		check(text:find(expected, 1, true) and not text:find("Diablo IV\nDiablo IV", 1, true)
			and not text:find("NEWPRODUCT", 1, true), "Modern: " .. message)
		if expected == "Diablo IV" then check(not text:find("In town", 1, true), "Modern suppresses private activity") end
		optIn = true
		show()
		equal(info.text, expected, "Native: " .. message)
	end
	checkPresence("Diablo IV\nIn town", "localized product and distinct activity")
	account.richPresence = "Diablo IV"
	checkPresence("Diablo IV", "identical activity appears only once")
	account.richPresence = secret
	checkPresence("Diablo IV", "restricted activity leaves the title readable")
	account.richPresence = "In town"
	BFL.StreamerMode = { IsActive = function() return false end, ShouldMaskFriend = function(_, level) return level == 1 end }
	checkPresence("Diablo IV", "masked account leaves the title readable")
	BFL.StreamerMode = nil
	checkPresence("Diablo IV\nIn town", "visible activity recovers after masking")
	account.isOnline = false
	show()
	check(not info:IsShown(), "A stale game account leaves no current game details on the native tooltip")
	optIn = false
	show()
	check(not modernText():find("In town", 1, true) and not modernText():find("Diablo IV", 1, true),
		"An offline login has no current game or activity")
	account.isOnline = secret
	show()
	check(not modernText():find("Diablo IV", 1, true), "The modern tooltip skips restricted online status")
	optIn = true
	show()
	check(not info:IsShown(), "The native tooltip skips restricted online status")
	account.isOnline = true
	account.clientProgram, account.richPresence, account.characterName = "NEWPRODUCT", "NEWPRODUCT", "NEWPRODUCT"
	checkPresence(BFL.L.UNKNOWN_GAME, "unknown products never expose their identifier")
	check(not name:IsShown() or not (name.text or ""):find("NEWPRODUCT", 1, true), "A client ID is not a character name")
	local previousCount = friend.totalGameAccounts
	friend.gameAccountInfo, friend.totalGameAccounts, friend.gameAccounts = game, 3, previousAccounts
	show()
	equal(env.FriendsTooltipGameAccount2Info.text, "Diablo IV\nIn town",
		"The native tooltip skips restricted records and keeps a secondary login's activity")
	BFL.StreamerMode = { IsActive = function() return true end }
	show()
	equal(env.FriendsTooltipGameAccount2Info.text, "Diablo IV", "Streamer Mode also covers secondary native logins")
	BFL.StreamerMode, friend.totalGameAccounts = nil, previousCount
	friend.gameAccounts, friend.friendLevel, optIn = previousAccounts, previousLevel, false
end
friend.gameAccountInfo = game
style, optIn = "table", true
check(not BFL:UsesModernFriendTooltip(), "Table can opt in to the previous tooltip")
optIn = false
check(BFL:UsesModernFriendTooltip(), "Table defaults to the new tooltip")
style = "legacy"
check(not BFL:CanUseModernFriendTooltip() and not BFL:UsesModernFriendTooltip(), "Legacy is always on the previous tooltip")

local function findModernLine(label)
	for _, line in ipairs(modern.lines) do
		if line.text == label then return line end
	end
end

do
	local previousAccounts = friend.gameAccounts
	local previousStyle, previousProject, previousForever = style, env.WOW_PROJECT_ID, BFL.IsForever
	local previousMainline, previousRace = BFL.IsMainline, game.raceName
	local windshaper = {
		gameAccountID = 303, isOnline = true, clientProgram = "WoW", subIcon = "WoWF",
		characterName = "Windshaper Friend", characterLevel = 60, className = "Shaman", factionName = "Horde",
		raceName = "TBD NPC Race 2", richPresence = "Forever · PvP · Maraudon",
	}
	BFL.L.FRIEND_TOOLTIP_RACE_HIGH_ORDER_SKYBORNE = "Himmelsgeborener des Hohen Ordens"
	BFL.L.FRIEND_TOOLTIP_RACE_WINDSHAPER_SKYBORNE = "Himmelsgeborener der Windformer"
	BFL.IsMainline, BFL.IsForever, env.WOW_PROJECT_ID = true, false, 1
	game.raceName = "TBD NPC Race 1"
	friend.gameAccounts = { game, windshaper }
	for _, view in ipairs({ "modern", "table" }) do
		style = view
		show()
		check(findModernLine("Lvl 7 · Rogue · Himmelsgeborener des Hohen Ordens · Alliance"),
			view .. " shows the localized High Order race for the primary Forever account")
		check(findModernLine("Lvl 60 · Shaman · Himmelsgeborener der Windformer · Horde"),
			view .. " shows the localized Windshaper race for another active Forever account")
		check(not modernText():find("TBD NPC Race", 1, true), view .. " omits the Retail placeholders")
	end

	optIn = true
	local previousCount = friend.totalGameAccounts
	friend.totalGameAccounts = 2
	show()
	check(name.text:find("Himmelsgeborener des Hohen Ordens", 1, true), "Classic tooltip shows the primary Skyborne race")
	check(env.FriendsTooltipGameAccount2Name.text:find("Himmelsgeborener der Windformer", 1, true),
		"Classic tooltip shows the additional Skyborne race")
	friend.totalGameAccounts, optIn = previousCount, false

	windshaper.raceName = "Windshaper Skyborne"
	show()
	check(findModernLine("Lvl 60 · Shaman · Windshaper Skyborne · Horde"), "Keeps a supplied race name")
	windshaper.raceName = secret
	show()
	check(findModernLine("Lvl 60 · Shaman · Horde"), "Omits a restricted race name")
	windshaper.raceName, windshaper.wowProjectID = "TBD NPC Race 2", 1
	show()
	check(findModernLine("Lvl 60 · Shaman · TBD NPC Race 2 · Horde"), "Only repairs names on identified Forever accounts")
	BFL.IsForever, env.WOW_PROJECT_ID = true, 18
	show()
	check(findModernLine("Lvl 7 · Rogue · TBD NPC Race 1 · Alliance"), "Does not substitute on the Forever client")

	style, env.WOW_PROJECT_ID, BFL.IsForever = previousStyle, previousProject, previousForever
	BFL.IsMainline, game.raceName, friend.gameAccounts = previousMainline, previousRace, previousAccounts
end

local previousMainline = BFL.IsMainline
BFL.IsMainline = true
BFL.L.FRIEND_TOOLTIP_WARBAND_SCORE = "Warband M+ Score"
BFL.L.FRIEND_TOOLTIP_ARCHON_KILLS = "%d kills"
local rioQueries, archonQueries, combat = {}, {}, false
local rioProfile = {
	success = true, mythicKeystoneProfile = {
		hasRenderableData = true, currentScore = 2367, mplusCurrent = { roles = { { "tank", "full" } } },
		mplusWarbandCurrent = { score = 2831 },
		maxDungeonLevel = 12, maxDungeon = { shortNameLocale = "KR" }, maxDungeonIndex = 5,
		dungeonUpgrades = { [5] = 2 },
		sortedMilestones = { { label = "Timed +12-14 Runs", text = "1" } },
	},
	raidProfile = { hasRenderableData = true, raidProgress = {
		{ current = false, raid = { shortName = "Old tier", bossCount = 8 }, progress = { { difficulty = 3, kills = 8 } } },
		{ current = true, raid = { shortName = "Voidspire", bossCount = 6 }, progress = {
			{ difficulty = 3, kills = 4 }, { difficulty = 2, kills = 6 },
		} },
	} },
}
local archonSection = {
	zoneId = 53, difficultyId = 5, totalKills = 24,
	anySpecRankings = { progressKilled = 4, progressPossible = 6, bestAverage = 96.4 },
	perSpecRankings = {
		{ spec = "Warrior-Protection", progressKilled = 4, progressPossible = 6, bestAverage = 96.4 },
		{ spec = "Warrior-Arms", progressKilled = 1, progressPossible = 6, bestAverage = 0 },
	},
}
local archonProfile = { progressOnly = false, sections = { archonSection } }
env.RaiderIO = {
	GetProfile = function(char, realm) rioQueries[#rioQueries + 1] = { char, realm }; return rioProfile end,
	GetScoreColor = function(score) return score == 2367 and .55 or .64, .21, .93 end,
}
env.ArchonTooltip = {
	GetProfile = function(char, realm) archonQueries[#archonQueries + 1] = { char, realm }; return archonProfile end,
}
env.GetSpecializationInfoByID = function(id)
	if id == 73 then return id, "Protection", "", 132341 end
	if id == 71 then return id, "Arms", "", 132355 end
end
local protection = "  " .. BFL.GetAtlasOrTextureMarkup(nil, 132341, 13, 13) .. " Protection"
local arms = "  " .. BFL.GetAtlasOrTextureMarkup(nil, 132355, 13, 13) .. " Arms"
local originalCombat = env.InCombatLockdown
env.InCombatLockdown = function() return combat end
for _, view in ipairs({ "modern", "table" }) do
	style = view
	show()
	local score = findModernLine("Mythic+ Rating")
	equal(score and score.right, BFL.GetRoleIconMarkup("TANK", 13) .. " 2367", view .. " shows Raider.IO score and role")
	equal(score.rightColor[1], .55, view .. " uses Raider.IO's personal score color")
	local warband = findModernLine("Warband M+ Score")
	equal(warband and warband.right, "2831", view .. " shows the Warband score")
	equal(warband.rightColor[1], .64, view .. " colors the Warband score independently")
	equal(findModernLine("Best Run").right, "|cffffcf40++|r|cffffffff12|r KR", view .. " shows the best run and upgrades")
	equal(findModernLine("Timed +12-14 Runs").right, "1", view .. " shows the provider's timed milestone")
	equal(findModernLine("Voidspire").right, "|cffa335eeMythic|r 4/6  |cff0070ddHeroic|r 6/6", view .. " colors raid difficulties")
	check(not findModernLine("Old tier"), view .. " skips retired raids")
	equal(findModernLine("Warcraft Logs").color[2], 169 / 255, view .. " uses the Warcraft Logs heading color")
	equal(findModernLine("Mythic The Venomous Abyss").right, "4/6  |cffff800096.4%|r  24 kills",
		view .. " shows the raid name, progress, colored average and kill total")
	equal(findModernLine(protection).right, "4/6  |cffff800096.4%|r", view .. " shows the Protection ranking")
	equal(findModernLine(arms).right, "1/6", view .. " shows Arms progress without inventing a parse")
end
equal(#rioQueries, 2, "One Raider.IO request per hover")
equal(#archonQueries, 2, "One Archon request per hover")
equal(rioQueries[1][1], game.characterName, "Raider.IO receives the displayed Battle.net character")
equal(archonQueries[1][2], game.realmName, "Archon receives the actual realm")

button.friendData = { type = "wow", name = "Aster-Silvermoon", connected = true }
show()
equal(rioQueries[#rioQueries][1], "Aster", "WoW friend name is split from the realm")
equal(rioQueries[#rioQueries][2], "Silvermoon", "WoW friend uses the remote realm")
button.friendData = friend
game.hasRealmInfo = false
show()
check(not findModernLine("Raider.IO") and not findModernLine("Warcraft Logs"), "A missing Battle.net realm clears both sections")
equal(#archonQueries, 3, "An unresolved realm is not queried")
game.hasRealmInfo = nil
game.wowProjectID = 2
show()
check(not findModernLine("Warcraft Logs"), "A character from a different WoW client is not queried")
game.wowProjectID = env.WOW_PROJECT_ID
game.isInCurrentRegion = secret
show()
equal(#rioQueries, 3, "A restricted region cannot be treated as local")
game.isInCurrentRegion = true

archonProfile.summary = { difficultyId = 4, progressKilled = 3, progressPossible = 6, totalKills = 8 }
show()
equal(findModernLine("Heroic").right, "3/6  8 kills", "Archon's progress-only summary includes kills and omits parses")
check(not findModernLine("Mythic The Venomous Abyss") and not findModernLine(protection),
	"Archon's summary takes precedence over detail sections")
archonProfile.summary, archonProfile.progressOnly = nil, true
show()
equal(findModernLine("Mythic The Venomous Abyss").right, "4/6  24 kills", "Archon's explicit progress-only flag hides averages")
check(not findModernLine(protection), "Progress-only profiles hide the specialization breakdown")
archonProfile.progressOnly = false
archonSection.zoneId = 9999
show()
check(findModernLine("Mythic") and findModernLine(protection), "An unknown zone preserves its difficulty and specialization data")
rioProfile.mythicKeystoneProfile.outdated = 86400
show()
check(findModernLine("Mythic+ Rating") and findModernLine("Best Run"), "Raider.IO data with an age marker remains visible")
rioProfile.mythicKeystoneProfile.blocked = true
show()
check(not findModernLine("Mythic+ Rating") and findModernLine("Voidspire"), "A blocked score does not hide usable raid progress")
check(not findModernLine("Warband M+ Score") and not findModernLine("Best Run") and not findModernLine("Timed +12-14 Runs"),
	"A blocked keystone profile hides all keystone details")
rioProfile = secret
show()
check(not findModernLine("Raider.IO") and findModernLine("Warcraft Logs"), "A restricted Raider.IO profile leaves Archon available")
combat = true
show()
check(not findModernLine("Warcraft Logs"), "Archon cannot load its realm data through the hover in combat")
combat = false
show()
check(findModernLine("Warcraft Logs"), "Archon's normal hover recovers out of combat")
BFL.StreamerMode = { IsActive = function() return true end }
show()
check(not findModernLine("Warcraft Logs") and not findModernLine("Raider.IO"), "Streamer Mode keeps the profile sections private")
BFL.StreamerMode = nil
env.RaiderIO, env.ArchonTooltip, env.InCombatLockdown = nil, nil, originalCombat
BFL.IsMainline = previousMainline
style = "legacy"

BFL.modules.DB, BFL.modules.FriendsUI, BFL.modules.ClassIconPacks = nil, nil, nil
known:ClearContact(friend)

-- The Classic dispatch must append exactly once via its secure post-hook and
-- remove additions again when Blizzard reuses the frame for a foreign button.
BFL.IsClassic = true
local classicHooks = 0
env.FriendsFrameTooltip_Show = function(nativeButton)
	env.FriendsTooltip.button = nativeButton
	env.FriendsTooltip.height, env.FriendsTooltip.maxWidth = 0, 0
	env.FriendsFrameTooltip_SetLine(header, nil, nativeButton.friendData and "Own friend" or "Foreign friend")
	env.FriendsTooltipNoteIcon:Show()
	env.FriendsFrameTooltip_SetLine(env.FriendsTooltipNoteText, header, "Private Classic note", -8)
	env.FriendsTooltipBroadcastIcon:Show()
	env.FriendsFrameTooltip_SetLine(env.FriendsTooltipBroadcastText, env.FriendsTooltipNoteText, "Private status", -8)
	env.FriendsTooltip.hasBroadcast = true
end
env.FriendsTooltipBroadcastIcon, env.FriendsTooltipBroadcastText = widget(), widget()
env.hooksecurefunc = function(functionName, callback)
	classicHooks = classicHooks + 1
	local original = env[functionName]
	env[functionName] = function(...)
		original(...)
		callback(...)
	end
end
execute(read(repo, "BetterFriendlist_Interactions/Modules/FriendTooltip.lua"), "Classic tooltip dispatch")
known:AddManual(friend, "Classic-Home")
do
	local friends = BFL.modules.FriendsList
	local resolve = friends.ResolveBNetFriendIndex
	friends.ResolveBNetFriendIndex = function() return nil end
	env.FriendsTooltip:Hide()
	show()
	check(not env.FriendsTooltip:IsShown(), "A removed Classic Battle.net friend cannot expose another contact at the old index")
	friends.ResolveBNetFriendIndex = function() return 2 end
	show()
	equal(button.id, 2, "A moved Battle.net friend still opens at the current index")
	friends.ResolveBNetFriendIndex = resolve
end
show()
check(knownLines[1]:IsShown() and knownLines[2].text:find("Classic-Home", 1, true), "Classic native tooltip post-hook includes actual known-character data")
local classicHeight = env.FriendsTooltip.height
show()
equal(env.FriendsTooltip.height, classicHeight, "Classic refresh adds the section only once")
equal(classicHooks, 1, "Classic retains one secure post-hook, without replacing native scripts")
BFL.StreamerMode = { IsActive = function() return true end }
BFL:HideMaskedFriendTooltip()
check(not env.FriendsTooltip:IsShown(), "Activating privacy dismisses a Classic hover on an addon row")
show()
check(not env.FriendsTooltipNoteText:IsShown() and not env.FriendsTooltipNoteIcon:IsShown(),
	"Streamer Mode hides Classic notes")
check(not env.FriendsTooltipBroadcastText:IsShown() and not env.FriendsTooltipBroadcastIcon:IsShown()
	and not env.FriendsTooltip.hasBroadcast, "Streamer Mode hides Classic broadcasts and stops refresh")
env.FriendsFrameTooltip_Show({})
check(env.FriendsTooltipNoteText:IsShown() and env.FriendsTooltipBroadcastText:IsShown(),
	"Privacy handling leaves unrelated Blizzard rows untouched")
BFL:HideMaskedFriendTooltip()
check(env.FriendsTooltip:IsShown(), "A privacy change keeps unrelated Blizzard hovers")
for _, line in ipairs(knownLines) do check(not line:IsShown(), "Foreign Classic tooltips cannot retain known-character text") end
io.write("[OK] Title friend tooltip smoke: " .. count .. " assertions passed (" .. nativePath .. "; mocked widgets, no live QA)\n")
