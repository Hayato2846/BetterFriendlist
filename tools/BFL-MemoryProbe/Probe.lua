local _, ns = ...
local run = ns.run
local traceMode = run.mode == "Startup" or run.mode == "First" or run.mode == "Warm"
local startupOnly = run.mode == "StartupClean"
local startupViews = run.mode == "StartupViews"
local startupWindow = run.mode == "StartupWindow"
local startupCombined = run.mode == "StartupCombined" or startupViews or startupWindow
local startupTiming = run.mode == "StartupTiming" or startupCombined
local startupRetained = run.mode == "StartupRetained"
local startupSeries = startupOnly or startupTiming or startupRetained
local startupMarks = (startupTiming or startupRetained) and {}
local settings = run.scenario == "Settings"
local windowName = settings and "BetterFriendlistSettingsFrame" or "BetterFriendsFrame"
local openMark = settings and "settings-open" or "friends-open"
local forceGC = run.mode == "GC" or startupWindow
local startupSeconds = (forceGC or traceMode) and 2 or 30
if startupRetained or startupCombined then startupSeconds = run.startupSettleSeconds or startupSeconds end
local openSeconds = forceGC and 1 or traceMode and 0 or 5
local closedSeconds = forceGC and 1 or traceMode and 0 or 30
local measurement, opening, loadScreenReady, ready, round = nil, nil, false, false, 0
local observedBuild, peakTicker, startupTraceActive
local counters = { list = 0, info = 0, online = 0, offline = 0, reconnect = 0 }

local function Say(message)
	DEFAULT_CHAT_FRAME:AddMessage("[BFL Memory] " .. message)
end

local function Shown()
	local window = _G[windowName]
	if not window then return false end
	if window.IsVisible then return window:IsVisible() end
	return window:IsShown()
end

local function Roster()
	local module = BetterFriendlist and BetterFriendlist:GetModule("FriendsList")
	return module
end

local function ReadMemory()
	UpdateAddOnMemoryUsage()
	local total, addOns = 0, {}
	for index = 1, C_AddOns.GetNumAddOns() do
		local name = C_AddOns.GetAddOnInfo(index)
		if name == "BetterFriendlist" or name == "!BetterFriendlist_MenuBridge"
			or name and name:match("^BetterFriendlist_") then
			local loaded = C_AddOns.IsAddOnLoaded(index) == true
			local kib = loaded and GetAddOnMemoryUsage(name) or 0
			addOns[name] = { loaded = loaded, kib = kib }
			total = total + kib
		end
	end
	return total, addOns
end

local function Sample(phase, collectNow)
	local gc
	if forceGC or collectNow then
		gc = pcall(collectgarbage, "collect")
	end
	local total, addOns = ReadMemory()
	local count, online = BNGetNumFriends()
	local roster = Roster()
	local multi
	if roster and #roster.friendsList > 0 then
		multi = 0
		for _, friend in ipairs(roster.friendsList) do
			local accounts = friend.numGameAccounts
			if (not issecretvalue or not issecretvalue(accounts)) and type(accounts) == "number" and accounts > 1 then
				multi = multi + 1
			end
		end
	end
	measurement.samples[#measurement.samples + 1] = {
		phase = phase, kib = total, addOns = addOns, gc = gc,
		friends = count, online = online, multi = multi,
		events = counters.list + counters.info + counters.online + counters.offline + counters.reconnect,
	}
	if not startupOnly then Say(("%s  %.1f KiB"):format(phase, total)) end
	return not (forceGC or collectNow) or gc
end

local function ReadBrokers()
	local db = BetterFriendlistDB
	return {
		layout = run.brokerLayout,
		friendsEnabled = db and db.brokerEnabled == true or false,
		guildEnabled = db and db.guildBrokerEnabled == true or false,
		companionLoaded = run.brokerLayout ~= "integrated" and C_AddOns.IsAddOnLoaded("BetterFriendlist_Brokers") == true,
	}
end

