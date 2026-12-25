-- Lua 5.4: lua tools/BFL-NameMaskingSmoke.lua <repo>
-- Reuse the production roster fixture. CVar changes and engine values are mocked.
local repo = assert(arg[1])
local function read(path)
	local file = assert(io.open(repo .. "/" .. path, "rb"))
	local source = file:read("*a")
	file:close()
	return source
end
local fixture = read("tools/BFL-FriendsListStartupSmoke.lua")
local stop = assert(fixture:find("-- A layout switch replaces the view", 1, true))
local setup, check, equal, secret, count = assert(load(fixture:sub(1, stop - 1)
	.. "return setup, check, equal, protectedAccount, function() return assertions end", "@roster fixture"))()
local context = setup({}, { modern = true, nameFormat = "%name% (%battletag%)" })
local env, BFL, friends = context.env, context.BFL, context.list
BFL.Modules = BFL.modules
env.BNGetInfo = function() return 7, "Example#1234" end
env.Enum.BattleNetFriendLevel = { BattleTag = 1, RealID = 2, Title = 3 }
context.execute(read("UI/FrameInitializer.lua"), "FrameInitializer")
context.execute(read("Modules/StreamerMode.lua"), "StreamerMode")
local privacy = BFL.StreamerMode
local initializer = BFL.FrameInitializer
local function header() return initializer:GetBattleTagDisplay(true) end
equal(header(), "Example#1234", "Client without native masking keeps the original BattleTag")
local cvars = { playerBattleTagNameMasking = true }
local callbacks = {}
env.CVarCallbackRegistry = {
	RegisterCallback = function(_, key, callback, owner)
		callbacks[key] = function() callback(owner, key, cvars[key]) end
	end,
}
local function change(key, value)
	cvars[key] = value
	assert(callbacks[key], key)()
end
env.NameMaskingUtil = {
	IsMaskingEnabled = function(key)
		return (key == "playerBattleTagNameMasking" or cvars.streamerMode and cvars.streamerNameMasking)
			and cvars[key] == true or false
	end,
	MaskName = function(name)
		return ({ ["Example#1234"] = "5247", ["Test#4455"] = "8821", ["Test"] = "2291",
			["Real Name"] = "7934" })[name] or error("Unexpected name")
	end,
}
env.BNet_GetBattleTagSelfForDisplay = function()
	return cvars.playerBattleTagNameMasking and "5247" or "Example#1234"
end
local text, copy = header()
equal(text, "5247", "Own BattleTag follows independent Blizzard setting")
equal(copy, "Example#1234", "Explicit copy keeps actual tag")
local original = env.BNet_GetBattleTagSelfForDisplay
env.BNet_GetBattleTagSelfForDisplay = function() error("Unavailable") end
check(header() ~= "Example#1234", "Unavailable display helper does not expose a masked tag")
env.BNet_GetBattleTagSelfForDisplay = function() return secret end
check(header() ~= "Example#1234" and header() ~= secret, "Restricted display does not expose a masked tag")
env.BNet_GetBattleTagSelfForDisplay = original
env.BetterFriendlistDB.streamerModeActive = true
env.BetterFriendlistDB.streamerModeHeaderText = "Private"
text, copy = header()
equal(text, "Private", "BetterFriendlist replacement wins")
equal(copy, nil, "BetterFriendlist protection suppresses copy")
env.BetterFriendlistDB.streamerModeActive = false
local headers, requests, brokers, quickJoin, refreshes = 0, 0, 0, 0, 0
initializer.RefreshBattleTag = function() headers = headers + 1 end
BFL.modules.FriendsUI = { ScheduleRequestsRefresh = function() requests = requests + 1 end }
BFL.modules.Broker = { OnPrivacyChanged = function() brokers = brokers + 1 end }
BFL.modules.QuickJoin = { OnNameMaskingChanged = function() quickJoin = quickJoin + 1 end }
BFL.ForceRefreshFriendsList = function() refreshes = refreshes + 1 end
privacy:Initialize()
change("playerBattleTagNameMasking", false)
equal(header(), "Example#1234", "Header unmasked while open")
check(headers > 0 and refreshes == 0, "Header refresh avoids full roster work")
local row = { type = "bnet", uid = "bnet_Test#4455", battleTag = "Test#4455", accountName = "Real Name",
	bnetAccountID = 99, friendLevel = 2, connected = true, characterName = "Character" }
