-- lua tools/BFL-SkinCompanionSmoke.lua <repo>
-- Skin companions: host-gated loading from Core.lua and theme availability in ThemeManager.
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
				return true
			end,
		},
	}) do
		env[key] = value
	end
	local BFL = { Modules = {} }
	env.BFL = BFL
	assert(load("local BFL = ...\n" .. moduleApi, "@Core.lua module API", "t", env))(BFL)
	return BFL, loads
end

-- No host: nothing loads.
local addons = { BetterFriendlist_ElvUI = "demand" }
local BFL, loads = NewCore(addons)
local elvuiPresent = false
function BFL:IsElvUIAvailable() return elvuiPresent end
BFL:LoadSkinCompanions()
check(#loads == 0, "skin companion must not load without its host")
check(BFL:IsOnDemandAddOnAvailable(BFL.ELVUI_ADDON), "a LoadOnDemand companion counts as available")

-- Host appears after init: the companion loads once and its modules get the missed lifecycle hooks.
BFL.modulesInitialized = true
BFL.playerLoggedIn = true
elvuiPresent = true
local lifecycle = {}
local realLoad = BFL.LoadOnDemandAddOn
function BFL:LoadOnDemandAddOn(name)
	if name == self.ELVUI_ADDON and addons[name] == "demand" then
		self:RegisterModule("ElvUISkin", {
			Initialize = function() lifecycle[#lifecycle + 1] = "init" end,
			OnPlayerLogin = function() lifecycle[#lifecycle + 1] = "login" end,
		})
	end
	return realLoad(self, name)
end
BFL:LoadSkinCompanions()
BFL:LoadSkinCompanions()
check(#loads == 1 and loads[1] == "BetterFriendlist_ElvUI", "companion loads exactly once when the host is present")
check(lifecycle[1] == "init" and lifecycle[2] == "login" and #lifecycle == 2, "late skin module gets Initialize and OnPlayerLogin")
check(BFL.lateModules == nil, "late module queue is drained")

-- A disabled companion is attempted once, not on every ADDON_LOADED.
addons = { BetterFriendlist_ElvUI = "DISABLED" }
BFL, loads = NewCore(addons)
function BFL:IsElvUIAvailable() return true end
BFL:LoadSkinCompanions()
BFL:LoadSkinCompanions()
check(#loads == 1, "a companion that failed to load is not retried")
check(not BFL:IsOnDemandAddOnAvailable(BFL.ELVUI_ADDON), "a disabled companion is unavailable")

-- EllesmereUI is detected by its global; only the matching companion loads.
local globals = {}
addons = { BetterFriendlist_ElvUI = "demand", BetterFriendlist_EllesmereUI = "demand" }
BFL, loads = NewCore(addons, globals)
function BFL:IsElvUIAvailable() return false end
BFL:LoadSkinCompanions()
check(#loads == 0, "EllesmereUI companion waits for EllesmereUI")
globals.EllesmereUI = {}
BFL:LoadSkinCompanions()
check(#loads == 1 and loads[1] == "BetterFriendlist_EllesmereUI", "EllesmereUI companion loads alone")

-- MSUF integration is mainline-only; its host is the MSUF_Suite_Skin addon.
for _, mainline in ipairs({ false, true }) do
	addons = { BetterFriendlist_MSUF = "demand", MSUF_Suite_Skin = "loaded" }
	BFL, loads = NewCore(addons, {})
	BFL.IsMainline = mainline
	function BFL:IsElvUIAvailable() return false end
	BFL:LoadSkinCompanions()
	check(#loads == (mainline and 1 or 0) and (not mainline or loads[1] == "BetterFriendlist_MSUF"),
		"MSUF companion loads with MSUF_Suite_Skin on mainline only")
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
		assert(name == "BetterFriendlist_ElvUI", name)
		return state.companion
	end
	T.ELVUI_ADDON = "BetterFriendlist_ElvUI"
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
assert(loadfile(root .. "/BetterFriendlist_ElvUI/Modules/ElvUISkin.lua", "t", skinEnv))("BetterFriendlist_ElvUI", T)
local skin = T:GetModule("ElvUISkin")
check(skin and skin:IsSkinEnabled() == T:IsElvUISkinActive(), "ElvUISkin:IsSkinEnabled matches core")
local mainToc = read("BetterFriendlist.toc")
check(not mainToc:find("ElvUISkin.lua", 1, true), "main TOC does not load the ElvUI skin")
check(not mainToc:find("EllesmereUISkin.lua", 1, true), "main TOC does not load the EllesmereUI skin")
check(not mainToc:find("MSUFSkin.lua", 1, true), "main TOC does not load the MSUF skin")
check(not read("BetterFriendlist_EllesmereUI/Modules/EllesmereUISkin.lua"):find("function BFL:", 1, true),
	"the EllesmereUI skin defines no core API that callers need before it loads")

io.write(string.format("[OK] Skin companion smoke: %d checks\n", checks))
