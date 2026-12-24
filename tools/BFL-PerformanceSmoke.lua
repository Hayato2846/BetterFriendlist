-- Lua 5.4. Smoke by default. --benchmark <retail|forever> <contacts> <scans> [--inputs]
-- The harness always comes from this checkout, while <repo> supplies the production modules.
local repo = assert(arg[1], "repository root is required")
local benchmark = arg[2] == "--benchmark"
assert(not arg[2] or benchmark, "unknown performance mode")
assert(not arg[6] or (arg[6] == "--inputs" and not arg[7]), "unexpected benchmark arguments")
local inputs = {}
local function track(path) inputs[#inputs + 1] = path end
local tools = arg[0]:match("^(.*[/\\])") or ""
local args = { repo, "--performance-fixture", track }
local scope = setmetatable({ arg = args }, { __index = _G })
local setup, normal, title = assert(loadfile(tools .. "BFL-FriendsListStartupSmoke.lua", "t", scope))()

local function roster(scenario, count)
	local friends, online = {}, 0
	for i = 1, count do
		local forever = scenario == "forever" or i % 5 == 1
		local connected = scenario == "forever" or i % 5 ~= 0
		local name = string.format("Friend%03d", i)
		local account = i % 10 == 1 and title(100 + i, connected) or normal(name .. "#" .. (1000 + i))
		account.accountName, account.bnetAccountID = name, 100 + i
		local game = account.gameAccountInfo
		game.isOnline, game.gameAccountID = connected, 1000 + i
		game.playerGuid = "Player-1-" .. i
		game.wowProjectID = forever and 18 or 1
		game.characterName = forever and name .. " Hope" or name
		game.characterLevel = connected and 72 + i % 9 or 0
		game.realmName = forever and "CAMWOW US1 Realm 2 pVp (PVP) New" or "Home"
		game.ruleSetDisplayName = forever and "PvP" or nil
		if connected then online = online + 1 end
		friends[i] = account
	end
	return friends, online
end

-- The production worker advances across zero-delay timers. Drive those and
-- elapsed callbacks in order, discarding cancelled handles like the client.
local function scheduler(context)
	local timers, now = context.timers, 10
	context.env.GetTime = function() return now end
	return function(seconds)
		local deadline = now + seconds
		for _ = 1, 2000 do
			local nextIndex
			for i, timer in ipairs(timers) do
				timer.due = timer.due or now + timer.delay
				if not nextIndex or timer.due < timers[nextIndex].due then nextIndex = i end
			end
			if not nextIndex or timers[nextIndex].due > deadline then
				now = deadline
				return
			end
			local timer = table.remove(timers, nextIndex)
			now = timer.due
			if not timer.cancelled then timer.callback() end
		end
		error("roster worker did not settle")
	end
end

local function retained()
	collectgarbage("collect")
	return collectgarbage("count")
end

if arg.fixture then return setup, roster, scheduler, retained end

local function run(scenario, count, scans)
	local accounts, online = roster(scenario, count)
	local options = { closedAtStartup = true, modern = true }
	if scenario == "forever" then options.nameFormat = "%character% %ruleset%" end
	local metrics = { contacts = count, online = online, scans = scans }
	local reads = 0
	-- Count reads during module initialization as well as after login.
	function options.configure(BFL, env)
		if scenario == "retail" then
			BFL.IsForever = false
			env.WOW_PROJECT_ID = env.WOW_PROJECT_MAINLINE
			env.RegionalUniqueNamesEnabled = function() return false end
		end
		env.BNGetNumFriends = function() return count, online, 0 end
		env.BNConnected = function() return true end
		env.C_BattleNet.GetFriendAccountInfo = function(index)
			reads = reads + 1
			return accounts[index]
		end
	end
	local baseline = retained()
	local start = os.clock()
	local context = setup(accounts, options)
	local list = context.list
	local advance = scheduler(context)
	list.scrollView = list.scrollBox
	function list.scrollBox:GetDerivedScrollOffset() return 0 end
	function list.scrollBox:Flush() self:SetDataProvider(nil) end
	function list.scrollBox:ForEachFrame() end
	function list.scrollBox:ScrollToOffset() end

	list:UpdateFriendsList()
	advance(0)
	metrics.start_ms = (os.clock() - start) * 1000
	assert(not context.BFL.DeferredViewsReady and context.paints() == 0 and reads == 0, "eager roster work at startup")
	metrics.start_kib = retained() - baseline

	local function open()
		context.setShown(true)
		context.hooks.OnShow()
		advance(0)
		assert(not list.chunkedFriendsListUpdate and #list.friendsList == count, "roster incomplete")
	end
	local function close()
		context.setShown(false)
		context.hooks.OnHide()
		assert(not list.scrollBox:GetDataProvider(), "closed list kept its provider")
	end

	start = os.clock()
	context.BFL:LoadDeferredViews()
	open()
	metrics.first_ms = (os.clock() - start) * 1000
	metrics.first_reads, metrics.first_paints = reads, context.paints()
	metrics.open_kib = retained() - baseline

	local version = context.BFL.FriendsListVersion
	local priorReads = reads
	start = os.clock()
	for _ = 1, scans do
		for index = 1, count do
			assert(not list:HasBNetFriendInfoChanged(index), "unchanged account flagged")
		end
	end
	metrics.scan_ms = (os.clock() - start) * 1000 / scans
	metrics.scan_reads = reads - priorReads
	assert(version == context.BFL.FriendsListVersion and context.paints() == metrics.first_paints, "comparison republished data")

	close()
	advance(1)
	local priorPaints = context.paints()
	priorReads = reads
	start = os.clock()
	open()
	metrics.warm_ms = (os.clock() - start) * 1000
	metrics.warm_reads, metrics.warm_paints = reads - priorReads, context.paints() - priorPaints
	metrics.warm_kib = retained() - baseline

	close()
	advance(16)
	metrics.idle_kib = retained() - baseline
	assert(#list.friendsList == 0 and #list:GetFriendsForBackground() == count, "idle compaction failed")

	-- A single reopen is often shorter than one Windows clock tick. Time a
	-- separate batch after the last heap checkpoint, excluding the idle rebuild.
	open()
	priorReads = reads
	local publications = 0
	start = os.clock()
	for _ = 1, 100 do
		close()
		-- Stay within the 15 second freshness window for the entire batch.
		advance(0.1)
		priorPaints = context.paints() -- Exclude the provider clear on close.
		open()
		publications = publications + (context.paints() - priorPaints)
	end
	metrics.warm_cycle_ms = (os.clock() - start) * 1000 / 100
	metrics.cycle_reads, metrics.cycle_paints = reads - priorReads, publications
	if benchmark then return metrics end
	assert(metrics.cycle_reads == 0 and metrics.cycle_paints == 100, "repeated reopen lost reuse or republished")
	close()
	advance(16)
	assert(metrics.first_reads == count and metrics.first_paints == 1, "first open must scan and publish once")
	assert(metrics.warm_reads == 0 and metrics.warm_paints == 1, "warm reopen must reuse the roster")
	assert(metrics.scan_reads <= (count + online) * scans, "too many snapshot reads")

	-- Avoid a hardware-dependent heap threshold. Old records must become
	-- collectible even after a real change, a rebuild and another warm reopen.
	for cycle = 1, 3 do
		local note = "changed " .. cycle
		priorReads = reads
		open()
		assert(reads - priorReads == count, "post-idle rebuild must read each account once")
		close()
		accounts[1].note = note
		context.events.BN_FRIEND_INFO_CHANGED(1)
		priorReads = reads
		open()
		assert(reads - priorReads == count and list.bnetFriendsByIndex[1].rawNote == note, "stale contact after change")
		local old = setmetatable({ list.friendsList, list.bnetFriendsByIndex, list.bnetFriendsByIndex[1],
			list.scrollBox:GetDataProvider() }, { __mode = "v" })
		close()
		advance(1)
		priorReads = reads
		open()
		assert(reads == priorReads and old[1] == list.friendsList, "unexpected rescan after refresh")
		close()
		advance(16)
		collectgarbage("collect")
		assert(not next(old), "idle retained presentation data")
		assert(list.bnetFriendsByIndex[1].rawNote == note, "compact record lost the latest note")
	end
end

if benchmark then
	local scenario = arg[3]
	local count, scans = math.tointeger(arg[4]), math.tointeger(arg[5])
	assert(scenario == "retail" or scenario == "forever", "invalid benchmark scenario")
	assert(count and count >= 1 and count <= 601, "expected 1 to 601 contacts")
	assert(scans and scans >= 1 and scans <= 1000, "expected 1 to 1000 scans")
	local metrics = run(scenario, count, scans)
	local fields = {}
	for _, key in ipairs({ "contacts", "online", "scans", "start_kib", "open_kib", "warm_kib", "idle_kib",
		"start_ms", "first_ms", "warm_ms", "warm_cycle_ms", "scan_ms", "first_reads", "warm_reads", "scan_reads",
		"first_paints", "warm_paints", "cycle_reads", "cycle_paints" }) do
		fields[#fields + 1] = key .. "=" .. metrics[key]
	end
	if arg[6] then
		for _, path in ipairs(inputs) do io.stderr:write(path, "\n") end
	end
	io.write(table.concat(fields, "\t"), "\n")
else
	for _, scenario in ipairs({ "retail", "forever" }) do
		for _, count in ipairs({ 17, 136 }) do run(scenario, count, 3) end
	end
	io.write("[OK] Friends list performance: Retail and Forever, small and chunked Modern rosters\n")
end
