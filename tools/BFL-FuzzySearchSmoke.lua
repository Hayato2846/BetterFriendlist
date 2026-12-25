-- Lua 5.4: lua tools/BFL-FuzzySearchSmoke.lua <repo> <Retail UI source>
-- On PTR use the actual Blizzard matcher. On older builds verify its absence
-- and exercise the same roster flow with a deliberately small stand-in.
local repo, source = assert(arg[1]), assert(arg[2])
local function read(path)
	local file = assert(io.open(path, "rb"))
	local content = file:read("*a")
	file:close()
	return content
end
local startup = read(repo .. "/tools/BFL-FriendsListStartupSmoke.lua"):gsub("\r\n", "\n")
local stop = assert(startup:find("\nend\n", assert(startup:find("local function setup(", 1, true)), true))
local setup, secret = assert(load(startup:sub(1, stop + 4) .. "\nreturn setup, protectedAccount", "@friends-fixture"))()
local core = read(repo .. "/Core.lua"):gsub("\r\n", "\n")
local accents = assert(core:match("(local ACCENT_MAP = .-function BFL:StripAccents.-\n\tend)\nend"))
local checks = 0
local function check(value, message)
	checks = checks + 1
	assert(value, message)
end
local native
for _, folder in ipairs({ "/AddOns/", "/Interface/AddOns/" }) do
	local path = source .. folder .. "Blizzard_FuzzySearch/Blizzard_FuzzySearch.lua"
	local file = io.open(path, "rb")
	if file then
		file:close()
		local env = setmetatable({}, { __index = _G })
		assert(load(read(path), "@Blizzard_FuzzySearch", "t", env))()
		native = assert(env.FuzzySearch)
		break
	end
end

