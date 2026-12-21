local _, ns = ...
local shared = ns.run.sharedTabs and "BetterFriendlist_SocialViews"
local tabs = {
	{ id = "recruit_a_friend", label = "Recruit A Friend", frame = "RecruitAFriendFrame", addon = shared or "BetterFriendlist_RAFView" },
	{ id = "raid", label = "Raid", frame = "RaidFrame", addon = shared or "BetterFriendlist_RaidView" },
	{ id = "quick_join", label = "Quick Join", frame = "QuickJoinFrame", addon = shared or "BetterFriendlist_QuickJoinView" },
}

function ns.BeginSocialTabs(run, finish, sample, say)
	run.socialTabs = {}
	local ui = BetterFriendlist and BetterFriendlist:GetModule("FriendsUI")
	local frame = BetterFriendsFrame
	if not frame or not ui then
		run.invalid = "Friends window unavailable for the social tab workload"
		finish()
		return
	end

	local oldVisible, oldPopulated = ui.IsFriendTabVisible, ui.IsFriendTabPopulatedOnly
	local expectedLoaded = {}
	local function stop(reason)
		ui.IsFriendTabVisible, ui.IsFriendTabPopulatedOnly = oldVisible, oldPopulated
		run.invalid = reason
		if reason then say("Messlauf ungültig. Bitte /reload, um die Diagnose zu speichern.") end
		finish()
	end

	local function CheckLoadState()
		for _, tab in ipairs(tabs) do
			local loaded = C_AddOns.IsAddOnLoaded(tab.addon) == true
			if loaded ~= (expectedLoaded[tab.addon] == true) then return tab.label end
		end
	end

	local unexpectedTab = CheckLoadState()
	if unexpectedTab then
		stop(unexpectedTab .. " loaded during the Friends-only control")
		return
	end

	local function OpenTab(index)
		local tab = tabs[index]
		if not tab then
			if ns.run.lodComparison then
				ui.IsFriendTabVisible, ui.IsFriendTabPopulatedOnly = oldVisible, oldPopulated
				ns.BeginLodComparison(run, finish, sample, say)
			else
				stop()
			end
			return
		end
		if InCombatLockdown and InCombatLockdown() then
			stop("Combat started during the social tab workload")
			return
		end
		-- Native availability remains authoritative. Ignore only the saved visibility filter during this probe.
		ui.IsFriendTabVisible = function(self, id) return id == tab.id or oldVisible(self, id) end
		ui.IsFriendTabPopulatedOnly = function(self, id) return id ~= tab.id and oldPopulated(self, id) end
		if not ui:IsSectionAvailable(tab.id) or tab.id == "raid" and ui:IsStoryRaidTabRestricted() then
			run.socialTabs[tab.id] = { unavailable = true }
			say(tab.label .. " ist in diesem Client-Zustand nicht verfügbar.")
			OpenTab(index + 1)
			return
		end

		local started = GetTimePreciseSec()
		local ok, opened = pcall(ui.OpenSocialUISection, ui, tab.id)
		if not ok or not opened then stop("Could not open " .. tab.label); return end
		C_Timer.After(0, function()
			local pane = frame[tab.frame]
			if not pane or not pane:IsVisible() or ui:GetSelectedSection() ~= tab.id then
				stop(tab.label .. " did not render its selected pane")
				return
			end
			if shared or ns.run.socialTabsSeparated then expectedLoaded[tab.addon] = true end
			local unexpected = CheckLoadState()
			if unexpected then
				stop("Unexpected load state for " .. unexpected .. " after selecting " .. tab.label)
				return
			end
			run.socialTabs[tab.id] = { readyMs = (GetTimePreciseSec() - started) * 1000 }
			C_Timer.After(1, function()
				if not pane:IsVisible() or not sample(tab.id .. "-open") then
					stop("Missing open memory checkpoint for " .. tab.label)
					return
				end
				HideBetterFriendsFrame()
				C_Timer.After(1, function()
					if frame:IsVisible() or not sample(tab.id .. "-closed") then
						stop("Missing closed memory checkpoint for " .. tab.label)
						return
					end
					OpenTab(index + 1)
				end)
			end)
		end)
	end

	say("Freundeslisten-Kontrolle abgeschlossen. Die verfügbaren Tabs öffnen sich jetzt automatisch.")
	OpenTab(1)
end
