-- lua tools/BFL-SmoothScrollSettingsSmoke.lua <repo>
-- Runs the production Settings checkbox and callback; native motion is tested separately.
local repo = arg[1] or "."
local checks = 0
local function check(value, message) checks = checks + 1; assert(value, message) end
local function read(path)
	local file = assert(io.open(repo .. "/" .. path, "rb"))
	local source = file:read("*a"); file:close(); return source:gsub("\r\n", "\n")
end
local function between(source, first, last)
	local start = assert(source:find(first, 1, true), first)
	return source:sub(start, assert(source:find(last, start + #first, true), last) - 1)
end
local profile, writes, applied = {}, 0, 0
local DB = { Get = function(_, key, fallback)
	local value = profile[key]; if value == nil then return fallback end; return value
end, Set = function(_, key, value) profile[key] = value; writes = writes + 1 end }
local Settings = {}
local modules = { DB = DB, Settings = Settings, FriendsList = { ApplyScrollInterpolation = function()
	applied = applied + 1
end } }
local BFL = { IsMainline = true, GetModule = function(_, name) return modules[name] end }
local env = setmetatable({ BFL = BFL, Settings = Settings,
	GetDB = function() return DB end, GetDBModule = function() return DB end,
	L = { SETTINGS_SMOOTH_SCROLLING = "Smooth", SETTINGS_SMOOTH_SCROLLING_DESC = "Animated scrolling" },
}, { __index = _G })
local settingsSource = read("Modules/Settings.lua")
assert(load(between(settingsSource, "function Settings:OnSmoothScrollingChanged(", "-- Callback for ShowBlizzardOption checkbox"),
	"@production smooth-scroll setting callback", "t", env))()
-- Actual legacy General-page checkbox and its shared callback.
local checkbox
env.tab, env.allFrames = {}, {}
env.Components = { CreateCheckbox = function(_, _, label, value, callback)
	checkbox = { label = label, value = value, callback = callback, SetTooltip = function() end }
	return checkbox
end }
local fragment = between(read("BetterFriendlist_Settings/Modules/GeneralSettingsTab.lua"), "\t\t\tlocal smoothScroll = Components:CreateCheckbox(", "\n\t\tend\n\t\ttable.insert(allFrames, Components:CreateSpacer(tab))")
env.self, env.DB = Settings, DB
assert(load(fragment, "@production legacy smooth-scroll checkbox", "t", env))()
check(checkbox.value == false, "legacy checkbox does not reflect the disabled default")
checkbox.callback(true)
check(profile.enableSmoothScrolling == true and writes == 1 and applied == 1, "legacy enable bypassed shared live setting")
checkbox.callback(false)
check(profile.enableSmoothScrolling == false and writes == 2 and applied == 2, "legacy disable bypassed shared live setting")
BFL.IsMainline = false
checkbox.callback(true)
check(profile.enableSmoothScrolling == false and writes == 2 and applied == 2, "Classic cannot change Mainline scrolling")
BFL.IsMainline = true
modules.FriendsList = nil
Settings:OnSmoothScrollingChanged(true)
check(profile.enableSmoothScrolling == true, "setting cannot be saved before the list is initialized")
io.write("[OK] Smooth-scroll settings smoke: " .. checks .. " checks (production callbacks)\n")
