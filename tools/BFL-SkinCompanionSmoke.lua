-- lua tools/BFL-SkinCompanionSmoke.lua <repo>
-- External skins: host-gated loading from Core.lua and theme availability in ThemeManager.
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

local function between(text, first, last)
	local s = assert(text:find(first, 1, true), "missing start marker: " .. first)
	local e = assert(text:find(last, s, true), "missing end marker: " .. last)
	return text:sub(s, e - 1)
end

local core = read("Core.lua")
local moduleApi = between(core, "-- Register a module\n", "-- 12.0.0+ Secret Values compatibility")
local packageName = "BetterFriendlist_ExternalSkins"
local toc = read(packageName .. "/" .. packageName .. ".toc")
check(toc:find("Modules\\MSUFSkin.lua [AllowLoadGameType mainline]", 1, true), "MSUF is a Mainline-only TOC entry")

local function LoadSkins(env)
	local namespace = {}
	for line in toc:gmatch("[^\n]+") do
		local path, filter = line:match("^([^#%s]+%.lua)%s*(.*)")
		if path and (filter == "" or (filter == "[AllowLoadGameType mainline]" and env.BFL.IsMainline)) then
			local file = packageName .. "/" .. path:gsub("\\", "/")
			assert(loadfile(root .. "/" .. file, "t", env))(packageName, namespace)
		end
	end
end

local function NewCore(addons, globals)
	local loads = {}
	local env = setmetatable(globals or {}, { __index = _G })
	env._G = env
	for key, value in pairs({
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
				if name == packageName then LoadSkins(env) end
				return true
			end,
		},
	}) do
		env[key] = value
	end
	local BFL = { Modules = {} }
	env.BFL, env.BetterFriendlist = BFL, BFL
	assert(load("local BFL = ...\n" .. moduleApi, "@Core.lua module API", "t", env))(BFL)
	return BFL, loads
end