for _, modern in ipairs({ false, true }) do
	local c = setup({}, { modern = modern })
	c.execute(accents, "Core accent handling")
	local list, env, bfl = c.list, c.env, c.BFL
	if modern then list.scrollBox.ForEachFrame = function() end end
	bfl.IsForever, env.WOW_PROJECT_ID = false, 1
	local main = { type = "bnet", uid = "bnet_1", connected = true, accountName = "Merlin", characterName = "Alyssa",
		realmName = "Moonvale", battleTag = "Sienna#1234", note = "Sandstone", bnetAccountID = 1 }
	local exact = { type = "wow", uid = "wow_2", name = "Marlin-Moonvale", connected = false }
	list.friendsList = { main, exact }
	local function search(query)
		list:SetSearchText(query, true)
		list:RenderDisplay(true)
		return list:GetFriendsForGroup("nogroup")
	end
	check(#search("Merlyn") == 0, "Without a matcher the old search stays exact")
	local builds, reads = 0, 0
	env.FuzzySearch = {
		CreateMatcher = function(text)
			builds = builds + 1
			if native then return native.CreateMatcher(text) end
			return { text = text }
		end,
		Contains = function(text, matcher)
			reads = reads + 1
			if native then return native.Contains(text, matcher) end
			local target = { merlyn = "merlin", alyxsa = "alyssa", sienne = "sienna",
				marlin = "merlin", marlyn = "marlin", talisa = "talira", moonvile = "moonvale" }
			return target[matcher.text] and text:find(target[matcher.text], 1, true) ~= nil or false
		end,
	}
	local function invalidate()
		bfl.FriendsListVersion = (bfl.FriendsListVersion or 0) + 1
	end
	invalidate()
	local rows = search("Merlyn")
	check(#rows == 1 and rows[1] == main, "A typo finds a friend in the real roster")
	check(list:MatchesCurrentView(main) and not list:MatchesCurrentView(exact), "Group and tag hints recognize visible suggestions")
	check(builds == 1 and reads > 0, "One matcher is built per failed query")
	local previous = reads
	search("Merlyn")
	check(builds == 1 and reads == previous, "An unchanged render reuses the result")
	rows = search("Marlin")
	check(#rows == 1 and rows[1] == exact and builds == 1, "An exact hit anywhere suppresses suggestions")
	check(not list:MatchesCurrentView(main) and list:MatchesCurrentView(exact), "An exact result replaces the previous suggestion")
	list.filterMode = "online"
	rows = search("Marlin")
	check(#rows == 1 and rows[1] == main, "A filtered-out exact hit does not suppress visible suggestions")
	check(list.cachedDisplayList[1].similar and list.cachedDisplayList[1].reset, "Suggestion requires an explanation and filter reset before the first row")
	list.filterMode = "all"
	local originalName = exact.name
	exact.name = "Bench-Moonvale"
	invalidate()
	local beforeSwap = builds
	rows = search("bnech")
	check(#rows == 1 and rows[1] == exact and list.cachedDisplayList[1].similar, "bnech suggests offline Bench")
	check(builds == beforeSwap + 1, "A swap uses only the original Blizzard matcher")
	local swapReads = reads
	check(search("bnech")[1] == exact and reads == swapReads, "Repeated swaps reuse the same result")
	check(search("BNEC")[1] == exact, "Swaps also work in four-letter partial searches")
	check(search("ebnch")[1] == exact and search("benhc")[1] == exact, "First and last pairs can be swapped")
	check(#search("bne") == 0 and #search("bnecx") == 0, "A swap cannot bypass minimum length or stack with another typo")
	list.filterMode = "online"
	check(#search("bnech") == 0, "Swaps respect the online filter")
	list.filterMode = "all"
	main.accountName = "Bnech"
	invalidate()
	rows = search("bnech")
	check(#rows == 1 and rows[1] == main, "A direct match anywhere suppresses swapped suggestions")
	exact.name = "Silveria-Moonvale"
	invalidate()
	check(search("Silveir")[1] == exact, "Swaps work through seven letters")
	if native then
		check(search("Silveira")[1] == exact, "Blizzard handles swaps from eight letters on")
	end
	main.accountName, exact.name = "Merlin", originalName
	invalidate()
	check(search("Alyxsa")[1] == main, "Character names participate")
	check(search("Sienne")[1] == main, "BattleTag names participate")
	check(#search("Sandstane") == 0 and #search("Moonvile") == 0, "Notes and realms never trigger suggestions")
	check(#search("Moonvale") == 2, "WoW and Battle.net realms still match the original search")
	check(search("sandstone")[1] == main, "Notes still match exactly")
	local old = builds
	check(#search("1235") == 0 and #search("mer") == 1 and #search("莉安") == 0 and builds == old,
		"Short, numeric and byte-unsafe queries skip fuzzy work")
	bfl.NativeFriendsSearch = { Matches = function(_, friend) return friend == main end }
	check(search("Marlyn")[1] == main and builds == old, "Blizzard's normal search wins")
	bfl.NativeFriendsSearch = nil
	bfl.StreamerMode = { IsActive = function() return false end, maskRealID = true, maskBattleTag = true }
	check(#search("Merlyn") == 0 and #search("Sienne") == 0, "Native masking protects private names")
	bfl.StreamerMode = { IsActive = function() return true end }
	invalidate()
	check(#search("Sienne") == 0, "Streamer Mode protects BattleTags")
	check(#search("Sienan") == 0, "Swaps cannot expose hidden BattleTags")
	bfl.StreamerMode = nil
	main.accountName, main.battleTag = secret, secret
	main.gameAccounts = { secret, { characterName = "Talira", isOnline = true } }
	invalidate()
	check(search("Talisa")[1] == main, "Readable secondary characters survive hidden account data")
	list.groupedFriends, list.cachedGroupedFriends = nil, nil
	check(list:GetFriendsForGroup("nogroup")[1] == main, "Uncached group membership uses the same search")
	main.gameAccounts = nil
	main.accountName, main.battleTag = "Merlin", "Sienna#1234"
	invalidate()
	local nickname = "Tálira"
	bfl.modules.DB.GetNickname = function(_, uid) if uid == main.uid then return nickname end end
	check(search("Tálisa")[1] == main, "An accented nickname supports a typo")
	nickname = "莉安"
	bfl.NicknameCacheVersion = (bfl.NicknameCacheVersion or 0) + 1
	list:RenderDisplay(true)
	check(#list:GetFriendsForGroup("nogroup") == 0, "Renaming a friend clears stale suggestions for the same query")
	check(search("莉安")[1] == main, "Original non-Latin matches still work")
	bfl.modules.QuickFilters = { PassesTagFilters = function(_, friend) return friend ~= main end }
	check(#search("Merlyn") == 0, "A suggested name cannot bypass active tag filters")
	bfl.modules.QuickFilters = nil
	local quick = c.execute(read(repo .. "/Modules/QuickFilters.lua") .. "\nreturn QuickFilters", "QuickFilters")
	local toggle, toggled, updates
	local function menu()
		local child = {}
		function child:SetTag() end
		function child:CreateButton() return menu() end
		function child:CreateTitle() end
		function child:CreateRadio() end
		function child:CreateDivider() end
		function child:CreateCheckbox(name, state, change)
			if name == bfl.L.SEARCH_FUZZY_MATCHES then toggle, toggled = state, change end
		end
		return child
	end
	bfl.ForceRefreshFriendsList = function() updates = true end
	quick:PopulateMenu(menu())
	check(toggle and toggle(), "Similar names is available and enabled on supported Retail")
	list:SetSearchText("Merlyn", true)
	toggled()
	invalidate()
	check(not toggle() and updates and #search("Merlyn") == 0, "Disabling immediately returns to exact search")
	check(#search("Mrelin") == 0, "Disabling also removes swapped suggestions")
	toggled()
	invalidate()
	check(search("Mrelin")[1] == main, "Re-enabling restores swapped suggestions")
	check(search("Merlyn")[1] == main, "Re-enabling restores suggestions")
	for _, flavor in ipairs({ "forever", "classic" }) do
		bfl.IsForever, bfl.IsMainline, bfl.IsClassic = flavor == "forever", flavor == "forever", flavor == "classic"
		toggle = nil
		quick:PopulateMenu(menu())
		invalidate()
		check(not toggle and #search("Merlyn") == 0, flavor .. " stays exact even if a global matcher exists")
	end
end
io.write("Name suggestion smoke: ", checks, " checks (", native and "native Blizzard matcher" or "stub", ")\n")
