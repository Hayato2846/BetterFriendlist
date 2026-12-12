local _, ns = ...

local views = {
	{ id = "table", label = "Table", frame = "ScrollFrame" },
	{ id = "who", label = "Who", frame = "WhoFrame" },
	{ id = "guild", label = "Gilde", frame = "GuildFrame" },
	{ id = "raid", label = "Raid", frame = "RaidFrame" },
	{ id = "quick_join", label = "Quick Join", frame = "QuickJoinFrame" },
}
local viewByID = {}
for _, view in ipairs(views) do viewByID[view.id] = view end

function ns.BeginViewWorkload(run, finish, readMemory, say)
	local active, openPending = false, false
	run.viewTimings = {}
	run.viewOrder = {}
	local frame, ui, restore

	local function stop(reason)
		active = false
		ns.ObserveView = nil
		SlashCmdList.BFLVIEWPROBE = nil
		run.invalid = reason
		if restore and not pcall(restore) and not run.invalid then
			run.invalid = "Could not restore the original interface style"
		end
		if run.invalid then say("Messlauf ungültig. Bitte /reload, um die Diagnose zu speichern.") end
		finish()
	end

	local function snapshot()
		if type(Perfy_Running) == "function" and Perfy_Running() then
			stop("A Perfy recording overlapped the view workload")
			return
		end
		if not pcall(collectgarbage, "collect") then
			stop("Forced collection is unavailable")
			return
		end
		local total, addOns = readMemory()
		return { kib = total, addOns = addOns }
	end

	local function remainingViews()
		local pending = {}
		for _, view in ipairs(views) do
			if not run.viewTimings[view.id] then pending[#pending + 1] = view.label end
		end
		return pending
	end

	local function prepareOpenSample()
		if run.viewOpen or openPending or #remainingViews() > 0 then return end
		openPending = true
		C_Timer.After(2, function()
			openPending = false
			if not active or not frame:IsVisible() then return end
			run.viewOpen = snapshot()
			if run.viewOpen then say("Ansichten erfasst. Bitte jetzt BetterFriendlist schließen.") end
		end)
	end

	SLASH_BFLVIEWPROBE1 = "/bflviews"
	SlashCmdList.BFLVIEWPROBE = function()
		if active then return end
		if InCombatLockdown and InCombatLockdown() then
			say("Bitte nach dem Kampf erneut /bflviews eingeben.")
			return
		end
		frame = BetterFriendsFrame
		ui = BetterFriendlist and BetterFriendlist:GetModule("FriendsUI")
		if not frame or not ui or not ui:IsTableStyleSelectable() then
			stop("Table is unavailable in this client or profile")
			return
		end
		if frame:IsVisible() then
			say("Bitte zuerst BetterFriendlist schließen und dann erneut /bflviews eingeben.")
			return
		end

		local getStyle, isVisible, populatedOnly = ui.GetRequestedStyle, ui.IsFriendTabVisible, ui.IsFriendTabPopulatedOnly
		restore = function()
			ui.GetRequestedStyle = getStyle
			ui.IsFriendTabVisible = isVisible
			ui.IsFriendTabPopulatedOnly = populatedOnly
			ui:ApplyEffectiveStyle("view-benchmark-restore")
		end
		-- Change the view for this session without writing a different saved style or tab layout.
		ui.GetRequestedStyle = function() return "table" end
		ui.IsFriendTabVisible = function(self, id)
			return viewByID[id] ~= nil or isVisible(self, id)
		end
		ui.IsFriendTabPopulatedOnly = function(self, id)
			return viewByID[id] == nil and populatedOnly(self, id)
		end
		for _, view in ipairs(views) do
			if view.id ~= "table" and not ui:IsSectionAvailable(view.id) then
				stop("The view is unavailable in this profile: " .. view.id)
				return
			end
		end
		if ui:IsStoryRaidTabRestricted() then
			stop("The Raid view is restricted in this instance")
			return
		end

		active = true
		local function observe(id, started)
			local view = viewByID[id]
			if not active or not view or run.viewTimings[id] then return end
			C_Timer.After(0, function()
				if not active or not frame:IsVisible() or run.viewTimings[id] then return end
				local selected = id == "table" and ui:IsTableActive() and ui:GetSelectedSection() == "friends"
					or ui:GetSelectedSection() == id
				local pane = frame[view.frame]
				if selected and pane and pane:IsVisible() then
					run.viewTimings[id] = (GetTimePreciseSec() - started) * 1000
					run.viewOrder[#run.viewOrder + 1] = id
					prepareOpenSample()
				end
			end)
		end
		ns.ObserveView = function(id) observe(id, GetTimePreciseSec()) end
		frame:HookScript("OnShow", function()
			if active then prepareOpenSample() end
		end)
		frame:HookScript("OnHide", function()
			if not active then return end
			if not run.viewOpen then
				local pending = remainingViews()
				say(#pending > 0 and ("Bitte noch öffnen: " .. table.concat(pending, ", ") .. ".")
					or "Bitte nochmal öffnen und auf die Aufforderung zum Schließen warten.")
				return
			end
			C_Timer.After(2, function()
				if not active or frame:IsVisible() then return end
				run.viewClosed = snapshot()
				if run.viewClosed then stop() end
			end)
		end)

		local started = GetTimePreciseSec()
		local ok, applied = pcall(ui.ApplyEffectiveStyle, ui, "view-benchmark")
		local tableView = BetterFriendlist:GetModule("TableView")
		if not ok or applied ~= true or not ui:IsTableActive() or not tableView then
			stop("The Table renderer did not initialize")
			return
		end
		ShowBetterFriendsFrame(1)
		observe("table", started)
		say("Table ist geöffnet. Bitte nacheinander Who, Gilde, Raid und Quick Join anklicken.")
	end

	say("Startmessung abgeschlossen. Bitte jetzt /bflviews eingeben.")
end