-- No host: nothing loads.
local addons = { [packageName] = "demand" }
local globals = {}
local BFL, loads = NewCore(addons, globals)
BFL.IsMainline = true
local elvuiPresent = false
function BFL:IsElvUIAvailable() return elvuiPresent end
BFL:LoadSkinCompanions()
check(#loads == 0, "skin companion must not load without its host")
check(BFL:IsOnDemandAddOnAvailable(BFL.EXTERNAL_SKINS_ADDON), "a LoadOnDemand companion counts as available")

-- Host appears after init: the companion loads once and its modules get the missed lifecycle hooks.
BFL.modulesInitialized = true
BFL.playerLoggedIn = true
elvuiPresent = true
local events, timers = {}, 0
function BFL:RegisterEventCallback(event)
	events[event] = (events[event] or 0) + 1
end
globals.C_Timer = {
	After = function() timers = timers + 1 end,
	NewTimer = function() timers = timers + 1; return {} end,
}
BFL:LoadSkinCompanions()
BFL:LoadSkinCompanions()
check(#loads == 1 and loads[1] == packageName, "companion loads exactly once when the host is present")
check(BFL:GetModule("ElvUISkin") and #BFL.onDemandLoadCallbacks == 1, "ElvUI installs its window callback")
check(not BFL:GetModule("EllesmereUISkin") and not BFL:GetModule("MSUFSkin") and not next(events) and timers == 0,
	"loading the package keeps other skins, hooks, events and timers dormant")

-- A second and third host arrive after login, while the package is already loaded.
local registrations, facade = 0
globals.EllesmereUI = {}
BFL:LoadSkinCompanions()
check(not BFL:GetModule("EllesmereUISkin"), "a partial EllesmereUI global cannot consume the registration attempt")
function globals.EllesmereUI.RegisterSkin(name, callback)
	assert(name == "BetterFriendlist")
	registrations, facade = registrations + 1, callback
end
BFL:LoadSkinCompanions()
BFL:LoadSkinCompanions()
local eui = BFL:GetModule("EllesmereUISkin")
check(eui and not eui:IsAvailable() and registrations == 1 and #BFL.onDemandLoadCallbacks == 2,
	"EllesmereUI registers once and waits for the host API")
check(timers == 1 and not next(events), "late EllesmereUI receives OnPlayerLogin while MSUF stays dormant")
facade({ apiVersion = 1, IsEnabled = function() return true end })
check(eui:IsAvailable(), "the deferred skin receives its host API")
addons.MSUF_Suite_Skin = "loaded"
BFL:LoadSkinCompanions()
BFL:LoadSkinCompanions()
check(BFL:GetModule("MSUFSkin") and events.ADDON_LOADED == 1 and events.PLAYER_REGEN_ENABLED == 1 and timers == 2,
	"late MSUF receives its event handlers and login update once")
check(#loads == 1, "later hosts reuse the loaded package")
check(BFL.lateModules == nil, "late module queue is drained")

-- A disabled companion is attempted once, not on every ADDON_LOADED.
addons = { [packageName] = "DISABLED" }
globals = {}
BFL, loads = NewCore(addons, globals)
function BFL:IsElvUIAvailable() return true end
BFL:LoadSkinCompanions()
globals.EllesmereUI = { RegisterSkin = function() end }
BFL:LoadSkinCompanions()
check(#loads == 1, "a companion that failed to load is not retried")
check(not BFL:IsOnDemandAddOnAvailable(BFL.EXTERNAL_SKINS_ADDON), "a disabled companion is unavailable")

-- Before initialization, only detected hosts enter the normal module lifecycle.
globals = {}
addons = { [packageName] = "demand" }
BFL, loads = NewCore(addons, globals)
function BFL:IsElvUIAvailable() return false end
BFL:LoadSkinCompanions()
check(#loads == 0, "EllesmereUI companion waits for EllesmereUI")
globals.EllesmereUI = { RegisterSkin = function() end }
BFL:LoadSkinCompanions()
check(#loads == 1 and loads[1] == packageName and BFL:GetModule("EllesmereUISkin") and not BFL:GetModule("ElvUISkin"),
	"EllesmereUI alone registers its skin")
check(not BFL:GetModule("EllesmereUISkin").registrationAttempted and BFL.lateModules == nil,
	"early skins wait for the normal initialization loop")
BFL.modulesInitialized = true
function BFL:IsElvUIAvailable() return true end
BFL:LoadSkinCompanions()
check(#loads == 1 and BFL:GetModule("ElvUISkin") and #BFL.onDemandLoadCallbacks == 1,
	"ElvUI can also arrive second, between initialization and login")

-- A single package load must discover all hosts, regardless of iteration order.
for _, mainline in ipairs({ false, true }) do
	addons = { [packageName] = "demand", MSUF_Suite_Skin = "loaded" }
	BFL, loads = NewCore(addons, { EllesmereUI = { RegisterSkin = function() end } })
	BFL.IsMainline = mainline
	function BFL:IsElvUIAvailable() return true end
	BFL:LoadSkinCompanions()
	BFL:LoadSkinCompanions()
	check(#loads == 1 and BFL:GetModule("ElvUISkin") and BFL:GetModule("EllesmereUISkin")
		and (BFL:GetModule("MSUFSkin") ~= nil) == mainline, "all matching hosts register during the first load")
end

-- MSUF integration is mainline-only; its host is the MSUF_Suite_Skin addon.
for _, mainline in ipairs({ false, true }) do
	addons = { [packageName] = "demand", MSUF_Suite_Skin = "loaded" }
	BFL, loads = NewCore(addons, {})
	BFL.IsMainline = mainline
	function BFL:IsElvUIAvailable() return false end
	BFL:LoadSkinCompanions()
	check(#loads == (mainline and 1 or 0) and (not mainline or loads[1] == packageName),
		"MSUF companion loads with MSUF_Suite_Skin on mainline only")
	check((BFL:GetModule("MSUFSkin") ~= nil) == mainline and not BFL:GetModule("ElvUISkin")
		and not BFL:GetModule("EllesmereUISkin"), "MSUF alone registers its skin only on Mainline")
end

-- Event wiring: hosts loaded first are handled before the module init loop; later hosts on their ADDON_LOADED.
local handler = between(core, 'if event == "ADDON_LOADED" then', 'elseif event == "PLAYER_LOGIN" then')
local early = handler:find("BFL:LoadSkinCompanions()", 1, true)
local initLoop = handler:find("-- Initialize all modules", 1, true)
check(early and initLoop and early < initLoop, "skin companions load before the module init loop")
local lateBranch = handler:find('elseif not addonName:find("BetterFriendlist", 1, true) then', 1, true)
check(lateBranch and handler:find("BFL:LoadSkinCompanions()", lateBranch, true) < handler:find("\n\t\tend\n", lateBranch, true),
	"other addons' ADDON_LOADED loads skin companions; our own companions do not re-enter")

-- ThemeManager: the ElvUI theme needs both the host and the skin companion.
local function NewThemeManager(state)
	local env = setmetatable({ BetterFriendlistDB = { theme = state.theme, themeManuallySelected = true } }, { __index = _G })
	local T = { Modules = {} }
	function T:RegisterModule(name, module) self.Modules[name] = module; return module end
	function T:GetModule(name) return self.Modules[name] end
	function T:IsElvUIAvailable() return state.host end
	function T:IsOnDemandAddOnAvailable(name)
		assert(name == packageName, name)
		return state.companion
	end
	T.EXTERNAL_SKINS_ADDON = packageName
	T.RegisterExternalSkin = T.RegisterModule
	assert(loadfile(root .. "/Modules/ThemeManager.lua", "t", env))("BetterFriendlist", T)
	return T, T:GetModule("ThemeManager")
end

local T, ThemeManager = NewThemeManager({ host = true, companion = true, theme = "elvui" })
check(ThemeManager:IsThemeAvailable("elvui"), "ElvUI theme is available with host and companion")
check(T:GetEffectiveTheme() == "elvui" and T:IsElvUISkinActive(), "stored ElvUI theme is active")

T, ThemeManager = NewThemeManager({ host = true, companion = false, theme = "elvui" })
check(not ThemeManager:IsThemeAvailable("elvui"), "ElvUI theme is unavailable without its companion")
check(T:GetEffectiveTheme() == "blizzard" and not T:IsElvUISkinActive(), "missing companion falls back to Blizzard")

T, ThemeManager = NewThemeManager({ host = false, companion = true, theme = "elvui" })
check(not ThemeManager:IsThemeAvailable("elvui") and not T:IsElvUISkinActive(), "missing host falls back to Blizzard")

-- EllesmereUI hands its API to the skin module, so the theme follows the loaded skin's state.
T, ThemeManager = NewThemeManager({ host = false, companion = false })
check(not ThemeManager:IsThemeAvailable("ellesmereui") and not T:IsEllesmereUIAvailable(), "EllesmereUI theme needs the skin module")
local euiActive = false
T:RegisterModule("EllesmereUISkin", { IsAvailable = function() return euiActive end })
check(not ThemeManager:IsThemeAvailable("ellesmereui"), "EllesmereUI theme waits for the skin API")
euiActive = true
check(ThemeManager:IsThemeAvailable("ellesmereui") and T:IsEllesmereUIAvailable() == true, "EllesmereUI theme is available once the skin API is ready")

-- The skin module defers to core, so it agrees with callers that ask before it loads.
T = NewThemeManager({ host = true, companion = true, theme = "dark" })
local skinEnv = setmetatable({}, { __index = _G })
assert(loadfile(root .. "/BetterFriendlist_ExternalSkins/Modules/ElvUISkin.lua", "t", skinEnv))(packageName, T)
local skin = T:GetModule("ElvUISkin")
check(skin and skin:IsSkinEnabled() == T:IsElvUISkinActive(), "ElvUISkin:IsSkinEnabled matches core")
local mainToc = read("BetterFriendlist.toc")
check(not mainToc:find("ElvUISkin.lua", 1, true), "main TOC does not load the ElvUI skin")
check(not mainToc:find("EllesmereUISkin.lua", 1, true), "main TOC does not load the EllesmereUI skin")
check(not mainToc:find("MSUFSkin.lua", 1, true), "main TOC does not load the MSUF skin")
check(not read("BetterFriendlist_ExternalSkins/Modules/EllesmereUISkin.lua"):find("function BFL:", 1, true),
	"the EllesmereUI skin defines no core API that callers need before it loads")

io.write(string.format("[OK] Skin companion smoke: %d checks\n", checks))
