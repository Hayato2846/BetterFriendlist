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
	return BFL, loads
end

-- Core loader: the window's companion loads on first open, catches up on lifecycle hooks, then notifies.
local order = {}
local addons = { BetterFriendlist_RaidTools = "demand" }
local BFL, loads = NewCore(addons, {
	BetterFriendlist_RaidTools = function(B)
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
check(table.concat(order, ",") == "init,login,loaded:BetterFriendlist_RaidTools",
	"late window gets Initialize and OnPlayerLogin before skins are notified")
check(BFL:GetWindow("RaidTools") == raidTools and #loads == 1 and #order == 3, "an open window does not load or notify again")

BFL.WINDOW_ADDONS.LegacyWindow = "BetterFriendlist_Legacy"
addons.BetterFriendlist_Legacy = "demand"
check(BFL:GetWindow("LegacyWindow").legacy, "windows stored on BFL instead of the module registry are found")

addons = { BetterFriendlist_RaidTools = "DISABLED" }
BFL, loads = NewCore(addons)
check(not BFL:IsWindowAvailable("RaidTools") and BFL:GetWindow("RaidTools") == nil, "a disabled window companion is unavailable")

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
			files[#files + 1] = line:gsub("\\", "/")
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

-- Entry points that XML calls stay in core and load the window first.
local raidCallbacks = read("UI/RaidFrameCallbacks.lua")
check(between(raidCallbacks, "function BetterRaidFrame_RaidToolsButton_OnClick(", "\nend\n"):find('BFL:GetWindow("RaidTools")', 1, true),
	"Raid Tools button loads its companion")
check(between(read("BetterFriendlist.lua"), "function BetterFriendsFrame_HelpButton_OnClick(", "\nend\n"):find('BFL:GetWindow("HelpFrame")', 1, true),
	"Help button loads its companion")
for _, path in ipairs({ "Modules/FriendTags.lua", "Modules/FriendTagHints.lua", "BetterFriendlist_Options/Modules/SettingsTabs.lua" }) do
	check(read(path):find('BFL:GetWindow("FriendTagEditor")', 1, true), path .. ": tag editor opener loads the companion")
end
-- The hint is offered while the editor is still unloaded.
check(read("Modules/FriendTagHints.lua"):find('BFL:IsWindowAvailable("FriendTagEditor")', 1, true), "tag hint offers the editor before it loads")
for path, count in pairs({ ["Modules/Settings.lua"] = 2, ["BetterFriendlist_Options/Modules/SettingsTabs.lua"] = 2 }) do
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
	LoadMethods("Modules/DarkTheme.lua", "DarkTheme",
		{ "Initialize", "WrapModuleMethod", "InstallNoteCleanupWizardHooks", "InstallWindowHooks" }, env)
	DarkTheme:Initialize()
	modules.RaidTools = { CreateFrame = function() return "raidFrame" end }
	for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_RaidTools") end
	for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_RaidTools") end
	modules.RaidTools:CreateFrame()
	check(#skinned == 1 and skinned[1] == "raidFrame", "DarkTheme skins a window loaded after its hooks, once")
	fakeBFL.HelpFrame = { CreateFrame = function() return "helpFrame" end }
	for _ = 1, 2 do
		for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_Help") end
	end
	check(fakeBFL.HelpFrame:CreateFrame() == "helpFrame" and #skinned == 2 and skinned[2] == "help",
		"DarkTheme skins the help window loaded after its hooks, once")
	local installHooks = Method(read("Modules/DarkTheme.lua"), "DarkTheme", "InstallHooks")
	local _, count = installHooks:gsub("self:InstallWindowHooks%(%)", "")
	check(count == 2, "DarkTheme:InstallHooks installs window hooks on first and repeat runs")
end

-- ElvUI: same, through hooksecurefunc, without stacking duplicate hooks.
do
	local modules, skinned = {}, {}
	local fakeBFL = { onDemandLoadCallbacks = {} }
	function fakeBFL:GetModule(name) return modules[name] end
	function fakeBFL:DebugPrint() end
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
		for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_RaidTools") end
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
		for _, callback in ipairs(fakeBFL.onDemandLoadCallbacks) do callback("BetterFriendlist_RaidTools") end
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

io.write(string.format("[OK] Window companion smoke: %d checks\n", checks))