local function name() return friends:GetDisplayName(row) end
local function search(query)
	friends.searchText = query
	local found = friends:PassesFilters(row)
	friends.searchText = ""
	return found
end
check(search("Real Name") and search("Test#4455"), "Unmasked search primes both identity fields")
equal(name(), "Real Name (Test)", "No native masking")
change("realIDNameMasking", true)
change("battleTagNameMasking", true)
change("streamerMode", true)
equal(name(), "Real Name (Test)", "Masking needs both master settings")
friends.lastBuildSignature = true
change("streamerNameMasking", true)
equal(friends.lastBuildSignature, nil, "A privacy change must discard cached Table suggestions")
equal(name(), "7934 (8821)", "Real ID and explicit BattleTag tokens mask independently")
local originalSearch = BFL.NativeFriendsSearch
BFL.NativeFriendsSearch = { Matches = function() error("Native search could reveal a masked identity") end }
check(not search("Real Name") and not search("Test#4455") and not search("Test"), "Masked names cannot match directly")
check(search("7934") and search("8821") and search("Character"), "Masked labels and public character remain searchable")
BFL.NativeFriendsSearch = originalSearch
friends.settingsCache.infoFormatPreset = "custom"
friends.settingsCache.infoFormatString = "%name% (%battletag%) %statusonline%"
check(friends:FormatInfoLine(row):find("7934 (8821)", 1, true), "Info line masks both tokens")
row.connected = false
check(friends:FormatInfoLine(row):find("7934 (8821)", 1, true), "Offline info line masks both tokens")
row.connected = true
local broker = read("BetterFriendlist_Interactions/Modules/BrokerTooltip.lua")
local function section(first, last)
	local start = assert(broker:find(first, 1, true))
	return broker:sub(start, assert(broker:find(last, start + #first, true)) - 1)
end
env.GetDB = function() return BFL.modules.DB end
env.BetterFriendlistDB.colorClassNames = false
env.GetFriendGameName = function() return "WoW" end
local brokerDisplay = assert(load(section("local function GetDisplayLocation(", "local function IsWoWRosterFilter(")
	.. section("local function ReplaceTokenCaseInsensitive(", "-- Helper: Get colored level text")
	.. "\nreturn GetFriendDisplayName", "@broker formatter", "t", env))()
equal(brokerDisplay(row), "7934 (8821)", "Broker masks account and BattleTag tokens")
check(refreshes > 0 and requests > 0 and brokers > 0 and quickJoin > 0, "Visible surfaces refresh on a native change")
equal(friends:GetDisplayName(row, true), "Test (Test)", "Sorting keeps its unmasked key")
context.execute(read("BetterFriendlist_TableView/TableView.lua"), "TableView")
local projected = { fields = { name = true, battletag = true } }
local cells = BFL.TableView:Context("friends", row, nil, friends, projected)
equal(cells.name, "7934 (8821)", "Table name follows native mask")
equal(cells.battletag, "8821", "BattleTag column is masked")
projected.forSort = true
local keys = BFL.TableView:Context("friends", row, nil, friends, projected)
equal(keys.name, "Real Name (Test)", "Native mask does not sort Table by random numeric labels")
equal(keys.battletag, "Test#4455", "Native mask is not used as a BattleTag sort key")
equal(name(), "7934 (8821)", "Sorting cannot poison the display cache")
equal(row.battleTag, "Test#4455", "Tag identity preserved")
equal(row.accountName, "Real Name", "Real name preserved")
equal(row.bnetAccountID, 99, "Action target preserved")
equal(row.uid, "bnet_Test#4455", "Persistent identity preserved")
equal(privacy:GetRequestDisplayName("Test", 1), "2291", "BattleTag requests masked")
equal(privacy:GetRequestDisplayName("Real Name", 2), "7934", "Real ID requests masked")
equal(privacy:MaskAccountName("Character", 3), "Character", "Title names keep native behavior")
equal(privacy:MaskAccountName("Test", nil), "2291", "Missing friend level follows native BattleTag fallback")
check(privacy:MaskAccountName(secret, 2) ~= secret, "Secret input never passed to display helpers")
check(privacy:MaskAccountName("Unavailable", 2) ~= "Unavailable", "Masking failure is private")
env.BetterFriendlistDB.streamerModeActive = true
equal(friends:GetDisplayName(row, false, "%name%"), "8821", "Streamer fallback cannot bypass native tag mask")
env.BetterFriendlistDB.streamerModeActive = false
change("realIDNameMasking", false)
equal(name(), "Real Name (8821)", "Masking only the explicit BattleTag")
check(search("Real Name") and not search("Test#4455"), "Visible Real ID remains searchable without exposing the tag")
equal(brokerDisplay(row), "Real Name (8821)", "Broker respects independent settings")
row.accountName = nil
equal(name(), "8821 (8821)", "Missing Real ID falls back to the masked BattleTag")
row.accountName = "Real Name"
change("realIDNameMasking", true)
change("battleTagNameMasking", false)
equal(name(), "7934 (Test)", "Masking Real ID only")
check(not search("Real Name") and search("Test"), "Visible tag remains searchable without exposing Real ID")
change("streamerMode", false)
check(search("Real Name") and search("Test#4455"), "Cached identity search recovers when masking ends")
equal(name(), "Real Name (Test)", "Restoring unmasked display clears stale caches")
equal(brokerDisplay(row), "Real Name (Test)", "Broker displays unmasked names again")
-- Recruit names deliberately mask in the reverse of their alphabetical order.
local process, raf = context.execute(read("BetterFriendlist_SocialViews/RAF.lua")
	.. "\nreturn ProcessAndSortRecruits, RAF", "RAF")
local recruits = {
	{ bnetAccountID = 10, battleTag = "Bravo#0001" },
	{ bnetAccountID = 20, battleTag = "Alpha#0001" },
}
local online = true
env.C_BattleNet.GetAccountInfoByID = function(id)
	if not online then return end
	return { friendLevel = 2, accountName = id == 10 and "Zulu" or "Alan", gameAccountInfo = { isOnline = true } }
end
env.NameMaskingUtil.MaskName = function(name)
	return ({ ["Zulu"] = "1111", ["Alan"] = "9999", ["Bravo#0001"] = "1000", ["Alpha#0001"] = "9000" })[name]
end
change("battleTagNameMasking", true)
for _, connected in ipairs({ true, false }) do
	online = connected
	change("streamerMode", false)
	local visible = process(recruits)
	equal(visible[1].bnetAccountID, 20, "RAF alphabetical control")
	check(raf:MatchesSearch(visible[1], "alpha"), "RAF unmasked BattleTag search")
	change("streamerMode", true)
	local masked = process(recruits)
	equal(masked[1].bnetAccountID, 20, "RAF sort keeps the same target under masking")
	equal(masked[1].nameText, connected and "9999" or "9000", "RAF name remains masked")
	equal(masked[1].plainName, masked[1].nameText, "RAF plain name remains masked")
	check(not raf:MatchesSearch(masked[1], "alpha"), "RAF hidden BattleTag is not a search oracle")
	check(raf:MatchesSearch(masked[1], masked[1].plainName), "RAF displayed alias remains searchable")
	env.BetterFriendlistDB.streamerModeActive = true
	check(not raf:MatchesSearch(masked[1], "alpha"), "RAF respects both privacy settings")
	env.BetterFriendlistDB.streamerModeActive = false
	for _, value in pairs(masked[1]) do
		check(value ~= "Alan", "Raw Real ID sort key is absent from the returned record")
	end
end
-- The privacy state survives button visibility changes, including while hidden.
do
	local shown
	local button = { Hide = function() shown = false end, Show = function() shown = true end }
	privacy.toggleButton = button
	privacy.UpdateAdjacentButtonAnchors = function() end
	privacy.ApplyToggleButtonVisualState = function() end
	env.BFL_Tooltip = { GetOwner = function() return nil end }
	env.BetterFriendlistDB.streamerModeActive = false
	for _, visible in ipairs({ true, false, true }) do
		env.BetterFriendlistDB.showStreamerModeButton = visible
		local previous = privacy:IsActive()
		privacy:UpdateState()
		equal(shown, visible, "Button follows the visibility preference")
		equal(privacy:IsActive(), previous, "Hiding the button changed active privacy")
		for _ = 1, 3 do
			local old = privacy:IsActive()
			privacy:Toggle()
			equal(privacy:IsActive(), not old, "Privacy toggles independently from the button")
			equal(shown, visible, "Privacy toggle changed header visibility")
			if privacy:IsActive() then
				local _, unmasked = header()
				equal(unmasked, nil, "Hidden button exposed private copy data")
			end
		end
	end
end
io.write("[OK] Native account masking: " .. count() .. " checks\n")
