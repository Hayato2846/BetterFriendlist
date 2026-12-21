local env = {}
assert(loadfile(assert(arg[1]), "t", env))()
local run = assert(env.BFLMemoryProbeExport, "No completed memory run")
assert(run.id == arg[2], "The export belongs to a different run")
assert(not run.invalid, run.invalid)
assert(run.complete, "Incomplete memory run: " .. (run.status or "unknown checkpoint"))

local function row(...)
	local columns = {}
	for index = 1, select("#", ...) do
		local value = select(index, ...)
		columns[index] = (value == nil and "" or tostring(value)):gsub("[%c]", " ")
	end
	io.write(table.concat(columns, "\t"), "\n")
end

row("run", run.id, run.buildKey, run.mode, run.scenario, run.client, run.locale, run.style, run.theme)
if run.mode == "StartupCombined" or run.mode == "StartupViews" or run.mode == "StartupWindow" then
	assert(run.startups and run.startups > 0 and #run.timings == run.startups and #run.retained == run.startups,
		"Timing and post-GC memory are required for every combined startup")
	row("startup-config", run.startupSettleSeconds, run.startups)
end
if run.mode == "StartupWindow" then
	local samples = {}
	for _, sample in ipairs(run.samples) do samples[sample.phase] = sample end
	for _, phase in ipairs({ "open1", "closed1", "open2", "closed2" }) do
		assert(samples[phase] and samples[phase].gc, "Missing post-GC sample " .. phase)
	end
	assert(#run.rounds == 2 and run.rounds[1].settledMs and run.rounds[2].settledMs,
		"Both Friends window timings are required")
	if run.lodComparison then
		assert(run.socialTabs and run.lodTimes, "Missing LoD comparison")
		for _, id in ipairs({ "interactions", "timezone", "tag", "icon", "help", "settings", "cleanup", "directory" }) do
			local point = assert(samples["lod-" .. id], "Missing companion checkpoint " .. id)
			assert(point.gc and run.lodTimes[id], "Missing GC or load time for " .. id)
			row("lod", id, run.lodTimes[id])
		end
	end
	if run.socialTabs then
		for _, id in ipairs({ "recruit_a_friend", "raid", "quick_join" }) do
			local tab = assert(run.socialTabs[id], "Missing social tab " .. id)
			if not tab.unavailable then
				assert(tab.readyMs and samples[id .. "-open"] and samples[id .. "-open"].gc
					and samples[id .. "-closed"] and samples[id .. "-closed"].gc,
					"Missing social tab measurements for " .. id)
			end
			row("social-tab", id, tab.readyMs, tab.unavailable)
		end
	end
end
if run.mode == "StartupViews" then
	assert(run.viewStartup and #run.viewStartup == run.startups and run.viewOpen and run.viewClosed and run.viewTimings,
		"The view workload is incomplete")
	local function footprint(phase, data)
		row("views-memory", phase, data.kib)
		local names = {}
		for name in pairs(data.addOns) do names[#names + 1] = name end
		table.sort(names)
		for _, name in ipairs(names) do
			local addon = data.addOns[name]
			row("views-addon", phase, name, addon.kib, addon.loaded)
		end
	end
	for index, data in ipairs(run.viewStartup) do footprint("startup" .. index, data) end
	footprint("open", run.viewOpen)
	footprint("closed", run.viewClosed)
	row("views-order", table.concat(run.viewOrder, ","))
	for _, name in ipairs({ "table", "who", "guild", "raid", "quick_join" }) do
		row("views-timing", name, assert(run.viewTimings[name], "Missing first-frame time for " .. name))
	end
end
if run.brokers then
	row("brokers", run.brokers.friendsEnabled, run.brokers.guildEnabled, run.brokers.companionLoaded)
	if run.brokers.layout then row("broker-layout", run.brokers.layout) end
end
for index, marks in ipairs(run.timings or {}) do
	local keys = {}
	for mark in pairs(marks) do keys[#keys + 1] = mark end
	table.sort(keys)
	for _, mark in ipairs(keys) do row("timing", index, mark, marks[mark]) end
end
for index, marks in ipairs(run.retained or {}) do
	for _, sample in ipairs(marks) do
		row("retained", index, sample.phase, sample.mainKiB, sample.brokerKiB, sample.luaKiB, sample.gc,
			sample.mainActive, sample.mainLoaded)
	end
end
for _, point in ipairs(run.samples) do
	row("sample", point.phase, point.kib, point.friends, point.online, point.multi, point.events, point.gc)
	local names = {}
	for name in pairs(point.addOns) do names[#names + 1] = name end
	table.sort(names)
	for _, name in ipairs(names) do
		local addOn = point.addOns[name]
		row("addon", point.phase, name, addOn.kib, addOn.loaded)
	end
end
for index, point in ipairs(run.rounds) do
	row("round", index, point.firstMs, point.settledMs, point.rosterMs, point.peakKiB, point.rosterReused, point.rosterEventsAtOpen)
end