local function Finish()
	if run.mode == "Startup" then measurement.brokers = ReadBrokers() end
	measurement.status = measurement.invalid and "invalid" or "finished"
	measurement.complete = true
	BFLMemoryProbeExport = measurement
	if measurement.invalid then
		Say("Messung ungültig. " .. tostring(measurement.invalid) .. " Bitte /reload zum Speichern.")
	else
		Say("Fertig. Bitte /reload, damit die Messdatei geschrieben wird.")
	end
end

local function StartupIndex(style, theme)
	local brokers = ReadBrokers()
	if brokers.layout then
		local enabled = brokers.friendsEnabled or brokers.guildEnabled
		local registered = brokers.layout == "integrated" or enabled
		if brokers.companionLoaded ~= (brokers.layout == "companion" and enabled)
			or (BetterFriendlist:GetModule("Broker") ~= nil) ~= registered
			or (BetterFriendlist:GetModule("GuildBroker") ~= nil) ~= registered then
			measurement.invalid = "Broker modules do not match the prepared layout and settings"
			Finish()
			return
		end
	end
	local previous = measurement.brokers
	if previous and (previous.layout ~= brokers.layout or previous.friendsEnabled ~= brokers.friendsEnabled
		or previous.guildEnabled ~= brokers.guildEnabled or previous.companionLoaded ~= brokers.companionLoaded
		or measurement.style ~= style or measurement.theme ~= theme) then
		measurement.invalid = "Style, theme or broker setup changed between startup samples"
		Finish()
		return
	end
	measurement.style, measurement.theme, measurement.brokers = style, theme, brokers
	return (measurement.startups or 0) + 1
end

local function BeginWindowWorkload()
	measurement.status = "waiting-to-open-round-1"
	SLASH_BFLWINDOWPROBE1 = "/bflwindowprobe"
	SlashCmdList.BFLWINDOWPROBE = function()
		if not ready or measurement.complete then return end
		if Shown() or BetterFriendlistSettingsFrame and BetterFriendlistSettingsFrame:IsShown() then
			Say("Bitte beide Fenster schließen und /bflwindowprobe erneut eingeben.")
			return
		end
		if InCombatLockdown and InCombatLockdown() then
			Say("Bitte /bflwindowprobe außerhalb des Kampfes eingeben.")
			return
		end
		if type(Perfy_Running) == "function" and Perfy_Running() then
			Say("Bitte zuerst den laufenden Perfy-Trace anhalten.")
			return
		end
		ShowBetterFriendsFrame(1)
	end
	ready = true
	Say(("%s (%s). Bitte /bflwindowprobe eingeben."):format(run.buildKey, run.id:sub(1, 8)))
end

local function FinishStartupSample(index)
	measurement.startups = index
	local repeats = run.startupRepeats or 1
	if index == repeats then
		if startupViews then
			measurement.status = "waiting-for-view-workload"
			ns.BeginViewWorkload(measurement, Finish, ReadMemory, Say)
		elseif startupWindow then
			BeginWindowWorkload()
		else
			Finish()
		end
	else
		measurement.status = "waiting-for-next-startup"
		Say(("Startmessung %d/%d abgeschlossen. Bitte /reload."):format(index, repeats))
	end
end

local function CaptureStartupMemory(style, theme)
	local index = StartupIndex(style, theme)
	if not index then return end
	local phase = "startup" .. index
	Sample(phase)
	Sample(phase .. "-gc", true)
	FinishStartupSample(index)
end

local function HasTocMarks(positions)
	local previous
	for _, mark in ipairs(run.tocMarks or {}) do
		local position = positions[mark]
		if not position or previous and position < previous then
			measurement.invalid = "Missing or out-of-order startup TOC mark: " .. mark
			Finish()
			return false
		end
		previous = position
	end
	return true
end

local function AddOnKiB(name)
	local ok, kib = pcall(GetAddOnMemoryUsage, name)
	if ok and type(kib) == "number" then return kib end
end

