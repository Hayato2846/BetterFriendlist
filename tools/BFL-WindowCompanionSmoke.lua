-- lua tools/BFL-WindowCompanionSmoke.lua <repo>
-- On-demand windows: companion packaging, the core loader, and skins that re-hook windows loaded later.
local root = arg[1] or "."
local checks = 0

local function check(condition, message)
	checks = checks + 1
	if not condition then
		error(message, 2)
	end
end

local function read(path)
	local file = assert(io.open(root .. "/" .. path, "rb"))
	local text = file:read("*a")
	file:close()
	return (text:gsub("\r\n", "\n"))
end

local function exists(path)
	local file = io.open(root .. "/" .. path, "rb")
	if file then
		file:close()
	end
	return file ~= nil
end

local function between(text, first, last)
	local s = assert(text:find(first, 1, true), "missing start marker: " .. first)
	local e = assert(text:find(last, s, true), "missing end marker: " .. last)
	return text:sub(s, e - 1)
end

local function Method(source, owner, name)
	local first = assert(source:find("function " .. owner .. ":" .. name .. "(", 1, true), owner .. ":" .. name)
	local last = source:find("\nfunction ", first + 1, true) or (#source + 1)
	return source:sub(first, last - 1)
end

local function LoadMethods(path, owner, names, env)
	local source = read(path)
	for _, name in ipairs(names) do
		assert(load(Method(source, owner, name), "@" .. path .. ":" .. name, "t", env))()
	end
end

-- hooksecurefunc stand-in that counts installs, so a hook installed twice is caught.
local installs = {}
local function hooksecurefunc(object, methodName, post)
	installs[object] = installs[object] or {}
	installs[object][methodName] = (installs[object][methodName] or 0) + 1
	local original = object[methodName]
	object[methodName] = function(...)
		local r1, r2 = original(...)
		post(...)
		return r1, r2
	end
end

local core = read("Core.lua")
local moduleApi = between(core, "-- Register a module\n", "-- 12.0.0+ Secret Values compatibility")

local function NewCore(addons, onLoad)
	local loads = {}
	local BFL = { Modules = {} }
	local env = setmetatable({
		C_AddOns = {
			IsAddOnLoaded = function(name) return addons[name] == "loaded" end,
			IsAddOnLoadable = function(name)
				local state = addons[name]
				if state == "demand" then return false, "DEMAND_LOADED" end
				return state == "loaded", state or "MISSING"
			end,
			LoadAddOn = function(name)
				loads[#loads + 1] = name
				if addons[name] ~= "demand" then return false, addons[name] or "MISSING" end
				addons[name] = "loaded"
				if onLoad and onLoad[name] then onLoad[name](BFL) end
				return true
			end,
		},
	}, { __index = _G })
	env._G = env
	env.BFL = BFL
	assert(load("local BFL = ...\n" .. moduleApi, "@Core.lua module API", "t", env))(BFL)
	function BFL:GetModule(name) return self.Modules[name] end
	return BFL, loads, env
end

-- Opening a missing companion should explain the failure. Loading for hover,
-- layout or hints must stay silent. Retrying must still run late hooks once.
do
	local states = { BetterFriendlist_Interactions = "DISABLED", BetterFriendlist_TableView = "MISSING",
		BetterFriendlist_SocialViews = "LoadLimitExceeded", BetterFriendlist_Settings = "OTHER" }
	local initialized, messages = 0, {}
	local owner, _, env = NewCore(states, {
		BetterFriendlist_Interactions = function(bfl)
			bfl.InteractionsReady = true
			bfl.OpenBetterFriendlistContextMenu = function() return "opened" end
		end,
	})
	owner.IsMainline, owner.HasModernScrollBox = true, true
	owner.L = { UNKNOWN_ERROR = "unknown", CORE_ADDON_LIMIT = "limit" }
	env.ADDON_LOAD_FAILED, env.ADDON_DISABLED, env.ADDON_MISSING = "%s - %s", "disabled", "missing"
	env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) messages[#messages + 1] = text end }
	owner:OnDemandAddOnLoaded(function() initialized = initialized + 1 end)
	for _, file in ipairs({ "Modules/Interactions.lua", "Modules/DeferredViews.lua", "Modules/Settings.lua" }) do
		assert(load(read(file), "@" .. file, "t", env))("BetterFriendlist", owner)
	end
	env.BetterFriendsList_Button_OnEnter({})
	owner:GetInteractionModule("FeatureHints")
	owner:LoadTableView()
	owner:LoadSocialView("RaidFrame")
	check(#messages == 0, "Hover, hints and background loading don't announce unavailable companions")
	env.GetTime = function() return 1 end
	owner:OpenBetterFriendlistContextMenu()
	owner:OpenFriendMenuFallback()
	check(#messages == 1 and messages[1]:find("BetterFriendlist_Interactions - disabled", 1, true),
		"An intentional menu open explains a disabled companion once")
	env.GetTime = nil
	local view, reason = owner:LoadTableView(true)
	check(not view and reason == "MISSING" and #messages == 2 and messages[2]:find("BetterFriendlist_TableView - missing", 1, true),
		"Explicit Table selection reports and returns the missing addon reason")
	local window, failure = owner:GetWindow("RaidTools")
	check(not window and failure == "LoadLimitExceeded" and #messages == 3 and messages[3]:find("BetterFriendlist_SocialViews - limit", 1, true),
		"The addon limit has a localized fallback even without a Blizzard label")
	owner:GetModule("Settings"):ShowLegacy()
	check(#messages == 4 and messages[4]:find("BetterFriendlist_Settings - unknown", 1, true),
		"A Settings load failure with an unknown reason still gives feedback")
	env.FriendsUI = { root = {} }
	LoadMethods("BetterFriendlist_DeferredViews/FriendsUIWindow.lua", "FriendsUI", { "InitializeRequestsScrollBox" }, env)
	env.FriendsUI:InitializeRequestsScrollBox()
	check(#messages == 4, "An invite refresh cannot spam the load error")
	env.FriendsUI.selectingSection = true
	env.FriendsUI:InitializeRequestsScrollBox()
	check(#messages == 5 and messages[5]:find("BetterFriendlist_Interactions - disabled", 1, true),
		"Selecting friend requests explains the unavailable interactions addon")
	env.GetRecentAllies = function() return {} end
	assert(load(between(read("BetterFriendlist.lua"), "function BetterRecentAlliesFrame_OnShow(",
		"-- Recent Allies Frame OnHide"), "@RecentAllies open", "t", env))()
	env.BetterRecentAlliesFrame_OnShow({})
	check(#messages == 6 and messages[6]:find("BetterFriendlist_Interactions - disabled", 1, true),
		"Opening Recent Allies explains the unavailable interactions addon")
	states.BetterFriendlist_Interactions = "demand"
	check(owner:OpenBetterFriendlistContextMenu() == "opened" and owner:OpenBetterFriendlistContextMenu() == "opened"
		and initialized == 1 and #messages == 6, "A later successful menu open recovers and initializes exactly once")
end

-- Blizzard can load this dialog before the BetterFriendlist window exists.
do
	local BFL, loads, env = NewCore({ BetterFriendlist_DeferredViews = "demand" })
	BFL.IsMainline, BFL.IsRetail = true, true
	local callbacks, nextFrame, painted, onShow = {}, nil, 0, nil
	function BFL:RegisterEventCallback(event, callback) callbacks[event] = callback end
	function BFL:GetEffectiveTheme() return "dark" end
	BFL:RegisterModule("SkinEngine", { IsActive = function() return true end })
	BFL:RegisterModule("DarkTheme", {
		SkinCreatedFrame = function(_, frame)
			check(frame == env.FriendsFriendsFrame, "Only the Blizzard friends-of-friends dialog is styled")
			painted = painted + 1
		end,
	})
	env.C_Timer = { After = function(_, callback) nextFrame = callback end }
	env.SocialUIControl = {}
	env.FriendsFriendsFrame = {
		HookScript = function(_, script, callback)
			check(script == "OnShow" and not onShow, "The native dialog gets one OnShow hook")
			onShow = callback
		end,
	}
	env.FriendsFriendsFrame_Show = function() end
	env.hooksecurefunc = function(name, callback) hooksecurefunc(env, name, callback) end
	assert(load(read("Modules/FriendsUI.lua"), "@FriendsUI cold startup", "t", env))("BetterFriendlist", BFL)
	local ui = BFL:GetModule("FriendsUI")
	ui:Initialize()
	nextFrame()
	check(painted == 1, "The startup callback styles an already-loaded Blizzard dialog")
	callbacks.ADDON_LOADED("Blizzard_FriendsFrame")
	onShow()
	env.FriendsFriendsFrame_Show()
	check(painted == 4, "Late addon load and both native show callbacks retain dialog styling")
	ui.appliedStyle = "modern"
	check(ui:RefreshModernConfigurationLayout("style-switch-setting") == false,
		"Detached Settings can save a layout preference before the main window exists")
	check(#loads == 0 and not env.BetterFriendsFrame, "The Blizzard dialog leaves the main window companion unloaded")
end

-- Core loader: the window's companion loads on first open, catches up on lifecycle hooks, then notifies.
local order = {}
local addons = { BetterFriendlist_SocialViews = "demand" }
local BFL, loads = NewCore(addons, {
	BetterFriendlist_SocialViews = function(B)
		B:RegisterModule("RaidTools", {
			Initialize = function() order[#order + 1] = "init" end,
			OnPlayerLogin = function() order[#order + 1] = "login" end,
		})
	end,
	BetterFriendlist_Legacy = function(B)
		B.LegacyWindow = { legacy = true }
	end,
})
BFL.modulesInitialized = true
BFL.playerLoggedIn = true
BFL:OnDemandAddOnLoaded(function(name) order[#order + 1] = "loaded:" .. name end)
check(BFL:IsWindowAvailable("RaidTools") and #loads == 0, "availability is checked without loading the companion")
check(BFL:GetModule("RaidTools") == nil, "window module is absent until opened")
local raidTools = BFL:GetWindow("RaidTools")
check(raidTools and raidTools == BFL:GetModule("RaidTools"), "GetWindow returns the companion's module")
check(table.concat(order, ",") == "init,login,loaded:BetterFriendlist_SocialViews",
	"late window gets Initialize and OnPlayerLogin before skins are notified")
check(BFL:GetWindow("RaidTools") == raidTools and #loads == 1 and #order == 3, "an open window does not load or notify again")

BFL.WINDOW_ADDONS.LegacyWindow = "BetterFriendlist_Legacy"
addons.BetterFriendlist_Legacy = "demand"
check(BFL:GetWindow("LegacyWindow").legacy, "windows stored on BFL instead of the module registry are found")

addons = { BetterFriendlist_SocialViews = "DISABLED" }
BFL, loads = NewCore(addons)
check(not BFL:IsWindowAvailable("RaidTools") and BFL:GetWindow("RaidTools") == nil, "a disabled window companion is unavailable")

-- Help and cleanup belong to different hosts. Loading either one must
-- keep the other cold, even if the second window is opened in the same session.
for _, first in ipairs({ "HelpFrame", "NoteCleanupWizard" }) do
	local env
	local hosts = { HelpFrame = "BetterFriendlist_DeferredViews", NoteCleanupWizard = "BetterFriendlist_Settings" }
	local addons, loaders = {}, {}
	for name, host in pairs(hosts) do
		addons[host] = "demand"
		loaders[host] = function(B)
			env.BetterFriendlist = B
			local namespace = {}
			local path = "Modules/" .. name .. ".lua"
			check(read(host .. "/" .. host .. ".toc"):find(path:gsub("/", "\\"), 1, true), name .. " is in its host TOC")
			for _, file in ipairs({ "Namespace.lua", path }) do
				assert(load(read(host .. "/" .. file), "@" .. file, "t", env))(host, namespace)
			end
		end
	end
	local shared, requests, coreEnv = NewCore(addons, loaders)
	env = coreEnv
	env.CreateFrame = function() error("Utility frame created while loading a companion") end
	check(shared:IsWindowAvailable("HelpFrame") and shared:IsWindowAvailable("NoteCleanupWizard") and #requests == 0,
		"Both utility windows can be discovered while their companions remain unloaded")
	local other = first == "HelpFrame" and "NoteCleanupWizard" or "HelpFrame"
	check(shared:GetWindow(first) and shared[first] and not shared[other] and #requests == 1 and requests[1] == hosts[first],
		first .. " can load without loading " .. other)
	check(type(shared:GetWindow("HelpFrame").CreateFrame) == "function"
		and type(shared:GetWindow("NoteCleanupWizard").CreateWizardFrame) == "function"
		and type(shared:GetWindow("NoteCleanupWizard").CreateBackupViewerFrame) == "function"
		and #requests == 2, "Both hosts load once and only once")
end

-- Losing the separate Raid Tools TOC must leave the tool window and its event work lazy.
do
	local B, requested, env = NewCore({ BetterFriendlist_SocialViews = "demand" })
	B.L = {}
	function B:RegisterEventCallback()
		error("Raid Tools registered an event before its window was created")
	end
	env.GetInspectSpecialization = function() end
	env.CreateFrame = function() error("Raid Tools created a frame while loading Raid View") end
	assert(load(read("BetterFriendlist_SocialViews/Modules/RaidTools.lua"), "@production Raid Tools", "t", env))("BetterFriendlist_SocialViews", B)
	local tools = B:GetModule("RaidTools")
	tools:Initialize()
	tools:Hide()
	check(not tools:IsShown() and #requested == 0, "Raid Tools stays inactive when only its module loads")
	local create = Method(read("BetterFriendlist_SocialViews/Modules/RaidTools.lua"), "RaidTools", "CreateFrame")
	check(create:find("RegisterRaidToolEvents()", 1, true), "Raid Tools creates its event listeners with its window")
end

-- Settings and the tag editor call the icon picker through core, which loads it on first use.
local shown
addons = { BetterFriendlist_Tools = "demand" }
BFL = NewCore(addons, {
	BetterFriendlist_Tools = function(B)
		B:RegisterModule("IconSelector", { Show = function(_, ...) shown = { ... } end })
	end,
})
BFL.ShowIconSelector("owner", "icon", "callback")
check(shown and shown[1] == "owner" and shown[3] == "callback", "BFL.ShowIconSelector opens the picker from its companion")
addons.BetterFriendlist_Tools = "DISABLED"
check(NewCore(addons).ShowIconSelector("owner") == nil, "BFL.ShowIconSelector does nothing when the picker is disabled")
check(not read("BetterFriendlist_Tools/Modules/IconSelector.lua"):find("function BFL%."), "the picker defines no BFL functions that core callers need before it loads")

-- Packaging: every registered window is a LoadOnDemand companion that core no longer loads.
local mainToc = read("BetterFriendlist.toc")
local pkgmeta = read(".pkgmeta")
local inventory = between(read("tools/BFL-Paths.ps1"), "function Get-BFLCompanionAddonNames", "function Get-BFLRetiredCompanions")
for _, path in ipairs({ "tools/BFL-PackageCheck.ps1", "tools/BFL-UISimCapture.ps1" }) do
	check(read(path):find("Get-BFLCompanionAddonNames", 1, true), path .. " uses the deployment inventory")
end
local windowCount = 0
for window, addon in pairs(NewCore({}).WINDOW_ADDONS) do
	windowCount = windowCount + 1
	local tocPath = addon .. "/" .. addon .. ".toc"
	check(exists(tocPath), window .. ": companion TOC exists")
	local toc = read(tocPath)
	check(toc:find("\n## LoadOnDemand: 1\n", 1, true) and toc:find("\n## Dependencies: BetterFriendlist\n", 1, true),
		window .. ": companion is LoadOnDemand and depends on BetterFriendlist")
	local files = {}
	for line in toc:gmatch("[^\n]+") do
		if not line:find("^#") then
			files[#files + 1] = line:gsub("%s+%[AllowLoad[^%]]+%]%s*$", ""):gsub("\\", "/")
		end
	end
	check(files[1] == "Namespace.lua" and #files > 1, window .. ": companion loads Namespace.lua first")
	for i = 2, #files do
		local path = addon .. "/" .. files[i]
		check(exists(path), window .. ": " .. path .. " exists")
		check(not mainToc:find(files[i]:gsub("/", "\\"), 1, true), window .. ": main TOC does not load " .. files[i])
		if files[i]:find("%.lua$") then
			-- `...` names the companion here, not BetterFriendlist.
			local body = read(path):gsub("local ADDON_NAME, BFL = %.%.%.", "")
			check(not body:find("ADDON_NAME", 1, true), window .. ": " .. files[i] .. " does not rely on the addon name")
		end
	end
	check(pkgmeta:find("\n  BetterFriendlist/" .. addon .. ": " .. addon .. "\n", 1, true), window .. ": packaged as its own folder")
	check(inventory:find("'" .. addon .. "'", 1, true), window .. ": known to the deploy and package tools")
end
check(windowCount > 0, "window registry is not empty")
for _, retired in ipairs({ "BetterFriendlist_NoteCleanup", "BetterFriendlist_RaidTools", "BetterFriendlist_Brokers" }) do
	check(not exists(retired .. "/" .. retired .. ".toc") and not pkgmeta:find(retired, 1, true)
		and not inventory:find("'" .. retired .. "'", 1, true), retired .. " is absent from the source and release package")
end

-- Broker models are part of the main addon. Only their tooltip renderers load on demand.
do
	local interactionAddon = "BetterFriendlist_Interactions"
	local review = read("BetterFriendlist_Settings/Modules/LegacySettingsReview.lua")
	for _, source in ipairs({ core, review }) do
		check(not source:find("BetterFriendlist_Brokers", 1, true) and not source:find("BROKERS_ADDON", 1, true),
			"neither startup nor Settings asks for a detached broker addon")
	end
	local helpers = assert(mainToc:find("Utils\\BrokerUtils.lua", 1, true))
	for _, name in ipairs({ "Broker", "GuildBroker" }) do
		local entry = "Modules\\" .. name .. ".lua"
		local start = mainToc:find(entry, 1, true)
		check(start and start > helpers and exists("Modules/" .. name .. ".lua"),
			name .. " loads from the main addon after the broker helpers")
		check(not mainToc:find(name .. "Tooltip.lua", 1, true), name .. " leaves tooltip code deferred")
	end

	local startup = between(core, "-- Initialize all modules", "-- Best Practice: Register LibSharedMedia callbacks")
	local events = between(core, "local eventFrame = CreateFrame(\"Frame\")", "-- Normalize a WoW friend identity.")
	local preview = between(review, "local function GetBrokerPreviewModule", "function Review:RenderBrokerSample")
	local function noop() end
	local function Upvalue(callback, key)
		local index = 1
		while true do
			local name, value = debug.getupvalue(callback, index)
			if not name then error("Missing broker dependency: " .. key) end
			if name == key then return value end
			index = index + 1
		end
	end

	-- Track actual closures across startup. Dropping a method from the module is
	-- insufficient if an event handler or the deferred renderer still retains it.
	local function WatchBroker(module)
		return setmetatable({
			init = module.Initialize,
			register = module.RegisterEvents,
			click = module.OnClick,
			update = module.UpdateBrokerText,
			counts = module.CollectGuildRoster or Upvalue(module.UpdateBrokerText, "GetFilteredFriendCounts"),
		}, { __mode = "v" })
	end
	local function CheckBrokerLifetime(name, watched, object)
		check(not watched.init and not watched.register, name .. " releases one-shot startup code")
		if not object then
			check(not watched.click and not watched.update, name .. " releases unused live handlers")
			check(not watched.counts, name .. " previews no longer retain the live data source")
		end
	end

	local function Start(friends, guild, interactions, missingLibrary)
		local owner, requests, env
		local objects, now, online = {}, 10, 2
		local function Run(path, addon, namespace)
			return assert(load(read(path), "@" .. path, "t", env))(addon, namespace)
		end
		owner, requests, env = NewCore({ [interactionAddon] = interactions or "demand" }, {
			[interactionAddon] = function(B)
				B.QTip = {}
				local namespace = {}
				Run(interactionAddon .. "/Namespace.lua", interactionAddon, namespace)
				for _, name in ipairs({ "Broker", "GuildBroker" }) do
					local path = interactionAddon .. "/Modules/" .. name .. "Tooltip.lua"
					-- Keep the real installers, menu handlers and sample formatters. Replace just the QTip drawing.
					local handler = name == "Broker" and "OnFriendLineClick" or "SORT_COMPARATORS"
					local updated, count = read(path):gsub("local function CreateLibQTipTooltip%(anchorFrame, sample%)",
						"%0\n\t\tif anchorFrame.Record then return anchorFrame:Record(sample, " .. handler .. ") end", 1)
					check(count == 1, name .. " has a tooltip renderer entry point")
					assert(load(updated, "@" .. path, "t", env))(interactionAddon, namespace)
				end
				B.NativeMenuActions = {}
				B:RegisterModule("Dialogs", {})
				Run(interactionAddon .. "/Modules/FriendTooltip.lua", interactionAddon, namespace)
				Run(interactionAddon .. "/Ready.lua", interactionAddon, namespace)
			end,
		})
		env.BetterFriendlist = owner
		env.BetterFriendlistDB = { brokerEnabled = friends, guildBrokerEnabled = guild,
			brokerShowLabel = false, guildBrokerShowLabel = false, guildBrokerShowApplicants = false }
		env.GetTime = function() return now end
		env.IsInGuild = function() return true end
		env.GetNumGuildMembers = function() return 7, online end
		owner.GetNumWoWFriends = function() return 4 end
		owner.GetNumOnlineWoWFriends = function() return online end
		env.CreateFrame = function()
			return { RegisterEvent = noop, Hide = noop, SetSize = noop, EnableMouse = noop, SetFrameStrata = noop,
				ClearAllPoints = noop, SetPoint = noop, Show = noop }
		end
		local ldb = {}
		function ldb:NewDataObject(name, data)
			check(not objects[name], name .. " publishes exactly once")
			objects[name] = data
			return data
		end
		local lookups = 0
		env.LibStub = { GetLibrary = function(_, name, silent)
			check(name == "LibDataBroker-1.1" and silent, "the optional library is queried silently")
			lookups = lookups + 1
			if missingLibrary == "partial" then return {} end
			if not missingLibrary then return ldb end
		end }
		owner.L, owner.EventCallbacks = {}, {}
		assert(load(events, "@Core.lua event callbacks", "t", env))()
		owner:RegisterModule("DB", {})
		local idle = missingLibrary or not (friends or guild)
		local firstOperation
		if idle then
			-- Even transient work (such as a timer or a roster request in a
			-- protected call) can be invisible in the final callback table.
			local function watch(operation)
				return function()
					firstOperation = firstOperation or operation
					return 0, 0
				end
			end
			local friendsRead, guildRead = watch("friends count"), watch("guild count")
			local createFrame = env.CreateFrame
			env.CreateFrame = function(...)
				firstOperation = firstOperation or "broker frame"
				return createFrame(...)
			end
			owner.GetNumWoWFriends, owner.GetNumOnlineWoWFriends = friendsRead, friendsRead
			owner.GuildRoster, env.GetNumGuildMembers = watch("guild roster request"), guildRead
			env.C_Timer = { After = watch("After"), NewTimer = watch("NewTimer"), NewTicker = watch("NewTicker") }
		end
		for _, path in ipairs({ "Utils/BrokerUtils.lua", "Modules/Interactions.lua", "Modules/Broker.lua", "Modules/GuildBroker.lua" }) do
			Run(path, "BetterFriendlist", owner)
		end
		check(not next(objects) and not next(owner.EventCallbacks) and lookups == 0, "loading broker code alone has no live side effects")
		local friendCode = WatchBroker(owner:GetModule("Broker"))
		local guildCode = WatchBroker(owner:GetModule("GuildBroker"))
		assert(load(startup, "@Core.lua module initialization", "t", env))()
		collectgarbage("collect")
		CheckBrokerLifetime("Broker", friendCode, objects.BetterFriendlist)
		CheckBrokerLifetime("GuildBroker", guildCode, objects["BetterFriendlist - Guild"])
		check(friends or guild or lookups == 0, "disabled brokers never query LibDataBroker")
		check(#requests == 0 and not owner.QTip and not owner.InteractionsReady, "startup keeps interactions cold")
		for name, data in pairs(objects) do
			check(data.type == "data source" and data.icon and data.label and data.OnClick
				and data.text == (name == "BetterFriendlist" and "2/4" or "2/7"), name .. " publishes its initial count and actions")
		end
		now, online = now + 1, 3
		owner:FireEventCallbacks("FRIENDLIST_UPDATE")
		owner:FireEventCallbacks("GUILD_ROSTER_UPDATE")
		if idle then
			local broker, guildBroker = owner:GetModule("Broker"), owner:GetModule("GuildBroker")
			for _ = 1, 10 do
				owner:FireEventCallbacks("BN_FRIEND_ACCOUNT_ONLINE", 1, false)
				owner:FireEventCallbacks("GUILD_ROSTER_UPDATE")
				broker:ScheduleBrokerTextUpdate()
				broker:ScheduleObservedTooltipRefresh(true)
				guildBroker:UpdateBrokerText(true)
				guildBroker:CollectGuildRoster()
			end
			check(not firstOperation and #requests == 0,
				"inactive broker startup or refresh did live work: " .. tostring(firstOperation or requests[1]))
		end
		return owner, requests, env, objects
	end

	local function CheckSample(owner)
		local broker, guildBroker = owner:GetModule("Broker"), owner:GetModule("GuildBroker")
		local surface = { Record = function(_, sample) return sample end }
		local sample = {
			friends = { { type = "wow", connected = true }, { type = "wow", connected = false } },
			members = { { online = true } },
			guildName = "Sample",
		}
		guildBroker:SetPreviewData(sample)
		check(guildBroker:CollectGuildRoster() == sample.members, "preview members remain available without live guild data")
		guildBroker:SetPreviewData(nil)
		local friendTip, friendText = broker:RenderSettingsSample(surface, sample)
		local guildTip, guildText = guildBroker:RenderSettingsSample(surface, sample)
		check(friendTip == sample and friendText == "1/2" and guildTip == sample and guildText == "1/1",
			"both Settings previews count sample data independently of live broker availability")
	end

	for _, flags in ipairs({ { false, false }, { true, false }, { false, true }, { true, true } }) do
		local owner, requests, env, objects = Start(flags[1], flags[2])
		local friends, guild = objects.BetterFriendlist, objects["BetterFriendlist - Guild"]
		local callbacks = owner.EventCallbacks
		check((friends ~= nil) == flags[1] and (callbacks.FRIENDLIST_UPDATE ~= nil) == flags[1],
			"only an enabled friends broker publishes and listens to the friends list")
		check((guild ~= nil) == flags[2] and (callbacks.GUILD_ROSTER_UPDATE ~= nil) == flags[2],
			"only an enabled guild broker publishes and listens to the guild roster")
		check(not friends or friends.text == "3/4", "friends events refresh the live friends count")
		check(not guild or guild.text == "3/7", "guild events refresh the live guild count")
		check(#requests == 0, "data updates alone keep interactions cold")

		local getPreview = assert(load(preview .. "return GetBrokerPreviewModule", "@Settings broker preview", "t", env))()
		local broker, guildBroker = getPreview(false), getPreview(true)
		check(broker and broker == owner:GetModule("Broker") and guildBroker and guildBroker == owner:GetModule("GuildBroker"),
			"both preview providers exist regardless of live broker settings")
		local db = env.BetterFriendlistDB
		check(broker:RenderSettingsDisplaySample(db) == "5/13" and guildBroker:RenderSettingsDisplaySample(db, "Sample") == "4/7"
			and #requests == 0, "sample labels alone need no interaction code")
		local friendReads, guildReads = 0, 0
		owner.GetNumOnlineWoWFriends = function() friendReads = friendReads + 1 return 1 end
		env.GetNumGuildMembers = function() guildReads = guildReads + 1 return 7, 1 end
		broker:OnPrivacyChanged()
		broker:ScheduleBrokerTextUpdate(true)
		broker:ScheduleObservedTooltipRefresh(true)
		broker:RefreshTooltip()
		guildBroker:InvalidateCache()
		guildBroker:UpdateBrokerText(true)
		guildBroker:RefreshTooltip()
		check(guildBroker:RefreshApplicantCount(false) == 0, "applicant settings remain callable without a live broker")
		check(friends and friends.text == "1/4" or not friends and friendReads == 0,
			"scheduled friend updates read live counts only for a published source")
		check(guild and guild.text == "1/7" or not guild and guildReads == 0,
			"guild updates read live counts only for a published source")
		check(#requests == 0, "privacy and filter updates do not load hidden tooltips")
		local friendEvents = callbacks.FRIENDLIST_UPDATE and #callbacks.FRIENDLIST_UPDATE
		local guildEvents = callbacks.GUILD_ROSTER_UPDATE and #callbacks.GUILD_ROSTER_UPDATE
		if not friends and not guild then
			check(not next(objects) and not next(callbacks), "disabled brokers publish nothing and register no callbacks")
			-- Changes are saved for reload. Previewing a newly enabled broker must not activate it in this session.
			broker:ToggleEnabled()
			guildBroker:ToggleEnabled()
			check(db.brokerEnabled and db.guildBrokerEnabled, "both toggles save their next startup state")
		elseif friends and guild then
			local anchor = {}
			function anchor:Record(_, handler)
				self.rendered = true
				self.handler = handler
				return self
			end
			friends.OnEnter(anchor)
			check(anchor.rendered and #requests == 1 and requests[1] == interactionAddon and owner.InteractionsReady,
				"the first hover loads interactions and reaches the friends renderer")
			env.UIParent = { GetEffectiveScale = function() return 1 end }
			env.GetCursorPosition = function() return 20, 50 end
			env.IsAltKeyDown, env.IsShiftKeyDown = noop, noop
			local subject, menu = {}, nil
			function owner:OpenFriendMenuFallback(frame, data, atCursor) menu = { frame, data, atCursor } end
			anchor.handler(nil, subject, "RightButton")
			check(menu and menu[1] and menu[2] == subject and menu[3], "a broker row opens the selected friend's context menu")
			anchor.rendered = false
			guild.OnEnter(anchor)
			check(anchor.rendered and #requests == 1, "the guild hover reuses interactions")
			check(anchor.handler.rank({ online = true, rankIndex = 1 }, { online = true, rankIndex = 2 }),
				"the guild tooltip receives working comparators on first use")
			owner:RegisterModule("GuildActions", { ShowMemberMenu = function(_, frame, data)
				return frame == env.UIParent and data == subject
			end })
			anchor.Hide = function(self) self.hidden = true end
			check(guildBroker:OpenMemberContextMenu(subject) and anchor.hidden, "guild menu ownership survives tooltip dismissal")
		end
		CheckSample(owner)
		broker:Initialize()
		guildBroker:Initialize()
		check(#requests == 1 and requests[1] == interactionAddon, "previews and hovers share one interaction load")
		check(objects.BetterFriendlist == friends and objects["BetterFriendlist - Guild"] == guild
			and (callbacks.FRIENDLIST_UPDATE and #callbacks.FRIENDLIST_UPDATE) == friendEvents
			and (callbacks.GUILD_ROSTER_UPDATE and #callbacks.GUILD_ROSTER_UPDATE) == guildEvents,
			"late initialization after preview leaves published sources and subscriptions unchanged")
		check((not friends or friends.text == "1/4") and (not guild or guild.text == "1/7"),
			"preview labels never replace live counts")
		if not friends and not guild then
			check(not next(objects) and not next(callbacks), "late previews and toggles cannot activate disabled brokers")
		end
	end

	-- Drive the published data object through the production event callbacks.
	do
		local owner, requests, env, objects = Start(true, false)
		local pending, reads, online = {}, 0, 4
		local friends = objects.BetterFriendlist
		env.C_Timer = { After = function(_, callback) pending[#pending + 1] = callback end }
		owner.GetNumOnlineWoWFriends = function() reads = reads + 1 return online end
		for _ = 1, 10 do
			owner:FireEventCallbacks("BN_FRIEND_ACCOUNT_ONLINE", 1, false)
			owner:FireEventCallbacks("BN_FRIEND_LIST_SIZE_CHANGED")
		end
		check(#pending == 1 and reads == 0, "a broker event burst queues one deferred count")
		table.remove(pending, 1)()
		check(reads == 1 and friends.text == "4/4", "one live count refreshes the broker after the burst")
		online = 2
		owner:FireEventCallbacks("BN_FRIEND_ACCOUNT_OFFLINE", 1, false)
		check(#pending == 1 and reads == 1, "a later status change can queue another count")
		table.remove(pending, 1)()
		check(reads == 2 and friends.text == "2/4" and #pending == 0 and #requests == 0,
			"the later count reaches the label without loading tooltips or queuing extra work")

		local draws = 0
		local function Record(anchor)
			draws = draws + 1
			return { anchorFrame = anchor, IsShown = function() return true end }
		end
		local anchor = { Record = Record }
		for _ = 1, 10 do friends.OnEnter(anchor) end
		check(draws == 1 and #requests == 1 and requests[1] == interactionAddon,
			"repeated enters on the visible broker tooltip load and render once")
		friends.OnEnter({ Record = Record })
		check(draws == 2 and #requests == 1, "a new anchor renders again without reloading interactions")
	end

	-- The guild roster is shared by repeated consumers until a roster event.
	do
		local owner, requests, env, objects = Start(false, true)
		owner.HasSecretValues = true
		local guild = owner:GetModule("GuildBroker")
		local scans, online = 0, true
		owner:RegisterModule("GuildRosterData", {
			HasBaseRosterAPI = function() return true end,
			CollectRoster = function(_, opts)
				scans = scans + 1
				return { { name = "Member", online = online, profession1Name = opts.includeClubInfo and "Mining" or nil } }
			end,
		})
		local cached = guild:CollectGuildRoster()
		for _ = 1, 10 do guild:CollectGuildRoster() end
		check(scans == 1 and cached[1].online, "repeated guild roster reads share one scan")
		local previous = setmetatable({ cached, cached[1] }, { __mode = "v" })
		cached = nil
		online = false
		owner:FireEventCallbacks("GUILD_ROSTER_UPDATE")
		local refreshed = guild:CollectGuildRoster()
		check(scans == 2 and refreshed[1].online == false and #requests == 0,
			"a guild change refreshes the data once without loading views")
		collectgarbage("collect")
		check(not next(previous), "the guild broker releases the replaced roster and member records")
		check(refreshed[1].professions == "", "no profession lookup when hidden on restricted clients")
		env.BetterFriendlistDB.guildBrokerShowColProfessions = true
		check(guild:CollectGuildRoster()[1].professions == "Mining" and scans == 3, "visible professions use readable club data immediately")
		env.IsInGuild = function() return false end
		for _, show in ipairs({ false, true }) do
			env.BetterFriendlistDB.guildBrokerShowIcon = show
			guild:UpdateBrokerText(true)
			check((objects["BetterFriendlist - Guild"].icon ~= nil) == show, "guildless icon follows live settings")
		end
	end

	-- Another feature can load QTip before either renderer has been installed.
	local owner, requests, env, objects = Start(true, true)
	check(owner:LoadInteractions(), "an unrelated interaction can load QTip first")
	env.InCombatLockdown = noop
	owner.ForceRefreshFriendsList = noop
	owner:RegisterModule("FilterSortRegistry", { GetVisibleQuickFilters = function() return { { id = "all" }, { id = "online" } } end })
	objects.BetterFriendlist.OnClick({}, "MiddleButton")
	objects["BetterFriendlist - Guild"].OnClick({}, "MiddleButton")
	check(env.BetterFriendlistDB.quickFilter == "online" and env.BetterFriendlistDB.guildBrokerFilter == "all" and #requests == 1,
		"middle clicks before first hover cycle both filters safely")

	owner, requests, env, objects = Start(true, true, "DISABLED")
	check(objects.BetterFriendlist and objects["BetterFriendlist - Guild"], "both sources publish without interactions")
	for name, object in pairs(objects) do
		local lines = 0
		object.OnTooltipShow({ AddLine = function() lines = lines + 1 end, AddDoubleLine = noop })
		check(lines > 0 and not object.OnEnter and #requests == 0, name .. " retains a basic tooltip without interactions")
	end
	owner, requests, env, objects = Start(true, true, nil, "partial")
	check(not next(objects), "partial LibDataBroker leaves both brokers idle")
	local mediaStartup = between(core, "-- Best Practice: Register LibSharedMedia callbacks", "-- Version-aware success message")
	local media, registered = {}, 0
	env.LibStub = function() return media end
	local register = assert(load(mediaStartup, "@Core.lua media startup", "t", env))
	register()
	media.RegisterCallback = function() registered = registered + 1 end
	register()
	check(registered == 0, "missing media methods or types cannot register broken callbacks")
	media.MediaType = { FONT = "font" }
	register()
	check(registered == 2, "complete media library receives both font callbacks")
	owner, requests, env, objects = Start(true, true, nil, true)
	check(not next(objects) and not next(owner.EventCallbacks), "no live broker callbacks without LibDataBroker")
	CheckSample(owner)
	check(not next(objects) and not next(owner.EventCallbacks), "previews never require LibDataBroker")
end

local settingsToc = read("BetterFriendlist_Settings/BetterFriendlist_Settings.toc")
for _, file in ipairs({ "BetterFriendlist_Settings.xml", "BetterFriendlist_Settings_Classic.xml",
	"Modules/ProfileDialogs.lua", "Modules/ReleaseNotes.lua", "Modules/SettingsPanel.lua", "Modules/WindowCallbacks.lua" }) do
	local tocEntry = file:gsub("/", "\\")
	check(exists("BetterFriendlist_Settings/" .. file) and settingsToc:find(tocEntry, 1, true)
		and not mainToc:find(tocEntry, 1, true), file .. " loads exclusively with Settings")
end
do
	local opened = {}
	local settingsFrame = { Show = function(self) self.shown = true end }
	local settingsBFL, settingsLoads, env
	settingsBFL, settingsLoads, env = NewCore({ BetterFriendlist_Settings = "demand" }, {
		BetterFriendlist_Settings = function(owner)
			assert(load("local settingsFrame, currentTab\n" .. Method(
				read("BetterFriendlist_Settings/Modules/SettingsPanel.lua"), "Settings", "ShowLoadedSettings"
			), "@Settings panel lazy open", "t", env))()
			env.BetterFriendlistSettingsFrame = settingsFrame
			owner:RegisterModule("LegacySettingsReview", {
				Open = function(_, frame, _, category, section)
					check(frame == settingsFrame and frame.shown, "Settings shows the late-loaded frame before opening its page")
					opened[#opened + 1] = { category, section }
				end,
			})
		end,
	})
	settingsBFL.OPTIONS_ADDON = "BetterFriendlist_Settings"
	settingsBFL:RegisterModule("FrameSettings", {
		IsSettingsWindowDetached = function() return true end,
		InitializeSettingsWindow = function() end,
		ApplySettingsWindowAttachment = function() end,
	})
	env.Settings = settingsBFL:RegisterModule("Settings", { LoadSettings = function() end })
	local source = read("Modules/Settings.lua")
	assert(load("local settingsFrame\n" .. Method(source, "Settings", "ShowLegacy")
		.. "\n" .. Method(source, "Settings", "LoadReview"), "@Settings lazy open", "t", env))()
	check(not env.BetterFriendlistSettingsFrame and #settingsLoads == 0, "The Settings frame is absent before the first open")
	env.Settings:ShowLegacy(13, "notes")
	env.Settings:ShowLegacy(1)
	check(#settingsLoads == 1 and #opened == 2, "Repeated Settings opens reuse the loaded companion")
	check(opened[1][1] == 13 and opened[1][2] == "notes" and opened[2][1] == 1, "Direct links reach the requested Settings page")
end

-- Entry points that XML calls stay in core and load the window first.
local raidCallbacks = read("UI/RaidFrameCallbacks.lua")
check(between(raidCallbacks, "function BetterRaidFrame_RaidToolsButton_OnClick(", "\nend\n"):find('BFL:GetWindow("RaidTools")', 1, true),
	"Raid Tools button resolves the tool module from Raid View")
check(between(read("BetterFriendlist.lua"), "function BetterFriendsFrame_HelpButton_OnClick(", "\nend\n"):find('BFL:GetWindow("HelpFrame")', 1, true),
	"Help button loads its companion")
for _, path in ipairs({ "Modules/FriendTags.lua", "BetterFriendlist_Interactions/Modules/FriendTagHints.lua", "BetterFriendlist_Settings/Modules/SettingsTabs.lua" }) do
	check(read(path):find('BFL:GetWindow("FriendTagEditor")', 1, true), path .. ": tag editor opener loads the companion")
end
-- The hint is offered while the editor is still unloaded.
check(read("BetterFriendlist_Interactions/Modules/FriendTagHints.lua"):find('BFL:IsWindowAvailable("FriendTagEditor")', 1, true), "tag hint offers the editor before it loads")
for path, count in pairs({
	["Modules/Settings.lua"] = 1,
	["BetterFriendlist_Settings/Modules/SettingsPanel.lua"] = 1,
	["BetterFriendlist_Settings/Modules/SettingsTabs.lua"] = 2,
}) do
	local source = read(path)
	local _, opens = source:gsub('BFL:GetWindow%("NoteCleanupWizard"%)', "")
	check(opens == count and not source:find("BFL.NoteCleanupWizard", 1, true), path .. ": note cleanup openers load the companion")
end

-- DarkTheme: window hooks are re-installed when a window loads after the theme hooked everything else.
do
	local modules, skinned = {}, {}
	local fakeBFL = { onDemandLoadCallbacks = {} }
	function fakeBFL:GetModule(name) return modules[name] end
	function fakeBFL:UsesDarkSkinTheme() return true end
	fakeBFL.OnDemandAddOnLoaded = function(self, callback) table.insert(self.onDemandLoadCallbacks, callback) end
	local DarkTheme = {}
	function DarkTheme:InstallHooks() self.hooksInstalled = true; self:InstallWindowHooks() end
	function DarkTheme:SkinCreatedFrame(frame) skinned[#skinned + 1] = frame end
	function DarkTheme:SkinHelpFrame() skinned[#skinned + 1] = "help" end
	function DarkTheme:SkinNoteCleanupFrame(_, frame) skinned[#skinned + 1] = frame end
	local env = setmetatable({
		BFL = fakeBFL,
		DarkTheme = DarkTheme,
		GetEngine = function() return { IsActive = function() return true end } end,
		SafeCall = function(fn, ...) return fn(...) end,
	}, { __index = _G })
	LoadMethods("BetterFriendlist_BuiltinSkin/Modules/DarkTheme.lua", "DarkTheme",
		{ "Initialize", "WrapModuleMethod", "InstallNoteCleanupWizardHooks", "InstallSettingsComponentHooks", "InstallSettingsPageHooks", "InstallWindowHooks" }, env)
	local styled = 0
	function DarkTheme:SkinSettingsFrameDeferred() styled = styled + 1 end
	modules.Settings = { RefreshGeneralTab = function() end }
	fakeBFL.SettingsComponents = { CreateCheckbox = function() end }
	DarkTheme:Initialize()
	DarkTheme:InstallSettingsComponentHooks()
	local wrapped = fakeBFL.SettingsComponents.CreateCheckbox
	check(not modules.Settings.BFL_DarkHook_RefreshGeneralTab, "the lazy settings placeholder stays unwrapped")
	modules.Settings.RefreshGeneralTab = function() return "fresh" end
	modules.Settings.SelectCategory = function() return "page" end
	fakeBFL.SettingsComponents.CreateDoubleCheckbox = function() end
	for _ = 1, 2 do
		for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_Settings") end
	end
	check(modules.Settings:SelectCategory() == "page" and modules.Settings:RefreshGeneralTab() == "fresh"
		and styled == 2, "late settings methods are skinned synchronously once")
	check(wrapped == fakeBFL.SettingsComponents.CreateCheckbox and fakeBFL.SettingsComponents.BFL_DarkComponentsHooked.CreateDoubleCheckbox,
		"both core and companion components are hooked once")
	modules.RaidTools = { CreateFrame = function() return "raidFrame" end }
	for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_SocialViews") end
	for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_SocialViews") end
	modules.RaidTools:CreateFrame()
	check(#skinned == 1 and skinned[1] == "raidFrame", "DarkTheme skins a window loaded after its hooks, once")
	fakeBFL.HelpFrame = { CreateFrame = function() return "helpFrame" end }
	fakeBFL.NoteCleanupWizard = {
		CreateWizardFrame = function() return "cleanupFrame" end,
		CreateBackupViewerFrame = function() return "backupFrame" end,
	}
	for _ = 1, 2 do
		for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_DeferredViews") end
	end
	check(fakeBFL.HelpFrame:CreateFrame() == "helpFrame" and #skinned == 2 and skinned[2] == "help",
		"DarkTheme skins the help window loaded after its hooks, once")
	fakeBFL.NoteCleanupWizard:CreateWizardFrame()
	fakeBFL.NoteCleanupWizard:CreateBackupViewerFrame()
	check(#skinned == 4 and skinned[3] == "cleanupFrame" and skinned[4] == "backupFrame",
		"DarkTheme skins both cleanup windows from the same late-loaded addon, once")
	local installHooks = Method(read("BetterFriendlist_BuiltinSkin/Modules/DarkTheme.lua"), "DarkTheme", "InstallHooks")
	local _, count = installHooks:gsub("self:InstallWindowHooks%(%)", "")
	check(count == 2, "DarkTheme:InstallHooks installs window hooks on first and repeat runs")
end

-- ElvUI: same, through hooksecurefunc, without stacking duplicate hooks.
do
	local modules, skinned = {}, {}
	local fakeBFL = { onDemandLoadCallbacks = {} }
	function fakeBFL:GetModule(name) return modules[name] end
	fakeBFL.DebugPrint = function() end
	fakeBFL.OnDemandAddOnLoaded = function(self, callback) table.insert(self.onDemandLoadCallbacks, callback) end
	local ElvUISkin = { windowHooksInstalled = true }
	function ElvUISkin:IsSkinEnabled() return true end
	function ElvUISkin:RegisterTests() end
	function ElvUISkin:SkinRaidTools() skinned[#skinned + 1] = "raid" end
	local env = setmetatable({ BFL = fakeBFL, ElvUISkin = ElvUISkin, hooksecurefunc = hooksecurefunc }, { __index = _G })
	fakeBFL.IsElvUIAvailable = function() return false end
	env.CreateFrame = function()
		return { RegisterEvent = function() end, SetScript = function() end }
	end
	local path = "BetterFriendlist_ExternalSkins/Modules/ElvUISkin.lua"
	LoadMethods(path, "ElvUISkin", { "Initialize", "InstallWindowHooks", "SkinHelpFrame", "SkinNoteCleanupWizard", "SkinBackupViewer" }, env)
	ElvUISkin:Initialize()
	modules.RaidTools = { CreateFrame = function() end }
	fakeBFL.HelpFrame = { CreateFrame = function() end, Toggle = function() end }
	fakeBFL.NoteCleanupWizard = {
		CreateWizardFrame = function() end, Show = function() end,
		CreateBackupViewerFrame = function() end, ShowBackupViewer = function() end,
	}
	for _ = 1, 2 do
		for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_SocialViews") end
	end
	modules.RaidTools:CreateFrame()
	check(#skinned == 1, "ElvUI skins a window loaded after its first pass")
	for object, methods in pairs({
		[modules.RaidTools] = { "CreateFrame" },
		[fakeBFL.HelpFrame] = { "CreateFrame", "Toggle" },
		[fakeBFL.NoteCleanupWizard] = { "CreateWizardFrame", "Show", "CreateBackupViewerFrame", "ShowBackupViewer" },
	}) do
		for _, methodName in ipairs(methods) do
			check(installs[object] and installs[object][methodName] == 1, "ElvUI hooks " .. methodName .. " exactly once")
		end
	end
	check(Method(read(path), "ElvUISkin", "SkinFrames"):find("self:InstallWindowHooks(E, S)", 1, true), "ElvUI skin pass installs window hooks")
end

-- EllesmereUI: same, scheduling a skin pass when the window builds its frame.
do
	local modules, applied = {}, {}
	local fakeBFL = { onDemandLoadCallbacks = {} }
	function fakeBFL:GetModule(name) return modules[name] end
	fakeBFL.OnDemandAddOnLoaded = function(self, callback) table.insert(self.onDemandLoadCallbacks, callback) end
	local EllesmereUISkin = { hooksInstalled = true }
	function EllesmereUISkin:RegisterWithEllesmereUI() end
	function EllesmereUISkin:ScheduleApply(reason) applied[#applied + 1] = reason end
	local env = setmetatable({ BFL = fakeBFL, EllesmereUISkin = EllesmereUISkin, hooksecurefunc = hooksecurefunc }, { __index = _G })
	local path = "BetterFriendlist_ExternalSkins/Modules/EllesmereUISkin.lua"
	LoadMethods(path, "EllesmereUISkin", { "Initialize", "InstallWindowHooks" }, env)
	EllesmereUISkin:Initialize()
	modules.RaidTools = { CreateFrame = function() end }
	for _ = 1, 2 do
		for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_SocialViews") end
	end
	modules.RaidTools:CreateFrame()
	check(#applied == 1 and applied[1] == "RaidTools:CreateFrame", "EllesmereUI skins a window loaded after its hooks, once")
	check(Method(read(path), "EllesmereUISkin", "InstallHooks"):find("self:InstallWindowHooks()", 1, true), "EllesmereUI hook pass installs window hooks")
end

-- Ignore-list compat modules anchor next to the help window, so they hook it when it loads later.
for _, path in ipairs({ "Modules/Compat_EnhanceQoL.lua", "Modules/Compat_GlobalIgnoreList.lua" }) do
	local fakeBFL = { onDemandLoadCallbacks = {} }
	fakeBFL.OnDemandAddOnLoaded = function(self, callback) table.insert(self.onDemandLoadCallbacks, callback) end
	local Compat, anchored = {}, 0
	function Compat:UpdateAnchor() anchored = anchored + 1 end
	function Compat:HookHelpFrame() end
	function Compat:Setup() self.setupDone = true; self:HookHelpFrameModule() end
	local env = setmetatable({
		BFL = fakeBFL, Compat = Compat, hooksecurefunc = hooksecurefunc,
		C_AddOns = { IsAddOnLoaded = function() return true end },
	}, { __index = _G })
	LoadMethods(path, "Compat", { "Initialize", "HookHelpFrameModule" }, env)
	Compat:Initialize()
	check(Method(read(path), "Compat", "Setup"):find("self:HookHelpFrameModule()", 1, true), path .. ": setup hooks the help window")
	fakeBFL.HelpFrame = { Show = function() end, Toggle = function() end, Hide = function() end }
	for _ = 1, 2 do
		for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_DeferredViews") end
	end
	fakeBFL.HelpFrame:Toggle()
	fakeBFL.HelpFrame:Hide()
	check(anchored == 2, path .. ": re-anchors around a help window loaded later, hooked once")
end

-- Onboarding: core decides when it is due and loads the dialog only then.
local function NewOnboarding(state)
	local modules, callbacks, loads = {}, {}, 0
	local fakeBFL = { IsRetail = state.retail ~= false }
	function fakeBFL:RegisterModule(name, module) modules[name] = module; return module end
	function fakeBFL:GetModule(name)
		if name == "DB" then return { Get = function() return state.completed or 0 end } end
		return modules[name]
	end
	function fakeBFL:RegisterEventCallback(event, callback) callbacks[event] = callback end
	function fakeBFL:GetWindow(name)
		assert(name == "AppearanceOnboarding", name)
		loads = loads + 1
		local module = modules.AppearanceOnboarding
		function module:EnsureFrame()
			self.frame = self.frame or {}
			return self.frame
		end
		module.Begin = function(self) self.active = true; return true end
		module.RefreshStep = function() end
		module.RegisterDialogTests = function() state.testsRegistered = true end
		return module
	end
	local frameShown = true
	local env = setmetatable({
		BetterFriendsFrame = { IsShown = function() return frameShown end, HookScript = function() end },
		InCombatLockdown = function() return state.combat == true end,
		C_Timer = { After = function(_, fn) fn() end },
	}, { __index = _G })
	assert(loadfile(root .. "/Modules/AppearanceOnboarding.lua", "t", env))("BetterFriendlist", fakeBFL)
	local onboarding = modules.AppearanceOnboarding
	modules.FriendsUI = { IsSocialUIAvailable = function() return true end }
	onboarding:Initialize()
	onboarding.playerLoggedIn = true
	return onboarding, function() return loads end, callbacks
end

local state = { completed = 3 }
local onboarding, loadCount, callbacks = NewOnboarding(state)
check(not onboarding:TryShow("friends-frame-show") and loadCount() == 0, "a finished profile never loads the onboarding dialog")
callbacks.PLAYER_REGEN_ENABLED()
check(loadCount() == 0, "leaving combat before the dialog loads is harmless")

state = { completed = 0, combat = true }
onboarding, loadCount = NewOnboarding(state)
check(not onboarding:TryShow("friends-frame-show") and loadCount() == 0 and onboarding.pendingShow, "onboarding waits for combat to end before loading")
state.combat = false
check(onboarding:TryShow("combat-ended") and loadCount() == 1 and onboarding.active, "due onboarding loads the dialog and opens it")

state = { completed = 0 }
onboarding, loadCount = NewOnboarding(state)
onboarding:RegisterTests()
check(state.testsRegistered and loadCount() == 1, "DevTools loads the dialog to register its tests")
state = { completed = 0, retail = false }
onboarding, loadCount = NewOnboarding(state)
onboarding:RegisterTests()
check(not state.testsRegistered and loadCount() == 0, "Classic never loads the Retail onboarding dialog")
check(read("Modules/FriendsUI.lua"):find("BFL.APPEARANCE_ONBOARDING_VERSION", 1, true)
	and read("Modules/AppearanceOnboarding.lua"):find("BFL.APPEARANCE_ONBOARDING_VERSION = ONBOARDING_VERSION", 1, true),
	"the onboarding version that picks the login style stays in core")

do
	local addon = "BetterFriendlist_DeferredViews"
	local tableAddon = "BetterFriendlist_TableView"
	local directoryAddon = "BetterFriendlist_DirectoryViews"
	local socialAddon = "BetterFriendlist_SocialViews"
	local function TestViews(gameType, omitRenderer, savedTable, skinBeforeViews, tableFirst)
		local owner, requests, env
		local mainline = gameType == "mainline"
		local namespaces, errors = {}, {}
		local function Run(path, addonName, data)
			assert(load(read(path), "@" .. path, "t", env))(addonName, data)
		end
		local function Loader(name)
			return function()
				local namespace = {}
				namespaces[name] = namespace
				local manifest = read(name .. "/" .. name .. ".toc")
				for filename, condition in manifest:gmatch("\n([%w_]+%.lua)([^\n]*)") do
					if (condition:match("^%s*$") or condition:find(gameType, 1, true))
						and not (omitRenderer and filename == "RaidFrameRenderer.lua")
					then
						local ok, failure = pcall(Run, name .. "/" .. filename, name, namespace)
						if not ok then errors[#errors + 1] = failure end
					end
				end
			end
		end
		owner, requests, env = NewCore({
			[addon] = "demand", [tableAddon] = "demand", [directoryAddon] = "demand", [socialAddon] = "demand",
		}, {
			[addon] = Loader(addon), [tableAddon] = Loader(tableAddon), [directoryAddon] = Loader(directoryAddon), [socialAddon] = Loader(socialAddon),
		})
		env.BetterFriendlist, env.Enum, env.StaticPopupDialogs, env.SlashCmdList = owner, {}, {}, {}
		env.CreateFrame = function()
			return { Hide = function() end, EnableMouse = function() end }
		end
		owner.IsMainline, owner.IsRetail, owner.HasModernScrollBox = mainline, mainline, mainline
		owner.IsClassic, owner.L, owner.FontManager = not mainline, {}, {}
		owner.TableFields, owner.TableFieldOrder = {}, {}
		for _, module in ipairs({ "WhoFrame", "GuildFrame", "RaidFrame", "QuickJoin", "FriendsList", "FriendsUI", "RecentAllies" }) do
			if mainline or (module ~= "QuickJoin" and module ~= "FriendsUI" and module ~= "RecentAllies") then
				Run("Modules/" .. module .. ".lua", "BetterFriendlist", owner)
			end
		end
		owner.modulesInitialized, owner.playerLoggedIn = true, true
		Run("Modules/DeferredViews.lua", "BetterFriendlist", owner)
		if mainline and not omitRenderer then
			local loadViews = owner.LoadDeferredViews
			owner.LoadDeferredViews = function() error("simulated companion manifest error") end
			local ok = pcall(owner.EnsureFriendsWindow, owner)
			check(not ok and not owner.creatingFriendsWindow, "a failed companion load releases the window creation guard")
			owner.LoadDeferredViews = loadViews
		end
		local skinAddon = "BetterFriendlist_BuiltinSkin"
		local function LoadDarkTheme()
			Run(skinAddon .. "/Modules/DarkTheme.lua", skinAddon, { BFL = owner })
			Run(skinAddon .. "/DarkThemeWindow.lua", skinAddon, { BFL = owner })
			return owner:GetModule("DarkTheme")
		end
		local dark
		if skinBeforeViews then
			dark = LoadDarkTheme()
			dark:ClearMainFrameSkinKeys()
			check(not dark.SkinMainContentForTabs and dark.SkinModernFrameShell,
				"window skin stays deferred while the Settings preview backdrop is available")
		end
		check(#requests == 0 and not owner:GetModule("TableView") and not owner:GetModule("WhoFrame").CreateSearchBuilder,
			"startup defers the companion and leaves the background modules available")

		if tableFirst then
			local model = owner:LoadTableView()
			check(model and owner:LoadTableView() == model and #requests == 1 and requests[1] == tableAddon
				and not owner.DeferredViewsReady and not env.BetterFriendsFrame and #errors == 0,
				"loading Table for the editor does not request the friends window")
			check(owner:LoadDeferredViews() and owner:LoadTableView() == model and #requests == 2 and requests[2] == addon
				and not env.BetterFriendsFrame and #errors == 0, "the window can load after Table without replacing its model")
			return
		end

		if mainline and not omitRenderer then
			check(not env.BetterFriendsFrame and not owner.MainFrame, "cold login does not construct the root")
			check(owner:LoadDeferredViews() and not env.BetterFriendsFrame and #requests == 1,
				"loading the renderer for a preview does not create the root")
			check(owner:GetModule("FriendsUI").CreateModernRoot and owner.FriendsList.RenderDisplayRows,
				"the real companion installs row and layout methods before creating the window")
			if not dark then
				check(not owner:GetModule("DarkTheme") and not owner.InstallDarkThemeWindow,
					"the default renderer opens before loading any DarkTheme code")
				dark = LoadDarkTheme()
			end
			check(dark.SkinMainContentForTabs and not owner.InstallDarkThemeWindow,
				"the window skin installs when the built-in skin and renderer are both loaded")
			check(not owner:GetModule("TableView") and not owner:GetModule("TableSettings"), "loading the shared view leaves Table cold")
			owner:GetModule("FriendsUI").IsTableActive = function() return savedTable end
			local hooks = 0
			for _, name in ipairs({ "FrameSettings", "FriendsList", "FriendsUI", "WhoFrame" }) do
				local module = owner:GetModule(name) or owner:RegisterModule(name, {})
				module.InitializeFriendsWindow = function(_, frame)
					check(frame == env.BetterFriendsFrame and frame == owner.MainFrame, name .. " attaches to the published root")
					hooks = hooks + 1
				end
			end
			owner.InitializeFriendsWindowControls = function() hooks = hooks + 1 end
			owner.InstallBetterFriendsFrameEscapeHandler = function() hooks = hooks + 1 end
			env.CreateFrame = function(_, name, _, template)
				check(name == "BetterFriendsFrame" and template == "BFLFriendsWindowTemplate", "the root uses the companion template")
				if savedTable then check(owner.TableViewReady, "saved Table is ready before the root can render") end
				env.BetterFriendsFrame = { HookScript = function() hooks = hooks + 1 end }
				return env.BetterFriendsFrame
			end
			local root = owner:EnsureFriendsWindow()
			check(root and root == owner:EnsureFriendsWindow() and hooks == 7 and #requests == (savedTable and 2 or 1),
				"repeated opening reuses the fully initialized root")
			if savedTable then
				check(owner:GetModule("TableView") and not owner:GetModule("TableSettings") and #errors == 0,
					"saved Table loads the renderer without loading Settings or its editor")
				return
			end
		end

		check(not owner:GetModule("RaidFrame").UpdateMemberButton and not owner:GetModule("RAF")
			and (not mainline or not owner:GetModule("QuickJoin").InitializeRetailScrollBox),
			"the login and Friends window leave all three optional view renderers unloaded")
		local frame = { IsVisible = function(self) return self.visible end }
		local fighting = false
		env.InCombatLockdown = function() return fighting end
		check(not owner:EnsureDeferredView(frame, "GuildFrame") and #requests == (mainline and not omitRenderer and 1 or 0), "hidden tabs keep the companion unloaded")
		local guildModule = owner:GetModule("GuildFrame")
		local beforeGuildVisit = #requests
		guildModule:OnTopTabChanged(1)
		guildModule:OnTopTabChanged(4)
		check(#requests == beforeGuildVisit and not guildModule.RefreshHeaderControls,
			"cold tab notifications leave Guild headers unloaded until the view can open")
		frame.visible, fighting = true, true
		check(not owner:EnsureDeferredView(frame, "RaidFrame") and frame.BFL_RetryRaidViewAfterCombat and #requests == (mainline and not omitRenderer and 1 or 0),
			"first Raid frame creation waits until out of combat")
		fighting = false
		local created = 0
		env.CreateFrame = function(_, _, parent, template)
			local key = assert(template:match("^BFLDeferred(%w+)Template$"))
			created = created + 1
			parent[key] = {}
			return parent[key]
		end
		env.BetterRAF_OnLoad = function(view)
			check(view == frame.RecruitAFriendFrame and owner:GetModule("RAF"), "RAF initializes the newly published frame")
		end
		local quickJoin = owner:GetModule("QuickJoin")
		if quickJoin then quickJoin.ApplyFriendsUIStyle = function() end end
		local ui = owner:GetModule("FriendsUI")
		if ui then ui.OnDeferredViewCreated = function() end end

		local priorRequests = #requests
		local raid = owner:EnsureDeferredView(frame, "RaidFrame")
		if omitRenderer then
			check(#errors == 0 and not raid and not owner.SocialViewsReady.RaidFrame and created == 0,
				"a missing Raid renderer prevents frame construction")
			if mainline then
				check(owner:EnsureDeferredView(frame, "QuickJoinFrame") and created == 1 and #requests == priorRequests + 1,
					"an incomplete Raid view leaves Quick Join usable in the same companion")
			end
			return
		end
		check(#errors == 0, errors[1] or "deferred views load without Lua errors")
		check(raid and namespaces[socialAddon] ~= owner and namespaces[socialAddon].BFL == owner
			and owner.SocialViewsReady.RaidFrame and #requests == priorRequests + 1,
			"opening Raid loads the shared Social Views companion")
		check(not owner:GetModule("TableView"), "direct Raid opening leaves Table unloaded")
		check(raid == owner:EnsureDeferredView(frame, "RaidFrame") and created == 1 and #requests == priorRequests + 1,
			"the second visit reuses the already initialized view")
		if mainline then
			check(owner:EnsureDeferredView(frame, "QuickJoinFrame") and owner.SocialViewsReady.QuickJoinFrame
				and owner:GetModule("RAF") and not frame.RecruitAFriendFrame and created == 2
				and #requests == priorRequests + 1, "Quick Join reuses Social Views and leaves the RAF pane uncreated")
			check(owner:EnsureDeferredView(frame, "RecruitAFriendFrame") and owner.SocialViewsReady.RecruitAFriendFrame
				and created == 3 and #requests == priorRequests + 1, "RAF creates only its pane on first visit")
			local model = owner:LoadTableView()
			check(model and model == owner:LoadTableView() and #requests == priorRequests + 2
				and not owner:GetModule("TableSettings"), "Table loads once after the explicit request and leaves the editor out")
		else
			check(not owner:EnsureDeferredView(frame, "QuickJoinFrame")
				and not owner:EnsureDeferredView(frame, "RecruitAFriendFrame") and not owner:GetModule("RAF")
				and not owner.SocialViewsReady.QuickJoinFrame, "Classic has no RAF or Quick Join view")
			check(not owner:LoadTableView() and #requests == priorRequests + 1, "Classic leaves the Mainline Table companion unloaded")
		end
		check(not owner:GetModule("WhoFrame").CreateSearchBuilder and not owner:GetModule("GuildFrame").UpdateMemberButton,
			"the shared window and other views leave both directory renderers cold")
		priorRequests = #requests
		local guild = owner:EnsureDeferredView(frame, "GuildFrame")
		check(guild and owner.DirectoryViewsReady and owner:GetModule("WhoFrame").CreateSearchBuilder
			and owner:GetModule("GuildFrame").UpdateMemberButton, "first Guild visit installs both directory renderers")
		check(owner:LoadDirectoryViews() and owner:EnsureDeferredView(frame, "GuildFrame") == guild
			and requests[#requests] == directoryAddon and #requests == priorRequests + (mainline and 1 or 2),
			"Guild and Who share one additional addon and reuse the loaded renderers")
		if mainline then
			local hooks = 0
			local integration = owner:RegisterModule("Compat_GlobalIgnoreList", { setupDone = true })
			function integration:HookIgnoreListFrame()
				check(frame.IgnoreListWindow ~= nil, "the Ignore List is published before integration hooks are installed")
				hooks = hooks + 1
			end
			check(not frame.IgnoreListWindow and not frame.RecentAlliesFrame, "opening other views leaves both auxiliary frames cold")
			local ignore = owner:EnsureDeferredView(frame, "IgnoreListWindow")
			local recent = owner:EnsureDeferredView(frame, "RecentAlliesFrame")
			check(ignore == frame.IgnoreListWindow and recent == frame.RecentAlliesFrame and hooks == 1,
				"both auxiliary frames are created on demand")
			check(ignore == owner:EnsureDeferredView(frame, "IgnoreListWindow")
				and recent == owner:EnsureDeferredView(frame, "RecentAlliesFrame") and hooks == 1,
				"auxiliary frames and integration hooks are reused")
			local header = { SearchBox = {} }
			local legacyWindow = { FriendsTabHeader = header }
			check(not header.Tab1 and not legacyWindow.BottomTab1, "Modern starts without native Legacy text tabs")
			local tabs, dropdowns = {}, {}
			env.BetterFriendsFrame_UpdateQuickJoinTab = function() end
			env.BetterFriendsFrame_UpdateRaidTabState = function() end
			env.CreateFrame = function(kind, name, parent, template)
				if kind == "Button" then
					check((parent == header and template == "BFLLegacyTopTabTemplate")
						or (parent == legacyWindow and template == "BFLLegacyBottomTabTemplate"), "Legacy tabs use native templates")
					local tab = { SetID = function(self, id) self.id = id end, SetText = function() end, SetPoint = function() end }
					tabs[name] = tab
					return tab
				end
				check(kind == "DropdownButton" and parent == header and template == "BFLLegacyHeaderDropdownTemplate",
					"legacy controls use the native dropdown template")
				local button = { SetPoint = function(self, point, relative)
					check(point == "LEFT" and relative == (dropdowns[#dropdowns] or header.SearchBox), "legacy dropdowns retain their anchor chain")
					dropdowns[#dropdowns + 1] = self
				end }
				return button
			end
			ui:EnsureLegacyHeaderControls(legacyWindow)
			local top, bottom = header.Tab1, legacyWindow.BottomTab1
			ui:EnsureLegacyHeaderControls(legacyWindow)
			check(top == header.Tab1 and bottom == legacyWindow.BottomTab1 and tabs.BetterFriendsFrameTab4.id == 4
				and tabs.BetterFriendsFrameBottomTab4.id == 4, "Legacy navigation retains native IDs and reuses its controls")
			check(#dropdowns == 3 and header.SecondarySortDropdown == dropdowns[3], "legacy header controls are built once")

			local listeners = {}
			local generator = function() end
			local dropdown = {
				menuGenerator = generator, menuDescription = {},
				GetMenuDescription = function(self) return self.menuDescription end,
				ClearMenuState = function(self) self.menuDescription, self.menuGenerator = nil, nil end,
				SetupMenu = function(self, callback) self.menuGenerator, self.menuDescription = callback, {} end,
				HookScript = function(_, event, handler)
					check(not listeners[event], "header menu installs one hook per event")
					listeners[event] = handler
				end,
			}
			ui:ReleaseHeaderMenuWhenHidden(dropdown)
			ui:ReleaseHeaderMenuWhenHidden(dropdown)
			listeners.OnHide(dropdown)
			check(not dropdown.menuDescription and not dropdown.menuGenerator, "hidden header drops native description")
			listeners.OnShow(dropdown)
			check(dropdown.menuDescription and dropdown.menuGenerator == generator
				and not dropdown.bflHiddenHeaderMenuGenerator, "reopen restores the menu once")
			listeners.OnHide(dropdown)
			local newer = function() end
			dropdown:SetupMenu(newer)
			listeners.OnShow(dropdown)
			check(dropdown.menuGenerator == newer, "reopen preserves a newer registration")
		end
		check(#errors == 0, errors[1] or "all available companions loaded")
	end
	for _, flavor in ipairs({ "mainline", "vanilla", "tbc", "wrath", "cata", "mists" }) do TestViews(flavor) end
	TestViews("mainline", false, true, true)
	TestViews("mainline", false, false, false, true)
	TestViews("mainline", true)
end

io.write(string.format("[OK] Window companion smoke: %d checks\n", checks))
