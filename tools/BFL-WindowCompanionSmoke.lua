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
local addons = { BetterFriendlist_RaidView = "demand" }
local BFL, loads = NewCore(addons, {
	BetterFriendlist_RaidView = function(B)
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
check(table.concat(order, ",") == "init,login,loaded:BetterFriendlist_RaidView",
	"late window gets Initialize and OnPlayerLogin before skins are notified")
check(BFL:GetWindow("RaidTools") == raidTools and #loads == 1 and #order == 3, "an open window does not load or notify again")

BFL.WINDOW_ADDONS.LegacyWindow = "BetterFriendlist_Legacy"
addons.BetterFriendlist_Legacy = "demand"
check(BFL:GetWindow("LegacyWindow").legacy, "windows stored on BFL instead of the module registry are found")

addons = { BetterFriendlist_RaidView = "DISABLED" }
BFL, loads = NewCore(addons)
check(not BFL:IsWindowAvailable("RaidTools") and BFL:GetWindow("RaidTools") == nil, "a disabled window companion is unavailable")

-- Help and Note Cleanup are available from either entry without opening the other window.
for _, first in ipairs({ "HelpFrame", "NoteCleanupWizard" }) do
	local env
	local shared, requests, coreEnv = NewCore({ BetterFriendlist_Help = "demand" }, {
		BetterFriendlist_Help = function(B)
			env.BetterFriendlist = B
			local namespace = {}
			for _, file in ipairs({ "Namespace.lua", "Modules/HelpFrame.lua", "Modules/NoteCleanupWizard.lua" }) do
				assert(load(read("BetterFriendlist_Help/" .. file), "@" .. file, "t", env))("BetterFriendlist_Help", namespace)
			end
		end,
	})
	env = coreEnv
	env.CreateFrame = function() error("Utility frame created while loading the shared addon") end
	check(shared:IsWindowAvailable("HelpFrame") and shared:IsWindowAvailable("NoteCleanupWizard") and #requests == 0,
		"Both utility windows can be discovered while their companion remains unloaded")
	check(shared:GetWindow(first) == shared[first], first .. " can load the shared companion first")
	check(type(shared:GetWindow("HelpFrame").CreateFrame) == "function"
		and type(shared:GetWindow("NoteCleanupWizard").CreateWizardFrame) == "function"
		and type(shared:GetWindow("NoteCleanupWizard").CreateBackupViewerFrame) == "function"
		and #requests == 1, "Help, Note Cleanup, and the backup viewer all come from one lazy load")
end

-- Losing the separate Raid Tools TOC must leave the tool window and its event work lazy.
do
	local B, requested, env = NewCore({ BetterFriendlist_RaidView = "demand" })
	B.L = {}
	function B:RegisterEventCallback()
		error("Raid Tools registered an event before its window was created")
	end
	env.GetInspectSpecialization = function() end
	env.CreateFrame = function() error("Raid Tools created a frame while loading Raid View") end
	assert(load(read("BetterFriendlist_RaidView/Modules/RaidTools.lua"), "@production Raid Tools", "t", env))("BetterFriendlist_RaidView", B)
	local tools = B:GetModule("RaidTools")
	tools:Initialize()
	tools:Hide()
	check(not tools:IsShown() and #requested == 0, "Raid Tools stays inactive when only its module loads")
	local create = Method(read("BetterFriendlist_RaidView/Modules/RaidTools.lua"), "RaidTools", "CreateFrame")
	check(create:find("RegisterRaidToolEvents()", 1, true), "Raid Tools creates its event listeners with its window")
end

-- Settings and the tag editor call the icon picker through core, which loads it on first use.
local shown
addons = { BetterFriendlist_IconSelector = "demand" }
BFL = NewCore(addons, {
	BetterFriendlist_IconSelector = function(B)
		B:RegisterModule("IconSelector", { Show = function(_, ...) shown = { ... } end })
	end,
})
BFL.ShowIconSelector("owner", "icon", "callback")
check(shown and shown[1] == "owner" and shown[3] == "callback", "BFL.ShowIconSelector opens the picker from its companion")
addons.BetterFriendlist_IconSelector = "DISABLED"
check(NewCore(addons).ShowIconSelector("owner") == nil, "BFL.ShowIconSelector does nothing when the picker is disabled")
check(not read("BetterFriendlist_IconSelector/Modules/IconSelector.lua"):find("function BFL%."), "the picker defines no BFL functions that core callers need before it loads")

-- Packaging: every registered window is a LoadOnDemand companion that core no longer loads.
local mainToc = read("BetterFriendlist.toc")
local pkgmeta = read(".pkgmeta")
local toolLists = { read("tools/BFL-Paths.ps1"), read("tools/BFL-PackageCheck.ps1"), read("tools/BFL-UISimCapture.ps1") }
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
			check(not read(path):find("ADDON_NAME", 1, true), window .. ": " .. files[i] .. " does not rely on the addon name")
		end
	end
	check(pkgmeta:find("\n  BetterFriendlist/" .. addon .. ": " .. addon .. "\n", 1, true), window .. ": packaged as its own folder")
	for _, list in ipairs(toolLists) do
		check(list:find("'" .. addon .. "'", 1, true), window .. ": known to the deploy and package tools")
	end
end
check(windowCount > 0, "window registry is not empty")
for _, retired in ipairs({ "BetterFriendlist_NoteCleanup", "BetterFriendlist_RaidTools" }) do
	check(not exists(retired .. "/" .. retired .. ".toc") and not pkgmeta:find(retired, 1, true),
		retired .. " is absent from the source and release package")
end

do
	local brokerAddon = "BetterFriendlist_Brokers"
	local brokerToc = read(brokerAddon .. "/" .. brokerAddon .. ".toc")
	for _, module in ipairs({ "Broker", "GuildBroker" }) do
		local entry = "Modules\\" .. module .. ".lua"
		check(brokerToc:find(entry, 1, true) and not mainToc:find(entry, 1, true),
			module .. " is owned by the shared broker companion")
	end

	local startup = between(core, "\t\t\tif BetterFriendlistDB and (BetterFriendlistDB.brokerEnabled", "-- Initialize all modules")
	local preview = between(read("BetterFriendlist_Settings/Modules/LegacySettingsReview.lua"),
		"local function GetBrokerPreviewModule", "function Review:RenderBrokerSample")
	for _, flags in ipairs({ { false, false }, { true, false }, { false, true }, { true, true } }) do
		local owner, requests, env
		local published, events = {}, {}
		owner, requests, env = NewCore({ [brokerAddon] = "demand" }, {
			[brokerAddon] = function(B)
				for _, moduleName in ipairs({ "Broker", "GuildBroker" }) do
					local module = B:RegisterModule(moduleName, {})
					env[moduleName] = module
					LoadMethods(brokerAddon .. "/Modules/" .. moduleName .. ".lua", moduleName, { "Initialize" }, env)
					function module:RegisterEvents() events[moduleName] = true end
					function module:UpdateBrokerText() end
				end
			end,
		})
		env.BetterFriendlistDB = { brokerEnabled = flags[1], guildBrokerEnabled = flags[2] }
		function owner:AreInteractionsAvailable() return true end
		env.GetDB = function() return env.BetterFriendlistDB end
		env.SafeIsInGuild = function() return false end
		env.L = function(key) return key end
		env.LDB = { NewDataObject = function(_, name, object) published[name] = object; return object end }
		assert(load(startup, "@Core.lua broker startup", "t", env))()
		for _, module in pairs(owner.Modules) do module:Initialize() end
		owner.modulesInitialized = true
		check(#requests == ((flags[1] or flags[2]) and 1 or 0), "only an enabled broker requires the companion at startup")
		check((published.BetterFriendlist ~= nil) == flags[1] and (events.Broker == true) == flags[1],
			"only the enabled friends broker is published and registers events")
		check((published["BetterFriendlist - Guild"] ~= nil) == flags[2] and (events.GuildBroker == true) == flags[2],
			"only the enabled guild broker is published and registers events")
		if not flags[1] and not flags[2] then
			local getPreview = assert(load(preview .. "return GetBrokerPreviewModule", "@Settings broker preview", "t", env))()
			-- A settings change before opening the preview must still require a reload.
			env.BetterFriendlistDB.brokerEnabled = true
			env.BetterFriendlistDB.guildBrokerEnabled = true
			check(getPreview(false) == owner:GetModule("Broker") and owner:GetModule("Broker"),
				"the friends sample loads without an active broker")
			check(getPreview(true) == owner:GetModule("GuildBroker") and owner:GetModule("GuildBroker") and #requests == 1,
				"the guild sample shares the already loaded companion")
			check(not next(published) and not next(events), "the preview publishes no live broker or live events")
		end
	end
	local _, _, unavailable = NewCore({ [brokerAddon] = "DISABLED" })
	local getPreview = assert(load(preview .. "return GetBrokerPreviewModule", "@Settings broker preview", "t", unavailable))()
	check(getPreview(false) == nil, "settings can skip rendering when the broker companion cannot load")
end

-- Both brokers publish at login, then share a single interaction load on first use.
do
	local owner, requests, env
	local brokerAddon, interactionAddon = "BetterFriendlist_Brokers", "BetterFriendlist_Interactions"
	local objects, rendered = {}, {}
	local function Run(path, addon, namespace)
		return assert(load(read(path), "@" .. path, "t", env))(addon, namespace)
	end
	owner, requests, env = NewCore({ [brokerAddon] = "demand", [interactionAddon] = "demand" }, {
		[brokerAddon] = function(B)
			for _, name in ipairs({ "Broker", "GuildBroker" }) do
				local module = Run(brokerAddon .. "/Modules/" .. name .. ".lua", brokerAddon, B)
				function module:RegisterEvents() end
				function module:UpdateBrokerText() self.updated = true end
				function module:RequestApplicantCountUpdate() end
			end
		end,
		[interactionAddon] = function(B)
			B.QTip = {}
			for _, name in ipairs({ "Broker", "GuildBroker" }) do
				local path = interactionAddon .. "/Modules/" .. name .. "Tooltip.lua"
				local src = read(path)
				-- Exercise the real installers and the registration routes. The separate
				-- tooltip smoke covers QTip's render calls with native widgets mocked.
				local updated, count = src:gsub("return CreateLibQTipTooltip[^\n]*", "return function(anchor) anchor:Record() end", 1)
				check(count == 1, name .. " has a tooltip renderer entry point")
				assert(load(updated, "@" .. path, "t", env))(interactionAddon, { BFL = B })
			end
			B.NativeMenuActions = {}
			B:RegisterModule("Dialogs", {})
			local namespace = {}
			Run(interactionAddon .. "/Namespace.lua", interactionAddon, namespace)
			Run(interactionAddon .. "/Modules/FriendTooltip.lua", interactionAddon, namespace)
			Run(interactionAddon .. "/Ready.lua", interactionAddon, { BFL = B })
		end,
	})
	env.BetterFriendlist = owner
	owner.BrokerUtils = {}
	owner.L = {}
	env.BetterFriendlistDB = { brokerEnabled = true, guildBrokerEnabled = true }
	env.LibStub = { GetLibrary = function() return {
		NewDataObject = function(_, name, data) objects[name] = data; return data end,
	} end }
	env.CreateFrame = function()
		local function noop() end
		return { Hide = noop, SetSize = noop, EnableMouse = noop, SetFrameStrata = noop }
	end
	Run("Modules/Interactions.lua", "BetterFriendlist", owner)
	owner:RegisterModule("DB", {})
	check(owner:LoadOnDemandAddOn(brokerAddon), "the broker model loads")
	for _, name in ipairs({ "Broker", "GuildBroker" }) do
		owner:GetModule(name):Initialize()
		check(owner:GetModule(name).updated, name .. " publishes its text before hover")
	end
	owner.modulesInitialized = true
	check(#requests == 1 and not owner.QTip and not owner.InteractionsReady, "login leaves QTip and interaction code cold")
	for _, name in ipairs({ "BetterFriendlist", "BetterFriendlist - Guild" }) do
		objects[name].OnEnter({ Record = function() rendered[name] = true end })
	end
	check(rendered.BetterFriendlist and rendered["BetterFriendlist - Guild"], "both first hovers reach their renderers")
	check(#requests == 2 and requests[2] == interactionAddon and owner.InteractionsReady,
		"the first hover loads interactions once and the other broker reuses it")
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
		{ "Initialize", "WrapModuleMethod", "InstallNoteCleanupWizardHooks", "InstallWindowHooks" }, env)
	DarkTheme:Initialize()
	modules.RaidTools = { CreateFrame = function() return "raidFrame" end }
	for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_RaidView") end
	for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_RaidView") end
	modules.RaidTools:CreateFrame()
	check(#skinned == 1 and skinned[1] == "raidFrame", "DarkTheme skins a window loaded after its hooks, once")
	fakeBFL.HelpFrame = { CreateFrame = function() return "helpFrame" end }
	fakeBFL.NoteCleanupWizard = {
		CreateWizardFrame = function() return "cleanupFrame" end,
		CreateBackupViewerFrame = function() return "backupFrame" end,
	}
	for _ = 1, 2 do
		for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_Help") end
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
	local path = "BetterFriendlist_ElvUI/Modules/ElvUISkin.lua"
	LoadMethods(path, "ElvUISkin", { "Initialize", "InstallWindowHooks", "SkinHelpFrame", "SkinNoteCleanupWizard", "SkinBackupViewer" }, env)
	ElvUISkin:Initialize()
	modules.RaidTools = { CreateFrame = function() end }
	fakeBFL.HelpFrame = { CreateFrame = function() end, Toggle = function() end }
	fakeBFL.NoteCleanupWizard = {
		CreateWizardFrame = function() end, Show = function() end,
		CreateBackupViewerFrame = function() end, ShowBackupViewer = function() end,
	}
	for _ = 1, 2 do
		for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_RaidView") end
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
	local path = "BetterFriendlist_EllesmereUI/Modules/EllesmereUISkin.lua"
	LoadMethods(path, "EllesmereUISkin", { "Initialize", "InstallWindowHooks" }, env)
	EllesmereUISkin:Initialize()
	modules.RaidTools = { CreateFrame = function() end }
	for _ = 1, 2 do
		for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_RaidView") end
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
		for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_Help") end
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
		module.frame = module.frame or {}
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
	local raidAddon = "BetterFriendlist_RaidView"
	local rafAddon = "BetterFriendlist_RAFView"
	local quickJoinAddon = "BetterFriendlist_QuickJoinView"
	local function TestViews(gameType, omitRenderer, savedTable, skinBeforeViews)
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
			[addon] = "demand", [tableAddon] = "demand", [directoryAddon] = "demand", [raidAddon] = "demand", [rafAddon] = "demand", [quickJoinAddon] = "demand",
		}, {
			[addon] = Loader(addon), [tableAddon] = Loader(tableAddon), [directoryAddon] = Loader(directoryAddon), [raidAddon] = Loader(raidAddon),
			[rafAddon] = Loader(rafAddon), [quickJoinAddon] = Loader(quickJoinAddon),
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
			check(#errors == 1 and not raid and not owner.SocialViewsReady.RaidFrame and created == 0,
				"a missing Raid renderer prevents frame construction")
			return
		end
		check(#errors == 0, errors[1] or "deferred views load without Lua errors")
		check(raid and namespaces[raidAddon] ~= owner and namespaces[raidAddon].BFL == owner
			and owner.SocialViewsReady.RaidFrame and #requests == priorRequests + 1,
			"opening Raid loads only its companion")
		check(not owner:GetModule("TableView"), "direct Raid opening leaves Table unloaded")
		check(raid == owner:EnsureDeferredView(frame, "RaidFrame") and created == 1 and #requests == priorRequests + 1,
			"the second visit reuses the already initialized view")
		if mainline then
			check(owner:EnsureDeferredView(frame, "QuickJoinFrame") and owner.SocialViewsReady.QuickJoinFrame
				and not owner:GetModule("RAF") and #requests == priorRequests + 2, "Quick Join leaves RAF cold")
			check(owner:EnsureDeferredView(frame, "RecruitAFriendFrame") and owner.SocialViewsReady.RecruitAFriendFrame
				and created == 3 and #requests == priorRequests + 3, "RAF loads only on its own first visit")
			local model = owner:LoadTableView()
			check(model and model == owner:LoadTableView() and #requests == priorRequests + 4
				and not owner:GetModule("TableSettings"), "Table loads once after the explicit request and leaves the editor out")
		else
			check(not owner:EnsureDeferredView(frame, "QuickJoinFrame")
				and not owner:EnsureDeferredView(frame, "RecruitAFriendFrame"), "Classic has no RAF or Quick Join view")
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
	TestViews("mainline", true)
end

io.write(string.format("[OK] Window companion smoke: %d checks\n", checks))