local function ReadRetained(phase)
	local collected = pcall(collectgarbage, "collect")
	local heapOK, luaKiB = pcall(collectgarbage, "count")
	local refreshed = pcall(UpdateAddOnMemoryUsage)
	local mainKiB = refreshed and AddOnKiB("BetterFriendlist")
	local brokerKiB = refreshed and run.brokerLayout ~= "integrated" and AddOnKiB("BetterFriendlist_Brokers")
	local mainActive, mainLoaded = C_AddOns.IsAddOnLoaded("BetterFriendlist")
	return {
		phase = phase, gc = collected, luaKiB = heapOK and luaKiB or nil,
		mainKiB = mainKiB or nil, brokerKiB = brokerKiB or nil,
		mainActive = mainActive, mainLoaded = mainLoaded,
	}
end

local function HasModernStartupMark(style, positions)
	if (style == "modern" or style == "table") and not positions["style-init-end"] then
		measurement.invalid = "The Modern layout did not reach its startup checkpoint"
		Finish()
		return false
	end
	return true
end

local function StoreStartupRetained(index, samples)
	local settled = samples[#samples]
	if not (settled.gc and settled.mainLoaded and settled.mainKiB and settled.mainKiB > 0) then
		measurement.invalid = "Could not read the BetterFriendlist footprint after garbage collection"
		Finish()
		return false
	end
	if measurement.brokers.companionLoaded and not (settled.brokerKiB and settled.brokerKiB > 0) then
		measurement.invalid = "Could not read the loaded broker companion footprint after garbage collection"
		Finish()
		return false
	end
	measurement.retained = measurement.retained or {}
	measurement.retained[index] = samples
	return true
end

local function CaptureStartupTiming(style, theme)
	local index = StartupIndex(style, theme)
	if not index then return end
	for _, mark in ipairs({ "toc-start", "toc-end", "core-init-start", "core-init-end", "modules-init-start",
		"modules-init-end", "core-login-start", "core-login-end", "loading-screen-disabled", "frame-1", "frame-2" }) do
		if not startupMarks[mark] then
			measurement.invalid = "Missing startup timing mark: " .. mark
			Finish()
			return
		end
	end
	if not HasTocMarks(startupMarks) then return end
	if startupCombined and not startupWindow and not HasModernStartupMark(style, startupMarks) then return end

	local start = startupMarks["toc-start"]
	for mark, timestamp in pairs(startupMarks) do
		startupMarks[mark] = (timestamp - start) * 1000
	end
	-- Combined mode collects once, after all startup timing marks have been recorded.
	if startupCombined and not StoreStartupRetained(index, { ReadRetained("settled") }) then return end
	if startupWindow then
		local total, addOns = ReadMemory()
		if run.familyCount then
			local found = 0
			for _ in pairs(addOns) do found = found + 1 end
			if found ~= run.familyCount or (addOns.BetterFriendlist_Brokers ~= nil) ~= (run.brokerLayout == "companion") then
				measurement.invalid = ("Expected %d BetterFriendlist folders with %s brokers, found %d"):format(
					run.familyCount, run.brokerLayout, found)
				Finish()
				return
			end
		end
		if run.lodComparison then
			measurement.lodComparison = true
			for name, info in pairs(addOns) do
				if info.loaded and (name == "BetterFriendlist_DeferredViews" or name == "BetterFriendlist_Interactions"
					or name == "BetterFriendlist_Settings" or name == "BetterFriendlist_Tools") then
					measurement.invalid = "Unexpected addon at startup: " .. name
					Finish()
					return
				end
			end
		end
		measurement.samples[#measurement.samples + 1] = {
			phase = "startup" .. index, kib = total, addOns = addOns, gc = true,
		}
	elseif startupViews then
		local total, addOns = ReadMemory()
		measurement.viewStartup = measurement.viewStartup or {}
		measurement.viewStartup[index] = { kib = total, addOns = addOns }
	end
	measurement.timings = measurement.timings or {}
	measurement.timings[index] = startupMarks
	FinishStartupSample(index)
end

local function CaptureStartupRetained(style, theme)
	local index = StartupIndex(style, theme)
	if not index then return end
	local positions = {}
	for position, sample in ipairs(startupMarks) do positions[sample.phase] = position end
	if not HasTocMarks(positions) or not HasModernStartupMark(style, positions) then return end
	startupMarks[#startupMarks + 1] = ReadRetained("settled")
	if StoreStartupRetained(index, startupMarks) then FinishStartupSample(index) end
end

local function WatchTrace()
	local attempts = 0
	local function CheckExport()
		attempts = attempts + 1
		if Perfy_Export and Perfy_Export.Trace and #Perfy_Export.Trace > 0 and not Perfy_Running() then
			Finish()
		elseif attempts >= 120 then
			measurement.invalid = "Perfy did not produce an export"
			Finish()
		else
			C_Timer.After(0.5, CheckExport)
		end
	end
	C_Timer.After(0.5, CheckExport)
end

local OnHide

local function WaitForWindowClose(current)
	if opening ~= current or measurement.complete then return end
	if not Shown() then
		OnHide()
	else
		C_Timer.After(0.25, function() WaitForWindowClose(current) end)
	end
end

local function OnFirstFrame(current)
	if opening ~= current or not Shown() then return end
	local roster = not settings and Roster()
	local workerPending = roster and roster.chunkedFriendsListUpdate
	if not current.firstMs and (settings or current.rosterMs or current.rosterReused or workerPending and #roster.friendsList > 0) then
		current.firstMs = (GetTimePreciseSec() - current.started) * 1000
	end
	if not current.firstMs or workerPending then
		if GetTimePreciseSec() - current.started < 20 then
			C_Timer.After(0, function() OnFirstFrame(current) end)
		else
			measurement.invalid = "The open path did not settle"
			if current.tracing then Perfy_Stop(); WatchTrace() else Finish() end
		end
		return
	end

	current.settledMs = (GetTimePreciseSec() - current.started) * 1000
	if peakTicker then
		peakTicker:Cancel()
		peakTicker = nil
		local total = ReadMemory()
		current.peakKiB = math.max(current.peakKiB, total)
	end
	if current.tracing then
		Perfy_Stop()
		WatchTrace()
		return
	end
	C_Timer.After(openSeconds, function()
		if opening == current and Shown() then
			current.canClose = true
			measurement.status = "waiting-to-close-round-" .. round
			if not traceMode and not Sample("open" .. round) then
				measurement.invalid = "Forced collection is unavailable"
				Finish()
				return
			end
			if startupWindow then
				HideBetterFriendsFrame()
			else
				Say("Bitte das Fenster schließen.")
			end
			WaitForWindowClose(current)
		end
	end)
end

OnHide = function()
	local current = opening
	if not current or measurement.complete then return end
	opening = nil
	if peakTicker then peakTicker:Cancel(); peakTicker = nil end
	if current.tracing then
		if not current.settledMs then
			measurement.invalid = "Window closed before the trace settled"
			Perfy_Stop()
			WatchTrace()
		end
		return
	end
	if not current.canClose then
		measurement.invalid = "Window closed before the open checkpoint"
		Finish()
		return
	end
	measurement.status = "settling-closed-round-" .. round
	Say("Fenster geschlossen. Der nächste Messpunkt läuft automatisch.")
	local hideDeadline = GetTimePreciseSec() + 10
	local function SampleClosed()
		if Shown() then
			measurement.invalid = "Window reopened before the closed checkpoint"
			Finish()
			return
		end
		local roster = not settings and Roster()
		if forceGC and roster and roster.chunkedFriendsListUpdate and GetTimePreciseSec() < hideDeadline then
			C_Timer.After(0.25, SampleClosed)
			return
		end
		if forceGC and roster and roster.chunkedFriendsListUpdate then
			measurement.invalid = "The roster worker did not settle after closing"
			Finish()
			return
		end
		if not traceMode and not Sample("closed" .. round) then
			measurement.invalid = "Forced collection is unavailable"
			Finish()
			return
		end
		if round == 2 then
			if run.socialTabs then
				measurement.status = "opening-social-tabs"
				ns.BeginSocialTabs(measurement, Finish, Sample, Say)
			else
				Finish()
			end
		else
			ready = true
			measurement.status = "waiting-to-open-round-2"
			if startupWindow then
				SlashCmdList.BFLWINDOWPROBE()
			else
				Say("Bitte dasselbe Fenster erneut öffnen.")
			end
		end
	end
	C_Timer.After(closedSeconds, SampleClosed)
end

local observedWindow
function BFLMemoryProbeMark(phase, marker)
	if phase == "bundle-loaded" then
		observedBuild = marker
		return
	end
	if startupViews and phase == "view-selected" then
		if ns.ObserveView then ns.ObserveView(marker) end
		return
	end
	if startupTiming and not (startupWindow and (phase == openMark or phase == "roster-complete" or phase == "roster-reused")) then
		startupMarks[phase] = GetTimePreciseSec()
		if startupCombined and type(Perfy_Running) == "function" and Perfy_Running() then
			startupTraceActive = true
		end
		return
	end
	if startupRetained then
		local saved = BFLMemoryProbeExport
		if not (saved and saved.id == run.id and saved.complete) then
			startupMarks[#startupMarks + 1] = ReadRetained(phase)
		end
		return
	end
	if phase == "roster-complete" then
		if opening and not settings and not opening.rosterMs and not opening.settledMs then
			opening.rosterMs = (GetTimePreciseSec() - opening.started) * 1000
		end
		return
	end
	if phase == "roster-reused" then
		if opening and not settings and not opening.settledMs then opening.rosterReused = true end
		return
	end
	if phase ~= openMark or not ready or Shown() then return end
	ready = false
	round = round + 1
	measurement.status = "opening-round-" .. round
	local current = {
		started = GetTimePreciseSec(),
		rosterEventsAtOpen = counters.list + counters.info + counters.online + counters.offline + counters.reconnect,
	}
	opening = current
	measurement.rounds[round] = current
	current.tracing = (run.mode == "First" and round == 1) or (run.mode == "Warm" and round == 2)
	if current.tracing and not Perfy_Start(20) then
		measurement.invalid = "Perfy was already recording"
		Finish()
		return
	end
	if run.mode == "Peak" then
		current.peakKiB = measurement.samples[#measurement.samples].kib
		local ticker = C_Timer.NewTicker(0.25, function()
			local total = ReadMemory()
			current.peakKiB = math.max(current.peakKiB, total)
		end)
		peakTicker = ticker
	end
	C_Timer.After(0, function()
		local window = _G[windowName]
		if not window or not Shown() then
			if peakTicker then peakTicker:Cancel(); peakTicker = nil end
			measurement.invalid = "The measured entry point did not open the window"
			if current.tracing then Perfy_Stop(); WatchTrace() else Finish() end
			return
		end
		if window ~= observedWindow then window:HookScript("OnHide", OnHide); observedWindow = window end
		OnFirstFrame(current)
	end)
end

local eventKeys = {
	BN_FRIEND_LIST_SIZE_CHANGED = "list", BN_FRIEND_INFO_CHANGED = "info",
	BN_FRIEND_ACCOUNT_ONLINE = "online", BN_FRIEND_ACCOUNT_OFFLINE = "offline",
	BN_CONNECTED = "reconnect", BN_DISCONNECTED = "reconnect",
	FRIENDLIST_UPDATE = "list", GROUP_ROSTER_UPDATE = "list",
}
local frame = CreateFrame("Frame")
for event in pairs(eventKeys) do frame:RegisterEvent(event) end
frame:RegisterEvent("LOADING_SCREEN_DISABLED")
if startupSeries then frame:RegisterEvent("PLAYER_ENTERING_WORLD") end
local reloadingUi
frame:SetScript("OnEvent", function(_, event, ...)
	if event == "PLAYER_ENTERING_WORLD" then
		reloadingUi = select(2, ...) == true
		return
	end
	if eventKeys[event] then
		local key = eventKeys[event]
		counters[key] = counters[key] + 1
		return
	end
	if loadScreenReady then return end
	loadScreenReady = true
	if startupTiming then
		BFLMemoryProbeMark("loading-screen-disabled")
	end
	-- SavedVariables are available by this event. Preserve a finished capture
	-- across its saving reload, and persist the new run even if it is interrupted.
	local saved = BFLMemoryProbeExport
	local sameRun = saved and saved.id == run.id
	if sameRun and saved.complete then return end
	if startupSeries and not reloadingUi then
		Say("Die Startmessung beginnt mit /reload.")
		return
	end
	local _, build = GetBuildInfo()
	local locale = GetLocale()
	measurement = startupSeries and sameRun and saved or {
		id = run.id, buildKey = run.buildKey, mode = run.mode, scenario = run.scenario,
		client = build, locale = locale, samples = {}, rounds = {},
		startupSettleSeconds = (startupRetained or startupCombined) and startupSeconds or nil,
	}
	measurement.status = "waiting-for-startup-checkpoint"
	measurement.observedBuild = observedBuild
	BFLMemoryProbeExport = measurement
	if not startupTiming then Say(("%s (%s) – Messlauf gestartet."):format(run.buildKey, run.id:sub(1, 8))) end
	if observedBuild ~= run.id then
		measurement.invalid = "The BetterFriendlist build marker differs from this probe"
		Say("Der geladene BetterFriendlist-Build passt nicht zum Messlauf.")
		Finish()
		return
	end
	if measurement.client ~= build or measurement.locale ~= locale then
		measurement.invalid = "Client build or locale changed between startup samples"
		Finish()
		return
	end
	if traceMode and type(Perfy_Running) ~= "function" then
		measurement.invalid = "Perfy is unavailable"
		Finish()
		return
	end
	if run.mode == "Startup" then WatchTrace(); return end
	local function CaptureCheckpoint()
		if Shown() or BetterFriendlistSettingsFrame and BetterFriendlistSettingsFrame:IsShown() then
			measurement.invalid = "A BetterFriendlist window is already open"
			Finish()
			return
		end
		if startupTraceActive or (not traceMode and type(Perfy_Running) == "function" and Perfy_Running()) then
			measurement.invalid = "A Perfy recording overlapped the measurement"
			Finish()
			return
		end
		local ui = BetterFriendlist and BetterFriendlist:GetModule("FriendsUI")
		local style = ui and ui:GetEffectiveStyle()
		local theme = BetterFriendlistDB and BetterFriendlistDB.theme
		if startupOnly then CaptureStartupMemory(style, theme); return end
		if startupWindow and measurement.startups == (run.startupRepeats or 1) then
			if StartupIndex(style, theme) then BeginWindowWorkload() end
			return
		end
		if startupViews and measurement.startups == (run.startupRepeats or 1) then
			if StartupIndex(style, theme) then
				ns.BeginViewWorkload(measurement, Finish, ReadMemory, Say)
			end
			return
		end
		if startupTiming then CaptureStartupTiming(style, theme); return end
		if startupRetained then CaptureStartupRetained(style, theme); return end
		measurement.style, measurement.theme = style, theme
		if not traceMode and not Sample("startup") then
			measurement.invalid = "Forced collection is unavailable"
			Finish()
			return
		end
		ready = true
		measurement.status = "waiting-to-open-round-1"
		Say(settings and "Bitte jetzt die Settings öffnen." or "Bitte jetzt die Freundesliste öffnen.")
	end
	if startupTiming then
		frame:SetScript("OnUpdate", function(self)
			if not startupMarks["frame-1"] then
				BFLMemoryProbeMark("frame-1")
				return
			end
			BFLMemoryProbeMark("frame-2")
			self:SetScript("OnUpdate", nil)
			if startupCombined then
				C_Timer.After(startupSeconds, CaptureCheckpoint)
			else
				CaptureCheckpoint()
			end
		end)
	else
		C_Timer.After(startupSeconds, CaptureCheckpoint)
	end
end)
