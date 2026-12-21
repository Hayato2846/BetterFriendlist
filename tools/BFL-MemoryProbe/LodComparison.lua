-- Only copied into the external Retail measurement addon. Use the public
-- loaders so the same sequence also works on the previous split layout.
local _, ns = ...
local steps = {
	{ "interactions", function(bfl) return bfl:LoadInteractions() end },
	{ "timezone", function(bfl)
		local zones = bfl:GetModule("FriendLocalTime"):GetTimeZones()
		return zones and zones:GetOffset("Europe/Berlin", 1767000000) == 60
	end },
	{ "tag", function(bfl) return bfl:GetWindow("FriendTagEditor") end },
	{ "icon", function(bfl) return bfl:GetWindow("IconSelector") end },
	{ "help", function(bfl) return bfl:GetWindow("HelpFrame") end },
	{ "settings", function(bfl) return bfl:LoadOnDemandAddOn(bfl.OPTIONS_ADDON) end },
	{ "cleanup", function(bfl) return bfl:GetWindow("NoteCleanupWizard") end },
	{ "directory", function(bfl) return bfl:LoadDirectoryViews() end },
}

function ns.BeginLodComparison(run, finish, sample, say)
	run.lodTimes = {}
	local function fail(reason)
		run.invalid = reason
		finish()
	end
	local function measure(index)
		local step = steps[index]
		if not step then finish(); return end
		if InCombatLockdown() then fail("Combat during companion comparison"); return end
		local id = step[1]
		run.status = "lod-" .. id
		local started = GetTimePreciseSec()
		local ok, loaded, reason = pcall(step[2], BetterFriendlist)
		run.lodTimes[id] = (GetTimePreciseSec() - started) * 1000
		if not ok or not loaded then
			fail("Companion load failed for " .. id .. " (" .. tostring(ok and reason or loaded) .. ")")
			return
		end
		-- End timing before waiting for callbacks, collecting and reading memory.
		C_Timer.After(0.5, function()
			if not sample("lod-" .. id) then fail("Missing GC checkpoint for " .. id); return end
			measure(index + 1)
		end)
	end
	say("Ladevergleich läuft. Bitte noch keine Fenster öffnen.")
	measure(1)
end
