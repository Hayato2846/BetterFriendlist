-- lua tools/BFL-ToolsCompanionSmoke.lua <repo>
-- Exercise the Tools manifest and onboarding lifecycle with only the UI construction mocked.
local root = arg[1] or "."
local addon = "BetterFriendlist_Tools"
local function read(path)
	local file = assert(io.open(root .. "/" .. path, "r"))
	local text = file:read("*a")
	file:close()
	return text
end

local core = read("Core.lua")
local moduleAPI = core:sub(assert(core:find("-- Register a module\n", 1, true)),
	assert(core:find("-- 12.0.0+ Secret Values compatibility", 1, true)) - 1)
local function noop() end

local function run(flavor, first)
	local mainline = flavor == "mainline"
	local BFL = { IsRetail = mainline, IsMainline = mainline, IsClassic = not mainline, Modules = {}, L = {} }
	local combat, loaded, template, created, shown = false, false, nil, 0, 0
	local env = setmetatable({
		BFL = BFL, BetterFriendlist = BFL, BetterFriendlistDB = {}, StaticPopupDialogs = {}, UIParent = {},
		C_AddOns = { IsAddOnLoaded = function() return loaded end },
		InCombatLockdown = function() return combat end,
	}, { __index = _G })
	env._G = env
	assert(load("local BFL = ...\n" .. moduleAPI, "@Core.lua module API", "t", env))(BFL)
	function env.C_AddOns.LoadAddOn(name)
		assert(name == addon and not loaded, "Tools must load once without a second addon")
		local ns = {}
		for line in io.lines(root .. "/" .. addon .. "/" .. addon .. ".toc") do
			local file, filter = line:match("^([%w_\\]+%.%w+)%s*(.*)")
			if file and (filter == "" or filter:find(flavor, 1, true)) then
				local path = addon .. "/" .. file:gsub("\\", "/")
				if file:match("%.lua$") then
					assert(load(read(path), "@" .. path, "t", env))(name, ns)
				else
					local xml = read(path)
					template = assert(xml:match('<Frame name="(%w+)" virtual="true"'))
					assert(xml:find("module:OnFrameLoad(self)", 1, true))
				end
			end
		end
		loaded = true
		return true
	end
	function env.CreateFrame(kind, name, parent, inherits)
		assert(not combat and template and inherits == template and parent == env.UIParent)
		assert(kind == "Frame" and name == "BFLAppearanceOnboardingFrame")
		created = created + 1
		local frame = { Show = function() shown = shown + 1 end, Raise = noop }
		local dialog = BFL:GetModule("AppearanceOnboarding")
		dialog.frame = frame
		dialog.RebuildThemeCards, dialog.RefreshLocalizedText, dialog.RefreshStep, dialog.AnchorFrame = noop, noop, noop, noop
		return frame
	end
	if mainline then
		assert(load(read("Modules/AppearanceOnboarding.lua"), "@AppearanceOnboarding.lua", "t", env))("BetterFriendlist", BFL)
	end
	BFL.modulesInitialized, BFL.playerLoggedIn = true, true
	if first then
		assert(BFL:GetWindow(first) and BFL:GetModule("FriendTagEditor") and BFL:GetModule("IconSelector"))
		assert(not env.BetterFriendsFrame and created == 0, "Opening Tools must not instantiate sibling windows")
	end
	if not mainline then
		assert(not template and not BFL:GetModule("AppearanceOnboarding"))
		return
	end

	local dialog = BFL:GetModule("AppearanceOnboarding")
	env.BetterFriendsFrame = { IsShown = function() return true end }
	BFL.Modules.FriendsUI = { IsSocialUIAvailable = function() return true end }
	BFL.Modules.DB = { Get = function() return BFL.APPEARANCE_ONBOARDING_VERSION end }
	dialog.playerLoggedIn = true
	assert(not dialog:TryShow() and created == 0 and loaded == (first ~= nil), "Completed profiles skip onboarding")
	BFL.Modules.DB.Get = function() return 0 end
	combat = true
	assert(not dialog:TryShow() and dialog.pendingShow and created == 0 and loaded == (first ~= nil),
		"Combat must defer first creation")
	combat = false
	assert(dialog:TryShow() and dialog.active and created == 1 and shown == 1, "Due onboarding opens exactly once")
	assert(dialog:EnsureFrame() == dialog.frame and not dialog:TryShow() and created == 1 and shown == 1)
	assert(not BFL:GetModule("FriendTagEditor").frame and not BFL:GetModule("IconSelector").frame)
end

run("mainline")
run("mainline", "FriendTagEditor")
run("mainline", "IconSelector")
for _, flavor in ipairs({ "vanilla", "tbc", "wrath", "cata", "mists" }) do
	run(flavor, "IconSelector")
end
io.write("[OK] Tools companion and lazy onboarding (8 scenarios)\n")
