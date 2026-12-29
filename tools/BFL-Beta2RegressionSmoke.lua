-- Lua 5.4. Exercise beta regressions without a client or live SavedVariables.
local root = arg[1] or "."
local function read(path)
	local file = assert(io.open(root .. "/" .. path, "r"))
	local source = file:read("a")
	file:close()
	return source
end
local function part(path, first, last)
	local source = read(path)
	local start = assert(source:find(first, 1, true), first)
	return source:sub(start, assert(source:find(last, start + #first, true), last) - 1)
end
local function run(source, env)
	return assert(load(source, "fixture", "t", setmetatable(env, { __index = _G })))()
end
local count, failed = 0, 0
local function test(name, fn)
	count = count + 1
	local ok, err = pcall(fn)
	if not ok then
		failed = failed + 1
		io.stderr:write(name, "  ", tostring(err), "\n")
	end
end

local settings = "BetterFriendlist_Settings/Modules/"
test("own character preview accepts only frame scripts", function()
	local source = part("BetterFriendlist_DeferredViews/FriendsListPresentation.lua",
		"local frame = frames[template]", "widgets[index] = frame")
	for _, own in ipairs({ true, false }) do
		local env = { frames = {}, template = "sample", data = { selfExample = own } }
		env.CreateFrame = function(kind)
			local frame = { EnableMouse = function(_, value) assert(not value) end }
			function frame:SetScript(name, value)
				assert(value == nil)
				assert(kind == "Button" or (name ~= "OnClick" and name ~= "OnDoubleClick"))
				self[name] = true
			end
			return frame
		end
		run(source, env)
		local row = env.frames.sample
		assert(row.OnEnter and row.OnLeave and (row.OnClick == true) == not own)
	end
end)

test("own row follows the option while its help is active", function()
	local source = part(settings .. "LegacySettingsReview.lua", "local tableView = GetTableSampleView(data)", "local note = filterNote")
	local db = { Get = function(self, key) assert(key == "showSelfInFriendsList") return self.enabled end }
	local review = { route = "rows" }
	for _, guide in ipairs({ true, false }) do
		review.guideEntry = guide and { [4] = { selfExample = true } } or nil
		for _, enabled in ipairs({ false, true, false }) do
			db.enabled = enabled
			local friend = { uid = "other" }
			local data = { friend }
			run(source, { db = db, self = review, data = data, GetTableSampleView = function() end })
			assert(#data == (enabled and 2 or 1) and data[#data] == friend, "help forced a disabled self row")
			if enabled then assert(data[1].selfExample) end
		end
	end
end)

test("only the enabled comparison shows the self row above an ordinary friend", function()
	local source = part(settings .. "LegacySettingsReview.lua", "local data = { friends[guide.friend or 1] }", "if guide.titleFriend then")
	local friend = { uid = "other" }
	local env = { friends = { friend }, guide = { selfExample = true } }
	for _, value in ipairs({ false, true }) do
		env.value = value
		local data = run(source .. "return data", env)
		assert(#data == (value and 2 or 1) and data[#data] == friend, "comparison ignored the selected state")
		if value then assert(data[1].selfExample) end
	end
end)

test("settings XML can load before the friends window exists", function()
	local xml = read("BetterFriendlist_Settings/BetterFriendlist_Settings.xml")
	local rootFrame = assert(xml:match('<Frame%s+name="BetterFriendlistSettingsFrame"[^>]+>'))
	assert(rootFrame:find('parent="UIParent"', 1, true), "detached XML references a missing parent")
	assert(rootFrame:find('hidden="true"', 1, true), "do not show until attachment has been applied")
end)

test("reattaching cold detached settings opens the friends window on demand", function()
	local source = part("Modules/FrameSettings.lua", "local detached = not self:IsSettingsWindowDetached()", "self:RefreshSettingsWindowControls(frame)")
	local db = { Set = function(self, key, value) assert(key == "settingsWindowDetached") self.detached = value end }
	local opens, anchors, allowed = 0, 0, true
	local env = { db = db, self = { IsSettingsWindowDetached = function() return true end } }
	local settingsUI = { RefreshVisibleWindowAnchor = function()
		assert(env.BetterFriendsFrame and env.BetterFriendsFrame:IsShown(), "attached without a visible owner")
		anchors = anchors + 1
	end }
	env.BFL = { GetModule = function() return settingsUI end }
	env.ShowBetterFriendsFrame = function()
		opens = opens + 1
		if not allowed then return false end
		env.BetterFriendsFrame = { IsShown = function() return true end }
	end
	run(source, env)
	assert(opens == 1 and anchors == 1 and db.detached == false)
	run(source, env)
	assert(opens == 1 and anchors == 2, "visible owner was opened again")
	env.BetterFriendsFrame, db.detached, allowed = nil, true, false
	run(source, env)
	assert(db.detached and anchors == 2, "blocked opening must keep detached mode")
end)

test("raid settings refresh tolerates an unloaded window", function()
	local body = part("BetterFriendlist_Settings/Modules/SettingsTabs.lua", "function Settings:RefreshRaidTab()", "\nend\n")
	local frame, calls, checks = {}, 0, 0
	local env = { BFL = { GetModule = function() return frame end } }
	for callback in body:gmatch('local RaidFrame = BFL:GetModule%("RaidFrame"%)%s*if [^\n]+%s*RaidFrame:UpdateAllMemberButtons%(%)%s*end') do
		run(callback, env)
		frame.UpdateAllMemberButtons = function() calls = calls + 1 end
		run(callback, env)
		frame.UpdateAllMemberButtons = nil
		checks = checks + 1
	end
	assert(checks >= 3 and calls == checks)
end)

test("docked settings create the parent before loading the review", function()
	local settings, detached, parent = {}, false, false
	local layout = { IsSettingsWindowDetached = function() return detached end }
	local env = { Settings = settings, BFL = { GetModule = function() return layout end,
		EnsureFriendsWindow = function() parent = true end } }
	function settings:LoadReview() assert(parent ~= detached) end
	run(part("Modules/Settings.lua", "function Settings:ShowLegacy(", "function Settings:ShowLegacyReview"), env)
	settings:ShowLegacy()
	detached, parent = true, false
	settings:ShowLegacy()
	local fit = part("Modules/FrameSettings.lua", "local parentRatio = (frame:GetParent() or UIParent)", "local preferredScale")
	assert(run(fit .. "return parentRatio", { frame = { GetParent = function() end },
		UIParent = { GetEffectiveScale = function() return 0.8 end } }) == 1)
end)

test("older clients read the unavailable reason from the addon locale", function()
	local ui = { IsModernStyleSelectable = function() return false end }
	run(part("Modules/FriendsUI.lua", "function FriendsUI:GetModernUnavailableReason(", "function FriendsUI:GetRequestedStyle("),
		{ FriendsUI = ui, BFL = { L = { SETTINGS_FRIENDS_UI_MODERN_UNAVAILABLE = "Unavailable" } } })
	assert(ui:GetModernUnavailableReason() == "Unavailable")
end)

test("Enter and Escape use the last save", function()
	local box, saved, writes = { text = "%name%" }, nil, 0
	function box:SetText(value) self.text = value end
	function box:GetText() return self.text end
	function box:ClearFocus() self:OnEditFocusLost() end
	run(part("Modules/SettingsComponents.lua", 'BindBuildScript(inputBox, "OnEnterPressed"', "holder.Label = label"), {
		initialValue = box.text, inputBox = box, callback = function(text) saved, writes = text, writes + 1 end,
		BindBuildScript = function(target, key, fn) target[key] = fn end,
	})
	box:SetText("%character%")
	box:OnEnterPressed()
	box:SetText("%zone%")
	box:OnEscapePressed()
	assert(saved == "%character%" and box.text == saved and writes == 1, tostring(saved) .. " writes " .. writes)
end)

test("only explicit migration choices write groups", function()
	local dialogs, migrations = {}, 0
	local owner = { MigrateFriendGroups = function() migrations = migrations + 1 end }
	run(part(settings .. "SettingsPanel.lua", "function Settings:ShowMigrationDialog()", "-- Debug: Print database"), {
		Settings = owner, StaticPopupDialogs = dialogs, StaticPopup_Show = function() end,
		L = { DIALOG_MIGRATE_BTN2 = "Only", DIALOG_MIGRATE_BTN3 = "Cancel" },
	})
	owner:ShowMigrationDialog()
	local dialog = dialogs.BETTERFRIENDLIST_MIGRATE_FRIENDGROUPS
	if dialog.OnCancel then dialog.OnCancel(nil, nil, "clicked") end
	assert(migrations == 0 and dialog.button2 == "Cancel", "Escape starts a migration")
	assert(dialog.button3 == "Only")
	dialog.OnAlt()
	assert(migrations == 1)
end)

test("reused settings controls become available again", function()
	local comp, host = {}, {}
	local env = setmetatable({ wipe = function(t) for k in pairs(t) do t[k] = nil end end }, { __index = _G })
	assert(load(read(settings .. "ControlReuse.lua"), "reuse", "t", env))("Settings", { BFL = { SettingsComponents = comp } })
	local function create()
		return {
			GetParent = function() return host end, ClearAllPoints = function() end, Show = function() end,
			SetAlpha = function(self, alpha) self.alpha = alpha end,
			SetEnabled = function(self, value) self.enabled = value end,
			Enable = function(self) self.enabled = true end,
		}
	end
	local function build(role, kind)
		return comp:BuildFrame(role, kind, nil, host, nil, create)
	end
	comp:BeginControlBuild(host)
	local row = build("CreateDropdown.holder", "Frame")
	row.BFL_SettingDisabled, row.alpha = true, 0.5
	local dropdown = build("dropdown", "DropdownButton")
	comp:TrackBuiltDropdown(dropdown)
	dropdown.enabled = false
	local input = build("CreateInput.inputBox", "EditBox")
	input.enabled = false
	local check = build("CreateDoubleCheckbox.leftCheck", "CheckButton")
	check.enabled = false
	comp:FinishControlBuild(host)
	comp:BeginControlBuild(host)
	assert(build("CreateDropdown.holder", "Frame") == row and row.alpha == 1 and not row.BFL_SettingDisabled)
	assert(build("dropdown", "DropdownButton").enabled)
	assert(build("CreateInput.inputBox", "EditBox").enabled)
	assert(build("CreateDoubleCheckbox.leftCheck", "CheckButton").enabled)
end)

-- C3. Paired controls own their labels. A template or skin can have other
-- text regions that are not ready for SetText, including on a reused frame.
for _, classic in ipairs({ false, true }) do
	test("paired checkbox labels on " .. (classic and "Classic" or "Mainline"), function()
		local bfl = { IsClassic = classic, GetModule = function() end, L = {} }
		local function noop() end
		local function unexpected() error("Font not set on native checkbox region") end
		local env = setmetatable({ wipe = function(t) for k in pairs(t) do t[k] = nil end end }, { __index = _G })
		function env.CreateFrame(kind, _, parent, template)
			local scripts = {}
			local frame = {
				GetParent = function() return parent end, GetWidth = function() return 0 end,
				SetPoint = noop, ClearAllPoints = noop, SetHeight = noop, Enable = noop, Show = noop,
				SetScript = function(_, event, handler) scripts[event] = handler end,
				GetScript = function(_, event) return scripts[event] end,
				SetChecked = function(self, checked) self.checked = checked end,
				GetChecked = function(self) return self.checked end,
				CreateFontString = function()
					return { SetJustifyH = noop, ClearAllPoints = noop, Show = noop,
						SetText = function(self, text) self.text = text end }
				end,
			}
			if kind == "CheckButton" then
				assert(template == (classic and "InterfaceOptionsCheckButtonTemplate" or "SettingsCheckboxTemplate"))
				if classic then
					frame.Text = { Hide = function(self) self.hidden = true end, SetText = unexpected }
				end
				frame.SetText = function() error("Unexpected native button text write") end
				frame.GetRegions = function() return { GetObjectType = function() return "FontString" end, SetText = unexpected } end
			end
			return frame
		end
		local function loadModule(path, owner)
			assert(load(read(path), path, "t", env))("BetterFriendlist", owner)
		end
		loadModule("Modules/SettingsComponents.lua", bfl)
		loadModule(settings .. "ControlReuse.lua", { BFL = bfl })
		loadModule(settings .. "AdvancedControls.lua", { BFL = bfl })
		local comp, host, previous = bfl.SettingsComponents, {}
		for pass = 1, 2 do
			local clicked
			comp:BeginControlBuild(host)
			local row = comp:CreateDoubleCheckbox(host,
				{ label = "Class " .. pass, initialValue = true, callback = function(v) clicked = v end },
				{ label = "Faction " .. pass, initialValue = false })
			comp:FinishControlBuild(host)
			assert(not previous or previous == row)
			previous = row
			assert(row.BFL_SettingGridLabels[1].text == "Class " .. pass and row.BFL_SettingGridLabels[2].text == "Faction " .. pass)
			assert(row.LeftCheckbox.checked and not row.RightCheckbox.checked)
			row.LeftCheckbox:GetScript("OnClick")(row.LeftCheckbox)
			assert(clicked, "Pooled checkbox kept an obsolete callback")
			if classic then
				for _, check in ipairs({ row.LeftCheckbox, row.RightCheckbox }) do
					assert(check.Text.hidden, "Native checkbox label still visible")
					check.Text.hidden = false
				end
			end
		end
	end)
end

local fixture = assert(load(part("tools/BFL-SettingsReliabilitySmoke.lua", "local root =", "-- Test the deployed settings paths.")
	.. "\nreturn BFL, env", "isolated profile", "t", _G))
test("old name presets migrate once", function()
	local bfl, env = fixture()
	local db = bfl.modules.DB
	env.BetterFriendlistDB = { nameDisplayFormat = "%character%" }
	db:Initialize()
	assert(db:Get("nameFormatPreset") == "character")
	db:Set("nameFormatPreset", "default")
	db:Initialize()
	assert(db:Get("nameFormatPreset") == "default", db:Get("nameFormatPreset"))
end)
test("deleted group loses visual and expansion overrides", function()
	local bfl, env = fixture()
	local data = env.BetterFriendlistDB
	data.customGroups.test = {}
	data.groupOrder = { "test", "other", "test" }
	data.groupColors = { test = {}, other = {} }
	data.groupStates.test = true
	bfl.modules.DB:DeleteCustomGroup("test")
	assert(table.concat(data.groupOrder) == "other")
	assert(not data.groupColors.test and not data.groupStates.test and data.groupColors.other)
end)
test("no profile writes from disabled private notes", function()
	local bfl = fixture()
	local memory = bfl.modules.ContactMemory
	function memory:IsEnabled() return false end
	function memory:UpsertContact() error("hover persisted an identity") end
	memory:GetTooltipSummaryForFriend({ type = "bnet", battleTag = "Test#1234" }, false)
end)
test("private preview preserves UTF-8 boundaries", function()
	local bfl = fixture()
	local memory = bfl.modules.ContactMemory
	function memory:CanDisplayPrivateData() return true end
	function memory:GetContact() return { privateNote = ("界"):rep(90) } end
	local note = memory:GetTooltipSummary("test").note
	assert(utf8.len(note) and #note <= 260 and note:sub(-3) == "...")
end)

local registryCode = read("Modules/FilterSortRegistry.lua")
local filterEnv = { GetGuildInfo = function() return "Raiders" end, WOW_PROJECT_ID = 1 }
local bfl = { L = {}, GetModule = function() end, RegisterModule = function(_, _, module) return module end }
local matches, sort = assert(load(registryCode:gsub("return Registry%s*$", "") ..
	"\nreturn MatchesFilterFieldValue, CompareSortStep", "registry", "t", setmetatable(filterEnv, { __index = _G })))("BetterFriendlist", bfl)
test("guild condition checks available sources", function()
	assert(matches({ type = "wow", name = "A", connected = true }, "guild", "contains", "Raid"))
	assert(matches({ type = "bnet", gameAccountInfo = { clientProgram = "WoW", guildName = "Raiders" } }, "guild", "is", "Raiders"))
end)
test("WoW client includes direct friends", function()
	assert(matches({ type = "wow" }, "client", "is", "WoW"))
end)
test("mixed tag sources are independent", function()
	local row = { settingsSample = true, sampleTagSource = "blizzard custom" }
	assert(matches(row, "tagSource", "is", "custom") and matches(row, "tagSource", "in", { "blizzard" }))
	assert(not matches(row, "tagSource", "isnot", "blizzard") and not matches(row, "tagSource", "notin", { "custom" }))
end)
test("favorite sort respects direction", function()
	local a, b = { isFavorite = true }, { isFavorite = false }
	assert(sort({ field = "favorite", direction = "desc" }, a, b, {}) == true)
	assert(sort({ field = "favorite", direction = "asc" }, a, b, {}) == false)
end)

local function raidFixture(realArrangement)
	local events, preserve = {}, {}
	local owner = { L = { RAID_TOOLS_SPLIT_NO_SPACE = "No space", RAID_TOOLS_STATUS_INCOMPLETE = "Incomplete" } }
	function owner:RegisterModule(_, module) self.raid = module return module end
	function owner:GetModule(name)
		if name == "RaidTools" then return self.raid end
		if name == "DB" then return { Get = function(_, key, default)
			if key == "raidToolsPreserveGroups" then return preserve end
			return default
		end } end
	end
	owner.DebugPrint = function() end
	function owner:RegisterEventCallback(event, fn) events[event] = fn end
	local env = setmetatable({ UnitIsGroupLeader = function() return false end, IsInInstance = function() return false end, C_Timer = {
		NewTimer = function(_, fn) events.timeout = fn return { Cancel = function() end } end,
	} }, { __index = _G })
	local source = read("BetterFriendlist_SocialViews/Modules/RaidTools.lua")
	local start = assert(load(source .. [[
		return function(registerOnly)
			if registerOnly then pausedSortMode = "sort"; RegisterRaidProcessingEvents(); return end
			processing, pausedSortMode = true, "split"
			RegisterRaidProcessingEvents()
			ScheduleSafetyTimer()
		end
	]], "raid", "t", env))("BetterFriendlist", owner)
	local raid = owner.raid
	raid:Initialize()
	if not realArrangement then function raid:CanExecute() return true end end
	function raid:UpdateButtonStates() end
	function raid:UpdateStatusText(status) self.status = status end
	function raid:CollectRosterData()
		local units = {}
		for i = 1, 12 do units[i] = { name = string.char(i + 64), role = "DAMAGER", classID = 1, pos = 1 } end
		return units, { ALL = 12, DAMAGER = 12 }, { 12 }
	end
	if not realArrangement then function raid:StartArrangement(slots) self.started = slots end end
	return raid, events, start, preserve, env, owner
end

test("combat and timer callbacks resolve the local raid functions", function()
	local raid, events, start = raidFixture()
	start()
	events.PLAYER_REGEN_DISABLED()
	assert(raid.status, "combat did not stop processing")
end)
test("safety timer resolves the local delta processor", function()
	local _, events, start = raidFixture()
	start()
	events.timeout()
end)
for _, odds in ipairs({ true, false }) do
	test("split never dispatches an incomplete roster, odd/even " .. tostring(odds), function()
		local raid, _, _, preserve = raidFixture()
		preserve[4], preserve[5], preserve[6] = true, true, true
		raid:SplitGroups(odds)
		assert(not raid.started and raid.status == "No space", "partial layout dispatched")
		preserve[4] = nil
		raid:SplitGroups(odds)
		local seen, count = {}, 0
		for slot, unit in pairs(raid.started) do
			assert(slot <= 20 and not seen[unit.name])
			seen[unit.name], count = true, count + 1
		end
		assert(count == 12)
	end)
end

local function interruptedRaid(initial)
	local raid, events, start, preserve, env, owner = raidFixture(true)
	local roster = initial or { { "B", 1 }, { "A", 1 } }
	local now = 1
	env.InCombatLockdown = function() return events.inCombat == true end
	owner.IsActionRestricted = env.InCombatLockdown
	owner.IsPendingRaidRosterName = function(_, name) return not name or name == "Unknown" end
	owner.IsSecret = function() return false end
	env.IsInRaid = function() return true end
	env.UnitIsGroupLeader = function(unit) return unit == "player" end
	env.GetNumGroupMembers = function() return #roster end
	env.GetTime = function() return now end
	env.MAX_RAID_MEMBERS = 40
	env.GetRaidRosterInfo = function(index)
		local row = roster[index]
		if row then return row[1], 0, row[2] end
	end
	env.SetRaidSubgroup = function(index, group) roster[index][2] = group end
	env.C_Timer.After = function(_, fn) events.after = fn end
	function raid:CollectRosterData(maxGroup)
		local units = {}
		for _, row in ipairs(roster) do
			if row[2] <= maxGroup then units[#units + 1] = { name = row[1], role = "DAMAGER", classID = 1 } end
		end
		return units
	end
	start(true)
	raid:StartArrangement({ { name = "A" }, { name = "B" } })
	if initial then
		assert(roster[1][2] == 1 and roster[2][2] == 2, "expected an unfinished group move")
	else
		assert(roster[1][2] == 8, "member did not enter temporary group")
	end
	return raid, events, roster, function() now = 20 end, preserve
end

for _, change in ipairs({ "same", "replace", "new", "bench", "unknown", "preserve" }) do
	test("first-phase resume with roster change: " .. change, function()
		local raid, events, roster, _, preserve = interruptedRaid({ { "A", 2 }, { "B", 2 }, { "Bench", 7 } })
		events.PLAYER_REGEN_DISABLED()
		events.PLAYER_REGEN_ENABLED()
		if change == "replace" then roster[2][1] = "Replacement"
		elseif change == "new" then roster[4] = { "New", 2 }
		elseif change == "bench" then roster[3][1] = "NewBench"
		elseif change == "unknown" then roster[3][1] = "Unknown"
		elseif change == "preserve" then preserve[2] = true end
		events.after()
		if change == "same" then
			assert(roster[2][2] == 1 and roster[3][2] == 7, "unchanged plan did not resume")
		else
			assert(raid.status == "Incomplete" and roster[2][2] == 2 and roster[3][2] == 7,
				"automatically moved a changed roster")
		end
	end)
end
test("second combat before the resume timer keeps the temporary move", function()
	local raid, events, roster = interruptedRaid()
	events.PLAYER_REGEN_DISABLED()
	events.PLAYER_REGEN_ENABLED()
	local first = events.after
	events.after, events.inCombat = nil, true
	events.PLAYER_REGEN_DISABLED()
	first()
	assert(roster[1][2] == 8, "moved a member in combat")
	events.inCombat = false
	events.PLAYER_REGEN_ENABLED()
	assert(events.after, "lost the pending arrangement during the second combat")
	events.after()
	assert(roster[1][2] == 1 and raid.status ~= "Incomplete", "temporary group not recovered")
end)
test("short second combat restarts the entire roster settling delay", function()
	local raid, events, roster = interruptedRaid()
	events.PLAYER_REGEN_DISABLED()
	events.PLAYER_REGEN_ENABLED()
	local first = events.after
	events.PLAYER_REGEN_DISABLED()
	events.PLAYER_REGEN_ENABLED()
	roster[2][1] = "Unknown"
	first()
	assert(roster[1][2] == 8 and raid.status ~= "Incomplete", "old timer consumed the latest resume")
	roster[2][1] = "A"
	events.after()
	assert(roster[1][2] == 1, "fresh timer did not recover the member")
end)
test("resume includes the member temporarily in group eight", function()
	local raid, events, roster = interruptedRaid()
	events.PLAYER_REGEN_DISABLED()
	events.PLAYER_REGEN_ENABLED()
	events.after()
	assert(roster[1][2] == 1, "interrupted move left a member in group eight")
end)
test("second combat during recovery retains remaining temporary moves", function()
	local _, events, roster = interruptedRaid()
	events.timeout()
	assert(roster[1][2] == 8 and roster[2][2] == 8)
	for _ = 1, 2 do
		events.PLAYER_REGEN_DISABLED()
		events.PLAYER_REGEN_ENABLED()
		events.after()
	end
	assert(roster[1][2] == 1 and roster[2][2] == 1, "second interruption stranded a member")
end)
test("changed roster prevents stale resume", function()
	local raid, events, roster = interruptedRaid()
	events.PLAYER_REGEN_DISABLED()
	events.PLAYER_REGEN_ENABLED()
	roster[1][1] = "Replacement"
	events.after()
	assert(roster[1][2] == 8 and raid.status == "Incomplete")
end)
test("a timeout never reports successful completion", function()
	local raid, events, _, expire = interruptedRaid()
	expire()
	events.timeout()
	assert(raid.status == "Incomplete")
end)

local function raceFilters(flavor)
	local source = part("BetterFriendlist_DirectoryViews/WhoFrameRenderer.lua", "local WHO_RACES_ALLIANCE =", "-- Create the Search Builder UI")
	return run(source .. "\nreturn GetCompatibleClassesForRace, IsRaceAvailableInFlavor", {
		BFL = flavor, LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Krieger", PALADIN = "Paladin" },
		C_CreatureInfo = { GetRaceInfo = function(id) if id == 1 then return { raceName = "Mensch" } end end },
	})
end
test("localized Who results use the same class list", function()
	local classes = raceFilters({ IsClassicEra = true })
	assert(#classes("Mensch") == 2 and #classes("Human") == 2)
end)
test("legacy Who lists reflect the client", function()
	for _, flavor in ipairs({ { IsTBCClassic = true }, { IsWrathClassic = true } }) do
		local _, available = raceFilters(flavor)
		assert(available("Blood Elf") and available("Draenei") and not available("Pandaren") and not available("Worgen"))
	end
end)
test("Recent Allies uses both theme return values", function()
	local owner, color = {}, nil
	local header = { Text = { SetText = function() end, SetTextColor = function(_, value) color = value end },
		Background = { SetColorTexture = function() end } }
	local source = part("BetterFriendlist_Interactions/Modules/RecentAlliesView.lua", "function RecentAllies:InitializeHeader", "\nend\n")
	run(source .. "\nend", { RecentAllies = owner, BFL = { FriendsUI = { GetModernThemeColors = function()
		return { accent = { 0.3, 0.4, 0.5 } }, true
	end } }, IsModernSocialUIActive = function() return true end })
	owner:InitializeHeader(header, {})
	assert(color == 0.3)
end)

test("Raid Finder icon follows the LFG subtype, independently of localized text", function()
	local owner = {}
	local source = part("Modules/QuickJoin.lua", "function QuickJoin:ResolveQueueName(queue)", "\nend\n")
	run(source .. "\nend", { QuickJoin = owner, LFG_SUBTYPEID_DUNGEON = 1, LFG_SUBTYPEID_RAID = 2,
		LFG_SUBTYPEID_FLEXRAID = 3, SOCIAL_QUEUE_FORMAT_RAID = "Schlachtzug (%s)",
		GetLFGDungeonInfo = function(id) return "Test", 1, id end })
	for _, id in ipairs({ 1, 2, 3 }) do
		local title, raid = owner:ResolveQueueName({ queueData = { queueType = "lfg", lfgIDs = { id } } })
		assert(title and raid == (id ~= 1))
	end
end)

test("Classic scrolling uses one row step for the range and its callback", function()
	local roster = { classicScrollFrame = { GetHeight = function() return 360 end }, classicButtonPool = {},
		classicDisplayList = {}, settingsCache = {} }
	local step, last, callback
	local env = { BFL = { FriendsList = roster }, CLASSIC_COMPACT_BUTTON_HEIGHT = 24, CLASSIC_BUTTON_HEIGHT = 34,
		FauxScrollFrame_GetOffset = function() return 0 end, GetItemHeight = function(row) return row end,
		FauxScrollFrame_Update = function(_, total, shown, value) last, step = total - shown, value end,
		fauxScroll = { SetScript = function(_, _, fn) callback = fn end },
		FauxScrollFrame_OnVerticalScroll = function(_, offset, value) assert(offset / value == last) end }
	local render = part("BetterFriendlist_DeferredViews/FriendsListPresentation.lua", "local displayList = self.classicDisplayList or {}", "local yOffset = 0")
	local scroll = part("BetterFriendlist_DeferredViews/FriendsListWindow.lua", 'fauxScroll:SetScript("OnVerticalScroll"', "\n\tend")
	run(scroll, env)
	for i = 1, 20 do roster.classicButtonPool[i] = {} end
	for _, compact in ipairs({ true, false }) do
		roster.settingsCache.compactMode = compact
		for _, height in ipairs({ 24, 28, 41 }) do
			for i = 1, 50 do roster.classicDisplayList[i] = height end
			env.self = roster
			run(render, env)
			assert(last == 50 - math.floor(360 / height))
			callback({}, last * step)
		end
	end
end)

test("large broker fonts reserve space per line and hints follow the click setting", function()
	local path = "BetterFriendlist_Interactions/Modules/"
	local utils = { GetBrokerRowIconSize = function(settings) return settings.brokerFontSize end }
	local env = { BFL = { BrokerUtils = utils }, BrokerUtils = utils, GuildBroker = {}, Broker = {},
		FOOTER_HEIGHT = 160, FOOTER_HEIGHT_NO_HINTS = 65,
		C = function(_, s) return s end, L = function(key) return key end }
	run(part(path .. "BrokerTooltipLayout.lua", "function BrokerUtils.GetFooterLineExtra", "function BrokerUtils.AnchorFixedFooter"), env)
	run(part("Modules/Broker.lua", "function Broker:GetClickHint", "function Broker:FormatFilterCount"), env)
	run(part("Modules/GuildBroker.lua", "function GuildBroker:GetClickHint", "local function RunConfiguredLeftClickAction"), env)
	for _, guild in ipairs({ true, false }) do
		local source = part(path .. (guild and "GuildBrokerTooltip.lua" or "BrokerTooltip.lua"),
			"local function GetFooterHeight(", guild and "local function RenderFixedFooter" or "local function ShowBrokerTagSearch")
		local height, hint = run(source .. "\nreturn GetFooterHeight, " .. (guild and "FormatGuildBrokerClickHint" or "FormatBrokerClickHint"), env)
		for _, hints in ipairs({ true, false }) do
			local settings = { brokerFontSize = 12, brokerShowHints = hints, guildBrokerShowHints = hints }
			local normal = height(settings)
			settings.brokerFontSize = 24
			assert(height(settings) - normal == 12 * ((guild and 2 or 3) + (hints and 6 or 0)))
			assert(hint(settings):find("TOGGLE"))
			settings.brokerClickAction, settings.guildBrokerClickAction = "settings", "settings"
			assert(hint(settings):find("SETTINGS"))
			if not guild then
				settings.brokerClickAction = "friends"
				assert(hint(settings):find("FRIENDS"))
			end
		end
	end
end)

test("guild profession tooltip renders the addon locale on hover", function()
	local source = part("BetterFriendlist_DirectoryViews/GuildFrameRenderer.lua",
		'button.rowAction:SetScript("OnEnter"', 'button.rowAction:SetScript("OnLeave"')
	local action = { SetScript = function(self, name, fn) self[name] = fn end,
		GetParent = function() return { memberData = {} } end, icon = { SetAlpha = function() end } }
	local tooltip = { SetOwner = function() end, SetText = function(self, text) self.text = text end,
		Show = function(self) self.visible = true end }
	local view = {}
	local localized = assert(read("Locales/deDE.lua"):match('L%.GUILD_PROFESSION_VIEW_RECIPES = "([^"]+)"'))
	run(source, { button = { rowAction = action }, self = view, GameTooltip = tooltip,
		BFL = { L = { GUILD_PROFESSION_VIEW_RECIPES = localized } },
		GetMemberProfession = function() return "Schmiedekunst" end })
	action:OnEnter()
	assert(not tooltip.visible)
	view.professionFilterID = 164
	action:OnEnter()
	assert(tooltip.visible and tooltip.text == localized:format("Schmiedekunst"))
end)

test("collapsed guild groups do not trigger the empty state", function()
	local path = "BetterFriendlist_Interactions/Modules/GuildBrokerTooltip.lua"
	local source = part(path, "local function FilterMembers(", "local function GroupMembers(")
		.. part(path, "-- Apply filter (with self-exclusion)", "-- Apply sort")
		.. part(path, "-- Empty state", "ApplyBrokerFontToTooltip(tt, nil, settings)")
	local cell = { SetColSpan = function() end, SetJustifyH = function() end,
		SetText = function(self, text) self.text = text end }
	local env = { settings = {}, viewState = {}, displayedCount = 0, AddTooltipSeparator = function() end,
		tt = { AddRow = function() return { GetCell = function() return cell end } end },
		BFL = { BrokerUtils = { SizeSettingsComparisonCell = function() end } },
		L = function(key) return key end, C = function(_, text) return text end }
	env.members = { { online = true } }
	run(source, env)
	assert(not cell.text, "online member hidden by collapse")
	env.members = { { online = false } }
	run(source, env)
	assert(cell.text == "GUILD_BROKER_NO_MEMBERS_ONLINE", "no online matches")
end)

test("guild broker falls back to names when officer notes cannot be read", function()
	local source = part("BetterFriendlist_Interactions/Modules/GuildBrokerTooltip.lua",
		"if not canViewOfficer then", "local numColumns = #activeColumns")
	local columns = { { key = "Nickname" }, { key = "Name" }, { key = "OfficerNote" } }
	for _, selected in ipairs({ {}, { columns[3] }, { columns[1] } }) do
		local env = { columns = columns, activeColumns = selected, canViewOfficer = false }
		run(source, env)
		assert(#env.activeColumns == 1 and env.activeColumns[1] == (selected[1] == columns[1] and columns[1] or columns[2]))
	end
end)

test("diagnostics share their reply handler and respect account masking", function()
	local source = part("Core.lua", "local function Reply(text)", "function BFL:IsRegionMouseOver")
	local messages, calls, secret = {}, 0, {}
	local privacy = { IsActive = function() return false end, maskRealID = true }
	local env = { SlashCmdList = {}, BetterFriendlistDB = { friendGroups = { test = {} } },
		DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) messages[#messages + 1] = text end },
		BNGetNumFriends = function() return 1 end,
		BFL = { L = { STREAMER_MODE_TITLE = "hidden" }, StreamerMode = privacy, GetModule = function() end,
			IsSecret = function(_, value) return value == secret end, GetNumWoWFriends = function() return 0 end,
			FriendNotes = { IsReadableTable = function(v) return type(v) == "table" and v ~= secret end },
			GetBNetFriendInfo = function() calls = calls + 1; return { accountName = "Test", battleTag = secret, gameAccountInfo = secret } end } }
	run(part("Core.lua", "function BFL:SafeToString", "function BFL:ShowWhisperRestrictionError"), env)
	run(source:gsub("msg:lower%(%)%:trim%(%)", "msg:lower()"), env)
	local command = env.SlashCmdList.BETTERFRIENDLIST
	command("trace test")
	command("fixghosts")
	assert(messages[1] == "hidden" and messages[2] == "hidden" and calls == 0 and env.BetterFriendlistDB.friendGroups.test)
	privacy.maskRealID = false
	command("fixghosts")
	assert(not env.BetterFriendlistDB.friendGroups.test)
	command("trace test")
	assert(calls == 1 and messages[#messages]:find("TRACE COMPLETE"))
end)

assert(failed == 0, failed .. " of " .. count .. " regression cases failed")
io.write("Beta regression checks passed: ", count, "\n")
